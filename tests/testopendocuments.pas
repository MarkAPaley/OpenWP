unit TestOpenDocuments;

{ Tests for OpenDocuments: which documents other running copies of OpenWP
  have open.  Another copy is stood in for by a record naming a real child
  process ("sleep"), so that it is alive, and by one naming a process that
  has ended, as after a crash. }

{$I defines.inc}

interface

uses
  SysUtils, Classes, Process, fpcunit, testregistry, OpenDocuments;

type
  TOpenDocumentTests = class(TTestCase)
  private
    FFolder: string;
    FChild: TProcess;
    procedure WriteRecord(AProcess: Integer; const ADocument, AProgram: string);
    function RecordName(AProcess: Integer): string;
    function ChildProgram: string;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure OwnClaimIsNotElsewhere;
    procedure ClaimWritesAndReleaseRemovesTheRecord;
    procedure LiveRecordMakesTheDocumentOpenElsewhere;
    procedure SameDocumentByAnotherSpellingIsFound;
    procedure DeadRecordIsIgnoredAndRemoved;
    procedure ReusedProcessIdIsIgnored;
    procedure NoRecordFolderMeansNothingIsOpen;
  end;

implementation

{$IFDEF UNIX}
uses
  BaseUnix;
{$ENDIF}

procedure TOpenDocumentTests.SetUp;
begin
  FFolder := IncludeTrailingPathDelimiter(GetTempDir(False)) + 'openwp-open-test-' +
    IntToStr(GetProcessID);
  ForceDirectories(FFolder);
  OpenRecordFolder := FFolder;
  FChild := nil;
end;

procedure TOpenDocumentTests.TearDown;
var
  SR: TSearchRec;
begin
  ClaimDocument('');
  if FChild <> nil then
  begin
    if FChild.Running then
      FChild.Terminate(0);
    FChild.Free;
  end;
  if FindFirst(IncludeTrailingPathDelimiter(FFolder) + '*', faAnyFile, SR) = 0 then
  begin
    repeat
      if (SR.Attr and faDirectory) = 0 then
        DeleteFile(IncludeTrailingPathDelimiter(FFolder) + SR.Name);
    until FindNext(SR) <> 0;
    FindClose(SR);
  end;
  RemoveDir(FFolder);
  OpenRecordFolder := '';
end;

function TOpenDocumentTests.RecordName(AProcess: Integer): string;
begin
  Result := IncludeTrailingPathDelimiter(FFolder) + IntToStr(AProcess) + '.txt';
end;

procedure TOpenDocumentTests.WriteRecord(AProcess: Integer;
  const ADocument, AProgram: string);
var
  L: TStringList;
begin
  L := TStringList.Create;
  try
    L.Values['document'] := ADocument;
    L.Values['program'] := AProgram;
    L.SaveToFile(RecordName(AProcess));
  finally
    L.Free;
  end;
end;

{ Starts a process that stays alive for the test; returns its program. }
function TOpenDocumentTests.ChildProgram: string;
var
  I: Integer;
begin
  FChild := TProcess.Create(nil);
  {$IFDEF UNIX}
  FChild.Executable := ExeSearch('sleep', GetEnvironmentVariable('PATH'));
  FChild.Parameters.Add('30');
  {$ELSE}
  FChild.Executable := ExeSearch('ping.exe', GetEnvironmentVariable('PATH'));
  FChild.Parameters.AddStrings(['-n', '30', '127.0.0.1']);
  FChild.ShowWindow := swoHIDE;
  {$ENDIF}
  FChild.Execute;
  {$IFDEF UNIX}
  { Just started, the child can still be a copy of this program, before it
    becomes "sleep": wait until it has. }
  for I := 1 to 200 do
  begin
    Result := fpReadLink('/proc/' + IntToStr(FChild.ProcessID) + '/exe');
    if (Result <> '') and (Result <> fpReadLink('/proc/self/exe')) then
      Break;
    Sleep(10);
  end;
  {$ELSE}
  Result := FChild.Executable;
  {$ENDIF}
end;

procedure TOpenDocumentTests.OwnClaimIsNotElsewhere;
begin
  ClaimDocument('/somewhere/letter.owp');
  AssertFalse('this copy''s own document', DocumentOpenElsewhere('/somewhere/letter.owp'));
end;

procedure TOpenDocumentTests.ClaimWritesAndReleaseRemovesTheRecord;
begin
  ClaimDocument('/somewhere/letter.owp');
  AssertTrue('record written', FileExists(RecordName(GetProcessID)));
  ClaimDocument('');
  AssertFalse('record removed', FileExists(RecordName(GetProcessID)));
end;

procedure TOpenDocumentTests.LiveRecordMakesTheDocumentOpenElsewhere;
var
  Prog: string;
begin
  Prog := ChildProgram;
  WriteRecord(FChild.ProcessID, ExpandFileName('/somewhere/letter.owp'), Prog);
  AssertTrue('open in the other copy', DocumentOpenElsewhere('/somewhere/letter.owp'));
  AssertFalse('another document is not', DocumentOpenElsewhere('/somewhere/other.owp'));
  AssertFalse('no document is not', DocumentOpenElsewhere(''));
end;

procedure TOpenDocumentTests.SameDocumentByAnotherSpellingIsFound;
var
  Prog: string;
begin
  Prog := ChildProgram;
  WriteRecord(FChild.ProcessID, ExpandFileName('/somewhere/letter.owp'), Prog);
  AssertTrue('with a detour', DocumentOpenElsewhere('/somewhere/sub/../letter.owp'));
end;

procedure TOpenDocumentTests.DeadRecordIsIgnoredAndRemoved;
var
  Prog: string;
  Dead: Integer;
begin
  Prog := ChildProgram;
  Dead := FChild.ProcessID;
  FChild.Terminate(0);
  FChild.WaitOnExit;
  WriteRecord(Dead, ExpandFileName('/somewhere/letter.owp'), Prog);
  AssertFalse('a crashed copy holds nothing', DocumentOpenElsewhere('/somewhere/letter.owp'));
  AssertFalse('its record is cleared away', FileExists(RecordName(Dead)));
end;

procedure TOpenDocumentTests.ReusedProcessIdIsIgnored;
begin
  ChildProgram;
  { The id is alive, but it is another program now. }
  WriteRecord(FChild.ProcessID, ExpandFileName('/somewhere/letter.owp'),
    '/no/such/OpenWP');
  AssertFalse('another program', DocumentOpenElsewhere('/somewhere/letter.owp'));
end;

procedure TOpenDocumentTests.NoRecordFolderMeansNothingIsOpen;
begin
  OpenRecordFolder := FFolder + '-missing';
  AssertFalse('nothing recorded', DocumentOpenElsewhere('/somewhere/letter.owp'));
  OpenRecordFolder := FFolder;
end;

initialization
  RegisterTest(TOpenDocumentTests);

end.
