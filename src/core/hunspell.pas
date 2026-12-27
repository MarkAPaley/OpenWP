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
    FName: String;
    FUtf8: Boolean;
    function Decode(P: pansichar): unicodestring;
    function Encode(const AWord: unicodestring; out S: rawbytestring): Boolean;

  public
    { ABase is the dictionary path without extension (…/en_US).  Raises
      ESpellError when the library or the dictionary cannot be loaded. }
    constructor Create(const ABase: String);
    procedure AddWord(const AWord: unicodestring); override;
    function IsCorrect(const AWord: unicodestring): Boolean; override;
    function Suggest(const AWord: unicodestring): TWordList; override;
    destructor Destroy; override;
    property Name: String read FName;
  end;

{ Loads the library once.  False with a message saying what is missing. }
function LoadHunspellLibrary(out AError: String): Boolean;

{ The folders searched for dictionaries, existing ones only. }
function DictionaryFolders: TStringArray;
{ Name=base path for every dictionary found, sorted by name; the first
  folder wins when a name is found twice. }
procedure ListDictionaries(AList: TStrings);

implementation

uses
  OwnedObjects, dynlibs, Math, Settings, SpellWords, CoreStrings;

const
  AllMask = [exInvalidOp, exDenormalized, exZeroDivide, exOverflow,
    exUnderflow, exPrecision];

type
  PHunhandle = Pointer;
  PPAnsiCharArray = ^PPAnsiChar;

  TCreate = function(affpath, dpath: pansichar): PHunhandle; cdecl;
  TDestroy = procedure(h: PHunhandle); cdecl;
  TSpell = function(h: PHunhandle; word: pansichar): LongInt; cdecl;
  TGetEncoding = function(h: PHunhandle): pansichar; cdecl;
  TSuggest = function(h: PHunhandle; slst: PPAnsiCharArray;
    word: pansichar): LongInt; cdecl;
  TFreeList = procedure(h: PHunhandle; slst: PPAnsiCharArray;
    n: LongInt); cdecl;
  TAdd = function(h: PHunhandle; word: pansichar): LongInt; cdecl;

var
  Lib: TLibHandle = NilHandle;
  LibTried: Boolean = False;
  LibError: String = '';
  HCreate: TCreate;
  HDestroy: TDestroy;
  HSpell: TSpell;
  HGetEncoding: TGetEncoding;
  HSuggest: TSuggest;
  HFreeList: TFreeList;
  HAdd: TAdd;

function DictionaryFolders: TStringArray;
var
  Candidates: TStringArray;
  D: String;
begin
  Candidates := [ProgramFolder + 'dict', AppDataFolder + 'dict'];
  {$IFNDEF WINDOWS}
  Candidates := Concat(Candidates, ['/usr/share/hunspell', '/usr/share/myspell',
    '/usr/share/myspell/dicts', '/usr/local/share/hunspell']);
  {$ENDIF}
  Result := nil;
  for D in Candidates do if DirectoryExists(D) then
      Result := Concat(Result, [IncludeTrailingPathDelimiter(D)]);
end;

function LibraryNames: TStringArray;
begin
  {$IFDEF WINDOWS}
  Result := [ProgramFolder + 'libhunspell.dll', ProgramFolder +
    'hunspell.dll'];
  {$ELSE}
  Result := [ProgramFolder + 'libhunspell.so', 'libhunspell-1.7.so.0',
    'libhunspell-1.7.so', 'libhunspell-1.6.so.0', 'libhunspell.so'];
  {$ENDIF}
end;

{ A path Hunspell can open: on Windows it takes a UTF-8 path when it starts
  with \\?\ (any other path goes through the ANSI code page). }
function LibraryPath(const APath: String): rawbytestring;
begin
  {$IFDEF WINDOWS}
  Result := UTF8Encode('\\?\' + StringReplace(ExpandFileName(APath),
    '/', '\', [rfReplaceAll]));
  {$ELSE}
  Result := UTF8Encode(UTF8Decode(APath));
  {$ENDIF}
end;

procedure ListDictionaries(AList: TStrings);
var
  D, Base, n: String;
  R: TSearchRec;
  Sorted: TStringList;
  SortedOwner: specialize TOwned<TStringList>;
begin
  Sorted := SortedOwner.Own(TStringList.Create);
  Sorted.Sorted := True;
  Sorted.Duplicates := dupIgnore;
  for D in DictionaryFolders do
    if FindFirst(D + '*.dic', faAnyFile, R) = 0 then try
      repeat
        Base := D + ChangeFileExt(R.Name, '');
        n := ChangeFileExt(R.Name, '');
        if FileExists(Base + '.aff') and (Sorted.IndexOfName(n) < 0) then
          Sorted.Add(n + '=' + Base);
      until FindNext(R) <> 0;
    finally
      FindClose(R);
    end;
  AList.Assign(Sorted);
end;

function LoadHunspellLibrary(out AError: String): Boolean;
var
  Name: String;

  function Need(const ASymbol: String): Pointer;
  begin
    Result := GetProcedureAddress(Lib, ASymbol);
    if Result = nil then raise ESpellError.CreateFmt(rsErrSHasNoFunctionS,
        [Name, ASymbol]);
  end;

begin
  if not LibTried then
  begin
    LibTried := True;
    for Name in LibraryNames do
    begin
      Lib := SafeLoadLibrary(Name);
      if Lib <> NilHandle then Break;
    end;
    if Lib = NilHandle then
    begin
      {$IFDEF WINDOWS}
      LibError := rsHunspellNotFoundWindows;
      {$ELSE}
      LibError := rsHunspellNotFound;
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

{ ---- THunspellSpeller ---- }

constructor THunspellSpeller.Create(const ABase: String);
var
  Err: String;
  Aff, Dic: rawbytestring;
  Enc: String;
  Mask: TFPUExceptionMask;
begin
  inherited Create;
  FName := ExtractFileName(ABase);
  if not LoadHunspellLibrary(Err) then raise ESpellError.Create(Err);
  if not FileExists(ABase + '.aff') or not FileExists(ABase + '.dic') then
    raise ESpellError.CreateFmt(rsErrTheDictionarySWasNotFound, [FName]);
  Aff := LibraryPath(ABase + '.aff');
  Dic := LibraryPath(ABase + '.dic');
  Mask := SetExceptionMask(AllMask);
  try
    FHandle := HCreate(pansichar(Aff), pansichar(Dic));
  finally
    SetExceptionMask(Mask);
  end;
  if FHandle = nil then raise ESpellError.CreateFmt(
      rsErrTheDictionarySCouldNotBe, [FName]);
  Enc := UpperCase(StrPas(HGetEncoding(FHandle)));
  Enc := StringReplace(Enc, '-', '', [rfReplaceAll]);
  { UTF-8, or else an 8-bit set; the ones in use for dictionaries are
    ISO 8859-1 and its near relatives, read as Latin-1. }
  FUtf8 := (Enc = 'UTF8') or (Enc = '');
end;

procedure THunspellSpeller.AddWord(const AWord: unicodestring);
var
  S: rawbytestring;
begin
  if Encode(DictionaryForm(AWord), S) then HAdd(FHandle, pansichar(S));
end;

function THunspellSpeller.Decode(P: pansichar): unicodestring;
var
  S: rawbytestring;
  I: Integer;
begin
  S := StrPas(P);
  if FUtf8 then Exit(UTF8Decode(S));
  SetLength(Result, Length(S));
  for I := 1 to Length(S) do Result[I] := widechar(Ord(S[I]));
end;

function THunspellSpeller.Encode(const AWord: unicodestring;
  out S: rawbytestring): Boolean;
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
    if Ord(AWord[I]) > 255 then Exit(False);
    S[I] := ansichar(Ord(AWord[I]));
  end;
  Result := True;
end;

function THunspellSpeller.IsCorrect(const AWord: unicodestring): Boolean;
var
  S: rawbytestring;
begin
  { A word the dictionary's character set cannot even hold is not one it
    can judge: leave it alone. }
  if not Encode(DictionaryForm(AWord), S) then Exit(True);
  Result := HSpell(FHandle, pansichar(S)) <> 0;
end;

function THunspellSpeller.Suggest(const AWord: unicodestring): TWordList;
var
  S: rawbytestring;
  List: PPAnsiChar;
  n, I: Integer;
  Mask: TFPUExceptionMask;
begin
  Result := nil;
  if not Encode(DictionaryForm(AWord), S) then Exit;
  List := nil;
  Mask := SetExceptionMask(AllMask);
  try
    n := HSuggest(FHandle, @List, pansichar(S));
  finally
    SetExceptionMask(Mask);
  end;
  if (n <= 0) or (List = nil) then Exit;
  try
    SetLength(Result, n);
    for I := 0 to n - 1 do Result[I] := Decode(List[I]);
  finally
    HFreeList(FHandle, @List, n);
  end;
end;

destructor THunspellSpeller.Destroy;
begin
  if FHandle <> nil then HDestroy(FHandle);
  inherited Destroy;
end;

finalization
  if Lib <> NilHandle then UnloadLibrary(Lib);
end.
