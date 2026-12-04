# Codex task: finish ALL remaining code (stages 3 → 6 + production readiness)

Written 2026-12-04. Previous task list (parts A–E, stage 3 video/live) is DONE:
commits `093d3ab`, `d5fe6c6`, `f7321ba`, `e201211`, `3dbe991`. This file replaces it.
Work through parts **F → M in order**. Each part ends working, tested, documented and committed.

## 0. Rules (same as before — read first)

1. Read `AGENTS.md`, `CLAUDE.md`, `docs/PROGRESS.md`, `backend/README.md`, `teacher-panel/README.md`,
   `teacher-panel/AGENTS.md` (Next.js here is newer than your training data — read its bundled docs),
   `mobile/README.md`.
2. Small commits, English messages; update `docs/PROGRESS.md` (Uzbek) before every commit.
3. **Never commit `.env`, `.env.local`, keystores, signing keys or any secret.** Only variable names in docs and
   `*.env.example`. Check staged files before each commit.
4. Never break existing tests: backend `pytest` (108), panel `npm run test:e2e` (12), mobile `flutter analyze`
   + `flutter test` (18). Every part adds its own tests. Report real numbers; if something could not run, say so.
5. User-facing text is Uzbek (Latin): `mobile/lib/i18n/uz.dart`, `teacher-panel/src/lib/i18n/uz.ts`, backend error
   messages. Code/comments in English.
6. Minimal dependencies; justify each new one in the commit message. Cheapest options first.
7. Verify every external API (Payme, Click, Google ML Kit, Redis, GitHub Actions…) against official docs and put the
   doc URL in a comment next to the integration code. Do not rely on memory for signatures/field names.
8. Database changes only through new Alembic migrations (never edit the existing initial migration).
9. Every security-relevant action is audited via `app/services/audit.py` (follow existing `AuditEvent` style).
10. **Push**: `origin` = `https://github.com/sabdur4hmonov/onlinedarsuchunapp.git`, branch `main` — the owner
    confirmed it. Push after each part. If push is blocked, keep going locally and say so at the end.

---

## Part F — Fixes and hardening (do first)

F1. **Next.js security advisory**: upgrade `teacher-panel` `next` (currently `16.4.2`) and `eslint-config-next`
    to the latest patched release of the same major; `npm audit` must show no high/critical issues. All E2E pass.
F2. **Redis for multi-instance safety** (optional at runtime, required in production): setting `REDIS_URL`.
    - Backend rate limiter (`app/core/rate_limit.py`): Redis implementation (atomic INCR + EXPIRE or a Lua sliding
      window); in-memory stays the default when `REDIS_URL` is empty. Production refuses to start without Redis.
    - Teacher panel single-flight refresh (`src/lib/server/session.ts`): document that it is per-process; if the panel
      is deployed with >1 instance, use a Redis lock (env `REDIS_URL` for the panel) — implement it.
F3. **Cleanup job**: `python -m app.cli cleanup` deletes expired `used_refresh_tokens`, expired/revoked sessions
    older than N days and stale device-binding tokens. Idempotent, tested; document running it daily (cron).
F4. **Indexes** (new migration): the course events journal JSONB queries (`app/services/course_events.py`) — add the
    right GIN/expression indexes; check `EXPLAIN` in a test or comment.
F5. **Egress cold start**: when a recording fails with the known `websocket url timeout` on the first try, retry
    egress start once automatically (bounded, audited). Test with the LiveKit mock.
F6. Android release build: `android/key.properties` read from env/file that is gitignored; release signing config in
    `build.gradle.kts`; keep the Kotlin incremental workaround documented. Add `key.properties`, `*.jks`,
    `*.keystore` to `.gitignore`.

## Part G — Stage 4: exams

Defaults (owner can change later — keep them in settings/config, not hard-coded):
- Per course, a teacher creates exams: title, description, `opens_at`, `closes_at`, `duration_minutes`,
  `max_attempts` (default 1), `pass_score_percent`, `shuffle_questions`, `shuffle_options`, `show_results` (after
  submit / after close / never).
- Question types: single choice, multiple choice, short text (manual grading). Points per question.
- Models (migration): `Exam`, `ExamQuestion`, `ExamOption`, `ExamAttempt` (status: in_progress / submitted /
  expired / graded, started_at, deadline_at, device_id, session_id, score), `ExamAnswer`.
- **Server is the source of truth for time**: `deadline_at = min(started_at + duration, closes_at)`; answers after
  the deadline are rejected; a background check / lazy check marks attempts `expired` and auto-submits.
- One active attempt per student; the attempt is bound to the device + session that started it (a second device
  cannot continue it — return a clear error). Correct answers are never sent to the student before results allow.
- Student API (requires consent, enrolment, device rules — reuse existing dependencies): list exams of a course,
  start attempt (returns shuffled questions without answers), save answer (idempotent, autosave), submit, result.
- Teacher API + panel: CRUD exams/questions (only before the first attempt, then edit only text/dates), list
  attempts, grade short-text answers, results table, CSV export.
- Mobile: exams list in the course screen, exam screen with server-synced countdown, autosave each answer, offline
  retry queue for answers (never lose an answer silently), submit confirmation, result screen. FLAG_SECURE stays.
  Leaving the app during an exam (app paused) is reported as an event (see Part H, event API).
- Tests: grading, deadline/expiry, max attempts, device binding of attempts, no answer leakage, panel E2E for
  creating an exam, Flutter tests for the countdown/autosave logic.

## Part H — Stage 5: camera proctoring (privacy-first, on-device)

Design (keeps us out of biometric storage — see legal note in `docs/PROGRESS.md`):
- Runs **only during an exam attempt**, only if the exam has `proctoring_enabled` and the camera consent exists.
- On-device face detection with Google ML Kit face detection (`google_mlkit_face_detection` + `camera`), front
  camera, low resolution, a few frames per second. **No images, video or face templates ever leave the phone and
  nothing is stored on disk.** Only events are sent.
- Events: `no_face` (longer than N s), `multiple_faces`, `looking_away` (head yaw/pitch beyond threshold for N s),
  `camera_blocked` / `camera_error`, `app_backgrounded`, `screen_capture_detected` (iOS channel from part C).
  Each event: attempt_id, type, started_at, duration, small numeric details (face count, angles). Batched, retried.
- Backend: `ExamProctoringEvent` model + endpoint (validates the attempt belongs to the caller and is in progress,
  rate-limited, bounded payload). Per-attempt "risk summary" (counts/durations). Never auto-fail — the teacher decides.
- Panel: timeline of events per attempt, risk badge in the results table.
- Mobile: camera permission requested only when an exam with proctoring starts, with an Uzbek explanation; a small
  self-preview; if permission is denied the attempt cannot start (clear message).
- Thresholds in config. Tests for event validation and summary; Flutter tests for the event aggregation logic
  (feed fake detection results).
- Add a short "what we collect" text to `mobile/lib/i18n/uz.dart` and the consent texts (mark as draft for a lawyer).

## Part I — Stage 6: payments (Payme + Click), web checkout only

**App store rule:** selling digital course access inside the iOS app requires Apple In-App Purchase, and Google Play
has similar billing rules. Therefore: **no buy buttons, prices or payment links inside the mobile app.** Students pay
on a web checkout page; the purchased course then simply appears in the app. Verify the current Apple/Google
guidelines and document the decision in `docs/PROGRESS.md`.

- Models (migration): course `price_uzs` (nullable = free/manual enrolment), `Order` (student, course, amount in
  tiyin, status: created / pending / paid / cancelled / refunded, provider, provider_transaction_id, timestamps),
  `PaymentTransaction` (raw provider state machine, idempotency).
- **Payme Merchant API** (JSON-RPC over HTTPS with Basic auth): `CheckPerformTransaction`, `CreateTransaction`,
  `PerformTransaction`, `CancelTransaction`, `CheckTransaction`, `GetStatement`; exact error codes, timeouts and state
  transitions from the official docs; fiscal receipt `detail` fields (IKPU / package codes) as course settings.
- **Click Shop API**: `Prepare` / `Complete` with `sign_string` verification, exact error codes from the docs.
- Paid → enrolment activated automatically (audited). Cancelled/refunded after payment → enrolment revoked.
  Amount, order and course must match exactly; replays and double callbacks are idempotent.
- Web checkout: a minimal public page (server-rendered in the teacher panel app under a separate public route, or a
  tiny page served by the backend — choose the simpler one and document why): student logs in with phone + password,
  sees course + price, chooses Payme or Click, is redirected to the provider checkout, returns to a status page.
  CSP must allow only the provider domains.
- Teacher panel: set price, list orders/payments, manual enrolment still possible.
- Settings (names only in `.env.example`): `PAYME_MERCHANT_ID`, `PAYME_KEY`, `PAYME_TEST_MODE`, `CLICK_SERVICE_ID`,
  `CLICK_MERCHANT_ID`, `CLICK_SECRET_KEY`, `CHECKOUT_PUBLIC_URL`.
- Tests: full Payme and Click flows with recorded/mock requests incl. wrong auth, wrong amount, timeouts, cancel
  after perform, duplicate callbacks; E2E for the checkout page with mocked providers. Real sandbox testing needs
  merchant credentials from the owner — list it as a manual step.

## Part J — Production readiness

- `backend/Dockerfile` (slim, non-root, `uvicorn` with proper workers), `teacher-panel/Dockerfile` (Next.js
  standalone output, non-root).
- `deploy/docker-compose.prod.yml`: backend, panel, Postgres, Redis, reverse proxy (Caddy preferred: automatic TLS)
  that **overwrites** `X-Forwarded-For`, security headers, body size limits. LiveKit: document LiveKit Cloud vs
  self-hosted; self-hosted config as a separate optional compose file. No secrets in files — `.env` on the server.
- Health endpoints (`/healthz` liveness, `/readyz` checks DB + Redis), structured JSON logs, request IDs.
- `deploy/backup.sh`: nightly `pg_dump` with rotation; restore instructions.
- `.github/workflows/ci.yml`: backend pytest with a Postgres service, panel lint + build + Playwright (mock mode),
  Flutter analyze + test. Cache dependencies. No secrets needed for CI.
- `docs/DEPLOY.md` (Uzbek): server requirements, first deploy, updates, migrations, backups, monitoring, and the
  note that personal data must be stored on servers located in Uzbekistan (verify with a lawyer).

## Part K — Mobile release polish

- App icon and splash (simple generated placeholder from the brand color; no copyrighted art), version bump.
- Android: `minSdk`/`targetSdk` per current Play requirements, R8/proguard rules needed by the plugins, release
  build `flutter build appbundle` works with the signing config from F6.
- iOS: deployment target per plugins, `Info.plist` usage descriptions for camera (proctoring only) in Uzbek, ATS
  local exception only in Debug.
- Crash-safe error screen, "update required" check: backend `GET /app/config` returns `min_supported_version`; app
  blocks with an Uzbek message if older.

## Part L — Documentation and final verification

- Update `README.md`, `backend/README.md`, `teacher-panel/README.md`, `mobile/README.md`, `docs/PROGRESS.md`
  (stage table: mark each stage ✅ only if its code is done AND tested; list remaining manual checks separately).
- Final run of all suites; report exact numbers in PROGRESS and the final summary.

## Part M — Manual checks list (write it, do not fake it)

Add `docs/MANUAL_CHECKS.md` (Uzbek) with checklists for things only a human/device/account can do: real Bunny library
(upload, webhook, HLS, recording import), iPhone tests (screen-recording cover, HLS, live, proctoring camera), Android
physical-phone playback controls, Payme/Click sandbox with merchant credentials, production deploy on an Uzbekistan
server, lawyer review of consent/privacy texts.

## Out of scope

Telegram Mini App, VdoCipher Flutter SDK, web version of the student app, AI features, analytics dashboards beyond
what is listed, publishing to the stores (preparing builds is in scope; submitting is not).

## Definition of done

All parts F–L implemented with tests and docs, all suites green with real numbers reported, everything pushed
(or clearly reported as not pushed), `docs/PROGRESS.md` and `docs/MANUAL_CHECKS.md` tell the owner exactly what is
left for humans.
