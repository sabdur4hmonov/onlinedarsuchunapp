# Ishlab chiqarishga o'rnatish

## Server

O'zbekistonda joylashgan Linux serverda Docker Engine va Compose v2 ishlating.
Boshlang'ich konfiguratsiya uchun 2–4 vCPU, 4 GB RAM va kamida 40 GB SSD
ajrating. Agar LiveKit va Egress shu serverda ishlasa, sig'imni alohida sinang.
Panel uchun `APP_DOMAIN`, mobil API uchun `API_DOMAIN` daraxtini serverga
DNS orqali yo'naltiring. Caddy uchun 80 va 443 TCP, HTTP/3 uchun 443 UDP ochiq bo'ladi.
PostgreSQL va Redis portlari hostga chiqarilmaydi.

## Birinchi o'rnatish

1. Repo nusxasini oling va `deploy` katalogiga o'ting.
2. Serverning `deploy/.env` faylini yarating va huquqlarini `chmod 600 .env` qiling.
   `APP_DOMAIN`, `API_DOMAIN`, `POSTGRES_DB`, `POSTGRES_USER`, `POSTGRES_PASSWORD`,
   `DATABASE_URL` va `JWT_SECRET` ni sozlang. `DATABASE_URL` dagi host `db`,
   sxema `postgresql+asyncpg`, parol esa URL formatida kodlangan bo'ladi.
   `JWT_SECRET` kamida 32 belgidan iborat tasodifiy qiymat bo'ladi.
3. [Backend sozlamalaridan](../backend/README.md) video, LiveKit va yozuvlar ombori
   uchun ishlab chiqarish provayderlarini kiriting. To'lov yoqilsa,
   VdoCipher yuklash uchun `PANEL_EXTRA_CONNECT_SRC` ga ruxsat berilgan HTTPS
   originni kiriting. `CHECKOUT_PUBLIC_URL` ni panel domenidagi HTTPS `/checkout` manziliga
   o'rnating. Payme va Click kalitlari faqat shu faylga yoziladi.
4. Konfiguratsiya va migratsiyani tekshiring.

   ```sh
   docker compose -f docker-compose.prod.yml config -q
   docker compose -f docker-compose.prod.yml build
   docker compose -f docker-compose.prod.yml up -d db redis
   docker compose -f docker-compose.prod.yml run --rm backend alembic upgrade head
   docker compose -f docker-compose.prod.yml up -d
   docker compose -f docker-compose.prod.yml ps
   ```

5. O'qituvchi yaratish uchun quyidagi buyruqni ishga tushiring. Parol terminalda interaktiv olinadi.

   ```sh
   docker compose -f docker-compose.prod.yml exec backend python -m app.cli create-teacher --phone <telefon> --name <ism>
   ```

`APP_DOMAIN` brauzer paneli, `/checkout` va `/payments/*` manzillarini
xizmat qiladi. `API_DOMAIN` mobil API va video yoki LiveKit webhooklari
uchun. Caddy avtomatik TLS oladi va tashqaridan kelgan `X-Forwarded-For` ni
ulanish IP manzili bilan almashtiradi. Backend faqat edge tarmog'idagi Caddy va panel
IP manzillariga ishonadi. Default subnet boshqa tarmoqqa to'g'ri kelsa, Compose
subnet, statik IP manzillari va `TRUSTED_PROXY_IPS` ni birgalikda o'zgartiring.
API yoki panel portini hostga bevosita chiqarmang.

## Yangilash

Avval zaxira nusxasini olish va tiklashga yaroqliligini tekshirish kerak.
Yangi commitni serverga olgach, `build`, `run --rm backend alembic upgrade head`
va `up -d` buyruqlarini takrorlang. Migratsiya orqaga mos kelmasa, oldingi
backendni texnik xizmat vaqtida to'xtating. Migratsiya muvaffaqiyatsiz bo'lsa,
yangi backendni ishga tushirishdan oldin uning chiqishini tekshiring.

## Zaxira, tiklash va monitoring

Kunlik soat 02:00 da `sh /srv/onlinedars/deploy/backup.sh` ni cron yoki systemd
timer orqali bajaring. Skript `pg_dump` custom arxivini `pg_restore --list`
bilan tekshiradi va tayyor arxivni atomar nomlaydi. Default papka
`/var/backups/online-dars`, default saqlash muddati 14 kun.
`BACKUP_DIR` va `BACKUP_RETENTION_DAYS` ni xizmat muhitida sozlash mumkin.
Zaxiraning shifrlangan ikkinchi nusxasini alohida O'zbekiston serverida saqlang.

Tiklashni avval bo'sh sinov bazasida tekshiring. PostgreSQL konteyneridagi
`POSTGRES_USER` huquqlaridan foydalaniladi. Shu katalogdan mavjud arxivga yo'l berib ishga tushiring.

```sh
docker compose -f docker-compose.prod.yml exec -T db sh -c 'createdb -U "$POSTGRES_USER" restore_check'
docker compose -f docker-compose.prod.yml exec -T db sh -c \
  'pg_restore --exit-on-error --single-transaction --no-owner -U "$POSTGRES_USER" -d restore_check' < /path/to/backup.dump
```

Tiklangan bazada kerakli jadvallar, Alembic revision, login va kurs ma'lumotlarini
tekshiring. Ishlab chiqarishga qaytishda avval yozuvchi xizmatlarni to'xtating,
tiklangan bazani tekshiring va keyin `DATABASE_URL` ni unga yo'naltiring.

`/healthz` API jarayoni ishlayotganini, `/readyz` PostgreSQL va Redis ulanishini
ko'rsatadi. Tashqi monitor orqali ikkisini kuzating. Backend JSON loglarida
`request_id`, marshrut shabloni, holat va javob vaqti bor.
`docker compose -f docker-compose.prod.yml logs -f backend` bilan kuzating.
Proxy 5xx, disk sig'imi, sertifikat, backup va Redis javob vaqtiga ogohlantirish
qo'ying. Har kuni `docker compose -f docker-compose.prod.yml exec -T backend
python -m app.cli cleanup` ni rejalashtiring.

## LiveKit

LiveKit Cloud'da `LIVEKIT_URL`, `LIVEKIT_API_KEY`, `LIVEKIT_API_SECRET` va
HTTPS `/webhooks/livekit` manzilini sozlang. Egress yozuvi maqsadi shaxsga doir
ma'lumot joylashuvi bo'yicha yurist tasdiqlagan yopiq S3 ombori bo'ladi.
O'qituvchi panelidagi CSP uchun `LIVEKIT_URL` public WebSocket origin bo'ladi.

Self-hosted variant uchun `docker-compose.livekit.yml` ni ikkinchi Compose fayli
sifatida qo'shing. `LIVEKIT_DOMAIN` ni livekit domeniga, `LIVEKIT_URL` ni shu
domenning WSS manziliga, `LIVEKIT_API_URL` ni konteynerdagi `http://livekit:7880`
manziliga sozlang. `LIVEKIT_KEYS` qiymati LiveKit kutgan API key va secret juftligidan
iborat. `livekit.yaml` orqali webhook URL, webhook API key identifikatori va TURN
sozlanadi. 7881 TCP va 7882 UDP ochiq bo'ladi. TURN va TLS'ni
[LiveKit self-hosting qo'llanmasi](https://docs.livekit.io/transport/self-hosting/deployment/)
bo'yicha tarmoqda sinang. Faqat serverdagi `.env` faylida maxfiy qiymatlar saqlanadi.

## Shaxsga doir ma'lumotlar

Loyiha ishlab chiqarish siyosatiga ko'ra o'quvchi ma'lumotlari, PostgreSQL, Redis
va zaxiralar O'zbekistondagi serverlarda joylashadi. O'RQ-547 ning amaldagi
matni va O'RQ-1125 bilan o'zgartirilgan hududiy saqlash qoidalarini yurist
ma'lumot toifalari, reyestr, transchegaraviy uzatish, provayderlar va rozilik
matnlari bo'yicha tasdiqlaydi. [O'RQ-547](https://lex.uz/docs/-4396419),
[O'RQ-1125](https://lex.uz/docs/-8099215).
