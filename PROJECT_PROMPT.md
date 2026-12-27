# Prompt to paste into an AI assistant (attach this zip)

This is Sattam AI: a Flutter app (`sattam_app`), a FastAPI backend (`scripts/ai_backend`) and Supabase.
Read `RUN_GUIDE.md` first. The chat, translation and document prompts are in `scripts/ai_backend/prompts`
(the short translation prompt is in `api.py`).

My error or request: [paste here]

Rules: fix the cause with the smallest change, run `python -m unittest test_rag test_api` after backend changes,
never put secret keys in the app or the code, and say plainly what you could not test.

Known gaps: lawyers are not notified of bookings, some new screen text is English only,
release signing needs my own key, rate limits reset on restart, and chat accuracy has not been evaluated.
