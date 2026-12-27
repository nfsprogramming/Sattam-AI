"""python -m unittest test_api  (needs requirements.txt; makes no network calls)"""
import os
import unittest

os.environ.update(SUPABASE_URL="http://supabase.test", SUPABASE_ANON_KEY="anon", API_AUTH_TOKEN="server-token",
                  NVIDIA_API_KEY="", NUMPY_DB_DIR="missing", RATE_LIMIT_PER_MINUTE="3")

from fastapi.testclient import TestClient

import api

GOOD = {"Authorization": "Bearer server-token"}


class ApiTest(unittest.TestCase):
    def setUp(self):
        self.client = TestClient(api.app)
        api._supabase_user_id = lambda token: None
        api._rate_buckets.clear()
        api._failed_logins.clear()

    def post(self, headers, body=None):
        return self.client.post("/chat", json=body or {"query": "theft"}, headers=headers)

    def test_needs_sign_in(self):
        self.assertEqual(self.post({}).status_code, 401)
        self.assertEqual(self.post({"Authorization": "Bearer wrong"}).status_code, 401)

    def test_not_ready_without_index(self):
        self.assertEqual(self.post(GOOD).status_code, 503)
        self.assertEqual(self.client.get("/ready").status_code, 503)

    def test_rate_limit(self):
        codes = [self.post(GOOD).status_code for _ in range(4)]
        self.assertEqual(codes[-1], 429)

    def test_rejects_bad_input(self):
        self.assertEqual(self.post(GOOD, {"query": ""}).status_code, 422)
        self.assertEqual(self.post(GOOD, {"query": "x", "base64_image": "!!"}).status_code, 422)

    def test_supabase_token_auth(self):
        api._supabase_user_id = lambda token: "user-123" if token == "valid-jwt" else None
        self.assertEqual(self.post({"Authorization": "Bearer valid-jwt"}).status_code, 503)
        self.assertEqual(self.post({"Authorization": "Bearer bad-jwt"}).status_code, 401)

    def test_stream_and_document_auth_and_validation(self):
        self.assertEqual(self.client.post("/chat/stream", json={"query": "theft"}).status_code, 401)
        self.assertEqual(self.client.post("/chat/stream", json={"query": "theft"}, headers=GOOD).status_code, 503)
        self.assertEqual(self.client.post("/generate_document", json={
            "name": "A", "address": "B", "against": "C", "description": "Valid description"
        }).status_code, 401)
        self.assertEqual(self.client.post("/generate_document", json={
            "name": "A", "address": "B", "against": "C", "description": "no"
        }, headers=GOOD).status_code, 422)

    def test_oversized_content_length_rejected(self):
        res = self.client.post("/chat", content=b"{}", headers={
            **GOOD, "Content-Type": "application/json", "Content-Length": "10000001"
        })
        self.assertEqual(res.status_code, 413)

    def test_section_lookup_and_refusal_without_llm(self):
        import json, tempfile
        from pathlib import Path
        import numpy as np
        from rag import Index

        with tempfile.TemporaryDirectory() as tmp:
            docs = [
                "6[66. Computer related offences.–If any person dishonestly hacks a computer, three years.",
                "303. Theft. Whoever commits theft shall be punished up to three years.",
                "379. Punishment for theft. Imprisonment up to three years.",
            ]
            Path(tmp, "documents.json").write_text(json.dumps(docs))
            Path(tmp, "metadata.json").write_text(json.dumps([
                {"file": "it_act_2000_updated.pdf", "page": 23},
                {"file": "BNS_2023.md", "page": 1},
                {"file": "Indian_Penal_Code.md", "page": 1},
            ]))
            np.save(Path(tmp, "embeddings.npy"), np.eye(3))
            old_idx, old_nim = api.index, api.nim_client
            try:
                api.index = Index(tmp, embed=lambda _: [0, 0, 0])
                called = False

                class FakeNim:
                    class chat:
                        class completions:
                            @staticmethod
                            def create(**kwargs):
                                nonlocal called
                                called = True
                                raise AssertionError("LLM must not be called when section is missing")

                api.nim_client = FakeNim()
                # Existing section found directly
                found, not_found = api._retrieve_for_query("IT Act section 66 hacking")
                self.assertIsNone(not_found)
                self.assertIn("66. Computer related offences", found[0][0])
                # Missing section refuses WITHOUT calling LLM
                res = self.post(GOOD, {"query": "IT Act section 999"})
                self.assertEqual(res.status_code, 200)
                self.assertIn("could not find", res.json()["answer"].lower())
                self.assertFalse(called)
                # Incident date routing with NO section number
                pre, _ = api._retrieve_for_query("bicycle theft happened on 10 May 2024")
                post, _ = api._retrieve_for_query("bicycle theft happened on 10 August 2024")
                self.assertTrue(all("bns" not in m["file"].lower() for _, m in pre))
                self.assertTrue(all("penal_code" not in m["file"].lower() for _, m in post))
                # Cheque bounce context includes sourced RBI 3-month validity note
                ni_req = api.build_request(
                    api.ChatRequest(query="cheque bounce section 138"),
                    docs=[("138. Dishonour of cheque.", {"file": "negotiable_instruments_act,_1881.pdf", "page": 28})],
                )
                sys_msg = ni_req["messages"][0]["content"]
                self.assertIn("RBI/2011-12/251", sys_msg)
                self.assertIn("3 months", sys_msg)
                self.assertIn("or within its validity period, whichever is earlier", sys_msg)
            finally:
                api.index, api.nim_client = old_idx, old_nim

    def test_to_english_rejects_added_numbers(self):
        class FakeResp:
            def __init__(self, text):
                self.choices = [type("C", (), {"message": type("M", (), {"content": text})()})()]

        class FakeNim:
            class chat:
                class completions:
                    @staticmethod
                    def create(**kwargs):
                        return FakeResp("The punishment under section 318 is ten years imprisonment.")

        old_nim = api.nim_client
        try:
            api.nim_client = FakeNim()
            q = "மோசடி குற்றம் BNS பிரிவு 318 தண்டனை என்ன"
            self.assertEqual(api.to_english(q), q)
        finally:
            api.nim_client = old_nim

    def test_section_continuation_and_incomplete_note(self):
        import json, tempfile
        from pathlib import Path
        import numpy as np
        from rag import Index

        with tempfile.TemporaryDirectory() as tmp:
            docs = [
                "4. Conditions relating to solemnization.—(a) neither party has a spouse living; (b) suffering from mental ",
                "disorder; (c) male twenty-one years and female eighteen years. 1. Subs. by Act 33 of 1969.",
                "(d) prohibited relationship. 5. Notice of intended marriage.—Parties shall give thirty days notice.",
                "9. Unfinished section.—Starts here and never reaches the next section",
            ]
            Path(tmp, "documents.json").write_text(json.dumps(docs))
            Path(tmp, "metadata.json").write_text(json.dumps([
                {"file": "special_marriage_act.pdf", "page": 5},
                {"file": "special_marriage_act.pdf", "page": 5},
                {"file": "special_marriage_act.pdf", "page": 6},
                {"file": "other_act.pdf", "page": 1},
            ]))
            np.save(Path(tmp, "embeddings.npy"), np.eye(4))
            idx = Index(tmp, embed=lambda _: [0, 0, 0, 0])
            # Follows across chunks until section 5 starts, truncating section 5 out
            hits, complete = api._find_section_chunks(idx, "special marriage", "4", max_chunks=6)
            self.assertTrue(complete)
            joined = "\n".join(t for t, _ in hits)
            self.assertIn("twenty-one", joined)
            self.assertIn("prohibited relationship", joined)
            self.assertNotIn("Notice of intended marriage", joined)
            # Hits EOF before next section -> incomplete=False and build_request adds note
            hits_inc, complete_inc = api._find_section_chunks(idx, "other_act", "9", max_chunks=6)
            self.assertFalse(complete_inc)
            old_idx = api.index
            try:
                api.index = idx
                req = api.build_request(
                    api.ChatRequest(query="other_act section 9"),
                    docs=[(hits_inc[-1][0], {**hits_inc[-1][1], "_incomplete_section": True})],
                )
                self.assertIn("INCOMPLETE SECTION TEXT", req["messages"][0]["content"])
            finally:
                api.index = old_idx

    def test_eval_scorer_pdf_quirks_and_toc(self):
        from eval_score import has_substantive_section
        self.assertTrue(has_substantive_section("6[66. Computer related offences.–If any person", "66"))
        self.assertTrue(has_substantive_section("66C. Punishment for identity theft.–Whoever", "66C"))
        self.assertTrue(has_substantive_section("BREACH 73.Compensation for loss or damage.—When", "73"))
        self.assertTrue(has_substantive_section("9. Daily and weekly hours of work-- (1) Subject", "9"))
        self.assertTrue(has_substantive_section("CHAPTER IV COMPLAINT 9. Complaint of sexual harassment.—(1) Any", "9"))
        self.assertTrue(has_substantive_section("Information 173. (1) Every information relating to the commission of a cognizable offence", "173"))
        # Substantive page with 5+ amendment footnotes (like Transfer of Property Act s.105) must NOT be treated as TOC
        tpa_105 = (
            "APTER V OF LEASES OF IMMOVEABLE PROPERTY 105. Lease defined.—A lease of immoveable property is a transfer "
            "of a right to enjoy such property. 1. Subs. by Act 20 of 1929. 2. Ins. by Act 6 of 1904. "
            "3. Subs. by Act 20 of 1929. 4. Subs. by the A.O. 1950. 5. Ins. by Act 3 of 1885. 6. Subs. by Act 2 of 1900."
        )
        self.assertTrue(has_substantive_section(tpa_105, "105"))
        self.assertTrue(api._matches_section_body(tpa_105, "105"))
        self.assertFalse(has_substantive_section("4. The words \"and one year has elapsed\" omitted by Act 68 of 1976.", "4"))
        self.assertFalse(has_substantive_section("4. Subs. by Act 32 of 1963, s. 2, for clause (d).", "4"))
        self.assertFalse(has_substantive_section("ARRANGEMENT OF SECTIONS 66. Computer related offences. 66C. Identity theft.", "66"))
        self.assertFalse(has_substantive_section("This refers to conduct under section 66 of the Act.", "66"))


if __name__ == "__main__":
    unittest.main()
