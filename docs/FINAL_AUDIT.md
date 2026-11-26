# Audit final Orchestr

Audit 26 November 2026. Titik awal adalah clone lokal baru dari `b6a3916`. Audit menggunakan akun, acara, database, dan profil Chrome sintetis.

## Keputusan rilis

**Rilis Docker belum terverifikasi.** Aplikasi berjalan di clone bersih dengan PostgreSQL native, dan alur utama lulus pada data baru. Rilis native memulai server, menerapkan empat migrasi pada database kosong, dan mengembalikan 200 dari `/healthz`. Kedua alur Docker Compose timeout karena daemon Docker Desktop tidak merespons. Status Fase 7 dan 8 tetap terblokir. Tag `v1.0.0` ditahan sampai build dan startup image produksi terbukti.

## Lima fitur inti

| Fitur | Implementasi dan tes | Bukti baru |
| --- | --- | --- |
| Editor kolaboratif | [RundownLive](../lib/orchestr_web/live/rundown_live.ex), [RundownLiveTest](../test/orchestr_web/live/rundown_live_test.exs), [EventSettingsLiveTest](../test/orchestr_web/live/event_settings_live_test.exs) | Chrome 375 px membuat acara dengan delapan item. Editor menerima undangan, menambah, mengubah, dan mengurutkan item. Sesi owner menerima perubahan tanpa reload manual. |
| Mulai, selesai, dan pergeseran waktu | [RunLive](../lib/orchestr_web/live/run_live.ex), [Schedule](../lib/orchestr/events/schedule.ex), [EventServerTest](../test/orchestr/events/event_server_test.exs), [SchedulePropertyTest](../test/orchestr/events/schedule_property_test.exs) | Dua controller di Chrome memulai dari revisi sama dan hanya satu revisi tercatat. Handoff, overrun, pergeseran proyeksi, skip, undo, dan penutupan acara dijalankan kembali. Tes memeriksa timestamp dan hasil proyeksi. |
| Tampilan khusus peran | [Crew.View](../lib/orchestr/crew/view.ex), [CrewLiveTest](../test/orchestr_web/live/crew_live_test.exs), [AccessLinkControllerTest](../test/orchestr_web/controllers/access_link_controller_test.exs) | Owner menerbitkan lima jenis tautan. Sesi panggung dan konsumsi hanya menerima catatan masing-masing. Tautan salah dan tautan yang dicabut menuju halaman netral. Kru ditolak dari laporan anggota, dan controller acara A ditolak dari acara B. |
| Daftar daring | [Presence](../lib/orchestr_web/presence.ex), [CrewLiveTest](../test/orchestr_web/live/crew_live_test.exs) | Kedua kru tampil pada daftar daring owner. Suite menguji masuk, keluar, serta dedup beberapa tab satu browser. |
| Laporan waktu aktual untuk LPJ | [Reports](../lib/orchestr/reports.ex), [ReportLiveTest](../test/orchestr_web/live/report_live_test.exs), [ReportCSVTest](../test/orchestr_web/controllers/report_csv_test.exs) | Laporan akhir tampil setelah penutupan acara. Suite mencocokkan perhitungan dengan log efektif. Chrome menghasilkan tiga halaman A4 dari 30 item sintetis dan hasil unduhan diimpor ulang pada LibreOffice Calc 26.8.2.2. |

Tinjauan rute, dependency, dan aset yang dilacak mencakup tambahan yang diizinkan, yaitu skip, undo, catatan, CSV, cetak, dan snapshot. Pemindaian tidak menemukan templat, chat, integrasi kalender, notifikasi kru, aplikasi ponsel, service worker, atau pembuatan PDF di server.

## Kriteria keberhasilan brief

| Kriteria | Hasil |
| --- | --- |
| Alur 1–6 di browser, termasuk tampilan ponsel | Pendaftaran, konfirmasi email lokal, login, editor, undangan, dua peran kru, kendali, laporan, dan cadangan diuji dengan Chrome serta viewport 375 px. |
| Satu controller dan minimal 20 klien di bawah 1 detik | `LiveLoadTest` memakai 50 proses LiveViewTest. Enam pembaruan per putaran dan tiga putaran menghasilkan 6–10 ms sampai klien terakhir. Lima puluh pembacaan konvergen setelah restart EventServer. Pada Chrome, dua klien kru menerima aksi dalam 84 ms. |
| Keterlambatan menggeser item berikut dengan tepat | Chrome mengamati countdown melewati durasi dan proyeksi item berikut berubah saat resync. `SchedulePropertyTest`, `RunLiveTest`, dan `CrewLiveTest` memeriksa besar serta arah pergeseran. Frame aksi mulai yang diamati berukuran 2.435 byte. |
| Kru hanya menerima data perannya | Catatan peran diuji di Chrome, HTML, assigns, dan snapshot. Token salah, revokasi aktif, dan akses lintas acara ditolak. |
| Sinkron kembali tanpa muat ulang manual | Chrome memutus WebSocket salah satu kru, controller melanjutkan rundown, dan kru kembali ke revisi terbaru. Seluruh proses Phoenix lalu dimulai ulang saat item berjalan. Sesi kru tersambung lagi dan menampilkan item berjalan yang sama. |
| Laporan, CSV dan A4 sesuai data | `ReportLiveTest` mencocokkan laporan dengan log efektif. CSV aktual memiliki BOM, kutip, koma, dan baris baru yang valid. Calc mengimpor 30 item dengan sel berisiko formula tetap sebagai teks dan angka negatif tetap numerik. Cetak Chrome menghasilkan tiga halaman A4. |

Chrome mengunduh snapshot panggung saat tautan aktif. Berkas tetap terbuka setelah tautan dicabut dan jaringan dimatikan, dengan tabel tampil dan nol permintaan HTTP.

Audit tampilan mencakup 11 halaman pada lebar 375 dan 1.280 px. Semua kolom formulir yang terlihat punya label dan halaman tidak bergulir secara horizontal. Rasio kontras terendah yang terukur untuk tombol aktif dan status pada sampel ini adalah 6,68:1.

## Verifikasi

| Pemeriksaan | Hasil pada clone baru |
| --- | --- |
| `mix setup`, `mix phx.server` | Lulus dengan PostgreSQL 18.6, Elixir 1.20.5 dan OTP 29.1.3 di macOS. Hex dan Rebar tersedia pada toolchain audit. Biner esbuild 0.25.4 dan Tailwind 4.3.3 yang terkunci dipakai dari cache audit. |
| `docker compose config --quiet` | Lulus dengan environment Compose sintetis. |
| `docker compose up -d --wait db`, `docker compose up -d --build --wait` | Kedua percobaan mencapai batas waktu 12 detik. Ping socket Docker mencapai batas lima detik tanpa respons. |
| `mix deps.get`, `mix compile --warnings-as-errors`, `mix format --check-formatted`, `mix credo --strict` | Lulus. Peringatan kompilasi dingin berasal dari dependensi. |
| `mix test` dengan seed 8641, 8642, 8643 | Masing-masing lulus 210 tes dan 5 property test, termasuk uji `:slow`. |
| `mix sobelow --exit medium` | Lulus. Dua hasil Low Confidence `Config.CSWH` tetap terlihat. Uji konfigurasi dan rilis native memverifikasi origin. |
| `mix deps.audit`, `mix hex.audit` | Lulus. Keluaran melaporkan nol advisori dan nol paket terkunci retired. |
| `mix hex.outdated` | Selesai dengan exit 1. `bcrypt_elixir` 3.3.2 berada di mayor yang dikunci, sementara 4.0.0 tersedia. Dependensi langsung Hex lainnya dilaporkan mutakhir. |
| `mix assets.deploy`, `mix release`, `bin/server` native | Lulus. Empat migrasi otomatis, aset berdigest, CSP dan cookie `Secure`, `HttpOnly`, `SameSite=Lax` diperiksa. Origin publik mendapat 101 dan origin lain mendapat 403. |

## Temuan dan perbaikan

- README kini menyebutkan bootstrap Hex/Rebar, alur laporan dan snapshot, arsitektur singkat, verifikasi keamanan, serta batasan satu node.
- Dokumen arsitektur kini menggambarkan snapshot EventServer aktual dan membedakan redaksi aplikasi dari tugas proxy dan kolektor.
- Pemindaian 136 berkas Elixir menemukan seluruh header. `LICENSE`, maintainer Mix, bagian Author & License, meta author, dan footer sesuai dengan Vassel Goleyu. Format pesan commit yang terjangkau telah diperiksa. Pemindaian tanda tangan kredensial tidak menemukan kecocokan.
- Pembaruan mayor bcrypt disisihkan dari rilis ini karena melampaui batas dependensi dan audit keamanan bersih. Peringatan kompilasi dingin mencakup yamerl, gettext, konfigurasi xref phoenix_ecto, serta opsi Clang saat membangun bcrypt pada macOS.

## Batasan yang masih berlaku

- Linux image dan Compose produksi belum diuji ulang. Audit native memakai PostgreSQL 18.6, sedangkan Compose menetapkan 18.7.
- Uji 50 klien memakai LiveViewTest. Pengukuran Chrome melibatkan dua sesi kru dan beberapa sesi anggota pada loopback.
- Audit keyboard lengkap, bahasa pada seluruh keadaan error dan perangkat ponsel fisik masih terbatas. SMTP produksi dan redaksi reverse proxy penerapan belum diuji. Hasil Dialyzer Fase 7 pada kode plural Gettext masih tercatat di [Progress](PROGRESS.md).

## Setelah verifikasi rilis

Di luar scope implementasi ini, lakukan gladi bersih pada jaringan lokasi acara dan uji pemulihan cadangan PostgreSQL sebelum penerapan.
