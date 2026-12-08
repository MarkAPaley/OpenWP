unit SpecialChars;

{ The characters offered by Insert > Special character: a short list chosen
  for writing (dashes, quotation marks, legal and trade marks, currency,
  maths, fractions, arrows, Greek, shapes and letters not on an English
  keyboard), each with its English name, in groups.  No Unicode name table:
  the list is small enough to read through, and every character on it can
  be printed with the fonts the PDF export falls back to.

  Nothing about what was inserted is remembered (no recently-used list). }

{$I defines.inc}

interface

type
  TCharGroup = (cgPunctuation, cgLegal, cgCurrency, cgMaths, cgNumbers,
    cgArrows, cgGreek, cgShapes, cgLetters);

  TSpecialChar = record
    Code: Cardinal;
    Group: TCharGroup;
    Name: string;          { English, as Unicode names it, in lower case }
  end;

  TIndexList = array of Integer;

function SpecialCharCount: Integer;
function SpecialCharAt(AIndex: Integer): TSpecialChar;

{ The characters (indexes into the list) in a group, or in all of them when
  AAllGroups, whose name has a word starting with each word of AQuery
  (case ignored: "sect" finds the section sign, not intersection).  A
  query may also be the character itself or its code, as "U+00A7", "u+a7"
  or "00a7".  An empty query matches everything in the group. }
function FindSpecialChars(AGroup: TCharGroup; AAllGroups: Boolean;
  const AQuery: string): TIndexList;

{ "U+00A7" }
function CodeText(ACode: Cardinal): string;

implementation

uses
  SysUtils;

type
  TEntry = record
    C: Word;
    G: TCharGroup;
    N: string;
  end;

const
  Chars: array[0..239] of TEntry = (
    { punctuation and typography }
    (C: $2014; G: cgPunctuation; N: 'em dash'),
    (C: $2013; G: cgPunctuation; N: 'en dash'),
    (C: $2012; G: cgPunctuation; N: 'figure dash'),
    (C: $2015; G: cgPunctuation; N: 'horizontal bar (quotation dash)'),
    (C: $2026; G: cgPunctuation; N: 'horizontal ellipsis'),
    (C: $2018; G: cgPunctuation; N: 'left single quotation mark'),
    (C: $2019; G: cgPunctuation; N: 'right single quotation mark (apostrophe)'),
    (C: $201C; G: cgPunctuation; N: 'left double quotation mark'),
    (C: $201D; G: cgPunctuation; N: 'right double quotation mark'),
    (C: $201A; G: cgPunctuation; N: 'single low-9 quotation mark'),
    (C: $201E; G: cgPunctuation; N: 'double low-9 quotation mark'),
    (C: $2039; G: cgPunctuation; N: 'single left-pointing angle quotation mark'),
    (C: $203A; G: cgPunctuation; N: 'single right-pointing angle quotation mark'),
    (C: $00AB; G: cgPunctuation; N: 'left-pointing double angle quotation mark (guillemet)'),
    (C: $00BB; G: cgPunctuation; N: 'right-pointing double angle quotation mark (guillemet)'),
    (C: $2022; G: cgPunctuation; N: 'bullet'),
    (C: $25E6; G: cgPunctuation; N: 'white bullet'),
    (C: $2023; G: cgPunctuation; N: 'triangular bullet'),
    (C: $00B7; G: cgPunctuation; N: 'middle dot'),
    (C: $2020; G: cgPunctuation; N: 'dagger'),
    (C: $2021; G: cgPunctuation; N: 'double dagger'),
    (C: $2032; G: cgPunctuation; N: 'prime (feet, minutes)'),
    (C: $2033; G: cgPunctuation; N: 'double prime (inches, seconds)'),
    (C: $00A1; G: cgPunctuation; N: 'inverted exclamation mark'),
    (C: $00BF; G: cgPunctuation; N: 'inverted question mark'),
    (C: $203D; G: cgPunctuation; N: 'interrobang'),
    (C: $2044; G: cgPunctuation; N: 'fraction slash'),
    (C: $00A6; G: cgPunctuation; N: 'broken bar'),
    (C: $2042; G: cgPunctuation; N: 'asterism'),
    (C: $00A8; G: cgPunctuation; N: 'diaeresis'),
    (C: $00B4; G: cgPunctuation; N: 'acute accent'),
    { legal and business }
    (C: $00A7; G: cgLegal; N: 'section sign'),
    (C: $00B6; G: cgLegal; N: 'pilcrow sign (paragraph sign)'),
    (C: $00A9; G: cgLegal; N: 'copyright sign'),
    (C: $00AE; G: cgLegal; N: 'registered sign'),
    (C: $2122; G: cgLegal; N: 'trade mark sign'),
    (C: $2120; G: cgLegal; N: 'service mark'),
    (C: $2117; G: cgLegal; N: 'sound recording copyright'),
    (C: $2116; G: cgLegal; N: 'numero sign'),
    (C: $2105; G: cgLegal; N: 'care of'),
    (C: $2121; G: cgLegal; N: 'telephone sign'),
    (C: $00AA; G: cgLegal; N: 'feminine ordinal indicator'),
    (C: $00BA; G: cgLegal; N: 'masculine ordinal indicator'),
    (C: $2713; G: cgLegal; N: 'check mark'),
    (C: $2717; G: cgLegal; N: 'ballot x'),
    (C: $2610; G: cgLegal; N: 'ballot box'),
    (C: $2611; G: cgLegal; N: 'ballot box with check'),
    (C: $2612; G: cgLegal; N: 'ballot box with x'),
    (C: $261E; G: cgLegal; N: 'white right pointing index'),
    { currency }
    (C: $20AC; G: cgCurrency; N: 'euro sign'),
    (C: $00A3; G: cgCurrency; N: 'pound sign'),
    (C: $00A5; G: cgCurrency; N: 'yen sign'),
    (C: $00A2; G: cgCurrency; N: 'cent sign'),
    (C: $20B9; G: cgCurrency; N: 'indian rupee sign'),
    (C: $20BD; G: cgCurrency; N: 'ruble sign'),
    (C: $20B4; G: cgCurrency; N: 'hryvnia sign'),
    (C: $20A9; G: cgCurrency; N: 'won sign'),
    (C: $20AA; G: cgCurrency; N: 'new sheqel sign'),
    (C: $20BA; G: cgCurrency; N: 'turkish lira sign'),
    (C: $20AB; G: cgCurrency; N: 'dong sign'),
    (C: $20B1; G: cgCurrency; N: 'peso sign'),
    (C: $0E3F; G: cgCurrency; N: 'thai currency symbol baht'),
    (C: $20A3; G: cgCurrency; N: 'french franc sign'),
    (C: $0192; G: cgCurrency; N: 'florin sign'),
    (C: $20BF; G: cgCurrency; N: 'bitcoin sign'),
    (C: $00A4; G: cgCurrency; N: 'currency sign'),
    { maths }
    (C: $00B1; G: cgMaths; N: 'plus-minus sign'),
    (C: $00D7; G: cgMaths; N: 'multiplication sign'),
    (C: $00F7; G: cgMaths; N: 'division sign'),
    (C: $2212; G: cgMaths; N: 'minus sign'),
    (C: $22C5; G: cgMaths; N: 'dot operator'),
    (C: $2260; G: cgMaths; N: 'not equal to'),
    (C: $2248; G: cgMaths; N: 'almost equal to'),
    (C: $2261; G: cgMaths; N: 'identical to'),
    (C: $2264; G: cgMaths; N: 'less-than or equal to'),
    (C: $2265; G: cgMaths; N: 'greater-than or equal to'),
    (C: $221E; G: cgMaths; N: 'infinity'),
    (C: $221A; G: cgMaths; N: 'square root'),
    (C: $00B0; G: cgMaths; N: 'degree sign'),
    (C: $00B5; G: cgMaths; N: 'micro sign'),
    (C: $2030; G: cgMaths; N: 'per mille sign'),
    (C: $00AC; G: cgMaths; N: 'not sign'),
    (C: $2211; G: cgMaths; N: 'n-ary summation'),
    (C: $220F; G: cgMaths; N: 'n-ary product'),
    (C: $222B; G: cgMaths; N: 'integral'),
    (C: $2202; G: cgMaths; N: 'partial differential'),
    (C: $2206; G: cgMaths; N: 'increment'),
    (C: $2207; G: cgMaths; N: 'nabla'),
    (C: $221D; G: cgMaths; N: 'proportional to'),
    (C: $2220; G: cgMaths; N: 'angle'),
    (C: $22A5; G: cgMaths; N: 'up tack (perpendicular)'),
    (C: $2234; G: cgMaths; N: 'therefore'),
    (C: $2235; G: cgMaths; N: 'because'),
    (C: $2200; G: cgMaths; N: 'for all'),
    (C: $2203; G: cgMaths; N: 'there exists'),
    (C: $2205; G: cgMaths; N: 'empty set'),
    (C: $2208; G: cgMaths; N: 'element of'),
    (C: $2209; G: cgMaths; N: 'not an element of'),
    (C: $2229; G: cgMaths; N: 'intersection'),
    (C: $222A; G: cgMaths; N: 'union'),
    (C: $2282; G: cgMaths; N: 'subset of'),
    (C: $2283; G: cgMaths; N: 'superset of'),
    { fractions, superscripts and subscripts }
    (C: $00BD; G: cgNumbers; N: 'vulgar fraction one half'),
    (C: $2153; G: cgNumbers; N: 'vulgar fraction one third'),
    (C: $2154; G: cgNumbers; N: 'vulgar fraction two thirds'),
    (C: $00BC; G: cgNumbers; N: 'vulgar fraction one quarter'),
    (C: $00BE; G: cgNumbers; N: 'vulgar fraction three quarters'),
    (C: $2155; G: cgNumbers; N: 'vulgar fraction one fifth'),
    (C: $215B; G: cgNumbers; N: 'vulgar fraction one eighth'),
    (C: $215C; G: cgNumbers; N: 'vulgar fraction three eighths'),
    (C: $215D; G: cgNumbers; N: 'vulgar fraction five eighths'),
    (C: $215E; G: cgNumbers; N: 'vulgar fraction seven eighths'),
    (C: $2070; G: cgNumbers; N: 'superscript zero'),
    (C: $00B9; G: cgNumbers; N: 'superscript one'),
    (C: $00B2; G: cgNumbers; N: 'superscript two'),
    (C: $00B3; G: cgNumbers; N: 'superscript three'),
    (C: $2074; G: cgNumbers; N: 'superscript four'),
    (C: $2075; G: cgNumbers; N: 'superscript five'),
    (C: $2076; G: cgNumbers; N: 'superscript six'),
    (C: $2077; G: cgNumbers; N: 'superscript seven'),
    (C: $2078; G: cgNumbers; N: 'superscript eight'),
    (C: $2079; G: cgNumbers; N: 'superscript nine'),
    (C: $207F; G: cgNumbers; N: 'superscript latin small letter n'),
    (C: $2080; G: cgNumbers; N: 'subscript zero'),
    (C: $2081; G: cgNumbers; N: 'subscript one'),
    (C: $2082; G: cgNumbers; N: 'subscript two'),
    (C: $2083; G: cgNumbers; N: 'subscript three'),
    (C: $2084; G: cgNumbers; N: 'subscript four'),
    (C: $2085; G: cgNumbers; N: 'subscript five'),
    (C: $2086; G: cgNumbers; N: 'subscript six'),
    (C: $2087; G: cgNumbers; N: 'subscript seven'),
    (C: $2088; G: cgNumbers; N: 'subscript eight'),
    (C: $2089; G: cgNumbers; N: 'subscript nine'),
    { arrows }
    (C: $2190; G: cgArrows; N: 'leftwards arrow'),
    (C: $2192; G: cgArrows; N: 'rightwards arrow'),
    (C: $2191; G: cgArrows; N: 'upwards arrow'),
    (C: $2193; G: cgArrows; N: 'downwards arrow'),
    (C: $2194; G: cgArrows; N: 'left right arrow'),
    (C: $2195; G: cgArrows; N: 'up down arrow'),
    (C: $2196; G: cgArrows; N: 'north west arrow'),
    (C: $2197; G: cgArrows; N: 'north east arrow'),
    (C: $2198; G: cgArrows; N: 'south east arrow'),
    (C: $2199; G: cgArrows; N: 'south west arrow'),
    (C: $21D0; G: cgArrows; N: 'leftwards double arrow'),
    (C: $21D2; G: cgArrows; N: 'rightwards double arrow (implies)'),
    (C: $21D1; G: cgArrows; N: 'upwards double arrow'),
    (C: $21D3; G: cgArrows; N: 'downwards double arrow'),
    (C: $21D4; G: cgArrows; N: 'left right double arrow (if and only if)'),
    (C: $21B5; G: cgArrows; N: 'downwards arrow with corner leftwards (return)'),
    { Greek }
    (C: $03B1; G: cgGreek; N: 'greek small letter alpha'),
    (C: $03B2; G: cgGreek; N: 'greek small letter beta'),
    (C: $03B3; G: cgGreek; N: 'greek small letter gamma'),
    (C: $03B4; G: cgGreek; N: 'greek small letter delta'),
    (C: $03B5; G: cgGreek; N: 'greek small letter epsilon'),
    (C: $03B6; G: cgGreek; N: 'greek small letter zeta'),
    (C: $03B7; G: cgGreek; N: 'greek small letter eta'),
    (C: $03B8; G: cgGreek; N: 'greek small letter theta'),
    (C: $03B9; G: cgGreek; N: 'greek small letter iota'),
    (C: $03BA; G: cgGreek; N: 'greek small letter kappa'),
    (C: $03BB; G: cgGreek; N: 'greek small letter lambda'),
    (C: $03BC; G: cgGreek; N: 'greek small letter mu'),
    (C: $03BD; G: cgGreek; N: 'greek small letter nu'),
    (C: $03BE; G: cgGreek; N: 'greek small letter xi'),
    (C: $03BF; G: cgGreek; N: 'greek small letter omicron'),
    (C: $03C0; G: cgGreek; N: 'greek small letter pi'),
    (C: $03C1; G: cgGreek; N: 'greek small letter rho'),
    (C: $03C3; G: cgGreek; N: 'greek small letter sigma'),
    (C: $03C2; G: cgGreek; N: 'greek small letter final sigma'),
    (C: $03C4; G: cgGreek; N: 'greek small letter tau'),
    (C: $03C5; G: cgGreek; N: 'greek small letter upsilon'),
    (C: $03C6; G: cgGreek; N: 'greek small letter phi'),
    (C: $03C7; G: cgGreek; N: 'greek small letter chi'),
    (C: $03C8; G: cgGreek; N: 'greek small letter psi'),
    (C: $03C9; G: cgGreek; N: 'greek small letter omega'),
    (C: $0393; G: cgGreek; N: 'greek capital letter gamma'),
    (C: $0394; G: cgGreek; N: 'greek capital letter delta'),
    (C: $0398; G: cgGreek; N: 'greek capital letter theta'),
    (C: $039B; G: cgGreek; N: 'greek capital letter lambda'),
    (C: $039E; G: cgGreek; N: 'greek capital letter xi'),
    (C: $03A0; G: cgGreek; N: 'greek capital letter pi'),
    (C: $03A3; G: cgGreek; N: 'greek capital letter sigma'),
    (C: $03A6; G: cgGreek; N: 'greek capital letter phi'),
    (C: $03A8; G: cgGreek; N: 'greek capital letter psi'),
    (C: $03A9; G: cgGreek; N: 'greek capital letter omega'),
    { shapes and signs }
    (C: $2605; G: cgShapes; N: 'black star'),
    (C: $2606; G: cgShapes; N: 'white star'),
    (C: $25A0; G: cgShapes; N: 'black square'),
    (C: $25A1; G: cgShapes; N: 'white square'),
    (C: $25AA; G: cgShapes; N: 'black small square'),
    (C: $25CF; G: cgShapes; N: 'black circle'),
    (C: $25CB; G: cgShapes; N: 'white circle'),
    (C: $25C6; G: cgShapes; N: 'black diamond'),
    (C: $25C7; G: cgShapes; N: 'white diamond'),
    (C: $25B2; G: cgShapes; N: 'black up-pointing triangle'),
    (C: $25BC; G: cgShapes; N: 'black down-pointing triangle'),
    (C: $25BA; G: cgShapes; N: 'black right-pointing pointer'),
    (C: $25C4; G: cgShapes; N: 'black left-pointing pointer'),
    (C: $2660; G: cgShapes; N: 'black spade suit'),
    (C: $2663; G: cgShapes; N: 'black club suit'),
    (C: $2665; G: cgShapes; N: 'black heart suit'),
    (C: $2666; G: cgShapes; N: 'black diamond suit'),
    (C: $266A; G: cgShapes; N: 'eighth note'),
    (C: $260E; G: cgShapes; N: 'black telephone'),
    (C: $2709; G: cgShapes; N: 'envelope'),
    { letters not on an English keyboard }
    (C: $00E9; G: cgLetters; N: 'latin small letter e with acute'),
    (C: $00E8; G: cgLetters; N: 'latin small letter e with grave'),
    (C: $00EA; G: cgLetters; N: 'latin small letter e with circumflex'),
    (C: $00EB; G: cgLetters; N: 'latin small letter e with diaeresis'),
    (C: $00E1; G: cgLetters; N: 'latin small letter a with acute'),
    (C: $00E0; G: cgLetters; N: 'latin small letter a with grave'),
    (C: $00E2; G: cgLetters; N: 'latin small letter a with circumflex'),
    (C: $00E4; G: cgLetters; N: 'latin small letter a with diaeresis'),
    (C: $00E3; G: cgLetters; N: 'latin small letter a with tilde'),
    (C: $00E5; G: cgLetters; N: 'latin small letter a with ring above'),
    (C: $00ED; G: cgLetters; N: 'latin small letter i with acute'),
    (C: $00EF; G: cgLetters; N: 'latin small letter i with diaeresis'),
    (C: $00F3; G: cgLetters; N: 'latin small letter o with acute'),
    (C: $00F4; G: cgLetters; N: 'latin small letter o with circumflex'),
    (C: $00F6; G: cgLetters; N: 'latin small letter o with diaeresis'),
    (C: $00F5; G: cgLetters; N: 'latin small letter o with tilde'),
    (C: $00F8; G: cgLetters; N: 'latin small letter o with stroke'),
    (C: $00FA; G: cgLetters; N: 'latin small letter u with acute'),
    (C: $00FC; G: cgLetters; N: 'latin small letter u with diaeresis'),
    (C: $00F1; G: cgLetters; N: 'latin small letter n with tilde'),
    (C: $00E7; G: cgLetters; N: 'latin small letter c with cedilla'),
    (C: $00DF; G: cgLetters; N: 'latin small letter sharp s'),
    (C: $00E6; G: cgLetters; N: 'latin small letter ae'),
    (C: $0153; G: cgLetters; N: 'latin small ligature oe'),
    (C: $0142; G: cgLetters; N: 'latin small letter l with stroke'),
    (C: $00F0; G: cgLetters; N: 'latin small letter eth'),
    (C: $00FE; G: cgLetters; N: 'latin small letter thorn'),
    (C: $00C9; G: cgLetters; N: 'latin capital letter e with acute'),
    (C: $00C7; G: cgLetters; N: 'latin capital letter c with cedilla'),
    (C: $00D1; G: cgLetters; N: 'latin capital letter n with tilde'),
    (C: $00D6; G: cgLetters; N: 'latin capital letter o with diaeresis'),
    (C: $00DC; G: cgLetters; N: 'latin capital letter u with diaeresis'),
    (C: $00C6; G: cgLetters; N: 'latin capital letter ae'),
    (C: $0152; G: cgLetters; N: 'latin capital ligature oe'),
    (C: $00D8; G: cgLetters; N: 'latin capital letter o with stroke'),
    (C: $00C5; G: cgLetters; N: 'latin capital letter a with ring above')
  );

function SpecialCharCount: Integer;
begin
  Result := Length(Chars);
end;

function SpecialCharAt(AIndex: Integer): TSpecialChar;
begin
  Result.Code := Chars[AIndex].C;
  Result.Group := Chars[AIndex].G;
  Result.Name := Chars[AIndex].N;
end;

function CodeText(ACode: Cardinal): string;
begin
  Result := 'U+' + IntToHex(ACode, 4);
end;

{ The code a query names, if it is one: "U+00A7", "u+a7", "00a7" (four or
  more hex digits on their own), or the character itself.  AOnly: nothing
  else is meant (U+ or the character); four hex digits alone might also be
  a word, such as "face". }
function QueryCode(const AQuery: string; out ACode: Cardinal; out AOnly: Boolean): Boolean;
var
  S: string;
  U: UnicodeString;
  V: LongInt;
begin
  Result := False;
  ACode := 0;
  AOnly := True;
  S := Trim(AQuery);
  if S = '' then
    Exit;
  U := UTF8Decode(S);
  if (Length(U) = 1) and (Ord(U[1]) > $7F) then
  begin
    ACode := Ord(U[1]);
    Exit(True);
  end;
  if (Length(S) > 2) and (UpCase(S[1]) = 'U') and (S[2] = '+') then
    S := Copy(S, 3, MaxInt)
  else if Length(S) < 4 then
    Exit
  else
    AOnly := False;
  if (S = '') or (Length(S) > 6) then
    Exit;
  if TryStrToInt('$' + S, V) and (V > 0) then
  begin
    ACode := V;
    Result := True;
  end;
end;

{ True when a word of AName (after a space, a hyphen or a bracket, or at
  the start) begins with AWord. }
function NameHasWordStarting(const AName, AWord: string): Boolean;
var
  I: Integer;
begin
  I := Pos(AWord, AName);
  while I > 0 do
  begin
    if (I = 1) or (AName[I - 1] in [' ', '-', '(']) then
      Exit(True);
    I := Pos(AWord, AName, I + 1);
  end;
  Result := False;
end;

function FindSpecialChars(AGroup: TCharGroup; AAllGroups: Boolean;
  const AQuery: string): TIndexList;
var
  Words: array of string;
  Code: Cardinal;
  ByCode, CodeOnly, Ok: Boolean;
  Q, W: string;
  I, J, N: Integer;
begin
  Result := nil;
  ByCode := QueryCode(AQuery, Code, CodeOnly);
  { The words of the query, each to be found somewhere in the name. }
  Words := nil;
  Q := LowerCase(Trim(AQuery));
  while Q <> '' do
  begin
    I := Pos(' ', Q);
    if I = 0 then
      I := Length(Q) + 1;
    W := Copy(Q, 1, I - 1);
    Q := TrimLeft(Copy(Q, I + 1, MaxInt));
    if W <> '' then
    begin
      SetLength(Words, Length(Words) + 1);
      Words[High(Words)] := W;
    end;
  end;
  N := 0;
  SetLength(Result, Length(Chars));
  for I := 0 to High(Chars) do
  begin
    if not AAllGroups and (Chars[I].G <> AGroup) then
      Continue;
    if ByCode and (Chars[I].C = Code) then
      Ok := True
    else if ByCode and CodeOnly then
      Ok := False
    else
    begin
      Ok := True;
      for J := 0 to High(Words) do
        if not NameHasWordStarting(Chars[I].N, Words[J]) then
        begin
          Ok := False;
          Break;
        end;
    end;
    if Ok then
    begin
      Result[N] := I;
      Inc(N);
    end;
  end;
  SetLength(Result, N);
end;

end.
