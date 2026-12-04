# Backend — himoyalangan kurs platformasi

FastAPI + PostgreSQL. Bu yerda: foydalanuvchilar, kurslar, qurilma bog'lash (maks. 2 ta),
bitta aktiv sessiya, rozilik (consent), audit log, darslar va DRM video (VdoCipher).

---

## 1. Kerakli dasturlar (bir marta o'rnatiladi)

| Dastur | Qayerdan | Tekshirish (PowerShell'da) |
|---|---|---|
| **Docker Desktop** | https://www.docker.com/products/docker-desktop/ | `docker --version` |
| **Python 3.12** | https://www.python.org/downloads/ (o'rnatishda **"Add python.exe to PATH"** ni belgilang) | `py -3.12 --version` |
| **Git** | https://git-scm.com/download/win | `git --version` |

Docker Desktop **ochiq va ishlab turgan** bo'lishi kerak (pastki o'ng burchakda kit belgisi yashil).

---

## 2. Ishga tushirish — qadam-baqadam

Hamma buyruqlar **PowerShell**'da. Papka nomida bo'sh joy bor, shuning uchun qo'shtirnoq shart.

### 2.1. Backend papkasiga o'tish

```powershell
cd "D:\Coding projects\onlinedarsuchunapp\backend"
```

### 2.2. `.env` faylini yaratish

```powershell
copy .env.example .env
```

Keyin `.env` ni Notepad yoki VS Code'da oching va o'zgartiring:

- `POSTGRES_PASSWORD` — o'zingiz o'ylab topgan kuchli parol.
  **Shu parolni** `DATABASE_URL` va `TEST_DATABASE_URL` ichidagi `change-me-strong-password` o'rniga ham yozing.
- `JWT_SECRET` — uzun tasodifiy qator. Uni shunday olish mumkin:

  ```powershell
  py -3.12 -c "import secrets; print(secrets.token_urlsafe(64))"
  ```

> `.env` — maxfiy fayl. U `.gitignore`'da, GitHub'ga **hech qachon** yuklanmaydi.

### 2.3. PostgreSQL'ni Docker'da ishga tushirish

```powershell
docker compose up -d
docker compose ps
```

`STATUS` ustunida `healthy` chiqsa — baza tayyor. Birinchi ishga tushishda ikkita baza yaratiladi:
`course_platform` (asosiy) va `course_platform_test` (testlar uchun).

### 2.4. Virtual muhit (venv) va kutubxonalar

```powershell
py -3.12 -m venv .venv
.\.venv\Scripts\Activate.ps1
pip install -r requirements-dev.txt
```

Muvaffaqiyatli faollashsa, qator boshida `(.venv)` paydo bo'ladi.
Har safar yangi PowerShell oynasi ochganda `.\.venv\Scripts\Activate.ps1` ni qayta yozing.

> **"running scripts is disabled on this system"** xatosi chiqsa, bir marta shuni bajaring
> (faqat sizning foydalanuvchingiz uchun ruxsat beradi), so'ng faollashtirishni qaytaring:
> `Set-ExecutionPolicy -Scope CurrentUser RemoteSigned`

### 2.5. Migratsiya (jadvallarni yaratish)

```powershell
alembic upgrade head
```

### 2.6. Birinchi o'qituvchini yaratish

O'qituvchilar ochiq ro'yxatdan o'ta olmaydi, ular shu buyruq bilan yaratiladi (parol so'raladi, ekranda ko'rinmaydi):

```powershell
python -m app.cli create-teacher --phone +998901234567 --name "Ali Valiyev"
```

### 2.7. Serverni ishga tushirish

```powershell
uvicorn app.main:app --reload
```

Brauzerda oching: **http://127.0.0.1:8000/docs** — barcha endpointlarni shu yerda sinab ko'rish mumkin.
To'xtatish: `Ctrl + C`.

### 2.8. Testlarni ishga tushirish

```powershell
pytest
```

Oxirida `passed` va qizil `failed` yo'qligi — hammasi joyida.
Testlar **faqat** `course_platform_test` bazasini ishlatadi va har safar uni tozalaydi.

---

## 3. Qanday ishlaydi (mobil app uchun qisqacha)

Har bir so'rovda app o'zining unikal qurilma ID'sini yuboradi: header `X-Device-ID` (8–128 belgi).

**Student login oqimi:**

1. `POST /auth/login` `{phone, password}` →
   - qurilma allaqachon bog'langan bo'lsa: `{"status": "ok", "access_token", "refresh_token", ...}`
   - yangi qurilma va joy bor bo'lsa: `{"status": "device_binding_required", "binding_token", "message"}`
     → app foydalanuvchidan so'raydi: *"Bu akkauntga faqat 2 ta qurilma bog'lay olasiz, bu qurilmani bog'laysizmi?"*
   - 2 ta qurilma allaqachon bog'langan bo'lsa: `403 device_limit_reached`
2. "Ha" bosilsa: `POST /auth/devices/bind` `{binding_token, device_name, platform}` → tokenlar.
3. Himoyalangan so'rovlar: `Authorization: Bearer <access_token>` + `X-Device-ID`.
4. Access token 15 daqiqa yashaydi. Tugaganda: `POST /auth/refresh` `{refresh_token}` →
   **yangi** juft token (eski refresh token endi ishlamaydi — rotation).

**Qoidalar:**

- Studentda bir vaqtda faqat 1 ta aktiv sessiya: yangi login oldingi barcha sessiyalarni darhol o'chiradi.
- Har so'rovda tekshiriladi: token, sessiya o'chirilmaganmi, `X-Device-ID` sessiyaga mosmi, qurilma hali bog'langanmi. Biror narsa mos kelmasa — `401`.
- Qurilmani faqat studentning kursi egasi bo'lgan o'qituvchi reset qila oladi:
  `POST /teacher/students/{student_id}/devices/reset` (`{}` — hammasi, `{"device_id": "<uuid>"}` — bittasi).
- O'qituvchilarga qurilma cheklovi va "1 sessiya" qoidasi qo'llanmaydi.
- Bitta qurilma bir vaqtda faqat **bitta** student akkauntiga bog'langan bo'lishi mumkin.
  Boshqa akkauntdagi qurilmadan kirish/bog'lash — `409 device_already_bound_to_other_account`.
  O'qituvchi reset qilsa, qurilma bo'shaydi.
- Eski (allaqachon almashtirilgan) refresh token qayta kelsa — bu o'g'irlik belgisi:
  foydalanuvchining **barcha** sessiyalari yopiladi va hammasi qaytadan login qiladi.
  Shuning uchun mobil app bir vaqtda faqat **bitta** refresh so'rovi yuborishi kerak.
- Kurs kontenti (`GET /courses/{id}/content`) `camera` va `data_processing` roziligisiz `403 consent_required` qaytaradi.
  Rozilik: `POST /consents` `{"type": "camera"}`.
- Login'ga limit: bitta IP yoki bitta telefon uchun daqiqasiga 5 urinish (`429`).
- Muhim hodisalar `audit_logs` jadvaliga yoziladi.

Xatolar formati: `{"detail": {"code": "device_limit_reached", "message": "..."}}` — app `code` bo'yicha ishlaydi.

---

## 4. Video darslar

Backend `VideoProvider` orqali Bunny Stream, VdoCipher va lokal mock bilan ishlaydi.
`VIDEO_PROVIDER` bo'sh bo'lsa, VdoCipher kaliti mavjudligiga qarab provayder tanlanadi.
Dars o'z provayderiga bog'langan. Provayder almashtirilganda eski videolar o'sha provayderda qoladi.

### 4.1. Mock rejim (API kalit yo'q bo'lsa)

`.env` da `VDOCIPHER_API_SECRET` **bo'sh** bo'lsa, server avtomatik **MockVideoProvider** bilan ishlaydi:

- server ishga tushganda logda ogohlantirish chiqadi, `GET /health` → `"video_provider": "mock"`;
- `video-upload` soxta upload manzil qaytaradi (unga fayl yuklab bo'lmaydi — bu normal);
- `POST /teacher/lessons/{id}/sync-status` chaqirilsa, video darhol `ready` bo'ladi;
- `playback` soxta OTP qaytaradi (`mock-otp-...`). Haqiqiy DRM **yo'q** — faqat ishlab chiqish uchun.
- Telefonda pleerni sinash uchun `MOCK_HLS_URL` ga Apple'ning
  [Bip Bop HLS namunasini](https://devstreaming-cdn.apple.com/videos/streaming/examples/bipbop_16x9/bipbop_16x9_variant.m3u8)
  qo'ying. Mock shunda URL va ilova chizadigan watermark qaytaradi.
- Testlar **har doim** mock bilan ishlaydi, `.env` da kalit bo'lsa ham.
- `ENVIRONMENT=production` bo'lsa va kalit bo'sh bo'lsa, server umuman ishga tushmaydi (xavfsizlik uchun).

### 4.2. Haqiqiy VdoCipher kalitini ulash

1. https://www.vdocipher.com saytida ro'yxatdan o'ting (sinov davri bor) va dashboard'ga kiring.
2. **Config → API Keys** bo'limida yangi API Secret yarating va nusxa oling.
3. `.env` ga qo'ying (qo'shtirnoqsiz):
   ```
   VDOCIPHER_API_SECRET=bu_yerga_kalit
   ```
4. Webhook uchun tasodifiy maxfiy qator yarating va `.env` ga yozing:
   ```powershell
   py -3.12 -c "import secrets; print(secrets.token_urlsafe(32))"
   ```
   ```
   VDOCIPHER_WEBHOOK_SECRET=yaratilgan_qator
   ```
5. VdoCipher dashboard'ida (yoki ularning API'si orqali) webhook manzilini ro'yxatdan o'tkazing:
   `https://SIZNING-DOMEN/webhooks/vdocipher?token=<VDOCIPHER_WEBHOOK_SECRET>`.
   Lokal kompyuterga VdoCipher webhook yubora olmaydi — lokalda `sync-status` endpointidan foydalaning.
6. Serverni qayta ishga tushiring. `GET /health` → `"video_provider": "vdocipher"`.

> API kalit — maxfiy. Faqat `.env` da saqlang, hech kimga yubormang, kodga yozmang.

### 4.3. Bunny Stream

1. Stream kutubxonasini yarating. Backend muhitida `VIDEO_PROVIDER` ni `bunny` qilib,
   `BUNNY_LIBRARY_ID`, `BUNNY_API_KEY` (kutubxonaning yozish kaliti) va
   `BUNNY_CDN_HOSTNAME` (faqat host nomi) ni kiriting.
2. Pull Zone uchun [Advanced Token Authentication](https://docs.bunny.net/cdn/security/token-authentication/advanced)
   ni yoqing. Uning kalitini `BUNNY_TOKEN_AUTH_KEY` ga saqlang. Backend HLS papkasiga
   imzo qo'yadi. Havola dars davomiyligi va qo'shimcha 30 daqiqagacha amal qiladi, jami ko'pi bilan 4 soat.
3. Flutter `video_player` uchun kutubxonada to'g'ridan-to'g'ri HLS ochiq bo'lishi kerak.
   [MediaCage Basic](https://docs.bunny.net/stream/mediacage-basic-guide) yoqilsa, Bunny
   ijroni Embed View bilan cheklaydi. Ushbu mobil oqimda MediaCage Basic'ni o'chiq qoldiring.
4. `BUNNY_WEBHOOK_SECRET` uchun tasodifiy token yarating va Bunny'da
   `https://SIZNING-DOMEN/webhooks/bunny?token=<BUNNY_WEBHOOK_SECRET>` ni ro'yxatdan o'tkazing.
   Kutubxonaning Read-Only API kalitini `BUNNY_WEBHOOK_SIGNING_KEY` ga yozing.
   Backend [Bunny imzosini](https://docs.bunny.net/stream/webhooks#webhook-signature-validation)
   tekshiradi va holatni Stream API'dan qayta oladi.
5. Panelda `BUNNY_UPLOAD_ORIGIN` ga TUS endpointining origin'ini kiriting.
   Standart endpointni [Bunny TUS qo'llanmasidan](https://docs.bunny.net/stream/tus-resumable-uploads) oling.
   API kaliti backend'da saqlanadi. Brauzerga faqat bitta videoga tegishli vaqtinchalik imzo beriladi.

### 4.4. Oqim

**O'qituvchi:**
1. `POST /teacher/courses/{course_id}/lessons` `{title, description}` — dars yaratish (kurs oxiriga qo'shiladi).
2. `POST /teacher/lessons/{id}/video-upload` → `{upload_url, protocol, fields, headers}`.
   Klient `multipart_post` uchun avval `fields`, keyin `file` yuboradi. `tus` uchun
   `headers` bilan yuklaydi. Fayl to'g'ridan-to'g'ri provayderga yuboriladi.
3. VdoCipher videoni qayta ishlab bo'lgach, webhook chaqiradi → dars `ready` bo'ladi.
   Soxta webhook: token noto'g'ri bo'lsa `401`. Token to'g'ri bo'lsa ham, status so'rov tanasidan emas,
   VdoCipher API'sidan qayta olinadi.
4. Boshqalar: `PATCH /teacher/lessons/{id}`, `DELETE /teacher/lessons/{id}`,
   `PUT /teacher/courses/{course_id}/lessons/order` `{lesson_ids: [...barcha darslar yangi tartibda]}`.

**Student:**
1. `GET /courses/{course_id}/content` — tayyor darslar ro'yxati.
2. `POST /lessons/{id}/playback` → `kind=vdocipher_otp` uchun `otp` va `playback_info`,
   `kind=hls` uchun `hls_url` va ilovada chiziladigan `watermark`. `expires_in` sekundlarda.
   Tekshiriladi: sessiya, qurilma va `X-Device-ID` (`401`), rate limit — daqiqasiga 10 ta (`429`),
   rozilik (`403 consent_required`), kursga yozilganmi (`403 not_enrolled`), dars tayyormi (`409 lesson_not_ready`).
3. OTP 5 daqiqadan ko'p yashamaydi. Videoda studentning **to'liq telefon raqami va ID'si**
   yarim shaffof holda har 5 soniyada joyini o'zgartirib turadi — dars tarqalsa, kim tarqatgani ko'rinadi.
4. Har bir playback so'rovi (ruxsat berilgan ham, rad etilgan ham) `audit_logs` ga yoziladi.

## 5. Jonli darslar (LiveKit) va avtomatik yozib olish

Kod `LiveProvider` interfeysi orqali yozilgan (`app/services/live/`). Yozuvlar uchun vaqtinchalik
saqlash — `app/services/storage.py` (S3/MinIO).

### 5.1. Mock rejim
`.env` da `LIVEKIT_API_KEY`/`LIVEKIT_API_SECRET` bo'sh bo'lsa — `MockLiveProvider`,
`RECORDINGS_S3_ACCESS_KEY`/`SECRET_KEY` bo'sh bo'lsa — xotiradagi mock storage ishlaydi.
`GET /health` qaysi biri ishlayotganini ko'rsatadi. Testlar har doim mock bilan ishlaydi.
`ENVIRONMENT=production` da mock'lar bilan server ishga tushmaydi.

### 5.2. Lokal LiveKit (Docker)
1. `.env` da `LIVEKIT_API_KEY`, `LIVEKIT_API_SECRET` (kamida 32 belgi), `MINIO_ROOT_USER`,
   `MINIO_ROOT_PASSWORD` ni to'ldiring; `RECORDINGS_S3_ACCESS_KEY/SECRET_KEY` = MinIO login/parol.
2. `docker compose --profile live up -d` — PostgreSQL + LiveKit + Redis + Egress + MinIO.
3. `python -m app.cli init-recordings-bucket` — YOPIQ bucket + 7 kunlik avto-o'chirish qoidasi.
4. Backend'ni 8000-portda ishga tushiring (LiveKit webhook'lari `host.docker.internal:8000` ga keladi).
5. MinIO konsoli: http://127.0.0.1:9001. Rasmiy `minio/minio` image'lari endi tarqatilmaydi,
   shuning uchun `pgsty/minio` (MinIO'ning hamjamiyat build'i) ishlatilgan — faqat dev uchun.
6. Telefondan sinash: `LIVEKIT_NODE_IP` = kompyuteringizning Wi-Fi IP manzili, `LIVEKIT_BIND_IP=0.0.0.0`.
7. **Lokal yozib olish (egress) ishlashi uchun ham** 6-banddagi sozlama kerak (`LIVEKIT_NODE_IP` = Wi-Fi IP,
   `LIVEKIT_BIND_IP=0.0.0.0`), so'ng `docker compose --profile live up -d livekit egress`.
   `127.0.0.1` bilan efir ishlaydi, lekin yozuv `EGRESS_FAILED` bo'ladi. Wi-Fi IP'ni bilish (PowerShell):
   `Get-NetIPAddress -AddressFamily IPv4`. Eslatma: `0.0.0.0` portlarni Wi-Fi tarmog'ingizga ochadi —
   sinovdan keyin `127.0.0.1` ga qaytaring.
8. Egress konteyneri qayta ishga tushgandan keyingi **birinchi** yozuv ba'zan
   `page load error: websocket url timeout` bilan yiqiladi (Chrome sovuq start). Panelda
   "Yozuvni qayta urinish" tugmasi yoki keyingi efir muammosiz ishlaydi.

Haqiqiy yozuvni avtomatik sinash (panel orqali, soxta kamera bilan):
`teacher-panel` papkasida `npx playwright test -c playwright.real.config.ts` (talablar fayl boshida yozilgan).

### 5.3. Oqim
- O'qituvchi: `POST /teacher/courses/{id}/live-sessions` (rejalashtirish), `PATCH`, `/cancel`,
  `/start` (room + publish token + yozuv AVTOMATIK boshlanadi), `/end`, `/recording/retry`.
- Student: `POST /live-sessions/{id}/join` → faqat subscribe huquqli token (10 daqiqa, identity = user ID),
  `watermark` (ID + telefon) — app uni video ustiga o'zi chizadi. `client_options` ni SDK'ga bering
  (adaptive stream, dynacast, simulcast — bular klient sozlamalari).
- Webhook: `POST /webhooks/livekit` — imzo rasmiy `WebhookReceiver` bilan tekshiriladi.
- Yozuv: `egress_ended` → yangi dars → VdoCipher URL orqali import (qisqa muddatli presigned URL) →
  video tayyor bo'lgach mp4 vaqtinchalik saqlashdan O'CHIRILADI. Xato → `recording_status=failed`,
  sababi `recording_error` va audit'da, `/recording/retry` xato bo'lgan qadamdan davom ettiradi.
- Room `empty_timeout`/`departure_timeout` = 10 daqiqa: o'qituvchi uzilsa, dars va yozuv davom etadi.

### 5.4. TURN (ishlab chiqarishda MAJBURIY)
Ba'zi mobil operatorlar va korporativ tarmoqlar UDP'ni bloklaydi. Shunda WebRTC faqat
**TURN over TLS, 443-port** orqali ishlaydi. LiveKit Cloud'da bu tayyor. O'z serveringizda:
`turn.enabled: true`, `turn.domain`, `turn.tls_port: 443` va shu domen uchun TLS sertifikat.

### 5.5. Mobil app: qayta ulanish bo'yicha tavsiyalar
- LiveKit SDK o'zi qayta ulanadi: `RoomEvent.reconnecting` / `reconnected` da "Ulanish tiklanmoqda..." ko'rsating.
- `disconnected` bo'lsa — `/join` (o'qituvchi uchun `/start`) ni qayta chaqirib, YANGI token bilan ulaning.
- `DUPLICATE_IDENTITY` sababi bilan chiqarilsa — "Akkauntingizga boshqa joydan kirildi" deb ko'rsating, qayta ulanmang.
- Wi-Fi ↔ mobil internet almashganda SDK'ga xalaqit bermang; ilovani fon rejimidan qaytganda holatni tekshiring.

### 5.6. Ishlab chiqarish uchun kerak
LiveKit Cloud yoki o'z LiveKit serveri (TLS `wss://`, TURN/TLS 443), egress (Cloud'da tayyor),
yopiq S3-mos bucket (AWS S3 / Cloudflare R2), VdoCipher kaliti. Presigned URL VdoCipher'ga
internetdan ochiq bo'lishi kerak — lokal MinIO'ga VdoCipher ulana olmaydi.

### Redis va kunlik tozalash

Ishlab chiqarishda `REDIS_URL` majburiy. Lokal muhitda u bo'sh bo'lsa, so'rov limiti
har bir jarayonning xotirasida hisoblanadi. Redis ishlamay qolsa, limit
tekshiradigan so'rovlar 503 qaytaradi. Testlar uchun `TEST_REDIS_URL` berish mumkin.

`python -m app.cli cleanup` muddati o'tgan ishlatilgan tokenlarni va
`SESSION_CLEANUP_RETENTION_DAYS` dan eski muddati o'tgan yoki bekor qilingan sessiyalarni
o'chiradi. Uni server jadvalida kuniga bir marta ishga tushiring. Masalan, cron'da
`15 2 * * *` jadvali bilan backend katalogidan virtual muhitning Python dasturini
chaqiring. Vazifa o'chirilgan yozuvlar sonini auditga yozadi va takroran ishlatilishi mumkin.

LiveKit `websocket url timeout` sabab yozuvni boshlay olmasa, efir ochiq bo'lganida
server bir marta avtomatik qayta urinadi va urinishni auditga yozadi.

### Imtihonlar va kamera hodisalari

O'qituvchi kursga imtihon va savollar qo'shadi, o'quvchi esa faol yozilish,
rozilik va mavjud sessiyasi orqali urinish ochadi. Backend urinishning tugash
vaqtini belgilaydi, qayta yuborilgan eski javob versiyalarini e'tiborsiz
qoldiradi va vaqt o'tganda oxirgi saqlangan javoblarni baholaydi.
`EXAM_DEFAULT_*` va `PROCTOR_*` parametrlarini `.env.example` da ko'ring.

Kamera nazoratida alohida rozilik olinadi. Server faqat chegaralangan raqamli
hodisalarni qabul qiladi. Qaydlar o'qituvchining qo'lda ko'rib chiqishiga xizmat qiladi.

### Web checkout va API holati

`CHECKOUT_PUBLIC_URL` panel domenining HTTPS `/checkout` manziliga o'rnatiladi.
`POST /payments/payme` Payme Merchant Endpoint URL bo'ladi.
Click Shop uchun `POST /payments/click/prepare` va `POST /payments/click/complete`
manzillarini kiriting. `PAYME_TEST_MODE` sinov muhitida Payme sandbox manzilini
tanlaydi. Provayder kalitlarini faqat ish muhitida saqlang.

`/healthz` jarayonni, `/readyz` PostgreSQL va Redis'ni,
`/app/config` esa mobil ilovaning minimal versiyasini tekshiradi.
Ishlab chiqarish yo'riqnomasi [DEPLOY.md](../docs/DEPLOY.md) da.

## 6. Muammolar va yechimlar

| Muammo | Yechim |
|---|---|
| `docker: command not found` yoki ulanish xatosi | Docker Desktop'ni oching, to'liq ishga tushishini kuting |
| `port is already allocated` (5432 band) | `.env` da `POSTGRES_PORT=5433` qiling va ikkala URL'dagi `5432` ni ham `5433` ga o'zgartiring |
| `password authentication failed` | Baza birinchi ishga tushgandagi parolni eslab qoladi. Ma'lumot kerak bo'lmasa: `docker compose down -v` so'ng `docker compose up -d` (**hamma ma'lumot o'chadi!**) |
| Testlarda `database "course_platform_test" does not exist` | `docker compose exec postgres createdb -U course_user course_platform_test` |
| `ModuleNotFoundError` | venv faollashtirilmagan: `.\.venv\Scripts\Activate.ps1`. Yangi versiyadan keyin: `pip install -r requirements-dev.txt` |
| Yangi versiyadan keyin baza xatolari | Migratsiyalarni qo'llang: `alembic upgrade head` |
| `RuntimeError: VDOCIPHER_API_SECRET is empty` | `ENVIRONMENT=production` da kalit majburiy. Lokalda `ENVIRONMENT=development` qiling |
| `playback` → `502 video_provider_error` | VdoCipher kaliti noto'g'ri yoki internet yo'q |

---

## 7. Papka tuzilmasi

```
backend/
  app/
    api/          endpointlar va tekshiruvlar (deps.py — har so'rovdagi token/qurilma tekshiruvi)
    core/         sozlamalar, xavfsizlik (argon2, JWT), rate limit
    db/           baza ulanishi
    models/       jadvallar (SQLAlchemy)
    schemas/      so'rov/javob formatlari (Pydantic)
    services/     biznes-mantiq: auth, qurilmalar, sessiyalar, rozilik, audit, darslar, playback
      video/      VideoProvider interfeysi: vdocipher.py (haqiqiy), mock.py (dev/test)
    cli.py        admin buyruqlar (o'qituvchi yaratish)
  alembic/        migratsiyalar
  tests/          pytest testlari
  docker-compose.yml
```
