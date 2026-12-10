unit TextSearch;

{ Word boundaries and text search on code points.  Everything here works on
  arrays of Unicode code points, so a position is a column of the paragraph
  text exactly as the editor counts it (a surrogate pair is one position, and
  case folding can never change the length of the text). }

{$I defines.inc}

interface

uses
  SysUtils;

type
  TCodePoints = array of Cardinal;
  TCharClass = (ccSpace, ccWord, ccOther);

  TFindOptions = record
    MatchCase: Boolean;
    WholeWord: Boolean;
  end;

function ToCodePoints(const S: UnicodeString): TCodePoints;
function FromCodePoints(const A: TCodePoints; AFrom, ACount: Integer): UnicodeString;

{ Spaces, word characters (letters, marks, digits and the underscore) and
  everything else (punctuation and symbols). }
function ClassOfCodePoint(CP: Cardinal): TCharClass;

{ Lower case of one code point, when it stays one code point. }
function FoldCodePoint(CP: Cardinal): Cardinal;

{ The column where the next word starts after column AAt: the rest of the
  word or punctuation run under AAt is skipped, then the spaces.  Returns
  Length(A) when there is no next word. }
function NextWordStart(const A: TCodePoints; AAt: Integer): Integer;
{ The column where the word before AAt starts. }
function PreviousWordStart(const A: TCodePoints; AAt: Integer): Integer;
{ The run of one class around column AAt (a click on a word selects the
  word, a click on spaces selects the spaces). }
procedure WordBounds(const A: TCodePoints; AAt: Integer; out AFrom, ATill: Integer);

{ Finds ANeedle in AHay.  Forward: the first match starting at or after
  AStart.  Backward: the last match starting at or before AStart. }
function FindInText(const AHay, ANeedle: TCodePoints; AStart: Integer;
  ABackward: Boolean; const AOptions: TFindOptions; out AAt: Integer): Boolean;

implementation

uses
  unicodedata;

function ClassOfCodePoint(CP: Cardinal): TCharClass;
var
  Cat: Byte;
begin
  if (CP = 32) or (CP = 9) or (CP = 10) or (CP = 13) or (CP = $A0) then
    Exit(ccSpace);
  if CP = Ord('_') then
    Exit(ccWord);
  if CP < 128 then
  begin
    if ((CP >= Ord('0')) and (CP <= Ord('9'))) or ((CP >= Ord('A')) and (CP <= Ord('Z'))) or
      ((CP >= Ord('a')) and (CP <= Ord('z'))) then
      Exit(ccWord);
    Exit(ccOther);
  end;
  Cat := GetProps(CP)^.Category;
  case Cat of
    UGC_UppercaseLetter..UGC_OtherLetter, UGC_NonSpacingMark..UGC_OtherNumber:
      Result := ccWord;
    UGC_SpaceSeparator, UGC_LineSeparator, UGC_ParagraphSeparator:
      Result := ccSpace;
  else
    Result := ccOther;
  end;
end;

function FoldCodePoint(CP: Cardinal): Cardinal;
var
  L: Cardinal;
begin
  if CP < 128 then
  begin
    if (CP >= Ord('A')) and (CP <= Ord('Z')) then
      Exit(CP + 32);
    Exit(CP);
  end;
  { The simple one-to-one lower case mapping of the Unicode data, so the
    result is always a single code point and needs no widestring manager. }
  L := GetProps(CP)^.SimpleLowerCase;
  if L = 0 then
    Result := CP
  else
    Result := L;
end;

function FromCodePoints(const A: TCodePoints; AFrom, ACount: Integer): UnicodeString;
var
  I: Integer;
  C: Cardinal;
begin
  Result := '';
  for I := AFrom to AFrom + ACount - 1 do
  begin
    C := A[I];
    if C >= $10000 then
    begin
      Dec(C, $10000);
      Result := Result + WideChar($D800 + (C shr 10)) + WideChar($DC00 + (C and $3FF));
    end
    else
      Result := Result + WideChar(C);
  end;
end;

function NextWordStart(const A: TCodePoints; AAt: Integer): Integer;
var
  Cls: TCharClass;
begin
  Result := AAt;
  if Result >= Length(A) then
    Exit(Length(A));
  Cls := ClassOfCodePoint(A[Result]);
  if Cls <> ccSpace then
    while (Result < Length(A)) and (ClassOfCodePoint(A[Result]) = Cls) do
      Inc(Result);
  while (Result < Length(A)) and (ClassOfCodePoint(A[Result]) = ccSpace) do
    Inc(Result);
end;

function PreviousWordStart(const A: TCodePoints; AAt: Integer): Integer;
var
  Cls: TCharClass;
begin
  Result := AAt;
  if Result > Length(A) then
    Result := Length(A);
  while (Result > 0) and (ClassOfCodePoint(A[Result - 1]) = ccSpace) do
    Dec(Result);
  if Result = 0 then
    Exit(0);
  Cls := ClassOfCodePoint(A[Result - 1]);
  while (Result > 0) and (ClassOfCodePoint(A[Result - 1]) = Cls) do
    Dec(Result);
end;

{ A hard space is found by a space and a hard hyphen by a hyphen (and the
  other way round): they look the same.  So are curly quotation marks by
  straight ones, so that "don't" typed with a straight apostrophe finds
  "don’t" written with smart quotes.  Guillemets are not: they do not look
  like a straight quote. }
function SearchForm(CP: Cardinal): Cardinal; inline;
begin
  case CP of
    $A0: Result := $20;
    $2011: Result := Ord('-');
    $201C, $201D, $201E, $201F: Result := Ord('"');
    $2018, $2019, $201A, $201B: Result := Ord('''');
  else
    Result := CP;
  end;
end;

function MatchesAt(const AHay, ANeedle: TCodePoints; AAt: Integer;
  const AOptions: TFindOptions): Boolean;
var
  I: Integer;
  X, Y: Cardinal;
begin
  Result := False;
  if (AAt < 0) or (AAt + Length(ANeedle) > Length(AHay)) then
    Exit;
  for I := 0 to High(ANeedle) do
  begin
    X := SearchForm(AHay[AAt + I]);
    Y := SearchForm(ANeedle[I]);
    if X <> Y then
    begin
      if AOptions.MatchCase or (FoldCodePoint(X) <> FoldCodePoint(Y)) then
        Exit;
    end;
  end;
  if AOptions.WholeWord then
  begin
    if (AAt > 0) and (ClassOfCodePoint(AHay[AAt - 1]) = ccWord) and
      (ClassOfCodePoint(AHay[AAt]) = ccWord) then
      Exit;
    if (AAt + Length(ANeedle) < Length(AHay)) and
      (ClassOfCodePoint(AHay[AAt + Length(ANeedle) - 1]) = ccWord) and
      (ClassOfCodePoint(AHay[AAt + Length(ANeedle)]) = ccWord) then
      Exit;
  end;
  Result := True;
end;

function FindInText(const AHay, ANeedle: TCodePoints; AStart: Integer;
  ABackward: Boolean; const AOptions: TFindOptions; out AAt: Integer): Boolean;
var
  I: Integer;
begin
  Result := False;
  AAt := -1;
  if Length(ANeedle) = 0 then
    Exit;
  if ABackward then
  begin
    I := AStart;
    if I > Length(AHay) - Length(ANeedle) then
      I := Length(AHay) - Length(ANeedle);
    while I >= 0 do
    begin
      if MatchesAt(AHay, ANeedle, I, AOptions) then
      begin
        AAt := I;
        Exit(True);
      end;
      Dec(I);
    end;
  end
  else
  begin
    I := AStart;
    if I < 0 then
      I := 0;
    while I + Length(ANeedle) <= Length(AHay) do
    begin
      if MatchesAt(AHay, ANeedle, I, AOptions) then
      begin
        AAt := I;
        Exit(True);
      end;
      Inc(I);
    end;
  end;
end;

function ToCodePoints(const S: UnicodeString): TCodePoints;
var
  I, N: Integer;
  C: Cardinal;
begin
  Result := nil;
  SetLength(Result, Length(S));
  N := 0;
  I := 1;
  while I <= Length(S) do
  begin
    C := Ord(S[I]);
    if (C >= $D800) and (C <= $DBFF) and (I < Length(S)) and
      (Ord(S[I + 1]) >= $DC00) and (Ord(S[I + 1]) <= $DFFF) then
    begin
      C := $10000 + ((C - $D800) shl 10) + (Cardinal(Ord(S[I + 1])) - $DC00);
      Inc(I);
    end;
    Result[N] := C;
    Inc(N);
    Inc(I);
  end;
  SetLength(Result, N);
end;

procedure WordBounds(const A: TCodePoints; AAt: Integer; out AFrom, ATill: Integer);
var
  Cls: TCharClass;
begin
  if Length(A) = 0 then
  begin
    AFrom := 0;
    ATill := 0;
    Exit;
  end;
  if AAt >= Length(A) then
    AAt := Length(A) - 1;
  if AAt < 0 then
    AAt := 0;
  Cls := ClassOfCodePoint(A[AAt]);
  AFrom := AAt;
  while (AFrom > 0) and (ClassOfCodePoint(A[AFrom - 1]) = Cls) do
    Dec(AFrom);
  ATill := AAt + 1;
  while (ATill < Length(A)) and (ClassOfCodePoint(A[ATill]) = Cls) do
    Inc(ATill);
end;

end.
