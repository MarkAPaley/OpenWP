unit MainForm;

{ The main window: menus, the normal view, the Reveal Codes pane and a status
  bar that says where the formatting at the caret comes from. }

{$I defines.inc}

interface

uses
  Classes, SysUtils, Forms, Controls, Graphics, Dialogs, Menus, ComCtrls,
  ExtCtrls, StdCtrls, LCLType, Clipbrd, PlatformKeys, DocumentTokens, Formatting, DocumentModel,
  StrUtils, Types, AppInfo, EditCommands, Editor, RevealCodes, DocPackage, EditorViews,
  FieldsDialog, TableDialogs, TextWindow, LegalTexts, ContentDialog, PdfExport, OdfFormat, WpdFormat, SheetForms, WpImage, IntfGraphics, PostNet, BuiltinFonts, FindDialog, Printing, TextFormat, DocxFormat, DocxExport, Settings, PrintDialog, NativePrintDialog, FontDialog, GraphicDialog,
  MakeFit, MakeFitDialog, IndentDialog, TimedBackup, BackupDialog, DocumentInfo,
  PageNumDialog, PleadingDialog, SpellWords, SpellCheck, Hunspell, SpellDialog, SpecialCharDialog, AboutDialog, LineDialog, DocSettingsDialog, NoteSepDialog, DesktopShortcut, SettingsEditor, UILanguageDialog, OpenDocuments, StatusLine, ScreenFontsDialog, DialogFit, SystemPaper, SystemLocale, ParagraphStyles, StylesDialog, UIStrings, CoreStrings, UITranslation, UILanguage, SampleFiles;

type
  TMainForm = class(TForm)
  private
    FAddressFont: string;           { [Fonts] AddressFont as written; '' = built-in }
    FBackupFailed: Boolean;         { the last timed backup failed (reported once) }
    { Backups: timed copies while there are unsaved changes, and previous
      versions kept when saving. }
    FBackupMinutes, FVersions: Integer;
    FBackupTimer: TTimer;
    FCodes: TRevealView;
    FCopies: Integer;
    FCopyFailed: Boolean;           { the copy failed already this session }
    FCopyFolder: string;            { a copy of every save goes here; '' = none }
    FDateCapitals: Boolean;         { Insert > Date in capitals ([Insert] DateCapitals) }
    FDateFormat: string;            { Insert > Date; FormatDateTime's format }
    FDateFormatSetting: string;     { [Insert] DateFormat as written; auto = the region's }
    FDateSettings: TFormatSettings; { the region's month and day names }
    FDirtySince: TDateTime;         { when those changes began }
    FDoc: TDocument;
    FEditor: TEditor;
    FFileName: string;
    FFindForm: TFindForm;
    FFit: TFitOptions;
    FFitAsked: Boolean;
    FFontPlace: TFontDialogPlace;
    FHBar, FVBar: TScrollBar;
    FLanguage: string;              { new documents' language tag (en-GB) }
    FLanguageSetting: string;       { [Document] Language as written; auto = the region's }
    FLastDir: string;
    FLastFamily, FLastSize: string;
    FMenuEdit: TMenuItem;
    FMiAddressFont: TMenuItem;      { Labels > Use address font; names the font }
    FMiShowCodes, FMiPage, FMiPageWidth: TMenuItem;
    FMiSmartQuotes: TMenuItem;      { Format > Quotes > Smart quotes as you type }
    FMiStyle: TMenuItem;            { Format > Paragraph style, one item per style }
    FMiUndo, FMiRedo: TMenuItem;
    FModified: Boolean;
    FNoteCodes: Boolean;
    FNoteL, FNoteT: Integer;
    FNotePlaced: Boolean;       { FNoteL and FNoteT were saved }
    FNoteW, FNoteH: Integer;
    { The window notes, headers and footers are edited in ([NoteEditor]):
      the zoom chosen there for footnotes and endnotes (0: the document's),
      whether it shows Reveal Codes, its size in design pixels and its
      place on the desktop in screen pixels. }
    FNoteZoom: array[Boolean] of Integer;    { [False] footnotes, [True] endnotes }
    FPaper: string;                 { new documents' paper: letter, a4 or legal }
    FPaperSetting: string;          { [Page] DefaultPaper as written; auto = the system's }
    FPopup: TPopupMenu;             { the document's right-click menu }
    FPopupCodePara, FPopupCodeItem, FPopupCodeElement: Integer;   { Reveal Codes }
    FPopupPara: Integer;
    FPopupSuggestions: TWordList;
    FPopupWord: TSpellWord;         { the misspelled word it was opened on }
    FPrinter: string;
    FReadOnly: Boolean;              { open in another window: look, don't touch }
    FReadOnlyExplained: Boolean;
    FRevealFont, FStatusFont: TScreenFont;   { View > Screen fonts }
    FSettings: TAppSettings;
    FSkipCapitals: Boolean;
    FSpellChoice: string;           { the one chosen in the Spelling window; '' = the region's }
    FSpeller: THunspellSpeller;
    { Spelling: the dictionary is loaded at the first check and kept. }
    FSpellForm: TSpellForm;
    FSpellLanguage: string;         { the dictionary in use }
    FSpellSession: TSpellSession;
    FSpellSkipped: TStringList;     { Skip all, until the program closes }
    FSplitter: TSplitter;
    FStatus: TStatusLine;
    FStyleMenuRevision: Integer;    { FDoc.StylesRevision when FMiStyle was built }
    FSuggestedName: string;         { for Save As, when there is no file name }
    FUnbackedChanges: Boolean;      { changed since the last timed backup }
    FView: TDocumentView;
    FViewPanel: TPanel;
    { The welcome document is shown, untouched: a change of language
      shows it again in the new one. }
    FWelcome: Boolean;
    function AddItem(AParent: TMenuItem; const ACaption: string;
      AHandler: TNotifyEvent; AKey: Word = 0; AShift: TShiftState = []): TMenuItem;
    procedure AddPopupEditItems(AMenu: TMenuItem);
    procedure AppException(Sender: TObject; E: Exception);
    procedure ApplyAddressFont;
    procedure ApplyAppDefaults;
    procedure ApplyScreenFonts;
    procedure ApplySheet(const AForm: TSheetForm);
    function AskColumns(var ADef: TColumnDef): Boolean;
    function AskGridSheet(const ACaption: string; var AValues: array of string;
      out AForm: TSheetForm): Boolean;
    function AskPageSetup(var ASetup: TPageSetup): Boolean;
    function BackupDir: string;
    procedure BackupTick(Sender: TObject);
    procedure BuildMenus;
    procedure BuildSampleDocument;
    procedure ChangeUILanguage(const ASetting: string);
    procedure ChangeUILanguageQueued(Data: PtrInt);
    procedure CheckBackupsOnStart(Data: PtrInt);
    procedure CodesContextPopup(Sender: TObject; MousePos: TPoint; var Handled: Boolean);
    function ConfirmDiscard: Boolean;
    function CurrentFactor: Double;
    function DefaultPage: TPageSetup;
    procedure DoAbout(Sender: TObject);
    procedure DoAlignCenter(Sender: TObject);
    procedure DoAlignJustify(Sender: TObject);
    procedure DoAlignLeft(Sender: TObject);
    procedure DoAlignRight(Sender: TObject);
    procedure DoBackupSettings(Sender: TObject);
    procedure DoBlockProtect(Sender: TObject);
    procedure DoBold(Sender: TObject);
    procedure DoBulletList(Sender: TObject);
    procedure DoCellLines(Sender: TObject);
    procedure DoCenterPage(Sender: TObject);
    procedure DoColumnBreak(Sender: TObject);
    procedure DoColumnLeft(Sender: TObject);
    procedure DoColumnRight(Sender: TObject);
    procedure DoColumns(Sender: TObject);
    procedure DoConvertQuotes(Sender: TObject);
    procedure DoCopy(Sender: TObject);
    procedure DoCreateTable(Sender: TObject);
    procedure DocumentReplaced;
    procedure DoCustomLine(Sender: TObject);
    procedure DoCut(Sender: TObject);
    procedure DoDeleteColumn(Sender: TObject);
    procedure DoDeleteRow(Sender: TObject);
    procedure DoDeleteTable(Sender: TObject);
    procedure DoDesktopShortcut(Sender: TObject);
    procedure DoDocumentInfo(Sender: TObject);
    procedure DoDocumentSettings(Sender: TObject);
    procedure DoEditFootnote(Sender: TObject);
    procedure DoEditSettings(Sender: TObject);
    procedure DoEditStyles(Sender: TObject);
    procedure DoEmDash(Sender: TObject);
    procedure DoEnDash(Sender: TObject);
    procedure DoEndnote(Sender: TObject);
    procedure DoEndnotePlacement(Sender: TObject);
    procedure DoEnvelope(Sender: TObject);
    procedure DoExportDocx(Sender: TObject);
    procedure DoExportOdt(Sender: TObject);
    procedure DoExportPdf(Sender: TObject);
    procedure DoExportText(Sender: TObject);
    procedure DoExportWpd(Sender: TObject);
    procedure DoFillLabels(Sender: TObject);
    procedure DoFind(Sender: TObject);
    procedure DoFindNext(Sender: TObject);
    procedure DoFindPrevious(Sender: TObject);
    procedure DoFindStep(ABackward: Boolean);
    procedure DoFirstLineIndent(Sender: TObject);
    procedure DoFont(Sender: TObject);
    procedure DoFootnote(Sender: TObject);
    procedure DoGraphicProperties(Sender: TObject);
    procedure DoHardHyphen(Sender: TObject);
    procedure DoHardSpace(Sender: TObject);
    procedure DoHeaderFooter(Sender: TObject);
    procedure DoHorizontalLine(Sender: TObject);
    procedure DoIndentLess(Sender: TObject);
    procedure DoIndentMore(Sender: TObject);
    procedure DoInsertDate(Sender: TObject);
    procedure DoInsertGraphic(Sender: TObject);
    procedure DoInsertPageGraphic(Sender: TObject);
    procedure DoInsertSymbol(Sender: TObject);
    procedure DoItalic(Sender: TObject);
    procedure DoJoinCells(Sender: TObject);
    procedure DoLabelsCustom(Sender: TObject);
    procedure DoLabelsOL100(Sender: TObject);
    procedure DoLabelsOL125(Sender: TObject);
    procedure DoLabelsOL125Half(Sender: TObject);
    procedure DoLabelsOL25(Sender: TObject);
    procedure DoLanguage(Sender: TObject);
    procedure DoLicense(Sender: TObject);
    procedure DoListBody(Sender: TObject);
    procedure DoListLevelIn(Sender: TObject);
    procedure DoListLevelOut(Sender: TObject);
    procedure DoListScheme(Sender: TObject);
    procedure DoListStart(Sender: TObject);
    procedure DoLtr(Sender: TObject);
    procedure DoMakeItFit(Sender: TObject);
    procedure DoNew(Sender: TObject);
    procedure DoNewPageNumber(Sender: TObject);
    procedure DoNormalize(Sender: TObject);
    procedure DoNormalPages(Sender: TObject);
    procedure DoNoteSeparator(Sender: TObject);
    procedure DoNumberList(Sender: TObject);
    procedure DoOpen(Sender: TObject);
    procedure DoOpenSample(Sender: TObject);
    procedure DoPageBreak(Sender: TObject);
    procedure DoPageNumbering(Sender: TObject);
    procedure DoPageSetupAll(Sender: TObject);
    procedure DoPageSetupHere(Sender: TObject);
    procedure DoPageWidth(Sender: TObject);
    procedure DoParagraph(Sender: TObject);
    procedure DoPaste(Sender: TObject);
    procedure DoPleading(Sender: TObject);
    procedure DoPopupAddWord(Sender: TObject);
    procedure DoPopupDeleteCode(Sender: TObject);
    procedure DoPopupEditCode(Sender: TObject);
    procedure DoPopupEditNote(Sender: TObject);
    procedure DoPopupSuggestion(Sender: TObject);
    procedure DoPostalFont(Sender: TObject);
    procedure DoPostNet(Sender: TObject);
    procedure DoPrint(Sender: TObject);
    procedure DoPrivacy(Sender: TObject);
    procedure DoProgramFolder(Sender: TObject);
    procedure DoQuit(Sender: TObject);
    procedure DoRedo(Sender: TObject);
    procedure DoRowAbove(Sender: TObject);
    procedure DoRowBelow(Sender: TObject);
    procedure DoRtl(Sender: TObject);
    procedure DoSave(Sender: TObject);
    procedure DoSaveAs(Sender: TObject);
    procedure DoScreenFonts(Sender: TObject);
    procedure DoSelectAll(Sender: TObject);
    procedure DoSettingsFolder(Sender: TObject);
    procedure DoSmartQuotes(Sender: TObject);
    procedure DoSoftHyphen(Sender: TObject);
    procedure DoSpecialChar(Sender: TObject);
    procedure DoSpelling(Sender: TObject);
    procedure DoSplitCell(Sender: TObject);
    procedure DoStyleItem(Sender: TObject);
    procedure DoSuperscript(Sender: TObject);
    procedure DoSuppressPageNumber(Sender: TObject);
    procedure DoTableFormat(Sender: TObject);
    procedure DoTabStops(Sender: TObject);
    procedure DoToggleCodes(Sender: TObject);
    procedure DoTogglePage(Sender: TObject);
    procedure DoUILanguage(Sender: TObject);
    procedure DoUnderline(Sender: TObject);
    procedure DoUndo(Sender: TObject);
    procedure DoZoomIn(Sender: TObject);
    procedure DoZoomOut(Sender: TObject);
    procedure DoZoomReset(Sender: TObject);
    procedure EditCodeRequested(Sender: TObject; AParagraph, AElement: Integer);
    procedure EditFootnoteAt(AParagraph, AElement: Integer);
    procedure EditHeaderFooterAt(AParagraph, AElement: Integer);
    { EditContent with the window's settings from OpenWP.ini, which it
      keeps up to date: AEndnote picks the remembered zoom of a note
      (headers and footers always start at the document's zoom). }
    function EditInWindow(const ACaption: string; AKind: TContentKind; AEndnote: Boolean;
      AContent: TDocument; var AOccurrence: THFOccurrence; out AResult: TDocument): Boolean;
    procedure EditLabelSheet;
    procedure EditorCaretChanged(Sender: TObject);
    procedure EditorDocumentChanged(Sender: TObject);
    procedure EndSpelling;
    procedure FindCommand(Sender: TObject; ACommand: TFindCommand);
    procedure FormClose(Sender: TObject; var CloseAction: TCloseAction);
    procedure FormCloseQuery(Sender: TObject; var CanClose: Boolean);
    procedure FormDropFiles(Sender: TObject; const FileNames: array of string);
    function GuessPostalDigits: string;
    procedure InsertGraphicFile(const APlace: TImagePlacement);
    function InsertGraphicFromFile(const AFileName: string;
      const APlace: TImagePlacement): Boolean;
    procedure LoadSettings;
    function LoadSpeller(const AName: string): Boolean;
    procedure LoadWindowPlace;
    function NeedTable: Boolean;
    procedure OfferShortcut;
    procedure OpenFile(const AFileName: string);
    function OpenFilter: string;
    function OtherWindowActive(out AField: TCustomEdit): Boolean;
    procedure PageSetupDialog(AWholeDocument: Boolean);
    function PersonalDictionaryFile: string;
    function PopupItem(AParent: TMenuItem; const ACaption: string; AHandler: TNotifyEvent;
      AEnabled: Boolean = True; AKey: Word = 0; AShift: TShiftState = []): TMenuItem;
    procedure QueueUILanguage;
    procedure ReadOnlyRefused;
    procedure RebuildStyleMenu;
    procedure RememberFolder(const AFileName: string);
    procedure ReportError(const AMessage: string; E: Exception);
    function RevealDefault: TScreenFont;
    function RunDialog(ADialog: TOpenDialog): Boolean;
    procedure SaveSettings;
    function SaveTo(const AFileName: string): Boolean;
    function ScreenFactor: Double;
    procedure SetReadOnly(AValue: Boolean);
    function SettingNumber(const ASection, AKey: string; ADefault: Double): Double;
    function SheetStatus: string;
    procedure ShowPopup(AView: TEditorControl; MousePos: TPoint);
    procedure SpellCommand(Sender: TObject; ACommand: TSpellCommand);
    function SpellingForPopup(out AWord: TSpellWord; out AParagraph: Integer): Boolean;
    procedure SpellNext;
    function SpellOptions: TSpellWordOptions;
    procedure UpdateCaption;
    procedure UpdateEditMenu(Sender: TObject);
    procedure UpdateStatus;
    procedure ViewContextPopup(Sender: TObject; MousePos: TPoint; var Handled: Boolean);
    { A double click on a footnote or endnote in the document. }
    procedure ViewEditNote(Sender: TObject; AParagraph, AElement: Integer);
    function WritePdf(const ATarget: string): Integer;
    procedure ZoomChanged(Sender: TObject);

  public
    constructor Create(TheOwner: TComponent); override;
    procedure OpenOnStart(const AFileName: string);
    destructor Destroy; override;
  end;

implementation

uses
  OwnedObjects;

function U8(const S: UnicodeString): string;
begin
  Result := string(UTF8Encode(S));
end;

const
  MinWindowWidth = 400;
  MinWindowHeight = 300;

{ "auto" or nothing: the computer decides. }
function IsAuto(const S: string): Boolean;
begin
  Result := (Trim(S) = '') or SameText(Trim(S), 'auto');
end;

function NumText(V: Double): string;
begin
  Result := string(UTF8Encode(FormatNumber(V)));
end;

function ParseNum(const S: string; out V: Double): Boolean;
begin
  Result := TryParseNumber(UTF8Decode(S), V);
end;

{ ---- menus ---- }

function TMainForm.AddItem(AParent: TMenuItem; const ACaption: string;
  AHandler: TNotifyEvent; AKey: Word; AShift: TShiftState): TMenuItem;
begin
  Result := TMenuItem.Create(Self);
  Result.Caption := ACaption;
  Result.OnClick := AHandler;
  if AKey <> 0 then
    Result.ShortCut := CommandShortCut(AKey, AShift);
  AParent.Add(Result);
end;

{ Uses the address font the settings name when it is installed, otherwise the
  built-in Liberation Sans; the menu item shows which.  The document is laid
  out again when the font changed (after Help > Edit settings file). }
procedure TMainForm.ApplyAddressFont;
var
  Before: UnicodeString;
  I: Integer;
begin
  Before := AddressFont;
  { The font's own spelling ("Postal Address"), however the file writes it. }
  I := -1;
  if FAddressFont <> '' then
    I := Screen.Fonts.IndexOf(FAddressFont);
  if I >= 0 then
    SetAddressFont(UTF8Decode(Screen.Fonts[I]))
  else
    SetAddressFont('');
  FMiAddressFont.Caption := Format(rsMenuAddressFontNamed, [UTF8Encode(AddressFont)]);
  if AddressFont <> Before then
  begin
    FView.DocumentChanged;
    FCodes.DocumentChanged;
  end;
end;

procedure TMainForm.BuildMenus;
var
  Bar: TMainMenu;
  M, Sub: TMenuItem;
  S: string;

  function Top(const ACaption: string): TMenuItem;
  begin
    Result := TMenuItem.Create(Self);
    Result.Caption := ACaption;
    Bar.Items.Add(Result);
  end;

begin
  Bar := TMainMenu.Create(Self);
  Menu := Bar;

  M := Top(rsMenuFile);
  AddItem(M, rsMenuNew, @DoNew, VK_N, [ssCtrl]);
  AddItem(M, rsMenuOpen, @DoOpen, VK_O, [ssCtrl]);
  AddItem(M, rsMenuSave, @DoSave, VK_S, [ssCtrl]);
  AddItem(M, rsMenuSaveAs, @DoSaveAs);
  AddItem(M, rsMenuExportOdt, @DoExportOdt);
  AddItem(M, rsMenuExportDocx, @DoExportDocx);
  AddItem(M, rsMenuExportWpd, @DoExportWpd);
  AddItem(M, rsMenuExportText, @DoExportText);
  AddItem(M, rsMenuExportPdf, @DoExportPdf);
  AddItem(M, rsMenuPrint, @DoPrint, VK_P, [ssCtrl]);
  AddItem(M, '-', nil);
  AddItem(M, rsMenuDocumentInfo, @DoDocumentInfo);
  AddItem(M, rsMenuDocumentSettings, @DoDocumentSettings);
  AddItem(M, rsMenuBackupSettings, @DoBackupSettings);
  { A Store install has its own Start menu entry and no shortcut can start
    it, and macOS has none (DesktopShortcut), so the command is left out
    there. }
  if ShortcutsAvailable then
    AddItem(M, rsMenuDesktopShortcut, @DoDesktopShortcut);
  AddItem(M, '-', nil);
  AddItem(M, rsMenuQuit, @DoQuit, VK_Q, [ssCtrl]);

  FMenuEdit := Top(rsMenuEdit);
  FMenuEdit.OnClick := @UpdateEditMenu;
  FMiUndo := AddItem(FMenuEdit, rsMenuUndo, @DoUndo, VK_Z, [ssCtrl]);
  FMiRedo := AddItem(FMenuEdit, rsMenuRedo, @DoRedo, VK_Y, [ssCtrl]);
  AddItem(FMenuEdit, '-', nil);
  AddItem(FMenuEdit, rsMenuCut, @DoCut, VK_X, [ssCtrl]);
  AddItem(FMenuEdit, rsMenuCopy, @DoCopy, VK_C, [ssCtrl]);
  AddItem(FMenuEdit, rsMenuPaste, @DoPaste, VK_V, [ssCtrl]);
  AddItem(FMenuEdit, '-', nil);
  AddItem(FMenuEdit, rsMenuFindReplace, @DoFind, VK_F, [ssCtrl]);
  AddItem(FMenuEdit, rsMenuReplace, @DoFind, VK_H, [ssCtrl]);
  AddItem(FMenuEdit, rsMenuFindNext, @DoFindNext, VK_F3);
  AddItem(FMenuEdit, rsMenuFindPrevious, @DoFindPrevious, VK_F3, [ssShift]);
  AddItem(FMenuEdit, '-', nil);
  AddItem(FMenuEdit, rsMenuSpelling, @DoSpelling, VK_F7);
  AddItem(FMenuEdit, '-', nil);
  AddItem(FMenuEdit, rsMenuSelectAll, @DoSelectAll, VK_A, [ssCtrl]);

  M := Top(rsMenuFormat);
  AddItem(M, rsMenuBold, @DoBold, VK_B, [ssCtrl]);
  AddItem(M, rsMenuItalic, @DoItalic, VK_I, [ssCtrl]);
  AddItem(M, rsMenuUnderline, @DoUnderline, VK_U, [ssCtrl]);
  AddItem(M, rsMenuSuperscript, @DoSuperscript, VK_OEM_PLUS, [ssCtrl, ssShift]);
  AddItem(M, '-', nil);
  AddItem(M, rsMenuFont, @DoFont, VK_F9);
  AddItem(M, rsMenuLanguage, @DoLanguage);
  AddItem(M, rsMenuLtr, @DoLtr);
  AddItem(M, rsMenuRtl, @DoRtl);
  AddItem(M, '-', nil);
  AddItem(M, rsMenuAlignLeft, @DoAlignLeft, VK_L, [ssCtrl]);
  AddItem(M, rsMenuAlignCentre, @DoAlignCenter, VK_E, [ssCtrl]);
  AddItem(M, rsMenuAlignRight, @DoAlignRight, VK_R, [ssCtrl]);
  AddItem(M, rsMenuJustify, @DoAlignJustify, VK_J, [ssCtrl]);
  AddItem(M, rsMenuIndentMore, @DoIndentMore, VK_M, [ssCtrl]);
  AddItem(M, rsMenuIndentLess, @DoIndentLess, VK_M, [ssCtrl, ssShift]);
  AddItem(M, rsMenuFirstLineIndent, @DoFirstLineIndent);
  AddItem(M, rsMenuParagraph, @DoParagraph);
  AddItem(M, rsMenuTabSet, @DoTabStops);
  AddItem(M, '-', nil);
  FMiStyle := AddItem(M, rsMenuParagraphStyle, nil);
  AddItem(M, '-', nil);
  AddItem(M, rsMenuNormalize, @DoNormalize);
  AddItem(M, '-', nil);
  Sub := AddItem(M, rsMenuQuotes, nil);
  FMiSmartQuotes := AddItem(Sub, rsMenuSmartQuotes, @DoSmartQuotes);
  FMiSmartQuotes.Checked := FEditor.SmartQuotes;
  AddItem(Sub, '-', nil);
  AddItem(Sub, rsMenuSmartenQuotes, @DoConvertQuotes).Tag := 1;
  AddItem(Sub, rsMenuStraightenQuotes, @DoConvertQuotes).Tag := 0;

  M := Top(rsMenuLists);
  AddItem(M, rsMenuBulletList, @DoBulletList, VK_L, [ssCtrl, ssShift]);
  AddItem(M, rsMenuNumberList, @DoNumberList, VK_N, [ssCtrl, ssShift]);
  AddItem(M, rsMenuListLevelIn, @DoListLevelIn);
  AddItem(M, rsMenuListLevelOut, @DoListLevelOut);
  AddItem(M, rsMenuListStart, @DoListStart);
  AddItem(M, rsMenuListBody, @DoListBody, VK_B, [ssCtrl, ssShift]);
  AddItem(M, rsMenuListScheme, @DoListScheme);

  M := Top(rsMenuPage);
  AddItem(M, rsMenuPageBreak, @DoPageBreak, VK_RETURN, [ssCtrl]);
  AddItem(M, '-', nil);
  AddItem(M, rsMenuPageNumbering, @DoPageNumbering);
  AddItem(M, rsMenuNewPageNumber, @DoNewPageNumber);
  AddItem(M, rsMenuSuppressPageNumber, @DoSuppressPageNumber);
  AddItem(M, rsMenuPageSetupAll, @DoPageSetupAll);
  AddItem(M, rsMenuPageSetupHere, @DoPageSetupHere);
  AddItem(M, rsMenuColumns, @DoColumns);
  AddItem(M, rsMenuPleading, @DoPleading);
  AddItem(M, '-', nil);
  AddItem(M, rsMenuBlockProtect, @DoBlockProtect);
  AddItem(M, rsMenuMakeItFit, @DoMakeItFit);

  M := Top(rsMenuInsert);
  AddItem(M, rsMenuHeaderFooter, @DoHeaderFooter);
  AddItem(M, rsMenuFootnote, @DoFootnote, VK_F7, [ssCtrl]);
  AddItem(M, rsMenuEndnote, @DoEndnote);
  AddItem(M, rsMenuEndnotePlacement, @DoEndnotePlacement);
  AddItem(M, rsMenuEditFootnote, @DoEditFootnote, VK_F7, [ssCtrl, ssShift]);
  AddItem(M, rsMenuNoteSeparator, @DoNoteSeparator);
  AddItem(M, '-', nil);
  AddItem(M, rsMenuColumnBreak, @DoColumnBreak, VK_RETURN, [ssCtrl, ssShift]);
  AddItem(M, rsMenuHorzLine, @DoHorizontalLine, VK_F11, [ssCtrl]);
  AddItem(M, rsMenuCustomLine, @DoCustomLine);
  AddItem(M, '-', nil);
  AddItem(M, rsMenuDate, @DoInsertDate, VK_D, [ssCtrl]);
  AddItem(M, '-', nil);
  AddItem(M, rsMenuHardSpace, @DoHardSpace, VK_SPACE, [ssCtrl]);
  AddItem(M, rsMenuHardHyphen, @DoHardHyphen, VK_OEM_MINUS, [ssCtrl, ssShift]);
  AddItem(M, rsMenuSoftHyphen, @DoSoftHyphen);
  AddItem(M, rsMenuEmDash, @DoEmDash, VK_OEM_MINUS, [ssCtrl, ssAlt]);
  AddItem(M, rsMenuEnDash, @DoEnDash, VK_OEM_MINUS, [ssCtrl, ssAlt, ssShift]);
  Sub := AddItem(M, rsMenuSymbol, nil);
  AddItem(Sub, Format(rsMenuSectionSign, [UTF8Encode(WideChar($00A7))]), @DoInsertSymbol).Tag := $00A7;
  AddItem(Sub, Format(rsMenuPilcrow, [UTF8Encode(WideChar($00B6))]), @DoInsertSymbol).Tag := $00B6;
  AddItem(Sub, Format(rsMenuCopyrightSign, [UTF8Encode(WideChar($00A9))]), @DoInsertSymbol).Tag := $00A9;
  AddItem(Sub, Format(rsMenuRegisteredSign, [UTF8Encode(WideChar($00AE))]), @DoInsertSymbol).Tag := $00AE;
  AddItem(Sub, Format(rsMenuTrademarkSign, [UTF8Encode(WideChar($2122))]), @DoInsertSymbol).Tag := $2122;
  AddItem(Sub, Format(rsMenuDegreeSign, [UTF8Encode(WideChar($00B0))]), @DoInsertSymbol).Tag := $00B0;
  AddItem(M, rsMenuSpecialChar, @DoSpecialChar);

  M := Top(rsMenuLabels);
  AddItem(M, rsMenuEnvelope, @DoEnvelope);
  AddItem(M, rsMenuLabelsOL100, @DoLabelsOL100);
  AddItem(M, rsMenuLabelsOL25, @DoLabelsOL25);
  AddItem(M, rsMenuLabelsOL125, @DoLabelsOL125);
  AddItem(M, rsMenuLabelsOL125Half, @DoLabelsOL125Half);
  AddItem(M, rsMenuLabelsCustom, @DoLabelsCustom);
  AddItem(M, '-', nil);
  AddItem(M, rsMenuNormalPages, @DoNormalPages);
  AddItem(M, '-', nil);
  AddItem(M, rsMenuNextLabel, @DoPageBreak);
  AddItem(M, rsMenuFillLabels, @DoFillLabels);
  AddItem(M, '-', nil);
  AddItem(M, rsMenuPostNet, @DoPostNet, VK_P, [ssCtrl, ssShift]);
  FMiAddressFont := AddItem(M, rsMenuAddressFont, @DoPostalFont);

  M := Top(rsMenuGraphics);
  AddItem(M, rsMenuInsertGraphic, @DoInsertGraphic, VK_G, [ssCtrl]);
  AddItem(M, rsMenuInsertPageGraphic, @DoInsertPageGraphic, VK_G, [ssCtrl, ssShift]);
  AddItem(M, rsMenuGraphicProperties, @DoGraphicProperties);

  M := Top(rsMenuTable);
  AddItem(M, rsMenuCreateTable, @DoCreateTable, VK_F12);
  AddItem(M, '-', nil);
  AddItem(M, rsMenuRowBelow, @DoRowBelow);
  AddItem(M, rsMenuRowAbove, @DoRowAbove);
  AddItem(M, rsMenuDeleteRow, @DoDeleteRow);
  AddItem(M, '-', nil);
  AddItem(M, rsMenuColumnRight, @DoColumnRight);
  AddItem(M, rsMenuColumnLeft, @DoColumnLeft);
  AddItem(M, rsMenuDeleteColumn, @DoDeleteColumn);
  AddItem(M, '-', nil);
  AddItem(M, rsMenuJoinCells, @DoJoinCells);
  AddItem(M, rsMenuSplitCell, @DoSplitCell);
  AddItem(M, '-', nil);
  AddItem(M, rsMenuTableFormat, @DoTableFormat);
  AddItem(M, rsMenuCellLines, @DoCellLines);
  AddItem(M, '-', nil);
  AddItem(M, rsMenuDeleteTable, @DoDeleteTable);

  M := Top(rsMenuView);
  FMiShowCodes := AddItem(M, rsMenuRevealCodes, @DoToggleCodes, VK_F11);
  FMiShowCodes.Checked := True;
  FMiPage := AddItem(M, rsMenuPageView, @DoTogglePage, VK_F10);
  FMiPage.Checked := True;
  AddItem(M, '-', nil);
  AddItem(M, rsMenuZoomIn, @DoZoomIn, VK_ADD, [ssCtrl]);
  AddItem(M, rsMenuZoomOut, @DoZoomOut, VK_SUBTRACT, [ssCtrl]);
  AddItem(M, rsMenuActualSize, @DoZoomReset, VK_0, [ssCtrl]);
  FMiPageWidth := AddItem(M, rsMenuPageWidth, @DoPageWidth);
  AddItem(M, rsMenuCenterPage, @DoCenterPage);
  AddItem(M, '-', nil);
  AddItem(M, rsMenuScreenFonts, @DoScreenFonts);
  { In another language the English word is added, so that someone who
    cannot read the translation can still find the way back. }
  S := rsMenuUILanguage;
  if UILanguageLoaded <> '' then
  begin
    if (Length(S) > 3) and (Copy(S, Length(S) - 2, 3) = '...') then
      S := Copy(S, 1, Length(S) - 3) + ' (Language)...'
    else
      S := S + ' (Language)';
  end;
  AddItem(M, S, @DoUILanguage);

  M := Top(rsMenuHelp);
  AddItem(M, rsMenuLicense, @DoLicense);
  AddItem(M, rsMenuPrivacy, @DoPrivacy);
  AddItem(M, '-', nil);
  AddItem(M, rsMenuOpenSample, @DoOpenSample);
  AddItem(M, '-', nil);
  AddItem(M, Format(rsMenuEditSettings, [SettingsFileBaseName]), @DoEditSettings);
  AddItem(M, rsMenuSettingsFolder, @DoSettingsFolder);
  AddItem(M, rsMenuProgramFolder, @DoProgramFolder);
  AddItem(M, '-', nil);
  AddItem(M, Format(rsMenuAbout, [AppName]), @DoAbout);
end;

procedure TMainForm.FormClose(Sender: TObject; var CloseAction: TCloseAction);
begin
  { Closing normally: the changes were saved or deliberately discarded. }
  RemoveOwnBackup(BackupDir);
  ClaimDocument('');
  SaveSettings;
end;

procedure TMainForm.LoadSettings;
var
  Z, CH: Integer;
  PS: TPageSetup;
begin
  { A portable copy keeps the folder relative to the program (see Settings). }
  FLastDir := RestoredPath(FSettings.ReadString(SecFiles, 'LastFolder', ''), PortableFolder);
  FBackupMinutes := FSettings.ReadInt(SecBackup, 'TimedMinutes', 5);
  if (FBackupMinutes < 0) or (FBackupMinutes > 120) then
    FBackupMinutes := 5;
  FCopyFolder := RestoredPath(FSettings.ReadString(SecBackup, 'CopyFolder', ''), PortableFolder);
  FVersions := FSettings.ReadInt(SecBackup, 'PreviousVersions', 2);
  { "auto" (or nothing) takes the format, the language and the dictionary
    from the computer's region (SystemLocale). }
  FDateFormatSetting := FSettings.ReadString(SecInsert, 'DateFormat', 'auto');
  FDateFormat := FDateFormatSetting;
  if IsAuto(FDateFormat) then
    FDateFormat := SystemDateFormat;
  if Trim(FDateFormat) = '' then
    FDateFormat := DefaultDateFormat;
  FDateSettings := RegionFormatSettings;
  { The language of the program's own text was applied at start-up
    (UITranslation); read again so that a change made in the settings file
    is kept when the settings are saved (Help > Edit settings file then
    switches to it). }
  UILanguageSetting := Trim(FSettings.ReadString(SecInterface, 'Language', 'auto'));
  if UILanguageSetting = '' then
    UILanguageSetting := 'auto';
  FLanguageSetting := Trim(FSettings.ReadString(SecDocument, 'Language', 'auto'));
  FLanguage := FLanguageSetting;
  if IsAuto(FLanguage) then
    FLanguage := SystemLanguageTag;
  if FLanguage = '' then
    FLanguage := string(UTF8Encode(StandardDefaults.Language));
  FDateCapitals := FSettings.ReadBool(SecInsert, 'DateCapitals', False);
  FEditor.SmartQuotes := FSettings.ReadBool(SecInsert, 'SmartQuotes', True);
  FMiSmartQuotes.Checked := FEditor.SmartQuotes;
  FSpellChoice := Trim(FSettings.ReadString(SecSpelling, 'Dictionary', ''));
  FSpellLanguage := FSpellChoice;
  FSkipCapitals := FSettings.ReadBool(SecSpelling, 'SkipCapitals', True);
  FAddressFont := Trim(FSettings.ReadString(SecFonts, 'AddressFont', ''));
  { A paper named in the file wins; otherwise the computer's (SystemPaper). }
  FPaperSetting := Trim(FSettings.ReadString(SecPage, 'DefaultPaper', 'auto'));
  FPaper := LowerCase(FPaperSetting);
  if not PaperPage(FPaper, PS) then
    FPaper := SystemPaperName;
  if not PaperPage(FPaper, PS) then
    FPaper := 'letter';
  ApplyAddressFont;
  { Make It Fit's minimums are kept, so that rules such as a court's double
    spacing hold every time; the rest of its choices are per session. }
  FFit := DefaultFitOptions(1);
  FFit.MinFontSize := SettingNumber(SecMakeItFit, 'MinFontSize', DefaultMinFontSize);
  FFit.MinLineSpacing := SettingNumber(SecMakeItFit, 'MinLineSpacing', DefaultMinLineSpacing);
  FFit.MinMargin := SettingNumber(SecMakeItFit, 'MinMarginInches', DefaultMinMargin / 72) * 72;
  if CheckFitMinimums(FFit) <> '' then
    FFit := DefaultFitOptions(1);
  if (FVersions < 0) or (FVersions > 9) then
    FVersions := 2;
  if (FLastDir <> '') and not DirectoryExists(FLastDir) then
    FLastDir := '';
  FPrinter := FSettings.ReadString(SecPrint, 'Printer', '');
  FCopies := FSettings.ReadInt(SecPrint, 'Copies', 1);
  if (FCopies < 1) or (FCopies > 999) then
    FCopies := 1;

  FFontPlace.Valid := FSettings.ReadInt(SecFontDialog, 'Width', 0) > 0;
  FFontPlace.Left := FSettings.ReadInt(SecFontDialog, 'Left', 0);
  FFontPlace.Top := FSettings.ReadInt(SecFontDialog, 'Top', 0);
  FFontPlace.Width := FSettings.ReadInt(SecFontDialog, 'Width', 0);
  FFontPlace.Height := FSettings.ReadInt(SecFontDialog, 'Height', 0);
  FFontPlace.Valid := FFontPlace.Valid and (FFontPlace.Height > 0);
  FLastFamily := FSettings.ReadString(SecFontDialog, 'Family', '');
  FLastSize := FSettings.ReadString(SecFontDialog, 'Size', '');

  Z := FSettings.ReadInt(SecView, 'ZoomPercent', 100);
  FView.SetZoomPercent(Z);
  { Page width is the default; zooming by hand turns it off. }
  FView.FitPageWidth := FSettings.ReadBool(SecView, 'PageWidth', True);
  FRevealFont.Name := Trim(FSettings.ReadString(SecScreenFonts, 'RevealCodesFont', ''));
  FRevealFont.Size := FSettings.ReadInt(SecScreenFonts, 'RevealCodesSize', 0);
  FRevealFont.Bold := FSettings.ReadBool(SecScreenFonts, 'RevealCodesBold', False);
  FStatusFont.Name := Trim(FSettings.ReadString(SecScreenFonts, 'StatusBarFont', ''));
  FStatusFont.Size := FSettings.ReadInt(SecScreenFonts, 'StatusBarSize', 0);
  FStatusFont.Bold := FSettings.ReadBool(SecScreenFonts, 'StatusBarBold', False);
  ApplyScreenFonts;
  FNoteZoom[False] := FSettings.ReadInt(SecNoteEditor, 'FootnoteZoom', 0);
  FNoteZoom[True] := FSettings.ReadInt(SecNoteEditor, 'EndnoteZoom', 0);
  FNoteW := FSettings.ReadInt(SecNoteEditor, 'Width', 0);
  FNoteH := FSettings.ReadInt(SecNoteEditor, 'Height', 0);
  FNotePlaced := FSettings.ReadBool(SecNoteEditor, 'Placed', False);
  FNoteL := FSettings.ReadInt(SecNoteEditor, 'Left', 0);
  FNoteT := FSettings.ReadInt(SecNoteEditor, 'Top', 0);
  CH := FSettings.ReadInt(SecView, 'CodesHeight', FCodes.Height);
  { Kept in design pixels: scaled together with the window at start, by
    hand when the file is read again later (Help > Edit settings file). }
  if (CH >= 60) and (CH <= 2000) then
    if Showing then
      FCodes.Height := Round(CH * CurrentFactor)
    else
      FCodes.Height := CH;
  FMiShowCodes.Checked := FSettings.ReadBool(SecView, 'RevealCodes', True);
  FCodes.Visible := FMiShowCodes.Checked;
  FSplitter.Visible := FMiShowCodes.Checked;
  FMiPage.Checked := FSettings.ReadBool(SecView, 'PageView', True);
  FView.PageMode := FMiPage.Checked;
  { By default the note window shows Reveal Codes when the main one does. }
  FNoteCodes := FSettings.ReadBool(SecNoteEditor, 'RevealCodes', FMiShowCodes.Checked);
end;

{ Only at start: later the running window is the truth (see DoEditSettings). }
procedure TMainForm.LoadWindowPlace;
var
  W, H, L, T: Integer;
  F: Double;
  Desktop, R: TRect;
begin
  { Window: the saved rectangle is the restored (not maximized) one. }
  W := FSettings.ReadInt(SecWindow, 'Width', 0);
  H := FSettings.ReadInt(SecWindow, 'Height', 0);
  L := FSettings.ReadInt(SecWindow, 'Left', 0);
  T := FSettings.ReadInt(SecWindow, 'Top', 0);
  if (W >= MinWindowWidth) and (H >= MinWindowHeight) then
  begin
    Desktop := Rect(Screen.DesktopLeft, Screen.DesktopTop,
      Screen.DesktopLeft + Screen.DesktopWidth, Screen.DesktopTop + Screen.DesktopHeight);
    F := ScreenFactor;
    { Fit the size the window will have once it is scaled, then set the
      unscaled one. }
    R := FitRectToDesktop(Rect(L, T, L + Round(W * F), T + Round(H * F)), Desktop,
      MinWindowWidth, MinWindowHeight);
    Position := poDesigned;
    SetBounds(R.Left, R.Top, Round((R.Right - R.Left) / F), Round((R.Bottom - R.Top) / F));
    if FSettings.ReadBool(SecWindow, 'Maximized', False) then
      WindowState := wsMaximized;
  end;
end;

procedure TMainForm.OpenOnStart(const AFileName: string);
var
  F: string;
begin
  { A Linux path when started from the Wine desktop entry. }
  F := StartupFileName(AFileName);
  if (F <> '') and FileExists(F) then
    OpenFile(F);
end;

{ Makes the folder of AFileName the one the next file dialog starts in, and
  writes it to the settings file at once, so that it survives a crash. }
procedure TMainForm.RememberFolder(const AFileName: string);
var
  Dir: string;
begin
  Dir := ExtractFilePath(AFileName);
  if (Dir = '') or (Dir = FLastDir) then
    Exit;
  FLastDir := Dir;
  FSettings.WriteString(SecFiles, 'LastFolder', StorablePath(FLastDir, PortableFolder, IsPortable));
  FSettings.Save;
end;

{ Runs an open or save dialog and remembers the folder it ended up in. }
function TMainForm.RunDialog(ADialog: TOpenDialog): Boolean;
begin
  Result := ADialog.Execute;
  if Result and (ADialog.FileName <> '') then
    RememberFolder(ADialog.FileName);
end;

procedure TMainForm.SaveSettings;
var
  F: Double;
begin
  F := CurrentFactor;
  if WindowState = wsNormal then
  begin
    FSettings.WriteInt(SecWindow, 'Left', Left);
    FSettings.WriteInt(SecWindow, 'Top', Top);
    FSettings.WriteInt(SecWindow, 'Width', Round(Width / F));
    FSettings.WriteInt(SecWindow, 'Height', Round(Height / F));
  end
  else
  begin
    FSettings.WriteInt(SecWindow, 'Left', RestoredLeft);
    FSettings.WriteInt(SecWindow, 'Top', RestoredTop);
    FSettings.WriteInt(SecWindow, 'Width', Round(RestoredWidth / F));
    FSettings.WriteInt(SecWindow, 'Height', Round(RestoredHeight / F));
  end;
  FSettings.WriteBool(SecWindow, 'Maximized', WindowState = wsMaximized);
  FSettings.WriteInt(SecView, 'ZoomPercent', FView.ZoomPercent);
  FSettings.WriteBool(SecView, 'PageWidth', FView.FitPageWidth);
  FSettings.WriteString(SecScreenFonts, 'RevealCodesFont', FRevealFont.Name);
  FSettings.WriteInt(SecScreenFonts, 'RevealCodesSize', FRevealFont.Size);
  FSettings.WriteBool(SecScreenFonts, 'RevealCodesBold', FRevealFont.Bold);
  FSettings.WriteString(SecScreenFonts, 'StatusBarFont', FStatusFont.Name);
  FSettings.WriteInt(SecScreenFonts, 'StatusBarSize', FStatusFont.Size);
  FSettings.WriteBool(SecScreenFonts, 'StatusBarBold', FStatusFont.Bold);
  FSettings.WriteInt(SecView, 'CodesHeight', Round(FCodes.Height / F));
  FSettings.WriteBool(SecView, 'RevealCodes', FMiShowCodes.Checked);
  FSettings.WriteBool(SecView, 'PageView', FMiPage.Checked);
  FSettings.WriteInt(SecNoteEditor, 'FootnoteZoom', FNoteZoom[False]);
  FSettings.WriteInt(SecNoteEditor, 'EndnoteZoom', FNoteZoom[True]);
  FSettings.WriteBool(SecNoteEditor, 'RevealCodes', FNoteCodes);
  FSettings.WriteInt(SecNoteEditor, 'Width', FNoteW);
  FSettings.WriteInt(SecNoteEditor, 'Height', FNoteH);
  if FNotePlaced then
  begin
    FSettings.WriteBool(SecNoteEditor, 'Placed', True);
    FSettings.WriteInt(SecNoteEditor, 'Left', FNoteL);
    FSettings.WriteInt(SecNoteEditor, 'Top', FNoteT);
  end;
  FSettings.WriteString(SecFiles, 'LastFolder', StorablePath(FLastDir, PortableFolder, IsPortable));
  FSettings.WriteString(SecPrint, 'Printer', FPrinter);
  FSettings.WriteInt(SecPrint, 'Copies', FCopies);
  FSettings.WriteInt(SecBackup, 'TimedMinutes', FBackupMinutes);
  FSettings.WriteInt(SecBackup, 'PreviousVersions', FVersions);
  FSettings.WriteString(SecInsert, 'DateFormat', FDateFormatSetting);
  FSettings.WriteString(SecDocument, 'Language', FLanguageSetting);
  FSettings.WriteString(SecInterface, 'Language', UILanguageSetting);
  FSettings.WriteBool(SecInsert, 'DateCapitals', FDateCapitals);
  FSettings.WriteBool(SecInsert, 'SmartQuotes', FEditor.SmartQuotes);
  FSettings.WriteString(SecFonts, 'AddressFont', FAddressFont);
  FSettings.WriteString(SecPage, 'DefaultPaper', FPaperSetting);
  if FSpellChoice <> '' then
    FSettings.WriteString(SecSpelling, 'Dictionary', FSpellChoice);
  FSettings.WriteBool(SecSpelling, 'SkipCapitals', FSkipCapitals);
  FSettings.WriteString(SecMakeItFit, 'MinFontSize', NumText(FFit.MinFontSize));
  FSettings.WriteString(SecMakeItFit, 'MinLineSpacing', NumText(FFit.MinLineSpacing));
  FSettings.WriteString(SecMakeItFit, 'MinMarginInches', NumText(FFit.MinMargin / 72));
  FSettings.WriteString(SecBackup, 'CopyFolder', StorablePath(FCopyFolder, PortableFolder, IsPortable));
  if FFontPlace.Valid then
  begin
    FSettings.WriteInt(SecFontDialog, 'Left', FFontPlace.Left);
    FSettings.WriteInt(SecFontDialog, 'Top', FFontPlace.Top);
    FSettings.WriteInt(SecFontDialog, 'Width', FFontPlace.Width);
    FSettings.WriteInt(SecFontDialog, 'Height', FFontPlace.Height);
  end;
  FSettings.WriteString(SecFontDialog, 'Family', FLastFamily);
  FSettings.WriteString(SecFontDialog, 'Size', FLastSize);
  FSettings.Save;
end;

function TMainForm.SettingNumber(const ASection, AKey: string; ADefault: Double): Double;
begin
  if not ParseNum(FSettings.ReadString(ASection, AKey, ''), Result) then
    Result := ADefault;
end;

procedure TMainForm.UpdateEditMenu(Sender: TObject);
begin
  FMiUndo.Enabled := FEditor.CanUndo;
  FMiRedo.Enabled := FEditor.CanRedo;
  if FEditor.CanUndo then
    FMiUndo.Caption := Format(rsMenuUndoNamed, [FEditor.UndoName])
  else
    FMiUndo.Caption := rsMenuUndo;
  if FEditor.CanRedo then
    FMiRedo.Caption := Format(rsMenuRedoNamed, [FEditor.RedoName])
  else
    FMiRedo.Caption := rsMenuRedo;
end;

{ ---- document ---- }


constructor TMainForm.Create(TheOwner: TComponent);
begin
  inherited CreateNew(TheOwner);
  Caption := AppName;
  Width := 900;
  Height := 700;
  Position := poScreenCenter;
  OnCloseQuery := @FormCloseQuery;
  OnClose := @FormClose;
  AllowDropFiles := True;
  OnDropFiles := @FormDropFiles;
  FCopies := 1;

  FDoc := TDocument.Create;
  ApplyAppDefaults;
  FEditor := TEditor.Create(FDoc);

  FStatus := TStatusLine.Create(Self);
  FStatus.Parent := Self;
  FStatus.Align := alBottom;
  FStatus.FitHeight;

  FCodes := TRevealView.Create(Self, FEditor);
  FCodes.Parent := Self;
  FCodes.Align := alBottom;
  FCodes.Height := 190;
  FCodes.OnEditCode := @EditCodeRequested;
  FCodes.OnContextPopup := @CodesContextPopup;

  FSplitter := TSplitter.Create(Self);
  FSplitter.Parent := Self;
  FSplitter.Align := alBottom;
  FSplitter.Height := 6;

  { The page view with its scroll bars, which the view shows when the pages
  are wider or taller than it: the vertical one beside the pages only, the
  horizontal one under them. }
  FViewPanel := TPanel.Create(Self);
  FViewPanel.Parent := Self;
  FViewPanel.Align := alClient;
  FViewPanel.BevelOuter := bvNone;
  FViewPanel.Caption := '';

  FHBar := TScrollBar.Create(Self);
  FHBar.Parent := FViewPanel;
  FHBar.Align := alBottom;

  FVBar := TScrollBar.Create(Self);
  FVBar.Parent := FViewPanel;
  FVBar.Align := alRight;

  FView := TDocumentView.Create(Self, FEditor);
  FView.Parent := FViewPanel;
  FView.Align := alClient;
  FView.OnZoomChanged := @ZoomChanged;
  FView.OnContextPopup := @ViewContextPopup;
  FView.OnEditNote := @ViewEditNote;
  FView.NoteHint := rsNoteHint;
  FView.HorzScrollBar := FHBar;
  FView.VertScrollBar := FVBar;

  { Stack the bottom-aligned controls explicitly: splitter above the codes
    pane above the status bar. }
  FStatus.Top := 3000;
  FCodes.Top := 2000;
  FSplitter.Top := 1900;

  FEditor.OnDocumentChanged := @EditorDocumentChanged;
  FEditor.OnCaretChanged := @EditorCaretChanged;
  Application.OnException := @AppException;
  BuildMenus;
  RebuildStyleMenu;
  ActiveControl := FView;     { safe before the window is shown }
  FSettings := TAppSettings.Create(SettingsFileName);
  LoadWindowPlace;
  LoadSettings;
  { The welcome document, on the defaults the settings give (its language
  among them). }
  ApplyAppDefaults;
  BuildSampleDocument;
  FWelcome := True;
  FView.DocumentChanged;
  FCodes.DocumentChanged;
  FModified := False;
  UpdateCaption;
  UpdateStatus;
  FBackupTimer := TTimer.Create(Self);
  FBackupTimer.Interval := 10000;
  FBackupTimer.OnTimer := @BackupTick;
  FBackupTimer.Enabled := True;
  Application.QueueAsyncCall(@CheckBackupsOnStart, 0);
end;

{ What both right-click menus have: the clipboard, Font and Paragraph, and
  the table commands when the caret is in a table. }
procedure TMainForm.AddPopupEditItems(AMenu: TMenuItem);
var
  Sub: TMenuItem;
  Editable: Boolean;
begin
  Editable := not FReadOnly;
  PopupItem(AMenu, rsMenuCut, @DoCut, Editable and FEditor.HasSelection, VK_X, [ssCtrl]);
  PopupItem(AMenu, rsMenuCopy, @DoCopy, FEditor.HasSelection, VK_C, [ssCtrl]);
  PopupItem(AMenu, rsMenuPaste, @DoPaste, Editable and Clipboard.HasFormat(CF_TEXT), VK_V, [ssCtrl]);
  PopupItem(AMenu, '-', nil);
  PopupItem(AMenu, rsPopupFont, @DoFont, Editable, VK_F9);
  PopupItem(AMenu, rsPopupParagraph, @DoParagraph, Editable);
  if FEditor.InTableAtCaret then
  begin
    PopupItem(AMenu, '-', nil);
    Sub := PopupItem(AMenu, rsPopupTable, nil, Editable);
    PopupItem(Sub, rsMenuRowBelow, @DoRowBelow);
    PopupItem(Sub, rsMenuRowAbove, @DoRowAbove);
    PopupItem(Sub, rsMenuDeleteRow, @DoDeleteRow);
    PopupItem(Sub, '-', nil);
    PopupItem(Sub, rsMenuColumnRight, @DoColumnRight);
    PopupItem(Sub, rsMenuColumnLeft, @DoColumnLeft);
    PopupItem(Sub, rsMenuDeleteColumn, @DoDeleteColumn);
    PopupItem(Sub, '-', nil);
    PopupItem(Sub, rsMenuJoinCells, @DoJoinCells);
    PopupItem(Sub, rsMenuSplitCell, @DoSplitCell);
    PopupItem(Sub, '-', nil);
    PopupItem(Sub, rsMenuTableFormat, @DoTableFormat);
    PopupItem(Sub, rsMenuCellLines, @DoCellLines);
  end;
end;

procedure TMainForm.AppException(Sender: TObject; E: Exception);
begin
  if E is EDocumentReadOnly then
    ReadOnlyRefused
  else
    Application.ShowException(E);
end;

{ New documents get six points of space after each paragraph. }
procedure TMainForm.ApplyAppDefaults;
var
  D: TDocumentDefaults;
begin
  D := FDoc.Defaults;
  D.SpaceAfter := 6;
  D.PageSetup := DefaultPage;
  if FLanguage <> '' then
    D.Language := UTF8Decode(FLanguage);
  FDoc.Defaults := D;
end;

{ The two fonts as chosen ('' and 0: the defaults), applied at once. }
procedure TMainForm.ApplyScreenFonts;
begin
  if (FRevealFont.Size < 0) or (FRevealFont.Size > 72) then
    FRevealFont.Size := 0;
  if (FStatusFont.Size < 0) or (FStatusFont.Size > 72) then
    FStatusFont.Size := 0;
  FCodes.SetTextFont(FRevealFont.Name, FRevealFont.Size, FRevealFont.Bold);
  if FStatusFont.Name <> '' then
    FStatus.Font.Name := FStatusFont.Name
  else
    FStatus.Font.Name := 'default';
  if FStatusFont.Size > 0 then
    FStatus.Font.Size := FStatusFont.Size
  else
    FStatus.Font.Size := 0;
  if FStatusFont.Bold then
    FStatus.Font.Style := [fsBold]
  else
    FStatus.Font.Style := [];
  FStatus.FitHeight;
end;

{ ---- labels, envelopes and graphics ---- }

procedure TMainForm.ApplySheet(const AForm: TSheetForm);
var
  Blank: Boolean;
begin
  Blank := (FDoc.ParagraphCount = 1) and (FDoc.Paragraphs[0].Count = 0);
  FEditor.BeginGroup(rsUndoLabelForm);
  try
    FDoc.Sheet := AForm;
    FEditor.SetPageSetup(SheetPageSetup(AForm), True);
    { An empty envelope gets both areas: the return address, a page break,
      then the mailing address. }
    if AForm.Active and Blank and (SheetCellCount(AForm) = 2) then
    begin
      FEditor.MoveDocumentStart(False);
      FEditor.InsertPageBreak;
      FEditor.MoveDocumentStart(False);
    end;
  finally
    FEditor.EndGroup;
  end;
  FView.PageMode := True;
  FMiPage.Checked := True;
  EditorDocumentChanged(nil);
  UpdateStatus;
end;

{ Asks for newspaper columns: how many (1 for none), the gap between them
  and whether they are balanced. }
function TMainForm.AskColumns(var ADef: TColumnDef): Boolean;
var
  Vals: array[0..2] of string;
  N: Integer;
  Gap: Double;
  Bal: string;
begin
  Result := False;
  if ADef.Count > 1 then
  begin
    Vals[0] := IntToStr(ADef.Count);
    Vals[1] := NumText(ADef.Gap / 72);
  end
  else
  begin
    Vals[0] := '2';
    Vals[1] := '0.5';
  end;
  if ADef.Balanced then Vals[2] := 'yes' else Vals[2] := 'no';
  if not AskFields(rsColumns, [rsColumnsNumber, rsColumnsSpace, rsColumnsBalanced], Vals) then
    Exit;
  if not TryStrToInt(Trim(Vals[0]), N) or (N < 1) or (N > MaxColumns) then
  begin
    ShowMessage(Format(rsColumnsRange, [MaxColumns]));
    Exit;
  end;
  if not ParseNum(Vals[1], Gap) or (Gap < 0) then
  begin
    ShowMessage(rsColumnsSpaceBad);
    Exit;
  end;
  Bal := LowerCase(Trim(Vals[2]));
  if (Bal <> 'yes') and (Bal <> 'no') and (Bal <> 'y') and (Bal <> 'n') then
  begin
    ShowMessage(rsColumnsBalancedBad);
    Exit;
  end;
  ADef := MakeColumnDef(N, Gap * 72, (Bal = 'yes') or (Bal = 'y'));
  Result := True;
end;

{ Asks for the measurements of a grid of labels, in inches, starting from
  AValues: sheet width and height, label width and height, labels across and
  down, left and top margins, horizontal and vertical pitch, space inside. }
function TMainForm.AskGridSheet(const ACaption: string; var AValues: array of string;
  out AForm: TSheetForm): Boolean;
var
  N: array[0..10] of Double;
  I: Integer;
begin
  Result := False;
  AForm := NoSheet;
  if not AskFields(ACaption, [rsSheetWidth, rsSheetHeight,
    rsLabelWidth, rsLabelHeight, rsLabelsAcross, rsLabelsDown,
    rsLabelLeftMargin, rsLabelTopMargin, rsLabelHPitch, rsLabelVPitch,
    rsLabelInside], AValues) then
    Exit;
  for I := 0 to 10 do
    if not ParseNum(AValues[I], N[I]) or (N[I] < 0) then
    begin
      ShowMessage(rsLabelsBadNumbers);
      Exit;
    end;
  if (N[4] < 1) or (N[5] < 1) or (N[4] * N[5] > 400) then
  begin
    ShowMessage(rsLabelsBadCounts);
    Exit;
  end;
  AForm := GridSheet('Custom', UTF8Decode(Format(rsCustomLabels, [AValues[2], AValues[3]])),
    N[0] * 72, N[1] * 72, N[2] * 72, N[3] * 72, Round(N[4]), Round(N[5]), N[6] * 72,
    N[7] * 72, N[8] * 72, N[9] * 72, N[10] * 72);
  if not SheetFormValid(AForm) then
  begin
    ShowMessage(rsLabelsDoNotFit);
    Exit;
  end;
  Result := True;
end;

{ The Page setup dialog, filled in from ASetup, which receives the answer. }
function TMainForm.AskPageSetup(var ASetup: TPageSetup): Boolean;
var
  S: TPageSetup;
  Vals: array[0..5] of string;
  Paper, Orient, OwnSize: string;
  W, H, ML, MR, MT, MB: Double;

  { A4 pages show their margins in centimetres, other paper in inches. }
  function MarginText(APoints: Double): string;
  begin
    if Paper = 'a4' then
      Result := NumText(Round(APoints / 72 * 2.54 * 100) / 100) + 'cm'
    else
      Result := NumText(APoints / 72);
  end;

begin
  Result := False;
  S := ASetup;
  if S.Width > S.Height then Orient := 'landscape' else Orient := 'portrait';
  Paper := LowerCase(string(UTF8Encode(PageSetupLabel(S))));
  if Pos('letter', Paper) = 1 then Paper := 'letter'
  else if Pos('a4', Paper) = 1 then Paper := 'a4'
  else if Pos('legal', Paper) = 1 then Paper := 'legal';
  { Paper of another size (a code from an imported file, say) is shown by
    its size, and keeps it if that is left alone. }
  OwnSize := '';
  if (Paper <> 'letter') and (Paper <> 'a4') and (Paper <> 'legal') then
  begin
    if ASetup.Width > 0 then
      OwnSize := Paper
    else
      Paper := FPaper;
  end;
  Vals[0] := Paper;
  Vals[1] := Orient;
  Vals[2] := MarginText(S.MarginLeft);
  Vals[3] := MarginText(S.MarginRight);
  Vals[4] := MarginText(S.MarginTop);
  Vals[5] := MarginText(S.MarginBottom);
  if not AskFields(rsPageSetup, [rsPageSetupPaper, rsPageSetupOrientation,
    rsPageSetupLeft, rsPageSetupRight, rsPageSetupTop, rsPageSetupBottom], Vals) then
    Exit;
  if (OwnSize <> '') and (LowerCase(Trim(Vals[0])) = OwnSize) then
  begin
    if ASetup.Width > ASetup.Height then
    begin
      S.Width := ASetup.Height;
      S.Height := ASetup.Width;
    end;
  end
  else if not PaperPage(Vals[0], S) then
  begin
    ShowMessage(rsPaperMustBe);
    Exit;
  end;
  if LowerCase(Trim(Vals[1])) = 'landscape' then
  begin
    W := S.Height;
    H := S.Width;
    S.Width := W;
    S.Height := H;
  end
  else if LowerCase(Trim(Vals[1])) <> 'portrait' then
  begin
    ShowMessage(rsOrientationMustBe);
    Exit;
  end;
  if not (TryParseLength(UTF8Decode(Vals[2]), ML) and TryParseLength(UTF8Decode(Vals[3]), MR) and
    TryParseLength(UTF8Decode(Vals[4]), MT) and TryParseLength(UTF8Decode(Vals[5]), MB)) then
  begin
    ShowMessage(rsMarginsInches);
    Exit;
  end;
  S.MarginLeft := ML;
  S.MarginRight := MR;
  S.MarginTop := MT;
  S.MarginBottom := MB;
  if not PageSetupValid(S) then
  begin
    ShowMessage(rsMarginsNoRoom);
    Exit;
  end;
  ASetup := S;
  Result := True;
end;

{ ---- backups ---- }

function TMainForm.BackupDir: string;
begin
  Result := TimedBackup.BackupFolder(AppDataFolder);
end;

procedure TMainForm.BackupTick(Sender: TObject);
begin
  if (FBackupMinutes <= 0) or not FModified or not FUnbackedChanges then
    Exit;
  if Now - FDirtySince < FBackupMinutes / (24 * 60) then
    Exit;
  try
    WriteTimedBackup(FDoc, BackupDir, FFileName);
    FUnbackedChanges := False;
    FBackupFailed := False;
    FStatus.SimpleText := '  ' + Format(rsTimedBackupMade, [FormatDateTime('hh:nn', Now)]);
  except
    on E: Exception do
    begin
      { Tried again at the next change; reported once, not every time. }
      FUnbackedChanges := False;
      if not FBackupFailed then
      begin
        FBackupFailed := True;
        FBackupTimer.Enabled := False;
        try
          ReportError(Format(rsTimedBackupFailed, [BackupDir]), E);
        finally
          FBackupTimer.Enabled := True;
        end;
      end;
    end;
  end;
end;

{ The welcome text is in the language rsWelcomeLanguage names (English until
  it is translated); the document's language is the computer's (see
  ApplyAppDefaults).  When they differ, the text is marked with its own
  language and the document's language follows it, for what the user types
  after it. }
procedure TMainForm.BuildSampleDocument;
var
  SampleLanguage: UnicodeString;
  P: TParagraph;
  Mark, Turn: Boolean;
begin
  SampleLanguage := UTF8Decode(rsWelcomeLanguage);
  FDoc.Title := UTF8Decode(rsWelcomeTitle);
  Mark := not SameText(U8(FDoc.Defaults.Language), rsWelcomeLanguage);
  { A translation in a right-to-left language reads right to left; what is
    typed after it goes back to the document's direction. }
  Turn := IsRightToLeftLanguage(rsWelcomeLanguage) and (FDoc.Defaults.Direction = tdLTR);
  P := FDoc.Paragraphs[0];
  if Mark then
    FDoc.AppendElement(P, TLanguageElement.Create(SampleLanguage));
  if Turn then
    FDoc.AppendElement(P, TDirectionElement.Create(tdRTL));
  FDoc.AppendElement(P, TFontSizeElement.Create(RelativeSize(150)));
  FDoc.AppendElement(P, TToggleElement.Create(tgBold, True));
  FDoc.AppendText(P, UTF8Decode(rsWelcomeHeading));
  FDoc.AppendElement(P, TToggleElement.Create(tgBold, False));
  FDoc.AppendElement(P, TFontSizeElement.Create(RelativeSize(100)));
  P := FDoc.AppendParagraph;
  FDoc.AppendText(P, UTF8Decode(rsWelcomeMadeOf));
  FDoc.AppendElement(P, TToggleElement.Create(tgItalic, True));
  FDoc.AppendText(P, UTF8Decode(rsWelcomeCodes));
  FDoc.AppendElement(P, TToggleElement.Create(tgItalic, False));
  FDoc.AppendText(P, UTF8Decode(rsWelcomeClick));
  P := FDoc.AppendParagraph;
  FDoc.AppendText(P, UTF8Decode(KeyNames(rsWelcomeKeys)));
  if Mark then
    FDoc.AppendElement(P, TLanguageElement.Create(FDoc.Defaults.Language));
  if Turn then
    FDoc.AppendElement(P, TDirectionElement.Create(tdLTR));
end;

{ Switches the program's own text to another language at once: the strings
  are loaded again (UITranslation), the menus are built again with the
  check marks they had, and everything else that shows text is refreshed.
  Dialogs need nothing: each is built when it opens.  The Find and Spelling
  windows are kept from one use to the next, so they are made again,
  keeping what was typed in Find; a spelling check in progress ends. }
procedure TMainForm.ChangeUILanguage(const ASetting: string);
var
  Codes, Pages, Fit, FindShown: Boolean;
  OldFind: TFindForm;
  Old: TMainMenu;
begin
  LoadUILanguage(ASetting);

  Codes := FMiShowCodes.Checked;
  Pages := FMiPage.Checked;
  Fit := FMiPageWidth.Checked;
  Old := Menu;
  Menu := nil;
  Old.Free;
  BuildMenus;
  FMiShowCodes.Checked := Codes;
  FMiPage.Checked := Pages;
  FMiPageWidth.Checked := Fit;
  FMiAddressFont.Caption := Format(rsMenuAddressFontNamed, [UTF8Encode(AddressFont)]);
  FStyleMenuRevision := -1;
  RebuildStyleMenu;
  FView.NoteHint := rsNoteHint;

  { The welcome document, if nothing has been typed in it and no file has
    replaced it, is written again in the new language. }
  if FWelcome and not FModified and (FFileName = '') then
  begin
    FDoc.Reset;
    ApplyAppDefaults;
    BuildSampleDocument;
    FEditor.ResetState;
    FModified := False;
    DocumentReplaced;
    FWelcome := True;
  end;

  if FFindForm <> nil then
  begin
    OldFind := FFindForm;
    FindShown := OldFind.Visible;
    FFindForm := TFindForm.Create(Self);
    FFindForm.OnCommand := @FindCommand;
    FFindForm.Needle := OldFind.Needle;
    FFindForm.Replacement := OldFind.Replacement;
    FFindForm.Options := OldFind.Options;
    OldFind.Free;
    if FindShown then
      FFindForm.Open(FFindForm.Needle);
  end;
  if FSpellForm <> nil then
  begin
    EndSpelling;
    FreeAndNil(FSpellForm);
  end;

  FView.DocumentChanged;
  FCodes.DocumentChanged;
  UpdateCaption;
  UpdateStatus;
end;

procedure TMainForm.ChangeUILanguageQueued(Data: PtrInt);
begin
  ChangeUILanguage(UILanguageSetting);
end;

{ Timed backups left by a session that did not end normally are offered
  back, one at a time. }
procedure TMainForm.CheckBackupsOnStart(Data: PtrInt);
var
  Found: TOrphanBackups;
  I: Integer;
  DocName, Msg: string;
  Opened: Boolean;
  R: TModalResult;
begin
  Found := FindOrphanBackups(BackupDir);
  Opened := False;
  for I := 0 to High(Found) do
  begin
    if Found[I].Original <> '' then
      DocName := Found[I].Original
    else
      DocName := rsAnUntitledDocument;
    Msg := Format(rsOrphanBackup, [DocName, FormatDateTime('yyyy-mm-dd hh:nn', Found[I].Saved)]);
    if Opened then
      R := QuestionDlg(rsTimedBackup, Msg + LineEnding + LineEnding + rsOrphanAnotherOpen,
        mtWarning, [mrNo, rsDeleteIt, mrCancel, rsKeepForLater], 0)
    else
      R := QuestionDlg(rsTimedBackup, Msg + LineEnding + LineEnding + rsOrphanAsk,
        mtWarning, [mrYes, rsOpenIt, mrNo, rsDeleteIt, mrCancel, rsKeepForLater], 0);
    if R = mrYes then
    begin
      if not ConfirmDiscard then
        Continue;
      OpenFile(Found[I].FileName);
      { The backup becomes this session's own: it goes when the document is
        saved, and keeps protecting it until then. }
      AdoptBackup(Found[I].FileName, BackupDir);
      FFileName := '';
      FSuggestedName := Found[I].Original;
      FModified := True;
      FUnbackedChanges := True;
      FDirtySince := Now;
      UpdateCaption;
      Opened := True;
    end
    else if R = mrNo then
      RemoveBackup(Found[I].FileName);
  end;
  OfferShortcut;
end;

{ The Reveal Codes pane's menu: on a code, Edit code (as a double click
  does) and Delete code (as Delete just before it does); then what the
  document's menu has. }
procedure TMainForm.CodesContextPopup(Sender: TObject; MousePos: TPoint; var Handled: Boolean);
var
  Mi: TMenuItem;
  OnCode: Boolean;
begin
  Handled := True;
  FreeAndNil(FPopup);
  FPopup := TPopupMenu.Create(Self);
  Mi := FPopup.Items;
  if (MousePos.X = -1) and (MousePos.Y = -1) then
    OnCode := FCodes.CodeAtCaret(FPopupCodePara, FPopupCodeItem, FPopupCodeElement)
  else
    OnCode := FCodes.CodeAt(MousePos.X, MousePos.Y, FPopupCodePara, FPopupCodeItem,
      FPopupCodeElement);
  if OnCode then
  begin
    PopupItem(Mi, rsPopupEditCode, @DoPopupEditCode, not FReadOnly);
    PopupItem(Mi, rsPopupDeleteCode, @DoPopupDeleteCode, not FReadOnly);
    PopupItem(Mi, '-', nil);
  end;
  AddPopupEditItems(Mi);
  ShowPopup(FCodes, MousePos);
end;

function TMainForm.ConfirmDiscard: Boolean;
begin
  if not FModified then
    Exit(True);
  Result := MessageDlg(AppName, rsDiscardChanges,
    mtConfirmation, [mbYes, mbNo], 0) = mrYes;
end;

function TMainForm.CurrentFactor: Double;
begin
  Result := 1.0;
  if Scaled and (DesignTimePPI > 0) and (PixelsPerInch > 0) then
    Result := PixelsPerInch / DesignTimePPI;
end;

{ The paper new documents start on ([Page] DefaultPaper), with 1" margins. }
function TMainForm.DefaultPage: TPageSetup;
begin
  PaperPage(FPaper, Result);
end;

procedure TMainForm.DoAlignCenter(Sender: TObject);
begin
  FEditor.SetAlignment(paCenter);
end;

procedure TMainForm.DoAlignJustify(Sender: TObject);
begin
  FEditor.SetAlignment(paJustify);
end;

procedure TMainForm.DoAlignLeft(Sender: TObject);
begin
  FEditor.SetAlignment(paLeft);
end;

procedure TMainForm.DoAlignRight(Sender: TObject);
begin
  FEditor.SetAlignment(paRight);
end;

procedure TMainForm.DoBackupSettings(Sender: TObject);
var
  M, V: Integer;
  C: string;
begin
  M := FBackupMinutes;
  V := FVersions;
  C := FCopyFolder;
  if AskBackupSettings(M, V, C, BackupDir) then
  begin
    FBackupMinutes := M;
    FVersions := V;
    if C <> FCopyFolder then
      FCopyFailed := False;
    FCopyFolder := C;
    SaveSettings;
  end;
end;

procedure TMainForm.DoBlockProtect(Sender: TObject);
begin
  FEditor.ToggleBlockProtect;
end;

procedure TMainForm.DoBold(Sender: TObject);
begin
  FEditor.ToggleBold;
end;

procedure TMainForm.DoBulletList(Sender: TObject);
begin
  FEditor.ToggleList(lsBullet);
end;

procedure TMainForm.DoCellLines(Sender: TObject);
var
  Own: Boolean;
  Sides: TCellSides;
begin
  if not NeedTable then
    Exit;
  FEditor.CellLinesAtCaret(Own, Sides);
  if AskCellLines(Own, Sides) then
    FEditor.SetCellLines(Own, Sides);
end;

{ View > Center page: scrolls sideways to put the caret's page in the
  middle of the window. }
procedure TMainForm.DoCenterPage(Sender: TObject);
begin
  FView.CenterPage;
end;

procedure TMainForm.DoColumnBreak(Sender: TObject);
begin
  FEditor.InsertColumnBreak;
end;

procedure TMainForm.DoColumnLeft(Sender: TObject);
begin
  if NeedTable then
    FEditor.InsertTableColumn(False);
end;

procedure TMainForm.DoColumnRight(Sender: TObject);
begin
  if NeedTable then
    FEditor.InsertTableColumn(True);
end;

procedure TMainForm.DoColumns(Sender: TObject);
var
  D: TColumnDef;
begin
  D := FEditor.ParagraphFormatAtCaret.Columns;
  if AskColumns(D) then
    FEditor.SetColumns(D);
end;

{ Format > Quotes > Convert to smart (Tag 1) or straight (Tag 0) quotes:
  in the selection, or the whole document without one. }
procedure TMainForm.DoConvertQuotes(Sender: TObject);
var
  N: Integer;
begin
  FEditor.Mode := cmContent;
  N := FEditor.ConvertQuotes((Sender as TMenuItem).Tag = 1);
  if N = 0 then
    ShowMessage(rsQuotesNoneChanged)
  else
    ShowMessage(Format(rsQuotesChanged, [N]));
end;

procedure TMainForm.DoCopy(Sender: TObject);
var
  Field: TCustomEdit;
begin
  if OtherWindowActive(Field) then
  begin
    if Field <> nil then
      Field.CopyToClipboard;
    Exit;
  end;
  FEditor.Copy;
  if FEditor.ClipboardText <> '' then
    Clipboard.AsText := U8(FEditor.ClipboardText);
end;

procedure TMainForm.DoCreateTable(Sender: TObject);
var
  NC, NR: Integer;
  Sides: TCellSides;
begin
  if FEditor.InTableAtCaret then
  begin
    ShowMessage(rsTableInTable);
    Exit;
  end;
  if AskNewTable(NC, NR, Sides) then
    FEditor.InsertTable(NC, NR, Sides);
end;

procedure TMainForm.DocumentReplaced;
begin
  FWelcome := False;
  RebuildStyleMenu;
  EndSpelling;
  RemoveOwnBackup(BackupDir);
  FUnbackedChanges := False;
  FBackupFailed := False;
  FSuggestedName := '';
end;

{ Insert > Custom line: the Horizontal Line dialog first, as WordPerfect's
  Graphics > Custom Line. }
procedure TMainForm.DoCustomLine(Sender: TObject);
var
  O: THorzLineOptions;
begin
  O := DefaultLineOptions;
  if AskHorzLine(O) then
    FEditor.InsertHorizontalLine(O);
end;

procedure TMainForm.DoCut(Sender: TObject);
var
  Field: TCustomEdit;
begin
  if OtherWindowActive(Field) then
  begin
    if Field <> nil then
      Field.CutToClipboard;
    Exit;
  end;
  FEditor.Cut;
  if FEditor.ClipboardText <> '' then
    Clipboard.AsText := U8(FEditor.ClipboardText);
end;

procedure TMainForm.DoDeleteColumn(Sender: TObject);
begin
  if NeedTable then
    FEditor.DeleteTableColumn;
end;

procedure TMainForm.DoDeleteRow(Sender: TObject);
begin
  if NeedTable then
    FEditor.DeleteTableRow;
end;

procedure TMainForm.DoDeleteTable(Sender: TObject);
begin
  if NeedTable and (MessageDlg(rsDeleteTable, rsDeleteTableAsk,
    mtConfirmation, [mbYes, mbNo], 0) = mrYes) then
    FEditor.DeleteTable;
end;

procedure TMainForm.DoDocumentInfo(Sender: TObject);

  function Line(const ALabel: string; N: Integer): string;
  begin
    Result := ALabel + ': ' + FormatFloat('#,##0', N) + LineEnding;
  end;

var
  C: TDocumentCounts;
  S: TTextCounts;
  Msg: string;
begin
  C := CountDocument(FDoc);
  Msg := Line(rsInfoWords, C.Body.Words) +
    Line(rsInfoCharacters, C.Body.Characters) +
    Line(rsInfoCharactersNoSpaces, C.Body.CharactersNoSpaces) +
    Line(rsInfoParagraphs, C.Body.Paragraphs) +
    Line(rsInfoPages, FView.PageCountForStatus);
  if C.NoteCount > 0 then
    Msg := Msg + LineEnding + Line(rsInfoFootnotes, C.NoteCount) +
      Line(rsInfoWordsInFootnotes, C.Notes.Words);
  if FEditor.HasSelection then
  begin
    S := CountText(FEditor.SelectedText);
    Msg := Msg + LineEnding + rsInfoInSelection + LineEnding +
      Line(rsInfoWords, S.Words) + Line(rsInfoCharacters, S.Characters);
  end;
  if FDoc.LegalFiling then
    Msg := Msg + LineEnding + rsInfoLegalFiling + LineEnding;
  if FFileName <> '' then
    Msg := ExtractFileName(FFileName) + LineEnding + LineEnding + Msg;
  MessageDlg(rsDocumentInformation, Msg, mtInformation, [mbOK], 0);
end;

procedure TMainForm.DoDocumentSettings(Sender: TObject);
var
  T: UnicodeString;
  Legal: Boolean;
  Foot, Endn: TPageNumStyle;
begin
  T := FDoc.Title;
  Legal := FDoc.LegalFiling;
  Foot := FDoc.FootnoteStyle;
  Endn := FDoc.EndnoteStyle;
  if AskDocumentSettings(T, Legal, Foot, Endn) then
    FEditor.SetDocumentSettings(T, Legal, Foot, Endn);
end;

procedure TMainForm.DoEditFootnote(Sender: TObject);
var
  P, E: Integer;
begin
  if FEditor.FootnoteNearCaret(P, E) then
    EditFootnoteAt(P, E)
  else
    ShowMessage(rsNoFootnoteHere);
end;

{ Help > Edit settings file.  The settings in memory are written first, so
  that the file shows them; after a save the file is read back and applied
  (the window's place is left alone: it is written again on closing). }
procedure TMainForm.DoEditSettings(Sender: TObject);
var
  Before: string;
begin
  SaveSettings;
  Before := UILanguageSetting;
  if not FileExists(FSettings.FileName) then
  begin
    MessageDlg(rsSettingsFile, rsSettingsNotCreated +
      LineEnding + FSettings.FileName, mtError, [mbOK], 0);
    Exit;
  end;
  if not EditSettingsFile(FSettings.FileName) then
    Exit;
  FSettings.Free;
  FSettings := TAppSettings.Create(SettingsFileName);
  LoadSettings;
  { A new [Interface] Language takes effect at once, as from the menu. }
  if not SameText(UILanguageSetting, Before) then
    QueueUILanguage;
  FView.Invalidate;
  UpdateStatus;
end;

procedure TMainForm.DoEditStyles(Sender: TObject);
begin
  ShowStylesWindow(FEditor, FDoc);
  if FDoc.StylesRevision <> FStyleMenuRevision then
    RebuildStyleMenu;
  if FView.CanFocus then
    FView.SetFocus;
end;

procedure TMainForm.DoEmDash(Sender: TObject);
begin
  FEditor.TypeText(WideChar($2014));
end;

procedure TMainForm.DoEnDash(Sender: TObject);
begin
  FEditor.TypeText(WideChar($2013));
end;

procedure TMainForm.DoEndnote(Sender: TObject);
var
  Src, NewDoc: TDocument;
  SrcOwner: specialize TOwned<TDocument>;
  Occ: THFOccurrence;
begin
  Src := SrcOwner.Own(NewContentDocument(FDoc.Defaults));
  Src.ShareStyles(FDoc);
  Occ := hoEveryPage;
  if EditInWindow(rsEndnote, ckFootnote, True, Src, Occ, NewDoc) then
    FEditor.InsertFootnote(NewDoc, True);
  if FView.CanFocus then
    FView.SetFocus;
end;

{ Insert > Endnote placement, as WordPerfect asks: restart the numbers? }
procedure TMainForm.DoEndnotePlacement(Sender: TObject);
begin
  case MessageDlg(AppName, rsEndnoteRestart, mtConfirmation, [mbYes, mbNo, mbCancel], 0) of
    mrYes: FEditor.InsertCode(TEndnotePlaceElement.Create(True));
    mrNo: FEditor.InsertCode(TEndnotePlaceElement.Create(False));
  end;
end;

procedure TMainForm.DoEnvelope(Sender: TObject);
begin
  ApplySheet(Envelope10);
end;

procedure TMainForm.DoExportDocx(Sender: TObject);
var
  D: TSaveDialog;
  Target: string;
begin
  D := TSaveDialog.Create(Self);
  try
    D.InitialDir := FLastDir;
    D.Filter := Format(rsFilterDocx, [DocxExtension]) + '|*' + DocxExtension;
    D.DefaultExt := Copy(DocxExtension, 2, MaxInt);
    D.Options := D.Options + [ofOverwritePrompt];
    if FFileName <> '' then
      D.FileName := ChangeFileExt(ExtractFileName(FFileName), DocxExtension);
    if not RunDialog(D) then
      Exit;
    Target := D.FileName;
  finally
    D.Free;
  end;
  try
    SaveDocumentAsDocx(FDoc, Target);
    FStatus.SimpleText := Format(rsExportedTo, [Target]);
  except
    on E: Exception do
      ReportError(Format(rsCannotExport, [Target]), E);
  end;
end;

procedure TMainForm.DoExportOdt(Sender: TObject);
var
  D: TSaveDialog;
  Target: string;
begin
  D := TSaveDialog.Create(Self);
  try
    D.InitialDir := FLastDir;
    D.Filter := Format(rsFilterOdt, [OdtExtension]) + '|*' + OdtExtension;
    D.DefaultExt := Copy(OdtExtension, 2, MaxInt);
    D.Options := D.Options + [ofOverwritePrompt];
    if FFileName <> '' then
      D.FileName := ChangeFileExt(ExtractFileName(FFileName), OdtExtension);
    if not RunDialog(D) then
      Exit;
    Target := D.FileName;
  finally
    D.Free;
  end;
  try
    SaveDocumentAsOdt(FDoc, Target);
    FStatus.SimpleText := Format(rsExportedTo, [Target]);
  except
    on E: Exception do
      ReportError(Format(rsCannotExport, [Target]), E);
  end;
end;

procedure TMainForm.DoExportPdf(Sender: TObject);
var
  D: TSaveDialog;
  Target: string;
  Pages: Integer;
begin
  D := TSaveDialog.Create(Self);
  try
    D.InitialDir := FLastDir;
    D.Filter := rsFilterPdf + '|*.pdf';
    D.DefaultExt := 'pdf';
    D.Options := D.Options + [ofOverwritePrompt];
    if FFileName <> '' then
      D.FileName := ChangeFileExt(ExtractFileName(FFileName), '.pdf');
    if not RunDialog(D) then
      Exit;
    Target := D.FileName;
  finally
    D.Free;
  end;
  try
    Pages := WritePdf(Target);
    FStatus.SimpleText := Format(rsExportedPdf, [Pages, Target]);
  except
    on E: Exception do
      MessageDlg(AppName, Format(rsPdfFailed, [E.Message]), mtError, [mbOK], 0);
  end;
end;

procedure TMainForm.DoExportText(Sender: TObject);
var
  D: TSaveDialog;
  Target: string;
begin
  D := TSaveDialog.Create(Self);
  try
    D.InitialDir := FLastDir;
    D.Filter := Format(rsFilterText, [TextExtension]) + '|*' + TextExtension;
    D.DefaultExt := Copy(TextExtension, 2, MaxInt);
    D.Options := D.Options + [ofOverwritePrompt];
    if FFileName <> '' then
      D.FileName := ChangeFileExt(ExtractFileName(FFileName), TextExtension);
    if not RunDialog(D) then
      Exit;
    Target := D.FileName;
  finally
    D.Free;
  end;
  try
    SaveDocumentAsText(FDoc, Target);
    FStatus.SimpleText := Format(rsExportedText, [Target]);
  except
    on E: Exception do
      ReportError(Format(rsCannotExport, [Target]), E);
  end;
end;

procedure TMainForm.DoExportWpd(Sender: TObject);
var
  D: TSaveDialog;
  Target: string;
  Lost: Integer;
begin
  D := TSaveDialog.Create(Self);
  try
    D.InitialDir := FLastDir;
    D.Filter := Format(rsFilterWpd51, [WpdExtension]) + '|*' + WpdExtension;
    D.DefaultExt := Copy(WpdExtension, 2, MaxInt);
    D.Options := D.Options + [ofOverwritePrompt];
    if FFileName <> '' then
      D.FileName := ChangeFileExt(ExtractFileName(FFileName), WpdExtension);
    if not RunDialog(D) then
      Exit;
    Target := D.FileName;
  finally
    D.Free;
  end;
  try
    Lost := SaveDocumentAsWpd(FDoc, Target);
    if Lost > 0 then
      FStatus.SimpleText := Format(rsExportedWpdLost, [Target, Lost])
    else
      FStatus.SimpleText := Format(rsExportedTo, [Target]);
  except
    on E: Exception do
      ReportError(Format(rsCannotExport, [Target]), E);
  end;
end;

{ Labels > Fill the sheet with this label: copies of the caret's label in
  every label after it on its sheet. }
procedure TMainForm.DoFillLabels(Sender: TObject);
var
  First, Last, FromPg, TillPg, Cells: Integer;
begin
  if not FDoc.Sheet.Active then
  begin
    ShowMessage(rsFillNoSheet);
    Exit;
  end;
  if not FView.PageMode then
  begin
    FView.PageMode := True;
    FMiPage.Checked := True;
  end;
  Cells := SheetCellCount(FDoc.Sheet);
  FEditor.LabelAtCaret(First, Last);
  FView.ParagraphPages(First, Last, FromPg, TillPg);
  if TillPg <> FromPg then
    ShowMessage(rsFillTooLong)
  else if TillPg mod Cells = Cells - 1 then
    ShowMessage(rsFillLastOnSheet)
  else if not FEditor.FillLabel(Cells - 1 - TillPg mod Cells) then
    ShowMessage(rsFillEmpty);
end;

procedure TMainForm.DoFind(Sender: TObject);
var
  Seed: UnicodeString;
begin
  if FFindForm = nil then
  begin
    FFindForm := TFindForm.Create(Self);
    FFindForm.OnCommand := @FindCommand;
  end;
  Seed := '';
  if FEditor.HasSelection then
  begin
    Seed := FEditor.SelectedText;
    if (Pos(#10, Seed) > 0) or (Pos(#13, Seed) > 0) or (Length(Seed) > 200) then
      Seed := '';
  end;
  FFindForm.Open(Seed);
end;

procedure TMainForm.DoFindNext(Sender: TObject);
begin
  DoFindStep(False);
end;

procedure TMainForm.DoFindPrevious(Sender: TObject);
begin
  DoFindStep(True);
end;

procedure TMainForm.DoFindStep(ABackward: Boolean);
begin
  if (FFindForm = nil) or (FFindForm.Needle = '') then
  begin
    DoFind(nil);
    Exit;
  end;
  FEditor.Mode := cmContent;
  if FEditor.Find(FFindForm.Needle, FFindForm.Options, ABackward) then
    FFindForm.SetStatus('')
  else
    FFindForm.SetStatus(rsNotFound);
end;

procedure TMainForm.DoFirstLineIndent(Sender: TObject);
var
  Points: Double;
  FromHere: Boolean;
begin
  Points := FEditor.ParagraphFormatAtCaret.FirstLineIndent;
  FromHere := True;
  if not AskFirstLineIndent(Points, FromHere) then
    Exit;
  try
    FEditor.SetFirstLineIndent(Points, FromHere);
  except
    on E: Exception do
      ReportError(rsCannotSetIndent, E);
  end;
end;

procedure TMainForm.DoFootnote(Sender: TObject);
var
  Src, NewDoc: TDocument;
  SrcOwner: specialize TOwned<TDocument>;
  Occ: THFOccurrence;
begin
  Src := SrcOwner.Own(NewContentDocument(FDoc.Defaults));
        Src.ShareStyles(FDoc);
  Occ := hoEveryPage;
  if EditInWindow(rsFootnote, ckFootnote, False, Src, Occ, NewDoc) then
    FEditor.InsertFootnote(NewDoc);
  if FView.CanFocus then
    FView.SetFocus;
end;

procedure TMainForm.DoGraphicProperties(Sender: TObject);
var
  P, EI: Integer;
  E: TImageElement;
  W: Double;
  Place: TImagePlacement;
begin
  if not FEditor.GraphicBeforeCaret(P, EI) then
  begin
    ShowMessage(rsCaretAfterGraphic);
    Exit;
  end;
  E := TImageElement(FDoc.Paragraphs[P][EI]);
  W := E.Width;
  Place := E.Placement;
  if not AskGraphic(UTF8Encode(E.Name), W, Place) then
    Exit;
  FEditor.ReplaceCode(P, EI, TImageElement.CreatePlaced(E.Image, W, E.Name, Place));
end;

procedure TMainForm.DoHardHyphen(Sender: TObject);
begin
  FEditor.TypeText(WideChar($2011));
end;

procedure TMainForm.DoHardSpace(Sender: TObject);
begin
  FEditor.TypeText(WideChar($00A0));
end;

{ Insert > Horizontal line (Ctrl+F11, as in WordPerfect). }
procedure TMainForm.DoHorizontalLine(Sender: TObject);
begin
  FEditor.InsertHorizontalLine(DefaultLineOptions);
end;

procedure TMainForm.DoIndentLess(Sender: TObject);
begin
  FEditor.ChangeLeftIndent(-36);
end;

procedure TMainForm.DoIndentMore(Sender: TObject);
begin
  FEditor.ChangeLeftIndent(36);
end;

procedure TMainForm.DoInsertDate(Sender: TObject);
begin
  FEditor.TypeText(DateText(Now, FDateFormat, FDateCapitals, FDateSettings));
end;

procedure TMainForm.DoInsertGraphic(Sender: TObject);
begin
  InsertGraphicFile(InlinePlacement);
end;

{ A picture attached to the page: as large as fits inside the text area of
  the page (for a label, inside its margin), centred.  Graphic properties
  changes any of that afterwards. }
procedure TMainForm.DoInsertPageGraphic(Sender: TObject);
begin
  InsertGraphicFile(PagePlacement(ihCenter, ivMiddle));
end;

{ Insert > Symbol: each item's Tag is its character. }
procedure TMainForm.DoInsertSymbol(Sender: TObject);
begin
  FEditor.TypeText(WideChar((Sender as TMenuItem).Tag));
end;

procedure TMainForm.DoItalic(Sender: TObject);
begin
  FEditor.ToggleItalic;
end;

procedure TMainForm.DoJoinCells(Sender: TObject);
begin
  if not NeedTable then
    Exit;
  try
    FEditor.JoinCells;
  except
    on E: EDocumentError do
      ShowMessage(E.Message + '.');
  end;
end;

procedure TMainForm.DoLabelsCustom(Sender: TObject);
var
  V: array[0..10] of string;
  Form: TSheetForm;
begin
  V[0] := '8.5';  V[1] := '11';
  V[2] := '4';    V[3] := '1.33';
  V[4] := '2';    V[5] := '7';
  V[6] := '0.15'; V[7] := '0.85';
  V[8] := '4.2';  V[9] := '1.33';
  V[10] := '0.1';
  if AskGridSheet(rsCustomLabelSheet, V, Form) then
    ApplySheet(Form);
end;

procedure TMainForm.DoLabelsOL100(Sender: TObject);
begin
  ApplySheet(LabelsOL100);
end;

procedure TMainForm.DoLabelsOL125(Sender: TObject);
begin
  ApplySheet(LabelsOL125);
end;

procedure TMainForm.DoLabelsOL125Half(Sender: TObject);
begin
  ApplySheet(LabelsOL125Half);
end;

procedure TMainForm.DoLabelsOL25(Sender: TObject);
begin
  ApplySheet(LabelsOL25);
end;

procedure TMainForm.DoLanguage(Sender: TObject);
var
  S: string;
begin
  S := U8(FEditor.FormattingAtCaret.Language);
  if InputQuery(rsLanguage, rsLanguageTagExample, S) and
    (Trim(S) <> '') then
    FEditor.SetLanguage(UTF8Decode(Trim(S)));
end;

procedure TMainForm.DoLicense(Sender: TObject);
begin
  ShowTextWindow(Format(rsLicenseTitle, [AppName]), LicenseText);
end;

procedure TMainForm.DoListBody(Sender: TObject);
begin
  FEditor.ToggleList(lsBody);
end;

procedure TMainForm.DoListLevelIn(Sender: TObject);
begin
  FEditor.ChangeListLevel(1);
end;

procedure TMainForm.DoListLevelOut(Sender: TObject);
begin
  FEditor.ChangeListLevel(-1);
end;

procedure TMainForm.DoListScheme(Sender: TObject);
var
  R: TModalResult;
  Scheme: TNumberScheme;
begin
  R := QuestionDlg(rsOutlineStyle,
    rsOutlineStyleAsk + LineEnding + LineEnding +
    rsOutlineParagraphSample + LineEnding +
    rsOutlineOutlineSample + LineEnding +
    rsOutlineLegalSample,
    mtCustom, [mrYes, rsOutlineParagraph, mrNo, rsOutlineOutline, mrAll, rsOutlineLegal,
    mrCancel, rsCancel], 0);
  case R of
    mrYes: Scheme := nsParagraph;
    mrNo: Scheme := nsOutline;
    mrAll: Scheme := nsLegal;
  else
    Exit;
  end;
  if not FEditor.SetListScheme(Scheme) then
    ShowMessage(rsNotInNumberedList);
end;

procedure TMainForm.DoListStart(Sender: TObject);
var
  S: string;
  N: Integer;
begin
  S := '1';
  if not InputQuery(rsStartNumberingAt, rsStartNumberingPrompt, S) then
    Exit;
  if not TryStrToInt(Trim(S), N) or (N < 0) then
  begin
    ShowMessage(rsWholeNumber0);
    Exit;
  end;
  FEditor.SetListStart(N);
end;

procedure TMainForm.DoLtr(Sender: TObject);
begin
  FEditor.SetDirection(tdLTR);
end;

{ Make It Fit measures like the PDF does, so the result is what prints. }
procedure TMainForm.DoMakeItFit(Sender: TObject);
var
  Provider: TPdfFontProvider;
  Measurer: TPdfMeasurer;
  Report: TFitReport;
  Current: Integer;
  Refusal: string;
begin
  { Said before the dialog, so no choices are made for nothing. }
  Refusal := FitRefusal(FDoc);
  if Refusal <> '' then
  begin
    MessageDlg(rsMakeItFit, Refusal, mtInformation, [mbOK], 0);
    Exit;
  end;
  Provider := TPdfFontProvider.Create;
  Measurer := TPdfMeasurer.Create(Provider);
  try
    try
      Current := PageCountOf(FDoc, Measurer);
      if not FFitAsked then
        FFit.Pages := Current;
      if not AskMakeItFit(Current, FFit) then
        Exit;
      FFitAsked := True;
      Screen.Cursor := crHourGlass;
      try
        Report := MakeItFit(FEditor, Measurer, FFit);
      finally
        Screen.Cursor := crDefault;
      end;
      ShowMessage(Report.Message);
    except
      on E: Exception do
        ReportError(rsCannotFit, E);
    end;
  finally
    Measurer.Free;
    Provider.Free;
  end;
end;

procedure TMainForm.DoNew(Sender: TObject);
begin
  if not ConfirmDiscard then
    Exit;
  SetReadOnly(False);
  FDoc.Reset;
  ApplyAppDefaults;
  FFileName := '';
  FEditor.ResetState;
  FModified := False;
  DocumentReplaced;
  UpdateCaption;
  UpdateStatus;
end;

procedure TMainForm.DoNewPageNumber(Sender: TObject);
var
  S: string;
  N: Integer;
begin
  S := '1';
  if not InputQuery(rsNewPageNumber, rsNumberThisPage, S) then
    Exit;
  if not TryStrToInt(Trim(S), N) or (N < 1) then
  begin
    ShowMessage(rsWholeNumber1);
    Exit;
  end;
  FEditor.InsertPageNumbering(TPageNumberingElement.CreateRestart(N), False);
end;

procedure TMainForm.DoNormalize(Sender: TObject);
var
  N: Integer;
begin
  N := FEditor.NormalizeDocument;
  ShowMessage(Format(rsRedundantRemoved, [N]));
end;

procedure TMainForm.DoNormalPages(Sender: TObject);
begin
  if FReadOnly then
  begin
    ReadOnlyRefused;
    Exit;
  end;
  FDoc.Sheet := NoSheet;
  FEditor.SetPageSetup(DefaultPage, True);
  EditorDocumentChanged(nil);
  UpdateStatus;
end;

{ Insert > Footnote separator: the line above the footnotes and the space
  between them, for the whole document. }
procedure TMainForm.DoNoteSeparator(Sender: TObject);
var
  Sep: TNoteSeparator;
begin
  Sep := FDoc.NoteSeparator;
  if AskNoteSeparator(Sep) then
    FEditor.SetNoteSeparator(Sep);
end;

procedure TMainForm.DoNumberList(Sender: TObject);
begin
  FEditor.ToggleList(lsNumber);
end;

procedure TMainForm.DoOpen(Sender: TObject);
var
  D: TOpenDialog;
  DOwner: specialize TOwned<TOpenDialog>;
begin
  if not ConfirmDiscard then
    Exit;
  D := DOwner.Own(TOpenDialog.Create(Self));
  D.InitialDir := FLastDir;
  D.Filter := OpenFilter;
  if RunDialog(D) then
    OpenFile(D.FileName);
end;

{ Help > Open sample document: the samples that come with the program are
  copied to a folder the user owns (see SampleFiles), any already there
  left as they are, and the Open dialog starts in that folder.  The folder
  is not remembered as the last one used. }
procedure TMainForm.DoOpenSample(Sender: TObject);
var
  Source, Dest: string;
  Copied: Integer;
  D: TOpenDialog;
  DOwner: specialize TOwned<TOpenDialog>;
begin
  if not ConfirmDiscard then
    Exit;
  Source := FindSampleSource;
  if Source = '' then
  begin
    MessageDlg(AppName, Format(rsSamplesMissing, [AppName]), mtError, [mbOK], 0);
    Exit;
  end;
  Dest := SampleCopyFolder;
  if not CopyMissingSamples(Source, Dest, Copied) then
  begin
    MessageDlg(AppName, rsSamplesNotCopied + LineEnding +
      ExcludeTrailingPathDelimiter(Dest), mtWarning, [mbOK], 0);
    if not DirectoryExists(Dest) then
      Exit;
  end;
  D := DOwner.Own(TOpenDialog.Create(Self));
  D.Title := rsOpenSampleTitle;
  D.InitialDir := Dest;
  D.Filter := OpenFilter;
  if D.Execute and (D.FileName <> '') then
    OpenFile(D.FileName);
end;

procedure TMainForm.DoPageBreak(Sender: TObject);
begin
  FEditor.InsertPageBreak;
end;

procedure TMainForm.DoPageNumbering(Sender: TObject);
var
  Pos: TPageNumPosition;
  Sty: TPageNumStyle;
  Whole: Boolean;
begin
  Pos := ppBottomCenter;
  Sty := psArabic;
  Whole := (FEditor.Caret.Paragraph = 0) or (FDoc.ParagraphCount = 1);
  if AskPageNumbering(Pos, Sty, Whole, True) then
    FEditor.InsertPageNumbering(TPageNumberingElement.CreateFormat(Pos, Sty), Whole);
end;

procedure TMainForm.DoPageSetupAll(Sender: TObject);
begin
  PageSetupDialog(True);
end;

procedure TMainForm.DoPageSetupHere(Sender: TObject);
begin
  PageSetupDialog(False);
end;

{ View > Page width: the zoom follows the window until zoomed by hand. }
procedure TMainForm.DoPageWidth(Sender: TObject);
begin
  FView.FitPageWidth := True;
end;

procedure TMainForm.DoParagraph(Sender: TObject);
var
  St: TFormattingState;
  Vals: array[0..6] of string;
  LeftInd, RightInd, FirstInd, Before, After, Line, LineH: Double;
begin
  St := FEditor.ParagraphFormatAtCaret;
  Vals[0] := NumText(St.LeftIndent);
  Vals[1] := NumText(St.RightIndent);
  Vals[2] := NumText(St.FirstLineIndent);
  Vals[3] := NumText(St.SpaceBefore);
  Vals[4] := NumText(St.SpaceAfter);
  Vals[5] := NumText(St.LineSpacing);
  Vals[6] := NumText(St.LineHeight);
  if not AskFields(rsParagraph, [rsParaLeft, rsParaRight, rsParaFirst, rsParaBefore,
    rsParaAfter, rsParaLineSpacing, rsParaLineHeight], Vals) then
    Exit;
  if not (ParseNum(Vals[0], LeftInd) and ParseNum(Vals[1], RightInd) and ParseNum(Vals[2], FirstInd) and
    ParseNum(Vals[3], Before) and ParseNum(Vals[4], After) and ParseNum(Vals[5], Line) and
    ParseNum(Vals[6], LineH)) or
    (LeftInd < 0) or (RightInd < 0) or (Before < 0) or (After < 0) or (Line <= 0) or
    (LineH < 0) then
  begin
    ShowMessage(rsParaBad);
    Exit;
  end;
  FEditor.BeginGroup(rsUndoParagraphFormat);
  try
    FEditor.SetIndents(LeftInd, RightInd, FirstInd);
    FEditor.SetSpacing(Before, After, Line);
    { Only a changed height gets a code, so paragraphs formatted here do not
      all collect [LINE HEIGHT:AUTO]. }
    if Abs(LineH - St.LineHeight) > 1e-9 then
      FEditor.SetLineHeight(LineH);
  finally
    FEditor.EndGroup;
  end;
end;

procedure TMainForm.DoPaste(Sender: TObject);
var
  Field: TCustomEdit;
begin
  if OtherWindowActive(Field) then
  begin
    if Field <> nil then
      Field.PasteFromClipboard;
    Exit;
  end;
  FEditor.PasteExternal(UTF8Decode(Clipboard.AsText));
end;

{ Page > Pleading paper: a [Pleading] code, with the pleading paper in
  force at the caret filled in (28 lines, 24 points apart, when none). }
procedure TMainForm.DoPleading(Sender: TObject);
var
  P, E: Integer;
  On, Grid, Whole: Boolean;
  Lines: Integer;
  Spacing: Double;
  El: TInlineElement;
begin
  On := True;
  Lines := PleadingDefaultLines;
  Spacing := PleadingDefaultSpacing;
  { The last pleading code before the caret. }
  for P := 0 to FEditor.Caret.Paragraph do
    for E := 0 to FDoc.Paragraphs[P].Count - 1 do
    begin
      El := FDoc.Paragraphs[P][E];
      if (P = FEditor.Caret.Paragraph) and (E >= FEditor.Caret.Slot) then
        Break;
      if El.Kind = ikPleading then
      begin
        On := not TPleadingElement(El).IsOn;   { offer the other choice }
        if TPleadingElement(El).IsOn then
        begin
          Lines := TPleadingElement(El).Lines;
          Spacing := TPleadingElement(El).Spacing;
        end;
      end;
    end;
  Grid := True;
  Whole := (FEditor.Caret.Paragraph = 0) or (FDoc.ParagraphCount = 1);
  if not AskPleading(On, Lines, Spacing, Grid, Whole, True) then
    Exit;
  if On then
    FEditor.InsertPleading(TPleadingElement.Create(Lines, Spacing), Whole, Grid)
  else
    FEditor.InsertPleading(TPleadingElement.Create(0, Spacing), Whole, False);
end;

procedure TMainForm.DoPopupAddWord(Sender: TObject);
begin
  if FSpeller = nil then
    Exit;
  FSpeller.AddWord(FPopupWord.Word);
  try
    AppendWordToList(PersonalDictionaryFile, FPopupWord.Word);
  except
    on E: Exception do
      ReportError(Format(rsPersonalNotSaved, [PersonalDictionaryFile]), E);
  end;
end;

procedure TMainForm.DoPopupDeleteCode(Sender: TObject);
begin
  FEditor.Mode := cmCodes;
  FEditor.SetCaret(FPopupCodePara, FPopupCodeItem, False);
  FEditor.DeleteForward;
end;

procedure TMainForm.DoPopupEditCode(Sender: TObject);
begin
  EditCodeRequested(FCodes, FPopupCodePara, FPopupCodeElement);
end;

procedure TMainForm.DoPopupEditNote(Sender: TObject);
begin
  if (FPopupCodePara >= 0) and (FPopupCodePara < FDoc.ParagraphCount) and
    (FPopupCodeElement >= 0) and (FPopupCodeElement < FDoc.Paragraphs[FPopupCodePara].Count) and
    (FDoc.Paragraphs[FPopupCodePara][FPopupCodeElement].Kind = ikFootnote) then
    EditFootnoteAt(FPopupCodePara, FPopupCodeElement);
end;

procedure TMainForm.DoPopupSuggestion(Sender: TObject);
var
  I: Integer;
begin
  I := (Sender as TMenuItem).Tag;
  if (I < 0) or (I > High(FPopupSuggestions)) then
    Exit;
  ChangeSpellWord(FEditor, FPopupPara, FPopupWord, FPopupSuggestions[I]);
end;

procedure TMainForm.DoPostalFont(Sender: TObject);
begin
  FEditor.SetFontFamily(AddressFont);
end;

procedure TMainForm.DoPostNet(Sender: TObject);
var
  Vals: array[0..0] of string;
  Digits: string;
  Png: TBytes;
  W, H: Integer;
  Img: IWpImage;
begin
  Vals[0] := GuessPostalDigits;
  if not AskFields(rsInsertPostNet, [rsPostNetDigits], Vals) then
    Exit;
  Digits := ExtractPostalDigits(UTF8Decode(Vals[0]));
  if not PostNetDigitsValid(Digits) then
  begin
    ShowMessage(rsPostNetBad);
    Exit;
  end;
  try
    Png := RenderPostNet(Digits, W, H);
    Img := CreateImage(Png);
    FEditor.BeginGroup(rsUndoPostNet);
    try
      { The barcode goes on a line of its own below the caret's text. }
      if FDoc.Paragraphs[FEditor.Caret.Paragraph].PlainText <> '' then
        FEditor.InsertParagraphBreak;
      FEditor.InsertGraphic(Img, UTF8Decode('PostNet ' + Digits), PostNetWidthPoints(Digits));
    finally
      FEditor.EndGroup;
    end;
  except
    on E: Exception do
      ReportError(rsCannotInsertBarcode, E);
  end;
end;

procedure TMainForm.DoPrint(Sender: TObject);
var
  Printers: TStringList;
  DefaultName, Printer, Temp, Msg: string;
  Copies: Integer;
  Choice: TNativePrintChoice;
  Kind: TNativePrintResult;
  ToFile: Boolean;
  Save: TSaveDialog;
begin
  Choice.Options := TStringList.Create;
  try
    try
      Kind := RunNativePrintDialog(Self, FFileName,
        AppDataFolder + 'print-settings.ini', Choice);
    except
      on E: Exception do
      begin
        ReportError(rsCannotPrint, E);
        Exit;
      end;
    end;
    if Kind = npCancelled then
      Exit;
    if Kind = npUnavailable then
    begin
      { OpenWP's own dialog, with "Print to file" as its last entry. }
      Printers := TStringList.Create;
      try
        ListPrinters(Printers, DefaultName);
        Printer := FPrinter;
        Copies := FCopies;
        if not AskPrint(Printers, DefaultName, Printer, Copies, ToFile) then
          Exit;
      finally
        Printers.Free;
      end;
      if ToFile then
      begin
        Save := TSaveDialog.Create(Self);
        try
          Save.Title := rsPrintToFile;
          Save.InitialDir := FLastDir;
          Save.Filter := rsFilterPdfFile + '|*.pdf|' + rsFilterPsFile + '|*.ps';
          Save.DefaultExt := 'pdf';
          Save.Options := Save.Options + [ofOverwritePrompt];
          if FFileName <> '' then
            Save.FileName := ChangeFileExt(ExtractFileName(FFileName), '.pdf')
          else
            Save.FileName := rsUntitled + '.pdf';
          if not RunDialog(Save) then
            Exit;
          Choice.FileName := Save.FileName;
          if (Save.FilterIndex = 2) or SameText(ExtractFileExt(Save.FileName), '.ps') then
            Choice.Format := 'ps'
          else
            Choice.Format := 'pdf';
        finally
          Save.Free;
        end;
        Kind := npFile;
      end
      else
      begin
        Kind := npPrinter;
        Choice.Printer := Printer;
        Choice.Copies := Copies;
        FCopies := Copies;
      end;
    end;
    if Kind = npPrinter then
      FPrinter := Choice.Printer;

    Temp := IncludeTrailingPathDelimiter(GetTempDir(False)) + 'openwp-print-' +
      IntToStr(GetProcessID) + '.pdf';
    Msg := '';
    try
      try
        WritePdf(Temp);
        if Kind = npFile then
          Msg := SavePdfAs(Temp, Choice.FileName, Choice.Format, Choice.PageRanges)
        else
          Msg := PrintPdfFileEx(Temp, Choice.Printer, Choice.Copies, Choice.Options);
      finally
        { The spooler has its own copy once the print command has returned. }
        if FileExists(Temp) and (Msg <> rsOpenedInViewer) and (Msg <> rsOpenedWindows) then
          DeleteFile(Temp);
      end;
      ShowMessage(Msg);
    except
      on E: Exception do
        ReportError(rsCannotPrint, E);
    end;
  finally
    Choice.Options.Free;
  end;
end;

procedure TMainForm.DoPrivacy(Sender: TObject);
begin
  ShowTextWindow(Format(rsPrivacyTitle, [AppName]), PrivacyText);
end;

{ Help > Open program folder: the folder holding the program, with
  OpenWP.exe (or the AppImage) selected where the file manager can do
  that: for finding a portable copy, or the dictionaries and translations
  beside the program. }
procedure TMainForm.DoProgramFolder(Sender: TObject);
var
  F: string;
begin
  F := ProgramFile;
  if not ShowInFileManager(F) then
    MessageDlg(AppName, rsFolderNotOpened + LineEnding + ExtractFileDir(F),
      mtError, [mbOK], 0);
end;

procedure TMainForm.DoQuit(Sender: TObject);
begin
  Close;
end;

procedure TMainForm.DoRedo(Sender: TObject);
var
  Field: TCustomEdit;
begin
  { Text fields have no redo. }
  if OtherWindowActive(Field) then
    Exit;
  FEditor.Redo;
end;

procedure TMainForm.DoRowAbove(Sender: TObject);
begin
  if NeedTable then
    FEditor.InsertTableRow(False);
end;

procedure TMainForm.DoRowBelow(Sender: TObject);
begin
  if NeedTable then
    FEditor.InsertTableRow(True);
end;

procedure TMainForm.DoRtl(Sender: TObject);
begin
  FEditor.SetDirection(tdRTL);
end;

procedure TMainForm.DoSave(Sender: TObject);
begin
  if (FFileName = '') or FReadOnly then
    DoSaveAs(Sender)
  else
    SaveTo(FFileName);
end;

procedure TMainForm.DoSaveAs(Sender: TObject);
var
  D: TSaveDialog;
  DOwner: specialize TOwned<TSaveDialog>;
  Target: string;
begin
  D := DOwner.Own(TSaveDialog.Create(Self));
  D.InitialDir := FLastDir;
  D.Filter := Format(rsFilterOpenWP, [PackageExtension]) + '|*' + PackageExtension;
  D.DefaultExt := Copy(PackageExtension, 2, MaxInt);
  D.Options := D.Options + [ofOverwritePrompt];
  if FSuggestedName <> '' then
  begin
    D.InitialDir := ExtractFileDir(FSuggestedName);
    D.FileName := ExtractFileName(FSuggestedName);
  end;
  if RunDialog(D) then
  begin
    Target := D.FileName;
    SaveTo(Target);
  end;
end;

procedure TMainForm.DoScreenFonts(Sender: TObject);
var
  Reveal, Status: TScreenFont;
begin
  Reveal := FRevealFont;
  Status := FStatusFont;
  if not AskScreenFonts(Reveal, Status, RevealDefault, FFontPlace) then
    Exit;
  FRevealFont := Reveal;
  FStatusFont := Status;
  ApplyScreenFonts;
  SaveSettings;
end;

procedure TMainForm.DoSelectAll(Sender: TObject);
var
  Field: TCustomEdit;
begin
  if OtherWindowActive(Field) then
  begin
    if Field <> nil then
      Field.SelectAll;
    Exit;
  end;
  FEditor.SelectAll;
end;

{ Help > Open settings folder: the folder holding OpenWP.ini (in portable
  mode, the program's own folder), with the file selected.  The settings
  are saved first, so that the folder and the file are there to show. }
procedure TMainForm.DoSettingsFolder(Sender: TObject);
var
  Ini: string;
begin
  SaveSettings;
  Ini := FSettings.FileName;
  if not DirectoryExists(ExtractFileDir(Ini)) then
  begin
    MessageDlg(rsSettingsFile, rsSettingsNotCreated + LineEnding + Ini,
      mtError, [mbOK], 0);
    Exit;
  end;
  if not ShowInFileManager(Ini) then
    MessageDlg(rsSettingsFile, rsFolderNotOpened + LineEnding +
      ExtractFileDir(Ini), mtError, [mbOK], 0);
end;

{ Format > Quotes > Smart quotes as you type: on by default. }
procedure TMainForm.DoSmartQuotes(Sender: TObject);
begin
  FEditor.SmartQuotes := not FEditor.SmartQuotes;
  FMiSmartQuotes.Checked := FEditor.SmartQuotes;
  SaveSettings;
end;

procedure TMainForm.DoSoftHyphen(Sender: TObject);
begin
  FEditor.TypeText(WideChar($00AD));
end;

procedure TMainForm.DoSpecialChar(Sender: TObject);
var
  Code: Cardinal;
begin
  if AskSpecialChar(U8(FEditor.FormattingAtCaret.FontFamily), Code) then
    FEditor.TypeText(WideChar(Code));
end;

procedure TMainForm.DoSpelling(Sender: TObject);
var
  Names: TStringList;
  NamesOwner: specialize TOwned<TStringList>;
begin
  FEditor.Mode := cmContent;
  if not LoadSpeller('') then
    Exit;
  if FSpellSkipped = nil then
  begin
    FSpellSkipped := TStringList.Create;
    FSpellSkipped.CaseSensitive := True;
  end;
  if FSpellForm = nil then
  begin
    FSpellForm := TSpellForm.Create(Self);
    FSpellForm.OnCommand := @SpellCommand;
  end;
  Names := NamesOwner.Own(TStringList.Create);
  ListDictionaries(Names);
  FSpellForm.SetLanguages(Names, FSpellLanguage);
  FSpellForm.SkipCapitals := FSkipCapitals;
  FreeAndNil(FSpellSession);
  FSpellSession := TSpellSession.Create(FEditor, FSpeller, FSpellSkipped, SpellOptions);
  FSpellSession.Start;
  FSpellForm.Open;
  SpellNext;
end;

procedure TMainForm.DoSplitCell(Sender: TObject);
begin
  if not NeedTable then
    Exit;
  try
    FEditor.SplitCell;
  except
    on E: EDocumentError do
      ShowMessage(E.Message + '.');
  end;
end;

procedure TMainForm.DoStyleItem(Sender: TObject);
var
  I: Integer;
begin
  I := (Sender as TMenuItem).Tag;
  if (I >= 0) and (I < FDoc.StyleCount) then
    FEditor.SetParagraphStyle(FDoc.Styles[I])
  else
    FEditor.SetParagraphStyle(nil);
end;

procedure TMainForm.DoSuperscript(Sender: TObject);
begin
  FEditor.ToggleSuperscript;
end;

procedure TMainForm.DoSuppressPageNumber(Sender: TObject);
var
  Parts: TSuppressSet;
begin
  Parts := [spPageNumber];
  if AskSuppress(Parts) then
    FEditor.InsertPageNumbering(TPageNumberingElement.CreateSuppress(Parts), False);
end;

procedure TMainForm.DoTableFormat(Sender: TObject);
var
  Map: TTableMap;
  D: TTableDef;
begin
  if not NeedTable then
    Exit;
  FEditor.TableMapAt(FEditor.Caret.Paragraph, Map);
  D := CopyTableDef(Map.Def);
  if AskTableDef(D) then
    FEditor.SetTableDef(D);
end;

procedure TMainForm.DoTabStops(Sender: TObject);
var
  Vals: array[0..0] of string;
  Tabs: TTabSet;
begin
  Vals[0] := U8(TabSetToText(FEditor.ParagraphFormatAtCaret.TabStops, True));
  if not AskFields(rsTabSet, [rsTabSetHelp], Vals) then
    Exit;
  if not TryParseTabSet(UTF8Decode(Vals[0]), True, Tabs) then
  begin
    ShowMessage(rsTabSetBadInput);
    Exit;
  end;
  FEditor.SetTabSet(Tabs);
end;

procedure TMainForm.DoToggleCodes(Sender: TObject);
begin
  FMiShowCodes.Checked := not FMiShowCodes.Checked;
  FCodes.Visible := FMiShowCodes.Checked;
  FSplitter.Visible := FMiShowCodes.Checked;
end;

procedure TMainForm.DoTogglePage(Sender: TObject);
begin
  FMiPage.Checked := not FMiPage.Checked;
  FView.PageMode := FMiPage.Checked;
end;

procedure TMainForm.DoUILanguage(Sender: TObject);
var
  S: string;
begin
  S := UILanguageSetting;
  if not AskUILanguage(S) then
    Exit;
  UILanguageSetting := S;
  SaveSettings;
  QueueUILanguage;
end;

procedure TMainForm.DoUnderline(Sender: TObject);
begin
  FEditor.ToggleUnderline;
end;

{ ---- edit and format commands ---- }

procedure TMainForm.DoUndo(Sender: TObject);
var
  Field: TCustomEdit;
begin
  if OtherWindowActive(Field) then
  begin
    if Field <> nil then
      Field.Undo;
    Exit;
  end;
  FEditor.Undo;
end;

procedure TMainForm.DoZoomIn(Sender: TObject);
begin
  FView.ZoomIn;
end;

procedure TMainForm.DoZoomOut(Sender: TObject);
begin
  FView.ZoomOut;
end;

procedure TMainForm.DoZoomReset(Sender: TObject);
begin
  FView.ZoomReset;
end;

procedure TMainForm.EditCodeRequested(Sender: TObject; AParagraph, AElement: Integer);
var
  E: TInlineElement;
  S: string;
  Size: TFontSize;
  Dir: TTextDirection;
  T: TToggleKind;
  NewCode: TInlineElement;
  AlignValue: TParagraphAlign;
  Tabs: TTabSet;
  DblValue: Double;
  Place: TImagePlacement;
  LStyle: TListStyle;
  PnPos: TPageNumPosition;
  PnSty: TPageNumStyle;
  PnWhole: Boolean;
  ColDef: TColumnDef;
  TblDef: TTableDef;
  CellOwn: Boolean;
  CellSides: TCellSides;
  PnNum: Integer;
  PnParts: TSuppressSet;
  LLevel, LStart: Integer;
  LScheme: TNumberScheme;
  LineOpt: THorzLineOptions;
  PageValue: TPageSetup;
  PlOn, PlGrid, PlWhole: Boolean;
  PlLines: Integer;
  PlSpacing: Double;
begin
  E := FDoc.Paragraphs[AParagraph][AElement];
  NewCode := nil;
  case E.Kind of
    ikToggle:
      begin
        T := TToggleElement(E).Toggle;
        if TToggleElement(E).IsOn then S := 'on' else S := 'off';
        if InputQuery(rsChangeCode, Format(rsOnOff, [U8(ToggleName(T))]), S) then
        begin
          S := LowerCase(Trim(S));
          if (S = 'on') or (S = 'off') then
            NewCode := TToggleElement.Create(T, S = 'on')
          else
            ShowMessage(rsEnterOnOff);
        end;
      end;
    ikFontFamily:
      begin
        S := U8(TFontFamilyElement(E).Family);
        if InputQuery(rsChangeCode, rsFontFamily, S) and (Trim(S) <> '') then
          NewCode := TFontFamilyElement.Create(UTF8Decode(Trim(S)));
      end;
    ikFontSize:
      begin
        S := U8(FontSizeToStr(TFontSizeElement(E).Size));
        if InputQuery(rsChangeCode, rsSizeShort, S) then
        begin
          if TryParseFontSize(UTF8Decode(S), Size) then
            NewCode := TFontSizeElement.Create(Size)
          else
            ShowMessage(rsNotASize);
        end;
      end;
    ikAlignment:
      begin
        S := U8(AlignmentName(TAlignmentElement(E).Align));
        if InputQuery(rsChangeCode, rsAlignmentPrompt, S) then
        begin
          if TryAlignmentFromName(UTF8Decode(LowerCase(Trim(S))), AlignValue) then
            NewCode := TAlignmentElement.Create(AlignValue)
          else
            ShowMessage(rsAlignmentBad);
        end;
      end;
    ikTabSet:
      begin
        S := U8(TabSetToText(TTabSetElement(E).Tabs, True));
        if InputQuery(rsChangeTabSet, rsTabSetHelp, S) then
        begin
          if TryParseTabSet(UTF8Decode(S), True, Tabs) then
            NewCode := TTabSetElement.Create(Tabs)
          else
            ShowMessage(rsTabSetBadInput);
        end;
      end;
    ikImage:
      begin
        DblValue := TImageElement(E).Width;
        Place := TImageElement(E).Placement;
        if AskGraphic(UTF8Encode(TImageElement(E).Name), DblValue, Place) then
          NewCode := TImageElement.CreatePlaced(TImageElement(E).Image, DblValue,
            TImageElement(E).Name, Place);
      end;
    ikColumns:
      begin
        ColDef := TColumnsElement(E).Def;
        if AskColumns(ColDef) then
          NewCode := TColumnsElement.Create(ColDef);
      end;
    ikTableDef:
      begin
        TblDef := CopyTableDef(TTableDefElement(E).Def);
        if AskTableDef(TblDef) then
          NewCode := TTableDefElement.Create(TblDef);
      end;
    ikTableCell:
      begin
        CellOwn := TTableCellElement(E).OwnLines;
        CellSides := TTableCellElement(E).Lines;
        if AskCellLines(CellOwn, CellSides) then
          NewCode := TTableCellElement.Create(CellOwn, CellSides);
      end;
    ikTableRow, ikTableOff:
      ShowMessage(rsTableCodeNothing);
    ikPageSetup:
      if FDoc.Sheet.Active then
        EditLabelSheet
      else
      begin
        PageValue := TPageSetupElement(E).Setup;
        if AskPageSetup(PageValue) then
          NewCode := TPageSetupElement.Create(PageValue);
      end;
    ikIndent, ikSpacing:
      ShowMessage(rsUseFormatMenu);
    ikLineHeight:
      begin
        S := NumText(TLineHeightElement(E).Height);
        if InputQuery(rsChangeCode, rsLineHeightPrompt, S) then
        begin
          if ParseNum(S, DblValue) and (DblValue >= 0) then
            NewCode := TLineHeightElement.Create(DblValue)
          else
            ShowMessage(rsLineHeightBad);
        end;
      end;
    ikLanguage:
      begin
        S := U8(TLanguageElement(E).Tag);
        if InputQuery(rsChangeCode, rsLanguageTag, S) and (Trim(S) <> '') then
          NewCode := TLanguageElement.Create(UTF8Decode(Trim(S)));
      end;
    ikDirection:
      begin
        S := U8(DirectionName(TDirectionElement(E).Direction));
        if InputQuery(rsChangeCode, rsDirectionPrompt, S) then
        begin
          if TryDirectionFromName(UTF8Decode(LowerCase(Trim(S))), Dir) then
            NewCode := TDirectionElement.Create(Dir)
          else
            ShowMessage(rsDirectionBad);
        end;
      end;
    ikList:
      begin
        S := U8(ListCodeText(TListElement(E).Style, TListElement(E).Level, TListElement(E).Start,
          TListElement(E).Scheme));
        if InputQuery(rsChangeListCode, rsListCodePrompt, S) then
        begin
          if TryParseListCode(UTF8Decode(S), LStyle, LLevel, LStart, LScheme) then
            NewCode := TListElement.Create(LStyle, LLevel, LStart, LScheme)
          else
            ShowMessage(rsListCodeBad);
        end;
      end;
    ikHeaderFooter:
      EditHeaderFooterAt(AParagraph, AElement);
    ikFootnote:
      EditFootnoteAt(AParagraph, AElement);
    ikHorzLine:
      begin
        LineOpt := THorzLineElement(E).Options;
        if AskHorzLine(LineOpt) then
          NewCode := THorzLineElement.Create(LineOpt);
      end;
    ikEndnotePlace:
      case MessageDlg(AppName, rsEndnoteRestart, mtConfirmation, [mbYes, mbNo, mbCancel], 0) of
        mrYes: NewCode := TEndnotePlaceElement.Create(True);
        mrNo: NewCode := TEndnotePlaceElement.Create(False);
      end;
    ikPageNumber:
      ShowMessage(rsPageNumberNothing);
    ikPleading:
      begin
        PlOn := TPleadingElement(E).IsOn;
        PlLines := TPleadingElement(E).Lines;
        if PlLines = 0 then
          PlLines := PleadingDefaultLines;
        PlSpacing := TPleadingElement(E).Spacing;
        PlGrid := False;
        PlWhole := False;
        if AskPleading(PlOn, PlLines, PlSpacing, PlGrid, PlWhole, False) then
          if PlOn then
            NewCode := TPleadingElement.Create(PlLines, PlSpacing)
          else
            NewCode := TPleadingElement.Create(0, PlSpacing);
      end;
    ikPageNumbering:
      case TPageNumberingElement(E).Action of
        pnaFormat:
          begin
            PnPos := TPageNumberingElement(E).Position;
            PnSty := TPageNumberingElement(E).Style;
            PnWhole := False;
            if AskPageNumbering(PnPos, PnSty, PnWhole, False) then
              NewCode := TPageNumberingElement.CreateFormat(PnPos, PnSty);
          end;
        pnaRestart:
          begin
            S := IntToStr(TPageNumberingElement(E).Number);
            if InputQuery(rsNewPageNumber, rsNumberThisPage, S) then
              if TryStrToInt(Trim(S), PnNum) and (PnNum >= 1) then
                NewCode := TPageNumberingElement.CreateRestart(PnNum)
              else
                ShowMessage(rsWholeNumber1);
          end;
        pnaSuppress:
          begin
            PnParts := TPageNumberingElement(E).Suppress;
            if AskSuppress(PnParts) then
              NewCode := TPageNumberingElement.CreateSuppress(PnParts);
          end;
      end;
  else
    if E.Kind = ikPageBreak then
      ShowMessage(rsPageBreakNothing)
    else if E.Kind = ikColumnBreak then
      ShowMessage(rsColumnBreakNothing)

    else
      ShowMessage(rsNewerCode);
  end;
  if NewCode <> nil then
    FEditor.ReplaceCode(AParagraph, AElement, NewCode);
end;

procedure TMainForm.EditFootnoteAt(AParagraph, AElement: Integer);
var
  Occ: THFOccurrence;
  NewDoc: TDocument;
  Note: TFootnoteElement;
  Title: string;
begin
  Occ := hoEveryPage;
  Note := TFootnoteElement(FDoc.Paragraphs[AParagraph][AElement]);
  if Note.Endnote then
    Title := rsEndnote
  else
    Title := rsFootnote;
  if EditInWindow(Title, ckFootnote, Note.Endnote, Note.Content, Occ, NewDoc) then
    FEditor.ReplaceCode(AParagraph, AElement, TFootnoteElement.Create(NewDoc, Note.Endnote));
  if FView.CanFocus then
    FView.SetFocus;
end;

function TMainForm.EditInWindow(const ACaption: string; AKind: TContentKind; AEndnote: Boolean;
  AContent: TDocument; var AOccurrence: THFOccurrence; out AResult: TDocument): Boolean;
var
  V: TContentView;
  F: Double;
begin
  F := CurrentFactor;
  V := Default(TContentView);
  if AKind = ckFootnote then
    V.Zoom := FNoteZoom[AEndnote];
  V.DocumentZoom := FView.ZoomPercent;
  V.ShowCodes := FNoteCodes;
  V.CodesFont := FRevealFont.Name;
  V.CodesSize := FRevealFont.Size;
  V.CodesBold := FRevealFont.Bold;
  if (FNoteW > 0) and (FNoteH > 0) then
  begin
    V.Width := Round(FNoteW * F);
    V.Height := Round(FNoteH * F);
    V.Placed := FNotePlaced;
    V.Left := FNoteL;
    V.Top := FNoteT;
  end;
  Result := EditContent(ACaption, AKind, AContent, AOccurrence, AResult, V);
  if AKind = ckFootnote then
    if V.Zoom > 0 then
      FNoteZoom[AEndnote] := V.Zoom
    else
      FNoteZoom[AEndnote] := 0;
  FNoteCodes := V.ShowCodes;
  FNoteW := Round(V.Width / F);
  FNoteH := Round(V.Height / F);
  FNotePlaced := V.Placed;
  FNoteL := V.Left;
  FNoteT := V.Top;
end;

{ Changes the document's label sheet (a double click on its page code in
  Reveal Codes).  A grid of labels gets every measurement, filled in from the
  sheet; if only the space inside the labels changes, the sheet keeps its
  name.  An envelope, which is no grid, gets only the space inside. }
procedure TMainForm.EditLabelSheet;
var
  Old, Form: TSheetForm;
  V, Orig: array[0..10] of string;
  One: array[0..0] of string;
  Cols, Rows, I: Integer;
  PitchX, PitchY, Inner: Double;
  Grid, Same: Boolean;

  function Inches(APoints: Double): string;
  begin
    Result := NumText(Round(APoints / 72 * 100000) / 100000);
  end;

begin
  Old := CopySheetForm(FDoc.Sheet);
  { Cells run along the rows, as GridSheet makes them. }
  Cols := 1;
  while (Cols < Length(Old.Cells)) and (Abs(Old.Cells[Cols].Y - Old.Cells[0].Y) < 0.01) do
    Inc(Cols);
  Rows := Length(Old.Cells) div Cols;
  Grid := (Length(Old.Cells) > 0) and (Rows * Cols = Length(Old.Cells));
  PitchX := Old.CellWidth;
  PitchY := Old.CellHeight;
  if Grid then
  begin
    if Cols > 1 then PitchX := Old.Cells[1].X - Old.Cells[0].X;
    if Rows > 1 then PitchY := Old.Cells[Cols].Y - Old.Cells[0].Y;
    for I := 0 to High(Old.Cells) do
      if (Abs(Old.Cells[I].X - (Old.Cells[0].X + (I mod Cols) * PitchX)) > 0.01) or
        (Abs(Old.Cells[I].Y - (Old.Cells[0].Y + (I div Cols) * PitchY)) > 0.01) then
        Grid := False;
  end;
  if Grid and (Length(Old.Cells) > 1) and (Old.Cells[0].Name = '') then
  begin
    V[0] := Inches(Old.SheetWidth);   V[1] := Inches(Old.SheetHeight);
    V[2] := Inches(Old.CellWidth);    V[3] := Inches(Old.CellHeight);
    V[4] := IntToStr(Cols);           V[5] := IntToStr(Rows);
    V[6] := Inches(Old.Cells[0].X);   V[7] := Inches(Old.Cells[0].Y);
    V[8] := Inches(PitchX);           V[9] := Inches(PitchY);
    V[10] := Inches(Old.InnerMargin);
    Orig := V;
    if not AskGridSheet(rsLabelSheet, V, Form) then
      Exit;
    Same := True;
    for I := 0 to 9 do
      if Trim(V[I]) <> Orig[I] then
        Same := False;
    if Same then
    begin
      Inner := Form.InnerMargin;
      Form := Old;
      Form.InnerMargin := Inner;
    end;
  end
  else
  begin
    One[0] := Inches(Old.InnerMargin);
    if not AskFields(rsLabelSheet, [rsLabelInside], One) then
      Exit;
    if not ParseNum(One[0], Inner) or (Inner < 0) then
    begin
      ShowMessage(rsLabelsBadNumbers);
      Exit;
    end;
    Form := Old;
    Form.InnerMargin := Inner * 72;
    if not SheetFormValid(Form) then
    begin
      ShowMessage(rsLabelsDoNotFit);
      Exit;
    end;
  end;
  if not SheetFormEqual(Form, FDoc.Sheet) then
    ApplySheet(Form);
end;

procedure TMainForm.EditorCaretChanged(Sender: TObject);
begin
  FView.CaretChanged;
  FCodes.CaretChanged;
  UpdateStatus;
end;

procedure TMainForm.EditorDocumentChanged(Sender: TObject);
begin
  FModified := True;
  if not FUnbackedChanges then
  begin
    FUnbackedChanges := True;
    FDirtySince := Now;
  end;
  FView.DocumentChanged;
  FCodes.DocumentChanged;
  { Undo can bring back, rename or take away a style. }
  if FDoc.StylesRevision <> FStyleMenuRevision then
    RebuildStyleMenu;
  UpdateCaption;
end;

procedure TMainForm.EndSpelling;
begin
  FreeAndNil(FSpellSession);
  if (FSpellForm <> nil) and FSpellForm.Visible then
    FSpellForm.Hide;
end;

procedure TMainForm.FindCommand(Sender: TObject; ACommand: TFindCommand);
var
  N: Integer;
begin
  FEditor.Mode := cmContent;
  case ACommand of
    fcFindNext: DoFindStep(False);
    fcFindPrevious: DoFindStep(True);
    fcReplace:
      begin
        if FFindForm.Needle = '' then
          Exit;
        if FEditor.ReplaceCurrent(FFindForm.Needle, FFindForm.Replacement, FFindForm.Options) then
          FFindForm.SetStatus(rsReplaced)
        else if not FEditor.HasSelection then
          FFindForm.SetStatus(rsNotFound);
      end;
    fcReplaceAll:
      begin
        N := FEditor.ReplaceAll(FFindForm.Needle, FFindForm.Replacement, FFindForm.Options);
        if N = 0 then
          FFindForm.SetStatus(rsNotFound)
        else
          FFindForm.SetStatus(Format(rsNReplaced, [N]));
      end;
  end;
end;

procedure TMainForm.FormCloseQuery(Sender: TObject; var CanClose: Boolean);
begin
  CanClose := ConfirmDiscard;
end;

{ The ZIP code to suggest: from the selection, else from the caret's paragraph
  or the paragraphs just before it (the last line of an address). }
function TMainForm.GuessPostalDigits: string;
var
  I, Lowest: Integer;
begin
  Result := '';
  if FEditor.HasSelection then
    Result := ExtractPostalDigits(FEditor.SelectedText);
  if Result <> '' then
    Exit;
  Lowest := FEditor.Caret.Paragraph - 6;
  if Lowest < 0 then
    Lowest := 0;
  for I := FEditor.Caret.Paragraph downto Lowest do
  begin
    Result := ExtractPostalDigits(FDoc.Paragraphs[I].PlainText);
    if Result <> '' then
      Exit;
  end;
end;

procedure TMainForm.InsertGraphicFile(const APlace: TImagePlacement);
var
  D: TOpenDialog;
  DOwner: specialize TOwned<TOpenDialog>;
begin
  D := DOwner.Own(TOpenDialog.Create(Self));
  D.InitialDir := FLastDir;
  D.Filter := rsFilterPictures + '|*.png;*.jpg;*.jpeg;*.gif;*.bmp|' + rsFilterAllFiles + '|*';
  if RunDialog(D) then
    InsertGraphicFromFile(D.FileName, APlace);
end;

{ Reads a picture file and inserts it at the caret.  PNG and JPEG are kept
  as they are; GIF, BMP and the like are stored as PNG. }
function TMainForm.InsertGraphicFromFile(const AFileName: string;
  const APlace: TImagePlacement): Boolean;
var
  Raw: TBytes;
  F: TFileStream;
  Img: IWpImage;
  Pic: TPicture;
  Png: TPortableNetworkGraphic;
  M: TMemoryStream;
  Fmt: TImageFormat;
  W, H: Integer;
begin
  Result := False;
  try
    F := TFileStream.Create(AFileName, fmOpenRead or fmShareDenyWrite);
    try
      Raw := nil;
      SetLength(Raw, F.Size);
      if F.Size > 0 then
        F.ReadBuffer(Raw[0], F.Size);
    finally
      F.Free;
    end;
    if not SniffImage(Raw, Fmt, W, H) then
    begin
      Pic := TPicture.Create;
      Png := TPortableNetworkGraphic.Create;
      M := TMemoryStream.Create;
      try
        Pic.LoadFromFile(AFileName);
        Png.Assign(Pic.Graphic);
        Png.SaveToStream(M);
        SetLength(Raw, M.Size);
        M.Position := 0;
        if M.Size > 0 then
          M.ReadBuffer(Raw[0], M.Size);
      finally
        M.Free;
        Png.Free;
        Pic.Free;
      end;
    end;
    Img := CreateImage(Raw);
    FEditor.InsertGraphic(Img, UTF8Decode(ExtractFileName(AFileName)), 0, APlace);
    Result := True;
  except
    on E: Exception do
      ReportError(Format(rsCannotInsert, [AFileName]), E);
  end;
end;

{ Loads a dictionary by name (en_US ...), chosen in the Spelling window and
  then remembered; when AName is '': the remembered one, else the one for the
  region's language, en_US or the first found (not remembered, so that the
  region still decides next time).  The personal dictionary is added to it. }
function TMainForm.LoadSpeller(const AName: string): Boolean;
var
  Names: TStringList;
  NamesOwner: specialize TOwned<TStringList>;
  Dict, Err: string;
  NewSpeller: THunspellSpeller;
  W: UnicodeString;
begin
  Result := False;
  if not LoadHunspellLibrary(Err) then
  begin
    MessageDlg(rsSpelling, Err, mtInformation, [mbOK], 0);
    Exit;
  end;
  Names := NamesOwner.Own(TStringList.Create);
  ListDictionaries(Names);
  if Names.Count = 0 then
  begin
    MessageDlg(rsSpelling, {$IFDEF WINDOWS}rsNoDictionaries{$ELSE}rsNoDictionariesUnix{$ENDIF},
      mtInformation, [mbOK], 0);
    Exit;
  end;
  Dict := AName;
  if Dict = '' then
    Dict := FSpellChoice;
  if Names.IndexOfName(Dict) < 0 then
    Dict := DictionaryForTag(FLanguage, Names);
  if Names.IndexOfName(Dict) < 0 then
    Dict := 'en_US';
  if Names.IndexOfName(Dict) < 0 then
    Dict := Names.Names[0];
  if (FSpeller <> nil) and (FSpeller.Name = Dict) then
    Exit(True);
  try
    NewSpeller := THunspellSpeller.Create(Names.Values[Dict]);
  except
    on E: Exception do
    begin
      ReportError(rsDictionaryNotLoaded, E);
      Exit;
    end;
  end;
  try
    for W in LoadWordList(PersonalDictionaryFile) do
      NewSpeller.AddWord(W);
  except
    on E: Exception do
      ReportError(Format(rsPersonalNotRead, [PersonalDictionaryFile]), E);
  end;
  if FSpellSession <> nil then
    FSpellSession.SwitchSpeller(NewSpeller);
  FSpeller.Free;
  FSpeller := NewSpeller;
  FSpellLanguage := Dict;
  if AName <> '' then
    FSpellChoice := Dict;
  if FSpellForm <> nil then
    FSpellForm.SetLanguages(Names, Dict);
  Result := True;
end;

{ ---- tables ---- }

function TMainForm.NeedTable: Boolean;
begin
  Result := FEditor.InTableAtCaret;
  if not Result then
    ShowMessage(rsCaretInCell);
end;

procedure TMainForm.OpenFile(const AFileName: string);
var
  Report: TLoadReport;
  D: TDocumentDefaults;
begin
  Report.Outcome := loNormal;
  Report.Detail := '';
  try
    if LowerCase(ExtractFileExt(AFileName)) = OdtExtension then
      LoadDocumentFromOdt(FDoc, AFileName)
    else if LowerCase(ExtractFileExt(AFileName)) = WpdExtension then
      LoadDocumentFromWpd(FDoc, AFileName)
    else if LowerCase(ExtractFileExt(AFileName)) = TextExtension then
    begin
      LoadDocumentFromText(FDoc, AFileName);
      { Plain text names no paper: it gets the one new documents get. }
      D := FDoc.Defaults;
      D.PageSetup := DefaultPage;
      D.Language := UTF8Decode(FLanguage);
      FDoc.Defaults := D;
    end
    else if LowerCase(ExtractFileExt(AFileName)) = DocxExtension then
      LoadDocumentFromDocx(FDoc, AFileName)
    else
      LoadDocumentFromFileEx(FDoc, AFileName, True, Report);
  except
    on E: Exception do
    begin
      ReportError(Format(rsCannotOpen, [AFileName]), E);
      Exit;
    end;
  end;
  if (LowerCase(ExtractFileExt(AFileName)) = OdtExtension) or
    (LowerCase(ExtractFileExt(AFileName)) = WpdExtension) or
    (LowerCase(ExtractFileExt(AFileName)) = TextExtension) or
    (LowerCase(ExtractFileExt(AFileName)) = DocxExtension) then
  begin
    { An imported document has no .owp file yet: Save asks for one. }
    FFileName := '';
    FEditor.ResetState;
    FModified := True;
  end
  else if Report.Outcome <> loNormal then
  begin
    { Repaired: saving stores the repaired document under its own name (the
      damaged file becomes a previous version).  Salvaged: Save asks where,
      so the damaged file is kept until the person decides. }
    FEditor.ResetState;
    FModified := True;
    if Report.Outcome = loRepaired then
    begin
      FFileName := AFileName;
      MessageDlg(AppName, Format(rsRepaired, [ExtractFileName(AFileName)]) + LineEnding +
        Report.Detail + LineEnding + LineEnding + rsRepairedSave, mtWarning, [mbOK], 0);
    end
    else
    begin
      FFileName := '';
      MessageDlg(AppName, Format(rsRecovered, [ExtractFileName(AFileName)]) + LineEnding +
        Report.Detail + LineEnding + LineEnding + rsRecoveredCheck, mtWarning, [mbOK], 0);
    end;
  end
  else if IsPreviousVersionName(AFileName) then
  begin
    { A previous version: Save asks for a name, so it does not overwrite
      itself. }
    FFileName := '';
    FEditor.ResetState;
    FModified := False;
  end
  else
  begin
    FFileName := AFileName;
    FEditor.ResetState;
    FModified := False;
  end;
  { Open in another window: here it can only be looked at. }
  SetReadOnly((FFileName <> '') and DocumentOpenElsewhere(FFileName));
  if FReadOnly then
    FModified := False;
  DocumentReplaced;
  if (FFileName = '') and (Report.Outcome = loSalvaged) then
    FSuggestedName := AFileName
  else if (FFileName = '') and IsPreviousVersionName(AFileName) then
    FSuggestedName := ChangeFileExt(AFileName, '');
  if FModified then
  begin
    FUnbackedChanges := True;
    FDirtySince := Now;
  end;
  UpdateCaption;
  UpdateStatus;                  { shows READ-ONLY, or no longer }
end;

{ The file types the Open dialogs offer. }
function TMainForm.OpenFilter: string;
begin
  Result := rsFilterAllSupported + '|*' + PackageExtension + ';*' + OdtExtension +
    ';*' + WpdExtension + ';*' + TextExtension + ';*' + DocxExtension +
    '|' + Format(rsFilterOpenWP, [PackageExtension]) + '|*' + PackageExtension +
    '|' + Format(rsFilterOdt, [OdtExtension]) + '|*' + OdtExtension +
    '|' + Format(rsFilterWpdAll, [WpdExtension]) + '|*' + WpdExtension +
    '|' + Format(rsFilterDocx, [DocxExtension]) + '|*' + DocxExtension +
    '|' + Format(rsFilterText, [TextExtension]) + '|*' + TextExtension +
    '|' + Format(rsFilterPrevious, [PackageExtension]) + '|*' + PackageExtension + '.bk*' +
    '|' + rsFilterAllFiles + '|*';
end;

{ True while a window that leaves this one usable (Find and replace,
  Spelling) has the keyboard focus; AField is its text field with the focus,
  or nil.  This window's shortcuts are tried first even then, so Edit's
  commands must ask: Ctrl+A and Ctrl+V in the Find field used to replace the
  whole document. }
function TMainForm.OtherWindowActive(out AField: TCustomEdit): Boolean;
var
  F: TCustomForm;
begin
  AField := nil;
  F := Screen.ActiveCustomForm;
  Result := (F <> nil) and (F <> Self) and F.Active;
  if Result and (F.ActiveControl is TCustomEdit) then
    AField := TCustomEdit(F.ActiveControl);
end;

procedure TMainForm.PageSetupDialog(AWholeDocument: Boolean);
var
  S: TPageSetup;
begin
  S := FEditor.ParagraphFormatAtCaret.PageSetup;
  if AskPageSetup(S) then
    FEditor.SetPageSetup(S, AWholeDocument);
end;

{ ---- spelling ---- }

function TMainForm.PersonalDictionaryFile: string;
begin
  Result := AppDataFolder + 'words.txt';
end;

function TMainForm.PopupItem(AParent: TMenuItem; const ACaption: string;
  AHandler: TNotifyEvent; AEnabled: Boolean; AKey: Word; AShift: TShiftState): TMenuItem;
begin
  Result := AddItem(AParent, ACaption, AHandler, AKey, AShift);
  Result.Enabled := AEnabled;
end;

{ The menus are rebuilt after the menu command that asked for it has
  finished: the item clicked must not be freed while it is being clicked. }
procedure TMainForm.QueueUILanguage;
begin
  Application.QueueAsyncCall(@ChangeUILanguageQueued, 0);
end;

{ A change was refused: the first time it is explained, after that a beep. }
procedure TMainForm.ReadOnlyRefused;
begin
  if FReadOnlyExplained then
  begin
    Beep;
    Exit;
  end;
  FReadOnlyExplained := True;
  MessageDlg(AppName, rsReadOnlyExplain, mtInformation, [mbOK], 0);
end;

{ Another document replaced the one being edited: its timed backup, if any,
  is no longer needed. }
{ Format > Paragraph style: Body text, then the document's styles.  Each item
  has its own letter: the built-in ones fixed, the others the first free
  letter of their name. }
procedure TMainForm.RebuildStyleMenu;
var
  Used: set of Char;
  I: Integer;
  St: IParagraphStyle;
  Item: TMenuItem;

  { The name with & before ALetter if it has one, otherwise "(&X)" after it. }
  function Lettered(const ASt: IParagraphStyle; ALetter: Char): string;
  var
    K: Integer;
  begin
    Result := StringReplace(UTF8Encode(ASt.Name), '&', '&&', [rfReplaceAll]);
    for K := 1 to Length(Result) do
      if UpCase(Result[K]) = ALetter then
      begin
        Insert('&', Result, K);
        Exit;
      end;
    Result := Result + ' (&' + ALetter + ')';
  end;

  function WithLetter(const AName: string): string;
  var
    K: Integer;
    C: Char;
  begin
    Result := StringReplace(AName, '&', '&&', [rfReplaceAll]);
    for K := 1 to Length(Result) do
    begin
      C := UpCase(Result[K]);
      if (C in ['A'..'Z', '0'..'9']) and not (C in Used) then
      begin
        Include(Used, C);
        Insert('&', Result, K);
        Exit;
      end;
    end;
  end;

begin
  FMiStyle.Clear;
  FStyleMenuRevision := FDoc.StylesRevision;
  Used := ['B', 'T', '1', '2', '3', 'Q', 'E'];
  Item := AddItem(FMiStyle, rsMenuBodyTextNoStyle, @DoStyleItem);
  Item.Tag := -1;
  for I := 0 to FDoc.StyleCount - 1 do
  begin
    St := FDoc.Styles[I];
    { The built-in styles keep their letters and keys under any name. }
    if St.Id = StyleTitle then
      Item := AddItem(FMiStyle, Lettered(St, 'T'), @DoStyleItem)
    else if St.Id = StyleHeading1 then
      Item := AddItem(FMiStyle, Lettered(St, '1'), @DoStyleItem, VK_1, [ssCtrl])
    else if St.Id = StyleHeading2 then
      Item := AddItem(FMiStyle, Lettered(St, '2'), @DoStyleItem, VK_2, [ssCtrl])
    else if St.Id = StyleHeading3 then
      Item := AddItem(FMiStyle, Lettered(St, '3'), @DoStyleItem, VK_3, [ssCtrl])
    else if St.Id = StyleQuote then
      Item := AddItem(FMiStyle, Lettered(St, 'Q'), @DoStyleItem)
    else
      Item := AddItem(FMiStyle, WithLetter(UTF8Encode(St.Name)), @DoStyleItem);
    Item.Tag := I;
  end;
  AddItem(FMiStyle, '-', nil);
  AddItem(FMiStyle, rsMenuEditStyles, @DoEditStyles);
end;

procedure TMainForm.ReportError(const AMessage: string; E: Exception);
begin
  if E is EDocumentReadOnly then
    ReadOnlyRefused
  else
    MessageDlg(AppName, AMessage + LineEnding + E.Message, mtError, [mbOK], 0);
end;

{ ---- View > Screen fonts ---- }

function TMainForm.RevealDefault: TScreenFont;
begin
  Result.Name := 'Courier New';
  Result.Size := ScaledPt(10);
  Result.Bold := False;
end;

function TMainForm.SaveTo(const AFileName: string): Boolean;
begin
  Result := False;
  if DocumentOpenElsewhere(AFileName) then
  begin
    MessageDlg(AppName, Format(rsSaveOpenElsewhere, [ExtractFileName(AFileName)]),
      mtWarning, [mbOK], 0);
    Exit;
  end;
  try
    SaveDocumentToFile(FDoc, AFileName, FVersions);
  except
    on E: Exception do
    begin
      ReportError(Format(rsCannotSave, [AFileName]), E);
      Exit;
    end;
  end;
  FFileName := AFileName;
  FModified := False;
  SetReadOnly(False);            { saved under a name of its own }
  FSuggestedName := '';
  FUnbackedChanges := False;
  RemoveOwnBackup(BackupDir);
  { The copy on another drive.  The document itself is saved whatever
    happens here; a failure is shown in a message the first time and in the
    status bar after that. }
  if CopyTargetFor(AFileName, FCopyFolder) <> '' then
    try
      SaveDocumentCopy(FDoc, AFileName, FCopyFolder, FVersions);
      FCopyFailed := False;
      FStatus.SimpleText := '  ' + Format(rsSavedAndCopied, [CopyTargetFor(AFileName, FCopyFolder)]);
    except
      on E: Exception do
      begin
        if not FCopyFailed then
          MessageDlg(AppName, Format(rsCopyFailed, [FCopyFolder]) + LineEnding + E.Message,
            mtWarning, [mbOK], 0)
        else
          FStatus.SimpleText := '  ' + Format(rsSavedNotCopied, [E.Message]);
        FCopyFailed := True;
      end;
    end;
  UpdateCaption;
  UpdateStatus;                  { READ-ONLY goes once saved as a copy }
  Result := True;
end;

{ The window is scaled to the screen's resolution when it is first shown
  (Application.Scaled), so a size read back from a running window is larger
  than the one that was set.  Sizes are therefore kept in design pixels
  (96 per inch) and converted back here and in SaveSettings, otherwise the
  window would grow at every start on a high-resolution screen. }
function TMainForm.ScreenFactor: Double;
begin
  Result := 1.0;
  if Scaled and (DesignTimePPI > 0) and (Screen.PixelsPerInch > 0) then
    Result := Screen.PixelsPerInch / DesignTimePPI;
end;

{ Read-only: the document is open in another OpenWP window, so this one
  shows it on grey paper, says so in the title and status bars, and the
  editor refuses every change.  Save As makes an editable copy. }
procedure TMainForm.SetReadOnly(AValue: Boolean);
begin
  FReadOnly := AValue;
  FReadOnlyExplained := False;
  FEditor.ReadOnly := AValue;
  FView.Shaded := AValue;
  FCodes.Shaded := AValue;
end;

function TMainForm.SheetStatus: string;
var
  Pg, CC, Cell: Integer;
  Form: TSheetForm;
begin
  Form := FDoc.Sheet;
  Pg := FView.CaretPageNumber - 1;
  if Form.Active and (SheetCellCount(Form) > 0) then
  begin
    CC := SheetCellCount(Form);
    Cell := Pg mod CC;
    if Form.Cells[Cell].Name <> '' then
      Result := Format(rsStatusSheetCell, [U8(Form.Cells[Cell].Name), Pg div CC + 1,
        SheetsForPages(Form, FView.PageCountForStatus)])
    else
      Result := Format(rsStatusLabel, [Cell + 1, Pg div CC + 1,
        SheetsForPages(Form, FView.PageCountForStatus)]);
  end
  else
    Result := Format(rsStatusPage, [Pg + 1, FView.PageCountForStatus]);
end;

{ (-1, -1): opened from the keyboard, so the menu goes by the caret. }
procedure TMainForm.ShowPopup(AView: TEditorControl; MousePos: TPoint);
begin
  if (MousePos.X = -1) and (MousePos.Y = -1) then
    MousePos := AView.CaretMenuPoint;
  MousePos := AView.ClientToScreen(MousePos);
  FPopup.PopUp(MousePos.X, MousePos.Y);
end;

procedure TMainForm.SpellCommand(Sender: TObject; ACommand: TSpellCommand);
var
  N: Integer;
  W: UnicodeString;
begin
  if ACommand = scClose then
  begin
    FreeAndNil(FSpellSession);
    Exit;
  end;
  if FSpellSession = nil then
    Exit;
  FEditor.Mode := cmContent;
  case ACommand of
    scChange:
      FSpellSession.Change(FSpellForm.ChangeTo);
    scChangeAll:
      begin
        N := FSpellSession.ChangeAll(FSpellForm.ChangeTo);
        SpellNext;
        if (N > 1) and FSpellSession.HasWord then
          FSpellForm.SetStatus(Format(rsNChanged, [N]));
        Exit;
      end;
    scSkip:
      FSpellSession.Skip;
    scSkipAll:
      FSpellSession.SkipAll;
    scAdd:
      begin
        W := FSpellSession.CurrentWord;
        if FSpellSession.AddCurrent then
          try
            AppendWordToList(PersonalDictionaryFile, W);
          except
            on E: Exception do
              ReportError(Format(rsPersonalNotSaved, [PersonalDictionaryFile]), E);
          end;
      end;
    scLanguage:
      if not LoadSpeller(FSpellForm.Language) then
      begin
        FSpellForm.SetLanguages(nil, FSpellLanguage);
        Exit;
      end;
    scCapitals:
      begin
        FSkipCapitals := FSpellForm.SkipCapitals;
        FSpellSession.Options := SpellOptions;
        { The current word may now be one to skip: look again from its start. }
        FSpellSession.SwitchSpeller(FSpeller);
      end;
    scClose: ;   { handled above }
  end;
  SpellNext;
end;

{ The misspelled word at the caret (or at the start of a selection inside
  one paragraph), when a dictionary can be loaded without asking anything. }
function TMainForm.SpellingForPopup(out AWord: TSpellWord; out AParagraph: Integer): Boolean;
var
  A, B: TCaretPos;
  Col: Integer;
  Err: string;
  Names: TStringList;
  NamesOwner: specialize TOwned<TStringList>;
begin
  Result := False;
  AWord := Default(TSpellWord);
  if FEditor.HasSelection then
  begin
    FEditor.SelectionBounds(A, B);
    if A.Paragraph <> B.Paragraph then
      Exit;
  end
  else
    A := FEditor.Caret;
  AParagraph := A.Paragraph;
  Col := FEditor.TextColumnOf(A);
  if not SpellWordAt(FEditor, AParagraph, Col, SpellOptions, AWord) then
    Exit;
  { A selection must not reach past the word. }
  if FEditor.HasSelection and (FEditor.TextColumnOf(B) > AWord.Till) then
    Exit;
  if FSpeller = nil then
  begin
    { LoadSpeller explains what is missing; a right click stays quiet. }
    if not LoadHunspellLibrary(Err) then
      Exit;
    Names := NamesOwner.Own(TStringList.Create);
    ListDictionaries(Names);
    if Names.Count = 0 then
      Exit;
    if not LoadSpeller('') then
      Exit;
  end;
  if (FSpellSkipped <> nil) and (FSpellSkipped.IndexOf(UTF8Encode(AWord.Word)) >= 0) then
    Exit;
  Result := not FSpeller.IsCorrect(AWord.Word);
end;

procedure TMainForm.SpellNext;
var
  Msg: string;
begin
  if (FSpellSession = nil) or (FSpellForm = nil) then
    Exit;
  if FSpellSession.FindNext then
    FSpellForm.ShowWord(FSpellSession.CurrentWord, FSpellSession.Suggestions,
      FSpellSession.Where)
  else
  begin
    if FSpellSession.WordsChecked = 1 then
      Msg := rsOneWordChecked
    else
      Msg := Format(rsWordsChecked, [FSpellSession.WordsChecked]);
    if FSpellSession.WordsChanged = 1 then
      Msg := Msg + rsOneChanged
    else if FSpellSession.WordsChanged > 1 then
      Msg := Msg + Format(rsNChangedSuffix, [FSpellSession.WordsChanged]);
    if FSpellSession.WholeDocument then
      FSpellForm.ShowDone(Format(rsSpellingComplete, [Msg]))
    else
      FSpellForm.ShowDone(Format(rsSelectionChecked, [Msg]));
  end;
end;

function TMainForm.SpellOptions: TSpellWordOptions;
begin
  Result.SkipAllCaps := FSkipCapitals;
end;

procedure TMainForm.UpdateCaption;
var
  N: string;
begin
  if FFileName = '' then N := rsUntitled else N := ExtractFileName(FFileName);
  if FModified then N := N + ' *';
  if FReadOnly then N := N + ' ' + rsCaptionReadOnly;
  Caption := N + ' - ' + AppName;
  { Every change of document passes here: tell other OpenWP windows which
    one this window has, unless it only looks at it. }
  if FReadOnly then
    ClaimDocument('')
  else
    ClaimDocument(FFileName);
end;

procedure TMainForm.UpdateStatus;
var
  C: TCaretPos;
  Pos: TDocumentPosition;
  Info: UnicodeString;
begin
  C := FEditor.Caret;
  Pos := FDoc.SlotToPosition(C.Paragraph, C.Slot);
  Info := ExplainProperty(FDoc, Pos, fpBold) + '   |   ' +
    ExplainProperty(FDoc, Pos, fpFontSize) + '   |   ' +
    ExplainProperty(FDoc, Pos, fpAlignment);
  FStatus.SimpleText := Format('  %s   |   %d%%   |   %s%s   |   ',
    [SheetStatus, FView.ZoomPercent,
    Format(rsStatusParagraph, [C.Paragraph + 1, FDoc.ParagraphCount, C.Slot]),
    string(IfThen(FEditor.HasSelection, '   ' + rsStatusSelection, ''))]) +
    U8(Info);
  if FReadOnly then
    FStatus.SimpleText := '  ' + rsStatusReadOnly + '   |' + FStatus.SimpleText;
end;

procedure TMainForm.ViewContextPopup(Sender: TObject; MousePos: TPoint; var Handled: Boolean);
const
  MaxSuggestions = 6;
var
  Mi: TMenuItem;
  I: Integer;
  Editable: Boolean;
begin
  Handled := True;
  FreeAndNil(FPopup);
  FPopup := TPopupMenu.Create(Self);
  Mi := FPopup.Items;
  Editable := not FReadOnly;
  FPopupSuggestions := nil;
  if SpellingForPopup(FPopupWord, FPopupPara) then
  begin
    FPopupSuggestions := FSpeller.Suggest(FPopupWord.Word);
    if Length(FPopupSuggestions) > MaxSuggestions then
      SetLength(FPopupSuggestions, MaxSuggestions);
    for I := 0 to High(FPopupSuggestions) do
    begin
      FPopupSuggestions[I] := DocumentForm(FPopupSuggestions[I], FPopupWord.Word);
      { No accelerator: an ampersand in a word is shown as it is. }
      PopupItem(Mi, StringReplace(UTF8Encode(FPopupSuggestions[I]), '&', '&&', [rfReplaceAll]),
        @DoPopupSuggestion, Editable).Tag := I;
    end;
    if Length(FPopupSuggestions) = 0 then
      PopupItem(Mi, rsPopupNoSuggestions, nil, False);
    PopupItem(Mi, rsPopupAddWord, @DoPopupAddWord);
    PopupItem(Mi, '-', nil);
  end;
  { On a footnote or endnote (its number, or its text at the foot of the
    page): open it, the way a double click does. }
  if (MousePos.X <> -1) or (MousePos.Y <> -1) then
    if FView.NoteAt(MousePos.X, MousePos.Y, FPopupCodePara, FPopupCodeElement) then
    begin
      if TFootnoteElement(FDoc.Paragraphs[FPopupCodePara][FPopupCodeElement]).Endnote then
        PopupItem(Mi, rsPopupEditEndnote, @DoPopupEditNote, Editable)
      else
        PopupItem(Mi, rsPopupEditFootnote, @DoPopupEditNote, Editable);
      PopupItem(Mi, '-', nil);
    end;
  AddPopupEditItems(Mi);
  ShowPopup(FView, MousePos);
end;

procedure TMainForm.ViewEditNote(Sender: TObject; AParagraph, AElement: Integer);
begin
  if not FReadOnly then
    EditFootnoteAt(AParagraph, AElement);
end;

{ Writes the document to a PDF file with the hourglass showing.  In the page
  view the window's own layout is written as it stands (it is kept up to
  date as the document is edited), so the document is not laid out again;
  the wrap-to-window view has no pages, so there it is laid out afresh. }
function TMainForm.WritePdf(const ATarget: string): Integer;
begin
  Screen.Cursor := crHourGlass;
  try
    { Let the closed dialog's area repaint and the cursor change reach the
      screen before the work starts; nothing else is waiting this early. }
    Application.ProcessMessages;
    if FView.PageLayout <> nil then
      Result := ExportLayoutPdf(FDoc, FView.PageLayout, ATarget)
    else
      Result := ExportPdf(FDoc, ATarget);
  finally
    Screen.Cursor := crDefault;
  end;
end;

procedure TMainForm.ZoomChanged(Sender: TObject);
begin
  if FMiPageWidth <> nil then
    FMiPageWidth.Checked := FView.FitPageWidth;
  UpdateStatus;
end;

destructor TMainForm.Destroy;
begin
  Application.RemoveAsyncCalls(Self);   { a queued language change, say }
  FSpellSession.Free;
  FSpeller.Free;
  FSpellSkipped.Free;
  FSettings.Free;
  FEditor.Free;
  FDoc.Free;
  inherited Destroy;
end;

function ShortcutDescription: string;
begin
  case ShortcutKind of
    skLinux:
      Result := rsShortcutLinux;
    skWine:
      Result := rsShortcutWine;
  else
    Result := rsShortcutWindows;
  end;
end;

procedure TMainForm.DoDesktopShortcut(Sender: TObject);
var
  Report: string;
begin
  if HaveShortcut and (QuestionDlg(rsDesktopShortcut,
    rsShortcutExists + LineEnding + LineEnding +
    ShortcutDescription, mtConfirmation, [mrYes, rsMakeItAgain, 'IsDefault', mrCancel, rsCancel], 0) <> mrYes) then
    Exit;
  if MakeShortcut(Report) then
    MessageDlg(rsDesktopShortcut, rsShortcutMade + LineEnding + LineEnding +
      Report, mtInformation, [mbOK], 0)
  else
    MessageDlg(rsDesktopShortcut, Report, mtError, [mbOK], 0);
end;

{ Asked once at start-up when there is no shortcut.  Not in portable mode,
  which must leave nothing behind on the computer, nor where there are no
  shortcuts (a Store install, macOS); a "No" is remembered. }
procedure TMainForm.OfferShortcut;
var
  Report: string;
begin
  if IsPortable or not ShortcutsAvailable or
     not FSettings.ReadBool(SecShortcut, 'Offer', True) or HaveShortcut then
    Exit;
  if QuestionDlg(rsDesktopShortcut,
    rsShortcutOffer + LineEnding + LineEnding +
    ShortcutDescription + LineEnding + LineEnding +
    rsShortcutNoAsk,
    mtConfirmation, [mrYes, rsYes, 'IsDefault', mrNo, rsNo], 0) <> mrYes then
  begin
    FSettings.WriteBool(SecShortcut, 'Offer', False);
    FSettings.Save;
    Exit;
  end;
  if MakeShortcut(Report) then
    MessageDlg(rsDesktopShortcut, rsShortcutMade + LineEnding + LineEnding +
      Report, mtInformation, [mbOK], 0)
  else
    MessageDlg(rsDesktopShortcut, Report + LineEnding + LineEnding +
      rsShortcutTryAgain, mtError, [mbOK], 0);
end;

{ The installed font families, sorted, without duplicates and without the
  vertical "@" variants some systems list. }
procedure CollectFontFamilies(AList: TStringList);
var
  I: Integer;
  Name: string;
begin
  AList.CaseSensitive := False;
  AList.Sorted := True;
  AList.Duplicates := dupIgnore;
  for I := 0 to Screen.Fonts.Count - 1 do
  begin
    Name := Trim(Screen.Fonts[I]);
    if (Name <> '') and (Name[1] <> '@') then
      AList.Add(Name);
  end;
end;

{ One dialog for the family and the size.  Only what was changed is applied,
  so choosing a size does not add a needless font code; both changes are one
  undo step. }
procedure TMainForm.DoFont(Sender: TObject);
var
  OldFamily, Family, OldSize, Size: string;
  NewSize: TFontSize;
  Families: TStringList;
  FamiliesOwner: specialize TOwned<TStringList>;
begin
  OldFamily := U8(FEditor.FormattingAtCaret.FontFamily);
  OldSize := U8(FontSizeToStr(FEditor.FormattingAtCaret.FontSize));
  Family := OldFamily;
  Size := OldSize;
  { Where the text carries no font of its own, start from the last choice. }
  if (Family = '') and (FLastFamily <> '') then
    Family := FLastFamily;
  if (Size = '') and (FLastSize <> '') then
    Size := FLastSize;
  Families := FamiliesOwner.Own(TStringList.Create);
  CollectFontFamilies(Families);
  if not AskFont(Families, Family, Size, FFontPlace) then
    Exit;
  FLastFamily := Family;
  FLastSize := Size;
  if (Size <> OldSize) and not TryParseFontSize(UTF8Decode(Size), NewSize) then
  begin
    ShowMessage(rsNotASizeLong);
    Exit;
  end;
  FEditor.BeginGroup(rsUndoFont);
  try
    if (Family <> '') and (Family <> OldFamily) then
      FEditor.SetFontFamily(UTF8Decode(Family));
    if Size <> OldSize then
      FEditor.SetFontSize(NewSize);
  finally
    FEditor.EndGroup;
  end;
end;

function IsDocumentFile(const AFileName: string): Boolean;
var
  X: string;
begin
  X := LowerCase(ExtractFileExt(AFileName));
  Result := (X = PackageExtension) or (X = OdtExtension) or (X = WpdExtension) or
    (X = DocxExtension) or (X = TextExtension);
end;

function IsPictureFile(const AFileName: string): Boolean;
var
  X: string;
begin
  X := LowerCase(ExtractFileExt(AFileName));
  Result := (X = '.png') or (X = '.jpg') or (X = '.jpeg') or (X = '.gif') or
    (X = '.bmp');
end;

{ Files dragged onto the window.  Pictures are inserted inline where they
  were dropped (or at the caret, if dropped outside the text); documents of
  a format File > Open reads are opened or imported.  When both kinds arrive
  together the document wins, since opening it replaces the text the
  pictures would have gone into; only the first document opens.  Files of
  any other kind (a PDF, say) are listed and otherwise ignored. }
procedure TMainForm.FormDropFiles(Sender: TObject; const FileNames: array of string);
var
  I: Integer;
  Doc, Skipped: string;
  Pictures: TStringList;
  PicturesOwner: specialize TOwned<TStringList>;
  Pt: TPoint;
begin
  Doc := '';
  Skipped := '';
  Application.BringToFront;
  Pictures := PicturesOwner.Own(TStringList.Create);
  for I := 0 to High(FileNames) do
    if not FileExists(FileNames[I]) then
      Continue
    else if IsPictureFile(FileNames[I]) then
      Pictures.Add(FileNames[I])
    else if IsDocumentFile(FileNames[I]) then
    begin
      if Doc = '' then
        Doc := FileNames[I];
    end
    else
      Skipped := Skipped + LineEnding + ExtractFileName(FileNames[I]);
  if Skipped <> '' then
    MessageDlg(AppName, rsCannotOpenFiles + Skipped,
      mtInformation, [mbOK], 0);
  if Doc <> '' then
  begin
    if not ConfirmDiscard then
      Exit;
    RememberFolder(Doc);
    OpenFile(Doc);
    Exit;
  end;
  if Pictures.Count = 0 then
    Exit;
  Pt := Mouse.CursorPos;
  if not FView.PlaceCaretAtScreen(Pt) then
    FCodes.PlaceCaretAtScreen(Pt);
  for I := 0 to Pictures.Count - 1 do
  begin
    if not InsertGraphicFromFile(Pictures[I], InlinePlacement) then
      Break;
    RememberFolder(Pictures[I]);
  end;
  if FView.CanFocus then
    FView.SetFocus;
end;

{ ---- the document's right-click menu ---- }

{ Bytes as a short text such as "12.4 MB", with a no-break space (UTF-8)
  so that the number and the unit stay on one line. }
function FormatBytes(ABytes: PtrUInt): string;
const
  NoBreakSpace = #$C2#$A0;
begin
  if ABytes >= 1024 * 1024 then
    Result := FormatFloat('0.0', ABytes / (1024 * 1024)) + NoBreakSpace + 'MB'
  else
    Result := FormatFloat('0.0', ABytes / 1024) + NoBreakSpace + 'KB';
end;

function WidgetSetName: string;
begin
  {$IF DEFINED(LCLgtk2)}
  Result := 'GTK2';
  {$ELSEIF DEFINED(LCLgtk3)}
  Result := 'GTK3';
  {$ELSEIF DEFINED(LCLqt5)}
  Result := 'Qt5';
  {$ELSEIF DEFINED(LCLwin32)}
  Result := 'Windows';
  {$ELSEIF DEFINED(LCLcocoa)}
  Result := 'Cocoa';
  {$ELSE}
  Result := rsUnknownWidgetset;
  {$ENDIF}
end;

procedure TMainForm.DoAbout(Sender: TObject);
const
{$IFDEF WPO}
  BuildTag = ' [WPO Build]';
{$ELSE}
  BuildTag = '';
{$ENDIF}
var
  Heap: TFPCHeapStatus;
begin
  Heap := GetFPCHeapStatus;
  ShowAbout(AppName + ' ' + AppVersion + BuildTag,
    Format(rsAboutBuilt, [{$I %FPCVERSION%}, {$I %FPCTARGETCPU%} + '-' + {$I %FPCTARGETOS%},
      WidgetSetName]) + LineEnding +
    Format(rsAboutSettings, [FSettings.FileName]) + LineEnding +
    Format(rsAboutMemory, [FormatBytes(Heap.CurrHeapUsed)]) + LineEnding +
    Format(rsAboutHeap, [FormatBytes(Heap.CurrHeapSize)]));
end;

{ Direct code modification: double-click a code in the Reveal Codes pane. }
const
  HFNames: array[THeaderFooterKind] of string = (rsHeaderA, rsHeaderB, rsFooterA, rsFooterB);

{ Layout > Header/Footer, as in WordPerfect: pick one of the four, then edit
  the one in force, start a new one here, or discontinue it from here. }
procedure TMainForm.DoHeaderFooter(Sender: TObject);
var
  Items: TStringList;
  ItemsOwner: specialize TOwned<TStringList>;
  Choice: string;
  K, Which: THeaderFooterKind;
  P, E: Integer;
  R: TModalResult;
  Occ: THFOccurrence;
  Src, NewDoc: TDocument;
begin
  Items := ItemsOwner.Own(TStringList.Create);
  for K := Low(THeaderFooterKind) to High(THeaderFooterKind) do
    Items.Add(HFNames[K]);
  Choice := HFNames[hfHeaderA];
  if not AskChoice(rsHeaderFooter, rsWhichHeaderFooter, Items, Choice) then
    Exit;
  Which := hfHeaderA;
  for K := Low(THeaderFooterKind) to High(THeaderFooterKind) do
    if SameText(Trim(Choice), HFNames[K]) then
      Which := K;
  if FEditor.FindHeaderFooter(Which, P, E) and
    (THeaderFooterElement(FDoc.Paragraphs[P][E]).Occurrence <> hoDiscontinue) then
    R := QuestionDlg(HFNames[Which], Format(rsHFAlready, [HFNames[Which]]),
      mtConfirmation, [mrYes, rsHFEdit, mrNo, rsHFNewHere, mrAbort, rsHFDiscontinueHere,
      mrCancel, rsCancel], 0)
  else
    R := QuestionDlg(HFNames[Which], Format(rsHFCreateAsk, [HFNames[Which]]),
      mtConfirmation, [mrNo, rsHFCreate, mrCancel, rsCancel], 0);
  case R of
    mrYes:
      EditHeaderFooterAt(P, E);
    mrNo:
      begin
        Src := NewContentDocument(FDoc.Defaults);
  Src.ShareStyles(FDoc);
        try
          Occ := hoEveryPage;
          if EditInWindow(HFNames[Which], ckHeaderFooter, False, Src, Occ, NewDoc) then
            FEditor.InsertCode(THeaderFooterElement.Create(Which, Occ, NewDoc));
        finally
          Src.Free;
        end;
      end;
    mrAbort:
      FEditor.InsertCode(THeaderFooterElement.Create(Which, hoDiscontinue, nil));
  end;
  if FView.CanFocus then
    FView.SetFocus;
end;

procedure TMainForm.EditHeaderFooterAt(AParagraph, AElement: Integer);
var
  H: THeaderFooterElement;
  Occ: THFOccurrence;
  NewDoc: TDocument;
begin
  H := THeaderFooterElement(FDoc.Paragraphs[AParagraph][AElement]);
  if H.Occurrence = hoDiscontinue then
  begin
    ShowMessage(Format(rsHFDiscontinued, [HFNames[H.Which]]));
    Exit;
  end;
  Occ := H.Occurrence;
  if EditInWindow(HFNames[H.Which], ckHeaderFooter, False, H.Content, Occ, NewDoc) then
    FEditor.ReplaceCode(AParagraph, AElement, THeaderFooterElement.Create(H.Which, Occ, NewDoc));
  if FView.CanFocus then
    FView.SetFocus;
end;

end.
