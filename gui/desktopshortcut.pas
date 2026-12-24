unit DesktopShortcut;

{ The desktop shortcut the program offers to make for itself.

  Linux build: a desktop entry "openwp.desktop" in the applications menu
    folder (~/.local/share/applications) and, when there is a desktop folder,
    a copy on the desktop.  The icon is copied to
    ~/.local/share/icons/hicolor/256x256/apps/openwp.png.  The entry also
    makes .owp files open in OpenWP: it names the type application/x-openwp,
    which ~/.local/share/mime/packages/openwp.xml defines, and the desktop's
    caches are brought up to date (update-mime-database,
    update-desktop-database) where those tools are installed.
  Windows build: "OpenWP.lnk" on the desktop, with its icon copied to
    %LOCALAPPDATA%\OpenWP\OpenWP.ico.  An existing shortcut is looked for
    on the user's desktop and on the one all users share (where the
    installer puts its own when it installs for everyone), and a renamed
    one counts when it starts this program.
  Windows build under Wine: a Windows shortcut would be useless on a Linux
    desktop, so a Linux desktop entry "OpenWP-Wine.desktop" is made instead
    (menu folder and desktop, as for the Linux build).  It starts this copy
    of OpenWP.exe through wine, so it can sit beside the Linux build's own
    shortcut.  Same icon folder as the Linux build.  It does not claim .owp
    files, which would take them from a Linux build of OpenWP.

  Microsoft Store (MSIX) install: no shortcut at all.  The program lives in
    the protected WindowsApps folder, which a shortcut to OpenWP.exe cannot
    start it from; Windows gives a Store app its own Start menu entry, which
    can be pinned instead (see RunningAsStoreApp).

  macOS: none either.  The program is kept in the Applications folder and
    can be put in the Dock.

  The icon is the one built into the program (AppIcon), so no icon file has
  to be shipped.  Nothing here raises: failures come back as a message.

  Also here, as it needs the same knowledge of Windows and Store installs:
  showing a file in the file manager (Help > Open settings folder). }

{$I defines.inc}

interface

type
  TShortcutKind = (skLinux, skWindows, skWine);

{ True when this copy runs as a packaged app (installed from the Microsoft
  Store, or any MSIX package).  Then no shortcut is offered or made. }
function RunningAsStoreApp: Boolean;

{ False where no shortcut is offered or made: a Store install, and macOS. }
function ShortcutsAvailable: Boolean;

{ The program's own file: OpenWP.exe, or the program, or for an AppImage
  the AppImage file (the program itself is inside its temporary mount). }
function ProgramFile: string;

{ Where a file or folder in the user's AppData really is.  A Store app's
  new files in AppData go to its own private folder
  (%LOCALAPPDATA%\Packages\<package family>\LocalCache\...), which only
  the app sees as AppData; Explorer, outside the package, sees the private
  folder.  Returns that private path when it exists, otherwise APath. }
function RealAppDataPath(const APath: string): string;

{ Opens the file manager at the folder that holds AFile, with AFile
  selected where the file manager can do that (Windows Explorer). }
function ShowInFileManager(const AFile: string): Boolean;

{ Which kind of shortcut this copy of the program makes. }
function ShortcutKind: TShortcutKind;

{ True when the program runs under Wine. }
function RunningUnderWine: Boolean;

{ True when a shortcut of this kind exists and the program it starts is still
  there.  A shortcut to a program that has been moved or deleted does not
  count. }
function HaveShortcut: Boolean;

{ Makes (or remakes) the shortcut and copies the icon.  AReport says which
  files were written, or why it failed. }
function MakeShortcut(out AReport: string): Boolean;

{ A file name given on the command line, made usable: under Wine a Linux
  path such as one passed by the desktop entry ("/home/...") is turned into
  its Windows form.  Anything else is returned unchanged. }
function StartupFileName(const AArg: string): string;

implementation

uses
  {$IFDEF UNIX}BaseUnix,{$ENDIF}
  {$IFDEF WINDOWS}OwnedObjects, Windows, ActiveX, ComObj, ShlObj, ShellApi, Settings,{$ENDIF}
  Classes, SysUtils, Process, LCLIntf, DesktopEntry, AppIcon, UIStrings;

const
  AppTitle = 'OpenWP';
  AppGenericName = 'Word Processor';
  AppComment = 'A word processor that shows its codes';
  AppCategories = 'Office;WordProcessor;';
  AppKeywords = 'word processor;WordPerfect;reveal codes;';

function ProgramFile: string;
begin
  {$IFDEF UNIX}
  { Started from an AppImage, ParamStr(0) is inside its temporary mount,
    which is gone once the program ends; the AppImage runtime names the
    AppImage file itself in APPIMAGE. }
  Result := GetEnvironmentVariable('APPIMAGE');
  if (Result <> '') and FileExists(Result) then
    Exit;
  {$ENDIF}
  Result := ExpandFileName(ParamStr(0));
end;

{ Like ForceDirectories, which fails under Wine when the root of drive Z:
  itself cannot be examined, although the folders below it can. }
function MakeFolder(const ADir: string): Boolean;
var
  Dir, Parent: string;
begin
  if (ADir = '') or DirectoryExists(ADir) then
    Exit(True);
  Dir := ExcludeTrailingPathDelimiter(ADir);
  Parent := ExtractFileDir(Dir);
  if (Parent = '') or (Parent = Dir) then
    Exit(True);                     { a drive or the root: taken as there }
  if not MakeFolder(Parent) then
    Exit(False);
  Result := CreateDir(Dir) or DirectoryExists(Dir);
end;

function WriteBytes(const AFileName: string; const ABytes: TBytes; out AError: string): Boolean;
var
  F: TFileStream;
begin
  AError := '';
  try
    if not MakeFolder(ExtractFileDir(AFileName)) then
      raise Exception.Create(rsCannotCreateFolder);
    F := TFileStream.Create(AFileName, fmCreate);
    try
      if Length(ABytes) > 0 then
        F.WriteBuffer(ABytes[0], Length(ABytes));
    finally
      F.Free;
    end;
    Result := True;
  except
    on E: Exception do
    begin
      AError := AFileName + ': ' + E.Message;
      Result := False;
    end;
  end;
end;

function WriteText(const AFileName, AText: string; out AError: string): Boolean;
var
  B: TBytes;
begin
  B := nil;
  SetLength(B, Length(AText));
  if AText <> '' then
    Move(AText[1], B[0], Length(AText));
  Result := WriteBytes(AFileName, B, AError);
end;

function ReadText(const AFileName: string): string;
var
  F: TFileStream;
begin
  Result := '';
  try
    F := TFileStream.Create(AFileName, fmOpenRead or fmShareDenyNone);
    try
      SetLength(Result, F.Size);
      if Result <> '' then
        F.ReadBuffer(Result[1], Length(Result));
    finally
      F.Free;
    end;
  except
    Result := '';
  end;
end;

{ ---- Wine ---- }

{$IFDEF WINDOWS}
type
  TWineUnixName = function(ADos: PWideChar): PAnsiChar; cdecl;
  TWineDosName = function(AUnix: PAnsiChar): PWideChar; cdecl;

var
  WineChecked: Boolean = False;
  WineFound: Boolean = False;
  WineUnixName: TWineUnixName = nil;
  WineDosName: TWineDosName = nil;
  ZIsRoot: Integer = -1;    { -1 unknown, 0 no, 1 yes }

procedure CheckWine;
var
  K: HMODULE;
begin
  if WineChecked then
    Exit;
  WineChecked := True;
  K := GetModuleHandle('ntdll.dll');
  if (K = 0) or (GetProcAddress(K, 'wine_get_version') = nil) then
    Exit;
  K := GetModuleHandle('kernel32.dll');
  Pointer(WineUnixName) := GetProcAddress(K, 'wine_get_unix_file_name');
  Pointer(WineDosName) := GetProcAddress(K, 'wine_get_dos_file_name');
  WineFound := Assigned(WineUnixName) and Assigned(WineDosName);
end;

{ Windows name of a Linux path; '' when Wine cannot map it. }
function DosName(const AUnix: string): string;
var
  W: PWideChar;
begin
  Result := '';
  CheckWine;
  if not WineFound or (AUnix = '') then
    Exit;
  W := WineDosName(PAnsiChar(AUnix));
  if W = nil then
    Exit;
  Result := UTF8Encode(UnicodeString(W));
  HeapFree(GetProcessHeap, 0, W);
end;

{ Wine reaches the Linux root through the prefix's dosdevices/z: link, so
  its Linux names look like "~/.wine/dosdevices/z:/home/...".  When Z: is
  the root (Wine's default) the plain Linux name is used instead, which is
  what a desktop entry should hold. }
function PlainUnixPath(const AUnix: string): string;
const
  Link = '/dosdevices/z:';
var
  P: Integer;
begin
  Result := AUnix;
  if ZIsRoot < 0 then
    if SameText(DosName('/'), 'Z:\') then
      ZIsRoot := 1
    else
      ZIsRoot := 0;
  if ZIsRoot = 0 then
    Exit;
  P := Pos(Link, LowerCase(AUnix));
  if P = 0 then
    Exit;
  Result := Copy(AUnix, P + Length(Link), MaxInt);
  if Result = '' then
    Result := '/';
end;

{ Linux name of a Windows path; '' when Wine cannot map it. }
function UnixName(const ADos: string): string;
var
  P: PAnsiChar;
begin
  Result := '';
  CheckWine;
  if not WineFound or (ADos = '') then
    Exit;
  P := WineUnixName(PWideChar(UTF8Decode(ADos)));
  if P = nil then
    Exit;
  Result := PlainUnixPath(string(P));
  HeapFree(GetProcessHeap, 0, P);
end;

{ The Linux path in one of the variables Wine sets, such as WINEHOMEDIR:
  an NT path, "\??\Z:\home\me" or "\??\unix\home\me". }
function WineVariablePath(const AName: string): string;
var
  S: string;
begin
  S := GetEnvironmentVariable(AName);
  if Copy(S, 1, 4) = '\??\' then
    Delete(S, 1, 4);
  if SameText(Copy(S, 1, 5), 'unix\') or SameText(Copy(S, 1, 5), 'unix/') then
    Result := StringReplace(Copy(S, 5, MaxInt), '\', '/', [rfReplaceAll])
  else
    Result := UnixName(S);
end;
{$ENDIF}

{$IFDEF WINDOWS}
type
  { kernel32 GetCurrentPackageFullName (Windows 8 and later). }
  TGetCurrentPackageFullName = function(var ALength: UINT32;
    AName: PWideChar): LONG; stdcall;

{ This app's package family name, or '' when it is not packaged. }
function PackageFamilyName: string;
var
  GetName: TGetCurrentPackageFullName;   { same signature }
  Len: UINT32;
  Buf: UnicodeString;
begin
  Result := '';
  Pointer(GetName) := GetProcAddress(GetModuleHandle('kernel32.dll'),
    'GetCurrentPackageFamilyName');
  if not Assigned(GetName) then
    Exit;
  Len := 0;
  GetName(Len, nil);
  if Len = 0 then
    Exit;
  SetLength(Buf, Len);
  if GetName(Len, PWideChar(Buf)) = ERROR_SUCCESS then
    Result := UTF8Encode(UnicodeString(PWideChar(Buf)));
end;
{$ENDIF}

function RunningAsStoreApp: Boolean;
{$IFDEF WINDOWS}
const
  APPMODEL_ERROR_NO_PACKAGE = 15700;
var
  GetName: TGetCurrentPackageFullName;
  Len: UINT32;
begin
  { Asked with no buffer: a packaged process gets ERROR_INSUFFICIENT_BUFFER
    and the length, any other APPMODEL_ERROR_NO_PACKAGE.  Windows 7 has no
    such function, and nothing there is packaged. }
  Pointer(GetName) := GetProcAddress(GetModuleHandle('kernel32.dll'),
    'GetCurrentPackageFullName');
  if not Assigned(GetName) then
    Exit(False);
  Len := 0;
  Result := GetName(Len, nil) <> APPMODEL_ERROR_NO_PACKAGE;
end;
{$ELSE}
begin
  Result := False;
end;
{$ENDIF}

function RealAppDataPath(const APath: string): string;
{$IFDEF WINDOWS}
const
  Kinds: array[0..1] of record Env, Sub: string; end = (
    (Env: 'LOCALAPPDATA'; Sub: 'Local'), (Env: 'APPDATA'; Sub: 'Roaming'));
var
  Family, Root, Priv: string;
  I: Integer;
begin
  Result := APath;
  Family := PackageFamilyName;
  if Family = '' then
    Exit;
  for I := Low(Kinds) to High(Kinds) do
  begin
    Root := IncludeTrailingPathDelimiter(GetEnvironmentVariable(Kinds[I].Env));
    if (Length(Root) > 1) and SameFileName(Copy(APath, 1, Length(Root)), Root) then
    begin
      Priv := IncludeTrailingPathDelimiter(GetEnvironmentVariable('LOCALAPPDATA')) +
        'Packages\' + Family + '\LocalCache\' + Kinds[I].Sub + '\' +
        Copy(APath, Length(Root) + 1, MaxInt);
      if FileExists(Priv) or DirectoryExists(Priv) then
        Result := Priv;
      Exit;
    end;
  end;
end;
{$ELSE}
begin
  Result := APath;
end;
{$ENDIF}

function ShowInFileManager(const AFile: string): Boolean;
{$IFDEF WINDOWS}
var
  F: string;
{$ENDIF}
begin
  {$IFDEF WINDOWS}
  { Wine's Explorer ignores /select; it opens the folder the plain way. }
  if not RunningUnderWine then
  begin
    F := RealAppDataPath(AFile);
    if FileExists(F) then
      Exit(ShellExecuteW(0, 'open', 'explorer.exe',
        PWideChar(UTF8Decode('/select,"' + F + '"')), nil, SW_SHOWNORMAL) > 32);
    Exit(OpenDocument(ExtractFileDir(F)));
  end;
  {$ENDIF}
  Result := OpenDocument(ExtractFileDir(AFile));
end;

function RunningUnderWine: Boolean;
begin
  {$IFDEF WINDOWS}
  CheckWine;
  Result := WineFound;
  {$ELSE}
  Result := False;
  {$ENDIF}
end;

function ShortcutsAvailable: Boolean;
begin
  {$IFDEF DARWIN}
  Result := False;
  {$ELSE}
  Result := not RunningAsStoreApp;
  {$ENDIF}
end;

function ShortcutKind: TShortcutKind;
begin
  {$IFDEF WINDOWS}
  if RunningUnderWine then
    Result := skWine
  else
    Result := skWindows;
  {$ELSE}
  Result := skLinux;
  {$ENDIF}
end;

function StartupFileName(const AArg: string): string;
{$IFDEF WINDOWS}
var
  D: string;
{$ENDIF}
begin
  Result := AArg;
  {$IFDEF WINDOWS}
  if (AArg <> '') and (AArg[1] = '/') and RunningUnderWine then
  begin
    D := DosName(AArg);
    if D <> '' then
      Result := D;
  end;
  {$ENDIF}
end;

{ ---- Linux desktop entries (Linux build, and Windows build under Wine) ---- }

{ The file name, on this system, of a Linux path. }
function LocalName(const AUnix: string): string;
begin
  {$IFDEF WINDOWS}
  Result := DosName(AUnix);
  {$ELSE}
  Result := AUnix;
  {$ENDIF}
end;

function UnixHome: string;
begin
  {$IFDEF WINDOWS}
  Result := WineVariablePath('WINEHOMEDIR');
  {$ELSE}
  Result := GetEnvironmentVariable('HOME');
  {$ENDIF}
  Result := ExcludeTrailingPathDelimiter(Result);
end;

function XdgFolder(const AVariable, ADefault: string): string;
begin
  Result := GetEnvironmentVariable(AVariable);
  if (Result = '') or (Result[1] <> '/') then
    Result := UnixHome + ADefault;
  while (Length(Result) > 1) and (Result[Length(Result)] = '/') do
    Delete(Result, Length(Result), 1);
end;

function EntryFileName: string;
begin
  if ShortcutKind = skWine then
    Result := 'OpenWP-Wine.desktop'
  else
    Result := 'openwp.desktop';
end;

function MenuFolder: string;
begin
  Result := XdgFolder('XDG_DATA_HOME', '/.local/share') + '/applications';
end;

function DataHome: string;
begin
  Result := XdgFolder('XDG_DATA_HOME', '/.local/share');
end;

function MimePackagePath: string;
begin
  Result := DataHome + '/mime/packages/' + OwpMimeFileName;
end;

function IconPath: string;
begin
  Result := XdgFolder('XDG_DATA_HOME', '/.local/share') + '/icons/hicolor/256x256/apps/openwp.png';
end;

{ The desktop folder, or '' when there is none. }
function DesktopFolder: string;
begin
  Result := XdgDesktopFolder(
    ReadText(LocalName(XdgFolder('XDG_CONFIG_HOME', '/.config') + '/user-dirs.dirs')),
    UnixHome);
  if (Result <> '') and not DirectoryExists(LocalName(Result)) then
    Result := '';
end;

{ This program's Linux path. }
function UnixProgram: string;
begin
  {$IFDEF WINDOWS}
  Result := UnixName(ProgramFile);
  {$ELSE}
  Result := ProgramFile;
  {$ENDIF}
end;

{ True when the entry exists and its program is still there. }
function EntryIsGood(const AUnixFile: string): Boolean;
var
  Local, Prog: string;
begin
  Local := LocalName(AUnixFile);
  if (Local = '') or not FileExists(Local) then
    Exit(False);
  Prog := EntryProgram(ReadText(Local));
  { A bare name such as "openwp" is looked up on the PATH: trust it. }
  Result := (Prog = '') or (Prog[1] <> '/') or FileExists(LocalName(Prog));
end;

function HaveDesktopEntry: Boolean;
var
  Dirs: TStringArray;
  D, Desk: string;
begin
  if UnixHome = '' then
    Exit(False);
  {$IFDEF WINDOWS}
  { Under Wine nothing installs the program for the desktop, and several
    copies (32- and 64-bit, a build folder, an installed one) may share one
    entry name: only an entry on the desktop that starts this very program
    counts, so that it is offered when the desktop has none, or one for
    another copy. }
  if ShortcutKind = skWine then
  begin
    Desk := DesktopFolder;
    if Desk = '' then
      Exit(EntryIsGood(MenuFolder + '/' + EntryFileName));
    Desk := Desk + '/' + EntryFileName;
    Result := EntryIsGood(Desk) and
      (EntryProgram(ReadText(LocalName(Desk))) = UnixProgram);
    Exit;
  end;
  {$ENDIF}
  if EntryIsGood(MenuFolder + '/' + EntryFileName) then
    Exit(True);
  { installed for every user, e.g. by a package }
  D := GetEnvironmentVariable('XDG_DATA_DIRS');
  if D = '' then
    D := '/usr/local/share:/usr/share';
  Dirs := D.Split([':']);
  for D in Dirs do
    if (D <> '') and (D[1] = '/') and
      EntryIsGood(ExcludeTrailingPathDelimiter(D) + '/applications/' + EntryFileName) then
      Exit(True);
  Desk := DesktopFolder;
  Result := (Desk <> '') and EntryIsGood(Desk + '/' + EntryFileName);
end;

{ Runs a Linux program and waits; failures are ignored. }
procedure RunUnix(const AProgram: string; const AArgs: array of string);
{$IFDEF WINDOWS}
var
  P: TProcess;
  POwner: specialize TOwned<TProcess>;
  Exe, A: string;
begin
  { Wine starts a Linux program given by its Windows name.  Its output must
    not be piped: Wine then never sees the pipe close. }
  Exe := LocalName(AProgram);
  if (Exe = '') or not FileExists(Exe) then
    Exit;
  P := POwner.Own(TProcess.Create(nil));
  P.Executable := Exe;
  for A in AArgs do
    P.Parameters.Add(A);
  P.Options := [poWaitOnExit, poNoConsole];
  try
    P.Execute;
  except
    { not run: the shortcut still works from the menu }
  end;
end;
{$ELSE}
var
  O: string;
begin
  if FileExists(AProgram) then
    RunCommand(AProgram, AArgs, O, [poNoConsole]);
end;
{$ENDIF}

{ Finds a Linux program in the usual places. }
function UnixTool(const AName: string): string;
const
  Places: array[0..2] of string = ('/usr/bin/', '/bin/', '/usr/local/bin/');
var
  D: string;
begin
  for D in Places do
    if FileExists(LocalName(D + AName)) then
      Exit(D + AName);
  Result := '';
end;

{ Desktops run a desktop entry from the desktop folder only when it is
  executable, and GNOME also wants it marked as trusted. }
procedure MakeLaunchable(const AUnixFile: string);
var
  Tool: string;
begin
  {$IFDEF UNIX}
  FpChmod(AUnixFile, &755);
  {$ELSE}
  Tool := UnixTool('chmod');
  if Tool <> '' then
    RunUnix(Tool, ['755', AUnixFile]);
  {$ENDIF}
  Tool := UnixTool('gio');
  if Tool <> '' then
    RunUnix(Tool, ['set', AUnixFile, 'metadata::trusted', 'true']);
end;

function EntryInfo(const AUnixProgram, AIcon: string): TDesktopEntryInfo;
var
  Prefix, Loader: string;
begin
  Result := Default(TDesktopEntryInfo);
  Result.GenericName := AppGenericName;
  Result.Comment := AppComment;
  Result.Icon := AIcon;
  Result.Categories := AppCategories;
  Result.Keywords := AppKeywords;
  Result.WorkDir := ExtractFileDir(AUnixProgram);
  Result.ProgramFile := AUnixProgram;
  if ShortcutKind = skWine then
  begin
    Result.Name := AppTitle + ' (Wine)';
    Result.GenericName := AppGenericName + ' (Windows build, via Wine)';
    Prefix := '';
    Loader := '';
    {$IFDEF WINDOWS}
    Prefix := WineVariablePath('WINECONFIGDIR');
    Loader := WineVariablePath('WINELOADER');
    {$ENDIF}
    if Loader = '' then
      Loader := 'wine';
    Result.TryExec := Loader;
    Result.Exec := ExecArg(Loader) + ' ' + ExecArg(AUnixProgram) + ' %f';
    if Prefix <> '' then
      Result.Exec := 'env ' + ExecArg('WINEPREFIX=' + Prefix) + ' ' + Result.Exec;
    Result.WMClass := LowerCase(ExtractFileName(AUnixProgram));
    Result.Keywords := Result.Keywords + 'wine;';
  end
  else
  begin
    Result.Name := AppTitle;
    Result.TryExec := AUnixProgram;
    Result.Exec := ExecArg(AUnixProgram) + ' %f';
    Result.MimeTypes := OwpMimeType + ';';
  end;
end;

function MakeDesktopEntry(out AReport: string): Boolean;
var
  Prog, Icon, Text, Err, Menu, Desk: string;
  Written: string;
  Png: TBytes;
begin
  Result := False;
  AReport := '';
  if UnixHome = '' then
  begin
    AReport := rsShortcutNoHome;
    Exit;
  end;
  Prog := UnixProgram;
  if Prog = '' then
  begin
    AReport := rsShortcutNoProgram;
    Exit;
  end;
  Written := '';
  Icon := IconPath;
  Png := PngIconBytes;
  if (Length(Png) > 0) and WriteBytes(LocalName(Icon), Png, Err) then
    Written := Written + LineEnding + '  ' + Icon
  else
    Icon := '';                       { the shortcut then has no picture }
  Text := BuildDesktopEntry(EntryInfo(Prog, Icon));

  Menu := MenuFolder + '/' + EntryFileName;
  if not WriteText(LocalName(Menu), Text, Err) then
  begin
    AReport := rsShortcutNotWritten + LineEnding + Err;
    Exit;
  end;
  MakeLaunchable(Menu);
  Written := LineEnding + '  ' + Menu + Written;

  Desk := DesktopFolder;
  if Desk <> '' then
  begin
    Desk := Desk + '/' + EntryFileName;
    if WriteText(LocalName(Desk), Text, Err) then
    begin
      MakeLaunchable(Desk);
      Written := LineEnding + '  ' + Desk + Written;
    end;
  end;
  { .owp files open in OpenWP (Linux build only, see above).  The desktop
    entry works without this, so a failure is only left out of the report. }
  if ShortcutKind = skLinux then
  begin
    if WriteText(LocalName(MimePackagePath), OwpMimeTypeXml, Err) then
    begin
      Written := Written + LineEnding + '  ' + MimePackagePath;
      if UnixTool('update-mime-database') <> '' then
        RunUnix(UnixTool('update-mime-database'), [DataHome + '/mime']);
    end;
    if UnixTool('update-desktop-database') <> '' then
      RunUnix(UnixTool('update-desktop-database'), [MenuFolder]);
  end;
  AReport := rsShortcutWritten + Written;
  Result := True;
end;

{ ---- Windows shortcut ---- }

{$IFDEF WINDOWS}
{ A shell folder (CSIDL_...), or '' when there is none. }
function ShellFolder(ACsidl: Integer): string;
var
  Buf: array[0..MAX_PATH] of WideChar;
begin
  Buf[0] := #0;
  if SHGetSpecialFolderPathW(0, @Buf[0], ACsidl, False) then
    Result := UTF8Encode(UnicodeString(PWideChar(@Buf[0])))
  else
    Result := '';
end;

function WindowsDesktop: string;
begin
  Result := ShellFolder(CSIDL_DESKTOPDIRECTORY);
end;

function LinkFileName: string;
begin
  Result := WindowsDesktop;
  if Result <> '' then
    Result := IncludeTrailingPathDelimiter(Result) + AppTitle + '.lnk';
end;

{ The program a shortcut starts, or '' when the shortcut cannot be read.
  COM must be initialised. }
function LinkTarget(const ALnk: string): string;
var
  Obj: IUnknown;
  Buf: array[0..MAX_PATH] of WideChar;
begin
  Result := '';
  try
    Obj := CreateComObject(CLSID_ShellLink);
    Buf[0] := #0;
    if Succeeded((Obj as IPersistFile).Load(PWideChar(UTF8Decode(ALnk)), STGM_READ)) and
      Succeeded((Obj as IShellLinkW).GetPath(@Buf[0], MAX_PATH, nil, 0)) then
      Result := UTF8Encode(UnicodeString(PWideChar(@Buf[0])));
  except
    Result := '';
  end;
end;

{ Looks on the user's own desktop and on the desktop every user shares,
  where the installer puts its shortcut when it installs for all users.
  OpenWP.lnk counts unless it plainly points at a program that is gone
  (anything unreadable is given the benefit of the doubt); a shortcut of
  any other name counts when it starts this very program. }
function HaveWindowsShortcut: Boolean;
var
  Desks: array[0..1] of string;
  D, Lnk, Target, Me: string;
  SR: TSearchRec;
  Inited: Boolean;
begin
  Result := False;
  Desks[0] := WindowsDesktop;
  Desks[1] := ShellFolder(CSIDL_COMMON_DESKTOPDIRECTORY);
  Me := ProgramFile;
  Inited := Succeeded(CoInitialize(nil));
  try
    for D in Desks do
    begin
      if D = '' then
        Continue;
      Lnk := IncludeTrailingPathDelimiter(D) + AppTitle + '.lnk';
      if FileExists(Lnk) then
      begin
        Target := LinkTarget(Lnk);
        if (Target = '') or FileExists(Target) then
          Exit(True);
      end;
      if FindFirst(IncludeTrailingPathDelimiter(D) + '*.lnk', faAnyFile, SR) = 0 then
        try
          repeat
            if SameFileName(LinkTarget(IncludeTrailingPathDelimiter(D) + SR.Name), Me) then
              Exit(True);
          until FindNext(SR) <> 0;
        finally
          FindClose(SR);
        end;
    end;
  finally
    if Inited then
      CoUninitialize;
  end;
end;

function MakeWindowsShortcut(out AReport: string): Boolean;
var
  Lnk, Ico, Err, Written: string;
  Obj: IUnknown;
  Link: IShellLinkW;
  Inited: Boolean;
begin
  Result := False;
  Lnk := LinkFileName;
  if Lnk = '' then
  begin
    AReport := rsShortcutNoDesktop;
    Exit;
  end;
  Written := '';
  Ico := UserConfigFolder + AppTitle + '.ico';
  if WriteBytes(Ico, IconFileBytes, Err) then
    Written := LineEnding + '  ' + Ico
  else
    Ico := '';                       { use the icon inside the program }
  Inited := Succeeded(CoInitialize(nil));
  try
    try
      Obj := CreateComObject(CLSID_ShellLink);
      Link := Obj as IShellLinkW;
      Link.SetPath(PWideChar(UTF8Decode(ProgramFile)));
      Link.SetWorkingDirectory(PWideChar(UTF8Decode(ExtractFileDir(ProgramFile))));
      Link.SetDescription(PWideChar(UnicodeString(AppComment)));
      if Ico <> '' then
        Link.SetIconLocation(PWideChar(UTF8Decode(Ico)), 0)
      else
        Link.SetIconLocation(PWideChar(UTF8Decode(ProgramFile)), 0);
      if Succeeded((Obj as IPersistFile).Save(PWideChar(UTF8Decode(Lnk)), True)) then
      begin
        AReport := rsShortcutWritten + LineEnding + '  ' + Lnk + Written;
        Result := True;
      end
      else
        AReport := rsShortcutNotSaved + LineEnding + Lnk;
    except
      on E: Exception do
        AReport := Format(rsShortcutNotMade, [E.Message]);
    end;
  finally
    Link := nil;
    Obj := nil;
    if Inited then
      CoUninitialize;
  end;
end;
{$ENDIF}

function HaveShortcut: Boolean;
begin
  {$IFDEF WINDOWS}
  if ShortcutKind = skWindows then
    Exit(HaveWindowsShortcut);
  {$ENDIF}
  Result := HaveDesktopEntry;
end;

function MakeShortcut(out AReport: string): Boolean;
begin
  AReport := '';
  try
    {$IFDEF WINDOWS}
    if ShortcutKind = skWindows then
      Exit(MakeWindowsShortcut(AReport));
    {$ENDIF}
    Result := MakeDesktopEntry(AReport);
  except
    on E: Exception do
    begin
      AReport := Format(rsShortcutNotMade, [E.Message]);
      Result := False;
    end;
  end;
end;

end.
