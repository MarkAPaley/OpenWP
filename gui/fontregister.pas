unit FontRegister;

{ Makes the built-in fonts known to the system's font library
  for this process only, so the editor can draw it by name.  Nothing is
  installed for other programs.  Call RegisterBuiltInFonts before the first
  form is created. }

{$I defines.inc}

interface

{ Returns True when every font was registered. }
function RegisterBuiltInFonts: Boolean;

implementation

uses
  SysUtils, BuiltinFonts
  {$IFDEF UNIX}, DynLibs{$ENDIF}
  {$IFDEF MSWINDOWS}, Windows{$ENDIF};

{$IFDEF UNIX}
type
  TFcConfigAppFontAddFile = function(Config: Pointer; AFile: PChar): LongInt; cdecl;

function RegisterFile(const APath: string): Boolean;
var
  Lib: TLibHandle;
  Add: TFcConfigAppFontAddFile;
begin
  Result := False;
  Lib := LoadLibrary('libfontconfig.so.1');
  if Lib = NilHandle then
    Lib := LoadLibrary('libfontconfig.so');
  if Lib = NilHandle then
    Exit;
  Pointer(Add) := GetProcedureAddress(Lib, 'FcConfigAppFontAddFile');
  if Assigned(Add) then
    Result := Add(nil, PChar(APath)) <> 0;
  { The library stays loaded: the registration lives in it. }
end;
{$ENDIF}

{$IFDEF MSWINDOWS}
const
  FR_PRIVATE = $10;

function AddFontResourceExW(Name: PWideChar; Flags: DWORD; Reserved: Pointer): Integer;
  stdcall; external 'gdi32.dll' name 'AddFontResourceExW';

function RegisterFile(const APath: string): Boolean;
begin
  Result := AddFontResourceExW(PWideChar(UnicodeString(UTF8Decode(APath))), FR_PRIVATE, nil) > 0;
end;
{$ENDIF}

{$IF NOT (DEFINED(UNIX) OR DEFINED(MSWINDOWS))}
function RegisterFile(const APath: string): Boolean;
begin
  Result := False;
end;
{$ENDIF}

function RegisterBuiltInFonts: Boolean;
var
  Folder: string;
  I: Integer;
begin
  Folder := BuiltinFontFolder;
  Result := Folder <> '';
  if Result then
    for I := 0 to BuiltinFileCount - 1 do
      if not RegisterFile(Folder + BuiltinFontFileName(I)) then
        Result := False;
end;

end.
