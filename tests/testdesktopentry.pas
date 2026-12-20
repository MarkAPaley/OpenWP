unit TestDesktopEntry;

{ Tests for the text of the Linux desktop entry made by the desktop
  shortcut command. }

{$I defines.inc}

interface

uses
  SysUtils, fpcunit, testregistry, DesktopEntry;

type
  TDesktopEntryTests = class(TTestCase)
  published
    procedure PlainArgumentsAreNotQuoted;
    procedure SpacesAreQuoted;
    procedure SpecialCharactersAreEscapedInQuotes;
    procedure ValuesEscapeBackslashes;
    procedure EntryHasTheKeys;
    procedure EmptyKeysAreLeftOut;
    procedure KeysAreReadBack;
    procedure KeysOutsideTheMainGroupAreIgnored;
    procedure ExecProgramUnquotes;
    procedure ExecRoundTripsAwkwardPaths;
    procedure EntryProgramPrefersOwnKey;
    procedure EntryProgramFallsBack;
    procedure DesktopFolderFromUserDirs;
    procedure DesktopFolderDefault;
    procedure DesktopFolderAbsolute;
    procedure HomeAsDesktopMeansNone;
    procedure DocumentsFolderFromUserDirs;
    procedure DocumentsFolderDefault;
    procedure HomeAsDocumentsIsKept;
    procedure MimeTypeIsWrittenWhenGiven;
    procedure MimeTypeXmlDefinesOwp;
  end;

implementation

procedure TDesktopEntryTests.PlainArgumentsAreNotQuoted;
begin
  AssertEquals('/usr/bin/openwp', ExecArg('/usr/bin/openwp'));
  AssertEquals('WINEPREFIX=/home/me/.wine', ExecArg('WINEPREFIX=/home/me/.wine'));
end;

procedure TDesktopEntryTests.SpacesAreQuoted;
begin
  AssertEquals('"/home/me/My Programs/openwp"', ExecArg('/home/me/My Programs/openwp'));
  AssertEquals('""', ExecArg(''));
end;

procedure TDesktopEntryTests.SpecialCharactersAreEscapedInQuotes;
begin
  AssertEquals('"/a\$b"', ExecArg('/a$b'));
  AssertEquals('"/a\"b\`c\\d"', ExecArg('/a"b`c\d'));
  AssertEquals('"/a&b"', ExecArg('/a&b'));
end;

procedure TDesktopEntryTests.ValuesEscapeBackslashes;
begin
  AssertEquals('a\\b\nc', EntryValue('a\b' + #10 + 'c'));
end;

procedure TDesktopEntryTests.EntryHasTheKeys;
var
  I: TDesktopEntryInfo;
  T: string;
begin
  I := Default(TDesktopEntryInfo);
  I.Name := 'OpenWP';
  I.Exec := ExecArg('/opt/open wp/openwp') + ' %f';
  I.Icon := '/home/me/.local/share/icons/hicolor/256x256/apps/openwp.png';
  I.Categories := 'Office;WordProcessor;';
  I.ProgramFile := '/opt/open wp/openwp';
  T := BuildDesktopEntry(I);
  AssertEquals('[Desktop Entry]', Copy(T, 1, 15));
  AssertTrue(Pos(#10'Type=Application'#10, T) > 0);
  AssertTrue(Pos(#10'Name=OpenWP'#10, T) > 0);
  AssertTrue(Pos(#10'Exec="/opt/open wp/openwp" %f'#10, T) > 0);
  AssertTrue(Pos(#10'Categories=Office;WordProcessor;'#10, T) > 0);
  AssertTrue(Pos(#10'Terminal=false'#10, T) > 0);
  AssertEquals(#10, T[Length(T)]);
end;

procedure TDesktopEntryTests.EmptyKeysAreLeftOut;
var
  I: TDesktopEntryInfo;
  T: string;
begin
  I := Default(TDesktopEntryInfo);
  I.Name := 'OpenWP';
  T := BuildDesktopEntry(I);
  AssertEquals(0, Pos('StartupWMClass', T));
  AssertEquals(0, Pos('TryExec', T));
  AssertEquals(0, Pos(ProgramKey, T));
end;

procedure TDesktopEntryTests.KeysAreReadBack;
const
  T = '[Desktop Entry]'#10'Name=OpenWP'#13#10'Path = /a\\b'#10;
begin
  AssertEquals('OpenWP', EntryKey(T, 'Name'));
  AssertEquals('/a\b', EntryKey(T, 'Path'));
  AssertEquals('', EntryKey(T, 'Exec'));
end;

procedure TDesktopEntryTests.KeysOutsideTheMainGroupAreIgnored;
const
  T = '[Desktop Action New]'#10'Exec=other'#10'[Desktop Entry]'#10'Name=X'#10;
begin
  AssertEquals('', EntryKey(T, 'Exec'));
  AssertEquals('X', EntryKey(T, 'Name'));
end;

procedure TDesktopEntryTests.ExecProgramUnquotes;
begin
  AssertEquals('/usr/bin/openwp', ExecProgram('/usr/bin/openwp %f'));
  AssertEquals('/opt/open wp/openwp', ExecProgram('  "/opt/open wp/openwp" %f'));
  AssertEquals('/a"b', ExecProgram('"/a\"b"'));
  AssertEquals('', ExecProgram(''));
end;

procedure TDesktopEntryTests.ExecRoundTripsAwkwardPaths;
const
  P = '/home/me/odd "name" $x\y/openwp';
var
  I: TDesktopEntryInfo;
begin
  I := Default(TDesktopEntryInfo);
  I.Exec := ExecArg(P) + ' %f';
  AssertEquals(P, ExecProgram(EntryKey(BuildDesktopEntry(I), 'Exec')));
end;

procedure TDesktopEntryTests.EntryProgramPrefersOwnKey;
var
  I: TDesktopEntryInfo;
begin
  I := Default(TDesktopEntryInfo);
  I.Exec := 'env WINEPREFIX=/home/me/.wine wine /x/OpenWP.exe %f';
  I.TryExec := 'wine';
  I.ProgramFile := '/x/OpenWP.exe';
  AssertEquals('/x/OpenWP.exe', EntryProgram(BuildDesktopEntry(I)));
end;

procedure TDesktopEntryTests.EntryProgramFallsBack;
begin
  AssertEquals('/a/try', EntryProgram('[Desktop Entry]'#10'TryExec=/a/try'#10'Exec=/a/exec %f'#10));
  AssertEquals('/a/exec', EntryProgram('[Desktop Entry]'#10'Exec=/a/exec %f'#10));
end;

procedure TDesktopEntryTests.DesktopFolderFromUserDirs;
const
  T = '# comment'#10'XDG_DOWNLOAD_DIR="$HOME/Downloads"'#10'XDG_DESKTOP_DIR="$HOME/Schreibtisch/"'#10;
begin
  AssertEquals('/home/me/Schreibtisch', XdgDesktopFolder(T, '/home/me'));
end;

procedure TDesktopEntryTests.DesktopFolderDefault;
begin
  AssertEquals('/home/me/Desktop', XdgDesktopFolder('', '/home/me'));
end;

procedure TDesktopEntryTests.DesktopFolderAbsolute;
begin
  AssertEquals('/data/desk', XdgDesktopFolder('XDG_DESKTOP_DIR="/data/desk"', '/home/me'));
end;

procedure TDesktopEntryTests.HomeAsDesktopMeansNone;
begin
  AssertEquals('', XdgDesktopFolder('XDG_DESKTOP_DIR="$HOME/"', '/home/me'));
end;

procedure TDesktopEntryTests.DocumentsFolderFromUserDirs;
const
  T = 'XDG_DESKTOP_DIR="$HOME/Desktop"'#10'XDG_DOCUMENTS_DIR="$HOME/Dokumente/"'#10;
begin
  AssertEquals('/home/me/Dokumente', XdgDocumentsFolder(T, '/home/me'));
end;

procedure TDesktopEntryTests.DocumentsFolderDefault;
begin
  AssertEquals('/home/me/Documents', XdgDocumentsFolder('XDG_DESKTOP_DIR="$HOME/Desktop"', '/home/me'));
end;

procedure TDesktopEntryTests.HomeAsDocumentsIsKept;
begin
  AssertEquals('/home/me', XdgDocumentsFolder('XDG_DOCUMENTS_DIR="$HOME/"', '/home/me'));
end;

procedure TDesktopEntryTests.MimeTypeIsWrittenWhenGiven;
var
  I: TDesktopEntryInfo;
begin
  I := Default(TDesktopEntryInfo);
  I.Name := 'OpenWP';
  I.Exec := '/a/b %f';
  AssertEquals('', EntryKey(BuildDesktopEntry(I), 'MimeType'));
  I.MimeTypes := OwpMimeType + ';';
  AssertEquals('application/x-openwp;', EntryKey(BuildDesktopEntry(I), 'MimeType'));
end;

procedure TDesktopEntryTests.MimeTypeXmlDefinesOwp;
var
  X: string;
begin
  X := OwpMimeTypeXml;
  AssertTrue(Pos('<mime-type type="application/x-openwp">', X) > 0);
  AssertTrue(Pos('<glob pattern="*.owp"/>', X) > 0);
  AssertTrue(Pos('<sub-class-of type="application/zip"/>', X) > 0);
end;

initialization
  RegisterTest(TDesktopEntryTests);
end.
