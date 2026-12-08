unit MakeFitDialog;

{ The Make It Fit dialog: how many pages the document should take, what may
  be adjusted to get there and how far (the smallest font size, line spacing
  and margin allowed).  Built in code, so it needs no form resource. }

{$I defines.inc}

interface

uses
  Buttons, Classes, SysUtils, Forms, Controls, StdCtrls, Spin, Dialogs, DocumentTokens, MakeFit, UIStrings,
  DialogFit;

{ ACurrentPages is only shown.  AOptions holds the starting choices and
  receives the chosen ones.  Returns True on "Make It Fit". }
function AskMakeItFit(ACurrentPages: Integer; var AOptions: TFitOptions): Boolean;

implementation

function AskMakeItFit(ACurrentPages: Integer; var AOptions: TFitOptions): Boolean;
var
  F: TForm;
  Lbl: TLabel;
  Pages: TSpinEdit;
  CbFont, CbLine, CbSides, CbTopBottom, CbEnlarge: TCheckBox;
  EdFont, EdLine, EdMargin: TEdit;
  Ok, Cancel: TBitBtn;
  Y: Integer;
  Chosen: TFitOptions;
  Problem: string;

  function Check(const ACaption: string; AValue: Boolean): TCheckBox;
  begin
    Result := TCheckBox.Create(F);
    Result.Parent := F;
    Result.Caption := ACaption;
    Result.Checked := AValue;
    Result.SetBounds(28, Y, 300, 22);
    Inc(Y, 26);
  end;

  { "not below [ 12 ] pt" to the right of the line above. }
  function Minimum(AValue: Double; const AUnit: string): TEdit;
  var
    L: TLabel;
  begin
    L := TLabel.Create(F);
    L.Parent := F;
    L.Caption := rsNotBelow;
    L.SetBounds(336, Y - 26 + 2, 70, 20);
    Result := TEdit.Create(F);
    Result.Parent := F;
    Result.Text := string(UTF8Encode(FormatNumber(AValue)));
    Result.SetBounds(410, Y - 26 - 2, 56, 24);
    L := TLabel.Create(F);
    L.Parent := F;
    L.Caption := AUnit;
    L.SetBounds(472, Y - 26 + 2, 50, 20);
  end;

  function Num(AEdit: TEdit; out V: Double): Boolean;
  begin
    Result := TryParseNumber(UTF8Decode(AEdit.Text), V);
  end;

begin
  Result := False;
  F := TForm.CreateNew(nil);
  try
    F.Caption := rsMakeItFit;
    F.BorderStyle := bsDialog;
    F.Position := poScreenCenter;
    F.ClientWidth := 530;
    Y := 14;

    Lbl := TLabel.Create(F);
    Lbl.Parent := F;
    if ACurrentPages = 1 then
      Lbl.Caption := rsFitOnePage
    else
      Lbl.Caption := Format(rsFitPages, [ACurrentPages]);
    Lbl.SetBounds(12, Y, 400, 20);
    Inc(Y, 30);

    Lbl := TLabel.Create(F);
    Lbl.Parent := F;
    Lbl.Caption := rsFitPagesWanted;
    Lbl.SetBounds(12, Y + 4, 200, 20);
    Pages := TSpinEdit.Create(F);
    Pages.Parent := F;
    Pages.MinValue := 1;
    Pages.MaxValue := 999;
    Pages.Value := AOptions.Pages;
    Pages.SetBounds(220, Y, 80, 28);
    Inc(Y, 44);

    Lbl := TLabel.Create(F);
    Lbl.Parent := F;
    Lbl.Caption := rsFitWhat;
    Lbl.SetBounds(12, Y, 300, 20);
    Inc(Y, 26);
    CbFont := Check(rsFitFontSize, AOptions.FontSize);
    EdFont := Minimum(AOptions.MinFontSize, rsFitPoints);
    CbLine := Check(rsFitLineSpacing, AOptions.LineSpacing);
    EdLine := Minimum(AOptions.MinLineSpacing, rsFitLines);
    CbSides := Check(rsFitSides, AOptions.SideMargins);
    EdMargin := Minimum(AOptions.MinMargin / 72, rsFitInches);
    CbTopBottom := Check(rsFitTopBottom, AOptions.TopBottomMargins);
    Lbl := TLabel.Create(F);
    Lbl.Parent := F;
    Lbl.Caption := rsFitMarginNote;
    Lbl.SetBounds(336, Y - 26 + 2, 190, 20);
    Lbl.Font.Size := ScaledPt(8);
    Lbl := TLabel.Create(F);
    Lbl.Parent := F;
    Lbl.Caption := rsFitCourt;
    Lbl.SetBounds(28, Y, 490, 20);
    Inc(Y, 30);
    CbEnlarge := Check(rsFitEnlarge, AOptions.AllowEnlarge);
    Inc(Y, 12);

    Ok := StockButton(F, bkOK);
    Ok.Parent := F;
    Ok.Caption := rsMakeItFit;
    Ok.ModalResult := mrOk;
    Ok.Default := True;
    Ok.SetBounds(F.ClientWidth - 200, Y, 100, 28);
    Cancel := StockButton(F, bkCancel);
    Cancel.Parent := F;
    Cancel.Caption := rsCancel;
    Cancel.ModalResult := mrCancel;
    Cancel.Cancel := True;
    Cancel.SetBounds(F.ClientWidth - 92, Y, 80, 28);
    F.ClientHeight := Y + 42;
    F.ActiveControl := Pages;
    ScaleToScreen(F);
    FitToText(F);

    { Asked again until the minimums are numbers in range, or cancelled. }
    while F.ShowModal = mrOk do
    begin
      Chosen := AOptions;
      Chosen.Pages := Pages.Value;
      Chosen.FontSize := CbFont.Checked;
      Chosen.LineSpacing := CbLine.Checked;
      Chosen.SideMargins := CbSides.Checked;
      Chosen.TopBottomMargins := CbTopBottom.Checked;
      Chosen.AllowEnlarge := CbEnlarge.Checked;
      if Num(EdFont, Chosen.MinFontSize) and Num(EdLine, Chosen.MinLineSpacing) and
        Num(EdMargin, Chosen.MinMargin) then
      begin
        Chosen.MinMargin := Chosen.MinMargin * 72;
        Problem := CheckFitMinimums(Chosen);
      end
      else
        Problem := rsFitMinimumsBad;
      if Problem = '' then
      begin
        AOptions := Chosen;
        Result := True;
        Break;
      end;
      ShowMessage(Problem);
    end;
  finally
    F.Free;
  end;
end;

end.
