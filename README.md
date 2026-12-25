# OpenWP

A native, cross-platform, open-source word processor inspired by WordPerfect,
written in Free Pascal / Lazarus.  Its defining feature is **Reveal Codes**:
the formatting instructions are real elements of the document, not hidden widget
state.  This repository implements **milestones 1 to 5** of the Design
Specification (section 21.2) and the first part of the layout stage: the
canonical document model, formatting resolution, the editing controller with
undo/redo, a ZIP package format, an incremental layout engine with line
wrapping, bidirectional text, pagination, paragraph formatting and sections, and
a Lazarus GUI with a multi-page view and a live Reveal Codes pane.

![OpenWP: the page view above, the Reveal Codes pane below](docs/screenshots/Welcome_to_OpenWP.png)

![OpenWP on Windows with samples/lorem-ipsum.owp open: headers, footers, a footnote, indents and a dot-leader tab in the page view, and the codes that produce them in the Reveal Codes pane](docs/screenshots/Screenshot01.png)

*Top: the welcome document on Linux.  Bottom: `samples/lorem-ipsum.owp` on
Windows, at 214% zoom.*

**Your documents survive damage.** Every `.owp` file carries its own
recovery record.  If part of a file is damaged, by a bad disk sector, a
failed copy or a broken download, OpenWP rebuilds it exactly when it opens
it, for damage up to about a tenth of the file.  Beyond that, it salvages
everything it can still read.  Safe saving, previous versions, timed backups
and an optional copy on another drive guard against the rest (see
*Protection against damaged files and lost work* under
[What is implemented](#what-is-implemented)).

## What's new

### 0.26.1

Fixed:

* **Keys typed in the Find and replace window could change the document.**
  With that window or the Spelling window in front, Ctrl+X, Ctrl+C, Ctrl+V,
  Ctrl+A, Ctrl+Z and Ctrl+Y went to the document behind it: Ctrl+A then
  Ctrl+V in the Find field replaced the whole document with what was pasted.
  They now work in the field being typed in.  Updating is recommended.
* **The Close button and the Esc key** now close the Find and replace window
  (only the X in its corner did).

### 0.26

New:

* **Pleading paper** (Page > Pleading paper): line numbers 1 to 28 down
  the left margin of every page, 24 points apart, with a double line beside
  them and a single line right of the text, as courts want.  The dialog can
  also set your text on the numbered lines.  The number of lines and the
  spacing can be changed.  Shown on the page, printed and in the PDF.
* **Line height** (Format > Paragraph): a fixed height for every line of a
  paragraph, whatever its fonts, like WordPerfect's Line Height: Fixed.
  Line spacing multiplies it, so 12 points double spaced is exactly 24.
  Kept in Word and OpenDocument files.
* **Help > Open sample document:** copies the sample documents that come
  with OpenWP to an "OpenWP Samples" folder in your Documents folder (a
  "Samples" folder in `OpenWP-data` for a portable copy) and opens the Open
  dialog there, so they are easy to find, can be changed and saved, and
  stay where you can see them.  Samples already in the folder are left as
  they are, so your changes to them are never overwritten.  The samples
  include a WordPerfect file, to try the import.
* **.owp files open in OpenWP on Linux** too (the Windows installer and the
  Microsoft Store package already did this).  File > Create desktop
  shortcut registers the file type for your account; a shortcut made by an
  earlier version is brought up to date by making it again.  The AppImage
  carries the file type as well, for tools such as Gear Lever that add an
  AppImage to the applications menu.
* **Help > Open program folder:** opens the folder OpenWP is installed in
  (for an AppImage, the folder holding the AppImage file).
* **AppImage updates:** the AppImage can now be updated with
  AppImageUpdate or tools that use it, such as Gear Lever, which download
  only the parts that changed.

Improved:

* **Changing a page code:** double-click a `[PAGE]` code in Reveal Codes to
  open Page setup filled in from it.  In a label document it opens the
  label sheet, so the space kept free inside the labels can be changed.
  Page setup keeps paper of an unusual size instead of putting in the
  default paper.
* **Right-to-left text:** Hebrew words keep their spaces and full stops on
  the correct side on the page; Reveal Codes shows right-to-left text in
  the order it reads; brackets in right-to-left text face the right way in
  the PDF and in Reveal Codes.
* **Right-click Cut, Copy, Paste and Delete** work in text fields and
  dialogs on Linux (they did nothing, or copied nothing, before).
* **The note window** keeps its OK and Cancel buttons inside the window
  and remembers where it was on the screen.

### 0.25

New:

* **Insert > Footnote separator:** the line above the footnotes, for the
  whole document: left, centred, right or margin to margin, its length and
  line style (the same styles as horizontal lines), the space above and
  below it, and the space between notes.  Saved in the document; the
  default is the 2" line as before.
* **Reveal Codes in the note window:** the window that edits footnotes,
  endnotes, headers and footers has its own Reveal Codes pane (F11 or the
  Reveal Codes button).

Improved:

* **The note window shows text at the document's size:** it opens at the
  main window's zoom.  Zoom there with Ctrl and the mouse wheel or Ctrl+plus
  and Ctrl+minus (Ctrl+0 goes back to the document's); the zoom is
  remembered separately for footnotes and endnotes, with the window's size
  and whether it shows Reveal Codes.
* **Opening a note is easier to find:** double-click a footnote's or
  endnote's number in the text, or its text at the foot of the page, or
  right-click it for Edit footnote / Edit endnote.  The pointer turns into a
  hand over a note, with a tip saying so.
* **Changing the program's language** rewrites the welcome document in the
  new language at once, as long as nothing has been typed in it.

### 0.24

New:

* **View > Center page:** when you have zoomed in so the page is wider
  than the window, scrolls sideways to put the page in the middle.  A page
  narrower than the window is always kept centred.
* **Right-click menu** in the document: Cut, Copy, Paste, Font and
  Paragraph, and the table commands when you click in a table.  On a
  misspelled word it offers suggestions and Add to dictionary.  Right-click
  inside a selection to keep it; anywhere else moves the cursor there first.
  The Reveal Codes pane has one too: on a code it offers Edit code (as a
  double click does) and Delete code, then the same clipboard, Font,
  Paragraph and table commands.
* **Selecting by dragging** keeps scrolling while the mouse is held past
  the edge of the window, faster the further out it is.
* **Ctrl+Up and Ctrl+Down** move by paragraph; with Shift they select
  whole paragraphs.
* **Dashes and symbols:** Insert > Em dash (Ctrl+Alt+minus) and En dash
  (Ctrl+Alt+Shift+minus), and Insert > Symbol for the section, paragraph,
  copyright, registered, trademark and degree signs.
* **Insert > Special character:** about 240 characters in groups
  (punctuation, legal, currency, mathematics, fractions, arrows, Greek,
  shapes and accented letters), searched by English name or by code such
  as U+00A7, drawn in the font at the cursor.  Nothing about what you
  insert is remembered.
* **Horizontal lines**, after WordPerfect's: Insert > Horizontal line
  (Ctrl+F11) puts a line across the page; Insert > Custom line, or a double
  click on the `[HORIZONTAL LINE]` code, sets where it goes (full, left,
  right, centred, or set from the page's edge), its length, style (single,
  double, dashed, dotted, thick, extra thick, thick and thin), thickness
  and the space above and below.  Read from WordPerfect 6 files; written to
  Word and OpenDocument files as a bottom border, and read back from
  them.
* **Pleading paper** (Page > Pleading paper): numbers 1 to 28 down the left
  margin of every page, 24 points apart, with a double line beside them and
  a single line right of the text, as courts want; the text can be set on
  the numbered lines in the same step.  The count and spacing can be
  changed.
* **Line height** (Format > Paragraph): a fixed height for every line of a
  paragraph, whatever its fonts, as WordPerfect's Line Height: Fixed.
* **Smart quotes**, on by default: a typed " or ' becomes the curly
  quotation mark it stands for: opening after a space, a bracket, a dash or
  the start of a paragraph, closing elsewhere, and an apostrophe inside a
  word (don’t).  The marks follow the language of the text: “…” for
  English, „…“ for German, «…» for French, Italian, Spanish, Russian and
  Ukrainian, „…” for Polish.  Ctrl+Z straight after gives back the straight
  quote, for inches and feet.  Turn it off under Format > Quotes, where
  Convert to smart quotes and Convert to straight quotes change the ones
  already in the selection, or the whole document without one, as one undo
  step.  An apostrophe at the start of a word ('90s) comes out as an
  opening quote, as in other word processors.  Find treats straight and
  curly quotes as the same, so "don't" finds don’t.

Improved:

* **Help > About** is a proper window: the license and warranty, a link to
  the project's website, the WordPerfect trademark notice, the parts made by
  others, the build and where the settings file is, with Copy details (for
  a bug report) and License buttons.
* **Dialog buttons** are as tall as the desktop theme wants as well as
  wide enough, so no caption is cut off; OK and Cancel use the same small
  pictures whatever the theme.

Fixed:

* **Up, Down, Page Up and Page Down** move the cursor again outside
  tables (broken in 0.22 and 0.23).
* **Desktop shortcut under Wine:** the Windows build running under Wine
  offers a desktop shortcut when the desktop has none for that copy, even
  if a menu entry already exists.

### 0.23

New:

* **The same document in two windows:** opening a document that is
  already open in another OpenWP window shows it read-only, on grey paper
  with `READ-ONLY` in the status bar, so it can be read, copied and
  printed without any risk of changing it.
* **View > Page width:** the page zooms to fill the window's width.  It is
  on by default and turns off when you zoom by hand.
* **View > Screen fonts:** the font, size and boldness of the Reveal Codes
  pane and the status bar.
* **Instant language switch:** choosing another program language changes
  the menus and dialogs at once, without a restart.
* **Italian, Polish and Ukrainian**, making 11 languages besides English.
* **Help > Open settings folder:** opens the folder holding `OpenWP.ini`,
  for a Microsoft Store install too.

Improved:

* **Larger text:** dialogs and the program's own small text grow with
  Windows' Text size setting.
* **Buttons:** every dialog button fits its caption in every language, and
  OK, Cancel and Close show small pictures, to tell them apart at a glance.
* **Reveal Codes:** long paragraphs wrap instead of running off the side.
* **PDF export:** the PDF uses the same layout as the document window, and
  an hourglass shows while it is made.
* **High-resolution screens:** dialogs are scaled to match.

Fixed:

* **Duplicate desktop shortcut:** OpenWP and its installer no longer make
  a second shortcut when one already exists, on the user's own desktop or
  on the one all users share.

## Build and test

Requires Free Pascal 3.2 or later (units used: fcl-xml, fcl-fpcunit,
paszlib, hash).  The core and its tests need no Lazarus.

    ./build.sh          # builds the test runner and demos, runs the tests
    ./build.sh debug    # same, with heap tracing (reports leaks)
                        # (both use the fpcupdeluxe compiler in
                        # ~/fpcupdeluxe/fpcupdeluxe when present;
                        # FPCUP_DIR or FPC override it)
    ./bin/RevealDemo    # console walk-through of the model
    ./bin/MakeSample sample.owp   # a multi-page document with Hebrew text
    ./bin/LayoutBench [paragraphs]   # full layout versus incremental update

The GUI needs the Lazarus LCL:

    ./build_gui.sh      # fpc against a built gtk2 LCL; defaults to the
                        # fpcupdeluxe install in ~/fpcupdeluxe/fpcupdeluxe
                        # (FPCUP_DIR, LAZARUS_DIR or FPC override it);
                        # copies the translations to bin/languages
    ./bin/OpenWP [file.owp]

`gui/OpenWP.lpi` is provided for opening the project in the Lazarus IDE
(`lazbuild gui/OpenWP.lpi`).  It has not been opened in Lazarus: the GUI was
built and exercised with `build_gui.sh`.  If the .lpi gives trouble, create a
new Application project, add `gui/OpenWP.lpr`, and set the unit search path to
`src/core;gui`.

The .lpi has eleven build modes (Linux/Windows Release and Debug, a Win32
Release, and two-pass whole-program-optimisation modes for Linux, Win64 and
Win32).  `gui/BuildModes.xml` is the same set exported on its own.  Output goes
to `bin/<cpu>-<os>/`, units to `build/lib/...` (one folder per mode).  For a
WPO build run **Build** (not just Compile) in Pass1, then Pass2.  The Linux
modes carry no target OS, so they build for whichever system you are on.
The Linux Debug, Linux Release and Linux WPO Pass2 modes then run
`tools/install_local.sh`, which installs the program as `~/.local/bin/openwp`
and the translations in `~/.local/share/openwp/languages` (an installed
program looks for them in `../share/openwp/languages` from its own folder).
Debug modes have debug info and heaptrc on; Release modes keep range,
overflow, stack and I/O checks on.

On Windows without the shell scripts, the equivalent for the tests is

    fpc -Mobjfpc -Sh -Fusrc\core -Fisrc\core -Futests -Fitests -FUbuild -FEbin tests\TestRunner.lpr

## Layout

    src/core/
      defines.inc        compiler settings and string policy (objfpc, UTF-8)
      appsetup.pas       SetupUtf8: UTF-8 default code page
      pathutils.pas      CombinePath (never join paths with raw +)
      ownedobjects.pas   TOwned: frees an object when the routine ends
      unicodeutils.pas   code-point counting, surrogate-safe helpers
      documenttokens.pas inline elements: text, toggles, font, size, language,
                         direction, unknown (preserved verbatim)
      formatting.pas     effective formatting and where each property came from
      documentmodel.pas  TDocument / TParagraph and all editing operations
      revealcodes.pas    Reveal Codes text and item list (no GUI dependency)
      serialization.pas  document.xml, styles.xml, metadata.xml
      docpackage.pas     .owp ZIP package, manifest with MD5 checksums, safe
                         saving, repair and salvage on opening
      recoveryrecord.pas Reed-Solomon recovery record
      salvage.pas        reading what is left of a damaged document.xml
      timedbackup.pas    timed backups and the ones a crash left behind
      opendocuments.pas  which documents other running copies have open
      documentinfo.pas   word and character counts, the date as text
      editcommands.pas   undoable commands, transactions, undo manager
      editor.pas         TEditor: caret, selection, typing, formatting, clipboard
      bidi.pas           Unicode bidirectional algorithm (levels, visual order)
      layout.pas         layout engine: wrapping, bidi, pagination, incremental
                         updates, caret/selection mapping
      listnumbering.pas  list markers, numbering and placement
      spellwords.pas     the words a spelling check looks at; minimal change
      spellcheck.pas     the spelling check as a command (no GUI)
      hunspell.pas       Hunspell, loaded at run time; dictionary search
      desktopentry.pas   text of a Linux .desktop file (quoting, parsing)
      samplefiles.pas    where the sample documents are; copying them for
                         Help > Open sample document
      corestrings.pas    the core's user-facing text, as resource strings
      uilanguage.pas     which translation to load; the Format check
    gui/
      editorviews.pas    TDocumentView (pages), TRevealView (codes pane)
      mainform.pas       window, menus, status bar, code-editing dialog
      fieldsdialog.pas   small multi-field dialog built in code
      spelldialog.pas    the Spelling window
      desktopshortcut.pas the desktop shortcut (Linux, Windows, Wine)
      uistrings.pas      the GUI's text, as resource strings
      uitranslation.pas  loads the chosen .po files (at start-up, or on a change)
      uilanguagedialog.pas View > Program language
      screenfontsdialog.pas View > Screen fonts
      statusline.pas     the status bar, drawn in any chosen font
      dialogfit.pas      buttons fitted to their text, text-size scaling
      OpenWP.lpr / .lpi  program and Lazarus project
    tests/               FPCUnit suite (888 tests)
    languages/           translations: openwp.pot (template), openwp.xx.po,
                         lclstrconsts.xx.po (the LCL's, from Lazarus)
    tools/make_pot.py    writes languages/openwp.pot from the .rsj files
    windows/             what the Windows builds ship beside OpenWP.exe:
                         libhunspell.dll per target, dict/en_US, and the
                         script that builds the DLL
    demo/RevealDemo.lpr  console walk-through
    docs/DESIGN-NOTES.md decisions taken while implementing, and what is next

## What is implemented

* One canonical model: Document, Paragraphs, ordered inline elements.
* Positions in code points (never bytes); surrogate pairs are one position.
  The caret moves by grapheme cluster: a letter with its combining marks
  (Hebrew nikud, a separate accent), an emoji sequence, a flag or a Korean
  syllable of conjoining jamo is one step for the arrow keys, clicks and
  Delete, while Backspace takes a letter's marks off one at a time (an emoji
  or flag goes whole).  Reveal Codes still steps by code point.
* Edit operations with invariants, `GetFormattingAt` with per-property source
  tracking, relative and absolute font sizes that keep their mode.
* Reveal Codes text and `ExplainProperty` ("Bold = ON, set by [BOLD ON]").
* ZIP package with version number, checksums, atomic-style save and
  forward-compatible handling of unknown inline elements.
* **Protection against damaged files and lost work**:
  * Every `.owp` carries a recovery record (about 10% of the file, at least
    4.5 KB): when a damaged file is opened, OpenWP rebuilds it exactly, for
    damage up to about a tenth of the file, or a whole lost 4 KB disk sector
    in even a small file.  It says so, and saving stores the repaired copy.
  * Beyond that, opening salvages what can still be read, line by line, with
    formatting, notes and pictures: a damaged stretch of text is kept with a
    mark (U+FFFD) where it was spoilt, and only what was on the bad lines is
    lost.  Save then asks for a name, so the damaged file stays until you
    decide.  Files saved by older versions (compressed, without a record) are
    salvaged too, as far as they can be decompressed.
  * The parts are stored uncompressed, so the text in an `.owp` file is plain
    text even to a text editor or `unzip`.
  * Saving reads the new file back as a document before it may replace the
    old one, flushes it to the disk, and reads it back again to compare; a
    failure leaves the old file untouched.
  * Previous versions: saving keeps the file as it was as `letter.owp.bk1`,
    the one before as `.bk2` (2 by default, 0 to 9).  Open them with File >
    Open ("Previous versions"); Save then asks for a name, so a previous
    version is not overwritten by itself.
  * Timed backup (every 5 minutes by default) while there are unsaved
    changes, to a `backup` folder in OpenWP's data folder.  Saving, starting
    another document or quitting normally removes it; a backup that a crash
    or power cut left behind is offered at the next start: open it, delete
    it, or keep it for later.  Several OpenWP windows running at once leave
    each other's backups alone.
  * A copy on another drive: with a folder set (a USB stick, a network
    drive), every save also writes the document there under the same name,
    with its own previous versions.  If the folder is not there (the stick is
    not plugged in) the document is still saved and you are told, in a
    message the first time and in the status bar after that; the folder is
    never created, since a missing one is usually a drive that is not
    connected.  Documents with the same name in different folders share one
    copy (the other's survives as a previous version).
  * File > Backup settings sets the minutes, the number of previous
    versions and the copy folder.  The format is unchanged otherwise: an older OpenWP opens the
    new files and ignores the record.
* **Editing controller** (`TEditor`): caret and selection addressed by
  paragraph and *slot* (every character and every code is one step), movement
  that hops over codes in the normal view and steps over each code in the
  codes view, typing (grouped for undo), delete and backspace, split and merge,
  bold/italic/underline/size/font/language/direction over a selection or at the
  caret, copy/cut/paste that keeps codes, direct replacement of a code,
  removal of redundant codes.
* **Undo/redo** as transactions of reversible commands, with caret and
  selection restored.  A randomized test undoes and redoes through hundreds of
  steps over several seeds and compares the document at every step.
* **Layout engine** (`TDocumentLayout`, no Lazarus dependency): wraps lines at
  spaces with trailing spaces hanging, splits words wider than a line, takes the
  font of each fragment from the effective formatting, runs the Unicode
  bidirectional algorithm per paragraph, reorders each line visually,
  right-aligns right-to-left paragraphs, and maps between text columns and
  points for the caret, clicks and selections.  Measurement goes through an
  abstract measurer, so it is tested with fixed widths.
* **Incremental layout**: one cache entry per paragraph, keyed by a stable
  paragraph ID and checked against the paragraph's revision, the formatting it
  starts in, the width and the document defaults.  Typing in a 5,000-paragraph
  document measures one paragraph in about 1 ms (a full layout takes about
  700 ms); 20,000 paragraphs update in about 4 ms.  A randomized test checks that
  the incremental result is identical to a fresh layout after every one of
  1,500 random edits, including undo, redo and page breaks.
* **Pagination**: lines are placed on pages of a fixed height, never split;
  paragraphs are divided with orphan and widow control (two lines minimum at the
  foot and head, short paragraphs kept together); the gap between paragraphs is
  dropped at the top of a page; a hard `[PAGE BREAK]` code (Ctrl+Enter) starts a
  new page.  Page placement is incremental too: after a page break the
  positions line up again, so an edit normally disturbs only its own page.
* **Paragraph formatting**: alignment (left, centre, right, justified, or
  "start", which follows the text direction), left and right indents, first-line
  and hanging indents, space before and after, line spacing, and the WordPerfect-style Tab Set code (below)
  with a default interval.  They are codes like bold: they show in Reveal Codes,
  can be edited or deleted there, and are undoable.  A code applies to the whole
  paragraph it is in and carries on to the following paragraphs until another
  changes it, so a new paragraph inherits the format.  The editor commands
  (Ctrl+L, E, R, J, M, the Paragraph and Tab Set dialogs) apply to the
  selected paragraphs and put a restoring code after them, so nothing else
  changes; merging paragraphs with Backspace or Delete keeps the first one's
  format and preserves what follows.
* **Sections and page setup**: a page setup code sets paper size, orientation
  and margins from its paragraph on; a change starts a new section on a new
  page, and each page is drawn with its own size.  The Page setup dialogs offer
  Letter, A4 and Legal in portrait or landscape with margins in inches, for the
  whole document or from the caret on; the file format stores any size.
* **GUI**: a multi-page view (US Letter sheets on a grey desk with 1 inch
  margins and page numbers, or wrap to the window) with formatted text, caret and selection that behave in wrapped and
  right-to-left text (arrow keys move on screen, Up/Down by visual line,
  Home/End by line, Page Up/Down) and zoom from 25% to 500% (Ctrl+mouse wheel,
  Ctrl+NumPad plus and minus, Ctrl+0 for actual size, also in the View menu);
  scroll bars beside and under the pages appear whenever the document is
  taller or wider than the window (Shift+mouse wheel or a sideways swipe
  scrolls sideways too); a
  Reveal Codes pane with coloured code chips; both edit
  the same document and update each other; double-click a chip to change a
  code; File, Edit, Format, View and Help menus (Help > About); a status bar with the page,
  the zoom, and where the
  formatting at the caret comes from.
* **Tab Set**: tabs are set the WordPerfect way, by dropping a `TAB SET` code
  into the text (Format > Tab Set..., or double-click the code in Reveal
  Codes), not with a ruler.  Positions are decimal inches from the left margin;
  each stop can be left (default), centre `C`, right `R` or decimal `D`, with an
  optional trailing `.` for a dot leader, and `every N` adds stops that repeat
  after the last one.  For example `0.5 1.5C 3R. 4.5D every 0.5` or just
  `every 0.5`; `default` clears the set.  Like every other code it applies
  from where it is, and a later Tab Set replaces it.  Centre, right and decimal
  stops align the text between that tab and the next one (or the end of the
  line); a decimal stop with no decimal point acts as a right stop.  If the
  text is too wide for its stop, it just starts at the tab.
* **OpenDocument text (.odt)**: File > Open reads `.odt` files (the result is an
  untitled document: Save writes `.owp`) and File > Export as ODT writes
  them; `bin/OdfConvert in.owp out.odt` (or the reverse) does the same from
  the command line.  Export writes complete styles for every paragraph, a master
  page per page setup, tab stops (repeating stops written out explicitly),
  right-to-left paragraphs, language/complex-script properties and pictures
  (stored once each, at the size they are drawn here); LibreOffice opens the
  result with the same pagination.  Import resolves the style
  hierarchy (including percent sizes and complex-script fonts), turns master-page
  changes into page setup codes and "break before" into page breaks, turns
  lists into `LIST` codes (see Bulleted and numbered lists), reads tables
  (see Tables), keeps pictures (see below), reads headers, footers, page
  numbers, footnotes and endnotes, and skips text frames and
  tracked changes.
  `tests/odf_lo_check.sh` checks both directions against LibreOffice when it is
  installed.
* **Labels and envelopes** (Labels menu): `#10 Envelope`, `OL100 mailing labels`
  (4" x 1.32", 14 per sheet), `OL25 return address labels` (1.75" x 0.5", 80 per
  sheet), `OL125 shipping labels` (4" x 2", 10 per sheet), `OL125 shipping
  labels, half sheet` (an OL125 sheet cut down the middle: 4.25" x 11", five
  labels, centred so either half fits), all from the OnlineLabels
  specifications, and `Custom label sheet...` (any grid you measure from the package).  As in WordPerfect,
  every label is a logical page: type the first label, press Ctrl+Enter
  (Labels > Next label) for the next one, and long text flows on by itself.
  Labels > Fill the sheet with this label copies the label the caret is in
  into every label after it on its sheet (a sheet of return addresses, say),
  one undo step; labels already typed after it move on to the next sheet.  The
  page view shows the physical sheet in gray with each label as a white cell, so
  white is where you can type; cells not yet used are drawn dimmed.  An
  envelope has two white areas, "Return address" and "Mailing address", on
  landscape 9.5" x 4.125" paper.  PDF export puts each sheet on its own PDF page
  at the real sheet size (labels at their exact positions, nothing drawn
  around them), and the form is saved in the .owp file.  `bin/MakeLabels`
  writes a sample sheet and envelope.
* **Headers, footers and footnotes** (Insert menu), the WordPerfect way: each is
  a code in the text ([Header A], [Header B], [Footer A], [Footer B],
  [Footnote]) that holds its own formatted text, edited in a window of its own
  (Insert > Header/Footer, Insert > Footnote or Ctrl+F7, Insert > Endnote,
  Insert > Edit note or Ctrl+Shift+F7, or a double click on the code in Reveal
  Codes; a footnote or endnote also opens with a double click on its number
  in the text or on its text at the foot of the page, or from the right-click
  menu there).  The window shows its text at the document's zoom (Ctrl and the
  mouse wheel, Ctrl+plus and Ctrl+minus change it, remembered separately for
  footnotes and endnotes; Ctrl+0 goes back to the document's), and has its own
  Reveal Codes (F11 or the Reveal Codes button).  A header or
  footer prints on every page, odd pages or even pages, from the page its code
  is on (when no text comes before it there) or from the next page, until
  another code for the same one replaces or discontinues it; it takes room in
  the text area, with 0.167" between it and the text.  The header/footer window
  has a Page number button that puts a [Page Number] code in.  Footnotes are
  numbered in document order; the number is raised in the text, and the note
  goes to the foot of the page its number is on, under a 2" separator line (a
  line whose note does not fit moves to the next page with it).  Insert >
  Footnote separator sets that line for the whole document: left, centred,
  right or margin to margin, its length and line style, the space above and
  below it, and the space between notes (kept in .owp files).  Endnotes
  ([Endnote]) are numbered i, ii, iii on their own and printed after the last
  line of the document, a blank line below it, carrying on to new pages that
  keep the last page's headers, footers and numbering.  Insert > Endnote
  placement puts in WordPerfect's [Endnote Placement] code: the endnotes so
  far are printed after its paragraph and the text goes on below them; it
  asks whether the endnotes after it are numbered from i again (double-click
  the code to change that).  File > Document settings sets how footnotes and
  endnotes are numbered (1, i, I, a or A; 1 and i unless changed), kept in
  .owp, Word and ODT files.  Deleting the number
  deletes the note.  Shown in page view and in the PDF, saved in .owp, carried
  to and from Word, ODT and WordPerfect 5.1, and read from WordPerfect 6+
  files.  LibreOffice puts the endnotes of an ODT or WordPerfect file on a
  page of their own (its usual endnote page); from Word it prints them right
  after the text, as OpenWP does.
* **Graphics** (Graphics > Insert graphic, Ctrl+G): PNG and JPEG are stored
  as they are, GIF and BMP are converted to PNG.  A picture is a [Graphic]
  code followed by one object character, so it is a single position that the
  caret, selection and deletion can reach.  By default it fits the width of
  the text area (the label less its inner margin) with the height in
  proportion; Graphics > Graphic width (or double-click the code in Reveal
  Codes) sets a width in inches.  A picture taller than the label is shrunk to
  the label's height, keeping its proportions.  Pictures are embedded in PDF
  exports and saved inside the .owp file.
* **Page-anchored graphics** (Graphics > Insert page graphic, Ctrl+Shift+G;
  or Graphics > Graphic properties, or double-click the code in Reveal Codes,
  and choose "Anchor to page"): the picture belongs to the page that holds
  its code (on a label sheet, to that label), takes no room in the text, and
  the text runs over it.  With width "fit" it is made as large as fits inside
  the page's text area (for a label, inside its inner margin, so a sheet that
  feeds slightly crooked still prints inside the label), keeping its
  proportions; or give a width in inches.  Its position is left / center /
  right and top / middle / bottom of that text area.  To put the same picture
  on every label, copy it (the code and its object character) and paste it
  after each page break.  Reveal Codes shows it as `GRAPHIC:name fit @page
  center middle`.  Not yet: an exact offset from the page edge, sending it
  behind or in front of the text.
* **Floating graphics** (Graphics > Graphic properties, "Float beside the
  text"): the picture stands against the left or right margin of the column,
  its top level with the first line of the paragraph that holds its code,
  and the text of that paragraph and the ones after it wraps down the other
  side, 1/8" away, until it is past the picture.  "fit" makes it 40 percent
  of the column wide; at most it takes three quarters.  Two on one side stack.
  A floating picture is never cut, and the lines beside it stay on its page:
  when the picture and the text wrapped beside it do not fit in what is left
  of the page (or column), its paragraph starts on the next one.  Block
  protect, widow and orphan control and balanced columns give way rather
  than move a line away from the picture beside it.  A table starts below
  it, a hard page or column break (even inside a paragraph) and a change of
  paper or columns end the wrapping, and in a table cell the picture stays
  in the line.  Reveal Codes shows `GRAPHIC:name 2" float left`.  Saved in .owp
  and drawn in the PDF.  Word (.docx) and ODT files carry it as a picture
  with square wrapping against that margin, both ways; a Word or ODT picture
  with text wrapping beside it opens as a floating picture on the side the
  text leaves free.  WordPerfect files leave pictures out.
* **PostNet barcodes** (Labels > Insert PostNet barcode, Ctrl+Shift+P): asks
  for a ZIP, ZIP+4 or ZIP+4 plus delivery point (5, 9 or 11 digits), already
  filled in from the selection or the ZIP at the end of the address above the
  caret.  It adds the check digit and the two frame bars and puts the barcode
  on a line of its own at the caret, drawn to the Postal Service's dimensions
  (22 bars per inch, 0.020" wide, 0.125" and 0.050" tall).  The barcode is a
  600+ dpi picture, so it prints the same from the PDF export, but it is not
  updated if you later edit the digits: delete it and insert it again.
* **Address font**: Liberation Sans (Regular, Bold, Italic, Bold Italic; a free
  Helvetica/Arial look-alike under the SIL Open Font License) is built into the
  program, so it is always there with nothing to install.  Use it with Labels >
  Use address font, or Format > Font family: `Liberation Sans`.  The editor
  registers it with the system's font library for its own process and the PDF
  export finds it by name; a copy is kept in the program's per-user
  configuration folder (`~/.config/OpenWP/fonts` on Linux).  Documents that name
  the old commercial `Postal Address` font (POSTAL.TTF) are shown and printed in
  Liberation Sans.  The license text is in `docs/LICENSE-LiberationSans.txt`.
* **Find and replace** (Edit > Find and replace, Ctrl+F; Ctrl+H; F3 and Shift+F3
  for the next and previous match): a window that stays open beside the
  document, with Match case and Whole word, Replace and Replace all.  Matching
  is by Unicode code point and the case folding is one-to-one, so positions
  never shift; "Whole word" uses the same letter, digit, punctuation and space
  classes as word movement.  A match lies inside one paragraph (you cannot
  search for a line break).  Replace all is one undo step.  A replacement takes
  the formatting in force where the match started; codes inside the match are
  removed with it.
* **Spelling** (Edit > Spelling, F7): a check you run when you choose to,
  not underlining as you type.  Without a selection it runs from the caret to
  the end of the document and then from the start back to the caret; with a
  selection it checks only the words the selection touches.  Each unknown
  word is selected in the document and shown in a window that stays open
  beside it (like Find and replace), with suggestions: Change, Change all (one
  undo step for all of them), Skip, Skip all (until the program closes) and
  Add to dictionary.  You can also click into the document and fix a word by
  hand; the next button carries on from where you typed.  A change replaces
  only the letters that differ, so a code inside a word (`re[Bold On]cieve`)
  stays put unless it sits in the part that changes; every change can be
  undone.  Codes never split a word, a soft hyphen inside one is ignored,
  hyphens and hard hyphens split it, and words with digits, single letters,
  e-mail and web addresses are not checked, nor (by default; a box in the
  window) words in capitals.  Typographic apostrophes (don’t) are checked
  like plain ones and kept in the suggestions.  After the body come the
  headers, footers and footnotes, in document order (with a selection, those
  whose code lies inside it); the window says where the word is ("In Footnote
  2:") and the document shows the footnote's number selected, or the caret at
  the header's code.  A change there is written into the header or note at
  once and is one undo step of its own; Change all also reaches every
  header, footer and footnote.  If a note is changed meanwhile (undo, or
  edited by hand), its check starts again from its beginning.  Codes nested
  inside a header or note are not looked into.  The dictionaries are Hunspell's
  (`NAME.aff` + `NAME.dic`), looked for in a `dict` folder next to the
  program, a `dict` folder in the settings folder and, on Linux,
  `/usr/share/hunspell` and the myspell folders; the window lists every one
  found and the choice is remembered.  The Hunspell library is loaded only
  when the command is first used (nothing is loaded at start-up, and the
  rest of the program does not need it): on Linux the system's
  `libhunspell-1.7.so.0` (package `libhunspell-1.7-0`, with e.g.
  `hunspell-en-us`), on Windows `libhunspell.dll` next to `OpenWP.exe`.  Your
  own words are kept one per line in `words.txt` in the settings folder
  (plain UTF-8; edit it with any text editor).  Nothing leaves the computer.
  For a Windows build, copy `windows/<target>/libhunspell.dll` and the
  `windows/dict` folder next to the `.exe` (`windows/stage.sh` does it for
  the lazbuild output); `windows/build_hunspell_dll.sh` rebuilds the DLL from
  the Hunspell source with mingw-w64.  See `docs/LICENSE-Hunspell.txt` and
  `docs/LICENSE-en_US-dictionary.txt`.
* **Adding a spelling dictionary** for another language (Brazilian
  Portuguese here; any other works the same way):
  1. Get the two Hunspell files, `pt_BR.aff` and `pt_BR.dic`.  On Linux,
     install the distribution's package instead and skip step 2:
     `sudo apt install hunspell-pt-br` (Debian, Ubuntu), `sudo dnf install
     hunspell-pt` (Fedora); OpenWP finds `/usr/share/hunspell` by itself.
     Elsewhere, take them from LibreOffice's dictionaries,
     <https://github.com/LibreOffice/dictionaries> (folder `pt_BR`; open each
     file and use "Download raw file").  A LibreOffice extension (`.oxt`)
     or a Firefox dictionary (`.xpi`) is a zip file with the same two files
     inside.  Both files must have the same name, and the name is what the
     Spelling window lists.
  2. Put them in a folder called `dict` in OpenWP's settings folder:
     `~/.config/OpenWP/dict` on Linux, `%LOCALAPPDATA%\OpenWP\dict` on
     Windows (type that into Explorer's address bar), `OpenWP-data/dict`
     next to the program in portable mode.  Create the `dict` folder if it
     is not there.  A `dict` folder next to the program works too, where you
     may write there.
  3. Open Edit > Spelling and choose the dictionary in its language box.
     OpenWP remembers the choice.  The dictionaries are looked for each time
     a check starts, so no restart is needed.

  Until you choose one, OpenWP picks the dictionary that matches the
  language for new documents (`[Document] Language`, by default the
  computer's region), then `en_US`.  One dictionary is used for the whole
  check: a passage marked with Format > Language is still checked with the
  dictionary chosen in the Spelling window.  Words you add go into the one
  personal list, `words.txt`, whatever the dictionary.
* **Words**: Ctrl+Left and Ctrl+Right move by word (by visual direction in
  right-to-left text), Ctrl+Backspace and Ctrl+Delete delete a word, double click
  selects a word, triple click a paragraph.  Words are runs of letters, marks,
  digits and the underscore; punctuation runs count as words of their own.
* **Paragraphs**: Ctrl+Up goes to the start of the paragraph, or of the one
  before when already there; Ctrl+Down to the start of the next.  With Shift
  they select whole paragraphs.
* **Print** (File > Print, Ctrl+P): exports the PDF and sends it to the system
  print command (`lp` or `lpr` with exact scaling, so labels and envelopes keep
  their position; the Windows shell "printto"/"print" action on Windows).  The
  dialog lists the printers the system knows (`lpstat` on Linux and macOS, the
  registry on Windows) with "System default" first, and asks for the number of
  copies; the last printer and copies are remembered.  Every queue is listed,
  so a "print to PDF" queue (CUPS-PDF on Linux, Microsoft Print to PDF on
  Windows) gives a second way to make a PDF file, where that queue is
  installed.  When no print command exists the PDF is opened in the viewer
  instead.  If CUPS reports that a queue cannot take PDF files ("Unsupported
  document-format"), the PDF is converted to PostScript with `pdftops`,
  `pdftocairo` or `gs` and printed again; without any of them the error says
  what to install (`cups-filters`, `poppler-utils` or ghostscript).  Tested with stand-in `lp` and `lpstat` programs only: it has not
  been tried on a physical printer, and the Windows branch has never been
  compiled.
* **Font** (Format > Font, F9): the family and the size in one dialog.  The
  family list shows every installed font name drawn in that font; typing in the
  box above it jumps to the first name that starts with what you typed, and a
  click copies the name into the box.  A name that is not installed can still
  be typed, since a document may use a font this computer lacks.  The size is a
  drop-down with common point sizes (6 to 96pt) and percentages (50% to 300% of
  the surrounding size) that you can also type into: `10.5`, `10.25pt` or
  `150%`.  A line at the bottom previews the choice.  Only what you changed is
  applied (no needless code), and both changes are one undo step.  Sizes are
  kept and written to the PDF in hundredths of a point (10.25pt stays 10.25pt).
  That needed a modified copy of the Free Pascal PDF unit, `src/core/owpdf.pas`
  (see `docs/LICENSE-OwPdf.txt`), because the original takes whole points only.
* **First line indent** (Format > First line indent), after WordPerfect's
  First Line Indent code: one code at the start of a paragraph that indents the
  first line of that paragraph and of every paragraph after it, until another
  indent code.  The amount is in inches by default (`0.5`, `0.5"`) or with a
  unit (`36pt`, `1.27cm`, `12.7mm`); 0 removes it, and a negative amount hangs
  the first line out to the left (limited by the left indent).  Untick "Every
  paragraph from here on" to indent only the paragraph or selection.  Left and
  right indents are kept.  In Reveal Codes it is the indent code,
  `INDENT:L0 R0 F36` (left, right and first-line indent in points).  Because
  OpenWP keeps the three indents in one code, a later indent code that merely
  repeats the old first-line value (such as the one that ends a block set with
  Indent more) is brought along, while one with a first-line value of its own is
  left alone.  Setting the indent again replaces the code instead of adding
  another, and the whole change is one undo step.
* **Bulleted and numbered lists** (Lists > Bulleted list, Ctrl+Shift+L;
  Numbered list, Ctrl+Shift+N): a `LIST` code, like the other paragraph codes,
  makes its paragraph and the ones after it list items until another list code.
  The bullet or number is not text: the layout draws it in front of each item,
  so numbers follow the items as they are added, moved or deleted.  Up to nine
  levels; each level indents the text by 0.5" and the marker hangs 0.25" before
  it.  Bullets are a dot, a ring and a square.  A numbered item counts up the
  number of its level and starts the levels under it again; a paragraph that is
  no list item ends the list, so the next list starts at 1.
  **Outline styles** (Lists > Outline style...), after WordPerfect's:
  Paragraph `1. a. i. (1) (a) (i) 1) a) i)` (the default), Outline
  `I. A. 1. a. (1) (a) i) a) 1)` and Legal `1 1.1 1.1.1 ...` (Legal numbers
  start at the level's position rather than 0.25" in, since they are wider; a
  number wider than its room pushes the first line along).  The style is
  changed for the whole list the cursor is in, as one undo step, and new
  numbered items take the style in force.  **Body text** (Lists > Body text in
  a list or outline, Ctrl+Shift+B, toggles) is a paragraph inside a list
  without a number: it is indented like the text of its level (Tab and
  Shift+Tab change that too), keeps its first-line indent, and the numbering
  carries on after it.  Enter after body text starts more body text, and
  Enter and Backspace in it work as in ordinary paragraphs.  Lists > Start numbering at...
  makes an item any number (the following ones count on from it).  Applied to a
  selection, the command makes every paragraph an item (keeping each level),
  or, when they all are items of that kind already, ends the list for them;
  the paragraphs after the selection keep what they had.  In an item, Tab at
  the start of the text moves it a level in and Shift+Tab a level out (also in
  the Lists menu, and for a selection of several paragraphs); Enter in an
  empty item moves it out a level or ends the list; Backspace at the start of
  an item removes its bullet or number first.  In Reveal Codes the code reads
  `LIST:BULLET 1`, `LIST:NUMBER 2 LEGAL START 5`, `LIST:BODY 2` or `LIST:NONE`;
  double-click it to change it.  Saved in .owp.  Word and ODT export write
  real lists: each level in OpenWP's format (1. a. i. ..., I. A. 1. ...,
  1.1.1, the bullets) at OpenWP's indents, so the numbering goes on working
  when the file is edited there; restarts, a list that starts again after
  other paragraphs, and numbers carried on past a table or a change of
  columns come out as OpenWP shows them (checked against LibreOffice, and
  read back the same by OpenWP).  Body text is an ordinary paragraph
  indented to its level in Word files and a further unnumbered paragraph of
  the list in ODT files.  In headers, footers and notes, and in WordPerfect
  export, the marker is written as text followed by a tab, with a hanging
  indent (WordPerfect: the margin at the marker, since WordPerfect 5.1
  output has no first-line indent); plain text export puts the marker in
  front of the line.  Importing an ODT or Word file turns its lists into
  `LIST` codes: bulleted or numbered, the level from the nesting, and the
  nearest outline style (Legal when a level shows the numbers above it, such
  as 1.1; Outline when the first level is I.; Paragraph otherwise).  The
  numbers stay as they were: where OpenWP would count differently (the file
  restarted a list, or carried on after other paragraphs) the code gets a
  `START` number.  The file's own number formats and bullet characters are
  not kept, since OpenWP draws each level its own way; an item's later
  paragraphs, and the part after a line break, become body text.  Paragraph
  numbers in WordPerfect files still come in as text.
* **Page numbering** (Page menu), after WordPerfect's codes:
  * Page numbering... puts `[PAGE NUMBERING: BOTTOM CENTER, ARABIC]`: the
    number printed in the top or bottom margin, left, centre, right or on
    the outside corner (right on odd pages, left on even), as 1 2 3, i ii
    iii, I II III, a b c or A B C; "None" stops it.  For the whole document
    the code goes at the very start (replacing one already there), or from
    the page at the cursor.
  * New page number... puts `[NEW PAGE NUMBER: 5]`: that page is 5 and the
    count goes on from there (a preface in roman, then chapter 1 on page 1).
  * Suppress (this page)... puts a WordPerfect-style suppress code: ticked
    in its dialog are header A, header B, footer A, footer B and the page
    number, and what is ticked is not printed on that page (it still
    counts, and the room of a header or footer goes to the text), for a
    title page or a page with a full-page table.  The code reads
    `[SUPPRESS PAGE NUMBER]`, `[SUPPRESS: HEADER A, FOOTER A]` or
    `[SUPPRESS: ALL]`.  Word and ODT export write a suppressed first page
    of a section as Word's title page (`w:titlePg`) and ODF 1.3's
    first-page header and footer; their import turns an empty first-page
    header or footer back into the code.  WordPerfect 5.1 files carry it
    both ways, and it is read from WordPerfect 6 files; LibreOffice reads a
    written one right when the page ends in a hard page break (otherwise it
    hides the header up to the next one, since OpenWP writes no soft page
    breaks).
  Each takes effect on the page whose first line holds it, otherwise from the
  next page, like header codes.  A `[PAGE NUMBER]` code in a header or footer
  shows the same number, in the same style.  Double-click a code in Reveal
  Codes to change it.  Shown on the page, printed, in the PDF and saved in
  .owp.  Word and ODT export carry headers, footers and page numbering
  (sections / master pages starting where OpenWP's pages do, PAGE fields,
  roman numbers, restarts, odd/even pages); WordPerfect 5.1 export carries
  headers, footers, footnotes and suppress codes but not page numbering.
  Footnotes go to Word and ODT too.  Pictures inside headers, footers and
  footnotes are not exported.
* **Block Protect** (Page > Block Protect), after WordPerfect: puts
  `[BLOCK PROTECT ON]` ... `[BLOCK PROTECT OFF]` around the selection (or the
  caret's paragraph), and the lines from the one with ON to the one with OFF
  are kept on one page: if they do not fit in what is left of a page, they
  start the next.  A block may span paragraphs, so to keep a heading with
  its text, select from the heading into the first line of the paragraph
  after it.  A block taller than a page flows on as usual.  The codes can be
  moved or deleted in Reveal Codes like any other.  Saved in .owp; Word and
  ODT get "keep lines together" for the paragraphs touched and "keep with
  next" where the block goes on into the next paragraph (their nearest
  equivalent); WordPerfect export leaves it out.
* **Columns** (Page > Columns...), WordPerfect's newspaper columns: puts
  `[COL DEF:2, 0.5in]` (the number of columns, the space between them, and
  `BALANCED` when asked).  Text runs down one column, then the next, then
  onto the next page.  Columns start below the text before them, and
  `[COL DEF:OFF]` (1 column) ends them: the text after goes on below the
  longest column.  Balanced columns are evened out where they end, as in a
  newsletter.  With a selection the columns are for those paragraphs only;
  otherwise from the cursor's paragraph on.  Insert > Column break
  (Ctrl+Shift+Enter) puts `[COLUMN BREAK]`: the text after it starts at the
  top of the next column (outside columns it acts as a page break).
  Ctrl+Enter is always a page break.  Headers, footers and footnotes keep
  the full page width.  Draft view has no pages, so it shows the column-width
  lines one after another.  Double-click the code in Reveal Codes to change
  it.  Saved in .owp; written to ODT as sections with columns (balanced or
  not) and to Word as continuous sections with columns (Word evens out the
  columns of a section that ends on the same page by itself, so unbalanced
  columns there come out balanced), with column breaks, and read back from
  both.  WordPerfect 6 files bring their newspaper and balanced newspaper
  columns and column breaks in; parallel columns come in as plain
  paragraphs.  WordPerfect 5.1 export leaves columns out.
* **Horizontal lines**, after WordPerfect's Graphics lines: Insert >
  Horizontal line (Ctrl+F11) puts `[HORIZONTAL LINE]` at the cursor and
  starts a new paragraph, as a page break does.  The code draws a line
  under its paragraph, from the left indent to the right one: margin to
  margin unless the paragraph is indented, and as wide as the column or
  table cell it is in.  In a paragraph with no text the line runs through
  the middle of the empty line, so pressing Enter and then Ctrl+F11 gives a
  line on its own; after text it goes half a line below it, under a
  heading for instance.  Insert > Custom line opens the Horizontal Line
  dialog first, and a double click on the code opens it to change the
  line:
  * **Position**: full (between the indents), left, right or centred
    (with a length), or set a distance from the left edge of the page, as
    WordPerfect measures it.
  * **Line style**: single (0.9pt, WordPerfect's 0.013"), double, dashed,
    dotted, thick (3pt), extra thick (6pt), thick and thin, thin and thick;
    a **thickness** set for the line replaces the style's own.
  * **Space above and below**: when set, the line takes just that room
    (with its thickness), under the text or in place of the empty line;
    left empty, the automatic room above.

  The code's label in Reveal Codes lists what differs from a plain line:
  `[HORIZONTAL LINE: CENTRED, 216pt LONG, DOUBLE]`.  Delete the code to
  remove the line.  WordPerfect 6 files bring their horizontal graphics
  lines in, with position, length, thickness and spacing (a line set at a
  place down the page comes in where its code is; vertical lines are left
  out).  Word and OpenDocument files get a bottom border on the paragraph
  with the line's style and thickness, read back as the code; a border
  runs between the paragraph's indents, so a shorter or placed line comes
  out full width there.  WordPerfect 5.1 export and plain text leave lines
  out.
* **Line height**, after WordPerfect's Line Height: Fixed: Format >
  Paragraph's "Line height" puts `[LINE HEIGHT:12pt]`, and every line of
  the paragraph (and the ones after, until another code) is that tall
  whatever its fonts; 0 gives `[LINE HEIGHT:AUTO]`, where the fonts decide
  again.  Line spacing multiplies it, so 12 points double spaced is exactly
  24.  Text taller than the height reaches into the line above, as in
  WordPerfect.  Double-click the code to change it.  Word export writes it
  as "exactly" line spacing (the height times the spacing) and OpenDocument
  export as a line height in points; both are read back as the code, single
  spaced.  WordPerfect files neither bring it in nor get it.
* **Pleading paper**, after WordPerfect's pleading paper: Page > Pleading
  paper puts `[PLEADING:28 LINES, 24pt]`.  From its page on (the page whose
  first line holds it, otherwise the next, as page numbering codes do)
  every page gets the numbers 1 to 28 down the left margin, 24 points
  apart from the top of the text area, a double line down the whole page
  just left of the text and a single line just right of it.  Each number
  sits on the baseline a line of the document's font has at that spacing,
  so text set on the grid lines up with it: the dialog's "Set the text on
  the numbered lines" adds `[SPACING:B0 A0 L2]` and `[LINE HEIGHT:12pt]`
  after the code (half the spacing, double spaced), and a quotation set
  single spaced falls on the half lines between the numbers, as on paper.
  The number of lines (1 to 200) and the points between them can be
  changed; numbers that would pass the foot of the text area are left out
  (27 fit 24 points apart with 1-inch top and bottom margins; courts' 28
  need a bottom margin of about two thirds of an inch).  A header pushes
  the text down but not the numbers.  Turning it off in the dialog puts
  `[PLEADING:OFF]`.  Double-click the code to change it.  Shown on the page,
  printed, in the PDF and saved in .owp; Word, OpenDocument, WordPerfect
  and plain text export leave it out.
* **Tables** (Table menu; Table > Create table, F12), after WordPerfect's
  table codes.  The cells are ordinary paragraphs, so typing, formatting,
  find, spelling and undo work in them as anywhere else; codes at the start
  of a paragraph say where a cell begins: `[TBL DEF:3.25in 3.25in]` (the
  column widths, and `LINES NONE` or `LINES R B` when the cells' lines are
  not all four sides) starts a table, `[ROW]` a row, `[CELL]` the next cell
  (`[CELL:LINES R B]` when that cell has lines of its own), and `[TBL OFF]`
  at the start of the text after the table ends it.  A paragraph with none
  of them goes on in the cell before it, so Enter in a cell adds a paragraph
  to that cell.  Tab and Shift+Tab move to the next and previous cell (Tab
  in the last cell adds a row; Ctrl+Tab types a tab in a cell); Up and Down
  move to the row above or below.  Backspace at the start of a cell, and
  Delete at the end of the paragraph before one, do nothing, so a cell
  cannot be joined to its neighbour by accident; delete the codes in Reveal
  Codes to do that on purpose.  The Table menu inserts rows above or below,
  columns left or right (the column the cursor is in gives the new one half
  its width), deletes rows, columns or the whole table, and sets the column
  widths and the lines around every cell (Column widths and lines) or one
  cell (Cell lines): "all", "none" or sides such as "R B", which is how a
  pleading caption gets its line down the middle and under the party names.
  Table > Join cells joins cells side by side in one row (the selected
  ones, or the cursor's cell and the one to its right) into one cell over
  their columns: its code becomes `[CELL:SPAN 2]`, the text of the others
  goes on in it, and a row with a title across the table needs only one
  cell.  Split joined cell gives the columns back as empty cells.  Inserting
  a column inside a joined cell widens it, and deleting one of its columns
  narrows it.  Joined cells go to and come back from .owp, ODT
  (`number-columns-spanned`), Word (`gridSpan`) and WordPerfect 5.1, and
  come in from WordPerfect 6.
  Double-click `[TBL DEF]` or `[CELL]` in Reveal Codes to change it.  A row
  is as tall as its tallest cell and is kept whole: a row that does not fit
  starts on the next page (only a row taller than a page is split).  Page
  and column breaks inside a cell do nothing.  Saved in .owp; written to
  ODT and Word as real tables (column widths, cell lines, padding) and read
  back from both, including tables made by LibreOffice and Word (borders
  from the table, its style or the cell; a cell spanning columns comes in
  as that cell plus empty cells with no line between them).  WordPerfect 6
  files bring their tables in: column widths, rows, cells, each cell's
  lines and justification, and indents measured within the cell.
  WordPerfect 5.1 files carry tables both ways (column widths, rows,
  cells), but not cell lines: libwpd, the format reference, gives every
  WordPerfect 5 cell all four lines, so a written table has all lines and
  a read one too.  Headers, footers and footnotes can hold tables too (the
  Table button in their window): they are drawn, printed and written to
  ODT and Word (a footnote's table goes in a frame in the ODT, as
  LibreOffice writes it, since LibreOffice holds no table directly in a
  footnote), and WordPerfect 6 files bring theirs in.  Not yet: cells
  joined down across rows, repeated header rows, shading and cell vertical
  alignment.
* **Superscript** (Format > Superscript, Ctrl+Shift+=): a code pair like
  bold, `[SUPERSCRIPT ON]` ... `[SUPERSCRIPT OFF]`; the text is set at 60%
  of the size in force and raised, without making the line taller for an
  ordinary superscript.  A list's bullet or number is never raised.  Saved
  in .owp; written to Word as superscript, to ODT as "super 58%", to
  WordPerfect 5.1 as its Superscript attribute, and read back from those and
  from WordPerfect 6 files (subscript in imported files is not kept).
* **Hard space, hard and soft hyphens** (Insert menu): a hard space
  (Ctrl+Space) and a hard hyphen (Ctrl+Shift+minus) look like a space and a
  hyphen but never let the line break there ("Mr. Smith", "No. 24-1234"); an
  ordinary hyphen between letters now may.  A soft hyphen (Insert > Soft
  hyphen) is invisible unless the word divides there at the end of a line,
  when a hyphen shows.  In Reveal Codes they appear as [HSpace], [Hard
  Hyphen] and [Soft Hyphen].  Find matches a hard space with a space and a
  hard hyphen with a hyphen.  Saved in .owp; written to Word as its own
  no-break and optional hyphens, to ODT as the Unicode characters, to
  WordPerfect 5.1 as [HSpace], the hyphen character (which does not break;
  an ordinary hyphen goes out as the [-] code, which does) and the soft
  hyphen; plain text gets an ordinary hyphen and no soft hyphens.  They are
  read back from all of these, and from WordPerfect 6 files.
* **Date** (Insert > Date, Ctrl+D): today's date typed as text, by default
  "November 29, 2026"; the format is `DateFormat` in the `[Insert]` section
  of OpenWP.ini (FormatDateTime's letters: `yyyy-mm-dd`, `d mmmm yyyy`).
* **Document information** (File > Document information): words,
  characters with and without spaces, paragraphs and pages; footnotes and
  their words separately; and the words and characters of the selection.  A
  word is a run between spaces with a letter or digit in it ("well-known"
  is one, a lone dash none).  It also says when the document is marked as a
  legal filing.
* **Document settings** (File > Document settings): the document's title
  (saved with it, and written to PDF, ODT and Word files) and **Legal
  filing**.  A legal filing turns Make It Fit off: some courts fix not only
  double spacing but the font, the font size, the margins and even the word
  count, so a page limit is not something to meet by shrinking the text.  The
  setting is saved in the `.owp` file only; other formats have no place for
  it.  Changing either is one undo step.
* **Make It Fit** (Page > Make It Fit), after WordPerfect: you say how many
  pages the document should take and which of four things may be adjusted (font
  size, line spacing, left and right margins, top and bottom margins).  It
  finds the smallest change that gets there, measuring with the same layout the
  PDF uses, so the page count it reports is the printed one.  Limits: font size
  down to 70%, line spacing not below 0.9, margins not below half an inch
  (unless they already were).  Sizes, line spacings and margins already set in
  the text are scaled too (relative sizes such as 150% follow the base size);
  pictures, paragraph spacing and indents are left alone.  The whole change is
  one undo step.  When the document is shorter than the pages you ask for, it
  stays as it is unless you tick "Enlarge the text when the document is too
  short", which grows the text (up to 130%) to fill them.  Not available for
  labels and envelopes, or for a document marked as a legal filing (File >
  Document settings); the menu says why before the dialog opens.
* **Icon**: an original design (a page with a folded corner and three inline
  codes in the Reveal Codes colours), free of third-party licenses.  The
  artwork is `assets/OpenWP.svg`; `assets/make_icon.sh` renders `OpenWP.png` and
  a multi-size `OpenWP.ico` and regenerates `gui/appicon.pas`, which embeds the
  icon so the program needs no icon file at run time (window, taskbar).  For
  the icon of the Windows `.exe` itself in Explorer, load `assets/OpenWP.ico`
  once in Lazarus: Project > Project Options > Application > Load Icon.
* **Desktop shortcut**: at start-up, when OpenWP finds no shortcut for itself,
  it offers to make one (Yes is the default; No is remembered as
  `[Shortcut] Offer=0` and it does not ask again).  File > Create desktop
  shortcut makes or remakes one at any time.  A shortcut whose program has
  been moved or deleted counts as missing.  The icon comes from the program
  itself, so nothing extra has to be shipped.
  - Linux: `openwp.desktop` in `~/.local/share/applications` (the
    applications menu) and on the desktop (the folder named in
    `~/.config/user-dirs.dirs`), made executable and, where `gio` exists,
    marked trusted so GNOME will start it; the icon goes to
    `~/.local/share/icons/hicolor/256x256/apps/openwp.png`.  An entry already
    installed for every user (e.g. `/usr/share/applications`) counts.  The
    entry also makes `.owp` files open in OpenWP: it claims the type
    `application/x-openwp`, which `~/.local/share/mime/packages/openwp.xml`
    defines (files named `*.owp`, a kind of ZIP file), and runs
    `update-mime-database` and `update-desktop-database` where they are
    installed.  A shortcut made by an earlier version does not do this;
    File > Create desktop shortcut > Make it again brings it up to date.
  - Windows: `OpenWP.lnk` on the desktop, with the icon copied to
    `%LOCALAPPDATA%\OpenWP\OpenWP.ico`.  A shortcut already on the desktop
    every user shares (where the installer puts its own when it installs
    for everyone) counts, and so does one renamed by the user, as long as
    it starts this `OpenWP.exe`.
  - The Windows build under Wine: a Linux entry `OpenWP-Wine.desktop`
    ("OpenWP (Wine)") in the same places as on Linux, which starts this
    `OpenWP.exe` with `env WINEPREFIX=... wine`, so it sits beside the Linux
    build's own shortcut.  A file opened from it arrives as a Linux path and
    is turned into its Wine name (`Z:\...`).  It does not claim `.owp`
    files, which would take them from a Linux build of OpenWP.
  - Portable mode never offers one, since it must leave nothing behind; the
    menu command still works.
* **The same document in two windows**: each running copy of OpenWP notes
  which document it has open (a small file per process in a folder in the
  user's temporary folder, `OpenWP-open`; a note left by a crash is ignored
  once its process has gone).  Opening a document another window already
  has opens it **read-only**: grey paper, `READ-ONLY` at the start of the
  status bar and "(read-only)" in the title.  It can be read, searched,
  copied and printed; every change is refused (the first refusal explains
  why, later ones beep), and Save becomes Save As, which makes an editable
  copy under another name.  Saving over a document open in another window
  is refused too.  This is also a way to look at a document while being
  sure not to change it: open it a second time and work in the grey window.
* **Larger text**: menus, dialogs and the status bar use the fonts the
  desktop reports, read when OpenWP starts (restart it after changing
  Windows' Accessibility > Text size or GNOME's Large Text).  The few
  fixed sizes OpenWP sets itself (the Reveal Codes pane, notes in dialogs,
  label names on a sheet, the Font dialog's list) are scaled on Windows by
  how much larger than normal the message font is; on Linux they follow
  the font resolution, which Large Text raises.
* **Screen fonts** (View > Screen fonts): the font, size and boldness of
  the two things in the window that are the program's own text, the Reveal
  Codes pane and the status bar, for comfort over long hours.  Each row
  previews its choice in that font, with Change... (the Font dialog; a size
  of 6 to 48 points, or a percentage of the default), Bold and Default.
  Changes apply at once and are kept in the `[ScreenFonts]` section of
  `OpenWP.ini` (`RevealCodesFont`, `RevealCodesSize`, `RevealCodesBold`,
  `StatusBarFont`, `StatusBarSize`, `StatusBarBold`; an empty name or a size
  of 0 is the default).  A chosen size is used as is; the defaults still
  grow with the desktop's text size.  The status bar is drawn by OpenWP
  itself (the `statusline` unit), since Windows' own ignores a chosen font;
  its height follows the font.  Menus are left to the system: drawing them
  ourselves would mean redoing the whole menu look on Windows and is not
  possible with GTK menus on Linux.
* **Settings** (`OpenWP.ini`): remembers the window position and size (and
  whether it was maximized), the zoom, whether Reveal Codes is shown and how
  tall it is, page view, the last folder used in the open and save dialogs, and
  the last printer and copies, and the Font dialog's position and size (the
  dialog can be resized, e.g. made wider, and the font names in its list are drawn larger the larger the dialog is) with the font and size last chosen in
  it (used as the starting values where the text at the cursor has none).  The
  file is in the per-user configuration folder
  (`~/.config/OpenWP/` on Linux, `%LOCALAPPDATA%\OpenWP\` on Windows); if an
  `OpenWP.ini` already exists next to the program, that one is used instead
  ("portable mode", e.g. from a USB stick: create an empty `OpenWP.ini` there
  to turn it on; run from the AppImage, "next to the program" means next to
  the `.AppImage` file).  A portable copy keeps everything else it writes (the
  unpacked built-in fonts) in an `OpenWP-data` folder next to the program, so
  nothing is left on the computer, and remembers a folder on its own drive
  relative to the program's folder, so it is still found when the stick gets
  another drive letter or mount point (and on Windows and Linux alike).  It is plain UTF-8 text and may be
  edited by hand; a missing or damaged file just gives the defaults, and a
  window saved on a monitor that is no longer connected is moved back onto the
  screen.  Window sizes are stored in 96-dpi pixels so that they do not grow at
  every start on a high-resolution screen.  **Help > Open settings folder**
  opens the folder in the file manager (with `OpenWP.ini` selected, on
  Windows); for a Microsoft Store install that is the private copy Windows
  keeps in `%LOCALAPPDATA%\Packages\<package>\LocalCache\Local\OpenWP\`,
  which is where a Store app's AppData files really are.
* **Languages of the program**: the menus, dialogs and messages come in
  Spanish, French, German, Dutch, Italian, Polish, Brazilian Portuguese,
  Russian, Ukrainian, Hebrew and Korean as well as English.  These first translations were made by machine
  and want a native speaker's review.  **View > Program language** chooses
  one: "Same as the computer", English, or any language there is a file for,
  each listed in its own language and in alphabetical order (in a translated
  program the menu item also says "(Language)" in English, as a way back).  It
  sets `Language` in the `[Interface]` section of OpenWP.ini, which can also
  be edited directly: `auto` (the default) follows the computer (on Linux the
  `LANGUAGE` list, then `LC_ALL`, `LC_MESSAGES` and `LANG`; on Windows the
  user's locale), a tag such as `de` or `pt-BR` picks one, and `en` keeps
  English.  A change takes effect at once, from the menu or from Help > Edit
  settings file: the menus are rebuilt in the new language and every
  dialog opens in it (an open Find window is rebuilt, keeping its text; a
  spelling check in progress ends).  The translations are
  gettext files in a `languages` folder: the one in the settings folder is
  looked in first (so a translator can try a file there), then the one next to
  the program, then (on Linux) `../share/openwp/languages` from the program's
  folder, where an installed copy keeps them.  `pt-BR` looks for `openwp.pt_BR.po`, then `openwp.pt.po`; a
  language without a file is skipped for the next one in the list, and English
  ends the search.  The LCL's own texts (the buttons of message boxes) come
  from `lclstrconsts.xx.po` in the same folder.  A translated string is used
  only when its entry is for the English the program has now and takes the
  same `%` arguments, so a file from another version, or with a mistake in it,
  can never break a message; everything else stays English.  The welcome text
  in a right-to-left language is right to left.
  To translate: `python3 tools/make_pot.py <unit output folder>` (default
  `build/`, where the compiler leaves `uistrings.rsj` and `corestrings.rsj`)
  writes `languages/openwp.pot`; start a language from it (`msginit`, Poedit)
  and keep one up to date with
  `msgmerge --update --backup=none languages/openwp.xx.po languages/openwp.pot`.
  Keep the words people type in English (they are listed at the top of
  `gui/uistrings.pas`), one `&` per menu item with no letter used twice in a
  menu, and every `%s`/`%d` (give `%0:s`, `%1:s` to reorder them: Format
  counts from 0).  The `lclstrconsts` files are copied unchanged from
  Lazarus's `lcl/languages`; copy them again when Lazarus is updated.  The
  AppImage and `windows/stage.sh` put the `languages` folder next to the
  program.
* **Plain text** (.txt): File > Open reads UTF-8 (with or without a byte order
  mark), UTF-16 and, when a file is not valid UTF-8, Windows-1252; each line
  becomes a paragraph.  File > Export as plain text writes UTF-8, one line per
  paragraph (formatting, page breaks and pictures are not written).
* **Word (.docx)**: File > Open reads Word files (`bin/OdfConvert in.docx
  out.odt` does it from the command line).  It resolves document defaults,
  the default style, "based on" chains, character styles, the theme font,
  numbering (as `LIST` codes, see Bulleted and numbered lists) and the
  page size and margins of every section; it keeps bold, italic, underline,
  font, size, language, alignment, indents, spacing, tab stops, text direction
  and page breaks.  Tables come in as tables (see Tables); a
  line break starts a new paragraph; pictures are kept (see below); headers,
  footers, page numbers and footnotes come in (see below); text boxes,
  shapes, comments and deleted text are left out; exact and "at least" line
  heights become single spacing; a continuous section break starts a new page.
  In a right-to-left paragraph Word's "left" indent is the one on the right.
  `tests/docx_lo_check.sh` checks the result against LibreOffice's own reading.
  File > Export as Word (.docx) (or `bin/OdfConvert in.owp out.docx`) writes
  Word files: complete paragraph properties on every paragraph (alignment,
  indents, spacing, line spacing, tab stops, direction, widow and orphan
  control), run formatting, document defaults, a section per page setup, page
  breaks and pictures (stored once each, inline or aligned on the page behind
  the text, at the size they are drawn here).  Sizes are rounded to the half
  point, the finest Word stores; headers, footers and page numbers go into
  sections (see Page numbering), and footnotes into word/footnotes.xml,
  numbered by Word.  `tests/docx_export_lo_check.sh` checks that LibreOffice
  renders the result like our .odt.
* **Pictures in imported files** (.odt and .docx): PNG and JPEG are kept as
  they are; BMP, GIF and TIFF are converted to PNG (a GIF or TIFF keeps its
  first frame); SVG, EMF and WMF cannot be shown and are left out (when a frame
  also carries a PNG or JPEG copy, as LibreOffice and Word often write, that
  copy is used).  A picture in the line stays in the line at its width; one
  with text wrapped beside it becomes a floating picture (see Floating
  graphics); one behind the text, with text running through it or (in .odt)
  anchored to the page is placed on the page at the nearest of
  left/centre/right and top/middle/bottom.  Exact offsets are not kept; an
  .odt frame anchored to the page goes to the next paragraph (the page it
  names is not kept).
* **WordPerfect** (File > Open / Export as WordPerfect, or
  `bin/OdfConvert in.owp out.wpd`): reads WordPerfect 5.x and WordPerfect 6 and
  later (6.0 through the current WordPerfect Office all use one format), and
  writes the WordPerfect 5.1 body format, which every later WordPerfect opens.  Carried both ways: text, bold, italic, underline, relative sizes
  (fine to extra large), left/right margins, line spacing, justification, tab
  sets (left, centre, right, decimal, dot leaders, repeating tabs), page size
  and margins, hard page breaks, tables (see Tables), headers, footers and
  footnotes (with the page number in a header or footer), and the common accented, typographic, Greek,
  Hebrew and Cyrillic characters.  On import, [Center], flush-right and
  [Indent] codes at the start of a line become alignment and indent codes;
  graphics are skipped.  LibreOffice reads the written headers, footers,
  footnotes and endnotes but leaves out the page number.  `tests/wpd_lo_check.sh`
  checks the output against LibreOffice's WordPerfect import.
* **WordPerfect 6 and later** (opened the same way): carries text, bold,
  italic, underline, relative sizes, font face and point size, line spacing,
  justification, tab sets, first-line indent, spacing after paragraphs, margins
  and margin adjustments, [Lft Indent], [Lft/Rgt Indent], hanging indents,
  [Center] and flush right at the start of a line, page size, top and bottom
  margins, hard page breaks, headers, footers (with their page numbers),
  footnotes, and the WordPerfect 6 character sets.  Paragraph
  numbers and bullets come in as text, exactly as WordPerfect last showed them;
  tables come in as tables (see Tables).  Font names are tidied to
  family names ("Times New RomanTT" -> "Times New Roman", "Arial-BoldMT" ->
  "Arial").  `tests/wp6_lo_check.sh file.wpd...` compares the words read from
  your own files with LibreOffice's reading.
* **PDF export** (File > Export as PDF, or `bin/ExportPdfDemo in.owp out.pdf`):
  the document is laid out in points with real TrueType fonts (found in the
  system font folders; Times New Roman, Arial and Courier New map to the
  Liberation fonts) and every line is placed exactly as the layout engine
  decided, with its own paper size per page, bold, italic, underline, tabs,
  justification and right-to-left runs.  Fonts are embedded and subset.

## Known limits

ODT: sizes are written as absolute points, so a relative size in the .owp turns
into the size it resolves to; a page break in the middle of a paragraph splits
the paragraph in the exported file; a tab stop at or before the start indent
(the left one, or the right one in a right-to-left paragraph) cannot be expressed
(OpenDocument measures from that indent) and is dropped; import measures stops
from the margin instead when the file says so (LibreOffice's
TabsRelativeToIndent, false in documents that came from Word);
importing turns a soft line break into a new paragraph; the list styles' own
number formats and bullets are not imported; export writes headers, footers,
page numbers (master pages) and footnotes (text:note), and import reads them
back: a master page's header becomes [Header A] (A on odd and B on even pages
when its left-page version differs), and a header or footer paragraph that
holds only a page number becomes the page numbering; a first-page header
(ODF 1.3) is not read, and paragraph styles inside headers and notes arrive as
codes.  In a right-to-left paragraph fo:margin-left is the start margin (on the
right), as LibreOffice takes it; export and import swap the two margins there.

DOCX import: each section's headers and footers become [Header A] / [Footer A]
codes (A on odd and B on even pages when the document has different even
pages), written where they change; a PAGE field in them becomes [Page Number],
and a header or footer paragraph holding only one becomes the page numbering,
in the section's number style and with its restart.  First-page headers are
not read, and paragraph styles inside headers and notes arrive as codes.
Footnotes and endnotes are kept apart.  Word chooses odd and even headers by
the page number, OpenWP by the page itself: after a restart on an even page
the two disagree, and the imported file keeps Word's choice.

DOCX export: font sizes are rounded to the half point; repeating tab stops other
than the document's default interval are written out explicitly; pictures inside
headers, footers and footnotes are not written; a page break in the middle
of a paragraph is a page break inside it, which our importer (like the .odt
round trip) reads back as two paragraphs.

WordPerfect: files are written in the 5.1 format only.  Not carried in 5.x
files: font faces, paragraph spacing before/after, first-line indent, language,
text direction, characters outside WordPerfect's sets (written as "?", counted
in the status bar), and a dot leader on every second tab stop is lost in
LibreOffice's reader.  Files written here were checked with libwpd only; they
have not been opened in WordPerfect itself.  The 5.x reader has still not been
tried on real WordPerfect 5 files.  The WordPerfect 6+ reader was tried on five
real documents from 1997 to 2022 (a 600 KB law outline with tables, a law
review article, a numbered service contract, a label sheet and a graphics-only
shipping label): the words matched LibreOffice's reading except for the
paragraph numbers, where LibreOffice's own renumbering was wrong and ours
matched WordPerfect's.  Headers, footers and footnotes are read (page numbers
in headers and footers become [Page Number] codes; endnotes come in as
endnotes; watermarks are skipped); in the samples the running headers and the
footer matched what LibreOffice shows.  None of the sample files had
footnotes, so the footnote import was tried only on files built in the tests.
Not read from WordPerfect 6+ files: comments, graphics and text boxes, label
definitions, parallel columns (read as plain paragraphs), colour, redline/strikeout, super/subscript, header and
Document Initial Codes kept in the style
area, and the Tibetan character set.  Deleted text that
WordPerfect keeps for undo is skipped, as is a tab WordPerfect marks
"ignore".

Graphics: pictures are not exported to WordPerfect files (the text around
them is); there are no captions or borders; only PNG and JPEG are read by the
PDF export (other formats are converted on insert).  Labels: changing the
paper under Page > Page setup leaves the sheet form in the file.

There is no ruler: tabs are set only with the [Tab Set] code.  No parallel
columns; there is no separate keep-with-next (a Block Protect from a heading
into the next paragraph does that).
Headers, footers and footnotes: they show only in page view (not in draft view
or on label sheets); a footnote is never split across pages, and one too long
for any page runs past the foot, and the same goes for an endnote; endnotes
go at the end of the document in Word, ODT and WordPerfect files, which
leave [Endnote Placement] codes out (Word and ODT have nothing like them;
WordPerfect 5.1 files keep neither the code nor note number styles: no
description of those codes could be found); a
first-page header or footer with text of its own in a
Word or ODT file is left out (the others are used on that page too); a
[Page Number] code in the body shows "#" (WordPerfect 5.1 export leaves
that one out).  On screen the text is drawn in whole pixels, so sizes
that differ by a tenth of a point look alike until you zoom in; the PDF has the exact
size.  Text in a font that lacks a glyph is not substituted, and the PDF
has no tagging or selectable-text ordering beyond what the viewer infers.  Lines break
after spaces, after a hyphen between two letters or digits, and at soft hyphens (no
breaking inside long CJK text, and no automatic hyphenation).  A tab is
measured in logical order, so tabs in mixed left-to-right and right-to-left
lines are approximate.  Deleting a selection that spans paragraphs merges them
without moving paragraph codes, so the merged paragraph can take a format from
inside the deleted range's tail.  An update still compares every paragraph's
cache entry (cheap), and in wrap-to-window mode, where there are no page breaks
to realign the positions, the lines after an edit get new positions
(arithmetic only, nothing is measured).  The bidi implementation covers
English, Hebrew and numbers; Arabic is ordered correctly but not shaped, and
explicit embeddings, brackets (rule N0) and trailing-whitespace rule L1 are not
implemented.  Drawing of right-to-left runs relies on the platform's text
rendering; it was checked under GTK2 only.  The Reveal Codes pane shows text in
logical order.  Input methods, high-DPI scaling and the Windows and macOS
widgetsets have not been tested.

## File compatibility

Files from earlier builds still load (the paragraph and page defaults in
`styles.xml` are optional).  An older build opening a file that uses the new
codes keeps them as unknown elements and writes them back unchanged.

## Not yet implemented

Parallel columns, page numbers and columns in WordPerfect export,
paragraph numbers in WordPerfect files as `LIST` codes, a special-character
picker.  Input methods (composing accents, CJK) go through
the toolkit's normal text input; that path has not been tested here.  See `docs/DESIGN-NOTES.md`.

## Not planned

Some things are left out on purpose, to keep OpenWP small and simple.
For these, WordPerfect Office and other full office suites are the place
to look:

* **Opening or editing PDF files.** OpenWP writes PDFs but does not read
  them; doing that well is a project of its own.
* **Mail merge.**
* **EPUB editing and e-book authoring.**
* **Master documents** (a book split into linked chapter files).  A
  long document is one file.
* **Legal tools: tables of authorities, redaction and Bates numbering.**
* **A catalogue of every label sheet made.**  The Labels menu has only the
  few sheets listed above, so there are no long lists to scroll through;
  `Custom label sheet...` takes any other grid measured from its package.
* **Moving text by dragging it.**  Dragging only ever selects; to move
  text, cut and paste it.  Drag-and-drop makes it too easy to move a
  passage by accident, sometimes without noticing.
* **Icons in menus.**  Menus show words, keyboard shortcuts and check
  marks.  Many commands have no picture that would say what they do, and
  the desktops themselves have moved away from menu icons.

## License

OpenWP is free, open-source software under the Mozilla Public License 2.0;
the full text is in `LICENSE`.  In short: you may use, copy, change and
distribute it, also together with code under other licenses, as long as the
source of OpenWP's own files, changed or not, stays available under the MPL.

Parts that come from elsewhere keep their own licenses:

* `src/core/owpdf.pas` and `fontmetrics_stdpdf.inc`: the Free Pascal PDF unit,
  LGPL 2.1 with the static-linking exception (`docs/LICENSE-OwPdf.txt`).
* Liberation Sans, built into the program: SIL Open Font License
  (`docs/LICENSE-LiberationSans.txt`).
* `libhunspell.dll` (Windows builds only; loaded at run time, not linked):
  Hunspell 1.7.2, used under the LGPL 2.1 (`docs/LICENSE-Hunspell.txt`).
* `windows/dict/en_US.*`: the SCOWL-based en_US dictionary, permissive
  licenses (`docs/LICENSE-en_US-dictionary.txt`).
* The Lazarus Component Library, linked in, and its translations
  `languages/lclstrconsts.*.po`: LGPL with the Lazarus linking exception
  (`docs/LICENSE-LCL.txt`).

All of these texts are compiled into the program: Help > License shows the
MPL followed by each notice above, so every copy of OpenWP carries them.
Help > Privacy Policy shows `docs/PRIVACY.md` (OpenWP collects nothing and
never connects to the internet; the policy says what it keeps on your
computer).  The texts come from `src/core/legaltexts.inc`, generated by
`python3 tools/make_legal_texts.py`; run it after changing `LICENSE`, a
notice or the policy (a test fails until you do).

### Trademarks

WordPerfect is a registered trademark of Corel Corporation, and Microsoft
Word is a trademark of Microsoft Corporation.  Other product names are
trademarks of their owners.  OpenWP is an independent open-source project:
it is not affiliated with, sponsored or endorsed by Corel, Microsoft or any
of them.  Their names appear only to say what OpenWP was inspired by and
which files it reads and writes.
