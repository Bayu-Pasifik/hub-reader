## Hub Reader v3.6.0

### Baru
- Pembaruan jadi tab sendiri di bilah bawah, lengkap dengan lencana jumlah bab baru.
- Bab novel yang dijaga verifikasi Turnstile bisa dibaca lewat WebView: jendela tetap terbuka untuk mengambil beberapa bab, tab Web dipilih otomatis, dan cookie verifikasi disimpan supaya bab berikutnya lolos. WTR-LAB kini memakai terjemahan Web secara default.
- Daftar sumber Komik punya grup "Terakhir dipakai" dan urutan yang stabil, tidak bergeser saat sumber dibuka.
- Daftar sumber Komik dan Novel mengikuti bahasa perangkat secara default; pilihan "Semua" tetap tersimpan.
- Pencarian global komik menyimpan pencarian terakhir sebagai jalan pintas, dan kolom kosong kembali ke keadaan awal.
- Tab Novel menampilkan kerangka daftar saat memuat.

### Perubahan tampilan dan pengalaman pakai (UI/UX)
- Favorit: sheet filter punya header tetap dengan "Reset filter" dan jumlah filter aktif, bagian berjudul (Mode tampilan, Jenis, Status, Tracker, Tag, Urutkan), serta jarak seragam. Toolbar dirampingkan; aksi acak dan riwayat pindah ke menu.
- Daftar sumber: baris datar yang lebih ringkas, domain tidak lagi terpotong, label hanya muncul bila ada masalah, tombol sematkan tanpa bingkai tebal, dan header grup Novel berupa pita berlatar penuh seperti Komik. Sumber "Pernah dibuka" tidak diulang di grup bahasa.
- Sheet filter jelajah punya Reset yang nonaktif saat kosong dan tombol Terapkan lebar dengan jumlah filter.
- Item menu bercentang rata kiri seperti item lain, centang di kanan.
- Judul bilah atas lebih besar dan tegas. Judul detail komik dan novel baru muncul setelah header tergulir. Tombol "Mulai baca" menyingkir saat daftar bab digulir turun.
- Pembaca komik: posisi bab jelas ("Bab 182/182" dengan ikon daftar).
- Pengaturan: deskripsi dipersingkat, ikon "Tampilan jelajah" mengikuti pilihan grid atau daftar. Cadangan lebih lega dan ringkas, kartu Impor Mihon punya ruang, dan centang animasi sukses terlihat jelas.
- Onboarding: isi di tengah layar, tombol Lanjut selebar layar dengan indikator halaman.
- Baris chip bahasa memudar di tepi kanan sebagai petunjuk bisa digeser. Ikon tab Komik memakai koleksi buku.
- Baris penulis di detail novel dirapikan jadi satu baris.
- Semua teks baru tersedia dalam bahasa Indonesia dan Inggris. Diperiksa di mode gelap, font 1,6×, dan landscape.

### Perbaikan
- Tombol "Coba lagi" di layar error menampilkan loading, tidak lagi terlihat membeku.
- Error Turnstile di bab novel tampil sebagai pesan yang jelas, bukan error mentah.
- Bilah atas pembaca novel muat di ponsel.

### Catatan
- Pasang APK yang sesuai ABI HP (arm64-v8a untuk kebanyakan HP).
- Pasang di atas versi lama hanya bila ditandatangani dengan kunci yang sama.
