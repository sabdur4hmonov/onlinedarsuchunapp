# Loyiha holati (PROGRESS)

> Har bir sessiya ishni boshlashdan oldin shu faylni o'qiydi va har commitdan oldin yangilaydi
> (qoidalar: root'dagi `CLAUDE.md`). Bu yerda parol, kalit yoki token YOZILMAYDI —
> faqat o'zgaruvchi nomlari.

Oxirgi yangilanish: 2026-12-04

## Bosqichlar

| # | Bosqich | Holat |
|---|---|---|
| 1 | Backend asosi: auth, qurilma qoidalari, sessiyalar, rozilik, audit | ✅ Tayyor |
| 2A | Xavfsizlik tuzatishlari (1 qurilma = 1 akkaunt, refresh reuse) + video darslar, VdoCipher (`VideoProvider`) | ✅ Tayyor |
| 2B | O'qituvchi web paneli (`teacher-panel/`, Next.js) | ✅ Tayyor |
| 2C | Jonli darslar (LiveKit) + avtomatik yozib olish → video dars | ✅ Tayyor |
| 3 | Flutter student ilovasi (`mobile/`) | 🟡 Jarayonda (1-qism tayyor) |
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

1-qism (tayyor, tekshirilgan):
- `lib/api/api_client.dart`: `X-Device-ID` har so'rovda, single-flight refresh, eskirgan token bilan
  kelgan kech 401 qayta refresh QILMAYDI (serverdagi reuse detection'ga tushmaslik uchun), javoblar
  UTF-8 da o'qiladi (backend charset yubormaydi).
- Qurilma ID: Android — `ANDROID_ID` SHA-256 xeshi (`MainActivity.kt`, kanal `uz.onlinedars.student/device`),
  iOS — Keychain'dagi UUID.
- Ekranlar: login -> `device_binding_required` dialogi -> bind; kurslarim; kurs (video darslar + jonli
  darslar ro'yxati); `consent_required` bo'lsa rozilik sahifasi.
- Testlar: `test/api_client_test.dart` (10 ta), `test/widget_test.dart` (1 ta).
- 2026-12-03 foydalanuvchi kompyuterida: `flutter analyze` toza (2 ta lint eslatma tuzatildi),
  `flutter test` — 11/11 o'tdi. `flutter create` bilan android/ios papkalari yaratildi va commit qilindi;
  release manifest'ga `INTERNET` qo'shildi, ilova nomi "Online Dars".
- AI sessiyasi muhitida Flutter SDK yo'q (`storage.googleapis.com`, `pub.dev` bloklangan) va `git push`
  bloklangan → analyze/test va push foydalanuvchi kompyuterida qilinadi.

2026-12-04, A-qism: backend Bunny Stream'ni tanlaydi, TUS yuklash imzosi va butun video papkasi
uchun muddatli HLS URL beradi. Bunny webhook'ida URL tokeni, imzo va kutubxona ID'si tekshiriladi,
video holati Stream API'dan olinadi. VdoCipher/mock OTP saqlandi, mock'ga HLS qo'shildi.
Yangi backend sinovlari 25/25 o'tdi. Haqiqiy Bunny kutubxonasida yuklash, HLS, webhook va
LiveKit yozuvini import qilish hali sinalmagan. Bunny hujjatlariga ko'ra MediaCage Basic
faqat Embed View'da ishlaydi. Flutter uchun CDN tokenli bevosita HLS sozlamasi hujjatlashtirildi.

2026-12-04, B-qism. Panel Bunny uchun TUS, VdoCipher va mock uchun multipart yuklashdan
foydalanadi. Bunny yuklash origin'i `BUNNY_UPLOAD_ORIGIN` sozlanganda CSP'ga qo'shiladi.
Playwright 12/12 o'tdi. Yangi sinov uzilgan TUS so'rovi offset orqali tiklanishini tekshirdi.
Backendning to'liq pytest to'plami 108/108 o'tdi. Next.js 16.4.2 build vaqtida xavfsizlik
ogohlantirishi chiqardi. Takroriy ishga tushirishda build va E2E yakunlandi.

2026-12-04, C-qism. Flutter video darsi uchun HLS pleer, vaqt bo'yicha o'tish, to'liq ekran
va qimirlovchi watermark qo'shildi. Media xatosidan keyin URL bir marta yangilanadi va ijro
avvalgi joydan davom etadi. Ilova fonga o'tganda ijro to'xtaydi. iOS kanalida ekran yozuvi
aniqlansa, video yopiladi va ijro pauzaga o'tadi. `flutter analyze` toza, `flutter test` 16/16
o'tdi. Android emulatordagi HLS oqimi va iOS qurilmasida ekran yozuvi hali tekshiriladi.

2026-12-04, D-qism. LiveKit jonli darslari tomoshabin sifatida ochiladi. Efirda kamera,
ekran ulashuvi va ovoz qabul qilinadi. Video ustida watermark bor. Android manifesti kamera
va mikrofon ruxsatlarini olib tashlaydi. Flutter tahlili toza va testlar 18/18 o'tdi.
Windows'da loyiha va Pub keshi boshqa disklarda bo'lsa, Kotlin incremental build xato berdi.
Gradle sozlamasi yangilangach Android debug APK yig'ildi va emulatorda o'rnatildi.
Lokal LiveKit sinovida Android tomoshabin hech qanday trek yubormadi. Sinov efirida
o'qituvchi kamera, ovoz va ekran treklarini yubordi, Android video dekoderi ishga tushdi.
Backend efirni yopganda Android kurs tarkibini qayta so'radi.

Qayerda turibman. A–D amalga oshirildi. E-qismda iOS lokal tarmoq ATS sozlamasi, README
hujjatlari va yakuniy tekshiruvlar qolgan.

## Keyingi aniq qadamlar

> 2026-12-04: qolgan 3-bosqich ishlari to'liq topshiriq sifatida `docs/CODEX_TASK.md` ga yozildi
> (A: backend Bunny provayder, B: panel TUS upload, C: ilova video pleer + watermark, D: jonli dars,
> E: yakunlash). Ishni shu fayl bo'yicha, qismlar tartibida davom ettir.

1. Emulator'da demo akkaunt bilan login -> bind -> rozilik -> kurslar oqimini qo'lda tekshirish.
2. Backend: arzon video provayder (`app/services/video/bunny.py`, Bunny Stream, AES-128 HLS) —
   `VIDEO_PROVIDER` orqali tanlanadi; `PlaybackOut` ga HLS URL varianti qo'shiladi (VdoCipher `otp` bilan
   birga ishlashi kerak).
3. Ilova: video pleer (HLS) + suzib yuruvchi watermark; iOS'da ekran yozuvini aniqlab videoni yashirish.
4. Ilova: jonli darsga qo'shilish (`livekit_client`, subscribe-only, `client_options`, watermark).
5. Release tayyorgarligi: iOS ATS, ilova ikonkasi, imzo kaliti.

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
