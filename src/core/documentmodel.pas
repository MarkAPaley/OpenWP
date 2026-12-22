unit DocumentModel;

{ The one canonical document model (specification sections 5 and 6).

  Document -> Paragraphs -> ordered inline elements (text and codes)

  A flat list of paragraphs.  Headers, footers and footnotes are codes that
  hold a small document of their own (THeaderFooterElement, TFootnoteElement).
  The serialized format carries a version number so the hierarchy can grow
  without breaking files.

  Invariants maintained by every operation in this unit:
    * a document always contains at least one paragraph;
    * a paragraph never holds an empty text element;
    * a paragraph never holds two adjacent text elements;
    * element IDs are unique within the document.

  Positions (TDocumentPosition) are logical, never byte offsets:
    Paragraph  index of the paragraph
    Element    index of an inline element, or the element count for the end
    Offset     code points into a text element (0 for non-text elements and
               for the end position)
  A position means "just before Element, Offset code points in".  The end
  of a text element can be written (E, length) or (E + 1, 0); both mean the
  same point and compare equal (see ComparePositions). }

{$I defines.inc}

interface

uses
  SysUtils, Classes, Contnrs, Types, DocumentTokens, Formatting, SheetForms, WpImage;

type
  EDocumentError = class(Exception);

  TDocumentPosition = record
    Paragraph: Integer;
    Element: Integer;
    Offset: Integer;
  end;

  { A place in a document: a paragraph and an element in it. }
  TElementRef = record
    Paragraph, Element: Integer;
  end;
  TElementRefArray = array of TElementRef;

  TDocument = class;

  { A copy of a range of the document: paragraphs of cloned elements.  Used
    by undo (to restore deleted content) and by copy/cut/paste. }
  TDocumentFragment = class
  private
    FParagraphs: TObjectList;     { of TObjectList of TInlineElement }
    function GetElement(AParagraph, AIndex: Integer): TInlineElement;
    function GetElementCount(AParagraph: Integer): Integer;
    function GetParagraphCount: Integer;

  public
    constructor Create;
    { Takes ownership. }
    procedure AddElement(AParagraph: Integer; E: TInlineElement);
    function AddParagraph: Integer;
    function IsEmpty: Boolean;
    { Text only, paragraphs separated by LF. }
    function PlainText: UnicodeString;
    destructor Destroy; override;
    property ElementCount[AParagraph: Integer]: Integer read GetElementCount;
    property Elements[AParagraph, AIndex: Integer]: TInlineElement read GetElement;
    property ParagraphCount: Integer read GetParagraphCount;
  end;

  TParagraph = class
  private
    FElements: TObjectList;
    FID: QWord;
    FOwner: TDocument;
    FRevision: Integer;
    function GetCount: Integer;
    function GetItem(AIndex: Integer): TInlineElement;

  public
    { Paragraphs are created and owned by TDocument; do not create them
      directly. }
    constructor Create(AOwner: TDocument);
    { All text of the paragraph, codes excluded. }
    function PlainText: UnicodeString;
    { Number of code points of text in the paragraph. }
    function TextLength: Integer;
    destructor Destroy; override;
    property Count: Integer read GetCount;
    { Unique within the document and never reused: layout keys its cache on
      it.  Splitting a paragraph gives the new part a new ID. }
    property ID: QWord read FID;
    property Items[AIndex: Integer]: TInlineElement read GetItem; default;
    { Increases on every change to the paragraph's content. }
    property Revision: Integer read FRevision;
  end;

  TDocument = class
  private
    FDefaults: TDocumentDefaults;
    FDefaultsRevision: Integer;
    FFootnoteStyle, FEndnoteStyle: TPageNumStyle;
    FLegalFiling: Boolean;
    FNextID: QWord;
    FNextParagraphID: QWord;
    FNoteSeparator: TNoteSeparator;
    FParagraphs: TObjectList;
    FSheet: TSheetForm;
    FStyles: TParagraphStyleArray;
    FStylesRevision: Integer;
    FTitle: UnicodeString;
    procedure Adopt(E: TInlineElement);
    function BoundaryIndex(P: TParagraph; const Pos: TDocumentPosition;
      out Split: Boolean): Integer;
    procedure CheckParagraphIndex(AIndex: Integer);
    function ElementTextLength(E: TInlineElement): Integer;
    function GetDefaults: TDocumentDefaults;
    function GetParagraph(AIndex: Integer): TParagraph;
    function GetParagraphCount: Integer;
    function GetStyle(AIndex: Integer): IParagraphStyle;
    function GetStyleCount: Integer;
    function JoinAt(P: TParagraph; AIndex: Integer): TDocumentPosition;
    procedure MergeAdjacentText(P: TParagraph);
    function NewParagraphObject: TParagraph;
    procedure SetDefaults(const AValue: TDocumentDefaults);
    procedure SetSheet(const AValue: TSheetForm);

  public
    { Building (used by loaders and tests) ------------------------------ }
    { Positions ---------------------------------------------------------- }
    { Editing operations (specification section 9.1) ---------------------- }
    { Fragments (undo, clipboard) ----------------------------------------- }
    { Formatting ---------------------------------------------------------- }
    constructor Create;
    { Adds a style, or replaces the one with the same Id in its place. }
    procedure AddStyle(const AStyle: IParagraphStyle);
    { Appends a code, or text through AppendText, at the end of a
      paragraph.  The document takes ownership. }
    procedure AppendElement(P: TParagraph; E: TInlineElement);
    { Adds an empty paragraph at the end. }
    function AppendParagraph: TParagraph;
    procedure AppendText(P: TParagraph; const AText: UnicodeString);
    procedure CheckPosition(const Pos: TDocumentPosition);
    { Removes all content but keeps defaults, title and the legal filing
      setting: one empty paragraph. }
    procedure ClearContent;
    { -1, 0 or 1.  Equivalent spellings of the same point compare equal. }
    function ComparePositions(const A, B: TDocumentPosition): Integer;
    { Deletes everything between two positions, text and codes alike,
      across paragraphs if needed.  Returns the position of the join. }
    function DeleteRange(const A, B: TDocumentPosition): TDocumentPosition;
    { Copies the range between two positions without changing the document. }
    function ExtractFragment(const A, B: TDocumentPosition): TDocumentFragment;
    { The style with this Id, or nil. }
    function FindStyle(const AId: UnicodeString): IParagraphStyle;
    { The style with this name, ignoring case, or nil. }
    function FindStyleByName(const AName: UnicodeString): IParagraphStyle;
    { Effective formatting at Pos: all codes before Pos applied in
      document order over the document defaults. }
    function GetFormattingAt(const Pos: TDocumentPosition): TFormattingState;
    { The position of the style with this Id in the list, or -1. }
    function IndexOfStyle(const AId: UnicodeString): Integer;
    { Inserts a formatting code; takes ownership; returns the position just
      after it. }
    function InsertCode(const Pos: TDocumentPosition;
      ACode: TInlineElement): TDocumentPosition;
    { Inserts a fragment; returns the position just after it.  With KeepIDs
      the codes keep their IDs (undo); otherwise they get new ones (paste). }
    function InsertFragment(const Pos: TDocumentPosition;
      AFragment: TDocumentFragment; KeepIDs: Boolean): TDocumentPosition;
    { Puts a style at a position in the list (undo of a removal). }
    procedure InsertStyle(AIndex: Integer; const AStyle: IParagraphStyle);
    { Inserts text; returns the position just after it.  Text must be
      storable (no line breaks or control characters: a paragraph break is
      SplitParagraph). }
    function InsertText(const Pos: TDocumentPosition;
      const AText: UnicodeString): TDocumentPosition;
    function IsValidPosition(const Pos: TDocumentPosition): Boolean;
    { True for each item that is a code, False for each text code point. }
    function ItemIsCode(AParagraph: Integer): TBooleanDynArray;
    { Joins paragraph AIndex + 1 onto AIndex; returns the position of the
      join. }
    function MergeWithNext(AIndex: Integer): TDocumentPosition;
    { An Id no style has yet, for a style the user makes: "User1", "User2"... }
    function NewStyleId: UnicodeString;
    { Removes codes that change nothing, empty text, and merges adjacent
      text.  Returns the number of codes removed.  Never changes how the
      document looks. }
    function Normalize: Integer;
    { The slot of a position: the number of items before it in its paragraph. }
    function PositionToSlot(const Pos: TDocumentPosition): Integer;
    { The codes Normalize removes, in document order: those that change
      nothing where they are.  A [STYLE] code is never one, and a code that
      sets a property its paragraph's style set is kept too (it must still
      hold if the style changes). }
    function RedundantCodes: TElementRefArray;
    { Removes one inline element (usually a code). }
    function RemoveElement(AParagraph, AElement: Integer): TDocumentPosition;
    { Removes the style with this Id (codes that use it keep it alive). }
    procedure RemoveStyle(const AId: UnicodeString);
    { Back to a single empty paragraph, standard defaults, no title, not a
      legal filing. }
    procedure Reset;
    { Replaces the whole list (loaders). }
    procedure SetStyles(const AStyles: TParagraphStyleArray);
    { Uses the same style objects as ASource (a header, footer or footnote
      shares the styles of its document). }
    procedure ShareStyles(ASource: TDocument);
    { Slots ----------------------------------------------------------------
      A paragraph is a sequence of items: every text code point is one item
      and every code is one item.  A slot is the gap between items: slot 0
      is before the first item, slot N after the last.  Slots address a
      caret exactly, including the gap on either side of a code, which is
      what Reveal Codes needs. }
    function SlotCount(AParagraph: Integer): Integer;
    function SlotToPosition(AParagraph, ASlot: Integer): TDocumentPosition;
    { Splits at Pos; returns the start of the new paragraph.  The new
      paragraph needs no copied codes: formatting carries across
      paragraph boundaries. }
    function SplitParagraph(const Pos: TDocumentPosition): TDocumentPosition;
    { To be called after a style's name or codes changed: the layout of the
      paragraphs that use it is out of date. }
    procedure StylesChanged;
    destructor Destroy; override;
    { With a label or envelope form active, the paper of the default page is
      the form's cell, whatever was stored: a label document whose own page
      code is missing or deleted still lays out inside its label. }
    property Defaults: TDocumentDefaults read GetDefaults write SetDefaults;
    { Increases whenever the defaults change. }
    property DefaultsRevision: Integer read FDefaultsRevision;
    property EndnoteStyle: TPageNumStyle read FEndnoteStyle write FEndnoteStyle;
    { How footnotes and endnotes are numbered (1, i, I, a, A); by default
      1, 2, 3 and i, ii, iii. }
    property FootnoteStyle: TPageNumStyle read FFootnoteStyle write FFootnoteStyle;
    { A filing for a court, whose rules may fix the font, sizes, spacing,
      margins and word count: Make It Fit refuses to change it. }
    property LegalFiling: Boolean read FLegalFiling write FLegalFiling;
    { The line above the footnotes and the spacing of the notes. }
    property NoteSeparator: TNoteSeparator read FNoteSeparator write FNoteSeparator;
    property ParagraphCount: Integer read GetParagraphCount;
    property Paragraphs[AIndex: Integer]: TParagraph read GetParagraph;
    { Label sheet or envelope form; Active is False for ordinary pages. }
    property Sheet: TSheetForm read FSheet write SetSheet;
    { Paragraph styles ([STYLE] codes refer to them; see ParagraphStyles). }
    property StyleCount: Integer read GetStyleCount;
    property Styles[AIndex: Integer]: IParagraphStyle read GetStyle;
    { Increases whenever the styles change. }
    property StylesRevision: Integer read FStylesRevision;
    property Title: UnicodeString read FTitle write FTitle;
  end;

  { Headers, footers and footnotes (WordPerfect style): a code in the text
    that holds a small document of its own. }
  THeaderFooterKind = (hfHeaderA, hfHeaderB, hfFooterA, hfFooterB);
  THFOccurrence = (hoEveryPage, hoOddPages, hoEvenPages, hoDiscontinue);

  { [Header A] .. [Footer B]: from the page it is on (when it comes before
    any text of that page) or from the next page, that header or footer is
    printed on the pages its occurrence names, until another code for the
    same header or footer replaces it.  A discontinue code has no content
    and ends it. }
  THeaderFooterElement = class(TInlineElement)
  private
    FContent: TDocument;
    FOccurrence: THFOccurrence;
    FWhich: THeaderFooterKind;

  public
    { Takes ownership of AContent (nil gives an empty one). }
    constructor Create(AWhich: THeaderFooterKind; AOccurrence: THFOccurrence;
      AContent: TDocument);
    function Clone: TInlineElement; override;
    function CodeLabel: UnicodeString; override;
    function IsHeader: Boolean;
    function Kind: TInlineKind; override;
    destructor Destroy; override;
    property Content: TDocument read FContent;
    property Occurrence: THFOccurrence read FOccurrence;
    property Which: THeaderFooterKind read FWhich;
  end;

  { [Footnote]: the note's text; its number is drawn at the object character
    (U+FFFC) that follows the code, and the note at the foot of that page.
    Notes are numbered in document order.  With Endnote it is an [Endnote]:
    numbered i, ii, iii on their own, and printed after the document's
    text instead. }
  TFootnoteElement = class(TInlineElement)
  private
    FContent: TDocument;
    FEndnote: Boolean;

  public
    constructor Create(AContent: TDocument; AEndnote: Boolean = False);
    function Clone: TInlineElement; override;
    function CodeLabel: UnicodeString; override;
    function Kind: TInlineKind; override;
    destructor Destroy; override;
    property Content: TDocument read FContent;
    property Endnote: Boolean read FEndnote;
  end;

function DocPos(AParagraph, AElement, AOffset: Integer): TDocumentPosition;

{ Structural equality, ignoring runtime IDs. }
function DocumentsEqual(A, B: TDocument): Boolean;
{ Equality of the paragraphs only (not defaults, title, legal filing or sheet). }
function ContentsEqual(A, B: TDocument): Boolean;
{ An independent copy: defaults, title, legal filing, sheet and every paragraph. }
function CopyDocument(ASource: TDocument): TDocument;
{ An empty document (one empty paragraph) with the given defaults: the
  content of a new header, footer or footnote. }
function NewContentDocument(const ADefaults: TDocumentDefaults): TDocument;
{ True for the codes that hold content or draw at an object character:
  never removed as "redundant". }
function IsStructuralCode(AKind: TInlineKind): Boolean;

implementation

uses
  UnicodeUtils, ParagraphStyles;

function DocPos(AParagraph, AElement, AOffset: Integer): TDocumentPosition;
begin
  Result.Paragraph := AParagraph;
  Result.Element := AElement;
  Result.Offset := AOffset;
end;

{ TDocumentFragment }

constructor TDocumentFragment.Create;
begin
  inherited Create;
  FParagraphs := TObjectList.Create(True);
end;

procedure TDocumentFragment.AddElement(AParagraph: Integer; E: TInlineElement);
begin
  TObjectList(FParagraphs[AParagraph]).Add(E);
end;

function TDocumentFragment.AddParagraph: Integer;
begin
  Result := FParagraphs.Add(TObjectList.Create(True));
end;

function TDocumentFragment.GetElement(AParagraph, AIndex: Integer): TInlineElement;
begin
  Result := TInlineElement(TObjectList(FParagraphs[AParagraph])[AIndex]);
end;

function TDocumentFragment.GetElementCount(AParagraph: Integer): Integer;
begin
  Result := TObjectList(FParagraphs[AParagraph]).Count;
end;

function TDocumentFragment.GetParagraphCount: Integer;
begin
  Result := FParagraphs.Count;
end;

function TDocumentFragment.IsEmpty: Boolean;
begin
  Result := (ParagraphCount <= 1) and ((ParagraphCount = 0) or (ElementCount[0] = 0));
end;

function TDocumentFragment.PlainText: UnicodeString;
var
  PI, EI: Integer;
begin
  Result := '';
  for PI := 0 to ParagraphCount - 1 do
  begin
    if PI > 0 then
      Result := Result + #10;
    for EI := 0 to ElementCount[PI] - 1 do
      if Elements[PI, EI].Kind = ikText then
        Result := Result + TTextElement(Elements[PI, EI]).Text;
  end;
end;

destructor TDocumentFragment.Destroy;
begin
  FParagraphs.Free;
  inherited Destroy;
end;

{ TParagraph }

constructor TParagraph.Create(AOwner: TDocument);
begin
  inherited Create;
  FOwner := AOwner;
  FElements := TObjectList.Create(True);
end;

function TParagraph.GetCount: Integer;
begin
  Result := FElements.Count;
end;

function TParagraph.GetItem(AIndex: Integer): TInlineElement;
begin
  Result := TInlineElement(FElements[AIndex]);
end;

function TParagraph.PlainText: UnicodeString;
var
  I: Integer;
begin
  Result := '';
  for I := 0 to Count - 1 do
    if Items[I].Kind = ikText then
      Result := Result + TTextElement(Items[I]).Text;
end;

function TParagraph.TextLength: Integer;
var
  I: Integer;
begin
  Result := 0;
  for I := 0 to Count - 1 do
    if Items[I].Kind = ikText then
      Inc(Result, CodePointLength(TTextElement(Items[I]).Text));
end;

destructor TParagraph.Destroy;
begin
  FElements.Free;
  inherited Destroy;
end;

{ TDocument }

procedure Touch(P: TParagraph);
begin
  Inc(P.FRevision);
end;

constructor TDocument.Create;
begin
  inherited Create;
  FParagraphs := TObjectList.Create(True);
  Reset;
end;

procedure TDocument.AddStyle(const AStyle: IParagraphStyle);
var
  I: Integer;
begin
  for I := 0 to High(FStyles) do
    if FStyles[I].Id = AStyle.Id then
    begin
      FStyles[I] := AStyle;
      StylesChanged;
      Exit;
    end;
  SetLength(FStyles, Length(FStyles) + 1);
  FStyles[High(FStyles)] := AStyle;
  StylesChanged;
end;

procedure TDocument.Adopt(E: TInlineElement);
begin
  if E.ID = 0 then
  begin
    E.ID := FNextID;
    Inc(FNextID);
  end
  else if E.ID >= FNextID then
    FNextID := E.ID + 1;
end;

procedure TDocument.AppendElement(P: TParagraph; E: TInlineElement);
begin
  if E.Kind = ikText then
  begin
    E.Free;
    raise EDocumentError.Create('Use AppendText for text');
  end;
  Adopt(E);
  P.FElements.Add(E);
  Touch(P);
end;

function TDocument.AppendParagraph: TParagraph;
begin
  Result := NewParagraphObject;
  FParagraphs.Add(Result);
end;

procedure TDocument.AppendText(P: TParagraph; const AText: UnicodeString);
var
  Last: TInlineElement;
  T: TTextElement;
begin
  if AText = '' then
    Exit;
  if not IsStorableText(AText) then
    raise EDocumentError.Create('Text contains characters that cannot be stored');
  if P.Count > 0 then
    Last := P[P.Count - 1]
  else
    Last := nil;
  if (Last <> nil) and (Last.Kind = ikText) then
    TTextElement(Last).Text := TTextElement(Last).Text + AText
  else
  begin
    T := TTextElement.Create(AText);
    Adopt(T);
    P.FElements.Add(T);
  end;
  Touch(P);
end;

procedure TDocument.CheckParagraphIndex(AIndex: Integer);
begin
  if (AIndex < 0) or (AIndex >= FParagraphs.Count) then
    raise EDocumentError.CreateFmt('Paragraph index %d is out of range (0..%d)',
      [AIndex, FParagraphs.Count - 1]);
end;

procedure TDocument.ClearContent;
begin
  FParagraphs.Clear;
  FParagraphs.Add(NewParagraphObject);
end;

function TDocument.ElementTextLength(E: TInlineElement): Integer;
begin
  if E.Kind = ikText then
    Result := CodePointLength(TTextElement(E).Text)
  else
    Result := 0;
end;

function TDocument.FindStyle(const AId: UnicodeString): IParagraphStyle;
var
  I: Integer;
begin
  for I := 0 to High(FStyles) do
    if FStyles[I].Id = AId then
      Exit(FStyles[I]);
  Result := nil;
end;

function TDocument.FindStyleByName(const AName: UnicodeString): IParagraphStyle;
var
  I: Integer;
  N: UnicodeString;
begin
  N := WideLowerCase(Trim(AName));
  for I := 0 to High(FStyles) do
    if WideLowerCase(FStyles[I].Name) = N then
      Exit(FStyles[I]);
  Result := nil;
end;

function TDocument.GetDefaults: TDocumentDefaults;
begin
  Result := FDefaults;
  if FSheet.Active and SheetFormValid(FSheet) then
    Result.PageSetup := SheetPageSetup(FSheet);
end;

function TDocument.GetParagraph(AIndex: Integer): TParagraph;
begin
  CheckParagraphIndex(AIndex);
  Result := TParagraph(FParagraphs[AIndex]);
end;

function TDocument.GetParagraphCount: Integer;
begin
  Result := FParagraphs.Count;
end;

function TDocument.GetStyle(AIndex: Integer): IParagraphStyle;
begin
  Result := FStyles[AIndex];
end;

function TDocument.GetStyleCount: Integer;
begin
  Result := Length(FStyles);
end;

function TDocument.IndexOfStyle(const AId: UnicodeString): Integer;
begin
  for Result := 0 to High(FStyles) do
    if FStyles[Result].Id = AId then
      Exit;
  Result := -1;
end;

procedure TDocument.InsertStyle(AIndex: Integer; const AStyle: IParagraphStyle);
var
  J: Integer;
begin
  if AIndex < 0 then
    AIndex := 0;
  if AIndex > Length(FStyles) then
    AIndex := Length(FStyles);
  SetLength(FStyles, Length(FStyles) + 1);
  for J := High(FStyles) downto AIndex + 1 do
    FStyles[J] := FStyles[J - 1];
  FStyles[AIndex] := AStyle;
  StylesChanged;
end;

function TDocument.NewParagraphObject: TParagraph;
begin
  Inc(FNextParagraphID);
  Result := TParagraph.Create(Self);
  Result.FID := FNextParagraphID;
end;

function TDocument.NewStyleId: UnicodeString;
var
  N: Integer;
begin
  N := 1;
  while FindStyle('User' + UnicodeString(IntToStr(N))) <> nil do
    Inc(N);
  Result := 'User' + UnicodeString(IntToStr(N));
end;

procedure TDocument.RemoveStyle(const AId: UnicodeString);
var
  I, J: Integer;
begin
  for I := 0 to High(FStyles) do
    if FStyles[I].Id = AId then
    begin
      for J := I to High(FStyles) - 1 do
        FStyles[J] := FStyles[J + 1];
      SetLength(FStyles, Length(FStyles) - 1);
      StylesChanged;
      Exit;
    end;
end;

procedure TDocument.Reset;
begin
  FSheet := NoSheet;
  FDefaults := StandardDefaults;
  Inc(FDefaultsRevision);
  FStyles := NewBuiltinStyles;
  Inc(FStylesRevision);
  FTitle := '';
  FLegalFiling := False;
  FFootnoteStyle := psArabic;
  FEndnoteStyle := psLowerRoman;
  FNoteSeparator := DefaultNoteSeparator;
  FNextID := 1;
  ClearContent;
end;

procedure TDocument.SetDefaults(const AValue: TDocumentDefaults);
begin
  FDefaults := AValue;
  Inc(FDefaultsRevision);
end;

procedure TDocument.SetSheet(const AValue: TSheetForm);
begin
  FSheet := CopySheetForm(AValue);
  Inc(FDefaultsRevision);
end;

procedure TDocument.SetStyles(const AStyles: TParagraphStyleArray);
begin
  FStyles := Copy(AStyles);
  StylesChanged;
end;

procedure TDocument.ShareStyles(ASource: TDocument);
begin
  SetStyles(ASource.FStyles);
end;

procedure TDocument.StylesChanged;
begin
  Inc(FStylesRevision);
end;

destructor TDocument.Destroy;
begin
  FParagraphs.Free;
  inherited Destroy;
end;

{ Positions }

{ Returns the index of the element boundary at Pos, splitting a text element
  if Pos is inside one. }
function TDocument.BoundaryIndex(P: TParagraph; const Pos: TDocumentPosition;
  out Split: Boolean): Integer;
var
  E: TInlineElement;
  T, Tail: TTextElement;
  L, CutIdx: Integer;
begin
  Split := False;
  if Pos.Element >= P.Count then
    Exit(P.Count);
  E := P[Pos.Element];
  if E.Kind <> ikText then
    Exit(Pos.Element);
  L := ElementTextLength(E);
  if Pos.Offset = 0 then
    Exit(Pos.Element);
  if Pos.Offset >= L then
    Exit(Pos.Element + 1);
  T := TTextElement(E);
  CutIdx := CodePointToIndex(T.Text, Pos.Offset);
  Tail := TTextElement.Create(Copy(T.Text, CutIdx, MaxInt));
  Adopt(Tail);
  T.Text := Copy(T.Text, 1, CutIdx - 1);
  P.FElements.Insert(Pos.Element + 1, Tail);
  Touch(P);
  Split := True;
  Result := Pos.Element + 1;
end;

procedure TDocument.CheckPosition(const Pos: TDocumentPosition);
begin
  if not IsValidPosition(Pos) then
    raise EDocumentError.CreateFmt('Invalid document position (%d, %d, %d)',
      [Pos.Paragraph, Pos.Element, Pos.Offset]);
end;

function TDocument.ComparePositions(const A, B: TDocumentPosition): Integer;

  { Ordering inside a paragraph is (Key, Sub).  The end of a text element
    equals the start of the next element, so both get the same key; a point
    strictly inside a text element gets an odd key and its code point
    offset as Sub. }
  procedure KeyOf(const Pos: TDocumentPosition; out AKey, ASub: Integer);
  var
    P: TParagraph;
    L: Integer;
  begin
    P := TParagraph(FParagraphs[Pos.Paragraph]);
    ASub := 0;
    if Pos.Element >= P.Count then
    begin
      AKey := P.Count * 2;
      Exit;
    end;
    L := ElementTextLength(P[Pos.Element]);
    if Pos.Offset = 0 then
      AKey := Pos.Element * 2
    else if Pos.Offset >= L then
      AKey := (Pos.Element + 1) * 2
    else
    begin
      AKey := Pos.Element * 2 + 1;
      ASub := Pos.Offset;
    end;
  end;

var
  KA, SA, KB, SB: Integer;
begin
  CheckPosition(A);
  CheckPosition(B);
  if A.Paragraph <> B.Paragraph then
  begin
    if A.Paragraph < B.Paragraph then Exit(-1) else Exit(1);
  end;
  KeyOf(A, KA, SA);
  KeyOf(B, KB, SB);
  if KA <> KB then
  begin
    if KA < KB then Exit(-1) else Exit(1);
  end;
  if SA < SB then Result := -1
  else if SA > SB then Result := 1
  else Result := 0;
end;

function TDocument.IsValidPosition(const Pos: TDocumentPosition): Boolean;
var
  P: TParagraph;
begin
  Result := False;
  if (Pos.Paragraph < 0) or (Pos.Paragraph >= FParagraphs.Count) then
    Exit;
  P := TParagraph(FParagraphs[Pos.Paragraph]);
  if (Pos.Element < 0) or (Pos.Element > P.Count) then
    Exit;
  if Pos.Element = P.Count then
    Result := Pos.Offset = 0
  else
    Result := (Pos.Offset >= 0) and (Pos.Offset <= ElementTextLength(P[Pos.Element]));
end;

{ Restores the "no adjacent text, no empty text" invariant around the
  boundary at AIndex and returns the position that boundary has afterwards. }
function TDocument.JoinAt(P: TParagraph; AIndex: Integer): TDocumentPosition;
var
  Prev, Next: TInlineElement;
  PrevLen: Integer;
begin
  Touch(P);
  Result.Paragraph := FParagraphs.IndexOf(P);
  Result.Element := AIndex;
  Result.Offset := 0;
  if (AIndex > 0) and (AIndex < P.Count) then
  begin
    Prev := P[AIndex - 1];
    Next := P[AIndex];
    if (Prev.Kind = ikText) and (Next.Kind = ikText) then
    begin
      PrevLen := ElementTextLength(Prev);
      TTextElement(Prev).Text := TTextElement(Prev).Text + TTextElement(Next).Text;
      P.FElements.Delete(AIndex);
      Result.Element := AIndex - 1;
      Result.Offset := PrevLen;
    end;
  end;
end;

procedure TDocument.MergeAdjacentText(P: TParagraph);
var
  I: Integer;
begin
  Touch(P);
  I := P.Count - 1;
  while I > 0 do
  begin
    if (P[I].Kind = ikText) and (P[I - 1].Kind = ikText) then
    begin
      TTextElement(P[I - 1]).Text := TTextElement(P[I - 1]).Text + TTextElement(P[I]).Text;
      P.FElements.Delete(I);
    end;
    Dec(I);
  end;
  for I := P.Count - 1 downto 0 do
    if (P[I].Kind = ikText) and (TTextElement(P[I]).Text = '') then
      P.FElements.Delete(I);
end;

{ Editing }

function TDocument.DeleteRange(const A, B: TDocumentPosition): TDocumentPosition;
var
  From, Till: TDocumentPosition;
  P1, P2: TParagraph;
  B1, B2, I: Integer;
  Split: Boolean;
begin
  CheckPosition(A);
  CheckPosition(B);
  case ComparePositions(A, B) of
    0: Exit(A);
    -1: begin From := A; Till := B; end;
  else
    begin From := B; Till := A; end;
  end;

  P1 := TParagraph(FParagraphs[From.Paragraph]);
  P2 := TParagraph(FParagraphs[Till.Paragraph]);
  Touch(P1);
  Touch(P2);

  if P1 = P2 then
  begin
    { Split at the later point first, then the earlier; the earlier split can
      shift the later boundary by one. }
    B2 := BoundaryIndex(P2, Till, Split);
    B1 := BoundaryIndex(P1, From, Split);
    if Split then
      Inc(B2);
    for I := B2 - 1 downto B1 do
      P1.FElements.Delete(I);
    Exit(JoinAt(P1, B1));
  end;

  B2 := BoundaryIndex(P2, Till, Split);
  B1 := BoundaryIndex(P1, From, Split);
  { Tail of the first paragraph. }
  for I := P1.Count - 1 downto B1 do
    P1.FElements.Delete(I);
  { Whole paragraphs in between. }
  for I := Till.Paragraph - 1 downto From.Paragraph + 1 do
    FParagraphs.Delete(I);
  { Head of the last paragraph. }
  for I := B2 - 1 downto 0 do
    P2.FElements.Delete(I);
  { Move what is left of the last paragraph onto the first. }
  while P2.Count > 0 do
  begin
    P1.FElements.Add(P2.FElements.Extract(P2.FElements[0]));
  end;
  FParagraphs.Delete(From.Paragraph + 1);
  Result := JoinAt(P1, B1);
end;

function TDocument.InsertCode(const Pos: TDocumentPosition;
  ACode: TInlineElement): TDocumentPosition;
var
  P: TParagraph;
  Idx: Integer;
  Split: Boolean;
begin
  if ACode.IsCode = False then
  begin
    ACode.Free;
    raise EDocumentError.Create('InsertCode needs a formatting code; use InsertText for text');
  end;
  try
    CheckPosition(Pos);
  except
    ACode.Free;
    raise;
  end;
  P := TParagraph(FParagraphs[Pos.Paragraph]);
  Idx := BoundaryIndex(P, Pos, Split);
  Touch(P);
  Adopt(ACode);
  P.FElements.Insert(Idx, ACode);
  Result := DocPos(Pos.Paragraph, Idx + 1, 0);
end;

function TDocument.InsertText(const Pos: TDocumentPosition;
  const AText: UnicodeString): TDocumentPosition;
var
  P: TParagraph;
  T: TTextElement;
  CutIdx, OldLen: Integer;
  PrevElem: TInlineElement;
begin
  CheckPosition(Pos);
  if not IsStorableText(AText) then
    raise EDocumentError.Create('Text contains line breaks, control characters ' +
      'or malformed UTF-16; use SplitParagraph for paragraph breaks');
  if AText = '' then
    Exit(Pos);
  P := TParagraph(FParagraphs[Pos.Paragraph]);
  Touch(P);

  if (Pos.Element < P.Count) and (P[Pos.Element].Kind = ikText) then
  begin
    T := TTextElement(P[Pos.Element]);
    CutIdx := CodePointToIndex(T.Text, Pos.Offset);
    T.Text := Copy(T.Text, 1, CutIdx - 1) + AText + Copy(T.Text, CutIdx, MaxInt);
    Exit(DocPos(Pos.Paragraph, Pos.Element, Pos.Offset + CodePointLength(AText)));
  end;

  { Before a code, or at the end of the paragraph. }
  if Pos.Element > 0 then
    PrevElem := P[Pos.Element - 1]
  else
    PrevElem := nil;
  if (PrevElem <> nil) and (PrevElem.Kind = ikText) then
  begin
    T := TTextElement(PrevElem);
    OldLen := CodePointLength(T.Text);
    T.Text := T.Text + AText;
    Exit(DocPos(Pos.Paragraph, Pos.Element - 1, OldLen + CodePointLength(AText)));
  end;
  T := TTextElement.Create(AText);
  Adopt(T);
  P.FElements.Insert(Pos.Element, T);
  Result := DocPos(Pos.Paragraph, Pos.Element, CodePointLength(AText));
end;

function TDocument.MergeWithNext(AIndex: Integer): TDocumentPosition;
var
  P, NP: TParagraph;
  JoinIdx: Integer;
begin
  CheckParagraphIndex(AIndex);
  if AIndex + 1 >= FParagraphs.Count then
    raise EDocumentError.Create('There is no next paragraph to merge');
  P := TParagraph(FParagraphs[AIndex]);
  NP := TParagraph(FParagraphs[AIndex + 1]);
  JoinIdx := P.Count;
  Touch(P);
  while NP.Count > 0 do
    P.FElements.Add(NP.FElements.Extract(NP.FElements[0]));
  FParagraphs.Delete(AIndex + 1);
  Result := JoinAt(P, JoinIdx);
end;

function TDocument.RemoveElement(AParagraph, AElement: Integer): TDocumentPosition;
var
  P: TParagraph;
begin
  CheckParagraphIndex(AParagraph);
  P := TParagraph(FParagraphs[AParagraph]);
  if (AElement < 0) or (AElement >= P.Count) then
    raise EDocumentError.CreateFmt('Element index %d is out of range', [AElement]);
  P.FElements.Delete(AElement);
  Touch(P);
  Result := JoinAt(P, AElement);
end;

function TDocument.SplitParagraph(const Pos: TDocumentPosition): TDocumentPosition;
var
  P, NP: TParagraph;
  Idx: Integer;
  Split: Boolean;
begin
  CheckPosition(Pos);
  P := TParagraph(FParagraphs[Pos.Paragraph]);
  Idx := BoundaryIndex(P, Pos, Split);
  Touch(P);
  NP := NewParagraphObject;
  FParagraphs.Insert(Pos.Paragraph + 1, NP);
  while P.Count > Idx do
    NP.FElements.Add(P.FElements.Extract(P.FElements[Idx]));
  Result := DocPos(Pos.Paragraph + 1, 0, 0);
end;

{ Fragments }

function TDocument.ExtractFragment(const A, B: TDocumentPosition): TDocumentFragment;
var
  From, Till: TDocumentPosition;
  PI, EI, Fi, Lo, Hi: Integer;
  P: TParagraph;
  E: TInlineElement;
begin
  CheckPosition(A);
  CheckPosition(B);
  if ComparePositions(A, B) <= 0 then
  begin
    From := A;
    Till := B;
  end
  else
  begin
    From := B;
    Till := A;
  end;
  Result := TDocumentFragment.Create;
  try
    if ComparePositions(From, Till) = 0 then
    begin
      Result.AddParagraph;
      Exit;
    end;
    for PI := From.Paragraph to Till.Paragraph do
    begin
      Fi := Result.AddParagraph;
      P := TParagraph(FParagraphs[PI]);
      for EI := 0 to P.Count - 1 do
      begin
        if (PI = From.Paragraph) and (EI < From.Element) then
          Continue;
        if (PI = Till.Paragraph) and (EI > Till.Element) then
          Break;
        E := P[EI];
        if E.Kind = ikText then
        begin
          Lo := 0;
          Hi := ElementTextLength(E);
          if (PI = From.Paragraph) and (EI = From.Element) then
            Lo := From.Offset;
          if (PI = Till.Paragraph) and (EI = Till.Element) then
            Hi := Till.Offset;
          if Hi > Lo then
            Result.AddElement(Fi, TTextElement.Create(
              CopyCodePoints(TTextElement(E).Text, Lo, Hi - Lo)));
        end
        else
        begin
          if (PI = Till.Paragraph) and (EI = Till.Element) then
            Break;   { the range ends just before this code }
          Result.AddElement(Fi, E.Clone);
        end;
      end;
    end;
  except
    Result.Free;
    raise;
  end;
end;

function TDocument.InsertFragment(const Pos: TDocumentPosition;
  AFragment: TDocumentFragment; KeepIDs: Boolean): TDocumentPosition;
var
  Cur: TDocumentPosition;
  PI, EI: Integer;
  E: TInlineElement;
  C: TInlineElement;
begin
  CheckPosition(Pos);
  Cur := Pos;
  for PI := 0 to AFragment.ParagraphCount - 1 do
  begin
    if PI > 0 then
      Cur := SplitParagraph(Cur);
    for EI := 0 to AFragment.ElementCount[PI] - 1 do
    begin
      E := AFragment.Elements[PI, EI];
      if E.Kind = ikText then
        Cur := InsertText(Cur, TTextElement(E).Text)
      else
      begin
        C := E.Clone;
        if not KeepIDs then
          C.ID := 0;
        Cur := InsertCode(Cur, C);
      end;
    end;
  end;
  Result := Cur;
end;

{ Slots }

function TDocument.ItemIsCode(AParagraph: Integer): TBooleanDynArray;
var
  P: TParagraph;
  I, J, K, N: Integer;
begin
  CheckParagraphIndex(AParagraph);
  P := TParagraph(FParagraphs[AParagraph]);
  Result := nil;
  SetLength(Result, SlotCount(AParagraph));
  K := 0;
  for I := 0 to P.Count - 1 do
    if P[I].Kind = ikText then
    begin
      N := CodePointLength(TTextElement(P[I]).Text);
      for J := 1 to N do
      begin
        Result[K] := False;
        Inc(K);
      end;
    end
    else
    begin
      Result[K] := True;
      Inc(K);
    end;
end;

function TDocument.PositionToSlot(const Pos: TDocumentPosition): Integer;
var
  P: TParagraph;
  I: Integer;
begin
  CheckPosition(Pos);
  P := TParagraph(FParagraphs[Pos.Paragraph]);
  Result := 0;
  for I := 0 to Pos.Element - 1 do
    if P[I].Kind = ikText then
      Inc(Result, CodePointLength(TTextElement(P[I]).Text))
    else
      Inc(Result);
  if (Pos.Element < P.Count) and (P[Pos.Element].Kind = ikText) then
    Inc(Result, Pos.Offset);
end;

function TDocument.SlotCount(AParagraph: Integer): Integer;
var
  P: TParagraph;
  I: Integer;
begin
  CheckParagraphIndex(AParagraph);
  P := TParagraph(FParagraphs[AParagraph]);
  Result := 0;
  for I := 0 to P.Count - 1 do
    if P[I].Kind = ikText then
      Inc(Result, CodePointLength(TTextElement(P[I]).Text))
    else
      Inc(Result);
end;

function TDocument.SlotToPosition(AParagraph, ASlot: Integer): TDocumentPosition;
var
  P: TParagraph;
  I, Acc, N: Integer;
begin
  CheckParagraphIndex(AParagraph);
  if (ASlot < 0) or (ASlot > SlotCount(AParagraph)) then
    raise EDocumentError.CreateFmt('Slot %d is out of range for paragraph %d',
      [ASlot, AParagraph]);
  P := TParagraph(FParagraphs[AParagraph]);
  Acc := 0;
  for I := 0 to P.Count - 1 do
  begin
    if Acc = ASlot then
      Exit(DocPos(AParagraph, I, 0));
    if P[I].Kind = ikText then
      N := CodePointLength(TTextElement(P[I]).Text)
    else
      N := 1;
    if ASlot < Acc + N then
      Exit(DocPos(AParagraph, I, ASlot - Acc));
    Inc(Acc, N);
  end;
  Result := DocPos(AParagraph, P.Count, 0);
end;

{ Formatting }

function TDocument.GetFormattingAt(const Pos: TDocumentPosition): TFormattingState;
var
  PI, EI: Integer;
  P: TParagraph;
begin
  CheckPosition(Pos);
  Result := DefaultFormattingState(Defaults);
  for PI := 0 to Pos.Paragraph do
  begin
    P := TParagraph(FParagraphs[PI]);
    for EI := 0 to P.Count - 1 do
    begin
      if (PI = Pos.Paragraph) and (EI >= Pos.Element) then
        Break;
      ApplyElement(Result, P[EI]);
    end;
    if PI < Pos.Paragraph then
      EndParagraph(Result);
  end;
end;

function TDocument.Normalize: Integer;
var
  Refs: TElementRefArray;
  I, PI: Integer;
  P: TParagraph;
begin
  Refs := RedundantCodes;
  { Backwards, so earlier indexes stay valid. }
  for I := High(Refs) downto 0 do
  begin
    P := TParagraph(FParagraphs[Refs[I].Paragraph]);
    P.FElements.Delete(Refs[I].Element);
    Touch(P);
  end;
  Result := Length(Refs);
  for PI := 0 to FParagraphs.Count - 1 do
    MergeAdjacentText(TParagraph(FParagraphs[PI]));
end;

function TDocument.RedundantCodes: TElementRefArray;
var
  State, Trial: TFormattingState;
  PI, EI: Integer;
  P: TParagraph;
  E: TInlineElement;

  function OverridesStyle: Boolean;
  var
    Prop: TFormattingProperty;
  begin
    for Prop := Low(TFormattingProperty) to High(TFormattingProperty) do
      if (Trial.Sources[Prop].ElementID = E.ID) and
        (State.Sources[Prop].Origin = poStyle) then
        Exit(True);
    Result := False;
  end;

begin
  Result := nil;
  State := DefaultFormattingState(Defaults);
  for PI := 0 to FParagraphs.Count - 1 do
  begin
    P := TParagraph(FParagraphs[PI]);
    for EI := 0 to P.Count - 1 do
    begin
      E := P[EI];
      if E.Kind = ikStyle then
        { Never removed, but applied: what the style sets is in force. }
        ApplyElement(State, E)
      else if E.IsCode and not IsStructuralCode(E.Kind) then
      begin
        Trial := State;
        if ApplyElement(Trial, E) or OverridesStyle then
          State := Trial
        else
        begin
          SetLength(Result, Length(Result) + 1);
          Result[High(Result)].Paragraph := PI;
          Result[High(Result)].Element := EI;
        end;
      end;
    end;
    EndParagraph(State);
  end;
end;

{ Equality }

{ The first words of a content document, for Reveal Codes. }
function ContentPreview(ADoc: TDocument): UnicodeString;
const
  MaxLen = 40;
var
  PI: Integer;
  T: UnicodeString;
begin
  Result := '';
  if ADoc = nil then
    Exit;
  for PI := 0 to ADoc.ParagraphCount - 1 do
  begin
    T := Trim(ADoc.Paragraphs[PI].PlainText);
    T := UnicodeStringReplace(T, WideChar($FFFC), '', [rfReplaceAll]);
    if T = '' then
      Continue;
    if Result <> '' then
      Result := Result + ' ';
    Result := Result + T;
    if Length(Result) > MaxLen then
      Break;
  end;
  if Length(Result) > MaxLen then
    Result := Copy(Result, 1, MaxLen - 3) + '...';
end;

function CopyDocument(ASource: TDocument): TDocument;
var
  PI, EI: Integer;
  P: TParagraph;
  E: TInlineElement;
begin
  Result := TDocument.Create;
  try
    Result.Defaults := ASource.Defaults;
    Result.Title := ASource.Title;
    Result.LegalFiling := ASource.LegalFiling;
    Result.FootnoteStyle := ASource.FootnoteStyle;
    Result.EndnoteStyle := ASource.EndnoteStyle;
    Result.NoteSeparator := ASource.NoteSeparator;
    Result.Sheet := ASource.Sheet;
    { The same style objects: the copied [STYLE] codes refer to them. }
    Result.ShareStyles(ASource);
    for PI := 0 to ASource.ParagraphCount - 1 do
    begin
      if PI = 0 then
        P := Result.Paragraphs[0]
      else
        P := Result.AppendParagraph;
      for EI := 0 to ASource.Paragraphs[PI].Count - 1 do
      begin
        E := ASource.Paragraphs[PI][EI];
        if E.Kind = ikText then
          Result.AppendText(P, TTextElement(E).Text)
        else
          Result.AppendElement(P, E.Clone);
      end;
    end;
  except
    Result.Free;
    raise;
  end;
end;

function ElementsEqual(A, B: TInlineElement): Boolean;
begin
  Result := False;
  if A.Kind <> B.Kind then
    Exit;
  case A.Kind of
    ikText: Result := TTextElement(A).Text = TTextElement(B).Text;
    ikToggle: Result := (TToggleElement(A).Toggle = TToggleElement(B).Toggle) and
      (TToggleElement(A).IsOn = TToggleElement(B).IsOn);
    ikFontFamily: Result := TFontFamilyElement(A).Family = TFontFamilyElement(B).Family;
    ikFontSize: Result := FontSizeEquals(TFontSizeElement(A).Size, TFontSizeElement(B).Size);
    ikLanguage: Result := TLanguageElement(A).Tag = TLanguageElement(B).Tag;
    ikStyle: Result := TStyleElement(A).Style = TStyleElement(B).Style;
    ikDirection: Result := TDirectionElement(A).Direction = TDirectionElement(B).Direction;
    ikAlignment: Result := TAlignmentElement(A).Align = TAlignmentElement(B).Align;
    ikIndent: Result := (TIndentElement(A).Left = TIndentElement(B).Left) and
      (TIndentElement(A).Right = TIndentElement(B).Right) and
      (TIndentElement(A).First = TIndentElement(B).First);
    ikSpacing: Result := (TSpacingElement(A).Before = TSpacingElement(B).Before) and
      (TSpacingElement(A).After = TSpacingElement(B).After) and
      (TSpacingElement(A).Line = TSpacingElement(B).Line);
    ikLineHeight: Result := TLineHeightElement(A).Height = TLineHeightElement(B).Height;
    ikPleading: Result := (TPleadingElement(A).Lines = TPleadingElement(B).Lines) and
      (TPleadingElement(A).Spacing = TPleadingElement(B).Spacing);
    ikTabSet: Result := TabSetEqual(TTabSetElement(A).Tabs, TTabSetElement(B).Tabs);
    ikPageSetup: Result := PageSetupEquals(TPageSetupElement(A).Setup, TPageSetupElement(B).Setup);
    ikPageBreak: Result := True;
    ikColumns: Result := ColumnDefEquals(TColumnsElement(A).Def, TColumnsElement(B).Def);
    ikColumnBreak: Result := True;
    ikHorzLine: Result := LineOptionsEqual(THorzLineElement(A).Options,
      THorzLineElement(B).Options);
    ikEndnotePlace: Result := TEndnotePlaceElement(A).Restart = TEndnotePlaceElement(B).Restart;
    ikTableDef: Result := TableDefEquals(TTableDefElement(A).Def, TTableDefElement(B).Def);
    ikTableRow, ikTableOff: Result := True;
    ikTableCell: Result := (TTableCellElement(A).OwnLines = TTableCellElement(B).OwnLines) and
      (TTableCellElement(A).Lines = TTableCellElement(B).Lines) and
      (TTableCellElement(A).Span = TTableCellElement(B).Span);
    ikImage: Result := SameImage(TImageElement(A).Image, TImageElement(B).Image) and
      (TImageElement(A).Width = TImageElement(B).Width) and
      PlacementEquals(TImageElement(A).Placement, TImageElement(B).Placement);
    ikHeaderFooter: Result :=
      (THeaderFooterElement(A).Which = THeaderFooterElement(B).Which) and
      (THeaderFooterElement(A).Occurrence = THeaderFooterElement(B).Occurrence) and
      ContentsEqual(THeaderFooterElement(A).Content, THeaderFooterElement(B).Content);
    ikFootnote: Result := (TFootnoteElement(A).Endnote = TFootnoteElement(B).Endnote) and
      ContentsEqual(TFootnoteElement(A).Content, TFootnoteElement(B).Content);
    ikPageNumber: Result := True;
    ikPageNumbering: Result :=
      (TPageNumberingElement(A).Action = TPageNumberingElement(B).Action) and
      (TPageNumberingElement(A).Position = TPageNumberingElement(B).Position) and
      (TPageNumberingElement(A).Style = TPageNumberingElement(B).Style) and
      (TPageNumberingElement(A).Number = TPageNumberingElement(B).Number) and
      (TPageNumberingElement(A).Suppress = TPageNumberingElement(B).Suppress);
    ikList: Result := (TListElement(A).Style = TListElement(B).Style) and
      (TListElement(A).Level = TListElement(B).Level) and
      (TListElement(A).Start = TListElement(B).Start) and
      (TListElement(A).Scheme = TListElement(B).Scheme);
    ikUnknown: Result := (TUnknownElement(A).Name = TUnknownElement(B).Name) and
      (TUnknownElement(A).RawXml = TUnknownElement(B).RawXml);
  end;
end;

function ContentsEqual(A, B: TDocument): Boolean;
var
  PI, EI: Integer;
begin
  Result := False;
  if A.ParagraphCount <> B.ParagraphCount then
    Exit;
  for PI := 0 to A.ParagraphCount - 1 do
  begin
    if A.Paragraphs[PI].Count <> B.Paragraphs[PI].Count then
      Exit;
    for EI := 0 to A.Paragraphs[PI].Count - 1 do
      if not ElementsEqual(A.Paragraphs[PI][EI], B.Paragraphs[PI][EI]) then
        Exit;
  end;
  Result := True;
end;

function IsStructuralCode(AKind: TInlineKind): Boolean;
begin
  { A style code is kept even where it changes nothing: it says what the
    paragraph is (a heading), which exports and later style edits need. }
  Result := AKind in [ikUnknown, ikPageBreak, ikColumnBreak, ikHeaderFooter, ikFootnote, ikPageNumber,
    ikPageNumbering, ikTableDef, ikTableRow, ikTableCell, ikTableOff, ikStyle, ikEndnotePlace,
    ikHorzLine, ikPleading];
end;

function NewContentDocument(const ADefaults: TDocumentDefaults): TDocument;
begin
  Result := TDocument.Create;
  Result.Defaults := ADefaults;
end;

{ THeaderFooterElement }

constructor THeaderFooterElement.Create(AWhich: THeaderFooterKind;
  AOccurrence: THFOccurrence; AContent: TDocument);
begin
  inherited Create;
  FWhich := AWhich;
  FOccurrence := AOccurrence;
  FContent := AContent;
  if FContent = nil then
    FContent := TDocument.Create;
end;

function THeaderFooterElement.Clone: TInlineElement;
begin
  Result := THeaderFooterElement.Create(FWhich, FOccurrence, CopyDocument(FContent));
  Result.ID := ID;
end;

function THeaderFooterElement.CodeLabel: UnicodeString;
const
  Names: array[THeaderFooterKind] of UnicodeString = ('HEADER A', 'HEADER B',
    'FOOTER A', 'FOOTER B');
  Occ: array[THFOccurrence] of UnicodeString = ('every page', 'odd pages',
    'even pages', 'discontinue');
var
  Pre: UnicodeString;
begin
  Result := Names[FWhich] + ': ' + Occ[FOccurrence];
  if FOccurrence <> hoDiscontinue then
  begin
    Pre := ContentPreview(FContent);
    if Pre <> '' then
      Result := Result + ' "' + Pre + '"';
  end;
end;

function THeaderFooterElement.IsHeader: Boolean;
begin
  Result := FWhich in [hfHeaderA, hfHeaderB];
end;

function THeaderFooterElement.Kind: TInlineKind;
begin
  Result := ikHeaderFooter;
end;

destructor THeaderFooterElement.Destroy;
begin
  FContent.Free;
  inherited Destroy;
end;

{ TFootnoteElement }

constructor TFootnoteElement.Create(AContent: TDocument; AEndnote: Boolean);
begin
  inherited Create;
  FEndnote := AEndnote;
  FContent := AContent;
  if FContent = nil then
    FContent := TDocument.Create;
end;

function TFootnoteElement.Clone: TInlineElement;
begin
  Result := TFootnoteElement.Create(CopyDocument(FContent), FEndnote);
  Result.ID := ID;
end;

function TFootnoteElement.CodeLabel: UnicodeString;
var
  Pre: UnicodeString;
begin
  if FEndnote then
    Result := 'ENDNOTE'
  else
    Result := 'FOOTNOTE';
  Pre := ContentPreview(FContent);
  if Pre <> '' then
    Result := Result + ': "' + Pre + '"';
end;

function TFootnoteElement.Kind: TInlineKind;
begin
  Result := ikFootnote;
end;

destructor TFootnoteElement.Destroy;
begin
  FContent.Free;
  inherited Destroy;
end;

function DocumentsEqual(A, B: TDocument): Boolean;
var
  PI, EI: Integer;
begin
  Result := False;
  if (A.Title <> B.Title) or (A.LegalFiling <> B.LegalFiling) or
    (A.FootnoteStyle <> B.FootnoteStyle) or (A.EndnoteStyle <> B.EndnoteStyle) or
    not NoteSeparatorEqual(A.NoteSeparator, B.NoteSeparator) or
    not DefaultsEqual(A.Defaults, B.Defaults) or
    not SheetFormEqual(A.Sheet, B.Sheet) then
    Exit;
  if A.ParagraphCount <> B.ParagraphCount then
    Exit;
  for PI := 0 to A.ParagraphCount - 1 do
  begin
    if A.Paragraphs[PI].Count <> B.Paragraphs[PI].Count then
      Exit;
    for EI := 0 to A.Paragraphs[PI].Count - 1 do
      if not ElementsEqual(A.Paragraphs[PI][EI], B.Paragraphs[PI][EI]) then
        Exit;
  end;
  Result := True;
end;

end.
