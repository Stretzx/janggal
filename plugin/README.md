# SxBooster Plugin Scripts

Folder ini adalah **backend runtime** script shell SxBooster (`com.stretxz.sxbooster`).

- `_core.sh` — logika inti mode daya/performa/reset (dijalankan dengan argumen mode).
- `all.sh` + 19 script brand (`samsung.sh`, `redmi.sh`, ...) — knob khusus OEM.
- `manifest.json` — versi core + sha256 setiap file.

Aplikasi mengambil file dari `https://raw.githubusercontent.com/Stretzx/janggal/main/plugin/`
(cadangan jsDelivr) dan menyimpan cache di perangkat. File `.sh` **tidak** lagi dibundel
di dalam APK. Sumber pengembangan ada di repo privat `Stretzx/sxbooster` folder `plugin/`;
folder ini hasil publish.
