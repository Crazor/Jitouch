#!/bin/sh
# Regenerates the icons from Tools/render-icon.swift:
#  - Application/AppIcon.icon/Assets/Ji.svg, the glyph layer of the app icon (Icon Composer document;
#    Xcode builds its light/dark/tinted/clear variants and flat fallbacks for macOS < 26 from it,
#    and Tools/make-volume-icon.sh renders the DMG's volume icon from it),
#  - the menu bar template images in Application/Media.xcassets.
# Needs the Mukta Mahee font, which ships with macOS.
set -eu
cd "$(dirname "$0")/.."
swift Tools/render-icon.swift Application/Media.xcassets Application/AppIcon.icon
