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
FIND="Find and replace"
FIND_WINDOW="(first window whose name is \"$FIND\")"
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
click_at() {
  osascript -l JavaScript -e 'ObjC.import("CoreGraphics"); function run(a) {
    const p = {x: Number(a[0]), y: Number(a[1])};
    for (const t of [$.kCGEventMouseMoved, $.kCGEventLeftMouseDown, $.kCGEventLeftMouseUp]) {
      $.CGEventPost($.kCGHIDEventTap, $.CGEventCreateMouseEvent($(), t, p, $.kCGMouseButtonLeft));
      delay(0.2); } }' "$1" "$2" 2>> "$OUT/osascript.log" > /dev/null
}
windows() { ui 'get name of every window'; }
showing() { windows | grep -q "$1"; }
# Fails when the windows cannot be read, too: that proves nothing closed.
not_showing() { local w; w=$(windows) && [ -n "$w" ] && ! grep -q "$1" <<< "$w"; }
start() { open -n "$APP" --args "$DOC"; within 30 showing trial.owp; }
in_file() { unzip -p "$DOC" document.xml 2>/dev/null | grep -q "$1"; }
key() { ui "keystroke \"$1\" using {$2}" > /dev/null; sleep 1; }
code() { ui "key code $1 using {$2}" > /dev/null; sleep 1; }
type_text() { ui "keystroke \"$1\"" > /dev/null; sleep 1; }
# The key of a File or Edit menu item: letter and modifiers (0 Command,
# 12 Control).
menu_key() {
  ui "set i to first menu item of menu 1 of menu bar item \"$1\" of menu bar 1 whose name starts with \"$2\"
      return (value of attribute \"AXMenuItemCmdChar\" of i) & \" \" & (value of attribute \"AXMenuItemCmdModifiers\" of i)"
}
key_is() { local k; k=$(menu_key "$1" "$2"); echo "      $1 > $2: $k"; test "$k" = "$3"; }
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

check "Save is Command+S" key_is File Save "S 0"
check "Copy is Command+C" key_is Edit Copy "C 0"
check "Replace stays Control+H" key_is Edit Replace "H 12"

# Command+Down: end of the document.  Option+Left: back one word.
code 125 "command down"
type_text " alphaword betaword"
code 123 "option down"
type_text "gamma"
key s "command down"
check "Command+S saves" within 10 in_file betaword
check "Option+Left goes back a word" in_file "alphaword gammabetaword"
code 126 "command down"
type_text "Topword"
key z "command down"
key s "command down"
sleep 2
check "Command+Z undoes" bash -c '! unzip -p "$0" document.xml | grep -q Topword' "$DOC"

# Copy a word, then paste it into the Find window: it must land there and
# not in the document.
code 125 "command down"
code 123 "option down, shift down"
key c "command down"
code 124 "command down"
key f "command down"
sleep 1
key a "command down"
key v "command down"
shot 2b-find
echo "      windows with Find: $(windows)"
# What the field holds now: copied out of it again, over something else.
printf other | pbcopy
key a "command down"
key c "command down"
echo "      copied from the field: $(pbpaste | head -c 60)"
check "Command+A, C and V work in a dialog" test "$(pbpaste)" = gammabetaword
check "the document is not changed by that" test -z "$(windows | grep -F '*')"
# Two ways to close it.  It must be seen open first, or "closed" means nothing.
check "the Find window is open" showing "$FIND"
ui 'key code 53' > /dev/null
check "Esc closes the Find window" within 5 not_showing "$FIND"
not_showing "$FIND" || shot 2c-find-after-esc
showing "$FIND" || key f "command down"
check "Command+F opens it again" within 5 showing "$FIND"
# With the mouse: macOS does not name the buttons to a script.  The place is
# the middle of the lowest button, counted from the window's bottom right.
AT=$(ui "set {x, y} to position of $FIND_WINDOW
     set {w, h} to size of $FIND_WINDOW
     return ((x + w - 80) as text) & \" \" & ((y + h - 26) as text)")
echo "      clicking Close at $AT"
shot 2c-find-again
click_at $AT
check "the Close button closes the Find window" within 5 not_showing "$FIND"
not_showing "$FIND" || shot 2d-find-after-close
check "the document stays open" showing trial.owp

key q "command down"
check "Command+Q quits" within 15 stopped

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
  check "the PDF uses Times New Roman" grep -aq TimesNewRoman "$PDF"
  check "and no substitute" bash -c '! grep -aq LiberationSans "$0"' "$PDF"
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
