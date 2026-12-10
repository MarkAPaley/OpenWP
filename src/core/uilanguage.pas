unit UILanguage;

{ Which translation of the program's own text to use, and the check every
  translated string must pass.  Loading the chosen file needs LazUtils and is
  done in gui/uitranslation.pas, before any window is made.

  Translations are gettext .po files in a "languages" folder: the program's
  text in openwp.<language>.po, the LCL's (message box buttons and the like)
  in lclstrconsts.<language>.po.  The folder in the settings folder is looked
  in first, so a translator can try a file without touching the program, then
  the one next to the program, then (not on Windows) the installed one in
  <program folder>/../share/openwp/languages (~/.local/share/openwp for a
  program in ~/.local/bin, /usr/share/openwp for one in /usr/bin).

  The setting [Interface] Language chooses the language.  "auto" (or nothing)
  follows the computer: on Windows the user's locale; elsewhere the LANGUAGE
  list of the environment ("fr_CA:fr"), then LC_ALL, LC_MESSAGES and LANG.
  Any tag can be given instead ("de", "pt-BR"); "en" keeps the built-in
  English.  A tag with a region looks for that region's file first and then
  for the language alone: "pt-BR" tries openwp.pt_BR.po, then openwp.pt.po.
  English anywhere in the list stops the search, since English needs no
  file; a language without a file is passed over for the next one. }

{$I defines.inc}

interface

uses
  SysUtils;

const
  TranslationBaseName = 'openwp';
  LclTranslationBaseName = 'lclstrconsts';
  LanguagesFolderName = 'languages';

{ The file name parts to try for a tag, best first: "pt-BR" (or "pt_BR") ->
  ["pt_BR", "pt"]; "de" -> ["de"]; '' or "C" -> []. }
function TranslationSuffixes(const ATag: string): TStringArray;

{ The tags a LANGUAGE value lists ("fr_CA:fr:" -> ["fr-CA", "fr"]). }
function TagsFromLanguageList(const AList: string): TStringArray;

{ The tags to try for the setting, best first ("auto" asks the computer). }
function UILanguageTags(const ASetting: string): TStringArray;

{ The languages folders that exist, settings folder first. }
function LanguageFolders: TStringArray;

{ The file for the first of ATags that has one, as
  <folder>/<ABase>.<suffix>.po, and the suffix in ASuffix.  '' when English
  comes first or no tag has a file. }
function FindTranslation(const AFolders: TStringArray; const ABase: string;
  const ATags: TStringArray; out ASuffix: string): string;

{ The languages the program's text has a translation for, as file name
  suffixes ("de", "pt_BR"): every <ABase>.<suffix>.po in AFolders, sorted,
  each once. }
function AvailableTranslations(const AFolders: TStringArray;
  const ABase: string): TStringArray;

{ A language's name in that language, for choosing it: "de" -> "Deutsch",
  "pt-BR" or "pt_BR" -> "Português (Brasil)", "en" -> "English".  A language
  the table lacks gives its tag; an unknown region is put after the name:
  "fr_CA" -> "Français (CA)". }
function LanguageNativeName(const ATag: string): string;

{ ATags in the order a person looks for their language: names in the Latin
  alphabet first, alphabetically with accents ignored ("Español" among the
  E's, "Čeština" among the C's), then names in other scripts in Unicode
  order, which keeps each script together (Greek, Cyrillic, Hebrew,
  Arabic, Devanagari, Thai, Chinese characters (Japanese and Chinese names
  by code point), Korean), each
  by LanguageNativeName. }
function SortedByNativeName(const ATags: TStringArray): TStringArray;

{ True for a language written right to left: "he-IL", "ar", "fa_IR",
  "az-Arab"; a script subtag decides when there is one ("ku-Latn" is not). }
function IsRightToLeftLanguage(const ATag: string): Boolean;

{ True when ATranslation takes the same Format arguments as AOriginal: the
  same argument numbers with the same conversions, in any order (explicit
  indexes, "%1:s", may reorder them).  A translation that fails is not used,
  so a mistake in a .po file cannot make Format raise.  When AOriginal is no
  Format string at all (a bare "150%"), any translation passes. }
function FormatArgsMatch(const AOriginal, ATranslation: string): Boolean;

implementation

uses
  Classes, Settings, SystemLocale;

function AvailableTranslations(const AFolders: TStringArray;
  const ABase: string): TStringArray;
var
  List: TStringList;
  Folder, Name, Suffix: string;
  R: TSearchRec;
begin
  List := TStringList.Create;
  try
    List.Sorted := True;
    List.Duplicates := dupIgnore;
    List.CaseSensitive := False;
    for Folder in AFolders do
      if FindFirst(IncludeTrailingPathDelimiter(Folder) + ABase + '.*.po', faAnyFile, R) = 0 then
      try
        repeat
          Name := R.Name;
          if (R.Attr and faDirectory) <> 0 then
            Continue;
          { <base>.<suffix>.po: the suffix is what lies between. }
          Suffix := Copy(Name, Length(ABase) + 2, Length(Name) - Length(ABase) - 4);
          if (Suffix <> '') and (Pos('.', Suffix) = 0) and
            SameText(Copy(Name, 1, Length(ABase) + 1), ABase + '.') and
            SameText(ExtractFileExt(Name), '.po') then
            List.Add(Suffix);
        until FindNext(R) <> 0;
      finally
        FindClose(R);
      end;
    Result := List.ToStringArray;
  finally
    List.Free;
  end;
end;

function FindTranslation(const AFolders: TStringArray; const ABase: string;
  const ATags: TStringArray; out ASuffix: string): string;
var
  Tag, Suffix, Folder, F: string;
  Suffixes: TStringArray;
begin
  Result := '';
  ASuffix := '';
  for Tag in ATags do
  begin
    Suffixes := TranslationSuffixes(Tag);
    if Suffixes = nil then
      Continue;
    if Suffixes[High(Suffixes)] = 'en' then
      Exit;
    for Suffix in Suffixes do
      for Folder in AFolders do
      begin
        F := IncludeTrailingPathDelimiter(Folder) + ABase + '.' + Suffix + '.po';
        if FileExists(F) then
        begin
          ASuffix := Suffix;
          Exit(F);
        end;
      end;
  end;
end;

{ The sort key of a name: Latin letters lower case and without accents
  (ß -> ss, æ -> ae); anything else as it is. }
function FoldedName(const AName: UnicodeString): UnicodeString;
const
  { Each accented letter, upper and lower case, and what it sorts as. }
  Folds: array[0..24, 0..1] of UnicodeString = (
    ('ÀÁÂÃÄÅĀĂĄàáâãäåāăą', 'a'), ('ÇĆĈĊČçćĉċč', 'c'), ('ĎĐďđ', 'd'),
    ('ÈÉÊËĒĔĖĘĚèéêëēĕėęě', 'e'), ('ĜĞĠĢĝğġģ', 'g'), ('ĤĦĥħ', 'h'),
    ('ÌÍÎÏĨĪĬĮİìíîïĩīĭįı', 'i'), ('Ĵĵ', 'j'), ('Ķķ', 'k'), ('ĹĻĽĿŁĺļľŀł', 'l'),
    ('ÑŃŅŇñńņň', 'n'), ('ÒÓÔÕÖØŌŎŐòóôõöøōŏő', 'o'), ('ŔŖŘŕŗř', 'r'),
    ('ŚŜŞŠȘśŝşšș', 's'), ('ŢŤŦȚţťŧț', 't'), ('ÙÚÛÜŨŪŬŮŰŲùúûüũūŭůűų', 'u'),
    ('Ŵŵ', 'w'), ('ÝŶŸýÿŷ', 'y'), ('ŹŻŽźżž', 'z'), ('ß', 'ss'), ('Ææ', 'ae'),
    ('Œœ', 'oe'), ('Þþ', 'th'), ('Ðð', 'd'), ('Ơơ', 'o'));
var
  I, J: Integer;
  C: WideChar;
  Done: Boolean;
begin
  Result := '';
  for I := 1 to Length(AName) do
  begin
    C := AName[I];
    if C in ['A'..'Z'] then
    begin
      Result := Result + WideChar(Ord(C) + 32);
      Continue;
    end;
    Done := False;
    if Ord(C) >= $C0 then
      for J := Low(Folds) to High(Folds) do
        if Pos(C, Folds[J, 0]) > 0 then
        begin
          Result := Result + Folds[J, 1];
          Done := True;
          Break;
        end;
    if not Done then
      Result := Result + C;
  end;
end;

{ Negative when A comes before B (see SortedByNativeName). }
function CompareNativeNames(const A, B: UnicodeString): Integer;
var
  LatinA, LatinB: Boolean;
  FA, FB: UnicodeString;
begin
  { A name is in the Latin alphabet when its first letter is (Latin
    letters end at U+024F). }
  LatinA := (A <> '') and (Ord(A[1]) < $250);
  LatinB := (B <> '') and (Ord(B[1]) < $250);
  if LatinA <> LatinB then
    if LatinA then
      Exit(-1)
    else
      Exit(1);
  FA := FoldedName(A);
  FB := FoldedName(B);
  { Code point order keeps each other script's names together; a tie
    after folding ("Ελληνικά" has none, but "Dansk"/"dansk" would) falls
    back to the names themselves. }
  if FA < FB then
    Result := -1
  else if FA > FB then
    Result := 1
  else if A < B then
    Result := -1
  else if A > B then
    Result := 1
  else
    Result := 0;
end;

{ The arguments S's Format specifiers take, as sorted "index:conversion"
  lines; False when a specifier is malformed.  Each specifier is
  %[index:][-][width][.precision]type, where width and precision may be "*"
  (which takes an argument of its own); "%%" is a percent sign. }
function FormatArgs(const S: string; out AArgs: string): Boolean;
var
  List: TStringList;
  I, N, Next, Index: Integer;

  function Digits: string;
  begin
    Result := '';
    while (I <= N) and (S[I] in ['0'..'9']) do
    begin
      Result := Result + S[I];
      Inc(I);
    end;
  end;

  procedure Star;
  begin
    if (I <= N) and (S[I] = '*') then
    begin
      List.Add(IntToStr(Next) + ':*');
      Inc(Next);
      Inc(I);
    end
    else
      Digits;
  end;

var
  D: string;
begin
  Result := True;
  AArgs := '';
  List := TStringList.Create;
  try
    List.Sorted := True;
    List.Duplicates := dupIgnore;
    N := Length(S);
    Next := 0;
    I := 1;
    while I <= N do
    begin
      if S[I] <> '%' then
      begin
        Inc(I);
        Continue;
      end;
      Inc(I);
      if (I <= N) and (S[I] = '%') then
      begin
        Inc(I);
        Continue;
      end;
      Index := -1;
      D := Digits;
      if (D <> '') and (I <= N) and (S[I] = ':') then
      begin
        Index := StrToInt(D);
        Inc(I);
        D := '';
      end;
      if D = '' then
      begin
        if (I <= N) and (S[I] = '-') then
          Inc(I);
        Star;
      end;
      if (I <= N) and (S[I] = '.') then
      begin
        Inc(I);
        Star;
      end;
      if (I > N) or not (LowerCase(S[I]) in ['d', 'u', 'e', 'f', 'g', 'n', 'm', 'p', 's', 'x']) then
        Exit(False);
      if Index >= 0 then
        Next := Index;
      List.Add(IntToStr(Next) + ':' + LowerCase(S[I]));
      Inc(Next);
      Inc(I);
    end;
    AArgs := List.Text;
  finally
    List.Free;
  end;
end;

function FormatArgsMatch(const AOriginal, ATranslation: string): Boolean;
var
  A, B: string;
begin
  A := '';
  B := '';
  { English that is no Format string ("150%):") is never given to Format,
    so any translation of it is safe. }
  if not FormatArgs(AOriginal, A) then
    Exit(True);
  Result := FormatArgs(ATranslation, B) and (A = B);
end;

function IsAuto(const S: string): Boolean;
begin
  Result := (Trim(S) = '') or SameText(Trim(S), 'auto');
end;

function IsRightToLeftLanguage(const ATag: string): Boolean;
const
  RtlLanguages: array[0..14] of string = ('ar', 'arc', 'ckb', 'dv', 'fa', 'he',
    'iw', 'ks', 'nqo', 'ps', 'sd', 'syr', 'ug', 'ur', 'yi');
  RtlScripts: array[0..5] of string = ('arab', 'hebr', 'thaa', 'syrc', 'nkoo', 'adlm');
var
  Parts: TStringArray;
  P, L: string;
begin
  Parts := LowerCase(StringReplace(Trim(ATag), '_', '-', [rfReplaceAll])).Split(['-', '.', '@']);
  if Length(Parts) = 0 then
    Exit(False);
  for P in Copy(Parts, 1, MaxInt) do
    if Length(P) = 4 then
    begin
      for L in RtlScripts do
        if P = L then
          Exit(True);
      Exit(False);
    end;
  for L in RtlLanguages do
    if Parts[0] = L then
      Exit(True);
  Result := False;
end;

function LanguageFolders: TStringArray;
var
  Candidates: TStringArray;
  D: string;
begin
  Candidates := [AppDataFolder + LanguagesFolderName, ProgramFolder + LanguagesFolderName];
  {$IFNDEF MSWINDOWS}
  { An installed program keeps its data apart from itself: ~/.local/bin
    with ~/.local/share/openwp, /usr/bin with /usr/share/openwp. }
  Candidates := Concat(Candidates, [ExpandFileName(ProgramFolder + '..' + PathDelim +
    'share' + PathDelim + 'openwp' + PathDelim + LanguagesFolderName)]);
  {$ENDIF}
  Result := nil;
  for D in Candidates do
    if DirectoryExists(D) then
      Result := Concat(Result, [IncludeTrailingPathDelimiter(D)]);
end;

function LanguageNativeName(const ATag: string): string;
const
  { Tag and name; a tag with a region comes before its language. }
  Names: array[0..33, 0..1] of UnicodeString = (
    ('ar', 'العربية'), ('ca', 'Català'), ('cs', 'Čeština'), ('da', 'Dansk'),
    ('de', 'Deutsch'), ('el', 'Ελληνικά'), ('en', 'English'),
    ('es', 'Español'), ('fa', 'فارسی'), ('fi', 'Suomi'), ('fr', 'Français'),
    ('he', 'עברית'), ('hi', 'हिन्दी'), ('hu', 'Magyar'), ('id', 'Bahasa Indonesia'),
    ('it', 'Italiano'), ('ja', '日本語'), ('ko', '한국어'), ('nb', 'Norsk bokmål'),
    ('nl', 'Nederlands'), ('pl', 'Polski'), ('pt-BR', 'Português (Brasil)'),
    ('pt', 'Português'), ('ro', 'Română'), ('ru', 'Русский'), ('sk', 'Slovenčina'),
    ('sv', 'Svenska'), ('th', 'ไทย'), ('tr', 'Türkçe'), ('uk', 'Українська'),
    ('vi', 'Tiếng Việt'), ('zh-CN', '简体中文'), ('zh-TW', '繁體中文'), ('zh', '中文'));
var
  Tag, Lang, Region: string;
  I: Integer;
begin
  Tag := StringReplace(Trim(ATag), '_', '-', [rfReplaceAll]);
  for I := Low(Names) to High(Names) do
    if SameText(Tag, string(Names[I, 0])) then
      Exit(UTF8Encode(Names[I, 1]));
  Lang := Tag;
  Region := '';
  if Pos('-', Tag) > 0 then
  begin
    Lang := Copy(Tag, 1, Pos('-', Tag) - 1);
    Region := Copy(Tag, Pos('-', Tag) + 1, MaxInt);
  end;
  for I := Low(Names) to High(Names) do
    if SameText(Lang, string(Names[I, 0])) then
    begin
      Result := UTF8Encode(Names[I, 1]);
      if Region <> '' then
        Result := Result + ' (' + Region + ')';
      Exit;
    end;
  Result := Tag;
end;

function SortedByNativeName(const ATags: TStringArray): TStringArray;
var
  Names: array of UnicodeString;
  I, J: Integer;
  T: string;
  N: UnicodeString;
begin
  Result := Copy(ATags, 0, Length(ATags));
  Names := nil;
  SetLength(Names, Length(Result));
  for I := 0 to High(Result) do
    Names[I] := UTF8Decode(LanguageNativeName(Result[I]));
  { Insertion sort: the list is a few dozen at most. }
  for I := 1 to High(Result) do
  begin
    T := Result[I];
    N := Names[I];
    J := I - 1;
    while (J >= 0) and (CompareNativeNames(Names[J], N) > 0) do
    begin
      Result[J + 1] := Result[J];
      Names[J + 1] := Names[J];
      Dec(J);
    end;
    Result[J + 1] := T;
    Names[J + 1] := N;
  end;
end;

function TagsFromLanguageList(const AList: string): TStringArray;
var
  Parts: TStringArray;
  P, Tag: string;
begin
  Result := nil;
  Parts := AList.Split([':']);
  for P in Parts do
  begin
    Tag := LocaleLanguageTag(P);
    if Tag <> '' then
      Result := Concat(Result, [Tag]);
  end;
end;

function TranslationSuffixes(const ATag: string): TStringArray;
var
  Tag: string;
begin
  Tag := LocaleLanguageTag(StringReplace(Trim(ATag), '-', '_', [rfReplaceAll]));
  Result := nil;
  if Tag = '' then
    Exit;
  if Pos('-', Tag) > 0 then
    Result := [StringReplace(Tag, '-', '_', []), Copy(Tag, 1, Pos('-', Tag) - 1)]
  else
    Result := [Tag];
end;

function UILanguageTags(const ASetting: string): TStringArray;
var
  Sys: string;
begin
  if not IsAuto(ASetting) then
    Exit([Trim(ASetting)]);
  Result := nil;
  Sys := SystemLanguageTag;
  {$IFNDEF MSWINDOWS}
  { gettext reads LANGUAGE only when there is a locale at all. }
  if Sys <> '' then
    Result := TagsFromLanguageList(GetEnvironmentVariable('LANGUAGE'));
  {$ENDIF}
  if Sys <> '' then
    Result := Concat(Result, [Sys]);
end;

end.
