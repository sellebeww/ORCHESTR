# PROGRESS: Orchestr

Catatan status, bukti verifikasi, dan pekerjaan terbuka dari setiap fase. Hash dan pesan commit fase merujuk pada riwayat pengembangan lokal.

## Status fase

| Fase | Nama | Status | Commit penutup |
| --- | --- | --- | --- |
| 0 | Analisis dan perencanaan | SELESAI | `chore(phase-0): selesai` |
| 1 | Fondasi | SELESAI | `chore(phase-1): selesai` |
| 2 | Domain, penjadwal murni, editor rundown | SELESAI | `chore(phase-2): selesai` |
| 3 | Mesin waktu nyata | SELESAI | `chore(phase-3): selesai` |
| 4 | Kolaborasi, akses per peran, Presence | SELESAI | `chore(phase-4): selesai` |
| 5 | Ketahanan koneksi, cetak, snapshot offline | SELESAI | `chore(phase-5): selesai` |
| 6 | Laporan waktu aktual | SELESAI | `chore(phase-6): selesai` |
| 7 | Pengujian menyeluruh dan hardening | TERBLOKIR | |
| 8 | Final audit | TERBLOKIR | |

Status yang dipakai: BELUM, BERJALAN, SELESAI, TERBLOKIR.

## Catatan serah terima (terbaru di atas)

- 26 November 2026 — Persiapan publikasi GitHub merapikan panduan kontribusi dan menghapus modul kosong serta logo bawaan yang tidak dipakai. Pembacaan laporan setelah EventServer berhenti diperbaiki. Uji laporan lulus 40 kali, dan seluruh suite lulus dua kali (seed 845342 dan 845343, 215 pemeriksaan per putaran). Kompilasi, format, Credo, Sobelow, audit dependensi, dan build aset juga lulus.
- 26 November 2026 — Fase 8: clone baru lulus setup dan rilis native, tiga putaran suite, serta alur browser baru termasuk restart seluruh proses Phoenix saat acara berjalan. Bukti, status kesiapan, dan batasan tercatat di [Audit final](FINAL_AUDIT.md). Image, Compose produksi, dan tag lokal menunggu Docker.
- 26 November 2026 — Fase 7: hardening ada di `f1814a4`. Audit native menyelesaikan regresi, uji mutasi, beban 50 LiveViewTest, alur utama Chrome, Calc dan rilis native. Audit image Docker masih tertahan karena socket tidak merespons. Bukti dan batasan ada di checklist fase serta `SECURITY_REVIEW.md`.
- 26 November 2026 — Fase 6: laporan, catatan evaluasi, grafik SVG, CSS cetak, dan CSV tersedia di `b60226d`. Verifikasi penuh dilanjutkan pada PostgreSQL native. Chrome mencetak tiga halaman A4 dari ReportLive dan LibreOffice Calc mengimpor CSV unduhan dengan 30 item.
- 26 November 2026 — Fase 5: banner koneksi, cetak A4, dan snapshot HTML untuk anggota dan kru tersedia di `791a4ce`. Cetak dan snapshot memakai `Events.view/2`. Fase 6 dapat mengacu pada pola otorisasi dokumen anggota. Fase ini tidak memerlukan migrasi.
- 26 November 2026 — Fase 4: undangan anggota, pengaturan acara, tautan kru, proyeksi per peran, dan Presence tersedia di `54ccc22`. Migrasi `20261126033500_create_event_access.exs` diuji naik-turun-naik. Fase 5 dapat memakai `Events.view/2` dengan aktor anggota atau grant kru yang diverifikasi dari sesi.
- 26 November 2026 — Fase 3: EventServer, perintah waktu dan panel `/events/:id/run` tersedia di `e8da68d`. Migrasi `20261126025500_index_run_log_revisions.exs` telah diuji pada PostgreSQL 18.7. Fase 4 perlu menghubungkan keanggotaan controller/editor dan proyeksi kru ke pemeriksaan aktor yang sudah ada.
- 26 November 2026 — Fase 2: migrasi `20261126021500_create_rundown_tables.exs`, `Schedule`, `Policy`, `Commands`, dan editor owner tersedia di `c8c232a`. Fase 3 akan menambahkan jalur EventServer untuk perintah yang saat ini berjalan lewat transaksi terkunci.
- 26 November 2026 — Fase 1: Phoenix LiveView, autentikasi, migrasi akun, dan rilis Docker tersedia di `b74edf2`. Gunakan `README.md` untuk menjalankan dev, tes, atau rilis. Migrasi terakhir `20261126014434_create_users_auth_tables.exs`. Fase 2 dapat memakai scope akun dari `OrchestrWeb.UserAuth`.
- 26 November 2026 — Fase 0: audit toolchain dan PostgreSQL pada container terisolasi. Arsitektur menjawab 17 kasus tepi. `TEST_PLAN.md` mencakup 12 invarian dan 38 baris QA. Hasil disimpan di `8522a45`.

## Masalah terbuka

- Build dingin mengeluarkan peringatan upstream dari `yamerl` 0.10.0 (`catch` pada OTP 29), `gettext` 1.0.2 (deprecation serta pemeriksaan tipe), dan konfigurasi `xref` `phoenix_ecto` 4.7.0. Kompilasi kode Orchestr dengan `--warnings-as-errors` lulus. Peringatan dependensi tetap ditampilkan.
- Fase awal memakai Docker. Fase 7–8 memakai audit native sejak daemon Docker Desktop mengalami timeout. Auto-reload berkas Phoenix di container Linux memerlukan `inotify-tools`.
- CI divalidasi lokal dengan `actionlint`. Pengiriman email keluar dari adapter Postmark memerlukan kredensial terverifikasi. Tes memakai mailer lokal/tes.
- Redaksi credential diuji pada log aplikasi dan telemetri Phoenix. Log reverse proxy penerapan perlu diperiksa saat audit infrastruktur.
- Fase 7–8: soket Docker Desktop tetap timeout. Konfigurasi Compose lulus validasi, tetapi dua percobaan startup pada clone baru mencapai batas waktu. Build image, startup Compose, dan tag lokal menunggu layanan pulih.
- Audit Fase 8 memeriksa viewport, label, dan kontras tombol/status pada 11 halaman. Audit keyboard lengkap dan bahasa pada semua keadaan belum menyeluruh. Bukti tercatat pada D4 dan D5.
- `mix dialyzer` melaporkan satu `call_without_opaque` dari kode plural Indonesia hasil pembangkitan Gettext. Pemeriksaan tetap aktif dan tidak ada warning Dialyzer lain pada kode aplikasi.

## Hasil verifikasi terakhir

```
mix deps.get                     : lulus
mix compile --warnings-as-errors : lulus pada kode proyek (test dan prod)
mix format --check-formatted     : lulus
mix credo --strict               : lulus (0 temuan)
mix test                         : 215 pemeriksaan per putaran (210 tes, 5 property test)
seed 8641, 8642, 8643            : tiga putaran lulus pada clone baru, PostgreSQL 18.6 native
LiveLoadTest                     : 50 klien, 6 pembaruan per putaran, 6–10 ms; konvergensi setelah restart
Uji mutasi Fase 7                : 7/7 variasi tertangkap (6 aturan; indeks dan serialisasi diuji terpisah)
mix sobelow --exit medium        : lulus; 2 hasil Low Confidence ditinjau
mix deps.audit / mix hex.audit   : lulus
mix hex.outdated                 : exit 1, satu pembaruan mayor bcrypt di luar batas versi
mix dialyzer                     : 1 hasil pada kode plural Gettext
migrasi kosong / rollback / naik : lulus (4 migrasi)
gangguan PostgreSQL Fase 7       : pid/rev sama saat putus, tanpa siaran; mutasi berikutnya lulus setelah pulih
Chrome headless                  : 84 ms ke dua kru; dua controller, revokasi aktif, restart Phoenix, snapshot offline
Chrome dan LibreOffice Calc      : cetak laporan 3 halaman A4 dan impor CSV 30 item lulus
mix assets.deploy / mix release  : rilis native sehat; origin WebSocket publik 101, origin lain 403
Docker Compose produksi          : terblokir (socket tidak merespons)
```
