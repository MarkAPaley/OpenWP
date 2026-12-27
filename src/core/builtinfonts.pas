unit BuiltinFonts;

{ Fonts built into the program, so they are always available without
  installing anything: Liberation Sans (Regular, Bold, Italic, Bold Italic),
  a free Helvetica/Arial look-alike under the SIL Open Font License.

  It is the "address" font: the Postal Service asks only for a plain
  sans-serif in capitals, and documents that name the old "Postal Address"
  font (POSTAL.TTF, which cannot be redistributed) are shown and printed in
  Liberation Sans instead.

  The settings file can name another installed font as the address font
  ([Fonts] AddressFont, see SetAddressFont), for instance the real
  "Postal Address" when the user has POSTAL.TTF installed.

  BuiltinFontFolder writes the fonts to a per-user folder the first time it is
  needed and returns the folder, which the PDF export adds to its font search
  path and the editor registers with the system's font library. }

{$I defines.inc}

interface

uses
  SysUtils, Classes;

const
  AddressFontFamily = 'Liberation Sans';
  LegacyPostalFamily = 'Postal Address';
  BuiltinFileCount = 4;

{ The file names of the built-in fonts, in the folder BuiltinFontFolder gives. }
function BuiltinFontFileName(AIndex: Integer): String;
{ The size in bytes of a built-in font file. }
function BuiltinFontFileSize(AIndex: Integer): Integer;

{ Makes sure the font files exist on disk; returns the folder that holds them,
  with a trailing separator, or '' when no writable folder could be found. }
function BuiltinFontFolder: String;

{ Chooses the address font; '' means the built-in Liberation Sans.  The
  caller makes sure the font is installed. }
procedure SetAddressFont(const AFamily: unicodestring);
{ The address font in use: the chosen one, or Liberation Sans. }
function AddressFont: unicodestring;

{ The family to really use for a name in a document: "Postal Address" becomes
  the address font (Liberation Sans unless another was chosen), any other
  name is returned unchanged. }
function ResolveFontFamily(const AFamily: unicodestring): unicodestring;

implementation

uses
  OwnedObjects, BuiltinFontData, Settings;

const
  FileNames: array[0..BuiltinFileCount - 1] of String = (
    'LiberationSans-Regular.ttf', 'LiberationSans-Bold.ttf',
    'LiberationSans-Italic.ttf', 'LiberationSans-BoldItalic.ttf');

var
  Folder: String = '';
  Done: Boolean = False;
  ChosenAddress: unicodestring = '';

function AddressFont: unicodestring;
begin
  if ChosenAddress <> '' then Result := ChosenAddress
  else
    Result := unicodestring(AddressFontFamily);
end;

function BuiltinFontFileName(AIndex: Integer): String;
begin
  Result := FileNames[AIndex];
end;

function BuiltinFontFileSize(AIndex: Integer): Integer;
begin
  case AIndex of
    0: Result := SizeRegular;
    1: Result := SizeBold;
    2: Result := SizeItalic;
    else
      Result := SizeBoldItalic;
  end;
end;

function DataOf(AIndex: Integer): Pointer;
begin
  case AIndex of
    0: Result := @DataRegular[0];
    1: Result := @DataBold[0];
    2: Result := @DataItalic[0];
    else
      Result := @DataBoldItalic[0];
  end;
end;

function FileMatches(const AFileName: String; AIndex: Integer): Boolean;
var
  S: TFileStream;
  SOwner: specialize TOwned<TFileStream>;
  B: array of byte;
begin
  Result := False;
  if not FileExists(AFileName) then Exit;
  try
    S := SOwner.Own(TFileStream.Create(AFileName, fmOpenRead or
      fmShareDenyNone));
    if S.Size <> BuiltinFontFileSize(AIndex) then Exit;
    B := nil;
    SetLength(B, S.Size);
    S.ReadBuffer(B[0], S.Size);
    Result := CompareByte(B[0], DataOf(AIndex)^, S.Size) = 0;
  except
    Result := False;
  end;
end;

function ResolveFontFamily(const AFamily: unicodestring): unicodestring;
begin
  if LowerCase(UTF8Encode(AFamily)) = LowerCase(LegacyPostalFamily) then
    Result := AddressFont
  else
    Result := AFamily;
end;

procedure SetAddressFont(const AFamily: unicodestring);
begin
  ChosenAddress := UTF8Decode(Trim(UTF8Encode(AFamily)));
end;

function TryFolder(const AFolder: String): Boolean;
var
  I: Integer;
  Path: String;
  S: TFileStream;
begin
  Result := False;
  try
    if not ForceDirectories(AFolder) then Exit;
    { Version 0.8 kept POSTAL.TTF here; it is no longer used. }
    DeleteFile(IncludeTrailingPathDelimiter(AFolder) + 'POSTAL.TTF');
    for I := 0 to BuiltinFileCount - 1 do
    begin
      Path := IncludeTrailingPathDelimiter(AFolder) + FileNames[I];
      if not FileMatches(Path, I) then
      begin
        S := TFileStream.Create(Path, fmCreate);
        try
          S.WriteBuffer(DataOf(I)^, BuiltinFontFileSize(I));
        finally
          S.Free;
        end;
      end;
      if not FileMatches(Path, I) then Exit;
    end;
    Result := True;
  except
    Result := False;
  end;
end;

function BuiltinFontFolder: String;
var
  Base: String;
begin
  if not Done then
  begin
    Done := True;
    { The same folder whichever program (the editor or a demo) asks first;
      next to the program when it runs portably. }
    Base := AppDataFolder;
    if TryFolder(IncludeTrailingPathDelimiter(Base) + 'fonts') then
      Folder := IncludeTrailingPathDelimiter(Base) + 'fonts' + DirectorySeparator
    else if TryFolder(IncludeTrailingPathDelimiter(GetTempDir(False)) +
      'openwp-fonts') then Folder :=
        IncludeTrailingPathDelimiter(GetTempDir(False)) +
        'openwp-fonts' + DirectorySeparator;
  end;
  Result := Folder;
end;

end.
