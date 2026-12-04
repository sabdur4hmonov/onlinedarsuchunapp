# Online Dars — himoyalangan kurs platformasi

O'zbekistondagi online o'qituvchilar uchun platforma.

| Papka | Nima | Holat |
|---|---|---|
| [`backend/`](backend/README.md) | FastAPI + PostgreSQL API | auth, qurilmalar, darslar, HLS video (Bunny Stream), VdoCipher, jonli darslar (LiveKit) + yozuv, imtihon va Payme/Click checkout |
| [`teacher-panel/`](teacher-panel/README.md) | O'qituvchi web paneli (Next.js) | kurslar, o'quvchilar, video darslar, jonli efir, hodisalar jurnali, imtihonlar, natijalar va to'lovlar |
| [`mobile/`](mobile/README.md) | Flutter o'quvchi ilovasi | login, qurilma bog'lash, rozilik, kurslar, HLS pleeri, LiveKit tomoshabin rejimi, imtihon va qurilmadagi kamera nazorati |

- Ishga tushirish: avval [backend/README.md](backend/README.md), keyin [teacher-panel/README.md](teacher-panel/README.md).
- Ishlab chiqarishga o'rnatish uchun [Docker, Caddy, migratsiya va zaxira yo'riqnomasi](docs/DEPLOY.md).
- Loyiha holati va yakuniy sinov sonlari [docs/PROGRESS.md](docs/PROGRESS.md) da.
- Jismoniy qurilma, provayder, server va yurist tekshiruvlari [qo'lda tekshiruvlar ro'yxati](docs/MANUAL_CHECKS.md) da.
- Ish qoidalari (AI yordamchi sessiyalari uchun): [CLAUDE.md](CLAUDE.md).
