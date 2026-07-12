#!/usr/bin/env python3
import argparse


def quote(value):
    return '"' + str(value).replace("\\", "\\\\").replace('"', '\\"') + '"'


def reality(name, server, uuid, public_key, short_id, port, server_name):
    return f'''  - name: {quote(name)}
    type: vless
    server: {server}
    port: {port}
    uuid: {uuid}
    network: tcp
    tls: true
    udp: true
    flow: xtls-rprx-vision
    servername: {server_name}
    client-fingerprint: chrome
    encryption: ""
    packet-encoding: xudp
    reality-opts:
      public-key: {public_key}
      short-id: {short_id}'''


def xhttp(name, domain, uuid, path, port):
    return f'''  - name: {quote(name)}
    type: vless
    server: {domain}
    port: {port}
    uuid: {uuid}
    network: xhttp
    tls: true
    udp: true
    servername: {domain}
    client-fingerprint: chrome
    alpn: [h2, http/1.1]
    encryption: ""
    packet-encoding: xudp
    xhttp-opts:
      path: {path}
      mode: packet-up
      host: {domain}'''


def main():
    parser = argparse.ArgumentParser(description="Render generic Clash/Mihomo proxy YAML snippets for one Xray line.")
    parser.add_argument("--label", required=True, help="display label")
    parser.add_argument("--line-ip", required=True)
    parser.add_argument("--domain", required=True)
    parser.add_argument("--direct-uuid", required=True)
    parser.add_argument("--reality-public-key", required=True)
    parser.add_argument("--reality-short-id", required=True)
    parser.add_argument("--reality-server-name", required=True)
    parser.add_argument("--xhttp-path", required=True)
    parser.add_argument("--landing-uuid", help="optional landing UUID")
    parser.add_argument("--landing-label", default="landing")
    parser.add_argument("--reality-port", default="443")
    parser.add_argument("--xhttp-port", default="8443")
    args = parser.parse_args()

    blocks = [
        reality(f"{args.label} REALITY direct", args.line_ip, args.direct_uuid, args.reality_public_key, args.reality_short_id, args.reality_port, args.reality_server_name),
        xhttp(f"{args.label} XHTTP direct", args.domain, args.direct_uuid, args.xhttp_path, args.xhttp_port),
    ]
    if args.landing_uuid:
        blocks.insert(1, reality(f"{args.label} REALITY {args.landing_label}", args.line_ip, args.landing_uuid, args.reality_public_key, args.reality_short_id, args.reality_port, args.reality_server_name))
        blocks.append(xhttp(f"{args.label} XHTTP {args.landing_label}", args.domain, args.landing_uuid, args.xhttp_path, args.xhttp_port))

    print("proxies:")
    print("\n".join(blocks))
    print()
    names = [block.splitlines()[0].split('"')[1] for block in blocks]
    print("# proxy-group entries:")
    print("[" + ", ".join(quote(name) for name in names) + "]")


if __name__ == "__main__":
    main()
