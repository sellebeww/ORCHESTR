# Panduan kontribusi Orchestr

Panduan ini mencatat aturan domain, standar kode, dan langkah verifikasi Orchestr.

## Misi

Orchestr adalah alat run-of-show waktu nyata untuk acara kampus dan komunitas. Rundown disusun kolaboratif, pemegang kendali menekan mulai dan selesai untuk tiap mata acara, waktu mata acara berikutnya bergeser otomatis, dan setiap perubahan tersinkron seketika ke seluruh kru. Tiap kru melihat tampilan sesuai perannya. Log waktu aktual menjadi laporan evaluasi dan bahan LPJ.

Pemilik dan pemegang hak cipta: Vassel Goleyu.

## Alur kerja setiap fase

1. Baca berurutan: `docs/PROGRESS.md`, `docs/DECISIONS.md`, file fase aktif di `docs/phases/`, lalu bagian relevan `docs/ARCHITECTURE.md`.
2. Buka ulang file fase aktif sebelum memulai setiap sub-langkah dan sebelum menyatakan fase selesai. File fase adalah daftar kerja hidup: centang `[x]` hanya setelah terbukti.
3. Selesaikan perubahan kode, migrasi, tes, dan dokumentasi yang diperlukan.
4. Setelah setiap unit kerja yang berarti, jalankan perintah verifikasi. Jangan menumpuk perubahan besar tanpa kompilasi dan tes.
5. Jika ada kegagalan, perbaiki akar masalahnya lalu ulangi sampai hijau. Dilarang menyembunyikan masalah dengan `@tag :skip`, `@tag :pending`, menghapus asersi, atau mematikan aturan Credo tanpa alasan tertulis di `DECISIONS.md`.
6. Di akhir fase: semua exit criteria tercentang dengan bukti, perbarui `docs/PROGRESS.md`, catat keputusan baru di `docs/DECISIONS.md`, lalu commit.
7. Jika ada hal ambigu, ambil keputusan default yang paling aman dan sederhana, tulis di `docs/DECISIONS.md` (nomor D-xxx, alasan singkat), lalu lanjut. Berhenti bertanya hanya jika keputusan tidak bisa dibatalkan dan bisa berarah dua.

## Stack (tetap, jangan diganti)

- Elixir dan Phoenix (versi stabil terbaru yang terpasang, dicatat di `DECISIONS.md` pada Fase 0) dengan Phoenix LiveView. HTML, CSS, dan sedikit JavaScript (hanya hook kecil, tanpa framework JS).
- Ecto dan PostgreSQL (`ecto_sql`, `postgrex`). Migrasi disimpan di repo.
- `Phoenix.PubSub` dan `Phoenix.Presence` untuk siaran perubahan dan status daring. Satu proses `GenServer` per acara (di bawah `DynamicSupervisor` dan `Registry`) untuk menyerialkan perintah.
- Autentikasi pengguna dengan generator bawaan `mix phx.gen.auth`.
- Pustaka tambahan yang diizinkan: `tz` (zona waktu), `hammer` (rate limit), `credo`, `sobelow`, `mix_audit`, `stream_data`, `floki` (tes), `dialyxir` (opsional di Fase 7).
- Docker (Dockerfile rilis multi-stage dan `docker-compose.yml` dengan PostgreSQL) dan Git.
- Tanpa framework UI tambahan dan tanpa Node build berat. Gunakan aset bawaan Phoenix (esbuild, Tailwind bawaan generator bila ada) dan CSS sendiri yang kecil.

## Struktur

```
lib/orchestr/accounts/            hasil phx.gen.auth
lib/orchestr/events/              konteks Events: schema, Policy, Schedule (murni), EventServer, Supervisor
lib/orchestr/crew/                tautan kru dan tampilan per peran
lib/orchestr/reports/             laporan waktu aktual dan CSV
lib/orchestr_web/live/            LiveView: dashboard, editor, panel kendali, tampilan kru, laporan, pengaturan
lib/orchestr_web/controllers/     snapshot, cetak, ekspor, healthz
test/                             ExUnit, LiveViewTest, property test
docs/                             dokumentasi arsitektur, keputusan, dan verifikasi
```

## Invarian domain (tidak boleh dilanggar, harus punya tes)

1. Hanya satu mata acara berstatus `running` per acara (dijamin partial unique index di database dan oleh `EventServer`).
2. Semua mutasi state acara (mulai, selesai, lewati, urungkan, ubah, tambah, hapus, ubah urutan) lewat `EventServer` milik acara itu, sehingga serial. Setiap mutasi menaikkan `rev`, ditulis ke database dalam transaksi, dan baru disiarkan lewat PubSub setelah commit berhasil.
3. Mata acara berstatus `done` tidak bisa diubah, dipindah, atau dihapus. Hanya `run_note` yang boleh diisi setelahnya.
4. Mata acara hanya boleh dimulai bila semua mata acara sebelumnya berstatus `done` atau `skipped`. Memulai mata acara saat ada yang `running` menyelesaikan yang lama pada timestamp yang sama, secara atomik.
5. Jadwal proyeksi (pergeseran waktu) dihitung oleh fungsi murni `Orchestr.Events.Schedule` dari data tersimpan dan `now`. Tidak ada kolom jadwal turunan yang disimpan.
6. Log aktual (`run_logs`) hanya bertambah (append-only). Urungkan menambah entri kompensasi, tidak menghapus entri.
7. Tampilan per peran disaring di server: proses LiveView kru tidak pernah menerima catatan atau data peran lain.
8. Setiap perintah mutasi memeriksa `Orchestr.Events.Policy` di server (bukan hanya menyembunyikan tombol), termasuk di setiap `handle_event`.
9. Token tautan kru: 32 byte acak, hanya hash SHA-256 yang disimpan, dapat dicabut, punya kedaluwarsa. Perbandingan memakai `Plug.Crypto.secure_compare/2`.
10. Acara berstatus `finished` bersifat final. Tidak ada mutasi rundown atau log sesudahnya.
11. Waktu disimpan UTC (`utc_datetime_usec`) dan ditampilkan dalam zona waktu acara (default Asia/Jakarta).
12. Data yang disimpan Presence hanya nama tampilan, peran tampilan, dan waktu bergabung.

## Aturan kode

- Bahasa kode, komentar, dan nama identifier: Inggris. Teks antarmuka: Bahasa Indonesia yang natural, singkat, sopan.
- Gaya idiomatis Elixir: pattern matching, `with`, fungsi kecil, fungsi publik di konteks punya `@spec` dan `@doc`, kembalian `{:ok, _}` atau `{:error, _}`. Jangan memakai `String.to_atom/1` pada input pengguna. Hindari N+1 (preload atau query agregat).
- Logika murni (jadwal, perhitungan laporan) dipisah dari proses dan database agar bisa diuji dengan property test.
- Waktu selalu lewat fungsi yang bisa diganti di tes (misalnya `Orchestr.Clock` yang membaca konfigurasi). Jangan memakai `Process.sleep/1` di tes. Gunakan `start_supervised!/1`, `assert_receive`, dan `Ecto.Adapters.SQL.Sandbox`.
- Tidak ada rahasia di repo. Konfigurasi lewat `config/runtime.exs` dan variabel lingkungan.
- Setiap file `.ex` dan `.exs` buatan sendiri diawali: `# Copyright (c) 2026 Vassel Goleyu. All rights reserved.` (lewati file hasil generate yang tidak diubah, mis. migrasi auth bawaan generator bila diubah ulang oleh generator).

## Keamanan (wajib)

CSRF aktif (bawaan Phoenix), header keamanan dan CSP lewat `put_secure_browser_headers`, `check_origin` dikonfigurasi benar di produksi, rate limiting pada `/c/*`, `/join/*`, dan login, parameter sensitif difilter dari log (`filter_parameters`), token tidak pernah masuk log, `Sobelow` tanpa temuan High, `mix deps.audit` bersih, otorisasi di server untuk setiap aksi.

## Git dan kepemilikan

- Commit kecil dengan pesan Conventional Commits (`feat:`, `fix:`, `test:`, `docs:`, `chore:`). Satu commit penutup per fase: `chore(phase-N): selesai`.
- Gunakan pesan commit yang menjelaskan perubahan dan pertahankan identitas Git yang dikonfigurasi pemilik.
- Pastikan ada: `LICENSE` (proprietary, all rights reserved, Vassel Goleyu), `maintainers: ["Vassel Goleyu"]` di `mix.exs`, bagian "Author & License" di `README.md`, `<meta name="author" content="Vassel Goleyu">` dan footer hak cipta di layout root.

## Batas scope (dilarang)

Jangan menambah fitur di luar `docs/PROJECT_BRIEF.md`. Contoh yang DILARANG: templat rundown, notifikasi WhatsApp atau email ke kru, chat, aplikasi mobile native, integrasi kalender, multi-bahasa, jadwal dengan waktu tetap yang tidak bergeser, ekspor PDF di server, service worker. Ide tambahan hanya dicatat di bagian "Ide di luar scope" pada `docs/DECISIONS.md`.

## Perintah verifikasi

```
mix deps.get
mix compile --warnings-as-errors
mix format --check-formatted
mix credo --strict
mix test
```

Dari Fase 7 ditambah: `mix sobelow --exit medium`, `mix deps.audit`, `mix hex.audit`, dan (bila layak) `mix dialyzer`. Tes membutuhkan PostgreSQL: `docker compose up -d db`, atau atur `DATABASE_URL` ke PostgreSQL lokal. Jika database tidak tersedia, tes harus gagal dengan pesan jelas dan hal itu dilaporkan di `PROGRESS.md`, bukan dilewati diam-diam.

## Definisi selesai (setiap fase)

Kompilasi tanpa warning, semua tes hijau, format dan Credo bersih, exit criteria fase tercentang dengan bukti (nama tes atau perintah), `PROGRESS.md` dan `DECISIONS.md` terbarui, commit penutup dibuat.
