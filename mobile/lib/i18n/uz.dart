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
  static const startupFailed = "Ilovani ishga tushirib bo'lmadi. Ulanishni tekshirib, qayta urinib ko'ring.";
  static const appError = "Xatolik yuz berdi. Ilovani qayta ochib ko'ring.";
  static const updateRequiredTitle = 'Ilovani yangilang';
  static String updateRequiredMessage(String version) =>
      'Davom etish uchun ilovaning $version yoki yangiroq versiyasini o’rnating.';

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

  static const exams = 'Imtihonlar';
  static const noExams = "Hozircha imtihon yo'q";
  static const examStart = 'Imtihonni boshlash';
  static const examCameraTitle = 'Imtihonda kamera nazorati';
  static const examCameraCollects =
      'Kamera kadrlari telefonda tahlil qilinadi. Rasm, video va yuz shabloni saqlanmaydi yoki yuborilmaydi. '
      "Faqat hodisa turi, vaqti, davomiyligi, yuzlar soni yoki bosh burchagi o'qituvchiga ko'rinadi. "
      "Bu ma'lumot bahoni avtomatik o'zgartirmaydi.";
  static const examCameraDenied = 'Bu imtihonni boshlash uchun sozlamalarda kameraga ruxsat bering.';
  static const examCameraInterrupted = 'Kamera ishlamayapti. Old kamera va ruxsatni tekshiring.';
  static const examEventsOffline = 'Nazorat hodisalari hali yuborilmadi. Ilova qayta urinadi.';
  static const examSubmit = 'Topshirish';
  static const examConfirm = 'Urinishni yakunlab, saqlangan javoblarni topshirasizmi?';
  static const examResultHidden = "Natija hozircha ko'rsatilmaydi";
  static const examCheckingResult = 'Vaqt tugadi. Serverdan natija olinmoqda.';
  static const examUnsynced = 'Javob qurilmada saqlandi. Ulanish tiklangach yuboriladi.';
  static const examDraftError = "Javobni qurilmaga saqlab bo'lmadi. Qayta urinib ko'ring.";
  static const examSubmitError = "Javoblar hali topshirilmadi. Ulanishni tekshirib, qayta urinib ko'ring.";
  static const examDeadlineUnsynced = 'Vaqt tugaguncha ayrim javoblar serverga yetib bormadi.';
  static const examAnswer = 'Javob';
  static const examPassed = "Imtihondan o'tdingiz";
  static const examFailed = "O'tish bali yetarli emas";
  static const examStatuses = {
    'in_progress': 'Davom etish', 'submitted': 'Topshirilgan',
    'expired': 'Vaqti tugagan', 'graded': 'Baholangan',
  };

  static String examRemaining(int seconds) =>
      "Qolgan vaqt: ${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}";
  static String examAttempt(int number, String status) =>
      '$number-urinish · ${examStatuses[status] ?? exams}';
  static String examScore(num score) => 'Natija: $score%';
  static String examPending(int count) => '$count ta javob yuborilmoqda';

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
      'Kamera (yurist tekshirishi uchun qoralama): faqat nazoratli imtihonda ruxsat bersam ishlaydi. '
      "Rasm, video va yuz shabloni saqlanmaydi. O'qituvchi faqat hodisalarni ko'radi.";
  static const consentData =
      "Ma'lumotlar: telefon raqamim va foydalanish ma'lumotlarim xizmat ko'rsatish va "
      'kontentni himoya qilish uchun qayta ishlanishiga roziman.';
  static const consentAccept = 'Roziman';

  static String minutes(int seconds) => '${(seconds / 60).ceil()} daqiqa';
}
