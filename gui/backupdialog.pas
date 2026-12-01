unit BackupDialog;

{ File > Backup settings: how often a timed backup is made, how many
  previous versions of a document are kept when it is saved, and a second
  folder (another drive) that every saved document is also copied to.  Built in code,
  so it needs no form resource. }

{$I defines.inc}

interface

uses
  Classes, SysUtils, Forms, Controls, StdCtrls, Spin, Dialogs;

{ AMinutes (0 = no timed backup), AVersions (0 = none kept) and ACopyFolder
  ('' = no copy) are shown and receive the new values.  AFolder is where
  timed backups go, shown for information.  Returns True on OK. }
function AskBackupSettings(var AMinutes, AVersions: Integer; var ACopyFolder: string;
  const AFolder: string): Boolean;

implementation

uses
  DialogFit;

type
  { Handlers for the folder buttons (event methods need an object). }
  TCopyFolderButtons = class
    Edit: TEdit;
    procedure Browse(Sender: TObject);
    procedure Clear(Sender: TObject);
  end;

procedure TCopyFolderButtons.Browse(Sender: TObject);
var
  D: TSelectDirectoryDialog;
begin
  D := TSelectDirectoryDialog.Create(nil);
  try
    D.Title := 'Folder for a copy of every saved document';
    if Edit.Text <> '' then
      D.InitialDir := Edit.Text;
    if D.Execute then
      Edit.Text := D.FileName;
  finally
    D.Free;
  end;
end;

procedure TCopyFolderButtons.Clear(Sender: TObject);
begin
  Edit.Text := '';
end;

function AskBackupSettings(var AMinutes, AVersions: Integer; var ACopyFolder: string;
  const AFolder: string): Boolean;
var
  F: TForm;
  L1, L2, L3, H1, H2, H3: TLabel;
  Minutes, Versions: TSpinEdit;
  CopyEdit: TEdit;
  BrowseBtn, ClearBtn, Ok, Cancel: TButton;
  Handlers: TCopyFolderButtons;
begin
  Handlers := TCopyFolderButtons.Create;
  Result := False;
  F := TForm.CreateNew(nil);
  try
    F.Caption := 'Backup Settings';
    F.BorderStyle := bsDialog;
    F.Position := poScreenCenter;
    F.ClientWidth := 480;

    L1 := TLabel.Create(F);
    L1.Parent := F;
    L1.Caption := 'Timed backup every';
    L1.SetBounds(12, 18, 200, 20);
    Minutes := TSpinEdit.Create(F);
    Minutes.Parent := F;
    Minutes.MinValue := 0;
    Minutes.MaxValue := 120;
    Minutes.Value := AMinutes;
    Minutes.SetBounds(220, 14, 80, 28);
    H1 := TLabel.Create(F);
    H1.Parent := F;
    H1.AutoSize := False;
    H1.WordWrap := True;
    H1.Caption := 'minutes (0 turns it off).  While the document has unsaved changes, a copy ' +
      'is kept in ' + AFolder + ' and offered back if OpenWP does not close normally.';
    H1.SetBounds(12, 48, 456, 56);

    L2 := TLabel.Create(F);
    L2.Parent := F;
    L2.Caption := 'Previous versions to keep';
    L2.SetBounds(12, 118, 200, 20);
    Versions := TSpinEdit.Create(F);
    Versions.Parent := F;
    Versions.MinValue := 0;
    Versions.MaxValue := 9;
    Versions.Value := AVersions;
    Versions.SetBounds(220, 114, 80, 28);
    H2 := TLabel.Create(F);
    H2.Parent := F;
    H2.AutoSize := False;
    H2.WordWrap := True;
    H2.Caption := 'Saving keeps the file as it was before as letter.owp.bk1, the one before ' +
      'that as .bk2, and so on.  Open them with File > Open.';
    H2.SetBounds(12, 148, 456, 40);

    L3 := TLabel.Create(F);
    L3.Parent := F;
    L3.Caption := 'Also save a copy in:';
    L3.SetBounds(12, 200, 456, 20);
    CopyEdit := TEdit.Create(F);
    CopyEdit.Parent := F;
    CopyEdit.Text := ACopyFolder;
    CopyEdit.SetBounds(12, 224, 280, 28);
    Handlers.Edit := CopyEdit;
    BrowseBtn := TButton.Create(F);
    BrowseBtn.Parent := F;
    BrowseBtn.Caption := 'Browse...';
    BrowseBtn.OnClick := @Handlers.Browse;
    BrowseBtn.SetBounds(300, 224, 80, 28);
    ClearBtn := TButton.Create(F);
    ClearBtn.Parent := F;
    ClearBtn.Caption := 'None';
    ClearBtn.OnClick := @Handlers.Clear;
    ClearBtn.SetBounds(388, 224, 80, 28);
    H3 := TLabel.Create(F);
    H3.Parent := F;
    H3.AutoSize := False;
    H3.WordWrap := True;
    H3.Caption := 'Every time a document is saved, a copy with the same name goes to this ' +
      'folder, best on another drive (a USB stick, a network drive), with its own previous ' +
      'versions.  If the folder is not there when you save, the document is still saved and ' +
      'you are told.  Documents with the same name in different folders share one copy.';
    H3.SetBounds(12, 258, 456, 72);

    Ok := TButton.Create(F);
    Ok.Parent := F;
    Ok.Caption := 'OK';
    Ok.Default := True;
    Ok.ModalResult := mrOk;
    Ok.SetBounds(F.ClientWidth - 180, 342, 80, 28);
    Cancel := TButton.Create(F);
    Cancel.Parent := F;
    Cancel.Caption := 'Cancel';
    Cancel.Cancel := True;
    Cancel.ModalResult := mrCancel;
    Cancel.SetBounds(F.ClientWidth - 92, 342, 80, 28);
    F.ClientHeight := 384;
    F.ActiveControl := Minutes;

    FitWrappedLabels(F);
    if F.ShowModal = mrOk then
    begin
      AMinutes := Minutes.Value;
      AVersions := Versions.Value;
      ACopyFolder := Trim(CopyEdit.Text);
      Result := True;
    end;
  finally
    F.Free;
    Handlers.Free;
  end;
end;

end.
