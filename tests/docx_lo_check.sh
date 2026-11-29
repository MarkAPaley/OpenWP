#!/bin/sh
# Checks that our .docx reader finds the same words and the same number of
# pages in a Word file that LibreOffice wrote from our sample document.
# Needs: soffice, pdfinfo, ./bin/OdfConvert, ./bin/MakeSample.
set -e
cd "$(dirname "$0")/.."
T=$(mktemp -d)
./bin/MakeSample >/dev/null
./bin/OdfConvert sample.owp "$T/s.odt" >/dev/null
soffice --headless --convert-to docx --outdir "$T" "$T/s.odt" >/dev/null 2>&1
./bin/OdfConvert "$T/s.docx" "$T/back.odt" >/dev/null
./bin/OdfConvert "$T/s.docx" "$T/back.txt" >/dev/null
./bin/OdfConvert sample.owp "$T/orig.txt" >/dev/null
words() { grep -oP '[\p{L}\p{N}]+' "$1"; }
words "$T/orig.txt" > "$T/a"; words "$T/back.txt" > "$T/b"
soffice --headless --convert-to pdf --outdir "$T/p1" "$T/s.odt" >/dev/null 2>&1
soffice --headless --convert-to pdf --outdir "$T/p2" "$T/back.odt" >/dev/null 2>&1
P1=$(pdfinfo "$T/p1/s.pdf" | awk '/Pages/{print $2}')
P2=$(pdfinfo "$T/p2/back.pdf" | awk '/Pages/{print $2}')
if diff -q "$T/a" "$T/b" >/dev/null && [ -s "$T/a" ] && [ "$P1" = "$P2" ]; then
  echo "DOCX check OK ($(wc -l < "$T/a") words, $P1 pages)"
else
  echo "DOCX check FAILED (pages $P1 vs $P2)"; exit 1
fi
rm -rf "$T"
