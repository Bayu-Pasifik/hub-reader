import { useEffect, useState } from 'react'
import {
  Archive,
  BookOpen,
  ChevronsRight,
  Download,
  Languages,
  List,
  Palette,
  RefreshCw,
  Search,
  ShieldCheck,
  WifiOff,
  Github,
  Globe,
  Heart,
  History,
  Layers,
  Link as LinkIcon,
  Lock,
  Maximize,
  Menu,
  Smartphone,
  Sliders,
  Target,
  X,
} from 'lucide-react'
import { Button } from './components/ui/button'
import { Card } from './components/ui/card'
import { Badge } from './components/ui/badge'
import { Marquee } from './components/ui/marquee'
import { Accordion } from './components/ui/accordion'

const REPO = 'https://github.com/Bayu-Pasifik/hub-reader'
const RELEASE = `${REPO}/releases/latest`
const ICON = `${import.meta.env.BASE_URL}icon.png`
const API = 'https://api.github.com/repos/Bayu-Pasifik/hub-reader/releases/latest'
const shot = (name) => `${import.meta.env.BASE_URL}shots/${name}`

const screens = [
  { src: 'sumber.png', title: 'Pilih sumber', text: 'Ratusan sumber, difilter per bahasa.' },
  { src: 'sumber-gelap.png', title: 'Tema gelap', text: 'Nyaman di mata, hemat baterai.' },
  { src: 'pengaturan.png', title: 'Pengaturan', text: 'Tema, warna aksen, dan tata letak jelajah.' },
  { src: 'pengaturan-gelap.png', title: 'Kunci & privasi', text: 'Kunci aplikasi dan blokir tangkapan layar.' },
]

/** Rilis terbaru dari GitHub: tautan APK langsung. Gagal = tombol ke halaman rilis. */
function useLatestRelease() {
  const [release, setRelease] = useState(null)
  useEffect(() => {
    const ctrl = new AbortController()
    fetch(API, { signal: ctrl.signal })
      .then((r) => (r.ok ? r.json() : Promise.reject(r.status)))
      .then((data) => {
        const apks = (data.assets ?? []).filter((a) => a.name.endsWith('.apk'))
        const find = (re) => apks.find((a) => re.test(a.name))?.browser_download_url
        setRelease({
          tag: data.tag_name,
          arm64: find(/arm64-v8a/),
          universal: find(/^hub-reader-[\d.]+\.apk$/),
        })
      })
      .catch(() => {})
    return () => ctrl.abort()
  }, [])
  return release
}

const features = [
  {
    icon: Layers,
    tone: 'sun',
    title: '560+ sumber komik',
    text: 'Madara, MangaThemesia, Keyoapp, dan puluhan template lain. Katalog diperbarui dari repo tiap 12 jam, tanpa update APK.',
  },
  {
    icon: BookOpen,
    tone: 'mint',
    title: 'Novel via plugin',
    text: 'Plugin LNReader jalan di perangkat. Baca novel web, impor EPUB lokal, dan ekspor ke EPUB.',
  },
  {
    icon: Smartphone,
    tone: 'pink',
    title: 'Tanpa server',
    text: 'Konten diambil langsung dari situs sumbernya di HP kamu. Tidak ada akun, tidak ada server perantara.',
  },
  {
    icon: Heart,
    tone: 'white',
    title: 'Favorit & riwayat',
    text: 'Simpan seri kesukaan, lanjut dari bab terakhir. Favorit lama ikut pindah saat situs ganti domain.',
  },
  {
    icon: LinkIcon,
    tone: 'sun',
    title: 'Sinkron tracker',
    text: 'Terhubung ke AniList, MyAnimeList, Kitsu, dan MangaUpdates untuk mencatat progres bacaanmu.',
  },
  {
    icon: Maximize,
    tone: 'mint',
    title: 'Pembaca layar penuh',
    text: 'Mode layar penuh untuk komik dan novel. Fokus ke halaman, bukan ke bilah menu.',
  },
  {
    icon: Archive,
    tone: 'pink',
    title: 'Unduhan & cadangan',
    text: 'Unduh bab untuk dibaca offline, lalu cadangkan dan pulihkan datamu kapan saja.',
  },
  {
    icon: Lock,
    tone: 'white',
    title: 'Kunci aplikasi',
    text: 'Amankan perpustakaanmu dengan kunci. Sumber 18+ disembunyikan secara default.',
  },
  {
    icon: List,
    tone: 'sun',
    title: 'Daftar bab di reader',
    text: 'Pindah bab tanpa keluar. Ada kolom cari, tanda bab selesai, dan ikon bookmark.',
  },
  {
    icon: ChevronsRight,
    tone: 'mint',
    title: 'Lanjut bab otomatis',
    text: 'Tarik atau geser melewati akhir bab untuk lanjut. Bisa dimatikan bila lebih suka tombol.',
  },
  {
    icon: Palette,
    tone: 'pink',
    title: 'Tema & warna aksen',
    text: 'Terang, gelap, atau ikut sistem. Pilih warna aksen dan tata letak jelajah sesukamu.',
  },
  {
    icon: Search,
    tone: 'white',
    title: 'Cari & genre',
    text: 'Cari judul per sumber, ketuk genre untuk menjelajah, dan sematkan sumber favorit di atas.',
  },
  {
    icon: RefreshCw,
    tone: 'sun',
    title: 'Coba ulang gambar',
    text: 'Gambar gagal dimuat? Ketuk untuk mencoba lagi tanpa keluar dari bab.',
  },
  {
    icon: Languages,
    tone: 'mint',
    title: 'Dua bahasa antarmuka',
    text: 'Antarmuka tersedia dalam bahasa Indonesia dan Inggris. Sumber komik mencakup 16 bahasa.',
  },
  {
    icon: Download,
    tone: 'pink',
    title: 'Pembaruan dalam aplikasi',
    text: 'Unduh versi baru langsung dari aplikasi, lengkap dengan progres serta cek SHA-256 dan tanda tangan sebelum dipasang.',
  },
  {
    icon: Sliders,
    tone: 'white',
    title: 'Profil baca',
    text: 'Simpan kumpulan pengaturan pembaca dengan nama, lalu terapkan ke seri mana pun. Ada juga mode e-ink hitam-putih.',
  },
  {
    icon: Target,
    tone: 'sun',
    title: 'Target membaca harian',
    text: 'Atur target menit per hari dan pantau kemajuannya di Statistik. Geser bab untuk tandai sudah atau belum dibaca.',
  },
  {
    icon: Smartphone,
    tone: 'mint',
    title: 'Widget layar utama',
    text: 'Widget Lanjut baca dan widget Pembaruan yang menampilkan jumlah bab baru dari favoritmu.',
  },
  {
    icon: ShieldCheck,
    tone: 'pink',
    title: 'Privasi terjaga',
    text: 'Blokir tangkapan layar dan kunci aplikasi. Data bacaanmu tersimpan di perangkat.',
  },
  {
    icon: WifiOff,
    tone: 'white',
    title: 'Baca offline',
    text: 'Bab yang sudah diunduh tetap bisa dibaca tanpa internet, cocok untuk perjalanan.',
  },
]

const readerModes = [
  {
    tag: 'Webtoon',
    tone: 'bg-pink',
    text: 'Gulir vertikal tanpa putus. Tarik melewati akhir bab dan bilah progres menandai kapan pindah bab.',
  },
  {
    tag: 'Per halaman',
    tone: 'bg-mint',
    text: 'Geser kiri atau kanan seperti buku. Geser melewati halaman terakhir langsung masuk bab berikutnya.',
  },
  {
    tag: 'Novel',
    tone: 'bg-sun',
    text: 'Teks nyaman dibaca dengan layar penuh, daftar bab, dan ekspor ke EPUB.',
  },
]

const howItWorks = [
  { title: 'Katalog sumber', text: 'Daftar sumber diambil dari repo dan diperbarui tiap 12 jam. Sumber baru muncul tanpa update APK.' },
  { title: 'Langsung dari situs', text: 'HP kamu meminta halaman ke situs sumber, lalu aplikasi merapikannya jadi daftar judul dan bab.' },
  { title: 'Disimpan lokal', text: 'Favorit, riwayat, unduhan, dan pengaturan tersimpan di perangkat. Cadangkan kapan saja.' },
]

const updates = [
  { v: '3.7.3', d: '22 Des 2026', text: 'Bab WTR-LAB bisa dibuka lagi, dan login sumber novel lewat link email kini tersimpan.' },
  { v: '3.7.2', d: '20 Des 2026', text: 'Plugin novel lama dipertahankan bila pembaruannya rusak, dan verifikasi pembaruan aplikasi lebih ketat.' },
  { v: '3.7.1', d: '20 Des 2026', text: 'Sumber novel seperti WTR-LAB yang gagal dimuat kini berjalan lagi.' },
  { v: '3.7.0', d: '5 Des 2026', text: 'Pembaruan dalam aplikasi, profil baca, mode e-ink, target membaca harian, widget Pembaruan, dan geser bab untuk tandai dibaca.' },
  { v: '3.6.1', d: '5 Des 2026', text: 'Bilah pembaca novel kini benar-benar hilang di mode layar penuh.' },
  { v: '3.6.0', d: '5 Des 2026', text: 'Tab Pembaruan dengan lencana, bab Turnstile lewat WebView, dan penyegaran filter serta daftar sumber.' },
  { v: '3.5.0', d: '21 Nov 2026', text: 'Daftar bab di reader, lanjut bab otomatis, dan penyegaran UI/UX reader.' },
  { v: '3.4.1', d: '20 Nov 2026', text: 'Gambar gagal bisa diketuk untuk dicoba lagi. Landing page hadir.' },
  { v: '3.4.0', d: '18 Nov 2026', text: '15 sumber Inggris baru, puluhan sumber lain, dan ikon aplikasi baru.' },
  { v: '3.3.0', d: '17 Nov 2026', text: 'Mode layar penuh dan katalog naik jadi 561 sumber.' },
]

const steps = [
  { n: '01', title: 'Unduh APK', text: 'Buka halaman rilis, pilih APK sesuai ABI HP. Kebanyakan HP memakai arm64-v8a.' },
  { n: '02', title: 'Pasang', text: 'Izinkan pemasangan dari browser, lalu ketuk file APK yang sudah diunduh.' },
  { n: '03', title: 'Baca', text: 'Pilih sumber di tab Komik atau Novel, cari judul, dan mulai membaca.' },
]

const faqs = [
  {
    q: 'Apakah Hub Reader gratis?',
    a: 'Ya. Aplikasi ini gratis dan kode sumbernya terbuka di GitHub.',
  },
  {
    q: 'Apakah tersedia untuk iPhone?',
    a: 'Belum. Hub Reader dibuat dengan Flutter dan saat ini dirilis sebagai APK Android.',
  },
  {
    q: 'APK mana yang harus kuunduh?',
    a: 'Untuk kebanyakan HP, pilih arm64-v8a. HP lama 32-bit memakai armeabi-v7a. Bingung? Pakai APK universal, tetapi hanya untuk pemasangan pertama: HP yang sudah memakai APK arm64-v8a atau armeabi-v7a menolaknya karena dianggap versi lebih lama, jadi perbarui dengan APK jenis yang sama.',
  },
  {
    q: 'Kenapa ada sumber yang gagal dimuat?',
    a: 'Aplikasi membaca situs sumbernya langsung. Situs bisa mati, pindah domain, atau minta verifikasi Cloudflare (ketuk Buka di WebView). Sumber rusak bisa dilaporkan dari layar errornya.',
  },
  {
    q: 'Apakah ada konten 18+?',
    a: 'Sumber 18+ disembunyikan secara default. Aktifkan sendiri lewat Pengaturan, Sumber, Tampilkan sumber NSFW.',
  },
  {
    q: 'Apakah Hub Reader menyimpan data saya?',
    a: 'Tidak ada akun dan tidak ada server milik Hub Reader. Favorit, riwayat, dan pengaturan hanya ada di HP kamu. Cadangkan sendiri lewat fitur cadangan.',
  },
  {
    q: 'Bisa baca tanpa internet?',
    a: 'Bisa. Unduh bab terlebih dulu, lalu baca kapan saja tanpa koneksi.',
  },
  {
    q: 'Bagaimana cara memperbarui aplikasi?',
    a: 'Unduh APK terbaru dari halaman rilis dan pasang di atas versi lama. Data kamu tetap aman. Katalog sumber sendiri diperbarui otomatis tanpa APK baru.',
  },
  {
    q: 'Bisa mengimpor novel sendiri?',
    a: 'Bisa. Impor file EPUB lokal ke perpustakaan, dan ekspor novel web ke EPUB untuk dibaca di aplikasi lain.',
  },
  {
    q: 'Bagaimana melaporkan sumber yang rusak atau meminta fitur?',
    a: 'Buka Issues di GitHub, atau ketuk laporkan dari layar error sumber. Setiap laporan membantu menjaga katalog tetap hidup.',
  },
]

const marqueeItems = ['Komik', 'Novel', 'Madara', 'MangaThemesia', 'Keyoapp', 'EPUB', 'AniList', 'MyAnimeList', 'Kitsu', 'Offline']

const navLinks = [
  ['#tampilan', 'Tampilan'],
  ['#fitur', 'Fitur'],
  ['#reader', 'Pembaca'],
  ['#cara', 'Cara pasang'],
  ['#faq', 'FAQ'],
]

function Nav() {
  const [open, setOpen] = useState(false)
  return (
    <header className="sticky top-0 z-50 border-b-[3px] border-ink bg-paper/95 backdrop-blur">
      <div className="mx-auto flex h-16 max-w-6xl items-center justify-between gap-2 px-4">
        <a href="#top" className="flex items-center gap-2 text-lg font-bold sm:gap-3 sm:text-xl">
          <img src={ICON} alt="" className="size-8 rounded-md border-[3px] border-ink sm:size-9" />
          Hub Reader
        </a>
        <div className="flex items-center gap-2 md:hidden">
          <Button href={RELEASE} size="sm">
            <Download className="size-4" strokeWidth={3} /> Unduh
          </Button>
          <button
            aria-label="Menu"
            aria-expanded={open}
            onClick={() => setOpen(!open)}
            className="grid size-10 place-items-center rounded-md border-[3px] border-ink bg-white shadow-brutal active:translate-x-[3px] active:translate-y-[3px] active:shadow-none"
          >
            {open ? <X className="size-5" strokeWidth={3} /> : <Menu className="size-5" strokeWidth={3} />}
          </button>
        </div>
        <nav className="hidden items-center gap-6 font-bold md:flex">
          {navLinks.map(([href, label]) => (
            <a key={href} href={href} className="hover:underline decoration-4 underline-offset-4">{label}</a>
          ))}
        </nav>
        <Button href={RELEASE} size="sm" className="hidden md:inline-flex">
          <Download className="size-4" strokeWidth={3} /> Unduh
        </Button>
      </div>
      {open && (
        <nav className="border-t-[3px] border-ink bg-paper px-4 py-3 md:hidden">
          {navLinks.map(([href, label]) => (
            <a
              key={href}
              href={href}
              onClick={() => setOpen(false)}
              className="block border-b-2 border-ink/20 py-3 text-lg font-bold last:border-b-0"
            >
              {label}
            </a>
          ))}
        </nav>
      )}
    </header>
  )
}

function PhoneMock() {
  return (
    <div className="relative mx-auto w-64 animate-float sm:w-72">
      <div className="rounded-[2rem] border-[4px] border-ink bg-white p-3 shadow-brutal-lg">
        <div className="mx-auto mb-3 h-2 w-16 rounded-full bg-ink" />
        <div className="space-y-3">
          <div className="flex items-center justify-between rounded-md border-[3px] border-ink bg-sun px-3 py-2 font-bold">
            <span>Komik</span>
            <Globe className="size-4" strokeWidth={3} />
          </div>
          <div className="grid grid-cols-2 gap-3">
            {['bg-pink', 'bg-mint', 'bg-sun', 'bg-paper'].map((c, i) => (
              <div key={i} className="space-y-1">
                <div className={`aspect-[3/4] rounded-md border-[3px] border-ink ${c}`} />
                <div className="h-2 w-4/5 rounded bg-ink" />
                <div className="h-2 w-2/5 rounded bg-ink/40" />
              </div>
            ))}
          </div>
          <div className="flex justify-around rounded-md border-[3px] border-ink bg-paper py-2">
            <BookOpen className="size-5" strokeWidth={3} />
            <Heart className="size-5" strokeWidth={3} />
            <History className="size-5" strokeWidth={3} />
          </div>
        </div>
      </div>
      <Badge tone="pink" className="absolute -right-3 -top-4 rotate-6 shadow-brutal">Neo-brutal</Badge>
      <Badge tone="mint" className="absolute -bottom-4 -left-3 -rotate-6 shadow-brutal">560+ sumber</Badge>
    </div>
  )
}

function Hero() {
  return (
    <section id="top" className="mx-auto grid max-w-6xl items-center gap-14 px-4 py-10 md:grid-cols-2 md:gap-12 md:py-24">
      <div>
        <Badge tone="sun" className="mb-6 shadow-brutal">Android · Flutter · Open source</Badge>
        <h1 className="text-4xl font-bold leading-[1.1] tracking-tight min-[400px]:text-5xl sm:text-6xl lg:text-7xl">
          Baca komik &amp; novel,{' '}
          <span className="inline-block -rotate-1 border-[3px] border-ink bg-sun px-2 shadow-brutal">satu aplikasi.</span>
        </h1>
        <p className="mt-6 max-w-xl text-lg leading-relaxed sm:text-xl">
          Hub Reader bergaya Aniyomi/Mihon. Ambil konten langsung dari situs sumbernya di HP, tanpa server dan tanpa akun.
        </p>
        <div className="mt-8 flex flex-wrap gap-4 [&>a]:flex-1 sm:[&>a]:flex-none">
          <Button href={RELEASE} size="lg">
            <Download className="size-5" strokeWidth={3} /> Unduh APK
          </Button>
          <Button href={REPO} size="lg" variant="outline">
            <Github className="size-5" strokeWidth={3} /> GitHub
          </Button>
        </div>
      </div>
      <PhoneMock />
    </section>
  )
}

function Stats() {
  const stats = [
    { v: '560+', l: 'Sumber komik', tone: 'bg-pink' },
    { v: '16', l: 'Bahasa', tone: 'bg-mint' },
    { v: '4', l: 'Tracker', tone: 'bg-sun' },
    { v: '0', l: 'Server', tone: 'bg-white' },
  ]
  return (
    <section className="mx-auto max-w-6xl px-4 pb-14 sm:pb-20">
      <div className="grid grid-cols-2 gap-4 sm:gap-5 md:grid-cols-4">
        {stats.map((s) => (
          <div key={s.l} className={`rounded-lg border-[3px] border-ink p-4 text-center shadow-brutal sm:p-5 ${s.tone}`}>
            <div className="text-3xl font-bold sm:text-5xl">{s.v}</div>
            <div className="mt-1 font-mono text-xs font-bold uppercase sm:text-sm">{s.l}</div>
          </div>
        ))}
      </div>
    </section>
  )
}

function Screens() {
  return (
    <section id="tampilan" className="scroll-mt-20 py-20">
      <div className="mx-auto max-w-6xl px-4">
        <h2 className="text-3xl font-bold sm:text-5xl">
          Tampilan <span className="bg-sun px-2">asli</span>
        </h2>
        <p className="mt-3 max-w-2xl text-lg">Tangkapan layar langsung dari aplikasi, terang dan gelap.</p>
      </div>
      <ul className="mt-10 flex snap-x snap-mandatory gap-6 overflow-x-auto px-4 pb-8 [&>li:first-child]:ml-auto [&>li:last-child]:mr-auto">
        {screens.map((s) => (
          <li key={s.src} className="w-56 shrink-0 snap-center sm:w-60">
            <div className="rounded-[1.75rem] border-[4px] border-ink bg-ink shadow-brutal">
              <img
                src={shot(s.src)}
                alt={`${s.title}: ${s.text}`}
                width="1080"
                height="2400"
                loading="lazy"
                className="aspect-[9/20] w-full rounded-[1.4rem] object-cover object-top"
              />
            </div>
            <h3 className="mt-4 text-lg font-bold">{s.title}</h3>
            <p className="text-sm leading-snug">{s.text}</p>
          </li>
        ))}
      </ul>
    </section>
  )
}

function Features() {
  return (
    <section id="fitur" className="mx-auto max-w-6xl scroll-mt-20 px-4 py-20">
      <h2 className="text-3xl font-bold sm:text-5xl">
        Fitur <span className="bg-mint px-2">lengkap</span>
      </h2>
      <p className="mt-3 max-w-2xl text-lg">Semua yang kamu butuhkan untuk membaca, tanpa ribet.</p>
      <div className="mt-10 grid gap-6 sm:grid-cols-2 lg:grid-cols-4">
        {features.map(({ icon: Icon, tone, title, text }) => (
          <Card key={title} tone={tone}>
            <div className="mb-4 inline-flex rounded-md border-[3px] border-ink bg-white p-2">
              <Icon className="size-6" strokeWidth={2.5} />
            </div>
            <h3 className="text-xl font-bold">{title}</h3>
            <p className="mt-2 leading-relaxed">{text}</p>
          </Card>
        ))}
      </div>
    </section>
  )
}

function ReaderModes() {
  return (
    <section id="reader" className="scroll-mt-20 border-y-[3px] border-ink bg-white py-20">
      <div className="mx-auto max-w-6xl px-4">
        <h2 className="text-3xl font-bold sm:text-5xl">
          Pembaca yang <span className="bg-pink px-2">nyaman</span>
        </h2>
        <p className="mt-3 max-w-2xl text-lg">Tiga cara membaca, semuanya dengan layar penuh dan daftar bab di dalam reader.</p>
        <div className="mt-10 grid gap-6 md:grid-cols-3">
          {readerModes.map((m) => (
            <div key={m.tag} className={`rounded-lg border-[3px] border-ink p-6 shadow-brutal ${m.tone}`}>
              <Badge tone="white" className="mb-4">{m.tag}</Badge>
              <p className="text-lg leading-relaxed">{m.text}</p>
            </div>
          ))}
        </div>
      </div>
    </section>
  )
}

function HowItWorks() {
  return (
    <section id="cara-kerja" className="mx-auto max-w-6xl scroll-mt-20 px-4 py-20">
      <h2 className="text-3xl font-bold sm:text-5xl">
        Cara <span className="bg-sun px-2">kerjanya</span>
      </h2>
      <p className="mt-3 max-w-2xl text-lg">Tanpa server perantara. Semua terjadi di HP kamu.</p>
      <div className="mt-10 grid gap-6 md:grid-cols-3">
        {howItWorks.map((h, i) => (
          <Card key={h.title} tone="paper">
            <div className="font-mono text-sm font-bold uppercase">Tahap {i + 1}</div>
            <h3 className="mt-1 text-2xl font-bold">{h.title}</h3>
            <p className="mt-2 leading-relaxed">{h.text}</p>
          </Card>
        ))}
      </div>
    </section>
  )
}

function Updates() {
  return (
    <section id="kabar" className="mx-auto max-w-3xl scroll-mt-20 px-4 pb-20">
      <h2 className="mb-8 text-3xl font-bold sm:text-5xl">
        Kabar <span className="bg-mint px-2">terbaru</span>
      </h2>
      <ol className="space-y-4">
        {updates.map((u) => (
          <li key={u.v} className="flex flex-col gap-2 rounded-lg border-[3px] border-ink bg-white p-4 shadow-brutal sm:flex-row sm:gap-4">
            <div className="flex shrink-0 items-center gap-3 sm:block">
              <Badge tone="sun">v{u.v}</Badge>
              <div className="font-mono text-xs font-bold sm:mt-2">{u.d}</div>
            </div>
            <p className="leading-relaxed">{u.text}</p>
          </li>
        ))}
      </ol>
      <Button href={`${REPO}/releases`} variant="outline" className="mt-6">
        Semua catatan rilis
      </Button>
    </section>
  )
}

function Steps() {
  const release = useLatestRelease()
  return (
    <section id="cara" className="scroll-mt-20 border-y-[3px] border-ink bg-sun py-20">
      <div className="mx-auto max-w-6xl px-4">
        <h2 className="text-3xl font-bold sm:text-5xl">Pasang dalam 3 langkah</h2>
        <div className="mt-10 grid gap-6 md:grid-cols-3">
          {steps.map((s) => (
            <Card key={s.n} tone="white">
              <div className="font-mono text-5xl font-bold text-berry">{s.n}</div>
              <h3 className="mt-2 text-2xl font-bold">{s.title}</h3>
              <p className="mt-2 leading-relaxed">{s.text}</p>
            </Card>
          ))}
        </div>
        <div className="mt-10 flex flex-col items-stretch gap-4 sm:flex-row sm:flex-wrap sm:items-center">
          {release?.arm64 && (
            <Button href={release.arm64} size="lg" variant="dark">
              <Download className="size-5" strokeWidth={3} /> APK arm64 {release.tag}
            </Button>
          )}
          {release?.universal && (
            <Button href={release.universal} size="lg" variant="outline">
              APK universal
            </Button>
          )}
          <Button href={RELEASE} size="lg" variant={release?.arm64 ? 'outline' : 'dark'}>
            {release?.arm64 ? 'Semua versi' : (<><Download className="size-5" strokeWidth={3} /> Ke halaman rilis</>)}
          </Button>
        </div>
      </div>
    </section>
  )
}

function Faq() {
  return (
    <section id="faq" className="mx-auto max-w-3xl scroll-mt-20 px-4 py-20">
      <h2 className="mb-10 text-3xl font-bold sm:text-5xl">
        Sering <span className="bg-pink px-2">ditanya</span>
      </h2>
      <Accordion items={faqs} />
    </section>
  )
}

function Cta() {
  return (
    <section className="mx-auto max-w-6xl px-4 pb-20">
      <div className="rounded-xl border-[4px] border-ink bg-pink p-6 text-center shadow-brutal sm:p-14 sm:shadow-brutal-lg">
        <h2 className="text-3xl font-bold sm:text-6xl">Siap membaca?</h2>
        <p className="mx-auto mt-4 max-w-xl text-base sm:text-lg">Gratis, open source, dan terus bertambah sumbernya.</p>
        <div className="mt-8 flex flex-col items-stretch justify-center gap-4 sm:flex-row sm:flex-wrap sm:items-center">
          <Button href={RELEASE} size="lg" variant="dark">
            <Download className="size-5" strokeWidth={3} /> Unduh versi terbaru
          </Button>
          <Button href={`${REPO}/issues`} size="lg" variant="outline">
            Laporkan masalah
          </Button>
        </div>
      </div>
    </section>
  )
}

function Footer() {
  return (
    <footer className="border-t-[3px] border-ink bg-ink py-8 text-paper">
      <div className="mx-auto flex max-w-6xl flex-col items-center justify-between gap-3 px-4 font-mono text-sm sm:flex-row">
        <span>© {new Date().getFullYear()} Hub Reader</span>
        <a href={REPO} className="break-all text-center font-bold underline decoration-sun decoration-2 underline-offset-4">
          github.com/Bayu-Pasifik/hub-reader
        </a>
      </div>
    </footer>
  )
}

export default function App() {
  return (
    <>
      <Nav />
      <main>
        <Hero />
        <Marquee items={marqueeItems} className="-rotate-1 scale-105" />
        <Stats />
        <Screens />
        <Features />
        <ReaderModes />
        <HowItWorks />
        <Steps />
        <Updates />
        <Faq />
        <Cta />
      </main>
      <Footer />
    </>
  )
}
