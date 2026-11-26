# FASE 0: Analisis dan Perencanaan


## Tujuan

Memastikan lingkungan siap dan rancangan di `ARCHITECTURE.md` benar, lengkap, dan tidak ambigu sebelum menulis kode.

## Baca dulu

`CONTRIBUTING.md`, `docs/PROJECT_BRIEF.md`, `docs/ARCHITECTURE.md`, `docs/DECISIONS.md`, `docs/PROGRESS.md`.

## Pekerjaan

1. **Audit lingkungan.** Jalankan dan catat hasil di `docs/ENV_REPORT.md`: `elixir --version` (termasuk versi OTP), `mix --version`, `git --version`, `docker --version` dan `docker ps`, ketersediaan PostgreSQL lokal, `mix archive` (apakah `phx_new` terpasang, bila belum coba `mix archive.install hex phx_new`), akses Hex.pm dan GitHub (Phoenix mengunduh binary esbuild dan Tailwind saat build). Buat proyek sementara di folder temp, jalankan `mix deps.get` dengan `phoenix`, `phoenix_live_view`, `ecto_sql`, `postgrex`, `tz`, `hammer`, `credo`, `sobelow`, `mix_audit`, `stream_data`, `floki`, `dialyxir`, lalu hapus. Tentukan versi Elixir, OTP, dan Phoenix yang dipakai, serta strategi database tes (`docker compose` PostgreSQL atau `DATABASE_URL` lokal). Catat sebagai D-1xx.
2. **Validasi arsitektur.** Baca `ARCHITECTURE.md` dengan kritis. Cari kontradiksi, aturan yang tidak bisa diuji, celah keamanan, dan kasus tepi. Daftar minimal yang harus dijawab dengan aturan tertulis: acara tanpa item; dua controller menekan mulai bersamaan; durasi item yang sedang berjalan diubah menjadi lebih kecil dari waktu yang sudah berlalu; `reorder` bersamaan dengan `start_item`; memulai item saat item lama masih berjalan; urungkan sesudah ada perubahan rundown atau item yang urungannya sudah dihapus; menghapus item pending yang dirujuk entri log; item ditambahkan saat live dan posisinya; mengakhiri acara saat ada item berjalan; proses `EventServer` crash tepat sesudah commit database dan sebelum memperbarui memori; gelombang reconnect 50 klien setelah server restart; selisih jam klien dan server; acara yang `starts_at`-nya di masa depan atau sudah lewat saat dimulai; zona waktu dengan DST; nama kru ganda atau berisi HTML; tautan kru dibuka di banyak perangkat; pencabutan tautan saat kru masih terhubung. Perbaiki dokumen secara langsung bila ada kesalahan nyata, catat tiap perubahan di `DECISIONS.md`. Jangan menambah fitur.
3. **Daftar dependensi** beserta versi stabil terbaru yang kompatibel, ditulis di `ENV_REPORT.md`. Hindari paket yang tidak perlu.
4. **Rencana tes.** Buat `docs/TEST_PLAN.md`: untuk setiap invarian di `CONTRIBUTING.md` dan setiap baris `QA_CHECKLIST.md`, tulis jenis tes (unit, property, integrasi, LiveViewTest, E2E), lokasi file tes yang direncanakan, dan fase tempat tes itu dibuat.
5. **Risiko.** Tulis 5 sampai 10 risiko teknis teratas beserta mitigasinya di bagian akhir `ENV_REPORT.md` (misalnya konsistensi memori dan database, kebocoran antar peran, koneksi buruk, kurva belajar). Jika ada akses web, cek singkat apakah ada produk rundown real-time yang sangat mirip dan gratis berbahasa Indonesia, catat satu paragraf, tidak memblokir.
6. **Konvensi.** Putuskan dan catat: nama kunci konfigurasi, penamaan migrasi, struktur modul `lib/orchestr/events`, gaya komponen HEEx, dan cara memberi nama topik PubSub.
7. Perbarui `PROGRESS.md` (Fase 0 SELESAI) dan commit: `docs(phase-0): analisis dan rencana`.

## Exit criteria

- [x] `docs/ENV_REPORT.md` mencatat toolchain, hasil Docker/PostgreSQL, `mix archive`, resolusi 12 dependensi, akses aset, dan sembilan risiko.
- [x] D-100 dan D-101 mencatat versi dan strategi database tes yang diuji dengan `SELECT 1`.
- [x] Bagian 1–7 dan 10 `ARCHITECTURE.md` menjawab 17 kasus tepi. Perubahannya dicatat dalam D-102–D-109 dan D-114.
- [x] Validator mengonfirmasi 12 invarian dan 38 baris QA di `docs/TEST_PLAN.md`, masing-masing dengan jenis, lokasi, fase, dan bukti yang diharapkan.
- [x] Pemeriksaan pohon repo menemukan nol file `.ex` atau `.exs`. Proyek audit sementara sudah dibersihkan.
- [x] `PROGRESS.md` menandai Fase 0 selesai. Hasil analisis tersimpan di `8522a45` dengan pesan `docs(phase-0): analisis dan rencana`.

## Larangan

Tidak menulis kode aplikasi. Tidak mengubah `PROJECT_BRIEF.md`. Tidak mengganti stack.
