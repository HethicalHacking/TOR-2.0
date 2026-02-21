#!/data/data/com.termux/files/usr/bin/bash

# ==============================
# 1. UPDATE & INSTALL
# ==============================
pkg update -y && pkg upgrade -y
pkg install tor proxychains-ng iptables curl -y

TOR_DIR="/data/data/com.termux/files/usr"
TOR_DATA="$TOR_DIR/var/lib/tor"
TOR_ETC="$TOR_DIR/etc/tor"

mkdir -p $TOR_DATA

# ==============================
# 2. TOR CONFIG (NO DNSMASQ)
# ==============================

cat > $TOR_ETC/torrc <<EOF
UseBridges 1
ClientTransportPlugin obfs4 exec $TOR_DIR/bin/obfs4proxy

# 👉 INSERT STATIC BRIDGES OBTAINED VIA EMAIL BELOW
# Bridge obfs4 x.x.x.x:yyyy fingerprint cert=XXXX iat-mode=0

AvoidDiskWrites 1
DisableAllSwap 1

SOCKSPort 9050
TransPort 9040
DNSPort 5353
AutomapHostsOnResolve 1

ClientOnly 1
DataDirectory $TOR_DATA
EOF

# ==============================
# 3. PROXYCHAINS STRICT MODE
# ==============================

mkdir -p ~/.proxychains

cat > ~/.proxychains/proxychains.conf <<EOF
strict_chain
proxy_dns
tcp_read_time_out 15000
tcp_connect_time_out 8000

[ProxyList]
socks5 127.0.0.1 9050
EOF

# ==============================
# 4. TOR-ONLY FIREWALL (REAL KILL SWITCH)
# ==============================

iptables -F
iptables -t nat -F

iptables -P INPUT DROP
iptables -P OUTPUT DROP
iptables -P FORWARD DROP

# Allow loopback traffic
iptables -A INPUT -i lo -j ACCEPT
iptables -A OUTPUT -o lo -j ACCEPT

# Allow traffic only to Tor ports
iptables -A OUTPUT -p tcp --dport 9050 -j ACCEPT
iptables -A OUTPUT -p tcp --dport 9040 -j ACCEPT
iptables -A OUTPUT -p udp --dport 5353 -j ACCEPT

# Allow Tor process to access external network
TOR_UID=$(id -u)
iptables -A OUTPUT -m owner --uid-owner $TOR_UID -j ACCEPT

# ==============================
# 5. START TOR
# ==============================

tor &
sleep 20

# ==============================
# 6. ANONYMITY TEST
# ==============================

if proxychains curl -s --max-time 15 https://check.torproject.org/api/ip | grep -q '"IsTor":true'; then
    echo "✅ Tor is active."
    proxychains curl -s ifconfig.me
else
    echo "❌ Tor is not operational."
    exit 1
fi

# ==============================
# 7. SAFE CIRCUIT ROTATION (HUP SIGNAL)
# ==============================

echo "🔄 Rotating circuit every 10 minutes..."

while true; do
    sleep 600
    kill -HUP $(pgrep -f tor)
done &