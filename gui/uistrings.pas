unit UIStrings;

{ Every piece of text the program's windows show, as resource strings.  The
  compiler writes them to uistrings.rsj in the unit output folder, from
  which .po translation files are made (rstconv -i uistrings.rsj -o x.po).

  For translators:
  * & marks the letter that is underlined in a menu or button.  Within one
    menu (or one dialog) every item needs a different letter.
  * %s, %d and %.1f are filled in by the program; keep each one.  When the
    order has to change, number them: %1:s, %0:s.
  * Words the user types as answers stay English, because the program reads
    them: on, off, yes, no, letter, a4, legal, portrait, landscape, ltr, rtl,
    fit, all, none, table, bullet, number, body, paragraph, outline, legal,
    start, and the side letters L T R B.  Units stay as they are: pt, cm, mm.
  * rsWelcomeLanguage is the language tag of the welcome text: set it to the
    language of your translation (for example de-DE). }

{$I defines.inc}

interface

resourcestring
  { ---- Menus ---- }
  rsMenuFile = '&File';
  rsMenuNew = '&New';
  rsMenuOpen = '&Open...';
  rsMenuSave = '&Save';
  rsMenuSaveAs = 'Save &As...';
  rsMenuExportOdt = 'Export as OD&T...';
  rsMenuExportDocx = 'Export as Wor&d (.docx)...';
  rsMenuExportWpd = 'Export as &WordPerfect...';
  rsMenuExportText = 'Export as p&lain text...';
  rsMenuExportPdf = 'E&xport as PDF...';
  rsMenuPrint = '&Print...';
  rsMenuDocumentInfo = 'Document &information...';
  rsMenuDocumentSettings = 'Document s&ettings...';
  rsMenuBackupSettings = '&Backup settings...';
  rsMenuDesktopShortcut = 'Create des&ktop shortcut';
  rsMenuQuit = '&Quit';

  rsMenuEdit = '&Edit';
  rsMenuUndo = '&Undo';
  rsMenuUndoNamed = '&Undo %s';
  rsMenuRedo = '&Redo';
  rsMenuRedoNamed = '&Redo %s';
  rsMenuCut = 'Cu&t';
  rsMenuCopy = '&Copy';
  rsMenuPaste = '&Paste';
  rsMenuFindReplace = '&Find and replace...';
  rsMenuReplace = 'R&eplace...';
  rsMenuFindNext = 'Find &next';
  rsMenuFindPrevious = 'Find pre&vious';
  rsMenuSpelling = '&Spelling...';
  rsMenuSelectAll = 'Select &All';

  rsMenuFormat = 'F&ormat';
  rsMenuBold = '&Bold';
  rsMenuItalic = '&Italic';
  rsMenuUnderline = '&Underline';
  rsMenuSuperscript = '&Superscript';
  rsMenuFont = '&Font...';
  rsMenuLanguage = 'Lan&guage...';
  rsMenuLtr = '&Direction: left to right';
  rsMenuRtl = 'Direction: rig&ht to left';
  rsMenuAlignLeft = 'Align &left';
  rsMenuAlignCentre = 'Align &centre';
  rsMenuAlignRight = 'Align &right';
  rsMenuJustify = '&Justify';
  rsMenuIndentMore = 'Indent &more';
  rsMenuIndentLess = 'Indent l&ess';
  rsMenuFirstLineIndent = 'First line i&ndent...';
  rsMenuParagraph = '&Paragraph...';
  rsMenuTabSet = '&Tab Set...';
  rsMenuParagraphStyle = 'Paragraph st&yle';
  rsMenuNormalize = 'Remove redund&ant codes';
  { The body text item and the built-in styles keep the letters B, T, 1, 2,
    3, Q and E in the Paragraph style menu, whatever their names. }
  rsMenuBodyTextNoStyle = '&Body text (no style)';
  rsMenuEditStyles = '&Edit styles...';

  rsMenuLists = 'Li&sts';
  rsMenuBulletList = '&Bulleted list';
  rsMenuNumberList = '&Numbered list';
  rsMenuListLevelIn = 'List level &in (Tab at start of item)';
  rsMenuListLevelOut = 'List level &out (Shift+Tab)';
  rsMenuListStart = '&Start numbering at...';
  rsMenuListBody = 'Body &text in a list or outline';
  rsMenuListScheme = 'O&utline style...';

  rsMenuPage = '&Page';
  rsMenuPageBreak = 'Insert &page break';
  rsMenuPageNumbering = 'Page nu&mbering...';
  rsMenuNewPageNumber = '&New page number...';
  rsMenuSuppressPageNumber = '&Suppress (this page)...';
  rsMenuPageSetupAll = 'Page set&up (whole document)...';
  rsMenuPageSetupHere = 'Page setup from &here on...';
  rsMenuColumns = '&Columns...';
  rsMenuBlockProtect = 'Block P&rotect (keep on one page)';
  rsMenuMakeItFit = 'Make It F&it...';
  rsMenuPleading = 'P&leading paper...';

  rsMenuInsert = '&Insert';
  rsMenuHeaderFooter = '&Header/Footer...';
  rsMenuFootnote = '&Footnote...';
  rsMenuEndnote = 'E&ndnote...';
  rsMenuEndnotePlacement = 'Endnote &placement...';
  rsMenuEditFootnote = '&Edit note (footnote or endnote)...';
  rsMenuNoteSeparator = 'Footnote separa&tor...';
  rsNoteSepTitle = 'Footnote Separator';
  rsNoteSepFull = 'Full (margin to margin)';
  rsNoteSepSpacing = 'Space between &notes:';
  rsNoteSepDefaults = '&Defaults';
  rsNoteSepHelp =
    'The line above the footnotes at the foot of each page, for the whole ' +
    'document.  Inches (0.5), or with a unit: 36pt, 1.27cm, 12.7mm.';
  rsMenuColumnBreak = '&Column break';
  rsMenuHorzLine = 'Horizontal &line';
  rsMenuCustomLine = 'C&ustom line...';
  rsLineTitle = 'Horizontal Line';
  rsLinePosition = '&Position:';
  rsLineAlignFull = 'Full (margin to margin)';
  rsLineAlignLeft = 'Left';
  rsLineAlignRight = 'Right';
  rsLineAlignCenter = 'Centred';
  rsLineAlignSet = 'Set position';
  rsLineSetPosition = 'From the left &edge of the page:';
  rsLineLength = '&Length:';
  rsLineStyle = 'Line &style:';
  rsLineStyleSingle = 'Single';
  rsLineStyleDouble = 'Double';
  rsLineStyleDashed = 'Dashed';
  rsLineStyleDotted = 'Dotted';
  rsLineStyleThick = 'Thick';
  rsLineStyleExtraThick = 'Extra thick';
  rsLineStyleThickThin = 'Thick and thin';
  rsLineStyleThinThick = 'Thin and thick';
  rsLineThickness = '&Thickness:';
  rsLineSpaceAbove = 'Space &above:';
  rsLineSpaceBelow = 'Space &below:';
  rsLineHelp = 'Inches (0.5), or with a unit: 36pt, 1.27cm, 12.7mm.  Leave a box empty for ' + 'the automatic value: as long as the room between the indents, the style''s own ' + 'thickness, and half a line of room under text.';
  rsMenuDate = '&Date (as text)';
  rsMenuHardSpace = 'Hard &space (never breaks the line)';
  rsMenuHardHyphen = 'Hard h&yphen (never breaks the line)';
  rsMenuSoftHyphen = 'S&oft hyphen (where a word may divide)';
  rsMenuEmDash = 'E&m dash';
  rsMenuQuotes = '&Quotes';
  rsMenuSmartQuotes = '&Smart quotes as you type';
  rsMenuSmartenQuotes = 'Convert to s&mart quotes';
  rsMenuStraightenQuotes = 'Convert to s&traight quotes';
  rsQuotesChanged = 'Quotation marks changed: %d.';
  rsQuotesNoneChanged = 'There were no quotation marks to change.';
  rsMenuEnDash = 'En d&ash';
  rsMenuSymbol = 'Sym&bol';
  rsMenuSpecialChar = 'Special cha&racter...';
  { Insert > Symbol: the character, then its name. }
  rsMenuSectionSign = '%s  &Section sign';
  rsMenuPilcrow = '%s  &Paragraph sign';
  rsMenuCopyrightSign = '%s  &Copyright sign';
  rsMenuRegisteredSign = '%s  &Registered sign';
  rsMenuTrademarkSign = '%s  &Trademark sign';
  rsMenuDegreeSign = '%s  &Degree sign';

  { Insert > Special character }
  rsSpecialCharTitle = 'Special Character';
  rsSpecialCharSearch = '&Search (name or code):';
  rsSpecialCharInsert = '&Insert';
  rsSpecialCharNone = 'No character matches the search.';
  rsSpecialCharHint =
    'Double-click a character, or choose it and press Insert.  The ' +
    'search looks through the English names, such as "section" or "arrow", and takes a '
    + 'code such as U+00A7.';
  rsCharGroupAll = 'All';
  rsCharGroupPunctuation = 'Punctuation';
  rsCharGroupLegal = 'Legal and business';
  rsCharGroupCurrency = 'Currency';
  rsCharGroupMaths = 'Mathematics';
  rsCharGroupNumbers = 'Fractions and numbers';
  rsCharGroupArrows = 'Arrows';
  rsCharGroupGreek = 'Greek';
  rsCharGroupShapes = 'Shapes';
  rsCharGroupLetters = 'Letters with accents';

  rsMenuLabels = '&Labels';
  rsMenuEnvelope = '#10 &Envelope';
  rsMenuLabelsOL100 = '&OL100 mailing labels (14 per sheet)';
  rsMenuLabelsOL25 = 'OL&25 return address labels (80 per sheet)';
  rsMenuLabelsOL125 = 'OL12&5 shipping labels (10 per sheet)';
  rsMenuLabelsOL125Half = 'OL125 shipping labels, &half sheet (5, one column)';
  rsMenuLabelsCustom = '&Custom label sheet...';
  rsMenuNormalPages = '&Normal pages (no labels)';
  rsMenuNextLabel = 'Ne&xt label (page break)';
  rsMenuPostNet = 'Insert &PostNet barcode...';
  rsMenuAddressFont = '&Use address font';
  rsMenuFillLabels = '&Fill the sheet with this label';
  rsFillNoSheet =
    'Filling works on a label sheet: choose one from the Labels menu first.';
  rsFillEmpty =
    'This label is empty: type the label first, then fill the sheet with it.';
  rsFillTooLong =
    'This label runs on past its own label: shorten it before filling the sheet.';
  rsFillLastOnSheet =
    'This is the last label on its sheet: there is no label left to fill.';
  rsMenuAddressFontNamed = '&Use address font (%s)';

  rsMenuGraphics = '&Graphics';
  rsMenuInsertGraphic = '&Insert graphic...';
  rsMenuInsertPageGraphic = 'Insert &page graphic...';
  rsMenuGraphicProperties = 'Graphic p&roperties...';

  rsMenuTable = '&Table';
  rsMenuCreateTable = '&Create table...';
  rsMenuRowBelow = 'Insert row &below';
  rsMenuRowAbove = 'Insert row &above';
  rsMenuDeleteRow = '&Delete row';
  rsMenuColumnRight = 'Insert column &right';
  rsMenuColumnLeft = 'Insert column &left';
  rsMenuDeleteColumn = 'Delete colu&mn';
  rsMenuJoinCells = '&Join cells (selected, or with the cell to the right)';
  rsMenuSplitCell = '&Split joined cell';
  rsMenuTableFormat = 'Column &widths and lines...';
  rsMenuCellLines = 'C&ell lines...';
  rsMenuDeleteTable = 'Delete &table';

  rsMenuView = '&View';
  rsMenuRevealCodes = 'Reveal &Codes';
  rsMenuPageView = '&Page view';
  rsMenuZoomIn = 'Zoom &in';
  rsMenuZoomOut = 'Zoom &out';
  rsMenuActualSize = '&Actual size';
  rsMenuPageWidth = 'Page &width';
  rsMenuCenterPage = 'Cen&ter page';
  rsMenuUILanguage = 'Program &language...';
  rsMenuScreenFonts = 'Screen &fonts...';

  rsMenuHelp = '&Help';
  rsMenuLicense = '&License...';
  rsMenuPrivacy = '&Privacy Policy...';
  rsMenuOpenSample = 'Open sa&mple document...';
  rsMenuEditSettings = 'Edit &settings file (%s)...';
  rsMenuSettingsFolder = 'Open settings &folder';
  rsMenuProgramFolder = 'Open pro&gram folder';
  rsMenuAbout = '&About %s...';

  { ---- Common buttons ---- }
  rsOK = 'OK';
  rsCancel = 'Cancel';
  rsClose = 'Close';
  rsYes = 'Yes';
  rsNo = 'No';
  rsBrowse = 'Browse...';

  { ---- Main window ---- }
  rsUntitled = 'Untitled';
  rsCaptionReadOnly = '(read-only)';
  rsStatusReadOnly = 'READ-ONLY';
  rsReadOnlyExplain =
    'This document is open in another OpenWP window, so here it is ' +
    'read-only: it can be read, copied and printed, but not changed.' +
    LineEnding + LineEnding +
    'To change a copy of it, save it under another name with File > Save As.';
  rsSaveOpenElsewhere = '%s is open in another OpenWP window.  Save it there, '
    + 'or choose another name.';
  rsStatusParagraph = 'Paragraph %d of %d, slot %d';
  rsStatusSelection = '(selection)';
  rsStatusSheetCell = '%s, sheet %d of %d';
  rsStatusLabel = 'Label %d, sheet %d of %d';
  rsStatusPage = 'Page %d of %d';
  rsDiscardChanges = 'Discard the changes to this document?';

  { The welcome document shown at start-up. }
  rsWelcomeLanguage = 'en-US';
  rsWelcomeTitle = 'Welcome';
  rsWelcomeHeading = 'Welcome to OpenWP';
  rsWelcomeMadeOf = 'The formatting you see above is made of ';
  rsWelcomeCodes = 'codes';
  rsWelcomeClick =
    '. Click into the lower pane to see them, delete one, or double-click a code to change it.';
  rsWelcomeKeys =
    'Ctrl+B, Ctrl+I, Ctrl+U format a selection. Ctrl+Z undoes. F11 hides the codes.';

  { ---- Opening, saving and exporting ---- }
  rsCannotOpen = 'Cannot open %s';
  rsCannotSave = 'Cannot save %s';
  rsCannotExport = 'Cannot export %s';
  rsRepaired = '%s was damaged and has been repaired.';
  rsRepairedSave = 'Save the document to store the repaired copy.';
  rsRecovered = '%s was damaged.  What could be read has been recovered.';
  rsRecoveredCheck =
    'Check the document before saving it; Save will ask for a name.';
  rsFilterAllSupported = 'All supported documents';
  rsFilterOpenWP = 'OpenWP documents (*%s)';
  rsFilterOdt = 'OpenDocument text (*%s)';
  rsFilterWpdAll = 'WordPerfect 5.x, 6 and later (*%s)';
  rsFilterWpd51 = 'WordPerfect 5.1 (*%s)';
  rsFilterDocx = 'Word (*%s)';
  rsFilterText = 'Plain text (*%s)';
  rsFilterPrevious = 'Previous versions (*%s.bk1 ...)';
  rsFilterAllFiles = 'All files';
  rsFilterPdf = 'PDF files (*.pdf)';
  rsFilterPdfFile = 'PDF file (*.pdf)';
  rsFilterPsFile = 'PostScript file (*.ps)';
  rsFilterPictures = 'Pictures';
  rsSavedAndCopied = 'Saved, and copied to %s';
  rsCopyFailed = 'The document was saved, but the copy in %s could not be made.';
  rsSavedNotCopied = 'Saved, but not copied: %s';
  rsExportedPdf = 'Exported %d page(s) to %s';
  rsPdfFailed = 'The PDF could not be written: %s';
  rsExportedTo = 'Exported to %s';
  rsExportedText =
    'Exported to %s (text only: formatting, page breaks and pictures are not written)';
  rsExportedWpdLost =
    'Exported to %s (%d character(s) without a WordPerfect equivalent became "?")';
  rsCannotOpenFiles = 'OpenWP cannot open these files:';

  { ---- Timed backups ---- }
  rsTimedBackupMade = 'Timed backup made at %s';
  rsTimedBackupFailed = 'The timed backup could not be made in %s';
  rsTimedBackup = 'Timed backup';
  rsAnUntitledDocument = 'an untitled document';
  rsOrphanBackup =
    'OpenWP did not close normally last time.  A timed backup of %s was made at %s.';
  rsOrphanAnotherOpen =
    'Another backup is open already.  Delete this one, or keep it for later?';
  rsOrphanAsk = 'Open it now, delete it, or keep it for later?';
  rsOpenIt = 'Open it';
  rsDeleteIt = 'Delete it';
  rsKeepForLater = 'Keep it for later';

  { ---- Desktop shortcut ---- }
  rsDesktopShortcut = 'Desktop shortcut';
  rsShortcutLinux =
    'It puts OpenWP in your applications menu and on your desktop, ' +
    'and makes .owp files open in OpenWP.';
  rsShortcutWine = 'OpenWP is running under Wine, so this makes a Linux shortcut '
    + '(in your applications menu and on your desktop) that starts this ' +
    'Windows copy of OpenWP through Wine.';
  rsShortcutWindows = 'It puts an OpenWP shortcut on your desktop.';
  rsShortcutOffer = 'OpenWP has no desktop shortcut.  Create one now?';
  rsShortcutNoAsk =
    'If you choose No, OpenWP will not ask again; File > Create desktop ' +
    'shortcut makes one at any time.';
  rsShortcutMade = 'The shortcut has been made.';
  rsShortcutTryAgain =
    'You can try again from File > Create desktop shortcut.';
  rsShortcutExists = 'OpenWP already has a desktop shortcut.  Make it again?';
  rsMakeItAgain = 'Make it again';
  rsShortcutNoHome = 'Your home folder could not be found.';
  rsShortcutNoProgram = 'The program''s own location could not be found.';
  rsShortcutNotWritten = 'The shortcut could not be written.';
  rsShortcutWritten = 'Written:';
  rsShortcutNoDesktop = 'The desktop folder could not be found.';
  rsShortcutNotSaved = 'The shortcut could not be saved on the desktop:';
  rsShortcutNotMade = 'The shortcut could not be made: %s';
  rsCannotCreateFolder = 'cannot create the folder';

  { ---- Page numbers and pages ---- }
  rsNewPageNumber = 'New Page Number';
  rsNumberThisPage = 'Number this page (and count on from it):';
  rsWholeNumber1 = 'Please enter a whole number of 1 or more.';
  rsPageSetup = 'Page setup';
  rsPageSetupPaper = 'Paper (letter, a4, legal)';
  rsPageSetupOrientation = 'Orientation (portrait, landscape)';
  rsPageSetupLeft = 'Left margin (inches, or with cm or mm)';
  rsPageSetupRight = 'Right margin';
  rsPageSetupTop = 'Top margin';
  rsPageSetupBottom = 'Bottom margin';
  rsPaperMustBe = 'Paper must be letter, a4 or legal.';
  rsOrientationMustBe = 'Orientation must be portrait or landscape.';
  rsMarginsInches =
    'Please enter each margin in inches (1), or with a unit: 2.5cm, 25mm, 72pt.';
  rsMarginsNoRoom = 'The margins leave no room for text on that paper.';
  rsColumns = 'Columns';
  rsColumnsNumber = 'Number of columns (1 ends columns)';
  rsColumnsSpace = 'Space between columns (inches)';
  rsColumnsBalanced = 'Balanced: even lengths at the end (yes, no)';
  rsColumnsRange = 'Please enter a number of columns from 1 to %d.';
  rsColumnsSpaceBad =
    'Please enter the space between columns as a number of inches.';
  rsColumnsBalancedBad = 'Please enter yes or no for balanced columns.';

  { ---- Document information ---- }
  rsDocumentInformation = 'Document Information';
  rsInfoWords = 'Words';
  rsInfoCharacters = 'Characters';
  rsInfoCharactersNoSpaces = 'Characters without spaces';
  rsInfoParagraphs = 'Paragraphs';
  rsInfoPages = 'Pages';
  rsInfoFootnotes = 'Footnotes and endnotes';
  rsInfoWordsInFootnotes = 'Words in notes';
  rsInfoInSelection = 'In the selection:';
  rsInfoLegalFiling = 'Marked as a legal filing: Make It Fit is off.';

  { ---- Find and replace ---- }
  rsFindReplace = 'Find and replace';
  rsFindFind = 'Find:';
  rsFindReplaceWith = 'Replace with:';
  rsFindMatchCase = 'Match &case';
  rsFindWholeWord = '&Whole word';
  rsFindNext = 'Find &next';
  rsFindPrevious = 'Find &previous';
  rsFindReplaceBtn = '&Replace';
  rsFindReplaceAll = 'Replace &all';
  rsNotFound = 'Not found';
  rsReplaced = 'Replaced';
  rsNReplaced = '%d replaced';

  { ---- Spelling ---- }
  rsSpelling = 'Spelling';
  rsNoDictionaries = 'No spelling dictionaries were found.  Put a pair of ' +
    'Hunspell files (such as en_US.aff and en_US.dic) in a folder called "dict" '
    + 'next to the program.';
  rsNoDictionariesUnix =
    'No spelling dictionaries were found.  Put a pair of ' +
    'Hunspell files (such as en_US.aff and en_US.dic) in a folder called "dict" '
    + 'next to the program, or install a hunspell dictionary package (such as hunspell-en-us).';
  rsDictionaryNotLoaded = 'The dictionary could not be loaded.';
  rsPersonalNotRead = 'The personal dictionary could not be read: %s';
  rsPersonalNotSaved =
    'The word could not be saved in the personal dictionary: %s';
  rsOneWordChecked = '1 word checked';
  rsWordsChecked = '%d words checked';
  rsOneChanged = ', 1 changed';
  rsNChangedSuffix = ', %d changed';
  rsNChanged = '%d changed';
  rsSpellingComplete = 'Spelling check complete: %s.';
  rsSelectionChecked = 'Selection checked: %s.';
  rsSpellChange = '&Change';
  rsSpellChangeAll = 'Change a&ll';
  rsSpellSkip = '&Skip';
  rsSpellSkipAll = 'Skip all';
  rsSpellAdd = '&Add to dictionary';
  rsPopupNoSuggestions = '(No suggestions)';
  rsPopupEditCode = '&Edit code...';
  rsPopupDeleteCode = '&Delete code';
  rsPopupEditFootnote = '&Edit footnote...';
  rsPopupEditEndnote = '&Edit endnote...';
  rsNoteHint = 'Double-click to edit this note (or right-click it)';
  { The right-click menus' own captions, so that no two items there share a
    letter in any language (in English the main menus' Paragraph and Table
    clash with Paste and Cut). }
  rsPopupParagraph = 'Pa&ragraph...';
  rsPopupTable = 'Ta&ble';
  rsPopupFont = '&Font...';
  rsPopupAddWord = '&Add to dictionary';
  rsNotInDictionary = 'Not in dictionary:';
  rsSpellIn = 'In %s:';
  rsChangeTo = 'Change &to:';
  rsSuggestions = 'Suggestio&ns:';
  rsDictionary = '&Dictionary:';
  rsSkipCapitals = 'Skip words in CA&PITALS';

  { ---- Printing ---- }
  rsCannotPrint = 'Cannot print';
  rsPrintToFile = 'Print to File';
  rsPrint = 'Print';
  rsPrintToFileItem = 'Print to file (PDF or PostScript)...';
  rsPrinter = 'Printer:';
  rsSystemDefault = 'System default';
  rsNoPrinters = 'No printers were found.  Choose Print to file, or the ' +
    'system default (if there is no print command the PDF opens in your viewer).';
  rsCopies = 'Copies:';
  rsCannotPrintThrough =
    'OpenWP cannot print through "%s"; choose a printer or Print to File.';

  { ---- Font, language, paragraph, tabs ---- }
  rsFont = 'Font';
  rsFontType = 'Font (type to jump to a name):';
  rsFontSize = 'Size (e.g. 10.25pt, 150%):';
  rsFontPreview = 'AaBbYyZz  0123456789';
  rsNotASizeLong =
    'That is not a size. Use a number of points (14pt) or a percentage (150%).';
  rsMakeItFit = 'Make It Fit';
  rsCannotFit = 'Cannot make the document fit';
  rsLanguage = 'Language';
  rsLanguageTagExample = 'Language tag, for example en-US or he-IL:';
  rsRedundantRemoved = '%d redundant code(s) removed.';
  rsStartNumberingAt = 'Start numbering at';
  rsStartNumberingPrompt =
    'Number for this paragraph''s item (the items after it count on from there;'
    + LineEnding + '0 removes a restart):';
  rsWholeNumber0 = 'Please enter a whole number, 0 or more.';
  rsOutlineStyle = 'Outline style';
  rsOutlineStyleAsk =
    'How should the numbered items of this list or outline be numbered?';
  rsOutlineParagraph = 'Paragraph';
  rsOutlineOutline = 'Outline';
  rsOutlineLegal = 'Legal';
  rsOutlineParagraphSample =
    'Paragraph:  1.  a.  i.  (1)  (a)  (i)  1)  a)  i)';
  rsOutlineOutlineSample = 'Outline:  I.  A.  1.  a.  (1)  (a)  i)  a)  1)';
  rsOutlineLegalSample = 'Legal:  1   1.1   1.1.1   1.1.1.1 ...';
  rsNotInNumberedList = 'Put the cursor in a numbered list or outline first ' +
    '(Lists > Numbered list starts one).';
  rsCannotSetIndent = 'Cannot set the indent';
  rsParagraph = 'Paragraph';
  rsParaLeft = 'Left indent (points)';
  rsParaRight = 'Right indent (points)';
  rsParaFirst = 'First line indent (points, may be negative)';
  rsParaBefore = 'Space before (points)';
  rsParaAfter = 'Space after (points)';
  rsParaLineSpacing = 'Line spacing (1 = single)';
  rsParaLineHeight = 'Line height (points, 0 = automatic)';
  rsParaBad = 'Please enter numbers (with a dot for decimals); indents, spacing and line ' + 'height cannot be negative and line spacing must be above zero.';
  rsTabSet = 'Tab Set';
  rsChangeTabSet = 'Change Tab Set';
  rsTabSetHelp =
    'Tab stops in decimal inches from the left margin, e.g.  0.5  1.5C  3R.  4.5D'
    + LineEnding +
    'Types: L left (default), C centre, R right, D decimal;  a final . adds a dot leader.'
    + LineEnding +
    'Add  every 0.5  for stops that repeat after the last one.  "default" clears the set.';
  rsTabSetBadInput =
    'Please enter positions in inches, each optionally followed by L, C, R or D '
    + 'and a dot for a leader, for example:  0.5 1.5C 3R. every 0.5';

  { Names of changes, shown after Undo and Redo in the Edit menu. }
  rsUndoFont = 'Font';
  rsUndoLabelForm = 'Label or envelope form';
  rsUndoPostNet = 'Insert PostNet barcode';
  rsUndoParagraphFormat = 'Paragraph format';

  { ---- Labels, graphics, barcode ---- }
  rsCustomLabelSheet = 'Custom label sheet (inches)';
  rsLabelSheet = 'Label sheet (inches)';
  rsSheetWidth = 'Sheet width';
  rsSheetHeight = 'Sheet height';
  rsLabelWidth = 'Label width';
  rsLabelHeight = 'Label height';
  rsLabelsAcross = 'Labels across';
  rsLabelsDown = 'Labels down';
  rsLabelLeftMargin = 'Left margin (sheet edge to first label)';
  rsLabelTopMargin = 'Top margin';
  rsLabelHPitch = 'Horizontal pitch (left edge to next left edge)';
  rsLabelVPitch = 'Vertical pitch (top edge to next top edge)';
  rsLabelInside = 'Space kept free inside every label';
  rsLabelsBadNumbers =
    'Please enter numbers (with a dot for decimals); none may be negative.';
  rsLabelsBadCounts =
    'Labels across and down must be whole numbers of at least 1.';
  rsCustomLabels = 'Custom labels %s" x %s"';
  rsLabelsDoNotFit = 'Those measurements do not fit on the sheet.';
  rsCannotInsert = 'Cannot insert %s';
  rsInsertPostNet = 'Insert PostNet barcode';
  rsPostNetDigits =
    'ZIP, ZIP+4 or ZIP+4 and delivery point (5, 9 or 11 digits):';
  rsPostNetBad = 'Enter 5, 9 or 11 digits, for example 90210 or 90210-1234.';
  rsCannotInsertBarcode = 'Cannot insert the barcode';
  rsCaretAfterGraphic = 'Put the caret just after a graphic first.';

  { ---- Tables ---- }
  rsCaretInCell = 'Put the caret in a table cell first.';
  rsTableInTable =
    'The caret is in a table already; a table cannot go inside another.';
  rsDeleteTable = 'Delete table';
  rsDeleteTableAsk = 'Delete the whole table and its text?';
  rsSidesHelp =
    '"all", "none", or the sides as letters: L left, T top, R right, B bottom';
  rsCreateTable = 'Create table';
  rsTableColumns = 'Columns (1 to %d)';
  rsTableRows = 'Rows';
  rsTableLines = 'Lines around every cell: %s';
  rsTableRowsRange = 'Please enter a number of rows from 1 to 1000.';
  rsTableLinesBad = 'Please enter the lines as %s.';
  rsTable = 'Table';
  rsTableWidths = 'Widths of the %d columns (inches, separated by spaces)';
  rsTableWidthsCount =
    'Please enter %d widths. To add or remove a column, use ' +
    'Table > Insert column or Delete column.';
  rsTableWidthBad =
    'Please enter each width as a number of inches, such as 1.5.';
  rsCellLines = 'Cell lines';
  rsCellLinesPrompt = 'Lines of this cell: "table" (as the table says), %s';
  rsCellLinesBad = 'Please enter "table" or %s.';

  { ---- Help ---- }
  rsUnknownWidgetset = 'unknown widgetset';
  rsLicenseTitle = '%s License';
  rsPrivacyTitle = '%s Privacy Policy';
  rsSettingsFile = 'Settings file';
  rsSettingsNotCreated = 'The settings file could not be created:';
  rsFolderNotOpened = 'The folder could not be opened:';
  rsOpenSampleTitle = 'Open a sample document';
  rsSamplesMissing =
    'The sample documents that come with %s could not be found.';
  rsSamplesNotCopied =
    'Some sample documents could not be copied to this folder:';
  rsSettingsNotSaved = 'The settings file could not be saved:';
  rsSettingsSaveAsk = 'Save the changes to the settings file?';
  rsSettingsCaption = 'Settings file - %s';
  rsSettingsChanged = 'Changed - %s';
  rsSettingsSave = '&Save';
  rsSettingsNote = 'This is the file where OpenWP remembers its settings.  ' +
    'Changes take effect when you press Save (Ctrl+S).  The window''s size ' +
    'and place, the zoom and the view are written again when OpenWP closes.';
  rsAboutTitle = 'About %s';
  rsAboutInspired =
    'Inspired by WordPerfect: the formatting instructions are part of the document, '
    + 'and Reveal Codes shows them.';
  rsAboutBuilt = 'Built with Free Pascal %s for %s and the Lazarus LCL (%s).';
  rsAboutMemory = 'Total allocated memory: %s';
  rsAboutHeap = 'Heap obtained from the system: %s';
  rsAboutSettings = 'Settings file: %s';
  rsAboutLicense =
    'Free software under the Mozilla Public License 2.0, provided as is, ' +
    'without warranty of any kind.';
  rsAboutTrademark =
    'WordPerfect is a trademark of Corel Corporation; %s is not ' +
    'affiliated with nor endorsed by Corel.';
  rsAboutIncludes =
    'Includes the Liberation Sans fonts (SIL Open Font License), the PDF ' +
    'writer of Free Pascal''s Free Component Library and the Lazarus LCL (modified LGPL); '
    + 'the Windows builds also include Hunspell and its American English dictionary.  '
    + 'License shows every notice in full.';
  rsAboutWebsiteHint =
    'Open the project''s website: source code, releases and bug reports';
  rsAboutCopyDetails = '&Copy details';
  rsAboutCopied = 'Copied';

  { ---- Headers, footers, footnotes ---- }
  rsHeaderA = 'Header A';
  rsHeaderB = 'Header B';
  rsFooterA = 'Footer A';
  rsFooterB = 'Footer B';
  rsHFDiscontinued =
    '%s is discontinued here; delete the code to print it again.';
  rsFootnote = 'Footnote';
  rsEndnote = 'Endnote';
  rsEndnoteRestart =
    'The endnotes so far will be printed here.  Number the endnotes after ' +
    'this point from i again?';
  rsHeaderFooter = 'Header/Footer';
  rsWhichHeaderFooter = 'Which header or footer:';
  rsHFAlready =
    '%s is already in the document.  Edit it, start a new one at the cursor, '
    +
    'or stop printing it from the cursor on?';
  rsHFEdit = 'Edit';
  rsHFNewHere = 'New here';
  rsHFDiscontinueHere = 'Discontinue here';
  rsHFCreateAsk =
    'Create %s at the cursor?  It prints from this page on, or from the next '
    +
    'page when text comes before it on this page.';
  rsHFCreate = 'Create';
  rsNoFootnoteHere = 'There is no footnote or endnote in this paragraph.';

  { ---- Changing a code (double-click in Reveal Codes) ---- }
  rsChangeCode = 'Change code';
  rsOnOff = '%s (on or off):';
  rsEnterOnOff = 'Please enter "on" or "off".';
  rsFontFamily = 'Font family:';
  rsSizeShort = 'Size (14pt or 150%):';
  rsNotASize = 'That is not a size.';
  rsAlignmentPrompt = 'Alignment (start, left, center, right, justify):';
  rsAlignmentBad = 'Please enter start, left, center, right or justify.';
  rsTableCodeNothing =
    'This table code has nothing to change. Use the Table menu to add or ' +
    'remove rows and columns.';
  rsUseFormatMenu =
    'Use Format > Paragraph or Page > Page setup to change this code, ' +
    'or delete it in the Reveal Codes pane.';
  rsLineHeightPrompt =
    'Line height in points (0 = automatic, the fonts decide):';
  rsLineHeightBad =
    'Please enter a number of points, 0 or more (with a dot for decimals).';
  rsLanguageTag = 'Language tag:';
  rsDirectionPrompt = 'Direction (ltr or rtl):';
  rsDirectionBad = 'Please enter "ltr" or "rtl".';
  rsChangeListCode = 'Change list code';
  rsListCodePrompt =
    'List: "bullet 1", "number 2", "body 2" (style and level 1 to 9),' +
    LineEnding + '"number 1 legal" (scheme: paragraph, outline or legal),' +
    LineEnding + '"number 1 start 5" (restart at 5) or "none" (end the list):';
  rsListCodeBad = 'Please enter for example "bullet 1", "number 2 outline", ' +
    '"number 1 start 5", "body 2" or "none".';
  rsPageNumberNothing =
    'A page number code has nothing to change. Delete it to remove the number.';
  rsPageBreakNothing =
    'A page break has nothing to change. Delete it to remove the break.';
  rsColumnBreakNothing =
    'A column break has nothing to change. Delete it to remove the break.';
  rsNewerCode = 'This code comes from a newer version and cannot be edited here.';

  { ---- Backup Settings dialog ---- }
  rsBackupCopyFolder = 'Folder for a copy of every saved document';
  rsBackupSettings = 'Backup Settings';
  rsBackupEvery = 'Timed backup every';
  rsBackupMinutes =
    'minutes (0 turns it off).  While the document has unsaved changes, a copy '
    + 'is kept in %s and offered back if OpenWP does not close normally.';
  rsBackupVersions = 'Previous versions to keep';
  rsBackupVersionsHelp =
    'Saving keeps the file as it was before as letter.owp.bk1, the one before '
    +
    'that as .bk2, and so on.  Open them with File > Open.';
  rsBackupAlsoCopy = 'Also save a copy in:';
  rsBackupNone = 'None';
  rsBackupCopyHelp =
    'Every time a document is saved, a copy with the same name goes to this ' +
    'folder, best on another drive (a USB stick, a network drive), with its own previous '
    + 'versions.  If the folder is not there when you save, the document is still saved and '
    + 'you are told.  Documents with the same name in different folders share one copy.';

  { ---- Header, footer and footnote editor ---- }
  rsBtnBold = 'Bold';
  rsBtnItalic = 'Italic';
  rsBtnUnderline = 'Underline';
  rsBtnLeft = 'Left';
  rsBtnCentre = 'Centre';
  rsBtnRight = 'Right';
  rsBtnTable = 'Table';
  rsBtnPageNumber = 'Page number';
  rsBtnRevealCodes = 'Reveal Codes';
  rsPrintOn = 'Print on:';
  rsEveryPage = 'Every page';
  rsOddPages = 'Odd pages';
  rsEvenPages = 'Even pages';

  { ---- Document Settings dialog ---- }
  rsDocumentSettings = 'Document Settings';
  rsTitle = 'Title:';
  rsLegalFiling = 'Legal filing';
  rsFootnoteNumbers = '&Footnote numbers:';
  rsEndnoteNumbers = '&Endnote numbers:';
  rsLegalFilingHelp =
    'Turns Make It Fit off.  Some courts fix the font, the font size, ' +
    'the line spacing, the margins and even the word count of what is filed.';

  { ---- Graphic Properties dialog ---- }
  rsGraphicProperties = 'Graphic Properties';
  rsGraphicName = 'Graphic: %s';
  rsAnchorParagraph =
    'Anchor to paragraph (in the line of text, taking room there)';
  rsAnchorPage = 'Anchor to page (placed on the page; text runs over it)';
  rsAnchorFloat = 'Float beside the text (the text wraps around it)';
  rsFloatSide = 'Side:';
  rsHorizontalPosition = 'Horizontal position:';
  rsPosLeft = 'Left';
  rsPosCenter = 'Center';
  rsPosRight = 'Right';
  rsVerticalPosition = 'Vertical position:';
  rsPosTop = 'Top';
  rsPosMiddle = 'Middle';
  rsPosBottom = 'Bottom';
  rsWidth = 'Width:';
  rsGraphicWidthHelp =
    '"fit": a paragraph picture fills the width of the text; a floating ' +
    'picture takes 40 percent of it; a page picture ' +
    'is made as large as fits inside the text area of the page (for a label, '
    +
    'inside its margin).  Otherwise inches (1.5) or with a unit: 108pt, 3.8cm.';
  rsNotAWidth =
    'That is not a width.  Use "fit", or for example 1.5, 1.5", 108pt or 3.8cm.';

  { ---- First Line Indent dialog ---- }
  rsFirstLineIndentTitle = 'First Line Indent';
  rsFirstLineIndent = 'First line indent:';
  rsFirstLineIndentHelp =
    'inches (0.5), or with a unit: 36pt, 1.27cm, 12.7mm.  0 removes it; ' +
    'a negative amount hangs the first line out to the left.';
  rsIndentFromHere =
    'Every paragraph from here on (until another indent code)';
  rsNotALength =
    'That is not a length.  Use for example 0.5, 0.5", 36pt or 1.27cm.';

  { ---- Make It Fit dialog ---- }
  rsNotBelow = 'not below';
  rsFitOnePage = 'The document now takes 1 page.';
  rsFitPages = 'The document now takes %d pages.';
  rsFitPagesWanted = 'Number of pages wanted:';
  rsFitWhat = 'What may be adjusted:';
  rsFitFontSize = 'Font size (down to 70%)';
  rsFitPoints = 'points';
  rsFitLineSpacing = 'Line spacing (down to 90%)';
  rsFitLines = 'lines';
  rsFitSides = 'Left and right margins (down to 60%)';
  rsFitInches = 'inches';
  rsFitTopBottom = 'Top and bottom margins (down to 60%)';
  rsFitMarginNote = '(the margin minimum is for all four margins)';
  rsFitCourt = 'For a court filing, enter what the rules require, e.g. 12 points, 2 lines, 1 inch.';
  rsFitEnlarge = 'Enlarge the text when the document is too short';
  rsFitMinimumsBad =
    'Please enter the minimums as numbers (with a dot for decimals).';

  { ---- Page Numbering dialog ---- }
  rsPageNumbering = 'Page Numbering';
  rsPosition = 'Position:';
  rsNumbers = 'Numbers:';
  rsPageNumberingHelp =
    'The number is printed in the middle of the top or bottom margin.  ' +
    'Outside corner: on the right of odd pages and the left of even ones.';
  rsWholeDocumentCode = 'The whole document (a code at the very start)';
  rsFromThisPage = 'From this page on (a code at the cursor)';

  { ---- Pleading Paper dialog ---- }
  rsPleading = 'Pleading Paper';
  rsPleadingOn = 'Number the lines down the left margin of every page';
  rsPleadingLines = 'Numbered lines:';
  rsPleadingSpacing = 'Points between line numbers:';
  rsPleadingHelp =
    'A double line runs down the page beside the numbers and a single line ' +
    'right of the text.  Courts usually want 28 lines 24 points apart, a top margin of '
    + '1 inch and a left margin of about 1.5 inches.';
  rsPleadingGrid =
    'Set the text on the numbered lines (double spaced, nothing between paragraphs)';
  rsPleadingBad =
    'Please enter a whole number of lines from 1 to 200, and the points between '
    + 'them as a number above zero (with a dot for decimals).';

  { ---- Suppress dialog ---- }
  rsSuppress = 'Suppress';
  rsSuppressHelp =
    'On this page only, what you tick is not printed.  The page still ' +
    'counts, and the room of a header or footer goes to the text.  The code works '
    + 'on the page it is on when nothing comes before it there, otherwise on the next page.';
  rsSuppressHeaderA = 'Header &A';
  rsSuppressHeaderB = 'Header &B';
  rsSuppressFooterA = '&Footer A';
  rsSuppressFooterB = 'F&ooter B';
  rsSuppressPageNumber = '&Page number';
  rsSuppressAll = 'Ti&ck all';
  rsSuppressNone = 'Please tick at least one thing to suppress.';

  { ---- Paragraph Styles dialog ---- }
  rsBodyText = 'Body text';
  rsStyleNoCode = 'No style code: the document''s own formatting (File > Document '
    + 'settings) and the codes before the paragraph.';
  rsStyleSetsNothing = 'Sets nothing.';
  rsStyleBuiltIn = 'Built in: it can be reset, not deleted.';
  rsStyleApply = '&Apply';
  rsStyleNewFrom = '&New from paragraph...';
  rsStyleUpdate = '&Update to match paragraph';
  rsStyleRename = 'Rena&me...';
  rsStyleReset = '&Reset';
  rsStyleDelete = '&Delete';
  rsParagraphStyles = 'Paragraph Styles';
  rsStylesLabel = '&Styles:';
  rsStylesHelp = 'To change a style, format a paragraph that has it the way you '
    + 'want (with the Font, Paragraph and other Format commands), then choose '
    + 'Update to match paragraph.  Every paragraph with that style changes.  '
    + 'Edit > Undo takes back any change made here.';
  rsStyleName = 'Style name:';
  rsStyleNeedsName = 'A style needs a name.';
  rsStyleExists = 'There is already a style called "%s".';
  rsNewStyle = 'New Style';
  rsCursorBodyText = 'The paragraph at the cursor is body text.';
  rsCursorHasStyle = 'The paragraph at the cursor has the style "%s".';
  rsUpdateStyle = 'Update Style';
  rsUpdateStyleAsk = '%s  Make "%s" look like it, and give it that style?';
  rsRenameStyle = 'Rename Style';
  rsDeleteStyle = 'Delete Style';
  rsDeleteStyleAsk =
    'Delete the style "%s"?  Its paragraphs become body text.';

  { ---- View > Program language ---- }
  rsScreenFontsTitle = 'Screen Fonts';
  rsScreenFontReveal = 'Reveal Codes';
  rsScreenFontStatus = 'Status bar';
  rsScreenFontSample = '%s, %d pt';
  rsScreenFontIsDefault = '(default)';
  rsScreenFontChange = '&Change...';
  rsScreenFontBold = '&Bold';
  rsScreenFontDefault = '&Default';
  rsScreenFontsNote =
    'The document itself grows with the zoom (View menu); menus and ' +
    'dialogs follow the text size set for the whole computer.';
  rsUILanguageTitle = 'Program Language';
  rsUILanguagePrompt = 'Language of the menus, dialogs and messages:';
  rsUILanguageAuto = 'Same as the computer (%s)';
  rsUILanguageNote =
    'The menus, dialogs and messages change to the new language as soon ' +
    'as you choose OK.  The language of your documents does not change.';

implementation

end.
