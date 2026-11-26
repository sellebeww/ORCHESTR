# Laporan lingkungan Orchestr

Audit 26 November 2026 pada macOS 14.8.9 (arm64). D-100 dan D-101 mencatat pilihan toolchain serta database.

## Perintah dan hasil

| Pemeriksaan | Hasil |
| --- | --- |
| `elixir --version` | Binary host tidak ditemukan. Container resmi `elixir:1.20.5-otp-29` menjalankan Elixir 1.20.5 dan Erlang/OTP 29 dengan ERTS 17.1.2. File `OTP_VERSION` melaporkan 29.1.3. |
| `mix --version` | Binary host tidak ditemukan. Container menjalankan Mix 1.20.5 dengan OTP 29. |
| `git --version` | Git 2.39.3 (Apple Git-146). Direktori kerja awal belum memiliki `.git`. Git diinisialisasi pada cabang `main`. |
| `docker --version`, `docker compose version`, `docker ps` | Docker 29.8.1 dan Compose v5.5.1. Socket Docker Desktop perlu akses di luar sandbox. Dengan akses itu `docker ps` berhasil. |
| PostgreSQL lokal | `psql` dan `pg_isready` 18.7 ada di `/opt/homebrew/opt/libpq/bin`, di luar PATH. Tidak ada respons dari `127.0.0.1:5432`. Container PostgreSQL proyek lain tidak dipakai. |
| PostgreSQL Docker | Container baru `postgres:18.7` menerima koneksi lokal dalam container. Query `SELECT current_setting('server_version'), 1` mengembalikan versi 18.7 dan nilai 1. Container dihentikan dan dihapus setelah audit. |
| Hex.pm, repo Hex, GitHub | DNS dibatasi di shell sandbox. Dengan akses jaringan, `hex.pm`, indeks `repo.hex.pm/installs/hex-1.x.csv`, dan `github.com` mengembalikan HTTP 200. |
| Aset bawaan generator | Template `phx_new` 1.8.17 menunjuk esbuild 0.25.4 dan Tailwind 4.3.3. Cek HEAD pada URL Linux ARM64 mengembalikan HTTP 200 untuk keduanya. Build aset lengkap masuk Fase 1. [esbuild dari npm](https://registry.npmjs.org/@esbuild/linux-arm64/-/linux-arm64-0.25.4.tgz) dan [Tailwind dari GitHub](https://github.com/tailwindlabs/tailwindcss/releases/download/v4.3.3/tailwindcss-linux-arm64) |
| `mix archive` | Awalnya kosong di container. `mix local.hex --force` memasang Hex 2.7.0. `mix archive.install hex phx_new 1.8.17 --force` berhasil dan `mix phx.new --version` mengonfirmasi 1.8.17. |
| `mix deps.get` | Berhasil menyelesaikan dan mengunduh seluruh 12 dependensi di proyek Mix sementara dalam container sekali pakai. Proyek dibuat di direktori `mktemp`, dihapus saat keluar, dan tidak dipasang di host. |
| `mix compile --warnings-as-errors` | Proyek audit dan seluruh dependensi berhasil dikompilasi (exit 0). Dependensi transitif Erlang `yamerl` 0.10.0 mengeluarkan peringatan deprecation `catch ...` dari Rebar pada build bersih dengan OTP 29. |

## Database tes

Pakai layanan `db` dari `docker compose up -d db` dengan image `postgres:18.7` dan database tes terpisah. Fase 1 menambahkan Compose, migrasi, konfigurasi SQL Sandbox dan dukungan `DATABASE_URL` untuk PostgreSQL lokal. Jika database belum siap, tes integrasi berhenti dengan pesan jelas. Instalasi Elixir di host belum diperlukan untuk audit ini. Pada host ini toolchain yang terbukti tersedia di container.

## Dependensi

Versi stabil dicek pada API rilis Hex dan diselesaikan bersama oleh `mix deps.get` dengan versi eksplisit. Syarat Elixir di bawah berasal dari metadata rilis. Fase 1 menghasilkan `mix.lock` dari proyek Phoenix nyata, termasuk dependensi bawaan generator.

| Paket | Versi stabil | Syarat Elixir | Pemakaian |
| --- | --- | --- | --- |
| [phoenix](https://hex.pm/packages/phoenix/1.8.17) | 1.8.17 | `~> 1.15` | Framework web, PubSub dan Presence melalui stack Phoenix |
| [phx_new](https://hex.pm/packages/phx_new/1.8.17) | 1.8.17 | `~> 1.17` | Archive generator, di luar dependensi aplikasi |
| [phoenix_live_view](https://hex.pm/packages/phoenix_live_view/1.2.15) | 1.2.15 | `~> 1.15` | LiveView dan HEEx |
| [ecto_sql](https://hex.pm/packages/ecto_sql/3.14.0) | 3.14.0 | `~> 1.15` | Migrasi, transaksi, dan SQL Sandbox |
| [postgrex](https://hex.pm/packages/postgrex/0.23.0) | 0.23.0 | `~> 1.15` | Driver PostgreSQL |
| [tz](https://hex.pm/packages/tz/0.28.4) | 0.28.4 | `~> 1.9` | Zona IANA dan DST |
| [hammer](https://hex.pm/packages/hammer/7.6.0) | 7.6.0 | `~> 1.14` | Rate limit |
| [credo](https://hex.pm/packages/credo/1.7.19) | 1.7.19 | `>= 1.13.0` | Analisis kode untuk dev/tes |
| [sobelow](https://hex.pm/packages/sobelow/0.19.0) | 0.19.0 | `~> 1.12` | Audit keamanan dev/CI |
| [mix_audit](https://hex.pm/packages/mix_audit/2.1.5) | 2.1.5 | `~> 1.8` | Audit dependensi dev/CI |
| [stream_data](https://hex.pm/packages/stream_data/1.4.0) | 1.4.0 | `~> 1.14` | Property test |
| [floki](https://hex.pm/packages/floki/0.38.5) | 0.38.5 | `~> 1.15` | Pemeriksaan HTML dalam tes |
| [dialyxir](https://hex.pm/packages/dialyxir/1.4.9) | 1.4.9 | `>= 1.6.0` | Analisis tipe opsional untuk dev |

## Produk serupa

TimedFlow menawarkan halaman Bahasa Indonesia, kontrol timer dan sinkronisasi layar, dengan paket gratis untuk satu ruangan, tiga timer, dan tiga layar. Penelusuran singkat belum menemukan bukti bahwa paket itu mencakup keempat tampilan kru dengan penyaringan catatan dan laporan aktual untuk LPJ. [TimedFlow Bahasa Indonesia](https://www.timedflow.com/id)

## Risiko teknis

| Risiko | Mitigasi |
| --- | --- |
| Crash antara commit dan siaran menahan tampilan pada revisi lama. | Muat state dari DB saat restart, siarkan revisi hasil pemulihan, gunakan resync, dan suntikkan crash pada batas pascacommit dalam tes. |
| Aksi serentak atau tampilan lama salah memulai maupun mengurutkan item. | Serialkan per acara, cek revisi, tegakkan index running, dan uji dua urutan kedatangan. |
| Data peran bocor lewat assigns, diff, Presence, cetak, atau snapshot. | Bentuk view khusus di server dan gunakan data penanda berbeda per peran saat menguji seluruh jalur. |
| Token tersebar lewat log path, referrer, atau sesi aktif tersisa. | Redaksi seluruh jalur log, simpan hash, periksa akses ulang, tetapkan header respons, dan uji pencabutan pada beberapa perangkat. |
| Koneksi lokasi buruk atau 50 klien mencoba kembali bersamaan. | Tampilkan status koneksi dan salinan offline, subscribe sebelum snapshot, sebar resync, dan ukur konvergensi pada uji restart. |
| Jam klien atau DST membuat jadwal dan durasi berbeda. | Simpan UTC, tolak jam lokal ambigu/hilang, gunakan sampel jam server dan pengukur waktu monoton pada klien. |
| Log, CSV, dan laporan berbeda setelah edit live atau undo. | Bekukan baseline tiap item, kompensasi tanpa menghapus log, uji laporan dengan clock tetap, dan buka hasil CSV di spreadsheet. |
| Toolchain di host berbeda dengan CI, generator berubah, atau dependensi belum bersih pada OTP 29. | Samakan Elixir/OTP dan PostgreSQL di CI serta Docker, kunci dependensi proyek, periksa peringatan transitif `yamerl` pada build bersih, dan verifikasi aset serta migrasi pada Fase 1. |
| Kurva belajar OTP dan LiveView memperlambat diagnosis. | Pisahkan jadwal murni dari transaksi dan proses. Gunakan clock terkontrol, SQL Sandbox, dan tes berurutan mulai domain hingga browser. |
