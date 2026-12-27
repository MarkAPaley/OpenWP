unit FindDialog;

{ The Find and Replace window: stays open next to the document so you can
  keep finding.  It only collects what to look for and which button was
  pressed; the main form does the searching. }

{$I defines.inc}

interface

uses
  Buttons, Classes, SysUtils, Forms, Controls, StdCtrls, Graphics,
  LCLType, TextSearch, UIStrings;

type
  TFindCommand = (fcFindNext, fcFindPrevious, fcReplace, fcReplaceAll);

  TFindCommandEvent = procedure(Sender: TObject;
    ACommand: TFindCommand) of object;

  TFindForm = class(TForm)
  private
    FCase, FWord: TCheckBox;
    FFind, FReplace: TEdit;
    FOnCommand: TFindCommandEvent;
    FStatus: TLabel;
    procedure ButtonClick(Sender: TObject);
    procedure CloseClick(Sender: TObject);
    function GetNeedle: unicodestring;
    function GetOptions: TFindOptions;
    function GetReplacement: unicodestring;
    procedure SetNeedle(const AValue: unicodestring);
    procedure SetOptions(const AValue: TFindOptions);
    procedure SetReplacement(const AValue: unicodestring);

  public
    constructor Create(AOwner: TComponent); override;
    { Shows the window with the Find box focused (and the text selected). }
    procedure Open(const ASeed: unicodestring);
    procedure SetStatus(const AText: String);
    property Needle: unicodestring read GetNeedle write SetNeedle;
    property OnCommand: TFindCommandEvent read FOnCommand write FOnCommand;
    property Options: TFindOptions read GetOptions write SetOptions;
    property Replacement: unicodestring read GetReplacement
      write SetReplacement;
  end;

implementation

uses
  DialogFit;

const
  Captions: array[TFindCommand] of String = (rsFindNext, rsFindPrevious,
    rsFindReplaceBtn, rsFindReplaceAll);

constructor TFindForm.Create(AOwner: TComponent);
var
  L: TLabel;
  B: TButton;
  CloseBtn: TBitBtn;
  C: TFindCommand;
begin
  inherited CreateNew(AOwner);
  Caption := rsFindReplace;
  BorderStyle := bsDialog;
  FormStyle := fsStayOnTop;
  Position := poMainFormCenter;
  ClientWidth := 520;
  ClientHeight := 150;
  KeyPreview := True;

  L := TLabel.Create(Self);
  L.Parent := Self;
  L.Caption := rsFindFind;
  L.SetBounds(12, 16, 80, 20);
  FFind := TEdit.Create(Self);
  FFind.Parent := Self;
  FFind.SetBounds(96, 12, 260, 24);

  L := TLabel.Create(Self);
  L.Parent := Self;
  L.Caption := rsFindReplaceWith;
  L.SetBounds(12, 50, 84, 20);
  FReplace := TEdit.Create(Self);
  FReplace.Parent := Self;
  FReplace.SetBounds(96, 46, 260, 24);

  FCase := TCheckBox.Create(Self);
  FCase.Parent := Self;
  FCase.Caption := rsFindMatchCase;
  FCase.SetBounds(96, 84, 130, 22);
  FWord := TCheckBox.Create(Self);
  FWord.Parent := Self;
  FWord.Caption := rsFindWholeWord;
  FWord.SetBounds(230, 84, 130, 22);

  FStatus := TLabel.Create(Self);
  FStatus.Parent := Self;
  FStatus.SetBounds(12, 120, 340, 20);
  FStatus.Font.Style := [fsItalic];

  for C := Low(TFindCommand) to High(TFindCommand) do
  begin
    B := TButton.Create(Self);
    B.Parent := Self;
    B.Caption := Captions[C];
    B.Tag := Ord(C);
    B.SetBounds(372, 10 + Ord(C) * 32, 136, 28);
    B.OnClick := @ButtonClick;
    if C = fcFindNext then B.Default := True;
  end;
  CloseBtn := StockButton(Self, bkClose);
  CloseBtn.Parent := Self;
  CloseBtn.Caption := rsClose;
  CloseBtn.Cancel := True;
  CloseBtn.OnClick := @CloseClick;
  { not modal, so a ModalResult wouldn't close it }
  CloseBtn.SetBounds(372, 10 + 4 * 32, 136, 28);
  ClientHeight := 10 + 5 * 32 + 8;
  FStatus.Top := ClientHeight - 28;
  FitButtons(Self);
end;

procedure TFindForm.ButtonClick(Sender: TObject);
begin
  FStatus.Caption := '';
  if Assigned(FOnCommand) then
    FOnCommand(Self, TFindCommand((Sender as TButton).Tag));
end;

procedure TFindForm.CloseClick(Sender: TObject);
begin
  Close;
end;

function TFindForm.GetNeedle: unicodestring;
begin
  Result := UTF8Decode(FFind.Text);
end;

function TFindForm.GetOptions: TFindOptions;
begin
  Result.MatchCase := FCase.Checked;
  Result.WholeWord := FWord.Checked;
end;

function TFindForm.GetReplacement: unicodestring;
begin
  Result := UTF8Decode(FReplace.Text);
end;

procedure TFindForm.Open(const ASeed: unicodestring);
begin
  if ASeed <> '' then SetNeedle(ASeed);
  FStatus.Caption := '';
  Show;
  BringToFront;
  FFind.SetFocus;
  FFind.SelectAll;
end;

procedure TFindForm.SetNeedle(const AValue: unicodestring);
begin
  FFind.Text := UTF8Encode(AValue);
end;

procedure TFindForm.SetOptions(const AValue: TFindOptions);
begin
  FCase.Checked := AValue.MatchCase;
  FWord.Checked := AValue.WholeWord;
end;

procedure TFindForm.SetReplacement(const AValue: unicodestring);
begin
  FReplace.Text := UTF8Encode(AValue);
end;

procedure TFindForm.SetStatus(const AText: String);
begin
  FStatus.Caption := AText;
end;

end.
