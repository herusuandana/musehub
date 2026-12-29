# MuseHub iOS

Kelola akun muse.ai sebanyak yang diperlukan di iPhone (iOS 17 atau lebih baru).

- Tekan Tambah akun Muse, masuk di Muse, beri nama akun, konfirmasi login, lalu simpan.
- Pilih akun lain lewat menu Sesi atau kembali ke Daftar akun. Setiap akun punya penyimpanan web sendiri.
- Tutup sesi melepas halaman tanpa menghapus cookie. Untuk keluar dari akun, logout di Muse.
- Geser akun untuk mengarsipkannya. Pilih akun di arsip untuk memeriksa login dan memulihkannya.

Versi ini tidak menerapkan pengaturan proxy lama. Koneksi mengikuti jaringan perangkat.

Buka `MuseHub.xcodeproj` di Xcode untuk menjalankan aplikasi. Untuk ekspor IPA development di Mac, jalankan `./build-ipa.sh TEAM_ID`. Pertahankan identitas aplikasi saat memperbarui agar data lokal tetap tersedia.

Uji profil: `swiftc MuseHub/Profiles.swift Checks/main.swift -o /tmp/check-profiles && /tmp/check-profiles`.
