unit CoreStrings;

{ Text from the core units that the user can see: error messages, the names
  of changes shown after Undo and Redo, reports from saving, printing,
  recovery and Make It Fit, the status bar's explanation of a property, and
  the names of built-in styles and label sheets.  The compiler writes them to
  corestrings.rsj; the windows' own text is in gui/uistrings.pas.

  Left in English on purpose: Reveal Codes labels ([BOLD ON], [TBL DEF:...]),
  the words of the file formats, and messages that only report a programming
  error.  See gui/uistrings.pas for notes to translators. }

{$I defines.inc}

interface

resourcestring
  { ---- Names of changes, shown after Undo and Redo ---- }
  rsUndoDelete = 'Delete';
  rsUndoReplaceAll = 'Replace all';
  rsUndoSmartQuote = 'Smart quote';
  rsUndoSmartenQuotes = 'Convert to smart quotes';
  rsUndoStraightenQuotes = 'Convert to straight quotes';
  rsUndoTyping = 'Typing';
  rsDocumentReadOnly = 'The document is read-only.';
  rsUndoNewParagraph = 'New paragraph';
  rsUndoDocumentSettings = 'Document settings';
  rsUndoNoteSeparator = 'Footnote separator';
  rsUndoDocumentDefaults = 'Document defaults';
  rsUndoChangeCode = 'Change code';
  rsUndoInsertCode = 'Insert code';
  rsUndoPageNumbering = 'Page numbering';
  rsUndoPleading = 'Pleading paper';
  rsUndoInsertGraphic = 'Insert graphic';
  rsUndoInsertFootnote = 'Insert footnote';
  rsUndoInsertEndnote = 'Insert endnote';
  rsUndoInsertPageNumber = 'Insert page number';
  rsUndoPageBreak = 'Page break';
  rsUndoFillLabels = 'Fill labels';
  rsUndoColumnBreak = 'Column break';
  rsUndoHorzLine = 'Horizontal line';
  rsUndoFormatting = 'Formatting';
  rsUndoNormalize = 'Normalize';
  rsUndoParagraphFormat = 'Paragraph format';
  rsUndoFirstLineIndent = 'First line indent';
  rsUndoParagraphStyle = 'Paragraph style';
  rsUndoNewStyle = 'New style';
  rsUndoUpdateStyle = 'Update style';
  rsUndoRenameStyle = 'Rename style';
  rsUndoResetStyle = 'Reset style';
  rsUndoDeleteStyle = 'Delete style';
  rsUndoBulletedList = 'Bulleted list';
  rsUndoBodyText = 'Body text';
  rsUndoNumberedList = 'Numbered list';
  rsUndoListLevel = 'List level';
  rsUndoListNumbering = 'List numbering';
  rsUndoOutlineStyle = 'Outline style';
  rsUndoCreateTable = 'Create table';
  rsUndoInsertRow = 'Insert row';
  rsUndoDeleteRow = 'Delete row';
  rsUndoDeleteTable = 'Delete table';
  rsUndoInsertColumn = 'Insert column';
  rsUndoDeleteColumn = 'Delete column';
  rsUndoCellLines = 'Cell lines';
  rsUndoJoinCells = 'Join cells';
  rsUndoSplitCell = 'Split cell';
  rsUndoPaste = 'Paste';
  rsUndoSpelling = 'Spelling';
  rsUndoSpellingChangeAll = 'Spelling: change all';
  rsUndoMakeItFit = 'Make It Fit';

  { ---- Error messages ---- }
  rsErrThePackageHasNoPartS = 'The package has no part "%s"';
  rsErrThePackageHasNoManifestXml = 'The package has no manifest.xml';
  rsErrManifestXmlHasTheWrongRoot = 'manifest.xml has the wrong root element';
  rsErrManifestXmlHasNoValidFormat =
    'manifest.xml has no valid format version';
  rsErrThePackageIsMissingS = 'The package is missing "%s"';
  rsErrFileNotFoundS = 'File not found: %s';
  rsErrCannotWriteSToTheDisk = 'Cannot write %s to the disk';
  rsErrCannotKeepThePreviousVersionOf =
    'Cannot keep the previous version of %s';
  rsErrCannotWriteS = 'Cannot write %s';
  rsErrCannotReplaceS = 'Cannot replace %s';
  rsErrTheFolderSIsNotAvailable =
    'The folder %s is not available (is the drive connected?)';
  rsErrThereIsNothingToPrint = 'There is nothing to print.';
  rsErrNoOutputFileWasChosen = 'No output file was chosen.';
  rsErrNoPrintCommandLpAndNo =
    'No print command (lp) and no PDF viewer were found.';
  rsErrWindowsHasNoProgramToPrint =
    'Windows has no program to print or open PDF files.';
  rsErrIndentsCannotBeNegative = 'Indents cannot be negative';
  rsErrANegativeFirstLineIndentCannot =
    'A negative first-line indent cannot be larger than the left indent';
  rsErrInvalidParagraphSpacing = 'Invalid paragraph spacing';
  rsErrInvalidLineHeight = 'Invalid line height';
  rsErrInvalidPleading = 'Invalid pleading paper code';
  rsErrABuiltInStyleCannotBe = 'A built-in style cannot be deleted';
  rsErrTheMarginsLeaveNoRoomFor =
    'The margins leave no room for text on that paper';
  rsErrATableCannotGoInsideAnother = 'A table cannot go inside another table';
  rsErrTheCaretIsNotInA = 'The caret is not in a table';
  rsErrSelectCellsInsideOneTableTo =
    'Select cells inside one table to join them';
  rsErrOnlyCellsSideBySideIn =
    'Only cells side by side in one row can be joined';
  rsErrThereIsNoCellToThe = 'There is no cell to the right to join with';
  rsErrThisCellIsNotJoined = 'This cell is not joined';
  rsErrExpectedASRootElement = 'Expected a <%s> root element';
  rsErrSHasNoValidFormatVersion = '<%s> has no valid format version';
  rsErrInvalidFormatVersionD = 'Invalid format version %d';
  rsErrInvalidTableDefinition = 'Invalid table definition';
  rsErrToggleOnMustBeTrueOr = 'Toggle "on" must be true or false';
  rsErrInvalidFontSizeValue = 'Invalid font size value';
  rsErrFontSizeModeMustBeAbsolute =
    'Font size mode must be absolute or relative';
  rsErrUnknownParagraphAlignment = 'Unknown paragraph alignment';
  rsErrInvalidIndent = 'Invalid indent';
  rsErrInvalidTabStops = 'Invalid tab stops';
  rsErrStyleCodeWithoutAStyle = 'Style code without a style';
  rsErrInvalidListCode = 'Invalid list code';
  rsErrInvalidListStart = 'Invalid list start';
  rsErrInvalidListScheme = 'Invalid list scheme';
  rsErrInvalidPageSetup = 'Invalid page setup';
  rsErrInvalidColumnsCode = 'Invalid columns code';
  rsErrInvalidCellCode = 'Invalid cell code';
  rsErrInvalidPictureReference = 'Invalid picture reference';
  rsErrInvalidPicturePosition = 'Invalid picture position';
  rsErrDirectionMustBeLtrOrRtl = 'Direction must be ltr or rtl';
  rsErrAHeaderOrFooterMustBe = 'A header or footer must be A or B';
  rsErrUnknownHeaderOrFooterOccurrence = 'Unknown header or footer occurrence';
  rsErrInvalidNewPageNumber = 'Invalid new page number';
  rsErrInvalidPageNumbering = 'Invalid page numbering';
  rsErrAPictureInTheDocumentCannot =
    'A picture in the document cannot be read';
  rsErrInvalidBaseFontSize = 'Invalid base font size';
  rsErrInvalidDefaultDirection = 'Invalid default direction';
  rsErrInvalidDefaultAlignment = 'Invalid default alignment';
  rsErrInvalidDefaultTabStops = 'Invalid default tab stops';
  rsErrInvalidParagraphOrPageDefaults = 'Invalid paragraph or page defaults';
  rsErrStylesXmlHasNoDefaultsElement = 'styles.xml has no <defaults> element';
  rsErrInvalidLabelOrEnvelopeDefinition =
    'Invalid label or envelope definition';
  rsErrParagraphStyleWithoutAnId = 'Paragraph style without an id';
  rsErrTheWordPerfectFileHasNoDocument =
    'The WordPerfect file has no document area';
  rsErrNotAWordPerfectDocument = 'Not a WordPerfect document';
  rsErrThisWordPerfectFileIsNotA = 'This WordPerfect file is not a document';
  rsErrThisWordPerfectFileIsPasswordProtected =
    'This WordPerfect file is password-protected';
  rsErrTheFileHasNoS = 'The file has no %s';
  rsErrSIsNotValidXMLS = '%s is not valid XML (%s)';
  rsErrNotAnOpenDocumentFileNoMimetype =
    'Not an OpenDocument file (no mimetype entry)';
  rsErrNotAnOpenDocumentFile = 'Not an OpenDocument file';
  rsErrContentXmlHasNoOfficeBody = 'content.xml has no office:body';
  rsErrThisOpenDocumentFileIsNotA =
    'This OpenDocument file is not a text document';
  rsErrNotAWordDocumentNoWord = 'Not a Word document (no word/document.xml)';
  rsErrDocumentXmlHasNoWBody = 'document.xml has no w:body';
  rsErrSHasNoFunctionS = '%s has no function %s.';
  rsErrTheDictionarySWasNotFound = 'The dictionary %s was not found.';
  rsErrTheDictionarySCouldNotBe = 'The dictionary %s could not be loaded.';
  rsErrNotAReadablePNGOrJPEG = 'Not a readable PNG or JPEG picture';
  rsErrAPOSTNETBarcodeNeeds59 = 'A POSTNET barcode needs 5, 9 or 11 digits.';

  { ---- Saving, opening and recovery ---- }
  rsErrManifestNotXml = 'manifest.xml is not valid XML: %s';
  rsErrPackageVersion =
    'The package uses format version %d; this program reads up to %d';
  rsErrPartDamaged =
    '"%s" is damaged: its checksum does not match the manifest';
  rsErrNotAPackage = 'Not a valid package: %s';
  rsErrReadBackDisk =
    '%s did not read back as it was written; the disk may be full or failing';
  rsErrPartUnreadable = 'A part of the package cannot be read';
  rsErrNotReadBack =
    'The document did not read back correctly, so it was not saved (%s)';
  rsErrNotSameText =
    'The document did not read back with the same text, so it was not saved';
  rsSalvagedLines =
    '%d damaged line(s) of the document were left out or patched.';
  rsSalvagedLinesNoPictures =
    '%d damaged line(s) of the document were left out or patched, ' +
    'and the pictures were left out.';
  rsSalvagedTextOnly =
    'Only the text could be recovered; the formatting was lost.';
  rsRepairedBlocks =
    '%d damaged block(s) of %d were rebuilt from the recovery data.';
  rsRepairedIndex = 'The file''s index was damaged; it was rebuilt.';
  rsTooDamaged =
    '%d of %d blocks are damaged, more than the recovery data can rebuild';
  rsNoRecoveryData = 'the file has no usable recovery data';
  rsNotRepairedSalvaged = 'It could not be repaired (%s). %s';
  rsNotRepaired = '%s (it could not be repaired: %s)';
  rsErrMalformedXml = 'Malformed XML: %s';
  rsErrFileVersion =
    'The file uses format version %d; this program reads up to %d';
  rsErrUnknownToggle = 'Unknown toggle name "%s"';
  rsErrStyleNumber = 'Invalid number in styles: %s';
  rsErrWpdVersion =
    'This WordPerfect version is not supported. Save the file as ' +
    'WordPerfect 5.1 (or as OpenDocument) from WordPerfect first.';

  { ---- Editing ---- }
  rsErrColumnsDef =
    'Columns need a count from 1 to %d and a gap that is not negative';
  rsErrTableSize = 'A table needs 1 to %d columns and 1 to 1000 rows';
  rsErrTableMaxColumns = 'A table can have at most %d columns';
  rsErrTableWidths = 'The table needs %d column widths of at least 1 point';

  { ---- Printing ---- }
  rsErrPrintFormat =
    'OpenWP cannot print to a %s file; choose PDF or PostScript.';
  rsErrPagesNeedGs =
    'Printing only some pages to a file needs Ghostscript (gs).  ' +
    'Install it, or print all pages.';
  rsErrCannotWriteMsg = 'Cannot write %s: %s';
  rsPrintedTo = 'Printed to %s.';
  rsErrPsNeedsTool =
    'Printing to a PostScript file needs pdftops (poppler-utils) or Ghostscript.';
  rsErrPrintCommand = 'The print command failed: %s';
  rsErrQueueNoPdf =
    'This printer queue cannot take PDF files (%s) and no PDF-to-PostScript ' +
    'converter was found.';
  rsErrQueueNoPdfHelp =
    'Install cups-filters, or poppler-utils (pdftops), or ghostscript.';
  rsErrPsConversion = 'Converting the PDF to PostScript failed: %s';
  rsErrTextOnlyQueue =
    'The printer "%s" accepts neither PDF nor PostScript; it is probably a ' +
    'text-only or braille queue.  Choose a different printer.';
  rsSentToPrinter = 'Sent to printer %s.';
  rsSentToDefault = 'Sent to the default printer.';
  { The program tells these two apart from the others: keep each one distinct. }
  rsOpenedInViewer =
    'No print command was found, so the PDF was opened in your PDF viewer: ' +
    'print it from there.';
  rsOpenedWindows =
    'No program is set to print PDF files, so the PDF was opened: print it from there.';
  rsSentToPrinterProgram = 'Sent to printer %s through your PDF program.';
  rsSentToDefaultProgram =
    'Sent to the default printer through your PDF program.';
  rsErrNoTrueTypeFont =
    'No TrueType font is installed that can be used for "%s".';

  { ---- Spelling ---- }
  rsHunspellNotFoundWindows =
    'The Hunspell library (libhunspell.dll) was not found next to the program.';
  rsHunspellNotFound =
    'The Hunspell library was not found.  Install it with your package ' +
    'manager (for example the package libhunspell-1.7-0).';
  rsSpellHeaderA = 'Header A';
  rsSpellHeaderB = 'Header B';
  rsSpellFooterA = 'Footer A';
  rsSpellFooterB = 'Footer B';
  rsSpellFootnote = 'Footnote %d';

  { ---- Make It Fit ---- }
  rsFitBadFontSize =
    'The smallest font size must be between 4 and 200 points.';
  rsFitBadLineSpacing =
    'The smallest line spacing must be above 0 and at most 10.';
  rsFitBadMargin = 'The smallest margin must be between 0 and 6 inches.';
  rsFitAndOthers = ', and others';
  rsFitUnchanged = ' (unchanged)';
  rsFitFontSize = 'Font size';
  rsFitLineSpacing = 'Line spacing';
  rsFitSideMargins = 'Left and right margins';
  rsFitEndMargins = 'Top and bottom margins';
  rsFitOnePage = '1 page';
  rsFitPages = '%d pages';
  rsFitLegal = 'Make It Fit is turned off for legal filings, whose court rules '
    + 'may fix the font, the font size, the line spacing, the margins and ' +
    'the word count.';
  rsFitLegalHow =
    'To use it anyway, clear "Legal filing" in File > Document settings.';
  rsFitLabels = 'Make It Fit is not available for labels and envelopes.';
  rsFitNothingChosen = 'Choose at least one thing to adjust.';
  { In the next ones each %s is a number of pages: rsFitOnePage or rsFitPages. }
  rsFitAlreadyFits = 'The document already fits in %s (it takes %s).';
  rsFitCannotFit =
    'Even with every chosen adjustment at its limit (or its minimum) the ' +
    'document still needs %s, not %s.';
  rsFitCannotEnlarge =
    'The text cannot be enlarged without needing more than %s.';
  rsFitDone = 'The document now takes %s (was %s).';
  rsFitEnlarged = 'The text was enlarged: the document now takes %s (was %s).';

  { ---- Status bar: where a property's value comes from ---- }
  rsPropBold = 'Bold';
  rsPropItalic = 'Italic';
  rsPropUnderline = 'Underline';
  rsPropSuperscript = 'Superscript';
  rsPropBlockProtect = 'Block Protect';
  rsPropFont = 'Font';
  rsPropSize = 'Size';
  rsPropLanguage = 'Language';
  rsPropDirection = 'Direction';
  rsPropAlignment = 'Alignment';
  rsPropIndents = 'Indents';
  rsPropSpacing = 'Spacing';
  rsPropLineHeight = 'Line height';
  rsPropTabs = 'Tabs';
  rsPropPage = 'Page';
  rsPropGraphic = 'Graphic';
  rsPropList = 'List';
  rsPropColumns = 'Columns';
  rsPropTable = 'Table';
  rsExplainDefault = ', document default';
  rsExplainSetBy = ', set by [%s] (id %d)';
  rsExplainGone = ', set by a code that no longer exists';

  { ---- Page numbering positions (Page Numbering window) ---- }
  rsPosNone = 'None';
  rsPosTopLeft = 'Top left';
  rsPosTopCenter = 'Top center';
  rsPosTopRight = 'Top right';
  rsPosTopOutside = 'Top, outside corner';
  rsPosBottomLeft = 'Bottom left';
  rsPosBottomCenter = 'Bottom center';
  rsPosBottomRight = 'Bottom right';
  rsPosBottomOutside = 'Bottom, outside corner';

  { ---- Built-in paragraph styles: the names new documents give them ---- }
  rsStyleTitle = 'Title';
  rsStyleHeading1 = 'Heading 1';
  rsStyleHeading2 = 'Heading 2';
  rsStyleHeading3 = 'Heading 3';
  rsStyleQuote = 'Quote';

  { ---- Label sheets and envelopes ---- }
  rsSheetOL100 = 'OL100 mailing labels, 4" x 1.32", 14 per sheet';
  rsSheetOL25 = 'OL25 return address labels, 1.75" x 0.5", 80 per sheet';
  rsSheetOL125 = 'OL125 shipping labels, 4" x 2", 10 per sheet';
  rsSheetOL125Half = 'OL125 shipping labels, half sheet (1 column, 5 labels)';
  rsSheetEnvelope10 = '#10 envelope, 4 1/8" x 9 1/2"';
  rsReturnAddress = 'Return address';
  rsMailingAddress = 'Mailing address';

implementation

end.
