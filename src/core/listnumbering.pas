unit ListNumbering;

{ Bulleted and numbered lists: what goes in front of each item, and where.

  A list is made by [List] codes (TListElement), which carry on like the
  other paragraph codes.  The marker of an item is worked out while going
  through the paragraphs in order, with one counter per level:

    * a numbered item at level L counts up the counter of L (or takes the
      code's restart number) and resets the levels below it;
    * a bulleted item resets the levels below it and counts nothing;
    * body text (lsBody) changes nothing, so the numbering goes on after it;
    * a paragraph that is not in a list resets every counter, so a list
      that starts again later starts from 1.

  Numbering schemes, level 1 to 9 (WordPerfect's outline styles):
    Paragraph   1.  a.  i.  (1)  (a)  (i)  1)  a)  i)
    Outline     I.  A.  1.  a.   (1)  (a)  i)  a)  1)
    Legal       1   1.1   1.1.1   ... (the numbers of the levels above, then
                this one; a level above that has no item yet counts as 1)
  Bullets are a dot, a ring and a square, repeating.

  Placement: each level indents the text by ListLevelStep from the paragraph's
  left indent (the right one for right-to-left text), and the marker sits
  ListMarkerOffset after the previous level's text position (Legal numbers,
  being wider, start at that position).  The first-line indent does not apply
  to list items; body text is indented like the text of its level and keeps
  the first-line indent.  The layout, and exporters that write lists as plain
  text, share these functions so that they agree. }

{$I defines.inc}

interface

uses
  SysUtils, DocumentTokens, Formatting, DocumentModel;

const
  ListLevelStep = 36.0;        { points: 0.5" per level }
  ListMarkerOffset = 18.0;     { points: the marker is 0.25" in from its level }
  ListMarkerGap = 4.0;         { points: least room between marker and text }

type
  TListCounters = record
    N: array[1..MaxListLevel] of Integer;
  end;

procedure ResetListCounters(out C: TListCounters);
function ListCountersEqual(const A, B: TListCounters): Boolean;

{ The restart number of a paragraph: Start of its last list code, or 0. }
function ParagraphListStart(P: TParagraph): Integer;

{ Moves the counters past one paragraph whose (paragraph) formatting has
  AStyle, AScheme and ALevel, and returns its marker; empty when it has none
  (not in a list, or body text). }
function NextListMarker(var C: TListCounters; AStyle: TListStyle;
  AScheme: TNumberScheme; ALevel, AStart: Integer): UnicodeString;

{ The marker for an item: the bullet of the level, or the number in the
  level's format.  For Legal numbering the counters give the levels above. }
function ListMarkerText(AStyle: TListStyle; AScheme: TNumberScheme;
  ALevel: Integer; const C: TListCounters): UnicodeString;

{ Distance in points from the paragraph's (start) indent to the text of an
  item (and of body text), and to its marker. }
function ListTextIndent(ALevel: Integer): Double;

type
  TListNumKind = (lnDecimal, lnLowerLetter, lnUpperLetter, lnLowerRoman, lnUpperRoman);

{ For exporters that write real lists: how level ALevel of a numbered list
  in AScheme shows its number: the kind of number between APrefix and
  ASuffix ("(" and ")" for "(a)").  Legal numbers show every level from 1
  down, as decimals joined by "."; this returns lnDecimal with no prefix or
  suffix for them. }
procedure ListLevelFormat(AScheme: TNumberScheme; ALevel: Integer;
  out AKind: TListNumKind; out APrefix, ASuffix: UnicodeString);
function ListMarkerIndent(ALevel: Integer; AScheme: TNumberScheme = nsParagraph): Double;

{ For exporters that write list items as text: moves the counters past
  paragraph P, whose paragraph formatting is AFmt, and returns the marker
  (empty when P has none).  For an item, AFmt's indents are
  changed to place it: with AHanging the text is indented to its level and
  the first line hangs back to the marker, so that "marker, tab, text" lines
  up as the layout draws it; without, the whole paragraph is indented to the
  marker (for formats without a first-line indent).  Body text is indented
  to its level's text.  The start indent is the right one for right-to-left
  paragraphs (ARTL). }
function FlattenListItem(var C: TListCounters; P: TParagraph;
  var AFmt: TFormattingState; ARTL, AHanging: Boolean): UnicodeString;

{ For importers, called once for every paragraph in order, after its other
  codes: appends to Par the list code that gives it AStyle, ALevel and
  AScheme (none when nothing changes; lsNone ends a list), and moves C, the
  counters as OpenWP will count them, past it.  ANumber is the number the
  source gave a numbered item; when OpenWP would count it differently (the
  source restarted or continued a list) the code gets it as its restart
  number, so the numbers stay as they were. }
procedure AppendImportedListCode(Doc: TDocument; Par: TParagraph;
  var State: TFormattingState; var C: TListCounters; AStyle: TListStyle;
  ALevel: Integer; AScheme: TNumberScheme; ANumber: Integer);

implementation

function ClampLevel(ALevel: Integer): Integer;
begin
  if ALevel < 1 then
    Result := 1
  else if ALevel > MaxListLevel then
    Result := MaxListLevel
  else
    Result := ALevel;
end;

function FlattenListItem(var C: TListCounters; P: TParagraph;
  var AFmt: TFormattingState; ARTL, AHanging: Boolean): UnicodeString;
var
  Add: Double;
begin
  Result := NextListMarker(C, AFmt.ListStyle, AFmt.ListScheme, AFmt.ListLevel,
    ParagraphListStart(P));
  if AFmt.ListStyle = lsNone then
    Exit;
  if AFmt.ListStyle = lsBody then
    Add := ListTextIndent(AFmt.ListLevel)
  else if AHanging then
  begin
    Add := ListTextIndent(AFmt.ListLevel);
    AFmt.FirstLineIndent := ListMarkerIndent(AFmt.ListLevel, AFmt.ListScheme) - Add;
  end
  else
  begin
    Add := ListMarkerIndent(AFmt.ListLevel, AFmt.ListScheme);
    AFmt.FirstLineIndent := 0;
  end;
  if ARTL then
    AFmt.RightIndent := AFmt.RightIndent + Add
  else
    AFmt.LeftIndent := AFmt.LeftIndent + Add;
end;

function LetterNumber(N: Integer; AUpper: Boolean): UnicodeString;
var
  Reps, I: Integer;
  Ch: WideChar;
begin
  { a ... z, then aa ... zz, and so on, as word processors do. }
  Reps := (N - 1) div 26 + 1;
  if AUpper then
    Ch := WideChar(Ord('A') + (N - 1) mod 26)
  else
    Ch := WideChar(Ord('a') + (N - 1) mod 26);
  Result := '';
  for I := 1 to Reps do
    Result := Result + Ch;
end;

function ListCountersEqual(const A, B: TListCounters): Boolean;
var
  I: Integer;
begin
  for I := 1 to MaxListLevel do
    if A.N[I] <> B.N[I] then
      Exit(False);
  Result := True;
end;

function NextListMarker(var C: TListCounters; AStyle: TListStyle;
  AScheme: TNumberScheme; ALevel, AStart: Integer): UnicodeString;
var
  I: Integer;
begin
  if AStyle = lsNone then
  begin
    ResetListCounters(C);
    Exit('');
  end;
  if AStyle = lsBody then
    Exit('');
  ALevel := ClampLevel(ALevel);
  for I := ALevel + 1 to MaxListLevel do
    C.N[I] := 0;
  if AStyle = lsNumber then
  begin
    if AStart > 0 then
      C.N[ALevel] := AStart
    else
      Inc(C.N[ALevel]);
  end;
  Result := ListMarkerText(AStyle, AScheme, ALevel, C);
end;

function ParagraphListStart(P: TParagraph): Integer;
var
  EI: Integer;
begin
  Result := 0;
  for EI := P.Count - 1 downto 0 do
    if P[EI].Kind = ikList then
      Exit(TListElement(P[EI]).Start);
end;

procedure ResetListCounters(out C: TListCounters);
var
  I: Integer;
begin
  for I := 1 to MaxListLevel do
    C.N[I] := 0;
end;

function RomanNumber(N: Integer): UnicodeString;
const
  Values: array[0..12] of Integer = (1000, 900, 500, 400, 100, 90, 50, 40, 10, 9, 5, 4, 1);
  Digits: array[0..12] of string = ('m', 'cm', 'd', 'cd', 'c', 'xc', 'l', 'xl', 'x', 'ix',
    'v', 'iv', 'i');
var
  I: Integer;
begin
  Result := '';
  for I := 0 to High(Values) do
    while N >= Values[I] do
    begin
      Result := Result + UnicodeString(Digits[I]);
      Dec(N, Values[I]);
    end;
end;

type
  TNumFormat = (nfDecimal, nfLower, nfUpper, nfLowerRoman, nfUpperRoman);
  TNumWrap = (nwDot, nwParens, nwParen);    { 1.  (1)  1) }
  TLevelFormat = record
    Format: TNumFormat;
    Wrap: TNumWrap;
  end;

const
  ParagraphFormats: array[1..MaxListLevel] of TLevelFormat = (
    (Format: nfDecimal; Wrap: nwDot), (Format: nfLower; Wrap: nwDot),
    (Format: nfLowerRoman; Wrap: nwDot), (Format: nfDecimal; Wrap: nwParens),
    (Format: nfLower; Wrap: nwParens), (Format: nfLowerRoman; Wrap: nwParens),
    (Format: nfDecimal; Wrap: nwParen), (Format: nfLower; Wrap: nwParen),
    (Format: nfLowerRoman; Wrap: nwParen));
  OutlineFormats: array[1..MaxListLevel] of TLevelFormat = (
    (Format: nfUpperRoman; Wrap: nwDot), (Format: nfUpper; Wrap: nwDot),
    (Format: nfDecimal; Wrap: nwDot), (Format: nfLower; Wrap: nwDot),
    (Format: nfDecimal; Wrap: nwParens), (Format: nfLower; Wrap: nwParens),
    (Format: nfLowerRoman; Wrap: nwParen), (Format: nfLower; Wrap: nwParen),
    (Format: nfDecimal; Wrap: nwParen));

procedure AppendImportedListCode(Doc: TDocument; Par: TParagraph;
  var State: TFormattingState; var C: TListCounters; AStyle: TListStyle;
  ALevel: Integer; AScheme: TNumberScheme; ANumber: Integer);
var
  Probe: TListCounters;
  Start: Integer;
  E: TListElement;
begin
  ALevel := ClampLevel(ALevel);
  if AStyle <> lsNumber then
    AScheme := nsParagraph;
  Start := 0;
  if (AStyle = lsNumber) and (ANumber > 0) then
  begin
    Probe := C;
    NextListMarker(Probe, AStyle, AScheme, ALevel, 0);
    if Probe.N[ALevel] <> ANumber then
      Start := ANumber;
  end;
  E := TListElement.Create(AStyle, ALevel, Start, AScheme);
  if ApplyElement(State, E) then
    Doc.AppendElement(Par, E)
  else
    E.Free;
  NextListMarker(C, State.ListStyle, State.ListScheme, State.ListLevel, Start);
end;

function FormatNumberAs(N: Integer; F: TLevelFormat): UnicodeString;
begin
  if N < 1 then
    N := 1;
  case F.Format of
    nfLower: Result := LetterNumber(N, False);
    nfUpper: Result := LetterNumber(N, True);
    nfLowerRoman: Result := RomanNumber(N);
    nfUpperRoman: Result := UpperCase(RomanNumber(N));
  else
    Result := UnicodeString(IntToStr(N));
  end;
  case F.Wrap of
    nwParens: Result := '(' + Result + ')';
    nwParen: Result := Result + ')';
  else
    Result := Result + '.';
  end;
end;

function LegalNumber(ALevel: Integer; const C: TListCounters): UnicodeString;
var
  I, N: Integer;
begin
  Result := '';
  for I := 1 to ALevel do
  begin
    N := C.N[I];
    if N < 1 then
      N := 1;
    if I > 1 then
      Result := Result + '.';
    Result := Result + UnicodeString(IntToStr(N));
  end;
end;

procedure ListLevelFormat(AScheme: TNumberScheme; ALevel: Integer;
  out AKind: TListNumKind; out APrefix, ASuffix: UnicodeString);
const
  Kinds: array[TNumFormat] of TListNumKind = (lnDecimal, lnLowerLetter, lnUpperLetter,
    lnLowerRoman, lnUpperRoman);
var
  F: TLevelFormat;
begin
  ALevel := ClampLevel(ALevel);
  APrefix := '';
  ASuffix := '';
  if AScheme = nsLegal then
  begin
    AKind := lnDecimal;
    Exit;
  end;
  if AScheme = nsOutline then
    F := OutlineFormats[ALevel]
  else
    F := ParagraphFormats[ALevel];
  AKind := Kinds[F.Format];
  case F.Wrap of
    nwParens:
      begin
        APrefix := '(';
        ASuffix := ')';
      end;
    nwParen: ASuffix := ')';
  else
    ASuffix := '.';
  end;
end;

function ListMarkerIndent(ALevel: Integer; AScheme: TNumberScheme): Double;
begin
  Result := (ClampLevel(ALevel) - 1) * ListLevelStep;
  if AScheme <> nsLegal then
    Result := Result + ListMarkerOffset;
end;

function ListMarkerText(AStyle: TListStyle; AScheme: TNumberScheme;
  ALevel: Integer; const C: TListCounters): UnicodeString;
begin
  ALevel := ClampLevel(ALevel);
  case AStyle of
    lsBullet:
      case (ALevel - 1) mod 3 of
        0: Result := UnicodeString(WideChar($2022));     { bullet }
        1: Result := UnicodeString(WideChar($25E6));     { white bullet }
      else
        Result := UnicodeString(WideChar($25AA));        { small black square }
      end;
    lsNumber:
      case AScheme of
        nsOutline: Result := FormatNumberAs(C.N[ALevel], OutlineFormats[ALevel]);
        nsLegal: Result := LegalNumber(ALevel, C);
      else
        Result := FormatNumberAs(C.N[ALevel], ParagraphFormats[ALevel]);
      end;
  else
    Result := '';
  end;
end;

function ListTextIndent(ALevel: Integer): Double;
begin
  Result := ClampLevel(ALevel) * ListLevelStep;
end;

end.
