# Loyiha holati (PROGRESS)

> Har bir sessiya ishni boshlashdan oldin shu faylni o'qiydi va har commitdan oldin yangilaydi
> (qoidalar: root'dagi `CLAUDE.md`). Bu yerda parol, kalit yoki token YOZILMAYDI —
> faqat o'zgaruvchi nomlari.

Oxirgi yangilanish: 2026-12-05

## Bosqichlar

| # | Bosqich | Holat |
|---|---|---|
| 1 | Backend asosi: auth, qurilma qoidalari, sessiyalar, rozilik, audit | ✅ Tayyor |
| 2A | Xavfsizlik tuzatishlari (1 qurilma = 1 akkaunt, refresh reuse) + video darslar, VdoCipher (`VideoProvider`) | ✅ Tayyor |
| 2B | O'qituvchi web paneli (`teacher-panel/`, Next.js) | ✅ Tayyor |
| 2C | Jonli darslar (LiveKit) + avtomatik yozib olish → video dars | ✅ Tayyor |
| 3 | Flutter o'quvchi ilovasi (`mobile/`) | ✅ Kod va avtomatik sinovlar tayyor, qurilma va provayder tekshiruvlari qolgan |
| 4 | Imtihonlar | ✅ Tayyor va avtomatik sinovdan o'tgan |
| 5 | ML kamera nazorati | ✅ Kod va avtomatik sinovlar tayyor, qurilma tekshiruvi qolgan |
| 6 | To'lov | ✅ Kod va mock sinovlari tayyor, provayder sandboxi qolgan |
| 7 | Production infratuzilmasi va mobil reliz | ✅ Lokal Docker, zaxira va Android AAB tekshirildi |

## A–E tarixi — Flutter o'quvchi ilovasi (`mobile/`)

Qabul qilingan qarorlar (2026-12-02/03, foydalanuvchi bilan):
- Klient — **Flutter native ilova** (Telegram Mini App ko'rib chiqildi, lekin ekran yozuvini bloklay olmaydi).
- Himoya qatlamlari — Android `FLAG_SECURE`, iOS'da ekran yozuvi paytidagi pauza, watermark
  (telefon raqami va ID), qurilma va sessiya qoidalari. Flutter uchun Bunny HLS havolasi CDN tokeni bilan
  imzolanadi. VdoCipher darslari Premium pleerni talab qiladi.
- Ilova `http`, `flutter_secure_storage` va `uuid` kutubxonalariga qo'shimcha ravishda video
  uchun `video_player`, jonli efir uchun `livekit_client` ishlatadi. Holat `ChangeNotifier` bilan boshqariladi.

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

2026-12-04, E-qism. iOS `Info.plist` da ATS faqat lokal tarmoqqa ruxsat beradi.
Plist o'qib tekshirildi. Asosiy va mobil README ishga tushirish hamda sinov qadamlari bilan yangilandi.
Yakuniy sinovlar. Backend `pytest` 108/108, panel Playwright 12/12 va Flutter testlari
18/18 o'tdi. `flutter analyze` toza. Panelning yakuniy urinishlaridan birida kutish vaqti
tugadi, keyingisida Next.js xavfsizlik ogohlantirishi build'ni to'xtatdi. Takroriy ishga
tushirishda barcha 12 ta E2E sinovi o'tdi.

Android emulatorda demo kirish, qurilmani bog'lash va rozilik tasdiqlandi. HLS darsi
ochildi, Media3 video va audio dekoderlarini ishga tushirdi. Ijro, vaqt bo'yicha o'tish va
fondan qaytish holatini emulator interfeysi bilan to'liq tasdiqlash imkoni bo'lmadi.
Jonli dars tugagach ilova kursga qaytgani tasdiqlandi.

Qayerda turibman. A–E o'zgarishlari yozildi. 3-bosqichni yopish uchun iOS qurilmasidagi
sinov, haqiqiy Bunny kutubxonasi va Android pleerining qo'lda tekshiruvi qolgan.

## F-qism — xavfsizlik va barqarorlik

2026-12-04. Panel Next.js va ESLint konfiguratsiyasi 16.5.0 ga yangilandi.
`npm audit` 0 ta zaiflik qaytardi. Redis ishlab chiqarishda API uchun majburiy,
panelning bir nechta instance'ida refresh almashinuvini muvofiqlashtiradi.

`python -m app.cli cleanup` uchun kunlik jadval hujjatlashtirildi. Bir marta
ishlatiladigan bog'lash tokenlarining muddati o'tgan yozuvlari ham tozalanadi.
Kurs voqealari jurnali uchun to'rtta JSONB ifoda indeksi qo'shildi.
LiveKit ochiq xonadagi birinchi `websocket url timeout` dan keyin bir marta audit
bilan qayta urinadi. Android release imzosi mahalliy fayl yoki muhit orqali sozlanadi.

F sinovlari. Backend to'liq yugurishida 114 ta o'tdi va yangi LiveKit testining
audit tekshiruvida yordamchi importi xato bo'ldi. Tuzatilgach tanlangan backend
sinovlari 8/8, jumladan LiveKit, Redis, tozalash, token takrori va `EXPLAIN` o'tdi.
Panel Playwright 13/13 o'tdi, TypeScript xatosiz, lint 0 xato va 3 ogohlantirish.
`flutter analyze` xatosiz va Flutter testlari 18/18. Imzolangan AAB K-qismda tekshiriladi.

## G-qism — imtihonlar

2026-12-05. O'qituvchi kursga imtihon, tanlovli va qisqa matnli savollar qo'shadi.
Panelda natijalar, qo'lda baholash va CSV eksport bor. Birinchi urinishdan keyin
tahrir matn va sanalar bilan cheklanadi. Dastlabki sozlamalar `EXAM_DEFAULT_*` orqali beriladi.

Backend urinishni qurilma va sessiyaga bog'laydi. Javob saqlanadigan oxirgi vaqt
imtihon yopilishi va urinish davomiyligidan oldinrog'i. Muddati o'tgan urinish
keyingi so'rovda saqlangan javoblar bilan yakunlanadi. Natijani ko'rsatish vaqti
imtihonda belgilanadi. Flutter server vaqtidan hisoblaydi va jo'natilmagan
javoblarni vaqtincha shifrlangan mahalliy saqlashga yozadi. Ilovaning fonga o'tishi
haqidagi hodisa H-qism API'siga ulanadi.

To'liq avtomatik yugurish. Backend 118/118, panel Playwright 14/14,
Flutter 20/20. `flutter analyze` xatosiz. Panelning production build'i Playwright'da
muvaffaqiyatli yig'ildi.

## H-qism — imtihondagi kamera nazorati

2026-12-05. O'qituvchi kamera nazoratini imtihon bo'yicha yoqadi. Alohida rozilik va
OS ruxsati yangi urinishdan oldin olinadi. Old kamera faol urinish davomida ishlaydi.
Google ML Kit kadrlarni telefonda tahlil qiladi. Server faqat hodisa turi, vaqti,
davomiyligi, yuzlar soni yoki bosh burchagini oladi. Rasm, video va yuz shabloni
saqlanmaydi yoki jo'natilmaydi. Panel jami hodisalar va vaqt chizig'ini ko'rsatadi.
Hodisalar bahoni o'zgartirmaydi.

Kamera, shaxsga doir ma'lumot va hodisa matnlari yurist tekshiruvi uchun qoralama.
Nazorat hodisalari o'quvchi topshirig'iga bog'langan ma'lumot hisoblanadi. Yurist
rozilik shakli, ota-ona roziligi, saqlash muddati va [O'RQ-547](https://lex.uz/docs/-4396419)
bo'yicha tatbiq qilinadigan talablarni tekshiradi.

Sinovlar. Backend imtihon va nazorat sinovlari 5/5, panel imtihon E2E 1/1,
Flutter to'liq 21/21, `flutter analyze` xatosiz. Jismoniy Android va iPhone
kamerasi, iOS ekran yozuvi hamda yurist ko'rigi qo'lda qoladi.

## I-qism — web to'lov

2026-12-05. FastAPI kichik HTML checkout sahifasini xizmat qiladi. Shu usul bilan
telefon va parol, qisqa web cookie, buyurtma va to'lov holati bitta serverda
boshqariladi. O'qituvchi panelidan narx, IKPU, o'ram kodi va QQS sozlanadi.
Payme JSON-RPC va Click Shop imzoli callback ishlaydi. Faqat tasdiqlangan
callback pullik yozilishni faollashtiradi. Qaytarilgan to'lovning yozilishi
bekor qilinadi. Avvalgi mustaqil qo'lda yozilish saqlanadi.

Mobil ilovada narx, xarid tugmasi va to'lov havolasi yo'q. Ilova to'langan
kursni mavjud kurslar ro'yxatida ko'rsatadi. [Apple App Review 3.1](https://developer.apple.com/app-store/review/guidelines/#payments)
va [Google Play Payments](https://support.google.com/googleplay/android-developer/answer/10281818)
qoidalari tekshirildi. iOS ilovasi uchun tegishli tasnif va tarqatish talablari
App Review jarayonida tasdiqlanadi.

Sinovlar. Backend Payme va Click oqimlari, noto'g'ri imzo va summa, takroriy
callback, Payme vaqt chegarasi va qaytarish 3/3. Panel Playwright checkout 1/1.
Brauzer testi Payme manzilini tarmoq so'rovidan oldin tutib, javobini imitatsiya qildi.
Merchant bilan haqiqiy sandbox tekshiruvi uchun egasining kalitlari kerak.

## J-qism — ishlab chiqarishga tayyorgarlik

2026-12-05. Backend va panel non-root konteynerlarda ishlaydi. Caddy TLS,
so'rov hajmi va mijoz IP headerini boshqaradi. `/healthz` jarayonni,
`/readyz` PostgreSQL va Redis'ni tekshiradi. Backend loglari JSON shaklida,
`request_id` bilan yoziladi. Paydo bo'lgan FastAPI/OpenTelemetry moslik xatosi
mahalliy Docker sinovida aniqlandi va qo'shimcha telemetriya o'chirildi.

Backend health va log sinovlari 2/2. Standalone panelda Playwright checkout va
Redis 2/2. Ikkala Docker image yig'ildi, non-root backend PostgreSQL va Redis
bilan `/readyz` 200, panel login sahifasi CSP bilan 200 qaytardi. Compose va
Caddy konfiguratsiyasi tekshirildi. Mahalliy alohida PostgreSQL 16 bazasining
zaxirasi yangi bazaga tiklandi va sinov yozuvi tasdiqlandi.

[DEPLOY.md](DEPLOY.md) da migratsiya, monitoring, zaxira va O'zbekistondagi
ma'lumotlar joylashuvi bo'yicha amaliy yo'riqnoma bor. GitHub Actions workflow va
lokal sinovlar tayyor. Haqiqiy O'zbekiston serveri va tashqi provayderlar bilan
joylashuv va ish oqimi egasi tomonidan tekshiriladi.

## K-qism — mobil reliz

2026-12-05. Flutter versiyasi `0.2.0+2`. Ilova uchun brend rangidagi ochiq kitob
ikonka va splash tayyorlandi. Android minimum API 24, target API 36.
Reliz Gradle imzo ma'lumotini muhitdan yoki gitignore qilingan fayldan tekshiradi.
iOS minimum 15.5. Mahalliy ATS istisnosi faqat Debug konfiguratsiyada.

`GET /app/config` minimal versiyani beradi. Standart `MIN_SUPPORTED_VERSION`
`0.2.0`. Ilova boshlanishida versiya solishtiriladi, eski versiyada o'zbekcha
yangilanish xabari ko'rsatiladi. Ulanish yoki ishga tushish xatosida qayta
urinish sahifasi ochiladi.

Backend konfiguratsiya va health sinovlari 3/3. Flutter 24/24, tahlil xatosiz.
`flutter build appbundle` Windows'da vaqtinchalik imzo va sinov API manzili bilan
yig'ildi. AAB imzosi tekshirildi, vaqtinchalik kalit o'chirildi. iOS plist,
kamera izohi va ikonka fayllari tekshirildi. Windows'da iOS build bajarilmadi.

## L-qism — yakuniy tekshiruv

2026-12-05. Ishga tushirish va ishlatish yo'riqnomalari yangilandi.

| Tekshiruv | Natija |
|---|---|
| Backend `pytest` (PostgreSQL va Redis) | 126/126 o'tdi |
| Panel Playwright (standalone build, mock provayderlar va Redis) | 15/15 o'tdi |
| Panel `npm run lint` | 0 xato, 3 avvalgi ogohlantirish |
| Panel `npm audit` | 0 zaiflik |
| Flutter `flutter test` | 24/24 o'tdi |
| Flutter `flutter analyze` | Muammo topilmadi |
| Android release bundle | Yakuniy koddan yig'ildi, AAB imzosi tekshirildi |

Android tekshiruvida vaqtinchalik imzo va sinov API manzili ishlatildi.
iOS konfiguratsiyasi statik tekshirildi. Xcode build, jismoniy qurilma,
merchant sandbox, yurist ko'rigi va haqiqiy serverdagi deploy qo'lda qoladi.

## Keyingi aniq qadamlar

> 2026-12-04 (kechqurun): A–L bajarildi. M-qismda qo'lda tekshiruvlar bitta ro'yxatga yig'iladi.
> Quyidagi 1–3-qadamlar qo'lda tekshiruvlar bo'lib, `docs/MANUAL_CHECKS.md` ga ko'chiriladi.

1. Android'ning o'zida yoki tezkor emulatorda `MOCK_HLS_URL` bilan darsni oching. Ijro,
   ±10 soniya, to'liq ekran, watermark va fondan qaytish paytida pauzani tekshiring.
2. Xcode mavjud Mac'da iOS ilovasini qurilishga tayyorlang va iPhone'da lokal tarmoqni hamda HLS
   vaqtida ekran yozuvi boshlanganida video yopilib, ijro pauzaga o'tishini tekshiring.
3. Sinov Bunny kutubxonasini [backend yo'riqnomasi](../backend/README.md#43-bunny-stream) bo'yicha
   sozlang. Paneldan TUS bilan sinov videosini yuklang. Imzolangan webhook, HLS ijrosi va
   jonli efir mp4 yozuvining URL Fetch orqali Bunny'ga importini sinang.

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

- Panelning bir nechta instance'i yagona Redis xizmatini ishlatishi kerak.
- Panel ishlab chiqarishda reverse proxy ortida turishi va `X-Forwarded-For` ni ustidan yozishi shart
  (Next.js mijoz yuborgan headerni saqlab qoladi).
- Rasmiy `minio/minio` Docker image'lari endi tarqatilmaydi; lokal dev uchun `pgsty/minio` ishlatilgan.
- Egress uchun `shm_size: 1gb` shart (aks holda Chrome ishga tushmaydi).
- LiveKit Cloud'da sovuq Egress starti va avtomatik qayta urinishni tekshirish kerak.
- Lokal yozuv `127.0.0.1` media IP bilan ishlamaydi — sababi to'liq aniqlanmagan, Wi-Fi (LAN) IP kerak.
- Mobil ilova refresh so'rovini bir vaqtda faqat bitta yuborishi kerak (reuse detection) —
  `mobile/lib/api/api_client.dart` da qilingan va test bilan yopilgan.
- Android `ANDROID_ID` imzo kalitiga bog'liq: debug va release build'lar bitta telefonda 2 xil qurilma bo'lib ko'rinadi.
- Lokal `backend/.env` da haqiqiy lokal LiveKit/MinIO kalitlari bor → live stack o'chiq bo'lsa,
  dars boshlash 502 beradi. Mock'ga qaytish: `LIVEKIT_API_KEY` va `LIVEKIT_API_SECRET` ni bo'shatish.
