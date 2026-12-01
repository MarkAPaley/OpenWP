unit IndentDialog;

{ The First Line Indent dialog, after WordPerfect's: the amount, and whether
  the indent holds for every paragraph from here on (a code that stays in
  force) or only for this paragraph or selection.  Built in code, so it needs
  no form resource. }

{$I defines.inc}

interface

uses
  Classes, SysUtils, Forms, Controls, StdCtrls, DocumentTokens;

{ APoints is the current first-line indent in points and receives the new one.
  AFromHere receives the scope.  Returns True on OK; the text typed is
  checked, and a wrong one is reported and the dialog stays open. }
function AskFirstLineIndent(var APoints: Double; var AFromHere: Boolean): Boolean;

implementation

uses
  DialogFit;

function AskFirstLineIndent(var APoints: Double; var AFromHere: Boolean): Boolean;
var
  F: TForm;
  Lbl, Hint: TLabel;
  Amount: TEdit;
  CbHere: TCheckBox;
  Ok, Cancel: TButton;
  Value: Double;
begin
  Result := False;
  F := TForm.CreateNew(nil);
  try
    F.Caption := 'First Line Indent';
    F.BorderStyle := bsDialog;
    F.Position := poScreenCenter;
    F.ClientWidth := 440;

    Lbl := TLabel.Create(F);
    Lbl.Parent := F;
    Lbl.Caption := 'First line indent:';
    Lbl.SetBounds(12, 18, 150, 20);
    Amount := TEdit.Create(F);
    Amount.Parent := F;
    Amount.SetBounds(170, 14, 100, 28);
    Amount.Text := FormatFloat('0.####', APoints / 72) + '"';
    Hint := TLabel.Create(F);
    Hint.Parent := F;
    Hint.Caption := 'inches (0.5), or with a unit: 36pt, 1.27cm, 12.7mm.  0 removes it; ' +
      'a negative amount hangs the first line out to the left.';
    Hint.AutoSize := False;
    Hint.WordWrap := True;
    Hint.SetBounds(12, 52, 416, 40);

    CbHere := TCheckBox.Create(F);
    CbHere.Parent := F;
    CbHere.Caption := 'Every paragraph from here on (until another indent code)';
    CbHere.Checked := AFromHere;
    CbHere.SetBounds(12, 100, 416, 22);

    Ok := TButton.Create(F);
    Ok.Parent := F;
    Ok.Caption := 'OK';
    Ok.Default := True;
    Ok.ModalResult := mrNone;       { set below, after the text is checked }
    Ok.SetBounds(F.ClientWidth - 180, 140, 80, 28);
    Cancel := TButton.Create(F);
    Cancel.Parent := F;
    Cancel.Caption := 'Cancel';
    Cancel.ModalResult := mrCancel;
    Cancel.Cancel := True;
    Cancel.SetBounds(F.ClientWidth - 92, 140, 80, 28);
    F.ClientHeight := 182;
    F.ActiveControl := Amount;
    Amount.SelectAll;

    FitWrappedLabels(F);
    repeat
      Ok.ModalResult := mrOk;
      if F.ShowModal <> mrOk then
        Exit;
      if TryParseLength(UTF8Decode(Amount.Text), Value) and (Abs(Value) <= 72 * 20) then
      begin
        APoints := Value;
        AFromHere := CbHere.Checked;
        Result := True;
        Exit;
      end;
      Application.MessageBox('That is not a length.  Use for example 0.5, 0.5", 36pt or 1.27cm.',
        'First Line Indent', 0);
    until False;
  finally
    F.Free;
  end;
end;

end.
