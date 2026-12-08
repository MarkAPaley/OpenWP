unit DialogFit;

{ The dialogs are built in code with fixed positions.  Their word-wrapped
  explanation labels are given a height that fits the text in the font the
  dialog was laid out with; with a larger desktop font the text needs more
  lines and the end is cut off.  FitWrappedLabels measures each such label
  in the font it will really be drawn with, makes it tall enough, and moves
  everything below it down (and the dialog with it).

  The positions are in design pixels (96 per inch).  A dialog built after
  TForm.CreateNew misses the LCL's own scaling (that happens when the form is
  constructed, before its controls exist), so on a high-resolution screen
  ScaleToScreen scales it, and text measured while building it is turned into
  design pixels with DesignPx. }

{$I defines.inc}

interface

uses
  Classes, Forms, Buttons;

{ Call after the dialog is built and its ClientHeight set, before ShowModal.
  Looks at the word-wrapped, fixed-size labels placed directly on AForm. }
procedure FitWrappedLabels(AForm: TForm);

{ Makes every button on AForm (in panels and group boxes too) wide enough
  for its caption in the font and language it is shown in.  A row of
  buttons (OK, Cancel) on the right grows to the left while there is free
  room, a row on the left grows to the right; a column of buttons grows to
  the right and moves what is beside it.  The dialog is widened when there
  is no room.  Call after ScaleToScreen, before ShowModal. }
procedure FitButtons(AForm: TForm);

{ A button with the standard picture for its meaning beside its caption: a
  check mark for OK (and for a dialog's own "go ahead" button, such as
  Print), a cross for Cancel, and so on, which says what the button does
  to someone who cannot read the caption.  The pictures are the LCL's own,
  in sizes for high-resolution screens.  Only the picture comes from AKind:
  the caller sets the caption, ModalResult, Default and Cancel as for any
  button (they start empty and off). }
function StockButton(AOwner: TComponent; AKind: TBitBtnKind): TBitBtn;

{ FitButtons, then FitWrappedLabels: what every dialog built in code needs
  once it is built and scaled. }
procedure FitToText(AForm: TForm);

{ For a dialog built in design pixels after TForm.CreateNew: scales its size,
  controls and fonts to the screen's resolution.  Call once, after it is built
  and before FitWrappedLabels and ShowModal.  Does nothing at 96 dpi. }
procedure ScaleToScreen(AForm: TForm);

{ Screen pixels measured on AForm (text widths and heights) in design pixels,
  and back: only valid before ScaleToScreen. }
function DesignPx(AForm: TForm; APx: Integer): Integer;
function ScreenPx(AForm: TForm; ADesignPx: Integer): Integer;

{ How much larger than normal the user has made the desktop's text: 1.0
  normally, 1.5 with Windows' Accessibility > Text size at 150%.  On Windows
  it is the message font's height against the 9-point font Windows uses by
  default (at the screen's resolution, so display scaling does not count).
  Elsewhere it is 1.0: GNOME's Large Text and its kind raise the font
  resolution instead, which point sizes follow already.  Read once. }
function TextScale: Double;

{ A fixed point size for text in the program's own windows (a note under a
  field, the Reveal Codes pane), scaled by TextScale so that it grows with
  the rest of the desktop's text. }
function ScaledPt(APoints: Integer): Integer;

implementation

uses
  {$IFDEF WINDOWS}Windows,{$ENDIF}
  Types, Math, Controls, StdCtrls, LCLType, LCLIntf;

var
  FTextScale: Double = 0;

function TextScale: Double;
{$IFDEF WINDOWS}
var
  M: NONCLIENTMETRICS;      { only the font height is read }
  Normal: Double;
{$ENDIF}
begin
  if FTextScale > 0 then
    Exit(FTextScale);
  FTextScale := 1.0;
  {$IFDEF WINDOWS}
  FillChar(M, SizeOf(M), 0);
  M.cbSize := SizeOf(M);
  if SystemParametersInfo(SPI_GETNONCLIENTMETRICS, SizeOf(M), @M, 0) and
    (M.lfMessageFont.lfHeight <> 0) and (Screen.PixelsPerInch > 0) then
  begin
    Normal := 9 * Screen.PixelsPerInch / 72;
    FTextScale := Abs(M.lfMessageFont.lfHeight) / Normal;
    { Only ever larger, and within what Windows offers (225%). }
    if FTextScale < 1.0 then FTextScale := 1.0;
    if FTextScale > 2.5 then FTextScale := 2.5;
  end;
  {$ENDIF}
  Result := FTextScale;
end;

function ScaledPt(APoints: Integer): Integer;
begin
  Result := Round(APoints * TextScale);
end;

function DesignPx(AForm: TForm; APx: Integer): Integer;
begin
  if (AForm.PixelsPerInch > 0) and (AForm.DesignTimePPI > 0) then
    Result := MulDiv(APx, AForm.DesignTimePPI, AForm.PixelsPerInch)
  else
    Result := APx;
end;

function ScreenPx(AForm: TForm; ADesignPx: Integer): Integer;
begin
  if (AForm.PixelsPerInch > 0) and (AForm.DesignTimePPI > 0) then
    Result := MulDiv(ADesignPx, AForm.PixelsPerInch, AForm.DesignTimePPI)
  else
    Result := ADesignPx;
end;

procedure ScaleToScreen(AForm: TForm);
var
  PPI, DesignPPI: Integer;
begin
  { The empty form was already scaled when it was constructed, so its
    PixelsPerInch is the screen's; the controls added since are not. }
  PPI := AForm.PixelsPerInch;
  DesignPPI := AForm.DesignTimePPI;
  if (PPI <= 0) or (DesignPPI <= 0) or (PPI = DesignPPI) then
    Exit;
  AForm.PixelsPerInch := DesignPPI;
  AForm.AutoAdjustLayout(lapAutoAdjustForDPI, DesignPPI, PPI, AForm.Width,
    MulDiv(AForm.Width, PPI, DesignPPI));
end;

function NeededHeight(AForm: TForm; ALabel: TLabel): Integer;
var
  R: TRect;
begin
  AForm.Canvas.Font := ALabel.Font;
  R := Rect(0, 0, ALabel.Width, 0);
  DrawText(AForm.Canvas.Handle, PChar(ALabel.Caption), Length(ALabel.Caption), R,
    DT_CALCRECT or DT_WORDBREAK or DT_NOPREFIX);
  Result := R.Bottom - R.Top + 2;
end;

procedure FitWrappedLabels(AForm: TForm);
var
  Labels: TList;
  I, J, K, OldBottom, Delta: Integer;
  L: TLabel;
  C: TControl;
begin
  AForm.HandleNeeded;
  Labels := TList.Create;
  try
    for I := 0 to AForm.ControlCount - 1 do
      if (AForm.Controls[I] is TLabel) and TLabel(AForm.Controls[I]).WordWrap and
        not TLabel(AForm.Controls[I]).AutoSize then
        Labels.Add(AForm.Controls[I]);
    { Top to bottom, so each move sees the positions left by the ones above. }
    for I := 1 to Labels.Count - 1 do
    begin
      J := I;
      while (J > 0) and (TLabel(Labels[J - 1]).Top > TLabel(Labels[J]).Top) do
      begin
        Labels.Exchange(J - 1, J);
        Dec(J);
      end;
    end;
    for I := 0 to Labels.Count - 1 do
    begin
      L := TLabel(Labels[I]);
      Delta := NeededHeight(AForm, L) - L.Height;
      if Delta <= 0 then
        Continue;
      OldBottom := L.Top + L.Height;
      for K := 0 to AForm.ControlCount - 1 do
      begin
        C := AForm.Controls[K];
        if (C <> L) and (C.Top >= OldBottom) then
          C.Top := C.Top + Delta;
      end;
      L.Height := L.Height + Delta;
      AForm.ClientHeight := AForm.ClientHeight + Delta;
    end;
  finally
    Labels.Free;
  end;
end;

{ ---- buttons ---- }

const
  ButtonPadding = 24;     { design pixels: room either side of the caption }
  EdgeMargin = 8;         { design pixels kept free at a window's edge }

function Px(ADesign: Integer): Integer;
begin
  Result := MulDiv(ADesign, Screen.PixelsPerInch, 96);
end;

function CompareLeft(A, B: Pointer): Integer;
begin
  Result := TControl(A).Left - TControl(B).Left;
end;

{ The caption as shown: "&Open" is "Open", "&&" is one "&". }
function ShownCaption(const ACaption: string): string;
var
  I: Integer;
begin
  Result := '';
  I := 1;
  while I <= Length(ACaption) do
  begin
    if ACaption[I] = '&' then
    begin
      Inc(I);
      if (I <= Length(ACaption)) and (ACaption[I] = '&') then
        Result := Result + '&';
    end
    else
    begin
      Result := Result + ACaption[I];
      Inc(I);
    end;
  end;
end;

function StockButton(AOwner: TComponent; AKind: TBitBtnKind): TBitBtn;
begin
  Result := TBitBtn.Create(AOwner);
  Result.Kind := AKind;
  { Setting the kind also sets these; each dialog decides them itself. }
  Result.Caption := '';
  Result.ModalResult := mrNone;
  Result.Default := False;
  Result.Cancel := False;
end;

function IsButton(AControl: TControl): Boolean;
begin
  Result := (AControl is TButton) or (AControl is TBitBtn);
end;

function NeededWidth(AForm: TForm; AButton: TControl): Integer;
begin
  if AButton is TBitBtn then
  begin
    AForm.Canvas.Font := TBitBtn(AButton).Font;
    Result := AForm.Canvas.TextWidth(ShownCaption(TBitBtn(AButton).Caption));
    { the picture (16 design pixels) and the space after it }
    if TBitBtn(AButton).Kind <> bkCustom then
      Inc(Result, Px(16) + TBitBtn(AButton).Spacing);
  end
  else
  begin
    AForm.Canvas.Font := TButton(AButton).Font;
    Result := AForm.Canvas.TextWidth(ShownCaption(TButton(AButton).Caption));
  end;
  Inc(Result, Px(ButtonPadding));
end;

{ Makes AParent ADelta pixels wider.  A panel that fills the width of its
  window (aligned to the top, bottom or all of it) widens with the window,
  so the window is widened instead; a fixed-size box widens its own parent
  as far as it then needs. }
procedure Widen(AParent: TWinControl; ADelta: Integer);
var
  Over: Integer;
begin
  if (ADelta <= 0) or (AParent = nil) then
    Exit;
  if AParent is TCustomForm then
  begin
    AParent.ClientWidth := AParent.ClientWidth + ADelta;
    Exit;
  end;
  if AParent.Align in [alTop, alBottom, alClient] then
  begin
    Widen(AParent.Parent, ADelta);
    Exit;
  end;
  AParent.Width := AParent.Width + ADelta;
  if AParent.Parent <> nil then
  begin
    Over := AParent.Left + AParent.Width + Px(EdgeMargin) - AParent.Parent.ClientWidth;
    Widen(AParent.Parent, Over);
  end;
end;

{ True when a control of AParent other than the buttons in AGroup lies in
  the band ATop..ABottom between ALeft and ARight. }
function Occupied(AParent: TWinControl; AGroup: TList;
  ALeft, ARight, ATop, ABottom: Integer): Boolean;
var
  I: Integer;
  C: TControl;
begin
  Result := False;
  for I := 0 to AParent.ControlCount - 1 do
  begin
    C := AParent.Controls[I];
    if (AGroup.IndexOf(C) >= 0) or not C.Visible then
      Continue;
    if (C.Left < ARight) and (C.Left + C.Width > ALeft) and
      (C.Top < ABottom) and (C.Top + C.Height > ATop) then
      Exit(True);
  end;
end;

{ Moves every control of AParent (but those in AGroup) that starts at or
  right of AFrom ADelta pixels to the right. }
procedure ShiftRightOf(AParent: TWinControl; AGroup: TList; AFrom, ADelta: Integer);
var
  I: Integer;
  C: TControl;
begin
  for I := 0 to AParent.ControlCount - 1 do
  begin
    C := AParent.Controls[I];
    if (AGroup.IndexOf(C) < 0) and (C.Left >= AFrom) then
      C.Left := C.Left + ADelta;
  end;
end;

{ Widens AParent if its controls now reach into its right margin. }
procedure KeepInside(AParent: TWinControl);
var
  I, R: Integer;
begin
  R := 0;
  for I := 0 to AParent.ControlCount - 1 do
    if AParent.Controls[I].Visible and (AParent.Controls[I].Align = alNone) then
      R := Max(R, AParent.Controls[I].Left + AParent.Controls[I].Width);
  Widen(AParent, R + Px(EdgeMargin) - AParent.ClientWidth);
end;

{ A row of buttons side by side, sorted left to right. }
procedure FitRow(AForm: TForm; AParent: TWinControl; ARow: TList);
var
  I, D, OldL, OldR, NewL, X, Top, Bottom: Integer;
  NewW, Gap: array of Integer;
  B: TControl;
begin
  SetLength(NewW, ARow.Count);
  SetLength(Gap, ARow.Count);
  D := 0;
  Top := MaxInt;
  Bottom := 0;
  for I := 0 to ARow.Count - 1 do
  begin
    B := TControl(ARow[I]);
    NewW[I] := Max(B.Width, NeededWidth(AForm, B));
    Inc(D, NewW[I] - B.Width);
    if I > 0 then
      Gap[I] := B.Left - (TControl(ARow[I - 1]).Left + TControl(ARow[I - 1]).Width);
    Top := Min(Top, B.Top);
    Bottom := Max(Bottom, B.Top + B.Height);
  end;
  if D <= 0 then
    Exit;
  OldL := TControl(ARow[0]).Left;
  B := TControl(ARow[ARow.Count - 1]);
  OldR := B.Left + B.Width;
  if OldL + OldR > AParent.ClientWidth then
  begin
    { On the right: grow to the left if that is free, else widen. }
    NewL := OldL - D;
    if (NewL < Px(EdgeMargin)) or Occupied(AParent, ARow, NewL, OldL, Top, Bottom) then
    begin
      Widen(AParent, D);
      NewL := OldL;
    end;
  end
  else
  begin
    { On the left: grow to the right, moving whatever is in the way. }
    NewL := OldL;
    if Occupied(AParent, ARow, OldR, OldR + D, Top, Bottom) then
      ShiftRightOf(AParent, ARow, OldR, D);
  end;
  X := NewL;
  for I := 0 to ARow.Count - 1 do
  begin
    B := TControl(ARow[I]);
    if I > 0 then
      Inc(X, Gap[I]);
    B.SetBounds(X, B.Top, NewW[I], B.Height);
    Inc(X, NewW[I]);
  end;
  KeepInside(AParent);
end;

{ A column of buttons one above the other: all as wide as the widest needs. }
procedure FitColumn(AForm: TForm; AParent: TWinControl; ACol: TList);
var
  I, OldW, W: Integer;
  B: TControl;
begin
  OldW := 0;
  W := 0;
  for I := 0 to ACol.Count - 1 do
  begin
    B := TControl(ACol[I]);
    OldW := Max(OldW, B.Width);
    W := Max(W, NeededWidth(AForm, B));
  end;
  if W <= OldW then
    Exit;
  B := TControl(ACol[0]);
  ShiftRightOf(AParent, ACol, B.Left + OldW, W - OldW);
  for I := 0 to ACol.Count - 1 do
    TControl(ACol[I]).Width := Max(TControl(ACol[I]).Width, W);
  KeepInside(AParent);
end;

procedure FitButtonsIn(AForm: TForm; AParent: TWinControl);
var
  Buttons, Group: TList;
  I, J: Integer;
  B, O: TControl;
  Used: array of Boolean;
begin
  { Boxes and panels first: they may grow, and their parent with them. }
  for I := 0 to AParent.ControlCount - 1 do
    if (AParent.Controls[I] is TWinControl) and not IsButton(AParent.Controls[I]) then
      FitButtonsIn(AForm, TWinControl(AParent.Controls[I]));
  Buttons := TList.Create;
  Group := TList.Create;
  try
    for I := 0 to AParent.ControlCount - 1 do
      if IsButton(AParent.Controls[I]) and AParent.Controls[I].Visible then
        Buttons.Add(AParent.Controls[I]);
    SetLength(Used, Buttons.Count);
    for I := 0 to Buttons.Count - 1 do
    begin
      if Used[I] then
        Continue;
      B := TControl(Buttons[I]);
      { The buttons level with this one make a row; failing that, the ones
        lined up under it make a column; failing that, it stands alone. }
      Group.Clear;
      for J := I to Buttons.Count - 1 do
        if not Used[J] and (Abs(TControl(Buttons[J]).Top - B.Top) <= Px(4)) then
          Group.Add(Buttons[J]);
      if Group.Count < 2 then
      begin
        Group.Clear;
        for J := I to Buttons.Count - 1 do
          if not Used[J] and (Abs(TControl(Buttons[J]).Left - B.Left) <= Px(4)) then
            Group.Add(Buttons[J]);
      end;
      for J := 0 to Group.Count - 1 do
        Used[Buttons.IndexOf(Group[J])] := True;
      if Group.Count >= 2 then
      begin
        O := TControl(Group[0]);
        if Abs(TControl(Group[1]).Top - O.Top) <= Px(4) then
        begin
          Group.Sort(@CompareLeft);
          FitRow(AForm, AParent, Group);
        end
        else
          FitColumn(AForm, AParent, Group);
      end
      else
        FitRow(AForm, AParent, Group);
    end;
  finally
    Group.Free;
    Buttons.Free;
  end;
end;

procedure FitButtons(AForm: TForm);
begin
  AForm.HandleNeeded;
  FitButtonsIn(AForm, AForm);
end;

procedure FitToText(AForm: TForm);
begin
  FitButtons(AForm);
  FitWrappedLabels(AForm);
end;

end.
