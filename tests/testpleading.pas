unit TestPleading;

{ Tests for the [Line Height] code (a fixed height for every line of a
  paragraph, as WordPerfect's Line Height: Fixed) and for pleading paper. }

{$I defines.inc}

interface

uses
  SysUtils, Classes, fpcunit, testregistry, DocumentTokens, DocumentModel,
  Formatting, Editor, Layout, Serialization, DocPackage, DocxExport, DocxFormat,
  OdfFormat, RevealCodes, TestLayout, TestHelpers;

type
  TLineHeightTests = class(TTestCase)
  private
    Doc: TDocument;
    M: TFixedMeasurer;
    L: TDocumentLayout;
    Ed: TEditor;
    procedure Make;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure CodeLabels;
    procedure RoundTripsThroughTheFileFormat;
    procedure NegativeOrMissingHeightIsRejected;
    procedure FixedHeightReplacesTheFontsHeight;
    procedure LineSpacingMultipliesTheFixedHeight;
    procedure TallerTextKeepsTheFixedHeight;
    procedure EmptyParagraphHasTheFixedHeight;
    procedure ZeroIsAutomatic;
    procedure EditorSetsAndRestoresTheCode;
    procedure NegativeHeightIsRefused;
    procedure WordExactSpacingBothWays;
    procedure OdtLengthBothWays;
  end;

  TPleadingTests = class(TTestCase)
  private
    Doc: TDocument;
    M: TFixedMeasurer;
    L: TDocumentLayout;
    Ed: TEditor;
    procedure Make;
    function Para(const AText: UnicodeString): TParagraph;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure CodeLabels;
    procedure RoundTripsThroughTheFileFormat;
    procedure BadCodesAreRejected;
    procedure NumbersDownTheLeftMargin;
    procedure NumbersStopAtTheFootOfTheTextArea;
    procedure LinesRunTheHeightOfThePage;
    procedure NothingWithoutACode;
    procedure CodeAfterTextIsForTheNextPage;
    procedure OffCodeEndsIt;
    procedure TextOnTheGridSitsOnTheNumbers;
    procedure EditorPlacesTheCodeAndTheGrid;
    procedure WholeDocumentReplacesTheCodeAtTheStart;
    procedure NormalizingKeepsTheCode;
  end;

implementation

function PartText(AParts: TPackageParts; const AName: string): string;
var
  S: TStream;
  B: TBytes;
begin
  S := AParts.OpenPart(AName);
  try
    B := nil;
    SetLength(B, S.Size);
    if S.Size > 0 then
      S.ReadBuffer(B[0], S.Size);
    Result := string(TEncoding.UTF8.GetAnsiString(B));
  finally
    S.Free;
  end;
end;

function StreamText(S: TMemoryStream): string;
begin
  SetString(Result, PAnsiChar(S.Memory), S.Size);
end;

function CodeCount(ADoc: TDocument; AKind: TInlineKind): Integer;
var
  I, J: Integer;
begin
  Result := 0;
  for I := 0 to ADoc.ParagraphCount - 1 do
    for J := 0 to ADoc.Paragraphs[I].Count - 1 do
      if ADoc.Paragraphs[I][J].Kind = AKind then
        Inc(Result);
end;

{ The line height in force at the end of APara of ADoc. }
function HeightAfter(ADoc: TDocument; APara: Integer): Double;
var
  St: TFormattingState;
  I, J: Integer;
begin
  St := DefaultFormattingState(ADoc.Defaults);
  for I := 0 to APara do
    for J := 0 to ADoc.Paragraphs[I].Count - 1 do
      ApplyElement(St, ADoc.Paragraphs[I][J]);
  Result := St.LineHeight;
end;

{ TLineHeightTests }

procedure TLineHeightTests.SetUp;
begin
  Doc := TDocument.Create;
  M := TFixedMeasurer.Create;
  L := nil;
  Ed := nil;
end;

procedure TLineHeightTests.TearDown;
begin
  Ed.Free;
  L.Free;
  M.Free;
  Doc.Free;
end;

procedure TLineHeightTests.Make;
begin
  L.Free;
  L := TDocumentLayout.Create(Doc, M, 200, 4);
  L.Build;
end;

procedure TLineHeightTests.CodeLabels;
var
  E: TInlineElement;
begin
  E := TLineHeightElement.Create(12);
  AssertU('fixed', 'LINE HEIGHT:12pt', E.CodeLabel);
  E.Free;
  E := TLineHeightElement.Create(13.5);
  AssertU('fraction', 'LINE HEIGHT:13.5pt', E.CodeLabel);
  E.Free;
  E := TLineHeightElement.Create(0);
  AssertU('automatic', 'LINE HEIGHT:AUTO', E.CodeLabel);
  E.Free;
end;

procedure TLineHeightTests.RoundTripsThroughTheFileFormat;
var
  S: TMemoryStream;
  B: TDocument;
begin
  Doc.AppendElement(Doc.Paragraphs[0], TLineHeightElement.Create(12));
  Doc.AppendText(Doc.Paragraphs[0], 'fixed');
  Doc.AppendElement(Doc.AppendParagraph, TLineHeightElement.Create(0));
  Doc.AppendText(Doc.Paragraphs[1], 'automatic');
  S := TMemoryStream.Create;
  B := TDocument.Create;
  try
    SaveDocumentXml(Doc, S);
    AssertTrue('stored as an element', Pos('<lineheight value="12"/>', StreamText(S)) > 0);
    S.Position := 0;
    LoadDocumentXml(B, S);
    AssertTrue('same document', ContentsEqual(Doc, B));
    AssertU('reveal', RevealCodesText(Doc), RevealCodesText(B));
  finally
    B.Free;
    S.Free;
  end;
end;

procedure TLineHeightTests.NegativeOrMissingHeightIsRejected;

  procedure ExpectBad(const AInner: UnicodeString);
  var
    D: TDocument;
    S: TStringStream;
    Raised: Boolean;
  begin
    Raised := False;
    D := TDocument.Create;
    S := TStringStream.Create(UTF8Encode('<document format="1"><paragraph>' + AInner +
      '</paragraph></document>'));
    try
      try
        LoadDocumentXml(D, S);
      except
        on EDocumentFormatError do Raised := True;
      end;
    finally
      S.Free;
      D.Free;
    end;
    AssertTrue(string('rejected: ' + AInner), Raised);
  end;

begin
  ExpectBad('<lineheight value="-1"/>');
  ExpectBad('<lineheight value="tall"/>');
  ExpectBad('<lineheight/>');
end;

{ The test measurer's 12-point font: ascent 9.6, descent 2.4. }
procedure TLineHeightTests.FixedHeightReplacesTheFontsHeight;
var
  Ln: TLayoutLine;
begin
  Doc.AppendElement(Doc.Paragraphs[0], TLineHeightElement.Create(18));
  Doc.AppendText(Doc.Paragraphs[0], 'a');
  Make;
  Ln := L.Paragraphs[0].Lines[0];
  AssertEquals('the fixed height', 18.0, Ln.Height, 1e-9);
  AssertEquals('baseline the descent above the bottom', 15.6, Ln.Ascent, 1e-9);
end;

procedure TLineHeightTests.LineSpacingMultipliesTheFixedHeight;
var
  Ln: TLayoutLine;
begin
  Doc.AppendElement(Doc.Paragraphs[0], TSpacingElement.Create(0, 0, 2));
  Doc.AppendElement(Doc.Paragraphs[0], TLineHeightElement.Create(12));
  Doc.AppendText(Doc.Paragraphs[0], 'a');
  Make;
  Ln := L.Paragraphs[0].Lines[0];
  AssertEquals('12 points double spaced', 24.0, Ln.Height, 1e-9);
  AssertEquals('baseline', 21.6, Ln.Ascent, 1e-9);
end;

procedure TLineHeightTests.TallerTextKeepsTheFixedHeight;
var
  Ln: TLayoutLine;
begin
  Doc.AppendElement(Doc.Paragraphs[0], TLineHeightElement.Create(12));
  Doc.AppendElement(Doc.Paragraphs[0], TFontSizeElement.Create(RelativeSize(200)));
  Doc.AppendText(Doc.Paragraphs[0], 'a');
  Make;
  Ln := L.Paragraphs[0].Lines[0];
  AssertEquals('still 12 points', 12.0, Ln.Height, 1e-9);
  AssertEquals('the 24-point text reaches into the line above', 12.0 - 4.8, Ln.Ascent, 1e-9);
end;

procedure TLineHeightTests.EmptyParagraphHasTheFixedHeight;
begin
  Doc.AppendElement(Doc.Paragraphs[0], TLineHeightElement.Create(20));
  Make;
  AssertEquals('empty line', 20.0, L.Paragraphs[0].Lines[0].Height, 1e-9);
  AssertEquals('baseline', 17.6, L.Paragraphs[0].Lines[0].Ascent, 1e-9);
end;

procedure TLineHeightTests.ZeroIsAutomatic;
var
  Ln: TLayoutLine;
begin
  Doc.AppendElement(Doc.Paragraphs[0], TLineHeightElement.Create(30));
  Doc.AppendText(Doc.Paragraphs[0], 'a');
  Doc.AppendElement(Doc.AppendParagraph, TLineHeightElement.Create(0));
  Doc.AppendText(Doc.Paragraphs[1], 'b');
  Make;
  AssertEquals('fixed first', 30.0, L.Paragraphs[0].Lines[0].Height, 1e-9);
  Ln := L.Paragraphs[1].Lines[0];
  AssertEquals('the fonts again', 12.0, Ln.Height, 1e-9);
  AssertEquals('baseline', 9.6, Ln.Ascent, 1e-9);
end;

procedure TLineHeightTests.EditorSetsAndRestoresTheCode;
begin
  Ed := TEditor.Create(Doc);
  Ed.TypeText('a' + #10 + 'b' + #10 + 'c');
  Ed.SetCaret(1, 0, False);
  Ed.SetLineHeight(12);
  AssertU('code and restore', 'a[PARA]' + #10 + '[LINE HEIGHT:12pt]b[PARA]' + #10 +
    '[LINE HEIGHT:AUTO]c[PARA]', RevealCodesText(Doc));
  AssertEquals('caret paragraph', 12.0, Ed.ParagraphFormatAtCaret.LineHeight, 1e-9);
  Ed.Undo;
  AssertU('undone', 'a[PARA]' + #10 + 'b[PARA]' + #10 + 'c[PARA]', RevealCodesText(Doc));
end;

procedure TLineHeightTests.NegativeHeightIsRefused;
var
  Raised: Boolean;
begin
  Ed := TEditor.Create(Doc);
  Ed.TypeText('a');
  Raised := False;
  try
    Ed.SetLineHeight(-1);
  except
    on EDocumentError do Raised := True;
  end;
  AssertTrue('refused', Raised);
  AssertU('unchanged', 'a[PARA]', RevealCodesText(Doc));
end;

procedure TLineHeightTests.WordExactSpacingBothWays;
var
  Parts: TPackageParts;
  B: TDocument;
  X: string;
begin
  Doc.AppendElement(Doc.Paragraphs[0], TSpacingElement.Create(0, 0, 2));
  Doc.AppendElement(Doc.Paragraphs[0], TLineHeightElement.Create(12));
  Doc.AppendText(Doc.Paragraphs[0], 'fixed');
  Doc.AppendElement(Doc.AppendParagraph, TLineHeightElement.Create(0));
  Doc.AppendText(Doc.Paragraphs[1], 'automatic');
  Parts := TPackageParts.Create;
  B := TDocument.Create;
  try
    BuildDocxParts(Doc, Parts);
    X := PartText(Parts, 'word/document.xml');
    AssertTrue('exactly 24 points', Pos('w:line="480" w:lineRule="exact"', X) > 0);
    AssertTrue('then double, automatic', Pos('w:line="480" w:lineRule="auto"', X) > 0);
    LoadDocumentFromDocxParts(B, Parts);
    { Word keeps only the product: exactly 24 points, single spaced. }
    AssertEquals('fixed height read back', 24.0, HeightAfter(B, 0), 1e-9);
    AssertEquals('automatic again', 0.0, HeightAfter(B, 1), 1e-9);
  finally
    B.Free;
    Parts.Free;
  end;
end;

procedure TLineHeightTests.OdtLengthBothWays;
var
  Parts: TPackageParts;
  B: TDocument;
  X: string;
begin
  Doc.AppendElement(Doc.Paragraphs[0], TLineHeightElement.Create(14));
  Doc.AppendText(Doc.Paragraphs[0], 'fixed');
  Doc.AppendElement(Doc.AppendParagraph, TLineHeightElement.Create(0));
  Doc.AppendText(Doc.Paragraphs[1], 'automatic');
  Parts := TPackageParts.Create;
  B := TDocument.Create;
  try
    BuildOdtParts(Doc, Parts);
    X := PartText(Parts, 'content.xml');
    AssertTrue('a length', Pos('fo:line-height="14pt"', X) > 0);
    AssertTrue('then a percentage', Pos('fo:line-height="100%"', X) > 0);
    LoadDocumentFromOdtParts(B, Parts);
    AssertEquals('fixed height read back', 14.0, HeightAfter(B, 0), 1e-9);
    AssertEquals('automatic again', 0.0, HeightAfter(B, 1), 1e-9);
  finally
    B.Free;
    Parts.Free;
  end;
end;

{ TPleadingTests: a Letter page, 1-inch margins (a text area 468 by 648
  points), laid out in points with the test measurer's 12-point font
  (ascent 9.6, descent 2.4; every character 10 points wide). }

procedure TPleadingTests.SetUp;
begin
  Doc := TDocument.Create;
  M := TFixedMeasurer.Create;
  L := nil;
  Ed := nil;
end;

procedure TPleadingTests.TearDown;
begin
  Ed.Free;
  L.Free;
  M.Free;
  Doc.Free;
end;

procedure TPleadingTests.Make;
begin
  L.Free;
  L := TDocumentLayout.Create(Doc, M, 0, 0);
  L.UsePageSetup := True;
  L.Build;
end;

function TPleadingTests.Para(const AText: UnicodeString): TParagraph;
begin
  if (Doc.ParagraphCount = 1) and (Doc.Paragraphs[0].Count = 0) then
    Result := Doc.Paragraphs[0]
  else
    Result := Doc.AppendParagraph;
  if AText <> '' then
    Doc.AppendText(Result, AText);
end;

procedure TPleadingTests.CodeLabels;
var
  E: TInlineElement;
begin
  E := TPleadingElement.Create(28, 24);
  AssertU('on', 'PLEADING:28 LINES, 24pt', E.CodeLabel);
  AssertTrue('is on', TPleadingElement(E).IsOn);
  E.Free;
  E := TPleadingElement.Create(0, 24);
  AssertU('off', 'PLEADING:OFF', E.CodeLabel);
  AssertFalse('is off', TPleadingElement(E).IsOn);
  E.Free;
  E := TPleadingElement.Create(5000, -3);
  AssertEquals('lines capped', PleadingMaxLines, TPleadingElement(E).Lines);
  AssertEquals('spacing defaulted', PleadingDefaultSpacing, TPleadingElement(E).Spacing, 1e-9);
  E.Free;
end;

procedure TPleadingTests.RoundTripsThroughTheFileFormat;
var
  S: TMemoryStream;
  B: TDocument;
begin
  Doc.AppendElement(Para('on'), TPleadingElement.Create(26, 25.5));
  Doc.AppendElement(Para('off'), TPleadingElement.Create(0, 24));
  S := TMemoryStream.Create;
  B := TDocument.Create;
  try
    SaveDocumentXml(Doc, S);
    AssertTrue('stored', Pos('<pleading lines="26" spacing="25.5"/>', StreamText(S)) > 0);
    S.Position := 0;
    LoadDocumentXml(B, S);
    AssertTrue('same document', ContentsEqual(Doc, B));
    AssertU('reveal', RevealCodesText(Doc), RevealCodesText(B));
  finally
    B.Free;
    S.Free;
  end;
end;

procedure TPleadingTests.BadCodesAreRejected;

  procedure ExpectBad(const AInner: UnicodeString);
  var
    D: TDocument;
    S: TStringStream;
    Raised: Boolean;
  begin
    Raised := False;
    D := TDocument.Create;
    S := TStringStream.Create(UTF8Encode('<document format="1"><paragraph>' + AInner +
      '</paragraph></document>'));
    try
      try
        LoadDocumentXml(D, S);
      except
        on EDocumentFormatError do Raised := True;
      end;
    finally
      S.Free;
      D.Free;
    end;
    AssertTrue(string('rejected: ' + AInner), Raised);
  end;

begin
  ExpectBad('<pleading lines="-1" spacing="24"/>');
  ExpectBad('<pleading lines="201" spacing="24"/>');
  ExpectBad('<pleading lines="28" spacing="0"/>');
  ExpectBad('<pleading lines="many" spacing="24"/>');
  ExpectBad('<pleading lines="28"/>');
end;

procedure TPleadingTests.NumbersDownTheLeftMargin;
var
  D: TPageDecor;
begin
  Doc.AppendElement(Para('text'), TPleadingElement.Create(10, 24));
  Make;
  D := L.PageDecor(0);
  AssertEquals('ten numbers', 10, Length(D.PleadNums));
  AssertU('first', '1', D.PleadNums[0].Text);
  AssertU('last', '10', D.PleadNums[9].Text);
  AssertEquals('first baseline: a 24-point line''s', 24 - 2.4, D.PleadNums[0].Baseline, 1e-9);
  AssertEquals('then 24 points apart', 240 - 2.4, D.PleadNums[9].Baseline, 1e-9);
  { Right-aligned, 6 points left of the 3-point double line, whose middle
    is 9 points left of the text. }
  AssertEquals('one digit', -9 - 1.5 - 6 - 10, D.PleadNums[0].X, 1e-9);
  AssertEquals('two digits', -9 - 1.5 - 6 - 20, D.PleadNums[9].X, 1e-9);
end;

procedure TPleadingTests.NumbersStopAtTheFootOfTheTextArea;
begin
  Doc.AppendElement(Para('text'), TPleadingElement.Create(28, 24));
  Make;
  { 648 points hold 27 lines of 24. }
  AssertEquals('27 fit', 27, Length(L.PageDecor(0).PleadNums));
end;

procedure TPleadingTests.LinesRunTheHeightOfThePage;
var
  R: TRuleArray;
begin
  Doc.AppendElement(Para('text'), TPleadingElement.Create(28, 24));
  Make;
  R := SeparatorRules(L.PageDecor(0), 0);
  AssertEquals('two lines', 2, Length(R));
  AssertTrue('left: double', R[0].Style = lnDouble);
  AssertEquals('left of the text', -9.0, R[0].X1, 1e-9);
  AssertEquals('vertical', R[0].X1, R[0].X2, 1e-9);
  AssertEquals('from the top edge', -72.0, R[0].Y1, 1e-9);
  AssertEquals('to the bottom edge', 648.0 + 72, R[0].Y2, 1e-9);
  AssertTrue('right: single', R[1].Style = lnSingle);
  AssertEquals('right of the text', 468.0 + 9, R[1].X1, 1e-9);
end;

procedure TPleadingTests.NothingWithoutACode;
var
  D: TPageDecor;
begin
  Para('text');
  Make;
  D := L.PageDecor(0);
  AssertEquals('no numbers', 0, Length(D.PleadNums));
  AssertEquals('no lines', 0, Length(SeparatorRules(D, 0)));
end;

{ As page numbering codes: on its page when on the page's first line,
  otherwise from the next. }
procedure TPleadingTests.CodeAfterTextIsForTheNextPage;
var
  I: Integer;
begin
  Para('first');
  Doc.AppendElement(Para('second'), TPleadingElement.Create(28, 24));
  for I := 1 to 80 do
    Para('more');
  Make;
  AssertTrue('more than one page', L.PageCount > 1);
  AssertEquals('page 1: none', 0, Length(L.PageDecor(0).PleadNums));
  AssertEquals('page 2: numbered', 27, Length(L.PageDecor(1).PleadNums));
end;

procedure TPleadingTests.OffCodeEndsIt;
var
  I: Integer;
begin
  Doc.AppendElement(Para('first'), TPleadingElement.Create(28, 24));
  for I := 1 to 60 do
    Para('more');
  Doc.AppendElement(Para('off here'), TPleadingElement.Create(0, 24));
  for I := 1 to 120 do
    Para('more');
  Make;
  AssertTrue('pages enough', L.PageCount >= 4);
  AssertEquals('page 1', 27, Length(L.PageDecor(0).PleadNums));
  AssertEquals('page 2 has the off code after text: still on', 27, Length(L.PageDecor(1).PleadNums));
  AssertEquals('page 3: off', 0, Length(L.PageDecor(2).PleadNums));
  AssertEquals('page 3: no lines', 0, Length(L.PageDecor(2).PleadRules));
end;

procedure TPleadingTests.TextOnTheGridSitsOnTheNumbers;
var
  D: TPageDecor;
  I: Integer;
  Ln: TLayoutLine;
begin
  Ed := TEditor.Create(Doc);
  for I := 1 to 30 do
    Ed.TypeText('line' + #10);
  Ed.SetCaret(0, 0, False);
  Ed.InsertPleading(TPleadingElement.Create(28, 24), True, True);
  Make;
  D := L.PageDecor(0);
  for I := 0 to 26 do
  begin
    Ln := L.Paragraphs[I].Lines[0];
    AssertEquals(Format('paragraph %d on page 1', [I + 1]), 0, Ln.Page);
    AssertEquals(Format('text baseline %d on number %d', [I + 1, I + 1]),
      D.PleadNums[I].Baseline, Ln.PageY + Ln.Ascent, 1e-6);
  end;
  AssertEquals('the 28th line starts page 2', 1, L.Paragraphs[27].Lines[0].Page);
end;

procedure TPleadingTests.EditorPlacesTheCodeAndTheGrid;
begin
  Ed := TEditor.Create(Doc);
  Ed.TypeText('a' + #10 + 'b');
  Ed.SetCaret(1, 0, False);
  Ed.InsertPleading(TPleadingElement.Create(28, 24), False, True);
  AssertU('codes at the caret', 'a[PARA]' + #10 +
    '[PLEADING:28 LINES, 24pt][SPACING:B0 A0 L2][LINE HEIGHT:12pt]b[PARA]', RevealCodesText(Doc));
  Ed.Undo;
  AssertU('one undo step', 'a[PARA]' + #10 + 'b[PARA]', RevealCodesText(Doc));
  Ed.SetCaret(1, 0, False);
  Ed.InsertPleading(TPleadingElement.Create(0, 24), False, False);
  AssertU('off alone', 'a[PARA]' + #10 + '[PLEADING:OFF]b[PARA]', RevealCodesText(Doc));
end;

procedure TPleadingTests.WholeDocumentReplacesTheCodeAtTheStart;
begin
  Ed := TEditor.Create(Doc);
  Ed.TypeText('a' + #10 + 'b');
  Ed.InsertPleading(TPleadingElement.Create(28, 24), True, False);
  Ed.InsertPleading(TPleadingElement.Create(26, 24), True, False);
  AssertU('one code, replaced', '[PLEADING:26 LINES, 24pt]a[PARA]' + #10 + 'b[PARA]',
    RevealCodesText(Doc));
  Ed.InsertPleading(TPleadingElement.Create(28, 24), True, True);
  AssertU('the grid after it', '[PLEADING:28 LINES, 24pt][SPACING:B0 A0 L2][LINE HEIGHT:12pt]a[PARA]' +
    #10 + 'b[PARA]', RevealCodesText(Doc));
end;

procedure TPleadingTests.NormalizingKeepsTheCode;
begin
  Ed := TEditor.Create(Doc);
  Ed.TypeText('a');
  Ed.InsertPleading(TPleadingElement.Create(28, 24), True, False);
  Ed.InsertPleading(TPleadingElement.Create(28, 24), False, False);
  Ed.NormalizeDocument;
  AssertEquals('both kept', 2, CodeCount(Doc, ikPleading));
end;

initialization
  RegisterTest(TLineHeightTests);
  RegisterTest(TPleadingTests);

end.
