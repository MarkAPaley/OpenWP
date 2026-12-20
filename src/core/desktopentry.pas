unit DesktopEntry;

{ The text of a freedesktop.org desktop entry (a Linux ".desktop" shortcut)
  and the small parsing jobs around it.  Used for the shortcut the program
  offers to make, both for the Linux build and for the Windows build run
  under Wine.  Pure text functions, so they can be tested anywhere. }

{$I defines.inc}

interface

uses
  SysUtils;

const
  { Key in the entries this program writes: the program the entry starts,
    so a shortcut left behind by a moved or deleted program can be seen. }
  ProgramKey = 'X-OpenWP-Program';
  { The MIME type of an .owp document (a ZIP package underneath), as the
    Linux desktop knows it, and its description (the Windows packages call
    the file type the same). }
  OwpMimeType = 'application/x-openwp';
  OwpTypeName = 'OpenWP document';
  { The name of the file that defines it, in <data folder>/mime/packages. }
  OwpMimeFileName = 'openwp.xml';

type
  TDesktopEntryInfo = record
    Name: string;
    GenericName: string;
    Comment: string;
    Exec: string;          { already quoted, see ExecArg }
    TryExec: string;
    WorkDir: string;       { the Path key }
    Icon: string;
    WMClass: string;       { StartupWMClass; empty for none }
    Categories: string;
    Keywords: string;
    MimeTypes: string;     { "type/a;type/b;"; empty for none }
    ProgramFile: string;   { written as ProgramKey }
  end;

{ One argument of an Exec line, quoted when it needs to be. }
function ExecArg(const S: string): string;

{ A value for a string key: backslashes and line breaks escaped. }
function EntryValue(const S: string): string;

{ The whole desktop entry, with LF line ends. }
function BuildDesktopEntry(const AInfo: TDesktopEntryInfo): string;

{ The shared-mime-info file that defines OwpMimeType: files named *.owp, a
  kind of ZIP file, shown with the generic document icon where the desktop
  has no icon of its own for the type. }
function OwpMimeTypeXml: string;

{ The value of AKey in the [Desktop Entry] group, unescaped; '' if missing. }
function EntryKey(const AText, AKey: string): string;

{ The first word of an Exec value, unquoted; '' if none. }
function ExecProgram(const AExec: string): string;

{ The program file a desktop entry starts: ProgramKey when present, else
  TryExec, else the first word of Exec.  May be a bare name such as "wine"
  that is looked up on the PATH. }
function EntryProgram(const AText: string): string;

{ The desktop folder named by XDG_DESKTOP_DIR in the text of
  ~/.config/user-dirs.dirs, with $HOME replaced; AHome + '/Desktop' when the
  text does not name one; '' when it names the home folder itself (meaning
  no desktop).  No trailing separator. }
function XdgDesktopFolder(const AUserDirs, AHome: string): string;

{ The documents folder named by XDG_DOCUMENTS_DIR in the same text, with
  $HOME replaced; AHome + '/Documents' when the text does not name one; AHome
  when it names the home folder itself.  No trailing separator. }
function XdgDocumentsFolder(const AUserDirs, AHome: string): string;

implementation

function BuildDesktopEntry(const AInfo: TDesktopEntryInfo): string;

  procedure Add(const AKey, AValue: string; AEscape: Boolean = True);
  begin
    if AValue = '' then
      Exit;
    if AEscape then
      Result := Result + AKey + '=' + EntryValue(AValue) + #10
    else
      Result := Result + AKey + '=' + AValue + #10;
  end;

begin
  Result := '[Desktop Entry]' + #10;
  Add('Version', '1.0');
  Add('Type', 'Application');
  Add('Name', AInfo.Name);
  Add('GenericName', AInfo.GenericName);
  Add('Comment', AInfo.Comment);
  Add('Icon', AInfo.Icon);
  Add('Path', AInfo.WorkDir);
  Add('TryExec', AInfo.TryExec);
  { Exec is quoted by ExecArg; its escaped backslashes are escaped once more
    as a string value. }
  Add('Exec', AInfo.Exec);
  Add('Terminal', 'false');
  Add('StartupNotify', 'true');
  Add('StartupWMClass', AInfo.WMClass);
  Add('Categories', AInfo.Categories, False);
  Add('Keywords', AInfo.Keywords, False);
  Add('MimeType', AInfo.MimeTypes, False);
  Add(ProgramKey, AInfo.ProgramFile);
end;

function EntryProgram(const AText: string): string;
begin
  Result := EntryKey(AText, ProgramKey);
  if Result = '' then
    Result := EntryKey(AText, 'TryExec');
  if Result = '' then
    Result := ExecProgram(EntryKey(AText, 'Exec'));
end;

function EntryValue(const S: string): string;
var
  I: Integer;
begin
  Result := '';
  for I := 1 to Length(S) do
    case S[I] of
      '\': Result := Result + '\\';
      #10: Result := Result + '\n';
      #13: Result := Result + '\r';
      #9: Result := Result + '\t';
    else
      Result := Result + S[I];
    end;
end;

function ExecArg(const S: string): string;
const
  Reserved = [' ', #9, #10, '"', '''', '\', '>', '<', '~', '|', '&', ';', '$',
    '*', '?', '#', '(', ')', '`'];
var
  I: Integer;
  NeedQuote: Boolean;
begin
  NeedQuote := S = '';
  for I := 1 to Length(S) do
    if S[I] in Reserved then
      NeedQuote := True;
  if not NeedQuote then
    Exit(S);
  Result := '"';
  for I := 1 to Length(S) do
  begin
    if S[I] in ['"', '`', '$', '\'] then
      Result := Result + '\';
    Result := Result + S[I];
  end;
  Result := Result + '"';
end;

function ExecProgram(const AExec: string): string;
var
  I: Integer;
begin
  Result := '';
  I := 1;
  while (I <= Length(AExec)) and (AExec[I] in [' ', #9]) do
    Inc(I);
  if (I <= Length(AExec)) and (AExec[I] = '"') then
  begin
    Inc(I);
    while (I <= Length(AExec)) and (AExec[I] <> '"') do
    begin
      if (AExec[I] = '\') and (I < Length(AExec)) then
        Inc(I);
      Result := Result + AExec[I];
      Inc(I);
    end;
  end
  else
    while (I <= Length(AExec)) and not (AExec[I] in [' ', #9]) do
    begin
      Result := Result + AExec[I];
      Inc(I);
    end;
end;

function OwpMimeTypeXml: string;
begin
  Result :=
    '<?xml version="1.0" encoding="UTF-8"?>' + #10 +
    '<mime-info xmlns="http://www.freedesktop.org/standards/shared-mime-info">' + #10 +
    '  <mime-type type="' + OwpMimeType + '">' + #10 +
    '    <comment>' + OwpTypeName + '</comment>' + #10 +
    '    <sub-class-of type="application/zip"/>' + #10 +
    '    <generic-icon name="x-office-document"/>' + #10 +
    '    <glob pattern="*.owp"/>' + #10 +
    '  </mime-type>' + #10 +
    '</mime-info>' + #10;
end;

function UnescapeValue(const S: string): string;
var
  I: Integer;
begin
  Result := '';
  I := 1;
  while I <= Length(S) do
  begin
    if (S[I] = '\') and (I < Length(S)) then
    begin
      Inc(I);
      case S[I] of
        'n': Result := Result + #10;
        'r': Result := Result + #13;
        't': Result := Result + #9;
        's': Result := Result + ' ';
      else
        Result := Result + S[I];
      end;
    end
    else
      Result := Result + S[I];
    Inc(I);
  end;
end;

function EntryKey(const AText, AKey: string): string;
var
  Lines: TStringArray;
  Line: string;
  InMain: Boolean;
  P: Integer;
begin
  Result := '';
  InMain := False;
  Lines := StringReplace(AText, #13, '', [rfReplaceAll]).Split([#10]);
  for Line in Lines do
  begin
    if (Line <> '') and (Line[1] = '[') then
    begin
      InMain := Trim(Line) = '[Desktop Entry]';
      Continue;
    end;
    if not InMain then
      Continue;
    P := Pos('=', Line);
    if (P > 1) and (Trim(Copy(Line, 1, P - 1)) = AKey) then
      Exit(UnescapeValue(Trim(Copy(Line, P + 1, MaxInt))));
  end;
end;

{ The folder AKey names in the text of user-dirs.dirs, with $HOME replaced
  and no trailing separator; ADefault when the text does not name one. }
function XdgUserFolder(const AUserDirs, AKey, AHome, ADefault: string): string;
var
  Lines: TStringArray;
  Line, V: string;
  P: Integer;
begin
  Result := ADefault;
  Lines := StringReplace(AUserDirs, #13, '', [rfReplaceAll]).Split([#10]);
  for Line in Lines do
  begin
    P := Pos('=', Line);
    if (P = 0) or (Trim(Copy(Line, 1, P - 1)) <> AKey) then
      Continue;
    V := Trim(Copy(Line, P + 1, MaxInt));
    if (Length(V) >= 2) and (V[1] = '"') and (V[Length(V)] = '"') then
      V := Copy(V, 2, Length(V) - 2);
    if Copy(V, 1, 5) = '$HOME' then
      V := AHome + Copy(V, 6, MaxInt);
    while (Length(V) > 1) and (V[Length(V)] = '/') do
      Delete(V, Length(V), 1);
    if (V <> '') and (V[1] = '/') then
      Result := V;
    Exit;
  end;
end;

function XdgDesktopFolder(const AUserDirs, AHome: string): string;
begin
  Result := XdgUserFolder(AUserDirs, 'XDG_DESKTOP_DIR', AHome, AHome + '/Desktop');
  { "$HOME/" alone means the home folder itself: there is no desktop. }
  if Result = AHome then
    Result := '';
end;

function XdgDocumentsFolder(const AUserDirs, AHome: string): string;
begin
  Result := XdgUserFolder(AUserDirs, 'XDG_DOCUMENTS_DIR', AHome, AHome + '/Documents');
end;

end.
