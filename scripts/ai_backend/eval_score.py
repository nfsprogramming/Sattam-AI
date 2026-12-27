"""Share of questions where the right Act and substantive (non-TOC) section text are in the top 6.
python eval_score.py            (full search)
python eval_score.py keyword    (no model download)"""
import json, re, sys
from pathlib import Path
from rag import Index

GAZETTE_RE = re.compile(r"the gazette of india|sec\.\s*1\]|extraordinary\s*\[part", re.I)
FOOTNOTE_ENTRY_RE = re.compile(
    r"^\s*\d{1,3}\.\s*(?:subs\.|ins\.|omitted|rep\.|added|the words|for the words|now see)",
    re.I,
)


def is_toc(text: str) -> bool:
    """Detect TOC chunks without misclassifying substantive pages that have 5+ amendment footnotes."""
    t = " ".join(text.split())
    if re.search(r"ARRANGEMENT OF SECTIONS|TABLE OF CONTENTS", t, re.I):
        return True
    short_entries = [
        e for e in re.findall(r"(?:^|\s)\d{1,4}[A-Z]?\.\s+[A-Z][^.;—―()]{2,65}\.", t)
        if not FOOTNOTE_ENTRY_RE.match(e)
    ]
    return len(short_entries) >= 5 and "(1)" not in t and "shall be" not in t.lower() and "means " not in t.lower()


def strip_headers(text: str) -> str:
    return "\n".join(l for l in text.splitlines() if not GAZETTE_RE.search(l))


def has_substantive_section(text: str, section: str) -> bool:
    """True only when text is NOT TOC and actually heads/defines the requested section.
    Accepts —, ―, –, --, footnote prefixes like 6[66., no space (73.Compensation),
    inline headings, and Gazette two-column '173. (1)' starts; rejects amendment footnotes.
    """
    if is_toc(text):
        return False
    cleaned = strip_headers(text)
    sec = re.escape(section)
    pat = re.compile(
        rf"(?:^|[\s.;:\)\]])(?:\d{{1,2}}\[)?{sec}\.(?:"
        rf"\s*\(1\)\s+[A-Z]"
        rf"|\s*[A-Z][^—―–\n]{{0,140}}(?:—|―|–|--)"
        rf"|[A-Z][a-z]+"
        rf"|\s+[A-Z][^.\n]{{2,90}}\.(?:\s*\(\d\)|\s*—|\s*―|\s*–|\s*--|\s+[A-Z]))",
        re.I,
    )
    footnote_re = re.compile(r"^\s*(?:subs\.|ins\.|omitted|rep\.|added|the words|for the words|now see)", re.I)
    for m in pat.finditer(cleaned):
        prefix = cleaned[max(0, m.start() - 24):m.start()].lower()
        after = cleaned[m.start() + len(section) + 1:m.start() + len(section) + 40].lstrip(" .[]\t0123456789")
        if re.search(r"(?:under|of|in|to|see|by|with)\s+section\s*$", prefix):
            continue
        if footnote_re.search(after):
            continue
        return True
    return False


def score_questions(index, questions, translate=None):
    acts = hits = toc_only = 0
    rows = []
    for question, act, section in questions:
        q = translate(question) if translate else question
        found = index.search(q)
        right = [t for t, m in found if act.lower() in f"{index.name(m)} {m['file']}".lower()]
        body_ok = any(has_substantive_section(t, section) for t in right)
        toc_ok = any(is_toc(t) and re.search(rf"(^|\s){re.escape(section)}\.\s", t, re.I) for t in right)
        acts += bool(right)
        hits += body_ok
        toc_only += (not body_ok) and toc_ok
        rows.append((question, act, section, bool(right), body_ok, (not body_ok) and toc_ok))
    return acts, hits, toc_only, rows


if __name__ == "__main__":
    here = Path(__file__).resolve().parent
    embed = (lambda _: [0] * 384) if "keyword" in sys.argv else None
    index = Index(here.parents[1] / "datasets" / "numpy_db", embed=embed)
    questions = json.loads((here / "eval_questions.json").read_text(encoding="utf-8"))
    acts, hits, toc_only, rows = score_questions(index, questions)
    for question, _, _, right, body_ok, toc_ok in rows:
        if not body_ok:
            why = "(TOC only)" if toc_ok else ("(right Act)" if right else "(wrong Act)")
            print("MISS", why, question)
    print(f"Right Act: {acts}/{len(questions)}  Substantive section: {hits}/{len(questions)}  TOC-only: {toc_only}")
