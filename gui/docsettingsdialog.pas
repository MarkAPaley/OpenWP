unit DocSettingsDialog;

{ The Document Settings dialog: the document's title, whether it is a
  legal filing, which turns Make It Fit off, and how footnotes and endnotes
  are numbered.  Built in code, so it needs no form resource. }

{$I defines.inc}

interface

uses
  Buttons, Classes, SysUtils, Forms, Controls, StdCtrls, DocumentTokens, UIStrings;

{ The arguments hold the current settings and receive the chosen ones.
  Returns True on OK. }
function AskDocumentSettings(var ATitle: UnicodeString; var ALegalFiling: Boolean;
  var AFootnoteStyle, AEndnoteStyle: TPageNumStyle): Boolean;

implementation

uses
  Math, DialogFit;

function AskDocumentSettings(var ATitle: UnicodeString; var ALegalFiling: Boolean;
  var AFootnoteStyle, AEndnoteStyle: TPageNumStyle): Boolean;
var
  F: TForm;
  Lbl: TLabel;
  EdTitle: TEdit;
  CbLegal: TCheckBox;
  FootBox, EndBox: TComboBox;
  Ok, Cancel: TBitBtn;
  Y, LabelW: Integer;

  function StyleBox(const ACaption: string; AStyle: TPageNumStyle): TComboBox;
  var
    S: TPageNumStyle;
  begin
    Lbl := TLabel.Create(F);
    Lbl.Parent := F;
    Lbl.Caption := ACaption;
    Lbl.SetBounds(12, Y + 4, LabelW, 20);
    Result := TComboBox.Create(F);
    Result.Parent := F;
    Result.Style := csDropDownList;
    for S := Low(S) to High(S) do
      Result.Items.Add(UTF8Encode(PageNumStyleSample(S)));
    Result.ItemIndex := Ord(AStyle);
    Result.SetBounds(20 + LabelW, Y, 160, 24);
    Lbl.FocusControl := Result;
    Inc(Y, 32);
  end;

begin
  Result := False;
  F := TForm.CreateNew(nil);
  try
    F.Caption := rsDocumentSettings;
    F.BorderStyle := bsDialog;
    F.Position := poScreenCenter;
    { The note labels' width, measured; the dialog widens to fit them. }
    LabelW := DesignPx(F, Max(F.Canvas.TextWidth(rsFootnoteNumbers),
      F.Canvas.TextWidth(rsEndnoteNumbers))) + 4;
    F.ClientWidth := Max(460, LabelW + 192);
    Y := 14;

    Lbl := TLabel.Create(F);
    Lbl.Parent := F;
    Lbl.Caption := rsTitle;
    Lbl.SetBounds(12, Y + 4, 60, 20);
    EdTitle := TEdit.Create(F);
    EdTitle.Parent := F;
    EdTitle.Text := string(UTF8Encode(ATitle));
    EdTitle.SetBounds(76, Y, F.ClientWidth - 88, 24);
    Inc(Y, 40);

    CbLegal := TCheckBox.Create(F);
    CbLegal.Parent := F;
    CbLegal.Caption := rsLegalFiling;
    CbLegal.Checked := ALegalFiling;
    CbLegal.SetBounds(12, Y, 300, 22);
    Inc(Y, 26);
    Lbl := TLabel.Create(F);
    Lbl.Parent := F;
    Lbl.Caption := rsLegalFilingHelp;
    Lbl.WordWrap := True;
    Lbl.AutoSize := False;
    Lbl.SetBounds(32, Y, F.ClientWidth - 44, 40);
    Lbl.Font.Size := ScaledPt(8);
    Inc(Y, 52);

    FootBox := StyleBox(rsFootnoteNumbers, AFootnoteStyle);
    EndBox := StyleBox(rsEndnoteNumbers, AEndnoteStyle);
    Inc(Y, 8);

    Ok := StockButton(F, bkOK);
    Ok.Parent := F;
    Ok.Caption := rsOK;
    Ok.ModalResult := mrOk;
    Ok.Default := True;
    Ok.SetBounds(F.ClientWidth - 180, Y, 80, 28);
    Cancel := StockButton(F, bkCancel);
    Cancel.Parent := F;
    Cancel.Caption := rsCancel;
    Cancel.ModalResult := mrCancel;
    Cancel.Cancel := True;
    Cancel.SetBounds(F.ClientWidth - 92, Y, 80, 28);
    F.ClientHeight := Y + 42;
    F.ActiveControl := EdTitle;

    ScaleToScreen(F);

    FitToText(F);
    if F.ShowModal = mrOk then
    begin
      ATitle := UTF8Decode(Trim(EdTitle.Text));
      ALegalFiling := CbLegal.Checked;
      AFootnoteStyle := TPageNumStyle(Max(0, FootBox.ItemIndex));
      AEndnoteStyle := TPageNumStyle(Max(0, EndBox.ItemIndex));
      Result := True;
    end;
  finally
    F.Free;
  end;
end;

end.
