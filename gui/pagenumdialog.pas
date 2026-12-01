unit PageNumDialog;

{ Format > Page numbering: where the page number is printed and in what
  style, and whether the code goes at the caret (from this page on) or at the
  start of the document.  Built in code, so it needs no form resource. }

{$I defines.inc}

interface

uses
  Classes, SysUtils, Forms, Controls, StdCtrls, DocumentTokens;

{ APosition and AStyle are shown and receive the choice.  AWholeDocument is
  shown when AAskScope (a new code; not when changing one in Reveal Codes)
  and receives the choice.  Returns True on OK. }
function AskPageNumbering(var APosition: TPageNumPosition; var AStyle: TPageNumStyle;
  var AWholeDocument: Boolean; AAskScope: Boolean): Boolean;

implementation

uses
  DialogFit;

function AskPageNumbering(var APosition: TPageNumPosition; var AStyle: TPageNumStyle;
  var AWholeDocument: Boolean; AAskScope: Boolean): Boolean;
var
  F: TForm;
  L1, L2, Hint: TLabel;
  PosBox, StyleBox: TComboBox;
  Whole, Here: TRadioButton;
  Ok, Cancel: TButton;
  P: TPageNumPosition;
  S: TPageNumStyle;
  Y: Integer;
begin
  Result := False;
  F := TForm.CreateNew(nil);
  try
    F.Caption := 'Page Numbering';
    F.BorderStyle := bsDialog;
    F.Position := poScreenCenter;
    F.ClientWidth := 440;

    L1 := TLabel.Create(F);
    L1.Parent := F;
    L1.Caption := 'Position:';
    L1.SetBounds(12, 18, 120, 20);
    PosBox := TComboBox.Create(F);
    PosBox.Parent := F;
    PosBox.Style := csDropDownList;
    for P := Low(P) to High(P) do
      PosBox.Items.Add(UTF8Encode(PageNumPositionCaption(P)));
    PosBox.ItemIndex := Ord(APosition);
    PosBox.SetBounds(140, 14, 288, 28);

    L2 := TLabel.Create(F);
    L2.Parent := F;
    L2.Caption := 'Numbers:';
    L2.SetBounds(12, 54, 120, 20);
    StyleBox := TComboBox.Create(F);
    StyleBox.Parent := F;
    StyleBox.Style := csDropDownList;
    for S := Low(S) to High(S) do
      StyleBox.Items.Add(UTF8Encode(PageNumStyleSample(S)));
    StyleBox.ItemIndex := Ord(AStyle);
    StyleBox.SetBounds(140, 50, 288, 28);

    Hint := TLabel.Create(F);
    Hint.Parent := F;
    Hint.AutoSize := False;
    Hint.WordWrap := True;
    Hint.Caption := 'The number is printed in the middle of the top or bottom margin.  ' +
      'Outside corner: on the right of odd pages and the left of even ones.';
    Hint.SetBounds(12, 86, 416, 40);

    Y := 132;
    Whole := nil;
    Here := nil;
    if AAskScope then
    begin
      Whole := TRadioButton.Create(F);
      Whole.Parent := F;
      Whole.Caption := 'The whole document (a code at the very start)';
      Whole.SetBounds(12, Y, 416, 22);
      Here := TRadioButton.Create(F);
      Here.Parent := F;
      Here.Caption := 'From this page on (a code at the cursor)';
      Here.SetBounds(12, Y + 26, 416, 22);
      Whole.Checked := AWholeDocument;
      Here.Checked := not AWholeDocument;
      Inc(Y, 60);
    end;

    Ok := TButton.Create(F);
    Ok.Parent := F;
    Ok.Caption := 'OK';
    Ok.Default := True;
    Ok.ModalResult := mrOk;
    Ok.SetBounds(F.ClientWidth - 180, Y, 80, 28);
    Cancel := TButton.Create(F);
    Cancel.Parent := F;
    Cancel.Caption := 'Cancel';
    Cancel.Cancel := True;
    Cancel.ModalResult := mrCancel;
    Cancel.SetBounds(F.ClientWidth - 92, Y, 80, 28);
    F.ClientHeight := Y + 42;
    F.ActiveControl := PosBox;

    FitWrappedLabels(F);
    if F.ShowModal = mrOk then
    begin
      APosition := TPageNumPosition(PosBox.ItemIndex);
      AStyle := TPageNumStyle(StyleBox.ItemIndex);
      if AAskScope then
        AWholeDocument := Whole.Checked;
      Result := True;
    end;
  finally
    F.Free;
  end;
end;

end.
