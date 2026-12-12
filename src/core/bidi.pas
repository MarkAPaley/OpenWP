unit Bidi;

{ A compact implementation of the Unicode Bidirectional Algorithm (UAX #9)
  for one paragraph of plain text, enough for English and Hebrew and mixed
  text with numbers (specification section 13).

  Implemented: character classes for the common scripts, rules W1 to W7,
  N1 and N2, I1 and I2, the visual reordering rule L2, and the mirrored
  characters of rule L4 (MirroredCodePoint, for whoever draws the text).
  Not implemented (yet): explicit embeddings, overrides and isolates,
  paired-bracket rule N0, rule L1 for trailing whitespace, and joining or
  shaping of Arabic.  Arabic text is classified correctly (AL) so it
  orders properly, but is not shaped here: that is the shaping library's job.

  Everything works on code points, never on UTF-16 units. }

{$I defines.inc}

interface

uses
  Types;

type
  TBidiClass = (bcL, bcR, bcAL, bcEN, bcES, bcET, bcAN, bcCS, bcNSM, bcBN,
    bcWS, bcON);

function BidiClassOf(CP: Cardinal): TBidiClass;

{ UTF-16 string to code points and back. }
function ToCodePoints(const S: UnicodeString): TCardinalDynArray;
function CodePointsToString(const CPs: TCardinalDynArray; First, Count: Integer): UnicodeString;

{ Embedding level of every code point.  BaseRTL gives the paragraph level
  (False: 0, True: 1).  Even levels run left to right, odd right to left. }
function ResolveLevels(const CPs: TCardinalDynArray; BaseRTL: Boolean): TByteDynArray;

{ Rule L2.  Order[i] is the index (into Levels) of the item shown at visual
  position i.  Works for characters and for whole runs alike. }
function VisualOrder(const Levels: TByteDynArray): TIntegerDynArray;

{ Rule L4: a character shown in right-to-left text (an odd level) is drawn
  as its mirror image when it has one, so that "(" opens to the left of
  the text it encloses there.  The pairs are the common ones of Unicode's
  BidiMirroring.txt: brackets, quotation and comparison marks.  Any other
  character comes back unchanged.  Only text drawn without the system's
  own bidi needs this (the PDF, single characters); the system's text
  drawing mirrors by itself. }
function MirroredCodePoint(CP: Cardinal): Cardinal;

implementation

function BidiClassOf(CP: Cardinal): TBidiClass;

  function Within(ALow, AHigh: Cardinal): Boolean; inline;
  begin
    Result := (CP >= ALow) and (CP <= AHigh);
  end;

begin
  { Specific characters first, broad script ranges after them. }
  if (CP = $0020) or (CP = $0009) then Exit(bcWS);
  if Within($0030, $0039) then Exit(bcEN);
  if (CP = $002B) or (CP = $002D) then Exit(bcES);
  if Within($0023, $0025) or Within($00A2, $00A5) or (CP = $00B0) or (CP = $00B1) or
    Within($20A0, $20CF) then Exit(bcET);
  if (CP = $002C) or (CP = $002E) or (CP = $002F) or (CP = $003A) or (CP = $00A0) then
    Exit(bcCS);
  if Within($0021, $0022) or Within($0026, $002A) or Within($003B, $0040) or
    Within($005B, $0060) or Within($007B, $007E) or (CP = $00A1) or
    Within($00A6, $00AF) or Within($00B2, $00BF) or (CP = $00D7) or (CP = $00F7) or
    Within($2010, $2027) or Within($2030, $205E) or Within($3000, $3004) then
    Exit(bcON);
  if Within($0300, $036F) then Exit(bcNSM);
  if CP = $200E then Exit(bcL);
  if (CP = $200F) or (CP = $061C) then Exit(bcR);
  if Within($202A, $202E) or Within($2066, $2069) or Within($200B, $200D) then
    Exit(bcBN);
  { Hebrew }
  if Within($0591, $05BD) or (CP = $05BF) or (CP = $05C1) or (CP = $05C2) or
    (CP = $05C4) or (CP = $05C5) or (CP = $05C7) then Exit(bcNSM);
  if Within($0590, $05FF) then Exit(bcR);
  { Arabic }
  if Within($0660, $0669) or (CP = $066B) or (CP = $066C) then Exit(bcAN);
  if Within($064B, $065F) or (CP = $0670) or Within($06D6, $06DC) or
    Within($06DF, $06E4) or (CP = $06E7) or (CP = $06E8) or Within($06EA, $06ED) then
    Exit(bcNSM);
  if Within($0600, $07BF) then Exit(bcAL);
  if Within($07C0, $085F) then Exit(bcR);
  if Within($0860, $08FF) then Exit(bcAL);
  if CP = $FB1E then Exit(bcNSM);
  if Within($FB1D, $FB4F) then Exit(bcR);
  if Within($FB50, $FDFF) or Within($FE70, $FEFF) then Exit(bcAL);
  if Within($10800, $10FFF) or Within($1E800, $1EFFF) then Exit(bcR);
  Result := bcL;
end;

function CodePointsToString(const CPs: TCardinalDynArray; First, Count: Integer): UnicodeString;
var
  I: Integer;
  C: Cardinal;
begin
  Result := '';
  for I := First to First + Count - 1 do
  begin
    C := CPs[I];
    if C >= $10000 then
    begin
      Dec(C, $10000);
      Result := Result + UnicodeString(WideChar($D800 + (C shr 10))) +
        UnicodeString(WideChar($DC00 + (C and $3FF)));
    end
    else
      Result := Result + UnicodeString(WideChar(C));
  end;
end;

function IsNeutral(T: TBidiClass): Boolean;
begin
  Result := T in [bcWS, bcON, bcBN];
end;

function ResolveLevels(const CPs: TCardinalDynArray; BaseRTL: Boolean): TByteDynArray;
var
  N, I, J, K: Integer;
  T: array of TBidiClass;
  Base: Byte;
  SOR, Prev, Next, Strong: TBidiClass;
  Embed: TBidiClass;

  function StrongBefore(Idx: Integer): TBidiClass;
  var
    Q: Integer;
  begin
    for Q := Idx - 1 downto 0 do
      if T[Q] in [bcL, bcR, bcAL] then
        Exit(T[Q]);
    Result := SOR;
  end;

begin
  N := Length(CPs);
  Result := nil;
  SetLength(Result, N);
  if N = 0 then
    Exit;
  T := nil;
  SetLength(T, N);
  if BaseRTL then
  begin
    Base := 1;
    SOR := bcR;
    Embed := bcR;
  end
  else
  begin
    Base := 0;
    SOR := bcL;
    Embed := bcL;
  end;
  for I := 0 to N - 1 do
    T[I] := BidiClassOf(CPs[I]);

  { W1: a non-spacing mark takes the type of the character before it. }
  for I := 0 to N - 1 do
    if T[I] = bcNSM then
      if I = 0 then T[I] := SOR else T[I] := T[I - 1];

  { W2: European number after Arabic letter becomes Arabic number. }
  for I := 0 to N - 1 do
    if (T[I] = bcEN) and (StrongBefore(I) = bcAL) then
      T[I] := bcAN;

  { W3: Arabic letters become R. }
  for I := 0 to N - 1 do
    if T[I] = bcAL then
      T[I] := bcR;

  { W4: a single separator between two numbers of the same type joins them. }
  for I := 1 to N - 2 do
  begin
    if (T[I] = bcES) and (T[I - 1] = bcEN) and (T[I + 1] = bcEN) then
      T[I] := bcEN
    else if (T[I] = bcCS) and (T[I - 1] = bcEN) and (T[I + 1] = bcEN) then
      T[I] := bcEN
    else if (T[I] = bcCS) and (T[I - 1] = bcAN) and (T[I + 1] = bcAN) then
      T[I] := bcAN;
  end;

  { W5: terminators next to European numbers become European numbers. }
  I := 0;
  while I < N do
  begin
    if T[I] = bcET then
    begin
      J := I;
      while (J < N) and (T[J] = bcET) do
        Inc(J);
      if ((I > 0) and (T[I - 1] = bcEN)) or ((J < N) and (T[J] = bcEN)) then
        for K := I to J - 1 do
          T[K] := bcEN;
      I := J;
    end
    else
      Inc(I);
  end;

  { W6: remaining separators and terminators become neutral. }
  for I := 0 to N - 1 do
    if T[I] in [bcES, bcET, bcCS] then
      T[I] := bcON;

  { W7: European number after L becomes L. }
  for I := 0 to N - 1 do
    if (T[I] = bcEN) and (StrongBefore(I) = bcL) then
      T[I] := bcL;

  { N1 and N2: neutrals between two strong characters of the same direction
    take it; otherwise the embedding direction.  Numbers count as R. }
  I := 0;
  while I < N do
  begin
    if IsNeutral(T[I]) then
    begin
      J := I;
      while (J < N) and IsNeutral(T[J]) do
        Inc(J);
      if I = 0 then Prev := SOR
      else if T[I - 1] = bcL then Prev := bcL
      else Prev := bcR;
      if J >= N then Next := SOR
      else if T[J] = bcL then Next := bcL
      else Next := bcR;
      if Prev = Next then Strong := Prev else Strong := Embed;
      for K := I to J - 1 do
        T[K] := Strong;
      I := J;
    end
    else
      Inc(I);
  end;

  { I1 and I2. }
  for I := 0 to N - 1 do
  begin
    if (Base and 1) = 0 then
    begin
      case T[I] of
        bcR: Result[I] := Base + 1;
        bcAN, bcEN: Result[I] := Base + 2;
      else
        Result[I] := Base;
      end;
    end
    else
    begin
      case T[I] of
        bcL, bcEN, bcAN: Result[I] := Base + 1;
      else
        Result[I] := Base;
      end;
    end;
  end;
end;

function ToCodePoints(const S: UnicodeString): TCardinalDynArray;
var
  I, N, K: Integer;
  C, D: Cardinal;
begin
  Result := nil;
  SetLength(Result, Length(S));
  K := 0;
  I := 1;
  N := Length(S);
  while I <= N do
  begin
    C := Ord(S[I]);
    if (C >= $D800) and (C <= $DBFF) and (I < N) then
    begin
      D := Ord(S[I + 1]);
      if (D >= $DC00) and (D <= $DFFF) then
      begin
        C := $10000 + ((C - $D800) shl 10) + (D - $DC00);
        Inc(I);
      end;
    end;
    Result[K] := C;
    Inc(K);
    Inc(I);
  end;
  SetLength(Result, K);
end;

function MirroredCodePoint(CP: Cardinal): Cardinal;
const
  Pairs: array[0..24, 0..1] of Cardinal = (
    ($0028, $0029), ($003C, $003E), ($005B, $005D), ($007B, $007D),
    ($00AB, $00BB), ($2039, $203A), ($2045, $2046), ($207D, $207E),
    ($208D, $208E), ($2208, $220B), ($2264, $2265), ($226A, $226B),
    ($2308, $2309), ($230A, $230B), ($2329, $232A), ($27E8, $27E9),
    ($3008, $3009), ($300A, $300B), ($300C, $300D), ($300E, $300F),
    ($3010, $3011), ($FF08, $FF09), ($FF1C, $FF1E), ($FF3B, $FF3D),
    ($FF5B, $FF5D));
var
  I: Integer;
begin
  for I := Low(Pairs) to High(Pairs) do
    if CP = Pairs[I, 0] then
      Exit(Pairs[I, 1])
    else if CP = Pairs[I, 1] then
      Exit(Pairs[I, 0]);
  Result := CP;
end;

function VisualOrder(const Levels: TByteDynArray): TIntegerDynArray;
var
  N, I, J, Hi, Lo, Lev, Tmp, Lft, Rgt: Integer;
begin
  N := Length(Levels);
  Result := nil;
  SetLength(Result, N);
  for I := 0 to N - 1 do
    Result[I] := I;
  if N = 0 then
    Exit;
  Hi := 0;
  Lo := 255;
  for I := 0 to N - 1 do
  begin
    if Levels[I] > Hi then Hi := Levels[I];
    if (Levels[I] and 1 = 1) and (Levels[I] < Lo) then Lo := Levels[I];
  end;
  if Lo = 255 then
    Exit;                       { no right-to-left items }
  for Lev := Hi downto Lo do
  begin
    I := 0;
    while I < N do
    begin
      if Levels[Result[I]] >= Lev then
      begin
        J := I;
        while (J + 1 < N) and (Levels[Result[J + 1]] >= Lev) do
          Inc(J);
        { reverse Result[I..J] }
        Lft := I;
        Rgt := J;
        while Lft < Rgt do
        begin
          Tmp := Result[Lft];
          Result[Lft] := Result[Rgt];
          Result[Rgt] := Tmp;
          Inc(Lft);
          Dec(Rgt);
        end;
        I := J + 1;
      end
      else
        Inc(I);
    end;
  end;
end;

end.
