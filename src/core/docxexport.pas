unit DocxExport;

{ Word (.docx) export.

  Writes word/document.xml with complete paragraph properties on every
  paragraph (spacing, indents, alignment, direction and tab stops), so the
  result does not depend on styles; run properties are written where they
  differ from the document defaults, which go to the document defaults of
  word/styles.xml.  Paragraph styles are written to word/styles.xml too
  (the built-in ones under Word's names, headings with their outline level,
  the user's marked as custom) and named by each paragraph that has one
  (w:pStyle); the run properties a paragraph's style sets are then written
  out on every run, also where they are the default, so the look still does
  not depend on the styles.  Sizes are rounded to the half point, the finest Word
  stores, and a relative size becomes the size it resolves to.  A page
  setup code starts a new section (a section's properties sit on its last
  paragraph, the last section's at the end of the body).  A page break code
  is "page break before" on its paragraph when nothing comes before it there,
  a page break inside the paragraph otherwise, and moves to the next
  paragraph when nothing follows it.  Repeating tab stops other than the
  document's default interval are written out as explicit stops up to the
  right margin.

  Pictures are stored once each under word/media/ and drawn as inline
  pictures (paragraph anchor) or as pictures anchored to the paragraph but
  aligned in the page's text area, behind the text (page anchor), at the
  size the layout gives them.

  Headers, footers and page numbers: the pages are grouped into sections as
  PageDesign describes, each with its header and footer parts (and the
  even-page ones when odd and even pages differ), a PAGE field for page
  numbers (the number style and any restart in the section's pgNumType), and
  the page numbering code's number as a paragraph of its own in the header
  or footer.  A section that only changes headers or numbering starts as a
  new-page section at the paragraph that begins the page where OpenWP makes
  the change (that paragraph's own page break is then left to the section
  break).  Word picks odd and even headers by the page number, OpenWP by the
  page, so after a restart the two are exchanged where they disagree.  A header that holds text sits at the top margin and pushes the
  text down, as OpenWP's does; one with only a page number sits in the
  middle of the margin.  Pictures in headers and footers are left out.

  Lists: a bulleted or numbered item is a real Word list item (w:numPr), the
  levels defined in word/numbering.xml for its scheme (Paragraph, Outline,
  Legal) or for bullets, each list with an abstract list of its own, with
  the indents OpenWP gives them on the paragraph itself.  Word counts each w:num on its own, OpenWP by its rules
  (a paragraph outside a list starts the next list again, a bullet resets
  the numbers below it, a restart code); the exporter follows how Word will
  count the w:num in use and starts another one, with start values that
  give OpenWP's numbers, wherever the two would differ.  Body text has no
  Word equivalent: it is an ordinary paragraph indented to its level.  In
  headers, footers and notes the markers are written as text.

  Endnotes go to word/endnotes.xml the same way (numbered i, ii, iii).
  Footnotes go to word/footnotes.xml (with Word's separator and
  continuation separator notes), each referred to by a footnote reference
  at the character OpenWP draws the number at; Word numbers them.  Their
  text is written like a header's (pictures left out). }

{$I defines.inc}

interface

uses
  Classes, SysUtils, DocumentModel, DocPackage;

procedure BuildDocxParts(Doc: TDocument; Parts: TPackageParts);
procedure SaveDocumentAsDocx(Doc: TDocument; const AFileName: string);

implementation

uses
  XmlHelpers, Math, DocumentTokens, Formatting, WpImage, AppInfo, ListNumbering, PageDesign, Layout,
  ParagraphStyles;

const
  NsW = 'http://schemas.openxmlformats.org/wordprocessingml/2006/main';
  NsR = 'http://schemas.openxmlformats.org/officeDocument/2006/relationships';
  NsWp = 'http://schemas.openxmlformats.org/drawingml/2006/wordprocessingDrawing';
  NsA = 'http://schemas.openxmlformats.org/drawingml/2006/main';
  NsPic = 'http://schemas.openxmlformats.org/drawingml/2006/picture';
  NsPkgRel = 'http://schemas.openxmlformats.org/package/2006/relationships';
  RelBase = 'http://schemas.openxmlformats.org/officeDocument/2006/relationships/';
  XmlHead = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>' + LineEnding;
  EmuPerPoint = 12700;
  FirstPictureRel = 3;        { rId1 styles, rId2 settings }

function Emu(V: Double): UnicodeString;
begin
  Result := UnicodeString(IntToStr(Round(V * EmuPerPoint)));
end;

function HalfPoints(V: Double): Integer;
begin
  Result := Round(V * 2);
  if Result < 2 then
    Result := 2;
end;

procedure PutPart(Parts: TPackageParts; const AName: string; const AText: UnicodeString);
var
  U: UTF8String;
  M: TMemoryStream;
begin
  U := UTF8Encode(AText);
  M := TMemoryStream.Create;
  try
    if Length(U) > 0 then
      M.WriteBuffer(U[1], Length(U));
    M.Position := 0;
    Parts.SetPart(AName, M);
  finally
    M.Free;
  end;
end;

function Twips(V: Double): UnicodeString;
begin
  Result := UnicodeString(IntToStr(Round(V * 20)));
end;

type
  TDxOutPara = record
    PPr: UnicodeString;       { paragraph properties, without section properties }
    Content: UnicodeString;
    Setup: TPageSetup;
    Cols: TColumnDef;
    Before: UnicodeString;    { table tags that go before the paragraph }
    InTbl: Boolean;           { the paragraph is in a table cell }
  end;

  TDocxExporter = class
  private
    FCurNum: array[0..3] of Integer;
    FDef: TDocumentDefaults;
    FDoc: TDocument;
    FDrawCount: Integer;
    FEndnotes: array of UnicodeString;  { endnote xml, the same way }
    FEvenOdd: Boolean;            { odd and even pages have their own headers }
    FFirstIsPage: Boolean;        { the object character to come is a page number }
    FHasRule: Boolean;                    { a horizontal line code: a border below it }
    FHdrParts: array of record
      Key: string;
      Footer: Boolean;
      Xml: UnicodeString;
    end;
    FInHeader: Boolean;           { exporting a header, footer or note's own text }
    FKeepTogether, FKeepNext: Boolean;   { block protect in the paragraph being written }
    FListNo: TListCounters;
    FNotes: array of UnicodeString;   { footnote xml, id = index + 1 }
    FNumPr: UnicodeString;
    { Real lists: the w:num elements made (abstract list 0 to 3: the
      Paragraph, Outline and Legal schemes and bullets; each level's start
      value), how Word counts in each, the one in use for each abstract list
      (0: none), and the w:numPr of the paragraph being written. }
    FNums: array of record
      Abs: Integer;
      Starts: array[0..8] of Integer;
      Count: array[0..8] of Integer;
      Used: array[0..8] of Boolean;
    end;
    FParaFmt: TFormattingState;
    FParas: array of TDxOutPara;
    { The paragraph style of the paragraph being written (nil: none), and
      what it sets: those run properties are written out even where they
      are the document default, or Word would take the style's. }
    FParaStyle: IParagraphStyle;
    FPendingBreak: Boolean;   { a page break carried to the next paragraph }
    FPendingNote: TFootnoteElement;   { ... or this footnote's number }
    FPics: array of IWpImage;
    FRuleOpt: THorzLineOptions;           { that code's options }
    { Headers, footers and page numbers. }
    FSections: TDesignSections;
    FStyleSet: TFormattingProperties;
    FTblCols, FRowCells: Integer;
    FTblDef: TTableDef;
    { Tables: what is open, and the tags gathered for the next paragraph. }
    FTblOpen, FRowOpen, FCellOpen: Boolean;
    FTblTags: UnicodeString;
    FTblTail: UnicodeString;      { closes a table that runs to the end }
    function AppXml: UnicodeString;
    procedure CloseCell;
    procedure CloseRow;
    procedure CloseTable;
    function ColumnsXml(const ACols: TColumnDef): UnicodeString;
    function ContentParasXml(ADoc: TDocument; const AFirstRun: UnicodeString = ''): UnicodeString;
    function ContentTypesXml: UnicodeString;
    function CoreXml: UnicodeString;
    function DocumentRelsXml: UnicodeString;
    function DocumentXml: UnicodeString;
    function DrawingXml(const AState: TFormattingState): UnicodeString;
    procedure ExportParagraph(P: TParagraph; var AState: TFormattingState);
    function FontXml(const AFamily: UnicodeString; AAll: Boolean): UnicodeString;
    function FootnotesXml(AEndnotes: Boolean): UnicodeString;
    function HeaderPart(const ALook: TPageLook; AFooter: Boolean): Integer;
    function HeaderPartName(AIndex: Integer): UnicodeString;
    function HeaderPartXml(const ALook: TPageLook; AFooter: Boolean): UnicodeString;
    function HeaderRel(AIndex: Integer): UnicodeString;
    function ListNumId(AAbs, ALevel: Integer): Integer;
    function NoteRefXml(ANote: TFootnoteElement; const ARPr: UnicodeString): UnicodeString;
    function NumberingXml: UnicodeString;
    procedure OpenTable(const ADef: TTableDef);
    function PackageRelsXml: UnicodeString;
    function ParagraphStyleXml(const AStyle: IParagraphStyle): UnicodeString;
    function ParaPropsXml(const AFmt, AEndState: TFormattingState; ARTL, ABreak: Boolean): UnicodeString;
    function PictureIndex(const AImage: IWpImage): Integer;
    function PicturePath(AIndex: Integer): UnicodeString;
    function RunPropsXml(const AState: TFormattingState): UnicodeString;
    function SectionRefsXml(ASection: Integer; ARestart: Boolean;
      const ASetup: TPageSetup): UnicodeString;
    function SectionXml(const ASetup: TPageSetup; ASection: Integer = -1;
      ARestart: Boolean = False; AContinuous: Boolean = False): UnicodeString;
    function SettingsXml: UnicodeString;
    procedure StartCell(ASides: TCellSides; ASpan: Integer = 1);
    procedure StartRow;
    function StylesXml: UnicodeString;
    function TableCodes(P: TParagraph): UnicodeString;
    function TabsXml(const AFmt: TFormattingState): UnicodeString;
    function TextRunsXml(const AText: UnicodeString; ASkipFirstObject: Boolean;
      const AState: TFormattingState): UnicodeString;

  public
    constructor Create(ADoc: TDocument);
    procedure Build(Parts: TPackageParts);
  end;

function CellPrXml(AWidth: Double; ASides: TCellSides; ASpan: Integer = 1): UnicodeString;
const
  SideName: array[TCellSide] of UnicodeString = ('left', 'top', 'right', 'bottom');
var
  C: TCellSide;
begin
  Result := '<w:tcPr><w:tcW w:w="' + Twips(AWidth) + '" w:type="dxa"/>';
  if ASpan > 1 then
    Result := Result + '<w:gridSpan w:val="' + UnicodeString(IntToStr(ASpan)) + '"/>';
  Result := Result + '<w:tcBorders>';
  { Word's order: top, left (start), bottom, right (end). }
  for C in [csTop, csLeft, csBottom, csRight] do
    if C in ASides then
      Result := Result + '<w:' + SideName[C] + ' w:val="single" w:sz="4" w:space="0" w:color="000000"/>'
    else
      Result := Result + '<w:' + SideName[C] + ' w:val="nil"/>';
  Result := Result + '</w:tcBorders></w:tcPr>';
end;

{ Word's name of a page number style. }
function PageNumFormat(S: TPageNumStyle): UnicodeString;
begin
  case S of
    psLowerRoman: Result := 'lowerRoman';
    psUpperRoman: Result := 'upperRoman';
    psLowerLetter: Result := 'lowerLetter';
    psUpperLetter: Result := 'upperLetter';
  else
    Result := 'decimal';
  end;
end;

{ A horizontal line as Word's bottom border on the paragraph: its style,
  its thickness (in eighths of a point, 2 to 96) and the space above it.
  Where it goes across and how long it is are not written: a border runs
  between the paragraph's indents. }
function RuleBorderXml(const O: THorzLineOptions): UnicodeString;
const
  Val: array[TLineStyle] of UnicodeString = ('single', 'double', 'dashed', 'dotted',
    'thick', 'thick', 'thickThinSmallGap', 'thinThickSmallGap');
var
  T: Double;
  Space: Integer;
begin
  T := O.Thickness;
  if T <= 0 then
    T := StyleThickness(O.Style);
  if O.SpaceAbove >= 0 then
    Space := Min(31, Round(O.SpaceAbove))
  else
    Space := 1;
  Result := '<w:pBdr><w:bottom w:val="' + Val[O.Style] + '" w:sz="' +
    UnicodeString(IntToStr(Max(2, Min(96, Round(T * 8))))) + '" w:space="' +
    UnicodeString(IntToStr(Space)) + '" w:color="000000"/></w:pBdr>';
end;

constructor TDocxExporter.Create(ADoc: TDocument);
begin
  inherited Create;
  FDoc := ADoc;
  FDef := ADoc.Defaults;
end;

function TDocxExporter.AppXml: UnicodeString;
begin
  Result := XmlHead + '<Properties ' +
    'xmlns="http://schemas.openxmlformats.org/officeDocument/2006/extended-properties">' +
    '<Application>' + XmlEsc(UnicodeString(AppName + ' ' + AppVersion)) + '</Application></Properties>';
end;

procedure TDocxExporter.Build(Parts: TPackageParts);
var
  State: TFormattingState;
  I: Integer;
  M: TMemoryStream;
  Doc: UnicodeString;
begin
  FSections := DesignSections(FDoc);
  FEvenOdd := NeedsEvenPages(FSections);
  State := DefaultFormattingState(FDef);
  FPendingBreak := False;
  for I := 0 to FDoc.ParagraphCount - 1 do
    ExportParagraph(FDoc.Paragraphs[I], State);
  CloseTable;
  FTblTail := FTblTags;
  FTblTags := '';
  { The body first: it makes the header and footer parts it refers to. }
  Doc := DocumentXml;
  PutPart(Parts, 'word/document.xml', Doc);
  for I := 0 to High(FHdrParts) do
    PutPart(Parts, 'word/' + string(HeaderPartName(I)), FHdrParts[I].Xml);
  if Length(FNotes) > 0 then
    PutPart(Parts, 'word/footnotes.xml', FootnotesXml(False));
  if Length(FEndnotes) > 0 then
    PutPart(Parts, 'word/endnotes.xml', FootnotesXml(True));
  if Length(FNums) > 0 then
    PutPart(Parts, 'word/numbering.xml', NumberingXml);
  PutPart(Parts, '[Content_Types].xml', ContentTypesXml);
  PutPart(Parts, '_rels/.rels', PackageRelsXml);
  PutPart(Parts, 'word/styles.xml', StylesXml);
  PutPart(Parts, 'word/settings.xml', SettingsXml);
  PutPart(Parts, 'word/_rels/document.xml.rels', DocumentRelsXml);
  PutPart(Parts, 'docProps/core.xml', CoreXml);
  PutPart(Parts, 'docProps/app.xml', AppXml);
  for I := 0 to High(FPics) do
  begin
    M := TMemoryStream.Create;
    try
      if Length(FPics[I].Data) > 0 then
        M.WriteBuffer(FPics[I].Data[0], Length(FPics[I].Data));
      M.Position := 0;
      Parts.SetPart('word/' + string(PicturePath(I)), M);
    finally
      M.Free;
    end;
  end;
end;

procedure TDocxExporter.CloseCell;
begin
  if FCellOpen then
    FTblTags := FTblTags + '</w:tc>';
  FCellOpen := False;
end;

procedure TDocxExporter.CloseRow;
begin
  CloseCell;
  if not FRowOpen then
    Exit;
  while FRowCells < FTblCols do
  begin
    FTblTags := FTblTags + '<w:tc>' + CellPrXml(FTblDef.Widths[FRowCells], FTblDef.Lines) +
      '<w:p/></w:tc>';
    Inc(FRowCells);
  end;
  FTblTags := FTblTags + '</w:tr>';
  FRowOpen := False;
end;

procedure TDocxExporter.CloseTable;
begin
  if not FTblOpen then
    Exit;
  CloseRow;
  FTblTags := FTblTags + '</w:tbl>';
  FTblOpen := False;
end;

{ Newspaper columns of a section (Word balances the columns of a section
  that a continuous section break ends by itself). }
function TDocxExporter.ColumnsXml(const ACols: TColumnDef): UnicodeString;
begin
  if ACols.Count > 1 then
    Result := '<w:cols w:num="' + UnicodeString(IntToStr(ACols.Count)) + '" w:space="' +
      Twips(ACols.Gap) + '"/>'
  else
    Result := '';
end;

{ The paragraphs of a header's, footer's own document. }
function TDocxExporter.ContentParasXml(ADoc: TDocument; const AFirstRun: UnicodeString): UnicodeString;
var
  SavedParas: array of TDxOutPara;
  SavedBreak, SavedIn, SavedPage: Boolean;
  SavedNote: TFootnoteElement;
  SavedKeepT, SavedKeepN, SavedRule: Boolean;
  SavedStyle: IParagraphStyle;
  SavedStyleSet: TFormattingProperties;
  SavedList: TListCounters;
  SavedFmt: TFormattingState;
  State: TFormattingState;
  I: Integer;
  SavedTblOpen, SavedRowOpen, SavedCellOpen: Boolean;
  SavedTblCols, SavedRowCells: Integer;
  SavedTblDef: TTableDef;
  SavedTblTags: UnicodeString;
begin
  { The content's tables are its own: the text being written (a footnote is
    written while its paragraph is) keeps its table state. }
  SavedTblOpen := FTblOpen;
  SavedRowOpen := FRowOpen;
  SavedCellOpen := FCellOpen;
  SavedTblCols := FTblCols;
  SavedRowCells := FRowCells;
  SavedTblDef := FTblDef;
  SavedTblTags := FTblTags;
  FTblOpen := False;
  FRowOpen := False;
  FCellOpen := False;
  FTblTags := '';
  SavedParas := FParas;
  SavedBreak := FPendingBreak;
  SavedIn := FInHeader;
  SavedList := FListNo;
  SavedFmt := FParaFmt;
  SavedPage := FFirstIsPage;
  SavedNote := FPendingNote;
  SavedKeepT := FKeepTogether;
  SavedKeepN := FKeepNext;
  SavedRule := FHasRule;
  SavedStyle := FParaStyle;
  SavedStyleSet := FStyleSet;
  FParas := nil;
  FPendingBreak := False;
  FInHeader := True;
  FFirstIsPage := False;
  FPendingNote := nil;
  ResetListCounters(FListNo);
  try
    State := DefaultFormattingState(ADoc.Defaults);
    for I := 0 to ADoc.ParagraphCount - 1 do
      ExportParagraph(ADoc.Paragraphs[I], State);
    Result := '';
    for I := 0 to High(FParas) do
      if I = 0 then
        Result := Result + FParas[I].Before + '<w:p><w:pPr>' + FParas[I].PPr + '</w:pPr>' +
          AFirstRun + FParas[I].Content + '</w:p>'
      else
        Result := Result + FParas[I].Before + '<w:p><w:pPr>' + FParas[I].PPr + '</w:pPr>' +
          FParas[I].Content + '</w:p>';
    { A table at the end: Word wants a paragraph after it. }
    if FTblOpen then
    begin
      CloseTable;
      Result := Result + FTblTags + '<w:p/>';
      FTblTags := '';
    end;
  finally
    FTblOpen := SavedTblOpen;
    FRowOpen := SavedRowOpen;
    FCellOpen := SavedCellOpen;
    FTblCols := SavedTblCols;
    FRowCells := SavedRowCells;
    FTblDef := SavedTblDef;
    FTblTags := SavedTblTags;
    FParas := SavedParas;
    FPendingBreak := SavedBreak;
    FInHeader := SavedIn;
    FFirstIsPage := SavedPage;
    FPendingNote := SavedNote;
    FKeepTogether := SavedKeepT;
    FKeepNext := SavedKeepN;
    FHasRule := SavedRule;
    FParaStyle := SavedStyle;
    FStyleSet := SavedStyleSet;
    FListNo := SavedList;
    FParaFmt := SavedFmt;
  end;
end;

function TDocxExporter.ContentTypesXml: UnicodeString;
const
  Ooxml = 'application/vnd.openxmlformats-officedocument.';
var
  HeaderTypes, NoteType: UnicodeString;
  I: Integer;
begin
  NoteType := '';
  if Length(FNotes) > 0 then
    NoteType := '<Override PartName="/word/footnotes.xml" ContentType="' + Ooxml +
      'wordprocessingml.footnotes+xml"/>';
  if Length(FEndnotes) > 0 then
    NoteType := NoteType + '<Override PartName="/word/endnotes.xml" ContentType="' + Ooxml +
      'wordprocessingml.endnotes+xml"/>';
  if Length(FNums) > 0 then
    NoteType := NoteType + '<Override PartName="/word/numbering.xml" ContentType="' + Ooxml +
      'wordprocessingml.numbering+xml"/>';
  HeaderTypes := '';
  for I := 0 to High(FHdrParts) do
    if FHdrParts[I].Footer then
      HeaderTypes := HeaderTypes + '<Override PartName="/word/' + HeaderPartName(I) +
        '" ContentType="' + Ooxml + 'wordprocessingml.footer+xml"/>'
    else
      HeaderTypes := HeaderTypes + '<Override PartName="/word/' + HeaderPartName(I) +
        '" ContentType="' + Ooxml + 'wordprocessingml.header+xml"/>';
  Result := XmlHead +
    '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">' +
    '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>' +
    '<Default Extension="xml" ContentType="application/xml"/>' +
    '<Default Extension="png" ContentType="image/png"/>' +
    '<Default Extension="jpg" ContentType="image/jpeg"/>' +
    '<Override PartName="/word/document.xml" ContentType="' + Ooxml +
    'wordprocessingml.document.main+xml"/>' +
    '<Override PartName="/word/styles.xml" ContentType="' + Ooxml + 'wordprocessingml.styles+xml"/>' +
    '<Override PartName="/word/settings.xml" ContentType="' + Ooxml + 'wordprocessingml.settings+xml"/>' +
    '<Override PartName="/docProps/core.xml" ' +
    'ContentType="application/vnd.openxmlformats-package.core-properties+xml"/>' +
    '<Override PartName="/docProps/app.xml" ContentType="' + Ooxml + 'extended-properties+xml"/>' +
    HeaderTypes + NoteType + '</Types>';
end;

function TDocxExporter.CoreXml: UnicodeString;
begin
  Result := XmlHead + '<cp:coreProperties ' +
    'xmlns:cp="http://schemas.openxmlformats.org/package/2006/metadata/core-properties" ' +
    'xmlns:dc="http://purl.org/dc/elements/1.1/" xmlns:dcterms="http://purl.org/dc/terms/" ' +
    'xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance">' +
    '<dc:title>' + XmlEsc(FDoc.Title) + '</dc:title></cp:coreProperties>';
end;

function TDocxExporter.DocumentRelsXml: UnicodeString;
var
  I: Integer;
begin
  Result := XmlHead + '<Relationships xmlns="' + NsPkgRel + '">' +
    '<Relationship Id="rId1" Type="' + RelBase + 'styles" Target="styles.xml"/>' +
    '<Relationship Id="rId2" Type="' + RelBase + 'settings" Target="settings.xml"/>';
  for I := 0 to High(FPics) do
    Result := Result + '<Relationship Id="rId' + UnicodeString(IntToStr(I + FirstPictureRel)) +
      '" Type="' + RelBase + 'image" Target="' + PicturePath(I) + '"/>';
  for I := 0 to High(FHdrParts) do
    if FHdrParts[I].Footer then
      Result := Result + '<Relationship Id="' + HeaderRel(I) + '" Type="' + RelBase +
        'footer" Target="' + HeaderPartName(I) + '"/>'
    else
      Result := Result + '<Relationship Id="' + HeaderRel(I) + '" Type="' + RelBase +
        'header" Target="' + HeaderPartName(I) + '"/>';
  if Length(FNotes) > 0 then
    Result := Result + '<Relationship Id="rIdNotes" Type="' + RelBase +
      'footnotes" Target="footnotes.xml"/>';
  if Length(FEndnotes) > 0 then
    Result := Result + '<Relationship Id="rIdEndnotes" Type="' + RelBase +
      'endnotes" Target="endnotes.xml"/>';
  if Length(FNums) > 0 then
    Result := Result + '<Relationship Id="rIdNumbering" Type="' + RelBase +
      'numbering" Target="numbering.xml"/>';
  Result := Result + '</Relationships>';
end;

{ A section ends with the paragraph before one whose page setup differs; its
  properties go in that paragraph's properties, the last section's after
  the last paragraph. }
function TDocxExporter.DocumentXml: UnicodeString;
var
  SB: TUnicodeStringBuilder;
  I, K, SecStart: Integer;
  PPr: UnicodeString;
  NewPaper, NewDesign, NewCols, SecContinuous: Boolean;

  { The properties of the Word section of paragraphs AFirst..ALast; the
    columns go in before its end. }
  function WordSection(AFirst, ALast: Integer; AContinuous: Boolean): UnicodeString;
  var
    D: Integer;
  begin
    D := -1;
    if Length(FSections) = 0 then
      Result := SectionXml(FParas[ALast].Setup, -1, False, AContinuous)
    else
    begin
      D := SectionOfParagraph(FSections, AFirst);
      Result := SectionXml(FParas[ALast].Setup, D, FSections[D].Paragraph = AFirst, AContinuous);
    end;
    Insert(ColumnsXml(FParas[ALast].Cols), Result,
      Pos(UnicodeString('</w:sectPr>'), Result));
    { A first page of its own (a suppress code there): a title page, after
      the columns in w:sectPr's order. }
    if D >= 0 then
      if FSections[D].HasFirst and (FSections[D].Paragraph = AFirst) then
        Insert(UnicodeString('<w:titlePg/>'), Result, Pos(UnicodeString('</w:sectPr>'), Result));
  end;

begin
  SB := TUnicodeStringBuilder.Create;
  try
    SB.Append(UnicodeString(XmlHead + '<w:document xmlns:w="' + NsW + '" xmlns:r="' + NsR +
      '" xmlns:wp="' + NsWp + '" xmlns:a="' + NsA + '" xmlns:pic="' + NsPic + '"><w:body>'));
    { A Word section ends before a paragraph whose paper differs (a new
      page) or that begins a design section (continuous). }
    SecStart := 0;
    SecContinuous := False;
    for I := 0 to High(FParas) do
    begin
      PPr := FParas[I].PPr;
      { (No section ends inside a table.) }
      if (I < High(FParas)) and not FParas[I].InTbl and not FParas[I + 1].InTbl then
      begin
        NewPaper := not PageSetupEquals(FParas[I].Setup, FParas[I + 1].Setup);
        NewDesign := (Length(FSections) > 0) and StartsSection(FSections, I + 1);
        NewCols := not ColumnDefEquals(FParas[I].Cols, FParas[I + 1].Cols);
        if NewPaper or NewDesign or NewCols then
        begin
          PPr := PPr + WordSection(SecStart, I, SecContinuous);
          SecStart := I + 1;
          { A section that only changes the columns goes on on the same page. }
          SecContinuous := NewCols and not NewPaper;
        end;
      end;
      { The section break is the page break of a paragraph that begins a
        section. }
      if (I > 0) and (I = SecStart) and not SecContinuous then
      begin
        K := Pos(UnicodeString('<w:pageBreakBefore/>'), PPr);
        if K > 0 then
          Delete(PPr, K, Length('<w:pageBreakBefore/>'));
      end;
      SB.Append(FParas[I].Before);
      SB.Append(UnicodeString('<w:p><w:pPr>')).Append(PPr).Append(UnicodeString('</w:pPr>')).
        Append(FParas[I].Content).Append(UnicodeString('</w:p>'));
    end;
    if FTblTail <> '' then
      SB.Append(FTblTail).Append(UnicodeString('<w:p/>'));   { Word wants a paragraph after a table }
    SB.Append(WordSection(SecStart, High(FParas), SecContinuous));
    SB.Append(UnicodeString('</w:body></w:document>'));
    Result := SB.ToString;
  finally
    SB.Free;
  end;
end;

{ A run drawing the picture the state holds. }
function TDocxExporter.DrawingXml(const AState: TFormattingState): UnicodeString;
const
  HName: array[TImageHPos] of UnicodeString = ('left', 'center', 'right');
  VName: array[TImageVPos] of UnicodeString = ('top', 'center', 'bottom');
var
  Wd, Ht: Double;
  Id, Ext, Graphic: UnicodeString;
begin
  Result := '';
  if FInHeader then
    Exit;                    { a header part would need relations of its own }
  if not PictureFrameSize(AState, FParaFmt, Wd, Ht) then
    Exit;
  Inc(FDrawCount);
  Id := UnicodeString(IntToStr(FDrawCount));
  Ext := 'cx="' + Emu(Wd) + '" cy="' + Emu(Ht) + '"';
  Graphic :=
    '<wp:docPr id="' + Id + '" name="Picture ' + Id + '"/>' +
    '<wp:cNvGraphicFramePr><a:graphicFrameLocks noChangeAspect="1"/></wp:cNvGraphicFramePr>' +
    '<a:graphic><a:graphicData uri="' + NsPic + '"><pic:pic>' +
    '<pic:nvPicPr><pic:cNvPr id="' + Id + '" name="Picture ' + Id + '"/><pic:cNvPicPr/></pic:nvPicPr>' +
    '<pic:blipFill><a:blip r:embed="rId' +
    UnicodeString(IntToStr(PictureIndex(AState.Image) + FirstPictureRel)) +
    '"/><a:stretch><a:fillRect/></a:stretch></pic:blipFill>' +
    '<pic:spPr><a:xfrm><a:off x="0" y="0"/><a:ext ' + Ext + '/></a:xfrm>' +
    '<a:prstGeom prst="rect"><a:avLst/></a:prstGeom></pic:spPr>' +
    '</pic:pic></a:graphicData></a:graphic>';
  if AState.ImagePlace.Anchor = iaPage then
    Result := '<wp:anchor distT="0" distB="0" distL="0" distR="0" simplePos="0" relativeHeight="' +
      Id + '" behindDoc="1" locked="0" layoutInCell="1" allowOverlap="1">' +
      '<wp:simplePos x="0" y="0"/>' +
      '<wp:positionH relativeFrom="margin"><wp:align>' + HName[AState.ImagePlace.HPos] +
      '</wp:align></wp:positionH>' +
      '<wp:positionV relativeFrom="margin"><wp:align>' + VName[AState.ImagePlace.VPos] +
      '</wp:align></wp:positionV>' +
      '<wp:extent ' + Ext + '/><wp:effectExtent l="0" t="0" r="0" b="0"/><wp:wrapNone/>' +
      Graphic + '</wp:anchor>'
  else if AState.ImagePlace.Anchor = iaFloat then
  begin
    { Against the column's edge at the paragraph's top, the text wrapping on
      the other side, FloatGapPt from it. }
    if AState.ImagePlace.HPos = ihRight then
      Result := '<wp:anchor distT="0" distB="' + Emu(FloatGapPt) + '" distL="' + Emu(FloatGapPt) +
        '" distR="0"'
    else
      Result := '<wp:anchor distT="0" distB="' + Emu(FloatGapPt) + '" distL="0" distR="' +
        Emu(FloatGapPt) + '"';
    Result := Result + ' simplePos="0" relativeHeight="' + Id +
      '" behindDoc="0" locked="0" layoutInCell="1" allowOverlap="0">' +
      '<wp:simplePos x="0" y="0"/>' +
      '<wp:positionH relativeFrom="column"><wp:align>' + HName[AState.ImagePlace.HPos] +
      '</wp:align></wp:positionH>' +
      '<wp:positionV relativeFrom="paragraph"><wp:posOffset>0</wp:posOffset></wp:positionV>' +
      '<wp:extent ' + Ext + '/><wp:effectExtent l="0" t="0" r="0" b="0"/>';
    if AState.ImagePlace.HPos = ihRight then
      Result := Result + '<wp:wrapSquare wrapText="left"/>'
    else
      Result := Result + '<wp:wrapSquare wrapText="right"/>';
    Result := Result + Graphic + '</wp:anchor>';
  end
  else
    Result := '<wp:inline distT="0" distB="0" distL="0" distR="0">' +
      '<wp:extent ' + Ext + '/><wp:effectExtent l="0" t="0" r="0" b="0"/>' +
      Graphic + '</wp:inline>';
  Result := '<w:r>' + RunPropsXml(AState) + '<w:drawing>' + Result + '</w:drawing></w:r>';
end;

procedure TDocxExporter.ExportParagraph(P: TParagraph; var AState: TFormattingState);
var
  Fmt, Probe: TFormattingState;
  EI: Integer;
  RTL, SawText, HasContent, BreakHere, BreakPending, PendingMark: Boolean;
  Content: TUnicodeStringBuilder;
  E: TInlineElement;
  Para: TDxOutPara;
  Marker: UnicodeString;
  ItemStyle: TListStyle;
  ItemScheme: TNumberScheme;
  ItemLevel, AbsId: Integer;
  MarkState: TFormattingState;
  TblTags: UnicodeString;
  TblIn: Boolean;
begin
  { Table structure first (a footnote's text, written further on, uses this
    exporter too, with table state of its own: see ContentParasXml). }
  TblTags := TableCodes(P);
  TblIn := FTblOpen;
  { Paragraph formatting: the state at the start with the paragraph-level
    codes anywhere inside applied. }
  Fmt := AState;
  for EI := 0 to P.Count - 1 do
    if IsParagraphCode(P[EI].Kind) then
      ApplyElement(Fmt, P[EI]);
  { A horizontal line code makes a border under the paragraph. }
  FHasRule := False;
  for EI := 0 to P.Count - 1 do
    if P[EI].Kind = ikHorzLine then
    begin
      FHasRule := True;
      FRuleOpt := THorzLineElement(P[EI]).Options;
    end;
  { Direction, as the layout takes it: in force at the first text. }
  Probe := AState;
  FKeepTogether := AState.BlockProtect;
  SawText := False;
  RTL := False;
  for EI := 0 to P.Count - 1 do
  begin
    E := P[EI];
    if E.Kind = ikText then
    begin
      if not SawText then
      begin
        RTL := Probe.Direction = tdRTL;
        SawText := True;
      end;
    end
    else if not (E.Kind in [ikPageBreak, ikColumnBreak]) then
    begin
      ApplyElement(Probe, E);
      if Probe.BlockProtect then
        FKeepTogether := True;
    end;
  end;
  if not SawText then
    RTL := Probe.Direction = tdRTL;
  { Block protect: the nearest the other program has is keeping the
    paragraph's lines together, and with the next one when the protection
    goes on into it. }
  FKeepNext := Probe.BlockProtect;
  { A list item gets a hanging indent; it is a Word list item, or in a
    header, footer or note its marker and a tab written as text. }
  ItemStyle := Fmt.ListStyle;
  ItemScheme := Fmt.ListScheme;
  ItemLevel := Max(1, Min(MaxListLevel, Fmt.ListLevel));
  Marker := FlattenListItem(FListNo, P, Fmt, RTL, True);
  FNumPr := '';
  if not FInHeader then
  begin
    if ItemStyle = lsNone then
      FillChar(FCurNum, SizeOf(FCurNum), 0)       { the next list starts again }
    else if ItemStyle in [lsBullet, lsNumber] then
    begin
      if ItemStyle = lsBullet then
        AbsId := 3
      else
        AbsId := Ord(ItemScheme);
      FNumPr := '<w:numPr><w:ilvl w:val="' + UnicodeString(IntToStr(ItemLevel - 1)) +
        '"/><w:numId w:val="' + UnicodeString(IntToStr(ListNumId(AbsId, ItemLevel))) +
        '"/></w:numPr>';
      Marker := '';
    end;
  end;
  FParaFmt := Fmt;
  { The paragraph's style: the first [STYLE] code before its text. }
  FParaStyle := nil;
  FStyleSet := [];
  for EI := 0 to P.Count - 1 do
    if not P[EI].IsCode then
      Break
    else if P[EI].Kind = ikStyle then
    begin
      FParaStyle := TStyleElement(P[EI]).Style;
      StyleState(FParaStyle, FDef, FStyleSet);
      FStyleSet := FStyleSet * StyleTextProperties;
      Break;
    end;

  BreakHere := FPendingBreak;
  FPendingBreak := False;
  BreakPending := False;
  PendingMark := False;
  HasContent := False;
  Content := TUnicodeStringBuilder.Create;
  try
    if Marker <> '' then
    begin
      MarkState := AState;
      MarkState.Underline := False;
      MarkState.Superscript := False;
      Content.Append(TextRunsXml(Marker + #9, False, MarkState));
      HasContent := True;
    end;
    for EI := 0 to P.Count - 1 do
    begin
      E := P[EI];
      case E.Kind of
        ikText:
          begin
            if BreakPending then
            begin
              if HasContent then
                Content.Append(UnicodeString('<w:r><w:br w:type="page"/></w:r>'))
              else
                BreakHere := True;
              BreakPending := False;
            end;
            Content.Append(TextRunsXml(TTextElement(E).Text, PendingMark, AState));
            PendingMark := False;
            FFirstIsPage := False;
            FPendingNote := nil;
            HasContent := True;
          end;
        ikPageBreak:
          BreakPending := True;
        ikColumnBreak:
          begin
            Content.Append(UnicodeString('<w:r><w:br w:type="column"/></w:r>'));
            HasContent := True;
          end;
        ikFootnote:
          begin
            PendingMark := True;
            FFirstIsPage := False;
            if FInHeader then
              FPendingNote := nil      { no notes inside headers or notes }
            else
              FPendingNote := TFootnoteElement(E);
          end;
        ikPageNumber:
          begin
            PendingMark := True;
            FFirstIsPage := True;
            FPendingNote := nil;
          end;
      else
        ApplyElement(AState, E);
      end;
    end;
    if BreakPending then
      FPendingBreak := True;
    Para.Content := Content.ToString;
  finally
    Content.Free;
  end;
  Para.PPr := ParaPropsXml(Fmt, AState, RTL, BreakHere);
  FNumPr := '';
  FParaStyle := nil;
  FStyleSet := [];
  Para.Setup := Fmt.PageSetup;
  Para.Cols := Fmt.Columns;
  Para.Before := TblTags;
  Para.InTbl := TblIn;
  SetLength(FParas, Length(FParas) + 1);
  FParas[High(FParas)] := Para;
  EndParagraph(AState);
end;

{ The font, for the Latin, East Asian and complex-script slots alike; only
  when it differs from the document default, unless AAll. }
function TDocxExporter.FontXml(const AFamily: UnicodeString; AAll: Boolean): UnicodeString;
var
  F: UnicodeString;
begin
  Result := '';
  if AAll or (AFamily <> FDef.FontFamily) then
  begin
    F := XmlEsc(AFamily);
    Result := '<w:rFonts w:ascii="' + F + '" w:hAnsi="' + F + '" w:eastAsia="' + F +
      '" w:cs="' + F + '"/>';
  end;
end;

{ footnotes.xml or endnotes.xml, with Word's separator (-1) and
  continuation separator (0) notes. }
function TDocxExporter.FootnotesXml(AEndnotes: Boolean): UnicodeString;
var
  I: Integer;
  Tag: UnicodeString;
begin
  if AEndnotes then Tag := 'endnote' else Tag := 'footnote';
  Result := XmlHead + '<w:' + Tag + 's xmlns:w="' + NsW + '" xmlns:r="' + NsR + '">' +
    '<w:' + Tag + ' w:type="separator" w:id="-1"><w:p><w:pPr><w:spacing w:after="0" ' +
    'w:line="240" w:lineRule="auto"/></w:pPr><w:r><w:separator/></w:r></w:p></w:' + Tag + '>' +
    '<w:' + Tag + ' w:type="continuationSeparator" w:id="0"><w:p><w:pPr><w:spacing w:after="0" ' +
    'w:line="240" w:lineRule="auto"/></w:pPr><w:r><w:continuationSeparator/></w:r></w:p></w:' + Tag + '>';
  if AEndnotes then
    for I := 0 to High(FEndnotes) do
      Result := Result + FEndnotes[I]
  else
    for I := 0 to High(FNotes) do
      Result := Result + FNotes[I];
  Result := Result + '</w:' + Tag + 's>';
end;

{ The part (index into FHdrParts) for a header or footer look, made once. }
function TDocxExporter.HeaderPart(const ALook: TPageLook; AFooter: Boolean): Integer;
var
  Key: string;
  I: Integer;
begin
  Key := LookKey(ALook, AFooter);
  for I := 0 to High(FHdrParts) do
    if (FHdrParts[I].Footer = AFooter) and (FHdrParts[I].Key = Key) then
      Exit(I);
  SetLength(FHdrParts, Length(FHdrParts) + 1);
  Result := High(FHdrParts);
  FHdrParts[Result].Key := Key;
  FHdrParts[Result].Footer := AFooter;
  FHdrParts[Result].Xml := HeaderPartXml(ALook, AFooter);
end;

function TDocxExporter.HeaderPartName(AIndex: Integer): UnicodeString;
begin
  if FHdrParts[AIndex].Footer then
    Result := 'footer' + UnicodeString(IntToStr(AIndex + 1)) + '.xml'
  else
    Result := 'header' + UnicodeString(IntToStr(AIndex + 1)) + '.xml';
end;

function TDocxExporter.HeaderPartXml(const ALook: TPageLook; AFooter: Boolean): UnicodeString;
const
  Jc: array[TPageNumPosition] of UnicodeString = ('', 'left', 'center', 'right', '',
    'left', 'center', 'right', '');
var
  List: THeaderFooterArray;
  Body, Num: UnicodeString;
  I: Integer;
  HasNum: Boolean;
begin
  if AFooter then
  begin
    List := ALook.Footers;
    HasNum := NumberAtBottom(ALook.NumPos);
  end
  else
  begin
    List := ALook.Headers;
    HasNum := NumberAtTop(ALook.NumPos);
  end;
  Body := '';
  for I := 0 to High(List) do
    Body := Body + ContentParasXml(List[I].Content);
  Num := '';
  if HasNum then
    Num := '<w:p><w:pPr><w:spacing w:before="0" w:after="0"/><w:jc w:val="' + Jc[ALook.NumPos] +
      '"/></w:pPr><w:fldSimple w:instr=" PAGE "><w:r><w:t>1</w:t></w:r></w:fldSimple></w:p>';
  { The number goes nearest the edge: above a header's text, below a
    footer's. }
  if AFooter then
    Body := Body + Num
  else
    Body := Num + Body;
  if Body = '' then
    Body := '<w:p/>';
  if AFooter then
    Result := XmlHead + '<w:ftr xmlns:w="' + NsW + '" xmlns:r="' + NsR + '">' + Body + '</w:ftr>'
  else
    Result := XmlHead + '<w:hdr xmlns:w="' + NsW + '" xmlns:r="' + NsR + '">' + Body + '</w:hdr>';
end;

function TDocxExporter.HeaderRel(AIndex: Integer): UnicodeString;
begin
  Result := 'rId' + UnicodeString(IntToStr(FirstPictureRel + Length(FPics) + AIndex));
end;

{ The w:num for an item at ALevel of abstract list AAbs whose number (after
  FListNo has counted it) is OpenWP's: the one in use when Word, counting
  on in it, shows the same (for Legal numbers, the levels above too), else
  a new one starting where OpenWP is.  Word (and LibreOffice) start a
  level that has not been used since a level above it was at its start
  value, and an item below a level not yet used starts that level too: it
  shows its start value, and its next item counts on from there. }
function TDocxExporter.ListNumId(AAbs, ALevel: Integer): Integer;
var
  N, K, L, Shown: Integer;
  Ok: Boolean;
begin
  L := ALevel - 1;
  N := FCurNum[AAbs];
  Ok := N > 0;
  if Ok and (AAbs <> 3) then
    with FNums[N - 1] do
    begin
      if Used[L] then
        Ok := Count[L] + 1 = FListNo.N[ALevel]
      else
        Ok := Starts[L] = FListNo.N[ALevel];
      if Ok and (AAbs = Ord(nsLegal)) then
        for K := 0 to L - 1 do
        begin
          if Used[K] then
            Shown := Count[K]
          else
            Shown := Starts[K];
          if Shown <> Max(1, FListNo.N[K + 1]) then
            Ok := False;
        end;
    end;
  if not Ok then
  begin
    N := Length(FNums) + 1;
    SetLength(FNums, N);
    with FNums[N - 1] do
    begin
      Abs := AAbs;
      for K := 0 to 8 do
      begin
        Starts[K] := 1;
        Count[K] := 0;
        Used[K] := False;
      end;
      if AAbs <> 3 then
        for K := 0 to L do
          if K = L then
            Starts[K] := Max(1, FListNo.N[ALevel])
          else if AAbs = Ord(nsLegal) then
            Starts[K] := Max(1, FListNo.N[K + 1])      { shown as it is }
          else
            Starts[K] := FListNo.N[K + 1];             { not shown: the count so far }
    end;
    FCurNum[AAbs] := N;
  end;
  with FNums[N - 1] do
  begin
    if Used[L] then
      Inc(Count[L])
    else
    begin
      Used[L] := True;
      Count[L] := Starts[L];
    end;
    for K := 0 to L - 1 do
      if not Used[K] then
      begin
        Used[K] := True;
        Count[K] := Starts[K];
      end;
    for K := L + 1 to 8 do
      Used[K] := False;
  end;
  Result := N;
end;

{ The reference to a footnote or endnote in the text (its number, raised),
  the note itself kept for footnotes.xml or endnotes.xml. }
function TDocxExporter.NoteRefXml(ANote: TFootnoteElement; const ARPr: UnicodeString): UnicodeString;
var
  Id, Tag, Mark: UnicodeString;
begin
  if ANote.Endnote then
  begin
    Tag := 'endnote';
    SetLength(FEndnotes, Length(FEndnotes) + 1);
    Id := UnicodeString(IntToStr(Length(FEndnotes)));
  end
  else
  begin
    Tag := 'footnote';
    SetLength(FNotes, Length(FNotes) + 1);
    Id := UnicodeString(IntToStr(Length(FNotes)));
  end;
  Mark := '<w:r><w:rPr><w:vertAlign w:val="superscript"/></w:rPr><w:' + Tag + 'Ref/></w:r>' +
    '<w:r><w:t xml:space="preserve"> </w:t></w:r>';
  Mark := '<w:' + Tag + ' w:id="' + Id + '">' + ContentParasXml(ANote.Content, Mark) +
    '</w:' + Tag + '>';
  if ANote.Endnote then
    FEndnotes[High(FEndnotes)] := Mark
  else
    FNotes[High(FNotes)] := Mark;
  Result := '<w:r><w:rPr><w:vertAlign w:val="superscript"/></w:rPr><w:' + Tag +
    'Reference w:id="' + Id + '"/></w:r>';
end;

{ word/numbering.xml: for every w:num an abstract list of its own (Word and
  LibreOffice join lists that share one, whatever their start overrides),
  with OpenWP's formats, indents and the list's start values for every
  level (markers neither underlined nor raised), then the w:num elements. }
function TDocxExporter.NumberingXml: UnicodeString;
const
  FmtName: array[TListNumKind] of UnicodeString = ('decimal', 'lowerLetter', 'upperLetter',
    'lowerRoman', 'upperRoman');
var
  A, I, K, N: Integer;
  Scheme: TNumberScheme;
  Kind: TListNumKind;
  Pre, Suf, Fmt, Txt: UnicodeString;
  Dummy: TListCounters;
  SB: TUnicodeStringBuilder;
begin
  ResetListCounters(Dummy);
  SB := TUnicodeStringBuilder.Create;
  try
    SB.Append(XmlHead + '<w:numbering xmlns:w="' + NsW + '">');
    for N := 0 to High(FNums) do
    begin
      A := FNums[N].Abs;
      SB.Append('<w:abstractNum w:abstractNumId="' + UnicodeString(IntToStr(N + 1)) +
        '"><w:multiLevelType w:val="multilevel"/>');
      if A = 3 then
        Scheme := nsParagraph
      else
        Scheme := TNumberScheme(A);
      for I := 1 to MaxListLevel do
      begin
        if A = 3 then
        begin
          Fmt := 'bullet';
          Txt := ListMarkerText(lsBullet, nsParagraph, I, Dummy);
        end
        else if Scheme = nsLegal then
        begin
          Fmt := 'decimal';
          Txt := '';
          for K := 1 to I do
          begin
            if K > 1 then
              Txt := Txt + '.';
            Txt := Txt + '%' + UnicodeString(IntToStr(K));
          end;
        end
        else
        begin
          ListLevelFormat(Scheme, I, Kind, Pre, Suf);
          Fmt := FmtName[Kind];
          Txt := Pre + '%' + UnicodeString(IntToStr(I)) + Suf;
        end;
        SB.Append('<w:lvl w:ilvl="' + UnicodeString(IntToStr(I - 1)) +
          '"><w:start w:val="' + UnicodeString(IntToStr(FNums[N].Starts[I - 1])) +
          '"/><w:numFmt w:val="' + Fmt + '"/><w:lvlText w:val="' +
          XmlEsc(Txt) + '"/><w:lvlJc w:val="left"/><w:pPr><w:ind w:left="' +
          Twips(ListTextIndent(I)) + '" w:hanging="' +
          Twips(ListTextIndent(I) - ListMarkerIndent(I, Scheme)) +
          '"/></w:pPr><w:rPr><w:u w:val="none"/><w:vertAlign w:val="baseline"/></w:rPr></w:lvl>');
      end;
      SB.Append('</w:abstractNum>');
    end;
    for N := 0 to High(FNums) do
      SB.Append('<w:num w:numId="' + UnicodeString(IntToStr(N + 1)) + '"><w:abstractNumId w:val="' +
        UnicodeString(IntToStr(N + 1)) + '"/></w:num>');
    SB.Append('</w:numbering>');
    Result := SB.ToString;
  finally
    SB.Free;
  end;
end;

{ ---- tables ---- }

procedure TDocxExporter.OpenTable(const ADef: TTableDef);
var
  K: Integer;
  Total: Double;
begin
  CloseTable;
  FTblDef := ADef;
  FTblCols := Length(ADef.Widths);
  Total := 0;
  for K := 0 to High(ADef.Widths) do
    Total := Total + ADef.Widths[K];
  FTblTags := FTblTags + '<w:tbl><w:tblPr><w:tblW w:w="' + Twips(Total) +
    '" w:type="dxa"/><w:tblLayout w:type="fixed"/><w:tblCellMar>' +
    '<w:top w:w="60" w:type="dxa"/><w:left w:w="120" w:type="dxa"/>' +
    '<w:bottom w:w="60" w:type="dxa"/><w:right w:w="120" w:type="dxa"/>' +
    '</w:tblCellMar></w:tblPr><w:tblGrid>';
  for K := 0 to High(ADef.Widths) do
    FTblTags := FTblTags + '<w:gridCol w:w="' + Twips(ADef.Widths[K]) + '"/>';
  FTblTags := FTblTags + '</w:tblGrid>';
  FTblOpen := True;
  FRowOpen := False;
  FCellOpen := False;
  FRowCells := 0;
end;

function TDocxExporter.PackageRelsXml: UnicodeString;
begin
  Result := XmlHead + '<Relationships xmlns="' + NsPkgRel + '">' +
    '<Relationship Id="rId1" Type="' + RelBase + 'officeDocument" Target="word/document.xml"/>' +
    '<Relationship Id="rId2" Type="http://schemas.openxmlformats.org/package/2006/relationships/' +
    'metadata/core-properties" Target="docProps/core.xml"/>' +
    '<Relationship Id="rId3" Type="' + RelBase + 'extended-properties" Target="docProps/app.xml"/>' +
    '</Relationships>';
end;

{ w:spacing for a paragraph's spacing: a fixed line height ([Line Height])
  is Word's "exactly", the height times the line spacing (12 points double
  spaced is exactly 24); otherwise a multiple of single spacing. }
function SpacingXml(const AFmt: TFormattingState): UnicodeString;
begin
  Result := '<w:spacing w:before="' + Twips(AFmt.SpaceBefore) + '" w:after="' +
    Twips(AFmt.SpaceAfter) + '" w:line="';
  if AFmt.LineHeight > 0 then
    Result := Result + UnicodeString(IntToStr(Round(AFmt.LineHeight * AFmt.LineSpacing * 20))) +
      '" w:lineRule="exact"/>'
  else
    Result := Result + UnicodeString(IntToStr(Round(AFmt.LineSpacing * 240))) +
      '" w:lineRule="auto"/>';
end;

{ A paragraph style as Word keeps it: what its codes set on top of Normal,
  and the outline level of a heading (which Word's navigation pane and
  tables of contents go by).  A renamed built-in style keeps Word's name,
  so Word still knows it, with the new name as an alias. }
function TDocxExporter.ParagraphStyleXml(const AStyle: IParagraphStyle): UnicodeString;
var
  S: TFormattingState;
  Props: TFormattingProperties;
  PPr, Jc: UnicodeString;
  Saved: TFormattingProperties;
  Level: Integer;
begin
  S := StyleState(AStyle, FDef, Props);
  Result := '<w:style w:type="paragraph"';
  if not AStyle.Builtin then
    Result := Result + ' w:customStyle="1"';
  Result := Result + ' w:styleId="' + XmlEsc(WordStyleId(AStyle)) + '"><w:name w:val="' +
    XmlEsc(WordStyleName(AStyle)) + '"/>';
  if WordStyleName(AStyle) <> AStyle.Name then
    Result := Result + '<w:aliases w:val="' + XmlEsc(AStyle.Name) + '"/>';
  Result := Result + '<w:basedOn w:val="Normal"/><w:next w:val="Normal"/><w:qFormat/>';
  PPr := '';
  Level := OutlineLevelOf(AStyle);
  if Level > 0 then
    PPr := PPr + '<w:keepNext/>';
  if (fpSpacing in Props) or (fpLineHeight in Props) then
    PPr := PPr + SpacingXml(S);
  if fpIndents in Props then
  begin
    PPr := PPr + '<w:ind w:left="' + Twips(S.LeftIndent) + '" w:right="' + Twips(S.RightIndent) + '"';
    if S.FirstLineIndent < 0 then
      PPr := PPr + ' w:hanging="' + Twips(-S.FirstLineIndent) + '"/>'
    else
      PPr := PPr + ' w:firstLine="' + Twips(S.FirstLineIndent) + '"/>';
  end;
  if fpAlignment in Props then
  begin
    case S.Alignment of
      paCenter: Jc := 'center';
      paJustify: Jc := 'both';
      paRight: Jc := 'right';
    else
      Jc := 'left';
    end;
    PPr := PPr + '<w:jc w:val="' + Jc + '"/>';
  end;
  if Level > 0 then
    PPr := PPr + '<w:outlineLvl w:val="' + UnicodeString(IntToStr(Level - 1)) + '"/>';
  if PPr <> '' then
    Result := Result + '<w:pPr>' + PPr + '</w:pPr>';
  { The run properties the style sets, relative to the document defaults. }
  Saved := FStyleSet;
  FStyleSet := Props * StyleTextProperties;
  try
    Result := Result + RunPropsXml(S);
  finally
    FStyleSet := Saved;
  end;
  Result := Result + '</w:style>';
end;

{ Every paragraph property, in schema order; the paragraph mark takes the
  run properties in force at the end, which give an empty paragraph its
  height in Word. }
function TDocxExporter.ParaPropsXml(const AFmt, AEndState: TFormattingState; ARTL,
  ABreak: Boolean): UnicodeString;
var
  Jc, Ind: UnicodeString;
  StartInd, EndInd: Double;
begin
  Result := '';
  if FParaStyle <> nil then
    Result := Result + '<w:pStyle w:val="' + XmlEsc(WordStyleId(FParaStyle)) + '"/>';
  if FKeepNext then
    Result := Result + '<w:keepNext/>';
  if FKeepTogether then
    Result := Result + '<w:keepLines/>';
  if ABreak then
    Result := Result + '<w:pageBreakBefore/>';
  { Two lines at least at the foot and the head of a page, as the layout
    does (which also keeps paragraphs of three lines together). }
  Result := Result + '<w:widowControl/>' + FNumPr;
  if FHasRule then
    Result := Result + RuleBorderXml(FRuleOpt);
  Result := Result + TabsXml(AFmt);
  if ARTL then
    Result := Result + '<w:bidi/>';
  Result := Result + SpacingXml(AFmt);
  { In a right-to-left paragraph Word's "left" indent is the one at the
    start, on the right, and "right" the one at the end. }
  if ARTL then
  begin
    StartInd := AFmt.RightIndent;
    EndInd := AFmt.LeftIndent;
  end
  else
  begin
    StartInd := AFmt.LeftIndent;
    EndInd := AFmt.RightIndent;
  end;
  Ind := '<w:ind w:left="' + Twips(StartInd) + '" w:right="' + Twips(EndInd) + '"';
  if AFmt.FirstLineIndent < 0 then
    Ind := Ind + ' w:hanging="' + Twips(-AFmt.FirstLineIndent) + '"'
  else
    Ind := Ind + ' w:firstLine="' + Twips(AFmt.FirstLineIndent) + '"';
  Result := Result + Ind + '/>';
  { Alignment too: "left" is the start, "right" the end. }
  case AFmt.Alignment of
    paCenter: Jc := 'center';
    paJustify: Jc := 'both';
    paLeft: if ARTL then Jc := 'right' else Jc := 'left';
    paRight: if ARTL then Jc := 'left' else Jc := 'right';
  else
    Jc := 'left';
  end;
  Result := Result + '<w:jc w:val="' + Jc + '"/>' + RunPropsXml(AEndState);
end;

{ Index of a picture in word/media/, added on first use; pictures with the
  same bytes share one file. }
function TDocxExporter.PictureIndex(const AImage: IWpImage): Integer;
var
  K: Integer;
begin
  for K := 0 to High(FPics) do
    if SameImage(FPics[K], AImage) then
      Exit(K);
  SetLength(FPics, Length(FPics) + 1);
  FPics[High(FPics)] := AImage;
  Result := High(FPics);
end;

function TDocxExporter.PicturePath(AIndex: Integer): UnicodeString;
begin
  Result := 'media/image' + UnicodeString(IntToStr(AIndex + 1) + ImageExtension(FPics[AIndex].Format));
end;

function TDocxExporter.RunPropsXml(const AState: TFormattingState): UnicodeString;
var
  Sz: Double;
  H: UnicodeString;
begin
  Result := FontXml(AState.FontFamily, fpFontFamily in FStyleSet);
  if AState.Bold then
    Result := Result + '<w:b/><w:bCs/>'
  else if fpBold in FStyleSet then
    Result := Result + '<w:b w:val="0"/><w:bCs w:val="0"/>';
  if AState.Italic then
    Result := Result + '<w:i/><w:iCs/>'
  else if fpItalic in FStyleSet then
    Result := Result + '<w:i w:val="0"/><w:iCs w:val="0"/>';
  Sz := EffectiveFontPoints(AState, FDef);
  if (HalfPoints(Sz) <> HalfPoints(FDef.BaseFontSize)) or (fpFontSize in FStyleSet) then
  begin
    H := UnicodeString(IntToStr(HalfPoints(Sz)));
    Result := Result + '<w:sz w:val="' + H + '"/><w:szCs w:val="' + H + '"/>';
  end;
  if AState.Underline then
    Result := Result + '<w:u w:val="single"/>'
  else if fpUnderline in FStyleSet then
    Result := Result + '<w:u w:val="none"/>';
  if AState.Superscript then
    Result := Result + '<w:vertAlign w:val="superscript"/>'
  else if fpSuperscript in FStyleSet then
    Result := Result + '<w:vertAlign w:val="baseline"/>';
  if ((AState.Language <> FDef.Language) or (fpLanguage in FStyleSet)) and
    (AState.Language <> '') then
    Result := Result + '<w:lang w:val="' + XmlEsc(AState.Language) + '" w:eastAsia="' +
      XmlEsc(AState.Language) + '" w:bidi="' + XmlEsc(AState.Language) + '"/>';
  if Result <> '' then
    Result := '<w:rPr>' + Result + '</w:rPr>';
end;

{ The header and footer references of a section (every kind is given, so
  nothing is inherited from the section before). }
function TDocxExporter.SectionRefsXml(ASection: Integer; ARestart: Boolean;
  const ASetup: TPageSetup): UnicodeString;
var
  Odd_, Even_: TPageLook;
begin
  Odd_ := OddNumberLook(FSections[ASection]);
  Even_ := EvenNumberLook(FSections[ASection]);
  Result := '<w:headerReference w:type="default" r:id="' + HeaderRel(HeaderPart(Odd_, False)) + '"/>';
  if FEvenOdd then
    Result := Result + '<w:headerReference w:type="even" r:id="' +
      HeaderRel(HeaderPart(Even_, False)) + '"/>';
  Result := Result + '<w:footerReference w:type="default" r:id="' +
    HeaderRel(HeaderPart(Odd_, True)) + '"/>';
  if FEvenOdd then
    Result := Result + '<w:footerReference w:type="even" r:id="' +
      HeaderRel(HeaderPart(Even_, True)) + '"/>';
  if ARestart and FSections[ASection].HasFirst then
    Result := Result + '<w:headerReference w:type="first" r:id="' +
      HeaderRel(HeaderPart(FSections[ASection].First, False)) + '"/>' +
      '<w:footerReference w:type="first" r:id="' +
      HeaderRel(HeaderPart(FSections[ASection].First, True)) + '"/>';
end;

{ ASection is the design section (-1 none); ARestart puts its number
  restart in; AContinuous makes the section begin without a new page. }
function TDocxExporter.SectionXml(const ASetup: TPageSetup; ASection: Integer;
  ARestart: Boolean; AContinuous: Boolean): UnicodeString;
var
  HeaderAt, FooterAt, NumH: Double;
  Look: TPageLook;
begin
  { Where the header and footer sit, from the top and bottom edges: at the
    margin when they hold text (Word then moves the body below them, as
    OpenWP takes their room from the text area), in the middle of the margin
    when they hold only a page number (which OpenWP prints in the margin). }
  HeaderAt := 36;
  FooterAt := 36;
  if ASection >= 0 then
  begin
    NumH := FDef.BaseFontSize * 1.2;
    Look := FSections[ASection].Odd;
    if (Length(Look.Headers) > 0) or (Length(EvenLook(FSections[ASection]).Headers) > 0) then
      HeaderAt := ASetup.MarginTop
    else
      HeaderAt := Max(0, (ASetup.MarginTop - NumH) / 2);
    if (Length(Look.Footers) > 0) or (Length(EvenLook(FSections[ASection]).Footers) > 0) then
      FooterAt := ASetup.MarginBottom
    else
      FooterAt := Max(0, (ASetup.MarginBottom - NumH) / 2);
  end;
  Result := '<w:sectPr>';
  if ASection >= 0 then
    Result := Result + SectionRefsXml(ASection, ARestart, ASetup);
  { The note numbers again for each section, when not the defaults:
  LibreOffice reads them only here, Word from either place.  (Notes are
  gathered as the body is written, so their count is not known yet.) }
  if FDoc.FootnoteStyle <> psArabic then
    Result := Result + '<w:footnotePr><w:numFmt w:val="' + PageNumFormat(FDoc.FootnoteStyle) +
      '"/></w:footnotePr>';
  if FDoc.EndnoteStyle <> psLowerRoman then
    Result := Result + '<w:endnotePr><w:pos w:val="docEnd"/><w:numFmt w:val="' +
      PageNumFormat(FDoc.EndnoteStyle) + '"/></w:endnotePr>';
  if AContinuous then
    Result := Result + '<w:type w:val="continuous"/>';
  Result := Result + '<w:pgSz w:w="' + Twips(ASetup.Width) + '" w:h="' + Twips(ASetup.Height) + '"';
  if ASetup.Width > ASetup.Height then
    Result := Result + ' w:orient="landscape"';
  Result := Result + '/><w:pgMar w:top="' + Twips(ASetup.MarginTop) +
    '" w:right="' + Twips(ASetup.MarginRight) + '" w:bottom="' + Twips(ASetup.MarginBottom) +
    '" w:left="' + Twips(ASetup.MarginLeft) + '" w:header="' + Twips(HeaderAt) +
    '" w:footer="' + Twips(FooterAt) + '" w:gutter="0"/>';
  if ASection >= 0 then
  begin
    Result := Result + '<w:pgNumType w:fmt="' + PageNumFormat(FSections[ASection].Style) + '"';
    if ARestart and (FSections[ASection].Start > 0) then
      Result := Result + ' w:start="' + UnicodeString(IntToStr(FSections[ASection].Start)) + '"';
    Result := Result + '/>';
  end;
  Result := Result + '</w:sectPr>';
end;

function TDocxExporter.SettingsXml: UnicodeString;
var
  EvenOdd, NotePr: UnicodeString;
begin
  if FEvenOdd then
    EvenOdd := '<w:evenAndOddHeaders/>'
  else
    EvenOdd := '';
  NotePr := '';
  if Length(FNotes) > 0 then
    NotePr := '<w:footnotePr><w:numFmt w:val="' + PageNumFormat(FDoc.FootnoteStyle) + '"/>' +
      '<w:footnote w:id="-1"/><w:footnote w:id="0"/></w:footnotePr>';
  { Endnotes at the end, numbered as the document says (i, ii, iii unless
    set otherwise: Word's own default). }
  if Length(FEndnotes) > 0 then
    NotePr := NotePr + '<w:endnotePr><w:pos w:val="docEnd"/><w:numFmt w:val="' +
      PageNumFormat(FDoc.EndnoteStyle) + '"/>' +
      '<w:endnote w:id="-1"/><w:endnote w:id="0"/></w:endnotePr>';
  Result := XmlHead + '<w:settings xmlns:w="' + NsW + '">' +
    '<w:defaultTabStop w:val="' + Twips(FDef.DefaultTabInterval) + '"/>' +
    EvenOdd + NotePr +
    '<w:compat><w:compatSetting w:name="compatibilityMode" ' +
    'w:uri="http://schemas.microsoft.com/office/word" w:val="15"/></w:compat></w:settings>';
end;

procedure TDocxExporter.StartCell(ASides: TCellSides; ASpan: Integer);
var
  K: Integer;
  W: Double;
begin
  CloseCell;
  if not FRowOpen or (FRowCells >= FTblCols) then
    StartRow;
  ASpan := Max(1, Min(ASpan, FTblCols - FRowCells));
  W := 0;
  for K := FRowCells to FRowCells + ASpan - 1 do
    W := W + FTblDef.Widths[K];
  FTblTags := FTblTags + '<w:tc>' + CellPrXml(W, ASides, ASpan);
  FCellOpen := True;
  Inc(FRowCells, ASpan);
end;

procedure TDocxExporter.StartRow;
begin
  CloseRow;
  FTblTags := FTblTags + '<w:tr>';
  FRowOpen := True;
  FRowCells := 0;
end;

function TDocxExporter.StylesXml: UnicodeString;
var
  H, L: UnicodeString;
  I: Integer;
begin
  H := UnicodeString(IntToStr(HalfPoints(FDef.BaseFontSize)));
  L := XmlEsc(FDef.Language);
  Result := XmlHead + '<w:styles xmlns:w="' + NsW + '"><w:docDefaults><w:rPrDefault><w:rPr>' +
    FontXml(FDef.FontFamily, True) +
    '<w:sz w:val="' + H + '"/><w:szCs w:val="' + H + '"/>';
  if L <> '' then
    Result := Result + '<w:lang w:val="' + L + '" w:eastAsia="' + L + '" w:bidi="' + L + '"/>';
  Result := Result + '</w:rPr></w:rPrDefault><w:pPrDefault><w:pPr>' +
    '<w:spacing w:before="0" w:after="0" w:line="240" w:lineRule="auto"/>' +
    '</w:pPr></w:pPrDefault></w:docDefaults>' +
    '<w:style w:type="paragraph" w:default="1" w:styleId="Normal"><w:name w:val="Normal"/>' +
    '<w:qFormat/></w:style>' +
    '<w:style w:type="character" w:default="1" w:styleId="DefaultParagraphFont">' +
    '<w:name w:val="Default Paragraph Font"/><w:uiPriority w:val="1"/><w:semiHidden/>' +
    '<w:unhideWhenUsed/></w:style>';
  for I := 0 to FDoc.StyleCount - 1 do
    Result := Result + ParagraphStyleXml(FDoc.Styles[I]);
  Result := Result + '</w:styles>';
end;

{ The table tags a paragraph's codes call for, to go before it. }
function TDocxExporter.TableCodes(P: TParagraph): UnicodeString;
var
  EI: Integer;
  NeedCell: Boolean;
begin
  NeedCell := False;
  for EI := 0 to P.Count - 1 do
    case P[EI].Kind of
      ikTableDef:
        begin
          OpenTable(TTableDefElement(P[EI]).Def);
          NeedCell := True;
        end;
      ikTableRow:
        if FTblOpen then
        begin
          StartRow;
          NeedCell := True;
        end;
      ikTableCell:
        if FTblOpen then
        begin
          if TTableCellElement(P[EI]).OwnLines then
            StartCell(TTableCellElement(P[EI]).Lines, TTableCellElement(P[EI]).Span)
          else
            StartCell(FTblDef.Lines, TTableCellElement(P[EI]).Span);
          NeedCell := False;
        end;
      ikTableOff:
        begin
          CloseTable;
          NeedCell := False;
        end;
    else
      ;
    end;
  if NeedCell and FTblOpen then
    StartCell(FTblDef.Lines);
  Result := FTblTags;
  FTblTags := '';
end;

{ Tab stops, relative to the left margin as in the model.  Repeating stops
  are written out when they do not repeat at the document's interval, or
  when explicit stops come first (Word would continue from the margin, the
  model from the last explicit stop). }
function TDocxExporter.TabsXml(const AFmt: TFormattingState): UnicodeString;
var
  Tabs: TTabSet;
  I, K: Integer;
  Last, Step, TextW: Double;

  procedure AddStop(APos: Double; AKind: TTabKind; ALeader: Boolean);
  var
    V: UnicodeString;
  begin
    if APos <= 0.01 then
      Exit;
    case AKind of
      tkCenter: V := 'center';
      tkRight: V := 'right';
      tkDecimal: V := 'decimal';
    else
      V := 'left';
    end;
    Result := Result + '<w:tab w:val="' + V + '"';
    if ALeader then
      Result := Result + ' w:leader="dot"';
    Result := Result + ' w:pos="' + Twips(APos) + '"/>';
  end;

begin
  Result := '';
  Tabs := AFmt.TabStops;
  Last := 0;
  for I := 0 to High(Tabs.Stops) do
  begin
    AddStop(Tabs.Stops[I].Pos, Tabs.Stops[I].Kind, Tabs.Stops[I].Leader);
    Last := Tabs.Stops[I].Pos;
  end;
  if Tabs.RepeatEvery > 0.5 then
    Step := Tabs.RepeatEvery
  else
    Step := FDef.DefaultTabInterval;
  if (Step > 0.5) and ((Length(Tabs.Stops) > 0) or
    (Abs(Step - FDef.DefaultTabInterval) > 1e-6)) then
  begin
    TextW := AFmt.PageSetup.Width - AFmt.PageSetup.MarginLeft - AFmt.PageSetup.MarginRight;
    K := 1;
    while (Last + K * Step <= TextW) and (K <= 400) do
    begin
      AddStop(Last + K * Step, tkLeft, False);
      Inc(K);
    end;
  end;
  if Result <> '' then
    Result := '<w:tabs>' + Result + '</w:tabs>';
end;

{ Runs for a text element: tabs become <w:tab/>, and each object character
  draws the picture in force, unless it belongs to a footnote or page number
  code just before it (not exported). }
function TDocxExporter.TextRunsXml(const AText: UnicodeString; ASkipFirstObject: Boolean;
  const AState: TFormattingState): UnicodeString;
var
  RPr, Body: UnicodeString;
  I, From: Integer;

  procedure FlushText;
  begin
    if I > From then
      Body := Body + '<w:t xml:space="preserve">' + XmlEsc(Copy(AText, From, I - From)) + '</w:t>';
    From := I + 1;
  end;

  procedure FlushRun;
  begin
    FlushText;
    if Body <> '' then
      Result := Result + '<w:r>' + RPr + Body + '</w:r>';
    Body := '';
  end;

begin
  Result := '';
  RPr := RunPropsXml(AState);
  Body := '';
  From := 1;
  for I := 1 to Length(AText) do
    case AText[I] of
      #9:
        begin
          FlushText;
          Body := Body + '<w:tab/>';
        end;
      #$2011:
        begin
          FlushText;
          Body := Body + '<w:noBreakHyphen/>';
        end;
      #$00AD:
        begin
          FlushText;
          Body := Body + '<w:softHyphen/>';
        end;
      #$FFFC:
        begin
          FlushRun;
          if not (ASkipFirstObject and (I = 1)) then
            Result := Result + DrawingXml(AState)
          else if FPendingNote <> nil then
            Result := Result + NoteRefXml(FPendingNote, RPr)
          else if FFirstIsPage then
            { A page number code: Word's PAGE field (its style is the
              section's). }
            Result := Result + '<w:fldSimple w:instr=" PAGE "><w:r>' + RPr +
              '<w:t>1</w:t></w:r></w:fldSimple>';
        end;
    end;
  I := Length(AText) + 1;
  FlushRun;
end;

procedure BuildDocxParts(Doc: TDocument; Parts: TPackageParts);
var
  X: TDocxExporter;
begin
  X := TDocxExporter.Create(Doc);
  try
    X.Build(Parts);
  finally
    X.Free;
  end;
end;

procedure SaveDocumentAsDocx(Doc: TDocument; const AFileName: string);
var
  Parts: TPackageParts;
begin
  Parts := TPackageParts.Create;
  try
    BuildDocxParts(Doc, Parts);
    WritePackageFile(AFileName, Parts);
  finally
    Parts.Free;
  end;
end;

end.
