# Orchestr: Arsitektur Awal

Rancangan awal yang cukup rinci agar tidak ada multitafsir. Fase 0 memvalidasi dan menyempurnakannya. Perubahan substansial dicatat di `DECISIONS.md`, bukan ditimpa diam-diam.

## 1. Model data (Ecto, PostgreSQL)

Semua primary key `binary_id` (UUID). Waktu `utc_datetime_usec`. Panjang maksimum diberlakukan di changeset.

**users** (hasil `phx.gen.auth`) ditambah `display_name` (maks 60).

**events**: `name` (maks 120), `starts_at` (UTC), `timezone` (default `Asia/Jakarta`, divalidasi terhadap database zona waktu), `venue?` (maks 120), `status` (`draft` | `live` | `finished`), `live_started_at?`, `finished_at?`, `rev` (integer, default 0), `evaluation_notes?` (maks 4000), `owner_id`.

**event_members**: `event_id`, `user_id`, `role` (`controller` | `editor`). Unik `(event_id, user_id)`. Owner tidak disimpan di sini (ada di `events.owner_id`).

**event_invites**: `event_id`, `role` (`controller` | `editor`), `token_hash` (unik), `expires_at` (default 7 hari), `revoked_at?`, `max_uses` (default 10), `uses_count`, `created_by_id`.

**crew_links**: `event_id`, `view_role` (`panggung` | `talent` | `konsumsi` | `dokumentasi` | `semua`), `label?` (maks 60), `token_hash` (unik), `expires_at` (default 30 hari), `revoked_at?`.

**rundown_items**: `event_id`, `position` (integer mulai 1, unik per acara), `title` (maks 120), `planned_duration_seconds` (10 sampai 43200), `person_in_charge?` (maks 80), `notes?` (maks 1000, umum), `role_notes` (jsonb, peta `view_role` ke teks maks 500), `audiences` (array `view_role` kecuali `semua`, kosong berarti semua peran), `status` (`pending` | `running` | `done` | `skipped`), `actual_started_at?`, `actual_ended_at?`, `run_note?` (maks 300), `baseline_start_at?`, `baseline_duration_seconds?`, `added_while_live` (boolean). Partial unique index: satu `running` per acara.

**run_logs** (append-only): `event_id`, `item_id?`, `kind` (`event_started` | `item_started` | `item_finished` | `item_skipped` | `undo` | `event_finished`), `at`, `actor_user_id`, `group_id` (UUID, mengelompokkan aksi atomik berpasangan), `payload` (jsonb, mis. `undone_log_id`, `note`), `rev_after`.

Indeks wajib: `(event_id, position)`, `(event_id, status)`, `token_hash` pada invites dan crew_links, `(event_id, at)` pada run_logs.

Posisi tetap kontigu 1..n dengan constraint unik deferrable agar pembaruan urutan bisa selesai dalam satu transaksi. Partial unique index status berlaku langsung, sehingga handoff menyelesaikan item lama sebelum memulai item baru. UUID item pada log bersifat historis tanpa FK ke item. Log menyimpan judul saat aksi dan field yang diperlukan untuk undo, sehingga penghapusan item pending sesudah undo tidak mengubah log. FK acara pada log memakai `RESTRICT`. Jalur tulis aplikasi hanya menyediakan `INSERT` untuk log.

## 2. Proses per acara (BEAM)

```
Orchestr.Application
 ├─ Orchestr.Repo
 ├─ Phoenix.PubSub (Orchestr.PubSub)
 ├─ OrchestrWeb.Presence
 ├─ Registry (Orchestr.Events.Registry, keys: :unique)
 ├─ DynamicSupervisor (Orchestr.Events.EventSupervisor)
 │    └─ Orchestr.Events.EventServer  (satu proses per acara, restart: :transient)
 └─ OrchestrWeb.Endpoint
```

- `EventServer` dimulai secara lazy oleh API publik `Orchestr.Events`. Pemanggil serentak memakai kunci Registry yang sama dan menggunakan pid pemenang bila start beradu. Snapshot acara, item, grup log terakhir, dan hak akses dimuat dari database saat `init`. Revisi berada pada record acara.
- Semua mutasi acara yang sudah terbentuk adalah `GenServer.call`. Transaksi mengunci row acara, memeriksa `Policy`, revisi dan aturan domain, lalu mengubah data, menambah `run_logs` bila aksi transisi waktu, serta menaikkan `events.rev`. Setelah commit, proses memakai snapshot hasil transaksi, menyiarkan `{:event_changed, %{event_id, rev, kind}}`, lalu membalas `{:ok, rev}`. Ada balasan `{:error, reason}` untuk perintah yang ditolak.
- `EventServer.view(event_id, principal)` memakai identitas yang telah diautentikasi dan memeriksa hak terkini. Hak anggota dan status tautan dimuat bersama event dan diperbarui hanya lewat perintah EventServer. Cek kedaluwarsa memakai jam server. View `%View{event, items, schedule, rev, server_now}` dibangun dari memori tanpa query rundown, lalu disaring sesuai bagian 6.
- Database adalah sumber kebenaran. Proses yang restart memuat state yang sudah commit lalu menyiarkan revisi hasil muat ulang. Jika panggilan putus atau timeout, segarkan view dan minta operator mengonfirmasi sebelum mencoba lagi karena commit mungkin sudah berhasil.
- Saat koneksi kembali, klien subscribe sebelum mengambil snapshot terbaru. Resync server-side berjalan tiap 30 detik dengan fase awal tersebar. Ambil view saat revisi tertinggal atau proyeksi live bergantung pada `now`, misalnya saat overrun. Hitung mundur lokal tetap bergerak di antara pembaruan ini. Satu proses melayani gelombang reconnect per acara. Uji 50 klien setelah restart memeriksa konvergensi revisi dan satu pid per acara.
- Proses berhenti setelah 30 menit tanpa aktivitas untuk `draft` atau `finished` dan setelah 6 jam untuk `live`. Pembacaan berikutnya memakai jalur lazy yang sama.
- Gangguan koneksi atau shutdown PostgreSQL mengembalikan `:unavailable` tanpa mengganti snapshot yang sudah ada. DynamicSupervisor mengizinkan 12 restart dalam lima detik untuk menahan kegagalan singkat pada beberapa acara.
- v1 mengasumsikan satu node. Klaster tidak didukung (dicatat di `DECISIONS.md`).

## 3. Penjadwal murni `Orchestr.Events.Schedule`

Fungsi murni tanpa database dan tanpa proses: `Schedule.compute(event, items, now) :: [Row]`. Item berurutan menurut `position`. Row memuat `item_id`, `status`, `planned_start`, `planned_end`, `projected_start`, `projected_end`, `delay_seconds`, dan `overrun_seconds`.

- **Rencana (planned)**: `planned_start` item pertama = `event.starts_at`. Tiap item berikutnya mulai saat item sebelumnya selesai menurut durasi rencana terkini. Item `skipped` tetap dihitung dalam rencana.
- **Proyeksi**, berjalan dari atas ke bawah dengan `cursor`:
  - `done`: proyeksi = waktu aktual. `cursor` = `actual_ended_at`.
  - `running`: mulai = `actual_started_at`, akhir = `max(actual_started_at + durasi, now)`. `overrun_seconds` = `max(0, now - (actual_started_at + durasi))` dalam detik. `cursor` = akhir itu.
  - `skipped`: panjang nol di posisi `cursor`. Bila belum ada `cursor`, tampilkan `event.starts_at` tanpa menginisialisasi `cursor`.
  - `pending` pertama: bila ada `cursor`, mulai = `max(cursor, now)` hanya jika acara `live` dan tidak ada item `running` (menunggu dimulai), selain itu mulai = `cursor`. Bila belum ada `cursor` dan acara `live`: mulai = `max(event.starts_at, now)`. Bila acara `draft`: proyeksi = rencana.
  - `pending` berikutnya: mulai = akhir proyeksi item sebelumnya, akhir = mulai + durasi.
- `delay_seconds` = `projected_start - planned_start` (negatif berarti lebih cepat). `event_delay_seconds` memakai akhir proyeksi terakhir yang bukan skipped, atau `finished_at` untuk acara selesai, dikurangi akhir jadwal rencana. Bila tidak ada akhir proyeksi atau jadwal kosong, selisihnya nol. Rundown kosong menghasilkan daftar kosong dan durasi nol.
- Wajib property test (StreamData): panjang proyeksi pending = durasi rencana; waktu mulai tidak menurun untuk item non-skipped pada state valid; menambah `overrun` satu item running menggeser semua mulai item pending sesudahnya tepat sebesar itu; item skipped tidak menggeser proyeksi item lain; hasil tidak berubah bila `now` maju selama tidak ada item running dan tidak ada item pending yang menunggu.

## 4. Perintah dan mesin status

```
Event:   draft --start_event--> live --finish_event--> finished (final)
Item:    pending --start--> running --finish--> done (terkunci)
         pending --skip--> skipped
         undo: running -> pending | done -> running | skipped -> pending
```

| Perintah | Aturan inti |
| --- | --- |
| `start_event` | Draft ke live bila ada minimal satu item. `live_started_at` memakai waktu server sekarang, termasuk bila lebih awal atau terlambat dari `starts_at`. Isi baseline setiap item dari jadwal rencana saat itu |
| `start_item(id)` | Target harus pending pada acara live. Semua pendahulu harus done atau skipped sesudah handoff. Satu pendahulu boleh running sebelum aksi jika diselesaikan oleh aksi yang sama. Pendahulu pending membuat aksi ditolak. Kedua entri log berbagi timestamp, `group_id`, dan revisi |
| `finish_item(id, note?)` | Hanya item `running`. Mengisi `actual_ended_at` |
| `skip_item(id)` | Hanya item pending pertama pada acara live, termasuk saat item sebelumnya running |
| `undo_last` | Balik grup aksi waktu terakhir jika revisi grup sama dengan revisi acara, umur 0 sampai 120 detik inklusif (dapat dikonfigurasi) dan semua target serta kondisi pemulihan masih valid. Setiap perubahan berikutnya, termasuk edit, tambah, hapus, reorder, atau undo, menutup kesempatan urungkan. Pulihkan status, waktu, dan catatan dari payload sebelum aksi. Tambahkan satu entri `undo` yang menunjuk grup. Item hilang atau kondisi berbeda menolak seluruh aksi. `event_started`, `event_finished`, dan `undo` tidak dapat diurungkan |
| `finish_event` | Live ke finished dalam satu transaksi. Selesaikan item running jika ada dan lewati semua pending dengan catatan "Acara diakhiri". Catat `item_finished` jika ada, satu `item_skipped` per item, dan `event_finished` pada timestamp, `group_id`, dan revisi yang sama |
| `add_item`, `update_item`, `delete_item`, `reorder` | Boleh di draft dan live. `done` dan `skipped` dipertahankan di posisinya untuk laporan. `running` hanya boleh diubah durasi dan `run_note`. Durasi di bawah waktu yang sudah lewat diizinkan dan langsung menghasilkan overrun. Hapus hanya pending, termasuk yang memiliki log historis sesudah undo. Reorder hanya mempermutasi sufiks pending. Item baru saat live ditambahkan di akhir dan mendapat `added_while_live` serta baseline menurut jadwal rencana saat itu. Baseline lama tetap |
| `set_run_note(id, text)` | Boleh pada item `done` dan `running` |
| `update_event`, `delete_event` | Owner. Edit metadata hanya draft atau live. `starts_at` dan `timezone` hanya berubah saat draft. Hapus hanya draft tanpa log. FK menghapus dependensi dan proses menyiarkan penghapusan serta pencabutan tautan setelah commit |
| `set_evaluation_notes(text)` | Owner dan editor, termasuk setelah finished. Catatan evaluasi adalah metadata laporan dan tidak menyentuh rundown atau log |

Setiap mutasi atas acara yang tetap ada menaikkan `rev` tepat satu. Pembuatan menghasilkan revisi nol dan penghapusan draft menghapus row. Perintah yang ditolak tidak mengubah apa pun. `start_item` dan `reorder` wajib membawa `expected_rev` dari tampilan. Bila dua perintah itu datang pada revisi yang sama, hanya perintah pertama yang berhasil. Perintah lain dapat membawa `expected_rev`. Aksi waktu memakai satu sampel jam server per transaksi dan timestamp-nya tidak mundur dari aksi waktu terakhir.

Status membentuk prefiks item non-pending diikuti sufiks pending. Undo handoff lebih dulu mengembalikan item baru ke pending, lalu item lama ke running, agar index parsial tetap terpenuhi. Hak kelola akses tetap berlaku setelah finished, termasuk pencabutan.

Input jam lokal dikonversi dengan zona IANA acara. Formulir menolak waktu lokal DST yang ambigu atau tidak ada dan meminta jam yang valid. Durasi dijumlahkan dalam UTC sebelum hasil dikonversi untuk tampilan. Aksi mulai item boleh lebih awal dari `starts_at`. Rencana tetap mengacu pada `starts_at`, dan proyeksi item pertama yang masih menunggu memakai `max(starts_at, now)` bila belum memiliki cursor.

## 5. Realtime

- PubSub: topik `"event:<id>"` membawa `{:event_changed, %{event_id, rev, kind}}` tanpa data item. Tiap LiveView memanggil `EventServer.view/2` untuk principal-nya sendiri.
- Presence: topik `"presence:event:<id>"` memakai kunci berprefiks `user:` atau `crew:` dan meta aplikasi `%{name, view_role_or_role, joined_at}`. Sesi browser yang sama memakai satu id kru acak untuk beberapa tab dan reconnect. Perangkat lain mendapat id berbeda walau nama sama. Nama ganda sah, nama dipangkas dan wajib 1–40 karakter, serta HTML selalu di-escape. Daftar daring tampil di panel kendali dan tampilan kru.
- Hook `Countdown` menerima `server_now_ms` dan waktu target pada mount dan pembaruan view, termasuk resync. Sejak sampel terakhir, hook mengukur waktu lewat dengan `performance.now()` agar loncatan jam dinding klien tidak memengaruhi hitung mundur. Hook merender setiap 250 ms, memberi status overrun, dan menghormati `prefers-reduced-motion`. Server tidak mengirim detak per detik.
- Ketahanan koneksi: banner dengan `role="status"` muncul saat `phx-disconnected` dan hilang saat `phx-connected`. Hook `LastSync` memakai waktu sampel view terakhir dalam zona acara. Saat tersambung kembali LiveView di-mount ulang dan mengambil `view` terbaru. Resync 30 detik memulihkan siaran yang terlewat. Hitung mundur offline diberi label "mungkin tidak terbaru".

## 6. Akses dan tampilan per peran

| Aksi | Owner | Controller | Editor | Kru (tautan) |
| --- | --- | --- | --- | --- |
| Melihat tampilan penuh dan laporan | ya | ya | ya | tidak |
| `start_event`, `start_item`, `finish_item`, `skip_item`, `undo_last` | ya | ya | tidak | tidak |
| `finish_event`, `update_event`, kelola anggota, undangan, tautan kru, hapus acara | ya | tidak | tidak | tidak |
| Ubah rundown (tambah, ubah, hapus, urut) | ya | hanya durasi item running | ya | tidak |
| `set_run_note` | ya | ya | tidak | tidak |
| `set_evaluation_notes` | ya | tidak | ya | tidak |
| Melihat tampilan kru sesuai tautan | ya | ya | ya | ya, hanya perannya |

Setiap pengguna dengan akun aktif boleh membuat acara dan menjadi owner-nya. Kebijakan ada di `Orchestr.Events.Policy.can?/3` dan memeriksa peran, aksi, dan target di `EventServer`. Setiap `handle_event` yang memicu mutasi mengandalkan hasil `EventServer`.

Penyaringan kru memakai field yang diizinkan pada view, assigns LiveView, cetak, dan snapshot. Item tampil bila `audiences` kosong atau memuat peran tautan. Catatan umum dikirim hanya untuk item yang terlihat. `role_notes` memakai empat kunci peran spesifik. Kru menerima entri perannya dan `semua` menerima keempatnya (D-016). Item running di luar audiens tampil sebagai konteks dengan kunci tampilan, judul, dan waktu yang dibutuhkan hitung mundur. View itu mengecualikan penanggung jawab dan catatan item tersebut. View kru mengecualikan schema mentah, daftar audiens, catatan internal, dan token.

## 7. Token dan undangan

- 32 byte dari `:crypto.strong_rand_bytes/1`, dikodekan `Base.url_encode64(padding: false)`. Simpan `:crypto.hash(:sha256, token)`. Setelah pencarian hash unik, verifikasi dua digest panjang tetap dengan `Plug.Crypto.secure_compare/2`. Tolak format yang tidak valid. Owner menerima token mentah hanya saat membuat tautan.
- Tautan kru `/c/:token` ditukar dengan referensi pada sesi bertanda tangan dan dialihkan ke `/c/view/:id`. Sesi menyimpan id tautan, id acara, id browser serta nama tampilan yang diisi pada akses pertama. Token salah, tercabut, atau kedaluwarsa menampilkan halaman netral yang sama.
- LiveView kru subscribe ke `"crew_link:<id>"` sebelum pemeriksaan akses akhir. Siaran pencabutan setelah commit dan timer kedaluwarsa membersihkan assigns serta Presence, kemudian mengarahkan semua sesi terkait ke halaman netral tanpa token. Mount, reload view, resync, cetak, dan snapshot memeriksa kembali akses terkini, termasuk saat siaran pencabutan terlewat. Snapshot yang sudah diunduh tetap statis.
- Undangan `/join/:token` ditukar dengan referensi tersimpan di sesi dan dialihkan ke `/join`. Referensi itu dipertahankan saat rotasi sesi setelah login atau konfirmasi akun baru. Penerimaan melalui POST ber-CSRF memeriksa masa berlaku dan pencabutan, menaikkan `uses_count` secara atomik, dan membuat anggota dalam satu transaksi. Anggota yang sudah punya peran tidak mengonsumsi pemakaian atau berganti peran.
- Hammer membatasi `/c/*`, `/join/*`, login, dan registrasi. Aplikasi meredaksi path kru dan undangan sebelum telemetri HTTP serta memfilter parameter sensitif. Proxy dan kolektor eksternal perlu menerapkan redaksi sebelum menyimpan data. Respons tautan kru dan undangan memakai `Referrer-Policy: no-referrer` dan `Cache-Control: no-store`. Formulir yang mengubah state memakai CSRF dan WebSocket produksi memvalidasi origin.

## 8. Rute

| Area | Rute | Catatan |
| --- | --- | --- |
| Publik | `/`, `/healthz` | Beranda singkat dan pengecekan database |
| Akun | `/users/*` | Hasil `phx.gen.auth` |
| Anggota | `/events`, `/events/new`, `/events/:id` (editor rundown), `/events/:id/run` (panel kendali), `/events/:id/settings` (anggota, undangan, tautan kru), `/events/:id/report` | LiveView, butuh login dan keanggotaan |
| Anggota (non-LiveView) | `/events/:id/print`, `/events/:id/snapshot.html`, `/events/:id/report.csv` | Controller |
| Kru | `/c/:token`, `/c/:token/print`, `/c/:token/snapshot.html` | Tanpa akun. Tampilan kru memakai rute `/c/view/:id/print` dan `/c/view/:id/snapshot.html` dengan grant sesi. |
| Undangan | `/join/:token` | Login dulu |

## 9. Cadangan offline

- Cetak: halaman `print` dengan CSS `@media print` (A4, baris dijaga utuh, kepala tabel berulang, status tertulis untuk cetak hitam putih). Cetak lewat menu browser.
- Snapshot: berkas HTML mandiri dengan CSS inline, tabel rundown dari view yang sudah diotorisasi, revisi, waktu pembuatan, dan penanda data statis. CSP hanya mengizinkan hash CSS yang dibundel. Diunduh sebagai `orchestr-<slug>-<yyyyMMdd-HHmm>.html` memakai zona acara. Cetak dan snapshot memakai `Cache-Control: no-store` dan dikecualikan dari penyisipan iframe live reload saat pengembangan. Snapshot yang sudah diunduh tetap dapat dibaca setelah tautan dicabut.

## 10. Laporan

`Orchestr.Reports.Calculator.compute/2` murni. Untuk laporan live, `Orchestr.Reports.fetch/2` memasok waktu server dan toleransi dari view yang telah diotorisasi. Tiap baris memuat baseline, mulai dan selesai aktual, durasi, selisih, status, `run_note`, serta `added_while_live`. Draft memakai jadwal rencana saat ini. Total rencana mencakup rentang baseline yang masih berlaku, termasuk item dilewati. Total aktual mencakup jeda dari `live_started_at` sampai `finished_at` atau waktu pengamatan. Durasi running sementara. Persentase ketepatan mulai memakai item yang sudah mulai, persentase durasi memakai item selesai, dan penyebut nol ditampilkan kosong. Ringkasan juga memuat selisih total, jumlah selesai/dilewati, item dengan kelebihan durasi terbesar, dan jumlah selisih mulai positif. Undo memulihkan keadaan efektif dan log historis tetap tersedia.

Grafik batang selisih dirender sebagai SVG di server. Laporan web dan cetak memakai zona acara, sedangkan CSV memakai Asia/Jakarta. Sel teks berisiko formula diawali apostrof sebelum pengutipan CSV. Angka hasil kalkulator tetap numerik. Laporan sebelum selesai diberi label sementara. Cetak A4 memakai mesin cetak browser. Catatan evaluasi yang dicetak adalah versi tersimpan.

## 11. Nonfungsional

Mobile first (kru memakai ponsel), kontras dan fokus memadai, `lang="id"`, status tidak hanya dibedakan warna. Tampilan kru dan panel kendali tetap terbaca di layar kecil dengan tombol besar. Target: 50 klien LiveView serentak per acara, siaran ke semua klien di bawah 1 detik di mesin pengembangan (diuji di Fase 7). Docker: Dockerfile rilis multi-stage (`mix phx.gen.release --docker`), `docker-compose.yml` dengan `db` (PostgreSQL) dan `app`, migrasi otomatis lewat modul `Orchestr.Release`, `/healthz` untuk healthcheck.
