#!/bin/sh
# Checks that LibreOffice (libwpd) reads our .wpd output with the same words,
# and that our reader recovers the same words from that file.
# Needs: soffice, ./bin/OdfConvert, ./bin/MakeSample.
set -e
cd "$(dirname "$0")/.."
T=$(mktemp -d)
./bin/MakeSample >/dev/null
./bin/OdfConvert sample.owp "$T/s.wpd" >/dev/null
soffice --headless --convert-to 'txt:Text (encoded):UTF8' --outdir "$T/lo" "$T/s.wpd" >/dev/null 2>&1
./bin/OdfConvert "$T/s.wpd" "$T/back.odt" >/dev/null
soffice --headless --convert-to 'txt:Text (encoded):UTF8' --outdir "$T/ours" "$T/back.odt" >/dev/null 2>&1
words() { grep -oP '[\p{L}\p{N}]+' "$1"; }
words "$T/lo/s.txt" > "$T/a"; words "$T/ours/back.txt" > "$T/b"
if diff -q "$T/a" "$T/b" >/dev/null && [ -s "$T/a" ]; then echo "WPD check OK ($(wc -l < "$T/a") words)"; else echo "WPD check FAILED"; exit 1; fi
rm -rf "$T"
