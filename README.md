# SattamAI (சட்டம்AI)

<p align="center">
  <img src="sattam_app/assets/images/app_icon.jpeg" alt="SattamAI Logo" width="120" />
</p>

<p align="center">
  <strong>AI-powered Indian legal assistant, case tracker, document generator, and evidence locker.</strong>
</p>

---

## Overview

**SattamAI** is a cross-platform Flutter application paired with a Python FastAPI RAG (Retrieval-Augmented Generation) backend powered by NVIDIA NIM and a prebuilt local hybrid search index (`datasets/numpy_db`, 24,702 chunks). It helps users explore Indian statutes, ask grounded legal questions in English, Tamil, or Tanglish, draft PDF legal documents, store incident evidence behind biometric/PIN authentication, track court cases, and browse lawyers.

## Features (Implemented)

- **Grounded AI Legal Chat (`sattam_app/lib/screens/chat_screen.dart`, `scripts/ai_backend/api.py`):**
  - Streaming SSE responses (`POST /chat/stream`) with live status progress, cited legal sources, optional thinking events, and image attachment support (JPEG/PNG/WEBP, up to 5 MB).
  - Non-streaming endpoint (`POST /chat`) and Supabase JWT authentication (`verify_user`) with per-user rate limiting.
  - Direct Act + section lookup with multi-chunk continuation (`_find_section_chunks`, up to 6 consecutive chunks), explicit refusal without calling the LLM when a section is missing, and an incomplete-section warning when a section hits the chunk limit or EOF.
  - Incident-date routing for criminal law: before 1 July 2024 uses IPC (`Indian_Penal_Code.md`); on or after 1 July 2024 uses BNS (`BNS_2023.md`).
  - Sourced RBI circular note (`RBI/2011-12/251`, `DBOD.AML BC.No.47/14.01.001/2011-12`, 4 November 2011) injected into cheque bounce context for 3-month cheque validity.
  - Translation guard (`to_english`) that rejects translations adding numbers not present in the input.
- **Offline Indian Laws Directory (`sattam_app/assets/laws_database.json`):** Searchable acts and sections including BNS, IPC, BNSS, BSA, Constitution of India, and civil/family/consumer statutes.
- **Biometric & PIN Evidence Locker (`sattam_app/lib/screens/evidence_locker/`):** Local PIN + `local_auth` fingerprint/biometric gate, camera/file/audio capture, and private Supabase Storage bucket `evidence_files`.
- **Legal Document PDF Generator (`POST /generate_document`):** Generates downloadable PDF documents via ReportLab on the backend (`scripts/ai_backend/pdf_generator.py`) and Flutter `pdf` / `printing` on the client.
- **Case Tracker & Notifications:** Track personal cases, hearing dates, and notifications via Supabase tables (`cases`, `notifications`).
- **Lawyer Directory & Consultation Requests:** Browse lawyers, submit Bar Council verification requests, and log consultation requests (`lawyers`, `consultations`).
- **Localization (6 Languages):** English (`en`), Tamil (`ta`), Hindi (`hi`), Bengali (`bn`), Telugu (`te`), and Marathi (`mr`).
- **UI & Onboarding:** Ivory/burgundy/gold theme with dark mode option, matched splash and onboarding screens with slide-to-start control, compact home language switcher, and grouped profile/settings screens.

## Tech Stack

### Client (`sattam_app`)
- **Framework:** Flutter 3.50.1 / Dart 3.14.0 (`pubspec.yaml` SDK constraint `^3.10.7`, version `1.0.0+1`)
- **Platforms:** Android, iOS, Web, Windows, macOS, Linux
- **Key Packages:** `supabase_flutter`, `google_sign_in`, `local_auth`, `http`, `flutter_markdown`, `flutter_markdown_plus`, `pdf`, `printing`, `camera`, `record`, `file_picker`, `image_picker`, `shared_preferences`, `google_fonts`, `url_launcher`, `permission_handler`, `crypto`

### AI Backend (`scripts/ai_backend`)
- **Framework:** Python 3.11+ (3.12 tested), FastAPI `0.115.6`, Uvicorn, Gunicorn
- **Hybrid Search (`rag.py`):** `fastembed` (`sentence-transformers/all-MiniLM-L6-v2` embeddings) + BM25 + Act/section heading boosting + TOC down-ranking over `datasets/numpy_db` (24,702 chunks, `(24702, 384) float32`)
- **Models (NVIDIA NIM OpenAI-compatible API):**
  - `PRIMARY_MODEL`: `nvidia/nemotron-3.5-super-vl-120b-a12b`
  - `FALLBACK_MODEL`: `qwen/qwen4-35b-a3b`
  - `TRANSLATE_MODEL`: `qwen/qwen4-35b-a3b`
- **PDF Engine:** ReportLab `4.2.5`

### Cloud & Database (`supabase/`)
- **Supabase:** Auth, PostgreSQL (RLS enabled), Storage bucket `evidence_files` (`public: false`)
- **Tables:** `profiles`, `cases`, `chat_sessions`, `messages`, `lawyers`, `consultations`, `evidence`, `notifications`
- **SQL files:** `supabase/supabase_setup.sql`, `supabase/supabase_cases_setup.sql`, `supabase/supabase_security.sql`, `supabase/remote_schema.sql`

## Prerequisites

- **Flutter SDK** (`^3.10.7` Dart constraint; built/verified with Flutter `3.50.1`)
- **Python** `3.11+` (verified with `3.12.10`)
- **NVIDIA NIM API key** ([NVIDIA Build](https://build.nvidia.com))
- **Supabase project** with the SQL scripts in `supabase/` applied and a private `evidence_files` bucket
- **Docker** (optional, for containerized backend deployment)

## Installation & Configuration

### 1. AI Backend (`scripts/ai_backend`)

```bash
cd scripts/ai_backend
python -m venv venv
# Windows:
.\venv\Scripts\activate
# macOS/Linux:
source venv/bin/activate

pip install -r requirements.txt
cp .env.example .env
```

Set the required values in `scripts/ai_backend/.env` (never commit `.env`):

| Variable | Purpose |
| :--- | :--- |
| `NVIDIA_API_KEY` | Required for answer generation and non-English query translation |
| `SUPABASE_URL` | Required to validate signed-in user JWTs |
| `SUPABASE_ANON_KEY` | Required to validate signed-in user JWTs |
| `API_AUTH_TOKEN` | Optional server-to-server Bearer token |
| `NUMPY_DB_DIR` | Path to hybrid index (`../../datasets/numpy_db` locally, `/app/datasets/numpy_db` in Docker) |
| `ALLOWED_ORIGINS` | Comma-separated CORS origins (avoid `*` in production) |
| `RATE_LIMIT_PER_MINUTE` | Per-user request limit (`30` default) |
| `PRIMARY_MODEL`, `FALLBACK_MODEL`, `TRANSLATE_MODEL` | Optional NVIDIA NIM model overrides |
| `ENABLE_DOCS` | Set `true` in local dev to enable `/docs` |

Run locally:

```bash
uvicorn api:app --reload --host 127.0.0.1 --port 8000
```

### 2. Docker (Backend)

```bash
cp .env.example .env   # fill in real values
docker compose up --build -d
curl http://127.0.0.1:8000/
```

The container (`sattam-ai-backend:2.0.0`) runs Gunicorn + UvicornWorker as non-root user `sattam` with `read_only: true`, `cap_drop: [ALL]`, `no-new-privileges:true`, and bundles `datasets/numpy_db/` and the `fastembed` model cache.

### 3. Flutter Client (`sattam_app`)

```bash
cd sattam_app
flutter pub get
flutter run -d android --dart-define=BACKEND_API_URL=https://your-backend.example.com
```

Supported `--dart-define` overrides in code:
- `BACKEND_API_URL` (defaults to `https://sattam-ai-qr4d.onrender.com`)
- `SUPABASE_URL` / `SUPABASE_ANON_KEY` (override the default public client config in `supabase_service.dart`)
- `GOOGLE_WEB_CLIENT_ID` / `GOOGLE_IOS_CLIENT_ID`

## API Endpoints

| Method & Path | Auth | Description |
| :--- | :--- | :--- |
| `GET /` | Public | Health check (`vectorstore_ready`, `streaming`) |
| `GET /ready` | Public | Readiness check (`index`, `nim_client`, Supabase env) |
| `POST /chat` | Bearer JWT / `API_AUTH_TOKEN` | Non-streaming grounded legal Q&A |
| `POST /chat/stream` | Bearer JWT / `API_AUTH_TOKEN` | SSE streaming Q&A with progress, sources, optional thinking tokens |
| `POST /generate_document` | Bearer JWT / `API_AUTH_TOKEN` | Generates a downloadable legal PDF |

## Project Structure

```text
Sattam-AI/
├── datasets/
│   ├── constitution/           # Constitution of India markdown source
│   ├── criminal/               # BNS_2023.md, Indian_Penal_Code.md
│   ├── metadata/               # Dataset metadata JSON files
│   └── numpy_db/               # Prebuilt hybrid index (24,702 chunks)
├── docs/                       # Architecture, specs, and design documentation
├── sattam_app/                 # Flutter cross-platform application
│   ├── android/ ios/ web/ windows/ macos/ linux/
│   ├── assets/                 # Offline laws JSON & app images
│   ├── lib/
│   │   ├── data/               # Local seed/reference data
│   │   ├── l10n/               # ARB & generated localizations (6 languages)
│   │   ├── models/             # Data models
│   │   ├── screens/            # App screens & evidence locker
│   │   ├── services/           # Supabase, evidence, case, PDF, law, notification services
│   │   ├── theme/              # Theme palette & typography
│   │   └── widgets/            # Shared UI components
│   ├── test/                   # Flutter widget tests
│   └── pubspec.yaml
├── scripts/
│   ├── ai_backend/             # FastAPI backend, rag.py, prompts, evals & unit tests
│   └── data_collection/        # Corpus collection and preprocessing utilities
├── supabase/                   # SQL schema, security policies, and remote schema snapshot
├── Dockerfile
├── docker-compose.yml
├── .env.example
├── LAUNCH_CHECKLIST.md
├── PROJECT_PROMPT.md
├── RUN_GUIDE.md
├── LICENSE
└── README.md
```

## Testing

### Backend Unit Tests
```bash
cd scripts/ai_backend
python -m unittest test_rag test_api -v
```

### Retrieval Evaluation
```bash
cd scripts/ai_backend
python eval_score.py           # full vector + BM25 eval (eval_questions.json)
python eval_score.py keyword   # keyword-only eval (no model download)
```

### Flutter Analysis & Tests
```bash
cd sattam_app
flutter analyze
flutter test
```

## Build & Releases

### Android APK (Release)
```bash
cd sattam_app
flutter build apk --release \
  --dart-define=BACKEND_API_URL=https://your-backend.example.com
```
Output: `sattam_app/build/app/outputs/flutter-apk/app-release.apk`

Without a release keystore (`android/key.properties`), the APK is **debug-signed** for testing/sideloading only. Prebuilt APKs are available on the [GitHub Releases](https://github.com/nfsprogramming/Sattam-AI/releases) page.

### Windows Desktop (Release)
```bash
cd sattam_app
flutter build windows --release
```

## Known Limitations

- **Educational tool, not legal advice:** Verify statutory text, amendments, and court procedure with a qualified advocate or District Legal Services Authority (DLSA).
- **Long sections:** Direct section lookup follows up to 6 consecutive chunks (`max_chunks=6`); longer sections (such as Contract Act §73 or BNS §318 with illustrations) return an explicit incomplete-text warning rather than guessing missing clauses.
- **Tamil generation quirks:** Occasional minor script/word typos or rare repetition loops have been observed from the upstream LLM on Tamil responses.
- **Legacy backend scripts:** Older Chroma/LangChain prototype scripts remain in `scripts/ai_backend/` (unused by `api.py` and `Dockerfile`).
- **Signing:** Release keystore is not stored in this repository; release APKs built without one are debug-signed.

## Contributing

1. Fork the repository and create a feature branch.
2. Make focused changes and run `flutter analyze`, `flutter test`, and `python -m unittest test_rag test_api -v`.
3. Never commit `.env` files, keystores, or real user data.
4. Open a pull request describing what changed and how it was tested.

## License

Licensed under the [MIT License](LICENSE). Copyright (c) 2026 Mohamed Nifras S S.
