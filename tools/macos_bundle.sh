#!/bin/sh
# Puts the macOS program into OpenWP.app, signs it "ad hoc" (enough to run
# it, not to give it away) and zips it. For trying it out only.
set -e
cd "$(dirname "$0")/.."
BIN=$(ls -d bin/*-darwin/OpenWP | head -1)
VERSION=$(sed -n "s/.*AppVersion = '\([0-9.]*\)'.*/\1/p" src/core/appinfo.pas)
C=OpenWP.app/Contents
rm -rf OpenWP.app
# <program folder>/../share/openwp/languages is one of the places OpenWP looks;
# files that aren't programs may not go in MacOS itself.
mkdir -p $C/MacOS $C/Resources $C/share/openwp/languages $C/share/openwp/samples
cp "$BIN" $C/MacOS/OpenWP
cp languages/*.po $C/share/openwp/languages/
cp samples/* $C/share/openwp/samples/
cat > $C/Info.plist <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>OpenWP</string>
<key>CFBundleIdentifier</key><string>io.github.markapaley.OpenWP</string>
<key>CFBundleName</key><string>OpenWP</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>${VERSION:-0}</string>
<key>LSMinimumSystemVersion</key><string>11.0</string>
<key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST
codesign --force --sign - OpenWP.app
codesign --verify --strict OpenWP.app
otool -L $C/MacOS/OpenWP
ditto -c -k --keepParent OpenWP.app OpenWP-macos.zip
