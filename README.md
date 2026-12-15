# Peta Kuliner — Jakarta & Bandung

Peta kuliner bergaya game piksel retro dengan warna pastel lembut dan maskot bebek. Siapa saja bisa melihat peta; orang yang masuk (login lewat link email) bisa menandai tempat makan, mengunggah foto, memberi nilai, dan melaporkan konten bermasalah.

- **Tampilan:** situs statis di GitHub Pages (`index.html`, `config.js`, `mapdata/`).
- **Data, foto, login:** [Supabase](https://supabase.com) (paket gratis cukup untuk mulai).
- **Data peta:** © [OpenStreetMap contributors](https://www.openstreetmap.org/copyright) (ODbL), sudah disederhanakan di `mapdata/`.

## Fitur

- **Kartu tempat:** foto tempat & menu, rekomendasi menu, jam buka, perkiraan harga, nilai hati, cerita, tips.
- **Akses naik transum:** kontributor bisa menulis rute langkah demi langkah (KRL, MRT, LRT, Transjakarta, JakLingko, angkot, bus, jalan kaki, sepeda). Halte dan stasiun terdekat diusulkan otomatis dari data OpenStreetMap. Kalau rute belum diisi, pengunjung tetap bisa membuka rute transum, jalan kaki, atau sepeda dari Google Maps (dihitung dari lokasi mereka saat itu).
- **Ramah lingkungan (zero waste):** checklist per tempat (boleh bawa wadah/tumbler, piring cuci-ulang, tanpa sedotan plastik, isi ulang air minum, tanpa styrofoam, kemasan ramah lingkungan, porsi bisa diatur, parkir sepeda) yang menjadi skor hijau. Tempat dengan skor 4+ ditandai daun di peta, dan daftar bisa diurutkan dari yang paling hijau. Maskot bebek membagikan tips makan tanpa sampah sekali pakai.
- **Isi lokasi dari HP:** tombol **PAKAI LOKASIKU (GPS)** saat sedang di tempatnya, atau tempel link dari tombol **Bagikan** di aplikasi Google Maps.
- **Peta:** gaya piksel pastel dari data OpenStreetMap, lengkap dengan stasiun KRL/MRT/LRT saat di-zoom.

## Aturan keamanan yang sudah dipasang

| Siapa | Bisa apa |
|---|---|
| Pengunjung tanpa login | Melihat peta, tempat, dan foto |
| Pengguna yang login | Menandai tempat, unggah foto ke foldernya sendiri, melapor |
| Pemilik tempat | Mengedit, memindah pin, menghapus tempatnya sendiri |
| Admin | Mengedit/menghapus tempat siapa pun, membaca laporan |

Batasan lain: maks. 30 tempat baru per orang per hari, foto maks. 5 MB (JPG/PNG/WebP), maks. 15 foto per tempat, titik harus di dalam peta Jakarta/Bandung. Semua dijaga di database (Row Level Security), bukan hanya di tampilan.

## Setup (sekali saja, ±20 menit)

### 1. Buat proyek Supabase
1. Daftar di supabase.com → **New project**. Catat password database-nya di tempat aman.
2. Buka **SQL Editor → New query**, tempel seluruh isi [`supabase/schema.sql`](supabase/schema.sql), lalu **Run**.
   File ini aman dijalankan ulang. Setiap kali `schema.sql` berubah (misalnya ada kolom baru), cukup jalankan lagi; data yang sudah ada tidak hilang.

### 2. Atur login email
1. **Authentication → Sign In / Providers**: pastikan **Email** aktif.
2. **Authentication → URL Configuration**:
   - **Site URL**: `https://<username-github>.github.io/<nama-repo>/`
   - **Redirect URLs**: tambahkan alamat yang sama (dan `http://localhost:8766/` kalau mau mencoba di komputer).
3. **Penting untuk situs publik:** layanan email bawaan Supabase dibatasi ketat (hanya beberapa email per jam) dan ditujukan untuk uji coba. Sebelum dibagikan luas, pasang SMTP sendiri di **Authentication → Emails → SMTP Settings** (misalnya Resend, Brevo, atau SendGrid). Cek batas terbarunya di dokumentasi Supabase karena angkanya bisa berubah.
4. Opsional tapi disarankan: aktifkan **CAPTCHA** (Cloudflare Turnstile / hCaptcha) di **Authentication → Attack Protection** untuk menahan bot. Catatan: ini butuh sedikit tambahan kode di halaman login.

### 3. Sambungkan situs ke Supabase
1. Buka **Project Settings → API Keys** (atau **API**).
2. Salin **Project URL** dan **publishable key** (`sb_publishable_…`) atau **anon public key**.
3. Isi keduanya di [`config.js`](config.js).

> Kunci publishable/anon memang aman dipublikasikan. **Jangan pernah** menaruh `service_role` / secret key di file mana pun di repo ini.

### 4. Publikasikan di GitHub Pages
1. Buat repo baru (public) di GitHub, mis. `peta-kuliner`.
2. Unggah **isi** folder ini (`index.html`, `config.js`, `mapdata/`, `supabase/`, `README.md`) ke akar repo.
3. **Settings → Pages → Build and deployment → Source: Deploy from a branch**, pilih `main` dan folder `/ (root)` → **Save**.
4. Tunggu 1–2 menit, lalu buka `https://<username-github>.github.io/<nama-repo>/`.

### 4b. Pasang fungsi pembaca link Bagikan Google Maps (opsional tapi disarankan)
Tombol **Bagikan → Salin link** di aplikasi Google Maps memberi link pendek (`maps.app.goo.gl/…`) yang tidak memuat koordinat, dan browser tidak bisa membukanya sendiri. Fungsi kecil di Supabase membuka link itu dan mengambil titiknya.

1. Supabase → **Edge Functions → Deploy a new function → Via Editor**.
2. Beri nama persis `resolve-maps-link`, tempel isi [`supabase/functions/resolve-maps-link/index.ts`](supabase/functions/resolve-maps-link/index.ts), lalu **Deploy**.
3. Buka pengaturan fungsinya dan matikan **Verify JWT** (fungsi ini memeriksa login pengguna sendiri; publishable key bukan JWT).
4. Kalau alamat situsmu bukan `harryrosianto.github.io`, ubah daftar `ALLOWED_ORIGINS` di bagian atas file sebelum deploy.

Tanpa fungsi ini, pengguna tetap bisa memakai tombol **PAKAI LOKASIKU (GPS)**, link panjang, atau ketuk di peta.

### 5. Jadikan dirimu admin
Masuk sekali di situs (supaya akunmu terbentuk), lalu jalankan di SQL Editor:

```sql
insert into public.admins (user_id)
select id from auth.users where email = 'email-kamu@contoh.com';
```

Muat ulang situs; di pojok atas akan muncul tanda **ADMIN**.

## Moderasi
- Laporan masuk ke tabel **reports** (Supabase → **Table Editor → reports**). Kolom `place_id` menunjuk ke tempat yang dilaporkan.
- Sebagai admin, buka tempat itu di situs lalu tekan **HAPUS**. Fotonya ikut terhapus.
- Untuk memblokir pengguna: **Authentication → Users → … → Ban user** (atau hapus pengguna; semua tempatnya ikut terhapus).

## Mencoba di komputer
Dari folder ini:

```powershell
python -m http.server 8766
```

Lalu buka `http://localhost:8766/`. Halaman harus dibuka lewat server seperti ini; dibuka langsung sebagai file, data petanya tidak bisa dimuat.

## Catatan
- Semua foto dan nama panggilan bisa dilihat publik. Ingatkan pengguna untuk tidak mengunggah wajah orang lain atau data pribadi.
- Data peta, stasiun, dan halte adalah potongan OpenStreetMap per November 2026; jalan atau halte baru tidak muncul otomatis.
- Jarak ke halte dihitung garis lurus, jadi jarak jalan kaki sebenarnya biasanya sedikit lebih jauh.
- Rute otomatis langsung di dalam situs (tanpa membuka Google Maps) butuh Google Routes API berbayar dengan kunci yang disimpan di server, jadi sengaja tidak dipakai.
