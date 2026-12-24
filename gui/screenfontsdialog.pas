unit ScreenFontsDialog;

{ View > Screen fonts: the font, size and boldness of the two things in the
  main window that are text the program draws itself, the Reveal Codes pane
  and the status bar, for comfort over long hours.  (The document's own text
  has the zoom; menus and dialogs follow the system's text size.)

  Each row shows its current choice in that very font, with Change... (the
  program's Font dialog), Bold and Default. }

{$I defines.inc}

interface

uses
  Buttons, Classes, SysUtils, Forms, Controls, StdCtrls, ExtCtrls, Graphics,
  FontDialog;

type
  { Name '' and Size 0 mean the default. }
  TScreenFont = record
    Name: string;
    Size: Integer;
    Bold: Boolean;
  end;

{ AReveal and AStatus hold the current choices and receive the new ones;
  ARevealDefault describes the Reveal Codes default, for the preview (the
  status bar's default is the system's font, whose name and size the system
  does not always tell).  APlace is the Font dialog's place, as for AskFont.
  True on OK. }
function AskScreenFonts(var AReveal, AStatus: TScreenFont;
  const ARevealDefault: TScreenFont; var APlace: TFontDialogPlace): Boolean;

implementation

uses
  OwnedObjects, Math, DocumentTokens, DialogFit, UIStrings;

const
  MinSize = 6;
  MaxSize = 48;
  { What a percentage is of when the default's size is not known. }
  UnknownSize = 10;
  { Accents above, descenders below: with the caption, the sample's height. }
  TallText: string = 'ÉWgjy';

type
  TFontRow = class
  public
    Bold: TCheckBox;
    Font, Default: TScreenFont;
    MinHeight: Integer;     { the sample's height as laid out; never less }
    Place: ^TFontDialogPlace;
    Sample: TLabel;
    procedure BoldClick(Sender: TObject);
    procedure ChangeClick(Sender: TObject);
    procedure DefaultClick(Sender: TObject);
    procedure FitSample;
    procedure Show;
  end;

procedure TFontRow.BoldClick(Sender: TObject);
begin
  Font.Bold := Bold.Checked;
  Show;
end;

procedure TFontRow.ChangeClick(Sender: TObject);
var
  Families: TStringList;
  FamiliesOwner: specialize TOwned<TStringList>;
  Family, SizeText: string;
  S: TFontSize;
  I: Integer;
begin
  Family := Font.Name;
  if Family = '' then
    Family := Default.Name;
  if Font.Size > 0 then
    SizeText := IntToStr(Font.Size) + 'pt'
  else if Default.Size > 0 then
    SizeText := IntToStr(Default.Size) + 'pt'
  else
    SizeText := '';
  Families := FamiliesOwner.Own(TStringList.Create);
  Families.CaseSensitive := False;
  Families.Sorted := True;
  Families.Duplicates := dupIgnore;
  for I := 0 to Screen.Fonts.Count - 1 do
    if (Trim(Screen.Fonts[I]) <> '') and (Screen.Fonts[I][1] <> '@') then
      Families.Add(Trim(Screen.Fonts[I]));
  if not AskFont(Families, Family, SizeText, Place^) then
    Exit;
  if Trim(Family) <> '' then
    Font.Name := Trim(Family);
  { A size in points; a percentage is of the default size. }
  if TryParseFontSize(UTF8Decode(SizeText), S) then
  begin
    if S.Mode = fsmAbsolute then
      Font.Size := EnsureRange(Round(S.Value), MinSize, MaxSize)
    else
    begin
      if Default.Size > 0 then
        I := Default.Size
      else
        I := UnknownSize;
      Font.Size := EnsureRange(Round(I * S.Value / 100), MinSize, MaxSize);
    end;
  end;
  Show;
end;

procedure TFontRow.DefaultClick(Sender: TObject);
begin
  Font := Default;
  Font.Name := '';
  Font.Size := 0;
  Show;
end;

{ Makes the sample as tall as its text needs (a large font is not cut off),
  or back to its first height, moving what is below it and growing or
  shrinking the dialog by as much.  MinHeight is 0 until the dialog is laid
  out and scaled, so nothing moves before then. }
procedure TFontRow.FitSample;
var
  B: TBitmap;
  BOwner: specialize TOwned<TBitmap>;
  Need, Delta, I: Integer;
  F: TWinControl;
  C: TControl;
begin
  if MinHeight <= 0 then
    Exit;
  B := BOwner.Own(TBitmap.Create);
  B.Canvas.Font.Assign(Sample.Font);
  Need := B.Canvas.TextHeight(TallText + string(Sample.Caption)) +
    Sample.Scale96ToFont(12);
  Need := Max(Need, MinHeight);
  Delta := Need - Sample.Height;
  if Delta = 0 then
    Exit;
  F := Sample.Parent;
  F.DisableAlign;
  try
    for I := 0 to F.ControlCount - 1 do
    begin
      C := F.Controls[I];
      if (C <> Sample) and (C.Top > Sample.Top) then
        C.Top := C.Top + Delta;
    end;
    Sample.Height := Need;
    F.ClientHeight := F.ClientHeight + Delta;
  finally
    F.EnableAlign;
  end;
end;

{ What the row stands for: the chosen font, or the default where nothing is
  chosen.  A default without a name (the system's font) is shown in itself,
  called only "(default)". }
procedure TFontRow.Show;
var
  Name: string;
  Size: Integer;
begin
  Name := Font.Name;
  if Name = '' then
    Name := Default.Name;
  Size := Font.Size;
  if Size <= 0 then
    Size := Default.Size;
  if Name <> '' then
    Sample.Font.Name := Name
  else
    Sample.Font.Name := 'default';
  Sample.Font.Size := Max(Size, 0);
  if Font.Bold then
    Sample.Font.Style := [fsBold]
  else
    Sample.Font.Style := [];
  if (Name <> '') and (Size > 0) then
    Sample.Caption := Format(rsScreenFontSample, [Name, Size])
  else if Name <> '' then
    Sample.Caption := Name
  else if Size > 0 then
    Sample.Caption := Format(rsScreenFontSample, [rsScreenFontIsDefault, Size])
  else
    Sample.Caption := '';
  if (Font.Name = '') and (Font.Size <= 0) then
    Sample.Caption := Trim(Sample.Caption + '  ' + rsScreenFontIsDefault);
  Bold.OnClick := nil;
  Bold.Checked := Font.Bold;
  Bold.OnClick := @BoldClick;
  FitSample;
end;

function AskScreenFonts(var AReveal, AStatus: TScreenFont;
  const ARevealDefault: TScreenFont; var APlace: TFontDialogPlace): Boolean;
var
  F: TForm;
  Rows: array[0..1] of TFontRow;
  Y, I: Integer;
  Lbl: TLabel;
  B: TButton;
  Ok, Cancel: TBitBtn;
  Note: TLabel;
const
  RowH = 64;
begin
  F := TForm.CreateNew(nil);
  Rows[0] := TFontRow.Create;
  Rows[1] := TFontRow.Create;
  try
    F.Caption := rsScreenFontsTitle;
    F.BorderStyle := bsDialog;
    F.Position := poMainFormCenter;
    F.ClientWidth := 520;
    Y := 12;
    for I := 0 to 1 do
    begin
      if I = 0 then
      begin
        Rows[I].Font := AReveal;
        Rows[I].Default := ARevealDefault;
      end
      else
      begin
        Rows[I].Font := AStatus;
        Rows[I].Default.Name := '';
        Rows[I].Default.Size := 0;
        Rows[I].Default.Bold := False;
      end;
      Rows[I].Place := @APlace;
      Lbl := TLabel.Create(F);
      Lbl.Parent := F;
      if I = 0 then
        Lbl.Caption := rsScreenFontReveal
      else
        Lbl.Caption := rsScreenFontStatus;
      Lbl.Font.Style := [fsBold];
      Lbl.SetBounds(12, Y, 300, 20);
      Rows[I].Sample := TLabel.Create(F);
      Rows[I].Sample.Parent := F;
      Rows[I].Sample.AutoSize := False;
      Rows[I].Sample.Layout := tlCenter;
      Rows[I].Sample.Color := clWindow;
      Rows[I].Sample.Transparent := False;
      Rows[I].Sample.SetBounds(12, Y + 22, 496, RowH - 20);
      Inc(Y, RowH + 8);
      B := TButton.Create(F);
      B.Parent := F;
      B.Caption := rsScreenFontChange;
      B.OnClick := @Rows[I].ChangeClick;
      B.SetBounds(12, Y, 110, 28);
      Rows[I].Bold := TCheckBox.Create(F);
      Rows[I].Bold.Parent := F;
      Rows[I].Bold.Caption := rsScreenFontBold;
      Rows[I].Bold.SetBounds(140, Y + 4, 120, 22);
      B := TButton.Create(F);
      B.Parent := F;
      B.Caption := rsScreenFontDefault;
      B.OnClick := @Rows[I].DefaultClick;
      B.SetBounds(398, Y, 110, 28);
      Inc(Y, 28 + 20);
    end;
    Note := TLabel.Create(F);
    Note.Parent := F;
    Note.AutoSize := False;
    Note.WordWrap := True;
    Note.Caption := rsScreenFontsNote;
    Note.SetBounds(12, Y, 496, 40);
    Y := Note.Top + Note.Height + 12;
    Ok := StockButton(F, bkOK);
    Ok.Parent := F;
    Ok.Caption := rsOK;
    Ok.ModalResult := mrOk;
    Ok.Default := True;
    Ok.SetBounds(F.ClientWidth - 180, Y, 80, 28);
    Cancel := StockButton(F, bkCancel);
    Cancel.Parent := F;
    Cancel.Caption := rsCancel;
    Cancel.ModalResult := mrCancel;
    Cancel.Cancel := True;
    Cancel.SetBounds(F.ClientWidth - 92, Y, 80, 28);
    F.ClientHeight := Y + 40;

    ScaleToScreen(F);
    FitToText(F);
    { After scaling: the samples' font sizes are points, not pixels. }
    Rows[0].MinHeight := Rows[0].Sample.Height;
    Rows[1].MinHeight := Rows[1].Sample.Height;
    Rows[0].Show;
    Rows[1].Show;
    Result := F.ShowModal = mrOk;
    if Result then
    begin
      AReveal := Rows[0].Font;
      AStatus := Rows[1].Font;
    end;
  finally
    Rows[0].Free;
    Rows[1].Free;
    F.Free;
  end;
end;

end.
