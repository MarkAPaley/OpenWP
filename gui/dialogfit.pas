unit DialogFit;

{ The dialogs are built in code with fixed positions.  Their word-wrapped
  explanation labels are given a height that fits the text in the font the
  dialog was laid out with; with a larger desktop font the text needs more
  lines and the end is cut off.  FitWrappedLabels measures each such label
  in the font it will really be drawn with, makes it tall enough, and moves
  everything below it down (and the dialog with it). }

{$I defines.inc}

interface

uses
  Forms;

{ Call after the dialog is built and its ClientHeight set, before ShowModal.
  Looks at the word-wrapped, fixed-size labels placed directly on AForm. }
procedure FitWrappedLabels(AForm: TForm);

implementation

uses
  Classes, Types, Controls, StdCtrls, LCLType, LCLIntf;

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
