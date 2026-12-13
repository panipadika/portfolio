# Panduan Deploy Gratis: Render (Docker) + TiDB Cloud / Aiven

Panduan ini menyiapkan `panipadika/portfolio` (Laravel 13 + PHP 8.5 + Inertia React 19 + Three.js + MySQL) agar berjalan **100% gratis tanpa kartu kredit** menggunakan **Render Free (Docker)** + database MySQL gratis dari **TiDB Cloud Serverless** (disarankan) atau **Aiven Free MySQL**.

---

## Ringkasan File yang Disiapkan

| File | Fungsi |
| :--- | :--- |
| `Dockerfile` | Multi-stage build berbasis `dunglas/frankenphp:1-php8.5` (ringan untuk RAM 512 MB Render Free), termasuk ekstensi `pdo_mysql`, `gd` (WebP), `intl`, `bcmath`, `zip`, `exif`, serta build Vite Plus + Wayfinder (Node 22 + PHP 8.5). |
| `.dockerignore` | Memastikan `.env`, `node_modules`, `vendor`, dan file lokal tidak ikut ter-copy ke Docker context. |
| `docker/frankenphp/Caddyfile` | Web server Caddy/FrankenPHP yang otomatis memakai `$PORT` dari Render, kompresi `zstd`/`br`/`gzip`, dan cache immutable untuk `/build/*` & `/assets/*`. |
| `docker/php/99-production.ini` | Tuning PHP 8.5 & OPcache (built-in) agar hemat memori di 512 MB RAM. |
| `docker/entrypoint.sh` | Otomatis mengatur sertifikat TLS MySQL (TiDB Cloud / Aiven), cache Laravel, `migrate --force` (dengan retry), dan seeding awal **aman sekali jalan** (hanya jika tabel `users` masih kosong). |
| `render.yaml` | Render Blueprint siap pakai (region **Singapore**, health check `/up`, plan **Free**). |

---

## Langkah 1: Buat Database MySQL Gratis

Pilih salah satu penyedia di bawah ini (keduanya gratis tanpa kartu kredit):

### Pilihan A: TiDB Cloud Serverless (Disarankan — Paling Praktis)
1. Daftar gratis di https://tidbcloud.com/ (bisa login pakai GitHub/Google, tanpa kartu kredit).
2. Buat cluster baru -> pilih **Serverless** -> region **Singapore (`ap-southeast-1`)** agar paling dekat dengan Render Singapore.
3. Setelah aktif, klik **SQL Editor** (atau koneksi klien MySQL) dan jalankan:
   ```sql
   CREATE DATABASE IF NOT EXISTS portfolio_db;
   ```
4. Klik tombol **Connect** -> pilih **General** / **Laravel** -> buat password -> catat:
   - `Host` -> untuk `DB_HOST` (contoh: `gateway01.ap-southeast-1.prod.aws.tidbcloud.com`)
   - `Port` -> `4000` (untuk `DB_PORT`)
   - `User` -> untuk `DB_USERNAME`
   - `Password` -> untuk `DB_PASSWORD`
   - `Database` -> `portfolio_db` (untuk `DB_DATABASE`)
5. **SSL otomatis aktif:** Kamu **tidak perlu** mengisi `DB_SSL_CA_BASE64` karena `docker/entrypoint.sh` otomatis memakai CA bundle Debian (`/etc/ssl/certs/ca-certificates.crt`).

### Pilihan B: Aiven Free MySQL (Alternatif)
1. Daftar gratis di https://aiven.io/ -> pilih **Create Service** -> **MySQL** -> plan **Free** -> pilih region terdekat (misal Singapore/Asia).
2. Di halaman Overview service MySQL, catat:
   - `Host` -> `DB_HOST`
   - `Port` -> `DB_PORT` (bukan 3306, biasanya 5 digit seperti `12345`)
   - `Database Name` -> `DB_DATABASE` (biasanya `defaultdb`)
   - `User` -> `DB_USERNAME` (biasanya `avnadmin`)
   - `Password` -> `DB_PASSWORD`
3. Download file **CA Certificate (`ca.pem`)**, lalu ubah ke satu baris Base64 lewat PowerShell:
   ```powershell
   [Convert]::ToBase64String([IO.File]::ReadAllBytes("C:\path\ke\ca.pem"))
   ```
4. Tempel hasil Base64 tersebut ke environment variable **`DB_SSL_CA_BASE64`** di Render.

---

## Langkah 2: Generate `APP_KEY`

Jalankan perintah ini di folder `D:\portfolio` (atau pakai PHP Laragon):
```powershell
php artisan key:generate --show
```
Salin hasilnya (berawalan `base64:...`) untuk diisi ke `APP_KEY` di Render.

---

## Langkah 3: Push ke GitHub & Deploy ke Render

1. Commit dan push perubahan Docker/Render ke branch `main` di repo GitHub:
   ```powershell
   git add Dockerfile .dockerignore render.yaml DEPLOY_RENDER.md docker/
   git commit -m "chore(deploy): add Docker FrankenPHP and Render blueprint config"
   git push origin main
   ```
2. Buka https://dashboard.render.com/ (login dengan GitHub, tanpa kartu kredit).
3. Klik **New +** -> pilih **Blueprint** -> pilih repo `panipadika/portfolio`.
4. Render otomatis membaca `render.yaml` (plan **Free**, region **Singapore**, runtime **Docker**, health check `/up`).
5. Isi Environment Variables yang diminta:
   - `APP_URL`: `https://<nama-service-kamu>.onrender.com` *(jika URL dari Render sedikit berbeda setelah deploy pertama, update nilai ini di tab **Environment** lalu klik **Manual Deploy**)*
   - `APP_KEY`: hasil `base64:...` dari Langkah 2
   - `DB_HOST`: host dari TiDB Cloud / Aiven
   - `DB_PORT`: `4000` (TiDB Cloud) atau port 5 digit dari Aiven
   - `DB_DATABASE`: `portfolio_db` (TiDB Cloud) atau `defaultdb` (Aiven)
   - `DB_USERNAME`: username database
   - `DB_PASSWORD`: password database
   - `DB_SSL_CA_BASE64`: **kosongkan** jika pakai TiDB Cloud; isi Base64 `ca.pem` jika pakai Aiven
   - `ADMIN_INITIAL_PASSWORD`: password kuat untuk login admin `panipadika123@gmail.com` (minimal 12 karakter, huruf besar, kecil, angka, simbol)
6. Klik **Apply** dan tunggu build Docker selesai (build pertama biasanya 4–7 menit; deploy berikutnya jauh lebih cepat berkat cache).

---

## Catatan Operasional Penting di Render Free

1. **Seeding Aman:** `RUN_INITIAL_SEED=true` hanya akan menjalankan `DatabaseSeeder` jika tabel `users` masih kosong (`0` baris). Saat redeploy berikutnya, seeder otomatis dilewati agar data yang sudah kamu edit di `/dashboard` tidak pernah ter-reset oleh `PortfolioSeeder::truncate()`.
2. **Cold Start (Sleep 15 Menit):** Render Free menidurkan container jika tidak ada trafik selama 15 menit (pengunjung pertama menunggu ~15–40 detik untuk bangun).
3. **Gambar & Upload di Admin Dashboard (`/dashboard`):**
   - Semua aset bawaan di `public/assets/` (gambar project bawaan, sertifikat, avatar, model 3D, tekstur kartu) tersimpan permanen di dalam image Docker.
   - Karena filesystem Render Free bersifat *ephemeral* (reset saat redeploy/restart), **file baru yang kamu upload lewat `/dashboard` ke disk lokal akan hilang saat container restart**. Untuk upload gambar baru dari dashboard secara permanen dan gratis (10 GB), nantinya cukup sambungkan **Cloudflare R2** (`FILESYSTEM_DISK=s3`).
4. **Custom Domain:** Gratis di Render (tab **Settings -> Custom Domains**), SSL Let's Encrypt otomatis. Jangan lupa update `APP_URL` di tab **Environment** ke domain barumu.
