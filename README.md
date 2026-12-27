# SattamAI (சட்டம்AI)

<p align="center">
  <img src="sattam_app/assets/images/app_icon.jpeg" alt="SattamAI Logo" width="120" />
</p>

<p align="center">
  <strong>AI-powered Indian legal assistant, Judgment Q&amp;A, case tracker, document generator, and evidence locker.</strong>
</p>

---

## Overview

**SattamAI** is a cross-platform Flutter application paired with a Python FastAPI RAG (Retrieval-Augmented Generation) backend powered by NVIDIA NIM and a prebuilt hybrid search index (`datasets/numpy_db`, 24,702 chunks). It helps users explore Indian statutes, ask grounded legal questions in English, Tamil, or Tanglish, upload text-based judgment PDFs for cited Q&A, draft legal PDFs, store incident evidence behind biometric/PIN lock, track court cases with opt-in lawyer sharing, and browse verified lawyers.

## Features (Implemented)

- **Grounded AI Legal Chat (`sattam_app/lib/screens/chat_screen.dart`, `scripts/ai_backend/api.py`):**
  - Streaming SSE responses (`POST /chat/stream`) with live status progress, cited legal sources, optional thinking tokens, and image attachments (JPEG/PNG/WEBP, up to 5 MB).
  - Non-streaming endpoint (`POST /chat`), Supabase JWT auth (`verify_user`), and per-user rate limiting.
  - Direct Act + section lookup with multi-chunk continuation, explicit refusal when a section is missing, and incomplete-section warnings when cut off.
  - Incident-date routing: before 1 July 2024 uses IPC (`Indian_Penal_Code.md`); on or after 1 July 2024 uses BNS (`BNS_2023.md`).
  - Sourced RBI circular note (`RBI/2011-12/251`, 4 November 2011) injected for 3-month cheque validity on cheque-bounce queries.
  - Translation guard (`to_english`) rejecting translations that add numbers not in the input.
  - ChatGPT/Claude-style layout with inline follow-up suggestions, icon-only actions (`Save`/`Copy`), synchronous send guard with HTTP cancel on Stop, and `ValueListenableBuilder` input bar so typing never rebuilds the message list.
  - Explicit AI consent dialog (`ai_consent_dialog.dart`) before the first message, PDF form, or judgment request is sent to the backend and external AI provider.
- **Ask AI About a Judgment (`sattam_app/lib/screens/judgment_qa_screen.dart`, `scripts/ai_backend/judgments.py`):**
  - Upload text-based PDFs (max `10 MB`, `150` pages, no OCR) with scanned, encrypted, garbled, and legacy Tamil font rejection.
  - Generates structured overview (`court`, `date`, `parties`, `issues`, `decision`, `reasoning`, `party_arguments`, `dissent_or_concurrence`) using `"not found"` instead of guessing and explicit unread-page coverage.
  - Cited Q&A with clickable `Page X, Para Y` chips revealing the original PDF paragraph, server-side verbatim + speaker/support verification (`NFKC` ligature and SCR kerning handling), and fixed good-law disclaimer.
  - Private per-user persistence in `judgment_files` + `judgments` / `judgment_paragraphs` / `judgment_qa`, bookmarks for judgments and answers, and retry-safe storage-first deletion.
- **Privacy & Data Controls:**
  - Per-user Row Level Security (RLS) on all Supabase tables and private storage buckets (`evidence_files`, `judgment_files`).
  - Delete individual chats, cases, evidence files, judgments, answers, or the entire account (`DELETE /account` + `sattam_app/web/delete-account.html`).
  - `Change Password` wired to Supabase `resetPasswordForEmail`.
  - Plain-language privacy policy (`legal_document_screen.dart`) disclosing Supabase, Render, NVIDIA NIM, and Google, with contact `support.sattam.ai@gmail.com`.
- **Opt-In Case Sharing & Lawyer Verification Only Admin:**
  - `supabase/supabase_case_sharing.sql` (local migration, ready to apply): `public.case_shares` (off by default) lets users grant read-only `SELECT` access on case details (`title`, `status`, `next_hearing`, `description`) solely to a verified lawyer they choose, with instant revocation. Chats, evidence, and judgments stay private.
  - `SharedCasesScreen` (verified lawyers only) and `AdminLawyersScreen` (in-app `admin` role strictly limited to verifying/rejecting lawyer applications via `admin_review_lawyer`, with zero RLS access to users' cases, chats, evidence, or judgments).
  - Lawyers directory (`lawyers_screen.dart`) displays verified lawyers from Supabase only (no mock entries).
- **Offline Indian Laws Directory (`sattam_app/assets/laws_database.json`):** Searchable acts and sections.
- **Biometric & PIN Evidence Locker (`sattam_app/lib/screens/evidence_locker/`):** Local PIN hash + `local_auth` gate, file/camera/audio capture, and 1-hour signed URLs from private `evidence_files`.
- **Legal Document PDF Generator (`POST /generate_document`):** ReportLab backend PDFs and Flutter `pdf`/`printing`.
- **Case Tracker, Notifications & Localization (6 languages):** `en`, `ta`, `hi`, `bn`, `te`, `mr`.

## Tech Stack

### Client (`sattam_app`)
- **Framework:** Flutter / Dart (`pubspec.yaml` SDK constraint `^3.10.7`, version `1.0.0+1`)
- **Platforms:** Android, iOS, Web, Windows, macOS, Linux
- **Key Packages:** `supabase_flutter`, `google_sign_in`, `local_auth`, `http`, `flutter_markdown`, `flutter_markdown_plus`, `pdf`, `printing`, `camera`, `record`, `file_picker`, `image_picker`, `shared_preferences`, `google_fonts`, `url_launcher`, `permission_handler`, `crypto`

### AI Backend (`scripts/ai_backend`)
- **Runtime:** Python `3.12.10` (`.python-version`), FastAPI `0.115.6`, Uvicorn `0.32.1`, Gunicorn `23.0.0`
- **Hybrid Search (`rag.py`):** `fastembed==0.4.2` (`sentence-transformers/all-MiniLM-L6-v2`, `threads=1`) + compact `array('I')`/`array('H')` BM25 postings + Act/section boosting + TOC down-ranking over `datasets/numpy_db` (24,702 chunks)
- **PDF Processing:** `pypdf==5.1.0`, ReportLab `4.2.5`
- **Models (NVIDIA NIM OpenAI-compatible API):** `PRIMARY_MODEL`, `FALLBACK_MODEL`, `TRANSLATE_MODEL` (configurable via env vars)

### Cloud & Database (`supabase/`)
- **Supabase:** Auth (`on_auth_user_created` profile trigger), PostgreSQL with RLS enabled on all 11 tables, private storage buckets `evidence_files` and `judgment_files`
- **Live tables:** `profiles`, `cases`, `chat_sessions`, `messages`, `lawyers`, `consultations`, `evidence`, `notifications`, `judgments`, `judgment_paragraphs`, `judgment_qa`
- **Pending migration (local only):** `supabase/supabase_case_sharing.sql` (`case_shares` + `admin_review_lawyer`)

## Prerequisites

- **Flutter SDK** (`^3.10.7` Dart constraint)
- **Python** `3.12` (`fastembed==0.4.2` requires `<3.13`)
- **NVIDIA NIM API key** ([NVIDIA Build](https://build.nvidia.com))
- **Supabase project** with the SQL scripts in `supabase/` applied and private buckets `evidence_files` & `judgment_files`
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

Required environment variables (never commit `.env`):

| Variable | Purpose |
| :--- | :--- |
| `NVIDIA_API_KEY` | Answer generation, translation, and Judgment Q&A |
| `SUPABASE_URL` | User JWT verification, Storage cleanup, and Admin Auth deletion |
| `SUPABASE_ANON_KEY` | User JWT verification |
| `SUPABASE_SERVICE_ROLE_KEY` | Server-side `DELETE /account` storage cleanup and user deletion |
| `API_AUTH_TOKEN` | Optional server-to-server Bearer token |
| `NUMPY_DB_DIR` | Optional override for hybrid index path |
| `ALLOWED_ORIGINS` | Comma-separated CORS origins |
| `RATE_LIMIT_PER_MINUTE` | Per-user request limit (`30` default) |
| `ENABLE_DOCS` | Set `true` locally to expose `/docs` |

Run locally:

```bash
uvicorn api:app --reload --host 127.0.0.1 --port 8000
```

### 2. Docker (Backend)

```bash
cp .env.example .env
docker compose up --build -d
curl http://127.0.0.1:8000/ready
```

### 3. Flutter Client (`sattam_app`)

```bash
cd sattam_app
flutter pub get
flutter run -d android --dart-define=BACKEND_API_URL=https://sattam-ai-qr4d.onrender.com
```

Supported `--dart-define` overrides: `BACKEND_API_URL`, `SUPABASE_URL`, `SUPABASE_ANON_KEY`, `GOOGLE_WEB_CLIENT_ID`, `GOOGLE_IOS_CLIENT_ID`.

## API Endpoints

| Method & Path | Auth | Description |
| :--- | :--- | :--- |
| `GET /` | Public | Health check (`vectorstore_ready`, `streaming`) |
| `GET /ready` | Public | Readiness check (`index`, `nim_client`, `SUPABASE_URL`, `SUPABASE_ANON_KEY`) |
| `POST /chat` | Bearer JWT / token | Non-streaming grounded legal Q&A |
| `POST /chat/stream` | Bearer JWT / token | SSE streaming Q&A with progress, sources, and thinking tokens |
| `POST /generate_document` | Bearer JWT / token | Generates a downloadable legal PDF |
| `POST /judgments/extract` | Bearer JWT / token | Validates & extracts numbered pages/paragraphs from a PDF |
| `POST /judgments/overview` | Bearer JWT / token | Structured overview with explicit unread coverage |
| `POST /judgments/ask` | Bearer JWT / token | Cited Q&A with two-step server quote verification |
| `DELETE /account` | Bearer JWT | Deletes `evidence_files` & `judgment_files` objects, then `auth.users` |

## Project Structure

```text
Sattam-AI/
├── datasets/
│   ├── constitution/           # Constitution of India source
│   ├── criminal/               # BNS_2023.md, Indian_Penal_Code.md
│   ├── metadata/               # Dataset metadata JSON files
│   └── numpy_db/               # Prebuilt hybrid index (24,702 chunks)
├── docs/                       # Specs and architecture docs
├── sattam_app/                 # Flutter cross-platform application
│   ├── android/ ios/ web/ windows/ macos/ linux/
│   ├── assets/                 # Offline laws JSON & app images
│   ├── lib/                    # Models, l10n, screens, services, theme, widgets
│   ├── test/                   # Unit & widget tests
│   └── web/delete-account.html # Web account deletion request page
├── scripts/
│   ├── ai_backend/             # FastAPI backend, rag.py, judgments.py, prompts, evals & tests
│   └── data_collection/        # Corpus collection and preprocessing utilities
├── supabase/
│   ├── *.sql                   # Schema, privacy, profiles trigger, judgment Q&A, case sharing
│   └── tests/                  # Two-user RLS, cascade, and trigger SQL tests
├── Dockerfile
├── docker-compose.yml
├── .env.example
├── LICENSE
└── README.md
```

## Testing

### Backend Unit Tests
```bash
cd scripts/ai_backend
python -m unittest test_rag test_api test_judgments -v
```

### Flutter Analysis & Tests
```bash
cd sattam_app
flutter analyze --no-fatal-infos
flutter test
```

### Supabase RLS Tests
SQL verification scripts live in `supabase/tests/` (`rls_two_user_test.sql`, `test_profiles_trigger.sql`, `judgment_rls_two_user_test.sql`, `case_sharing_admin_rls_test.sql`). Each runs inside `BEGIN; ... ROLLBACK;`.

## Build & Releases

### Android APK (Release)
```bash
cd sattam_app
flutter build apk --release
```
Output: `sattam_app/build/app/outputs/flutter-apk/app-release.apk`

Without `android/key.properties`, the APK is **debug-signed** for testing/sideloading only. Prebuilt APKs are published on the [GitHub Releases](https://github.com/nfsprogramming/Sattam-AI/releases) page.

## Known Limitations

- **Educational tool, not legal advice:** Always verify statutory text, appeals, overruling, and procedure with a qualified advocate.
- **Third-party AI processing:** Backend sends chat/judgment requests to NVIDIA NIM (`integrate.api.nvidia.com`); confirm your NVIDIA API plan allows production use with personal data.
- **Platform-level access:** In-app `admin` accounts cannot read user data, while Supabase dashboard / `SUPABASE_SERVICE_ROLE_KEY` retain platform-level access for operations and account deletion.
- **Case sharing migration pending:** `supabase/supabase_case_sharing.sql` has been tested in local PGlite only and is not yet applied to production Supabase.
- **Evidence sharing:** Not yet included (case sharing shares case details only).
- **Render Free tier:** Sleeps when idle; first request after idle takes ~50–65 seconds to load the index.
- **Signing:** No release keystore is stored in the repository; release builds without `key.properties` are debug-signed.

## Contributing

1. Fork the repository and create a feature branch.
2. Run `flutter analyze --no-fatal-infos`, `flutter test`, and `python -m unittest test_rag test_api test_judgments -v`.
3. Never commit `.env` files, keystores, or real user data.
4. Open a pull request describing what changed and how it was verified.

## License

Licensed under the [MIT License](LICENSE). Copyright (c) 2026 Mohamed Nifras S S.
