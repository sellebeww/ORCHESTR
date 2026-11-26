# FASE 6: Laporan Waktu Aktual

## Tujuan

Setelah (atau selama) acara, owner dan editor membuka laporan waktu aktual versus rencana, menulis catatan evaluasi, mengunduh CSV, dan mencetak laporan A4 yang siap dilampirkan ke LPJ.

## Baca dulu

`CONTRIBUTING.md`, `docs/PROGRESS.md`, `docs/DECISIONS.md`, `docs/ARCHITECTURE.md` bagian 4 dan 10, `docs/TEST_PLAN.md`.

## Pekerjaan

1. **`Orchestr.Reports.Calculator.compute(event, items)`** (murni): per item judul, mulai baseline, durasi baseline, mulai aktual, selesai aktual, durasi aktual, selisih mulai, selisih durasi, status, `run_note`, `added_while_live`. Ringkasan: total rencana, total aktual, selisih, jumlah selesai dan dilewati, persentase mulai tepat waktu dan durasi sesuai (toleransi 60 detik, dapat dikonfigurasi), item dengan kelebihan terbesar, akumulasi keterlambatan per item. Tangani kasus tepi dengan aturan tertulis di `DECISIONS.md`: acara tanpa item yang selesai, semua dilewati, item `running` saat laporan dibuka (ditandai berjalan, hitung sementara), item ditambahkan saat live, durasi diubah setelah baseline, acara `draft`.
2. **Property test** untuk `Calculator` (jumlah selisih konsisten dengan total, persentase di rentang 0..100, urutan keluaran sama dengan urutan item) dan tes contoh bernilai tetap yang dihitung tangan.
3. **`ReportLive`** `/events/:id/report` (owner, editor, controller): kartu ringkasan, tabel per item dengan selisih ditulis "+02:10" atau "lebih cepat 00:40" disertai ikon (bukan hanya warna), grafik batang selisih mulai per item sebagai SVG yang dirender server (tanpa JavaScript dan tanpa pustaka grafik), label "sementara" bila acara belum `finished`, kolom catatan keterlambatan, dan editor catatan evaluasi (owner dan editor, termasuk setelah acara selesai, disimpan lewat perintah `set_evaluation_notes`).
4. **CSS cetak A4** untuk halaman laporan: kop (nama acara, tanggal, lokasi, waktu pembuatan), ringkasan, catatan evaluasi, tabel yang tidak terpotong, grafik terbaca hitam putih, tombol dan navigasi disembunyikan. Tombol "Cetak atau simpan sebagai PDF" memakai `window.print()` lewat JS command bawaan.
5. **Ekspor CSV** `GET /events/:id/report.csv`: UTF-8 dengan BOM, pemisah koma dengan kutip yang benar, header Bahasa Indonesia, tanggal dan jam Asia/Jakarta `YYYY-MM-DD HH:MM:SS`, durasi dalam detik dan `mm:ss`, perlindungan CSV injection (sel yang diawali `=`, `+`, `-`, `@`, tab, atau CR diawali tanda petik), `Content-Disposition` dengan nama `orchestr-laporan-<slug>-<yyyyMMdd>.csv`.
6. **Tes**: kalkulator (semua kasus tepi di langkah 1), CSV (BOM, kutip dan koma dalam sel, baris baru dalam sel, injection, zona waktu, nama berkas), LiveViewTest (tampil benar untuk acara selesai dan live, penyimpanan catatan evaluasi oleh owner dan editor, ditolak untuk controller), otorisasi (non-anggota ditolak, kru tidak bisa membuka), laporan sama persis dengan log di database pada skenario penuh, jumlah query konstan.
7. Verifikasi penuh, perbarui `PROGRESS.md` dan `QA_CHECKLIST.md` (A12, B9, D3), commit penutup.

## Exit criteria

- [x] Kompilasi `--warnings-as-errors`, format, Credo, dan suite penuh lulus dengan PostgreSQL 18.6 terisolasi saat audit Fase 7.
- [x] `ReportLiveTest` membandingkan laporan dengan log efektif PostgreSQL setelah handoff, undo, hapus, skip, edit durasi, penambahan item saat live, dan akhir acara.
- [x] `CSVTest` dan `ReportCSVTest` membuktikan BOM, kutip, koma, baris baru, zona waktu, otorisasi, dan netralisasi formula. LibreOffice Calc headless mengimpor 30 item dari unduhan Chrome. Teks dengan koma dan kutip, sel formula yang dinetralkan, serta angka negatif tetap tepat.
- [x] Chrome mengklik perintah cetak ReportLive dan menghasilkan tiga halaman A4 dari laporan 30 item. Grafik hitam putih dan navigasi serta form tersembunyi dalam mode cetak.
- [x] `CalculatorTest` dan `CalculatorPropertyTest` meliputi draft, kosong, semua dilewati, running, baseline beku, penambahan item saat live, batas toleransi, dan identitas selisih dalam 1.000 kasus. D-135–D-137 mencatat aturannya.
- [x] `PROGRESS.md` memuat hasil verifikasi baru dan D-135–D-137 mencatat keputusan implementasi. Perubahan dicatat pada commit penutup.

## Larangan

Tidak membuat PDF di server atau memasang pustaka PDF. Tidak menambah pustaka grafik. Tidak menambah metrik di luar yang tercantum. Tidak mengubah log aktual.
