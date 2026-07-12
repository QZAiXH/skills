# Parameter Contract

## Cloudflare

- `CF_TOKEN` or `CF_Token`: API token. Needs DNS edit for the zone and Cache Rules edit permissions.
- `--zone`: Cloudflare zone name supplied by the user.
- `--domain`: XHTTP hostname supplied by the user.
- `--ip`: line server public IPv4 supplied by the user.

## Line Server Deployment

Required:

- `DOMAIN`: XHTTP hostname.
- `CF_TOKEN` or `CF_Token`: Cloudflare token for acme.sh DNS-01.
- `REALITY_SERVER_NAME`: REALITY server name supplied by the user.
- `REALITY_TARGET`: REALITY target supplied by the user.

Recommended:

- `LINE_LABEL`: label used in client output, default `line`.
- `SSH_PORT`: SSH port to allow through UFW, default `22`.
- `ACME_EMAIL`: acme.sh account email, default `admin@<DOMAIN>`.

Optional landing:

- `LANDING_ENDPOINT`: landing WireGuard endpoint supplied by the user.
- `LANDING_PUBLIC_KEY`: landing server WireGuard public key.
- `WG_ADDRESS`: line server WireGuard address supplied by the user.
- `LANDING_ALLOWED_IPS`: optional comma-separated WireGuard allowed routes; defaults to full egress routing when omitted.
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
- `REALITY_SERVER_NAME`
- `XHTTP_PATH`
- `TEST_URL`

Optional landing:

- `LANDING_UUID`
- `EXPECT_LANDING_IP`

Defaults:

- `EXPECT_DIRECT_IP=$LINE_IP`
- `REALITY_PORT=443`
- `XHTTP_PORT=8443`
- `SOCKS_LISTEN=127.0.0.1`
