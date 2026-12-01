unit MakeFitDialog;

{ The Make It Fit dialog: how many pages the document should take, what may
  be adjusted to get there and how far (the smallest font size, line spacing
  and margin allowed).  Built in code, so it needs no form resource. }

{$I defines.inc}

interface

uses
  Classes, SysUtils, Forms, Controls, StdCtrls, Spin, Dialogs, DocumentTokens, MakeFit;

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
  Ok, Cancel: TButton;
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
    L.Caption := 'not below';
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
    F.Caption := 'Make It Fit';
    F.BorderStyle := bsDialog;
    F.Position := poScreenCenter;
    F.ClientWidth := 530;
    Y := 14;

    Lbl := TLabel.Create(F);
    Lbl.Parent := F;
    if ACurrentPages = 1 then
      Lbl.Caption := 'The document now takes 1 page.'
    else
      Lbl.Caption := 'The document now takes ' + IntToStr(ACurrentPages) + ' pages.';
    Lbl.SetBounds(12, Y, 400, 20);
    Inc(Y, 30);

    Lbl := TLabel.Create(F);
    Lbl.Parent := F;
    Lbl.Caption := 'Number of pages wanted:';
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
    Lbl.Caption := 'What may be adjusted:';
    Lbl.SetBounds(12, Y, 300, 20);
    Inc(Y, 26);
    CbFont := Check('Font size (down to 70%)', AOptions.FontSize);
    EdFont := Minimum(AOptions.MinFontSize, 'points');
    CbLine := Check('Line spacing (down to 90%)', AOptions.LineSpacing);
    EdLine := Minimum(AOptions.MinLineSpacing, 'lines');
    CbSides := Check('Left and right margins (down to 60%)', AOptions.SideMargins);
    EdMargin := Minimum(AOptions.MinMargin / 72, 'inches');
    CbTopBottom := Check('Top and bottom margins (down to 60%)', AOptions.TopBottomMargins);
    Lbl := TLabel.Create(F);
    Lbl.Parent := F;
    Lbl.Caption := '(the margin minimum is for all four margins)';
    Lbl.SetBounds(336, Y - 26 + 2, 190, 20);
    Lbl.Font.Size := 8;
    Lbl := TLabel.Create(F);
    Lbl.Parent := F;
    Lbl.Caption := 'For a court filing, enter what the rules require, e.g. 12 points, 2 lines, 1 inch.';
    Lbl.SetBounds(28, Y, 490, 20);
    Inc(Y, 30);
    CbEnlarge := Check('Enlarge the text when the document is too short', AOptions.AllowEnlarge);
    Inc(Y, 12);

    Ok := TButton.Create(F);
    Ok.Parent := F;
    Ok.Caption := 'Make It Fit';
    Ok.ModalResult := mrOk;
    Ok.Default := True;
    Ok.SetBounds(F.ClientWidth - 200, Y, 100, 28);
    Cancel := TButton.Create(F);
    Cancel.Parent := F;
    Cancel.Caption := 'Cancel';
    Cancel.ModalResult := mrCancel;
    Cancel.Cancel := True;
    Cancel.SetBounds(F.ClientWidth - 92, Y, 80, 28);
    F.ClientHeight := Y + 42;
    F.ActiveControl := Pages;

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
        Problem := 'Please enter the minimums as numbers (with a dot for decimals).';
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
