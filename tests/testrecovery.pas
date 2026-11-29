unit TestRecovery;

{ Tests for guarding documents against damage: the recovery record, safe
  saving with previous versions, repair on opening, and salvage.  Files are
  damaged on purpose, as a bad disk would. }

{$I defines.inc}

interface

uses
  SysUtils, Classes, fpcunit, testregistry, DocumentTokens, DocumentModel,
  DocPackage, Serialization, RecoveryRecord, Salvage, WpImage, TimedBackup, TestHelpers;

type
  TRecoveryRecordTests = class(TTestCase)
  private
    function RandomData(ASize: Integer): TBytes;
    function WithRecord(const AData: TBytes): TBytes;
  published
    procedure IntactDataIsIntact;
    procedure ScatteredDamageIsRebuilt;
    procedure TooMuchDamageIsReported;
    procedure OneDamagedHeaderCopyIsEnough;
    procedure TinyDataIsProtected;
  end;

  TSafeSaveTests = class(TTestCase)
  private
    Path: string;
    procedure Cleanup;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure PackageIsStoredWithARecoveryRecord;
    procedure PreviousVersionsAreKept;
    procedure NoTemporaryFileIsLeft;
    procedure PreviousVersionNames;
    procedure CopyGoesToTheOtherFolder;
  end;

  TRepairTests = class(TTestCase)
  private
    Path: string;
    function Rich: TDocument;
    function Xml(D: TDocument): string;
    function FileBytes: TBytes;
    procedure PutBytes(const B: TBytes);
    procedure Damage(var B: TBytes; AAt, ACount: Integer);
    function FindText(const B: TBytes; const AText: string): Integer;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure DamagedTextIsRepairedExactly;
    procedure DamagedIndexIsRebuilt;
    procedure LostDiskSectorIsRebuilt;
    procedure HopelessFileIsSalvaged;
    procedure WithoutSalvageAHopelessFileFails;
    procedure OldCompressedFileCutShortIsSalvaged;
  end;

  TTimedBackupTests = class(TTestCase)
  private
    Folder: string;
    procedure Clear;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure OwnBackupIsWrittenAndRemoved;
    procedure OrphansAreFoundAndAdopted;
  end;

  TSalvageTests = class(TTestCase)
  published
    procedure LostEndTagEndsTheParagraph;
    procedure LostStartTagStartsOne;
    procedure DamagedCodeIsDropped;
    procedure DamagedTextKeepsWhatIsReadable;
    procedure FootnoteNestingIsRebuilt;
    procedure PicturesWithoutDataAreDropped;
  end;

implementation

{ ---- the recovery record ---- }

function TRecoveryRecordTests.RandomData(ASize: Integer): TBytes;
var
  I: Integer;
begin
  RandSeed := 1234;
  Result := nil;
  SetLength(Result, ASize);
  for I := 0 to ASize - 1 do
    Result[I] := Random(256);
end;

{ AData followed by its recovery record, as in a package. }
function TRecoveryRecordTests.WithRecord(const AData: TBytes): TBytes;
var
  R: TBytes;
begin
  R := BuildRecoveryRecord(AData[0], Length(AData));
  Result := nil;
  SetLength(Result, Length(AData) + Length(R));
  Move(AData[0], Result[0], Length(AData));
  Move(R[0], Result[Length(AData)], Length(R));
end;

procedure TRecoveryRecordTests.IntactDataIsIntact;
var
  F, Crcs: TBytes;
  Info: TRecoveryInfo;
  At: Int64;
begin
  F := WithRecord(RandomData(50000));
  AssertTrue('found', FindRecoveryRecord(F, Info, At, Crcs));
  AssertEquals('protected length', 50000, Info.ProtectedLength);
  AssertTrue('about a tenth', Info.ParityBlocks * Info.BlockSize < 50000 div 5);
  AssertTrue(RepairData(F, Info, At, Crcs) = rrIntact);
end;

procedure TRecoveryRecordTests.ScatteredDamageIsRebuilt;
var
  Orig, F, Crcs: TBytes;
  Info: TRecoveryInfo;
  At: Int64;
  I, J: Integer;
begin
  Orig := RandomData(200000);
  F := WithRecord(Orig);
  AssertTrue(FindRecoveryRecord(F, Info, At, Crcs));
  { As many bad places as there are parity blocks, in different blocks, one
    of them a run of bad bytes like a lost sector. }
  for I := 0 to Info.ParityBlocks - 1 do
    F[I * 7 * Info.BlockSize div 2 + 13] := F[I * 7 * Info.BlockSize div 2 + 13] xor $5A;
  for J := 0 to 99 do
    F[Info.BlockSize * 3 + J] := 0;
  AssertTrue('repaired', RepairData(F, Info, At, Crcs) = rrRepaired);
  AssertTrue('bad blocks counted', Info.BadBlocks >= Info.ParityBlocks - 1);
  AssertTrue('same as before', CompareMem(@F[0], @Orig[0], Length(Orig)));
end;

procedure TRecoveryRecordTests.TooMuchDamageIsReported;
var
  F, Crcs: TBytes;
  Info: TRecoveryInfo;
  At: Int64;
  I: Integer;
begin
  F := WithRecord(RandomData(100000));
  AssertTrue(FindRecoveryRecord(F, Info, At, Crcs));
  for I := 0 to Info.ParityBlocks do
    F[I * Info.BlockSize] := F[I * Info.BlockSize] xor 1;
  AssertTrue(RepairData(F, Info, At, Crcs) = rrTooDamaged);
end;

procedure TRecoveryRecordTests.OneDamagedHeaderCopyIsEnough;
var
  Orig, F, Crcs, R: TBytes;
  Info: TRecoveryInfo;
  At: Int64;
begin
  Orig := RandomData(30000);
  F := WithRecord(Orig);
  R := BuildRecoveryRecord(Orig[0], Length(Orig));
  { Spoil the second copy of the header (at the end) and some data. }
  F[Length(F) - 10] := F[Length(F) - 10] xor $FF;
  F[100] := F[100] xor $FF;
  AssertTrue('found the first copy', FindRecoveryRecord(F, Info, At, Crcs));
  AssertTrue('repaired', RepairData(F, Info, At, Crcs) = rrRepaired);
  AssertTrue(CompareMem(@F[0], @Orig[0], Length(Orig)));
  { And the other way round: the first copy spoilt. }
  F := WithRecord(Orig);
  F[Length(Orig) + 3] := F[Length(Orig) + 3] xor $FF;
  F[200] := F[200] xor $FF;
  AssertTrue('found the second copy', FindRecoveryRecord(F, Info, At, Crcs));
  AssertTrue('repaired too', RepairData(F, Info, At, Crcs) = rrRepaired);
  AssertTrue(CompareMem(@F[0], @Orig[0], Length(Orig)));
  AssertTrue(Length(R) > 0);
end;

procedure TRecoveryRecordTests.TinyDataIsProtected;
var
  Orig, F, Crcs: TBytes;
  Info: TRecoveryInfo;
  At: Int64;
begin
  Orig := RandomData(10);
  F := WithRecord(Orig);
  AssertTrue(FindRecoveryRecord(F, Info, At, Crcs));
  AssertEquals('one block', 1, Info.DataBlocks);
  F[5] := 0;
  F[6] := 0;
  AssertTrue(RepairData(F, Info, At, Crcs) = rrRepaired);
  AssertTrue(CompareMem(@F[0], @Orig[0], Length(Orig)));
end;

{ ---- safe saving ---- }

procedure TSafeSaveTests.SetUp;
begin
  Path := TempFilePath('owp-safe-save' + PackageExtension);
  Cleanup;
end;

procedure TSafeSaveTests.TearDown;
begin
  Cleanup;
end;

procedure TSafeSaveTests.Cleanup;
var
  N: Integer;
begin
  DeleteFile(Path);
  DeleteFile(Path + '.tmp');
  for N := 1 to 4 do
    DeleteFile(PreviousVersionName(Path, N));
end;

function DocWith(const AText: UnicodeString): TDocument;
begin
  Result := TDocument.Create;
  Result.AppendText(Result.Paragraphs[0], AText);
end;

function TextOf(const AFileName: string): UnicodeString;
var
  D: TDocument;
begin
  D := TDocument.Create;
  try
    LoadDocumentFromFile(D, AFileName);
    Result := D.Paragraphs[0].PlainText;
  finally
    D.Free;
  end;
end;

procedure TSafeSaveTests.PackageIsStoredWithARecoveryRecord;
var
  D: TDocument;
  F: TFileStream;
  S: RawByteString;
  Parts: TPackageParts;
begin
  D := DocWith('Readable without unpacking');
  try
    SaveDocumentToFile(D, Path);
  finally
    D.Free;
  end;
  F := TFileStream.Create(Path, fmOpenRead);
  try
    S := '';
    SetLength(S, F.Size);
    F.ReadBuffer(S[1], F.Size);
  finally
    F.Free;
  end;
  AssertTrue('the text is in the file as it is', Pos('<text>Readable without unpacking</text>', S) > 0);
  AssertTrue('a recovery record', Pos('OWPRECV1', S) > 0);
  { The end record: the central directory's size and offset add up to where
    the end record starts. }
  AssertEquals('end record', $06054B50, PLongWord(@S[Length(S) - 21])^);
  AssertEquals('directory size and offset', Length(S) - 22,
    Int64(PLongWord(@S[Length(S) - 21 + 12])^) + PLongWord(@S[Length(S) - 21 + 16])^);
  { An ordinary ZIP reader (the one older versions use) reads it. }
  Parts := TPackageParts.Create;
  try
    ReadPackageFile(Path, Parts);
    AssertTrue(Parts.Has(PartDocument));
    AssertTrue(Parts.Has(PartRecovery));
  finally
    Parts.Free;
  end;
  AssertU('reads back', 'Readable without unpacking', TextOf(Path));
end;

procedure TSafeSaveTests.PreviousVersionsAreKept;
var
  D: TDocument;
  I: Integer;
begin
  for I := 1 to 4 do
  begin
    D := DocWith('version ' + UnicodeString(IntToStr(I)));
    try
      SaveDocumentToFile(D, Path, 2);
    finally
      D.Free;
    end;
  end;
  AssertU('current', 'version 4', TextOf(Path));
  AssertU('newest previous', 'version 3', TextOf(PreviousVersionName(Path, 1)));
  AssertU('older previous', 'version 2', TextOf(PreviousVersionName(Path, 2)));
  AssertFalse('only two kept', FileExists(PreviousVersionName(Path, 3)));
end;

procedure TSafeSaveTests.NoTemporaryFileIsLeft;
var
  D: TDocument;
begin
  D := DocWith('x');
  try
    SaveDocumentToFile(D, Path);
    SaveDocumentToFile(D, Path);
  finally
    D.Free;
  end;
  AssertTrue(FileExists(Path));
  AssertFalse(FileExists(Path + '.tmp'));
  AssertFalse('no versions unless asked', FileExists(PreviousVersionName(Path, 1)));
end;

procedure TSafeSaveTests.PreviousVersionNames;
begin
  AssertEquals('a.owp.bk1', PreviousVersionName('a.owp', 1));
  AssertTrue(IsPreviousVersionName('a.owp.bk1'));
  AssertTrue(IsPreviousVersionName('a.owp.BK12'));
  AssertFalse(IsPreviousVersionName('a.owp'));
  AssertFalse(IsPreviousVersionName('a.bk'));
  AssertFalse(IsPreviousVersionName('a.bkx'));
end;

procedure TSafeSaveTests.CopyGoesToTheOtherFolder;
var
  D: TDocument;
  Other, Copy1: string;
begin
  Other := TempFilePath('owp-copy-folder');
  ForceDirectories(Other);
  Copy1 := IncludeTrailingPathDelimiter(Other) + ExtractFileName(Path);
  D := DocWith('first');
  try
    AssertEquals('none without a folder', '', CopyTargetFor(Path, ''));
    AssertEquals('none to its own folder', '', CopyTargetFor(Path, ExtractFileDir(Path)));
    AssertEquals(Copy1, CopyTargetFor(Path, Other));
    SaveDocumentToFile(D, Path);
    SaveDocumentCopy(D, Path, Other, 1);
    AssertU('copied', 'first', TextOf(Copy1));
    D.Reset;
    D.AppendText(D.Paragraphs[0], 'second');
    SaveDocumentCopy(D, Path, Other, 1);
    AssertU('copy updated', 'second', TextOf(Copy1));
    AssertU('its previous version kept', 'first', TextOf(PreviousVersionName(Copy1, 1)));
    try
      SaveDocumentCopy(D, Path, IncludeTrailingPathDelimiter(Other) + 'not-plugged-in');
      Fail('expected an error');
    except
      on E: EPackageError do
        AssertTrue(E.Message, Pos('not available', E.Message) > 0);
    end;
    AssertFalse('the folder is not made', DirectoryExists(IncludeTrailingPathDelimiter(Other) +
      'not-plugged-in'));
  finally
    D.Free;
    DeleteFile(Copy1);
    DeleteFile(PreviousVersionName(Copy1, 1));
    RemoveDir(Other);
  end;
end;

{ ---- repair on opening ---- }

procedure TRepairTests.SetUp;
begin
  Path := TempFilePath('owp-repair' + PackageExtension);
  DeleteFile(Path);
end;

procedure TRepairTests.TearDown;
begin
  DeleteFile(Path);
end;

function TRepairTests.Rich: TDocument;
var
  I: Integer;
  P: TParagraph;
  Note: TDocument;
begin
  Result := TDocument.Create;
  for I := 1 to 300 do
  begin
    if I = 1 then
      P := Result.Paragraphs[0]
    else
      P := Result.AppendParagraph;
    if I mod 10 = 0 then
      Result.AppendElement(P, TToggleElement.Create(tgBold, True));
    Result.AppendText(P, 'Paragraph ' + UnicodeString(IntToStr(I)) +
      ' has some words in it, so that the file is several blocks long.');
    if I mod 10 = 0 then
      Result.AppendElement(P, TToggleElement.Create(tgBold, False));
    if I = 150 then
    begin
      Note := NewContentDocument(Result.Defaults);
      Note.AppendText(Note.Paragraphs[0], 'A note in the middle.');
      Result.AppendElement(P, TFootnoteElement.Create(Note));
      Result.AppendText(P, WideChar(ObjectCharacter));
    end;
  end;
end;

function TRepairTests.Xml(D: TDocument): string;
var
  S: TStringStream;
begin
  S := TStringStream.Create('');
  try
    SaveDocumentXml(D, S);
    Result := S.DataString;
  finally
    S.Free;
  end;
end;

function TRepairTests.FileBytes: TBytes;
var
  F: TFileStream;
begin
  F := TFileStream.Create(Path, fmOpenRead);
  try
    Result := nil;
    SetLength(Result, F.Size);
    F.ReadBuffer(Result[0], F.Size);
  finally
    F.Free;
  end;
end;

procedure TRepairTests.PutBytes(const B: TBytes);
var
  F: TFileStream;
begin
  F := TFileStream.Create(Path, fmCreate);
  try
    F.WriteBuffer(B[0], Length(B));
  finally
    F.Free;
  end;
end;

procedure TRepairTests.Damage(var B: TBytes; AAt, ACount: Integer);
var
  I: Integer;
begin
  for I := AAt to AAt + ACount - 1 do
    B[I] := B[I] xor $A5;
end;

function TRepairTests.FindText(const B: TBytes; const AText: string): Integer;
var
  S: RawByteString;
begin
  S := '';
  SetLength(S, Length(B));
  Move(B[0], S[1], Length(B));
  Result := Pos(AText, S) - 1;
end;

procedure TRepairTests.DamagedTextIsRepairedExactly;
var
  D, Back: TDocument;
  B: TBytes;
  R: TLoadReport;
begin
  D := Rich;
  Back := TDocument.Create;
  try
    SaveDocumentToFile(D, Path);
    B := FileBytes;
    Damage(B, FindText(B, 'Paragraph 17 '), 40);
    Damage(B, FindText(B, 'A note in the middle'), 5);
    Damage(B, FindText(B, 'Paragraph 280 '), 1);
    PutBytes(B);
    LoadDocumentFromFileEx(Back, Path, True, R);
    AssertTrue('repaired', R.Outcome = loRepaired);
    AssertTrue(R.Detail, Pos('rebuilt', R.Detail) > 0);
    AssertEquals('exactly as saved', Xml(D), Xml(Back));
    { LoadDocumentFromFile repairs too. }
    Back.Reset;
    LoadDocumentFromFile(Back, Path);
    AssertEquals(Xml(D), Xml(Back));
  finally
    Back.Free;
    D.Free;
  end;
end;

procedure TRepairTests.DamagedIndexIsRebuilt;
var
  D, Back: TDocument;
  B: TBytes;
  R: TLoadReport;
  I: Integer;
begin
  D := Rich;
  Back := TDocument.Create;
  try
    SaveDocumentToFile(D, Path);
    B := FileBytes;
    { The central directory and its end record, at the end of the file. }
    for I := Length(B) - 60 to Length(B) - 1 do
      B[I] := 0;
    PutBytes(B);
    LoadDocumentFromFileEx(Back, Path, True, R);
    AssertTrue('repaired', R.Outcome = loRepaired);
    AssertEquals(Xml(D), Xml(Back));
  finally
    Back.Free;
    D.Free;
  end;
end;

procedure TRepairTests.LostDiskSectorIsRebuilt;
var
  D, Back: TDocument;
  B: TBytes;
  R: TLoadReport;
  I: Integer;
begin
  { A whole 4 KB sector of the file reads back as zeros. }
  D := Rich;
  Back := TDocument.Create;
  try
    SaveDocumentToFile(D, Path);
    B := FileBytes;
    AssertTrue('several sectors long', Length(B) > 3 * 4096);
    for I := 4096 to 2 * 4096 - 1 do
      B[I] := 0;
    PutBytes(B);
    LoadDocumentFromFileEx(Back, Path, True, R);
    AssertTrue('repaired', R.Outcome = loRepaired);
    AssertEquals(Xml(D), Xml(Back));
  finally
    Back.Free;
    D.Free;
  end;
end;

procedure TRepairTests.HopelessFileIsSalvaged;
var
  D, Back: TDocument;
  B: TBytes;
  R: TLoadReport;
  At: Integer;
  All: UnicodeString;
  I: Integer;
begin
  D := Rich;
  Back := TDocument.Create;
  try
    SaveDocumentToFile(D, Path);
    B := FileBytes;
    { The recovery record wiped out (both copies of its header), and a
      damaged paragraph. }
    At := FindText(B, 'OWPRECV1');
    while At >= 0 do
    begin
      Damage(B, At, 8);
      At := FindText(B, 'OWPRECV1');
    end;
    Damage(B, FindText(B, 'Paragraph 42 ') + 12, 6);
    PutBytes(B);
    LoadDocumentFromFileEx(Back, Path, True, R);
    AssertTrue('salvaged', R.Outcome = loSalvaged);
    AssertEquals('all paragraphs', D.ParagraphCount, Back.ParagraphCount);
    All := '';
    for I := 0 to Back.ParagraphCount - 1 do
      All := All + Back.Paragraphs[I].PlainText + #10;
    AssertTrue('undamaged text kept', Pos('Paragraph 41 has some words', All) > 0);
    { The bytes from the space after "42" on were spoilt: what comes before
      and after is kept, with a mark where they were. }
    AssertTrue('the damaged one in part', Pos('Paragraph 42' + WideChar($FFFD), All) > 0);
    AssertTrue('and its end', Pos('ome words in it, so that the file is several blocks long.',
      Back.Paragraphs[41].PlainText) > 0);
    AssertTrue('formatting kept', Pos('<toggle name="bold" on="true"/>', Xml(Back)) > 0);
    AssertTrue('the note kept', Pos('A note in the middle', Xml(Back)) > 0);
  finally
    Back.Free;
    D.Free;
  end;
end;

procedure TRepairTests.WithoutSalvageAHopelessFileFails;
var
  D: TDocument;
  B: TBytes;
  At: Integer;
begin
  D := Rich;
  try
    SaveDocumentToFile(D, Path);
    B := FileBytes;
    At := FindText(B, 'OWPRECV1');
    while At >= 0 do
    begin
      Damage(B, At, 8);
      At := FindText(B, 'OWPRECV1');
    end;
    Damage(B, FindText(B, 'Paragraph 42 '), 6);
    PutBytes(B);
    D.Reset;
    try
      LoadDocumentFromFile(D, Path);
      Fail('expected an error');
    except
      on E: EPackageError do
        AssertTrue(E.Message, Pos('could not be repaired', E.Message) > 0);
    end;
  finally
    D.Free;
  end;
end;

procedure TRepairTests.OldCompressedFileCutShortIsSalvaged;
var
  D, Back: TDocument;
  Parts: TPackageParts;
  B: TBytes;
  R: TLoadReport;
begin
  { Files written before 0.20 were compressed and had no recovery record. }
  D := Rich;
  Back := TDocument.Create;
  Parts := TPackageParts.Create;
  try
    BuildPackageParts(D, Parts);
    WritePackageFile(Path, Parts);
    B := FileBytes;
    SetLength(B, Length(B) div 3);
    PutBytes(B);
    LoadDocumentFromFileEx(Back, Path, True, R);
    AssertTrue('salvaged', R.Outcome = loSalvaged);
    AssertU('the start is there', D.Paragraphs[0].PlainText, Back.Paragraphs[0].PlainText);
    AssertTrue('some paragraphs', Back.ParagraphCount > 10);
  finally
    Parts.Free;
    Back.Free;
    D.Free;
  end;
end;

{ ---- timed backups ---- }

procedure TTimedBackupTests.SetUp;
begin
  Folder := BackupFolder(TempFilePath('owp-backup-test'));
  ForceDirectories(Folder);
  Clear;
end;

procedure TTimedBackupTests.TearDown;
begin
  Clear;
  RemoveDir(Folder);
  RemoveDir(ExtractFileDir(ExcludeTrailingPathDelimiter(Folder)));
end;

procedure TTimedBackupTests.Clear;
var
  SR: TSearchRec;
begin
  if FindFirst(Folder + '*', faAnyFile, SR) = 0 then
  try
    repeat
      if (SR.Attr and faDirectory) = 0 then
        DeleteFile(Folder + SR.Name);
    until FindNext(SR) <> 0;
  finally
    FindClose(SR);
  end;
end;

procedure TTimedBackupTests.OwnBackupIsWrittenAndRemoved;
var
  D: TDocument;
begin
  D := DocWith('unsaved work');
  try
    WriteTimedBackup(D, Folder, '/home/someone/letter.owp');
  finally
    D.Free;
  end;
  AssertTrue(FileExists(OwnBackupName(Folder)));
  AssertU('readable', 'unsaved work', TextOf(OwnBackupName(Folder)));
  AssertEquals('ours is not an orphan while we run', 0, Length(FindOrphanBackups(Folder)));
  RemoveOwnBackup(Folder);
  AssertFalse(FileExists(OwnBackupName(Folder)));
  AssertFalse(FileExists(ChangeFileExt(OwnBackupName(Folder), '.info')));
end;

procedure TTimedBackupTests.OrphansAreFoundAndAdopted;
var
  D: TDocument;
  O: TOrphanBackups;
  Stamp: TDateTime;
begin
  { What a session that crashed leaves: a backup under a process id that is
    no longer running. }
  D := DocWith('rescued');
  try
    WriteTimedBackup(D, Folder, '/home/someone/letter.owp');
  finally
    D.Free;
  end;
  Stamp := Now;
  RenameFile(OwnBackupName(Folder), Folder + 'backup-999999999' + PackageExtension);
  RenameFile(ChangeFileExt(OwnBackupName(Folder), '.info'), Folder + 'backup-999999999.info');
  AssertFalse(ProcessAlive(999999999));
  O := FindOrphanBackups(Folder);
  AssertEquals('one orphan', 1, Length(O));
  AssertEquals('/home/someone/letter.owp', O[0].Original);
  AssertTrue('when', Abs(O[0].Saved - Stamp) < 1 / 24);
  AdoptBackup(O[0].FileName, Folder);
  AssertTrue('now ours', FileExists(OwnBackupName(Folder)));
  AssertFalse(FileExists(O[0].FileName));
  AssertEquals(0, Length(FindOrphanBackups(Folder)));
  AssertU('adopted', 'rescued', TextOf(OwnBackupName(Folder)));
end;

{ ---- salvage ---- }

const
  Hd = '<?xml version="1.0" encoding="UTF-8"?>' + #10 + '<document format="1">' + #10;
  Ft = '</document>' + #10;

function Salvaged(const AXml: string; out ALost: Integer): TDocument;
var
  S: TStringStream;
begin
  Result := TDocument.Create;
  S := TStringStream.Create(SalvageDocumentXml(AXml, True, ALost));
  try
    LoadDocumentXml(Result, S);
  finally
    S.Free;
  end;
end;

procedure TSalvageTests.LostEndTagEndsTheParagraph;
var
  D: TDocument;
  Lost: Integer;
begin
  D := Salvaged(Hd + '  <paragraph>' + #10 + '    <text>one</text>' + #10 +
    '  </parXgraph>' + #10 + '  <paragraph>' + #10 + '    <text>two</text>' + #10 +
    '  </paragraph>' + #10 + Ft, Lost);
  try
    AssertEquals(2, D.ParagraphCount);
    AssertU('', 'one', D.Paragraphs[0].PlainText);
    AssertU('', 'two', D.Paragraphs[1].PlainText);
    AssertTrue(Lost > 0);
  finally
    D.Free;
  end;
end;

procedure TSalvageTests.LostStartTagStartsOne;
var
  D: TDocument;
  Lost: Integer;
begin
  D := Salvaged(Hd + '  <paragraph>' + #10 + '    <text>one</text>' + #10 +
    '  </paragraph>' + #10 + '  <pa#agraph>' + #10 + '    <text>two</text>' + #10 +
    '  </paragraph>' + #10 + Ft, Lost);
  try
    AssertEquals(2, D.ParagraphCount);
    AssertU('', 'two', D.Paragraphs[1].PlainText);
  finally
    D.Free;
  end;
end;

procedure TSalvageTests.DamagedCodeIsDropped;
var
  D: TDocument;
  Lost: Integer;
begin
  { Well-formed but not a valid value: dropped, the rest kept. }
  D := Salvaged(Hd + '  <paragraph>' + #10 + '    <align value="cXnter"/>' + #10 +
    '    <toggle name="bold" on="true"/>' + #10 + '    <text>kept</text>' + #10 +
    '  </paragraph>' + #10 + Ft, Lost);
  try
    AssertEquals('one line lost', 1, Lost);
    AssertU('', 'kept', D.Paragraphs[0].PlainText);
    AssertEquals('the bold code kept', 2, D.Paragraphs[0].Count);
  finally
    D.Free;
  end;
end;

procedure TSalvageTests.DamagedTextKeepsWhatIsReadable;
var
  D: TDocument;
  Lost: Integer;
begin
  D := Salvaged(Hd + '  <paragraph>' + #10 + '    <text>Good start ' + #$FF#$FE#1 +
    ' & good end</text>' + #10 + '    <tezt>other</text>' + #10 + '  </paragraph>' + #10 + Ft, Lost);
  try
    AssertEquals(2, Lost);
    AssertU('', 'Good start ' + WideChar($FFFD) + ' & good endother', D.Paragraphs[0].PlainText);
  finally
    D.Free;
  end;
end;

procedure TSalvageTests.FootnoteNestingIsRebuilt;
var
  D: TDocument;
  Lost: Integer;
begin
  { The note's paragraph lost its end tag; the note and the paragraph after
    it still come out right. }
  D := Salvaged(Hd + '  <paragraph>' + #10 + '    <text>before</text>' + #10 +
    '    <footnote>' + #10 + '      <paragraph>' + #10 + '        <text>note</text>' + #10 +
    '      </par' + #1 + 'graph>' + #10 + '    </footnote>' + #10 + '    <text>after</text>' + #10 +
    '  </paragraph>' + #10 + '  <paragraph>' + #10 + '    <text>next</text>' + #10 +
    '  </paragraph>' + #10 + Ft, Lost);
  try
    AssertEquals('paragraphs', 2, D.ParagraphCount);
    AssertEquals('text, note, text', 3, D.Paragraphs[0].Count);
    AssertTrue(D.Paragraphs[0][1].Kind = ikFootnote);
    AssertU('', 'note', TFootnoteElement(D.Paragraphs[0][1]).Content.Paragraphs[0].PlainText);
    AssertU('', 'next', D.Paragraphs[1].PlainText);
  finally
    D.Free;
  end;
end;

procedure TSalvageTests.PicturesWithoutDataAreDropped;
var
  D: TDocument;
  Lost: Integer;
begin
  D := Salvaged(Hd + '  <media id="1" format="png">!!!not a picture</media>' + #10 +
    '  <paragraph>' + #10 + '    <image media="1" width="72" name=""/>' + #10 +
    '    <text>words</text>' + #10 + '  </paragraph>' + #10 + Ft, Lost);
  try
    AssertEquals('media and image lost', 2, Lost);
    AssertU('', 'words', D.Paragraphs[0].PlainText);
  finally
    D.Free;
  end;
end;

initialization
  RegisterTest(TRecoveryRecordTests);
  RegisterTest(TSafeSaveTests);
  RegisterTest(TRepairTests);
  RegisterTest(TTimedBackupTests);
  RegisterTest(TSalvageTests);
end.
