unit SmartQuotes;

{ Smart quotes: the typographic quotation mark a straight one (" or ')
  stands for, from the character before it and the language of the text.

  The rule.  After the start of a paragraph, a space, an opening bracket, a
  dash or an opening quotation mark, a quote opens; anywhere else it closes.
  A ' after a letter or digit is an apostrophe (U+2019, also the English
  closing single quote), as in "don't" and "the 1990's".  An apostrophe at
  the start of a word ('tis, '90s) cannot be told from an opening quote and
  comes out as one, as in other word processors.

  The marks follow the language: English and the languages that use its
  marks get “…” and ‘…’; German „…“ and ‚…‘; French, Italian, Spanish,
  Russian and Ukrainian «…» with their own inner marks; Polish „…” and «…».
  No spaces are added inside French guillemets.

  Straighten turns every quotation mark back into " or '. }

{$I defines.inc}

interface

type
  TQuoteStyle = record
    OpenDouble, CloseDouble, OpenSingle, CloseSingle: WideChar;
  end;

const
  ApostropheChar = WideChar($2019);

{ The marks for a language tag ("en-US", "de", "pt-BR"); English marks for
  any language not listed. }
function QuoteStyleFor(const ALanguage: UnicodeString): TQuoteStyle;

{ The mark a straight quote (" or ') typed after ABefore (0 at the start of
  a paragraph) stands for.  Any other character comes back unchanged. }
function SmartQuote(AStraight: WideChar; ABefore: Cardinal; const AStyle: TQuoteStyle): WideChar;

{ The straight quote a quotation mark stands for (" or '), or #0 when C is
  not one.  The apostrophe counts as a single quote. }
function StraightQuote(C: Cardinal): WideChar;

implementation

function IsLetterOrDigit(C: Cardinal): Boolean;
begin
  { Close enough for the choice it makes: the ASCII letters and digits,
    and every letter-bearing block above them (accents, Greek, Cyrillic,
    Hebrew and on), but not the general punctuation block. }
  case C of
    Ord('0')..Ord('9'), Ord('A')..Ord('Z'), Ord('a')..Ord('z'),
    $C0..$D6, $D8..$F6, $F8..$1FFF, $3040..$9FFF, $AC00..$D7AF:
      Result := True;
  else
    Result := False;
  end;
end;

{ True after a character a quote opens after.  Which marks open depends on
  the language: German closes with “ and ‘, which open in English. }
function IsOpeningContext(C: Cardinal; const AStyle: TQuoteStyle): Boolean;
begin
  if (C = Ord(AStyle.OpenDouble)) or (C = Ord(AStyle.OpenSingle)) then
    Exit(True);
  case C of
    0,                                    { start of the paragraph }
    $09, $20, $A0, $2000..$200A, $202F, $205F, $3000,     { spaces }
    Ord('('), Ord('['), Ord('{'), Ord('<'),
    $2013, $2014:                         { en and em dash }
      Result := True;
  else
    Result := False;
  end;
end;

function SmartQuote(AStraight: WideChar; ABefore: Cardinal; const AStyle: TQuoteStyle): WideChar;
begin
  Result := AStraight;
  if AStraight = '"' then
  begin
    if IsOpeningContext(ABefore, AStyle) then
      Result := AStyle.OpenDouble
    else
      Result := AStyle.CloseDouble;
  end
  else if AStraight = '''' then
  begin
    if IsOpeningContext(ABefore, AStyle) then
      Result := AStyle.OpenSingle
    else if IsLetterOrDigit(ABefore) then
      Result := ApostropheChar
    else
      Result := AStyle.CloseSingle;
  end;
end;

function StraightQuote(C: Cardinal): WideChar;
begin
  case C of
    $22, $201C, $201D, $201E, $201F, $00AB, $00BB:
      Result := '"';
    $27, $2018, $2019, $201A, $201B, $2039, $203A:
      Result := '''';
  else
    Result := #0;
  end;
end;

function Style(AOD, ACD, AOS, ACS: Word): TQuoteStyle;
begin
  Result.OpenDouble := WideChar(AOD);
  Result.CloseDouble := WideChar(ACD);
  Result.OpenSingle := WideChar(AOS);
  Result.CloseSingle := WideChar(ACS);
end;

function QuoteStyleFor(const ALanguage: UnicodeString): TQuoteStyle;
var
  L: UnicodeString;
  I: Integer;
begin
  { The primary language: "de-CH" -> "de". }
  L := LowerCase(ALanguage);
  I := Pos('-', L);
  if I = 0 then
    I := Pos('_', L);
  if I > 0 then
    L := Copy(L, 1, I - 1);
  if L = 'de' then
    Result := Style($201E, $201C, $201A, $2018)           { „…“ ‚…‘ }
  else if (L = 'fr') or (L = 'it') or (L = 'es') then
    Result := Style($00AB, $00BB, $201C, $201D)           { «…» “…” }
  else if (L = 'ru') or (L = 'uk') then
    Result := Style($00AB, $00BB, $201E, $201C)           { «…» „…“ }
  else if L = 'pl' then
    Result := Style($201E, $201D, $00AB, $00BB)           { „…” «…» }
  else
    Result := Style($201C, $201D, $2018, $2019);          { “…” ‘…’ }
end;

end.
