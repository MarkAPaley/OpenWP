unit TimedBackup;

{ Timed backups, after WordPerfect's: while a document has unsaved changes, a
  copy is written every few minutes to a backup folder (in the program's data
  folder, see Settings.AppDataFolder).  Saving the document, starting another
  or closing the program normally removes the copy, so a backup that is still
  there when OpenWP starts was left by a session that ended abnormally (a
  crash, a power cut), and is offered back.

  Each running OpenWP has one backup, named after its process id:
  backup-<pid>.owp, with backup-<pid>.info beside it holding the document's
  own file name (empty for an untitled one) and when the copy was made.  A
  backup whose process is still running belongs to another open OpenWP and is
  left alone. }

{$I defines.inc}

interface

uses
  Classes, SysUtils, DocumentModel;

type
  TOrphanBackup = record
    FileName: string;       { the backup itself }
    Original: string;       { the document's own file, '' when untitled }
    Saved: TDateTime;
  end;
  TOrphanBackups = array of TOrphanBackup;

{ The folder backups are kept in, with a trailing separator. }
function BackupFolder(const ADataFolder: string): string;

{ This process's backup file in AFolder. }
function OwnBackupName(const AFolder: string): string;

{ Writes Doc as this process's backup (safely, see DocPackage), noting
  AOriginal as the document's file name. }
procedure WriteTimedBackup(Doc: TDocument; const AFolder, AOriginal: string);

{ Removes this process's backup, if there is one. }
procedure RemoveOwnBackup(const AFolder: string);

{ Removes the backup AFileName and its notes. }
procedure RemoveBackup(const AFileName: string);

{ Backups in AFolder left by sessions that are no longer running. }
function FindOrphanBackups(const AFolder: string): TOrphanBackups;

{ Makes the orphan AFileName this process's own backup (after it has been
  opened), so that it is removed when the document is saved or closed. }
procedure AdoptBackup(const AFileName, AFolder: string);

{ True when a process with that id is running. }
function ProcessAlive(APid: Integer): Boolean;

implementation

uses
  OwnedObjects, DocPackage
  {$IFDEF UNIX}, BaseUnix{$ENDIF}{$IFDEF WINDOWS}, Windows{$ENDIF};

function BackupFolder(const ADataFolder: string): string;
begin
  Result := IncludeTrailingPathDelimiter(ADataFolder) + 'backup' + PathDelim;
end;

function InfoName(const ABackup: string): string;
begin
  Result := ChangeFileExt(ABackup, '.info');
end;

procedure AdoptBackup(const AFileName, AFolder: string);
var
  Own: string;
begin
  Own := OwnBackupName(AFolder);
  if AFileName = Own then
    Exit;
  RemoveOwnBackup(AFolder);
  RenameFile(AFileName, Own);
  if FileExists(InfoName(AFileName)) then
    RenameFile(InfoName(AFileName), InfoName(Own));
end;

function OwnBackupName(const AFolder: string): string;
begin
  Result := IncludeTrailingPathDelimiter(AFolder) + 'backup-' + IntToStr(GetProcessID) +
    PackageExtension;
end;

{ A time written by WriteInfo, or ADefault. }
function ParseStamp(const S: string; ADefault: TDateTime): TDateTime;
var
  F: TFormatSettings;
begin
  F := DefaultFormatSettings;
  F.DateSeparator := '-';
  F.TimeSeparator := ':';
  F.ShortDateFormat := 'yyyy-mm-dd';
  F.LongTimeFormat := 'hh:nn:ss';
  Result := StrToDateTimeDef(S, ADefault, F);
end;

{ The process id in a backup's name, or 0. }
function PidOf(const AFileName: string): Integer;
var
  N: string;
begin
  N := ChangeFileExt(ExtractFileName(AFileName), '');
  if Copy(N, 1, 7) <> 'backup-' then
    Exit(0);
  Result := StrToIntDef(Copy(N, 8, MaxInt), 0);
end;

function FindOrphanBackups(const AFolder: string): TOrphanBackups;
var
  SR: TSearchRec;
  B: TOrphanBackup;
  L: TStringList;
  Folder: string;
begin
  Result := nil;
  Folder := IncludeTrailingPathDelimiter(AFolder);
  if FindFirst(Folder + 'backup-*' + PackageExtension, faAnyFile, SR) = 0 then
  try
    repeat
      if ProcessAlive(PidOf(SR.Name)) then
        Continue;
      B.FileName := Folder + SR.Name;
      B.Original := '';
      B.Saved := SR.TimeStamp;
      if FileExists(InfoName(B.FileName)) then
      begin
        L := TStringList.Create;
        try
          try
            L.LoadFromFile(InfoName(B.FileName));
            B.Original := L.Values['Original'];
            B.Saved := ParseStamp(L.Values['Saved'], B.Saved);
          except
            { the notes are lost; the backup is still worth offering }
          end;
        finally
          L.Free;
        end;
      end;
      SetLength(Result, Length(Result) + 1);
      Result[High(Result)] := B;
    until FindNext(SR) <> 0;
  finally
    SysUtils.FindClose(SR);
  end;
end;

function ProcessAlive(APid: Integer): Boolean;
{$IFDEF WINDOWS}
var
  H: THandle;
  Code: DWORD;
{$ENDIF}
begin
  if APid <= 0 then
    Exit(False);
  if APid = Integer(GetProcessID) then
    Exit(True);
  {$IFDEF UNIX}
  Result := (FpKill(APid, 0) = 0) or (FpGetErrno = ESysEPERM);
  {$ENDIF}
  {$IFDEF WINDOWS}
  Result := False;
  H := OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, False, DWORD(APid));
  if H <> 0 then
  begin
    Code := 0;
    Result := GetExitCodeProcess(H, Code) and (Code = STILL_ACTIVE);
    CloseHandle(H);
  end;
  {$ENDIF}
end;

procedure RemoveBackup(const AFileName: string);
begin
  SysUtils.DeleteFile(AFileName);
  SysUtils.DeleteFile(InfoName(AFileName));
end;

procedure RemoveOwnBackup(const AFolder: string);
begin
  RemoveBackup(OwnBackupName(AFolder));
end;

procedure WriteInfo(const ABackup, AOriginal: string; ASaved: TDateTime);
var
  L: TStringList;
  LOwner: specialize TOwned<TStringList>;
begin
  L := LOwner.Own(TStringList.Create);
  L.Values['Original'] := AOriginal;
  L.Values['Saved'] := FormatDateTime('yyyy-mm-dd hh:nn:ss', ASaved);
  L.WriteBOM := False;
  L.SaveToFile(InfoName(ABackup));
end;

procedure WriteTimedBackup(Doc: TDocument; const AFolder, AOriginal: string);
var
  Name: string;
begin
  ForceDirectories(AFolder);
  Name := OwnBackupName(AFolder);
  SaveDocumentToFile(Doc, Name);
  WriteInfo(Name, AOriginal, Now);
end;

end.
