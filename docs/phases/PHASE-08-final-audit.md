# FASE 8: Final Audit

## Tujuan

Memeriksa produk akhir dari nol terhadap `PROJECT_BRIEF.md`, memperbaiki semua yang kurang, dan menghasilkan laporan audit yang bisa dipercaya.

## Baca dulu

`CONTRIBUTING.md`, `docs/PROJECT_BRIEF.md`, `docs/PROGRESS.md`, `docs/DECISIONS.md`, `docs/QA_CHECKLIST.md`, `docs/SECURITY_REVIEW.md`. Jangan langsung percaya klaim di `PROGRESS.md`: buktikan sendiri.

## Pekerjaan

1. **Clone bersih.** Buat salinan repo di folder baru (`git clone` lokal) dan ikuti README persis dari nol: `docker compose up -d db`, `mix setup`, `mix phx.server`, lalu juga jalur `docker compose up` untuk image produksi. Catat setiap langkah yang gagal atau kurang jelas, lalu perbaiki README atau konfigurasinya.
2. **Jalankan semuanya**: `mix deps.get`, `mix compile --warnings-as-errors`, `mix format --check-formatted`, `mix credo --strict`, `mix test` (3 kali berturut-turut, termasuk tes `:slow`), `mix sobelow --exit medium`, `mix deps.audit`, `mix hex.audit`, dan `mix hex.outdated` untuk catatan.
3. **Audit kepatuhan scope.** Untuk tiap fitur inti (lima butir di brief) dan tiap kriteria keberhasilan, tulis bukti: file, tes, dan hasil eksekusi nyata. Cari fitur di luar scope yang ikut terbangun (dan hapus), serta fitur dalam scope yang kurang.
4. **Eksekusi ulang E2E** A1 sampai A12 dari awal dengan data baru. Periksa juga: dua controller menekan mulai bersamaan, tautan kru yang dicabut saat dipakai, tautan salah ketik, kru satu peran mencoba membuka data peran lain dan rute anggota, anggota acara A mencoba acara B, putus dan sambung koneksi, restart server saat acara berjalan lalu klien kembali sinkron, dan keluaran CSV dibuka di spreadsheet.
5. **Audit kepemilikan dan Git.** Periksa `LICENSE`, `mix.exs`, header Elixir, bagian Author & License di README, meta author, footer, dan standar pesan commit. Pindai riwayat untuk memastikan tidak ada rahasia.
6. **Audit dokumen**: README lengkap (deskripsi, fitur, arsitektur singkat, cara menjalankan, konfigurasi produksi, menjalankan tes, batasan yang diketahui termasuk satu node), tidak ada dokumen yang bertentangan dengan kode, `ARCHITECTURE.md` sesuai kenyataan.
7. **Perbaiki.** Perbaiki setiap temuan, tulis tes regresi, ulangi bagian terkait. Tidak ada temuan terbuka tersisa selain yang diterima dengan alasan tertulis.
8. **Laporan** `docs/FINAL_AUDIT.md`: ringkasan eksekutif (siap atau belum), tabel fitur inti dengan bukti, tabel kriteria keberhasilan (termasuk angka uji beban), hasil perintah verifikasi, temuan dan perbaikan, batasan yang diketahui, dan rekomendasi langkah berikutnya di luar scope (singkat). Jujur tentang apa yang tidak teruji.
9. Buat tag lokal `v1.0.0` dan commit penutup `chore(phase-8): final audit`. Jangan push.

## Exit criteria

- [ ] Clone baru lulus alur native. Konfigurasi Compose lulus validasi, tetapi kedua perintah startup mencapai batas waktu karena daemon Docker Desktop tidak merespons.
- [x] Kompilasi proyek, format, Credo, dan audit keamanan lulus. Seed 8641–8643 masing-masing lulus 215 pemeriksaan. `hex.outdated` mencatat satu versi mayor bcrypt di luar batas yang terkunci.
- [x] [Audit final](../FINAL_AUDIT.md) mencatat lima fitur inti, keenam kriteria keberhasilan, dan hasil eksekusi baru.
- [x] Tinjauan rute, aset, dan dependensi tidak menemukan fitur di luar scope. Pemindaian tanda tangan kredensial pada riwayat yang terjangkau tidak menemukan kecocokan.
- [x] Kepemilikan terverifikasi, termasuk 136 header Elixir, maintainer, meta author dan footer. Format pesan commit telah diperiksa.
- [ ] `FINAL_AUDIT.md` menyimpan bukti dan batas audit. Fase 7 dan 8 masih terblokir oleh verifikasi image dan Compose.
- [ ] Tag `v1.0.0` lokal dan commit penutup menunggu bukti Docker.

## Larangan

Tidak menambah fitur. Tidak menyatakan lulus tanpa menjalankan sendiri. Tidak push.
