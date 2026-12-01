unit DocSettingsDialog;

{ The Document Settings dialog: the document's title and whether it is a
  legal filing, which turns Make It Fit off.  Built in code, so it needs no
  form resource. }

{$I defines.inc}

interface

uses
  Classes, SysUtils, Forms, Controls, StdCtrls;

{ ATitle and ALegalFiling hold the current settings and receive the chosen
  ones.  Returns True on OK. }
function AskDocumentSettings(var ATitle: UnicodeString; var ALegalFiling: Boolean): Boolean;

implementation

uses
  DialogFit;

function AskDocumentSettings(var ATitle: UnicodeString; var ALegalFiling: Boolean): Boolean;
var
  F: TForm;
  Lbl: TLabel;
  EdTitle: TEdit;
  CbLegal: TCheckBox;
  Ok, Cancel: TButton;
  Y: Integer;
begin
  Result := False;
  F := TForm.CreateNew(nil);
  try
    F.Caption := 'Document Settings';
    F.BorderStyle := bsDialog;
    F.Position := poScreenCenter;
    F.ClientWidth := 460;
    Y := 14;

    Lbl := TLabel.Create(F);
    Lbl.Parent := F;
    Lbl.Caption := 'Title:';
    Lbl.SetBounds(12, Y + 4, 60, 20);
    EdTitle := TEdit.Create(F);
    EdTitle.Parent := F;
    EdTitle.Text := string(UTF8Encode(ATitle));
    EdTitle.SetBounds(76, Y, F.ClientWidth - 88, 24);
    Inc(Y, 40);

    CbLegal := TCheckBox.Create(F);
    CbLegal.Parent := F;
    CbLegal.Caption := 'Legal filing';
    CbLegal.Checked := ALegalFiling;
    CbLegal.SetBounds(12, Y, 300, 22);
    Inc(Y, 26);
    Lbl := TLabel.Create(F);
    Lbl.Parent := F;
    Lbl.Caption := 'Turns Make It Fit off.  Some courts fix the font, the font size, ' +
      'the line spacing, the margins and even the word count of what is filed.';
    Lbl.WordWrap := True;
    Lbl.AutoSize := False;
    Lbl.SetBounds(32, Y, F.ClientWidth - 44, 40);
    Lbl.Font.Size := 8;
    Inc(Y, 52);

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
    F.ClientHeight := Y + 42;
    F.ActiveControl := EdTitle;

    FitWrappedLabels(F);
    if F.ShowModal = mrOk then
    begin
      ATitle := UTF8Decode(Trim(EdTitle.Text));
      ALegalFiling := CbLegal.Checked;
      Result := True;
    end;
  finally
    F.Free;
  end;
end;

end.
