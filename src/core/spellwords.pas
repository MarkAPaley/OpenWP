unit SpellWords;

{ The words a spelling check looks at, found in the text of one paragraph
  (codes already left out, so a code in the middle of a word does not split
  it).  Pure functions on code points, like TextSearch.

  A word is a run of letters and combining marks.  Inside it:
    * a soft hyphen belongs to the word and is dropped from the word that is
      looked up ("nec-essary" is checked as "necessary");
    * an apostrophe (' or U+2019) belongs to it only between two letters
      ("don't"; the closing quote of "dogs'" does not);
    * a digit makes the whole run something that is not checked ("3rd").
  Everything else ends a word: spaces (hard ones too), hyphens (hard ones
  too, so each part of "well-known" is checked), and other punctuation.

  Not checked at all: words of one letter, words with digits, the words of
  an e-mail address or web address (a run of non-spaces holding "@", "://"
  or starting with "www."), and, when asked, words in capitals only. }

{$I defines.inc}

interface

uses
  SysUtils, TextSearch;

type
  TSpellWordOptions = record
    SkipAllCaps: Boolean;
  end;

  TSpellWord = record
    From, Till: Integer;     { text columns [From, Till) in the paragraph }
    Word: UnicodeString;     { as looked up: soft hyphens removed }
  end;

const
  SoftHyphenCP = $00AD;
  TypographicApostropheCP = $2019;

{ The next word to check whose end lies after column AAfter (so a word the
  column falls inside is found whole).  The search always starts at the
  start of the paragraph, so the word bounds never depend on AAfter. }
function NextSpellWord(const A: TCodePoints; AAfter: Integer;
  const AOptions: TSpellWordOptions; out AWord: TSpellWord): Boolean;

{ The lengths of the start and end that AOld and ANew have in common, so a
  change can replace only the part between them (and leave codes outside
  that part where they are).  APrefix + ASuffix never exceeds the length of
  either word. }
procedure CommonEnds(const AOld, ANew: TCodePoints; out APrefix, ASuffix: Integer);

{ The form a dictionary knows: typographic apostrophes as plain ones. }
function DictionaryForm(const AWord: UnicodeString): UnicodeString;
{ A suggestion written the way the document writes apostrophes: when the
  word in the document used U+2019, so does the suggestion. }
function DocumentForm(const ASuggestion, AOriginal: UnicodeString): UnicodeString;

implementation

uses
  unicodedata;

function CategoryOf(CP: Cardinal): Byte; inline;
begin
  Result := GetProps(CP)^.Category;
end;

procedure CommonEnds(const AOld, ANew: TCodePoints; out APrefix, ASuffix: Integer);
var
  M: Integer;
begin
  M := Length(AOld);
  if Length(ANew) < M then
    M := Length(ANew);
  APrefix := 0;
  while (APrefix < M) and (AOld[APrefix] = ANew[APrefix]) do
    Inc(APrefix);
  ASuffix := 0;
  while (APrefix + ASuffix < M) and
    (AOld[High(AOld) - ASuffix] = ANew[High(ANew) - ASuffix]) do
    Inc(ASuffix);
end;

function DictionaryForm(const AWord: UnicodeString): UnicodeString;
var
  I: Integer;
begin
  Result := AWord;
  for I := 1 to Length(Result) do
    if Ord(Result[I]) = TypographicApostropheCP then
      Result[I] := '''';
end;

function DocumentForm(const ASuggestion, AOriginal: UnicodeString): UnicodeString;
var
  I: Integer;
begin
  Result := ASuggestion;
  if Pos(WideChar(TypographicApostropheCP), AOriginal) = 0 then
    Exit;
  for I := 1 to Length(Result) do
    if Result[I] = '''' then
      Result[I] := WideChar(TypographicApostropheCP);
end;

{ True when the run of non-spaces around [AFrom, ATill) is an e-mail or
  web address; AEnd is the end of that run. }
function InAddress(const A: TCodePoints; AFrom, ATill: Integer; out AEnd: Integer): Boolean;
var
  S, I: Integer;
begin
  S := AFrom;
  while (S > 0) and (ClassOfCodePoint(A[S - 1]) <> ccSpace) do
    Dec(S);
  AEnd := ATill;
  while (AEnd < Length(A)) and (ClassOfCodePoint(A[AEnd]) <> ccSpace) do
    Inc(AEnd);
  Result := False;
  if (AEnd - S >= 4) and (FoldCodePoint(A[S]) = Ord('w')) and
    (FoldCodePoint(A[S + 1]) = Ord('w')) and (FoldCodePoint(A[S + 2]) = Ord('w')) and
    (A[S + 3] = Ord('.')) then
    Exit(True);
  for I := S to AEnd - 1 do
  begin
    if A[I] = Ord('@') then
      Exit(True);
    if (A[I] = Ord(':')) and (I + 2 < AEnd) and (A[I + 1] = Ord('/')) and
      (A[I + 2] = Ord('/')) then
      Exit(True);
  end;
end;

function IsApostrophe(CP: Cardinal): Boolean; inline;
begin
  Result := (CP = Ord('''')) or (CP = TypographicApostropheCP);
end;

function IsCasedUpper(CP: Cardinal): Boolean;
begin
  if CP < 128 then
    Exit((CP >= Ord('A')) and (CP <= Ord('Z')));
  Result := CategoryOf(CP) in [UGC_UppercaseLetter, UGC_TitlecaseLetter];
end;

function IsDigit(CP: Cardinal): Boolean;
begin
  if CP < 128 then
    Exit((CP >= Ord('0')) and (CP <= Ord('9')));
  Result := CategoryOf(CP) in [UGC_DecimalNumber..UGC_OtherNumber];
end;

function IsLetter(CP: Cardinal): Boolean;
begin
  if CP < 128 then
    Exit(((CP >= Ord('A')) and (CP <= Ord('Z'))) or ((CP >= Ord('a')) and (CP <= Ord('z'))));
  Result := CategoryOf(CP) in [UGC_UppercaseLetter..UGC_OtherLetter,
    UGC_NonSpacingMark..UGC_EnclosingMark];
end;

function IsLowerLetter(CP: Cardinal): Boolean;
begin
  if CP < 128 then
    Exit((CP >= Ord('a')) and (CP <= Ord('z')));
  Result := CategoryOf(CP) = UGC_LowercaseLetter;
end;

function NextSpellWord(const A: TCodePoints; AAfter: Integer;
  const AOptions: TSpellWordOptions; out AWord: TSpellWord): Boolean;
var
  I, S, E, Letters, AddrEnd: Integer;
  HasDigit, HasLower, AllUpper: Boolean;
  CP: Cardinal;
begin
  Result := False;
  AWord.From := 0;
  AWord.Till := 0;
  AWord.Word := '';
  I := 0;
  while I < Length(A) do
  begin
    CP := A[I];
    if not (IsLetter(CP) or IsDigit(CP)) then
    begin
      Inc(I);
      Continue;
    end;
    { A run of letters and digits, with soft hyphens and inner apostrophes. }
    S := I;
    E := I;
    HasDigit := False;
    while E < Length(A) do
    begin
      CP := A[E];
      if IsLetter(CP) then
        Inc(E)
      else if IsDigit(CP) then
      begin
        HasDigit := True;
        Inc(E);
      end
      else if (CP = SoftHyphenCP) and (E + 1 < Length(A)) and
        (IsLetter(A[E + 1]) or IsDigit(A[E + 1])) then
        Inc(E)
      else if IsApostrophe(CP) and (E > S) and IsLetter(A[E - 1]) and
        (E + 1 < Length(A)) and IsLetter(A[E + 1]) then
        Inc(E)
      else
        Break;
    end;
    I := E;
    if E <= AAfter then
      Continue;
    if HasDigit then
      Continue;
    if InAddress(A, S, E, AddrEnd) then
    begin
      I := AddrEnd;
      Continue;
    end;
    Letters := 0;
    HasLower := False;
    AllUpper := True;
    AWord.Word := '';
    for E := S to I - 1 do
    begin
      CP := A[E];
      if CP = SoftHyphenCP then
        Continue;
      if IsLetter(CP) then
      begin
        Inc(Letters);
        if IsLowerLetter(CP) then
          HasLower := True;
        if not IsCasedUpper(CP) and (CategoryOf(CP) in [UGC_UppercaseLetter..UGC_OtherLetter]) then
          AllUpper := False;
      end;
      AWord.Word := AWord.Word + FromCodePoints(A, E, 1);
    end;
    if Letters < 2 then
      Continue;
    if AOptions.SkipAllCaps and AllUpper and not HasLower then
      Continue;
    AWord.From := S;
    AWord.Till := I;
    Exit(True);
  end;
  AWord.Word := '';
end;

end.
