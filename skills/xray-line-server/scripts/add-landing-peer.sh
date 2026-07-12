#!/usr/bin/env bash
set -euo pipefail

usage() {
  cat <<'EOF'
add-landing-peer.sh

Run on a landing server as root.

Required env:
  LINE_WG_PUBLIC_KEY   line server WireGuard public key
  LINE_ALLOWED_IP      line server WG address

Recommended env:
  LINE_PUBLIC_IP       line server public IP; allows 51820/udp from it in UFW

Optional env:
  WG_IFACE             default: wg0
  WG_CONF              default: /etc/wireguard/WG_IFACE.conf
  OUT_IFACE            outbound interface for NAT; auto-detected
  WG_NAT_CIDR          NAT source CIDR; default: first connected IPv4 route on WG_IFACE
  WG_PORT              default: current wg listen port or 51820

Modes:
  --dry-run            validate env and print plan; no changes
  --help               show this help
EOF
}

die() { echo "error: $*" >&2; exit 1; }

case "${1:-}" in
  --help|-h) usage; exit 0 ;;
  --dry-run) DRY_RUN=1 ;;
  "") DRY_RUN="${DRY_RUN:-0}" ;;
  *) die "unknown argument: $1" ;;
esac

LINE_WG_PUBLIC_KEY="${LINE_WG_PUBLIC_KEY:-}"
LINE_ALLOWED_IP="${LINE_ALLOWED_IP:-}"
LINE_PUBLIC_IP="${LINE_PUBLIC_IP:-}"
WG_IFACE="${WG_IFACE:-wg0}"
WG_CONF="${WG_CONF:-/etc/wireguard/${WG_IFACE}.conf}"
OUT_IFACE="${OUT_IFACE:-}"
WG_NAT_CIDR="${WG_NAT_CIDR:-}"
WG_PORT="${WG_PORT:-}"

[ -n "$LINE_WG_PUBLIC_KEY" ] || die "LINE_WG_PUBLIC_KEY is required"
[ -n "$LINE_ALLOWED_IP" ] || die "LINE_ALLOWED_IP is required"

if [ "${DRY_RUN:-0}" = "1" ]; then
  echo "dry_run=1"
  echo "wg_iface=$WG_IFACE"
  echo "line_allowed_ip=$LINE_ALLOWED_IP"
  [ -n "$LINE_PUBLIC_IP" ] && echo "line_public_ip=$LINE_PUBLIC_IP"
  exit 0
fi

[ "$(id -u)" = "0" ] || die "run as root"
command -v wg >/dev/null 2>&1 || die "missing wg"
command -v ufw >/dev/null 2>&1 || die "missing ufw"
[ -f "$WG_CONF" ] || die "missing $WG_CONF"
wg show "$WG_IFACE" >/dev/null 2>&1 || die "$WG_IFACE is not active"

OUT_IFACE="${OUT_IFACE:-$(ip route show default | awk '/^default/ {for (i=1;i<=NF;i++) if ($i=="dev") {print $(i+1); exit}}')}"
[ -n "$OUT_IFACE" ] || die "cannot detect OUT_IFACE"
WG_PORT="${WG_PORT:-$(wg show "$WG_IFACE" listen-port 2>/dev/null || true)}"
WG_PORT="${WG_PORT:-51820}"
WG_NAT_CIDR="${WG_NAT_CIDR:-$(ip -4 route show dev "$WG_IFACE" scope link | awk '{print $1; exit}')}"
WG_NAT_CIDR="${WG_NAT_CIDR:-$LINE_ALLOWED_IP}"
[ -n "$WG_NAT_CIDR" ] || die "cannot detect WG_NAT_CIDR"

if ! wg show "$WG_IFACE" allowed-ips | awk '{print $2}' | grep -Fxq "$LINE_ALLOWED_IP"; then
  wg set "$WG_IFACE" peer "$LINE_WG_PUBLIC_KEY" allowed-ips "$LINE_ALLOWED_IP"
fi

if ! grep -Fq "$LINE_WG_PUBLIC_KEY" "$WG_CONF"; then
  cp -a "$WG_CONF" "$WG_CONF.bak.$(date +%Y%m%d%H%M%S)"
  cat >> "$WG_CONF" <<EOF

# line server added by xray-line-server
[Peer]
PublicKey = $LINE_WG_PUBLIC_KEY
AllowedIPs = $LINE_ALLOWED_IP
EOF
fi

sysctl -w net.ipv4.ip_forward=1 >/dev/null
if ! grep -q '^net.ipv4.ip_forward=1' /etc/sysctl.conf; then
  printf '\nnet.ipv4.ip_forward=1\n' >> /etc/sysctl.conf
fi

if [ -n "$LINE_PUBLIC_IP" ]; then
  ufw allow from "$LINE_PUBLIC_IP" to any port "$WG_PORT" proto udp >/dev/null || true
fi
ufw route allow in on "$WG_IFACE" out on "$OUT_IFACE" from "$LINE_ALLOWED_IP" >/dev/null 2>&1 || true

if ! grep -q -- "-A POSTROUTING -s $WG_NAT_CIDR -o $OUT_IFACE -j MASQUERADE" /etc/ufw/before.rules; then
  cp -a /etc/ufw/before.rules /etc/ufw/before.rules.bak.$(date +%Y%m%d%H%M%S)
  awk -v out="$OUT_IFACE" -v cidr="$WG_NAT_CIDR" '
    BEGIN { inserted=0 }
    /^\*filter/ && !inserted {
      print "*nat"
      print ":POSTROUTING ACCEPT [0:0]"
      print "-A POSTROUTING -s " cidr " -o " out " -j MASQUERADE"
      print "COMMIT"
      print ""
      inserted=1
    }
    { print }
  ' /etc/ufw/before.rules > /etc/ufw/before.rules.tmp
  mv /etc/ufw/before.rules.tmp /etc/ufw/before.rules
fi

ufw reload >/dev/null || true

echo "LANDING_PEER_OK"
wg show "$WG_IFACE" allowed-ips
