#!/bin/bash
# ============================================================================
# FounderVPN — Installer Teks
# Repo   : https://github.com/hayanart/foundervpn
# Jalankan sebagai root:
#   wget https://raw.githubusercontent.com/hayanart/foundervpn/main/install.sh
#   chmod +x install.sh && ./install.sh
# ============================================================================
# CATATAN PENTING:
# - File ini ditulis ulang dari nol sebagai shell script teks, berdasarkan
#   dokumentasi alur install + file-file teks di repo ini. File ini MENGGANTIKAN
#   install.sh binary lama (disimpan sebagai install.sh.bin-asli untuk rollback).
# - Semua unduhan file repo mengarah ke hayanart/foundervpn (bukan repo lama).
# - Notifikasi Telegram saat install DIMATIKAN — tidak ada token hardcode.
# - Password Shadowsocks di template diganti acak setiap install.
# - Sertifikat memakai acme.sh -k ec-384 (flag -k ec-256 ditolak acme.sh v3.1.8).
# - Port 80/443 dilayani oleh container nginx panel (docker compose di
#   /opt/marzban). Paket nginx host diinstall hanya untuk validasi config,
#   service-nya TIDAK dijalankan supaya tidak bentrok dengan container.
# - Installer ini BELUM pernah diuji live — wajib uji di VPS testing dulu,
#   JANGAN langsung di node produksi.
# ============================================================================

REPO_OWNER="hayanart"
REPO_NAME="foundervpn"
REPO_BRANCH="main"
RAW_BASE="https://raw.githubusercontent.com/${REPO_OWNER}/${REPO_NAME}/${REPO_BRANCH}"
GH_BASE="https://github.com/${REPO_OWNER}/${REPO_NAME}/raw/refs/heads/main"

DOMAIN=""
SSL_EMAIL=""
PANEL_USER=""
PANEL_PASS=""
SS_PASSWORD=""

# ---------- helper pesan ----------
info() { echo -e "\e[94m[INFO]\e[0m $*"; }
ok()   { echo -e "\e[92m[OK]\e[0m $*"; }
warn() { echo -e "\e[93m[PERINGATAN]\e[0m $*"; }
fail() { echo -e "\e[91m[GAGAL]\e[0m $*" >&2; exit 1; }

langkah() { echo ""; echo -e "\e[96m==== $* ====\e[0m"; }

# ---------- helper unduh ----------
# dl <url> <tujuan> : unduh file repo, gagal keras kalau 404/kosong.
dl() {
    local url="$1" dest="$2"
    mkdir -p "$(dirname "$dest")"
    if ! curl -fsSL --connect-timeout 20 --max-time 300 "$url" -o "$dest"; then
        fail "Gagal mengunduh: $url"
    fi
    if [ ! -s "$dest" ]; then
        fail "File hasil unduhan kosong: $dest (dari $url)"
    fi
}

# dl_warn <url> <tujuan> : seperti dl, tapi hanya peringatan kalau gagal.
dl_warn() {
    local url="$1" dest="$2"
    mkdir -p "$(dirname "$dest")"
    if ! curl -fsSL --connect-timeout 20 --max-time 300 "$url" -o "$dest" || [ ! -s "$dest" ]; then
        warn "Gagal mengunduh (dilewati): $url"
        rm -f "$dest"
        return 1
    fi
    return 0
}

# pastikan perintah penting tersedia, kalau tidak ada -> gagal
butuh() {
    local cmd="$1"
    command -v "$cmd" >/dev/null 2>&1 || fail "Perintah '$cmd' tidak ditemukan setelah install paket. Cek koneksi/apt."
}

# ---------- cek root ----------
if [ "$(id -u)" -ne 0 ]; then
    fail "Installer ini harus dijalankan sebagai root."
fi

clear
echo -e "\e[96m================================================\e[0m"
echo -e "\e[96m     FounderVPN — Autoscript Installer\e[0m"
echo -e "\e[96m================================================\e[0m"
echo ""

# ---------- prompt domain + validasi ----------
while true; do
    read -rp "Masukkan domain (contoh: vpn.domainmu.com): " DOMAIN
    if [[ -z "$DOMAIN" ]]; then
        echo "Domain tidak boleh kosong."
        continue
    fi
    if [[ ! "$DOMAIN" =~ ^[A-Za-z0-9.-]+\.[A-Za-z]{2,}$ ]]; then
        echo "Format domain tidak valid."
        continue
    fi
    break
done

while true; do
    read -rp "Masukkan email untuk SSL (Let's Encrypt, boleh kosong): " SSL_EMAIL
    if [ -z "$SSL_EMAIL" ]; then
        echo "Email dikosongkan — sertifikat diterbitkan tanpa email pemberitahuan."
        break
    fi
    _mail_domain="${SSL_EMAIL##*@}"
    if [[ "$SSL_EMAIL" =~ ^[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}$ ]] \
        && [[ "$_mail_domain" != *.local ]] \
        && [[ "$_mail_domain" != localhost ]] \
        && [[ "$_mail_domain" != *.localhost ]] \
        && [[ "$_mail_domain" != example.com ]] \
        && [[ "$_mail_domain" != *.example.com ]] \
        && [[ "$_mail_domain" != example.net ]] \
        && [[ "$_mail_domain" != *.example.net ]] \
        && [[ "$_mail_domain" != example.org ]] \
        && [[ "$_mail_domain" != *.example.org ]] \
        && [[ "$_mail_domain" != test ]] \
        && [[ "$_mail_domain" != *.test ]] \
        && [[ "$_mail_domain" != invalid ]] \
        && [[ "$_mail_domain" != *.invalid ]]; then
        break
    fi
    echo "Format email tidak valid, atau domainnya tidak bisa dipakai Let's Encrypt (mis. .local / example.com)."
done

while true; do
    read -rp "Username admin panel: " PANEL_USER
    if [ -n "$PANEL_USER" ] && [ "${#PANEL_USER}" -ge 4 ]; then
        break
    fi
    echo "Username minimal 4 karakter."
done

while true; do
    read -rsp "Password admin panel (minimal 8 karakter): " PANEL_PASS
    echo ""
    if [ "${#PANEL_PASS}" -ge 8 ]; then
        break
    fi
    echo "Password minimal 8 karakter."
done

# Validasi: domain harus mengarah ke IP publik VPS ini.
langkah "Memvalidasi domain"
butuh dig
butuh curl
DOMAIN_IP=$(dig +short A "$DOMAIN" | tail -n 1)
VPS_IP=$(curl -fsSL --max-time 15 https://ipinfo.io/ip 2>/dev/null || curl -fsSL --max-time 15 http://checkip.amazonaws.com 2>/dev/null)
info "Domain $DOMAIN mengarah ke: ${DOMAIN_IP:-<tidak ketemu>}"
info "IP publik VPS ini: ${VPS_IP:-<tidak ketemu>}"
if [ -z "$DOMAIN_IP" ] || [ -z "$VPS_IP" ]; then
    fail "Tidak bisa memastikan IP domain/VPS. Pastikan domain sudah di-pointing ke VPS ini dan VPS punya akses internet."
fi
if [ "$DOMAIN_IP" != "$VPS_IP" ]; then
    fail "Domain $DOMAIN ($DOMAIN_IP) tidak sama dengan IP VPS ($VPS_IP). Arahkan dulu domain ke IP VPS ini, lalu jalankan ulang installer."
fi
ok "Domain valid dan mengarah ke VPS ini."

# Port 80 harus bebas untuk acme.sh --standalone.
if ss -tln 2>/dev/null | grep -q ':80 '; then
    fail "Port 80 sedang dipakai service lain. Matikan dulu service yang memakai port 80, lalu jalankan ulang installer."
fi

# Password Shadowsocks acak (UUID) — ganti password default template.
SS_PASSWORD=$(cat /proc/sys/kernel/random/uuid)

# Simpan domain sejak awal (dibaca menu & script lain).
mkdir -p /etc/data /etc/xray
echo "$DOMAIN" > /etc/data/domain
echo "$DOMAIN" > /etc/xray/domain

# ---------- paket dasar ----------
langkah "Menginstall paket dasar"
export DEBIAN_FRONTEND=noninteractive
apt-get update -y || fail "apt-get update gagal."
apt-get --purge remove -y apache2 2>/dev/null || true
apt-get install -y curl wget tmux dnsutils jq sqlite3 unzip zip bc lsb-release \
    net-tools iptables iptables-persistent socat cron gnupg ca-certificates \
    apt-transport-https software-properties-common htop iftop screen nano \
    iproute2 procps lsof || fail "Install paket dasar gagal."
for c in curl wget jq sqlite3 unzip zip socat iptables; do
    butuh "$c"
done
ok "Paket dasar terinstall."

# ---------- direktori kerja ----------
langkah "Membuat struktur direktori"
mkdir -p /etc/data /etc/xray /var/lib/marzban/assets /var/lib/marzban/core \
    /var/log/nginx /var/www/html /home/script /etc/udp-custom /usr/local/sbin
touch /var/log/nginx/access.log /var/log/nginx/error.log
ok "Direktori siap."

# ---------- timezone & DNS ----------
langkah "Mengatur timezone & DNS"
timedatectl set-timezone Asia/Jakarta 2>/dev/null || ln -sf /usr/share/zoneinfo/Asia/Jakarta /etc/localtime
if ! grep -q "8.8.8.8" /etc/resolv.conf 2>/dev/null; then
    echo "nameserver 8.8.8.8" >> /etc/resolv.conf
fi
ok "Timezone Asia/Jakarta, DNS 8.8.8.8."

# ---------- firewall (iptables) ----------
# Kebijakan: INPUT DROP, FORWARD DROP, OUTPUT ACCEPT.
# Aturan ACCEPT ditulis dulu; karena yang dipakai POLICY (bukan rule DROP di
# akhir), rule ACCEPT yang ditambahkan belakangan (mis. oleh installer OpenVPN)
# tetap berlaku.
langkah "Mengatur firewall (iptables)"
iptables -P INPUT DROP
iptables -P FORWARD DROP
iptables -P OUTPUT ACCEPT
iptables -A INPUT -i lo -j ACCEPT
iptables -A INPUT -m conntrack --ctstate ESTABLISHED,RELATED -j ACCEPT
# SSH & web
iptables -A INPUT -p tcp --dport 22 -j ACCEPT
iptables -A INPUT -p tcp --dport 80 -j ACCEPT
iptables -A INPUT -p tcp --dport 443 -j ACCEPT
# Dropbear & SSH-WS (via sslh)
iptables -A INPUT -p tcp --dport 109 -j ACCEPT
iptables -A INPUT -p tcp --dport 111 -j ACCEPT
iptables -A INPUT -p tcp --dport 69 -j ACCEPT
iptables -A INPUT -p tcp --dport 700 -j ACCEPT
# OpenVPN
iptables -A INPUT -p tcp --dport 1194 -j ACCEPT
iptables -A INPUT -p udp --dport 2200 -j ACCEPT
# Squid / HTTP proxy
iptables -A INPUT -p tcp --dport 8080 -j ACCEPT
iptables -A INPUT -p tcp --dport 3128 -j ACCEPT
# OHP
iptables -A INPUT -p tcp --dport 8181 -j ACCEPT
iptables -A INPUT -p tcp --dport 8282 -j ACCEPT
iptables -A INPUT -p tcp --dport 8383 -j ACCEPT
# BadVPN UDPGW & UDP Custom
iptables -A INPUT -p udp --dport 7300 -j ACCEPT
iptables -A INPUT -p udp --dport 36712 -j ACCEPT
# DNS
iptables -A INPUT -p udp --dport 53 -j ACCEPT
iptables -A INPUT -p tcp --dport 53 -j ACCEPT
# Forward untuk interface VPN (tun)
iptables -A FORWARD -i tun+ -j ACCEPT
iptables -A FORWARD -o tun+ -j ACCEPT
netfilter-persistent save 2>/dev/null || iptables-save > /etc/iptables/rules.v4 2>/dev/null || warn "Gagal menyimpan aturan iptables (tetap jalan, tapi aturan hilang saat reboot)."
ok "Firewall aktif (INPUT DROP, port layanan dibuka)."

# ---------- BBR & sysctl ----------
langkah "Mengaktifkan BBR"
cat > /etc/sysctl.d/99-bbr.conf <<'EOF'
net.core.default_qdisc=fq
net.ipv4.tcp_congestion_control=bbr
fs.file-max = 500000
EOF
sysctl --system >/dev/null 2>&1 || warn "sysctl --system gagal (cek manual)."
ok "BBR aktif."

# ---------- sertifikat SSL (acme.sh) ----------
langkah "Membuat sertifikat SSL (Let's Encrypt)"
# Email opsional: acme.sh boleh install/registrasi tanpa kontak email.
if [ -n "$SSL_EMAIL" ]; then
    curl -s https://get.acme.sh | sh -s email="$SSL_EMAIL" >/dev/null 2>&1 || warn "Install acme.sh gagal (coba lagi nanti)."
else
    curl -s https://get.acme.sh | sh >/dev/null 2>&1 || warn "Install acme.sh gagal (coba lagi nanti)."
fi
if [ -x "$HOME/.acme.sh/acme.sh" ]; then
    "$HOME/.acme.sh/acme.sh" --set-default-ca --server letsencrypt >/dev/null 2>&1 || true
    # -k ec-384 (bukan ec-256: ditolak acme.sh v3.1.8). Port 80 sudah dipastikan bebas di atas.
    if [ -n "$SSL_EMAIL" ]; then
        "$HOME/.acme.sh/acme.sh" --server letsencrypt --register-account -m "$SSL_EMAIL" \
            --issue -d "$DOMAIN" --standalone -k ec-384 --force \
            || fail "Gagal menerbitkan sertifikat untuk $DOMAIN. Pastikan port 80 bebas & domain mengarah ke VPS ini."
    else
        "$HOME/.acme.sh/acme.sh" --server letsencrypt --register-account \
            --issue -d "$DOMAIN" --standalone -k ec-384 --force \
            || fail "Gagal menerbitkan sertifikat untuk $DOMAIN. Pastikan port 80 bebas & domain mengarah ke VPS ini."
    fi
    "$HOME/.acme.sh/acme.sh" --install-cert -d "$DOMAIN" --ecc \
        --fullchain-file /var/lib/marzban/xray.crt \
        --key-file /var/lib/marzban/xray.key \
        || fail "Gagal menginstall sertifikat ke /var/lib/marzban/."
    chmod 755 /var/lib/marzban/xray.crt /var/lib/marzban/xray.key
    ok "Sertifikat terbit: /var/lib/marzban/xray.crt"
else
    fail "acme.sh tidak ditemukan setelah install."
fi

# ---------- xray core + config + database + template ----------
langkah "Menginstall Xray core & config"
mkdir -p /var/lib/marzban/core
cd /var/lib/marzban/core || fail "Tidak bisa masuk /var/lib/marzban/core"
dl "${GH_BASE}/xray/core/xray.zip" /tmp/foundervpn-xray.zip
unzip -o /tmp/foundervpn-xray.zip >/dev/null 2>&1 || fail "Gagal mengekstrak xray.zip"
rm -f /tmp/foundervpn-xray.zip
chmod 755 xray 2>/dev/null || fail "Binary xray tidak ditemukan setelah ekstrak."
cd /root || true

dl "${RAW_BASE}/xray/config/config.json" /var/lib/marzban/xray_config.json
# Ganti password Shadowsocks placeholder di template dengan password acak.
if grep -q "CHANGE-ME-FOUNDERVPN" /var/lib/marzban/xray_config.json; then
    sed -i "s/CHANGE-ME-FOUNDERVPN/${SS_PASSWORD}/" /var/lib/marzban/xray_config.json
    ok "Password Shadowsocks diganti acak."
else
    warn "Placeholder password Shadowsocks tidak ketemu di config — cek manual /var/lib/marzban/xray_config.json"
fi
chmod 755 /var/lib/marzban/xray_config.json

dl "${RAW_BASE}/marzban/db.sqlite3" /var/lib/marzban/db.sqlite3
chmod 755 /var/lib/marzban/db.sqlite3
# Update host di database template (best-effort): ganti placeholder lama dengan domain.
# Struktur tabel hosts (address/host/sni) sama seperti yang dipakai change-domain.sh.
if command -v sqlite3 >/dev/null 2>&1; then
    sqlite3 /var/lib/marzban/db.sqlite3 \
        "UPDATE hosts SET address='${DOMAIN}' WHERE address LIKE '%risqinf%' OR address LIKE '%SERVER_IP%'; \
         UPDATE hosts SET host='${DOMAIN}' WHERE host LIKE '%risqinf%' OR host LIKE '%SERVER_IP%'; \
         UPDATE hosts SET sni='${DOMAIN}' WHERE sni LIKE '%risqinf%' OR sni LIKE '%SERVER_IP%';" \
        2>/dev/null && ok "Host di database diperbarui ke $DOMAIN." \
        || warn "Update host di db.sqlite3 dilewati (tabel/kolom tidak cocok) — atur host di panel nanti."
fi

dl "${RAW_BASE}/marzban/index.html" /var/lib/marzban/templates/subscription/index.html
dl "${RAW_BASE}/marzban/updategeo.sh" /usr/bin/updategeo
chmod +x /usr/bin/updategeo
echo y | updategeo >/dev/null 2>&1 || warn "Update GeoIP/GeoSite gagal (tidak fatal, bisa dijalankan manual: updategeo)."
ok "Xray core, config, database & template terpasang."

# ---------- nginx (config panel) ----------
langkah "Menginstall nginx (config panel)"
apt-get install -y nginx || fail "Install nginx gagal."
# nginx host TIDAK dijalankan: port 80/443 dipakai container nginx panel.
systemctl stop nginx 2>/dev/null || true
systemctl disable nginx 2>/dev/null || true
dl "${RAW_BASE}/config/nginx.conf" /opt/marzban/nginx.conf
# Ganti placeholder domain di template dengan domain pengguna.
# Template memakai placeholder netral _FOUNDERVPN_DOMAIN_ (bukan nama orang lain).
sed -i "s/_FOUNDERVPN_DOMAIN_/*.${DOMAIN} ${DOMAIN}/" /opt/marzban/nginx.conf
# Validasi config (tidak menjalankan service-nya).
if nginx -t -c /opt/marzban/nginx.conf 2>/tmp/foundervpn-nginx-test.log; then
    ok "Config nginx valid."
else
    warn "nginx -t gagal — cek /tmp/foundervpn-nginx-test.log. Lanjut dulu, container nginx akan dites saat start."
fi

# ---------- dropbear (compile dari source 2019.78) ----------
langkah "Menginstall Dropbear"
dl "${RAW_BASE}/ssh/install/dropbear.sh" /tmp/foundervpn-dropbear.sh
chmod +x /tmp/foundervpn-dropbear.sh
bash /tmp/foundervpn-dropbear.sh || fail "Install Dropbear gagal."
rm -f /tmp/foundervpn-dropbear.sh
dl "${RAW_BASE}/config/dropbear.conf" /etc/default/dropbear
chmod 644 /etc/default/dropbear
# Pastikan /bin/false ada di /etc/shells (dipakai user SSH).
FALSE_PATH=$(command -v false)
grep -q "^${FALSE_PATH}$" /etc/shells 2>/dev/null || echo "$FALSE_PATH" >> /etc/shells
# Pastikan OpenSSH tetap di port 22 + password auth aktif.
sed -i 's/^#Port 22/Port 22/g' /etc/ssh/sshd_config 2>/dev/null || true
grep -q '^Port 22' /etc/ssh/sshd_config 2>/dev/null || echo 'Port 22' >> /etc/ssh/sshd_config
sed -i 's/^PasswordAuthentication no/PasswordAuthentication yes/g; s/^#PasswordAuthentication yes/PasswordAuthentication yes/g' /etc/ssh/sshd_config 2>/dev/null || true
sed -i 's/^KbdInteractiveAuthentication no/KbdInteractiveAuthentication yes/g; s/^#KbdInteractiveAuthentication yes/KbdInteractiveAuthentication yes/g' /etc/ssh/sshd_config 2>/dev/null || true
systemctl restart ssh 2>/dev/null || systemctl restart sshd 2>/dev/null || warn "Restart OpenSSH gagal (cek manual)."
systemctl restart dropbear 2>/dev/null || warn "Restart Dropbear gagal (cek manual)."
ok "Dropbear terinstall."

# ---------- ssh-ws (proxy SSH WebSocket) ----------
langkah "Menginstall SSH WebSocket"
dl "${GH_BASE}/ssh/core/ssh-ws" /usr/local/bin/ssh-ws
chmod +x /usr/local/bin/ssh-ws
dl "${RAW_BASE}/ssh/service/ssh-ws.service" /etc/systemd/system/ssh-ws.service
systemctl daemon-reload
systemctl enable ssh-ws.service 2>/dev/null || warn "Enable ssh-ws gagal."
systemctl start ssh-ws.service 2>/dev/null || warn "Start ssh-ws gagal (cek manual: systemctl status ssh-ws)."
ok "SSH-WS terpasang (127.0.0.1:2080 -> dropbear 111)."

# ---------- udp-custom ----------
langkah "Menginstall UDP Custom"
mkdir -p /etc/udp-custom
dl "${GH_BASE}/ssh/udp/udp-custom" /etc/udp-custom/udp-custom
dl "${RAW_BASE}/ssh/udp/config.json" /etc/udp-custom/config.json
dl "${RAW_BASE}/ssh/udp/udp-custom.service" /etc/systemd/system/udp-custom.service
chmod +x /etc/udp-custom/udp-custom
chmod 644 /etc/udp-custom/config.json
systemctl daemon-reload
systemctl enable udp-custom.service 2>/dev/null || warn "Enable udp-custom gagal."
systemctl start udp-custom.service 2>/dev/null || warn "Start udp-custom gagal (cek manual)."
ok "UDP Custom terpasang (port 36712)."

# ---------- OHP (Open HTTP Puncher) ----------
# CATATAN: definisi unit OHP tidak ada di repo sebagai file teks, jadi unit di
# bawah direkonstruksi dari pola umum ohpserver (-port, -proxy Squid, -tunnel
# target). WAJIB verifikasi live: cek ketiga service aktif setelah install.
langkah "Menginstall OHP"
dl "${GH_BASE}/ssh/core/ohpserver" /usr/local/bin/ohpserver
chmod +x /usr/local/bin/ohpserver
cat > /etc/systemd/system/ohp-ssh.service <<'EOF'
[Unit]
Description=OHP SSH
After=network.target

[Service]
Type=simple
ExecStart=/usr/local/bin/ohpserver -port 8181 -proxy 127.0.0.1:8080 -tunnel 127.0.0.1:22
Restart=always
RestartSec=2s

[Install]
WantedBy=multi-user.target
EOF
cat > /etc/systemd/system/ohp-dropbear.service <<'EOF'
[Unit]
Description=OHP Dropbear
After=network.target

[Service]
Type=simple
ExecStart=/usr/local/bin/ohpserver -port 8282 -proxy 127.0.0.1:8080 -tunnel 127.0.0.1:109
Restart=always
RestartSec=2s

[Install]
WantedBy=multi-user.target
EOF
cat > /etc/systemd/system/ohp-openvpn.service <<'EOF'
[Unit]
Description=OHP OpenVPN
After=network.target

[Service]
Type=simple
ExecStart=/usr/local/bin/ohpserver -port 8383 -proxy 127.0.0.1:8080 -tunnel 127.0.0.1:1194
Restart=always
RestartSec=2s

[Install]
WantedBy=multi-user.target
EOF
systemctl daemon-reload
systemctl enable ohp-ssh.service ohp-dropbear.service ohp-openvpn.service 2>/dev/null || warn "Enable OHP gagal."
systemctl start ohp-ssh.service ohp-dropbear.service ohp-openvpn.service 2>/dev/null || warn "Start OHP gagal (cek manual — definisi unit ini hasil rekonstruksi)."
ok "OHP terpasang (8181/8282/8383)."

# ---------- sslh (multiplexer port 700) ----------
langkah "Menginstall sslh"
echo 'sslh sslh/inetd_or_standalone select standalone' | debconf-set-selections
DEBIAN_FRONTEND=noninteractive apt-get install -y sslh || warn "Install sslh gagal (tidak fatal)."
dl "${RAW_BASE}/config/sslh.conf" /etc/default/sslh
chmod 644 /etc/default/sslh
mkdir -p /var/run/sslh
chown sslh:sslh /var/run/sslh 2>/dev/null || true
echo 'd /run/sslh 0755 sslh sslh' > /etc/tmpfiles.d/sslh.conf
systemd-tmpfiles --create 2>/dev/null || true
systemctl enable sslh 2>/dev/null || true
systemctl restart sslh 2>/dev/null || warn "Start sslh gagal (cek manual)."
ok "sslh terpasang (port 700)."

# ---------- Squid (HTTP proxy) ----------
# Installer pihak ketiga (serverok) — dipertahankan dari alur install lama.
langkah "Menginstall Squid"
if ! curl -fsSL --connect-timeout 20 --max-time 120 \
        https://raw.githubusercontent.com/serverok/squid-proxy-installer/master/squid3-install.sh \
        -o /tmp/squid3-install.sh; then
    warn "Gagal mengunduh installer Squid (dilewati)."
else
    bash /tmp/squid3-install.sh >/dev/null 2>&1 || warn "Install Squid gagal (tidak fatal)."
    rm -f /tmp/squid3-install.sh
    ok "Squid terpasang (8080/3128)."
fi

# ---------- OpenVPN ----------
langkah "Menginstall OpenVPN"
dl "${RAW_BASE}/ssh/openvpn/install.sh" /tmp/foundervpn-openvpn.sh
chmod +x /tmp/foundervpn-openvpn.sh
# Catatan: script OpenVPN menghapus dirinya sendiri setelah jalan (rm -f $0).
bash /tmp/foundervpn-openvpn.sh || warn "Install OpenVPN gagal (cek manual: bash /tmp/foundervpn-openvpn.sh)."
ok "OpenVPN terpasang (1194/2200)."

# ---------- rclone (untuk backup) ----------
langkah "Menginstall rclone"
curl -s https://rclone.org/install.sh | bash >/dev/null 2>&1 || warn "Install rclone gagal (tidak fatal)."
# PENTING: config rclone TIDAK diambil dari repo pihak ketiga mana pun (alur lama
# mengambil rclone.conf dari repo orang lain — berisiko). Buat remote Google
# Drive sendiri sekali saja dengan perintah: rclone config
# (beri nama remote: dr). Menu backup memakai remote dr:backup/.
if command -v rclone >/dev/null 2>&1; then
    ok "rclone terinstall. Jangan lupa: jalankan 'rclone config' (remote dr) sebelum memakai menu backup."
else
    warn "rclone tidak terinstall."
fi

# ---------- vnstat & speedtest ----------
langkah "Menginstall vnstat & speedtest"
apt-get install -y vnstat libsqlite3-dev >/dev/null 2>&1 || warn "Install vnstat gagal (tidak fatal)."
systemctl restart vnstat 2>/dev/null || true
systemctl enable vnstat 2>/dev/null || true
curl -s https://packagecloud.io/install/repositories/ookla/speedtest-cli/script.deb.sh | bash >/dev/null 2>&1 || true
apt-get install -y speedtest >/dev/null 2>&1 || warn "Install speedtest gagal (tidak fatal)."
ok "vnstat & speedtest terpasang."

# ---------- Docker + engine panel ----------
langkah "Menginstall Docker & engine panel"
if ! command -v docker >/dev/null 2>&1; then
    apt-get install -y docker.io docker-compose-plugin || warn "Install docker gagal — engine panel butuh docker."
fi
butuh docker
# Engine panel dipasang lewat script pihak ketiga (GawrAme/Marzban-scripts).
# Script itu yang membuat /opt/marzban (.env + docker-compose.yml) dan
# menjalankan stack docker-nya. Kredensial admin diteruskan lewat environment
# (konvensi panel: SUDO_USERNAME / SUDO_PASSWORD) dan ditulis juga ke .env
# setelah install, supaya tidak hilang kalau script upstream tidak membacanya.
info "Menjalankan installer engine panel (GawrAme/Marzban-scripts)..."
if SUDO_USERNAME="$PANEL_USER" SUDO_PASSWORD="$PANEL_PASS" \
        bash -c "$(curl -fsSL https://github.com/GawrAme/Marzban-scripts/raw/master/marzban.sh)" @ install; then
    ok "Engine panel terinstall."
else
    fail "Install engine panel gagal. Cek log di atas / koneksi internet, lalu jalankan ulang installer."
fi
# Pastikan kredensial admin ada di .env (kalau script upstream tidak menulisnya).
ENV_FILE="/opt/marzban/.env"
if [ -f "$ENV_FILE" ]; then
    grep -q "^SUDO_USERNAME=" "$ENV_FILE" || echo "SUDO_USERNAME=${PANEL_USER}" >> "$ENV_FILE"
    grep -q "^SUDO_PASSWORD=" "$ENV_FILE" || echo "SUDO_PASSWORD=${PANEL_PASS}" >> "$ENV_FILE"
    chmod 600 "$ENV_FILE"
else
    warn "File $ENV_FILE tidak ditemukan — cek manual isi /opt/marzban/."
fi

# ---------- menu CLI ----------
langkah "Memasang menu CLI"
# Menu SSH
for f in addssh cek-ssh delete-ssh member-ssh menu-ssh renew-ssh xp-ssh; do
    dl "${RAW_BASE}/ssh/menu/${f}.sh" "/usr/local/sbin/${f}"
    chmod +x "/usr/local/sbin/${f}"
done
# Menu sistem
for f in backup bmenu cekservice change-domain crt menu menu-bot restore; do
    dl "${RAW_BASE}/system/menu/${f}.sh" "/usr/local/sbin/${f}"
    chmod +x "/usr/local/sbin/${f}"
done
# Hapus user SSH yang expired — cron setiap menit.
CRON_XP="* * * * * root xp-ssh"
grep -qF "$CRON_XP" /etc/crontab 2>/dev/null || echo "$CRON_XP" >> /etc/crontab
systemctl restart cron 2>/dev/null || true
ok "Menu CLI terpasang (perintah: menu, menu-ssh, backup, restore, crt, ...)."

# ---------- restart stack panel (agar config baru termuat) ----------
langkah "Menyalakan ulang stack panel"
cd /opt/marzban 2>/dev/null || fail "Direktori /opt/marzban tidak ditemukan setelah install engine."
docker compose restart >/dev/null 2>&1 || docker compose up -d >/dev/null 2>&1 || warn "Restart stack panel gagal (cek: cd /opt/marzban && docker compose ps)."
sleep 3
if docker ps --format '{{.Names}}' 2>/dev/null | grep -q "marzban"; then
    ok "Container panel berjalan."
else
    warn "Container panel belum terlihat jalan — cek manual: cd /opt/marzban && docker compose ps"
fi
cd /root || true

# ---------- ringkasan install ----------
INFO_FILE="/root/foundervpn-info.txt"
{
    echo "FounderVPN — info install"
    echo "Domain      : $DOMAIN"
    echo "Panel       : https://$DOMAIN/dashboard"
    echo "Panel user  : $PANEL_USER"
    echo "Panel pass  : $PANEL_PASS"
    echo "SS password : $SS_PASSWORD"
    echo "Sertifikat  : /var/lib/marzban/xray.crt | /var/lib/marzban/xray.key"
    echo "Tanggal     : $(date '+%Y-%m-%d %H:%M %Z')"
} > "$INFO_FILE"
chmod 600 "$INFO_FILE"

echo ""
echo -e "\e[96m================================================\e[0m"
echo -e "\e[92m  FounderVPN berhasil diinstall!\e[0m"
echo -e "\e[96m================================================\e[0m"
echo -e " Panel   : https://$DOMAIN/dashboard"
echo -e " User    : $PANEL_USER"
echo -e " Domain  : $DOMAIN"
echo -e " Info lengkap (termasuk password) tersimpan di: $INFO_FILE"
echo -e " Perintah menu: menu"
echo -e " Setelah install, jalankan 'crt' dari menu untuk renew sertifikat."
echo -e " NOTIFIKASI TELEGRAM saat install dimatikan (tidak ada token hardcode)."
echo ""

# ---------- reboot ----------
read -rp "Sistem perlu di-reboot. Reboot sekarang? [y/n] (Default: y): " REBOOT_NOW
REBOOT_NOW=${REBOOT_NOW:-y}
if [[ "$REBOOT_NOW" =~ ^[yY]$ ]]; then
    echo "Instalasi selesai. Reboot..."
    reboot
else
    echo "Instalasi selesai. Jangan lupa reboot VPS nanti."
fi
