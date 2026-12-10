# Autoscript Panel FounderVPN

Autoscript panel VPN **FounderVPN** dengan konfigurasi **Nginx** untuk mendukung koneksi **WebSocket**, **HTTP Upgrade**, dan **XHTTP TLS**.

> **Disclaimer**
> Proyek ini hanya untuk pembelajaran dan komunikasi pribadi. Mohon jangan digunakan untuk tujuan ilegal.
> Proyek FounderVPN oleh [hayanart](https://github.com/hayanart).
> Penambahan SSH Panel Hanya Sebatas CLI Saja.

---

## 📖 Table of Contents
- [Fitur yang Didukung](#-fitur-yang-didukung)
- [Sistem yang Dapat Digunakan](#-sistem-yang-dapat-digunakan)
- [Persiapan Sebelum Instalasi](#-persiapan-sebelum-instalasi)
- [Instalasi](#-instalasi)
- [Manajemen Service FounderVPN](#-manajemen-service-foundervpn)
- [Konfigurasi Cloudflare](#-konfigurasi-cloudflare)
- [Donasi](#-donasi)
- [Youtube Channel](#-youtube-channel)
- [Telegram Support](#-telegram-support)
- [Contributors](#-contributors)
- [Report Bug](#-report-a-bug)
- [Host Setting](#-setting-host)
---

## **Fitur yang Didukung**
- **Protocol:** VLess, VMess, Trojan, SSH
- **Network:** WebSocket, HTTP Upgrade, XHTTP
- **Port:**
  - WebSocket: `443 (TLS)`, `80 (HTTP)`, **Wildcard path** → `/enter-your-custom-path/trojanws`
  - HTTP Upgrade: `443 (TLS)`, `80 (HTTP)`, **Wildcard path** → `/enter-your-custom-path/trojanhu`
  - XHTTP: `443 (TLS)`, `80 (HTTP)`, **Wildcard path** → `/enter-your-custom-path/xtrojan`
  - Dropbear: `109`
  - OpenSSH: `22`
  - SSH WebSocket & Multi Path SSH WebSocket
  - OpenVPN TCP & UDP: `1194`, `2200`
  - Open HTTP Puncher: `8181`, `8282`, `8383`
  - HTTP Proxy / SQUID: `8080`, `3128`
  - UDP CUSTOM: `1-65535`
- **Tunnel:**
  - STRX WS
  - XLITE
  - v2RAYNG
  - Dark Tunnel
  - HTTP CUSTOM
  - HTTP INJECTOR
  - UDP CUSTOM

---
## **Sistem yang Dapat Digunakan**

Berikut adalah daftar sistem operasi, penyedia layanan (ISP), dan jenis virtualisasi yang didukung.

## ✅ OS yang Didukung:
| OS           | Status |
|-------------|--------|
| Debian 12   | ✅ |
| Debian 13   | ✅ **Recommended** |
| Ubuntu 24.04 | ✅ **Recommended** |
| Ubuntu 25.04 | ✅ |

## 🌐 ISP yang Didukung:
| No | Provider        |
|----|-----------------|
| 1  | AWS             |
| 2  | Azure           |
| 3  | Digital Ocean   |
| 4  | OVH             |
| 5  | Herza           |
| 6  | Nusa.id         |
| 7  | Nusahost        |
| 8  | Warna Host      |
| 9  | Linode          |
| 10 | Dewaweb         |
| 11 | Rumah Web       |
| 12 | Alibaba         |
| 13 | Tencent         |
| 14 | HostPapa        |
| 15 | Hostdata        |
- **Etc.** (Silakan coba dan laporkan jika ada kendala)

## Virtualisasi yang Didukung:
| Virtualisasi | Status |
|-------------|--------|
| **KVM**     | ✅ Supported |
| Qemu        | ✅ Supported |
| OpenVZ 7    | ✅ Supported |
| VMWare      | ❌ Not Supported |

Jika ada pertanyaan atau kendala, jangan ragu untuk mengajukan issue atau pull request! 🚀
---

## **Persiapan Sebelum Instalasi**
- **VPS** dengan minimal **1 Core CPU & 1 GB RAM**
- **Domain** yang sudah di-pointing ke **Cloudflare**
- **Pemahaman dasar Linux**

---

## **Instalasi**
1. **Update dan install dependensi**
   ```sh
   apt-get update && apt install -y curl wget tmux dnsutils && apt --purge remove apache2 -y
   ```
2. **Jalankan script instalasi**
   > Pastikan Anda sudah login sebagai `root` sebelum menjalankan perintah berikut:
   ```sh
   tmux new -s fn "wget https://raw.githubusercontent.com/hayanart/foundervpn/main/install.sh && chmod +x install.sh && ./install.sh"
   ```
3. **Akses panel FounderVPN**
   - Buka browser dan kunjungi: `https://domainmu/dashboard`

4. **Jika Disconect Selama Proses Installasi**
   ```sh
   tmux attach-session -t fn
   ```
5. **Setelah Installasi Lakukan Renew Certificate Di menu**
   ```
   crt
   ```

---

## **Manajemen Service FounderVPN**
| Perintah | Fungsi |
|----------|--------|
| `marzban restart` | Restart service Marzban |
| `marzban logs` | Cek log service |
| `marzban update` | Update service |
---

## 🔧 **Konfigurasi Cloudflare**
1. Pastikan **SSL/TLS** di **Cloudflare** diatur menjadi **Full**
2. Aktifkan **WebSocket** dan **gRPC** di **Cloudflare**

---

# 🌐 **Setting Host**

 Saat masuk ke panel, setting host di menu kanan atas <br>

Lalu ubah variabel {SERVER_IP} dibawah menjadi domain yang sudah di pointing tadi <br>
</br>

---

## **Contributors**
- [hayanart](https://github.com/hayanart)

Dikembangkan oleh FounderVPN (hayanart).

## **Report a Bug**

Jika Anda menemukan bug, silakan laporkan dengan mengklik tombol di bawah ini:

[![Report Bug](https://img.shields.io/badge/Report%20Bug-%23D73A49?style=for-the-badge&logo=github)](https://github.com/hayanart/foundervpn/issues/new?assignees=&labels=bug&template=bug_report.md&title=%5BBug%5D+)
