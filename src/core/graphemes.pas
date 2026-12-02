unit Graphemes;

{ Grapheme clusters: what a reader takes for one character, such as a letter
  with its combining marks (Hebrew nikud, an accent typed as a separate
  mark), an emoji built with zero-width joiners, modifiers and variation
  selectors, a flag (a pair of regional indicators) or a Korean syllable
  spelled with conjoining jamo.  The caret moves and Delete removes whole
  clusters; Backspace peels a mark off its letter.

  A practical subset of UAX #29 extended grapheme clusters: controls break
  (GB4, GB5), Hangul syllable sequences join (GB6-GB8), Extend, ZWJ and
  spacing marks join (GB9, GB9a), an emoji ZWJ sequence joins (GB11, with a
  range list standing in for Extended_Pictographic) and regional indicators
  pair (GB12, GB13).  Prepend (GB9b) is left out.  Categories come from
  FPC's unicodedata tables.

  The functions take code points with 0 standing for a code (a formatting
  code between characters), which breaks on both sides. }

{$I defines.inc}

interface

{ True when a cluster may end between ACPs[AIndex - 1] and ACPs[AIndex];
  always True at 0 and at Length(ACPs). }
function IsGraphemeBoundary(const ACPs: array of Cardinal; AIndex: Integer): Boolean;
{ The nearest boundary after (before) AIndex. }
function NextGraphemeBoundary(const ACPs: array of Cardinal; AIndex: Integer): Integer;
function PreviousGraphemeBoundary(const ACPs: array of Cardinal; AIndex: Integer): Integer;
{ A combining mark (Mn, Mc, Me): what Backspace takes off a letter alone. }
function IsCombiningMark(CP: Cardinal): Boolean;

implementation

uses
  unicodedata;

const
  ZWJ = $200D;
  ZWNJ = $200C;

function Category(CP: Cardinal): Byte; inline;
begin
  if CP > $10FFFF then
    Exit(UGC_Unassigned);
  Result := GetProps(CP)^.Category;
end;

function IsCombiningMark(CP: Cardinal): Boolean;
begin
  Result := (CP <> 0) and (Category(CP) in [UGC_NonSpacingMark, UGC_CombiningMark, UGC_EnclosingMark]);
end;

function IsRegional(CP: Cardinal): Boolean; inline;
begin
  Result := (CP >= $1F1E6) and (CP <= $1F1FF);
end;

{ Joins the character before it (Grapheme_Cluster_Break Extend, ZWJ or
  SpacingMark). }
function IsExtend(CP: Cardinal): Boolean;
begin
  Result := (CP = ZWJ) or (CP = ZWNJ) or
    ((CP >= $1F3FB) and (CP <= $1F3FF)) or     { emoji skin-tone modifiers }
    ((CP >= $E0020) and (CP <= $E007F)) or     { tags (subdivision flags) }
    IsCombiningMark(CP);
end;

function IsControl(CP: Cardinal): Boolean;
begin
  if (CP = 13) or (CP = 10) then
    Exit(True);
  case Category(CP) of
    UGC_Control, UGC_LineSeparator, UGC_ParagraphSeparator:
      Result := True;
    UGC_Format:
      Result := (CP <> ZWJ) and (CP <> ZWNJ) and not ((CP >= $E0020) and (CP <= $E007F));
  else
    Result := False;
  end;
end;

{ Extended_Pictographic, near enough: the emoji blocks and the older symbols
  that have emoji forms. }
function IsPictographic(CP: Cardinal): Boolean;

  function Within(ALow, AHigh: Cardinal): Boolean; inline;
  begin
    Result := (CP >= ALow) and (CP <= AHigh);
  end;

begin
  Result := (CP = $00A9) or (CP = $00AE) or (CP = $203C) or (CP = $2049) or
    (CP = $2122) or (CP = $2139) or Within($2194, $2199) or Within($21A9, $21AA) or
    Within($231A, $231B) or (CP = $2328) or (CP = $23CF) or Within($23E9, $23F3) or
    Within($23F8, $23FA) or (CP = $24C2) or Within($25AA, $25AB) or (CP = $25B6) or
    (CP = $25C0) or Within($25FB, $25FE) or Within($2600, $27BF) or
    Within($2934, $2935) or Within($2B05, $2B07) or Within($2B1B, $2B1C) or
    (CP = $2B50) or (CP = $2B55) or (CP = $3030) or (CP = $303D) or (CP = $3297) or
    (CP = $3299) or
    (Within($1F000, $1FAFF) and not IsRegional(CP) and not Within($1F3FB, $1F3FF)) or
    Within($1FC00, $1FFFD);
end;

type
  THangul = (hNone, hL, hV, hT, hLV, hLVT);

function HangulOf(CP: Cardinal): THangul;
begin
  if ((CP >= $1100) and (CP <= $115F)) or ((CP >= $A960) and (CP <= $A97C)) then
    Result := hL
  else if ((CP >= $1160) and (CP <= $11A7)) or ((CP >= $D7B0) and (CP <= $D7C6)) then
    Result := hV
  else if ((CP >= $11A8) and (CP <= $11FF)) or ((CP >= $D7CB) and (CP <= $D7FB)) then
    Result := hT
  else if (CP >= $AC00) and (CP <= $D7A3) then
  begin
    if (CP - $AC00) mod 28 = 0 then
      Result := hLV
    else
      Result := hLVT;
  end
  else
    Result := hNone;
end;

function IsGraphemeBoundary(const ACPs: array of Cardinal; AIndex: Integer): Boolean;
var
  Prev, Cur: Cardinal;
  HP, HC: THangul;
  J, N: Integer;
begin
  if (AIndex <= 0) or (AIndex >= Length(ACPs)) then
    Exit(True);
  Prev := ACPs[AIndex - 1];
  Cur := ACPs[AIndex];
  if (Prev = 0) or (Cur = 0) then
    Exit(True);                                       { a code between }
  if IsControl(Prev) or IsControl(Cur) then
    Exit(True);                                       { GB4, GB5 }
  HP := HangulOf(Prev);
  HC := HangulOf(Cur);
  if (HP = hL) and (HC in [hL, hV, hLV, hLVT]) then
    Exit(False);                                      { GB6 }
  if (HP in [hLV, hV]) and (HC in [hV, hT]) then
    Exit(False);                                      { GB7 }
  if (HP in [hLVT, hT]) and (HC = hT) then
    Exit(False);                                      { GB8 }
  if IsExtend(Cur) or (Category(Cur) = UGC_CombiningMark) then
    Exit(False);                                      { GB9, GB9a }
  if (Prev = ZWJ) and IsPictographic(Cur) then
  begin
    { GB11: a pictograph, any extenders, ZWJ, then this pictograph. }
    J := AIndex - 2;
    while (J >= 0) and (ACPs[J] <> 0) and IsExtend(ACPs[J]) and (ACPs[J] <> ZWJ) do
      Dec(J);
    if (J >= 0) and (ACPs[J] <> 0) and IsPictographic(ACPs[J]) then
      Exit(False);
  end;
  if IsRegional(Prev) and IsRegional(Cur) then
  begin
    { GB12, GB13: flags pair regional indicators from the start of a run. }
    N := 0;
    J := AIndex - 1;
    while (J >= 0) and IsRegional(ACPs[J]) do
    begin
      Inc(N);
      Dec(J);
    end;
    if Odd(N) then
      Exit(False);
  end;
  Result := True;                                     { GB999 }
end;

function NextGraphemeBoundary(const ACPs: array of Cardinal; AIndex: Integer): Integer;
begin
  Result := AIndex + 1;
  if Result < 0 then
    Result := 0;
  while (Result < Length(ACPs)) and not IsGraphemeBoundary(ACPs, Result) do
    Inc(Result);
  if Result > Length(ACPs) then
    Result := Length(ACPs);
end;

function PreviousGraphemeBoundary(const ACPs: array of Cardinal; AIndex: Integer): Integer;
begin
  Result := AIndex - 1;
  if Result > Length(ACPs) then
    Result := Length(ACPs);
  while (Result > 0) and not IsGraphemeBoundary(ACPs, Result) do
    Dec(Result);
  if Result < 0 then
    Result := 0;
end;

end.
