"""Hybrid legal search: meaning (vectors) + exact words (BM25) + section numbers."""
import gc
import json
import math
import os
import re
from array import array
from collections import Counter, defaultdict

import numpy as np

MODEL = "sentence-transformers/all-MiniLM-L6-v2"
ACTS = {
    "bns": "nyaya|bns", "bnss": "nagarik|bnss", "bsa": "sakshya|bsa", "ipc": "penal_code|ipc",
    "constitution": "constitution", "article": "constitution", "consumer": "cp act|cpa|consumer",
    "rti": "aa2005|information act|right to information", "limitation": "limitation", "contract": "contract",
    "hindu marriage": "hindu marriage", "domestic": "domestic", "negotiable": "negotiable",
    "cheque": "negotiable", "motor": "motor", "harassment": "harassment", "workplace": "harassment",
    "it act": "information technology", "information technology": "information technology",
    "shops": "shops", "special marriage": "special marriage",
}
GAZETTE_HEADER = re.compile(r"the gazette of india|sec\.\s*1\]|extraordinary\s*\[part", re.I)


def _strip_headers(doc: str) -> str:
    return "\n".join(line for line in doc.splitlines() if not GAZETTE_HEADER.search(line))


def is_toc(text: str) -> bool:
    """Detect table-of-contents / arrangement-of-sections chunks."""
    t = " ".join(text.split())
    if re.search(r"ARRANGEMENT OF SECTIONS|TABLE OF CONTENTS", t, re.I):
        return True
    short_entries = re.findall(r"(?:^|\s)\d{1,4}[A-Z]?\.\s+[A-Z][^.;—―()]{2,65}\.", t)
    return len(short_entries) >= 5 and "(1)" not in t and "shall be" not in t.lower() and "means " not in t.lower()
STOP = set("the a an of to in is are for and or on by be with what how my me i can do if under it this that".split())


def tokens(text):
    return [t for t in re.findall(r"[a-z0-9]+", text.lower()) if t not in STOP]


class Index:
    def __init__(self, folder, embed=None):
        def load(name):
            with open(os.path.join(folder, name), encoding="utf-8") as f:
                return json.load(f)

        self.docs, self.meta = load("documents.json"), load("metadata.json")
        v = np.load(os.path.join(folder, "embeddings.npy"))
        if v.dtype != np.float32:
            v = v.astype("float32")
        if not len(v) == len(self.docs) == len(self.meta):
            raise ValueError("Index files do not match")
        names = os.path.join(os.path.dirname(__file__), "act_names.json")
        with open(names, encoding="utf-8") as f:
            self.names = json.load(f)
        norms = np.linalg.norm(v, axis=1, keepdims=True)
        norms += 1e-9
        v /= norms
        self.vectors = v
        del norms
        # Store postings as compact C arrays (6 bytes/entry vs ~112 bytes for Python tuples)
        postings = {}
        lengths = []
        for i, doc in enumerate(self.docs):
            words = Counter(tokens(f"{self.name(self.meta[i])} {doc}"))
            lengths.append(sum(words.values()))
            for word, n in words.items():
                pair = postings.get(word)
                if pair is None:
                    pair = (array("I"), array("H"))
                    postings[word] = pair
                pair[0].append(i)
                pair[1].append(n if n < 65535 else 65535)
        self.postings = postings
        self.lengths = np.array(lengths, dtype="float32")
        del lengths
        gc.collect()
        if embed is None:
            from fastembed import TextEmbedding
            model = TextEmbedding(MODEL, threads=1)
            embed = lambda text: next(iter(model.embed([text])))
        self.embed = embed
        gc.collect()

    def name(self, meta):
        return self.names.get(meta.get("file", ""), meta.get("file", "Unknown"))

    def keyword(self, query):
        scores = np.zeros(len(self.docs), dtype="float32")
        avg = self.lengths.mean() or 1
        for word in set(tokens(query)):
            hits = self.postings.get(word)
            if not hits:
                continue
            ids, cnts = hits
            idf = math.log(1 + (len(self.docs) - len(ids) + 0.5) / (len(ids) + 0.5))
            for i, n in zip(ids, cnts):
                scores[i] += idf * n * 2.5 / (n + 1.5 * (0.25 + 0.75 * self.lengths[i] / avg))
        return scores

    def search(self, query, k=6):
        q = np.asarray(self.embed(query), dtype="float32")
        cosine = self.vectors @ (q / (np.linalg.norm(q) + 1e-9))
        fused = defaultdict(float)
        for scores, floor in ((cosine, 0.2), (self.keyword(query), 0.0)):
            for rank, i in enumerate(np.argsort(scores)[::-1][:40]):
                if scores[i] > floor:
                    fused[int(i)] += 1 / (60 + rank)
        # Boost chunks matching explicitly requested Act names and section/article headings.
        q_low = query.lower()
        wanted = [p for key, p in ACTS.items() if re.search(rf"\b{re.escape(key)}\b", q_low)]
        number = re.search(r"\b(?:section|sec\.?|article|u/s|bns|bnss|bsa|ipc)\s*(\d+[a-z]?)\b", q_low)
        heading = (
            re.compile(
                rf"(?:(?:^|\n)[#*\s]*(?:section\s+|article\s+)?|(?<=[.;:\-\)\]])\s+){re.escape(number[1])}\s*[.\-:]\s*[A-Za-z]",
                re.I,
            )
            if number
            else None
        )
        if wanted or heading:
            for i, doc in enumerate(self.docs):
                name = f"{self.name(self.meta[i])} {self.meta[i].get('file', '')}".lower()
                act_match = bool(wanted) and any(re.search(p, name) for p in wanted)
                if act_match:
                    fused[i] += 0.015
                if heading and (not wanted or act_match):
                    cleaned = _strip_headers(doc)
                    if heading.search(cleaned):
                        fused[i] += 0.05 if act_match else 0.01
        # Down-rank table-of-contents chunks so substantive section text ranks above them.
        for i in list(fused):
            if is_toc(self.docs[i]):
                fused[i] -= 0.025
        results, seen = [], set()
        for i in sorted(fused, key=fused.get, reverse=True):
            key = self.docs[i][:200]
            if key not in seen:
                seen.add(key)
                results.append((self.docs[i], self.meta[i]))
            if len(results) == k:
                break
        return results
