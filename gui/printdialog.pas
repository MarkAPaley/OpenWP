unit PrintDialog;

{ The Print dialog: a list of the printers the system knows and the number
  of copies.  Built in code so it needs no form resource.  The first entry is
  always "System default"; a queue that saves to a PDF file (CUPS-PDF,
  Microsoft Print to PDF) is listed like any other printer.  The last entry,
  "Print to file", lets the caller save the document as a file instead, so
  there is always a choice even when no printer is switched on.  Used where
  there is no native Print dialog (see NativePrintDialog). }

{$I defines.inc}

interface

uses
  Buttons, Classes, SysUtils, Forms, Controls, StdCtrls, Spin, UIStrings;

{ APrinters: the printer names to offer; ADefault: the system's default one
  ('' if unknown).  APrinter is the name to preselect ('' for the system
  default) and receives the choice; ACopies likewise.  AToFile is True when
  "Print to file" was chosen.  True on Print. }
function AskPrint(APrinters: TStrings; const ADefault: string;
  var APrinter: string; var ACopies: Integer; out AToFile: Boolean): Boolean;

implementation

uses
  DialogFit;

function AskPrint(APrinters: TStrings; const ADefault: string;
  var APrinter: string; var ACopies: Integer; out AToFile: Boolean): Boolean;
var
  F: TForm;
  Lbl, Note: TLabel;
  Box: TComboBox;
  Copies: TSpinEdit;
  Ok, Cancel: TBitBtn;
  I, Y, Sel: Integer;
  First: string;
begin
  Result := False;
  AToFile := False;
  F := TForm.CreateNew(nil);
  try
    F.Caption := rsPrint;
    F.BorderStyle := bsDialog;
    F.Position := poScreenCenter;
    F.ClientWidth := 440;
    Y := 14;

    Lbl := TLabel.Create(F);
    Lbl.Parent := F;
    Lbl.Caption := rsPrinter;
    Lbl.SetBounds(12, Y, 400, 20);
    Inc(Y, 22);

    First := rsSystemDefault;
    if ADefault <> '' then
      First := First + ' (' + ADefault + ')';
    Box := TComboBox.Create(F);
    Box.Parent := F;
    Box.Style := csDropDownList;
    Box.SetBounds(12, Y, 416, 28);
    Box.Items.Add(First);
    Sel := 0;
    for I := 0 to APrinters.Count - 1 do
    begin
      Box.Items.Add(APrinters[I]);
      if (APrinter <> '') and (APrinters[I] = APrinter) then
        Sel := I + 1;
    end;
    Box.Items.Add(rsPrintToFileItem);
    Box.ItemIndex := Sel;
    Inc(Y, 38);

    if APrinters.Count = 0 then
    begin
      Note := TLabel.Create(F);
      Note.Parent := F;
      Note.WordWrap := True;
      Note.Caption := rsNoPrinters;
      Note.SetBounds(12, Y, 416, 40);
      Inc(Y, 48);
    end;

    Lbl := TLabel.Create(F);
    Lbl.Parent := F;
    Lbl.Caption := rsCopies;
    Lbl.SetBounds(12, Y + 4, 80, 20);
    Copies := TSpinEdit.Create(F);
    Copies.Parent := F;
    Copies.MinValue := 1;
    Copies.MaxValue := 999;
    Copies.Value := ACopies;
    Copies.SetBounds(100, Y, 80, 28);
    Inc(Y, 46);

    Ok := StockButton(F, bkOK);
    Ok.Parent := F;
    Ok.Caption := rsPrint;
    Ok.ModalResult := mrOk;
    Ok.Default := True;
    Ok.SetBounds(F.ClientWidth - 180, Y, 80, 28);
    Cancel := StockButton(F, bkCancel);
    Cancel.Parent := F;
    Cancel.Caption := rsCancel;
    Cancel.ModalResult := mrCancel;
    Cancel.Cancel := True;
    Cancel.SetBounds(F.ClientWidth - 92, Y, 80, 28);
    F.ClientHeight := Y + 40;
    F.ActiveControl := Box;

    ScaleToScreen(F);

    FitToText(F);
    if F.ShowModal = mrOk then
    begin
      if Box.ItemIndex = Box.Items.Count - 1 then
        AToFile := True
      else if Box.ItemIndex <= 0 then
        APrinter := ''
      else
        APrinter := Box.Items[Box.ItemIndex];
      ACopies := Copies.Value;
      Result := True;
    end;
  finally
    F.Free;
  end;
end;

end.
