# Run Sattam AI on your laptop

Needs Python 3.11, Flutter (Dart 3.10.7 or newer), an NVIDIA API key and your Supabase URL and anon key.

## 1. Database (once)
Supabase → SQL Editor → run `sattam_app/supabase/supabase_security.sql`. The `cases` and `evidence` tables need
`supabase_cases_setup.sql` and `supabase_setup.sql` from the same folder. Then delete any older, looser policies.

## 2. Backend
    cd scripts/ai_backend
    python -m venv .venv
    .venv\Scripts\activate          # Mac/Linux: source .venv/bin/activate
    pip install -r requirements.txt
    copy .env.example .env          # Mac/Linux: cp
Fill in `NVIDIA_API_KEY`, `SUPABASE_URL`, `SUPABASE_ANON_KEY` in `.env`, then:

    python -m unittest test_rag test_api
    python eval_retrieval.py
    uvicorn api:app --host 0.0.0.0 --port 8000
Open http://127.0.0.1:8000/ready. It should show `"ready": true`. The first start downloads the search model.

## 3. App
    cd sattam_app
    flutter pub get
    flutter run --dart-define=BACKEND_API_URL=http://10.0.2.2:8000
`10.0.2.2` is for the Android emulator. This plain http address is for local testing only.
On a real phone use your laptop's Wi-Fi IP, e.g. `http://192.168.1.5:8000`.

## 4. Datasets
| What | Link |
|---|---|
| BNS, BNSS, BSA (official) | https://www.mha.gov.in/en/commoncontent/new-criminal-laws |
| Central Acts (official) | https://www.indiacode.nic.in |
| IPC to BNS mapping (community) | https://huggingface.co/datasets/nandhakumarg/IPC_and_BNS_transformation |
| Constitution JSON (community) | https://raw.githubusercontent.com/Yash-Handa/The_Constitution_Of_India/master/constitution_of_india.json |
| IPC JSON (community, old law) | https://raw.githubusercontent.com/civictech-India/Indian-Law-Penal-Code-Json/master/ipc.json |

Check community data against official text. The index takes PDF, MD and TXT, not JSON.

## 5. Add documents to the search
Put PDFs in a `books` folder at the project root, then from `scripts/ai_backend`:

    python build_index.py ../../books ../../datasets/criminal ../../datasets/constitution
A backup is saved to `datasets/numpy_db_backup` (the previous run's backup is overwritten).
Run `python eval_retrieval.py` again, then restart the server.

## 6. Measure search quality
    python eval_score.py
Keyword-only baseline on the shipped index: 3/14 before Act names were added. Add more questions to `eval_questions.json`.
The shipped BNS PDF text lost its spaces, so run section 5 to add `BNS_2023.md`, then score again.
