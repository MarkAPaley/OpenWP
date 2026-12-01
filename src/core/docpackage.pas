unit DocPackage;

{ The native document package: a ZIP archive (provisional extension .owp).

    document.xml   paragraphs and inline codes
    styles.xml     document defaults
    metadata.xml   title, the legal filing setting and generator
    manifest.xml   format version and an MD5 checksum per part

  The manifest checksums detect truncation and accidental corruption.  They
  are an integrity check, not a security feature.

  Guarding against damage (see docs/DESIGN-NOTES.md, "Damage and recovery"):
    * Every part is stored uncompressed, so the text is in the file as it is
      and a few bad bytes spoil only the lines they fall on.
    * recovery.dat, the last part, is a recovery record (RecoveryRecord) for
      every byte before it: damage spread over up to about a tenth of the
      file is rebuilt when the file is opened.  It is not in the manifest,
      and an older OpenWP, which does not know it, ignores it.
    * Saving builds the package in memory and reads it back as a document
      first; then writes it to a temporary file next to the target, flushes
      it to the disk and reads it back to compare; only then is the old file
      replaced (kept as previous versions when asked).  A failure at any step
      leaves the existing document untouched.
    * Opening a file that does not read normally repairs it from the
      recovery record, or, failing that and when asked, salvages what can be
      read (Salvage). }

{$I defines.inc}

interface

uses
  SysUtils, Classes, DocumentModel;

const
  PackageExtension = '.owp';
  PartRecovery = 'recovery.dat';
  PartDocument = 'document.xml';
  PartStyles = 'styles.xml';
  PartMetadata = 'metadata.xml';
  PartManifest = 'manifest.xml';

type
  EPackageError = class(Exception);

  { The named byte streams of a package, in memory. }
  TPackageParts = class
  private
    FParts: TStringList;
    function GetCount: Integer;
    function GetName(AIndex: Integer): string;
  public
    constructor Create;
    destructor Destroy; override;
    { Replaces any existing part with that name; copies AData. }
    procedure SetPart(const AName: string; AData: TStream);
    function Has(const AName: string): Boolean;
    { A fresh stream positioned at 0; the caller frees it. }
    function OpenPart(const AName: string): TMemoryStream;
    property Count: Integer read GetCount;
    property Names[AIndex: Integer]: string read GetName;
  end;

  TLoadOutcome = (
    loNormal,       { the file read as it is }
    loRepaired,     { it was damaged and has been rebuilt exactly }
    loSalvaged      { it was damaged beyond repair; what could be read is kept }
  );

  TLoadReport = record
    Outcome: TLoadOutcome;
    Detail: string;     { what was wrong and what was done, for the user }
  end;

{ Saves Doc as a package (see above).  AVersions previous versions of the
  file are kept, as AFileName.bk1 (the newest) .. .bkN. }
procedure SaveDocumentToFile(Doc: TDocument; const AFileName: string;
  AVersions: Integer = 0);

{ Opens a package, repairing it from its recovery record if it is damaged.
  Raises EPackageError when that is not possible. }
procedure LoadDocumentFromFile(Doc: TDocument; const AFileName: string);

{ The same, and when ASalvage and repair is impossible, salvages what can be
  read instead of failing; AReport says which happened. }
procedure LoadDocumentFromFileEx(Doc: TDocument; const AFileName: string;
  ASalvage: Boolean; out AReport: TLoadReport);

{ The name of the Nth previous version of AFileName (N >= 1). }
function PreviousVersionName(const AFileName: string; N: Integer): string;

{ True when AFileName is named as a previous version (ends in .bk1, .bk2 ...). }
function IsPreviousVersionName(const AFileName: string): Boolean;

{ Writes AData to AFileName safely: to a temporary file next to it, flushed to
  the disk and read back to compare, then put in its place; AVersions
  previous versions are kept.  A failure leaves the old file as it was. }
procedure WriteFileSafely(const AFileName: string; const AData: TBytes;
  AVersions: Integer = 0);

{ Where a copy of AFileName goes in AFolder (same file name), or '' when
  there is no folder or it is AFileName's own folder. }
function CopyTargetFor(const AFileName, AFolder: string): string;

{ Saves Doc's copy in AFolder after it was saved as AFileName (keeping
  AVersions previous versions there too).  The folder must exist: it is not
  made, since a missing folder is usually a drive that is not connected.
  Raises EPackageError when the copy cannot be made. }
procedure SaveDocumentCopy(Doc: TDocument; const AFileName, AFolder: string;
  AVersions: Integer = 0);

{ The package bytes of Parts as OpenWP writes them: stored, with a recovery
  record. }
function PackageBytes(Parts: TPackageParts): TBytes;

{ Reads the parts of a ZIP held in AData from its local headers, without the
  central directory.  With ALenient, damaged entries are skipped or (when
  compressed) kept as far as they can be decompressed, and no error is
  raised. }
procedure ReadLocalEntries(const AData: TBytes; ALength: Int64; Parts: TPackageParts;
  ALenient: Boolean);

{ Lower-level steps, exposed for tests and tools. }
procedure BuildPackageParts(Doc: TDocument; Parts: TPackageParts);
procedure ReadPackageFile(const AFileName: string; Parts: TPackageParts);
{ AStoredPart, when given, is written first and without compression (the
  OpenDocument "mimetype" file). }
procedure WritePackageFile(const AFileName: string; Parts: TPackageParts;
  const AStoredPart: string = '');
procedure LoadDocumentFromParts(Doc: TDocument; Parts: TPackageParts);

implementation

uses
  md5, zipper, zstream, DOM, XMLRead, XMLWrite, Serialization, RecoveryRecord, Salvage
  {$IFDEF UNIX}, BaseUnix, Unix{$ENDIF}{$IFDEF WINDOWS}, Windows{$ENDIF};

{ ---- TPackageParts ---- }

constructor TPackageParts.Create;
begin
  inherited Create;
  FParts := TStringList.Create;
  FParts.OwnsObjects := True;
  FParts.CaseSensitive := True;
end;

destructor TPackageParts.Destroy;
begin
  FParts.Free;
  inherited Destroy;
end;

function TPackageParts.GetCount: Integer;
begin
  Result := FParts.Count;
end;

function TPackageParts.GetName(AIndex: Integer): string;
begin
  Result := FParts[AIndex];
end;

procedure TPackageParts.SetPart(const AName: string; AData: TStream);
var
  M: TMemoryStream;
  Idx: Integer;
begin
  M := TMemoryStream.Create;
  try
    AData.Position := 0;
    if AData.Size > 0 then
      M.CopyFrom(AData, AData.Size);
    M.Position := 0;
  except
    M.Free;
    raise;
  end;
  Idx := FParts.IndexOf(AName);
  if Idx >= 0 then
    FParts.Delete(Idx);   { OwnsObjects frees the old stream }
  FParts.AddObject(AName, M);
end;

function TPackageParts.Has(const AName: string): Boolean;
begin
  Result := FParts.IndexOf(AName) >= 0;
end;

function TPackageParts.OpenPart(const AName: string): TMemoryStream;
var
  Idx: Integer;
  Src: TMemoryStream;
begin
  Idx := FParts.IndexOf(AName);
  if Idx < 0 then
    raise EPackageError.CreateFmt('The package has no part "%s"', [AName]);
  Src := TMemoryStream(FParts.Objects[Idx]);
  Result := TMemoryStream.Create;
  try
    if Src.Size > 0 then
      Result.WriteBuffer(Src.Memory^, Src.Size);
    Result.Position := 0;
  except
    Result.Free;
    raise;
  end;
end;

{ ---- checksums and manifest ---- }

function PartChecksum(AData: TMemoryStream): string;
begin
  if AData.Size = 0 then
    Result := MD5Print(MD5String(''))
  else
    Result := MD5Print(MD5Buffer(AData.Memory^, AData.Size));
end;

procedure WriteManifest(Parts: TPackageParts; AStream: TStream);
var
  XDoc: TXMLDocument;
  Root, E: TDOMElement;
  I: Integer;
  S: TMemoryStream;
begin
  XDoc := TXMLDocument.Create;
  try
    Root := XDoc.CreateElement('manifest');
    Root.SetAttribute('format', UnicodeString(IntToStr(CurrentFormatVersion)));
    Root.SetAttribute('generator', GeneratorName);
    XDoc.AppendChild(Root);
    for I := 0 to Parts.Count - 1 do
    begin
      if Parts.Names[I] = PartManifest then
        Continue;
      S := Parts.OpenPart(Parts.Names[I]);
      try
        E := XDoc.CreateElement('part');
        E.SetAttribute('name', UnicodeString(Parts.Names[I]));
        E.SetAttribute('md5', UnicodeString(PartChecksum(S)));
        Root.AppendChild(E);
      finally
        S.Free;
      end;
    end;
    WriteXMLFile(XDoc, AStream);
  finally
    XDoc.Free;
  end;
end;

{ Verifies every part listed in the manifest. }
procedure VerifyManifest(Parts: TPackageParts);
var
  M: TMemoryStream;
  XDoc: TXMLDocument;
  Node: TDOMNode;
  PartName, Expected: string;
  S: TMemoryStream;
  Ver: Integer;
begin
  if not Parts.Has(PartManifest) then
    raise EPackageError.Create('The package has no manifest.xml');
  M := Parts.OpenPart(PartManifest);
  try
    try
      ReadXMLFile(XDoc, M);
    except
      on E: EXMLReadError do
        raise EPackageError.Create('manifest.xml is not valid XML: ' + E.Message);
    end;
  finally
    M.Free;
  end;
  try
    if (XDoc.DocumentElement = nil) or (XDoc.DocumentElement.NodeName <> 'manifest') then
      raise EPackageError.Create('manifest.xml has the wrong root element');
    if not TryStrToInt(AnsiString(XDoc.DocumentElement.GetAttribute('format')), Ver) then
      raise EPackageError.Create('manifest.xml has no valid format version');
    if Ver > CurrentFormatVersion then
      raise EPackageError.CreateFmt('The package uses format version %d; this ' +
        'program reads up to %d', [Ver, CurrentFormatVersion]);
    Node := XDoc.DocumentElement.FirstChild;
    while Node <> nil do
    begin
      if (Node.NodeType = ELEMENT_NODE) and (Node.NodeName = 'part') then
      begin
        PartName := string(TDOMElement(Node).GetAttribute('name'));
        Expected := string(TDOMElement(Node).GetAttribute('md5'));
        if not Parts.Has(PartName) then
          raise EPackageError.CreateFmt('The package is missing "%s"', [PartName]);
        S := Parts.OpenPart(PartName);
        try
          if not SameText(PartChecksum(S), Expected) then
            raise EPackageError.CreateFmt(
              '"%s" is damaged: its checksum does not match the manifest', [PartName]);
        finally
          S.Free;
        end;
      end;
      Node := Node.NextSibling;
    end;
  finally
    XDoc.Free;
  end;
end;

{ ---- building and loading ---- }

procedure BuildPackageParts(Doc: TDocument; Parts: TPackageParts);
var
  S: TMemoryStream;
begin
  S := TMemoryStream.Create;
  try
    SaveDocumentXml(Doc, S);
    Parts.SetPart(PartDocument, S);
    S.Clear;
    SaveStylesXml(Doc, S);
    Parts.SetPart(PartStyles, S);
    S.Clear;
    SaveMetadataXml(Doc, S);
    Parts.SetPart(PartMetadata, S);
    S.Clear;
    WriteManifest(Parts, S);
    Parts.SetPart(PartManifest, S);
  finally
    S.Free;
  end;
end;

procedure LoadDocumentFromParts(Doc: TDocument; Parts: TPackageParts);
var
  S: TMemoryStream;
  Names: array[0..2] of string;
  I: Integer;
begin
  VerifyManifest(Parts);
  Names[0] := PartDocument;
  Names[1] := PartStyles;
  Names[2] := PartMetadata;
  for I := 0 to 2 do
    if not Parts.Has(Names[I]) then
      raise EPackageError.CreateFmt('The package is missing "%s"', [Names[I]]);

  try
    S := Parts.OpenPart(PartStyles);
    try
      LoadStylesXml(Doc, S);
    finally
      S.Free;
    end;
    S := Parts.OpenPart(PartMetadata);
    try
      LoadMetadataXml(Doc, S);
    finally
      S.Free;
    end;
    S := Parts.OpenPart(PartDocument);
    try
      LoadDocumentXml(Doc, S);
    finally
      S.Free;
    end;
  except
    on E: EDocumentFormatError do
      raise EPackageError.Create(E.Message);
  end;
end;

{ ---- ZIP access ---- }

type
  TPartCollector = class
  private
    FParts: TPackageParts;
  public
    constructor Create(AParts: TPackageParts);
    procedure CreateStream(Sender: TObject; var AStream: TStream;
      AItem: TFullZipFileEntry);
    procedure DoneStream(Sender: TObject; var AStream: TStream;
      AItem: TFullZipFileEntry);
  end;

constructor TPartCollector.Create(AParts: TPackageParts);
begin
  inherited Create;
  FParts := AParts;
end;

procedure TPartCollector.CreateStream(Sender: TObject; var AStream: TStream;
  AItem: TFullZipFileEntry);
begin
  AStream := TMemoryStream.Create;
end;

procedure TPartCollector.DoneStream(Sender: TObject; var AStream: TStream;
  AItem: TFullZipFileEntry);
begin
  try
    FParts.SetPart(AItem.ArchiveFileName, AStream);
  finally
    AStream.Free;
    AStream := nil;
  end;
end;

procedure ReadPackageFile(const AFileName: string; Parts: TPackageParts);
var
  UZ: TUnZipper;
  Collector: TPartCollector;
begin
  if not FileExists(AFileName) then
    raise EPackageError.CreateFmt('File not found: %s', [AFileName]);
  UZ := TUnZipper.Create;
  Collector := TPartCollector.Create(Parts);
  try
    UZ.FileName := AFileName;
    UZ.OnCreateStream := @Collector.CreateStream;
    UZ.OnDoneStream := @Collector.DoneStream;
    try
      UZ.UnZipAllFiles;
    except
      on E: EZipError do
        raise EPackageError.Create('Not a valid package: ' + E.Message);
    end;
  finally
    Collector.Free;
    UZ.Free;
  end;
end;

{ ---- writing files safely ---- }

function PreviousVersionName(const AFileName: string; N: Integer): string;
begin
  Result := AFileName + '.bk' + IntToStr(N);
end;

function IsPreviousVersionName(const AFileName: string): Boolean;
var
  E: string;
begin
  E := LowerCase(ExtractFileExt(AFileName));
  Result := (Length(E) >= 4) and (Copy(E, 1, 3) = '.bk') and
    (StrToIntDef(Copy(E, 4, MaxInt), 0) > 0);
end;

{ Moves ASource to ATarget, replacing it, in one step where the system
  allows. }
function ReplaceFile(const ASource, ATarget: string): Boolean;
begin
  {$IFDEF WINDOWS}
  Result := MoveFileExW(PWideChar(UnicodeString(ASource)), PWideChar(UnicodeString(ATarget)),
    MOVEFILE_REPLACE_EXISTING or MOVEFILE_WRITE_THROUGH);
  {$ELSE}
  Result := RenameFile(ASource, ATarget);   { rename(2) replaces atomically }
  {$ENDIF}
end;

{ Makes a rename in AFolder survive a power cut (Unix: the folder itself is
  flushed). }
procedure FlushFolder(const AFolder: string);
{$IFDEF UNIX}
var
  H: cint;
{$ENDIF}
begin
  {$IFDEF UNIX}
  H := FpOpen(PChar(AFolder), O_RDONLY, 0);
  if H >= 0 then
  begin
    FpFsync(H);
    FpClose(H);
  end;
  {$ENDIF}
end;

procedure WriteFileSafely(const AFileName: string; const AData: TBytes;
  AVersions: Integer);
var
  TempName, Folder: string;
  F: TFileStream;
  Back: TBytes;
  N: Integer;
begin
  TempName := AFileName + '.tmp';
  Folder := ExtractFileDir(ExpandFileName(AFileName));
  try
    F := TFileStream.Create(TempName, fmCreate);
    try
      if Length(AData) > 0 then
        F.WriteBuffer(AData[0], Length(AData));
      if not FileFlush(F.Handle) then
        raise EPackageError.CreateFmt('Cannot write %s to the disk', [TempName]);
    finally
      F.Free;
    end;
    { Read back what the system now has for the file. }
    F := TFileStream.Create(TempName, fmOpenRead or fmShareDenyWrite);
    try
      Back := nil;
      SetLength(Back, F.Size);
      if F.Size > 0 then
        F.ReadBuffer(Back[0], F.Size);
    finally
      F.Free;
    end;
    if (Length(Back) <> Length(AData)) or
      ((Length(AData) > 0) and not CompareMem(@Back[0], @AData[0], Length(AData))) then
      raise EPackageError.CreateFmt('%s did not read back as it was written; ' +
        'the disk may be full or failing', [TempName]);
    { Previous versions: .bk1 is the newest. }
    if (AVersions > 0) and FileExists(AFileName) then
    begin
      for N := AVersions - 1 downto 1 do
        if FileExists(PreviousVersionName(AFileName, N)) then
          ReplaceFile(PreviousVersionName(AFileName, N), PreviousVersionName(AFileName, N + 1));
      if not ReplaceFile(AFileName, PreviousVersionName(AFileName, 1)) then
        raise EPackageError.CreateFmt('Cannot keep the previous version of %s', [AFileName]);
    end;
    if not ReplaceFile(TempName, AFileName) then
    begin
      {$IFNDEF WINDOWS}
      raise EPackageError.CreateFmt('Cannot write %s', [AFileName]);
      {$ELSE}
      if FileExists(AFileName) and not SysUtils.DeleteFile(AFileName) then
        raise EPackageError.CreateFmt('Cannot replace %s', [AFileName]);
      if not RenameFile(TempName, AFileName) then
        raise EPackageError.CreateFmt('Cannot write %s', [AFileName]);
      {$ENDIF}
    end;
    FlushFolder(Folder);
  except
    if FileExists(TempName) then
      SysUtils.DeleteFile(TempName);
    raise;
  end;
end;

{ ---- the package as OpenWP writes it: stored entries, a recovery record ---- }

procedure PutU16(S: TStream; V: Integer);
begin
  S.WriteWord(NtoLE(Word(V and $FFFF)));
end;

procedure PutU32(S: TStream; V: Cardinal);
begin
  S.WriteDWord(NtoLE(V));
end;

function PackageBytes(Parts: TPackageParts): TBytes;
type
  TEntry = record
    Name: string;
    Crc, Size: Cardinal;
    Offset: Cardinal;
  end;
var
  Out: TMemoryStream;
  Entries: array of TEntry;
  DosTime, DosDate: Integer;
  Y, Mo, D, H, Mi, Se, Ms: Word;
  CdStart, CdSize: Int64;
  I: Integer;
  Record_: TBytes;

  procedure AddEntry(const AName: string; AData: Pointer; ASize: Int64);
  var
    E: TEntry;
  begin
    E.Name := AName;
    E.Size := Cardinal(ASize);
    if ASize > 0 then
      E.Crc := Crc32Of(AData^, ASize)
    else
      E.Crc := 0;
    E.Offset := Cardinal(Out.Position);
    PutU32(Out, $04034B50);
    PutU16(Out, 10);            { version needed: stored }
    PutU16(Out, 0);             { flags }
    PutU16(Out, 0);             { stored }
    PutU16(Out, DosTime);
    PutU16(Out, DosDate);
    PutU32(Out, E.Crc);
    PutU32(Out, E.Size);
    PutU32(Out, E.Size);
    PutU16(Out, Length(AName));
    PutU16(Out, 0);
    Out.WriteBuffer(AName[1], Length(AName));
    if ASize > 0 then
      Out.WriteBuffer(AData^, ASize);
    SetLength(Entries, Length(Entries) + 1);
    Entries[High(Entries)] := E;
  end;

var
  M: TMemoryStream;
begin
  DecodeDate(Now, Y, Mo, D);
  DecodeTime(Now, H, Mi, Se, Ms);
  if Y < 1980 then Y := 1980;
  DosDate := ((Integer(Y) - 1980) shl 9) or (Integer(Mo) shl 5) or Integer(D);
  DosTime := (H shl 11) or (Mi shl 5) or (Se div 2);
  Entries := nil;
  Out := TMemoryStream.Create;
  try
    for I := 0 to Parts.Count - 1 do
      if Parts.Names[I] <> PartRecovery then
      begin
        M := Parts.OpenPart(Parts.Names[I]);
        try
          AddEntry(Parts.Names[I], M.Memory, M.Size);
        finally
          M.Free;
        end;
      end;
    { Everything so far is protected by the record that follows. }
    Record_ := BuildRecoveryRecord(Out.Memory^, Out.Size);
    AddEntry(PartRecovery, @Record_[0], Length(Record_));
    CdStart := Out.Position;
    for I := 0 to High(Entries) do
    begin
      PutU32(Out, $02014B50);
      PutU16(Out, $0314);         { made by: Unix, 2.0 }
      PutU16(Out, 10);
      PutU16(Out, 0);
      PutU16(Out, 0);
      PutU16(Out, DosTime);
      PutU16(Out, DosDate);
      PutU32(Out, Entries[I].Crc);
      PutU32(Out, Entries[I].Size);
      PutU32(Out, Entries[I].Size);
      PutU16(Out, Length(Entries[I].Name));
      PutU16(Out, 0);             { extra }
      PutU16(Out, 0);             { comment }
      PutU16(Out, 0);             { disk }
      PutU16(Out, 0);             { internal attributes }
      PutU32(Out, Cardinal($81A4) shl 16);   { -rw-r--r-- }
      PutU32(Out, Entries[I].Offset);
      Out.WriteBuffer(Entries[I].Name[1], Length(Entries[I].Name));
    end;
    CdSize := Out.Position - CdStart;
    PutU32(Out, $06054B50);
    PutU16(Out, 0);
    PutU16(Out, 0);
    PutU16(Out, Length(Entries));
    PutU16(Out, Length(Entries));
    PutU32(Out, Cardinal(CdSize));
    PutU32(Out, Cardinal(CdStart));
    PutU16(Out, 0);
    Result := nil;
    SetLength(Result, Out.Size);
    if Out.Size > 0 then
      Move(Out.Memory^, Result[0], Out.Size);
  finally
    Out.Free;
  end;
end;

{ ---- reading entries from local headers ---- }

function GetU16At(const B: TBytes; AAt: Int64): Integer;
begin
  Result := B[AAt] or (B[AAt + 1] shl 8);
end;

function GetU32At(const B: TBytes; AAt: Int64): Cardinal;
begin
  Result := Cardinal(B[AAt]) or (Cardinal(B[AAt + 1]) shl 8) or
    (Cardinal(B[AAt + 2]) shl 16) or (Cardinal(B[AAt + 3]) shl 24);
end;

{ Raw deflate data, decompressed as far as it goes. }
function InflateAsFarAsPossible(const AData: TBytes; AAt, ASize: Int64; out AComplete: Boolean): TMemoryStream;
type
  TInflateBuf = array[0..511] of Byte;
var
  Src: TMemoryStream;
  Z: TDecompressionStream;
  Buf: TInflateBuf;
  N: Integer;
begin
  AComplete := False;
  Result := TMemoryStream.Create;
  Src := TMemoryStream.Create;
  try
    if ASize > 0 then
      Src.WriteBuffer(AData[AAt], ASize);
    Src.Position := 0;
    Z := TDecompressionStream.Create(Src, True);
    try
      try
        Buf := Default(TInflateBuf);
        repeat
          N := Z.Read(Buf, SizeOf(Buf));
          if N > 0 then
            Result.WriteBuffer(Buf, N);
        until N = 0;
        AComplete := True;
      except
        AComplete := False;
      end;
    finally
      Z.Free;
    end;
  finally
    Src.Free;
  end;
  Result.Position := 0;
end;

procedure ReadLocalEntries(const AData: TBytes; ALength: Int64; Parts: TPackageParts;
  ALenient: Boolean);
var
  At, DataAt, CSize, USize: Int64;
  Flags, Method, NLen, XLen: Integer;
  Crc: Cardinal;
  Name: string;
  M: TMemoryStream;
  Complete, Ok: Boolean;

  procedure Fail(const AMsg: string);
  begin
    if not ALenient then
      raise EPackageError.Create(AMsg);
  end;

  { Lenient: the next local header after AFrom, or -1. }
  function NextHeader(AFrom: Int64): Int64;
  begin
    Result := AFrom;
    while Result + 30 <= ALength do
    begin
      if (AData[Result] = $50) and (AData[Result + 1] = $4B) and (AData[Result + 2] = 3) and
        (AData[Result + 3] = 4) then
        Exit;
      Inc(Result);
    end;
    Result := -1;
  end;

begin
  if ALength > Length(AData) then
    ALength := Length(AData);
  At := 0;
  while (At >= 0) and (At + 30 <= ALength) do
  begin
    if GetU32At(AData, At) <> $04034B50 then
    begin
      { The central directory (or damage). }
      if not ALenient then
        Break;
      At := NextHeader(At + 1);
      Continue;
    end;
    Flags := GetU16At(AData, At + 6);
    Method := GetU16At(AData, At + 8);
    Crc := GetU32At(AData, At + 14);
    CSize := GetU32At(AData, At + 18);
    USize := GetU32At(AData, At + 22);
    NLen := GetU16At(AData, At + 26);
    XLen := GetU16At(AData, At + 28);
    DataAt := At + 30 + NLen + XLen;
    Ok := ((Flags and 8) = 0) and (DataAt + CSize <= ALength) and (NLen > 0) and
      ((Method = 0) or (Method = 8));
    if not Ok then
    begin
      Fail('A part of the package cannot be read');
      if (DataAt <= ALength) and (NLen > 0) and (Method = 8) and ALenient then
      begin
        { A compressed part cut short: keep what decompresses. }
        Name := '';
        SetLength(Name, NLen);
        Move(AData[At + 30], Name[1], NLen);
        M := InflateAsFarAsPossible(AData, DataAt, ALength - DataAt, Complete);
        try
          if (M.Size > 0) and not Parts.Has(Name) then
            Parts.SetPart(Name, M);
        finally
          M.Free;
        end;
      end;
      At := NextHeader(At + 4);
      Continue;
    end;
    SetLength(Name, NLen);
    Move(AData[At + 30], Name[1], NLen);
    if Method = 0 then
    begin
      M := TMemoryStream.Create;
      if CSize > 0 then
        M.WriteBuffer(AData[DataAt], CSize);
      Complete := True;
    end
    else
      M := InflateAsFarAsPossible(AData, DataAt, CSize, Complete);
    try
      if Complete and (M.Size = USize) and
        (((M.Size = 0) and (Crc = 0)) or ((M.Size > 0) and (Crc32Of(M.Memory^, M.Size) = Crc))) then
        Parts.SetPart(Name, M)
      else
      begin
        Fail(Format('"%s" is damaged', [Name]));
        { Lenient: a damaged part is still worth having for salvage, unless a
          good copy was found already. }
        if (M.Size > 0) and not Parts.Has(Name) then
          Parts.SetPart(Name, M);
      end;
    finally
      M.Free;
    end;
    At := DataAt + CSize;
  end;
end;

{ ---- ZIP files written by the library (OpenDocument and Word export) ---- }

procedure WritePackageFile(const AFileName: string; Parts: TPackageParts;
  const AStoredPart: string);
var
  Z: TZipper;
  Streams: array of TMemoryStream;
  I: Integer;
  Entry: TZipFileEntry;
  Out: TMemoryStream;
  Bytes: TBytes;
begin
  Streams := nil;
  SetLength(Streams, Parts.Count);
  for I := 0 to High(Streams) do
    Streams[I] := nil;
  Out := TMemoryStream.Create;
  Z := TZipper.Create;
  try
    for I := 0 to Parts.Count - 1 do
    begin
      Streams[I] := Parts.OpenPart(Parts.Names[I]);
      Entry := Z.Entries.AddFileEntry(Streams[I], Parts.Names[I]);
      if (AStoredPart <> '') and (Parts.Names[I] = AStoredPart) then
        Entry.CompressionLevel := clnone;
    end;
    Z.SaveToStream(Out);
    Bytes := nil;
    SetLength(Bytes, Out.Size);
    if Out.Size > 0 then
      Move(Out.Memory^, Bytes[0], Out.Size);
  finally
    Z.Free;
    Out.Free;
    for I := 0 to High(Streams) do
      Streams[I].Free;
  end;
  WriteFileSafely(AFileName, Bytes);
end;

{ ---- saving and opening documents ---- }

{ All the text of D, to compare a document with what it reads back as. }
function DocumentFingerprint(D: TDocument): UnicodeString;
var
  I: Integer;
begin
  Result := UnicodeString(IntToStr(D.ParagraphCount)) + #10;
  for I := 0 to D.ParagraphCount - 1 do
    Result := Result + D.Paragraphs[I].PlainText + #10;
end;

procedure SaveDocumentToFile(Doc: TDocument; const AFileName: string;
  AVersions: Integer);
var
  Parts, Back: TPackageParts;
  Bytes: TBytes;
  Check: TDocument;
begin
  Parts := TPackageParts.Create;
  try
    BuildPackageParts(Doc, Parts);
    Bytes := PackageBytes(Parts);
  finally
    Parts.Free;
  end;
  { The package must read back as the same document before it may replace
    anything: a fault in writing it shows here, not the next time it is
    opened. }
  Back := TPackageParts.Create;
  Check := TDocument.Create;
  try
    try
      ReadLocalEntries(Bytes, Length(Bytes), Back, False);
      LoadDocumentFromParts(Check, Back);
    except
      on E: Exception do
        raise EPackageError.Create('The document did not read back correctly, so it ' +
          'was not saved (' + E.Message + ')');
    end;
    if DocumentFingerprint(Check) <> DocumentFingerprint(Doc) then
      raise EPackageError.Create('The document did not read back with the same text, ' +
        'so it was not saved');
  finally
    Check.Free;
    Back.Free;
  end;
  WriteFileSafely(AFileName, Bytes, AVersions);
end;

function CopyTargetFor(const AFileName, AFolder: string): string;
var
  Own: string;
begin
  Result := '';
  if Trim(AFolder) = '' then
    Exit;
  Own := IncludeTrailingPathDelimiter(ExtractFileDir(ExpandFileName(AFileName)));
  if SameFileName(Own, IncludeTrailingPathDelimiter(ExpandFileName(AFolder))) then
    Exit;
  Result := IncludeTrailingPathDelimiter(ExpandFileName(AFolder)) + ExtractFileName(AFileName);
end;

procedure SaveDocumentCopy(Doc: TDocument; const AFileName, AFolder: string;
  AVersions: Integer);
var
  Target: string;
begin
  Target := CopyTargetFor(AFileName, AFolder);
  if Target = '' then
    Exit;
  if not DirectoryExists(AFolder) then
    raise EPackageError.CreateFmt('The folder %s is not available (is the drive connected?)',
      [AFolder]);
  SaveDocumentToFile(Doc, Target, AVersions);
end;

function ReadFileBytes(const AFileName: string): TBytes;
var
  F: TFileStream;
begin
  if not FileExists(AFileName) then
    raise EPackageError.CreateFmt('File not found: %s', [AFileName]);
  F := TFileStream.Create(AFileName, fmOpenRead or fmShareDenyWrite);
  try
    Result := nil;
    SetLength(Result, F.Size);
    if F.Size > 0 then
      F.ReadBuffer(Result[0], F.Size);
  finally
    F.Free;
  end;
end;

{ document.xml found in the raw bytes, when the package cannot say where. }
function FindDocumentXml(const AData: TBytes): RawByteString;
var
  S: RawByteString;
  A, B: Integer;
begin
  Result := '';
  S := '';
  SetLength(S, Length(AData));
  if Length(AData) > 0 then
    Move(AData[0], S[1], Length(AData));
  A := Pos('<document format=', S);
  if A = 0 then
    Exit;
  B := Pos('</document>', Copy(S, A, MaxInt));
  if B > 0 then
    Result := Copy(S, A, B + Length('</document>') - 1)
  else
    Result := Copy(S, A, MaxInt);
end;

function PartAsString(Parts: TPackageParts; const AName: string): RawByteString;
var
  M: TMemoryStream;
begin
  Result := '';
  if not Parts.Has(AName) then
    Exit;
  M := Parts.OpenPart(AName);
  try
    SetLength(Result, M.Size);
    if M.Size > 0 then
      Move(M.Memory^, Result[1], M.Size);
  finally
    M.Free;
  end;
end;

function LoadXmlString(Doc: TDocument; const AXml: RawByteString): Boolean;
var
  S: TStringStream;
begin
  S := TStringStream.Create(AXml);
  try
    try
      LoadDocumentXml(Doc, S);
      Result := True;
    except
      Result := False;
    end;
  finally
    S.Free;
  end;
end;

{ Salvages AData into Doc; False when nothing could be read. }
function SalvageInto(Doc: TDocument; const AData: TBytes; out ADetail: string): Boolean;
var
  Parts: TPackageParts;
  Raw: RawByteString;
  Lost: Integer;
  S: TMemoryStream;
  Txt: UnicodeString;
  Lines: TStringList;
  I: Integer;
  P: TParagraph;
begin
  Result := False;
  ADetail := '';
  Parts := TPackageParts.Create;
  try
    ReadLocalEntries(AData, Length(AData), Parts, True);
    Raw := PartAsString(Parts, PartDocument);
    if Pos('<document', Raw) = 0 then
      Raw := FindDocumentXml(AData);
    if Raw = '' then
      Exit;
    Doc.Reset;
    { The page settings, the title and the legal filing setting, when they
      can still be read. }
    if Parts.Has(PartStyles) then
    begin
      S := Parts.OpenPart(PartStyles);
      try
        try
          LoadStylesXml(Doc, S);
        except
          Doc.Reset;
        end;
      finally
        S.Free;
      end;
    end;
    if Parts.Has(PartMetadata) then
    begin
      S := Parts.OpenPart(PartMetadata);
      try
        try
          LoadMetadataXml(Doc, S);
        except
          { the title and the legal filing setting are lost }
        end;
      finally
        S.Free;
      end;
    end;
    if LoadXmlString(Doc, SalvageDocumentXml(Raw, True, Lost)) then
      ADetail := Format('%d damaged line(s) of the document were left out or patched.', [Lost])
    else if LoadXmlString(Doc, SalvageDocumentXml(Raw, False, Lost)) then
      ADetail := Format('%d damaged line(s) of the document were left out or patched, ' +
        'and the pictures were left out.', [Lost])
    else
    begin
      Txt := SalvageText(Raw);
      Lines := TStringList.Create;
      try
        Lines.Text := UTF8Encode(Txt);
        Doc.Reset;
        for I := 0 to Lines.Count - 1 do
        begin
          if I = 0 then
            P := Doc.Paragraphs[0]
          else
            P := Doc.AppendParagraph;
          Doc.AppendText(P, UTF8Decode(Lines[I]));
        end;
      finally
        Lines.Free;
      end;
      ADetail := 'Only the text could be recovered; the formatting was lost.';
    end;
    Result := True;
  finally
    Parts.Free;
  end;
end;

procedure LoadDocumentFromFileEx(Doc: TDocument; const AFileName: string;
  ASalvage: Boolean; out AReport: TLoadReport);
var
  Parts: TPackageParts;
  Data: TBytes;
  Info: TRecoveryInfo;
  ParityAt: Int64;
  Crcs: TBytes;
  FirstError, Why: string;
  Res: TRepairResult;
begin
  AReport.Outcome := loNormal;
  AReport.Detail := '';
  Data := ReadFileBytes(AFileName);
  { The normal way. }
  Parts := TPackageParts.Create;
  try
    try
      ReadPackageFile(AFileName, Parts);
      LoadDocumentFromParts(Doc, Parts);
      Exit;
    except
      on E: Exception do
        FirstError := E.Message;
    end;
  finally
    Parts.Free;
  end;

  { Repair from the recovery record. }
  if FindRecoveryRecord(Data, Info, ParityAt, Crcs) then
  begin
    Res := RepairData(Data, Info, ParityAt, Crcs);
    if Res <> rrTooDamaged then
    begin
      Parts := TPackageParts.Create;
      try
        try
          ReadLocalEntries(Data, Info.ProtectedLength, Parts, False);
          LoadDocumentFromParts(Doc, Parts);
          AReport.Outcome := loRepaired;
          if Info.BadBlocks > 0 then
            AReport.Detail := Format('%d damaged block(s) of %d were rebuilt from the ' +
              'recovery data.', [Info.BadBlocks, Info.DataBlocks])
          else
            AReport.Detail := 'The file''s index was damaged; it was rebuilt.';
          Exit;
        except
          on E: Exception do
            Why := E.Message;
        end;
      finally
        Parts.Free;
      end;
    end
    else
      Why := Format('%d of %d blocks are damaged, more than the recovery data can rebuild',
        [Info.BadBlocks, Info.DataBlocks]);
  end
  else
    Why := 'the file has no usable recovery data';

  if ASalvage and SalvageInto(Doc, Data, AReport.Detail) then
  begin
    AReport.Outcome := loSalvaged;
    AReport.Detail := 'It could not be repaired (' + Why + '). ' + AReport.Detail;
    Exit;
  end;
  raise EPackageError.Create(FirstError + ' (it could not be repaired: ' + Why + ')');
end;

procedure LoadDocumentFromFile(Doc: TDocument; const AFileName: string);
var
  Report: TLoadReport;
begin
  LoadDocumentFromFileEx(Doc, AFileName, False, Report);
end;

end.
