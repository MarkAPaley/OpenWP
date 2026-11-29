#!/bin/sh
# Rebuilds the icon files from assets/OpenWP.svg and regenerates gui/appicon.pas.
# Needs rsvg-convert, ImageMagick (convert) and python3.
set -e
cd "$(dirname "$0")"
T=$(mktemp -d)
for n in 16 24 32 48 256; do rsvg-convert -w $n -h $n OpenWP.svg -o "$T/$n.png"; done
cp "$T/256.png" OpenWP.png
convert "$T/256.png" "$T/48.png" "$T/32.png" "$T/24.png" "$T/16.png" OpenWP.ico
rm -rf "$T"
python3 embed_icon.py
echo "icon files and gui/appicon.pas updated"
