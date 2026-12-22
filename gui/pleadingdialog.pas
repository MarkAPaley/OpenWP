unit PleadingDialog;

{ Page > Pleading paper: whether the lines of every page are numbered, how
  many and how far apart, whether the text is set on the numbered lines, and
  whether the code goes at the caret (from this page on) or at the start of
  the document.  Built in code, so it needs no form resource. }

{$I defines.inc}

interface

uses
  Buttons, Classes, SysUtils, Forms, Controls, StdCtrls, DocumentTokens, UIStrings;

{ AOn, ALines and ASpacing (points) are shown and receive the choice.
  AGrid and AWholeDocument are shown when AAskScope (a new code; not when
  changing one in Reveal Codes) and receive the choice.  Returns True on
  OK. }
function AskPleading(var AOn: Boolean; var ALines: Integer; var ASpacing: Double;
  var AGrid, AWholeDocument: Boolean; AAskScope: Boolean): Boolean;

implementation

uses
  Dialogs, DialogFit;

type
  { Greys out the number boxes while pleading paper is off. }
  TPleadingControls = class(TComponent)
  public
    LinesEdit, SpacingEdit: TEdit;
    LinesLabel, SpacingLabel: TLabel;
    OnBox, Grid: TCheckBox;
    procedure Update(Sender: TObject);
  end;

procedure TPleadingControls.Update(Sender: TObject);
begin
  LinesEdit.Enabled := OnBox.Checked;
  SpacingEdit.Enabled := OnBox.Checked;
  LinesLabel.Enabled := OnBox.Checked;
  SpacingLabel.Enabled := OnBox.Checked;
  if Grid <> nil then
    Grid.Enabled := OnBox.Checked;
end;

function NumText(V: Double): string;
begin
  Result := string(UTF8Encode(FormatNumber(V)));
end;

function ParseNum(const S: string; out V: Double): Boolean;
begin
  Result := TryParseNumber(UTF8Decode(Trim(S)), V);
end;

function AskPleading(var AOn: Boolean; var ALines: Integer; var ASpacing: Double;
  var AGrid, AWholeDocument: Boolean; AAskScope: Boolean): Boolean;
var
  F: TForm;
  C: TPleadingControls;
  Hint: TLabel;
  Whole, Here: TRadioButton;
  Ok, Cancel: TBitBtn;
  Y, N: Integer;
  V: Double;
begin
  Result := False;
  F := TForm.CreateNew(nil);
  try
    F.Caption := rsPleading;
    F.BorderStyle := bsDialog;
    F.Position := poScreenCenter;
    F.ClientWidth := 460;
    C := TPleadingControls.Create(F);

    C.OnBox := TCheckBox.Create(F);
    C.OnBox.Parent := F;
    C.OnBox.Caption := rsPleadingOn;
    C.OnBox.Checked := AOn;
    C.OnBox.SetBounds(12, 14, 436, 22);

    C.LinesLabel := TLabel.Create(F);
    C.LinesLabel.Parent := F;
    C.LinesLabel.Caption := rsPleadingLines;
    C.LinesLabel.SetBounds(32, 50, 250, 20);
    C.LinesEdit := TEdit.Create(F);
    C.LinesEdit.Parent := F;
    C.LinesEdit.Text := IntToStr(ALines);
    C.LinesEdit.SetBounds(300, 46, 148, 28);

    C.SpacingLabel := TLabel.Create(F);
    C.SpacingLabel.Parent := F;
    C.SpacingLabel.Caption := rsPleadingSpacing;
    C.SpacingLabel.SetBounds(32, 86, 250, 20);
    C.SpacingEdit := TEdit.Create(F);
    C.SpacingEdit.Parent := F;
    C.SpacingEdit.Text := NumText(ASpacing);
    C.SpacingEdit.SetBounds(300, 82, 148, 28);

    Hint := TLabel.Create(F);
    Hint.Parent := F;
    Hint.AutoSize := False;
    Hint.WordWrap := True;
    Hint.Caption := rsPleadingHelp;
    Hint.SetBounds(12, 120, 436, 60);

    Y := 186;
    Whole := nil;
    Here := nil;
    C.Grid := nil;
    if AAskScope then
    begin
      C.Grid := TCheckBox.Create(F);
      C.Grid.Parent := F;
      C.Grid.Caption := rsPleadingGrid;
      C.Grid.Checked := AGrid;
      C.Grid.SetBounds(12, Y, 436, 22);
      Inc(Y, 34);
      Whole := TRadioButton.Create(F);
      Whole.Parent := F;
      Whole.Caption := rsWholeDocumentCode;
      Whole.SetBounds(12, Y, 436, 22);
      Here := TRadioButton.Create(F);
      Here.Parent := F;
      Here.Caption := rsFromThisPage;
      Here.SetBounds(12, Y + 26, 436, 22);
      Whole.Checked := AWholeDocument;
      Here.Checked := not AWholeDocument;
      Inc(Y, 60);
    end;
    C.OnBox.OnChange := @C.Update;
    C.Update(nil);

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
    F.ActiveControl := C.OnBox;

    ScaleToScreen(F);
    FitToText(F);
    while F.ShowModal = mrOk do
    begin
      if C.OnBox.Checked then
      begin
        if not TryStrToInt(Trim(C.LinesEdit.Text), N) or (N < 1) or (N > PleadingMaxLines) or
          not ParseNum(C.SpacingEdit.Text, V) or (V <= 0) or (V > 1000) then
        begin
          ShowMessage(rsPleadingBad);
          Continue;
        end;
        ALines := N;
        ASpacing := V;
      end;
      AOn := C.OnBox.Checked;
      if AAskScope then
      begin
        AGrid := C.Grid.Checked and AOn;
        AWholeDocument := Whole.Checked;
      end;
      Result := True;
      Break;
    end;
  finally
    F.Free;
  end;
end;

end.
