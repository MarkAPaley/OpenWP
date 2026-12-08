unit GraphicDialog;

{ The Graphic Properties dialog: what a picture is attached to (its line of
  text, a margin with the text wrapping beside it, or its page), how big it
  is, and where it sits: the side for a floating picture, the place on the
  page's text area for a page-anchored one.  Built in code, so it needs no
  form resource. }

{$I defines.inc}

interface

uses
  Buttons, Classes, SysUtils, Forms, Controls, StdCtrls, ExtCtrls, DocumentTokens, UIStrings;

{ AWidth is the width in points (0 fits) and receives the new one; APlace
  receives the anchor and position.  Returns True on OK; the width typed is
  checked, and a wrong one is reported and the dialog stays open. }
function AskGraphic(const AName: string; var AWidth: Double;
  var APlace: TImagePlacement): Boolean;

implementation

uses
  Math, DialogFit;

type
  TGraphicForm = class(TForm)
  private
    FPage, FFloat: TRadioButton;
    FHBox, FVBox, FSideBox: TComboBox;
    FHLabel, FVLabel, FSideLabel: TLabel;
    procedure AnchorChanged(Sender: TObject);
  end;

procedure TGraphicForm.AnchorChanged(Sender: TObject);
begin
  FHBox.Enabled := FPage.Checked;
  FVBox.Enabled := FPage.Checked;
  FHLabel.Enabled := FPage.Checked;
  FVLabel.Enabled := FPage.Checked;
  FSideBox.Enabled := FFloat.Checked;
  FSideLabel.Enabled := FFloat.Checked;
end;

function AskGraphic(const AName: string; var AWidth: Double;
  var APlace: TImagePlacement): Boolean;
var
  F: TGraphicForm;
  Lbl, Hint: TLabel;
  Para: TRadioButton;
  Width: TEdit;
  Ok, Cancel: TBitBtn;
  Value: Double;
  Txt: string;
  Inner: Integer;
begin
  Result := False;
  F := TGraphicForm.CreateNew(nil);
  try
    F.Caption := rsGraphicProperties;
    F.BorderStyle := bsDialog;
    F.Position := poScreenCenter;
    { Wide enough for the longest choice (measured: translations differ). }
    F.ClientWidth := Max(460, 24 + 36 + DesignPx(F, Max(F.Canvas.TextWidth(rsAnchorParagraph),
      Max(F.Canvas.TextWidth(rsAnchorFloat), F.Canvas.TextWidth(rsAnchorPage)))));
    Inner := F.ClientWidth - 24;

    Lbl := TLabel.Create(F);
    Lbl.Parent := F;
    Lbl.Caption := Format(rsGraphicName, [AName]);
    Lbl.AutoSize := False;
    Lbl.SetBounds(12, 12, Inner, 20);

    Para := TRadioButton.Create(F);
    Para.Parent := F;
    Para.Caption := rsAnchorParagraph;
    Para.SetBounds(12, 40, Inner, 22);

    F.FFloat := TRadioButton.Create(F);
    F.FFloat.Parent := F;
    F.FFloat.Caption := rsAnchorFloat;
    F.FFloat.SetBounds(12, 66, Inner, 22);
    F.FSideLabel := TLabel.Create(F);
    F.FSideLabel.Parent := F;
    F.FSideLabel.Caption := rsFloatSide;
    F.FSideLabel.SetBounds(36, 102, 150, 20);
    F.FSideBox := TComboBox.Create(F);
    F.FSideBox.Parent := F;
    F.FSideBox.Style := csDropDownList;
    F.FSideBox.Items.Add(rsPosLeft);
    F.FSideBox.Items.Add(rsPosRight);
    F.FSideBox.ItemIndex := Ord(APlace.HPos = ihRight);
    F.FSideBox.SetBounds(200, 98, 140, 28);

    F.FPage := TRadioButton.Create(F);
    F.FPage.Parent := F;
    F.FPage.Caption := rsAnchorPage;
    F.FPage.SetBounds(12, 138, Inner, 22);
    F.FPage.Checked := APlace.Anchor = iaPage;
    F.FFloat.Checked := APlace.Anchor = iaFloat;
    Para.Checked := APlace.Anchor = iaParagraph;
    F.FPage.OnChange := @F.AnchorChanged;
    F.FFloat.OnChange := @F.AnchorChanged;

    F.FHLabel := TLabel.Create(F);
    F.FHLabel.Parent := F;
    F.FHLabel.Caption := rsHorizontalPosition;
    F.FHLabel.SetBounds(36, 174, 150, 20);
    F.FHBox := TComboBox.Create(F);
    F.FHBox.Parent := F;
    F.FHBox.Style := csDropDownList;
    F.FHBox.Items.Add(rsPosLeft);
    F.FHBox.Items.Add(rsPosCenter);
    F.FHBox.Items.Add(rsPosRight);
    F.FHBox.ItemIndex := Ord(APlace.HPos);
    F.FHBox.SetBounds(200, 170, 140, 28);

    F.FVLabel := TLabel.Create(F);
    F.FVLabel.Parent := F;
    F.FVLabel.Caption := rsVerticalPosition;
    F.FVLabel.SetBounds(36, 210, 150, 20);
    F.FVBox := TComboBox.Create(F);
    F.FVBox.Parent := F;
    F.FVBox.Style := csDropDownList;
    F.FVBox.Items.Add(rsPosTop);
    F.FVBox.Items.Add(rsPosMiddle);
    F.FVBox.Items.Add(rsPosBottom);
    F.FVBox.ItemIndex := Ord(APlace.VPos);
    F.FVBox.SetBounds(200, 206, 140, 28);

    Lbl := TLabel.Create(F);
    Lbl.Parent := F;
    Lbl.Caption := rsWidth;
    Lbl.SetBounds(12, 254, 150, 20);
    Width := TEdit.Create(F);
    Width.Parent := F;
    Width.SetBounds(200, 250, 140, 28);
    if AWidth <= 0 then
      Width.Text := 'fit'
    else
      Width.Text := FormatFloat('0.####', AWidth / 72) + '"';
    Hint := TLabel.Create(F);
    Hint.Parent := F;
    Hint.Caption := rsGraphicWidthHelp;
    Hint.AutoSize := False;
    Hint.WordWrap := True;
    Hint.SetBounds(12, 286, Inner, 84);

    Ok := StockButton(F, bkOK);
    Ok.Parent := F;
    Ok.Caption := rsOK;
    Ok.Default := True;
    Ok.SetBounds(F.ClientWidth - 180, 382, 80, 28);
    Cancel := StockButton(F, bkCancel);
    Cancel.Parent := F;
    Cancel.Caption := rsCancel;
    Cancel.ModalResult := mrCancel;
    Cancel.Cancel := True;
    Cancel.SetBounds(F.ClientWidth - 92, 382, 80, 28);
    F.ClientHeight := 424;
    F.AnchorChanged(nil);
    F.ActiveControl := Width;
    Width.SelectAll;

    ScaleToScreen(F);

    FitToText(F);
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
      else if F.FFloat.Checked then
      begin
        if F.FSideBox.ItemIndex = 1 then
          APlace := FloatPlacement(ihRight)
        else
          APlace := FloatPlacement(ihLeft);
      end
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
