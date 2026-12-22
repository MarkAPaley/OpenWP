# Design notes for milestones 1 and 2

Decisions taken while implementing the Design Specification, with the reason.
Each one is covered by a test and can be revisited.

## Formatting state carries across paragraph boundaries
Codes apply in document order over the whole document (WordPerfect behavior).
A [BOLD ON] in paragraph 1 still applies in paragraph 2 until a [BOLD OFF].
Consequences: splitting a paragraph needs no copied codes; merging is
concatenation.  Cost: `GetFormattingAt` scans from the document start.  A
per-paragraph cache of the starting state is the planned fix once layout needs
it.  Paragraph and section *properties* (alignment, page layout) are a
different class of instruction and will be scoped to their paragraph/section.

## Deleting [BOLD OFF] makes the following text bold
This answers the model question raised in the discussion: the text after a
deleted [BOLD OFF], and later paragraphs, stay bold until the next code.
Inserting a [BOLD OFF] again restores the boundary.

## Relative sizes resolve against the document base size
`[SIZE:150%]` is 150% of `Defaults.BaseFontSize`, even if an absolute
`[SIZE:10pt]` came before it.  Changing the base size updates all relative
sizes.  The mode (absolute or relative) is stored and never flattened.
Open question 8 in the specification (interaction with styles and explicit
overrides) is answered by paragraph styles (see "Paragraph styles" below): a
style sets the starting point of its paragraph and codes after it override
it.

## Positions
`TDocumentPosition = (Paragraph, Element, Offset)` means "just before
Element, Offset code points in".  The end of a text element, (E, length), and
the start of the next element, (E+1, 0), are the same point;
`ComparePositions` treats them as equal.  Byte offsets are never used.
Grapheme-cluster movement (Hebrew nikud, combined characters) is a later
layer on top of code points.

## Text constraints
Text may not contain line breaks or control characters (tab is allowed) and
must be well-formed UTF-16.  A paragraph break is structure
(`SplitParagraph`), and these characters cannot be stored in XML 1.0.  The
editor layer will translate typed or pasted line breaks into paragraph splits.

## Normalization is explicit
`Normalize` removes only codes that change no value at that point (for
example a second consecutive [BOLD ON], or a [BOLD OFF] when bold is already
off) and merges adjacent text.  It never runs implicitly.  Unknown elements
are never touched.

## Package format
`.owp` is a ZIP with `document.xml`, `styles.xml`, `metadata.xml` and
`manifest.xml` (format version and an MD5 per part: integrity, not security).
The model is currently a flat list of paragraphs; sections will be added to
format version 1 or a later version.  `document.xml` is written directly (not
through a DOM writer) so that text is exact and unknown inline elements are
embedded byte for byte.  A reader refuses files with a newer format version.
Not preserved yet: unknown attributes on known elements, unknown top-level
elements, namespaced unknown elements whose prefix is declared on an ancestor.

## Strings
Document text is `UnicodeString`.  `string` (AnsiString) appears only where
the RTL requires it (file names, exception messages) and is UTF-8 because
`SetupUtf8` sets the default code pages.  `TStringBuilder` in FPC 3.2 is
AnsiString-based; use `TUnicodeStringBuilder` for text.

## Paths
`CombinePath` currently wraps the RTL's `ConcatPaths`.  The project
convention is to wrap `uUtils.TFilePath.Combine`; swap the body in
`pathutils.pas` when that unit is added.

# Notes for milestone 3 (editor, undo, GUI)

## Slots: one caret address for both views
A paragraph is a sequence of items: each text code point and each code is one
item.  A caret is (paragraph, slot), the gap after `slot` items.  Because a
code is an item, the gap before a code and the gap after it are different
slots, so the Reveal Codes caret is exact.  Slots survive structural edits
(splitting a text element, merging after a delete), which positions do not;
undo records and restores carets as slots.

## Two movement modes over the same caret
Normal view: codes are invisible; arrows step over text only and hop across
codes.  Arriving from the left the caret stops before the codes at a boundary,
arriving from the right it stops after them, so typing at "Hello |[BOLD ON]"
continues the plain text and typing at "[BOLD ON]|world" continues the bold
text.  Reveal Codes view: every code is a step.  The mode follows the focused
view.

## Deleting in the two modes
Backspace and Delete in the normal view remove text only and leave codes in
place; in the Reveal Codes view they remove the code or character next to the
caret.  Deleting a selection removes everything inside it, codes included.
Backspace at the start of a paragraph merges it into the previous one.

## Formatting commands
With a selection, a code is inserted at its start and a code that restores the
previous state at its end (so bolding part of a bold run resumes bold
afterwards).  Without a selection a toggle inserts an ON/OFF pair with the
caret between them; value codes (size, font, language, direction) are inserted
at the caret.  "Remove redundant codes" cleans up leftovers and is one undo
step.

## Undo design
Each model operation has a command that can run and reverse itself;
transactions group commands into one user-visible step.  Single-character
typing is merged into the previous typing step until the caret moves or another
action happens.  A lesson from the randomized test: a position stored before an
insertion can become stale when inserted text merges into a neighbouring text
element, so commands that restore content address their start by slot and
resolve it again afterwards.

## Clipboard
Copy/cut keep an internal fragment that includes codes, and put the plain text
on the system clipboard.  Pasting text that equals what was last copied pastes
the fragment (codes included); anything else is typed as plain text.

## GUI prototype decisions
Both views are thin clients of one `TEditor`: they draw the document, turn keys
and mouse clicks into editor calls, and repaint when told.  The views build
their layout on every change (fine for a prototype, replaced by the incremental
layout engine in milestone 4).  The GUI is compiled against the LCL only in
`gui/`; nothing in `src/core` depends on Lazarus.

# Notes for milestone 4 (layout and bidirectional text)

## Layout is separate from drawing
`TDocumentLayout` produces lines of positioned fragments and answers questions
about them; it asks a `TTextMeasurer` for widths and font metrics.  The GUI
supplies a canvas-based measurer (with a cache), the tests supply a fixed-width
one, so every wrapping and caret rule is tested with exact numbers.  Text
columns (characters before a point, codes not counted) are the currency between
the editor and the layout.

## Line breaking
Breaks happen after spaces; a word is never broken unless it is wider than a
whole line, in which case it is split by characters.  Spaces at the end of a
line hang past the edge instead of forcing a break, and a click at the end of a
wrapped line puts the caret before them.  A formatting code in the middle of a
word does not break it.  Tabs are four spaces.  Not done: Unicode line-break
rules, hyphenation, justification.

## Bidirectional text
`Bidi` implements the Unicode algorithm for one paragraph (rules W1 to W7, N1
and N2, I1 and I2, and L2 reordering).  The paragraph direction comes from the
[DIR] code in effect at its first text, which carries across paragraphs like
other codes.  Lines are broken in logical order and then reordered visually; a
right-to-left paragraph is right aligned.  Missing: explicit embeddings and
isolates, brackets (N0), rule L1, Arabic shaping.

## Caret at direction changes
Between a left-to-right and a right-to-left run two logical columns can share
one point on screen.  The caret is drawn at the trailing edge of the character
before it (the leading edge at the start of a line).  Arrow keys move on screen:
the direction is taken from the run the caret is in, so Right inside Hebrew
moves backwards through the logical order.  A click maps to the nearest column.
A split caret showing both positions is a later refinement.

## Page view
US Letter sheets (8.5 by 11 inch) with 1 inch margins on a grey desk, or
wrapping to the window.  The view draws only the pages and lines on screen.

# Notes for incremental layout and pagination

## What makes a cached paragraph valid
Paragraphs carry a stable ID (never reused; a split gives the new part a new
one) and a revision that the document increases whenever the paragraph changes.
A cache entry is reused when the revision, the document defaults' revision, the
text width and the formatting state at the start of the paragraph all match.
The last one matters because formatting codes carry across paragraphs: bolding
one paragraph changes the start state of the next ones until the code is turned
off, and the cache sees exactly that.  The test suite includes a randomized
check that an incrementally updated layout equals a fresh one after every edit.

## Pagination
Lines are placed greedily on pages.  A paragraph that does not fit is split
with orphan and widow control: at least two lines at the foot and the head of a
page; paragraphs of three lines or fewer move as a whole when they can; a line
taller than the page still gets a page of its own.  The gap between paragraphs
is dropped at the top of a page.  Each paragraph remembers the page position it
started at and ended at; it is placed again only when it changed or the position
it now starts at differs.  When a forced page follows, how far down the previous
page the text reached does not matter, so an edit stops disturbing placement at
the end of its page.

## Hard page breaks
`[PAGE BREAK]` is an inline code with no formatting state.  Before text in a
paragraph it starts the paragraph on a new page; in the middle it forces a line
break and starts the next line on a new page; after the last text it makes the
next paragraph start on a new page.  Ctrl+Enter inserts one and splits the
paragraph there, as one undo step.  `Normalize` never removes it.  Without pages
(wrap-to-window) page breaks are ignored.

## Costs and limits
Update is still O(number of paragraphs) for the cache comparisons, which is
about a millisecond per 5,000 paragraphs.  Making the layout independent of
document size would need a balanced tree of paragraph heights; that is worth
doing only if documents of hundreds of thousands of paragraphs matter.
Measuring is cached per canvas font and text in the GUI.  Not done:
keep-with-next.

# Notes for paragraph formatting and sections

## Codes that carry forward, scoped to the whole paragraph
Alignment, indents, spacing, tab stops and page setup are inline codes, so they
appear in Reveal Codes, step in the caret model, and undo like everything else.
A code anywhere in a paragraph applies to all of that paragraph (not only to
text after it), and its value carries to the following paragraphs until another
code changes it, exactly like bold carries.  This refines the specification's
rule that paragraph formatting does not leak (section 7.3): without carrying,
pressing Enter would have to copy codes, and a paragraph's format would have no
visible code to delete.

## Commands restore afterwards
Because values carry, applying "centre" to one paragraph would otherwise centre
everything after it.  The editor commands therefore insert the new code at the
start of the first selected paragraph, remove the old codes of that kind inside
the selection, and insert a code with the previous value at the start of the
paragraph after the last one, unless that paragraph already has its own code or
the value did not change.  This is the same idea as the closing code after bold.
A selection ending at the very start of a paragraph does not include it.

## Merging paragraphs
Backspace at a paragraph's start and Delete at its end merge two paragraphs
the way word processors do: the first paragraph's format wins.  The second
one's paragraph codes are removed and codes with its old values are put at the
start of the following paragraph, so nothing after the merge changes; undo
restores it all in one step.  Deleting a selection across paragraphs uses plain
range deletion and does not do this (known limit).

## Page setup and sections
A page setup code (paper, orientation, margins in points) is the same kind of
code.  Paragraphs with the same setup form a section implicitly; a change
starts a new page, and each page remembers its geometry, so a landscape section
draws a wider sheet.  "Whole document" replaces all page setup codes by one at
the start; "from here on" puts one code at the start of the caret's paragraph.

## Layout
The text width of a paragraph comes from its paper and margins, indents narrow
the line, a first-line indent affects only the first line, and a negative one
makes a hanging indent.  Justification adds the slack to the gaps between words
on every line except the last and lines that end at a hard break.  Right and
centre alignment ignore hanging spaces.  Tabs are real: a tab segment takes its
width from the next stop (custom stops, then multiples of the default interval)
at the point where it lands, measured from the start edge of the text area.  A
chain containing a tab is measured again if it moves to a new line.  Lengths in
the model are points; the layout multiplies by `UnitsPerPoint` (the GUI uses the
screen's pixels per inch / 72).  The cache validity check includes the new
formatting state, and the randomized incremental-versus-fresh test covers these
codes.

## Defaults
New documents made by the application get 6 points after each paragraph (the
library default is 0, so files and tests are unaffected).

## Tab Set
A single code, `TTabSetElement`, replaces the old left-only tab stop list; there
is deliberately no ruler.  It holds explicit stops (position in points, type
left/centre/right/decimal, leader flag) and an optional `RepeatEvery`
interval.  Text form, shared by the dialog, the Reveal Codes label and the file:
`0.5" 1.5"C 3"R. every 0.5"` (inches, with the quote mark written but optional
on input); the file stores the same syntax in points (`stops="36 108C 216R.
every 36"`), so files with plain point lists from earlier builds still load.
Layout looks for the next stop beyond the current position: explicit stops
first, then multiples of `RepeatEvery` after the last explicit stop (or from
zero), then the default grid.  Before the chains of a paragraph are placed, a
look-ahead measures, for each tab, the width of the text up to the next tab and
up to the first `.`; centre, right and decimal tabs subtract that from the stop
(never going back past the current position).  Leader tabs carry
`TLayoutFragment.Leader`; the GUI and the PDF exporter draw " ." units
right aligned in the tab, using `LeaderText`.  Limits: the text after a tab is
measured on one line (if it wraps, the tab simply collapses), and the decimal
point is always `.`.

## OpenDocument text
`OdfFormat` has an exporter and an importer sharing the package reader and
writer of `.owp` (`TPackageParts`, with the `mimetype` entry stored first and
uncompressed as the format requires).  The exporter walks each paragraph with
the same state machine as the layout: paragraph formatting is the state at the
start plus the paragraph-level codes anywhere inside, direction is the one in
force at the first text, and character formatting comes from the running state
at each text element.  Styles are automatic and keyed by their XML, so equal
formatting shares a style.  Every property is written in full (no reliance on
inheritance), for the western, asian and complex-script variants, because
LibreOffice picks Hebrew text's font and size from the complex-script
properties.  The importer reads styles.xml and content.xml, resolves parent
styles, and keeps a running `TFormattingState` so that it emits a code only
when a value differs from what is in force; a paragraph's character properties
choose the complex-script variants when the run contains right-to-left
letters.  Verified by round-trip tests (layout of the original and the
re-imported document is compared fragment by fragment) and, when LibreOffice
is installed, by `tests/odf_lo_check.sh`.

## PDF export
`PdfExport` runs a second `TDocumentLayout` with a measurer backed by the
fcl-pdf font cache (`TPdfMeasurer`), `UsePageSetup` on and `UnitsPerPoint` 1, so
the numbers are points.  Pages are created from `PageGeometry(page)`; each
fragment is drawn at (margin left + line X + fragment X, margin top + line
PageY + ascent) with `poPageOriginAtTop`.  Right to left fragments are
reversed to visual order because the writer does not reorder text.  fcl-pdf
only takes whole-point sizes, so the measurer rounds sizes the same way.  The
font cache returns widths in pixels at 96 dpi (times 72/96 for points).  Output
was verified by rendering with pdftoppm and extracting with pdftotext/pdffonts.

`ExportLayoutPdf` writes a layout that is already made instead: Export as PDF
and Print pass the page view's own layout (`TDocumentView.PageLayout`, which
the view keeps up to date incrementally), so a long document is not laid out
a second time.  Its lengths are screen pixels at the current zoom; every one
is multiplied by `1 / UnitsPerPoint` on the way out (font sizes and sheet forms
are points already).  The PDF then breaks lines and pages exactly where the
window does.  The text is still drawn with the embedded TrueType fonts, so a
word may come out a little wider or narrower than the screen measured it
(every word is placed on its own, so this never adds up along a line).  At low
zoom the pixel widths are coarse, so the breaks follow that zoom's view.  The
wrap-to-window view has no pages, so there, and in the demos and tests,
`ExportPdf` lays the document out afresh in points.  `PageDesign` and
`MakeItFit` still measure with `TPdfMeasurer`.  The test
`ALayoutInOtherUnitsGivesTheSamePdf` writes a layout in half points and
checks that it draws exactly what a fresh layout in points does.

## WordPerfect 5.x
`WpdFormat` (character tables in `WpdCharset`, taken from libwpd's published
tables).  Header: `FF 'WPC'`, document pointer 16, product 1, type 0x0A, major
0, minor 1.  Body: ASCII, 0x0A hard return, 0x0C hard page, 0x0B/0x0D soft
breaks (read as a space), fixed groups 0xC0..0xCF (extended character, tab,
indent, attribute on/off) sized by a table, and variable groups
`[group][sub][size][data][size][sub][group]`.  Group 0xD0 carries margins
(1/1200 inch from the page edge), line spacing, the 40-stop tab set, justification,
top/bottom margins and the form.  The first margin group after a form is the
page margin; later ones are indents.  Tab stops are written absolute from the
page edge and read back relative to the margin; an evenly spaced run of left
tabs is read as a repeating tab set.  Fixed-size paragraph codes apply at the
start of the next paragraph; [Center], flush right and [Indent] at line start
apply to that paragraph only.

Headers, footers and footnotes (2026-12-01, after libwpd's
`WP5HeaderFooterGroup` and `WP5FootnoteEndnoteGroup`).  Group 0xD5, sub 0..3
for Header A, Header B, Footer A, Footer B: 7 bytes, the occurrence byte (1
every page, 2 odd, 4 even, 0 discontinue), 10 bytes, then the text.  Group
0xD6, sub 0 footnote: flags (0x80: the number is a letter), the number
(U16), the count of further pages the note runs on, 2 * (count + 1) + 9
bytes, the text; sub 1 endnote: flags, number, 4 bytes, the text (an
[Endnote] both ways since 2026-12-02).  The text is an ordinary 5.x body with no file header, ending
without a hard return; ^B (0x02) in it is the page number.  It is written by
a nested `TWpdWriter` (FSub) that starts from the page, margins, alignment,
spacing and tabs as they are, so it writes only what the text changes, and
it switches every attribute off at the end; read by a nested `TWpdReader`
over the same bytes with its end set to the text's end.  A header or footer
code between paragraphs goes into the next paragraph after its paragraph
codes (as Wp6Format); the footnote's object character is not written and is
added back on reading.  Headers and notes inside a header or note are left
out.  A header or note longer than the 16-bit group size allows is left out
rather than cut.  LibreOffice reads all of them, tables in them too, but
skips ^B.

## WordPerfect 6 and later
`Wp6Format` (character sets in `Wp6Charset`, generated from libwpd's tables;
format details from libwpd's source).  `WpdFormat.LoadDocumentFromWpdStream`
sends files with header major version 2 there.  Header: as 5.x, plus the index
header offset at 14 (at least 16).  Index header: packet count at +2, then
14-byte entries from +14 (flags, type, use count, hide count, size, offset);
the entry number is the prefix id that codes refer to.  Only font descriptors
(type 0x55: name length at +22, name as charset/char words at +24) and the
initial font (0x25: font id at +2, size in 1/3600 inch at +4) are read.
Body: 0x01..0x20 are accented letters from a fixed table, 0x21..0x7F ASCII,
0x80..0xCF one-byte codes (soft/hard space and hyphen, hard and soft returns,
hard page, table row/cell/off), 0xD0..0xEF variable groups
`[id][sub][size][flags]([n][ids])[non-deletable size]data..[size][id]`, and
0xF0..0xFE fixed groups (sizes 4,5,3,3,3,3,4,4,4,5,5,6,6,8,8): extended
character, undo, attribute on/off.  Groups used: 0xD0 end of line, 0xD1 page
(top/bottom margin, form), 0xD2 left/right margin set (the first before any
text is the page margin, later ones indents, as in 5.x), 0xD3 paragraph (line
spacing 16.16, tab set, justification, spacing after, first-line indent,
margin adjustments), 0xD4 character (font face and size; a table definition
starts a new paragraph), 0xD7 notes and 0xDD styles (to hide note numbers,
style-end text and note globals), 0xE0 tabs (the kind is subgroup >> 3; the
position is found where libwpd found it).  Text between undo codes 0/1 is
skipped.  Tab-group codes at the start of a line ([Center], flush right,
[Lft Indent], [Lft/Rgt Indent], back tab) change that paragraph only, as in
the 5.x reader.  Paragraph numbers are the text WordPerfect stored between the
display-number codes, so they are the numbers WordPerfect showed.

## Headers, footers and footnotes
`THeaderFooterElement` and `TFootnoteElement` (DocumentModel) are codes that
own a `TDocument` of their own (`Content`); `Clone` copies it, so undo and the
clipboard work unchanged, and editing replaces the whole code
(`TEditor.ReplaceCode`) with one whose content was edited in a separate editor
over a copy (`ContentDialog`).  A footnote and a [Page Number] code
(`TPageNumberElement`, DocumentTokens) are each followed by an object character
(U+FFFC), as a picture is: layout draws the note's number or the page number
there (fragment `Mark`, `MarkFont`, `MarkRaise`), so caret columns are
unchanged.  The editor deletes code and character together (`WidenForPairs`).
`Normalize` never removes these codes (`IsStructuralCode`).  In document.xml:
`<header which="A" occurs="every">` paragraphs `</header>`, `<footer ...>`,
`<footnote>` paragraphs `</footnote>`, `<pagenumber/>`; pictures inside them
are collected into the shared `<media>` list.

Layout: `BuildParagraph` lays out each footnote's content at the text width
less 14 pt (`TNoteLayout`, owned by the cache entry) and records header/footer
codes with their content height (`THFCode`), each tied to the line holding the
column it is at; a line's `NoteH` is the room its notes need.  Note numbers
run in document order: the entry stores the number before and after it, and
reuse requires the same starting number, so adding a note re-lays the
paragraphs after it.  The page state carries the header/footer slot in force
(`THFSlot`: element ID, occurrence, height) for the four kinds, codes pending
for the next page, the header and footer room (`Top`, `Bottom`) and the note
room used (`NoteH`); `PageStateEquals` compares them all, which keeps
incremental pagination exact.  A code on a line that starts an empty page takes
effect on that page, otherwise from the next (`ApplyCodes`).  A line fits when
it and its notes (plus the separator's room for the first notes on the page)
fit above the footer.  After pagination `BuildPageInfo` records per page the slots
in force (from `TLayoutEntry.PageStarts`, carried over to pages without a first
line) and its notes; `PageDecor` gives renderers the blocks to draw: headers
from the top, footers ending at the foot of the text area, notes above the
footer under the separator.  Header and footer layouts are made per page
(`DecorLayout`, cached until the next Update) with that page's number as
`PageNumberText`.  Heights exclude the trailing paragraph gap.

The footnote separator (2026-12-12) is a document setting,
`TDocument.NoteSeparator` (`TNoteSeparator`, DocumentTokens: alignment, length,
line style, space above and below, space between notes), set with undo by
`TEditor.SetNoteSeparator` and saved in metadata.xml as
`<footnote-separator .../>` only when it differs from the default (left, 2",
single, 6 pt above and below, 4 pt between notes: the old fixed values, so
older files lay out as before).  The cache entry records it (`NoteSep`), so a
change re-lays the notes' room.  `PageDecor` places it (`SepX`, `SepW`,
`SepStyle`, `SepThickness`); `SeparatorRules` turns it into a rule for
`DrawRules`, so the screen and PDF draw it as they draw horizontal lines.
Each note block carries the paragraph and the index of its code
(`NotePara`, `NoteIndex`, `Endnote`), which `TDocumentView.NoteAt` uses to
open a note from a double click on its text; on the number in the text it
looks for the footnote's object character under the point.

The content window (`ContentDialog`) has its own Reveal Codes pane and opens
at the main window's zoom; MainForm keeps in [NoteEditor] of OpenWP.ini the
zoom chosen there for footnotes and for endnotes (0: the document's), whether
it shows Reveal Codes, its size and its position (kept on the desktop if a
monitor has gone).

WordPerfect 6+ import: [Header A]..[Footer B] (group 0xD6; sub 4, 5 are
watermarks, skipped) and footnotes/endnotes (0xD7 on) name a general text
packet (type 0x08: block count, 4 bytes, block sizes, blocks) as their first
prefix id; its stream is read by a second `TWp6Reader` sharing the file's
packet index (`FSub`: page and column codes ignored).  In a sub-document the
page number display (0xDA 4/5) becomes a [Page Number] code, and a note's own
number display (0xDA 0x0E/0x0F, 0x10/0x11) and the space after it are
dropped.  Occurrence bits: 1 odd, 2 even; no text packet means discontinue.
A header code at the start of a paragraph waits for that paragraph's codes
(`FPendingCodes`) so that it does not open the paragraph, and fix the page
setup, before the margin codes that follow it.

## Labels, envelopes and pictures
`SheetForms` describes a form: sheet size, a list of equal-sized cells with
their top-left corners, an inner margin.  The document holds one
(`Document.Sheet`, saved in styles.xml) and its page setup is one cell, so the
layout engine needs no change: label N is logical page N.  `TDocumentView`
(`PlaceSheets`, `PaintSheetBackground`, `PageAtPoint`) maps logical page N to
sheet N div cells, cell N mod cells, draws the gray sheet and white cells, and
all the existing line and caret code works through `PageLeft`/`PageTop`.
`ExportPdf` makes one PDF page per sheet and adds the cell origin to every
coordinate.  OL100 numbers: 14 cells of 288 x 95.04 pt, pitch 302.04 pt across
and 95.04 pt down, first cell at (10.98, 63.36).

Pictures use `WpImage` (a reference-counted `IWpImage` that keeps the file bytes
and reads the pixel size from the PNG/JPEG header).  `TImageElement` sets
`State.Image` and `State.ImageWidth`; the next U+FFFC in the text is drawn as
that picture.  In `Layout` the object character is a segment of its own that
ends a chain like a tab; `ObjectSize` gives width (fit the text area, or the
set width, never wider than the area) and height (in proportion, never taller
than the page's text area).  The line height grows to the picture, which sits
on the baseline.  The file stores each picture once as base64 in a `<media>`
element and refers to it with `<image media=... width=...>`.

Filling a sheet (2026-12-02): `TEditor.LabelAtCaret` finds the label as
paragraphs (from just after a paragraph ending in [HPg] to the next such
paragraph or the end); `FillLabel(N)` copies it, less leading [Page] codes,
as a fragment, and N times inserts a page break and the copy just before the
label's own trailing break (or at its end), one undo step.  The main form
works out N from the layout: the label must sit on one logical page P (a
label that overflows is refused), and N = cells - 1 - P mod cells; the last
label of a sheet gets a message instead.

## Real lists in Word and ODT export (2026-12-02)

A bulleted or numbered item is exported as a real list item; the paragraph
keeps the indents `FlattenListItem` gives it (hanging), which win over the
list level's in both formats, and the importers take the level's text
indent back off.  `ListLevelFormat` (ListNumbering) gives each level's
number kind, prefix and suffix, shared by both exporters.  Headers, footers
and notes still get the marker as text.

The hard part is the numbers: OpenWP counts by its own rules (a paragraph
outside a list starts the next list again, a bullet resets the levels
below, restart codes, Legal's "a level above with no item yet shows 1"),
the other programs by theirs.  Each exporter keeps a model of how the
reader will count and writes an explicit start wherever the two would
differ, so files stay editable (no fixed number on every item).  The
models were found by converting test files to text with LibreOffice
(`soffice --convert-to "txt:Text (encoded):UTF8"` shows list numbers) and
comparing with OpenWP's markers, item by item:

* Word (`ListNumId`): each `w:num` counts on its own; it needs an abstract
  list of its own (LibreOffice joins nums that share one, start overrides
  or not); a level not used since a level above it starts at its `w:start`;
  an item also starts the unused levels above it at their start values
  (their next item counts on from there: the "phantom parent").  A new
  `w:num`, with start values that give OpenWP's numbers (for a non-Legal
  level above: the count so far; for Legal: the number shown), is made
  wherever counting on would differ.  Body text is a plain paragraph.  The
  DOCX importer now follows the same rules (it used to restart unused
  levels above, so such Word files were misnumbered).
* ODT (`PlaceInList`): one list style per scheme and one for bullets
  (label-alignment indents); items nest by level, levels in between get a
  list item holding only the nested list; body text is a further paragraph
  of the open item, or a `text:list-header` where its level has no item
  open.  Lists close before tables and column sections and before a
  paragraph outside them; one closed by a table or columns is reopened with
  `text:continue-numbering`.  LibreOffice counts: a nested list (even a
  second one in the same item) starts its level again; an item holding only
  a nested list counts nothing, but starts a level that has no count yet.
  Where the model says counting on would differ, the item gets
  `text:start-value`.  The ODT importer now starts a level at such a
  holder item too (it ignored them).

## Floating pictures (2026-12-02)

`TImagePlacement.Anchor = iaFloat` with `HPos` left or right
(`FloatPlacement`); .owp `anchor="float" hpos=`.  Sizing (`AddFloat` in
`BuildParagraph`, and `PictureFrameSize` for exporters): width "fit" is
`FloatFitShare` (40%) of the column, at most `FloatMaxShare` (75%), height
in proportion, never taller than the page's text area.  The object character
is a zero-size segment like a page picture's.

Wrapping is done while lines are built, without knowing pages: the layout
carries a `TFloatCarry` (per side: Bottom, measured from where the next
paragraph's first line starts, and Width, box plus `FloatGapPt`) from
paragraph to paragraph, lowered by each paragraph's space before, height,
space after and the paragraph gap.  A float in a paragraph is stacked at its
side's current Bottom (0 when free) and raises it.  `LeftEdgeFor` /
`RightEdgeFor` keep Width clear for a line whose top (the heights of the
lines before it) is above Bottom.  The carry is part of the cache key
(`StartFloat`/`EndFloat`), so adding or moving a float re-lays the
paragraphs it reaches.  A table paragraph clears the carry, as does a hard
page or column break at a paragraph's end.

Placement keeps it whole: a paragraph with floats whose reach (top + height)
does not fit in what is left of the column starts in the next one, when it
fits on a page at all.  This is what makes building lines without pages
safe: the lines beside a picture land on its page.  `TPageState.FloatBottom`
(page Y below the floats in the column being filled, reset by a new page or
column, compared in `PageStateEquals`) moves a table row or an endnote run
below them.  `FloatObjects(Page)` returns the boxes like `PageObjects`
(relative to the text area, at the first line's column); the view draws
them in page and draft view, the PDF with the page pictures.

Lines are built narrowed before they are placed, so placement must never
part a narrowed line from its picture.  `TLayoutLine.Tied` marks a line
narrowed by a float whose place is fixed by an earlier line (any narrowed
line but the first of the float's own paragraph, which carries the picture
with it; that one too when the room was carried in from before).
`Update` computes, for each paragraph that heads such a region, its reach:
from its first line down to the last float bottom and tied line, on into
the paragraphs after while their first line is tied (continuous `Para.Top`
offsets), plus the footnotes of those lines.  `PlaceParagraph` keeps that
whole region in one column (`AFloatReach`, `AFloatNotes`; `PlacedReach` in
the reuse key, so typing beside a picture can move the picture's own,
unchanged paragraph).  No rule breaks a column before a tied line: block
protect's move and run split, the lone-first-line and lone-last-line rules
skip it (a widow or orphan is let be), and `BalanceColumns` treats a tied
item as unbreakable and a float's reach as its anchor line's height.  Only
a column that cannot hold the region at all (or notes added later than
counted) can still part them.  A hard break inside a paragraph clears the
carry for the lines after it; so does a paragraph whose page setup or
columns differ from those the floats were placed with (`TFloatCarry.Setup`
/ `Cols`, compared in `FloatCarryEquals` while the carry is active).

Known limit: the picture is not drawn in the reveal pane.

Word and ODT (stage 2).  DOCX: `wp:anchor` with `behindDoc="0"`,
positionH `relativeFrom="column"` aligned left/right, positionV
`relativeFrom="paragraph"` offset 0, `wp:wrapSquare wrapText` on the free
side, distR/distL and distB of `FloatGapPt`.  ODT: a frame anchored to the
paragraph, `style:wrap` left/right, horizontal-pos left/right relative to
the paragraph, vertical top of the paragraph, the gap as frame margins.
Import takes any wrapping anchor or frame (DOCX wrapSquare/Tight/Through
not behind the text; ODT wrap left/right/parallel/dynamic/biggest not
anchored to the page) as a float: the side from wrapText or style:wrap,
otherwise from the alignment or which half of the text area the offset
puts its middle in.  Its vertical offset is dropped (the top of the
paragraph).

## Grapheme clusters (2026-12-02)

`Graphemes` decides cluster boundaries over code points, 0 standing for a
code (which breaks on both sides): a practical subset of UAX #29 (controls
break; Hangul L/V/T/LV/LVT sequences; Extend, ZWJ and spacing marks join;
emoji ZWJ sequences with a range list for Extended_Pictographic; regional
indicator pairs; no Prepend).  Categories come from FPC's `unicodedata`,
already linked for spelling and search, so there is no table of our own.
The editor (`ItemPoints`, the paragraph's items as code points) uses it in
content mode only: MoveLeft/MoveRight step to the cluster's edge,
DeleteForward takes the cluster, DeleteBackward takes the last mark alone
when the cluster is a letter with marks (`ClusterToDelete`) and the whole
cluster otherwise; `SetCaretAtTextColumn` (clicks, line edges, page-view
Up/Down) and `Vertical` snap a slot inside a cluster back to its start
(`SnapToCluster`).  Reveal Codes (code mode), find and replace and word
moves keep exact code points.

## PostNet and the built-in font
`PostNet` makes the bar pattern (frame, 5 bars per digit, check digit, frame)
and renders it as a 660 dpi grayscale PNG: 22 bars per inch is exactly 30 dots
at that resolution, bars are 13 dots wide and 83 / 33 dots tall.  It goes in
as an ordinary picture of fixed width (`PostNetWidthPoints`), so layout, view
and PDF export needed nothing new.  The Postal Service only asks for a plain
sans-serif in capitals for the address, so the built-in "address" font is
Liberation Sans (OFL 1.1), which can be redistributed, instead of POSTAL.TTF.
`BuiltinFontData` holds the four styles as generated byte tables (about 1.6 MB
in the executable) and `BuiltinFonts` writes them once to the per-user config
folder; `ResolveFontFamily` maps the name "Postal Address" to Liberation Sans in
the editor view and the PDF export.  `ExportPdf` adds the folder to the font
search path, and `gui/fontregister` passes the files to fontconfig
(`FcConfigAppFontAddFile`, Unix) or `AddFontResourceEx` with `FR_PRIVATE`
(Windows) before the first window opens.  There is no registration on macOS
(the PDF export still has the fonts).

## Find, words, text, Word and printing
`TextSearch` works on arrays of code points (`ToCodePoints`), so a position is
exactly a text column of the editor.  `FoldCodePoint` uses the one-to-one lower
case mapping of the Unicode data (no widestring manager needed, and the text
can never change length).  `TEditor` turns columns into slots with
`ContentSlotAtColumn` (just after the character, before the codes that follow
it) and `CharItemIndex` (the character itself, so a match does not swallow the
codes in front of it).  `ReplaceAll` collects every match first and replaces
from the last one back, inside `BeginGroup`, so the earlier positions hold and
the whole thing is one undo step.  `FindDialog` only collects the request; the
main form calls the editor.

`TextFormat` and `DocxFormat` are importers like `OdfFormat`: they `Reset` the
document and write codes only where the value differs from the running
`TFormattingState`.  The Word reader keeps style properties as "set or unset"
records (`TDxRun`, `TDxPara`) and merges document defaults, the style chain and
the direct properties in that order, then the numbering level's indents.  Word
export is a separate unit, `DocxExport`, built like the ODT exporter: complete
paragraph properties per paragraph, run properties only where they differ from
the document defaults, a section's properties on its last paragraph.  In a
right-to-left paragraph Word's `w:left`/`w:right` indents and `left`/`right`
alignment are the start and end edges; both directions swap them.  ODF is the same for
`fo:margin-left`/`fo:margin-right` in an `rl-tb` paragraph (LibreOffice takes
them as start and end), but `fo:text-align` left/right stay physical.  Tab
stops: the model measures them from the start edge of the text area (as Word
does, whatever the indents); ODF from the start indent, i.e. `fo:margin-left`
before the swap, unless settings.xml has `TabsRelativeToIndent` = false, when
they are from the margin as in Word.  All checked against LibreOffice.
Sections are scanned first, because a section's properties sit at its end.

`Printing` builds the `lp` command (`BuildLpCommand`, tested) and runs it with
`TProcess`; Windows uses `ShellExecute` with the print verb ("printto" when a
printer was chosen).  `ListPrinters` runs `lpstat -e` (then `-a`, and `-d` for
the default) in the C locale, or reads the registry on Windows; the parsing
steps are separate public functions so they are tested without CUPS.

`Settings` wraps `TMemIniFile`: typed reads that fall back to defaults, a save
that writes a temporary file and renames it, and `FitRectToDesktop`.  The main
form stores sizes divided by `PixelsPerInch / DesignTimePPI`, because
`Application.Scaled` multiplies the window and pane sizes when the form is
first shown (found by testing: the window grew 4% per start at 100 dpi).

## Next steps
(Chosen 2026-12-02, in this order; real lists in Word and ODT export done
the same day.  Done before: direct printing, page
numbering options, find and replace, word-wise movement and selection,
pictures in ODT both ways, fill the sheet with a label, grapheme-aware
caret, floating pictures; Insert > Special character on 2026-12-08.)
* WordPerfect 6+ paragraph numbers read as `LIST` codes, so imported
  outlines renumber themselves.
* Table extras: header rows repeated on each page, cells joined down across
  rows, shading, vertical alignment.
* Not chosen for now: shaping through a library (HarfBuzz or Pango) and a
  split caret; a read-only ruler; automatic hyphenation; pictures in
  headers, footers and footnotes in Word/ODT export; first-page headers on
  Word/ODT import; page numbers and columns in WordPerfect 5.1 export;
  parallel columns.
* Not planned: WordPerfect 5.1 export of [Endnote Placement] and of note
  number styles.  No description of those codes was found (libwpd reads
  only group 0xD6 sub 0 and 1), and guessed bytes could break the file in
  WordPerfect itself.

## Fractional font sizes and underline in the PDF (0.13)
`fpPDF` writes `"<size> Tf"` from a private string but only accepts an integer
size, and reads it back with `StrToInt`, so 10.5pt was rounded.  `OwPdf` is a
copy of the 3.2.2 unit with `PointSize` as a Single and `SetFontPoints` taking
a Double (two hundredths of a point at most); `PdfExport` uses it and measures
text at the same size.  While testing this it turned out that underlines had
never been drawn: the PDF writer looks the font up again by its PostScript name
to measure the text, and the font had been registered under a made-up name
("F1").  `PdfFontName` now passes the PostScript name from the font cache.
If a newer FPC changes `fpttf`, `owpdf.pas` may need the same re-sync.

## Make It Fit (0.14)
`MakeFit` changes everything chosen by one amount T from -1 (largest) to 1
(smallest) with fixed per-quantity limits (see the unit header), and bisects T
with a fresh `TDocumentLayout` per candidate.  Candidates are written straight
into the live document (no undo, no notification) and restored before the next
one, so the layout sees them but nothing else does; the final change goes
through the editor in one group (`SetDefaults`, a new undoable command, plus
`ReplaceCode` for every size, spacing and page setup code, last to first so
indexes stay valid).  The unit is named MakeFit because a unit and a function
both called MakeItFit clash in Pascal.  The measurer is passed in: the editor
passes the PDF measurer, tests pass the fixed-width one.

0.19: `TDocument.LegalFiling` (set in File > Document settings with the title,
through the undoable `TSetDocumentSettingsCommand`) makes `MakeItFit` return
`foLegalFiling` without touching the document.  `FitRefusal` gives the reason
for that and for labels and envelopes; the main form asks it before opening the
dialog.  The flag is stored as `<legal-filing>true</legal-filing>` in
`metadata.xml`, written only when set, so other documents' files are unchanged
and an older OpenWP ignores it.  It goes with `Reset`, `CopyDocument` and
`DocumentsEqual` like the title.  Imports leave it off and exports drop it.  A
salvaged file whose `metadata.xml` is lost loses it too.

## Font dialog (0.14)
The family list is an owner-drawn `TListBox` (a combo box with owner drawing
cannot be typed into in the LCL, so the typeahead is a separate edit box that
selects the first prefix match).

0.16: the dialog is `bsSizeable` with a minimum size.  Controls are placed by
`LayoutControls` (OnResize/OnShow) from the real client size, not by Anchors:
bottom anchors lost the Size box on one user's screen.  Its place is kept in the
`[FontDialog]` section of the ini (Left, Top, Width, Height, Family, Size) and is
saved whether the dialog was accepted or cancelled.  Unlike the main window it
is stored in real pixels: this code-built dialog is not rescaled when shown, and
converting by PixelsPerInch made it shrink ~4% per use.  FitRectToDesktop
recovers it from a vanished monitor.

0.17: names in the list are 14 pt (was 12) and grow with the dialog: size =
14 pt x sqrt(width ratio x height ratio) against the default dialog, never
below 14, capped at 36; `ItemHeight` follows (`UpdateListFont`).

## First line indent (0.15)
WordPerfect has a separate first-line-indent code; OpenWP has one indent code
with left, right and first-line values, so a separate attribute is simulated.
`SetFirstLineIndent(AFirst, AFromHere)` writes the code with no "restore after"
(which is what makes it carry forward) and `PropagateFirstLine` then walks the
later indent codes: one whose first-line value equals the value just before it,
or the value before the change, is taken to have only repeated the inherited
indent (typically the restoring code after a block set with Indent more) and
gets the new value; any other value was set on purpose and stays.  The one
case this gets wrong is a deliberate first-line indent of exactly the old value
(for example 0 on a heading, when there was no indent before the change).

## 0.18: labels without their page code

With a label or envelope form active, `TDocument.Defaults` now returns the
form's cell as the default page setup (`GetDefaults`), whatever page setup was
stored.  Before, a label document whose own `PAGE` code was missing (deleted in
Reveal Codes, say) fell back to the stored Letter default: the picture was laid
out on 6.5" x 9" and drawn from the label's corner, spilling over the
neighbouring labels.  Setting the form also bumps `DefaultsRevision` so views
refresh.  Test: `LabelWithoutItsPageCodeStillFitsTheLabel`.

A "fit" picture is limited by the text width and by the height of the page's
text area (for a label, the cell less its inner margin), so on a label it already
fits inside the label; it is not anchored to the page (it flows with its paragraph).

## 0.19: page-anchored graphics

`TImageElement` carries a `TImagePlacement` (anchor paragraph|page, horizontal
and vertical position).  Like the width, it is part of the formatting state
(`State.ImagePlace`), so it is carried by the Graphic code to the object
character that follows.  Equality, serialisation (`<image ... anchor="page"
hpos= vpos=>`, absent for an ordinary picture) and Reveal Codes follow.

Layout: a page-anchored picture's object character is a zero-width, zero-height
segment (the line keeps the height of its font) whose fragment carries
`PageImage`/`PagePlace`/`PageWidth` instead of `Image`, so painters that draw
`F.Image` ignore it.  `TDocumentLayout.PageObjects(APage)` collects them from the
lines that are on that page and sizes them against `PageGeometry(APage)`:
width "fit" = inside the text area keeping proportions, otherwise the given
width cut down to the text area.  Positions are relative to the text area.  The
screen view paints them after the page background and before selection and text;
PDF export draws them before any text of the page.  Not stored: an offset from
the page edge, wrap, z-order.  ODT and DOCX export write pictures (stored once
each, by content) at the size `PictureFrameSize` in `Formatting` gives, a copy
of the layout's sizing rules for exporters; a page-anchored picture is anchored
to its paragraph and aligned in the page's text area, behind the text.  The
ODT and DOCX importers read pictures back through `ImageImport.ImportImage`
(PNG/JPEG kept, BMP/GIF/TIFF converted with fcl-image, anything else nil), so
`WpImage` stays free of image libraries.  A picture becomes a picture code
followed by an object character in the run; in-line and text-wrapped frames
become paragraph-anchored pictures at their width, and frames behind the
text, run-through or page-anchored become page pictures at the nearest third
of the text area.  WPD still skips pictures.

## Lists (2026-11-28)

`TListElement` (`ikList`) is a paragraph code: style (none, bullet, number),
level 1 to 9 and an optional restart number.  Style and level are part of the
formatting state (`ListStyle`, `ListLevel`, property `fpList`) and carry on like
indents; the restart number is not state, it belongs to the paragraph the code
is in (`ParagraphListStart`), and a code with one is never redundant, so
normalising keeps it.  `IsParagraphCode` in `DocumentTokens` replaces the
copies of the paragraph-code set in the layout and the exporters.

The marker is not in the text.  Numbering works like footnote numbers: the
layout carries a `TListCounters` from paragraph to paragraph, stores it before
and after each cache entry, and reuses an entry only when the counters it
started with are the same.  Adding an item therefore lays out the items after
it again (their numbers changed), up to the end of the list, where a non-item
resets the counters and the cache matches again.  The marker is laid out on
the first line (`TLayoutLine.Marker`, `MarkerX`, `MarkerFont`: the paragraph
font at its start, never underlined) and the two painters draw it before the
fragments; it takes no column, so caret, selection and clicks are unchanged.
An item's text is indented by `ListTextIndent` from the paragraph's start
indent and the first-line indent is ignored; a marker wider than its room
pushes the first line along instead of overlapping it.  `ListNumbering` holds
the rules so that the layout, the text export and the exporters agree.

Editor: `ToggleList`, `ChangeListLevel` and `SetListStart` go through
`SetListRange`, which removes the list codes of the paragraphs concerned,
puts a code only where a paragraph's state would otherwise differ, and
restores the state that followed the range, all in one undo step.
`MergeKeepingFormat` treats the list code like the other paragraph codes.

Not done: lists as real lists in ODT (`text:list`) and DOCX (`numbering.xml`,
`w:numPr`) export, turning imported lists into list codes (the DOCX importer
already reads the numbering definitions, and WP6 paragraph numbers would map
too), other number formats, custom bullets and indents per level.

## Outline styles and body text (2026-11-28)

`TListElement.Scheme` (`TNumberScheme`: Paragraph, Outline, Legal) belongs to
numbered codes only; the constructor clears it, and Start, for other styles.
It is formatting state (`ListScheme`) that only numbered codes set, so a bullet
or body code inside a Legal outline does not change it, and the editor gives a
new numbered code the scheme in force.  Per-level formats are tables in
`ListNumbering` (number format and wrapper); Legal joins the counters of
levels 1..L, a level with no item yet counting as 1.  `ListMarkerIndent`
takes the scheme: Legal markers start at the level's position.

`lsBody` is a list style that leaves the counters alone (a `lsNone` paragraph
still resets them).  The layout indents it by `ListTextIndent` and keeps its
first-line indent; exporters indent it the same way.  Enter in an empty body
paragraph and Backspace at its start behave as in ordinary paragraphs (only
bullet and number items end or lose their marker).

`SetListScheme` finds the run of non-`lsNone` paragraphs around the caret and
rewrites the scheme of every numbered code in it with `ReplaceCode` inside one
group.  Not done: per-document outline style definitions, outline levels
tied to heading styles.

Left out on purpose, at the author's request; do not add either:
- Collapsing and expanding outline levels.  The author finds hidden text and
  small expand/collapse buttons confusing and easy to hit by accident, so
  OpenWP always shows the full text.
- Moving or copying an item together with its sub-items ("family" moves).
  The author prefers to move text deliberately with cut and paste.  The
  internal clipboard keeps codes, so any LIST codes inside the cut text go
  with it, and the numbers are worked out again at the new place.


## Imported lists become LIST codes (2026-11-29)

The Word and ODT importers used to write a list's marker as text in front of
the paragraph.  They now emit `[List]` codes, through
`AppendImportedListCode` in listnumbering.pas, which each importer calls once
for every paragraph after its other codes.  It appends a code only when the
formatting state would change (so a run of items at one level has one code,
like the other imported codes), and keeps `TListCounters` as OpenWP will
count.

Numbers: the importer works out the number the source gives each item (Word:
per numId, with the level's start and any `w:startOverride`; ODT: per
top-level `text:list`, restarted unless `text:continue-numbering` or
`text:continue-list`, with level and item `text:start-value`).  When OpenWP's
own count would differ, the code carries that number as `START`.  This one
rule covers restarted lists, lists that go on after ordinary paragraphs and
lists that start above 1, without needing a model of either program's list
identity.

Formats: OpenWP has three schemes, not per-level formats, so the nearest is
chosen per list: Legal when a numbered level shows the levels above it (Word
lvlText with `%1` in a deeper level; ODT `text:display-levels` > 1), Outline
when level 1 is upper-case Roman, Paragraph otherwise.  Bullet characters and
number formats are dropped; the code is visible and can be edited.  A level
with no number (Word `none`, ODT empty `style:num-format` or a picture
bullet) is not a list item at all, so numbered headings with hidden numbers
do not get indented.

Indents: both programs put the list indent into the paragraph (Word through
the level's `w:ind`, ODT when the paragraph has its own margin), and OpenWP's
layout adds `ListTextIndent` itself, so the importer subtracts it from the
start indent (clamped at 0) and drops the first-line indent.  Word's `num` tab
stops, which only place the number, are ignored.

Structure: in ODT the first paragraph of a `text:list-item` is the item;
its later paragraphs and `text:list-header` are body text at that level; an
item holding only a nested list gets no number.  In both formats the part of
an item after a line break (which becomes a new paragraph) is body text.

Not done: WordPerfect paragraph numbering (WP 5.1 and 6+) still arrives as
text; there were no sample files with outlines to check against.

## Damage and recovery (2026-11-29)

Two kinds of loss need different answers.  A program that writes bad data
(WordPerfect's type-ahead corruption) is caught by checking before replacing:
`SaveDocumentToFile` builds the package in memory, reads it back with the
strict local-header reader and loads it as a document, and refuses to save if
that fails or the text differs (`DocumentFingerprint`: paragraph count and
plain text, deliberately not a byte comparison of re-serialised XML, so that
a harmless difference in number formatting can never make saving
impossible).  `WriteFileSafely` then writes `name.tmp`, `FileFlush`es it,
reads it back and compares, keeps previous versions, renames over the
target (`rename(2)` on Unix, `MoveFileEx` with REPLACE_EXISTING and
WRITE_THROUGH on Windows; the old delete-then-rename left a moment with no
file) and on Unix fsyncs the folder.  ODT and Word export go through the same
function (the ZIP is built in memory with `TZipper.SaveToStream`).

Damage on the disk is answered by the recovery record and salvage.

Package layout: OpenWP now writes `.owp` with its own small ZIP writer
(`PackageBytes`): every part stored, sizes and CRC in the local headers (no
data descriptors), then `recovery.dat`, then the central directory.  Stored
parts mean the bytes on the disk are the XML itself, so a damaged region
spoils lines, not the rest of a deflate stream, and the parts can be found
from their local headers alone.  Text is small; the size cost is small in
absolute terms (sample.owp: 16 KB instead of 2.5 KB compressed).  The format
version stays 1: an older OpenWP reads stored entries and ignores the extra
part, which is not in the manifest.

Recovery record (`recoveryrecord.pas`): a Reed-Solomon erasure code over
GF(2^8) with a Cauchy matrix, over every byte before the `recovery.dat` local
header.  Erasure coding with per-block CRC-32s was chosen over error-locating
Reed-Solomon (Berlekamp-Massey): disk damage comes in runs, the CRCs say which
blocks are bad, and the decoder is one small matrix inversion.  At most 200
data blocks (block size at least 512, a multiple of 512), parity about 10%,
and at least enough blocks to cover one lost 4 KB sector (4096/B + 1)
unless the file is smaller than that.  The header (with all the CRCs) is
written before and after the parity, and the parity is located by trying
both positions against the parity CRCs, so either header copy may be lost.
The central directory is not protected, and need not be: after repair the
parts are read from the local headers.

Opening (`LoadDocumentFromFileEx`): the normal ZIP reader and the manifest
first; if anything fails, repair from the record (result `loRepaired`, exact,
since the repaired parts still pass the manifest MD5s); if that fails and
salvage is asked for, `SalvageInto` (`loSalvaged`).  `LoadDocumentFromFile`
repairs but never salvages, so tools and tests never take a salvaged
document for the real thing.

Salvage (`salvage.pas`) relies on document.xml having one element per line
(serialization writes it that way on purpose).  Each line is kept if it loads
on its own as a tiny document (well-formed *and* valid values: the loader is
strict, so a well-formed line with a spoilt attribute would otherwise make
the whole salvage fail); the nesting of paragraphs, headers, footers and
footnotes is rebuilt with a stack; a damaged `<text>` line keeps its valid
UTF-8 with U+FFFD per bad run; pictures are kept only if their `<media>` line
survived.  Fallbacks: without pictures, then text only.  The GUI never saves
a salvaged document over the damaged file without asking (Save As with the
name suggested).

Timed backup (`timedbackup.pas`, GUI in mainform): one backup per running
process, `backup-<pid>.owp` with a `.info` beside it (original file name,
time).  The clock starts at the first change after a backup, so at most the
interval's work is lost; a failed backup is reported once.  Saving, New, Open
and a normal close remove it.  At start, backups whose process is not
running (`kill(pid, 0)` / `OpenProcess`) are offered: open (the backup is
then adopted as this session's own, so it keeps protecting the work until it
is saved), delete, or keep for later.  Previous versions are named
`name.owp.bk1` .. `.bkN` (WordPerfect used `.bk!`); opening one clears the
file name so Save cannot overwrite it with itself.

Not done: protecting the timed backups' folder against the disk itself
failing (a copy on another drive is the only answer to that), and a
"recovery record" for exported formats, which belong to other programs.

Copy on another drive (added the same day): `SaveDocumentCopy` saves the
document again, with the same verification and safe write, to
`CopyTargetFor(file, folder)` (same file name; nothing when the folder is the
document's own).  It runs after the real save has succeeded, so a missing or
failing copy never stops a save; the GUI reports the first failure in a
message and later ones in the status bar.  The folder is never created:
on Linux a missing `/media/<user>/STICK` would otherwise become an ordinary
folder on the internal disk and hide the fact that nothing reached the
stick.  Same-named documents from different folders share one copy, a known
limit, softened by the copy's previous versions.  The folder is kept with
`StorablePath`, so in portable mode a folder on the program's own stick stays
relative.

## Hard space, hard and soft hyphens, date, word count (2026-11-29)

The three are characters, not codes: U+00A0, U+2011 and U+00AD.  As
characters they need no new element kind, are found by Find, survive copy
and paste, and every other format already has them.  Reveal Codes shows them
as [HSpace], [Hard Hyphen] and [Soft Hyphen] (`SpecialCharLabel`), so they
are still visible, which is the point of Reveal Codes.

Layout: `DisplayText` is the one place that turns text into what is
measured and drawn (it replaced `ExpandTabs` at the three call sites:
`Measure`, the screen and the PDF): tabs expanded, U+00A0 drawn as a space,
U+2011 as '-', U+00AD dropped.  Since lengths change only for tabs and
soft hyphens and every width goes through it, caret positions stay right.
Breaking works on the real characters: segments now also end after
`HyphenBreakAfter` (a soft hyphen, or '-' between two letters/digits), and
a chain ends at such a segment as well as at a space.  A chain ending in a
soft hyphen reserves the hyphen's width when it is tested for fit
(`SoftHyphenW`), and `FinishLine` puts a '-' in place of the soft hyphen in
the fragment's text when the line ends there, so columns are unchanged.

PDF: drawing U+00A0 itself made every space in the document a box, because
the font subsetter (fpTTFSubsetter, used by owpdf) spoils a glyph that two
characters share, and fonts give U+00A0 the space glyph.  Drawing the
look-alike avoids it.  The subsetter bug remains for other pairs of
characters that share a glyph in a font (rare in practice).

WordPerfect 5.1: 0xA9 is the [-] hyphen code, which may break (0xAA/0xAB are
the same hyphen at the end of a line/page); a plain 0x2D is the hyphen
character (Home,-), which never breaks.  So '-' is written as 0xA9 and
U+2011 as 0x2D, and 0x2D is read as U+2011.  WordPerfect 6's 0x84 hard
hyphen is read as U+2011.

The date is typed as text (`DateText`), as asked: no date code.  The word
count (`DocumentInfo`) counts the main text, footnotes apart, headers and
footers not at all; soft hyphens and object characters are not characters.

Not done: automatic hyphenation (soft hyphens are placed by hand), Ctrl+Space
can be taken by an input method on some desktops (the Insert menu item still
works).

## Superscript (2026-11-29)

A fourth toggle, `tgSuperscript` (`[SUPERSCRIPT ON/OFF]`, saved as
`<toggle name="superscript" .../>`), with `fpSuperscript` and
`TFormattingState.Superscript`.  The size code in force is unchanged: the
layout (`FontFor`) sets superscript text at `SuperscriptScale` (60%) of it and
marks the `TFontSpec`; `FinishLine` gives the fragment a `RaiseBy` of
`SuperscriptRaise` (60%) of the small font's ascent and counts the raised top
in the line's ascent, which for an ordinary superscript stays under the
line's own ascent, so lines do not grow.  The screen and the PDF draw at the
baseline minus `RaiseBy`.  List markers are built from the paragraph's font
with the superscript taken back out.

Formats: Word `<w:vertAlign w:val="superscript"/>`; ODT
`style:text-position="super 58%"` (the size written stays the full size, as
ODF scales it); WordPerfect 5.1 and 6 attribute 5 (in the attribute numbering
both share: 0-4 sizes, 5 superscript, 6 subscript, 8 italic, 11 double
underline, 12 bold, 14 underline).  Subscript is deliberately not added (the
author only wants superscript); imported subscript is left as normal text.
The name `Raise` could not be used for the field: it is a reserved word.

## Block Protect (2026-11-29)

A fifth toggle, `tgBlockProtect` (`[BLOCK PROTECT ON/OFF]`, saved as
`<toggle name="blockprotect" .../>`), carried in `TFormattingState.BlockProtect`
like the others, so it continues across paragraphs until turned off and the
editor's pair insertion, undo, copy/paste and Remove redundant codes all work
unchanged.  `TEditor.ToggleBlockProtect` uses the selection, or the caret's
whole paragraph when there is none (a protect is about existing text, never
about what is typed next).  There is no separate "keep with next": a block
that runs from a heading into the first line of the next paragraph does it,
with one mechanism and visible codes.

Layout: `BuildParagraph` records where in the paragraph protection goes on
and off, and marks each line `Protected` when it is on at the line's start or
comes on inside it.  `Update` now builds every paragraph first and places them
afterwards, so that placement can look ahead: `LeadingKeep`, computed from the
last paragraph backwards, is the height of the protected run each paragraph
starts with, continuing through the following paragraphs while it lasts
(with the space between them).  `PlaceParagraph` receives the next
paragraph's value and (1) starts a new page before a run that begins here,
fits on a page and does not fit in what is left, and (2) when a paragraph
does not fit, ends the page before a run instead of inside it.  A run taller
than a page is laid out normally, as WordPerfect does.  Placement of a
paragraph is redone when the next paragraph's leading run height changes
(`PlacedNextKeep`), so growing text inside a block moves the block even when
the block's first paragraph is unchanged; the incremental layout still
matches a fresh one.

Export: Word `<w:keepLines/>` for every paragraph touched by protection and
`<w:keepNext/>` where it is still on at the paragraph's end; ODT
`fo:keep-together` / `fo:keep-with-next`.  These are the nearest the other
programs have, not the same thing (a block from mid-paragraph to
mid-paragraph becomes whole paragraphs).  Not imported: Word's heading styles
carry keepNext, and turning every one into a pair of codes would litter
imported documents.  WordPerfect 5.1 export leaves it out.

## Page numbering (2026-11-29)

One element kind, `ikPageNumbering` / `TPageNumberingElement`, with three
actions: format (position and style), restart (new page number) and suppress.
Saved as `<pagenumbering position="bottom-center" style="arabic"/>`,
`<pagenumbering restart="5"/>` and `<pagenumbering suppress="true"/>`.  It is
a structural code (never removed by Remove redundant codes).

The number is printed in the middle of the top or bottom margin, so it takes
no room from the text and changes no pagination.  That keeps it out of the
incremental placement entirely: `BuildParagraph` records each code's column
(`PNCodes`, given its line in step 6) and `BuildPageInfo`, after every page
is placed, works out each page's number, position, style and suppression.
A code takes effect on its page when it is on the page's first line, and
otherwise from the next page (the same rule as header codes; WordPerfect
wants such codes at the top of the page).  `PageDecor` carries the number
(`HasNumber`, `NumberText`, `NumberX`, `NumberBaseline`, `NumberFont`, the
document's default font); the screen and the PDF draw it.  `PageNumberLabel`
is what a `[PAGE NUMBER]` code in a header or footer shows, so headers follow
restarts and roman numbers too.  Outside corner uses the physical page
(index 0 is page 1, odd: right).  Pages carry no number unless a code
asks for one.  The page view draws no grey page number of its own (removed
2026-12-01): it looked like a printed number that `[PAGE NUMBERING: NONE]`
could not remove.  The status bar shows the page.

`TEditor.InsertPageNumbering` never deletes a selection (unlike `InsertCode`);
"whole document" puts the code at slot 0 of the first paragraph, replacing a
code of the same action that stands before the first text, so repeated
changes do not pile up codes.

Not done: export.  None of the exporters write headers or footers yet;
page numbering would go with them (a footer with a PAGE field and the
section's `pgNumType` in Word, `text:page-number` and a page style in ODT).

## Headers, footers and page numbers in Word and ODT export (2026-11-29)

OpenWP attaches headers, footers and numbering to pages ("from the page this
code is on, or the next"); Word and ODT attach them to sections / master
pages that begin at a paragraph.  `PageDesign.DesignSections` bridges the
two by laying the document out as the PDF export does (`TPdfMeasurer`) and
grouping pages: a section's "look" is recorded per parity (the headers and
footers active on the page, from the new `TDocumentLayout.PageHeaderFooters`,
and the number position with the outside corner resolved and suppression
applied); a new section starts at a page whose look conflicts with the
section's look for that parity, whose number style changes, or whose number
does not follow on.  It begins at the paragraph whose first line begins
that page; when the page begins inside a paragraph, the change waits for the
next page that begins with one.  Label sheets get none.

Word: every Word section's sectPr names all its header and footer parts
(default, and even when any section's odd and even looks differ, with
`w:evenAndOddHeaders` in settings), so nothing is inherited.  Parts are made
once per distinct look (`LookKey`); a header's own paragraphs go through
`ExportParagraph` with `FInHeader` (pictures left out, since a header part
would need relations of its own).  A `[PAGE NUMBER]` code becomes
`<w:fldSimple w:instr=" PAGE ">`; the style and any restart are the
section's `pgNumType`.  Sections begin as new-page sections and the
paragraph's own `pageBreakBefore` is dropped: "continuous" sections were
tried first, but LibreOffice lost the number format of continuous sections,
and since a section begins where OpenWP's page begins, a new-page break is
the faithful choice.  `w:header`/`w:footer` put a header with text at the
margin (Word moves the body below it, as OpenWP takes its room from the
text area) and a number-only one in the middle of the margin.

ODT: masters are keyed by (page setup, section); the paragraph that begins a
section takes its master page, with `style:page-number` when the numbering
restarts.  Header texts go to `<style:header>` / `<style:header-left>` (even
pages, only when they differ), their paragraph and text styles to
styles.xml's automatic styles (`HP`, `HT`; `HNumL/C/R` for the number).  The
page layout's top margin and header spacing reproduce OpenWP's placement in
the same two ways as for Word.

Odd and even: Word and LibreOffice choose by the page number, OpenWP's
layout by the physical page.  After a restart they can disagree within a
section, consistently; `OddNumberLook` / `EvenNumberLook` exchange the looks
so each physical page prints what OpenWP prints.  Checked by rendering both
exports with LibreOffice against OpenWP's PDF (title page bare, roman
preface, chapter restarting at 1 with odd/even footers): the same text and
numbers on every page.

Not done: pictures in headers and footers, footnotes.  (WordPerfect 5.1
export of headers, footers and footnotes was added on 2026-12-01.)

## Footnotes in Word and ODT export (2026-11-29)

A footnote is a `[Footnote]` code holding its own document, followed by the
object character the number is drawn at.  The exporters used to skip that
character; now, when the code before it was a footnote (`FPendingNote`), they
write the note there: Word a `w:footnoteReference` (raised) to a note in
`word/footnotes.xml`, which also holds the separator (-1) and continuation
separator (0) notes named in settings' `w:footnotePr`, with a
`w:footnoteRef` and a space starting the note's first paragraph; ODT an
inline `text:note` with `text:note-citation` and `text:note-body`.  The note's
paragraphs go through the same nested export as headers (`ContentParasXml`,
which now also saves the pending page-number and note state), so their
formatting is kept and pictures are left out; in ODT their styles stay in
content.xml (`FInNote`), unlike a header's, which go to styles.xml.  Notes
inside headers or inside notes are not written.  Word and LibreOffice number
the notes themselves, in the same order as OpenWP.  Checked against
LibreOffice: both exports print the same notes at the same places as
OpenWP's PDF; LibreOffice puts an ODT note's number tight against its text
where OpenWP indents the text a little (cosmetic).

## Headers, footers and footnotes in ODT import (2026-12-01)

The reverse of the export above.  `ReadStyleElements` keeps each master
page's `style:header`, `header-left`, `footer` and `footer-left` elements
(one with `style:display="false"` counts as none); they live in styles.xml's
DOM, which stays alive through `Load`.  Their text, and a `text:note`'s
`text:note-body`, is read by a child `TOdfImporter` (`CreateChild`) into a
document of its own: it borrows the parent's style, font, layout and list
tables (`FBorrowed`), makes no paragraph styles (`FSub`: `ImportedStyle`
gives nil, so the formatting arrives as codes) and ignores master pages.
In a sub-document `text:page-number` becomes `[Page Number]` and its object
character; in the body it stays the text it holds.

Where the master page changes (and at the first paragraph), `ApplyMasterHF`
writes, after the paragraph codes and any page break, only what changes: per
kind the occurrence and text in effect are kept (`FHF`), an equal one is not
written again, and one that ends gets a discontinue code.  A header with a
differing left version gives A on odd and B on even pages; otherwise A on
every page and B ended.  A first (header) or last (footer) paragraph holding
nothing but a page number, as OpenWP's export writes a page numbering code,
is left out of the text and becomes `[Page Numbering]` (left, centre or right
by its alignment; left on even and right on odd pages is the outside corner;
the style from `style:num-format`); the header has first claim.  A note's
object character takes the formatting of the text before it, since
LibreOffice puts the note outside the span of the word it follows.  Checked
on LibreOffice's re-save of an exported file with odd/even headers, an
outside page number and a note: the same codes come back.

## Headers, footers and footnotes in Word import (2026-12-01)

As for ODT import, with a child `TDocxImporter` (`CreateChild`) per header,
footer or note: it borrows the styles, theme, document defaults and list
definitions, keeps list counters of its own, reads the relationships of its
own part (`word/_rels/header1.xml.rels`, for pictures), makes no paragraph
styles and has no sections (`FSection = -1`).  `AddSection` records each
section's `w:headerReference` / `w:footerReference` parts (default and even;
a kind it does not name is the previous section's, as in Word; first-page
ones are read only for the suppress code, see below) and its `w:pgNumType` (number format, inherited; start).
`ApplySectionHF` runs at the first paragraph of every section: even parts
are used only with `w:evenAndOddHeaders`; the codes, page number paragraph
and outside corner work as in ODT import; the number style comes from the
section's format, and `w:start` gives a restart code (except 1 on the first
section).  PAGE fields are read in both forms: `w:fldSimple` and complex
fields (`w:fldChar` begin / `w:instrText` / separate / end, outermost only),
whose cached result is dropped; in the body they stay text.  Notes: a
`w:footnoteReference` (or endnote reference) imports the note from
footnotes.xml (endnotes.xml); the note's own `w:footnoteRef` mark and the
spaces after it are dropped, and the object character takes the formatting
of the text before it rather than Word's raised reference style.

Word picks odd and even headers by the page number, OpenWP by the physical
page; the export exchanges the looks after a restart on an even page
(`OddNumberLook`), but the import maps Word's odd and even straight across,
since undoing it would need a layout.  Checked with LibreOffice's .docx of a
WordPerfect file (header, footer with a table, two notes) and of an ODT with
odd and even headers and a note; LibreOffice's own .docx loses the number
paragraphs' alignment, so the outside corner arrives as left.

## Suppress (2026-12-01)

WordPerfect's Suppress code hides header A, header B, footer A, footer B
and/or the page number on one page.  It is the page numbering element's
suppress action with a set (`TSuppressSet`, `Suppress`); an empty set given
to `CreateSuppress` means the page number, as before.  Saved as
`suppress="true"` when it holds only the page number (older files read the
same) and otherwise as names: `suppress="header-a footer-b page-number"`.

Layout: the code joins the header codes (`THFCode.IsSupp`), so it obeys the
same rule (its page when nothing stands before it there, else the next
page) and is applied by `ApplyCodes` into `TPageState.PendSupp`, which
`StateNewPage` moves to `Supp`; unlike the others it lasts one page.
`ShownOn` drops a suppressed header or footer from the header room
(`StateTopBottom`), the page decor and `PageHeaderFooters`, so the text
takes its room; `BuildPageInfo` reads the page number part from
`FPages[].Supp` instead of walking its own codes.

Export: `DesignSections` used to split off a section at every suppressed
page.  Now a suppress code on a section's first page gives the section a
first-page look (`HasFirst`, `First`: the page's look as printed) while the
parity takes the look it would have without the code
(`PageHeaderFooters(.., AWithSuppressed)`), so the one-page title section
is gone.  Word writes `w:titlePg` and first-page header/footer references
(only in the Word section that begins the design section); ODT writes
`style:header-first` / `style:footer-first` where the first look differs,
an empty `<text:p/>` for nothing, which is ODF 1.3: the files now say
`office:version="1.3"` (LibreOffice writes 1.3 too).  An empty first-page
header still takes Word's and LibreOffice's header room on that page.

Import: a section with `w:titlePg` (ODT: a master with `style:header-first`
or `style:footer-first`) whose first-page part is missing or empty gets a
suppress code at its start for what that side would print (header A or
footer A, and the page number if it sits there).  A first page with a text
of its own is not kept.  WordPerfect: page format group 7 in 5.x (an old
byte, then the bits) and page group 2 in 6 (the bits): 1 page number, 4/8
header A/B, 16/32 footer A/B; 2 (number at bottom centre instead) and the
6.x watermark bits are not kept.  LibreOffice (libwpd) honours it, but
it knows pages only from WordPerfect's own page codes, and OpenWP writes no
soft page breaks: a suppressed header is gone up to the next hard page
break.  A title page that ends in a hard page break comes out right
(checked: no header on page 1, the header from page 2).

## Endnotes (2026-12-02)

An endnote is the footnote element with `Endnote` set (`TFootnoteElement.
Create(AContent, True)`), so everything that walks note content (spelling,
document info, media, the editor's note commands) takes both.  Its label is
`ENDNOTE`; .owp writes `<endnote>` instead of `<footnote>`.  Insert >
Endnote... uses the note window; Insert > Edit note edits either kind.

Layout: `AddSegment` numbers endnotes with their own counter (`FEndNo`, in
the cache entry as `StartEnd`/`EndEnd` like the footnote numbers), drawn
i, ii, iii; `AddNote` files them in `TLayoutParagraph.EndNotes`, so they take
no room at the foot.  After the body is placed, `PlaceEndnotes` carries on
from the final page state: below the last line (columns: the longest), above
the last page's footnotes and footer, a blank line first (`EndnoteGapPt`),
4 pt between notes; a note that does not fit starts a new page made with
`StateNewPage`, so pending header codes and suppress codes apply as on any
page; the page is appended to `FGeoms`, `FPages` and `FPageNums` (numbered on
from the last).  A note is never split.  `PageDecor` draws the endnotes
placed on the page (`FEnds`) with their marks, before the footnotes;
`NoteBlock` builds both kinds of block.  Pages past the body have no lines;
a click there puts the caret at the end of the text.

Formats: ODT `text:note-class="endnote"` (ids `edn`, citation in roman) and
`text:notes-configuration` for both classes in styles.xml; Word
`word/endnotes.xml` with its own separators, `w:endnoteReference`, and
`w:endnotePr` (docEnd, lowerRoman) in settings; WordPerfect 5.1 note group
sub 1 both ways; WordPerfect 6 note group sub 2 is read as one.  Checked
with LibreOffice: our three formats print i and ii with the right texts,
and LibreOffice's own .docx and .odt of them, and its .odt of our .wpd,
come back with endnotes and footnotes apart.

Found on the way and fixed: a line holding nothing but a note mark (one
that wrapped past the right margin) got no height, because the line took a
mark for a picture of height 0; a mark now counts as text in its font.

### Endnote placement and note number styles

`[Endnote Placement]` is `TEndnotePlaceElement` (`Restart` flag), .owp
`<endnoteplacement/>` (`restart="true"`).  `BuildParagraph` records the codes
in `TLayoutParagraph.EndPlaces` (column, restart); numbering in `AddSegment`
passes them in column order (`PassPlaces`), a restart setting `FEndNo` to 0.
`Update` keeps a list of endnotes not printed yet (`Pending`, refs into the
order); after a paragraph is placed, each of its codes takes the pending
notes plus its own before the code and prints them with `PlaceEndnoteRun`
from the page state there, then a blank line before the text goes on.  Such
a paragraph is placed afresh on every update (like balanced columns), since
what it prints depends on the paragraphs before.  The run after the body
(append mode) adds pages to `FGeoms`/`FPages`/`FPageNums`; mid-document runs
start new pages with `StateNewPage` only, the paragraphs after them landing
on those pages.  A page holding only endnotes takes the paper of the page
before.  Codes inside table cells are ignored.  The exports leave the code
out.

`TDocument.FootnoteStyle`/`EndnoteStyle` (`TPageNumStyle`, defaults arabic
and lower roman) are document settings: File > Document settings, one undo
step with the title and legal filing (`TSetDocumentSettingsCommand`),
metadata.xml `<footnote-numbers>`/`<endnote-numbers>` only when not the
default.  Layout caches the styles in the entry, so a change re-lays the
paragraphs.  Word: `w:numFmt` in the settings' `w:footnotePr`/`w:endnotePr`
and, when not the default, in every `w:sectPr` (LibreOffice reads only the
latter); read from the settings and the last section.  ODT: the
`text:notes-configuration` num-format, both ways.  Checked with LibreOffice
both ways (a / I, II from our Word and ODT files, and from its own).

## Spelling (2026-11-29)

On demand, not as you type: a command (Edit > Spelling, F7) rather than red
underlining.  Live checking would run on every keystroke in the layout and
paint code and flag legal names, citations and Latin constantly; a pass you
start fits the program's deliberate, visible style and costs nothing until
used.  The same engine could drive optional underlining later.

* **Hunspell, loaded at run time** (`hunspell.pas`, `dynlibs`): seven C
  functions, no link-time dependency, so OpenWP starts and runs the same
  without it.  Lazarus's `syneditspellchecker` binds Aspell, not Hunspell,
  so it was not usable.  On Windows paths go to Hunspell as UTF-8 with the
  `\\?\` prefix (its `myfopen` converts those to wide characters); 8-bit
  dictionaries are read as Latin-1.  FPU exceptions are masked around calls
  into the C++ code.
* **Words** (`spellwords.pas`) come from `TParagraph.PlainText`, which leaves
  codes out, so `re[Bold]cieve` is one word without any special handling.
* **The caret is the cursor.**  The session keeps no position of its own:
  each step goes on from the editor's caret (the end of the selection while
  a word is shown).  Hand edits while the window is open therefore just work.
  The point where the check stops is a paragraph ID plus a distance from the
  paragraph's end, which edits before it do not move.  The buttons check
  first that the shown word is still selected and unchanged; if not, they do
  nothing and the check carries on from the caret.
* **Minimal change**: a correction replaces only the part between the common
  start and end of the old and new word (`CommonEnds`), so codes inside the
  word survive unless they are in the changed part.  A pure insertion goes
  in before any codes at that column (`SetCaretAtTextColumn`), a replaced
  range starts after the codes before it (`SelectTextRange`).  Each change is
  an undo group so it never merges with typing.
* **Skip all** is a list kept for the session of the program, not stored in
  the document (no file format change).  **Add** goes to `words.txt` in the
  settings folder (portable-aware through `AppDataFolder`).
* **Headers, footers and footnotes** come after the body, in document order
  (2026-11-29).  Each is checked by a nested `TSpellSession` over a copy of
  its content in an editor of its own (contents off, `StartToEnd`, so it
  never wraps); a change is written back at once by `ReplaceCode` with a new
  code holding a copy of the changed content, inside a 'Spelling' group, so
  each change is one undo step in the main document.  A second phase rather
  than in-line order keeps the caret-as-cursor rule of the body intact.
  Because replacing a code gives it a new element ID and undo brings the old
  one back, the session keeps every ID a code has had.  Before acting on a
  note it checks that the code still holds what its copy started from
  (`ContentsEqual`); if not, it starts that note again.  Change all runs over
  the body and every content code in one group, then goes on in the current
  note after the changed word.

# Newspaper columns (2026-11-30)

* **Scope**: newspaper columns only, with a balanced option, after
  WordPerfect's [Col Def].  Parallel columns were left out (they are really a
  table, and tables are undecided).  A separate `[COLUMN BREAK]` code
  (Ctrl+Shift+Enter) keeps Ctrl+Enter a page break everywhere, so each code
  means one thing.  Outside columns a column break acts as a page break, as
  WordPerfect's does.
* **The code** `TColumnsElement` (count, gap in points, balanced) is a
  paragraph code like page setup: it applies to its whole paragraph and on
  from there.  A count of 1 is "off"; `ColumnDefEquals` treats every count of
  1 or less as the same.  Format > Columns uses `ApplyParagraphCode`: with a
  selection the columns before come back after it, otherwise "from here on".
* **Layout**: `BuildParagraph` breaks lines at the column width.  Placement
  keeps the column in the page state (`Cols`, `Col`, `ColTop`, `ColMaxY`);
  `NextColumn` replaces "new page" wherever a column fills up, and goes to a
  new page after the last column.  "Has content" became two questions: is
  there something in this column (space before, orphan/widow and block
  protect decisions) and on this page (page breaks, header codes, paper
  changes).  Columns that start low on a page and cannot take even one line
  move on rather than overflow.
* **X already includes the column**: `PlaceParagraph` shifts each line's X
  and marker by the column offset (`SetLineColumn`, by difference, so cached
  lines can be placed again).  Drawing, printing, PDF, caret, selection and
  `ColumnAt` therefore needed no change; only `LineAtPoint` takes an X now to
  pick the column, and Up/Down keep the goal X relative to the column.
* **Balancing** happens in `Update` when a balanced block ends (a change of
  columns, or the end of the document): the block's lines on its last page
  are refilled greedily, raising the column height from total/columns by
  the smallest overflow until they fit; gaps between paragraphs are kept,
  dropped at the top of a column.  A column or page break on that page
  leaves the columns as placed.  Because what follows decides where the
  block ends, balanced paragraphs are placed again on every update (only
  documents with balanced columns pay for that); the random-edit test checks
  the result still equals a fresh layout.
* **A hard break inside a word** now ends the line (the line breaker used to
  look for a break only at the start of a word, so `one[PAGE BREAK]two`
  stayed on one line).  Found while checking columns.
* **Export**: ODT wraps runs of columns in `text:section` with a section
  style (`text:dont-balance-text-columns` for unbalanced ones); Word gets a
  continuous section per change of columns with `w:cols`.  Word balances
  the columns of a section ended by a continuous break by itself and has no
  setting against it, so the DOCX importer reads such columns as balanced.
  WordPerfect 5.1 export leaves columns out: libwpd does not read 5.x column
  codes, so there was no reference to check a written one against.
* **WordPerfect 6 import** (libwpd's `WP6ColumnGroup`, subgroup 2): type,
  count and the first gap; parallel columns are read as plain paragraphs.
  In columns WordPerfect measures margins, margin adjustments and indent
  stops across the whole page, so in the second column they include the
  first column and the gap; `InColumn` takes the remainder.  Without it a
  sample file had indents wider than a column and grew from 82 to 161 pages.

# Tables (2026-11-30)

* **Scope** (the user did not answer the scope questions, so the
  recommended choices were taken): codes in the text after WordPerfect's,
  lines per cell and per side, rows kept whole, no extras (joined cells,
  repeated header rows, shading).  The use in mind is the pleading caption.
* **The codes** `[TBL DEF]` (`TTableDefElement`: widths in points, default
  `Lines`), `[ROW]`, `[CELL]` (optional own `Lines`) and `[TBL OFF]` are
  structural codes (never normalized away), not paragraph codes: they do
  not take part in "restore afterwards" or merging.  A paragraph's cell
  follows from its table codes in order (`ApplyElement` keeps `Table` and
  `TblCol` in the formatting state; a `[CELL]` past the last column starts
  a row), so a paragraph without codes stays in the cell before it.
  `TableDefEquals` and `TblCol` are part of the layout cache key.
* **Editing** builds on a table map (`TEditor.TableMapAt`: rows, cells,
  paragraph ranges, where `[TBL DEF]` is, where the table ends) computed
  from the codes each time.  Row and column commands insert and delete
  whole paragraphs and move `[ROW]`/`[TBL DEF]` to the new first cell when
  they must, in one undo step.  Column 0 of a paragraph (`SlotAtColumn`)
  is after its leading table codes, and typing or Enter there skips them,
  so text never lands in front of `[CELL]`.  Joining paragraphs stops at a
  paragraph holding a table code, in both views.
* **Layout**: `BuildParagraph` narrows the lines to the cell (padding 6 pt
  at the sides) and records `InTable`, `TblCol`, cell start, row start,
  `CellX/W`, `CellSides`.  `Update` gathers a row (from a row start to the
  next) and `PlaceRow` places it: the paper, forced page and column
  changes as `PlaceParagraph` does them, the row's height (3 pt padding
  above and below), a move to the next column or page when it does not
  fit, then each cell's paragraphs with `PlaceParagraph` from the row top
  (the cell top counts as a column top, so no space before the first
  paragraph).  The page helpers became methods (`StateNewPage`,
  `StateNextColumn`) for this.  Rows are placed again on every update
  (cheap: no measuring); the random-edit test still matches a fresh
  layout.  The table's lines are `TRule`s per page; a row taller than a
  page gets its side lines on every page.  A table is 3 pt clear of the
  text above and below.  Without pages `Para.Top` comes from the placement
  so that the draft view finds lines of cells side by side.
* **Up/Down** use `TableVertical`: in a table the line above or below is
  in the cell of the same column in the next row.  `LineAtPoint` already
  picked the column by X, so clicks needed nothing new.
* **Export**: ODT `table:table` with column styles and cell styles (lines,
  padding); Word `w:tbl` with a fixed grid, cell margins and `w:tcBorders`.
  Missing cells at the end of a row are written empty.  No section break
  is written inside a table.  Tables inside headers, footers and notes are
  written as paragraphs.
* **Import**: ODT and Word tables become codes; the most common lines
  become the table's (all lines on a tie); a cell spanning columns is
  followed by empty cells and the lines between them are dropped.  Word
  borders come from `w:tcBorders`, else the table's `w:tblBorders` (outer
  sides at the edge, `insideH/V` between), else the table style's.
* **WordPerfect 6** (libwpd's `WP6CharacterGroup` 0x2A..0x2C and
  `WP6EOLGroup`): `[Tbl Def On]`, a column group per column (width at +1,
  WPU), `[Tbl Def Off]` starts the table; EOL 0x0A is a cell, 0x0B..0x10 a
  row and cell, 0x11..0x13 the end (one-byte 0xC6, 0xC0..0xC5, 0xBD..0xBF).
  Cell data: 0x8B gives "line off" bits (left 1, right 2, top 4, bottom
  8), 0x84 the cell's own justification, 0x85 the column span.  As libwpd
  does, a line between two cells shows when both have it.  WordPerfect
  measures margins and indents in a cell from the page edge, so `InColumn`
  takes the cell's offset off (the BARBRI8 sample's buyer column had a
  3.8" indent before).
* **WordPerfect 5.1** both ways (libwpd's `WP5DefinitionGroup`,
  `WP5TableEOLGroup`, `WP5TableEOPGroup`): [Tbl Def] is group 0xD2 sub
  0x0B, 48 + 10 bytes per column: two bytes, the old column count, 20 + 5
  per column of old values (kept by WordPerfect, skipped by libwpd; written
  as zeros), flags (position 0: left margin), a byte, the column count, 4
  bytes, left and right gutter (written as the 6 pt cell padding), 10
  bytes, the left offset, then per column width (WPU), attributes (2
  bytes) and alignment (1 byte).  Group 0xDC: sub 1 row, sub 0 cell (11
  bytes: flags, column, column span, row span, 4 bytes, attributes,
  justification), sub 2 table off; 0xDD is the same at a page end.  A
  cell's code ends the cell before it, so the last paragraph of a cell is
  written without a hard return.  libwpd draws all four lines of every
  WordPerfect 5 cell and reads no line settings, so lines are neither
  written nor read; margins inside a table are not written either (they
  would be measured from the page).  The reader fills columns a cell skips
  (spans) with empty cells.  Checked by a round trip and by LibreOffice
  opening a written file, not in WordPerfect itself.
* **Headers, footers and footnotes**: their layouts are unpaged, so a
  block's lines are its layout's `PageRules(0)`, drawn at the block's
  place (screen and PDF).  The content window has a Table button (a
  note's table is 14 pt narrower: `InsertTable` takes a total width).  The
  exporters keep table state per content (`ContentParasXml` saves and
  restores it, since a note is written in the middle of its paragraph).
  ODT: a header's table styles go to styles.xml as `HTbl`/`HCell`; a
  note's table is wrapped in an as-char `draw:frame`/`draw:text-box`, as
  LibreOffice writes it, because Writer holds no table directly in a note
  (a bare one is dropped); the frame's style must have a parent "Frame"
  style (the file defines one) or LibreOffice shows an empty box.  Word:
  `w:tbl` in header parts and footnotes, and a `<w:p/>` after a table that
  ends a story.  WordPerfect 6 sub-documents read their tables.
  WordPerfect 5.1 headers and notes carry their tables both ways.
* **Joined cells** (added the same day, columns only: joining down across
  rows would tie rows together and undo "rows kept whole"): `[CELL]`
  carries `Span`.  `ApplyElement` keeps `TblSpan`; the next `[CELL]`
  starts at `TblCol + TblSpan` (a row ends when that passes the last
  column), and a span is clamped to the columns left.  The layout makes
  the cell as wide as its columns, and `PlaceRow` draws its lines around
  all of them.  `JoinCells` removes the `[CELL]` codes of the joined
  cells (their text goes on in the first; an empty one-paragraph cell is
  dropped) and sets the span; `SplitCell` sets it to 1 and adds empty
  cells.  A column inserted inside a joined cell widens it, a deleted one
  narrows it.  Files: ODT `number-columns-spanned` plus covered cells,
  Word `gridSpan` with the summed width, WordPerfect 5.1 the cell code's
  span byte (libwpd reads it), WordPerfect 6 the cell's span (its line
  grid now fills every column a cell takes).  The importers used to
  stand in empty cells for spanned columns and drop the lines between;
  that is gone.
* **Not done**: nested tables are refused by the editor and flattened on
  import; cells joined across rows.  (ODT and Word import read headers,
  footers and notes since 2026-12-01, tables in them too.)

## Paragraph styles (2026-12-01)

WordPerfect 6-style paragraph styles, kept visible: one `[STYLE:Heading 1]`
code (`TStyleElement`, `ikStyle`) instead of a pile of formatting codes.

* **Definition**: `IParagraphStyle` (reference-counted `TParagraphStyle`):
  an Id, a display name, a built-in flag and a list of codes, limited by
  `IsStyleCode` to character formatting and the paragraph's own formatting
  (no paper, columns, tables or Block Protect).  The document's list and
  every `[STYLE]` code share the same object, so changing a style changes
  every paragraph that uses it; `TDocument.StylesChanged` bumps
  `StylesRevision`, which the layout cache checks like `DefaultsRevision`.
  A header, footer or footnote shares its document's styles
  (`ShareStyles`, also in `CopyDocument`).
* **Built-in styles** (`ParagraphStyles`): Title, Heading 1-3, Quote, with
  sizes relative to the base size.  They set no spacing, because a spacing
  code also sets the line spacing and a heading must not undo the double
  spacing of a court filing.  Body Text is not a style: a paragraph without
  a `[STYLE]` code is body text, formatted by the document defaults.  Ids
  are fixed English words ("Heading1") and names are shown, so documents
  stay the same if the menus are ever translated (Word does the same).
* **The new rule**: a style applies from its code to the end of its
  paragraph, then what it set goes back to what it was.  `ApplyElement`
  for `ikStyle` keeps the state from just before the code in
  `State.Saved` (a dynamic array of the record's own type, one item) and
  marks the properties the style's codes set as `poStyle`;
  `EndParagraph` copies back only those still marked `poStyle`, so a code
  after the style that sets the same property keeps its value and carries
  on, as codes always do.  A second style in a paragraph replaces the
  first.  Every walk through a document calls `EndParagraph` between
  paragraphs: `GetFormattingAt`, the layout, the editor's list and
  paragraph-format commands, and the ODT, Word, WordPerfect 5.1 and text
  exporters.  The importers build their own state and never meet the code.
  Normalize ("remove redundant codes") never removes `[STYLE]` (see below
  for how it judges the codes after it).
* **Editing**: `SetParagraphStyle` replaces the `[STYLE]` codes of the
  selected paragraphs with one at the start of each (nil: body text).  A
  new paragraph code goes after a leading `[STYLE]` code
  (`ParagraphCodeSlot`), otherwise the style would override it; "restore
  after" takes the state after `EndParagraph`.  Enter at the end of a
  heading gives body text for free (the new paragraph has no code), and a
  merge drops the second paragraph's `[STYLE]`: the merged paragraph keeps
  the first one's style.  Format > Paragraph style lists Body text and the
  document's styles (Ctrl+1 to Ctrl+3 for the headings).
* **Files**: `<style ref="Heading1"/>` in document.xml; in styles.xml a
  `<paragraph-style id= name= builtin=>` holding its codes as a
  one-paragraph `<document>`, written and read by the document.xml code.
  styles.xml is read first; a missing style is kept as an empty one of
  that name, and missing built-in styles are added (they cannot be
  deleted).
* **Styles window** (`StylesDialog`, Format > Paragraph style > Edit
  styles): apply, new from paragraph, update to match paragraph, rename,
  reset (built-in only), delete (not built-in).  Each is one undo step
  through the editor: `TSetStyleCommand` (name and codes, both directions
  kept as copies) and `TStyleListCommand` (add or remove, back at the same
  place).  The main form rebuilds its style menu whenever `StylesRevision`
  moves, so undo updates the menu too.
* **Editing by example** instead of a style editor with its own dialogs:
  format a paragraph with the ordinary commands, then "New from paragraph"
  or "Update to match paragraph" (Word's "Update to match selection").  The
  style's codes are the codes of the paragraph's current style with the
  codes at its start (before its first text) on top; a code replaces an
  earlier one that sets the same property.  The paragraph then gets the
  style, and its leading codes the style now holds are removed, except one
  whose value carries on into the text of the next paragraph (its property
  in the state after the next paragraph's leading codes still comes from
  that code): removing it would change the following text.  So a
  `[CENTER]` that centres three lines stays; the usual pair of a code in
  the heading and a restoring code in the next paragraph goes into the
  style.
* **Delete** removes the style's codes from the document and from inside
  headers, footers and footnotes (those codes are replaced by a copy
  without them), then removes the style from the list.  New user styles
  get Ids "User1", "User2"... (`NewStyleId`); a rename changes only the
  name.  New headers, footers and footnotes share the document's styles.
* **Word and ODT** (stage 3): the exporters still write complete direct
  formatting, so the look never depends on another program's idea of a
  style; the styles are written as well, so Word and LibreOffice know the
  headings (navigation pane, navigator, tables of contents).  Built-in
  styles take the other program's names ("heading 1", "Heading_20_1",
  "Quotations"; `ParagraphStyles` holds the tables), headings get their
  outline level (Word `w:outlineLvl`, ODT `text:h` and
  `style:default-outline-level`), user styles are custom styles (Word
  `w:customStyle`) under their own names.  A paragraph names its style
  (`w:pStyle`, or the parent of its automatic style), and the run
  properties the style sets are written on every run even where they are
  the default (`<w:b w:val="0"/>`, an ODT text style on all text), or the
  style's would show through.
* **Import**: Title, Heading 1-3 and Quote come back as the built-in
  styles; a user style (Word: `customStyle`; ODT: a named style that is not
  one LibreOffice comes with, `IsStockOdfStyle`) is matched by name or made.
  A style it makes gets codes for what the source style sets
  (`GiveStyleCodes`): the importer's own paragraph and run code writers run
  on the style's resolved properties into a scratch document that starts
  from the document defaults, and the codes a style can hold are kept (not
  lists, page setup or columns).  The same writers as for real paragraphs,
  so the style's codes and the paragraphs' agree, and a paragraph with
  nothing of its own is just `[STYLE]` and its text.  The
  importer puts the `[STYLE]` code first and applies it to its own state,
  so the codes it writes are those that differ from the style; after the
  paragraph it works the state out again from the codes (`FinishStyled`),
  because it sets state fields directly, without their sources, and
  `EndParagraph` needs those.  LibreOffice does not mark user styles in
  .docx, so those come back as plain codes.
* **Normalize** now applies `[STYLE]` codes (and calls `EndParagraph`), so
  it knows what is really in force, and keeps a code that sets a property
  the paragraph's style set even when it changes nothing (it must hold if
  the style changes).  Before, `[BOLD OFF]` in a bold heading was judged
  redundant and removed, which importing (it normalizes) exposed.  The
  editor's "Remove redundant codes" uses the same `RedundantCodes`.

## Translations (2026-12-01)

* **Resource strings, gettext files**: the text is in two resourcestring
  units (`gui/uistrings.pas`, `src/core/corestrings.pas`).  FPC 3.3 writes
  `.rsj`; `tools/make_pot.py` turns both into `languages/openwp.pot`
  (`#: unit.ident` names each entry, as Lazarus's `TPOFile` expects;
  `msgctxt` only where two identifiers share their English).
* **Loading** (`gui/uitranslation.pas`) runs in the program file before
  `Application.CreateForm`, because the menus and dialogs take their text
  when they are built, so changing the language takes a restart.  It calls
  `SetUnitResourceStrings` for `uistrings`, `corestrings` and
  `lclstrconsts` with its own callback instead of Lazarus's
  `TranslateUnitResourceStrings`, whose `TPOFile.Translate` matches by
  identifier alone: a .po file older than the program would hand back the
  translation of a string whose English has since changed, and a `%`
  argument out of step makes `Format` raise.  Our callback takes an entry
  only when its msgid is the English the program has now, it is not fuzzy,
  and `FormatArgsMatch` agrees (the same argument numbers and conversions;
  an English string that is no Format string, "150%):", takes anything).
  A test runs the same check over every shipped .po file.
* **Choosing** (`src/core/uilanguage.pas`, no LCL, tested): gettext's
  order on Linux (LANGUAGE, honoured only when there is a locale, then
  LC_ALL, LC_MESSAGES, LANG), the user locale on Windows; region file,
  then language file; English ends the search.  The settings folder's
  `languages` comes before the program's so a translator needs no write
  access to the program.
* **View > Program language** (`gui/uilanguagedialog.pas`) lists
  `AvailableTranslations` (every `openwp.xx.po` in the languages folders)
  by `LanguageNativeName`, so each is readable whatever language the
  dialog is in.  `SortedByNativeName` orders them: Latin-script names first,
  alphabetically with accents folded (Español among the E's), then other
  scripts in code point order, which keeps each script together (Greek,
  Cyrillic, Hebrew, Arabic ... Korean).  "Same as the computer" and
  English stay at the top; "Same as the computer" shows what `auto` gives now.  It
  writes the setting and asks for a restart (see Loading).  The rows are
  owner-drawn at the tallest name's height, and the list grows to the
  height the widget set really draws them (GTK pads rows; Hebrew and
  Korean names are taller), so the whole list shows without scrolling.
* **Not done**: the window layout is not mirrored for Hebrew (the LCL's
  `BiDiMode` is barely supported on GTK2), so only the text is Hebrew;
  Reveal Codes shows right-to-left text in logical order, as it does for
  any document.  The RTL's own messages (SysConst) stay English.

## Line height and pleading paper (2026-12-22)

Stage 3 of the WordPerfect lines plan (horizontal lines and the footnote
separator came first).

* **`[LINE HEIGHT]`** (`TLineHeightElement`, `fpLineHeight`) is a paragraph
  code like `[SPACING]`: it applies to its whole paragraph, carries on, can
  be part of a paragraph style, and the Format > Paragraph command restores
  after the paragraph.  Layout uses it in place of the line's natural height
  (`FixedH`), times the line spacing; the baseline stays the descent above
  the line's foot in both cases (`L.Ascent := L.Height - LineDesc`, which is
  what the old `LineAsc + (Height - Natural)` was), so taller text reaches
  into the line above, as WordPerfect's fixed height does.  An empty
  paragraph's line gets the same height.  Format > Paragraph only adds the
  code when the height changed, so formatting a paragraph there does not
  scatter `[LINE HEIGHT:AUTO]` codes.
* **Word and ODT** keep only the product: Word's `w:lineRule="exact"` and
  ODF's `fo:line-height` as a length are the height times the spacing, and
  both come back as `[LINE HEIGHT]` with single spacing, which lays out the
  same.  Word's "at least" stays automatic.
* **`[PLEADING]`** (`TPleadingElement`: Lines, 0 for off, and Spacing) is a
  structural code, not a paragraph code: like page numbering it takes
  effect on the page whose first line holds it, otherwise the next
  (`EffectivePage` in `BuildPageInfo`, now shared by both), and holds until
  another.  `PleadingDecor` adds to the page's `TPageDecor` the numbers
  (`PleadNums`, in the default font) and two rules (`PleadRules`), which
  `SeparatorRules` hands out with the footnote separator, so the screen and
  the PDF (and so printing) draw them with code they already had.
* **Lining up**: number k's baseline is k × Spacing − the default font's
  descent, from the top of the text area: the baseline a line of that
  height in that font gets.  So text in the default font set on the grid
  (`[SPACING:B0 A0 L2]` and a line height of half the spacing) sits on the
  numbers; a test checks all 27 lines of a Letter page.  Text in another
  font has another descent and sits a little off, as in WordPerfect.  A
  header moves the text down but not the numbers; the caption of a
  pleading normally starts at the top margin, so this was left alone.
* **InsertPleading** places the code and the grid codes in one undo step.
  For the whole document they go at the very start in that order, after a
  pleading code already there (which is replaced in place), each replacing
  a code of its kind before the first text.
* **Not done**: export of pleading paper to Word (it would be a header with
  a text box and line numbering) and ODT, WordPerfect line height in either
  direction, and a separate font for the numbers.
