unit Layout;

{ The layout engine (specification section 11).

  Turns the document into lines of positioned text fragments for a given
  width, and places the lines on pages.  It never touches Lazarus: all
  measurement goes through TTextMeasurer, which the GUI implements with a
  canvas and tests implement with fixed widths.

  Line layout
    * line breaking after spaces, with trailing spaces hanging past the edge;
      a word wider than a line is split by characters
    * one font per fragment, taken from the effective formatting
    * the Unicode bidirectional algorithm per paragraph (unit Bidi); lines are
      reordered into visual order, and right-to-left paragraphs are right
      aligned
    * mapping in both directions between a text column (characters before a
      point in a paragraph, codes not counted) and a point

  Incremental layout
    The layout keeps one cache entry per paragraph, keyed by the paragraph's
    ID.  Update compares each paragraph's revision, the formatting state it
    starts in, the width and the defaults with what the entry was built from,
    and measures only paragraphs that differ.  Everything else costs a few
    comparisons.  Pagination is incremental the same way: a paragraph is
    placed again only when it changed or the page position it starts at
    changed.  After a page break the positions line up again, so an edit
    normally disturbs only the page it is on.

  Paragraph formatting and sections
    Indents (left, right, first line), alignment (left, centre, right,
    justified, or "start"), space before and after, line spacing, and left tab
    stops come from the paragraph's effective formatting.  A page setup code
    gives the paper and margins from its paragraph on; the text width of each
    paragraph and the page height come from it, and a change starts a new page.
    (A host that wants to wrap to a window instead leaves UsePageSetup off and
    sets Width.)

  Pagination
    Lines are never split.  A paragraph that does not fit is divided between
    pages with orphan and widow control (at least two lines stay at the foot
    and at the head; paragraphs of three lines or fewer are kept together when
    they can be).  A [PAGE BREAK] code starts a new page.  With PageHeight = 0
    there are no pages: lines are placed one after another.

  Columns
    A [COL DEF] code gives newspaper columns from its paragraph on: lines are
    broken at the column width and placed down one column, then the next,
    then on the next page.  Each line records its column and its X already
    includes the column's offset, so drawing needs nothing new.  Columns
    start where the text before them ends and the text after them goes on
    below the longest column; balanced columns are evened out where they end
    (Update re-places their paragraphs every time, since what follows them
    decides that).  A [COLUMN BREAK] moves on to the next column.  Without
    pages there are no columns to flow into, so lines are only narrower.

  Tables
    A paragraph in a table cell is broken at the cell's width less its
    padding; its lines' X include the cell's left edge, as for columns.
    Update places a row's paragraphs together (PlaceRow): each cell from the
    top of the row, the row as tall as its tallest cell and kept whole, and
    the ruled lines into PageRules.  Rows are placed again on every update.

  Not done yet: centre/right/decimal tab stops, Unicode line-break
  rules beyond "after a space", keep-with-next.

  Headers, footers and footnotes
    Pages give the headers and footers in force room at the top and bottom of
    the text area, and the footnotes referenced on a page room above the
    footer; PageDecor says where to draw them.  See docs/DESIGN-NOTES.md.

  Coordinates are in the units the measurer reports (the GUI uses pixels).
  X is relative to the left edge of the text area.  Y is relative to the top
  of the text area of the line's page (or of the document without pages). }

{$I defines.inc}

interface

uses
  SysUtils, Types, Math, Contnrs, DocumentTokens, Formatting, DocumentModel,
  UnicodeUtils, Bidi, WpImage, ListNumbering;

type
  TDocumentLayout = class;

  TFontSpec = record
    Family: UnicodeString;
    Size: Double;           { points }
    Bold: Boolean;
    Italic: Boolean;
    Underline: Boolean;
    Superscript: Boolean;   { Size is already the smaller size; drawn raised }
  end;

  { Measurement services supplied by the host. }
  TTextMeasurer = class
  public
    procedure FontMetrics(const AFont: TFontSpec; out AAscent, ADescent: Double);
      virtual; abstract;
    function TextWidth(const AFont: TFontSpec; const AText: UnicodeString): Double;
      virtual; abstract;
  end;

  TRectD = record
    Page: Integer;
    X, Y, W, H: Double;
  end;
  TRectDArray = array of TRectD;

  TLayoutFragment = record
    Element: Integer;        { index of the text element in its paragraph }
    StartCol: Integer;       { text column of the first character }
    Len: Integer;            { characters }
    Level: Integer;          { bidi level: odd is right to left }
    X, Width: Double;        { visual position inside the line's text area }
    Text: UnicodeString;
    Font: TFontSpec;
    Leader: Boolean;         { a tab that is filled with dots }
    Image: IWpImage;         { set for the object character of a picture }
    ObjHeight: Double;       { height of that picture; its width is Width }
    { A page-anchored picture takes no room in the line (Width 0, Image nil);
      it is described here and placed by PageObjects. }
    PageImage: IWpImage;
    PagePlace: TImagePlacement;
    PageWidth: Double;       { requested width in layout units; 0 fits }
    { Drawn instead of the text: a footnote's number or the page number. }
    Mark: UnicodeString;
    MarkFont: TFontSpec;
    MarkRaise: Double;       { how far above the baseline }
    RaiseBy: Double;         { superscript text: how far above the baseline }
  end;

  { A page-anchored picture placed on its page.  X and Y are measured from
    the top left of the page's text area. }
  TPageObject = record
    Page: Integer;
    X, Y, W, H: Double;
    Image: IWpImage;
  end;
  TPageObjectArray = array of TPageObject;

  { A ruled line of a table, or a horizontal line code's line: from (X1, Y1)
    to (X2, Y2), measured from the top left of the page's text area.
    Horizontal or vertical.  Width is its whole thickness in layout units
    (0: the thin line of a table) and Style how it is drawn (RuleStrokes);
    for a horizontal line code Y1 and Y2 are its middle. }
  TRule = record
    Page: Integer;
    X1, Y1, X2, Y2: Double;
    Width: Double;
    Style: TLineStyle;
  end;
  TRuleArray = array of TRule;

  TRuleDash = (rdSolid, rdDash, rdDot);
  { One line drawn for a rule: DY across from its middle (down, for a
    horizontal rule), Width thick in layout units (0: the thinnest). }
  TRuleStroke = record
    DY, Width: Double;
    Dash: TRuleDash;
  end;
  TRuleStrokeArray = array of TRuleStroke;

  TLayoutLine = record
    Top, Height, Ascent: Double;   { Top is relative to the paragraph }
    Page: Integer;                 { page the line is on }
    PageY: Double;                 { top of the line on that page }
    PageBreakBefore: Boolean;      { a page break code precedes this line }
    ColBreakBefore: Boolean;       { a column break code precedes this line }
    Col: Integer;                  { column the line is in (0 is the first) }
    ColX, ColW: Double;            { left edge (already in X) and width of that column }
    Protected: Boolean;            { inside a block protect: kept on one page }
    { Narrowed by a floating picture whose place is fixed by a line before
      this one (in this paragraph or an earlier one): the line must stay in
      that line's column, so placement never breaks before it. }
    Tied: Boolean;
    StartCol, EndCol: Integer;     { logical columns [StartCol, EndCol) }
    TrailingSpaces: Integer;       { spaces hanging at the logical end }
    X: Double;                     { left of the first fragment }
    NoteH: Double;                 { room the footnotes referenced here need }
    Fragments: array of TLayoutFragment;   { visual order, left to right }
    { The bullet or number of a list item (first line only), drawn at
      MarkerX from the left of the text area, on the line's baseline. }
    Marker: UnicodeString;
    MarkerX: Double;
    MarkerFont: TFontSpec;
    { A horizontal line code's line, drawn under this line (the paragraph's
      last): its middle RuleY down from the line's top, from RuleX1 to RuleX2
      measured like the line's own X (from ColX), or from the left of the
      page's text area when RuleAbs (a line set from the page's edge). }
    HasRule, RuleAbs: Boolean;
    RuleY, RuleX1, RuleX2, RuleW: Double;
    RuleStyle: TLineStyle;
  end;

  { The header or footer code in force for one of the four slots (ID 0:
    none), and the height of its content in layout units. }
  THFSlot = record
    ID: QWord;
    Occ: THFOccurrence;
    Height: Double;
  end;
  THFState = array[THeaderFooterKind] of THFSlot;

  { A header or footer code inside a paragraph, and the line it is on; or a
    suppress code (IsSupp), which pagination applies the same way. }
  THFCode = record
    Line: Integer;
    Col: Integer;
    Which: THeaderFooterKind;
    Slot: THFSlot;
    Element: TObject;        { THeaderFooterElement; valid while the entry is }
    IsSupp: Boolean;
    Supp: TSuppressSet;
  end;

  THeaderFooterArray = array of THeaderFooterElement;

  { A page numbering code inside a paragraph, and the line it is on. }
  TPageNumCode = record
    Line: Integer;
    Col: Integer;
    Action: TPageNumAction;
    Position: TPageNumPosition;
    Style: TPageNumStyle;
    Number: Integer;
  end;

  { A pleading paper code inside a paragraph, and the line it is on. }
  TPleadCode = record
    Line: Integer;
    Col: Integer;
    Lines: Integer;              { 0: pleading paper off }
    Spacing: Double;             { points }
  end;

  { Pleading paper on a page: Lines 0 for none. }
  TPleadInfo = record
    Lines: Integer;
    Spacing: Double;
  end;

  { A piece of text drawn on a page outside the text: X its left edge and
    Baseline its baseline, from the top left of the page's text area. }
  TDecorText = record
    Text: UnicodeString;
    X, Baseline: Double;
  end;

  { The page number of a page: what it is, where and how it is printed. }
  TPageNumInfo = record
    Number: Integer;
    Position: TPageNumPosition;   { ppNone: not printed }
    Style: TPageNumStyle;
    Suppressed: Boolean;          { not printed on this page }
  end;

  { A footnote referenced in a paragraph, laid out at the note width. }
  TNoteLayout = record
    Number: Integer;
    Line: Integer;
    Col: Integer;
    Height: Double;
    Body: TDocumentLayout;   { owned by the cache entry }
  end;

  { Where the header, footer and footnote blocks of a page go: positions
    are from the top left of the page's text area. }
  TDecorBlock = record
    Layout: TDocumentLayout;     { owned by the layout: never free it }
    X, Y: Double;
    Mark: UnicodeString;         { a footnote's number, drawn left of it }
    MarkFont: TFontSpec;
    MarkBaseline: Double;
    { A footnote or endnote: the paragraph whose code it is and which of
      that paragraph's footnotes (or endnotes) it is, from 0; NotePara is
      -1 for a header or footer. }
    NotePara, NoteIndex: Integer;
    Endnote: Boolean;
  end;
  TPageDecor = record
    Blocks: array of TDecorBlock;
    HasSeparator: Boolean;       { the line above the footnotes }
    SepX, SepY, SepW: Double;    { from the left of the text area; SepY its middle }
    SepStyle: TLineStyle;
    SepThickness: Double;        { layout units; 0 for the thinnest line }
    HasFooter: Boolean;
    { The page number printed in the margin by page numbering codes: its
      baseline is above the text area (negative) or below it. }
    HasNumber: Boolean;
    NumberText: UnicodeString;
    NumberX, NumberBaseline: Double;
    NumberFont: TFontSpec;
    { Pleading paper: the line numbers in the left margin, in PleadFont, and
      its lines down the page (SeparatorRules gives them with the footnote
      separator). }
    PleadNums: array of TDecorText;
    PleadFont: TFontSpec;
    PleadRules: TRuleArray;
  end;

  { Header and footer state at the first line of a page. }
  TPageStart = record
    Page: Integer;
    HF: THFState;
    Supp: TSuppressSet;
    Top, Bottom: Double;
  end;

  TPageInfo = record
    HF: THFState;
    Supp: TSuppressSet;            { what a suppress code hides on this page }
    Top, Bottom: Double;
    Valid: Boolean;
    NotePara, NoteIndex: array of Integer;
  end;

  { Geometry of one page in layout units. }
  TPageGeometry = record
    PageWidth, PageHeight: Double;
    MarginLeft, MarginRight, MarginTop, MarginBottom: Double;
    TextWidth, TextHeight: Double;
  end;

  { A floating picture of a paragraph: against the left or right edge of
    its column, Top measured from the top of the paragraph's first line. }
  TFloatBox = record
    Image: IWpImage;
    Right: Boolean;
    Top, W, H: Double;
  end;

  { The room floating pictures take on one side, as the text goes on down
    the page: lines whose top is above Bottom (measured from where the next
    paragraph's first line will start) keep Width clear on that side. }
  TFloatSide = record
    Bottom, Width: Double;
  end;
  { Setup and Cols: the paper and columns the pictures were placed with; a
    paragraph with others starts a new page or column block, where the
    room does not go on. }
  TFloatCarry = record
    L, R: TFloatSide;
    Setup: TPageSetup;
    Cols: TColumnDef;
  end;

  TLayoutParagraph = record
    Top, Height: Double;           { Top: continuous position, no pages }
    SpaceBefore, SpaceAfter: Double;
    Setup: TPageSetup;             { paper in force for this paragraph }
    FirstPage, LastPage: Integer;
    RTL: Boolean;
    PageBreakAfter: Boolean;       { a page break code ends the paragraph }
    ColBreakAfter: Boolean;        { a column break code ends the paragraph }
    Columns: TColumnDef;           { columns in force for this paragraph }
    ColW: Double;                  { width of one column (the text width without columns) }
    Cols: Integer;
    { Tables: the paragraph is in a cell of column TblCol (0 is the first);
      TblCellStart: it begins the cell, TblRowStart: it begins a row,
      TblNew: it begins a table.  CellX and CellW are the cell's left edge
      (from the left of the text area or column) and width, in layout units;
      the lines are CellPad narrower on each side.  CellSides are the cell's
      lines (meaningful where the cell starts).  TblRow numbers the rows of
      the document, set when the paragraph is placed. }
    InTable: Boolean;
    TblCol, TblSpan: Integer;      { first column of the cell, and how many it takes }
    TblCellStart, TblRowStart, TblNew: Boolean;
    Table: TTableDef;
    CellX, CellW, CellPad: Double;
    CellSides: TCellSides;
    TblRow: Integer;
    Notes: array of TNoteLayout;
    EndNotes: array of TNoteLayout;  { endnotes referenced here (Line unused) }
    EndPlaces: array of record     { [Endnote Placement] codes, by column }
      Col: Integer;
      Restart: Boolean;
    end;
    HFCodes: array of THFCode;
    PNCodes: array of TPageNumCode;
    PleadCodes: array of TPleadCode;
    Levels: TByteDynArray;         { bidi level of every character }
    Floats: array of TFloatBox;
    Lines: array of TLayoutLine;
  end;

  { Where the next line goes. }
  TPageState = record
    Page: Integer;
    Y: Double;
    Force: Boolean;                { the next content must start a new page }
    ForceCol: Boolean;             { ... or the next column }
    Cols: TColumnDef;              { columns of the block being filled }
    Col: Integer;                  { column being filled }
    ColTop: Double;                { where the columns start on this page }
    ColMaxY: Double;               { bottom of the longest column so far on this page }
    HasSetup: Boolean;
    Setup: TPageSetup;             { paper of the page being filled }
    HF: THFState;                  { headers and footers of this page }
    Pend: THFState;                { codes that take effect on the next page }
    HasPend: array[THeaderFooterKind] of Boolean;
    Supp: TSuppressSet;            { suppressed on this page }
    PendSupp: TSuppressSet;        { suppress codes for the next page }
    Top: Double;                   { header room: where the text starts }
    Bottom: Double;                { footer room at the foot }
    NoteH: Double;                 { footnote room used, separator included }
    FloatBottom: Double;           { below the floating pictures in this column }
  end;

  { One cached paragraph.  Internal to the layout, public only so that the
    cache can be typed. }
  TLayoutEntry = class
  public
    DefaultsRevision: Integer;
    FootStyle, EndStyle: TPageNumStyle;   { how the notes were numbered }
    ID: QWord;
    LayoutWidth: Double;
    NoteSep: TNoteSeparator;              { and spaced (NoteSpacing) }
    PageStarts: array of TPageStart;
    Para: TLayoutParagraph;
    Placed: Boolean;
    PlacedNextKeep: Double;        { the next paragraph's protected start it was placed with }
    PlacedPageHeight, PlacedGap: Double;
    PlacedReach: Double;           { the floats' reach it was placed with }
    Revision: Integer;
    Stamp: Integer;
    StartEnd, EndEnd: Integer;     { endnote numbers before and after }
    StartFloat, EndFloat: TFloatCarry;   { floating pictures' room before and after }
    StartList, EndList: TListCounters;   { list numbers before and after }
    StartNote, EndNote: Integer;   { footnote numbers before and after }
    StartPS, EndPS: TPageState;
    StartState, EndState: TFormattingState;
    StylesRevision: Integer;
    UnitsPerPoint: Double;
    UsePageSetup: Boolean;
    procedure ClearNotes;
    destructor Destroy; override;
  end;
  TLayoutEntryArray = array of TLayoutEntry;

  { An endnote: FOrder[Order].Para.EndNotes[Index]. }
  TEndRef = record
    Order, Index: Integer;
  end;
  TEndRefArray = array of TEndRef;

  TDocumentLayout = class
  private
    FCache: TFPHashObjectList;
    FDecorCache: TFPHashObjectList;
    FDoc: TDocument;
    FEndNo: Integer;
    FEnds: array of record          { endnotes placed after the text }
      Page: Integer;
      Y: Double;
      Order, Index: Integer;       { FOrder[Order].Para.EndNotes[Index] }
    end;
    FFloat: TFloatCarry;
    FGeoms: array of TPageGeometry;
    FHFElems: array of TObject;
    FListNo: TListCounters;
    FMeasurer: TTextMeasurer;
    FNoteNo: Integer;
    FOrder: TLayoutEntryArray;
    FPageCount: Integer;
    FPageHeight: Double;
    FPageNumberText: UnicodeString;
    FPageNums: array of TPageNumInfo;
    FPages: array of TPageInfo;
    FParaGap: Double;
    FPleads: array of TPleadInfo;
    FRelaid, FPlaced: Integer;
    FRules: TRuleArray;
    FStamp: Integer;
    FTotalHeight: Double;
    FUnitsPerPoint: Double;
    FUsePageSetup: Boolean;
    FWidth: Double;
    function ActiveOn(const ASlot: THFSlot; APage: Integer): Boolean;
    procedure AddRule(APage: Integer; AX1, AY1, AX2, AY2: Double);
    procedure BalanceColumns(const AOrder: TLayoutEntryArray; AFrom, ATo: Integer;
      var S: TPageState);
    procedure BuildPageInfo;
    procedure BuildParagraph(P: TParagraph; var AState: TFormattingState;
      out Lay: TLayoutParagraph);
    function ContentLayout(ADoc: TDocument; AWidth: Double;
      const APageText: UnicodeString): TDocumentLayout;
    function DecorLayout(AID: QWord; APage: Integer): TDocumentLayout;
    function FontFor(const AState: TFormattingState): TFontSpec;
    function GeometryFor(const ASetup: TPageSetup): TPageGeometry;
    function GetParagraph(AIndex: Integer): TLayoutParagraph;
    function GetParagraphCount: Integer;
    function LeadingKeep(const APara: TLayoutParagraph; ANextKeep, ANextBefore: Double): Double;
    function LineIndexForColumn(const P: TLayoutParagraph; ACol: Integer): Integer;
    function Measure(const AFont: TFontSpec; const AText: UnicodeString): Double;
    { Between two footnotes, and the room the separator takes above them,
      in layout units, from the document's separator options. }
    function NoteGap: Double;
    function NoteSepRoom: Double;
    procedure PageNumberDecor(APage: Integer; const AGeo: TPageGeometry; var ADecor: TPageDecor);
    procedure PlaceEndnoteRun(const AOrder: TLayoutEntryArray; const ARefs: TEndRefArray;
      var S: TPageState; AAppend: Boolean);
    procedure PlaceParagraph(E: TLayoutEntry; var S: TPageState; ANextKeep, ANextBefore: Double;
      AFloatReach: Double = 0; AFloatNotes: Double = 0);
    procedure PlaceRow(const AOrder: TLayoutEntryArray; AFrom, ATo: Integer;
      var S: TPageState; ATableEnds: Boolean);
    procedure PleadingDecor(APage: Integer; const AGeo: TPageGeometry; var ADecor: TPageDecor);
    function PrefixWidth(const AFrag: TLayoutFragment; AChars: Integer): Double;
    function RunHeight(const APara: TLayoutParagraph; AFrom: Integer;
      ANextKeep, ANextBefore: Double): Double;
    function ShownOn(const ASlot: THFSlot; AKind: THeaderFooterKind; APage: Integer;
      ASupp: TSuppressSet): Boolean;
    procedure StateNewPage(var S: TPageState; APaged: Boolean);
    procedure StateNextColumn(var S: TPageState; APaged: Boolean);
    procedure StateTopBottom(var S: TPageState; APaged: Boolean);

  public
    constructor Create(ADocument: TDocument; AMeasurer: TTextMeasurer;
      AWidth: Double; AParagraphGap: Double);
    { Discards the cache and lays the whole document out again. }
    procedure Build;
    { Caret position for a text column: X, and the line it is on. }
    function CaretPoint(AParagraph, ACol: Integer; out ALine: Integer): Double;
    { Nearest text column to X on a line. }
    function ColumnAt(AParagraph, ALine: Integer; AX: Double): Integer;
    { The floating pictures of a page (in draft view, page 0), measured like
      PageObjects. }
    function FloatObjects(APage: Integer): TPageObjectArray;
    { Forgets all cached paragraphs (after a font or measurer change). }
    procedure InvalidateAll;
    { Bidi level of the character at a column (the one before it for the
      end of a paragraph). }
    function LevelAt(AParagraph, ACol: Integer): Integer;
    { The line at a point of a page (clamped to the nearest line).  AX picks
      the column. }
    procedure LineAtPoint(APage: Integer; AX, AY: Double; out AParagraph, ALine: Integer);
    { Headers, footers and footnotes of a page (empty without pages). }
    function PageDecor(APage: Integer): TPageDecor;
    { Geometry of a page; the text area of the first page without page setup. }
    function PageGeometry(APage: Integer): TPageGeometry;
    { The headers (or with AFooters the footers) printed on a page, A before
      B: the codes' elements, which belong to the document. }
    function PageHeaderFooters(APage: Integer; AFooters: Boolean;
      AWithSuppressed: Boolean = False): THeaderFooterArray;
    { The page number of a page (index 0 is the first) as page numbering
      codes make it: what a [PAGE NUMBER] code in a header or footer shows. }
    function PageNumberLabel(APage: Integer): UnicodeString;
    function PageNumInfo(APage: Integer): TPageNumInfo;
    { The page-anchored pictures of a page, in the order of the text. }
    function PageObjects(APage: Integer): TPageObjectArray;
    { The ruled lines of the tables on a page. }
    function PageRules(APage: Integer): TRuleArray;
    { What a suppress code hides on the page. }
    function PageSuppress(APage: Integer): TSuppressSet;
    { Rectangles covering columns [ACol1, ACol2) of a paragraph. }
    function SelectionRects(AParagraph, ACol1, ACol2: Integer): TRectDArray;
    { Up and Down in a table: the line above or below (ADelta -1 or 1) the
      line ALine of paragraph AParagraph when that is in another row of the
      table, in the cell of the same column (or the nearest one before it).
      False when the ordinary next or previous line is the right one. }
    function TableVertical(AParagraph, ALine, ADelta: Integer;
      out ATargetPara, ATargetLine: Integer): Boolean;
    { Brings the layout up to date with the document, measuring only what
      changed. }
    procedure Update;
    destructor Destroy; override;
    property PageCount: Integer read FPageCount;
    { Height of the text area of a page; 0 means no pages. }
    property PageHeight: Double read FPageHeight write FPageHeight;
    { What a page number code shows; empty shows "#".  Set on the layouts of
      headers and footers. }
    property PageNumberText: UnicodeString read FPageNumberText write FPageNumberText;
    property ParagraphCount: Integer read GetParagraphCount;
    property ParagraphGap: Double read FParaGap write FParaGap;
    property Paragraphs[AIndex: Integer]: TLayoutParagraph read GetParagraph;
    property PlacedCount: Integer read FPlaced;
    { Paragraphs measured again, and paragraphs placed on pages again, by the
      last Update. }
    property RelaidCount: Integer read FRelaid;
    property TotalHeight: Double read FTotalHeight;
    { Layout units per point of length in the document (1 for points, 96/72
      for pixels at 96 dpi). }
    property UnitsPerPoint: Double read FUnitsPerPoint write FUnitsPerPoint;
    { Take text width and page height from the document's page setup codes
      (True), or use Width and PageHeight (False). }
    property UsePageSetup: Boolean read FUsePageSetup write FUsePageSetup;
    { Text width when UsePageSetup is off. }
    property Width: Double read FWidth write FWidth;
  end;

{ Tabs are laid out as four spaces. }
function ExpandTabs(const S: UnicodeString): UnicodeString;

const
  SuperscriptScale = 0.6;    { superscript text is this much of the size in force }
  SuperscriptRaise = 0.6;    { and raised by this much of its own ascent }
  HardSpaceChar = $00A0;     { a space the line never breaks at }
  HardHyphenChar = $2011;    { a hyphen the line never breaks at }
  SoftHyphenChar = $00AD;    { where a word may be divided; shown only then }

{ Text as it is measured and drawn: tabs expanded, a hard space drawn as an
  ordinary space and a hard hyphen as an ordinary hyphen, and soft hyphens
  left out (the layout puts a hyphen in their place at the end of a line).
  Line breaking works on the real characters, so this changes only what is
  drawn.  (Drawing the look-alike also matters for the PDF: fonts give a hard
  space the same glyph as a space, and the font subsetter spoils a glyph that
  two characters share.)  Every width is measured on this form, so drawing
  must use it too. }
function DisplayText(const S: UnicodeString): UnicodeString;
{ A fragment's text for a system call that orders text by the bidi
  algorithm itself, as the screen's text drawing does: DisplayText, and for
  a fragment running right to left, between right-to-left marks (U+200F).
  The layout has already put each fragment in its place.  Without the marks
  the system takes the text as left to right, and draws a Hebrew word's
  trailing space, or the full stop after it, on its right instead of its
  left.  The marks have no width.  (The PDF needs none: it reverses the
  text itself.) }
function ScreenText(const AText: UnicodeString; ALevel: Integer): UnicodeString;
{ The dots that fill a leader tab of the given width (right aligned by the
  caller): as many " ." units as fit. }
function LeaderText(AMeasurer: TTextMeasurer; const AFont: TFontSpec;
  AWidth: Double): UnicodeString;

{ True when two layouts are identical in every position and font; used to
  check that incremental updates equal a fresh layout. }
function LayoutsEqual(A, B: TDocumentLayout): Boolean;

{ The lines to draw for a rule, after its style: one for a single, thick,
  dashed or dotted line, two for a double, thick-thin or thin-thick one,
  together as thick as the rule. }
function RuleStrokes(const ARule: TRule): TRuleStrokeArray;
{ The footnote separator of ADecor as a rule to draw (none without one),
  and pleading paper's lines, relative to the top left of its page's text
  area. }
function SeparatorRules(const ADecor: TPageDecor; APage: Integer): TRuleArray;

implementation

uses
  OwnedObjects;

function DisplayText(const S: UnicodeString): UnicodeString;
var
  I: Integer;
  Plain: Boolean;
begin
  Plain := True;
  for I := 1 to Length(S) do
    if (S[I] = #9) or (S[I] = WideChar(HardHyphenChar)) or (S[I] = WideChar(SoftHyphenChar)) or
      (S[I] = WideChar(HardSpaceChar)) then
    begin
      Plain := False;
      Break;
    end;
  if Plain then
    Exit(S);
  Result := '';
  for I := 1 to Length(S) do
    if S[I] = #9 then
      Result := Result + '    '
    else if S[I] = WideChar(HardHyphenChar) then
      Result := Result + '-'
    else if S[I] = WideChar(HardSpaceChar) then
      Result := Result + ' '
    else if S[I] <> WideChar(SoftHyphenChar) then
      Result := Result + S[I];
end;

function ExpandTabs(const S: UnicodeString): UnicodeString;
var
  I: Integer;
begin
  if Pos(#9, S) = 0 then
    Exit(S);
  Result := '';
  for I := 1 to Length(S) do
    if S[I] = #9 then
      Result := Result + '    '
    else
      Result := Result + S[I];
end;

function FloatCarryActive(const C: TFloatCarry): Boolean;
begin
  Result := (C.L.Bottom > 0) or (C.R.Bottom > 0);
end;

function FloatCarryEquals(const A, B: TFloatCarry): Boolean;
begin
  Result := (Abs(A.L.Bottom - B.L.Bottom) < 0.001) and (Abs(A.L.Width - B.L.Width) < 0.001) and
    (Abs(A.R.Bottom - B.R.Bottom) < 0.001) and (Abs(A.R.Width - B.R.Width) < 0.001);
  if Result and FloatCarryActive(A) then
    Result := PageSetupEquals(A.Setup, B.Setup) and ColumnDefEquals(A.Cols, B.Cols);
end;

function FontsEqual(const A, B: TFontSpec): Boolean;
begin
  Result := (A.Family = B.Family) and (Abs(A.Size - B.Size) < 1e-9) and
    (A.Bold = B.Bold) and (A.Italic = B.Italic) and (A.Underline = B.Underline) and
    (A.Superscript = B.Superscript);
end;

function IsLetterCP(C: Cardinal): Boolean;
begin
  Result := ((C >= Ord('A')) and (C <= Ord('Z'))) or ((C >= Ord('a')) and (C <= Ord('z'))) or
    ((C >= Ord('0')) and (C <= Ord('9'))) or
    ((C >= $C0) and (C <> $D7) and (C <> $F7) and not ((C >= $2000) and (C <= $2BFF)) and
    (C <> $FFFC));
end;

{ True when a line may break after the character at AIndex: a soft hyphen,
  or an ordinary hyphen between two letters (so "well-known" may divide, but
  not "-5", " - " or "--"). }
function HyphenBreakAfter(const ACPs: TCardinalDynArray; AIndex: Integer): Boolean;
begin
  Result := False;
  if (AIndex < 0) or (AIndex > High(ACPs)) then
    Exit;
  if ACPs[AIndex] = SoftHyphenChar then
    Exit(True);
  if ACPs[AIndex] = Ord('-') then
    Result := (AIndex > 0) and (AIndex < High(ACPs)) and IsLetterCP(ACPs[AIndex - 1]) and
      IsLetterCP(ACPs[AIndex + 1]);
end;

function IsSpaceCP(C: Cardinal): Boolean;
begin
  Result := C = $20;
end;

function IsTabCP(C: Cardinal): Boolean;
begin
  Result := C = 9;
end;

function LayoutStateEquals(const A, B: TFormattingState): Boolean;
begin
  Result := (A.Bold = B.Bold) and (A.Italic = B.Italic) and
    (A.Underline = B.Underline) and (A.Superscript = B.Superscript) and
    (A.FontFamily = B.FontFamily) and
    FontSizeEquals(A.FontSize, B.FontSize) and (A.Direction = B.Direction) and
    (A.Alignment = B.Alignment) and (Abs(A.LeftIndent - B.LeftIndent) < 1e-9) and
    (Abs(A.RightIndent - B.RightIndent) < 1e-9) and
    (Abs(A.FirstLineIndent - B.FirstLineIndent) < 1e-9) and
    (Abs(A.SpaceBefore - B.SpaceBefore) < 1e-9) and (Abs(A.SpaceAfter - B.SpaceAfter) < 1e-9) and
    (Abs(A.LineSpacing - B.LineSpacing) < 1e-9) and (Abs(A.LineHeight - B.LineHeight) < 1e-9) and
    TabSetEqual(A.TabStops, B.TabStops) and
    PageSetupEquals(A.PageSetup, B.PageSetup) and ColumnDefEquals(A.Columns, B.Columns) and
    TableDefEquals(A.Table, B.Table) and (A.TblCol = B.TblCol) and (A.TblSpan = B.TblSpan) and
    (A.Image = B.Image) and
    (A.ListStyle = B.ListStyle) and (A.ListLevel = B.ListLevel) and
    (A.ListScheme = B.ListScheme) and
    (Abs(A.ImageWidth - B.ImageWidth) < 1e-9) and
    PlacementEquals(A.ImagePlace, B.ImagePlace);
end;

function LeaderText(AMeasurer: TTextMeasurer; const AFont: TFontSpec;
  AWidth: Double): UnicodeString;
var
  Unit1: Double;
  N, I: Integer;
begin
  Result := '';
  Unit1 := AMeasurer.TextWidth(AFont, ' .');
  if Unit1 <= 0 then
    Exit;
  N := Trunc(AWidth / Unit1);
  for I := 1 to N do
    Result := Result + ' .';
end;

{ The text goes AHeight further down: the floats' room shrinks by it. }
procedure LowerFloats(var C: TFloatCarry; AHeight: Double);

  procedure Side(var F: TFloatSide);
  begin
    F.Bottom := F.Bottom - AHeight;
    if F.Bottom <= 0.001 then
    begin
      F.Bottom := 0;
      F.Width := 0;
    end;
  end;

begin
  Side(C.L);
  Side(C.R);
end;

function RuleStrokes(const ARule: TRule): TRuleStrokeArray;
var
  T: Double;

  procedure Add(ADY, AWidth: Double; ADash: TRuleDash);
  begin
    SetLength(Result, Length(Result) + 1);
    Result[High(Result)].DY := ADY;
    Result[High(Result)].Width := AWidth;
    Result[High(Result)].Dash := ADash;
  end;

begin
  Result := nil;
  T := ARule.Width;
  case ARule.Style of
    lnDouble:
      begin
        Add(-T * 0.35, T * 0.3, rdSolid);
        Add(T * 0.35, T * 0.3, rdSolid);
      end;
    lnThickThin:
      begin
        Add(-T * 0.2, T * 0.6, rdSolid);
        Add(T * 0.41, T * 0.18, rdSolid);
      end;
    lnThinThick:
      begin
        Add(-T * 0.41, T * 0.18, rdSolid);
        Add(T * 0.2, T * 0.6, rdSolid);
      end;
    lnDashed: Add(0, T, rdDash);
    lnDotted: Add(0, T, rdDot);
  else
    Add(0, T, rdSolid);
  end;
end;

function ScreenText(const AText: UnicodeString; ALevel: Integer): UnicodeString;
const
  RLM = WideChar($200F);
begin
  Result := DisplayText(AText);
  if Odd(ALevel) then
    Result := RLM + Result + RLM;
end;

function SeparatorRules(const ADecor: TPageDecor; APage: Integer): TRuleArray;
var
  I: Integer;
begin
  Result := nil;
  SetLength(Result, Length(ADecor.PleadRules));
  for I := 0 to High(ADecor.PleadRules) do
  begin
    Result[I] := ADecor.PleadRules[I];
    Result[I].Page := APage;
  end;
  if not ADecor.HasSeparator then
    Exit;
  I := Length(Result);
  SetLength(Result, I + 1);
  Result[I] := Default(TRule);
  Result[I].Page := APage;
  Result[I].X1 := ADecor.SepX;
  Result[I].X2 := ADecor.SepX + ADecor.SepW;
  Result[I].Y1 := ADecor.SepY;
  Result[I].Y2 := ADecor.SepY;
  Result[I].Width := ADecor.SepThickness;
  Result[I].Style := ADecor.SepStyle;
end;

function SlotEquals(const A, B: THFSlot): Boolean;
begin
  Result := (A.ID = B.ID) and (A.Occ = B.Occ) and (Abs(A.Height - B.Height) < 0.001);
end;

function PageStateEquals(const A, B: TPageState): Boolean;
var
  K: THeaderFooterKind;
begin
  if (A.Force <> B.Force) or (A.ForceCol <> B.ForceCol) then
    Exit(False);
  if not ColumnDefEquals(A.Cols, B.Cols) or (A.Col <> B.Col) or
    (Abs(A.ColTop - B.ColTop) > 0.001) or (Abs(A.ColMaxY - B.ColMaxY) > 0.001) then
    Exit(False);
  for K := Low(THeaderFooterKind) to High(THeaderFooterKind) do
    if not SlotEquals(A.HF[K], B.HF[K]) or (A.HasPend[K] <> B.HasPend[K]) or
      (A.HasPend[K] and not SlotEquals(A.Pend[K], B.Pend[K])) then
      Exit(False);
  if (A.Supp <> B.Supp) or (A.PendSupp <> B.PendSupp) then
    Exit(False);
  if not A.Force and ((Abs(A.Top - B.Top) > 0.001) or (Abs(A.Bottom - B.Bottom) > 0.001) or
    (Abs(A.NoteH - B.NoteH) > 0.001)) then
    Exit(False);
  if A.Page <> B.Page then
    Exit(False);
  if Abs(A.FloatBottom - B.FloatBottom) > 0.001 then
    Exit(False);
  if A.HasSetup <> B.HasSetup then
    Exit(False);
  if A.HasSetup and not PageSetupEquals(A.Setup, B.Setup) then
    Exit(False);
  { When a new page is forced, how far down the old page we are does not
    matter, only whether it is untouched. }
  if A.Force then
    Result := (A.Y > 0.001) = (B.Y > 0.001)
  else
    Result := Abs(A.Y - B.Y) < 0.001;
end;

{ ---- internal building blocks ---- }

type
  TPiece = record
    Element: Integer;
    StartCol: Integer;
    Text: UnicodeString;
    Font: TFontSpec;
    BreakBefore: Boolean;    { a page or column break code came just before this text }
    BreakCol: Boolean;       { ... and it was a column break }
    Image: IWpImage;         { picture in force for object characters here }
    ImageWidth: Double;
    ImagePlace: TImagePlacement;
    Note: TObject;           { a footnote code came just before this text }
    PageNum: Boolean;        { a page number code came just before this text }
  end;

  TSegment = record
    Element: Integer;
    StartCol: Integer;
    Len: Integer;
    Level: Integer;
    Text: UnicodeString;
    Font: TFontSpec;
    Width: Double;
    TrailWidth: Double;
    TrailSpaces: Integer;
    EndsWithSpace: Boolean;
    HyphenBreak: Boolean;    { ends with a hyphen or soft hyphen the line may break after }
    SoftHyphenW: Double;     { ends with a soft hyphen: the width of the hyphen shown
                               there if the line breaks }
    BreakBefore: Boolean;
    BreakCol: Boolean;
    IsTab: Boolean;
    TabLeader: Boolean;      { set when the tab is resolved }
    TabFollow: Double;       { width of the text after a tab, up to the next tab }
    TabDecimal: Double;      { width of that text up to its decimal point }
    IsObject: Boolean;       { a picture }
    Image: IWpImage;
    ObjHeight: Double;
    PageImage: IWpImage;
    PagePlace: TImagePlacement;
    PageWidth: Double;
    Mark: UnicodeString;
    MarkFont: TFontSpec;
    MarkRaise: Double;
  end;
  TSegArray = array of TSegment;

const
  { Spacing of headers, footers and notes, in points (WordPerfect's
    defaults where it has them). }
  HFGapPt = 12;          { 0.167": between a header or footer and the text }
  CellPadPt = 6;         { 0.083": between a table cell's lines and its text }
  CellPadTopPt = 3;      { above and below the text of a table cell }
  NoteGapPt = 4;         { between two endnotes (footnotes: TNoteSeparator) }
  NoteIndentPt = 14;     { a note's text starts after its number }
  EndnoteGapPt = 12;     { between the text and the first endnote: a blank line }

procedure TLayoutEntry.ClearNotes;
var
  I: Integer;
begin
  for I := 0 to High(Para.Notes) do
    Para.Notes[I].Body.Free;
  Para.Notes := nil;
  for I := 0 to High(Para.EndNotes) do
    Para.EndNotes[I].Body.Free;
  Para.EndNotes := nil;
  Para.HFCodes := nil;
end;

destructor TLayoutEntry.Destroy;
begin
  ClearNotes;
  inherited Destroy;
end;

{ ---- construction ---- }

constructor TDocumentLayout.Create(ADocument: TDocument; AMeasurer: TTextMeasurer;
  AWidth: Double; AParagraphGap: Double);
begin
  inherited Create;
  FDoc := ADocument;
  FMeasurer := AMeasurer;
  FWidth := AWidth;
  FParaGap := AParagraphGap;
  FUnitsPerPoint := 1.0;
  FCache := TFPHashObjectList.Create(False);
  FDecorCache := TFPHashObjectList.Create(True);
end;

{ Page index 0 is page 1, an odd page. }
function TDocumentLayout.ActiveOn(const ASlot: THFSlot; APage: Integer): Boolean;
begin
  Result := (ASlot.ID <> 0) and ((ASlot.Occ = hoEveryPage) or
    ((ASlot.Occ = hoOddPages) and not Odd(APage)) or
    ((ASlot.Occ = hoEvenPages) and Odd(APage)));
end;

procedure TDocumentLayout.AddRule(APage: Integer; AX1, AY1, AX2, AY2: Double);
var
  N: Integer;
begin
  N := Length(FRules);
  SetLength(FRules, N + 1);
  FRules[N].Page := APage;
  FRules[N].X1 := AX1;
  FRules[N].Y1 := AY1;
  FRules[N].X2 := AX2;
  FRules[N].Y2 := AY2;
  FRules[N].Width := 0;
  FRules[N].Style := lnSingle;
end;

{ ---- incremental update ---- }

procedure TDocumentLayout.Build;
begin
  InvalidateAll;
  Update;
end;

{ Per page: the header and footer state at its first line (carried over to
  pages that have none) and the footnotes referenced on it. }
procedure TDocumentLayout.BuildPageInfo;
var
  I, J, Pg, N, L, Eff: Integer;
  Para: TLayoutParagraph;
  Empty: TPageInfo;
  Fmt: array of Integer;          { per page: the last format code taking effect, as I*65536+J; -1 none }
  Restart: array of Integer;
  Cur: TPageNumInfo;
  C: TPageNumCode;
  Plead: array of Integer;        { per page: the last pleading code taking effect, as Fmt; -1 none }
  CurPlead: TPleadInfo;

  { The page a code on line AL of paragraph AI takes effect on: its own when
    it is on the page's first line, otherwise the next; -1 past the end. }
  function EffectivePage(AI, AL: Integer): Integer;
  var
    P: TLayoutParagraph;
    APg: Integer;
    AFirst: Boolean;
  begin
    P := FOrder[AI].Para;
    APg := P.Lines[AL].Page;
    if AL > 0 then
      AFirst := P.Lines[AL - 1].Page <> APg
    else
      AFirst := (AI = 0) or (Length(FOrder[AI - 1].Para.Lines) = 0) or
        (FOrder[AI - 1].Para.Lines[High(FOrder[AI - 1].Para.Lines)].Page <> APg);
    if AFirst then Result := APg else Result := APg + 1;
    if (Result < 0) or (Result >= FPageCount) then
      Result := -1;
  end;

begin
  FPages := nil;
  SetLength(FPages, FPageCount);
  Empty := Default(TPageInfo);
  for I := 0 to High(FPages) do
    FPages[I] := Empty;
  for I := 0 to High(FOrder) do
    for J := 0 to High(FOrder[I].PageStarts) do
    begin
      Pg := FOrder[I].PageStarts[J].Page;
      if (Pg < 0) or (Pg >= FPageCount) or FPages[Pg].Valid then
        Continue;
      FPages[Pg].HF := FOrder[I].PageStarts[J].HF;
      FPages[Pg].Supp := FOrder[I].PageStarts[J].Supp;
      FPages[Pg].Top := FOrder[I].PageStarts[J].Top;
      FPages[Pg].Bottom := FOrder[I].PageStarts[J].Bottom;
      FPages[Pg].Valid := True;
    end;
  for I := 1 to High(FPages) do
    if not FPages[I].Valid then
    begin
      FPages[I].HF := FPages[I - 1].HF;
      FPages[I].Top := FPages[I - 1].Top;
      FPages[I].Bottom := FPages[I - 1].Bottom;
    end;
  for I := 0 to High(FOrder) do
  begin
    Para := FOrder[I].Para;
    for J := 0 to High(Para.Notes) do
    begin
      if (Para.Notes[J].Line < 0) or (Para.Notes[J].Line > High(Para.Lines)) then
        Continue;
      Pg := Para.Lines[Para.Notes[J].Line].Page;
      if (Pg < 0) or (Pg >= FPageCount) then
        Continue;
      N := Length(FPages[Pg].NotePara);
      SetLength(FPages[Pg].NotePara, N + 1);
      SetLength(FPages[Pg].NoteIndex, N + 1);
      FPages[Pg].NotePara[N] := I;
      FPages[Pg].NoteIndex[N] := J;
    end;
  end;

  { Page numbers.  A code takes effect on its page when it is on the page's
    first line, otherwise from the next page (as header codes do). }
  FPageNums := nil;
  SetLength(FPageNums, FPageCount);
  Fmt := nil;
  Restart := nil;
  SetLength(Fmt, FPageCount);
  SetLength(Restart, FPageCount);
  for Pg := 0 to FPageCount - 1 do
  begin
    Fmt[Pg] := -1;
    Restart[Pg] := 0;
    FPageNums[Pg].Suppressed := False;
  end;
  for I := 0 to High(FOrder) do
  begin
    Para := FOrder[I].Para;
    for J := 0 to High(Para.PNCodes) do
    begin
      L := Para.PNCodes[J].Line;
      if (L < 0) or (L > High(Para.Lines)) then
        Continue;
      Eff := EffectivePage(I, L);
      if Eff < 0 then
        Continue;
      case Para.PNCodes[J].Action of
        pnaRestart: Restart[Eff] := Para.PNCodes[J].Number;
        pnaSuppress: ;   { from pagination, as headers are }
      else
        Fmt[Eff] := I * 65536 + J;
      end;
    end;
  end;
  Cur.Number := 0;
  Cur.Position := ppNone;
  Cur.Style := psArabic;
  for Pg := 0 to FPageCount - 1 do
  begin
    if Fmt[Pg] >= 0 then
    begin
      C := FOrder[Fmt[Pg] div 65536].Para.PNCodes[Fmt[Pg] mod 65536];
      Cur.Position := C.Position;
      Cur.Style := C.Style;
    end;
    if Restart[Pg] > 0 then
      Cur.Number := Restart[Pg]
    else
      Inc(Cur.Number);
    FPageNums[Pg].Number := Cur.Number;
    FPageNums[Pg].Position := Cur.Position;
    FPageNums[Pg].Style := Cur.Style;
    FPageNums[Pg].Suppressed := spPageNumber in FPages[Pg].Supp;
  end;

  { Pleading paper, from the page a code takes effect on (as page numbering
    codes do) until another. }
  FPleads := nil;
  SetLength(FPleads, FPageCount);
  Plead := nil;
  SetLength(Plead, FPageCount);
  for Pg := 0 to FPageCount - 1 do
    Plead[Pg] := -1;
  for I := 0 to High(FOrder) do
  begin
    Para := FOrder[I].Para;
    for J := 0 to High(Para.PleadCodes) do
    begin
      L := Para.PleadCodes[J].Line;
      if (L < 0) or (L > High(Para.Lines)) then
        Continue;
      Eff := EffectivePage(I, L);
      if Eff >= 0 then
        Plead[Eff] := I * 65536 + J;
    end;
  end;
  CurPlead := Default(TPleadInfo);
  for Pg := 0 to FPageCount - 1 do
  begin
    if Plead[Pg] >= 0 then
      with FOrder[Plead[Pg] div 65536].Para.PleadCodes[Plead[Pg] mod 65536] do
      begin
        CurPlead.Lines := Lines;
        CurPlead.Spacing := Spacing;
      end;
    FPleads[Pg] := CurPlead;
  end;
end;

{ ---- line layout of one paragraph ---- }

procedure TDocumentLayout.BuildParagraph(P: TParagraph; var AState: TFormattingState;
  out Lay: TLayoutParagraph);
var
  SuppC: THFCode;
  Pieces: array of TPiece;
  Segs: TSegArray;
  CPs, AllCPs: TCardinalDynArray;
  Levels: TByteDynArray;
  EI, I, Col, Start, N, K, J: Integer;
  E: TInlineElement;
  RTL, SawText, PendingBreak, PendingCol: Boolean;
  Asc, Desc: Double;
  Fmt: TFormattingState;          { paragraph formatting: start state plus the codes inside }
  U, W, LeftInd, RightInd, FirstInd, DefaultTab, LineMult: Double;
  FixedH: Double;                 { a [Line Height] code's height in layout units; 0: automatic }
  Tabs: TTabSet;
  Align: TParagraphAlign;
  PageTextH: Double;
  PendingNote: TObject;
  PlaceAt: Integer;                 { the next placement code to pass in numbering }
  PendingPageNum: Boolean;
  Marker: UnicodeString;
  MarkerX, MarkerW: Double;
  MarkerFont: TFontSpec;
  StartProt, Prot, Any: Boolean;
  ProtCols: TIntegerDynArray;
  ProtOn: array of Boolean;
  TblColNow: Integer;
  CellLines: TCellSides;
  OwnLines: Boolean;
  StartCarried: Boolean;
  HasRule: Boolean;
  RuleOpt: THorzLineOptions;
  Natural, RuleT, Band, Above, Below, Span, Len, X0, X1: Double;

  { The top of line ALine, from the paragraph's first line (a line not
    built yet starts below those that are). }
  function LineTop(ALine: Integer): Double;
  var
    Q: Integer;
  begin
    Result := 0;
    for Q := 0 to Min(ALine, Length(Lay.Lines)) - 1 do
      Result := Result + Lay.Lines[Q].Height;
  end;

  function LeftEdgeFor(ALine: Integer): Double;
  begin
    Result := LeftInd;
    if (ALine = 0) and not RTL then
      Result := Result + FirstInd;
    { Beside a floating picture on the left. }
    if (FFloat.L.Width > 0) and (LineTop(ALine) < FFloat.L.Bottom - 0.001) then
      Result := Max(Result, FFloat.L.Width);
  end;

  function RightEdgeFor(ALine: Integer): Double;
  begin
    Result := W - RightInd;
    if (ALine = 0) and RTL then
      Result := Result - FirstInd;
    if (FFloat.R.Width > 0) and (LineTop(ALine) < FFloat.R.Bottom - 0.001) then
      Result := Min(Result, W - FFloat.R.Width);
  end;

  { A floating picture: sized against the column, stacked below one already
    on its side, and the room it takes from the lines beside it. }
  procedure AddFloat(const APiece: TPiece);
  var
    B: TFloatBox;
    Aspect, Gap: Double;
    Side: ^TFloatSide;
  begin
    Aspect := APiece.Image.PixelHeight / APiece.Image.PixelWidth;
    if APiece.ImageWidth <= 0 then
      B.W := W * FloatFitShare
    else
      B.W := APiece.ImageWidth * U;
    if B.W > W * FloatMaxShare then
      B.W := W * FloatMaxShare;
    B.H := B.W * Aspect;
    if (PageTextH > 0) and (B.H > PageTextH) then
    begin
      B.H := PageTextH;
      B.W := B.H / Aspect;
    end;
    B.Image := APiece.Image;
    B.Right := APiece.ImagePlace.HPos = ihRight;
    FFloat.Setup := Lay.Setup;
    FFloat.Cols := Lay.Columns;
    if B.Right then
      Side := @FFloat.R
    else
      Side := @FFloat.L;
    Gap := FloatGapPt * U;
    B.Top := Side^.Bottom;
    Side^.Bottom := B.Top + B.H + Gap;
    Side^.Width := Max(Side^.Width, B.W + Gap);
    SetLength(Lay.Floats, Length(Lay.Floats) + 1);
    Lay.Floats[High(Lay.Floats)] := B;
  end;

  function AvailFor(ALine: Integer): Double;
  begin
    Result := RightEdgeFor(ALine) - LeftEdgeFor(ALine);
    if Result < 1 then
      Result := 1;
  end;

  { Distance from the start edge of the text area (left, or right for a
    right-to-left paragraph) to where the line's text begins. }
  function StartOffsetFor(ALine: Integer): Double;
  begin
    if RTL then
      Result := W - RightEdgeFor(ALine)
    else
      Result := LeftEdgeFor(ALine);
  end;

  { The tab stop that a tab at distance AX from the start edge goes to: the
    next explicit stop, then stops every RepeatEvery after the last explicit
    one, then the default grid.  Positions are in layout units. }
  function NextTab(AX: Double): TTabStop;
  var
    T: Integer;
    Last, Step, Stop: Double;
  begin
    Result.Kind := tkLeft;
    Result.Leader := False;
    Last := 0;
    for T := 0 to High(Tabs.Stops) do
    begin
      Last := Tabs.Stops[T].Pos;
      if Last > AX + 0.01 then
        Exit(Tabs.Stops[T]);
    end;
    if Tabs.RepeatEvery > 0 then
      Step := Tabs.RepeatEvery
    else
    begin
      Step := DefaultTab;
      Last := 0;
    end;
    Stop := Last + (Trunc(Max(AX - Last, 0) / Step) + 1) * Step;
    if Stop <= AX + 0.01 then
      Stop := Stop + Step;
    Result.Pos := Stop;
  end;

  { For every tab: the width of the text that follows it up to the next tab
    (or hard break), and up to its first decimal point, which is what centre,
    right and decimal tabs align. }
  procedure MeasureTabLookahead;
  var
    I, J, Dot: Integer;
    Sum, Dec: Double;
    Found: Boolean;
    CP: TCardinalDynArray;
  begin
    for I := 0 to High(Segs) do
    begin
      if not Segs[I].IsTab then
        Continue;
      Sum := 0;
      Dec := 0;
      Found := False;
      J := I + 1;
      while (J <= High(Segs)) and not Segs[J].IsTab and not Segs[J].BreakBefore do
      begin
        if not Found then
        begin
          CP := ToCodePoints(Segs[J].Text);
          Dot := 0;
          while (Dot <= High(CP)) and (CP[Dot] <> Ord('.')) do
            Inc(Dot);
          if Dot <= High(CP) then
          begin
            Found := True;
            Dec := Sum + Measure(Segs[J].Font, CodePointsToString(CP, 0, Dot));
          end;
        end;
        Sum := Sum + Segs[J].Width;
        Inc(J);
      end;
      if (J - 1 > I) then
        Sum := Sum - Segs[J - 1].TrailWidth;
      if not Found then
        Dec := Sum;
      Segs[I].TabFollow := Sum;
      Segs[I].TabDecimal := Dec;
    end;
  end;

  { Size of a picture: fit to the text width unless a width was given, in
    proportion, and never taller than a page. }
  procedure ObjectSize(const APiece: TPiece; var S: TSegment);
  var
    Avail, Wd, Ht, Aspect, MaxH: Double;
  begin
    S.Width := 0;
    S.ObjHeight := 0;
    S.PageImage := nil;
    if (APiece.Image = nil) or (APiece.Image.PixelWidth < 1) or (APiece.Image.PixelHeight < 1) then
      Exit;
    if APiece.ImagePlace.Anchor = iaPage then
    begin
      S.PageImage := APiece.Image;
      S.PagePlace := APiece.ImagePlace;
      S.PageWidth := APiece.ImageWidth * U;
      Exit;
    end;
    { A float takes no room in the line (in a table cell it is in line). }
    if (APiece.ImagePlace.Anchor = iaFloat) and not Lay.InTable then
    begin
      AddFloat(APiece);
      Exit;
    end;
    S.Image := APiece.Image;
    Avail := W - LeftInd - RightInd;
    if Avail < 1 then
      Avail := 1;
    Aspect := APiece.Image.PixelHeight / APiece.Image.PixelWidth;
    if APiece.ImageWidth <= 0 then
      Wd := Avail
    else
      Wd := APiece.ImageWidth * U;
    if Wd > Avail then
      Wd := Avail;
    Ht := Wd * Aspect;
    MaxH := PageTextH / Max(LineMult, 1.0);
    if (PageTextH > 0) and (Ht > MaxH) then
    begin
      Ht := MaxH;
      Wd := Ht / Aspect;
    end;
    S.Width := Wd;
    S.ObjHeight := Ht;
  end;

  { A header or footer code: its content's height at the text width. }
  procedure AddHFCode(H: THeaderFooterElement; ACol: Integer);
  var
    C: THFCode;
    L: TDocumentLayout;
    LOwner: specialize TOwned<TDocumentLayout>;
  begin
    C := Default(THFCode);
    C.Line := 0;
    C.Col := ACol;
    C.Which := H.Which;
    C.Element := H;
    C.Slot.ID := H.ID;
    C.Slot.Occ := H.Occurrence;
    C.Slot.Height := 0;
    if H.Occurrence = hoDiscontinue then
      C.Slot.ID := 0
    else
    begin
      L := LOwner.Own(ContentLayout(H.Content, W, '1'));
      C.Slot.Height := Max(0, L.TotalHeight - FParaGap);
    end;
    SetLength(Lay.HFCodes, Length(Lay.HFCodes) + 1);
    Lay.HFCodes[High(Lay.HFCodes)] := C;
  end;

  { Placement codes up to a column take effect on the endnote numbers: one
    that restarts them sets the count back. }
  procedure PassPlaces(ACol: Integer);
  begin
    while (PlaceAt <= High(Lay.EndPlaces)) and (Lay.EndPlaces[PlaceAt].Col <= ACol) do
    begin
      if Lay.EndPlaces[PlaceAt].Restart then
        FEndNo := 0;
      Inc(PlaceAt);
    end;
  end;

  procedure AddNote(N: TFootnoteElement; ANumber, ACol: Integer);
  var
    NL: TNoteLayout;
  begin
    NL.Number := ANumber;
    NL.Col := ACol;
    NL.Line := 0;
    NL.Body := ContentLayout(N.Content, W - NoteIndentPt * U, '');
    NL.Height := Max(0, NL.Body.TotalHeight - FParaGap);
    if N.Endnote then
    begin
      SetLength(Lay.EndNotes, Length(Lay.EndNotes) + 1);
      Lay.EndNotes[High(Lay.EndNotes)] := NL;
    end
    else
    begin
      SetLength(Lay.Notes, Length(Lay.Notes) + 1);
      Lay.Notes[High(Lay.Notes)] := NL;
    end;
  end;

  { The line holding the character at a column (a code before that
    character goes with it). }
  function LineOfCol(ACol: Integer): Integer;
  var
    L: Integer;
  begin
    for L := 0 to High(Lay.Lines) do
      if ACol < Lay.Lines[L].EndCol then
        Exit(L);
    Result := High(Lay.Lines);
    if Result < 0 then
      Result := 0;
  end;

  procedure AddSegment(const APiece: TPiece; const ACPs: TCardinalDynArray;
    AFrom, ACount: Integer);
  var
    S: TSegment;
    T: Integer;
    A0, D0: Double;
  begin
    S.Element := APiece.Element;
    S.StartCol := APiece.StartCol + AFrom;
    S.Len := ACount;
    S.Level := Levels[S.StartCol];
    S.Text := CodePointsToString(ACPs, AFrom, ACount);
    S.Font := APiece.Font;
    S.IsTab := (ACount = 1) and IsTabCP(ACPs[AFrom]);
    S.IsObject := (ACount = 1) and (ACPs[AFrom] = ObjectCharacter);
    S.Image := nil;
    S.PageImage := nil;
    S.ObjHeight := 0;
    S.TrailSpaces := 0;
    S.TrailWidth := 0;
    S.EndsWithSpace := False;
    S.HyphenBreak := False;
    S.SoftHyphenW := 0;
    S.Mark := '';
    S.MarkFont := APiece.Font;
    S.MarkRaise := 0;
    if S.IsObject and (AFrom = 0) and ((APiece.Note <> nil) or APiece.PageNum) then
    begin
      { A footnote's number, raised and smaller, or the page number. }
      if APiece.Note <> nil then
      begin
        if TFootnoteElement(APiece.Note).Endnote then
        begin
          PassPlaces(S.StartCol);
          Inc(FEndNo);
          S.Mark := FormatPageNumber(FEndNo, FDoc.EndnoteStyle);
          AddNote(TFootnoteElement(APiece.Note), FEndNo, S.StartCol);
        end
        else
        begin
          Inc(FNoteNo);
          S.Mark := FormatPageNumber(FNoteNo, FDoc.FootnoteStyle);
          AddNote(TFootnoteElement(APiece.Note), FNoteNo, S.StartCol);
        end;
        S.MarkFont.Size := Max(1, APiece.Font.Size * 0.6);
        FMeasurer.FontMetrics(APiece.Font, A0, D0);
        S.MarkRaise := A0 * 0.4;
      end
      else if FPageNumberText <> '' then
        S.Mark := FPageNumberText
      else
        S.Mark := '#';
      S.Width := Measure(S.MarkFont, S.Mark);
      S.EndsWithSpace := False;
    end
    else if S.IsObject then
    begin
      ObjectSize(APiece, S);
      S.EndsWithSpace := True;
    end
    else if S.IsTab then
    begin
      S.Width := 0;            { resolved when the line is known }
      S.EndsWithSpace := True;
    end
    else
    begin
      S.Width := Measure(S.Font, S.Text);
      S.EndsWithSpace := IsSpaceCP(ACPs[AFrom + ACount - 1]);
      S.HyphenBreak := HyphenBreakAfter(ACPs, AFrom + ACount - 1);
      if ACPs[AFrom + ACount - 1] = SoftHyphenChar then
        S.SoftHyphenW := Measure(S.Font, '-');
      T := AFrom + ACount - 1;
      while (T >= AFrom) and IsSpaceCP(ACPs[T]) do
      begin
        Inc(S.TrailSpaces);
        Dec(T);
      end;
      if S.TrailSpaces > 0 then
        S.TrailWidth := Measure(S.Font, CodePointsToString(ACPs, T + 1, S.TrailSpaces));
    end;
    S.BreakBefore := APiece.BreakBefore and (AFrom = 0);
    S.BreakCol := APiece.BreakCol;
    SetLength(Segs, Length(Segs) + 1);
    Segs[High(Segs)] := S;
  end;

  { Splits a segment into pieces no wider than AWide, by characters. }
  procedure SplitWide(const S: TSegment; AWide: Double; var AOut: TSegArray);
  var
    CP: TCardinalDynArray;
    A, B: Integer;
    Wd, CW: Double;
    Sub: TSegment;
  begin
    if S.IsTab or S.IsObject then
    begin
      SetLength(AOut, Length(AOut) + 1);
      AOut[High(AOut)] := S;
      Exit;
    end;
    CP := ToCodePoints(S.Text);
    A := 0;
    Wd := 0;
    for B := 0 to High(CP) do
    begin
      CW := Measure(S.Font, CodePointsToString(CP, B, 1));
      if (Wd + CW > AWide) and (B > A) then
      begin
        Sub := S;
        Sub.Len := B - A;
        Sub.StartCol := S.StartCol + A;
        Sub.Text := CodePointsToString(CP, A, B - A);
        Sub.Width := Measure(S.Font, Sub.Text);
        Sub.EndsWithSpace := False;
        Sub.HyphenBreak := False;      { only the last piece keeps the segment's end }
        Sub.SoftHyphenW := 0;
        Sub.TrailSpaces := 0;
        Sub.TrailWidth := 0;
        Sub.BreakBefore := S.BreakBefore and (A = 0);
        SetLength(AOut, Length(AOut) + 1);
        AOut[High(AOut)] := Sub;
        A := B;
        Wd := 0;
      end;
      Wd := Wd + CW;
    end;
    Sub := S;
    Sub.Len := Length(CP) - A;
    Sub.StartCol := S.StartCol + A;
    Sub.Text := CodePointsToString(CP, A, Length(CP) - A);
    Sub.Width := Measure(S.Font, Sub.Text);
    Sub.BreakBefore := S.BreakBefore and (A = 0);
    SetLength(AOut, Length(AOut) + 1);
    AOut[High(AOut)] := Sub;
  end;

  procedure FinishLine(const ASegs: TSegArray; ACount: Integer; ABreakBefore, ALast: Boolean);
  var
    Work: TSegArray;
    LineLevels: TByteDynArray;
    Order: TIntegerDynArray;
    L: TLayoutLine;
    F: TLayoutFragment;
    X, LineAsc, LineDesc, A2, D2, Total, Hang, Vis, Extra, Natural, LE, RE, Av: Double;
    Q, Gaps, LineIdx: Integer;
    Seg: TSegment;
    EffAlign: TParagraphAlign;
    LastOdd: Boolean;
  begin
    LineIdx := Length(Lay.Lines);
    Work := Copy(ASegs, 0, ACount);
    { A line that ends at a soft hyphen shows a hyphen there (in place of the
      soft hyphen, so that columns stay as they are). }
    if not ALast and (Work[ACount - 1].SoftHyphenW > 0) then
    begin
      Work[ACount - 1].Text := Copy(Work[ACount - 1].Text, 1, Length(Work[ACount - 1].Text) - 1) + '-';
      Work[ACount - 1].Width := Work[ACount - 1].Width + Work[ACount - 1].SoftHyphenW;
    end;
    LE := LeftEdgeFor(LineIdx);
    RE := RightEdgeFor(LineIdx);
    Av := AvailFor(LineIdx);
    Total := 0;
    for Q := 0 to ACount - 1 do
      Total := Total + Work[Q].Width;
    Hang := Work[ACount - 1].TrailWidth;
    LastOdd := Odd(Work[ACount - 1].Level);
    Vis := Total - Hang;

    { Effective alignment of this line. }
    EffAlign := Align;
    if EffAlign = paStart then
    begin
      if RTL then EffAlign := paRight else EffAlign := paLeft;
    end;
    if EffAlign = paJustify then
    begin
      Gaps := 0;
      for Q := 0 to ACount - 2 do
        if Work[Q].TrailSpaces > 0 then
          Inc(Gaps);
      Extra := Av - Vis;
      if ALast or (Gaps = 0) or (Extra <= 0) then
      begin
        if RTL then EffAlign := paRight else EffAlign := paLeft;
      end
      else
      begin
        for Q := 0 to ACount - 2 do
          if Work[Q].TrailSpaces > 0 then
            Work[Q].Width := Work[Q].Width + Extra / Gaps;
        Total := Total + Extra;
      end;
    end;

    LineLevels := nil;
    SetLength(LineLevels, ACount);
    for Q := 0 to ACount - 1 do
      LineLevels[Q] := Work[Q].Level;
    Order := VisualOrder(LineLevels);
    L.Fragments := nil;
    SetLength(L.Fragments, ACount);
    X := 0;
    LineAsc := 0;
    LineDesc := 0;
    for Q := 0 to ACount - 1 do
    begin
      Seg := Work[Order[Q]];
      F.Element := Seg.Element;
      F.StartCol := Seg.StartCol;
      F.Len := Seg.Len;
      F.Level := Seg.Level;
      F.X := X;
      F.Width := Seg.Width;
      F.Text := Seg.Text;
      F.Font := Seg.Font;
      F.Leader := Seg.IsTab and Seg.TabLeader;
      F.Image := Seg.Image;
      F.ObjHeight := Seg.ObjHeight;
      F.PageImage := Seg.PageImage;
      F.PagePlace := Seg.PagePlace;
      F.PageWidth := Seg.PageWidth;
      F.Mark := Seg.Mark;
      F.MarkFont := Seg.MarkFont;
      F.MarkRaise := Seg.MarkRaise;
      F.RaiseBy := 0;
      L.Fragments[Q] := F;
      X := X + Seg.Width;
      FMeasurer.FontMetrics(Seg.Font, A2, D2);
      { Superscript text sits raised; the line makes room above for it. }
      if Seg.Font.Superscript and (Seg.Mark = '') and not Seg.IsObject then
      begin
        L.Fragments[Q].RaiseBy := A2 * SuperscriptRaise;
        A2 := A2 + L.Fragments[Q].RaiseBy;
        D2 := Max(0.0, D2 - L.Fragments[Q].RaiseBy);
      end;
      { A picture is as tall as it is; a note's or page number's mark is
        text in its font, so a line holding only one keeps a text height. }
      if Seg.IsObject and (Seg.PageImage = nil) and (Seg.Mark = '') then
      begin
        A2 := Seg.ObjHeight;
        D2 := 0;
      end;
      if A2 > LineAsc then LineAsc := A2;
      if D2 > LineDesc then LineDesc := D2;
    end;
    L.StartCol := Work[0].StartCol;
    L.EndCol := Work[ACount - 1].StartCol + Work[ACount - 1].Len;
    L.TrailingSpaces := Work[ACount - 1].TrailSpaces;
    Natural := LineAsc + LineDesc;
    { A fixed line height replaces the fonts' height; the baseline stays
      its descent above the bottom, so taller text reaches up into the
      line above, as in WordPerfect. }
    if FixedH > 0 then
      L.Height := FixedH * LineMult
    else
      L.Height := Natural * LineMult;
    L.Ascent := L.Height - LineDesc;
    L.Top := 0;
    L.Page := 0;
    L.PageY := 0;
    L.NoteH := 0;
    L.PageBreakBefore := ABreakBefore;
    L.ColBreakBefore := False;
    L.Tied := (((FFloat.L.Width > 0) and (LineTop(LineIdx) < FFloat.L.Bottom - 0.001)) or
      ((FFloat.R.Width > 0) and (LineTop(LineIdx) < FFloat.R.Bottom - 0.001))) and
      ((LineIdx > 0) or StartCarried);
    case EffAlign of
      paRight:
        if LastOdd then L.X := RE - Total else L.X := RE - Vis;
      paCenter:
        L.X := LE + (Av - Vis) / 2;
    else
      L.X := LE;
    end;
    if L.X < LE then
      L.X := LE;
    if (EffAlign = paRight) and RTL and (L.X + Total > RE + 0.001) then
      L.X := RE - Total;
    SetLength(Lay.Lines, Length(Lay.Lines) + 1);
    Lay.Lines[High(Lay.Lines)] := L;
  end;

  procedure BreakIntoLines;
  var
    Chain: TSegArray;
    LineSegs: TSegArray;
    LineCount: Integer;
    LineFull, Fit, Full: Double;
    C, Q, Z: Integer;
    Pending: TSegArray;
    CurBreak, CurCol: Boolean;

    procedure Flush(ALast: Boolean);
    begin
      if LineCount > 0 then
      begin
        FinishLine(LineSegs, LineCount, CurBreak, ALast);
        if CurBreak and CurCol then
        begin
          Lay.Lines[High(Lay.Lines)].PageBreakBefore := False;
          Lay.Lines[High(Lay.Lines)].ColBreakBefore := True;
        end;
        CurBreak := False;
      end;
      LineCount := 0;
      LineFull := 0;
    end;

    { Widths of a chain starting at distance AX0 from the start edge: tabs
      stretch to the next stop. }
    procedure ResolveChain(var ACh: TSegArray; AX0: Double);
    var
      R: Integer;
      X, Target: Double;
      Stop: TTabStop;
    begin
      X := AX0;
      for R := 0 to High(ACh) do
      begin
        if ACh[R].IsTab then
        begin
          Stop := NextTab(X);
          case Stop.Kind of
            tkCenter: Target := Stop.Pos - ACh[R].TabFollow / 2;
            tkRight: Target := Stop.Pos - ACh[R].TabFollow;
            tkDecimal: Target := Stop.Pos - ACh[R].TabDecimal;
          else
            Target := Stop.Pos;
          end;
          if Target < X then
            Target := X;
          ACh[R].Width := Target - X;
          ACh[R].TabLeader := Stop.Leader;
        end;
        X := X + ACh[R].Width;
      end;
      Full := X - AX0;
      { A chain that ends at a soft hyphen needs room for the hyphen, in case
        the line ends there. }
      Fit := Full - ACh[High(ACh)].TrailWidth + ACh[High(ACh)].SoftHyphenW;
    end;

    procedure PlaceChain(const ACh: TSegArray);
    var
      R, Idx: Integer;
      Work: TSegArray;
    begin
      Work := Copy(ACh, 0, Length(ACh));
      Idx := Length(Lay.Lines);
      ResolveChain(Work, StartOffsetFor(Idx) + LineFull);
      if (LineCount > 0) and (LineFull + Fit > AvailFor(Idx) + 0.001) then
      begin
        Flush(False);
        Idx := Length(Lay.Lines);
        ResolveChain(Work, StartOffsetFor(Idx));
      end;
      for R := 0 to High(Work) do
      begin
        if LineCount >= Length(LineSegs) then
          SetLength(LineSegs, LineCount + 8);
        LineSegs[LineCount] := Work[R];
        Inc(LineCount);
      end;
      LineFull := LineFull + Full;
    end;

  begin
    LineSegs := nil;
    LineCount := 0;
    LineFull := 0;
    CurBreak := False;
    CurCol := False;
    MeasureTabLookahead;
    C := 0;
    while C < Length(Segs) do
    begin
      { A chain is the segments up to and including one that ends with a
        space or is a tab; a hard break before a segment ends it too, even
        inside a word. }
      Q := C;
      while (Q < High(Segs)) and not (Segs[Q].EndsWithSpace or Segs[Q].HyphenBreak) and
        not Segs[Q + 1].BreakBefore do
        Inc(Q);
      Chain := nil;
      SetLength(Chain, Q - C + 1);
      for Z := C to Q do
        Chain[Z - C] := Segs[Z];
      if Chain[0].BreakBefore then
      begin
        Flush(True);              { a hard break ends the line: not stretched }
        CurBreak := True;
        CurCol := Chain[0].BreakCol;
        FFloat := Default(TFloatCarry);   { the pictures stay behind it }
      end;
      Full := 0;
      for Z := 0 to High(Chain) do
        Full := Full + Chain[Z].Width;
      if Full - Chain[High(Chain)].TrailWidth > AvailFor(Length(Lay.Lines) + Ord(LineCount > 0)) + 0.001 then
      begin
        { Wider than a whole line: split by characters. }
        Pending := nil;
        for Z := 0 to High(Chain) do
          SplitWide(Chain[Z], AvailFor(Length(Lay.Lines) + Ord(LineCount > 0)), Pending);
        for Z := 0 to High(Pending) do
        begin
          Chain := nil;
          SetLength(Chain, 1);
          Chain[0] := Pending[Z];
          PlaceChain(Chain);
        end;
      end
      else
        PlaceChain(Chain);
      C := Q + 1;
    end;
    Flush(True);
  end;

begin
  Pieces := nil;
  Segs := nil;
  Lay.Lines := nil;
  Lay.Top := 0;
  Lay.Height := 0;
  Lay.FirstPage := 0;
  Lay.LastPage := 0;
  Lay.PageBreakAfter := False;
  Lay.ColBreakAfter := False;
  Lay.Notes := nil;
  Lay.EndNotes := nil;
  Lay.EndPlaces := nil;
  Lay.Floats := nil;
  PlaceAt := 0;
  Lay.HFCodes := nil;
  Lay.PNCodes := nil;
  Lay.PleadCodes := nil;
  Col := 0;
  SawText := False;
  HasRule := False;
  PendingBreak := False;
  PendingCol := False;
  PendingNote := nil;
  PendingPageNum := False;
  RTL := False;
  U := FUnitsPerPoint;

  { 0. Paragraph formatting: the state the paragraph starts in, with the
       paragraph-level codes anywhere inside it applied. }
  Fmt := AState;
  TblColNow := AState.TblCol;
  Lay.InTable := False;
  Lay.TblCellStart := False;
  Lay.TblRowStart := False;
  Lay.TblNew := False;
  Lay.TblCol := 0;
  Lay.TblSpan := 1;
  Lay.TblRow := 0;
  Lay.Table := NoTable;
  Lay.CellX := 0;
  Lay.CellW := 0;
  Lay.CellPad := 0;
  Lay.CellSides := [];
  CellLines := [];
  OwnLines := False;
  for EI := 0 to P.Count - 1 do
    if IsParagraphCode(P[EI].Kind) then
      ApplyElement(Fmt, P[EI])
    else if IsTableCode(P[EI].Kind) then
    begin
      { Where the cell and row begin follows the codes in order. }
      case P[EI].Kind of
        ikTableDef:
          begin
            Lay.TblNew := True;
            Lay.TblRowStart := True;
          end;
        ikTableRow:
          Lay.TblRowStart := InTable(Fmt.Table);
        ikTableCell:
          begin
            if InTable(Fmt.Table) and (TblColNow >= 0) and
              (TblColNow + Fmt.TblSpan >= Length(Fmt.Table.Widths)) then
              Lay.TblRowStart := True;
            OwnLines := TTableCellElement(P[EI]).OwnLines;
            CellLines := TTableCellElement(P[EI]).Lines;
          end;
        ikTableOff:
          begin
            Lay.TblNew := False;
            Lay.TblRowStart := False;
            OwnLines := False;
          end;
      else
        ;
      end;
      ApplyElement(Fmt, P[EI]);
      TblColNow := Fmt.TblCol;
      Lay.TblCellStart := InTable(Fmt.Table);
    end;
  Lay.Setup := Fmt.PageSetup;
  if FUsePageSetup then
    W := GeometryFor(Fmt.PageSetup).TextWidth
  else
    W := FWidth;
  { Columns: every line is as wide as one column. }
  Lay.Columns := Fmt.Columns;
  if Lay.Columns.Count > 1 then
    W := Max(1.0, (W - (Lay.Columns.Count - 1) * Lay.Columns.Gap * FUnitsPerPoint) /
      Lay.Columns.Count);
  Lay.ColW := W;
  { A table cell: the lines are as wide as the cell, less its padding. }
  if InTable(Fmt.Table) then
  begin
    Lay.InTable := True;
    Lay.Table := Fmt.Table;
    Lay.TblCol := Max(Fmt.TblCol, 0);
    Lay.TblSpan := Max(1, Min(Fmt.TblSpan, Length(Fmt.Table.Widths) - Lay.TblCol));
    for I := 0 to Lay.TblCol - 1 do
      Lay.CellX := Lay.CellX + Fmt.Table.Widths[I] * U;
    for I := Lay.TblCol to Lay.TblCol + Lay.TblSpan - 1 do
      Lay.CellW := Lay.CellW + Fmt.Table.Widths[I] * U;
    Lay.CellPad := CellPadPt * U;
    if OwnLines then
      Lay.CellSides := CellLines
    else
      Lay.CellSides := Fmt.Table.Lines;
    W := Max(1.0, Lay.CellW - 2 * Lay.CellPad);
  end
  else
  begin
    Lay.TblCellStart := False;
    Lay.TblRowStart := False;
  end;
  if FUsePageSetup then
    PageTextH := GeometryFor(Fmt.PageSetup).TextHeight
  else
    PageTextH := 0;
  LeftInd := Fmt.LeftIndent * U;
  RightInd := Fmt.RightIndent * U;
  FirstInd := Fmt.FirstLineIndent * U;
  Lay.SpaceBefore := Fmt.SpaceBefore * U;
  Lay.SpaceAfter := Fmt.SpaceAfter * U;
  { Floating pictures do not reach into tables (a table starts below them);
    otherwise their room counts from this paragraph's first line. }
  if Lay.InTable then
    FFloat := Default(TFloatCarry)
  else
    LowerFloats(FFloat, Lay.SpaceBefore);
  { Other paper or columns start a new page or column block: the pictures'
    room does not go on there. }
  if FloatCarryActive(FFloat) and (not PageSetupEquals(FFloat.Setup, Lay.Setup) or
    not ColumnDefEquals(FFloat.Cols, Lay.Columns)) then
    FFloat := Default(TFloatCarry);
  StartCarried := FloatCarryActive(FFloat);
  LineMult := Fmt.LineSpacing;
  if LineMult < 0.1 then
    LineMult := 1.0;
  FixedH := Max(0, Fmt.LineHeight) * U;
  Align := Fmt.Alignment;
  DefaultTab := FDoc.Defaults.DefaultTabInterval * U;
  if DefaultTab < 1 then
    DefaultTab := 1;
  Tabs := CopyTabSet(Fmt.TabStops);
  for I := 0 to High(Tabs.Stops) do
    Tabs.Stops[I].Pos := Tabs.Stops[I].Pos * U;
  Tabs.RepeatEvery := Tabs.RepeatEvery * U;

  { 1. Walk the elements: effective font per text piece. }
  StartProt := AState.BlockProtect;
  ProtCols := nil;
  ProtOn := nil;
  for EI := 0 to P.Count - 1 do
  begin
    E := P[EI];
    if E.Kind = ikText then
    begin
      if not SawText then
      begin
        RTL := AState.Direction = tdRTL;
        SawText := True;
      end;
      SetLength(Pieces, Length(Pieces) + 1);
      Pieces[High(Pieces)].Element := EI;
      Pieces[High(Pieces)].StartCol := Col;
      Pieces[High(Pieces)].Text := TTextElement(E).Text;
      Pieces[High(Pieces)].Font := FontFor(AState);
      Pieces[High(Pieces)].BreakBefore := PendingBreak;
      Pieces[High(Pieces)].BreakCol := PendingCol;
      Pieces[High(Pieces)].Image := AState.Image;
      Pieces[High(Pieces)].ImageWidth := AState.ImageWidth;
      Pieces[High(Pieces)].ImagePlace := AState.ImagePlace;
      Pieces[High(Pieces)].Note := PendingNote;
      Pieces[High(Pieces)].PageNum := PendingPageNum;
      PendingNote := nil;
      PendingPageNum := False;
      PendingBreak := False;
      PendingCol := False;
      Inc(Col, CodePointLength(TTextElement(E).Text));
    end
    else if E.Kind = ikPageBreak then
    begin
      PendingBreak := True;      { a page break wins over a column break }
      PendingCol := False;
    end
    else if E.Kind = ikColumnBreak then
    begin
      if not PendingBreak then
        PendingCol := True;
      PendingBreak := True;
    end
    else if E.Kind = ikHorzLine then
    begin
      HasRule := True;                 { the last one's options count }
      RuleOpt := THorzLineElement(E).Options;
    end
    else if E.Kind = ikFootnote then
    begin
      PendingNote := E;
      PendingPageNum := False;
    end
    else if E.Kind = ikPageNumber then
    begin
      PendingPageNum := True;
      PendingNote := nil;
    end
    else if E.Kind = ikHeaderFooter then
      AddHFCode(THeaderFooterElement(E), Col)
    else if E.Kind = ikEndnotePlace then
    begin
      SetLength(Lay.EndPlaces, Length(Lay.EndPlaces) + 1);
      Lay.EndPlaces[High(Lay.EndPlaces)].Col := Col;
      Lay.EndPlaces[High(Lay.EndPlaces)].Restart := TEndnotePlaceElement(E).Restart;
    end
    else if E.Kind = ikPleading then
    begin
      SetLength(Lay.PleadCodes, Length(Lay.PleadCodes) + 1);
      K := High(Lay.PleadCodes);
      Lay.PleadCodes[K].Col := Col;
      Lay.PleadCodes[K].Line := 0;
      Lay.PleadCodes[K].Lines := TPleadingElement(E).Lines;
      Lay.PleadCodes[K].Spacing := TPleadingElement(E).Spacing;
    end
    else if E.Kind = ikPageNumbering then
    begin
      SetLength(Lay.PNCodes, Length(Lay.PNCodes) + 1);
      K := High(Lay.PNCodes);
      Lay.PNCodes[K].Col := Col;
      Lay.PNCodes[K].Line := 0;
      Lay.PNCodes[K].Action := TPageNumberingElement(E).Action;
      Lay.PNCodes[K].Position := TPageNumberingElement(E).Position;
      Lay.PNCodes[K].Style := TPageNumberingElement(E).Style;
      Lay.PNCodes[K].Number := TPageNumberingElement(E).Number;
      { A suppress code is applied where pages are made: a header it hides
        gives its room to the text. }
      if TPageNumberingElement(E).Action = pnaSuppress then
      begin
        SuppC := Default(THFCode);
        SuppC.Col := Col;
        SuppC.Element := E;
        SuppC.IsSupp := True;
        SuppC.Supp := TPageNumberingElement(E).Suppress;
        SetLength(Lay.HFCodes, Length(Lay.HFCodes) + 1);
        Lay.HFCodes[High(Lay.HFCodes)] := SuppC;
      end;
    end
    else
    begin
      ApplyElement(AState, E);
      if (E.Kind = ikToggle) and (TToggleElement(E).Toggle = tgBlockProtect) then
      begin
        SetLength(ProtCols, Length(ProtCols) + 1);
        SetLength(ProtOn, Length(ProtOn) + 1);
        ProtCols[High(ProtCols)] := Col;
        ProtOn[High(ProtOn)] := TToggleElement(E).IsOn;
      end;
    end;
  end;
  if not SawText then
    RTL := AState.Direction = tdRTL;

  { 1b. A list item: its marker, and the text moved in by its level.  Body
       text in a list is moved in the same way and has no marker. }
  Marker := NextListMarker(FListNo, Fmt.ListStyle, Fmt.ListScheme, Fmt.ListLevel,
    ParagraphListStart(P));
  MarkerX := 0;
  if Fmt.ListStyle = lsBody then
  begin
    if RTL then
      RightInd := RightInd + ListTextIndent(Fmt.ListLevel) * U
    else
      LeftInd := LeftInd + ListTextIndent(Fmt.ListLevel) * U;
  end
  else if Marker <> '' then
  begin
    MarkerFont := FontFor(Fmt);
    MarkerFont.Underline := False;
    if MarkerFont.Superscript then
    begin
      { A bullet or number is never raised, even if the item starts so. }
      MarkerFont.Superscript := False;
      MarkerFont.Size := MarkerFont.Size / SuperscriptScale;
    end;
    MarkerW := Measure(MarkerFont, Marker);
    if RTL then
    begin
      MarkerX := W - RightInd - ListMarkerIndent(Fmt.ListLevel, Fmt.ListScheme) * U - MarkerW;
      RightInd := RightInd + ListTextIndent(Fmt.ListLevel) * U;
      FirstInd := Max(0, (W - RightInd) - (MarkerX - ListMarkerGap * U));
    end
    else
    begin
      MarkerX := LeftInd + ListMarkerIndent(Fmt.ListLevel, Fmt.ListScheme) * U;
      LeftInd := LeftInd + ListTextIndent(Fmt.ListLevel) * U;
      FirstInd := Max(0, MarkerX + MarkerW + ListMarkerGap * U - LeftInd);
    end;
  end;

  { A page break after the last text ends the paragraph on its page.  In a
    table cell page and column breaks do nothing. }
  if Lay.InTable then
    PendingBreak := False;
  Lay.PageBreakAfter := PendingBreak and not PendingCol;
  Lay.ColBreakAfter := PendingBreak and PendingCol;
  Lay.RTL := RTL;
  Lay.Cols := Col;

  { 2. Bidi levels over the whole paragraph. }
  AllCPs := nil;
  for I := 0 to High(Pieces) do
  begin
    CPs := ToCodePoints(Pieces[I].Text);
    N := Length(AllCPs);
    SetLength(AllCPs, N + Length(CPs));
    for K := 0 to High(CPs) do
      AllCPs[N + K] := CPs[K];
  end;
  Levels := ResolveLevels(AllCPs, RTL);
  Lay.Levels := Levels;

  { 3. Segments: split at level changes, after runs of spaces, and around tabs. }
  for I := 0 to High(Pieces) do
  begin
    CPs := ToCodePoints(Pieces[I].Text);
    Start := 0;
    J := 0;
    while J < Length(CPs) do
    begin
      Inc(J);
      if (J >= Length(CPs)) or
        (Levels[Pieces[I].StartCol + J] <> Levels[Pieces[I].StartCol + J - 1]) or
        (IsSpaceCP(CPs[J - 1]) and not IsSpaceCP(CPs[J])) or
        HyphenBreakAfter(CPs, J - 1) or
        IsTabCP(CPs[J]) or IsTabCP(CPs[J - 1]) or
        (CPs[J] = ObjectCharacter) or (CPs[J - 1] = ObjectCharacter) then
      begin
        AddSegment(Pieces[I], CPs, Start, J - Start);
        Start := J;
      end;
    end;
  end;

  PassPlaces(MaxInt);

  { 4. Lines. }
  if Length(Segs) > 0 then
    BreakIntoLines
  else
  begin
    { An empty paragraph still has one line, as tall as its current font. }
    FMeasurer.FontMetrics(FontFor(AState), Asc, Desc);
    SetLength(Lay.Lines, 1);
    Lay.Lines[0].Fragments := nil;
    Lay.Lines[0].StartCol := 0;
    Lay.Lines[0].EndCol := 0;
    Lay.Lines[0].TrailingSpaces := 0;
    if FixedH > 0 then
      Lay.Lines[0].Height := FixedH * LineMult
    else
      Lay.Lines[0].Height := (Asc + Desc) * LineMult;
    Lay.Lines[0].Ascent := Lay.Lines[0].Height - Desc;
    Lay.Lines[0].Page := 0;
    Lay.Lines[0].PageY := 0;
    Lay.Lines[0].NoteH := 0;
    Lay.Lines[0].PageBreakBefore := False;
    Lay.Lines[0].ColBreakBefore := False;
    Lay.Lines[0].Tied := StartCarried;
    case Align of
      paRight: Lay.Lines[0].X := RightEdgeFor(0);
      paCenter: Lay.Lines[0].X := (LeftEdgeFor(0) + RightEdgeFor(0)) / 2;
      paStart: if RTL then Lay.Lines[0].X := RightEdgeFor(0) else Lay.Lines[0].X := LeftEdgeFor(0);
    else
      Lay.Lines[0].X := LeftEdgeFor(0);
    end;
  end;

  for I := 0 to High(Lay.Lines) do
  begin
    if Lay.InTable then
    begin
      Lay.Lines[I].PageBreakBefore := False;
      Lay.Lines[I].ColBreakBefore := False;
    end;
    Lay.Lines[I].Marker := '';
    Lay.Lines[I].MarkerX := 0;
    Lay.Lines[I].Col := 0;
    Lay.Lines[I].ColX := 0;
    Lay.Lines[I].ColW := W;
    Lay.Lines[I].HasRule := False;
    Lay.Lines[I].RuleAbs := False;
    Lay.Lines[I].RuleY := 0;
    Lay.Lines[I].RuleX1 := 0;
    Lay.Lines[I].RuleX2 := 0;
    Lay.Lines[I].RuleW := 0;
    Lay.Lines[I].RuleStyle := lnSingle;
  end;
  { 4a. A horizontal line code: the line goes under the last line.  Across:
       between the paragraph's indents, or as long as set against one of
       them, in the middle, or from a place set from the page's left edge.
       Down: with automatic spacing it runs through the middle of an empty
       line, and under text the last line is made taller by half a line of
       its font (more for a thick line), with the line in the middle of
       that room; with spacing set the room is the space above, the line
       and the space below, under the text or in place of the empty line. }
  if HasRule then
  begin
    K := High(Lay.Lines);
    RuleT := RuleOpt.Thickness;
    if RuleT <= 0 then
      RuleT := StyleThickness(RuleOpt.Style);
    RuleT := RuleT * U;
    Lay.Lines[K].HasRule := True;
    Lay.Lines[K].RuleW := RuleT;
    Lay.Lines[K].RuleStyle := RuleOpt.Style;
    X0 := Fmt.LeftIndent * U;
    X1 := Max(X0, W - Fmt.RightIndent * U);
    Span := X1 - X0;
    Len := RuleOpt.Length * U;
    if (Len <= 0) or (Len > Span) then
      Len := Span;
    case RuleOpt.Align of
      laLeft:
        X1 := X0 + Len;
      laRight:
        X0 := X1 - Len;
      laCenter:
        begin
          X0 := X0 + (Span - Len) / 2;
          X1 := X0 + Len;
        end;
      laSet:
        begin
          { From the page's left edge: measured from the text area. }
          Lay.Lines[K].RuleAbs := True;
          X0 := RuleOpt.Position * U - GeometryFor(Fmt.PageSetup).MarginLeft;
          if RuleOpt.Length > 0 then
            X1 := X0 + RuleOpt.Length * U
          else
            X1 := Max(X0, GeometryFor(Fmt.PageSetup).TextWidth);
        end;
    else
      ;                                { full: the whole span }
    end;
    Lay.Lines[K].RuleX1 := X0;
    Lay.Lines[K].RuleX2 := X1;
    if (RuleOpt.SpaceAbove < 0) and (RuleOpt.SpaceBelow < 0) then
    begin
      if Length(Segs) = 0 then
        Lay.Lines[K].RuleY := Lay.Lines[K].Height / 2
      else
      begin
        Natural := Lay.Lines[K].Height / LineMult;
        Band := Max(Natural / 2, RuleT * 2);
        Lay.Lines[K].RuleY := Lay.Lines[K].Height + Band / 2;
        Lay.Lines[K].Height := Lay.Lines[K].Height + Band;
      end;
    end
    else
    begin
      Above := Max(0, RuleOpt.SpaceAbove) * U;
      Below := Max(0, RuleOpt.SpaceBelow) * U;
      Band := Above + RuleT + Below;
      if Length(Segs) = 0 then
      begin
        Lay.Lines[K].Height := Band;
        Lay.Lines[K].Ascent := Band;
        Lay.Lines[K].RuleY := Above + RuleT / 2;
      end
      else
      begin
        Lay.Lines[K].RuleY := Lay.Lines[K].Height + Above + RuleT / 2;
        Lay.Lines[K].Height := Lay.Lines[K].Height + Band;
      end;
    end;
  end;
  if Marker <> '' then
  begin
    Lay.Lines[0].Marker := Marker;
    Lay.Lines[0].MarkerX := MarkerX;
    Lay.Lines[0].MarkerFont := MarkerFont;
  end;

  { 4b. Block protect: a line is protected when protection is on where it
       starts or comes on inside it. }
  for I := 0 to High(Lay.Lines) do
  begin
    Prot := StartProt;
    Any := False;
    for K := 0 to High(ProtCols) do
      if ProtCols[K] <= Lay.Lines[I].StartCol then
        Prot := ProtOn[K]
      else if (ProtCols[K] < Lay.Lines[I].EndCol) and ProtOn[K] then
        Any := True;
    Lay.Lines[I].Protected := Prot or Any;
  end;

  { 5. Positions inside the paragraph. }
  for I := 0 to High(Lay.Lines) do
  begin
    Lay.Lines[I].Top := Lay.Height;
    Lay.Height := Lay.Height + Lay.Lines[I].Height;
  end;
  { The floats' room for the paragraphs after this one; a hard page or
    column break ends it (the pictures stay behind). }
  if Lay.PageBreakAfter or Lay.ColBreakAfter then
    FFloat := Default(TFloatCarry)
  else
    LowerFloats(FFloat, Lay.Height + Lay.SpaceAfter + FParaGap);

  { 6. The lines that header and footer codes and footnotes belong to. }
  for I := 0 to High(Lay.HFCodes) do
    Lay.HFCodes[I].Line := LineOfCol(Lay.HFCodes[I].Col);
  for I := 0 to High(Lay.PNCodes) do
    Lay.PNCodes[I].Line := LineOfCol(Lay.PNCodes[I].Col);
  for I := 0 to High(Lay.PleadCodes) do
    Lay.PleadCodes[I].Line := LineOfCol(Lay.PleadCodes[I].Col);
  for I := 0 to High(Lay.Notes) do
  begin
    K := LineOfCol(Lay.Notes[I].Col);
    Lay.Notes[I].Line := K;
    Lay.Lines[K].NoteH := Lay.Lines[K].NoteH + Lay.Notes[I].Height + NoteGap;
  end;
end;

function TDocumentLayout.CaretPoint(AParagraph, ACol: Integer; out ALine: Integer): Double;
var
  P: TLayoutParagraph;
  L: TLayoutLine;
  I: Integer;
  F: TLayoutFragment;
  W: Double;
begin
  P := FOrder[AParagraph].Para;
  ALine := LineIndexForColumn(P, ACol);
  L := P.Lines[ALine];
  if Length(L.Fragments) = 0 then
    Exit(L.X);
  { Prefer the trailing edge of the character before the column; at the
    start of a line use the leading edge of its first character. }
  if ACol > L.StartCol then
  begin
    for I := 0 to High(L.Fragments) do
    begin
      F := L.Fragments[I];
      if (ACol > F.StartCol) and (ACol <= F.StartCol + F.Len) then
      begin
        W := PrefixWidth(F, ACol - F.StartCol);
        if Odd(F.Level) then
          Exit(L.X + F.X + F.Width - W)
        else
          Exit(L.X + F.X + W);
      end;
    end;
  end;
  for I := 0 to High(L.Fragments) do
  begin
    F := L.Fragments[I];
    if F.StartCol = ACol then
    begin
      if Odd(F.Level) then
        Exit(L.X + F.X + F.Width)
      else
        Exit(L.X + F.X);
    end;
  end;
  F := L.Fragments[High(L.Fragments)];
  Result := L.X + F.X + F.Width;
end;

function TDocumentLayout.ColumnAt(AParagraph, ALine: Integer; AX: Double): Integer;
var
  P: TLayoutParagraph;
  L: TLayoutLine;
  F: TLayoutFragment;
  I, K, Best: Integer;
  BX, D, BestD, RelX: Double;
begin
  P := FOrder[AParagraph].Para;
  if ALine < 0 then ALine := 0;
  if ALine > High(P.Lines) then ALine := High(P.Lines);
  L := P.Lines[ALine];
  if Length(L.Fragments) = 0 then
    Exit(L.StartCol);
  RelX := AX - L.X;
  F := L.Fragments[0];
  if RelX <= F.X then
  begin
    if Odd(F.Level) then Result := F.StartCol + F.Len else Result := F.StartCol;
  end
  else
  begin
    F := L.Fragments[High(L.Fragments)];
    if RelX >= F.X + F.Width then
    begin
      if Odd(F.Level) then Result := F.StartCol else Result := F.StartCol + F.Len;
    end
    else
    begin
      Result := L.StartCol;
      for I := 0 to High(L.Fragments) do
      begin
        F := L.Fragments[I];
        if (RelX >= F.X) and (RelX < F.X + F.Width) then
        begin
          Best := 0;
          BestD := 1e30;
          for K := 0 to F.Len do
          begin
            if Odd(F.Level) then
              BX := F.X + F.Width - PrefixWidth(F, K)
            else
              BX := F.X + PrefixWidth(F, K);
            D := Abs(BX - RelX);
            if D < BestD then
            begin
              BestD := D;
              Best := K;
            end;
          end;
          Result := F.StartCol + Best;
          Break;
        end;
      end;
    end;
  end;
  { The end of a wrapped line is the start of the next one: stay before the
    hanging spaces instead. }
  if (ALine < High(P.Lines)) and (Result >= L.EndCol) then
  begin
    Result := L.EndCol - L.TrailingSpaces;
    if Result < L.StartCol then
      Result := L.StartCol;
  end;
end;

{ A layout of a header's, footer's or note's own document, at a width and
  without pages.  Its defaults follow the document's. }
function TDocumentLayout.ContentLayout(ADoc: TDocument; AWidth: Double;
  const APageText: UnicodeString): TDocumentLayout;
var
  D: TDocumentDefaults;
begin
  D := FDoc.Defaults;
  if not DefaultsEqual(ADoc.Defaults, D) then
    ADoc.Defaults := D;
  Result := TDocumentLayout.Create(ADoc, FMeasurer, Max(1, AWidth), FParaGap);
  Result.UnitsPerPoint := FUnitsPerPoint;
  Result.UsePageSetup := False;
  Result.PageHeight := 0;
  Result.PageNumberText := APageText;
  Result.Build;
end;

{ The layout of a header or footer on one page, with that page's number. }
function TDocumentLayout.DecorLayout(AID: QWord; APage: Integer): TDocumentLayout;
var
  Key: string;
  I: Integer;
  H: THeaderFooterElement;
begin
  Key := IntToStr(AID) + ':' + IntToStr(APage);
  Result := TDocumentLayout(FDecorCache.Find(Key));
  if Result <> nil then
    Exit;
  H := nil;
  for I := 0 to High(FHFElems) do
    if THeaderFooterElement(FHFElems[I]).ID = AID then
      H := THeaderFooterElement(FHFElems[I]);
  if H = nil then
    Exit;
  Result := ContentLayout(H.Content, PageGeometry(APage).TextWidth, PageNumberLabel(APage));
  FDecorCache.Add(Key, Result);
end;

function TDocumentLayout.FloatObjects(APage: Integer): TPageObjectArray;
var
  I, K, N: Integer;
  O: TPageObject;
begin
  Result := nil;
  N := 0;
  for I := 0 to High(FOrder) do
    with FOrder[I].Para do
    begin
      if (Length(Floats) = 0) or (Length(Lines) = 0) or (Lines[0].Page <> APage) then
        Continue;
      for K := 0 to High(Floats) do
      begin
        O.Page := APage;
        O.W := Floats[K].W;
        O.H := Floats[K].H;
        O.Image := Floats[K].Image;
        if Floats[K].Right then
          O.X := Lines[0].ColX + ColW - O.W
        else
          O.X := Lines[0].ColX;
        O.Y := Lines[0].PageY + Floats[K].Top;
        SetLength(Result, N + 1);
        Result[N] := O;
        Inc(N);
      end;
    end;
end;

function TDocumentLayout.FontFor(const AState: TFormattingState): TFontSpec;
begin
  Result.Family := AState.FontFamily;
  Result.Size := EffectiveFontPoints(AState, FDoc.Defaults);
  if Result.Size < 1 then
    Result.Size := 1;
  Result.Bold := AState.Bold;
  Result.Italic := AState.Italic;
  Result.Underline := AState.Underline;
  Result.Superscript := AState.Superscript;
  if AState.Superscript then
    Result.Size := Max(1.0, Result.Size * SuperscriptScale);
end;

function TDocumentLayout.GeometryFor(const ASetup: TPageSetup): TPageGeometry;
var
  U: Double;
begin
  U := FUnitsPerPoint;
  Result.PageWidth := ASetup.Width * U;
  Result.PageHeight := ASetup.Height * U;
  Result.MarginLeft := ASetup.MarginLeft * U;
  Result.MarginRight := ASetup.MarginRight * U;
  Result.MarginTop := ASetup.MarginTop * U;
  Result.MarginBottom := ASetup.MarginBottom * U;
  Result.TextWidth := (ASetup.Width - ASetup.MarginLeft - ASetup.MarginRight) * U;
  Result.TextHeight := (ASetup.Height - ASetup.MarginTop - ASetup.MarginBottom) * U;
end;

function TDocumentLayout.GetParagraph(AIndex: Integer): TLayoutParagraph;
begin
  Result := FOrder[AIndex].Para;
end;

function TDocumentLayout.GetParagraphCount: Integer;
begin
  Result := Length(FOrder);
end;

procedure TDocumentLayout.InvalidateAll;
var
  I: Integer;
begin
  for I := 0 to High(FOrder) do
    FOrder[I].Free;
  FOrder := nil;
  FCache.Clear;
  FDecorCache.Clear;
  FPages := nil;
  FHFElems := nil;
  FTotalHeight := 0;
  FPageCount := 0;
end;

function TDocumentLayout.LeadingKeep(const APara: TLayoutParagraph;
  ANextKeep, ANextBefore: Double): Double;
begin
  if (Length(APara.Lines) = 0) or not APara.Lines[0].Protected then
    Result := 0
  else
    Result := RunHeight(APara, 0, ANextKeep, ANextBefore);
end;

function TDocumentLayout.LevelAt(AParagraph, ACol: Integer): Integer;
var
  P: TLayoutParagraph;
begin
  P := FOrder[AParagraph].Para;
  if Length(P.Levels) = 0 then
  begin
    if P.RTL then Exit(1) else Exit(0);
  end;
  if ACol >= Length(P.Levels) then
    ACol := Length(P.Levels) - 1;
  if ACol < 0 then
    ACol := 0;
  Result := P.Levels[ACol];
end;

procedure TDocumentLayout.LineAtPoint(APage: Integer; AX, AY: Double;
  out AParagraph, ALine: Integer);
var
  Lo, Hi, Mid, PI, LI, Pass: Integer;
  P: TLayoutParagraph;
  LastP, LastL: Integer;
  BestDX: Double;

  { How far AX is from the column a line is in. }
  function DX(const L: TLayoutLine): Double;
  begin
    if AX < L.ColX then
      Result := L.ColX - AX
    else if AX > L.ColX + L.ColW then
      Result := AX - (L.ColX + L.ColW)
    else
      Result := 0;
  end;

begin
  AParagraph := 0;
  ALine := 0;
  if Length(FOrder) = 0 then
    Exit;
  if APage < 0 then APage := 0;
  if APage >= FPageCount then APage := FPageCount - 1;
  { First paragraph that reaches the page (LastPage never decreases). }
  Lo := 0;
  Hi := High(FOrder);
  while Lo < Hi do
  begin
    Mid := (Lo + Hi) div 2;
    if FOrder[Mid].Para.LastPage >= APage then Hi := Mid else Lo := Mid + 1;
  end;
  { Pass 0 finds the column nearest to AX; pass 1 takes the first line of
    that column (or of full-width text) that reaches down to AY, or else the
    last of them. }
  BestDX := 1e30;
  LastP := Lo;
  LastL := 0;
  for Pass := 0 to 1 do
    for PI := Lo to High(FOrder) do
    begin
      P := FOrder[PI].Para;
      if P.FirstPage > APage then
        Break;
      for LI := 0 to High(P.Lines) do
        if P.Lines[LI].Page = APage then
        begin
          if Pass = 0 then
          begin
            if DX(P.Lines[LI]) < BestDX then
              BestDX := DX(P.Lines[LI]);
          end
          else if DX(P.Lines[LI]) <= BestDX + 0.001 then
          begin
            LastP := PI;
            LastL := LI;
            if AY < P.Lines[LI].PageY + P.Lines[LI].Height then
            begin
              AParagraph := PI;
              ALine := LI;
              Exit;
            end;
          end;
        end;
    end;
  AParagraph := LastP;
  ALine := LastL;
end;

{ ---- queries ---- }

function TDocumentLayout.LineIndexForColumn(const P: TLayoutParagraph; ACol: Integer): Integer;
var
  I: Integer;
begin
  for I := 0 to High(P.Lines) do
    if (ACol >= P.Lines[I].StartCol) and
      ((ACol < P.Lines[I].EndCol) or (I = High(P.Lines))) then
      Exit(I);
  Result := High(P.Lines);
end;

function TDocumentLayout.Measure(const AFont: TFontSpec; const AText: UnicodeString): Double;
begin
  if AText = '' then
    Result := 0
  else
    Result := FMeasurer.TextWidth(AFont, DisplayText(AText));
end;

function TDocumentLayout.NoteGap: Double;
begin
  Result := Max(0, FDoc.NoteSeparator.NoteSpacing) * FUnitsPerPoint;
end;

function TDocumentLayout.NoteSepRoom: Double;
begin
  Result := Max(0, FDoc.NoteSeparator.SpaceAbove + FDoc.NoteSeparator.SpaceBelow) * FUnitsPerPoint;
end;

function TDocumentLayout.PageDecor(APage: Integer): TPageDecor;
var
  Geo: TPageGeometry;
  Info: TPageInfo;
  K: THeaderFooterKind;
  Y, Total, A, D, U: Double;
  I: Integer;
  L: TDocumentLayout;
  NL: TNoteLayout;
  B: TDecorBlock;
  MF: TFontSpec;
  Sep: TNoteSeparator;

  procedure Add(const ABlock: TDecorBlock);
  begin
    SetLength(Result.Blocks, Length(Result.Blocks) + 1);
    Result.Blocks[High(Result.Blocks)] := ABlock;
  end;

  { A note's block at AY, its number left of its first line. }
  function NoteBlock(const ANote: TNoteLayout; AY: Double; const AMark: UnicodeString;
    APara, AIndex: Integer; AEndnote: Boolean): TDecorBlock;
  begin
    Result := Default(TDecorBlock);
    Result.NotePara := APara;
    Result.NoteIndex := AIndex;
    Result.Endnote := AEndnote;
    Result.Layout := ANote.Body;
    Result.X := NoteIndentPt * U;
    Result.Y := AY;
    Result.Mark := AMark;
    Result.MarkFont := MF;
    Result.MarkFont.Size := Max(1, MF.Size * 0.6);
    if (ANote.Body.ParagraphCount > 0) and (Length(ANote.Body.Paragraphs[0].Lines) > 0) then
      Result.MarkBaseline := AY + ANote.Body.Paragraphs[0].Lines[0].PageY +
        ANote.Body.Paragraphs[0].Lines[0].Ascent - A * 0.4
    else
      Result.MarkBaseline := AY + A * 0.6;
  end;

begin
  Result := Default(TPageDecor);
  if (APage < 0) or (APage >= Length(FPages)) then
    Exit;
  U := FUnitsPerPoint;
  Geo := PageGeometry(APage);
  Info := FPages[APage];
  PageNumberDecor(APage, Geo, Result);
  PleadingDecor(APage, Geo, Result);
  B := Default(TDecorBlock);
  B.NotePara := -1;
  Y := 0;
  for K := hfHeaderA to hfHeaderB do
    if ShownOn(Info.HF[K], K, APage, Info.Supp) then
    begin
      L := DecorLayout(Info.HF[K].ID, APage);
      if L = nil then
        Continue;
      B.Layout := L;
      B.X := 0;
      B.Y := Y;
      Add(B);
      Y := Y + Info.HF[K].Height;
    end;
  Total := 0;
  for K := hfFooterA to hfFooterB do
    if ShownOn(Info.HF[K], K, APage, Info.Supp) then
      Total := Total + Info.HF[K].Height;
  Y := Geo.TextHeight - Total;
  for K := hfFooterA to hfFooterB do
    if ShownOn(Info.HF[K], K, APage, Info.Supp) then
    begin
      L := DecorLayout(Info.HF[K].ID, APage);
      if L = nil then
        Continue;
      Result.HasFooter := True;
      B.Layout := L;
      B.X := 0;
      B.Y := Y;
      Add(B);
      Y := Y + Info.HF[K].Height;
    end;
  MF := FontFor(DefaultFormattingState(FDoc.Defaults));
  FMeasurer.FontMetrics(MF, A, D);
  for I := 0 to High(FEnds) do
    if FEnds[I].Page = APage then
    begin
      NL := FOrder[FEnds[I].Order].Para.EndNotes[FEnds[I].Index];
      Add(NoteBlock(NL, FEnds[I].Y, FormatPageNumber(NL.Number, FDoc.EndnoteStyle),
        FEnds[I].Order, FEnds[I].Index, True));
    end;
  if Length(Info.NotePara) = 0 then
    Exit;
  Sep := FDoc.NoteSeparator;
  Total := NoteSepRoom;
  for I := 0 to High(Info.NotePara) do
    Total := Total + FOrder[Info.NotePara[I]].Para.Notes[Info.NoteIndex[I]].Height + NoteGap;
  Y := Geo.TextHeight - Info.Bottom - Total;
  { The line, with the space above and below it; a thick line takes its
    room from that space, so the notes stay where its options put them. }
  Result.HasSeparator := True;
  Result.SepY := Y + Sep.SpaceAbove * U;
  if Sep.Align = laFull then
    Result.SepW := Geo.TextWidth
  else
    Result.SepW := Min(Sep.Length * U, Geo.TextWidth);
  case Sep.Align of
    laCenter: Result.SepX := (Geo.TextWidth - Result.SepW) / 2;
    laRight: Result.SepX := Geo.TextWidth - Result.SepW;
  else
    Result.SepX := 0;
  end;
  Result.SepStyle := Sep.Style;
  if Sep.Style = lnSingle then
    Result.SepThickness := 0
  else
    Result.SepThickness := StyleThickness(Sep.Style) * U;
  Y := Y + NoteSepRoom;
  for I := 0 to High(Info.NotePara) do
  begin
    NL := FOrder[Info.NotePara[I]].Para.Notes[Info.NoteIndex[I]];
    Add(NoteBlock(NL, Y, FormatPageNumber(NL.Number, FDoc.FootnoteStyle),
      Info.NotePara[I], Info.NoteIndex[I], False));
    Y := Y + NL.Height + NoteGap;
  end;
end;

function TDocumentLayout.PageGeometry(APage: Integer): TPageGeometry;
begin
  if (APage >= 0) and (APage < Length(FGeoms)) then
    Exit(FGeoms[APage]);
  if Length(FGeoms) > 0 then
    Exit(FGeoms[High(FGeoms)]);
  Result := GeometryFor(FDoc.Defaults.PageSetup);
end;

function TDocumentLayout.PageHeaderFooters(APage: Integer; AFooters: Boolean;
  AWithSuppressed: Boolean): THeaderFooterArray;
var
  K, First, Last: THeaderFooterKind;
  I: Integer;
  Supp: TSuppressSet;
begin
  Result := nil;
  if (APage < 0) or (APage >= Length(FPages)) then
    Exit;
  if AFooters then
  begin
    First := hfFooterA;
    Last := hfFooterB;
  end
  else
  begin
    First := hfHeaderA;
    Last := hfHeaderB;
  end;
  if AWithSuppressed then
    Supp := []
  else
    Supp := FPages[APage].Supp;
  for K := First to Last do
    if ShownOn(FPages[APage].HF[K], K, APage, Supp) then
      for I := 0 to High(FHFElems) do
        if THeaderFooterElement(FHFElems[I]).ID = FPages[APage].HF[K].ID then
        begin
          SetLength(Result, Length(Result) + 1);
          Result[High(Result)] := THeaderFooterElement(FHFElems[I]);
          Break;
        end;
end;

{ The page number printed by page numbering codes, in the middle of the top
  or bottom margin, in the document's default font. }
procedure TDocumentLayout.PageNumberDecor(APage: Integer; const AGeo: TPageGeometry;
  var ADecor: TPageDecor);
var
  N: TPageNumInfo;
  W, A, D: Double;
  Pos: TPageNumPosition;
begin
  N := PageNumInfo(APage);
  if (N.Position = ppNone) or N.Suppressed then
    Exit;
  Pos := N.Position;
  { Outside corner: right on odd pages (the first page is page 1), left on
    even ones. }
  if Pos = ppTopOutside then
    if Odd(APage) then Pos := ppTopLeft else Pos := ppTopRight;
  if Pos = ppBottomOutside then
    if Odd(APage) then Pos := ppBottomLeft else Pos := ppBottomRight;
  ADecor.HasNumber := True;
  ADecor.NumberText := FormatPageNumber(N.Number, N.Style);
  ADecor.NumberFont := FontFor(DefaultFormattingState(FDoc.Defaults));
  W := Measure(ADecor.NumberFont, ADecor.NumberText);
  FMeasurer.FontMetrics(ADecor.NumberFont, A, D);
  case Pos of
    ppTopLeft, ppBottomLeft: ADecor.NumberX := 0;
    ppTopRight, ppBottomRight: ADecor.NumberX := AGeo.TextWidth - W;
  else
    ADecor.NumberX := (AGeo.TextWidth - W) / 2;
  end;
  if Pos in [ppTopLeft, ppTopCenter, ppTopRight] then
    ADecor.NumberBaseline := -AGeo.MarginTop / 2 + (A - D) / 2
  else
    ADecor.NumberBaseline := AGeo.TextHeight + AGeo.MarginBottom / 2 + (A - D) / 2;
end;

function TDocumentLayout.PageNumberLabel(APage: Integer): UnicodeString;
var
  Info: TPageNumInfo;
begin
  Info := PageNumInfo(APage);
  Result := FormatPageNumber(Info.Number, Info.Style);
end;

function TDocumentLayout.PageNumInfo(APage: Integer): TPageNumInfo;
begin
  if (APage >= 0) and (APage < Length(FPageNums)) then
    Result := FPageNums[APage]
  else
  begin
    Result.Number := APage + 1;
    Result.Position := ppNone;
    Result.Style := psArabic;
    Result.Suppressed := False;
  end;
end;

{ Size and place of page-anchored pictures: with no width given the picture
  is fitted inside the page's text area, otherwise it has the given width,
  but never more than the text area in either direction. }
function TDocumentLayout.PageObjects(APage: Integer): TPageObjectArray;
var
  I, J, K, N: Integer;
  Geo: TPageGeometry;
  Para: TLayoutParagraph;
  Frag: TLayoutFragment;
  Aspect, Wd, Ht: Double;
  O: TPageObject;
begin
  Result := nil;
  N := 0;
  Geo := PageGeometry(APage);
  for I := 0 to High(FOrder) do
  begin
    Para := FOrder[I].Para;
    if (Para.LastPage < APage) or (Para.FirstPage > APage) then
      Continue;
    for J := 0 to High(Para.Lines) do
    begin
      if Para.Lines[J].Page <> APage then
        Continue;
      for K := 0 to High(Para.Lines[J].Fragments) do
      begin
        Frag := Para.Lines[J].Fragments[K];
        if Frag.PageImage = nil then
          Continue;
        Aspect := Frag.PageImage.PixelHeight / Frag.PageImage.PixelWidth;
        if Frag.PageWidth <= 0 then
          Wd := Geo.TextWidth
        else
          Wd := Frag.PageWidth;
        if Wd > Geo.TextWidth then
          Wd := Geo.TextWidth;
        Ht := Wd * Aspect;
        if Ht > Geo.TextHeight then
        begin
          Ht := Geo.TextHeight;
          Wd := Ht / Aspect;
        end;
        O.Page := APage;
        O.W := Wd;
        O.H := Ht;
        O.Image := Frag.PageImage;
        case Frag.PagePlace.HPos of
          ihLeft: O.X := 0;
          ihRight: O.X := Geo.TextWidth - Wd;
        else
          O.X := (Geo.TextWidth - Wd) / 2;
        end;
        case Frag.PagePlace.VPos of
          ivTop: O.Y := 0;
          ivBottom: O.Y := Geo.TextHeight - Ht;
        else
          O.Y := (Geo.TextHeight - Ht) / 2;
        end;
        SetLength(Result, N + 1);
        Result[N] := O;
        Inc(N);
      end;
    end;
  end;
end;

function TDocumentLayout.PageRules(APage: Integer): TRuleArray;
var
  I, N, Q: Integer;
  Y: Double;
begin
  Result := nil;
  N := 0;
  for I := 0 to High(FRules) do
    if FRules[I].Page = APage then
    begin
      SetLength(Result, N + 1);
      Result[N] := FRules[I];
      Inc(N);
    end;
  { Horizontal line codes: under their paragraph's last line. }
  for I := 0 to High(FOrder) do
  begin
    Q := High(FOrder[I].Para.Lines);
    if (Q < 0) or not FOrder[I].Para.Lines[Q].HasRule or
      (FOrder[I].Para.Lines[Q].Page <> APage) then
      Continue;
    with FOrder[I].Para.Lines[Q] do
    begin
      Y := PageY + RuleY;
      SetLength(Result, N + 1);
      Result[N].Page := APage;
      if RuleAbs then
      begin
        Result[N].X1 := RuleX1;
        Result[N].X2 := RuleX2;
      end
      else
      begin
        Result[N].X1 := ColX + RuleX1;
        Result[N].X2 := ColX + RuleX2;
      end;
      Result[N].Y1 := Y;
      Result[N].Y2 := Y;
      Result[N].Width := RuleW;
      Result[N].Style := RuleStyle;
      Inc(N);
    end;
  end;
end;

function TDocumentLayout.PageSuppress(APage: Integer): TSuppressSet;
begin
  if (APage >= 0) and (APage < Length(FPages)) then
    Result := FPages[APage].Supp
  else
    Result := [];
end;

{ A run of endnotes (ARefs, into AOrder) printed from the page state S on:
  below the last line (columns: the longest), above the page's footnotes and
  footer, a blank line first; one that does not fit starts a new page, which
  StateNewPage makes like any other (pending header and suppress codes
  apply).  A note is never split; one taller than a page runs past the foot.
  AAppend: the run comes after the body, whose pages are already counted, so
  new pages are added to FGeoms, FPages and FPageNums here, numbered on. }
procedure TDocumentLayout.PlaceEndnoteRun(const AOrder: TLayoutEntryArray;
  const ARefs: TEndRefArray; var S: TPageState; AAppend: Boolean);
var
  R, N: Integer;
  NL: TNoteLayout;
  Gap, Limit: Double;
  First: Boolean;

  procedure AddPage;
  var
    K: Integer;
  begin
    StateNewPage(S, True);
    if not AAppend then
      Exit;
    K := FPageCount;
    Inc(FPageCount);
    SetLength(FGeoms, FPageCount);
    FGeoms[K] := FGeoms[K - 1];
    SetLength(FPages, FPageCount);
    FPages[K] := Default(TPageInfo);
    FPages[K].HF := S.HF;
    FPages[K].Supp := S.Supp;
    FPages[K].Top := S.Top;
    FPages[K].Bottom := S.Bottom;
    FPages[K].Valid := True;
    SetLength(FPageNums, FPageCount);
    FPageNums[K] := FPageNums[K - 1];
    Inc(FPageNums[K].Number);
    FPageNums[K].Suppressed := spPageNumber in S.Supp;
  end;

  function TextHeight: Double;
  begin
    if AAppend then
      Result := FGeoms[S.Page].TextHeight
    else if FUsePageSetup then
      Result := GeometryFor(S.Setup).TextHeight
    else
      Result := FPageHeight;
  end;

begin
  if Length(ARefs) = 0 then
    Exit;
  if S.Cols.Count > 1 then
    S.Y := Max(S.Y, S.ColMaxY);
  S.Y := Max(S.Y, S.FloatBottom);
  S.Cols := NoColumns;
  S.Col := 0;
  if AAppend then
    S.Page := Min(Max(S.Page, 0), FPageCount - 1);
  First := True;
  for R := 0 to High(ARefs) do
  begin
    NL := AOrder[ARefs[R].Order].Para.EndNotes[ARefs[R].Index];
    if S.Y <= S.Top + 0.001 then
      Gap := 0
    else if First then
      Gap := EndnoteGapPt * FUnitsPerPoint
    else
      Gap := NoteGapPt * FUnitsPerPoint;
    Limit := TextHeight - S.Bottom - S.NoteH;
    if (S.Y + Gap + NL.Height > Limit) and (S.Y > S.Top + 0.001) then
    begin
      AddPage;
      Gap := 0;
    end;
    S.Y := S.Y + Gap;
    N := Length(FEnds);
    SetLength(FEnds, N + 1);
    FEnds[N].Page := S.Page;
    FEnds[N].Y := S.Y;
    FEnds[N].Order := ARefs[R].Order;
    FEnds[N].Index := ARefs[R].Index;
    S.Y := S.Y + NL.Height;
    First := False;
  end;
  { In the middle of the text, a blank line before the text goes on. }
  if not AAppend then
    S.Y := S.Y + EndnoteGapPt * FUnitsPerPoint;
  S.ColTop := S.Y;
  S.ColMaxY := S.Y;
end;

{ One table row, paragraphs AFrom..ATo: the cells side by side, each from
  the row's top, the row as tall as its tallest cell.  A row is kept whole:
  when it does not fit in what is left of the column it starts in the next
  one (a row taller than a page still runs on over the pages, each cell on
  its own).  The row's ruled lines go into FRules.  ATableEnds: the table
  ends after this row, so the space after its last paragraph follows. }
procedure TDocumentLayout.PlaceRow(const AOrder: TLayoutEntryArray; AFrom, ATo: Integer;
  var S: TPageState; ATableEnds: Boolean);
const
  Eps = 0.001;
var
  Paged: Boolean;
  PH, U, PadT, RowH, H, RowTop, EndY, BestBottom, CellBottom, NoteAdd, ColOff: Double;
  SegTop, SegBottom, X1, X2: Double;
  Start, Cell, Best: TPageState;
  I, K, C, NCells, Pg, Span: Integer;
  First, E: TLayoutEntry;
  CellFrom, CellTo: array of Integer;
  NewCols: TColumnDef;
  Def: TTableDef;
  Sides: TCellSides;
  Found: Boolean;

  function HasContent: Boolean;
  begin
    Result := S.Y > S.ColTop + Eps;
  end;

  function PageHasContent: Boolean;
  begin
    Result := HasContent or (S.Col > 0) or (S.ColTop > S.Top + Eps);
  end;

begin
  U := FUnitsPerPoint;
  First := AOrder[AFrom];
  if FUsePageSetup then
  begin
    Paged := True;
    PH := GeometryFor(First.Para.Setup).TextHeight;
    if S.HasSetup and not PageSetupEquals(S.Setup, First.Para.Setup) and PageHasContent then
      StateNewPage(S, Paged);
    S.Setup := First.Para.Setup;
    S.HasSetup := True;
  end
  else
  begin
    Paged := FPageHeight > 0.5;
    if Paged then PH := FPageHeight else PH := 1e15;
  end;
  if Paged and S.Force and PageHasContent then
    StateNewPage(S, Paged);
  S.Force := False;
  if Paged then
    NewCols := First.Para.Columns
  else
    NewCols := NoColumns;
  if not ColumnDefEquals(S.Cols, NewCols) then
  begin
    if S.Cols.Count > 1 then
      S.Y := Max(S.Y, S.ColMaxY);
    S.Cols := NewCols;
    S.Col := 0;
    if NewCols.Count > 1 then
      S.ColTop := S.Y
    else
      S.ColTop := S.Top;
    S.ColMaxY := S.Y;
  end;
  if Paged and S.ForceCol and HasContent then
    StateNextColumn(S, Paged);
  S.ForceCol := False;
  { A table does not wrap: it starts below any floating picture. }
  if S.Y < S.FloatBottom then
    S.Y := S.FloatBottom;

  { The cells: runs of paragraphs, each begun by a cell start. }
  CellFrom := nil;
  CellTo := nil;
  for I := AFrom to ATo do
    if (I = AFrom) or AOrder[I].Para.TblCellStart then
    begin
      NCells := Length(CellFrom);
      SetLength(CellFrom, NCells + 1);
      SetLength(CellTo, NCells + 1);
      CellFrom[NCells] := I;
      CellTo[NCells] := I;
    end
    else
      CellTo[High(CellTo)] := I;
  NCells := Length(CellFrom);

  { The row's height, and room for it. }
  PadT := CellPadTopPt * U;
  RowH := 0;
  for C := 0 to NCells - 1 do
  begin
    H := 0;
    for I := CellFrom[C] to CellTo[C] do
    begin
      if I > CellFrom[C] then
        H := H + AOrder[I - 1].Para.SpaceAfter + FParaGap + AOrder[I].Para.SpaceBefore;
      H := H + AOrder[I].Para.Height;
    end;
    RowH := Max(RowH, H);
  end;
  RowH := RowH + 2 * PadT;
  { A little room between a table and the text above it. }
  if First.Para.TblNew and HasContent then
    S.Y := S.Y + PadT;
  if Paged and HasContent and (S.Y + RowH > PH - S.Bottom - Max(0.0, S.NoteH) + Eps) then
    StateNextColumn(S, Paged);

  { Each cell from the top of the row.  Its top counts as the top of a
    column, so its first paragraph gets no space before it. }
  RowTop := S.Y;
  Start := S;
  Best := S;
  BestBottom := RowTop;
  NoteAdd := 0;
  for C := 0 to NCells - 1 do
  begin
    Cell := Start;
    Cell.Y := RowTop + PadT;
    Cell.ColTop := Cell.Y;
    for I := CellFrom[C] to CellTo[C] do
    begin
      E := AOrder[I];
      E.StartPS := Cell;
      PlaceParagraph(E, Cell, 0, 0);
      E.EndPS := Cell;
    end;
    CellBottom := Cell.Y - AOrder[CellTo[C]].Para.SpaceAfter - FParaGap;
    if Cell.Page = Start.Page then
      NoteAdd := NoteAdd + Max(0.0, Cell.NoteH - Start.NoteH);
    if (Cell.Page > Best.Page) or ((Cell.Page = Best.Page) and (CellBottom > BestBottom)) then
    begin
      Best := Cell;
      BestBottom := CellBottom;
    end;
  end;
  if Best.Page = Start.Page then
  begin
    S := Start;
    S.Y := Max(RowTop + RowH, BestBottom + PadT);
    S.NoteH := Start.NoteH + NoteAdd;
  end
  else
  begin
    S := Best;
    S.Y := BestBottom + PadT;
  end;
  EndY := S.Y;

  { The ruled lines, for every column of the table (cells the row leaves
    out have the table's lines), page by page when the row runs over. }
  Def := First.Para.Table;
  for Pg := Start.Page to S.Page do
  begin
    if Pg = Start.Page then
    begin
      SegTop := RowTop;
      if Start.Cols.Count > 1 then
        ColOff := Start.Col * (First.Para.ColW + Start.Cols.Gap * U)
      else
        ColOff := 0;
    end
    else
    begin
      SegTop := S.Top;
      ColOff := 0;
    end;
    if Pg = S.Page then
      SegBottom := EndY
    else
      SegBottom := PH - Start.Bottom;
    X1 := ColOff;
    K := 0;
    while K <= High(Def.Widths) do
    begin
      { The cell starting in column K (a joined cell takes several), or an
        empty one with the table's lines. }
      Sides := Def.Lines;
      Span := 1;
      Found := False;
      for C := 0 to NCells - 1 do
        if not Found and (AOrder[CellFrom[C]].Para.TblCol = K) then
        begin
          Sides := AOrder[CellFrom[C]].Para.CellSides;
          Span := AOrder[CellFrom[C]].Para.TblSpan;
          Found := True;
        end;
      X2 := X1;
      for C := K to Min(K + Span, Length(Def.Widths)) - 1 do
        X2 := X2 + Def.Widths[C] * U;
      if (csTop in Sides) and (Pg = Start.Page) then
        AddRule(Pg, X1, SegTop, X2, SegTop);
      if (csBottom in Sides) and (Pg = S.Page) then
        AddRule(Pg, X1, SegBottom, X2, SegBottom);
      if csLeft in Sides then
        AddRule(Pg, X1, SegTop, X1, SegBottom);
      if csRight in Sides then
        AddRule(Pg, X2, SegTop, X2, SegBottom);
      X1 := X2;
      Inc(K, Span);
    end;
  end;

  if ATableEnds then
    S.Y := S.Y + PadT + AOrder[ATo].Para.SpaceAfter + FParaGap;
  for I := AFrom to ATo do
    AOrder[I].EndPS := S;
end;

{ Pleading paper: numbers 1 to Lines down the left margin, Spacing points
  apart from the top of the text area, each on the baseline that a line of
  the document's font, Spacing points tall, has (its descent above the
  line's foot, as BuildParagraph places baselines), so double-spaced text
  with a [Line Height] of half the spacing sits on them.  Numbers that would
  pass the foot of the text area are left out.  A double line runs the
  whole height of the page PleadRuleGapPt left of the text, the numbers
  ending PleadNumberGapPt left of it, and a single line runs PleadRuleGapPt
  right of the text. }
procedure TDocumentLayout.PleadingDecor(APage: Integer; const AGeo: TPageGeometry;
  var ADecor: TPageDecor);
const
  PleadRuleGapPt = 9;
  PleadNumberGapPt = 6;
var
  Info: TPleadInfo;
  U, A, D, Sp, LeftX, NumRight: Double;
  K, N: Integer;
  T: UnicodeString;
begin
  if (APage < 0) or (APage >= Length(FPleads)) then
    Exit;
  Info := FPleads[APage];
  if (Info.Lines <= 0) or (Info.Spacing <= 0) then
    Exit;
  U := FUnitsPerPoint;
  Sp := Info.Spacing * U;
  ADecor.PleadFont := FontFor(DefaultFormattingState(FDoc.Defaults));
  FMeasurer.FontMetrics(ADecor.PleadFont, A, D);
  LeftX := -PleadRuleGapPt * U;
  NumRight := LeftX - (StyleThickness(lnDouble) / 2 + PleadNumberGapPt) * U;
  N := 0;
  SetLength(ADecor.PleadNums, Info.Lines);
  for K := 1 to Info.Lines do
  begin
    if K * Sp > AGeo.TextHeight + 0.001 then
      Break;
    T := UnicodeString(IntToStr(K));
    ADecor.PleadNums[N].Text := T;
    ADecor.PleadNums[N].X := NumRight - Measure(ADecor.PleadFont, T);
    ADecor.PleadNums[N].Baseline := K * Sp - D;
    Inc(N);
  end;
  SetLength(ADecor.PleadNums, N);
  SetLength(ADecor.PleadRules, 2);
  ADecor.PleadRules[0] := Default(TRule);
  ADecor.PleadRules[0].Page := APage;
  ADecor.PleadRules[0].X1 := LeftX;
  ADecor.PleadRules[0].X2 := LeftX;
  ADecor.PleadRules[0].Y1 := -AGeo.MarginTop;
  ADecor.PleadRules[0].Y2 := AGeo.TextHeight + AGeo.MarginBottom;
  ADecor.PleadRules[0].Width := StyleThickness(lnDouble) * U;
  ADecor.PleadRules[0].Style := lnDouble;
  ADecor.PleadRules[1] := ADecor.PleadRules[0];
  ADecor.PleadRules[1].X1 := AGeo.TextWidth + PleadRuleGapPt * U;
  ADecor.PleadRules[1].X2 := ADecor.PleadRules[1].X1;
  ADecor.PleadRules[1].Width := 0;
  ADecor.PleadRules[1].Style := lnSingle;
end;

function TDocumentLayout.PrefixWidth(const AFrag: TLayoutFragment; AChars: Integer): Double;
begin
  if AChars <= 0 then
    Exit(0);
  if AChars >= AFrag.Len then
    Exit(AFrag.Width);
  Result := Measure(AFrag.Font, CopyCodePoints(AFrag.Text, 0, AChars));
end;

{ The height of AParagraph's lines in a run of protected lines starting at
  line AFrom (which is protected), and, when the run reaches the paragraph's
  end and the next paragraph starts protected too (ANextKeep > 0), on into
  it: the space between and ANextKeep. }
function TDocumentLayout.RunHeight(const APara: TLayoutParagraph; AFrom: Integer;
  ANextKeep, ANextBefore: Double): Double;
var
  J: Integer;
begin
  Result := 0;
  J := AFrom;
  while (J <= High(APara.Lines)) and APara.Lines[J].Protected do
  begin
    Result := Result + APara.Lines[J].Height;
    Inc(J);
  end;
  if (J > High(APara.Lines)) and (ANextKeep > 0) then
    Result := Result + APara.SpaceAfter + FParaGap + ANextBefore + ANextKeep;
end;

function TDocumentLayout.SelectionRects(AParagraph, ACol1, ACol2: Integer): TRectDArray;
var
  P: TLayoutParagraph;
  L: TLayoutLine;
  F: TLayoutFragment;
  I, J, Lo, Hi, FLo, FHi: Integer;
  A, B: Double;
  R: TRectD;
begin
  Result := nil;
  if ACol2 <= ACol1 then
    Exit;
  P := FOrder[AParagraph].Para;
  for I := 0 to High(P.Lines) do
  begin
    L := P.Lines[I];
    Lo := ACol1;
    if L.StartCol > Lo then Lo := L.StartCol;
    Hi := ACol2;
    if L.EndCol < Hi then Hi := L.EndCol;
    if Hi <= Lo then
      Continue;
    for J := 0 to High(L.Fragments) do
    begin
      F := L.Fragments[J];
      FLo := Lo;
      if F.StartCol > FLo then FLo := F.StartCol;
      FHi := Hi;
      if F.StartCol + F.Len < FHi then FHi := F.StartCol + F.Len;
      if FHi <= FLo then
        Continue;
      A := PrefixWidth(F, FLo - F.StartCol);
      B := PrefixWidth(F, FHi - F.StartCol);
      if Odd(F.Level) then
        R.X := L.X + F.X + F.Width - B
      else
        R.X := L.X + F.X + A;
      R.W := B - A;
      R.Page := L.Page;
      R.Y := L.PageY;
      R.H := L.Height;
      { Merge with the previous rectangle when they touch on the same line. }
      if (Length(Result) > 0) and (Result[High(Result)].Page = R.Page) and
        (Abs(Result[High(Result)].Y - R.Y) < 1e-9) and
        (Abs(Result[High(Result)].X + Result[High(Result)].W - R.X) < 0.001) then
        Result[High(Result)].W := Result[High(Result)].W + R.W
      else
      begin
        SetLength(Result, Length(Result) + 1);
        Result[High(Result)] := R;
      end;
    end;
  end;
end;

{ Active and not suppressed on the page. }
function TDocumentLayout.ShownOn(const ASlot: THFSlot; AKind: THeaderFooterKind; APage: Integer;
  ASupp: TSuppressSet): Boolean;
begin
  Result := ActiveOn(ASlot, APage) and not (TSuppressPart(Ord(AKind)) in ASupp);
end;

procedure TDocumentLayout.StateNewPage(var S: TPageState; APaged: Boolean);
var
  Hk: THeaderFooterKind;
begin
  Inc(S.Page);
  for Hk := Low(THeaderFooterKind) to High(THeaderFooterKind) do
    if S.HasPend[Hk] then
    begin
      S.HF[Hk] := S.Pend[Hk];
      S.HasPend[Hk] := False;
    end;
  S.Supp := S.PendSupp;
  S.PendSupp := [];
  StateTopBottom(S, APaged);
  S.Y := S.Top;
  S.Col := 0;
  S.ColTop := S.Top;
  S.ColMaxY := S.Top;
  S.NoteH := 0;
  S.FloatBottom := 0;
end;

{ The top of the next column, or of the next page after the last one. }
procedure TDocumentLayout.StateNextColumn(var S: TPageState; APaged: Boolean);
begin
  if APaged and (S.Cols.Count > 1) and (S.Col < S.Cols.Count - 1) then
  begin
    S.ColMaxY := Max(S.ColMaxY, S.Y);
    Inc(S.Col);
    S.Y := S.ColTop;
    S.FloatBottom := 0;
  end
  else
    StateNewPage(S, APaged);
end;

{ Room for the headers and footers of the page being filled. }
procedure TDocumentLayout.StateTopBottom(var S: TPageState; APaged: Boolean);
var
  Hk: THeaderFooterKind;
begin
  S.Top := 0;
  S.Bottom := 0;
  if not APaged then
    Exit;
  for Hk := hfHeaderA to hfHeaderB do
    if ShownOn(S.HF[Hk], Hk, S.Page, S.Supp) then
      S.Top := S.Top + S.HF[Hk].Height;
  if S.Top > 0 then
    S.Top := S.Top + HFGapPt * FUnitsPerPoint;
  for Hk := hfFooterA to hfFooterB do
    if ShownOn(S.HF[Hk], Hk, S.Page, S.Supp) then
      S.Bottom := S.Bottom + S.HF[Hk].Height;
  if S.Bottom > 0 then
    S.Bottom := S.Bottom + HFGapPt * FUnitsPerPoint;
end;

function TDocumentLayout.TableVertical(AParagraph, ALine, ADelta: Integer;
  out ATargetPara, ATargetLine: Integer): Boolean;
var
  P: TLayoutParagraph;
  I, Row, Col, RowStart, Best: Integer;
begin
  Result := False;
  ATargetPara := AParagraph;
  ATargetLine := ALine;
  if (AParagraph < 0) or (AParagraph > High(FOrder)) then
    Exit;
  P := FOrder[AParagraph].Para;
  if not P.InTable then
    Exit;
  Row := P.TblRow;
  Col := P.TblCol;
  if ADelta > 0 then
  begin
    if ALine < High(P.Lines) then
      Exit;
    { The next paragraph in the same cell is simply the next line. }
    if (AParagraph < High(FOrder)) and FOrder[AParagraph + 1].Para.InTable and
      not FOrder[AParagraph + 1].Para.TblCellStart then
      Exit;
    I := AParagraph + 1;
    while (I <= High(FOrder)) and FOrder[I].Para.InTable and (FOrder[I].Para.TblRow = Row) do
      Inc(I);
    if I > High(FOrder) then
      Exit;
    if not FOrder[I].Para.InTable or FOrder[I].Para.TblNew then
    begin
      ATargetPara := I;           { below the table }
      ATargetLine := 0;
      Exit(True);
    end;
    { Row below: the cell in the same column, or the last one before it. }
    Row := FOrder[I].Para.TblRow;
    Best := I;
    while (I <= High(FOrder)) and FOrder[I].Para.InTable and (FOrder[I].Para.TblRow = Row) do
    begin
      if FOrder[I].Para.TblCellStart or (I = Best) then
        if FOrder[I].Para.TblCol <= Col then
          Best := I;
      Inc(I);
    end;
    ATargetPara := Best;
    ATargetLine := 0;
    Result := True;
  end
  else
  begin
    if ALine > 0 then
      Exit;
    if not P.TblCellStart and not P.TblRowStart then
      Exit;                       { the paragraph before is in the same cell }
    { The start of this row, then the row above. }
    RowStart := AParagraph;
    while (RowStart > 0) and FOrder[RowStart - 1].Para.InTable and
      (FOrder[RowStart - 1].Para.TblRow = Row) do
      Dec(RowStart);
    if FOrder[RowStart].Para.TblNew or (RowStart = 0) or
      not FOrder[RowStart - 1].Para.InTable then
    begin
      if RowStart = 0 then
        Exit;
      ATargetPara := RowStart - 1;    { above the table }
      ATargetLine := High(FOrder[RowStart - 1].Para.Lines);
      Exit(True);
    end;
    Row := FOrder[RowStart - 1].Para.TblRow;
    I := RowStart - 1;
    while (I > 0) and FOrder[I - 1].Para.InTable and (FOrder[I - 1].Para.TblRow = Row) do
      Dec(I);
    { I is the row's first paragraph: find the cell, then its last paragraph. }
    Best := I;
    while (I < RowStart) do
    begin
      if FOrder[I].Para.TblCellStart and (FOrder[I].Para.TblCol <= Col) then
        Best := I;
      Inc(I);
    end;
    while (Best + 1 < RowStart) and not FOrder[Best + 1].Para.TblCellStart do
      Inc(Best);
    ATargetPara := Best;
    ATargetLine := High(FOrder[Best].Para.Lines);
    Result := True;
  end;
end;

destructor TDocumentLayout.Destroy;
begin
  InvalidateAll;
  FCache.Free;
  FDecorCache.Free;
  inherited Destroy;
end;

{ The space before paragraph I + 1 of AOrder, or 0 after the last. }
function NextBefore(const AOrder: array of TLayoutEntry; I: Integer): Double;
begin
  if I < High(AOrder) then
    Result := AOrder[I + 1].Para.SpaceBefore
  else
    Result := 0;
end;

procedure TDocumentLayout.Update;
var
  State: TFormattingState;
  PS: TPageState;
  NewOrder: TLayoutEntryArray;
  I, Pg: Integer;
  P: TParagraph;
  E: TLayoutEntry;
  Top: Double;
  Reuse, Paged: Boolean;
  Key: string;
  Idx, BlockStart, J, RowNo: Integer;
  Keep: array of Double;
  Reach, ReachNotes: array of Double;
  Head, LP: ^TLayoutParagraph;
  Off: Double;
  Cols, PrevCols: TColumnDef;
  Pending: TEndRefArray;          { endnotes not printed yet }
  Covered: array of Boolean;

  { Endnotes of a paragraph from note AFrom on that come before column
    ABefore join the pending ones; returns where it stopped. }
  function Gather(AOrder, AFrom, ABefore: Integer): Integer;
  var
    N: Integer;
  begin
    Result := AFrom;
    while (Result <= High(NewOrder[AOrder].Para.EndNotes)) and
      (NewOrder[AOrder].Para.EndNotes[Result].Col < ABefore) do
    begin
      N := Length(Pending);
      SetLength(Pending, N + 1);
      Pending[N].Order := AOrder;
      Pending[N].Index := Result;
      Inc(Result);
    end;
  end;

  { After a paragraph is placed: each placement code in it prints the
    endnotes gathered before it, after the paragraph. }
  procedure PrintPlaced(AOrder: Integer);
  var
    K, From: Integer;
  begin
    From := 0;
    for K := 0 to High(NewOrder[AOrder].Para.EndPlaces) do
    begin
      From := Gather(AOrder, From, NewOrder[AOrder].Para.EndPlaces[K].Col);
      PlaceEndnoteRun(NewOrder, Pending, PS, False);
      Pending := nil;
    end;
    Gather(AOrder, From, MaxInt);
  end;

begin
  Inc(FStamp);
  FRelaid := 0;
  FPlaced := 0;
  FNoteNo := 0;
  FEndNo := 0;
  FFloat := Default(TFloatCarry);
  FEnds := nil;
  Pending := nil;
  ResetListCounters(FListNo);
  FHFElems := nil;
  FDecorCache.Clear;
  State := DefaultFormattingState(FDoc.Defaults);
  PS := Default(TPageState);
  PS.Page := 0;
  PS.Y := 0;
  PS.Force := False;
  PS.HasSetup := False;
  PS.Setup := FDoc.Defaults.PageSetup;
  Top := 0;
  NewOrder := nil;
  SetLength(NewOrder, FDoc.ParagraphCount);

  for I := 0 to FDoc.ParagraphCount - 1 do
  begin
    P := FDoc.Paragraphs[I];
    Key := IntToStr(P.ID);
    E := TLayoutEntry(FCache.Find(Key));
    Reuse := (E <> nil) and (E.Revision = P.Revision) and
      (E.DefaultsRevision = FDoc.DefaultsRevision) and
      (E.StylesRevision = FDoc.StylesRevision) and
      (Abs(E.LayoutWidth - FWidth) < 1e-9) and (E.UsePageSetup = FUsePageSetup) and
      (Abs(E.UnitsPerPoint - FUnitsPerPoint) < 1e-9) and
      LayoutStateEquals(E.StartState, State) and (E.StartNote = FNoteNo) and
      (E.StartEnd = FEndNo) and FloatCarryEquals(E.StartFloat, FFloat) and
      (E.FootStyle = FDoc.FootnoteStyle) and
      (E.EndStyle = FDoc.EndnoteStyle) and
      NoteSeparatorEqual(E.NoteSep, FDoc.NoteSeparator) and
      ListCountersEqual(E.StartList, FListNo);
    if Reuse then
    begin
      State := E.EndState;
      FNoteNo := E.EndNote;
      FEndNo := E.EndEnd;
      FFloat := E.EndFloat;
      FListNo := E.EndList;
    end
    else
    begin
      if E = nil then
      begin
        E := TLayoutEntry.Create;
        E.ID := P.ID;
        FCache.Add(Key, E);
      end;
      E.StartState := State;
      E.ClearNotes;
      E.StartNote := FNoteNo;
      E.StartEnd := FEndNo;
      E.StartFloat := FFloat;
      E.StartList := FListNo;
      BuildParagraph(P, State, E.Para);
      EndParagraph(State);
      E.EndNote := FNoteNo;
      E.EndEnd := FEndNo;
      E.EndFloat := FFloat;
      E.FootStyle := FDoc.FootnoteStyle;
      E.NoteSep := FDoc.NoteSeparator;
      E.EndStyle := FDoc.EndnoteStyle;
      E.EndList := FListNo;
      E.EndState := State;
      E.Revision := P.Revision;
      E.DefaultsRevision := FDoc.DefaultsRevision;
      E.StylesRevision := FDoc.StylesRevision;
      E.LayoutWidth := FWidth;
      E.UsePageSetup := FUsePageSetup;
      E.UnitsPerPoint := FUnitsPerPoint;
      E.Placed := False;
      Inc(FRelaid);
    end;
    E.Stamp := FStamp;
    for Idx := 0 to High(E.Para.HFCodes) do
      if not E.Para.HFCodes[Idx].IsSupp then
      begin
        SetLength(FHFElems, Length(FHFElems) + 1);
        FHFElems[High(FHFElems)] := E.Para.HFCodes[Idx].Element;
      end;
    if I > 0 then
      Top := Top + E.Para.SpaceBefore;
    E.Para.Top := Top;
    Top := Top + E.Para.Height + E.Para.SpaceAfter + FParaGap;
    NewOrder[I] := E;
  end;

  { How tall the protected run is that each paragraph starts with, counting
    on into the paragraphs after it while it lasts (block protect). }
  Keep := nil;
  SetLength(Keep, Length(NewOrder) + 1);
  Keep[Length(NewOrder)] := 0;
  for I := High(NewOrder) downto 0 do
    Keep[I] := LeadingKeep(NewOrder[I].Para, Keep[I + 1], NextBefore(NewOrder, I));

  { How far down from a paragraph's first line its floating pictures and
    every line tied to them reach, counting on into the paragraphs after it
    while their lines are tied (the region that is kept in one column), and
    the room the footnotes of those lines need. }
  Reach := nil;
  ReachNotes := nil;
  SetLength(Reach, Length(NewOrder));
  SetLength(ReachNotes, Length(NewOrder));
  for I := 0 to High(NewOrder) do
  begin
    Reach[I] := 0;
    ReachNotes[I] := 0;
    Head := @NewOrder[I].Para;
    if (Length(Head^.Floats) = 0) or Head^.InTable or
      ((Length(Head^.Lines) > 0) and Head^.Lines[0].Tied) then
      Continue;
    J := I;
    repeat
      LP := @NewOrder[J].Para;
      Off := LP^.Top - Head^.Top;
      for Idx := 0 to High(LP^.Floats) do
        Reach[I] := Max(Reach[I], Off + LP^.Floats[Idx].Top + LP^.Floats[Idx].H);
      for Idx := 0 to High(LP^.Lines) do
        if LP^.Lines[Idx].Tied or ((J = I) and (Idx = 0)) then
        begin
          Reach[I] := Max(Reach[I], Off + LP^.Lines[Idx].Top + LP^.Lines[Idx].Height);
          ReachNotes[I] := ReachNotes[I] + LP^.Lines[Idx].NoteH;
        end;
      Inc(J);
    until (J > High(NewOrder)) or NewOrder[J].Para.InTable or
      (Length(NewOrder[J].Para.Lines) = 0) or not NewOrder[J].Para.Lines[0].Tied;
  end;

  Paged := FUsePageSetup or (FPageHeight > 0.5);
  BlockStart := -1;
  PrevCols := NoColumns;
  FRules := nil;
  RowNo := 0;
  I := 0;
  while I <= High(NewOrder) do
  begin
    E := NewOrder[I];
    { Where columns end, balanced ones are evened out first. }
    if Paged then
      Cols := E.Para.Columns
    else
      Cols := NoColumns;
    if not ColumnDefEquals(Cols, PrevCols) then
    begin
      if (BlockStart >= 0) and PrevCols.Balanced then
        BalanceColumns(NewOrder, BlockStart, I - 1, PS);
      if Cols.Count > 1 then
        BlockStart := I
      else
        BlockStart := -1;
      PrevCols := Cols;
    end;
    { A table row: its cells are placed side by side, every time (a change
      in one cell moves the others' row). }
    if E.Para.InTable then
    begin
      J := I + 1;
      while (J <= High(NewOrder)) and NewOrder[J].Para.InTable and
        not NewOrder[J].Para.TblRowStart do
        Inc(J);
      for Idx := I to J - 1 do
        NewOrder[Idx].Para.TblRow := RowNo;
      Inc(RowNo);
      PlaceRow(NewOrder, I, J - 1, PS, (J > High(NewOrder)) or not NewOrder[J].Para.InTable or
        NewOrder[J].Para.TblNew);
      for Idx := I to J - 1 do
      begin
        NewOrder[Idx].Placed := False;
        Gather(Idx, 0, MaxInt);       { placement codes in tables are not kept }
      end;
      Inc(FPlaced, J - I);
      I := J;
      Continue;
    end;
    { Place on pages: again only if this paragraph is new or changed, it now
      starts at a different page position, or a protected run it ends with
      now goes on differently into the next paragraph. }
    if (not E.Placed) or (not PageStateEquals(E.StartPS, PS)) or
      (Abs(E.PlacedPageHeight - FPageHeight) > 0.001) or (Abs(E.PlacedGap - FParaGap) > 0.001) or
      (Abs(E.PlacedNextKeep - Keep[I + 1]) > 0.001) or
      (Abs(E.PlacedReach - (Reach[I] + ReachNotes[I])) > 0.001) then
    begin
      E.StartPS := PS;
      PlaceParagraph(E, PS, Keep[I + 1], NextBefore(NewOrder, I), Reach[I], ReachNotes[I]);
      if Paged then
        PrintPlaced(I)
      else
        Gather(I, 0, MaxInt);
      E.EndPS := PS;
      E.Placed := True;
      E.PlacedPageHeight := FPageHeight;
      E.PlacedGap := FParaGap;
      E.PlacedNextKeep := Keep[I + 1];
      E.PlacedReach := Reach[I] + ReachNotes[I];
      Inc(FPlaced);
    end
    else
    begin
      PS := E.EndPS;
      Gather(I, 0, MaxInt);           { (it has no placement code) }
    end;
    { Balancing moves lines after the paragraph was placed, depending on
      what follows: place balanced columns afresh every time.  So is a
      paragraph that prints endnotes: they come from the paragraphs before. }
    if ((Cols.Count > 1) and Cols.Balanced) or (Length(E.Para.EndPlaces) > 0) then
      E.Placed := False;
    Inc(I);
  end;
  if (BlockStart >= 0) and PrevCols.Balanced then
    BalanceColumns(NewOrder, BlockStart, High(NewOrder), PS);

  { Drop entries of paragraphs that no longer exist. }
  for I := 0 to High(FOrder) do
    if FOrder[I].Stamp <> FStamp then
    begin
      Idx := FCache.FindIndexOf(IntToStr(FOrder[I].ID));
      if Idx >= 0 then
        FCache.Delete(Idx);
      FOrder[I].Free;
    end;
  FOrder := NewOrder;
  FTotalHeight := Top;
  { Without pages the lines lie one after another, except where table cells
    stand side by side: take the positions from the placement. }
  if not Paged then
  begin
    for I := 0 to High(FOrder) do
      if Length(FOrder[I].Para.Lines) > 0 then
        FOrder[I].Para.Top := FOrder[I].Para.Lines[0].PageY - FOrder[I].Para.Lines[0].Top;
    FTotalHeight := PS.Y;
  end;
  if Length(FOrder) > 0 then
    FPageCount := FOrder[High(FOrder)].EndPS.Page + 1
  else
    FPageCount := 1;

  { Geometry of every page, from the paper of the paragraphs on it. }
  FGeoms := nil;
  SetLength(FGeoms, FPageCount);
  for I := 0 to FPageCount - 1 do
    if FUsePageSetup then
      FGeoms[I] := GeometryFor(FDoc.Defaults.PageSetup)
    else
    begin
      FGeoms[I] := GeometryFor(FDoc.Defaults.PageSetup);
      FGeoms[I].TextWidth := FWidth;
      FGeoms[I].TextHeight := FPageHeight;
    end;
  if FUsePageSetup then
  begin
    Covered := nil;
    SetLength(Covered, FPageCount);
    for I := 0 to High(FOrder) do
      for Pg := FOrder[I].Para.FirstPage to FOrder[I].Para.LastPage do
        if (Pg >= 0) and (Pg < FPageCount) then
        begin
          FGeoms[Pg] := GeometryFor(FOrder[I].Para.Setup);
          Covered[Pg] := True;
        end;
    { A page of endnotes alone has the paper of the page before. }
    for Pg := 1 to FPageCount - 1 do
      if not Covered[Pg] then
        FGeoms[Pg] := FGeoms[Pg - 1];
  end;
  BuildPageInfo;
  { The endnotes no placement code printed go after the text. }
  if Paged then
    PlaceEndnoteRun(FOrder, Pending, PS, True);
end;

{ ---- pagination ---- }

{ Puts a placed line into column ACol (left edge AColX): its X and its
  marker move with it. }
procedure SetLineColumn(var L: TLayoutLine; ACol: Integer; AColX: Double);
begin
  L.X := L.X - L.ColX + AColX;
  if L.Marker <> '' then
    L.MarkerX := L.MarkerX - L.ColX + AColX;
  L.ColX := AColX;
  L.Col := ACol;
end;

{ Balanced columns: the lines of paragraphs AFrom..ATo on the page S is on
  (the last page of the columns) are spread over the columns as evenly as
  they go, and S goes on below the tallest.  Not done when a column break or
  a forced page stands there: the writer has placed the columns. }
procedure TDocumentLayout.BalanceColumns(const AOrder: TLayoutEntryArray;
  AFrom, ATo: Integer; var S: TPageState);
const
  Eps = 0.001;
type
  TBalItem = record
    Para, Line: Integer;
    H, Gap: Double;
    Need: Double;            { H, or how far its floating pictures reach }
    Tied: Boolean;           { no column may start here }
  end;
var
  Items: array of TBalItem;
  Cols: array of Integer;
  Ys: array of Double;
  PI, LI, K, N, C, Q: Integer;
  Lim, Total, Avail, MaxH, Over, MinOver, Y, Bottom, ColX: Double;
  En: TLayoutEntry;
  Ok: Boolean;
  Prev: TLayoutLine;
begin
  N := S.Cols.Count;
  if (N <= 1) or S.Force or S.ForceCol then
    Exit;
  Items := nil;
  for PI := AFrom to ATo do
  begin
    En := AOrder[PI];
    for LI := 0 to High(En.Para.Lines) do
      if En.Para.Lines[LI].Page = S.Page then
      begin
        if En.Para.Lines[LI].ColBreakBefore or En.Para.Lines[LI].PageBreakBefore then
          Exit;
        K := Length(Items);
        SetLength(Items, K + 1);
        Items[K].Para := PI;
        Items[K].Line := LI;
        Items[K].H := En.Para.Lines[LI].Height;
        Items[K].Gap := 0;
        Items[K].Tied := En.Para.Lines[LI].Tied;
        Items[K].Need := Items[K].H;
        if LI = 0 then
          for Q := 0 to High(En.Para.Floats) do
            Items[K].Need := Max(Items[K].Need, En.Para.Floats[Q].Top + En.Para.Floats[Q].H);
        if K > 0 then
        begin
          Prev := AOrder[Items[K - 1].Para].Para.Lines[Items[K - 1].Line];
          if Prev.Col = En.Para.Lines[LI].Col then
            Items[K].Gap := Max(0.0, En.Para.Lines[LI].PageY - (Prev.PageY + Prev.Height))
          else if Items[K - 1].Para <> PI then
            Items[K].Gap := AOrder[Items[K - 1].Para].Para.SpaceAfter + FParaGap +
              En.Para.SpaceBefore;
        end;
      end;
  end;
  if Length(Items) = 0 then
    Exit;
  Total := 0;
  MaxH := 0;
  for K := 0 to High(Items) do
  begin
    Total := Total + Items[K].H + Items[K].Gap;
    MaxH := Max(MaxH, Items[K].Need);
  end;
  { The room the columns had: down to the footnotes and footer. }
  Bottom := 0;
  for K := 0 to High(Items) do
  begin
    Prev := AOrder[Items[K].Para].Para.Lines[Items[K].Line];
    Bottom := Max(Bottom, Prev.PageY + Prev.Height);
  end;
  Avail := Max(Bottom, S.ColMaxY) - S.ColTop;
  Lim := Max(Total / N, MaxH);
  Cols := nil;
  Ys := nil;
  SetLength(Cols, Length(Items));
  SetLength(Ys, Length(Items));
  repeat
    { Fill the columns to Lim; on failure raise Lim by the least overflow.
      A line tied to a floating picture stays in its column, and the
      picture must fit in the column it starts in. }
    C := 0;
    Y := 0;
    Ok := True;
    MinOver := 1e30;
    for K := 0 to High(Items) do
    begin
      if Y <= Eps then
        Ys[K] := 0
      else if Y + Items[K].Gap + Items[K].Need > Lim + Eps then
      begin
        Over := Y + Items[K].Gap + Items[K].Need - Lim;
        if Over < MinOver then
          MinOver := Over;
        if Items[K].Tied then
        begin
          Ok := False;
          Break;
        end;
        Inc(C);
        Ys[K] := 0;
        if C >= N then
        begin
          Ok := False;
          Break;
        end;
      end
      else
        Ys[K] := Y + Items[K].Gap;
      if Ys[K] + Items[K].Need > Lim + Eps then
      begin
        Over := Ys[K] + Items[K].Need - Lim;
        if Over < MinOver then
          MinOver := Over;
        Ok := False;
        Break;
      end;
      Cols[K] := C;
      Y := Ys[K] + Items[K].H;
    end;
    if not Ok then
    begin
      if (MinOver >= 1e29) or (Lim + MinOver > Avail + Eps) then
        Exit;                    { cannot do better than as placed }
      Lim := Lim + Max(MinOver, Eps);
    end;
  until Ok;
  MaxH := 0;
  for K := 0 to High(Items) do
  begin
    En := AOrder[Items[K].Para];
    Q := Items[K].Line;
    ColX := Cols[K] * (En.Para.ColW + En.Para.Columns.Gap * FUnitsPerPoint);
    if En.Para.InTable then
      ColX := ColX + En.Para.CellX + En.Para.CellPad;
    En.Para.Lines[Q].PageY := S.ColTop + Ys[K];
    SetLineColumn(En.Para.Lines[Q], Cols[K], ColX);
    MaxH := Max(MaxH, Ys[K] + Items[K].Need);
  end;
  S.Y := S.ColTop + MaxH + AOrder[ATo].Para.SpaceAfter + FParaGap;
  S.ColMaxY := S.Y;
  S.Col := N - 1;
end;

procedure TDocumentLayout.PlaceParagraph(E: TLayoutEntry; var S: TPageState;
  ANextKeep, ANextBefore: Double; AFloatReach: Double; AFloatNotes: Double);
const
  Eps = 0.001;
var
  Paged: Boolean;
  PH, Used, NotesUsed, LN, Block, U: Double;
  N, I, J, K, Rem, R: Integer;
  ForcedStop, StopCol: Boolean;
  NewCols: TColumnDef;
  CellOff: Double;
  FloatNeed, NotesNeed: Double;

  { The protected run starting at line A: its height, when it fits on a page
    at all (a run taller than a page is laid out as if not protected). }
  function RunFits(A: Integer; out AHeight: Double): Boolean;
  begin
    AHeight := RunHeight(E.Para, A, ANextKeep, ANextBefore);
    Result := AHeight <= PH - S.Top - S.Bottom + Eps;
  end;

  { Something already stands in the column being filled (headers do not
    count). }
  function HasContent: Boolean;
  begin
    Result := S.Y > S.ColTop + Eps;
  end;

  { Something already stands on the page. }
  function PageHasContent: Boolean;
  begin
    Result := HasContent or (S.Col > 0) or (S.ColTop > S.Top + Eps);
  end;

  procedure PageTopBottom;
  begin
    StateTopBottom(S, Paged);
  end;

  { Text and columns start at the top of the (empty) page. }
  procedure AtPageTop;
  begin
    S.Y := S.Top;
    S.Col := 0;
    S.ColTop := S.Top;
    S.ColMaxY := S.Top;
  end;

  procedure NewPage;
  begin
    StateNewPage(S, Paged);
  end;

  procedure NextColumn;
  begin
    StateNextColumn(S, Paged);
  end;

  { Header and footer codes on a line: for this page when nothing stands on
    it yet, otherwise from the next page. }
  procedure ApplyCodes(ALine: Integer; ANow: Boolean);
  var
    C: Integer;
    Any: Boolean;
  begin
    Any := False;
    for C := 0 to High(E.Para.HFCodes) do
      if E.Para.HFCodes[C].Line = ALine then
      begin
        Any := True;
        if E.Para.HFCodes[C].IsSupp then
        begin
          if ANow then
            S.Supp := S.Supp + E.Para.HFCodes[C].Supp
          else
            S.PendSupp := S.PendSupp + E.Para.HFCodes[C].Supp;
        end
        else if ANow then
          S.HF[E.Para.HFCodes[C].Which] := E.Para.HFCodes[C].Slot
        else
        begin
          S.Pend[E.Para.HFCodes[C].Which] := E.Para.HFCodes[C].Slot;
          S.HasPend[E.Para.HFCodes[C].Which] := True;
        end;
      end;
    if Any and ANow then
    begin
      PageTopBottom;
      AtPageTop;
    end;
  end;

  procedure NotePageStart;
  var
    Q: Integer;
  begin
    Q := Length(E.PageStarts);
    if (Q = 0) or (E.PageStarts[Q - 1].Page <> S.Page) then
    begin
      SetLength(E.PageStarts, Q + 1);
      Inc(Q);
    end;
    E.PageStarts[Q - 1].Page := S.Page;
    E.PageStarts[Q - 1].HF := S.HF;
    E.PageStarts[Q - 1].Supp := S.Supp;
    E.PageStarts[Q - 1].Top := S.Top;
    E.PageStarts[Q - 1].Bottom := S.Bottom;
  end;

  procedure PlaceLines(AFirst, ACount: Integer);
  var
    Q: Integer;
  begin
    for Q := AFirst to AFirst + ACount - 1 do
    begin
      if (Q <> AFirst) or PageHasContent then
        ApplyCodes(Q, False);
      if not PageHasContent then
        NotePageStart;
      E.Para.Lines[Q].Page := S.Page;
      E.Para.Lines[Q].PageY := S.Y;
      if S.Cols.Count > 1 then
        SetLineColumn(E.Para.Lines[Q], S.Col,
          S.Col * (E.Para.ColW + E.Para.Columns.Gap * U) + CellOff)
      else
        SetLineColumn(E.Para.Lines[Q], 0, CellOff);
      S.Y := S.Y + E.Para.Lines[Q].Height;
      if Paged and (E.Para.Lines[Q].NoteH > 0) then
      begin
        if S.NoteH <= 0 then
          S.NoteH := NoteSepRoom;
        S.NoteH := S.NoteH + E.Para.Lines[Q].NoteH;
      end;
    end;
  end;

begin
  U := FUnitsPerPoint;
  E.PageStarts := nil;
  if E.Para.InTable then
    CellOff := E.Para.CellX + E.Para.CellPad
  else
    CellOff := 0;
  if FUsePageSetup then
  begin
    Paged := True;
    PH := GeometryFor(E.Para.Setup).TextHeight;
    { A different paper starts a new page (a new section). }
    if S.HasSetup and not PageSetupEquals(S.Setup, E.Para.Setup) and PageHasContent then
      NewPage;
    S.Setup := E.Para.Setup;
    S.HasSetup := True;
  end
  else
  begin
    Paged := FPageHeight > 0.5;
    if Paged then PH := FPageHeight else PH := 1e15;
  end;
  if Paged and S.Force and PageHasContent then
    NewPage;
  S.Force := False;
  { A change of columns: the text so far goes on below the longest column,
    and the new columns start there. }
  if Paged then
    NewCols := E.Para.Columns
  else
    NewCols := NoColumns;
  if not ColumnDefEquals(S.Cols, NewCols) then
  begin
    if S.Cols.Count > 1 then
      S.Y := Max(S.Y, S.ColMaxY);
    S.Cols := NewCols;
    S.Col := 0;
    S.ForceCol := False;
    if NewCols.Count > 1 then
      S.ColTop := S.Y
    else
      S.ColTop := S.Top;
    S.ColMaxY := S.Y;
  end;
  if Paged and S.ForceCol and HasContent then
    NextColumn;
  S.ForceCol := False;
  { Space before the paragraph; none at the top of a page or column. }
  if HasContent then
    S.Y := S.Y + E.Para.SpaceBefore;
  N := Length(E.Para.Lines);
  { How far down the paragraph's floating pictures reach. }
  FloatNeed := 0;
  for I := 0 to High(E.Para.Floats) do
    FloatNeed := Max(FloatNeed, E.Para.Floats[I].Top + E.Para.Floats[I].H);
  I := 0;
  while I < N do
  begin
    if Paged and E.Para.Lines[I].PageBreakBefore and PageHasContent then
      NewPage;
    if Paged and E.Para.Lines[I].ColBreakBefore and HasContent then
      NextColumn;
    { Block protect: a protected run that starts here and fits on a page but
      not in what is left of this column starts in the next one. }
    if Paged and HasContent and E.Para.Lines[I].Protected and not E.Para.Lines[I].Tied and
      ((I = 0) or not E.Para.Lines[I - 1].Protected) and RunFits(I, LN) and
      (S.Y + LN > PH - S.Bottom - Max(0.0, S.NoteH) + Eps) then
    begin
      NextColumn;
      Continue;
    end;
    { A floating picture is never cut, nor the lines beside it parted from
      it: its paragraph starts in the next column when the pictures and the
      lines tied to them (on into the paragraphs after, with their notes) do
      not fit in what is left of this one, and fit on a page at all. }
    NotesNeed := AFloatNotes;
    if (NotesNeed > 0) and (S.NoteH <= 0) then
      NotesNeed := NotesNeed + NoteSepRoom;
    if Paged and (I = 0) and HasContent and (AFloatReach > 0) and
      (AFloatReach <= PH - S.Top - S.Bottom + Eps) and
      (S.Y + AFloatReach > PH - S.Bottom - Max(0.0, S.NoteH) - NotesNeed + Eps) then
    begin
      NextColumn;
      Continue;
    end;
    if not PageHasContent then
      ApplyCodes(I, True);
    { How many of the remaining lines fit in this column, with their notes? }
    K := 0;
    Used := 0;
    NotesUsed := 0;
    ForcedStop := False;
    StopCol := False;
    J := I;
    while J < N do
    begin
      if (J > I) and Paged and (E.Para.Lines[J].PageBreakBefore or
        E.Para.Lines[J].ColBreakBefore) then
      begin
        ForcedStop := True;
        StopCol := E.Para.Lines[J].ColBreakBefore;
        Break;
      end;
      if Paged then
        LN := E.Para.Lines[J].NoteH
      else
        LN := 0;
      Block := S.NoteH + NotesUsed + LN;
      if (S.NoteH <= 0) and (NotesUsed + LN > 0) then
        Block := Block + NoteSepRoom;
      if S.Y + Used + E.Para.Lines[J].Height > PH - S.Bottom - Block + Eps then
        Break;
      Used := Used + E.Para.Lines[J].Height;
      NotesUsed := NotesUsed + LN;
      Inc(K);
      Inc(J);
    end;
    Rem := N - I;
    if K >= Rem then
    begin
      PlaceLines(I, K);
      I := N;
    end
    else if ForcedStop then
    begin
      PlaceLines(I, K);
      Inc(I, K);
      { The break itself is handled at the top of the loop. }
      if not HasContent then
      begin
        if StopCol then NextColumn else NewPage;
      end;
    end
    else
    begin
      { The paragraph does not fit.  A protected run is not divided: the
        column ends before it (when it fits on a page at all). }
      if (K > 0) and E.Para.Lines[I + K - 1].Protected and E.Para.Lines[I + K].Protected then
      begin
        R := I + K - 1;
        while (R > I) and E.Para.Lines[R - 1].Protected do
          Dec(R);
        if (R > I) and RunFits(R, LN) and not E.Para.Lines[R].Tied then
          K := R - I;
      end;
      { Decide how many lines stay here.  A line tied to a floating picture
        is not moved away from it: a lone first or last line is let be. }
      if HasContent then
      begin
        if (I = 0) and ((Rem <= 3) or (K < 2)) and ((K = 0) or not E.Para.Lines[0].Tied) then
        begin
          NextColumn;            { keep it together, or avoid a lone first line }
          Continue;
        end;
        if (Rem - K < 2) and not ((Rem >= 2) and E.Para.Lines[I + Rem - 2].Tied) then
        begin
          K := Rem - 2;          { avoid a lone last line in the next column }
          if (K < 1) or ((I = 0) and (K < 2)) then
          begin
            NextColumn;
            Continue;
          end;
        end;
      end
      else
      begin
        if (K < 1) and PageHasContent then
        begin
          NextColumn;            { columns that start low on a page: try further on }
          Continue;
        end;
        if K < 1 then
          K := 1;                { a line taller than a page still goes somewhere }
        if (Rem - K = 1) and (K >= 3) and not E.Para.Lines[I + K - 1].Tied then
          Dec(K);
      end;
      PlaceLines(I, K);
      Inc(I, K);
      if I < N then
        NextColumn;            { the rest continues in the next column }
    end;
  end;
  if N > 0 then
  begin
    E.Para.FirstPage := E.Para.Lines[0].Page;
    E.Para.LastPage := E.Para.Lines[N - 1].Page;
    { Tables and endnotes below go under the paragraph's floating pictures
      (when the column it started in is still the one being filled). }
    if (FloatNeed > 0) and (E.Para.Lines[0].Page = S.Page) and (E.Para.Lines[0].Col = S.Col) then
      S.FloatBottom := Max(S.FloatBottom, E.Para.Lines[0].PageY + FloatNeed + FloatGapPt * U);
  end;
  S.Y := S.Y + E.Para.SpaceAfter + FParaGap;
  if Paged and E.Para.PageBreakAfter then
    S.Force := True;
  if Paged and E.Para.ColBreakAfter then
  begin
    if S.Cols.Count > 1 then
      S.ForceCol := True
    else
      S.Force := True;           { outside columns a column break is a page break }
  end;
end;

{ ---- comparison (tests) ---- }

function LayoutsEqual(A, B: TDocumentLayout): Boolean;
var
  PI, LI, FI: Integer;
  PA, PB: TLayoutParagraph;
  LA, LB: TLayoutLine;
  FA, FB: TLayoutFragment;

  function Near(X, Y: Double): Boolean;
  begin
    Result := Abs(X - Y) < 1e-6;
  end;

begin
  Result := False;
  if (A.ParagraphCount <> B.ParagraphCount) or (A.PageCount <> B.PageCount) or
    not Near(A.TotalHeight, B.TotalHeight) then
    Exit;
  for PI := 0 to A.PageCount - 1 do
    if not (Near(A.PageGeometry(PI).TextWidth, B.PageGeometry(PI).TextWidth) and
      Near(A.PageGeometry(PI).TextHeight, B.PageGeometry(PI).TextHeight)) then
      Exit;
  for PI := 0 to A.ParagraphCount - 1 do
  begin
    PA := A.Paragraphs[PI];
    PB := B.Paragraphs[PI];
    if (PA.RTL <> PB.RTL) or (PA.Cols <> PB.Cols) or (not Near(PA.Top, PB.Top)) or
      (not Near(PA.Height, PB.Height)) or (PA.FirstPage <> PB.FirstPage) or
      (PA.LastPage <> PB.LastPage) or (PA.PageBreakAfter <> PB.PageBreakAfter) or
      (PA.ColBreakAfter <> PB.ColBreakAfter) or not ColumnDefEquals(PA.Columns, PB.Columns) or
      (not Near(PA.SpaceBefore, PB.SpaceBefore)) or (not Near(PA.SpaceAfter, PB.SpaceAfter)) or
      not PageSetupEquals(PA.Setup, PB.Setup) or
      (Length(PA.Lines) <> Length(PB.Lines)) or (Length(PA.Floats) <> Length(PB.Floats)) then
      Exit;
    for LI := 0 to High(PA.Floats) do
      if (PA.Floats[LI].Right <> PB.Floats[LI].Right) or not Near(PA.Floats[LI].Top, PB.Floats[LI].Top) or
        not Near(PA.Floats[LI].W, PB.Floats[LI].W) or not Near(PA.Floats[LI].H, PB.Floats[LI].H) then
        Exit;
    for LI := 0 to High(PA.Lines) do
    begin
      LA := PA.Lines[LI];
      LB := PB.Lines[LI];
      if (LA.StartCol <> LB.StartCol) or (LA.EndCol <> LB.EndCol) or
        (LA.Page <> LB.Page) or (LA.PageBreakBefore <> LB.PageBreakBefore) or
        (LA.ColBreakBefore <> LB.ColBreakBefore) or (LA.Col <> LB.Col) or
        (not Near(LA.ColX, LB.ColX)) or (not Near(LA.ColW, LB.ColW)) or
        (LA.TrailingSpaces <> LB.TrailingSpaces) or (not Near(LA.PageY, LB.PageY)) or
        (not Near(LA.Top, LB.Top)) or (not Near(LA.Height, LB.Height)) or
        (not Near(LA.X, LB.X)) or (not Near(LA.NoteH, LB.NoteH)) or
        (LA.Marker <> LB.Marker) or (not Near(LA.MarkerX, LB.MarkerX)) or
        (Length(LA.Fragments) <> Length(LB.Fragments)) then
        Exit;
      for FI := 0 to High(LA.Fragments) do
      begin
        FA := LA.Fragments[FI];
        FB := LB.Fragments[FI];
        if (FA.Element <> FB.Element) or (FA.StartCol <> FB.StartCol) or
          (FA.Len <> FB.Len) or (FA.Level <> FB.Level) or (FA.Text <> FB.Text) or
          (FA.Leader <> FB.Leader) or (FA.Mark <> FB.Mark) or
          (not Near(FA.X, FB.X)) or (not Near(FA.Width, FB.Width)) or
          not FontsEqual(FA.Font, FB.Font) then
          Exit;
      end;
    end;
  end;
  Result := True;
end;

end.
