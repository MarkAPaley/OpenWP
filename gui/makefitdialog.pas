unit MakeFitDialog;

{ The Make It Fit dialog: how many pages the document should take and what
  may be adjusted to get there.  Built in code, so it needs no form resource. }

{$I defines.inc}

interface

uses
  Classes, SysUtils, Forms, Controls, StdCtrls, Spin, MakeFit;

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
  Ok, Cancel: TButton;
  Y: Integer;

  function Check(const ACaption: string; AValue: Boolean): TCheckBox;
  begin
    Result := TCheckBox.Create(F);
    Result.Parent := F;
    Result.Caption := ACaption;
    Result.Checked := AValue;
    Result.SetBounds(28, Y, 380, 22);
    Inc(Y, 26);
  end;

begin
  Result := False;
  F := TForm.CreateNew(nil);
  try
    F.Caption := 'Make It Fit';
    F.BorderStyle := bsDialog;
    F.Position := poScreenCenter;
    F.ClientWidth := 430;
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
    CbLine := Check('Line spacing (not below 0.9)', AOptions.LineSpacing);
    CbSides := Check('Left and right margins (not below 0.5")', AOptions.SideMargins);
    CbTopBottom := Check('Top and bottom margins (not below 0.5")', AOptions.TopBottomMargins);
    Inc(Y, 6);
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

    if F.ShowModal = mrOk then
    begin
      AOptions.Pages := Pages.Value;
      AOptions.FontSize := CbFont.Checked;
      AOptions.LineSpacing := CbLine.Checked;
      AOptions.SideMargins := CbSides.Checked;
      AOptions.TopBottomMargins := CbTopBottom.Checked;
      AOptions.AllowEnlarge := CbEnlarge.Checked;
      Result := True;
    end;
  finally
    F.Free;
  end;
end;

end.
