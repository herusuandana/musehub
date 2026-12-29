# MuseHub iOS

Proyek iOS SwiftUI yang dibuat dari nol untuk mengelola slot akun Muse.

Fitur: 10 slot akun, sesi WebView terpisah, Broadcast, Monitor, avatar slot,
serta tab Akun, Monitor, Sesi, dan Pengaturan.

## Build IPA

GitHub Actions membangun `MuseHub-unsigned.ipa` untuk iPhone iOS 17+. Ekstrak ZIP artefak dan tanda tangani IPA sebelum memasang. Untuk build bertanda tangan di Mac, gunakan Xcode 26 atau lebih baru dan akun Apple dengan profil pengembangan:

```sh
./build-ipa.sh TEAM_ID com.heru.musehub
```

Atau buka `MuseHub.xcodeproj` di Xcode, pilih signing Anda, lalu gunakan
`Product > Archive > Distribute App`.

Monitor menghitung pembukaan profil lokal, bukan kuota server. Broadcast mencoba menekan tombol kirim pada formulir chat Muse yang dikenali di semua sesi terbuka setelah konfirmasi. Periksa hasil di setiap akun. Menutup sesi tidak menghapus cookie.
