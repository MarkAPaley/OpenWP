unit TestParagraph;

{ Tests for paragraph formatting and sections: the codes, their file format,
  how layout uses them, and the editor commands. }

{$I defines.inc}

interface

uses
  SysUtils, Classes, fpcunit, testregistry, DocumentTokens, Formatting,
  DocumentModel, RevealCodes, Serialization, DocPackage, Editor, Layout, TestLayout,
  TestHelpers;

type
  TParagraphTokenTests = class(TTestCase)
  published
    procedure TabStopsParseSortAndDeduplicate;
    procedure TabStopsRejectBadInput;
    procedure TabSetInInches;
    procedure CodeLabels;
    procedure PageSetupLabelsAndValidity;
    procedure CloneKeepsValuesAndId;
    procedure StateAndSourceAreUpdated;
  end;

  TParagraphFileTests = class(TTestCase)
  private
    function Load(const AXml: UnicodeString): TDocument;
    procedure ExpectBad(const AInner: UnicodeString);
  published
    procedure AllCodesAndDefaultsRoundTrip;
    procedure InvalidValuesAreRejected;
    procedure FilesWithoutTheNewDefaultsStillLoad;
  end;

  TParagraphLayoutTests = class(TTestCase)
  private
    Doc: TDocument;
    M: TFixedMeasurer;
    L: TDocumentLayout;
    function Words(K: Integer): UnicodeString;
    procedure Make(AWidth: Double; APageHeight: Double = 0);
    procedure Code(P: TParagraph; E: TInlineElement);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TabAdvancesToTheDefaultStop;
    procedure SecondTabGoesToTheNextStop;
    procedure CustomTabStopThenDefaults;
    procedure RightTabEndsTheTextAtTheStop;
    procedure CentreTabCentresTheTextOnTheStop;
    procedure DecimalTabAlignsTheDecimalPoint;
    procedure DecimalTabWithoutAPointActsAsRight;
    procedure TextTooWideForAnAlignedTabStartsAtTheTab;
    procedure LeaderTabIsMarkedAndHasDots;
    procedure RepeatingStopsFollowTheLastStop;
    procedure RepeatingStopsWithoutExplicitOnesStartAtTheInterval;
    procedure TabsAreScopedByTheNextTabOnly;
    procedure TabIsOneColumn;
    procedure LeftIndentNarrowsAndShifts;
    procedure RightIndentNarrowsTheText;
    procedure FirstLineIndentOnlyAffectsTheFirstLine;
    procedure HangingIndent;
    procedure CenterAndRightAlignment;
    procedure RightAlignedLineIgnoresHangingSpaces;
    procedure JustifyStretchesAllButTheLastLine;
    procedure AlignmentCodeInsideAParagraphAppliesToAllItsLines;
    procedure FormattingCarriesToTheNextParagraph;
    procedure SpacingBeforeAndAfter;
    procedure SpaceBeforeIsDroppedAtTheTopOfAPage;
    procedure LineSpacingScalesTheLine;
    procedure EmptyCenteredParagraphPlacesTheCaretInTheMiddle;
    procedure UnitsPerPointScalesLengths;
    procedure PageSetupGivesTextWidthAndHeight;
    procedure PageSetupGivesPageLength;
    procedure NewPaperStartsANewSectionOnANewPage;
  end;

  TParagraphCommandTests = class(TTestCase)
  private
    Doc: TDocument;
    Ed: TEditor;
    function Reveal: UnicodeString;
    procedure Make3;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure AlignmentOnTheCaretParagraphRestoresAfterwards;
    procedure UndoAndRedoAreOneStep;
    procedure NoRestoreWhenTheNextParagraphHasItsOwnCode;
    procedure SelectionReplacesCodesAndRestoresAfterTheLastParagraph;
    procedure SelectionEndingAtAParagraphStartExcludesIt;
    procedure LeftIndentChangesReplaceTheCode;
    procedure SpacingAndTabStopsCommands;
    procedure PageSetupForTheWholeDocumentReplacesAllCodes;
    procedure PageSetupFromHereBeginsASection;
    procedure ImpossiblePageSetupIsRejected;
    procedure NewParagraphInheritsTheFormat;
    procedure RedundantParagraphCodesAreNormalizedAway;
    procedure BackspaceMergeKeepsTheFirstParagraphsFormat;
    procedure DeleteMergeKeepsTheFirstParagraphsFormat;
    procedure MergeDoesNotDisturbAParagraphWithItsOwnCode;
  end;

implementation

{ TParagraphTokenTests }

procedure TParagraphTokenTests.TabStopsParseSortAndDeduplicate;
var
  S: TTabSet;
begin
  AssertTrue('parse', TryParseTabSet('72, 144 36 36', False, S));
  AssertEquals('count', 3, Length(S.Stops));
  AssertEquals('first', 36.0, S.Stops[0].Pos, 1e-9);
  AssertEquals('second', 72.0, S.Stops[1].Pos, 1e-9);
  AssertEquals('third', 144.0, S.Stops[2].Pos, 1e-9);
  AssertTrue('left by default', S.Stops[0].Kind = tkLeft);
  AssertTrue('empty is fine', TryParseTabSet('', False, S));
  AssertTrue('none', TabSetIsEmpty(S));
  AssertTrue('default', TryParseTabSet('default', True, S));
  AssertTrue('default is empty', TabSetIsEmpty(S));
  AssertTrue('decimal', TryParseTabSet('10.5', False, S));
  AssertEquals('value', 10.5, S.Stops[0].Pos, 1e-9);
end;

procedure TParagraphTokenTests.TabStopsRejectBadInput;
var
  S: TTabSet;
begin
  AssertFalse('words', TryParseTabSet('abc', False, S));
  AssertFalse('negative', TryParseTabSet('-5', False, S));
  AssertFalse('zero', TryParseTabSet('0', False, S));
  AssertFalse('comma decimal', TryParseTabSet('10,5x', False, S));
  AssertFalse('unknown type', TryParseTabSet('1X', True, S));
  AssertFalse('every needs a number', TryParseTabSet('1 every', True, S));
  AssertFalse('every zero', TryParseTabSet('every 0', True, S));
  AssertFalse('two repeats', TryParseTabSet('every 1 every 2', True, S));
  AssertFalse('junk after leader', TryParseTabSet('1R.x', True, S));
end;

procedure TParagraphTokenTests.TabSetInInches;
var
  S, S2: TTabSet;
  T: UnicodeString;
begin
  AssertTrue('parse', TryParseTabSet('0.5" 1.5C 3R. 4.5d every 0.5"', True, S));
  AssertEquals('count', 4, Length(S.Stops));
  AssertEquals('0.5 inch', 36.0, S.Stops[0].Pos, 1e-9);
  AssertEquals('1.5 inch', 108.0, S.Stops[1].Pos, 1e-9);
  AssertTrue('centre', S.Stops[1].Kind = tkCenter);
  AssertTrue('right', S.Stops[2].Kind = tkRight);
  AssertTrue('leader', S.Stops[2].Leader);
  AssertFalse('no leader', S.Stops[1].Leader);
  AssertTrue('decimal in lower case', S.Stops[3].Kind = tkDecimal);
  AssertEquals('repeat', 36.0, S.RepeatEvery, 1e-9);
  T := TabSetToText(S, True);
  AssertU('text', '0.5" 1.5"C 3"R. 4.5"D every 0.5"', T);
  AssertTrue('text parses back', TryParseTabSet(T, True, S2));
  AssertTrue('and is equal', TabSetEqual(S, S2));
  AssertTrue('points text parses back', TryParseTabSet(TabSetToText(S, False), False, S2));
  AssertTrue('and is equal too', TabSetEqual(S, S2));
  AssertTrue('leader on a left stop', TryParseTabSet('2L.', True, S));
  AssertTrue('left leader', S.Stops[0].Leader and (S.Stops[0].Kind = tkLeft));
  AssertU('left leader text', '2"L.', TabSetToText(S, True));
  AssertTrue('repeat only', TryParseTabSet('every .25', True, S));
  AssertEquals('quarter inch', 18.0, S.RepeatEvery, 1e-9);
  AssertTrue('sorted', TryParseTabSet('3 1C', True, S));
  AssertTrue('1 first', (S.Stops[0].Pos = 72) and (S.Stops[0].Kind = tkCenter));
end;

procedure TParagraphTokenTests.CodeLabels;
var
  E: TInlineElement;
begin
  E := TAlignmentElement.Create(paCenter);
  AssertU('align', 'ALIGN:CENTER', E.CodeLabel);
  E.Free;
  E := TIndentElement.Create(36, 0, -18);
  AssertU('indent', 'INDENT:L36 R0 F-18', E.CodeLabel);
  E.Free;
  E := TSpacingElement.Create(0, 6, 1.15);
  AssertU('spacing', 'SPACING:B0 A6 L1.15', E.CodeLabel);
  E.Free;
  E := TTabSetElement.Create(EmptyTabSet);
  AssertU('no tabs', 'TAB SET:default', E.CodeLabel);
  E.Free;
  E := TTabSetElement.Create(TabSetOf('72 144C every 36'));
  AssertU('tabs', 'TAB SET:1" 2"C every 0.5"', E.CodeLabel);
  E.Free;
  E := TPageSetupElement.Create(LetterPage);
  AssertU('page', 'PAGE:Letter portrait', E.CodeLabel);
  E.Free;
end;

procedure TParagraphTokenTests.PageSetupLabelsAndValidity;
var
  S: TPageSetup;
begin
  AssertU('letter', 'Letter portrait', PageSetupLabel(LetterPage));
  AssertU('legal', 'Legal portrait', PageSetupLabel(LegalPage));
  S := A4Page;
  AssertU('a4', 'A4 portrait', PageSetupLabel(S));
  S.Width := A4Page.Height;
  S.Height := A4Page.Width;
  AssertU('landscape', 'A4 landscape', PageSetupLabel(S));
  S := LetterPage;
  S.Width := 300;
  S.Height := 400;
  AssertU('custom', '300x400pt', PageSetupLabel(S));
  AssertTrue('letter is valid', PageSetupValid(LetterPage));
  S := LetterPage;
  S.MarginLeft := 400;
  S.MarginRight := 400;
  AssertFalse('margins leave no width', PageSetupValid(S));
  S := LetterPage;
  S.Height := 0;
  AssertFalse('no height', PageSetupValid(S));
  AssertTrue('a4 by name', PaperPage(' A4 ', S));
  AssertU('a4 named', 'A4 portrait', PageSetupLabel(S));
  AssertTrue('legal by name', PaperPage('legal', S));
  AssertU('legal named', 'Legal portrait', PageSetupLabel(S));
  AssertFalse('unknown paper', PaperPage('foolscap', S));
  AssertU('unknown gives letter', 'Letter portrait', PageSetupLabel(S));
end;

procedure TParagraphTokenTests.CloneKeepsValuesAndId;
var
  E, C: TInlineElement;
begin
  E := TTabSetElement.Create(TabSetOf('99R.'));
  E.ID := 7;
  C := E.Clone;
  AssertTrue('id', C.ID = 7);
  AssertTrue('same stops', TabSetEqual(TTabSetElement(E).Tabs, TTabSetElement(C).Tabs));
  { The clone owns its own copy. }
  TTabSetElement(E).Tabs.Stops[0].Pos := 1;
  AssertEquals('independent', 99.0, TTabSetElement(C).Tabs.Stops[0].Pos, 1e-9);
  E.Free;
  C.Free;
end;

procedure TParagraphTokenTests.StateAndSourceAreUpdated;
var
  Doc: TDocument;
begin
  Doc := TDocument.Create;
  try
    Doc.AppendElement(Doc.Paragraphs[0], TAlignmentElement.Create(paCenter));
    Doc.AppendText(Doc.Paragraphs[0], 'x');
    AssertTrue('default', Doc.GetFormattingAt(DocPos(0, 0, 0)).Alignment = paStart);
    AssertTrue('after the code', Doc.GetFormattingAt(DocPos(0, 1, 0)).Alignment = paCenter);
    AssertTrue('explained', Pos('Alignment = CENTER, set by [ALIGN:CENTER]',
      ExplainProperty(Doc, DocPos(0, 1, 0), fpAlignment)) = 1);
    AssertU('default explained', 'Page = Letter portrait, document default',
      ExplainProperty(Doc, DocPos(0, 0, 0), fpPageSetup));
  finally
    Doc.Free;
  end;
end;

{ TParagraphFileTests }

function TParagraphFileTests.Load(const AXml: UnicodeString): TDocument;
var
  M: TMemoryStream;
  Bytes: UTF8String;
begin
  Result := TDocument.Create;
  Bytes := UTF8Encode(AXml);
  M := TMemoryStream.Create;
  try
    M.WriteBuffer(Bytes[1], Length(Bytes));
    M.Position := 0;
    LoadDocumentXml(Result, M);
  except
    Result.Free;
    M.Free;
    raise;
  end;
  M.Free;
end;

procedure TParagraphFileTests.ExpectBad(const AInner: UnicodeString);
var
  D: TDocument;
  Raised: Boolean;
begin
  Raised := False;
  D := nil;
  try
    D := Load('<document format="1"><paragraph>' + AInner + '</paragraph></document>');
  except
    on EDocumentFormatError do Raised := True;
  end;
  D.Free;
  AssertTrue(string('rejected: ' + AInner), Raised);
end;

procedure TParagraphFileTests.AllCodesAndDefaultsRoundTrip;
var
  A, B: TDocument;
  D: TDocumentDefaults;
  Stops: TTabSet;
  Path: string;
  S: TPageSetup;
begin
  A := TDocument.Create;
  B := TDocument.Create;
  Path := TempFilePath('owp-paragraph.owp');
  try
    D := A.Defaults;
    D.Alignment := paJustify;
    D.LeftIndent := 10;
    D.FirstLineIndent := -5;
    D.SpaceAfter := 6;
    D.LineSpacing := 1.5;
    D.DefaultTabInterval := 48;
    Stops := TabSetOf('100 200.5C. 300D every 36');
    D.TabStops := Stops;
    D.PageSetup := A4Page;
    A.Defaults := D;
    S := LetterPage;
    S.Width := 792;
    S.Height := 612;
    A.AppendElement(A.Paragraphs[0], TAlignmentElement.Create(paRight));
    A.AppendElement(A.Paragraphs[0], TIndentElement.Create(36, 12, -18));
    A.AppendElement(A.Paragraphs[0], TSpacingElement.Create(3, 9, 1.15));
    A.AppendElement(A.Paragraphs[0], TTabSetElement.Create(Stops));
    A.AppendElement(A.Paragraphs[0], TPageSetupElement.Create(S));
    A.AppendText(A.Paragraphs[0], 'text');
    SaveDocumentToFile(A, Path);
    LoadDocumentFromFile(B, Path);
    AssertTrue('document and defaults are identical', DocumentsEqual(A, B));
    AssertU('reveal', RevealCodesText(A), RevealCodesText(B));
  finally
    DeleteFile(Path);
    A.Free;
    B.Free;
  end;
end;

procedure TParagraphFileTests.InvalidValuesAreRejected;
begin
  ExpectBad('<align value="diagonal"/>');
  ExpectBad('<indent left="-1" right="0" first="0"/>');
  ExpectBad('<indent left="a" right="0" first="0"/>');
  ExpectBad('<spacing before="0" after="0" line="0"/>');
  ExpectBad('<spacing before="-1" after="0" line="1"/>');
  ExpectBad('<tabs stops="x"/>');
  ExpectBad('<page width="100" height="100" left="60" right="60" top="0" bottom="0"/>');
  ExpectBad('<page width="100" height="100" left="0" right="0" top="0"/>');
end;

procedure TParagraphFileTests.FilesWithoutTheNewDefaultsStillLoad;
var
  Doc: TDocument;
  M: TMemoryStream;
  Bytes: UTF8String;
begin
  Doc := TDocument.Create;
  M := TMemoryStream.Create;
  try
    Bytes := '<styles format="1"><defaults fontFamily="Arial" baseFontSize="11" ' +
      'language="en-GB" direction="ltr"/></styles>';
    M.WriteBuffer(Bytes[1], Length(Bytes));
    M.Position := 0;
    LoadStylesXml(Doc, M);
    AssertU('font', 'Arial', Doc.Defaults.FontFamily);
    AssertEquals('line spacing default', 1.0, Doc.Defaults.LineSpacing, 1e-9);
    AssertEquals('tab interval default', 36.0, Doc.Defaults.DefaultTabInterval, 1e-9);
    AssertTrue('paper default', PageSetupEquals(Doc.Defaults.PageSetup, LetterPage));
  finally
    M.Free;
    Doc.Free;
  end;
end;

{ TParagraphLayoutTests }

procedure TParagraphLayoutTests.SetUp;
begin
  Doc := TDocument.Create;
  M := TFixedMeasurer.Create;
  L := nil;
end;

procedure TParagraphLayoutTests.TearDown;
begin
  L.Free;
  M.Free;
  Doc.Free;
end;

function TParagraphLayoutTests.Words(K: Integer): UnicodeString;
var
  I: Integer;
begin
  Result := '';
  for I := 1 to K do
    if I < K then Result := Result + 'aaaaaaaaa ' else Result := Result + 'aaaaaaaaa';
end;

procedure TParagraphLayoutTests.Make(AWidth: Double; APageHeight: Double);
begin
  L.Free;
  L := TDocumentLayout.Create(Doc, M, AWidth, 4);
  L.PageHeight := APageHeight;
  L.Build;
end;

procedure TParagraphLayoutTests.Code(P: TParagraph; E: TInlineElement);
begin
  Doc.AppendElement(P, E);
end;

procedure TParagraphLayoutTests.TabAdvancesToTheDefaultStop;
var
  Ln: TLayoutLine;
begin
  Doc.AppendText(Doc.Paragraphs[0], 'a' + #9 + 'b');
  Make(200);
  Ln := L.Paragraphs[0].Lines[0];
  AssertEquals('three fragments', 3, Length(Ln.Fragments));
  AssertEquals('a', 10.0, Ln.Fragments[0].Width, 1e-9);
  AssertEquals('the tab runs to the stop at 36', 26.0, Ln.Fragments[1].Width, 1e-9);
  AssertEquals('b starts at the stop', 36.0, Ln.Fragments[2].X, 1e-9);
end;

procedure TParagraphLayoutTests.SecondTabGoesToTheNextStop;
var
  Ln: TLayoutLine;
begin
  Doc.AppendText(Doc.Paragraphs[0], 'a' + #9 + 'b' + #9 + 'c');
  Make(200);
  Ln := L.Paragraphs[0].Lines[0];
  AssertEquals('c at the second stop', 72.0, Ln.Fragments[4].X, 1e-9);
end;

procedure TParagraphLayoutTests.CustomTabStopThenDefaults;
var
  Ln: TLayoutLine;
begin
  Code(Doc.Paragraphs[0], TTabSetElement.Create(TabSetOf('50')));
  Doc.AppendText(Doc.Paragraphs[0], 'a' + #9 + 'b' + #9 + 'c');
  Make(200);
  Ln := L.Paragraphs[0].Lines[0];
  AssertEquals('b at the custom stop', 50.0, Ln.Fragments[2].X, 1e-9);
  AssertEquals('c at the next default stop beyond it', 72.0, Ln.Fragments[4].X, 1e-9);
end;

procedure TParagraphLayoutTests.RightTabEndsTheTextAtTheStop;
var
  Ln: TLayoutLine;
begin
  Code(Doc.Paragraphs[0], TTabSetElement.Create(TabSetOf('100R')));
  Doc.AppendText(Doc.Paragraphs[0], 'a' + #9 + 'bcd');
  Make(200);
  Ln := L.Paragraphs[0].Lines[0];
  AssertEquals('bcd starts 30 before the stop', 70.0, Ln.Fragments[2].X, 1e-9);
  AssertEquals('and ends at it', 100.0, Ln.Fragments[2].X + Ln.Fragments[2].Width, 1e-9);
end;

procedure TParagraphLayoutTests.CentreTabCentresTheTextOnTheStop;
var
  Ln: TLayoutLine;
begin
  Code(Doc.Paragraphs[0], TTabSetElement.Create(TabSetOf('100C')));
  Doc.AppendText(Doc.Paragraphs[0], 'a' + #9 + 'bcd');
  Make(200);
  Ln := L.Paragraphs[0].Lines[0];
  AssertEquals('bcd is centred on 100', 85.0, Ln.Fragments[2].X, 1e-9);
end;

procedure TParagraphLayoutTests.DecimalTabAlignsTheDecimalPoint;
var
  Ln: TLayoutLine;
begin
  Code(Doc.Paragraphs[0], TTabSetElement.Create(TabSetOf('100D')));
  Doc.AppendText(Doc.Paragraphs[0], 'a' + #9 + '12.5');
  Make(200);
  Ln := L.Paragraphs[0].Lines[0];
  AssertEquals('the point is at the stop', 80.0, Ln.Fragments[2].X, 1e-9);
end;

procedure TParagraphLayoutTests.DecimalTabWithoutAPointActsAsRight;
var
  Ln: TLayoutLine;
begin
  Code(Doc.Paragraphs[0], TTabSetElement.Create(TabSetOf('100D')));
  Doc.AppendText(Doc.Paragraphs[0], 'a' + #9 + '123');
  Make(200);
  Ln := L.Paragraphs[0].Lines[0];
  AssertEquals('ends at the stop', 70.0, Ln.Fragments[2].X, 1e-9);
end;

procedure TParagraphLayoutTests.TextTooWideForAnAlignedTabStartsAtTheTab;
var
  Ln: TLayoutLine;
begin
  Code(Doc.Paragraphs[0], TTabSetElement.Create(TabSetOf('70R')));
  Doc.AppendText(Doc.Paragraphs[0], 'abcdef' + #9 + 'ghijkl');
  Make(300);
  Ln := L.Paragraphs[0].Lines[0];
  AssertEquals('the tab has no width', 0.0, Ln.Fragments[1].Width, 1e-9);
  AssertEquals('the text follows the first part', 60.0, Ln.Fragments[2].X, 1e-9);
end;

procedure TParagraphLayoutTests.LeaderTabIsMarkedAndHasDots;
var
  Ln: TLayoutLine;
  Dots: UnicodeString;
begin
  Code(Doc.Paragraphs[0], TTabSetElement.Create(TabSetOf('100R. 200R')));
  Doc.AppendText(Doc.Paragraphs[0], 'a' + #9 + 'bc' + #9 + 'd');
  Make(300);
  Ln := L.Paragraphs[0].Lines[0];
  AssertTrue('first tab has a leader', Ln.Fragments[1].Leader);
  AssertFalse('second does not', Ln.Fragments[3].Leader);
  AssertFalse('text has none', Ln.Fragments[0].Leader);
  { The tab is 100 - 20 - 10 = 70 wide; " ." is 20 wide: three fit. }
  AssertEquals('tab width', 70.0, Ln.Fragments[1].Width, 1e-9);
  Dots := LeaderText(M, Ln.Fragments[1].Font, Ln.Fragments[1].Width);
  AssertU('dots', ' . . .', Dots);
end;

procedure TParagraphLayoutTests.RepeatingStopsFollowTheLastStop;
var
  Ln: TLayoutLine;
begin
  Code(Doc.Paragraphs[0], TTabSetElement.Create(TabSetOf('50 every 20')));
  Doc.AppendText(Doc.Paragraphs[0], 'a' + #9 + 'b' + #9 + 'c' + #9 + 'd');
  Make(300);
  Ln := L.Paragraphs[0].Lines[0];
  AssertEquals('b at the explicit stop', 50.0, Ln.Fragments[2].X, 1e-9);
  AssertEquals('c at the first repeat', 70.0, Ln.Fragments[4].X, 1e-9);
  AssertEquals('d at the second', 90.0, Ln.Fragments[6].X, 1e-9);
end;

procedure TParagraphLayoutTests.RepeatingStopsWithoutExplicitOnesStartAtTheInterval;
var
  Ln: TLayoutLine;
begin
  Code(Doc.Paragraphs[0], TTabSetElement.Create(TabSetOf('every 30')));
  Doc.AppendText(Doc.Paragraphs[0], 'a' + #9 + 'b' + #9 + 'c');
  Make(300);
  Ln := L.Paragraphs[0].Lines[0];
  AssertEquals('b', 30.0, Ln.Fragments[2].X, 1e-9);
  AssertEquals('c', 60.0, Ln.Fragments[4].X, 1e-9);
end;

procedure TParagraphLayoutTests.TabsAreScopedByTheNextTabOnly;
var
  Ln: TLayoutLine;
begin
  { The text after the first tab ends at the next tab, so it is the width of
    "bc" (20) that the right tab aligns, not "bc" plus "d". }
  Code(Doc.Paragraphs[0], TTabSetElement.Create(TabSetOf('100R 150R')));
  Doc.AppendText(Doc.Paragraphs[0], 'a' + #9 + 'bc' + #9 + 'defg');
  Make(300);
  Ln := L.Paragraphs[0].Lines[0];
  AssertEquals('bc ends at 100', 80.0, Ln.Fragments[2].X, 1e-9);
  AssertEquals('defg ends at 150', 110.0, Ln.Fragments[4].X, 1e-9);
end;

procedure TParagraphLayoutTests.TabIsOneColumn;
var
  Idx: Integer;
begin
  Doc.AppendText(Doc.Paragraphs[0], 'a' + #9 + 'b');
  Make(200);
  AssertEquals('columns', 3, L.Paragraphs[0].Cols);
  AssertEquals('after the tab', 36.0, L.CaretPoint(0, 2, Idx), 1e-9);
end;

procedure TParagraphLayoutTests.LeftIndentNarrowsAndShifts;
var
  P: TLayoutParagraph;
begin
  Code(Doc.Paragraphs[0], TIndentElement.Create(20, 0, 0));
  Doc.AppendText(Doc.Paragraphs[0], 'aaaa bbbb cccc');
  Make(100);
  P := L.Paragraphs[0];
  AssertEquals('three lines in 80', 3, Length(P.Lines));
  AssertEquals('shifted', 20.0, P.Lines[0].X, 1e-9);
  AssertEquals('every line', 20.0, P.Lines[2].X, 1e-9);
end;

procedure TParagraphLayoutTests.RightIndentNarrowsTheText;
var
  P: TLayoutParagraph;
begin
  Code(Doc.Paragraphs[0], TIndentElement.Create(0, 40, 0));
  Doc.AppendText(Doc.Paragraphs[0], 'aaaa bbbb');
  Make(100);
  P := L.Paragraphs[0];
  AssertEquals('wraps in 60', 2, Length(P.Lines));
  AssertEquals('left edge unchanged', 0.0, P.Lines[0].X, 1e-9);
end;

procedure TParagraphLayoutTests.FirstLineIndentOnlyAffectsTheFirstLine;
var
  P: TLayoutParagraph;
begin
  Code(Doc.Paragraphs[0], TIndentElement.Create(0, 0, 30));
  Doc.AppendText(Doc.Paragraphs[0], 'aaaa bbbb cccc');
  Make(100);
  P := L.Paragraphs[0];
  AssertEquals('two lines', 2, Length(P.Lines));
  AssertEquals('first line indented', 30.0, P.Lines[0].X, 1e-9);
  AssertEquals('first line holds one word', 5, P.Lines[0].EndCol);
  AssertEquals('later lines at the margin', 0.0, P.Lines[1].X, 1e-9);
end;

procedure TParagraphLayoutTests.HangingIndent;
var
  P: TLayoutParagraph;
begin
  Code(Doc.Paragraphs[0], TIndentElement.Create(30, 0, -30));
  Doc.AppendText(Doc.Paragraphs[0], 'aaaa bbbb cccc dddd eeee');
  Make(100);
  P := L.Paragraphs[0];
  AssertEquals('first line at the margin', 0.0, P.Lines[0].X, 1e-9);
  AssertEquals('continuation lines indented', 30.0, P.Lines[1].X, 1e-9);
end;

procedure TParagraphLayoutTests.CenterAndRightAlignment;
begin
  Code(Doc.Paragraphs[0], TAlignmentElement.Create(paCenter));
  Doc.AppendText(Doc.Paragraphs[0], 'hello');
  Code(Doc.AppendParagraph, TAlignmentElement.Create(paRight));
  Doc.AppendText(Doc.Paragraphs[1], 'hello');
  Make(100);
  AssertEquals('centred', 25.0, L.Paragraphs[0].Lines[0].X, 1e-9);
  AssertEquals('right', 50.0, L.Paragraphs[1].Lines[0].X, 1e-9);
end;

procedure TParagraphLayoutTests.RightAlignedLineIgnoresHangingSpaces;
begin
  Code(Doc.Paragraphs[0], TAlignmentElement.Create(paRight));
  Doc.AppendText(Doc.Paragraphs[0], 'hello ');
  Make(100);
  AssertEquals('the word is flush right', 50.0, L.Paragraphs[0].Lines[0].X, 1e-9);
end;

procedure TParagraphLayoutTests.JustifyStretchesAllButTheLastLine;
var
  P: TLayoutParagraph;
begin
  Code(Doc.Paragraphs[0], TAlignmentElement.Create(paJustify));
  Doc.AppendText(Doc.Paragraphs[0], 'aaaa bbbb cccc');
  Make(100);
  P := L.Paragraphs[0];
  AssertEquals('two lines', 2, Length(P.Lines));
  AssertEquals('the gap takes the slack', 60.0, P.Lines[0].Fragments[0].Width, 1e-9);
  AssertEquals('second word moved right', 60.0, P.Lines[0].Fragments[1].X, 1e-9);
  AssertEquals('last line is not stretched', 40.0, P.Lines[1].Fragments[0].Width, 1e-9);
  AssertEquals('and starts at the margin', 0.0, P.Lines[1].X, 1e-9);
end;

procedure TParagraphLayoutTests.AlignmentCodeInsideAParagraphAppliesToAllItsLines;
var
  P: TLayoutParagraph;
begin
  Doc.AppendText(Doc.Paragraphs[0], 'aaaa bbbb ');
  Code(Doc.Paragraphs[0], TAlignmentElement.Create(paRight));
  Doc.AppendText(Doc.Paragraphs[0], 'cccc');
  Make(100);
  P := L.Paragraphs[0];
  AssertEquals('first line right aligned too', 10.0, P.Lines[0].X, 1e-9);
  AssertEquals('last line', 60.0, P.Lines[1].X, 1e-9);
end;

procedure TParagraphLayoutTests.FormattingCarriesToTheNextParagraph;
begin
  Code(Doc.Paragraphs[0], TAlignmentElement.Create(paCenter));
  Doc.AppendText(Doc.Paragraphs[0], 'a');
  Doc.AppendText(Doc.AppendParagraph, 'b');
  Make(100);
  AssertEquals('inherited', 45.0, L.Paragraphs[1].Lines[0].X, 1e-9);
end;

procedure TParagraphLayoutTests.SpacingBeforeAndAfter;
begin
  Code(Doc.Paragraphs[0], TSpacingElement.Create(10, 5, 1));
  Doc.AppendText(Doc.Paragraphs[0], 'a');
  Doc.AppendText(Doc.AppendParagraph, 'b');
  Make(100);
  AssertEquals('no space before the first paragraph', 0.0, L.Paragraphs[0].Lines[0].PageY, 1e-9);
  { 12 high + 5 after + 4 gap + 10 before }
  AssertEquals('second paragraph', 31.0, L.Paragraphs[1].Lines[0].PageY, 1e-9);
  AssertEquals('continuous top agrees', 31.0, L.Paragraphs[1].Top, 1e-9);
end;

procedure TParagraphLayoutTests.SpaceBeforeIsDroppedAtTheTopOfAPage;
begin
  Code(Doc.Paragraphs[0], TSpacingElement.Create(10, 0, 1));
  Doc.AppendText(Doc.Paragraphs[0], Words(8));        { fills page 1 }
  Doc.AppendText(Doc.AppendParagraph, 'b');
  Make(100, 100);
  AssertEquals('next page', 1, L.Paragraphs[1].FirstPage);
  AssertEquals('no space before at the top', 0.0, L.Paragraphs[1].Lines[0].PageY, 1e-9);
end;

procedure TParagraphLayoutTests.LineSpacingScalesTheLine;
var
  Ln: TLayoutLine;
begin
  Code(Doc.Paragraphs[0], TSpacingElement.Create(0, 0, 2));
  Doc.AppendText(Doc.Paragraphs[0], 'a');
  Make(100);
  Ln := L.Paragraphs[0].Lines[0];
  AssertEquals('twice as tall', 24.0, Ln.Height, 1e-9);
  AssertEquals('extra space above the text', 21.6, Ln.Ascent, 1e-9);
end;

procedure TParagraphLayoutTests.EmptyCenteredParagraphPlacesTheCaretInTheMiddle;
var
  Idx: Integer;
begin
  Code(Doc.Paragraphs[0], TAlignmentElement.Create(paCenter));
  Make(100);
  AssertEquals('caret', 50.0, L.CaretPoint(0, 0, Idx), 1e-9);
end;

procedure TParagraphLayoutTests.UnitsPerPointScalesLengths;
var
  Ln: TLayoutLine;
begin
  Code(Doc.Paragraphs[0], TIndentElement.Create(10, 0, 0));
  Doc.AppendText(Doc.Paragraphs[0], 'a' + #9 + 'b');
  Make(500);
  L.UnitsPerPoint := 2;
  L.Build;
  Ln := L.Paragraphs[0].Lines[0];
  AssertEquals('indent 10 pt = 20 units', 20.0, Ln.X, 1e-9);
  { The tab stop is at 36 pt = 72 units from the margin: a starts at 20, is 10
    wide, so the tab runs from 30 to 72. }
  AssertEquals('b sits at the stop, measured from the margin', 72.0,
    Ln.X + Ln.Fragments[2].X, 1e-9);
end;

procedure TParagraphLayoutTests.PageSetupGivesTextWidthAndHeight;
var
  S: TPageSetup;
  G: TPageGeometry;
begin
  S := LetterPage;
  S.Width := 300;
  S.Height := 400;
  S.MarginLeft := 50;
  S.MarginRight := 50;
  S.MarginTop := 50;
  S.MarginBottom := 50;
  Code(Doc.Paragraphs[0], TPageSetupElement.Create(S));
  Doc.AppendText(Doc.Paragraphs[0], Words(4));
  L := TDocumentLayout.Create(Doc, M, 999, 4);
  L.UsePageSetup := True;
  L.Build;
  G := L.PageGeometry(0);
  AssertEquals('text width', 200.0, G.TextWidth, 1e-9);
  AssertEquals('text height', 300.0, G.TextHeight, 1e-9);
  AssertEquals('page width', 300.0, G.PageWidth, 1e-9);
  AssertEquals('two words per 200-wide line', 2, Length(L.Paragraphs[0].Lines));
end;

procedure TParagraphLayoutTests.PageSetupGivesPageLength;
var
  S: TPageSetup;
begin
  S := LetterPage;
  S.Width := 200;
  S.Height := 100;
  S.MarginLeft := 50;
  S.MarginRight := 50;
  S.MarginTop := 20;
  S.MarginBottom := 20;       { text area 100 wide, 60 high: five lines }
  Code(Doc.Paragraphs[0], TPageSetupElement.Create(S));
  Doc.AppendText(Doc.Paragraphs[0], Words(7));
  L := TDocumentLayout.Create(Doc, M, 999, 4);
  L.UsePageSetup := True;
  L.Build;
  AssertEquals('seven lines in two pages', 2, L.PageCount);
  AssertEquals('five on the first', 0, L.Paragraphs[0].Lines[4].Page);
  AssertEquals('two on the second', 1, L.Paragraphs[0].Lines[5].Page);
  AssertEquals('geometry of page 2', 60.0, L.PageGeometry(1).TextHeight, 1e-9);
end;

procedure TParagraphLayoutTests.NewPaperStartsANewSectionOnANewPage;
var
  S: TPageSetup;
begin
  Doc.AppendText(Doc.Paragraphs[0], 'a');
  S := LetterPage;
  S.Width := 300;
  S.Height := 400;
  Code(Doc.AppendParagraph, TPageSetupElement.Create(S));
  Doc.AppendText(Doc.Paragraphs[1], 'b');
  Doc.AppendText(Doc.AppendParagraph, 'c');
  L := TDocumentLayout.Create(Doc, M, 999, 4);
  L.UsePageSetup := True;
  L.Build;
  AssertEquals('first section', 0, L.Paragraphs[0].FirstPage);
  AssertEquals('new paper, new page', 1, L.Paragraphs[1].FirstPage);
  AssertEquals('same paper continues', 1, L.Paragraphs[2].FirstPage);
  AssertEquals('page 1 is letter', 612.0, L.PageGeometry(0).PageWidth, 1e-9);
  AssertEquals('page 2 is the new paper', 300.0, L.PageGeometry(1).PageWidth, 1e-9);
end;

{ TParagraphCommandTests }

procedure TParagraphCommandTests.SetUp;
begin
  Doc := TDocument.Create;
  Ed := TEditor.Create(Doc);
end;

procedure TParagraphCommandTests.TearDown;
begin
  Ed.Free;
  Doc.Free;
end;

function TParagraphCommandTests.Reveal: UnicodeString;
begin
  Result := RevealCodesText(Doc);
end;

procedure TParagraphCommandTests.Make3;
begin
  Ed.TypeText('a' + #10 + 'b' + #10 + 'c');
end;

procedure TParagraphCommandTests.AlignmentOnTheCaretParagraphRestoresAfterwards;
begin
  Make3;
  Ed.SetCaret(1, 1, False);
  Ed.SetAlignment(paCenter);
  AssertU('reveal', 'a[PARA]' + #10 + '[ALIGN:CENTER]b[PARA]' + #10 + '[ALIGN:START]c[PARA]', Reveal);
  AssertEquals('caret stays after the same character', 2, Ed.Caret.Slot);
  AssertTrue('the caret paragraph is centred', Ed.ParagraphFormatAtCaret.Alignment = paCenter);
end;

procedure TParagraphCommandTests.UndoAndRedoAreOneStep;
var
  Before: UnicodeString;
begin
  Make3;
  Before := Reveal;
  Ed.SetCaret(1, 1, False);
  Ed.SetAlignment(paCenter);
  Ed.Undo;
  AssertU('undone', Before, Reveal);
  AssertEquals('caret restored', 1, Ed.Caret.Slot);
  Ed.Redo;
  AssertTrue('redone', Pos('[ALIGN:CENTER]', Reveal) > 0);
  AssertInvariants('end', Doc);
end;

procedure TParagraphCommandTests.NoRestoreWhenTheNextParagraphHasItsOwnCode;
begin
  Make3;
  Ed.SetCaret(2, 0, False);
  Ed.SetAlignment(paRight);
  Ed.SetCaret(1, 0, False);
  Ed.SetAlignment(paCenter);
  AssertU('reveal', 'a[PARA]' + #10 + '[ALIGN:CENTER]b[PARA]' + #10 + '[ALIGN:RIGHT]c[PARA]', Reveal);
end;

procedure TParagraphCommandTests.SelectionReplacesCodesAndRestoresAfterTheLastParagraph;
begin
  Ed.TypeText('a' + #10 + 'b' + #10 + 'c' + #10 + 'd');
  Ed.SetCaret(1, 0, False);
  Ed.SetAlignment(paRight);
  AssertU('setup', 'a[PARA]' + #10 + '[ALIGN:RIGHT]b[PARA]' + #10 + '[ALIGN:START]c[PARA]' +
    #10 + 'd[PARA]', Reveal);
  Ed.SetCaret(0, 0, False);
  Ed.SetCaret(2, 1, True);
  Ed.SetAlignment(paCenter);
  AssertU('reveal', '[ALIGN:CENTER]a[PARA]' + #10 + 'b[PARA]' + #10 + 'c[PARA]' + #10 +
    '[ALIGN:START]d[PARA]', Reveal);
  AssertTrue('selection kept', Ed.HasSelection);
end;

procedure TParagraphCommandTests.SelectionEndingAtAParagraphStartExcludesIt;
begin
  Make3;
  Ed.SetCaret(0, 0, False);
  Ed.SetCaret(1, 0, True);
  Ed.SetAlignment(paCenter);
  AssertU('reveal', '[ALIGN:CENTER]a[PARA]' + #10 + '[ALIGN:START]b[PARA]' + #10 + 'c[PARA]', Reveal);
end;

procedure TParagraphCommandTests.LeftIndentChangesReplaceTheCode;
begin
  Ed.TypeText('a');
  Ed.ChangeLeftIndent(36);
  AssertU('first', '[INDENT:L36 R0 F0]a[PARA]', Reveal);
  Ed.ChangeLeftIndent(36);
  AssertU('replaced, not stacked', '[INDENT:L72 R0 F0]a[PARA]', Reveal);
  Ed.ChangeLeftIndent(-500);
  AssertU('never below zero', '[INDENT:L0 R0 F0]a[PARA]', Reveal);
end;

procedure TParagraphCommandTests.SpacingAndTabStopsCommands;
begin
  Ed.TypeText('a');
  Ed.SetSpacing(0, 6, 1.15);
  Ed.SetTabSet(TabSetOf('72 144R.'));
  AssertTrue('spacing', Pos('[SPACING:B0 A6 L1.15]', Reveal) > 0);
  AssertTrue('tabs', Pos('[TAB SET:1" 2"R.]', Reveal) > 0);
end;

procedure TParagraphCommandTests.PageSetupForTheWholeDocumentReplacesAllCodes;
begin
  Make3;
  Ed.SetCaret(1, 0, False);
  Ed.SetPageSetup(LegalPage, False);
  Ed.SetCaret(2, 0, False);
  Ed.SetPageSetup(A4Page, False);
  AssertU('two sections', 'a[PARA]' + #10 + '[PAGE:Legal portrait]b[PARA]' + #10 +
    '[PAGE:A4 portrait]c[PARA]', Reveal);
  Ed.SetPageSetup(LetterPage, True);
  AssertU('one code at the start', '[PAGE:Letter portrait]a[PARA]' + #10 + 'b[PARA]' + #10 +
    'c[PARA]', Reveal);
  Ed.Undo;
  AssertTrue('undo brings the sections back', Pos('[PAGE:Legal portrait]', Reveal) > 0);
end;

procedure TParagraphCommandTests.PageSetupFromHereBeginsASection;
begin
  Make3;
  Ed.SetCaret(1, 1, False);
  Ed.SetPageSetup(LegalPage, False);
  AssertU('reveal', 'a[PARA]' + #10 + '[PAGE:Legal portrait]b[PARA]' + #10 + 'c[PARA]', Reveal);
end;

procedure TParagraphCommandTests.ImpossiblePageSetupIsRejected;
var
  S: TPageSetup;
  Raised: Boolean;
  Before: UnicodeString;
begin
  Make3;
  Before := Reveal;
  S := LetterPage;
  S.MarginLeft := 400;
  S.MarginRight := 400;
  Raised := False;
  try
    Ed.SetPageSetup(S, True);
  except
    on EDocumentError do Raised := True;
  end;
  AssertTrue('rejected', Raised);
  AssertU('nothing changed', Before, Reveal);
end;

procedure TParagraphCommandTests.NewParagraphInheritsTheFormat;
begin
  Ed.TypeText('a');
  Ed.SetAlignment(paCenter);
  Ed.MoveDocumentEnd(False);
  Ed.InsertParagraphBreak;
  AssertEquals('two paragraphs', 2, Doc.ParagraphCount);
  AssertTrue('inherited', Ed.ParagraphFormatAtCaret.Alignment = paCenter);
end;

procedure TParagraphCommandTests.RedundantParagraphCodesAreNormalizedAway;
begin
  Ed.TypeText('a');
  Ed.SetAlignment(paStart);        { already the default }
  AssertTrue('code is there', Pos('[ALIGN:START]', Reveal) > 0);
  AssertEquals('removed', 1, Ed.NormalizeDocument);
  AssertU('gone', 'a[PARA]', Reveal);
end;

procedure TParagraphCommandTests.BackspaceMergeKeepsTheFirstParagraphsFormat;
var
  Before: UnicodeString;
begin
  Make3;
  { A raw code (no restoring code after it): b is centred and c inherits it. }
  Ed.Mode := cmCodes;
  Ed.SetCaret(1, 0, False);
  Ed.InsertCode(TAlignmentElement.Create(paCenter));
  Ed.Mode := cmContent;
  Before := Reveal;
  AssertU('setup', 'a[PARA]' + #10 + '[ALIGN:CENTER]b[PARA]' + #10 + 'c[PARA]', Before);
  AssertTrue('c inherits', Doc.GetFormattingAt(DocPos(2, 0, 0)).Alignment = paCenter);
  Ed.SetCaret(1, 0, False);
  Ed.DeleteBackward;
  AssertU('a keeps its format, b joins it, c stays centred', 'ab[PARA]' + #10 +
    '[ALIGN:CENTER]c[PARA]', Reveal);
  AssertTrue('merged paragraph is not centred',
    Doc.GetFormattingAt(DocPos(0, 1, 0)).Alignment = paStart);
  Ed.Undo;
  AssertU('undo restores everything', Before, Reveal);
  AssertInvariants('end', Doc);
end;

procedure TParagraphCommandTests.DeleteMergeKeepsTheFirstParagraphsFormat;
begin
  Make3;
  Ed.Mode := cmCodes;
  Ed.SetCaret(1, 0, False);
  Ed.InsertCode(TAlignmentElement.Create(paRight));
  Ed.Mode := cmContent;
  Ed.SetCaret(0, 1, False);        { end of "a" }
  Ed.DeleteForward;
  AssertU('reveal', 'ab[PARA]' + #10 + '[ALIGN:RIGHT]c[PARA]', Reveal);
end;

procedure TParagraphCommandTests.MergeDoesNotDisturbAParagraphWithItsOwnCode;
begin
  Make3;
  Ed.SetCaret(2, 0, False);
  Ed.SetAlignment(paRight);        { c has its own code }
  Ed.SetCaret(1, 0, False);
  Ed.SetAlignment(paCenter);       { b centred; c keeps its own }
  Ed.SetCaret(1, 0, False);
  Ed.DeleteBackward;
  AssertU('no extra code before c', 'ab[PARA]' + #10 + '[ALIGN:RIGHT]c[PARA]', Reveal);
end;

initialization
  RegisterTest(TParagraphTokenTests);
  RegisterTest(TParagraphFileTests);
  RegisterTest(TParagraphLayoutTests);
  RegisterTest(TParagraphCommandTests);

end.
