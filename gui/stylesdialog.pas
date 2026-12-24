unit StylesDialog;

{ The Styles window (Format > Paragraph style > Edit styles): the document's
  paragraph styles, with what each one sets, and the buttons that apply,
  make, change, rename, reset and delete them.  Every change goes through the
  editor, so each is one undo step.  A style is changed by example: format a
  paragraph the way it should look, then "Update to match paragraph".
  Built in code, so it needs no form resource. }

{$I defines.inc}

interface

uses
  Buttons, Classes, SysUtils, Forms, Controls, StdCtrls, Dialogs, DocumentTokens,
  DocumentModel, Editor, UIStrings;

{ Shows the window for AEditor's document.  Returns True when anything was
  changed or applied (the caller rebuilds its style menu). }
function ShowStylesWindow(AEditor: TEditor; ADoc: TDocument): Boolean;

implementation

uses
  OwnedObjects, Math, DialogFit;

type
  TStylesWindow = class
  private
    FApply, FNew, FUpdate, FRename, FReset, FDelete: TButton;
    FChanged: Boolean;
    FDoc: TDocument;
    FEditor: TEditor;
    FForm: TForm;
    FInfo: TLabel;
    FList: TListBox;
    procedure ApplyClick(Sender: TObject);
    function AskName(const ACaption: string; const AStyle: IParagraphStyle;
      var AName: UnicodeString): Boolean;
    procedure DeleteClick(Sender: TObject);
    procedure Fill(ASelectIndex: Integer);
    function IsBodyText: Boolean;
    procedure ListSelect(Sender: TObject; AUser: Boolean);
    procedure NewClick(Sender: TObject);
    procedure RenameClick(Sender: TObject);
    procedure ResetClick(Sender: TObject);
    function Selected: IParagraphStyle;
    procedure ShowSelected;
    procedure UpdateClick(Sender: TObject);

  public
    constructor Create(AEditor: TEditor; ADoc: TDocument);
    function Run: Boolean;
    destructor Destroy; override;
  end;

{ What a style sets, for the window: its codes as Reveal Codes shows them. }
function StyleDescription(const AStyle: IParagraphStyle): string;
var
  I: Integer;
begin
  if AStyle = nil then
    Exit(rsStyleNoCode);
  if AStyle.CodeCount = 0 then
    Result := rsStyleSetsNothing
  else
  begin
    Result := '';
    for I := 0 to AStyle.CodeCount - 1 do
    begin
      if I > 0 then
        Result := Result + '  ';
      Result := Result + '[' + UTF8Encode(AStyle.Codes[I].CodeLabel) + ']';
    end;
  end;
  if AStyle.Builtin then
    Result := Result + LineEnding + rsStyleBuiltIn;
end;

constructor TStylesWindow.Create(AEditor: TEditor; ADoc: TDocument);
const
  Captions: array[0..6] of string = (rsStyleApply, rsStyleNewFrom,
    rsStyleUpdate, rsStyleRename, rsStyleReset, rsStyleDelete, rsClose);
var
  Lbl: TLabel;
  Close: TBitBtn;
  BtnW, BtnH, ListW, X, Y, I: Integer;

  function Btn(AIndex: Integer; AClick: TNotifyEvent): TButton;
  begin
    Result := TButton.Create(FForm);
    Result.Parent := FForm;
    Result.Caption := Captions[AIndex];
    Result.OnClick := AClick;
    Result.SetBounds(X, Y, BtnW, BtnH);
    Inc(Y, BtnH + 6);
  end;

begin
  inherited Create;
  FEditor := AEditor;
  FDoc := ADoc;
  FForm := TForm.CreateNew(nil);
  FForm.Caption := rsParagraphStyles;
  FForm.BorderStyle := bsDialog;
  FForm.Position := poScreenCenter;

  { Buttons as wide as their longest caption in the real font. }
  BtnW := 0;
  for I := 0 to High(Captions) do
    BtnW := Max(BtnW, FForm.Canvas.TextWidth(StringReplace(Captions[I], '&', '', [])));
  BtnW := DesignPx(FForm, BtnW) + 28;
  BtnH := Max(28, DesignPx(FForm, FForm.Canvas.TextHeight('Ag')) + 12);
  ListW := Max(220, BtnW);

  Lbl := TLabel.Create(FForm);
  Lbl.Parent := FForm;
  Lbl.Caption := rsStylesLabel;
  Lbl.SetBounds(12, 12, ListW, 20);
  FList := TListBox.Create(FForm);
  FList.Parent := FForm;
  FList.OnSelectionChange := @ListSelect;
  FList.OnDblClick := @ApplyClick;
  Lbl.FocusControl := FList;

  X := 12 + ListW + 12;
  Y := 36;
  FApply := Btn(0, @ApplyClick);
  Inc(Y, 6);
  FNew := Btn(1, @NewClick);
  FUpdate := Btn(2, @UpdateClick);
  FRename := Btn(3, @RenameClick);
  FReset := Btn(4, @ResetClick);
  FDelete := Btn(5, @DeleteClick);
  Inc(Y, 6);
  Close := StockButton(FForm, bkClose);
  Close.Parent := FForm;
  Close.Caption := Captions[6];
  Close.SetBounds(X, Y, BtnW, BtnH);
  Inc(Y, BtnH + 6);
  Close.ModalResult := mrCancel;
  Close.Cancel := True;
  FList.SetBounds(12, 36, ListW, Y - 6 - 36);
  FForm.ClientWidth := X + BtnW + 12;

  FInfo := TLabel.Create(FForm);
  FInfo.Parent := FForm;
  FInfo.WordWrap := True;
  FInfo.AutoSize := False;
  { Room for three lines: the codes may wrap, and the built-in note. }
  I := 3 * DesignPx(FForm, FForm.Canvas.TextHeight('Ag')) + 4;
  FInfo.SetBounds(12, Y + 4, FForm.ClientWidth - 24, I);
  Inc(Y, 4 + I + 8);

  Lbl := TLabel.Create(FForm);
  Lbl.Parent := FForm;
  Lbl.Caption := rsStylesHelp;
  Lbl.WordWrap := True;
  Lbl.AutoSize := False;
  Lbl.Font.Size := ScaledPt(8);
  Lbl.SetBounds(12, Y, FForm.ClientWidth - 24, 48);
  Inc(Y, 48 + 12);
  FForm.ClientHeight := Y;
  FForm.ActiveControl := FList;
end;

procedure TStylesWindow.ApplyClick(Sender: TObject);
begin
  if FList.ItemIndex < 0 then
    Exit;
  FEditor.SetParagraphStyle(Selected);
  FChanged := True;
  FForm.ModalResult := mrOk;
end;

{ Asks for a style name that is not empty and not another style's. }
function TStylesWindow.AskName(const ACaption: string; const AStyle: IParagraphStyle;
  var AName: UnicodeString): Boolean;
var
  S: string;
  Other: IParagraphStyle;
begin
  S := UTF8Encode(AName);
  repeat
    Result := InputQuery(ACaption, rsStyleName, S);
    if not Result then
      Exit;
    S := Trim(S);
    AName := UTF8Decode(S);
    Other := FDoc.FindStyleByName(AName);
    if AName = '' then
      MessageDlg(ACaption, rsStyleNeedsName, mtInformation, [mbOK], 0)
    else if SameText(S, rsBodyText) or ((Other <> nil) and (Other <> AStyle)) then
      MessageDlg(ACaption, Format(rsStyleExists, [S]),
        mtInformation, [mbOK], 0)
    else
      Exit(True);
  until False;
end;

procedure TStylesWindow.DeleteClick(Sender: TObject);
var
  St: IParagraphStyle;
  I: Integer;
begin
  St := Selected;
  if (St = nil) or St.Builtin then
    Exit;
  if MessageDlg(rsDeleteStyle, Format(rsDeleteStyleAsk, [UTF8Encode(St.Name)]),
    mtConfirmation, [mbYes, mbNo], 0) <> mrYes then
    Exit;
  I := FList.ItemIndex;
  FEditor.DeleteStyle(St);
  FChanged := True;
  Fill(I - 1);
end;

{ Item 0 is body text; item I + 1 is FDoc.Styles[I]. }
procedure TStylesWindow.Fill(ASelectIndex: Integer);
var
  I: Integer;
begin
  FList.Items.BeginUpdate;
  try
    FList.Items.Clear;
    FList.Items.Add(rsBodyText);
    for I := 0 to FDoc.StyleCount - 1 do
      FList.Items.Add(UTF8Encode(FDoc.Styles[I].Name));
  finally
    FList.Items.EndUpdate;
  end;
  FList.ItemIndex := EnsureRange(ASelectIndex, 0, FList.Items.Count - 1);
  ShowSelected;
end;

function TStylesWindow.IsBodyText: Boolean;
begin
  Result := FList.ItemIndex <= 0;
end;

procedure TStylesWindow.ListSelect(Sender: TObject; AUser: Boolean);
begin
  ShowSelected;
end;

procedure TStylesWindow.NewClick(Sender: TObject);
var
  Name: UnicodeString;
begin
  Name := '';
  if not AskName(rsNewStyle, nil, Name) then
    Exit;
  FEditor.NewStyleFromParagraph(Name);
  FChanged := True;
  Fill(FDoc.StyleCount);
end;

procedure TStylesWindow.RenameClick(Sender: TObject);
var
  St: IParagraphStyle;
  Name: UnicodeString;
  I: Integer;
begin
  St := Selected;
  if St = nil then
    Exit;
  Name := St.Name;
  if not AskName(rsRenameStyle, St, Name) then
    Exit;
  I := FList.ItemIndex;
  FEditor.RenameStyle(St, Name);
  FChanged := True;
  Fill(I);
end;

procedure TStylesWindow.ResetClick(Sender: TObject);
var
  St: IParagraphStyle;
  I: Integer;
begin
  St := Selected;
  if (St = nil) or not St.Builtin then
    Exit;
  I := FList.ItemIndex;
  FEditor.ResetStyle(St);
  FChanged := True;
  Fill(I);
end;

function TStylesWindow.Run: Boolean;
var
  Cur: IParagraphStyle;
  I: Integer;
begin
  Cur := FEditor.ParagraphStyleAtCaret;
  I := 0;
  if Cur <> nil then
    I := FDoc.IndexOfStyle(Cur.Id) + 1;
  Fill(I);
  ScaleToScreen(FForm);
  FitToText(FForm);
  FForm.ShowModal;
  Result := FChanged;
end;

function TStylesWindow.Selected: IParagraphStyle;
var
  I: Integer;
begin
  I := FList.ItemIndex - 1;
  if (I >= 0) and (I < FDoc.StyleCount) then
    Result := FDoc.Styles[I]
  else
    Result := nil;
end;

procedure TStylesWindow.ShowSelected;
var
  St: IParagraphStyle;
begin
  St := Selected;
  FInfo.Caption := StyleDescription(St);
  FUpdate.Enabled := St <> nil;
  FRename.Enabled := St <> nil;
  FReset.Enabled := (St <> nil) and St.Builtin;
  FDelete.Enabled := (St <> nil) and not St.Builtin;
end;

procedure TStylesWindow.UpdateClick(Sender: TObject);
var
  St, Cur: IParagraphStyle;
  Msg: string;
begin
  St := Selected;
  if St = nil then
    Exit;
  Cur := FEditor.ParagraphStyleAtCaret;
  if Cur <> St then
  begin
    if Cur = nil then
      Msg := rsCursorBodyText
    else
      Msg := Format(rsCursorHasStyle, [UTF8Encode(Cur.Name)]);
    if MessageDlg(rsUpdateStyle, Format(rsUpdateStyleAsk, [Msg, UTF8Encode(St.Name)]),
      mtConfirmation, [mbYes, mbNo], 0) <> mrYes then
      Exit;
  end;
  FEditor.UpdateStyleFromParagraph(St);
  FChanged := True;
  ShowSelected;
end;

destructor TStylesWindow.Destroy;
begin
  FForm.Free;
  inherited Destroy;
end;

function ShowStylesWindow(AEditor: TEditor; ADoc: TDocument): Boolean;
var
  W: TStylesWindow;
  WOwner: specialize TOwned<TStylesWindow>;
begin
  W := WOwner.Own(TStylesWindow.Create(AEditor, ADoc));
  Result := W.Run;
end;

end.
