# Qo'lda tekshirish ro'yxati

2026-12-05. Bandlar haqiqiy qurilma, provayder akkaunti, server yoki yurist
ishtirokini talab qiladi. Har natija uchun sana, muhiti va mas'ul kishini yozing.
Telefon raqami, token, imzolangan media havolasi va kassa kalitini natijaga qo'shmang.

## Bunny Stream va LiveKit

- [ ] Sinov Bunny kutubxonasi, CDN token autentifikatsiyasi va imzolangan webhookni
  sozlang. Paneldan TUS bilan video yuklang, tarmoqni uzib/yuklashni davom ettiring.
  Soxta webhook rad etilishini va haqiqiy webhookdan keyin dars tayyor bo'lishini tekshiring.
- [ ] Sinov kursida HLS ijrosini haqiqiy Android va iPhone'da oching. O'z akkauntiga
  bog'langan watermark, imzolangan URL muddati tugagach qayta ulanish va kursga kirish
  huquqi olinishi bilan ijroning yopilishini tekshiring.
- [ ] LiveKit'da o'qituvchi ovoz, kamera va ekran ulashishni boshlasin. Mobil o'quvchi
  faqat tomoshabin bo'lsin. Tarmoq uzilib tiklansa, efirga qaytish va dars yopilganda
  kursga qaytishini tekshiring. TURN bilan turli tarmoqlarda ham sinang.
- [ ] LiveKit Egress yozuvini yopiq vaqtinchalik omborga yozdiring. Egress webhookidan
  keyin Bunny URL Fetch importini, dars holatini va vaqtinchalik mp4 o'chishini tekshiring.
  Egress sovuq startida `websocket url timeout` chiqsa, yagona avtomatik qayta urinish
  va audit yozuvini ko'ring.

## iPhone

- [ ] Mac va Xcode'da Debug hamda Release build tayyorlang. Debug bilan LAN API'ga
  ulaning. Release HTTPS API va kamera izohini tekshiring.
- [ ] HLS ijrosi paytida ekran yozuvi yoki mirroringni boshlang. Video yopilib,
  ijro pauzaga o'tsin. Yozuv to'xtaganda himoya qoplami olib tashlanishini tekshiring.
- [ ] LiveKit jonli darsini Wi-Fi va mobil tarmoqda oching, ekranni aylantiring va
  fondan qayting. Yozuv yoki sessiya xatosida hisobga tegishli xabar ko'rinsin.
- [ ] Nazoratli imtihonda kameraga rozilikni va OS ruxsatini alohida sinang.
  Ruxsat rad etilganda yangi urinish ochilmasin. Ruxsat berilganda old kamera
  kichik ko'rinishda ishlasin. Yuz yo'qolishi, bir nechta yuz, bosh burilishi,
  kamera bandligi, ilova fonga o'tishi va iOS ekran yozuvi panel vaqt chizig'ida
  aks etsin. Yakunlangach kamera indikatori o'chsin va hodisalar bahoni o'zgartirmasin.

## Jismoniy Android telefon

- [ ] Relizga yaqin build'da HLS ijro/pauza, ±10 soniya, to'liq ekran, watermark,
  fondan qaytish va tarmoq uzilishidan tiklanishni tugmalar orqali tekshiring.
  Screenshot va ekran yozuvida `FLAG_SECURE` blokini tekshiring.
- [ ] Nazoratli va oddiy imtihon o'tkazing. Kamera faqat ruxsatli nazoratli urinishda
  ishga tushsin. Javob kiritib internetni uzing, tarmoq qaytgach saqlashni tekshiring.
  Muddat tugaguncha yetib bormagan javoblar haqida xabar ko'rinsin.
- [ ] Yangi install va imzolangan yangilanishda ikonka, splash, OS ruxsatlari va
  minimal versiya blokini tekshiring. Reliz signing kaliti egasining xavfsiz omborida
  saqlanadi. Sinov va ishlab chiqarish imzosi qurilma identifikatoriga ta'sir qiladi.

## Payme va Click sandbox

- [ ] Ega Payme merchant ID va TEST_KEY bilan sinov kassa ochsin. `account.order_id`,
  tiyin summasi va IKPU/o'ram/QQS fiskal ma'lumotlarini sozlang. Checkoutdan to'lang,
  order holati, kursga kirish va chekni tasdiqlang. So'ng qaytarishda pullik yozilish
  bekor bo'lishini tekshiring.
- [ ] CLICK merchantning sinov servisida Prepare va Complete manzillarini
  sozlang. To'g'ri va noto'g'ri summa, takroriy callback, salbiy Complete,
  qaytarish hamda qaytish sahifasini real sandboxda tekshiring.
  To'lov hali jarayonda bo'lsa, yangi provayderda ikkinchi to'lov ochilmasin.
- [ ] O'quvchi ilovasida kurs avtomatik paydo bo'lishini va qaytarilganda yopilishini
  tekshiring. Mobil interfeysda narx, xarid tugmasi va checkout havolasi bo'lmasin.
  Qo'lda mustaqil qo'shilgan o'quvchining huquqi saqlanishini ham tekshiring.

## O'zbekiston serveri

- [ ] [Deploy yo'riqnomasi](DEPLOY.md) bo'yicha haqiqiy DNS, Caddy TLS va
  HTTPS cheklarni o'tkazing. Backend, panel, Postgres va Redis sog'lom bo'lsin.
- [ ] Bitta sinov o'qituvchi va o'quvchi bilan login, imtihon, video, audit,
  checkout va panelni tekshiring. Xizmatdan oldin Redis va Postgres uzilishida
  `/readyz` 503, tiklanganda 200 qaytarishini sinang. Proxy mijozning qalbaki
  `X-Forwarded-For` qiymatini almashtirsin.
- [ ] Kunlik `cleanup` va backup rejalari ishlaganini ko'ring. Zaxira nusxasini
  boshqa bo'sh bazaga tiklab, yozuvlar va Alembic revisionni solishtiring.
  Loglarda so'rov identifikatori bo'lishini, maxfiy qiymatlar bo'lmasligini tekshiring.

## Yurist va ma'lumotlar joylashuvi

- [ ] Kamera va ma'lumotlarga rozilik, voyaga yetmaganlar uchun talablar, hodisalarni
  kim ko'rishi, saqlash muddati va o'chirish tartibini yuristga tasdiqlating.
- [ ] O'RQ-547 va O'RQ-1125 bo'yicha server, backup hamda video/provayderlarda qaysi
  toifalar saqlanishi, reyestr yoki transchegaraviy uzatish talablari tatbiqini
  hujjatlashtiring. [O'RQ-547](https://lex.uz/docs/-4396419),
  [O'RQ-1125](https://lex.uz/docs/-8099215).
