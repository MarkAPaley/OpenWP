unit UILanguageDialog;

{ View > Program language: the language of the program's own menus, dialogs
  and messages, when it should differ from the computer's.  The choice is the
  [Interface] Language setting (see UILanguage); the program's text takes its
  language at start-up, so the new one is used from the next start.

  The choices are "the same as the computer", English, and every language
  there is a translation file for, each named in its own language so that it
  can be found whatever language the dialog itself is in, and in the order
  SortedByNativeName gives.  Built in code, so
  it needs no form resource. }

{$I defines.inc}

interface

uses
  Buttons, Classes, SysUtils, Forms, Controls, StdCtrls, UIStrings;

{ ASetting is the setting now ("auto", "en", "de", "pt-BR") and receives the
  new one.  Returns True on OK with a different choice. }
function AskUILanguage(var ASetting: string): Boolean;

implementation

uses
  Types, Graphics, LCLType, AppInfo, DialogFit, UILanguage;

type
  { The list's events: drawing a row, and double-clicking a language to
    choose it (event methods need an object). }
  TListHandlers = class
    Form: TForm;
    List: TListBox;
    Rows: Integer;      { rows the list should show without scrolling }
    Fitted: Boolean;
    procedure DoubleClick(Sender: TObject);
    procedure Grow(Data: PtrInt);
    procedure DrawItem(Control: TWinControl; Index: Integer; ARect: TRect;
      State: TOwnerDrawState);
  end;

procedure TListHandlers.DoubleClick(Sender: TObject);
begin
  if TListBox(Sender).ItemIndex >= 0 then
    Form.ModalResult := mrOk;
end;

{ Makes the list Data pixels taller, moving what lies below it down. }
procedure TListHandlers.Grow(Data: PtrInt);
var
  I: Integer;
  C: TControl;
begin
  for I := 0 to Form.ControlCount - 1 do
  begin
    C := Form.Controls[I];
    if C.Top >= List.Top + List.Height then
      C.Top := C.Top + Integer(Data);
  end;
  List.Height := List.Height + Integer(Data);
  Form.ClientHeight := Form.ClientHeight + Integer(Data);
end;

{ Rows are asked for at the height the tallest name needs (see
  AskUILanguage), so that names in other scripts fit.  A widget set may
  still draw them taller (GTK adds padding), so the first row drawn gives
  the real height and the list is made tall enough for Rows of them. }
procedure TListHandlers.DrawItem(Control: TWinControl; Index: Integer;
  ARect: TRect; State: TOwnerDrawState);
var
  C: TCanvas;
  Text: string;
  Delta: Integer;
begin
  if not Fitted then
  begin
    Fitted := True;
    Delta := Rows * (ARect.Bottom - ARect.Top) - List.ClientHeight;
    if Delta > 0 then
      Application.QueueAsyncCall(@Grow, Delta);
  end;
  C := TListBox(Control).Canvas;
  C.FillRect(ARect);
  Text := TListBox(Control).Items[Index];
  C.TextOut(ARect.Left + 4, ARect.Top + (ARect.Bottom - ARect.Top - C.TextHeight(Text)) div 2, Text);
end;

function IsAutoSetting(const S: string): Boolean;
begin
  Result := (Trim(S) = '') or SameText(Trim(S), 'auto');
end;

{ The setting value for a translation file's suffix: "pt_BR" -> "pt-BR". }
function SettingFor(const ASuffix: string): string;
begin
  Result := StringReplace(ASuffix, '_', '-', [rfReplaceAll]);
end;

{ What a setting gives in use: the suffix of the file it loads, 'en' when
  it loads none. }
function InUse(const AFolders: TStringArray; const ASetting: string): string;
var
  Suffix: string;
begin
  if FindTranslation(AFolders, TranslationBaseName, UILanguageTags(ASetting), Suffix) = '' then
    Suffix := 'en';
  Result := Suffix;
end;

function AskUILanguage(var ASetting: string): Boolean;
var
  F: TForm;
  Prompt, Note: TLabel;
  List: TListBox;
  Ok, Cancel: TBitBtn;
  Handlers: TListHandlers;
  Folders, Suffixes: TStringArray;
  Values: TStringList;
  Suffix, Current: string;
  I, Rows, RowHeight, Y: Integer;
begin
  Result := False;
  Folders := LanguageFolders;
  Suffixes := SortedByNativeName(AvailableTranslations(Folders, TranslationBaseName));
  { Values[I] is the setting row I stands for. }
  Values := TStringList.Create;
  Handlers := TListHandlers.Create;
  F := TForm.CreateNew(nil);
  try
    F.Caption := rsUILanguageTitle;
    F.BorderStyle := bsDialog;
    F.Position := poScreenCenter;
    F.ClientWidth := 400;
    Handlers.Form := F;

    Prompt := TLabel.Create(F);
    Prompt.Parent := F;
    Prompt.AutoSize := False;
    Prompt.WordWrap := True;
    Prompt.Caption := rsUILanguagePrompt;
    Prompt.SetBounds(12, 12, 376, 20);

    List := TListBox.Create(F);
    List.Parent := F;
    List.Items.Add(Format(rsUILanguageAuto, [LanguageNativeName(InUse(Folders, 'auto'))]));
    Values.Add('auto');
    List.Items.Add(LanguageNativeName('en'));
    Values.Add('en');
    for Suffix in Suffixes do
      if not SameText(Suffix, 'en') then
      begin
        List.Items.Add(LanguageNativeName(Suffix));
        Values.Add(SettingFor(Suffix));
      end;
    { The row of the setting now: "auto", or the language it loads (a
      language with no file shows as the English it gives). }
    if IsAutoSetting(ASetting) then
      Current := 'auto'
    else
      Current := SettingFor(InUse(Folders, ASetting));
    List.ItemIndex := Values.IndexOf(Current);
    if List.ItemIndex < 0 then
      List.ItemIndex := 0;
    List.OnDblClick := @Handlers.DoubleClick;
    Rows := List.Items.Count;
    if Rows > 12 then
      Rows := 12;
    { Rows as tall as the tallest name, measured in the list's font. }
    F.Canvas.Font := List.Font;
    RowHeight := 0;
    for I := 0 to List.Items.Count - 1 do
      if F.Canvas.TextHeight(List.Items[I]) > RowHeight then
        RowHeight := F.Canvas.TextHeight(List.Items[I]);
    RowHeight := DesignPx(F, RowHeight) + 6;
    List.Style := lbOwnerDrawFixed;
    List.ItemHeight := RowHeight;
    List.OnDrawItem := @Handlers.DrawItem;
    Handlers.List := List;
    Handlers.Rows := Rows;
    List.SetBounds(12, 40, 376, Rows * RowHeight + 4);

    Y := List.Top + List.Height + 10;
    Note := TLabel.Create(F);
    Note.Parent := F;
    Note.AutoSize := False;
    Note.WordWrap := True;
    Note.Caption := Format(rsUILanguageNote, [AppName]);
    Note.SetBounds(12, Y, 376, 40);

    Y := Note.Top + Note.Height + 12;
    Ok := StockButton(F, bkOK);
    Ok.Parent := F;
    Ok.Caption := rsOK;
    Ok.Default := True;
    Ok.ModalResult := mrOk;
    Ok.SetBounds(F.ClientWidth - 180, Y, 80, 28);
    Cancel := StockButton(F, bkCancel);
    Cancel.Parent := F;
    Cancel.Caption := rsCancel;
    Cancel.Cancel := True;
    Cancel.ModalResult := mrCancel;
    Cancel.SetBounds(F.ClientWidth - 92, Y, 80, 28);
    F.ClientHeight := Y + 40;
    F.ActiveControl := List;

    ScaleToScreen(F);

    FitToText(F);
    if (F.ShowModal = mrOk) and (List.ItemIndex >= 0) then
    begin
      I := List.ItemIndex;
      if Values[I] <> Current then
      begin
        ASetting := Values[I];
        Result := True;
      end;
    end;
  finally
    Application.RemoveAsyncCalls(Handlers);
    F.Free;
    Handlers.Free;
    Values.Free;
  end;
end;

end.
