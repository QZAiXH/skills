---
name: xray-line-server
description: Deploy or extend Xray line servers with VLESS REALITY, Cloudflare XHTTP/TLS via acme.sh, optional WireGuard landing egress, Cloudflare DNS/cache rules, verification, and optional generic Clash/Mihomo proxy snippets. Use when the user asks to set up another proxy line machine, clone the existing Xray server pattern to a new VPS, add optional landing through another server, clean old sing-box/v2ray proxy components, output client connection values, or generate client proxy snippets after deployment.
---

# Xray Line Server

Use scripts first. Keep machine-specific values in environment variables or user-provided command arguments. Do not store public IP addresses, real deployment hostnames/domains, UUIDs, client paths, deployment labels, tokens, private keys, SSH credentials, or WireGuard/Xray keys in the skill. Generic local or wildcard addresses such as `127.0.0.1` and `0.0.0.0` are acceptable when scripts need them.

## Workflow

1. Collect parameters: line server SSH access, public IP, XHTTP domain, Cloudflare token, label, and optional landing server details. If landing is absent, deploy direct-only.
2. Configure Cloudflare from the local machine:
   ```bash
   CF_TOKEN="$CF_TOKEN" scripts/cloudflare-xhttp.py --zone "$ZONE" --domain "$DOMAIN" --ip "$LINE_PUBLIC_IPV4"
   ```
3. Copy `scripts/deploy-line-server.sh` to the target line server and run it as root. Provide landing env only when landing is required:
   ```bash
   DOMAIN="$DOMAIN" CF_TOKEN="$CF_TOKEN" LINE_LABEL="$LINE_LABEL" REALITY_SERVER_NAME="$REALITY_SERVER_NAME" REALITY_TARGET="$REALITY_TARGET" ./deploy-line-server.sh
   DOMAIN="$DOMAIN" CF_TOKEN="$CF_TOKEN" LINE_LABEL="$LINE_LABEL" REALITY_SERVER_NAME="$REALITY_SERVER_NAME" REALITY_TARGET="$REALITY_TARGET" LANDING_ENDPOINT="$LANDING_ENDPOINT" LANDING_PUBLIC_KEY="$LANDING_PUBLIC_KEY" WG_ADDRESS="$WG_ADDRESS" ./deploy-line-server.sh
   ```
4. If landing is enabled, copy `scripts/add-landing-peer.sh` to the landing server and add the line server WireGuard public key printed by deployment:
   ```bash
   LINE_WG_PUBLIC_KEY="$LINE_WG_PUBLIC_KEY" LINE_ALLOWED_IP="$WG_ADDRESS" LINE_PUBLIC_IP="$LINE_PUBLIC_IPV4" ./add-landing-peer.sh
   ```
5. Verify from an outside host that has `xray` and `curl`:
   ```bash
   LINE_IP="$LINE_PUBLIC_IPV4" DOMAIN="$DOMAIN" DIRECT_UUID="$DIRECT_UUID" REALITY_PUBLIC_KEY="$REALITY_PUBLIC_KEY" REALITY_SHORT_ID="$REALITY_SHORT_ID" REALITY_SERVER_NAME="$REALITY_SERVER_NAME" XHTTP_PATH="$XHTTP_PATH" TEST_URL="$TEST_URL" ./verify-line-client.sh
   ```
   Add `LANDING_UUID` and `EXPECT_LANDING_IP` to verify landing.
6. Report client connection values from the deploy and verify outputs.
7. Optionally render generic Clash/Mihomo proxy YAML snippets when the user wants client config material:
   ```bash
   scripts/render-clash-proxies.py --label "$LINE_LABEL" --line-ip "$LINE_PUBLIC_IPV4" --domain "$DOMAIN" --direct-uuid "$DIRECT_UUID" --landing-uuid "$LANDING_UUID" --reality-public-key "$REALITY_PUBLIC_KEY" --reality-short-id "$REALITY_SHORT_ID" --reality-server-name "$REALITY_SERVER_NAME" --xhttp-path "$XHTTP_PATH"
   ```

## Script Rules

- Read [references/parameters.md](references/parameters.md) when preparing env vars or command lines.
- Never print Cloudflare tokens, SSH passwords, Xray private keys, or WireGuard private keys.
- Prefer `--dry-run`, `--help`, and syntax checks before touching live servers.
- Treat landing as optional: no `LANDING_ENDPOINT`/`LANDING_PUBLIC_KEY`/`WG_ADDRESS` means no WireGuard outbound and no landing UUID.
- When a server already has `sing-box`, `v2ray`, `hysteria`, `trojan-go`, `tuic`, `naiveproxy`, `x-ui`, or `3x-ui`, let `deploy-line-server.sh` remove those common proxy components before installing Xray.
- Do not assume the user has Clash/Mihomo or any local client config. `render-clash-proxies.py` only prints generic proxy snippets; do not edit an existing client config unless the user separately asks for that file edit.
