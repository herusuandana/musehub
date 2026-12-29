<p align="center">
  <img src="MuseHub/Assets.xcassets/AppIcon.appiconset/AppIcon.png" width="108" alt="Ikon MuseHub">
</p>

<h1 align="center">MuseHub untuk iPhone</h1>

<p align="center">Pindah akun <a href="https://muse.ai/">Muse</a> tanpa keluar dari akun lain.<br>Setiap profil punya sesi login sendiri, tanpa batas jumlah profil dari aplikasi.</p>

<p align="center">
  <strong><a href="https://github.com/herusuandana/musehub/releases/download/v1.6.0/MuseHub-unsigned.ipa">Unduh IPA unsigned · v1.6.0</a></strong> ·
  <a href="https://github.com/herusuandana/musehub/releases">Semua rilis</a> ·
  <a href="#build-dari-kode-sumber">Build dari kode sumber</a>
</p>

## Mulai di iPhone

MuseHub memerlukan **iOS 17 atau lebih baru**. IPA di atas belum ditandatangani (*unsigned*). Tanda tangani dengan sertifikat Apple Anda sebelum memasangnya di iPhone. Jika menggunakan Mac, Anda juga bisa menjalankan aplikasi langsung dari Xcode.

1. Ketuk **Tambah akun Muse** dan masuk di halaman Muse.
2. Beri nama yang mudah dikenali, misalnya `Pribadi`. Centang **Saya sudah masuk ke akun ini**, lalu ketuk **Simpan**.
3. Ulangi untuk akun kedua, misalnya `Kerja`. Buka menu **Sesi** (•••) dan pilih `Pribadi` untuk kembali ke akun pertama.

## Kelola sesi

| Tujuan | Tindakan | Hasil |
| --- | --- | --- |
| Beralih akun | Pilih nama akun di menu **Sesi** | Halaman akun sebelumnya tetap terbuka. |
| Menutup halaman | Pilih **Sesi → Tutup sesi** | Halaman ditutup tanpa menghapus cookie login. |
| Menyembunyikan akun | Geser akun di **Daftar akun**, lalu pilih **Arsipkan** | Profil pindah ke **Sesi yang diarsipkan**. |
| Memulihkan akun | Pilih profil di arsip, periksa login, lalu simpan | Profil kembali ke daftar dengan identitas sesi yang sama. |
| Keluar dari akun | Gunakan **Logout** di situs Muse | Anda keluar dari akun tersebut di Muse. |

MuseHub menyimpan nama dan identitas profil di perangkat. Setiap profil memakai penyimpanan web terpisah, sehingga cookie login tidak bercampur. Muse tetap dapat meminta Anda masuk kembali jika sesi kedaluwarsa.

Jumlah profil tidak dibatasi aplikasi, tetapi setiap halaman yang terbuka memakai memori iPhone. Jika aplikasi terasa lambat, tutup halaman yang sedang tidak digunakan. Koneksi mengikuti jaringan perangkat; pengaturan proxy dari versi lama tidak diterapkan.

## Build dari kode sumber

Buka `MuseHub.xcodeproj` di Xcode pada Mac, pilih target **MuseHub** dan tim penandatanganan, lalu jalankan di iPhone. Saat memperbarui instalasi yang sudah ada, pertahankan tim dan *bundle ID* agar aplikasi tetap bisa mengakses data lokalnya.

Untuk mengekspor IPA *development* yang sudah ditandatangani, ganti `TEAM_ID` dengan ID tim Apple Anda:

```sh
sh build-ipa.sh TEAM_ID
```

Hasil ekspor ada di `build/export/`. Untuk membuat IPA **unsigned** seperti berkas rilis, lihat langkah **Build IPA** di [workflow iPhone](.github/workflows/iphone.yml).

### Uji penyimpanan profil

Jalankan dari folder utama proyek untuk memeriksa migrasi profil lama, pemulihan lebih dari sepuluh akun, dan penolakan ID sesi duplikat:

```sh
swiftc MuseHub/Profiles.swift Checks/main.swift -o /tmp/check-profiles
/tmp/check-profiles
```
