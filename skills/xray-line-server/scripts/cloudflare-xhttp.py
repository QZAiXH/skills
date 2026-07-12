#!/usr/bin/env python3
import argparse
import json
import os
import sys
import urllib.error
import urllib.parse
import urllib.request


BASE = "https://api.cloudflare.com/client/v4"


def die(message):
    print(f"error: {message}", file=sys.stderr)
    sys.exit(1)


def request(method, endpoint, token, body=None, allow_404=False):
    data = None if body is None else json.dumps(body).encode()
    req = urllib.request.Request(
        BASE + endpoint,
        data=data,
        method=method,
        headers={
            "Authorization": f"Bearer {token}",
            "Content-Type": "application/json",
        },
    )
    try:
        with urllib.request.urlopen(req, timeout=30) as res:
            payload = json.loads(res.read().decode())
    except urllib.error.HTTPError as exc:
        if allow_404 and exc.code == 404:
            return None
        raw = exc.read().decode(errors="replace")
        try:
            payload = json.loads(raw)
        except Exception:
            payload = {"errors": [{"message": raw[:500]}]}
        errors = "; ".join(e.get("message", str(e)) for e in payload.get("errors", []))
        die(f"{method} {endpoint} failed: HTTP {exc.code}: {errors}")
    if not payload.get("success", False):
        errors = "; ".join(e.get("message", str(e)) for e in payload.get("errors", []))
        die(f"{method} {endpoint} failed: {errors}")
    return payload["result"]


def main():
    parser = argparse.ArgumentParser(description="Create/update Cloudflare DNS and Cache Rules for XHTTP.")
    parser.add_argument("--zone", required=True, help="zone name, for example example.com")
    parser.add_argument("--domain", required=True, help="hostname, for example line.example.com")
    parser.add_argument("--ip", required=True, help="line server IPv4")
    parser.add_argument("--token-env", default="CF_TOKEN", help="env var containing token, default CF_TOKEN")
    parser.add_argument("--dry-run", action="store_true")
    args = parser.parse_args()

    token = os.environ.get(args.token_env) or os.environ.get("CF_Token")
    if not token:
        die(f"{args.token_env} or CF_Token is required")

    if args.dry_run:
        print("dry_run=1")
        print(f"zone={args.zone}")
        print(f"dns={args.domain} -> {args.ip} proxied=true")
        print(f"cache_bypass_host={args.domain}")
        return

    zones = request("GET", f"/zones?name={urllib.parse.quote(args.zone)}&per_page=50", token)
    if not zones:
        die(f"zone not found: {args.zone}")
    zone = zones[0]
    zone_id = zone["id"]

    records = request(
        "GET",
        f"/zones/{zone_id}/dns_records?type=A&name={urllib.parse.quote(args.domain)}&per_page=50",
        token,
    )
    body = {
        "type": "A",
        "name": args.domain,
        "content": args.ip,
        "ttl": 1,
        "proxied": True,
        "comment": "XHTTP line server",
    }
    if records:
        record = request("PUT", f"/zones/{zone_id}/dns_records/{records[0]['id']}", token, body)
    else:
        record = request("POST", f"/zones/{zone_id}/dns_records", token, body)
    print(f"dns: {record['name']} -> {record['content']} proxied={str(record.get('proxied')).lower()}")

    phase = "http_request_cache_settings"
    endpoint = f"/zones/{zone_id}/rulesets/phases/{phase}/entrypoint"
    existing = request("GET", endpoint, token, allow_404=True)
    rule = {
        "action": "set_cache_settings",
        "action_parameters": {"cache": False},
        "expression": f'(http.host eq "{args.domain}")',
        "description": f"Bypass cache for XHTTP {args.domain}",
        "enabled": True,
    }
    rules = list((existing or {}).get("rules", []))
    idx = next((i for i, r in enumerate(rules) if r.get("description") == rule["description"] or r.get("expression") == rule["expression"]), -1)
    if idx >= 0:
        if "id" in rules[idx]:
            rule["id"] = rules[idx]["id"]
        rules[idx] = rule
    else:
        rules.append(rule)
    updated = request("PUT", endpoint, token, {
        "name": (existing or {}).get("name") or "Cache settings for XHTTP",
        "description": (existing or {}).get("description") or "Cache settings for XHTTP",
        "rules": rules,
    })
    present = any(r.get("expression") == rule["expression"] and r.get("action_parameters", {}).get("cache") is False for r in updated.get("rules", []))
    print(f"cache-bypass: {args.domain} {'present' if present else 'missing'} rules={len(updated.get('rules', []))}")


if __name__ == "__main__":
    main()
