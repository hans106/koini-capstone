# Koini Mobile (`mobile/`)

Aplikasi Flutter (Android & Web) untuk proyek **Koini** (*"Bijak mengelola koin sejak dini"*).

## Struktur `lib/`

- `app/` — Konfigurasi router `GoRouter` (termasuk `/atur-ulang-sandi`), tema warna & tipografi, serta shell navigasi anak & orang tua.
- `core/` — Widget bersama (`Mascot`, komponen kartu/ilustrasi), utilitas format & formatter titik ribuan Rupiah (`int`, `RupiahInputFormatter`), hash PIN SHA-256 + salt (`flutter_secure_storage`), dan pengelola efek suara (`audioplayers`).
- `features/` — 10 modul fitur: `auth`, `onboarding`, `home`, `jars`, `transactions`, `dreams`, `missions`, `rewards`, `parents`, `plus`.
- `models/` — Model data keluarga, anak, toples, transaksi, impian, misi, lencana, tantangan hadiah, dan bonus tabungan.
- `services/` — State store (`KoiniStore`) dan sinkronisasi repository ke 14 tabel Supabase + Edge Function `midtrans-checkout`.
- `previews/` — Utilitas preview widget untuk pengembangan UI.

## Menjalankan & menguji secara lokal

1. Salin `env.example.json` menjadi `env.json` di folder `mobile/` dan isi:
   - `SUPABASE_URL`
   - `SUPABASE_PUBLISHABLE_KEY`
   - `GOOGLE_WEB_CLIENT_ID` (opsional, untuk login Google)

   > **Keamanan:** `MIDTRANS_SERVER_KEY` **tidak** dimasukkan ke `env.json` atau kode client; key tersebut hanya disimpan di **Supabase Secrets** untuk Edge Function `midtrans-checkout`.

2. Jalankan perintah berikut dari folder `mobile/`:

   ```bash
   flutter pub get
   flutter analyze
   flutter test
   flutter run --dart-define-from-file=env.json
   flutter build apk --release --dart-define-from-file=env.json
   ```
