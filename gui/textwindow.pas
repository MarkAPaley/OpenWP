unit TextWindow;

{ A window that shows a long text to read (Help > License, Help > Privacy
  Policy): read-only, wrapped, scrollable, resizable; the text can be
  selected and copied.  Built in code so it needs no form resource. }

{$I defines.inc}

interface

uses
  Buttons, Classes, SysUtils, Forms, Controls, StdCtrls, ExtCtrls, UIStrings, DialogFit;

procedure ShowTextWindow(const ACaption: string; const AText: UnicodeString);

implementation

procedure ShowTextWindow(const ACaption: string; const AText: UnicodeString);
var
  F: TForm;
  Memo: TMemo;
  Bar: TPanel;
  Close: TBitBtn;
begin
  F := TForm.CreateNew(nil);
  try
    F.Caption := ACaption;
    F.BorderStyle := bsSizeable;
    F.Position := poScreenCenter;
    F.Width := 680;
    F.Height := 600;
    Bar := TPanel.Create(F);
    Bar.Parent := F;
    Bar.Align := alBottom;
    Bar.Height := 48;
    Bar.BevelOuter := bvNone;
    Close := StockButton(F, bkClose);
    Close.Parent := Bar;
    Close.Caption := rsClose;
    Close.ModalResult := mrOk;
    Close.Cancel := True;
    Close.Default := True;
    Close.SetBounds(Bar.Width - 96, 10, 84, 28);
    Close.Anchors := [akRight, akBottom];
    Memo := TMemo.Create(F);
    Memo.Parent := F;
    Memo.Align := alClient;
    Memo.BorderSpacing.Around := 8;
    Memo.ReadOnly := True;
    Memo.WordWrap := True;
    Memo.ScrollBars := ssAutoVertical;
    Memo.Lines.Text := string(UTF8Encode(AText));
    Memo.SelStart := 0;
    F.ActiveControl := Memo;
    ScaleToScreen(F);
    FitToText(F);
    F.ShowModal;
  finally
    F.Free;
  end;
end;

end.
