# Codex task: finish stage 3 (student app) — cheap video + live lessons

Written 2026-12-04. This file is the single source of truth for the remaining stage-3 work.
Work through the parts **in order** (A → E). Each part ends in a working, tested state and its own commit(s).

## 0. Before you start

1. Read `CLAUDE.md` (work rules — they apply to you too), `docs/PROGRESS.md`, `backend/README.md`,
   `mobile/README.md`, `teacher-panel/README.md`, `teacher-panel/AGENTS.md` (the Next.js there is newer
   than your training data — read its bundled docs before touching panel code).
2. Rules that matter most:
   - Small commits, English commit messages. Update `docs/PROGRESS.md` (Uzbek, like the rest of it) before each commit.
   - **Never commit `.env`, `.env.local` or any secret.** Docs and `.env.example` contain variable NAMES only.
   - Do not break existing tests: backend `cd backend && pytest` (83 tests), panel `cd teacher-panel && npm run test:e2e`,
     mobile `cd mobile && flutter analyze && flutter test` (11 tests).
   - If you cannot run something (no Docker/Postgres, no Flutter SDK, no network to a provider), say so in
     `docs/PROGRESS.md` and in your final summary. Never claim a test passed if it did not run.
   - All user-facing text is Uzbek (Latin). Mobile strings go in `mobile/lib/i18n/uz.dart`, panel strings in
     `teacher-panel/src/lib/i18n/uz.ts`. Code, comments and identifiers in English.
   - Keep dependencies minimal. Every new package must be justified in the commit message.
3. Where provider APIs are involved (Bunny Stream, LiveKit), **verify every endpoint, header and signing rule
   against the official docs** (docs.bunny.net, docs.livekit.io) instead of relying on memory. Put the doc URL in a
   code comment next to each API call.

## Product decisions already made (do not revisit)

- Student client = Flutter native app (`mobile/`). Telegram Mini App was rejected (cannot block screen recording).
- **Cheapest possible stack.** Protection comes from free layers: Android `FLAG_SECURE` (already in
  `mobile/android/app/src/main/kotlin/uz/onlinedars/student/MainActivity.kt`), a moving watermark with the
  student's phone + ID, device/session rules (already in the backend).
- Video: add **Bunny Stream** (HLS, AES-128 via Bunny "MediaCage Basic DRM", token-authenticated CDN URLs) as a new
  `VideoProvider`. VdoCipher stays as the optional "Premium" provider and must keep working exactly as now.
- Mobile video playback uses the official `video_player` package (ExoPlayer / AVPlayer play AES-128 HLS natively).
  No VdoCipher Flutter SDK in this stage.

---

## Part A — Backend: provider-agnostic playback + Bunny provider

Current shape (read the files): `backend/app/services/video/base.py` (`VideoProvider`, `UploadCredentials`,
`PlaybackCredentials` = VdoCipher-shaped `otp` + `playback_info`), `video/__init__.py` (`get_video_provider`:
VdoCipher if `VDOCIPHER_API_SECRET` is set, else mock; production refuses mock), `video/mock.py`,
`video/vdocipher.py`, `services/playback_service.py`, `schemas/lesson.py` (`PlaybackOut`), `api/routes/webhooks.py`,
`services/recording_service.py` (imports live recordings via `import_from_url`).

A1. **Generalise playback credentials** (backward compatible):
   - `PlaybackCredentials` gets `kind: Literal["vdocipher_otp", "hls"]`, optional `otp`, `playback_info`,
     optional `hls_url`. VdoCipher and mock keep returning `vdocipher_otp`.
   - `PlaybackOut` gets `kind`, `hls_url: str | None`, and `watermark: WatermarkOut` (reuse the schema from
     `schemas/live.py` — move it to a shared module if cleaner). With HLS the APP draws the watermark, so the server
     must send it. `otp`/`playback_info` become optional; existing fields keep their names.
   - TTL: an OTP is only for starting playback (≤ 300 s, keep that). A signed HLS URL must stay valid while
     segments are being fetched: `expires = now + lesson.duration_seconds + 30 min`, capped at 4 h
     (new settings `BUNNY_PLAYBACK_EXTRA_SECONDS`, `BUNNY_PLAYBACK_MAX_SECONDS`). The app re-requests on 403.
A2. **Provider selection**: new setting `VIDEO_PROVIDER` = `mock | vdocipher | bunny`. Empty = current behaviour
   (VdoCipher if its secret is set, else mock). Production still refuses `mock`. Lessons already store
   `provider` + `provider_video_id`, and playback already rejects a provider mismatch — keep that.
A3. **`backend/app/services/video/bunny.py` — `BunnyStreamProvider`** (use `httpx`, already a dependency):
   - Settings: `BUNNY_LIBRARY_ID`, `BUNNY_API_KEY`, `BUNNY_CDN_HOSTNAME`, `BUNNY_TOKEN_AUTH_KEY`,
     `BUNNY_WEBHOOK_SECRET`, optional `BUNNY_API_BASE_URL` (default `https://video.bunnycdn.com`).
   - `create_upload`: create the video object, return credentials for a **direct browser upload via TUS**
     (Bunny's presigned TUS: `AuthorizationSignature = sha256(library_id + api_key + expiration + video_id)` —
     verify in the docs). Extend `UploadCredentials` with `protocol: Literal["multipart_post", "tus"]` and
     `headers: dict[str, str]`; existing providers return `multipart_post`. The API key must never reach the browser.
   - `import_from_url`: Bunny "fetch video" API (used for live recordings).
   - `get_video_info`: map Bunny status codes to `LessonStatus` (document the mapping; unknown → processing,
     failed states → failed) and return `length` as `duration_seconds`.
   - `create_playback`: build a token-authenticated HLS URL `https://{cdn}/{video_id}/playlist.m3u8` using Bunny
     CDN token authentication **with a token path covering the whole `/{video_id}/` directory**, so segment and key
     requests are authorised too. Unit-test the signature against a vector worked out from the docs.
   - `delete_video`, `parse_webhook` (Bunny sends `VideoLibraryId`, `VideoGuid`, `Status` — verify). As with
     VdoCipher, only the ID is taken from the body; status is always re-fetched from the API.
A4. **Webhook route** `POST /webhooks/bunny`: authenticate the same way as the VdoCipher route (secret token,
   constant-time compare, audit `WEBHOOK_REJECTED`) unless Bunny documents a signature — then verify that too.
   Reject payloads whose `VideoLibraryId` is not ours.
A5. **Mock for local end-to-end testing**: setting `MOCK_HLS_URL` (empty by default). When set, the mock provider
   returns `kind="hls"` with that URL so the mobile app can be tested against the local backend. Document a public
   test stream in `backend/README.md`.
A6. Tests (no network): Bunny provider with `httpx.MockTransport` (create/upload creds, status mapping,
   import, delete, webhook parsing, token signing, library-ID check), playback endpoint returning `hls` +
   watermark, provider selection incl. production refusal. All 83 existing tests must still pass.
A7. Docs: `backend/.env.example` (names + comments only), `backend/README.md` (Bunny setup: library, enable
   MediaCage Basic DRM, enable CDN token authentication, webhook URL with token), `docs/PROGRESS.md`.

## Part B — Teacher panel: upload to Bunny (TUS)

- `teacher-panel/src/lib/upload.ts` currently does a multipart POST. Branch on `protocol`: `multipart_post` (as now)
  or `tus` (use `tus-js-client`; keep the existing progress bar and error texts).
- Check the CSP in `src/proxy.ts` / `next.config.ts`: `connect-src` must allow the Bunny upload host only when
  configured (env var name in `teacher-panel/.env.example`, value not committed).
- Add an E2E case with a mocked TUS endpoint; existing 11 E2E tests must still pass.

## Part C — Mobile: video lessons

Current app (read it): `mobile/lib/api/api_client.dart` (single-flight refresh — keep its guarantees),
`lib/screens/course_screen.dart` (lesson tap shows "coming soon").

C1. `ApiClient.playback(lessonId)` → `POST /lessons/{id}/playback`, model `Playback` (`kind`, `hlsUrl`,
   `watermark`, `expiresIn`). Errors: `consent_required` (reuse `ConsentPrompt`), `lesson_not_ready`,
   `not_enrolled`, rate limit (show the server message).
C2. `lib/screens/player_screen.dart` with `video_player`:
   - `kind == "hls"` → play `hlsUrl`. `kind == "vdocipher_otp"` → show an Uzbek message that this lesson needs
     the Premium player (not in this stage).
   - On a player/network error, request a fresh playback URL **once** and resume from the same position.
   - Pause when the app goes to background (`WidgetsBindingObserver`); never autoplay after returning.
   - Landscape fullscreen + basic controls (play/pause, seek, ±10 s). Keep it simple, no extra UI packages.
C3. `lib/widgets/watermark_overlay.dart`: draws `watermark.text` semi-transparently over the video, jumps to a
   new random position every 5–8 s, stays inside the video area, ignores touches, also visible in fullscreen.
   Reused by the live screen (Part D).
C4. iOS screen-recording protection: in `ios/Runner/AppDelegate.swift` add a channel
   `uz.onlinedars.student/screen` exposing `UIScreen.main.isCaptured` and change events
   (`UIScreen.capturedDidChangeNotification`). While captured: pause and cover the video with an Uzbek warning.
   Android needs nothing (FLAG_SECURE already blocks it).
C5. Tests: playback parsing, refresh-on-error logic (pure Dart, inject the controller factory), watermark moves
   and stays in bounds (widget test with fake timers). `flutter analyze` clean, all tests pass.

## Part D — Mobile: join live lessons

- `ApiClient.joinLive(sessionId)` → `POST /live-sessions/{id}/join` (`StudentJoinOut`: `url`, `token`
  (subscribe-only), `client_options`, `watermark`, `live_session`).
- `lib/screens/live_screen.dart` with `livekit_client`: `RoomOptions(adaptiveStream, dynacast)` from
  `client_options`, auto-subscribe, **never publish** (no camera/mic permission requests). Show the teacher's video
  track (and screen share if present) + audio, watermark overlay from Part C, Uzbek states: connecting, waiting for
  the teacher, reconnecting, lesson ended (room disconnected → back to the course with a message).
- Check `livekit_client` platform requirements (Android minSdk, iOS deployment target, manifest entries) and set
  only what it needs. Keep FLAG_SECURE working.
- Live list item in `course_screen.dart`: enabled only when `status == live`.
- Tests for join parsing and state mapping. Manual test against the local LiveKit from `backend/docker-compose.yml`
  (see `backend/README.md`; recording needs the Wi-Fi IP settings described in `docs/PROGRESS.md`).

## Part E — Finish

- iOS dev networking: `ios/Runner/Info.plist` → `NSAppTransportSecurity` / `NSAllowsLocalNetworking = true` only.
- Update `mobile/README.md`, root `README.md` (mobile status), `docs/PROGRESS.md`: stage 3 → ✅ only if parts A–D
  are done and verified; otherwise list exactly what is left and the next concrete step.
- Final run: backend pytest, panel E2E, `flutter analyze`, `flutter test`. Report the real numbers.

## Out of scope (do NOT build now)

Stage 4 exams, stage 5 ML camera proctoring, stage 6 payments (Click/Payme), VdoCipher Flutter SDK, self-hosted
LiveKit production deployment, Uzbekistan hosting/TAS-IX setup, app store release.

## Definition of done

- A student can log in on Android, open a course, watch a Bunny (or `MOCK_HLS_URL`) lesson with the moving
  watermark, and join a running live lesson as a viewer.
- VdoCipher path unchanged; all old tests green; new tests added for every part.
- No secrets in git; `docs/PROGRESS.md` tells the next session exactly where things stand.
