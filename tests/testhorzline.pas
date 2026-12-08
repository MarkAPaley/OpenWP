unit TestHorzLine;

{ Insert > Horizontal line: the code, where the editor puts it, the line the
  layout draws for it, saving and loading, Remove redundant codes keeping
  it, and Word and OpenDocument writing it as a bottom border and reading
  that back as the code. }

{$I defines.inc}

interface

uses
  SysUtils, Classes, fpcunit, testregistry, DocumentTokens, DocumentModel,
  Formatting, Editor, Layout, Serialization, DocPackage, DocxExport, DocxFormat,
  OdfFormat, TestLayout, TestHelpers;

type
  THorzLineTests = class(TTestCase)
  private
    Doc: TDocument;
    Ed: TEditor;
    M: TFixedMeasurer;
    function LineCount(D: TDocument): Integer;
    function Layout: TDocumentLayout;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure InsertInAnEmptyParagraph;
    procedure InsertAfterText;
    procedure UndoTakesItOut;
    procedure AloneItRunsThroughTheMiddle;
    procedure UnderTextItTakesRoomBelow;
    procedure ItKeepsToTheIndents;
    procedure SavesAndLoads;
    procedure RemoveRedundantCodesKeepsIt;
    procedure WordBorderBothWays;
    procedure OdtBorderBothWays;
    procedure OptionsSaveAndLoad;
    procedure OptionsLabel;
    procedure CentredLeftRightAndSet;
    procedure SetSpacingSizesTheLine;
    procedure StylesDrawTheirStrokes;
    procedure StylesThroughWordAndOdt;
  end;

implementation

procedure THorzLineTests.SetUp;
begin
  Doc := TDocument.Create;
  Ed := TEditor.Create(Doc);
  M := TFixedMeasurer.Create;
end;

procedure THorzLineTests.TearDown;
begin
  M.Free;
  Ed.Free;
  Doc.Free;
end;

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

function THorzLineTests.LineCount(D: TDocument): Integer;
var
  P, I: Integer;
begin
  Result := 0;
  for P := 0 to D.ParagraphCount - 1 do
    for I := 0 to D.Paragraphs[P].Count - 1 do
      if D.Paragraphs[P][I].Kind = ikHorzLine then
        Inc(Result);
end;

{ The document laid out 300 units wide, without pages; the caller frees it. }
function THorzLineTests.Layout: TDocumentLayout;
begin
  Result := TDocumentLayout.Create(Doc, M, 300, 0);
  Result.Build;
end;

procedure THorzLineTests.InsertInAnEmptyParagraph;
begin
  Ed.InsertHorizontalLine(DefaultLineOptions);
  AssertEquals('a paragraph below it', 2, Doc.ParagraphCount);
  AssertEquals('the code', 1, Doc.Paragraphs[0].Count);
  AssertTrue(Doc.Paragraphs[0][0].Kind = ikHorzLine);
  AssertU('labelled', 'HORIZONTAL LINE', Doc.Paragraphs[0][0].CodeLabel);
  AssertEquals('the caret goes on below', 1, Ed.Caret.Paragraph);
  AssertInvariants('after inserting', Doc);
end;

procedure THorzLineTests.InsertAfterText;
begin
  Ed.TypeText('Heading');
  Ed.InsertHorizontalLine(DefaultLineOptions);
  AssertEquals(2, Doc.ParagraphCount);
  AssertU('Heading', Doc.Paragraphs[0].PlainText);
  AssertTrue('the code after the text', Doc.Paragraphs[0][1].Kind = ikHorzLine);
  Ed.TypeText('Body');
  AssertU('Body', Doc.Paragraphs[1].PlainText);
end;

procedure THorzLineTests.UndoTakesItOut;
begin
  Ed.TypeText('Text');
  Ed.InsertHorizontalLine(DefaultLineOptions);
  Ed.Undo;
  AssertEquals('one paragraph again', 1, Doc.ParagraphCount);
  AssertEquals('no line', 0, LineCount(Doc));
end;

procedure THorzLineTests.AloneItRunsThroughTheMiddle;
var
  L: TDocumentLayout;
  R: TRuleArray;
  Ln: TLayoutLine;
begin
  Ed.InsertHorizontalLine(DefaultLineOptions);
  L := Layout;
  try
    R := L.PageRules(0);
    AssertEquals('one line drawn', 1, Length(R));
    Ln := L.Paragraphs[0].Lines[0];
    AssertEquals('level', R[0].Y1, R[0].Y2, 1e-9);
    AssertEquals('through the middle', Ln.PageY + Ln.Height / 2, R[0].Y1, 1e-6);
    AssertEquals('from the left margin', 0, R[0].X1, 1e-6);
    AssertEquals('to the right margin', 300, R[0].X2, 1e-6);
  finally
    L.Free;
  end;
end;

procedure THorzLineTests.UnderTextItTakesRoomBelow;
var
  L: TDocumentLayout;
  R: TRuleArray;
  Plain, Ruled: Double;
  Ln: TLayoutLine;
begin
  Ed.TypeText('Heading');
  L := Layout;
  try
    Plain := L.Paragraphs[0].Lines[0].Height;
  finally
    L.Free;
  end;
  Ed.InsertHorizontalLine(DefaultLineOptions);
  L := Layout;
  try
    Ln := L.Paragraphs[0].Lines[0];
    Ruled := Ln.Height;
    AssertEquals('half a line more', Plain * 1.5, Ruled, 1e-6);
    R := L.PageRules(0);
    AssertEquals(1, Length(R));
    AssertTrue('below the text', R[0].Y1 > Ln.PageY + Plain);
    AssertTrue('above the next line', R[0].Y1 < Ln.PageY + Ruled);
  finally
    L.Free;
  end;
end;

procedure THorzLineTests.ItKeepsToTheIndents;
var
  L: TDocumentLayout;
  R: TRuleArray;
  P: TParagraph;
begin
  P := Doc.Paragraphs[0];
  Doc.AppendElement(P, TIndentElement.Create(36, 72, 0));
  Doc.AppendElement(P, THorzLineElement.Create);
  L := Layout;
  try
    R := L.PageRules(0);
    AssertEquals(1, Length(R));
    AssertEquals('from the left indent', 36 * L.UnitsPerPoint, R[0].X1, 1e-6);
    AssertEquals('to the right indent', 300 - 72 * L.UnitsPerPoint, R[0].X2, 1e-6);
  finally
    L.Free;
  end;
end;

procedure THorzLineTests.SavesAndLoads;
var
  S: TMemoryStream;
  B: TDocument;
begin
  Ed.TypeText('Above');
  Ed.InsertHorizontalLine(DefaultLineOptions);
  S := TMemoryStream.Create;
  B := TDocument.Create;
  try
    SaveDocumentXml(Doc, S);
    S.Position := 0;
    LoadDocumentXml(B, S);
    AssertTrue('same document', ContentsEqual(Doc, B));
    AssertEquals('the line kept', 1, LineCount(B));
  finally
    B.Free;
    S.Free;
  end;
end;

procedure THorzLineTests.RemoveRedundantCodesKeepsIt;
begin
  Ed.InsertHorizontalLine(DefaultLineOptions);
  Ed.InsertHorizontalLine(DefaultLineOptions);
  Ed.NormalizeDocument;
  AssertEquals('both lines kept', 2, LineCount(Doc));
end;

procedure THorzLineTests.WordBorderBothWays;
var
  Parts: TPackageParts;
  B: TDocument;
begin
  Ed.TypeText('Above');
  Ed.InsertHorizontalLine(DefaultLineOptions);
  Ed.TypeText('Below');
  Parts := TPackageParts.Create;
  B := TDocument.Create;
  try
    BuildDocxParts(Doc, Parts);
    AssertTrue('a bottom border',
      Pos('<w:pBdr><w:bottom w:val="single"', PartText(Parts, 'word/document.xml')) > 0);
    LoadDocumentFromDocxParts(B, Parts);
    AssertEquals('read back as one line', 1, LineCount(B));
    AssertU('Above', B.Paragraphs[0].PlainText);
    AssertTrue('under the right paragraph',
      B.Paragraphs[0][B.Paragraphs[0].Count - 1].Kind = ikHorzLine);
  finally
    B.Free;
    Parts.Free;
  end;
end;

procedure THorzLineTests.OdtBorderBothWays;
var
  Parts: TPackageParts;
  B: TDocument;
begin
  Ed.TypeText('Above');
  Ed.InsertHorizontalLine(DefaultLineOptions);
  Ed.TypeText('Below');
  Parts := TPackageParts.Create;
  B := TDocument.Create;
  try
    BuildOdtParts(Doc, Parts);
    AssertTrue('a bottom border',
      Pos('fo:border-bottom="0.9pt solid #000000"', PartText(Parts, 'content.xml')) > 0);
    LoadDocumentFromOdtParts(B, Parts);
    AssertEquals('read back as one line', 1, LineCount(B));
    AssertU('Above', B.Paragraphs[0].PlainText);
    AssertTrue('under the right paragraph',
      B.Paragraphs[0][B.Paragraphs[0].Count - 1].Kind = ikHorzLine);
  finally
    B.Free;
    Parts.Free;
  end;
end;

function Opt(AAlign: TLineAlign; ALength: Double; AStyle: TLineStyle): THorzLineOptions;
begin
  Result := DefaultLineOptions;
  Result.Align := AAlign;
  Result.Length := ALength;
  Result.Style := AStyle;
end;

procedure THorzLineTests.OptionsSaveAndLoad;
var
  O: THorzLineOptions;
  S: TMemoryStream;
  B: TDocument;
begin
  O := Opt(laSet, 144, lnThickThin);
  O.Position := 108;
  O.Thickness := 4;
  O.SpaceAbove := 6;
  O.SpaceBelow := 0;
  Ed.InsertHorizontalLine(O);
  S := TMemoryStream.Create;
  B := TDocument.Create;
  try
    SaveDocumentXml(Doc, S);
    S.Position := 0;
    LoadDocumentXml(B, S);
    AssertTrue('same document', ContentsEqual(Doc, B));
    AssertTrue('every option kept',
      LineOptionsEqual(O, THorzLineElement(B.Paragraphs[0][0]).Options));
  finally
    B.Free;
    S.Free;
  end;
end;

procedure THorzLineTests.OptionsLabel;
var
  O: THorzLineOptions;
begin
  O := Opt(laCenter, 216, lnDouble);
  O.SpaceAbove := 6;
  AssertU('HORIZONTAL LINE: CENTRED, 216pt LONG, DOUBLE, ABOVE 6pt',
    THorzLineElement.Create(O).CodeLabel);
end;

procedure THorzLineTests.CentredLeftRightAndSet;
var
  L: TDocumentLayout;
  R: TRuleArray;
  U: Double;

  procedure Check(const AWhat: string; const O: THorzLineOptions; AX1, AX2: Double);
  begin
    Doc.ClearContent;
    Ed.ResetState;
    Ed.InsertHorizontalLine(O);
    L := Layout;
    try
      U := L.UnitsPerPoint;
      R := L.PageRules(0);
      AssertEquals(AWhat + ': one line', 1, Length(R));
      AssertEquals(AWhat + ': left end', AX1 * U, R[0].X1, 1e-6);
      AssertEquals(AWhat + ': right end', AX2 * U, R[0].X2, 1e-6);
    finally
      L.Free;
    end;
  end;

var
  W, ML: Double;
  O: THorzLineOptions;
begin
  L := Layout;
  try
    W := 300 / L.UnitsPerPoint;          { the text width in points }
  finally
    L.Free;
  end;
  ML := Doc.Defaults.PageSetup.MarginLeft;
  Check('left', Opt(laLeft, 50, lnSingle), 0, 50);
  Check('right', Opt(laRight, 50, lnSingle), W - 50, W);
  Check('centred', Opt(laCenter, 50, lnSingle), (W - 50) / 2, (W + 50) / 2);
  Check('too long: the whole width', Opt(laCenter, 5000, lnSingle), 0, W);
  O := Opt(laSet, 40, lnSingle);
  O.Position := ML + 20;
  Check('set from the page edge', O, 20, 60);
end;

procedure THorzLineTests.SetSpacingSizesTheLine;
var
  L: TDocumentLayout;
  O: THorzLineOptions;
  Ln: TLayoutLine;
  U: Double;
begin
  O := DefaultLineOptions;
  O.Thickness := 2;
  O.SpaceAbove := 3;
  O.SpaceBelow := 5;
  Ed.InsertHorizontalLine(O);
  L := Layout;
  try
    U := L.UnitsPerPoint;
    Ln := L.Paragraphs[0].Lines[0];
    AssertEquals('only the line and its spacing', 10 * U, Ln.Height, 1e-6);
    AssertEquals('its middle below the space above', 4 * U, Ln.RuleY, 1e-6);
    AssertEquals('as thick as set', 2 * U, L.PageRules(0)[0].Width, 1e-6);
  finally
    L.Free;
  end;
end;

procedure THorzLineTests.StylesDrawTheirStrokes;
var
  R: TRule;
begin
  R := Default(TRule);
  R.Width := 10;
  R.Style := lnSingle;
  AssertEquals('single', 1, Length(RuleStrokes(R)));
  R.Style := lnDouble;
  AssertEquals('double', 2, Length(RuleStrokes(R)));
  AssertTrue('double: the same thickness each',
    Abs(RuleStrokes(R)[0].Width - RuleStrokes(R)[1].Width) < 1e-9);
  R.Style := lnThickThin;
  AssertTrue('thick above thin', (RuleStrokes(R)[0].DY < RuleStrokes(R)[1].DY) and
    (RuleStrokes(R)[0].Width > RuleStrokes(R)[1].Width));
  R.Style := lnThinThick;
  AssertTrue('thin above thick', RuleStrokes(R)[0].Width < RuleStrokes(R)[1].Width);
  R.Style := lnDashed;
  AssertTrue('dashed', RuleStrokes(R)[0].Dash = rdDash);
  R.Style := lnDotted;
  AssertTrue('dotted', RuleStrokes(R)[0].Dash = rdDot);
end;

procedure THorzLineTests.StylesThroughWordAndOdt;
const
  Styles: array[0..6] of TLineStyle = (lnSingle, lnDouble, lnDashed, lnDotted, lnThick,
    lnThickThin, lnThinThick);
var
  St: TLineStyle;
  I: Integer;
  Parts: TPackageParts;
  B: TDocument;
  Odt: Boolean;
  E: TInlineElement;
begin
  for I := 0 to High(Styles) do
    for Odt := False to True do
    begin
      St := Styles[I];
      Doc.ClearContent;
      Ed.ResetState;
      Ed.InsertHorizontalLine(Opt(laFull, 0, St));
      Parts := TPackageParts.Create;
      B := TDocument.Create;
      try
        if Odt then
        begin
          BuildOdtParts(Doc, Parts);
          LoadDocumentFromOdtParts(B, Parts);
        end
        else
        begin
          BuildDocxParts(Doc, Parts);
          LoadDocumentFromDocxParts(B, Parts);
        end;
        E := B.Paragraphs[0][B.Paragraphs[0].Count - 1];
        AssertTrue(Format('style %d (odt %s): a line', [Ord(St), BoolToStr(Odt, True)]),
          E.Kind = ikHorzLine);
        AssertEquals(Format('style %d (odt %s) back', [Ord(St), BoolToStr(Odt, True)]),
          Ord(St), Ord(THorzLineElement(E).Options.Style));
        AssertEquals(Format('style %d (odt %s): its own thickness', [Ord(St), BoolToStr(Odt, True)]),
          0, THorzLineElement(E).Options.Thickness, 1e-9);
      finally
        B.Free;
        Parts.Free;
      end;
    end;
end;

initialization
  RegisterTest(THorzLineTests);
end.
