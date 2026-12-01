unit TestLegalTexts;

{ The license and privacy texts compiled into the program must be the ones
  in the repository (without HTML comments): run tools/make_legal_texts.py
  when this fails. }

{$I defines.inc}

interface

uses
  Classes, SysUtils, fpcunit, testregistry, LegalTexts;

type
  TLegalTextTests = class(TTestCase)
  published
    procedure CompiledTextsMatchTheFiles;
    procedure LicenseStartsWithTheMplAndPrivacyIsThePolicy;
  end;

implementation

{ The repository folder: the working folder, or the one above the test
  program (bin/); '' when neither holds LICENSE. }
function RepoFolder: string;
begin
  Result := IncludeTrailingPathDelimiter(GetCurrentDir);
  if FileExists(Result + 'LICENSE') and DirectoryExists(Result + 'docs') then
    Exit;
  Result := IncludeTrailingPathDelimiter(ExpandFileName(ExtractFilePath(ParamStr(0)) + '..'));
  if FileExists(Result + 'LICENSE') and DirectoryExists(Result + 'docs') then
    Exit;
  Result := '';
end;

{ AText without its HTML comments and trailing whitespace, as
  tools/make_legal_texts.py compiles it. }
function AsCompiled(const AText: string): string;
var
  A, B: SizeInt;
begin
  Result := AText;
  A := Pos('<!--', Result);
  while A > 0 do
  begin
    B := Pos('-->', Result, A + 4);
    if B = 0 then
      Break;
    Delete(Result, A, B + 3 - A);
    A := Pos('<!--', Result, A);
  end;
  Result := TrimRight(Result);
end;

procedure TLegalTextTests.CompiledTextsMatchTheFiles;
var
  Root, Expected: string;
  L: TStringList;
  I: Integer;
begin
  Root := RepoFolder;
  if Root = '' then
    Ignore('Run from the repository folder to compare with the files');
  L := TStringList.Create;
  try
    for I := 0 to LegalSourceCount - 1 do
    begin
      L.LoadFromFile(Root + SetDirSeparators(LegalSourceNames[I]));
      Expected := AsCompiled(L.Text);
      AssertTrue(LegalSourceNames[I] + ' is out of date: run tools/make_legal_texts.py',
        UTF8Decode(Expected) = LegalSourceText(I));
    end;
  finally
    L.Free;
  end;
end;

procedure TLegalTextTests.LicenseStartsWithTheMplAndPrivacyIsThePolicy;
begin
  AssertTrue('MPL text', Pos(UnicodeString('Mozilla Public License Version 2.0'), LicenseText) > 0);
  AssertTrue('notices', Pos(UnicodeString('Liberation Sans'), LicenseText) > 0);
  AssertTrue('Hunspell', Pos(UnicodeString('libhunspell.dll'), LicenseText) > 0);
  AssertEquals('policy', 1, Pos(UnicodeString('OpenWP Privacy Policy'), PrivacyText));
  AssertTrue('no policy in the license', Pos(UnicodeString('OpenWP Privacy Policy'), LicenseText) = 0);
end;

initialization
  RegisterTest(TLegalTextTests);
end.
