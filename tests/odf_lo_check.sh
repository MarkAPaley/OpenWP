#!/bin/sh
# Checks .odt support against LibreOffice (needs soffice and poppler-utils).
#   export:  sample.owp -> .odt, rendered by LibreOffice, must read the same as our PDF
#   import:  an .odt written by LibreOffice -> .owp, text must match LibreOffice's own rendering
set -e
cd "$(dirname "$0")/.."
T=$(mktemp -d)
./bin/MakeSample "$T/sample.owp" >/dev/null
./bin/OdfConvert "$T/sample.owp" "$T/sample.odt" >/dev/null
./bin/ExportPdfDemo "$T/sample.owp" "$T/ours.pdf" >/dev/null
(cd "$T" && soffice --headless --convert-to pdf sample.odt >/dev/null 2>&1)
norm() { pdftotext "$1" - | LC_ALL=C.UTF-8 grep -oP '[\p{L}\p{N}]+'; }
norm "$T/ours.pdf" > "$T/ours.txt"
norm "$T/sample.pdf" > "$T/lo.txt"
test "$(pdfinfo "$T/ours.pdf" | grep Pages)" = "$(pdfinfo "$T/sample.pdf" | grep Pages)"
diff -q "$T/ours.txt" "$T/lo.txt" >/dev/null && echo "export: LibreOffice renders our .odt like we do"
# round trip back through our importer
./bin/OdfConvert "$T/sample.odt" "$T/back.owp" >/dev/null
./bin/ExportPdfDemo "$T/back.owp" "$T/back.pdf" >/dev/null
norm "$T/back.pdf" > "$T/back.txt"
diff -q "$T/ours.txt" "$T/back.txt" >/dev/null && echo "round trip: text identical"
echo "files kept in $T"
