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

    def test_delete_account_isolation_pagination_and_retry(self):
        import logging

        # 1. Requires authentication
        self.assertEqual(self.client.delete("/account").status_code, 401)

        api._supabase_user_id = lambda token: "user-a" if token == "jwt-a" else None
        old_key = api.SUPABASE_SERVICE_ROLE_KEY
        old_del_prefix = api._delete_storage_prefix
        old_del_user = api._delete_supabase_auth_user
        try:
            # 2. Returns 503 when service role key is not configured
            api.SUPABASE_SERVICE_ROLE_KEY = ""
            self.assertEqual(
                self.client.delete("/account", headers={"Authorization": "Bearer jwt-a"}).status_code,
                503,
            )

            # 3. Cross-user isolation: even if body/query tries to target user-b, only user-a is deleted
            #    across BOTH evidence_files and judgment_files buckets
            api.SUPABASE_SERVICE_ROLE_KEY = "test-service-role"
            called = {"prefixes": [], "users": []}
            api._delete_storage_prefix = lambda bucket, prefix: (called["prefixes"].append((bucket, prefix)) or 2)
            api._delete_supabase_auth_user = lambda uid: called["users"].append(uid)
            res = self.client.delete(
                "/account?user_id=user-b",
                headers={"Authorization": "Bearer jwt-a"},
            )
            self.assertEqual(res.status_code, 200)
            self.assertEqual(
                called["prefixes"],
                [("evidence_files", "user-a"), ("judgment_files", "user-a")],
            )
            self.assertEqual(called["users"], ["user-a"])
            self.assertEqual(res.json(), {"deleted": True, "storage_files_deleted": 4})

            # 4. Partial storage failure (e.g. judgment_files fails after evidence_files) returns 502
            #    and does NOT delete auth user so retry finishes job
            deleted_users = []
            api._delete_supabase_auth_user = lambda uid: deleted_users.append(uid)
            attempts = {"n": 0}

            def flaky_delete(bucket, prefix):
                if bucket == "judgment_files":
                    attempts["n"] += 1
                    if attempts["n"] == 1:
                        raise RuntimeError("partial failure")
                return 1

            api._delete_storage_prefix = flaky_delete
            res1 = self.client.delete("/account", headers={"Authorization": "Bearer jwt-a"})
            self.assertEqual(res1.status_code, 502)
            self.assertEqual(deleted_users, [])
            api._rate_buckets.clear()
            res2 = self.client.delete("/account", headers={"Authorization": "Bearer jwt-a"})
            self.assertEqual(res2.status_code, 200)
            self.assertEqual(deleted_users, ["user-a"])

            # 5. Recursive nested folders + multi-page listing + batch delete + retry
            def fake_list(prefix, limit, offset):
                if prefix == "user-a":
                    if offset == 0:
                        return [
                            {"name": "f1.pdf", "id": "1", "metadata": {"size": 10}},
                            {"name": "f2.pdf", "id": "2", "metadata": {"size": 10}},
                        ]
                    if offset == 2:
                        return [{"name": "nested", "id": None, "metadata": None}]
                elif prefix == "user-a/nested" and offset == 0:
                    return [{"name": "f3.jpg", "id": "3", "metadata": {"size": 5}}]
                return []

            removed_batches = []
            def fake_remove_fail_once(batch):
                removed_batches.append(list(batch))
                if len(removed_batches) == 2:
                    raise RuntimeError("transient error")

            with self.assertRaises(RuntimeError):
                old_del_prefix(
                    "evidence_files", "user-a", page_size=2,
                    list_fn=fake_list, remove_fn=fake_remove_fail_once,
                )
            self.assertEqual(removed_batches, [["user-a/f1.pdf", "user-a/f2.pdf"], ["user-a/nested/f3.jpg"]])

            # Retry deletes all remaining files cleanly
            removed_retry = []
            cnt = old_del_prefix(
                "evidence_files", "user-a", page_size=2,
                list_fn=fake_list, remove_fn=lambda b: removed_retry.extend(b),
            )
            self.assertEqual(cnt, 3)
            self.assertEqual(sorted(removed_retry), ["user-a/f1.pdf", "user-a/f2.pdf", "user-a/nested/f3.jpg"])

            # 6. Log hygiene: error path does NOT leak sensitive message content
            old_nim = api.nim_client
            class BoomNim:
                class chat:
                    class completions:
                        @staticmethod
                        def create(**kwargs):
                            raise RuntimeError("SENSITIVE_MSG_XYZ should never be logged")
            api.nim_client = BoomNim()
            try:
                with self.assertLogs("sattam_api", level=logging.WARNING) as cm:
                    out = api.to_english("வணக்கம் SENSITIVE_MSG_XYZ")
                self.assertEqual(out, "வணக்கம் SENSITIVE_MSG_XYZ")
                self.assertFalse(any("SENSITIVE_MSG_XYZ" in rec for rec in cm.output))
            finally:
                api.nim_client = old_nim
        finally:
            api.SUPABASE_SERVICE_ROLE_KEY = old_key
            api._delete_storage_prefix = old_del_prefix
            api._delete_supabase_auth_user = old_del_user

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

    def test_context_memory_window_and_older_notes(self):
        history = []
        for i in range(13):
            history.append(api.ChatMessage(role="user", content=f"user turn {i} in Madurai"))
            history.append(api.ChatMessage(role="assistant", content=f"assistant reply {i}"))
        kept, notes = api._build_history_context(history)
        self.assertEqual(len(kept), api.MAX_HISTORY_MESSAGES)
        self.assertEqual(kept[0]["content"], "user turn 3 in Madurai")
        self.assertEqual(kept[-1]["content"], "assistant reply 12")
        self.assertIsNotNone(notes)
        self.assertIn("user turn 0 in Madurai", notes)
        self.assertIn("user turn 2 in Madurai", notes)
        self.assertNotIn("assistant reply 0", notes)
        self.assertNotIn("user turn 3 in Madurai", notes)

        # Char budget trims older turns cleanly
        big_history = [
            api.ChatMessage(role="user", content="fact on 10 May 2024"),
            api.ChatMessage(role="assistant", content="A" * 4000),
            api.ChatMessage(role="assistant", content="B" * 4000),
            api.ChatMessage(role="assistant", content="C" * 4000),
            api.ChatMessage(role="assistant", content="D" * 4000),
            api.ChatMessage(role="user", content="follow up"),
        ]
        kept_big, notes_big = api._build_history_context(big_history)
        self.assertLessEqual(sum(len(m["content"]) for m in kept_big), api.MAX_HISTORY_CHARS)
        self.assertEqual(kept_big[-1]["content"], "follow up")
        self.assertIn("fact on 10 May 2024", notes_big)

        # Retrieval query puts current query first, followed by last 2 user turns
        req = api.ChatRequest(
            query="Is it bailable?",
            history=[
                api.ChatMessage(role="user", content="turn 1"),
                api.ChatMessage(role="user", content="turn 2"),
                api.ChatMessage(role="assistant", content="ignored"),
                api.ChatMessage(role="user", content="turn 3"),
            ],
        )
        rq = api._retrieval_query_text(req)
        self.assertEqual(rq, "Is it bailable? turn 2 turn 3")

        # Cross-chat memory appears in system prompt ONLY, never in retrieval query
        old_sys, old_idx = api.SYSTEM_PROMPT, api.index
        try:
            api.index = type("StubIdx", (), {"name": staticmethod(lambda m: m.get("file", "Law"))})()
            cross_req = api.ChatRequest(
                query="Can I file a complaint?",
                previous_chats=["Salary Dispute: Employer in Chennai did not pay March salary.", "   ", "X" * 400],
            )
            self.assertEqual(api._retrieval_query_text(cross_req), "Can I file a complaint?")
            built = api.build_request(cross_req, docs=[("Sample law text.", {"file": "BNS_2023.md", "page": 1})])
            sys_msg = built["messages"][0]["content"]
            self.assertIn("[FROM USER'S PREVIOUS CHATS]", sys_msg)
            self.assertIn("Employer in Chennai did not pay March salary.", sys_msg)
            block = api._format_previous_chats(["A" * 350] * 10)
            self.assertLessEqual(sum(len(l) + 1 for l in block.splitlines()[2:]), api.MAX_PREVIOUS_CHAT_CHARS)
        finally:
            api.SYSTEM_PROMPT, api.index = old_sys, old_idx


if __name__ == "__main__":
    unittest.main()
