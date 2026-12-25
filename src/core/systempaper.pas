unit SystemPaper;

{ The paper the computer is set up for, used when the settings file does
  not name one ([Page] DefaultPaper empty or "auto").

  Windows: the paper chosen in the Region settings (GetLocaleInfo with
  LOCALE_IPAPERSIZE); Wine answers from its own locale.
  Elsewhere: libpaper's PAPERSIZE variable, then the country of the paper
  locale (LC_ALL, LC_PAPER, then LANG): the few countries that use Letter
  get Letter, every other country A4.  The system-wide /etc/papersize is
  read only when the locale names no country ("C", "POSIX"): the locale is
  the user's own (the desktop's Region "Formats" setting changes LC_PAPER),
  the file is set once for the whole computer.

  The answer is "letter", "a4", "legal", or '' when nothing says. }

{$I defines.inc}

interface

{ The paper the computer is set up for, or ''. }
function SystemPaperName: string;

{ The paper for a locale name such as "en_GB.UTF-8" or "fr_CA@euro":
  "letter" for the Letter countries, "a4" for any other country, '' when the
  name has no country ("C", "POSIX", ""). }
function PaperForLocale(const ALocale: string): string;

{ A paper name as libpaper writes it ("a4", "Letter", "legal"), as one of
  ours; '' for any other paper. }
function KnownPaperName(const AName: string): string;

implementation

uses
  {$IFDEF MSWINDOWS}Windows,{$ELSE}OwnedObjects,{$ENDIF} SysUtils, Classes;

const
  { Where Letter is the usual paper.  Every other country uses A4. }
  LetterCountries: array[0..13] of string = ('US', 'CA', 'MX', 'PR', 'PH',
    'CO', 'CL', 'VE', 'CR', 'GT', 'PA', 'SV', 'NI', 'DO');

function KnownPaperName(const AName: string): string;
var
  N: string;
begin
  N := LowerCase(Trim(AName));
  if (N = 'letter') or (N = 'a4') or (N = 'legal') then
    Result := N
  else
    Result := '';
end;

function PaperForLocale(const ALocale: string): string;
var
  Country: string;
  I, P: Integer;
begin
  Result := '';
  Country := ALocale;
  P := Pos('.', Country);
  if P > 0 then
    Country := Copy(Country, 1, P - 1);
  P := Pos('@', Country);
  if P > 0 then
    Country := Copy(Country, 1, P - 1);
  P := Pos('_', Country);
  if P = 0 then
    Exit;
  Country := UpperCase(Trim(Copy(Country, P + 1, MaxInt)));
  if Country = '' then
    Exit;
  for I := 0 to High(LetterCountries) do
    if Country = LetterCountries[I] then
      Exit('letter');
  Result := 'a4';
end;

{$IFDEF MSWINDOWS}
const
  LOCALE_IPAPERSIZE_ = $100A;

function SystemPaperName: string;
var
  Buf: array[0..15] of WideChar;
begin
  Result := '';
  Buf[0] := #0;
  if GetLocaleInfoW(LOCALE_USER_DEFAULT, LOCALE_IPAPERSIZE_, @Buf[0], Length(Buf)) = 0 then
    Exit;
  case StrToIntDef(UTF8Encode(UnicodeString(PWideChar(@Buf[0]))), 0) of
    1: Result := 'letter';
    5: Result := 'legal';
    9: Result := 'a4';
  end;
end;
{$ELSE}
{ The first paper named in a libpaper file, or ''. }
function PaperFromFile(const AFileName: string): string;
var
  L: TStringList;
  LOwner: specialize TOwned<TStringList>;
  I: Integer;
  S: string;
begin
  Result := '';
  if not FileExists(AFileName) then
    Exit;
  L := LOwner.Own(TStringList.Create);
  try
    L.LoadFromFile(AFileName);
  except
    Exit;
  end;
  for I := 0 to L.Count - 1 do
  begin
    S := Trim(L[I]);
    if (S <> '') and (S[1] <> '#') then
      Exit(KnownPaperName(S));
  end;
end;

function SystemPaperName: string;
var
  Loc: string;
begin
  Result := KnownPaperName(GetEnvironmentVariable('PAPERSIZE'));
  if Result <> '' then
    Exit;
  Loc := GetEnvironmentVariable('LC_ALL');
  if Loc = '' then
    Loc := GetEnvironmentVariable('LC_PAPER');
  if Loc = '' then
    Loc := GetEnvironmentVariable('LANG');
  Result := PaperForLocale(Loc);
  if Result = '' then
    Result := PaperFromFile('/etc/papersize');
end;
{$ENDIF}

end.
