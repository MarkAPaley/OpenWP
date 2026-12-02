unit TestOdf;

{ Tests for OpenDocument text export and import. }

{$I defines.inc}

interface

uses
  SysUtils, Classes, fpcunit, testregistry, DocumentTokens, Formatting,
  DocumentModel, DocPackage, Layout, OdfFormat, WpImage, PostNet, base64, TestLayout, TestHelpers,
  TextFormat, RevealCodes;

type
  TOdfRoundTripTests = class(TTestCase)
  private
    function Rich: TDocument;
    function Through(ADoc: TDocument): TDocument;
  published
    procedure LayoutIsIdenticalAfterARoundTrip;
    procedure FileStartsWithAStoredMimetype;
    procedure TitleAndDefaultsSurvive;
    procedure SpacesAndTabsSurvive;
    procedure PageBreakInTheMiddleSplitsTheParagraph;
    procedure ColumnsSurviveARoundTrip;
    procedure EmptyDocumentRoundTrips;
    procedure PicturesAreStoredOnceAndFramed;
    procedure PicturesSurviveARoundTrip;
    procedure RightToLeftIndentsAreStartAndEnd;
    procedure HeadersFootersAndNotesSurviveARoundTrip;
  end;

  TOdfImportTests = class(TTestCase)
  private
    Parts: TPackageParts;
    function Load(const AContent: string; const AStyles: string = ''): TDocument;
    function Doc(const ABody: string; const AAuto: string = ''): TDocument;
    procedure ExpectError(const AContent: string);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure WhitespaceCollapsesAndExplicitSpacesStay;
    procedure TabsAndLineBreaks;
    procedure SpanStylesNestAndInherit;
    procedure ParagraphPropertiesBecomeCodes;
    procedure TabStopsAreRelativeToTheIndent;
    procedure RtlParagraphGetsADirectionCode;
    procedure ComplexScriptPropertiesAreUsedForHebrew;
    procedure ListsBecomeListCodes;
    procedure NestedListsHeadersAndBodyText;
    procedure ListSchemesAndStartValues;
    procedure TablesFramesAndNotesAreHandled;
    procedure MasterPageChangeStartsASection;
    procedure BreakBeforeBecomesAPageBreak;
    procedure PercentSizesAndBoldWeights;
    procedure RejectsFilesThatAreNotTextDocuments;
    procedure PicturesAreImported;
    procedure RightToLeftMarginsAreStartAndEnd;
    procedure TabsFromTheMarginWhenTheDocumentSaysSo;
    procedure HeadersFootersAndNumbersFromMasterPages;
  end;

implementation

const
  Head = '<?xml version="1.0" encoding="UTF-8"?>' +
    '<office:document-content xmlns:office="urn:oasis:names:tc:opendocument:xmlns:office:1.0" ' +
    'xmlns:style="urn:oasis:names:tc:opendocument:xmlns:style:1.0" ' +
    'xmlns:text="urn:oasis:names:tc:opendocument:xmlns:text:1.0" ' +
    'xmlns:table="urn:oasis:names:tc:opendocument:xmlns:table:1.0" ' +
    'xmlns:draw="urn:oasis:names:tc:opendocument:xmlns:drawing:1.0" ' +
    'xmlns:fo="urn:oasis:names:tc:opendocument:xmlns:xsl-fo-compatible:1.0" ' +
    'xmlns:svg="urn:oasis:names:tc:opendocument:xmlns:svg-compatible:1.0" ' +
    'office:version="1.2">';

{ ---- round trips ---- }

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

function TOdfRoundTripTests.Rich: TDocument;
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
  D.AppendElement(P, TDirectionElement.Create(tdLTR));
  D.AppendElement(P, TLanguageElement.Create('en-US'));
  D.AppendElement(P, TTabSetElement.Create(TabSetOf('100C 200R. 300D every 40')));
  D.AppendText(P, 'a' + #9 + 'b' + #9 + 'c' + #9 + '1.5' + #9 + 'x');
  P := D.AppendParagraph;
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
  D.AppendText(P, 'Last, with trailing space ');
  Result := D;
end;

function TOdfRoundTripTests.Through(ADoc: TDocument): TDocument;
var
  Parts: TPackageParts;
begin
  Parts := TPackageParts.Create;
  try
    BuildOdtParts(ADoc, Parts);
    Result := TDocument.Create;
    try
      LoadDocumentFromOdtParts(Result, Parts);
    except
      Result.Free;
      raise;
    end;
  finally
    Parts.Free;
  end;
end;

{ OpenWP's headers and footers become master pages and its page numbering a
  number paragraph in one; reading them back gives the same codes. }
procedure TOdfRoundTripTests.HeadersFootersAndNotesSurviveARoundTrip;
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
    D.AppendText(C.Paragraphs[0], WideChar($FFFC));
    D.AppendElement(P, THeaderFooterElement.Create(hfFooterA, hoEveryPage, C));
    D.AppendElement(P, TPageNumberingElement.CreateFormat(ppTopRight, psLowerRoman));
    D.AppendText(P, 'Body');
    C := NewContentDocument(D.Defaults);
    D.AppendText(C.Paragraphs[0], 'First note line');
    D.AppendText(C.AppendParagraph, 'Second');
    D.AppendElement(P, TFootnoteElement.Create(C));
    D.AppendText(P, WideChar($FFFC) + ' after');
    C := NewContentDocument(D.Defaults);
    D.AppendText(C.Paragraphs[0], 'Late note');
    D.AppendElement(P, TFootnoteElement.Create(C, True));
    D.AppendText(P, WideChar($FFFC));
    D.AppendElement(P, TEndnotePlaceElement.Create(True));   { not written }
    D.FootnoteStyle := psUpperLetter;
    D.EndnoteStyle := psArabic;
    R := Through(D);
    try
      AssertTrue('footnote numbers', R.FootnoteStyle = psUpperLetter);
      AssertTrue('endnote numbers', R.EndnoteStyle = psArabic);
      AssertU('text', 'Body' + WideChar($FFFC) + ' after' + WideChar($FFFC), R.Paragraphs[0].PlainText);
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
      AssertU('footer', 'Page ' + WideChar($FFFC), H.Content.Paragraphs[0].PlainText);
      AssertTrue('page number in the footer', FindCode(H.Content.Paragraphs[0], ikPageNumber) <> nil);
      AssertTrue('nothing else', FindCode(R.Paragraphs[0], ikHeaderFooter, 2) = nil);
      Pn := TPageNumberingElement(FindCode(R.Paragraphs[0], ikPageNumbering));
      AssertTrue('page numbering', (Pn <> nil) and (Pn.Position = ppTopRight) and
        (Pn.Style = psLowerRoman));
      N := TFootnoteElement(FindCode(R.Paragraphs[0], ikFootnote));
      AssertTrue('footnote', N <> nil);
      AssertEquals('note paragraphs', 2, N.Content.ParagraphCount);
      AssertU('note', 'Second', N.Content.Paragraphs[1].PlainText);
      AssertInvariants('read', R);
    finally
      R.Free;
    end;
  finally
    D.Free;
  end;
end;

procedure TOdfRoundTripTests.LayoutIsIdenticalAfterARoundTrip;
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
    AssertTrue('same text', A.Paragraphs[3].PlainText = B.Paragraphs[3].PlainText);
  finally
    LB.Free;
    LA.Free;
    M.Free;
    B.Free;
    A.Free;
  end;
end;

procedure TOdfRoundTripTests.FileStartsWithAStoredMimetype;
type
  THeadChars = array[0..79] of Char;
var
  A: TDocument;
  Path: string;
  S: TFileStream;
  Buf: THeadChars;
  Head2: string;
begin
  A := Rich;
  Path := TempFilePath('owp-test.odt');
  try
    SaveDocumentAsOdt(A, Path);
    S := TFileStream.Create(Path, fmOpenRead);
    try
      Buf := Default(THeadChars);
      S.ReadBuffer(Buf, 80);
    finally
      S.Free;
    end;
    SetString(Head2, PChar(@Buf[0]), 80);
    AssertEquals('zip signature', 'PK', Copy(Head2, 1, 2));
    AssertEquals('first entry is mimetype', 'mimetype', Copy(Head2, 31, 8));
    AssertEquals('stored, so readable in place', OdtMimeType, Copy(Head2, 39, Length(OdtMimeType)));
  finally
    DeleteFile(Path);
    A.Free;
  end;
end;

procedure TOdfRoundTripTests.TitleAndDefaultsSurvive;
var
  A, B: TDocument;
begin
  A := Rich;
  B := Through(A);
  try
    AssertU('title with markup characters', 'Rich & <test>', B.Title);
    AssertEquals('base size', A.Defaults.BaseFontSize, B.Defaults.BaseFontSize, 1e-6);
    AssertU('font', A.Defaults.FontFamily, B.Defaults.FontFamily);
    AssertEquals('tab interval', A.Defaults.DefaultTabInterval, B.Defaults.DefaultTabInterval, 1e-6);
  finally
    B.Free;
    A.Free;
  end;
end;

procedure TOdfRoundTripTests.SpacesAndTabsSurvive;
var
  A, B: TDocument;
  P: TParagraph;
  Txt: UnicodeString;
begin
  A := TDocument.Create;
  P := A.Paragraphs[0];
  Txt := '  lead  double' + #9 + ' after tab   end   ';
  A.AppendText(P, Txt);
  B := Through(A);
  try
    AssertU('exact text', Txt, B.Paragraphs[0].PlainText);
  finally
    B.Free;
    A.Free;
  end;
end;

procedure TOdfRoundTripTests.PageBreakInTheMiddleSplitsTheParagraph;
var
  A, B: TDocument;
  P: TParagraph;
begin
  A := TDocument.Create;
  P := A.Paragraphs[0];
  A.AppendText(P, 'before');
  A.AppendElement(P, TPageBreakElement.Create);
  A.AppendText(P, 'after');
  B := Through(A);
  try
    AssertEquals('two paragraphs', 2, B.ParagraphCount);
    AssertU('first', 'before', B.Paragraphs[0].PlainText);
    AssertU('second', 'after', B.Paragraphs[1].PlainText);
    AssertTrue('break before the second', B.Paragraphs[1][0].Kind = ikPageBreak);
  finally
    B.Free;
    A.Free;
  end;
end;

{ Columns are text:sections; unbalanced ones say so; a column break is a
  break before the paragraph. }
procedure TOdfRoundTripTests.ColumnsSurviveARoundTrip;
var
  A, B: TDocument;
  P: TParagraph;
  I, Mid: Integer;
  St: TFormattingState;
begin
  A := TDocument.Create;
  A.AppendText(A.Paragraphs[0], 'title');
  P := A.AppendParagraph;
  A.AppendElement(P, TColumnsElement.Create(MakeColumnDef(2, 36, False)));
  A.AppendText(P, 'left');
  A.AppendElement(P, TColumnBreakElement.Create);
  A.AppendText(P, 'right');
  P := A.AppendParagraph;
  A.AppendElement(P, TColumnsElement.Create(MakeColumnDef(3, 18, True)));
  A.AppendText(P, 'three');
  P := A.AppendParagraph;
  A.AppendElement(P, TColumnsElement.Create(NoColumns));
  A.AppendText(P, 'after');
  B := Through(A);
  try
    Mid := -1;
    for I := 0 to B.ParagraphCount - 1 do
      if B.Paragraphs[I].PlainText = 'right' then
        Mid := I;
    AssertTrue('right found', Mid > 0);
    AssertTrue('column break first', B.Paragraphs[Mid][0].Kind = ikColumnBreak);
    St := B.GetFormattingAt(B.SlotToPosition(Mid, 1));
    AssertEquals('two columns', 2, St.Columns.Count);
    AssertEquals('gap', 36.0, St.Columns.Gap, 1e-6);
    AssertFalse('not balanced', St.Columns.Balanced);
    St := B.GetFormattingAt(B.SlotToPosition(Mid + 1, 1));
    AssertEquals('three columns', 3, St.Columns.Count);
    AssertTrue('balanced', St.Columns.Balanced);
    St := B.GetFormattingAt(B.SlotToPosition(B.ParagraphCount - 1, 1));
    AssertEquals('none after', 1, St.Columns.Count);
    St := B.GetFormattingAt(B.SlotToPosition(0, 1));
    AssertEquals('none before', 1, St.Columns.Count);
  finally
    B.Free;
    A.Free;
  end;
end;

procedure TOdfRoundTripTests.EmptyDocumentRoundTrips;
var
  A, B: TDocument;
begin
  A := TDocument.Create;
  B := Through(A);
  try
    AssertEquals('one empty paragraph', 1, B.ParagraphCount);
    AssertU('empty', '', B.Paragraphs[0].PlainText);
  finally
    B.Free;
    A.Free;
  end;
end;

{ Pictures go to Pictures/ (identical ones once) and are listed in the
  manifest; each object character showing one becomes a frame, sized as the
  layout sizes it.  A page number's object character is not a picture. }
procedure TOdfRoundTripTests.PicturesAreStoredOnceAndFramed;

  function PartText(Parts: TPackageParts; const AName: string): string;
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

  function CountOf(const AHay, ANeedle: string): Integer;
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

const
  Obj = UnicodeString(WideChar(ObjectCharacter));
var
  A, B: TDocument;
  P: TParagraph;
  Parts: TPackageParts;
  W, H: Integer;
  Content, Manifest: string;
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
    BuildOdtParts(A, Parts);
    AssertTrue('first picture', Parts.Has('Pictures/1.png'));
    AssertTrue('second picture', Parts.Has('Pictures/2.png'));
    AssertFalse('identical pictures stored once', Parts.Has('Pictures/3.png'));
    Content := PartText(Parts, 'content.xml');
    Manifest := PartText(Parts, 'META-INF/manifest.xml');
    AssertEquals('frames', 3, CountOf(Content, '<draw:frame '));
    AssertEquals('in the line', 2, CountOf(Content, 'text:anchor-type="as-char"'));
    AssertEquals('on the page', 1, CountOf(Content, 'text:anchor-type="paragraph"'));
    AssertEquals('given width', 2, CountOf(Content, 'svg:width="72pt"'));
    AssertTrue('page position', Pos('style:horizontal-pos="right"', Content) > 0);
    AssertTrue('in the manifest', Pos('manifest:full-path="Pictures/2.png" manifest:media-type="image/png"', Manifest) > 0);
    { Still readable; the importer keeps the text. }
    LoadDocumentFromOdtParts(B, Parts);
    AssertEquals('paragraphs', 2, B.ParagraphCount);
  finally
    B.Free;
    Parts.Free;
    A.Free;
  end;
end;

{ What the export writes comes back: the picture, its width (a fitted one at
  the width it was drawn) and its placement. }
procedure TOdfRoundTripTests.PicturesSurviveARoundTrip;
const
  Obj = UnicodeString(WideChar(ObjectCharacter));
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
    B := Through(A);
    try
      AssertU('text', 'A ' + Obj + ' B', B.Paragraphs[0].PlainText);
      Got := ImagesIn(B.Paragraphs[0]);
      AssertEquals('one in the first paragraph', 1, Length(Got));
      AssertTrue('same picture', SameImage(Img, Got[0].Image));
      AssertEquals('width', 72, Got[0].Width, 1e-3);
      AssertTrue('in the line', Got[0].Placement.Anchor = iaParagraph);
      Got := ImagesIn(B.Paragraphs[1]);
      AssertEquals('two in the second paragraph', 2, Length(Got));
      AssertEquals('fitted: the text width', 468, Got[0].Width, 1e-3);
      AssertTrue('on the page', PlacementEquals(Got[1].Placement, PagePlacement(ihRight, ivBottom)));
      AssertEquals('page picture width', 144, Got[1].Width, 1e-3);
    finally
      B.Free;
    end;
  finally
    A.Free;
  end;
end;

{ In a right-to-left paragraph fo:margin-left is the start margin, on the
  right, as LibreOffice shows it: a left indent is written as fo:margin-right
  and read back as a left indent.  Tab stops are measured from that start
  margin too. }
procedure TOdfRoundTripTests.RightToLeftIndentsAreStartAndEnd;
var
  A, B: TDocument;
  P: TParagraph;
  Parts: TPackageParts;
  M: TMemoryStream;
  X: string;
  S: TFormattingState;
begin
  A := TDocument.Create;
  Parts := TPackageParts.Create;
  B := TDocument.Create;
  try
    P := A.Paragraphs[0];
    A.AppendText(P, 'left to right');
    P := A.AppendParagraph;
    A.AppendElement(P, TDirectionElement.Create(tdRTL));
    A.AppendElement(P, TIndentElement.Create(100, 20, 10));
    A.AppendElement(P, TTabSetElement.Create(TabSetOf('144')));
    A.AppendText(P, HebrewHello + #9 + HebrewHello);
    BuildOdtParts(A, Parts);
    M := Parts.OpenPart('content.xml');
    try
      X := '';
      SetLength(X, M.Size);
      M.ReadBuffer(X[1], M.Size);
    finally
      M.Free;
    end;
    AssertTrue('start margin written as margin-left',
      Pos('fo:margin-left="20pt" fo:margin-right="100pt"', X) > 0);
    AssertTrue('stop from the start margin', Pos('style:position="124pt"', X) > 0);
    LoadDocumentFromOdtParts(B, Parts);
    S := B.GetFormattingAt(B.SlotToPosition(1, B.SlotCount(1)));
    AssertEquals('left', 100, S.LeftIndent, 1e-6);
    AssertEquals('right', 20, S.RightIndent, 1e-6);
    AssertEquals('first line', 10, S.FirstLineIndent, 1e-6);
    AssertEquals('one stop', 1, Length(S.TabStops.Stops));
    AssertEquals('stop read back', 144, S.TabStops.Stops[0].Pos, 1e-6);
  finally
    B.Free;
    Parts.Free;
    A.Free;
  end;
end;

{ ---- import ---- }

procedure TOdfImportTests.SetUp;
begin
  Parts := TPackageParts.Create;
end;

procedure TOdfImportTests.TearDown;
begin
  Parts.Free;
end;

function TOdfImportTests.Load(const AContent: string; const AStyles: string): TDocument;
var
  M: TMemoryStream;

  procedure Put(const AName, AText: string);
  begin
    M := TMemoryStream.Create;
    try
      if AText <> '' then
        M.WriteBuffer(AText[1], Length(AText));
      Parts.SetPart(AName, M);
    finally
      M.Free;
    end;
  end;

begin
  Put('mimetype', OdtMimeType);
  Put('content.xml', AContent);
  if AStyles <> '' then
    Put('styles.xml', AStyles);
  Result := TDocument.Create;
  try
    LoadDocumentFromOdtParts(Result, Parts);
  except
    Result.Free;
    raise;
  end;
end;

function TOdfImportTests.Doc(const ABody: string; const AAuto: string): TDocument;
begin
  Result := Load(Head + '<office:automatic-styles>' + AAuto + '</office:automatic-styles>' +
    '<office:body><office:text>' + ABody + '</office:text></office:body></office:document-content>');
end;

procedure TOdfImportTests.ExpectError(const AContent: string);
var
  D: TDocument;
begin
  try
    D := Load(AContent);
    D.Free;
    Fail('expected an error');
  except
    on E: EOdfError do ;
  end;
end;

procedure TOdfImportTests.WhitespaceCollapsesAndExplicitSpacesStay;
var
  D: TDocument;
begin
  D := Doc('<text:p>   a  b' + #10 + '   c <text:s text:c="3"/>d <text:span>  e</text:span></text:p>');
  try
    AssertU('collapsed', 'a b c    d e', D.Paragraphs[0].PlainText);
  finally
    D.Free;
  end;
end;

procedure TOdfImportTests.TabsAndLineBreaks;
var
  D: TDocument;
begin
  D := Doc('<text:p>a<text:tab/>b<text:line-break/>c</text:p><text:p/>');
  try
    AssertEquals('line break splits', 3, D.ParagraphCount);
    AssertU('tab kept', 'a' + #9 + 'b', D.Paragraphs[0].PlainText);
    AssertU('second line', 'c', D.Paragraphs[1].PlainText);
    AssertU('empty paragraph kept', '', D.Paragraphs[2].PlainText);
  finally
    D.Free;
  end;
end;

procedure TOdfImportTests.SpanStylesNestAndInherit;
var
  D: TDocument;
  I: Integer;
  Labels: UnicodeString;
begin
  D := Doc('<text:p text:style-name="Child">plain <text:span text:style-name="B">bold ' +
    '<text:span text:style-name="I">both</text:span></text:span> end</text:p>',
    '<style:style style:name="Base" style:family="paragraph">' +
    '<style:text-properties fo:font-family="Arial" fo:font-size="14pt"/></style:style>' +
    '<style:style style:name="Child" style:family="paragraph" style:parent-style-name="Base"/>' +
    '<style:style style:name="B" style:family="text"><style:text-properties fo:font-weight="bold"/></style:style>' +
    '<style:style style:name="I" style:family="text"><style:text-properties fo:font-style="italic"/></style:style>');
  try
    AssertU('text', 'plain bold both end', D.Paragraphs[0].PlainText);
    Labels := '';
    for I := 0 to D.Paragraphs[0].Count - 1 do
      Labels := Labels + '[' + D.Paragraphs[0][I].CodeLabel + ']';
    AssertTrue('font from the parent style: ' + string(Labels), Pos('[FONT:Arial]', Labels) > 0);
    AssertTrue('size from the parent style', Pos('14', Labels) > 0);
    AssertTrue('bold span', Pos('BOLD ON', Labels) > 0);
    AssertTrue('italic span inside it', Pos('ITALIC ON', Labels) > Pos('BOLD ON', Labels));
    AssertTrue('and both end', Pos('ITALIC OFF', Labels) > Pos('ITALIC ON', Labels));
  finally
    D.Free;
  end;
end;

procedure TOdfImportTests.ParagraphPropertiesBecomeCodes;
var
  D: TDocument;
  S: TFormattingState;
begin
  D := Doc('<text:p text:style-name="P">text</text:p><text:p text:style-name="Q">more</text:p>',
    '<style:style style:name="P" style:family="paragraph"><style:paragraph-properties ' +
    'fo:text-align="center" fo:margin-left="0.5in" fo:margin-right="10pt" fo:text-indent="1cm" ' +
    'fo:margin-top="2pt" fo:margin-bottom="8pt" fo:line-height="150%"/></style:style>' +
    '<style:style style:name="Q" style:family="paragraph"><style:paragraph-properties ' +
    'fo:text-align="start"/></style:style>');
  try
    S := D.GetFormattingAt(DocPos(0, D.Paragraphs[0].Count - 1, 0));
    AssertTrue('centre', S.Alignment = paCenter);
    AssertEquals('left', 36.0, S.LeftIndent, 1e-6);
    AssertEquals('right', 10.0, S.RightIndent, 1e-6);
    AssertEquals('first', 72 / 2.54, S.FirstLineIndent, 1e-6);
    AssertEquals('before', 2.0, S.SpaceBefore, 1e-6);
    AssertEquals('after', 8.0, S.SpaceAfter, 1e-6);
    AssertEquals('line', 1.5, S.LineSpacing, 1e-6);
    S := D.GetFormattingAt(DocPos(1, D.Paragraphs[1].Count - 1, 0));
    AssertTrue('second paragraph is back to start', S.Alignment = paStart);
    AssertEquals('and has no indent', 0.0, S.LeftIndent, 1e-6);
  finally
    D.Free;
  end;
end;

procedure TOdfImportTests.TabStopsAreRelativeToTheIndent;
var
  D: TDocument;
  S: TFormattingState;
begin
  D := Doc('<text:p text:style-name="P">a</text:p>',
    '<style:style style:name="P" style:family="paragraph"><style:paragraph-properties ' +
    'fo:margin-left="36pt"><style:tab-stops>' +
    '<style:tab-stop style:position="72pt" style:type="right" style:leader-style="dotted"/>' +
    '<style:tab-stop style:position="36pt" style:type="char" style:char="."/>' +
    '</style:tab-stops></style:paragraph-properties></style:style>');
  try
    S := D.GetFormattingAt(DocPos(0, D.Paragraphs[0].Count - 1, 0));
    AssertEquals('two stops', 2, Length(S.TabStops.Stops));
    AssertEquals('first (sorted) from the margin plus indent', 72.0, S.TabStops.Stops[0].Pos, 1e-6);
    AssertTrue('decimal', S.TabStops.Stops[0].Kind = tkDecimal);
    AssertEquals('second', 108.0, S.TabStops.Stops[1].Pos, 1e-6);
    AssertTrue('right', S.TabStops.Stops[1].Kind = tkRight);
    AssertTrue('leader', S.TabStops.Stops[1].Leader);
  finally
    D.Free;
  end;
end;

procedure TOdfImportTests.RtlParagraphGetsADirectionCode;
var
  D: TDocument;
begin
  D := Doc('<text:p text:style-name="R">abc</text:p><text:p text:style-name="L">def</text:p>',
    '<style:style style:name="R" style:family="paragraph"><style:paragraph-properties ' +
    'style:writing-mode="rl-tb"/></style:style>' +
    '<style:style style:name="L" style:family="paragraph"><style:paragraph-properties ' +
    'style:writing-mode="lr-tb"/></style:style>');
  try
    AssertTrue('rtl', D.GetFormattingAt(DocPos(0, D.Paragraphs[0].Count - 1, 0)).Direction = tdRTL);
    AssertTrue('ltr again', D.GetFormattingAt(DocPos(1, D.Paragraphs[1].Count - 1, 0)).Direction = tdLTR);
  finally
    D.Free;
  end;
end;

procedure TOdfImportTests.ComplexScriptPropertiesAreUsedForHebrew;
var
  D: TDocument;
  S: TFormattingState;
begin
  D := Doc('<text:p text:style-name="P">' + string(UTF8Encode(HebrewHello)) + '</text:p>',
    '<style:style style:name="P" style:family="paragraph"><style:text-properties ' +
    'fo:font-size="12pt" style:font-size-complex="20pt" fo:font-family="Arial" ' +
    'style:font-family-complex="David" fo:language="en" fo:country="US" ' +
    'style:language-complex="he" style:country-complex="IL"/></style:style>');
  try
    S := D.GetFormattingAt(DocPos(0, D.Paragraphs[0].Count - 1, 0));
    AssertU('family', 'David', S.FontFamily);
    AssertU('language', 'he-IL', S.Language);
    AssertEquals('size', 20.0, EffectiveFontPoints(S, D.Defaults), 1e-6);
  finally
    D.Free;
  end;
end;

{ D as plain text with list markers, lines joined by '|'. }
function Listed(D: TDocument): string;
begin
  Result := string(UTF8Encode(DocumentToText(D, '|')));
  while (Result <> '') and (Result[Length(Result)] = '|') do
    SetLength(Result, Length(Result) - 1);
end;

function Revealed(D: TDocument): string;
begin
  Result := string(UTF8Encode(RevealCodesText(D)));
end;

procedure TOdfImportTests.ListsBecomeListCodes;
var
  D: TDocument;
begin
  { Each list starts again at 1 unless it says it continues. }
  D := Doc('<text:list text:style-name="L1"><text:list-item><text:p>one</text:p></text:list-item>' +
    '<text:list-item><text:p>two</text:p></text:list-item></text:list>' +
    '<text:list text:style-name="L2"><text:list-item><text:p>first</text:p></text:list-item>' +
    '<text:list-item><text:p>second</text:p></text:list-item></text:list>' +
    '<text:list text:style-name="L2"><text:list-item><text:p>again</text:p></text:list-item></text:list>' +
    '<text:p>note</text:p>' +
    '<text:list text:style-name="L2" text:continue-numbering="true"><text:list-item><text:p>more</text:p></text:list-item></text:list>',
    '<text:list-style style:name="L1"><text:list-level-style-bullet text:level="1" text:bullet-char="-"/></text:list-style>' +
    '<text:list-style style:name="L2"><text:list-level-style-number text:level="1" style:num-format="1"/></text:list-style>');
  try
    AssertEquals('paragraphs', 7, D.ParagraphCount);
    AssertU('text is the paragraph''s own', 'one', D.Paragraphs[0].PlainText);
    AssertEquals(UTF8Encode(UnicodeString(WideChar($2022))) + ' one|' +
      UTF8Encode(UnicodeString(WideChar($2022))) + ' two|1. first|2. second|1. again|note|2. more', Listed(D));
    AssertTrue(Revealed(D), Pos('[LIST:BULLET 1]one', Revealed(D)) > 0);
    AssertTrue(Revealed(D), Pos('[LIST:NUMBER 1]first', Revealed(D)) > 0);
    AssertTrue(Revealed(D), Pos('[LIST:NUMBER 1 START 1]again', Revealed(D)) > 0);
    AssertTrue(Revealed(D), Pos('[LIST:NONE]note', Revealed(D)) > 0);
    AssertTrue(Revealed(D), Pos('[LIST:NUMBER 1 START 2]more', Revealed(D)) > 0);
  finally
    D.Free;
  end;
end;

procedure TOdfImportTests.NestedListsHeadersAndBodyText;
var
  D: TDocument;
begin
  { Nesting gives the level; a nested list without a style uses the outer
    one's; an item's later paragraphs and a list header are body text; an
    item holding only a nested list has no number of its own. }
  D := Doc('<text:list text:style-name="L1">' +
    '<text:list-item><text:p>one</text:p><text:p>more of one</text:p>' +
    '<text:list><text:list-item><text:p>sub a</text:p></text:list-item></text:list></text:list-item>' +
    '<text:list-item><text:list><text:list-item><text:p>sub b</text:p></text:list-item></text:list></text:list-item>' +
    '<text:list-header><text:p>heading</text:p></text:list-header>' +
    '<text:list-item><text:p>two<text:line-break/>broken</text:p></text:list-item>' +
    '</text:list>',
    '<text:list-style style:name="L1"><text:list-level-style-number text:level="1" style:num-format="1"/>' +
    '<text:list-level-style-number text:level="2" style:num-format="a"/></text:list-style>');
  try
    AssertEquals('1. one|    more of one|    a. sub a|    b. sub b|    heading|2. two|    broken', Listed(D));
    AssertTrue(Revealed(D), Pos('[LIST:BODY 1]more of one', Revealed(D)) > 0);
    AssertTrue(Revealed(D), Pos('[LIST:NUMBER 2]sub a', Revealed(D)) > 0);
  finally
    D.Free;
  end;
end;

procedure TOdfImportTests.ListSchemesAndStartValues;
var
  D: TDocument;
begin
  D := Doc('<text:list text:style-name="Lg"><text:list-item><text:p>a</text:p>' +
    '<text:list><text:list-item><text:p>b</text:p></text:list-item></text:list></text:list-item></text:list>' +
    '<text:list text:style-name="Ou"><text:list-item><text:p>c</text:p></text:list-item>' +
    '<text:list-item text:start-value="7"><text:p>d</text:p></text:list-item></text:list>' +
    '<text:list text:style-name="Fv"><text:list-item><text:p>e</text:p></text:list-item></text:list>',
    '<text:list-style style:name="Lg"><text:list-level-style-number text:level="1" style:num-format="1"/>' +
    '<text:list-level-style-number text:level="2" style:num-format="1" text:display-levels="2"/></text:list-style>' +
    '<text:list-style style:name="Ou"><text:list-level-style-number text:level="1" style:num-format="I"/></text:list-style>' +
    '<text:list-style style:name="Fv"><text:list-level-style-number text:level="1" style:num-format="1" text:start-value="5"/></text:list-style>');
  try
    AssertEquals('1 a|    1.1 b|I. c|VII. d|5. e', Listed(D));
    AssertTrue(Revealed(D), Pos('[LIST:NUMBER 1 LEGAL]a', Revealed(D)) > 0);
    AssertTrue(Revealed(D), Pos('[LIST:NUMBER 1 OUTLINE START 1]c', Revealed(D)) > 0);
    AssertTrue(Revealed(D), Pos('[LIST:NUMBER 1 OUTLINE START 7]d', Revealed(D)) > 0);
    AssertTrue(Revealed(D), Pos('[LIST:NUMBER 1 START 5]e', Revealed(D)) > 0);
  finally
    D.Free;
  end;
end;

procedure TOdfImportTests.TablesFramesAndNotesAreHandled;
var
  D: TDocument;
begin
  D := Doc('<text:p>before<text:note><text:note-body><text:p>NOTE</text:p></text:note-body></text:note> after</text:p>' +
    '<table:table><table:table-row><table:table-cell><text:p>cell</text:p></table:table-cell></table:table-row></table:table>' +
    '<text:p><draw:frame><draw:text-box><text:p>BOX</text:p></draw:text-box></draw:frame>tail</text:p>');
  try
    AssertU('note in the text', 'before' + WideChar($FFFC) + ' after', D.Paragraphs[0].PlainText);
    AssertTrue('footnote code', D.Paragraphs[0][1].Kind = ikFootnote);
    AssertU('note text', 'NOTE', TFootnoteElement(D.Paragraphs[0][1]).Content.Paragraphs[0].PlainText);
    AssertU('table cell paragraph kept', 'cell', D.Paragraphs[1].PlainText);
    AssertU('frame text skipped', 'tail', D.Paragraphs[2].PlainText);
    AssertEquals('nothing else', 3, D.ParagraphCount);
  finally
    D.Free;
  end;
end;

{ Frames with pictures: one in the line; one anchored to a paragraph with text
  around it (in the line too); one with text running through it and one
  anchored to the page (placed on the page); a picture given inline as
  base64; a BMP converted to PNG; an SVG, which cannot be shown, skipped
  (the frame's next image is used when there is one). }
procedure TOdfImportTests.PicturesAreImported;
const
  Obj = UnicodeString(WideChar(ObjectCharacter));
var
  D: TDocument;
  W, H: Integer;
  Png: TBytes;
  Got: TImageElementArray;

  procedure PutPic(const AName: string; const AData: TBytes);
  var
    M: TMemoryStream;
  begin
    M := TMemoryStream.Create;
    try
      M.WriteBuffer(AData[0], Length(AData));
      Parts.SetPart(AName, M);
    finally
      M.Free;
    end;
  end;

begin
  Png := RenderPostNet('12345', W, H);
  PutPic('Pictures/a.png', Png);
  PutPic('Pictures/b.bmp', PictureFile('bmp', 4, 2));
  PutPic('Pictures/c.svg', StrBytes('<svg xmlns="http://www.w3.org/2000/svg"/>'));
  D := Doc(
    '<draw:frame text:anchor-type="page" svg:x="5in" svg:y="9.5in" svg:width="1in">' +
      '<draw:image xlink:href="Pictures/a.png"/></draw:frame>' +
    '<text:p>A<draw:frame text:anchor-type="as-char" svg:width="72pt">' +
      '<draw:image xlink:href="Pictures/c.svg"/><draw:image xlink:href="./Pictures/a.png"/></draw:frame>' +
    'B<draw:frame text:anchor-type="paragraph" draw:style-name="frW" svg:width="2in">' +
      '<draw:image xlink:href="Pictures/b.bmp"/></draw:frame>' +
    'C<draw:frame text:anchor-type="char" draw:style-name="frR"><draw:image><office:binary-data>' +
      EncodeStringBase64(BytesStr(Png)) + '</office:binary-data></draw:image></draw:frame>' +
    '<draw:a><draw:frame text:anchor-type="as-char"><draw:image xlink:href="Pictures/c.svg"/></draw:frame></draw:a>' +
    'D</text:p>',
    '<style:style style:name="frW" style:family="graphic"><style:graphic-properties style:wrap="parallel"/></style:style>' +
    '<style:style style:name="frR" style:family="graphic"><style:graphic-properties style:wrap="run-through" ' +
    'style:horizontal-pos="center" style:vertical-pos="middle" style:vertical-rel="page-content"/></style:style>');
  try
    AssertU('object characters', Obj + 'A' + Obj + 'B' + Obj + 'C' + Obj + 'D', D.Paragraphs[0].PlainText);
    Got := ImagesIn(D.Paragraphs[0]);
    AssertEquals('pictures', 4, Length(Got));
    { 5in from the page edge is 4in into a 6.5in text area: the right third;
      9.5in down is 8.5in into a 9in one: the bottom. }
    AssertTrue('page frame placed', PlacementEquals(Got[0].Placement, PagePlacement(ihRight, ivBottom)));
    AssertEquals('page frame width', 72, Got[0].Width, 1e-3);
    AssertTrue('as a character', Got[1].Placement.Anchor = iaParagraph);
    AssertEquals('its width', 72, Got[1].Width, 1e-3);
    AssertTrue('the PNG after the SVG', SameImage(Got[1].Image, CreateImage(Png)));
    AssertTrue('text around it: a left float', PlacementEquals(Got[2].Placement, FloatPlacement(ihLeft)));
    AssertEquals('2in', 144, Got[2].Width, 1e-3);
    AssertTrue('BMP became PNG', Got[2].Image.Format = ifPng);
    AssertEquals('BMP width in pixels', 4, Got[2].Image.PixelWidth);
    AssertTrue('run through: on the page', PlacementEquals(Got[3].Placement, PagePlacement(ihCenter, ivMiddle)));
    AssertEquals('no size given: fit', 0, Got[3].Width, 1e-9);
  finally
    D.Free;
  end;
end;

procedure TOdfImportTests.RightToLeftMarginsAreStartAndEnd;
var
  D: TDocument;
  S: TFormattingState;
begin
  D := Doc('<text:p text:style-name="R">' + string(UTF8Encode(HebrewHello)) + '</text:p>' +
    '<text:p text:style-name="L">abc</text:p>',
    '<style:style style:name="R" style:family="paragraph"><style:paragraph-properties ' +
    'style:writing-mode="rl-tb" fo:margin-left="36pt" fo:margin-right="18pt"><style:tab-stops>' +
    '<style:tab-stop style:position="36pt"/></style:tab-stops></style:paragraph-properties></style:style>' +
    '<style:style style:name="L" style:family="paragraph"><style:paragraph-properties ' +
    'style:writing-mode="lr-tb" fo:margin-left="36pt" fo:margin-right="18pt"><style:tab-stops>' +
    '<style:tab-stop style:position="36pt"/></style:tab-stops></style:paragraph-properties></style:style>');
  try
    S := D.GetFormattingAt(D.SlotToPosition(0, D.SlotCount(0)));
    AssertEquals('right to left: the start margin is on the right', 36, S.RightIndent, 1e-6);
    AssertEquals('and the end margin on the left', 18, S.LeftIndent, 1e-6);
    AssertEquals('stop from the start margin', 72, S.TabStops.Stops[0].Pos, 1e-6);
    S := D.GetFormattingAt(D.SlotToPosition(1, D.SlotCount(1)));
    AssertEquals('left to right: as written', 36, S.LeftIndent, 1e-6);
    AssertEquals('right', 18, S.RightIndent, 1e-6);
    AssertEquals('stop from the left margin', 72, S.TabStops.Stops[0].Pos, 1e-6);
  finally
    D.Free;
  end;
end;

{ LibreOffice's TabsRelativeToIndent = false (documents that came from Word):
  stops are measured from the margin, not the indent. }
procedure TOdfImportTests.TabsFromTheMarginWhenTheDocumentSaysSo;
var
  D: TDocument;
  S: TFormattingState;
  M: TMemoryStream;
  X: string;
begin
  X := '<?xml version="1.0" encoding="UTF-8"?><office:document-settings ' +
    'xmlns:office="urn:oasis:names:tc:opendocument:xmlns:office:1.0" ' +
    'xmlns:config="urn:oasis:names:tc:opendocument:xmlns:config:1.0"><office:settings>' +
    '<config:config-item-set config:name="ooo:configuration-settings">' +
    '<config:config-item config:name="TabsRelativeToIndent" config:type="boolean">false</config:config-item>' +
    '</config:config-item-set></office:settings></office:document-settings>';
  M := TMemoryStream.Create;
  try
    M.WriteBuffer(X[1], Length(X));
    Parts.SetPart('settings.xml', M);
  finally
    M.Free;
  end;
  D := Doc('<text:p text:style-name="L">abc</text:p>',
    '<style:style style:name="L" style:family="paragraph"><style:paragraph-properties ' +
    'fo:margin-left="36pt"><style:tab-stops><style:tab-stop style:position="144pt"/>' +
    '</style:tab-stops></style:paragraph-properties></style:style>');
  try
    S := D.GetFormattingAt(D.SlotToPosition(0, D.SlotCount(0)));
    AssertEquals('indent', 36, S.LeftIndent, 1e-6);
    AssertEquals('stop from the margin', 144, S.TabStops.Stops[0].Pos, 1e-6);
  finally
    D.Free;
  end;
end;

procedure TOdfImportTests.MasterPageChangeStartsASection;
var
  D: TDocument;
  S: TFormattingState;
begin
  D := Load(Head + '<office:automatic-styles>' +
    '<style:style style:name="P2" style:family="paragraph" style:master-page-name="Wide"/>' +
    '</office:automatic-styles><office:body><office:text>' +
    '<text:p>one</text:p><text:p text:style-name="P2">two</text:p></office:text></office:body></office:document-content>',
    '<?xml version="1.0"?><office:document-styles ' +
    'xmlns:office="urn:oasis:names:tc:opendocument:xmlns:office:1.0" ' +
    'xmlns:style="urn:oasis:names:tc:opendocument:xmlns:style:1.0" ' +
    'xmlns:fo="urn:oasis:names:tc:opendocument:xmlns:xsl-fo-compatible:1.0">' +
    '<office:automatic-styles>' +
    '<style:page-layout style:name="PL1"><style:page-layout-properties fo:page-width="21cm" fo:page-height="29.7cm" ' +
    'fo:margin-left="2cm" fo:margin-right="2cm" fo:margin-top="1in" fo:margin-bottom="1in"/></style:page-layout>' +
    '<style:page-layout style:name="PL2"><style:page-layout-properties fo:page-width="11in" fo:page-height="8.5in" ' +
    'fo:margin-left="0.5in" fo:margin-right="0.5in" fo:margin-top="0.5in" fo:margin-bottom="0.5in"/></style:page-layout>' +
    '</office:automatic-styles><office:master-styles>' +
    '<style:master-page style:name="Standard" style:page-layout-name="PL1"/>' +
    '<style:master-page style:name="Wide" style:page-layout-name="PL2"/></office:master-styles></office:document-styles>');
  try
    AssertEquals('defaults take the first master page', 595.2756, D.Defaults.PageSetup.Width, 0.01);
    AssertEquals('A4 height', 841.8898, D.Defaults.PageSetup.Height, 0.01);
    S := D.GetFormattingAt(DocPos(1, D.Paragraphs[1].Count - 1, 0));
    AssertEquals('second paragraph on the wide paper', 792.0, S.PageSetup.Width, 1e-6);
    AssertEquals('height', 612.0, S.PageSetup.Height, 1e-6);
    AssertEquals('margin', 36.0, S.PageSetup.MarginLeft, 1e-6);
    AssertTrue('only the second paragraph has the code',
      (D.Paragraphs[0].Count = 1) and (D.Paragraphs[1][0].Kind = ikPageSetup));
  finally
    D.Free;
  end;
end;

{ Standard: a header with a page number in its text, and a footer that is
  different on left pages.  Wide: no header, and a footer that is only a
  centred page number, which becomes the page numbering. }
procedure TOdfImportTests.HeadersFootersAndNumbersFromMasterPages;
var
  D: TDocument;
  H: THeaderFooterElement;
  Pn: TPageNumberingElement;
  P: TParagraph;
begin
  D := Load(Head + '<office:automatic-styles>' +
    '<style:style style:name="P2" style:family="paragraph" style:master-page-name="Wide"/>' +
    '</office:automatic-styles><office:body><office:text>' +
    '<text:p>one</text:p><text:p text:style-name="P2">two</text:p></office:text></office:body></office:document-content>',
    '<?xml version="1.0"?><office:document-styles ' +
    'xmlns:office="urn:oasis:names:tc:opendocument:xmlns:office:1.0" ' +
    'xmlns:style="urn:oasis:names:tc:opendocument:xmlns:style:1.0" ' +
    'xmlns:text="urn:oasis:names:tc:opendocument:xmlns:text:1.0" ' +
    'xmlns:fo="urn:oasis:names:tc:opendocument:xmlns:xsl-fo-compatible:1.0">' +
    '<office:automatic-styles>' +
    '<style:style style:name="MC" style:family="paragraph"><style:paragraph-properties fo:text-align="center"/></style:style>' +
    '<style:page-layout style:name="PL1"><style:page-layout-properties fo:page-width="8.5in" fo:page-height="11in"/></style:page-layout>' +
    '</office:automatic-styles><office:master-styles>' +
    '<style:master-page style:name="Standard" style:page-layout-name="PL1">' +
    '<style:header><text:p>Page <text:page-number>3</text:page-number> of the brief</text:p></style:header>' +
    '<style:footer><text:p>Right foot</text:p></style:footer>' +
    '<style:footer-left><text:p>Left foot</text:p></style:footer-left></style:master-page>' +
    '<style:master-page style:name="Wide" style:page-layout-name="PL1">' +
    '<style:header style:display="false"><text:p>hidden</text:p></style:header>' +
    '<style:footer><text:p text:style-name="MC"> <text:page-number style:num-format="I">1</text:page-number></text:p></style:footer>' +
    '</style:master-page></office:master-styles></office:document-styles>');
  try
    P := D.Paragraphs[0];
    H := THeaderFooterElement(FindCode(P, ikHeaderFooter));
    AssertTrue('header A', (H <> nil) and (H.Which = hfHeaderA) and (H.Occurrence = hoEveryPage));
    AssertU('header text', 'Page ' + WideChar($FFFC) + ' of the brief', H.Content.Paragraphs[0].PlainText);
    AssertTrue('page number code', FindCode(H.Content.Paragraphs[0], ikPageNumber) <> nil);
    H := THeaderFooterElement(FindCode(P, ikHeaderFooter, 1));
    AssertTrue('footer A on odd pages', (H.Which = hfFooterA) and (H.Occurrence = hoOddPages));
    AssertU('odd footer', 'Right foot', H.Content.Paragraphs[0].PlainText);
    H := THeaderFooterElement(FindCode(P, ikHeaderFooter, 2));
    AssertTrue('footer B on even pages', (H.Which = hfFooterB) and (H.Occurrence = hoEvenPages));
    AssertU('even footer', 'Left foot', H.Content.Paragraphs[0].PlainText);
    AssertTrue('no numbering at first', FindCode(P, ikPageNumbering) = nil);
    P := D.Paragraphs[1];
    H := THeaderFooterElement(FindCode(P, ikHeaderFooter));
    AssertTrue('header A ends', (H.Which = hfHeaderA) and (H.Occurrence = hoDiscontinue));
    H := THeaderFooterElement(FindCode(P, ikHeaderFooter, 1));
    AssertTrue('footer A ends', (H.Which = hfFooterA) and (H.Occurrence = hoDiscontinue));
    H := THeaderFooterElement(FindCode(P, ikHeaderFooter, 2));
    AssertTrue('footer B ends', (H.Which = hfFooterB) and (H.Occurrence = hoDiscontinue));
    AssertTrue('three codes', FindCode(P, ikHeaderFooter, 3) = nil);
    Pn := TPageNumberingElement(FindCode(P, ikPageNumbering));
    AssertTrue('numbering at the foot', (Pn <> nil) and (Pn.Position = ppBottomCenter) and
      (Pn.Style = psUpperRoman));
    AssertInvariants('read', D);
  finally
    D.Free;
  end;
end;

procedure TOdfImportTests.BreakBeforeBecomesAPageBreak;
var
  D: TDocument;
begin
  D := Doc('<text:p>one</text:p><text:p text:style-name="B">two</text:p>',
    '<style:style style:name="B" style:family="paragraph"><style:paragraph-properties fo:break-before="page"/></style:style>');
  try
    AssertTrue('page break first in the second paragraph', D.Paragraphs[1][0].Kind = ikPageBreak);
    AssertEquals('none in the first', 1, D.Paragraphs[0].Count);
  finally
    D.Free;
  end;
end;

procedure TOdfImportTests.PercentSizesAndBoldWeights;
var
  D: TDocument;
  S: TFormattingState;
begin
  D := Doc('<text:p>a<text:span text:style-name="Big">b</text:span></text:p>',
    '<style:style style:name="Big" style:family="text"><style:text-properties fo:font-size="150%" fo:font-weight="700"/></style:style>');
  try
    S := D.GetFormattingAt(DocPos(0, D.Paragraphs[0].Count - 1, 1));
    AssertTrue('bold from numeric weight', S.Bold);
    AssertEquals('150 percent of the base', 1.5 * D.Defaults.BaseFontSize,
      EffectiveFontPoints(S, D.Defaults), 1e-6);
  finally
    D.Free;
  end;
end;

procedure TOdfImportTests.RejectsFilesThatAreNotTextDocuments;
var
  M: TMemoryStream;
  D: TDocument;
begin
  { No mimetype at all. }
  D := TDocument.Create;
  try
    M := TMemoryStream.Create;
    try
      Parts.SetPart('content.xml', M);
    finally
      M.Free;
    end;
    try
      LoadDocumentFromOdtParts(D, Parts);
      Fail('expected an error');
    except
      on E: EOdfError do ;
    end;
  finally
    D.Free;
  end;
  ExpectError('<not-xml');
  ExpectError(Head + '<office:body><office:spreadsheet/></office:body></office:document-content>');
end;

initialization
  RegisterTest(TOdfRoundTripTests);
  RegisterTest(TOdfImportTests);

end.
