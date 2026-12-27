"""python -m unittest test_rag"""
import json, tempfile, unittest
from pathlib import Path
import numpy as np
from rag import Index


class SearchTest(unittest.TestCase):
    def test_section_and_keywords(self):
        with tempfile.TemporaryDirectory() as tmp:
            docs = [
                "303. Theft. Whoever commits theft shall be punished.",
                "21. Protection of life and liberty.",
                "5. Extension of prescribed period in certain cases.",
                "5. Definitions and general rules.",
            ]
            Path(tmp, "documents.json").write_text(json.dumps(docs))
            Path(tmp, "metadata.json").write_text(json.dumps([
                {"file": "BNS_2023.md"},
                {"file": "constitution.md"},
                {"file": "A1963-36.pdf"},
                {"file": "BNS_2023.md"},
            ]))
            np.save(Path(tmp, "embeddings.npy"), np.eye(4))
            index = Index(tmp, embed=lambda _: [0, 0, 0, 0])
            self.assertEqual(index.search("BNS section 303")[0][0], docs[0])
            self.assertEqual(index.search("life and liberty")[0][0], docs[1])
            self.assertEqual(index.search("limitation period section 5")[0][0], docs[2])
            self.assertEqual(index.search("zzzz"), [])
