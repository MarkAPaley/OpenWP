unit NoteSepDialog;

{ The Footnote Separator dialog, after WordPerfect's Footnote Options >
  Separator: where the line above the footnotes goes across the text
  (left, centred, right, or the full width), how long it is, its style, the
  space above and below it, and the space between two footnotes.  Lengths
  are typed in inches or with a unit (TryParseLength).  Built in code, so
  it needs no form resource. }

{$I defines.inc}

interface

uses
  DocumentTokens;

{ Shows ASep and puts the new options there.  True on OK; a length that
  cannot be read is reported and the dialog stays open.  Defaults puts
  back OpenWP's own separator (a 2" single line at the left). }
function AskNoteSeparator(var ASep: TNoteSeparator): Boolean;

implementation

uses
  Buttons, Classes, SysUtils, Math, Forms, Controls, StdCtrls, DialogFit, UIStrings;

const
  { The positions offered, in the order of the list. }
  Aligns: array[0..3] of TLineAlign = (laLeft, laCenter, laRight, laFull);

type
  TSepForm = class(TForm)
  public
    AlignBox, StyleBox: TComboBox;
    LenEdit, AboveEdit, BelowEdit, SpacingEdit: TEdit;
    LenLabel: TLabel;
    procedure AlignChanged(Sender: TObject);
    procedure DefaultsClick(Sender: TObject);
    procedure ShowSep(const ASep: TNoteSeparator);
  end;

function AlignIndex(AAlign: TLineAlign): Integer;
var
  I: Integer;
begin
  for I := 0 to High(Aligns) do
    if Aligns[I] = AAlign then
      Exit(I);
  Result := 0;
end;

{ A length in inches, as the boxes show it. }
function LengthText(APoints: Double): string;
begin
  Result := FormatFloat('0.####', APoints / 72) + '"';
end;

{ The box's length; False when the text is empty, not a length, negative
  or over 50 inches. }
function ReadLength(AEdit: TEdit; out APoints: Double): Boolean;
begin
  Result := (Trim(AEdit.Text) <> '') and TryParseLength(UTF8Decode(AEdit.Text), APoints) and
    (APoints >= 0) and (APoints <= 72 * 50);
end;

procedure TSepForm.AlignChanged(Sender: TObject);
begin
  LenEdit.Enabled := Aligns[Max(0, AlignBox.ItemIndex)] <> laFull;
  LenLabel.Enabled := LenEdit.Enabled;
end;

procedure TSepForm.DefaultsClick(Sender: TObject);
begin
  ShowSep(DefaultNoteSeparator);
end;

procedure TSepForm.ShowSep(const ASep: TNoteSeparator);
begin
  AlignBox.ItemIndex := AlignIndex(ASep.Align);
  StyleBox.ItemIndex := Ord(ASep.Style);
  LenEdit.Text := LengthText(ASep.Length);
  AboveEdit.Text := LengthText(ASep.SpaceAbove);
  BelowEdit.Text := LengthText(ASep.SpaceBelow);
  SpacingEdit.Text := LengthText(ASep.NoteSpacing);
  AlignChanged(nil);
end;

function AskNoteSeparator(var ASep: TNoteSeparator): Boolean;
const
  LabelW = 220;
  BoxX = 240;
  BoxW = 180;
  RowH = 36;
var
  F: TSepForm;
  Y: Integer;
  Help: TLabel;
  Ok, Cancel: TBitBtn;
  Defaults: TButton;
  S: TNoteSeparator;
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

  function AddEdit: TEdit;
  begin
    Result := TEdit.Create(F);
    Result.Parent := F;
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
  F := TSepForm.CreateNew(nil);
  try
    F.Caption := rsNoteSepTitle;
    F.BorderStyle := bsDialog;
    F.Position := poMainFormCenter;
    F.ClientWidth := 440;
    Y := 14;

    F.AlignBox := AddCombo;
    F.AlignBox.Items.Add(rsLineAlignLeft);
    F.AlignBox.Items.Add(rsLineAlignCenter);
    F.AlignBox.Items.Add(rsLineAlignRight);
    F.AlignBox.Items.Add(rsNoteSepFull);
    F.AlignBox.OnChange := @F.AlignChanged;
    AddLabel(rsLinePosition, F.AlignBox);
    Inc(Y, RowH);

    F.LenEdit := AddEdit;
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
    AddLabel(rsLineStyle, F.StyleBox);
    Inc(Y, RowH);

    F.AboveEdit := AddEdit;
    AddLabel(rsLineSpaceAbove, F.AboveEdit);
    Inc(Y, RowH);

    F.BelowEdit := AddEdit;
    AddLabel(rsLineSpaceBelow, F.BelowEdit);
    Inc(Y, RowH);

    F.SpacingEdit := AddEdit;
    AddLabel(rsNoteSepSpacing, F.SpacingEdit);
    Inc(Y, RowH);

    Help := TLabel.Create(F);
    Help.Parent := F;
    Help.AutoSize := False;
    Help.WordWrap := True;
    Help.Caption := rsNoteSepHelp;
    Help.SetBounds(12, Y, 416, 4);
    Inc(Y, 4 + 16);

    Defaults := TButton.Create(F);
    Defaults.Parent := F;
    Defaults.Caption := rsNoteSepDefaults;
    Defaults.AutoSize := True;
    Defaults.OnClick := @F.DefaultsClick;
    Defaults.SetBounds(12, Y, 80, 28);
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
    F.ShowSep(ASep);
    F.ActiveControl := F.AlignBox;

    ScaleToScreen(F);
    FitToText(F);
    repeat
      Ok.ModalResult := mrOk;
      if F.ShowModal <> mrOk then
        Exit;
      S := ASep;
      S.Align := Aligns[Max(0, F.AlignBox.ItemIndex)];
      S.Style := TLineStyle(Max(0, F.StyleBox.ItemIndex));
      Bad := nil;
      { A full-width line keeps the length it had, for when it is moved
        back to one side. }
      if (S.Align <> laFull) and (not ReadLength(F.LenEdit, S.Length) or (S.Length <= 0)) then
        Bad := F.LenEdit;
      if not ReadLength(F.AboveEdit, S.SpaceAbove) then
        Bad := F.AboveEdit;
      if not ReadLength(F.BelowEdit, S.SpaceBelow) then
        Bad := F.BelowEdit;
      if not ReadLength(F.SpacingEdit, S.NoteSpacing) then
        Bad := F.SpacingEdit;
      if Bad = nil then
      begin
        ASep := S;
        Exit(True);
      end;
      Application.MessageBox(PChar(rsNotALength), PChar(rsNoteSepTitle), 0);
      F.ActiveControl := Bad;
    until False;
  finally
    F.Free;
  end;
end;

end.
