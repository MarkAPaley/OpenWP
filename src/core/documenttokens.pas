unit DocumentTokens;

{ Inline elements: the ordered sequence of text and formatting instructions
  inside a paragraph.  They are part of the one canonical document model
  (see the Design Specification, sections 5 and 6); Reveal Codes simply
  displays them.

  Three kinds of formatting instruction exist (specification section 7.1):
    1. Paired toggles          Bold, Italic, Underline (ON / OFF)
    2. Value-setting codes     font family, font size, language, direction
    3. Structural-scope codes  (paragraph and section properties; they are
                                not inline elements and arrive with sections)

  Each element carries an ID that is unique within its document.  IDs are
  runtime identities used by undo and by "where did this come from"
  explanations; they are not stored in files. }

{$I defines.inc}

interface

uses
  SysUtils, Classes, WpImage;

type
  TInlineKind = (ikText, ikToggle, ikFontFamily, ikFontSize, ikLanguage,
    ikDirection, ikAlignment, ikIndent, ikSpacing, ikTabSet, ikPageSetup,
    ikPageBreak, ikImage, ikHeaderFooter, ikFootnote, ikPageNumber, ikList, ikPageNumbering,
    ikColumns, ikColumnBreak, ikTableDef, ikTableRow, ikTableCell, ikTableOff, ikStyle,
    ikEndnotePlace, ikHorzLine, ikLineHeight, ikPleading, ikUnknown);

  TToggleKind = (tgBold, tgItalic, tgUnderline, tgSuperscript, tgBlockProtect);

  { Paragraph alignment.  paStart is left for left-to-right paragraphs and
    right for right-to-left ones. }
  TTabKind = (tkLeft, tkCenter, tkRight, tkDecimal);
  TTabStop = record
    Pos: Double;
    Kind: TTabKind;
    Leader: Boolean;           { dots fill the space before the stop }
  end;
  TTabStopArray = array of TTabStop;
  TTabSet = record
    Stops: TTabStopArray;
    RepeatEvery: Double;       { 0 for none }
  end;

  TParagraphAlign = (paStart, paLeft, paCenter, paRight, paJustify);

  { Bulleted and numbered lists and outlines.  lsNone ends a list; lsBody is
    body text inside a list: indented to its level, with no marker, and it
    leaves the numbering alone. }
  TListStyle = (lsNone, lsBullet, lsNumber, lsBody);

  { How numbered items are numbered, after WordPerfect's outline styles:
    Paragraph 1. a. i. (1) (a) (i) 1) a) i), Outline I. A. 1. a. (1) (a) i)
    a) 1), Legal 1 1.1 1.1.1 and so on. }
  TNumberScheme = (nsParagraph, nsOutline, nsLegal);

  { Paper and margins in points (1/72 inch).  Width and Height are as the
    paper sits (a landscape page has Width > Height). }
  TPageSetup = record
    Width, Height: Double;
    MarginLeft, MarginRight, MarginTop, MarginBottom: Double;
  end;

  { Newspaper columns: Count columns (1 for none) with Gap points between
    them.  Balanced columns end level with each other where the columns end
    (at a change of columns or at the end of the document). }
  TColumnDef = record
    Count: Integer;
    Gap: Double;
    Balanced: Boolean;
  end;

  { The ruled lines on the sides of a table cell. }
  TCellSide = (csLeft, csTop, csRight, csBottom);
  TCellSides = set of TCellSide;

  { A table's columns, after WordPerfect's [Tbl Def]: the width of each
    column in points (none: no table), and the lines every cell has unless
    its [CELL] code says otherwise.  Widths is never changed in place: make
    a new array (a copy of the record shares it). }
  TTableDef = record
    Widths: array of Double;
    Lines: TCellSides;
  end;

  TTextDirection = (tdLTR, tdRTL);

  { Absolute sizes are points; relative sizes are percent of the document's
    base size.  The mode is always preserved, never silently flattened. }
  TFontSizeMode = (fsmAbsolute, fsmRelative);

  TFontSize = record
    Mode: TFontSizeMode;
    Value: Double;
  end;

  { Base class for everything that can appear in a paragraph. }
  TInlineElement = class
  private
    FID: QWord;

  public
    { Independent copy with the same ID (used by undo).  Assign a new ID
      before inserting a copy into a document as new content. }
    function Clone: TInlineElement; virtual; abstract;
    { Label shown by Reveal Codes, for example "BOLD ON" or "SIZE:150%". }
    function CodeLabel: UnicodeString; virtual; abstract;
    { True for formatting instructions, False for text. }
    function IsCode: Boolean; virtual;
    function Kind: TInlineKind; virtual; abstract;
    property ID: QWord read FID write FID;
  end;

  TInlineElementClass = class of TInlineElement;

  TTextElement = class(TInlineElement)
  private
    FText: UnicodeString;

  public
    constructor Create(const AText: UnicodeString);
    function Clone: TInlineElement; override;
    function CodeLabel: UnicodeString; override;
    function IsCode: Boolean; override;
    function Kind: TInlineKind; override;
    property Text: UnicodeString read FText write FText;
  end;

  TToggleElement = class(TInlineElement)
  private
    FOn: Boolean;
    FToggle: TToggleKind;

  public
    constructor Create(AToggle: TToggleKind; AOn: Boolean);
    function Clone: TInlineElement; override;
    function CodeLabel: UnicodeString; override;
    function Kind: TInlineKind; override;
    property IsOn: Boolean read FOn write FOn;
    property Toggle: TToggleKind read FToggle;
  end;

  TFontFamilyElement = class(TInlineElement)
  private
    FFamily: UnicodeString;

  public
    constructor Create(const AFamily: UnicodeString);
    function Clone: TInlineElement; override;
    function CodeLabel: UnicodeString; override;
    function Kind: TInlineKind; override;
    property Family: UnicodeString read FFamily write FFamily;
  end;

  TFontSizeElement = class(TInlineElement)
  private
    FSize: TFontSize;

  public
    constructor Create(const ASize: TFontSize);
    function Clone: TInlineElement; override;
    function CodeLabel: UnicodeString; override;
    function Kind: TInlineKind; override;
    property Size: TFontSize read FSize write FSize;
  end;

  { Language tag (BCP 47, for example en-US or he-IL).  Language is a
    separate property from text direction (specification section 13.2). }
  TLanguageElement = class(TInlineElement)
  private
    FTag: UnicodeString;

  public
    constructor Create(const ATag: UnicodeString);
    function Clone: TInlineElement; override;
    function CodeLabel: UnicodeString; override;
    function Kind: TInlineKind; override;
    property Tag: UnicodeString read FTag write FTag;
  end;

  TDirectionElement = class(TInlineElement)
  private
    FDirection: TTextDirection;

  public
    constructor Create(ADirection: TTextDirection);
    function Clone: TInlineElement; override;
    function CodeLabel: UnicodeString; override;
    function Kind: TInlineKind; override;
    property Direction: TTextDirection read FDirection write FDirection;
  end;

  { Paragraph formatting codes.  Like the other codes they carry on to the
    following paragraphs until another one changes them; a code anywhere in a
    paragraph applies to the whole of that paragraph. }
  TAlignmentElement = class(TInlineElement)
  private
    FAlign: TParagraphAlign;

  public
    constructor Create(AAlign: TParagraphAlign);
    function Clone: TInlineElement; override;
    function CodeLabel: UnicodeString; override;
    function Kind: TInlineKind; override;
    property Align: TParagraphAlign read FAlign write FAlign;
  end;

  { Left and right indent from the margins and the extra first-line indent
    (negative for a hanging indent), in points. }
  TIndentElement = class(TInlineElement)
  private
    FLeft, FRight, FFirst: Double;

  public
    constructor Create(ALeft, ARight, AFirst: Double);
    function Clone: TInlineElement; override;
    function CodeLabel: UnicodeString; override;
    function Kind: TInlineKind; override;
    property First: Double read FFirst write FFirst;
    property Left: Double read FLeft write FLeft;
    property Right: Double read FRight write FRight;
  end;

  { Space before and after a paragraph in points, and the line spacing as a
    multiple of the natural line height. }
  TSpacingElement = class(TInlineElement)
  private
    FBefore, FAfter, FLine: Double;

  public
    constructor Create(ABefore, AAfter, ALine: Double);
    function Clone: TInlineElement; override;
    function CodeLabel: UnicodeString; override;
    function Kind: TInlineKind; override;
    property After: Double read FAfter write FAfter;
    property Before: Double read FBefore write FBefore;
    property Line: Double read FLine write FLine;
  end;

  { The [Line Height] code, after WordPerfect's Line Height: Fixed: every
    line of the paragraph is Height points tall whatever its fonts, before
    the line spacing multiplies it (12 points double spaced is 24).  Height
    0 is automatic: the fonts decide, as with no code.  Text taller than a
    fixed height runs into the line above, as in WordPerfect. }
  TLineHeightElement = class(TInlineElement)
  private
    FHeight: Double;
  public
    constructor Create(AHeight: Double);
    function Clone: TInlineElement; override;
    function CodeLabel: UnicodeString; override;
    function Kind: TInlineKind; override;
    property Height: Double read FHeight write FHeight;
  end;

  { The [Pleading] code: pleading paper, as courts want it, from its page on
    (as page numbering codes take effect: on its page when on the page's
    first line, otherwise from the next).  Lines numbers 1 to Lines are
    printed in the left margin, Spacing points apart from the top of the
    text area, each on the baseline a line of the document's font would
    have at that spacing; a double line runs down the page left of the text
    and a single line right of it.  Lines 0 turns pleading paper off.  Text
    sits on the numbered lines when its lines are Spacing points tall: a
    [Line Height] of half that, double spaced. }
  TPleadingElement = class(TInlineElement)
  private
    FLines: Integer;
    FSpacing: Double;

  public
    constructor Create(ALines: Integer; ASpacing: Double);
    function Clone: TInlineElement; override;
    function CodeLabel: UnicodeString; override;
    function IsOn: Boolean;
    function Kind: TInlineKind; override;
    property Lines: Integer read FLines;
    property Spacing: Double read FSpacing;
  end;

  { The [Tab Set] code: explicit stops, ascending, and optionally stops that
    repeat every RepeatEvery points after the last explicit one.  Positions
    are in points from the left edge of the text area (the start edge of a
    right-to-left paragraph).  With no stops and no repeat the paragraph uses
    the default tab interval. }
  TTabSetElement = class(TInlineElement)
  private
    FTabs: TTabSet;

  public
    constructor Create(const ATabs: TTabSet);
    function Clone: TInlineElement; override;
    function CodeLabel: UnicodeString; override;
    function Kind: TInlineKind; override;
    property Tabs: TTabSet read FTabs write FTabs;
  end;

  { The [List] code: the paragraphs from here on are items of a bulleted or
    numbered list at a level (1 is the outermost), until another list code;
    style lsNone ends the list.  The layout draws the bullet or the number in
    front of each item; numbers count up through the items of a level.
    Scheme and Start belong to numbered items only (they are 0 and
    nsParagraph otherwise).  Scheme carries on to later numbered items until
    another numbered code sets one.  Start, when above 0, makes this
    paragraph's item that number (a restart); it belongs to the paragraph the
    code is in and does not carry on. }
  TListElement = class(TInlineElement)
  private
    FLevel: Integer;
    FScheme: TNumberScheme;
    FStart: Integer;
    FStyle: TListStyle;

  public
    constructor Create(AStyle: TListStyle; ALevel: Integer; AStart: Integer = 0;
      AScheme: TNumberScheme = nsParagraph);
    function Clone: TInlineElement; override;
    function CodeLabel: UnicodeString; override;
    function Kind: TInlineKind; override;
    property Level: Integer read FLevel write FLevel;
    property Scheme: TNumberScheme read FScheme write FScheme;
    property Start: Integer read FStart write FStart;
    property Style: TListStyle read FStyle write FStyle;
  end;

  { Paper size and margins from the paragraph on.  A change starts a new
    section on a new page. }
  TPageSetupElement = class(TInlineElement)
  private
    FSetup: TPageSetup;

  public
    constructor Create(const ASetup: TPageSetup);
    function Clone: TInlineElement; override;
    function CodeLabel: UnicodeString; override;
    function Kind: TInlineKind; override;
    property Setup: TPageSetup read FSetup write FSetup;
  end;

  { A hard page break: the text after it starts on a new page.  It carries no
    formatting state. }
  TPageBreakElement = class(TInlineElement)
  public
    function Clone: TInlineElement; override;
    function CodeLabel: UnicodeString; override;
    function Kind: TInlineKind; override;
  end;

  { Where a horizontal line goes across, after WordPerfect: the whole width
    between the paragraph's indents, against the left or right indent, in
    the middle, or from a set distance from the left edge of the page. }
  TLineAlign = (laFull, laLeft, laRight, laCenter, laSet);

  { WordPerfect's line styles.  Thick and extra thick are single lines of
    those weights; thick-thin and thin-thick are a thick and a thin line
    together, the thick one above or below. }
  TLineStyle = (lnSingle, lnDouble, lnDashed, lnDotted, lnThick, lnExtraThick,
    lnThickThin, lnThinThick);

  { The options of a horizontal line, in points.  Length 0: as long as the
    room between the indents.  Thickness 0: the style's own.  SpaceAbove and
    SpaceBelow below 0: automatic (see THorzLineElement). }
  THorzLineOptions = record
    Align: TLineAlign;
    Position: Double;              { laSet: from the left edge of the page }
    Length: Double;
    Thickness: Double;
    Style: TLineStyle;
    SpaceAbove, SpaceBelow: Double;
  end;

  { The line above the footnotes at the foot of a page, after WordPerfect's
    Footnote Options > Separator, in points: where it goes across the text
    area (laLeft, laCenter, laRight; laFull for the whole width), its length
    (not for laFull) and style, the space above and below it, and the space
    between two notes.  The default is OpenWP's own from before these
    options: a 2" single line at the left, 6 points above and below, notes
    4 points apart.  A setting of the whole document. }
  TNoteSeparator = record
    Align: TLineAlign;
    Length: Double;
    Style: TLineStyle;
    SpaceAbove, SpaceBelow: Double;
    NoteSpacing: Double;
  end;

  { A horizontal line under its paragraph, after WordPerfect's Graphics >
    Horizontal Line.  By default it goes from the left indent to the right
    one (margin to margin unless the paragraph is indented; the width of the
    column or table cell it is in).  In a paragraph with no text the line
    runs through the middle of its empty line, so a line on its own is an
    empty paragraph holding this code; under text it takes half a line of
    room.  Set spacing replaces that room: the line's thickness with the
    space above and below it, under the text or in place of the empty line.
    It carries no formatting state. }
  THorzLineElement = class(TInlineElement)
  private
    FOptions: THorzLineOptions;

  public
    constructor Create; overload;
    constructor Create(const AOptions: THorzLineOptions); overload;
    function Clone: TInlineElement; override;
    function CodeLabel: UnicodeString; override;
    function Kind: TInlineKind; override;
    property Options: THorzLineOptions read FOptions write FOptions;
  end;

  { Newspaper columns from the paragraph on, after WordPerfect's [Col Def]:
    the text runs down the first column, then the next, then onto the next
    page.  A count of 1 ends columns; the text after them goes on below the
    longest column (or below all of them, level, when they are balanced). }
  TColumnsElement = class(TInlineElement)
  private
    FDef: TColumnDef;

  public
    constructor Create(const ADef: TColumnDef);
    function Clone: TInlineElement; override;
    function CodeLabel: UnicodeString; override;
    function Kind: TInlineKind; override;
    property Def: TColumnDef read FDef write FDef;
  end;

  { A hard column break: the text after it starts at the top of the next
    column (after the last column, on the next page).  Outside columns it
    acts as a page break. }
  TColumnBreakElement = class(TInlineElement)
  public
    function Clone: TInlineElement; override;
    function CodeLabel: UnicodeString; override;
    function Kind: TInlineKind; override;
  end;

  { [Endnote Placement], after WordPerfect: the endnotes referenced before
    it (and after the one before) are printed after its paragraph instead of
    at the end of the document.  With Restart the endnotes after it are
    numbered from i again. }
  TEndnotePlaceElement = class(TInlineElement)
  private
    FRestart: Boolean;

  public
    constructor Create(ARestart: Boolean);
    function Clone: TInlineElement; override;
    function CodeLabel: UnicodeString; override;
    function Kind: TInlineKind; override;
    property Restart: Boolean read FRestart;
  end;

  { Tables, after WordPerfect's codes.  The cells are ordinary paragraphs;
    these codes, at the start of a paragraph, say where a cell begins:
      [TBL DEF] starts a table (column widths, default lines);
      [ROW]     starts a row; its paragraph is in the row's first cell;
      [CELL]    starts the next cell (past the last column, a new row); it
                may give that cell its own lines, and may join it with the
                cells to its right (SPAN 2: the cell is two columns wide,
                and the next cell starts two columns on);
      [TBL OFF] ends the table: its paragraph is ordinary text again.
    A paragraph with none of them goes on in the cell before it.  The usual
    sequence is [TBL DEF][ROW][CELL]text, then [CELL]text, [ROW][CELL]text
    ..., and [TBL OFF] at the start of the text after the table. }
  TTableDefElement = class(TInlineElement)
  private
    FDef: TTableDef;

  public
    constructor Create(const ADef: TTableDef);
    function Clone: TInlineElement; override;
    function CodeLabel: UnicodeString; override;
    function Kind: TInlineKind; override;
    { For importers, before the document is in use (no undo record). }
    procedure SetLines(ALines: TCellSides);
    property Def: TTableDef read FDef;
  end;

  TTableRowElement = class(TInlineElement)
  public
    function Clone: TInlineElement; override;
    function CodeLabel: UnicodeString; override;
    function Kind: TInlineKind; override;
  end;

  TTableCellElement = class(TInlineElement)
  private
    FLines: TCellSides;
    FOwnLines: Boolean;
    FSpan: Integer;

  public
    { AOwnLines False: the cell has the table's lines.  ASpan: how many
      columns the cell takes (1 or more). }
    constructor Create(AOwnLines: Boolean; ALines: TCellSides; ASpan: Integer = 1);
    function Clone: TInlineElement; override;
    function CodeLabel: UnicodeString; override;
    function Kind: TInlineKind; override;
    { For importers, before the document is in use (no undo record). }
    procedure SetLines(AOwnLines: Boolean; ALines: TCellSides);
    property Lines: TCellSides read FLines;
    property OwnLines: Boolean read FOwnLines;
    property Span: Integer read FSpan;
  end;

  TTableOffElement = class(TInlineElement)
  public
    function Clone: TInlineElement; override;
    function CodeLabel: UnicodeString; override;
    function Kind: TInlineKind; override;
  end;

  { The current page number, drawn at the object character (U+FFFC) that
    follows it in the text.  Meant for headers and footers; in the body it
    shows "#". }
  TPageNumberElement = class(TInlineElement)
  public
    function Clone: TInlineElement; override;
    function CodeLabel: UnicodeString; override;
    function Kind: TInlineKind; override;
  end;

  { Page numbering, after WordPerfect's codes.  Each takes effect on the page
    whose first line holds it, otherwise from the next page:
      [PAGE NUMBERING: BOTTOM CENTER, ARABIC]  where the number is printed
          (in the page's margin) and how, from that page on; NONE stops it;
      [NEW PAGE NUMBER: 5]   that page is numbered 5, the next 6 ...;
      [SUPPRESS: HEADER A, PAGE NUMBER]  on that one page the parts it
          names are not printed (as WordPerfect's Suppress code): the page
          still counts, and a suppressed header or footer gives its room to
          the text.  Suppressing only the number reads [SUPPRESS PAGE
          NUMBER]. }
  TPageNumAction = (pnaFormat, pnaRestart, pnaSuppress);
  TSuppressPart = (spHeaderA, spHeaderB, spFooterA, spFooterB, spPageNumber);
  TSuppressSet = set of TSuppressPart;
  TPageNumPosition = (ppNone, ppTopLeft, ppTopCenter, ppTopRight, ppTopOutside,
    ppBottomLeft, ppBottomCenter, ppBottomRight, ppBottomOutside);
  TPageNumStyle = (psArabic, psLowerRoman, psUpperRoman, psLowerLetter, psUpperLetter);

  TPageNumberingElement = class(TInlineElement)
  private
    FAction: TPageNumAction;
    FNumber: Integer;
    FPosition: TPageNumPosition;
    FStyle: TPageNumStyle;
    FSuppress: TSuppressSet;

  public
    constructor CreateFormat(APosition: TPageNumPosition; AStyle: TPageNumStyle);
    constructor CreateRestart(ANumber: Integer);
    { An empty set suppresses the page number. }
    constructor CreateSuppress(AParts: TSuppressSet = [spPageNumber]);
    function Clone: TInlineElement; override;
    function CodeLabel: UnicodeString; override;
    function Kind: TInlineKind; override;
    property Action: TPageNumAction read FAction;
    property Number: Integer read FNumber;
    property Position: TPageNumPosition read FPosition;
    property Style: TPageNumStyle read FStyle;
    property Suppress: TSuppressSet read FSuppress;
  end;

const
  SuppressAll = [spHeaderA, spHeaderB, spFooterA, spFooterB, spPageNumber];
  { Pleading paper as most courts number it: 28 lines, 24 points apart. }
  PleadingDefaultLines = 28;
  PleadingDefaultSpacing = 24.0;
  PleadingMaxLines = 200;
  { A floating picture of width "fit" takes this share of the column (at
    most FloatMaxShare), and keeps FloatGapPt points between itself and the
    text beside and below it. }
  FloatFitShare = 0.4;
  FloatMaxShare = 0.75;
  FloatGapPt = 9;

type
  { What a picture is attached to.  A paragraph-anchored picture sits in the
    line, at its object character, and takes up room there.  A page-anchored
    one is placed on the page that holds its object character, at a position
    on that page's text area; it takes no room in the text, which runs over it
    (as with a WordPerfect graphics box that is anchored to the page).  A
    floating one stands against the left or right edge of the column (HPos),
    its top level with its paragraph's first line, and the text of that
    paragraph and those after it wraps down the other side while it lasts. }
  TImageAnchor = (iaParagraph, iaPage, iaFloat);
  TImageHPos = (ihLeft, ihCenter, ihRight);
  TImageVPos = (ivTop, ivMiddle, ivBottom);

  TImagePlacement = record
    Anchor: TImageAnchor;
    HPos: TImageHPos;      { page anchor only }
    VPos: TImageVPos;      { page anchor only }
  end;

  { A picture, anchored at the object character (U+FFFC) that follows it in
    the text.  Width is in points; 0 fits the picture: to the width of the
    text area (paragraph anchor, height in proportion, never taller than the
    page) or inside the whole text area of the page (page anchor). }
  TImageElement = class(TInlineElement)
  private
    FImage: IWpImage;
    FName: UnicodeString;
    FPlacement: TImagePlacement;
    FWidth: Double;

  public
    constructor Create(const AImage: IWpImage; AWidth: Double; const AName: UnicodeString);
    constructor CreatePlaced(const AImage: IWpImage; AWidth: Double;
      const AName: UnicodeString; const APlacement: TImagePlacement);
    function Clone: TInlineElement; override;
    function CodeLabel: UnicodeString; override;
    function Kind: TInlineKind; override;
    property Image: IWpImage read FImage;
    property Name: UnicodeString read FName write FName;
    property Placement: TImagePlacement read FPlacement write FPlacement;
    property Width: Double read FWidth write FWidth;
  end;

  { A named paragraph style: codes applied together by one [STYLE] code, for
    the rest of that paragraph only (Formatting.ApplyElement and
    EndParagraph).  It is shared by reference: the document's style list and
    every [STYLE] code that uses it hold the same object, so changing a style
    changes every paragraph that uses it.

    Id never changes and is what files store: for the built-in styles a
    fixed English word ("Heading1"), shown under Name ("Heading 1"), so that
    documents stay the same if the program's menus are ever translated. }
  IParagraphStyle = interface
    ['{65DF6FEF-D836-4EE4-915E-DFE4F90D83F9}']
    function GetId: UnicodeString;
    function GetName: UnicodeString;
    procedure SetName(const AName: UnicodeString);
    function GetBuiltin: Boolean;
    function GetCodeCount: Integer;
    function GetCode(AIndex: Integer): TInlineElement;
    { Replaces the codes with copies of ACodes (those IsStyleCode allows). }
    procedure SetCodes(const ACodes: array of TInlineElement);
    property Id: UnicodeString read GetId;
    property Name: UnicodeString read GetName write SetName;
    property Builtin: Boolean read GetBuiltin;
    property CodeCount: Integer read GetCodeCount;
    property Codes[AIndex: Integer]: TInlineElement read GetCode;
  end;

  TParagraphStyleArray = array of IParagraphStyle;

  TParagraphStyle = class(TInterfacedObject, IParagraphStyle)
  private
    FBuiltin: Boolean;
    FCodes: array of TInlineElement;
    FId, FName: UnicodeString;
    procedure ClearCodes;

  public
    constructor Create(const AId, AName: UnicodeString; ABuiltin: Boolean = False);
    function GetBuiltin: Boolean;
    function GetCode(AIndex: Integer): TInlineElement;
    function GetCodeCount: Integer;
    function GetId: UnicodeString;
    function GetName: UnicodeString;
    procedure SetCodes(const ACodes: array of TInlineElement);
    procedure SetName(const AName: UnicodeString);
    destructor Destroy; override;
  end;

  { [STYLE:Heading 1]: applies a paragraph style from here to the end of the
    paragraph; after it the formatting the style changed is as it was. }
  TStyleElement = class(TInlineElement)
  private
    FStyle: IParagraphStyle;

  public
    constructor Create(const AStyle: IParagraphStyle);
    function Clone: TInlineElement; override;
    function CodeLabel: UnicodeString; override;
    function Kind: TInlineKind; override;
    property Style: IParagraphStyle read FStyle write FStyle;
  end;

  { An element this version does not understand, kept as XML and written
    back unchanged so that documents from newer versions survive a round
    trip (specification section 17.1). }
  TUnknownElement = class(TInlineElement)
  private
    FName: UnicodeString;
    FRawXml: UnicodeString;

  public
    constructor Create(const AName, ARawXml: UnicodeString);
    function Clone: TInlineElement; override;
    function CodeLabel: UnicodeString; override;
    function Kind: TInlineKind; override;
    property Name: UnicodeString read FName;
    property RawXml: UnicodeString read FRawXml;
  end;

{ Picture placement helpers ---------------------------------------------- }

function InlinePlacement: TImagePlacement;
function PagePlacement(AH: TImageHPos; AV: TImageVPos): TImagePlacement;
function FloatPlacement(AH: TImageHPos): TImagePlacement;
function PlacementEquals(const A, B: TImagePlacement): Boolean;
function ImageHPosName(A: TImageHPos): string;
function ImageVPosName(A: TImageVPos): string;
function TryImageHPosFromName(const AName: string; out A: TImageHPos): Boolean;
function TryImageVPosFromName(const AName: string; out A: TImageVPos): Boolean;

{ Font size helpers ------------------------------------------------------ }

function AbsoluteSize(Points: Double): TFontSize;
function RelativeSize(Percent: Double): TFontSize;

{ Points for S, resolving a relative size against BasePoints. }
function ResolveFontSize(const S: TFontSize; BasePoints: Double): Double;

function FontSizeEquals(const A, B: TFontSize): Boolean;

{ Locale-independent text form: "12pt", "150%". }
function FontSizeToStr(const S: TFontSize): UnicodeString;

{ Paper and margins. }
function LetterPage: TPageSetup;
function A4Page: TPageSetup;
function LegalPage: TPageSetup;
{ The portrait page for a paper name ("letter", "a4" or "legal", in any case);
  False for any other name. }
function PaperPage(const AName: string; out ASetup: TPageSetup): Boolean;
function PageSetupEquals(const A, B: TPageSetup): Boolean;
{ True when the paper has a size and the margins leave room for text. }
function PageSetupValid(const S: TPageSetup): Boolean;
{ "Letter portrait", "A4 landscape", or the size in points. }
function PageSetupLabel(const S: TPageSetup): UnicodeString;

{ Columns. }
const
  MaxColumns = 24;
function NoColumns: TColumnDef;
function MakeColumnDef(ACount: Integer; AGap: Double; ABalanced: Boolean): TColumnDef;
function ColumnDefEquals(const A, B: TColumnDef): Boolean;
{ A count from 1 to MaxColumns and a gap that is not negative. }
function ColumnDefValid(const D: TColumnDef): Boolean;
{ "2, 0.5in" or "3, 0.25in, BALANCED" or "OFF". }
function ColumnDefLabel(const D: TColumnDef): UnicodeString;

{ Tables. }
const
  MaxTableColumns = 32;
  AllCellSides = [csLeft, csTop, csRight, csBottom];
function NoTable: TTableDef;
function MakeTableDef(const AWidths: array of Double; ALines: TCellSides): TTableDef;
{ Count columns of equal width filling ATotal points. }
function EvenTableDef(ACount: Integer; ATotal: Double; ALines: TCellSides): TTableDef;
function TableDefEquals(const A, B: TTableDef): Boolean;
{ 1 to MaxTableColumns columns, each at least 1 point wide. }
function TableDefValid(const D: TTableDef): Boolean;
function InTable(const D: TTableDef): Boolean;
{ A copy with its own Widths array. }
function CopyTableDef(const D: TTableDef): TTableDef;
{ "ALL", "NONE", or the sides as letters: "L T R B" (Reveal Codes);
  CellSidesKey gives "LTRB" for files. }
function CellSidesLabel(S: TCellSides): UnicodeString;
function CellSidesKey(S: TCellSides): UnicodeString;
function TryCellSidesFromKey(const AKey: UnicodeString; out S: TCellSides): Boolean;
{ The table codes ([TBL DEF], [ROW], [CELL], [TBL OFF]). }
function IsTableCode(AKind: TInlineKind): Boolean;

function AlignmentName(A: TParagraphAlign): UnicodeString;
function TryAlignmentFromName(const AName: UnicodeString; out A: TParagraphAlign): Boolean;

const
  MaxListLevel = 9;

{ List codes: "bullet", "number", "body" or "none" for the style;
  "paragraph", "outline" or "legal" for the numbering scheme. }
function ListStyleName(S: TListStyle): UnicodeString;
function TryListStyleFromName(const AName: UnicodeString; out S: TListStyle): Boolean;
function NumberSchemeName(S: TNumberScheme): UnicodeString;
function TryNumberSchemeFromName(const AName: UnicodeString; out S: TNumberScheme): Boolean;
{ The text form of a list code, as Reveal Codes edits it: "bullet 1",
  "number 2 legal start 5", "body 2", "none": the style, the level (default
  1), and for numbered items the scheme (default paragraph, not written) and
  a restart number. }
function ListCodeText(AStyle: TListStyle; ALevel, AStart: Integer;
  AScheme: TNumberScheme = nsParagraph): UnicodeString;
function TryParseListCode(const AText: UnicodeString; out AStyle: TListStyle;
  out ALevel, AStart: Integer; out AScheme: TNumberScheme): Boolean;

{ Codes that set a property of the whole paragraph they are in. }
function IsParagraphCode(AKind: TInlineKind): Boolean;
{ The codes a paragraph style may hold: character formatting and the
  paragraph's own formatting (not paper, columns, tables or Block Protect). }
function IsStyleCode(E: TInlineElement): Boolean;

{ Locale-independent number text: shortest form without trailing zeros. }
function FormatNumber(V: Double): UnicodeString;
{ Parses a plain decimal number with a dot. }
function TryParseNumber(const AText: UnicodeString; out V: Double): Boolean;

{ Tab sets.  Text form (the same in the Tab Set dialog, the Reveal Codes
  label and the file): stops separated by spaces or commas, each a position,
  an optional type letter L, C, R or D, and an optional "." for a dot leader,
  then optionally "every N" for repeating stops.  Examples:
    0.5" 1.5C 3R. 4.5D every 0.5"
  With AInches the numbers are decimal inches (a trailing " is allowed and
  written); otherwise they are points.  "default" or nothing means the
  default tab interval. }
function EmptyTabSet: TTabSet;
function CopyTabSet(const ATabs: TTabSet): TTabSet;
function TabSetEqual(const A, B: TTabSet): Boolean;
function TabSetIsEmpty(const ATabs: TTabSet): Boolean;
function TabSetToText(const ATabs: TTabSet; AInches: Boolean): UnicodeString;
function TryParseTabSet(const AText: UnicodeString; AInches: Boolean;
  out ATabs: TTabSet): Boolean;

{ Parses "12pt", "10.5pt", "150%" (surrounding spaces allowed; a bare number
  is taken as points).  Returns False for anything else or for sizes <= 0. }
function TryParseFontSize(const AText: UnicodeString; out S: TFontSize): Boolean;

{ A plain line: full width, single, automatic spacing. }
function DefaultLineOptions: THorzLineOptions;
function LineOptionsEqual(const A, B: THorzLineOptions): Boolean;
{ The thickness a line of AStyle has when none is set, in points. }
function StyleThickness(AStyle: TLineStyle): Double;

function DefaultNoteSeparator: TNoteSeparator;
function NoteSeparatorEqual(const A, B: TNoteSeparator): Boolean;

{ Parses a length such as 0.5, 0.5", 0.5in, 36pt, 1.27cm or 12.7mm and
  returns it in points.  A number without a unit is in inches; negative values
  are accepted (for hanging indents).  A decimal comma is read as a point
  ("2,5cm"), since a length never has thousands separators.  False for
  anything else. }
function TryParseLength(const AText: UnicodeString; out APoints: Double): Boolean;

{ Name helpers shared by Reveal Codes and serialization. }
function ToggleName(T: TToggleKind): UnicodeString;
function TryToggleFromName(const AName: UnicodeString; out T: TToggleKind): Boolean;
function DirectionName(D: TTextDirection): UnicodeString;
function TryDirectionFromName(const AName: UnicodeString; out D: TTextDirection): Boolean;


{ Page numbering names (in the file), captions (in dialogs and labels) and
  the number as printed. }
function PageNumPositionName(P: TPageNumPosition): UnicodeString;
function TryPageNumPositionFromName(const AName: UnicodeString; out P: TPageNumPosition): Boolean;
function PageNumPositionCaption(P: TPageNumPosition): UnicodeString;
function PageNumStyleName(S: TPageNumStyle): UnicodeString;
function TryPageNumStyleFromName(const AName: UnicodeString; out S: TPageNumStyle): Boolean;
function PageNumStyleCaption(S: TPageNumStyle): UnicodeString;
function PageNumStyleSample(S: TPageNumStyle): UnicodeString;
function FormatPageNumber(N: Integer; S: TPageNumStyle): UnicodeString;

{ The parts of a suppress code in the file ("header-a page-number"), and
  back (False when a name is unknown or none is given). }
function SuppressNames(AParts: TSuppressSet): UnicodeString;
function TrySuppressFromNames(const ANames: UnicodeString; out AParts: TSuppressSet): Boolean;

implementation


uses
  OwnedObjects, CoreStrings;
function A4Page: TPageSetup;
begin
  Result := LetterPage;
  Result.Width := 595.28;
  Result.Height := 841.89;
end;

function AbsoluteSize(Points: Double): TFontSize;
begin
  Result.Mode := fsmAbsolute;
  Result.Value := Points;
end;

function AlignmentName(A: TParagraphAlign): UnicodeString;
begin
  case A of
    paStart: Result := 'start';
    paLeft: Result := 'left';
    paCenter: Result := 'center';
    paRight: Result := 'right';
    paJustify: Result := 'justify';
  end;
end;

function CopyTabSet(const ATabs: TTabSet): TTabSet;
begin
  Result.Stops := Copy(ATabs.Stops);
  Result.RepeatEvery := ATabs.RepeatEvery;
end;

function DirectionName(D: TTextDirection): UnicodeString;
begin
  if D = tdRTL then Result := 'rtl' else Result := 'ltr';
end;

function EmptyTabSet: TTabSet;
begin
  Result.Stops := nil;
  Result.RepeatEvery := 0;
end;

function FontSizeEquals(const A, B: TFontSize): Boolean;
begin
  Result := (A.Mode = B.Mode) and (Abs(A.Value - B.Value) < 1e-9);
end;

function FormatNumber(V: Double): UnicodeString;
var
  FS: TFormatSettings;
begin
  FS := DefaultFormatSettings;
  FS.DecimalSeparator := '.';
  FS.ThousandSeparator := #0;
  Result := UnicodeString(FloatToStrF(V, ffGeneral, 15, 0, FS));
end;

function IsParagraphCode(AKind: TInlineKind): Boolean;
begin
  Result := AKind in [ikAlignment, ikIndent, ikSpacing, ikLineHeight, ikTabSet, ikPageSetup,
    ikList, ikColumns, ikStyle];
end;

function IsStyleCode(E: TInlineElement): Boolean;
begin
  case E.Kind of
    ikToggle: Result := TToggleElement(E).Toggle <> tgBlockProtect;
    ikFontFamily, ikFontSize, ikLanguage, ikDirection, ikAlignment, ikIndent,
    ikSpacing, ikLineHeight, ikTabSet, ikList: Result := True;
  else
    Result := False;
  end;
end;

function LegalPage: TPageSetup;
begin
  Result := LetterPage;
  Result.Height := 1008;
end;

function LetterPage: TPageSetup;
begin
  Result.Width := 612;
  Result.Height := 792;
  Result.MarginLeft := 72;
  Result.MarginRight := 72;
  Result.MarginTop := 72;
  Result.MarginBottom := 72;
end;

function ListCodeText(AStyle: TListStyle; ALevel, AStart: Integer;
  AScheme: TNumberScheme): UnicodeString;
begin
  Result := ListStyleName(AStyle);
  if AStyle = lsNone then
    Exit;
  Result := Result + ' ' + UnicodeString(IntToStr(ALevel));
  if AStyle <> lsNumber then
    Exit;
  if AScheme <> nsParagraph then
    Result := Result + ' ' + NumberSchemeName(AScheme);
  if AStart > 0 then
    Result := Result + ' start ' + UnicodeString(IntToStr(AStart));
end;

function ListStyleName(S: TListStyle): UnicodeString;
begin
  case S of
    lsBullet: Result := 'bullet';
    lsNumber: Result := 'number';
    lsBody: Result := 'body';
  else
    Result := 'none';
  end;
end;

function NumberSchemeName(S: TNumberScheme): UnicodeString;
begin
  case S of
    nsOutline: Result := 'outline';
    nsLegal: Result := 'legal';
  else
    Result := 'paragraph';
  end;
end;

function NumberToStr(V: Double): UnicodeString;
begin
  Result := FormatNumber(V);
end;

function FontSizeToStr(const S: TFontSize): UnicodeString;
begin
  if S.Mode = fsmAbsolute then
    Result := NumberToStr(S.Value) + 'pt'
  else
    Result := NumberToStr(S.Value) + '%';
end;

function PageSetupEquals(const A, B: TPageSetup): Boolean;
begin
  Result := (Abs(A.Width - B.Width) < 1e-6) and (Abs(A.Height - B.Height) < 1e-6) and
    (Abs(A.MarginLeft - B.MarginLeft) < 1e-6) and (Abs(A.MarginRight - B.MarginRight) < 1e-6) and
    (Abs(A.MarginTop - B.MarginTop) < 1e-6) and (Abs(A.MarginBottom - B.MarginBottom) < 1e-6);
end;

function PageSetupValid(const S: TPageSetup): Boolean;
begin
  Result := (S.Width > 0) and (S.Height > 0) and (S.MarginLeft >= 0) and
    (S.MarginRight >= 0) and (S.MarginTop >= 0) and (S.MarginBottom >= 0) and
    (S.MarginLeft + S.MarginRight < S.Width) and (S.MarginTop + S.MarginBottom < S.Height);
end;

function PaperPage(const AName: string; out ASetup: TPageSetup): Boolean;
var
  N: string;
begin
  N := LowerCase(Trim(AName));
  Result := True;
  if N = 'letter' then ASetup := LetterPage
  else if N = 'a4' then ASetup := A4Page
  else if N = 'legal' then ASetup := LegalPage
  else
  begin
    ASetup := LetterPage;
    Result := False;
  end;
end;

function RelativeSize(Percent: Double): TFontSize;
begin
  Result.Mode := fsmRelative;
  Result.Value := Percent;
end;

function ResolveFontSize(const S: TFontSize; BasePoints: Double): Double;
begin
  if S.Mode = fsmAbsolute then
    Result := S.Value
  else
    Result := BasePoints * S.Value / 100.0;
end;

function SameSize(AW, AH, BW, BH: Double): Boolean;
begin
  Result := (Abs(AW - BW) < 0.5) and (Abs(AH - BH) < 0.5);
end;

function PageSetupLabel(const S: TPageSetup): UnicodeString;
var
  W, H: Double;
  Orient: UnicodeString;
begin
  W := S.Width;
  H := S.Height;
  if W > H then
  begin
    Orient := 'landscape';
    W := S.Height;
    H := S.Width;
  end
  else
    Orient := 'portrait';
  if SameSize(W, H, 612, 792) then Result := 'Letter ' + Orient
  else if SameSize(W, H, 595.28, 841.89) then Result := 'A4 ' + Orient
  else if SameSize(W, H, 612, 1008) then Result := 'Legal ' + Orient
  else
    Result := FormatNumber(S.Width) + 'x' + FormatNumber(S.Height) + 'pt';
end;

function TabNumberText(APoints: Double; AInches: Boolean): UnicodeString;
begin
  if AInches then
    Result := FormatNumber(Round(APoints / 72 * 10000) / 10000) + '"'
  else
    Result := FormatNumber(APoints);
end;

function TabSetEqual(const A, B: TTabSet): Boolean;
var
  I: Integer;
begin
  Result := (Length(A.Stops) = Length(B.Stops)) and
    (Abs(A.RepeatEvery - B.RepeatEvery) <= 1e-6);
  if Result then
    for I := 0 to High(A.Stops) do
      if (Abs(A.Stops[I].Pos - B.Stops[I].Pos) > 1e-6) or
        (A.Stops[I].Kind <> B.Stops[I].Kind) or (A.Stops[I].Leader <> B.Stops[I].Leader) then
        Exit(False);
end;

function TabSetIsEmpty(const ATabs: TTabSet): Boolean;
begin
  Result := (Length(ATabs.Stops) = 0) and (ATabs.RepeatEvery <= 0);
end;

function TabSetToText(const ATabs: TTabSet; AInches: Boolean): UnicodeString;
const
  Letters: array[TTabKind] of UnicodeString = ('', 'C', 'R', 'D');
var
  I: Integer;
  SB: TUnicodeStringBuilder;
  SBOwner: specialize TOwned<TUnicodeStringBuilder>;
begin
  if TabSetIsEmpty(ATabs) then
    Exit('default');
  SB := SBOwner.Own(TUnicodeStringBuilder.Create);
  for I := 0 to High(ATabs.Stops) do
  begin
    if I > 0 then
      SB.Append(UnicodeString(' '));
    SB.Append(TabNumberText(ATabs.Stops[I].Pos, AInches));
    SB.Append(Letters[ATabs.Stops[I].Kind]);
    if ATabs.Stops[I].Leader then
    begin
      if ATabs.Stops[I].Kind = tkLeft then
        SB.Append(UnicodeString('L'));
      SB.Append(UnicodeString('.'));
    end;
  end;
  if ATabs.RepeatEvery > 0 then
  begin
    if Length(ATabs.Stops) > 0 then
      SB.Append(UnicodeString(' '));
    SB.Append(UnicodeString('every ')).Append(TabNumberText(ATabs.RepeatEvery, AInches));
  end;
  Result := SB.ToString;
end;

function ToggleName(T: TToggleKind): UnicodeString;
begin
  case T of
    tgBold: Result := 'bold';
    tgItalic: Result := 'italic';
    tgUnderline: Result := 'underline';
    tgSuperscript: Result := 'superscript';
    tgBlockProtect: Result := 'blockprotect';
  end;
end;

function TryAlignmentFromName(const AName: UnicodeString; out A: TParagraphAlign): Boolean;
begin
  Result := True;
  if AName = 'start' then A := paStart
  else if AName = 'left' then A := paLeft
  else if AName = 'center' then A := paCenter
  else if AName = 'right' then A := paRight
  else if AName = 'justify' then A := paJustify
  else
  begin
    A := paStart;
    Result := False;
  end;
end;

function TryDirectionFromName(const AName: UnicodeString; out D: TTextDirection): Boolean;
begin
  Result := True;
  if AName = 'ltr' then D := tdLTR
  else if AName = 'rtl' then D := tdRTL
  else
  begin
    D := tdLTR;
    Result := False;
  end;
end;

function TryListStyleFromName(const AName: UnicodeString; out S: TListStyle): Boolean;
begin
  Result := True;
  if AName = 'bullet' then S := lsBullet
  else if AName = 'number' then S := lsNumber
  else if AName = 'body' then S := lsBody
  else if (AName = 'none') or (AName = 'off') then S := lsNone
  else
  begin
    S := lsNone;
    Result := False;
  end;
end;

function TryNumberSchemeFromName(const AName: UnicodeString; out S: TNumberScheme): Boolean;
begin
  Result := True;
  if AName = 'paragraph' then S := nsParagraph
  else if AName = 'outline' then S := nsOutline
  else if AName = 'legal' then S := nsLegal
  else
  begin
    S := nsParagraph;
    Result := False;
  end;
end;

function TryParseFontSize(const AText: UnicodeString; out S: TFontSize): Boolean;
var
  T: AnsiString;
  FS: TFormatSettings;
  V: Double;
  Mode: TFontSizeMode;
begin
  Result := False;
  S := AbsoluteSize(12);
  T := Trim(AnsiString(AText));
  Mode := fsmAbsolute;
  if (Length(T) > 0) and (T[Length(T)] = '%') then
  begin
    Mode := fsmRelative;
    T := Trim(Copy(T, 1, Length(T) - 1));
  end
  else if (Length(T) > 1) and (LowerCase(Copy(T, Length(T) - 1, 2)) = 'pt') then
    T := Trim(Copy(T, 1, Length(T) - 2));
  FS := DefaultFormatSettings;
  FS.DecimalSeparator := '.';
  if not TryStrToFloat(T, V, FS) then
    Exit;
  if (V <= 0) or (V > 10000) then
    Exit;
  S.Mode := Mode;
  S.Value := V;
  Result := True;
end;

function TryParseLength(const AText: UnicodeString; out APoints: Double): Boolean;
var
  T, Unit_: AnsiString;
  V: Double;
  N: Integer;
begin
  Result := False;
  APoints := 0;
  T := Trim(AnsiString(AText));
  if Pos('.', T) = 0 then
    T := StringReplace(T, ',', '.', []);
  Unit_ := '';
  { Peel a unit off the end. }
  N := Length(T);
  while (N > 0) and not (T[N] in ['0'..'9', '.']) do
    Dec(N);
  if N = 0 then
    Exit;
  Unit_ := LowerCase(Trim(Copy(T, N + 1, MaxInt)));
  T := Trim(Copy(T, 1, N));
  if not TryParseNumber(UnicodeString(T), V) then
    Exit;
  if (Unit_ = '') or (Unit_ = '"') or (Unit_ = 'in') then
    APoints := V * 72
  else if Unit_ = 'pt' then
    APoints := V
  else if Unit_ = 'cm' then
    APoints := V / 2.54 * 72
  else if Unit_ = 'mm' then
    APoints := V / 25.4 * 72
  else
    Exit;
  Result := True;
end;

function TryParseListCode(const AText: UnicodeString; out AStyle: TListStyle;
  out ALevel, AStart: Integer; out AScheme: TNumberScheme): Boolean;
var
  Parts: array of string;
  S, W: string;
  I, N: Integer;
begin
  Result := False;
  ALevel := 1;
  AStart := 0;
  AStyle := lsNone;
  AScheme := nsParagraph;
  Parts := nil;
  S := LowerCase(string(UTF8Encode(AText))) + ' ';
  W := '';
  for I := 1 to Length(S) do
    if S[I] in [' ', #9, ','] then
    begin
      if W <> '' then
      begin
        SetLength(Parts, Length(Parts) + 1);
        Parts[High(Parts)] := W;
        W := '';
      end;
    end
    else
      W := W + S[I];
  if Length(Parts) = 0 then
    Exit;
  if not TryListStyleFromName(UnicodeString(Parts[0]), AStyle) then
    Exit;
  if AStyle = lsNone then
    Exit(Length(Parts) = 1);
  N := 1;
  if (N < Length(Parts)) and TryStrToInt(Parts[N], ALevel) then
  begin
    if (ALevel < 1) or (ALevel > MaxListLevel) then
      Exit;
    Inc(N);
  end
  else
    ALevel := 1;
  if AStyle <> lsNumber then
    Exit(N = Length(Parts));
  if (N < Length(Parts)) and TryNumberSchemeFromName(UnicodeString(Parts[N]), AScheme) then
    Inc(N);
  if N < Length(Parts) then
  begin
    if (Parts[N] <> 'start') or (N + 1 >= Length(Parts)) or
      not TryStrToInt(Parts[N + 1], AStart) or (AStart < 1) then
      Exit;
    Inc(N, 2);
  end;
  Result := N = Length(Parts);
end;

function TryParseNumber(const AText: UnicodeString; out V: Double): Boolean;
var
  FS: TFormatSettings;
begin
  FS := DefaultFormatSettings;
  FS.DecimalSeparator := '.';
  Result := TryStrToFloat(Trim(AnsiString(AText)), V, FS);
end;

function TryParseTabSet(const AText: UnicodeString; AInches: Boolean;
  out ATabs: TTabSet): Boolean;
var
  Parts: array of UnicodeString;
  T, Tail: UnicodeString;
  Scale, V: Double;
  I, J, K, N: Integer;
  Stop: TTabStop;
  Tmp: TTabStop;
  Dup: Boolean;

  { Number at the start of S (digits and dots), converted to points. }
  function TakeNumber(const S: UnicodeString; out APoints: Double;
    out ARest: UnicodeString): Boolean;
  var
    P: Integer;
  begin
    P := 1;
    while (P <= Length(S)) and (((S[P] >= '0') and (S[P] <= '9')) or (S[P] = '.')) do
      Inc(P);
    ARest := Copy(S, P, MaxInt);
    Result := (P > 1) and TryParseNumber(Copy(S, 1, P - 1), APoints);
    if Result then
    begin
      APoints := APoints * Scale;
      Result := (APoints > 0) and (APoints <= 100000);
    end;
    if (ARest <> '') and (ARest[1] = '"') then
      Delete(ARest, 1, 1);
  end;

  function Rest(const S: UnicodeString; var ARest: UnicodeString): Boolean;
  begin
    Result := True;
    Stop.Kind := tkLeft;
    Stop.Leader := False;
    ARest := UpperCase(ARest);
    if (ARest <> '') and ((ARest[1] = 'L') or (ARest[1] = 'C') or (ARest[1] = 'R') or
      (ARest[1] = 'D')) then
    begin
      case ARest[1] of
        'C': Stop.Kind := tkCenter;
        'R': Stop.Kind := tkRight;
        'D': Stop.Kind := tkDecimal;
      end;
      Delete(ARest, 1, 1);
    end;
    if ARest = '.' then
    begin
      Stop.Leader := True;
      ARest := '';
    end;
    Result := ARest = '';
  end;

begin
  Tail := '';
  Result := False;
  ATabs := EmptyTabSet;
  if AInches then
    Scale := 72
  else
    Scale := 1;
  T := AText;
  for I := 1 to Length(T) do
    if T[I] = ',' then
      T[I] := ' ';
  Parts := nil;
  I := 1;
  while I <= Length(T) do
  begin
    while (I <= Length(T)) and (T[I] = ' ') do
      Inc(I);
    J := I;
    while (J <= Length(T)) and (T[J] <> ' ') do
      Inc(J);
    if J > I then
    begin
      SetLength(Parts, Length(Parts) + 1);
      Parts[High(Parts)] := Copy(T, I, J - I);
    end;
    I := J;
  end;
  N := Length(Parts);
  K := 0;
  while K < N do
  begin
    T := Parts[K];
    if LowerCase(T) = 'default' then
    begin
      Inc(K);
      Continue;
    end;
    if LowerCase(T) = 'every' then
    begin
      if (K + 1 >= N) or (ATabs.RepeatEvery > 0) then
        Exit;
      if not TakeNumber(Parts[K + 1], V, Tail) or (Tail <> '') then
        Exit;
      ATabs.RepeatEvery := V;
      Inc(K, 2);
      Continue;
    end;
    if not TakeNumber(Parts[K], Stop.Pos, Tail) then
      Exit;
    if not Rest(Parts[K], Tail) then
      Exit;
    Dup := False;
    for I := 0 to High(ATabs.Stops) do
      if Abs(ATabs.Stops[I].Pos - Stop.Pos) < 1e-6 then
        Dup := True;
    if not Dup then
    begin
      SetLength(ATabs.Stops, Length(ATabs.Stops) + 1);
      ATabs.Stops[High(ATabs.Stops)] := Stop;
    end;
    Inc(K);
  end;
  for I := 0 to High(ATabs.Stops) - 1 do
    for J := I + 1 to High(ATabs.Stops) do
      if ATabs.Stops[J].Pos < ATabs.Stops[I].Pos then
      begin
        Tmp := ATabs.Stops[I];
        ATabs.Stops[I] := ATabs.Stops[J];
        ATabs.Stops[J] := Tmp;
      end;
  Result := True;
end;

function TryToggleFromName(const AName: UnicodeString; out T: TToggleKind): Boolean;
begin
  Result := True;
  if AName = 'bold' then T := tgBold
  else if AName = 'italic' then T := tgItalic
  else if AName = 'underline' then T := tgUnderline
  else if AName = 'superscript' then T := tgSuperscript
  else if AName = 'blockprotect' then T := tgBlockProtect
  else
  begin
    T := tgBold;
    Result := False;
  end;
end;

{ TInlineElement }

function TInlineElement.IsCode: Boolean;
begin
  Result := True;
end;

{ TTextElement }

constructor TTextElement.Create(const AText: UnicodeString);
begin
  inherited Create;
  FText := AText;
end;

function TTextElement.Clone: TInlineElement;
begin
  Result := TTextElement.Create(FText);
  Result.ID := ID;
end;

function TTextElement.CodeLabel: UnicodeString;
begin
  Result := FText;
end;

function TTextElement.IsCode: Boolean;
begin
  Result := False;
end;

function TTextElement.Kind: TInlineKind;
begin
  Result := ikText;
end;

{ TToggleElement }

constructor TToggleElement.Create(AToggle: TToggleKind; AOn: Boolean);
begin
  inherited Create;
  FToggle := AToggle;
  FOn := AOn;
end;

function TToggleElement.Clone: TInlineElement;
begin
  Result := TToggleElement.Create(FToggle, FOn);
  Result.ID := ID;
end;

function TToggleElement.CodeLabel: UnicodeString;
begin
  if FToggle = tgBlockProtect then
    Result := 'BLOCK PROTECT'
  else
    Result := UpperCase(ToggleName(FToggle));
  if FOn then
    Result := Result + ' ON'
  else
    Result := Result + ' OFF';
end;

function TToggleElement.Kind: TInlineKind;
begin
  Result := ikToggle;
end;

{ TFontFamilyElement }

constructor TFontFamilyElement.Create(const AFamily: UnicodeString);
begin
  inherited Create;
  FFamily := AFamily;
end;

function TFontFamilyElement.Clone: TInlineElement;
begin
  Result := TFontFamilyElement.Create(FFamily);
  Result.ID := ID;
end;

function TFontFamilyElement.CodeLabel: UnicodeString;
begin
  Result := 'FONT:' + FFamily;
end;

function TFontFamilyElement.Kind: TInlineKind;
begin
  Result := ikFontFamily;
end;

{ TFontSizeElement }

constructor TFontSizeElement.Create(const ASize: TFontSize);
begin
  inherited Create;
  FSize := ASize;
end;

function TFontSizeElement.Clone: TInlineElement;
begin
  Result := TFontSizeElement.Create(FSize);
  Result.ID := ID;
end;

function TFontSizeElement.CodeLabel: UnicodeString;
begin
  Result := 'SIZE:' + FontSizeToStr(FSize);
end;

function TFontSizeElement.Kind: TInlineKind;
begin
  Result := ikFontSize;
end;

{ TLanguageElement }

constructor TLanguageElement.Create(const ATag: UnicodeString);
begin
  inherited Create;
  FTag := ATag;
end;

function TLanguageElement.Clone: TInlineElement;
begin
  Result := TLanguageElement.Create(FTag);
  Result.ID := ID;
end;

function TLanguageElement.CodeLabel: UnicodeString;
begin
  Result := 'LANG:' + FTag;
end;

function TLanguageElement.Kind: TInlineKind;
begin
  Result := ikLanguage;
end;

{ TDirectionElement }

constructor TDirectionElement.Create(ADirection: TTextDirection);
begin
  inherited Create;
  FDirection := ADirection;
end;

function TDirectionElement.Clone: TInlineElement;
begin
  Result := TDirectionElement.Create(FDirection);
  Result.ID := ID;
end;

function TDirectionElement.CodeLabel: UnicodeString;
begin
  Result := 'DIR:' + UpperCase(DirectionName(FDirection));
end;

function TDirectionElement.Kind: TInlineKind;
begin
  Result := ikDirection;
end;

{ TAlignmentElement }

constructor TAlignmentElement.Create(AAlign: TParagraphAlign);
begin
  inherited Create;
  FAlign := AAlign;
end;

function TAlignmentElement.Clone: TInlineElement;
begin
  Result := TAlignmentElement.Create(FAlign);
  Result.ID := ID;
end;

function TAlignmentElement.CodeLabel: UnicodeString;
begin
  Result := 'ALIGN:' + UpperCase(AlignmentName(FAlign));
end;

function TAlignmentElement.Kind: TInlineKind;
begin
  Result := ikAlignment;
end;

{ TIndentElement }

constructor TIndentElement.Create(ALeft, ARight, AFirst: Double);
begin
  inherited Create;
  FLeft := ALeft;
  FRight := ARight;
  FFirst := AFirst;
end;

function TIndentElement.Clone: TInlineElement;
begin
  Result := TIndentElement.Create(FLeft, FRight, FFirst);
  Result.ID := ID;
end;

function TIndentElement.CodeLabel: UnicodeString;
begin
  Result := 'INDENT:L' + FormatNumber(FLeft) + ' R' + FormatNumber(FRight) +
    ' F' + FormatNumber(FFirst);
end;

function TIndentElement.Kind: TInlineKind;
begin
  Result := ikIndent;
end;

{ TSpacingElement }

constructor TSpacingElement.Create(ABefore, AAfter, ALine: Double);
begin
  inherited Create;
  FBefore := ABefore;
  FAfter := AAfter;
  FLine := ALine;
end;

function TSpacingElement.Clone: TInlineElement;
begin
  Result := TSpacingElement.Create(FBefore, FAfter, FLine);
  Result.ID := ID;
end;

function TSpacingElement.CodeLabel: UnicodeString;
begin
  Result := 'SPACING:B' + FormatNumber(FBefore) + ' A' + FormatNumber(FAfter) +
    ' L' + FormatNumber(FLine);
end;

function TSpacingElement.Kind: TInlineKind;
begin
  Result := ikSpacing;
end;

{ TLineHeightElement }

constructor TLineHeightElement.Create(AHeight: Double);
begin
  inherited Create;
  FHeight := AHeight;
end;

function TLineHeightElement.Clone: TInlineElement;
begin
  Result := TLineHeightElement.Create(FHeight);
  Result.ID := ID;
end;

function TLineHeightElement.CodeLabel: UnicodeString;
begin
  if FHeight > 0 then
    Result := 'LINE HEIGHT:' + FormatNumber(FHeight) + 'pt'
  else
    Result := 'LINE HEIGHT:AUTO';
end;

function TLineHeightElement.Kind: TInlineKind;
begin
  Result := ikLineHeight;
end;

{ TPleadingElement }

constructor TPleadingElement.Create(ALines: Integer; ASpacing: Double);
begin
  inherited Create;
  if ALines < 0 then
    ALines := 0;
  if ALines > PleadingMaxLines then
    ALines := PleadingMaxLines;
  FLines := ALines;
  if ASpacing <= 0 then
    ASpacing := PleadingDefaultSpacing;
  FSpacing := ASpacing;
end;

function TPleadingElement.Clone: TInlineElement;
begin
  Result := TPleadingElement.Create(FLines, FSpacing);
  Result.ID := ID;
end;

function TPleadingElement.CodeLabel: UnicodeString;
begin
  if FLines > 0 then
    Result := 'PLEADING:' + UnicodeString(IntToStr(FLines)) + ' LINES, ' +
      FormatNumber(FSpacing) + 'pt'
  else
    Result := 'PLEADING:OFF';
end;

function TPleadingElement.IsOn: Boolean;
begin
  Result := FLines > 0;
end;

function TPleadingElement.Kind: TInlineKind;
begin
  Result := ikPleading;
end;

{ TTabSetElement }

constructor TTabSetElement.Create(const ATabs: TTabSet);
begin
  inherited Create;
  FTabs := CopyTabSet(ATabs);
end;

function TTabSetElement.Clone: TInlineElement;
begin
  Result := TTabSetElement.Create(FTabs);
  Result.ID := ID;
end;

function TTabSetElement.CodeLabel: UnicodeString;
begin
  Result := 'TAB SET:' + TabSetToText(FTabs, True);
end;

function TTabSetElement.Kind: TInlineKind;
begin
  Result := ikTabSet;
end;

{ TPageSetupElement }

constructor TPageSetupElement.Create(const ASetup: TPageSetup);
begin
  inherited Create;
  FSetup := ASetup;
end;

function TPageSetupElement.Clone: TInlineElement;
begin
  Result := TPageSetupElement.Create(FSetup);
  Result.ID := ID;
end;

function TPageSetupElement.CodeLabel: UnicodeString;
begin
  Result := 'PAGE:' + PageSetupLabel(FSetup);
end;

function TPageSetupElement.Kind: TInlineKind;
begin
  Result := ikPageSetup;
end;

{ TPageBreakElement }

function TPageBreakElement.Clone: TInlineElement;
begin
  Result := TPageBreakElement.Create;
  Result.ID := ID;
end;

function TPageBreakElement.CodeLabel: UnicodeString;
begin
  Result := 'PAGE BREAK';
end;

function TPageBreakElement.Kind: TInlineKind;
begin
  Result := ikPageBreak;
end;

{ THorzLineElement }

function DefaultLineOptions: THorzLineOptions;
begin
  Result.Align := laFull;
  Result.Position := 0;
  Result.Length := 0;
  Result.Thickness := 0;
  Result.Style := lnSingle;
  Result.SpaceAbove := -1;
  Result.SpaceBelow := -1;
end;

function DefaultNoteSeparator: TNoteSeparator;
begin
  Result.Align := laLeft;
  Result.Length := 144;
  Result.Style := lnSingle;
  Result.SpaceAbove := 6;
  Result.SpaceBelow := 6;
  Result.NoteSpacing := 4;
end;

function LineOptionsEqual(const A, B: THorzLineOptions): Boolean;
begin
  Result := (A.Align = B.Align) and (A.Style = B.Style) and
    (Abs(A.Position - B.Position) < 1e-6) and (Abs(A.Length - B.Length) < 1e-6) and
    (Abs(A.Thickness - B.Thickness) < 1e-6) and
    (Abs(A.SpaceAbove - B.SpaceAbove) < 1e-6) and (Abs(A.SpaceBelow - B.SpaceBelow) < 1e-6);
end;

function NoteSeparatorEqual(const A, B: TNoteSeparator): Boolean;
begin
  Result := (A.Align = B.Align) and (A.Style = B.Style) and
    (Abs(A.Length - B.Length) < 1e-6) and
    (Abs(A.SpaceAbove - B.SpaceAbove) < 1e-6) and (Abs(A.SpaceBelow - B.SpaceBelow) < 1e-6) and
    (Abs(A.NoteSpacing - B.NoteSpacing) < 1e-6);
end;

function StyleThickness(AStyle: TLineStyle): Double;
begin
  { WordPerfect's single line is 0.013" (about 0.9pt); the others after it. }
  case AStyle of
    lnDouble: Result := 3.0;          { two single lines, 1.2pt apart }
    lnThick: Result := 3.0;
    lnExtraThick: Result := 6.0;
    lnThickThin, lnThinThick: Result := 5.0;
  else
    Result := 0.9;                    { single, dashed, dotted }
  end;
end;

constructor THorzLineElement.Create;
begin
  inherited Create;
  FOptions := DefaultLineOptions;
end;

constructor THorzLineElement.Create(const AOptions: THorzLineOptions);
begin
  inherited Create;
  FOptions := AOptions;
end;

function THorzLineElement.Clone: TInlineElement;
begin
  Result := THorzLineElement.Create(FOptions);
  Result.ID := ID;
end;

function THorzLineElement.CodeLabel: UnicodeString;
const
  AlignName: array[TLineAlign] of UnicodeString = ('', 'LEFT', 'RIGHT', 'CENTRED', 'SET ');
  StyleName: array[TLineStyle] of UnicodeString = ('', 'DOUBLE', 'DASHED', 'DOTTED',
    'THICK', 'EXTRA THICK', 'THICK-THIN', 'THIN-THICK');
var
  Parts: array of UnicodeString;

  procedure Add(const S: UnicodeString);
  begin
    SetLength(Parts, Length(Parts) + 1);
    Parts[High(Parts)] := S;
  end;

var
  I: Integer;
begin
  Parts := nil;
  if FOptions.Align = laSet then
    Add(AlignName[laSet] + FormatNumber(FOptions.Position) + 'pt')
  else if FOptions.Align <> laFull then
    Add(AlignName[FOptions.Align]);
  if FOptions.Length > 0 then
    Add(FormatNumber(FOptions.Length) + 'pt LONG');
  if FOptions.Style <> lnSingle then
    Add(StyleName[FOptions.Style]);
  if FOptions.Thickness > 0 then
    Add(FormatNumber(FOptions.Thickness) + 'pt THICK');
  if FOptions.SpaceAbove >= 0 then
    Add('ABOVE ' + FormatNumber(FOptions.SpaceAbove) + 'pt');
  if FOptions.SpaceBelow >= 0 then
    Add('BELOW ' + FormatNumber(FOptions.SpaceBelow) + 'pt');
  Result := 'HORIZONTAL LINE';
  for I := 0 to High(Parts) do
    if I = 0 then
      Result := Result + ': ' + Parts[I]
    else
      Result := Result + ', ' + Parts[I];
end;

function THorzLineElement.Kind: TInlineKind;
begin
  Result := ikHorzLine;
end;

{ Columns }

function ColumnDefEquals(const A, B: TColumnDef): Boolean;
begin
  if (A.Count <= 1) and (B.Count <= 1) then
    Exit(True);
  Result := (A.Count = B.Count) and (Abs(A.Gap - B.Gap) < 1e-9) and (A.Balanced = B.Balanced);
end;

function ColumnDefLabel(const D: TColumnDef): UnicodeString;
begin
  if D.Count <= 1 then
    Exit('OFF');
  Result := UnicodeString(IntToStr(D.Count)) + ', ' + FormatNumber(Round(D.Gap / 72 * 1000) / 1000) + 'in';
  if D.Balanced then
    Result := Result + ', BALANCED';
end;

function ColumnDefValid(const D: TColumnDef): Boolean;
begin
  Result := (D.Count >= 1) and (D.Count <= MaxColumns) and (D.Gap >= 0) and (D.Gap < 1e5);
end;

function MakeColumnDef(ACount: Integer; AGap: Double; ABalanced: Boolean): TColumnDef;
begin
  Result.Count := ACount;
  Result.Gap := AGap;
  Result.Balanced := ABalanced;
  if ACount <= 1 then
    Result := NoColumns;
end;

function NoColumns: TColumnDef;
begin
  Result.Count := 1;
  Result.Gap := 0;
  Result.Balanced := False;
end;

{ TColumnsElement }

constructor TColumnsElement.Create(const ADef: TColumnDef);
begin
  inherited Create;
  FDef := MakeColumnDef(ADef.Count, ADef.Gap, ADef.Balanced);   { 1 or less: none }
end;

function TColumnsElement.Clone: TInlineElement;
begin
  Result := TColumnsElement.Create(FDef);
  Result.ID := ID;
end;

function TColumnsElement.CodeLabel: UnicodeString;
begin
  Result := 'COL DEF:' + ColumnDefLabel(FDef);
end;

function TColumnsElement.Kind: TInlineKind;
begin
  Result := ikColumns;
end;

{ TColumnBreakElement }

function TColumnBreakElement.Clone: TInlineElement;
begin
  Result := TColumnBreakElement.Create;
  Result.ID := ID;
end;

function TColumnBreakElement.CodeLabel: UnicodeString;
begin
  Result := 'COLUMN BREAK';
end;

function TColumnBreakElement.Kind: TInlineKind;
begin
  Result := ikColumnBreak;
end;

{ TEndnotePlaceElement }

constructor TEndnotePlaceElement.Create(ARestart: Boolean);
begin
  inherited Create;
  FRestart := ARestart;
end;

function TEndnotePlaceElement.Clone: TInlineElement;
begin
  Result := TEndnotePlaceElement.Create(FRestart);
  Result.ID := ID;
end;

function TEndnotePlaceElement.CodeLabel: UnicodeString;
begin
  if FRestart then
    Result := 'ENDNOTE PLACEMENT: RESTART NUMBERING'
  else
    Result := 'ENDNOTE PLACEMENT';
end;

function TEndnotePlaceElement.Kind: TInlineKind;
begin
  Result := ikEndnotePlace;
end;

{ Tables }

function CopyTableDef(const D: TTableDef): TTableDef;
begin
  Result := MakeTableDef(D.Widths, D.Lines);
end;

function EvenTableDef(ACount: Integer; ATotal: Double; ALines: TCellSides): TTableDef;
var
  I: Integer;
begin
  Result.Widths := nil;
  if ACount < 1 then
    ACount := 1;
  SetLength(Result.Widths, ACount);
  for I := 0 to ACount - 1 do
    Result.Widths[I] := Round(ATotal / ACount * 100) / 100;
  Result.Lines := ALines;
end;

function InTable(const D: TTableDef): Boolean;
begin
  Result := Length(D.Widths) > 0;
end;

function MakeTableDef(const AWidths: array of Double; ALines: TCellSides): TTableDef;
var
  I: Integer;
begin
  Result.Widths := nil;
  SetLength(Result.Widths, Length(AWidths));
  for I := 0 to High(AWidths) do
    Result.Widths[I] := AWidths[I];
  Result.Lines := ALines;
end;

function NoTable: TTableDef;
begin
  Result.Widths := nil;
  Result.Lines := AllCellSides;
end;

function TableDefEquals(const A, B: TTableDef): Boolean;
var
  I: Integer;
begin
  if Length(A.Widths) <> Length(B.Widths) then
    Exit(False);
  if Length(A.Widths) = 0 then
    Exit(True);
  if A.Lines <> B.Lines then
    Exit(False);
  for I := 0 to High(A.Widths) do
    if Abs(A.Widths[I] - B.Widths[I]) > 1e-9 then
      Exit(False);
  Result := True;
end;

function TableDefValid(const D: TTableDef): Boolean;
var
  I: Integer;
begin
  Result := (Length(D.Widths) >= 1) and (Length(D.Widths) <= MaxTableColumns);
  if Result then
    for I := 0 to High(D.Widths) do
      if not ((D.Widths[I] >= 1) and (D.Widths[I] < 1e5)) then
        Exit(False);
end;

const
  SideLetters: array[TCellSide] of WideChar = ('L', 'T', 'R', 'B');

function CellSidesKey(S: TCellSides): UnicodeString;
var
  C: TCellSide;
begin
  Result := '';
  for C := Low(TCellSide) to High(TCellSide) do
    if C in S then
      Result := Result + SideLetters[C];
end;

function CellSidesLabel(S: TCellSides): UnicodeString;
var
  C: TCellSide;
begin
  if S = AllCellSides then
    Exit('ALL');
  if S = [] then
    Exit('NONE');
  Result := '';
  for C := Low(TCellSide) to High(TCellSide) do
    if C in S then
    begin
      if Result <> '' then
        Result := Result + ' ';
      Result := Result + SideLetters[C];
    end;
end;

function IsTableCode(AKind: TInlineKind): Boolean;
begin
  Result := AKind in [ikTableDef, ikTableRow, ikTableCell, ikTableOff];
end;

function TryCellSidesFromKey(const AKey: UnicodeString; out S: TCellSides): Boolean;
var
  I: Integer;
  C: TCellSide;
  Found: Boolean;
begin
  S := [];
  for I := 1 to Length(AKey) do
  begin
    Found := False;
    for C := Low(TCellSide) to High(TCellSide) do
      if UpCase(AKey[I]) = SideLetters[C] then
      begin
        Include(S, C);
        Found := True;
      end;
    if not Found and (AKey[I] <> ' ') then
      Exit(False);
  end;
  Result := True;
end;

{ TTableDefElement }

constructor TTableDefElement.Create(const ADef: TTableDef);
begin
  inherited Create;
  FDef := CopyTableDef(ADef);
end;

function TTableDefElement.Clone: TInlineElement;
begin
  Result := TTableDefElement.Create(FDef);
  Result.ID := ID;
end;

function TTableDefElement.CodeLabel: UnicodeString;
var
  I: Integer;
begin
  Result := 'TBL DEF:';
  for I := 0 to High(FDef.Widths) do
  begin
    if I > 0 then
      Result := Result + ' ';
    Result := Result + FormatNumber(Round(FDef.Widths[I] / 72 * 1000) / 1000) + 'in';
  end;
  if FDef.Lines <> AllCellSides then
    Result := Result + ', LINES ' + CellSidesLabel(FDef.Lines);
end;

function TTableDefElement.Kind: TInlineKind;
begin
  Result := ikTableDef;
end;

procedure TTableDefElement.SetLines(ALines: TCellSides);
begin
  FDef.Lines := ALines;
end;

{ TTableRowElement }

function TTableRowElement.Clone: TInlineElement;
begin
  Result := TTableRowElement.Create;
  Result.ID := ID;
end;

function TTableRowElement.CodeLabel: UnicodeString;
begin
  Result := 'ROW';
end;

function TTableRowElement.Kind: TInlineKind;
begin
  Result := ikTableRow;
end;

{ TTableCellElement }

constructor TTableCellElement.Create(AOwnLines: Boolean; ALines: TCellSides; ASpan: Integer);
begin
  inherited Create;
  if ASpan < 1 then
    ASpan := 1;
  if ASpan > MaxTableColumns then
    ASpan := MaxTableColumns;
  FSpan := ASpan;
  FOwnLines := AOwnLines;
  if AOwnLines then
    FLines := ALines
  else
    FLines := [];
end;

function TTableCellElement.Clone: TInlineElement;
begin
  Result := TTableCellElement.Create(FOwnLines, FLines, FSpan);
  Result.ID := ID;
end;

function TTableCellElement.CodeLabel: UnicodeString;
begin
  Result := '';
  if FSpan > 1 then
    Result := 'SPAN ' + UnicodeString(IntToStr(FSpan));
  if FOwnLines then
  begin
    if Result <> '' then
      Result := Result + ', ';
    Result := Result + 'LINES ' + CellSidesLabel(FLines);
  end;
  if Result = '' then
    Result := 'CELL'
  else
    Result := 'CELL:' + Result;
end;

function TTableCellElement.Kind: TInlineKind;
begin
  Result := ikTableCell;
end;

procedure TTableCellElement.SetLines(AOwnLines: Boolean; ALines: TCellSides);
begin
  FOwnLines := AOwnLines;
  if AOwnLines then
    FLines := ALines
  else
    FLines := [];
end;

{ TTableOffElement }

function TTableOffElement.Clone: TInlineElement;
begin
  Result := TTableOffElement.Create;
  Result.ID := ID;
end;

function TTableOffElement.CodeLabel: UnicodeString;
begin
  Result := 'TBL OFF';
end;

function TTableOffElement.Kind: TInlineKind;
begin
  Result := ikTableOff;
end;

{ TImageElement }

constructor TImageElement.Create(const AImage: IWpImage; AWidth: Double;
  const AName: UnicodeString);
begin
  inherited Create;
  FImage := AImage;
  FWidth := AWidth;
  FName := AName;
  FPlacement := InlinePlacement;
end;

constructor TImageElement.CreatePlaced(const AImage: IWpImage; AWidth: Double;
  const AName: UnicodeString; const APlacement: TImagePlacement);
begin
  Create(AImage, AWidth, AName);
  FPlacement := APlacement;
end;

function TImageElement.Clone: TInlineElement;
begin
  Result := TImageElement.CreatePlaced(FImage, FWidth, FName, FPlacement);
  Result.ID := ID;
end;

function TImageElement.CodeLabel: UnicodeString;
begin
  if FWidth <= 0 then
    Result := 'GRAPHIC:' + FName + ' fit'
  else
    Result := 'GRAPHIC:' + FName + ' ' + FormatNumber(FWidth / 72) + '"';
  if FPlacement.Anchor = iaPage then
    Result := Result + ' @page ' + UnicodeString(ImageHPosName(FPlacement.HPos)) + ' ' +
      UnicodeString(ImageVPosName(FPlacement.VPos))
  else if FPlacement.Anchor = iaFloat then
    Result := Result + ' float ' + UnicodeString(ImageHPosName(FPlacement.HPos));
end;

function TImageElement.Kind: TInlineKind;
begin
  Result := ikImage;
end;

function FloatPlacement(AH: TImageHPos): TImagePlacement;
begin
  Result.Anchor := iaFloat;
  if AH = ihRight then
    Result.HPos := ihRight
  else
    Result.HPos := ihLeft;
  Result.VPos := ivTop;
end;

function ImageHPosName(A: TImageHPos): string;
begin
  case A of
    ihLeft: Result := 'left';
    ihRight: Result := 'right';
  else
    Result := 'center';
  end;
end;

function ImageVPosName(A: TImageVPos): string;
begin
  case A of
    ivTop: Result := 'top';
    ivBottom: Result := 'bottom';
  else
    Result := 'middle';
  end;
end;

{ ---- picture placement ---- }

function InlinePlacement: TImagePlacement;
begin
  Result.Anchor := iaParagraph;
  Result.HPos := ihCenter;
  Result.VPos := ivMiddle;
end;

function PagePlacement(AH: TImageHPos; AV: TImageVPos): TImagePlacement;
begin
  Result.Anchor := iaPage;
  Result.HPos := AH;
  Result.VPos := AV;
end;

function PlacementEquals(const A, B: TImagePlacement): Boolean;
begin
  if A.Anchor <> B.Anchor then
    Exit(False);
  { Position only matters for a page anchor, the side for a float. }
  case A.Anchor of
    iaPage: Result := (A.HPos = B.HPos) and (A.VPos = B.VPos);
    iaFloat: Result := A.HPos = B.HPos;
  else
    Result := True;
  end;
end;

function TryImageHPosFromName(const AName: string; out A: TImageHPos): Boolean;
begin
  Result := True;
  if AName = 'left' then A := ihLeft
  else if AName = 'center' then A := ihCenter
  else if AName = 'right' then A := ihRight
  else Result := False;
end;

function TryImageVPosFromName(const AName: string; out A: TImageVPos): Boolean;
begin
  Result := True;
  if AName = 'top' then A := ivTop
  else if AName = 'middle' then A := ivMiddle
  else if AName = 'bottom' then A := ivBottom
  else Result := False;
end;

{ TListElement }

constructor TListElement.Create(AStyle: TListStyle; ALevel: Integer; AStart: Integer;
  AScheme: TNumberScheme);
begin
  inherited Create;
  FStyle := AStyle;
  if ALevel < 1 then
    ALevel := 1
  else if ALevel > MaxListLevel then
    ALevel := MaxListLevel;
  FLevel := ALevel;
  if (AStart < 0) or (AStyle <> lsNumber) then
    AStart := 0;
  FStart := AStart;
  if AStyle <> lsNumber then
    AScheme := nsParagraph;
  FScheme := AScheme;
end;

function TListElement.Clone: TInlineElement;
begin
  Result := TListElement.Create(FStyle, FLevel, FStart, FScheme);
  Result.ID := ID;
end;

function TListElement.CodeLabel: UnicodeString;
begin
  Result := 'LIST:' + UpperCase(ListCodeText(FStyle, FLevel, FStart, FScheme));
end;

function TListElement.Kind: TInlineKind;
begin
  Result := ikList;
end;

{ TParagraphStyle }

constructor TParagraphStyle.Create(const AId, AName: UnicodeString; ABuiltin: Boolean);
begin
  inherited Create;
  FId := AId;
  FName := AName;
  FBuiltin := ABuiltin;
end;

procedure TParagraphStyle.ClearCodes;
var
  I: Integer;
begin
  for I := 0 to High(FCodes) do
    FCodes[I].Free;
  FCodes := nil;
end;

function TParagraphStyle.GetBuiltin: Boolean;
begin
  Result := FBuiltin;
end;

function TParagraphStyle.GetCode(AIndex: Integer): TInlineElement;
begin
  Result := FCodes[AIndex];
end;

function TParagraphStyle.GetCodeCount: Integer;
begin
  Result := Length(FCodes);
end;

function TParagraphStyle.GetId: UnicodeString;
begin
  Result := FId;
end;

function TParagraphStyle.GetName: UnicodeString;
begin
  Result := FName;
end;

procedure TParagraphStyle.SetCodes(const ACodes: array of TInlineElement);
var
  I: Integer;
  Copies: array of TInlineElement;
begin
  { Copied first: ACodes may be this style's own codes. }
  Copies := nil;
  for I := 0 to High(ACodes) do
    if IsStyleCode(ACodes[I]) then
    begin
      SetLength(Copies, Length(Copies) + 1);
      Copies[High(Copies)] := ACodes[I].Clone;
      Copies[High(Copies)].ID := 0;
    end;
  ClearCodes;
  FCodes := Copies;
end;

procedure TParagraphStyle.SetName(const AName: UnicodeString);
begin
  FName := AName;
end;

destructor TParagraphStyle.Destroy;
begin
  ClearCodes;
  inherited Destroy;
end;

{ TStyleElement }

constructor TStyleElement.Create(const AStyle: IParagraphStyle);
begin
  inherited Create;
  FStyle := AStyle;
end;

function TStyleElement.Clone: TInlineElement;
begin
  Result := TStyleElement.Create(FStyle);
  Result.ID := ID;
end;

function TStyleElement.CodeLabel: UnicodeString;
begin
  if FStyle = nil then
    Result := 'STYLE:?'
  else
    Result := 'STYLE:' + FStyle.Name;
end;

function TStyleElement.Kind: TInlineKind;
begin
  Result := ikStyle;
end;

{ TUnknownElement }

{ TPageNumberingElement }

constructor TPageNumberingElement.CreateFormat(APosition: TPageNumPosition; AStyle: TPageNumStyle);
begin
  inherited Create;
  FAction := pnaFormat;
  FPosition := APosition;
  FStyle := AStyle;
end;

constructor TPageNumberingElement.CreateRestart(ANumber: Integer);
begin
  inherited Create;
  FAction := pnaRestart;
  if ANumber < 1 then
    ANumber := 1;
  FNumber := ANumber;
end;

constructor TPageNumberingElement.CreateSuppress(AParts: TSuppressSet);
begin
  inherited Create;
  FAction := pnaSuppress;
  if AParts = [] then
    AParts := [spPageNumber];
  FSuppress := AParts;
end;

function TPageNumberingElement.Clone: TInlineElement;
var
  C: TPageNumberingElement;
begin
  C := TPageNumberingElement.Create;
  C.FAction := FAction;
  C.FPosition := FPosition;
  C.FStyle := FStyle;
  C.FNumber := FNumber;
  C.FSuppress := FSuppress;
  C.ID := ID;
  Result := C;
end;

{ The label stays English, as all code labels do; PageNumPositionCaption is
  the translated caption for the Page Numbering window. }
function TPageNumberingElement.CodeLabel: UnicodeString;
const
  PositionCaptions: array[TPageNumPosition] of UnicodeString = ('None', 'Top left',
    'Top center', 'Top right', 'Top, outside corner', 'Bottom left', 'Bottom center',
    'Bottom right', 'Bottom, outside corner');
  PartLabels: array[TSuppressPart] of UnicodeString = ('HEADER A', 'HEADER B', 'FOOTER A',
    'FOOTER B', 'PAGE NUMBER');
var
  Sp: TSuppressPart;
begin
  case FAction of
    pnaRestart: Result := 'NEW PAGE NUMBER: ' + UnicodeString(IntToStr(FNumber));
    pnaSuppress:
      if FSuppress = [spPageNumber] then
        Result := 'SUPPRESS PAGE NUMBER'
      else if FSuppress = SuppressAll then
        Result := 'SUPPRESS: ALL'
      else
      begin
        Result := '';
        for Sp := Low(Sp) to High(Sp) do
          if Sp in FSuppress then
          begin
            if Result <> '' then
              Result := Result + ', ';
            Result := Result + PartLabels[Sp];
          end;
        Result := 'SUPPRESS: ' + Result;
      end;
  else
    if FPosition = ppNone then
      Result := 'PAGE NUMBERING: NONE'
    else
      Result := 'PAGE NUMBERING: ' + UpperCase(PositionCaptions[FPosition]) + ', ' +
        UpperCase(PageNumStyleCaption(FStyle));
  end;
end;

function TPageNumberingElement.Kind: TInlineKind;
begin
  Result := ikPageNumbering;
end;

const
  PositionNames: array[TPageNumPosition] of UnicodeString = ('none', 'top-left',
    'top-center', 'top-right', 'top-outside', 'bottom-left', 'bottom-center',
    'bottom-right', 'bottom-outside');
  StyleNames: array[TPageNumStyle] of UnicodeString = ('arabic', 'lower-roman',
    'upper-roman', 'lower-letter', 'upper-letter');
  StyleCaptions: array[TPageNumStyle] of UnicodeString = ('1, 2, 3', 'i, ii, iii',
    'I, II, III', 'a, b, c', 'A, B, C');

function PageNumPositionCaption(P: TPageNumPosition): UnicodeString;
begin
  case P of
    ppTopLeft: Result := UTF8Decode(rsPosTopLeft);
    ppTopCenter: Result := UTF8Decode(rsPosTopCenter);
    ppTopRight: Result := UTF8Decode(rsPosTopRight);
    ppTopOutside: Result := UTF8Decode(rsPosTopOutside);
    ppBottomLeft: Result := UTF8Decode(rsPosBottomLeft);
    ppBottomCenter: Result := UTF8Decode(rsPosBottomCenter);
    ppBottomRight: Result := UTF8Decode(rsPosBottomRight);
    ppBottomOutside: Result := UTF8Decode(rsPosBottomOutside);
  else
    Result := UTF8Decode(rsPosNone);
  end;
end;

function PageNumPositionName(P: TPageNumPosition): UnicodeString;
begin
  Result := PositionNames[P];
end;

function PageNumStyleCaption(S: TPageNumStyle): UnicodeString;
begin
  case S of
    psArabic: Result := 'Arabic';
    psLowerRoman: Result := 'roman';
    psUpperRoman: Result := 'Roman';
    psLowerLetter: Result := 'letters';
    psUpperLetter: Result := 'Letters';
  end;
end;

function PageNumStyleName(S: TPageNumStyle): UnicodeString;
begin
  Result := StyleNames[S];
end;

function PageNumStyleSample(S: TPageNumStyle): UnicodeString;
begin
  Result := StyleCaptions[S];
end;

function TryPageNumPositionFromName(const AName: UnicodeString; out P: TPageNumPosition): Boolean;
var
  Q: TPageNumPosition;
begin
  for Q := Low(Q) to High(Q) do
    if PositionNames[Q] = AName then
    begin
      P := Q;
      Exit(True);
    end;
  P := ppNone;
  Result := False;
end;

function TryPageNumStyleFromName(const AName: UnicodeString; out S: TPageNumStyle): Boolean;
var
  Q: TPageNumStyle;
begin
  for Q := Low(Q) to High(Q) do
    if StyleNames[Q] = AName then
    begin
      S := Q;
      Exit(True);
    end;
  S := psArabic;
  Result := False;
end;

const
  SuppressPartNames: array[TSuppressPart] of UnicodeString = ('header-a', 'header-b',
    'footer-a', 'footer-b', 'page-number');

function FormatPageNumber(N: Integer; S: TPageNumStyle): UnicodeString;
const
  V: array[0..12] of Integer = (1000, 900, 500, 400, 100, 90, 50, 40, 10, 9, 5, 4, 1);
  R: array[0..12] of string = ('m', 'cm', 'd', 'cd', 'c', 'xc', 'l', 'xl', 'x', 'ix', 'v', 'iv', 'i');
var
  I, K: Integer;
  T: string;
begin
  if N < 1 then
    N := 1;
  case S of
    psLowerRoman, psUpperRoman:
      begin
        T := '';
        K := N;
        for I := 0 to High(V) do
          while K >= V[I] do
          begin
            T := T + R[I];
            Dec(K, V[I]);
          end;
        if S = psUpperRoman then
          T := UpperCase(T);
        Result := UnicodeString(T);
      end;
    psLowerLetter, psUpperLetter:
      begin
        { a .. z, then aa .. zz, as with list numbers }
        T := StringOfChar(Chr(Ord('a') + (N - 1) mod 26), (N - 1) div 26 + 1);
        if S = psUpperLetter then
          T := UpperCase(T);
        Result := UnicodeString(T);
      end;
  else
    Result := UnicodeString(IntToStr(N));
  end;
end;

function SuppressNames(AParts: TSuppressSet): UnicodeString;
var
  Sp: TSuppressPart;
begin
  Result := '';
  for Sp := Low(Sp) to High(Sp) do
    if Sp in AParts then
    begin
      if Result <> '' then
        Result := Result + ' ';
      Result := Result + SuppressPartNames[Sp];
    end;
end;

function TrySuppressFromNames(const ANames: UnicodeString; out AParts: TSuppressSet): Boolean;
var
  Words: TStringArray;
  W: string;
  Sp: TSuppressPart;
  Found: Boolean;
begin
  AParts := [];
  Words := string(UTF8Encode(ANames)).Split([' '], TStringSplitOptions.ExcludeEmpty);
  for W in Words do
  begin
    Found := False;
    for Sp := Low(Sp) to High(Sp) do
      if UTF8Decode(W) = SuppressPartNames[Sp] then
      begin
        Include(AParts, Sp);
        Found := True;
      end;
    if not Found then
      Exit(False);
  end;
  Result := AParts <> [];
end;

{ TPageNumberElement }

function TPageNumberElement.Clone: TInlineElement;
begin
  Result := TPageNumberElement.Create;
  Result.ID := ID;
end;

function TPageNumberElement.CodeLabel: UnicodeString;
begin
  Result := 'PAGE NUMBER';
end;

function TPageNumberElement.Kind: TInlineKind;
begin
  Result := ikPageNumber;
end;

constructor TUnknownElement.Create(const AName, ARawXml: UnicodeString);
begin
  inherited Create;
  FName := AName;
  FRawXml := ARawXml;
end;

function TUnknownElement.Clone: TInlineElement;
begin
  Result := TUnknownElement.Create(FName, FRawXml);
  Result.ID := ID;
end;

function TUnknownElement.CodeLabel: UnicodeString;
begin
  Result := 'UNKNOWN:' + FName;
end;

function TUnknownElement.Kind: TInlineKind;
begin
  Result := ikUnknown;
end;

end.
