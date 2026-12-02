#!/usr/bin/env bash
# The Xbox version: a UWP app for an Xbox in Developer Mode (also installs on Windows 10/11).
# Godot 3.6 has no UWP export, so this builds a copy of the project with Godot 3.5.3 (the last
# Godot 3 with UWP templates: put uwp_x64_release.zip in ~/.local/share/godot/templates/3.5.3.stable/)
# and signs the package with osslsigncode. The certificate's subject must stay "CN=epikdata" (the
# package's publisher); make one with:
#   openssl req -x509 -newkey rsa:2048 -nodes -days 3650 -subj "/CN=epikdata" \
#     -addext "extendedKeyUsage=codeSigning" -addext "basicConstraints=CA:FALSE" \
#     -keyout sahur_key.pem -out sahur_cert.pem && openssl x509 -outform der -in sahur_cert.pem -out sahur.cer
#
# usage: tools/xbox/build_xbox.sh <godot-3.5.3 binary> <dir with sahur_cert.pem, sahur_key.pem, sahur.cer> [out dir]
set -euo pipefail
G="$(realpath "$1")"
K="$(realpath "$2")"
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
OUT="$(realpath -m "${3:-$ROOT/build/xbox}")"
W="$(mktemp -d)"
trap 'rm -rf "$W"' EXIT
run() { if command -v xvfb-run >/dev/null; then xvfb-run -a -s "-screen 0 960x540x24" "$G" "$@"; else "$G" "$@"; fi; }

# a clean copy (no 3.6 import cache), the tiles, and a first export that imports everything
tar -C "$ROOT" --exclude=.git --exclude=build --exclude=.sign --exclude=.import -cf - . | tar -C "$W" -xf -
mkdir -p "$W/uwp_assets" "$W/build"
cp "$ROOT"/tools/xbox/assets/*.png "$W/uwp_assets/"
run --path "$W" --export-pack "Linux/X11" "$W/build/import_only.pck" >"$W/import.log" 2>&1 || true
# the xbox preset goes after the others (its tiles are imported by now)
n=$(grep -c '^\[preset\.[0-9]*\]' "$W/export_presets.cfg")
sed "s/^\[preset\.4\]/[preset.$n]/; s/^\[preset\.4\.options\]/[preset.$n.options]/" "$ROOT/tools/xbox/preset.cfg" >>"$W/export_presets.cfg"
mkdir -p "$W/build/uwp" "$OUT"
run --path "$W" --export "Xbox" "$W/build/uwp/Sahur.appx" >"$W/export.log" 2>&1
test -s "$W/build/uwp/Sahur.appx" || { grep -iE 'error' "$W/export.log"; exit 1; }
rm -f "$OUT/Sahur.appx"
osslsigncode sign -certs "$K/sahur_cert.pem" -key "$K/sahur_key.pem" -n "sahur" -in "$W/build/uwp/Sahur.appx" -out "$OUT/Sahur.appx"
osslsigncode verify -CAfile "$K/sahur_cert.pem" -in "$OUT/Sahur.appx" | grep -E 'Signature verification|Succeeded'
cp "$K/sahur.cer" "$OUT/sahur.cer"
echo "xbox package: $OUT/Sahur.appx"
