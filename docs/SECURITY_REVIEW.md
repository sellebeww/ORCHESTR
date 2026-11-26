# Tinjauan keamanan Fase 7

Tanggal audit 26 November 2026. Pemeriksaan memakai repo lokal dan data sintetis. Temuan scanner dibedakan dari pengujian perilaku aplikasi.

| Area | Hasil dan bukti |
| --- | --- |
| Otorisasi | `EventAccessTest`, `AccessMatrixTest`, `ReportLiveTest`, `ReportCSVTest`, dan `RundownDocumentControllerTest` memeriksa akses lintas acara, perintah tidak sah, dan dokumen. Mutasi membaca keanggotaan aktual di transaksi EventServer. Penghapusan draf mendapat regresi tambahan di `EventDeletionTest`. |
| Akses kru | `LinksTest`, `CrewLiveTest`, dan `AccessLinkControllerTest` menguji token acak 32 byte, hash SHA-256, pencabutan, kedaluwarsa, serta penyaringan item dan catatan. Siaran PubSub hanya mengandung ID acara, revisi dan jenis perubahan. Presence menyimpan nama, peran dan waktu bergabung. |
| Redaksi | Path kru dan undangan dibersihkan sebelum telemetri Phoenix, termasuk path tambahan dan metode salah. Putaran autentikasi tetap memakai path bertoken dari generator. Log request aplikasi untuk rute autentikasi bertoken dimatikan dan filter parameter berlaku. Kolektor telemetri eksternal serta reverse proxy harus meredaksi URL sebelum menyimpan. Konfigurasi penerapan belum diperiksa. |
| Cookie dan origin | Produksi memakai cookie `Secure`, `HttpOnly` dan `SameSite=Lax`. `SecurityHeadersTest` memeriksa konfigurasi origin. Rilis native menerima origin publik dengan 101 dan menolak origin lain dengan 403. Pengalihan setelah login membatasi tujuan ke path lokal. |
| Injeksi | HEEx meng-escape data pengguna. Satu pemakaian `raw/1` memuat stylesheet statis dari repo dengan hash CSP. `CSVTest` menguji apostrof untuk teks berisiko formula dengan nilai numerik tetap utuh. |
| Enumerasi dan volume | Login menampilkan pesan umum. Pendaftaran memakai tanggapan yang sama untuk email baru atau email yang sudah terdaftar serta berbagi batas permintaan autentikasi. Respons generik mengurangi enumerasi berbasis isi. Waktu tanggapan dan pengiriman email belum diaudit sebagai kanal tersendiri. Parser HTTP menolak formulir yang melampaui 256 KiB. |
| Rahasia dan rilis | Pencarian tanda tangan kunci privat, token GitHub/Slack dan kredensial AWS di riwayat Git tidak menemukan kecocokan. `runtime.exs` mengambil konfigurasi rahasia dari lingkungan. README mencatat kewajiban redaksi proxy dan konfigurasi rilis. |

## Scanner

- `mix sobelow --exit medium` lulus. Temuan High Confidence pada dua pipeline negosiasi format diselesaikan dengan menerapkan header keamanan sebelum negosiasi di kedua pipeline. Dua hasil `Config.CSWH` berkategori Low Confidence masih muncul karena scanner tidak dapat mengevaluasi konfigurasi origin produksi yang dihitung saat runtime dan socket live reload khusus dev. Uji transport memeriksa kebijakan produksi. Aturan scanner tetap aktif.
- `mix deps.audit` lulus. Tidak ada advisori untuk dependensi yang terkunci saat audit.
- `mix hex.audit` lulus. Tidak ada paket terkunci berstatus retired atau security advisory.
