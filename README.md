# Koini

> *Bijak mengelola koin sejak dini.*

Aplikasi Android dan Web yang membantu anak usia **6–12 tahun** belajar mengatur uang saku tunai dan menabung untuk impiannya, didampingi orang tua.

Proyek Capstone mata kuliah **Digital Entrepreneurship Product Development (DEPD)**, Informatika, Universitas Ciputra, Semester 5 (2026) — **Tim Sharpener**.

> Koini hanya **mencatat dan mengajarkan**. Uang tetap tunai (di celengan atau dipegang orang tua) — tidak ada penyimpanan uang sungguhan, rekening bank, atau dompet digital. Pembayaran Koini Plus pada tahap MVP menggunakan **Midtrans Snap Sandbox** (uang uji coba melalui Simulator Midtrans).

## Masalah yang diselesaikan

Dari survei 12 orang tua (9 responden dengan anak di usia target 6–12 tahun):
- Tantangan terbesar adalah anak **cepat bosan / tidak konsisten** menabung (6 dari 9 responden).
- 7 dari 9 anak sebenarnya **sudah bisa** menabung, tetapi kebiasaannya tidak bertahan.
- 7 dari 9 anak **belum konsisten membedakan kebutuhan dan keinginan**.

## Fitur utama (1st MVP)

- **Identitas & maskot baru:** maskot koin emas dan ikon aplikasi baru di Android dan Web.
- **Masuk, pemulihan akun & pengaturan awal:** login orang tua (Google Sign-In / email lewat Supabase Auth), alur **Lupa Kata Sandi** (`/atur-ulang-sandi`), persetujuan data anak (UU PDP), PIN orang tua 6 angka (disimpan lokal ter-hash SHA-256 + salt di perangkat) beserta alur **Lupa PIN**, profil anak, dan pengaturan uang saku dengan pengisian awal 3 toples otomatis.
- **Tiga toples & periode uang saku:** Tabung, Jajan, Berbagi dengan pilihan periode **harian, mingguan, atau bulanan**, mode jeda liburan (lewati / aktifkan kembali periode), penerimaan nominal khusus, serta konfirmasi pemindahan sisa Jajan ke Tabung. Saldo dihitung otomatis dari catatan.
- **Sisa jajan otomatis ke tabungan:** di akhir periode, sisa toples Jajan dipindahkan otomatis ke toples Tabung melalui fungsi database (`sisa_jajan`) yang idempoten, lengkap dengan pengingat memasukkan uang tunai ke celengan.
- **Catat uang, Tidak Jajan & Cek Celengan:** format titik ribuan otomatis (`100.000`), catat jajan dengan indikator batas jajan harian, menabung langsung ke impian utama, berbagi, uang masuk di luar uang saku, tombol cepat **Tidak jajan** (`+2 bintang` + streak harian), hapus transaksi di riwayat, serta layar **Cek Celengan** dengan penyesuaian selisih 1 ketuk.
- **Rasi Impianku:** impian utama terisi otomatis dari porsi Tabung, pengelolaan impian lengkap (ubah, hapus, atur Impian Utama, tandai `tercapai`), progres digambar sebagai rasi bintang dengan titik micro-milestone (`10% · 25% · 50% · 75% · 100%`), serta perkiraan waktu tercapai otomatis (`~X minggu lagi`) di Beranda & detail impian.
- **Misi cerita (50 soal OJK), Kuis Kilat, Level & Lencana:** 5 topik (*butuh atau mau, menabung bertahap, mengatur jajan, menahan keinginan, promo*) × 2 level (10 misi × 5 soal) dengan penjelasan benar/salah dan efek suara (SFX), fitur **Kuis Kilat Hari Ini** (3 soal acak harian setelah 10 misi selesai), level penabung (`Lv.1–Lv.5`), serta galeri **9 lencana** dengan popup perayaan otomatis tersinkron ke `lencana_anak`.
- **Panduan pertama kali:** tutorial singkat 4 langkah saat anak pertama kali membuka aplikasi.
- **Area orang tua (terkunci PIN):** Ringkasan dengan grafik batang mingguan, Detail perkembangan & riwayat per hari, Atur uang saku, Ganti PIN, dan kelola Koini Plus.
- **Koini Plus (Rp5.000/bulan atau Rp50.000/tahun — Midtrans Snap Sandbox):** checkout 3 langkah melalui Midtrans Snap Sandbox & Simulator Midtrans untuk membuka **Tantangan Hadiah** (orang tua membuat tantangan & mengonfirmasi hadiah masuk ke impian), **Bonus Tabungan** (janji bonus jika tabungan utuh sampai waktu tertentu), serta **Rapor Uang Bulanan** lengkap dengan grafik mingguan dan **ekspor PDF**.

## Tautan uji coba & presentasi

- **Live Web App (Flutter Web — siap dicoba di browser tanpa pasang APK):** <https://hans106.github.io/koini-capstone/>
- **Prototipe interaktif (Figma V3):** <https://hans106.github.io/koini-v3-final-design-testing/>
- **Slide presentasi 1st MVP (Canva):** <https://canva.link/r2pe2iw45cwf4nh>

## Tech stack

| Bagian | Teknologi |
|---|---|
| Aplikasi mobile & web | Flutter (Dart), Android & Web. `flutter_riverpod`, `go_router`, `supabase_flutter`, `google_sign_in`, `flutter_secure_storage`, `crypto`, `intl`, `pdf`, `printing`, `url_launcher`, `audioplayers` |
| Backend & database | Supabase: PostgreSQL (14 tabel), Auth (Google Sign-In, Email & Reset Password), Row Level Security (RLS), Postgres Function (`sisa_jajan`), Edge Function (`midtrans-checkout`) |
| Pembayaran uji coba | Midtrans Snap **Sandbox** via Supabase Edge Function (`MIDTRANS_SERVER_KEY` disimpan aman di Supabase Secrets, tidak pernah masuk `env.json` atau APK) |
| Konten kuis | Bank 50 soal cerita acuan buku literasi keuangan OJK tingkat SD (*Mengenal Jasa Keuangan* / SikapiUangmu), tersimpan di PostgreSQL |
| Distribusi | APK rilis Android (`62,0 MB`, `id.sharpener.koini`) dan Live Flutter Web build (GitHub Pages) |

## Kualitas & pengujian

- `flutter analyze`: **0 isu**
- `flutter test`: **111/111 unit & widget tests lulus**
- Pengujian end-to-end 14 tabel Supabase, isolasi RLS antar akun keluarga, serta build rilis Android & Web.

## Struktur repo

```text
mobile/      Aplikasi Flutter (app/, core/, features/, models/, services/, previews/) dan test/
supabase/    Konfigurasi Supabase CLI, migrasi skema 14 tabel + RLS + sisa_jajan, seed 50 soal + 9 lencana, dan Edge Function midtrans-checkout
```

## Status pengerjaan

| Tahap | Status |
|---|---|
| Survei pengguna, Lean Canvas, wireframe, desain hi-fi V3 & prototipe interaktif | Selesai |
| ERD (14 tabel), sequence diagram, migrasi Supabase + RLS + seed 50 soal OJK & 9 lencana | Selesai |
| Implementasi 1st MVP lengkap (anak, orang tua, Koini Plus, PDF, SFX, Midtrans Sandbox) | Selesai |
| Pembaruan branding maskot/ikon koin emas, Lupa Kata Sandi & Lupa PIN, verifikasi 96/96 tes & build APK rilis (`61,7 MB`) | Selesai (Week 12) |
| Penyempurnaan alur inti (Tahap 1–6: auto-alokasi impian, mode liburan, format ribuan, Midtrans Sandbox live, Tidak Jajan, Kuis Kilat, micro-milestone), verifikasi 111/111 tes, APK rilis (`62,0 MB`), dan perencanaan beta testing | Selesai (Week 13) |
| Uji coba beta testing APK rilis ke 3 keluarga (orang tua & anak) serta rekap umpan balik | Berjalan (Week 13–14) |
| Polish visual lanjutan (animasi Lottie) & perapian struktur MVVM menuju Final Pitching | Direncanakan (Week 13–16) |

Progres per tugas dicatat di papan Kanban (GitHub Projects).

## Tim Sharpener

| Nama | Peran |
|---|---|
| Hans Vere Liem | Project Manager |
| Ricky Kennard Wong | Frontend Developer |
| Michael Mulyadi | UI/UX Designer, Frontend (fitur anak) |
| Maverick Effenberg | Backend Developer |
| Flabianos Jason Muljono | Backend Developer |
| Siane Soesilo | QA Engineer & CMO |

## Menjalankan aplikasi

Membutuhkan **Flutter SDK** dan **Android SDK** (untuk target Android).

1. Salin contoh konfigurasi di folder `mobile/`:

   ```bash
   cd mobile
   cp env.example.json env.json
   ```

2. Isi `SUPABASE_URL`, `SUPABASE_PUBLISHABLE_KEY`, dan (jika menguji login Google) `GOOGLE_WEB_CLIENT_ID` di `mobile/env.json`. File `env.json` diabaikan Git agar kredensial lokal tidak terunggah.

3. Untuk pembayaran Koini Plus via **Midtrans Sandbox**, simpan Sandbox Server Key hanya di **Supabase Secrets** (jangan pernah masukkan ke `env.json` atau Git):

   ```bash
   npx supabase secrets set MIDTRANS_SERVER_KEY=SB-Mid-server-...
   ```

4. Pasang dependensi, jalankan verifikasi, dan jalankan aplikasi:

   ```bash
   flutter pub get
   flutter analyze
   flutter test
   flutter run --dart-define-from-file=env.json
   flutter build apk --release --dart-define-from-file=env.json
   ```
