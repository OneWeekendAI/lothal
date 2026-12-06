#!/usr/bin/env bash
# Runs release/package.sh against a fake Linux build with a throwaway key pair and checks that one
# output folder holds the zip, SHA256SUMS.txt and a signed latest.json whose URL is a GitHub release URL.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
VERSION=$(sed -n 's/^const CURRENT := "\(.*\)"$/\1/p' "$ROOT/src/app/version.gd")
mkdir "$T/linux"
for f in Lothal.x86_64 liblothal_core.so Lothal.pck; do echo x > "$T/linux/$f"; done
chmod +x "$T/linux/Lothal.x86_64"
openssl genrsa -out "$T/priv.pem" 2048 2>/dev/null
openssl rsa -in "$T/priv.pem" -pubout -out "$T/pub.pem" 2>/dev/null
cd "$ROOT"
LOTHAL_SIGNING_KEY="$T/priv.pem" LOTHAL_PUBLIC_KEY="$T/pub.pem" LOTHAL_LINUX_DIR="$T/linux" \
  LOTHAL_OUT_DIR="$T/out" release/package.sh "$VERSION" --platforms=linux >"$T/log" 2>&1 || { cat "$T/log"; exit 1; }
for f in "Lothal-$VERSION-linux-x86_64.zip" SHA256SUMS.txt latest.json; do
  [ -f "$T/out/$f" ] || { echo "missing $f"; exit 1; }
done
grep -q "https://github.com/OneWeekendAI/lothal/releases/download/v$VERSION/" "$T/out/latest.json" || { echo "latest.json URL not GitHub"; exit 1; }
