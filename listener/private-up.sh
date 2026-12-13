#!/bin/sh
set -eu
cd "$(dirname "$0")"
for tool in docker tailscale python3; do
  command -v "$tool" >/dev/null || { echo "Missing $tool on this host." >&2; exit 1; }
done
docker compose version >/dev/null
domain=$(tailscale status --json | python3 -c '
import sys,json
s=json.load(sys.stdin)
if s.get("BackendState")!="Running": sys.exit("Sign in to Tailscale first.")
name=s["Self"]["DNSName"].rstrip(".").lower()
if not name.endswith(".ts.net"): sys.exit("Enable MagicDNS in Tailscale first.")
print(name)')
export LISTENER_DOMAIN="$domain"
test -f cloud.env || { echo "Create cloud.env as described in CLOUD.md." >&2; exit 1; }
chmod 600 cloud.env
compose() {
  docker compose --env-file cloud.env -f compose.yaml -f compose.private.yaml "$@"
}
compose config --quiet
compose up -d --build listener
tailscale serve --bg 3000
echo "Open https://$domain on a device in your Tailscale network."
