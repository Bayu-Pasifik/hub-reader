## Hub Reader v3.7.2

### Perbaikan
- Plugin novel yang versi barunya gagal dimuat kini tetap memakai versi lama.
- Plugin yang memanggil `fetchViaWebview` tidak lagi terkena error fungsi (membaca bab lewat halaman browser belum didukung).
- Pembaruan dalam aplikasi dibatalkan bila berkas hash gagal diambil, bukan diteruskan tanpa verifikasi.
- Status sumber novel diperbarui.

### Catatan
- Pasang APK yang sesuai ABI HP (arm64-v8a untuk kebanyakan HP).
- APK universal hanya untuk pemasangan pertama; tidak bisa menimpa APK per ABI.
- Pasang di atas versi lama hanya bila ditandatangani dengan kunci yang sama.
