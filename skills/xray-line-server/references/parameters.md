# Parameter Contract

## Cloudflare

- `CF_TOKEN` or `CF_Token`: API token. Needs DNS edit for the zone and Cache Rules edit permissions.
- `--zone`: Cloudflare zone name, for example `example.com`.
- `--domain`: XHTTP hostname, for example `line.example.com`.
- `--ip`: line server public IPv4.

## Line Server Deployment

Required:

- `DOMAIN`: XHTTP hostname.
- `CF_TOKEN` or `CF_Token`: Cloudflare token for acme.sh DNS-01.

Recommended:

- `LINE_LABEL`: label used in client output, default `line`.
- `SSH_PORT`: SSH port to allow through UFW, default `22`.
- `ACME_EMAIL`: acme.sh account email, default `admin@<DOMAIN>`.
- `REALITY_SERVER_NAME`: default `www.apple.com`.
- `REALITY_TARGET`: default `www.apple.com:443`.

Optional landing:

- `LANDING_ENDPOINT`: landing WireGuard endpoint, for example `198.51.100.20:51820`.
- `LANDING_PUBLIC_KEY`: landing server WireGuard public key.
- `WG_ADDRESS`: line server WireGuard address, for example `10.88.0.3/32`.
- `LANDING_UUID`: optional; generated when omitted.

Optional fixed client values:

- `DIRECT_UUID`: generated when omitted.
- `XHTTP_PATH`: generated when omitted.
- `REALITY_SHORT_ID`: generated when omitted.

## Landing Peer

- `LINE_WG_PUBLIC_KEY`: public key printed by `deploy-line-server.sh`.
- `LINE_ALLOWED_IP`: same value as line server `WG_ADDRESS`.
- `LINE_PUBLIC_IP`: line server public IP to allow to `51820/udp`.
- `WG_IFACE`: default `wg0`.
- `OUT_IFACE`: outbound interface for NAT; auto-detected when omitted.

## Verification

Required:

- `LINE_IP`
- `DOMAIN`
- `DIRECT_UUID`
- `REALITY_PUBLIC_KEY`
- `REALITY_SHORT_ID`
- `XHTTP_PATH`

Optional landing:

- `LANDING_UUID`
- `EXPECT_LANDING_IP`

Defaults:

- `EXPECT_DIRECT_IP=$LINE_IP`
- `REALITY_PORT=443`
- `XHTTP_PORT=8443`
