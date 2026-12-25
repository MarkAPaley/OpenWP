unit SampleFiles;

{ The sample documents that come with the program, and the copy of them that
  Help > Open sample document gives the user.

  The packages keep the samples where the user cannot easily reach or change
  them: inside the Store package (a folder File Explorer will not open),
  inside the AppImage (a read-only mount that goes away when the program
  closes) or under Program Files.  So the menu item copies them to a folder
  the user owns and opens them from there:
    normally     "OpenWP Samples" in the user's Documents folder;
    portably     "Samples" in the OpenWP-data folder, so that a portable
                 copy writes nothing outside its own folder.
  Only files the copy does not have yet are copied: a sample the user has
  changed, or deleted and replaced, is never overwritten.

  Where the samples are looked for, first found wins:
    <program folder>/samples                 Windows installs, the portable
                                             zips, the Store package
    <program folder>/../share/doc/openwp/samples
                                             the AppImage, a program in
                                             /usr/bin or ~/.local/bin
    <program folder>/../share/openwp/samples
    <program folder>/../samples              run from the source tree
    <program folder>/../../samples           (bin/ or bin/<target>/) }

{$I defines.inc}

interface

uses
  SysUtils;

const
  SamplesFolderName = 'samples';
  SampleCopyFolderName = 'OpenWP Samples';
  PortableSampleCopyFolderName = 'Samples';

{ The folders to look for the samples in, best first, for a program in
  AProgramFolder.  Full paths, without a trailing separator. }
function SampleSourceCandidates(const AProgramFolder: string): TStringArray;

{ The first of SampleSourceCandidates(ProgramFolder) that exists, with a
  trailing separator; '' when there is none. }
function FindSampleSource: string;

{ The folder the samples are copied to: ADataFolder/Samples when
  APortable, else ADocuments/OpenWP Samples.  With a trailing separator. }
function SampleCopyFolderFor(const ADocuments, ADataFolder: string;
  APortable: Boolean): string;

{ SampleCopyFolderFor with this computer's Documents folder and the
  program's data folder. }
function SampleCopyFolder: string;

{ The user's Documents folder, without a trailing separator: on Windows the
  shell's; elsewhere XDG_DOCUMENTS_DIR from ~/.config/user-dirs.dirs, or
  ~/Documents.  The home folder when that does not exist. }
function DocumentsFolder: string;

{ Copies every file in ASource that ADest does not have into ADest, making
  ADest when needed.  Folders and hidden files in ASource are passed over.
  Nothing in ADest is ever overwritten.  ACopied is the number of files
  copied.  False when ADest could not be made or a file could not be
  copied (the others are still copied); never raises. }
function CopyMissingSamples(const ASource, ADest: string; out ACopied: Integer): Boolean;

implementation

{ faHidden is not portable, but harmless where it means nothing. }
{$WARN SYMBOL_PLATFORM OFF}

uses
  Classes, Settings, PathUtils,
  {$IFDEF MSWINDOWS}Windows, ShlObj{$ELSE}DesktopEntry, OwnedObjects{$ENDIF};

{ Copies ASource to ADest through a temporary file, so that a copy cut short
  does not leave a file that would count as already there next time. }
function CopyOneFile(const ASource, ADest: string): Boolean;
var
  Src, Dst: TFileStream;
  Temp: string;
begin
  Result := False;
  Temp := ADest + '.part';
  try
    Src := TFileStream.Create(ASource, fmOpenRead or fmShareDenyWrite);
    try
      Dst := TFileStream.Create(Temp, fmCreate);
      try
        if Src.Size > 0 then
          Dst.CopyFrom(Src, Src.Size);
      finally
        Dst.Free;
      end;
    finally
      Src.Free;
    end;
    Result := RenameFile(Temp, ADest);
  except
    Result := False;
  end;
  if not Result then
    SysUtils.DeleteFile(Temp);
end;

function CopyMissingSamples(const ASource, ADest: string; out ACopied: Integer): Boolean;
var
  SR: TSearchRec;
  Src, Dst: string;
begin
  ACopied := 0;
  Src := IncludeTrailingPathDelimiter(ASource);
  Dst := IncludeTrailingPathDelimiter(ADest);
  if not ForceDirectories(ExcludeTrailingPathDelimiter(Dst)) then
    Exit(False);
  Result := True;
  if FindFirst(Src + '*', faAnyFile, SR) = 0 then
  try
    repeat
      if (SR.Attr and faDirectory) <> 0 then
        Continue;
      if (SR.Name = '') or (SR.Name[1] = '.') or ((SR.Attr and faHidden) <> 0) then
        Continue;
      if FileExists(Dst + SR.Name) then
        Continue;
      if CopyOneFile(Src + SR.Name, Dst + SR.Name) then
        Inc(ACopied)
      else
        Result := False;
    until FindNext(SR) <> 0;
  finally
    SysUtils.FindClose(SR);
  end;
end;

function FindSampleSource: string;
var
  D: string;
begin
  for D in SampleSourceCandidates(ProgramFolder) do
    if DirectoryExists(D) then
      Exit(IncludeTrailingPathDelimiter(D));
  Result := '';
end;

function HomeFolder: string;
begin
  Result := ExcludeTrailingPathDelimiter(GetUserDir);
end;

{$IFDEF MSWINDOWS}
function DocumentsFolder: string;
var
  Buf: array[0..MAX_PATH] of WideChar;
begin
  Result := '';
  Buf[0] := #0;
  if SHGetSpecialFolderPathW(0, @Buf[0], CSIDL_PERSONAL, True) then
    Result := UTF8Encode(UnicodeString(PWideChar(@Buf[0])));
  if (Result = '') or not DirectoryExists(Result) then
    Result := HomeFolder;
end;
{$ELSE}
function DocumentsFolder: string;
var
  Config, UserDirs: string;
  L: TStringList;
  LOwner: specialize TOwned<TStringList>;
begin
  Config := GetEnvironmentVariable('XDG_CONFIG_HOME');
  if Config = '' then
    Config := CombinePath(HomeFolder, '.config');
  UserDirs := '';
  if FileExists(CombinePath(Config, 'user-dirs.dirs')) then
  begin
    L := LOwner.Own(TStringList.Create);
    try
      L.LoadFromFile(CombinePath(Config, 'user-dirs.dirs'));
      UserDirs := L.Text;
    except
      UserDirs := '';
    end;
  end;
  Result := XdgDocumentsFolder(UserDirs, HomeFolder);
  if not DirectoryExists(Result) then
    Result := HomeFolder;
end;
{$ENDIF}

function SampleCopyFolder: string;
begin
  if IsPortable then
    Result := SampleCopyFolderFor('', AppDataFolder, True)
  else
    Result := SampleCopyFolderFor(DocumentsFolder, '', False);
end;

function SampleCopyFolderFor(const ADocuments, ADataFolder: string;
  APortable: Boolean): string;
begin
  if APortable then
    Result := CombinePath(ADataFolder, PortableSampleCopyFolderName)
  else
    Result := CombinePath(ADocuments, SampleCopyFolderName);
  Result := IncludeTrailingPathDelimiter(Result);
end;

function SampleSourceCandidates(const AProgramFolder: string): TStringArray;
var
  P: string;
begin
  P := ExcludeTrailingPathDelimiter(AProgramFolder);
  Result := [
    CombinePath(P, SamplesFolderName),
    ExpandFileName(CombinePath([P, '..', 'share', 'doc', 'openwp', SamplesFolderName])),
    ExpandFileName(CombinePath([P, '..', 'share', 'openwp', SamplesFolderName])),
    ExpandFileName(CombinePath([P, '..', SamplesFolderName])),
    ExpandFileName(CombinePath([P, '..', '..', SamplesFolderName]))];
end;

end.
