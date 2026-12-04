/// All user-facing texts (Uzbek). Keep strings here, not inside widgets.
class S {
  S._();

  static const appTitle = 'Online Dars';

  // Login
  static const loginTitle = 'Kirish';
  static const phoneLabel = 'Telefon raqam';
  static const phoneHint = '+998 90 123 45 67';
  static const passwordLabel = 'Parol';
  static const loginButton = 'Kirish';
  static const fillAllFields = 'Telefon raqam va parolni kiriting';

  // Device binding
  static const bindTitle = "Qurilmani bog'lash";
  static const bindConfirm = "Ha, bog'lash";
  static const bindCancel = "Yo'q";

  // Common
  static const networkError =
      "Internetga ulanib bo'lmadi. Aloqani tekshirib, qayta urinib ko'ring";
  static const retry = 'Qayta urinish';
  static const logout = 'Chiqish';
  static const loading = 'Yuklanmoqda...';

  // Courses
  static const myCourses = 'Mening kurslarim';
  static const noCourses =
      "Siz hali hech qanday kursga yozilmagansiz. O'qituvchingizga murojaat qiling.";
  static const lessons = 'Video darslar';
  static const noLessons = "Hozircha tayyor darslar yo'q";
  static const liveLessons = 'Jonli darslar';
  static const liveNow = 'Efirda';
  static const scheduled = 'Rejalashtirilgan';
  static const liveConnecting = 'Jonli darsga ulanmoqda…';
  static const waitingForTeacher = "O'qituvchining efiri kutilmoqda…";
  static const liveReconnecting = 'Ulanish tiklanmoqda…';
  static const liveAudio = 'Jonli ovoz';
  static const liveEnded = 'Jonli dars tugadi.';
  static const liveConnectionFailed = "Jonli darsga ulanib bo'lmadi.";

  // Video player
  static const premiumPlayerRequired =
      "Bu darsni ko'rish uchun Premium pleer kerak.";
  static const playerError =
      "Videoni ijro etib bo'lmadi. Qayta urinib ko'ring.";
  static const screenCaptureWarning =
      "Ekran yozilayotgani uchun video to'xtatildi.";
  static const play = 'Ijro etish';
  static const pause = 'To‘xtatib turish';
  static const backTenSeconds = '10 soniya orqaga';
  static const forwardTenSeconds = '10 soniya oldinga';
  static const videoPosition = 'Video vaqti';
  static const fullscreen = "To'liq ekran";
  static const exitFullscreen = "To'liq ekrandan chiqish";

  // Consent
  static const consentTitle = 'Rozilik';
  static const consentIntro =
      "Kurs darslarini ko'rish uchun quyidagilarga rozilik berishingiz kerak:";
  static const consentCamera =
      'Kamera: imtihon va darslar paytida kamera orqali nazorat qilinishiga roziman.';
  static const consentData =
      "Ma'lumotlar: telefon raqamim va foydalanish ma'lumotlarim xizmat ko'rsatish va "
      'kontentni himoya qilish uchun qayta ishlanishiga roziman.';
  static const consentAccept = 'Roziman';

  static String minutes(int seconds) => '${(seconds / 60).ceil()} daqiqa';
}
