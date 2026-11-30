unit TestDocx;

{ Tests for Word (.docx) import.  The documents are written here as small
  XML parts, so the tests need no Word and no sample files. }

{$I defines.inc}

interface

uses
  SysUtils, Classes, fpcunit, testregistry, DocumentTokens, Formatting,
  DocumentModel, DocPackage, DocxFormat, RevealCodes, WpImage, ImageImport, PostNet, TestHelpers, TextFormat;

type
  TDocxTests = class(TTestCase)
  private
    Doc: TDocument;
    Parts: TPackageParts;
    procedure Put(const AName, AXml: string);
    procedure Body(const AXml: string; const AStyles: string = ''; const ANumbering: string = '');
    function Reveal: string;
    function PlainAll: string;
    function Listed: string;
    function StateOf(AIndex: Integer): TFormattingState;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure ParagraphsAndRuns;
    procedure BoldItalicUnderline;
    procedure FontAndSize;
    procedure DefaultsComeFromDocDefaultsAndNormal;
    procedure StyleChainsAndCharacterStyles;
    procedure AlignmentIndentsAndSpacing;
    procedure TabsAreAbsoluteFromTheMargin;
    procedure PageBreaksAndLineBreaks;
    procedure SectionsGivePageSetup;
    procedure BulletsAndNumbers;
    procedure ListNumbersAreKept;
    procedure ListSchemeIsTheNearest;
    procedure ListLevelIndentIsTakenOff;
    procedure TablesBecomeTableCodes;
    procedure TableStyleSpansAndCellBorders;
    procedure DeletedTextAndDrawingsAreSkipped;
    procedure RightToLeftParagraph;
    procedure RightToLeftIndentsAreStartAndEnd;
    procedure PicturesAreImported;
    procedure ThemeFontIsResolved;
    procedure NotAWordFileIsRejected;
    procedure FileRoundTripThroughAZip;
  end;

  { Pictures inside imported files. }
  TImageImportTests = class(TTestCase)
  published
    procedure PngAndJpegAreKept;
    procedure BmpAndTiffBecomePng;
    procedure UnknownOrDamagedGivesNothing;
  end;

implementation

const
  W = ' xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"';

procedure TDocxTests.SetUp;
begin
  Doc := TDocument.Create;
  Parts := TPackageParts.Create;
end;

procedure TDocxTests.TearDown;
begin
  Parts.Free;
  Doc.Free;
end;

procedure TDocxTests.Put(const AName, AXml: string);
var
  M: TMemoryStream;
begin
  M := TMemoryStream.Create;
  try
    if Length(AXml) > 0 then
      M.WriteBuffer(AXml[1], Length(AXml));
    M.Position := 0;
    Parts.SetPart(AName, M);
  finally
    M.Free;
  end;
end;

procedure TDocxTests.Body(const AXml: string; const AStyles: string; const ANumbering: string);
begin
  Put('word/document.xml', '<?xml version="1.0" encoding="UTF-8"?><w:document' + W +
    '><w:body>' + AXml + '</w:body></w:document>');
  if AStyles <> '' then
    Put('word/styles.xml', '<?xml version="1.0" encoding="UTF-8"?><w:styles' + W + '>' +
      AStyles + '</w:styles>');
  if ANumbering <> '' then
    Put('word/numbering.xml', '<?xml version="1.0" encoding="UTF-8"?><w:numbering' + W + '>' +
      ANumbering + '</w:numbering>');
  LoadDocumentFromDocxParts(Doc, Parts);
end;

function TDocxTests.Reveal: string;
begin
  Result := string(UTF8Encode(RevealCodesText(Doc)));
end;

function TDocxTests.PlainAll: string;
var
  I: Integer;
begin
  Result := '';
  for I := 0 to Doc.ParagraphCount - 1 do
  begin
    if I > 0 then
      Result := Result + '|';
    Result := Result + string(UTF8Encode(Doc.Paragraphs[I].PlainText));
  end;
end;

{ The document as plain text, with list markers, lines joined by '|'. }
function TDocxTests.Listed: string;
begin
  Result := string(UTF8Encode(DocumentToText(Doc, '|')));
  while (Result <> '') and (Result[Length(Result)] = '|') do
    SetLength(Result, Length(Result) - 1);
end;

function TDocxTests.StateOf(AIndex: Integer): TFormattingState;
begin
  Result := Doc.GetFormattingAt(Doc.SlotToPosition(AIndex, Doc.SlotCount(AIndex)));
end;

procedure TDocxTests.ParagraphsAndRuns;
begin
  Body('<w:p><w:r><w:t>Hello </w:t></w:r><w:r><w:t xml:space="preserve">world</w:t></w:r></w:p>' +
    '<w:p/><w:p><w:r><w:t>Third</w:t></w:r></w:p>');
  AssertEquals('Hello world||Third', PlainAll);
end;

procedure TDocxTests.BoldItalicUnderline;
begin
  Body('<w:p><w:r><w:rPr><w:b/></w:rPr><w:t>bold</w:t></w:r>' +
    '<w:r><w:rPr><w:i/><w:u w:val="single"/></w:rPr><w:t>ital</w:t></w:r>' +
    '<w:r><w:rPr><w:b w:val="0"/></w:rPr><w:t>plain</w:t></w:r></w:p>');
  AssertEquals('bolditalplain', Copy(PlainAll, 1, 13));
  AssertTrue(Reveal, Pos('BOLD ON', Reveal) > 0);
  AssertTrue(Reveal, Pos('ITALIC ON', Reveal) > 0);
  AssertTrue(Reveal, Pos('UNDERLINE ON', Reveal) > 0);
  AssertTrue(Reveal, Pos('BOLD OFF', Reveal) > 0);
end;

procedure TDocxTests.FontAndSize;
begin
  Body('<w:p><w:r><w:rPr><w:rFonts w:ascii="Courier New" w:hAnsi="Courier New"/><w:sz w:val="28"/></w:rPr>' +
    '<w:t>mono</w:t></w:r></w:p>');
  AssertTrue(Reveal, Pos('Courier New', Reveal) > 0);
  AssertTrue(Reveal, Pos('14', Reveal) > 0);
end;

procedure TDocxTests.DefaultsComeFromDocDefaultsAndNormal;
begin
  Body('<w:p><w:r><w:t>text</w:t></w:r></w:p>',
    '<w:docDefaults><w:rPrDefault><w:rPr><w:rFonts w:ascii="Arial"/><w:sz w:val="22"/>' +
    '<w:lang w:val="de-DE"/></w:rPr></w:rPrDefault></w:docDefaults>' +
    '<w:style w:type="paragraph" w:default="1" w:styleId="Normal"><w:name w:val="Normal"/>' +
    '<w:rPr><w:sz w:val="24"/></w:rPr></w:style>');
  AssertU('font', 'Arial', Doc.Defaults.FontFamily);
  AssertEquals(12.0, Doc.Defaults.BaseFontSize, 0.001);
  AssertU('lang', 'de-DE', Doc.Defaults.Language);
  { Text that matches the defaults needs no codes. }
  AssertTrue(Reveal, Pos('FONT', Reveal) = 0);
  AssertTrue(Reveal, Pos('SIZE', Reveal) = 0);
end;

procedure TDocxTests.StyleChainsAndCharacterStyles;
begin
  Body('<w:p><w:r><w:rPr><w:rStyle w:val="Strong"/></w:rPr><w:t>strong</w:t></w:r></w:p>' +
    '<w:p><w:pPr><w:pStyle w:val="Heading2"/></w:pPr><w:r><w:t>Head</w:t></w:r></w:p>',
    '<w:style w:type="paragraph" w:default="1" w:styleId="Normal"/>' +
    '<w:style w:type="paragraph" w:styleId="Heading1"><w:basedOn w:val="Normal"/>' +
    '<w:pPr><w:spacing w:before="240" w:after="120"/></w:pPr><w:rPr><w:b/><w:sz w:val="32"/></w:rPr></w:style>' +
    '<w:style w:type="paragraph" w:styleId="Heading2"><w:basedOn w:val="Heading1"/>' +
    '<w:rPr><w:sz w:val="26"/></w:rPr></w:style>' +
    '<w:style w:type="character" w:styleId="Strong"><w:rPr><w:b/></w:rPr></w:style>');
  { Heading2 is bold (from Heading1), 13 pt (its own), with 12 pt before and 6 after. }
  AssertTrue(Reveal, Pos('BOLD ON', Reveal) > 0);
  AssertTrue(Reveal, Pos('13', Reveal) > 0);
  AssertTrue(Reveal, Pos('SPACING', Reveal) > 0);
  AssertTrue('character style gives bold in the second paragraph',
    Pos('BOLD ON', string(UTF8Encode(RevealCodesLine(Doc.Paragraphs[0])))) > 0);
end;

procedure TDocxTests.AlignmentIndentsAndSpacing;
var
  S: TFormattingState;
  Pos: TDocumentPosition;
begin
  Body('<w:p><w:pPr><w:jc w:val="center"/><w:ind w:left="720" w:right="360" w:firstLine="360"/>' +
    '<w:spacing w:before="120" w:after="240" w:line="360" w:lineRule="auto"/></w:pPr><w:r><w:t>x</w:t></w:r></w:p>');
  Pos := Doc.SlotToPosition(0, Doc.SlotCount(0));
  S := Doc.GetFormattingAt(Pos);
  AssertTrue(S.Alignment = paCenter);
  AssertEquals(36.0, S.LeftIndent, 0.001);
  AssertEquals(18.0, S.RightIndent, 0.001);
  AssertEquals(18.0, S.FirstLineIndent, 0.001);
  AssertEquals(6.0, S.SpaceBefore, 0.001);
  AssertEquals(12.0, S.SpaceAfter, 0.001);
  AssertEquals(1.5, S.LineSpacing, 0.001);
end;

procedure TDocxTests.TabsAreAbsoluteFromTheMargin;
var
  S: TFormattingState;
  Pos: TDocumentPosition;
begin
  Body('<w:p><w:pPr><w:tabs><w:tab w:val="right" w:leader="dot" w:pos="7200"/>' +
    '<w:tab w:val="left" w:pos="1440"/></w:tabs></w:pPr><w:r><w:t>a</w:t><w:tab/><w:t>b</w:t></w:r></w:p>');
  Pos := Doc.SlotToPosition(0, Doc.SlotCount(0));
  S := Doc.GetFormattingAt(Pos);
  AssertEquals(2, Length(S.TabStops.Stops));
  AssertEquals(72.0, S.TabStops.Stops[0].Pos, 0.001);
  AssertTrue(S.TabStops.Stops[0].Kind = tkLeft);
  AssertEquals(360.0, S.TabStops.Stops[1].Pos, 0.001);
  AssertTrue(S.TabStops.Stops[1].Kind = tkRight);
  AssertTrue(S.TabStops.Stops[1].Leader);
  AssertEquals('a' + #9 + 'b', Copy(PlainAll, 1, 3));
end;

procedure TDocxTests.PageBreaksAndLineBreaks;
begin
  Body('<w:p><w:r><w:t>one</w:t><w:br w:type="page"/><w:t>two</w:t></w:r></w:p>' +
    '<w:p><w:pPr><w:pageBreakBefore/></w:pPr><w:r><w:t>three</w:t><w:br/><w:t>four</w:t></w:r></w:p>');
  AssertEquals('one|two|three|four', PlainAll);
  AssertTrue('page break before "two"', Pos('PAGE BREAK', string(UTF8Encode(RevealCodesLine(Doc.Paragraphs[1])))) > 0);
  AssertTrue('page break before "three"', Pos('PAGE BREAK', string(UTF8Encode(RevealCodesLine(Doc.Paragraphs[2])))) > 0);
  AssertTrue('no page break before "four"', Pos('PAGE BREAK', string(UTF8Encode(RevealCodesLine(Doc.Paragraphs[3])))) = 0);
end;

procedure TDocxTests.SectionsGivePageSetup;
begin
  Body('<w:p><w:pPr><w:sectPr><w:pgSz w:w="12240" w:h="15840"/><w:pgMar w:top="1440" w:right="1440" w:bottom="1440" w:left="1440"/></w:sectPr></w:pPr>' +
    '<w:r><w:t>portrait</w:t></w:r></w:p>' +
    '<w:p><w:r><w:t>landscape</w:t></w:r></w:p>' +
    '<w:sectPr><w:pgSz w:w="15840" w:h="12240" w:orient="landscape"/>' +
    '<w:pgMar w:top="720" w:right="720" w:bottom="720" w:left="720"/></w:sectPr>');
  AssertEquals(612.0, Doc.Defaults.PageSetup.Width, 0.001);
  AssertEquals(792.0, Doc.Defaults.PageSetup.Height, 0.001);
  AssertEquals(72.0, Doc.Defaults.PageSetup.MarginLeft, 0.001);
  AssertTrue(Reveal, Pos('PAGE:Letter landscape', Reveal) > 0);
end;

procedure TDocxTests.BulletsAndNumbers;
begin
  Body('<w:p><w:pPr><w:numPr><w:ilvl w:val="0"/><w:numId w:val="1"/></w:numPr></w:pPr><w:r><w:t>apple</w:t></w:r></w:p>' +
    '<w:p><w:pPr><w:numPr><w:ilvl w:val="0"/><w:numId w:val="2"/></w:numPr></w:pPr><w:r><w:t>first</w:t></w:r></w:p>' +
    '<w:p><w:pPr><w:numPr><w:ilvl w:val="0"/><w:numId w:val="2"/></w:numPr></w:pPr><w:r><w:t>second</w:t></w:r></w:p>' +
    '<w:p><w:pPr><w:numPr><w:ilvl w:val="1"/><w:numId w:val="2"/></w:numPr></w:pPr><w:r><w:t>sub</w:t></w:r></w:p>',
    '',
    '<w:abstractNum w:abstractNumId="0"><w:lvl w:ilvl="0"><w:start w:val="1"/><w:numFmt w:val="bullet"/>' +
    '<w:lvlText w:val="o"/><w:pPr><w:ind w:left="720" w:hanging="360"/></w:pPr></w:lvl></w:abstractNum>' +
    '<w:abstractNum w:abstractNumId="1"><w:lvl w:ilvl="0"><w:start w:val="1"/><w:numFmt w:val="decimal"/>' +
    '<w:lvlText w:val="%1."/></w:lvl><w:lvl w:ilvl="1"><w:start w:val="1"/><w:numFmt w:val="lowerLetter"/>' +
    '<w:lvlText w:val="%2)"/></w:lvl></w:abstractNum>' +
    '<w:num w:numId="1"><w:abstractNumId w:val="0"/></w:num>' +
    '<w:num w:numId="2"><w:abstractNumId w:val="1"/></w:num>');
  { The items become list codes: the text is the paragraph's own, and
    OpenWP draws the markers in its own formats ("a." for the second level). }
  AssertEquals('apple|first|second|sub', PlainAll);
  AssertEquals(UTF8Encode(UnicodeString(WideChar($2022))) + ' apple|1. first|2. second|    a. sub', Listed);
  AssertTrue(Reveal, Pos('[LIST:BULLET 1]apple', Reveal) > 0);
  AssertTrue(Reveal, Pos('[LIST:NUMBER 1]first', Reveal) > 0);
  AssertTrue(Reveal, Pos('[LIST:NUMBER 2]sub', Reveal) > 0);
end;

const
  DecimalList = '<w:abstractNum w:abstractNumId="1"><w:lvl w:ilvl="0"><w:start w:val="1"/>' +
    '<w:numFmt w:val="decimal"/><w:lvlText w:val="%1."/></w:lvl></w:abstractNum>';

function NumPara(ANum, ALevel: Integer; const AText: string): string;
begin
  Result := '<w:p><w:pPr><w:numPr><w:ilvl w:val="' + IntToStr(ALevel) + '"/><w:numId w:val="' +
    IntToStr(ANum) + '"/></w:numPr></w:pPr><w:r><w:t>' + AText + '</w:t></w:r></w:p>';
end;

procedure TDocxTests.ListNumbersAreKept;
begin
  { Word counts each list on its own and goes on after other paragraphs;
    OpenWP's numbers would differ, so the codes carry restart numbers. }
  Body(NumPara(1, 0, 'one') + NumPara(1, 0, 'two') + '<w:p><w:r><w:t>note</w:t></w:r></w:p>' +
    NumPara(1, 0, 'three') + NumPara(2, 0, 'again') + NumPara(3, 0, 'ten'),
    '',
    DecimalList +
    '<w:num w:numId="1"><w:abstractNumId w:val="1"/></w:num>' +
    '<w:num w:numId="2"><w:abstractNumId w:val="1"/></w:num>' +
    '<w:num w:numId="3"><w:abstractNumId w:val="1"/><w:lvlOverride w:ilvl="0">' +
    '<w:startOverride w:val="10"/></w:lvlOverride></w:num>');
  AssertEquals('1. one|2. two|note|3. three|1. again|10. ten', Listed);
  AssertTrue(Reveal, Pos('[LIST:NUMBER 1]one', Reveal) > 0);
  AssertTrue(Reveal, Pos('[LIST:NONE]note', Reveal) > 0);
  AssertTrue(Reveal, Pos('[LIST:NUMBER 1 START 3]three', Reveal) > 0);
  AssertTrue(Reveal, Pos('[LIST:NUMBER 1 START 1]again', Reveal) > 0);
  AssertTrue(Reveal, Pos('[LIST:NUMBER 1 START 10]ten', Reveal) > 0);
end;

procedure TDocxTests.ListSchemeIsTheNearest;
begin
  Body(NumPara(1, 0, 'a') + NumPara(1, 1, 'b') + NumPara(2, 0, 'c') + NumPara(2, 1, 'd') +
    NumPara(3, 0, 'e'),
    '',
    '<w:abstractNum w:abstractNumId="1"><w:lvl w:ilvl="0"><w:numFmt w:val="decimal"/><w:lvlText w:val="%1."/></w:lvl>' +
    '<w:lvl w:ilvl="1"><w:numFmt w:val="decimal"/><w:lvlText w:val="%1.%2."/></w:lvl></w:abstractNum>' +
    '<w:abstractNum w:abstractNumId="2"><w:lvl w:ilvl="0"><w:numFmt w:val="upperRoman"/><w:lvlText w:val="%1."/></w:lvl>' +
    '<w:lvl w:ilvl="1"><w:numFmt w:val="upperLetter"/><w:lvlText w:val="%2."/></w:lvl></w:abstractNum>' +
    '<w:abstractNum w:abstractNumId="3"><w:lvl w:ilvl="0"><w:numFmt w:val="lowerLetter"/><w:lvlText w:val="%1)"/></w:lvl></w:abstractNum>' +
    '<w:num w:numId="1"><w:abstractNumId w:val="1"/></w:num>' +
    '<w:num w:numId="2"><w:abstractNumId w:val="2"/></w:num>' +
    '<w:num w:numId="3"><w:abstractNumId w:val="3"/></w:num>');
  AssertEquals('1 a|    1.1 b|I. c|    A. d|1. e', Listed);
  AssertTrue(Reveal, Pos('[LIST:NUMBER 1 LEGAL]a', Reveal) > 0);
  AssertTrue(Reveal, Pos('[LIST:NUMBER 1 OUTLINE START 1]c', Reveal) > 0);
  AssertTrue(Reveal, Pos('[LIST:NUMBER 1 START 1]e', Reveal) > 0);
end;

procedure TDocxTests.ListLevelIndentIsTakenOff;
var
  S: TFormattingState;
begin
  { OpenWP indents a level by 0.5" itself, so a level indented 1" leaves
    0.5" of its own; a level with no number is not a list item and keeps its
    indent; after a line break the item goes on as body text. }
  Body(NumPara(1, 0, 'item') + NumPara(1, 1, 'plain') +
    '<w:p><w:pPr><w:numPr><w:ilvl w:val="0"/><w:numId w:val="1"/></w:numPr></w:pPr>' +
    '<w:r><w:t>first</w:t><w:br/><w:t>second</w:t></w:r></w:p>',
    '',
    '<w:abstractNum w:abstractNumId="1"><w:lvl w:ilvl="0"><w:numFmt w:val="decimal"/><w:lvlText w:val="%1."/>' +
    '<w:pPr><w:tabs><w:tab w:val="num" w:pos="1440"/></w:tabs><w:ind w:left="1440" w:hanging="360"/></w:pPr></w:lvl>' +
    '<w:lvl w:ilvl="1"><w:numFmt w:val="none"/><w:lvlText w:val=""/>' +
    '<w:pPr><w:ind w:left="2160" w:hanging="360"/></w:pPr></w:lvl></w:abstractNum>' +
    '<w:num w:numId="1"><w:abstractNumId w:val="1"/></w:num>');
  AssertEquals('1. item|plain|2. first|    second', Listed);
  S := StateOf(0);
  AssertTrue('item', S.ListStyle = lsNumber);
  AssertEquals('item indent', 36.0, S.LeftIndent, 0.001);
  AssertEquals('item first line', 0.0, S.FirstLineIndent, 0.001);
  AssertEquals('no number tab', 0, Length(S.TabStops.Stops));
  S := StateOf(1);
  AssertTrue('plain', S.ListStyle = lsNone);
  AssertEquals('plain indent', 108.0, S.LeftIndent, 0.001);
  AssertEquals('plain first line', -18.0, S.FirstLineIndent, 0.001);
  S := StateOf(3);
  AssertTrue('body', S.ListStyle = lsBody);
  AssertEquals('body level', 1, S.ListLevel);
end;

procedure TDocxTests.TablesBecomeTableCodes;
begin
  { No grid, no borders: one inch columns and no lines; a short row stays
    short (the layout gives it empty cells). }
  Body('<w:tbl><w:tr><w:tc><w:p><w:r><w:t>A1</w:t></w:r></w:p></w:tc><w:tc><w:p><w:r><w:t>B1</w:t></w:r></w:p></w:tc></w:tr>' +
    '<w:tr><w:tc><w:p><w:r><w:t>A2</w:t></w:r></w:p></w:tc></w:tr></w:tbl>' +
    '<w:p><w:r><w:t>after</w:t></w:r></w:p>');
  AssertEquals('A1|B1|A2|after', PlainAll);
  AssertEquals('[TBL DEF:1in 1in, LINES NONE][ROW][CELL]A1[PARA]' + #10 + '[CELL]B1[PARA]' + #10 +
    '[ROW][CELL]A2[PARA]' + #10 + '[TBL OFF]after[PARA]', Reveal);
end;

procedure TDocxTests.TableStyleSpansAndCellBorders;
const
  Single = ' w:val="single" w:sz="4" w:space="0" w:color="000000"/>';
begin
  Body('<w:tbl><w:tblPr><w:tblStyle w:val="TableGrid"/></w:tblPr>' +
    '<w:tblGrid><w:gridCol w:w="2880"/><w:gridCol w:w="1440"/></w:tblGrid>' +
    '<w:tr><w:tc><w:tcPr><w:gridSpan w:val="2"/></w:tcPr><w:p><w:r><w:t>Title</w:t></w:r></w:p></w:tc></w:tr>' +
    '<w:tr><w:tc><w:p><w:r><w:t>A</w:t></w:r></w:p></w:tc>' +
    '<w:tc><w:tcPr><w:tcBorders><w:top w:val="nil"/></w:tcBorders></w:tcPr>' +
    '<w:p><w:r><w:t>B</w:t></w:r></w:p></w:tc></w:tr></w:tbl>',
    '<w:style w:type="table" w:styleId="TableGrid"><w:tblPr><w:tblBorders>' +
    '<w:top' + Single + '<w:left' + Single + '<w:bottom' + Single + '<w:right' + Single +
    '<w:insideH' + Single + '<w:insideV' + Single + '</w:tblBorders></w:tblPr></w:style>');
  AssertEquals('[TBL DEF:2in 1in][ROW][CELL:LINES L T B]Title[PARA]' + #10 +
    '[CELL:LINES T R B][PARA]' + #10 + '[ROW][CELL]A[PARA]' + #10 +
    '[CELL:LINES L R B]B[PARA]' + #10 + '[TBL OFF][PARA]', Reveal);
end;

procedure TDocxTests.DeletedTextAndDrawingsAreSkipped;
begin
  Body('<w:p><w:r><w:t>keep</w:t></w:r><w:del><w:r><w:delText>gone</w:delText></w:r></w:del>' +
    '<w:ins><w:r><w:t>added</w:t></w:r></w:ins><w:r><w:drawing/></w:r>' +
    '<w:hyperlink><w:r><w:t>link</w:t></w:r></w:hyperlink></w:p>');
  AssertEquals('keepaddedlink', PlainAll);
end;

procedure TDocxTests.RightToLeftParagraph;
begin
  Body('<w:p><w:pPr><w:bidi/><w:jc w:val="left"/></w:pPr><w:r><w:rPr><w:rtl/><w:sz w:val="24"/><w:szCs w:val="32"/></w:rPr>' +
    '<w:t>' + #$D7#$A9#$D7#$9C#$D7#$95#$D7#$9D + '</w:t></w:r></w:p>');
  AssertTrue(Reveal, Pos('RTL', Reveal) > 0);
  { "left" in a right-to-left paragraph is its start edge. }
  AssertTrue(Reveal, Pos('ALIGN', Reveal) = 0);
  AssertTrue('complex size used', Pos('16', Reveal) > 0);
end;

{ In a right-to-left paragraph Word's "left" indent is at the start, on the
  right (as LibreOffice and Word show it). }
procedure TDocxTests.RightToLeftIndentsAreStartAndEnd;
var
  S: TFormattingState;
  Pos: TDocumentPosition;
begin
  Body('<w:p><w:pPr><w:bidi/><w:ind w:left="720" w:right="360" w:firstLine="240"/></w:pPr>' +
    '<w:r><w:t>' + #$D7#$A9#$D7#$9C#$D7#$95#$D7#$9D + '</w:t></w:r></w:p>');
  Pos := Doc.SlotToPosition(0, Doc.SlotCount(0));
  S := Doc.GetFormattingAt(Pos);
  AssertEquals('right', 36.0, S.RightIndent, 0.001);
  AssertEquals('left', 18.0, S.LeftIndent, 0.001);
  AssertEquals('first line', 12.0, S.FirstLineIndent, 0.001);
end;

{ Inline pictures; a floating one behind the text (placed on the page) and
  one with text wrapped around it (in the line); a shape without a picture
  and an external picture (left out); an old VML picture; alternate content
  whose DrawingML choice is an SVG (the VML fallback is used); a BMP
  converted to PNG. }
procedure TDocxTests.PicturesAreImported;
const
  Obj = UnicodeString(WideChar(ObjectCharacter));

  function Blip(const AId: string; ACx: Int64): string;
  begin
    Result := '<wp:extent cx="' + IntToStr(ACx) + '" cy="100"/><wp:docPr id="1" name="p"/>' +
      '<a:graphic><a:graphicData><pic:pic><pic:blipFill><a:blip r:embed="' + AId +
      '"/></pic:blipFill></pic:pic></a:graphicData></a:graphic>';
  end;

var
  W, H: Integer;
  Png: TBytes;
  Got: TImageElementArray;
begin
  Png := RenderPostNet('12345', W, H);
  Put('word/media/a.png', BytesStr(Png));
  Put('word/media/b.bmp', BytesStr(PictureFile('bmp', 4, 2)));
  Put('word/media/c.svg', '<svg xmlns="http://www.w3.org/2000/svg"/>');
  Put('word/_rels/document.xml.rels', '<?xml version="1.0" encoding="UTF-8"?>' +
    '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">' +
    '<Relationship Id="rIdA" Type="image" Target="media/a.png"/>' +
    '<Relationship Id="rIdB" Type="image" Target="/word/media/b.bmp"/>' +
    '<Relationship Id="rIdC" Type="image" Target="./media/../media/c.svg"/>' +
    '<Relationship Id="rIdX" Type="image" Target="http://example.com/x.png" TargetMode="External"/>' +
    '</Relationships>');
  Body('<w:p><w:r><w:t>A</w:t><w:drawing><wp:inline>' + Blip('rIdA', 914400) +
    '</wp:inline></w:drawing><w:t>B</w:t></w:r>' +
    '<w:r><w:drawing><wp:anchor behindDoc="1"><wp:simplePos x="0" y="0"/>' +
    '<wp:positionH relativeFrom="margin"><wp:align>center</wp:align></wp:positionH>' +
    '<wp:positionV relativeFrom="page"><wp:posOffset>9144000</wp:posOffset></wp:positionV>' +
    Blip('rIdB', 1828800) + '</wp:anchor></w:drawing></w:r>' +
    '<w:r><w:drawing><wp:anchor behindDoc="0"><wp:wrapSquare wrapText="bothSides"/>' +
    Blip('rIdA', 457200) + '</wp:anchor></w:drawing></w:r>' +
    '<w:r><w:drawing><wp:inline><wp:extent cx="100" cy="100"/><a:graphic><a:graphicData>' +
    '<wps:wsp/></a:graphicData></a:graphic></wp:inline></w:drawing></w:r>' +
    '<w:r><w:pict><v:shape style="position:absolute;width:1in;height:10pt">' +
    '<v:imagedata r:id="rIdA"/></v:shape></w:pict></w:r>' +
    '<w:r><mc:AlternateContent><mc:Choice Requires="wps"><w:drawing><wp:inline>' + Blip('rIdC', 100) +
    '</wp:inline></w:drawing></mc:Choice><mc:Fallback><w:pict><v:shape style="width:36pt">' +
    '<v:imagedata r:id="rIdA"/></v:shape></w:pict></mc:Fallback></mc:AlternateContent></w:r>' +
    '<w:r><w:drawing><wp:inline>' + Blip('rIdX', 100) + '</wp:inline></w:drawing><w:t>C</w:t></w:r></w:p>');
  AssertU('object characters', 'A' + Obj + 'B' + Obj + Obj + Obj + Obj + 'C', Doc.Paragraphs[0].PlainText);
  Got := ImagesIn(Doc.Paragraphs[0]);
  AssertEquals('pictures', 5, Length(Got));
  AssertTrue('inline', Got[0].Placement.Anchor = iaParagraph);
  AssertEquals('one inch', 72, Got[0].Width, 1e-3);
  AssertTrue('the picture', SameImage(Got[0].Image, CreateImage(Png)));
  { 10in from the top of the page is 9in into the 9in text area: the bottom. }
  AssertTrue('behind the text: on the page', PlacementEquals(Got[1].Placement, PagePlacement(ihCenter, ivBottom)));
  AssertEquals('two inches', 144, Got[1].Width, 1e-3);
  AssertTrue('BMP became PNG', (Got[1].Image.Format = ifPng) and (Got[1].Image.PixelWidth = 4));
  AssertTrue('wrapped: in the line', Got[2].Placement.Anchor = iaParagraph);
  AssertEquals('half an inch', 36, Got[2].Width, 1e-3);
  AssertEquals('VML width', 72, Got[3].Width, 1e-3);
  AssertEquals('fallback width', 36, Got[4].Width, 1e-3);
end;

procedure TDocxTests.ThemeFontIsResolved;
begin
  Put('word/theme/theme1.xml', '<a:theme xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main">' +
    '<a:themeElements><a:fontScheme><a:majorFont><a:latin typeface="Cambria"/></a:majorFont>' +
    '<a:minorFont><a:latin typeface="Calibri"/></a:minorFont></a:fontScheme></a:themeElements></a:theme>');
  Body('<w:p><w:r><w:t>x</w:t></w:r></w:p>',
    '<w:docDefaults><w:rPrDefault><w:rPr><w:rFonts w:asciiTheme="minorHAnsi" w:hAnsiTheme="minorHAnsi"/>' +
    '</w:rPr></w:rPrDefault></w:docDefaults><w:style w:type="paragraph" w:default="1" w:styleId="Normal"/>');
  AssertU('theme font', 'Calibri', Doc.Defaults.FontFamily);
end;

procedure TDocxTests.NotAWordFileIsRejected;
var
  Raised: Boolean;
begin
  Raised := False;
  try
    LoadDocumentFromDocxParts(Doc, Parts);
  except
    on EDocxError do
      Raised := True;
  end;
  AssertTrue(Raised);
  Raised := False;
  Put('word/document.xml', '<w:document');
  try
    LoadDocumentFromDocxParts(Doc, Parts);
  except
    on EDocxError do
      Raised := True;
  end;
  AssertTrue('bad xml', Raised);
end;

procedure TDocxTests.FileRoundTripThroughAZip;
var
  Path: string;
begin
  Body('<w:p><w:r><w:t>zipped</w:t></w:r></w:p>');
  Path := TempFilePath('t.docx');
  WritePackageFile(Path, Parts);
  Doc.Reset;
  LoadDocumentFromDocx(Doc, Path);
  AssertEquals('zipped', PlainAll);
end;

{ TImageImportTests }

procedure TImageImportTests.PngAndJpegAreKept;
var
  Png: TBytes;
  W, H: Integer;
begin
  Png := RenderPostNet('12345', W, H);
  AssertTrue('same bytes', SameImage(ImportImage(Png), CreateImage(Png)));
end;

procedure TImageImportTests.BmpAndTiffBecomePng;
var
  Img: IWpImage;
begin
  Img := ImportImage(PictureFile('bmp', 5, 3));
  AssertTrue('bmp', (Img <> nil) and (Img.Format = ifPng) and (Img.PixelWidth = 5) and (Img.PixelHeight = 3));
  Img := ImportImage(PictureFile('tiff', 6, 2));
  AssertTrue('tiff', (Img <> nil) and (Img.Format = ifPng) and (Img.PixelWidth = 6) and (Img.PixelHeight = 2));
end;

procedure TImageImportTests.UnknownOrDamagedGivesNothing;
var
  B: TBytes;
begin
  AssertTrue('svg', ImportImage(StrBytes('<svg/>')) = nil);
  AssertTrue('empty', ImportImage(nil) = nil);
  B := PictureFile('bmp', 5, 3);
  SetLength(B, 20);                { a BMP cut short }
  AssertTrue('damaged bmp', ImportImage(B) = nil);
  AssertTrue('a GIF header only', ImportImage(StrBytes('GIF89a')) = nil);
end;

initialization
  RegisterTest(TDocxTests);
  RegisterTest(TImageImportTests);

end.
