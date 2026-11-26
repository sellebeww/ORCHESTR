# FASE 5: Ketahanan Koneksi, Cetak, dan Snapshot Offline

## Tujuan

Ketika koneksi buruk di lokasi acara, kru tetap punya cadangan: banner yang jujur tentang keadaan koneksi, pemulihan otomatis, tampilan cetak, dan berkas snapshot HTML hanya-baca yang bisa dibuka tanpa jaringan.

## Baca dulu

`CONTRIBUTING.md`, `docs/PROGRESS.md`, `docs/DECISIONS.md`, `docs/ARCHITECTURE.md` bagian 5 dan 9, `docs/TEST_PLAN.md`.

## Pekerjaan

1. **Banner koneksi** di panel kendali dan tampilan kru, memakai `phx-disconnected` dan `phx-connected` (JS commands bawaan LiveView) dan hook kecil `LastSync` yang menyimpan waktu pembaruan terakhir. Teks: "Terputus. Menampilkan data terakhir pukul HH:MM:SS. Mencoba menyambung kembali." Hitung mundur saat terputus diberi label "mungkin tidak terbaru". Banner memakai `role="status"` dan tidak hanya mengandalkan warna.
2. **Pemulihan**: pastikan saat tersambung kembali LiveView mengambil `view` terbaru (mount ulang) dan `resync` 30 detik dari Fase 3 berfungsi. Tambahkan tes untuk klien yang melewatkan siaran.
3. **Tampilan cetak** `GET /events/:id/print` (anggota) dan `GET /c/:token/print` (kru, hanya data perannya): halaman HTML dengan CSS `@media print` untuk A4, `break-inside: avoid` pada baris, ramah hitam putih (status ditulis dengan kata, tidak hanya warna), kop berisi nama acara, tanggal, lokasi, dan waktu cetak. Tombol Cetak di panel kendali dan tampilan kru.
4. **Snapshot offline** `GET /events/:id/snapshot.html` dan `GET /c/:token/snapshot.html`: satu berkas HTML mandiri (CSS inline, tanpa skrip, tanpa gambar atau font eksternal, tanpa permintaan jaringan apa pun) berisi tabel rundown menurut audiens (jam rencana, jam proyeksi saat snapshot, durasi, penanggung jawab, catatan sesuai peran, status saat snapshot), judul besar "SNAPSHOT: data statis, dibuat pukul HH:MM:SS, bukan waktu nyata", dan nomor `rev`. Respons `Content-Disposition: attachment; filename="orchestr-<slug>-<yyyyMMdd-HHmm>.html"`, `Cache-Control: no-store`. Tombol Unduh snapshot di panel kendali dan tampilan kru.
5. **Penyaringan dan otorisasi** memakai fungsi `view` dan `Policy` yang sama dengan LiveView (jangan menggandakan logika). Token kru tidak valid, tercabut, atau kedaluwarsa menampilkan respons netral yang sama. Rate limit berlaku.
6. **Poles ponsel**: periksa panel kendali dan tampilan kru pada 375 px (tombol minimal 44 px, teks besar, tanpa gulir horizontal), kontras, fokus keyboard.
7. **Tes**: snapshot mandiri (tidak mengandung `http://` atau `https://` kecuali teks isi, tidak ada `<script>`, `<link>`, `<img>`, atau `@import`), disaring per peran (konsumsi tidak memuat catatan panggung), XSS pada judul dan catatan ter-escape, nama berkas benar, header `Content-Disposition` dan `Cache-Control` benar, cetak memuat semua item yang berhak dan kop benar, otorisasi (non-anggota ditolak, token tidak valid netral), banner ada di markup dan hook terpasang, klien yang melewatkan siaran pulih lewat `resync`, mount ulang menampilkan `rev` terbaru.
8. Verifikasi penuh, perbarui `PROGRESS.md` dan `QA_CHECKLIST.md` (A10, A12 sebagian, B10 sebagian, C5, D4 sebagian), commit penutup.

## Exit criteria

- [x] `mix deps.get`, kompilasi dengan `--warnings-as-errors`, format, Credo strict, dan build aset lulus. PostgreSQL 18.7 menjalankan 188 tes dan 4 property test dengan nol gagal.
- [x] `RundownDocumentControllerTest` memeriksa XSS, nama berkas, header, CSP, dan penyaringan. Chrome membuka hasil unduhan lokal dengan jaringan mati, CSS aktif, dan nol permintaan HTTP.
- [x] `RundownDocumentControllerTest` memeriksa hak tiap peran anggota, akses silang, token kru, grant sesi, dan halaman netral. `AccessLinkControllerTest` memeriksa redaksi token serta 429. Chrome memeriksa cetak 27 baris kru dalam tujuh halaman A4.
- [x] `RunLiveTest` dan `CrewLiveTest` memeriksa markup, mount ulang, dan pemulihan setelah siaran terlewat. Chrome memutus WebSocket, mengubah revisi dari sesi lain, lalu memeriksa banner dan sinkronisasi otomatis di kedua halaman.
- [x] Emulasi Chrome 375 px memeriksa panel dan tampilan kru tanpa gulir horizontal, tombol konten minimal 44 px, hitung mundur minimal 40 px, fokus Tab, serta kontras banner minimal 4,5:1.
- [x] `PROGRESS.md`, `QA_CHECKLIST.md`, dan D-133–D-134 mutakhir. Implementasi ada di `791a4ce` dan status akhir dicatat pada commit penutup.

## Larangan

Tidak membuat service worker, PWA, atau penyimpanan lokal data rundown. Tidak membuat PDF di server. Tidak menambah JavaScript selain hook `LastSync`.
