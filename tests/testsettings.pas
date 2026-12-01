unit TestSettings;

{ Tests for the settings file and the printer list parsing. }

{$I defines.inc}

interface

uses
  SysUtils, Classes, Types, fpcunit, testregistry, Settings, Printing, SystemPaper, SystemLocale, DocumentInfo;

type
  TSettingsTests = class(TTestCase)
  private
    FFile: string;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure MissingFileGivesDefaults;
    procedure ValuesRoundTrip;
    procedure UnicodeAndAwkwardCharactersRoundTrip;
    procedure BadNumbersGiveDefaults;
    procedure BooleanSpellings;
    procedure UnknownKeysAreKept;
    procedure FreeingDoesNotWriteTheFile;
    procedure FolderIsCreated;
    procedure UnwritablePlaceIsNotAnException;
    procedure DamagedFileIsHarmless;
    procedure WindowOnScreenIsUnchanged;
    procedure WindowOnVanishedMonitorComesBack;
    procedure WindowLargerThanDesktopShrinks;
    procedure DefaultFileNameEndsInIni;
    procedure DataFolderIsTheUserFolderWhenNotPortable;
    procedure PortableFolderIsTheProgramFolder;
    procedure PortableFolderIsBesideTheAppImage;
    procedure PortableFoldersOnTheSameDriveAreRelative;
    procedure OtherFoldersStayAbsolute;
    procedure StoredPathsAreRestored;
  end;

  TPrinterListTests = class(TTestCase)
  published
    procedure NamesFromLpstatE;
    procedure NamesFromLpstatA;
    procedure ErrorMessagesAreNotPrinters;
    procedure BrailleQueues;
    procedure DefaultPrinter;
    procedure NoDefaultPrinter;
    procedure WindowsDevice;
    procedure WindowsConnection;
    procedure ListPrintersNeverRaises;
    procedure UnsupportedFormatIsRecognised;
    procedure PostScriptConversionCommands;
  end;

implementation

procedure TSettingsTests.SetUp;
begin
  FFile := IncludeTrailingPathDelimiter(GetTempDir(False)) + 'openwp-settings-test-' +
    IntToStr(GetProcessID) + PathDelim + 'sub' + PathDelim + 'OpenWP.ini';
end;

procedure TSettingsTests.TearDown;
var
  Dir: string;
begin
  DeleteFile(FFile);
  DeleteFile(FFile + '.tmp');
  Dir := ExtractFilePath(FFile);
  RemoveDir(Dir);
  RemoveDir(ExtractFilePath(ExcludeTrailingPathDelimiter(Dir)));
end;

procedure TSettingsTests.MissingFileGivesDefaults;
var
  S: TAppSettings;
begin
  S := TAppSettings.Create(FFile);
  try
    AssertEquals(7, S.ReadInt('A', 'B', 7));
    AssertEquals('x', S.ReadString('A', 'B', 'x'));
    AssertTrue(S.ReadBool('A', 'B', True));
  finally
    S.Free;
  end;
end;

procedure TSettingsTests.ValuesRoundTrip;
var
  S: TAppSettings;
begin
  S := TAppSettings.Create(FFile);
  try
    S.WriteInt(SecWindow, 'Left', -120);
    S.WriteInt(SecWindow, 'Width', 900);
    S.WriteBool(SecView, 'RevealCodes', False);
    S.WriteString(SecPrint, 'Printer', 'Office_Laser');
    AssertTrue(S.Save);
  finally
    S.Free;
  end;
  S := TAppSettings.Create(FFile);
  try
    AssertEquals(-120, S.ReadInt(SecWindow, 'Left', 0));
    AssertEquals(900, S.ReadInt(SecWindow, 'Width', 0));
    AssertFalse(S.ReadBool(SecView, 'RevealCodes', True));
    AssertEquals('Office_Laser', S.ReadString(SecPrint, 'Printer', ''));
  finally
    S.Free;
  end;
end;

procedure TSettingsTests.UnicodeAndAwkwardCharactersRoundTrip;
const
  Path = '/home/user/Dokumente/Größe; Entwürfe = α β/日本語 "quoted"';
var
  S: TAppSettings;
begin
  S := TAppSettings.Create(FFile);
  try
    S.WriteString(SecFiles, 'LastFolder', Path);
    AssertTrue(S.Save);
  finally
    S.Free;
  end;
  S := TAppSettings.Create(FFile);
  try
    AssertEquals(Path, S.ReadString(SecFiles, 'LastFolder', ''));
  finally
    S.Free;
  end;
end;

procedure TSettingsTests.BadNumbersGiveDefaults;
var
  S: TAppSettings;
begin
  S := TAppSettings.Create(FFile);
  try
    S.WriteString('A', 'N', 'twelve');
    S.WriteString('A', 'E', '');
    AssertEquals(5, S.ReadInt('A', 'N', 5));
    AssertEquals(5, S.ReadInt('A', 'E', 5));
  finally
    S.Free;
  end;
end;

procedure TSettingsTests.BooleanSpellings;
var
  S: TAppSettings;
begin
  S := TAppSettings.Create(FFile);
  try
    S.WriteString('A', 'T1', 'True');
    S.WriteString('A', 'T2', 'yes');
    S.WriteString('A', 'F1', 'FALSE');
    S.WriteString('A', 'F2', '0');
    S.WriteString('A', 'X', 'maybe');
    AssertTrue(S.ReadBool('A', 'T1', False));
    AssertTrue(S.ReadBool('A', 'T2', False));
    AssertFalse(S.ReadBool('A', 'F1', True));
    AssertFalse(S.ReadBool('A', 'F2', True));
    AssertTrue(S.ReadBool('A', 'X', True));
    AssertFalse(S.ReadBool('A', 'X', False));
  finally
    S.Free;
  end;
end;

procedure TSettingsTests.UnknownKeysAreKept;
var
  S: TAppSettings;
begin
  S := TAppSettings.Create(FFile);
  try
    S.WriteString('Future', 'Thing', 'kept');
    AssertTrue(S.Save);
  finally
    S.Free;
  end;
  S := TAppSettings.Create(FFile);
  try
    S.WriteInt(SecView, 'ZoomPercent', 150);
    AssertTrue(S.Save);
  finally
    S.Free;
  end;
  S := TAppSettings.Create(FFile);
  try
    AssertEquals('kept', S.ReadString('Future', 'Thing', ''));
    AssertEquals(150, S.ReadInt(SecView, 'ZoomPercent', 0));
  finally
    S.Free;
  end;
end;

{ Help > Edit settings file saves the file while the program's settings
  object holds changes; freeing that object must not write them back. }
procedure TSettingsTests.FreeingDoesNotWriteTheFile;
var
  S: TAppSettings;
  Lines: TStringList;
begin
  S := TAppSettings.Create(FFile);
  try
    S.WriteInt(SecView, 'ZoomPercent', 150);
    AssertTrue(S.Save);
    S.WriteInt(SecView, 'ZoomPercent', 175);
    Lines := TStringList.Create;
    try
      Lines.Add('[View]');
      Lines.Add('ZoomPercent=60');
      AssertTrue(WriteTextFileSafely(FFile, Lines));
    finally
      Lines.Free;
    end;
  finally
    S.Free;
  end;
  S := TAppSettings.Create(FFile);
  try
    AssertEquals(60, S.ReadInt(SecView, 'ZoomPercent', 0));
  finally
    S.Free;
  end;
end;

procedure TSettingsTests.FolderIsCreated;
var
  S: TAppSettings;
begin
  S := TAppSettings.Create(FFile);
  try
    S.WriteInt('A', 'B', 1);
    AssertTrue(S.Save);
    AssertTrue(FileExists(FFile));
    AssertFalse(FileExists(FFile + '.tmp'));
  finally
    S.Free;
  end;
end;

procedure TSettingsTests.UnwritablePlaceIsNotAnException;
var
  S: TAppSettings;
begin
  { A folder cannot be written as a file. }
  S := TAppSettings.Create(GetTempDir(False));
  try
    S.WriteInt('A', 'B', 1);
    AssertFalse(S.Save);
  finally
    S.Free;
  end;
  S := TAppSettings.Create('');
  try
    AssertFalse(S.Save);
  finally
    S.Free;
  end;
end;

procedure TSettingsTests.DamagedFileIsHarmless;
var
  L: TStringList;
  S: TAppSettings;
begin
  ForceDirectories(ExtractFilePath(FFile));
  L := TStringList.Create;
  try
    L.Add('this is not = an ini file');
    L.Add('[Window');
    L.Add('Width=abc');
    L.Add(#1#2#3);
    L.SaveToFile(FFile);
  finally
    L.Free;
  end;
  S := TAppSettings.Create(FFile);
  try
    AssertEquals(640, S.ReadInt(SecWindow, 'Width', 640));
    S.WriteInt(SecWindow, 'Width', 700);
    AssertTrue(S.Save);
  finally
    S.Free;
  end;
  S := TAppSettings.Create(FFile);
  try
    AssertEquals(700, S.ReadInt(SecWindow, 'Width', 0));
  finally
    S.Free;
  end;
end;

procedure TSettingsTests.WindowOnScreenIsUnchanged;
var
  R: TRect;
begin
  R := FitRectToDesktop(Rect(100, 50, 1000, 750), Rect(0, 0, 1920, 1080), 400, 300);
  AssertEquals(100, R.Left);
  AssertEquals(50, R.Top);
  AssertEquals(1000, R.Right);
  AssertEquals(750, R.Bottom);
end;

procedure TSettingsTests.WindowOnVanishedMonitorComesBack;
var
  R: TRect;
begin
  { Saved on a second monitor to the right that is no longer there. }
  R := FitRectToDesktop(Rect(2500, 100, 3400, 800), Rect(0, 0, 1920, 1080), 400, 300);
  AssertTrue('left edge reachable', R.Left <= 1920 - 80);
  AssertEquals(900, R.Right - R.Left);
  AssertEquals(700, R.Bottom - R.Top);
  { Saved on a monitor to the left and above. }
  R := FitRectToDesktop(Rect(-3000, -500, -2100, 200), Rect(0, 0, 1920, 1080), 400, 300);
  AssertTrue('right edge reachable', R.Right >= 80);
  AssertTrue('title bar on screen', R.Top >= 0);
  { A negative position that is still on the desktop (a monitor to the left
    of the main one) is kept. }
  R := FitRectToDesktop(Rect(-1500, 40, -600, 740), Rect(-1920, 0, 1920, 1080), 400, 300);
  AssertEquals(-1500, R.Left);
  AssertEquals(40, R.Top);
end;

procedure TSettingsTests.WindowLargerThanDesktopShrinks;
var
  R: TRect;
begin
  R := FitRectToDesktop(Rect(0, 0, 4000, 3000), Rect(0, 0, 1920, 1080), 400, 300);
  AssertTrue(R.Right - R.Left <= 1920);
  AssertTrue(R.Bottom - R.Top <= 1080);
  AssertTrue(R.Left >= 0);
  AssertTrue(R.Top >= 0);
end;

procedure TSettingsTests.DefaultFileNameEndsInIni;
begin
  AssertEquals(SettingsFileBaseName, ExtractFileName(SettingsFileName));
  AssertTrue(Pos('OpenWP', SettingsFileName) > 0);
end;

procedure TSettingsTests.DataFolderIsTheUserFolderWhenNotPortable;
begin
  { The test runner has no OpenWP.ini next to it. }
  AssertFalse('not portable', IsPortable);
  AssertEquals('ends in a separator', DirectorySeparator,
    AppDataFolder[Length(AppDataFolder)]);
  AssertEquals('the settings file is in it', AppDataFolder + SettingsFileBaseName, SettingsFileName);
end;

procedure TSettingsTests.PortableFolderIsTheProgramFolder;
begin
  AssertEquals('no AppImage', ProgramFolder, PortableFolderFor('', ProgramFolder));
  { The test runner is not run from an AppImage. }
  AssertEquals('this program', ProgramFolder, PortableFolder);
end;

{ Run from an AppImage the program is inside a temporary mount, so portable
  mode looks beside the AppImage file instead. }
procedure TSettingsTests.PortableFolderIsBesideTheAppImage;
var
  Stick: string;
begin
  Stick := IncludeTrailingPathDelimiter(GetTempDir(False)) + 'stick' + PathDelim;
  AssertEquals(Stick, PortableFolderFor(Stick + 'OpenWP-0.19-x86_64.AppImage',
    '/tmp/.mount_OpenWPabc/usr/bin/'));
end;

{ A USB stick's drive letter or mount point changes between computers, so a
  folder on the program's drive is kept relative to the program's folder. }
procedure TSettingsTests.PortableFoldersOnTheSameDriveAreRelative;
var
  Root, Prog, Docs, Deep: string;
begin
  Root := IncludeTrailingPathDelimiter(GetTempDir(False)) + 'openwp-portable-' + IntToStr(GetProcessID);
  Prog := Root + PathDelim + 'OpenWP';
  Docs := Root + PathDelim + 'My Docs';
  Deep := Prog + PathDelim + 'letters';
  ForceDirectories(Prog);
  ForceDirectories(Docs);
  ForceDirectories(Deep);
  try
    AssertEquals('beside the program', '../My Docs/', StorablePath(Docs, Prog, True));
    AssertEquals('inside it', 'letters/', StorablePath(Deep, Prog, True));
    AssertEquals('the program folder itself', './', StorablePath(Prog, Prog, True));
    AssertEquals('back again', IncludeTrailingPathDelimiter(ExpandFileName(Docs)),
      RestoredPath(StorablePath(Docs, Prog, True), Prog));
    AssertEquals('back again, inside', IncludeTrailingPathDelimiter(ExpandFileName(Deep)),
      RestoredPath(StorablePath(Deep, Prog, True), Prog));
    { The stick moved: the same stored text finds the folder in its new place. }
    AssertEquals('when not portable, unchanged', Docs, StorablePath(Docs, Prog, False));
  finally
    RemoveDir(Deep);
    RemoveDir(Docs);
    RemoveDir(Prog);
    RemoveDir(Root);
  end;
end;

procedure TSettingsTests.OtherFoldersStayAbsolute;
var
  Prog: string;
begin
  Prog := ExcludeTrailingPathDelimiter(GetTempDir(False));
  AssertEquals('a folder that is not there', Prog + PathDelim + 'no-such-folder-x',
    StorablePath(Prog + PathDelim + 'no-such-folder-x', Prog, True));
  AssertEquals('nothing', '', StorablePath('', Prog, True));
  {$IFDEF UNIX}
  { /proc is always a file system of its own. }
  AssertFalse('another file system', SameVolume('/proc', Prog));
  AssertEquals('stays absolute', '/proc', StorablePath('/proc', Prog, True));
  {$ENDIF}
end;

procedure TSettingsTests.StoredPathsAreRestored;
var
  Base: string;
begin
  Base := ExcludeTrailingPathDelimiter(GetTempDir(False));
  AssertEquals('empty', '', RestoredPath('', Base));
  {$IFDEF UNIX}
  AssertEquals('absolute, from an older version', '/home/someone/Docs', RestoredPath('/home/someone/Docs', Base));
  {$ELSE}
  AssertEquals('absolute, from an older version', 'E:\Docs', RestoredPath('E:\Docs', Base));
  {$ENDIF}
  AssertEquals('relative', IncludeTrailingPathDelimiter(ExpandFileName(Base + PathDelim + 'a' + PathDelim + 'b')),
    RestoredPath('a/b/', Base));
end;

{ ---- printer list ---- }

procedure TPrinterListTests.NamesFromLpstatE;
var
  L: TStringList;
begin
  L := TStringList.Create;
  try
    ParsePrinterNames('Office_Laser' + LineEnding + 'Cups-PDF' + LineEnding +
      LineEnding + 'Office_Laser' + LineEnding, L);
    AssertEquals(2, L.Count);
    AssertEquals('Office_Laser', L[0]);
    AssertEquals('Cups-PDF', L[1]);
  finally
    L.Free;
  end;
end;

procedure TPrinterListTests.NamesFromLpstatA;
var
  L: TStringList;
begin
  L := TStringList.Create;
  try
    ParsePrinterNames(
      'Office_Laser accepting requests since Mon 01 Jan 2026 10:00:00 AM' + LineEnding +
      'PDF accepting requests since Mon 01 Jan 2026 10:00:00 AM', L);
    AssertEquals(2, L.Count);
    AssertEquals('Office_Laser', L[0]);
    AssertEquals('PDF', L[1]);
  finally
    L.Free;
  end;
end;

procedure TPrinterListTests.ErrorMessagesAreNotPrinters;
var
  L: TStringList;
begin
  L := TStringList.Create;
  try
    ParsePrinterNames('lpstat: No destinations added.', L);
    AssertEquals(0, L.Count);
    ParsePrinterNames('', L);
    AssertEquals(0, L.Count);
  finally
    L.Free;
  end;
end;

procedure TPrinterListTests.BrailleQueues;
var
  L: TStringList;
begin
  L := TStringList.Create;
  try
    ParseBrailleQueues(
      'device for CUPS-BRF-Printer: cups-brf:/' + LineEnding +
      'device for MFC9130CW: implicitclass://MFC9130CW/' + LineEnding +
      'Gerät für Embosser: cups-brf:/' + LineEnding, L);
    AssertEquals(2, L.Count);
    AssertEquals('CUPS-BRF-Printer', L[0]);
    AssertEquals('Embosser', L[1]);
  finally
    L.Free;
  end;
end;

procedure TPrinterListTests.DefaultPrinter;
begin
  AssertEquals('Office_Laser',
    ParseDefaultPrinter('system default destination: Office_Laser' + LineEnding));
end;

procedure TPrinterListTests.NoDefaultPrinter;
begin
  AssertEquals('', ParseDefaultPrinter('no system default destination'));
  AssertEquals('', ParseDefaultPrinter(''));
end;

procedure TPrinterListTests.WindowsDevice;
begin
  AssertEquals('HP LaserJet 400', ParseWindowsDevice('HP LaserJet 400,winspool,Ne01:'));
  AssertEquals('Microsoft Print to PDF', ParseWindowsDevice('Microsoft Print to PDF'));
  AssertEquals('', ParseWindowsDevice(''));
end;

procedure TPrinterListTests.WindowsConnection;
begin
  AssertEquals('\\server\Printer1', WindowsConnectionName(',,server,Printer1'));
end;

procedure TPrinterListTests.ListPrintersNeverRaises;
var
  L: TStringList;
  D: string;
begin
  L := TStringList.Create;
  try
    { The sandbox may have no CUPS at all; the call must still return. }
    ListPrinters(L, D);
    AssertTrue(L.Count >= 0);
  finally
    L.Free;
  end;
end;

procedure TPrinterListTests.UnsupportedFormatIsRecognised;
begin
  AssertTrue(IsUnsupportedFormatMessage('/usr/bin/lp: Unsupported document-format "application/pdf".'));
  AssertFalse(IsUnsupportedFormatMessage('lp: The printer or class does not exist.'));
end;

procedure TPrinterListTests.PostScriptConversionCommands;
var
  J: TPrintJob;
begin
  J := BuildPsConversion('/usr/bin/pdftops', 'in.pdf', 'out.ps');
  AssertEquals('/usr/bin/pdftops', J.Command);
  AssertEquals('match', J.Args[1]);
  AssertEquals('out.ps', J.Args[High(J.Args)]);
  J := BuildPsConversion('/usr/local/bin/pdftocairo', 'in.pdf', 'out.ps');
  AssertEquals('-ps', J.Args[0]);
  J := BuildPsConversion('/usr/bin/gs', 'in.pdf', 'out.ps');
  AssertTrue(Pos('ps2write', J.Args[3]) > 0);
  J := BuildPsConversion('/usr/bin/unknowntool', 'in.pdf', 'out.ps');
  AssertEquals('', J.Command);
end;

{ ---- the computer's paper ---- }

type
  TSystemPaperTests = class(TTestCase)
  published
    procedure LocaleCountryChoosesThePaper;
    procedure LocaleWithoutCountryTellsNothing;
    procedure PaperNames;
  end;

procedure TSystemPaperTests.LocaleCountryChoosesThePaper;
begin
  AssertEquals('us', 'letter', PaperForLocale('en_US.UTF-8'));
  AssertEquals('canada, french', 'letter', PaperForLocale('fr_CA.UTF-8'));
  AssertEquals('mexico', 'letter', PaperForLocale('es_MX'));
  AssertEquals('philippines', 'letter', PaperForLocale('fil_PH'));
  AssertEquals('britain', 'a4', PaperForLocale('en_GB.UTF-8'));
  AssertEquals('germany, modifier', 'a4', PaperForLocale('de_DE@euro'));
  AssertEquals('spain', 'a4', PaperForLocale('es_ES.ISO-8859-1'));
  AssertEquals('india', 'a4', PaperForLocale('en_IN'));
  AssertEquals('lower case country', 'letter', PaperForLocale('en_us.utf8'));
end;

procedure TSystemPaperTests.LocaleWithoutCountryTellsNothing;
begin
  AssertEquals('', PaperForLocale(''));
  AssertEquals('', PaperForLocale('C'));
  AssertEquals('', PaperForLocale('C.UTF-8'));
  AssertEquals('', PaperForLocale('POSIX'));
  AssertEquals('', PaperForLocale('en'));
end;

procedure TSystemPaperTests.PaperNames;
begin
  AssertEquals('a4', KnownPaperName(' A4 '));
  AssertEquals('letter', KnownPaperName('Letter'));
  AssertEquals('legal', KnownPaperName('legal'));
  AssertEquals('', KnownPaperName('a5'));
  AssertEquals('', KnownPaperName(''));
end;

{ ---- the region's language and date ---- }

type
  TSystemLocaleTests = class(TTestCase)
  published
    procedure LanguageTags;
    procedure DictionaryForTheLanguage;
    procedure WeekdayIsDropped;
    procedure DatePatterns;
    procedure DatesInRegionalFormats;
  end;

procedure TSystemLocaleTests.LanguageTags;
begin
  AssertEquals('en-GB', LocaleLanguageTag('en_GB.UTF-8'));
  AssertEquals('sr-RS', LocaleLanguageTag('sr_RS@latin'));
  AssertEquals('de', LocaleLanguageTag('de'));
  AssertEquals('', LocaleLanguageTag('C'));
  AssertEquals('', LocaleLanguageTag('C.UTF-8'));
  AssertEquals('', LocaleLanguageTag('POSIX'));
  AssertEquals('', LocaleLanguageTag(''));
end;

procedure TSystemLocaleTests.DictionaryForTheLanguage;
var
  L: TStringList;
begin
  L := TStringList.Create;
  try
    L.Add('de_AT=/d/de_AT');
    L.Add('de_DE=/d/de_DE');
    L.Add('en_GB=/d/en_GB');
    L.Add('en_US=/d/en_US');
    AssertEquals('exact', 'en_GB', DictionaryForTag('en-GB', L));
    AssertEquals('english falls to en_US', 'en_US', DictionaryForTag('en-AU', L));
    AssertEquals('same language', 'de_AT', DictionaryForTag('de-CH', L));
    AssertEquals('exact german', 'de_DE', DictionaryForTag('de-DE', L));
    AssertEquals('no french', '', DictionaryForTag('fr-FR', L));
    AssertEquals('no tag', '', DictionaryForTag('', L));
  finally
    L.Free;
  end;
end;

procedure TSystemLocaleTests.WeekdayIsDropped;
begin
  AssertEquals('us', 'MMMM d, yyyy', WithoutWeekday('dddd, MMMM d, yyyy'));
  AssertEquals('german', 'd. MMMM yyyy', WithoutWeekday('dddd, d. MMMM yyyy'));
  AssertEquals('french', 'd MMMM yyyy', WithoutWeekday('dddd d MMMM yyyy'));
  AssertEquals('at the end', 'yyyy''년'' M''월'' d''일''',
    WithoutWeekday('yyyy''년'' M''월'' d''일'' dddd'));
  AssertEquals('none', 'dd MMMM yyyy', WithoutWeekday('dd MMMM yyyy'));
  AssertEquals('quoted d kept', 'd ''de'' MMMM ''de'' yyyy',
    WithoutWeekday('dddd, d ''de'' MMMM ''de'' yyyy'));
end;

procedure TSystemLocaleTests.DatePatterns;
begin
  AssertEquals('us', 'mmmm d, yyyy', DatePatternForLocale('en_US.UTF-8'));
  AssertEquals('britain', 'd mmmm yyyy', DatePatternForLocale('en_GB.UTF-8'));
  AssertEquals('germany', 'd. mmmm yyyy', DatePatternForLocale('de_DE.UTF-8'));
  AssertEquals('mexico', 'd "de" mmmm "de" yyyy', DatePatternForLocale('es_MX'));
  AssertEquals('france', 'd mmmm yyyy', DatePatternForLocale('fr_FR.UTF-8'));
  AssertEquals('none', '', DatePatternForLocale('C.UTF-8'));
end;

procedure TSystemLocaleTests.DatesInRegionalFormats;
var
  FS: TFormatSettings;
  D: TDateTime;
begin
  D := EncodeDate(2026, 12, 1);
  { Windows writes its formats with capital letters. }
  AssertEquals('windows style', 'December 1, 2026',
    UTF8Encode(DateText(D, 'MMMM d, yyyy', False)));
  AssertEquals('japanese', '2026年12月1日',
    UTF8Encode(DateText(D, DatePatternForLocale('ja_JP.UTF-8'), False)));
  FS := DefaultFormatSettings;
  FS.LongMonthNames[12] := 'Dezember';
  AssertEquals('region names', '1. Dezember 2026',
    UTF8Encode(DateText(D, DatePatternForLocale('de_DE.UTF-8'), False, FS)));
  FS.LongMonthNames[12] := 'diciembre';
  AssertEquals('spanish', '1 de diciembre de 2026',
    UTF8Encode(DateText(D, DatePatternForLocale('es_ES.UTF-8'), False, FS)));
end;

initialization
  RegisterTests([TSettingsTests, TPrinterListTests, TSystemPaperTests, TSystemLocaleTests]);
end.
