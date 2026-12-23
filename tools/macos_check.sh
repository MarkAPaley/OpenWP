#!/bin/bash
# Drives OpenWP.app as a person would, through its menus and the keyboard:
# open, type, save, quit, reopen, export a PDF.  What was saved is then read
# with other programs (unzip, Apple's PDFKit), not with OpenWP.
#
# For a test machine only (a GitHub runner): it takes over the keyboard, and
# the terminal needs the Accessibility permission.
cd "$(dirname "$0")/.." || exit 1
APP="$PWD/OpenWP.app"
OUT="$PWD/check"
# The real path: /tmp is a link on macOS.
WORK=$(cd "$(mktemp -d)" && pwd -P)
DOC="$WORK/trial.owp"
PDF="$WORK/trial.pdf"
WORDS="Typedonamac"
FAILED=0
mkdir -p "$OUT"
cp samples/sample.owp "$DOC"

pass() { echo "PASS  $1"; }
fail() { echo "FAIL  $1"; FAILED=1; screencapture -x "$OUT/failed-$FAILED-$(date +%s).png"; }
check() { local what=$1; shift; if "$@"; then pass "$what"; else fail "$what"; fi; }
shot() { screencapture -x "$OUT/$1.png"; }
running() { pgrep -f "$APP/Contents/MacOS/OpenWP" > /dev/null; }
stopped() { ! running; }
# within SECONDS COMMAND...: true as soon as the command is.
within() { local n=$1; shift; for ((; n > 0; n--)); do "$@" && return 0; sleep 1; done; return 1; }

ui() {
  osascript -e 'with timeout of 30 seconds' \
    -e 'tell application "System Events" to tell process "OpenWP"' \
    -e "$1" -e 'end tell' -e 'end timeout' 2>> "$OUT/osascript.log"
}
# menu MENU START: clicks the item of MENU whose name starts with START.
menu() {
  ui "set frontmost to true
      click (first menu item of menu 1 of menu bar item \"$1\" of menu bar 1 whose name starts with \"$2\")" > /dev/null
}
windows() { ui 'get name of every window'; }
showing() { windows | grep -q "$1"; }
start() { open -n "$APP" --args "$DOC"; within 30 showing trial.owp; }
saved() { unzip -p "$DOC" document.xml 2>/dev/null | grep -q "$WORDS"; }
pdf_text() {
  osascript -l JavaScript -e 'ObjC.import("PDFKit"); function run(a) {
    const d = $.PDFDocument.alloc.initWithURL($.NSURL.fileURLWithPath(a[0]));
    return d.pageCount + " pages\n" + ObjC.unwrap(d.string); }' "$PDF"
}

check "opens a document" start
sleep 3
echo "      windows: $(windows)"
check "asks nothing at first start" test "$(windows)" = "trial.owp - OpenWP"
shot 1-opened

ui 'set frontmost to true' > /dev/null
ui "keystroke \"$WORDS \"" > /dev/null
sleep 2
shot 2-typed
echo "      windows after typing: $(windows)"
check "File > Save can be chosen" menu File Save
check "the typed words are in the file" within 10 saved
check "the saved file is a sound ZIP" unzip -tq "$DOC"

# For information: which key each command has (0 Command, 4 Control, 12 none
# but Control on some versions).
ui 'get {name, value of attribute "AXMenuItemCmdChar", value of attribute "AXMenuItemCmdModifiers"} of every menu item of menu 1 of menu bar item "File" of menu bar 1' \
  | sed 's/^/      File menu keys: /'

check "File > Quit can be chosen" menu File Quit
check "quits" within 15 stopped

check "opens the saved document again" start
sleep 3
shot 3-reopened
check "File > Export as PDF can be chosen" menu File "Export as PDF"
sleep 3
shot 4-pdf-dialog
# Shift-Command-G: the dialog's "go to folder".
ui 'keystroke "g" using {command down, shift down}' > /dev/null
sleep 2
ui "keystroke \"$WORK\"" > /dev/null
sleep 2
ui 'key code 36' > /dev/null
sleep 2
shot 5-pdf-folder
ui 'key code 36' > /dev/null
check "the PDF is written" within 20 test -s "$PDF"
sleep 1
shot 6-exported
if [ -s "$PDF" ]; then
  cp "$PDF" "$OUT/"
  pdf_text > "$OUT/pdf.txt" 2>&1
  head -3 "$OUT/pdf.txt"
  check "the PDF has the typed words" grep -q "$WORDS" "$OUT/pdf.txt"
else
  echo "      PDFs found: $(find "$HOME" "$WORK" -name 'trial*.pdf' 2>/dev/null)"
fi
cp "$DOC" "$OUT/"
menu File Quit
check "quits again" within 15 stopped

[ -s "$OUT/osascript.log" ] && { echo "--- osascript said"; cat "$OUT/osascript.log"; }
cp ~/Library/Logs/DiagnosticReports/OpenWP* "$OUT/" 2>/dev/null && fail "no crash reports"
exit $FAILED
