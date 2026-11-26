# Orchestr: Project Brief

Sumber kebenaran kebutuhan produk. Perubahan kebutuhan produk memerlukan persetujuan Vassel Goleyu.

**Nama:** Orchestr
**Tagline:** Satu rundown, semua panitia bergerak serentak.
**Deskripsi:** Alat run-of-show waktu nyata untuk acara kampus dan komunitas: jadwal, penanggung jawab, dan perubahan tersinkron langsung ke seluruh kru, lalu dihasilkan laporan waktu aktual untuk evaluasi dan LPJ.

## Masalah

Rundown acara umumnya dibuat di spreadsheet, dicetak dan dibagikan ke kru, lalu perubahan dikabarkan lewat grup chat sehingga kru memegang versi yang berbeda. Alat profesional sudah ada, tetapi berbahasa Inggris dan berbayar atau terbatas di versi gratisnya.

## Pengguna

| Peran | Akses | Catatan |
| --- | --- | --- |
| Owner | Akun | Membuat acara, mengelola anggota dan tautan kru, mengakhiri acara, menulis catatan evaluasi |
| Controller (pemegang kendali) | Akun, diundang lewat tautan | Menekan mulai, selesai, lewati, urungkan |
| Editor | Akun, diundang lewat tautan | Menyusun dan mengubah rundown |
| Kru (panggung, kedatangan talent, konsumsi, dokumentasi) | Tanpa akun, tautan khusus peran | Melihat tampilan sesuai perannya, baca saja |

Target: panitia acara kampus dan organisasi, kru produksi (stage manager, LO, MC), penyelenggara acara kecil.

## Solusi (alur utama)

1. Owner membuat acara (nama, tanggal, jam mulai, zona waktu) dan menyusun rundown bersama editor: mata acara, durasi, penanggung jawab, catatan, dan peran kru yang relevan.
2. Owner membagikan tautan kru per peran dan mengundang controller dan editor.
3. Saat acara berjalan, controller menekan "Mulai" untuk tiap mata acara. Waktu mata acara berikutnya bergeser otomatis sesuai keterlambatan atau kelebihan waktu.
4. Tiap kru melihat tampilan sesuai perannya dan setiap perubahan muncul seketika. Semua orang melihat siapa yang sedang daring.
5. Log waktu aktual tersimpan. Setelah acara, owner membuka laporan waktu aktual versus rencana untuk evaluasi dan lampiran LPJ.
6. Jika koneksi buruk di lokasi, tersedia tampilan cetak dan snapshot offline hanya-baca sebagai cadangan.

## Mekanisme pembeda

Tampilan per peran, propagasi keterlambatan otomatis ke seluruh jadwal, dan log waktu aktual yang langsung menjadi bahan evaluasi dan laporan pertanggungjawaban. Karena LiveView butuh koneksi, tersedia tampilan cetak dan snapshot offline hanya-baca sebagai cadangan.

## Fitur inti (satu-satunya scope)

1. Editor rundown kolaboratif dengan penanggung jawab dan durasi per mata acara.
2. Tombol mulai dan selesai untuk pemegang kendali, dengan pergeseran waktu otomatis.
3. Tampilan per peran (panggung, kedatangan talent, konsumsi, dokumentasi).
4. Indikator siapa yang sedang daring.
5. Laporan waktu aktual versus rencana, siap dilampirkan ke LPJ.

Tambahan kecil yang termasuk scope karena menopang fitur di atas: urungkan aksi terakhir, lewati mata acara, catatan keterlambatan, catatan evaluasi, ekspor CSV, tampilan cetak, snapshot offline.

## Alasan stack

LiveView menyinkronkan state ke banyak klien lewat WebSocket tanpa kerangka JavaScript klien. PubSub dan Presence bawaan menangani siaran perubahan dan status daring. Mesin BEAM kuat menangani banyak koneksi serentak. PostgreSQL menyimpan riwayat acara. Catatan jujur: Elixir punya kurva belajar dan pasar kerjanya lebih kecil, jadi stack ini lebih untuk menunjukkan kedalaman daripada kelebaran. Menurut [Stack Overflow Developer Survey 2025](https://survey.stackoverflow.co/2025/technology/), Phoenix adalah framework web yang paling dikagumi (79%) sejak 2023, meski penggunaannya masih kecil.

## Dampak

Kru tidak lagi memegang jadwal yang berbeda, dan panitia punya data waktu nyata untuk belajar dari acara ke acara.

## Produk serupa

[Rundown Studio](https://rundownstudio.app/live-streaming) (rundown kolaboratif berbasis cloud, paket gratis dibatasi pada satu anggota tim dan jumlah rundown), [Shoflo](https://www.lasso.io/rundown/) (cue sheet waktu nyata, menurut [blog Rundown Studio](https://rundownstudio.app/blog/showcalling-101-basics-and-software/) mulai dari sekitar $950 per tahun), dan Cuez. Diferensiasi: gratis dan ringan, berbahasa Indonesia, tampilan per peran, dan laporan untuk LPJ. Fungsi intinya tumpang tindih besar dengan produk-produk itu.

## Kompleksitas dan tantangan

Menengah. Tantangan terbesar adalah kurva belajar Elixir, lalu menangani koneksi buruk di lokasi acara.

## Potensi lanjutan (BUKAN scope sekarang)

Templat rundown untuk jenis acara kampus, dan notifikasi ke WhatsApp untuk kru di lapangan.

## Kriteria keberhasilan

- Alur 1 sampai 6 berjalan end-to-end di browser, termasuk di layar ponsel (kru memakai ponsel).
- Dengan satu controller dan minimal 20 klien kru terhubung (disimulasikan), perubahan sampai ke semua klien dalam waktu di bawah 1 detik di mesin pengembangan.
- Keterlambatan satu mata acara menggeser seluruh jadwal sesudahnya dengan angka yang benar, dibuktikan tes.
- Kru hanya melihat data perannya. Tidak ada catatan peran lain yang bocor ke klien.
- Setelah koneksi putus lalu tersambung kembali, tampilan sinkron tanpa muat ulang manual.
- Laporan dan CSV cocok dengan log aktual dan dapat dicetak rapi di A4.
