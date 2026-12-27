"""Add PDFs, .md or .txt files to the index. Existing files are kept; same file names are replaced.
usage: python build_index.py ../../books ../../datasets/criminal ../../datasets/constitution"""
import json
import re
import shutil
import sys
from pathlib import Path

import numpy as np

from rag import MODEL

DB = Path(__file__).resolve().parents[2] / "datasets" / "numpy_db"


def chunks(text, size=1200, overlap=200):
    """Split at section headings where possible, with overlap inside long sections."""
    for part in re.split(r"\n(?=[#*\s]*(?:Section\s+|Article\s+)?\d+[A-Z]?\.\s)", text):
        for start in range(0, len(part), size - overlap):
            piece = part[start:start + size].strip()
            if len(piece) > 50:
                yield piece


def pages(path):
    if path.suffix.lower() == ".pdf":
        from pypdf import PdfReader
        for number, page in enumerate(PdfReader(path).pages, 1):
            yield number, page.extract_text() or ""
    else:
        yield 1, path.read_text(encoding="utf-8", errors="ignore")


def main(folders):
    from fastembed import TextEmbedding
    files = [p for f in folders for p in sorted(Path(f).rglob("*")) if p.suffix.lower() in {".pdf", ".md", ".txt"}]
    docs, meta = [], []
    for path in files:
        before = len(docs)
        try:
            for number, text in pages(path):
                for piece in chunks(text):
                    docs.append(piece)
                    meta.append({"file": path.name, "page": number})
        except Exception as error:
            print("SKIPPED", path.name, error)
        print(f"{path.name}: {len(docs) - before} chunks" + ("  (no text, needs OCR?)" if len(docs) == before else ""))
    if not docs:
        sys.exit("Nothing to add.")
    new = np.array(list(TextEmbedding(MODEL).embed(docs, batch_size=32)), dtype="float32")
    if (DB / "embeddings.npy").exists():
        shutil.copytree(DB, DB.with_name("numpy_db_backup"), dirs_exist_ok=True)
        old_docs = json.loads((DB / "documents.json").read_text(encoding="utf-8"))
        old_meta = json.loads((DB / "metadata.json").read_text(encoding="utf-8"))
        names = {m["file"] for m in meta}
        keep = [i for i, m in enumerate(old_meta) if m["file"] not in names]
        new = np.vstack([np.load(DB / "embeddings.npy")[keep], new])
        docs = [old_docs[i] for i in keep] + docs
        meta = [old_meta[i] for i in keep] + meta
    DB.mkdir(parents=True, exist_ok=True)
    np.save(DB / "embeddings.npy", new)
    (DB / "documents.json").write_text(json.dumps(docs), encoding="utf-8")
    (DB / "metadata.json").write_text(json.dumps(meta), encoding="utf-8")
    print("Index now has", len(docs), "chunks")


if __name__ == "__main__":
    main(sys.argv[1:] or sys.exit(__doc__))
