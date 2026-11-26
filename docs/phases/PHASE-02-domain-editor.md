# FASE 2: Domain, Penjadwal Murni, dan Editor Rundown

## Tujuan

Owner dapat membuat acara dan menyusun rundown. Logika jadwal sudah lengkap sebagai fungsi murni yang diuji dengan property test. Mutasi rundown sudah berupa perintah transaksional yang nanti dibungkus proses per acara di Fase 3.

## Baca dulu

`CONTRIBUTING.md`, `docs/PROGRESS.md`, `docs/DECISIONS.md`, `docs/ARCHITECTURE.md` bagian 1, 3, 4, 6, `docs/TEST_PLAN.md`.

## Pekerjaan

1. **Migrasi dan schema**: `events`, `rundown_items`, `run_logs` sesuai `ARCHITECTURE.md` bagian 1 (tabel anggota, undangan, tautan kru menyusul di Fase 4). Termasuk partial unique index satu `running` per acara, unik `(event_id, position)`, dan semua indeks. Changeset memberlakukan semua batas panjang dan rentang, validasi zona waktu terhadap `tz`, `audiences` hanya berisi empat peran spesifik, `role_notes` hanya kunci peran valid.
2. **`Orchestr.Events.Schedule`** (murni): implementasi penuh aturan bagian 3, termasuk status `running`, `done`, `skipped`, `pending`, dan acara `draft` atau `live`. Property test dengan StreamData untuk semua properti yang tercantum, minimal 1000 kasus, plus tes contoh bernilai tetap (tulis tabel contoh kecil dengan angka yang dihitung tangan).
3. **`Orchestr.Events.Policy`**: implementasi lengkap `can?(actor, command, event)` sesuai matriks bagian 6, dengan tipe aktor `%Actor{kind: :owner | :controller | :editor | :crew | :anonymous, ...}`. Tes tabel penuh: setiap sel matriks.
4. **`Orchestr.Events.Commands`**: `apply(event_id, actor, command, opts)` untuk perintah rundown saja (`add_item`, `update_item`, `delete_item`, `reorder`, `update_event`, `set_evaluation_notes`), masing-masing dalam satu `Repo.transaction`, memeriksa `Policy`, memeriksa aturan status (draft atau live, item done terkunci, dst.), menjaga `position` tetap kontigu 1..n, menaikkan `events.rev` tepat 1, dan mendukung `expected_rev` opsional untuk mendeteksi form usang. Perintah ditolak tidak mengubah apa pun. Perintah run (`start_item` dan seterusnya) BELUM dibuat.
5. **Konteks `Orchestr.Events`**: `list_events_for(user)`, `create_event(user, attrs)` (otomatis owner), `get_event_for!(user, id)` yang menolak non-pemilik, pembacaan item terurut.
6. **UI** (Bahasa Indonesia, mobile first, tanpa JavaScript tambahan): `/events` (daftar acara milik pengguna dan tombol buat), `/events/new`, `/events/:id` (editor): kop acara (nama, tanggal dan jam mulai dalam zona acara, lokasi, status), daftar item dengan jam rencana mulai dan selesai dari `Schedule`, form tambah item cepat, edit item (judul, durasi dalam menit dan detik, penanggung jawab, catatan umum, catatan per peran, pilihan audiens), tombol naik dan turun untuk mengubah urutan, hapus dengan konfirmasi, total durasi dan jam selesai acara, penanganan form usang (`expected_rev`) dengan pesan jelas. Status acara `draft` ditampilkan.
7. **Tes**: validasi schema (batas dan nilai tak valid), setiap perintah (kasus sukses, ditolak, `position` kontigu setelah hapus dan urut ulang, rev naik tepat 1, rollback penuh saat gagal), konkurensi sederhana `expected_rev`, Policy penuh, LiveViewTest untuk membuat acara, menambah, mengedit, mengurutkan, menghapus, non-pemilik dialihkan, dan tes jumlah query konstan pada daftar acara dan editor.
8. Verifikasi penuh, perbarui `PROGRESS.md` dan `QA_CHECKLIST.md` (A1, B2 sebagian, B4 sebagian, C3), commit penutup.

## Exit criteria

- [x] `mix compile --warnings-as-errors`, format, Credo strict, dan build aset lulus. PostgreSQL menjalankan 141 tes dan 4 property test dua kali dengan nol gagal.
- [x] `SchedulePropertyTest` menjalankan 1.000 kasus per property test. Tabel hitung tangan dan kasus kosong serta menunggu lulus di `ScheduleTest`.
- [x] `PolicyTest` memeriksa setiap sel akses, termasuk cakupan peran kru, event lain, dan durasi item running.
- [x] `RundownLiveTest` membuat acara dengan delapan item, mengedit semua field, mengurutkan, menghapus, dan memeriksa posisi kontigu.
- [x] `CommandsTest` dan `CommandConcurrencyTest` membuktikan penolakan menjaga state, dua transaksi dari revisi yang sama hanya meloloskan satu aksi, dan kegagalan setelah insert membatalkan perubahan.
- [x] `DashboardQueryTest` mengukur satu query untuk daftar dan satu untuk snapshot editor pada data kecil maupun besar.
- [x] `PROGRESS.md` dan D-121–D-124 mutakhir. Implementasi ada di `c8c232a` dan status akhir dicatat pada commit penutup.

## Larangan

Jangan membuat proses `EventServer`, perintah run, PubSub, atau Presence (Fase 3 dan 4). Jangan menyimpan jadwal proyeksi di database. Jangan menambah JavaScript.
