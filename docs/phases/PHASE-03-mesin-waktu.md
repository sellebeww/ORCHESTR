# FASE 3: Mesin Waktu Nyata (inti produk)

## Tujuan

Satu proses per acara yang menyerialkan semua perintah, menjalankan mulai, selesai, lewati, dan urungkan dengan pergeseran jadwal otomatis, lalu menyiarkan perubahan ke semua klien lewat PubSub. Panel kendali untuk controller dan owner.

## Baca dulu

`CONTRIBUTING.md`, `docs/PROGRESS.md`, `docs/DECISIONS.md`, `docs/ARCHITECTURE.md` bagian 2, 3, 4, 5, 6, `docs/TEST_PLAN.md`.

## Pekerjaan

1. **Supervisi**: `Orchestr.Events.Registry`, `Orchestr.Events.EventSupervisor` (`DynamicSupervisor`), `Orchestr.Events.EventServer` (`restart: :transient`), semuanya di pohon `Orchestr.Application`. API publik `Orchestr.Events.run(event_id, actor, command)` dan `Orchestr.Events.view(event_id, audience)` memulai proses secara lazy dan menangani kondisi balapan saat dua pemanggil memulai bersamaan.
2. **Migrasi**: lengkapi `run_logs` (kolom `group_id`, `payload`, `rev_after`), pastikan partial unique index `running` ada, tambahkan kolom baseline dan `added_while_live` bila belum.
3. **Perintah run** sesuai tabel `ARCHITECTURE.md` bagian 4: `start_event` (mengisi baseline), `start_item` (menyelesaikan item lama secara atomik pada timestamp yang sama dengan `group_id` sama), `finish_item(note?)`, `skip_item`, `undo_last` (jendela 120 detik dari konfigurasi, seluruh `group_id`, entri `undo`), `finish_event` (item pending menjadi `skipped` dengan catatan "acara diakhiri", item `running` diselesaikan), `set_run_note`. Perintah rundown dari Fase 2 dipindahkan lewat `EventServer` juga, sehingga semua mutasi serial.
4. **Alur perintah** persis seperti bagian 2: `Policy` → validasi domain → `Repo.transaction` → update state memori dari hasil transaksi → broadcast `{:event_changed, %{event_id, rev, kind}}` HANYA setelah commit sukses → balasan. Perintah ditolak tidak mengubah database, memori, `rev`, dan tidak menyiarkan apa pun. Waktu diambil dari `Orchestr.Clock`.
5. **`view/2`**: mengembalikan `%View{event, items, schedule, rev, server_now}` dari memori (tanpa query), disaring menurut audiens (penyaringan lengkap per peran kru dikerjakan di Fase 4, di sini audiens `:members` melihat semuanya). Proses berhenti sendiri saat idle (30 menit untuk bukan live, 6 jam untuk live, dapat dikonfigurasi agar bisa diuji) dan dimuat ulang secara lazy.
6. **Ketahanan**: setelah crash, proses dimulai ulang dan memuat dari database. Jika memori gagal diperbarui sesudah commit, proses memuat ulang dari database dan tetap menyiarkan `rev` yang benar. Klien LiveView memanggil `view` ulang tiap 30 detik bila `rev` tertinggal (`resync`).
7. **Panel kendali** `/events/:id/run` (LiveView, hanya owner dan controller; editor hanya melihat): kartu besar mata acara berjalan dengan hitung mundur dan penanda kelebihan waktu, kartu mata acara berikutnya, daftar penuh dengan jam proyeksi dan selisih terhadap rencana (teks "+02:10" dan "lebih cepat 00:40" disertai ikon, tidak hanya warna), tombol besar Mulai, Selesai (dengan kolom catatan opsional), Lewati, Urungkan (menampilkan sisa jendela), Mulai acara, dan Akhiri acara (dengan dialog konfirmasi karena final). Pembaruan masuk lewat PubSub tanpa muat ulang.
8. **Hook JS** `Countdown` (satu-satunya JavaScript di fase ini): menerima waktu target dan `server_now_ms`, menghitung selisih jam di `mounted`, memperbarui teks tiap 250 ms, tahan terhadap `updated`, menghormati `prefers-reduced-motion`, dan tidak mengumumkan tiap detik ke pembaca layar (gunakan `aria-live="off"` pada teks yang berdetak dan umumkan perubahan status secara terpisah).
9. **Tes wajib**: balapan dua pemanggil `start_item` bersamaan (tepat satu berhasil, yang lain ditolak jelas), `start_item` otomatis menyelesaikan item lama secara atomik, kegagalan di tengah transaksi tidak mengubah apa pun dan tidak menyiarkan, `undo` untuk setiap jenis aksi termasuk pasangan atomik dan penolakan di luar jendela, `finish_event` mengubah pending menjadi skipped, mutasi setelah `finished` ditolak, `Policy` ditegakkan di server (editor dan kru tidak bisa memicu perintah run), `Process.exit(pid, :kill)` lalu state identik dengan database (C1), idle shutdown dan start ulang lazy (C4), `resync` pulih setelah siaran ditahan (C5), dua klien LiveViewTest melihat perubahan yang sama, `run_logs` hanya bertambah (B13), angka pergeseran jadwal di tampilan sama dengan keluaran `Schedule`.
10. Verifikasi penuh, perbarui `PROGRESS.md` dan `QA_CHECKLIST.md` (A4 sebagian, A5, A6, A7, A11 sebagian, B1, B2, B3, B13, C1, C4, C5), commit penutup.

## Exit criteria

- [x] `mix compile --warnings-as-errors`, format, Credo strict, dan build aset lulus. PostgreSQL menjalankan 160 tes dan 4 property test dengan nol gagal.
- [x] `EventServerTest`, `EventCommitTest`, dan `RunLiveTest` mencakup langkah 9. Tiga tes bertanda `event_race` masing-masing lulus 51 putaran tanpa gagal.
- [x] `RunLiveTest` membuktikan dua panel dan editor menerima pembaruan tanpa muat ulang, serta resync memulihkan klien yang melewatkan siaran.
- [x] `EventCommitTest` menahan transaksi sebelum commit dan membuktikan metadata baru dikirim sesudahnya. `EventServerTest` membuktikan rollback perintah ditolak tanpa siaran.
- [x] `EventServerTest` mematikan proses saat stabil serta tepat setelah commit, lalu memeriksa rekor database dan snapshot proses baru.
- [x] Uji Chrome headless 375 px lulus untuk login, semua kendali, dialog konfirmasi, catatan, tandai lewat durasi, dan reduced motion. Tidak ada overflow horizontal pada status draf, berjalan, dan berakhir.
- [x] `PROGRESS.md` dan D-125–D-128 mutakhir. Implementasi ada di `e8da68d` dan status akhir dicatat pada commit penutup.

## Larangan

Jangan menyiarkan data item di pesan PubSub. Jangan menyimpan jadwal proyeksi. Jangan memakai `Process.sleep` di tes. Jangan menyerialkan lewat kunci global atau `:global`. Jangan menambah mode multi-node. Tidak membuat tampilan kru, undangan, atau Presence (Fase 4).
