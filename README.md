# Orchestr

Orchestr adalah alat run-of-show untuk acara kampus dan komunitas. Setelah masuk, pilih **Acara** untuk membuat acara dan menyusun rundown. Buka **Panel kendali** untuk menjalankan acara, melihat proyeksi waktu, dan mengurungkan aksi terakhir dalam 120 detik.

Di **Pengaturan acara**, pemilik dapat mengundang editor atau pemegang kendali, serta menyalin tautan untuk tiap peran kru. Kru membuka tautan dan mengisi nama tampilan tanpa akun. Editor, panel kendali, dan tampilan kru menampilkan pembaruan rundown dan daftar daring.

Buka **Laporan waktu aktual** untuk membandingkan rencana dengan waktu aktual, mencatat evaluasi, mencetak lembar A4, atau mengunduh CSV. Panel kendali dan tampilan kru juga menyediakan tampilan cetak rundown dan unduhan HTML statis yang dapat dibuka tanpa jaringan.

Phoenix LiveView menangani tampilan, PubSub menyiarkan revisi, dan Presence menampilkan daftar daring. Satu EventServer per acara mengurutkan perubahan dan menyimpannya di PostgreSQL. Desain dan aturan data tercatat di [Arsitektur](docs/ARCHITECTURE.md).

Aturan domain dan standar pengembangan tercatat di [Panduan kontribusi](CONTRIBUTING.md).

## Pengembangan lokal

Diperlukan Elixir 1.20.5 dengan Erlang/OTP 29.1.3, Git, compiler C dan Make untuk dependensi native, serta Docker dan Docker Compose. Isi `POSTGRES_PASSWORD` di salinan `.env.example` bernama `.env`. Gunakan nilai acak yang aman dipakai dalam URL, misalnya hasil `openssl rand -hex 24`.

```sh
docker compose up -d --wait db
. ./.env
export DATABASE_URL="ecto://postgres:${POSTGRES_PASSWORD}@127.0.0.1:${POSTGRES_PORT:-5432}/orchestr_dev"
mix local.hex --force
mix local.rebar --force
mix setup
mix phx.server
```

Buka [Orchestr lokal](http://localhost:4000). Setelah mendaftar, buka [kotak masuk pengembangan](http://localhost:4000/dev/mailbox) dan ikuti tautan konfirmasi. Anda dapat membuat kata sandi dari pengaturan setelah akun dikonfirmasi.

Jika sudah punya PostgreSQL lokal, setel `DATABASE_URL` ke server tersebut dan mulai dari `mix local.hex --force`. Untuk mempertahankan sesi pengembangan saat server dimulai ulang, ekspor `SECRET_KEY_BASE` dari konfigurasi lokal dengan nilai tetap dan acak.

Jika Elixir belum terpasang, jalankan alur pengembangan di container resmi. Jalankan dari akar repo setelah mengisi `.env`.

```sh
docker compose -p orchestr up -d --wait db
. ./.env
export DATABASE_URL="ecto://postgres:${POSTGRES_PASSWORD}@db:5432/orchestr_dev"
docker run --rm -it --network orchestr_default -p 127.0.0.1:4000:4000 \
  -e DATABASE_URL -v "$PWD:/workspace" -w /workspace elixir:1.20.5-otp-29 \
  sh -ec 'mix local.hex --force && mix local.rebar --force && mix setup && mix phx.server'
```

## Verifikasi

Pakai database tes terpisah. `mix test` menjalankan pembuatan database dan migrasi sebelum suite. PostgreSQL lokal juga dapat dipakai melalui `DATABASE_URL`. Perintah berikut memakai nilai `POSTGRES_PASSWORD` dari `.env`.

```sh
. ./.env
export MIX_ENV=test
export DATABASE_URL="ecto://postgres:${POSTGRES_PASSWORD}@127.0.0.1:${POSTGRES_PORT:-5432}/orchestr_test"
mix deps.get
mix compile --warnings-as-errors
mix format --check-formatted
mix credo --strict
mix test
mix sobelow --exit medium
mix deps.audit
mix hex.audit
```

## Rilis Docker lokal

Isi `SECRET_KEY_BASE` pada `.env` dengan hasil `openssl rand -hex 64`. Jalankan:

```sh
docker compose up -d --build --wait
curl --fail http://localhost:4000/healthz
```

Rilis menjalankan migrasi sebelum memulai server. `APP_PORT` mengubah port akses di host. Akses HTTP rilis dibatasi pada mode lokal dengan `PHX_HOST=localhost` atau `127.0.0.1`. Kotak masuk pengembangan hanya tersedia saat menjalankan Mix di lingkungan dev.

Untuk penggunaan di belakang proxy TLS, setel `PHX_SCHEME=https`, `PHX_HOST` ke host publik, dan `PHX_PUBLIC_PORT=443` bila memakai port HTTPS standar. Proxy meneruskan `Host`, `X-Forwarded-Proto`, dan WebSocket. Isi `POSTMARK_API_KEY` dan `MAIL_FROM` dengan kredensial dan alamat pengirim terverifikasi agar tautan masuk dikirim. Tanpa konfigurasi itu, mailer menyimpan pesan di memori.

| Variabel | Pengaturan rilis |
| --- | --- |
| `SECRET_KEY_BASE` | Wajib, minimal 64 karakter. Simpan di penyimpanan rahasia. |
| `DATABASE_URL` | URL PostgreSQL. Compose memakai basis data `db` bila nilai ini kosong. |
| `PHX_HOST` | Host publik yang dipakai untuk URL dan pemeriksaan origin WebSocket. |
| `POOL_SIZE` | Jumlah koneksi PostgreSQL per proses rilis, default 10. Sesuaikan dengan batas database. |

Redaksi path tautan kru, undangan, dan autentikasi juga harus dikonfigurasi di proxy. Proxy menerima URL sebelum aplikasi membersihkan path. Hindari menyimpan URL lengkap, query string, atau cookie dari rute tersebut di access log.

## Batasan

Jalankan Orchestr pada satu node Phoenix. Tampilan live memerlukan koneksi ke server. Snapshot merekam jadwal saat diunduh dan tetap dapat dibaca setelah tautan kru dicabut, jadi bagikan berkas sesuai izin perannya.

## Author & License

Vassel Goleyu. Copyright © 2026 Vassel Goleyu. All rights reserved. Lihat [LICENSE](LICENSE).
