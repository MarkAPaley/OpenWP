unit TestWpd;

{ Tests for WordPerfect 5.x export and import, and WordPerfect 6+ import. }

{$I defines.inc}

interface

uses
  SysUtils, Classes, fpcunit, testregistry, DocumentTokens, Formatting,
  DocumentModel, WpdFormat, TestHelpers;

type
  TWpdTests = class(TTestCase)
  private
    function Through(ADoc: TDocument; out ALost: Integer): TDocument;
    function Dump(ADoc: TDocument): UnicodeString;
    function Plain(ADoc: TDocument): UnicodeString;
    procedure ExpectError(const ABytes: array of Byte);
  published
    procedure TextAndAttributesSurvive;
    procedure RelativeSizesSurvive;
    procedure ParagraphFormattingSurvives;
    procedure TabSetsSurvive;
    procedure RepeatingTabsSurvive;
    procedure TabCharactersAndPageBreaksSurvive;
    procedure PageSetupSurvives;
    procedure ExtendedCharactersSurvive;
    procedure UnmappableCharactersAreCounted;
    procedure HeaderIsAWordPerfect51Header;
    procedure RejectsOtherFiles;
    procedure ReadsHandBuiltCommonCodes;
    procedure ReadsHandBuiltWp6Document;
    procedure Wp6IndentsTabSetsAndHangingIndent;
    procedure Wp6HeadersAndFootnotes;
    procedure Wp6NewspaperColumns;
    procedure Wp6GraphicsRules;
    procedure HeadersFootersAndFootnotesSurvive;
    procedure ReadsHandBuiltWp5Notes;
    procedure SuppressCodesSurvive;
    procedure Wp6SuppressCode;
  end;

implementation

function TWpdTests.Through(ADoc: TDocument; out ALost: Integer): TDocument;
var
  M: TMemoryStream;
begin
  M := TMemoryStream.Create;
  try
    ALost := BuildWpdStream(ADoc, M);
    M.Position := 0;
    Result := TDocument.Create;
    try
      LoadDocumentFromWpdStream(Result, M);
    except
      Result.Free;
      raise;
    end;
  finally
    M.Free;
  end;
end;

function TWpdTests.Dump(ADoc: TDocument): UnicodeString;
var
  P, E: Integer;
begin
  Result := '';
  for P := 0 to ADoc.ParagraphCount - 1 do
  begin
    if P > 0 then
      Result := Result + ' // ';
    for E := 0 to ADoc.Paragraphs[P].Count - 1 do
    begin
      if E > 0 then
        Result := Result + ' | ';
      Result := Result + ADoc.Paragraphs[P][E].CodeLabel;
    end;
  end;
end;

function TWpdTests.Plain(ADoc: TDocument): UnicodeString;
var
  P, E: Integer;
begin
  Result := '';
  for P := 0 to ADoc.ParagraphCount - 1 do
  begin
    if P > 0 then
      Result := Result + #10;
    for E := 0 to ADoc.Paragraphs[P].Count - 1 do
      if ADoc.Paragraphs[P][E].Kind = ikText then
        Result := Result + TTextElement(ADoc.Paragraphs[P][E]).Text;
  end;
end;

procedure TWpdTests.TextAndAttributesSurvive;
var
  D, R: TDocument;
  P: TParagraph;
  Lost: Integer;
begin
  D := TDocument.Create;
  try
    P := D.Paragraphs[0];
    D.AppendText(P, 'Plain ');
    D.AppendElement(P, TToggleElement.Create(tgBold, True));
    D.AppendText(P, 'bold ');
    D.AppendElement(P, TToggleElement.Create(tgItalic, True));
    D.AppendElement(P, TToggleElement.Create(tgUnderline, True));
    D.AppendText(P, 'all three');
    D.AppendElement(P, TToggleElement.Create(tgBold, False));
    D.AppendElement(P, TToggleElement.Create(tgItalic, False));
    D.AppendElement(P, TToggleElement.Create(tgUnderline, False));
    D.AppendText(P, ' done');
    P := D.AppendParagraph;
    D.AppendText(P, 'Second paragraph');
    R := Through(D, Lost);
    try
      AssertEquals(0, Lost);
      AssertEquals(2, R.ParagraphCount);
      AssertU('text', 'Plain bold all three done'#10'Second paragraph', Plain(R));
      AssertEquals(Dump(D), Dump(R));
      AssertInvariants('read', R);
    finally
      R.Free;
    end;
  finally
    D.Free;
  end;
end;

procedure TWpdTests.RelativeSizesSurvive;
var
  D, R: TDocument;
  P: TParagraph;
  Lost: Integer;
begin
  D := TDocument.Create;
  try
    P := D.Paragraphs[0];
    D.AppendElement(P, TFontSizeElement.Create(RelativeSize(150)));
    D.AppendText(P, 'Big');
    D.AppendElement(P, TFontSizeElement.Create(RelativeSize(80)));
    D.AppendText(P, 'small');
    D.AppendElement(P, TFontSizeElement.Create(AbsoluteSize(24)));
    D.AppendText(P, 'huge');
    R := Through(D, Lost);
    try
      AssertU('text', 'Bigsmallhuge', Plain(R));
      AssertEquals(150.0, TFontSizeElement(R.Paragraphs[0][0]).Size.Value, 0.001);
      AssertEquals(80.0, TFontSizeElement(R.Paragraphs[0][2]).Size.Value, 0.001);
      AssertEquals(200.0, TFontSizeElement(R.Paragraphs[0][4]).Size.Value, 0.001);
    finally
      R.Free;
    end;
  finally
    D.Free;
  end;
end;

procedure TWpdTests.ParagraphFormattingSurvives;
var
  D, R: TDocument;
  P: TParagraph;
  Lost: Integer;
  S: TFormattingState;
begin
  D := TDocument.Create;
  try
    P := D.Paragraphs[0];
    D.AppendElement(P, TAlignmentElement.Create(paCenter));
    D.AppendText(P, 'Centred');
    P := D.AppendParagraph;
    D.AppendElement(P, TAlignmentElement.Create(paJustify));
    D.AppendElement(P, TIndentElement.Create(36, 18, 0));
    D.AppendElement(P, TSpacingElement.Create(0, 0, 1.5));
    D.AppendText(P, 'Justified and indented');
    P := D.AppendParagraph;
    D.AppendElement(P, TAlignmentElement.Create(paRight));
    D.AppendElement(P, TIndentElement.Create(0, 0, 0));
    D.AppendElement(P, TSpacingElement.Create(0, 0, 1));
    D.AppendText(P, 'Right');
    R := Through(D, Lost);
    try
      AssertEquals(3, R.ParagraphCount);
      S := DefaultFormattingState(R.Defaults);
      ApplyElement(S, R.Paragraphs[0][0]);
      AssertTrue(S.Alignment = paCenter);
      S := DefaultFormattingState(R.Defaults);
      ApplyElement(S, R.Paragraphs[1][0]);
      ApplyElement(S, R.Paragraphs[1][1]);
      ApplyElement(S, R.Paragraphs[1][2]);
      AssertTrue(S.Alignment = paJustify);
      AssertEquals(36.0, S.LeftIndent, 0.02);
      AssertEquals(18.0, S.RightIndent, 0.02);
      AssertEquals(1.5, S.LineSpacing, 0.001);
    finally
      R.Free;
    end;
  finally
    D.Free;
  end;
end;

procedure TWpdTests.TabSetsSurvive;
var
  D, R: TDocument;
  P: TParagraph;
  Lost: Integer;
  T: TTabSet;
begin
  D := TDocument.Create;
  try
    P := D.Paragraphs[0];
    D.AppendElement(P, TTabSetElement.Create(TabSetOf('72 180C 288R. 360D')));
    D.AppendText(P, 'x');
    R := Through(D, Lost);
    try
      AssertTrue(R.Paragraphs[0][0].Kind = ikTabSet);
      T := TTabSetElement(R.Paragraphs[0][0]).Tabs;
      AssertEquals(4, Length(T.Stops));
      AssertEquals(72.0, T.Stops[0].Pos, 0.05);
      AssertTrue(T.Stops[1].Kind = tkCenter);
      AssertTrue(T.Stops[2].Kind = tkRight);
      AssertTrue(T.Stops[2].Leader);
      AssertTrue(T.Stops[3].Kind = tkDecimal);
      AssertFalse(T.Stops[0].Leader);
    finally
      R.Free;
    end;
  finally
    D.Free;
  end;
end;

procedure TWpdTests.RepeatingTabsSurvive;
var
  D, R: TDocument;
  P: TParagraph;
  Lost: Integer;
  T: TTabSet;
begin
  D := TDocument.Create;
  try
    P := D.Paragraphs[0];
    D.AppendElement(P, TTabSetElement.Create(TabSetOf('every 54')));
    D.AppendText(P, 'x');
    R := Through(D, Lost);
    try
      T := TTabSetElement(R.Paragraphs[0][0]).Tabs;
      AssertEquals(0, Length(T.Stops));
      AssertEquals(54.0, T.RepeatEvery, 0.1);
    finally
      R.Free;
    end;
  finally
    D.Free;
  end;
end;

procedure TWpdTests.TabCharactersAndPageBreaksSurvive;
var
  D, R: TDocument;
  P: TParagraph;
  Lost: Integer;
begin
  D := TDocument.Create;
  try
    P := D.Paragraphs[0];
    D.AppendText(P, 'a'#9'b');
    D.AppendElement(P, TPageBreakElement.Create);
    D.AppendText(P, 'after');
    R := Through(D, Lost);
    try
      AssertEquals(1, R.ParagraphCount);
      AssertEquals(Dump(D), Dump(R));
      AssertU('text', 'a'#9'bafter', Plain(R));
    finally
      R.Free;
    end;
  finally
    D.Free;
  end;
end;

procedure TWpdTests.PageSetupSurvives;
var
  D, R: TDocument;
  P: TParagraph;
  Lost: Integer;
  Defs: TDocumentDefaults;
  S: TPageSetup;
begin
  D := TDocument.Create;
  try
    Defs := D.Defaults;
    Defs.PageSetup := A4Page;
    Defs.PageSetup.MarginLeft := 90;
    Defs.PageSetup.MarginTop := 54;
    D.Defaults := Defs;
    P := D.Paragraphs[0];
    D.AppendText(P, 'A4');
    P := D.AppendParagraph;
    S := LetterPage;
    S.MarginLeft := 36;
    D.AppendElement(P, TPageSetupElement.Create(S));
    D.AppendText(P, 'Letter');
    R := Through(D, Lost);
    try
      S := R.Defaults.PageSetup;
      AssertEquals(A4Page.Width, S.Width, 0.1);
      AssertEquals(A4Page.Height, S.Height, 0.1);
      AssertEquals(90.0, S.MarginLeft, 0.1);
      AssertEquals(54.0, S.MarginTop, 0.1);
      AssertTrue(R.Paragraphs[1][0].Kind = ikPageSetup);
      S := TPageSetupElement(R.Paragraphs[1][0]).Setup;
      AssertEquals(612.0, S.Width, 0.1);
      AssertEquals(36.0, S.MarginLeft, 0.1);
    finally
      R.Free;
    end;
  finally
    D.Free;
  end;
end;

procedure TWpdTests.ExtendedCharactersSurvive;
var
  D, R: TDocument;
  Lost: Integer;
  Txt: UnicodeString;
begin
  Txt := 'caf' + WideChar($E9) + ' na' + WideChar($EF) + 've ' + WideChar($DF) + ' ' +
    WideChar($2018) + 'q' + WideChar($2019) + ' ' + WideChar($201C) + 'x' + WideChar($201D) +
    ' ' + WideChar($20AC) + WideChar($A9) + ' ' + WideChar($3B1) + WideChar($3B2) + ' ' +
    HebrewHello + ' ' + WideChar($416) + WideChar($430) + WideChar($A0) + 'z';
  D := TDocument.Create;
  try
    D.AppendText(D.Paragraphs[0], Txt);
    R := Through(D, Lost);
    try
      AssertEquals(0, Lost);
      AssertU('text', Txt, Plain(R));
    finally
      R.Free;
    end;
  finally
    D.Free;
  end;
end;

procedure TWpdTests.UnmappableCharactersAreCounted;
var
  D, R: TDocument;
  Lost: Integer;
begin
  D := TDocument.Create;
  try
    D.AppendText(D.Paragraphs[0], 'a' + Astral + 'b' + WideChar($4E2D));
    R := Through(D, Lost);
    try
      AssertEquals(2, Lost);
      AssertU('text', 'a?b?', Plain(R));
    finally
      R.Free;
    end;
  finally
    D.Free;
  end;
end;

procedure TWpdTests.HeaderIsAWordPerfect51Header;
type
  THeadBytes = array[0..15] of Byte;
var
  D: TDocument;
  M: TMemoryStream;
  B: THeadBytes;
begin
  D := TDocument.Create;
  M := TMemoryStream.Create;
  try
    BuildWpdStream(D, M);
    M.Position := 0;
    B := Default(THeadBytes);
    M.ReadBuffer(B, 16);
    AssertEquals($FF, B[0]);
    AssertEquals(Ord('W'), B[1]);
    AssertEquals(Ord('P'), B[2]);
    AssertEquals(Ord('C'), B[3]);
    AssertEquals(16, B[4]);
    AssertEquals($0A, B[9]);
    AssertEquals(0, B[10]);
    AssertEquals(1, B[11]);
  finally
    M.Free;
    D.Free;
  end;
end;

procedure TWpdTests.ExpectError(const ABytes: array of Byte);
var
  D: TDocument;
  M: TMemoryStream;
  Raised: Boolean;
begin
  D := TDocument.Create;
  M := TMemoryStream.Create;
  try
    if Length(ABytes) > 0 then
      M.WriteBuffer(ABytes[0], Length(ABytes));
    M.Position := 0;
    Raised := False;
    try
      LoadDocumentFromWpdStream(D, M);
    except
      on EWpdError do
        Raised := True;
    end;
    AssertTrue('error expected', Raised);
  finally
    M.Free;
    D.Free;
  end;
end;

procedure TWpdTests.RejectsOtherFiles;
begin
  ExpectError([]);
  ExpectError([1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16]);
  { An unknown major version. }
  ExpectError([$FF, $57, $50, $43, 16, 0, 0, 0, 1, $0A, 3, 0, 0, 0, 0, 0, 65]);
  { WordPerfect 6 whose document pointer is past the end. }
  ExpectError([$FF, $57, $50, $43, 99, 0, 0, 0, 1, $0A, 2, 0, 0, 0, 0, 0, 65]);
  { Encrypted WordPerfect 6. }
  ExpectError([$FF, $57, $50, $43, 16, 0, 0, 0, 1, $0A, 2, 1, 1, 0, 0, 0, 65]);
  { Encrypted. }
  ExpectError([$FF, $57, $50, $43, 16, 0, 0, 0, 1, $0A, 0, 1, 1, 0, 0, 0, 65]);
end;

procedure TWpdTests.ReadsHandBuiltCommonCodes;
var
  D: TDocument;
  M: TMemoryStream;
  Body: array of Byte;
  I: Integer;
  Head: array[0..15] of Byte = ($FF, $57, $50, $43, 16, 0, 0, 0, 1, $0A, 0, 0, 0, 0, 0, 0);
  Raw: string;
begin
  { "Hi" + soft return + "there" + hard hyphen + hard space + hard return,
    then a centred line:  [Center] "T"  hard return, and an unknown fixed
    group (0xC6) that must be skipped. }
  Raw := 'Hi'#$0D'there'#$A9#$A0#$0A + #$C1#$E0#0#0#0#0#0#0#$C1 + 'T'#$0A +
    #$C6#1#2#3#$C6 + 'End';
  Body := nil;
  SetLength(Body, Length(Raw));
  for I := 1 to Length(Raw) do
    Body[I - 1] := Ord(Raw[I]);
  D := TDocument.Create;
  M := TMemoryStream.Create;
  try
    M.WriteBuffer(PByte(@Head)^, 16);   { untyped const: FPC misses the read }
    M.WriteBuffer(Body[0], Length(Body));
    M.Position := 0;
    LoadDocumentFromWpdStream(D, M);
    AssertEquals(3, D.ParagraphCount);
    AssertU('text', 'Hi there-' + WideChar($A0) + #10'T'#10'End', Plain(D));
    AssertTrue(D.Paragraphs[1][0].Kind = ikAlignment);
    AssertTrue(TAlignmentElement(D.Paragraphs[1][0]).Align = paCenter);
    AssertTrue(D.Paragraphs[2][0].Kind = ikAlignment);
  finally
    M.Free;
    D.Free;
  end;
end;

{ ---- WordPerfect 6 files built by hand ---- }

procedure Put(var B: TBytes; const AValues: array of Byte);
var
  I, N: Integer;
begin
  N := Length(B);
  SetLength(B, N + Length(AValues));
  for I := 0 to High(AValues) do
    B[N + I] := AValues[I];
end;

procedure PutStr(var B: TBytes; const S: string);
var
  I: Integer;
begin
  for I := 1 to Length(S) do
    Put(B, [Ord(S[I])]);
end;

procedure PutW(var B: TBytes; AValue: Integer);
begin
  Put(B, [AValue and $FF, (AValue shr 8) and $FF]);
end;

procedure PutL(var B: TBytes; AValue: Integer);
begin
  PutW(B, AValue and $FFFF);
  PutW(B, (AValue shr 16) and $FFFF);
end;

{ A variable-length group: [id][sub][size][flags]([n][ids])[non-deletable size]
  data [size][id]. }
procedure PutVar(var B: TBytes; AGroup, ASub: Byte; const APids: array of Word;
  const AData: array of Byte);
var
  Size, I: Integer;
begin
  Size := 1 + 1 + 2 + 1 + 2 + Length(AData) + 2 + 1;
  if Length(APids) > 0 then
    Size := Size + 1 + 2 * Length(APids);
  Put(B, [AGroup, ASub]);
  PutW(B, Size);
  if Length(APids) > 0 then
  begin
    Put(B, [$80, Length(APids)]);
    for I := 0 to High(APids) do
      PutW(B, APids[I]);
  end
  else
    Put(B, [0]);
  PutW(B, Length(AData));
  Put(B, AData);
  PutW(B, Size);
  Put(B, [AGroup]);
end;

{ Header, a prefix index with a font descriptor (packet 1) named AFont and the
  initial font (packet 2: font 1 at APointSize/50 points), then ABody. }
function Wp6File(const AFont: string; APointSize: Integer; const ABody: TBytes): TBytes;
const
  IndexAt = 16;
  Entries = 2;
var
  Font, Initial: TBytes;
  I, FontAt, InitialAt, BodyAt: Integer;
begin
  Font := nil;
  SetLength(Font, 22);                   { metrics, all zero }
  for I := 0 to 21 do
    Font[I] := 0;
  PutW(Font, Length(AFont) * 2 + 2);
  for I := 1 to Length(AFont) do
    PutW(Font, Ord(AFont[I]));
  PutW(Font, 0);
  Initial := nil;
  PutW(Initial, 1);
  PutW(Initial, 1);
  PutW(Initial, APointSize);

  FontAt := IndexAt + 14 * (Entries + 1);
  InitialAt := FontAt + Length(Font);
  BodyAt := InitialAt + Length(Initial);
  Result := nil;
  Put(Result, [$FF, Ord('W'), Ord('P'), Ord('C')]);
  PutL(Result, BodyAt);
  Put(Result, [1, $0A, 2, 1, 0, 0]);
  PutW(Result, IndexAt);
  { Index header, then one 14-byte entry per packet. }
  Put(Result, [2, 0]);
  PutW(Result, Entries + 1);
  Put(Result, [0, 0, 0, 0, 0, 0, 0, 0, 0, 0]);
  Put(Result, [0, $55, 1, 0, 0, 0]);
  PutL(Result, Length(Font));
  PutL(Result, FontAt);
  Put(Result, [0, $25, 1, 0, 0, 0]);
  PutL(Result, Length(Initial));
  PutL(Result, InitialAt);
  Put(Result, Font);
  Put(Result, Initial);
  Put(Result, ABody);
end;

{ As Wp6File, with a third packet: general text holding AText (a body
  stream), which headers and notes refer to as prefix id 3. }
function Wp6FileWithText(const ABody, AText: TBytes): TBytes;
const
  IndexAt = 16;
  Entries = 3;
var
  Font, Initial, Txt: TBytes;
  I, FontAt, InitialAt, TextAt, BodyAt: Integer;
begin
  Font := nil;
  SetLength(Font, 22);
  for I := 0 to 21 do
    Font[I] := 0;
  PutW(Font, 2 * 5 + 2);
  for I := 1 to 5 do
    PutW(Font, Ord('Arial'[I]));
  PutW(Font, 0);
  Initial := nil;
  PutW(Initial, 1);
  PutW(Initial, 1);
  PutW(Initial, 600);
  Txt := nil;
  PutW(Txt, 1);
  PutL(Txt, 0);
  PutL(Txt, Length(AText));
  Put(Txt, AText);

  FontAt := IndexAt + 14 * (Entries + 1);
  InitialAt := FontAt + Length(Font);
  TextAt := InitialAt + Length(Initial);
  BodyAt := TextAt + Length(Txt);
  Result := nil;
  Put(Result, [$FF, Ord('W'), Ord('P'), Ord('C')]);
  PutL(Result, BodyAt);
  Put(Result, [1, $0A, 2, 1, 0, 0]);
  PutW(Result, IndexAt);
  Put(Result, [2, 0]);
  PutW(Result, Entries + 1);
  Put(Result, [0, 0, 0, 0, 0, 0, 0, 0, 0, 0]);
  Put(Result, [0, $55, 1, 0, 0, 0]);
  PutL(Result, Length(Font));
  PutL(Result, FontAt);
  Put(Result, [0, $25, 1, 0, 0, 0]);
  PutL(Result, Length(Initial));
  PutL(Result, InitialAt);
  Put(Result, [0, $08, 1, 0, 0, 0]);
  PutL(Result, Length(Txt));
  PutL(Result, TextAt);
  Put(Result, Font);
  Put(Result, Initial);
  Put(Result, Txt);
  Put(Result, ABody);
end;

function LoadBytes(const AData: TBytes): TDocument;
var
  M: TMemoryStream;
begin
  M := TMemoryStream.Create;
  try
    M.WriteBuffer(AData[0], Length(AData));
    M.Position := 0;
    Result := TDocument.Create;
    try
      LoadDocumentFromWpdStream(Result, M);
    except
      Result.Free;
      raise;
    end;
  finally
    M.Free;
  end;
end;

function FindKind(P: TParagraph; AKind: TInlineKind): TInlineElement;
var
  I: Integer;
begin
  for I := 0 to P.Count - 1 do
    if P[I].Kind = AKind then
      Exit(P[I]);
  Result := nil;
end;

procedure TWpdTests.ReadsHandBuiltWp6Document;
var
  Body: TBytes;
  D: TDocument;
  E: TInlineElement;
begin
  Body := nil;
  { Left margin 1.5" before any text: the page margin. }
  PutVar(Body, $D2, $00, [], [1800 and $FF, 1800 shr 8]);
  { "Hello" soft-space "World", bold "Bold", e-acute (set 1, char 41), [HRt]. }
  PutStr(Body, 'Hello');
  Put(Body, [$80]);
  PutStr(Body, 'World');
  Put(Body, [$F2, 12, $F2]);
  PutStr(Body, 'Bold');
  Put(Body, [$F3, 12, $F3, $F0, 41, 1, $F0, $CC]);
  { [Center] at the start of a line, in a tab group with no position. }
  PutVar(Body, $E0, $40, [], [0, 0, 0, 0, 0, 0, 0, 0]);
  PutStr(Body, 'Title');
  Put(Body, [$CC]);
  { Deleted (undo) text and a footnote reference are not body text. }
  Put(Body, [$F1, 0, 0, 0, $F1]);
  PutStr(Body, 'Deleted');
  Put(Body, [$CC, $F1, 1, 0, 0, $F1]);
  PutStr(Body, 'After');
  PutVar(Body, $D7, $00, [], []);
  PutStr(Body, '1');
  PutVar(Body, $D7, $01, [], []);
  Put(Body, [$CC]);
  { Font size 10pt with the font as prefix id, then a hard page. }
  PutVar(Body, $D4, $1B, [1], [500 and $FF, 500 shr 8]);
  PutStr(Body, 'Small');
  Put(Body, [$C7]);
  { A table cell and the end of the table each end a paragraph. }
  PutStr(Body, 'Cell1');
  Put(Body, [$C6]);
  PutStr(Body, 'Cell2');
  Put(Body, [$BF]);
  { Line spacing 2.0 and full justification for what follows. }
  PutVar(Body, $D3, $01, [], [0, 0, 2, 0]);
  PutVar(Body, $D3, $05, [], [1]);
  PutStr(Body, 'End');
  D := LoadBytes(Wp6File('Arial-BoldMT', 550, Body));
  try
    AssertU('text', 'Hello WorldBold' + WideChar($E9) + #10'Title'#10'After' + WideChar($FFFC) +
      #10'Small'#10'Cell1'#10'Cell2'#10'End', Plain(D));
    AssertTrue('a footnote, without its stored number', FindKind(D.Paragraphs[2], ikFootnote) <> nil);
    AssertU('default font', 'Arial', D.Defaults.FontFamily);
    AssertEquals('base size', 11.0, D.Defaults.BaseFontSize, 1e-9);
    AssertEquals('page margin', 108.0, D.Defaults.PageSetup.MarginLeft, 1e-6);
    E := FindKind(D.Paragraphs[0], ikToggle);
    AssertTrue('bold', (E <> nil) and (TToggleElement(E).Toggle = tgBold));
    E := FindKind(D.Paragraphs[1], ikAlignment);
    AssertTrue('centred', (E <> nil) and (TAlignmentElement(E).Align = paCenter));
    E := FindKind(D.Paragraphs[2], ikAlignment);
    AssertTrue('centring ends with the line', (E <> nil) and
      (TAlignmentElement(E).Align = paStart));
    E := FindKind(D.Paragraphs[3], ikFontSize);
    AssertTrue('size', (E <> nil) and (TFontSizeElement(E).Size.Mode = fsmAbsolute));
    AssertEquals('10 pt', 10.0, TFontSizeElement(E).Size.Value, 1e-9);
    AssertTrue('no family change', FindKind(D.Paragraphs[3], ikFontFamily) = nil);
    AssertTrue('page break', FindKind(D.Paragraphs[3], ikPageBreak) <> nil);
    E := FindKind(D.Paragraphs[6], ikSpacing);
    AssertTrue('spacing', E <> nil);
    AssertEquals('double', 2.0, TSpacingElement(E).Line, 1e-9);
    E := FindKind(D.Paragraphs[6], ikAlignment);
    AssertTrue('justified', (E <> nil) and (TAlignmentElement(E).Align = paJustify));
  finally
    D.Free;
  end;
end;

procedure TWpdTests.Wp6IndentsTabSetsAndHangingIndent;
var
  Body: TBytes;
  D: TDocument;
  E: TInlineElement;
  T: TTabSet;
begin
  Body := nil;
  { Default 1" margins.  Tab set, absolute from the page edge: a left stop at
    2", a dot-leader right stop at 7", then a repeat entry is not used. }
  PutVar(Body, $D3, $04, [], [0, 0, 0, 2,
    $00, 2400 and $FF, 2400 shr 8,
    $12, 8400 and $FF, 8400 shr 8]);
  PutStr(Body, 'A');
  Put(Body, [$CC]);
  { [Lft Indent] to 1.5" (0x30: position right after the header), then
    [Back Tab] to 1", text: a hanging indent for this paragraph only. }
  PutVar(Body, $E0, $30, [], [1800 and $FF, 1800 shr 8]);
  PutVar(Body, $E0, $00, [], [1200 and $FF, 1200 shr 8]);
  PutStr(Body, 'Hanging');
  Put(Body, [$CC]);
  PutStr(Body, 'Plain');
  Put(Body, [$CC]);
  { Paragraph margin adjustment of 0.25" and a first-line indent of 0.5". }
  PutVar(Body, $D3, $0C, [], [300 and $FF, 300 shr 8]);
  PutVar(Body, $D3, $0B, [], [600 and $FF, 600 shr 8]);
  PutStr(Body, 'Adjusted');
  D := LoadBytes(Wp6File('Times New Roman Regular', 600, Body));
  try
    AssertU('text', 'A'#10'Hanging'#10'Plain'#10'Adjusted', Plain(D));
    AssertU('default font', 'Times New Roman', D.Defaults.FontFamily);
    E := FindKind(D.Paragraphs[0], ikTabSet);
    AssertTrue('tab set', E <> nil);
    T := TTabSetElement(E).Tabs;
    AssertEquals('two stops', 2, Length(T.Stops));
    AssertEquals('left at 1" from the margin', 72.0, T.Stops[0].Pos, 1e-6);
    AssertTrue('left', T.Stops[0].Kind = tkLeft);
    AssertEquals('right at 6"', 432.0, T.Stops[1].Pos, 1e-6);
    AssertTrue('right', T.Stops[1].Kind = tkRight);
    AssertTrue('leader', T.Stops[1].Leader);
    E := FindKind(D.Paragraphs[1], ikIndent);
    AssertTrue('indent', E <> nil);
    AssertEquals('left 0.5"', 36.0, TIndentElement(E).Left, 1e-6);
    AssertEquals('hanging', -36.0, TIndentElement(E).First, 1e-6);
    E := FindKind(D.Paragraphs[2], ikIndent);
    AssertTrue('indent ends with the paragraph', E <> nil);
    AssertEquals('back to 0', 0.0, TIndentElement(E).Left, 1e-6);
    AssertEquals('no hang', 0.0, TIndentElement(E).First, 1e-6);
    E := FindKind(D.Paragraphs[3], ikIndent);
    AssertTrue('adjusted', E <> nil);
    AssertEquals('quarter inch', 18.0, TIndentElement(E).Left, 1e-6);
    AssertEquals('first line', 36.0, TIndentElement(E).First, 1e-6);
  finally
    D.Free;
  end;
end;

procedure TWpdTests.Wp6NewspaperColumns;
var
  Body: TBytes;
  D: TDocument;
  E: TInlineElement;
begin
  Body := nil;
  { Define text columns: balanced newspaper, row spacing 0, two columns of
    half the width each (relative, 0x8000) with a fixed 0.5" (600 WPU) gap. }
  PutVar(Body, $D2, $02, [], [1, 0, 0, 0, 0, 2,
    0, $00, $80,
    1, 600 and $FF, 600 shr 8,
    0, $00, $80]);
  PutStr(Body, 'Left');
  Put(Body, [$C9]);                      { hard end of column }
  { [Lft Indent] measured from the page edge: 1" margin, a column of 3" and
    the gap of 0.5", then 0.25" into the second column. }
  PutVar(Body, $E0, $30, [], [5700 and $FF, 5700 shr 8]);
  PutStr(Body, 'Right');
  Put(Body, [$CC]);
  PutVar(Body, $D2, $02, [], [0, 0, 0, 0, 0, 1]);   { columns off }
  PutStr(Body, 'After');
  D := LoadBytes(Wp6File('Times New Roman Regular', 600, Body));
  try
    AssertU('text', 'Left'#10'Right'#10'After', Plain(D));
    E := FindKind(D.Paragraphs[0], ikColumns);
    AssertTrue('columns', E <> nil);
    AssertEquals('two', 2, TColumnsElement(E).Def.Count);
    AssertEquals('gap', 36.0, TColumnsElement(E).Def.Gap, 1e-6);
    AssertTrue('balanced', TColumnsElement(E).Def.Balanced);
    AssertTrue('column break ends the first paragraph',
      FindKind(D.Paragraphs[0], ikColumnBreak) <> nil);
    E := FindKind(D.Paragraphs[1], ikIndent);
    AssertTrue('indent', E <> nil);
    AssertEquals('inside the second column', 18.0, TIndentElement(E).Left, 1e-6);
    E := FindKind(D.Paragraphs[2], ikColumns);
    AssertTrue('columns off', E <> nil);
    AssertEquals('one', 1, TColumnsElement(E).Def.Count);
  finally
    D.Free;
  end;
end;

procedure TWpdTests.Wp6HeadersAndFootnotes;
var
  Body, Txt: TBytes;
  D: TDocument;
  H: THeaderFooterElement;
  N: TFootnoteElement;
begin
  { The text packet: "Page " and a page number display holding WordPerfect's
    last value "7", which becomes a page number code. }
  Txt := nil;
  PutStr(Txt, 'Page');
  Put(Txt, [$80]);
  PutVar(Txt, $DA, $04, [], []);
  PutStr(Txt, '7');
  PutVar(Txt, $DA, $05, [], []);
  Body := nil;
  { [Header A] on every page (bits 1 + 2), before any text. }
  PutVar(Body, $D6, $00, [3], [3]);
  PutStr(Body, 'Text');
  { A footnote whose stored number "1" is not body text. }
  PutVar(Body, $D7, $00, [3], []);
  PutStr(Body, '1');
  PutVar(Body, $D7, $01, [], []);
  { A space in the body is 0x80 (0x20 is a sharp s). }
  Put(Body, [$80]);
  PutStr(Body, 'more');
  Put(Body, [$CC]);
  { [Footer B] discontinued: no text packet. }
  PutVar(Body, $D6, $03, [], [0]);
  PutStr(Body, 'End');
  D := LoadBytes(Wp6FileWithText(Body, Txt));
  try
    AssertU('text', 'Text' + WideChar($FFFC) + ' more'#10'End', Plain(D));
    H := THeaderFooterElement(FindKind(D.Paragraphs[0], ikHeaderFooter));
    AssertTrue('header', H <> nil);
    AssertTrue('header A', H.Which = hfHeaderA);
    AssertTrue('every page', H.Occurrence = hoEveryPage);
    AssertU('header text', 'Page ' + WideChar($FFFC), H.Content.Paragraphs[0].PlainText);
    AssertTrue('page number code', FindKind(H.Content.Paragraphs[0], ikPageNumber) <> nil);
    N := TFootnoteElement(FindKind(D.Paragraphs[0], ikFootnote));
    AssertTrue('footnote', N <> nil);
    AssertU('note text', 'Page ' + WideChar($FFFC), N.Content.Paragraphs[0].PlainText);
    H := THeaderFooterElement(FindKind(D.Paragraphs[1], ikHeaderFooter));
    AssertTrue('footer', (H <> nil) and (H.Which = hfFooterB));
    AssertTrue('discontinued', H.Occurrence = hoDiscontinue);
  finally
    D.Free;
  end;
end;

procedure TWpdTests.HeadersFootersAndFootnotesSurvive;
var
  D, R, C: TDocument;
  P: TParagraph;
  H: THeaderFooterElement;
  N: TFootnoteElement;
  Lost: Integer;
begin
  D := TDocument.Create;
  try
    { [Header A] on every page: "Page " and the page number, then bold. }
    C := NewContentDocument(D.Defaults);
    D.AppendText(C.Paragraphs[0], 'Page ');
    D.AppendElement(C.Paragraphs[0], TPageNumberElement.Create);
    D.AppendText(C.Paragraphs[0], WideChar($FFFC) + ' ');
    D.AppendElement(C.Paragraphs[0], TToggleElement.Create(tgBold, True));
    D.AppendText(C.Paragraphs[0], 'Draft');
    P := D.Paragraphs[0];
    D.AppendElement(P, THeaderFooterElement.Create(hfHeaderA, hoEveryPage, C));
    D.AppendText(P, 'Body');
    { A footnote of two paragraphs. }
    C := NewContentDocument(D.Defaults);
    D.AppendText(C.Paragraphs[0], 'Note one');
    D.AppendText(C.AppendParagraph, 'Note two');
    D.AppendElement(P, TFootnoteElement.Create(C));
    D.AppendText(P, WideChar($FFFC) + ' after');
    { [Footer B] on odd pages and [Header B] discontinued. }
    P := D.AppendParagraph;
    C := NewContentDocument(D.Defaults);
    D.AppendText(C.Paragraphs[0], 'Foot');
    D.AppendElement(P, THeaderFooterElement.Create(hfFooterB, hoOddPages, C));
    D.AppendElement(P, THeaderFooterElement.Create(hfHeaderB, hoDiscontinue, nil));
    D.AppendText(P, 'End');
    { And an endnote. }
    C := NewContentDocument(D.Defaults);
    D.AppendText(C.Paragraphs[0], 'Late note');
    D.AppendElement(P, TFootnoteElement.Create(C, True));
    D.AppendText(P, WideChar($FFFC));
    R := Through(D, Lost);
    try
      AssertEquals(0, Lost);
      AssertU('text', 'Body' + WideChar($FFFC) + ' after'#10'End' + WideChar($FFFC), Plain(R));
      N := TFootnoteElement(FindKind(R.Paragraphs[1], ikFootnote));
      AssertTrue('an endnote', (N <> nil) and N.Endnote);
      AssertU('its text', 'Late note', Plain(N.Content));
      AssertEquals(Dump(D), Dump(R));
      AssertInvariants('read', R);
      H := THeaderFooterElement(FindKind(R.Paragraphs[0], ikHeaderFooter));
      AssertTrue('header A', (H <> nil) and (H.Which = hfHeaderA) and
        (H.Occurrence = hoEveryPage));
      AssertEquals('header', Dump(THeaderFooterElement(FindKind(D.Paragraphs[0],
        ikHeaderFooter)).Content), Dump(H.Content));
      AssertTrue('page number', FindKind(H.Content.Paragraphs[0], ikPageNumber) <> nil);
      N := TFootnoteElement(FindKind(R.Paragraphs[0], ikFootnote));
      AssertTrue('footnote', N <> nil);
      AssertU('note', 'Note one'#10'Note two', Plain(N.Content));
      H := THeaderFooterElement(R.Paragraphs[1][0]);
      AssertTrue('footer B', (H.Which = hfFooterB) and (H.Occurrence = hoOddPages));
      AssertU('footer', 'Foot', Plain(H.Content));
      H := THeaderFooterElement(R.Paragraphs[1][1]);
      AssertTrue('header B off', (H.Which = hfHeaderB) and (H.Occurrence = hoDiscontinue));
    finally
      R.Free;
    end;
  finally
    D.Free;
  end;
end;

{ A WordPerfect 5 group: [id][sub][size] data [size][sub][id]. }
procedure PutGroup5(var B: TBytes; AGroup, ASub: Byte; const AData: TBytes);
begin
  Put(B, [AGroup, ASub]);
  PutW(B, Length(AData) + 4);
  Put(B, AData);
  PutW(B, Length(AData) + 4);
  Put(B, [ASub, AGroup]);
end;

procedure TWpdTests.ReadsHandBuiltWp5Notes;
var
  B, G: TBytes;
  D: TDocument;
  N: TFootnoteElement;
  H: THeaderFooterElement;
  I: Integer;
begin
  B := nil;
  Put(B, [$FF, $57, $50, $43, 16, 0, 0, 0, 1, $0A, 0, 1, 0, 0, 0, 0]);
  { [Footer A] on even pages, mid-paragraph: "p" and ^B. }
  PutStr(B, 'A');
  G := nil;
  Put(G, [0, 0, 0, 0, 0, 0, 0, $04, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]);
  PutStr(G, 'p');
  Put(G, [$02]);
  PutGroup5(B, $D5, 2, G);
  { A footnote numbered 3 that runs on one more page: flags, number, 1, then
    2 * 2 + 9 bytes, then its text. }
  G := nil;
  Put(G, [0, 3, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]);
  PutStr(G, 'Foot');
  PutGroup5(B, $D6, 0, G);
  { An endnote: flags, number, 4 bytes, its text. }
  G := nil;
  Put(G, [0, 4, 0, 0, 0, 0, 0]);
  PutStr(G, 'End'#$0A'note');
  PutGroup5(B, $D6, 1, G);
  PutStr(B, 'Z');
  D := LoadBytes(B);
  try
    AssertU('text', 'A' + WideChar($FFFC) + WideChar($FFFC) + 'Z', Plain(D));
    H := THeaderFooterElement(FindKind(D.Paragraphs[0], ikHeaderFooter));
    AssertTrue('footer A', (H <> nil) and (H.Which = hfFooterA) and
      (H.Occurrence = hoEvenPages));
    AssertU('footer', 'p' + WideChar($FFFC), H.Content.Paragraphs[0].PlainText);
    AssertTrue('page number', FindKind(H.Content.Paragraphs[0], ikPageNumber) <> nil);
    N := TFootnoteElement(FindKind(D.Paragraphs[0], ikFootnote));
    AssertU('footnote', 'Foot', Plain(N.Content));
    N := nil;
    for I := D.Paragraphs[0].Count - 1 downto 0 do
      if D.Paragraphs[0][I].Kind = ikFootnote then
      begin
        N := TFootnoteElement(D.Paragraphs[0][I]);
        Break;
      end;
    AssertTrue('endnote', (N <> nil) and (N <> FindKind(D.Paragraphs[0], ikFootnote)));
    AssertTrue('read as one', N.Endnote);
    AssertFalse('the footnote is not', TFootnoteElement(FindKind(D.Paragraphs[0], ikFootnote)).Endnote);
    AssertU('endnote text', 'End'#10'note', Plain(N.Content));
    AssertInvariants('read', D);
  finally
    D.Free;
  end;
end;

procedure TWpdTests.SuppressCodesSurvive;
var
  D, R: TDocument;
  P: TParagraph;
  Lost: Integer;
  C: TPageNumberingElement;
begin
  D := TDocument.Create;
  try
    P := D.Paragraphs[0];
    D.AppendElement(P, TPageNumberingElement.CreateSuppress([spHeaderA, spFooterB, spPageNumber]));
    D.AppendText(P, 'Title');
    P := D.AppendParagraph;
    D.AppendText(P, 'Body ');
    D.AppendElement(P, TPageNumberingElement.CreateSuppress(SuppressAll));
    D.AppendText(P, 'more');
    R := Through(D, Lost);
    try
      AssertEquals(Dump(D), Dump(R));
      C := TPageNumberingElement(FindKind(R.Paragraphs[0], ikPageNumbering));
      AssertTrue('first', (C <> nil) and (C.Suppress = [spHeaderA, spFooterB, spPageNumber]));
      C := TPageNumberingElement(FindKind(R.Paragraphs[1], ikPageNumbering));
      AssertTrue('mid-paragraph, all', (C <> nil) and (C.Suppress = SuppressAll));
      AssertInvariants('read', R);
    finally
      R.Free;
    end;
  finally
    D.Free;
  end;
end;

procedure TWpdTests.Wp6SuppressCode;
var
  Body: TBytes;
  D: TDocument;
  C: TPageNumberingElement;
begin
  Body := nil;
  { Page group 2, Suppress: header B (8), footer A (16) and a watermark
    (64), which is not kept. }
  PutVar(Body, $D1, $02, [], [8 or 16 or 64]);
  PutStr(Body, 'Title');
  D := LoadBytes(Wp6File('Courier', 12, Body));
  try
    AssertU('text', 'Title', Plain(D));
    C := TPageNumberingElement(FindKind(D.Paragraphs[0], ikPageNumbering));
    AssertTrue('suppress code', (C <> nil) and (C.Action = pnaSuppress));
    AssertTrue('its parts', C.Suppress = [spHeaderB, spFooterA]);
  finally
    D.Free;
  end;
end;

{ Graphics rules (Box group, subgroup 3): a full-width one in an empty
  paragraph, a centred 3" thick one with spacing, and a line set 2" from
  the page's edge; a vertical rule is not read. }
procedure TWpdTests.Wp6GraphicsRules;

  function Rule(AFlags, AHFlags, AHPos, AThick, ALen, ATop, ABottom: Integer): TBytes;
  begin
    Result := nil;
    SetLength(Result, 14);                 { the 14 reserved bytes }
    FillChar(Result[0], 14, 0);
    PutW(Result, 18);                      { size of the positioning area }
    Put(Result, [AFlags, AHFlags]);
    PutW(Result, AHPos);
    Put(Result, [0, 2]);                   { column; vertically on the baseline }
    PutW(Result, 0);
    PutW(Result, AThick);
    PutW(Result, ALen);
    PutW(Result, ATop);
    PutW(Result, ABottom);
    PutW(Result, 9);                       { line definition: color use flag, colour }
    Put(Result, [0, 0, 0, 0, 0]);
  end;

var
  Body: TBytes;
  D: TDocument;
  O: THorzLineOptions;
  E: TInlineElement;
begin
  Body := nil;
  PutStr(Body, 'Above');
  Put(Body, [$CC]);
  { full, against the margins, the usual thin line, no spacing }
  PutVar(Body, $DF, 3, [1, 2], Rule(0, 1 or (3 shl 2), 0, 16, 7800, 0, 0));
  Put(Body, [$CC]);
  { centred, 3" long, 0.05" (3.6pt) thick, 0.1" above and below }
  PutVar(Body, $DF, 3, [1, 2], Rule(2, 1 or (2 shl 2), 0, 60, 3600, 120, 120));
  Put(Body, [$CC]);
  { set 2" from the page's left edge, 1" long }
  PutVar(Body, $DF, 3, [1, 2], Rule(0, 0, 2400, 16, 1200, 0, 0));
  Put(Body, [$CC]);
  { vertical: left out }
  PutVar(Body, $DF, 3, [1, 2], Rule(1, 1, 0, 16, 1200, 0, 0));
  PutStr(Body, 'End');
  D := LoadBytes(Wp6File('Times New Roman Regular', 600, Body));
  try
    AssertU('Above', D.Paragraphs[0].PlainText);
    E := FindKind(D.Paragraphs[1], ikHorzLine);
    AssertTrue('a full line', E <> nil);
    O := THorzLineElement(E).Options;
    AssertTrue('full', O.Align = laFull);
    AssertTrue('single', O.Style = lnSingle);
    AssertEquals('its own thickness', 0, O.Thickness, 1e-9);
    AssertTrue('automatic spacing', O.SpaceAbove < 0);
    E := FindKind(D.Paragraphs[2], ikHorzLine);
    AssertTrue('a centred line', E <> nil);
    O := THorzLineElement(E).Options;
    AssertTrue('centred', O.Align = laCenter);
    AssertEquals('3" long', 216, O.Length, 1e-6);
    AssertTrue('thick', O.Style = lnThick);
    AssertEquals('3.6pt thick', 3.6, O.Thickness, 1e-6);
    AssertEquals('space above', 7.2, O.SpaceAbove, 1e-6);
    AssertEquals('space below', 7.2, O.SpaceBelow, 1e-6);
    E := FindKind(D.Paragraphs[3], ikHorzLine);
    AssertTrue('a line set from the edge', E <> nil);
    O := THorzLineElement(E).Options;
    AssertTrue('set', O.Align = laSet);
    AssertEquals('2" from the edge', 144, O.Position, 1e-6);
    AssertEquals('1" long', 72, O.Length, 1e-6);
    AssertTrue('the vertical rule is left out', FindKind(D.Paragraphs[4], ikHorzLine) = nil);
    AssertU('End', D.Paragraphs[4].PlainText);
  finally
    D.Free;
  end;
end;

initialization
  RegisterTest(TWpdTests);

end.
