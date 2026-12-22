unit OdfFormat;

{ OpenDocument text (.odt) export and import.

  Export writes every paragraph with complete automatic styles, so the result
  does not depend on inheritance.  A paragraph with a paragraph style takes
  it as the parent of its automatic style (the styles are common styles in
  styles.xml, the built-in ones under LibreOffice's names), Heading 1 to 3
  are text:h with their outline level, and its text always has a text style,
  so that the style's text properties never show through.  Sizes are written as absolute points (a
  relative size becomes the size it resolves to), a page setup code starts a
  new master page, a page break code becomes "break before" on the paragraph
  that follows it (a paragraph is split when the break is in its middle), and
  repeating tab stops are written out as explicit stops up to the right
  margin.  Tab stop positions are relative to the start indent in OpenDocument
  (the right one in a right-to-left paragraph, as are fo:margin-left and the
  first-line indent), so a stop at or before it cannot be written and is
  dropped.
  Headers, footers and page numbers: the pages are grouped into sections as
  PageDesign describes, each with a master page whose header and footer
  (and header-left / footer-left for even pages when they differ) hold the
  header and footer texts, with text:page-number fields, and the page
  numbering code's number as a paragraph of its own.  A section starts at
  the paragraph that begins its first page in OpenWP's layout, which takes
  that master page (and a style:page-number when the numbering restarts).
  A header with text takes its room from the top of the text area, as in
  OpenWP; one with only a page number sits in the middle of the margin.
  Their paragraph and text styles are written to styles.xml.  Pictures in
  them are left out.
  Footnotes and endnotes become text:note elements at the character OpenWP
  draws the number at, numbered in order (endnotes i, ii, iii), with the
  note's text (pictures left out).
  Pictures are stored once each under Pictures/ and drawn as frames: a
  paragraph-anchored picture as a character in the line, a page-anchored one
  anchored to its paragraph but placed on the page's text area, behind the
  text.  Their sizes are worked out the way the layout does.

  Import resolves the style hierarchy, flattens tables to their paragraphs,
  turns lists into [List] codes (see ListLevelKind), keeps pictures (PNG and JPEG as they are, BMP, GIF and TIFF
  converted to PNG; a frame in the line or with text around it becomes a
  picture in the line, one anchored to the page or with text running through
  it is placed on the page), skips other frames, notes and fields' markup
  (keeping their text),
  and writes formatting codes only where the value differs from what is
  already in force, as a person typing the document would have.  A
  paragraph whose style is (or comes from) Title, Heading 1 to 3 or
  Quotations, or a named style LibreOffice does not come with (made into a
  style with the codes for what it sets), gets a [STYLE] code first, and its
  codes are those that differ from the style. }

{$I defines.inc}

interface

uses
  Classes, SysUtils, DocumentModel, DocPackage;

const
  OdtExtension = '.odt';
  OdtMimeType = 'application/vnd.oasis.opendocument.text';

type
  EOdfError = class(Exception);

procedure BuildOdtParts(Doc: TDocument; Parts: TPackageParts);
procedure LoadDocumentFromOdtParts(Doc: TDocument; Parts: TPackageParts);
procedure SaveDocumentAsOdt(Doc: TDocument; const AFileName: string);
procedure LoadDocumentFromOdt(Doc: TDocument; const AFileName: string);

implementation

uses
  XmlHelpers, Math, Types, DOM, XMLRead, SheetForms, DocumentTokens, Formatting, Bidi, AppInfo,
  WpImage, ImageImport, base64, ListNumbering, PageDesign, Layout, ParagraphStyles, CoreStrings;

const
  NsDecl =
    ' xmlns:office="urn:oasis:names:tc:opendocument:xmlns:office:1.0"' +
    ' xmlns:style="urn:oasis:names:tc:opendocument:xmlns:style:1.0"' +
    ' xmlns:text="urn:oasis:names:tc:opendocument:xmlns:text:1.0"' +
    ' xmlns:table="urn:oasis:names:tc:opendocument:xmlns:table:1.0"' +
    ' xmlns:fo="urn:oasis:names:tc:opendocument:xmlns:xsl-fo-compatible:1.0"' +
    ' xmlns:svg="urn:oasis:names:tc:opendocument:xmlns:svg-compatible:1.0"' +
    ' xmlns:draw="urn:oasis:names:tc:opendocument:xmlns:drawing:1.0"' +
    ' xmlns:dc="http://purl.org/dc/elements/1.1/"' +
    ' xmlns:meta="urn:oasis:names:tc:opendocument:xmlns:meta:1.0"' +
    ' xmlns:xlink="http://www.w3.org/1999/xlink"';

function Pt(V: Double): UnicodeString;
begin
  Result := FormatNumber(Round(V * 10000) / 10000) + 'pt';
end;

{ fo:line-height for a paragraph: a fixed line height ([Line Height]) times
  the line spacing as a length (12 points double spaced is 24pt), otherwise
  the line spacing as a percentage. }
function LineHeightValue(const AFmt: TFormattingState): UnicodeString;
begin
  if AFmt.LineHeight > 0 then
    Result := Pt(AFmt.LineHeight * AFmt.LineSpacing)
  else
    Result := FormatNumber(Round(AFmt.LineSpacing * 10000) / 100) + '%';
end;

function StreamOf(const S: UnicodeString): TMemoryStream;
var
  U: UTF8String;
begin
  U := UTF8Encode(S);
  Result := TMemoryStream.Create;
  if Length(U) > 0 then
    Result.WriteBuffer(U[1], Length(U));
  Result.Position := 0;
end;

procedure PutPart(Parts: TPackageParts; const AName: string; const AText: UnicodeString);
var
  M: TMemoryStream;
begin
  M := StreamOf(AText);
  try
    Parts.SetPart(AName, M);
  finally
    M.Free;
  end;
end;

{ =================================================================== }
{ export                                                               }
{ =================================================================== }

type
  TOdfExporter = class
  private
    FBody: TUnicodeStringBuilder;
    FCellSigs: TStringList;
    FCellSpan: Integer;               { columns the open cell takes }
    FCurCols: TColumnDef;             { columns of the open text:section (Count 1: none) }
    FDef: TDocumentDefaults;
    FDoc: TDocument;
    FEndnoteCount: Integer;
    FEvenOdd: Boolean;
    FFirstIsPage: Boolean;            { the object character to come is a page number }
    FFrameCount: Integer;
    FFrameSigs: TStringList;          { graphic style xml }
    FHasRule: Boolean;                  { a horizontal line code: a border below it }
    FHaveSetup: Boolean;
    FHCellSigs: TStringList;
    FHParaSigs, FHTextSigs: TStringList;   { their styles, for styles.xml }
    FHTblStyleXml: UnicodeString;     { ... of tables in headers and footers, for styles.xml }
    FInHeader: Boolean;               { writing a header's or footer's text }
    FInNote: Boolean;                 { writing a note's text (styles stay in content.xml) }
    FKeepTogether, FKeepNext: Boolean;  { block protect in the one being written }
    FLCnt: array[1..MaxListLevel] of Integer;
    FLContinue: Boolean;
    { Real lists (see PlaceInList): how deep the open text:list elements go,
      the list style of each (0 to 3: the Paragraph, Outline and Legal
      schemes, bullets), what is open in each (0: nothing, 1: a list item,
      2: a list header), how the lists count so far as an OpenDocument
      reader will count them, the styles used, and whether the next list
      goes on with the numbers of the last (it was closed by a table or
      columns, not ended). }
    FLDepth: Integer;
    FListNo: TListCounters;           { list numbers so far }
    FLKind: array[1..MaxListLevel] of Integer;
    FLOpen: array[1..MaxListLevel] of Byte;
    FLStylesUsed: array[0..3] of Boolean;
    FLUsed: array[1..MaxListLevel] of Boolean;
    FMasters: array of record
      Setup: TPageSetup;
      Section: Integer;               { design section, -1 none }
      Header, HeaderLeft, Footer, FooterLeft: UnicodeString;   { content xml }
      HeaderFirst, FooterFirst: UnicodeString;   { the section's first page (ODF 1.3) }
    end;
    FNoteCount: Integer;
    FNumFormat: UnicodeString;        { style:num-format of page numbers being written }
    FParaFmt: TFormattingState;       { paragraph formatting of the one being written }
    FParaIndex: Integer;              { body paragraph being written }
    FParaSigs: TStringList;          { style xml without its name }
    { The paragraph style of the one being written (nil: none, and always in
      headers and footers), and the text properties it sets: text is then
      always given a text style, or it would take the style's. }
    FParaStyle: IParagraphStyle;
    FPendingBreak: Boolean;
    FPendingColBreak: Boolean;        { a column break before the next paragraph }
    FPendingNote: TFootnoteElement;   { ... or this footnote's number }
    FPics: array of IWpImage;         { stored pictures, each once }
    FPrevSec: Integer;
    FPrevSetup: TPageSetup;
    FRestartAt: Integer;              { style:page-number for the paragraph being styled }
    FRuleOpt: THorzLineOptions;         { that code's options }
    FSectCount: Integer;
    { Headers, footers and page numbers. }
    FSections: TDesignSections;
    FSectSigs: TStringList;           { section style xml, one per column layout }
    FStyleSet: TFormattingProperties;
    FTblClose, FTblTags: UnicodeString;
    FTblCols, FRowCells, FTblCount: Integer;
    FTblDef: TTableDef;
    FTblFramed: Boolean;              { the open table is in a frame (in a note) }
    FTblFrameUsed: Boolean;           { such a frame was written: its styles are needed }
    { Tables: what is open, the tags to write before the next paragraph
      (closing a table before a change of columns, the rest after it), and
      the styles of tables, their columns and cells. }
    FTblOpen, FRowOpen, FCellOpen: Boolean;
    FTblStyleXml: UnicodeString;
    FTextSigs: TStringList;
    function CellStyle(ASides: TCellSides): UnicodeString;
    procedure CloseCell;
    procedure CloseLists(AEnd: Boolean);
    procedure CloseListsTo(ADepth: Integer);
    procedure CloseRow;
    procedure CloseTable;
    function ContentParasXml(ADoc: TDocument; AInNote: Boolean = False): UnicodeString;
    function ContentXml: UnicodeString;
    procedure ExportParagraph(P: TParagraph; var AState: TFormattingState);
    function FrameXml(const AState: TFormattingState): UnicodeString;
    function LangAttrs(const ATag: UnicodeString): UnicodeString;
    function ListStylesXml: UnicodeString;
    function LookXml(const ALook: TPageLook; AFooter: Boolean): UnicodeString;
    procedure MakeMasterContents;
    function ManifestXml: UnicodeString;
    function MasterIndex(const ASetup: TPageSetup; ASection: Integer = -1): Integer;
    function MetaXml: UnicodeString;
    function NoteXml(ANote: TFootnoteElement): UnicodeString;
    procedure OpenTable(const ADef: TTableDef);
    function ParagraphStyleXml(const AStyle: IParagraphStyle): UnicodeString;
    function ParaStyle(const AFmt: TFormattingState; ARTL, ABreak: Boolean;
      AMaster: Integer; AColBreak: Boolean = False): UnicodeString;
    function PictureIndex(const AImage: IWpImage): Integer;
    function PicturePath(AIndex: Integer): UnicodeString;
    procedure PlaceInList(AStyle: TListStyle; AKind, ALevel: Integer);
    function SplitTag(const ATag: UnicodeString; out ACountry: UnicodeString): UnicodeString;
    procedure StartCell(ASides: TCellSides; ASpan: Integer = 1);
    procedure StartRow;
    function StylesXml: UnicodeString;
    procedure SwitchColumns(const ACols: TColumnDef);
    procedure TableCodes(P: TParagraph);
    function TextPropsXml(const AFamily: UnicodeString; ASize: Double; ASuper, ABold, AItalic,
      AUnderline: Boolean; const ATag: UnicodeString): UnicodeString;
    function TextStyle(const AState: TFormattingState): UnicodeString;
    function TextXml(const AText: UnicodeString; var APrevSpace: Boolean;
      ATrailing, ASkipFirstObject: Boolean; const AState: TFormattingState): UnicodeString;

  public
    constructor Create(ADoc: TDocument);
    procedure Build(Parts: TPackageParts);
    destructor Destroy; override;
  end;

{ A horizontal line as a bottom border on the paragraph: solid, double
  (with the widths of a double, thick-thin or thin-thick line), dashed or
  dotted, as thick as the line, with the space above it as padding.  Where
  it goes across and how long it is are not written: a border runs between
  the paragraph's indents. }
function RuleBorderProps(const O: THorzLineOptions): UnicodeString;
var
  T: Double;
  Kind: UnicodeString;
begin
  T := O.Thickness;
  if T <= 0 then
    T := StyleThickness(O.Style);
  case O.Style of
    lnDouble, lnThickThin, lnThinThick: Kind := 'double';
    lnDashed: Kind := 'dashed';
    lnDotted: Kind := 'dotted';
  else
    Kind := 'solid';
  end;
  Result := ' fo:border-bottom="' + Pt(T) + ' ' + Kind + ' #000000"';
  { inner (next to the text) gap outer }
  case O.Style of
    lnDouble: Result := Result + ' style:border-line-width-bottom="' + Pt(T * 0.3) + ' ' +
      Pt(T * 0.4) + ' ' + Pt(T * 0.3) + '"';
    lnThickThin: Result := Result + ' style:border-line-width-bottom="' + Pt(T * 0.6) + ' ' +
      Pt(T * 0.22) + ' ' + Pt(T * 0.18) + '"';
    lnThinThick: Result := Result + ' style:border-line-width-bottom="' + Pt(T * 0.18) + ' ' +
      Pt(T * 0.22) + ' ' + Pt(T * 0.6) + '"';
  else
    ;
  end;
  if O.SpaceAbove >= 0 then
    Result := Result + ' fo:padding-bottom="' + Pt(O.SpaceAbove) + '"'
  else
    Result := Result + ' fo:padding-bottom="2pt"';
end;

constructor TOdfExporter.Create(ADoc: TDocument);
begin
  inherited Create;
  FDoc := ADoc;
  FDef := ADoc.Defaults;
  FParaSigs := TStringList.Create;
  FParaSigs.CaseSensitive := True;
  FTextSigs := TStringList.Create;
  FTextSigs.CaseSensitive := True;
  FFrameSigs := TStringList.Create;
  FFrameSigs.CaseSensitive := True;
  FSectSigs := TStringList.Create;
  FSectSigs.CaseSensitive := True;
  FCellSigs := TStringList.Create;
  FCellSigs.CaseSensitive := True;
  FHCellSigs := TStringList.Create;
  FHCellSigs.CaseSensitive := True;
  FCurCols := NoColumns;
  FHParaSigs := TStringList.Create;
  FHParaSigs.CaseSensitive := True;
  FHTextSigs := TStringList.Create;
  FHTextSigs.CaseSensitive := True;
  FBody := TUnicodeStringBuilder.Create;
end;

procedure TOdfExporter.Build(Parts: TPackageParts);
var
  State: TFormattingState;
  I: Integer;
  M: TMemoryStream;
begin
  FSections := DesignSections(FDoc);
  FEvenOdd := NeedsEvenPages(FSections);
  FNumFormat := '1';
  State := DefaultFormattingState(FDef);
  FHaveSetup := False;
  FPendingBreak := False;
  for I := 0 to FDoc.ParagraphCount - 1 do
  begin
    FParaIndex := I;
    ExportParagraph(FDoc.Paragraphs[I], State);
  end;
  CloseLists(True);
  CloseTable;
  FBody.Append(FTblClose);
  FTblClose := '';
  SwitchColumns(NoColumns);
  { The first master page is the one the first paragraph uses; a document
    always has at least one. }
  if Length(FMasters) = 0 then
    MasterIndex(State.PageSetup);
  MakeMasterContents;
  PutPart(Parts, 'mimetype', UnicodeString(OdtMimeType));
  PutPart(Parts, 'content.xml', ContentXml);
  PutPart(Parts, 'styles.xml', StylesXml);
  PutPart(Parts, 'meta.xml', MetaXml);
  for I := 0 to High(FPics) do
  begin
    M := TMemoryStream.Create;
    try
      if Length(FPics[I].Data) > 0 then
        M.WriteBuffer(FPics[I].Data[0], Length(FPics[I].Data));
      M.Position := 0;
      Parts.SetPart(string(PicturePath(I)), M);
    finally
      M.Free;
    end;
  end;
  PutPart(Parts, 'META-INF/manifest.xml', ManifestXml);
end;

{ ---- tables ---- }

function TOdfExporter.CellStyle(ASides: TCellSides): UnicodeString;
const
  SideName: array[TCellSide] of UnicodeString = ('left', 'top', 'right', 'bottom');
var
  Sig: UnicodeString;
  C: TCellSide;
  Idx: Integer;
begin
  Sig := '<style:table-cell-properties fo:padding-left="6pt" fo:padding-right="6pt" ' +
    'fo:padding-top="3pt" fo:padding-bottom="3pt"';
  for C := Low(TCellSide) to High(TCellSide) do
    if C in ASides then
      Sig := Sig + ' fo:border-' + SideName[C] + '="0.5pt solid #000000"'
    else
      Sig := Sig + ' fo:border-' + SideName[C] + '="none"';
  Sig := Sig + '/>';
  if FInHeader then
  begin
    { A header's or footer's styles go to styles.xml, named apart. }
    Idx := FHCellSigs.IndexOf(UTF8Encode(Sig));
    if Idx < 0 then
      Idx := FHCellSigs.Add(UTF8Encode(Sig));
    Exit('HCell' + UnicodeString(IntToStr(Idx + 1)));
  end;
  Idx := FCellSigs.IndexOf(UTF8Encode(Sig));
  if Idx < 0 then
    Idx := FCellSigs.Add(UTF8Encode(Sig));
  Result := 'Cell' + UnicodeString(IntToStr(Idx + 1));
end;

procedure TOdfExporter.CloseCell;
var
  K: Integer;
begin
  if FCellOpen then
  begin
    FTblTags := FTblTags + '</table:table-cell>';
    { The columns a joined cell takes are covered cells. }
    for K := 2 to FCellSpan do
      FTblTags := FTblTags + '<table:covered-table-cell/>';
  end;
  FCellOpen := False;
  FCellSpan := 1;
end;

{ Closes every open list: AEnd when the list ends (the next one starts
  again), otherwise the next goes on with its numbers. }
procedure TOdfExporter.CloseLists(AEnd: Boolean);
var
  K: Integer;
begin
  if AEnd then
  begin
    FLContinue := False;
    for K := 1 to MaxListLevel do
      FLUsed[K] := False;
  end
  else if FLDepth > 0 then
    FLContinue := True;
  CloseListsTo(0);
end;

{ Closes the lists deeper than ADepth, with what is open in them. }
procedure TOdfExporter.CloseListsTo(ADepth: Integer);
begin
  while FLDepth > ADepth do
  begin
    case FLOpen[FLDepth] of
      1: FBody.Append(UnicodeString('</text:list-item>'));
      2: FBody.Append(UnicodeString('</text:list-header>'));
    end;
    FLOpen[FLDepth] := 0;
    FBody.Append(UnicodeString('</text:list>'));
    Dec(FLDepth);
  end;
end;

{ Ends the open row, with empty cells for the columns it left out. }
procedure TOdfExporter.CloseRow;
begin
  CloseCell;
  if not FRowOpen then
    Exit;
  while FRowCells < FTblCols do
  begin
    FTblTags := FTblTags + '<table:table-cell table:style-name="' + CellStyle(FTblDef.Lines) +
      '" office:value-type="string"><text:p/></table:table-cell>';
    Inc(FRowCells);
  end;
  FTblTags := FTblTags + '</table:table-row>';
  FRowOpen := False;
end;

procedure TOdfExporter.CloseTable;
begin
  if not FTblOpen then
    Exit;
  CloseRow;
  FTblTags := FTblTags + '</table:table>';
  if FTblFramed then
    FTblTags := FTblTags + '</draw:text-box></draw:frame></text:p>';
  FTblFramed := False;
  FTblOpen := False;
  { Closing goes before a change of columns at the same paragraph. }
  FTblClose := FTblClose + FTblTags;
  FTblTags := '';
end;

{ The paragraphs of a header's or footer's own document, with their styles
  kept for styles.xml. }
function TOdfExporter.ContentParasXml(ADoc: TDocument; AInNote: Boolean): UnicodeString;
var
  SavedBody: TUnicodeStringBuilder;
  SavedBreak, SavedIn, SavedInNote, SavedPage, SavedKeepT, SavedKeepN, SavedRule: Boolean;
  SavedNote: TFootnoteElement;
  SavedList: TListCounters;
  SavedFmt, State: TFormattingState;
  I: Integer;
  SavedTblOpen, SavedRowOpen, SavedCellOpen, SavedTblFramed: Boolean;
  SavedTblCols, SavedRowCells: Integer;
  SavedTblDef: TTableDef;
  SavedTblClose, SavedTblTags: UnicodeString;
  SavedStyle: IParagraphStyle;
  SavedStyleSet: TFormattingProperties;
begin
  { The text being written (a footnote is written while its paragraph is)
    keeps its table state; the content has its own. }
  SavedTblOpen := FTblOpen;
  SavedTblFramed := FTblFramed;
  SavedRowOpen := FRowOpen;
  SavedCellOpen := FCellOpen;
  SavedTblCols := FTblCols;
  SavedRowCells := FRowCells;
  SavedTblDef := FTblDef;
  SavedTblClose := FTblClose;
  SavedTblTags := FTblTags;
  FTblOpen := False;
  FRowOpen := False;
  FCellOpen := False;
  FTblClose := '';
  FTblTags := '';
  SavedBody := FBody;
  SavedBreak := FPendingBreak;
  SavedIn := FInHeader;
  SavedList := FListNo;
  SavedFmt := FParaFmt;
  SavedInNote := FInNote;
  SavedPage := FFirstIsPage;
  SavedNote := FPendingNote;
  SavedKeepT := FKeepTogether;
  SavedKeepN := FKeepNext;
  SavedRule := FHasRule;
  SavedStyle := FParaStyle;
  SavedStyleSet := FStyleSet;
  FBody := TUnicodeStringBuilder.Create;
  FPendingBreak := False;
  { A note's styles go with the body (content.xml), a header's to styles.xml. }
  FInHeader := not AInNote;
  FInNote := AInNote;
  FFirstIsPage := False;
  FPendingNote := nil;
  ResetListCounters(FListNo);
  try
    State := DefaultFormattingState(ADoc.Defaults);
    for I := 0 to ADoc.ParagraphCount - 1 do
      ExportParagraph(ADoc.Paragraphs[I], State);
    CloseTable;
    FBody.Append(FTblClose);
    Result := FBody.ToString;
  finally
    FTblOpen := SavedTblOpen;
    FTblFramed := SavedTblFramed;
    FRowOpen := SavedRowOpen;
    FCellOpen := SavedCellOpen;
    FTblCols := SavedTblCols;
    FRowCells := SavedRowCells;
    FTblDef := SavedTblDef;
    FTblClose := SavedTblClose;
    FTblTags := SavedTblTags;
    FBody.Free;
    FBody := SavedBody;
    FPendingBreak := SavedBreak;
    FInHeader := SavedIn;
    FInNote := SavedInNote;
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

function TOdfExporter.ContentXml: UnicodeString;
var
  SB: TUnicodeStringBuilder;
  I, P, M: Integer;
  Sig, Body, Parent: UnicodeString;
  MasterName: UnicodeString;
begin
  SB := TUnicodeStringBuilder.Create;
  try
    SB.Append(UnicodeString('<?xml version="1.0" encoding="UTF-8"?>' + LineEnding));
    SB.Append(UnicodeString('<office:document-content' + NsDecl + ' office:version="1.3">'));
    SB.Append(UnicodeString('<office:automatic-styles>'));
    for I := 0 to FTextSigs.Count - 1 do
      SB.Append(UnicodeString('<style:style style:name="T')).Append(UnicodeString(IntToStr(I + 1))).
        Append(UnicodeString('" style:family="text">')).Append(UTF8Decode(FTextSigs[I])).
        Append(UnicodeString('</style:style>'));
    for I := 0 to FSectSigs.Count - 1 do
      SB.Append(UnicodeString('<style:style style:name="Sect')).Append(UnicodeString(IntToStr(I + 1))).
        Append(UnicodeString('" style:family="section">')).Append(UTF8Decode(FSectSigs[I])).
        Append(UnicodeString('</style:style>'));
    SB.Append(FTblStyleXml);
    if FTblFrameUsed then
      SB.Append(UnicodeString('<style:style style:name="TblFrame" style:family="graphic" ' +
        'style:parent-style-name="Frame"><style:graphic-properties style:wrap="none" ' +
        'style:vertical-pos="top" style:vertical-rel="baseline" fo:margin-left="0pt" ' +
        'fo:margin-right="0pt" fo:margin-top="0pt" fo:margin-bottom="0pt" fo:padding="0pt" ' +
        'fo:border="none" draw:fill="none"/></style:style>'));
    for I := 0 to FCellSigs.Count - 1 do
      SB.Append(UnicodeString('<style:style style:name="Cell')).Append(UnicodeString(IntToStr(I + 1))).
        Append(UnicodeString('" style:family="table-cell">')).Append(UTF8Decode(FCellSigs[I])).
        Append(UnicodeString('</style:style>'));
    for I := 0 to FFrameSigs.Count - 1 do
      SB.Append(UnicodeString('<style:style style:name="Fr')).Append(UnicodeString(IntToStr(I + 1))).
        Append(UnicodeString('" style:family="graphic">')).Append(UTF8Decode(FFrameSigs[I])).
        Append(UnicodeString('</style:style>'));
    for I := 0 to FParaSigs.Count - 1 do
    begin
      Sig := UTF8Decode(FParaSigs[I]);
      MasterName := '';
      P := Pos('|master=', Sig);
      if P > 0 then
      begin
        M := StrToInt(string(Copy(Sig, P + 8, MaxInt)));
        Sig := Copy(Sig, 1, P - 1);
        if M = 0 then
          MasterName := 'Standard'
        else
          MasterName := 'Section' + UnicodeString(IntToStr(M + 1));
      end;
      Parent := 'Standard';
      P := Pos('|parent=', Sig);
      if P > 0 then
      begin
        Parent := Copy(Sig, P + 8, MaxInt);
        Sig := Copy(Sig, 1, P - 1);
      end;
      SB.Append(UnicodeString('<style:style style:name="P')).Append(UnicodeString(IntToStr(I + 1))).
        Append(UnicodeString('" style:family="paragraph" style:parent-style-name="')).
        Append(Parent).Append(UnicodeString('"'));
      if MasterName <> '' then
        SB.Append(UnicodeString(' style:master-page-name="')).Append(MasterName).Append(UnicodeString('"'));
      SB.Append(UnicodeString('>')).Append(Sig).Append(UnicodeString('</style:style>'));
    end;
    SB.Append(ListStylesXml);
    Body := FBody.ToString;
    SB.Append(UnicodeString('</office:automatic-styles><office:body><office:text>'));
    SB.Append(Body);
    SB.Append(UnicodeString('</office:text></office:body></office:document-content>'));
    Result := SB.ToString;
  finally
    SB.Free;
  end;
end;

procedure TOdfExporter.ExportParagraph(P: TParagraph; var AState: TFormattingState);
var
  Fmt, Probe: TFormattingState;
  EI, LastText, Chunks, Master: Integer;
  RTL, SawText, HasContent, PrevSpace, PendingMark: Boolean;
  Cur: TUnicodeStringBuilder;
  E: TInlineElement;
  Style, Run, Marker: UnicodeString;
  MarkState: TFormattingState;
  ItemStyle: TListStyle;
  ItemKind, ItemLevel: Integer;
  RealList: Boolean;

  procedure Flush;
  var
    Name: UnicodeString;
    Sec: Integer;
  begin
    Master := -1;
    FRestartAt := 0;
    if FInHeader or FInNote then
      { a header's or note's own text: no pages of its own }
    else
    begin
      if Length(FSections) > 0 then
        Sec := SectionOfParagraph(FSections, FParaIndex)
      else
        Sec := -1;
      if not FHaveSetup then
      begin
        MasterIndex(Fmt.PageSetup, Sec);
        FPrevSetup := Fmt.PageSetup;
        FPrevSec := Sec;
        FHaveSetup := True;
      end
      else if not PageSetupEquals(FPrevSetup, Fmt.PageSetup) or (Sec <> FPrevSec) then
      begin
        Master := MasterIndex(Fmt.PageSetup, Sec);
        { A section that restarts the numbering does so where it begins. }
        if (Sec >= 0) and (Sec <> FPrevSec) and (FSections[Sec].Start > 0) then
          FRestartAt := FSections[Sec].Start;
        FPrevSetup := Fmt.PageSetup;
        FPrevSec := Sec;
      end;
    end;
    { A list holds no table or section: it closes before them (the next
      one goes on with its numbers), and before a paragraph outside it. }
    if (FLDepth > 0) and ((FTblClose <> '') or (FTblTags <> '') or
      (not FTblOpen and not ColumnDefEquals(FCurCols, Fmt.Columns))) then
      CloseLists(False);
    if (Chunks = 0) and not (FInHeader or FInNote) and (ItemStyle = lsNone) then
      CloseLists(True);
    if FTblClose <> '' then
    begin
      FBody.Append(FTblClose);
      FTblClose := '';
    end;
    if not (FInHeader or FInNote or FTblOpen) then
      SwitchColumns(Fmt.Columns);
    if FTblTags <> '' then
    begin
      FBody.Append(FTblTags);
      FTblTags := '';
    end;
    if FTblOpen then
    begin
      Master := -1;              { no page styles inside a table }
      FRestartAt := 0;
    end;
    if RealList and (Chunks = 0) then
      PlaceInList(ItemStyle, ItemKind, ItemLevel);
    Name := ParaStyle(Fmt, RTL, FPendingBreak, Master, FPendingColBreak);
    FPendingBreak := False;
    FPendingColBreak := False;
    if OutlineLevelOf(FParaStyle) > 0 then
      FBody.Append(UnicodeString('<text:h text:style-name="')).Append(Name).
        Append(UnicodeString('" text:outline-level="')).
        Append(UnicodeString(IntToStr(OutlineLevelOf(FParaStyle)))).
        Append(UnicodeString('">')).Append(Cur.ToString).Append(UnicodeString('</text:h>'))
    else
      FBody.Append(UnicodeString('<text:p text:style-name="')).Append(Name).
        Append(UnicodeString('">')).Append(Cur.ToString).Append(UnicodeString('</text:p>'));
    Cur.Clear;
    HasContent := False;
    PrevSpace := True;
    Inc(Chunks);
  end;

begin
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
  LastText := -1;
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
      LastText := EI;
    end
    else if E.Kind <> ikPageBreak then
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
  { A list item gets a hanging indent; it is a real list item, or in a
    header, footer or note its marker and a tab written as text. }
  ItemStyle := Fmt.ListStyle;
  ItemLevel := Max(1, Min(MaxListLevel, Fmt.ListLevel));
  if ItemStyle = lsBullet then
    ItemKind := 3
  else
    ItemKind := Ord(Fmt.ListScheme);
  Marker := FlattenListItem(FListNo, P, Fmt, RTL, True);
  RealList := not (FInHeader or FInNote) and (ItemStyle <> lsNone);
  if RealList then
    Marker := '';
  FParaFmt := Fmt;
  TableCodes(P);
  { The paragraph's style: the first [STYLE] code before its text.  Header
    and footer paragraph styles go to styles.xml, where they are written
    without one. }
  FParaStyle := nil;
  FStyleSet := [];
  if not FInHeader then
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

  Cur := TUnicodeStringBuilder.Create;
  try
    PendingMark := False;
    Chunks := 0;
    HasContent := False;
    PrevSpace := True;
    if Marker <> '' then
    begin
      MarkState := AState;
      MarkState.Underline := False;
      MarkState.Superscript := False;
      Style := TextStyle(MarkState);
      Run := TextXml(Marker + #9, PrevSpace, LastText < 0, False, MarkState);
      if Style <> '' then
        Cur.Append(UnicodeString('<text:span text:style-name="')).Append(Style).
          Append(UnicodeString('">')).Append(Run).Append(UnicodeString('</text:span>'))
      else
        Cur.Append(Run);
      HasContent := True;
    end;
    for EI := 0 to P.Count - 1 do
    begin
      E := P[EI];
      case E.Kind of
        ikText:
          begin
            Style := TextStyle(AState);
            Run := TextXml(TTextElement(E).Text, PrevSpace, EI = LastText, PendingMark, AState);
            PendingMark := False;
            FPendingNote := nil;
            FFirstIsPage := False;
            if Style <> '' then
              Cur.Append(UnicodeString('<text:span text:style-name="')).Append(Style).
                Append(UnicodeString('">')).Append(Run).Append(UnicodeString('</text:span>'))
            else
              Cur.Append(Run);
            HasContent := True;
          end;
        ikPageBreak:
          begin
            if HasContent then
              Flush;
            FPendingBreak := True;
          end;
        ikColumnBreak:
          begin
            if HasContent then
              Flush;
            FPendingColBreak := True;
          end;
        ikFootnote:
          begin
            PendingMark := True;
            FFirstIsPage := False;
            if FInHeader or FInNote then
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
    if HasContent or (Chunks = 0) then
      Flush;
  finally
    Cur.Free;
  end;
  FParaStyle := nil;
  FStyleSet := [];
  EndParagraph(AState);
end;

{ A frame for the picture the state holds, sized as the layout sizes it. }
function TOdfExporter.FrameXml(const AState: TFormattingState): UnicodeString;
const
  HName: array[TImageHPos] of UnicodeString = ('left', 'center', 'right');
  VName: array[TImageVPos] of UnicodeString = ('top', 'middle', 'bottom');
var
  Wd, Ht: Double;
  Props, Anchor: UnicodeString;
  Idx: Integer;
begin
  Result := '';
  if FInHeader or FInNote then
    Exit;
  if not PictureFrameSize(AState, FParaFmt, Wd, Ht) then
    Exit;
  if AState.ImagePlace.Anchor = iaPage then
  begin
    Props := 'style:wrap="run-through" style:run-through="background" ' +
      'style:horizontal-pos="' + HName[AState.ImagePlace.HPos] +
      '" style:horizontal-rel="page-content" style:vertical-pos="' +
      VName[AState.ImagePlace.VPos] + '" style:vertical-rel="page-content"';
    Anchor := 'paragraph';
  end
  else if AState.ImagePlace.Anchor = iaFloat then
  begin
    { At the paragraph's top against a margin, the text wrapping on the
      other side, FloatGapPt from it. }
    if AState.ImagePlace.HPos = ihRight then
      Props := 'style:wrap="left" style:horizontal-pos="right" fo:margin-left="' +
        Pt(FloatGapPt) + '" fo:margin-right="0pt"'
    else
      Props := 'style:wrap="right" style:horizontal-pos="left" fo:margin-left="0pt" ' +
        'fo:margin-right="' + Pt(FloatGapPt) + '"';
    Props := Props + ' style:number-wrapped-paragraphs="no-limit" style:wrap-contour="false" ' +
      'style:horizontal-rel="paragraph" style:vertical-pos="top" style:vertical-rel="paragraph" ' +
      'fo:margin-top="0pt" fo:margin-bottom="' + Pt(FloatGapPt) + '"';
    Anchor := 'paragraph';
  end
  else
  begin
    Props := 'style:vertical-pos="top" style:vertical-rel="baseline"';
    Anchor := 'as-char';
  end;
  if AState.ImagePlace.Anchor <> iaFloat then
    Props := Props + ' fo:margin-left="0pt" fo:margin-right="0pt" fo:margin-top="0pt" ' +
      'fo:margin-bottom="0pt"';
  Props := '<style:graphic-properties ' + Props + ' fo:padding="0pt" fo:border="none"/>';
  Idx := FFrameSigs.IndexOf(UTF8Encode(Props));
  if Idx < 0 then
    Idx := FFrameSigs.Add(UTF8Encode(Props));
  Inc(FFrameCount);
  Result := '<draw:frame draw:style-name="Fr' + UnicodeString(IntToStr(Idx + 1)) +
    '" draw:name="Picture' + UnicodeString(IntToStr(FFrameCount)) +
    '" text:anchor-type="' + Anchor + '" svg:width="' + Pt(Wd) + '" svg:height="' + Pt(Ht) +
    '" draw:z-index="0"><draw:image xlink:href="' + PicturePath(PictureIndex(AState.Image)) +
    '" xlink:type="simple" xlink:show="embed" xlink:actuate="onLoad"/></draw:frame>';
end;

function TOdfExporter.LangAttrs(const ATag: UnicodeString): UnicodeString;
var
  L, C: UnicodeString;
  Suffix: array[0..2] of UnicodeString;
  Prefix: array[0..2] of UnicodeString;
  I: Integer;
begin
  L := SplitTag(ATag, C);
  Prefix[0] := 'fo:'; Suffix[0] := '';
  Prefix[1] := 'style:'; Suffix[1] := '-asian';
  Prefix[2] := 'style:'; Suffix[2] := '-complex';
  Result := '';
  for I := 0 to 2 do
  begin
    Result := Result + ' ' + Prefix[I] + 'language' + Suffix[I] + '="' + XmlEsc(L) + '"';
    if C <> '' then
      Result := Result + ' ' + Prefix[I] + 'country' + Suffix[I] + '="' + XmlEsc(C) + '"';
  end;
end;

{ The list styles used: OpenWP's formats for every level, the marker
  hanging before the text at OpenWP's indents (a paragraph's own indent,
  written on it, wins in the readers). }
function TOdfExporter.ListStylesXml: UnicodeString;
const
  FmtName: array[TListNumKind] of UnicodeString = ('1', 'a', 'A', 'i', 'I');
var
  A, I: Integer;
  Scheme: TNumberScheme;
  Kind: TListNumKind;
  Pre, Suf, Props: UnicodeString;
  Dummy: TListCounters;
begin
  Result := '';
  ResetListCounters(Dummy);
  for A := 0 to 3 do
    if FLStylesUsed[A] then
    begin
      Result := Result + '<text:list-style style:name="L' + UnicodeString(IntToStr(A + 1)) + '">';
      if A = 3 then
        Scheme := nsParagraph
      else
        Scheme := TNumberScheme(A);
      for I := 1 to MaxListLevel do
      begin
        Props := '<style:list-level-properties text:list-level-position-and-space-mode=' +
          '"label-alignment"><style:list-level-label-alignment text:label-followed-by="listtab" ' +
          'text:list-tab-stop-position="' + Pt(ListTextIndent(I)) + '" fo:text-indent="' +
          Pt(ListMarkerIndent(I, Scheme) - ListTextIndent(I)) + '" fo:margin-left="' +
          Pt(ListTextIndent(I)) + '"/></style:list-level-properties>';
        if A = 3 then
          Result := Result + '<text:list-level-style-bullet text:level="' + UnicodeString(IntToStr(I)) +
            '" text:bullet-char="' + XmlEsc(ListMarkerText(lsBullet, nsParagraph, I, Dummy)) + '">' +
            Props + '</text:list-level-style-bullet>'
        else
        begin
          ListLevelFormat(Scheme, I, Kind, Pre, Suf);
          Result := Result + '<text:list-level-style-number text:level="' + UnicodeString(IntToStr(I)) +
            '" style:num-format="' + FmtName[Kind] + '"';
          if Pre <> '' then
            Result := Result + ' style:num-prefix="' + XmlEsc(Pre) + '"';
          if Suf <> '' then
            Result := Result + ' style:num-suffix="' + XmlEsc(Suf) + '"';
          if (Scheme = nsLegal) and (I > 1) then
            Result := Result + ' text:display-levels="' + UnicodeString(IntToStr(I)) + '"';
          Result := Result + '>' + Props + '</text:list-level-style-number>';
        end;
      end;
      Result := Result + '</text:list-style>';
    end;
end;

{ A header's (or footer's) content for a look: the texts and the page
  number paragraph, nearest the edge; '' when there is nothing. }
function TOdfExporter.LookXml(const ALook: TPageLook; AFooter: Boolean): UnicodeString;
const
  NumStyle: array[TPageNumPosition] of UnicodeString = ('', 'HNumL', 'HNumC', 'HNumR', '',
    'HNumL', 'HNumC', 'HNumR', '');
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
    Num := '<text:p text:style-name="' + NumStyle[ALook.NumPos] + '">' +
      '<text:page-number text:select-page="current" style:num-format="' + FNumFormat +
      '">1</text:page-number></text:p>';
  if AFooter then
    Result := Body + Num
  else
    Result := Num + Body;
end;

function TOdfExporter.ManifestXml: UnicodeString;
var
  I: Integer;
  Pics, Mime: UnicodeString;
begin
  Pics := '';
  for I := 0 to High(FPics) do
  begin
    if FPics[I].Format = ifPng then
      Mime := 'image/png'
    else
      Mime := 'image/jpeg';
    Pics := Pics + '<manifest:file-entry manifest:full-path="' + PicturePath(I) +
      '" manifest:media-type="' + Mime + '"/>';
  end;
  Result := '<?xml version="1.0" encoding="UTF-8"?>' + LineEnding +
    '<manifest:manifest xmlns:manifest="urn:oasis:names:tc:opendocument:xmlns:manifest:1.0" ' +
    'manifest:version="1.3">' +
    '<manifest:file-entry manifest:full-path="/" manifest:version="1.3" manifest:media-type="' +
    OdtMimeType + '"/>' +
    '<manifest:file-entry manifest:full-path="content.xml" manifest:media-type="text/xml"/>' +
    '<manifest:file-entry manifest:full-path="styles.xml" manifest:media-type="text/xml"/>' +
    '<manifest:file-entry manifest:full-path="meta.xml" manifest:media-type="text/xml"/>' +
    Pics + '</manifest:manifest>';
end;

function TOdfExporter.MasterIndex(const ASetup: TPageSetup; ASection: Integer): Integer;
var
  I: Integer;
begin
  for I := 0 to High(FMasters) do
    if PageSetupEquals(FMasters[I].Setup, ASetup) and (FMasters[I].Section = ASection) then
      Exit(I);
  SetLength(FMasters, Length(FMasters) + 1);
  FMasters[High(FMasters)].Setup := ASetup;
  FMasters[High(FMasters)].Section := ASection;
  Result := High(FMasters);
end;

function TOdfExporter.MetaXml: UnicodeString;
begin
  Result := '<?xml version="1.0" encoding="UTF-8"?>' + LineEnding +
    '<office:document-meta' + NsDecl + ' office:version="1.3"><office:meta>' +
    '<meta:generator>' + XmlEsc(UnicodeString(AppName + ' ' + AppVersion)) + '</meta:generator>' +
    '<dc:title>' + XmlEsc(FDoc.Title) + '</dc:title></office:meta></office:document-meta>';
end;

{ A footnote or endnote in the text: its number and its text. }
function TOdfExporter.NoteXml(ANote: TFootnoteElement): UnicodeString;
var
  N: UnicodeString;
begin
  if ANote.Endnote then
  begin
    Inc(FEndnoteCount);
    N := UnicodeString(IntToStr(FEndnoteCount));
    Result := '<text:note text:id="edn' + N + '" text:note-class="endnote">' +
      '<text:note-citation>' + FormatPageNumber(FEndnoteCount, psLowerRoman) + '</text:note-citation>';
  end
  else
  begin
    Inc(FNoteCount);
    N := UnicodeString(IntToStr(FNoteCount));
    Result := '<text:note text:id="ftn' + N + '" text:note-class="footnote">' +
      '<text:note-citation>' + N + '</text:note-citation>';
  end;
  Result := Result + '<text:note-body>' + ContentParasXml(ANote.Content, True) +
    '</text:note-body></text:note>';
end;

procedure TOdfExporter.OpenTable(const ADef: TTableDef);
var
  N, Styles: UnicodeString;
  K: Integer;
  Total: Double;
begin
  CloseTable;
  Inc(FTblCount);
  if FInHeader then
    N := 'HTbl' + UnicodeString(IntToStr(FTblCount))
  else
    N := 'Tbl' + UnicodeString(IntToStr(FTblCount));
  Styles := '';
  FTblDef := ADef;
  FTblCols := Length(ADef.Widths);
  Total := 0;
  for K := 0 to High(ADef.Widths) do
    Total := Total + ADef.Widths[K];
  Styles := Styles + '<style:style style:name="' + N +
    '" style:family="table"><style:table-properties style:width="' + Pt(Total) +
    '" table:align="left"/></style:style>';
  { LibreOffice holds no table directly in a footnote: like its own files,
    a note's table goes in a frame in line with the text. }
  FTblFramed := FInNote;
  if FTblFramed then
  begin
    { (The frame's style must be based on a "Frame" style, or LibreOffice
      shows an empty box.) }
    FTblFrameUsed := True;
    Inc(FFrameCount);
    FTblTags := FTblTags + '<text:p text:style-name="Standard"><draw:frame draw:style-name="' +
      'TblFrame" draw:name="TableFrame' +
      UnicodeString(IntToStr(FFrameCount)) + '" text:anchor-type="as-char" svg:width="' +
      Pt(Total) + '" draw:z-index="0"><draw:text-box fo:min-height="0pt">';
  end;
  FTblTags := FTblTags + '<table:table table:name="Table' + UnicodeString(IntToStr(FTblCount)) +
    '" table:style-name="' + N + '">';
  for K := 0 to High(ADef.Widths) do
  begin
    Styles := Styles + '<style:style style:name="' + N + '.C' +
      UnicodeString(IntToStr(K + 1)) + '" style:family="table-column">' +
      '<style:table-column-properties style:column-width="' + Pt(ADef.Widths[K]) +
      '"/></style:style>';
    FTblTags := FTblTags + '<table:table-column table:style-name="' + N + '.C' +
      UnicodeString(IntToStr(K + 1)) + '"/>';
  end;
  if FInHeader then
    FHTblStyleXml := FHTblStyleXml + Styles
  else
    FTblStyleXml := FTblStyleXml + Styles;
  FTblOpen := True;
  FRowOpen := False;
  FCellOpen := False;
  FRowCells := 0;
end;

{ A paragraph style as a common style in styles.xml: what its codes set on
  top of Standard, and a heading's outline level (LibreOffice's navigator
  and tables of contents go by it).  The built-in styles take LibreOffice's
  names, so it knows them, and show OpenWP's. }
function TOdfExporter.ParagraphStyleXml(const AStyle: IParagraphStyle): UnicodeString;
const
  Prefix: array[0..2] of UnicodeString = ('fo:', 'style:', 'style:');
  Suffix: array[0..2] of UnicodeString = ('', '-asian', '-complex');
var
  S: TFormattingState;
  Props: TFormattingProperties;
  PP, TP, Align: UnicodeString;
  I, Level: Integer;
begin
  S := StyleState(AStyle, FDef, Props);
  Level := OutlineLevelOf(AStyle);
  Result := '<style:style style:name="' + XmlEsc(OdfStyleName(AStyle)) + '" style:display-name="' +
    XmlEsc(AStyle.Name) + '" style:family="paragraph" style:parent-style-name="Standard" ' +
    'style:next-style-name="Standard" style:class="text"';
  if Level > 0 then
    Result := Result + ' style:default-outline-level="' + UnicodeString(IntToStr(Level)) + '"';
  Result := Result + '>';
  PP := '';
  if fpIndents in Props then
    PP := PP + ' fo:margin-left="' + Pt(S.LeftIndent) + '" fo:margin-right="' +
      Pt(S.RightIndent) + '" fo:text-indent="' + Pt(S.FirstLineIndent) + '"';
  if (fpSpacing in Props) or (fpLineHeight in Props) then
    PP := PP + ' fo:margin-top="' + Pt(S.SpaceBefore) + '" fo:margin-bottom="' +
      Pt(S.SpaceAfter) + '" fo:line-height="' + LineHeightValue(S) + '"';
  if fpAlignment in Props then
  begin
    case S.Alignment of
      paLeft: Align := 'left';
      paCenter: Align := 'center';
      paRight: Align := 'right';
      paJustify: Align := 'justify';
    else
      Align := 'start';
    end;
    PP := PP + ' fo:text-align="' + Align + '"';
  end;
  if Level > 0 then
    PP := PP + ' fo:keep-with-next="always"';
  if PP <> '' then
    Result := Result + '<style:paragraph-properties' + PP + '/>';
  TP := '';
  for I := 0 to 2 do
  begin
    if fpFontFamily in Props then
      TP := TP + ' ' + Prefix[I] + 'font-family' + Suffix[I] + '="' + XmlEsc(S.FontFamily) + '"';
    if fpFontSize in Props then
      TP := TP + ' ' + Prefix[I] + 'font-size' + Suffix[I] + '="' +
        Pt(EffectiveFontPoints(S, FDef)) + '"';
    if fpBold in Props then
      if S.Bold then
        TP := TP + ' ' + Prefix[I] + 'font-weight' + Suffix[I] + '="bold"'
      else
        TP := TP + ' ' + Prefix[I] + 'font-weight' + Suffix[I] + '="normal"';
    if fpItalic in Props then
      if S.Italic then
        TP := TP + ' ' + Prefix[I] + 'font-style' + Suffix[I] + '="italic"'
      else
        TP := TP + ' ' + Prefix[I] + 'font-style' + Suffix[I] + '="normal"';
  end;
  if fpUnderline in Props then
    if S.Underline then
      TP := TP + ' style:text-underline-style="solid" style:text-underline-width="auto"' +
        ' style:text-underline-color="font-color"'
    else
      TP := TP + ' style:text-underline-style="none"';
  if fpSuperscript in Props then
    if S.Superscript then
      TP := TP + ' style:text-position="super 58%"'
    else
      TP := TP + ' style:text-position="0% 100%"';
  if (fpLanguage in Props) and (S.Language <> '') then
    TP := TP + LangAttrs(S.Language);
  if TP <> '' then
    Result := Result + '<style:text-properties' + TP + '/>';
  Result := Result + '</style:style>';
end;

function TOdfExporter.ParaStyle(const AFmt: TFormattingState; ARTL, ABreak: Boolean;
  AMaster: Integer; AColBreak: Boolean): UnicodeString;
var
  Sig, Align, Kind, Props, Stops: UnicodeString;
  I, K: Integer;
  Rel, Step, Last, TextW: Double;
  Idx: Integer;
  Tabs: TTabSet;

  { Stops are measured from the start edge of the text area in the model, and
    from the start indent (the right one in a right-to-left paragraph) in
    OpenDocument. }
  procedure AddStop(APos: Double; AKind: TTabKind; ALeader: Boolean);
  begin
    if ARTL then
      Rel := APos - AFmt.RightIndent
    else
      Rel := APos - AFmt.LeftIndent;
    if Rel <= 0.01 then
      Exit;
    case AKind of
      tkCenter: Kind := 'center';
      tkRight: Kind := 'right';
      tkDecimal: Kind := 'char';
    else
      Kind := 'left';
    end;
    Stops := Stops + '<style:tab-stop style:position="' + Pt(Rel) + '" style:type="' + Kind + '"';
    if AKind = tkDecimal then
      Stops := Stops + ' style:char="."';
    if ALeader then
      Stops := Stops + ' style:leader-style="dotted" style:leader-text="."';
    Stops := Stops + '/>';
  end;

begin
  case AFmt.Alignment of
    paLeft: Align := 'left';
    paCenter: Align := 'center';
    paRight: Align := 'right';
    paJustify: Align := 'justify';
  else
    Align := 'start';
  end;
  { In a right-to-left paragraph LibreOffice takes fo:margin-left as the
    start margin, on the right, and fo:margin-right as the end one. }
  if ARTL then
    Props := '<style:paragraph-properties' +
      ' fo:margin-left="' + Pt(AFmt.RightIndent) + '"' +
      ' fo:margin-right="' + Pt(AFmt.LeftIndent) + '"'
  else
    Props := '<style:paragraph-properties' +
      ' fo:margin-left="' + Pt(AFmt.LeftIndent) + '"' +
      ' fo:margin-right="' + Pt(AFmt.RightIndent) + '"';
  Props := Props +
    ' fo:text-indent="' + Pt(AFmt.FirstLineIndent) + '"' +
    ' fo:margin-top="' + Pt(AFmt.SpaceBefore) + '"' +
    ' fo:margin-bottom="' + Pt(AFmt.SpaceAfter) + '"' +
    ' fo:line-height="' + LineHeightValue(AFmt) + '"' +
    ' fo:text-align="' + Align + '"';
  if ARTL then
    Props := Props + ' style:writing-mode="rl-tb"'
  else
    Props := Props + ' style:writing-mode="lr-tb"';
  if ABreak then
    Props := Props + ' fo:break-before="page"'
  else if AColBreak then
    Props := Props + ' fo:break-before="column"';
  if (AMaster >= 0) and (FRestartAt > 0) then
    Props := Props + ' style:page-number="' + UnicodeString(IntToStr(FRestartAt)) + '"';
  if FKeepTogether then
    Props := Props + ' fo:keep-together="always"';
  if FKeepNext then
    Props := Props + ' fo:keep-with-next="always"';
  if FHasRule then
    Props := Props + RuleBorderProps(FRuleOpt);
  Stops := '';
  Tabs := AFmt.TabStops;
  Last := 0;
  for I := 0 to High(Tabs.Stops) do
  begin
    AddStop(Tabs.Stops[I].Pos, Tabs.Stops[I].Kind, Tabs.Stops[I].Leader);
    Last := Tabs.Stops[I].Pos;
  end;
  if Tabs.RepeatEvery > 0.5 then
  begin
    Step := Tabs.RepeatEvery;
    TextW := AFmt.PageSetup.Width - AFmt.PageSetup.MarginLeft - AFmt.PageSetup.MarginRight;
    K := 1;
    while (Last + K * Step <= TextW) and (K <= 400) do
    begin
      AddStop(Last + K * Step, tkLeft, False);
      Inc(K);
    end;
  end;
  if Stops <> '' then
    Props := Props + '><style:tab-stops>' + Stops + '</style:tab-stops></style:paragraph-properties>'
  else
    Props := Props + '/>';
  Sig := Props;
  if FInHeader then
  begin
    Idx := FHParaSigs.IndexOf(UTF8Encode(Sig));
    if Idx < 0 then
      Idx := FHParaSigs.Add(UTF8Encode(Sig));
    Exit('HP' + UnicodeString(IntToStr(Idx + 1)));
  end;
  if FParaStyle <> nil then
    Sig := Sig + '|parent=' + OdfStyleName(FParaStyle);
  if AMaster >= 0 then
    Sig := Sig + '|master=' + UnicodeString(IntToStr(AMaster));
  Idx := FParaSigs.IndexOf(UTF8Encode(Sig));
  if Idx < 0 then
    Idx := FParaSigs.Add(UTF8Encode(Sig));
  Result := 'P' + UnicodeString(IntToStr(Idx + 1));
end;

{ Index of a picture in Pictures/, added on first use; pictures with the
  same bytes share one file. }
function TOdfExporter.PictureIndex(const AImage: IWpImage): Integer;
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

function TOdfExporter.PicturePath(AIndex: Integer): UnicodeString;
begin
  Result := 'Pictures/' + UnicodeString(IntToStr(AIndex + 1) + ImageExtension(FPics[AIndex].Format));
end;

{ Opens what the paragraph about to be written needs to sit in the lists:
  an item at ALevel of a list in style AKind (its number, just counted in
  FListNo, given as a start value where a reader counting on would show
  another), or for body text a further paragraph of the item open at its
  level (a list header when the level has none open).  Levels between get
  list items holding only the nested list.  As LibreOffice counts: a
  nested list counts its level from the start, and an item holding only a
  nested list starts its level when that has no count yet. }
procedure TOdfExporter.PlaceInList(AStyle: TListStyle; AKind, ALevel: Integer);
var
  K, Want: Integer;
  Attrs: UnicodeString;

  procedure OpenList(ADepth, AListKind: Integer);
  var
    J: Integer;
  begin
    Attrs := ' text:style-name="L' + UnicodeString(IntToStr(AListKind + 1)) + '"';
    if (ADepth = 1) and FLContinue then
      Attrs := Attrs + ' text:continue-numbering="true"';
    if ADepth = 1 then
    begin
      if not FLContinue then
        for J := 1 to MaxListLevel do
          FLUsed[J] := False;
      FLContinue := False;
    end;
    FBody.Append(UnicodeString('<text:list') + Attrs + UnicodeString('>'));
    { A nested list counts its level afresh. }
    if ADepth > 1 then
      for J := ADepth to MaxListLevel do
        FLUsed[J] := False;
    FLDepth := ADepth;
    FLKind[ADepth] := AListKind;
    FLOpen[ADepth] := 0;
    FLStylesUsed[AListKind] := True;
  end;

  { An item holding only the nested list below: it shows no number, but a
    level not yet counted starts there (LibreOffice), so that its next item
    counts on from the start value. }
  procedure OpenHolder;
  begin
    FBody.Append(UnicodeString('<text:list-item>'));
    FLOpen[FLDepth] := 1;
    if not FLUsed[FLDepth] then
    begin
      FLCnt[FLDepth] := 1;
      FLUsed[FLDepth] := True;
    end;
  end;

  procedure CloseOpenAt(ADepth: Integer);
  begin
    case FLOpen[ADepth] of
      1: FBody.Append(UnicodeString('</text:list-item>'));
      2: FBody.Append(UnicodeString('</text:list-header>'));
    end;
    FLOpen[ADepth] := 0;
  end;

begin
  if AStyle = lsBody then
  begin
    if FLDepth >= ALevel then
    begin
      CloseListsTo(ALevel);
      Exit;                          { a further paragraph of the open item }
    end;
    if FLDepth > 0 then
      AKind := FLKind[FLDepth]
    else
      AKind := 0;
    while FLDepth < ALevel do
    begin
      if (FLDepth > 0) and (FLOpen[FLDepth] = 0) then
        OpenHolder;
      OpenList(FLDepth + 1, AKind);
    end;
    FBody.Append(UnicodeString('<text:list-header>'));
    FLOpen[ALevel] := 2;
    Exit;
  end;
  { An item: back up to its level, in a list of its style. }
  if FLDepth >= ALevel then
  begin
    CloseListsTo(ALevel);
    CloseOpenAt(ALevel);
    if FLKind[ALevel] <> AKind then
    begin
      FBody.Append(UnicodeString('</text:list>'));
      FLDepth := ALevel - 1;
      if FLDepth = 0 then
        FLContinue := True;           { another style: the numbers go on }
    end;
  end;
  while FLDepth < ALevel do
  begin
    if (FLDepth > 0) and (FLOpen[FLDepth] = 0) then
      OpenHolder;
    OpenList(FLDepth + 1, AKind);
  end;
  Attrs := '';
  if AStyle = lsNumber then
  begin
    Want := FListNo.N[ALevel];
    if FLUsed[ALevel] then
      K := FLCnt[ALevel] + 1
    else
      K := 1;
    if K <> Want then
      Attrs := ' text:start-value="' + UnicodeString(IntToStr(Want)) + '"';
    FLCnt[ALevel] := Want;
    FLUsed[ALevel] := True;
  end;
  for K := ALevel + 1 to MaxListLevel do
    FLUsed[K] := False;
  FBody.Append(UnicodeString('<text:list-item') + Attrs + UnicodeString('>'));
  FLOpen[ALevel] := 1;
end;

function TOdfExporter.SplitTag(const ATag: UnicodeString; out ACountry: UnicodeString): UnicodeString;
var
  P: Integer;
begin
  P := Pos('-', ATag);
  if P = 0 then
    P := Pos('_', ATag);
  if P > 0 then
  begin
    Result := Copy(ATag, 1, P - 1);
    ACountry := Copy(ATag, P + 1, MaxInt);
    P := Pos('-', ACountry);
    if P > 0 then
      ACountry := Copy(ACountry, 1, P - 1);
  end
  else
  begin
    Result := ATag;
    ACountry := '';
  end;
  if Result = '' then
    Result := 'zxx';
end;

procedure TOdfExporter.StartCell(ASides: TCellSides; ASpan: Integer);
begin
  CloseCell;
  if not FRowOpen or (FRowCells >= FTblCols) then
    StartRow;
  ASpan := Max(1, Min(ASpan, FTblCols - FRowCells));
  FTblTags := FTblTags + '<table:table-cell table:style-name="' + CellStyle(ASides) + '"';
  if ASpan > 1 then
    FTblTags := FTblTags + ' table:number-columns-spanned="' + UnicodeString(IntToStr(ASpan)) + '"';
  FTblTags := FTblTags + ' office:value-type="string">';
  FCellOpen := True;
  FCellSpan := ASpan;
  Inc(FRowCells, ASpan);
end;

procedure TOdfExporter.StartRow;
begin
  CloseRow;
  FTblTags := FTblTags + '<table:table-row>';
  FRowOpen := True;
  FRowCells := 0;
end;

{ Columns are a text:section with a section style; a change of columns
  closes the open one and opens the next.  OpenOffice balances the columns
  of a section unless told not to. }
procedure TOdfExporter.SwitchColumns(const ACols: TColumnDef);
var
  Sig: UnicodeString;
  Idx: Integer;
begin
  if ColumnDefEquals(FCurCols, ACols) then
    Exit;
  if FCurCols.Count > 1 then
    FBody.Append(UnicodeString('</text:section>'));
  FCurCols := ACols;
  if ACols.Count <= 1 then
    Exit;
  if ACols.Balanced then
    Sig := 'false'
  else
    Sig := 'true';
  Sig := '<style:section-properties text:dont-balance-text-columns="' + Sig +
    '"><style:columns fo:column-count="' +
    UnicodeString(IntToStr(ACols.Count)) + '" fo:column-gap="' + Pt(ACols.Gap) +
    '"/></style:section-properties>';
  Idx := FSectSigs.IndexOf(UTF8Encode(Sig));
  if Idx < 0 then
    Idx := FSectSigs.Add(UTF8Encode(Sig));
  Inc(FSectCount);
  FBody.Append(UnicodeString('<text:section text:style-name="Sect' + IntToStr(Idx + 1) +
    '" text:name="Columns' + IntToStr(FSectCount) + '">'));
end;

{ The table codes of a paragraph, as tags to write before it.  A paragraph
  without them goes on in the open cell. }
procedure TOdfExporter.TableCodes(P: TParagraph);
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
end;

function TOdfExporter.TextPropsXml(const AFamily: UnicodeString; ASize: Double; ASuper, ABold,
  AItalic, AUnderline: Boolean; const ATag: UnicodeString): UnicodeString;
const
  Prefix: array[0..2] of UnicodeString = ('fo:', 'style:', 'style:');
  Suffix: array[0..2] of UnicodeString = ('', '-asian', '-complex');
var
  I: Integer;
  W, St: UnicodeString;
begin
  if ABold then W := 'bold' else W := 'normal';
  if AItalic then St := 'italic' else St := 'normal';
  Result := '<style:text-properties';
  for I := 0 to 2 do
  begin
    Result := Result + ' ' + Prefix[I] + 'font-family' + Suffix[I] + '="' + XmlEsc(AFamily) + '"';
    Result := Result + ' ' + Prefix[I] + 'font-size' + Suffix[I] + '="' + Pt(ASize) + '"';
    Result := Result + ' ' + Prefix[I] + 'font-weight' + Suffix[I] + '="' + W + '"';
    Result := Result + ' ' + Prefix[I] + 'font-style' + Suffix[I] + '="' + St + '"';
  end;
  if AUnderline then
    Result := Result + ' style:text-underline-style="solid" style:text-underline-width="auto"' +
      ' style:text-underline-color="font-color"'
  else
    Result := Result + ' style:text-underline-style="none"';
  { Raised, at 58% of the size (LibreOffice's own superscript). }
  if ASuper then
    Result := Result + ' style:text-position="super 58%"';
  Result := Result + LangAttrs(ATag) + '/>';
end;

function TOdfExporter.TextStyle(const AState: TFormattingState): UnicodeString;
var
  Sz: Double;
  Xml: UnicodeString;
  Idx: Integer;
begin
  Sz := EffectiveFontPoints(AState, FDef);
  if (FStyleSet = []) and (not AState.Bold) and (not AState.Italic) and (not AState.Underline) and
    (not AState.Superscript) and (AState.FontFamily = FDef.FontFamily) and (Abs(Sz - FDef.BaseFontSize) < 1e-6) and
    (AState.Language = FDef.Language) then
    Exit('');
  Xml := TextPropsXml(AState.FontFamily, Sz, AState.Superscript, AState.Bold, AState.Italic,
    AState.Underline,
    AState.Language);
  if FInHeader then
  begin
    Idx := FHTextSigs.IndexOf(UTF8Encode(Xml));
    if Idx < 0 then
      Idx := FHTextSigs.Add(UTF8Encode(Xml));
    Exit('HT' + UnicodeString(IntToStr(Idx + 1)));
  end;
  Idx := FTextSigs.IndexOf(UTF8Encode(Xml));
  if Idx < 0 then
    Idx := FTextSigs.Add(UTF8Encode(Xml));
  Result := 'T' + UnicodeString(IntToStr(Idx + 1));
end;

{ Text for a run.  Runs of spaces and the first space after a tab, a start or
  another space are written as <text:s>, because the format collapses them. }
function TOdfExporter.TextXml(const AText: UnicodeString; var APrevSpace: Boolean;
  ATrailing, ASkipFirstObject: Boolean; const AState: TFormattingState): UnicodeString;
var
  I, N, E: Integer;
  SB: TUnicodeStringBuilder;
  Lone: Boolean;
begin
  SB := TUnicodeStringBuilder.Create;
  try
    I := 1;
    while I <= Length(AText) do
    begin
      case AText[I] of
        #$FFFC:
          begin
            { The picture in force, unless this character belongs to a
              footnote or page number code just before it (not exported). }
            if not (ASkipFirstObject and (I = 1)) then
            begin
              SB.Append(FrameXml(AState));
              APrevSpace := False;
            end
            else if FPendingNote <> nil then
            begin
              SB.Append(NoteXml(FPendingNote));
              APrevSpace := False;
            end
            else if FFirstIsPage then
            begin
              SB.Append(UnicodeString('<text:page-number text:select-page="current" style:num-format="')).
                Append(FNumFormat).Append(UnicodeString('">1</text:page-number>'));
              APrevSpace := False;
            end;
            Inc(I);
          end;
        #9:
          begin
            SB.Append(UnicodeString('<text:tab/>'));
            APrevSpace := False;
            Inc(I);
          end;
        ' ':
          begin
            E := I;
            while (E < Length(AText)) and (AText[E + 1] = ' ') do
              Inc(E);
            N := E - I + 1;
            Lone := (not APrevSpace) and not (ATrailing and (E = Length(AText)));
            if Lone then
            begin
              SB.Append(UnicodeString(' '));
              Dec(N);
            end;
            if N > 0 then
            begin
              SB.Append(UnicodeString('<text:s'));
              if N > 1 then
                SB.Append(UnicodeString(' text:c="')).Append(UnicodeString(IntToStr(N))).
                  Append(UnicodeString('"'));
              SB.Append(UnicodeString('/>'));
            end;
            APrevSpace := True;
            I := E + 1;
          end;
        '&': begin SB.Append(UnicodeString('&amp;')); APrevSpace := False; Inc(I); end;
        '<': begin SB.Append(UnicodeString('&lt;')); APrevSpace := False; Inc(I); end;
        '>': begin SB.Append(UnicodeString('&gt;')); APrevSpace := False; Inc(I); end;
      else
        SB.Append(AText[I]);
        APrevSpace := False;
        Inc(I);
      end;
    end;
    Result := SB.ToString;
  finally
    SB.Free;
  end;
end;

destructor TOdfExporter.Destroy;
begin
  FBody.Free;
  FHParaSigs.Free;
  FHTextSigs.Free;
  FFrameSigs.Free;
  FSectSigs.Free;
  FCellSigs.Free;
  FHCellSigs.Free;
  FTextSigs.Free;
  FParaSigs.Free;
  inherited Destroy;
end;

function OdfNumFormat(S: TPageNumStyle): UnicodeString;
begin
  case S of
    psLowerRoman: Result := 'i';
    psUpperRoman: Result := 'I';
    psLowerLetter: Result := 'a';
    psUpperLetter: Result := 'A';
  else
    Result := '1';
  end;
end;

{ The header and footer contents of every master page that belongs to a
  section (made before styles.xml is written, which lists their styles). }
procedure TOdfExporter.MakeMasterContents;
var
  I: Integer;
  OddL, EvenL: TPageLook;

  { Masters are made in paragraph order, so a section's first page is on
    the first master of that section (a page setup change makes another). }
  function FirstOfSection(AMaster: Integer): Boolean;
  var
    K: Integer;
  begin
    for K := 0 to AMaster - 1 do
      if FMasters[K].Section = FMasters[AMaster].Section then
        Exit(False);
    Result := True;
  end;

begin
  for I := 0 to High(FMasters) do
  begin
    if FMasters[I].Section < 0 then
      Continue;
    OddL := OddNumberLook(FSections[FMasters[I].Section]);
    EvenL := EvenNumberLook(FSections[FMasters[I].Section]);
    FNumFormat := OdfNumFormat(FSections[FMasters[I].Section].Style);
    FMasters[I].Header := LookXml(OddL, False);
    FMasters[I].Footer := LookXml(OddL, True);
    FMasters[I].HeaderLeft := '';
    FMasters[I].FooterLeft := '';
    FMasters[I].HeaderFirst := '';
    FMasters[I].FooterFirst := '';
    { A first page of its own (a suppress code there).  Its look is the
      section's with parts left out, so an empty one is what is written. }
    if FSections[FMasters[I].Section].HasFirst and FirstOfSection(I) then
      with FSections[FMasters[I].Section] do
      begin
        if LookKey(First, False) <> LookKey(OddNumberLook(FSections[FMasters[I].Section]), False) then
        begin
          FMasters[I].HeaderFirst := LookXml(First, False);
          if FMasters[I].HeaderFirst = '' then
            FMasters[I].HeaderFirst := '<text:p/>';
        end;
        if LookKey(First, True) <> LookKey(OddNumberLook(FSections[FMasters[I].Section]), True) then
        begin
          FMasters[I].FooterFirst := LookXml(First, True);
          if FMasters[I].FooterFirst = '' then
            FMasters[I].FooterFirst := '<text:p/>';
        end;
      end;
    if FEvenOdd then
    begin
      if LookKey(OddL, False) <> LookKey(EvenL, False) then
      begin
        FMasters[I].HeaderLeft := LookXml(EvenL, False);
        if FMasters[I].HeaderLeft = '' then
          FMasters[I].HeaderLeft := '<text:p/>';
        if FMasters[I].Header = '' then
          FMasters[I].Header := '<text:p/>';
      end;
      if LookKey(OddL, True) <> LookKey(EvenL, True) then
      begin
        FMasters[I].FooterLeft := LookXml(EvenL, True);
        if FMasters[I].FooterLeft = '' then
          FMasters[I].FooterLeft := '<text:p/>';
        if FMasters[I].Footer = '' then
          FMasters[I].Footer := '<text:p/>';
      end;
    end;
  end;
  FNumFormat := '1';
end;

function TOdfExporter.StylesXml: UnicodeString;
var
  SB: TUnicodeStringBuilder;
  I: Integer;
  Name, Orient: UnicodeString;
  Setup: TPageSetup;
  Top, Bottom, HGap, FGap, NumH: Double;
  HasH, HasF: Boolean;

  { True when the master's header (or footer) holds text, not only a page
    number. }
  function HoldsText(AMaster: Integer; AFooter: Boolean): Boolean;
  var
    A, B: TPageLook;
  begin
    if FMasters[AMaster].Section < 0 then
      Exit(False);
    A := FSections[FMasters[AMaster].Section].Odd;
    B := EvenLook(FSections[FMasters[AMaster].Section]);
    if AFooter then
      Result := (Length(A.Footers) > 0) or (Length(B.Footers) > 0)
    else
      Result := (Length(A.Headers) > 0) or (Length(B.Headers) > 0);
  end;

begin
  SB := TUnicodeStringBuilder.Create;
  try
    SB.Append(UnicodeString('<?xml version="1.0" encoding="UTF-8"?>' + LineEnding));
    SB.Append(UnicodeString('<office:document-styles' + NsDecl + ' office:version="1.3">'));
    SB.Append(UnicodeString('<office:styles><style:default-style style:family="paragraph">'));
    SB.Append(UnicodeString('<style:paragraph-properties style:tab-stop-distance="')).
      Append(Pt(FDef.DefaultTabInterval)).Append(UnicodeString('"/>'));
    SB.Append(TextPropsXml(FDef.FontFamily, FDef.BaseFontSize, False, False, False, False,
      FDef.Language));
    SB.Append(UnicodeString('</style:default-style>'));
    SB.Append(UnicodeString('<style:style style:name="Standard" style:family="paragraph" ' +
      'style:class="text"/>'));
    for I := 0 to FDoc.StyleCount - 1 do
      SB.Append(ParagraphStyleXml(FDoc.Styles[I]));
    { The parent of the frames that hold a footnote's tables. }
    SB.Append(UnicodeString('<style:style style:name="Frame" style:family="graphic">' +
      '<style:graphic-properties draw:fill="none" fo:border="none" fo:padding="0pt"/>' +
      '</style:style>' +
      { Notes numbered as OpenWP numbers them. }
      '<text:notes-configuration text:note-class="footnote" style:num-format="' +
      OdfNumFormat(FDoc.FootnoteStyle) + '" ' +
      'text:start-value="0" text:footnotes-position="page" text:start-numbering-at="document"/>' +
      '<text:notes-configuration text:note-class="endnote" style:num-format="' +
      OdfNumFormat(FDoc.EndnoteStyle) + '" ' +
      'text:start-value="0"/></office:styles>'));
    SB.Append(UnicodeString('<office:automatic-styles>'));
    { The styles of header and footer text, and of the page number. }
    for I := 0 to FHTextSigs.Count - 1 do
      SB.Append(UnicodeString('<style:style style:name="HT')).Append(UnicodeString(IntToStr(I + 1))).
        Append(UnicodeString('" style:family="text">')).Append(UTF8Decode(FHTextSigs[I])).
        Append(UnicodeString('</style:style>'));
    SB.Append(FHTblStyleXml);
    for I := 0 to FHCellSigs.Count - 1 do
      SB.Append(UnicodeString('<style:style style:name="HCell')).Append(UnicodeString(IntToStr(I + 1))).
        Append(UnicodeString('" style:family="table-cell">')).Append(UTF8Decode(FHCellSigs[I])).
        Append(UnicodeString('</style:style>'));
    for I := 0 to FHParaSigs.Count - 1 do
      SB.Append(UnicodeString('<style:style style:name="HP')).Append(UnicodeString(IntToStr(I + 1))).
        Append(UnicodeString('" style:family="paragraph" style:parent-style-name="Standard">')).
        Append(UTF8Decode(FHParaSigs[I])).Append(UnicodeString('</style:style>'));
    SB.Append(UnicodeString('<style:style style:name="HNumL" style:family="paragraph" ' +
      'style:parent-style-name="Standard"><style:paragraph-properties fo:text-align="start"/></style:style>' +
      '<style:style style:name="HNumC" style:family="paragraph" style:parent-style-name="Standard">' +
      '<style:paragraph-properties fo:text-align="center"/></style:style>' +
      '<style:style style:name="HNumR" style:family="paragraph" style:parent-style-name="Standard">' +
      '<style:paragraph-properties fo:text-align="end"/></style:style>'));
    NumH := FDef.BaseFontSize * 1.2;
    for I := 0 to High(FMasters) do
    begin
      Setup := FMasters[I].Setup;
      if Setup.Width > Setup.Height then
        Orient := 'landscape'
      else
        Orient := 'portrait';
      { A header with text takes its room from the top of the text area, as
        in OpenWP; one with only a page number sits in the margin. }
      HasH := FMasters[I].Header <> '';
      HasF := FMasters[I].Footer <> '';
      Top := Setup.MarginTop;
      Bottom := Setup.MarginBottom;
      HGap := 12;
      FGap := 12;
      if HasH and not HoldsText(I, False) then
      begin
        Top := Max(0, (Setup.MarginTop - NumH) / 2);
        HGap := Max(0, Setup.MarginTop - Top - NumH);
      end;
      if HasF and not HoldsText(I, True) then
      begin
        Bottom := Max(0, (Setup.MarginBottom - NumH) / 2);
        FGap := Max(0, Setup.MarginBottom - Bottom - NumH);
      end;
      SB.Append(UnicodeString('<style:page-layout style:name="PL')).
        Append(UnicodeString(IntToStr(I + 1))).Append(UnicodeString('">')).
        Append(UnicodeString('<style:page-layout-properties fo:page-width="')).Append(Pt(Setup.Width)).
        Append(UnicodeString('" fo:page-height="')).Append(Pt(Setup.Height)).
        Append(UnicodeString('" style:print-orientation="')).Append(Orient).
        Append(UnicodeString('" fo:margin-top="')).Append(Pt(Top)).
        Append(UnicodeString('" fo:margin-bottom="')).Append(Pt(Bottom)).
        Append(UnicodeString('" fo:margin-left="')).Append(Pt(Setup.MarginLeft)).
        Append(UnicodeString('" fo:margin-right="')).Append(Pt(Setup.MarginRight)).
        Append(UnicodeString('" style:writing-mode="lr-tb"/>'));
      if HasH then
        SB.Append(UnicodeString('<style:header-style><style:header-footer-properties ' +
          'fo:min-height="0pt" fo:margin-bottom="')).Append(Pt(HGap)).
          Append(UnicodeString('" style:dynamic-spacing="false"/></style:header-style>'));
      if HasF then
        SB.Append(UnicodeString('<style:footer-style><style:header-footer-properties ' +
          'fo:min-height="0pt" fo:margin-top="')).Append(Pt(FGap)).
          Append(UnicodeString('" style:dynamic-spacing="false"/></style:footer-style>'));
      SB.Append(UnicodeString('</style:page-layout>'));
    end;
    SB.Append(UnicodeString('</office:automatic-styles><office:master-styles>'));
    for I := 0 to High(FMasters) do
    begin
      if I = 0 then
        Name := 'Standard'
      else
        Name := 'Section' + UnicodeString(IntToStr(I + 1));
      SB.Append(UnicodeString('<style:master-page style:name="')).Append(Name).
        Append(UnicodeString('" style:page-layout-name="PL')).Append(UnicodeString(IntToStr(I + 1))).
        Append(UnicodeString('">'));
      if FMasters[I].Header <> '' then
        SB.Append(UnicodeString('<style:header>')).Append(FMasters[I].Header).
          Append(UnicodeString('</style:header>'));
      if FMasters[I].HeaderLeft <> '' then
        SB.Append(UnicodeString('<style:header-left>')).Append(FMasters[I].HeaderLeft).
          Append(UnicodeString('</style:header-left>'));
      if FMasters[I].HeaderFirst <> '' then
        SB.Append(UnicodeString('<style:header-first>')).Append(FMasters[I].HeaderFirst).
          Append(UnicodeString('</style:header-first>'));
      if FMasters[I].Footer <> '' then
        SB.Append(UnicodeString('<style:footer>')).Append(FMasters[I].Footer).
          Append(UnicodeString('</style:footer>'));
      if FMasters[I].FooterLeft <> '' then
        SB.Append(UnicodeString('<style:footer-left>')).Append(FMasters[I].FooterLeft).
          Append(UnicodeString('</style:footer-left>'));
      if FMasters[I].FooterFirst <> '' then
        SB.Append(UnicodeString('<style:footer-first>')).Append(FMasters[I].FooterFirst).
          Append(UnicodeString('</style:footer-first>'));
      SB.Append(UnicodeString('</style:master-page>'));
    end;
    SB.Append(UnicodeString('</office:master-styles></office:document-styles>'));
    Result := SB.ToString;
  finally
    SB.Free;
  end;
end;

{ ---- lists ---- }


procedure BuildOdtParts(Doc: TDocument; Parts: TPackageParts);
var
  X: TOdfExporter;
begin
  X := TOdfExporter.Create(Doc);
  try
    X.Build(Parts);
  finally
    X.Free;
  end;
end;

procedure SaveDocumentAsOdt(Doc: TDocument; const AFileName: string);
var
  Parts: TPackageParts;
begin
  Parts := TPackageParts.Create;
  try
    BuildOdtParts(Doc, Parts);
    WritePackageFile(AFileName, Parts, 'mimetype');
  finally
    Parts.Free;
  end;
end;

{ =================================================================== }
{ import                                                               }
{ =================================================================== }

type
  TOdfTab = record
    Pos: Double;             { relative to the left margin, in points }
    Kind: TTabKind;
    Leader: Boolean;
  end;

  TOdfStyle = class
  public
    Cols: TColumnDef;        { a section style's columns }
    Common: Boolean;         { in office:styles (a named style), not automatic }
    DisplayName: string;     { style:display-name, '' when the same as Name }
    HasTabs: Boolean;
    Name, Family, Parent, MasterPage: string;
    Props: TStringList;      { name=value, own properties only }
    Tabs: array of TOdfTab;
    constructor Create;
    destructor Destroy; override;
  end;

  TOdfRun = record
    Text: UnicodeString;
    IsBreak: Boolean;
    Props: TStringList;
    Image: IWpImage;                 { a picture, shown by the object character in Text }
    ImgWidth: Double;
    ImgPlace: TImagePlacement;
    Code: TInlineElement;            { a footnote or page number before Text (owned) }
  end;

  { A master page's header and footer elements (in styles.xml, alive while
    the file is read); nil when it has none, or one that is not shown. }
  TOdfMaster = record
    Name: string;
    Header, HeaderLeft, Footer, FooterLeft: TDOMElement;
    HeaderFirst, FooterFirst: TDOMElement;   { first page (ODF 1.3) }
  end;

  { The header or footer of one kind in effect: its occurrence and text (owned
    by its code in the document); Active False when there is none. }
  TOdfHFState = record
    Active: Boolean;
    Occ: THFOccurrence;
    Content: TDocument;
  end;

  TOdfPicture = record
    Image: IWpImage;
    Width: Double;
    Place: TImagePlacement;
  end;

  TOdfImporter = class
  private
    FBeforeStyle: TFormattingState;
    FBorrowed: Boolean;              { the style tables are the parent's }
    FCurMaster: string;
    FDefaultProps: TStringList;      { paragraph family default-style }
    FDoc: TDocument;
    FFirstMaster: string;
    FFirstParagraph: Boolean;
    FFonts: TStringList;             { font-face name = family }
    FHF: array[THeaderFooterKind] of TOdfHFState;
    FHFDone: Boolean;
    FHFMaster: string;               { the master page whose headers are in effect }
    FInTbl: Boolean;                 { reading a table (one inside it is read as paragraphs) }
    FItemHeader: Boolean;            { ... a list header: no number }
    FItemLevel, FItemNumber: Integer;
    FItemPending: Boolean;           { the next paragraph starts a list item }
    FItemScheme: TNumberScheme;
    FItemStartValue: Integer;        { text:start-value of that item, or 0 }
    FItemStyle: TListStyle;          { list formatting of the paragraph being emitted }
    FLayouts: TStringList;           { name -> setup (objects as pointers) }
    FLayoutSetups: array of TPageSetup;
    FListCounts: array[1..MaxListLevel] of Integer;   { the source's numbers }
    FListKinds: TStringList;         { "list style/level" -> kind, "list style" -> scheme }
    FListNo: TListCounters;          { the counters as OpenWP will count }
    FListStack: array of string;     { list style of each open text:list }
    { Headers, footers and notes. }
    FMasterEls: array of TOdfMaster;
    FMasters: TStringList;           { master name -> layout name }
    FNumPos: TPageNumPosition;
    FNumStyle: TPageNumStyle;
    { Paragraph styles, as in the Word importer. }
    FParaStyle: IParagraphStyle;
    FParts: TPackageParts;
    FPendingPics: array of TOdfPicture;   { page-anchored frames outside paragraphs }
    FPendTbl: array of TInlineElement;   { table codes for the start of the next paragraph }
    FPrevSpace: Boolean;
    FReadingCommon: Boolean;          { reading office:styles }
    FRunCount: Integer;
    FRuns: array of TOdfRun;
    FSkip: TDOMNode;                 { a paragraph not to read (a page number one) }
    FState: TFormattingState;
    FStyled: Boolean;
    FStyledFrom: Integer;
    FStyles: TStringList;            { family|name -> TOdfStyle }
    FSub: Boolean;                   { reading a header, footer or note's text }
    FTabsFromIndent: Boolean;        { stops measured from the start indent, not the margin }
    FWantCols: TColumnDef;           { columns of the text:section being read }
    procedure AddPending(ACode: TInlineElement);
    procedure AddPicture(const APic: TOdfPicture; AProps: TStringList);
    procedure AddRun(const AText: UnicodeString; ABreak: Boolean; AProps: TStringList);
    procedure AddText(const AValue: UnicodeString; AProps: TStringList);
    procedure ApplyMasterHF(APar: TParagraph);
    function CellSidesOf(const AStyle: string): TCellSides;
    procedure CollectInline(Node: TDOMNode; AProps: TStringList);
    procedure CountHolderItem;
    procedure EmitParagraphCodes(const AProps: TStringList; const ATabs: TTabSet;
      AHasTabs: Boolean; const AMaster: string);
    procedure EmitRun(const ARun: TOdfRun);
    function FindStyle(const AFamily, AName: string): TOdfStyle;
    procedure FinishBlocks;
    procedure FinishStyled;
    function FramePicture(E: TDOMElement; out APic: TOdfPicture): Boolean;
    procedure GiveStyleCodes(const AStyle: IParagraphStyle; const AName: string);
    function ImportContent(ANode, ASkip: TDOMNode): TDocument;
    function ImportedStyle(const AName: string; AOutline: Integer): IParagraphStyle;
    procedure ImportParagraph(El: TDOMElement);
    procedure ImportTable(El: TDOMElement);
    function Key(const AFamily, AName: string): string;
    procedure ListItemOf;
    function MasterOf(const AName: string): TOdfMaster;
    procedure MergeStyle(const AFamily, AName: string; AInto: TStringList;
      var ATabs: TTabSet; var AHasTabs: Boolean; var AMaster: string; ADepth: Integer);
    function NumberParagraph(AEl: TDOMElement; AFooter: Boolean; out AAlign: Integer;
      out AStyle: TPageNumStyle): TDOMNode;
    procedure PlaceSide(APar: TParagraph; AOdd, AEven: TDOMElement; AKindA, AKindB: THeaderFooterKind;
      AFooter: Boolean);
    procedure ReadListStyle(El: TDOMElement);
    procedure ReadProps(El: TDOMElement; AInto: TStringList);
    procedure ReadSectionColumns(El: TDOMElement; AStyle: TOdfStyle);
    procedure ReadStyle(El: TDOMElement);
    procedure ReadStyleElements(Root: TDOMNode);
    procedure ReadTabs(El: TDOMElement; AStyle: TOdfStyle);
    function ResolveFont(const AProps: TStringList; const ABase: string): UnicodeString;
    procedure SetHF(APar: TParagraph; AKind: THeaderFooterKind; AOcc: THFOccurrence;
      AContent: TDocument);
    procedure SetupDefaults(StylesRoot: TDOMElement);
    function SetupFor(const AMaster: string): TPageSetup;
    procedure StartStyled(APar: TParagraph);
    procedure WalkBlocks(Node: TDOMNode);

  public
    constructor Create(ADoc: TDocument);
    constructor CreateChild(AParent: TOdfImporter; ADoc: TDocument);
    procedure Load(Parts: TPackageParts);
    destructor Destroy; override;
  end;

constructor TOdfStyle.Create;
begin
  inherited Create;
  Props := TStringList.Create;
  Props.CaseSensitive := True;
end;

destructor TOdfStyle.Destroy;
begin
  Props.Free;
  inherited Destroy;
end;

{ Lengths: number plus unit (pt, in, cm, mm, pc, px). }
function ParseLength(const AText: string; out APoints: Double): Boolean;
var
  S, U: string;
  I: Integer;
  V: Double;
  FS: TFormatSettings;
begin
  S := Trim(AText);
  Result := False;
  I := Length(S);
  while (I > 0) and (S[I] in ['a'..'z', 'A'..'Z']) do
    Dec(I);
  U := LowerCase(Copy(S, I + 1, MaxInt));
  S := Copy(S, 1, I);
  FS := DefaultFormatSettings;
  FS.DecimalSeparator := '.';
  if (S = '') or not TryStrToFloat(S, V, FS) then
    Exit;
  if (U = 'pt') or (U = '') then APoints := V
  else if U = 'in' then APoints := V * 72
  else if U = 'cm' then APoints := V * 72 / 2.54
  else if U = 'mm' then APoints := V * 72 / 25.4
  else if U = 'pc' then APoints := V * 12
  else if U = 'px' then APoints := V * 0.75
  else Exit;
  Result := True;
end;

{ True when a border value (fo:border-bottom="0.5pt solid #000000") draws a
  line: not none, not hidden, and not of no width. }
function BorderIsLine(const AValue: string): Boolean;
var
  T: string;
  W: Double;
begin
  T := LowerCase(Trim(AValue));
  Result := (T <> '') and (T <> 'none') and (Pos('hidden', T) = 0);
  if Result and ParseLength(Copy(T, 1, Pos(' ', T + ' ') - 1), W) then
    Result := W > 0;
end;

function ParsePercent(const AText: string; out APercent: Double): Boolean;
var
  S: string;
  FS: TFormatSettings;
begin
  S := Trim(AText);
  Result := (S <> '') and (S[Length(S)] = '%');
  if Result then
  begin
    FS := DefaultFormatSettings;
    FS.DecimalSeparator := '.';
    Result := TryStrToFloat(Copy(S, 1, Length(S) - 1), APercent, FS);
  end;
end;

{ A horizontal line's options from a bottom border ("3pt double #000000"),
  its double line's widths ("inner gap outer") and the padding above it. }
function RuleOptionsOf(const ABorder, AWidths, APadding: string): THorzLineOptions;
var
  Words: TStringArray;
  T, Inner, Outer, Pad: Double;
  K: string;
begin
  Result := DefaultLineOptions;
  Words := LowerCase(Trim(ABorder)).Split([' '], TStringSplitOptions.ExcludeEmpty);
  T := 0;
  if (Length(Words) > 0) and not ParseLength(Words[0], T) then
    T := 0;
  K := '';
  if Length(Words) > 1 then
    K := Words[1];
  if K = 'double' then
  begin
    Result.Style := lnDouble;
    Words := Trim(AWidths).Split([' '], TStringSplitOptions.ExcludeEmpty);
    if (Length(Words) = 3) and ParseLength(Words[0], Inner) and ParseLength(Words[2], Outer) then
    begin
      if Inner > Outer * 1.5 then
        Result.Style := lnThickThin
      else if Outer > Inner * 1.5 then
        Result.Style := lnThinThick;
    end;
  end
  else if K = 'dashed' then
    Result.Style := lnDashed
  else if K = 'dotted' then
    Result.Style := lnDotted
  else if T >= 4.5 then
    Result.Style := lnExtraThick
  else if T >= 2 then
    Result.Style := lnThick;
  if (T > 0) and (Abs(T - StyleThickness(Result.Style)) > 0.25) and
    not ((Result.Style = lnSingle) and (T < 1)) then
    Result.Thickness := T;
  if ParseLength(Trim(APadding), Pad) and (Abs(Pad - 2) > 0.01) then
    Result.SpaceAbove := Pad;
end;

constructor TOdfImporter.Create(ADoc: TDocument);
begin
  inherited Create;
  FDoc := ADoc;
  FStyles := TStringList.Create;
  FStyles.OwnsObjects := True;
  FStyles.CaseSensitive := True;
  FDefaultProps := TStringList.Create;
  FDefaultProps.CaseSensitive := True;
  FFonts := TStringList.Create;
  FFonts.CaseSensitive := True;
  FLayouts := TStringList.Create;
  FLayouts.CaseSensitive := True;
  FMasters := TStringList.Create;
  FMasters.CaseSensitive := True;
  FListKinds := TStringList.Create;
  FListKinds.CaseSensitive := True;
  ResetListCounters(FListNo);
  FNumPos := ppNone;
  FNumStyle := psArabic;
end;

{ An importer for the text of a header, footer or note, into ADoc: it uses
  the parent's styles, fonts and pages, and makes no paragraph styles (the
  text keeps its formatting as codes). }
constructor TOdfImporter.CreateChild(AParent: TOdfImporter; ADoc: TDocument);
begin
  Create(ADoc);
  FListKinds.Free;
  FMasters.Free;
  FLayouts.Free;
  FFonts.Free;
  FDefaultProps.Free;
  FStyles.Free;
  FBorrowed := True;
  FSub := True;
  FStyles := AParent.FStyles;
  FDefaultProps := AParent.FDefaultProps;
  FFonts := AParent.FFonts;
  FLayouts := AParent.FLayouts;
  FLayoutSetups := AParent.FLayoutSetups;
  FMasters := AParent.FMasters;
  FListKinds := AParent.FListKinds;
  FParts := AParent.FParts;
  FTabsFromIndent := AParent.FTabsFromIndent;
  FCurMaster := AParent.FCurMaster;
  FState := DefaultFormattingState(ADoc.Defaults);
  FWantCols := NoColumns;
  FFirstParagraph := True;
end;

procedure TOdfImporter.AddPending(ACode: TInlineElement);
begin
  SetLength(FPendTbl, Length(FPendTbl) + 1);
  FPendTbl[High(FPendTbl)] := ACode;
end;

procedure TOdfImporter.AddPicture(const APic: TOdfPicture; AProps: TStringList);
begin
  AddRun(UnicodeString(WideChar(ObjectCharacter)), False, AProps);
  FRuns[FRunCount - 1].Image := APic.Image;
  FRuns[FRunCount - 1].ImgWidth := APic.Width;
  FRuns[FRunCount - 1].ImgPlace := APic.Place;
  FPrevSpace := False;
end;

procedure TOdfImporter.AddRun(const AText: UnicodeString; ABreak: Boolean; AProps: TStringList);
var
  R: TStringList;
begin
  if FRunCount >= Length(FRuns) then
    SetLength(FRuns, FRunCount + 16);
  FRuns[FRunCount].Text := AText;
  FRuns[FRunCount].IsBreak := ABreak;
  FRuns[FRunCount].Image := nil;
  FRuns[FRunCount].Code := nil;
  R := TStringList.Create;
  R.CaseSensitive := True;
  R.Assign(AProps);
  FRuns[FRunCount].Props := R;
  Inc(FRunCount);
end;

{ Ordinary text: runs of white space collapse to one space and the paragraph
  starts without one. }
procedure TOdfImporter.AddText(const AValue: UnicodeString; AProps: TStringList);
var
  SB: TUnicodeStringBuilder;
  I: Integer;
  C: WideChar;
begin
  SB := TUnicodeStringBuilder.Create;
  try
    for I := 1 to Length(AValue) do
    begin
      C := AValue[I];
      if (C = ' ') or (C = #9) or (C = #10) or (C = #13) then
      begin
        if not FPrevSpace then
        begin
          SB.Append(UnicodeString(' '));
          FPrevSpace := True;
        end;
      end
      else if Ord(C) >= 32 then
      begin
        SB.Append(C);
        FPrevSpace := False;
      end;
    end;
    if SB.Length > 0 then
      AddRun(SB.ToString, False, AProps);
  finally
    SB.Free;
  end;
end;

{ The sides of a table-cell style that have a line. }
function TOdfImporter.CellSidesOf(const AStyle: string): TCellSides;
const
  SideName: array[TCellSide] of string = ('left', 'top', 'right', 'bottom');
var
  St: TOdfStyle;
  C: TCellSide;
  All, V: string;


begin
  Result := [];
  St := FindStyle('table-cell', AStyle);
  if St = nil then
    Exit;
  All := St.Props.Values['fo:border'];
  for C := Low(TCellSide) to High(TCellSide) do
  begin
    V := St.Props.Values['fo:border-' + SideName[C]];
    if V = '' then
      V := All;
    if BorderIsLine(V) then
      Include(Result, C);
  end;
end;

procedure TOdfImporter.CollectInline(Node: TDOMNode; AProps: TStringList);
var
  C: TDOMNode;
  E: TDOMElement;
  Name: string;
  N, I: Integer;
  Merged: TStringList;
  T: TTabSet;
  HT: Boolean;
  M: string;
  Spaces: UnicodeString;
  Pic: TOdfPicture;
  D: TDOMNode;
  Content: TDocument;
begin
  C := Node.FirstChild;
  while C <> nil do
  begin
    case C.NodeType of
      TEXT_NODE, CDATA_SECTION_NODE:
        AddText(C.NodeValue, AProps);
      ELEMENT_NODE:
        begin
          E := TDOMElement(C);
          Name := string(UTF8Encode(E.NodeName));
          if Name = 'text:s' then
          begin
            N := StrToIntDef(AttrUtf8(E, 'text:c'), 1);
            if N < 1 then N := 1;
            if N > 10000 then N := 10000;
            Spaces := '';
            for I := 1 to N do
              Spaces := Spaces + ' ';
            AddRun(Spaces, False, AProps);
            FPrevSpace := True;
          end
          else if Name = 'text:tab' then
          begin
            AddRun(#9, False, AProps);
            FPrevSpace := False;
          end
          else if Name = 'text:line-break' then
          begin
            AddRun('', True, AProps);
            FPrevSpace := True;
          end
          else if Name = 'draw:frame' then
          begin
            if FramePicture(E, Pic) then
              AddPicture(Pic, AProps);
          end
          else if Name = 'draw:a' then
            CollectInline(E, AProps)      { a link around a frame }
          else if Name = 'text:note' then
          begin
            { A footnote or an endnote: its body's text; the citation is
              drawn by OpenWP. }
            D := E.FirstChild;
            while (D <> nil) and not ((D.NodeType = ELEMENT_NODE) and (D.NodeName = 'text:note-body')) do
              D := D.NextSibling;
            if D <> nil then
              Content := ImportContent(D, nil)
            else
              Content := NewContentDocument(FDoc.Defaults);
            { The number takes the look of the text before it (a note is
              often outside the span its word is in). }
            if FRunCount > 0 then
              AddRun(WideChar($FFFC), False, FRuns[FRunCount - 1].Props)
            else
              AddRun(WideChar($FFFC), False, AProps);
            FRuns[FRunCount - 1].Code := TFootnoteElement.Create(Content,
              E.GetAttribute('text:note-class') = 'endnote');
            FPrevSpace := False;
          end
          else if (Name = 'text:page-number') and FSub then
          begin
            AddRun(WideChar($FFFC), False, AProps);
            FRuns[FRunCount - 1].Code := TPageNumberElement.Create;
            FPrevSpace := False;
          end
          else if (Name = 'text:annotation') or
            (Name = 'text:soft-page-break') or (Name = 'text:bookmark') or
            (Name = 'text:bookmark-start') or (Name = 'text:bookmark-end') or
            (Name = 'text:change') or (Name = 'text:change-start') or
            (Name = 'text:change-end') or (Name = 'text:tracked-changes') or
            (Copy(Name, 1, 5) = 'draw:') or (Copy(Name, 1, 7) = 'office:') then
            { skipped }
          else
          begin
            Merged := TStringList.Create;
            try
              Merged.CaseSensitive := True;
              Merged.Assign(AProps);
              if (Name = 'text:span') and HasAttr(E, 'text:style-name') then
              begin
                HT := False;
                T := EmptyTabSet;
                M := '';
                MergeStyle('text', AttrUtf8(E, 'text:style-name'), Merged, T, HT, M, 0);
              end
              else if (Name = 'text:a') and HasAttr(E, 'text:style-name') then
              begin
                HT := False;
                T := EmptyTabSet;
                M := '';
                MergeStyle('text', AttrUtf8(E, 'text:style-name'), Merged, T, HT, M, 0);
              end;
              CollectInline(E, Merged);
            finally
              Merged.Free;
            end;
          end;
        end;
    end;
    C := C.NextSibling;
  end;
end;

{ An item holding only a nested list, at a numbered level with no count
  yet: the level starts there (at the item's start value or the level's),
  so that its next item counts on from it. }
procedure TOdfImporter.CountHolderItem;
var
  Name, Kind: string;
  Lvl: Integer;
begin
  Lvl := Min(Length(FListStack), MaxListLevel);
  Name := FListStack[High(FListStack)];
  Kind := FListKinds.Values[Name + '/' + IntToStr(Lvl)];
  if (Kind <> '') and (Kind[1] = 'n') and (FListCounts[Lvl] = 0) then
  begin
    if FItemStartValue > 0 then
      FListCounts[Lvl] := FItemStartValue
    else
      FListCounts[Lvl] := StrToIntDef(Copy(Kind, 2, MaxInt), 1);
  end;
end;

procedure TOdfImporter.EmitParagraphCodes(const AProps: TStringList; const ATabs: TTabSet;
  AHasTabs: Boolean; const AMaster: string);
var
  V, L, R, F, Bf, Af, Lh, Hh: Double;
  Pc, StartMargin: Double;
  Align: TParagraphAlign;
  S, Mp: string;
  Tabs: TTabSet;
  I: Integer;
  NewSetup: TPageSetup;

  function Len(const AName: string; AFallback: Double): Double;
  var
    X: Double;
    Raw: string;
  begin
    Result := AFallback;
    Raw := AProps.Values[AName];
    if (Raw = '') and ((AName = 'fo:margin-left') or (AName = 'fo:margin-right') or
      (AName = 'fo:margin-top') or (AName = 'fo:margin-bottom')) then
      Raw := AProps.Values['fo:margin'];
    if (Raw <> '') and ParseLength(Raw, X) then
      Result := X;
  end;

begin
  { Page setup: a different master page starts a new section. }
  Mp := AMaster;
  if (Mp <> '') and (Mp <> FCurMaster) and (FMasters.IndexOfName(Mp) >= 0) and not FSub then
  begin
    NewSetup := SetupFor(Mp);
    FCurMaster := Mp;
    if not PageSetupEquals(FState.PageSetup, NewSetup) then
    begin
      FDoc.AppendElement(FDoc.Paragraphs[FDoc.ParagraphCount - 1], TPageSetupElement.Create(NewSetup));
      FState.PageSetup := NewSetup;
    end;
  end;
  if not ColumnDefEquals(FState.Columns, FWantCols) then
  begin
    FDoc.AppendElement(FDoc.Paragraphs[FDoc.ParagraphCount - 1], TColumnsElement.Create(FWantCols));
    FState.Columns := FWantCols;
  end;

  S := AProps.Values['fo:text-align'];
  if S = 'center' then Align := paCenter
  else if (S = 'right') or (S = 'end') then Align := paRight
  else if S = 'left' then Align := paLeft
  else if (S = 'justify') or (S = 'justified') then Align := paJustify
  else Align := paStart;
  if Align <> FState.Alignment then
  begin
    FDoc.AppendElement(FDoc.Paragraphs[FDoc.ParagraphCount - 1], TAlignmentElement.Create(Align));
    FState.Alignment := Align;
  end;

  L := Len('fo:margin-left', 0);
  R := Len('fo:margin-right', 0);
  F := Len('fo:text-indent', 0);
  { In a right-to-left paragraph fo:margin-left is the start margin, on the
    right (as LibreOffice shows it). }
  { Tab stops are measured from the start indent, unless the document says
    they are measured from the margin (LibreOffice's TabsRelativeToIndent,
    false in documents that came from Word). }
  if FTabsFromIndent then
    StartMargin := L
  else
    StartMargin := 0;
  S := AProps.Values['style:writing-mode'];
  if (S = 'rl-tb') or (S = 'tb-rl') then
  begin
    V := L;
    L := R;
    R := V;
  end;
  { OpenWP indents list levels itself (and places the marker): an indent the
    paragraph has of its own replaces the list's in OpenDocument, so the
    level's indent comes off it, and the first-line indent goes. }
  if FItemStyle <> lsNone then
  begin
    if (S = 'rl-tb') or (S = 'tb-rl') then
      R := Max(0, R - ListTextIndent(FItemLevel))
    else
      L := Max(0, L - ListTextIndent(FItemLevel));
    F := 0;
  end;
  if (Abs(L - FState.LeftIndent) > 1e-6) or (Abs(R - FState.RightIndent) > 1e-6) or
    (Abs(F - FState.FirstLineIndent) > 1e-6) then
  begin
    if L < 0 then L := 0;
    if R < 0 then R := 0;
    FDoc.AppendElement(FDoc.Paragraphs[FDoc.ParagraphCount - 1], TIndentElement.Create(L, R, F));
    FState.LeftIndent := L;
    FState.RightIndent := R;
    FState.FirstLineIndent := F;
  end;

  Bf := Len('fo:margin-top', 0);
  Af := Len('fo:margin-bottom', 0);
  Lh := 1.0;
  Hh := 0;
  S := AProps.Values['fo:line-height'];
  if ParsePercent(S, Pc) then
  begin
    if (Pc >= 10) and (Pc <= 1000) then
      Lh := Pc / 100;
  end
  { A length is a fixed line height, single spaced ([Line Height]). }
  else if (Pos('%', S) = 0) and ParseLength(S, V) and (V >= 1) and (V <= 1600) then
    Hh := V;
  if (Bf < 0) or (Af < 0) then
  begin
    Bf := Max(Bf, 0);
    Af := Max(Af, 0);
  end;
  if (Abs(Bf - FState.SpaceBefore) > 1e-6) or (Abs(Af - FState.SpaceAfter) > 1e-6) or
    (Abs(Lh - FState.LineSpacing) > 1e-6) then
  begin
    FDoc.AppendElement(FDoc.Paragraphs[FDoc.ParagraphCount - 1], TSpacingElement.Create(Bf, Af, Lh));
    FState.SpaceBefore := Bf;
    FState.SpaceAfter := Af;
    FState.LineSpacing := Lh;
  end;
  if Abs(Hh - FState.LineHeight) > 1e-6 then
  begin
    FDoc.AppendElement(FDoc.Paragraphs[FDoc.ParagraphCount - 1], TLineHeightElement.Create(Hh));
    FState.LineHeight := Hh;
  end;

  Tabs := EmptyTabSet;
  if AHasTabs then
  begin
    Tabs := CopyTabSet(ATabs);
    for I := 0 to High(Tabs.Stops) do
      Tabs.Stops[I].Pos := Tabs.Stops[I].Pos + StartMargin;
  end;
  if not TabSetEqual(Tabs, FState.TabStops) then
  begin
    FDoc.AppendElement(FDoc.Paragraphs[FDoc.ParagraphCount - 1], TTabSetElement.Create(Tabs));
    FState.TabStops := CopyTabSet(Tabs);
  end;
  AppendImportedListCode(FDoc, FDoc.Paragraphs[FDoc.ParagraphCount - 1], FState, FListNo,
    FItemStyle, FItemLevel, FItemScheme, FItemNumber);
  V := 0;
end;

function TOdfImporter.FindStyle(const AFamily, AName: string): TOdfStyle;
var
  I: Integer;
begin
  I := FStyles.IndexOf(Key(AFamily, AName));
  if I < 0 then
    Result := nil
  else
    Result := TOdfStyle(FStyles.Objects[I]);
end;

{ A table at the very end: the empty paragraph after it ends it. }
procedure TOdfImporter.FinishBlocks;
var
  I: Integer;
begin
  if Length(FPendTbl) = 0 then
    Exit;
  if FFirstParagraph then
    FFirstParagraph := False
  else
  begin
    FinishStyled;
    FDoc.AppendParagraph;
  end;
  for I := 0 to High(FPendTbl) do
    FDoc.AppendElement(FDoc.Paragraphs[FDoc.ParagraphCount - 1], FPendTbl[I]);
  FPendTbl := nil;
end;

procedure TOdfImporter.FinishStyled;
var
  Par: TParagraph;
  S: TFormattingState;
  EI: Integer;
begin
  if not FStyled then
    Exit;
  FStyled := False;
  Par := FDoc.Paragraphs[FDoc.ParagraphCount - 1];
  S := FBeforeStyle;
  for EI := FStyledFrom to Par.Count - 1 do
    ApplyElement(S, Par[EI]);
  EndParagraph(S);
  FState := S;
end;

{ Gives AStyle the codes for what the paragraph style AName (with its
  parents) sets on body text: the codes this importer writes for a
  paragraph with that style and a run of its text, written into a scratch
  document starting from the document defaults.  Codes a style cannot hold
  (page setup, columns, lists) are left out. }
procedure TOdfImporter.GiveStyleCodes(const AStyle: IParagraphStyle; const AName: string);
var
  Props: TStringList;
  Tabs: TTabSet;
  HasTabs: Boolean;
  Master: string;
  Run: TOdfRun;
  Scratch, SavedDoc: TDocument;
  SavedState: TFormattingState;
  SavedMaster: string;
  SavedLevel, SavedNumber: Integer;
  SavedItem: TListStyle;
  SavedScheme: TNumberScheme;
  SavedList: TListCounters;
  Par: TParagraph;
  Codes: array of TInlineElement;
  I: Integer;
begin
  SavedDoc := FDoc;
  SavedState := FState;
  SavedMaster := FCurMaster;
  SavedItem := FItemStyle;
  SavedLevel := FItemLevel;
  SavedNumber := FItemNumber;
  SavedScheme := FItemScheme;
  SavedList := FListNo;
  Codes := nil;
  Props := TStringList.Create;
  Scratch := TDocument.Create;
  try
    Props.CaseSensitive := True;
    Props.Assign(FDefaultProps);
    Tabs := EmptyTabSet;
    HasTabs := False;
    Master := '';
    MergeStyle('paragraph', AName, Props, Tabs, HasTabs, Master, 0);
    Scratch.Defaults := SavedDoc.Defaults;
    FDoc := Scratch;
    FState := DefaultFormattingState(Scratch.Defaults);
    FItemStyle := lsNone;
    EmitParagraphCodes(Props, Tabs, HasTabs, '');
    Run := Default(TOdfRun);
    Run.Text := 'x';
    Run.Props := Props;
    EmitRun(Run);
    Par := Scratch.Paragraphs[0];
    for I := 0 to Par.Count - 1 do
      if IsStyleCode(Par[I]) and (Par[I].Kind <> ikList) then
      begin
        SetLength(Codes, Length(Codes) + 1);
        Codes[High(Codes)] := Par[I];
      end;
    AStyle.SetCodes(Codes);
  finally
    FDoc := SavedDoc;
    FState := SavedState;
    FCurMaster := SavedMaster;
    FItemStyle := SavedItem;
    FItemLevel := SavedLevel;
    FItemNumber := SavedNumber;
    FItemScheme := SavedScheme;
    FListNo := SavedList;
    Scratch.Free;
    Props.Free;
  end;
end;

{ The blocks under ANode (a header, footer or note body) as a document of
  their own, leaving out ASkip. }
function TOdfImporter.ImportContent(ANode, ASkip: TDOMNode): TDocument;
var
  X: TOdfImporter;
begin
  Result := NewContentDocument(FDoc.Defaults);
  try
    X := TOdfImporter.CreateChild(Self, Result);
    try
      X.FSkip := ASkip;
      X.WalkBlocks(ANode);
      X.FinishBlocks;
    finally
      X.Free;
    end;
    Result.Normalize;
  except
    Result.Free;
    raise;
  end;
end;

{ The OpenWP style for a paragraph's style: going up from it, a built-in
  one for LibreOffice's Title, Heading 1 to 3 and Quotations; the first
  named style that is not one LibreOffice comes with, as the document's
  style of its display name (made, with no codes, when there is none: the
  paragraphs keep their formatting as codes); for a heading without either,
  the built-in heading of its outline level.  nil otherwise. }
function TOdfImporter.ImportedStyle(const AName: string; AOutline: Integer): IParagraphStyle;
var
  N: string;
  B, Disp: UnicodeString;
  St: TOdfStyle;
  Depth: Integer;
begin
  Result := nil;
  if FSub then
    Exit;
  N := AName;
  for Depth := 0 to 20 do
  begin
    if N = '' then
      Break;
    B := BuiltinIdForOdfName(UTF8Decode(N));
    if B <> '' then
      Exit(FDoc.FindStyle(B));
    St := FindStyle('paragraph', N);
    if St = nil then
      Break;
    if St.Common then
    begin
      if not IsStockOdfStyle(UTF8Decode(N)) then
      begin
        if St.DisplayName <> '' then
          Disp := UTF8Decode(St.DisplayName)
        else
          Disp := UTF8Decode(StringReplace(N, '_20_', ' ', [rfReplaceAll]));
        Result := FDoc.FindStyleByName(Disp);
        if Result = nil then
        begin
          Result := TParagraphStyle.Create(FDoc.NewStyleId, Disp, False);
          GiveStyleCodes(Result, N);
          FDoc.AddStyle(Result);
        end;
        Exit;
      end;
      Break;
    end;
    N := St.Parent;
  end;
  case AOutline of
    1: Result := FDoc.FindStyle(StyleHeading1);
    2: Result := FDoc.FindStyle(StyleHeading2);
    3: Result := FDoc.FindStyle(StyleHeading3);
  end;
end;

procedure TOdfImporter.ImportParagraph(El: TDOMElement);
var
  Props: TStringList;
  Tabs: TTabSet;
  HasTabs: Boolean;
  Master, StyleName, S: string;
  I, Start, N: Integer;
  PageBreak, ColBreak: Boolean;
  Par: TParagraph;
  Dir: TTextDirection;
  Chunk: Integer;

  procedure EmitChunk(AFrom, ATo: Integer; AFirstChunk: Boolean);
  var
    K: Integer;
  begin
    if FFirstParagraph then
      FFirstParagraph := False
    else
    begin
      FinishStyled;
      FDoc.AppendParagraph;
    end;
    Par := FDoc.Paragraphs[FDoc.ParagraphCount - 1];
    for K := 0 to High(FPendTbl) do
      FDoc.AppendElement(Par, FPendTbl[K]);
    FPendTbl := nil;
    StartStyled(Par);
    EmitParagraphCodes(Props, Tabs, HasTabs, Master);
    if FItemStyle in [lsBullet, lsNumber] then
      FItemStyle := lsBody;
    if AFirstChunk and PageBreak then
      FDoc.AppendElement(Par, TPageBreakElement.Create)
    else if AFirstChunk and ColBreak then
      FDoc.AppendElement(Par, TColumnBreakElement.Create);
    if Dir <> FState.Direction then
    begin
      FDoc.AppendElement(Par, TDirectionElement.Create(Dir));
      FState.Direction := Dir;
    end;
    if AFirstChunk and not FSub then
      ApplyMasterHF(Par);
    for K := AFrom to ATo - 1 do
      if (FRuns[K].Text <> '') and not FRuns[K].IsBreak then
      begin
        EmitRun(FRuns[K]);
        FRuns[K].Code := nil;     { now the document's }
      end;
  end;

begin
  Props := TStringList.Create;
  try
    Props.CaseSensitive := True;
    Tabs := EmptyTabSet;
    HasTabs := False;
    Master := '';
    StyleName := AttrUtf8(El, 'text:style-name');
    FParaStyle := ImportedStyle(StyleName, StrToIntDef(AttrUtf8(El, 'text:outline-level'), 0));
    for I := 0 to High(FRuns) do
    begin
      FreeAndNil(FRuns[I].Props);
      FreeAndNil(FRuns[I].Code);
    end;
    FRunCount := 0;
    FPrevSpace := True;
    Props.Assign(FDefaultProps);
    MergeStyle('paragraph', StyleName, Props, Tabs, HasTabs, Master, 0);
    { text:h without its own style uses the heading style by outline level. }
    PageBreak := Props.Values['fo:break-before'] = 'page';
    ColBreak := Props.Values['fo:break-before'] = 'column';
    S := Props.Values['style:writing-mode'];
    if (S = 'rl-tb') or (S = 'tb-rl') then
      Dir := tdRTL
    else
      Dir := tdLTR;
    { List formatting: the first paragraph of an item is the item, the
      others (and what follows a line break) are body text at its level. }
    if Length(FListStack) = 0 then
      FItemStyle := lsNone
    else if FItemPending then
    begin
      ListItemOf;
      FItemPending := False;
    end
    else
    begin
      FItemStyle := lsBody;
      FItemLevel := Min(Length(FListStack), MaxListLevel);
      FItemNumber := 0;
    end;
    { Frames anchored to the page come before the paragraphs in the file; they
      go to the next paragraph (the page they name is not kept). }
    for I := 0 to High(FPendingPics) do
      AddPicture(FPendingPics[I], Props);
    FPendingPics := nil;
    CollectInline(El, Props);
    { Split at line breaks: the model has no soft line break. }
    Start := 0;
    N := FRunCount;
    Chunk := 0;
    for I := 0 to N - 1 do
      if FRuns[I].IsBreak then
      begin
        EmitChunk(Start, I, Chunk = 0);
        Inc(Chunk);
        Start := I + 1;
      end;
    EmitChunk(Start, N, Chunk = 0);
    { A line under the paragraph (a bottom border) is a horizontal line code. }
    S := Props.Values['fo:border-bottom'];
    if S = '' then
      S := Props.Values['fo:border'];
    if BorderIsLine(S) then
      FDoc.AppendElement(FDoc.Paragraphs[FDoc.ParagraphCount - 1],
        THorzLineElement.Create(RuleOptionsOf(S, Props.Values['style:border-line-width-bottom'],
          Props.Values['fo:padding-bottom'])));
  finally
    FParaStyle := nil;
    Props.Free;
  end;
end;

function TOdfImporter.Key(const AFamily, AName: string): string;
begin
  Result := AFamily + '|' + AName;
end;

{ The list formatting of the paragraph that starts the pending list item, in
  FItemStyle, FItemLevel, FItemScheme and FItemNumber (the number the source
  gives it).  The level is how deep the lists are nested. }
procedure TOdfImporter.ListItemOf;
var
  Name, Kind: string;
  Lvl, I: Integer;
begin
  Lvl := Min(Length(FListStack), MaxListLevel);
  Name := FListStack[High(FListStack)];
  Kind := FListKinds.Values[Name + '/' + IntToStr(Lvl)];
  if Kind = '' then
    Kind := 'b';            { no such style: a bullet, as before }
  FItemLevel := Lvl;
  FItemNumber := 0;
  FItemScheme := nsParagraph;
  if Kind[1] = 'x' then
    FItemStyle := lsNone
  else if FItemHeader then
    FItemStyle := lsBody
  else if Kind[1] = 'b' then
  begin
    FItemStyle := lsBullet;
    for I := Lvl + 1 to MaxListLevel do
      FListCounts[I] := 0;
  end
  else
  begin
    FItemStyle := lsNumber;
    case (FListKinds.Values[Name] + 'P')[1] of
      'O': FItemScheme := nsOutline;
      'L': FItemScheme := nsLegal;
    end;
    if FItemStartValue > 0 then
      FListCounts[Lvl] := FItemStartValue
    else if FListCounts[Lvl] = 0 then
      FListCounts[Lvl] := StrToIntDef(Copy(Kind, 2, MaxInt), 1)
    else
      Inc(FListCounts[Lvl]);
    for I := Lvl + 1 to MaxListLevel do
      FListCounts[I] := 0;
    FItemNumber := FListCounts[Lvl];
  end;
end;

function TOdfImporter.MasterOf(const AName: string): TOdfMaster;
var
  I: Integer;
begin
  for I := 0 to High(FMasterEls) do
    if FMasterEls[I].Name = AName then
      Exit(FMasterEls[I]);
  Result := Default(TOdfMaster);
end;

procedure TOdfImporter.MergeStyle(const AFamily, AName: string; AInto: TStringList;
  var ATabs: TTabSet; var AHasTabs: Boolean; var AMaster: string; ADepth: Integer);
var
  S: TOdfStyle;
  I, K: Integer;
begin
  S := FindStyle(AFamily, AName);
  if (S = nil) or (ADepth > 24) then
    Exit;
  if S.Parent <> '' then
    MergeStyle(AFamily, S.Parent, AInto, ATabs, AHasTabs, AMaster, ADepth + 1);
  for I := 0 to S.Props.Count - 1 do
    AInto.Values[S.Props.Names[I]] := S.Props.ValueFromIndex[I];
  if S.HasTabs then
  begin
    AHasTabs := True;
    ATabs := EmptyTabSet;
    SetLength(ATabs.Stops, Length(S.Tabs));
    for K := 0 to High(S.Tabs) do
    begin
      ATabs.Stops[K].Pos := S.Tabs[K].Pos;
      ATabs.Stops[K].Kind := S.Tabs[K].Kind;
      ATabs.Stops[K].Leader := S.Tabs[K].Leader;
    end;
  end;
  if S.MasterPage <> '' then
    AMaster := S.MasterPage;
end;

{ The paragraph of a header (its first) or footer (its last) that holds
  only a page number, as OpenWP's own export writes a page numbering code:
  its alignment (0 left, 1 centre, 2 right) and number style.  nil when
  there is none. }
function TOdfImporter.NumberParagraph(AEl: TDOMElement; AFooter: Boolean; out AAlign: Integer;
  out AStyle: TPageNumStyle): TDOMNode;
var
  C, Par, Num: TDOMNode;
  Props: TStringList;
  Tabs: TTabSet;
  HasTabs, Ok: Boolean;
  Master, S: string;

  procedure Scan(N: TDOMNode);
  var
    K: TDOMNode;
  begin
    K := N.FirstChild;
    while (K <> nil) and Ok do
    begin
      case K.NodeType of
        TEXT_NODE, CDATA_SECTION_NODE:
          if Trim(K.NodeValue) <> '' then
            Ok := False;
        ELEMENT_NODE:
          if K.NodeName = 'text:page-number' then
          begin
            if Num <> nil then
              Ok := False;
            Num := K;
          end
          else if K.NodeName = 'text:span' then
            Scan(K)
          else if (K.NodeName <> 'text:s') and (K.NodeName <> 'text:soft-page-break') then
            Ok := False;
      end;
      K := K.NextSibling;
    end;
  end;

begin
  Result := nil;
  AAlign := 0;
  AStyle := psArabic;
  if AEl = nil then
    Exit;
  Par := nil;
  C := AEl.FirstChild;
  while C <> nil do
  begin
    if C.NodeType = ELEMENT_NODE then
    begin
      if not AFooter then
      begin
        Par := C;
        Break;
      end;
      Par := C;
    end;
    C := C.NextSibling;
  end;
  if (Par = nil) or (Par.NodeName <> 'text:p') then
    Exit;
  Num := nil;
  Ok := True;
  Scan(Par);
  if not Ok or (Num = nil) or (AttrUtf8(TDOMElement(Num), 'text:select-page') = 'previous') or
    (AttrUtf8(TDOMElement(Num), 'text:select-page') = 'next') then
    Exit;
  Props := TStringList.Create;
  try
    Props.CaseSensitive := True;
    Props.Assign(FDefaultProps);
    Tabs := EmptyTabSet;
    HasTabs := False;
    Master := '';
    MergeStyle('paragraph', AttrUtf8(TDOMElement(Par), 'text:style-name'), Props, Tabs, HasTabs, Master, 0);
    S := Props.Values['fo:text-align'];
    if S = 'center' then
      AAlign := 1
    else if (S = 'end') or (S = 'right') then
      AAlign := 2;
  finally
    Props.Free;
  end;
  S := AttrUtf8(TDOMElement(Num), 'style:num-format');
  if S = 'i' then AStyle := psLowerRoman
  else if S = 'I' then AStyle := psUpperRoman
  else if S = 'a' then AStyle := psLowerLetter
  else if S = 'A' then AStyle := psUpperLetter;
  Result := Par;
end;

{ A list style: for each level, whether it is bulleted, numbered (and from
  what number) or neither, and the OpenWP scheme nearest to its formats:
  Legal when a level shows the numbers of the levels above (1.1), Outline
  when the first level is upper-case Roman (I.), Paragraph otherwise.
  OpenWP draws its own bullets and number formats for each level, so the
  source's are not kept. }
procedure TOdfImporter.ReadListStyle(El: TDOMElement);
var
  D: TDOMNode;
  E: TDOMElement;
  Name, Kind, Fmt: string;
  Lvl: Integer;
  IsOutline, IsLegal: Boolean;
begin
  Name := AttrUtf8(El, 'style:name');
  IsOutline := False;
  IsLegal := False;
  D := El.FirstChild;
  while D <> nil do
  begin
    if D.NodeType = ELEMENT_NODE then
    begin
      E := TDOMElement(D);
      Lvl := StrToIntDef(AttrUtf8(E, 'text:level'), 0);
      if (Lvl >= 1) and (Lvl <= MaxListLevel) then
      begin
        if E.NodeName = 'text:list-level-style-number' then
        begin
          Fmt := AttrUtf8(E, 'style:num-format');
          if Fmt = '' then
            Kind := 'x'
          else
          begin
            Kind := 'n' + IntToStr(Max(1, StrToIntDef(AttrUtf8(E, 'text:start-value'), 1)));
            if (Lvl = 1) and (Fmt = 'I') then
              IsOutline := True;
            if StrToIntDef(AttrUtf8(E, 'text:display-levels'), 1) > 1 then
              IsLegal := True;
          end;
        end
        else if E.NodeName = 'text:list-level-style-bullet' then
          Kind := 'b'
        else
          Kind := 'x';          { a picture as the bullet, or unknown }
        FListKinds.Values[Name + '/' + IntToStr(Lvl)] := Kind;
      end;
    end;
    D := D.NextSibling;
  end;
  { Legal wins over Outline: I.1 is still numbered by the levels above. }
  if IsLegal then
    FListKinds.Values[Name] := 'L'
  else if IsOutline then
    FListKinds.Values[Name] := 'O'
  else
    FListKinds.Values[Name] := 'P';
end;

procedure TOdfImporter.ReadProps(El: TDOMElement; AInto: TStringList);
var
  I: Integer;
  N: string;
begin
  for I := 0 to El.Attributes.Length - 1 do
  begin
    N := string(UTF8Encode(El.Attributes[I].NodeName));
    AInto.Values[N] := string(UTF8Encode(El.Attributes[I].NodeValue));
  end;
end;

{ Columns of a section style: their count and gap (columns of their own
  widths are counted), and whether they are balanced (the default). }
procedure TOdfImporter.ReadSectionColumns(El: TDOMElement; AStyle: TOdfStyle);
var
  C: TDOMNode;
  CE: TDOMElement;
  N: Integer;
  Gap: Double;
begin
  C := El.FirstChild;
  while C <> nil do
  begin
    if (C.NodeType = ELEMENT_NODE) and (C.NodeName = 'style:columns') then
    begin
      CE := TDOMElement(C);
      if not TryStrToInt(AttrUtf8(CE, 'fo:column-count'), N) then
        N := 1;
      if N > MaxColumns then
        N := MaxColumns;
      if not ParseLength(AttrUtf8(CE, 'fo:column-gap'), Gap) or (Gap < 0) then
        Gap := 0;
      AStyle.Cols := MakeColumnDef(N, Gap, AttrUtf8(El, 'text:dont-balance-text-columns') <> 'true');
    end;
    C := C.NextSibling;
  end;
end;

procedure TOdfImporter.ReadStyle(El: TDOMElement);
var
  S: TOdfStyle;
  C: TDOMNode;
  CE: TDOMElement;
  Idx: Integer;
begin
  S := TOdfStyle.Create;
  S.Name := AttrUtf8(El, 'style:name');
  S.Family := AttrUtf8(El, 'style:family');
  S.Parent := AttrUtf8(El, 'style:parent-style-name');
  S.MasterPage := AttrUtf8(El, 'style:master-page-name');
  S.DisplayName := AttrUtf8(El, 'style:display-name');
  S.Common := FReadingCommon;
  C := El.FirstChild;
  while C <> nil do
  begin
    if C.NodeType = ELEMENT_NODE then
    begin
      CE := TDOMElement(C);
      if (CE.NodeName = 'style:paragraph-properties') or (CE.NodeName = 'style:text-properties') or
        (CE.NodeName = 'style:graphic-properties') or (CE.NodeName = 'style:table-properties') or
        (CE.NodeName = 'style:table-column-properties') or
        (CE.NodeName = 'style:table-cell-properties') then
      begin
        ReadProps(CE, S.Props);
        if CE.NodeName = 'style:paragraph-properties' then
          ReadTabs(CE, S);
      end
      else if CE.NodeName = 'style:section-properties' then
        ReadSectionColumns(CE, S);
    end;
    C := C.NextSibling;
  end;
  Idx := FStyles.IndexOf(Key(S.Family, S.Name));
  if Idx >= 0 then
    FStyles.Delete(Idx);
  FStyles.AddObject(Key(S.Family, S.Name), S);
end;

procedure TOdfImporter.ReadTabs(El: TDOMElement; AStyle: TOdfStyle);
var
  C, T: TDOMNode;
  TE: TDOMElement;
  P: Double;
  K, J: Integer;
  Kind: string;
  Tmp: TOdfTab;
begin
  C := El.FirstChild;
  while C <> nil do
  begin
    if (C.NodeType = ELEMENT_NODE) and (C.NodeName = 'style:tab-stops') then
    begin
      AStyle.HasTabs := True;
      AStyle.Tabs := nil;
      T := C.FirstChild;
      while T <> nil do
      begin
        if (T.NodeType = ELEMENT_NODE) and (T.NodeName = 'style:tab-stop') then
        begin
          TE := TDOMElement(T);
          if ParseLength(AttrUtf8(TE, 'style:position'), P) and (P > 0) then
          begin
            K := Length(AStyle.Tabs);
            SetLength(AStyle.Tabs, K + 1);
            AStyle.Tabs[K].Pos := P;
            Kind := AttrUtf8(TE, 'style:type');
            if Kind = 'center' then AStyle.Tabs[K].Kind := tkCenter
            else if Kind = 'right' then AStyle.Tabs[K].Kind := tkRight
            else if Kind = 'char' then AStyle.Tabs[K].Kind := tkDecimal
            else AStyle.Tabs[K].Kind := tkLeft;
            AStyle.Tabs[K].Leader := HasAttr(TE, 'style:leader-style') and
              (AttrUtf8(TE, 'style:leader-style') <> 'none');
          end;
        end;
        T := T.NextSibling;
      end;
      for K := 0 to High(AStyle.Tabs) - 1 do
        for J := K + 1 to High(AStyle.Tabs) do
          if AStyle.Tabs[J].Pos < AStyle.Tabs[K].Pos then
          begin
            Tmp := AStyle.Tabs[K];
            AStyle.Tabs[K] := AStyle.Tabs[J];
            AStyle.Tabs[J] := Tmp;
          end;
    end;
    C := C.NextSibling;
  end;
end;

function TOdfImporter.ResolveFont(const AProps: TStringList; const ABase: string): UnicodeString;
var
  F: string;
begin
  F := AProps.Values[ABase];
  if F = '' then
  begin
    F := AProps.Values['style:font-name'];
    if F <> '' then
      F := FFonts.Values[F];
  end;
  F := Trim(F);
  { 'Liberation Serif', serif -> Liberation Serif }
  if (F <> '') and (Pos(',', F) > 0) then
    F := Trim(Copy(F, 1, Pos(',', F) - 1));
  if (Length(F) >= 2) and (F[1] in ['''', '"']) then
    F := Copy(F, 2, Length(F) - 2);
  Result := UTF8Decode(F);
end;

procedure TOdfImporter.SetupDefaults(StylesRoot: TDOMElement);
var
  D: TDocumentDefaults;
  V: Double;
  Fam: UnicodeString;
  S: string;
  Setup: TPageSetup;
begin
  D := FDoc.Defaults;
  S := FDefaultProps.Values['fo:font-size'];
  if (S <> '') and ParseLength(S, V) and (V >= 1) then
    D.BaseFontSize := V;
  Fam := ResolveFont(FDefaultProps, 'fo:font-family');
  if Fam <> '' then
    D.FontFamily := Fam;
  S := FDefaultProps.Values['fo:language'];
  if (S <> '') and (S <> 'zxx') then
  begin
    if (FDefaultProps.Values['fo:country'] <> '') and (FDefaultProps.Values['fo:country'] <> 'none') then
      D.Language := UTF8Decode(S + '-' + FDefaultProps.Values['fo:country'])
    else
      D.Language := UTF8Decode(S);
  end;
  S := FDefaultProps.Values['style:tab-stop-distance'];
  if (S <> '') and ParseLength(S, V) and (V >= 1) then
    D.DefaultTabInterval := V;
  FCurMaster := FFirstMaster;
  if FFirstMaster <> '' then
  begin
    Setup := SetupFor(FFirstMaster);
    D.PageSetup := Setup;
  end;
  FDoc.Defaults := D;
end;

function TOdfImporter.SetupFor(const AMaster: string): TPageSetup;
var
  Idx: Integer;
begin
  Result := LetterPage;
  Idx := FLayouts.IndexOf(FMasters.Values[AMaster]);
  if Idx >= 0 then
    Result := FLayoutSetups[PtrInt(FLayouts.Objects[Idx])];
end;

procedure TOdfImporter.StartStyled(APar: TParagraph);
var
  Code: TStyleElement;
begin
  if FParaStyle = nil then
    Exit;
  FBeforeStyle := FState;
  FStyledFrom := APar.Count;
  Code := TStyleElement.Create(FParaStyle);
  FDoc.AppendElement(APar, Code);
  ApplyElement(FState, Code);
  FStyled := True;
end;

destructor TOdfImporter.Destroy;
var
  I: Integer;
begin
  for I := 0 to High(FRuns) do
  begin
    FRuns[I].Props.Free;
    FRuns[I].Code.Free;
  end;
  for I := 0 to High(FPendTbl) do
    FPendTbl[I].Free;
  if not FBorrowed then
  begin
    FListKinds.Free;
    FMasters.Free;
    FLayouts.Free;
    FFonts.Free;
    FDefaultProps.Free;
    FStyles.Free;
  end;
  inherited Destroy;
end;

{ A list item whose first element is a nested list (no paragraph of its
  own). }
function HoldsOnlyAList(E: TDOMElement): Boolean;
var
  C: TDOMNode;
begin
  C := E.FirstChild;
  while (C <> nil) and (C.NodeType <> ELEMENT_NODE) do
    C := C.NextSibling;
  Result := (C <> nil) and (C.NodeName = 'text:list');
end;

{ An ODF style:num-format as a number style: 1 for any other. }
function OdfStyleOf(const AFmt: string): TPageNumStyle;
begin
  if AFmt = 'i' then Result := psLowerRoman
  else if AFmt = 'I' then Result := psUpperRoman
  else if AFmt = 'a' then Result := psLowerLetter
  else if AFmt = 'A' then Result := psUpperLetter
  else Result := psArabic;
end;

procedure TOdfImporter.ReadStyleElements(Root: TDOMNode);
var
  C, D: TDOMNode;
  E, PE: TDOMElement;
  Setup: TPageSetup;
  V: Double;
  Idx: Integer;
begin
  C := Root.FirstChild;
  while C <> nil do
  begin
    if C.NodeType = ELEMENT_NODE then
    begin
      E := TDOMElement(C);
      if E.NodeName = 'office:styles' then
      begin
        FReadingCommon := True;
        try
          ReadStyleElements(E);
        finally
          FReadingCommon := False;
        end;
      end
      else if (E.NodeName = 'office:font-face-decls') or
        (E.NodeName = 'office:automatic-styles') or (E.NodeName = 'office:master-styles') then
        ReadStyleElements(E)
      else if E.NodeName = 'style:font-face' then
      begin
        if HasAttr(E, 'svg:font-family') then
          FFonts.Values[AttrUtf8(E, 'style:name')] := AttrUtf8(E, 'svg:font-family');
      end
      else if E.NodeName = 'text:list-style' then
        ReadListStyle(E)
      else if E.NodeName = 'text:notes-configuration' then
      begin
        { How the notes are numbered; without a format, as LibreOffice
          numbers them (1 and i). }
        if HasAttr(E, 'style:num-format') then
        begin
          if AttrUtf8(E, 'text:note-class') = 'endnote' then
            FDoc.EndnoteStyle := OdfStyleOf(AttrUtf8(E, 'style:num-format'))
          else
            FDoc.FootnoteStyle := OdfStyleOf(AttrUtf8(E, 'style:num-format'));
        end;
      end
      else if E.NodeName = 'style:style' then
        ReadStyle(E)
      else if E.NodeName = 'style:default-style' then
      begin
        if AttrUtf8(E, 'style:family') = 'paragraph' then
        begin
          D := E.FirstChild;
          while D <> nil do
          begin
            if (D.NodeType = ELEMENT_NODE) and
              ((D.NodeName = 'style:paragraph-properties') or (D.NodeName = 'style:text-properties')) then
              ReadProps(TDOMElement(D), FDefaultProps);
            D := D.NextSibling;
          end;
        end;
      end
      else if E.NodeName = 'style:page-layout' then
      begin
        Setup := LetterPage;
        D := E.FirstChild;
        while D <> nil do
        begin
          if (D.NodeType = ELEMENT_NODE) and (D.NodeName = 'style:page-layout-properties') then
          begin
            PE := TDOMElement(D);
            if ParseLength(AttrUtf8(PE, 'fo:page-width'), V) then Setup.Width := V;
            if ParseLength(AttrUtf8(PE, 'fo:page-height'), V) then Setup.Height := V;
            if ParseLength(AttrUtf8(PE, 'fo:margin-left'), V) then Setup.MarginLeft := V;
            if ParseLength(AttrUtf8(PE, 'fo:margin-right'), V) then Setup.MarginRight := V;
            if ParseLength(AttrUtf8(PE, 'fo:margin-top'), V) then Setup.MarginTop := V;
            if ParseLength(AttrUtf8(PE, 'fo:margin-bottom'), V) then Setup.MarginBottom := V;
          end;
          D := D.NextSibling;
        end;
        if not PageSetupValid(Setup) then
          Setup := LetterPage;
        SetLength(FLayoutSetups, Length(FLayoutSetups) + 1);
        FLayoutSetups[High(FLayoutSetups)] := Setup;
        Idx := FLayouts.IndexOf(AttrUtf8(E, 'style:name'));
        if Idx < 0 then
          FLayouts.AddObject(AttrUtf8(E, 'style:name'), TObject(PtrInt(High(FLayoutSetups))))
        else
          FLayouts.Objects[Idx] := TObject(PtrInt(High(FLayoutSetups)));
      end
      else if E.NodeName = 'style:master-page' then
      begin
        FMasters.Values[AttrUtf8(E, 'style:name')] := AttrUtf8(E, 'style:page-layout-name');
        SetLength(FMasterEls, Length(FMasterEls) + 1);
        with FMasterEls[High(FMasterEls)] do
        begin
          Name := AttrUtf8(E, 'style:name');
          D := E.FirstChild;
          while D <> nil do
          begin
            if (D.NodeType = ELEMENT_NODE) and (AttrUtf8(TDOMElement(D), 'style:display') <> 'false') then
            begin
              if D.NodeName = 'style:header' then
                Header := TDOMElement(D)
              else if D.NodeName = 'style:header-left' then
                HeaderLeft := TDOMElement(D)
              else if D.NodeName = 'style:footer' then
                Footer := TDOMElement(D)
              else if D.NodeName = 'style:footer-left' then
                FooterLeft := TDOMElement(D)
              else if D.NodeName = 'style:header-first' then
                HeaderFirst := TDOMElement(D)
              else if D.NodeName = 'style:footer-first' then
                FooterFirst := TDOMElement(D);
            end;
            D := D.NextSibling;
          end;
        end;
        if FFirstMaster = '' then
          FFirstMaster := AttrUtf8(E, 'style:name');
        if (AttrUtf8(E, 'style:name') = 'Standard') then
          FFirstMaster := 'Standard';
      end;
    end;
    C := C.NextSibling;
  end;
end;

function Third(ACenter, ASpan: Double): Integer;
begin
  if ACenter < ASpan / 3 then
    Result := 0
  else if ACenter > ASpan * 2 / 3 then
    Result := 2
  else
    Result := 1;
end;

{ The picture of a frame: its first image this program can show (stored in
  the package or inline as base64), its width, and where it goes.  A frame
  that is a character in the line, or is anchored to a paragraph or
  character with text flowing around it, becomes a picture in the line; one
  anchored to the page, or with text running through it, is placed on the
  page's text area at the nearest of left/centre/right and top/middle/bottom. }
function TOdfImporter.FramePicture(E: TDOMElement; out APic: TOdfPicture): Boolean;
var
  C: TDOMNode;
  Img, Bin: TDOMElement;
  Href, Anchor, Wrap, HP, VP, HRel, VRel: string;
  Raw: string;
  Data: TBytes;
  M: TMemoryStream;
  Props: TStringList;
  Tabs: TTabSet;
  HasTabs: Boolean;
  Master: string;
  W, H, X, Y, TextW, TextH: Double;
  Setup: TPageSetup;
begin
  Result := False;
  APic.Image := nil;
  APic.Width := 0;
  APic.Place := InlinePlacement;
  C := E.FirstChild;
  while (C <> nil) and (APic.Image = nil) do
  begin
    if (C.NodeType = ELEMENT_NODE) and (C.NodeName = 'draw:image') then
    begin
      Img := TDOMElement(C);
      Data := nil;
      Href := AttrUtf8(Img, 'xlink:href');
      if Copy(Href, 1, 2) = './' then
        Delete(Href, 1, 2);
      if (Href <> '') and (Pos(':', Href) = 0) and (Href[1] <> '/') and FParts.Has(Href) then
      begin
        M := FParts.OpenPart(Href);
        try
          SetLength(Data, M.Size);
          if M.Size > 0 then
            M.ReadBuffer(Data[0], M.Size);
        finally
          M.Free;
        end;
      end
      else
      begin
        Bin := nil;
        if Img.FirstChild <> nil then
        begin
          C := Img.FirstChild;
          while (C <> nil) and not ((C.NodeType = ELEMENT_NODE) and (C.NodeName = 'office:binary-data')) do
            C := C.NextSibling;
          Bin := TDOMElement(C);
          C := Img;
        end;
        if Bin <> nil then
        begin
          Raw := DecodeStringBase64(Trim(string(UTF8Encode(Bin.TextContent))));
          SetLength(Data, Length(Raw));
          if Length(Raw) > 0 then
            Move(Raw[1], Data[0], Length(Raw));
        end;
      end;
      if Length(Data) > 0 then
        APic.Image := ImportImage(Data);
    end;
    C := C.NextSibling;
  end;
  if APic.Image = nil then
    Exit;
  if not (ParseLength(AttrUtf8(E, 'svg:width'), W) and (W > 0)) then
  begin
    W := 0;
    if ParseLength(AttrUtf8(E, 'svg:height'), H) and (H > 0) then
      W := H * APic.Image.PixelWidth / APic.Image.PixelHeight;
  end;
  APic.Width := W;
  Anchor := AttrUtf8(E, 'text:anchor-type');
  if Anchor = 'as-char' then
    Exit(True);
  Props := TStringList.Create;
  try
    Tabs := EmptyTabSet;
    HasTabs := False;
    Master := '';
    MergeStyle('graphic', AttrUtf8(E, 'draw:style-name'), Props, Tabs, HasTabs, Master, 0);
    Wrap := Props.Values['style:wrap'];
    HP := Props.Values['style:horizontal-pos'];
    VP := Props.Values['style:vertical-pos'];
    HRel := Props.Values['style:horizontal-rel'];
    VRel := Props.Values['style:vertical-rel'];
  finally
    Props.Free;
  end;
  Setup := FState.PageSetup;
  TextW := Max(1, Setup.Width - Setup.MarginLeft - Setup.MarginRight);
  TextH := Max(1, Setup.Height - Setup.MarginTop - Setup.MarginBottom);
  { Text wrapping beside a frame in the text: a floating picture, on the
    side the text leaves free. }
  if (Anchor <> 'page') and ((Wrap = 'left') or (Wrap = 'right') or (Wrap = 'parallel') or
    (Wrap = 'dynamic') or (Wrap = 'biggest')) then
  begin
    if Wrap = 'left' then
      APic.Place := FloatPlacement(ihRight)
    else if Wrap = 'right' then
      APic.Place := FloatPlacement(ihLeft)
    else if (HP = 'right') or (HP = 'outside') then
      APic.Place := FloatPlacement(ihRight)
    else if ((HP = 'from-left') or (HP = '')) and ParseLength(AttrUtf8(E, 'svg:x'), X) and
      (X + W / 2 > TextW / 2) then
      APic.Place := FloatPlacement(ihRight)
    else
      APic.Place := FloatPlacement(ihLeft);
    Exit(True);
  end;
  if (Anchor <> 'page') and (Wrap <> 'run-through') then
    Exit(True);
  if W > 0 then
    H := W * APic.Image.PixelHeight / APic.Image.PixelWidth
  else
    H := 0;
  APic.Place := PagePlacement(ihLeft, ivTop);
  if (HP = 'center') then
    APic.Place.HPos := ihCenter
  else if (HP = 'right') or (HP = 'outside') then
    APic.Place.HPos := ihRight
  else if (HP = 'from-left') or (HP = '') then
  begin
    if ParseLength(AttrUtf8(E, 'svg:x'), X) then
    begin
      if (HRel = '') or (HRel = 'page') or (HRel = 'page-start-margin') then
        X := X - Setup.MarginLeft;
      APic.Place.HPos := TImageHPos(Third(X + W / 2, TextW));
    end;
  end;
  if (VP = 'middle') or (VP = 'center') then
    APic.Place.VPos := ivMiddle
  else if (VP = 'bottom') or (VP = 'below') then
    APic.Place.VPos := ivBottom
  else if ((VP = 'from-top') or (VP = '')) and
    ((VRel = '') or (VRel = 'page') or (VRel = 'page-content')) then
  begin
    if ParseLength(AttrUtf8(E, 'svg:y'), Y) then
    begin
      if VRel <> 'page-content' then
        Y := Y - Setup.MarginTop;
      APic.Place.VPos := TImageVPos(Third(Y + H / 2, TextH));
    end;
  end;
  Result := True;
end;

function Contains(const S: UnicodeString; ARtl: Boolean): Boolean;
var
  CPs: TCardinalDynArray;
  I: Integer;
  B: TBidiClass;
begin
  Result := False;
  CPs := ToCodePoints(S);
  for I := 0 to High(CPs) do
  begin
    B := BidiClassOf(CPs[I]);
    if (B = bcR) or (B = bcAL) then
      Exit(True);
  end;
end;

procedure TOdfImporter.EmitRun(const ARun: TOdfRun);
var
  P: TStringList;
  Complex: Boolean;
  Fam: UnicodeString;
  Sz, V: Double;
  Bold, Ital, Under, Super: Boolean;
  S, Lang, Ctry, Tag: string;
  Par: TParagraph;
  Dir: TTextDirection;

  function Pick(const AWestern, AComplex: string): string;
  begin
    Result := '';
    if Complex then
      Result := P.Values[AComplex];
    if Result = '' then
      Result := P.Values[AWestern];
  end;

begin
  P := ARun.Props;
  Par := FDoc.Paragraphs[FDoc.ParagraphCount - 1];
  Complex := Contains(ARun.Text, True);

  S := Pick('fo:font-weight', 'style:font-weight-complex');
  Bold := (S = 'bold') or ((StrToIntDef(S, 400) >= 600));
  S := Pick('fo:font-style', 'style:font-style-complex');
  Ital := (S = 'italic') or (S = 'oblique');
  S := P.Values['style:text-underline-style'];
  if S = '' then
    S := P.Values['style:text-underline-type'];
  Under := (S <> '') and (S <> 'none');
  { style:text-position: "super", or a positive percentage, then the size;
    a subscript (negative) is not kept. }
  S := Trim(P.Values['style:text-position']);
  Super := (Copy(S, 1, 5) = 'super') or ((S <> '') and (S[1] in ['1'..'9']));

  if Complex and (P.Values['style:font-family-complex'] <> '') then
    S := 'style:font-family-complex'
  else
    S := 'fo:font-family';
  Fam := ResolveFont(P, S);
  if Fam = '' then
    Fam := FState.FontFamily;

  Sz := EffectiveFontPoints(FState, FDoc.Defaults);
  S := Pick('fo:font-size', 'style:font-size-complex');
  if ParsePercent(S, V) then
    Sz := FDoc.Defaults.BaseFontSize * V / 100
  else if (S <> '') and ParseLength(S, V) then
    Sz := V
  else
    Sz := FDoc.Defaults.BaseFontSize;
  if Sz < 1 then
    Sz := FDoc.Defaults.BaseFontSize;

  if Complex and (P.Values['style:language-complex'] <> '') then
  begin
    Lang := P.Values['style:language-complex'];
    Ctry := P.Values['style:country-complex'];
  end
  else
  begin
    Lang := P.Values['fo:language'];
    Ctry := P.Values['fo:country'];
  end;
  if (Lang = '') or (Lang = 'zxx') then
    Tag := string(FState.Language)
  else if (Ctry <> '') and (Ctry <> 'none') then
    Tag := Lang + '-' + Ctry
  else
    Tag := Lang;

  if Bold <> FState.Bold then
  begin
    FDoc.AppendElement(Par, TToggleElement.Create(tgBold, Bold));
    FState.Bold := Bold;
  end;
  if Ital <> FState.Italic then
  begin
    FDoc.AppendElement(Par, TToggleElement.Create(tgItalic, Ital));
    FState.Italic := Ital;
  end;
  if Under <> FState.Underline then
  begin
    FDoc.AppendElement(Par, TToggleElement.Create(tgUnderline, Under));
    FState.Underline := Under;
  end;
  if Super <> FState.Superscript then
  begin
    FDoc.AppendElement(Par, TToggleElement.Create(tgSuperscript, Super));
    FState.Superscript := Super;
  end;
  if Fam <> FState.FontFamily then
  begin
    FDoc.AppendElement(Par, TFontFamilyElement.Create(Fam));
    FState.FontFamily := Fam;
  end;
  if Abs(Sz - EffectiveFontPoints(FState, FDoc.Defaults)) > 1e-6 then
  begin
    FDoc.AppendElement(Par, TFontSizeElement.Create(AbsoluteSize(Sz)));
    FState.FontSize := AbsoluteSize(Sz);
  end;
  if UTF8Decode(Tag) <> FState.Language then
  begin
    FDoc.AppendElement(Par, TLanguageElement.Create(UTF8Decode(Tag)));
    FState.Language := UTF8Decode(Tag);
  end;
  Dir := FState.Direction;
  if Dir <> FState.Direction then
    ;
  if ARun.Image <> nil then
    FDoc.AppendElement(Par, TImageElement.CreatePlaced(ARun.Image, ARun.ImgWidth, '', ARun.ImgPlace));
  if ARun.Code <> nil then
    FDoc.AppendElement(Par, ARun.Code);
  FDoc.AppendText(Par, ARun.Text);
end;

procedure TOdfImporter.WalkBlocks(Node: TDOMNode);
var
  C: TDOMNode;
  E: TDOMElement;
  Name: string;
  N, I: Integer;
  Style: string;
  Pic: TOdfPicture;
  SavedCols: TColumnDef;
  Sect: TOdfStyle;
begin
  C := Node.FirstChild;
  while C <> nil do
  begin
    if (C.NodeType = ELEMENT_NODE) and (C <> FSkip) then
    begin
      E := TDOMElement(C);
      Name := string(UTF8Encode(E.NodeName));
      if (Name = 'text:p') or (Name = 'text:h') then
        ImportParagraph(E)
      else if Name = 'draw:frame' then
      begin
        if FramePicture(E, Pic) then
        begin
          SetLength(FPendingPics, Length(FPendingPics) + 1);
          FPendingPics[High(FPendingPics)] := Pic;
        end;
      end
      else if (Name = 'table:table') and not FInTbl then
        ImportTable(E)
      else if Name = 'text:section' then
      begin
        { A section's columns hold for the paragraphs inside it. }
        SavedCols := FWantCols;
        Sect := FindStyle('section', AttrUtf8(E, 'text:style-name'));
        if Sect <> nil then
          FWantCols := Sect.Cols
        else
          FWantCols := NoColumns;
        WalkBlocks(E);
        FWantCols := SavedCols;
      end
      else if Name = 'text:list' then
      begin
        { A nested list without a style of its own uses the outer one's.  A
          list restarts the numbering unless it continues an earlier one. }
        N := Length(FListStack);
        Style := AttrUtf8(E, 'text:style-name');
        if (Style = '') and (N > 0) then
          Style := FListStack[N - 1];
        if (N = 0) and (AttrUtf8(E, 'text:continue-numbering') <> 'true') and
          not HasAttr(E, 'text:continue-list') then
          for I := 1 to MaxListLevel do
            FListCounts[I] := 0;
        SetLength(FListStack, N + 1);
        FListStack[N] := Style;
        WalkBlocks(E);
        SetLength(FListStack, N);
      end
      else if ((Name = 'text:list-item') or (Name = 'text:list-header')) and (Length(FListStack) > 0) then
      begin
        { The item's first paragraph gets its number or bullet; an item
          holding only a nested list gets none. }
        FItemPending := True;
        FItemHeader := Name = 'text:list-header';
        FItemStartValue := StrToIntDef(AttrUtf8(E, 'text:start-value'), 0);
        { An item that holds only a nested list has no number to show, but
          starts its level when that has no count yet, as LibreOffice
          counts. }
        if not FItemHeader and HoldsOnlyAList(E) then
        begin
          CountHolderItem;
          FItemPending := False;
        end;
        WalkBlocks(E);
        FItemPending := False;
      end
      else if (Name = 'text:tracked-changes') or (Name = 'text:sequence-decls') or
        (Name = 'text:variable-decls') or (Name = 'text:user-field-decls') or
        (Name = 'text:dde-connection-decls') or (Name = 'office:forms') or
        (Name = 'text:alphabetical-index-auto-mark-file') or (Name = 'text:note') or
        (Name = 'text:index-title') or (Copy(Name, 1, 5) = 'draw:') then
        { skipped }
      else
        WalkBlocks(E);
    end;
    C := C.NextSibling;
  end;
end;

{ A table: [TBL DEF] with the column widths, then [ROW] and [CELL] codes at
  the start of each cell's first paragraph (a cell with no paragraph gets an
  empty one), and [TBL OFF] at the start of the paragraph after it.  The
  most common lines become the table's; other cells get their own.  A cell
  that spans columns is followed by the covered cells, read as empty ones. }
type
  TSideCounts = array[0..15] of Integer;

function SidesIndex(S: TCellSides): Integer;
var
  C: TCellSide;
begin
  Result := 0;
  for C := Low(TCellSide) to High(TCellSide) do
    if C in S then
      Result := Result or (1 shl Ord(C));
end;

procedure TOdfImporter.ImportTable(El: TDOMElement);
type
  TCellInfo = record
    El: TDOMElement;
    Sides: TCellSides;
    Joined: Boolean;         { covered by the cell to its left }
  end;
var
  Widths: array of Double;
  Rows: array of array of TCellInfo;
  Counts: TSideCounts;
  Span: Integer;
  R, C, K, NCols, Rep, Best: Integer;
  Sd: TCellSide;
  W, Total: Double;
  St: TOdfStyle;
  Def: TTableDef;
  Common: TCellSides;

  procedure Collect(Node: TDOMNode);
  var
    Ch, Cc: TDOMNode;
    E: TDOMElement;
    N: string;
    J, Q: Integer;
  begin
    Ch := Node.FirstChild;
    while Ch <> nil do
    begin
      if Ch.NodeType = ELEMENT_NODE then
      begin
        E := TDOMElement(Ch);
        N := string(UTF8Encode(E.NodeName));
        if N = 'table:table-column' then
        begin
          Rep := StrToIntDef(AttrUtf8(E, 'table:number-columns-repeated'), 1);
          St := FindStyle('table-column', AttrUtf8(E, 'table:style-name'));
          W := 0;
          if (St = nil) or not ParseLength(St.Props.Values['style:column-width'], W) then
            W := 0;
          for J := 1 to Max(1, Min(Rep, MaxTableColumns)) do
          begin
            SetLength(Widths, Length(Widths) + 1);
            Widths[High(Widths)] := W;
          end;
        end
        else if N = 'table:table-row' then
        begin
          Rep := Max(1, Min(StrToIntDef(AttrUtf8(E, 'table:number-rows-repeated'), 1), 1000));
          for J := 1 to Rep do
          begin
            SetLength(Rows, Length(Rows) + 1);
            Cc := E.FirstChild;
            Span := 0;
            while Cc <> nil do
            begin
              if (Cc.NodeType = ELEMENT_NODE) and ((Cc.NodeName = 'table:table-cell') or
                (Cc.NodeName = 'table:covered-table-cell')) then
              begin
                Q := Length(Rows[High(Rows)]);
                SetLength(Rows[High(Rows)], Q + 1);
                Rows[High(Rows)][Q].El := TDOMElement(Cc);
                Rows[High(Rows)][Q].Sides := CellSidesOf(AttrUtf8(TDOMElement(Cc), 'table:style-name'));
                { The columns a cell spans: no line between them. }
                Rows[High(Rows)][Q].Joined := (Cc.NodeName = 'table:covered-table-cell') and (Span > 0);
                if Cc.NodeName = 'table:table-cell' then
                  Span := StrToIntDef(AttrUtf8(TDOMElement(Cc), 'table:number-columns-spanned'), 1) - 1
                else if Span > 0 then
                  Dec(Span);
              end;
              Cc := Cc.NextSibling;
            end;
          end;
        end
        else if (N = 'table:table-columns') or (N = 'table:table-header-columns') or
          (N = 'table:table-column-group') or (N = 'table:table-rows') or
          (N = 'table:table-header-rows') or (N = 'table:table-row-group') then
          Collect(E);
      end;
      Ch := Ch.NextSibling;
    end;
  end;

begin
  Widths := nil;
  Rows := nil;
  Collect(El);
  NCols := Length(Widths);
  for R := 0 to High(Rows) do
    NCols := Max(NCols, Length(Rows[R]));
  NCols := Min(NCols, MaxTableColumns);
  if (NCols = 0) or (Length(Rows) = 0) then
    Exit;
  { Widths the file does not give share what is left of the page width. }
  SetLength(Widths, NCols);
  Total := 0;
  K := 0;
  for C := 0 to NCols - 1 do
    if Widths[C] > 0 then
      Total := Total + Widths[C]
    else
      Inc(K);
  if K > 0 then
  begin
    W := Max(36.0, (FState.PageSetup.Width - FState.PageSetup.MarginLeft -
      FState.PageSetup.MarginRight - Total) / K);
    for C := 0 to NCols - 1 do
      if Widths[C] <= 0 then
        Widths[C] := W;
  end;
  for C := 0 to NCols - 1 do
    Widths[C] := Max(Widths[C], 1.0);
  { The lines most cells have (a joined cell's covered cells are part of it). }
  Counts := Default(TSideCounts);
  for R := 0 to High(Rows) do
    for C := 0 to High(Rows[R]) do
      if not Rows[R][C].Joined then
        Inc(Counts[SidesIndex(Rows[R][C].Sides)]);
  Best := 15;                    { on a tie, all lines }
  for K := 0 to 14 do
    if Counts[K] > Counts[Best] then
      Best := K;
  Common := [];
  for Sd := Low(TCellSide) to High(TCellSide) do
    if Best and (1 shl Ord(Sd)) <> 0 then
      Include(Common, Sd);
  Def := MakeTableDef(Widths, Common);
  FInTbl := True;
  try
    for R := 0 to High(Rows) do
      for C := 0 to Min(High(Rows[R]), NCols - 1) do
      begin
        if Rows[R][C].Joined then
          Continue;              { part of the cell to its left }
        Span := 1;
        while (C + Span <= High(Rows[R])) and Rows[R][C + Span].Joined do
          Inc(Span);
        if (R = 0) and (C = 0) then
          AddPending(TTableDefElement.Create(Def));
        if C = 0 then
          AddPending(TTableRowElement.Create);
        AddPending(TTableCellElement.Create(Rows[R][C].Sides <> Common, Rows[R][C].Sides, Span));
        if Rows[R][C].El.NodeName = 'table:table-cell' then
          WalkBlocks(Rows[R][C].El);
        if Length(FPendTbl) > 0 then
        begin
          { An empty cell still has a paragraph. }
          if FFirstParagraph then
            FFirstParagraph := False
          else
          begin
            FinishStyled;
            FDoc.AppendParagraph;
          end;
          for K := 0 to High(FPendTbl) do
            FDoc.AppendElement(FDoc.Paragraphs[FDoc.ParagraphCount - 1], FPendTbl[K]);
          FPendTbl := nil;
        end;
      end;
  finally
    FInTbl := False;
  end;
  AddPending(TTableOffElement.Create);
end;

{ The value of a config:config-item anywhere under ARoot, or ADefault. }
function ConfigItem(ARoot: TDOMNode; const AName, ADefault: string): string;
var
  C: TDOMNode;
begin
  Result := ADefault;
  if ARoot = nil then
    Exit;
  C := ARoot.FirstChild;
  while C <> nil do
  begin
    if C.NodeType = ELEMENT_NODE then
    begin
      if (C.NodeName = 'config:config-item') and (AttrUtf8(TDOMElement(C), 'config:name') = AName) then
        Exit(Trim(string(UTF8Encode(C.TextContent))));
      Result := ConfigItem(C, AName, #0);
      if Result <> #0 then
        Exit;
      Result := ADefault;
    end;
    C := C.NextSibling;
  end;
end;

function ContentIsEmpty(D: TDocument): Boolean;
var
  I: Integer;
begin
  if D = nil then
    Exit(True);
  for I := 0 to D.ParagraphCount - 1 do
    if D.Paragraphs[I].Count > 0 then
      Exit(False);
  Result := True;
end;

{ At the first paragraph and where the master page changes: the codes for
  the new master's headers, footers and page numbering, as far as they
  differ from those in effect. }
procedure TOdfImporter.ApplyMasterHF(APar: TParagraph);
var
  M: TOdfMaster;
  OldPos: TPageNumPosition;
  OldStyle: TPageNumStyle;
  Supp: TSuppressSet;

  function FirstIsEmpty(AEl: TDOMElement): Boolean;
  var
    D: TDocument;
  begin
    D := ImportContent(AEl, nil);
    try
      Result := ContentIsEmpty(D);
    finally
      D.Free;
    end;
  end;

  function NumberAtTopPos(P: TPageNumPosition): Boolean;
  begin
    Result := P in [ppTopLeft, ppTopCenter, ppTopRight, ppTopOutside];
  end;

begin
  if FHFDone and (FCurMaster = FHFMaster) then
    Exit;
  FHFDone := True;
  FHFMaster := FCurMaster;
  M := MasterOf(FCurMaster);
  OldPos := FNumPos;
  OldStyle := FNumStyle;
  FNumPos := ppNone;
  FNumStyle := psArabic;
  PlaceSide(APar, M.Header, M.HeaderLeft, hfHeaderA, hfHeaderB, False);
  PlaceSide(APar, M.Footer, M.FooterLeft, hfFooterA, hfFooterB, True);
  if (FNumPos <> OldPos) or ((FNumPos <> ppNone) and (FNumStyle <> OldStyle)) then
    FDoc.AppendElement(APar, TPageNumberingElement.CreateFormat(FNumPos, FNumStyle));
  { An empty first-page header or footer: the master's first page goes
    without (a first page with a text of its own is not kept). }
  Supp := [];
  if (M.HeaderFirst <> nil) and FirstIsEmpty(M.HeaderFirst) then
  begin
    if FHF[hfHeaderA].Active then
      Include(Supp, spHeaderA);
    if NumberAtTopPos(FNumPos) then
      Include(Supp, spPageNumber);
  end;
  if (M.FooterFirst <> nil) and FirstIsEmpty(M.FooterFirst) then
  begin
    if FHF[hfFooterA].Active then
      Include(Supp, spFooterA);
    if (FNumPos <> ppNone) and not NumberAtTopPos(FNumPos) then
      Include(Supp, spPageNumber);
  end;
  if Supp <> [] then
    FDoc.AppendElement(APar, TPageNumberingElement.CreateSuppress(Supp));
end;

procedure TOdfImporter.Load(Parts: TPackageParts);
var
  M: TMemoryStream;
  Content, Styles, Meta, Settings: TXMLDocument;
  Root, Body, T: TDOMNode;

  function Parse(const AName: string; ARequired: Boolean): TXMLDocument;
  var
    Stream: TMemoryStream;
    P: TDOMParser;
    S: TXMLInputSource;
  begin
    Result := nil;
    if not Parts.Has(AName) then
    begin
      if ARequired then
        raise EOdfError.CreateFmt(rsErrTheFileHasNoS, [AName]);
      Exit;
    end;
    Stream := Parts.OpenPart(AName);
    P := TDOMParser.Create;
    try
      P.Options.PreserveWhitespace := True;
      P.Options.Namespaces := False;
      S := TXMLInputSource.Create(Stream);
      try
        try
          P.Parse(S, Result);
        except
          on E: Exception do
          begin
            FreeAndNil(Result);
            raise EOdfError.CreateFmt(rsErrSIsNotValidXMLS, [AName, E.Message]);
          end;
        end;
      finally
        S.Free;
      end;
    finally
      P.Free;
      Stream.Free;
    end;
  end;

begin
  if not Parts.Has('mimetype') then
    raise EOdfError.Create(rsErrNotAnOpenDocumentFileNoMimetype);
  M := Parts.OpenPart('mimetype');
  try
    if (M.Size < 20) or (M.Size > 200) then
      raise EOdfError.Create(rsErrNotAnOpenDocumentFile);
  finally
    M.Free;
  end;
  Content := nil;
  Styles := nil;
  Meta := nil;
  Settings := nil;
  try
    FParts := Parts;
    FPendingPics := nil;
    Content := Parse('content.xml', True);
    Styles := Parse('styles.xml', False);
    Meta := Parse('meta.xml', False);
    Settings := Parse('settings.xml', False);
    FTabsFromIndent := True;
    if Settings <> nil then
      FTabsFromIndent := ConfigItem(Settings.DocumentElement, 'TabsRelativeToIndent', 'true') <> 'false';
    FDoc.ClearContent;
    FDoc.SetStyles(NewBuiltinStyles);
    FDoc.Sheet := NoSheet;
    FDoc.FootnoteStyle := psArabic;
    FDoc.EndnoteStyle := psLowerRoman;
    if Styles <> nil then
      ReadStyleElements(Styles.DocumentElement);
    ReadStyleElements(Content.DocumentElement);
    SetupDefaults(nil);
    FState := DefaultFormattingState(FDoc.Defaults);
    FWantCols := NoColumns;
    FFirstParagraph := True;
    Root := Content.DocumentElement;
    Body := Root.FirstChild;
    while (Body <> nil) and not ((Body.NodeType = ELEMENT_NODE) and (Body.NodeName = 'office:body')) do
      Body := Body.NextSibling;
    if Body = nil then
      raise EOdfError.Create(rsErrContentXmlHasNoOfficeBody);
    T := Body.FirstChild;
    while (T <> nil) and not ((T.NodeType = ELEMENT_NODE) and (T.NodeName = 'office:text')) do
      T := T.NextSibling;
    if T = nil then
      raise EOdfError.Create(rsErrThisOpenDocumentFileIsNotA);
    WalkBlocks(T);
    FinishBlocks;
    if Meta <> nil then
    begin
      Root := Meta.DocumentElement;
      if Root <> nil then
      begin
        T := Root.FirstChild;
        while T <> nil do
        begin
          if (T.NodeType = ELEMENT_NODE) and (T.NodeName = 'office:meta') then
          begin
            Body := T.FirstChild;
            while Body <> nil do
            begin
              if (Body.NodeType = ELEMENT_NODE) and (Body.NodeName = 'dc:title') then
                FDoc.Title := Trim(Body.TextContent);
              Body := Body.NextSibling;
            end;
          end;
          T := T.NextSibling;
        end;
      end;
    end;
    FDoc.Normalize;
  finally
    Content.Free;
    Styles.Free;
    Meta.Free;
    Settings.Free;
  end;
end;

{ A master page's header (or footer): with a different left (even) page
  version, A on odd and B on even pages; otherwise A on every page.  A page
  number paragraph becomes the page numbering, when the header has not
  taken it and both versions have one at the same place (or mirrored: the
  outside corner). }
procedure TOdfImporter.PlaceSide(APar: TParagraph; AOdd, AEven: TDOMElement;
  AKindA, AKindB: THeaderFooterKind; AFooter: Boolean);
const
  Fixed: array[Boolean, 0..2] of TPageNumPosition = (
    (ppTopLeft, ppTopCenter, ppTopRight), (ppBottomLeft, ppBottomCenter, ppBottomRight));
  Outside: array[Boolean] of TPageNumPosition = (ppTopOutside, ppBottomOutside);
var
  NumOdd, NumEven: TDOMNode;
  AlOdd, AlEven: Integer;
  StOdd, StEven: TPageNumStyle;
  OddDoc, EvenDoc: TDocument;
begin
  NumOdd := nil;
  NumEven := nil;
  if FNumPos = ppNone then
  begin
    NumOdd := NumberParagraph(AOdd, AFooter, AlOdd, StOdd);
    if NumOdd <> nil then
    begin
      if AEven = nil then
        FNumPos := Fixed[AFooter, AlOdd]
      else
      begin
        NumEven := NumberParagraph(AEven, AFooter, AlEven, StEven);
        if (NumEven = nil) or (StEven <> StOdd) then
          NumOdd := nil
        else if AlEven = AlOdd then
          FNumPos := Fixed[AFooter, AlOdd]
        else if (AlOdd = 2) and (AlEven = 0) then
          FNumPos := Outside[AFooter]
        else
          NumOdd := nil;
      end;
      if NumOdd = nil then
        NumEven := nil
      else
        FNumStyle := StOdd;
    end;
  end;
  OddDoc := nil;
  EvenDoc := nil;
  try
    if AOdd <> nil then
      OddDoc := ImportContent(AOdd, NumOdd);
    if AEven <> nil then
      EvenDoc := ImportContent(AEven, NumEven);
  except
    OddDoc.Free;
    EvenDoc.Free;
    raise;
  end;
  if (EvenDoc = nil) or (ContentIsEmpty(OddDoc) = ContentIsEmpty(EvenDoc)) and
    (ContentIsEmpty(OddDoc) or ContentsEqual(OddDoc, EvenDoc)) then
  begin
    EvenDoc.Free;
    SetHF(APar, AKindA, hoEveryPage, OddDoc);
    SetHF(APar, AKindB, hoEveryPage, nil);
  end
  else
  begin
    SetHF(APar, AKindA, hoOddPages, OddDoc);
    SetHF(APar, AKindB, hoEvenPages, EvenDoc);
  end;
end;

{ Puts AContent in effect for AKind (nil or empty: none), with a code in
  APar only when that changes what is printed.  Takes AContent. }
procedure TOdfImporter.SetHF(APar: TParagraph; AKind: THeaderFooterKind; AOcc: THFOccurrence;
  AContent: TDocument);
var
  H: THeaderFooterElement;
begin
  if ContentIsEmpty(AContent) then
  begin
    AContent.Free;
    if FHF[AKind].Active then
    begin
      FDoc.AppendElement(APar, THeaderFooterElement.Create(AKind, hoDiscontinue, nil));
      FHF[AKind].Active := False;
    end;
    Exit;
  end;
  if FHF[AKind].Active and (FHF[AKind].Occ = AOcc) and ContentsEqual(FHF[AKind].Content, AContent) then
  begin
    AContent.Free;
    Exit;
  end;
  H := THeaderFooterElement.Create(AKind, AOcc, AContent);
  FDoc.AppendElement(APar, H);
  FHF[AKind].Active := True;
  FHF[AKind].Occ := AOcc;
  FHF[AKind].Content := H.Content;
end;

procedure LoadDocumentFromOdt(Doc: TDocument; const AFileName: string);
var
  Parts: TPackageParts;
begin
  Parts := TPackageParts.Create;
  try
    try
      ReadPackageFile(AFileName, Parts);
    except
      on E: EPackageError do
        raise EOdfError.Create(E.Message);
    end;
    LoadDocumentFromOdtParts(Doc, Parts);
  finally
    Parts.Free;
  end;
end;

procedure LoadDocumentFromOdtParts(Doc: TDocument; Parts: TPackageParts);
var
  X: TOdfImporter;
begin
  X := TOdfImporter.Create(Doc);
  try
    X.Load(Parts);
  finally
    X.Free;
  end;
end;

end.
