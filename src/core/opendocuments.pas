unit OpenDocuments;

{ Which documents the running copies of OpenWP have open, so that a second
  copy opening the same document can open it read-only instead of letting
  two windows save over each other.

  Each running copy that has a document open keeps a small record file,
  <process id>.txt, in a folder in the user's temporary folder: the
  document's full path on the first line, the program file of the process
  on the second.  A record is believed while its process is still running
  and is still that program (a process id can be handed on to another
  program once the first one has ended); a record left behind by a crash
  fails that test and is deleted by whoever finds it.

  Only copies run by the same user on the same computer see each other.
  Nothing here raises: a record that cannot be written or read just means
  the document is not known to be open. }

{$I defines.inc}

interface

{ True when another running OpenWP has AFileName open. }
function DocumentOpenElsewhere(const AFileName: string): Boolean;

{ Records AFileName as the document this OpenWP has open, in place of the
  one before; '' records none. }
procedure ClaimDocument(const AFileName: string);

{$IFDEF UNIX}
{ The program file process AProcess is running, or '' when that cannot be
  read (it has ended, or belongs to another user). }
function ProgramOfProcess(AProcess: Integer): string;
{$ENDIF}

{ The folder the records are kept in.  Tests point it somewhere else. }
var
  OpenRecordFolder: string = '';

implementation

uses
  {$IFDEF WINDOWS}Windows,{$ENDIF}
  {$IFDEF UNIX}BaseUnix,{$ENDIF}
  {$IFDEF DARWIN}CTypes,{$ENDIF}
  Classes, SysUtils, PathUtils;

var
  Claimed: string = '';
  ClaimMade: Boolean = False;

function RecordFolder: string;
begin
  if OpenRecordFolder <> '' then
    Exit(OpenRecordFolder);
  {$IFDEF UNIX}
  { /tmp is shared by every user: each gets a folder of their own. }
  Result := CombinePath(GetTempDir(False), 'OpenWP-open-' + IntToStr(fpgetuid));
  {$ELSE}
  Result := CombinePath(GetTempDir(False), 'OpenWP-open');
  {$ENDIF}
end;

function OwnId: Integer;
begin
  Result := Integer(GetProcessID);
end;

function RecordFile(AProcess: Integer): string;
begin
  Result := CombinePath(RecordFolder, IntToStr(AProcess) + '.txt');
end;

{$IFDEF WINDOWS}
type
  TQueryFullProcessImageName = function(AProcess: THandle; AFlags: DWORD;
    AName: PWideChar; var ASize: DWORD): BOOL; stdcall;

const
  PROCESS_QUERY_LIMITED_INFORMATION = $1000;

{ The program file of process AHandle, or '' when Windows will not say
  (Windows XP has no QueryFullProcessImageNameW). }
function ImageOf(AHandle: THandle): string;
var
  Query: TQueryFullProcessImageName;
  Buf: array[0..1023] of WideChar;
  Size: DWORD;
begin
  Result := '';
  Pointer(Query) := GetProcAddress(GetModuleHandle('kernel32.dll'),
    'QueryFullProcessImageNameW');
  if not Assigned(Query) then
    Exit;
  Size := Length(Buf);
  if Query(AHandle, 0, @Buf[0], Size) then
    Result := UTF8Encode(UnicodeString(Copy(Buf, 0, Size)));
end;

function OwnProgram: string;
begin
  Result := ImageOf(GetCurrentProcess);
end;

{ alive: still running; AProgram: its program file, '' when unknown. }
function ProcessState(AProcess: Integer; out AProgram: string): Boolean;
var
  H: THandle;
  Code: DWORD;
begin
  AProgram := '';
  H := OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, False, DWORD(AProcess));
  if H = 0 then
    { Running but not ours to look at, or gone. }
    Exit(GetLastError = ERROR_ACCESS_DENIED);
  try
    Result := GetExitCodeProcess(H, @Code) and (Code = STILL_ACTIVE);
    if Result then
      AProgram := ImageOf(H);
  finally
    CloseHandle(H);
  end;
end;
{$ENDIF}

{$IFDEF UNIX}
{$IFDEF DARWIN}
{ macOS has no /proc; its C library answers instead. }
function proc_pidpath(pid: cint; buffer: Pointer; buffersize: cuint32): cint;
  cdecl; external 'c';

function ProgramOfProcess(AProcess: Integer): string;
var
  Buf: array[0..4095] of AnsiChar;
  Len: Integer;
begin
  Result := '';
  Len := proc_pidpath(AProcess, @Buf[0], SizeOf(Buf));
  if Len > 0 then
    SetString(Result, PAnsiChar(@Buf[0]), Len);
end;
{$ELSE}
function ProgramOfProcess(AProcess: Integer): string;
begin
  Result := fpReadLink('/proc/' + IntToStr(AProcess) + '/exe');
end;
{$ENDIF}

function OwnProgram: string;
begin
  Result := ProgramOfProcess(OwnId);
end;

function ProcessState(AProcess: Integer; out AProgram: string): Boolean;
begin
  AProgram := '';
  { Signal 0 only asks whether the process is there; EPERM means it is,
    under another user. }
  Result := (fpKill(AProcess, 0) = 0) or (fpgeterrno = ESysEPERM);
  if Result then
    AProgram := ProgramOfProcess(AProcess);
end;
{$ENDIF}

{ True when the record of process AProcess, made by program AProgram, is
  still believed. }
function RecordIsLive(AProcess: Integer; const AProgram: string): Boolean;
var
  Running: string;
begin
  if not ProcessState(AProcess, Running) then
    Exit(False);
  { Its program cannot be read (another user's process, say): the benefit
    of the doubt.  A different program: the id has been handed on. }
  Result := (Running = '') or (AProgram = '') or SameFileName(Running, AProgram);
end;

function NormalName(const AFileName: string): string;
begin
  Result := ExpandFileName(AFileName);
end;

function DocumentOpenElsewhere(const AFileName: string): Boolean;
var
  SR: TSearchRec;
  Lines: TStringList;
  Me, Id: Integer;
  Name, F: string;
begin
  Result := False;
  if AFileName = '' then
    Exit;
  Name := NormalName(AFileName);
  Me := OwnId;
  Lines := TStringList.Create;
  try
    if FindFirst(CombinePath(RecordFolder, '*.txt'), faAnyFile, SR) = 0 then
      try
        repeat
          Id := StrToIntDef(ChangeFileExt(SR.Name, ''), 0);
          if (Id <= 0) or (Id = Me) then
            Continue;
          F := CombinePath(RecordFolder, SR.Name);
          try
            Lines.LoadFromFile(F);
          except
            Continue;
          end;
          if Lines.Count = 0 then
            Continue;
          if not RecordIsLive(Id, Lines.Values['program']) then
          begin
            DeleteFile(F);
            Continue;
          end;
          if SameFileName(Lines.Values['document'], Name) then
            Exit(True);
        until FindNext(SR) <> 0;
      finally
        FindClose(SR);
      end;
  finally
    Lines.Free;
  end;
end;

procedure ClaimDocument(const AFileName: string);
var
  Name: string;
  Lines: TStringList;
begin
  if AFileName = '' then
    Name := ''
  else
    Name := NormalName(AFileName);
  if ClaimMade and (Name = Claimed) then
    Exit;
  Claimed := Name;
  ClaimMade := True;
  if Name = '' then
  begin
    DeleteFile(RecordFile(OwnId));
    Exit;
  end;
  Lines := TStringList.Create;
  try
    Lines.Values['document'] := Name;
    Lines.Values['program'] := OwnProgram;
    try
      ForceDirectories(RecordFolder);
      Lines.SaveToFile(RecordFile(OwnId));
    except
      { not recorded: other copies just will not know }
    end;
  finally
    Lines.Free;
  end;
end;

finalization
  if ClaimMade and (Claimed <> '') then
    DeleteFile(RecordFile(OwnId));
end.
