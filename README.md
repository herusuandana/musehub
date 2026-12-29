# MuseHub iOS

Proyek iOS SwiftUI yang dibuat dari nol untuk mengelola slot akun Muse.

Fitur: 10 slot akun, sesi WebView terpisah, Broadcast, Monitor, avatar slot,
serta tab Akun, Monitor, Sesi, dan Pengaturan.

## Build IPA

Build membutuhkan macOS, Xcode, dan Apple Developer signing:

```sh
./build-ipa.sh TEAM_ID com.heru.musehub
```

Atau buka `MuseHub.xcodeproj` di Xcode, pilih signing Anda, lalu gunakan
`Product > Archive > Distribute App`.

IPA tidak dapat dibuat di Linux ini karena tidak ada iOS SDK, Xcode, atau
Apple signing toolchain.
