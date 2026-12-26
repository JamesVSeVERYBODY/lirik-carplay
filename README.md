# Lirik Mobil

Lirik Spotify yang jalan per baris di CarPlay, lewat Live Activity iOS 26. Buat dipakai sendiri.

**Yang nyetir jangan baca lirik. Biar penumpang aja.**

## Yang dibutuhin

- iPhone dengan iOS 26 ke atas, dan mobil yang ada CarPlay
- Spotify Premium
- Akun GitHub (buat build) dan laptop Windows (buat pasang)

## 1. Build

1. Taruh isi folder ini di repo GitHub, branch `main`.
2. Buka tab **Actions**, tunggu **Build IPA** sampai centang hijau.
3. Buka hasil build itu, download **LirikMobil** di bagian Artifacts, lalu extract. Isinya `LirikMobil.ipa`.

Kalau GitHub Actions nggak bisa jalan, sambungin repo ini ke [Codemagic](https://codemagic.io) (pakai `codemagic.yaml`) dan download `LirikMobil.ipa` dari hasil build-nya.

Repo public bisa build gratis tanpa batas. Repo private motong jatah menit Actions akun lu. Nggak ada data rahasia di kode ini.

## 2. Pasang dari Windows

1. Install iTunes versi website Apple (bukan Microsoft Store) dan [Sideloadly](https://sideloadly.io).
2. Colok iPhone, tap **Trust**.
3. Masukin `LirikMobil.ipa` ke Sideloadly, isi Apple ID, klik **Start**. Jangan pilih opsi yang ngehapus app extension/PlugIns, karena kartu liriknya ada di situ.
4. Di iPhone: Settings > General > VPN & Device Management > tap Apple ID lu > **Trust**.
5. Nyalain Settings > Privacy & Security > **Developer Mode** kalau diminta.

Pakai Apple ID gratis, app mati setelah 7 hari. Ulangi langkah 3 dengan Apple ID yang sama. Setelan aman selama app-nya nggak dihapus.

## 3. Sambungin Spotify

1. Buka [developer.spotify.com/dashboard](https://developer.spotify.com/dashboard) > **Create app**.
2. Redirect URI: `http://127.0.0.1:8000/callback` (harus persis). API: **Web API**.
3. Copy **Client ID**, tempel di app, tap **Hubungkan Spotify**.

## 4. Pakai

1. Tap **Tes kartu tanpa Spotify** dulu, kunci HP, cek barisnya tetap ganti di layar kunci dan di CarPlay.
2. Waktu ditanya izin lokasi, pilih **Allow While Using App**. iOS nolak update kartu dari app yang cuma muter audio, jadi app ini juga pakai lokasi akurasi rendah. Lokasinya nggak disimpan atau dikirim.
3. Kalau lancar: **Berhenti**, lalu **Mulai lirik**, setel lagu di Spotify.
4. Di CarPlay, kartunya ada di Dashboard, bukan di daftar app.
5. Pasang juga **widget**-nya: Settings > General > CarPlay > mobil lu > **Widgets** > **Add Widget** > Lirik Mobil. Pas layar HP mati total, iOS bisa nahan update kartu, sedangkan widget dapet jadwal satu lagu penuh dan ganti baris sendiri.

## Kalau bermasalah

| Gejala | Coba |
| --- | --- |
| Lirik telat atau kecepetan | Ubah **Lirik dimajuin** |
| Lirik macet pas layar mati | Pakai widget CarPlay (langkah 4 nomor 5). Kalau masih macet, cek izin Lokasi, **More Frequent Updates**, dan Low Power Mode, lalu lihat bagian **Status** di app |
| "Berhenti, buka Lirik Mobil" | iOS matiin app-nya, sering habis telepon. Buka app, tap **Mulai lirik** lagi |
| Spotify nolak akses | Cek Premium, dan tambahin email Spotify lu di **User Management** pada Dashboard |
| Lirik nggak ada | Lagunya belum ada versi synced di [LRCLIB](https://lrclib.net) |
| Teks lama numpuk di CarPlay | Ada laporan bug begini di iOS 26.0.1 saat layar HP mati. Update iOS, atau nyalain layar HP |

## Batasan

- App tetap hidup di background dengan muter audio hening dan lokasi akurasi rendah. Apple nggak bakal nerima cara ini di App Store.
- Live Activity maksimal 8 jam. Setelah itu mulai lagi.
- Aturan developer Spotify ngelarang nyinkronin kontennya dengan media lain. Jangan disebarin atau dijual.

## Isi kode

- `LirikCore/`: parser LRC, sinkronisasi baris, pencocokan LRCLIB, plus tesnya
- `App/`: login Spotify, pengambil lirik, mesin utama, tampilan HP
- `Widget/` dan `Shared/`: kartu Live Activity dan widget CarPlay. Widget-nya ngambil lagu dari app lewat 127.0.0.1, soalnya Sideloadly dengan Apple ID gratis nggak selalu ngasih App Group
