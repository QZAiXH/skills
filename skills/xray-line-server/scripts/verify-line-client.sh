#!/usr/bin/env bash
set -euo pipefail

usage() {
  cat <<'EOF'
verify-line-client.sh

Run on an outside host with xray and curl.

Required env:
  LINE_IP
  DOMAIN
  DIRECT_UUID
  REALITY_PUBLIC_KEY
  REALITY_SHORT_ID
  REALITY_SERVER_NAME
  XHTTP_PATH
  TEST_URL

Optional landing env:
  LANDING_UUID
  EXPECT_LANDING_IP

Optional env:
  EXPECT_DIRECT_IP    default: LINE_IP
  REALITY_PORT        default: 443
  XHTTP_PORT          default: 8443
  SOCKS_LISTEN        default: 127.0.0.1
  BASE_PORT           default: 21800

Modes:
  --dry-run           validate env and print plan; no network
  --help              show this help
EOF
}

die() { echo "error: $*" >&2; exit 1; }
need_env() { eval "[ -n \"\${$1:-}\" ]" || die "$1 is required"; }
need_cmd() { command -v "$1" >/dev/null 2>&1 || die "missing command: $1"; }

case "${1:-}" in
  --help|-h) usage; exit 0 ;;
  --dry-run) DRY_RUN=1 ;;
  "") DRY_RUN="${DRY_RUN:-0}" ;;
  *) die "unknown argument: $1" ;;
esac

need_env LINE_IP
need_env DOMAIN
need_env DIRECT_UUID
need_env REALITY_PUBLIC_KEY
need_env REALITY_SHORT_ID
need_env REALITY_SERVER_NAME
need_env XHTTP_PATH
need_env TEST_URL

EXPECT_DIRECT_IP="${EXPECT_DIRECT_IP:-$LINE_IP}"
EXPECT_LANDING_IP="${EXPECT_LANDING_IP:-}"
LANDING_UUID="${LANDING_UUID:-}"
REALITY_PORT="${REALITY_PORT:-443}"
XHTTP_PORT="${XHTTP_PORT:-8443}"
SOCKS_LISTEN="${SOCKS_LISTEN:-127.0.0.1}"
BASE_PORT="${BASE_PORT:-21800}"

if [ "${DRY_RUN:-0}" = "1" ]; then
  echo "dry_run=1"
  echo "line_ip=$LINE_IP"
  echo "domain=$DOMAIN"
  echo "verify_landing=$([ -n "$LANDING_UUID" ] && echo 1 || echo 0)"
  exit 0
fi

need_cmd xray
need_cmd curl

workdir="$(mktemp -d /tmp/xray-line-verify.XXXXXX)"
cleanup() {
  for f in "$workdir"/*.pid; do
    [ -f "$f" ] && kill "$(cat "$f")" >/dev/null 2>&1 || true
  done
  rm -rf "$workdir"
}
trap cleanup EXIT

make_reality() {
  local port="$1" uuid="$2" file="$3"
  cat > "$file" <<EOF
{
  "log": {"loglevel":"warning"},
  "inbounds": [{"listen":"$SOCKS_LISTEN","port":$port,"protocol":"socks","settings":{"udp":true}}],
  "outbounds": [{
    "protocol":"vless",
    "settings":{"vnext":[{"address":"$LINE_IP","port":$REALITY_PORT,"users":[{"id":"$uuid","encryption":"none","flow":"xtls-rprx-vision"}]}]},
    "streamSettings":{"network":"raw","security":"reality","realitySettings":{"serverName":"$REALITY_SERVER_NAME","fingerprint":"chrome","publicKey":"$REALITY_PUBLIC_KEY","shortId":"$REALITY_SHORT_ID","spiderX":"/"}}
  }]
}
EOF
}

make_xhttp() {
  local port="$1" uuid="$2" file="$3"
  cat > "$file" <<EOF
{
  "log": {"loglevel":"warning"},
  "inbounds": [{"listen":"$SOCKS_LISTEN","port":$port,"protocol":"socks","settings":{"udp":true}}],
  "outbounds": [{
    "protocol":"vless",
    "settings":{"vnext":[{"address":"$DOMAIN","port":$XHTTP_PORT,"users":[{"id":"$uuid","encryption":"none"}]}]},
    "streamSettings":{"network":"xhttp","security":"tls","tlsSettings":{"serverName":"$DOMAIN","alpn":["h2","http/1.1"],"fingerprint":"chrome"},"xhttpSettings":{"path":"$XHTTP_PATH","mode":"packet-up"}}
  }]
}
EOF
}

run_client() {
  local name="$1" port="$2" file="$3"
  xray run -test -config "$file" >/dev/null
  (timeout 45 xray run -config "$file" >"$workdir/$name.log" 2>&1 & echo $! > "$workdir/$name.pid")
  sleep 2
  curl -4 -fsS --socks5-hostname "$SOCKS_LISTEN:$port" --max-time 25 "$TEST_URL"
}

rd_port=$((BASE_PORT + 1))
xd_port=$((BASE_PORT + 2))
make_reality "$rd_port" "$DIRECT_UUID" "$workdir/reality-direct.json"
make_xhttp "$xd_port" "$DIRECT_UUID" "$workdir/xhttp-direct.json"
rd="$(run_client reality-direct "$rd_port" "$workdir/reality-direct.json")"
xd="$(run_client xhttp-direct "$xd_port" "$workdir/xhttp-direct.json")"
echo "reality_direct=$rd"
echo "xhttp_direct=$xd"
[ "$rd" = "$EXPECT_DIRECT_IP" ] || die "REALITY direct expected $EXPECT_DIRECT_IP got $rd"
[ "$xd" = "$EXPECT_DIRECT_IP" ] || die "XHTTP direct expected $EXPECT_DIRECT_IP got $xd"

if [ -n "$LANDING_UUID" ]; then
  [ -n "$EXPECT_LANDING_IP" ] || die "EXPECT_LANDING_IP is required with LANDING_UUID"
  rl_port=$((BASE_PORT + 3))
  xl_port=$((BASE_PORT + 4))
  make_reality "$rl_port" "$LANDING_UUID" "$workdir/reality-landing.json"
  make_xhttp "$xl_port" "$LANDING_UUID" "$workdir/xhttp-landing.json"
  rl="$(run_client reality-landing "$rl_port" "$workdir/reality-landing.json")"
  xl="$(run_client xhttp-landing "$xl_port" "$workdir/xhttp-landing.json")"
  echo "reality_landing=$rl"
  echo "xhttp_landing=$xl"
  [ "$rl" = "$EXPECT_LANDING_IP" ] || die "REALITY landing expected $EXPECT_LANDING_IP got $rl"
  [ "$xl" = "$EXPECT_LANDING_IP" ] || die "XHTTP landing expected $EXPECT_LANDING_IP got $xl"
fi

echo "VERIFY_OK"
