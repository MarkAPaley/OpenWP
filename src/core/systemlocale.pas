unit SystemLocale;

{ Defaults taken from the computer's region, used when the settings file does
  not set them (see also SystemPaper for the paper):

  * the language new documents are tagged with ("en-GB"): on Windows the
    user's locale, elsewhere LC_ALL, LC_MESSAGES, then LANG;
  * the spelling dictionary to fall back on: the one for that language;
  * the date format of Insert > Date, with month and day names in the
    region's language.  Windows has a long date format of its own (used
    without the weekday; the US keeps "December 1, 2026", see
    SystemDateFormat); the C library has none, so elsewhere the pattern
    comes from a short table by language and the names from LC_TIME.

  Each function returns '' when the computer does not say. }

{$I defines.inc}

interface

uses
  SysUtils, Classes;

{ The language tag ("en-GB") for a locale name such as "en_GB.UTF-8" or
  "sr_RS@latin"; '' for "C", "POSIX" or "". }
function LocaleLanguageTag(const ALocale: string): string;

{ The language tag of the computer's region, or ''. }
function SystemLanguageTag: string;

{ The dictionary in ANames (as "en_GB=<path>" pairs) for a language tag: the
  exact one ("en-GB" -> en_GB), else en_US for English, else the first of the
  same language; '' when none is. }
function DictionaryForTag(const ATag: string; ANames: TStrings): string;

{ A Windows long date format without its weekday:
  "dddd, MMMM d, yyyy" -> "MMMM d, yyyy". }
function WithoutWeekday(const AFormat: string): string;

{ The date pattern used for a locale name ("de_DE.UTF-8" -> "d. mmmm yyyy"),
  or '' when the name has no language. }
function DatePatternForLocale(const ALocale: string): string;

{ The region's date format for Insert > Date, or ''. }
function SystemDateFormat: string;

{ DefaultFormatSettings with the month and day names in the region's
  language (on Windows they already are). }
function RegionFormatSettings: TFormatSettings;

implementation

{$IFDEF MSWINDOWS}
uses
  Windows;
{$ENDIF}

function LocaleParts(const ALocale: string; out ALang, ACountry: string): Boolean;
var
  S: string;
  P: Integer;
begin
  S := Trim(ALocale);
  P := Pos('.', S);
  if P > 0 then
    S := Copy(S, 1, P - 1);
  P := Pos('@', S);
  if P > 0 then
    S := Copy(S, 1, P - 1);
  P := Pos('_', S);
  if P > 0 then
  begin
    ALang := LowerCase(Copy(S, 1, P - 1));
    ACountry := UpperCase(Copy(S, P + 1, MaxInt));
  end
  else
  begin
    ALang := LowerCase(S);
    ACountry := '';
  end;
  Result := (ALang <> '') and (ALang <> 'c') and (ALang <> 'posix');
end;

function LocaleLanguageTag(const ALocale: string): string;
var
  Lang, Country: string;
begin
  Result := '';
  if not LocaleParts(ALocale, Lang, Country) then
    Exit;
  Result := Lang;
  if Country <> '' then
    Result := Result + '-' + Country;
end;

{ The first of the variables that is set. }
function FirstEnv(const ANames: array of string): string;
var
  I: Integer;
begin
  Result := '';
  for I := 0 to High(ANames) do
  begin
    Result := SysUtils.GetEnvironmentVariable(ANames[I]);
    if Result <> '' then
      Exit;
  end;
end;

{$IFDEF MSWINDOWS}
const
  LOCALE_SISO639LANGNAME_ = $59;
  LOCALE_SISO3166CTRYNAME_ = $5A;

{ Asked for in UTF-16 and converted here: the RTL's own copies (LongDateFormat,
  LongMonthNames) are read in the ANSI code page before the program switches
  to UTF-8, and its LongDateFormat has the date separator turned into "/". }
function LocaleInfo(AType: LCTYPE): string;
var
  Buf: array[0..127] of WideChar;
begin
  Result := '';
  Buf[0] := #0;
  if GetLocaleInfoW(LOCALE_USER_DEFAULT, AType, @Buf[0], Length(Buf)) > 0 then
    Result := UTF8Encode(UnicodeString(PWideChar(@Buf[0])));
end;

function SystemLanguageTag: string;
var
  Lang, Country: string;
begin
  Lang := LowerCase(LocaleInfo(LOCALE_SISO639LANGNAME_));
  Country := UpperCase(LocaleInfo(LOCALE_SISO3166CTRYNAME_));
  Result := Lang;
  if (Lang <> '') and (Country <> '') then
    Result := Lang + '-' + Country;
end;
{$ELSE}
function SystemLanguageTag: string;
begin
  Result := LocaleLanguageTag(FirstEnv(['LC_ALL', 'LC_MESSAGES', 'LANG']));
end;
{$ENDIF}

function DictionaryForTag(const ATag: string; ANames: TStrings): string;
var
  Lang, Country, N: string;
  I, P: Integer;
begin
  Result := '';
  P := Pos('-', ATag);
  if P > 0 then
  begin
    Lang := LowerCase(Copy(ATag, 1, P - 1));
    Country := UpperCase(Copy(ATag, P + 1, MaxInt));
  end
  else
  begin
    Lang := LowerCase(ATag);
    Country := '';
  end;
  if Lang = '' then
    Exit;
  if (Country <> '') and (ANames.IndexOfName(Lang + '_' + Country) >= 0) then
    Exit(Lang + '_' + Country);
  if (Lang = 'en') and (ANames.IndexOfName('en_US') >= 0) then
    Exit('en_US');
  for I := 0 to ANames.Count - 1 do
  begin
    N := ANames.Names[I];
    if (LowerCase(N) = Lang) or (LowerCase(Copy(N, 1, Length(Lang) + 1)) = Lang + '_') then
      Exit(N);
  end;
end;

function WithoutWeekday(const AFormat: string): string;
var
  I, J: Integer;
  InQuote: Char;
begin
  Result := '';
  InQuote := #0;
  I := 1;
  while I <= Length(AFormat) do
  begin
    if InQuote <> #0 then
    begin
      if AFormat[I] = InQuote then
        InQuote := #0;
      Result := Result + AFormat[I];
      Inc(I);
    end
    else if AFormat[I] in ['''', '"'] then
    begin
      InQuote := AFormat[I];
      Result := Result + AFormat[I];
      Inc(I);
    end
    else if AFormat[I] in ['d', 'D'] then
    begin
      J := I;
      while (J <= Length(AFormat)) and (AFormat[J] in ['d', 'D']) do
        Inc(J);
      if (J - I = 3) or (J - I = 4) then
      begin
        { The weekday goes, with the comma and spaces after it. }
        while (J <= Length(AFormat)) and (AFormat[J] in [',', ' ']) do
          Inc(J);
      end
      else
        Result := Result + Copy(AFormat, I, J - I);
      I := J;
    end
    else
    begin
      Result := Result + AFormat[I];
      Inc(I);
    end;
  end;
  { A weekday at the end leaves its separator behind. }
  Result := Trim(Result);
  while (Result <> '') and (Result[Length(Result)] in [',', ' ']) do
    SetLength(Result, Length(Result) - 1);
end;

function DatePatternForLocale(const ALocale: string): string;
var
  Lang, Country: string;
begin
  Result := '';
  if not LocaleParts(ALocale, Lang, Country) then
    Exit;
  if Lang = 'en' then
  begin
    if (Country = '') or (Country = 'US') or (Country = 'PH') or (Country = 'CA') then
      Result := 'mmmm d, yyyy'
    else
      Result := 'd mmmm yyyy';
  end
  else if (Lang = 'de') or (Lang = 'da') or (Lang = 'nb') or (Lang = 'nn') or
    (Lang = 'no') or (Lang = 'fi') or (Lang = 'cs') or (Lang = 'sk') or
    (Lang = 'sl') or (Lang = 'hr') or (Lang = 'sr') or (Lang = 'bs') or
    (Lang = 'et') or (Lang = 'is') or (Lang = 'fo') then
    Result := 'd. mmmm yyyy'
  else if (Lang = 'es') or (Lang = 'pt') or (Lang = 'gl') then
    Result := 'd "de" mmmm "de" yyyy'
  else if (Lang = 'zh') or (Lang = 'ja') then
    Result := 'yyyy"年"m"月"d"日"'
  else if Lang = 'ko' then
    Result := 'yyyy"년" m"월" d"일"'
  else if Lang = 'hu' then
    Result := 'yyyy. mmmm d.'
  else
    Result := 'd mmmm yyyy';
end;

{$IFDEF MSWINDOWS}
const
  LOCALE_SLONGDATE_ = $20;
  LOCALE_SDAYNAME1_ = $2A;          { Monday }
  LOCALE_SABBREVDAYNAME1_ = $31;
  LOCALE_SMONTHNAME1_ = $38;
  LOCALE_SABBREVMONTHNAME1_ = $44;
  { "1 grudnia", not "1 grudzień": a date always has the day before the month. }
  LOCALE_RETURN_GENITIVE_NAMES_ = $10000000;

function SystemDateFormat: string;
begin
  { Wine's US long date is "MMMM dd, yyyy" (December 01); Windows' own and the
    program's are "December 1". }
  if SystemLanguageTag = 'en-US' then
    Exit('mmmm d, yyyy');
  Result := WithoutWeekday(LocaleInfo(LOCALE_SLONGDATE_));
end;

function RegionFormatSettings: TFormatSettings;
var
  I, W: Integer;
  S: string;
begin
  Result := DefaultFormatSettings;
  for I := 1 to 12 do
  begin
    S := LocaleInfo((LOCALE_SMONTHNAME1_ + I - 1) or LOCALE_RETURN_GENITIVE_NAMES_);
    if S = '' then
      S := LocaleInfo(LOCALE_SMONTHNAME1_ + I - 1);
    if S <> '' then
      Result.LongMonthNames[I] := S;
    S := LocaleInfo(LOCALE_SABBREVMONTHNAME1_ + I - 1);
    if S <> '' then
      Result.ShortMonthNames[I] := S;
  end;
  for I := 1 to 7 do
  begin
    { The RTL counts from Sunday, Windows from Monday. }
    W := (I + 5) mod 7;
    S := LocaleInfo(LOCALE_SDAYNAME1_ + W);
    if S <> '' then
      Result.LongDayNames[I] := S;
    S := LocaleInfo(LOCALE_SABBREVDAYNAME1_ + W);
    if S <> '' then
      Result.ShortDayNames[I] := S;
  end;
end;
{$ELSE}
function SystemDateFormat: string;
begin
  Result := DatePatternForLocale(FirstEnv(['LC_ALL', 'LC_TIME', 'LANG']));
end;

{$IFDEF LINUX}
{ glibc's nl_langinfo items (category shl 16 + index). }
const
  LC_CTYPE_ = 0;
  LC_TIME_ = 2;
  CODESET_ = 14;
  ABDAY_1_ = $20000;
  DAY_1_ = $20007;
  ABMON_1_ = $2000E;
  MON_1_ = $2001A;

function setlocale(ACategory: Integer; ALocale: PAnsiChar): PAnsiChar; cdecl;
  external 'c' name 'setlocale';
function nl_langinfo(AItem: Integer): PAnsiChar; cdecl; external 'c' name 'nl_langinfo';

function LangInfo(AItem: Integer): string;
var
  P: PAnsiChar;
begin
  P := nl_langinfo(AItem);
  if P = nil then
    Result := ''
  else
    Result := StrPas(P);
end;

function RegionFormatSettings: TFormatSettings;
var
  I: Integer;
  S: string;
begin
  Result := DefaultFormatSettings;
  setlocale(LC_CTYPE_, '');
  setlocale(LC_TIME_, '');
  { Only UTF-8 names can be used as they are. }
  S := UpperCase(StringReplace(LangInfo(CODESET_), '-', '', [rfReplaceAll]));
  if S <> 'UTF8' then
    Exit;
  for I := 1 to 12 do
  begin
    S := LangInfo(MON_1_ + I - 1);
    if S <> '' then
      Result.LongMonthNames[I] := S;
    S := LangInfo(ABMON_1_ + I - 1);
    if S <> '' then
      Result.ShortMonthNames[I] := S;
  end;
  for I := 1 to 7 do
  begin
    S := LangInfo(DAY_1_ + I - 1);
    if S <> '' then
      Result.LongDayNames[I] := S;
    S := LangInfo(ABDAY_1_ + I - 1);
    if S <> '' then
      Result.ShortDayNames[I] := S;
  end;
end;
{$ELSE}
function RegionFormatSettings: TFormatSettings;
begin
  Result := DefaultFormatSettings;
end;
{$ENDIF}
{$ENDIF}

end.
