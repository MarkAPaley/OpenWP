unit LineDialog;

{ The Horizontal Line dialog, after WordPerfect's: where the line goes
  across (full, left, right, centred, or set from the page's left edge),
  how long and thick it is, its style, and the space above and below it.
  Lengths are typed in inches or with a unit (TryParseLength); an empty box
  is the automatic value.  Built in code, so it needs no form resource. }

{$I defines.inc}

interface

uses
  DocumentTokens;

{ Shows AOptions and puts the new ones there.  True on OK; a length that
  cannot be read is reported and the dialog stays open. }
function AskHorzLine(var AOptions: THorzLineOptions): Boolean;

implementation

uses
  Buttons, Classes, SysUtils, Forms, Controls, StdCtrls, DialogFit, UIStrings;

type
  TLineForm = class(TForm)
  public
    AlignBox, StyleBox: TComboBox;
    PosEdit, LenEdit: TEdit;
    PosLabel, LenLabel: TLabel;
    procedure AlignChanged(Sender: TObject);
  end;

procedure TLineForm.AlignChanged(Sender: TObject);
begin
  PosEdit.Enabled := AlignBox.ItemIndex = Ord(laSet);
  PosLabel.Enabled := PosEdit.Enabled;
  LenEdit.Enabled := AlignBox.ItemIndex <> Ord(laFull);
  LenLabel.Enabled := LenEdit.Enabled;
end;

{ A length in inches, as the boxes show it; '' for none. }
function LengthText(APoints: Double; AShown: Boolean): string;
begin
  if AShown then
    Result := FormatFloat('0.####', APoints / 72) + '"'
  else
    Result := '';
end;

{ The box's length: AEmpty when the box is empty; False when the text is
  not a length, or is negative. }
function ReadLength(AEdit: TEdit; AEmpty: Double; out APoints: Double): Boolean;
begin
  if Trim(AEdit.Text) = '' then
  begin
    APoints := AEmpty;
    Exit(True);
  end;
  Result := TryParseLength(UTF8Decode(AEdit.Text), APoints) and (APoints >= 0) and
    (APoints <= 72 * 50);
end;

function AskHorzLine(var AOptions: THorzLineOptions): Boolean;
const
  LabelW = 220;
  BoxX = 240;
  BoxW = 180;
  RowH = 36;
var
  F: TLineForm;
  Y: Integer;
  Help: TLabel;
  ThickEdit, AboveEdit, BelowEdit: TEdit;
  Ok, Cancel: TBitBtn;
  O: THorzLineOptions;
  Bad: TEdit;

  function AddLabel(const ACaption: string; AFocus: TWinControl): TLabel;
  begin
    Result := TLabel.Create(F);
    Result.Parent := F;
    Result.Caption := ACaption;
    Result.FocusControl := AFocus;
    { Wrapped, so that a long translation grows down, not under the box. }
    Result.AutoSize := False;
    Result.WordWrap := True;
    Result.SetBounds(12, Y + 4, LabelW, 20);
  end;

  function AddEdit(const AText: string): TEdit;
  begin
    Result := TEdit.Create(F);
    Result.Parent := F;
    Result.Text := AText;
    Result.SetBounds(BoxX, Y, BoxW, 28);
  end;

  function AddCombo: TComboBox;
  begin
    Result := TComboBox.Create(F);
    Result.Parent := F;
    Result.Style := csDropDownList;
    Result.SetBounds(BoxX, Y, BoxW, 28);
  end;

begin
  Result := False;
  F := TLineForm.CreateNew(nil);
  try
    F.Caption := rsLineTitle;
    F.BorderStyle := bsDialog;
    F.Position := poMainFormCenter;
    F.ClientWidth := 440;
    Y := 14;

    F.AlignBox := AddCombo;
    F.AlignBox.Items.Add(rsLineAlignFull);
    F.AlignBox.Items.Add(rsLineAlignLeft);
    F.AlignBox.Items.Add(rsLineAlignRight);
    F.AlignBox.Items.Add(rsLineAlignCenter);
    F.AlignBox.Items.Add(rsLineAlignSet);
    F.AlignBox.ItemIndex := Ord(AOptions.Align);
    F.AlignBox.OnChange := @F.AlignChanged;
    AddLabel(rsLinePosition, F.AlignBox);
    Inc(Y, RowH);

    F.PosEdit := AddEdit(LengthText(AOptions.Position, AOptions.Align = laSet));
    F.PosLabel := AddLabel(rsLineSetPosition, F.PosEdit);
    Inc(Y, RowH);

    F.LenEdit := AddEdit(LengthText(AOptions.Length, AOptions.Length > 0));
    F.LenLabel := AddLabel(rsLineLength, F.LenEdit);
    Inc(Y, RowH);

    F.StyleBox := AddCombo;
    F.StyleBox.Items.Add(rsLineStyleSingle);
    F.StyleBox.Items.Add(rsLineStyleDouble);
    F.StyleBox.Items.Add(rsLineStyleDashed);
    F.StyleBox.Items.Add(rsLineStyleDotted);
    F.StyleBox.Items.Add(rsLineStyleThick);
    F.StyleBox.Items.Add(rsLineStyleExtraThick);
    F.StyleBox.Items.Add(rsLineStyleThickThin);
    F.StyleBox.Items.Add(rsLineStyleThinThick);
    F.StyleBox.ItemIndex := Ord(AOptions.Style);
    AddLabel(rsLineStyle, F.StyleBox);
    Inc(Y, RowH);

    ThickEdit := AddEdit(LengthText(AOptions.Thickness, AOptions.Thickness > 0));
    AddLabel(rsLineThickness, ThickEdit);
    Inc(Y, RowH);

    AboveEdit := AddEdit(LengthText(AOptions.SpaceAbove, AOptions.SpaceAbove >= 0));
    AddLabel(rsLineSpaceAbove, AboveEdit);
    Inc(Y, RowH);

    BelowEdit := AddEdit(LengthText(AOptions.SpaceBelow, AOptions.SpaceBelow >= 0));
    AddLabel(rsLineSpaceBelow, BelowEdit);
    Inc(Y, RowH);

    Help := TLabel.Create(F);
    Help.Parent := F;
    Help.AutoSize := False;
    Help.WordWrap := True;
    Help.Caption := rsLineHelp;
    Help.SetBounds(12, Y, 416, 4);
    Inc(Y, 4 + 16);

    Ok := StockButton(F, bkOK);
    Ok.Parent := F;
    Ok.Caption := rsOK;
    Ok.Default := True;
    Ok.ModalResult := mrNone;       { set below, after the boxes are checked }
    Ok.SetBounds(F.ClientWidth - 180, Y, 80, 28);
    Cancel := StockButton(F, bkCancel);
    Cancel.Parent := F;
    Cancel.Caption := rsCancel;
    Cancel.ModalResult := mrCancel;
    Cancel.Cancel := True;
    Cancel.SetBounds(F.ClientWidth - 92, Y, 80, 28);
    F.ClientHeight := Y + 28 + 14;
    F.AlignChanged(nil);
    F.ActiveControl := F.AlignBox;

    ScaleToScreen(F);
    FitToText(F);
    repeat
      Ok.ModalResult := mrOk;
      if F.ShowModal <> mrOk then
        Exit;
      O := AOptions;
      O.Align := TLineAlign(F.AlignBox.ItemIndex);
      O.Style := TLineStyle(F.StyleBox.ItemIndex);
      Bad := nil;
      if O.Align = laSet then
      begin
        if (Trim(F.PosEdit.Text) = '') or not ReadLength(F.PosEdit, 0, O.Position) then
          Bad := F.PosEdit;
      end
      else
        O.Position := 0;
      if O.Align = laFull then
        O.Length := 0
      else if not ReadLength(F.LenEdit, 0, O.Length) then
        Bad := F.LenEdit;
      if not ReadLength(ThickEdit, 0, O.Thickness) then
        Bad := ThickEdit;
      if not ReadLength(AboveEdit, -1, O.SpaceAbove) then
        Bad := AboveEdit;
      if not ReadLength(BelowEdit, -1, O.SpaceBelow) then
        Bad := BelowEdit;
      if Bad = nil then
      begin
        AOptions := O;
        Exit(True);
      end;
      Application.MessageBox(PChar(rsNotALength), PChar(rsLineTitle), 0);
      F.ActiveControl := Bad;
    until False;
  finally
    F.Free;
  end;
end;

end.
