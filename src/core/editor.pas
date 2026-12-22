unit Editor;

{ The editing controller (specification sections 8 and 9).

  TEditor owns the caret, the selection, the undo history and the clipboard
  fragment, and turns user intentions (type, delete, move, apply bold, undo)
  into model operations.  The WYSIWYG view and the Reveal Codes view are both
  thin clients of this one object, which is what keeps them synchronized.
  Nothing here depends on Lazarus.

  Caret model.  A caret is (paragraph, slot).  A paragraph is a sequence of
  items: each text code point is an item and each code is an item.  Slot k is
  the gap after k items.  Because a code is an item, the gaps on either side
  of a code are different slots, so the caret can sit before or after a code
  exactly.

  Two movement modes share this caret:
    cmContent  the normal editing view.  Codes are invisible: the caret steps
               over text only and hops across codes.  Arriving from the left
               it stops before the codes, arriving from the right it stops
               after them, so typing at a boundary behaves as expected.
    cmCodes    the Reveal Codes view.  Every code is a step of its own. }

{$I defines.inc}

interface

uses
  SysUtils, Classes, Types, DocumentTokens, Formatting, DocumentModel,
  EditCommands, UnicodeUtils, WpImage, TextSearch, Graphemes;

type
  TCaretMode = (cmContent, cmCodes);
  TListStyleArray = array of TListStyle;

  { One cell of a table: its first column, how many columns it takes, and
    its paragraphs First..Last. }
  TTableCellRef = record
    Col, Span: Integer;
    First, Last: Integer;
  end;
  TTableRowRef = record
    Cells: array of TTableCellRef;
  end;
  { Where the parts of a table are: the paragraph and element index of its
    [TBL DEF], the rows, and the first paragraph after the table (the one
    holding [TBL OFF], or ParagraphCount when the table runs to the end). }
  TTableMap = record
    DefPara, DefElement: Integer;
    Def: TTableDef;
    Rows: array of TTableRowRef;
    EndPara: Integer;
  end;

  { Raised by an editing command while the editor is read-only; nothing has
    changed when it is raised. }
  EDocumentReadOnly = class(Exception);

  TEditor = class
  private
    FCaret, FAnchor: TCaretPos;
    FClip: TDocumentFragment;
    FClipText: UnicodeString;
    FCurrent: TTransaction;
    FDepth: Integer;
    FDoc: TDocument;
    FGoal: Integer;
    FMode: TCaretMode;
    FOnCaretChanged: TNotifyEvent;
    FOnDocumentChanged: TNotifyEvent;
    FReadOnly: Boolean;
    FReusing: Boolean;
    FSmartQuotes: Boolean;
    FTypingCaret: TCaretPos;
    FTypingValid: Boolean;
    FUndo: TUndoManager;
    procedure AbortAction;
    procedure AdjustForInsert(AParagraph, ASlot: Integer);
    procedure AdjustForRemove(AParagraph, ASlot: Integer);
    procedure ApplyFormat(ANew: TInlineElement; AToggle: TToggleKind;
      APair: Boolean);
    procedure ApplyParagraphCode(ANew: TInlineElement; AProp: TFormattingProperty;
      ARestoreAfter, AWholeDocument, AFirstOnly: Boolean);
    procedure BeginAction(const AName: string; ATyping: Boolean);
    function CaretCell(const AMap: TTableMap; out ARow, ACell: Integer): Boolean;
    function CaretColumn: Integer;
    function CharItemIndex(AParagraph, AColumn: Integer): Integer;
    function Clamp(const C: TCaretPos): TCaretPos;
    function CloneFragment(AFragment: TDocumentFragment): TDocumentFragment;
    function Cmp(const A, B: TCaretPos): Integer;
    function ColumnOf(const C: TCaretPos): Integer;
    function ContentSlotAtColumn(AParagraph, AColumn: Integer): Integer;
    procedure DeleteParagraphsInAction(AFrom, ATill: Integer);
    procedure DeleteRangeCmd(const A, B: TCaretPos);
    procedure DeleteSelectionInAction;
    procedure DeleteTableInAction(const AMap: TTableMap);
    procedure DeleteTextRange(AParagraph, AFromCol, ATillCol: Integer);
    procedure EndAction;
    procedure Exec(ACmd: TEditCommand);
    function FragmentItems(AFragment: TDocumentFragment; AParagraph: Integer): Integer;
    function GetHasSelection: Boolean;
    function InsertCellParagraphs(AAt, ACount: Integer; const ADef: TTableDef;
      AWithDef: Boolean): Integer;
    procedure InsertCodeAtInAction(const C: TCaretPos; ACode: TInlineElement);
    procedure InsertHardBreak(ACode: TInlineElement; const AName: string);
    function InsertPlainCellInAction(AAt: Integer): Integer;
    function ItemCount(AParagraph: Integer): Integer;
    { The paragraph's items as code points, 0 for each code. }
    function ItemPoints(AParagraph: Integer): TCodePoints;
    function LeadingTableSlot(AParagraph: Integer): Integer;
    procedure ListFormats(A, B: Integer; out AStyles: TListStyleArray;
      out ALevels: TIntegerDynArray);
    procedure MergeKeepingFormat(AIndex: Integer);
    procedure NotifyCaret;
    procedure NotifyDocument;
    function ParagraphPoints(AParagraph: Integer): TCodePoints;
    procedure ParagraphRange(out A, B: Integer);
    function ParagraphStyleCodes(AParagraph: Integer): TInlineElementArray;
    function PosOf(const C: TCaretPos): TDocumentPosition;
    procedure PropagateFirstLine(AFromParagraph: Integer; AOldCur, ANewCur: Double);
    procedure PutCaretInCell(AParagraph: Integer);
    procedure PutStyleOnParagraphInAction(const AStyle: IParagraphStyle);
    procedure ReplaceElementInAction(AParagraph, AElement: Integer; ANew: TInlineElement);
    function RestoringCode(AKind: TInlineKind; AToggle: TToggleKind;
      const AState: TFormattingState): TInlineElement;
    procedure SetCellSpanInAction(AParagraph, ASpan: Integer);
    procedure SetListRange(A, B: Integer; const AStyles: TListStyleArray;
      const ALevels: TIntegerDynArray; const AName: string);
    procedure SetMode(AValue: TCaretMode);
    procedure SkipTableCodes;
    function SlotAtColumn(AParagraph, AColumn: Integer): Integer;
    { A slot inside a grapheme cluster moved back to the cluster's start. }
    function SnapToCluster(AParagraph, ASlot: Integer): Integer;
    procedure Vertical(ADelta: Integer; Extend: Boolean);

  public
    constructor Create(ADocument: TDocument);
    { Runs several commands as one undo step.  Always pair BeginGroup with
      EndGroup in a try..finally; if a command fails, everything done since
      BeginGroup is rolled back and EndGroup does nothing. }
    procedure BeginGroup(const AName: string);
    function CanRedo: Boolean;
    { Undo ------------------------------------------------------------------ }
    function CanUndo: Boolean;
    { The lines the caret's cell has, and whether they are its own. }
    function CellLinesAtCaret(out AOwn: Boolean; out ALines: TCellSides): Boolean;
    { Moves the left indent of the paragraphs by ADelta points (not below 0). }
    procedure ChangeLeftIndent(ADelta: Double);
    procedure ChangeListLevel(ADelta: Integer);
    procedure ClearSelection;
    { Every straight quote in the selection (the whole document without one)
      turned into the quotation mark it stands for (ASmart), or every
      quotation mark turned straight; one undo step.  Returns the number
      changed. }
    function ConvertQuotes(ASmart: Boolean): Integer;
    { Clipboard ------------------------------------------------------------ }
    procedure Copy;
    procedure Cut;
    procedure DeleteBackward;
    procedure DeleteForward;
    procedure DeleteSelection;
    { Removes a style that is not built in: its paragraphs, in headers,
      footers and footnotes too, become body text. }
    procedure DeleteStyle(const AStyle: IParagraphStyle);
    { Deletes the whole table at the caret, text and all. }
    procedure DeleteTable;
    { Deletes the caret's column and its text; its width goes to the column
      beside it.  The last column: the table. }
    procedure DeleteTableColumn;
    { Deletes the caret's row and its text (the last row: the table). }
    procedure DeleteTableRow;
    procedure DeleteWordBackward;
    procedure DeleteWordForward;
    procedure EndGroup;
    { Puts ACopies copies of the caret's label right after it, each after a
      hard page break, as one undo step; the labels after it move on.  The
      label's own [Page] codes (the sheet's, at the start) are not copied.
      False, changing nothing, when the label is empty. }
    function FillLabel(ACopies: Integer): Boolean;
    { Find and replace.  Matches lie inside one paragraph.  Find searches from
      the end (or, backward, the start) of the selection or from the caret,
      wraps round the document, and selects the match.  ReplaceCurrent replaces
      the selection when it is a match and then finds the next one; the
      replacement takes the formatting in force where the match started.
      ReplaceAll is one undo step and returns the number of replacements. }
    function Find(const ANeedle: UnicodeString; const AOptions: TFindOptions;
      ABackward: Boolean): Boolean;
    { The code for this header or footer that is in force at the caret: the
      last one before it, or else the first one after it. }
    function FindHeaderFooter(AWhich: THeaderFooterKind;
      out AParagraph, AElement: Integer): Boolean;
    { The footnote nearest the caret in its paragraph (before it first). }
    function FootnoteNearCaret(out AParagraph, AElement: Integer): Boolean;
    function FormattingAtCaret: TFormattingState;
    { The nearest [Graphic] code before the caret in its paragraph. }
    function GraphicBeforeCaret(out AParagraph, AElement: Integer): Boolean;
    { Inserts a code at the caret; takes ownership. }
    procedure InsertCode(ACode: TInlineElement);
    { Inserts a hard column break at the caret and starts a new paragraph, so
      the text after the caret begins in the next column. }
    procedure InsertColumnBreak;
    { Inserts a [Footnote] code holding AContent (taken over) and the object
      character its number is drawn at. }
    { A footnote (or with AEndnote an endnote) at the caret, owning AContent. }
    procedure InsertFootnote(AContent: TDocument; AEndnote: Boolean = False);
    { Inserts a picture at the caret: a [Graphic] code followed by its object
      character.  AWidth is in points; 0 fits the width of the text area. }
    procedure InsertGraphic(const AImage: IWpImage; const AName: UnicodeString;
      AWidth: Double); overload;
    { The same, attached to the paragraph or to the page (see TImagePlacement). }
    procedure InsertGraphic(const AImage: IWpImage; const AName: UnicodeString;
      AWidth: Double; const APlace: TImagePlacement); overload;
    { A horizontal line code at the caret, then a new paragraph, as a page
      break is put in: in an empty paragraph it makes a line on its own,
      after text a line under that text.  The caret goes on below it. }
    procedure InsertHorizontalLine(const AOptions: THorzLineOptions);
    { Inserts a hard page break at the caret and starts a new paragraph, so
      the text after the caret begins on the next page. }
    procedure InsertPageBreak;
    { Inserts a [Page Number] code and its object character. }
    procedure InsertPageNumber;
    { A page numbering code: at the caret (at the start of a selection, which
      is kept), or with AWholeDocument at the very start of the document,
      where it replaces a code of the same action already standing before
      the first text. }
    procedure InsertPageNumbering(ACode: TPageNumberingElement; AWholeDocument: Boolean);
    { A [Pleading] code, placed as InsertPageNumbering places its code (one
      already before the first text is replaced).  With AGrid the text is set
      to the numbered lines from the same place: no space between
      paragraphs, double spacing and a [Line Height] of half the pleading
      spacing (12 points for 24).  One undo step. }
    procedure InsertPleading(ACode: TPleadingElement; AWholeDocument, AGrid: Boolean);
    procedure InsertParagraphBreak;
    { Puts a table of ACols columns (equal widths across the text width) and
      ARows rows at the caret, the text after the caret going on after it,
      and puts the caret in the first cell.  ATotalWidth (points) is the
      width to share; 0 takes the text width at the caret. }
    procedure InsertTable(ACols, ARows: Integer; ALines: TCellSides; ATotalWidth: Double = 0);
    { A column to the right or left of the caret's: the caret's column gives
      it half its width. }
    procedure InsertTableColumn(ARight: Boolean);
    procedure InsertTableRow(ABelow: Boolean);
    function InTableAtCaret: Boolean;
    { Joins cells side by side into one (its [CELL] gets SPAN n; the text of
      the others goes on in it, their empty paragraphs go): the selected
      cells of one row, or without a selection the caret's cell and the one
      to its right. }
    procedure JoinCells;
    { The label the caret is in, on a label sheet: its paragraphs, from just
      after a hard page break to the next one (or the end of the document). }
    procedure LabelAtCaret(out AFirst, ALast: Integer);
    { True when Tab and Shift+Tab should change the list level rather than
      type a tab: the caret is at the start of a list item's text, or a
      selection covers more than one paragraph and starts in a list item. }
    function ListLevelKeysApply: Boolean;
    procedure MoveDocumentEnd(Extend: Boolean);
    procedure MoveDocumentStart(Extend: Boolean);
    procedure MoveDown(Extend: Boolean);
    procedure MoveLeft(Extend: Boolean);
    procedure MoveParagraphDown(Extend: Boolean);
    procedure MoveParagraphEnd(Extend: Boolean);
    procedure MoveParagraphStart(Extend: Boolean);
    { Ctrl+Up and Ctrl+Down: to the start of the paragraph (of the one
      before, when already there), and to the start of the next one (the
      end of the last).  With Extend, whole paragraphs are selected. }
    procedure MoveParagraphUp(Extend: Boolean);
    procedure MoveRight(Extend: Boolean);
    { Tab and Shift+Tab in a table: to the next (ADelta 1) or previous cell.
      Tab in the last cell adds a row.  False when the caret is not in a
      table. }
    function MoveToCell(ADelta: Integer): Boolean;
    procedure MoveUp(Extend: Boolean);
    { Words: the caret jumps to the start of the next word or back to the start
      of the word before it (by Unicode letter, digit, punctuation and space
      classes), and at the end or start of a paragraph into the next or
      previous one.  In the codes view they step by one item like the arrows. }
    procedure MoveWordLeft(Extend: Boolean);
    procedure MoveWordRight(Extend: Boolean);
    { A new paragraph style named AName that formats like the caret's
      paragraph: the codes of its style, if it has one, with the codes at its
      start (before its text) on top.  The paragraph is given the new style,
      and its codes the style now holds are removed where their effect ends
      with the paragraph.  One undo step. }
    function NewStyleFromParagraph(const AName: UnicodeString): IParagraphStyle;
    { Removes codes that change nothing, as one undo step; returns how many. }
    function NormalizeDocument: Integer;
    { Formatting in effect at the end of the caret's paragraph, including its
      own paragraph codes. }
    function ParagraphFormatAtCaret: TFormattingState;
    { The style of the caret's paragraph, or nil for body text. }
    function ParagraphStyleAtCaret: IParagraphStyle;
    procedure Paste;
    { Pastes text that came from outside; uses the internal fragment (with
      its codes) when the text is what Copy last produced. }
    procedure PasteExternal(const AText: UnicodeString);
    procedure Redo;
    function RedoName: string;
    procedure RenameStyle(const AStyle: IParagraphStyle; const AName: UnicodeString);
    function ReplaceAll(const ANeedle, AReplacement: UnicodeString;
      const AOptions: TFindOptions): Integer;
    { Replaces one code with another (direct code modification). }
    procedure ReplaceCode(AParagraph, AElementIndex: Integer; ANewCode: TInlineElement);
    function ReplaceCurrent(const ANeedle, AReplacement: UnicodeString;
      const AOptions: TFindOptions): Boolean;
    { Forgets undo history and puts the caret at the start; call after the
      document content was replaced (new file, open). }
    procedure ResetState;
    { A built-in style back to how it comes: name and codes. }
    procedure ResetStyle(const AStyle: IParagraphStyle);
    procedure SelectAll;
    function SelectedText: UnicodeString;
    { Selection bounds in document order; only meaningful with a selection. }
    procedure SelectionBounds(out AFrom, ATill: TCaretPos);
    function SelectionMatches(const ANeedle: UnicodeString; const AOptions: TFindOptions): Boolean;
    procedure SelectParagraphAt(AParagraph: Integer);
    { Selects text columns [AFromCol, ATillCol) of a paragraph. }
    procedure SelectTextRange(AParagraph, AFromCol, ATillCol: Integer);
    { Selects the word (or run of spaces or punctuation) at a text column, or a
      whole paragraph. }
    procedure SelectWordAt(AParagraph, AColumn: Integer);
    { Paragraph formatting.  Each command applies to the paragraphs of the
      selection (or the caret's paragraph) by putting a code at the start of
      the first one, replacing the codes of that kind in the others, and
      restoring the previous value at the start of the next paragraph, so
      nothing after the selection changes. }
    procedure SetAlignment(AAlign: TParagraphAlign);
    procedure SetCaret(AParagraph, ASlot: Integer; Extend: Boolean);
    { Places the caret after AColumn text characters of a paragraph (before
      any codes at that point), as a mouse click in the normal view does. }
    procedure SetCaretAtTextColumn(AParagraph, AColumn: Integer; Extend: Boolean);
    { The lines of the caret's cell: its own (AOwn) or the table's. }
    procedure SetCellLines(AOwn: Boolean; ALines: TCellSides);
    { Newspaper columns (a count of 1 ends them).  With a selection, for the
      selected paragraphs, and the columns before them come back after;
      otherwise from the caret's paragraph on. }
    procedure SetColumns(const ADef: TColumnDef);
    { Changes the document defaults (base font size, line spacing, default
      paper) as one undo step. }
    procedure SetDefaults(const ANew: TDocumentDefaults);
    procedure SetDirection(ADirection: TTextDirection);
    { Changes the document's title and legal filing setting as one undo
      step; does nothing when neither changes. }
    procedure SetDocumentSettings(const ATitle: UnicodeString; ALegalFiling: Boolean;
      AFootnoteStyle, AEndnoteStyle: TPageNumStyle);
    { Sets the first-line indent in points (negative for a hanging indent).
      With AFromHere the code goes at the start of the paragraph (the first
      one of a selection) and stays in force for every later paragraph until
      another indent code; otherwise only the paragraph or selection is
      changed and the old value comes back after it.  The left and right
      indents are kept. }
    procedure SetFirstLineIndent(AFirst: Double; AFromHere: Boolean);
    procedure SetFontFamily(const AFamily: UnicodeString);
    procedure SetFontSize(const ASize: TFontSize);
    procedure SetIndents(ALeft, ARight, AFirst: Double);
    procedure SetLanguage(const ATag: UnicodeString);
    { Numbers the list (or outline) the caret is in with a scheme: every
      numbered code from the start of the list to its end gets it, as one
      undo step.  False when the caret is not in a list with numbered
      items. }
    function SetListScheme(AScheme: TNumberScheme): Boolean;
    procedure SetListStart(AStart: Integer);
    { Changes the footnote separator and note spacing as one undo step;
      does nothing when they do not change. }
    procedure SetNoteSeparator(const ANew: TNoteSeparator);
    { Paper and margins.  For the whole document one code at the start
      replaces all others; from here on, one code at the start of the
      paragraph begins a new section there. }
    procedure SetPageSetup(const ASetup: TPageSetup; AWholeDocument: Boolean);
    { Gives the paragraphs of the selection (or the caret's) a paragraph
      style: their [STYLE] codes are replaced by one at the start of each.
      nil makes them body text (no style). }
    procedure SetParagraphStyle(const AStyle: IParagraphStyle);
    procedure SetSpacing(ABefore, AAfter, ALine: Double);
    { A [Line Height] code for the caret's paragraph or the selected ones:
      AHeight points, or 0 for automatic.  Restored after them. }
    procedure SetLineHeight(AHeight: Double);
    { Changes the caret table's [TBL DEF] (column widths, default lines).
      The number of columns may not change. }
    procedure SetTableDef(const ADef: TTableDef);
    procedure SetTabSet(const ATabs: TTabSet);
    { Splits the caret's joined cell back into single cells: the new ones,
      empty, follow it. }
    procedure SplitCell;
    { ---- tables ---- }
    { The table paragraph AParagraph is in (False when it is not in one). }
    function TableMapAt(AParagraph: Integer; out AMap: TTableMap): Boolean;
    { Caret ---------------------------------------------------------------- }
    { Number of text characters before a caret (codes do not count): the
      column the normal view draws it at. }
    function TextColumnOf(const C: TCaretPos): Integer;
    { [BLOCK PROTECT ON] .. [BLOCK PROTECT OFF] around the selection, or the
      caret's paragraph: the layout keeps those lines on one page.  Inside
      protected text it takes the protection off the selection instead. }
    procedure ToggleBlockProtect;
    { Formatting.  With a selection a code is inserted at its start and one
      that restores the previous state at its end.  Without a selection a
      toggle inserts an ON/OFF pair with the caret between, and a value
      code is inserted at the caret. }
    procedure ToggleBold;
    procedure ToggleItalic;
    { Lists.  ToggleList makes the paragraphs of the selection (or the
      caret's paragraph) items of a bulleted or numbered list, each keeping
      its level; when they all are items of that style already, it ends the
      list for them instead.  ChangeListLevel moves the list items among
      them ADelta levels in (positive) or out, between 1 and MaxListLevel.
      Like the other paragraph commands they restore the previous list state
      after the last paragraph.  SetListStart makes the caret's paragraph a
      numbered item with that number (0 removes a restart).  ToggleList with
      lsBody makes the paragraphs body text of the list: indented to their
      level, unnumbered, without breaking the numbering. }
    procedure ToggleList(AStyle: TListStyle);
    procedure ToggleSuperscript;
    procedure ToggleUnderline;
    { What a key types: TypeText, but with SmartQuotes a " or ' goes in as
      the quotation mark for the text's language.  The straight quote is
      typed first and then swapped as an undo step of its own, so that Undo
      straight after gives back the straight quote (for inches, say). }
    procedure TypeKey(const AText: UnicodeString);
    { Editing -------------------------------------------------------------- }
    { Types text at the caret, replacing any selection.  Line breaks start new
      paragraphs; other control characters are dropped. }
    procedure TypeText(const AText: UnicodeString);
    procedure Undo;
    { Number of steps on the undo stack. }
    function UndoDepth: Integer;
    function UndoName: string;
    { The same for an existing style: AStyle takes the caret paragraph's
      formatting, and every paragraph with that style changes. }
    procedure UpdateStyleFromParagraph(const AStyle: IParagraphStyle);
    destructor Destroy; override;
    property Anchor: TCaretPos read FAnchor;
    property Caret: TCaretPos read FCaret;
    { Plain text for the system clipboard, after Copy or Cut. }
    property ClipboardText: UnicodeString read FClipText;
    property Document: TDocument read FDoc;
    property HasSelection: Boolean read GetHasSelection;
    property Mode: TCaretMode read FMode write SetMode;
    property OnCaretChanged: TNotifyEvent read FOnCaretChanged write FOnCaretChanged;
    property OnDocumentChanged: TNotifyEvent read FOnDocumentChanged write FOnDocumentChanged;
    { Read-only: every command that would change the document raises
      EDocumentReadOnly before it changes anything, and undo and redo do
      nothing.  Moving the caret, selecting and copying still work. }
    property ReadOnly: Boolean read FReadOnly write FReadOnly;
    { Smart quotes: TypeKey turns a typed " or ' into the quotation mark it
      stands for (unit SmartQuotes).  Off unless the owner turns it on. }
    property SmartQuotes: Boolean read FSmartQuotes write FSmartQuotes;
  end;

implementation

uses
  Math, ParagraphStyles, CoreStrings, SmartQuotes;

{ True when the paragraph holds a table code. }
function HasTableCode(P: TParagraph): Boolean;
var
  I: Integer;
begin
  for I := 0 to P.Count - 1 do
    if IsTableCode(P[I].Kind) then
      Exit(True);
  Result := False;
end;

{ ---- construction and helpers ---- }

constructor TEditor.Create(ADocument: TDocument);
begin
  inherited Create;
  FDoc := ADocument;
  FUndo := TUndoManager.Create;
  FMode := cmContent;
  FGoal := -1;
end;

procedure TEditor.AbortAction;
begin
  { Roll back whatever the failed action already did. }
  if FDepth = 0 then
    Exit;
  FDepth := 0;
  if FCurrent <> nil then
  begin
    if not FReusing then
    begin
      FCurrent.Undo;
      FCaret := FCurrent.CaretBefore;
      FAnchor := FCurrent.AnchorBefore;
      FCurrent.Free;
    end;
    FCurrent := nil;
  end;
  FReusing := False;
  FTypingValid := False;
end;

procedure TEditor.AdjustForInsert(AParagraph, ASlot: Integer);
begin
  if (FCaret.Paragraph = AParagraph) and (FCaret.Slot >= ASlot) then
    Inc(FCaret.Slot);
  if (FAnchor.Paragraph = AParagraph) and (FAnchor.Slot >= ASlot) then
    Inc(FAnchor.Slot);
end;

procedure TEditor.AdjustForRemove(AParagraph, ASlot: Integer);
begin
  if (FCaret.Paragraph = AParagraph) and (FCaret.Slot > ASlot) then
    Dec(FCaret.Slot);
  if (FAnchor.Paragraph = AParagraph) and (FAnchor.Slot > ASlot) then
    Dec(FAnchor.Slot);
end;

procedure TEditor.ApplyFormat(ANew: TInlineElement; AToggle: TToggleKind; APair: Boolean);
var
  A, B, NewCaret, NewAnchor: TCaretPos;
  StateB: TFormattingState;
  Reversed, SameParagraph: Boolean;
  Closing: TInlineElement;
begin
  BeginAction(rsUndoFormatting, False);
  try
    if HasSelection then
    begin
      Reversed := Cmp(FAnchor, FCaret) > 0;
      SelectionBounds(A, B);
      StateB := FDoc.GetFormattingAt(PosOf(B));
      SameParagraph := A.Paragraph = B.Paragraph;
      Closing := RestoringCode(ANew.Kind, AToggle, StateB);
      { Closing code first, so the start slot is not disturbed. }
      InsertCodeAtInAction(B, Closing);
      InsertCodeAtInAction(A, ANew);
      NewAnchor := A;
      Inc(NewAnchor.Slot);
      NewCaret := B;
      if SameParagraph then
        Inc(NewCaret.Slot);
      if Reversed then
      begin
        FAnchor := NewCaret;
        FCaret := NewAnchor;
      end
      else
      begin
        FAnchor := NewAnchor;
        FCaret := NewCaret;
      end;
    end
    else if APair then
    begin
      { Toggle with no selection: ON and OFF, caret between them. }
      StateB := FDoc.GetFormattingAt(PosOf(FCaret));
      Closing := RestoringCode(ANew.Kind, AToggle, StateB);
      InsertCodeAtInAction(FCaret, Closing);
      InsertCodeAtInAction(FCaret, ANew);
      Inc(FCaret.Slot);
      FAnchor := FCaret;
    end
    else
    begin
      InsertCodeAtInAction(FCaret, ANew);
      Inc(FCaret.Slot);
      FAnchor := FCaret;
    end;
    FGoal := -1;
    EndAction;
  except
    AbortAction;
    raise;
  end;
end;

{ ---- transactions ---- }

procedure TEditor.BeginAction(const AName: string; ATyping: Boolean);
begin
  { Every change to the document starts here (an action, or a group of
    them), so this one check keeps a read-only document unchanged. }
  if FReadOnly and (FDepth = 0) then
    raise EDocumentReadOnly.Create(rsDocumentReadOnly);
  Inc(FDepth);
  if FDepth > 1 then
    Exit;
  FReusing := False;
  if ATyping and FTypingValid and (Cmp(FCaret, FTypingCaret) = 0) and
    (FUndo.Last <> nil) and FUndo.Last.Typing and not HasSelection then
  begin
    FCurrent := FUndo.Last;
    FReusing := True;
  end
  else
  begin
    FCurrent := TTransaction.Create(AName, ATyping);
    FCurrent.CaretBefore := FCaret;
    FCurrent.AnchorBefore := FAnchor;
  end;
end;

procedure TEditor.BeginGroup(const AName: string);
begin
  BeginAction(AName, False);
end;

function TEditor.CanRedo: Boolean;
begin
  Result := FUndo.CanRedo and not FReadOnly;
end;

{ ---- undo ---- }

function TEditor.CanUndo: Boolean;
begin
  Result := FUndo.CanUndo and not FReadOnly;
end;

function TEditor.CaretCell(const AMap: TTableMap; out ARow, ACell: Integer): Boolean;
var
  R, C: Integer;
begin
  for R := 0 to High(AMap.Rows) do
    for C := 0 to High(AMap.Rows[R].Cells) do
      if (FCaret.Paragraph >= AMap.Rows[R].Cells[C].First) and
        (FCaret.Paragraph <= AMap.Rows[R].Cells[C].Last) then
      begin
        ARow := R;
        ACell := C;
        Exit(True);
      end;
  ARow := 0;
  ACell := 0;
  Result := False;
end;

function TEditor.CaretColumn: Integer;
begin
  Result := TextColumnOf(FCaret);
end;

function TEditor.CellLinesAtCaret(out AOwn: Boolean; out ALines: TCellSides): Boolean;
var
  Map: TTableMap;
  R, C, EI: Integer;
  P: TParagraph;
begin
  AOwn := False;
  ALines := [];
  Map := Default(TTableMap);
  Result := TableMapAt(FCaret.Paragraph, Map) and CaretCell(Map, R, C);
  if not Result then
    Exit;
  ALines := Map.Def.Lines;
  P := FDoc.Paragraphs[Map.Rows[R].Cells[C].First];
  for EI := P.Count - 1 downto 0 do
    if P[EI].Kind = ikTableCell then
    begin
      if TTableCellElement(P[EI]).OwnLines then
      begin
        AOwn := True;
        ALines := TTableCellElement(P[EI]).Lines;
      end;
      Break;
    end;
end;

procedure TEditor.ChangeLeftIndent(ADelta: Double);
var
  S: TFormattingState;
  L: Double;
begin
  S := ParagraphFormatAtCaret;
  L := S.LeftIndent + ADelta;
  if L < 0 then
    L := 0;
  SetIndents(L, S.RightIndent, S.FirstLineIndent);
end;

procedure TEditor.ChangeListLevel(ADelta: Integer);
var
  A, B, I, L: Integer;
  Styles: TListStyleArray;
  Levels: TIntegerDynArray;
  Changed: Boolean;
begin
  ParagraphRange(A, B);
  ListFormats(A, B, Styles, Levels);
  Changed := False;
  for I := 0 to High(Styles) do
    if Styles[I] <> lsNone then
    begin
      L := Levels[I] + ADelta;
      if L < 1 then L := 1;
      if L > MaxListLevel then L := MaxListLevel;
      if L <> Levels[I] then
      begin
        Levels[I] := L;
        Changed := True;
      end;
    end;
  if Changed then
    SetListRange(A, B, Styles, Levels, rsUndoListLevel);
end;

{ The slot of the character at a text column (the item itself, so codes in
  front of it stay outside a range that starts there). }
function TEditor.CharItemIndex(AParagraph, AColumn: Integer): Integer;
var
  Items: TBooleanDynArray;
  I, Chars: Integer;
begin
  Items := FDoc.ItemIsCode(AParagraph);
  Chars := 0;
  for I := 0 to High(Items) do
    if not Items[I] then
    begin
      if Chars = AColumn then
        Exit(I);
      Inc(Chars);
    end;
  Result := Length(Items);
end;

function TEditor.Clamp(const C: TCaretPos): TCaretPos;
begin
  Result := C;
  if Result.Paragraph < 0 then Result.Paragraph := 0;
  if Result.Paragraph >= FDoc.ParagraphCount then
    Result.Paragraph := FDoc.ParagraphCount - 1;
  if Result.Slot < 0 then Result.Slot := 0;
  if Result.Slot > FDoc.SlotCount(Result.Paragraph) then
    Result.Slot := FDoc.SlotCount(Result.Paragraph);
end;

procedure TEditor.ClearSelection;
begin
  if HasSelection then
    SetCaret(FCaret.Paragraph, FCaret.Slot, False);
end;

{ ---- clipboard ---- }

function TEditor.CloneFragment(AFragment: TDocumentFragment): TDocumentFragment;
var
  PI, EI: Integer;
begin
  Result := TDocumentFragment.Create;
  for PI := 0 to AFragment.ParagraphCount - 1 do
  begin
    Result.AddParagraph;
    for EI := 0 to AFragment.ElementCount[PI] - 1 do
      Result.AddElement(PI, AFragment.Elements[PI, EI].Clone);
  end;
end;

function TEditor.Cmp(const A, B: TCaretPos): Integer;
begin
  if A.Paragraph <> B.Paragraph then
  begin
    if A.Paragraph < B.Paragraph then Exit(-1) else Exit(1);
  end;
  if A.Slot < B.Slot then Result := -1
  else if A.Slot > B.Slot then Result := 1
  else Result := 0;
end;

function TEditor.ColumnOf(const C: TCaretPos): Integer;
var
  Items: TBooleanDynArray;
  I: Integer;
begin
  if FMode = cmCodes then
    Exit(C.Slot);
  Items := FDoc.ItemIsCode(C.Paragraph);
  Result := 0;
  for I := 0 to C.Slot - 1 do
    if not Items[I] then
      Inc(Result);
end;

{ ---- words, find and replace ---- }

function TEditor.ContentSlotAtColumn(AParagraph, AColumn: Integer): Integer;
var
  Saved: TCaretMode;
begin
  Saved := FMode;
  FMode := cmContent;
  try
    Result := SlotAtColumn(AParagraph, AColumn);
  finally
    FMode := Saved;
  end;
end;

function TEditor.ConvertQuotes(ASmart: Boolean): Integer;
type
  TChange = record
    Para, Col: Integer;
    Mark: WideChar;
  end;
var
  A, B, C: TCaretPos;
  Changes: array of TChange;
  N, P, P0, P1, Col, C0, C1, K, AnchorPara, AnchorCol, CaretPara, CaretCol: Integer;
  Pts: TCodePoints;
  Straight, Mark: WideChar;
  Before: Cardinal;
  Whole: Boolean;
begin
  Result := 0;
  Whole := not HasSelection;
  if Whole then
  begin
    P0 := 0;
    P1 := FDoc.ParagraphCount - 1;
    A.Paragraph := 0;
    B.Paragraph := P1;
  end
  else
  begin
    SelectionBounds(A, B);
    P0 := A.Paragraph;
    P1 := B.Paragraph;
  end;
  { Where the selection (or the caret) is, to put it back: each change
    keeps the text's length, so the columns stay right. }
  AnchorPara := FAnchor.Paragraph;
  AnchorCol := TextColumnOf(FAnchor);
  CaretPara := FCaret.Paragraph;
  CaretCol := TextColumnOf(FCaret);
  Changes := nil;
  N := 0;
  for P := P0 to P1 do
  begin
    Pts := ParagraphPoints(P);
    C0 := 0;
    C1 := Length(Pts);
    if not Whole then
    begin
      if P = A.Paragraph then C0 := TextColumnOf(A);
      if P = B.Paragraph then C1 := TextColumnOf(B);
    end;
    for Col := C0 to C1 - 1 do
    begin
      Straight := StraightQuote(Pts[Col]);
      if Straight = #0 then
        Continue;
      if ASmart then
      begin
        if Pts[Col] <> Ord(Straight) then
          Continue;            { already a quotation mark: left as it is }
        if Col > 0 then
          Before := Pts[Col - 1]
        else
          Before := 0;
        C.Paragraph := P;
        C.Slot := CharItemIndex(P, Col);
        Mark := SmartQuote(Straight, Before,
          QuoteStyleFor(FDoc.GetFormattingAt(PosOf(C)).Language));
      end
      else
        Mark := Straight;
      if Ord(Mark) = Pts[Col] then
        Continue;
      { The marks already decided count as what comes before the next. }
      Pts[Col] := Ord(Mark);
      if N >= Length(Changes) then
        SetLength(Changes, N + 64);
      Changes[N].Para := P;
      Changes[N].Col := Col;
      Changes[N].Mark := Mark;
      Inc(N);
    end;
  end;
  if N = 0 then
    Exit;
  if ASmart then
    BeginGroup(rsUndoSmartenQuotes)
  else
    BeginGroup(rsUndoStraightenQuotes);
  try
    { Last first, so the positions of the earlier ones do not move. }
    for K := N - 1 downto 0 do
    begin
      SelectTextRange(Changes[K].Para, Changes[K].Col, Changes[K].Col + 1);
      TypeText(UnicodeString(Changes[K].Mark));
    end;
    SetCaretAtTextColumn(AnchorPara, AnchorCol, False);
    SetCaretAtTextColumn(CaretPara, CaretCol, not Whole);
  finally
    EndGroup;
  end;
  Result := N;
end;

procedure TEditor.Copy;
var
  A, B: TCaretPos;
begin
  if not HasSelection then
    Exit;
  SelectionBounds(A, B);
  FClip.Free;
  FClip := FDoc.ExtractFragment(PosOf(A), PosOf(B));
  FClipText := FClip.PlainText;
end;

procedure TEditor.Cut;
begin
  if not HasSelection then
    Exit;
  Copy;
  DeleteSelection;
end;

{ Removes paragraphs AFrom..ATill-1 with their text. }
procedure TEditor.DeleteParagraphsInAction(AFrom, ATill: Integer);
var
  A, B: TCaretPos;
begin
  if ATill <= AFrom then
    Exit;
  if ATill < FDoc.ParagraphCount then
  begin
    A.Paragraph := AFrom;
    A.Slot := 0;
    B.Paragraph := ATill;
    B.Slot := 0;
  end
  else if AFrom > 0 then
  begin
    A.Paragraph := AFrom - 1;
    A.Slot := ItemCount(AFrom - 1);
    B.Paragraph := ATill - 1;
    B.Slot := ItemCount(ATill - 1);
  end
  else
  begin
    A.Paragraph := 0;
    A.Slot := 0;
    B.Paragraph := ATill - 1;
    B.Slot := ItemCount(ATill - 1);
  end;
  DeleteRangeCmd(A, B);
end;

procedure TEditor.DeleteRangeCmd(const A, B: TCaretPos);
begin
  Exec(TDeleteRangeCommand.Create(FDoc, PosOf(A), PosOf(B)));
end;

procedure TEditor.DeleteSelection;
begin
  if not HasSelection then
    Exit;
  BeginAction(rsUndoDelete, False);
  try
    DeleteSelectionInAction;
    FGoal := -1;
    EndAction;
  except
    AbortAction;
    raise;
  end;
end;

procedure TEditor.DeleteSelectionInAction;
var
  A, B: TCaretPos;
begin
  if not HasSelection then
    Exit;
  SelectionBounds(A, B);
  DeleteRangeCmd(A, B);
  FCaret := A;
  FAnchor := A;
end;

procedure TEditor.DeleteTable;
var
  Map: TTableMap;
begin
  if not TableMapAt(FCaret.Paragraph, Map) then
    raise EDocumentError.Create(rsErrTheCaretIsNotInA);
  BeginAction(rsUndoDeleteTable, False);
  try
    DeleteTableInAction(Map);
    EndAction;
  except
    AbortAction;
    raise;
  end;
end;

procedure TEditor.DeleteTableInAction(const AMap: TTableMap);
var
  P: TParagraph;
  EI, First: Integer;
begin
  if AMap.EndPara < FDoc.ParagraphCount then
  begin
    P := FDoc.Paragraphs[AMap.EndPara];
    for EI := 0 to P.Count - 1 do
      if P[EI].Kind = ikTableOff then
      begin
        Exec(TRemoveElementCommand.Create(FDoc, AMap.EndPara, EI));
        Break;
      end;
  end;
  First := AMap.Rows[0].Cells[0].First;
  DeleteParagraphsInAction(First, AMap.EndPara);
  FCaret.Paragraph := Min(First, FDoc.ParagraphCount - 1);
  FCaret.Slot := 0;
  FAnchor := FCaret;
  FGoal := -1;
end;

procedure TEditor.DeleteTableRow;
var
  Map: TTableMap;
  R, C, A, B: Integer;
begin
  Map := Default(TTableMap);
  if not (TableMapAt(FCaret.Paragraph, Map) and CaretCell(Map, R, C)) then
    raise EDocumentError.Create(rsErrTheCaretIsNotInA);
  BeginAction(rsUndoDeleteRow, False);
  try
    if Length(Map.Rows) = 1 then
      DeleteTableInAction(Map)
    else
    begin
      A := Map.Rows[R].Cells[0].First;
      if R < High(Map.Rows) then
        B := Map.Rows[R + 1].Cells[0].First
      else
        B := Map.EndPara;
      if R = 0 then
      begin
        { The next row becomes the first and takes the [TBL DEF]. }
        FCaret.Paragraph := B;
        FCaret.Slot := 0;
        InsertCodeAtInAction(FCaret, TTableDefElement.Create(Map.Def));
      end;
      DeleteParagraphsInAction(A, B);
      if R < High(Map.Rows) then
        PutCaretInCell(A)
      else
        PutCaretInCell(Map.Rows[R - 1].Cells[0].First);
    end;
    EndAction;
  except
    AbortAction;
    raise;
  end;
end;

procedure TEditor.DeleteTextRange(AParagraph, AFromCol, ATillCol: Integer);
var
  A, B: TCaretPos;
begin
  A.Paragraph := AParagraph;
  A.Slot := ContentSlotAtColumn(AParagraph, AFromCol);
  B.Paragraph := AParagraph;
  B.Slot := ContentSlotAtColumn(AParagraph, ATillCol);
  if Cmp(A, B) >= 0 then
    Exit;
  BeginAction(rsUndoDelete, False);
  try
    DeleteRangeCmd(A, B);
    FCaret := A;
    FAnchor := A;
    FGoal := -1;
    EndAction;
  except
    AbortAction;
    raise;
  end;
end;

procedure TEditor.DeleteWordBackward;
var
  Pts: TCodePoints;
  Col, Target: Integer;
begin
  if HasSelection then
  begin
    DeleteSelection;
    Exit;
  end;
  Col := CaretColumn;
  if (FMode = cmCodes) or (Col = 0) then
  begin
    DeleteBackward;
    Exit;
  end;
  Pts := ParagraphPoints(FCaret.Paragraph);
  Target := PreviousWordStart(Pts, Col);
  DeleteTextRange(FCaret.Paragraph, Target, Col);
end;

procedure TEditor.DeleteWordForward;
var
  Pts: TCodePoints;
  Col, Target: Integer;
begin
  if HasSelection then
  begin
    DeleteSelection;
    Exit;
  end;
  Pts := ParagraphPoints(FCaret.Paragraph);
  Col := CaretColumn;
  if (FMode = cmCodes) or (Col >= Length(Pts)) then
  begin
    DeleteForward;
    Exit;
  end;
  Target := NextWordStart(Pts, Col);
  DeleteTextRange(FCaret.Paragraph, Col, Target);
end;

procedure TEditor.EndAction;
begin
  Dec(FDepth);
  if FDepth > 0 then
    Exit;
  FCurrent.CaretAfter := FCaret;
  FCurrent.AnchorAfter := FAnchor;
  FTypingValid := FCurrent.Typing;
  FTypingCaret := FCaret;
  if FReusing then
    FReusing := False
  else
    FUndo.Push(FCurrent);
  FCurrent := nil;
  NotifyDocument;
  NotifyCaret;
end;

procedure TEditor.EndGroup;
begin
  if FDepth > 0 then
    EndAction;
end;

procedure TEditor.Exec(ACmd: TEditCommand);
begin
  FCurrent.Execute(ACmd);
end;

function TEditor.Find(const ANeedle: UnicodeString; const AOptions: TFindOptions;
  ABackward: Boolean): Boolean;
var
  Needle, Pts: TCodePoints;
  A, B, From: TCaretPos;
  P0, C0, P, At, Start, Count: Integer;
begin
  Result := False;
  Needle := ToCodePoints(ANeedle);
  if Length(Needle) = 0 then
    Exit;
  if HasSelection then
  begin
    SelectionBounds(A, B);
    if ABackward then From := A else From := B;
  end
  else
    From := FCaret;
  P0 := From.Paragraph;
  C0 := TextColumnOf(From);
  Count := FDoc.ParagraphCount;
  { Paragraph P0 from the start position, then the others in order, then P0
    again from the other side (wrapping round the document). }
  for P := 0 to Count do
  begin
    if ABackward then
      At := P0 - P
    else
      At := P0 + P;
    if At < 0 then At := At + Count;
    if At >= Count then At := At - Count;
    Pts := ParagraphPoints(At);
    if P = 0 then
    begin
      if ABackward then Start := C0 - Length(Needle) else Start := C0;
    end
    else if ABackward then
      Start := Length(Pts)
    else
      Start := 0;
    if FindInText(Pts, Needle, Start, ABackward, AOptions, Start) then
    begin
      if (P = Count) and (not ABackward) and (Start >= C0) then
        Continue;
      if (P = Count) and ABackward and (Start + Length(Needle) <= C0) then
        Continue;
      SelectTextRange(At, Start, Start + Length(Needle));
      Exit(True);
    end;
  end;
end;

function TEditor.FindHeaderFooter(AWhich: THeaderFooterKind;
  out AParagraph, AElement: Integer): Boolean;
var
  PI, EI, Slot: Integer;
  P: TParagraph;
  E: TInlineElement;
begin
  Result := False;
  AParagraph := -1;
  AElement := -1;
  { The last one at or before the caret. }
  for PI := 0 to FCaret.Paragraph do
  begin
    P := FDoc.Paragraphs[PI];
    Slot := 0;
    for EI := 0 to P.Count - 1 do
    begin
      E := P[EI];
      if (PI = FCaret.Paragraph) and (Slot >= FCaret.Slot) then
        Break;
      if (E.Kind = ikHeaderFooter) and (THeaderFooterElement(E).Which = AWhich) then
      begin
        AParagraph := PI;
        AElement := EI;
        Result := True;
      end;
      if E.Kind = ikText then
        Inc(Slot, CodePointLength(TTextElement(E).Text))
      else
        Inc(Slot);
    end;
  end;
  if Result then
    Exit;
  { Otherwise the first one after it. }
  for PI := FCaret.Paragraph to FDoc.ParagraphCount - 1 do
  begin
    P := FDoc.Paragraphs[PI];
    for EI := 0 to P.Count - 1 do
      if (P[EI].Kind = ikHeaderFooter) and (THeaderFooterElement(P[EI]).Which = AWhich) then
      begin
        AParagraph := PI;
        AElement := EI;
        Exit(True);
      end;
  end;
end;

function TEditor.FootnoteNearCaret(out AParagraph, AElement: Integer): Boolean;
var
  P: TParagraph;
  EI, Slot, After: Integer;
begin
  AParagraph := FCaret.Paragraph;
  AElement := -1;
  After := -1;
  P := FDoc.Paragraphs[AParagraph];
  Slot := 0;
  for EI := 0 to P.Count - 1 do
  begin
    if P[EI].Kind = ikFootnote then
    begin
      if Slot < FCaret.Slot then
        AElement := EI
      else if After < 0 then
        After := EI;
    end;
    if P[EI].Kind = ikText then
      Inc(Slot, CodePointLength(TTextElement(P[EI]).Text))
    else
      Inc(Slot);
  end;
  if AElement < 0 then
    AElement := After;
  Result := AElement >= 0;
end;

{ ---- formatting ---- }

function TEditor.FormattingAtCaret: TFormattingState;
begin
  Result := FDoc.GetFormattingAt(PosOf(FCaret));
end;

function TEditor.FragmentItems(AFragment: TDocumentFragment; AParagraph: Integer): Integer;
var
  EI: Integer;
  E: TInlineElement;
begin
  Result := 0;
  for EI := 0 to AFragment.ElementCount[AParagraph] - 1 do
  begin
    E := AFragment.Elements[AParagraph, EI];
    if E.Kind = ikText then
      Inc(Result, CodePointLength(TTextElement(E).Text))
    else
      Inc(Result);
  end;
end;

function TEditor.GetHasSelection: Boolean;
begin
  Result := Cmp(FCaret, FAnchor) <> 0;
end;

function TEditor.GraphicBeforeCaret(out AParagraph, AElement: Integer): Boolean;
var
  P: TParagraph;
  EI, Slot: Integer;
  E: TInlineElement;
begin
  Result := False;
  AParagraph := FCaret.Paragraph;
  AElement := -1;
  P := FDoc.Paragraphs[AParagraph];
  Slot := 0;
  for EI := 0 to P.Count - 1 do
  begin
    E := P[EI];
    if E.Kind = ikText then
      Inc(Slot, CodePointLength(TTextElement(E).Text))
    else
    begin
      if (E.Kind = ikImage) and (Slot < FCaret.Slot) then
      begin
        AElement := EI;
        Result := True;
      end;
      Inc(Slot);
    end;
  end;
end;

{ Inserts ACount cell paragraphs in front of paragraph AAt (after the last
  paragraph when AAt is ParagraphCount): the first starts a row ([ROW][CELL],
  with [TBL DEF] in front when AWithDef), the others [CELL].  Returns the
  index of the first. }
function TEditor.InsertCellParagraphs(AAt, ACount: Integer; const ADef: TTableDef;
  AWithDef: Boolean): Integer;
var
  K, N, Q: Integer;
  Append: Boolean;
  C: TCaretPos;

  procedure Put(ACode: TInlineElement);
  begin
    C.Paragraph := Q;
    C.Slot := N;
    InsertCodeAtInAction(C, ACode);
    Inc(N);
  end;

begin
  Append := AAt >= FDoc.ParagraphCount;
  if Append then
  begin
    Exec(TSplitParagraphCommand.Create(FDoc, FDoc.SlotToPosition(FDoc.ParagraphCount - 1,
      FDoc.SlotCount(FDoc.ParagraphCount - 1))));
    AAt := FDoc.ParagraphCount - 1;
  end;
  Result := AAt;
  Q := AAt;
  for K := 0 to ACount - 1 do
  begin
    N := 0;
    if K = 0 then
    begin
      if AWithDef then
        Put(TTableDefElement.Create(ADef));
      Put(TTableRowElement.Create);
    end;
    Put(TTableCellElement.Create(False, []));
    if not (Append and (K = ACount - 1)) then
      Exec(TSplitParagraphCommand.Create(FDoc, FDoc.SlotToPosition(Q, N)));
    Inc(Q);
  end;
end;

procedure TEditor.InsertCode(ACode: TInlineElement);
begin
  BeginAction(rsUndoInsertCode, False);
  try
    DeleteSelectionInAction;
    InsertCodeAtInAction(FCaret, ACode);
    Inc(FCaret.Slot);
    FAnchor := FCaret;
    FGoal := -1;
    EndAction;
  except
    AbortAction;
    raise;
  end;
end;

procedure TEditor.InsertCodeAtInAction(const C: TCaretPos; ACode: TInlineElement);
begin
  Exec(TInsertCodeCommand.Create(FDoc, PosOf(C), ACode));
end;

procedure TEditor.InsertColumnBreak;
begin
  InsertHardBreak(TColumnBreakElement.Create, rsUndoColumnBreak);
end;

procedure TEditor.InsertFootnote(AContent: TDocument; AEndnote: Boolean);
begin
  if AEndnote then
    BeginAction(rsUndoInsertEndnote, False)
  else
    BeginAction(rsUndoInsertFootnote, False);
  try
    DeleteSelectionInAction;
    InsertCodeAtInAction(FCaret, TFootnoteElement.Create(AContent, AEndnote));
    Inc(FCaret.Slot);
    Exec(TInsertTextCommand.Create(FDoc, PosOf(FCaret), UnicodeString(WideChar(ObjectCharacter))));
    Inc(FCaret.Slot);
    FAnchor := FCaret;
    FGoal := -1;
    EndAction;
  except
    AbortAction;
    raise;
  end;
end;

procedure TEditor.InsertGraphic(const AImage: IWpImage; const AName: UnicodeString;
  AWidth: Double);
begin
  InsertGraphic(AImage, AName, AWidth, InlinePlacement);
end;

procedure TEditor.InsertGraphic(const AImage: IWpImage; const AName: UnicodeString;
  AWidth: Double; const APlace: TImagePlacement);
begin
  BeginAction(rsUndoInsertGraphic, False);
  try
    DeleteSelectionInAction;
    InsertCodeAtInAction(FCaret, TImageElement.CreatePlaced(AImage, AWidth, AName, APlace));
    Inc(FCaret.Slot);
    Exec(TInsertTextCommand.Create(FDoc, PosOf(FCaret), UnicodeString(WideChar(ObjectCharacter))));
    Inc(FCaret.Slot);
    FAnchor := FCaret;
    FGoal := -1;
    EndAction;
  except
    AbortAction;
    raise;
  end;
end;

procedure TEditor.InsertHardBreak(ACode: TInlineElement; const AName: string);
begin
  BeginAction(AName, False);
  try
    DeleteSelectionInAction;
    InsertCodeAtInAction(FCaret, ACode);
    Inc(FCaret.Slot);
    Exec(TSplitParagraphCommand.Create(FDoc, PosOf(FCaret)));
    Inc(FCaret.Paragraph);
    FCaret.Slot := 0;
    FAnchor := FCaret;
    FGoal := -1;
    EndAction;
  except
    AbortAction;
    raise;
  end;
end;

procedure TEditor.InsertHorizontalLine(const AOptions: THorzLineOptions);
begin
  InsertHardBreak(THorzLineElement.Create(AOptions), rsUndoHorzLine);
end;

procedure TEditor.InsertPageBreak;
begin
  InsertHardBreak(TPageBreakElement.Create, rsUndoPageBreak);
end;

procedure TEditor.InsertPageNumber;
begin
  BeginAction(rsUndoInsertPageNumber, False);
  try
    DeleteSelectionInAction;
    InsertCodeAtInAction(FCaret, TPageNumberElement.Create);
    Inc(FCaret.Slot);
    Exec(TInsertTextCommand.Create(FDoc, PosOf(FCaret), UnicodeString(WideChar(ObjectCharacter))));
    Inc(FCaret.Slot);
    FAnchor := FCaret;
    FGoal := -1;
    EndAction;
  except
    AbortAction;
    raise;
  end;
end;

procedure TEditor.InsertPageNumbering(ACode: TPageNumberingElement; AWholeDocument: Boolean);
var
  A, B, At: TCaretPos;
  P: TParagraph;
  EI: Integer;
begin
  if AWholeDocument then
  begin
    P := FDoc.Paragraphs[0];
    for EI := 0 to P.Count - 1 do
    begin
      if P[EI].Kind = ikText then
        Break;
      if (P[EI].Kind = ikPageNumbering) and
        (TPageNumberingElement(P[EI]).Action = ACode.Action) then
      begin
        ReplaceCode(0, EI, ACode);
        Exit;
      end;
    end;
    At.Paragraph := 0;
    At.Slot := 0;
  end
  else if HasSelection then
  begin
    SelectionBounds(A, B);
    At := A;
  end
  else
    At := FCaret;
  BeginAction(rsUndoPageNumbering, False);
  try
    InsertCodeAtInAction(At, ACode);
    if not AWholeDocument then
    begin
      FCaret := At;
      Inc(FCaret.Slot);
      FAnchor := FCaret;
    end
    else if FCaret.Paragraph = 0 then
    begin
      Inc(FCaret.Slot);
      if FAnchor.Paragraph = 0 then
        Inc(FAnchor.Slot);
    end;
    FGoal := -1;
    EndAction;
  except
    AbortAction;
    raise;
  end;
end;

procedure TEditor.InsertPleading(ACode: TPleadingElement; AWholeDocument, AGrid: Boolean);
var
  Next: Integer;    { with AWholeDocument: the slot after the last code placed }

  { ACode at the caret; or at the start of the document, where it replaces a
    code of its kind before the first text or goes in at slot Next. }
  procedure Place(ACode: TInlineElement);
  var
    A, B, At: TCaretPos;
    P: TParagraph;
    EI: Integer;
  begin
    if AWholeDocument then
    begin
      P := FDoc.Paragraphs[0];
      for EI := 0 to P.Count - 1 do
      begin
        if P[EI].Kind = ikText then
          Break;
        if P[EI].Kind = ACode.Kind then
        begin
          ReplaceCode(0, EI, ACode);
          Next := EI + 1;      { codes before the text take one slot each }
          Exit;
        end;
      end;
      At.Paragraph := 0;
      At.Slot := Next;
    end
    else if HasSelection then
    begin
      SelectionBounds(A, B);
      At := A;
    end
    else
      At := FCaret;
    BeginAction(rsUndoPleading, False);
    try
      InsertCodeAtInAction(At, ACode);
      if not AWholeDocument then
      begin
        FCaret := At;
        Inc(FCaret.Slot);
        FAnchor := FCaret;
      end
      else
      begin
        Next := At.Slot + 1;
        if FCaret.Paragraph = 0 then
        begin
          Inc(FCaret.Slot);
          if FAnchor.Paragraph = 0 then
            Inc(FAnchor.Slot);
        end;
      end;
      FGoal := -1;
      EndAction;
    except
      AbortAction;
      raise;
    end;
  end;

begin
  Next := 0;
  BeginGroup(rsUndoPleading);
  try
    Place(ACode);
    if AGrid then
    begin
      Place(TSpacingElement.Create(0, 0, 2));
      Place(TLineHeightElement.Create(ACode.Spacing / 2));
    end;
  finally
    EndGroup;
  end;
end;

procedure TEditor.InsertParagraphBreak;
var
  Fmt: TFormattingState;
begin
  { Enter in an empty list item moves it a level out, or ends the list. }
  if not HasSelection and (FDoc.Paragraphs[FCaret.Paragraph].TextLength = 0) then
  begin
    Fmt := ParagraphFormatAtCaret;
    if Fmt.ListStyle in [lsBullet, lsNumber] then
    begin
      if Fmt.ListLevel > 1 then
        ChangeListLevel(-1)
      else
        ToggleList(Fmt.ListStyle);
      Exit;
    end;
  end;
  BeginAction(rsUndoNewParagraph, False);
  try
    DeleteSelectionInAction;
    SkipTableCodes;
    Exec(TSplitParagraphCommand.Create(FDoc, PosOf(FCaret)));
    FCaret.Paragraph := FCaret.Paragraph + 1;
    FCaret.Slot := 0;
    FAnchor := FCaret;
    FGoal := -1;
    EndAction;
  except
    AbortAction;
    raise;
  end;
end;

{ A new empty cell paragraph ([CELL]) in front of paragraph AAt, or after
  the last one when AAt is ParagraphCount.  Returns its index. }
function TEditor.InsertPlainCellInAction(AAt: Integer): Integer;
var
  Q: TCaretPos;
begin
  if AAt >= FDoc.ParagraphCount then
  begin
    Exec(TSplitParagraphCommand.Create(FDoc, FDoc.SlotToPosition(FDoc.ParagraphCount - 1,
      FDoc.SlotCount(FDoc.ParagraphCount - 1))));
    Q.Paragraph := FDoc.ParagraphCount - 1;
    Q.Slot := 0;
    InsertCodeAtInAction(Q, TTableCellElement.Create(False, []));
  end
  else
  begin
    Q.Paragraph := AAt;
    Q.Slot := 0;
    InsertCodeAtInAction(Q, TTableCellElement.Create(False, []));
    Exec(TSplitParagraphCommand.Create(FDoc, FDoc.SlotToPosition(AAt, 1)));
  end;
  Result := Q.Paragraph;
end;

procedure TEditor.InsertTable(ACols, ARows: Integer; ALines: TCellSides; ATotalWidth: Double);
var
  Fmt: TFormattingState;
  W: Double;
  Def: TTableDef;
  C: TCaretPos;
  First, R: Integer;
begin
  if (ACols < 1) or (ACols > MaxTableColumns) or (ARows < 1) or (ARows > 1000) then
    raise EDocumentError.CreateFmt(rsErrTableSize, [MaxTableColumns]);
  if InTableAtCaret then
    raise EDocumentError.Create(rsErrATableCannotGoInsideAnother);
  Fmt := ParagraphFormatAtCaret;
  W := Fmt.PageSetup.Width - Fmt.PageSetup.MarginLeft - Fmt.PageSetup.MarginRight;
  if Fmt.Columns.Count > 1 then
    W := (W - (Fmt.Columns.Count - 1) * Fmt.Columns.Gap) / Fmt.Columns.Count;
  W := W - Fmt.LeftIndent - Fmt.RightIndent;
  if ATotalWidth > 0 then
    W := ATotalWidth;
  if W < ACols * 18 then
    W := ACols * 18;
  Def := EvenTableDef(ACols, W, ALines);
  BeginAction(rsUndoCreateTable, False);
  try
    DeleteSelectionInAction;
    C := FCaret;
    if C.Slot > 0 then
    begin
      Exec(TSplitParagraphCommand.Create(FDoc, PosOf(C)));
      Inc(C.Paragraph);
      C.Slot := 0;
    end;
    First := C.Paragraph;
    for R := 0 to ARows - 1 do
      C.Paragraph := InsertCellParagraphs(C.Paragraph, ACols, Def, R = 0) + ACols;
    C.Slot := 0;
    InsertCodeAtInAction(C, TTableOffElement.Create);
    PutCaretInCell(First);
    EndAction;
  except
    AbortAction;
    raise;
  end;
end;

procedure TEditor.InsertTableRow(ABelow: Boolean);
var
  Map: TTableMap;
  R, C, At, First: Integer;
begin
  Map := Default(TTableMap);
  if not (TableMapAt(FCaret.Paragraph, Map) and CaretCell(Map, R, C)) then
    raise EDocumentError.Create(rsErrTheCaretIsNotInA);
  BeginAction(rsUndoInsertRow, False);
  try
    if ABelow then
    begin
      At := Map.Rows[R].Cells[High(Map.Rows[R].Cells)].Last + 1;
      First := InsertCellParagraphs(At, Length(Map.Def.Widths), Map.Def, False);
    end
    else
    begin
      At := Map.Rows[R].Cells[0].First;
      if At = Map.DefPara then
      begin
        { Above the first row: the new row takes the [TBL DEF]. }
        First := InsertCellParagraphs(At, Length(Map.Def.Widths), Map.Def, True);
        Exec(TRemoveElementCommand.Create(FDoc, At + Length(Map.Def.Widths), Map.DefElement));
      end
      else
        First := InsertCellParagraphs(At, Length(Map.Def.Widths), Map.Def, False);
    end;
    PutCaretInCell(First);
    EndAction;
  except
    AbortAction;
    raise;
  end;
end;

function TEditor.InTableAtCaret: Boolean;
var
  Map: TTableMap;
begin
  Result := TableMapAt(FCaret.Paragraph, Map);
end;

function TEditor.ItemCount(AParagraph: Integer): Integer;
begin
  Result := FDoc.SlotCount(AParagraph);
end;

function TEditor.ItemPoints(AParagraph: Integer): TCodePoints;
var
  P: TParagraph;
  EI, K, N: Integer;
  CP: TCodePoints;
begin
  P := FDoc.Paragraphs[AParagraph];
  Result := nil;
  N := 0;
  for EI := 0 to P.Count - 1 do
    if P[EI].Kind = ikText then
    begin
      CP := ToCodePoints(TTextElement(P[EI]).Text);
      SetLength(Result, N + Length(CP));
      for K := 0 to High(CP) do
        Result[N + K] := CP[K];
      Inc(N, Length(CP));
    end
    else
    begin
      SetLength(Result, N + 1);
      Result[N] := 0;
      Inc(N);
    end;
end;

procedure TEditor.JoinCells;
var
  Map: TTableMap;
  A, B: TCaretPos;
  R1, C1, R2, C2, K, EI, Span, Para: Integer;
  P: TParagraph;
  Saved: TCaretPos;
begin
  Map := Default(TTableMap);
  if not TableMapAt(FCaret.Paragraph, Map) then
    raise EDocumentError.Create(rsErrTheCaretIsNotInA);
  if HasSelection then
  begin
    SelectionBounds(A, B);
    Saved := FCaret;
    FCaret := A;
    if not CaretCell(Map, R1, C1) then
    begin
      FCaret := Saved;
      raise EDocumentError.Create(rsErrSelectCellsInsideOneTableTo);
    end;
    FCaret := B;
    if not CaretCell(Map, R2, C2) then
    begin
      FCaret := Saved;
      raise EDocumentError.Create(rsErrSelectCellsInsideOneTableTo);
    end;
    FCaret := Saved;
    if R1 <> R2 then
      raise EDocumentError.Create(rsErrOnlyCellsSideBySideIn);
    if C1 = C2 then
    begin
      if C2 >= High(Map.Rows[R1].Cells) then
        raise EDocumentError.Create(rsErrThereIsNoCellToThe);
      Inc(C2);
    end;
  end
  else
  begin
    CaretCell(Map, R1, C1);
    if C1 >= High(Map.Rows[R1].Cells) then
      raise EDocumentError.Create(rsErrThereIsNoCellToThe);
    C2 := C1 + 1;
  end;
  Span := Map.Rows[R1].Cells[C2].Col + Map.Rows[R1].Cells[C2].Span - Map.Rows[R1].Cells[C1].Col;
  BeginAction(rsUndoJoinCells, False);
  try
    { Right to left, so that the cells on the left keep their paragraphs. }
    for K := C2 downto C1 + 1 do
    begin
      Para := Map.Rows[R1].Cells[K].First;
      P := FDoc.Paragraphs[Para];
      for EI := P.Count - 1 downto 0 do
        if P[EI].Kind = ikTableCell then
        begin
          Exec(TRemoveElementCommand.Create(FDoc, Para, EI));
          Break;
        end;
      { An empty cell adds nothing to the joined one. }
      if (Map.Rows[R1].Cells[K].Last = Para) and (FDoc.Paragraphs[Para].Count = 0) then
        DeleteParagraphsInAction(Para, Para + 1);
    end;
    SetCellSpanInAction(Map.Rows[R1].Cells[C1].First, Span);
    PutCaretInCell(Map.Rows[R1].Cells[C1].First);
    EndAction;
  except
    AbortAction;
    raise;
  end;
end;

{ The list style and level of each paragraph A..B, in one pass. }
procedure TEditor.ListFormats(A, B: Integer; out AStyles: TListStyleArray;
  out ALevels: TIntegerDynArray);
var
  S, Fmt: TFormattingState;
  PI, EI: Integer;
  P: TParagraph;
begin
  AStyles := nil;
  ALevels := nil;
  SetLength(AStyles, B - A + 1);
  SetLength(ALevels, B - A + 1);
  S := FDoc.GetFormattingAt(FDoc.SlotToPosition(A, 0));
  for PI := A to B do
  begin
    P := FDoc.Paragraphs[PI];
    Fmt := S;
    for EI := 0 to P.Count - 1 do
      if P[EI].Kind in [ikList, ikStyle] then
        ApplyElement(Fmt, P[EI]);
    AStyles[PI - A] := Fmt.ListStyle;
    ALevels[PI - A] := Fmt.ListLevel;
    for EI := 0 to P.Count - 1 do
      ApplyElement(S, P[EI]);
    EndParagraph(S);
  end;
end;

function TEditor.ListLevelKeysApply: Boolean;
var
  F, T: TCaretPos;
  Fmt: TFormattingState;
  P: Integer;
begin
  Result := False;
  if FMode <> cmContent then
    Exit;
  if HasSelection then
  begin
    SelectionBounds(F, T);
    if F.Paragraph = T.Paragraph then
      Exit;
    P := F.Paragraph;
  end
  else
  begin
    if TextColumnOf(FCaret) <> 0 then
      Exit;
    P := FCaret.Paragraph;
  end;
  Fmt := FDoc.GetFormattingAt(FDoc.SlotToPosition(P, FDoc.SlotCount(P)));
  Result := Fmt.ListStyle <> lsNone;
end;

procedure TEditor.MoveDocumentEnd(Extend: Boolean);
var
  Last: Integer;
begin
  Last := FDoc.ParagraphCount - 1;
  SetCaret(Last, ItemCount(Last), Extend);
end;

procedure TEditor.MoveDocumentStart(Extend: Boolean);
begin
  SetCaret(0, 0, Extend);
end;

procedure TEditor.MoveDown(Extend: Boolean);
begin
  Vertical(1, Extend);
end;

procedure TEditor.MoveLeft(Extend: Boolean);
var
  A, B, C: TCaretPos;
  Items: TBooleanDynArray;
  I: Integer;
begin
  if HasSelection and not Extend then
  begin
    SelectionBounds(A, B);
    SetCaret(A.Paragraph, A.Slot, False);
    Exit;
  end;
  C := FCaret;
  if FMode = cmCodes then
  begin
    if C.Slot > 0 then
      Dec(C.Slot)
    else if C.Paragraph > 0 then
    begin
      Dec(C.Paragraph);
      C.Slot := ItemCount(C.Paragraph);
    end;
  end
  else
  begin
    Items := FDoc.ItemIsCode(C.Paragraph);
    I := C.Slot - 1;
    while (I >= 0) and Items[I] do
      Dec(I);
    if I >= 0 then
      C.Slot := PreviousGraphemeBoundary(ItemPoints(C.Paragraph), I + 1)  { before that character's cluster }
    else if C.Paragraph > 0 then
    begin
      Dec(C.Paragraph);
      C.Slot := ItemCount(C.Paragraph); { end of the previous paragraph }
    end
    else
      C.Slot := 0;
  end;
  SetCaret(C.Paragraph, C.Slot, Extend);
end;

procedure TEditor.MoveParagraphDown(Extend: Boolean);
var
  P: Integer;
begin
  P := FCaret.Paragraph;
  if P < FDoc.ParagraphCount - 1 then
    SetCaret(P + 1, 0, Extend)
  else
    SetCaret(P, ItemCount(P), Extend);
end;

procedure TEditor.MoveParagraphEnd(Extend: Boolean);
begin
  SetCaret(FCaret.Paragraph, ItemCount(FCaret.Paragraph), Extend);
end;

procedure TEditor.MoveParagraphStart(Extend: Boolean);
begin
  SetCaret(FCaret.Paragraph, 0, Extend);
end;

procedure TEditor.MoveParagraphUp(Extend: Boolean);
var
  P: Integer;
  AtStart: Boolean;
begin
  P := FCaret.Paragraph;
  { In the normal view codes at the start do not count: the caret before
    the first character is at the start. }
  AtStart := (FCaret.Slot = 0) or ((FMode = cmContent) and (TextColumnOf(FCaret) = 0));
  if AtStart and (P > 0) then
    Dec(P);
  SetCaret(P, 0, Extend);
end;

procedure TEditor.MoveRight(Extend: Boolean);
var
  A, B, C: TCaretPos;
  Items: TBooleanDynArray;
  I: Integer;
begin
  if HasSelection and not Extend then
  begin
    SelectionBounds(A, B);
    SetCaret(B.Paragraph, B.Slot, False);
    Exit;
  end;
  C := FCaret;
  if FMode = cmCodes then
  begin
    if C.Slot < ItemCount(C.Paragraph) then
      Inc(C.Slot)
    else if C.Paragraph < FDoc.ParagraphCount - 1 then
    begin
      Inc(C.Paragraph);
      C.Slot := 0;
    end;
  end
  else
  begin
    Items := FDoc.ItemIsCode(C.Paragraph);
    I := C.Slot;
    while (I < Length(Items)) and Items[I] do
      Inc(I);
    if I < Length(Items) then
      C.Slot := NextGraphemeBoundary(ItemPoints(C.Paragraph), I)   { just after its cluster }
    else if C.Paragraph < FDoc.ParagraphCount - 1 then
    begin
      Inc(C.Paragraph);
      C.Slot := 0;
    end;
  end;
  SetCaret(C.Paragraph, C.Slot, Extend);
end;

function TEditor.MoveToCell(ADelta: Integer): Boolean;
var
  Map: TTableMap;
  R, C: Integer;
begin
  Map := Default(TTableMap);
  Result := TableMapAt(FCaret.Paragraph, Map) and CaretCell(Map, R, C);
  if not Result then
    Exit;
  if ADelta > 0 then
  begin
    if C < High(Map.Rows[R].Cells) then
      Inc(C)
    else if R < High(Map.Rows) then
    begin
      Inc(R);
      C := 0;
    end
    else
    begin
      InsertTableRow(True);       { Tab in the last cell adds a row }
      Exit;
    end;
  end
  else
  begin
    if C > 0 then
      Dec(C)
    else if R > 0 then
    begin
      Dec(R);
      C := High(Map.Rows[R].Cells);
    end;
  end;
  PutCaretInCell(Map.Rows[R].Cells[C].First);
  NotifyCaret;
end;

procedure TEditor.MoveUp(Extend: Boolean);
begin
  Vertical(-1, Extend);
end;

procedure TEditor.MoveWordLeft(Extend: Boolean);
var
  Pts: TCodePoints;
  Col, Target: Integer;
begin
  if FMode = cmCodes then
  begin
    MoveLeft(Extend);
    Exit;
  end;
  Col := CaretColumn;
  if Col = 0 then
  begin
    if FCaret.Paragraph > 0 then
      SetCaret(FCaret.Paragraph - 1, ItemCount(FCaret.Paragraph - 1), Extend)
    else
      SetCaret(0, 0, Extend);
    Exit;
  end;
  Pts := ParagraphPoints(FCaret.Paragraph);
  Target := PreviousWordStart(Pts, Col);
  if Target = 0 then
    SetCaret(FCaret.Paragraph, 0, Extend)
  else
    SetCaret(FCaret.Paragraph, ContentSlotAtColumn(FCaret.Paragraph, Target), Extend);
end;

procedure TEditor.MoveWordRight(Extend: Boolean);
var
  Pts: TCodePoints;
  Col, Target: Integer;
begin
  if FMode = cmCodes then
  begin
    MoveRight(Extend);
    Exit;
  end;
  Pts := ParagraphPoints(FCaret.Paragraph);
  Col := CaretColumn;
  if Col >= Length(Pts) then
  begin
    if FCaret.Paragraph < FDoc.ParagraphCount - 1 then
      SetCaret(FCaret.Paragraph + 1, 0, Extend)
    else
      SetCaret(FCaret.Paragraph, ItemCount(FCaret.Paragraph), Extend);
    Exit;
  end;
  Target := NextWordStart(Pts, Col);
  if Target >= Length(Pts) then
    SetCaret(FCaret.Paragraph, ItemCount(FCaret.Paragraph), Extend)
  else
    SetCaret(FCaret.Paragraph, ContentSlotAtColumn(FCaret.Paragraph, Target), Extend);
end;

function TEditor.NewStyleFromParagraph(const AName: UnicodeString): IParagraphStyle;
var
  Codes: TInlineElementArray;
  I: Integer;
begin
  Codes := ParagraphStyleCodes(FCaret.Paragraph);
  try
    Result := TParagraphStyle.Create(FDoc.NewStyleId, AName, False);
    Result.SetCodes(Codes);
  finally
    for I := 0 to High(Codes) do
      Codes[I].Free;
  end;
  BeginAction(rsUndoNewStyle, False);
  try
    Exec(TStyleListCommand.Create(FDoc, Result, False));
    PutStyleOnParagraphInAction(Result);
    EndAction;
  except
    AbortAction;
    raise;
  end;
end;

function TEditor.NormalizeDocument: Integer;
var
  Redundant: TElementRefArray;
  I: Integer;
begin
  Result := 0;
  Redundant := FDoc.RedundantCodes;
  if Length(Redundant) = 0 then
    Exit;
  BeginAction(rsUndoNormalize, False);
  try
    { Backwards, so earlier indices stay valid while text re-joins. }
    for I := High(Redundant) downto 0 do
      Exec(TRemoveElementCommand.Create(FDoc, Redundant[I].Paragraph, Redundant[I].Element));
    Result := Length(Redundant);
    FCaret := Clamp(FCaret);
    FAnchor := Clamp(FAnchor);
    EndAction;
  except
    AbortAction;
    raise;
  end;
end;

procedure TEditor.NotifyCaret;
begin
  if Assigned(FOnCaretChanged) then
    FOnCaretChanged(Self);
end;

procedure TEditor.NotifyDocument;
begin
  if Assigned(FOnDocumentChanged) then
    FOnDocumentChanged(Self);
end;

function TEditor.ParagraphFormatAtCaret: TFormattingState;
begin
  Result := FDoc.GetFormattingAt(FDoc.SlotToPosition(FCaret.Paragraph,
    FDoc.SlotCount(FCaret.Paragraph)));
end;

function TEditor.ParagraphPoints(AParagraph: Integer): TCodePoints;
begin
  Result := ToCodePoints(FDoc.Paragraphs[AParagraph].PlainText);
end;

{ The paragraphs a paragraph command applies to. }
procedure TEditor.ParagraphRange(out A, B: Integer);
var
  F, T: TCaretPos;
begin
  if HasSelection then
  begin
    SelectionBounds(F, T);
    A := F.Paragraph;
    B := T.Paragraph;
    if (B > A) and (T.Slot = 0) then
      Dec(B);
  end
  else
  begin
    A := FCaret.Paragraph;
    B := A;
  end;
end;

function TEditor.ParagraphStyleAtCaret: IParagraphStyle;
var
  P: TParagraph;
  EI: Integer;
begin
  Result := nil;
  P := FDoc.Paragraphs[FCaret.Paragraph];
  for EI := 0 to P.Count - 1 do
    if P[EI].Kind = ikStyle then
      Result := TStyleElement(P[EI]).Style;
end;

procedure TEditor.Paste;
var
  Frag: TDocumentFragment;
  Last: Integer;
begin
  if (FClip = nil) or FClip.IsEmpty then
    Exit;
  Frag := CloneFragment(FClip);
  BeginAction(rsUndoPaste, False);
  try
    DeleteSelectionInAction;
    Exec(TInsertFragmentCommand.Create(FDoc, PosOf(FCaret), Frag));
    Last := Frag.ParagraphCount - 1;
    if Last = 0 then
      Inc(FCaret.Slot, FragmentItems(Frag, 0))
    else
    begin
      Inc(FCaret.Paragraph, Last);
      FCaret.Slot := FragmentItems(Frag, Last);
    end;
    FAnchor := FCaret;
    FGoal := -1;
    EndAction;
  except
    AbortAction;
    raise;
  end;
end;

procedure TEditor.PasteExternal(const AText: UnicodeString);
begin
  if (FClip <> nil) and (AText = FClipText) then
    Paste
  else
    TypeText(AText);
end;

function TEditor.PosOf(const C: TCaretPos): TDocumentPosition;
begin
  Result := FDoc.SlotToPosition(C.Paragraph, C.Slot);
end;

{ Later indent codes that merely repeat the first-line indent that was in force
  (for example the code that restores the indents after a block set with
  Indent more) are changed to the new one, so that "from here on" really
  reaches every paragraph.  A code counts as repeating it when its first-line
  value equals the one in force just before it, or the one in force before
  this change; a code with a first-line value of its own is left alone.  A
  hanging indent is limited to the left indent of that code. }
procedure TEditor.PropagateFirstLine(AFromParagraph: Integer; AOldCur, ANewCur: Double);
type
  TChange = record
    Paragraph, Index: Integer;
    Left, Right, First: Double;
  end;
var
  Changes: array of TChange;
  N, PI, EI: Integer;
  P: TParagraph;
  C: TIndentElement;
  NewFirst, OldBase, NewBaseValue: Double;
begin
  Changes := nil;
  N := 0;
  OldBase := AOldCur;
  NewBaseValue := ANewCur;
  for PI := AFromParagraph to FDoc.ParagraphCount - 1 do
  begin
    P := FDoc.Paragraphs[PI];
    for EI := 0 to P.Count - 1 do
      if P[EI].Kind = ikIndent then
      begin
        C := TIndentElement(P[EI]);
        if (Abs(C.First - AOldCur) < 1e-9) or (Abs(C.First - OldBase) < 1e-9) then
        begin
          NewFirst := ANewCur;
          if Abs(C.First - OldBase) < 1e-9 then
            NewFirst := NewBaseValue;
          if C.Left + NewFirst < 0 then
            NewFirst := -C.Left;
          if Abs(NewFirst - C.First) > 1e-9 then
          begin
            SetLength(Changes, N + 1);
            Changes[N].Paragraph := PI;
            Changes[N].Index := EI;
            Changes[N].Left := C.Left;
            Changes[N].Right := C.Right;
            Changes[N].First := NewFirst;
            Inc(N);
          end;
          AOldCur := C.First;
          ANewCur := NewFirst;
        end
        else
        begin
          AOldCur := C.First;
          ANewCur := C.First;
        end;
      end;
  end;
  for EI := N - 1 downto 0 do
    ReplaceCode(Changes[EI].Paragraph, Changes[EI].Index,
      TIndentElement.Create(Changes[EI].Left, Changes[EI].Right, Changes[EI].First));
end;

procedure TEditor.PutCaretInCell(AParagraph: Integer);
begin
  FCaret.Paragraph := AParagraph;
  FCaret.Slot := LeadingTableSlot(AParagraph);
  FCaret := Clamp(FCaret);
  FAnchor := FCaret;
  FGoal := -1;
end;

procedure TEditor.Redo;
var
  T: TTransaction;
begin
  if FReadOnly then
    Exit;
  FTypingValid := False;
  T := FUndo.Redo;
  if T = nil then
    Exit;
  FCaret := Clamp(T.CaretAfter);
  FAnchor := Clamp(T.AnchorAfter);
  FGoal := -1;
  NotifyDocument;
  NotifyCaret;
end;

function TEditor.RedoName: string;
begin
  Result := FUndo.RedoName;
end;

function TEditor.ReplaceAll(const ANeedle, AReplacement: UnicodeString;
  const AOptions: TFindOptions): Integer;
type
  TMatch = record
    Para, From: Integer;
  end;
var
  Needle, Pts: TCodePoints;
  Found: array of TMatch;
  N, P, At, K: Integer;
begin
  Result := 0;
  Needle := ToCodePoints(ANeedle);
  if Length(Needle) = 0 then
    Exit;
  Found := nil;
  N := 0;
  for P := 0 to FDoc.ParagraphCount - 1 do
  begin
    Pts := ParagraphPoints(P);
    At := 0;
    while FindInText(Pts, Needle, At, False, AOptions, K) do
    begin
      if N >= Length(Found) then
        SetLength(Found, N + 64);
      Found[N].Para := P;
      Found[N].From := K;
      Inc(N);
      At := K + Length(Needle);
    end;
  end;
  if N = 0 then
    Exit;
  BeginGroup(rsUndoReplaceAll);
  try
    { Last match first, so the positions of the earlier ones do not move. }
    for K := N - 1 downto 0 do
    begin
      SelectTextRange(Found[K].Para, Found[K].From, Found[K].From + Length(Needle));
      if AReplacement = '' then
        DeleteSelection
      else
        TypeText(AReplacement);
    end;
  finally
    EndGroup;
  end;
  Result := N;
end;

procedure TEditor.ReplaceCode(AParagraph, AElementIndex: Integer;
  ANewCode: TInlineElement);
var
  P: TParagraph;
  I, Slot: Integer;
begin
  if (AParagraph < 0) or (AParagraph >= FDoc.ParagraphCount) then
  begin
    ANewCode.Free;
    raise EDocumentError.Create('Paragraph index out of range');
  end;
  P := FDoc.Paragraphs[AParagraph];
  if (AElementIndex < 0) or (AElementIndex >= P.Count) or not P[AElementIndex].IsCode then
  begin
    ANewCode.Free;
    raise EDocumentError.Create('There is no code at that position');
  end;
  Slot := 0;
  for I := 0 to AElementIndex - 1 do
    if P[I].Kind = ikText then
      Inc(Slot, CodePointLength(TTextElement(P[I]).Text))
    else
      Inc(Slot);
  BeginAction(rsUndoChangeCode, False);
  try
    Exec(TRemoveElementCommand.Create(FDoc, AParagraph, AElementIndex));
    Exec(TInsertCodeCommand.Create(FDoc, FDoc.SlotToPosition(AParagraph, Slot), ANewCode));
    EndAction;
  except
    AbortAction;
    raise;
  end;
end;

function TEditor.ReplaceCurrent(const ANeedle, AReplacement: UnicodeString;
  const AOptions: TFindOptions): Boolean;
begin
  Result := False;
  if SelectionMatches(ANeedle, AOptions) then
  begin
    if AReplacement = '' then
      DeleteSelection
    else
      TypeText(AReplacement);
    Result := True;
  end;
  Find(ANeedle, AOptions, False);
end;

{ ---- caret movement ---- }

procedure TEditor.ResetState;
begin
  FUndo.Clear;
  FCurrent.Free;
  FCurrent := nil;
  FDepth := 0;
  FTypingValid := False;
  FCaret.Paragraph := 0;
  FCaret.Slot := 0;
  FAnchor := FCaret;
  FGoal := -1;
  NotifyDocument;
  NotifyCaret;
end;

{ A code that puts AState's value of the given property back. }
function TEditor.RestoringCode(AKind: TInlineKind; AToggle: TToggleKind;
  const AState: TFormattingState): TInlineElement;
begin
  case AKind of
    ikToggle:
      case AToggle of
        tgBold: Result := TToggleElement.Create(tgBold, AState.Bold);
        tgItalic: Result := TToggleElement.Create(tgItalic, AState.Italic);
        tgSuperscript: Result := TToggleElement.Create(tgSuperscript, AState.Superscript);
        tgBlockProtect: Result := TToggleElement.Create(tgBlockProtect, AState.BlockProtect);
      else
        Result := TToggleElement.Create(tgUnderline, AState.Underline);
      end;
    ikFontFamily: Result := TFontFamilyElement.Create(AState.FontFamily);
    ikFontSize: Result := TFontSizeElement.Create(AState.FontSize);
    ikLanguage: Result := TLanguageElement.Create(AState.Language);
  else
    Result := TDirectionElement.Create(AState.Direction);
  end;
end;

procedure TEditor.SelectAll;
var
  Last: Integer;
begin
  Last := FDoc.ParagraphCount - 1;
  FAnchor.Paragraph := 0;
  FAnchor.Slot := 0;
  FCaret.Paragraph := Last;
  FCaret.Slot := ItemCount(Last);
  FGoal := -1;
  FTypingValid := False;
  NotifyCaret;
end;

function TEditor.SelectedText: UnicodeString;
var
  A, B: TCaretPos;
  Frag: TDocumentFragment;
begin
  Result := '';
  if not HasSelection then
    Exit;
  SelectionBounds(A, B);
  Frag := FDoc.ExtractFragment(PosOf(A), PosOf(B));
  try
    Result := Frag.PlainText;
  finally
    Frag.Free;
  end;
end;

procedure TEditor.SelectionBounds(out AFrom, ATill: TCaretPos);
begin
  if Cmp(FAnchor, FCaret) <= 0 then
  begin
    AFrom := FAnchor;
    ATill := FCaret;
  end
  else
  begin
    AFrom := FCaret;
    ATill := FAnchor;
  end;
end;

function TEditor.SelectionMatches(const ANeedle: UnicodeString;
  const AOptions: TFindOptions): Boolean;
var
  Needle, Pts: TCodePoints;
  A, B: TCaretPos;
  F, T, At: Integer;
begin
  Result := False;
  Needle := ToCodePoints(ANeedle);
  if (Length(Needle) = 0) or not HasSelection then
    Exit;
  SelectionBounds(A, B);
  if A.Paragraph <> B.Paragraph then
    Exit;
  F := TextColumnOf(A);
  T := TextColumnOf(B);
  if T - F <> Length(Needle) then
    Exit;
  Pts := ParagraphPoints(A.Paragraph);
  Result := FindInText(Pts, Needle, F, False, AOptions, At) and (At = F);
end;

procedure TEditor.SelectParagraphAt(AParagraph: Integer);
begin
  if (AParagraph < 0) or (AParagraph >= FDoc.ParagraphCount) then
    Exit;
  FAnchor.Paragraph := AParagraph;
  FAnchor.Slot := 0;
  FCaret.Paragraph := AParagraph;
  FCaret.Slot := ItemCount(AParagraph);
  FGoal := -1;
  FTypingValid := False;
  NotifyCaret;
end;

procedure TEditor.SelectTextRange(AParagraph, AFromCol, ATillCol: Integer);
begin
  FAnchor.Paragraph := AParagraph;
  FAnchor.Slot := CharItemIndex(AParagraph, AFromCol);
  FCaret.Paragraph := AParagraph;
  FCaret.Slot := ContentSlotAtColumn(AParagraph, ATillCol);
  FAnchor := Clamp(FAnchor);
  FCaret := Clamp(FCaret);
  FGoal := -1;
  FTypingValid := False;
  NotifyCaret;
end;

procedure TEditor.SelectWordAt(AParagraph, AColumn: Integer);
var
  Pts: TCodePoints;
  F, T: Integer;
begin
  if (AParagraph < 0) or (AParagraph >= FDoc.ParagraphCount) then
    Exit;
  Pts := ParagraphPoints(AParagraph);
  if Length(Pts) = 0 then
    Exit;
  { A click just after a word (before a space) means that word. }
  if (AColumn > 0) and (AColumn < Length(Pts)) and (ClassOfCodePoint(Pts[AColumn]) = ccSpace) and
    (ClassOfCodePoint(Pts[AColumn - 1]) = ccWord) then
    Dec(AColumn);
  WordBounds(Pts, AColumn, F, T);
  SelectTextRange(AParagraph, F, T);
end;

procedure TEditor.SetAlignment(AAlign: TParagraphAlign);
begin
  ApplyParagraphCode(TAlignmentElement.Create(AAlign), fpAlignment, True, False, False);
end;

procedure TEditor.SetCaret(AParagraph, ASlot: Integer; Extend: Boolean);
var
  C: TCaretPos;
begin
  C.Paragraph := AParagraph;
  C.Slot := ASlot;
  FCaret := Clamp(C);
  if not Extend then
    FAnchor := FCaret;
  FGoal := -1;
  FTypingValid := False;
  NotifyCaret;
end;

procedure TEditor.SetCaretAtTextColumn(AParagraph, AColumn: Integer; Extend: Boolean);
var
  Saved: TCaretMode;
  Para, Slot: Integer;
begin
  Para := AParagraph;
  if Para < 0 then Para := 0;
  if Para >= FDoc.ParagraphCount then Para := FDoc.ParagraphCount - 1;
  Saved := FMode;
  FMode := cmContent;
  try
    Slot := SnapToCluster(Para, SlotAtColumn(Para, AColumn));
  finally
    FMode := Saved;
  end;
  SetCaret(Para, Slot, Extend);
end;

procedure TEditor.SetCellLines(AOwn: Boolean; ALines: TCellSides);
var
  Map: TTableMap;
  R, C, EI, First: Integer;
  P: TParagraph;
  Q: TCaretPos;
begin
  Map := Default(TTableMap);
  if not (TableMapAt(FCaret.Paragraph, Map) and CaretCell(Map, R, C)) then
    raise EDocumentError.Create(rsErrTheCaretIsNotInA);
  First := Map.Rows[R].Cells[C].First;
  P := FDoc.Paragraphs[First];
  for EI := P.Count - 1 downto 0 do
    if P[EI].Kind = ikTableCell then
    begin
      ReplaceCode(First, EI, TTableCellElement.Create(AOwn, ALines,
        TTableCellElement(P[EI]).Span));
      Exit;
    end;
  { A cell begun by [ROW] alone: give it a [CELL] after its codes. }
  BeginAction(rsUndoCellLines, False);
  try
    Q.Paragraph := First;
    Q.Slot := LeadingTableSlot(First);
    InsertCodeAtInAction(Q, TTableCellElement.Create(AOwn, ALines));
    if FCaret.Paragraph = First then
      PutCaretInCell(First);
    EndAction;
  except
    AbortAction;
    raise;
  end;
end;

{ The [CELL] of the cell starting in paragraph AParagraph gets ASpan; a
  cell begun by [ROW] alone gets a [CELL] after its codes. }
procedure TEditor.SetCellSpanInAction(AParagraph, ASpan: Integer);
var
  P: TParagraph;
  EI: Integer;
  Q: TCaretPos;
  Old: TTableCellElement;
begin
  P := FDoc.Paragraphs[AParagraph];
  for EI := P.Count - 1 downto 0 do
    if P[EI].Kind = ikTableCell then
    begin
      Old := TTableCellElement(P[EI]);
      ReplaceCode(AParagraph, EI, TTableCellElement.Create(Old.OwnLines, Old.Lines, ASpan));
      Exit;
    end;
  if ASpan <= 1 then
    Exit;
  Q.Paragraph := AParagraph;
  Q.Slot := LeadingTableSlot(AParagraph);
  InsertCodeAtInAction(Q, TTableCellElement.Create(False, [], ASpan));
end;

procedure TEditor.SetColumns(const ADef: TColumnDef);
begin
  if not ColumnDefValid(ADef) then
    raise EDocumentError.CreateFmt(rsErrColumnsDef, [MaxColumns]);
  ApplyParagraphCode(TColumnsElement.Create(MakeColumnDef(ADef.Count, ADef.Gap, ADef.Balanced)),
    fpColumns, HasSelection, False, not HasSelection);
end;

procedure TEditor.SetDefaults(const ANew: TDocumentDefaults);
begin
  BeginAction(rsUndoDocumentDefaults, False);
  try
    Exec(TSetDefaultsCommand.Create(FDoc, ANew));
    EndAction;
  except
    AbortAction;
    raise;
  end;
end;

procedure TEditor.SetDirection(ADirection: TTextDirection);
begin
  ApplyFormat(TDirectionElement.Create(ADirection), tgBold, False);
end;

procedure TEditor.SetDocumentSettings(const ATitle: UnicodeString;
  ALegalFiling: Boolean; AFootnoteStyle, AEndnoteStyle: TPageNumStyle);
begin
  if (ATitle = FDoc.Title) and (ALegalFiling = FDoc.LegalFiling) and
    (AFootnoteStyle = FDoc.FootnoteStyle) and (AEndnoteStyle = FDoc.EndnoteStyle) then
    Exit;
  BeginAction(rsUndoDocumentSettings, False);
  try
    Exec(TSetDocumentSettingsCommand.Create(FDoc, ATitle, ALegalFiling,
      AFootnoteStyle, AEndnoteStyle));
    EndAction;
  except
    AbortAction;
    raise;
  end;
end;

procedure TEditor.SetFirstLineIndent(AFirst: Double; AFromHere: Boolean);
var
  S: TFormattingState;
  A: Integer;
  F, T: TCaretPos;
begin
  A := FCaret.Paragraph;
  if HasSelection then
  begin
    SelectionBounds(F, T);
    A := F.Paragraph;
  end;
  S := FDoc.GetFormattingAt(FDoc.SlotToPosition(A, FDoc.SlotCount(A)));
  if S.LeftIndent + AFirst < 0 then
    raise EDocumentError.Create(rsErrANegativeFirstLineIndentCannot);
  BeginGroup(rsUndoFirstLineIndent);
  try
    ApplyParagraphCode(TIndentElement.Create(S.LeftIndent, S.RightIndent, AFirst), fpIndents,
      not AFromHere, False, AFromHere);
    if AFromHere then
      PropagateFirstLine(A + 1, S.FirstLineIndent, AFirst);
  finally
    EndGroup;
  end;
end;

procedure TEditor.SetFontFamily(const AFamily: UnicodeString);
begin
  ApplyFormat(TFontFamilyElement.Create(AFamily), tgBold, False);
end;

procedure TEditor.SetFontSize(const ASize: TFontSize);
begin
  ApplyFormat(TFontSizeElement.Create(ASize), tgBold, False);
end;

procedure TEditor.SetIndents(ALeft, ARight, AFirst: Double);
begin
  if (ALeft < 0) or (ARight < 0) then
    raise EDocumentError.Create(rsErrIndentsCannotBeNegative);
  ApplyParagraphCode(TIndentElement.Create(ALeft, ARight, AFirst), fpIndents, True, False, False);
end;

procedure TEditor.SetLanguage(const ATag: UnicodeString);
begin
  ApplyFormat(TLanguageElement.Create(ATag), tgBold, False);
end;

function TEditor.SetListScheme(AScheme: TNumberScheme): Boolean;
var
  Styles: TListStyleArray;
  Levels: TIntegerDynArray;
  A, B, PI, EI: Integer;
  P: TParagraph;
  C: TListElement;
  Codes: array of TPoint;
begin
  Result := False;
  ListFormats(0, FDoc.ParagraphCount - 1, Styles, Levels);
  A := FCaret.Paragraph;
  if Styles[A] = lsNone then
    Exit;
  B := A;
  while (A > 0) and (Styles[A - 1] <> lsNone) do
    Dec(A);
  while (B < FDoc.ParagraphCount - 1) and (Styles[B + 1] <> lsNone) do
    Inc(B);
  Codes := nil;
  for PI := A to B do
  begin
    P := FDoc.Paragraphs[PI];
    for EI := 0 to P.Count - 1 do
      if (P[EI].Kind = ikList) and (TListElement(P[EI]).Style = lsNumber) then
      begin
        Result := True;
        if TListElement(P[EI]).Scheme <> AScheme then
        begin
          SetLength(Codes, Length(Codes) + 1);
          Codes[High(Codes)] := Point(PI, EI);
        end;
      end;
  end;
  if Length(Codes) = 0 then
    Exit;
  BeginGroup(rsUndoOutlineStyle);
  try
    for EI := 0 to High(Codes) do
    begin
      C := TListElement(FDoc.Paragraphs[Codes[EI].X][Codes[EI].Y]);
      ReplaceCode(Codes[EI].X, Codes[EI].Y,
        TListElement.Create(lsNumber, C.Level, C.Start, AScheme));
    end;
  finally
    EndGroup;
  end;
end;

procedure TEditor.SetListStart(AStart: Integer);
var
  PI, EI: Integer;
  P: TParagraph;
  Fmt: TFormattingState;
begin
  if AStart < 0 then
    AStart := 0;
  PI := FCaret.Paragraph;
  if HasSelection and (FAnchor.Paragraph < PI) then
    PI := FAnchor.Paragraph;
  Fmt := FDoc.GetFormattingAt(FDoc.SlotToPosition(PI, FDoc.SlotCount(PI)));
  P := FDoc.Paragraphs[PI];
  for EI := P.Count - 1 downto 0 do
    if P[EI].Kind = ikList then
    begin
      if (TListElement(P[EI]).Style = lsNumber) and (TListElement(P[EI]).Start = AStart) then
        Exit;
      ReplaceCode(PI, EI, TListElement.Create(lsNumber, Fmt.ListLevel, AStart, Fmt.ListScheme));
      Exit;
    end;
  if (AStart = 0) and (Fmt.ListStyle = lsNumber) then
    Exit;
  BeginAction(rsUndoListNumbering, False);
  try
    Exec(TInsertCodeCommand.Create(FDoc, FDoc.SlotToPosition(PI, 0),
      TListElement.Create(lsNumber, Fmt.ListLevel, AStart, Fmt.ListScheme)));
    AdjustForInsert(PI, 0);
    { The paragraphs after keep the style they had. }
    if (Fmt.ListStyle <> lsNumber) and (PI + 1 < FDoc.ParagraphCount) then
    begin
      P := FDoc.Paragraphs[PI + 1];
      EI := 0;
      while (EI < P.Count) and (P[EI].Kind <> ikList) do
        Inc(EI);
      if EI >= P.Count then
      begin
        Exec(TInsertCodeCommand.Create(FDoc, FDoc.SlotToPosition(PI + 1, 0),
          TListElement.Create(Fmt.ListStyle, Fmt.ListLevel)));
        AdjustForInsert(PI + 1, 0);
      end;
    end;
    FGoal := -1;
    EndAction;
  except
    AbortAction;
    raise;
  end;
end;

procedure TEditor.SetMode(AValue: TCaretMode);
begin
  if FMode = AValue then
    Exit;
  FMode := AValue;
  FGoal := -1;
end;

procedure TEditor.SetNoteSeparator(const ANew: TNoteSeparator);
begin
  if NoteSeparatorEqual(ANew, FDoc.NoteSeparator) then
    Exit;
  BeginAction(rsUndoNoteSeparator, False);
  try
    Exec(TSetNoteSeparatorCommand.Create(FDoc, ANew));
    EndAction;
  except
    AbortAction;
    raise;
  end;
end;

procedure TEditor.SetPageSetup(const ASetup: TPageSetup; AWholeDocument: Boolean);
begin
  if not PageSetupValid(ASetup) then
    raise EDocumentError.Create(rsErrTheMarginsLeaveNoRoomFor);
  ApplyParagraphCode(TPageSetupElement.Create(ASetup), fpPageSetup, False,
    AWholeDocument, not AWholeDocument);
end;

procedure TEditor.SetSpacing(ABefore, AAfter, ALine: Double);
begin
  if (ABefore < 0) or (AAfter < 0) or (ALine <= 0) then
    raise EDocumentError.Create(rsErrInvalidParagraphSpacing);
  ApplyParagraphCode(TSpacingElement.Create(ABefore, AAfter, ALine), fpSpacing, True, False, False);
end;

procedure TEditor.SetLineHeight(AHeight: Double);
begin
  if AHeight < 0 then
    raise EDocumentError.Create(rsErrInvalidLineHeight);
  ApplyParagraphCode(TLineHeightElement.Create(AHeight), fpLineHeight, True, False, False);
end;

procedure TEditor.SetTableDef(const ADef: TTableDef);
var
  Map: TTableMap;
begin
  if not TableMapAt(FCaret.Paragraph, Map) then
    raise EDocumentError.Create(rsErrTheCaretIsNotInA);
  if not TableDefValid(ADef) or (Length(ADef.Widths) <> Length(Map.Def.Widths)) then
    raise EDocumentError.CreateFmt(rsErrTableWidths, [Length(Map.Def.Widths)]);
  ReplaceCode(Map.DefPara, Map.DefElement, TTableDefElement.Create(ADef));
end;

procedure TEditor.SetTabSet(const ATabs: TTabSet);
begin
  ApplyParagraphCode(TTabSetElement.Create(ATabs), fpTabStops, True, False, False);
end;

{ In the normal view, text typed at the start of a cell goes after the
  cell's codes, not in front of them. }
procedure TEditor.SkipTableCodes;
var
  T: Integer;
begin
  if FMode <> cmContent then
    Exit;
  T := LeadingTableSlot(FCaret.Paragraph);
  if FCaret.Slot < T then
  begin
    FCaret.Slot := T;
    FAnchor := FCaret;
  end;
end;

function TEditor.SlotAtColumn(AParagraph, AColumn: Integer): Integer;
var
  Items: TBooleanDynArray;
  I, Chars: Integer;
begin
  if FMode = cmCodes then
  begin
    Result := AColumn;
    if Result > ItemCount(AParagraph) then
      Result := ItemCount(AParagraph);
    Exit;
  end;
  Items := FDoc.ItemIsCode(AParagraph);
  if AColumn <= 0 then
    Exit(LeadingTableSlot(AParagraph));   { a cell's text starts after its codes }
  Chars := 0;
  for I := 0 to High(Items) do
    if not Items[I] then
    begin
      Inc(Chars);
      if Chars = AColumn then
        Exit(I + 1);
    end;
  Result := Length(Items);
  { Fewer characters than the goal column: stop after the last character. }
  for I := High(Items) downto 0 do
    if not Items[I] then
      Exit(I + 1)
    else
      Result := 0;
end;

function TEditor.SnapToCluster(AParagraph, ASlot: Integer): Integer;
var
  Pts: TCodePoints;
begin
  Result := ASlot;
  Pts := ItemPoints(AParagraph);
  while (Result > 0) and (Result < Length(Pts)) and not IsGraphemeBoundary(Pts, Result) do
    Dec(Result);
end;

procedure TEditor.SplitCell;
var
  Map: TTableMap;
  R, C, K, At, Span: Integer;
begin
  Map := Default(TTableMap);
  if not (TableMapAt(FCaret.Paragraph, Map) and CaretCell(Map, R, C)) then
    raise EDocumentError.Create(rsErrTheCaretIsNotInA);
  Span := Map.Rows[R].Cells[C].Span;
  if Span <= 1 then
    raise EDocumentError.Create(rsErrThisCellIsNotJoined);
  BeginAction(rsUndoSplitCell, False);
  try
    At := Map.Rows[R].Cells[C].Last + 1;
    for K := 2 to Span do
      At := InsertPlainCellInAction(At) + 1;
    SetCellSpanInAction(Map.Rows[R].Cells[C].First, 1);
    FAnchor := FCaret;
    EndAction;
  except
    AbortAction;
    raise;
  end;
end;

function TEditor.TableMapAt(AParagraph: Integer; out AMap: TTableMap): Boolean;
var
  St: TFormattingState;
  PI, EI, Col, N, R, C, Start, Span: Integer;
  P: TParagraph;
  HasCode, RowStarted, Ended: Boolean;
begin
  AMap := Default(TTableMap);
  Span := 1;
  Result := False;
  if (AParagraph < 0) or (AParagraph >= FDoc.ParagraphCount) then
    Exit;
  St := FDoc.GetFormattingAt(FDoc.SlotToPosition(AParagraph, FDoc.SlotCount(AParagraph)));
  if not InTable(St.Table) then
    Exit;
  { The [TBL DEF] in force: the last one at or before the paragraph. }
  AMap.DefPara := -1;
  PI := AParagraph;
  while (PI >= 0) and (AMap.DefPara < 0) do
  begin
    P := FDoc.Paragraphs[PI];
    for EI := P.Count - 1 downto 0 do
      if P[EI].Kind = ikTableDef then
      begin
        AMap.DefPara := PI;
        AMap.DefElement := EI;
        AMap.Def := CopyTableDef(TTableDefElement(P[EI]).Def);
        Break;
      end;
    Dec(PI);
  end;
  if AMap.DefPara < 0 then
    Exit;
  N := Length(AMap.Def.Widths);
  Col := -1;
  AMap.EndPara := FDoc.ParagraphCount;
  for PI := AMap.DefPara to FDoc.ParagraphCount - 1 do
  begin
    P := FDoc.Paragraphs[PI];
    HasCode := False;
    RowStarted := False;
    Ended := False;
    if PI = AMap.DefPara then
      Start := AMap.DefElement
    else
      Start := 0;
    for EI := Start to P.Count - 1 do
      case P[EI].Kind of
        ikTableDef:
          if (PI = AMap.DefPara) and (EI = AMap.DefElement) then
          begin
            RowStarted := True;
            Col := -1;
            Span := 1;
            HasCode := True;
          end
          else
          begin
            Ended := True;
            Break;
          end;
        ikTableRow:
          begin
            RowStarted := True;
            Col := -1;
            Span := 1;
            HasCode := True;
          end;
        ikTableCell:
          begin
            { As ApplyElement counts: after the columns the cell before takes. }
            if Col < 0 then
              Col := 0
            else
              Col := Col + Span;
            if Col >= N then
            begin
              Col := 0;
              RowStarted := True;
            end;
            Span := Min(TTableCellElement(P[EI]).Span, N - Col);
            HasCode := True;
          end;
        ikTableOff:
          begin
            Ended := True;
            Break;
          end;
      else
        ;
      end;
    if Ended and (PI > AMap.DefPara) then
    begin
      AMap.EndPara := PI;
      Break;
    end;
    R := Length(AMap.Rows);
    if HasCode or (R = 0) then
    begin
      if RowStarted or (R = 0) then
      begin
        SetLength(AMap.Rows, R + 1);
        Inc(R);
      end;
      C := Length(AMap.Rows[R - 1].Cells);
      SetLength(AMap.Rows[R - 1].Cells, C + 1);
      AMap.Rows[R - 1].Cells[C].Col := Max(Col, 0);
      if Col < 0 then
        AMap.Rows[R - 1].Cells[C].Span := 1
      else
        AMap.Rows[R - 1].Cells[C].Span := Span;
      AMap.Rows[R - 1].Cells[C].First := PI;
      AMap.Rows[R - 1].Cells[C].Last := PI;
    end
    else
    begin
      C := High(AMap.Rows[R - 1].Cells);
      AMap.Rows[R - 1].Cells[C].Last := PI;
    end;
    if Ended then
    begin
      AMap.EndPara := PI + 1;
      Break;
    end;
  end;
  Result := (Length(AMap.Rows) > 0) and (AParagraph < AMap.EndPara);
end;

function TEditor.TextColumnOf(const C: TCaretPos): Integer;
var
  Saved: TCaretMode;
begin
  Saved := FMode;
  FMode := cmContent;
  try
    Result := ColumnOf(Clamp(C));
  finally
    FMode := Saved;
  end;
end;

procedure TEditor.ToggleBlockProtect;
var
  S: TFormattingState;
  A, B: TCaretPos;
begin
  { Without a selection, the paragraph the caret is in is protected (a block
    protect is about a stretch of text, never about what is typed next). }
  if not HasSelection then
  begin
    A := FCaret;
    SetCaret(A.Paragraph, 0, False);
    SetCaret(A.Paragraph, ItemCount(A.Paragraph), True);
  end;
  SelectionBounds(A, B);
  S := FDoc.GetFormattingAt(PosOf(A));
  ApplyFormat(TToggleElement.Create(tgBlockProtect, not S.BlockProtect), tgBlockProtect, True);
end;

procedure TEditor.ToggleBold;
var
  S: TFormattingState;
begin
  S := FormattingAtCaret;
  ApplyFormat(TToggleElement.Create(tgBold, not S.Bold), tgBold, True);
end;

procedure TEditor.ToggleItalic;
var
  S: TFormattingState;
begin
  S := FormattingAtCaret;
  ApplyFormat(TToggleElement.Create(tgItalic, not S.Italic), tgItalic, True);
end;

procedure TEditor.ToggleList(AStyle: TListStyle);
var
  A, B, I: Integer;
  Styles: TListStyleArray;
  Levels: TIntegerDynArray;
  All: Boolean;
begin
  if AStyle = lsNone then
    Exit;
  ParagraphRange(A, B);
  ListFormats(A, B, Styles, Levels);
  All := True;
  for I := 0 to High(Styles) do
    if Styles[I] <> AStyle then
      All := False;
  for I := 0 to High(Styles) do
    if All then
      Styles[I] := lsNone
    else
      Styles[I] := AStyle;
  case AStyle of
    lsBullet: SetListRange(A, B, Styles, Levels, rsUndoBulletedList);
    lsBody: SetListRange(A, B, Styles, Levels, rsUndoBodyText);
  else
    SetListRange(A, B, Styles, Levels, rsUndoNumberedList);
  end;
end;

procedure TEditor.ToggleSuperscript;
var
  S: TFormattingState;
begin
  S := FormattingAtCaret;
  ApplyFormat(TToggleElement.Create(tgSuperscript, not S.Superscript), tgSuperscript, True);
end;

procedure TEditor.ToggleUnderline;
var
  S: TFormattingState;
begin
  S := FormattingAtCaret;
  ApplyFormat(TToggleElement.Create(tgUnderline, not S.Underline), tgUnderline, True);
end;

procedure TEditor.TypeKey(const AText: UnicodeString);
var
  A, B, Q: TCaretPos;
  Col: Integer;
  Pts: TCodePoints;
  Before: Cardinal;
  Curly: WideChar;
begin
  if not FSmartQuotes or (Length(AText) <> 1) or
    ((AText[1] <> '"') and (AText[1] <> '''')) then
  begin
    TypeText(AText);
    Exit;
  end;
  { The character before where the quote goes: before the selection, which
    the quote replaces. }
  if HasSelection then
    SelectionBounds(A, B)
  else
    A := FCaret;
  Col := TextColumnOf(A);
  Pts := ParagraphPoints(A.Paragraph);
  if (Col > 0) and (Col <= Length(Pts)) then
    Before := Pts[Col - 1]
  else
    Before := 0;
  Curly := SmartQuote(AText[1], Before,
    QuoteStyleFor(FDoc.GetFormattingAt(PosOf(A)).Language));
  TypeText(AText);
  if Curly = AText[1] then
    Exit;
  Q := FCaret;
  Dec(Q.Slot);
  BeginAction(rsUndoSmartQuote, False);
  try
    DeleteRangeCmd(Q, FCaret);
    Exec(TInsertTextCommand.Create(FDoc, PosOf(Q), UnicodeString(Curly)));
    FCaret := Q;
    Inc(FCaret.Slot);
    FAnchor := FCaret;
    FGoal := -1;
    EndAction;
  except
    AbortAction;
    raise;
  end;
end;

procedure TEditor.Undo;
var
  T: TTransaction;
begin
  if FReadOnly then
    Exit;
  FTypingValid := False;
  T := FUndo.Undo;
  if T = nil then
    Exit;
  FCaret := Clamp(T.CaretBefore);
  FAnchor := Clamp(T.AnchorBefore);
  FGoal := -1;
  NotifyDocument;
  NotifyCaret;
end;

function TEditor.UndoDepth: Integer;
begin
  Result := FUndo.UndoCount;
end;

function TEditor.UndoName: string;
begin
  Result := FUndo.UndoName;
end;

procedure TEditor.UpdateStyleFromParagraph(const AStyle: IParagraphStyle);
var
  Codes: TInlineElementArray;
  I: Integer;
begin
  Codes := ParagraphStyleCodes(FCaret.Paragraph);
  try
    BeginAction(rsUndoUpdateStyle, False);
    try
      Exec(TSetStyleCommand.Create(FDoc, AStyle, AStyle.Name, Codes));
      PutStyleOnParagraphInAction(AStyle);
      EndAction;
    except
      AbortAction;
      raise;
    end;
  finally
    for I := 0 to High(Codes) do
      Codes[I].Free;
  end;
end;

procedure TEditor.Vertical(ADelta: Integer; Extend: Boolean);
var
  Goal, T: Integer;
begin
  Goal := FGoal;
  if Goal < 0 then
    Goal := ColumnOf(FCaret);
  T := FCaret.Paragraph + ADelta;
  if T < 0 then
    SetCaret(0, 0, Extend)
  else if T >= FDoc.ParagraphCount then
    SetCaret(FDoc.ParagraphCount - 1, ItemCount(FDoc.ParagraphCount - 1), Extend)
  else if FMode = cmCodes then
    SetCaret(T, SlotAtColumn(T, Goal), Extend)
  else
    SetCaret(T, SnapToCluster(T, SlotAtColumn(T, Goal)), Extend);
  FGoal := Goal;   { SetCaret resets it; keep the goal for the next step }
end;

destructor TEditor.Destroy;
begin
  FCurrent.Free;
  FClip.Free;
  FUndo.Free;
  inherited Destroy;
end;

{ ---- editing ---- }

function SanitizeLine(const S: UnicodeString): UnicodeString;
var
  I: Integer;
  SB: TUnicodeStringBuilder;
begin
  if IsStorableText(S) then
    Exit(S);
  SB := TUnicodeStringBuilder.Create;
  try
    for I := 1 to Length(S) do
      if (Ord(S[I]) >= $20) or (S[I] = #9) then
        SB.Append(S[I]);
    Result := SB.ToString;
  finally
    SB.Free;
  end;
  { Drop unpaired surrogates and non-characters that survived. }
  if not IsStorableText(Result) then
  begin
    SB := TUnicodeStringBuilder.Create;
    try
      I := 1;
      while I <= Length(Result) do
      begin
        if IsHighSurrogate(Result[I]) and (I < Length(Result)) and
          IsLowSurrogate(Result[I + 1]) then
        begin
          SB.Append(Result[I]);
          SB.Append(Result[I + 1]);
          Inc(I, 2);
        end
        else
        begin
          if not (IsHighSurrogate(Result[I]) or IsLowSurrogate(Result[I])) and
            (Ord(Result[I]) <> $FFFE) and (Ord(Result[I]) <> $FFFF) then
            SB.Append(Result[I]);
          Inc(I);
        end;
      end;
      Result := SB.ToString;
    finally
      SB.Free;
    end;
  end;
end;

procedure TEditor.TypeText(const AText: UnicodeString);
var
  Lines: array of UnicodeString;
  Cur: UnicodeString;
  I, N: Integer;
  Typing: Boolean;
begin
  if AText = '' then
    Exit;
  { Split on CRLF, LF or CR. }
  Lines := nil;
  SetLength(Lines, 0);
  Cur := '';
  I := 1;
  N := Length(AText);
  while I <= N do
  begin
    if (AText[I] = #13) or (AText[I] = #10) then
    begin
      if (AText[I] = #13) and (I < N) and (AText[I + 1] = #10) then
        Inc(I);
      SetLength(Lines, Length(Lines) + 1);
      Lines[High(Lines)] := Cur;
      Cur := '';
    end
    else
      Cur := Cur + AText[I];
    Inc(I);
  end;
  SetLength(Lines, Length(Lines) + 1);
  Lines[High(Lines)] := Cur;

  Typing := (Length(Lines) = 1);
  BeginAction(rsUndoTyping, Typing);
  try
    DeleteSelectionInAction;
    SkipTableCodes;
    for I := 0 to High(Lines) do
    begin
      if I > 0 then
      begin
        Exec(TSplitParagraphCommand.Create(FDoc, PosOf(FCaret)));
        FCaret.Paragraph := FCaret.Paragraph + 1;
        FCaret.Slot := 0;
      end;
      Cur := SanitizeLine(Lines[I]);
      if Cur <> '' then
      begin
        Exec(TInsertTextCommand.Create(FDoc, PosOf(FCaret), Cur));
        Inc(FCaret.Slot, CodePointLength(Cur));
      end;
    end;
    FAnchor := FCaret;
    FGoal := -1;
    EndAction;
  except
    AbortAction;
    raise;
  end;
end;

{ Backspace over the character at item AItem: a letter's marks come off one
  at a time (the last first), so a misplaced nikud or accent can be fixed
  alone; any other cluster (an emoji sequence, a flag, jamo) goes whole.
  Returns the first item to delete. }
function ClusterToDelete(const APts: TCodePoints; AItem: Integer): Integer;
var
  J: Integer;
  MarksOnly: Boolean;
begin
  J := PreviousGraphemeBoundary(APts, AItem + 1);
  MarksOnly := True;
  Result := J + 1;
  while MarksOnly and (Result <= AItem) do
  begin
    MarksOnly := IsCombiningMark(APts[Result]);
    Inc(Result);
  end;
  if MarksOnly and (J < AItem) then
    Result := AItem
  else
    Result := J;
end;

{ The caret after items [A, B) of its paragraph are removed. }
function SlotAfterRemoval(ASlot, A, B: Integer): Integer;
begin
  if ASlot >= B then
    Result := ASlot - (B - A)
  else if ASlot > A then
    Result := A
  else
    Result := ASlot;
end;

{ A footnote or page number code and its object character go together:
  widens the item range [A, B) of a paragraph to take both. }
procedure WidenForPairs(ADoc: TDocument; AParagraph: Integer; var A, B: Integer);
var
  P: TParagraph;
  Kinds: array of TInlineKind;
  Chars: array of Cardinal;
  EI, N, K: Integer;
  CP: TCodePoints;

  function PairCode(AItem: Integer): Boolean;
  begin
    Result := (AItem >= 0) and (AItem < N) and (Kinds[AItem] in [ikFootnote, ikPageNumber]);
  end;

  function ObjChar(AItem: Integer): Boolean;
  begin
    Result := (AItem >= 0) and (AItem < N) and (Kinds[AItem] = ikText) and
      (Chars[AItem] = ObjectCharacter);
  end;

begin
  P := ADoc.Paragraphs[AParagraph];
  N := 0;
  Kinds := nil;
  Chars := nil;
  for EI := 0 to P.Count - 1 do
    if P[EI].Kind = ikText then
    begin
      CP := ToCodePoints(TTextElement(P[EI]).Text);
      SetLength(Kinds, N + Length(CP));
      SetLength(Chars, N + Length(CP));
      for K := 0 to High(CP) do
      begin
        Kinds[N + K] := ikText;
        Chars[N + K] := CP[K];
      end;
      Inc(N, Length(CP));
    end
    else
    begin
      SetLength(Kinds, N + 1);
      SetLength(Chars, N + 1);
      Kinds[N] := P[EI].Kind;
      Chars[N] := 0;
      Inc(N);
    end;
  if (B = A + 1) then
  begin
    if PairCode(A) and ObjChar(A + 1) then
      B := A + 2
    else if ObjChar(A) and PairCode(A - 1) then
      A := A - 1;
  end;
end;

procedure TEditor.DeleteBackward;
var
  Items: TBooleanDynArray;
  I, PrevCount: Integer;
  A, B: TCaretPos;
  Fmt: TFormattingState;
begin
  if HasSelection then
  begin
    DeleteSelection;
    Exit;
  end;
  { Backspace at the start of a list item takes its bullet or number away
    first; the next one joins it to the paragraph before. }
  if (FMode = cmContent) and (TextColumnOf(FCaret) = 0) then
  begin
    Fmt := ParagraphFormatAtCaret;
    if Fmt.ListStyle in [lsBullet, lsNumber] then
    begin
      ToggleList(Fmt.ListStyle);
      Exit;
    end;
  end;
  BeginAction(rsUndoDelete, False);
  try
    I := -1;
    if FMode = cmCodes then
    begin
      if FCaret.Slot > 0 then
        I := FCaret.Slot - 1;
    end
    else
    begin
      Items := FDoc.ItemIsCode(FCaret.Paragraph);
      I := FCaret.Slot - 1;
      while (I >= 0) and Items[I] do
        Dec(I);
    end;
    if I >= 0 then
    begin
      A.Paragraph := FCaret.Paragraph;
      A.Slot := I;
      B.Paragraph := FCaret.Paragraph;
      B.Slot := I + 1;
      if FMode = cmContent then
        A.Slot := ClusterToDelete(ItemPoints(FCaret.Paragraph), I);
      WidenForPairs(FDoc, FCaret.Paragraph, A.Slot, B.Slot);
      DeleteRangeCmd(A, B);
      FCaret.Slot := SlotAfterRemoval(FCaret.Slot, A.Slot, B.Slot);
    end
    else if (FCaret.Paragraph > 0) and not HasTableCode(FDoc.Paragraphs[FCaret.Paragraph]) then
    begin
      { (A paragraph that begins a table cell, or the text after a table, is
        never joined to the one before: the codes would move.) }
      PrevCount := ItemCount(FCaret.Paragraph - 1);
      MergeKeepingFormat(FCaret.Paragraph - 1);
      Dec(FCaret.Paragraph);
      FCaret.Slot := PrevCount;
    end;
    FAnchor := FCaret;
    FGoal := -1;
    EndAction;
  except
    AbortAction;
    raise;
  end;
end;

procedure TEditor.DeleteForward;
var
  Items: TBooleanDynArray;
  I: Integer;
  A, B: TCaretPos;
begin
  if HasSelection then
  begin
    DeleteSelection;
    Exit;
  end;
  BeginAction(rsUndoDelete, False);
  try
    I := -1;
    if FMode = cmCodes then
    begin
      if FCaret.Slot < ItemCount(FCaret.Paragraph) then
        I := FCaret.Slot;
    end
    else
    begin
      Items := FDoc.ItemIsCode(FCaret.Paragraph);
      I := FCaret.Slot;
      while (I < Length(Items)) and Items[I] do
        Inc(I);
      if I >= Length(Items) then
        I := -1;
    end;
    if I >= 0 then
    begin
      A.Paragraph := FCaret.Paragraph;
      A.Slot := I;
      B.Paragraph := FCaret.Paragraph;
      B.Slot := I + 1;
      if FMode = cmContent then
        B.Slot := NextGraphemeBoundary(ItemPoints(FCaret.Paragraph), I);   { the whole cluster }
      WidenForPairs(FDoc, FCaret.Paragraph, A.Slot, B.Slot);
      DeleteRangeCmd(A, B);
      FCaret.Slot := SlotAfterRemoval(FCaret.Slot, A.Slot, B.Slot);
    end
    else if (FCaret.Paragraph < FDoc.ParagraphCount - 1) and
      not HasTableCode(FDoc.Paragraphs[FCaret.Paragraph + 1]) then
      MergeKeepingFormat(FCaret.Paragraph);
    FAnchor := FCaret;
    FGoal := -1;
    EndAction;
  except
    AbortAction;
    raise;
  end;
end;

function EndsWithPageBreak(P: TParagraph): Boolean;
begin
  Result := (P.Count > 0) and (P[P.Count - 1].Kind = ikPageBreak);
end;

function TEditor.FillLabel(ACopies: Integer): Boolean;
var
  F, L, Skip, EndSlot, K, Last: Integer;
  Frag: TDocumentFragment;
  C: TCaretPos;
begin
  Result := False;
  if ACopies < 1 then
    Exit;
  LabelAtCaret(F, L);
  Skip := 0;
  while (Skip < FDoc.Paragraphs[F].Count) and (FDoc.Paragraphs[F][Skip].Kind = ikPageSetup) do
    Inc(Skip);
  EndSlot := FDoc.SlotCount(L);
  if EndsWithPageBreak(FDoc.Paragraphs[L]) then
    Dec(EndSlot);
  if (F = L) and (Skip >= EndSlot) then
    Exit;                                  { nothing to copy }
  Frag := FDoc.ExtractFragment(FDoc.SlotToPosition(F, Skip), FDoc.SlotToPosition(L, EndSlot));
  try
    BeginAction(rsUndoFillLabels, False);
    try
      C.Paragraph := L;
      C.Slot := EndSlot;
      for K := 1 to ACopies do
      begin
        InsertCodeAtInAction(C, TPageBreakElement.Create);
        Inc(C.Slot);
        Exec(TSplitParagraphCommand.Create(FDoc, PosOf(C)));
        Inc(C.Paragraph);
        C.Slot := 0;
        Exec(TInsertFragmentCommand.Create(FDoc, PosOf(C), CloneFragment(Frag)));
        Last := Frag.ParagraphCount - 1;
        if Last = 0 then
          Inc(C.Slot, FragmentItems(Frag, 0))
        else
        begin
          Inc(C.Paragraph, Last);
          C.Slot := FragmentItems(Frag, Last);
        end;
      end;
      { The caret at the start of the label copied. }
      FCaret.Paragraph := F;
      FCaret.Slot := Skip;
      FAnchor := FCaret;
      FGoal := -1;
      EndAction;
    except
      AbortAction;
      raise;
    end;
  finally
    Frag.Free;
  end;
  Result := True;
end;

procedure TEditor.LabelAtCaret(out AFirst, ALast: Integer);
begin
  AFirst := FCaret.Paragraph;
  while (AFirst > 0) and not EndsWithPageBreak(FDoc.Paragraphs[AFirst - 1]) do
    Dec(AFirst);
  ALast := FCaret.Paragraph;
  while (ALast < FDoc.ParagraphCount - 1) and not EndsWithPageBreak(FDoc.Paragraphs[ALast]) do
    Inc(ALast);
end;

function ElementSlotOf(P: TParagraph; AElement: Integer): Integer;
var
  I: Integer;
begin
  Result := 0;
  for I := 0 to AElement - 1 do
    if P[I].Kind = ikText then
      Inc(Result, CodePointLength(TTextElement(P[I]).Text))
    else
      Inc(Result);
end;

{ ---- paragraph formatting ---- }

function KindOfProperty(AProp: TFormattingProperty): TInlineKind;
begin
  case AProp of
    fpAlignment: Result := ikAlignment;
    fpIndents: Result := ikIndent;
    fpSpacing: Result := ikSpacing;
    fpLineHeight: Result := ikLineHeight;
    fpTabStops: Result := ikTabSet;
    fpList: Result := ikList;
    fpColumns: Result := ikColumns;
  else
    Result := ikPageSetup;
  end;
end;

{ Where a new paragraph code goes: after a [STYLE] code at the start, so that
  it is not overridden by the style. }
function ParagraphCodeSlot(P: TParagraph): Integer;
begin
  Result := 0;
  while (Result < P.Count) and (P[Result].Kind = ikStyle) do
    Inc(Result);
end;

function RestoringParagraphCode(AProp: TFormattingProperty;
  const AState: TFormattingState): TInlineElement;
begin
  case AProp of
    fpAlignment: Result := TAlignmentElement.Create(AState.Alignment);
    fpIndents: Result := TIndentElement.Create(AState.LeftIndent, AState.RightIndent,
      AState.FirstLineIndent);
    fpSpacing: Result := TSpacingElement.Create(AState.SpaceBefore, AState.SpaceAfter,
      AState.LineSpacing);
    fpLineHeight: Result := TLineHeightElement.Create(AState.LineHeight);
    fpTabStops: Result := TTabSetElement.Create(AState.TabStops);
    fpList: Result := TListElement.Create(AState.ListStyle, AState.ListLevel, 0,
      AState.ListScheme);
    fpColumns: Result := TColumnsElement.Create(AState.Columns);
  else
    Result := TPageSetupElement.Create(AState.PageSetup);
  end;
end;

procedure TEditor.ApplyParagraphCode(ANew: TInlineElement; AProp: TFormattingProperty;
  ARestoreAfter, AWholeDocument, AFirstOnly: Boolean);
var
  A, B, PI, EI: Integer;
  Kind: TInlineKind;
  OrigEnd, Trial: TFormattingState;
  P: TParagraph;
  F, T: TCaretPos;
  HasOwn: Boolean;
  Slot: Integer;
begin
  Kind := KindOfProperty(AProp);
  if HasSelection then
  begin
    SelectionBounds(F, T);
    A := F.Paragraph;
    B := T.Paragraph;
    { A selection that ends at the very start of a paragraph does not
      include that paragraph. }
    if (B > A) and (T.Slot = 0) then
      Dec(B);
  end
  else
  begin
    A := FCaret.Paragraph;
    B := A;
  end;
  if AFirstOnly then
    B := A;
  if AWholeDocument then
  begin
    A := 0;
    B := FDoc.ParagraphCount - 1;
  end;
  OrigEnd := FDoc.GetFormattingAt(FDoc.SlotToPosition(B, FDoc.SlotCount(B)));
  EndParagraph(OrigEnd);
  BeginAction(rsUndoParagraphFormat, False);
  try
    { Replace the codes of this kind in the paragraphs concerned. }
    for PI := B downto A do
    begin
      P := FDoc.Paragraphs[PI];
      for EI := P.Count - 1 downto 0 do
        if P[EI].Kind = Kind then
        begin
          AdjustForRemove(PI, ElementSlotOf(P, EI));
          Exec(TRemoveElementCommand.Create(FDoc, PI, EI));
        end;
    end;
    Trial := OrigEnd;
    Slot := ParagraphCodeSlot(FDoc.Paragraphs[A]);
    Exec(TInsertCodeCommand.Create(FDoc, FDoc.SlotToPosition(A, Slot), ANew));
    AdjustForInsert(A, Slot);
    { Put back the old value for the paragraphs after the last one concerned. }
    if ARestoreAfter and (B + 1 < FDoc.ParagraphCount) and ApplyElement(Trial, ANew) then
    begin
      HasOwn := False;
      P := FDoc.Paragraphs[B + 1];
      for EI := 0 to P.Count - 1 do
        if P[EI].Kind = Kind then
          HasOwn := True;
      if not HasOwn then
      begin
        Exec(TInsertCodeCommand.Create(FDoc, FDoc.SlotToPosition(B + 1, 0),
          RestoringParagraphCode(AProp, OrigEnd)));
        AdjustForInsert(B + 1, 0);
      end;
    end;
    FGoal := -1;
    EndAction;
  except
    AbortAction;
    raise;
  end;
end;

{ Merges paragraph AIndex + 1 into AIndex the way word processors do: the
  merged paragraph keeps the first one's formatting.  The second paragraph's
  own paragraph codes are removed, and the paragraphs after it get codes that
  keep the formatting they had.  Must run inside an action. }
procedure TEditor.MergeKeepingFormat(AIndex: Integer);
const
  Props: array[0..6] of TFormattingProperty = (fpAlignment, fpIndents, fpSpacing,
    fpLineHeight, fpTabStops, fpPageSetup, fpList);
var
  P2, Next: TParagraph;
  EndP2, EndMerged, Trial: TFormattingState;
  I, EI: Integer;
  Own: array[0..6] of Boolean;
  Kind: TInlineKind;
  Code: TInlineElement;
  HasOwn: Boolean;
begin
  P2 := FDoc.Paragraphs[AIndex + 1];
  EndP2 := FDoc.GetFormattingAt(FDoc.SlotToPosition(AIndex + 1, FDoc.SlotCount(AIndex + 1)));
  EndParagraph(EndP2);
  { The merged paragraph keeps the first one's style. }
  for EI := P2.Count - 1 downto 0 do
    if P2[EI].Kind = ikStyle then
      Exec(TRemoveElementCommand.Create(FDoc, AIndex + 1, EI));
  for I := 0 to High(Props) do
  begin
    Kind := KindOfProperty(Props[I]);
    Own[I] := False;
    for EI := P2.Count - 1 downto 0 do
      if P2[EI].Kind = Kind then
      begin
        Own[I] := True;
        Exec(TRemoveElementCommand.Create(FDoc, AIndex + 1, EI));
      end;
  end;
  Exec(TMergeParagraphsCommand.Create(FDoc, AIndex));
  if AIndex + 1 >= FDoc.ParagraphCount then
    Exit;
  Next := FDoc.Paragraphs[AIndex + 1];
  EndMerged := FDoc.GetFormattingAt(FDoc.SlotToPosition(AIndex, FDoc.SlotCount(AIndex)));
  for I := 0 to High(Props) do
    if Own[I] then
    begin
      Kind := KindOfProperty(Props[I]);
      HasOwn := False;
      for EI := 0 to Next.Count - 1 do
        if Next[EI].Kind = Kind then
          HasOwn := True;
      if HasOwn then
        Continue;
      Code := RestoringParagraphCode(Props[I], EndP2);
      Trial := EndMerged;
      if ApplyElement(Trial, Code) then
      begin
        Exec(TInsertCodeCommand.Create(FDoc, FDoc.SlotToPosition(AIndex + 1, 0), Code));
        AdjustForInsert(AIndex + 1, 0);
      end
      else
        Code.Free;
    end;
end;

{ ---- lists ---- }


procedure TEditor.SetParagraphStyle(const AStyle: IParagraphStyle);
var
  A, B, PI, EI: Integer;
  P: TParagraph;
begin
  ParagraphRange(A, B);
  BeginAction(rsUndoParagraphStyle, False);
  try
    for PI := B downto A do
    begin
      P := FDoc.Paragraphs[PI];
      for EI := P.Count - 1 downto 0 do
        if P[EI].Kind = ikStyle then
        begin
          AdjustForRemove(PI, ElementSlotOf(P, EI));
          Exec(TRemoveElementCommand.Create(FDoc, PI, EI));
        end;
      if AStyle <> nil then
      begin
        Exec(TInsertCodeCommand.Create(FDoc, FDoc.SlotToPosition(PI, 0),
          TStyleElement.Create(AStyle)));
        AdjustForInsert(PI, 0);
      end;
    end;
    FGoal := -1;
    EndAction;
  except
    AbortAction;
    raise;
  end;
end;

{ ---- editing paragraph styles ---- }

{ True for a code at the start of P (before its first text) that a style
  can hold; the [STYLE] code itself is not one. }
function IsLeadingStyleCode(P: TParagraph; AElement: Integer): Boolean;
var
  I: Integer;
begin
  for I := 0 to AElement do
    if not P[I].IsCode then
      Exit(False);
  Result := (P[AElement].Kind <> ikStyle) and IsStyleCode(P[AElement]);
end;

{ Codes that set the same property replace each other in a style. }
function StyleCodeKey(E: TInlineElement): Integer;
begin
  Result := Ord(E.Kind) * 16;
  if E.Kind = ikToggle then
    Inc(Result, Ord(TToggleElement(E).Toggle));
end;

{ The property a code a style can hold sets. }
function StyleCodeProperty(E: TInlineElement): TFormattingProperty;
begin
  case E.Kind of
    ikToggle:
      case TToggleElement(E).Toggle of
        tgBold: Result := fpBold;
        tgItalic: Result := fpItalic;
        tgSuperscript: Result := fpSuperscript;
        tgBlockProtect: Result := fpBlockProtect;
      else
        Result := fpUnderline;
      end;
    ikFontFamily: Result := fpFontFamily;
    ikFontSize: Result := fpFontSize;
    ikLanguage: Result := fpLanguage;
    ikDirection: Result := fpDirection;
    ikAlignment: Result := fpAlignment;
    ikIndent: Result := fpIndents;
    ikSpacing: Result := fpSpacing;
    ikLineHeight: Result := fpLineHeight;
    ikTabSet: Result := fpTabStops;
    ikList: Result := fpList;
  else
    Result := fpPageSetup;
  end;
end;

function TEditor.ParagraphStyleCodes(AParagraph: Integer): TInlineElementArray;
var
  P: TParagraph;
  St: IParagraphStyle;
  I, J: Integer;
  C: TInlineElement;
begin
  Result := nil;
  P := FDoc.Paragraphs[AParagraph];
  St := nil;
  for I := 0 to P.Count - 1 do
    if not P[I].IsCode then
      Break
    else if P[I].Kind = ikStyle then
      St := TStyleElement(P[I]).Style;
  if St <> nil then
  begin
    SetLength(Result, St.CodeCount);
    for I := 0 to St.CodeCount - 1 do
      Result[I] := St.Codes[I].Clone;
  end;
  for I := 0 to P.Count - 1 do
    if IsLeadingStyleCode(P, I) then
    begin
      C := P[I].Clone;
      J := 0;
      while (J <= High(Result)) and (StyleCodeKey(Result[J]) <> StyleCodeKey(C)) do
        Inc(J);
      if J > High(Result) then
        SetLength(Result, J + 1)
      else
        Result[J].Free;
      Result[J] := C;
    end;
end;

{ Gives the caret's paragraph the style AStyle (in place of any other) and
  removes the codes at its start that the style now holds, unless what such a
  code sets carries on into the text of the next paragraph (removing it would
  change that text). }
procedure TEditor.PutStyleOnParagraphInAction(const AStyle: IParagraphStyle);
var
  PI, EI: Integer;
  P, Q: TParagraph;
  S: TFormattingState;
  Drop: array of Boolean;
begin
  PI := FCaret.Paragraph;
  P := FDoc.Paragraphs[PI];
  { The state where the next paragraph's text starts, as it is now. }
  S := FDoc.GetFormattingAt(FDoc.SlotToPosition(PI, 0));
  for EI := 0 to P.Count - 1 do
    ApplyElement(S, P[EI]);
  EndParagraph(S);
  if PI + 1 < FDoc.ParagraphCount then
  begin
    Q := FDoc.Paragraphs[PI + 1];
    for EI := 0 to Q.Count - 1 do
      if Q[EI].IsCode then
        ApplyElement(S, Q[EI])
      else
        Break;
  end;
  Drop := nil;
  SetLength(Drop, P.Count);
  for EI := 0 to P.Count - 1 do
    Drop[EI] := (P[EI].Kind = ikStyle) or (IsLeadingStyleCode(P, EI) and
      ((PI + 1 >= FDoc.ParagraphCount) or
       (S.Sources[StyleCodeProperty(P[EI])].ElementID <> P[EI].ID)));
  for EI := P.Count - 1 downto 0 do
    if Drop[EI] then
    begin
      AdjustForRemove(PI, ElementSlotOf(P, EI));
      Exec(TRemoveElementCommand.Create(FDoc, PI, EI));
    end;
  Exec(TInsertCodeCommand.Create(FDoc, FDoc.SlotToPosition(PI, 0),
    TStyleElement.Create(AStyle)));
  AdjustForInsert(PI, 0);
  FGoal := -1;
end;

{ The codes of a style, not copied. }
function StyleCodes(const AStyle: IParagraphStyle): TInlineElementArray;
var
  I: Integer;
begin
  Result := nil;
  SetLength(Result, AStyle.CodeCount);
  for I := 0 to AStyle.CodeCount - 1 do
    Result[I] := AStyle.Codes[I];
end;

procedure TEditor.RenameStyle(const AStyle: IParagraphStyle; const AName: UnicodeString);
begin
  if AName = AStyle.Name then
    Exit;
  BeginAction(rsUndoRenameStyle, False);
  try
    Exec(TSetStyleCommand.Create(FDoc, AStyle, AName, StyleCodes(AStyle)));
    EndAction;
  except
    AbortAction;
    raise;
  end;
end;

procedure TEditor.ReplaceElementInAction(AParagraph, AElement: Integer; ANew: TInlineElement);
var
  Slot: Integer;
begin
  Slot := ElementSlotOf(FDoc.Paragraphs[AParagraph], AElement);
  Exec(TRemoveElementCommand.Create(FDoc, AParagraph, AElement));
  Exec(TInsertCodeCommand.Create(FDoc, FDoc.SlotToPosition(AParagraph, Slot), ANew));
end;

procedure TEditor.ResetStyle(const AStyle: IParagraphStyle);
var
  Orig: IParagraphStyle;
begin
  Orig := NewBuiltinStyle(AStyle.Id);
  if Orig = nil then
    Exit;
  BeginAction(rsUndoResetStyle, False);
  try
    Exec(TSetStyleCommand.Create(FDoc, AStyle, Orig.Name, StyleCodes(Orig)));
    EndAction;
  except
    AbortAction;
    raise;
  end;
end;

{ The content document of a header, footer or footnote code, or nil. }
function ContentOf(E: TInlineElement): TDocument;
begin
  if E.Kind = ikHeaderFooter then
    Result := THeaderFooterElement(E).Content
  else if E.Kind = ikFootnote then
    Result := TFootnoteElement(E).Content
  else
    Result := nil;
end;

{ Removes AStyle's codes from ADoc; True when there were any. }
function StripStyle(ADoc: TDocument; const AStyle: IParagraphStyle): Boolean;
var
  PI, EI: Integer;
  P: TParagraph;
begin
  Result := False;
  if ADoc = nil then
    Exit;
  for PI := 0 to ADoc.ParagraphCount - 1 do
  begin
    P := ADoc.Paragraphs[PI];
    for EI := P.Count - 1 downto 0 do
      if (P[EI].Kind = ikStyle) and (TStyleElement(P[EI]).Style = AStyle) then
      begin
        ADoc.RemoveElement(PI, EI);
        Result := True;
      end;
  end;
end;

function UsesStyle(ADoc: TDocument; const AStyle: IParagraphStyle): Boolean;
var
  PI, EI: Integer;
  P: TParagraph;
begin
  if ADoc <> nil then
    for PI := 0 to ADoc.ParagraphCount - 1 do
    begin
      P := ADoc.Paragraphs[PI];
      for EI := 0 to P.Count - 1 do
        if (P[EI].Kind = ikStyle) and (TStyleElement(P[EI]).Style = AStyle) then
          Exit(True);
    end;
  Result := False;
end;

procedure TEditor.DeleteStyle(const AStyle: IParagraphStyle);
var
  PI, EI: Integer;
  P: TParagraph;
  E, NewE: TInlineElement;
begin
  if AStyle.Builtin then
    raise EDocumentError.Create(rsErrABuiltInStyleCannotBe);
  BeginAction(rsUndoDeleteStyle, False);
  try
    for PI := FDoc.ParagraphCount - 1 downto 0 do
    begin
      P := FDoc.Paragraphs[PI];
      for EI := P.Count - 1 downto 0 do
      begin
        E := P[EI];
        if (E.Kind = ikStyle) and (TStyleElement(E).Style = AStyle) then
        begin
          AdjustForRemove(PI, ElementSlotOf(P, EI));
          Exec(TRemoveElementCommand.Create(FDoc, PI, EI));
        end
        else if UsesStyle(ContentOf(E), AStyle) then
        begin
          NewE := E.Clone;
          StripStyle(ContentOf(NewE), AStyle);
          ReplaceElementInAction(PI, EI, NewE);
        end;
      end;
    end;
    Exec(TStyleListCommand.Create(FDoc, AStyle, True));
    FGoal := -1;
    EndAction;
  except
    AbortAction;
    raise;
  end;
end;

{ Gives paragraphs A..B the list styles and levels asked for: their own list
  codes are removed, a code goes at the start of each paragraph whose state
  would otherwise differ, and the state that followed B is put back after
  it.  Restart numbers inside the range are dropped. }
procedure TEditor.SetListRange(A, B: Integer; const AStyles: TListStyleArray;
  const ALevels: TIntegerDynArray; const AName: string);
var
  OrigEnd, Cur, Trial: TFormattingState;
  PI, EI, Slot: Integer;
  P: TParagraph;
  Code: TInlineElement;
  HasOwn: Boolean;
begin
  OrigEnd := FDoc.GetFormattingAt(FDoc.SlotToPosition(B, FDoc.SlotCount(B)));
  EndParagraph(OrigEnd);
  BeginAction(AName, False);
  try
    for PI := B downto A do
    begin
      P := FDoc.Paragraphs[PI];
      for EI := P.Count - 1 downto 0 do
        if P[EI].Kind = ikList then
        begin
          AdjustForRemove(PI, ElementSlotOf(P, EI));
          Exec(TRemoveElementCommand.Create(FDoc, PI, EI));
        end;
    end;
    Cur := FDoc.GetFormattingAt(FDoc.SlotToPosition(A, 0));
    for PI := A to B do
    begin
      { A numbered item takes the scheme in force. }
      Code := TListElement.Create(AStyles[PI - A], ALevels[PI - A], 0, Cur.ListScheme);
      Trial := Cur;
      if ApplyElement(Trial, Code) then
      begin
        Slot := ParagraphCodeSlot(FDoc.Paragraphs[PI]);
        Exec(TInsertCodeCommand.Create(FDoc, FDoc.SlotToPosition(PI, Slot), Code));
        AdjustForInsert(PI, Slot);
      end
      else
        Code.Free;
      P := FDoc.Paragraphs[PI];
      for EI := 0 to P.Count - 1 do
        ApplyElement(Cur, P[EI]);
      EndParagraph(Cur);
    end;
    if B + 1 < FDoc.ParagraphCount then
    begin
      P := FDoc.Paragraphs[B + 1];
      HasOwn := False;
      for EI := 0 to P.Count - 1 do
        if P[EI].Kind = ikList then
          HasOwn := True;
      Code := RestoringParagraphCode(fpList, OrigEnd);
      Trial := Cur;
      if not HasOwn and ApplyElement(Trial, Code) then
      begin
        Exec(TInsertCodeCommand.Create(FDoc, FDoc.SlotToPosition(B + 1, 0), Code));
        AdjustForInsert(B + 1, 0);
      end
      else
        Code.Free;
    end;
    FGoal := -1;
    EndAction;
  except
    AbortAction;
    raise;
  end;
end;

{ ---- tables ---- }

{ Slots up to and including element AIndex of P. }
function SlotAfterElement(P: TParagraph; AIndex: Integer): Integer;
var
  I: Integer;
begin
  Result := 0;
  for I := 0 to AIndex do
    if P[I].Kind = ikText then
      Inc(Result, CodePointLength(TTextElement(P[I]).Text))
    else
      Inc(Result);
end;

procedure TEditor.DeleteTableColumn;
var
  Map: TTableMap;
  R, C, K, J, X, Pos, A, B, Nb, Ci: Integer;
  Ws: array of Double;
  NewDef: TTableDef;
  P: TParagraph;
  EI, Slot: Integer;
  Carry: array of TInlineElement;
  Q: TCaretPos;
  DefCarried: Boolean;
begin
  Map := Default(TTableMap);
  if not (TableMapAt(FCaret.Paragraph, Map) and CaretCell(Map, R, C)) then
    raise EDocumentError.Create(rsErrTheCaretIsNotInA);
  if Length(Map.Def.Widths) = 1 then
  begin
    DeleteTable;
    Exit;
  end;
  K := Map.Rows[R].Cells[C].Col;
  Ws := nil;
  SetLength(Ws, Length(Map.Def.Widths) - 1);
  Pos := 0;
  for J := 0 to High(Map.Def.Widths) do
    if J <> K then
    begin
      Ws[Pos] := Map.Def.Widths[J];
      Inc(Pos);
    end;
  { The width goes to the column beside it. }
  if K > 0 then
    Ws[K - 1] := Ws[K - 1] + Map.Def.Widths[K]
  else
    Ws[0] := Ws[0] + Map.Def.Widths[0];
  NewDef := MakeTableDef(Ws, Map.Def.Lines);
  BeginAction(rsUndoDeleteColumn, False);
  try
    { The [TBL DEF] first (paragraph numbers do not change), then the cells
      bottom up. }
    P := FDoc.Paragraphs[Map.DefPara];
    Slot := SlotAfterElement(P, Map.DefElement) - 1;
    Exec(TRemoveElementCommand.Create(FDoc, Map.DefPara, Map.DefElement));
    Exec(TInsertCodeCommand.Create(FDoc, FDoc.SlotToPosition(Map.DefPara, Slot),
      TTableDefElement.Create(NewDef)));
    for J := High(Map.Rows) downto 0 do
    begin
      Ci := -1;
      for X := 0 to High(Map.Rows[J].Cells) do
        if (Ci < 0) and (Map.Rows[J].Cells[X].Col <= K) and
          (Map.Rows[J].Cells[X].Col + Map.Rows[J].Cells[X].Span > K) then
          Ci := X;
      if Ci < 0 then
        Continue;
      if Map.Rows[J].Cells[Ci].Span > 1 then
      begin
        { A joined cell loses one column and keeps its text. }
        SetCellSpanInAction(Map.Rows[J].Cells[Ci].First, Map.Rows[J].Cells[Ci].Span - 1);
        Continue;
      end;
      A := Map.Rows[J].Cells[Ci].First;
      B := Map.Rows[J].Cells[Ci].Last + 1;
      if Ci = 0 then
      begin
        { The row's first cell holds [ROW] (and maybe [TBL DEF]): the next
          cell takes them; with no next cell the row goes, and the next row
          takes the [TBL DEF]. }
        Carry := nil;
        P := FDoc.Paragraphs[A];
        DefCarried := False;
        for EI := 0 to P.Count - 1 do
          if (P[EI].Kind = ikTableRow) or (P[EI].Kind = ikTableDef) then
          begin
            if P[EI].Kind = ikTableDef then
              DefCarried := True;
            SetLength(Carry, Length(Carry) + 1);
            Carry[High(Carry)] := P[EI].Clone;
          end;
        if Length(Map.Rows[J].Cells) = 1 then
        begin
          if J < High(Map.Rows) then
            Nb := B
          else
            Nb := -1;
          SetLength(Carry, 0);
          if DefCarried and (Nb >= 0) then
          begin
            SetLength(Carry, 1);
            Carry[0] := TTableDefElement.Create(NewDef);
          end
          else if DefCarried then
          begin
            { The only row left had one cell: the table goes. }
            DeleteTableInAction(Map);
            EndAction;
            Exit;
          end;
        end
        else
          Nb := B;
        if Nb >= 0 then
        begin
          Q.Paragraph := Nb;
          Q.Slot := 0;
          for EI := High(Carry) downto 0 do
            InsertCodeAtInAction(Q, Carry[EI]);
        end
        else
          for EI := 0 to High(Carry) do
            Carry[EI].Free;
      end;
      DeleteParagraphsInAction(A, B);
    end;
    if TableMapAt(Min(FCaret.Paragraph, FDoc.ParagraphCount - 1), Map) and
      CaretCell(Map, J, X) then
      PutCaretInCell(Map.Rows[J].Cells[Min(X, High(Map.Rows[J].Cells))].First)
    else
      PutCaretInCell(Min(FCaret.Paragraph, FDoc.ParagraphCount - 1));
    EndAction;
  except
    AbortAction;
    raise;
  end;
end;

procedure TEditor.InsertTableColumn(ARight: Boolean);
var
  Map: TTableMap;
  R, C, K, NewCol, J, At, CaretPara, Pos: Integer;
  NewDef: TTableDef;
  Ws: array of Double;
  Half: Double;
  Q: TCaretPos;
  P: TParagraph;
  EI, Joined: Integer;
  FirstCell: Boolean;
  Added: array of Boolean;
begin
  Map := Default(TTableMap);
  if not (TableMapAt(FCaret.Paragraph, Map) and CaretCell(Map, R, C)) then
    raise EDocumentError.Create(rsErrTheCaretIsNotInA);
  if Length(Map.Def.Widths) >= MaxTableColumns then
    raise EDocumentError.CreateFmt(rsErrTableMaxColumns, [MaxTableColumns]);
  { Beside the caret's cell: right of its last column, or left of its first. }
  if ARight then
  begin
    K := Map.Rows[R].Cells[C].Col + Map.Rows[R].Cells[C].Span - 1;
    NewCol := K + 1;
  end
  else
  begin
    K := Map.Rows[R].Cells[C].Col;
    NewCol := K;
  end;
  Ws := nil;
  SetLength(Ws, Length(Map.Def.Widths) + 1);
  Half := Map.Def.Widths[K] / 2;
  Pos := 0;
  for J := 0 to High(Map.Def.Widths) do
  begin
    if J = NewCol then
    begin
      Ws[Pos] := Half;
      Inc(Pos);
    end;
    if J = K then Ws[Pos] := Half else Ws[Pos] := Map.Def.Widths[J];
    Inc(Pos);
  end;
  if NewCol = Length(Map.Def.Widths) then
    Ws[Pos] := Half;
  NewDef := MakeTableDef(Ws, Map.Def.Lines);
  CaretPara := 0;
  Added := nil;
  SetLength(Added, Length(Map.Rows));
  BeginAction(rsUndoInsertColumn, False);
  try
    { Bottom up, so that the rows above keep their paragraph numbers. }
    for J := High(Map.Rows) downto 0 do
    begin
      { A joined cell across the new column takes it in. }
      Joined := -1;
      for EI := 0 to High(Map.Rows[J].Cells) do
        if (Map.Rows[J].Cells[EI].Col < NewCol) and
          (Map.Rows[J].Cells[EI].Col + Map.Rows[J].Cells[EI].Span > NewCol) then
          Joined := EI;
      if Joined >= 0 then
      begin
        SetCellSpanInAction(Map.Rows[J].Cells[Joined].First, Map.Rows[J].Cells[Joined].Span + 1);
        Added[J] := False;
        if J = R then
          CaretPara := Map.Rows[J].Cells[Joined].First;
        Continue;
      end;
      Added[J] := True;
      { The new cell goes after the last cell left of it. }
      FirstCell := True;
      At := Map.Rows[J].Cells[0].First;
      for EI := 0 to High(Map.Rows[J].Cells) do
        if Map.Rows[J].Cells[EI].Col < NewCol then
        begin
          FirstCell := False;
          At := Map.Rows[J].Cells[EI].Last + 1;
        end;
      if FirstCell then
      begin
        { A new first cell: it begins the row, and the old first cell gives
          up its [ROW] (and [TBL DEF]). }
        InsertCellParagraphs(At, 1, NewDef, J = 0);
        P := FDoc.Paragraphs[At + 1];
        for EI := P.Count - 1 downto 0 do
          if P[EI].Kind in [ikTableRow, ikTableDef] then
            Exec(TRemoveElementCommand.Create(FDoc, At + 1, EI));
      end
      else
      begin
        Q.Paragraph := At;
        if At >= FDoc.ParagraphCount then
        begin
          Exec(TSplitParagraphCommand.Create(FDoc, FDoc.SlotToPosition(FDoc.ParagraphCount - 1,
            FDoc.SlotCount(FDoc.ParagraphCount - 1))));
          Q.Paragraph := FDoc.ParagraphCount - 1;
          Q.Slot := 0;
          InsertCodeAtInAction(Q, TTableCellElement.Create(False, []));
        end
        else
        begin
          Q.Slot := 0;
          InsertCodeAtInAction(Q, TTableCellElement.Create(False, []));
          Exec(TSplitParagraphCommand.Create(FDoc, FDoc.SlotToPosition(At, 1)));
        end;
      end;
      if J = R then
        CaretPara := At;
    end;
    if not (FirstCell and (Map.Rows[0].Cells[0].First = Map.DefPara)) then
    begin
      { The [TBL DEF] stayed where it was: give it the new widths. }
      P := FDoc.Paragraphs[Map.DefPara];
      for EI := P.Count - 1 downto 0 do
        if P[EI].Kind = ikTableDef then
        begin
          Exec(TRemoveElementCommand.Create(FDoc, Map.DefPara, EI));
          Exec(TInsertCodeCommand.Create(FDoc, FDoc.SlotToPosition(Map.DefPara,
            SlotAfterElement(P, EI - 1)), TTableDefElement.Create(NewDef)));
          Break;
        end;
    end;
    { Rows above the caret's that got a paragraph moved it down. }
    for J := 0 to R - 1 do
      if Added[J] then
        Inc(CaretPara);
    PutCaretInCell(CaretPara);
    EndAction;
  except
    AbortAction;
    raise;
  end;
end;

{ The slot after the last table code among the codes a paragraph starts
  with (0 when there is none): where the text of a cell begins. }
function TEditor.LeadingTableSlot(AParagraph: Integer): Integer;
var
  P: TParagraph;
  I: Integer;
begin
  Result := 0;
  if (AParagraph < 0) or (AParagraph >= FDoc.ParagraphCount) then
    Exit;
  P := FDoc.Paragraphs[AParagraph];
  for I := 0 to P.Count - 1 do
  begin
    if (P[I].Kind = ikText) and (TTextElement(P[I]).Text <> '') then
      Break;
    if IsTableCode(P[I].Kind) then
      Result := SlotAfterElement(P, I);
  end;
end;

end.
