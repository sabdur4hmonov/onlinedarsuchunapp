# mobile — Online Dars o'quvchi ilovasi (Flutter)

Ilovada kirish, qurilma bog'lash, rozilik, kurslar, HLS video darslari va LiveKit jonli darslarini
tomosha qilish mavjud. Kurs ichida imtihon va natijalar ham ochiladi. Video dars va jonli efirda telefon raqami va o'quvchi ID'si ko'chib
turadigan watermark sifatida ko'rsatiladi.

## Birinchi marta sozlash

Android/iOS papkalari repoda bor (`flutter create` bilan yaratilgan, ilova nomi "Online Dars",
paket `uz.onlinedars.student`). Flutter 3.47 yoki yangirog'i kerak. Android loyihasida
minimal API 24 va target API 36, iOS loyihasida minimal versiya 15.5. Toza klondan keyin:

```bash
cd mobile
flutter pub get
flutter analyze
flutter test
```

`MainActivity.kt` `uz.onlinedars.student` paketida — paket nomini o'zgartirsangiz, faylni ham ko'chiring.

## Ishga tushirish

Avval backend (`backend/README.md`) va demo akkauntlar (`python scripts/seed_demo.py`).

```bash
# Android emulator (10.0.2.2 = shu kompyuter)
flutter run

# Haqiqiy telefon (bir Wi-Fi'da): backend'ni tarmoqqa oching
#   uvicorn app.main:app --host 0.0.0.0 --port 8000
flutter run --dart-define=API_BASE_URL=http://<kompyuter-Wi-Fi-IP>:8000
```

Android debug build'da `http://` ga ruxsat bor (`android/app/src/debug/AndroidManifest.xml`).
iOS lokal tarmoq uchun Debug build'da ATS `NSAllowsLocalNetworking` dan foydalanadi. Qurilmada lokal
serverni `.local` host nomi orqali ko'rsating. Ishlab chiqarishda backend uchun HTTPS va LiveKit
uchun WSS ishlating.

### Video va jonli efirni sinash

1. Backend'ni `VIDEO_PROVIDER=mock` va [Bip Bop HLS namunasiga](https://devstreaming-cdn.apple.com/videos/streaming/examples/bipbop_16x9/bipbop_16x9_variant.m3u8)
   ishora qiladigan `MOCK_HLS_URL` bilan ishga tushiring. Panelda demo kursga video dars qo'shing,
   uni tayyor holatga o'tkazing va demo o'quvchini kursga yozing. Bunny kutubxonasi orqali
   tekshirish uchun [backend qo'llanmasidagi 4.3-bo'limni](../backend/README.md#43-bunny-stream) bajaring.
2. O'quvchi sifatida kiring, qurilmani bog'lang, rozilik bering va video darsni oching.
   Ijro etish, vaqt bo'yicha o'tish, to'liq ekran va watermarkni tekshiring. VdoCipher darsi
   uchun ilova Premium pleer kerakligini bildiradi.
3. [Backend qo'llanmasidagi 5.2-bo'lim](../backend/README.md#52-lokal-livekit-docker)
   bo'yicha LiveKit'ni ishga tushiring. `LIVEKIT_URL` o'quvchi qurilmasidan ochilishi kerak.
   Android emulator uchun host manzili `10.0.2.2`. Backend LiveKit chaqiruvlari uchun
   `LIVEKIT_API_URL` ni alohida sozlash mumkin.
4. Paneldan efirni boshlang va ilovada kurs ro'yxatini yangilang. Faqat efirdagi darsni
   bosish mumkin. O'quvchi o'qituvchining ovozi, kamerasi va ekran ulashuvini qabul qiladi.
   Efir tugaganda ilova kursga qaytadi.

## Android release imzosi

Gradle `mobile/android/key.properties` faylidan `storeFile`, `storePassword`, `keyAlias` va
`keyPassword` ni yoki muhitdan `ANDROID_KEYSTORE_PATH`, `ANDROID_KEYSTORE_PASSWORD`,
`ANDROID_KEY_ALIAS` va `ANDROID_KEY_PASSWORD` ni oladi. Fayl va kalitlar Git'dan chiqarilgan.
`storeFile` nisbiy bo'lsa, yo'l `mobile/android` dan hisoblanadi.

Windows'da Flutter SDK va loyiha har xil disklarda bo'lganda Kotlin incremental keshi
xato berishi mumkin. Shu sabab `android/gradle.properties` da `kotlin.incremental=false` turadi.

## Imtihonlar va ilova versiyasi

Kurs ichidan **Imtihonlar** ni oching. Taymer server yuborgan vaqtni asos qiladi.
Tarmoq uzilsa javob shifrlangan mahalliy saqlashda qayta yuborish navbatiga o'tadi.
Biometrik ma'lumot o'rniga faqat kamera hodisalari va ularning davomiyligi
o'qituvchiga yuboriladi. Kamera faqat rozilik berilgan nazoratli imtihonda ishlaydi.
To'lov web checkoutda bajarilgach kurs ro'yxatda paydo bo'ladi.

Ilova ishga tushganda `GET /app/config` dagi minimal versiyani tekshiradi.
Ishlab chiqarishda `flutter build appbundle --dart-define=API_BASE_URL=https://<api-domen>`
bilan reliz yig'ing. iOS Release uchun HTTPS va imzolash Mac/Xcode'da tekshiriladi.

## Tuzilishi

| Fayl | Nima qiladi |
|---|---|
| `lib/api/api_client.dart` | Backend bilan aloqa. Har so'rovda `X-Device-ID`; refresh bir vaqtda faqat **bitta** (reuse detection'ga tushmaslik uchun) |
| `lib/api/api_error.dart` | `{"detail": {"code", "message"}}` xatolarini o'qiydi; internet yo'qligi alohida (`NetworkException`) |
| `lib/api/token_store.dart` | Tokenlar Android Keystore / iOS Keychain'da |
| `lib/device/device_identity.dart` | Qurilma ID'si. Android: `ANDROID_ID` ning SHA-256 xeshi (qayta o'rnatishda o'zgarmaydi). iOS: Keychain'dagi UUID |
| `android/.../MainActivity.kt` | `FLAG_SECURE` (skrinshot va ekran yozuvi qora chiqadi) + qurilma ID kanali |
| `lib/i18n/uz.dart` | Barcha matnlar |
| `lib/screens/` | Login, kurslar, rozilik, HLS pleeri va LiveKit tomoshabin ekrani |
| `lib/widgets/watermark_overlay.dart` | HLS va jonli videodagi qimirlovchi watermark |

## Himoya (bepul qatlamlar)

- **Ekran yozuvi**. Android'da `FLAG_SECURE` butun ilovaga qo'llanadi. iOS'da ekran yozuvi
  yoki akslantirish aniqlansa, HLS pleeri videoni yashiradi va pauzaga o'tadi.
- **Qurilma**: akkauntga ko'pi bilan 2 ta qurilma, bog'lash faqat o'quvchi roziligi bilan (backend qoidasi).
- **Sessiya**: boshqa qurilmadan kirilsa, bu yerda sessiya tugaydi va login sahifasi ochiladi.

## Ma'lum cheklovlar

- Android'da `ANDROID_ID` ilova imzo kaliti bilan bog'liq: debug va release build'lar **har xil** ID beradi
  (sinovda bitta telefon 2 ta qurilma o'rnini egallashi mumkin — o'qituvchi panelidan reset qilinadi).
- Rozilik matnlari (`lib/i18n/uz.dart`) vaqtinchalik — yakuniy matn yurist bilan kelishilishi kerak.
