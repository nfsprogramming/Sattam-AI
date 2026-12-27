"""Unit tests for Stage 1 Judgment PDF validation, garbled/Tamil legacy detection, and endpoint."""
import base64
import io
import logging
import os
import unittest

os.environ.update(
    SUPABASE_URL="http://supabase.test",
    SUPABASE_ANON_KEY="anon",
    API_AUTH_TOKEN="server-token",
    NVIDIA_API_KEY="",
    NUMPY_DB_DIR="missing",
    RATE_LIMIT_PER_MINUTE="20",
)

from fastapi.testclient import TestClient
from pypdf import PdfWriter
from reportlab.pdfgen import canvas

import api
from judgments import (
    MAX_JUDGMENT_BYTES,
    MAX_JUDGMENT_PAGES,
    JudgmentExtractionError,
    detect_garbled_text,
    extract_judgment_pdf,
)

GOOD = {"Authorization": "Bearer server-token"}


def make_text_pdf(pages: list[str]) -> bytes:
    buf = io.BytesIO()
    c = canvas.Canvas(buf)
    for page_txt in pages:
        y = 780
        for line in page_txt.splitlines():
            c.drawString(50, y, line)
            y -= 16
        c.showPage()
    c.save()
    return buf.getvalue()


def make_blank_pages_pdf(count: int) -> bytes:
    buf = io.BytesIO()
    w = PdfWriter()
    for _ in range(count):
        w.add_blank_page(width=595, height=842)
    w.write(buf)
    return buf.getvalue()


def make_encrypted_pdf(text: str) -> bytes:
    raw = make_text_pdf([text])
    reader = PdfWriter()
    from pypdf import PdfReader
    for p in PdfReader(io.BytesIO(raw)).pages:
        reader.add_page(p)
    reader.encrypt("secret123")
    buf = io.BytesIO()
    reader.write(buf)
    return buf.getvalue()


class JudgmentExtractionTest(unittest.TestCase):
    def test_valid_multipage_pdf_numbering(self):
        pdf = make_text_pdf([
            "IN THE SUPREME COURT OF INDIA\n"
            "1. The appellant challenged the order of the High Court in civil appeal proceedings.\n"
            "It was argued that statutory notice was mandatory under the Act before termination.\n"
            "2. The respondent submitted that sufficient opportunity of hearing was granted to the party.",
            "3. We have heard learned counsel for both sides and examined the record carefully.\n"
            "The finding of the lower authority is upheld as supported by documentary evidence.\n"
            "4. Accordingly, the appeal stands dismissed with no order as to costs. SECRET_SENTINEL_99",
        ])
        res = extract_judgment_pdf(pdf)
        self.assertEqual(res["page_count"], 2)
        self.assertGreaterEqual(res["paragraph_count"], 4)
        self.assertEqual(res["paragraphs"][0]["page_num"], 1)
        self.assertEqual(res["paragraphs"][0]["para_num"], 1)
        last_para = res["paragraphs"][-1]
        self.assertEqual(last_para["page_num"], 2)
        self.assertEqual(last_para["doc_para_label"], "4.")

        # Endpoint returns 200 and does NOT log PDF text
        client = TestClient(api.app)
        self.assertEqual(client.post("/judgments/extract", json={"base64_pdf": "AAAA"}).status_code, 401)
        with self.assertLogs("sattam_api", level=logging.INFO) as cm:
            r = client.post(
                "/judgments/extract",
                json={"base64_pdf": base64.b64encode(pdf).decode()},
                headers=GOOD,
            )
        self.assertEqual(r.status_code, 200)
        self.assertEqual(r.json()["page_count"], 2)
        self.assertFalse(any("SECRET_SENTINEL_99" in line for line in cm.output))

    def test_rejects_non_pdf_and_limits(self):
        with self.assertRaises(JudgmentExtractionError) as cm:
            extract_judgment_pdf(b"not a pdf file at all")
        self.assertEqual(cm.exception.code, "invalid_pdf")

        with self.assertRaises(JudgmentExtractionError) as cm:
            extract_judgment_pdf(b"%PDF-1.4" + b"a" * (MAX_JUDGMENT_BYTES + 1))
        self.assertEqual(cm.exception.code, "too_large")

        with self.assertRaises(JudgmentExtractionError) as cm:
            extract_judgment_pdf(make_blank_pages_pdf(MAX_JUDGMENT_PAGES + 1))
        self.assertEqual(cm.exception.code, "too_many_pages")

    def test_rejects_encrypted_and_scanned_pdfs(self):
        enc = make_encrypted_pdf("1. Sample encrypted court judgment text repeated enough times to pass length checks. " * 5)
        with self.assertRaises(JudgmentExtractionError) as cm:
            extract_judgment_pdf(enc)
        self.assertEqual(cm.exception.code, "encrypted")

        scanned = make_blank_pages_pdf(3)
        with self.assertRaises(JudgmentExtractionError) as cm:
            extract_judgment_pdf(scanned)
        self.assertEqual(cm.exception.code, "scanned_or_empty")

    def test_garbled_and_tamil_legacy_detection(self):
        # Clean Unicode Tamil must PASS
        clean_ta = "இந்திய அரசியலமைப்பின் பிரிவு 21 வாழ்வதற்கான மற்றும் தனிப்பட்ட சுதந்திரத்திற்கான உரிமையை பாதுகாக்கிறது. நீதிமன்றம் தீர்ப்பளித்தது." * 4
        self.assertEqual(detect_garbled_text(clean_ta), (None, None))

        # Clean English legal prose with §, —, “”, ‘’, semicolons must PASS
        clean_en = (
            "Section 138 § of the Negotiable Instruments Act, 1881 — “dishonour of cheque”; "
            "the court held that statutory notice is mandatory. (1) Appeal allowed; costs waived. "
        ) * 5
        self.assertEqual(detect_garbled_text(clean_en), (None, None))

        # Replacement chars
        self.assertEqual(detect_garbled_text("bad " + "\ufffd" * 10 + " text")[0], "garbled_text")
        # CID glyphs
        self.assertEqual(detect_garbled_text("hello (cid:12) (cid:45) (cid:78) world")[0], "garbled_text")
        # Private-use glyphs
        self.assertEqual(detect_garbled_text("abc " + "\ue001\ue002\ue003\ue004\ue005\ue006" * 3)[0], "tamil_legacy_font")
        # Bamini ASCII-mapped legacy Tamil
        bamini = "jkpH; ePjpkd;wk; rhl;rp Nf]; jpUk;g rl;lk; gphpT jPh;g;G mDkjp Nky;KiwaPL " * 4
        self.assertEqual(detect_garbled_text(bamini)[0], "tamil_legacy_font")
        # TSCII/extended Latin-1 noise
        tscii = "§" + "ÀÁÂÃÄÅÆÇÈÉÊËÌÍÎÏÐÑÒÓÔÕÖØÙÚÛÜÝÞß" * 3 + " text"
        self.assertEqual(detect_garbled_text(tscii)[0], "tamil_legacy_font")
        # Orphan Unicode Tamil vowel signs at word starts
        orphan_ta = "தமிழ் \u0bbe\u0b95 \u0bc0\u0b95 \u0bbf\u0b95 \u0bcd\u0b95 \u0bc7\u0b95 \u0bc8\u0b95 \u0bca\u0b95 " * 3
        self.assertEqual(detect_garbled_text(orphan_ta)[0], "tamil_legacy_font")

    def test_citation_verification_and_support_downgrade(self):
        import json
        from judgments import GOOD_LAW_DISCLAIMER, answer_judgment_question, generate_overview, verify_citations

        paras = [
            {"page_num": 1, "para_num": 1, "doc_para_label": "1.", "text": "The appellant challenged the eviction order dated 10 January 2023."},
            {"page_num": 1, "para_num": 2, "doc_para_label": "2.", "text": "Held by the majority: the appeal is allowed and eviction is set aside."},
            {"page_num": 2, "para_num": 3, "doc_para_label": "3.", "text": "Justice X (dissenting): I respectfully differ and would dismiss the appeal."},
        ]
        # Exact + smart-quote normalized match + adjacent ±1 match + fabricated quote rejected
        checked = verify_citations([
            {"page_num": 1, "para_num": 2, "quote": "“the appeal is allowed and eviction is set aside”"},
            {"page_num": 1, "para_num": 1, "quote": "appeal is allowed and eviction is set aside"},
            {"page_num": 2, "para_num": 3, "quote": "this sentence was completely fabricated by the model"},
        ], paras)
        self.assertTrue(checked[0]["verified"])
        self.assertTrue(checked[1]["verified"])
        self.assertEqual(checked[1]["para_num"], 2)  # resolved to ±1 adjacent para on same page
        self.assertFalse(checked[2]["verified"])
        # Ligature (ﬁ) + kerning split normalization
        lig_para = [{"page_num": 1, "para_num": 1, "text": "The categoric \ufb01 nding of the H igh Court was di\ufb03cult."}]
        self.assertTrue(verify_citations([{"page_num": 1, "para_num": 1, "quote": "categoric finding of the High Court was difficult"}], lig_para)[0]["verified"])

        # Speaker mismatch downgrades status to uncertain
        class FakeNim:
            def __init__(self, replies):
                self.replies = list(replies)
                self.captured_prompts = []
                self.chat = self
                self.completions = self

            def create(self, **kwargs):
                self.captured_prompts.append(kwargs["messages"])
                txt = self.replies.pop(0)
                return type("R", (), {"choices": [type("C", (), {"message": type("M", (), {"content": txt})()})()]})()

        nim = FakeNim([
            json.dumps({
                "answered": True,
                "answer": "The court dismissed the appeal.",
                "speaker_type": "court_finding",
                "citations": [{"page_num": 2, "para_num": 3, "quote": "I respectfully differ and would dismiss the appeal."}],
            }),
            json.dumps({"supports": "no", "speaker_mismatch": True, "note": "Quote is from dissent, not majority."}),
        ])
        out = answer_judgment_question(nim, "m1", "m2", paras, "What did the court decide?")
        self.assertEqual(out["status"], "uncertain")
        self.assertTrue(out["support_check"]["speaker_mismatch"])
        self.assertEqual(out["disclaimer"], GOOD_LAW_DISCLAIMER)
        # Prompt injection boundary present
        self.assertIn("<DOCUMENT_DATA>", nim.captured_prompts[0][1]["content"])

        # Fabricated citation with no verified match -> not_in_document
        nim2 = FakeNim([
            json.dumps({
                "answered": True,
                "answer": "The fine was Rs. 50000.",
                "speaker_type": "court_finding",
                "citations": [{"page_num": 1, "para_num": 1, "quote": "The fine was Rs. 50000."}],
            }),
        ])
        out2 = answer_judgment_question(nim2, "m1", "m2", paras, "What was the fine?")
        self.assertEqual(out2["status"], "not_in_document")

        # Overview endpoints require auth + log hygiene
        client = TestClient(api.app)
        self.assertEqual(client.post("/judgments/overview", json={"paragraphs": paras}).status_code, 401)
        self.assertEqual(client.post("/judgments/ask", json={"question": "outcome?", "paragraphs": paras}).status_code, 401)

        # Long judgment map-reduce reports unread ranges honestly (never silently skipped)
        long_paras = [
            {"page_num": i, "para_num": i, "doc_para_label": f"{i}.", "text": f"Paragraph {i}. " + ("Legal reasoning text. " * 220)}
            for i in range(1, 60)
        ]
        replies_mr = [f"Notes part {k}" for k in range(12)] + [json.dumps({
            "court": "Supreme Court", "date": "not found", "parties": "A vs B",
            "issues": ["Issue 1"], "decision": "Dismissed", "reasoning": "Because X",
            "party_arguments": "not found", "dissent_or_concurrence": "not found",
        })]
        nim_mr = FakeNim(replies_mr)
        ov = generate_overview(nim_mr, "m1", "m2", long_paras)
        self.assertFalse(ov["coverage"]["complete"])
        self.assertTrue(len(ov["coverage"]["unread_ranges"]) > 0)
        self.assertEqual(ov["disclaimer"], GOOD_LAW_DISCLAIMER)


if __name__ == "__main__":
    unittest.main()
