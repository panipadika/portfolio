# Panduan Deploy Gratis 24/7: ClawCloud Run + TiDB Cloud (Tanpa Kartu Kredit)

Setup ini menjalankan `panipadika/portfolio` (Laravel 13 + PHP 8.5 + FrankenPHP + Inertia React 19 + Three.js) secara **24/7 tanpa sleep**, **tanpa kartu kredit**, di region **Singapore** (dekat dengan TiDB Cloud Singapore) dengan kredit gratis **\$5/bulan** dari ClawCloud Run.

---

## Langkah 1: Push Workflow & Build Image ke GHCR

Workflow `.github/workflows/docker-publish.yml` sudah disiapkan untuk mem-build `Dockerfile` secara otomatis di GitHub Actions dan menyimpannya ke GitHub Container Registry (`ghcr.io/panipadika/portfolio:latest`).

1. Commit dan push dari `D:\portfolio`:
   ```powershell
   cd D:\portfolio
   git add .github/workflows/docker-publish.yml DEPLOY_CLAWCLOUD.md
   git commit -m "chore(deploy): add GHCR Docker publish workflow for ClawCloud Run"
   git push origin main
   ```
2. Buka repo GitHub kamu -> tab **Actions** -> klik workflow **Build & Push Docker Image (GHCR)** dan tunggu sampai statusnya hijau (build pertama ~3–5 menit).
3. **Wajib dicek — jadikan Package Public:**
   - Buka profil GitHub kamu -> tab **Packages** -> klik package **`portfolio`**.
   - Klik **Package settings** (kanan bawah) -> di bagian **Danger Zone** klik **Change visibility** -> pilih **Public**.
   - *(Jika masih Private, ClawCloud Run tidak bisa menarik image-nya).*

---

## Langkah 2: Login ClawCloud Run & Pastikan Region Singapore

1. Buka https://run.claw.cloud/ -> login menggunakan akun **GitHub** (syarat: umur akun GitHub >= 180 hari untuk kredit gratis \$5/bulan).
2. Di pojok kiri atas, pastikan region yang dipilih adalah **Singapore** (se-region dengan TiDB Cloud kamu agar koneksi database super cepat).

---

## Langkah 3: Deploy di App Launchpad

1. Di dashboard ClawCloud Run, buka menu **App Launchpad** -> klik **Create Application**.
2. Isi pengaturan utama:
   - **Application Name:** `portfolio`
   - **Image:** pilih **Public** -> isi `ghcr.io/panipadika/portfolio:latest`
   - **Deployment Mode:** `Fixed` (`Replicas: 1`)
   - **Usage (CPU & Memory):**
     - Pilih **CPU: `0.2` – `0.5` Core**
     - Pilih **Memory: `512 Mi` (0.5 GB)** *(atau `256 Mi` kalau mau lebih hemat)*
     - **Cek panel estimasi harga di sebelah kanan:** pastikan total per bulan tetap di bawah **\$5/month** (biasanya 0.2 CPU + 512 MB RAM hanya sekitar \$2–3/bulan, sehingga aman 100% gratis sepanjang bulan!).
3. **Network:**
   - **Container Port:** `10000`
   - **Protocol:** `HTTP`
   - Aktifkan toggle **Public Access** -> ClawCloud otomatis memberikan domain HTTPS (`https://xxxx.ap-southeast-1.clawcloudrun.com`) dan bisa ditambah **Custom Domain** gratis.
4. Buka **Advanced Configuration**:
   - **Environment Variables** -> klik **Edit / Batch Add**, lalu masukkan daftar berikut (ganti yang bertanda `ISI_...`):
     ```env
     APP_NAME=Pani Padika Portfolio
     APP_ENV=production
     APP_DEBUG=false
     APP_URL=https://ISI_DOMAIN_CLAWCLOUD_KAMU
     APP_KEY=base64:ISI_HASIL_PHP_ARTISAN_KEY_GENERATE
     LOG_CHANNEL=stderr
     LOG_LEVEL=warning
     DB_CONNECTION=mysql
     DB_HOST=ISI_HOST_TIDB_CLOUD
     DB_PORT=4000
     DB_DATABASE=portfolio_db
     DB_USERNAME=ISI_USERNAME_TIDB_CLOUD
     DB_PASSWORD=ISI_PASSWORD_TIDB_CLOUD
     SESSION_DRIVER=database
     CACHE_STORE=database
     QUEUE_CONNECTION=sync
     FILESYSTEM_DISK=local
     FORTIFY_REGISTRATION=false
     RUN_MIGRATIONS=true
     RUN_INITIAL_SEED=true
     ADMIN_INITIAL_PASSWORD=ISI_PASSWORD_ADMIN_KUAT_MIN_12_CHAR
     ```
   - **Local Storage (Disarankan — agar upload gambar di `/dashboard` permanen!):**
     - Klik **Add volume**
     - **Mount Path:** `/app/storage/app/public`
     - **Capacity:** `1 Gi`
5. Klik **Deploy Application** di pojok kanan atas!

---

## Langkah 4: Sesuaikan `APP_URL` & Verifikasi

1. Setelah status aplikasi menjadi **Running**, salin **Public Address** (`https://...clawcloudrun.com`) yang diberikan ClawCloud Run.
2. Klik **Update** -> ubah `APP_URL` di Environment Variables ke URL publik tersebut -> klik **Update** lagi (penting agar asset, CSRF cookie, dan redirect login Inertia memakai HTTPS URL yang benar).
3. Buka URL publikmu di browser — halaman portofolio 3D, API `/api/portfolio`, dan login admin `/admin` (email `panipadika123@gmail.com` + `ADMIN_INITIAL_PASSWORD`) sudah siap dipakai!
4. Jika ada kendala saat startup, klik ikon **Logs** pada pod di ClawCloud Run untuk melihat output `[entrypoint]`.

---

## Cara Update Web di Masa Depan

1. Edit kode di `D:\portfolio`, lalu `git commit` & `git push origin main`.
2. Tunggu workflow **Build & Push Docker Image (GHCR)** di GitHub Actions selesai (~1–2 menit dengan cache).
3. Di **App Launchpad** ClawCloud Run, buka aplikasi `portfolio` -> klik **Restart** agar container menarik `ghcr.io/panipadika/portfolio:latest` versi terbaru.
