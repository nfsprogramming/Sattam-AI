"""Quick retrieval check: python eval_retrieval.py"""
from pathlib import Path
from rag import Index

index = Index(Path(__file__).resolve().parents[2] / "datasets" / "numpy_db")
for question in ["What is the punishment for theft under BNS 303?", "Article 21 of the Constitution",
                 "How do I file a consumer complaint?", "protection order for domestic violence",
                 "cheque bounce section 138", "How to file an RTI application?"]:
    print("\n" + question)
    for text, meta in index.search(question, k=3):
        print(f"  {meta['file']} p{meta['page']}: {' '.join(text.split())[:110]}")
