unit ContentDialog;

{ The window in which the text of a header, footer or footnote is edited,
  as in WordPerfect: a small editor of its own over a copy of the content,
  with OK to keep the changes and Cancel to drop them.  Reveal Codes (F11
  or its button) shows the content's codes under it, as in the main window.
  The text is shown at the zoom it is given (by default the document's, so
  that it looks as large as in the document); Ctrl and the mouse wheel,
  Ctrl+plus and Ctrl+minus change it, and Ctrl+0 goes back to the
  document's.  Built in code so it needs no form resource. }

{$I defines.inc}

interface

uses
  Buttons, Classes, SysUtils, Forms, Controls, StdCtrls, ExtCtrls, Graphics, Dialogs,
  LCLType, DocumentTokens, DocumentModel, Editor, EditorViews, TableDialogs, UIStrings;

type
  TContentKind = (ckHeaderFooter, ckFootnote);

  { How the window shows the content, given by the caller and handed back
    as the user left it (whether OK or Cancel closed it). }
  TContentView = record
    { The zoom in percent: Zoom if above 0, else DocumentZoom (the main
      window's).  Back: the zoom chosen in the window, or 0 when it was
      never changed or Ctrl+0 went back to the document's. }
    Zoom: Integer;
    DocumentZoom: Integer;
    ShowCodes: Boolean;
    CodesFont: string;          { the Reveal Codes font: '' and 0 for the default }
    CodesSize: Integer;
    CodesBold: Boolean;
    { The window's size in screen pixels; 0 for the default. }
    Width, Height: Integer;
    { The window's top left corner on the desktop, used when Placed (and
      the size is given): else the window is centred on the screen. }
    Placed: Boolean;
    Left, Top: Integer;
  end;

{ Edits a copy of AContent.  On OK returns True and the edited copy in
  AResult (the caller owns it) and, for a header or footer, the pages it
  prints on in AOccurrence (in and out).  AContent is never changed. }
function EditContent(const ACaption: string; AKind: TContentKind;
  AContent: TDocument; var AOccurrence: THFOccurrence; out AResult: TDocument): Boolean;
function EditContent(const ACaption: string; AKind: TContentKind;
  AContent: TDocument; var AOccurrence: THFOccurrence; out AResult: TDocument;
  var AView: TContentView): Boolean;

implementation

uses
  OwnedObjects, Types, Math, DialogFit, Settings;

type
  TContentForm = class(TForm)
  private
    FBottom: TPanel;
    FCancel: TBitBtn;
    FCodes: TRevealView;
    FDoc: TDocument;
    FDocZoom: Integer;
    FEditor: TEditor;
    FKind: TContentKind;
    FOcc: TComboBox;
    FOk: TBitBtn;
    FSplitter: TSplitter;
    FView: TDocumentView;
    FZoom: Integer;             { 0: the document's }
    FZooming: Boolean;          { the window itself is setting the zoom }
    function AddButton(AParent: TWinControl; const ACaption: string;
      AHandler: TNotifyEvent; var AX: Integer): TButton;
    procedure BottomResize(Sender: TObject);
    procedure CaretMoved(Sender: TObject);
    procedure DoBold(Sender: TObject);
    procedure DocChanged(Sender: TObject);
    procedure DoCentre(Sender: TObject);
    procedure DoItalic(Sender: TObject);
    procedure DoLeft(Sender: TObject);
    procedure DoPageNumber(Sender: TObject);
    procedure DoRight(Sender: TObject);
    procedure DoTable(Sender: TObject);
    procedure DoToggleCodes(Sender: TObject);
    procedure DoUnderline(Sender: TObject);
    procedure FormKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure FormShow(Sender: TObject);
    procedure SetCodesShown(AShow: Boolean);
    procedure SetZoom(APercent: Integer);
    procedure ZoomChanged(Sender: TObject);

  public
    constructor CreateFor(const ACaption: string; AKind: TContentKind;
      AContent: TDocument; AOccurrence: THFOccurrence; const AView: TContentView);
    function CodesShown: Boolean;
    function Occurrence: THFOccurrence;
    { Hands the edited document over to the caller. }
    function TakeDocument: TDocument;
    destructor Destroy; override;
    { The zoom chosen in the window, 0 for the document's. }
    property Zoom: Integer read FZoom;
  end;

constructor TContentForm.CreateFor(const ACaption: string; AKind: TContentKind;
  AContent: TDocument; AOccurrence: THFOccurrence; const AView: TContentView);
var
  Bar, Bottom: TPanel;
  Desktop, R: TRect;
  X: Integer;
  Lbl: TLabel;
  Ok, Cancel: TBitBtn;
begin
  inherited CreateNew(nil);
  Caption := ACaption;
  Position := poScreenCenter;
  Width := 780;                  { room for the buttons and "Print on" }
  Height := 340;
  KeyPreview := True;
  OnKeyDown := @FormKeyDown;
  FDoc := CopyDocument(AContent);
  FEditor := TEditor.Create(FDoc);

  Bar := TPanel.Create(Self);
  Bar.Parent := Self;
  Bar.Align := alTop;
  Bar.Height := 40;
  Bar.BevelOuter := bvNone;
  X := 8;
  AddButton(Bar, rsBtnBold, @DoBold, X);
  AddButton(Bar, rsBtnItalic, @DoItalic, X);
  AddButton(Bar, rsBtnUnderline, @DoUnderline, X);
  AddButton(Bar, rsBtnLeft, @DoLeft, X);
  AddButton(Bar, rsBtnCentre, @DoCentre, X);
  AddButton(Bar, rsBtnRight, @DoRight, X);
  AddButton(Bar, rsBtnTable, @DoTable, X);
  AddButton(Bar, rsBtnRevealCodes, @DoToggleCodes, X);
  FKind := AKind;
  if AKind = ckHeaderFooter then
  begin
    AddButton(Bar, rsBtnPageNumber, @DoPageNumber, X);
    Lbl := TLabel.Create(Self);
    Lbl.Parent := Bar;
    Lbl.Caption := rsPrintOn;
    Lbl.Left := X + 6;
    Lbl.Top := 12;
    FOcc := TComboBox.Create(Self);
    FOcc.Parent := Bar;
    FOcc.Style := csDropDownList;
    FOcc.Items.Add(rsEveryPage);
    FOcc.Items.Add(rsOddPages);
    FOcc.Items.Add(rsEvenPages);
    if AOccurrence in [hoEveryPage, hoOddPages, hoEvenPages] then
      FOcc.ItemIndex := Ord(AOccurrence)
    else
      FOcc.ItemIndex := 0;
    FOcc.TabStop := False;
    FOcc.Left := Lbl.Left + Lbl.Width + 70;
    FOcc.Top := 7;
    FOcc.Width := 120;
  end;

  Bottom := TPanel.Create(Self);
  Bottom.Parent := Self;
  Bottom.Align := alBottom;
  Bottom.Height := 44;
  Bottom.BevelOuter := bvNone;
  Ok := StockButton(Self, bkOK);
  Ok.Parent := Bottom;
  Ok.Caption := rsOK;
  Ok.ModalResult := mrOk;
  Ok.TabStop := False;
  Ok.SetBounds(Bottom.ClientWidth - 180, 8, 80, 28);
  Cancel := StockButton(Self, bkCancel);
  Cancel.Parent := Bottom;
  Cancel.Caption := rsCancel;
  Cancel.ModalResult := mrCancel;
  Cancel.TabStop := False;
  Cancel.SetBounds(Bottom.ClientWidth - 92, 8, 80, 28);
  { The buttons are kept against the right-hand edge by BottomResize, from
    their real widths: anchors alone kept them where the panel's edge was
    while the window was being built, and a wider window, or a wider
    Cancel, pushed Cancel past the edge. }
  FBottom := Bottom;
  FOk := Ok;
  FCancel := Cancel;
  Bottom.OnResize := @BottomResize;
  OnShow := @FormShow;

  { Reveal Codes under the text, above the buttons. }
  FCodes := TRevealView.Create(Self, FEditor);
  FCodes.Parent := Self;
  FCodes.Align := alBottom;
  FCodes.Height := 150;
  FCodes.SetTextFont(AView.CodesFont, AView.CodesSize, AView.CodesBold);
  FSplitter := TSplitter.Create(Self);
  FSplitter.Parent := Self;
  FSplitter.Align := alBottom;
  FSplitter.Height := 6;
  { Bottom-aligned controls stack in Top order: buttons lowest. }
  Bottom.Top := 3000;
  FCodes.Top := 2000;
  FSplitter.Top := 1900;

  FView := TDocumentView.Create(Self, FEditor);
  FView.Parent := Self;
  FView.Align := alClient;
  FView.PageMode := False;
  FDocZoom := AView.DocumentZoom;
  if FDocZoom <= 0 then
    FDocZoom := 100;
  SetZoom(AView.Zoom);
  FView.OnZoomChanged := @ZoomChanged;
  SetCodesShown(AView.ShowCodes);
  if (AView.Width > 0) and (AView.Height > 0) then
  begin
    Width := Min(AView.Width, Screen.WorkAreaWidth);
    Height := Min(AView.Height, Screen.WorkAreaHeight);
    if AView.Placed then
    begin
      { Kept on the desktop, should a monitor have gone since. }
      Desktop := Rect(Screen.DesktopLeft, Screen.DesktopTop,
        Screen.DesktopLeft + Screen.DesktopWidth, Screen.DesktopTop + Screen.DesktopHeight);
      R := FitRectToDesktop(Rect(AView.Left, AView.Top, AView.Left + Width,
        AView.Top + Height), Desktop, 200, 150);
      Position := poDesigned;
      SetBounds(R.Left, R.Top, R.Right - R.Left, R.Bottom - R.Top);
    end;
  end;
  FEditor.OnDocumentChanged := @DocChanged;
  FEditor.OnCaretChanged := @CaretMoved;
  FEditor.MoveDocumentEnd(False);
  ActiveControl := FView;
end;

function TContentForm.AddButton(AParent: TWinControl; const ACaption: string;
  AHandler: TNotifyEvent; var AX: Integer): TButton;
begin
  Result := TButton.Create(Self);
  Result.Parent := AParent;
  Result.Caption := ACaption;
  Result.OnClick := AHandler;
  Result.TabStop := False;
  Result.AutoSize := True;
  Result.Left := AX;
  Result.Top := 6;
  Result.Height := 28;
  AX := AX + Result.Width + 6;
end;

procedure TContentForm.BottomResize(Sender: TObject);
begin
  FCancel.Left := Max(0, FBottom.ClientWidth - FCancel.Width - 12);
  FOk.Left := Max(0, FCancel.Left - FOk.Width - 8);
end;

procedure TContentForm.CaretMoved(Sender: TObject);
begin
  FView.CaretChanged;
  FCodes.CaretChanged;
end;

function TContentForm.CodesShown: Boolean;
begin
  Result := FCodes.Visible;
end;

procedure TContentForm.DoBold(Sender: TObject);
begin
  FEditor.ToggleBold;
  FView.SetFocus;
end;

procedure TContentForm.DocChanged(Sender: TObject);
begin
  FView.DocumentChanged;
  FCodes.DocumentChanged;
end;

procedure TContentForm.DoCentre(Sender: TObject);
begin
  FEditor.SetAlignment(paCenter);
  FView.SetFocus;
end;

procedure TContentForm.DoItalic(Sender: TObject);
begin
  FEditor.ToggleItalic;
  FView.SetFocus;
end;

procedure TContentForm.DoLeft(Sender: TObject);
begin
  FEditor.SetAlignment(paLeft);
  FView.SetFocus;
end;

procedure TContentForm.DoPageNumber(Sender: TObject);
begin
  FEditor.InsertPageNumber;
  FView.SetFocus;
end;

procedure TContentForm.DoRight(Sender: TObject);
begin
  FEditor.SetAlignment(paRight);
  FView.SetFocus;
end;

{ A table across the width of a header or footer, or of a note's text
  (which starts 14 points in, after the note's number). }
procedure TContentForm.DoTable(Sender: TObject);
var
  NC, NR: Integer;
  Sides: TCellSides;
  Setup: TPageSetup;
  W: Double;
begin
  if FEditor.InTableAtCaret then
  begin
    ShowMessage(rsTableInTable);
    Exit;
  end;
  if not AskNewTable(NC, NR, Sides) then
    Exit;
  Setup := FDoc.Defaults.PageSetup;
  W := Setup.Width - Setup.MarginLeft - Setup.MarginRight;
  if FKind = ckFootnote then
    W := W - 14;
  FEditor.InsertTable(NC, NR, Sides, W);
  FView.SetFocus;
end;

procedure TContentForm.DoToggleCodes(Sender: TObject);
begin
  SetCodesShown(not FCodes.Visible);
  FView.SetFocus;
end;

procedure TContentForm.DoUnderline(Sender: TObject);
begin
  FEditor.ToggleUnderline;
  FView.SetFocus;
end;

{ F11 shows or hides Reveal Codes, as in the main window; Ctrl+plus,
  Ctrl+minus and Ctrl+0 zoom (Ctrl+0 back to the document's zoom). }
procedure TContentForm.FormKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  if (Key = VK_F11) and (Shift = []) then
  begin
    SetCodesShown(not FCodes.Visible);
    Key := 0;
  end
  else if Shift = [ssModifier] then
    case Key of
      VK_ADD, VK_OEM_PLUS:
        begin
          FView.ZoomIn;
          Key := 0;
        end;
      VK_SUBTRACT, VK_OEM_MINUS:
        begin
          FView.ZoomOut;
          Key := 0;
        end;
      VK_0, VK_NUMPAD0:
        begin
          SetZoom(0);
          Key := 0;
        end;
    end;
end;

procedure TContentForm.FormShow(Sender: TObject);
begin
  { FitButtons may have widened them since the panel last changed size. }
  BottomResize(nil);
end;

function TContentForm.Occurrence: THFOccurrence;
begin
  if (FOcc <> nil) and (FOcc.ItemIndex >= 0) then
    Result := THFOccurrence(FOcc.ItemIndex)
  else
    Result := hoEveryPage;
end;

procedure TContentForm.SetCodesShown(AShow: Boolean);
begin
  FCodes.Visible := AShow;
  FSplitter.Visible := AShow;
  if AShow then
  begin
    { Keep the splitter just above the pane when it comes back. }
    FSplitter.Top := FCodes.Top - FSplitter.Height;
    FCodes.DocumentChanged;
    FCodes.CaretChanged;
  end;
end;

{ APercent 0: the document's zoom. }
procedure TContentForm.SetZoom(APercent: Integer);
begin
  FZooming := True;
  try
    if APercent > 0 then
      FView.SetZoomPercent(APercent)
    else
      FView.SetZoomPercent(FDocZoom);
    FZoom := APercent;
  finally
    FZooming := False;
  end;
end;

function TContentForm.TakeDocument: TDocument;
begin
  Result := FDoc;
  FreeAndNil(FCodes);
  FreeAndNil(FView);
  FreeAndNil(FEditor);
  FDoc := nil;
end;

procedure TContentForm.ZoomChanged(Sender: TObject);
begin
  if not FZooming then
    FZoom := FView.ZoomPercent;
end;

destructor TContentForm.Destroy;
begin
  { The views refer to the editor: let the components go first. }
  FreeAndNil(FCodes);
  FreeAndNil(FView);
  FEditor.Free;
  FDoc.Free;
  inherited Destroy;
end;

function EditContent(const ACaption: string; AKind: TContentKind;
  AContent: TDocument; var AOccurrence: THFOccurrence; out AResult: TDocument): Boolean;
var
  V: TContentView;
begin
  V := Default(TContentView);
  Result := EditContent(ACaption, AKind, AContent, AOccurrence, AResult, V);
end;

function EditContent(const ACaption: string; AKind: TContentKind;
  AContent: TDocument; var AOccurrence: THFOccurrence; out AResult: TDocument;
  var AView: TContentView): Boolean;
var
  F: TContentForm;
  FormOwner: specialize TOwned<TContentForm>;
begin
  AResult := nil;
  F := FormOwner.Own(TContentForm.CreateFor(ACaption, AKind, AContent, AOccurrence, AView));
  FitButtons(F);
  Result := F.ShowModal = mrOk;
  AView.Zoom := F.Zoom;
  AView.ShowCodes := F.CodesShown;
  AView.Width := F.Width;
  AView.Height := F.Height;
  AView.Left := F.Left;
  AView.Top := F.Top;
  AView.Placed := True;
  if Result then
  begin
    AOccurrence := F.Occurrence;
    AResult := F.TakeDocument;
  end;
end;

end.
