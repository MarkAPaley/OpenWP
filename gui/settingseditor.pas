unit SettingsEditor;

{ Help > Edit settings file: a plain text editor for OpenWP.ini.  The full
  path of the file is shown in the window's caption and in its status bar,
  so that the user can see where the file is kept.  Built in code so it
  needs no form resource. }

{$I defines.inc}

interface

uses
  Classes, SysUtils, Forms, Controls, StdCtrls, ExtCtrls, ComCtrls, Dialogs,
  LCLType, Settings;

{ Shows AFileName for editing.  True when the user saved a changed file. }
function EditSettingsFile(const AFileName: string): Boolean;

implementation

type
  TSettingsEditorForm = class(TForm)
  private
    FFileName: string;
    FMemo: TMemo;
    FStatus: TStatusBar;
    FSaved: Boolean;
    procedure MemoChange(Sender: TObject);
    procedure SaveClick(Sender: TObject);
    procedure FormKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure FormCloseQuery(Sender: TObject; var CanClose: Boolean);
    function SaveFile: Boolean;
    procedure UpdateStatus;
  public
    constructor CreateFor(const AFileName: string);
  end;

constructor TSettingsEditorForm.CreateFor(const AFileName: string);
var
  Note: TLabel;
  Bar: TPanel;
  Save, Cancel: TButton;
begin
  inherited CreateNew(nil);
  FFileName := AFileName;
  Caption := 'Settings file - ' + AFileName;
  BorderStyle := bsSizeable;
  Position := poScreenCenter;
  Width := 680;
  Height := 560;
  KeyPreview := True;
  OnKeyDown := @FormKeyDown;
  OnCloseQuery := @FormCloseQuery;

  FStatus := TStatusBar.Create(Self);
  FStatus.Parent := Self;
  FStatus.SimplePanel := True;

  Bar := TPanel.Create(Self);
  Bar.Parent := Self;
  Bar.Align := alBottom;
  Bar.Height := 48;
  Bar.BevelOuter := bvNone;
  Cancel := TButton.Create(Self);
  Cancel.Parent := Bar;
  Cancel.Caption := 'Cancel';
  Cancel.ModalResult := mrCancel;
  Cancel.Cancel := True;
  Cancel.SetBounds(Bar.Width - 96, 10, 84, 28);
  Cancel.Anchors := [akRight, akBottom];
  Save := TButton.Create(Self);
  Save.Parent := Bar;
  Save.Caption := '&Save';
  Save.OnClick := @SaveClick;
  Save.SetBounds(Bar.Width - 188, 10, 84, 28);
  Save.Anchors := [akRight, akBottom];
  { Keep the status bar below the buttons. }
  FStatus.Top := 3000;

  { A wrapped label aligned to the top gets the height its text needs at
    the current width, in the font it is drawn with. }
  Note := TLabel.Create(Self);
  Note.Parent := Self;
  Note.Align := alTop;
  Note.BorderSpacing.Around := 8;
  Note.WordWrap := True;
  Note.AutoSize := True;
  Note.Caption := 'This is the file where OpenWP remembers its settings.  ' +
    'Changes take effect when you press Save (Ctrl+S).  The window''s size ' +
    'and place, the zoom and the view are written again when OpenWP closes.';

  FMemo := TMemo.Create(Self);
  FMemo.Parent := Self;
  FMemo.Align := alClient;
  FMemo.BorderSpacing.Left := 8;
  FMemo.BorderSpacing.Right := 8;
  FMemo.WordWrap := False;
  FMemo.ScrollBars := ssAutoBoth;
  {$IFDEF WINDOWS}
  FMemo.Font.Name := 'Consolas';
  {$ELSE}
  FMemo.Font.Name := 'Monospace';
  {$ENDIF}
  if FileExists(AFileName) then
    FMemo.Lines.LoadFromFile(AFileName);
  FMemo.Modified := False;
  FMemo.OnChange := @MemoChange;
  ActiveControl := FMemo;
  UpdateStatus;
end;

procedure TSettingsEditorForm.UpdateStatus;
begin
  { The mark goes first: a long path is cut off at the right. }
  if FMemo.Modified then
    FStatus.SimpleText := 'Changed - ' + FFileName
  else
    FStatus.SimpleText := FFileName;
end;

procedure TSettingsEditorForm.MemoChange(Sender: TObject);
begin
  UpdateStatus;
end;

function TSettingsEditorForm.SaveFile: Boolean;
begin
  Result := WriteTextFileSafely(FFileName, FMemo.Lines);
  if Result then
  begin
    FMemo.Modified := False;
    FSaved := True;
    UpdateStatus;
  end
  else
    MessageDlg('Settings file', 'The settings file could not be saved:' +
      LineEnding + FFileName, mtError, [mbOK], 0);
end;

procedure TSettingsEditorForm.SaveClick(Sender: TObject);
begin
  if SaveFile then
    ModalResult := mrOk;
end;

procedure TSettingsEditorForm.FormKeyDown(Sender: TObject; var Key: Word;
  Shift: TShiftState);
begin
  if (Key = VK_S) and (Shift = [ssCtrl]) then
  begin
    Key := 0;
    SaveFile;
  end;
end;

procedure TSettingsEditorForm.FormCloseQuery(Sender: TObject; var CanClose: Boolean);
begin
  if not FMemo.Modified then
    Exit;
  case MessageDlg('Settings file', 'Save the changes to the settings file?',
    mtConfirmation, [mbYes, mbNo, mbCancel], 0) of
    mrYes: CanClose := SaveFile;
    mrNo: CanClose := True;
  else
    CanClose := False;
  end;
end;

function EditSettingsFile(const AFileName: string): Boolean;
var
  F: TSettingsEditorForm;
begin
  F := TSettingsEditorForm.CreateFor(AFileName);
  try
    F.ShowModal;
    Result := F.FSaved;
  finally
    F.Free;
  end;
end;

end.
