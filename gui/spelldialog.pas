unit SpellDialog;

{ The Spelling window: stays open next to the document like Find and
  replace, so you can also click into the document and fix a word by hand.
  It shows the word and the suggestions and passes the buttons on; the main
  form runs the check (see SpellCheck). }

{$I defines.inc}

interface

uses
  Buttons, Classes, SysUtils, Forms, Controls, StdCtrls, Graphics, LCLType, SpellCheck, UIStrings;

type
  TSpellCommand = (scChange, scChangeAll, scSkip, scSkipAll, scAdd, scLanguage,
    scCapitals, scClose);

  TSpellCommandEvent = procedure(Sender: TObject; ACommand: TSpellCommand) of object;

  TSpellForm = class(TForm)
  private
    FButtons: array[scChange..scAdd] of TButton;
    FCapitals: TCheckBox;
    FChangeTo: TEdit;
    FFilling: Boolean;
    FLanguage: TComboBox;
    FList: TListBox;
    FOnCommand: TSpellCommandEvent;
    FStatus: TLabel;
    FWord, FWordLabel: TLabel;
    procedure ButtonClick(Sender: TObject);
    procedure CapitalsClick(Sender: TObject);
    procedure CloseClick(Sender: TObject);
    procedure FormClosed(Sender: TObject; var CloseAction: TCloseAction);
    function GetChangeTo: UnicodeString;
    function GetLanguage: string;
    function GetSkipCapitals: Boolean;
    procedure LanguageChange(Sender: TObject);
    procedure ListClick(Sender: TObject);
    procedure ListDblClick(Sender: TObject);
    procedure Send(ACommand: TSpellCommand);
    procedure SetSkipCapitals(AValue: Boolean);

  public
    constructor Create(AOwner: TComponent); override;
    procedure Open;
    { ANames holds Name=path pairs as ListDictionaries gives them (nil keeps
      the list); ACurrent is selected. }
    procedure SetLanguages(ANames: TStrings; const ACurrent: string);
    procedure SetStatus(const AText: string);
    { The check is complete (or cannot go on): the buttons are disabled. }
    procedure ShowDone(const AText: string);
    { AWhere is '' in the body, else 'Header A', 'Footnote 2' and so on. }
    procedure ShowWord(const AWord: UnicodeString; const ASuggestions: TWordList;
      const AWhere: string);
    property ChangeTo: UnicodeString read GetChangeTo;
    property Language: string read GetLanguage;
    property OnCommand: TSpellCommandEvent read FOnCommand write FOnCommand;
    property SkipCapitals: Boolean read GetSkipCapitals write SetSkipCapitals;
  end;

implementation

uses
  DialogFit;

const
  Captions: array[scChange..scAdd] of string = (rsSpellChange, rsSpellChangeAll, rsSpellSkip,
    rsSpellSkipAll, rsSpellAdd);

constructor TSpellForm.Create(AOwner: TComponent);
var
  L: TLabel;
  B: TButton;
  CloseBtn: TBitBtn;
  C: TSpellCommand;
begin
  inherited CreateNew(AOwner);
  Caption := rsSpelling;
  BorderStyle := bsDialog;
  FormStyle := fsStayOnTop;
  Position := poMainFormCenter;
  ClientWidth := 520;
  KeyPreview := True;
  OnClose := @FormClosed;

  FWordLabel := TLabel.Create(Self);
  FWordLabel.Parent := Self;
  FWordLabel.Caption := rsNotInDictionary;
  FWordLabel.SetBounds(12, 14, 120, 20);
  FWord := TLabel.Create(Self);
  FWord.Parent := Self;
  FWord.SetBounds(136, 14, 220, 20);
  FWord.Font.Style := [fsBold];

  L := TLabel.Create(Self);
  L.Parent := Self;
  L.Caption := rsChangeTo;
  L.SetBounds(12, 46, 120, 20);
  FChangeTo := TEdit.Create(Self);
  FChangeTo.Parent := Self;
  FChangeTo.SetBounds(136, 42, 220, 24);
  L.FocusControl := FChangeTo;

  L := TLabel.Create(Self);
  L.Parent := Self;
  L.Caption := rsSuggestions;
  L.SetBounds(12, 78, 120, 20);
  FList := TListBox.Create(Self);
  FList.Parent := Self;
  FList.SetBounds(136, 76, 220, 132);
  FList.OnClick := @ListClick;
  FList.OnDblClick := @ListDblClick;
  L.FocusControl := FList;

  for C := Low(FButtons) to High(FButtons) do
  begin
    B := TButton.Create(Self);
    B.Parent := Self;
    B.Caption := Captions[C];
    B.Tag := Ord(C);
    B.SetBounds(372, 10 + Ord(C) * 32, 136, 28);
    B.OnClick := @ButtonClick;
    if C = scChange then
      B.Default := True;
    FButtons[C] := B;
  end;
  CloseBtn := StockButton(Self, bkClose);
  CloseBtn.Parent := Self;
  CloseBtn.Caption := rsClose;
  CloseBtn.Cancel := True;
  CloseBtn.OnClick := @CloseClick;
  CloseBtn.SetBounds(372, 10 + 5 * 32, 136, 28);

  L := TLabel.Create(Self);
  L.Parent := Self;
  L.Caption := rsDictionary;
  L.SetBounds(12, 224, 120, 20);
  FLanguage := TComboBox.Create(Self);
  FLanguage.Parent := Self;
  FLanguage.Style := csDropDownList;
  FLanguage.SetBounds(136, 220, 140, 24);
  FLanguage.OnChange := @LanguageChange;
  L.FocusControl := FLanguage;

  FCapitals := TCheckBox.Create(Self);
  FCapitals.Parent := Self;
  FCapitals.Caption := rsSkipCapitals;
  FCapitals.SetBounds(290, 222, 220, 22);
  FCapitals.OnClick := @CapitalsClick;

  FStatus := TLabel.Create(Self);
  FStatus.Parent := Self;
  FStatus.SetBounds(12, 256, 496, 20);
  FStatus.Font.Style := [fsItalic];
  ClientHeight := 284;
  FitButtons(Self);
end;

procedure TSpellForm.ButtonClick(Sender: TObject);
begin
  FStatus.Caption := '';
  Send(TSpellCommand((Sender as TButton).Tag));
end;

procedure TSpellForm.CapitalsClick(Sender: TObject);
begin
  if not FFilling then
    Send(scCapitals);
end;

procedure TSpellForm.CloseClick(Sender: TObject);
begin
  Close;
end;

procedure TSpellForm.FormClosed(Sender: TObject; var CloseAction: TCloseAction);
begin
  CloseAction := caHide;
  Send(scClose);
end;

function TSpellForm.GetChangeTo: UnicodeString;
begin
  Result := UTF8Decode(FChangeTo.Text);
end;

function TSpellForm.GetLanguage: string;
begin
  if FLanguage.ItemIndex < 0 then
    Result := ''
  else
    Result := FLanguage.Items[FLanguage.ItemIndex];
end;

function TSpellForm.GetSkipCapitals: Boolean;
begin
  Result := FCapitals.Checked;
end;

procedure TSpellForm.LanguageChange(Sender: TObject);
begin
  if not FFilling then
    Send(scLanguage);
end;

procedure TSpellForm.ListClick(Sender: TObject);
begin
  if FList.ItemIndex >= 0 then
    FChangeTo.Text := FList.Items[FList.ItemIndex];
end;

procedure TSpellForm.ListDblClick(Sender: TObject);
begin
  if FList.ItemIndex >= 0 then
  begin
    FChangeTo.Text := FList.Items[FList.ItemIndex];
    Send(scChange);
  end;
end;

procedure TSpellForm.Open;
begin
  FStatus.Caption := '';
  Show;
  BringToFront;
end;

procedure TSpellForm.Send(ACommand: TSpellCommand);
begin
  if Assigned(FOnCommand) then
    FOnCommand(Self, ACommand);
end;

procedure TSpellForm.SetLanguages(ANames: TStrings; const ACurrent: string);
var
  I: Integer;
begin
  FFilling := True;
  try
    if ANames <> nil then
    begin
      FLanguage.Items.Clear;
      for I := 0 to ANames.Count - 1 do
        FLanguage.Items.Add(ANames.Names[I]);
    end;
    FLanguage.ItemIndex := FLanguage.Items.IndexOf(ACurrent);
  finally
    FFilling := False;
  end;
end;

procedure TSpellForm.SetSkipCapitals(AValue: Boolean);
begin
  FFilling := True;
  try
    FCapitals.Checked := AValue;
  finally
    FFilling := False;
  end;
end;

procedure TSpellForm.SetStatus(const AText: string);
begin
  FStatus.Caption := AText;
end;

procedure TSpellForm.ShowDone(const AText: string);
var
  C: TSpellCommand;
begin
  FWordLabel.Caption := rsNotInDictionary;
  FWord.Caption := '';
  FChangeTo.Text := '';
  FList.Items.Clear;
  for C := Low(FButtons) to High(FButtons) do
    FButtons[C].Enabled := False;
  FStatus.Caption := AText;
end;

procedure TSpellForm.ShowWord(const AWord: UnicodeString; const ASuggestions: TWordList;
  const AWhere: string);
var
  S: UnicodeString;
  C: TSpellCommand;
begin
  if AWhere = '' then
    FWordLabel.Caption := rsNotInDictionary
  else
    FWordLabel.Caption := Format(rsSpellIn, [AWhere]);
  FWord.Caption := UTF8Encode(AWord);
  FList.Items.BeginUpdate;
  try
    FList.Items.Clear;
    for S in ASuggestions do
      FList.Items.Add(UTF8Encode(S));
  finally
    FList.Items.EndUpdate;
  end;
  if FList.Items.Count > 0 then
  begin
    FList.ItemIndex := 0;
    FChangeTo.Text := FList.Items[0];
  end
  else
    FChangeTo.Text := UTF8Encode(AWord);
  for C := Low(FButtons) to High(FButtons) do
    FButtons[C].Enabled := True;
  if Visible and FChangeTo.CanFocus then
  begin
    FChangeTo.SetFocus;
    FChangeTo.SelectAll;
  end;
end;

end.
