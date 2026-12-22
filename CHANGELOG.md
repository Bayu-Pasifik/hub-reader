# Changelog

Semua perubahan penting pada Hub Reader dicatat di sini. Format mengikuti
[Keep a Changelog](https://keepachangelog.com/id-ID/1.1.0/) dan versi mengikuti
[Semantic Versioning](https://semver.org/lang/id/). Catatan lengkap tiap rilis ada di
[halaman Releases](https://github.com/Bayu-Pasifik/hub-reader/releases).

## [Belum dirilis]

## [3.7.3] - 2026-12-22

### Diperbaiki
- Cookie yang dikirim saat redirect kini tersimpan, sehingga login plugin novel (mis. link email WTR-LAB) bekerja.
- Bab WTR-LAB gagal dibuka dengan pesan "Failed to find Encryption Key".

## [3.7.2] - 2026-12-20

### Ditambahkan
- Cek mingguan: fungsi modul plugin yang belum disediakan, branch plugin baru, dan build dengan Flutter stable terbaru.

### Diperbaiki
- Plugin versi lama dipertahankan bila versi baru gagal dimuat.
- `fetchViaWebview` disediakan (membalas gagal) untuk plugin yang memanggilnya.
- Pembaruan dalam aplikasi tidak lagi melewati cek hash saat berkas `.sha256` gagal diambil.
- Tombol APK universal di landing page tidak muncul.
- Status sumber novel (`health.json`) diperbarui.

## [3.7.1] - 2026-12-20

### Ditambahkan
- Cek mingguan di CI untuk modul yang dipakai plugin LNReader tetapi belum disediakan runtime.

### Diperbaiki
- Plugin novel yang memakai `@libs/pluginError` (mis. WTR-LAB) gagal dimuat.

## [3.7.0] - 2026-12-05

### Ditambahkan
- Pembaruan dalam aplikasi: unduh APK dengan progres, cek SHA-256 dan tanda tangan, lalu buka pemasang sistem.
- Chip filter aktif di tab Favorit.
- Geser bab untuk tandai sudah/belum dibaca (komik dan novel) dengan Urungkan.
- Target membaca harian di Statistik.
- Mode e-ink (hitam-putih, tanpa animasi dan efek riak).
- Profil baca bernama untuk pengaturan pembaca.
- Urungkan setelah menghapus favorit dari halaman detail.
- Widget layar utama "Pembaruan" (jumlah bab baru).
- Animasi sampul dari tab Favorit ke halaman detail.

### Diubah
- Pembaca komik dan novel dipecah ke berkas yang lebih kecil; migrasi ke `material_ui`; GitHub Actions dinaikkan ke versi Node 24.
- CI menghasilkan berkas `.sha256` untuk tiap APK.

### Diperbaiki
- Aksesibilitas kartu Favorit dan kotak warna pembaca novel.
- Dropdown pengaturan pembaca di font sistem besar.
- Kegagalan cadangan otomatis kini terlihat dan tercatat.
- Progres terakhir pembaca novel tersimpan saat ditutup; pembersihan unduhan setelah baca tidak lagi gagal saat pembaca ditutup.

## [3.6.1] - 2026-12-05

### Diperbaiki
- Pembaca novel: bilah atas dan bawah tersembunyi sepenuhnya di mode layar penuh (sebelumnya sebagian tetap terlihat di ponsel).

## [3.6.0] - 2026-12-05

### Ditambahkan
- Tab Pembaruan sendiri dengan lencana bab baru.
- Bab novel berverifikasi Turnstile bisa dibaca lewat WebView (jendela tetap terbuka, cookie disimpan); WTR-LAB default terjemahan Web.
- Grup "Terakhir dipakai" dan urutan stabil di daftar sumber Komik; daftar sumber default ke bahasa perangkat.
- Pencarian terakhir di pencarian global komik; kerangka daftar saat Novel memuat.

### Diubah (UI/UX)
- Sheet filter Favorit: header tetap dengan Reset filter, bagian berjudul, jarak seragam; toolbar dirampingkan.
- Daftar sumber lebih ringkas; header grup Novel seperti Komik; sumber "Pernah dibuka" tidak diulang.
- Sheet filter jelajah: Reset dan Terapkan dengan jumlah filter; item menu bercentang rata kiri.
- Judul bilah atas lebih tegas; judul detail muncul setelah header tergulir; tombol "Mulai baca" menyingkir saat menggulir.
- Pengaturan dan Cadangan: deskripsi lebih singkat, kartu lebih lega, ikon tampilan jelajah mengikuti pilihan.
- Onboarding, label posisi bab pembaca komik, dan baris penulis detail novel dirapikan.

### Diperbaiki
- Tombol "Coba lagi" menampilkan loading; error Turnstile tampil sebagai pesan jelas; bilah atas pembaca novel muat di ponsel.

## [3.5.0] - 2026-11-21

### Ditambahkan
- Daftar bab di dalam reader komik dan novel untuk pindah bab tanpa keluar (dengan cari, tanda selesai, dan bookmark).
- Pengaturan "Lanjut bab otomatis" di reader komik: tarik/geser melewati akhir bab, atau matikan untuk memakai tombol saja.

### Diubah (UI/UX)
- Reader komik: ikon daftar bab baru di bilah atas.
- Penghitung bab di bilah bawah (komik dan novel) kini tombol yang membuka daftar bab.
- Daftar bab berupa lembar bawah (75% layar) yang menggulir ke bab saat ini; bab saat ini disorot, bab selesai diberi centang dan diredupkan, bab ber-bookmark diberi ikon.
- Kolom cari bab muncul otomatis bila bab lebih dari 12.
- Webtoon: bilah progres di tepi bawah saat menarik melewati akhir bab.
- Mode per halaman: geser melewati halaman terakhir pindah bab; bila dimatikan, kartu "Lanjut ke bab berikutnya" tetap tampil.
- Sakelar "Lanjut bab otomatis" di Pengaturan baca; teks baru tersedia dalam bahasa Indonesia dan Inggris.

### Diperbaiki
- Keyboard tidak lagi muncul sendiri di jelajah komik/novel setelah memilih genre lalu kembali dari detail.
- List sumber komik/novel tidak lagi menampilkan skeleton tanpa akhir bila request menggantung; kini muncul pesan timeout dengan tombol coba lagi.
- Search global komik: request dibatalkan saat layar ditutup atau mencari ulang; sumber yang gagal karena sinyal lemot dicoba ulang otomatis dan bisa diulang per sumber. Search global novel ikut dicoba ulang otomatis dan bisa diulang per plugin.
- Batas waktu situs diperlonggar (koneksi 45 dtk, terima data 90 dtk) agar jaringan lambat tetap mendapat hasil.

## [3.4.1] - 2026-11-20

### Diperbaiki
- Gambar yang gagal dimuat (halaman reader dan sampul) bisa diketuk untuk dicoba lagi, tanpa keluar dari bab.

### Ditambahkan
- Landing page React bertema neo-brutalism di GitHub Pages.

## [3.4.0] - 2026-11-18

### Ditambahkan
- 15 sumber bahasa Inggris: Sacachispa, NexComic, Schale Scans, Myth Toons, Bbato, Inkora, MyMangaList, KaliScans, StreameX, MyAdultComics, HentaiKun, Pornhwa.me, BabeSource, GirlsTop, Gensura.
- Puluhan sumber lain di sesi yang sama (MangaFox, Mangahere, Mangatown, Tapas, Dynasty Scans, dan lainnya).
- Opsi `noReferer` pada `FnSource` untuk situs yang menolak header Referer.

### Diubah
- Ikon aplikasi baru bergaya neo-brutalist.
- `SOURCES_NOT_PORTED.md` diperbarui dengan alasan tiap sumber yang belum di-port.

## [3.3.0] - 2026-11-17

### Ditambahkan
- Mode layar penuh di pembaca komik dan novel.
- 12 template sumber baru; katalog naik dari 517 menjadi 561 sumber.

## [3.2.0] - 2026-11-17

### Ditambahkan
- Lima template baru (YiiMadara, FoolSlide, Monochrome, Bakkin, Guya); katalog 517 sumber.
- Tujuh sumber Inggris tulisan tangan: MangaPill, TCB Scans, MangaKatana, Weeb Central, Flame Comics, Mangafreak, Asura Scans.

### Diperbaiki
- Gambar Monochrome memakai id seri dan id bab di URL, jadi halaman bab tidak lagi 404.

## [3.1.0] - 2026-11-17

### Ditambahkan
- Template MangaHub, Yiimanga, dan MangaBox; katalog 493 sumber.

### Diperbaiki
- Sampul dan halaman di domain CDN lain tidak lagi ditolak 403; cookie Cloudflare dan User-Agent WebView tidak dikirim ke domain lain.

## [3.0.1] - 2026-11-17

### Diperbaiki
- Notifikasi "Ditambahkan ke favorit" dan "Dihapus dari favorit" hilang otomatis.

## [3.0.0] - 2026-11-17

### Diubah
- Favorit, riwayat, posisi baca, dan penanda hapus disimpan di database SQLite (Drift), bukan JSON di pengaturan. Data 2.x dimigrasi otomatis sekali; data lama tidak dihapus.

### Ditambahkan
- Penghapusan favorit ikut tersinkron lewat WebDAV; sinkron otomatis opsional.
- Baris "Lanjutkan membaca" di tab Favorit.
- Tag favorit dan filter status tracker.
- Catatan pada sorotan novel.

### Diperbaiki
- Layar Cadangan tidak lagi menampilkan galat palsu di build debug.

## [2.4.0] - 2026-11-17

### Ditambahkan
- Enam mode tampilan jelajah dan pencarian (Grid, Grid ringkas, Sampul saja, Daftar, Daftar ringkas, Kartu lebar) dengan jumlah kolom yang bisa diatur.

### Diperbaiki
- Jarak dialog, chip, ikon baris, dan label navigasi bawah.

## [2.3.0] - 2026-11-17

### Ditambahkan
- Sinkron progres baca antar perangkat lewat WebDAV.
- Impor cadangan Mihon/Tachiyomi (`.tachibk`).
- Layar Pembaruan: geser untuk menandai dibaca, "Tandai semua dibaca".
- Log error disamarkan sebelum dibagikan.

### Diubah
- Build rilis bertag gagal bila keystore tidak diatur, agar APK tidak pernah ditandatangani debug key.

## [2.2.0] - 2026-11-17

### Ditambahkan
- Manajer unduhan: jeda/lanjutkan, coba lagi yang gagal, ruang terpakai per seri.
- Pengaturan reader per seri mencakup orientasi, efek pindah halaman, dan filter warna.

## [2.1.0] - 2026-11-17

### Ditambahkan
- Filter Favorit "belum mulai dibaca" dan "terhubung tracker"; urutan "Pembaruan terbaru" dan "Sumber A–Z".

## [2.0.2] - 2026-11-17

### Diubah
- Penyempurnaan tema neo-brutalism: ilustrasi layar kosong berwarna, tombol dengan bayangan keras, label halaman dan indikator kecerahan berupa kotak, pilihan warna novel berupa kotak.

## [2.0.1] - 2026-11-16

### Diubah
- Penyempurnaan tema neo-brutalism: baris sumber berupa kotak bergaris, avatar bulat jadi kotak, ilustrasi layar kosong dibungkus kotak, tab aktif berupa blok kuning.

## [2.0.0] - 2026-11-16

### Diubah
- Desain ulang seluruh aplikasi bergaya neo-brutalism: kertas krem, garis hitam tebal, bayangan keras. Mode gelap, hitam murni, aksen, dan Material You tetap berfungsi.

## [1.6.0] - 2026-11-15

### Ditambahkan
- Template ZManga (CrotPedia, Maid Manga, Mangapoi, Shiro Doujin, OreManga).
- Mirror jsDelivr untuk plugin novel dan daftar repo plugin jarak jauh.

## [1.5.0] - 2026-11-15

### Ditambahkan
- Sinkron tracker dua arah.
- Ubah info seri (judul, penulis, deskripsi, sampul kustom).
- Tekan lama halaman: simpan, bagikan, jadikan sampul.
- Kunci orientasi, gestur kecerahan, urutan antrean unduhan, batas cache gambar.
- Laporkan plugin novel rusak (isu GitHub terisi).
- Gestur kembali prediktif Android 13+.

## [1.4.0] - 2026-11-15

### Ditambahkan
- Onboarding, animasi sampul Hero, cari di dalam bab novel, perbaikan aksesibilitas.
- Proxy HTTP, zoom ketuk dua kali, urutan dan filter per kategori, blokir screenshot.
- Laporkan sumber rusak (isu GitHub terisi).

### Diubah
- APK per ABI (±26 MB, sebelumnya 73 MB) dan kode Dart di-obfuscate.

### Keamanan
- Sumber komik tidak memakai HTTP polos ke host publik; cadangan otomatis tidak menulis cookie login tanpa enkripsi; kamus/terjemah meminta persetujuan.

## [1.3.0] - 2026-11-15

### Ditambahkan
- Cadangan WebDAV dan enkripsi cadangan (AES-256-GCM, PBKDF2).
- Unduh hanya lewat Wi-Fi, lokasi unduhan, unduh otomatis bab baru, filter scanlator, ekspor CBZ.
- Log error lokal dan terjemahan English.

### Keamanan
- R8 untuk APK; WebDAV menolak HTTP polos ke host publik.

## [1.2.0] - 2026-11-14

### Ditambahkan
- Klien server OPDS (Komga, Kavita, Calibre-Web).
- Widget layar utama "Lanjut baca", pintasan ikon aplikasi, rekomendasi "Mirip ini".
- Sorot teks dan kamus/terjemah di reader novel, efek pindah halaman, layar tetap menyala.
- Pilihan bahasa antarmuka Indonesia/English.

## [1.1.0] - 2026-11-14

### Ditambahkan
- DNS over HTTPS (opsional), animasi Lottie, cadangan otomatis berkala, hapus otomatis bab terunduh.
- Pengaturan tipografi novel, zona ketuk, mode dua halaman tablet, auto-scroll webtoon.

### Diubah
- Smart update melewati seri tamat atau belum pernah dibaca.

## [1.0.0] - 2026-11-14

### Ditambahkan
- Rilis pertama: sumber komik on-device, plugin novel LNReader, favorit, riwayat, pencarian global.

[Belum dirilis]: https://github.com/Bayu-Pasifik/hub-reader/compare/v3.4.1...HEAD
[3.4.1]: https://github.com/Bayu-Pasifik/hub-reader/compare/v3.4.0...v3.4.1
[3.4.0]: https://github.com/Bayu-Pasifik/hub-reader/compare/v3.3.0...v3.4.0
[3.3.0]: https://github.com/Bayu-Pasifik/hub-reader/compare/v3.2.0...v3.3.0
[3.2.0]: https://github.com/Bayu-Pasifik/hub-reader/compare/v3.1.0...v3.2.0
[3.1.0]: https://github.com/Bayu-Pasifik/hub-reader/compare/v3.0.1...v3.1.0
[3.0.1]: https://github.com/Bayu-Pasifik/hub-reader/compare/v3.0.0...v3.0.1
[3.0.0]: https://github.com/Bayu-Pasifik/hub-reader/compare/v2.4.0...v3.0.0
[2.4.0]: https://github.com/Bayu-Pasifik/hub-reader/compare/v2.3.0...v2.4.0
[2.3.0]: https://github.com/Bayu-Pasifik/hub-reader/compare/v2.2.0...v2.3.0
[2.2.0]: https://github.com/Bayu-Pasifik/hub-reader/compare/v2.1.0...v2.2.0
[2.1.0]: https://github.com/Bayu-Pasifik/hub-reader/compare/v2.0.2...v2.1.0
[2.0.2]: https://github.com/Bayu-Pasifik/hub-reader/compare/v2.0.1...v2.0.2
[2.0.1]: https://github.com/Bayu-Pasifik/hub-reader/compare/v2.0.0...v2.0.1
[2.0.0]: https://github.com/Bayu-Pasifik/hub-reader/compare/v1.6.0...v2.0.0
[1.6.0]: https://github.com/Bayu-Pasifik/hub-reader/compare/v1.5.0...v1.6.0
[1.5.0]: https://github.com/Bayu-Pasifik/hub-reader/compare/v1.4.0...v1.5.0
[1.4.0]: https://github.com/Bayu-Pasifik/hub-reader/compare/v1.3.0...v1.4.0
[1.3.0]: https://github.com/Bayu-Pasifik/hub-reader/compare/v1.2.0...v1.3.0
[1.2.0]: https://github.com/Bayu-Pasifik/hub-reader/compare/v1.1.0...v1.2.0
[1.1.0]: https://github.com/Bayu-Pasifik/hub-reader/compare/v1.0.0...v1.1.0
[1.0.0]: https://github.com/Bayu-Pasifik/hub-reader/releases/tag/v1.0.0
