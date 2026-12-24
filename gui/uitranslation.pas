unit UITranslation;

{ Puts the program's text, and the LCL's, into the language the settings
  choose (see UILanguage), by loading the .po files over the resource strings.
  ApplyUILanguage runs before any window is made, as menus and dialogs take
  their text when they are built.  LoadUILanguage changes the language later,
  while the program runs: the main window then builds its menus again
  (TMainForm.ChangeUILanguage), and every dialog is built when it is opened.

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

{ Puts every translated string back to English, then loads the translation
  ASetting chooses ("auto", "en", "de", ...), and sets UILanguageSetting and
  UILanguageLoaded to match. }
procedure LoadUILanguage(const ASetting: string);

implementation

uses
  OwnedObjects, SysUtils, Translations, Settings, UILanguage;

procedure ApplyUILanguage;
var
  S: TAppSettings;
  Setting: string;
begin
  S := TAppSettings.Create(SettingsFileName);
  try
    Setting := S.ReadString(SecInterface, 'Language', 'auto');
  finally
    S.Free;
  end;
  LoadUILanguage(Setting);
end;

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
  PoOwner: specialize TOwned<TPOFile>;
  U: string;
begin
  Result := False;
  try
    Po := PoOwner.Own(TPOFile.Create(AFileName, True));
    for U in AUnits do
      SetUnitResourceStrings(U, @TranslateChecked, Po);
    Result := True;
  except
    Result := False;   { a damaged file leaves the English }
  end;
end;

procedure LoadUILanguage(const ASetting: string);
var
  Folders: TStringArray;
  F, Suffix, LclSuffix: string;
begin
  UILanguageSetting := Trim(ASetting);
  if UILanguageSetting = '' then
    UILanguageSetting := 'auto';
  { Back to the English compiled in (the strings of every unit, the LCL's
    among them), so that a language with fewer entries, or English itself,
    leaves nothing of the one before. }
  ResetResourceTables;
  UILanguageLoaded := '';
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
