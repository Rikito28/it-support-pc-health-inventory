# 🛠️ 1-Click PC Health & Asset Inventory

![Platform](https://img.shields.io/badge/Platform-Windows%2010%20%7C%2011-0078D6?style=flat-square&logo=windows)
![PowerShell](https://img.shields.io/badge/PowerShell-5.1%2B-5391FE?style=flat-square&logo=powershell)
![License](https://img.shields.io/badge/License-MIT-green?style=flat-square)
![Status](https://img.shields.io/badge/Status-Portfolio%20Project-orange?style=flat-square)

## 📋 Ringkasan Eksekutif

**1-Click PC Health & Asset Inventory** adalah alat otomasi berbasis skrip bawaan sistem operasi yang dirancang untuk membantu tim *IT Support* dan *System Administrator* dalam menangani keluhan kinerja perangkat (*troubleshooting* awal) sekaligus melakukan pendataan aset perangkat keras dan status keamanan secara cepat, akurat, dan tanpa memerlukan lisensi perangkat lunak tambahan.

---

## 🎯 Latar Belakang Masalah & Dampak Bisnis

Dalam operasional harian *IT Support*, dua tugas rutin yang paling banyak menyita waktu adalah menangani keluhan laptop karyawan yang melambat dan memperbarui data inventaris aset perangkat kantor.

* **Kondisi Sebelum Otomasi (Manual):** Pemeriksaan dasar (pembersihan *cache*, pengecekan *service*, serta pencatatan spesifikasi sistem) memakan waktu rata-rata **20 hingga 30 menit per perangkat** dan rentan terhadap kesalahan pencatatan manusia (*human error*).
* **Solusi dengan Skrip Ini:** Seluruh proses pemeliharaan dasar dan ekstraksi data inventaris digabungkan ke dalam satu kali eksekusi dengan waktu penyelesaian **di bawah 1 menit per perangkat**.

---

## ✨ Fitur Utama

1. **System Temp & Cache Cleanup:** Membersihkan berkas sementara sistem (*Windows Temp* dan *User Temp*) untuk melegakan kapasitas penyimpanan dan memulihkan respons kinerja perangkat.
2. **Critical Service Recovery:** Melakukan pengecekan dan memuat ulang (*restart*) layanan yang paling sering memicu tiket bantuan operasional, seperti layanan antrean pencetak (*Print Spooler*) dan penyegaran konfigurasi jaringan.
3. **Automated Hardware & Security Audit:** Mengumpulkan informasi spesifikasi inti perangkat dan status perlindungan keamanan secara otomatis tanpa perlu membuka jendela pengaturan satu per satu.
4. **Dual-Format Reporting (HTML & CSV):**
   * **Laporan HTML:** Dirancang dengan tampilan visual yang bersih dan mudah dibaca untuk kebutuhan tinjauan cepat oleh *IT Manager* atau dokumentasi tiket pengguna.
   * **Laporan CSV:** Diformat secara terstruktur agar mudah diimpor ke dalam basis data aset kantor atau *spreadsheet* inventaris.

---

## 🛡️ Tata Kelola & Keamanan Operasional

Skrip ini dikembangkan dengan mengutamakan prinsip keamanan data operasional perusahaan:

* **Zero User-Data Touch:** Skrip dikonfigurasi secara ketat untuk hanya menyentuh direktori sementara milik sistem. Seluruh direktori pribadi pengguna (`Documents`, `Desktop`, `Downloads`, `Pictures`) tidak diakses maupun dimodifikasi.
* **Privilege Validation:** Memeriksa status hak akses *Administrator* di awal eksekusi untuk mencegah kegagalan proses di tengah jalan.
* **Execution Logging:** Mencatat setiap aktivitas pembersihan dan pemulihan layanan ke dalam berkas log untuk kebutuhan transparansi dan audit tim IT.

---

## 📊 Struktur Data Laporan Inventaris

Setiap kali skrip dijalankan, sistem akan merekam parameter berikut ke dalam laporan:

| Parameter | Keterangan | Kegunaan Operasional IT |
| :--- | :--- | :--- |
| **Hostname** | Nama identitas perangkat di jaringan | Identifikasi unik unit kerja |
| **Serial Number** | Nomor seri perangkat keras (BIOS) | Pelacakan garansi dan aset fisik |
| **OS Version** | Versi dan nomor *build* sistem operasi | Pemantauan kepatuhan pembaruan (*patch*) |
| **Total & Free RAM** | Kapasitas memori terpasang dan tersedia | Analisis kebutuhan *upgrade* perangkat keras |
| **Storage Capacity** | Total kapasitas dan sisa ruang penyimpanan | Pencegahan kegagalan sistem akibat disk penuh |
| **IP & MAC Address** | Alamat jaringan aktif perangkat | *Troubleshooting* konektivitas jaringan |
| **System Uptime** | Durasi perangkat menyala sejak *restart* terakhir | Deteksi *pending reboot* pada laptop karyawan |
| **Antivirus Status** | Status aktif layanan keamanan (*Windows Defender*) | Kepatuhan standar keamanan titik akhir (*endpoint*) |

---

## ⚙️ Prasyarat & Cara Penggunaan

### Prasyarat
* Sistem Operasi: Windows 10 atau Windows 11.
* Hak Akses: Dijalankan menggunakan akun dengan hak **Administrator**.
* Kebijakan Eksekusi: *PowerShell Execution Policy* mengizinkan skrip lokal (`RemoteSigned` atau `Bypass` untuk sesi aktif).

### Langkah Menjalankan

#### Opsi 1: Klik Ganda Peluncur Otomatis (`Run-PCHealthInventory.bat`)
1. Unduh atau *clone* repositori ini ke perangkat target:
   ```bash
   git clone https://github.com/username-anda/1-click-pc-health-inventory.git
   ```
2. Buka folder proyek, lalu **klik ganda** berkas `Run-PCHealthInventory.bat`.
3. Setujui permintaan hak akses **Administrator (UAC)** apabila muncul. Skrip akan otomatis menyesuaikan direktori kerja ke folder proyek dan menjalankan `scripts\Invoke-PCHealthInventory.ps1`.
4. Tunggu hingga proses selesai, lalu tinjau ringkasan hasil pada jendela terminal sebelum menekan tombol apa saja untuk menutupnya.

#### Opsi 2: Eksekusi Manual melalui Terminal PowerShell
1. Unduh atau *clone* repositori ini ke perangkat target:
   ```bash
   git clone https://github.com/username-anda/1-click-pc-health-inventory.git
   ```
2. Buka **PowerShell** sebagai **Administrator**.
3. Arahkan direktori ke folder proyek:
   ```powershell
   cd path\ke\folder\1-click-pc-health-inventory
   ```
4. Jalankan skrip utama:
   ```powershell
   .\scripts\Invoke-PCHealthInventory.ps1
   ```
5. Berkas laporan `.html` dan `.csv` akan otomatis tersimpan di dalam folder `reports/` dengan penamaan berbasis *Hostname* dan tanggal eksekusi.

---

## 📁 Struktur Repositori

```text
1-click-pc-health-inventory/
├── Scripts/
│   └── Invoke-PCHealthInventory.ps1    # Skrip utama otomasi
├── Sample_Reports/
│   ├── Sample_Inventory_Report.html    # Contoh hasil laporan visual
│   └── Sample_Inventory_Data.csv       # Contoh data mentah untuk spreadsheet
├── Assets/
│   └── preview-dashboard.png           # Tangkapan layar tampilan laporan
└── README.md                           # Dokumentasi utama proyek
```

---

## 🖼️ Pratinjau Hasil

*(Tambahkan tangkapan layar eksekusi terminal dan tampilan laporan HTML Anda di bagian ini setelah tahap pengembangan skrip selesai)*

```text
[ Tempatkan tangkapan layar laporan HTML Anda di sini: Assets/preview-dashboard.png ]
```

---

## 🚀 Pengembangan Selanjutnya (*Roadmap*)

* [ ] Penambahan dukungan eksekusi jarak jauh (*remote execution*) untuk banyak perangkat sekaligus dalam satu jaringan lokal (*Active Directory / Workgroup*).
* [ ] Integrasi notifikasi otomatis melalui *Webhook* (Microsoft Teams / Slack) apabila ditemukan perangkat dengan sisa penyimpanan di bawah 10% atau antivirus dalam keadaan nonaktif.
* [ ] Penyediaan versi skrip berbasis Bash untuk lingkungan perangkat Linux dan macOS.

---

## 👤 Tentang Pengembang

Dikembangkan sebagai bagian dari portofolio teknis **IT Support & System Administration**. Terbuka untuk diskusi, masukan teknis, maupun peluang kolaborasi profesional.