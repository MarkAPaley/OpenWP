#!/bin/sh
# Checks .docx export against LibreOffice (needs soffice and poppler-utils):
# LibreOffice must render our .docx of the sample with the same pages and the
# same words as our .odt of it, and our importer must read the words back.
set -e
cd "$(dirname "$0")/.."
T=$(mktemp -d)
./bin/MakeSample "$T/sample.owp" >/dev/null
./bin/OdfConvert "$T/sample.owp" "$T/s.docx" >/dev/null
./bin/OdfConvert "$T/sample.owp" "$T/s.odt" >/dev/null
soffice --headless --convert-to pdf --outdir "$T/d" "$T/s.docx" >/dev/null 2>&1
soffice --headless --convert-to pdf --outdir "$T/o" "$T/s.odt" >/dev/null 2>&1
norm() { pdftotext "$1" - | LC_ALL=C.UTF-8 grep -oP '[\p{L}\p{N}]+'; }
norm "$T/d/s.pdf" > "$T/docx.txt"
norm "$T/o/s.pdf" > "$T/odt.txt"
test "$(pdfinfo "$T/d/s.pdf" | grep Pages)" = "$(pdfinfo "$T/o/s.pdf" | grep Pages)"
diff -q "$T/docx.txt" "$T/odt.txt" >/dev/null
echo "export: LibreOffice renders our .docx like our .odt"
./bin/OdfConvert "$T/s.docx" "$T/back.txt" >/dev/null
./bin/OdfConvert "$T/sample.owp" "$T/orig.txt" >/dev/null
words() { LC_ALL=C.UTF-8 grep -oP '[\p{L}\p{N}]+' "$1"; }
words "$T/orig.txt" > "$T/a"; words "$T/back.txt" > "$T/b"
diff -q "$T/a" "$T/b" >/dev/null
echo "round trip: words identical"
rm -rf "$T"
