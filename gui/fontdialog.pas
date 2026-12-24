unit FontDialog;

{ The Font dialog: the family and the size in one window.

  The family list shows every font name drawn in that font.  Typing in the box
  above the list jumps to the first font that starts with what was typed (the
  list scrolls and highlights it); a click copies the name into the box.  The
  size is a drop-down that can also be typed into (10.5, 10.25pt, 150%).  A
  line at the bottom previews the choice.  Built in code, so it needs no form
  resource. }

{$I defines.inc}

interface

uses
  Buttons, Classes, SysUtils, Forms, Controls, StdCtrls, Graphics, Types, LCLType,
  DocumentTokens, Settings, UIStrings;

type
  { Where the dialog was last put, in pixels.  (Unlike the main window, this
    dialog is laid out in code and is not rescaled when shown, so no
    conversion is needed.)  Valid is False until it has been used once. }
  TFontDialogPlace = record
    Valid: Boolean;
    Left, Top, Width, Height: Integer;
  end;

{ AFamilies: the installed font family names (sorted).  AFamily and ASize hold
  the current values and receive the chosen ones; ASize is the text of the size
  box ("12pt", "150%").  Returns True on OK.

  The dialog can be resized (mostly to make it wider).  APlace supplies the
  position and size to start with and receives the final ones, whether the
  dialog was accepted or cancelled. }
function AskFont(AFamilies: TStrings; var AFamily, ASize: string;
  var APlace: TFontDialogPlace): Boolean;

implementation

uses
  OwnedObjects, DialogFit;

type
  TFontForm = class(TForm)
  private
    FBaseW, FBaseH, FListPt: Integer;
    FFamilyEdit: TEdit;
    FFamilyLabel, FSizeLabel: TLabel;
    FList: TListBox;
    FOk, FCancel: TBitBtn;
    FPreview: TLabel;
    FSize: TComboBox;
    FUpdating: Boolean;
    procedure DrawFontItem(Control: TWinControl; Index: Integer; ARect: TRect;
      State: TOwnerDrawState);
    procedure FamilyTyped(Sender: TObject);
    procedure LayoutControls(Sender: TObject);
    procedure ListClicked(Sender: TObject);
    procedure SizeChanged(Sender: TObject);
    procedure UpdateListFont(AWidth, AHeight: Integer);
    procedure UpdatePreview;

  public
    constructor Make(AFamilies: TStrings; const AFamily, ASize: string);
    procedure ApplyPlace(const APlace: TFontDialogPlace);
    procedure CapturePlace(var APlace: TFontDialogPlace);
    property FamilyText: TEdit read FFamilyEdit;
    property SizeBox: TComboBox read FSize;
  end;

const
  Points: array[0..17] of Integer =
    (6, 8, 9, 10, 11, 12, 14, 16, 18, 20, 24, 28, 32, 36, 48, 60, 72, 96);
  Percents: array[0..6] of Integer = (50, 75, 100, 125, 150, 200, 300);
  RowHeight = 26;
  BaseListPt = 14;      { size of the names in the list at the default dialog size }
  MaxListPt = 36;
  MinFormWidth = 360;
  MinFormHeight = 380;

constructor TFontForm.Make(AFamilies: TStrings; const AFamily, ASize: string);
var
  Lbl: TLabel;
  Ok, Cancel: TBitBtn;
  I: Integer;
begin
  inherited CreateNew(nil);
  FUpdating := True;
  Caption := rsFont;
  BorderStyle := bsSizeable;
  BorderIcons := [biSystemMenu, biMaximize];
  Position := poScreenCenter;
  ClientWidth := 470;

  Lbl := TLabel.Create(Self);
  Lbl.Parent := Self;
  FFamilyLabel := Lbl;
  Lbl.Caption := rsFontType;
  Lbl.SetBounds(12, 12, 300, 20);
  FFamilyEdit := TEdit.Create(Self);
  FFamilyEdit.Parent := Self;
  FFamilyEdit.SetBounds(12, 34, 446, 28);
  FFamilyEdit.Text := AFamily;
  FFamilyEdit.OnChange := @FamilyTyped;

  FList := TListBox.Create(Self);
  FList.Parent := Self;
  FList.Style := lbOwnerDrawFixed;
  FList.ItemHeight := RowHeight;
  FList.SetBounds(12, 66, 446, RowHeight * 8 + 4);
  FList.Items.Assign(AFamilies);
  FList.OnDrawItem := @DrawFontItem;
  FList.OnClick := @ListClicked;

  Lbl := TLabel.Create(Self);
  Lbl.Parent := Self;
  FSizeLabel := Lbl;
  Lbl.Caption := rsFontSize;
  Lbl.SetBounds(12, 66 + RowHeight * 8 + 16, 170, 20);
  FSize := TComboBox.Create(Self);
  FSize.Parent := Self;
  FSize.Style := csDropDown;
  FSize.AutoComplete := True;
  FSize.DropDownCount := 16;
  for I := Low(Points) to High(Points) do
    FSize.Items.Add(IntToStr(Points[I]) + 'pt');
  for I := Low(Percents) to High(Percents) do
    FSize.Items.Add(IntToStr(Percents[I]) + '%');
  FSize.SetBounds(12, 66 + RowHeight * 8 + 38, 160, 28);
  FSize.Text := ASize;
  FSize.OnChange := @SizeChanged;

  FPreview := TLabel.Create(Self);
  FPreview.Parent := Self;
  FPreview.AutoSize := False;
  FPreview.Alignment := taCenter;
  FPreview.Layout := tlCenter;
  FPreview.Caption := rsFontPreview;
  FPreview.SetBounds(190, 66 + RowHeight * 8 + 16, 268, 62);
  FPreview.Color := clWindow;
  FPreview.Transparent := False;

  Ok := StockButton(Self, bkOK);
  Ok.Parent := Self;
  Ok.Caption := rsOK;
  Ok.ModalResult := mrOk;
  Ok.Default := True;
  Ok.SetBounds(ClientWidth - 180, 66 + RowHeight * 8 + 96, 80, 28);
  Cancel := StockButton(Self, bkCancel);
  Cancel.Parent := Self;
  Cancel.Caption := rsCancel;
  Cancel.ModalResult := mrCancel;
  Cancel.Cancel := True;
  FOk := Ok;
  FCancel := Cancel;
  Cancel.SetBounds(ClientWidth - 92, 66 + RowHeight * 8 + 96, 80, 28);
  ClientHeight := 66 + RowHeight * 8 + 136;
  Constraints.MinWidth := MinFormWidth;
  Constraints.MinHeight := MinFormHeight;
  FBaseW := ClientWidth;
  FBaseH := ClientHeight;
  FListPt := 0;
  OnResize := @LayoutControls;
  OnShow := @LayoutControls;

  FUpdating := False;
  LayoutControls(nil);
  FamilyTyped(nil);
  ActiveControl := FFamilyEdit;
  FFamilyEdit.SelectAll;
end;

procedure TFontForm.ApplyPlace(const APlace: TFontDialogPlace);
var
  Desktop, R: TRect;
begin
  if not APlace.Valid then
    Exit;
  Desktop := Rect(Screen.DesktopLeft, Screen.DesktopTop,
    Screen.DesktopLeft + Screen.DesktopWidth, Screen.DesktopTop + Screen.DesktopHeight);
  R := FitRectToDesktop(Rect(APlace.Left, APlace.Top, APlace.Left + APlace.Width,
    APlace.Top + APlace.Height), Desktop, MinFormWidth, MinFormHeight);
  Position := poDesigned;
  SetBounds(R.Left, R.Top, R.Right - R.Left, R.Bottom - R.Top);
end;

procedure TFontForm.CapturePlace(var APlace: TFontDialogPlace);
begin
  APlace.Left := Left;
  APlace.Top := Top;
  APlace.Width := Width;
  APlace.Height := Height;
  APlace.Valid := True;
end;

procedure TFontForm.DrawFontItem(Control: TWinControl; Index: Integer; ARect: TRect;
  State: TOwnerDrawState);
var
  C: TCanvas;
  FontName: string;
begin
  C := FList.Canvas;
  if odSelected in State then
  begin
    C.Brush.Color := clHighlight;
    C.Font.Color := clHighlightText;
  end
  else
  begin
    C.Brush.Color := clWindow;
    C.Font.Color := clWindowText;
  end;
  C.FillRect(ARect);
  FontName := FList.Items[Index];
  C.Font.Name := FontName;
  if FListPt > 0 then
    C.Font.Size := FListPt
  else
    C.Font.Size := ScaledPt(BaseListPt);
  C.Brush.Style := bsClear;
  C.TextOut(ARect.Left + 6, ARect.Top + (ARect.Bottom - ARect.Top - C.TextHeight('Ag')) div 2, FontName);
end;

{ Typing: highlight the first font that starts with the text. }
procedure TFontForm.FamilyTyped(Sender: TObject);
var
  I, Found: Integer;
  Typed: string;
begin
  if FUpdating then
    Exit;
  Typed := LowerCase(Trim(FFamilyEdit.Text));
  Found := -1;
  if Typed <> '' then
    for I := 0 to FList.Items.Count - 1 do
      if Pos(Typed, LowerCase(FList.Items[I])) = 1 then
      begin
        Found := I;
        Break;
      end;
  FUpdating := True;
  try
    FList.ItemIndex := Found;
    if Found >= 0 then
      FList.TopIndex := Found;
  finally
    FUpdating := False;
  end;
  UpdatePreview;
end;

{ Places every control from the dialog's actual client size, so nothing
  depends on how the window system or screen scaling resized the window.  The
  margin and the control heights are taken from the controls themselves. }
procedure TFontForm.LayoutControls(Sender: TObject);
var
  M, W, H, BtnTop, RowTop, PrevH, ListTop, Gap: Integer;
begin
  if FOk = nil then
    Exit;
  M := FFamilyEdit.Left;
  W := ClientWidth;
  H := ClientHeight;
  UpdateListFont(W, H);
  Gap := M div 2;
  BtnTop := H - M - FOk.Height;
  FCancel.SetBounds(W - M - FCancel.Width, BtnTop, FCancel.Width, FCancel.Height);
  FOk.SetBounds(FCancel.Left - M - FOk.Width, BtnTop, FOk.Width, FOk.Height);

  PrevH := FSizeLabel.Height + Gap + FSize.Height + Gap;
  RowTop := BtnTop - M - PrevH;
  FSizeLabel.SetBounds(M, RowTop, FSizeLabel.Width, FSizeLabel.Height);
  FSize.SetBounds(M, RowTop + FSizeLabel.Height + Gap, FSize.Width, FSize.Height);
  FPreview.SetBounds(M + FSize.Width + M, RowTop, W - (M + FSize.Width + M) - M, PrevH);

  FFamilyEdit.SetBounds(M, FFamilyEdit.Top, W - 2 * M, FFamilyEdit.Height);
  ListTop := FFamilyEdit.Top + FFamilyEdit.Height + Gap div 2 + 2;
  if RowTop - M - ListTop < RowHeight then
    FList.SetBounds(M, ListTop, W - 2 * M, RowHeight)
  else
    FList.SetBounds(M, ListTop, W - 2 * M, RowTop - M - ListTop);
end;

{ Clicking: the name goes into the box. }
procedure TFontForm.ListClicked(Sender: TObject);
begin
  if FUpdating or (FList.ItemIndex < 0) then
    Exit;
  FUpdating := True;
  try
    FFamilyEdit.Text := FList.Items[FList.ItemIndex];
  finally
    FUpdating := False;
  end;
  UpdatePreview;
end;

procedure TFontForm.SizeChanged(Sender: TObject);
begin
  UpdatePreview;
end;

{ The names in the list grow with the dialog: a larger dialog is a request
  for larger type.  The factor is the geometric mean of the width and height
  ratios against the default size, never below 1, so widening alone enlarges
  the type only gently. }
procedure TFontForm.UpdateListFont(AWidth, AHeight: Integer);
var
  Ratio: Double;
  Pt, NewHeight: Integer;
begin
  if (FBaseW <= 0) or (FBaseH <= 0) or (PixelsPerInch <= 0) or (DesignTimePPI <= 0) then
    Exit;
  { The default size is in design pixels (96 per inch): compare at the
    screen's resolution, or a high-resolution screen would count as a larger
    dialog. }
  Ratio := Sqrt((AWidth / FBaseW) * (AHeight / FBaseH)) * DesignTimePPI / PixelsPerInch;
  if Ratio < 1 then
    Ratio := 1;
  Pt := Round(BaseListPt * Ratio * TextScale);
  if Pt > MaxListPt then
    Pt := MaxListPt;
  FListPt := Pt;
  FList.Canvas.Font.Name := FList.Font.Name;
  FList.Canvas.Font.Size := Pt;
  { Measured every time, not only when the size changes: scaling the dialog
    to the screen's resolution also scales the row height already set. }
  NewHeight := FList.Canvas.TextHeight('Ag') + Scale96ToForm(10);
  if NewHeight <> FList.ItemHeight then
  begin
    FList.ItemHeight := NewHeight;
    FList.Invalidate;
  end;
end;

procedure TFontForm.UpdatePreview;
var
  S: TFontSize;
  Pt: Double;
  FontName: string;
begin
  FontName := Trim(FFamilyEdit.Text);
  if FontName <> '' then
    FPreview.Font.Name := FontName;
  Pt := 12;
  if TryParseFontSize(UTF8Decode(FSize.Text), S) then
  begin
    if S.Mode = fsmAbsolute then
      Pt := S.Value
    else
      Pt := 12 * S.Value / 100;
  end;
  if Pt < 6 then Pt := 6;
  if Pt > 40 then Pt := 40;           { the preview must fit its box }
  FPreview.Font.Size := Round(Pt);
end;

function AskFont(AFamilies: TStrings; var AFamily, ASize: string;
  var APlace: TFontDialogPlace): Boolean;
var
  F: TFontForm;
  FormOwner: specialize TOwned<TFontForm>;
begin
  Result := False;
  F := FormOwner.Own(TFontForm.Make(AFamilies, AFamily, ASize));
  F.ApplyPlace(APlace);
  FitButtons(F);
  if F.ShowModal = mrOk then
  begin
    AFamily := Trim(F.FamilyText.Text);
    ASize := Trim(F.SizeBox.Text);
    Result := True;
  end;
  F.CapturePlace(APlace);
end;

end.
