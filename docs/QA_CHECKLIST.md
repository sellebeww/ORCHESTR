# QA_CHECKLIST: Orchestr

Skenario penerimaan lintas fase. Setiap baris harus punya bukti (nama tes otomatis atau langkah manual yang dijalankan). Dipakai penuh pada Fase 7 dan 8. Fase lain mencentang baris yang relevan saat selesai.

## A. Alur utama (E2E)

- [x] A1 Chrome 375 px membuktikan pendaftaran, konfirmasi melalui kotak masuk lokal, login, dashboard kosong, pembuatan acara, dan pengisian delapan mata acara. `RegistrationTest` juga menguji tanggapan generik.
- [x] A2 Chrome dan `EventSettingsLiveTest` membuktikan editor bergabung lewat undangan, menambah, mengubah, dan mengurutkan item. Sesi owner menerima pembaruan tanpa muat ulang.
- [x] A3 `EventSettingsLiveTest` membuktikan owner membuat tautan panggung, talent, konsumsi, dokumentasi, dan semua.
- [x] A4 Controller menerima undangan dan memulai acara serta item pertama di Chrome. Dua sesi kru menerima perubahan dalam 83–84 ms. Beban 50 klien LiveViewTest tercatat di C2.
- [x] A5 Chrome memeriksa hitung mundur melewati durasi dan proyeksi berikutnya bergerak saat resync. `RunLiveTest` dan `CrewLiveTest` membandingkan hasil dengan penjadwal. Frame diff satu aksi mulai berukuran 2.435 byte, dengan nol diff selama satu interval detak yang diamati.
- [x] A6 Menekan mulai pada item berikutnya saat item lama masih berjalan menyelesaikan item lama pada timestamp yang sama. Bukti `EventServerTest` dan uji Chrome 375 px.
- [x] A7 Lewati dan urungkan bekerja. `EventServerTest` membuktikan batas 120 detik inklusif, penolakan setelahnya, dan undo grup handoff.
- [x] A8 Chrome memeriksa isolasi catatan di sesi panggung dan konsumsi. `CrewLiveTest` memeriksa HTML awal, pembaruan LiveView, assigns, dan akses tautan semua.
- [x] A9 `CrewLiveTest` membuktikan Presence masuk/keluar di kru, editor, dan panel kendali, serta dedup banyak tab.
- [x] A10 Chrome memutus WebSocket panel dan kru, lalu menerima revisi terbaru secara otomatis. Fase 8 juga memulai ulang seluruh proses Phoenix saat item berjalan dan membuktikan sesi kru memulihkan item yang sama.
- [x] A11 Owner menutup acara di Chrome dan laporan akhir berisi sembilan baris. `EventServerTest` dan `ReportLiveTest` menguji penutupan item berjalan, pelewatan item menunggu, dan penolakan mutasi waktu/rundown setelah selesai.
- [x] A12 `ReportLiveTest` mencocokkan laporan dengan log efektif. Pada data baru Fase 8, Chrome mencetak tiga halaman A4 dan Calc mengimpor 30 item. Snapshot kru dibuka dengan jaringan mati setelah tautannya dicabut dan tidak memicu permintaan HTTP.

## B. Aturan domain dan keamanan

- [x] B1 `SchemaTest` memeriksa partial unique index `running`. Tes berulang `EventServerTest` membuktikan hanya satu controller dapat memulai dari revisi yang sama.
- [x] B2 Item `done` terkunci untuk edit rencana, pindah, dan hapus. `CommandsTest` dan `EventServerTest` membuktikan hanya catatan aktual yang dapat diubah sebelum acara berakhir.
- [x] B3 Item hanya bisa dimulai bila semua item sebelumnya `done` atau `skipped` setelah handoff atomik. `EventServerTest` menolak bila masih ada pendahulu pending.
- [x] B4 `PolicyTest`, `AccessMatrixTest`, `EventAccessTest`, dan `CrewLiveTest` memeriksa matriks akses serta perintah yang dipalsukan oleh editor dan kru.
- [x] B5 `EventAccessTest`, `RundownDocumentControllerTest`, `ReportLiveTest`, dan `ReportCSVTest` memeriksa pembatasan akses editor, panel, pengaturan, cetak, snapshot, laporan, dan CSV untuk non-anggota.
- [x] B6 `LinksTest`, `CrewLiveTest`, dan `AccessLinkControllerTest` membuktikan hash saja tersimpan, masa berlaku, pencabutan aktif, halaman netral, dan redaksi token di log aplikasi serta telemetri HTTP.
- [x] B7 `InvitesTest` dan `InviteRaceTest` membuktikan masa berlaku, peran, serta hanya satu klaim untuk satu penggunaan tersisa.
- [x] B8 `AccessLinkControllerTest` dan `LoginRateLimitTest` membuktikan status 429 pada rute kru, termasuk cetak dan snapshot, serta undangan dan login.
- [x] B9 `CSVTest` dan `ReportCSVTest` membuktikan netralisasi awalan `=`, `+`, `-`, `@`, tab, dan CR pada teks. Angka hasil kalkulator tetap numerik.
- [x] B10 `CrewLiveTest`, `RundownDocumentControllerTest`, dan `ReportLiveTest` menguji escaping nama kru, judul, catatan, dan evaluasi. Tinjauan source menemukan `raw/1` hanya untuk CSS statis.
- [x] B11 `SecurityHeadersTest` memeriksa CSP, header, origin serta batas unggahan formulir. Rilis native menerima origin publik dengan 101 dan memberi 403 untuk origin lain.
- [x] B12 `mix sobelow --exit medium`, `mix deps.audit`, dan `mix hex.audit` lulus. Dua hasil Low Confidence dijelaskan di `SECURITY_REVIEW.md`.
- [x] B13 `EventServerTest` membuktikan append-only setelah undo dan setelah penghapusan item pending yang memiliki catatan historis.

## C. Realtime dan konkurensi

- [x] C1 `EventServerTest` membuktikan restart setelah `Process.exit(pid, :kill)`, termasuk tepat setelah commit dan sebelum siaran.
- [x] C2 `LiveLoadTest` (`@tag :slow`) memeriksa 50 proses LiveViewTest, enam revisi, 50 pembacaan serentak setelah restart, dan satu pid pengganti. Latensi lokal tercatat di `PROGRESS.md`. Pengukuran lima sesi Chrome dicatat terpisah pada A4.
- [x] C3 `SchedulePropertyTest` lulus untuk semua properti di `ARCHITECTURE.md` bagian 3 dengan 1.000 kasus per property test. `ScheduleTest` memeriksa tabel hasil hitung tangan.
- [x] C4 `EventServerTest` memantau idle shutdown, Registry yang dilepas, dan snapshot yang sama sesudah start lazy.
- [x] C5 `RunLiveTest` dan `CrewLiveTest` menahan siaran dari satu klien, membuktikan mount ulang membaca revisi terbaru, lalu memulihkan klien yang tertinggal lewat tick `resync`.

## D. Kualitas

- [x] D1 Kompilasi proyek tanpa warning, format, Credo strict dan suite penuh lulus pada Elixir 1.20.5, OTP 29.1.3 dan PostgreSQL 18.6 native.
- [x] D2 Suite dijalankan kembali pada clone audit Fase 8 dengan seed 8641, 8642, dan 8643. Masing-masing lulus 215 pemeriksaan.
- [x] D3 `DashboardQueryTest` mencatat satu query untuk daftar dan editor. `QueryTest` membuktikan pembacaan laporan konstan pada 1 dan 25 item serta nol setelah EventServer aktif, termasuk view kru.
- [ ] D4 Chrome memeriksa 11 halaman di 375 dan 1.280 px. Formulir berlabel, tidak ada gulir horizontal, dan rasio terendah tombol/status yang terukur 6,68:1. Panel dan kru memiliki bukti fokus keyboard dari Fase 5. Audit keyboard lengkap dan perangkat fisik masih terbatas.
- [ ] D5 Alur utama Chrome dan pengujian validasi memeriksa teks Indonesia. Audit bahasa setiap keadaan error, kosong dan memuat belum menyeluruh.
- [x] D6 `LICENSE`, `mix.exs`, README, meta author dan footer diperiksa. Pemindaian semua berkas Elixir menemukan header kepemilikan yang diminta.
- [x] D7 Pesan commit mengikuti standar proyek. Identitas pemilik dan pemegang hak cipta konsisten.
- [ ] D8 Clone baru lulus `mix setup`, `mix phx.server`, build rilis native, empat migrasi otomatis dan `/healthz`. Dua perintah startup Compose pada clone audit tetap timeout, sehingga image dan Compose produksi belum terverifikasi.
