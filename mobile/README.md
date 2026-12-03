# mobile — Online Dars o'quvchi ilovasi (Flutter)

3-bosqich, 1-qism: login, qurilma bog'lash, rozilik, kurslarim, kurs ichidagi darslar va jonli darslar ro'yxati.
Video pleer va jonli darsga qo'shilish — keyingi qismlarda.

## Birinchi marta sozlash

Android/iOS papkalari repoda bor (`flutter create` bilan yaratilgan, ilova nomi "Online Dars",
paket `uz.onlinedars.student`). Toza klondan keyin:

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

Debug build `http://` ga ruxsat beradi (`android/app/src/debug/AndroidManifest.xml`). Release faqat `https://`.

## Tuzilishi

| Fayl | Nima qiladi |
|---|---|
| `lib/api/api_client.dart` | Backend bilan aloqa. Har so'rovda `X-Device-ID`; refresh bir vaqtda faqat **bitta** (reuse detection'ga tushmaslik uchun) |
| `lib/api/api_error.dart` | `{"detail": {"code", "message"}}` xatolarini o'qiydi; internet yo'qligi alohida (`NetworkException`) |
| `lib/api/token_store.dart` | Tokenlar Android Keystore / iOS Keychain'da |
| `lib/device/device_identity.dart` | Qurilma ID'si. Android: `ANDROID_ID` ning SHA-256 xeshi (qayta o'rnatishda o'zgarmaydi). iOS: Keychain'dagi UUID |
| `android/.../MainActivity.kt` | `FLAG_SECURE` (skrinshot va ekran yozuvi qora chiqadi) + qurilma ID kanali |
| `lib/i18n/uz.dart` | Barcha matnlar |
| `lib/screens/` | Login, kurslar, kurs, rozilik |

## Himoya (bepul qatlamlar)

- **Ekran yozuvi**: Android'da `FLAG_SECURE` butun ilova uchun. iOS uchun ekran yozuvini aniqlab videoni
  yashirish — pleer qismida qo'shiladi.
- **Qurilma**: akkauntga ko'pi bilan 2 ta qurilma, bog'lash faqat o'quvchi roziligi bilan (backend qoidasi).
- **Sessiya**: boshqa qurilmadan kirilsa, bu yerda sessiya tugaydi va login sahifasi ochiladi.

## Ma'lum cheklovlar

- Android'da `ANDROID_ID` ilova imzo kaliti bilan bog'liq: debug va release build'lar **har xil** ID beradi
  (sinovda bitta telefon 2 ta qurilma o'rnini egallashi mumkin — o'qituvchi panelidan reset qilinadi).
- iOS'da lokal `http://` uchun `Info.plist` ga `NSAppTransportSecurity` → `NSAllowsLocalNetworking` kerak bo'ladi.
- Rozilik matnlari (`lib/i18n/uz.dart`) vaqtinchalik — yakuniy matn yurist bilan kelishilishi kerak.
