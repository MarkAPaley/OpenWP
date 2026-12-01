unit Settings;

{ The program's remembered settings, kept in an INI file.

  Where the file lives
    * "portable mode": if OpenWP.ini already exists next to the program, that
      file is used (so the program can run from a USB stick);
    * otherwise the per-user configuration folder, e.g.
      ~/.config/OpenWP/OpenWP.ini or %LOCALAPPDATA%\OpenWP\OpenWP.ini.
  Other files the program keeps (the unpacked built-in fonts) go in
  AppDataFolder: the per-user folder, or in portable mode an OpenWP-data
  folder next to the program, so that nothing is left on the computer.

  Folders remembered in the file are stored with StorablePath: in portable
  mode a folder on the same drive as the program is kept relative to the
  program's folder (the drive letter or mount point of a USB stick changes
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
  SecFiles = 'Files';
  SecPrint = 'Print';
  SecFind = 'Find';
  SecFontDialog = 'FontDialog';
  SecBackup = 'Backup';
  SecInsert = 'Insert';
  SecSpelling = 'Spelling';
  SecMakeItFit = 'MakeItFit';
  SecShortcut = 'Shortcut';

type
  TAppSettings = class
  private
    FIni: TMemIniFile;
    FFileName: string;
  public
    constructor Create(const AFileName: string);
    destructor Destroy; override;
    function ReadString(const ASection, AKey, ADefault: string): string;
    function ReadInt(const ASection, AKey: string; ADefault: Integer): Integer;
    function ReadBool(const ASection, AKey: string; ADefault: Boolean): Boolean;
    procedure WriteString(const ASection, AKey, AValue: string);
    procedure WriteInt(const ASection, AKey: string; AValue: Integer);
    procedure WriteBool(const ASection, AKey: string; AValue: Boolean);
    { Writes the file (creating its folder).  False when that is impossible. }
    function Save: Boolean;
    property FileName: string read FFileName;
  end;

{ The settings file to use: next to the program when one is there, else in
  the per-user configuration folder. }
function SettingsFileName: string;

{ The program's folder, with a trailing separator. }
function ProgramFolder: string;

{ The per-user configuration folder, with a trailing separator, whether or
  not the program runs portably (it may not exist yet). }
function UserConfigFolder: string;

{ True when an OpenWP.ini next to the program makes it run portably. }
function IsPortable: Boolean;

{ Where the program keeps its other files, with a trailing separator (it may
  not exist yet): OpenWP-data next to the program in portable mode, else the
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

{$IFDEF UNIX}
uses
  BaseUnix;
{$ENDIF}

const
  Visible = 80;   { pixels of the window that must stay reachable }

function ProgramName: string;
begin
  { The same folder name whichever program (the editor or a demo) runs. }
  Result := 'OpenWP';
end;

function ProgramFolder: string;
begin
  Result := IncludeTrailingPathDelimiter(ExtractFilePath(ExpandFileName(ParamStr(0))));
end;

function IsPortable: Boolean;
begin
  Result := FileExists(ProgramFolder + SettingsFileBaseName);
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

function SettingsFileName: string;
begin
  if IsPortable then
    Result := ProgramFolder + SettingsFileBaseName
  else
    Result := UserConfigFolder + SettingsFileBaseName;
end;

function AppDataFolder: string;
begin
  if IsPortable then
    Result := ProgramFolder + PortableDataFolderName + DirectorySeparator
  else
    Result := UserConfigFolder;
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

function IsAbsolute(const APath: string): Boolean;
begin
  Result := (APath <> '') and ((APath[1] = '/') or (APath[1] = '\') or
    ((Length(APath) >= 2) and (APath[2] = ':')));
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

{ ---- TAppSettings ---- }

constructor TAppSettings.Create(const AFileName: string);
begin
  inherited Create;
  FFileName := AFileName;
  try
    if FileExists(AFileName) then
      FIni := TMemIniFile.Create(AFileName)
    else
      FIni := TMemIniFile.Create('');
  except
    { An unreadable or damaged file: start with the defaults. }
    FIni := TMemIniFile.Create('');
  end;
end;

destructor TAppSettings.Destroy;
begin
  FIni.Free;
  inherited Destroy;
end;

function TAppSettings.ReadString(const ASection, AKey, ADefault: string): string;
begin
  Result := FIni.ReadString(ASection, AKey, ADefault);
end;

function TAppSettings.ReadInt(const ASection, AKey: string; ADefault: Integer): Integer;
begin
  Result := StrToIntDef(Trim(FIni.ReadString(ASection, AKey, '')), ADefault);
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

procedure TAppSettings.WriteString(const ASection, AKey, AValue: string);
begin
  FIni.WriteString(ASection, AKey, AValue);
end;

procedure TAppSettings.WriteInt(const ASection, AKey: string; AValue: Integer);
begin
  FIni.WriteString(ASection, AKey, IntToStr(AValue));
end;

procedure TAppSettings.WriteBool(const ASection, AKey: string; AValue: Boolean);
begin
  if AValue then
    FIni.WriteString(ASection, AKey, '1')
  else
    FIni.WriteString(ASection, AKey, '0');
end;

function TAppSettings.Save: Boolean;
var
  Dir: string;
  Lines: TStringList;
  Temp: string;
begin
  Result := False;
  if FFileName = '' then
    Exit;
  try
    Dir := ExtractFilePath(FFileName);
    if (Dir <> '') and not ForceDirectories(Dir) then
      Exit;
    { Write a temporary file and rename it, so that a crash or a full disk
      cannot leave a half-written settings file behind. }
    Temp := FFileName + '.tmp';
    Lines := TStringList.Create;
    try
      FIni.GetStrings(Lines);
      Lines.SaveToFile(Temp);
    finally
      Lines.Free;
    end;
    if FileExists(FFileName) and not DeleteFile(FFileName) then
    begin
      DeleteFile(Temp);
      Exit;
    end;
    Result := RenameFile(Temp, FFileName);
  except
    Result := False;
  end;
end;

end.
