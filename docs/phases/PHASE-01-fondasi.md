# FASE 1: Fondasi

## Tujuan

Proyek Phoenix LiveView yang berjalan: kompilasi bersih, autentikasi, database, Docker, CI, tes dasar, dan penanda kepemilikan.

## Baca dulu

`CONTRIBUTING.md`, `docs/PROGRESS.md`, `docs/DECISIONS.md`, `docs/ENV_REPORT.md`, `docs/ARCHITECTURE.md` bagian 1, 8, 11.

## Pekerjaan

1. **Proyek**: buat aplikasi Phoenix bernama `orchestr` di akar repo (`mix phx.new . --app orchestr --module Orchestr --database postgres --binary-id`, sesuaikan dengan versi generator yang terpasang), dengan LiveView dan mailer bawaan. Jalankan `mix phx.gen.auth Accounts User users` (varian LiveView). Tambahkan `display_name` (wajib, maks 60) ke registrasi dan ke tabel `users`. Pertahankan hasil generator sedekat mungkin dengan aslinya (catat penyimpangan di `DECISIONS.md`).
2. **Dependensi**: tambahkan `tz`, `hammer`, `credo`, `sobelow`, `mix_audit`, `stream_data`, `floki`, serta `dialyxir` (hanya dev). Atur `Calendar.put_time_zone_database(Tz.TimeZoneDatabase)` di `Orchestr.Application`. Tambahkan alias `mix setup` yang menjalankan `deps.get`, `ecto.setup`, dan build aset.
3. **Infrastruktur dasar**: modul `Orchestr.Clock` (`now/0` membaca konfigurasi sehingga tes dapat menggantinya), plug rate limit berbasis Hammer yang dapat dipasang per rute (belum dipasang ke rute fitur), endpoint `GET /healthz` (menjalankan `SELECT 1`, mengembalikan 200 atau 503 tanpa detail internal), `filter_parameters` untuk `token`, `password`, `invite`, header keamanan dan CSP lewat `put_secure_browser_headers` yang kompatibel dengan LiveView, `check_origin` dari `PHX_HOST` di `runtime.exs`.
4. **Tampilan dasar**: layout root dengan `lang="id"`, `<meta name="author" content="Vassel Goleyu">`, footer `© 2026 Vassel Goleyu`, navigasi sederhana, beranda berisi tagline dan tombol masuk dan daftar, halaman 404 dan 500 berbahasa Indonesia, CSS mobile first yang kecil dan rapi. Terjemahkan teks halaman auth hasil generator ke Bahasa Indonesia yang natural.
5. **Docker**: `mix phx.gen.release --docker` lalu rapikan Dockerfile (multi-stage, user non-root), `docker-compose.yml` dengan layanan `db` (PostgreSQL, volume, healthcheck) dan `app` (build dari Dockerfile, bergantung pada `db`, memakai variabel `SECRET_KEY_BASE`, `DATABASE_URL`, `PHX_HOST`), modul `Orchestr.Release` dengan `migrate/0`, `.env.example` (tanpa rahasia), `.dockerignore`.
6. **Kepemilikan**: `LICENSE` proprietary (all rights reserved, Vassel Goleyu), `maintainers: ["Vassel Goleyu"]` di `mix.exs`, `README.md` awal (apa itu Orchestr, cara menjalankan, bagian "Author & License"), header hak cipta di semua `.ex` dan `.exs` buatan sendiri, `.gitignore` yang benar.
7. **Kualitas**: `.credo.exs` mode strict, `.formatter.exs` termasuk path yang relevan, CI `.github/workflows/ci.yml` (setup Elixir, service PostgreSQL, cache deps, `compile --warnings-as-errors`, `format --check-formatted`, `credo --strict`, `test`). Jangan membuat workflow yang push atau deploy.
8. **Tes**: tes bawaan generator tetap lulus (setelah disesuaikan), tes untuk `display_name` wajib, `/healthz` 200 saat database hidup, header keamanan hadir, `Orchestr.Clock` dapat diganti di tes, plug rate limit mengembalikan 429 setelah batas, build Docker berhasil bila Docker tersedia (laporkan jika tidak).
9. Verifikasi penuh, perbarui `PROGRESS.md` dan `QA_CHECKLIST.md` (D1, D6 sebagian), commit penutup.

## Exit criteria

- [x] `mix compile --warnings-as-errors`, format dan Credo strict lulus. PostgreSQL menjalankan 120 tes dengan nol gagal. Peringatan build dingin dependensi tercatat di `PROGRESS.md`.
- [x] Compose DB, `mix setup` dan `mix phx.server` berjalan. `RegistrationTest`, `ConfirmationTest` dan `UserSessionControllerTest` membuktikan registrasi, login dan logout.
- [x] Versi migrasi `20261126014434` diterapkan pada database kosong melalui `mix setup` dan startup rilis.
- [x] `SecurityHeadersTest`, `HealthControllerTest`, `RateLimitTest` dan `LoginRateLimitTest` lulus. Smoke test rilis memeriksa CSRF, origin WebSocket, dan status kesehatan 200/503/200.
- [x] `LICENSE`, `maintainers`, header file dan bagian README "Author & License" diverifikasi di staging. Tes markup membuktikan meta author dan footer.
- [x] `docker compose up -d --build --wait app` berhasil. Rilis berjalan sebagai UID 65534 dan menyajikan aset dengan digest.
- [x] `.github/workflows/ci.yml` lulus `actionlint` 1.7.7.
- [x] `PROGRESS.md` menandai fase selesai dan `DECISIONS.md` memuat D-115–D-120. Implementasi ada di `b74edf2` dan status akhir dicatat pada commit penutup.

## Larangan

Tidak membuat skema acara, item, atau log (itu Fase 2). Tidak menambah pustaka UI atau JavaScript. Tidak menaruh rahasia di repo.
