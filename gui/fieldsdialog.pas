unit FieldsDialog;

{ A small dialog that asks for several text values at once, built in code so
  it needs no form resource. }

{$I defines.inc}

interface

uses
  Buttons, Classes, SysUtils, Forms, Controls, StdCtrls, Graphics, UIStrings;

{ Shows one labelled edit box per label.  AValues holds the initial values and
  receives the edited ones.  Returns True on OK. }
function AskFields(const ACaption: string; const ALabels: array of string;
  var AValues: array of string): Boolean;

{ Shows a drop-down list of AItems that can also be typed into: as the user
  types, the first matching item is filled in (typeahead).  AValue holds the
  initial text and receives the text on OK; it need not be in the list.
  Returns True on OK. }
function AskChoice(const ACaption, APrompt: string; AItems: TStrings;
  var AValue: string): Boolean;

implementation

uses
  DialogFit;

function AskChoice(const ACaption, APrompt: string; AItems: TStrings;
  var AValue: string): Boolean;
var
  F: TForm;
  Lbl: TLabel;
  Box: TComboBox;
  Ok, Cancel: TBitBtn;
begin
  Result := False;
  F := TForm.CreateNew(nil);
  try
    F.Caption := ACaption;
    F.BorderStyle := bsDialog;
    F.Position := poScreenCenter;
    F.ClientWidth := 400;
    Lbl := TLabel.Create(F);
    Lbl.Parent := F;
    Lbl.Caption := APrompt;
    Lbl.WordWrap := True;
    Lbl.SetBounds(12, 14, 376, 36);
    Box := TComboBox.Create(F);
    Box.Parent := F;
    Box.Style := csDropDown;
    Box.AutoComplete := True;
    Box.DropDownCount := 16;
    Box.Items.Assign(AItems);
    Box.SetBounds(12, 56, 376, 28);
    Box.Text := AValue;
    Ok := StockButton(F, bkOK);
    Ok.Parent := F;
    Ok.Caption := rsOK;
    Ok.ModalResult := mrOk;
    Ok.Default := True;
    Ok.SetBounds(F.ClientWidth - 180, 100, 80, 28);
    Cancel := StockButton(F, bkCancel);
    Cancel.Parent := F;
    Cancel.Caption := rsCancel;
    Cancel.ModalResult := mrCancel;
    Cancel.Cancel := True;
    Cancel.SetBounds(F.ClientWidth - 92, 100, 80, 28);
    F.ClientHeight := 140;
    F.ActiveControl := Box;
    ScaleToScreen(F);
    FitToText(F);
    if F.ShowModal = mrOk then
    begin
      AValue := Box.Text;
      Result := True;
    end;
  finally
    F.Free;
  end;
end;

{ How many lines AText takes when wrapped at spaces to AWidth pixels. }
function WrappedLines(ACanvas: TCanvas; const AText: string; AWidth: Integer): Integer;
var
  Words: TStringArray;
  Line, Trial: string;
  I: Integer;
begin
  Result := 1;
  Line := '';
  Words := AText.Split([' ']);
  for I := 0 to High(Words) do
  begin
    if Line = '' then
      Trial := Words[I]
    else
      Trial := Line + ' ' + Words[I];
    if (Line <> '') and (ACanvas.TextWidth(Trial) > AWidth) then
    begin
      Inc(Result);
      Line := Words[I];
    end
    else
      Line := Trial;
  end;
end;

{ Each label stands above its edit box, wrapped to the dialog's width, so a
  label of any length can be read. }
function AskFields(const ACaption: string; const ALabels: array of string;
  var AValues: array of string): Boolean;
const
  Margin = 12;
  FieldWidth = 466;
var
  F: TForm;
  Edits: array of TEdit;
  Lbl: TLabel;
  Ok, Cancel: TBitBtn;
  Bmp: TBitmap;
  I, Y, H, LineH: Integer;
begin
  Result := False;
  F := TForm.CreateNew(nil);
  Bmp := TBitmap.Create;
  try
    F.Caption := ACaption;
    F.BorderStyle := bsDialog;
    F.Position := poScreenCenter;
    F.ClientWidth := FieldWidth + 2 * Margin;
    Bmp.Canvas.Font.Assign(F.Font);
    LineH := DesignPx(F, Bmp.Canvas.TextHeight('Ag')) + 2;
    Y := Margin;
    Edits := nil;
    SetLength(Edits, Length(ALabels));
    for I := 0 to High(ALabels) do
    begin
      H := LineH * WrappedLines(Bmp.Canvas, ALabels[I], ScreenPx(F, FieldWidth - 8));
      Lbl := TLabel.Create(F);
      Lbl.Parent := F;
      Lbl.AutoSize := False;
      Lbl.WordWrap := True;
      Lbl.Caption := ALabels[I];
      Lbl.SetBounds(Margin, Y, FieldWidth, H);
      Inc(Y, H + 2);
      Edits[I] := TEdit.Create(F);
      Edits[I].Parent := F;
      Edits[I].SetBounds(Margin, Y, FieldWidth, 26);
      Edits[I].Text := AValues[I];
      Lbl.FocusControl := Edits[I];
      Inc(Y, 26 + 12);
    end;
    Inc(Y, 4);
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
    if High(Edits) >= 0 then
      F.ActiveControl := Edits[0];
    ScaleToScreen(F);
    FitToText(F);
    if F.ShowModal = mrOk then
    begin
      for I := 0 to High(Edits) do
        AValues[I] := Edits[I].Text;
      Result := True;
    end;
  finally
    Bmp.Free;
    F.Free;
  end;
end;

end.
