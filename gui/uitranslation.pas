unit UITranslation;

{ Puts the program's text, and the LCL's, into the language the settings
  choose (see UILanguage), by loading the .po files over the resource strings.
  ApplyUILanguage must run before any window is made: menus and dialogs take
  their text when they are built.  Changing the language takes a restart.

  A string is translated only when the .po entry is for the English the
  program has now (a file left behind by a newer or older version keeps the
  strings that changed in English) and takes the same Format arguments; an
  entry marked fuzzy is not used.  A missing or unreadable file leaves the
  English. }

{$I defines.inc}

interface

var
  { The [Interface] Language setting as read, kept so that saving the
    settings writes it back unchanged. }
  UILanguageSetting: string = 'auto';
  { The language whose file was loaded ("de", "pt_BR"), '' for English. }
  UILanguageLoaded: string = '';

{ Reads the setting and loads the translation it chooses. }
procedure ApplyUILanguage;

implementation

uses
  SysUtils, Translations, Settings, UILanguage;

function TranslateChecked(Name, Value: AnsiString; Hash: Longint; Arg: Pointer): AnsiString;
var
  Item: TPOFileItem;
begin
  Result := Value;
  Item := TPOFile(Arg).FindPoItem(Name);
  if (Item <> nil) and (Item.Translation <> '') and (Item.Original = Value) and
    (Pos(sFuzzyFlag, Item.Flags) = 0) and FormatArgsMatch(Value, Item.Translation) then
    Result := Item.Translation;
end;

function LoadInto(const AFileName: string; const AUnits: array of string): Boolean;
var
  Po: TPOFile;
  U: string;
begin
  Result := False;
  try
    Po := TPOFile.Create(AFileName, True);
    try
      for U in AUnits do
        SetUnitResourceStrings(U, @TranslateChecked, Po);
      Result := True;
    finally
      Po.Free;
    end;
  except
    Result := False;   { a damaged file leaves the English }
  end;
end;

procedure ApplyUILanguage;
var
  S: TAppSettings;
  Folders: TStringArray;
  F, Suffix, LclSuffix: string;
begin
  S := TAppSettings.Create(SettingsFileName);
  try
    UILanguageSetting := Trim(S.ReadString(SecInterface, 'Language', 'auto'));
  finally
    S.Free;
  end;
  if UILanguageSetting = '' then
    UILanguageSetting := 'auto';
  Folders := LanguageFolders;
  F := FindTranslation(Folders, TranslationBaseName, UILanguageTags(UILanguageSetting), Suffix);
  if (F = '') or not LoadInto(F, ['uistrings', 'corestrings']) then
    Exit;
  UILanguageLoaded := Suffix;
  { The LCL's strings in the same language, if its file is there. }
  F := FindTranslation(Folders, LclTranslationBaseName, [Suffix], LclSuffix);
  if F <> '' then
    LoadInto(F, ['lclstrconsts']);
end;

end.
