unit UILanguage;

{ Which translation of the program's own text to use, and the check every
  translated string must pass.  Loading the chosen file needs LazUtils and is
  done in gui/uitranslation.pas, before any window is made.

  Translations are gettext .po files in a "languages" folder: the program's
  text in openwp.<language>.po, the LCL's (message box buttons and the like)
  in lclstrconsts.<language>.po.  The folder in the settings folder is looked
  in first, so a translator can try a file without touching the program, then
  the one next to the program.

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

function IsAuto(const S: string): Boolean;
begin
  Result := (Trim(S) = '') or SameText(Trim(S), 'auto');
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

function LanguageFolders: TStringArray;
var
  D: string;
begin
  Result := nil;
  for D in [AppDataFolder + LanguagesFolderName, ProgramFolder + LanguagesFolderName] do
    if DirectoryExists(D) then
      Result := Concat(Result, [IncludeTrailingPathDelimiter(D)]);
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

end.
