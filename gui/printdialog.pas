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
  Classes, SysUtils, Forms, Controls, StdCtrls, Spin;

{ APrinters: the printer names to offer; ADefault: the system's default one
  ('' if unknown).  APrinter is the name to preselect ('' for the system
  default) and receives the choice; ACopies likewise.  AToFile is True when
  "Print to file" was chosen.  True on Print. }
function AskPrint(APrinters: TStrings; const ADefault: string;
  var APrinter: string; var ACopies: Integer; out AToFile: Boolean): Boolean;

implementation

uses
  DialogFit;

const
  PrintToFileItem = 'Print to file (PDF or PostScript)...';

function AskPrint(APrinters: TStrings; const ADefault: string;
  var APrinter: string; var ACopies: Integer; out AToFile: Boolean): Boolean;
var
  F: TForm;
  Lbl, Note: TLabel;
  Box: TComboBox;
  Copies: TSpinEdit;
  Ok, Cancel: TButton;
  I, Y, Sel: Integer;
  First: string;
begin
  Result := False;
  AToFile := False;
  F := TForm.CreateNew(nil);
  try
    F.Caption := 'Print';
    F.BorderStyle := bsDialog;
    F.Position := poScreenCenter;
    F.ClientWidth := 440;
    Y := 14;

    Lbl := TLabel.Create(F);
    Lbl.Parent := F;
    Lbl.Caption := 'Printer:';
    Lbl.SetBounds(12, Y, 400, 20);
    Inc(Y, 22);

    First := 'System default';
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
    Box.Items.Add(PrintToFileItem);
    Box.ItemIndex := Sel;
    Inc(Y, 38);

    if APrinters.Count = 0 then
    begin
      Note := TLabel.Create(F);
      Note.Parent := F;
      Note.WordWrap := True;
      Note.Caption := 'No printers were found.  Choose Print to file, or the ' +
        'system default (if there is no print command the PDF opens in your viewer).';
      Note.SetBounds(12, Y, 416, 40);
      Inc(Y, 48);
    end;

    Lbl := TLabel.Create(F);
    Lbl.Parent := F;
    Lbl.Caption := 'Copies:';
    Lbl.SetBounds(12, Y + 4, 80, 20);
    Copies := TSpinEdit.Create(F);
    Copies.Parent := F;
    Copies.MinValue := 1;
    Copies.MaxValue := 999;
    Copies.Value := ACopies;
    Copies.SetBounds(100, Y, 80, 28);
    Inc(Y, 46);

    Ok := TButton.Create(F);
    Ok.Parent := F;
    Ok.Caption := 'Print';
    Ok.ModalResult := mrOk;
    Ok.Default := True;
    Ok.SetBounds(F.ClientWidth - 180, Y, 80, 28);
    Cancel := TButton.Create(F);
    Cancel.Parent := F;
    Cancel.Caption := 'Cancel';
    Cancel.ModalResult := mrCancel;
    Cancel.Cancel := True;
    Cancel.SetBounds(F.ClientWidth - 92, Y, 80, 28);
    F.ClientHeight := Y + 40;
    F.ActiveControl := Box;

    FitWrappedLabels(F);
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
