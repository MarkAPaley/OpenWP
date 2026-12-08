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
  Forms;

{ Call after the dialog is built and its ClientHeight set, before ShowModal.
  Looks at the word-wrapped, fixed-size labels placed directly on AForm. }
procedure FitWrappedLabels(AForm: TForm);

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
  Classes, Types, Controls, StdCtrls, LCLType, LCLIntf;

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

end.
