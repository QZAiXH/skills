---
name: xray-line-server
description: Deploy or extend Xray line servers with VLESS REALITY, Cloudflare XHTTP/TLS via acme.sh, optional WireGuard landing egress, Cloudflare DNS/cache rules, verification, and optional generic Clash/Mihomo proxy snippets. Use when the user asks to set up another proxy line machine, clone the existing Xray server pattern to a new VPS, add optional landing through another server, clean old sing-box/v2ray proxy components, output client connection values, or generate client proxy snippets after deployment.
---

# Xray Line Server

Use scripts first. Keep machine-specific values in environment variables; do not hardcode prior project IPs, UUIDs, domains, paths, or tokens into the skill.

## Workflow

1. Collect parameters: line server SSH access, public IP, XHTTP domain, Cloudflare token, label, and optional landing server details. If landing is absent, deploy direct-only.
2. Configure Cloudflare from the local machine:
   ```bash
   CF_TOKEN=... scripts/cloudflare-xhttp.py --zone example.com --domain line.example.com --ip 203.0.113.10
   ```
3. Copy `scripts/deploy-line-server.sh` to the target line server and run it as root. Provide landing env only when landing is required:
   ```bash
   DOMAIN=line.example.com CF_TOKEN=... LINE_LABEL=my-line ./deploy-line-server.sh
   LANDING_ENDPOINT=198.51.100.20:51820 LANDING_PUBLIC_KEY=... WG_ADDRESS=10.88.0.3/32 ./deploy-line-server.sh
   ```
4. If landing is enabled, copy `scripts/add-landing-peer.sh` to the landing server and add the line server WireGuard public key printed by deployment:
   ```bash
   LINE_WG_PUBLIC_KEY=... LINE_ALLOWED_IP=10.88.0.3/32 LINE_PUBLIC_IP=203.0.113.10 ./add-landing-peer.sh
   ```
5. Verify from an outside host that has `xray` and `curl`:
   ```bash
   LINE_IP=203.0.113.10 DOMAIN=line.example.com DIRECT_UUID=... REALITY_PUBLIC_KEY=... REALITY_SHORT_ID=... XHTTP_PATH=... ./verify-line-client.sh
   ```
   Add `LANDING_UUID` and `EXPECT_LANDING_IP` to verify landing.
6. Report client connection values from the deploy and verify outputs.
7. Optionally render generic Clash/Mihomo proxy YAML snippets when the user wants client config material:
   ```bash
   scripts/render-clash-proxies.py --label Singapore --line-ip 203.0.113.10 --domain line.example.com --direct-uuid ... --landing-uuid ... --reality-public-key ... --reality-short-id ... --xhttp-path ...
   ```

## Script Rules

- Read [references/parameters.md](references/parameters.md) when preparing env vars or command lines.
- Never print Cloudflare tokens, SSH passwords, Xray private keys, or WireGuard private keys.
- Prefer `--dry-run`, `--help`, and syntax checks before touching live servers.
- Treat landing as optional: no `LANDING_ENDPOINT`/`LANDING_PUBLIC_KEY`/`WG_ADDRESS` means no WireGuard outbound and no landing UUID.
- When a server already has `sing-box`, `v2ray`, `hysteria`, `trojan-go`, `tuic`, `naiveproxy`, `x-ui`, or `3x-ui`, let `deploy-line-server.sh` remove those common proxy components before installing Xray.
- Do not assume the user has Clash/Mihomo or any local client config. `render-clash-proxies.py` only prints generic proxy snippets; do not edit an existing client config unless the user separately asks for that file edit.
