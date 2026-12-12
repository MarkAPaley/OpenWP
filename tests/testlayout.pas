unit TestLayout;

{ Tests for the bidirectional algorithm and the layout engine.  A fake
  measurer makes every character 10 units wide at 12 pt (scaled by size) and
  every line as tall as the font size, so expected numbers are exact. }

{$I defines.inc}

interface

uses
  SysUtils, Types, fpcunit, testregistry, DocumentTokens, Formatting,
  DocumentModel, Bidi, Layout, UnicodeUtils, Editor, RevealCodes, TestHelpers;

type
  TFixedMeasurer = class(TTextMeasurer)
  public
    function TextWidth(const AFont: TFontSpec; const AText: UnicodeString): Double; override;
    procedure FontMetrics(const AFont: TFontSpec; out AAscent, ADescent: Double); override;
  end;

  TBidiTests = class(TTestCase)
  private
    function Levels(const S: UnicodeString; ARTL: Boolean): string;
    function Order(const ALevels: array of Byte): string;
  published
    procedure ClassesOfSampleCharacters;
    procedure CodePointConversionRoundTrips;
    procedure PlainLatinIsLevelZero;
    procedure HebrewWordInLtrParagraph;
    procedure MixedHebrewAndLatin;
    procedure NumbersInsideHebrew;
    procedure LatinInsideRtlParagraph;
    procedure NikudStaysWithItsLetter;
    procedure VisualOrderReversesRuns;
    procedure VisualOrderNested;
    procedure BracketsAreMirroredInPairs;
  end;

  TLayoutTests = class(TTestCase)
  private
    Doc: TDocument;
    M: TFixedMeasurer;
    L: TDocumentLayout;
    procedure Make(AWidth: Double);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure ShortTextStaysOnOneLine;
    procedure WrapsAfterSpaces;
    procedure TrailingSpacesHangPastTheEdge;
    procedure LongWordIsSplitByCharacters;
    procedure CodesDoNotBreakAWord;
    procedure EmptyParagraphsHaveHeightAndStack;
    procedure LargerFontRaisesTheLine;
    procedure RtlParagraphIsRightAligned;
    procedure DirectionCarriesIntoLaterParagraphs;
    procedure TwoHebrewWordsAreReorderedVisually;
    procedure HebrewIsDrawnRightToLeftOnTheScreen;
    procedure CaretPointInLatinText;
    procedure CaretPointAtWrapBoundaryIsNextLine;
    procedure CaretPointInHebrew;
    procedure ColumnAtInvertsCaretPoint;
    procedure ColumnAtClampsOutsideTheLine;
    procedure ClickAtLineEndStaysBeforeHangingSpaces;
    procedure SelectionRectsAcrossLines;
    procedure SelectionRectsInHebrew;
    procedure LevelAtReportsDirection;
  end;

  { Pagination: 100 wide, pages 100 high, lines 12 high, so eight lines fit
    (96) and the gap between paragraphs is 4.  A word of nine letters and a
    space fills a line, so a paragraph of K words is K lines. }
  TPaginationTests = class(TTestCase)
  private
    Doc: TDocument;
    M: TFixedMeasurer;
    L: TDocumentLayout;
    function Words(K: Integer): UnicodeString;
    function AddPara(K: Integer): TParagraph;
    procedure Make(APageHeight: Double);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure ShortDocumentIsOnePage;
    procedure ParagraphsFlowToTheNextPage;
    procedure LongParagraphSplitsAcrossPages;
    procedure WidowControlMovesALineDown;
    procedure OrphanControlMovesTheWholeParagraph;
    procedure ShortParagraphsAreKeptTogether;
    procedure GapIsDroppedAtTheTopOfAPage;
    procedure PageBreakAfterAParagraph;
    procedure PageBreakInsideAParagraph;
    procedure PageBreakAtTheStartOfAParagraph;
    procedure LineTallerThanAPageStillGoesSomewhere;
    procedure WithoutPagesBreakCodesAreIgnored;
    procedure LineAtPointClampsWithinAPage;
    procedure EmptyDocumentHasOnePage;
  end;

  { The cache: only what changed is measured again, and the result is always
    the same as a fresh layout. }
  TIncrementalTests = class(TTestCase)
  private
    Doc: TDocument;
    M: TFixedMeasurer;
    L: TDocumentLayout;
    FUsePageSetup: Boolean;
    procedure BuildDoc(AParagraphs: Integer);
    procedure MakeLayout(APageHeight: Double);
    function MatchesFreshLayout: Boolean;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure UntouchedUpdateDoesNothing;
    procedure EditingOneParagraphRelaysOnlyIt;
    procedure OnePlacementWhenTheHeightDoesNotChange;
    procedure FormattingCodeAffectsOnlyUntilItIsUndone;
    procedure SplitAndMergeRelayLittle;
    procedure DefaultsChangeRelaysEverything;
    procedure WidthChangeRelaysEverything;
    procedure DeletedParagraphsLeaveTheCache;
    procedure RandomEditsKeepTheLayoutIdenticalToAFreshOne;
  end;

  { Newspaper columns: pages 210 wide and 100 high, two columns of 100 with
    a gap of 10, lines 12 high (eight to a column) and one nine-letter word
    to a line, as in TPaginationTests. }
  TColumnTests = class(TTestCase)
  private
    Doc: TDocument;
    M: TFixedMeasurer;
    L: TDocumentLayout;
    function Words(K: Integer): UnicodeString;
    function AddPara(K: Integer): TParagraph;
    procedure SetCols(P: TParagraph; ACount: Integer; ABalanced: Boolean = False);
    procedure Make;
    function MatchesFreshLayout: Boolean;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure LinesAreAsWideAsAColumn;
    procedure TextFlowsIntoTheSecondColumn;
    procedure AfterTheLastColumnComesTheNextPage;
    procedure ColumnsStartBelowTheTextBeforeThem;
    procedure TextAfterColumnsGoesBelowTheLongest;
    procedure ColumnBreakAfterAParagraph;
    procedure ColumnBreakInsideAParagraph;
    procedure ColumnBreakOutsideColumnsIsAPageBreak;
    procedure BreakInsideAWordStillBreaks;
    procedure PageBreakInColumnsStartsANewPage;
    procedure BalancedColumnsEndLevel;
    procedure BalancedColumnsAtTheEndOfTheDocument;
    procedure BalancedColumnsOnTheirLastPageOnly;
    procedure WithoutPagesColumnsOnlyNarrowTheLines;
    procedure ClickPicksTheColumn;
    procedure EditsMatchAFreshLayout;
    procedure EditorSetsColumnsForASelection;
  end;

implementation

{ TFixedMeasurer }

function TFixedMeasurer.TextWidth(const AFont: TFontSpec; const AText: UnicodeString): Double;
begin
  Result := 10.0 * CodePointLength(ExpandTabs(AText)) * AFont.Size / 12.0;
end;

procedure TFixedMeasurer.FontMetrics(const AFont: TFontSpec; out AAscent, ADescent: Double);
begin
  AAscent := AFont.Size * 0.8;
  ADescent := AFont.Size * 0.2;
end;

{ TBidiTests }

function TBidiTests.Levels(const S: UnicodeString; ARTL: Boolean): string;
var
  Lv: TByteDynArray;
  I: Integer;
begin
  Lv := ResolveLevels(ToCodePoints(S), ARTL);
  Result := '';
  for I := 0 to High(Lv) do
    Result := Result + IntToStr(Lv[I]);
end;

function TBidiTests.Order(const ALevels: array of Byte): string;
var
  Lv: TByteDynArray;
  O: TIntegerDynArray;
  I: Integer;
begin
  Lv := nil;
  SetLength(Lv, Length(ALevels));
  for I := 0 to High(ALevels) do
    Lv[I] := ALevels[I];
  O := VisualOrder(Lv);
  Result := '';
  for I := 0 to High(O) do
    Result := Result + IntToStr(O[I]);
end;

procedure TBidiTests.ClassesOfSampleCharacters;
begin
  AssertTrue('latin', BidiClassOf(Ord('a')) = bcL);
  AssertTrue('alef', BidiClassOf($05D0) = bcR);
  AssertTrue('digit', BidiClassOf(Ord('7')) = bcEN);
  AssertTrue('space', BidiClassOf(32) = bcWS);
  AssertTrue('comma', BidiClassOf(Ord(',')) = bcCS);
  AssertTrue('arabic alef', BidiClassOf($0627) = bcAL);
  AssertTrue('arabic digit', BidiClassOf($0661) = bcAN);
  AssertTrue('nikud', BidiClassOf($05B0) = bcNSM);
  AssertTrue('astral hebrew-block letter', BidiClassOf($10800) = bcR);
end;

procedure TBidiTests.CodePointConversionRoundTrips;
var
  S: UnicodeString;
  CP: TCardinalDynArray;
begin
  S := 'a' + Astral + HebrewHello;
  CP := ToCodePoints(S);
  AssertEquals('count', 6, Length(CP));
  AssertEquals('astral value', $1D518, Integer(CP[1]));
  AssertU('back', S, CodePointsToString(CP, 0, Length(CP)));
  AssertEquals('empty', 0, Length(ToCodePoints('')));
end;

procedure TBidiTests.PlainLatinIsLevelZero;
begin
  AssertEquals('ltr', '0000', Levels('abcd', False));
  AssertEquals('empty', '', Levels('', False));
end;

procedure TBidiTests.HebrewWordInLtrParagraph;
begin
  AssertEquals('levels', '1111', Levels(HebrewHello, False));
end;

procedure TBidiTests.MixedHebrewAndLatin;
begin
  { "abc " Latin, Hebrew, " def": spaces between L and R take the paragraph
    direction, so they stay level 0. }
  AssertEquals('levels', '000011110000', Levels('abc ' + HebrewHello + ' def', False));
end;

procedure TBidiTests.NumbersInsideHebrew;
begin
  { The space between Hebrew and a number is R; the number itself is
    displayed left to right inside the right-to-left run (level 2). }
  AssertEquals('levels', '11111222', Levels(HebrewHello + ' 123', False));
end;

procedure TBidiTests.LatinInsideRtlParagraph;
begin
  AssertEquals('levels', '11111222', Levels(HebrewHello + ' abc', True));
  AssertEquals('latin only in an rtl paragraph', '222', Levels('abc', True));
end;

procedure TBidiTests.NikudStaysWithItsLetter;
begin
  AssertEquals('letter and marks', '111',
    Levels(UnicodeString(WideChar($05D1)) + UnicodeString(WideChar($05BC)) +
      UnicodeString(WideChar($05B0)), False));
end;

procedure TBidiTests.VisualOrderReversesRuns;
begin
  AssertEquals('one rtl run in the middle', '0213', Order([0, 1, 1, 0]));
  AssertEquals('all left to right', '0123', Order([0, 0, 0, 0]));
  AssertEquals('all right to left', '210', Order([1, 1, 1]));
  AssertEquals('empty', '', Order([]));
end;

procedure TBidiTests.VisualOrderNested;
begin
  AssertEquals('nested levels', '042315', Order([0, 1, 2, 2, 1, 0]));
end;

procedure TBidiTests.BracketsAreMirroredInPairs;
begin
  AssertEquals('( to )', Ord(')'), MirroredCodePoint(Ord('(')));
  AssertEquals(') to (', Ord('('), MirroredCodePoint(Ord(')')));
  AssertEquals('[ to ]', Ord(']'), MirroredCodePoint(Ord('[')));
  AssertEquals('{ to }', Ord('}'), MirroredCodePoint(Ord('{')));
  AssertEquals('< to >', Ord('>'), MirroredCodePoint(Ord('<')));
  AssertEquals('guillemets', $BB, MirroredCodePoint($AB));
  AssertEquals('a letter is unchanged', Ord('a'), MirroredCodePoint(Ord('a')));
  AssertEquals('a Hebrew letter is unchanged', $05D0, MirroredCodePoint($05D0));
  AssertEquals('a full stop is unchanged', Ord('.'), MirroredCodePoint(Ord('.')));
end;

{ TLayoutTests }

procedure TLayoutTests.SetUp;
begin
  Doc := TDocument.Create;
  M := TFixedMeasurer.Create;
  L := nil;
end;

procedure TLayoutTests.TearDown;
begin
  L.Free;
  M.Free;
  Doc.Free;
end;

procedure TLayoutTests.Make(AWidth: Double);
begin
  L.Free;
  L := TDocumentLayout.Create(Doc, M, AWidth, 4);
  L.Build;
end;

procedure TLayoutTests.ShortTextStaysOnOneLine;
begin
  Doc.AppendText(Doc.Paragraphs[0], 'hello');
  Make(100);
  AssertEquals('one line', 1, Length(L.Paragraphs[0].Lines));
  AssertEquals('start', 0, L.Paragraphs[0].Lines[0].StartCol);
  AssertEquals('end', 5, L.Paragraphs[0].Lines[0].EndCol);
  AssertEquals('width of the fragment', 50.0, L.Paragraphs[0].Lines[0].Fragments[0].Width, 1e-9);
  AssertEquals('height', 12.0, L.Paragraphs[0].Lines[0].Height, 1e-9);
end;

procedure TLayoutTests.WrapsAfterSpaces;
var
  P: TLayoutParagraph;
begin
  Doc.AppendText(Doc.Paragraphs[0], 'aaaa bbbb cccc');
  Make(100);
  P := L.Paragraphs[0];
  AssertEquals('two lines', 2, Length(P.Lines));
  AssertEquals('line 1 ends after "bbbb "', 10, P.Lines[0].EndCol);
  AssertEquals('line 2 starts there', 10, P.Lines[1].StartCol);
  AssertEquals('line 2 ends at the end', 14, P.Lines[1].EndCol);
  AssertEquals('one hanging space', 1, P.Lines[0].TrailingSpaces);
  AssertEquals('second line is below the first', 12.0, P.Lines[1].Top, 1e-9);
end;

procedure TLayoutTests.TrailingSpacesHangPastTheEdge;
var
  P: TLayoutParagraph;
begin
  { "aaaaaaaaa " is nine letters and a space: ten characters, 100 wide, but
    the space hangs, so the word needs only 90. }
  Doc.AppendText(Doc.Paragraphs[0], 'aaaaaaaaa b');
  Make(90);
  P := L.Paragraphs[0];
  AssertEquals('two lines', 2, Length(P.Lines));
  AssertEquals('first line ends after the space', 10, P.Lines[0].EndCol);
end;

procedure TLayoutTests.LongWordIsSplitByCharacters;
var
  P: TLayoutParagraph;
begin
  Doc.AppendText(Doc.Paragraphs[0], 'abcdefghijklmno');
  Make(50);
  P := L.Paragraphs[0];
  AssertEquals('three lines', 3, Length(P.Lines));
  AssertEquals('line 1', 5, P.Lines[0].EndCol);
  AssertEquals('line 2 starts', 5, P.Lines[1].StartCol);
  AssertEquals('line 2 ends', 10, P.Lines[1].EndCol);
  AssertEquals('line 3 ends', 15, P.Lines[2].EndCol);
end;

procedure TLayoutTests.CodesDoNotBreakAWord;
var
  P: TLayoutParagraph;
begin
  Doc.AppendText(Doc.Paragraphs[0], 'ab');
  Doc.AppendElement(Doc.Paragraphs[0], ToggleOn(tgBold));
  Doc.AppendText(Doc.Paragraphs[0], 'cd ef');
  Make(40);
  P := L.Paragraphs[0];
  AssertEquals('two lines', 2, Length(P.Lines));
  AssertEquals('first line holds ab and cd', 2, Length(P.Lines[0].Fragments));
  AssertFalse('ab is plain', P.Lines[0].Fragments[0].Font.Bold);
  AssertTrue('cd is bold', P.Lines[0].Fragments[1].Font.Bold);
  AssertEquals('ef wraps', 7, P.Lines[1].EndCol);
end;

procedure TLayoutTests.EmptyParagraphsHaveHeightAndStack;
begin
  Doc.AppendParagraph;
  Doc.AppendText(Doc.AppendParagraph, 'x');
  Make(100);
  AssertEquals('empty paragraph has a line', 1, Length(L.Paragraphs[0].Lines));
  AssertEquals('height', 12.0, L.Paragraphs[0].Height, 1e-9);
  AssertEquals('second starts after a gap', 16.0, L.Paragraphs[1].Top, 1e-9);
  AssertEquals('third', 32.0, L.Paragraphs[2].Top, 1e-9);
  AssertEquals('total', 48.0, L.TotalHeight, 1e-9);
end;

procedure TLayoutTests.LargerFontRaisesTheLine;
begin
  Doc.AppendText(Doc.Paragraphs[0], 'a');
  Doc.AppendElement(Doc.Paragraphs[0], TFontSizeElement.Create(RelativeSize(200)));
  Doc.AppendText(Doc.Paragraphs[0], 'b');
  Make(200);
  AssertEquals('tall line', 24.0, L.Paragraphs[0].Lines[0].Height, 1e-9);
  AssertEquals('wide glyphs', 20.0, L.Paragraphs[0].Lines[0].Fragments[1].Width, 1e-9);
end;

procedure TLayoutTests.RtlParagraphIsRightAligned;
var
  Ln: TLayoutLine;
  Idx: Integer;
begin
  Doc.AppendElement(Doc.Paragraphs[0], TDirectionElement.Create(tdRTL));
  Doc.AppendText(Doc.Paragraphs[0], HebrewHello);
  Make(100);
  Ln := L.Paragraphs[0].Lines[0];
  AssertTrue('rtl paragraph', L.Paragraphs[0].RTL);
  AssertEquals('flush right', 60.0, Ln.X, 1e-9);
  AssertEquals('level', 1, Ln.Fragments[0].Level);
  AssertEquals('column 0 is at the right edge', 100.0, L.CaretPoint(0, 0, Idx), 1e-9);
  AssertEquals('column 4 is at the left end of the text', 60.0, L.CaretPoint(0, 4, Idx), 1e-9);
end;

procedure TLayoutTests.DirectionCarriesIntoLaterParagraphs;
begin
  Doc.AppendElement(Doc.Paragraphs[0], TDirectionElement.Create(tdRTL));
  Doc.AppendText(Doc.Paragraphs[0], 'a');
  Doc.AppendText(Doc.AppendParagraph, 'b');
  Make(100);
  AssertTrue('first', L.Paragraphs[0].RTL);
  AssertTrue('second inherits', L.Paragraphs[1].RTL);
end;

procedure TLayoutTests.TwoHebrewWordsAreReorderedVisually;
var
  Ln: TLayoutLine;
begin
  Doc.AppendText(Doc.Paragraphs[0], HebrewHello + ' ' + 'עולם');
  Make(200);
  Ln := L.Paragraphs[0].Lines[0];
  AssertEquals('two fragments', 2, Length(Ln.Fragments));
  { Logical order is שלום then עולם; visually the second word is on the left. }
  AssertU('left-most', 'עולם', Ln.Fragments[0].Text);
  AssertU('right-most', HebrewHello + ' ', Ln.Fragments[1].Text);
  AssertTrue('positions increase', Ln.Fragments[1].X > Ln.Fragments[0].X);
end;

procedure TLayoutTests.HebrewIsDrawnRightToLeftOnTheScreen;
const
  RLM = WideChar($200F);
var
  Ln: TLayoutLine;
begin
  Doc.AppendElement(Doc.Paragraphs[0], TDirectionElement.Create(tdRTL));
  Doc.AppendText(Doc.Paragraphs[0], HebrewHello + ' ' + 'עולם.');
  Make(200);
  Ln := L.Paragraphs[0].Lines[0];
  AssertEquals('two fragments', 2, Length(Ln.Fragments));
  { The space after the first word and the full stop after the second
    belong on their left: the marks keep the system from putting them on
    the right. }
  AssertU('word and its space', RLM + HebrewHello + ' ' + RLM,
    ScreenText(Ln.Fragments[1].Text, Ln.Fragments[1].Level));
  AssertU('word and its full stop', RLM + 'עולם.' + RLM,
    ScreenText(Ln.Fragments[0].Text, Ln.Fragments[0].Level));
  AssertU('left to right text is as it was', 'plain', ScreenText('plain', 0));
  AssertU('left to right text in Hebrew is too', 'plain', ScreenText('plain', 2));
end;

procedure TLayoutTests.CaretPointInLatinText;
var
  Idx: Integer;
begin
  Doc.AppendText(Doc.Paragraphs[0], 'hello');
  Make(100);
  AssertEquals('start', 0.0, L.CaretPoint(0, 0, Idx), 1e-9);
  AssertEquals('middle', 30.0, L.CaretPoint(0, 3, Idx), 1e-9);
  AssertEquals('end', 50.0, L.CaretPoint(0, 5, Idx), 1e-9);
  AssertEquals('line', 0, Idx);
end;

procedure TLayoutTests.CaretPointAtWrapBoundaryIsNextLine;
var
  Idx: Integer;
  X: Double;
begin
  Doc.AppendText(Doc.Paragraphs[0], 'aaaa bbbb cccc');
  Make(100);
  X := L.CaretPoint(0, 10, Idx);
  AssertEquals('on the second line', 1, Idx);
  AssertEquals('at its start', 0.0, X, 1e-9);
  X := L.CaretPoint(0, 12, Idx);
  AssertEquals('two characters in', 20.0, X, 1e-9);
  X := L.CaretPoint(0, 9, Idx);
  AssertEquals('before the hanging space: first line', 0, Idx);
  AssertEquals('x', 90.0, X, 1e-9);
end;

procedure TLayoutTests.CaretPointInHebrew;
var
  Idx: Integer;
begin
  Doc.AppendText(Doc.Paragraphs[0], HebrewHello);
  Make(100);
  { Left-to-right paragraph, right-to-left text: logical start is the right end. }
  AssertEquals('column 0', 40.0, L.CaretPoint(0, 0, Idx), 1e-9);
  AssertEquals('column 2', 20.0, L.CaretPoint(0, 2, Idx), 1e-9);
  AssertEquals('column 4', 0.0, L.CaretPoint(0, 4, Idx), 1e-9);
end;

procedure TLayoutTests.ColumnAtInvertsCaretPoint;
var
  Idx, Idx2, Col, Para, Back: Integer;
  X: Double;
  Samples: array[0..2] of UnicodeString;
  S: Integer;
begin
  Samples[0] := 'hello world';
  Samples[1] := HebrewHello;
  Samples[2] := 'abc ' + HebrewHello + ' def';
  for S := 0 to High(Samples) do
  begin
    Doc.Reset;
    Doc.AppendText(Doc.Paragraphs[0], Samples[S]);
    Make(400);
    Para := 0;
    for Col := 0 to L.Paragraphs[0].Cols do
    begin
      X := L.CaretPoint(Para, Col, Idx);
      { At a boundary between left-to-right and right-to-left runs two
        columns share one point, so test that the point is preserved. }
      Back := L.ColumnAt(Para, Idx, X);
      AssertEquals('sample ' + IntToStr(S) + ' column ' + IntToStr(Col),
        X, L.CaretPoint(Para, Back, Idx2), 1e-9);
      if S <> 2 then
        AssertEquals('exact column in sample ' + IntToStr(S), Col, Back);
    end;
  end;
end;

procedure TLayoutTests.ColumnAtClampsOutsideTheLine;
begin
  Doc.AppendText(Doc.Paragraphs[0], 'hello');
  Make(100);
  AssertEquals('left of the text', 0, L.ColumnAt(0, 0, -50));
  AssertEquals('right of the text', 5, L.ColumnAt(0, 0, 500));
  AssertEquals('between characters rounds to nearest', 3, L.ColumnAt(0, 0, 28));
end;

procedure TLayoutTests.ClickAtLineEndStaysBeforeHangingSpaces;
begin
  Doc.AppendText(Doc.Paragraphs[0], 'aaaa bbbb cccc');
  Make(100);
  { Clicking far right of line 1 must not jump onto line 2. }
  AssertEquals('before the space', 9, L.ColumnAt(0, 0, 500));
end;

procedure TLayoutTests.SelectionRectsAcrossLines;
var
  R: TRectDArray;
begin
  Doc.AppendText(Doc.Paragraphs[0], 'aaaa bbbb cccc');
  Make(100);
  R := L.SelectionRects(0, 3, 12);
  AssertEquals('one rectangle per line', 2, Length(R));
  AssertEquals('line 1 from column 3', 30.0, R[0].X, 1e-9);
  AssertEquals('line 1 width', 70.0, R[0].W, 1e-9);
  AssertEquals('line 2 from its start', 0.0, R[1].X, 1e-9);
  AssertEquals('line 2 width', 20.0, R[1].W, 1e-9);
  AssertEquals('line 2 is lower', 12.0, R[1].Y, 1e-9);
  AssertEquals('empty selection', 0, Length(L.SelectionRects(0, 4, 4)));
end;

procedure TLayoutTests.SelectionRectsInHebrew;
var
  R: TRectDArray;
begin
  Doc.AppendText(Doc.Paragraphs[0], HebrewHello);
  Make(100);
  R := L.SelectionRects(0, 1, 3);
  AssertEquals('one rectangle', 1, Length(R));
  { Characters 1 and 2 of a right-to-left word occupy 10 to 30 from the left. }
  AssertEquals('x', 10.0, R[0].X, 1e-9);
  AssertEquals('width', 20.0, R[0].W, 1e-9);
end;

procedure TLayoutTests.LevelAtReportsDirection;
begin
  Doc.AppendText(Doc.Paragraphs[0], 'ab ' + HebrewHello);
  Make(200);
  AssertEquals('latin', 0, L.LevelAt(0, 0));
  AssertEquals('hebrew', 1, L.LevelAt(0, 4));
  AssertEquals('past the end uses the last character', 1, L.LevelAt(0, 99));
end;

{ TPaginationTests }

procedure TPaginationTests.SetUp;
begin
  Doc := TDocument.Create;
  M := TFixedMeasurer.Create;
  L := nil;
end;

procedure TPaginationTests.TearDown;
begin
  L.Free;
  M.Free;
  Doc.Free;
end;

function TPaginationTests.Words(K: Integer): UnicodeString;
var
  I: Integer;
begin
  Result := '';
  for I := 1 to K do
    if I < K then Result := Result + 'aaaaaaaaa ' else Result := Result + 'aaaaaaaaa';
end;

function TPaginationTests.AddPara(K: Integer): TParagraph;
begin
  { The document starts with one empty paragraph: use it first. }
  if (Doc.ParagraphCount = 1) and (Doc.Paragraphs[0].Count = 0) then
    Result := Doc.Paragraphs[0]
  else
    Result := Doc.AppendParagraph;
  Doc.AppendText(Result, Words(K));
end;

procedure TPaginationTests.Make(APageHeight: Double);
begin
  L.Free;
  L := TDocumentLayout.Create(Doc, M, 100, 4);
  L.PageHeight := APageHeight;
  L.Build;
end;

procedure TPaginationTests.ShortDocumentIsOnePage;
begin
  AddPara(3);
  Make(100);
  AssertEquals('pages', 1, L.PageCount);
  AssertEquals('first line', 0.0, L.Paragraphs[0].Lines[0].PageY, 1e-9);
  AssertEquals('third line', 24.0, L.Paragraphs[0].Lines[2].PageY, 1e-9);
end;

procedure TPaginationTests.ParagraphsFlowToTheNextPage;
begin
  AddPara(3);   { y 0..36, gap -> 40 }
  AddPara(3);   { 40..76, gap -> 80 }
  AddPara(3);   { only 20 left: kept together, moves to page 2 }
  Make(100);
  AssertEquals('second stays', 0, L.Paragraphs[1].FirstPage);
  AssertEquals('third moves', 1, L.Paragraphs[2].FirstPage);
  AssertEquals('third starts at the top', 0.0, L.Paragraphs[2].Lines[0].PageY, 1e-9);
  AssertEquals('pages', 2, L.PageCount);
end;

procedure TPaginationTests.LongParagraphSplitsAcrossPages;
var
  P: TLayoutParagraph;
begin
  AddPara(12);
  Make(100);
  P := L.Paragraphs[0];
  AssertEquals('line 8 is the last on page 1', 0, P.Lines[7].Page);
  AssertEquals('line 9 starts page 2', 1, P.Lines[8].Page);
  AssertEquals('at the top', 0.0, P.Lines[8].PageY, 1e-9);
  AssertEquals('first page', 0, P.FirstPage);
  AssertEquals('last page', 1, P.LastPage);
  AssertEquals('pages', 2, L.PageCount);
end;

procedure TPaginationTests.WidowControlMovesALineDown;
var
  P: TLayoutParagraph;
  I, OnFirst: Integer;
begin
  AddPara(9);   { eight would fit, leaving a single line on the next page }
  Make(100);
  P := L.Paragraphs[0];
  OnFirst := 0;
  for I := 0 to High(P.Lines) do
    if P.Lines[I].Page = 0 then
      Inc(OnFirst);
  AssertEquals('seven stay', 7, OnFirst);
  AssertEquals('two go down', 1, P.Lines[8].Page);
end;

procedure TPaginationTests.OrphanControlMovesTheWholeParagraph;
begin
  AddPara(7);   { y 84, gap -> 88: room for one line only }
  AddPara(5);
  Make(100);
  AssertEquals('no lone first line: whole paragraph moves', 1, L.Paragraphs[1].FirstPage);
  AssertEquals('and starts at the top', 0.0, L.Paragraphs[1].Lines[0].PageY, 1e-9);
end;

procedure TPaginationTests.ShortParagraphsAreKeptTogether;
begin
  AddPara(6);   { 72, gap -> 76: room for two lines }
  AddPara(3);   { three lines are not split }
  Make(100);
  AssertEquals('moves as a whole', 1, L.Paragraphs[1].FirstPage);
  AssertEquals('all on one page', 1, L.Paragraphs[1].LastPage);
end;

procedure TPaginationTests.GapIsDroppedAtTheTopOfAPage;
begin
  AddPara(8);   { fills the page exactly: 96 }
  AddPara(1);
  Make(100);
  AssertEquals('next page', 1, L.Paragraphs[1].FirstPage);
  AssertEquals('no gap at the top', 0.0, L.Paragraphs[1].Lines[0].PageY, 1e-9);
end;

procedure TPaginationTests.PageBreakAfterAParagraph;
var
  P: TParagraph;
begin
  P := AddPara(1);
  Doc.AppendElement(P, TPageBreakElement.Create);
  AddPara(1);
  Make(100);
  AssertTrue('flag', L.Paragraphs[0].PageBreakAfter);
  AssertEquals('next paragraph on page 2', 1, L.Paragraphs[1].FirstPage);
  AssertEquals('pages', 2, L.PageCount);
end;

procedure TPaginationTests.PageBreakInsideAParagraph;
var
  P: TParagraph;
begin
  P := AddPara(0);
  Doc.AppendText(P, 'aaaaaaaaa ');
  Doc.AppendElement(P, TPageBreakElement.Create);
  Doc.AppendText(P, 'bbbbbbbbb');
  Make(100);
  AssertEquals('two lines', 2, Length(L.Paragraphs[0].Lines));
  AssertTrue('second line follows the break', L.Paragraphs[0].Lines[1].PageBreakBefore);
  AssertEquals('first page', 0, L.Paragraphs[0].Lines[0].Page);
  AssertEquals('second page', 1, L.Paragraphs[0].Lines[1].Page);
end;

procedure TPaginationTests.PageBreakAtTheStartOfAParagraph;
var
  P: TParagraph;
begin
  AddPara(1);
  P := Doc.AppendParagraph;
  Doc.AppendElement(P, TPageBreakElement.Create);
  Doc.AppendText(P, 'bbbbbbbbb');
  Make(100);
  AssertTrue('first line has the break before it', L.Paragraphs[1].Lines[0].PageBreakBefore);
  AssertEquals('page', 1, L.Paragraphs[1].FirstPage);
end;

procedure TPaginationTests.LineTallerThanAPageStillGoesSomewhere;
begin
  AddPara(3);
  Make(10);                    { a line is 12 high }
  AssertEquals('one line per page', 3, L.PageCount);
  AssertEquals('last line', 2, L.Paragraphs[0].Lines[2].Page);
end;

procedure TPaginationTests.WithoutPagesBreakCodesAreIgnored;
var
  P: TParagraph;
begin
  P := AddPara(1);
  Doc.AppendElement(P, TPageBreakElement.Create);
  AddPara(1);
  Make(0);
  AssertEquals('one continuous page', 1, L.PageCount);
  AssertEquals('second paragraph follows the first', 16.0,
    L.Paragraphs[1].Lines[0].PageY, 1e-9);
end;

procedure TPaginationTests.LineAtPointClampsWithinAPage;
var
  PI, LI: Integer;
begin
  AddPara(12);
  Make(100);
  L.LineAtPoint(1, 0, 5, PI, LI);
  AssertEquals('first line of page 2 is line 8', 8, LI);
  L.LineAtPoint(0, 0, 1000, PI, LI);
  AssertEquals('below the text: last line of page 1', 7, LI);
  L.LineAtPoint(0, 0, -50, PI, LI);
  AssertEquals('above the text: first line', 0, LI);
  L.LineAtPoint(9, 0, 0, PI, LI);
  AssertEquals('past the last page: clamped', 8, LI);
end;

procedure TPaginationTests.EmptyDocumentHasOnePage;
begin
  Make(100);
  AssertEquals('pages', 1, L.PageCount);
end;

{ TIncrementalTests }

procedure TIncrementalTests.SetUp;
begin
  FUsePageSetup := False;
  Doc := TDocument.Create;
  M := TFixedMeasurer.Create;
  L := nil;
end;

procedure TIncrementalTests.TearDown;
begin
  L.Free;
  M.Free;
  Doc.Free;
end;

procedure TIncrementalTests.BuildDoc(AParagraphs: Integer);
var
  I: Integer;
  P: TParagraph;
begin
  for I := 0 to AParagraphs - 1 do
  begin
    if I = 0 then P := Doc.Paragraphs[0] else P := Doc.AppendParagraph;
    Doc.AppendText(P, 'paragraph number ' + UnicodeString(IntToStr(I)) +
      ' has some words in it');
  end;
end;

procedure TIncrementalTests.MakeLayout(APageHeight: Double);
begin
  L.Free;
  L := TDocumentLayout.Create(Doc, M, 100, 4);
  L.PageHeight := APageHeight;
  L.UsePageSetup := FUsePageSetup;
  L.Build;
end;

function TIncrementalTests.MatchesFreshLayout: Boolean;
var
  Fresh: TDocumentLayout;
begin
  Fresh := TDocumentLayout.Create(Doc, M, L.Width, L.ParagraphGap);
  try
    Fresh.PageHeight := L.PageHeight;
    Fresh.UsePageSetup := L.UsePageSetup;
    Fresh.UnitsPerPoint := L.UnitsPerPoint;
    Fresh.Build;
    Result := LayoutsEqual(L, Fresh);
  finally
    Fresh.Free;
  end;
end;

procedure TIncrementalTests.UntouchedUpdateDoesNothing;
begin
  BuildDoc(30);
  MakeLayout(100);
  AssertEquals('first build lays out everything', 30, L.RelaidCount);
  L.Update;
  AssertEquals('nothing relaid', 0, L.RelaidCount);
  AssertEquals('nothing placed', 0, L.PlacedCount);
end;

procedure TIncrementalTests.EditingOneParagraphRelaysOnlyIt;
begin
  BuildDoc(50);
  MakeLayout(100);
  Doc.InsertText(DocPos(25, 0, 3), 'X');
  L.Update;
  AssertEquals('one paragraph measured', 1, L.RelaidCount);
  AssertTrue('same as a fresh layout', MatchesFreshLayout);
end;

procedure TIncrementalTests.OnePlacementWhenTheHeightDoesNotChange;
var
  I: Integer;
begin
  BuildDoc(50);
  MakeLayout(100);
  Doc.InsertText(DocPos(25, 0, 3), 'X');     { still the same number of lines }
  L.Update;
  AssertEquals('one paragraph placed again', 1, L.PlacedCount);
  { Without page breaks a taller paragraph moves every later page break, so
    the following pages are placed again (this is arithmetic only, nothing is
    measured), and the result must still be right. }
  Doc.InsertText(DocPos(25, 0, 3), ' and a great many more words inserted here to wrap');
  L.Update;
  AssertEquals('only that paragraph is measured', 1, L.RelaidCount);
  AssertTrue('layout is right', MatchesFreshLayout);

  { With a page break after every second paragraph the effect stops at the
    end of the page. }
  Doc.Reset;
  BuildDoc(50);
  for I := 0 to 49 do
    if Odd(I) then
      Doc.AppendElement(Doc.Paragraphs[I], TPageBreakElement.Create);
  MakeLayout(200);                            { room to grow within a page }
  Doc.InsertText(DocPos(24, 0, 3), ' and a great many more words inserted here to wrap');
  L.Update;
  AssertEquals('measured', 1, L.RelaidCount);
  AssertTrue('placement stays on the page', L.PlacedCount <= 3);
  AssertTrue('layout is right', MatchesFreshLayout);
end;

procedure TIncrementalTests.FormattingCodeAffectsOnlyUntilItIsUndone;
begin
  BuildDoc(20);
  MakeLayout(100);
  Doc.InsertCode(DocPos(5, 0, 0), ToggleOn(tgBold));
  Doc.InsertCode(DocPos(7, 1, 0), ToggleOff(tgBold));
  L.Update;
  { Paragraphs 5 and 7 changed; 6 starts in a different state; 8 onwards start
    in the old state again. }
  AssertEquals('relaid', 3, L.RelaidCount);
  AssertTrue('same as a fresh layout', MatchesFreshLayout);
  AssertTrue('bold shows in paragraph 6', L.Paragraphs[6].Lines[0].Fragments[0].Font.Bold);
  AssertFalse('and not in paragraph 8', L.Paragraphs[8].Lines[0].Fragments[0].Font.Bold);
end;

procedure TIncrementalTests.SplitAndMergeRelayLittle;
begin
  BuildDoc(20);
  MakeLayout(100);
  Doc.SplitParagraph(DocPos(10, 0, 9));
  L.Update;
  AssertEquals('two paragraphs measured', 2, L.RelaidCount);
  AssertEquals('count', 21, L.ParagraphCount);
  AssertTrue('after split', MatchesFreshLayout);
  Doc.MergeWithNext(10);
  L.Update;
  AssertEquals('one paragraph measured', 1, L.RelaidCount);
  AssertEquals('count', 20, L.ParagraphCount);
  AssertTrue('after merge', MatchesFreshLayout);
end;

procedure TIncrementalTests.DefaultsChangeRelaysEverything;
var
  D: TDocumentDefaults;
begin
  BuildDoc(10);
  MakeLayout(100);
  D := Doc.Defaults;
  D.BaseFontSize := 24;
  Doc.Defaults := D;
  L.Update;
  AssertEquals('everything', 10, L.RelaidCount);
  AssertTrue('same as a fresh layout', MatchesFreshLayout);
end;

procedure TIncrementalTests.WidthChangeRelaysEverything;
begin
  BuildDoc(10);
  MakeLayout(100);
  L.Width := 60;
  L.Update;
  AssertEquals('everything', 10, L.RelaidCount);
  AssertTrue('same as a fresh layout', MatchesFreshLayout);
end;

procedure TIncrementalTests.DeletedParagraphsLeaveTheCache;
begin
  BuildDoc(10);
  MakeLayout(100);
  Doc.DeleteRange(DocPos(2, 0, 0), DocPos(6, 0, 0));
  L.Update;
  AssertEquals('count', 6, L.ParagraphCount);
  AssertTrue('same as a fresh layout', MatchesFreshLayout);
  L.Update;
  AssertEquals('stable afterwards', 0, L.RelaidCount);
end;

procedure TIncrementalTests.RandomEditsKeepTheLayoutIdenticalToAFreshOne;
const
  Seeds: array[0..5] of Integer = (11, 22, 33, 44, 555, 20261114);
var
  Ed: TEditor;
  I, K, Step, Op, Mode: Integer;
  D: TDocumentDefaults;
  Setups: array[0..2] of TPageSetup;
  Stops: TTabSet;
begin
  { Three small papers to switch between. }
  Setups[0] := LetterPage;
  Setups[0].Width := 200; Setups[0].Height := 150;
  Setups[0].MarginLeft := 20; Setups[0].MarginRight := 20;
  Setups[0].MarginTop := 20; Setups[0].MarginBottom := 20;
  Setups[1] := Setups[0];
  Setups[1].Width := 160; Setups[1].Height := 120;
  Setups[1].MarginLeft := 10; Setups[1].MarginRight := 10;
  Setups[1].MarginTop := 10; Setups[1].MarginBottom := 10;
  Setups[2] := Setups[0];
  Setups[2].Width := 260; Setups[2].Height := 200;
  Setups[2].MarginLeft := 30; Setups[2].MarginRight := 30;
  Setups[2].MarginTop := 30; Setups[2].MarginBottom := 30;

  for Mode := 0 to 1 do
    for I := Low(Seeds) to High(Seeds) do
    begin
      FUsePageSetup := Mode = 1;
      Doc.Reset;
      D := Doc.Defaults;
      D.PageSetup := Setups[0];
      Doc.Defaults := D;
      BuildDoc(6);
      MakeLayout(100);
      Ed := TEditor.Create(Doc);
      try
        RandSeed := Seeds[I] + Mode;
        for Step := 1 to 250 do
        begin
          Op := Random(28);
          case Op of
            0..4: Ed.TypeText(UnicodeString(Chr(Ord('a') + Random(26))));
            5: Ed.TypeText('some more words to make this line wrap ');
            6: Ed.InsertParagraphBreak;
            7: Ed.DeleteBackward;
            8: Ed.DeleteForward;
            9: Ed.ToggleBold;
            10: Ed.SetFontSize(RelativeSize(100 + 25 * Random(5)));
            11: Ed.MoveLeft(Random(2) = 0);
            12: Ed.MoveRight(Random(2) = 0);
            13: Ed.MoveUp(Random(2) = 0);
            14: Ed.MoveDown(Random(2) = 0);
            15: Ed.InsertPageBreak;
            16: if Ed.HasSelection then Ed.Cut else Ed.Paste;
            17: if Ed.HasSelection then Ed.Copy else Ed.SelectAll;
            18: Ed.Undo;
            19: Ed.Redo;
            20: Ed.SetAlignment(TParagraphAlign(Random(5)));
            21: Ed.ChangeLeftIndent(10 * (Random(3) - 1));
            22: Ed.SetSpacing(Random(10), Random(10), 1 + Random(3) / 2);
            23: Ed.TypeText(#9 + 'x');
            24:
              begin
                Stops := EmptyTabSet;
                SetLength(Stops.Stops, 1 + Random(2));
                for K := 0 to High(Stops.Stops) do
                begin
                  if K = 0 then
                    Stops.Stops[K].Pos := 20 + Random(60)
                  else
                    Stops.Stops[K].Pos := Stops.Stops[K - 1].Pos + 20 + Random(40);
                  Stops.Stops[K].Kind := TTabKind(Random(4));
                  Stops.Stops[K].Leader := Random(3) = 0;
                end;
                if Random(2) = 0 then
                  Stops.RepeatEvery := 15 + Random(40);
                Ed.SetTabSet(Stops);
              end;
            25: Ed.SetIndents(Random(30), Random(30), Random(40) - 20);
            26: Ed.SetPageSetup(Setups[Random(3)], Random(2) = 0);
            27: Ed.NormalizeDocument;
          end;
          L.Update;
          AssertTrue('mode ' + IntToStr(Mode) + ' seed ' + IntToStr(Seeds[I]) + ' step ' +
            IntToStr(Step) + ' op ' + IntToStr(Op), MatchesFreshLayout);
        end;
      finally
        Ed.Free;
      end;
    end;
end;

{ TColumnTests }

procedure TColumnTests.SetUp;
begin
  Doc := TDocument.Create;
  M := TFixedMeasurer.Create;
  L := nil;
end;

procedure TColumnTests.TearDown;
begin
  L.Free;
  M.Free;
  Doc.Free;
end;

function TColumnTests.Words(K: Integer): UnicodeString;
var
  I: Integer;
begin
  Result := '';
  for I := 1 to K do
    if I < K then Result := Result + 'aaaaaaaaa ' else Result := Result + 'aaaaaaaaa';
end;

function TColumnTests.AddPara(K: Integer): TParagraph;
begin
  if (Doc.ParagraphCount = 1) and (Doc.Paragraphs[0].Count = 0) then
    Result := Doc.Paragraphs[0]
  else
    Result := Doc.AppendParagraph;
  Doc.AppendText(Result, Words(K));
end;

procedure TColumnTests.SetCols(P: TParagraph; ACount: Integer; ABalanced: Boolean);
var
  I: Integer;
begin
  for I := 0 to Doc.ParagraphCount - 1 do
    if Doc.Paragraphs[I] = P then
      Doc.InsertCode(Doc.SlotToPosition(I, 0),
        TColumnsElement.Create(MakeColumnDef(ACount, 10, ABalanced)));
end;

procedure TColumnTests.Make;
begin
  L.Free;
  L := TDocumentLayout.Create(Doc, M, 210, 4);
  L.PageHeight := 100;
  L.Build;
end;

function TColumnTests.MatchesFreshLayout: Boolean;
var
  Fresh: TDocumentLayout;
begin
  Fresh := TDocumentLayout.Create(Doc, M, L.Width, L.ParagraphGap);
  try
    Fresh.PageHeight := L.PageHeight;
    Fresh.Build;
    Result := LayoutsEqual(L, Fresh);
  finally
    Fresh.Free;
  end;
end;

procedure TColumnTests.LinesAreAsWideAsAColumn;
var
  P: TParagraph;
begin
  P := AddPara(0);
  Doc.AppendText(P, 'aaaa aaaa aaaa');   { 140 wide: fits the page, not a column }
  SetCols(P, 2);
  Make;
  AssertEquals('column width', 100.0, L.Paragraphs[0].ColW, 1e-9);
  AssertEquals('wrapped', 2, Length(L.Paragraphs[0].Lines));
end;

procedure TColumnTests.TextFlowsIntoTheSecondColumn;
begin
  SetCols(AddPara(12), 2);
  Make;
  AssertEquals('one page', 1, L.PageCount);
  AssertEquals('line 8 in the first column', 0, L.Paragraphs[0].Lines[7].Col);
  AssertEquals('line 9 in the second column', 1, L.Paragraphs[0].Lines[8].Col);
  AssertEquals('at the top', 0.0, L.Paragraphs[0].Lines[8].PageY, 1e-9);
  AssertEquals('column offset', 110.0, L.Paragraphs[0].Lines[8].ColX, 1e-9);
  AssertEquals('X includes the offset', 110.0, L.Paragraphs[0].Lines[8].X, 1e-9);
  AssertEquals('same page', 0, L.Paragraphs[0].Lines[11].Page);
end;

procedure TColumnTests.AfterTheLastColumnComesTheNextPage;
begin
  SetCols(AddPara(20), 2);
  Make;
  AssertEquals('two pages', 2, L.PageCount);
  AssertEquals('line 16 ends column 2', 1, L.Paragraphs[0].Lines[15].Col);
  AssertEquals('line 17 page', 1, L.Paragraphs[0].Lines[16].Page);
  AssertEquals('line 17 column', 0, L.Paragraphs[0].Lines[16].Col);
  AssertEquals('line 17 at the top', 0.0, L.Paragraphs[0].Lines[16].PageY, 1e-9);
  AssertEquals('back at the left', 0.0, L.Paragraphs[0].Lines[16].X, 1e-9);
end;

procedure TColumnTests.ColumnsStartBelowTheTextBeforeThem;
begin
  AddPara(6);               { two words to a full-width line: 0..36, gap: 40 }
  SetCols(AddPara(6), 2);   { 60 left: 5 lines, but no lone last line: 4 + 2 }
  Make;
  AssertEquals('starts below', 40.0, L.Paragraphs[1].Lines[0].PageY, 1e-9);
  AssertEquals('four in the first column', 0, L.Paragraphs[1].Lines[3].Col);
  AssertEquals('fifth in the second', 1, L.Paragraphs[1].Lines[4].Col);
  AssertEquals('second column starts at the same height', 40.0,
    L.Paragraphs[1].Lines[4].PageY, 1e-9);
end;

procedure TColumnTests.TextAfterColumnsGoesBelowTheLongest;
var
  P: TParagraph;
begin
  AddPara(6);
  SetCols(AddPara(6), 2);   { first column 40..88, second 40..64 }
  P := AddPara(1);
  SetCols(P, 1);
  Make;
  AssertEquals('below the longest column', 88.0, L.Paragraphs[2].Lines[0].PageY, 1e-9);
  AssertEquals('full width again', 0, L.Paragraphs[2].Lines[0].Col);
  AssertEquals('page width', 210.0, L.Paragraphs[2].ColW, 1e-9);
end;

procedure TColumnTests.ColumnBreakAfterAParagraph;
var
  P: TParagraph;
begin
  P := AddPara(1);
  SetCols(P, 2);
  Doc.AppendElement(P, TColumnBreakElement.Create);
  AddPara(1);
  Make;
  AssertTrue('flag', L.Paragraphs[0].ColBreakAfter);
  AssertFalse('not a page break', L.Paragraphs[0].PageBreakAfter);
  AssertEquals('second column', 1, L.Paragraphs[1].Lines[0].Col);
  AssertEquals('same page', 0, L.Paragraphs[1].FirstPage);
  AssertEquals('top', 0.0, L.Paragraphs[1].Lines[0].PageY, 1e-9);
end;

procedure TColumnTests.ColumnBreakInsideAParagraph;
var
  P: TParagraph;
begin
  P := AddPara(0);
  SetCols(P, 2);
  Doc.AppendText(P, 'aaaaaaaaa ');
  Doc.AppendElement(P, TColumnBreakElement.Create);
  Doc.AppendText(P, 'bbbbbbbbb ');
  Doc.AppendElement(P, TColumnBreakElement.Create);
  Doc.AppendText(P, 'ccccccccc');
  Make;
  AssertEquals('three lines', 3, Length(L.Paragraphs[0].Lines));
  AssertTrue('break before line 2', L.Paragraphs[0].Lines[1].ColBreakBefore);
  AssertFalse('not a page break', L.Paragraphs[0].Lines[1].PageBreakBefore);
  AssertEquals('line 2 column', 1, L.Paragraphs[0].Lines[1].Col);
  AssertEquals('line 2 page', 0, L.Paragraphs[0].Lines[1].Page);
  AssertEquals('line 3 page', 1, L.Paragraphs[0].Lines[2].Page);
  AssertEquals('line 3 column', 0, L.Paragraphs[0].Lines[2].Col);
end;

procedure TColumnTests.ColumnBreakOutsideColumnsIsAPageBreak;
var
  P: TParagraph;
begin
  P := AddPara(1);
  Doc.AppendElement(P, TColumnBreakElement.Create);
  AddPara(1);
  Make;
  AssertEquals('next page', 1, L.Paragraphs[1].FirstPage);
end;

procedure TColumnTests.BreakInsideAWordStillBreaks;
var
  P: TParagraph;
begin
  P := AddPara(0);
  SetCols(P, 2);
  Doc.AppendText(P, 'left.');
  Doc.AppendElement(P, TColumnBreakElement.Create);
  Doc.AppendText(P, 'right.');
  Doc.AppendElement(P, TPageBreakElement.Create);
  Doc.AppendText(P, 'next');
  Make;
  AssertEquals('three lines', 3, Length(L.Paragraphs[0].Lines));
  AssertEquals('second column', 1, L.Paragraphs[0].Lines[1].Col);
  AssertEquals('then the next page', 1, L.Paragraphs[0].Lines[2].Page);
end;

procedure TColumnTests.PageBreakInColumnsStartsANewPage;
var
  P: TParagraph;
begin
  P := AddPara(1);
  SetCols(P, 2);
  Doc.AppendElement(P, TPageBreakElement.Create);
  AddPara(1);
  Make;
  AssertEquals('next page', 1, L.Paragraphs[1].FirstPage);
  AssertEquals('first column', 0, L.Paragraphs[1].Lines[0].Col);
end;

procedure TColumnTests.BalancedColumnsEndLevel;
var
  P: TParagraph;
begin
  SetCols(AddPara(6), 2, True);
  P := AddPara(1);
  SetCols(P, 1);
  Make;
  AssertEquals('three in the first column', 0, L.Paragraphs[0].Lines[2].Col);
  AssertEquals('fourth in the second', 1, L.Paragraphs[0].Lines[3].Col);
  AssertEquals('at the top', 0.0, L.Paragraphs[0].Lines[3].PageY, 1e-9);
  AssertEquals('offset', 110.0, L.Paragraphs[0].Lines[3].X, 1e-9);
  AssertEquals('text after goes below both, with the gap', 40.0,
    L.Paragraphs[1].Lines[0].PageY, 1e-9);
  AssertTrue('a second update gives the same', MatchesFreshLayout);
  L.Update;
  AssertTrue('and again', MatchesFreshLayout);
  AssertEquals('still balanced', 1, L.Paragraphs[0].Lines[3].Col);
end;

procedure TColumnTests.BalancedColumnsAtTheEndOfTheDocument;
begin
  SetCols(AddPara(5), 2, True);
  Make;
  AssertEquals('three in the first column', 0, L.Paragraphs[0].Lines[2].Col);
  AssertEquals('two in the second', 1, L.Paragraphs[0].Lines[3].Col);
  AssertEquals('second column top', 0.0, L.Paragraphs[0].Lines[3].PageY, 1e-9);
end;

procedure TColumnTests.BalancedColumnsOnTheirLastPageOnly;
begin
  SetCols(AddPara(20), 2, True);   { page 1 full; 4 lines left for page 2 }
  Make;
  AssertEquals('page 1 second column full', 1, L.Paragraphs[0].Lines[15].Col);
  AssertEquals('page 1 bottom', 84.0, L.Paragraphs[0].Lines[15].PageY, 1e-9);
  AssertEquals('page 2: two in the first column', 0, L.Paragraphs[0].Lines[17].Col);
  AssertEquals('page 2: then the second', 1, L.Paragraphs[0].Lines[18].Col);
  AssertEquals('page 2', 1, L.Paragraphs[0].Lines[18].Page);
end;

procedure TColumnTests.WithoutPagesColumnsOnlyNarrowTheLines;
begin
  SetCols(AddPara(12), 2);
  L.Free;
  L := TDocumentLayout.Create(Doc, M, 210, 4);
  L.PageHeight := 0;
  L.Build;
  AssertEquals('one column of lines', 0, L.Paragraphs[0].Lines[11].Col);
  AssertEquals('stacked', 132.0, L.Paragraphs[0].Lines[11].PageY, 1e-9);
  AssertEquals('narrow', 100.0, L.Paragraphs[0].ColW, 1e-9);
end;

procedure TColumnTests.ClickPicksTheColumn;
var
  PI, LI: Integer;
begin
  SetCols(AddPara(12), 2);
  Make;
  L.LineAtPoint(0, 150, 5, PI, LI);
  AssertEquals('top of the second column', 8, LI);
  L.LineAtPoint(0, 20, 5, PI, LI);
  AssertEquals('top of the first column', 0, LI);
  L.LineAtPoint(0, 150, 90, PI, LI);
  AssertEquals('below the end of the second column', 11, LI);
  L.LineAtPoint(0, 104, 30, PI, LI);
  AssertEquals('in the gap, nearer the first', 2, LI);
end;

procedure TColumnTests.EditsMatchAFreshLayout;
var
  I: Integer;
  P: TParagraph;
begin
  AddPara(2);
  SetCols(AddPara(5), 3);
  for I := 1 to 6 do
    AddPara(I);
  P := AddPara(2);
  SetCols(P, 2, True);
  AddPara(9);
  Make;
  AssertTrue('first build', MatchesFreshLayout);
  for I := 0 to Doc.ParagraphCount - 1 do
  begin
    Doc.AppendText(Doc.Paragraphs[I], ' aaaaaaaaa');
    L.Update;
    AssertTrue('after growing paragraph ' + IntToStr(I), MatchesFreshLayout);
  end;
  Doc.InsertCode(Doc.SlotToPosition(4, 0), TColumnBreakElement.Create);
  L.Update;
  AssertTrue('after a column break', MatchesFreshLayout);
  Doc.RemoveElement(1, 0);
  L.Update;
  AssertTrue('after removing the first columns', MatchesFreshLayout);
end;

procedure TColumnTests.EditorSetsColumnsForASelection;
var
  Ed: TEditor;
begin
  AddPara(1);
  AddPara(1);
  AddPara(1);
  Ed := TEditor.Create(Doc);
  try
    Ed.SetCaret(1, 0, False);
    Ed.SetCaret(1, 1, True);
    Ed.SetColumns(MakeColumnDef(2, 36, False));
    AssertU('columns for the selection, then back to none',
      'aaaaaaaaa[PARA]' + #10 + '[COL DEF:2, 0.5in]aaaaaaaaa[PARA]' + #10 +
      '[COL DEF:OFF]aaaaaaaaa[PARA]', RevealCodesText(Doc));
    Ed.SetCaret(0, 0, False);
    Ed.SetColumns(MakeColumnDef(3, 18, True));
    AssertU('from here on: the first paragraph', '[COL DEF:3, 0.25in, BALANCED]aaaaaaaaa[PARA]',
      Copy(RevealCodesText(Doc), 1, 44));
    Ed.SetCaret(0, 0, False);
    Ed.InsertColumnBreak;
    AssertEquals('break splits the paragraph', 4, Doc.ParagraphCount);
  finally
    Ed.Free;
  end;
end;

initialization
  RegisterTest(TBidiTests);
  RegisterTest(TLayoutTests);
  RegisterTest(TPaginationTests);
  RegisterTest(TIncrementalTests);
  RegisterTest(TColumnTests);

end.
