unit DocxFormat;

{ Word (.docx) import.

  Reads word/document.xml with the style hierarchy of word/styles.xml (document
  defaults, the default paragraph style, "based on" chains and character
  styles), the default font of the theme, numbering, and the page size and
  margins of every section.  Formatting becomes codes only where the value differs from what is
  already in force, as a person typing the document would have written them.

  What it keeps: text, bold, italic, underline, font, size, language, text
  direction, alignment, indents, spacing before and after, line spacing as a
  multiple, tab stops, page breaks and page setup.  Tables are flattened to
  their paragraphs (one per cell paragraph), a line break starts a new
  paragraph (the model has no soft break), and text boxes, comments and
  tracked deletions are left out.

  Headers and footers come from each section's references (a kind a
  section does not name is the one before it; first-page ones are not
  read): A on every page, or A on odd and B on even pages when the document
  has different even pages.  A PAGE field in them becomes [Page Number], and
  a header or footer paragraph that holds only one becomes the page
  numbering, in the section's number style (pgNumType), with its restart.
  Footnotes and endnotes become [Footnote] and [Endnote] codes.

  Numbered and bulleted paragraphs become [List] codes.  A Word list defines
  its own format for each level, OpenWP has three schemes, so the nearest is
  taken: Legal when a level shows the numbers of the levels above (1.1),
  Outline when the first level is upper-case Roman (I.), Paragraph otherwise;
  a level whose format is "none" is not a list item.  The numbers are kept:
  where OpenWP would count differently (a list restarted, or continued after
  other paragraphs) the code carries the number as its restart number.  The
  level's indent is taken off the paragraph's, since OpenWP indents list
  levels itself, and the part of an item after a line break is body text.  Pictures
  are kept (PNG and JPEG as they are, BMP, GIF and TIFF converted to PNG): an
  inline one, or a floating one with text wrapped around it, as a picture in
  the line; a floating one behind the text or without wrapping on the page,
  at the nearest of left/centre/right and top/middle/bottom.
  Exact and "at least" line heights become single spacing, and a continuous
  section break starts a new page. }

{$I defines.inc}

interface

uses
  Classes, SysUtils, DocumentModel, DocPackage;

const
  DocxExtension = '.docx';

type
  EDocxError = class(Exception);

procedure LoadDocumentFromDocxParts(Doc: TDocument; Parts: TPackageParts);
procedure LoadDocumentFromDocx(Doc: TDocument; const AFileName: string);

implementation

uses
  OwnedObjects, XmlHelpers, Math, Types, DOM, XMLRead, DocumentTokens, Formatting, Bidi,
  WpImage, ImageImport, ListNumbering, ParagraphStyles, CoreStrings;

const
  Unset = -1;

type
  TDxTab = record
    Pos: Double;
    Kind: TTabKind;
    Leader: Boolean;
    Clear: Boolean;
  end;

  TDxRun = record
    Bold, Italic, Underline, BoldCs, ItalicCs, Super: ShortInt;
    Size, SizeCs: Double;
    Font, FontCs, Lang, LangBidi: string;
  end;

  TDxPara = record
    Align: string;
    HasLeft, HasRight, HasFirst: Boolean;
    Left, Right, First: Double;
    HasBefore, HasAfter, HasLine: Boolean;
    Before, After, LineMult: Double;
    { With HasLine: Word's "exactly" line spacing in points (a [Line Height]
      code); 0 for automatic. }
    LineHeight: Double;
    PageBreakBefore, Bidi: ShortInt;
    BottomLine: ShortInt;          { w:pBdr's w:bottom: a horizontal line code }
    BottomOpt: THorzLineOptions;   { with these options }
    HasTabs: Boolean;
    Tabs: array of TDxTab;
    NumId, NumLvl: Integer;
  end;

  TDxStyle = class
  public
    Custom: Boolean;             { w:customStyle: made by the user }
    Id, Kind, BasedOn: string;
    IsDefault: Boolean;
    Name: string;                { w:name: Word knows its own styles by it }
    Para: TDxPara;
    Run: TDxRun;
    TblBorders: TDOMElement;     { a table style's w:tblBorders (in the styles part) }
  end;

  TDxLevel = record
    Fmt, Text: string;
    Start: Integer;
    Para: TDxPara;
  end;

  TDxRunPiece = record
    Text: UnicodeString;
    IsBreak, IsPageBreak, IsColBreak: Boolean;
    Run: TDxRun;
    Image: IWpImage;                 { a picture, shown by the object character in Text }
    ImgWidth: Double;
    ImgPlace: TImagePlacement;
    Code: TInlineElement;            { a footnote or page number before Text (owned) }
  end;

  { A section's header and footer parts (0 header, 1 even header, 2 footer,
    3 even footer, 4 first-page header, 5 first-page footer; '' none),
    whether it named each, whether it has a title page (w:titlePg: the first
    page's are used), and its pgNumType. }
  TDxSectHF = record
    Part: array[0..5] of string;
    Given: array[0..5] of Boolean;
    TitlePg: Boolean;
    NumFmt: string;
    NumStart: Integer;
  end;

  TDxHFState = record
    Active: Boolean;
    Occ: THFOccurrence;
    Content: TDocument;
  end;

  TDxPicture = record
    Image: IWpImage;
    Width: Double;
    Place: TImagePlacement;
  end;

  TDocxImporter = class
  private
    FAbstract: TStringList;          { abstract id -> TList of levels, as object }
    FBeforeStyle: TFormattingState;
    FBorrowed: Boolean;              { the style and numbering tables are the parent's }
    FCounters: TStringList;          { numId -> counters as "a,b,c,..." }
    FCurNumStyle: TPageNumStyle;
    FDefaultPara: string;
    FDefaultTabs: Double;
    FDoc: TDocument;
    FDocPara: TDxPara;
    FDocRun: TDxRun;
    FDropSpace: Boolean;             { a note's mark came: drop the space after it }
    FEvenOdd: Boolean;               { settings: w:evenAndOddHeaders }
    FFirstParagraph: Boolean;
    FFldDepth, FFldState: Integer;   { complex fields: nesting; 1 instruction, 2 result }
    FFldDone: Boolean;
    FFldInstr: string;
    FHF: array[THeaderFooterKind] of TDxHFState;
    FHFDone: Boolean;
    FHFSection: Integer;
    FInTbl: Boolean;
    FItemLevel, FItemNumber: Integer;
    FItemScheme: TNumberScheme;
    FItemStyle: TListStyle;          { list formatting of the paragraph being emitted }
    FListNo: TListCounters;          { the counters as OpenWP will count }
    FNotes, FEndnotes: TDOMElement;  { footnotes.xml and endnotes.xml roots }
    FNumFmts: TStringList;           { numId -> abstract id }
    FNumPos, FCurNumPos: TPageNumPosition;
    { Paragraph styles: the style of the w:p being imported (nil: none), and
      for the last paragraph made, whether it has a [STYLE] code, where, and
      the state before it (FinishStyled works out the state after it). }
    FParaStyle: IParagraphStyle;
    FParts: TPackageParts;
    FPendTbl: array of TInlineElement;   { table codes for the start of the next paragraph }
    FPieceCount: Integer;
    FPieces: array of TDxRunPiece;
    FRels: TStringList;              { relationship id = part name }
    { Headers, footers and notes. }
    FSectHF: array of TDxSectHF;
    FSection: Integer;
    FSectionCols: array of TColumnDef;
    FSectionCont: array of Boolean;   { the section starts without a new page }
    FSections: array of TPageSetup;
    FSkip: TDOMNode;                 { a paragraph not to read (a page number one) }
    FStartOverrides: TStringList;    { "numId:level" -> start number }
    FState: TFormattingState;
    FStyled: Boolean;
    FStyledFrom: Integer;
    FStyles: TStringList;            { id -> TDxStyle }
    FSub: Boolean;                   { reading a header, footer or note's text }
    FThemeMajor, FThemeMinor, FThemeCs: string;
    procedure AddCodePiece(ACode: TInlineElement; const ARun: TDxRun);
    procedure AddPending(ACode: TInlineElement);
    procedure AddPicture(const APic: TDxPicture; const ARun: TDxRun);
    procedure AddPiece(const AText: UnicodeString; ABreak, APageBreak: Boolean; const ARun: TDxRun;
      AColBreak: Boolean = False);
    procedure AddSection(El: TDOMElement);
    procedure ApplySectionHF(APar: TParagraph);
    procedure ApplyStyleChain(const AId: string; AKind: string; var P: TDxPara; var R: TDxRun);
    procedure CollectInline(Node: TDOMNode; const AParaRun: TDxRun);
    procedure CollectRun(El: TDOMElement; const AParaRun: TDxRun);
    function DrawingPicture(El: TDOMElement; out APic: TDxPicture): Boolean;
    procedure EmitParagraphCodes(const P: TDxPara);
    procedure EmitRun(const APiece: TDxRunPiece);
    procedure FinishSectionColumns;
    procedure FinishStyled;
    procedure FlushPending;
    procedure GiveStyleCodes(const AStyle: IParagraphStyle; const AId: string);
    function ImportContent(ARoot, ASkip: TDOMNode; const ARelsPart: string): TDocument;
    function ImportedStyle(const AId: string): IParagraphStyle;
    procedure ImportParagraph(El: TDOMElement);
    procedure ImportTable(El: TDOMElement);
    function LevelOf(const AAbstractId: string; ALevel: Integer; out ALevelData: TDxLevel): Boolean;
    function ListItemOf(ANumId, ALevel: Integer; out ALevelPara: TDxPara): Boolean;
    procedure MergePara(var D: TDxPara; const S: TDxPara);
    procedure MergeRun(var D: TDxRun; const S: TDxRun);
    function NoteContent(AEndnote: Boolean; const AId: string): TDocument;
    function NumberParagraph(ARoot: TDOMElement; AFooter: Boolean; out AAlign: Integer): TDOMNode;
    function ParsePPr(El: TDOMElement; out AStyleId: string; out ASection: TDOMElement): TDxPara;
    function ParseRPr(El: TDOMElement): TDxRun;
    function PartImage(const ARelId: string): IWpImage;
    procedure PlaceSide(APar: TParagraph; const AOdd, AEven: string;
      AKindA, AKindB: THeaderFooterKind; AFooter: Boolean);
    procedure ReadNoteNumbers(Root: TDOMElement);
    procedure ReadNumbering(Root: TDOMElement);
    procedure ReadRels(Root: TDOMElement);
    procedure ReadSettings(Root: TDOMElement);
    procedure ReadStyles(Root: TDOMElement);
    procedure ReadTheme(Root: TDOMElement);
    function RunProps(El: TDOMElement; const AParaRun: TDxRun): TDxRun;
    procedure ScanSections(Node: TDOMNode);
    function SchemeOf(const AAbstractId: string): TNumberScheme;
    function SectionSetup(El: TDOMElement): TPageSetup;
    procedure SetHF(APar: TParagraph; AKind: THeaderFooterKind; AOcc: THFOccurrence;
      AContent: TDocument);
    procedure SetupDefaults;
    procedure StartStyled(APar: TParagraph);
    function ThemeFont(const AName: string): string;
    function VmlPicture(El: TDOMElement; out APic: TDxPicture): Boolean;
    procedure WalkBlocks(Node: TDOMNode);

  public
    constructor Create(ADoc: TDocument);
    constructor CreateChild(AParent: TDocxImporter; ADoc: TDocument);
    procedure Load(Parts: TPackageParts);
    destructor Destroy; override;
  end;

function EmptyPara: TDxPara;
begin
  Result.Align := '';
  Result.HasLeft := False;
  Result.HasRight := False;
  Result.HasFirst := False;
  Result.Left := 0;
  Result.Right := 0;
  Result.First := 0;
  Result.HasBefore := False;
  Result.HasAfter := False;
  Result.HasLine := False;
  Result.Before := 0;
  Result.After := 0;
  Result.LineMult := 1;
  Result.LineHeight := 0;
  Result.PageBreakBefore := Unset;
  Result.BottomLine := Unset;
  Result.BottomOpt := DefaultLineOptions;
  Result.Bidi := Unset;
  Result.HasTabs := False;
  Result.Tabs := nil;
  Result.NumId := Unset;
  Result.NumLvl := 0;
end;

function EmptyRun: TDxRun;
begin
  Result.Bold := Unset;
  Result.Italic := Unset;
  Result.Underline := Unset;
  Result.Super := Unset;
  Result.BoldCs := Unset;
  Result.ItalicCs := Unset;
  Result.Size := 0;
  Result.SizeCs := 0;
  Result.Font := '';
  Result.FontCs := '';
  Result.Lang := '';
  Result.LangBidi := '';
end;

function HasRtl(const S: UnicodeString): Boolean;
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

{ ---- small helpers ---- }

function Nm(N: TDOMNode): string;
begin
  Result := string(UTF8Encode(N.NodeName));
end;

function IsEl(N: TDOMNode; const AName: string): Boolean;
begin
  Result := (N.NodeType = ELEMENT_NODE) and (Nm(N) = AName);
end;

{ 1 when a w:pBdr draws a line at the bottom, with the line's options in
  AOpt (its style, thickness from w:sz in eighths of a point, and the space
  above it); 0 when it has none. }
function BottomBorderOf(APBdr: TDOMElement; out AOpt: THorzLineOptions): ShortInt;
var
  C: TDOMNode;
  V: string;
  Sz, Space: Integer;
  T: Double;
begin
  Result := 0;
  AOpt := DefaultLineOptions;
  C := APBdr.FirstChild;
  while C <> nil do
  begin
    if IsEl(C, 'w:bottom') then
    begin
      V := LowerCase(AttrUtf8(TDOMElement(C), 'w:val'));
      if (V <> '') and (V <> 'nil') and (V <> 'none') then
      begin
        Result := 1;
        if V = 'double' then
          AOpt.Style := lnDouble
        else if (V = 'dashed') or (V = 'dashsmallgap') or (V = 'dotdash') then
          AOpt.Style := lnDashed
        else if V = 'dotted' then
          AOpt.Style := lnDotted
        else if Pos('thickthin', V) = 1 then
          AOpt.Style := lnThickThin
        else if Pos('thinthick', V) = 1 then
          AOpt.Style := lnThinThick
        else if V = 'thick' then
          AOpt.Style := lnThick;
        Sz := StrToIntDef(AttrUtf8(TDOMElement(C), 'w:sz'), 0);
        T := Sz / 8;
        if (AOpt.Style = lnThick) and (T >= 4.5) then
          AOpt.Style := lnExtraThick;
        { A thickness only where it is not the style's own (Word's usual
          half or three-quarter point single line counts as that). }
        if (Sz > 0) and (Abs(T - StyleThickness(AOpt.Style)) > 0.25) and
          not ((AOpt.Style = lnSingle) and (T < 1)) then
          AOpt.Thickness := T;
        Space := StrToIntDef(AttrUtf8(TDOMElement(C), 'w:space'), 1);
        if Space > 1 then
          AOpt.SpaceAbove := Space;
      end;
    end;
    C := C.NextSibling;
  end;
end;

function ChildEl(Parent: TDOMNode; const AName: string): TDOMElement;
var
  C: TDOMNode;
begin
  Result := nil;
  C := Parent.FirstChild;
  while C <> nil do
  begin
    if IsEl(C, AName) then
      Exit(TDOMElement(C));
    C := C.NextSibling;
  end;
end;

{ ---- reading the support parts ---- }

function FindDescendant(Node: TDOMNode; const AName: string): TDOMElement;
var
  C: TDOMNode;
begin
  Result := nil;
  C := Node.FirstChild;
  while C <> nil do
  begin
    if IsEl(C, AName) then
      Exit(TDOMElement(C));
    if C.NodeType = ELEMENT_NODE then
    begin
      Result := FindDescendant(C, AName);
      if Result <> nil then
        Exit;
    end;
    C := C.NextSibling;
  end;
end;

function NumStyleOf(const AFmt: string): TPageNumStyle;
begin
  if AFmt = 'lowerRoman' then Result := psLowerRoman
  else if AFmt = 'upperRoman' then Result := psUpperRoman
  else if AFmt = 'lowerLetter' then Result := psLowerLetter
  else if AFmt = 'upperLetter' then Result := psUpperLetter
  else Result := psArabic;
end;

{ Word's on/off properties: present without a value means on. }
function OnOff(El: TDOMElement): ShortInt;
var
  V: string;
begin
  V := LowerCase(AttrUtf8(El, 'w:val'));
  if (V = '0') or (V = 'false') or (V = 'off') then
    Result := 0
  else
    Result := 1;
end;

function Twips(const S: string; out APoints: Double): Boolean;
var
  V: Integer;
begin
  Result := TryStrToInt(Trim(S), V);
  if Result then
    APoints := V / 20.0;
end;

{ ---- numbering ---- }

type
  TLevelList = class
    Known: array[0..8] of Boolean;
    Levels: array[0..8] of TDxLevel;
  end;

{ ---- runs ---- }

{ True for the instruction of a PAGE field (" PAGE ", "PAGE \* roman"). }
function IsPageField(const AInstr: string): Boolean;
var
  S: string;
begin
  S := UpperCase(Trim(AInstr));
  Result := (S = 'PAGE') or (Copy(S, 1, 5) = 'PAGE ');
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

function TrimLeadingSpaces(const S: UnicodeString): UnicodeString;
var
  I: Integer;
begin
  I := 1;
  while (I <= Length(S)) and (S[I] = ' ') do
    Inc(I);
  Result := Copy(S, I, MaxInt);
end;

{ ---- construction ---- }

constructor TDocxImporter.Create(ADoc: TDocument);
begin
  inherited Create;
  FDoc := ADoc;
  FStyles := TStringList.Create;
  FStyles.OwnsObjects := True;
  FStyles.CaseSensitive := True;
  FNumFmts := TStringList.Create;
  FNumFmts.CaseSensitive := True;
  FAbstract := TStringList.Create;
  FAbstract.CaseSensitive := True;
  FCounters := TStringList.Create;
  FCounters.CaseSensitive := True;
  FStartOverrides := TStringList.Create;
  FStartOverrides.CaseSensitive := True;
  ResetListCounters(FListNo);
  FDocRun := EmptyRun;
  FDocPara := EmptyPara;
  FDefaultTabs := 36;
  FRels := TStringList.Create;
  FRels.CaseSensitive := True;
  FHFSection := -1;
end;

{ An importer for the text of a header, footer or note, into ADoc: it uses
  the parent's styles, theme and list definitions (with counters of its own)
  and makes no paragraph styles (the text keeps its formatting as codes).
  The caller gives it the relationships of the part it reads. }
constructor TDocxImporter.CreateChild(AParent: TDocxImporter; ADoc: TDocument);
begin
  Create(ADoc);
  FStyles.Free;
  FNumFmts.Free;
  FAbstract.Free;
  FStartOverrides.Free;
  FBorrowed := True;
  FSub := True;
  FStyles := AParent.FStyles;
  FNumFmts := AParent.FNumFmts;
  FAbstract := AParent.FAbstract;
  FStartOverrides := AParent.FStartOverrides;
  FDefaultPara := AParent.FDefaultPara;
  FDefaultTabs := AParent.FDefaultTabs;
  FDocRun := AParent.FDocRun;
  FDocPara := AParent.FDocPara;
  FThemeMajor := AParent.FThemeMajor;
  FThemeMinor := AParent.FThemeMinor;
  FThemeCs := AParent.FThemeCs;
  FParts := AParent.FParts;
  FSection := -1;
  FState := DefaultFormattingState(ADoc.Defaults);
  FFirstParagraph := True;
end;

{ A code (footnote or page number) and the object character it draws at. }
procedure TDocxImporter.AddCodePiece(ACode: TInlineElement; const ARun: TDxRun);
begin
  AddPiece(UnicodeString(WideChar(ObjectCharacter)), False, False, ARun);
  FPieces[FPieceCount - 1].Code := ACode;
end;

procedure TDocxImporter.AddPending(ACode: TInlineElement);
begin
  SetLength(FPendTbl, Length(FPendTbl) + 1);
  FPendTbl[High(FPendTbl)] := ACode;
end;

procedure TDocxImporter.AddPicture(const APic: TDxPicture; const ARun: TDxRun);
begin
  AddPiece(UnicodeString(WideChar(ObjectCharacter)), False, False, ARun);
  FPieces[FPieceCount - 1].Image := APic.Image;
  FPieces[FPieceCount - 1].ImgWidth := APic.Width;
  FPieces[FPieceCount - 1].ImgPlace := APic.Place;
end;

procedure TDocxImporter.AddPiece(const AText: UnicodeString; ABreak, APageBreak: Boolean;
  const ARun: TDxRun; AColBreak: Boolean);
begin
  if FPieceCount >= Length(FPieces) then
    SetLength(FPieces, FPieceCount + 16);
  FPieces[FPieceCount].Text := AText;
  FPieces[FPieceCount].IsBreak := ABreak;
  FPieces[FPieceCount].IsPageBreak := APageBreak;
  FPieces[FPieceCount].IsColBreak := AColBreak;
  FPieces[FPieceCount].Run := ARun;
  FPieces[FPieceCount].Image := nil;
  FPieces[FPieceCount].Code := nil;
  Inc(FPieceCount);
end;

{ One section: paper, columns and how it starts. }
procedure TDocxImporter.AddSection(El: TDOMElement);
var
  E: TDOMElement;
  C: TDOMNode;
  N: Integer;
  X: Double;
  Cols: TColumnDef;
begin
  SetLength(FSections, Length(FSections) + 1);
  FSections[High(FSections)] := SectionSetup(El);
  Cols := NoColumns;
  if El <> nil then
  begin
    E := ChildEl(El, 'w:cols');
    if E <> nil then
    begin
      { Columns of their own widths are given one by one: count them. }
      if not TryStrToInt(AttrUtf8(E, 'w:num'), N) then
      begin
        N := 0;
        C := E.FirstChild;
        while C <> nil do
        begin
          if IsEl(C, 'w:col') then
            Inc(N);
          C := C.NextSibling;
        end;
      end;
      if not Twips(AttrUtf8(E, 'w:space'), X) or (X < 0) then
        X := 36;
      if N > MaxColumns then
        N := MaxColumns;
      Cols := MakeColumnDef(N, X, False);
    end;
  end;
  SetLength(FSectionCols, Length(FSections));
  FSectionCols[High(FSectionCols)] := Cols;
  SetLength(FSectionCont, Length(FSections));
  E := nil;
  if El <> nil then
    E := ChildEl(El, 'w:type');
  FSectionCont[High(FSectionCont)] := (E <> nil) and (AttrUtf8(E, 'w:val') = 'continuous');
  { Headers and footers (a kind the section does not name is the previous
    section's; a first-page one is not read) and page numbers. }
  SetLength(FSectHF, Length(FSections));
  with FSectHF[High(FSectHF)] do
  begin
    NumStart := 0;
    if High(FSectHF) > 0 then
    begin
      Part := FSectHF[High(FSectHF) - 1].Part;
      NumFmt := FSectHF[High(FSectHF) - 1].NumFmt;
    end;
    if El <> nil then
    begin
      C := El.FirstChild;
      while C <> nil do
      begin
        if IsEl(C, 'w:headerReference') or IsEl(C, 'w:footerReference') then
        begin
          if AttrUtf8(TDOMElement(C), 'w:type') = 'even' then
            N := 1
          else if AttrUtf8(TDOMElement(C), 'w:type') = 'first' then
            N := 4
          else
            N := 0;
          begin
            if IsEl(C, 'w:footerReference') then
              if N = 4 then
                N := 5
              else
                Inc(N, 2);
            Part[N] := FRels.Values[AttrUtf8(TDOMElement(C), 'r:id')];
            Given[N] := True;
          end;
        end
        else if IsEl(C, 'w:titlePg') then
          TitlePg := OnOff(TDOMElement(C)) = 1
        else if IsEl(C, 'w:pgNumType') then
        begin
          if HasAttr(TDOMElement(C), 'w:fmt') then
            NumFmt := AttrUtf8(TDOMElement(C), 'w:fmt');
          NumStart := StrToIntDef(AttrUtf8(TDOMElement(C), 'w:start'), 0);
        end;
        C := C.NextSibling;
      end;
    end;
  end;
end;

{ Applies the style and the styles it is based on, the oldest first. }
procedure TDocxImporter.ApplyStyleChain(const AId: string; AKind: string; var P: TDxPara;
  var R: TDxRun);
type
  TDxStyleChain = array[0..31] of TDxStyle;
var
  Chain: TDxStyleChain;
  N, I, K: Integer;
  Cur: string;
begin
  Chain := Default(TDxStyleChain);
  N := 0;
  Cur := AId;
  while (Cur <> '') and (N < Length(Chain)) do
  begin
    K := FStyles.IndexOf(AKind + '|' + Cur);
    if K < 0 then
      Break;
    Chain[N] := TDxStyle(FStyles.Objects[K]);
    Inc(N);
    Cur := Chain[N - 1].BasedOn;
  end;
  for I := N - 1 downto 0 do
  begin
    MergePara(P, Chain[I].Para);
    MergeRun(R, Chain[I].Run);
  end;
end;

procedure TDocxImporter.CollectInline(Node: TDOMNode; const AParaRun: TDxRun);
var
  C: TDOMNode;
  Name: string;
begin
  C := Node.FirstChild;
  while C <> nil do
  begin
    if C.NodeType = ELEMENT_NODE then
    begin
      Name := Nm(C);
      if Name = 'w:r' then
        CollectRun(TDOMElement(C), AParaRun)
      else if (Name = 'w:fldSimple') and FSub and IsPageField(AttrUtf8(TDOMElement(C), 'w:instr')) then
      begin
        if ChildEl(C, 'w:r') <> nil then
          AddCodePiece(TPageNumberElement.Create, RunProps(ChildEl(C, 'w:r'), AParaRun))
        else
          AddCodePiece(TPageNumberElement.Create, AParaRun);
      end
      else if (Name = 'w:hyperlink') or (Name = 'w:smartTag') or (Name = 'w:ins') or
        (Name = 'w:fldSimple') or (Name = 'w:customXml') or (Name = 'w:bdo') or
        (Name = 'w:dir') or (Name = 'w:sdtContent') then
        CollectInline(C, AParaRun)
      else if Name = 'w:sdt' then
        CollectInline(C, AParaRun);
      { w:del, w:moveFrom, comments, bookmarks and proofing marks are skipped }
    end;
    C := C.NextSibling;
  end;
end;

procedure TDocxImporter.CollectRun(El: TDOMElement; const AParaRun: TDxRun);
var
  R, NoteRun: TDxRun;
  C: TDOMNode;
  Name, Kind: string;
  Text, T: UnicodeString;
  Pic: TDxPicture;
  Got: Boolean;
  Alt: TDOMElement;
begin
  Pic := Default(TDxPicture);
  R := RunProps(El, AParaRun);
  Text := '';
  C := El.FirstChild;
  while C <> nil do
  begin
    if C.NodeType = ELEMENT_NODE then
    begin
      Name := Nm(C);
      if Name = 'w:t' then
      begin
        { The result of a page number field in a header is the code's. }
        if not (FSub and (FFldState = 2) and IsPageField(FFldInstr)) then
        begin
          T := C.TextContent;
          if FDropSpace then
          begin
            T := TrimLeadingSpaces(T);
            if T <> '' then
              FDropSpace := False;
          end;
          Text := Text + T;
        end;
      end
      else if Name = 'w:fldChar' then
      begin
        Kind := AttrUtf8(TDOMElement(C), 'w:fldCharType');
        if Kind = 'begin' then
        begin
          Inc(FFldDepth);
          if FFldDepth = 1 then
          begin
            FFldInstr := '';
            FFldState := 1;
            FFldDone := False;
          end;
        end
        else if (Kind = 'separate') or (Kind = 'end') then
        begin
          if (FFldDepth = 1) and FSub and not FFldDone and IsPageField(FFldInstr) then
          begin
            if Text <> '' then
            begin
              AddPiece(Text, False, False, R);
              Text := '';
            end;
            AddCodePiece(TPageNumberElement.Create, R);
            FFldDone := True;
          end;
          if Kind = 'separate' then
          begin
            if FFldDepth = 1 then
              FFldState := 2;
          end
          else if FFldDepth > 0 then
          begin
            Dec(FFldDepth);
            if FFldDepth = 0 then
              FFldState := 0;
          end;
        end;
      end
      else if Name = 'w:instrText' then
      begin
        if FFldDepth = 1 then
          FFldInstr := FFldInstr + string(UTF8Encode(C.TextContent));
      end
      else if (Name = 'w:footnoteRef') or (Name = 'w:endnoteRef') then
        FDropSpace := True      { the note's own mark: OpenWP draws it }
      else if ((Name = 'w:footnoteReference') or (Name = 'w:endnoteReference')) and not FSub then
      begin
        if Text <> '' then
        begin
          AddPiece(Text, False, False, R);
          Text := '';
        end;
        { The number takes the look of the text before it (the reference's
          own is Word's raised mark, which OpenWP draws itself). }
        if FPieceCount > 0 then
          NoteRun := FPieces[FPieceCount - 1].Run
        else
          NoteRun := AParaRun;
        AddCodePiece(TFootnoteElement.Create(NoteContent(Name = 'w:endnoteReference',
          AttrUtf8(TDOMElement(C), 'w:id')), Name = 'w:endnoteReference'), NoteRun);
      end
      else if (Name = 'w:tab') or (Name = 'w:ptab') then
        Text := Text + #9
      else if Name = 'w:noBreakHyphen' then
        Text := Text + UnicodeString(WideChar($2011))
      else if Name = 'w:softHyphen' then
        Text := Text + UnicodeString(WideChar($00AD))
      else if (Name = 'w:drawing') or (Name = 'w:pict') or (Name = 'mc:AlternateContent') then
      begin
        { A picture; for alternate content the DrawingML choice, or else the
          VML fallback. }
        if Name = 'w:drawing' then
          Got := DrawingPicture(TDOMElement(C), Pic)
        else if Name = 'w:pict' then
          Got := VmlPicture(TDOMElement(C), Pic)
        else
        begin
          Got := False;
          Alt := FindDescendant(C, 'w:drawing');
          if Alt <> nil then
            Got := DrawingPicture(Alt, Pic);
          if not Got then
          begin
            Alt := FindDescendant(C, 'w:pict');
            if Alt <> nil then
              Got := VmlPicture(Alt, Pic);
          end;
        end;
        if Got then
        begin
          if Text <> '' then
          begin
            AddPiece(Text, False, False, R);
            Text := '';
          end;
          AddPicture(Pic, R);
        end;
      end
      else if (Name = 'w:br') or (Name = 'w:cr') then
      begin
        Kind := AttrUtf8(TDOMElement(C), 'w:type');
        if Text <> '' then
        begin
          AddPiece(Text, False, False, R);
          Text := '';
        end;
        if Kind = 'page' then
          AddPiece('', True, True, R)
        else if Kind = 'column' then
          AddPiece('', True, False, R, True)
        else
          AddPiece('', True, False, R);
      end;
    end;
    C := C.NextSibling;
  end;
  if Text <> '' then
    AddPiece(Text, False, False, R);
end;

{ A DrawingML picture.  An inline one, or a floating one with text wrapped
  around it, becomes a picture in the line; a floating one behind the text
  or with no wrapping is placed on the page's text area at the nearest of
  left/centre/right and top/middle/bottom. }
function TDocxImporter.DrawingPicture(El: TDOMElement; out APic: TDxPicture): Boolean;
var
  Box, Blip, E, Pos: TDOMElement;
  Cx: Int64;
  X, Y, H, TextW, TextH: Double;
  Setup: TPageSetup;
  A, Rel: string;
begin
  Result := False;
  APic.Image := nil;
  APic.Width := 0;
  APic.Place := InlinePlacement;
  Box := ChildEl(El, 'wp:inline');
  if Box = nil then
    Box := ChildEl(El, 'wp:anchor');
  if Box = nil then
    Exit;
  Blip := FindDescendant(Box, 'a:blip');
  if Blip = nil then
    Exit;                        { a shape or text box, not a picture }
  APic.Image := PartImage(AttrUtf8(Blip, 'r:embed'));
  if APic.Image = nil then
    Exit;
  E := ChildEl(Box, 'wp:extent');
  if (E <> nil) and TryStrToInt64(AttrUtf8(E, 'cx'), Cx) and (Cx > 0) then
    APic.Width := Cx / 12700;
  Result := True;
  if Nm(Box) = 'wp:inline' then
    Exit;
  if (FSection >= 0) and (FSection < Length(FSections)) then
    Setup := FSections[FSection]
  else
    Setup := FState.PageSetup;
  TextW := Max(1, Setup.Width - Setup.MarginLeft - Setup.MarginRight);
  TextH := Max(1, Setup.Height - Setup.MarginTop - Setup.MarginBottom);
  { Text wrapping beside it: a floating picture, on the side the text
    leaves free (or the side it is aligned to). }
  if (AttrUtf8(Box, 'behindDoc') <> '1') and ((ChildEl(Box, 'wp:wrapSquare') <> nil) or
    (ChildEl(Box, 'wp:wrapTight') <> nil) or (ChildEl(Box, 'wp:wrapThrough') <> nil)) then
  begin
    E := ChildEl(Box, 'wp:wrapSquare');
    if E = nil then
      E := ChildEl(Box, 'wp:wrapTight');
    if E = nil then
      E := ChildEl(Box, 'wp:wrapThrough');
    A := AttrUtf8(E, 'wrapText');
    APic.Place := FloatPlacement(ihLeft);
    if A = 'left' then
      APic.Place := FloatPlacement(ihRight)
    else if A <> 'right' then
    begin
      Pos := ChildEl(Box, 'wp:positionH');
      if Pos <> nil then
      begin
        E := ChildEl(Pos, 'wp:align');
        if E <> nil then
        begin
          A := Trim(string(UTF8Encode(E.TextContent)));
          if (A = 'right') or (A = 'outside') then
            APic.Place := FloatPlacement(ihRight);
        end
        else
        begin
          E := ChildEl(Pos, 'wp:posOffset');
          if (E <> nil) and TryStrToInt64(Trim(string(UTF8Encode(E.TextContent))), Cx) and
            ((Cx / 12700 + APic.Width / 2) * 2 > TextW) then
            APic.Place := FloatPlacement(ihRight);
        end;
      end;
    end;
    Exit;
  end;
  if not ((AttrUtf8(Box, 'behindDoc') = '1') or (ChildEl(Box, 'wp:wrapNone') <> nil)) then
    Exit;
  H := APic.Width * APic.Image.PixelHeight / APic.Image.PixelWidth;
  APic.Place := PagePlacement(ihLeft, ivTop);
  Pos := ChildEl(Box, 'wp:positionH');
  if Pos <> nil then
  begin
    Rel := AttrUtf8(Pos, 'relativeFrom');
    E := ChildEl(Pos, 'wp:align');
    if E <> nil then
    begin
      A := Trim(string(UTF8Encode(E.TextContent)));
      if A = 'center' then APic.Place.HPos := ihCenter
      else if (A = 'right') or (A = 'outside') then APic.Place.HPos := ihRight;
    end
    else
    begin
      E := ChildEl(Pos, 'wp:posOffset');
      if (E <> nil) and TryStrToInt64(Trim(string(UTF8Encode(E.TextContent))), Cx) then
      begin
        X := Cx / 12700;
        if Rel = 'page' then
          X := X - Setup.MarginLeft;
        APic.Place.HPos := TImageHPos(Third(X + APic.Width / 2, TextW));
      end;
    end;
  end;
  Pos := ChildEl(Box, 'wp:positionV');
  if Pos <> nil then
  begin
    Rel := AttrUtf8(Pos, 'relativeFrom');
    E := ChildEl(Pos, 'wp:align');
    if E <> nil then
    begin
      A := Trim(string(UTF8Encode(E.TextContent)));
      if A = 'center' then APic.Place.VPos := ivMiddle
      else if (A = 'bottom') or (A = 'outside') then APic.Place.VPos := ivBottom;
    end
    else if (Rel = 'page') or (Rel = 'margin') then
    begin
      E := ChildEl(Pos, 'wp:posOffset');
      if (E <> nil) and TryStrToInt64(Trim(string(UTF8Encode(E.TextContent))), Cx) then
      begin
        Y := Cx / 12700;
        if Rel = 'page' then
          Y := Y - Setup.MarginTop;
        APic.Place.VPos := TImageVPos(Third(Y + H / 2, TextH));
      end;
    end;
  end;
end;

{ ---- emitting ---- }

procedure TDocxImporter.EmitParagraphCodes(const P: TDxPara);
var
  Par: TParagraph;
  Align: TParagraphAlign;
  L, R, F, Bf, Af, Lh, Hh: Double;
  Tabs: TTabSet;
  I, J: Integer;
  T: TTabStop;
  Rtl: Boolean;
  NewSetup: TPageSetup;
  S: string;
begin
  Par := FDoc.Paragraphs[FDoc.ParagraphCount - 1];
  Rtl := P.Bidi = 1;

  { Section: another page setup starts a new page. }
  if (FSection >= 0) and (FSection < Length(FSections)) then
  begin
    NewSetup := FSections[FSection];
    if not PageSetupEquals(FState.PageSetup, NewSetup) then
    begin
      FDoc.AppendElement(Par, TPageSetupElement.Create(NewSetup));
      FState.PageSetup := NewSetup;
    end;
    if not ColumnDefEquals(FState.Columns, FSectionCols[FSection]) then
    begin
      FDoc.AppendElement(Par, TColumnsElement.Create(FSectionCols[FSection]));
      FState.Columns := FSectionCols[FSection];
    end;
  end;

  S := P.Align;
  if (S = 'center') then Align := paCenter
  else if S = 'both' then Align := paJustify
  else if (S = 'distribute') or (S = 'thaiDistribute') or (S = 'lowKashida') or
    (S = 'mediumKashida') or (S = 'highKashida') then Align := paJustify
  else if S = 'right' then
  begin
    if Rtl then Align := paLeft else Align := paRight;
  end
  else if S = 'left' then
  begin
    if Rtl then Align := paStart else Align := paLeft;
  end
  else if S = 'end' then
  begin
    if Rtl then Align := paLeft else Align := paRight;
  end
  else Align := paStart;
  if Align <> FState.Alignment then
  begin
    FDoc.AppendElement(Par, TAlignmentElement.Create(Align));
    FState.Alignment := Align;
  end;

  L := 0;
  R := 0;
  F := 0;
  if P.HasLeft then L := P.Left;
  if P.HasRight then R := P.Right;
  if P.HasFirst then F := P.First;
  { Word's "left" and "right" indents are the start and end ones: in a
    right-to-left paragraph "left" is on the right. }
  if Rtl then
  begin
    L := R;
    if P.HasLeft then R := P.Left else R := 0;
  end;
  { OpenWP indents list levels itself (and places the marker), so the
    level's indent comes off the start indent and the hanging first line
    goes. }
  if FItemStyle <> lsNone then
  begin
    if Rtl then
      R := R - ListTextIndent(FItemLevel)
    else
      L := L - ListTextIndent(FItemLevel);
    F := 0;
  end;
  if L < 0 then L := 0;
  if R < 0 then R := 0;
  if (Abs(L - FState.LeftIndent) > 1e-6) or (Abs(R - FState.RightIndent) > 1e-6) or
    (Abs(F - FState.FirstLineIndent) > 1e-6) then
  begin
    FDoc.AppendElement(Par, TIndentElement.Create(L, R, F));
    FState.LeftIndent := L;
    FState.RightIndent := R;
    FState.FirstLineIndent := F;
  end;

  Bf := 0;
  Af := 0;
  Lh := 1.0;
  if P.HasBefore then Bf := P.Before;
  if P.HasAfter then Af := P.After;
  if P.HasLine then Lh := P.LineMult;
  if (Abs(Bf - FState.SpaceBefore) > 1e-6) or (Abs(Af - FState.SpaceAfter) > 1e-6) or
    (Abs(Lh - FState.LineSpacing) > 1e-6) then
  begin
    FDoc.AppendElement(Par, TSpacingElement.Create(Bf, Af, Lh));
    FState.SpaceBefore := Bf;
    FState.SpaceAfter := Af;
    FState.LineSpacing := Lh;
  end;
  Hh := 0;
  if P.HasLine then Hh := P.LineHeight;
  if Abs(Hh - FState.LineHeight) > 1e-6 then
  begin
    FDoc.AppendElement(Par, TLineHeightElement.Create(Hh));
    FState.LineHeight := Hh;
  end;

  Tabs := EmptyTabSet;
  if Length(P.Tabs) > 0 then
  begin
    SetLength(Tabs.Stops, Length(P.Tabs));
    for I := 0 to High(P.Tabs) do
    begin
      Tabs.Stops[I].Pos := P.Tabs[I].Pos;
      Tabs.Stops[I].Kind := P.Tabs[I].Kind;
      Tabs.Stops[I].Leader := P.Tabs[I].Leader;
    end;
    { Stops in ascending order (insertion sort). }
    for I := 1 to High(Tabs.Stops) do
    begin
      T := Tabs.Stops[I];
      J := I - 1;
      while (J >= 0) and (Tabs.Stops[J].Pos > T.Pos) do
      begin
        Tabs.Stops[J + 1] := Tabs.Stops[J];
        Dec(J);
      end;
      Tabs.Stops[J + 1] := T;
    end;
  end;
  if not TabSetEqual(Tabs, FState.TabStops) then
  begin
    FDoc.AppendElement(Par, TTabSetElement.Create(Tabs));
    FState.TabStops := CopyTabSet(Tabs);
  end;

  AppendImportedListCode(FDoc, Par, FState, FListNo, FItemStyle, FItemLevel,
    FItemScheme, FItemNumber);
end;

procedure TDocxImporter.EmitRun(const APiece: TDxRunPiece);
var
  Par: TParagraph;
  Cx: Boolean;
  Bold, Ital, Under, Super: Boolean;
  Fam: UnicodeString;
  Sz: Double;
  Tag: string;
  R: TDxRun;
begin
  R := APiece.Run;
  Par := FDoc.Paragraphs[FDoc.ParagraphCount - 1];
  Cx := HasRtl(APiece.Text);
  if Cx and (R.BoldCs <> Unset) then Bold := R.BoldCs = 1 else Bold := R.Bold = 1;
  if Cx and (R.ItalicCs <> Unset) then Ital := R.ItalicCs = 1 else Ital := R.Italic = 1;
  Under := R.Underline = 1;
  Super := R.Super = 1;
  if Cx and (R.FontCs <> '') then
    Fam := UTF8Decode(R.FontCs)
  else
    Fam := UTF8Decode(R.Font);
  if Fam = '' then
    Fam := FDoc.Defaults.FontFamily;
  if Cx and (R.SizeCs > 0) then Sz := R.SizeCs
  else if R.Size > 0 then Sz := R.Size
  else Sz := FDoc.Defaults.BaseFontSize;
  if Cx and (R.LangBidi <> '') then Tag := R.LangBidi
  else if R.Lang <> '' then Tag := R.Lang
  else Tag := string(UTF8Encode(FDoc.Defaults.Language));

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
  if APiece.Image <> nil then
    FDoc.AppendElement(Par, TImageElement.CreatePlaced(APiece.Image, APiece.ImgWidth, '',
      APiece.ImgPlace));
  if APiece.Code <> nil then
    FDoc.AppendElement(Par, APiece.Code);
  FDoc.AppendText(Par, APiece.Text);
end;

{ Word evens out the columns of a section that a continuous section break
  ends: those are balanced columns. }
procedure TDocxImporter.FinishSectionColumns;
var
  I: Integer;
begin
  for I := 0 to High(FSectionCols) - 1 do
    if (FSectionCols[I].Count > 1) and FSectionCont[I + 1] then
      FSectionCols[I].Balanced := True;
end;

{ After a paragraph with a [STYLE] code: the state as the codes leave it at
  the end of the paragraph, where what the style set goes back. }
procedure TDocxImporter.FinishStyled;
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

{ Pending table codes that no paragraph took: an empty paragraph of their own. }
procedure TDocxImporter.FlushPending;
var
  K: Integer;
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
  for K := 0 to High(FPendTbl) do
    FDoc.AppendElement(FDoc.Paragraphs[FDoc.ParagraphCount - 1], FPendTbl[K]);
  FPendTbl := nil;
end;

{ Gives AStyle the codes for what the Word style AId (with the styles it is
  based on) sets on body text: the codes this importer writes for a
  paragraph with that style and a run of its text, written into a scratch
  document starting from the document defaults.  Codes a style cannot hold
  (page setup, columns, lists) are left out. }
procedure TDocxImporter.GiveStyleCodes(const AStyle: IParagraphStyle; const AId: string);
var
  P: TDxPara;
  R: TDxRun;
  Piece: TDxRunPiece;
  Scratch, SavedDoc: TDocument;
  SavedState: TFormattingState;
  SavedSection, SavedLevel, SavedNumber: Integer;
  SavedItem: TListStyle;
  SavedScheme: TNumberScheme;
  SavedList: TListCounters;
  Par: TParagraph;
  Codes: array of TInlineElement;
  I: Integer;
begin
  P := FDocPara;
  R := FDocRun;
  ApplyStyleChain(AId, 'paragraph', P, R);
  P.NumId := Unset;
  SavedDoc := FDoc;
  SavedState := FState;
  SavedSection := FSection;
  SavedItem := FItemStyle;
  SavedLevel := FItemLevel;
  SavedNumber := FItemNumber;
  SavedScheme := FItemScheme;
  SavedList := FListNo;
  Codes := nil;
  Scratch := TDocument.Create;
  try
    Scratch.Defaults := SavedDoc.Defaults;
    FDoc := Scratch;
    FState := DefaultFormattingState(Scratch.Defaults);
    FSection := -1;
    FItemStyle := lsNone;
    EmitParagraphCodes(P);
    Piece := Default(TDxRunPiece);
    Piece.Text := 'x';
    Piece.Run := R;
    EmitRun(Piece);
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
    FSection := SavedSection;
    FItemStyle := SavedItem;
    FItemLevel := SavedLevel;
    FItemNumber := SavedNumber;
    FItemScheme := SavedScheme;
    FListNo := SavedList;
    Scratch.Free;
  end;
end;

{ The OpenWP style for a Word paragraph style: a built-in one for Word's
  Title, heading 1 to 3 and Quote; for a style the user made (customStyle),
  the document's style of that name, made (with the codes for what the Word
  style sets, see GiveStyleCodes) when there is none.  nil for Word's other
  styles ("Body Text", "List Paragraph"...). }
function TDocxImporter.ImportedStyle(const AId: string): IParagraphStyle;
var
  I: Integer;
  St: TDxStyle;
  B, N: UnicodeString;
begin
  if FSub then
    Exit(nil);
  Result := nil;
  I := FStyles.IndexOf('paragraph|' + AId);
  if I < 0 then
    Exit;
  St := TDxStyle(FStyles.Objects[I]);
  N := UTF8Decode(Trim(St.Name));
  B := BuiltinIdForWordName(N);
  if B <> '' then
    Exit(FDoc.FindStyle(B));
  if not St.Custom or (N = '') then
    Exit;
  Result := FDoc.FindStyleByName(N);
  if Result = nil then
  begin
    Result := TParagraphStyle.Create(FDoc.NewStyleId, N, False);
    GiveStyleCodes(Result, AId);
    FDoc.AddStyle(Result);
  end;
end;

procedure TDocxImporter.ImportParagraph(El: TDOMElement);
var
  P, LevelPara, Direct: TDxPara;
  StyleId: string;
  RunBase: TDxRun;
  PPr, SectEl: TDOMElement;
  HasSect, Brk, ColBrk: Boolean;
  Dir: TTextDirection;
  I, Start: Integer;
  Par: TParagraph;

  { One paragraph of the document from pieces AFrom..ATo-1; ABreak puts a
    page break code at its start. }
  procedure EmitChunk(AFrom, ATo: Integer; ABreak: Boolean; AColBreak: Boolean = False);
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
    EmitParagraphCodes(P);
    { What follows a line break in a list item is body text of the item. }
    if FItemStyle in [lsBullet, lsNumber] then
      FItemStyle := lsBody;
    if ABreak then
      FDoc.AppendElement(Par, TPageBreakElement.Create)
    else if AColBreak then
      FDoc.AppendElement(Par, TColumnBreakElement.Create);
    if Dir <> FState.Direction then
    begin
      FDoc.AppendElement(Par, TDirectionElement.Create(Dir));
      FState.Direction := Dir;
    end;
    if not FSub then
      ApplySectionHF(Par);
    for K := AFrom to ATo - 1 do
      if (FPieces[K].Text <> '') and not FPieces[K].IsBreak then
      begin
        EmitRun(FPieces[K]);
        FPieces[K].Code := nil;   { now the document's }
      end;
  end;

begin
  { Paragraph properties: document defaults, style chain, numbering level,
    then what the paragraph itself says. }
  StyleId := '';
  Direct := EmptyPara;
  SectEl := nil;
  PPr := ChildEl(El, 'w:pPr');
  if PPr <> nil then
    Direct := ParsePPr(PPr, StyleId, SectEl);
  HasSect := SectEl <> nil;
  FParaStyle := nil;
  if StyleId <> '' then
    FParaStyle := ImportedStyle(StyleId);
  P := FDocPara;
  RunBase := FDocRun;
  if StyleId = '' then
    StyleId := FDefaultPara;
  ApplyStyleChain(StyleId, 'paragraph', P, RunBase);
  FItemStyle := lsNone;
  if Direct.NumId <> Unset then
  begin
    P.NumId := Direct.NumId;
    P.NumLvl := Direct.NumLvl;
  end;
  if P.NumId > 0 then
  begin
    if not ListItemOf(P.NumId, P.NumLvl, LevelPara) then
      FItemStyle := lsNone;
    MergePara(P, LevelPara);
  end;
  MergePara(P, Direct);

  for I := 0 to FPieceCount - 1 do
    FreeAndNil(FPieces[I].Code);
  FPieceCount := 0;
  CollectInline(El, RunBase);

  if P.Bidi = 1 then
    Dir := tdRTL
  else
    Dir := tdLTR;

  { Split at line breaks: the model has no soft line break.  The paragraph
    that follows a page break starts with the break code. }
  Brk := (P.PageBreakBefore = 1) and not FFirstParagraph;
  ColBrk := False;
  Start := 0;
  for I := 0 to FPieceCount - 1 do
    if FPieces[I].IsBreak then
    begin
      EmitChunk(Start, I, Brk, ColBrk);
      Brk := FPieces[I].IsPageBreak;
      ColBrk := FPieces[I].IsColBreak;
      Start := I + 1;
    end;
  EmitChunk(Start, FPieceCount, Brk, ColBrk);
  FParaStyle := nil;
  { A line under the paragraph (a bottom border) is a horizontal line code. }
  if P.BottomLine = 1 then
    FDoc.AppendElement(FDoc.Paragraphs[FDoc.ParagraphCount - 1],
      THorzLineElement.Create(P.BottomOpt));

  if HasSect then
    Inc(FSection);
end;

function TDocxImporter.LevelOf(const AAbstractId: string; ALevel: Integer;
  out ALevelData: TDxLevel): Boolean;
var
  K: Integer;
begin
  Result := False;
  if (ALevel < 0) or (ALevel > 8) then
    Exit;
  K := FAbstract.IndexOf(AAbstractId);
  if K < 0 then
    Exit;
  with TLevelList(FAbstract.Objects[K]) do
    if Known[ALevel] then
    begin
      ALevelData := Levels[ALevel];
      Result := True;
    end;
end;

{ The list formatting of a numbered or bulleted paragraph, in FItemStyle,
  FItemLevel, FItemScheme and FItemNumber (the number Word gives it), and
  the level's own indents in ALevelPara.  False when the paragraph is not a
  list item: no such list or level, or a level without a number. }
function TDocxImporter.ListItemOf(ANumId, ALevel: Integer; out ALevelPara: TDxPara): Boolean;
var
  AbsId, Key, Cnt: string;
  Data: TDxLevel;
  Counts: array[0..8] of Integer;
  Parts: TStringList;
  PartsOwner: specialize TOwned<TStringList>;
  I: Integer;
const
  NoCount = -MaxInt;

  { Where level ALvl of this list starts: its start override, or the
    level's own start value. }
  function LevelStart(ALvl: Integer): Integer;
  var
    D: TDxLevel;
  begin
    D := Default(TDxLevel);
    if LevelOf(AbsId, ALvl, D) then
      Result := D.Start
    else
      Result := 1;
    Result := StrToIntDef(FStartOverrides.Values[Key + ':' + IntToStr(ALvl)], Result);
  end;

begin
  Result := False;
  ALevelPara := EmptyPara;
  if (ANumId <= 0) or (ALevel < 0) or (ALevel > 8) then
    Exit;
  AbsId := FNumFmts.Values[IntToStr(ANumId)];
  if (AbsId = '') or not LevelOf(AbsId, ALevel, Data) then
    Exit;
  ALevelPara := Data.Para;
  if Data.Fmt = 'none' then
    Exit;
  Result := True;
  { Word counts each list (numId) on its own: a level not used since a
  level above it was takes its start value (or the list's start override),
  otherwise it counts on; an item also starts the levels above it that are
  not in use yet (at their start values: the next item there counts on
  from it), as Word and LibreOffice do.  NoCount marks a level not in use. }
  Key := IntToStr(ANumId);
  for I := 0 to 8 do
    Counts[I] := NoCount;
  Parts := PartsOwner.Own(TStringList.Create);
  Parts.CommaText := FCounters.Values[Key];
  for I := 0 to Min(8, Parts.Count - 1) do
    Counts[I] := StrToIntDef(Parts[I], NoCount);
  for I := 0 to ALevel - 1 do
    if Counts[I] = NoCount then
      Counts[I] := LevelStart(I);
  if Counts[ALevel] = NoCount then
    Counts[ALevel] := LevelStart(ALevel)
  else
    Inc(Counts[ALevel]);
  for I := ALevel + 1 to 8 do
    Counts[I] := NoCount;
  Cnt := '';
  for I := 0 to 8 do
    Cnt := Cnt + IntToStr(Counts[I]) + ',';
  FCounters.Values[Key] := Cnt;
  FItemLevel := ALevel + 1;
  FItemNumber := 0;
  FItemScheme := nsParagraph;
  if Data.Fmt = 'bullet' then
    FItemStyle := lsBullet
  else
  begin
    FItemStyle := lsNumber;
    FItemScheme := SchemeOf(AbsId);
    FItemNumber := Counts[ALevel];
  end;
end;

procedure TDocxImporter.MergePara(var D: TDxPara; const S: TDxPara);
var
  I, J, K: Integer;
begin
  if S.Align <> '' then D.Align := S.Align;
  if S.HasLeft then begin D.HasLeft := True; D.Left := S.Left; end;
  if S.HasRight then begin D.HasRight := True; D.Right := S.Right; end;
  if S.HasFirst then begin D.HasFirst := True; D.First := S.First; end;
  if S.HasBefore then begin D.HasBefore := True; D.Before := S.Before; end;
  if S.HasAfter then begin D.HasAfter := True; D.After := S.After; end;
  if S.HasLine then
  begin
    D.HasLine := True;
    D.LineMult := S.LineMult;
    D.LineHeight := S.LineHeight;
  end;
  if S.PageBreakBefore <> Unset then D.PageBreakBefore := S.PageBreakBefore;
  if S.BottomLine <> Unset then
  begin
    D.BottomLine := S.BottomLine;
    D.BottomOpt := S.BottomOpt;
  end;
  if S.Bidi <> Unset then D.Bidi := S.Bidi;
  if S.NumId <> Unset then begin D.NumId := S.NumId; D.NumLvl := S.NumLvl; end;
  if S.HasTabs then
  begin
    D.HasTabs := True;
    for I := 0 to High(S.Tabs) do
    begin
      K := -1;
      for J := 0 to High(D.Tabs) do
        if Abs(D.Tabs[J].Pos - S.Tabs[I].Pos) < 0.5 then
          K := J;
      if S.Tabs[I].Clear then
      begin
        if K >= 0 then
        begin
          for J := K to High(D.Tabs) - 1 do
            D.Tabs[J] := D.Tabs[J + 1];
          SetLength(D.Tabs, Length(D.Tabs) - 1);
        end;
      end
      else if K >= 0 then
        D.Tabs[K] := S.Tabs[I]
      else
      begin
        SetLength(D.Tabs, Length(D.Tabs) + 1);
        D.Tabs[High(D.Tabs)] := S.Tabs[I];
      end;
    end;
  end;
end;

procedure TDocxImporter.MergeRun(var D: TDxRun; const S: TDxRun);
begin
  if S.Bold <> Unset then D.Bold := S.Bold;
  if S.Italic <> Unset then D.Italic := S.Italic;
  if S.Underline <> Unset then D.Underline := S.Underline;
  if S.Super <> Unset then D.Super := S.Super;
  if S.BoldCs <> Unset then D.BoldCs := S.BoldCs;
  if S.ItalicCs <> Unset then D.ItalicCs := S.ItalicCs;
  if S.Size > 0 then D.Size := S.Size;
  if S.SizeCs > 0 then D.SizeCs := S.SizeCs;
  if S.Font <> '' then D.Font := S.Font;
  if S.FontCs <> '' then D.FontCs := S.FontCs;
  if S.Lang <> '' then D.Lang := S.Lang;
  if S.LangBidi <> '' then D.LangBidi := S.LangBidi;
end;

{ A footnote's (or endnote's) text; an empty document when it is missing. }
function TDocxImporter.NoteContent(AEndnote: Boolean; const AId: string): TDocument;
var
  Root: TDOMElement;
  C: TDOMNode;
begin
  if AEndnote then
    Root := FEndnotes
  else
    Root := FNotes;
  if Root <> nil then
  begin
    C := Root.FirstChild;
    while C <> nil do
    begin
      if (IsEl(C, 'w:footnote') or IsEl(C, 'w:endnote')) and (AttrUtf8(TDOMElement(C), 'w:id') = AId) then
      begin
        if AEndnote then
          Exit(ImportContent(C, nil, 'word/_rels/endnotes.xml.rels'))
        else
          Exit(ImportContent(C, nil, 'word/_rels/footnotes.xml.rels'));
      end;
      C := C.NextSibling;
    end;
  end;
  Result := NewContentDocument(FDoc.Defaults);
end;

{ The paragraph of a header (its first) or footer (its last) that holds
  only a PAGE field, as OpenWP's own export writes a page numbering code,
  and its alignment (0 left, 1 centre, 2 right); nil when there is none. }
function TDocxImporter.NumberParagraph(ARoot: TDOMElement; AFooter: Boolean;
  out AAlign: Integer): TDOMNode;
var
  C, Par: TDOMNode;
  Ok, Found: Boolean;
  Depth, State: Integer;
  Instr, StyleId: string;
  P, Direct: TDxPara;
  R: TDxRun;
  Sect: TDOMElement;

  procedure Scan(N: TDOMNode);
  var
    K: TDOMNode;
    Nam, Kind: string;
  begin
    K := N.FirstChild;
    while (K <> nil) and Ok do
    begin
      if K.NodeType = ELEMENT_NODE then
      begin
        Nam := Nm(K);
        if (Nam = 'w:pPr') or (Nam = 'w:rPr') or (Nam = 'w:proofErr') or
          (Nam = 'w:bookmarkStart') or (Nam = 'w:bookmarkEnd') or (Nam = 'w:lastRenderedPageBreak') then
          { nothing to see }
        else if Nam = 'w:fldSimple' then
        begin
          if IsPageField(AttrUtf8(TDOMElement(K), 'w:instr')) and not Found then
            Found := True
          else
            Ok := False;
        end
        else if Nam = 'w:fldChar' then
        begin
          Kind := AttrUtf8(TDOMElement(K), 'w:fldCharType');
          if Kind = 'begin' then
          begin
            Inc(Depth);
            if Depth = 1 then
            begin
              Instr := '';
              State := 1;
            end;
          end
          else if Kind = 'separate' then
            State := 2
          else if (Kind = 'end') and (Depth > 0) then
          begin
            Dec(Depth);
            if Depth = 0 then
            begin
              if IsPageField(Instr) and not Found then
                Found := True
              else
                Ok := False;
              State := 0;
            end;
          end;
        end
        else if Nam = 'w:instrText' then
          Instr := Instr + string(UTF8Encode(K.TextContent))
        else if Nam = 'w:t' then
        begin
          if (State <> 2) and (Trim(K.TextContent) <> '') then
            Ok := False;
        end
        else if (Nam = 'w:r') or (Nam = 'w:smartTag') or (Nam = 'w:sdt') or (Nam = 'w:sdtContent') then
          Scan(K)
        else
          Ok := False;
      end;
      K := K.NextSibling;
    end;
  end;

begin
  Result := nil;
  AAlign := 0;
  if ARoot = nil then
    Exit;
  Par := nil;
  C := ARoot.FirstChild;
  while C <> nil do
  begin
    if C.NodeType = ELEMENT_NODE then
    begin
      Par := C;
      if not AFooter then
        Break;
    end;
    C := C.NextSibling;
  end;
  if (Par = nil) or (Nm(Par) <> 'w:p') then
    Exit;
  Ok := True;
  Found := False;
  Depth := 0;
  State := 0;
  Instr := '';
  Scan(Par);
  if not (Ok and Found) then
    Exit;
  StyleId := '';
  Direct := EmptyPara;
  Sect := nil;
  if ChildEl(Par, 'w:pPr') <> nil then
    Direct := ParsePPr(ChildEl(Par, 'w:pPr'), StyleId, Sect);
  if StyleId = '' then
    StyleId := FDefaultPara;
  P := FDocPara;
  R := FDocRun;
  ApplyStyleChain(StyleId, 'paragraph', P, R);
  MergePara(P, Direct);
  if P.Align = 'center' then
    AAlign := 1
  else if (P.Align = 'right') or (P.Align = 'end') then
    AAlign := 2;
  Result := Par;
end;

function TDocxImporter.ParsePPr(El: TDOMElement; out AStyleId: string;
  out ASection: TDOMElement): TDxPara;
var
  C, T: TDOMNode;
  E, N: TDOMElement;
  Name, V: string;
  X: Double;
  Tab: TDxTab;
  Count: Integer;
begin
  Result := EmptyPara;
  AStyleId := '';
  ASection := nil;
  C := El.FirstChild;
  while C <> nil do
  begin
    if C.NodeType = ELEMENT_NODE then
    begin
      E := TDOMElement(C);
      Name := Nm(E);
      if Name = 'w:pStyle' then
        AStyleId := AttrUtf8(E, 'w:val')
      else if Name = 'w:jc' then
        Result.Align := AttrUtf8(E, 'w:val')
      else if Name = 'w:bidi' then
        Result.Bidi := OnOff(E)
      else if Name = 'w:pageBreakBefore' then
        Result.PageBreakBefore := OnOff(E)
      else if Name = 'w:pBdr' then
        Result.BottomLine := BottomBorderOf(E, Result.BottomOpt)
      else if Name = 'w:sectPr' then
        ASection := E
      else if Name = 'w:ind' then
      begin
        V := AttrUtf8(E, 'w:left');
        if V = '' then V := AttrUtf8(E, 'w:start');
        if Twips(V, X) then
        begin
          Result.HasLeft := True;
          Result.Left := X;
        end;
        V := AttrUtf8(E, 'w:right');
        if V = '' then V := AttrUtf8(E, 'w:end');
        if Twips(V, X) then
        begin
          Result.HasRight := True;
          Result.Right := X;
        end;
        if Twips(AttrUtf8(E, 'w:firstLine'), X) then
        begin
          Result.HasFirst := True;
          Result.First := X;
        end;
        if Twips(AttrUtf8(E, 'w:hanging'), X) then
        begin
          Result.HasFirst := True;
          Result.First := -X;
        end;
      end
      else if Name = 'w:spacing' then
      begin
        if Twips(AttrUtf8(E, 'w:before'), X) then
        begin
          Result.HasBefore := True;
          Result.Before := X;
        end;
        if Twips(AttrUtf8(E, 'w:after'), X) then
        begin
          Result.HasAfter := True;
          Result.After := X;
        end;
        V := AttrUtf8(E, 'w:line');
        if V <> '' then
        begin
          Result.HasLine := True;
          Result.LineMult := 1;
          Result.LineHeight := 0;
          if ((AttrUtf8(E, 'w:lineRule') = '') or (AttrUtf8(E, 'w:lineRule') = 'auto')) and
            TryStrToInt(V, Count) and (Count >= 24) and (Count <= 2400) then
            Result.LineMult := Count / 240.0
          { "Exactly": a fixed line height (in twentieths of a point), single
            spaced.  "At least" stays automatic. }
          else if (AttrUtf8(E, 'w:lineRule') = 'exact') and TryStrToInt(V, Count) and
            (Count >= 20) and (Count <= 32000) then
            Result.LineHeight := Count / 20.0;
        end;
      end
      else if Name = 'w:tabs' then
      begin
        Result.HasTabs := True;
        T := E.FirstChild;
        while T <> nil do
        begin
          if IsEl(T, 'w:tab') then
          begin
            N := TDOMElement(T);
            V := AttrUtf8(N, 'w:val');
            { A "num" stop only places a list number, which OpenWP does itself. }
            if Twips(AttrUtf8(N, 'w:pos'), X) and (V <> 'bar') and (V <> 'num') then
            begin
              Tab.Pos := X;
              Tab.Clear := V = 'clear';
              if V = 'center' then Tab.Kind := tkCenter
              else if (V = 'right') or (V = 'end') then Tab.Kind := tkRight
              else if V = 'decimal' then Tab.Kind := tkDecimal
              else Tab.Kind := tkLeft;
              Tab.Leader := (AttrUtf8(N, 'w:leader') = 'dot') or (AttrUtf8(N, 'w:leader') = 'middleDot');
              SetLength(Result.Tabs, Length(Result.Tabs) + 1);
              Result.Tabs[High(Result.Tabs)] := Tab;
            end;
          end;
          T := T.NextSibling;
        end;
      end
      else if Name = 'w:numPr' then
      begin
        N := ChildEl(E, 'w:numId');
        if N <> nil then
          Result.NumId := StrToIntDef(AttrUtf8(N, 'w:val'), Unset);
        N := ChildEl(E, 'w:ilvl');
        if N <> nil then
          Result.NumLvl := StrToIntDef(AttrUtf8(N, 'w:val'), 0);
      end;
    end;
    C := C.NextSibling;
  end;
end;

function TDocxImporter.ParseRPr(El: TDOMElement): TDxRun;
var
  C: TDOMNode;
  E: TDOMElement;
  Name, V: string;
  H: Integer;
begin
  Result := EmptyRun;
  C := El.FirstChild;
  while C <> nil do
  begin
    if C.NodeType = ELEMENT_NODE then
    begin
      E := TDOMElement(C);
      Name := Nm(E);
      if Name = 'w:b' then
        Result.Bold := OnOff(E)
      else if Name = 'w:bCs' then
        Result.BoldCs := OnOff(E)
      else if Name = 'w:i' then
        Result.Italic := OnOff(E)
      else if Name = 'w:iCs' then
        Result.ItalicCs := OnOff(E)
      else if Name = 'w:u' then
      begin
        V := AttrUtf8(E, 'w:val');
        if V = 'none' then
          Result.Underline := 0
        else
          Result.Underline := 1;
      end
      else if Name = 'w:vertAlign' then
      begin
        { superscript; subscript and baseline are not kept as such }
        if AttrUtf8(E, 'w:val') = 'superscript' then
          Result.Super := 1
        else
          Result.Super := 0;
      end
      else if Name = 'w:sz' then
      begin
        if TryStrToInt(AttrUtf8(E, 'w:val'), H) and (H > 0) then
          Result.Size := H / 2.0;
      end
      else if Name = 'w:szCs' then
      begin
        if TryStrToInt(AttrUtf8(E, 'w:val'), H) and (H > 0) then
          Result.SizeCs := H / 2.0;
      end
      else if Name = 'w:rFonts' then
      begin
        V := AttrUtf8(E, 'w:ascii');
        if V = '' then V := AttrUtf8(E, 'w:hAnsi');
        if V = '' then V := ThemeFont(AttrUtf8(E, 'w:asciiTheme'));
        if V = '' then V := ThemeFont(AttrUtf8(E, 'w:hAnsiTheme'));
        if V <> '' then
          Result.Font := V;
        V := AttrUtf8(E, 'w:cs');
        if V = '' then V := ThemeFont(AttrUtf8(E, 'w:cstheme'));
        if V <> '' then
          Result.FontCs := V;
      end
      else if Name = 'w:lang' then
      begin
        if AttrUtf8(E, 'w:val') <> '' then
          Result.Lang := AttrUtf8(E, 'w:val');
        if AttrUtf8(E, 'w:bidi') <> '' then
          Result.LangBidi := AttrUtf8(E, 'w:bidi');
      end;
    end;
    C := C.NextSibling;
  end;
end;

function TDocxImporter.PartImage(const ARelId: string): IWpImage;
var
  Name: string;
  M: TMemoryStream;
  MOwner: specialize TOwned<TMemoryStream>;
  Data: TBytes;
begin
  Result := nil;
  if ARelId = '' then
    Exit;
  Name := FRels.Values[ARelId];
  if (Name = '') or not FParts.Has(Name) then
    Exit;
  M := MOwner.Own(FParts.OpenPart(Name));
  Data := nil;
  SetLength(Data, M.Size);
  if M.Size > 0 then
    M.ReadBuffer(Data[0], M.Size);
  Result := ImportImage(Data);
end;

{ How the notes are numbered, from the settings or a w:sectPr (Root);
  Word's defaults (1 and i) unless one says otherwise. }
procedure TDocxImporter.ReadNoteNumbers(Root: TDOMElement);
var
  E: TDOMElement;
begin
  if Root = nil then
    Exit;
  E := ChildEl(Root, 'w:footnotePr');
  if E <> nil then
    E := ChildEl(E, 'w:numFmt');
  if E <> nil then
    FDoc.FootnoteStyle := NumStyleOf(AttrUtf8(E, 'w:val'));
  E := ChildEl(Root, 'w:endnotePr');
  if E <> nil then
    E := ChildEl(E, 'w:numFmt');
  if E <> nil then
    FDoc.EndnoteStyle := NumStyleOf(AttrUtf8(E, 'w:val'));
end;

procedure TDocxImporter.ReadNumbering(Root: TDOMElement);
var
  C, L, P: TDOMNode;
  E, N: TDOMElement;
  List: TLevelList;
  Lvl: Integer;
  Dummy: string;
  Sec: TDOMElement;
begin
  if Root = nil then
    Exit;
  C := Root.FirstChild;
  while C <> nil do
  begin
    if IsEl(C, 'w:abstractNum') then
    begin
      E := TDOMElement(C);
      List := TLevelList.Create;
      FAbstract.AddObject(AttrUtf8(E, 'w:abstractNumId'), List);
      L := E.FirstChild;
      while L <> nil do
      begin
        if IsEl(L, 'w:lvl') then
        begin
          Lvl := StrToIntDef(AttrUtf8(TDOMElement(L), 'w:ilvl'), -1);
          if (Lvl >= 0) and (Lvl <= 8) then
          begin
            List.Known[Lvl] := True;
            List.Levels[Lvl].Start := 1;
            List.Levels[Lvl].Para := EmptyPara;
            P := L.FirstChild;
            while P <> nil do
            begin
              if IsEl(P, 'w:numFmt') then
                List.Levels[Lvl].Fmt := AttrUtf8(TDOMElement(P), 'w:val')
              else if IsEl(P, 'w:lvlText') then
                List.Levels[Lvl].Text := AttrUtf8(TDOMElement(P), 'w:val')
              else if IsEl(P, 'w:start') then
                List.Levels[Lvl].Start := StrToIntDef(AttrUtf8(TDOMElement(P), 'w:val'), 1)
              else if IsEl(P, 'w:pPr') then
                List.Levels[Lvl].Para := ParsePPr(TDOMElement(P), Dummy, Sec);
              P := P.NextSibling;
            end;
          end;
        end;
        L := L.NextSibling;
      end;
    end
    else if IsEl(C, 'w:num') then
    begin
      E := TDOMElement(C);
      N := ChildEl(E, 'w:abstractNumId');
      if N <> nil then
        FNumFmts.Values[AttrUtf8(E, 'w:numId')] := AttrUtf8(N, 'w:val');
      { "Restart numbering" in Word is a new list with a start override. }
      L := E.FirstChild;
      while L <> nil do
      begin
        if IsEl(L, 'w:lvlOverride') then
        begin
          P := ChildEl(TDOMElement(L), 'w:startOverride');
          if P <> nil then
            FStartOverrides.Values[AttrUtf8(E, 'w:numId') + ':' + AttrUtf8(TDOMElement(L), 'w:ilvl')] :=
              AttrUtf8(TDOMElement(P), 'w:val');
        end;
        L := L.NextSibling;
      end;
    end;
    C := C.NextSibling;
  end;
end;

{ word/_rels/document.xml.rels: targets are relative to word/, or absolute
  in the package; external ones are left out. }
procedure TDocxImporter.ReadRels(Root: TDOMElement);
var
  C: TDOMNode;
  E: TDOMElement;
  T: string;
  Parts: TStringList;
  I: Integer;
begin
  if Root = nil then
    Exit;
  C := Root.FirstChild;
  while C <> nil do
  begin
    if IsEl(C, 'Relationship') then
    begin
      E := TDOMElement(C);
      T := AttrUtf8(E, 'Target');
      if (AttrUtf8(E, 'TargetMode') <> 'External') and (T <> '') then
      begin
        if T[1] = '/' then
          Delete(T, 1, 1)
        else
          T := 'word/' + T;
        { resolve "." and ".." }
        Parts := TStringList.Create;
        try
          Parts.StrictDelimiter := True;
          Parts.Delimiter := '/';
          Parts.DelimitedText := T;
          I := 0;
          while I < Parts.Count do
            if Parts[I] = '.' then
              Parts.Delete(I)
            else if (Parts[I] = '..') then
            begin
              Parts.Delete(I);
              if I > 0 then
              begin
                Parts.Delete(I - 1);
                Dec(I);
              end;
            end
            else
              Inc(I);
          T := Parts.DelimitedText;
        finally
          Parts.Free;
        end;
        FRels.Values[AttrUtf8(E, 'Id')] := T;
      end;
    end;
    C := C.NextSibling;
  end;
end;

procedure TDocxImporter.ReadSettings(Root: TDOMElement);
var
  E: TDOMElement;
  V: Double;
begin
  if Root = nil then
    Exit;
  E := ChildEl(Root, 'w:defaultTabStop');
  if (E <> nil) and Twips(AttrUtf8(E, 'w:val'), V) and (V >= 1) then
    FDefaultTabs := V;
  E := ChildEl(Root, 'w:evenAndOddHeaders');
  FEvenOdd := (E <> nil) and (OnOff(E) = 1);
  ReadNoteNumbers(Root);
end;

procedure TDocxImporter.ReadStyles(Root: TDOMElement);
var
  C, S: TDOMNode;
  E, D, El: TDOMElement;
  St: TDxStyle;
  Dummy: string;
  Sec: TDOMElement;
begin
  if Root = nil then
    Exit;
  D := ChildEl(Root, 'w:docDefaults');
  if D <> nil then
  begin
    El := ChildEl(D, 'w:rPrDefault');
    if El <> nil then
    begin
      El := ChildEl(El, 'w:rPr');
      if El <> nil then
        FDocRun := ParseRPr(El);
    end;
    El := ChildEl(D, 'w:pPrDefault');
    if El <> nil then
    begin
      El := ChildEl(El, 'w:pPr');
      if El <> nil then
        FDocPara := ParsePPr(El, Dummy, Sec);
    end;
  end;
  C := Root.FirstChild;
  while C <> nil do
  begin
    if IsEl(C, 'w:style') then
    begin
      E := TDOMElement(C);
      St := TDxStyle.Create;
      St.Id := AttrUtf8(E, 'w:styleId');
      St.Kind := AttrUtf8(E, 'w:type');
      St.IsDefault := AttrUtf8(E, 'w:default') = '1';
      St.Custom := (AttrUtf8(E, 'w:customStyle') = '1') or
        (LowerCase(AttrUtf8(E, 'w:customStyle')) = 'true');
      if not St.IsDefault then
        St.IsDefault := LowerCase(AttrUtf8(E, 'w:default')) = 'true';
      St.Para := EmptyPara;
      St.Run := EmptyRun;
      S := E.FirstChild;
      while S <> nil do
      begin
        if IsEl(S, 'w:basedOn') then
          St.BasedOn := AttrUtf8(TDOMElement(S), 'w:val')
        else if IsEl(S, 'w:name') then
          St.Name := AttrUtf8(TDOMElement(S), 'w:val')
        else if IsEl(S, 'w:pPr') then
          St.Para := ParsePPr(TDOMElement(S), Dummy, Sec)
        else if IsEl(S, 'w:rPr') then
          St.Run := ParseRPr(TDOMElement(S))
        else if IsEl(S, 'w:tblPr') then
          St.TblBorders := ChildEl(S, 'w:tblBorders');
        S := S.NextSibling;
      end;
      if (St.Id <> '') and (FStyles.IndexOf(St.Kind + '|' + St.Id) < 0) then
      begin
        FStyles.AddObject(St.Kind + '|' + St.Id, St);
        if St.IsDefault and (St.Kind = 'paragraph') then
          FDefaultPara := St.Id;
      end
      else
        St.Free;
    end;
    C := C.NextSibling;
  end;
end;

procedure TDocxImporter.ReadTheme(Root: TDOMElement);

  function Face(const AFont, AScript: string): string;
  var
    F, L: TDOMElement;
  begin
    Result := '';
    F := FindDescendant(Root, AFont);
    if F = nil then
      Exit;
    L := ChildEl(F, AScript);
    if L <> nil then
      Result := AttrUtf8(L, 'typeface');
  end;

begin
  if Root = nil then
    Exit;
  FThemeMajor := Face('a:majorFont', 'a:latin');
  FThemeMinor := Face('a:minorFont', 'a:latin');
  FThemeCs := Face('a:minorFont', 'a:cs');
end;

{ The formatting of a run (w:r): its character style and own properties
  over the paragraph's. }
function TDocxImporter.RunProps(El: TDOMElement; const AParaRun: TDxRun): TDxRun;
var
  Pr: TDOMElement;
  P: TDxPara;
  Style: string;
begin
  Result := AParaRun;
  Pr := ChildEl(El, 'w:rPr');
  if Pr <> nil then
  begin
    Style := '';
    if ChildEl(Pr, 'w:rStyle') <> nil then
      Style := AttrUtf8(ChildEl(Pr, 'w:rStyle'), 'w:val');
    if Style <> '' then
    begin
      P := EmptyPara;
      ApplyStyleChain(Style, 'character', P, Result);
    end;
    MergeRun(Result, ParseRPr(Pr));
  end;
end;

{ Section properties of paragraphs, in document order; the last section's
  properties are a direct child of the body and are added by the caller. }
procedure TDocxImporter.ScanSections(Node: TDOMNode);
var
  C, P: TDOMNode;
begin
  C := Node.FirstChild;
  while C <> nil do
  begin
    if C.NodeType = ELEMENT_NODE then
    begin
      if Nm(C) = 'w:p' then
      begin
        P := TDOMElement(C).FirstChild;
        while P <> nil do
        begin
          if IsEl(P, 'w:pPr') and (ChildEl(P, 'w:sectPr') <> nil) then
            AddSection(ChildEl(P, 'w:sectPr'));
          P := P.NextSibling;
        end;
      end
      else if (Nm(C) = 'w:tbl') or (Nm(C) = 'w:tr') or (Nm(C) = 'w:tc') or (Nm(C) = 'w:sdt') or
        (Nm(C) = 'w:sdtContent') then
        ScanSections(C);
    end;
    C := C.NextSibling;
  end;
end;

{ The OpenWP scheme nearest to a Word list's formats. }
function TDocxImporter.SchemeOf(const AAbstractId: string): TNumberScheme;
var
  Lvl, K: Integer;
  Data: TDxLevel;
begin
  Data := Default(TDxLevel);
  Result := nsParagraph;
  for Lvl := 1 to 8 do
    if LevelOf(AAbstractId, Lvl, Data) and (Data.Fmt <> 'bullet') then
      for K := 1 to Lvl do
        if Pos('%' + IntToStr(K), Data.Text) > 0 then
          Exit(nsLegal);
  if LevelOf(AAbstractId, 0, Data) and (Data.Fmt = 'upperRoman') then
    Result := nsOutline;
end;

{ ---- sections ---- }

function TDocxImporter.SectionSetup(El: TDOMElement): TPageSetup;
var
  S: TPageSetup;
  E: TDOMElement;
  X: Double;
begin
  S := FDoc.Defaults.PageSetup;
  if El <> nil then
  begin
    E := ChildEl(El, 'w:pgSz');
    if E <> nil then
    begin
      if Twips(AttrUtf8(E, 'w:w'), X) and (X >= 72) then S.Width := X;
      if Twips(AttrUtf8(E, 'w:h'), X) and (X >= 72) then S.Height := X;
    end;
    E := ChildEl(El, 'w:pgMar');
    if E <> nil then
    begin
      if Twips(AttrUtf8(E, 'w:left'), X) and (X >= 0) then S.MarginLeft := X;
      if Twips(AttrUtf8(E, 'w:right'), X) and (X >= 0) then S.MarginRight := X;
      if Twips(AttrUtf8(E, 'w:top'), X) and (X >= 0) then S.MarginTop := X;
      if Twips(AttrUtf8(E, 'w:bottom'), X) and (X >= 0) then S.MarginBottom := X;
    end;
  end;
  { Margins that leave no room for text cannot be used. }
  if S.MarginLeft + S.MarginRight > S.Width - 72 then
  begin
    S.MarginLeft := 72;
    S.MarginRight := 72;
  end;
  if S.MarginTop + S.MarginBottom > S.Height - 72 then
  begin
    S.MarginTop := 72;
    S.MarginBottom := 72;
  end;
  Result := S;
end;

procedure TDocxImporter.SetupDefaults;
var
  D: TDocumentDefaults;
  R: TDxRun;
  P: TDxPara;
begin
  D := FDoc.Defaults;
  R := FDocRun;
  P := FDocPara;
  ApplyStyleChain(FDefaultPara, 'paragraph', P, R);
  if R.Size >= 1 then
    D.BaseFontSize := R.Size;
  if R.Font <> '' then
    D.FontFamily := UTF8Decode(R.Font);
  if R.Lang <> '' then
    D.Language := UTF8Decode(R.Lang);
  D.DefaultTabInterval := FDefaultTabs;
  if Length(FSections) > 0 then
    D.PageSetup := FSections[0];
  FDoc.Defaults := D;
end;

{ Puts the paragraph's [STYLE] code in APar, and into the state, so that
  the codes written after it are those that differ from the style. }
procedure TDocxImporter.StartStyled(APar: TParagraph);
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

function TDocxImporter.ThemeFont(const AName: string): string;
begin
  if Pos('major', AName) = 1 then
    Result := FThemeMajor
  else if Pos('minor', AName) = 1 then
    Result := FThemeMinor
  else
    Result := '';
  if (Pos('Bidi', AName) > 0) and (FThemeCs <> '') then
    Result := FThemeCs;
end;

{ An old-style (VML) picture: v:imagedata in a shape whose style gives the
  width.  Always in the line. }
function TDocxImporter.VmlPicture(El: TDOMElement; out APic: TDxPicture): Boolean;
var
  Data, Shape: TDOMElement;
  Style, Item, U: string;
  P, K: Integer;
  V: Double;
  Fs: TFormatSettings;
begin
  Fs := DefaultFormatSettings;
  Fs.DecimalSeparator := '.';
  Result := False;
  APic.Image := nil;
  APic.Width := 0;
  APic.Place := InlinePlacement;
  Data := FindDescendant(El, 'v:imagedata');
  if Data = nil then
    Exit;
  APic.Image := PartImage(AttrUtf8(Data, 'r:id'));
  if APic.Image = nil then
    Exit;
  Shape := FindDescendant(El, 'v:shape');
  if Shape <> nil then
  begin
    Style := AttrUtf8(Shape, 'style') + ';';
    while Style <> '' do
    begin
      P := System.Pos(';', Style);
      Item := Trim(Copy(Style, 1, P - 1));
      Delete(Style, 1, P);
      if LowerCase(Copy(Item, 1, 6)) = 'width:' then
      begin
        Item := Trim(Copy(Item, 7, MaxInt));
        K := 1;
        while (K <= Length(Item)) and (Item[K] in ['0'..'9', '.', '-']) do
          Inc(K);
        U := LowerCase(Copy(Item, K, MaxInt));
        if TryStrToFloat(Copy(Item, 1, K - 1), V, Fs) and (V > 0) then
        begin
          if U = 'in' then V := V * 72
          else if U = 'cm' then V := V * 72 / 2.54
          else if U = 'mm' then V := V * 72 / 25.4
          else if U = 'px' then V := V * 0.75;
          APic.Width := V;
        end;
      end;
    end;
  end;
  Result := True;
end;

procedure TDocxImporter.WalkBlocks(Node: TDOMNode);
var
  C: TDOMNode;
  Name: string;
begin
  C := Node.FirstChild;
  while C <> nil do
  begin
    if (C.NodeType = ELEMENT_NODE) and (C <> FSkip) then
    begin
      Name := Nm(C);
      if Name = 'w:p' then
        ImportParagraph(TDOMElement(C))
      else if (Name = 'w:tbl') and not FInTbl then
        ImportTable(TDOMElement(C))
      else if (Name = 'w:tbl') or (Name = 'w:tr') or (Name = 'w:tc') or (Name = 'w:sdt') or
        (Name = 'w:sdtContent') or (Name = 'w:customXml') or (Name = 'w:ins') then
        WalkBlocks(C);
    end;
    C := C.NextSibling;
  end;
end;

destructor TDocxImporter.Destroy;
var
  I: Integer;
begin
  if not FBorrowed then
  begin
    for I := 0 to FAbstract.Count - 1 do
      FAbstract.Objects[I].Free;
    FAbstract.Free;
    FNumFmts.Free;
    FStartOverrides.Free;
    FStyles.Free;
  end;
  FCounters.Free;
  FRels.Free;
  for I := 0 to High(FPendTbl) do
    FPendTbl[I].Free;
  for I := 0 to High(FPieces) do
    FPieces[I].Code.Free;
  inherited Destroy;
end;

type
  { Which of a border set's sides are drawn: top, left, bottom, right,
    inside horizontal, inside vertical; -1 where it says nothing. }
  TDxBorders = array[0..5] of Integer;

function ReadBorders(El: TDOMElement; var B: TDxBorders): Boolean;
const
  Names: array[0..5, 0..1] of string = (('w:top', 'w:top'), ('w:left', 'w:start'),
    ('w:bottom', 'w:bottom'), ('w:right', 'w:end'), ('w:insideH', 'w:insideH'),
    ('w:insideV', 'w:insideV'));
var
  K, J: Integer;
  E: TDOMElement;
  V: string;
begin
  Result := El <> nil;
  if El = nil then
    Exit;
  for K := 0 to 5 do
    for J := 0 to 1 do
    begin
      E := ChildEl(El, Names[K, J]);
      if E <> nil then
      begin
        V := LowerCase(AttrUtf8(E, 'w:val'));
        if (V = 'nil') or (V = 'none') or (V = '') then
          B[K] := 0
        else
          B[K] := 1;
      end;
    end;
end;

{ A table: [TBL DEF] with the grid's column widths, [ROW] and [CELL] codes
  at the start of each cell's first paragraph, [TBL OFF] at the start of
  the paragraph after it.  A cell's lines come from its own borders, else
  the table's (outer sides at the edge, inside lines between cells), else
  the table style's.  A cell spanning columns is followed by empty cells
  for the columns it covers.  The most common lines become the table's. }
procedure TDocxImporter.ImportTable(El: TDOMElement);
type
  TCellInfo = record
    El: TDOMElement;
    Sides: TCellSides;
  end;
var
  Widths: array of Double;
  Rows: array of array of TCellInfo;
  TblB, CellB: TDxBorders;
  Pr, Grid, E, St: TDOMElement;
  Ch, Cc: TDOMNode;
  R, C, K, NCols, Span, Best, Idx: Integer;
  Counts: array[0..15] of Integer;
  W: Double;
  Common: TCellSides;
  Sd: TCellSide;
  Def: TTableDef;
  Style: TDxStyle;

  function Twip(const AValue: string): Double;
  begin
    Result := StrToIntDef(AValue, 0) / 20;
  end;

  function SidesOf(ACellPr: TDOMElement; ARow, ACol, ARows, ACols: Integer): TCellSides;
  var
    K: Integer;
  begin
    CellB := TblB;
    { The table's inside lines are the cells' inner sides. }
    if ARow > 0 then CellB[0] := TblB[4];
    if ACol > 0 then CellB[1] := TblB[5];
    if ARow < ARows - 1 then CellB[2] := TblB[4];
    if ACol < ACols - 1 then CellB[3] := TblB[5];
    if ACellPr <> nil then
      ReadBorders(ChildEl(ACellPr, 'w:tcBorders'), CellB);
    Result := [];
    for K := 0 to 3 do
      if CellB[K] = 1 then
        case K of
          0: Include(Result, csTop);
          1: Include(Result, csLeft);
          2: Include(Result, csBottom);
          3: Include(Result, csRight);
        end;
  end;

  function SidesIndex(S: TCellSides): Integer;
  var
    Q: TCellSide;
  begin
    Result := 0;
    for Q := Low(TCellSide) to High(TCellSide) do
      if Q in S then
        Result := Result or (1 shl Ord(Q));
  end;

begin
  Widths := nil;
  Rows := nil;
  for K := 0 to 5 do
    TblB[K] := -1;
  Pr := ChildEl(El, 'w:tblPr');
  { The table style's borders, then the table's own. }
  if Pr <> nil then
  begin
    St := ChildEl(Pr, 'w:tblStyle');
    if St <> nil then
    begin
      Idx := FStyles.IndexOf('table|' + AttrUtf8(St, 'w:val'));
      K := 0;
      while (Idx >= 0) and (K < 8) do
      begin
        Style := TDxStyle(FStyles.Objects[Idx]);
        if ReadBorders(Style.TblBorders, TblB) then
          Break;
        Idx := FStyles.IndexOf('table|' + Style.BasedOn);
        Inc(K);
      end;
    end;
    ReadBorders(ChildEl(Pr, 'w:tblBorders'), TblB);
  end;
  Grid := ChildEl(El, 'w:tblGrid');
  if Grid <> nil then
  begin
    Ch := Grid.FirstChild;
    while Ch <> nil do
    begin
      if IsEl(Ch, 'w:gridCol') and (Length(Widths) < MaxTableColumns) then
      begin
        SetLength(Widths, Length(Widths) + 1);
        Widths[High(Widths)] := Twip(AttrUtf8(TDOMElement(Ch), 'w:w'));
      end;
      Ch := Ch.NextSibling;
    end;
  end;
  Ch := El.FirstChild;
  while Ch <> nil do
  begin
    if IsEl(Ch, 'w:tr') then
    begin
      SetLength(Rows, Length(Rows) + 1);
      Cc := Ch.FirstChild;
      while Cc <> nil do
      begin
        if IsEl(Cc, 'w:tc') then
        begin
          Span := 1;
          E := ChildEl(Cc, 'w:tcPr');
          if (E <> nil) and (ChildEl(E, 'w:gridSpan') <> nil) then
            Span := Max(1, StrToIntDef(AttrUtf8(ChildEl(E, 'w:gridSpan'), 'w:val'), 1));
          for K := 1 to Span do
          begin
            SetLength(Rows[High(Rows)], Length(Rows[High(Rows)]) + 1);
            if K = 1 then
              Rows[High(Rows)][High(Rows[High(Rows)])].El := TDOMElement(Cc)
            else
              Rows[High(Rows)][High(Rows[High(Rows)])].El := nil;
          end;
        end;
        Cc := Cc.NextSibling;
      end;
    end;
    Ch := Ch.NextSibling;
  end;
  NCols := Length(Widths);
  for R := 0 to High(Rows) do
    NCols := Max(NCols, Length(Rows[R]));
  NCols := Min(NCols, MaxTableColumns);
  if (NCols = 0) or (Length(Rows) = 0) then
    Exit;
  SetLength(Widths, NCols);
  for C := 0 to NCols - 1 do
    if Widths[C] < 1 then
    begin
      W := 72;
      { a cell's own width when the grid gives none }
      for R := 0 to High(Rows) do
        if (C < Length(Rows[R])) and (Rows[R][C].El <> nil) then
        begin
          E := ChildEl(Rows[R][C].El, 'w:tcPr');
          if (E <> nil) and (ChildEl(E, 'w:tcW') <> nil) and
            (AttrUtf8(ChildEl(E, 'w:tcW'), 'w:type') = 'dxa') then
          begin
            W := Max(1.0, Twip(AttrUtf8(ChildEl(E, 'w:tcW'), 'w:w')));
            Break;
          end;
        end;
      Widths[C] := W;
    end;
  for R := 0 to High(Rows) do
    for C := 0 to High(Rows[R]) do
    begin
      E := nil;
      if Rows[R][C].El <> nil then
        E := ChildEl(Rows[R][C].El, 'w:tcPr');
      Rows[R][C].Sides := SidesOf(E, R, C, Length(Rows), NCols);
    end;
  for K := 0 to 15 do
    Counts[K] := 0;
  for R := 0 to High(Rows) do
    for C := 0 to High(Rows[R]) do
      if Rows[R][C].El <> nil then       { (columns a cell spans are part of it) }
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
        if Rows[R][C].El = nil then
          Continue;              { a column the cell to its left spans }
        Span := 1;
        while (C + Span <= High(Rows[R])) and (Rows[R][C + Span].El = nil) do
          Inc(Span);
        if (R = 0) and (C = 0) then
          AddPending(TTableDefElement.Create(Def));
        if C = 0 then
          AddPending(TTableRowElement.Create);
        AddPending(TTableCellElement.Create(Rows[R][C].Sides <> Common, Rows[R][C].Sides, Span));
        WalkBlocks(Rows[R][C].El);
        FlushPending;
      end;
  finally
    FInTbl := False;
  end;
  AddPending(TTableOffElement.Create);
end;

function ParseXmlPart(Parts: TPackageParts; const AName: string; ARequired: Boolean): TXMLDocument;
var
  Stream: TMemoryStream;
  StreamOwner: specialize TOwned<TMemoryStream>;
  Parser: TDOMParser;
  ParserOwner: specialize TOwned<TDOMParser>;
  Src: TXMLInputSource;
  SrcOwner: specialize TOwned<TXMLInputSource>;
begin
    Result := nil;
    if not Parts.Has(AName) then
    begin
      if ARequired then
        raise EDocxError.CreateFmt(rsErrTheFileHasNoS, [AName]);
      Exit;
    end;
    Stream := StreamOwner.Own(Parts.OpenPart(AName));
    Parser := ParserOwner.Own(TDOMParser.Create);
    Parser.Options.PreserveWhitespace := True;
    Parser.Options.Namespaces := False;
    Src := SrcOwner.Own(TXMLInputSource.Create(Stream));
    try
      Parser.Parse(Src, Result);
    except
      on E: Exception do
      begin
        FreeAndNil(Result);
        if ARequired then
          raise EDocxError.CreateFmt(rsErrSIsNotValidXMLS, [AName, E.Message])
        else
          Exit;
      end;
    end;
end;

{ The relationships part of a part: word/x.xml -> word/_rels/x.xml.rels. }
function RelsPartOf(const APart: string): string;
var
  Slash: Integer;
begin
  Slash := LastDelimiter('/', APart);
  Result := Copy(APart, 1, Slash) + '_rels/' + Copy(APart, Slash + 1, MaxInt) + '.rels';
end;

{ The blocks under ARoot (a header, footer or note) as a document of their
  own, leaving out ASkip; ARelsPart gives the part's relationships. }
function TDocxImporter.ImportContent(ARoot, ASkip: TDOMNode; const ARelsPart: string): TDocument;
var
  X: TDocxImporter;
  XOwner: specialize TOwned<TDocxImporter>;
  R: TXMLDocument;
  ROwner: specialize TOwned<TXMLDocument>;
begin
  Result := NewContentDocument(FDoc.Defaults);
  try
    X := XOwner.Own(TDocxImporter.CreateChild(Self, Result));
    R := ROwner.Own(ParseXmlPart(FParts, ARelsPart, False));
    if R <> nil then
      X.ReadRels(R.DocumentElement);
    X.FSkip := ASkip;
    X.WalkBlocks(ARoot);
    X.FlushPending;
    Result.Normalize;
  except
    Result.Free;
    raise;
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

{ At the first paragraph of each section: the codes for its headers,
  footers and page numbering, as far as they differ from those in effect,
  and a restart when the section restarts the numbering. }
procedure TDocxImporter.ApplySectionHF(APar: TParagraph);
var
  S: TDxSectHF;
  Even: Integer;
  Style: TPageNumStyle;
  Supp: TSuppressSet;

  function PartIsEmpty(const APart: string): Boolean;
  var
    X: TXMLDocument;
    XOwner: specialize TOwned<TXMLDocument>;
    D: TDocument;
    DOwner: specialize TOwned<TDocument>;
  begin
    Result := True;
    if APart = '' then
      Exit;
    X := XOwner.Own(ParseXmlPart(FParts, APart, False));
    if X = nil then
      Exit;
    D := DOwner.Own(ImportContent(X.DocumentElement, nil, RelsPartOf(APart)));
    Result := ContentIsEmpty(D);
  end;

begin
  if (FSection < 0) or (FSection >= Length(FSectHF)) or
    (FHFDone and (FSection = FHFSection)) then
    Exit;
  FHFDone := True;
  FHFSection := FSection;
  S := FSectHF[FSection];
  FNumPos := ppNone;
  if FEvenOdd then
    Even := 1
  else
    Even := 0;
  if Even = 1 then
  begin
    PlaceSide(APar, S.Part[0], S.Part[1], hfHeaderA, hfHeaderB, False);
    PlaceSide(APar, S.Part[2], S.Part[3], hfFooterA, hfFooterB, True);
  end
  else
  begin
    PlaceSide(APar, S.Part[0], '', hfHeaderA, hfHeaderB, False);
    PlaceSide(APar, S.Part[2], '', hfFooterA, hfFooterB, True);
  end;
  Style := NumStyleOf(S.NumFmt);
  if (FNumPos <> FCurNumPos) or (Style <> FCurNumStyle) then
  begin
    FDoc.AppendElement(APar, TPageNumberingElement.CreateFormat(FNumPos, Style));
    FCurNumPos := FNumPos;
    FCurNumStyle := Style;
  end;
  if (S.NumStart > 0) and not ((FSection = 0) and (S.NumStart = 1)) then
    FDoc.AppendElement(APar, TPageNumberingElement.CreateRestart(S.NumStart));
  { A title page whose first-page header or footer is empty (or missing)
    goes without; one with a text of its own is not kept. }
  if S.TitlePg then
  begin
    Supp := [];
    if PartIsEmpty(S.Part[4]) then
    begin
      if FHF[hfHeaderA].Active then
        Include(Supp, spHeaderA);
      if FCurNumPos in [ppTopLeft, ppTopCenter, ppTopRight, ppTopOutside] then
        Include(Supp, spPageNumber);
    end;
    if PartIsEmpty(S.Part[5]) then
    begin
      if FHF[hfFooterA].Active then
        Include(Supp, spFooterA);
      if FCurNumPos in [ppBottomLeft, ppBottomCenter, ppBottomRight, ppBottomOutside] then
        Include(Supp, spPageNumber);
    end;
    if Supp <> [] then
      FDoc.AppendElement(APar, TPageNumberingElement.CreateSuppress(Supp));
  end;
end;

procedure TDocxImporter.Load(Parts: TPackageParts);
var
  Main, Styles, Numbering, Settings, Theme, Core, Rels, Notes, Endnotes: TXMLDocument;
  Body, C: TDOMNode;
  Last: TDOMElement;
begin
  if not Parts.Has('word/document.xml') then
    raise EDocxError.Create(rsErrNotAWordDocumentNoWord);
  Main := nil;
  Styles := nil;
  Numbering := nil;
  Settings := nil;
  Theme := nil;
  Core := nil;
  Rels := nil;
  Notes := nil;
  Endnotes := nil;
  FParts := Parts;
  try
    Main := ParseXmlPart(Parts, 'word/document.xml', True);
    Styles := ParseXmlPart(Parts, 'word/styles.xml', False);
    Numbering := ParseXmlPart(Parts, 'word/numbering.xml', False);
    Settings := ParseXmlPart(Parts, 'word/settings.xml', False);
    Theme := ParseXmlPart(Parts, 'word/theme/theme1.xml', False);
    Core := ParseXmlPart(Parts, 'docProps/core.xml', False);
    Rels := ParseXmlPart(Parts, 'word/_rels/document.xml.rels', False);
    Notes := ParseXmlPart(Parts, 'word/footnotes.xml', False);
    Endnotes := ParseXmlPart(Parts, 'word/endnotes.xml', False);
    if Notes <> nil then
      FNotes := Notes.DocumentElement;
    if Endnotes <> nil then
      FEndnotes := Endnotes.DocumentElement;
    if Rels <> nil then
      ReadRels(Rels.DocumentElement);
    FDoc.Reset;
    if Theme <> nil then
      ReadTheme(Theme.DocumentElement);
    if Styles <> nil then
      ReadStyles(Styles.DocumentElement);
    if Numbering <> nil then
      ReadNumbering(Numbering.DocumentElement);
    if Settings <> nil then
      ReadSettings(Settings.DocumentElement);
    Body := ChildEl(Main.DocumentElement, 'w:body');
    if Body = nil then
      raise EDocxError.Create(rsErrDocumentXmlHasNoWBody);
    { The page setup of the first section is the document's; every later
      section whose setup differs gets a page setup code. }
    ScanSections(Body);
    Last := ChildEl(Body, 'w:sectPr');
    AddSection(Last);
    ReadNoteNumbers(Last);     { (the last section's, for the whole document) }
    FinishSectionColumns;
    SetupDefaults;
    FState := DefaultFormattingState(FDoc.Defaults);
    FFirstParagraph := True;
    FSection := 0;
    WalkBlocks(Body);
    FlushPending;
    if Core <> nil then
    begin
      C := Core.DocumentElement.FirstChild;
      while C <> nil do
      begin
        if IsEl(C, 'dc:title') then
          FDoc.Title := Trim(C.TextContent);
        C := C.NextSibling;
      end;
    end;
    FDoc.Normalize;
  finally
    Main.Free;
    Styles.Free;
    Numbering.Free;
    Settings.Free;
    Theme.Free;
    Core.Free;
    Rels.Free;
    Notes.Free;
    Endnotes.Free;
  end;
end;

{ A section's header (or footer): with an even-page one (and the document
  set for different odd and even pages), A on odd and B on even pages;
  otherwise A on every page.  A page number paragraph becomes the page
  numbering, when the header has not taken it and both have one at the same
  place (or mirrored: the outside corner). }
procedure TDocxImporter.PlaceSide(APar: TParagraph; const AOdd, AEven: string;
  AKindA, AKindB: THeaderFooterKind; AFooter: Boolean);
const
  Fixed: array[Boolean, 0..2] of TPageNumPosition = (
    (ppTopLeft, ppTopCenter, ppTopRight), (ppBottomLeft, ppBottomCenter, ppBottomRight));
  Outside: array[Boolean] of TPageNumPosition = (ppTopOutside, ppBottomOutside);
var
  OddX, EvenX: TXMLDocument;
  OddEl, EvenEl: TDOMElement;
  NumOdd, NumEven: TDOMNode;
  AlOdd, AlEven: Integer;
  OddDoc, EvenDoc: TDocument;
begin
  OddX := nil;
  EvenX := nil;
  OddDoc := nil;
  EvenDoc := nil;
  try
    OddEl := nil;
    EvenEl := nil;
    if AOdd <> '' then
      OddX := ParseXmlPart(FParts, AOdd, False);
    if OddX <> nil then
      OddEl := OddX.DocumentElement;
    if AEven <> '' then
      EvenX := ParseXmlPart(FParts, AEven, False);
    if EvenX <> nil then
      EvenEl := EvenX.DocumentElement;
    NumOdd := nil;
    NumEven := nil;
    if FNumPos = ppNone then
    begin
      NumOdd := NumberParagraph(OddEl, AFooter, AlOdd);
      if NumOdd <> nil then
      begin
        if EvenEl = nil then
          FNumPos := Fixed[AFooter, AlOdd]
        else
        begin
          NumEven := NumberParagraph(EvenEl, AFooter, AlEven);
          if NumEven = nil then
            NumOdd := nil
          else if AlEven = AlOdd then
            FNumPos := Fixed[AFooter, AlOdd]
          else if (AlOdd = 2) and (AlEven = 0) then
            FNumPos := Outside[AFooter]
          else
            NumOdd := nil;
        end;
        if NumOdd = nil then
          NumEven := nil;
      end;
    end;
    if OddEl <> nil then
      OddDoc := ImportContent(OddEl, NumOdd, RelsPartOf(AOdd));
    if EvenEl <> nil then
      EvenDoc := ImportContent(EvenEl, NumEven, RelsPartOf(AEven));
  except
    OddDoc.Free;
    EvenDoc.Free;
    OddX.Free;
    EvenX.Free;
    raise;
  end;
  OddX.Free;
  EvenX.Free;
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
procedure TDocxImporter.SetHF(APar: TParagraph; AKind: THeaderFooterKind; AOcc: THFOccurrence;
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

procedure LoadDocumentFromDocx(Doc: TDocument; const AFileName: string);
var
  Parts: TPackageParts;
  PartsOwner: specialize TOwned<TPackageParts>;
begin
  Parts := PartsOwner.Own(TPackageParts.Create);
  try
    ReadPackageFile(AFileName, Parts);
  except
    on E: EPackageError do
      raise EDocxError.Create(E.Message);
  end;
  LoadDocumentFromDocxParts(Doc, Parts);
end;

procedure LoadDocumentFromDocxParts(Doc: TDocument; Parts: TPackageParts);
var
  X: TDocxImporter;
  XOwner: specialize TOwned<TDocxImporter>;
begin
  X := XOwner.Own(TDocxImporter.Create(Doc));
  X.Load(Parts);
end;

end.
