unit ContentDialog;

{ The window in which the text of a header, footer or footnote is edited,
  as in WordPerfect: a small editor of its own over a copy of the content,
  with OK to keep the changes and Cancel to drop them.  Built in code so it
  needs no form resource. }

{$I defines.inc}

interface

uses
  Buttons, Classes, SysUtils, Forms, Controls, StdCtrls, ExtCtrls, Graphics, Dialogs,
  DocumentTokens, DocumentModel, Editor, EditorViews, TableDialogs, UIStrings;

type
  TContentKind = (ckHeaderFooter, ckFootnote);

{ Edits a copy of AContent.  On OK returns True and the edited copy in
  AResult (the caller owns it) and, for a header or footer, the pages it
  prints on in AOccurrence (in and out).  AContent is never changed. }
function EditContent(const ACaption: string; AKind: TContentKind;
  AContent: TDocument; var AOccurrence: THFOccurrence; out AResult: TDocument): Boolean;

implementation

uses
  DialogFit;

type
  TContentForm = class(TForm)
  private
    FDoc: TDocument;
    FEditor: TEditor;
    FKind: TContentKind;
    FOcc: TComboBox;
    FView: TDocumentView;
    function AddButton(AParent: TWinControl; const ACaption: string;
      AHandler: TNotifyEvent; var AX: Integer): TButton;
    procedure CaretMoved(Sender: TObject);
    procedure DoBold(Sender: TObject);
    procedure DocChanged(Sender: TObject);
    procedure DoCentre(Sender: TObject);
    procedure DoItalic(Sender: TObject);
    procedure DoLeft(Sender: TObject);
    procedure DoPageNumber(Sender: TObject);
    procedure DoRight(Sender: TObject);
    procedure DoTable(Sender: TObject);
    procedure DoUnderline(Sender: TObject);

  public
    constructor CreateFor(const ACaption: string; AKind: TContentKind;
      AContent: TDocument; AOccurrence: THFOccurrence);
    function Occurrence: THFOccurrence;
    { Hands the edited document over to the caller. }
    function TakeDocument: TDocument;
    destructor Destroy; override;
  end;

constructor TContentForm.CreateFor(const ACaption: string; AKind: TContentKind;
  AContent: TDocument; AOccurrence: THFOccurrence);
var
  Bar, Bottom: TPanel;
  X: Integer;
  Lbl: TLabel;
  Ok, Cancel: TBitBtn;
begin
  inherited CreateNew(nil);
  Caption := ACaption;
  Position := poScreenCenter;
  Width := 780;                  { room for the buttons and "Print on" }
  Height := 340;
  FDoc := CopyDocument(AContent);
  FEditor := TEditor.Create(FDoc);

  Bar := TPanel.Create(Self);
  Bar.Parent := Self;
  Bar.Align := alTop;
  Bar.Height := 40;
  Bar.BevelOuter := bvNone;
  X := 8;
  AddButton(Bar, rsBtnBold, @DoBold, X);
  AddButton(Bar, rsBtnItalic, @DoItalic, X);
  AddButton(Bar, rsBtnUnderline, @DoUnderline, X);
  AddButton(Bar, rsBtnLeft, @DoLeft, X);
  AddButton(Bar, rsBtnCentre, @DoCentre, X);
  AddButton(Bar, rsBtnRight, @DoRight, X);
  AddButton(Bar, rsBtnTable, @DoTable, X);
  FKind := AKind;
  if AKind = ckHeaderFooter then
  begin
    AddButton(Bar, rsBtnPageNumber, @DoPageNumber, X);
    Lbl := TLabel.Create(Self);
    Lbl.Parent := Bar;
    Lbl.Caption := rsPrintOn;
    Lbl.Left := X + 6;
    Lbl.Top := 12;
    FOcc := TComboBox.Create(Self);
    FOcc.Parent := Bar;
    FOcc.Style := csDropDownList;
    FOcc.Items.Add(rsEveryPage);
    FOcc.Items.Add(rsOddPages);
    FOcc.Items.Add(rsEvenPages);
    if AOccurrence in [hoEveryPage, hoOddPages, hoEvenPages] then
      FOcc.ItemIndex := Ord(AOccurrence)
    else
      FOcc.ItemIndex := 0;
    FOcc.TabStop := False;
    FOcc.Left := Lbl.Left + Lbl.Width + 70;
    FOcc.Top := 7;
    FOcc.Width := 120;
  end;

  Bottom := TPanel.Create(Self);
  Bottom.Parent := Self;
  Bottom.Align := alBottom;
  Bottom.Height := 44;
  Bottom.BevelOuter := bvNone;
  Ok := StockButton(Self, bkOK);
  Ok.Parent := Bottom;
  Ok.Caption := rsOK;
  Ok.ModalResult := mrOk;
  Ok.TabStop := False;
  Ok.Anchors := [akTop, akRight];
  Ok.SetBounds(Bottom.ClientWidth - 180, 8, 80, 28);
  Cancel := StockButton(Self, bkCancel);
  Cancel.Parent := Bottom;
  Cancel.Caption := rsCancel;
  Cancel.ModalResult := mrCancel;
  Cancel.TabStop := False;
  Cancel.Anchors := [akTop, akRight];
  Cancel.SetBounds(Bottom.ClientWidth - 92, 8, 80, 28);

  FView := TDocumentView.Create(Self, FEditor);
  FView.Parent := Self;
  FView.Align := alClient;
  FView.PageMode := False;
  FEditor.OnDocumentChanged := @DocChanged;
  FEditor.OnCaretChanged := @CaretMoved;
  FEditor.MoveDocumentEnd(False);
  ActiveControl := FView;
end;

function TContentForm.AddButton(AParent: TWinControl; const ACaption: string;
  AHandler: TNotifyEvent; var AX: Integer): TButton;
begin
  Result := TButton.Create(Self);
  Result.Parent := AParent;
  Result.Caption := ACaption;
  Result.OnClick := AHandler;
  Result.TabStop := False;
  Result.AutoSize := True;
  Result.Left := AX;
  Result.Top := 6;
  Result.Height := 28;
  AX := AX + Result.Width + 6;
end;

procedure TContentForm.CaretMoved(Sender: TObject);
begin
  FView.CaretChanged;
end;

procedure TContentForm.DoBold(Sender: TObject);
begin
  FEditor.ToggleBold;
  FView.SetFocus;
end;

procedure TContentForm.DocChanged(Sender: TObject);
begin
  FView.DocumentChanged;
end;

procedure TContentForm.DoCentre(Sender: TObject);
begin
  FEditor.SetAlignment(paCenter);
  FView.SetFocus;
end;

procedure TContentForm.DoItalic(Sender: TObject);
begin
  FEditor.ToggleItalic;
  FView.SetFocus;
end;

procedure TContentForm.DoLeft(Sender: TObject);
begin
  FEditor.SetAlignment(paLeft);
  FView.SetFocus;
end;

procedure TContentForm.DoPageNumber(Sender: TObject);
begin
  FEditor.InsertPageNumber;
  FView.SetFocus;
end;

procedure TContentForm.DoRight(Sender: TObject);
begin
  FEditor.SetAlignment(paRight);
  FView.SetFocus;
end;

{ A table across the width of a header or footer, or of a note's text
  (which starts 14 points in, after the note's number). }
procedure TContentForm.DoTable(Sender: TObject);
var
  NC, NR: Integer;
  Sides: TCellSides;
  Setup: TPageSetup;
  W: Double;
begin
  if FEditor.InTableAtCaret then
  begin
    ShowMessage(rsTableInTable);
    Exit;
  end;
  if not AskNewTable(NC, NR, Sides) then
    Exit;
  Setup := FDoc.Defaults.PageSetup;
  W := Setup.Width - Setup.MarginLeft - Setup.MarginRight;
  if FKind = ckFootnote then
    W := W - 14;
  FEditor.InsertTable(NC, NR, Sides, W);
  FView.SetFocus;
end;

procedure TContentForm.DoUnderline(Sender: TObject);
begin
  FEditor.ToggleUnderline;
  FView.SetFocus;
end;

function TContentForm.Occurrence: THFOccurrence;
begin
  if (FOcc <> nil) and (FOcc.ItemIndex >= 0) then
    Result := THFOccurrence(FOcc.ItemIndex)
  else
    Result := hoEveryPage;
end;

function TContentForm.TakeDocument: TDocument;
begin
  Result := FDoc;
  FreeAndNil(FView);
  FreeAndNil(FEditor);
  FDoc := nil;
end;

destructor TContentForm.Destroy;
begin
  { The view refers to the editor: let the components go first. }
  FreeAndNil(FView);
  FEditor.Free;
  FDoc.Free;
  inherited Destroy;
end;

function EditContent(const ACaption: string; AKind: TContentKind;
  AContent: TDocument; var AOccurrence: THFOccurrence; out AResult: TDocument): Boolean;
var
  F: TContentForm;
begin
  AResult := nil;
  F := TContentForm.CreateFor(ACaption, AKind, AContent, AOccurrence);
  try
    FitButtons(F);
    Result := F.ShowModal = mrOk;
    if Result then
    begin
      AOccurrence := F.Occurrence;
      AResult := F.TakeDocument;
    end;
  finally
    F.Free;
  end;
end;

end.
