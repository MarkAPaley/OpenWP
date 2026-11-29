unit FieldsDialog;

{ A small dialog that asks for several text values at once, built in code so
  it needs no form resource. }

{$I defines.inc}

interface

uses
  Classes, SysUtils, Forms, Controls, StdCtrls, Graphics;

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

function AskFields(const ACaption: string; const ALabels: array of string;
  var AValues: array of string): Boolean;
const
  RowHeight = 30;
  LabelWidth = 250;
var
  F: TForm;
  Edits: array of TEdit;
  Lbl: TLabel;
  Ok, Cancel: TButton;
  I, Y: Integer;
begin
  Result := False;
  F := TForm.CreateNew(nil);
  try
    F.Caption := ACaption;
    F.BorderStyle := bsDialog;
    F.Position := poScreenCenter;
    F.ClientWidth := 490;
    Y := 14;
    Edits := nil;
    SetLength(Edits, Length(ALabels));
    for I := 0 to High(ALabels) do
    begin
      Lbl := TLabel.Create(F);
      Lbl.Parent := F;
      Lbl.Caption := ALabels[I];
      Lbl.SetBounds(12, Y + 4, LabelWidth, 20);
      Edits[I] := TEdit.Create(F);
      Edits[I].Parent := F;
      Edits[I].SetBounds(12 + LabelWidth + 8, Y, 200, 24);
      Edits[I].Text := AValues[I];
      Inc(Y, RowHeight);
    end;
    Inc(Y, 8);
    Ok := TButton.Create(F);
    Ok.Parent := F;
    Ok.Caption := 'OK';
    Ok.ModalResult := mrOk;
    Ok.Default := True;
    Ok.SetBounds(F.ClientWidth - 180, Y, 80, 28);
    Cancel := TButton.Create(F);
    Cancel.Parent := F;
    Cancel.Caption := 'Cancel';
    Cancel.ModalResult := mrCancel;
    Cancel.Cancel := True;
    Cancel.SetBounds(F.ClientWidth - 92, Y, 80, 28);
    F.ClientHeight := Y + 40;
    if High(Edits) >= 0 then
      F.ActiveControl := Edits[0];
    if F.ShowModal = mrOk then
    begin
      for I := 0 to High(Edits) do
        AValues[I] := Edits[I].Text;
      Result := True;
    end;
  finally
    F.Free;
  end;
end;

function AskChoice(const ACaption, APrompt: string; AItems: TStrings;
  var AValue: string): Boolean;
var
  F: TForm;
  Lbl: TLabel;
  Box: TComboBox;
  Ok, Cancel: TButton;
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
    Ok := TButton.Create(F);
    Ok.Parent := F;
    Ok.Caption := 'OK';
    Ok.ModalResult := mrOk;
    Ok.Default := True;
    Ok.SetBounds(F.ClientWidth - 180, 100, 80, 28);
    Cancel := TButton.Create(F);
    Cancel.Parent := F;
    Cancel.Caption := 'Cancel';
    Cancel.ModalResult := mrCancel;
    Cancel.Cancel := True;
    Cancel.SetBounds(F.ClientWidth - 92, 100, 80, 28);
    F.ClientHeight := 140;
    F.ActiveControl := Box;
    if F.ShowModal = mrOk then
    begin
      AValue := Box.Text;
      Result := True;
    end;
  finally
    F.Free;
  end;
end;

end.
