unit PageNumDialog;

{ Page > Page numbering: where the page number is printed and in what
  style, and whether the code goes at the caret (from this page on) or at the
  start of the document.  Built in code, so it needs no form resource. }

{$I defines.inc}

interface

uses
  Buttons, Classes, SysUtils, Forms, Controls, StdCtrls, DocumentTokens, UIStrings;

{ APosition and AStyle are shown and receive the choice.  AWholeDocument is
  shown when AAskScope (a new code; not when changing one in Reveal Codes)
  and receives the choice.  Returns True on OK. }
function AskPageNumbering(var APosition: TPageNumPosition; var AStyle: TPageNumStyle;
  var AWholeDocument: Boolean; AAskScope: Boolean): Boolean;

{ Page > Suppress: what a suppress code hides on its page.  AParts is shown
  and receives the choice (never empty).  Returns True on OK. }
function AskSuppress(var AParts: TSuppressSet): Boolean;

implementation

uses
  Dialogs, DialogFit;

type
  { Ticks every box of the Suppress dialog. }
  TSuppressBoxes = class(TComponent)
  public
    Boxes: array[TSuppressPart] of TCheckBox;
    procedure TickAll(Sender: TObject);
  end;

procedure TSuppressBoxes.TickAll(Sender: TObject);
var
  Sp: TSuppressPart;
begin
  for Sp := Low(Sp) to High(Sp) do
    Boxes[Sp].Checked := True;
end;

function AskSuppress(var AParts: TSuppressSet): Boolean;
const
  Captions: array[TSuppressPart] of string = (rsSuppressHeaderA, rsSuppressHeaderB,
    rsSuppressFooterA, rsSuppressFooterB, rsSuppressPageNumber);
var
  F: TForm;
  Hint: TLabel;
  Helper: TSuppressBoxes;
  All: TButton;
  Ok, Cancel: TBitBtn;
  Sp: TSuppressPart;
  Y: Integer;
  Got: TSuppressSet;
begin
  Result := False;
  F := TForm.CreateNew(nil);
  try
    F.Caption := rsSuppress;
    F.BorderStyle := bsDialog;
    F.Position := poScreenCenter;
    F.ClientWidth := 400;
    Helper := TSuppressBoxes.Create(F);

    Hint := TLabel.Create(F);
    Hint.Parent := F;
    Hint.AutoSize := False;
    Hint.WordWrap := True;
    Hint.Caption := rsSuppressHelp;
    Hint.SetBounds(12, 12, 376, 60);

    Y := 80;
    for Sp := Low(Sp) to High(Sp) do
    begin
      Helper.Boxes[Sp] := TCheckBox.Create(F);
      Helper.Boxes[Sp].Parent := F;
      Helper.Boxes[Sp].Caption := Captions[Sp];
      Helper.Boxes[Sp].Checked := Sp in AParts;
      Helper.Boxes[Sp].SetBounds(12, Y, 376, 22);
      Inc(Y, 26);
    end;
    Inc(Y, 8);

    All := TButton.Create(F);
    All.Parent := F;
    All.Caption := rsSuppressAll;
    All.OnClick := @Helper.TickAll;
    All.AutoSize := True;
    All.Left := 12;
    All.Top := Y;
    Ok := StockButton(F, bkOK);
    Ok.Parent := F;
    Ok.Caption := rsOK;
    Ok.Default := True;
    Ok.ModalResult := mrOk;
    Ok.SetBounds(F.ClientWidth - 180, Y, 80, 28);
    Cancel := StockButton(F, bkCancel);
    Cancel.Parent := F;
    Cancel.Caption := rsCancel;
    Cancel.Cancel := True;
    Cancel.ModalResult := mrCancel;
    Cancel.SetBounds(F.ClientWidth - 92, Y, 80, 28);
    F.ClientHeight := Y + 42;
    F.ActiveControl := Helper.Boxes[Low(TSuppressPart)];

    ScaleToScreen(F);

    FitToText(F);
    while F.ShowModal = mrOk do
    begin
      Got := [];
      for Sp := Low(Sp) to High(Sp) do
        if Helper.Boxes[Sp].Checked then
          Include(Got, Sp);
      if Got = [] then
      begin
        ShowMessage(rsSuppressNone);
        Continue;
      end;
      AParts := Got;
      Exit(True);
    end;
  finally
    F.Free;
  end;
end;

function AskPageNumbering(var APosition: TPageNumPosition; var AStyle: TPageNumStyle;
  var AWholeDocument: Boolean; AAskScope: Boolean): Boolean;
var
  F: TForm;
  L1, L2, Hint: TLabel;
  PosBox, StyleBox: TComboBox;
  Whole, Here: TRadioButton;
  Ok, Cancel: TBitBtn;
  P: TPageNumPosition;
  S: TPageNumStyle;
  Y: Integer;
begin
  Result := False;
  F := TForm.CreateNew(nil);
  try
    F.Caption := rsPageNumbering;
    F.BorderStyle := bsDialog;
    F.Position := poScreenCenter;
    F.ClientWidth := 440;

    L1 := TLabel.Create(F);
    L1.Parent := F;
    L1.Caption := rsPosition;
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
    L2.Caption := rsNumbers;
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
    Hint.Caption := rsPageNumberingHelp;
    Hint.SetBounds(12, 86, 416, 40);

    Y := 132;
    Whole := nil;
    Here := nil;
    if AAskScope then
    begin
      Whole := TRadioButton.Create(F);
      Whole.Parent := F;
      Whole.Caption := rsWholeDocumentCode;
      Whole.SetBounds(12, Y, 416, 22);
      Here := TRadioButton.Create(F);
      Here.Parent := F;
      Here.Caption := rsFromThisPage;
      Here.SetBounds(12, Y + 26, 416, 22);
      Whole.Checked := AWholeDocument;
      Here.Checked := not AWholeDocument;
      Inc(Y, 60);
    end;

    Ok := StockButton(F, bkOK);
    Ok.Parent := F;
    Ok.Caption := rsOK;
    Ok.Default := True;
    Ok.ModalResult := mrOk;
    Ok.SetBounds(F.ClientWidth - 180, Y, 80, 28);
    Cancel := StockButton(F, bkCancel);
    Cancel.Parent := F;
    Cancel.Caption := rsCancel;
    Cancel.Cancel := True;
    Cancel.ModalResult := mrCancel;
    Cancel.SetBounds(F.ClientWidth - 92, Y, 80, 28);
    F.ClientHeight := Y + 42;
    F.ActiveControl := PosBox;

    ScaleToScreen(F);

    FitToText(F);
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
