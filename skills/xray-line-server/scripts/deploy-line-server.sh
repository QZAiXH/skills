#!/usr/bin/env bash
set -euo pipefail

usage() {
  cat <<'EOF'
deploy-line-server.sh

Run on a target Ubuntu line server as root.

Required env:
  DOMAIN                 XHTTP hostname
  CF_TOKEN or CF_Token   Cloudflare token for acme.sh DNS-01
  REALITY_SERVER_NAME    REALITY server name
  REALITY_TARGET         REALITY target host:port

Optional env:
  LINE_LABEL             label for output, default: line
  SSH_PORT               SSH port to allow in UFW, default: 22
  ACME_EMAIL             default: admin@DOMAIN
  DIRECT_UUID            generated when empty
  XHTTP_PATH             generated when empty
  REALITY_SHORT_ID       generated when empty

Optional landing env, all required together:
  LANDING_ENDPOINT       host:port
  LANDING_PUBLIC_KEY     landing WireGuard public key
  WG_ADDRESS             line WireGuard address
  LANDING_ALLOWED_IPS    comma-separated WireGuard allowed routes
  LANDING_UUID           generated when empty

Modes:
  --dry-run              validate env and print plan; no changes
  --print-env            print env template
  --help                 show this help
EOF
}

print_env() {
  cat <<'EOF'
DOMAIN=
CF_TOKEN=
REALITY_SERVER_NAME=
REALITY_TARGET=
LINE_LABEL=line
SSH_PORT=22

# Optional landing:
# LANDING_ENDPOINT=
# LANDING_PUBLIC_KEY=
# WG_ADDRESS=
# LANDING_ALLOWED_IPS=
EOF
}

die() { echo "error: $*" >&2; exit 1; }
need_cmd() { command -v "$1" >/dev/null 2>&1 || die "missing command: $1"; }
rand_uuid() { cat /proc/sys/kernel/random/uuid; }
rand_hex() { openssl rand -hex "$1"; }

case "${1:-}" in
  --help|-h) usage; exit 0 ;;
  --print-env) print_env; exit 0 ;;
  --dry-run) DRY_RUN=1 ;;
  "") DRY_RUN="${DRY_RUN:-0}" ;;
  *) die "unknown argument: $1" ;;
esac

DOMAIN="${DOMAIN:-}"
CF_TOKEN="${CF_TOKEN:-${CF_Token:-}}"
LINE_LABEL="${LINE_LABEL:-line}"
SSH_PORT="${SSH_PORT:-22}"
REALITY_SERVER_NAME="${REALITY_SERVER_NAME:-}"
REALITY_TARGET="${REALITY_TARGET:-}"
STATE_DIR="${STATE_DIR:-/root/xray-plan}"
XHTTP_PORT="${XHTTP_PORT:-8443}"
REALITY_PORT="${REALITY_PORT:-443}"

LANDING_ENDPOINT="${LANDING_ENDPOINT:-}"
LANDING_PUBLIC_KEY="${LANDING_PUBLIC_KEY:-}"
WG_ADDRESS="${WG_ADDRESS:-}"
LANDING_ALLOWED_IPS="${LANDING_ALLOWED_IPS:-}"
LANDING_ENABLED=0
if [ -n "$LANDING_ENDPOINT$LANDING_PUBLIC_KEY$WG_ADDRESS" ]; then
  [ -n "$LANDING_ENDPOINT" ] || die "LANDING_ENDPOINT is required when landing is enabled"
  [ -n "$LANDING_PUBLIC_KEY" ] || die "LANDING_PUBLIC_KEY is required when landing is enabled"
  [ -n "$WG_ADDRESS" ] || die "WG_ADDRESS is required when landing is enabled"
  LANDING_ENABLED=1
fi

[ -n "$DOMAIN" ] || die "DOMAIN is required"
[ -n "$CF_TOKEN" ] || die "CF_TOKEN or CF_Token is required"
[ -n "$REALITY_SERVER_NAME" ] || die "REALITY_SERVER_NAME is required"
[ -n "$REALITY_TARGET" ] || die "REALITY_TARGET is required"
ACME_EMAIL="${ACME_EMAIL:-admin@$DOMAIN}"

if [ "${DRY_RUN:-0}" = "1" ]; then
  echo "dry_run=1"
  echo "domain=$DOMAIN"
  echo "line_label=$LINE_LABEL"
  echo "ssh_port=$SSH_PORT"
  echo "landing_enabled=$LANDING_ENABLED"
  [ "$LANDING_ENABLED" = "1" ] && echo "wg_address=$WG_ADDRESS"
  exit 0
fi

[ "$(id -u)" = "0" ] || die "run as root"

export DEBIAN_FRONTEND=noninteractive
apt-get update -y
apt-get install -y curl wget unzip ca-certificates openssl socat cron ufw wireguard-tools iproute2 python3

for svc in sing-box v2ray hysteria-server hysteria trojan-go naiveproxy tuic-server x-ui 3x-ui; do
  systemctl disable --now "$svc" >/dev/null 2>&1 || true
done

pkgs=""
for pkg in sing-box v2ray hysteria trojan-go naiveproxy tuic-server x-ui 3x-ui; do
  if dpkg-query -W -f='${Status}' "$pkg" 2>/dev/null | grep -q 'install ok installed'; then
    pkgs="$pkgs $pkg"
  fi
done
if [ -n "$pkgs" ]; then
  apt-get purge -y $pkgs || true
  apt-get autoremove -y || true
fi
rm -rf /etc/sing-box /usr/local/etc/sing-box /etc/v2ray /usr/local/etc/v2ray \
  /etc/hysteria /etc/trojan-go /etc/naiveproxy /etc/tuic \
  /etc/x-ui /usr/local/x-ui /etc/3x-ui /usr/local/3x-ui

bash -c "$(curl -fsSL https://github.com/XTLS/Xray-install/raw/main/install-release.sh)" @ install

install -d -m 700 "$STATE_DIR"
[ -s "$STATE_DIR/direct_uuid" ] || printf '%s\n' "${DIRECT_UUID:-$(rand_uuid)}" > "$STATE_DIR/direct_uuid"
if [ "$LANDING_ENABLED" = "1" ]; then
  [ -s "$STATE_DIR/landing_uuid" ] || printf '%s\n' "${LANDING_UUID:-$(rand_uuid)}" > "$STATE_DIR/landing_uuid"
  [ -s "$STATE_DIR/wg_private" ] || wg genkey > "$STATE_DIR/wg_private"
  wg pubkey < "$STATE_DIR/wg_private" > "$STATE_DIR/wg_public"
  printf '%s\n' "$LANDING_PUBLIC_KEY" > "$STATE_DIR/landing_publickey"
fi
[ -s "$STATE_DIR/reality_keys" ] || xray x25519 > "$STATE_DIR/reality_keys"
[ -s "$STATE_DIR/reality_short_id" ] || printf '%s\n' "${REALITY_SHORT_ID:-$(rand_hex 8)}" > "$STATE_DIR/reality_short_id"
[ -s "$STATE_DIR/xhttp_path" ] || printf '%s\n' "${XHTTP_PATH:-/x-$(rand_hex 8)}" > "$STATE_DIR/xhttp_path"
chmod 600 "$STATE_DIR"/*

if [ ! -x /root/.acme.sh/acme.sh ]; then
  curl -fsSL https://get.acme.sh | sh -s "email=$ACME_EMAIL"
fi
/root/.acme.sh/acme.sh --set-default-ca --server letsencrypt
export CF_Token="$CF_TOKEN"
install -d -m 700 /etc/ssl/xray
/root/.acme.sh/acme.sh --issue --dns dns_cf -d "$DOMAIN" --server letsencrypt --keylength ec-256
/root/.acme.sh/acme.sh --install-cert -d "$DOMAIN" --ecc \
  --fullchain-file "/etc/ssl/xray/${DOMAIN}.pem" \
  --key-file "/etc/ssl/xray/${DOMAIN}.key" \
  --reloadcmd "chown -R nobody:nogroup /etc/ssl/xray && chmod 700 /etc/ssl/xray && chmod 600 /etc/ssl/xray/* && systemctl restart xray"
chown -R nobody:nogroup /etc/ssl/xray
chmod 700 /etc/ssl/xray
chmod 600 /etc/ssl/xray/*

DIRECT_UUID="$(cat "$STATE_DIR/direct_uuid")"
LANDING_UUID=""
[ "$LANDING_ENABLED" = "1" ] && LANDING_UUID="$(cat "$STATE_DIR/landing_uuid")"
WG_SECRET=""
[ "$LANDING_ENABLED" = "1" ] && WG_SECRET="$(cat "$STATE_DIR/wg_private")"
REALITY_PRIVATE="$(awk '/PrivateKey:/ {print $2}' "$STATE_DIR/reality_keys" | tail -1)"
REALITY_PUBLIC="$(awk '/PublicKey/ {print $NF}' "$STATE_DIR/reality_keys" | tail -1)"
REALITY_SHORT="$(cat "$STATE_DIR/reality_short_id")"
XHTTP_PATH="$(cat "$STATE_DIR/xhttp_path")"
CERT="/etc/ssl/xray/${DOMAIN}.pem"
KEY="/etc/ssl/xray/${DOMAIN}.key"

export LINE_LABEL DOMAIN XHTTP_PORT REALITY_PORT DIRECT_UUID LANDING_UUID LANDING_ENABLED
export WG_SECRET WG_ADDRESS LANDING_ENDPOINT LANDING_PUBLIC_KEY LANDING_ALLOWED_IPS
export REALITY_PRIVATE REALITY_SERVER_NAME REALITY_TARGET REALITY_SHORT XHTTP_PATH CERT KEY

python3 - <<'PY' > /usr/local/etc/xray/config.json
import json, os

landing = os.environ["LANDING_ENABLED"] == "1"
direct_uuid = os.environ["DIRECT_UUID"]
landing_uuid = os.environ.get("LANDING_UUID", "")

reality_clients = [{"id": direct_uuid, "email": "direct", "flow": "xtls-rprx-vision"}]
xhttp_clients = [{"id": direct_uuid, "email": "direct"}]
if landing:
    reality_clients.append({"id": landing_uuid, "email": "landing", "flow": "xtls-rprx-vision"})
    xhttp_clients.append({"id": landing_uuid, "email": "landing"})

outbounds = [
    {"tag": "direct", "protocol": "freedom", "settings": {"domainStrategy": "UseIPv4"}},
    {"tag": "blocked", "protocol": "blackhole"},
]
rules = [{"type": "field", "ip": ["geoip:private"], "outboundTag": "blocked"}]
if landing:
    allowed = os.environ.get("LANDING_ALLOWED_IPS", "")
    allowed_ips = [item.strip() for item in allowed.split(",") if item.strip()]
    if not allowed_ips:
        allowed_ips = ["0.0.0.0/0"]
    outbounds.insert(1, {
        "tag": "landing-wireguard",
        "protocol": "wireguard",
        "settings": {
            "secretKey": os.environ["WG_SECRET"],
            "address": [os.environ["WG_ADDRESS"]],
            "peers": [{
                "endpoint": os.environ["LANDING_ENDPOINT"],
                "publicKey": os.environ["LANDING_PUBLIC_KEY"],
                "allowedIPs": allowed_ips,
                "keepAlive": 25,
            }],
            "noKernelTun": True,
            "mtu": 1420,
            "domainStrategy": "ForceIPv4",
        },
    })
    rules.append({"type": "field", "user": ["landing"], "outboundTag": "landing-wireguard"})
rules.append({"type": "field", "user": ["direct"], "outboundTag": "direct"})

cfg = {
    "log": {"loglevel": "warning"},
    "inbounds": [
        {
            "tag": "vless-reality",
            "listen": "0.0.0.0",
            "port": int(os.environ["REALITY_PORT"]),
            "protocol": "vless",
            "settings": {"clients": reality_clients, "decryption": "none"},
            "streamSettings": {
                "network": "raw",
                "security": "reality",
                "realitySettings": {
                    "show": False,
                    "target": os.environ["REALITY_TARGET"],
                    "serverNames": [os.environ["REALITY_SERVER_NAME"]],
                    "privateKey": os.environ["REALITY_PRIVATE"],
                    "shortIds": [os.environ["REALITY_SHORT"]],
                },
            },
        },
        {
            "tag": "vless-xhttp",
            "listen": "0.0.0.0",
            "port": int(os.environ["XHTTP_PORT"]),
            "protocol": "vless",
            "settings": {"clients": xhttp_clients, "decryption": "none"},
            "streamSettings": {
                "network": "xhttp",
                "security": "tls",
                "tlsSettings": {
                    "alpn": ["h2", "http/1.1"],
                    "certificates": [{
                        "certificateFile": os.environ["CERT"],
                        "keyFile": os.environ["KEY"],
                    }],
                },
                "xhttpSettings": {
                    "path": os.environ["XHTTP_PATH"],
                    "mode": "packet-up",
                },
            },
        },
    ],
    "outbounds": outbounds,
    "routing": {"domainStrategy": "AsIs", "rules": rules},
}
print(json.dumps(cfg, indent=2))
PY

xray run -test -config /usr/local/etc/xray/config.json
systemctl enable --now xray
systemctl restart xray

ufw allow "${SSH_PORT}/tcp" || true
ufw allow "${REALITY_PORT}/tcp" || true
for ip in $(curl -fsSL https://www.cloudflare.com/ips-v4); do
  ufw allow from "$ip" to any port "$XHTTP_PORT" proto tcp || true
done
for ip in $(curl -fsSL https://www.cloudflare.com/ips-v6); do
  ufw allow from "$ip" to any port "$XHTTP_PORT" proto tcp || true
done
ufw deny "${XHTTP_PORT}/tcp" || true
ufw --force enable || true

echo "DEPLOY_OK"
echo "label=$LINE_LABEL"
echo "domain=$DOMAIN"
echo "direct_uuid=$DIRECT_UUID"
[ "$LANDING_ENABLED" = "1" ] && echo "landing_uuid=$LANDING_UUID"
echo "reality_public_key=$REALITY_PUBLIC"
echo "reality_short_id=$REALITY_SHORT"
echo "xhttp_path=$XHTTP_PATH"
[ "$LANDING_ENABLED" = "1" ] && echo "line_wg_public_key=$(cat "$STATE_DIR/wg_public")"
ss -lntup | grep -E ":(${REALITY_PORT}|${XHTTP_PORT})" || true
