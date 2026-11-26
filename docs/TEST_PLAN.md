# Rencana tes Orchestr

Fase menunjukkan kapan bukti pertama dibuat. Fase 7 melengkapi celah dan menjalankan regresi penuh. Fase 8 menjalankan ulang alur E2E dengan data baru. Semua path di bawah adalah lokasi yang direncanakan. Prosedur browser manual dan hasilnya dicatat di dokumentasi QA fase terkait.

Gunakan clock yang dapat diinjeksi, SQL Sandbox, barrier untuk mengatur balapan dan `assert_receive` untuk PubSub. Tes yang membuktikan constraint memakai SQL langsung dalam transaksi yang bisa di-rollback. Tes unit dan property menguji aritmetika tanpa database. Tes browser membuktikan perilaku koneksi, diff klien, pencetakan, dan aksesibilitas yang tidak tercakup oleh LiveViewTest.

## Invarian CONTRIBUTING.md

| ID | Jenis | Lokasi | Fase | Bukti yang diharapkan |
| --- | --- | --- | --- | --- |
| I1 | Integrasi DB dan konkurensi | `test/orchestr/events/schema_test.exs`, `test/orchestr/events/event_server_test.exs` | 2, 3 | Insert running kedua ditolak oleh index, serta hanya satu aksi mulai dari revisi sama diterima. |
| I2 | Integrasi transaksi dan PubSub | `test/orchestr/events/event_server_test.exs` | 3, 4 | Setiap mutasi tercakup, rev naik sekali dan terbaca dari transaksi terpisah saat siaran diterima. Rollback menjaga rev, item, log, dan tidak bersiaran. |
| I3 | Integrasi | `test/orchestr/events/commands_test.exs`, `test/orchestr/events/event_server_test.exs` | 2, 3 | Edit, pindah dan hapus item done ditolak. Run note tetap bisa diperbarui sebelum acara selesai. |
| I4 | Integrasi | `test/orchestr/events/event_server_test.exs` | 3 | Pendahulu pending menghalangi start. Handoff menyelesaikan running dan mulai target dengan timestamp, grup, serta rev sama. |
| I5 | Unit, property, integrasi DB | `test/orchestr/events/schedule_test.exs`, `test/orchestr/events/schedule_property_test.exs`, `test/orchestr/events/schema_test.exs` | 2 | Seluruh properti jadwal lulus dan skema tidak memiliki kolom proyeksi turunan. |
| I6 | Integrasi DB | `test/orchestr/events/event_server_test.exs` | 3 | Urungkan aksi/grup menambah satu kompensasi. Baris lama tetap sama setelah undo dan penghapusan item pending historis. |
| I7 | Unit, LiveViewTest dan E2E | `test/orchestr/crew/view_test.exs`, `test/orchestr_web/live/crew_live_test.exs`, `test/e2e/qa.md` | 4, 7 | Periksa field keluaran filter, HTML dan diff setelah edit. Item running di luar audiens hanya punya field konteks. |
| I8 | Unit dan LiveViewTest | `test/orchestr/events/policy_test.exs`, `test/orchestr_web/live/rundown_live_test.exs`, `test/orchestr_web/live/run_live_test.exs`, `test/orchestr_web/live/crew_live_test.exs` | 2–4, 6 | Jalankan tabel per peran dan status serta event tak berhak. Penolakan menjaga DB dan rev. |
| I9 | Unit, integrasi dan LiveViewTest | `test/orchestr/crew/links_test.exs`, `test/orchestr_web/live/crew_live_test.exs`, `test/orchestr_web/controllers/access_link_controller_test.exs` | 4 | Decode token 32 byte, cek digest dan pemakaian secure compare, masa berlaku, revokasi aktif, semua perangkat dibersihkan, halaman netral dan sink log bersih. |
| I10 | Integrasi dan LiveViewTest | `test/orchestr/events/event_server_test.exs`, `test/orchestr_web/live/report_live_test.exs` | 3, 6 | Setelah selesai, seluruh mutasi rundown/log ditolak. Owner dan editor masih bisa menyimpan metadata evaluasi. |
| I11 | Unit dan integrasi DB | `test/orchestr/events/event_time_test.exs`, `test/orchestr_web/live/rundown_live_test.exs` | 2 | Round trip UTC dengan mikrodetik, zona default Jakarta, zona berbeda, dan kasus DST ambigu/hilang. |
| I12 | Integrasi dan LiveViewTest | `test/orchestr_web/presence_test.exs`, `test/orchestr_web/live/crew_live_test.exs` | 4 | Meta aplikasi hanya nama, peran tampilan, dan waktu bergabung, di luar metadata internal Phoenix. Tab satu sesi dilebur dan dua perangkat tetap terpisah. |

## QA_CHECKLIST.md

| ID | Jenis | Lokasi | Fase | Bukti yang diharapkan |
| --- | --- | --- | --- | --- |
| A1 | LiveViewTest dan E2E | `test/orchestr_web/live/user_live/registration_test.exs`, `test/orchestr_web/live/rundown_live_test.exs`, `test/e2e/qa.md` | 1, 2, 7 | Registrasi, login, event tersimpan dengan delapan item terurut. |
| A2 | Integrasi, LiveViewTest dan E2E | `test/orchestr/events/invites_test.exs`, `test/orchestr_web/live/rundown_live_test.exs`, `test/e2e/qa.md` | 2–4, 7 | Dua sesi, editor menerima undangan dan perubahan sampai ke owner tanpa reload. |
| A3 | LiveViewTest dan E2E | `test/orchestr_web/live/event_settings_live_test.exs`, `test/e2e/qa.md` | 4, 7 | Owner bisa menerbitkan lima tipe tautan dan setiap tautan memakai peran yang dipilih. |
| A4 | LiveViewTest dan E2E | `test/orchestr_web/live/run_live_test.exs`, `test/e2e/realtime_qa.md` | 3, 4, 7 | Controller masuk lewat undangan, klik mulai, ukur sampai revisi baru terlihat pada klien terakhir dalam <1 s. |
| A5 | Property, LiveViewTest dan E2E | `test/orchestr/events/schedule_property_test.exs`, `test/orchestr_web/live/run_live_test.exs`, `test/orchestr_web/live/crew_live_test.exs`, `test/e2e/qa.md` | 2–4, 7 | Clock maju, proyeksi semua item berikut bergeser tepat, angka cocok di kedua UI. |
| A6 | Integrasi dan E2E | `test/orchestr/events/event_server_test.exs`, `test/e2e/qa.md` | 3, 7 | Handoff menulis dua entri sekelompok dengan timestamp sama. |
| A7 | Integrasi dan E2E | `test/orchestr/events/event_server_test.exs`, `test/e2e/qa.md` | 3, 7 | Lewati/undo sukses tepat pada batas 120 detik, gagal setelahnya, setelah revisi baru, atau saat target hilang. |
| A8 | LiveViewTest dan E2E | `test/orchestr_web/live/crew_live_test.exs`, `test/e2e/qa.md` | 4, 7 | Gunakan catatan penanda berbeda, periksa markup awal dan diff WebSocket bagi panggung serta konsumsi. |
| A9 | Integrasi, LiveViewTest dan E2E | `test/orchestr_web/presence_test.exs`, `test/orchestr_web/live/crew_live_test.exs`, `test/e2e/qa.md` | 4, 7 | Masuk/keluar direplikasi. Dua tab satu sesi muncul sekali. Dua perangkat senama muncul terpisah. |
| A10 | LiveViewTest dan E2E | `test/orchestr_web/live/run_live_test.exs`, `test/orchestr_web/live/crew_live_test.exs`, `test/e2e/realtime_qa.md` | 5, 7 | Putus WebSocket, ubah state dari sesi lain, sambungkan kembali dan buktikan banner hilang serta rev terbaru muncul. |
| A11 | Integrasi dan E2E | `test/orchestr/events/event_server_test.exs`, `test/e2e/qa.md` | 3, 7 | Finish menutup running dan melewati pending. Perintah rundown/log sesudahnya ditolak. |
| A12 | Unit, integrasi, LiveViewTest dan E2E | `test/orchestr/reports/calculator_test.exs`, `test/orchestr_web/controllers/report_csv_test.exs`, `test/orchestr_web/controllers/rundown_document_controller_test.exs`, `test/orchestr_web/live/report_live_test.exs`, `test/e2e/qa.md` | 5, 6, 7 | Cocokkan dengan log tersimpan, buka CSV di spreadsheet, tinjau A4 multi-halaman, buka HTML offline dengan jaringan dimatikan. |
| B1 | Integrasi DB dan konkurensi | `test/orchestr/events/schema_test.exs`, `test/orchestr/events/event_server_test.exs` | 2, 3 | Bukti lengkap I1. |
| B2 | Integrasi | `test/orchestr/events/commands_test.exs`, `test/orchestr/events/event_server_test.exs` | 2, 3 | Bukti lengkap I3. |
| B3 | Integrasi | `test/orchestr/events/event_server_test.exs` | 3 | Bukti I4 untuk pendahulu pending dan handoff. |
| B4 | Unit dan LiveViewTest | `test/orchestr/events/policy_test.exs`, `test/orchestr_web/live/run_live_test.exs`, `test/orchestr_web/live/crew_live_test.exs`, `test/orchestr_web/live/report_live_test.exs` | 2–4, 6, 7 | Matriks akses semua aksi, termasuk event kiriman langsung editor dan kru. |
| B5 | LiveViewTest dan integrasi HTTP | `test/orchestr_web/live/event_access_test.exs`, `test/orchestr_web/controllers/rundown_document_controller_test.exs`, `test/orchestr_web/controllers/report_csv_test.exs` | 2–6, 7 | Uji setiap rute anggota dan output HTTP dengan non-anggota, pengguna acara lain, dan kru. |
| B6 | Unit, integrasi dan LiveViewTest | `test/orchestr/crew/links_test.exs`, `test/orchestr_web/controllers/access_link_controller_test.exs`, `test/orchestr_web/live/crew_live_test.exs` | 4, 7 | Bukti I9 termasuk kesetaraan respons netral dan token absen di log. |
| B7 | Integrasi DB | `test/orchestr/events/invites_test.exs` | 4 | Dua penerimaan bersamaan saat tersisa satu slot, tepat satu lolos dengan role benar. Cek kedaluwarsa dan revokasi. |
| B8 | Integrasi HTTP | `test/orchestr_web/plugs/rate_limit_test.exs`, `test/orchestr_web/controllers/access_link_controller_test.exs` | 1, 4 | Batas asupan plug dan status 429 di tiga keluarga rute. |
| B9 | Unit dan integrasi HTTP | `test/orchestr/reports/csv_test.exs`, `test/orchestr_web/controllers/report_csv_test.exs` | 6 | Empat awalan formula plus tab dan CR dinetralkan. Kutip, koma, BOM, dan angka negatif tetap benar. |
| B10 | LiveViewTest dan integrasi HTTP | `test/orchestr_web/live/crew_live_test.exs`, `test/orchestr_web/controllers/rundown_document_controller_test.exs` | 4, 5, 7 | Judul, catatan dan nama HTML di-escape di semua halaman pengguna dan output cetak/snapshot yang relevan. |
| B11 | Integrasi dan E2E | `test/orchestr_web/security_headers_test.exs`, `test/e2e/security_qa.md` | 1, 7 | Header CSP dan browser aktif. Uji WebSocket asal salah ditolak pada konfigurasi produksi. |
| B12 | Pemeriksaan otomatis | `.github/workflows/ci.yml`, `docs/SECURITY_REVIEW.md` | 7 | Catat hasil Sobelow, deps.audit dan hex.audit. |
| B13 | Integrasi DB dan tinjauan jalur tulis | `test/orchestr/events/event_server_test.exs`, `docs/SECURITY_REVIEW.md` | 3, 7 | Bukti I6 dan periksa jalur tulis, FK restrict, serta tidak ada update/delete/cascade dari kode. |
| C1 | Integrasi supervisor | `test/orchestr/events/event_server_test.exs` | 3 | Kill pid, temukan pid baru, cocokkan dengan DB. Suntikkan crash setelah commit sebelum memori dan siaran. |
| C2 | LiveViewTest dan E2E browser | `test/orchestr_web/live/live_load_test.exs`, `docs/PROGRESS.md` | 7, 8 | Ukur waktu sampai revisi tampak pada klien terakhir dari 50 proses LiveViewTest. Setelah restart, periksa semua pembacaan konvergen dan hanya satu pid per acara. Ukur terpisah untuk sesi browser. |
| C3 | Property | `test/orchestr/events/schedule_property_test.exs` | 2 | Minimal 1.000 kasus tiap properti dalam bagian 3 arsitektur. |
| C4 | Integrasi supervisor | `test/orchestr/events/event_server_test.exs` | 3 | Picu timeout terkontrol, cek pid keluar dan state kembali identik pada start lazy. |
| C5 | Integrasi PubSub dan LiveViewTest | `test/orchestr_web/live/run_live_test.exs`, `test/orchestr_web/live/crew_live_test.exs` | 3–5 | Tahan satu siaran, picu tick resync, revisi klien mengejar DB. |
| D1 | Pemeriksaan otomatis | `.github/workflows/ci.yml`, `docs/PROGRESS.md` | 1–8 | Empat perintah verifikasi lulus sejak Fase 1. Fase 0 diverifikasi sebagai dokumen. |
| D2 | Pemeriksaan otomatis | `docs/PROGRESS.md` | 7, 8 | Catat tiga run berturut dengan seed dan seluruh hasil bersih. |
| D3 | Integrasi DB | `test/orchestr/events/dashboard_query_test.exs`, `test/orchestr/reports/query_test.exs`, `test/orchestr_web/live/crew_live_test.exs` | 2, 4, 6, 7 | Hitung event telemetri query pada set kecil dan besar untuk membuktikan tidak ada N+1. |
| D4 | LiveViewTest dan E2E | `test/orchestr_web/accessibility_markup_test.exs`, `test/e2e/qa.md` | 1, 7 | Cek lang, label, fokus, kontras, navigasi keyboard, status terbaca tanpa warna, dan lebar 375 px. |
| D5 | E2E | `test/e2e/qa.md` | 1–7 | Tinjau seluruh halaman dan pesan kesalahan dengan data nyata, termasuk empty state. |
| D6 | Pemeriksaan repo dan LiveViewTest | `docs/PROGRESS.md`, `test/orchestr_web/accessibility_markup_test.exs` | 1, 7, 8 | Verifikasi LICENSE, maintainers, header file, README, meta author dan footer. |
| D7 | Pemeriksaan riwayat Git | `docs/PROGRESS.md` | 0, 7, 8 | Periksa pesan commit dengan `git log --format=%B`. |
| D8 | E2E infrastruktur | `test/e2e/qa.md`, `docs/PROGRESS.md` | 1, 8 | Clone bersih mengikuti README, jalankan Compose DB, setup, server dan rilis Compose. |

## Regresi kasus tepi tambahan Fase 0

| Kasus | Jenis dan lokasi | Fase |
| --- | --- | --- |
| Draft kosong, start_event kosong ditolak, mulai lebih awal/terlambat, lalu finish saat running | Unit dan integrasi di `test/orchestr/events/schedule_test.exs` dan `test/orchestr/events/event_server_test.exs` | 2, 3 |
| Reorder melawan start dari rev sama pada kedua urutan, dan durasi diperpendek sampai sudah overrun | Integrasi di `test/orchestr/events/event_server_test.exs` | 3 |
| Tambah item live pada posisi terakhir dengan baseline baru, baseline lama tetap, hapus pending yang pernah tercatat | Integrasi di `test/orchestr/events/event_server_test.exs` | 3 |
| Sampel hitung mundur pada jam klien maju/mundur, refresh sampel pada resync/reconnect | E2E di `test/e2e/realtime_qa.md` | 5, 7 |
| Masa berlaku berakhir tanpa perubahan event, pencabutan satu tautan menghentikan seluruh sesi terkait dan menjaga tautan lain | LiveViewTest di `test/orchestr_web/live/crew_live_test.exs` | 4 |
