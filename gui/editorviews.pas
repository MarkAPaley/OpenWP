unit EditorViews;

{ The two views of the document (specification sections 8 and 21.2, milestone 3).

  TDocumentView   the normal view: formatted text, codes invisible.
  TRevealView     Reveal Codes: every code is a visible chip between the text.

  Both are thin clients of one TEditor.  Neither holds document state: they
  draw what the editor's document contains, translate keys and mouse clicks
  into editor calls, and are asked to repaint when the editor changes.

  The normal view lays text out with the layout engine (unit Layout): it
  wraps lines, shows a page, and places the caret and selection correctly in
  wrapped and right-to-left text.  There is no pagination yet. }

{$I defines.inc}

interface

uses
  Classes, SysUtils, Types, Math, Graphics, Controls, Forms, ExtCtrls, StdCtrls, LCLType, Clipbrd, PlatformKeys,
  DocumentTokens, DocumentModel, EditCommands, Editor,
  RevealCodes, UnicodeUtils, Layout, SheetForms, WpImage, FPImage, IntfGraphics, BuiltinFonts;

type
  TCodeEditEvent = procedure(Sender: TObject; AParagraph, AElement: Integer) of object;

  { Keyboard, mouse, caret blinking and scrolling shared by both views. }
  TEditorControl = class(TCustomControl)
  private
    FAutoScroll: TTimer;       { scrolls while it is outside the control }
    FCaretOn: Boolean;
    FDragging: Boolean;
    FDragPos: TPoint;          { where the pointer is while dragging }
    FEditor: TEditor;
    FHorzBar, FVertBar: TScrollBar;
    FShaded: Boolean;
    FSyncingBar: Boolean;
    FTimer: TTimer;
    FViewMode: TCaretMode;
    procedure AutoScrollTick(Sender: TObject);
    procedure DragTo(X, Y: Integer);
    procedure ScrollBarChange(Sender: TObject);
    procedure SetHorzBar(AValue: TScrollBar);
    procedure SetVertBar(AValue: TScrollBar);
    procedure StopAutoScroll;
    procedure TimerTick(Sender: TObject);

  protected
    FScrollX: Integer;
    FScrollY: Integer;
    procedure CaretRect(out R: TRect); virtual; abstract;
    procedure ClampScroll;
    function ContentHeight: Integer; virtual; abstract;
    function ContentWidth: Integer; virtual;
    procedure DoEnter; override;
    procedure DoExit; override;
    function DoMouseWheel(Shift: TShiftState; WheelDelta: Integer;
      MousePos: TPoint): Boolean; override;
    function DoMouseWheelHorz(Shift: TShiftState; WheelDelta: Integer;
      MousePos: TPoint): Boolean; override;
    procedure EnsureCaretVisible;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure MouseMove(Shift: TShiftState; X, Y: Integer); override;
    procedure MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    { The colour of the paper: white, or grey when shaded. }
    function PaperColor: TColor;
    { Moves the editor's caret to the point; Extend keeps the anchor. }
    procedure PlaceCaretAt(X, Y: Integer; Extend: Boolean); virtual; abstract;
    procedure SetShaded(AValue: Boolean); virtual;
    function ShowCaret: Boolean;
    { Shows each scroll bar when the content is wider (taller) than the
      control, and sets its range and position. }
    procedure SyncScrollBars;
    procedure UTF8KeyPress(var UTF8Key: TUTF8Char); override;

  public
    constructor Create(AOwner: TComponent; AEditor: TEditor; AMode: TCaretMode); reintroduce;
    procedure CaretChanged; virtual;
    { Where a menu opened from the keyboard goes: just below the caret, in
      the control's coordinates. }
    function CaretMenuPoint: TPoint;
    { Called by the owner when the editor reports a change. }
    procedure DocumentChanged; virtual;
    { Moves the caret to a point given in screen coordinates (where files
      were dropped).  False, and the caret untouched, when the point is
      outside the control. }
    function PlaceCaretAtScreen(const AScreenPt: TPoint): Boolean;
    destructor Destroy; override;
    property Editor: TEditor read FEditor;
    { Scroll bars placed by the owner (below and beside the control) that the
      control drives: each shown only while the content is wider or taller
      than the control. }
    property HorzScrollBar: TScrollBar read FHorzBar write SetHorzBar;
    { Right click, the Menu key or Shift+F10. }
    property OnContextPopup;
    { Shaded: the paper is grey, to show at a glance that the document
      cannot be changed here (it is open read-only). }
    property Shaded: Boolean read FShaded write SetShaded;
    property VertScrollBar: TScrollBar read FVertBar write SetVertBar;
  end;

  { ---- normal view ---- }

  { Measures text with a canvas; results are cached. }
  TCanvasMeasurer = class(TTextMeasurer)
  private
    FCache: TStringList;
    FCanvas: TCanvas;
    FPixelsPerPoint: Double;
    procedure SetPixelsPerPoint(AValue: Double);

  public
    constructor Create(ACanvas: TCanvas);
    procedure ApplyFont(const AFont: TFontSpec);
    procedure Clear;
    procedure FontMetrics(const AFont: TFontSpec; out AAscent, ADescent: Double); override;
    function TextWidth(const AFont: TFontSpec; const AText: UnicodeString): Double; override;
    destructor Destroy; override;
    { Screen pixels per point of font size (96 dpi: 4/3, times the zoom). }
    property PixelsPerPoint: Double read FPixelsPerPoint write SetPixelsPerPoint;
  end;

  TDocumentView = class(TEditorControl)
  private
    FDirty: Boolean;
    FFitWidth: Boolean;
    FGoalX: Double;
    FKeepGoal: Boolean;
    FLayout: TDocumentLayout;
    FMaxPageWidth: Integer;
    FMeasurer: TCanvasMeasurer;
    FNoteHint: string;
    FOnEditNote: TCodeEditEvent;
    FOnOverNote: Boolean;            { the mouse is over a note }
    FOnZoomChanged: TNotifyEvent;
    FOrgX, FOrgY: array of Integer;  { where every logical page sits }
    FPageMode: Boolean;
    FPageTops: array of Integer;
    FPictures: TStringList;          { decoded pictures by unique id }
    FSheet: Boolean;                 { labels or an envelope are shown }
    FSheetLeft, FSheetW, FSheetH: Integer;
    FSheetTops: array of Integer;    { top of every physical sheet }
    FZoom: Double;
    procedure EnsureLayout;
    function FitZoom: Boolean;
    function GetZoomPercent: Integer;
    procedure LayOut;
    function LineScreenY(APage: Integer; APageY: Double): Integer;
    procedure MoveByScreen(ADirection: Integer; Extend: Boolean);
    procedure MoveToLineEdge(AEnd: Boolean; Extend: Boolean);
    procedure MoveVertical(ADelta: Integer; Extend: Boolean);
    procedure MoveVisual(ARight: Boolean; Extend: Boolean; AByWord: Boolean);
    function PageAtDocY(ADocY: Integer): Integer;
    function PageAtPoint(ADocX, ADocY: Integer): Integer;
    function PageLeft(APage: Integer): Integer;
    function PageTop(APage: Integer): Integer;
    function PageWidthOf(APage: Integer): Integer;
    procedure PaintSheetBackground(AFirstSheet, ALastSheet: Integer);
    function PictureFor(const AImage: IWpImage): TGraphic;
    procedure PlaceSheets;
    procedure SetFitWidth(AValue: Boolean);
    procedure SetPageMode(AValue: Boolean);
    procedure SetZoomAt(ANew: Double; AnchorX, AnchorY: Integer);
    function TextOriginX(APage: Integer): Integer;
    procedure VisiblePages(out AFirst, ALast: Integer);
    function WindowTextWidth: Integer;

  protected
    procedure CaretRect(out R: TRect); override;
    function ContentHeight: Integer; override;
    function ContentWidth: Integer; override;
    function DoMouseWheel(Shift: TShiftState; WheelDelta: Integer;
      MousePos: TPoint): Boolean; override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure MouseMove(Shift: TShiftState; X, Y: Integer); override;
    procedure Paint; override;
    procedure PlaceCaretAt(X, Y: Integer; Extend: Boolean); override;
    procedure Resize; override;
    procedure SetShaded(AValue: Boolean); override;

  public
    constructor Create(AOwner: TComponent; AEditor: TEditor); reintroduce;
    procedure CaretChanged; override;
    { Page the caret is on (1-based) and the number of pages; 1 and 1 without
      pages or before the view has been shown. }
    function CaretPageNumber: Integer;
    { Scrolls sideways so that the page the caret is on (or the label
      sheet) is in the middle of the window.  A page narrower than the
      window is always centred, so this matters only when it is wider. }
    procedure CenterPage;
    procedure DocumentChanged; override;
    { The footnote or endnote under a point of the control: its number in
      the text, or (in the page view) its text at the foot of the page or
      among the endnotes.  AParagraph and AElement give its code. }
    function NoteAt(X, Y: Integer; out AParagraph, AElement: Integer): Boolean;
    function PageCountForStatus: Integer;
    { The view's own layout, brought up to date, when it shows pages; nil
      in the wrap-to-window view.  Owned by the view: use it at once and
      never free it.  Its lengths are screen pixels at the current zoom
      (UnitsPerPoint of them to a point). }
    function PageLayout: TDocumentLayout;
    { The pages (0-based; on a label sheet, the labels) the paragraphs
      AFirst..ALast are laid out on, in page mode. }
    procedure ParagraphPages(AFirst, ALast: Integer; out AFrom, ATill: Integer);
    { Sets the zoom (25 to 500 percent). }
    procedure SetZoomPercent(APercent: Integer);
    { The paragraph and text column under a point of the control. }
    procedure TextPositionAt(X, Y: Integer; out AParagraph, AColumn: Integer);
    { Zoom (1.0 is actual size), 25% to 500%. }
    procedure ZoomIn;
    procedure ZoomOut;
    procedure ZoomReset;
    destructor Destroy; override;
    { Page width: in page view the zoom follows the window, so that the
      widest page (or label sheet) just fits across it.  Zooming by hand
      (in, out, actual size, Ctrl+wheel, SetZoomPercent) turns it off; the
      wrap-to-window view keeps the zoom it had. }
    property FitPageWidth: Boolean read FFitWidth write SetFitWidth;
    { Shown as a tooltip while the mouse is over a note, which OnEditNote
      opens; the pointer is a hand there. }
    property NoteHint: string read FNoteHint write FNoteHint;
    { A double click on a note (see NoteAt): open it for editing. }
    property OnEditNote: TCodeEditEvent read FOnEditNote write FOnEditNote;
    property OnZoomChanged: TNotifyEvent read FOnZoomChanged write FOnZoomChanged;
    { Show the pages (True) or wrap the text to the window. }
    property PageMode: Boolean read FPageMode write SetPageMode;
    property ZoomPercent: Integer read GetZoomPercent;
  end;

  { ---- Reveal Codes view ---- }

  { One paragraph, wrapped to the pane's width.  Item K (a character or a
    code) runs from slot K to slot K+1; slot K is drawn at the item's left
    edge, so a slot at a wrap is at the start of the next line.  The last
    slot is just before the paragraph-end chip. }
  TRevealRow = record
    Top: Integer;
    LineCount: Integer;
    FirstVis: Integer;                { index of its first line in FVisPara }
    ItemX: array of Integer;
    ItemW: array of Integer;
    ItemLine: array of Integer;       { line within the paragraph }
    ItemElement: array of Integer;    { element index of each item }
    ItemIsCode: array of Boolean;
    ItemIsSpace: array of Boolean;
    ItemLevel: TByteDynArray;         { bidi level; odd runs right to left }
    RTL: Boolean;                     { the paragraph runs right to left }
    EndSlotX: Integer;
    EndLine: Integer;
    EndChipX: Integer;
    EndChipW: Integer;
  end;

  TRevealView = class(TEditorControl)
  private
    FDirty: Boolean;
    FGoalX: Integer;
    FKeepGoal: Boolean;
    FOnEditCode: TCodeEditEvent;
    FRowHeight: Integer;
    FRows: array of TRevealRow;
    FTextBold: Boolean;
    FTextFont: string;       { '' for the default (Courier New) }
    FTextSize: Integer;      { points; 0 for the default }
    FTotalHeight: Integer;
    FVisPara: array of Integer;       { paragraph of each visual line }
    procedure BuildLayout;
    function ChipColor(E: TInlineElement): TColor;
    procedure MoveToLineEdge(AEnd: Boolean; Extend: Boolean);
    procedure MoveVertical(ADelta: Integer; Extend: Boolean);
    procedure MoveVisual(ARight: Boolean; Extend: Boolean; AByWord: Boolean);
    function NearestSlot(const R: TRevealRow; ALine, AX: Integer): Integer;
    procedure SetBaseFont;
    procedure SlotPos(const R: TRevealRow; ASlot: Integer; out X, Line: Integer);
    function VisAtY(AY: Integer): Integer;

  protected
    procedure CaretRect(out R: TRect); override;
    function ContentHeight: Integer; override;
    function ContentWidth: Integer; override;
    procedure DblClick; override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure Paint; override;
    procedure PlaceCaretAt(X, Y: Integer; Extend: Boolean); override;
    procedure Resize; override;

  public
    constructor Create(AOwner: TComponent; AEditor: TEditor); reintroduce;
    procedure CaretChanged; override;
    { The code chip under a point of the control: its paragraph, its item
      (the caret slot just before it) and its element index. }
    function CodeAt(X, Y: Integer; out AParagraph, AItem, AElement: Integer): Boolean;
    { The code just after the caret, the one Delete would remove. }
    function CodeAtCaret(out AParagraph, AItem, AElement: Integer): Boolean;
    procedure DocumentChanged; override;
    { The pane's font (View > Screen fonts): AName '' and ASize 0 keep the
      defaults, 10-point Courier New grown with the desktop's text size. }
    procedure SetTextFont(const AName: string; ASize: Integer; ABold: Boolean);
    property OnEditCode: TCodeEditEvent read FOnEditCode write FOnEditCode;
  end;

implementation

uses
  OwnedObjects, DialogFit, Formatting, Bidi;

const
  MarginX = 24;
  MarginY = 12;

function U8(const S: UnicodeString): string;
begin
  Result := string(UTF8Encode(S));
end;

{ ---- TEditorControl ---- }

constructor TEditorControl.Create(AOwner: TComponent; AEditor: TEditor;
  AMode: TCaretMode);
begin
  inherited Create(AOwner);
  FEditor := AEditor;
  FViewMode := AMode;
  TabStop := True;
  DoubleBuffered := True;
  Cursor := crIBeam;
  Color := clWhite;
  FCaretOn := True;
  FTimer := TTimer.Create(Self);
  FTimer.Interval := 530;
  FTimer.OnTimer := @TimerTick;
  FTimer.Enabled := True;
  FAutoScroll := TTimer.Create(Self);
  FAutoScroll.Interval := 40;
  FAutoScroll.OnTimer := @AutoScrollTick;
  FAutoScroll.Enabled := False;
end;

procedure TEditorControl.AutoScrollTick(Sender: TObject);

  { Pixels to scroll this tick for a pointer ADist pixels past the edge. }
  function Speed(ADist, AView: Integer): Integer;
  begin
    Result := Min(2 + ADist div 2, Max(20, AView div 2));
  end;

var
  OldX, OldY: Integer;
begin
  if not FDragging or not HandleAllocated then
  begin
    StopAutoScroll;
    Exit;
  end;
  OldX := FScrollX;
  OldY := FScrollY;
  if FDragPos.Y < 0 then
    Dec(FScrollY, Speed(-FDragPos.Y, ClientHeight))
  else if FDragPos.Y >= ClientHeight then
    Inc(FScrollY, Speed(FDragPos.Y - ClientHeight + 1, ClientHeight));
  if ContentWidth > ClientWidth then
  begin
    if FDragPos.X < 0 then
      Dec(FScrollX, Speed(-FDragPos.X, ClientWidth))
    else if FDragPos.X >= ClientWidth then
      Inc(FScrollX, Speed(FDragPos.X - ClientWidth + 1, ClientWidth));
  end;
  ClampScroll;
  if (FScrollX = OldX) and (FScrollY = OldY) then
    Exit;                  { at the start or end: nothing more to show }
  Invalidate;
  { The text now at the edge joins the selection. }
  PlaceCaretAt(EnsureRange(FDragPos.X, 0, Max(0, ClientWidth - 1)),
    EnsureRange(FDragPos.Y, 0, Max(0, ClientHeight - 1)), True);
end;

procedure TEditorControl.CaretChanged;
begin
  FCaretOn := True;
  EnsureCaretVisible;
  Invalidate;
end;

function TEditorControl.CaretMenuPoint: TPoint;
var
  R: TRect;
begin
  CaretRect(R);
  Result := Point(R.Left - FScrollX, R.Bottom - FScrollY);
  if Result.X < 0 then Result.X := 0;
  if Result.Y < 0 then Result.Y := 0;
  if Result.X > ClientWidth then Result.X := ClientWidth;
  if Result.Y > ClientHeight then Result.Y := ClientHeight;
end;

procedure TEditorControl.ClampScroll;
var
  MaxY: Integer;
begin
  MaxY := ContentHeight - ClientHeight;
  if MaxY < 0 then
    MaxY := 0;
  if FScrollY > MaxY then FScrollY := MaxY;
  if FScrollY < 0 then FScrollY := 0;
  if FScrollX < 0 then FScrollX := 0;
  if ContentWidth > 0 then
  begin
    MaxY := ContentWidth - ClientWidth;
    if MaxY < 0 then
      MaxY := 0;
    if FScrollX > MaxY then FScrollX := MaxY;
  end;
  SyncScrollBars;
end;

function TEditorControl.ContentWidth: Integer;
begin
  Result := 0;
end;

procedure TEditorControl.DocumentChanged;
begin
  Invalidate;
  SyncScrollBars;             { the paper may have changed width }
end;

procedure TEditorControl.DoEnter;
begin
  inherited DoEnter;
  FEditor.Mode := FViewMode;
  FCaretOn := True;
  Invalidate;
end;

procedure TEditorControl.DoExit;
begin
  inherited DoExit;
  FDragging := False;
  StopAutoScroll;
  Invalidate;
end;

{ The wheel scrolls up and down; with Shift, sideways. }
function TEditorControl.DoMouseWheel(Shift: TShiftState; WheelDelta: Integer;
  MousePos: TPoint): Boolean;
begin
  if ssShift in Shift then
    Dec(FScrollX, WheelDelta div 2)
  else
    Dec(FScrollY, WheelDelta div 2);
  ClampScroll;
  Invalidate;
  Result := True;
end;

{ A sideways wheel or touchpad swipe. }
function TEditorControl.DoMouseWheelHorz(Shift: TShiftState; WheelDelta: Integer;
  MousePos: TPoint): Boolean;
begin
  Inc(FScrollX, WheelDelta div 2);
  ClampScroll;
  Invalidate;
  Result := True;
end;

{ Selecting by dragging.  Inside the control the selection follows the
  pointer.  Outside it, it reaches to the edge the pointer is past, and the
  timer keeps scrolling (and extending) for as long as the button is held,
  faster the further out the pointer is, as other editors do. }
procedure TEditorControl.DragTo(X, Y: Integer);
var
  Outside: Boolean;
begin
  FDragPos := Point(X, Y);
  Outside := (Y < 0) or (Y >= ClientHeight) or
    ((ContentWidth > ClientWidth) and ((X < 0) or (X >= ClientWidth)));
  PlaceCaretAt(EnsureRange(X, 0, Max(0, ClientWidth - 1)),
    EnsureRange(Y, 0, Max(0, ClientHeight - 1)), True);
  if Outside <> FAutoScroll.Enabled then
    FAutoScroll.Enabled := Outside;
end;

procedure TEditorControl.EnsureCaretVisible;
var
  R: TRect;
begin
  if not HandleAllocated or (ClientWidth <= 0) or (ClientHeight <= 0) then
    Exit;                  { not laid out yet; nothing to scroll }
  CaretRect(R);
  if R.Top < FScrollY then
    FScrollY := R.Top
  else if R.Bottom > FScrollY + ClientHeight then
    FScrollY := R.Bottom - ClientHeight;
  if R.Left < FScrollX + 8 then
    FScrollX := R.Left - 8
  else if R.Right > FScrollX + ClientWidth - 8 then
    FScrollX := R.Right - ClientWidth + 8;
  ClampScroll;
end;

procedure TEditorControl.KeyDown(var Key: Word; Shift: TShiftState);
var
  Extend, Ctrl: Boolean;
  Ed: TEditor;
begin
  inherited KeyDown(Key, Shift);
  Ed := FEditor;
  Ed.Mode := FViewMode;
  TranslateEditingKey(Key, Shift);
  Extend := ssShift in Shift;
  Ctrl := ssCtrl in Shift;
  case Key of
    VK_LEFT: if Ctrl then Ed.MoveWordLeft(Extend) else Ed.MoveLeft(Extend);
    VK_RIGHT: if Ctrl then Ed.MoveWordRight(Extend) else Ed.MoveRight(Extend);
    VK_UP: if Ctrl then Ed.MoveParagraphUp(Extend) else Ed.MoveUp(Extend);
    VK_DOWN: if Ctrl then Ed.MoveParagraphDown(Extend) else Ed.MoveDown(Extend);
    VK_HOME: if Ctrl then Ed.MoveDocumentStart(Extend) else Ed.MoveParagraphStart(Extend);
    VK_END: if Ctrl then Ed.MoveDocumentEnd(Extend) else Ed.MoveParagraphEnd(Extend);
    VK_PRIOR: Ed.SetCaret(Ed.Caret.Paragraph - 10, 0, Extend);
    VK_NEXT: Ed.SetCaret(Ed.Caret.Paragraph + 10, 0, Extend);
    VK_BACK: if Ctrl then Ed.DeleteWordBackward else Ed.DeleteBackward;
    VK_DELETE: if Ctrl then Ed.DeleteWordForward else Ed.DeleteForward;
    VK_RETURN:
      if Ctrl and Extend then Ed.InsertColumnBreak
      else if Ctrl then Ed.InsertPageBreak
      else Ed.InsertParagraphBreak;
    VK_TAB:
      { In a list item Tab and Shift+Tab change the level; in a table they
        go to the next or previous cell (Ctrl+Tab types a tab there). }
      if Ed.ListLevelKeysApply then
      begin
        if Extend then Ed.ChangeListLevel(-1) else Ed.ChangeListLevel(1);
      end
      else if Ctrl or not Ed.MoveToCell(1 - 2 * Ord(Extend)) then
        Ed.TypeText(#9);
    VK_A: if Ctrl then Ed.SelectAll else Exit;
    VK_Z: if Ctrl and Extend then Ed.Redo else if Ctrl then Ed.Undo else Exit;
    VK_Y: if Ctrl then Ed.Redo else Exit;
    VK_C: if Ctrl then
          begin
            Ed.Copy;
            if Ed.ClipboardText <> '' then
              Clipboard.AsText := U8(Ed.ClipboardText);
          end
          else Exit;
    VK_X: if Ctrl then
          begin
            Ed.Cut;
            if Ed.ClipboardText <> '' then
              Clipboard.AsText := U8(Ed.ClipboardText);
          end
          else Exit;
    VK_V: if Ctrl then Ed.PasteExternal(UTF8Decode(Clipboard.AsText)) else Exit;
    VK_B: if Ctrl then Ed.ToggleBold else Exit;
    VK_I: if Ctrl then Ed.ToggleItalic else Exit;
    VK_U: if Ctrl then Ed.ToggleUnderline else Exit;
  else
    Exit;
  end;
  Key := 0;
end;

procedure TEditorControl.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  inherited MouseDown(Button, Shift, X, Y);
  if not Focused and CanFocus then
    SetFocus;
  if Button = mbLeft then
  begin
    FEditor.Mode := FViewMode;
    FDragging := True;
    PlaceCaretAt(X, Y, ssShift in Shift);
    { Double click selects the word, triple click the paragraph (in the codes
      view a double click changes the code instead). }
    if (FViewMode = cmContent) and (ssTriple in Shift) then
    begin
      FEditor.SelectParagraphAt(FEditor.Caret.Paragraph);
      FDragging := False;
    end
    else if (FViewMode = cmContent) and (ssDouble in Shift) then
    begin
      FEditor.SelectWordAt(FEditor.Caret.Paragraph, FEditor.TextColumnOf(FEditor.Caret));
      FDragging := False;
    end;
  end;
end;

procedure TEditorControl.MouseMove(Shift: TShiftState; X, Y: Integer);
begin
  inherited MouseMove(Shift, X, Y);
  if FDragging and (ssLeft in Shift) then
    DragTo(X, Y)
  else if FAutoScroll.Enabled then
    StopAutoScroll;
end;

procedure TEditorControl.MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  inherited MouseUp(Button, Shift, X, Y);
  FDragging := False;
  StopAutoScroll;
end;

function TEditorControl.PaperColor: TColor;
begin
  if FShaded then
    Result := RGBToColor(208, 208, 208)
  else
    Result := clWhite;
end;

function TEditorControl.PlaceCaretAtScreen(const AScreenPt: TPoint): Boolean;
var
  P: TPoint;
begin
  Result := False;
  if not HandleAllocated or not IsVisible then
    Exit;
  P := ScreenToClient(AScreenPt);
  if not PtInRect(ClientRect, P) then
    Exit;
  PlaceCaretAt(P.X, P.Y, False);
  Result := True;
end;

procedure TEditorControl.ScrollBarChange(Sender: TObject);
begin
  if FSyncingBar then
    Exit;
  if Sender = FHorzBar then
    FScrollX := FHorzBar.Position
  else if Sender = FVertBar then
    FScrollY := FVertBar.Position;
  ClampScroll;
  Invalidate;
end;

procedure TEditorControl.SetHorzBar(AValue: TScrollBar);
begin
  FHorzBar := AValue;
  if FHorzBar <> nil then
  begin
    FHorzBar.Kind := sbHorizontal;
    FHorzBar.Visible := False;
    FHorzBar.TabStop := False;
    FHorzBar.OnChange := @ScrollBarChange;
  end;
end;

{ The Reveal Codes pane is all paper; the document view overrides this, as
  its own colour is the desk the pages lie on. }
procedure TEditorControl.SetShaded(AValue: Boolean);
begin
  if FShaded = AValue then
    Exit;
  FShaded := AValue;
  Color := PaperColor;
  Invalidate;
end;

procedure TEditorControl.SetVertBar(AValue: TScrollBar);
begin
  FVertBar := AValue;
  if FVertBar <> nil then
  begin
    FVertBar.Kind := sbVertical;
    FVertBar.Visible := False;
    FVertBar.TabStop := False;
    FVertBar.OnChange := @ScrollBarChange;
  end;
end;

function TEditorControl.ShowCaret: Boolean;
begin
  Result := Focused and FCaretOn;
end;

procedure TEditorControl.StopAutoScroll;
begin
  FAutoScroll.Enabled := False;
end;

procedure TEditorControl.SyncScrollBars;

  { With a page size the last position is Max - PageSize + 1, which is the
    furthest scroll ClampScroll allows. }
  procedure Sync(ABar: TScrollBar; AContent, AView, APos, AStep: Integer);
  var
    Need: Boolean;
  begin
    if ABar = nil then
      Exit;
    Need := (AView > 0) and (AContent > AView);
    if Need then
    begin
      ABar.SetParams(APos, 0, AContent - 1, AView);
      ABar.SmallChange := AStep;
      ABar.LargeChange := Max(AStep, AView - 40);
    end;
    if ABar.Visible <> Need then
      ABar.Visible := Need;
  end;

begin
  if ((FHorzBar = nil) and (FVertBar = nil)) or not HandleAllocated then
    Exit;
  FSyncingBar := True;
  try
    Sync(FHorzBar, ContentWidth, ClientWidth, FScrollX, 20);
    Sync(FVertBar, ContentHeight, ClientHeight, FScrollY, 40);
  finally
    FSyncingBar := False;
  end;
end;

procedure TEditorControl.TimerTick(Sender: TObject);
begin
  FCaretOn := not FCaretOn;
  if Focused then
    Invalidate;
end;

procedure TEditorControl.UTF8KeyPress(var UTF8Key: TUTF8Char);
var
  S: UnicodeString;
begin
  inherited UTF8KeyPress(UTF8Key);
  if (UTF8Key = '') or (UTF8Key[1] < #32) or (UTF8Key[1] = #127) then
    Exit;                       { control keys are handled in KeyDown }
  S := UTF8Decode(UTF8Key);
  FEditor.Mode := FViewMode;
  FEditor.TypeKey(S);       { smart quotes, when they are on }
  UTF8Key := '';
end;

destructor TEditorControl.Destroy;
begin
  FTimer.Enabled := False;
  FAutoScroll.Enabled := False;
  inherited Destroy;
end;

{ ---- TCanvasMeasurer ---- }

constructor TCanvasMeasurer.Create(ACanvas: TCanvas);
begin
  inherited Create;
  FCanvas := ACanvas;
  FCache := TStringList.Create;
  FCache.Sorted := True;
  FCache.CaseSensitive := True;
  FCache.Duplicates := dupIgnore;
  FPixelsPerPoint := 96 / 72;
end;

procedure TCanvasMeasurer.ApplyFont(const AFont: TFontSpec);
var
  Px: Integer;
begin
  { Sized by pixel height, so fractional point sizes and zoom levels are exact. }
  Px := Round(AFont.Size * FPixelsPerPoint);
  if Px < 1 then
    Px := 1;
  FCanvas.Font.Name := U8(ResolveFontFamily(AFont.Family));
  FCanvas.Font.Height := -Px;
  FCanvas.Font.Style := [];
  if AFont.Bold then FCanvas.Font.Style := FCanvas.Font.Style + [fsBold];
  if AFont.Italic then FCanvas.Font.Style := FCanvas.Font.Style + [fsItalic];
  if AFont.Underline then FCanvas.Font.Style := FCanvas.Font.Style + [fsUnderline];
  FCanvas.Font.Color := clBlack;
end;

procedure TCanvasMeasurer.Clear;
begin
  FCache.Clear;
end;

procedure TCanvasMeasurer.FontMetrics(const AFont: TFontSpec; out AAscent, ADescent: Double);
var
  H: Integer;
begin
  ApplyFont(AFont);
  H := FCanvas.TextHeight('Hg');
  AAscent := H * 0.8;
  ADescent := H - AAscent;
end;

procedure TCanvasMeasurer.SetPixelsPerPoint(AValue: Double);
begin
  if Abs(AValue - FPixelsPerPoint) < 1e-9 then
    Exit;
  FPixelsPerPoint := AValue;
  FCache.Clear;
end;

function TCanvasMeasurer.TextWidth(const AFont: TFontSpec; const AText: UnicodeString): Double;
var
  Key: string;
  Idx, W: Integer;
begin
  Key := Format('%s|%.2f|%d%d|%s', [U8(AFont.Family), AFont.Size,
    Ord(AFont.Bold), Ord(AFont.Italic), U8(AText)]);
  Idx := FCache.IndexOf(Key);
  if Idx >= 0 then
    Exit(PtrInt(FCache.Objects[Idx]));
  ApplyFont(AFont);
  W := FCanvas.TextWidth(U8(AText));
  if FCache.Count > 20000 then
    FCache.Clear;
  FCache.AddObject(Key, TObject(PtrInt(W)));
  Result := W;
end;

destructor TCanvasMeasurer.Destroy;
begin
  FCache.Free;
  inherited Destroy;
end;

{ ---- TDocumentView ---- }

const
  DeskMargin = 16;

constructor TDocumentView.Create(AOwner: TComponent; AEditor: TEditor);
begin
  inherited Create(AOwner, AEditor, cmContent);
  FDirty := True;
  FPageMode := True;
  FGoalX := -1;
  FZoom := 1.0;
  Color := RGBToColor(205, 205, 210);
  FPictures := TStringList.Create;
  FPictures.CaseSensitive := True;
end;

procedure TDocumentView.CaretChanged;
begin
  if not FKeepGoal then
    FGoalX := -1;
  inherited CaretChanged;
end;

function TDocumentView.CaretPageNumber: Integer;
var
  Line: Integer;
  C: TCaretPos;
begin
  Result := 1;
  if not HandleAllocated then
    Exit;
  EnsureLayout;
  C := FEditor.Caret;
  FLayout.CaretPoint(C.Paragraph, FEditor.TextColumnOf(C), Line);
  Result := FLayout.Paragraphs[C.Paragraph].Lines[Line].Page + 1;
end;

procedure TDocumentView.CaretRect(out R: TRect);
var
  C: TCaretPos;
  Line, Y, X0: Integer;
  X: Double;
  Ln: TLayoutLine;
begin
  EnsureLayout;
  C := FEditor.Caret;
  X := FLayout.CaretPoint(C.Paragraph, FEditor.TextColumnOf(C), Line);
  Ln := FLayout.Paragraphs[C.Paragraph].Lines[Line];
  Y := LineScreenY(Ln.Page, Ln.PageY);
  X0 := TextOriginX(Ln.Page) + Round(X);
  R := Rect(X0, Y, X0 + 2, Y + Round(Ln.Height));
end;

procedure TDocumentView.CenterPage;
var
  Pg, Mid: Integer;
begin
  if not (FPageMode and HandleAllocated) then
    Exit;
  EnsureLayout;
  if FLayout.PageCount = 0 then
    Exit;
  if FSheet then
    Mid := FSheetLeft + FSheetW div 2
  else
  begin
    Pg := CaretPageNumber - 1;
    if Pg < 0 then Pg := 0;
    if Pg >= FLayout.PageCount then Pg := FLayout.PageCount - 1;
    Mid := PageLeft(Pg) + PageWidthOf(Pg) div 2;
  end;
  FScrollX := Mid - ClientWidth div 2;
  ClampScroll;
  Invalidate;
end;

function TDocumentView.ContentHeight: Integer;
begin
  EnsureLayout;
  if FSheet then
    Result := FSheetTops[High(FSheetTops)]
  else if FPageMode then
    Result := FPageTops[FLayout.PageCount]
  else
    Result := 2 * MarginY + Round(FLayout.TotalHeight);
end;

function TDocumentView.ContentWidth: Integer;
begin
  EnsureLayout;
  if FPageMode then
    Result := FMaxPageWidth + 2 * DeskMargin
  else
    Result := 0;
end;

procedure TDocumentView.DocumentChanged;
begin
  FDirty := True;
  inherited DocumentChanged;
end;

function TDocumentView.DoMouseWheel(Shift: TShiftState; WheelDelta: Integer;
  MousePos: TPoint): Boolean;
var
  P: TPoint;
begin
  if ssModifier in Shift then
  begin
    P := ScreenToClient(MousePos);
    if (P.X < 0) or (P.Y < 0) or (P.X > ClientWidth) or (P.Y > ClientHeight) then
      P := Point(ClientWidth div 2, ClientHeight div 2);
    SetZoomAt(FZoom * Exp(Ln(1.1) * WheelDelta / 120), P.X, P.Y);
    Result := True;
  end
  else
    Result := inherited DoMouseWheel(Shift, WheelDelta, MousePos);
end;

procedure TDocumentView.EnsureLayout;
begin
  LayOut;
  if FitZoom then
  begin
    LayOut;
    ClampScroll;
    if Assigned(FOnZoomChanged) then
      FOnZoomChanged(Self);
  end;
end;

{ With page width on, in page view, after a layout: sets the zoom at which
  the widest page (or the label sheet) fits across the window, and marks
  the layout for redoing.  True when the zoom changed.  Lengths scale with
  the zoom, so one correction is enough. }
function TDocumentView.FitZoom: Boolean;
var
  Wide, Room: Integer;
  NewZoom: Double;
begin
  Result := False;
  if not (FFitWidth and FPageMode) or (FLayout.PageCount = 0) then
    Exit;
  if FSheet then
    Wide := FSheetW
  else
    Wide := FMaxPageWidth;
  Room := ClientWidth - 2 * DeskMargin - 1;
  { Fit as if the vertical scroll bar were showing: otherwise a zoom that
    makes it appear would narrow the window and call for another zoom,
    which might make it disappear again. }
  if (VertScrollBar <> nil) and not VertScrollBar.Visible then
    Dec(Room, VertScrollBar.Width);
  if (Wide <= 0) or (Room < 50) then
    Exit;
  NewZoom := FZoom * Room / Wide;
  if NewZoom < 0.25 then NewZoom := 0.25;
  if NewZoom > 5.0 then NewZoom := 5.0;
  if Abs(NewZoom - FZoom) < 0.002 then
    Exit;
  FScrollY := Round(FScrollY * NewZoom / FZoom);
  FScrollX := 0;
  FZoom := NewZoom;
  FDirty := True;
  Result := True;
end;

function TDocumentView.GetZoomPercent: Integer;
begin
  Result := Round(FZoom * 100);
end;

procedure TDocumentView.KeyDown(var Key: Word; Shift: TShiftState);
var
  Extend, Ctrl: Boolean;
begin
  TranslateEditingKey(Key, Shift);
  Extend := ssShift in Shift;
  Ctrl := ssCtrl in Shift;
  FEditor.Mode := cmContent;
  { Ctrl+Shift+= is superscript, not zoom. }
  if Ctrl and ((Key = VK_ADD) or ((Key = VK_OEM_PLUS) and not Extend)) then
  begin
    ZoomIn;
    Key := 0;
    Exit;
  end;
  { Ctrl+Shift+minus is the hard hyphen and Ctrl+Alt+minus the dashes (the
    Insert menu), not zoom. }
  if Ctrl and not (ssAlt in Shift) and
    ((Key = VK_SUBTRACT) or ((Key = VK_OEM_MINUS) and not Extend)) then
  begin
    ZoomOut;
    Key := 0;
    Exit;
  end;
  if Ctrl and ((Key = VK_0) or (Key = VK_NUMPAD0)) then
  begin
    ZoomReset;
    Key := 0;
    Exit;
  end;
  case Key of
    VK_UP: if not Ctrl then begin MoveVertical(-1, Extend); Key := 0; end;
    VK_DOWN: if not Ctrl then begin MoveVertical(1, Extend); Key := 0; end;
    VK_PRIOR: begin MoveByScreen(-1, Extend); Key := 0; end;
    VK_NEXT: begin MoveByScreen(1, Extend); Key := 0; end;
    VK_HOME: if not Ctrl then begin MoveToLineEdge(False, Extend); Key := 0; end;
    VK_END: if not Ctrl then begin MoveToLineEdge(True, Extend); Key := 0; end;
    VK_LEFT: begin MoveVisual(False, Extend, Ctrl); Key := 0; end;
    VK_RIGHT: begin MoveVisual(True, Extend, Ctrl); Key := 0; end;
  end;
  if Key <> 0 then
    inherited KeyDown(Key, Shift);
end;

{ Lays the document out again if anything changed since the last time. }
procedure TDocumentView.LayOut;
var
  I, Y, W: Integer;
  G: TPageGeometry;
begin
  if FMeasurer = nil then
    FMeasurer := TCanvasMeasurer.Create(Canvas);
  if FLayout = nil then
  begin
    FLayout := TDocumentLayout.Create(FEditor.Document, FMeasurer, WindowTextWidth, 0);
    FDirty := True;
  end;
  if FDirty then
  begin
    FLayout.UsePageSetup := FPageMode;
    FMeasurer.PixelsPerPoint := Canvas.Font.PixelsPerInch / 72 * FZoom;
    FLayout.UnitsPerPoint := Canvas.Font.PixelsPerInch / 72 * FZoom;
    FLayout.Width := WindowTextWidth;
    FLayout.PageHeight := 0;
    FLayout.Update;           { measures only what changed }
    FDirty := False;
    FSheet := FPageMode and FEditor.Document.Sheet.Active and
      SheetFormValid(FEditor.Document.Sheet) and (FLayout.PageCount > 0);
    if FSheet then
      PlaceSheets;
    { Where each page sits in the view. }
    FPageTops := nil;
    SetLength(FPageTops, FLayout.PageCount + 1);
    Y := DeskMargin;
    FMaxPageWidth := 0;
    for I := 0 to FLayout.PageCount - 1 do
    begin
      FPageTops[I] := Y;
      G := FLayout.PageGeometry(I);
      W := Round(G.PageWidth);
      if W > FMaxPageWidth then
        FMaxPageWidth := W;
      Inc(Y, Round(G.PageHeight) + DeskMargin);
    end;
    FPageTops[FLayout.PageCount] := Y;
  end;
end;

{ View y of a line from its page number and its y on that page. }
function TDocumentView.LineScreenY(APage: Integer; APageY: Double): Integer;
begin
  if FPageMode then
    Result := PageTop(APage) + Round(FLayout.PageGeometry(APage).MarginTop) + Round(APageY)
  else
    Result := MarginY + Round(APageY);
end;

{ A right click moves the caret to the point, as a left click does, unless
  it falls inside the selection: then the selection stays, for the menu's
  Cut and Copy. }
procedure TDocumentView.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  A, B: TCaretPos;
  P, Col, ColA, ColB, E: Integer;
  Inside: Boolean;
begin
  { A double click on a note opens it, instead of selecting a word. }
  if (Button = mbLeft) and (ssDouble in Shift) and not (ssTriple in Shift) and
    Assigned(FOnEditNote) and NoteAt(X, Y, P, E) then
  begin
    FOnEditNote(Self, P, E);
    Exit;
  end;
  if Button <> mbRight then
  begin
    inherited MouseDown(Button, Shift, X, Y);
    Exit;
  end;
  if not Focused and CanFocus then
    SetFocus;
  FEditor.Mode := FViewMode;
  TextPositionAt(X, Y, P, Col);
  Inside := False;
  if FEditor.HasSelection then
  begin
    FEditor.SelectionBounds(A, B);
    ColA := FEditor.TextColumnOf(A);
    ColB := FEditor.TextColumnOf(B);
    Inside := ((P > A.Paragraph) or ((P = A.Paragraph) and (Col >= ColA))) and
      ((P < B.Paragraph) or ((P = B.Paragraph) and (Col <= ColB)));
  end;
  if not Inside then
    FEditor.SetCaretAtTextColumn(P, Col, False);
end;

{ Over a note that can be opened: a hand and a tooltip saying how. }
procedure TDocumentView.MouseMove(Shift: TShiftState; X, Y: Integer);
var
  P, E: Integer;
  Over: Boolean;
begin
  inherited MouseMove(Shift, X, Y);
  Over := Assigned(FOnEditNote) and (Shift * [ssLeft, ssRight, ssMiddle] = []) and
    NoteAt(X, Y, P, E);
  if Over = FOnOverNote then
    Exit;
  FOnOverNote := Over;
  if Over then
  begin
    Cursor := crHandPoint;
    Hint := FNoteHint;
    ShowHint := FNoteHint <> '';
  end
  else
  begin
    Cursor := crIBeam;
    ShowHint := False;
    Application.CancelHint;
  end;
end;

{ Page Up and Page Down: about a screenful of lines. }
procedure TDocumentView.MoveByScreen(ADirection: Integer; Extend: Boolean);
var
  I, N: Integer;
begin
  N := ClientHeight div 20;
  if N < 1 then
    N := 1;
  for I := 1 to N do
    MoveVertical(ADirection, Extend);
end;

procedure TDocumentView.MoveToLineEdge(AEnd: Boolean; Extend: Boolean);
var
  C: TCaretPos;
  Line, Col: Integer;
  Ln: TLayoutLine;
  P: TLayoutParagraph;
begin
  EnsureLayout;
  C := FEditor.Caret;
  FLayout.CaretPoint(C.Paragraph, FEditor.TextColumnOf(C), Line);
  P := FLayout.Paragraphs[C.Paragraph];
  Ln := P.Lines[Line];
  if AEnd then
  begin
    Col := Ln.EndCol;
    if Line < High(P.Lines) then
      Dec(Col, Ln.TrailingSpaces);
    if Col < Ln.StartCol then
      Col := Ln.StartCol;
  end
  else
    Col := Ln.StartCol;
  FEditor.SetCaretAtTextColumn(C.Paragraph, Col, Extend);
end;

{ Up and down move by visual line and keep the horizontal position (within
  the column, so it carries from one column to the next). }
procedure TDocumentView.MoveVertical(ADelta: Integer; Extend: Boolean);
var
  C: TCaretPos;
  Line, TargetPara, TargetLine, TablePara, TableLine, Col: Integer;
  X: Double;
begin
  EnsureLayout;
  C := FEditor.Caret;
  X := FLayout.CaretPoint(C.Paragraph, FEditor.TextColumnOf(C), Line);
  X := X - FLayout.Paragraphs[C.Paragraph].Lines[Line].ColX;
  if FGoalX >= 0 then
    X := FGoalX;
  TargetPara := C.Paragraph;
  TargetLine := Line + ADelta;
  { In a table, up and down go to the row above or below.  TableVertical
    sets its out parameters even when it answers no, so it gets its own:
    given TargetPara and TargetLine, it wiped out the line computed above
    and Up and Down went nowhere outside tables. }
  if FLayout.TableVertical(C.Paragraph, Line, ADelta, TablePara, TableLine) then
  begin
    TargetPara := TablePara;
    TargetLine := TableLine;
  end
  else if TargetLine < 0 then
  begin
    Dec(TargetPara);
    if TargetPara < 0 then
    begin
      FEditor.SetCaretAtTextColumn(0, 0, Extend);
      Exit;
    end;
    TargetLine := High(FLayout.Paragraphs[TargetPara].Lines);
  end
  else if TargetLine > High(FLayout.Paragraphs[TargetPara].Lines) then
  begin
    Inc(TargetPara);
    if TargetPara >= FLayout.ParagraphCount then
    begin
      FEditor.MoveDocumentEnd(Extend);
      Exit;
    end;
    TargetLine := 0;
  end;
  Col := FLayout.ColumnAt(TargetPara, TargetLine,
    X + FLayout.Paragraphs[TargetPara].Lines[TargetLine].ColX);
  FKeepGoal := True;
  try
    FEditor.SetCaretAtTextColumn(TargetPara, Col, Extend);
  finally
    FKeepGoal := False;
  end;
  FGoalX := X;
end;

{ Left and right arrows move on screen: in right-to-left text that is
  backwards through the logical order. }
procedure TDocumentView.MoveVisual(ARight: Boolean; Extend: Boolean; AByWord: Boolean);
var
  C: TCaretPos;
  Col, Lvl: Integer;
  Backwards: Boolean;
begin
  EnsureLayout;
  C := FEditor.Caret;
  Col := FEditor.TextColumnOf(C);
  if Col > 0 then
    Lvl := FLayout.LevelAt(C.Paragraph, Col - 1)
  else
    Lvl := FLayout.LevelAt(C.Paragraph, 0);
  Backwards := Odd(Lvl) = ARight;     { right in RTL text, or left in LTR text }
  if Backwards then
    if AByWord then FEditor.MoveWordLeft(Extend) else FEditor.MoveLeft(Extend)
  else
    if AByWord then FEditor.MoveWordRight(Extend) else FEditor.MoveRight(Extend);
end;

function TDocumentView.PageAtDocY(ADocY: Integer): Integer;
var
  I: Integer;
begin
  Result := 0;
  for I := 0 to FLayout.PageCount - 1 do
    if ADocY >= FPageTops[I] - DeskMargin div 2 then
      Result := I;
end;

{ The logical page whose cell holds the point, or the nearest one. }
function TDocumentView.PageAtPoint(ADocX, ADocY: Integer): Integer;
var
  I, PW, PH, DX, DY: Integer;
  Best, D: Int64;
  G: TPageGeometry;
begin
  Result := 0;
  Best := High(Int64);
  for I := 0 to FLayout.PageCount - 1 do
  begin
    G := FLayout.PageGeometry(I);
    PW := Round(G.PageWidth);
    PH := Round(G.PageHeight);
    DX := 0;
    DY := 0;
    if ADocX < FOrgX[I] then DX := FOrgX[I] - ADocX
    else if ADocX > FOrgX[I] + PW then DX := ADocX - FOrgX[I] - PW;
    if ADocY < FOrgY[I] then DY := FOrgY[I] - ADocY
    else if ADocY > FOrgY[I] + PH then DY := ADocY - FOrgY[I] - PH;
    D := Int64(DX) * DX + Int64(DY) * DY;
    if D < Best then
    begin
      Best := D;
      Result := I;
      if D = 0 then
        Exit;
    end;
  end;
end;

function TDocumentView.PageCountForStatus: Integer;
begin
  Result := 1;
  if not HandleAllocated then
    Exit;
  EnsureLayout;
  Result := FLayout.PageCount;
end;

function TDocumentView.PageLayout: TDocumentLayout;
begin
  Result := nil;
  if not FPageMode then
    Exit;
  EnsureLayout;
  if FLayout.PageCount > 0 then
    Result := FLayout;
end;

function TDocumentView.PageLeft(APage: Integer): Integer;
var
  Base: Integer;
begin
  if FSheet then
  begin
    if APage < 0 then APage := 0;
    if APage > High(FOrgX) then APage := High(FOrgX);
    Exit(FOrgX[APage]);
  end;
  Base := ClientWidth;
  if FMaxPageWidth + 2 * DeskMargin > Base then
    Base := FMaxPageWidth + 2 * DeskMargin;
  Result := (Base - PageWidthOf(APage)) div 2;
end;

{ Top of a page's sheet in view coordinates (before scrolling). }
function TDocumentView.PageTop(APage: Integer): Integer;
begin
  if APage < 0 then APage := 0;
  if FSheet then
  begin
    if APage > High(FOrgY) then APage := High(FOrgY);
    Exit(FOrgY[APage]);
  end;
  if APage >= Length(FPageTops) then APage := High(FPageTops);
  Result := FPageTops[APage];
end;

function TDocumentView.PageWidthOf(APage: Integer): Integer;
begin
  Result := Round(FLayout.PageGeometry(APage).PageWidth);
end;

procedure TDocumentView.Paint;
var
  PI, I, C1, C2, Sy, Sx, Pg, FirstPg, LastPg, Y, OX: Integer;
  A, B: TCaretPos;
  Para: TLayoutParagraph;
  Ln: TLayoutLine;
  Rects: TRectDArray;
  CR, PageR: TRect;
  FA, FD: Double;
  G: TPageGeometry;
  Sheets, FirstSheet, LastSheet: Integer;
  Pic: TGraphic;
  Objs: TPageObjectArray;
  PO: Integer;
  Decor: TPageDecor;
  BI, BP, BL: Integer;
  BLay: TDocumentLayout;

  { One laid-out line whose top is at screen AY and whose layout is measured
    from screen x AOX (both before scrolling). }
  procedure DrawLn(const ALn: TLayoutLine; AOX, AY: Integer);
  var
    J: Integer;
    F: TLayoutFragment;
    FA, FD, MA, MD: Double;
    Pic: TGraphic;
    Leader: UnicodeString;
  begin
    if ALn.Marker <> '' then
    begin
      FMeasurer.ApplyFont(ALn.MarkerFont);
      FMeasurer.FontMetrics(ALn.MarkerFont, MA, MD);
      Canvas.TextOut(AOX + Round(ALn.MarkerX) - Sx,
        AY + Round(ALn.Ascent - MA) - Sy, U8(ALn.Marker));
    end;
    for J := 0 to High(ALn.Fragments) do
    begin
      F := ALn.Fragments[J];
      if F.Mark <> '' then
      begin
        FMeasurer.ApplyFont(F.MarkFont);
        FMeasurer.FontMetrics(F.MarkFont, MA, MD);
        Canvas.TextOut(AOX + Round(ALn.X + F.X) - Sx,
          AY + Round(ALn.Ascent - F.MarkRaise - MA) - Sy, U8(F.Mark));
        Continue;
      end;
      if F.Image <> nil then
      begin
        Pic := PictureFor(F.Image);
        if Pic <> nil then
          Canvas.StretchDraw(Rect(AOX + Round(ALn.X + F.X) - Sx,
            AY + Round(ALn.Ascent - F.ObjHeight) - Sy,
            AOX + Round(ALn.X + F.X + F.Width) - Sx, AY + Round(ALn.Ascent) - Sy), Pic);
        Continue;
      end;
      if F.Text = UnicodeString(WideChar(ObjectCharacter)) then
        Continue;
      if F.Text = #9 then
      begin
        if F.Leader then
        begin
          Leader := LeaderText(FMeasurer, F.Font, F.Width);
          FMeasurer.ApplyFont(F.Font);
          FMeasurer.FontMetrics(F.Font, FA, FD);
          Canvas.TextOut(AOX + Round(ALn.X + F.X + F.Width - FMeasurer.TextWidth(F.Font, Leader)) - Sx,
            AY + Round(ALn.Ascent - FA) - Sy, U8(Leader));
        end;
        Continue;                 { otherwise a tab is only space }
      end;
      FMeasurer.ApplyFont(F.Font);
      FMeasurer.FontMetrics(F.Font, FA, FD);
      Canvas.TextOut(AOX + Round(ALn.X + F.X) - Sx,
        AY + Round(ALn.Ascent - FA - F.RaiseBy) - Sy, U8(ScreenText(F.Text, F.Level)));
    end;
  end;

  { Ruled lines on page APage (0 without pages), measured from screen x
    AOX and from layout y ABaseY: each in its strokes, a table's as thin as
    the zoom allows. }
  procedure DrawRules(const ARules: TRuleArray; APage, AOX: Integer; ABaseY: Double);
  var
    RI, SI: Integer;
    St: TRuleStrokeArray;
    Y1, Y2: Integer;
  begin
    Canvas.Pen.Color := clBlack;
    for RI := 0 to High(ARules) do
    begin
      St := RuleStrokes(ARules[RI]);
      for SI := 0 to High(St) do
      begin
        if St[SI].Width <= 0 then
          Canvas.Pen.Width := Max(1, Round(FZoom))
        else
          Canvas.Pen.Width := Max(1, Round(St[SI].Width));
        case St[SI].Dash of
          rdDash: Canvas.Pen.Style := psDash;
          rdDot: Canvas.Pen.Style := psDot;
        else
          Canvas.Pen.Style := psSolid;
        end;
        { A vertical rule moves sideways by DY, a horizontal one down. }
        if ARules[RI].Y1 = ARules[RI].Y2 then
        begin
          Y1 := LineScreenY(APage, ABaseY + ARules[RI].Y1 + St[SI].DY) - Sy;
          Canvas.Line(AOX + Round(ARules[RI].X1) - Sx, Y1, AOX + Round(ARules[RI].X2) - Sx, Y1);
        end
        else
        begin
          Y1 := LineScreenY(APage, ABaseY + ARules[RI].Y1) - Sy;
          Y2 := LineScreenY(APage, ABaseY + ARules[RI].Y2) - Sy;
          Canvas.Line(AOX + Round(ARules[RI].X1 + St[SI].DY) - Sx, Y1,
            AOX + Round(ARules[RI].X2 + St[SI].DY) - Sx, Y2);
        end;
      end;
    end;
    Canvas.Pen.Style := psSolid;
    Canvas.Pen.Width := 1;
  end;

begin
  EnsureLayout;
  ClampScroll;
  Sy := FScrollY;
  Sx := FScrollX;
  VisiblePages(FirstPg, LastPg);
  Canvas.Brush.Color := Color;
  Canvas.FillRect(ClientRect);
  if FSheet then
  begin
    Sheets := Length(FSheetTops) - 1;
    FirstSheet := -1;
    LastSheet := -1;
    for I := 0 to Sheets - 1 do
      if (FSheetTops[I] + FSheetH + 4 > Sy) and (FSheetTops[I] < Sy + ClientHeight) then
      begin
        if FirstSheet < 0 then FirstSheet := I;
        LastSheet := I;
      end;
    if FirstSheet >= 0 then
      PaintSheetBackground(FirstSheet, LastSheet);
  end
  else if FPageMode then
  begin
    for Pg := FirstPg to LastPg do
    begin
      G := FLayout.PageGeometry(Pg);
      PageR := Rect(PageLeft(Pg) - Sx, PageTop(Pg) - Sy, PageLeft(Pg) + Round(G.PageWidth) - Sx,
        PageTop(Pg) + Round(G.PageHeight) - Sy);
      Canvas.Brush.Color := RGBToColor(150, 150, 155);
      Canvas.FillRect(Rect(PageR.Left + 3, PageR.Top + 3, PageR.Right + 3, PageR.Bottom + 3));
      Canvas.Brush.Color := PaperColor;
      Canvas.FillRect(PageR);
    end;
  end
  else
  begin
    Canvas.Brush.Color := PaperColor;
    Canvas.FillRect(ClientRect);
  end;

  { Page-anchored pictures lie under the text, on their page. }
  if FPageMode then
    for Pg := FirstPg to LastPg do
    begin
      Objs := FLayout.PageObjects(Pg);
      for PO := 0 to High(Objs) do
      begin
        Pic := PictureFor(Objs[PO].Image);
        if Pic <> nil then
          Canvas.StretchDraw(Rect(TextOriginX(Pg) + Round(Objs[PO].X) - Sx,
            LineScreenY(Pg, Objs[PO].Y) - Sy,
            TextOriginX(Pg) + Round(Objs[PO].X + Objs[PO].W) - Sx,
            LineScreenY(Pg, Objs[PO].Y + Objs[PO].H) - Sy), Pic);
      end;
    end;

  { Floating pictures, beside their text (in draft view too). }
  for Pg := FirstPg to LastPg do
  begin
    Objs := FLayout.FloatObjects(Pg);
    for PO := 0 to High(Objs) do
    begin
      Pic := PictureFor(Objs[PO].Image);
      if Pic <> nil then
        Canvas.StretchDraw(Rect(TextOriginX(Pg) + Round(Objs[PO].X) - Sx,
          LineScreenY(Pg, Objs[PO].Y) - Sy,
          TextOriginX(Pg) + Round(Objs[PO].X + Objs[PO].W) - Sx,
          LineScreenY(Pg, Objs[PO].Y + Objs[PO].H) - Sy), Pic);
    end;
  end;

  { The ruled lines of tables. }
  if FPageMode then
  begin
    for Pg := FirstPg to LastPg do
      DrawRules(FLayout.PageRules(Pg), Pg, TextOriginX(Pg), 0);
  end
  else
    DrawRules(FLayout.PageRules(0), 0, TextOriginX(0), 0);

  { Headers, footers and footnotes. }
  if FPageMode and not FSheet then
  begin
    Canvas.Brush.Style := bsClear;
    for Pg := FirstPg to LastPg do
    begin
      Decor := FLayout.PageDecor(Pg);
      OX := TextOriginX(Pg);
      DrawRules(SeparatorRules(Decor, Pg), Pg, OX, 0);
      for BI := 0 to High(Decor.Blocks) do
      begin
        BLay := Decor.Blocks[BI].Layout;
        { Its own tables' and horizontal lines. }
        DrawRules(BLay.PageRules(0), Pg, OX + Round(Decor.Blocks[BI].X), Decor.Blocks[BI].Y);
        for BP := 0 to BLay.ParagraphCount - 1 do
          for BL := 0 to High(BLay.Paragraphs[BP].Lines) do
            DrawLn(BLay.Paragraphs[BP].Lines[BL], OX + Round(Decor.Blocks[BI].X),
              LineScreenY(Pg, Decor.Blocks[BI].Y + BLay.Paragraphs[BP].Lines[BL].PageY));
        if Decor.Blocks[BI].Mark <> '' then
        begin
          FMeasurer.ApplyFont(Decor.Blocks[BI].MarkFont);
          FMeasurer.FontMetrics(Decor.Blocks[BI].MarkFont, FA, FD);
          Canvas.TextOut(OX - Sx, LineScreenY(Pg, Decor.Blocks[BI].MarkBaseline - FA) - Sy,
            U8(Decor.Blocks[BI].Mark));
        end;
      end;
      { The page number printed by page numbering codes, in the margin. }
      if Decor.HasNumber then
      begin
        FMeasurer.ApplyFont(Decor.NumberFont);
        FMeasurer.FontMetrics(Decor.NumberFont, FA, FD);
        Canvas.Font.Color := clBlack;
        Canvas.TextOut(OX + Round(Decor.NumberX) - Sx,
          LineScreenY(Pg, Decor.NumberBaseline - FA) - Sy, U8(Decor.NumberText));
      end;
      { Pleading paper's line numbers (its lines are drawn with the rules
        above). }
      if Length(Decor.PleadNums) > 0 then
      begin
        FMeasurer.ApplyFont(Decor.PleadFont);
        FMeasurer.FontMetrics(Decor.PleadFont, FA, FD);
        Canvas.Font.Color := clBlack;
        for BI := 0 to High(Decor.PleadNums) do
          Canvas.TextOut(OX + Round(Decor.PleadNums[BI].X) - Sx,
            LineScreenY(Pg, Decor.PleadNums[BI].Baseline - FA) - Sy, U8(Decor.PleadNums[BI].Text));
      end;
    end;
    Canvas.Brush.Style := bsSolid;
  end;

  if FEditor.HasSelection then
  begin
    FEditor.SelectionBounds(A, B);
    Canvas.Brush.Color := RGBToColor(173, 214, 255);
    for PI := A.Paragraph to B.Paragraph do
    begin
      Para := FLayout.Paragraphs[PI];
      if FPageMode and ((Para.LastPage < FirstPg) or (Para.FirstPage > LastPg)) then
        Continue;
      if PI = A.Paragraph then C1 := FEditor.TextColumnOf(A) else C1 := 0;
      if PI = B.Paragraph then C2 := FEditor.TextColumnOf(B) else C2 := Para.Cols;
      Rects := FLayout.SelectionRects(PI, C1, C2);
      for I := 0 to High(Rects) do
      begin
        Y := LineScreenY(Rects[I].Page, Rects[I].Y);
        OX := TextOriginX(Rects[I].Page);
        Canvas.FillRect(Rect(OX + Round(Rects[I].X) - Sx, Y - Sy,
          OX + Round(Rects[I].X + Rects[I].W) - Sx, Y + Round(Rects[I].H) - Sy));
      end;
    end;
  end;

  Canvas.Brush.Style := bsClear;
  for PI := 0 to FLayout.ParagraphCount - 1 do
  begin
    Para := FLayout.Paragraphs[PI];
    if FPageMode then
    begin
      if Para.LastPage < FirstPg then Continue;
      if Para.FirstPage > LastPg then Break;
    end
    else if (MarginY + Para.Top + Para.Height - Sy < 0) then
      Continue
    else if MarginY + Para.Top - Sy > ClientHeight then
      Continue;          { (not Break: table cells stand side by side) }
    for I := 0 to High(Para.Lines) do
    begin
      Ln := Para.Lines[I];
      if FPageMode and ((Ln.Page < FirstPg) or (Ln.Page > LastPg)) then
        Continue;
      Y := LineScreenY(Ln.Page, Ln.PageY);
      if (Y + Ln.Height - Sy < 0) or (Y - Sy > ClientHeight) then
        Continue;
      OX := TextOriginX(Ln.Page);
      DrawLn(Ln, OX, Y);
    end;
  end;
  Canvas.Brush.Style := bsSolid;

  if ShowCaret then
  begin
    CaretRect(CR);
    Canvas.Brush.Color := clBlack;
    Canvas.FillRect(Rect(CR.Left - Sx, CR.Top - Sy, CR.Right - Sx, CR.Bottom - Sy));
  end;
end;

{ The gray sheets with the labels as white cells: white is where text goes. }
procedure TDocumentView.PaintSheetBackground(AFirstSheet, ALastSheet: Integer);
var
  Form: TSheetForm;
  U: Double;
  CC, S, C, P, CX, CY, CW, CH: Integer;
  R: TRect;
begin
  Form := FEditor.Document.Sheet;
  U := Canvas.Font.PixelsPerInch / 72 * FZoom;
  CC := SheetCellCount(Form);
  CW := Round(Form.CellWidth * U);
  CH := Round(Form.CellHeight * U);
  for S := AFirstSheet to ALastSheet do
  begin
    R := Rect(FSheetLeft - FScrollX, FSheetTops[S] - FScrollY,
      FSheetLeft + FSheetW - FScrollX, FSheetTops[S] + FSheetH - FScrollY);
    Canvas.Brush.Color := RGBToColor(150, 150, 155);
    Canvas.FillRect(Rect(R.Left + 3, R.Top + 3, R.Right + 3, R.Bottom + 3));
    Canvas.Brush.Color := RGBToColor(184, 184, 190);
    Canvas.FillRect(R);
    for C := 0 to CC - 1 do
    begin
      P := S * CC + C;
      CX := R.Left + Round(Form.Cells[C].X * U);
      CY := R.Top + Round(Form.Cells[C].Y * U);
      Canvas.Pen.Style := psSolid;
      if P < FLayout.PageCount then
      begin
        Canvas.Pen.Color := RGBToColor(120, 120, 126);
        Canvas.Brush.Color := PaperColor;
      end
      else
      begin
        Canvas.Pen.Color := RGBToColor(160, 160, 166);
        Canvas.Brush.Color := RGBToColor(200, 200, 206);
      end;
      Canvas.Rectangle(CX, CY, CX + CW + 1, CY + CH + 1);
      if Form.Cells[C].Name <> '' then
      begin
        Canvas.Brush.Style := bsClear;
        Canvas.Font.Name := 'Sans';
        Canvas.Font.Size := ScaledPt(8);
        Canvas.Font.Style := [];
        Canvas.Font.Color := RGBToColor(70, 70, 78);
        Canvas.TextOut(CX, CY - Canvas.TextHeight('Hg') - 1, UTF8Encode(Form.Cells[C].Name));
        Canvas.Brush.Style := bsSolid;
      end;
    end;
  end;
end;

procedure TDocumentView.ParagraphPages(AFirst, ALast: Integer; out AFrom, ATill: Integer);
begin
  AFrom := 0;
  ATill := 0;
  if not HandleAllocated then
    Exit;
  EnsureLayout;
  with FLayout.Paragraphs[AFirst] do
    if Length(Lines) > 0 then
      AFrom := Lines[0].Page;
  with FLayout.Paragraphs[ALast] do
    if Length(Lines) > 0 then
      ATill := Lines[High(Lines)].Page;
end;

function TDocumentView.PictureFor(const AImage: IWpImage): TGraphic;
var
  Key: string;
  At: Integer;
  M: TMemoryStream;
  MOwner: specialize TOwned<TMemoryStream>;
  G: TGraphic;
begin
  Key := IntToStr(AImage.UniqueID);
  At := FPictures.IndexOf(Key);
  if At >= 0 then
    Exit(TGraphic(FPictures.Objects[At]));
  if AImage.Format = ifPng then
    G := TPortableNetworkGraphic.Create
  else
    G := TJPEGImage.Create;
  M := MOwner.Own(TMemoryStream.Create);
  if Length(AImage.Data) > 0 then
    M.WriteBuffer(AImage.Data[0], Length(AImage.Data));
  M.Position := 0;
  try
    G.LoadFromStream(M);
  except
    FreeAndNil(G);
  end;
  FPictures.AddObject(Key, G);
  Result := G;
end;

procedure TDocumentView.PlaceCaretAt(X, Y: Integer; Extend: Boolean);
var
  PI, Col: Integer;
begin
  TextPositionAt(X, Y, PI, Col);
  FEditor.SetCaretAtTextColumn(PI, Col, Extend);
end;

{ Positions of the sheets and of every logical page (label) on them. }
procedure TDocumentView.PlaceSheets;
var
  Form: TSheetForm;
  U: Double;
  CC, Sheets, S, C, P, Base: Integer;
begin
  Form := FEditor.Document.Sheet;
  U := Canvas.Font.PixelsPerInch / 72 * FZoom;
  CC := SheetCellCount(Form);
  FSheetW := Round(Form.SheetWidth * U);
  FSheetH := Round(Form.SheetHeight * U);
  Sheets := SheetsForPages(Form, FLayout.PageCount);
  Base := ClientWidth;
  if FSheetW + 2 * DeskMargin > Base then
    Base := FSheetW + 2 * DeskMargin;
  FSheetLeft := (Base - FSheetW) div 2;
  FMaxPageWidth := FSheetW;
  FSheetTops := nil;
  SetLength(FSheetTops, Sheets + 1);
  for S := 0 to Sheets do
    FSheetTops[S] := DeskMargin + S * (FSheetH + DeskMargin);
  FOrgX := nil;
  FOrgY := nil;
  SetLength(FOrgX, FLayout.PageCount + 1);
  SetLength(FOrgY, FLayout.PageCount + 1);
  for P := 0 to FLayout.PageCount do
  begin
    S := P div CC;
    C := P mod CC;
    if S > Sheets then
      S := Sheets;
    FOrgX[P] := FSheetLeft + Round(Form.Cells[C].X * U);
    FOrgY[P] := FSheetTops[S] + Round(Form.Cells[C].Y * U);
  end;
end;

procedure TDocumentView.Resize;
begin
  inherited Resize;
  FDirty := True;          { the layout only works again if the width changed }
  Invalidate;
  ClampScroll;             { a wider window may need less scrolling, or none }
end;

procedure TDocumentView.SetFitWidth(AValue: Boolean);
begin
  if FFitWidth = AValue then
    Exit;
  FFitWidth := AValue;
  FDirty := True;
  Invalidate;
  if Assigned(FOnZoomChanged) then
    FOnZoomChanged(Self);
end;

procedure TDocumentView.SetPageMode(AValue: Boolean);
begin
  if FPageMode = AValue then
    Exit;
  FPageMode := AValue;
  FDirty := True;
  FScrollX := 0;
  FScrollY := 0;
  Invalidate;
  SyncScrollBars;
end;

procedure TDocumentView.SetShaded(AValue: Boolean);
begin
  if FShaded = AValue then
    Exit;
  FShaded := AValue;
  Invalidate;
end;

{ Changes the zoom and keeps the document point under (AnchorX, AnchorY) in
  place as far as possible. }
procedure TDocumentView.SetZoomAt(ANew: Double; AnchorX, AnchorY: Integer);
var
  Ratio: Double;
begin
  if ANew < 0.25 then ANew := 0.25;
  if ANew > 5.0 then ANew := 5.0;
  { Snap to exactly 100% when close, so it is easy to come back. }
  if Abs(ANew - 1.0) < 0.04 then
    ANew := 1.0;
  FFitWidth := False;            { zoomed by hand }
  if Abs(ANew - FZoom) < 1e-6 then
  begin
    if Assigned(FOnZoomChanged) then
      FOnZoomChanged(Self);
    Exit;
  end;
  Ratio := ANew / FZoom;
  FScrollX := Round((FScrollX + AnchorX) * Ratio) - AnchorX;
  FScrollY := Round((FScrollY + AnchorY) * Ratio) - AnchorY;
  FZoom := ANew;
  FDirty := True;
  ClampScroll;
  Invalidate;
  if Assigned(FOnZoomChanged) then
    FOnZoomChanged(Self);
end;

procedure TDocumentView.SetZoomPercent(APercent: Integer);
begin
  SetZoomAt(APercent / 100, 0, 0);
end;

{ Left edge of the text area of a page (before scrolling). }
function TDocumentView.TextOriginX(APage: Integer): Integer;
begin
  if FPageMode then
    Result := PageLeft(APage) + Round(FLayout.PageGeometry(APage).MarginLeft)
  else
    Result := MarginX;
end;

procedure TDocumentView.TextPositionAt(X, Y: Integer; out AParagraph, AColumn: Integer);
var
  PI, Line, Pg: Integer;
  Doc: Integer;
  LocalY: Double;
begin
  EnsureLayout;
  Doc := Y + FScrollY;
  if FSheet then
  begin
    Pg := PageAtPoint(X + FScrollX, Doc);
    LocalY := Doc - PageTop(Pg) - FLayout.PageGeometry(Pg).MarginTop;
  end
  else if FPageMode then
  begin
    Pg := PageAtDocY(Doc);
    LocalY := Doc - PageTop(Pg) - FLayout.PageGeometry(Pg).MarginTop;
  end
  else
  begin
    Pg := 0;
    LocalY := Doc - MarginY;
  end;
  FLayout.LineAtPoint(Pg, X + FScrollX - TextOriginX(Pg), LocalY, PI, Line);
  Pg := FLayout.Paragraphs[PI].Lines[Line].Page;
  AParagraph := PI;
  AColumn := FLayout.ColumnAt(PI, Line, X + FScrollX - TextOriginX(Pg));
end;

procedure TDocumentView.VisiblePages(out AFirst, ALast: Integer);
var
  I: Integer;
begin
  AFirst := 0;
  ALast := 0;
  if not FPageMode then
    Exit;
  AFirst := FLayout.PageCount - 1;
  ALast := 0;
  if FSheet then
  begin
    for I := 0 to FLayout.PageCount - 1 do
      if (FOrgY[I] + Round(FLayout.PageGeometry(I).PageHeight) > FScrollY) and
        (FOrgY[I] < FScrollY + ClientHeight) then
      begin
        if I < AFirst then AFirst := I;
        if I > ALast then ALast := I;
      end;
    if AFirst > ALast then
    begin
      AFirst := 0;
      ALast := 0;
    end;
    Exit;
  end;
  for I := 0 to FLayout.PageCount - 1 do
    if (FPageTops[I + 1] > FScrollY) and (FPageTops[I] < FScrollY + ClientHeight) then
    begin
      if I < AFirst then AFirst := I;
      if I > ALast then ALast := I;
    end;
  if AFirst > ALast then
  begin
    AFirst := 0;
    ALast := 0;
  end;
end;

function TDocumentView.WindowTextWidth: Integer;
begin
  Result := ClientWidth - 2 * MarginX;
  if Result < 80 then
    Result := 80;
end;

procedure TDocumentView.ZoomIn;
begin
  SetZoomAt(FZoom * 1.1, ClientWidth div 2, ClientHeight div 2);
end;

procedure TDocumentView.ZoomOut;
begin
  SetZoomAt(FZoom / 1.1, ClientWidth div 2, ClientHeight div 2);
end;

procedure TDocumentView.ZoomReset;
begin
  SetZoomAt(1.0, ClientWidth div 2, ClientHeight div 2);
end;

destructor TDocumentView.Destroy;
var
  I: Integer;
begin
  for I := 0 to FPictures.Count - 1 do
    FPictures.Objects[I].Free;
  FPictures.Free;
  FLayout.Free;
  FMeasurer.Free;
  inherited Destroy;
end;

{ The element index of the AIndex'th footnote (or endnote) code in a
  paragraph, from 0; -1 if there is none. }
function NoteElementOf(P: TParagraph; AIndex: Integer; AEndnote: Boolean): Integer;
var
  EI, N: Integer;
begin
  N := 0;
  for EI := 0 to P.Count - 1 do
    if (P[EI].Kind = ikFootnote) and (TFootnoteElement(P[EI]).Endnote = AEndnote) then
    begin
      if N = AIndex then
        Exit(EI);
      Inc(N);
    end;
  Result := -1;
end;

function TDocumentView.NoteAt(X, Y: Integer; out AParagraph, AElement: Integer): Boolean;
const
  Slack = 3;                     { pixels of grace around a note's number }
var
  Doc, Pg, PI, Line, L0, L1, EI, Col, BI: Integer;
  LocalX, LocalY, X0, X1, BY: Double;
  Decor: TPageDecor;
  P: TParagraph;
  B: TDecorBlock;
begin
  Result := False;
  AParagraph := -1;
  AElement := -1;
  EnsureLayout;
  if (FLayout = nil) or (FLayout.ParagraphCount = 0) then
    Exit;
  Doc := Y + FScrollY;
  if FPageMode or FSheet then
  begin
    if FSheet then
      Pg := PageAtPoint(X + FScrollX, Doc)
    else
      Pg := PageAtDocY(Doc);
    LocalY := Doc - PageTop(Pg) - FLayout.PageGeometry(Pg).MarginTop;
    { A note's text at the foot of the page, or an endnote. }
    LocalX := X + FScrollX - TextOriginX(Pg);
    Decor := FLayout.PageDecor(Pg);
    for BI := 0 to High(Decor.Blocks) do
    begin
      B := Decor.Blocks[BI];
      if (B.NotePara < 0) or (B.NotePara >= FEditor.Document.ParagraphCount) then
        Continue;
      BY := B.Y;
      if (LocalY >= BY) and (LocalY <= BY + B.Layout.TotalHeight) and
        (LocalX >= -Slack) and (LocalX <= FLayout.PageGeometry(Pg).TextWidth + Slack) then
      begin
        AParagraph := B.NotePara;
        AElement := NoteElementOf(FEditor.Document.Paragraphs[B.NotePara], B.NoteIndex, B.Endnote);
        Exit(AElement >= 0);
      end;
    end;
  end
  else
  begin
    Pg := 0;
    LocalY := Doc - MarginY;
  end;
  { A note's number in the text: the object character after its code. }
  FLayout.LineAtPoint(Pg, X + FScrollX - TextOriginX(Pg), LocalY, PI, Line);
  if (PI < 0) or (PI >= FEditor.Document.ParagraphCount) then
    Exit;
  Pg := FLayout.Paragraphs[PI].Lines[Line].Page;
  LocalX := X + FScrollX - TextOriginX(Pg);
  P := FEditor.Document.Paragraphs[PI];
  Col := 0;
  for EI := 0 to P.Count - 1 do
  begin
    if P[EI].Kind = ikFootnote then
    begin
      X0 := FLayout.CaretPoint(PI, Col, L0);
      X1 := FLayout.CaretPoint(PI, Col + 1, L1);
      if (L0 = Line) and (L1 <> Line) then
        X1 := X0 + 12 * FMeasurer.PixelsPerPoint
      else if (L1 = Line) and (L0 <> Line) then
      begin
        X0 := X1 - 12 * FMeasurer.PixelsPerPoint;
        L0 := Line;
      end;
      if (L0 = Line) and (LocalX >= Min(X0, X1) - Slack) and (LocalX <= Max(X0, X1) + Slack) then
      begin
        AParagraph := PI;
        AElement := EI;
        Exit(True);
      end;
    end
    else if P[EI].Kind = ikText then
      Inc(Col, CodePointLength(TTextElement(P[EI]).Text));
  end;
end;

{ ---- TRevealView ---- }

constructor TRevealView.Create(AOwner: TComponent; AEditor: TEditor);
begin
  inherited Create(AOwner, AEditor, cmCodes);
  FDirty := True;
  FGoalX := -1;
  Color := RGBToColor(246, 246, 240);
end;

{ Lays the paragraphs out as wrapped lines.  A line may break after a space,
  tab or hyphen and on either side of a code; a run with no such place that
  is wider than the pane breaks between characters.  Spaces at the end of a
  line may hang past the edge, as in the page view.

  The lines are broken in the stored order, then each is shown in visual
  order by the bidi algorithm, as on the page: Hebrew reads right to left,
  and a right-to-left paragraph starts at the right edge, its [PARA] at
  the left. }
procedure TRevealView.BuildLayout;
var
  Doc: TDocument;
  PI, EI, J, N, MaxX, Y, VisCount: Integer;
  K, X, Line, LineStart, LastBreak: Integer;
  PrevBreakAfter, PrevIsCode: Boolean;
  P: TParagraph;
  E: TInlineElement;
  Row: TRevealRow;
  Txt, Ch: UnicodeString;
  Lbl: UnicodeString;
  State: TFormattingState;

  procedure PlaceItem(W, AElement: Integer; IsCode, IsSpace, BreakAfter: Boolean);
  var
    I, Shift: Integer;
  begin
    if (K > LineStart) and (PrevBreakAfter or PrevIsCode or IsCode) then
      LastBreak := K;
    if (X + W > MaxX) and (K > LineStart) and not IsSpace then
    begin
      if (LastBreak > LineStart) and (LastBreak < K) then
      begin
        { Carry the end of the line, from the last break, down. }
        Shift := Row.ItemX[LastBreak] - MarginX;
        Inc(Line);
        for I := LastBreak to K - 1 do
        begin
          Dec(Row.ItemX[I], Shift);
          Row.ItemLine[I] := Line;
        end;
        Dec(X, Shift);
        LineStart := LastBreak;
      end;
      if X + W > MaxX then
      begin
        Inc(Line);
        X := MarginX;
        LineStart := K;
      end;
      LastBreak := -1;
    end;
    Row.ItemX[K] := X;
    Row.ItemW[K] := W;
    Row.ItemLine[K] := Line;
    Row.ItemElement[K] := AElement;
    Row.ItemIsCode[K] := IsCode;
    Row.ItemIsSpace[K] := IsSpace;
    Inc(X, W);
    PrevBreakAfter := BreakAfter;
    PrevIsCode := IsCode;
    Inc(K);
  end;

  { Each line's items from the left in visual order, or for a
    right-to-left paragraph from the right. }
  procedure OrderLines;
  var
    First, Last, Q, I, XX: Integer;
    LineLevels: TByteDynArray;
    Order: TIntegerDynArray;
  begin
    LineLevels := nil;
    First := 0;
    while First < N do
    begin
      Last := First;
      while (Last + 1 < N) and (Row.ItemLine[Last + 1] = Row.ItemLine[First]) do
        Inc(Last);
      SetLength(LineLevels, Last - First + 1);
      for Q := 0 to Last - First do
        LineLevels[Q] := Row.ItemLevel[First + Q];
      Order := VisualOrder(LineLevels);
      if Row.RTL then
      begin
        XX := MaxX;
        for Q := Last - First downto 0 do
        begin
          I := First + Order[Q];
          Dec(XX, Row.ItemW[I]);
          Row.ItemX[I] := XX;
        end;
      end
      else
      begin
        XX := MarginX;
        for Q := 0 to Last - First do
        begin
          I := First + Order[Q];
          Row.ItemX[I] := XX;
          Inc(XX, Row.ItemW[I]);
        end;
      end;
      First := Last + 1;
    end;
  end;

begin
  Doc := FEditor.Document;
  State := DefaultFormattingState(Doc.Defaults);
  SetBaseFont;
  FRowHeight := Canvas.TextHeight('Hg') + 10;
  MaxX := ClientWidth - MarginX;
  if MaxX < MarginX + 160 then
    MaxX := MarginX + 160;
  SetLength(FRows, Doc.ParagraphCount);
  SetLength(FVisPara, 0);
  VisCount := 0;
  Y := MarginY;
  for PI := 0 to Doc.ParagraphCount - 1 do
  begin
    P := Doc.Paragraphs[PI];
    N := Doc.SlotCount(PI);
    Row.ItemX := nil;
    Row.ItemW := nil;
    Row.ItemLine := nil;
    Row.ItemElement := nil;
    Row.ItemIsCode := nil;
    Row.ItemIsSpace := nil;
    Row.RTL := RevealParagraphRTL(P, State);
    EndParagraph(State);
    Row.ItemLevel := RevealSlotLevels(P, Row.RTL);
    SetLength(Row.ItemX, N);
    SetLength(Row.ItemW, N);
    SetLength(Row.ItemLine, N);
    SetLength(Row.ItemElement, N);
    SetLength(Row.ItemIsCode, N);
    SetLength(Row.ItemIsSpace, N);
    K := 0;
    X := MarginX;
    Line := 0;
    LineStart := 0;
    LastBreak := -1;
    PrevBreakAfter := False;
    PrevIsCode := False;
    for EI := 0 to P.Count - 1 do
    begin
      E := P[EI];
      if E.Kind = ikText then
      begin
        Txt := TTextElement(E).Text;
        for J := 0 to CodePointLength(Txt) - 1 do
        begin
          Ch := CopyCodePoints(Txt, J, 1);
          { A hard space or hyphen, or a soft hyphen, is shown as a small
            label, since it would look like an ordinary character. }
          Lbl := SpecialCharLabel(Ord(Ch[1]));
          if Lbl <> '' then
            PlaceItem(Canvas.TextWidth(U8(Lbl)) + 12, EI, False, False, False)
          else
            PlaceItem(Canvas.TextWidth(U8(Ch)), EI, False, Ch = ' ',
              (Ch = ' ') or (Ch = #9) or (Ch = '-'));
        end;
      end
      else
        PlaceItem(Canvas.TextWidth(U8(E.CodeLabel)) + 12, EI, True, False, True);
    end;
    Row.EndChipW := Canvas.TextWidth(U8(RevealParagraphEnd)) + 10;
    if (K > LineStart) and (X + 2 + Row.EndChipW > MaxX) then
    begin
      Inc(Line);
      X := MarginX;
    end;
    Row.EndLine := Line;
    OrderLines;
    if Row.RTL then
    begin
      { The end goes left of the last line's leftmost item. }
      Row.EndSlotX := MaxX;
      for J := 0 to N - 1 do
        if Row.ItemLine[J] = Line then
          Row.EndSlotX := Min(Row.EndSlotX, Row.ItemX[J]);
      Row.EndChipX := Row.EndSlotX - 2 - Row.EndChipW;
    end
    else
    begin
      Row.EndSlotX := X;
      Row.EndChipX := X + 2;
    end;
    Row.LineCount := Line + 1;
    Row.Top := Y;
    Row.FirstVis := VisCount;
    SetLength(FVisPara, VisCount + Row.LineCount);
    for J := 0 to Row.LineCount - 1 do
      FVisPara[VisCount + J] := PI;
    Inc(VisCount, Row.LineCount);
    Inc(Y, Row.LineCount * FRowHeight);
    FRows[PI] := Row;
  end;
  FTotalHeight := Y + MarginY;
  FDirty := False;
end;

procedure TRevealView.CaretChanged;
begin
  if not FKeepGoal then
    FGoalX := -1;
  inherited CaretChanged;
end;

procedure TRevealView.CaretRect(out R: TRect);
var
  C: TCaretPos;
  X, Line, Y: Integer;
begin
  if FDirty then BuildLayout;
  C := FEditor.Caret;
  SlotPos(FRows[C.Paragraph], C.Slot, X, Line);
  Y := FRows[C.Paragraph].Top + Line * FRowHeight;
  R := Rect(X, Y, X + 2, Y + FRowHeight);
end;

function TRevealView.ChipColor(E: TInlineElement): TColor;
begin
  case E.Kind of
    ikToggle: Result := RGBToColor(52, 101, 164);
    ikFontFamily, ikFontSize: Result := RGBToColor(78, 154, 6);
    ikLanguage, ikDirection: Result := RGBToColor(117, 80, 123);
    ikAlignment, ikIndent, ikSpacing, ikLineHeight, ikTabSet, ikList:
      Result := RGBToColor(17, 125, 130);
    ikPageSetup, ikColumns, ikPleading: Result := RGBToColor(143, 89, 2);
    ikPageBreak, ikColumnBreak, ikHorzLine: Result := RGBToColor(164, 0, 0);
    ikImage: Result := RGBToColor(193, 125, 17);
    ikHeaderFooter, ikFootnote, ikPageNumber, ikEndnotePlace: Result := RGBToColor(92, 53, 102);
    ikStyle: Result := RGBToColor(173, 33, 115);
  else
    Result := RGBToColor(136, 138, 133);
  end;
end;

function TRevealView.CodeAt(X, Y: Integer; out AParagraph, AItem, AElement: Integer): Boolean;
var
  V, Line, I: Integer;
begin
  Result := False;
  AParagraph := -1;
  AItem := -1;
  AElement := -1;
  if FDirty then BuildLayout;
  if Length(FVisPara) = 0 then
    Exit;
  V := VisAtY(Y + FScrollY);
  AParagraph := FVisPara[V];
  Line := V - FRows[AParagraph].FirstVis;
  with FRows[AParagraph] do
    for I := 0 to High(ItemIsCode) do
      if ItemIsCode[I] and (ItemLine[I] = Line) and (X >= ItemX[I]) and
        (X < ItemX[I] + ItemW[I]) then
      begin
        AItem := I;
        AElement := ItemElement[I];
        Exit(True);
      end;
end;

function TRevealView.CodeAtCaret(out AParagraph, AItem, AElement: Integer): Boolean;
var
  C: TCaretPos;
begin
  Result := False;
  AItem := -1;
  AElement := -1;
  if FDirty then BuildLayout;
  C := FEditor.Caret;
  AParagraph := C.Paragraph;
  if (C.Paragraph < 0) or (C.Paragraph > High(FRows)) then
    Exit;
  with FRows[C.Paragraph] do
    if (C.Slot >= 0) and (C.Slot <= High(ItemIsCode)) and ItemIsCode[C.Slot] then
    begin
      AItem := C.Slot;
      AElement := ItemElement[C.Slot];
      Result := True;
    end;
end;

function TRevealView.ContentHeight: Integer;
begin
  if FDirty then BuildLayout;
  Result := FTotalHeight;
end;

{ The lines wrap to the pane, so there is never anything to scroll to
  sideways. }
function TRevealView.ContentWidth: Integer;
begin
  Result := ClientWidth;
end;

procedure TRevealView.DblClick;
var
  Pt: TPoint;
  PI, Item, Element: Integer;
begin
  inherited DblClick;
  Pt := ScreenToClient(Mouse.CursorPos);
  if CodeAt(Pt.X, Pt.Y, PI, Item, Element) and Assigned(FOnEditCode) then
    FOnEditCode(Self, PI, Element);
end;

procedure TRevealView.DocumentChanged;
begin
  FDirty := True;
  inherited DocumentChanged;
end;

procedure TRevealView.KeyDown(var Key: Word; Shift: TShiftState);
var
  Extend, Ctrl: Boolean;
  N: Integer;
begin
  TranslateEditingKey(Key, Shift);
  Extend := ssShift in Shift;
  Ctrl := ssCtrl in Shift;
  FEditor.Mode := cmCodes;
  N := 1;
  if FRowHeight > 0 then
    N := Max(1, ClientHeight div FRowHeight - 1);
  case Key of
    VK_UP: if not Ctrl then begin MoveVertical(-1, Extend); Key := 0; end;
    VK_DOWN: if not Ctrl then begin MoveVertical(1, Extend); Key := 0; end;
    VK_PRIOR: begin MoveVertical(-N, Extend); Key := 0; end;
    VK_NEXT: begin MoveVertical(N, Extend); Key := 0; end;
    VK_HOME: if not Ctrl then begin MoveToLineEdge(False, Extend); Key := 0; end;
    VK_END: if not Ctrl then begin MoveToLineEdge(True, Extend); Key := 0; end;
    VK_LEFT: begin MoveVisual(False, Extend, Ctrl); Key := 0; end;
    VK_RIGHT: begin MoveVisual(True, Extend, Ctrl); Key := 0; end;
  end;
  if Key <> 0 then
    inherited KeyDown(Key, Shift);
end;

{ A right click moves the caret to the point, unless it falls inside the
  selection, which stays for the menu's Cut and Copy.  On a code chip the
  caret goes just before the code, where Delete would remove it. }
procedure TRevealView.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  A, B, C: TCaretPos;
  V, PI, Item, Element: Integer;
begin
  if Button <> mbRight then
  begin
    inherited MouseDown(Button, Shift, X, Y);
    Exit;
  end;
  if not Focused and CanFocus then
    SetFocus;
  FEditor.Mode := FViewMode;
  if FDirty then BuildLayout;
  if Length(FVisPara) = 0 then
    Exit;
  if CodeAt(X, Y, PI, Item, Element) then
  begin
    C.Paragraph := PI;
    C.Slot := Item;
  end
  else
  begin
    V := VisAtY(Y + FScrollY);
    C.Paragraph := FVisPara[V];
    C.Slot := NearestSlot(FRows[C.Paragraph], V - FRows[C.Paragraph].FirstVis, X);
  end;
  if FEditor.HasSelection then
  begin
    FEditor.SelectionBounds(A, B);
    if ((C.Paragraph > A.Paragraph) or ((C.Paragraph = A.Paragraph) and (C.Slot >= A.Slot))) and
      ((C.Paragraph < B.Paragraph) or ((C.Paragraph = B.Paragraph) and (C.Slot <= B.Slot))) then
      Exit;
  end;
  FEditor.SetCaret(C.Paragraph, C.Slot, False);
end;

{ Home and End go to the start and end of the line; the end of a wrapped
  line is before the spaces it ends with. }
procedure TRevealView.MoveToLineEdge(AEnd: Boolean; Extend: Boolean);
var
  C: TCaretPos;
  X, Line, I, First, S: Integer;
  R: TRevealRow;
begin
  if FDirty then BuildLayout;
  C := FEditor.Caret;
  R := FRows[C.Paragraph];
  SlotPos(R, C.Slot, X, Line);
  First := -1;
  S := Length(R.ItemX);
  for I := 0 to High(R.ItemX) do
    if R.ItemLine[I] = Line then
    begin
      if First < 0 then First := I;
      S := I + 1;
    end
    else if R.ItemLine[I] > Line then
      Break;
  if not AEnd then
  begin
    if First >= 0 then S := First else S := Length(R.ItemX);
  end
  else if Line = R.EndLine then
    S := Length(R.ItemX)
  else
    while (S > First + 1) and R.ItemIsSpace[S - 1] do
      Dec(S);
  FEditor.SetCaret(C.Paragraph, S, Extend);
end;

{ Up and down move by line, wrapped lines included, and keep the horizontal
  position. }
procedure TRevealView.MoveVertical(ADelta: Integer; Extend: Boolean);
var
  C: TCaretPos;
  X, Line, V, PI: Integer;
begin
  if FDirty then BuildLayout;
  C := FEditor.Caret;
  SlotPos(FRows[C.Paragraph], C.Slot, X, Line);
  if FGoalX >= 0 then
    X := FGoalX;
  V := FRows[C.Paragraph].FirstVis + Line + ADelta;
  if V < 0 then
  begin
    FEditor.SetCaret(0, 0, Extend);
    Exit;
  end;
  if V > High(FVisPara) then
  begin
    FEditor.MoveDocumentEnd(Extend);
    Exit;
  end;
  PI := FVisPara[V];
  FKeepGoal := True;
  try
    FEditor.SetCaret(PI, NearestSlot(FRows[PI], V - FRows[PI].FirstVis, X), Extend);
  finally
    FKeepGoal := False;
  end;
  FGoalX := X;
end;

{ Left and Right move the way the arrow points: in text running right to
  left, Left goes on through the text and Right goes back, as on the page. }
procedure TRevealView.MoveVisual(ARight: Boolean; Extend: Boolean; AByWord: Boolean);
var
  C: TCaretPos;
  Lvl: Integer;
begin
  if FDirty then BuildLayout;
  C := FEditor.Caret;
  with FRows[C.Paragraph] do
    if (C.Slot > 0) and (C.Slot <= Length(ItemLevel)) then
      Lvl := ItemLevel[C.Slot - 1]
    else if Length(ItemLevel) > 0 then
      Lvl := ItemLevel[0]
    else
      Lvl := Ord(RTL);
  if Odd(Lvl) = ARight then
    if AByWord then FEditor.MoveWordLeft(Extend) else FEditor.MoveLeft(Extend)
  else
    if AByWord then FEditor.MoveWordRight(Extend) else FEditor.MoveRight(Extend);
end;

{ The slot nearest AX on a line of the paragraph.  The trailing edge of a
  line's last item counts too: it is the slot that starts the next line.
  An item running right to left has its leading edge on the right. }
function TRevealView.NearestSlot(const R: TRevealRow; ALine, AX: Integer): Integer;
var
  I, BestD: Integer;

  procedure Consider(AtX, ASlot: Integer);
  begin
    if Abs(AtX - AX) < BestD then
    begin
      BestD := Abs(AtX - AX);
      Result := ASlot;
    end;
  end;

begin
  Result := Length(R.ItemX);
  BestD := MaxInt;
  for I := 0 to High(R.ItemX) do
    if R.ItemLine[I] = ALine then
    begin
      if Odd(R.ItemLevel[I]) then
      begin
        Consider(R.ItemX[I] + R.ItemW[I], I);
        Consider(R.ItemX[I], I + 1);
      end
      else
      begin
        Consider(R.ItemX[I], I);
        Consider(R.ItemX[I] + R.ItemW[I], I + 1);
      end;
    end
    else if R.ItemLine[I] > ALine then
      Break;
  if R.EndLine = ALine then
    Consider(R.EndSlotX, Length(R.ItemX));
end;

procedure TRevealView.Paint;
var
  Doc: TDocument;
  PI, EI, K, J, S1, S2, YT, YL: Integer;
  A, B: TCaretPos;
  HasSel: Boolean;
  P: TParagraph;
  E: TInlineElement;
  Row: TRevealRow;
  Txt, Ch: UnicodeString;
  CPs: TCardinalDynArray;
  Lbl: string;
  SpecialLbl: UnicodeString;
  CR: TRect;
  Chip: TRect;
begin
  if FDirty then BuildLayout;
  ClampScroll;
  Doc := FEditor.Document;
  SetBaseFont;
  Canvas.Brush.Color := Color;
  Canvas.FillRect(ClientRect);
  HasSel := FEditor.HasSelection;
  A := FEditor.Caret;
  B := A;
  if HasSel then
    FEditor.SelectionBounds(A, B);

  for PI := 0 to Doc.ParagraphCount - 1 do
  begin
    Row := FRows[PI];
    YT := Row.Top - FScrollY;
    if (YT + Row.LineCount * FRowHeight < 0) or (YT > ClientHeight) then
      Continue;
    P := Doc.Paragraphs[PI];

    if HasSel and (PI >= A.Paragraph) and (PI <= B.Paragraph) then
    begin
      if PI = A.Paragraph then S1 := A.Slot else S1 := 0;
      if PI = B.Paragraph then S2 := B.Slot else S2 := Length(Row.ItemX);
      Canvas.Brush.Style := bsSolid;
      Canvas.Brush.Color := RGBToColor(173, 214, 255);
      for K := S1 to S2 - 1 do
      begin
        YL := YT + Row.ItemLine[K] * FRowHeight;
        Canvas.FillRect(Rect(Row.ItemX[K], YL, Row.ItemX[K] + Row.ItemW[K], YL + FRowHeight));
      end;
      if PI < B.Paragraph then
      begin
        YL := YT + Row.EndLine * FRowHeight;
        Canvas.FillRect(Rect(Min(Row.EndSlotX, Row.EndChipX), YL,
          Max(Row.EndSlotX, Row.EndChipX + Row.EndChipW), YL + FRowHeight));
      end;
    end;

    K := 0;
    for EI := 0 to P.Count - 1 do
    begin
      E := P[EI];
      if E.Kind = ikText then
      begin
        Txt := TTextElement(E).Text;
        Canvas.Brush.Style := bsClear;
        Canvas.Font.Color := clBlack;
        for J := 0 to CodePointLength(Txt) - 1 do
        begin
          YL := YT + Row.ItemLine[K] * FRowHeight;
          SpecialLbl := SpecialCharLabel(Ord(CopyCodePoints(Txt, J, 1)[1]));
          if SpecialLbl <> '' then
          begin
            Chip := Rect(Row.ItemX[K] + 1, YL + 4, Row.ItemX[K] + Row.ItemW[K] - 1,
              YL + FRowHeight - 4);
            Canvas.Brush.Style := bsSolid;
            Canvas.Brush.Color := RGBToColor(225, 225, 225);
            Canvas.Pen.Color := RGBToColor(150, 150, 150);
            Canvas.RoundRect(Chip, 6, 6);
            Canvas.Brush.Style := bsClear;
            Canvas.Font.Color := RGBToColor(60, 60, 60);
            Canvas.TextOut(Chip.Left + 5, YL + 5, U8(SpecialLbl));
            Canvas.Font.Color := clBlack;
          end
          else
          begin
            { One character drawn alone gets no mirroring from the system:
              in right-to-left text a bracket is turned round here. }
            Ch := CopyCodePoints(Txt, J, 1);
            if Odd(Row.ItemLevel[K]) then
            begin
              CPs := ToCodePoints(Ch);
              if Length(CPs) = 1 then
              begin
                CPs[0] := MirroredCodePoint(CPs[0]);
                Ch := CodePointsToString(CPs, 0, 1);
              end;
            end;
            Canvas.TextOut(Row.ItemX[K], YL + 5, U8(Ch));
          end;
          Inc(K);
        end;
      end
      else
      begin
        YL := YT + Row.ItemLine[K] * FRowHeight;
        Chip := Rect(Row.ItemX[K] + 1, YL + 2, Row.ItemX[K] + Row.ItemW[K] - 1,
          YL + FRowHeight - 2);
        Canvas.Brush.Style := bsSolid;
        Canvas.Brush.Color := ChipColor(E);
        Canvas.Pen.Color := Canvas.Brush.Color;
        Canvas.RoundRect(Chip, 6, 6);
        Canvas.Brush.Style := bsClear;
        Canvas.Font.Color := clWhite;
        Lbl := U8(E.CodeLabel);
        Canvas.TextOut(Chip.Left + 5, YL + 5, Lbl);
        Inc(K);
      end;
    end;
    { The paragraph-end chip. }
    YL := YT + Row.EndLine * FRowHeight;
    Chip := Rect(Row.EndChipX, YL + 2, Row.EndChipX + Row.EndChipW, YL + FRowHeight - 2);
    Canvas.Brush.Style := bsSolid;
    Canvas.Brush.Color := RGBToColor(206, 92, 0);
    Canvas.Pen.Color := Canvas.Brush.Color;
    Canvas.RoundRect(Chip, 6, 6);
    Canvas.Brush.Style := bsClear;
    Canvas.Font.Color := clWhite;
    Canvas.TextOut(Chip.Left + 5, YL + 5, U8(RevealParagraphEnd));
  end;

  if ShowCaret then
  begin
    CaretRect(CR);
    Canvas.Brush.Style := bsSolid;
    Canvas.Brush.Color := clBlack;
    Canvas.FillRect(Rect(CR.Left, CR.Top - FScrollY, CR.Right, CR.Bottom - FScrollY));
  end;
end;

procedure TRevealView.PlaceCaretAt(X, Y: Integer; Extend: Boolean);
var
  V, PI: Integer;
begin
  if FDirty then BuildLayout;
  V := VisAtY(Y + FScrollY);
  PI := FVisPara[V];
  FEditor.SetCaret(PI, NearestSlot(FRows[PI], V - FRows[PI].FirstVis, X), Extend);
end;

procedure TRevealView.Resize;
begin
  inherited Resize;
  FDirty := True;          { the lines wrap to the new width }
  Invalidate;
  ClampScroll;
end;

procedure TRevealView.SetBaseFont;
begin
  if FTextFont <> '' then
    Canvas.Font.Name := FTextFont
  else
    Canvas.Font.Name := 'Courier New';
  if FTextSize > 0 then
    Canvas.Font.Size := FTextSize       { chosen: exactly that size }
  else
    Canvas.Font.Size := ScaledPt(10);   { grows with the desktop's text }
  if FTextBold then
    Canvas.Font.Style := [fsBold]
  else
    Canvas.Font.Style := [];
  Canvas.Font.Color := clBlack;
end;

procedure TRevealView.SetTextFont(const AName: string; ASize: Integer; ABold: Boolean);
begin
  FTextFont := AName;
  FTextSize := ASize;
  FTextBold := ABold;
  FDirty := True;           { the rows are measured in this font }
  Invalidate;
  ClampScroll;
end;

procedure TRevealView.SlotPos(const R: TRevealRow; ASlot: Integer; out X, Line: Integer);
begin
  if ASlot < Length(R.ItemX) then
  begin
    { Before the item: on its right when it runs right to left. }
    X := R.ItemX[ASlot];
    if Odd(R.ItemLevel[ASlot]) then
      Inc(X, R.ItemW[ASlot]);
    Line := R.ItemLine[ASlot];
  end
  else
  begin
    X := R.EndSlotX;
    Line := R.EndLine;
  end;
end;

function TRevealView.VisAtY(AY: Integer): Integer;
begin
  if AY < MarginY then
    Exit(0);
  Result := (AY - MarginY) div FRowHeight;
  if Result > High(FVisPara) then Result := High(FVisPara);
end;

end.
