unit TestDocxExport;

{ Tests for Word (.docx) export.  The exported parts are read back with our
  own .docx importer (the layout must come out the same) and checked
  directly where the importer does not look, such as pictures. }

{$I defines.inc}

interface

uses
  SysUtils, Classes, fpcunit, testregistry, DOM, XMLRead, DocumentTokens, Formatting,
  DocumentModel, DocPackage, Layout, DocxFormat, DocxExport, WpImage, PostNet,
  TestLayout, TestHelpers;

type
  TDocxExportTests = class(TTestCase)
  private
    function Rich: TDocument;
    function Through(ADoc: TDocument): TDocument;
    function PartText(Parts: TPackageParts; const AName: string): string;
    function CountOf(const AHay, ANeedle: string): Integer;
  published
    procedure LayoutIsIdenticalAfterARoundTrip;
    procedure EveryPartIsWellFormedXml;
    procedure TitleAndDefaultsSurvive;
    procedure SpacesAndTabsSurvive;
    procedure PageBreaksAtTheStartMiddleAndEnd;
    procedure SectionPropertiesEndEachSection;
    procedure ColumnsSurviveARoundTrip;
    procedure SizesAreRoundedToTheHalfPoint;
    procedure RightToLeftTabsAreFromTheStartMargin;
    procedure PicturesAreStoredOnceAndDrawn;
    procedure PicturesSurviveARoundTrip;
    procedure SavedFileOpensAgain;
    procedure HeadersFootersAndNotesSurviveARoundTrip;
    procedure OddEvenHeadersAndARestartSurvive;
  end;

implementation

const
  Obj = UnicodeString(WideChar(ObjectCharacter));

function TDocxExportTests.Rich: TDocument;
var
  D: TDocument;
  P: TParagraph;
  Defs: TDocumentDefaults;
  Land: TPageSetup;
begin
  D := TDocument.Create;
  Defs := D.Defaults;
  Defs.SpaceAfter := 6;
  D.Defaults := Defs;
  D.Title := 'Rich & <test>';
  P := D.Paragraphs[0];
  D.AppendElement(P, TFontSizeElement.Create(RelativeSize(150)));
  D.AppendElement(P, TToggleElement.Create(tgBold, True));
  D.AppendText(P, 'Heading');
  D.AppendElement(P, TToggleElement.Create(tgBold, False));
  D.AppendElement(P, TFontSizeElement.Create(RelativeSize(100)));
  P := D.AppendParagraph;
  D.AppendElement(P, TAlignmentElement.Create(paJustify));
  D.AppendElement(P, TIndentElement.Create(36, 18, -12));
  D.AppendElement(P, TSpacingElement.Create(3, 9, 1.5));
  D.AppendText(P, 'Some ordinary text, ');
  D.AppendElement(P, TToggleElement.Create(tgItalic, True));
  D.AppendElement(P, TToggleElement.Create(tgUnderline, True));
  D.AppendText(P, 'italic underlined');
  D.AppendElement(P, TToggleElement.Create(tgItalic, False));
  D.AppendElement(P, TToggleElement.Create(tgUnderline, False));
  D.AppendElement(P, TFontFamilyElement.Create('Arial'));
  D.AppendElement(P, TFontSizeElement.Create(AbsoluteSize(9)));
  D.AppendText(P, ' and small Arial.');
  P := D.AppendParagraph;
  D.AppendElement(P, TDirectionElement.Create(tdRTL));
  D.AppendElement(P, TLanguageElement.Create('he-IL'));
  D.AppendElement(P, TAlignmentElement.Create(paStart));
  D.AppendElement(P, TIndentElement.Create(0, 0, 0));
  D.AppendElement(P, TSpacingElement.Create(0, 6, 1));
  D.AppendElement(P, TFontFamilyElement.Create('Times New Roman'));
  D.AppendElement(P, TFontSizeElement.Create(RelativeSize(100)));
  D.AppendText(P, HebrewHello + ' ' + HebrewHello);
  P := D.AppendParagraph;
  D.AppendElement(P, TAlignmentElement.Create(paLeft));
  D.AppendElement(P, TIndentElement.Create(100, 20, 30));
  D.AppendText(P, HebrewHello + ' at the left, indented more on the left than on the right, ' +
    HebrewHello + ' and long enough to wrap onto a second line, ' + HebrewHello + ' ' + HebrewHello);
  P := D.AppendParagraph;
  D.AppendElement(P, TDirectionElement.Create(tdLTR));
  D.AppendElement(P, TLanguageElement.Create('en-US'));
  D.AppendElement(P, TAlignmentElement.Create(paRight));
  D.AppendElement(P, TTabSetElement.Create(TabSetOf('100C 200R. 300D every 40')));
  D.AppendText(P, 'a' + #9 + 'b' + #9 + 'c' + #9 + '1.5' + #9 + 'x');
  P := D.AppendParagraph;
  D.AppendElement(P, TAlignmentElement.Create(paCenter));
  D.AppendElement(P, TTabSetElement.Create(TabSetOf('every 25')));
  D.AppendText(P, 'p' + #9 + 'q' + #9 + 'r');
  P := D.AppendParagraph;
  D.AppendElement(P, TAlignmentElement.Create(paStart));
  D.AppendElement(P, TTabSetElement.Create(EmptyTabSet));
  D.AppendElement(P, TPageBreakElement.Create);
  D.AppendText(P, 'After a break');
  P := D.AppendParagraph;
  Land := LetterPage;
  Land.Width := 792;
  Land.Height := 612;
  Land.MarginLeft := 36;
  D.AppendElement(P, TPageSetupElement.Create(Land));
  D.AppendText(P, 'Landscape section');
  P := D.AppendParagraph;
  D.AppendText(P, '');
  P := D.AppendParagraph;
  D.AppendElement(P, TPageSetupElement.Create(LetterPage));
  D.AppendText(P, 'Last, with trailing space ');
  Result := D;
end;

function TDocxExportTests.Through(ADoc: TDocument): TDocument;
var
  Parts: TPackageParts;
begin
  Parts := TPackageParts.Create;
  try
    BuildDocxParts(ADoc, Parts);
    Result := TDocument.Create;
    try
      LoadDocumentFromDocxParts(Result, Parts);
    except
      Result.Free;
      raise;
    end;
  finally
    Parts.Free;
  end;
end;

function TDocxExportTests.PartText(Parts: TPackageParts; const AName: string): string;
var
  M: TMemoryStream;
begin
  M := Parts.OpenPart(AName);
  try
    Result := '';
    SetLength(Result, M.Size);
    if M.Size > 0 then
      M.ReadBuffer(Result[1], M.Size);
  finally
    M.Free;
  end;
end;

function TDocxExportTests.CountOf(const AHay, ANeedle: string): Integer;
var
  At: Integer;
begin
  Result := 0;
  At := Pos(ANeedle, AHay);
  while At > 0 do
  begin
    Inc(Result);
    At := Pos(ANeedle, AHay, At + 1);
  end;
end;

procedure TDocxExportTests.LayoutIsIdenticalAfterARoundTrip;
var
  A, B: TDocument;
  M: TFixedMeasurer;
  LA, LB: TDocumentLayout;
  PI, LI, FI: Integer;
  La1, Lb1: TLayoutLine;
  Where: string;
begin
  A := Rich;
  B := Through(A);
  M := TFixedMeasurer.Create;
  LA := TDocumentLayout.Create(A, M, 0, 0);
  LB := TDocumentLayout.Create(B, M, 0, 0);
  try
    LA.UsePageSetup := True;
    LB.UsePageSetup := True;
    LA.Build;
    LB.Build;
    AssertEquals('paragraphs', A.ParagraphCount, B.ParagraphCount);
    AssertEquals('pages', LA.PageCount, LB.PageCount);
    AssertEquals('same total height', LA.TotalHeight, LB.TotalHeight, 1e-6);
    for PI := 0 to A.ParagraphCount - 1 do
    begin
      AssertEquals('lines of paragraph ' + IntToStr(PI), Length(LA.Paragraphs[PI].Lines),
        Length(LB.Paragraphs[PI].Lines));
      AssertEquals('top of paragraph ' + IntToStr(PI), LA.Paragraphs[PI].Top, LB.Paragraphs[PI].Top, 1e-6);
      for LI := 0 to High(LA.Paragraphs[PI].Lines) do
      begin
        La1 := LA.Paragraphs[PI].Lines[LI];
        Lb1 := LB.Paragraphs[PI].Lines[LI];
        AssertEquals('page', La1.Page, Lb1.Page);
        AssertEquals('y', La1.PageY, Lb1.PageY, 1e-6);
        AssertEquals('columns', La1.StartCol * 1000 + La1.EndCol, Lb1.StartCol * 1000 + Lb1.EndCol);
        AssertEquals('fragments', Length(La1.Fragments), Length(Lb1.Fragments));
        for FI := 0 to High(La1.Fragments) do
        begin
          Where := 'paragraph ' + IntToStr(PI) + ' line ' + IntToStr(LI) + ' fragment ' + IntToStr(FI);
          AssertU(Where + ' text', La1.Fragments[FI].Text, Lb1.Fragments[FI].Text);
          AssertEquals(Where + ' x', La1.Fragments[FI].X, Lb1.Fragments[FI].X, 1e-6);
          AssertEquals(Where + ' width', La1.Fragments[FI].Width, Lb1.Fragments[FI].Width, 1e-6);
          AssertEquals(Where + ' size', La1.Fragments[FI].Font.Size, Lb1.Fragments[FI].Font.Size, 1e-6);
          AssertU(Where + ' family', La1.Fragments[FI].Font.Family, Lb1.Fragments[FI].Font.Family);
          AssertTrue(Where + ' style', (La1.Fragments[FI].Font.Bold = Lb1.Fragments[FI].Font.Bold) and
            (La1.Fragments[FI].Font.Italic = Lb1.Fragments[FI].Font.Italic) and
            (La1.Fragments[FI].Font.Underline = Lb1.Fragments[FI].Font.Underline));
          AssertTrue(Where + ' leader', La1.Fragments[FI].Leader = Lb1.Fragments[FI].Leader);
          AssertEquals(Where + ' level', La1.Fragments[FI].Level, Lb1.Fragments[FI].Level);
        end;
      end;
    end;
  finally
    LB.Free;
    LA.Free;
    M.Free;
    B.Free;
    A.Free;
  end;
end;

procedure TDocxExportTests.EveryPartIsWellFormedXml;
var
  A: TDocument;
  Parts: TPackageParts;
  I: Integer;
  M: TMemoryStream;
  X: TXMLDocument;
  W, H: Integer;
begin
  A := Rich;
  Parts := TPackageParts.Create;
  try
    A.AppendText(A.Paragraphs[0], ' "quote" <b> & ' + UnicodeString(WideChar($D83D)) +
      UnicodeString(WideChar($DE00)));
    A.AppendElement(A.Paragraphs[1], TImageElement.Create(CreateImage(RenderPostNet('12345', W, H)), 0, 'p'));
    A.AppendText(A.Paragraphs[1], Obj);
    BuildDocxParts(A, Parts);
    for I := 0 to Parts.Count - 1 do
      if (ExtractFileExt(Parts.Names[I]) = '.xml') or (ExtractFileExt(Parts.Names[I]) = '.rels') then
      begin
        M := Parts.OpenPart(Parts.Names[I]);
        try
          try
            ReadXMLFile(X, M);
            X.Free;
          except
            on E: Exception do
              Fail(Parts.Names[I] + ': ' + E.Message);
          end;
        finally
          M.Free;
        end;
      end;
    AssertTrue('content types', Parts.Has('[Content_Types].xml'));
    AssertTrue('package relationships', Parts.Has('_rels/.rels'));
    AssertTrue('document relationships', Parts.Has('word/_rels/document.xml.rels'));
  finally
    Parts.Free;
    A.Free;
  end;
end;

procedure TDocxExportTests.TitleAndDefaultsSurvive;
var
  A, B: TDocument;
begin
  A := Rich;
  B := Through(A);
  try
    AssertU('title with markup characters', 'Rich & <test>', B.Title);
    AssertEquals('base size', A.Defaults.BaseFontSize, B.Defaults.BaseFontSize, 1e-6);
    AssertU('font', A.Defaults.FontFamily, B.Defaults.FontFamily);
    AssertU('language', A.Defaults.Language, B.Defaults.Language);
    AssertEquals('tab interval', A.Defaults.DefaultTabInterval, B.Defaults.DefaultTabInterval, 1e-6);
  finally
    B.Free;
    A.Free;
  end;
end;

procedure TDocxExportTests.SpacesAndTabsSurvive;
var
  A, B: TDocument;
  Txt: UnicodeString;
begin
  A := TDocument.Create;
  Txt := '  lead  double' + #9 + ' after tab   end   ';
  A.AppendText(A.Paragraphs[0], Txt);
  B := Through(A);
  try
    AssertU('exact text', Txt, B.Paragraphs[0].PlainText);
  finally
    B.Free;
    A.Free;
  end;
end;

{ A break with nothing before it in its paragraph is "page break before";
  one in the middle is a break in the paragraph (which Word and our importer
  show as a new paragraph); one with nothing after it moves to the next
  paragraph. }
procedure TDocxExportTests.PageBreaksAtTheStartMiddleAndEnd;
var
  A, B: TDocument;
  P: TParagraph;
  Parts: TPackageParts;
  X: string;
begin
  A := TDocument.Create;
  Parts := TPackageParts.Create;
  try
    P := A.Paragraphs[0];
    A.AppendText(P, 'one');
    P := A.AppendParagraph;
    A.AppendElement(P, TPageBreakElement.Create);
    A.AppendText(P, 'two');
    A.AppendElement(P, TPageBreakElement.Create);
    A.AppendText(P, 'three');
    A.AppendElement(P, TPageBreakElement.Create);
    P := A.AppendParagraph;
    A.AppendText(P, 'four');
    BuildDocxParts(A, Parts);
    X := PartText(Parts, 'word/document.xml');
    AssertEquals('break before', 2, CountOf(X, '<w:pageBreakBefore/>'));
    AssertEquals('break inside', 1, CountOf(X, '<w:br w:type="page"/>'));
    B := TDocument.Create;
    try
      LoadDocumentFromDocxParts(B, Parts);
      AssertEquals('paragraphs', 4, B.ParagraphCount);
      AssertU('one', 'one', B.Paragraphs[0].PlainText);
      AssertU('two', 'two', B.Paragraphs[1].PlainText);
      AssertU('three', 'three', B.Paragraphs[2].PlainText);
      AssertU('four', 'four', B.Paragraphs[3].PlainText);
      AssertTrue('break before two', B.Paragraphs[1][0].Kind = ikPageBreak);
      AssertTrue('break before three', B.Paragraphs[2][0].Kind = ikPageBreak);
      AssertTrue('break before four', B.Paragraphs[3][0].Kind = ikPageBreak);
    finally
      B.Free;
    end;
  finally
    Parts.Free;
    A.Free;
  end;
end;

{ Columns become continuous Word sections; columns ended by a continuous
  break are balanced, as Word evens them out. }
procedure TDocxExportTests.ColumnsSurviveARoundTrip;
var
  A, B: TDocument;
  P: TParagraph;
  Parts: TPackageParts;
  X: string;
  I, Found: Integer;
  St: TFormattingState;
begin
  A := TDocument.Create;
  Parts := TPackageParts.Create;
  try
    A.AppendText(A.Paragraphs[0], 'title');
    P := A.AppendParagraph;
    A.AppendElement(P, TColumnsElement.Create(MakeColumnDef(3, 18, True)));
    A.AppendText(P, 'left');
    A.AppendElement(P, TColumnBreakElement.Create);
    A.AppendText(P, 'middle');
    P := A.AppendParagraph;
    A.AppendElement(P, TColumnsElement.Create(NoColumns));
    A.AppendText(P, 'after');
    BuildDocxParts(A, Parts);
    X := PartText(Parts, 'word/document.xml');
    AssertEquals('three sections', 3, CountOf(X, '<w:sectPr>'));
    AssertEquals('columns', 1, CountOf(X, '<w:cols w:num="3" w:space="360"/>'));
    AssertEquals('continuous', 2, CountOf(X, '<w:type w:val="continuous"/>'));
    AssertEquals('column break', 1, CountOf(X, '<w:br w:type="column"/>'));
    B := TDocument.Create;
    try
      LoadDocumentFromDocxParts(B, Parts);
      Found := 0;
      for I := 0 to B.ParagraphCount - 1 do
        if B.Paragraphs[I].PlainText = 'middle' then
        begin
          Found := I;
          AssertTrue('column break first', B.Paragraphs[I][0].Kind = ikColumnBreak);
        end;
      AssertTrue('middle found', Found > 0);
      St := B.GetFormattingAt(B.SlotToPosition(Found, 1));
      AssertEquals('three columns', 3, St.Columns.Count);
      AssertEquals('gap', 18.0, St.Columns.Gap, 1e-9);
      AssertTrue('balanced', St.Columns.Balanced);
      St := B.GetFormattingAt(B.SlotToPosition(B.ParagraphCount - 1, 1));
      AssertEquals('no columns after', 1, St.Columns.Count);
      St := B.GetFormattingAt(B.SlotToPosition(0, 1));
      AssertEquals('no columns before', 1, St.Columns.Count);
    finally
      B.Free;
    end;
  finally
    Parts.Free;
    A.Free;
  end;
end;

procedure TDocxExportTests.SectionPropertiesEndEachSection;
var
  A: TDocument;
  Parts: TPackageParts;
  X: string;
  First, Second, Last: Integer;
begin
  A := Rich;
  Parts := TPackageParts.Create;
  try
    BuildDocxParts(A, Parts);
    X := PartText(Parts, 'word/document.xml');
    { portrait up to "After a break", landscape, then portrait again }
    AssertEquals('three sections', 3, CountOf(X, '<w:sectPr>'));
    First := Pos('<w:sectPr>', X);
    Second := Pos('<w:sectPr>', X, First + 1);
    Last := Pos('<w:sectPr>', X, Second + 1);
    { A section's properties are in its last paragraph's properties, which
      come before that paragraph's text. }
    AssertTrue('first ends with the paragraph before the landscape one',
      (First > Pos('1.5', X)) and (First < Pos('After a break', X)));
    AssertTrue('landscape', Pos('w:orient="landscape"', X) > Second);
    AssertTrue('second ends after the empty paragraph',
      (Second > Pos('Landscape section', X)) and (Second < Pos('Last, with', X)));
    AssertTrue('the last after the body', Last > Pos('Last, with', X));
  finally
    Parts.Free;
    A.Free;
  end;
end;

procedure TDocxExportTests.SizesAreRoundedToTheHalfPoint;
var
  A, B: TDocument;
  P: TParagraph;
  I: Integer;
  Found: Boolean;
begin
  A := TDocument.Create;
  P := A.Paragraphs[0];
  A.AppendElement(P, TFontSizeElement.Create(AbsoluteSize(10.3)));
  A.AppendText(P, 'small');
  B := Through(A);
  try
    Found := False;
    for I := 0 to B.Paragraphs[0].Count - 1 do
      if B.Paragraphs[0][I].Kind = ikFontSize then
      begin
        Found := True;
        AssertEquals('10.5 points', 10.5, TFontSizeElement(B.Paragraphs[0][I]).Size.Value, 1e-6);
      end;
    AssertTrue('a size code', Found);
  finally
    B.Free;
    A.Free;
  end;
end;

{ Word measures tab stops from the start margin of the text area, the right
  one in a right-to-left paragraph, whatever the indents, as the model does
  (checked against LibreOffice); the start indent goes in w:left. }
procedure TDocxExportTests.RightToLeftTabsAreFromTheStartMargin;
var
  A: TDocument;
  P: TParagraph;
  Parts: TPackageParts;
  X: string;
begin
  A := TDocument.Create;
  Parts := TPackageParts.Create;
  try
    P := A.Paragraphs[0];
    A.AppendElement(P, TDirectionElement.Create(tdRTL));
    A.AppendElement(P, TIndentElement.Create(72, 36, 0));
    A.AppendElement(P, TTabSetElement.Create(TabSetOf('144')));
    A.AppendText(P, HebrewHello + #9 + HebrewHello);
    BuildDocxParts(A, Parts);
    X := PartText(Parts, 'word/document.xml');
    AssertTrue('stop unchanged', Pos('<w:tab w:val="left" w:pos="2880"/>', X) > 0);
    AssertTrue('start indent in w:left', Pos('<w:ind w:left="720" w:right="1440"', X) > 0);
  finally
    Parts.Free;
    A.Free;
  end;
end;

{ Pictures go to word/media/ (identical ones once), with a relationship
  each; each object character showing one becomes a drawing, sized as the
  layout sizes it.  A page number's object character is not a picture. }
procedure TDocxExportTests.PicturesAreStoredOnceAndDrawn;
var
  A, B: TDocument;
  P: TParagraph;
  Parts: TPackageParts;
  W, H: Integer;
  X, Rels, Types: string;
begin
  A := TDocument.Create;
  Parts := TPackageParts.Create;
  B := TDocument.Create;
  try
    P := A.Paragraphs[0];
    A.AppendText(P, 'A ');
    A.AppendElement(P, TImageElement.Create(CreateImage(RenderPostNet('12345', W, H)), 72, 'a'));
    A.AppendText(P, Obj + ' B ');
    A.AppendElement(P, TImageElement.Create(CreateImage(RenderPostNet('12345', W, H)), 72, 'b'));
    A.AppendText(P, Obj + ' page ');
    A.AppendElement(P, TPageNumberElement.Create);
    A.AppendText(P, Obj);
    P := A.AppendParagraph;
    A.AppendElement(P, TImageElement.CreatePlaced(CreateImage(RenderPostNet('99999', W, H)), 0,
      'c', PagePlacement(ihRight, ivBottom)));
    A.AppendText(P, Obj + 'C');
    BuildDocxParts(A, Parts);
    AssertTrue('first picture', Parts.Has('word/media/image1.png'));
    AssertTrue('second picture', Parts.Has('word/media/image2.png'));
    AssertFalse('identical pictures stored once', Parts.Has('word/media/image3.png'));
    X := PartText(Parts, 'word/document.xml');
    Rels := PartText(Parts, 'word/_rels/document.xml.rels');
    Types := PartText(Parts, '[Content_Types].xml');
    AssertEquals('drawings', 3, CountOf(X, '<w:drawing>'));
    AssertEquals('in the line', 2, CountOf(X, '<wp:inline '));
    AssertEquals('on the page', 1, CountOf(X, '<wp:anchor '));
    AssertEquals('one inch wide', 2, CountOf(X, '<wp:extent cx="914400"'));
    AssertEquals('both share the first picture', 2, CountOf(X, 'r:embed="rId3"'));
    AssertTrue('page position', Pos('<wp:align>right</wp:align>', X) > 0);
    AssertTrue('behind the text', Pos('behindDoc="1"', X) > 0);
    AssertTrue('relationship', Pos('Id="rId4" Type="http://schemas.openxmlformats.org/' +
      'officeDocument/2006/relationships/image" Target="media/image2.png"', Rels) > 0);
    AssertTrue('content type', Pos('Extension="png" ContentType="image/png"', Types) > 0);
    LoadDocumentFromDocxParts(B, Parts);
    AssertEquals('paragraphs', 2, B.ParagraphCount);
  finally
    B.Free;
    Parts.Free;
    A.Free;
  end;
end;

{ What the export writes comes back: the picture, its width (a fitted one at
  the width it was drawn) and its placement. }
procedure TDocxExportTests.PicturesSurviveARoundTrip;
var
  A, B: TDocument;
  P: TParagraph;
  W, H: Integer;
  Img: IWpImage;
  Got: TImageElementArray;
begin
  A := TDocument.Create;
  try
    Img := CreateImage(RenderPostNet('12345', W, H));
    P := A.Paragraphs[0];
    A.AppendText(P, 'A ');
    A.AppendElement(P, TImageElement.Create(Img, 72, 'a'));
    A.AppendText(P, Obj + ' B');
    P := A.AppendParagraph;
    A.AppendElement(P, TImageElement.Create(CreateImage(RenderPostNet('99999', W, H)), 0, 'b'));
    A.AppendText(P, Obj);
    A.AppendElement(P, TImageElement.CreatePlaced(Img, 144, 'c', PagePlacement(ihRight, ivBottom)));
    A.AppendText(P, Obj + 'C');
    A.AppendElement(P, TImageElement.CreatePlaced(Img, 144, 'd', PagePlacement(ihLeft, ivMiddle)));
    A.AppendText(P, Obj);
    B := Through(A);
    try
      AssertU('text', 'A ' + Obj + ' B', B.Paragraphs[0].PlainText);
      Got := ImagesIn(B.Paragraphs[0]);
      AssertEquals('one in the first paragraph', 1, Length(Got));
      AssertTrue('same picture', SameImage(Img, Got[0].Image));
      AssertEquals('width', 72, Got[0].Width, 1e-3);
      AssertTrue('in the line', Got[0].Placement.Anchor = iaParagraph);
      Got := ImagesIn(B.Paragraphs[1]);
      AssertEquals('three in the second paragraph', 3, Length(Got));
      AssertEquals('fitted: the text width', 468, Got[0].Width, 1e-3);
      AssertTrue('on the page', PlacementEquals(Got[1].Placement, PagePlacement(ihRight, ivBottom)));
      AssertEquals('page picture width', 144, Got[1].Width, 1e-3);
      AssertTrue('left middle', PlacementEquals(Got[2].Placement, PagePlacement(ihLeft, ivMiddle)));
    finally
      B.Free;
    end;
  finally
    A.Free;
  end;
end;

procedure TDocxExportTests.SavedFileOpensAgain;
var
  A, B: TDocument;
  Path: string;
begin
  A := Rich;
  B := TDocument.Create;
  Path := TempFilePath('owp-test.docx');
  try
    SaveDocumentAsDocx(A, Path);
    LoadDocumentFromDocx(B, Path);
    AssertEquals('paragraphs', A.ParagraphCount, B.ParagraphCount);
    AssertU('text', A.Paragraphs[1].PlainText, B.Paragraphs[1].PlainText);
  finally
    DeleteFile(Path);
    B.Free;
    A.Free;
  end;
end;

function FindCode(P: TParagraph; AKind: TInlineKind; ASkip: Integer = 0): TInlineElement;
var
  I: Integer;
begin
  for I := 0 to P.Count - 1 do
    if P[I].Kind = AKind then
    begin
      if ASkip = 0 then
        Exit(P[I]);
      Dec(ASkip);
    end;
  Result := nil;
end;

{ Header and footer parts, the page numbering in one, a PAGE field in a
  footer's text, and a footnote of two paragraphs come back as the codes
  they were written from. }
procedure TDocxExportTests.HeadersFootersAndNotesSurviveARoundTrip;
var
  D, R, C: TDocument;
  P: TParagraph;
  H: THeaderFooterElement;
  N: TFootnoteElement;
  Pn: TPageNumberingElement;
begin
  D := TDocument.Create;
  try
    P := D.Paragraphs[0];
    C := NewContentDocument(D.Defaults);
    D.AppendText(C.Paragraphs[0], 'Head text');
    D.AppendElement(P, THeaderFooterElement.Create(hfHeaderA, hoEveryPage, C));
    C := NewContentDocument(D.Defaults);
    D.AppendText(C.Paragraphs[0], 'Page ');
    D.AppendElement(C.Paragraphs[0], TPageNumberElement.Create);
    D.AppendText(C.Paragraphs[0], Obj);
    D.AppendElement(P, THeaderFooterElement.Create(hfFooterA, hoEveryPage, C));
    D.AppendElement(P, TPageNumberingElement.CreateFormat(ppTopRight, psLowerRoman));
    D.AppendText(P, 'Body');
    C := NewContentDocument(D.Defaults);
    D.AppendText(C.Paragraphs[0], 'First note line');
    D.AppendText(C.AppendParagraph, 'Second');
    D.AppendElement(P, TFootnoteElement.Create(C));
    D.AppendText(P, Obj + ' after');
    C := NewContentDocument(D.Defaults);
    D.AppendText(C.Paragraphs[0], 'Late note');
    D.AppendElement(P, TFootnoteElement.Create(C, True));
    D.AppendText(P, Obj);
    D.AppendElement(P, TEndnotePlaceElement.Create(True));   { not written }
    D.FootnoteStyle := psUpperLetter;
    D.EndnoteStyle := psArabic;
    R := Through(D);
    try
      AssertTrue('footnote numbers', R.FootnoteStyle = psUpperLetter);
      AssertTrue('endnote numbers', R.EndnoteStyle = psArabic);
      AssertU('text', 'Body' + Obj + ' after' + Obj, R.Paragraphs[0].PlainText);
      N := TFootnoteElement(FindCode(R.Paragraphs[0], ikFootnote, 1));
      AssertTrue('an endnote', (N <> nil) and N.Endnote);
      AssertU('its text', 'Late note', N.Content.Paragraphs[0].PlainText);
      AssertFalse('the footnote is not', TFootnoteElement(FindCode(R.Paragraphs[0], ikFootnote)).Endnote);
      H := THeaderFooterElement(FindCode(R.Paragraphs[0], ikHeaderFooter));
      AssertTrue('header A', (H <> nil) and (H.Which = hfHeaderA) and (H.Occurrence = hoEveryPage));
      AssertU('header', 'Head text', H.Content.Paragraphs[0].PlainText);
      AssertEquals('number paragraph taken out', 1, H.Content.ParagraphCount);
      H := THeaderFooterElement(FindCode(R.Paragraphs[0], ikHeaderFooter, 1));
      AssertTrue('footer A', (H <> nil) and (H.Which = hfFooterA));
      AssertU('footer', 'Page ' + Obj, H.Content.Paragraphs[0].PlainText);
      AssertTrue('page number in the footer', FindCode(H.Content.Paragraphs[0], ikPageNumber) <> nil);
      AssertTrue('nothing else', FindCode(R.Paragraphs[0], ikHeaderFooter, 2) = nil);
      Pn := TPageNumberingElement(FindCode(R.Paragraphs[0], ikPageNumbering));
      AssertTrue('page numbering', (Pn <> nil) and (Pn.Action = pnaFormat) and
        (Pn.Position = ppTopRight) and (Pn.Style = psLowerRoman));
      AssertTrue('no restart', FindCode(R.Paragraphs[0], ikPageNumbering, 1) = nil);
      N := TFootnoteElement(FindCode(R.Paragraphs[0], ikFootnote));
      AssertTrue('footnote', N <> nil);
      AssertEquals('note paragraphs', 2, N.Content.ParagraphCount);
      AssertU('note, without the space after the mark', 'First note line',
        N.Content.Paragraphs[0].PlainText);
      AssertU('note', 'Second', N.Content.Paragraphs[1].PlainText);
      AssertInvariants('read', R);
    finally
      R.Free;
    end;
  finally
    D.Free;
  end;
end;

{ Odd and even headers with the number in the outside corner, then a page
  that restarts the numbering at 1 in capital Roman numerals in the centre:
  the second section brings only the numbering codes. }
procedure TDocxExportTests.OddEvenHeadersAndARestartSurvive;
var
  D, R, C: TDocument;
  P: TParagraph;
  H: THeaderFooterElement;
  Pn: TPageNumberingElement;
  I, Second: Integer;
begin
  D := TDocument.Create;
  try
    P := D.Paragraphs[0];
    C := NewContentDocument(D.Defaults);
    D.AppendText(C.Paragraphs[0], 'Odd head');
    D.AppendElement(P, THeaderFooterElement.Create(hfHeaderA, hoOddPages, C));
    C := NewContentDocument(D.Defaults);
    D.AppendText(C.Paragraphs[0], 'Even head');
    D.AppendElement(P, THeaderFooterElement.Create(hfHeaderB, hoEvenPages, C));
    D.AppendElement(P, TPageNumberingElement.CreateFormat(ppBottomOutside, psArabic));
    D.AppendText(P, 'Start');
    { Four pages, so that the section has odd and even pages and the
      chapter starts on page 5: odd both by number and on paper.  (After a
      restart on an even page Word, which goes by the number, and OpenWP,
      which goes by the page, disagree; the export exchanges the headers,
      and reading them back keeps Word's choice.) }
    for I := 1 to 170 do
      D.AppendText(D.AppendParagraph, 'Line ' + UnicodeString(IntToStr(I)));
    P := D.AppendParagraph;
    D.AppendElement(P, TPageBreakElement.Create);
    D.AppendElement(P, TPageNumberingElement.CreateFormat(ppBottomCenter, psUpperRoman));
    D.AppendElement(P, TPageNumberingElement.CreateRestart(1));
    D.AppendText(P, 'Chapter');
    for I := 1 to 120 do
      D.AppendText(D.AppendParagraph, 'More ' + UnicodeString(IntToStr(I)));
    R := Through(D);
    try
      P := R.Paragraphs[0];
      H := THeaderFooterElement(FindCode(P, ikHeaderFooter));
      AssertTrue('header A odd', (H <> nil) and (H.Which = hfHeaderA) and (H.Occurrence = hoOddPages));
      AssertU('odd', 'Odd head', H.Content.Paragraphs[0].PlainText);
      H := THeaderFooterElement(FindCode(P, ikHeaderFooter, 1));
      AssertTrue('header B even', (H <> nil) and (H.Which = hfHeaderB) and (H.Occurrence = hoEvenPages));
      AssertU('even', 'Even head', H.Content.Paragraphs[0].PlainText);
      Pn := TPageNumberingElement(FindCode(P, ikPageNumbering));
      AssertTrue('outside corner', (Pn <> nil) and (Pn.Position = ppBottomOutside));
      Second := -1;
      for I := 1 to R.ParagraphCount - 1 do
        if R.Paragraphs[I].PlainText = 'Chapter' then
          Second := I;
      AssertTrue('chapter found', Second > 0);
      P := R.Paragraphs[Second];
      AssertTrue('headers unchanged', FindCode(P, ikHeaderFooter) = nil);
      Pn := TPageNumberingElement(FindCode(P, ikPageNumbering));
      AssertTrue('new format', (Pn <> nil) and (Pn.Action = pnaFormat) and
        (Pn.Position = ppBottomCenter) and (Pn.Style = psUpperRoman));
      Pn := TPageNumberingElement(FindCode(P, ikPageNumbering, 1));
      AssertTrue('restart at 1', (Pn <> nil) and (Pn.Action = pnaRestart) and (Pn.Number = 1));
      AssertInvariants('read', R);
    finally
      R.Free;
    end;
  finally
    D.Free;
  end;
end;

initialization
  RegisterTest(TDocxExportTests);
end.
