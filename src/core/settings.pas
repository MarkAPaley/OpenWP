unit Settings;

{ The program's remembered settings, kept in an INI file.

  Where the file lives
    * "portable mode": if OpenWP.ini already exists next to the program, that
      file is used (so the program can run from a USB stick).  Run from an
      AppImage, "next to the program" means next to the AppImage file, as
      the program itself is inside the AppImage (see PortableFolder);
    * otherwise the per-user configuration folder, e.g.
      ~/.config/OpenWP/OpenWP.ini or %LOCALAPPDATA%\OpenWP\OpenWP.ini.
  Other files the program keeps (the unpacked built-in fonts) go in
  AppDataFolder: the per-user folder, or in portable mode an OpenWP-data
  folder next to the program (or the AppImage), so that nothing is left on
  the computer.

  Folders remembered in the file are stored with StorablePath: in portable
  mode a folder on the same drive as the program is kept relative to
  PortableFolder (the drive letter or mount point of a USB stick changes
  from computer to computer), with "/" between names. RestoredPath turns
  either form back into a full path.

  The file is plain UTF-8 text and can be edited by hand.  Unknown sections
  and keys are kept when the file is saved.  Reading never fails: a missing
  or damaged value gives the default, and a file that cannot be written is
  reported by Save returning False, never by an exception. }

{$I defines.inc}

interface

uses
  Classes, SysUtils, Types, IniFiles;

const
  SettingsFileBaseName = 'OpenWP.ini';
  PortableDataFolderName = 'OpenWP-data';

  { Section and key names, so the same spelling is used everywhere. }
  SecWindow = 'Window';
  SecView = 'View';
  SecScreenFonts = 'ScreenFonts';
  SecNoteEditor = 'NoteEditor';
  SecFiles = 'Files';
  SecPrint = 'Print';
  SecFind = 'Find';
  SecFontDialog = 'FontDialog';
  SecBackup = 'Backup';
  SecInsert = 'Insert';
  SecSpelling = 'Spelling';
  SecMakeItFit = 'MakeItFit';
  SecShortcut = 'Shortcut';
  SecFonts = 'Fonts';
  SecPage = 'Page';
  SecDocument = 'Document';
  SecInterface = 'Interface';

type
  TAppSettings = class
  private
    FFileName: string;
    FIni: TMemIniFile;

  public
    constructor Create(const AFileName: string);
    function ReadBool(const ASection, AKey: string; ADefault: Boolean): Boolean;
    function ReadInt(const ASection, AKey: string; ADefault: Integer): Integer;
    function ReadString(const ASection, AKey, ADefault: string): string;
    { Writes the file (creating its folder).  False when that is impossible. }
    function Save: Boolean;
    procedure WriteBool(const ASection, AKey: string; AValue: Boolean);
    procedure WriteInt(const ASection, AKey: string; AValue: Integer);
    procedure WriteString(const ASection, AKey, AValue: string);
    destructor Destroy; override;
    property FileName: string read FFileName;
  end;

{ Writes ALines to AFileName (creating its folder) through a temporary file
  that is then renamed, so that a crash or a full disk cannot leave a
  half-written file behind.  False when that is impossible; never raises. }
function WriteTextFileSafely(const AFileName: string; ALines: TStrings): Boolean;

{ The settings file to use: next to the program when one is there, else in
  the per-user configuration folder. }
function SettingsFileName: string;

{ The program's folder, with a trailing separator: where the files that
  come with the program are (inside the AppImage when run from one). }
function ProgramFolder: string;

{ The folder that portable mode uses, with a trailing separator: the folder
  holding the AppImage file when the program runs from one, otherwise the
  program's folder. }
function PortableFolder: string;

{ PortableFolder worked out from the APPIMAGE variable's value (the AppImage
  file, or '' when not run from one) and the program's folder. }
function PortableFolderFor(const AAppImage, AProgramFolder: string): string;

{ The per-user configuration folder, with a trailing separator, whether or
  not the program runs portably (it may not exist yet). }
function UserConfigFolder: string;

{ True when an OpenWP.ini in PortableFolder makes it run portably. }
function IsPortable: Boolean;

{ Where the program keeps its other files, with a trailing separator (it may
  not exist yet): OpenWP-data in PortableFolder in portable mode, else the
  per-user configuration folder. }
function AppDataFolder: string;

{ True when both paths are on the same drive (Windows) or the same mounted
  file system (elsewhere).  False when either cannot be checked. }
function SameVolume(const A, B: string): Boolean;

{ A folder as it is written to the settings file: relative to ABase, with
  "/" between names, when APortable and the folder is on the same volume as
  ABase; otherwise unchanged. }
function StorablePath(const APath, ABase: string; APortable: Boolean): string;

{ A folder read from the settings file as a full path: a relative one is
  taken from ABase. }
function RestoredPath(const AStored, ABase: string): string;

{ Moves and shrinks the window rectangle R so that it is on the desktop:
  at least AMinVisible pixels of its title area remain inside ADesktop, and
  it is no larger than the desktop.  Returns R unchanged when it already
  fits.  Used to recover from a monitor that is no longer connected. }
function FitRectToDesktop(const R, ADesktop: TRect; AMinWidth, AMinHeight: Integer): TRect;

implementation

uses
  OwnedObjects{$IFDEF UNIX}, BaseUnix{$ENDIF};

const
  Visible = 80;   { pixels of the window that must stay reachable }

function AppDataFolder: string;
begin
  if IsPortable then
    Result := PortableFolder + PortableDataFolderName + DirectorySeparator
  else
    Result := UserConfigFolder;
end;

function IsPortable: Boolean;
begin
  Result := FileExists(PortableFolder + SettingsFileBaseName);
end;

function PortableFolder: string;
var
  AppImage: string;
begin
  AppImage := '';
  {$IFDEF UNIX}
  { The AppImage runtime names the AppImage file in APPIMAGE; the program
    itself runs from a temporary, read-only mount. }
  AppImage := GetEnvironmentVariable('APPIMAGE');
  if not FileExists(AppImage) then
    AppImage := '';
  {$ENDIF}
  Result := PortableFolderFor(AppImage, ProgramFolder);
end;

function PortableFolderFor(const AAppImage, AProgramFolder: string): string;
begin
  if AAppImage <> '' then
    Result := IncludeTrailingPathDelimiter(ExtractFilePath(ExpandFileName(AAppImage)))
  else
    Result := AProgramFolder;
end;

function ProgramFolder: string;
begin
  Result := IncludeTrailingPathDelimiter(ExtractFilePath(ExpandFileName(ParamStr(0))));
end;

function ProgramName: string;
begin
  { The same folder name whichever program (the editor or a demo) runs. }
  Result := 'OpenWP';
end;

function SettingsFileName: string;
begin
  if IsPortable then
    Result := PortableFolder + SettingsFileBaseName
  else
    Result := UserConfigFolder + SettingsFileBaseName;
end;

function UserConfigFolder: string;
var
  OldName: TGetAppNameEvent;
begin
  OldName := OnGetApplicationName;
  OnGetApplicationName := @ProgramName;
  try
    Result := IncludeTrailingPathDelimiter(GetAppConfigDir(False));
  finally
    OnGetApplicationName := OldName;
  end;
end;

function SameVolume(const A, B: string): Boolean;
{$IFDEF UNIX}
var
  SA, SB: Stat;
begin
  SA := Default(Stat);
  SB := Default(Stat);
  Result := (A <> '') and (B <> '') and (FpStat(ExpandFileName(A), SA) = 0) and
    (FpStat(ExpandFileName(B), SB) = 0) and (SA.st_dev = SB.st_dev);
end;
{$ELSE}
var
  DA, DB: string;
begin
  DA := ExtractFileDrive(ExpandFileName(A));
  DB := ExtractFileDrive(ExpandFileName(B));
  Result := (A <> '') and (B <> '') and (DA <> '') and SameText(DA, DB);
end;
{$ENDIF}

function FitRectToDesktop(const R, ADesktop: TRect; AMinWidth, AMinHeight: Integer): TRect;
var
  W, H, DW, DH: Integer;
begin
  DW := ADesktop.Right - ADesktop.Left;
  DH := ADesktop.Bottom - ADesktop.Top;
  W := R.Right - R.Left;
  H := R.Bottom - R.Top;
  if W < AMinWidth then W := AMinWidth;
  if H < AMinHeight then H := AMinHeight;
  if W > DW then W := DW;
  if H > DH then H := DH;
  Result.Left := R.Left;
  Result.Top := R.Top;
  { Keep a strip of the window on the desktop: the title bar must stay
    reachable even if the saved position was on a vanished monitor. }
  if Result.Left + W < ADesktop.Left + Visible then
    Result.Left := ADesktop.Left + Visible - W;
  if Result.Left > ADesktop.Right - Visible then
    Result.Left := ADesktop.Right - Visible;
  if Result.Top < ADesktop.Top then
    Result.Top := ADesktop.Top;
  if Result.Top > ADesktop.Bottom - Visible then
    Result.Top := ADesktop.Bottom - Visible;
  Result.Right := Result.Left + W;
  Result.Bottom := Result.Top + H;
end;

function IsAbsolute(const APath: string): Boolean;
begin
  Result := (APath <> '') and ((APath[1] = '/') or (APath[1] = '\') or
    ((Length(APath) >= 2) and (APath[2] = ':')));
end;

function RestoredPath(const AStored, ABase: string): string;
var
  P: string;
begin
  if (AStored = '') or IsAbsolute(AStored) then
    Exit(AStored);
  P := AStored;
  {$IFNDEF UNIX}
  P := StringReplace(P, '/', '\', [rfReplaceAll]);
  {$ENDIF}
  Result := IncludeTrailingPathDelimiter(ExpandFileName(IncludeTrailingPathDelimiter(ABase) + P));
end;

function StorablePath(const APath, ABase: string; APortable: Boolean): string;
var
  Rel: string;
begin
  Result := APath;
  if not APortable or (APath = '') or not SameVolume(APath, ABase) then
    Exit;
  Rel := ExtractRelativePath(IncludeTrailingPathDelimiter(ExpandFileName(ABase)),
    IncludeTrailingPathDelimiter(ExpandFileName(APath)));
  if IsAbsolute(Rel) then
    Exit;                    { no relative form (another drive after all) }
  if Rel = '' then
    Rel := '.' + DirectorySeparator;
  Result := StringReplace(Rel, '\', '/', [rfReplaceAll]);
end;

function WriteTextFileSafely(const AFileName: string; ALines: TStrings): Boolean;
var
  Dir, Temp: string;
begin
  Result := False;
  if AFileName = '' then
    Exit;
  try
    Dir := ExtractFilePath(AFileName);
    if (Dir <> '') and not ForceDirectories(Dir) then
      Exit;
    Temp := AFileName + '.tmp';
    ALines.SaveToFile(Temp);
    if FileExists(AFileName) and not DeleteFile(AFileName) then
    begin
      DeleteFile(Temp);
      Exit;
    end;
    Result := RenameFile(Temp, AFileName);
  except
    Result := False;
  end;
end;

{ ---- TAppSettings ---- }

constructor TAppSettings.Create(const AFileName: string);
var
  Lines: TStringList;
  LinesOwner: specialize TOwned<TStringList>;
begin
  inherited Create;
  FFileName := AFileName;
  { The INI object is given no file name, so that only Save writes the file:
    a TMemIniFile with a name writes itself back when it is freed after any
    change, which would undo an edit made to the file in the meantime
    (Help > Edit settings file) and would skip Save's safe replacement. }
  FIni := TMemIniFile.Create('');
  if not FileExists(AFileName) then
    Exit;
  Lines := LinesOwner.Own(TStringList.Create);
  try
    Lines.LoadFromFile(AFileName);
    FIni.SetStrings(Lines);
  except
    { An unreadable or damaged file: start with the defaults. }
    FIni.Clear;
  end;
end;

function TAppSettings.ReadBool(const ASection, AKey: string; ADefault: Boolean): Boolean;
var
  S: string;
begin
  S := LowerCase(Trim(FIni.ReadString(ASection, AKey, '')));
  if (S = '1') or (S = 'true') or (S = 'yes') then
    Result := True
  else if (S = '0') or (S = 'false') or (S = 'no') then
    Result := False
  else
    Result := ADefault;
end;

function TAppSettings.ReadInt(const ASection, AKey: string; ADefault: Integer): Integer;
begin
  Result := StrToIntDef(Trim(FIni.ReadString(ASection, AKey, '')), ADefault);
end;

function TAppSettings.ReadString(const ASection, AKey, ADefault: string): string;
begin
  Result := FIni.ReadString(ASection, AKey, ADefault);
end;

function TAppSettings.Save: Boolean;
var
  Lines: TStringList;
  LinesOwner: specialize TOwned<TStringList>;
begin
  Result := False;
  if FFileName = '' then
    Exit;
  Lines := LinesOwner.Own(TStringList.Create);
  FIni.GetStrings(Lines);
  Result := WriteTextFileSafely(FFileName, Lines);
end;

procedure TAppSettings.WriteBool(const ASection, AKey: string; AValue: Boolean);
begin
  if AValue then
    FIni.WriteString(ASection, AKey, '1')
  else
    FIni.WriteString(ASection, AKey, '0');
end;

procedure TAppSettings.WriteInt(const ASection, AKey: string; AValue: Integer);
begin
  FIni.WriteString(ASection, AKey, IntToStr(AValue));
end;

procedure TAppSettings.WriteString(const ASection, AKey, AValue: string);
begin
  FIni.WriteString(ASection, AKey, AValue);
end;

destructor TAppSettings.Destroy;
begin
  FIni.Free;
  inherited Destroy;
end;

end.
