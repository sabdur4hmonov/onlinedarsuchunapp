# Loyiha holati (PROGRESS)

> Har bir sessiya ishni boshlashdan oldin shu faylni o'qiydi va har commitdan oldin yangilaydi
> (qoidalar: root'dagi `CLAUDE.md`). Bu yerda parol, kalit yoki token YOZILMAYDI —
> faqat o'zgaruvchi nomlari.

Oxirgi yangilanish: 2026-12-03

## Bosqichlar

| # | Bosqich | Holat |
|---|---|---|
| 1 | Backend asosi: auth, qurilma qoidalari, sessiyalar, rozilik, audit | ✅ Tayyor |
| 2A | Xavfsizlik tuzatishlari (1 qurilma = 1 akkaunt, refresh reuse) + video darslar, VdoCipher (`VideoProvider`) | ✅ Tayyor |
| 2B | O'qituvchi web paneli (`teacher-panel/`, Next.js) | ✅ Tayyor |
| 2C | Jonli darslar (LiveKit) + avtomatik yozib olish → video dars | ✅ Tayyor |
| 3 | Flutter student ilovasi (`mobile/`) | 🟡 Jarayonda (1-qism yozildi) |
| 4 | Imtihonlar | ⬜ Boshlanmagan |
| 5 | ML kamera nazorati | ⬜ Boshlanmagan |
| 6 | To'lov | ⬜ Boshlanmagan |

## Hozirgi bosqich: 3 — Flutter o'quvchi ilovasi (`mobile/`)

Qabul qilingan qarorlar (2026-12-02/03, foydalanuvchi bilan):
- Klient — **Flutter native ilova** (Telegram Mini App ko'rib chiqildi, lekin ekran yozuvini bloklay olmaydi).
- **Eng arzon yo'l**: pullik DRM o'rniga bepul himoya qatlamlari — Android `FLAG_SECURE`, watermark
  (telefon raqam + ID), qurilma/sessiya qoidalari. Video uchun arzon HLS provayder (Bunny Stream, AES-128)
  `VideoProvider` sifatida qo'shiladi; VdoCipher "Premium" variant bo'lib qoladi.
- Minimal kutubxonalar: `http`, `flutter_secure_storage`, `uuid`. State — oddiy `ChangeNotifier`.

1-qism (yozildi, commit qilindi):
- `lib/api/api_client.dart`: `X-Device-ID` har so'rovda, single-flight refresh, eskirgan token bilan
  kelgan kech 401 qayta refresh QILMAYDI (serverdagi reuse detection'ga tushmaslik uchun), javoblar
  UTF-8 da o'qiladi (backend charset yubormaydi).
- Qurilma ID: Android — `ANDROID_ID` SHA-256 xeshi (`MainActivity.kt`, kanal `uz.onlinedars.student/device`),
  iOS — Keychain'dagi UUID.
- Ekranlar: login -> `device_binding_required` dialogi -> bind; kurslarim; kurs (video darslar + jonli
  darslar ro'yxati); `consent_required` bo'lsa rozilik sahifasi.
- Testlar: `test/api_client_test.dart` (10 ta), `test/widget_test.dart` (1 ta).
- **DIQQAT: kod hali kompilyatsiya qilinmagan.** AI sessiyasining muhitida Flutter SDK yuklab bo'lmadi
  (`storage.googleapis.com` va `pub.dev` tarmoq siyosatida bloklangan). Birinchi ish — foydalanuvchi
  kompyuterida `flutter create . --project-name student --org uz.onlinedars --platforms android,ios`,
  `flutter pub get`, `flutter analyze`, `flutter test` (`mobile/README.md`) va chiqqan xatolarni tuzatish.

Qayerda turibman: 1-qism kodi yozildi, lekin `flutter analyze` / `flutter test` hali ishlatilmagan.

## Keyingi aniq qadamlar

1. `mobile/` ni foydalanuvchi kompyuterida kompilyatsiya qilish, analyze/test xatolarini tuzatish,
   emulator'da demo akkaunt bilan login -> bind -> rozilik -> kurslar oqimini qo'lda tekshirish.
2. Backend: arzon video provayder (`app/services/video/bunny.py`, Bunny Stream, AES-128 HLS) —
   `VIDEO_PROVIDER` orqali tanlanadi; `PlaybackOut` ga HLS URL varianti qo'shiladi (VdoCipher `otp` bilan
   birga ishlashi kerak).
3. Ilova: video pleer (HLS) + suzib yuruvchi watermark; iOS'da ekran yozuvini aniqlab videoni yashirish.
4. Ilova: jonli darsga qo'shilish (`livekit_client`, subscribe-only, `client_options`, watermark).
5. Release tayyorgarligi: main manifest'ga `INTERNET`, iOS ATS, ilova ikonkasi, imzo kaliti.

## 2B bosqichi (o'qituvchi paneli) — tugagan, qisqa

- Panel: BFF, tokenlar httpOnly `__Host-` cookie'larda, single-flight refresh (`src/lib/server/session.ts`),
  nonce CSP, Playwright E2E 11 ta test. Backend testlari: 83 ta.
- Haqiqiy yozuv sinovi o'tgan: panel -> efir -> LiveKit egress -> MinIO mp4 -> yangi dars -> `ready`.
  Shart: lokal yozuv faqat `LIVEKIT_NODE_IP` = Wi-Fi IP va `LIVEKIT_BIND_IP=0.0.0.0` bilan ishladi.

## Lokal ishga tushirish (qisqa)

- Backend: `backend/README.md`. Demo akkauntlar: `python scripts/seed_demo.py` (telefonlar fayl ichida).
- Panel: `cd teacher-panel && copy .env.example .env.local && npm install && npm run dev` → http://localhost:3000
- Panel sozlamalari: `BACKEND_URL`, `PANEL_ORIGIN`, `COOKIE_SECURE`, `CSP_CONNECT_SRC`.

## Faqat mock bilan sinalgan narsalar

- **VdoCipher** to'liq: upload, URL orqali import (`/videos/importUrl`), webhook formati, OTP/watermark
  (`VDOCIPHER_API_SECRET` hali yo'q). Kod `app/services/video/vdocipher.py` da, bilimga tayanib yozilgan.
- **Yozuvni VdoCipher'ga import qilish**: presigned URL internetdan ochiq bo'lishi kerak, lokal MinIO'ga
  VdoCipher ulana olmaydi.
- Panelda brauzerdan VdoCipher S3'ga to'g'ridan-to'g'ri yuklash (mock endpoint orqali sinalgan).

## Ma'lum muammolar / e'tibor berish kerak

- Rate limiter va panelning single-flight refresh xotirasi bitta jarayonda (process) yashaydi →
  bir nechta instance bo'lsa Redis kerak.
- Panel ishlab chiqarishda reverse proxy ortida turishi va `X-Forwarded-For` ni ustidan yozishi shart
  (Next.js mijoz yuborgan headerni saqlab qoladi).
- `used_refresh_tokens` jadvali tozalanmaydi (eski yozuvlarni davriy o'chirish kerak).
- Hodisalar jurnali JSONB bo'yicha qidiradi, indeks yo'q — ma'lumot ko'payganda indeks kerak.
- Rasmiy `minio/minio` Docker image'lari endi tarqatilmaydi; lokal dev uchun `pgsty/minio` ishlatilgan.
- Egress uchun `shm_size: 1gb` shart (aks holda Chrome ishga tushmaydi).
- Egress konteyneri qayta ishga tushgandan keyingi birinchi yozuv ko'pincha yiqiladi (Chrome sovuq start,
  `page load error: websocket url timeout`); qayta urinish ishlaydi. LiveKit Cloud'da alohida tekshirish kerak.
- Lokal yozuv `127.0.0.1` media IP bilan ishlamaydi — sababi to'liq aniqlanmagan, Wi-Fi (LAN) IP kerak.
- Mobil ilova refresh so'rovini bir vaqtda faqat bitta yuborishi kerak (reuse detection) —
  `mobile/lib/api/api_client.dart` da qilingan va test bilan yopilgan.
- Android `ANDROID_ID` imzo kalitiga bog'liq: debug va release build'lar bitta telefonda 2 xil qurilma bo'lib ko'rinadi.
- Lokal `backend/.env` da haqiqiy lokal LiveKit/MinIO kalitlari bor → live stack o'chiq bo'lsa,
  dars boshlash 502 beradi. Mock'ga qaytish: `LIVEKIT_API_KEY` va `LIVEKIT_API_SECRET` ni bo'shatish.
