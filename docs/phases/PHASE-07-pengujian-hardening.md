# FASE 7: Pengujian Menyeluruh, Perbaikan, dan Hardening

## Tujuan

Membuktikan seluruh `QA_CHECKLIST.md` dengan bukti nyata, menemukan dan memperbaiki semua masalah, dan merapikan kualitas keamanan, ketahanan, dan UX.

## Baca dulu

`CONTRIBUTING.md`, `docs/PROGRESS.md`, `docs/DECISIONS.md`, `docs/QA_CHECKLIST.md`, `docs/TEST_PLAN.md`, `docs/ARCHITECTURE.md`.

## Pekerjaan

1. **Audit celah tes.** Bandingkan `TEST_PLAN.md` dengan tes yang benar-benar ada. Tulis tes yang hilang untuk setiap invarian dan baris QA. Tes tidak boleh hanya mengejar cakupan: tiap tes harus bisa gagal bila aturannya dilanggar. Lakukan uji mutasi manual pada aturan paling kritis: (a) hapus pemeriksaan `Policy` di `EventServer`, (b) hapus penyaringan audiens di `view/2`, (c) hapus partial unique index `running` dan serialisasi, (d) hapus pengecekan kedaluwarsa atau pencabutan token, (e) hapus netralisasi CSV injection, (f) kirim siaran sebelum commit. Pastikan tes gagal pada setiap mutasi, lalu pulihkan.
2. **Uji beban dan konkurensi** (C2): simulasikan minimal 50 klien LiveView terhubung ke satu acara dengan satu controller yang menekan mulai dan selesai berulang. Ukur waktu sampai semua klien menerima pembaruan (di bawah 1 detik di mesin pengembangan) dan laporkan angkanya. Tandai tes ini `@tag :slow` dan pastikan dijalankan di Fase 7 dan 8. Uji juga gelombang reconnect (semua klien memanggil `view` serentak setelah proses dimulai ulang).
3. **E2E nyata.** Jalankan skenario A1 sampai A12 pada aplikasi yang benar-benar berjalan dengan PostgreSQL sungguhan, dengan beberapa sesi browser (owner, editor, controller, dua kru berbeda peran) bila browser dapat dipasang (misalnya Playwright lewat Node atau Wallaby), termasuk viewport 375 px dan simulasi putus koneksi. Bila browser tidak bisa dipasang, gunakan `Phoenix.LiveViewTest` dengan banyak klien dan katakan terus terang di `PROGRESS.md` bagian mana yang tidak teruji di browser.
4. **Tinjauan keamanan** (tulis temuan dan perbaikan di `docs/SECURITY_REVIEW.md`): jalankan `mix sobelow --exit medium`, `mix deps.audit`, `mix hex.audit`, tinjau manual IDOR pada semua rute dan `handle_event`, token (entropi, penyimpanan, log), kebocoran antar peran (HTML, assigns, pesan PubSub, Presence meta), XSS (tidak ada `raw/1` atau `Phoenix.HTML.raw` dari input), CSV injection, rate limiting, `check_origin`, CSP, cookie sesi (`secure`, `http_only`, `same_site`), kebijakan sesi kru, enumerasi akun saat login dan registrasi, open redirect pada `return_to`, rahasia di repo dan di `git log -p`, serta konfigurasi produksi (`runtime.exs`).
5. **Integritas dan ketahanan**: uji migrasi dari database kosong, `mix ecto.rollback` bila relevan, constraint unik, penghapusan acara (putuskan, catat, dan implementasikan perilaku untuk item, log, anggota, undangan, dan tautan kru; tidak boleh ada yatim), perilaku saat database tidak tersedia sesaat (proses tidak merusak state memori), dan pembatasan ukuran input.
6. **Performa**: periksa N+1 di dashboard, editor, laporan, dan tampilan (log Ecto). Tambahkan indeks yang kurang. Pastikan `view/2` tidak menyentuh database. Ukur ukuran dan frekuensi diff LiveView pada tampilan kru saat hitung mundur berjalan (tidak boleh ada kiriman per detik dari server).
7. **UX dan aksesibilitas**: telusuri setiap halaman di 375 px dan desktop. Periksa teks Indonesia yang natural, pesan error yang membantu, keadaan kosong, keadaan memuat, konfirmasi sebelum aksi destruktif atau final, fokus keyboard, label form, kontras, status yang tidak hanya warna, `aria` pada status dinamis, dan `prefers-reduced-motion`. Pastikan tombol mulai dan selesai tidak mudah tertekan tanpa sengaja.
8. **Docker dan rilis**: bangun image produksi, jalankan `docker compose up`, pastikan migrasi otomatis, `/healthz` sehat, dan aplikasi dapat dipakai penuh. Dokumentasikan variabel produksi (`SECRET_KEY_BASE`, `DATABASE_URL`, `PHX_HOST`, `POOL_SIZE`) di README. Jalankan `mix dialyzer` bila layak dan perbaiki temuan nyata (catat bila ditunda beserta alasannya).
9. **Kualitas kode**: hapus kode mati, TODO, dan duplikasi, pastikan header kepemilikan di semua `.ex` dan `.exs` buatan sendiri, tanpa warning.
10. **Perbaiki semuanya.** Setiap temuan: perbaiki, tulis tes regresi, jalankan ulang. Ulangi sampai tidak ada temuan terbuka. Temuan yang sengaja tidak diperbaiki harus punya alasan dan dicatat di `PROGRESS.md` bagian Masalah terbuka.
11. Isi bukti pada setiap baris `QA_CHECKLIST.md` (centang dengan nama tes atau langkah). Verifikasi penuh. Commit penutup.

## Exit criteria

- [x] Baris `QA_CHECKLIST.md` mencatat bukti atau bagian yang belum diuji dan alasannya.
- [x] Keenam aturan tertangkap regresi pada tujuh variasi. Indeks dan serialisasi diuji terpisah.
- [x] `LiveLoadTest` mengukur 50 klien LiveViewTest. Enam revisi per putaran diterima dalam 7–13 ms, termasuk verifikasi konvergensi setelah restart.
- [x] `SECURITY_REVIEW.md` mencatat perbaikan, konfigurasi penerapan, dan batas audit. Sobelow lulus pada ambang medium, dua hasil Low Confidence ditinjau, dan kedua audit dependensi lulus.
- [x] Alur A1–A12 memiliki bukti gabungan Chrome, ExUnit, LibreOffice Calc dan verifikasi offline Fase 5. Tidak ditemukan masalah terbuka yang memblokir alur pada lingkungan audit native.
- [x] Kode proyek lulus kompilasi, format, Credo, dan tiga putaran suite. Masing-masing 215 pemeriksaan, seed 7817, 7818, 7819. Peringatan kompilasi dingin dependensi tercatat di `PROGRESS.md`.
- [ ] README memuat konfigurasi produksi dan rilis native sehat dengan empat migrasi otomatis. Image dan Compose produksi belum teruji karena soket Docker Desktop timeout.
- [ ] `PROGRESS.md` dan `DECISIONS.md` diperbarui. Commit penutup menunggu verifikasi Docker.

## Bukti uji mutasi

Setiap variasi dijalankan pada salinan audit dengan data sintetis. Semua variasi memicu kegagalan asersi. Setelah itu sumber dipulihkan dan suite normal dijalankan kembali.

| Aturan yang diuji | Regresi yang mendeteksi |
| --- | --- |
| Policy untuk tampilan anggota | `EventAccessTest` |
| Penyaringan audiens | `CrewLiveTest` |
| Partial unique index satu item running | `SchemaTest` |
| Serialisasi perintah melalui EventServer | `EventCommitTest` |
| Pencabutan tautan | `CrewLiveTest` |
| Perlindungan formula pada CSV | `CSVTest` |
| Siaran hanya setelah commit | `EventCommitTest` |

## Larangan

Tidak menambah fitur baru untuk "memperbaiki UX". Hanya perbaiki yang sudah ada dalam scope. Tidak melonggarkan tes agar lulus. Tidak mematikan aturan Sobelow atau Credo tanpa alasan tertulis.
