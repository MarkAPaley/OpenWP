unit UnicodeUtils;

{ Code-point aware helpers over UnicodeString (UTF-16).

  Logical text positions in the document model count Unicode code points,
  never UTF-8 bytes and never raw UTF-16 units, so a character outside the
  Basic Multilingual Plane (a surrogate pair) is one position.  Grapheme
  clusters (combining marks, for example Hebrew nikud) are a later layer;
  this unit is the code-point foundation they build on. }

{$I defines.inc}

interface

function IsHighSurrogate(C: WideChar): Boolean;
function IsLowSurrogate(C: WideChar): Boolean;

{ Number of Unicode code points in S. }
function CodePointLength(const S: UnicodeString): SizeInt;

{ 1-based UTF-16 index at which code point number CP (0-based) starts.
  CP = CodePointLength(S) yields Length(S) + 1.  Raises ERangeError if CP is
  outside 0..CodePointLength(S). }
function CodePointToIndex(const S: UnicodeString; CP: SizeInt): SizeInt;

{ Substring by code points (0-based start). }
function CopyCodePoints(const S: UnicodeString; StartCP, CountCP: SizeInt): UnicodeString;

{ True when S is well-formed UTF-16 (no unpaired surrogates). }
function IsWellFormedUtf16(const S: UnicodeString): Boolean;

{ True when every character of S may be stored in an XML 1.0 document and
  in a paragraph (tab is allowed; other control characters, including line
  breaks, are not: paragraph breaks are structure, not characters). }
function IsStorableText(const S: UnicodeString): Boolean;

implementation

uses
  SysUtils;

function IsHighSurrogate(C: WideChar): Boolean;
begin
  Result := (Ord(C) >= $D800) and (Ord(C) <= $DBFF);
end;

function IsLowSurrogate(C: WideChar): Boolean;
begin
  Result := (Ord(C) >= $DC00) and (Ord(C) <= $DFFF);
end;

function CodePointLength(const S: UnicodeString): SizeInt;
var
  I, N: SizeInt;
begin
  Result := 0;
  I := 1;
  N := Length(S);
  while I <= N do
  begin
    if IsHighSurrogate(S[I]) and (I < N) and IsLowSurrogate(S[I + 1]) then
      Inc(I, 2)
    else
      Inc(I);
    Inc(Result);
  end;
end;

function CodePointToIndex(const S: UnicodeString; CP: SizeInt): SizeInt;
var
  I, N, Count: SizeInt;
begin
  if CP < 0 then
    raise ERangeError.CreateFmt('Negative code point offset: %d', [CP]);
  I := 1;
  N := Length(S);
  Count := 0;
  while (Count < CP) and (I <= N) do
  begin
    if IsHighSurrogate(S[I]) and (I < N) and IsLowSurrogate(S[I + 1]) then
      Inc(I, 2)
    else
      Inc(I);
    Inc(Count);
  end;
  if Count < CP then
    raise ERangeError.CreateFmt('Code point offset %d is beyond the text', [CP]);
  Result := I;
end;

function CopyCodePoints(const S: UnicodeString; StartCP, CountCP: SizeInt): UnicodeString;
var
  FirstIdx, LastIdx: SizeInt;
begin
  if CountCP <= 0 then
    Exit('');
  FirstIdx := CodePointToIndex(S, StartCP);
  LastIdx := CodePointToIndex(S, StartCP + CountCP);
  Result := Copy(S, FirstIdx, LastIdx - FirstIdx);
end;

function IsWellFormedUtf16(const S: UnicodeString): Boolean;
var
  I, N: SizeInt;
begin
  Result := True;
  I := 1;
  N := Length(S);
  while I <= N do
  begin
    if IsHighSurrogate(S[I]) then
    begin
      if (I < N) and IsLowSurrogate(S[I + 1]) then
        Inc(I, 2)
      else
        Exit(False);
    end
    else if IsLowSurrogate(S[I]) then
      Exit(False)
    else
      Inc(I);
  end;
end;

function IsStorableText(const S: UnicodeString): Boolean;
var
  I: SizeInt;
  C: Word;
begin
  if not IsWellFormedUtf16(S) then
    Exit(False);
  for I := 1 to Length(S) do
  begin
    C := Ord(S[I]);
    if (C < $20) and (C <> 9) then
      Exit(False);
    if (C = $FFFE) or (C = $FFFF) then
      Exit(False);
  end;
  Result := True;
end;

end.
