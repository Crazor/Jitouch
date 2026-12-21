#!/bin/sh
# Renders Application/AppIcon.icon (light appearance) into an .icns for the DMG's volume icon.
# Usage: Tools/make-volume-icon.sh <out.icns>   (make dist runs it)
set -eu
cd "$(dirname "$0")/.."
out=$1
ictool="$(xcode-select -p)/../Applications/Icon Composer.app/Contents/Executables/ictool"
tmp=$(mktemp -d "${TMPDIR:-/tmp}/jitouch-volicon.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
iconset="$tmp/VolumeIcon.iconset"
mkdir "$iconset"
# ictool renders the shape edge to edge; macOS icons keep it at 824 of 1024 px, centered.
for s in 16 32 128 256 512; do
  for scale in 1 2; do
    suffix=$([ $scale = 2 ] && echo @2x || true)
    px=$((s * scale))
    png="$iconset/icon_${s}x${s}${suffix}.png"
    "$ictool" Application/AppIcon.icon --export-image --platform macOS --rendition Default \
      --width $s --height $s --scale $scale --output-file "$png" >/dev/null
    sips -Z $(((px * 824 + 512) / 1024)) "$png" >/dev/null
    sips -p $px $px "$png" >/dev/null
  done
done
mkdir -p "$(dirname "$out")"
iconutil -c icns "$iconset" -o "$out"
