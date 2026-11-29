unit Hunspell;

{ Hunspell dictionaries for the spelling check, through the Hunspell library
  loaded only when a check is first run.  Nothing links against the library,
  so OpenWP starts and works exactly the same when it is missing; only the
  Spelling command then says what to install.

  Where things are looked for:
    library      Windows: libhunspell.dll next to OpenWP.exe.
                 Linux: libhunspell-1.7.so.0 (and older names) from the
                 system, or one next to the program.
    dictionaries a "dict" folder next to the program, a "dict" folder in the
                 settings folder, and on Linux /usr/share/hunspell and the
                 myspell folders.  A dictionary is a pair NAME.aff and
                 NAME.dic; NAME (such as en_US) is what the window lists.

  Hunspell is free software under the MPL 1.1, GPL 2 or LGPL 2.1; its
  license file ships with the Windows build (see docs/LICENSE-Hunspell.txt). }

{$I defines.inc}

interface

uses
  SysUtils, Classes, SpellCheck;

type
  ESpellError = class(Exception);

  THunspellSpeller = class(TSpeller)
  private
    FHandle: Pointer;
    FUtf8: Boolean;
    FName: string;
    function Encode(const AWord: UnicodeString; out S: RawByteString): Boolean;
    function Decode(P: PAnsiChar): UnicodeString;
  public
    { ABase is the dictionary path without extension (…/en_US).  Raises
      ESpellError when the library or the dictionary cannot be loaded. }
    constructor Create(const ABase: string);
    destructor Destroy; override;
    function IsCorrect(const AWord: UnicodeString): Boolean; override;
    function Suggest(const AWord: UnicodeString): TWordList; override;
    procedure AddWord(const AWord: UnicodeString); override;
    property Name: string read FName;
  end;

{ Loads the library once.  False with a message saying what is missing. }
function LoadHunspellLibrary(out AError: string): Boolean;

{ The folders searched for dictionaries, existing ones only. }
function DictionaryFolders: TStringArray;
{ Name=base path for every dictionary found, sorted by name; the first
  folder wins when a name is found twice. }
procedure ListDictionaries(AList: TStrings);

implementation

uses
  dynlibs, Math, Settings, SpellWords;

const
  AllMask = [exInvalidOp, exDenormalized, exZeroDivide, exOverflow, exUnderflow, exPrecision];

type
  PHunhandle = Pointer;
  PPAnsiCharArray = ^PPAnsiChar;

  TCreate = function(affpath, dpath: PAnsiChar): PHunhandle; cdecl;
  TDestroy = procedure(h: PHunhandle); cdecl;
  TSpell = function(h: PHunhandle; word: PAnsiChar): LongInt; cdecl;
  TGetEncoding = function(h: PHunhandle): PAnsiChar; cdecl;
  TSuggest = function(h: PHunhandle; slst: PPAnsiCharArray; word: PAnsiChar): LongInt; cdecl;
  TFreeList = procedure(h: PHunhandle; slst: PPAnsiCharArray; n: LongInt); cdecl;
  TAdd = function(h: PHunhandle; word: PAnsiChar): LongInt; cdecl;

var
  Lib: TLibHandle = NilHandle;
  LibTried: Boolean = False;
  LibError: string = '';
  HCreate: TCreate;
  HDestroy: TDestroy;
  HSpell: TSpell;
  HGetEncoding: TGetEncoding;
  HSuggest: TSuggest;
  HFreeList: TFreeList;
  HAdd: TAdd;

function LibraryNames: TStringArray;
begin
  {$IFDEF WINDOWS}
  Result := [ProgramFolder + 'libhunspell.dll', ProgramFolder + 'hunspell.dll'];
  {$ELSE}
  Result := [ProgramFolder + 'libhunspell.so', 'libhunspell-1.7.so.0',
    'libhunspell-1.7.so', 'libhunspell-1.6.so.0', 'libhunspell.so'];
  {$ENDIF}
end;

function LoadHunspellLibrary(out AError: string): Boolean;
var
  Name: string;

  function Need(const ASymbol: string): Pointer;
  begin
    Result := GetProcedureAddress(Lib, ASymbol);
    if Result = nil then
      raise ESpellError.CreateFmt('%s has no function %s.', [Name, ASymbol]);
  end;

begin
  if not LibTried then
  begin
    LibTried := True;
    for Name in LibraryNames do
    begin
      Lib := SafeLoadLibrary(Name);
      if Lib <> NilHandle then
        Break;
    end;
    if Lib = NilHandle then
    begin
      {$IFDEF WINDOWS}
      LibError := 'The Hunspell library (libhunspell.dll) was not found next to the program.';
      {$ELSE}
      LibError := 'The Hunspell library was not found.  Install it with your package ' +
        'manager (for example the package libhunspell-1.7-0).';
      {$ENDIF}
    end
    else
      try
        Pointer(HCreate) := Need('Hunspell_create');
        Pointer(HDestroy) := Need('Hunspell_destroy');
        Pointer(HSpell) := Need('Hunspell_spell');
        Pointer(HGetEncoding) := Need('Hunspell_get_dic_encoding');
        Pointer(HSuggest) := Need('Hunspell_suggest');
        Pointer(HFreeList) := Need('Hunspell_free_list');
        Pointer(HAdd) := Need('Hunspell_add');
      except
        on E: ESpellError do
        begin
          LibError := E.Message;
          UnloadLibrary(Lib);
          Lib := NilHandle;
        end;
      end;
  end;
  AError := LibError;
  Result := Lib <> NilHandle;
end;

function DictionaryFolders: TStringArray;
var
  Candidates: TStringArray;
  D: string;
begin
  Candidates := [ProgramFolder + 'dict', AppDataFolder + 'dict'];
  {$IFNDEF WINDOWS}
  Candidates := Concat(Candidates, ['/usr/share/hunspell', '/usr/share/myspell',
    '/usr/share/myspell/dicts', '/usr/local/share/hunspell']);
  {$ENDIF}
  Result := nil;
  for D in Candidates do
    if DirectoryExists(D) then
      Result := Concat(Result, [IncludeTrailingPathDelimiter(D)]);
end;

procedure ListDictionaries(AList: TStrings);
var
  D, Base, N: string;
  R: TSearchRec;
  Sorted: TStringList;
begin
  Sorted := TStringList.Create;
  try
    Sorted.Sorted := True;
    Sorted.Duplicates := dupIgnore;
    for D in DictionaryFolders do
      if FindFirst(D + '*.dic', faAnyFile, R) = 0 then
        try
          repeat
            Base := D + ChangeFileExt(R.Name, '');
            N := ChangeFileExt(R.Name, '');
            if FileExists(Base + '.aff') and (Sorted.IndexOfName(N) < 0) then
              Sorted.Add(N + '=' + Base);
          until FindNext(R) <> 0;
        finally
          FindClose(R);
        end;
    AList.Assign(Sorted);
  finally
    Sorted.Free;
  end;
end;

{ A path Hunspell can open: on Windows it takes a UTF-8 path when it starts
  with \\?\ (any other path goes through the ANSI code page). }
function LibraryPath(const APath: string): RawByteString;
begin
  {$IFDEF WINDOWS}
  Result := UTF8Encode('\\?\' + StringReplace(ExpandFileName(APath), '/', '\', [rfReplaceAll]));
  {$ELSE}
  Result := UTF8Encode(UTF8Decode(APath));
  {$ENDIF}
end;

{ ---- THunspellSpeller ---- }

constructor THunspellSpeller.Create(const ABase: string);
var
  Err: string;
  Aff, Dic: RawByteString;
  Enc: string;
  Mask: TFPUExceptionMask;
begin
  inherited Create;
  FName := ExtractFileName(ABase);
  if not LoadHunspellLibrary(Err) then
    raise ESpellError.Create(Err);
  if not FileExists(ABase + '.aff') or not FileExists(ABase + '.dic') then
    raise ESpellError.CreateFmt('The dictionary %s was not found.', [FName]);
  Aff := LibraryPath(ABase + '.aff');
  Dic := LibraryPath(ABase + '.dic');
  Mask := SetExceptionMask(AllMask);
  try
    FHandle := HCreate(PAnsiChar(Aff), PAnsiChar(Dic));
  finally
    SetExceptionMask(Mask);
  end;
  if FHandle = nil then
    raise ESpellError.CreateFmt('The dictionary %s could not be loaded.', [FName]);
  Enc := UpperCase(StrPas(HGetEncoding(FHandle)));
  Enc := StringReplace(Enc, '-', '', [rfReplaceAll]);
  { UTF-8, or else an 8-bit set; the ones in use for dictionaries are
    ISO 8859-1 and its near relatives, read as Latin-1. }
  FUtf8 := (Enc = 'UTF8') or (Enc = '');
end;

destructor THunspellSpeller.Destroy;
begin
  if FHandle <> nil then
    HDestroy(FHandle);
  inherited Destroy;
end;

function THunspellSpeller.Encode(const AWord: UnicodeString; out S: RawByteString): Boolean;
var
  I: Integer;
begin
  if FUtf8 then
  begin
    S := UTF8Encode(AWord);
    Exit(True);
  end;
  SetLength(S, Length(AWord));
  for I := 1 to Length(AWord) do
  begin
    if Ord(AWord[I]) > 255 then
      Exit(False);
    S[I] := AnsiChar(Ord(AWord[I]));
  end;
  Result := True;
end;

function THunspellSpeller.Decode(P: PAnsiChar): UnicodeString;
var
  S: RawByteString;
  I: Integer;
begin
  S := StrPas(P);
  if FUtf8 then
    Exit(UTF8Decode(S));
  SetLength(Result, Length(S));
  for I := 1 to Length(S) do
    Result[I] := WideChar(Ord(S[I]));
end;

function THunspellSpeller.IsCorrect(const AWord: UnicodeString): Boolean;
var
  S: RawByteString;
begin
  { A word the dictionary's character set cannot even hold is not one it
    can judge: leave it alone. }
  if not Encode(DictionaryForm(AWord), S) then
    Exit(True);
  Result := HSpell(FHandle, PAnsiChar(S)) <> 0;
end;

function THunspellSpeller.Suggest(const AWord: UnicodeString): TWordList;
var
  S: RawByteString;
  List: PPAnsiChar;
  N, I: Integer;
  Mask: TFPUExceptionMask;
begin
  Result := nil;
  if not Encode(DictionaryForm(AWord), S) then
    Exit;
  List := nil;
  Mask := SetExceptionMask(AllMask);
  try
    N := HSuggest(FHandle, @List, PAnsiChar(S));
  finally
    SetExceptionMask(Mask);
  end;
  if (N <= 0) or (List = nil) then
    Exit;
  try
    SetLength(Result, N);
    for I := 0 to N - 1 do
      Result[I] := Decode(List[I]);
  finally
    HFreeList(FHandle, @List, N);
  end;
end;

procedure THunspellSpeller.AddWord(const AWord: UnicodeString);
var
  S: RawByteString;
begin
  if Encode(DictionaryForm(AWord), S) then
    HAdd(FHandle, PAnsiChar(S));
end;

finalization
  if Lib <> NilHandle then
    UnloadLibrary(Lib);
end.
