# MuseHub iOS

Proyek iOS SwiftUI yang dibuat dari nol untuk mengelola slot akun Muse.

Khusus muse.ai: 10 profil terpisah, dua bahasa dan enam warna aksen. Sesi lain dapat dipertahankan saat berpindah profil. iOS tetap dapat menangguhkan aplikasi. Indikator memuat menunjukkan aktivitas halaman, bukan status server.

Di Pengaturan > Jaringan dan kunci, pilih proxy HTTP CONNECT bersama atau per profil. Tutup dan buka ulang sesi setelah menyimpan. Aktifkan TLS bila proxy mendukungnya. Kata sandi proxy dan kunci API disimpan di Keychain perangkat; bank kunci tidak otomatis mengirim kunci. Cek IP menghubungi api64.ipify.org atas permintaan dengan konfigurasi proxy profil, tanpa cookie akun. Proxy ini bukan VPN sistem.

Unduh pembaruan melalui tautan di Pengaturan dengan akun GitHub yang memiliki akses repo. Penandatanganan dan instalasi tetap dilakukan sendiri. Gunakan identitas signing dan bundle ID yang sama untuk mempertahankan akses ke data lama.

## Build IPA

GitHub Actions membangun `MuseHub-unsigned.ipa` untuk iPhone iOS 17+. Ekstrak ZIP artefak dan tanda tangani IPA sebelum memasang. Untuk build bertanda tangan di Mac, gunakan Xcode 26 atau lebih baru dan akun Apple dengan profil pengembangan:

```sh
./build-ipa.sh TEAM_ID com.heru.musehub
```

Atau buka `MuseHub.xcodeproj` di Xcode, pilih signing Anda, lalu gunakan
`Product > Archive > Distribute App`.

Monitor menghitung pembukaan profil lokal, bukan kuota server. Broadcast mencoba menekan tombol kirim pada formulir chat Muse yang dikenali di semua sesi terbuka setelah konfirmasi. Periksa hasil di setiap akun. Menutup sesi tidak menghapus cookie.
