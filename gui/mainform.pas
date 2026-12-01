unit MainForm;

{ The main window: menus, the normal view, the Reveal Codes pane and a status
  bar that says where the formatting at the caret comes from. }

{$I defines.inc}

interface

uses
  Classes, SysUtils, Forms, Controls, Graphics, Dialogs, Menus, ComCtrls,
  ExtCtrls, StdCtrls, LCLType, Clipbrd, DocumentTokens, Formatting, DocumentModel,
  StrUtils, Types, AppInfo, EditCommands, Editor, RevealCodes, DocPackage, EditorViews,
  FieldsDialog, TableDialogs, TextWindow, LegalTexts, ContentDialog, PdfExport, OdfFormat, WpdFormat, SheetForms, WpImage, IntfGraphics, PostNet, BuiltinFonts, FindDialog, Printing, TextFormat, DocxFormat, DocxExport, Settings, PrintDialog, NativePrintDialog, FontDialog, GraphicDialog,
  MakeFit, MakeFitDialog, IndentDialog, TimedBackup, BackupDialog, DocumentInfo,
  PageNumDialog, SpellWords, SpellCheck, Hunspell, SpellDialog, DocSettingsDialog, DesktopShortcut, SettingsEditor, SystemPaper, SystemLocale, ParagraphStyles, StylesDialog;

type
  TMainForm = class(TForm)
  private
    FDoc: TDocument;
    FEditor: TEditor;
    FView: TDocumentView;
    FCodes: TRevealView;
    FSplitter: TSplitter;
    FHBar, FVBar: TScrollBar;
    FViewPanel: TPanel;
    FStatus: TStatusBar;
    FMenuEdit: TMenuItem;
    FFindForm: TFindForm;
    FMiUndo, FMiRedo: TMenuItem;
    FMiShowCodes, FMiPage: TMenuItem;
    FMiAddressFont: TMenuItem;      { Labels > Use address font; names the font }
    FMiStyle: TMenuItem;            { Format > Paragraph style, one item per style }
    FStyleMenuRevision: Integer;    { FDoc.StylesRevision when FMiStyle was built }
    FFileName: string;
    FModified: Boolean;
    FSettings: TAppSettings;
    FLastDir: string;
    FPrinter: string;
    FCopies: Integer;
    FFit: TFitOptions;
    FFontPlace: TFontDialogPlace;
    FLastFamily, FLastSize: string;
    FFitAsked: Boolean;
    { Backups: timed copies while there are unsaved changes, and previous
      versions kept when saving. }
    FBackupMinutes, FVersions: Integer;
    FBackupTimer: TTimer;
    FUnbackedChanges: Boolean;      { changed since the last timed backup }
    FDirtySince: TDateTime;         { when those changes began }
    FBackupFailed: Boolean;         { the last timed backup failed (reported once) }
    FSuggestedName: string;         { for Save As, when there is no file name }
    FCopyFolder: string;            { a copy of every save goes here; '' = none }
    FCopyFailed: Boolean;           { the copy failed already this session }
    FDateFormatSetting: string;     { [Insert] DateFormat as written; auto = the region's }
    FDateFormat: string;            { Insert > Date; FormatDateTime's format }
    FDateSettings: TFormatSettings; { the region's month and day names }
    FLanguageSetting: string;       { [Document] Language as written; auto = the region's }
    FLanguage: string;              { new documents' language tag (en-GB) }
    FDateCapitals: Boolean;         { Insert > Date in capitals ([Insert] DateCapitals) }
    FAddressFont: string;           { [Fonts] AddressFont as written; '' = built-in }
    FPaperSetting: string;          { [Page] DefaultPaper as written; auto = the system's }
    FPaper: string;                 { new documents' paper: letter, a4 or legal }
    { Spelling: the dictionary is loaded at the first check and kept. }
    FSpellForm: TSpellForm;
    FSpeller: THunspellSpeller;
    FSpellSession: TSpellSession;
    FSpellSkipped: TStringList;     { Skip all, until the program closes }
    FSpellLanguage: string;         { the dictionary in use }
    FSpellChoice: string;           { the one chosen in the Spelling window; '' = the region's }
    FSkipCapitals: Boolean;
    function PersonalDictionaryFile: string;
    function LoadSpeller(const AName: string): Boolean;
    function SpellOptions: TSpellWordOptions;
    procedure DoSpelling(Sender: TObject);
    procedure SpellCommand(Sender: TObject; ACommand: TSpellCommand);
    procedure SpellNext;
    procedure EndSpelling;
    function BackupDir: string;
    procedure BackupTick(Sender: TObject);
    procedure DocumentReplaced;
    procedure RebuildStyleMenu;
    procedure DoStyleItem(Sender: TObject);
    procedure DoEditStyles(Sender: TObject);
    procedure CheckBackupsOnStart(Data: PtrInt);
    procedure DoBackupSettings(Sender: TObject);
    procedure OfferShortcut;
    procedure DoDesktopShortcut(Sender: TObject);
    procedure DoHardSpace(Sender: TObject);
    procedure DoSuperscript(Sender: TObject);
    procedure DoBlockProtect(Sender: TObject);
    procedure DoPageNumbering(Sender: TObject);
    procedure DoNewPageNumber(Sender: TObject);
    procedure DoSuppressPageNumber(Sender: TObject);
    procedure DoHardHyphen(Sender: TObject);
    procedure DoSoftHyphen(Sender: TObject);
    procedure DoInsertDate(Sender: TObject);
    procedure DoDocumentInfo(Sender: TObject);
    procedure DoDocumentSettings(Sender: TObject);
    function ScreenFactor: Double;
    function CurrentFactor: Double;
    procedure LoadSettings;
    procedure ApplyAddressFont;
    procedure LoadWindowPlace;
    function SettingNumber(const ASection, AKey: string; ADefault: Double): Double;
    procedure SaveSettings;
    procedure FormClose(Sender: TObject; var CloseAction: TCloseAction);
    function RunDialog(ADialog: TOpenDialog): Boolean;
    procedure RememberFolder(const AFileName: string);
    function AddItem(AParent: TMenuItem; const ACaption: string;
      AHandler: TNotifyEvent; AKey: Word = 0; AShift: TShiftState = []): TMenuItem;
    procedure BuildMenus;
    procedure BuildSampleDocument;
    procedure EditorDocumentChanged(Sender: TObject);
    procedure EditorCaretChanged(Sender: TObject);
    procedure UpdateStatus;
    procedure UpdateCaption;
    procedure UpdateEditMenu(Sender: TObject);
    function ConfirmDiscard: Boolean;
    procedure DoNew(Sender: TObject);
    procedure DoOpen(Sender: TObject);
    procedure DoSave(Sender: TObject);
    procedure DoSaveAs(Sender: TObject);
    procedure DoExportPdf(Sender: TObject);
    procedure DoPrint(Sender: TObject);
    procedure DoExportOdt(Sender: TObject);
    procedure DoExportDocx(Sender: TObject);
    procedure DoExportWpd(Sender: TObject);
    procedure DoExportText(Sender: TObject);
    procedure DoEnvelope(Sender: TObject);
    procedure DoLabelsOL100(Sender: TObject);
    procedure DoLabelsOL25(Sender: TObject);
    procedure DoLabelsOL125(Sender: TObject);
    procedure DoLabelsOL125Half(Sender: TObject);
    procedure DoLabelsCustom(Sender: TObject);
    procedure DoNormalPages(Sender: TObject);
    procedure DoInsertGraphic(Sender: TObject);
    procedure DoHeaderFooter(Sender: TObject);
    procedure DoFootnote(Sender: TObject);
    procedure DoEditFootnote(Sender: TObject);
    procedure EditHeaderFooterAt(AParagraph, AElement: Integer);
    procedure EditFootnoteAt(AParagraph, AElement: Integer);
    procedure DoInsertPageGraphic(Sender: TObject);
    procedure InsertGraphicFile(const APlace: TImagePlacement);
    function InsertGraphicFromFile(const AFileName: string;
      const APlace: TImagePlacement): Boolean;
    procedure FormDropFiles(Sender: TObject; const FileNames: array of string);
    procedure DoPostNet(Sender: TObject);
    procedure DoPostalFont(Sender: TObject);
    function GuessPostalDigits: string;
    procedure DoGraphicProperties(Sender: TObject);
    procedure ApplySheet(const AForm: TSheetForm);
    function SheetStatus: string;
    procedure DoQuit(Sender: TObject);
    procedure DoUndo(Sender: TObject);
    procedure DoRedo(Sender: TObject);
    procedure DoCut(Sender: TObject);
    procedure DoCopy(Sender: TObject);
    procedure DoPaste(Sender: TObject);
    procedure DoSelectAll(Sender: TObject);
    procedure DoFind(Sender: TObject);
    procedure DoFindNext(Sender: TObject);
    procedure DoFindPrevious(Sender: TObject);
    procedure FindCommand(Sender: TObject; ACommand: TFindCommand);
    procedure DoFindStep(ABackward: Boolean);
    procedure DoBold(Sender: TObject);
    procedure DoItalic(Sender: TObject);
    procedure DoUnderline(Sender: TObject);
    procedure DoFont(Sender: TObject);
    procedure DoMakeItFit(Sender: TObject);
    procedure DoLanguage(Sender: TObject);
    procedure DoLtr(Sender: TObject);
    procedure DoRtl(Sender: TObject);
    procedure DoNormalize(Sender: TObject);
    procedure DoToggleCodes(Sender: TObject);
    procedure DoTogglePage(Sender: TObject);
    procedure DoZoomIn(Sender: TObject);
    procedure DoZoomOut(Sender: TObject);
    procedure DoZoomReset(Sender: TObject);
    procedure DoAbout(Sender: TObject);
    procedure DoLicense(Sender: TObject);
    procedure DoPrivacy(Sender: TObject);
    procedure DoEditSettings(Sender: TObject);
    procedure ZoomChanged(Sender: TObject);
    procedure DoPageBreak(Sender: TObject);
    procedure DoColumnBreak(Sender: TObject);
    procedure DoColumns(Sender: TObject);
    function AskColumns(var ADef: TColumnDef): Boolean;
    function NeedTable: Boolean;
    procedure DoCreateTable(Sender: TObject);
    procedure DoRowBelow(Sender: TObject);
    procedure DoRowAbove(Sender: TObject);
    procedure DoDeleteRow(Sender: TObject);
    procedure DoColumnRight(Sender: TObject);
    procedure DoColumnLeft(Sender: TObject);
    procedure DoDeleteColumn(Sender: TObject);
    procedure DoJoinCells(Sender: TObject);
    procedure DoSplitCell(Sender: TObject);
    procedure DoTableFormat(Sender: TObject);
    procedure DoCellLines(Sender: TObject);
    procedure DoDeleteTable(Sender: TObject);
    procedure DoAlignLeft(Sender: TObject);
    procedure DoAlignCenter(Sender: TObject);
    procedure DoAlignRight(Sender: TObject);
    procedure DoAlignJustify(Sender: TObject);
    procedure DoIndentMore(Sender: TObject);
    procedure DoIndentLess(Sender: TObject);
    procedure DoBulletList(Sender: TObject);
    procedure DoNumberList(Sender: TObject);
    procedure DoListLevelIn(Sender: TObject);
    procedure DoListLevelOut(Sender: TObject);
    procedure DoListStart(Sender: TObject);
    procedure DoListBody(Sender: TObject);
    procedure DoListScheme(Sender: TObject);
    procedure DoFirstLineIndent(Sender: TObject);
    procedure DoParagraph(Sender: TObject);
    procedure DoTabStops(Sender: TObject);
    procedure DoPageSetupAll(Sender: TObject);
    procedure DoPageSetupHere(Sender: TObject);
    procedure PageSetupDialog(AWholeDocument: Boolean);
    procedure ApplyAppDefaults;
    function DefaultPage: TPageSetup;
    procedure EditCodeRequested(Sender: TObject; AParagraph, AElement: Integer);
    procedure FormCloseQuery(Sender: TObject; var CanClose: Boolean);
    function SaveTo(const AFileName: string): Boolean;
    procedure OpenFile(const AFileName: string);
    procedure ReportError(const AMessage: string; E: Exception);
  public
    constructor Create(TheOwner: TComponent); override;
    destructor Destroy; override;
    procedure OpenOnStart(const AFileName: string);
  end;

implementation

function U8(const S: UnicodeString): string;
begin
  Result := string(UTF8Encode(S));
end;

const
  TabSetHelp = 'Tab stops in decimal inches from the left margin, e.g.  0.5  1.5C  3R.  4.5D' +
    LineEnding + 'Types: L left (default), C centre, R right, D decimal;  a final . adds a dot leader.' +
    LineEnding + 'Add  every 0.5  for stops that repeat after the last one.  "default" clears the set.';
  TabSetBadInput = 'Please enter positions in inches, each optionally followed by L, C, R or D ' +
    'and a dot for a leader, for example:  0.5 1.5C 3R. every 0.5';

constructor TMainForm.Create(TheOwner: TComponent);
begin
  inherited CreateNew(TheOwner);
  Caption := 'OpenWP';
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

  FStatus := TStatusBar.Create(Self);
  FStatus.Parent := Self;
  FStatus.Align := alBottom;
  FStatus.AutoSize := False;
  FStatus.Height := 24;
  FStatus.SimplePanel := True;

  FCodes := TRevealView.Create(Self, FEditor);
  FCodes.Parent := Self;
  FCodes.Align := alBottom;
  FCodes.Height := 190;
  FCodes.OnEditCode := @EditCodeRequested;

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
  FView.HorzScrollBar := FHBar;
  FView.VertScrollBar := FVBar;

  { Stack the bottom-aligned controls explicitly: splitter above the codes
    pane above the status bar. }
  FStatus.Top := 3000;
  FCodes.Top := 2000;
  FSplitter.Top := 1900;

  FEditor.OnDocumentChanged := @EditorDocumentChanged;
  FEditor.OnCaretChanged := @EditorCaretChanged;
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

destructor TMainForm.Destroy;
begin
  FSpellSession.Free;
  FSpeller.Free;
  FSpellSkipped.Free;
  FSettings.Free;
  FEditor.Free;
  FDoc.Free;
  inherited Destroy;
end;

const
  MinWindowWidth = 400;
  MinWindowHeight = 300;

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

function TMainForm.CurrentFactor: Double;
begin
  Result := 1.0;
  if Scaled and (DesignTimePPI > 0) and (PixelsPerInch > 0) then
    Result := PixelsPerInch / DesignTimePPI;
end;

function NumText(V: Double): string;
begin
  Result := string(UTF8Encode(FormatNumber(V)));
end;

function ParseNum(const S: string; out V: Double): Boolean;
begin
  Result := TryParseNumber(UTF8Decode(S), V);
end;

{ "auto" or nothing: the computer decides. }
function IsAuto(const S: string): Boolean;
begin
  Result := (Trim(S) = '') or SameText(Trim(S), 'auto');
end;

function TMainForm.SettingNumber(const ASection, AKey: string; ADefault: Double): Double;
begin
  if not ParseNum(FSettings.ReadString(ASection, AKey, ''), Result) then
    Result := ADefault;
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
  FLanguageSetting := Trim(FSettings.ReadString(SecDocument, 'Language', 'auto'));
  FLanguage := FLanguageSetting;
  if IsAuto(FLanguage) then
    FLanguage := SystemLanguageTag;
  if FLanguage = '' then
    FLanguage := string(UTF8Encode(StandardDefaults.Language));
  FDateCapitals := FSettings.ReadBool(SecInsert, 'DateCapitals', False);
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
  FMiAddressFont.Caption := '&Use address font (' + UTF8Encode(AddressFont) + ')';
  if AddressFont <> Before then
  begin
    FView.DocumentChanged;
    FCodes.DocumentChanged;
  end;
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
  FSettings.WriteInt(SecView, 'CodesHeight', Round(FCodes.Height / F));
  FSettings.WriteBool(SecView, 'RevealCodes', FMiShowCodes.Checked);
  FSettings.WriteBool(SecView, 'PageView', FMiPage.Checked);
  FSettings.WriteString(SecFiles, 'LastFolder', StorablePath(FLastDir, PortableFolder, IsPortable));
  FSettings.WriteString(SecPrint, 'Printer', FPrinter);
  FSettings.WriteInt(SecPrint, 'Copies', FCopies);
  FSettings.WriteInt(SecBackup, 'TimedMinutes', FBackupMinutes);
  FSettings.WriteInt(SecBackup, 'PreviousVersions', FVersions);
  FSettings.WriteString(SecInsert, 'DateFormat', FDateFormatSetting);
  FSettings.WriteString(SecDocument, 'Language', FLanguageSetting);
  FSettings.WriteBool(SecInsert, 'DateCapitals', FDateCapitals);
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

procedure TMainForm.FormClose(Sender: TObject; var CloseAction: TCloseAction);
begin
  { Closing normally: the changes were saved or deliberately discarded. }
  RemoveOwnBackup(BackupDir);
  SaveSettings;
end;

{ Runs an open or save dialog and remembers the folder it ended up in. }
function TMainForm.RunDialog(ADialog: TOpenDialog): Boolean;
begin
  Result := ADialog.Execute;
  if Result and (ADialog.FileName <> '') then
    RememberFolder(ADialog.FileName);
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

procedure TMainForm.OpenOnStart(const AFileName: string);
var
  F: string;
begin
  { A Linux path when started from the Wine desktop entry. }
  F := StartupFileName(AFileName);
  if (F <> '') and FileExists(F) then
    OpenFile(F);
end;

{ ---- menus ---- }

function TMainForm.AddItem(AParent: TMenuItem; const ACaption: string;
  AHandler: TNotifyEvent; AKey: Word; AShift: TShiftState): TMenuItem;
begin
  Result := TMenuItem.Create(Self);
  Result.Caption := ACaption;
  Result.OnClick := AHandler;
  if AKey <> 0 then
    Result.ShortCut := ShortCut(AKey, AShift);
  AParent.Add(Result);
end;

procedure TMainForm.BuildMenus;
var
  Bar: TMainMenu;
  M: TMenuItem;

  function Top(const ACaption: string): TMenuItem;
  begin
    Result := TMenuItem.Create(Self);
    Result.Caption := ACaption;
    Bar.Items.Add(Result);
  end;

begin
  Bar := TMainMenu.Create(Self);
  Menu := Bar;

  M := Top('&File');
  AddItem(M, '&New', @DoNew, VK_N, [ssCtrl]);
  AddItem(M, '&Open...', @DoOpen, VK_O, [ssCtrl]);
  AddItem(M, '&Save', @DoSave, VK_S, [ssCtrl]);
  AddItem(M, 'Save &As...', @DoSaveAs);
  AddItem(M, 'Export as OD&T...', @DoExportOdt);
  AddItem(M, 'Export as Wor&d (.docx)...', @DoExportDocx);
  AddItem(M, 'Export as &WordPerfect...', @DoExportWpd);
  AddItem(M, 'Export as p&lain text...', @DoExportText);
  AddItem(M, 'E&xport as PDF...', @DoExportPdf);
  AddItem(M, '&Print...', @DoPrint, VK_P, [ssCtrl]);
  AddItem(M, '-', nil);
  AddItem(M, 'Document &information...', @DoDocumentInfo);
  AddItem(M, 'Document s&ettings...', @DoDocumentSettings);
  AddItem(M, '&Backup settings...', @DoBackupSettings);
  AddItem(M, 'Create des&ktop shortcut', @DoDesktopShortcut);
  AddItem(M, '-', nil);
  AddItem(M, '&Quit', @DoQuit, VK_Q, [ssCtrl]);

  FMenuEdit := Top('&Edit');
  FMenuEdit.OnClick := @UpdateEditMenu;
  FMiUndo := AddItem(FMenuEdit, '&Undo', @DoUndo, VK_Z, [ssCtrl]);
  FMiRedo := AddItem(FMenuEdit, '&Redo', @DoRedo, VK_Y, [ssCtrl]);
  AddItem(FMenuEdit, '-', nil);
  AddItem(FMenuEdit, 'Cu&t', @DoCut, VK_X, [ssCtrl]);
  AddItem(FMenuEdit, '&Copy', @DoCopy, VK_C, [ssCtrl]);
  AddItem(FMenuEdit, '&Paste', @DoPaste, VK_V, [ssCtrl]);
  AddItem(FMenuEdit, '-', nil);
  AddItem(FMenuEdit, '&Find and replace...', @DoFind, VK_F, [ssCtrl]);
  AddItem(FMenuEdit, 'R&eplace...', @DoFind, VK_H, [ssCtrl]);
  AddItem(FMenuEdit, 'Find &next', @DoFindNext, VK_F3);
  AddItem(FMenuEdit, 'Find pre&vious', @DoFindPrevious, VK_F3, [ssShift]);
  AddItem(FMenuEdit, '-', nil);
  AddItem(FMenuEdit, '&Spelling...', @DoSpelling, VK_F7);
  AddItem(FMenuEdit, '-', nil);
  AddItem(FMenuEdit, 'Select &All', @DoSelectAll, VK_A, [ssCtrl]);

  M := Top('F&ormat');
  AddItem(M, '&Bold', @DoBold, VK_B, [ssCtrl]);
  AddItem(M, '&Italic', @DoItalic, VK_I, [ssCtrl]);
  AddItem(M, '&Underline', @DoUnderline, VK_U, [ssCtrl]);
  AddItem(M, '&Superscript', @DoSuperscript, VK_OEM_PLUS, [ssCtrl, ssShift]);
  AddItem(M, '-', nil);
  AddItem(M, '&Font...', @DoFont, VK_F9);
  AddItem(M, 'Lan&guage...', @DoLanguage);
  AddItem(M, '&Direction: left to right', @DoLtr);
  AddItem(M, 'Direction: rig&ht to left', @DoRtl);
  AddItem(M, '-', nil);
  AddItem(M, 'Align &left', @DoAlignLeft, VK_L, [ssCtrl]);
  AddItem(M, 'Align &centre', @DoAlignCenter, VK_E, [ssCtrl]);
  AddItem(M, 'Align &right', @DoAlignRight, VK_R, [ssCtrl]);
  AddItem(M, '&Justify', @DoAlignJustify, VK_J, [ssCtrl]);
  AddItem(M, 'Indent &more', @DoIndentMore, VK_M, [ssCtrl]);
  AddItem(M, 'Indent l&ess', @DoIndentLess, VK_M, [ssCtrl, ssShift]);
  AddItem(M, 'First line i&ndent...', @DoFirstLineIndent);
  AddItem(M, '&Paragraph...', @DoParagraph);
  AddItem(M, '&Tab Set...', @DoTabStops);
  AddItem(M, '-', nil);
  FMiStyle := AddItem(M, 'Paragraph st&yle', nil);
  AddItem(M, '-', nil);
  AddItem(M, 'Remove redund&ant codes', @DoNormalize);

  M := Top('Li&sts');
  AddItem(M, '&Bulleted list', @DoBulletList, VK_L, [ssCtrl, ssShift]);
  AddItem(M, '&Numbered list', @DoNumberList, VK_N, [ssCtrl, ssShift]);
  AddItem(M, 'List level &in (Tab at start of item)', @DoListLevelIn);
  AddItem(M, 'List level &out (Shift+Tab)', @DoListLevelOut);
  AddItem(M, '&Start numbering at...', @DoListStart);
  AddItem(M, 'Body &text in a list or outline', @DoListBody, VK_B, [ssCtrl, ssShift]);
  AddItem(M, 'O&utline style...', @DoListScheme);

  M := Top('&Page');
  AddItem(M, 'Insert &page break', @DoPageBreak, VK_RETURN, [ssCtrl]);
  AddItem(M, '-', nil);
  AddItem(M, 'Page nu&mbering...', @DoPageNumbering);
  AddItem(M, '&New page number...', @DoNewPageNumber);
  AddItem(M, '&Suppress page number (this page)', @DoSuppressPageNumber);
  AddItem(M, 'Page set&up (whole document)...', @DoPageSetupAll);
  AddItem(M, 'Page setup from &here on...', @DoPageSetupHere);
  AddItem(M, '&Columns...', @DoColumns);
  AddItem(M, '-', nil);
  AddItem(M, 'Block P&rotect (keep on one page)', @DoBlockProtect);
  AddItem(M, 'Make It F&it...', @DoMakeItFit);

  M := Top('&Insert');
  AddItem(M, '&Header/Footer...', @DoHeaderFooter);
  AddItem(M, '&Footnote...', @DoFootnote, VK_F7, [ssCtrl]);
  AddItem(M, '&Edit footnote...', @DoEditFootnote, VK_F7, [ssCtrl, ssShift]);
  AddItem(M, '-', nil);
  AddItem(M, '&Column break', @DoColumnBreak, VK_RETURN, [ssCtrl, ssShift]);
  AddItem(M, '-', nil);
  AddItem(M, '&Date (as text)', @DoInsertDate, VK_D, [ssCtrl]);
  AddItem(M, '-', nil);
  AddItem(M, 'Hard &space (never breaks the line)', @DoHardSpace, VK_SPACE, [ssCtrl]);
  AddItem(M, 'Hard h&yphen (never breaks the line)', @DoHardHyphen, VK_OEM_MINUS, [ssCtrl, ssShift]);
  AddItem(M, 'S&oft hyphen (where a word may divide)', @DoSoftHyphen);

  M := Top('&Labels');
  AddItem(M, '#10 &Envelope', @DoEnvelope);
  AddItem(M, '&OL100 mailing labels (14 per sheet)', @DoLabelsOL100);
  AddItem(M, 'OL&25 return address labels (80 per sheet)', @DoLabelsOL25);
  AddItem(M, 'OL12&5 shipping labels (10 per sheet)', @DoLabelsOL125);
  AddItem(M, 'OL125 shipping labels, &half sheet (5, one column)', @DoLabelsOL125Half);
  AddItem(M, '&Custom label sheet...', @DoLabelsCustom);
  AddItem(M, '-', nil);
  AddItem(M, '&Normal pages (no labels)', @DoNormalPages);
  AddItem(M, '-', nil);
  AddItem(M, 'Ne&xt label (page break)', @DoPageBreak);
  AddItem(M, '-', nil);
  AddItem(M, 'Insert &PostNet barcode...', @DoPostNet, VK_P, [ssCtrl, ssShift]);
  FMiAddressFont := AddItem(M, '&Use address font', @DoPostalFont);

  M := Top('&Graphics');
  AddItem(M, '&Insert graphic...', @DoInsertGraphic, VK_G, [ssCtrl]);
  AddItem(M, 'Insert &page graphic...', @DoInsertPageGraphic, VK_G, [ssCtrl, ssShift]);
  AddItem(M, 'Graphic p&roperties...', @DoGraphicProperties);

  M := Top('&Table');
  AddItem(M, '&Create table...', @DoCreateTable, VK_F12);
  AddItem(M, '-', nil);
  AddItem(M, 'Insert row &below', @DoRowBelow);
  AddItem(M, 'Insert row &above', @DoRowAbove);
  AddItem(M, '&Delete row', @DoDeleteRow);
  AddItem(M, '-', nil);
  AddItem(M, 'Insert column &right', @DoColumnRight);
  AddItem(M, 'Insert column &left', @DoColumnLeft);
  AddItem(M, 'Delete colu&mn', @DoDeleteColumn);
  AddItem(M, '-', nil);
  AddItem(M, '&Join cells (selected, or with the cell to the right)', @DoJoinCells);
  AddItem(M, '&Split joined cell', @DoSplitCell);
  AddItem(M, '-', nil);
  AddItem(M, 'Column &widths and lines...', @DoTableFormat);
  AddItem(M, 'C&ell lines...', @DoCellLines);
  AddItem(M, '-', nil);
  AddItem(M, 'Delete &table', @DoDeleteTable);

  M := Top('&View');
  FMiShowCodes := AddItem(M, 'Reveal &Codes', @DoToggleCodes, VK_F11);
  FMiShowCodes.Checked := True;
  FMiPage := AddItem(M, '&Page view', @DoTogglePage, VK_F10);
  FMiPage.Checked := True;
  AddItem(M, '-', nil);
  AddItem(M, 'Zoom &in', @DoZoomIn, VK_ADD, [ssCtrl]);
  AddItem(M, 'Zoom &out', @DoZoomOut, VK_SUBTRACT, [ssCtrl]);
  AddItem(M, '&Actual size', @DoZoomReset, VK_0, [ssCtrl]);

  M := Top('&Help');
  AddItem(M, '&License...', @DoLicense);
  AddItem(M, '&Privacy Policy...', @DoPrivacy);
  AddItem(M, '-', nil);
  AddItem(M, 'Edit &settings file (' + SettingsFileBaseName + ')...', @DoEditSettings);
  AddItem(M, '-', nil);
  AddItem(M, '&About ' + AppName + '...', @DoAbout);
end;

procedure TMainForm.UpdateEditMenu(Sender: TObject);
begin
  FMiUndo.Enabled := FEditor.CanUndo;
  FMiRedo.Enabled := FEditor.CanRedo;
  if FEditor.CanUndo then
    FMiUndo.Caption := '&Undo ' + FEditor.UndoName
  else
    FMiUndo.Caption := '&Undo';
  if FEditor.CanRedo then
    FMiRedo.Caption := '&Redo ' + FEditor.RedoName
  else
    FMiRedo.Caption := '&Redo';
end;

{ ---- document ---- }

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

{ The paper new documents start on ([Page] DefaultPaper), with 1" margins. }
function TMainForm.DefaultPage: TPageSetup;
begin
  PaperPage(FPaper, Result);
end;

{ The welcome text is English; the document's language is the computer's
  (see ApplyAppDefaults).  When they differ, the text is marked English and
  the document's language follows it, for what the user types after it. }
procedure TMainForm.BuildSampleDocument;
const
  SampleLanguage = 'en-US';
var
  P: TParagraph;
  Mark: Boolean;
begin
  FDoc.Title := 'Welcome';
  Mark := not SameText(string(FDoc.Defaults.Language), SampleLanguage);
  P := FDoc.Paragraphs[0];
  if Mark then
    FDoc.AppendElement(P, TLanguageElement.Create(SampleLanguage));
  FDoc.AppendElement(P, TFontSizeElement.Create(RelativeSize(150)));
  FDoc.AppendElement(P, TToggleElement.Create(tgBold, True));
  FDoc.AppendText(P, 'Welcome to OpenWP');
  FDoc.AppendElement(P, TToggleElement.Create(tgBold, False));
  FDoc.AppendElement(P, TFontSizeElement.Create(RelativeSize(100)));
  P := FDoc.AppendParagraph;
  FDoc.AppendText(P, 'The formatting you see above is made of ');
  FDoc.AppendElement(P, TToggleElement.Create(tgItalic, True));
  FDoc.AppendText(P, 'codes');
  FDoc.AppendElement(P, TToggleElement.Create(tgItalic, False));
  FDoc.AppendText(P, '. Click into the lower pane to see them, delete one, ');
  FDoc.AppendText(P, 'or double-click a code to change it.');
  P := FDoc.AppendParagraph;
  FDoc.AppendText(P, 'Ctrl+B, Ctrl+I, Ctrl+U format a selection. Ctrl+Z undoes. F11 hides the codes.');
  if Mark then
    FDoc.AppendElement(P, TLanguageElement.Create(FDoc.Defaults.Language));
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

procedure TMainForm.EditorCaretChanged(Sender: TObject);
begin
  FView.CaretChanged;
  FCodes.CaretChanged;
  UpdateStatus;
end;

procedure TMainForm.UpdateCaption;
var
  N: string;
begin
  if FFileName = '' then N := 'Untitled' else N := ExtractFileName(FFileName);
  if FModified then N := N + ' *';
  Caption := N + ' - OpenWP';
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
  FStatus.SimpleText := Format('  %s   |   %d%%   |   Paragraph %d of %d, slot %d%s   |   ',
    [SheetStatus, FView.ZoomPercent, C.Paragraph + 1,
    FDoc.ParagraphCount, C.Slot, string(IfThen(FEditor.HasSelection, '   (selection)', ''))]) +
    U8(Info);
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
      Result := Format('%s, sheet %d of %d', [U8(Form.Cells[Cell].Name), Pg div CC + 1,
        SheetsForPages(Form, FView.PageCountForStatus)])
    else
      Result := Format('Label %d, sheet %d of %d', [Cell + 1, Pg div CC + 1,
        SheetsForPages(Form, FView.PageCountForStatus)]);
  end
  else
    Result := Format('Page %d of %d', [Pg + 1, FView.PageCountForStatus]);
end;

procedure TMainForm.ReportError(const AMessage: string; E: Exception);
begin
  MessageDlg('OpenWP', AMessage + LineEnding + E.Message, mtError, [mbOK], 0);
end;

function TMainForm.ConfirmDiscard: Boolean;
begin
  if not FModified then
    Exit(True);
  Result := MessageDlg('OpenWP', 'Discard the changes to this document?',
    mtConfirmation, [mbYes, mbNo], 0) = mrYes;
end;

procedure TMainForm.FormCloseQuery(Sender: TObject; var CanClose: Boolean);
begin
  CanClose := ConfirmDiscard;
end;

procedure TMainForm.DoNew(Sender: TObject);
begin
  if not ConfirmDiscard then
    Exit;
  FDoc.Reset;
  ApplyAppDefaults;
  FFileName := '';
  FEditor.ResetState;
  FModified := False;
  DocumentReplaced;
  UpdateCaption;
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
      ReportError('Cannot open ' + AFileName, E);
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
      MessageDlg('OpenWP', ExtractFileName(AFileName) + ' was damaged and has been ' +
        'repaired.' + LineEnding + Report.Detail + LineEnding + LineEnding +
        'Save the document to store the repaired copy.', mtWarning, [mbOK], 0);
    end
    else
    begin
      FFileName := '';
      MessageDlg('OpenWP', ExtractFileName(AFileName) + ' was damaged.  What could ' +
        'be read has been recovered.' + LineEnding + Report.Detail + LineEnding + LineEnding +
        'Check the document before saving it; Save will ask for a name.', mtWarning, [mbOK], 0);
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
end;

procedure TMainForm.DoOpen(Sender: TObject);
var
  D: TOpenDialog;
begin
  if not ConfirmDiscard then
    Exit;
  D := TOpenDialog.Create(Self);
  try
    D.InitialDir := FLastDir;
    D.Filter := 'All supported documents|*' + PackageExtension + ';*' + OdtExtension +
      ';*' + WpdExtension + ';*' + TextExtension + ';*' + DocxExtension +
      '|OpenWP documents (*' + PackageExtension + ')|*' + PackageExtension +
      '|OpenDocument text (*' + OdtExtension + ')|*' + OdtExtension +
      '|WordPerfect 5.x, 6 and later (*' + WpdExtension + ')|*' + WpdExtension +
      '|Word (*' + DocxExtension + ')|*' + DocxExtension +
      '|Plain text (*' + TextExtension + ')|*' + TextExtension +
      '|Previous versions (*' + PackageExtension + '.bk1 ...)|*' + PackageExtension + '.bk*' +
      '|All files|*';
    if RunDialog(D) then
      OpenFile(D.FileName);
  finally
    D.Free;
  end;
end;

function TMainForm.SaveTo(const AFileName: string): Boolean;
begin
  Result := False;
  try
    SaveDocumentToFile(FDoc, AFileName, FVersions);
  except
    on E: Exception do
    begin
      ReportError('Cannot save ' + AFileName, E);
      Exit;
    end;
  end;
  FFileName := AFileName;
  FModified := False;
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
      FStatus.SimpleText := '  Saved, and copied to ' + CopyTargetFor(AFileName, FCopyFolder);
    except
      on E: Exception do
      begin
        if not FCopyFailed then
          MessageDlg('OpenWP', 'The document was saved, but the copy in ' + FCopyFolder +
            ' could not be made.' + LineEnding + E.Message, mtWarning, [mbOK], 0)
        else
          FStatus.SimpleText := '  Saved, but not copied: ' + E.Message;
        FCopyFailed := True;
      end;
    end;
  UpdateCaption;
  Result := True;
end;

procedure TMainForm.DoSaveAs(Sender: TObject);
var
  D: TSaveDialog;
  Target: string;
begin
  D := TSaveDialog.Create(Self);
  try
    D.InitialDir := FLastDir;
    D.Filter := 'OpenWP documents (*' + PackageExtension + ')|*' + PackageExtension;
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
  finally
    D.Free;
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
    D.Filter := 'PDF files (*.pdf)|*.pdf';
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
  Screen.Cursor := crHourGlass;
  try
    try
      Pages := ExportPdf(FDoc, Target);
      FStatus.SimpleText := 'Exported ' + IntToStr(Pages) + ' page(s) to ' + Target;
    except
      on E: Exception do
        MessageDlg(AppName, 'The PDF could not be written: ' + E.Message, mtError, [mbOK], 0);
    end;
  finally
    Screen.Cursor := crDefault;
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
    D.Filter := 'OpenDocument text (*' + OdtExtension + ')|*' + OdtExtension;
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
    FStatus.SimpleText := 'Exported to ' + Target;
  except
    on E: Exception do
      ReportError('Cannot export ' + Target, E);
  end;
end;

procedure TMainForm.DoExportDocx(Sender: TObject);
var
  D: TSaveDialog;
  Target: string;
begin
  D := TSaveDialog.Create(Self);
  try
    D.InitialDir := FLastDir;
    D.Filter := 'Word (*' + DocxExtension + ')|*' + DocxExtension;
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
    FStatus.SimpleText := 'Exported to ' + Target;
  except
    on E: Exception do
      ReportError('Cannot export ' + Target, E);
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
    D.Filter := 'Plain text (*' + TextExtension + ')|*' + TextExtension;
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
    FStatus.SimpleText := 'Exported to ' + Target + ' (text only: formatting, page breaks and pictures are not written)';
  except
    on E: Exception do
      ReportError('Cannot export ' + Target, E);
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
    D.Filter := 'WordPerfect 5.1 (*' + WpdExtension + ')|*' + WpdExtension;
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
      FStatus.SimpleText := 'Exported to ' + Target + ' (' + IntToStr(Lost) +
        ' character(s) without a WordPerfect equivalent became "?")'
    else
      FStatus.SimpleText := 'Exported to ' + Target;
  except
    on E: Exception do
      ReportError('Cannot export ' + Target, E);
  end;
end;

procedure TMainForm.DoSave(Sender: TObject);
begin
  if FFileName = '' then
    DoSaveAs(Sender)
  else
    SaveTo(FFileName);
end;

procedure TMainForm.DoQuit(Sender: TObject);
begin
  Close;
end;

{ ---- backups ---- }

function TMainForm.BackupDir: string;
begin
  Result := TimedBackup.BackupFolder(AppDataFolder);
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
  Item := AddItem(FMiStyle, '&Body text (no style)', @DoStyleItem);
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
  AddItem(FMiStyle, '&Edit styles...', @DoEditStyles);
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

procedure TMainForm.DoEditStyles(Sender: TObject);
begin
  ShowStylesWindow(FEditor, FDoc);
  if FDoc.StylesRevision <> FStyleMenuRevision then
    RebuildStyleMenu;
  if FView.CanFocus then
    FView.SetFocus;
end;

procedure TMainForm.DocumentReplaced;
begin
  RebuildStyleMenu;
  EndSpelling;
  RemoveOwnBackup(BackupDir);
  FUnbackedChanges := False;
  FBackupFailed := False;
  FSuggestedName := '';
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
    FStatus.SimpleText := '  Timed backup made at ' + FormatDateTime('hh:nn', Now);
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
          ReportError('The timed backup could not be made in ' + BackupDir, E);
        finally
          FBackupTimer.Enabled := True;
        end;
      end;
    end;
  end;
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
      DocName := 'an untitled document';
    Msg := 'OpenWP did not close normally last time.  A timed backup of ' + DocName +
      ' was made at ' + FormatDateTime('yyyy-mm-dd hh:nn', Found[I].Saved) + '.';
    if Opened then
      R := QuestionDlg('Timed backup', Msg + LineEnding + LineEnding +
        'Another backup is open already.  Delete this one, or keep it for later?',
        mtWarning, [mrNo, 'Delete it', mrCancel, 'Keep it for later'], 0)
    else
      R := QuestionDlg('Timed backup', Msg + LineEnding + LineEnding +
        'Open it now, delete it, or keep it for later?',
        mtWarning, [mrYes, 'Open it', mrNo, 'Delete it', mrCancel, 'Keep it for later'], 0);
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

function ShortcutDescription: string;
begin
  case ShortcutKind of
    skLinux:
      Result := 'It puts OpenWP in your applications menu and on your desktop.';
    skWine:
      Result := 'OpenWP is running under Wine, so this makes a Linux shortcut ' +
        '(in your applications menu and on your desktop) that starts this ' +
        'Windows copy of OpenWP through Wine.';
  else
    Result := 'It puts an OpenWP shortcut on your desktop.';
  end;
end;

{ Asked once at start-up when there is no shortcut.  Not in portable mode,
  which must leave nothing behind on the computer; a "No" is remembered. }
procedure TMainForm.OfferShortcut;
var
  Report: string;
begin
  if IsPortable or not FSettings.ReadBool(SecShortcut, 'Offer', True) or HaveShortcut then
    Exit;
  if QuestionDlg('Desktop shortcut',
    'OpenWP has no desktop shortcut.  Create one now?' + LineEnding + LineEnding +
    ShortcutDescription + LineEnding + LineEnding +
    'If you choose No, OpenWP will not ask again; File > Create desktop ' +
    'shortcut makes one at any time.',
    mtConfirmation, [mrYes, 'Yes', 'IsDefault', mrNo, 'No'], 0) <> mrYes then
  begin
    FSettings.WriteBool(SecShortcut, 'Offer', False);
    FSettings.Save;
    Exit;
  end;
  if MakeShortcut(Report) then
    MessageDlg('Desktop shortcut', 'The shortcut has been made.' + LineEnding + LineEnding +
      Report, mtInformation, [mbOK], 0)
  else
    MessageDlg('Desktop shortcut', Report + LineEnding + LineEnding +
      'You can try again from File > Create desktop shortcut.', mtError, [mbOK], 0);
end;

procedure TMainForm.DoDesktopShortcut(Sender: TObject);
var
  Report: string;
begin
  if HaveShortcut and (QuestionDlg('Desktop shortcut',
    'OpenWP already has a desktop shortcut.  Make it again?' + LineEnding + LineEnding +
    ShortcutDescription, mtConfirmation, [mrYes, 'Make it again', 'IsDefault', mrCancel, 'Cancel'], 0) <> mrYes) then
    Exit;
  if MakeShortcut(Report) then
    MessageDlg('Desktop shortcut', 'The shortcut has been made.' + LineEnding + LineEnding +
      Report, mtInformation, [mbOK], 0)
  else
    MessageDlg('Desktop shortcut', Report, mtError, [mbOK], 0);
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

procedure TMainForm.DoNewPageNumber(Sender: TObject);
var
  S: string;
  N: Integer;
begin
  S := '1';
  if not InputQuery('New Page Number', 'Number this page (and count on from it):', S) then
    Exit;
  if not TryStrToInt(Trim(S), N) or (N < 1) then
  begin
    ShowMessage('Please enter a whole number of 1 or more.');
    Exit;
  end;
  FEditor.InsertPageNumbering(TPageNumberingElement.CreateRestart(N), False);
end;

procedure TMainForm.DoSuppressPageNumber(Sender: TObject);
begin
  FEditor.InsertPageNumbering(TPageNumberingElement.CreateSuppress, False);
end;

procedure TMainForm.DoBlockProtect(Sender: TObject);
begin
  FEditor.ToggleBlockProtect;
end;

procedure TMainForm.DoSuperscript(Sender: TObject);
begin
  FEditor.ToggleSuperscript;
end;

procedure TMainForm.DoHardSpace(Sender: TObject);
begin
  FEditor.TypeText(WideChar($00A0));
end;

procedure TMainForm.DoHardHyphen(Sender: TObject);
begin
  FEditor.TypeText(WideChar($2011));
end;

procedure TMainForm.DoSoftHyphen(Sender: TObject);
begin
  FEditor.TypeText(WideChar($00AD));
end;

procedure TMainForm.DoInsertDate(Sender: TObject);
begin
  FEditor.TypeText(DateText(Now, FDateFormat, FDateCapitals, FDateSettings));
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
  Msg := Line('Words', C.Body.Words) +
    Line('Characters', C.Body.Characters) +
    Line('Characters without spaces', C.Body.CharactersNoSpaces) +
    Line('Paragraphs', C.Body.Paragraphs) +
    Line('Pages', FView.PageCountForStatus);
  if C.NoteCount > 0 then
    Msg := Msg + LineEnding + Line('Footnotes', C.NoteCount) +
      Line('Words in footnotes', C.Notes.Words);
  if FEditor.HasSelection then
  begin
    S := CountText(FEditor.SelectedText);
    Msg := Msg + LineEnding + 'In the selection:' + LineEnding +
      Line('Words', S.Words) + Line('Characters', S.Characters);
  end;
  if FDoc.LegalFiling then
    Msg := Msg + LineEnding + 'Marked as a legal filing: Make It Fit is off.' + LineEnding;
  if FFileName <> '' then
    Msg := ExtractFileName(FFileName) + LineEnding + LineEnding + Msg;
  MessageDlg('Document Information', Msg, mtInformation, [mbOK], 0);
end;

procedure TMainForm.DoDocumentSettings(Sender: TObject);
var
  T: UnicodeString;
  Legal: Boolean;
begin
  T := FDoc.Title;
  Legal := FDoc.LegalFiling;
  if AskDocumentSettings(T, Legal) then
    FEditor.SetDocumentSettings(T, Legal);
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

{ ---- edit and format commands ---- }

procedure TMainForm.DoUndo(Sender: TObject);
begin
  FEditor.Undo;
end;

procedure TMainForm.DoRedo(Sender: TObject);
begin
  FEditor.Redo;
end;

procedure TMainForm.DoCut(Sender: TObject);
begin
  FEditor.Cut;
  if FEditor.ClipboardText <> '' then
    Clipboard.AsText := U8(FEditor.ClipboardText);
end;

procedure TMainForm.DoCopy(Sender: TObject);
begin
  FEditor.Copy;
  if FEditor.ClipboardText <> '' then
    Clipboard.AsText := U8(FEditor.ClipboardText);
end;

procedure TMainForm.DoPaste(Sender: TObject);
begin
  FEditor.PasteExternal(UTF8Decode(Clipboard.AsText));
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
    FFindForm.SetStatus('Not found');
end;

procedure TMainForm.DoFindNext(Sender: TObject);
begin
  DoFindStep(False);
end;

procedure TMainForm.DoFindPrevious(Sender: TObject);
begin
  DoFindStep(True);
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
          FFindForm.SetStatus('Replaced')
        else if not FEditor.HasSelection then
          FFindForm.SetStatus('Not found');
      end;
    fcReplaceAll:
      begin
        N := FEditor.ReplaceAll(FFindForm.Needle, FFindForm.Replacement, FFindForm.Options);
        if N = 0 then
          FFindForm.SetStatus('Not found')
        else
          FFindForm.SetStatus(IntToStr(N) + ' replaced');
      end;
  end;
end;

{ ---- spelling ---- }

function TMainForm.PersonalDictionaryFile: string;
begin
  Result := AppDataFolder + 'words.txt';
end;

function TMainForm.SpellOptions: TSpellWordOptions;
begin
  Result.SkipAllCaps := FSkipCapitals;
end;

{ Loads a dictionary by name (en_US ...), chosen in the Spelling window and
  then remembered; when AName is '': the remembered one, else the one for the
  region's language, en_US or the first found (not remembered, so that the
  region still decides next time).  The personal dictionary is added to it. }
function TMainForm.LoadSpeller(const AName: string): Boolean;
var
  Names: TStringList;
  Dict, Err: string;
  NewSpeller: THunspellSpeller;
  W: UnicodeString;
begin
  Result := False;
  if not LoadHunspellLibrary(Err) then
  begin
    MessageDlg('Spelling', Err, mtInformation, [mbOK], 0);
    Exit;
  end;
  Names := TStringList.Create;
  try
    ListDictionaries(Names);
    if Names.Count = 0 then
    begin
      MessageDlg('Spelling', 'No spelling dictionaries were found.  Put a pair of ' +
        'Hunspell files (such as en_US.aff and en_US.dic) in a folder called "dict" ' +
        'next to the program' {$IFNDEF WINDOWS} + ', or install a hunspell dictionary ' +
        'package (such as hunspell-en-us)'{$ENDIF} + '.', mtInformation, [mbOK], 0);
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
        ReportError('The dictionary could not be loaded.', E);
        Exit;
      end;
    end;
    try
      for W in LoadWordList(PersonalDictionaryFile) do
        NewSpeller.AddWord(W);
    except
      on E: Exception do
        ReportError('The personal dictionary could not be read: ' +
          PersonalDictionaryFile, E);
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
  finally
    Names.Free;
  end;
end;

procedure TMainForm.DoSpelling(Sender: TObject);
var
  Names: TStringList;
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
  Names := TStringList.Create;
  try
    ListDictionaries(Names);
    FSpellForm.SetLanguages(Names, FSpellLanguage);
  finally
    Names.Free;
  end;
  FSpellForm.SkipCapitals := FSkipCapitals;
  FreeAndNil(FSpellSession);
  FSpellSession := TSpellSession.Create(FEditor, FSpeller, FSpellSkipped, SpellOptions);
  FSpellSession.Start;
  FSpellForm.Open;
  SpellNext;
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
      Msg := '1 word checked'
    else
      Msg := IntToStr(FSpellSession.WordsChecked) + ' words checked';
    if FSpellSession.WordsChanged = 1 then
      Msg := Msg + ', 1 changed'
    else if FSpellSession.WordsChanged > 1 then
      Msg := Msg + ', ' + IntToStr(FSpellSession.WordsChanged) + ' changed';
    if FSpellSession.WholeDocument then
      FSpellForm.ShowDone('Spelling check complete: ' + Msg + '.')
    else
      FSpellForm.ShowDone('Selection checked: ' + Msg + '.');
  end;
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
          FSpellForm.SetStatus(IntToStr(N) + ' changed');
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
              ReportError('The word could not be saved in the personal dictionary: ' +
                PersonalDictionaryFile, E);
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

procedure TMainForm.EndSpelling;
begin
  FreeAndNil(FSpellSession);
  if (FSpellForm <> nil) and FSpellForm.Visible then
    FSpellForm.Hide;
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
        ReportError('Cannot print', E);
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
          Save.Title := 'Print to File';
          Save.InitialDir := FLastDir;
          Save.Filter := 'PDF file (*.pdf)|*.pdf|PostScript file (*.ps)|*.ps';
          Save.DefaultExt := 'pdf';
          Save.Options := Save.Options + [ofOverwritePrompt];
          if FFileName <> '' then
            Save.FileName := ChangeFileExt(ExtractFileName(FFileName), '.pdf')
          else
            Save.FileName := 'Untitled.pdf';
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
        ExportPdf(FDoc, Temp);
        if Kind = npFile then
          Msg := SavePdfAs(Temp, Choice.FileName, Choice.Format, Choice.PageRanges)
        else
          Msg := PrintPdfFileEx(Temp, Choice.Printer, Choice.Copies, Choice.Options);
      finally
        { The spooler has its own copy once the print command has returned. }
        if FileExists(Temp) and (Pos('opened', Msg) = 0) then
          DeleteFile(Temp);
      end;
      ShowMessage(Msg);
    except
      on E: Exception do
        ReportError('Cannot print', E);
    end;
  finally
    Choice.Options.Free;
  end;
end;

procedure TMainForm.DoSelectAll(Sender: TObject);
begin
  FEditor.SelectAll;
end;

procedure TMainForm.DoBold(Sender: TObject);
begin
  FEditor.ToggleBold;
end;

procedure TMainForm.DoItalic(Sender: TObject);
begin
  FEditor.ToggleItalic;
end;

procedure TMainForm.DoUnderline(Sender: TObject);
begin
  FEditor.ToggleUnderline;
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
  Families := TStringList.Create;
  try
    CollectFontFamilies(Families);
    if not AskFont(Families, Family, Size, FFontPlace) then
      Exit;
  finally
    Families.Free;
  end;
  FLastFamily := Family;
  FLastSize := Size;
  if (Size <> OldSize) and not TryParseFontSize(UTF8Decode(Size), NewSize) then
  begin
    ShowMessage('That is not a size. Use a number of points (14pt) or a percentage (150%).');
    Exit;
  end;
  FEditor.BeginGroup('Font');
  try
    if (Family <> '') and (Family <> OldFamily) then
      FEditor.SetFontFamily(UTF8Decode(Family));
    if Size <> OldSize then
      FEditor.SetFontSize(NewSize);
  finally
    FEditor.EndGroup;
  end;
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
    MessageDlg('Make It Fit', Refusal, mtInformation, [mbOK], 0);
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
        ReportError('Cannot make the document fit', E);
    end;
  finally
    Measurer.Free;
    Provider.Free;
  end;
end;

procedure TMainForm.DoLanguage(Sender: TObject);
var
  S: string;
begin
  S := U8(FEditor.FormattingAtCaret.Language);
  if InputQuery('Language', 'Language tag, for example en-US or he-IL:', S) and
    (Trim(S) <> '') then
    FEditor.SetLanguage(UTF8Decode(Trim(S)));
end;

procedure TMainForm.DoLtr(Sender: TObject);
begin
  FEditor.SetDirection(tdLTR);
end;

procedure TMainForm.DoRtl(Sender: TObject);
begin
  FEditor.SetDirection(tdRTL);
end;

procedure TMainForm.DoNormalize(Sender: TObject);
var
  N: Integer;
begin
  N := FEditor.NormalizeDocument;
  ShowMessage(Format('%d redundant code(s) removed.', [N]));
end;

procedure TMainForm.DoToggleCodes(Sender: TObject);
begin
  FMiShowCodes.Checked := not FMiShowCodes.Checked;
  FCodes.Visible := FMiShowCodes.Checked;
  FSplitter.Visible := FMiShowCodes.Checked;
end;

procedure TMainForm.DoAlignLeft(Sender: TObject);
begin
  FEditor.SetAlignment(paLeft);
end;

procedure TMainForm.DoAlignCenter(Sender: TObject);
begin
  FEditor.SetAlignment(paCenter);
end;

procedure TMainForm.DoAlignRight(Sender: TObject);
begin
  FEditor.SetAlignment(paRight);
end;

procedure TMainForm.DoAlignJustify(Sender: TObject);
begin
  FEditor.SetAlignment(paJustify);
end;

procedure TMainForm.DoIndentMore(Sender: TObject);
begin
  FEditor.ChangeLeftIndent(36);
end;

procedure TMainForm.DoIndentLess(Sender: TObject);
begin
  FEditor.ChangeLeftIndent(-36);
end;

procedure TMainForm.DoBulletList(Sender: TObject);
begin
  FEditor.ToggleList(lsBullet);
end;

procedure TMainForm.DoNumberList(Sender: TObject);
begin
  FEditor.ToggleList(lsNumber);
end;

procedure TMainForm.DoListLevelIn(Sender: TObject);
begin
  FEditor.ChangeListLevel(1);
end;

procedure TMainForm.DoListLevelOut(Sender: TObject);
begin
  FEditor.ChangeListLevel(-1);
end;

procedure TMainForm.DoListStart(Sender: TObject);
var
  S: string;
  N: Integer;
begin
  S := '1';
  if not InputQuery('Start numbering at',
    'Number for this paragraph''s item (the items after it count on from there;' + LineEnding +
    '0 removes a restart):', S) then
    Exit;
  if not TryStrToInt(Trim(S), N) or (N < 0) then
  begin
    ShowMessage('Please enter a whole number, 0 or more.');
    Exit;
  end;
  FEditor.SetListStart(N);
end;

procedure TMainForm.DoListBody(Sender: TObject);
begin
  FEditor.ToggleList(lsBody);
end;

procedure TMainForm.DoListScheme(Sender: TObject);
var
  R: TModalResult;
  Scheme: TNumberScheme;
begin
  R := QuestionDlg('Outline style',
    'How should the numbered items of this list or outline be numbered?' + LineEnding +
    LineEnding +
    'Paragraph:  1.  a.  i.  (1)  (a)  (i)  1)  a)  i)' + LineEnding +
    'Outline:  I.  A.  1.  a.  (1)  (a)  i)  a)  1)' + LineEnding +
    'Legal:  1   1.1   1.1.1   1.1.1.1 ...',
    mtCustom, [mrYes, 'Paragraph', mrNo, 'Outline', mrAll, 'Legal', mrCancel, 'Cancel'], 0);
  case R of
    mrYes: Scheme := nsParagraph;
    mrNo: Scheme := nsOutline;
    mrAll: Scheme := nsLegal;
  else
    Exit;
  end;
  if not FEditor.SetListScheme(Scheme) then
    ShowMessage('Put the cursor in a numbered list or outline first ' +
      '(Lists > Numbered list starts one).');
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
      ReportError('Cannot set the indent', E);
  end;
end;

{ ---- labels, envelopes and graphics ---- }

procedure TMainForm.ApplySheet(const AForm: TSheetForm);
var
  Blank: Boolean;
begin
  Blank := (FDoc.ParagraphCount = 1) and (FDoc.Paragraphs[0].Count = 0);
  FEditor.BeginGroup('Label or envelope form');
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

procedure TMainForm.DoEnvelope(Sender: TObject);
begin
  ApplySheet(Envelope10);
end;

procedure TMainForm.DoLabelsOL100(Sender: TObject);
begin
  ApplySheet(LabelsOL100);
end;

procedure TMainForm.DoLabelsOL25(Sender: TObject);
begin
  ApplySheet(LabelsOL25);
end;

procedure TMainForm.DoLabelsOL125(Sender: TObject);
begin
  ApplySheet(LabelsOL125);
end;

procedure TMainForm.DoLabelsOL125Half(Sender: TObject);
begin
  ApplySheet(LabelsOL125Half);
end;

procedure TMainForm.DoNormalPages(Sender: TObject);
begin
  FDoc.Sheet := NoSheet;
  FEditor.SetPageSetup(DefaultPage, True);
  EditorDocumentChanged(nil);
  UpdateStatus;
end;

procedure TMainForm.DoLabelsCustom(Sender: TObject);
var
  V: array[0..10] of string;
  N: array[0..10] of Double;
  I: Integer;
  Form: TSheetForm;
begin
  V[0] := '8.5';  V[1] := '11';
  V[2] := '4';    V[3] := '1.33';
  V[4] := '2';    V[5] := '7';
  V[6] := '0.15'; V[7] := '0.85';
  V[8] := '4.2';  V[9] := '1.33';
  V[10] := '0.1';
  if not AskFields('Custom label sheet (inches)', ['Sheet width', 'Sheet height',
    'Label width', 'Label height', 'Labels across', 'Labels down',
    'Left margin (sheet edge to first label)', 'Top margin',
    'Horizontal pitch (left edge to next left edge)',
    'Vertical pitch (top edge to next top edge)',
    'Space kept free inside every label'], V) then
    Exit;
  for I := 0 to 10 do
    if not ParseNum(V[I], N[I]) or (N[I] < 0) then
    begin
      ShowMessage('Please enter numbers (with a dot for decimals); none may be negative.');
      Exit;
    end;
  if (N[4] < 1) or (N[5] < 1) or (N[4] * N[5] > 400) then
  begin
    ShowMessage('Labels across and down must be whole numbers of at least 1.');
    Exit;
  end;
  Form := GridSheet('Custom', UTF8Decode(Format('Custom labels %s" x %s"', [V[2], V[3]])),
    N[0] * 72, N[1] * 72, N[2] * 72, N[3] * 72, Round(N[4]), Round(N[5]), N[6] * 72,
    N[7] * 72, N[8] * 72, N[9] * 72, N[10] * 72);
  if not SheetFormValid(Form) then
  begin
    ShowMessage('Those measurements do not fit on the sheet.');
    Exit;
  end;
  ApplySheet(Form);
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

procedure TMainForm.InsertGraphicFile(const APlace: TImagePlacement);
var
  D: TOpenDialog;
begin
  D := TOpenDialog.Create(Self);
  try
    D.InitialDir := FLastDir;
    D.Filter := 'Pictures|*.png;*.jpg;*.jpeg;*.gif;*.bmp|All files|*';
    if RunDialog(D) then
      InsertGraphicFromFile(D.FileName, APlace);
  finally
    D.Free;
  end;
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
      ReportError('Cannot insert ' + AFileName, E);
  end;
end;

function IsPictureFile(const AFileName: string): Boolean;
var
  X: string;
begin
  X := LowerCase(ExtractFileExt(AFileName));
  Result := (X = '.png') or (X = '.jpg') or (X = '.jpeg') or (X = '.gif') or
    (X = '.bmp');
end;

function IsDocumentFile(const AFileName: string): Boolean;
var
  X: string;
begin
  X := LowerCase(ExtractFileExt(AFileName));
  Result := (X = PackageExtension) or (X = OdtExtension) or (X = WpdExtension) or
    (X = DocxExtension) or (X = TextExtension);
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
  Pt: TPoint;
begin
  Doc := '';
  Skipped := '';
  Application.BringToFront;
  Pictures := TStringList.Create;
  try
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
      MessageDlg('OpenWP', 'OpenWP cannot open these files:' + Skipped,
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
  finally
    Pictures.Free;
  end;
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

procedure TMainForm.DoPostNet(Sender: TObject);
var
  Vals: array[0..0] of string;
  Digits: string;
  Png: TBytes;
  W, H: Integer;
  Img: IWpImage;
begin
  Vals[0] := GuessPostalDigits;
  if not AskFields('Insert PostNet barcode',
    ['ZIP, ZIP+4 or ZIP+4 and delivery point (5, 9 or 11 digits):'], Vals) then
    Exit;
  Digits := ExtractPostalDigits(UTF8Decode(Vals[0]));
  if not PostNetDigitsValid(Digits) then
  begin
    ShowMessage('Enter 5, 9 or 11 digits, for example 90210 or 90210-1234.');
    Exit;
  end;
  try
    Png := RenderPostNet(Digits, W, H);
    Img := CreateImage(Png);
    FEditor.BeginGroup('Insert PostNet barcode');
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
      ReportError('Cannot insert the barcode', E);
  end;
end;

procedure TMainForm.DoPostalFont(Sender: TObject);
begin
  FEditor.SetFontFamily(AddressFont);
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
    ShowMessage('Put the caret just after a graphic first.');
    Exit;
  end;
  E := TImageElement(FDoc.Paragraphs[P][EI]);
  W := E.Width;
  Place := E.Placement;
  if not AskGraphic(UTF8Encode(E.Name), W, Place) then
    Exit;
  FEditor.ReplaceCode(P, EI, TImageElement.CreatePlaced(E.Image, W, E.Name, Place));
end;

procedure TMainForm.DoParagraph(Sender: TObject);
var
  St: TFormattingState;
  Vals: array[0..5] of string;
  LeftInd, RightInd, FirstInd, Before, After, Line: Double;
begin
  St := FEditor.ParagraphFormatAtCaret;
  Vals[0] := NumText(St.LeftIndent);
  Vals[1] := NumText(St.RightIndent);
  Vals[2] := NumText(St.FirstLineIndent);
  Vals[3] := NumText(St.SpaceBefore);
  Vals[4] := NumText(St.SpaceAfter);
  Vals[5] := NumText(St.LineSpacing);
  if not AskFields('Paragraph', ['LeftInd indent (points)', 'RightInd indent (points)',
    'FirstInd line indent (points, may be negative)', 'Space before (points)',
    'Space after (points)', 'Line spacing (1 = single)'], Vals) then
    Exit;
  if not (ParseNum(Vals[0], LeftInd) and ParseNum(Vals[1], RightInd) and ParseNum(Vals[2], FirstInd) and
    ParseNum(Vals[3], Before) and ParseNum(Vals[4], After) and ParseNum(Vals[5], Line)) or
    (LeftInd < 0) or (RightInd < 0) or (Before < 0) or (After < 0) or (Line <= 0) then
  begin
    ShowMessage('Please enter numbers (with a dot for decimals); indents and spacing cannot be negative and line spacing must be above zero.');
    Exit;
  end;
  FEditor.BeginGroup('Paragraph format');
  try
    FEditor.SetIndents(LeftInd, RightInd, FirstInd);
    FEditor.SetSpacing(Before, After, Line);
  finally
    FEditor.EndGroup;
  end;
end;

procedure TMainForm.DoTabStops(Sender: TObject);
var
  Vals: array[0..0] of string;
  Tabs: TTabSet;
begin
  Vals[0] := U8(TabSetToText(FEditor.ParagraphFormatAtCaret.TabStops, True));
  if not AskFields('Tab Set', [TabSetHelp], Vals) then
    Exit;
  if not TryParseTabSet(UTF8Decode(Vals[0]), True, Tabs) then
  begin
    ShowMessage(TabSetBadInput);
    Exit;
  end;
  FEditor.SetTabSet(Tabs);
end;

procedure TMainForm.PageSetupDialog(AWholeDocument: Boolean);
var
  St: TFormattingState;
  S: TPageSetup;
  Vals: array[0..5] of string;
  Paper, Orient: string;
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
  St := FEditor.ParagraphFormatAtCaret;
  S := St.PageSetup;
  if S.Width > S.Height then Orient := 'landscape' else Orient := 'portrait';
  Paper := LowerCase(string(UTF8Encode(PageSetupLabel(S))));
  if Pos('letter', Paper) = 1 then Paper := 'letter'
  else if Pos('a4', Paper) = 1 then Paper := 'a4'
  else if Pos('legal', Paper) = 1 then Paper := 'legal'
  else Paper := FPaper;
  Vals[0] := Paper;
  Vals[1] := Orient;
  Vals[2] := MarginText(S.MarginLeft);
  Vals[3] := MarginText(S.MarginRight);
  Vals[4] := MarginText(S.MarginTop);
  Vals[5] := MarginText(S.MarginBottom);
  if not AskFields('Page setup', ['Paper (letter, a4, legal)', 'Orientation (portrait, landscape)',
    'Left margin (inches, or with cm or mm)', 'Right margin', 'Top margin',
    'Bottom margin'], Vals) then
    Exit;
  if not PaperPage(Vals[0], S) then
  begin
    ShowMessage('Paper must be letter, a4 or legal.');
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
    ShowMessage('Orientation must be portrait or landscape.');
    Exit;
  end;
  if not (TryParseLength(UTF8Decode(Vals[2]), ML) and TryParseLength(UTF8Decode(Vals[3]), MR) and
    TryParseLength(UTF8Decode(Vals[4]), MT) and TryParseLength(UTF8Decode(Vals[5]), MB)) then
  begin
    ShowMessage('Please enter each margin in inches (1), or with a unit: 2.5cm, 25mm, 72pt.');
    Exit;
  end;
  S.MarginLeft := ML;
  S.MarginRight := MR;
  S.MarginTop := MT;
  S.MarginBottom := MB;
  if not PageSetupValid(S) then
  begin
    ShowMessage('The margins leave no room for text on that paper.');
    Exit;
  end;
  FEditor.SetPageSetup(S, AWholeDocument);
end;

procedure TMainForm.DoPageSetupAll(Sender: TObject);
begin
  PageSetupDialog(True);
end;

procedure TMainForm.DoPageSetupHere(Sender: TObject);
begin
  PageSetupDialog(False);
end;

procedure TMainForm.DoPageBreak(Sender: TObject);
begin
  FEditor.InsertPageBreak;
end;

procedure TMainForm.DoColumnBreak(Sender: TObject);
begin
  FEditor.InsertColumnBreak;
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
  if not AskFields('Columns', ['Number of columns (1 ends columns)',
    'Space between columns (inches)', 'Balanced: even lengths at the end (yes, no)'], Vals) then
    Exit;
  if not TryStrToInt(Trim(Vals[0]), N) or (N < 1) or (N > MaxColumns) then
  begin
    ShowMessage(Format('Please enter a number of columns from 1 to %d.', [MaxColumns]));
    Exit;
  end;
  if not ParseNum(Vals[1], Gap) or (Gap < 0) then
  begin
    ShowMessage('Please enter the space between columns as a number of inches.');
    Exit;
  end;
  Bal := LowerCase(Trim(Vals[2]));
  if (Bal <> 'yes') and (Bal <> 'no') and (Bal <> 'y') and (Bal <> 'n') then
  begin
    ShowMessage('Please enter yes or no for balanced columns.');
    Exit;
  end;
  ADef := MakeColumnDef(N, Gap * 72, (Bal = 'yes') or (Bal = 'y'));
  Result := True;
end;

procedure TMainForm.DoColumns(Sender: TObject);
var
  D: TColumnDef;
begin
  D := FEditor.ParagraphFormatAtCaret.Columns;
  if AskColumns(D) then
    FEditor.SetColumns(D);
end;

{ ---- tables ---- }

function TMainForm.NeedTable: Boolean;
begin
  Result := FEditor.InTableAtCaret;
  if not Result then
    ShowMessage('Put the caret in a table cell first.');
end;

procedure TMainForm.DoCreateTable(Sender: TObject);
var
  NC, NR: Integer;
  Sides: TCellSides;
begin
  if FEditor.InTableAtCaret then
  begin
    ShowMessage('The caret is in a table already; a table cannot go inside another.');
    Exit;
  end;
  if AskNewTable(NC, NR, Sides) then
    FEditor.InsertTable(NC, NR, Sides);
end;

procedure TMainForm.DoRowBelow(Sender: TObject);
begin
  if NeedTable then
    FEditor.InsertTableRow(True);
end;

procedure TMainForm.DoRowAbove(Sender: TObject);
begin
  if NeedTable then
    FEditor.InsertTableRow(False);
end;

procedure TMainForm.DoDeleteRow(Sender: TObject);
begin
  if NeedTable then
    FEditor.DeleteTableRow;
end;

procedure TMainForm.DoColumnRight(Sender: TObject);
begin
  if NeedTable then
    FEditor.InsertTableColumn(True);
end;

procedure TMainForm.DoColumnLeft(Sender: TObject);
begin
  if NeedTable then
    FEditor.InsertTableColumn(False);
end;

procedure TMainForm.DoDeleteColumn(Sender: TObject);
begin
  if NeedTable then
    FEditor.DeleteTableColumn;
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

procedure TMainForm.DoDeleteTable(Sender: TObject);
begin
  if NeedTable and (MessageDlg('Delete table', 'Delete the whole table and its text?',
    mtConfirmation, [mbYes, mbNo], 0) = mrYes) then
    FEditor.DeleteTable;
end;

procedure TMainForm.ZoomChanged(Sender: TObject);
begin
  UpdateStatus;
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
  Result := 'unknown widgetset';
  {$ENDIF}
end;

{ Bytes as a short text such as "12.4 MB". }
function FormatBytes(ABytes: PtrUInt): string;
begin
  if ABytes >= 1024 * 1024 then
    Result := FormatFloat('0.0', ABytes / (1024 * 1024)) + ' MB'
  else
    Result := FormatFloat('0.0', ABytes / 1024) + ' KB';
end;

procedure TMainForm.DoLicense(Sender: TObject);
begin
  ShowTextWindow(AppName + ' License', LicenseText);
end;

procedure TMainForm.DoPrivacy(Sender: TObject);
begin
  ShowTextWindow(AppName + ' Privacy Policy', PrivacyText);
end;

{ Help > Edit settings file.  The settings in memory are written first, so
  that the file shows them; after a save the file is read back and applied
  (the window's place is left alone: it is written again on closing). }
procedure TMainForm.DoEditSettings(Sender: TObject);
begin
  SaveSettings;
  if not FileExists(FSettings.FileName) then
  begin
    MessageDlg('Settings file', 'The settings file could not be created:' +
      LineEnding + FSettings.FileName, mtError, [mbOK], 0);
    Exit;
  end;
  if not EditSettingsFile(FSettings.FileName) then
    Exit;
  FSettings.Free;
  FSettings := TAppSettings.Create(SettingsFileName);
  LoadSettings;
  FView.Invalidate;
  UpdateStatus;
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
  MessageDlg('About ' + AppName,
    AppName + ' ' + AppVersion + BuildTag + LineEnding +
    AppTagline + LineEnding + LineEnding +
    'Copyright (C) 2026 Mark A Paley' + LineEnding + LineEnding +
    'Inspired by WordPerfect: the formatting instructions are part of the document, ' +
    'and Reveal Codes shows them.' + LineEnding + LineEnding +
    'Built with Free Pascal ' + {$I %FPCVERSION%} + ' for ' + {$I %FPCTARGETCPU%} + '-' +
    {$I %FPCTARGETOS%} + ' and the Lazarus LCL (' + WidgetSetName + ').' +
    LineEnding + LineEnding +
    'Total allocated memory: ' + FormatBytes(Heap.CurrHeapUsed) +
    ' (heap obtained from the system: ' + FormatBytes(Heap.CurrHeapSize) + ')',
    mtInformation, [mbOK], 0);
end;

procedure TMainForm.DoTogglePage(Sender: TObject);
begin
  FMiPage.Checked := not FMiPage.Checked;
  FView.PageMode := FMiPage.Checked;
end;

{ Direct code modification: double-click a code in the Reveal Codes pane. }
const
  HFNames: array[THeaderFooterKind] of string = ('Header A', 'Header B', 'Footer A', 'Footer B');

procedure TMainForm.EditHeaderFooterAt(AParagraph, AElement: Integer);
var
  H: THeaderFooterElement;
  Occ: THFOccurrence;
  NewDoc: TDocument;
begin
  H := THeaderFooterElement(FDoc.Paragraphs[AParagraph][AElement]);
  if H.Occurrence = hoDiscontinue then
  begin
    ShowMessage(HFNames[H.Which] + ' is discontinued here; delete the code to print it again.');
    Exit;
  end;
  Occ := H.Occurrence;
  if EditContent(HFNames[H.Which], ckHeaderFooter, H.Content, Occ, NewDoc) then
    FEditor.ReplaceCode(AParagraph, AElement, THeaderFooterElement.Create(H.Which, Occ, NewDoc));
  if FView.CanFocus then
    FView.SetFocus;
end;

procedure TMainForm.EditFootnoteAt(AParagraph, AElement: Integer);
var
  Occ: THFOccurrence;
  NewDoc: TDocument;
begin
  Occ := hoEveryPage;
  if EditContent('Footnote', ckFootnote,
    TFootnoteElement(FDoc.Paragraphs[AParagraph][AElement]).Content, Occ, NewDoc) then
    FEditor.ReplaceCode(AParagraph, AElement, TFootnoteElement.Create(NewDoc));
  if FView.CanFocus then
    FView.SetFocus;
end;

{ Layout > Header/Footer, as in WordPerfect: pick one of the four, then edit
  the one in force, start a new one here, or discontinue it from here. }
procedure TMainForm.DoHeaderFooter(Sender: TObject);
var
  Items: TStringList;
  Choice: string;
  K, Which: THeaderFooterKind;
  P, E: Integer;
  R: TModalResult;
  Occ: THFOccurrence;
  Src, NewDoc: TDocument;
begin
  Items := TStringList.Create;
  try
    for K := Low(THeaderFooterKind) to High(THeaderFooterKind) do
      Items.Add(HFNames[K]);
    Choice := HFNames[hfHeaderA];
    if not AskChoice('Header/Footer', 'Which header or footer:', Items, Choice) then
      Exit;
    Which := hfHeaderA;
    for K := Low(THeaderFooterKind) to High(THeaderFooterKind) do
      if SameText(Trim(Choice), HFNames[K]) then
        Which := K;
  finally
    Items.Free;
  end;
  if FEditor.FindHeaderFooter(Which, P, E) and
    (THeaderFooterElement(FDoc.Paragraphs[P][E]).Occurrence <> hoDiscontinue) then
    R := QuestionDlg(HFNames[Which], HFNames[Which] + ' is already in the document.  ' +
      'Edit it, start a new one at the cursor, or stop printing it from the cursor on?',
      mtConfirmation, [mrYes, 'Edit', mrNo, 'New here', mrAbort, 'Discontinue here',
      mrCancel, 'Cancel'], 0)
  else
    R := QuestionDlg(HFNames[Which], 'Create ' + HFNames[Which] + ' at the cursor?  It prints ' +
      'from this page on, or from the next page when text comes before it on this page.',
      mtConfirmation, [mrNo, 'Create', mrCancel, 'Cancel'], 0);
  case R of
    mrYes:
      EditHeaderFooterAt(P, E);
    mrNo:
      begin
        Src := NewContentDocument(FDoc.Defaults);
  Src.ShareStyles(FDoc);
        try
          Occ := hoEveryPage;
          if EditContent(HFNames[Which], ckHeaderFooter, Src, Occ, NewDoc) then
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

procedure TMainForm.DoFootnote(Sender: TObject);
var
  Src, NewDoc: TDocument;
  Occ: THFOccurrence;
begin
  Src := NewContentDocument(FDoc.Defaults);
        Src.ShareStyles(FDoc);
  try
    Occ := hoEveryPage;
    if EditContent('Footnote', ckFootnote, Src, Occ, NewDoc) then
      FEditor.InsertFootnote(NewDoc);
  finally
    Src.Free;
  end;
  if FView.CanFocus then
    FView.SetFocus;
end;

procedure TMainForm.DoEditFootnote(Sender: TObject);
var
  P, E: Integer;
begin
  if FEditor.FootnoteNearCaret(P, E) then
    EditFootnoteAt(P, E)
  else
    ShowMessage('There is no footnote in this paragraph.');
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
  LLevel, LStart: Integer;
  LScheme: TNumberScheme;
begin
  E := FDoc.Paragraphs[AParagraph][AElement];
  NewCode := nil;
  case E.Kind of
    ikToggle:
      begin
        T := TToggleElement(E).Toggle;
        if TToggleElement(E).IsOn then S := 'on' else S := 'off';
        if InputQuery('Change code', U8(ToggleName(T)) + ' (on or off):', S) then
        begin
          S := LowerCase(Trim(S));
          if (S = 'on') or (S = 'off') then
            NewCode := TToggleElement.Create(T, S = 'on')
          else
            ShowMessage('Please enter "on" or "off".');
        end;
      end;
    ikFontFamily:
      begin
        S := U8(TFontFamilyElement(E).Family);
        if InputQuery('Change code', 'Font family:', S) and (Trim(S) <> '') then
          NewCode := TFontFamilyElement.Create(UTF8Decode(Trim(S)));
      end;
    ikFontSize:
      begin
        S := U8(FontSizeToStr(TFontSizeElement(E).Size));
        if InputQuery('Change code', 'Size (14pt or 150%):', S) then
        begin
          if TryParseFontSize(UTF8Decode(S), Size) then
            NewCode := TFontSizeElement.Create(Size)
          else
            ShowMessage('That is not a size.');
        end;
      end;
    ikAlignment:
      begin
        S := U8(AlignmentName(TAlignmentElement(E).Align));
        if InputQuery('Change code', 'Alignment (start, left, center, right, justify):', S) then
        begin
          if TryAlignmentFromName(UTF8Decode(LowerCase(Trim(S))), AlignValue) then
            NewCode := TAlignmentElement.Create(AlignValue)
          else
            ShowMessage('Please enter start, left, center, right or justify.');
        end;
      end;
    ikTabSet:
      begin
        S := U8(TabSetToText(TTabSetElement(E).Tabs, True));
        if InputQuery('Change Tab Set', TabSetHelp, S) then
        begin
          if TryParseTabSet(UTF8Decode(S), True, Tabs) then
            NewCode := TTabSetElement.Create(Tabs)
          else
            ShowMessage(TabSetBadInput);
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
      ShowMessage('This table code has nothing to change. Use the Table menu to add or ' +
        'remove rows and columns.');
    ikIndent, ikSpacing, ikPageSetup:
      ShowMessage('Use the Format menu (Paragraph, Page setup) to change this code, ' +
        'or delete it in the Reveal Codes pane.');
    ikLanguage:
      begin
        S := U8(TLanguageElement(E).Tag);
        if InputQuery('Change code', 'Language tag:', S) and (Trim(S) <> '') then
          NewCode := TLanguageElement.Create(UTF8Decode(Trim(S)));
      end;
    ikDirection:
      begin
        S := U8(DirectionName(TDirectionElement(E).Direction));
        if InputQuery('Change code', 'Direction (ltr or rtl):', S) then
        begin
          if TryDirectionFromName(UTF8Decode(LowerCase(Trim(S))), Dir) then
            NewCode := TDirectionElement.Create(Dir)
          else
            ShowMessage('Please enter "ltr" or "rtl".');
        end;
      end;
    ikList:
      begin
        S := U8(ListCodeText(TListElement(E).Style, TListElement(E).Level, TListElement(E).Start,
          TListElement(E).Scheme));
        if InputQuery('Change list code',
          'List: "bullet 1", "number 2", "body 2" (style and level 1 to 9),' + LineEnding +
          '"number 1 legal" (scheme: paragraph, outline or legal),' + LineEnding +
          '"number 1 start 5" (restart at 5) or "none" (end the list):', S) then
        begin
          if TryParseListCode(UTF8Decode(S), LStyle, LLevel, LStart, LScheme) then
            NewCode := TListElement.Create(LStyle, LLevel, LStart, LScheme)
          else
            ShowMessage('Please enter for example "bullet 1", "number 2 outline", ' +
              '"number 1 start 5", "body 2" or "none".');
        end;
      end;
    ikHeaderFooter:
      EditHeaderFooterAt(AParagraph, AElement);
    ikFootnote:
      EditFootnoteAt(AParagraph, AElement);
    ikPageNumber:
      ShowMessage('A page number code has nothing to change. Delete it to remove the number.');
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
            if InputQuery('New Page Number', 'Number this page (and count on from it):', S) then
              if TryStrToInt(Trim(S), PnNum) and (PnNum >= 1) then
                NewCode := TPageNumberingElement.CreateRestart(PnNum)
              else
                ShowMessage('Please enter a whole number of 1 or more.');
          end;
      else
        ShowMessage('This code has nothing to change. Delete it to print the number again.');
      end;
  else
    if E.Kind = ikPageBreak then
      ShowMessage('A page break has nothing to change. Delete it to remove the break.')
    else if E.Kind = ikColumnBreak then
      ShowMessage('A column break has nothing to change. Delete it to remove the break.')
    else
      ShowMessage('This code comes from a newer version and cannot be edited here.');
  end;
  if NewCode <> nil then
    FEditor.ReplaceCode(AParagraph, AElement, NewCode);
end;

end.
