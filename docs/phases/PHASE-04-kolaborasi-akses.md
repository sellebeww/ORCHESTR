# FASE 4: Kolaborasi, Akses per Peran, dan Presence

## Tujuan

Owner mengundang editor dan controller, membagikan tautan kru per peran, kru melihat tampilan sesuai perannya tanpa akun, dan semua orang melihat siapa yang sedang daring.

## Baca dulu

`CONTRIBUTING.md`, `docs/PROGRESS.md`, `docs/DECISIONS.md`, `docs/ARCHITECTURE.md` bagian 5, 6, 7, 8, `docs/TEST_PLAN.md`.

## Pekerjaan

1. **Migrasi dan schema**: `event_members`, `event_invites`, `crew_links` sesuai bagian 1, dengan semua indeks dan constraint unik.
2. **`Orchestr.Tokens`**: pembuatan token (32 byte acak, `Base.url_encode64` tanpa padding), hash SHA-256, pencarian lewat hash, perbandingan dengan `Plug.Crypto.secure_compare/2`. Token mentah hanya dikembalikan sekali saat dibuat.
3. **Undangan dan keanggotaan**: owner membuat dan mencabut undangan (peran controller atau editor, kedaluwarsa 7 hari, maks 10 pemakaian, `uses_count` dinaikkan atomik dengan `UPDATE ... WHERE uses_count < max_uses`). Rute `/join/:token`: wajib login (kembali ke undangan sesudah login atau daftar), membuat keanggotaan, menolak token tidak valid, tercabut, kedaluwarsa, atau habis dengan halaman netral yang sama, dan menolak jika pengguna sudah menjadi anggota atau pemilik. Owner dapat mengubah peran atau mengeluarkan anggota.
4. **Aktor dari keanggotaan**: bangun `%Actor{}` untuk pengguna per acara (owner, controller, editor) dan pakai `Policy` yang sama di setiap LiveView dan controller. Halaman `/events/:id` dan `/events/:id/run` dapat diakses sesuai matriks. Pengguna non-anggota ditolak dengan respons yang tidak membocorkan keberadaan acara.
5. **Tautan kru**: owner membuat, mencabut, dan membuat ulang tautan untuk `panggung`, `talent`, `konsumsi`, `dokumentasi`, dan `semua` (kedaluwarsa 30 hari). Token tampil sekali dengan tombol salin (hook JS kecil `Copy` memakai `navigator.clipboard`, dengan fallback pilih teks).
6. **Penyaringan per peran di server**: perluas `EventServer.view/2` untuk audiens kru sesuai bagian 6 (item menurut `audiences`, hanya `role_notes` perannya, item `running` selalu tampil sebagai judul, `semua` melihat semuanya). Tidak ada penyaringan di template atau CSS. Pastikan struktur data yang di-assign ke LiveView kru tidak pernah memuat catatan peran lain.
7. **Tampilan kru** `/c/:token` (LiveView, tanpa akun): halaman netral untuk token tidak valid, tercabut, atau kedaluwarsa. Saat pertama dibuka, isi nama tampilan (1 sampai 40 karakter, dipangkas, di-escape) yang disimpan di sesi bertanda tangan. Tampilan besar dan terbaca di ponsel: item berjalan dengan hitung mundur (hook `Countdown`), item berikutnya, daftar item perannya dengan jam proyeksi dan penanggung jawab serta catatan perannya, indikator pergeseran. Pembaruan lewat PubSub dan `resync`. Saat tautan dicabut atau kedaluwarsa selagi kru terhubung, LiveView mereka dialihkan ke halaman netral (siarkan `:revoked` pada topik tautan).
8. **Presence**: `OrchestrWeb.Presence`, topik `presence:event:<id>`, kunci per pengguna atau sesi kru, meta `name`, `role` atau `view_role`, `joined_at`. Pasang di editor, panel kendali, dan tampilan kru. Komponen daftar daring (nama, peran, jumlah) dengan teks yang jelas, tanpa hanya mengandalkan warna. Banyak tab satu orang dilebur.
9. **Halaman pengaturan** `/events/:id/settings` (hanya owner): anggota, undangan, tautan kru, status tiap tautan (aktif, tercabut, kedaluwarsa), tombol cabut dan buat ulang.
10. **Rate limiting** pada `/c/*`, `/join/*` (dan login dari Fase 1) dengan Hammer, mengembalikan 429.
11. **Tes wajib**: modul token (acak, hash saja tersimpan di tabel, perbandingan konstan), undangan (kedaluwarsa, dicabut, batas pemakaian dengan dua penerimaan serentak pada sisa 1 pemakaian), setiap sel matriks `Policy` melalui LiveView dan melalui `handle_event` yang dipalsukan (editor memicu `start_item`, kru memicu perintah apa pun), IDOR (non-anggota ke setiap rute `/events/:id/*`, anggota acara A ke acara B), penyaringan kru diuji pada HTML dan pada seluruh assigns (konsumsi tidak menerima catatan panggung, `semua` menerima semuanya), item `running` tampil sebagai judul saja untuk peran yang tidak termasuk, pencabutan tautan mengalihkan LiveView kru yang sedang terhubung, token tidak muncul di log, nama kru berisi `<script>` ter-escape, nama terlalu panjang dipangkas atau ditolak, Presence (masuk, keluar, dedup banyak tab), 429 pada rute yang dibatasi.
12. Verifikasi penuh, perbarui `PROGRESS.md` dan `QA_CHECKLIST.md` (A2, A3, A4, A8, A9, B4, B5, B6, B7, B8, B10 sebagian), commit penutup.

## Exit criteria

- [x] Kompilasi `--warnings-as-errors`, format, Credo strict, dan build aset lulus. PostgreSQL menjalankan 182 tes dan 4 property test dengan nol gagal.
- [x] `PolicyTest`, `AccessMatrixTest`, `EventAccessTest`, dan `CrewLiveTest` membuktikan akses server memakai peran yang tersimpan, aksi palsu ditolak, serta rute acara yang tersedia menolak non-anggota.
- [x] `CrewLiveTest` memeriksa HTML, hasil pembaruan dan seluruh assigns lintas peran, konteks item berjalan, dan akses `semua`.
- [x] `TokensTest`, `LinksTest`, dan `AccessLinkControllerTest` membuktikan hash tersimpan, redaksi log aplikasi/telemetri, dan halaman netral. `CrewLiveTest` membuktikan pencabutan untuk beberapa perangkat serta kedaluwarsa saat tersambung.
- [x] `InviteRaceTest` lulus 51 putaran. Setiap putaran hanya menerima satu dari dua klaim serentak untuk slot terakhir. `AccessLinkControllerTest` membuktikan alur kembali ke undangan sesudah login dan konfirmasi akun baru.
- [x] `CrewLiveTest` membuktikan daftar daring di editor, panel kendali dan tampilan kru, termasuk keluar, dedup tab, perangkat berbeda dan escaping nama. `EventSettingsLiveTest` membuktikan perubahan peran dan pengeluaran anggota berlaku pada tab terbuka.
- [x] `PROGRESS.md`, checklist QA dan D-129–D-132 mutakhir. Implementasi ada di `54ccc22` dan status akhir dicatat pada commit penutup.

## Larangan

Tidak membuat login kru atau akun kru. Tidak menyimpan token mentah. Tidak menyaring peran lewat CSS. Tidak menambah peran atau fitur chat. Tidak membuat banner koneksi, cetak, atau snapshot (Fase 5).
