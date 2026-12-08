unit TestUILanguage;

{ Tests for choosing the translation file and for the Format check every
  translated string passes (UILanguage), including over the shipped files. }

{$I defines.inc}

interface

uses
  SysUtils, Classes, fpcunit, testregistry, UILanguage;

type
  TUILanguageTests = class(TTestCase)
  private
    FDir: string;
    procedure Touch(const AName: string);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure SuffixesTryTheRegionThenTheLanguage;
    procedure SuffixesOfNothing;
    procedure LanguageListGivesTags;
    procedure ASettingIsTakenAsItIs;
    procedure RegionFileComesFirst;
    procedure LanguageFileServesEveryRegion;
    procedure EnglishStopsTheSearch;
    procedure LanguageWithoutAFileIsPassedOver;
    procedure FirstFolderWins;
    procedure NoFileGivesNothing;
    procedure SameArgumentsMatch;
    procedure ReorderedWithIndexesMatch;
    procedure MissingOrExtraArgumentsFail;
    procedure WrongConversionFails;
    procedure MalformedTranslationFails;
    procedure PercentSignsAreText;
    procedure EnglishThatIsNoFormatStringTakesAnything;
    procedure ShippedTranslationsPassTheCheck;
    procedure RightToLeftLanguages;
    procedure AvailableTranslationsFromEveryFolder;
    procedure AvailableTranslationsOfAnEmptyFolder;
    procedure ShippedTranslationsAreListed;
    procedure NativeNames;
    procedure SortedLatinFirstThenByScript;
    procedure SortingIgnoresAccents;
    procedure SortingNothing;
  end;

implementation

procedure TUILanguageTests.SetUp;
begin
  FDir := IncludeTrailingPathDelimiter(GetTempDir(False)) + 'openwp-lang-test-' +
    IntToStr(GetProcessID) + PathDelim;
  ForceDirectories(FDir + 'a');
  ForceDirectories(FDir + 'b');
end;

procedure TUILanguageTests.TearDown;
var
  R: TSearchRec;
  D: string;
begin
  for D in ['a', 'b'] do
  begin
    if FindFirst(FDir + D + PathDelim + '*', faAnyFile, R) = 0 then
      try
        repeat
          if (R.Attr and faDirectory) = 0 then
            DeleteFile(FDir + D + PathDelim + R.Name);
        until FindNext(R) <> 0;
      finally
        FindClose(R);
      end;
    RemoveDir(FDir + D);
  end;
  RemoveDir(FDir);
end;

procedure TUILanguageTests.Touch(const AName: string);
var
  L: TStringList;
begin
  L := TStringList.Create;
  try
    L.SaveToFile(FDir + SetDirSeparators(AName));
  finally
    L.Free;
  end;
end;

function Joined(const A: TStringArray): string;
begin
  Result := string.Join(',', A);
end;

procedure TUILanguageTests.SuffixesTryTheRegionThenTheLanguage;
begin
  AssertEquals('pt_BR,pt', Joined(TranslationSuffixes('pt-BR')));
  AssertEquals('pt_BR,pt', Joined(TranslationSuffixes('pt_BR')));
  AssertEquals('pt_BR,pt', Joined(TranslationSuffixes('PT-br')));
  AssertEquals('de', Joined(TranslationSuffixes('de')));
  AssertEquals('ko_KR,ko', Joined(TranslationSuffixes('ko_KR.UTF-8')));
end;

procedure TUILanguageTests.SuffixesOfNothing;
begin
  AssertEquals('', Joined(TranslationSuffixes('')));
  AssertEquals('', Joined(TranslationSuffixes('C')));
  AssertEquals('', Joined(TranslationSuffixes('POSIX')));
end;

procedure TUILanguageTests.LanguageListGivesTags;
begin
  AssertEquals('fr-CA,fr,en', Joined(TagsFromLanguageList('fr_CA:fr::en')));
  AssertEquals('', Joined(TagsFromLanguageList('')));
end;

procedure TUILanguageTests.ASettingIsTakenAsItIs;
begin
  AssertEquals('he-IL', Joined(UILanguageTags(' he-IL ')));
  AssertEquals('en', Joined(UILanguageTags('en')));
end;

procedure TUILanguageTests.RegionFileComesFirst;
var
  Suffix: string;
begin
  Touch('a/openwp.pt.po');
  Touch('a/openwp.pt_BR.po');
  AssertEquals(FDir + 'a' + PathDelim + 'openwp.pt_BR.po',
    FindTranslation([FDir + 'a'], 'openwp', ['pt-BR'], Suffix));
  AssertEquals('pt_BR', Suffix);
end;

procedure TUILanguageTests.LanguageFileServesEveryRegion;
var
  Suffix: string;
begin
  Touch('a/openwp.es.po');
  AssertEquals(FDir + 'a' + PathDelim + 'openwp.es.po',
    FindTranslation([FDir + 'a'], 'openwp', ['es-MX'], Suffix));
  AssertEquals('es', Suffix);
end;

procedure TUILanguageTests.EnglishStopsTheSearch;
var
  Suffix: string;
begin
  Touch('a/openwp.fr.po');
  AssertEquals('', FindTranslation([FDir + 'a'], 'openwp', ['en-GB', 'fr'], Suffix));
  AssertEquals('', Suffix);
end;

procedure TUILanguageTests.LanguageWithoutAFileIsPassedOver;
var
  Suffix: string;
begin
  Touch('a/openwp.fr.po');
  AssertEquals(FDir + 'a' + PathDelim + 'openwp.fr.po',
    FindTranslation([FDir + 'a'], 'openwp', ['br-FR', 'fr-FR'], Suffix));
  AssertEquals('fr', Suffix);
end;

procedure TUILanguageTests.FirstFolderWins;
var
  Suffix: string;
begin
  Touch('a/openwp.de.po');
  Touch('b/openwp.de.po');
  AssertEquals(FDir + 'b' + PathDelim + 'openwp.de.po',
    FindTranslation([FDir + 'b', FDir + 'a'], 'openwp', ['de-AT'], Suffix));
end;

procedure TUILanguageTests.NoFileGivesNothing;
var
  Suffix: string;
begin
  Touch('a/lclstrconsts.de.po');
  AssertEquals('', FindTranslation([FDir + 'a'], 'openwp', ['de'], Suffix));
  AssertEquals('', FindTranslation([FDir + 'a'], 'openwp', [], Suffix));
  AssertEquals('', FindTranslation([], 'openwp', ['de'], Suffix));
end;

procedure TUILanguageTests.SameArgumentsMatch;
begin
  AssertTrue(FormatArgsMatch('Page %d of %d', 'Seite %d von %d'));
  AssertTrue(FormatArgsMatch('Cannot open %s', '%s kann nicht geöffnet werden'));
  AssertTrue(FormatArgsMatch('Bold', 'Fett'));
  AssertTrue(FormatArgsMatch('%-10.2f wide', 'breit %-8.1f'));
end;

procedure TUILanguageTests.ReorderedWithIndexesMatch;
begin
  AssertTrue(FormatArgsMatch('A backup of %s was made at %s.', 'Um %1:s wurde %0:s gesichert.'));
  AssertTrue(FormatArgsMatch('%s, %d', '%1:d / %0:s'));
end;

procedure TUILanguageTests.MissingOrExtraArgumentsFail;
begin
  AssertFalse(FormatArgsMatch('Page %d of %d', 'Seite %d'));
  AssertFalse(FormatArgsMatch('Page %d', 'Seite %d von %d'));
  AssertFalse(FormatArgsMatch('Bold', 'Fett %s'));
  { 1-based indexes are the classic mistake: %2:s takes a third argument. }
  AssertFalse(FormatArgsMatch('%s at %s', '%2:s - %1:s'));
end;

procedure TUILanguageTests.WrongConversionFails;
begin
  AssertFalse(FormatArgsMatch('%d words', '%s Wörter'));
  AssertFalse(FormatArgsMatch('%s, %d', '%d, %s'));
end;

procedure TUILanguageTests.MalformedTranslationFails;
begin
  AssertFalse(FormatArgsMatch('%d pages', '%d Seiten 100%'));
  AssertFalse(FormatArgsMatch('%d pages', '% d Seiten'));
  AssertFalse(FormatArgsMatch('%s', '%'));
end;

procedure TUILanguageTests.PercentSignsAreText;
begin
  AssertTrue(FormatArgsMatch('%d%% done', '%d %% fertig'));
  AssertFalse(FormatArgsMatch('%d%% done', '%d%% fertig %%%s'));
end;

procedure TUILanguageTests.EnglishThatIsNoFormatStringTakesAnything;
begin
  AssertTrue(FormatArgsMatch('Size (e.g. 10.25pt, 150%):', 'Größe (z. B. 10.25pt, 150%):'));
  AssertTrue(FormatArgsMatch('Font size (up to 70%)', 'Schriftgröße (bis 70%)'));
end;

{ The repository folder: the working folder, or the one above the test
  program (bin/); '' when neither holds languages/. }
function RepoFolder: string;
begin
  Result := IncludeTrailingPathDelimiter(GetCurrentDir);
  if DirectoryExists(Result + LanguagesFolderName) then
    Exit;
  Result := IncludeTrailingPathDelimiter(ExpandFileName(ExtractFilePath(ParamStr(0)) + '..'));
  if DirectoryExists(Result + LanguagesFolderName) then
    Exit;
  Result := '';
end;

{ The text of a .po string line ("msgid \"a\\nb\"" -> a#10b). }
function PoText(const ALine: string): string;
var
  I: Integer;
  S: string;
begin
  S := Copy(ALine, Pos('"', ALine) + 1, MaxInt);
  SetLength(S, Length(S) - 1);
  Result := '';
  I := 1;
  while I <= Length(S) do
  begin
    if (S[I] = '\') and (I < Length(S)) then
    begin
      Inc(I);
      case S[I] of
        'n': Result := Result + #10;
        't': Result := Result + #9;
      else
        Result := Result + S[I];
      end;
    end
    else
      Result := Result + S[I];
    Inc(I);
  end;
end;

procedure TUILanguageTests.ShippedTranslationsPassTheCheck;
var
  Root, Id, Str, Which: string;
  R: TSearchRec;
  L: TStringList;
  Line: string;
  Files, Entries: Integer;
  Bad: TStringList;
  Fuzzy, NextFuzzy: Boolean;

  procedure Check;
  begin
    { The program does not use fuzzy entries, so neither does the check. }
    if (Id <> '') and (Str <> '') and not Fuzzy then
    begin
      Inc(Entries);
      if not FormatArgsMatch(Id, Str) then
        Bad.Add(R.Name + ': ' + Id);
    end;
    Id := '';
    Str := '';
    Fuzzy := False;
  end;

begin
  Root := RepoFolder;
  if Root = '' then
    Ignore('languages folder not found');
  Root := Root + LanguagesFolderName + PathDelim;
  Files := 0;
  Entries := 0;
  L := TStringList.Create;
  Bad := TStringList.Create;
  try
    if FindFirst(Root + '*.po', faAnyFile, R) = 0 then
      try
        repeat
          Inc(Files);
          L.LoadFromFile(Root + R.Name);
          Id := '';
          Str := '';
          Which := '';
          Fuzzy := False;
          NextFuzzy := False;
          for Line in L do
            if Line.StartsWith('#,') then
              NextFuzzy := NextFuzzy or (Pos('fuzzy', Line) > 0)
            else if Line.StartsWith('msgid ') then
            begin
              Check;
              Fuzzy := NextFuzzy;
              NextFuzzy := False;
              Which := 'id';
              Id := PoText(Line);
            end
            else if Line.StartsWith('msgstr ') then
            begin
              Which := 'str';
              Str := PoText(Line);
            end
            else if Line.StartsWith('"') then
            begin
              if Which = 'id' then
                Id := Id + PoText(Line)
              else if Which = 'str' then
                Str := Str + PoText(Line);
            end
            else
              Which := '';
          Check;
        until FindNext(R) <> 0;
      finally
        FindClose(R);
      end;
    AssertTrue('no .po files in ' + Root, Files > 0);
    AssertTrue('no entries read', Entries > 700);
    AssertEquals('translations the program would not use:' + LineEnding + Bad.Text, 0, Bad.Count);
  finally
    Bad.Free;
    L.Free;
  end;
end;

procedure TUILanguageTests.RightToLeftLanguages;
begin
  AssertTrue(IsRightToLeftLanguage('he-IL'));
  AssertTrue(IsRightToLeftLanguage('ar'));
  AssertTrue(IsRightToLeftLanguage('fa_IR.UTF-8'));
  AssertTrue(IsRightToLeftLanguage('az-Arab'));
  AssertFalse(IsRightToLeftLanguage('ku-Latn'));
  AssertFalse(IsRightToLeftLanguage('en-US'));
  AssertFalse(IsRightToLeftLanguage('ko-KR'));
  AssertFalse(IsRightToLeftLanguage('hea'));
  AssertFalse(IsRightToLeftLanguage(''));
end;

procedure TUILanguageTests.AvailableTranslationsFromEveryFolder;
begin
  Touch('a/openwp.ru.po');
  Touch('a/openwp.de.po');
  Touch('b/openwp.de.po');
  Touch('b/openwp.pt_BR.po');
  Touch('b/lclstrconsts.fr.po');
  Touch('b/openwp.pot');
  Touch('b/openwp.nl.po.bak');
  Touch('b/openwp.x.y.po');
  AssertEquals('de,pt_BR,ru', Joined(AvailableTranslations([FDir + 'a', FDir + 'b'], 'openwp')));
end;

procedure TUILanguageTests.AvailableTranslationsOfAnEmptyFolder;
begin
  AssertEquals('', Joined(AvailableTranslations([FDir + 'a'], 'openwp')));
  AssertEquals('', Joined(AvailableTranslations(nil, 'openwp')));
end;

procedure TUILanguageTests.ShippedTranslationsAreListed;
var
  Root: string;
begin
  Root := RepoFolder;
  if Root = '' then
    Ignore('languages folder not found');
  Root := Root + LanguagesFolderName;
  AssertEquals('de,es,fr,he,it,ko,nl,pl,pt_BR,ru,uk', Joined(AvailableTranslations([Root], 'openwp')));
end;

procedure TUILanguageTests.NativeNames;
begin
  AssertEquals('Deutsch', LanguageNativeName('de'));
  AssertEquals('English', LanguageNativeName('en'));
  AssertEquals('Français (CA)', LanguageNativeName('fr_CA'));
  AssertEquals('Português (Brasil)', LanguageNativeName('pt_BR'));
  AssertEquals('Português (Brasil)', LanguageNativeName('PT-br'));
  AssertEquals('Português', LanguageNativeName('pt'));
  AssertEquals('עברית', LanguageNativeName('he'));
  AssertEquals('한국어', LanguageNativeName('ko'));
  AssertEquals('xx', LanguageNativeName('xx'));
  AssertEquals('xx-YY', LanguageNativeName('xx_YY'));
end;

procedure TUILanguageTests.SortedLatinFirstThenByScript;
begin
  { The shipped languages: Nederlands moves up among the Latin names. }
  AssertEquals('de,es,fr,nl,ru,he,ko',
    Joined(SortedByNativeName(['de', 'es', 'fr', 'he', 'ko', 'nl', 'ru'])));
  { Greek, Cyrillic, Hebrew, Arabic, Thai, then the Chinese characters by
    code point (日 before 简), Korean last. }
  AssertEquals('it,el,uk,he,ar,th,ja,zh_CN,ko',
    Joined(SortedByNativeName(['ko', 'ja', 'zh_CN', 'th', 'ar', 'he', 'uk', 'el', 'it'])));
end;

procedure TUILanguageTests.SortingIgnoresAccents;
begin
  { Čeština among the C's (after Català), Español before Français, and
    Türkçe after Svenska; an unknown tag sorts by the tag itself. }
  AssertEquals('ca,cs,da,es,fr,sv,tr,xx',
    Joined(SortedByNativeName(['xx', 'tr', 'sv', 'fr', 'es', 'da', 'cs', 'ca'])));
  AssertEquals('pt,pt_BR', Joined(SortedByNativeName(['pt_BR', 'pt'])));
end;

procedure TUILanguageTests.SortingNothing;
begin
  AssertEquals('', Joined(SortedByNativeName(nil)));
  AssertEquals('de', Joined(SortedByNativeName(['de'])));
end;

initialization
  RegisterTest(TUILanguageTests);
end.
