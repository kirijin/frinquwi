#!/bin/sh
# Build quwi.plasmoid for KDE Store upload: a zip of the package/
# contents (metadata.json + contents/ + icons/) with no wrapper dir.
set -eu
cd "$(dirname "$0")/.."
PKG=$(mktemp -d)
trap 'rm -rf "$PKG"' EXIT INT TERM
mkdir -p "$PKG/icons"
cp metadata.json "$PKG/"
cp -R contents "$PKG/"
find "$PKG/contents" -name __pycache__ -type d -prune -exec rm -rf {} +
cp assets/quwi.svg "$PKG/icons/quwi.svg"
OUT="${1:-quwi.plasmoid}"
case "$OUT" in
    /*) : ;;
    *) OUT="$(pwd)/$OUT" ;;
esac
(cd "$PKG" && zip -qr "$OUT" .)
echo "wrote $OUT"
