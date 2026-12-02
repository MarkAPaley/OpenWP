unit GraphicDialog;

{ The Graphic Properties dialog: what a picture is attached to (its paragraph
  or its page), how big it is, and, for a page-anchored picture, where on the
  page's text area it sits.  Built in code, so it needs no form resource. }

{$I defines.inc}

interface

uses
  Classes, SysUtils, Forms, Controls, StdCtrls, ExtCtrls, DocumentTokens, UIStrings;

{ AWidth is the width in points (0 fits) and receives the new one; APlace
  receives the anchor and position.  Returns True on OK; the width typed is
  checked, and a wrong one is reported and the dialog stays open. }
function AskGraphic(const AName: string; var AWidth: Double;
  var APlace: TImagePlacement): Boolean;

implementation

uses
  DialogFit;

type
  TGraphicForm = class(TForm)
  private
    FPage: TRadioButton;
    FHBox, FVBox: TComboBox;
    FHLabel, FVLabel: TLabel;
    procedure AnchorChanged(Sender: TObject);
  end;

procedure TGraphicForm.AnchorChanged(Sender: TObject);
begin
  FHBox.Enabled := FPage.Checked;
  FVBox.Enabled := FPage.Checked;
  FHLabel.Enabled := FPage.Checked;
  FVLabel.Enabled := FPage.Checked;
end;

function AskGraphic(const AName: string; var AWidth: Double;
  var APlace: TImagePlacement): Boolean;
var
  F: TGraphicForm;
  Lbl, Hint: TLabel;
  Para: TRadioButton;
  Width: TEdit;
  Ok, Cancel: TButton;
  Value: Double;
  Txt: string;
begin
  Result := False;
  F := TGraphicForm.CreateNew(nil);
  try
    F.Caption := rsGraphicProperties;
    F.BorderStyle := bsDialog;
    F.Position := poScreenCenter;
    F.ClientWidth := 460;

    Lbl := TLabel.Create(F);
    Lbl.Parent := F;
    Lbl.Caption := Format(rsGraphicName, [AName]);
    Lbl.AutoSize := False;
    Lbl.SetBounds(12, 12, 436, 20);

    Para := TRadioButton.Create(F);
    Para.Parent := F;
    Para.Caption := rsAnchorParagraph;
    Para.SetBounds(12, 40, 436, 22);
    F.FPage := TRadioButton.Create(F);
    F.FPage.Parent := F;
    F.FPage.Caption := rsAnchorPage;
    F.FPage.SetBounds(12, 66, 436, 22);
    F.FPage.Checked := APlace.Anchor = iaPage;
    Para.Checked := APlace.Anchor <> iaPage;
    F.FPage.OnChange := @F.AnchorChanged;

    F.FHLabel := TLabel.Create(F);
    F.FHLabel.Parent := F;
    F.FHLabel.Caption := rsHorizontalPosition;
    F.FHLabel.SetBounds(36, 102, 150, 20);
    F.FHBox := TComboBox.Create(F);
    F.FHBox.Parent := F;
    F.FHBox.Style := csDropDownList;
    F.FHBox.Items.Add(rsPosLeft);
    F.FHBox.Items.Add(rsPosCenter);
    F.FHBox.Items.Add(rsPosRight);
    F.FHBox.ItemIndex := Ord(APlace.HPos);
    F.FHBox.SetBounds(200, 98, 140, 28);

    F.FVLabel := TLabel.Create(F);
    F.FVLabel.Parent := F;
    F.FVLabel.Caption := rsVerticalPosition;
    F.FVLabel.SetBounds(36, 138, 150, 20);
    F.FVBox := TComboBox.Create(F);
    F.FVBox.Parent := F;
    F.FVBox.Style := csDropDownList;
    F.FVBox.Items.Add(rsPosTop);
    F.FVBox.Items.Add(rsPosMiddle);
    F.FVBox.Items.Add(rsPosBottom);
    F.FVBox.ItemIndex := Ord(APlace.VPos);
    F.FVBox.SetBounds(200, 134, 140, 28);

    Lbl := TLabel.Create(F);
    Lbl.Parent := F;
    Lbl.Caption := rsWidth;
    Lbl.SetBounds(12, 182, 150, 20);
    Width := TEdit.Create(F);
    Width.Parent := F;
    Width.SetBounds(200, 178, 140, 28);
    if AWidth <= 0 then
      Width.Text := 'fit'
    else
      Width.Text := FormatFloat('0.####', AWidth / 72) + '"';
    Hint := TLabel.Create(F);
    Hint.Parent := F;
    Hint.Caption := rsGraphicWidthHelp;
    Hint.AutoSize := False;
    Hint.WordWrap := True;
    Hint.SetBounds(12, 214, 436, 84);

    Ok := TButton.Create(F);
    Ok.Parent := F;
    Ok.Caption := rsOK;
    Ok.Default := True;
    Ok.SetBounds(F.ClientWidth - 180, 310, 80, 28);
    Cancel := TButton.Create(F);
    Cancel.Parent := F;
    Cancel.Caption := rsCancel;
    Cancel.ModalResult := mrCancel;
    Cancel.Cancel := True;
    Cancel.SetBounds(F.ClientWidth - 92, 310, 80, 28);
    F.ClientHeight := 352;
    F.AnchorChanged(nil);
    F.ActiveControl := Width;
    Width.SelectAll;

    FitWrappedLabels(F);
    repeat
      Ok.ModalResult := mrOk;
      if F.ShowModal <> mrOk then
        Exit;
      Txt := LowerCase(Trim(Width.Text));
      if (Txt = '') or (Txt = 'fit') then
        Value := 0
      else if not (TryParseLength(UTF8Decode(Txt), Value) and (Value > 0) and
        (Value <= 72 * 40)) then
      begin
        Application.MessageBox(PChar(rsNotAWidth), PChar(rsGraphicProperties), 0);
        Continue;
      end;
      AWidth := Value;
      if F.FPage.Checked then
        APlace := PagePlacement(TImageHPos(F.FHBox.ItemIndex), TImageVPos(F.FVBox.ItemIndex))
      else
        APlace := InlinePlacement;
      Result := True;
      Exit;
    until False;
  finally
    F.Free;
  end;
end;

end.
