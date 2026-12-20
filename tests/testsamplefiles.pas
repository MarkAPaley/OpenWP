unit TestSampleFiles;

{ Tests for where the sample documents are looked for and how they are
  copied to the user's folder (Help > Open sample document). }

{$I defines.inc}

interface

uses
  SysUtils, Classes, fpcunit, testregistry, PathUtils, SampleFiles;

type
  TSampleFilesTests = class(TTestCase)
  private
    FRoot: string;
    procedure WriteFile(const AName, AText: string);
    function ReadFile(const AName: string): string;
    procedure RemoveTree(const ADir: string);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure ProgramFolderIsLookedInFirst;
    procedure InstalledAndSourceTreeFoldersAreLookedIn;
    procedure CopyFolderIsInDocuments;
    procedure PortableCopyStaysInTheDataFolder;
    procedure MissingFilesAreCopied;
    procedure ExistingFilesAreNotOverwritten;
    procedure FoldersAndHiddenFilesAreSkipped;
    procedure SecondCopyCopiesNothing;
  end;

implementation

procedure TSampleFilesTests.SetUp;
begin
  FRoot := IncludeTrailingPathDelimiter(CombinePath(GetTempDir,
    'owp-samples-' + IntToStr(GetProcessID)));
  RemoveTree(FRoot);
  ForceDirectories(FRoot + 'src');
end;

procedure TSampleFilesTests.TearDown;
begin
  RemoveTree(FRoot);
end;

procedure TSampleFilesTests.RemoveTree(const ADir: string);
var
  SR: TSearchRec;
  D: string;
begin
  D := IncludeTrailingPathDelimiter(ADir);
  if not DirectoryExists(D) then
    Exit;
  if FindFirst(D + '*', faAnyFile, SR) = 0 then
  try
    repeat
      if (SR.Name = '.') or (SR.Name = '..') then
        Continue;
      if (SR.Attr and faDirectory) <> 0 then
        RemoveTree(D + SR.Name)
      else
        DeleteFile(D + SR.Name);
    until FindNext(SR) <> 0;
  finally
    FindClose(SR);
  end;
  RemoveDir(D);
end;

procedure TSampleFilesTests.WriteFile(const AName, AText: string);
var
  L: TStringList;
begin
  ForceDirectories(ExtractFileDir(FRoot + AName));
  L := TStringList.Create;
  try
    L.Text := AText;
    L.SaveToFile(FRoot + AName);
  finally
    L.Free;
  end;
end;

function TSampleFilesTests.ReadFile(const AName: string): string;
var
  L: TStringList;
begin
  L := TStringList.Create;
  try
    L.LoadFromFile(FRoot + AName);
    Result := Trim(L.Text);
  finally
    L.Free;
  end;
end;

procedure TSampleFilesTests.ProgramFolderIsLookedInFirst;
var
  C: TStringArray;
begin
  C := SampleSourceCandidates(CombinePath(['', 'opt', 'owp']) + PathDelim);
  AssertEquals(CombinePath(['', 'opt', 'owp', 'samples']), C[0]);
end;

procedure TSampleFilesTests.InstalledAndSourceTreeFoldersAreLookedIn;
var
  C: TStringArray;
begin
  C := SampleSourceCandidates(CombinePath(['', 'usr', 'bin']));
  AssertEquals(5, Length(C));
  AssertEquals(CombinePath(['', 'usr', 'share', 'doc', 'openwp', 'samples']), C[1]);
  AssertEquals(CombinePath(['', 'usr', 'share', 'openwp', 'samples']), C[2]);
  AssertEquals(CombinePath(['', 'usr', 'samples']), C[3]);
  AssertEquals(CombinePath(['', 'samples']), C[4]);
end;

procedure TSampleFilesTests.CopyFolderIsInDocuments;
begin
  AssertEquals(CombinePath(['', 'home', 'me', 'Documents', 'OpenWP Samples']) + PathDelim,
    SampleCopyFolderFor(CombinePath(['', 'home', 'me', 'Documents']), '/ignored', False));
end;

procedure TSampleFilesTests.PortableCopyStaysInTheDataFolder;
begin
  AssertEquals(CombinePath(['', 'usb', 'OpenWP-data', 'Samples']) + PathDelim,
    SampleCopyFolderFor('/ignored', CombinePath(['', 'usb', 'OpenWP-data']) + PathDelim, True));
end;

procedure TSampleFilesTests.MissingFilesAreCopied;
var
  N: Integer;
begin
  WriteFile(CombinePath('src', 'a.owp'), 'first');
  WriteFile(CombinePath('src', 'b.wpd'), 'second');
  AssertTrue(CopyMissingSamples(FRoot + 'src', CombinePath([FRoot, 'out', 'deep']), N));
  AssertEquals(2, N);
  AssertEquals('first', ReadFile(CombinePath(['out', 'deep', 'a.owp'])));
  AssertEquals('second', ReadFile(CombinePath(['out', 'deep', 'b.wpd'])));
  AssertFalse(FileExists(CombinePath([FRoot, 'out', 'deep', 'a.owp.part'])));
end;

procedure TSampleFilesTests.ExistingFilesAreNotOverwritten;
var
  N: Integer;
begin
  WriteFile(CombinePath('src', 'a.owp'), 'original');
  WriteFile(CombinePath('src', 'b.owp'), 'new');
  WriteFile(CombinePath('out', 'a.owp'), 'changed by the user');
  AssertTrue(CopyMissingSamples(FRoot + 'src', FRoot + 'out', N));
  AssertEquals(1, N);
  AssertEquals('changed by the user', ReadFile(CombinePath('out', 'a.owp')));
  AssertEquals('new', ReadFile(CombinePath('out', 'b.owp')));
end;

procedure TSampleFilesTests.FoldersAndHiddenFilesAreSkipped;
var
  N: Integer;
begin
  WriteFile(CombinePath('src', 'a.owp'), 'kept');
  WriteFile(CombinePath('src', '.hidden'), 'skipped');
  WriteFile(CombinePath(['src', 'sub', 'c.owp']), 'skipped');
  AssertTrue(CopyMissingSamples(FRoot + 'src', FRoot + 'out', N));
  AssertEquals(1, N);
  AssertFalse(FileExists(CombinePath([FRoot, 'out', '.hidden'])));
  AssertFalse(DirectoryExists(CombinePath([FRoot, 'out', 'sub'])));
end;

procedure TSampleFilesTests.SecondCopyCopiesNothing;
var
  N: Integer;
begin
  WriteFile(CombinePath('src', 'a.owp'), 'x');
  AssertTrue(CopyMissingSamples(FRoot + 'src', FRoot + 'out', N));
  AssertTrue(CopyMissingSamples(FRoot + 'src', FRoot + 'out', N));
  AssertEquals(0, N);
end;

initialization
  RegisterTest(TSampleFilesTests);
end.
