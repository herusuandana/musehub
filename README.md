# MuseHub iOS

Proyek iOS SwiftUI yang dibuat dari nol untuk mengelola slot akun Muse.

Khusus muse.ai: hingga 10 profil terpisah. Tambahkan akun setelah login atau pilih Pulihkan sesi lama. Buka profil agen di Muse lalu pilih Sesi > … > Sinkronkan profil agen. Untuk saldo terakhir, buka Usage di Muse lalu pilih Baca kuota Muse. Pembacaan bergantung pada tampilan situs. Jumlah pembukaan profil bukan saldo token.

## Tim otonom

Aktifkan Pertahankan sesi lain. Buka satu chat proyek per akun. Di Ruang > Tim otonom, pilih koordinator dan matikan peserta yang tidak perlu. Sesi terbuka ikut otomatis; keahlian bersifat opsional. Jika koordinator tidak aktif, profil aktif pertama memimpin. Tugas tertunda dibagi merata menurut jumlah tugas di antara anggota selain koordinator. Ketuk tugas untuk mengunci pekerjaan berjalan atau menandainya selesai. Perubahan tim berlaku untuk diskusi berikutnya, bukan untuk pesan yang sudah terkirim.

Tekan Mulai diskusi setelah memeriksa peserta. Koordinator membuka diskusi dan merangkum di akhir. Balasan dibagikan ke peserta dan 100 catatan terakhir disimpan di perangkat. Jangan gunakan chat berisi rahasia.

Biarkan layar tim terbuka. Hentikan mencegah giliran selanjutnya, bukan membatalkan pesan yang sudah dikirim. Batas 1–3 putaran ditambah satu rangkuman adalah batas jumlah pesan, bukan biaya token. Jika formulir atau penanda akhir balasan tidak dikenali, periksa chat sebelum memulai lagi. Gunakan Relay manual bila perlu.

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
