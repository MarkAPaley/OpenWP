#!/bin/sh
# Compares the words OpenWP reads from WordPerfect files with LibreOffice's
# reading of the same files:  tests/wp6_lo_check.sh file.wpd [file.wpd ...]
# Needs: soffice, ./bin/OdfConvert.  Paragraph numbers may differ: LibreOffice
# renumbers lists itself, OpenWP keeps the numbers WordPerfect stored.
cd "$(dirname "$0")/.."
[ $# -gt 0 ] || { echo "usage: $0 file.wpd..."; exit 2; }
T=$(mktemp -d)
Status=0
words() { grep -oP '[\p{L}\p{N}]+' "$1"; }
for F in "$@"; do
  N=$(basename "$F"); B="${N%.*}"
  mkdir -p "$T/in" "$T/lo"
  cp "$F" "$T/in/$B.wpd"
  ./bin/OdfConvert "$T/in/$B.wpd" "$T/$B.txt" >/dev/null || { echo "$N: OpenWP could not read it"; Status=1; continue; }
  soffice --headless "-env:UserInstallation=file://$T/profile" --convert-to 'txt:Text (encoded):UTF8' \
    --outdir "$T/lo" "$T/in/$B.wpd" >/dev/null 2>&1
  words "$T/lo/$B.txt" > "$T/a"; words "$T/$B.txt" > "$T/b"
  if diff -q "$T/a" "$T/b" >/dev/null; then
    echo "$N: same words ($(wc -l < "$T/a"))"
  else
    echo "$N: $(diff "$T/a" "$T/b" | grep -c '^[<>]') word(s) differ out of $(wc -l < "$T/a"); first differences:"
    diff "$T/a" "$T/b" | grep '^[<>]' | head -6 | sed 's/^</  LibreOffice:/; s/^>/  OpenWP:     /'
    Status=1
  fi
done
rm -rf "$T"
exit $Status
