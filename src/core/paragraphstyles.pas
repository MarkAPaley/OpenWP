unit ParagraphStyles;

{ The paragraph styles every new document starts with.

  Body Text is not one of them: a paragraph without a [STYLE] code is body
  text, formatted by the document defaults (File > Document settings and
  the codes before it).  The others are defined by codes, with sizes
  relative to the document's base size, so they follow a change of the body
  text size.  They set no spacing: a spacing code sets the line spacing too,
  and a heading must not undo the double spacing of a court filing. }

{$I defines.inc}

interface

uses
  DocumentTokens, Formatting;

type
  TFormattingProperties = set of TFormattingProperty;

const
  StyleTitle = 'Title';
  StyleHeading1 = 'Heading1';
  StyleHeading2 = 'Heading2';
  StyleHeading3 = 'Heading3';
  StyleQuote = 'Quote';

{ New copies of the built-in styles, in menu order. }
function NewBuiltinStyles: TParagraphStyleArray;

{ A new copy of one built-in style, or nil for an Id that is not one. }
function NewBuiltinStyle(const AId: UnicodeString): IParagraphStyle;

{ The state a style gives body text (document defaults), and the
  properties it sets. }
function StyleState(const AStyle: IParagraphStyle; const ADefaults: TDocumentDefaults;
  out ASet: TFormattingProperties): TFormattingState;

const
  { The character properties among those a style can set. }
  StyleTextProperties: TFormattingProperties = [fpBold, fpItalic, fpUnderline,
    fpSuperscript, fpFontFamily, fpFontSize, fpLanguage];

{ 1 to 3 for Heading 1 to 3, 0 for any other style. }
function OutlineLevelOf(const AStyle: IParagraphStyle): Integer;

{ Word: the style Id and name for a style.  The built-in ones take Word's
  own (Word knows them by name: "heading 1"), the user's keep their Id. }
function WordStyleId(const AStyle: IParagraphStyle): UnicodeString;
function WordStyleName(const AStyle: IParagraphStyle): UnicodeString;
{ The built-in style Id for a Word style name ("heading 1"), or ''. }
function BuiltinIdForWordName(const AName: UnicodeString): UnicodeString;

{ OpenDocument: the style name (LibreOffice's for the built-in ones,
  "Heading_20_1"; the display name encoded for the user's). }
function OdfStyleName(const AStyle: IParagraphStyle): UnicodeString;
{ The built-in style Id for an OpenDocument style name, or ''. }
function BuiltinIdForOdfName(const AName: UnicodeString): UnicodeString;
{ True for the styles LibreOffice comes with ("Text_20_body", "Header",
  "List_20_1"...): those are not kept as styles on import. }
function IsStockOdfStyle(const AName: UnicodeString): Boolean;

implementation

uses
  OwnedObjects, SysUtils, CoreStrings;

function OutlineLevelOf(const AStyle: IParagraphStyle): Integer;
begin
  Result := 0;
  if AStyle = nil then
    Exit;
  if AStyle.Id = StyleHeading1 then
    Result := 1
  else if AStyle.Id = StyleHeading2 then
    Result := 2
  else if AStyle.Id = StyleHeading3 then
    Result := 3;
end;

function StyleState(const AStyle: IParagraphStyle; const ADefaults: TDocumentDefaults;
  out ASet: TFormattingProperties): TFormattingState;
var
  Code: TStyleElement;
  CodeOwner: specialize TOwned<TStyleElement>;
  P: TFormattingProperty;
begin
  Result := DefaultFormattingState(ADefaults);
  Code := CodeOwner.Own(TStyleElement.Create(AStyle));
  ApplyElement(Result, Code);
  ASet := [];
  for P := Low(TFormattingProperty) to High(TFormattingProperty) do
    if Result.Sources[P].Origin = poStyle then
      Include(ASet, P);
end;

const
  BuiltinIds: array[0..4] of UnicodeString = (StyleTitle, StyleHeading1, StyleHeading2,
    StyleHeading3, StyleQuote);
  WordNames: array[0..4] of UnicodeString = ('Title', 'heading 1', 'heading 2',
    'heading 3', 'Quote');
  OdfNames: array[0..4] of UnicodeString = ('Title', 'Heading_20_1', 'Heading_20_2',
    'Heading_20_3', 'Quotations');

function BuiltinIdForOdfName(const AName: UnicodeString): UnicodeString;
var
  I: Integer;
begin
  for I := 0 to High(OdfNames) do
    if OdfNames[I] = AName then
      Exit(BuiltinIds[I]);
  Result := '';
end;

function BuiltinIdForWordName(const AName: UnicodeString): UnicodeString;
var
  I: Integer;
begin
  for I := 0 to High(WordNames) do
    if WideLowerCase(WordNames[I]) = WideLowerCase(Trim(AName)) then
      Exit(BuiltinIds[I]);
  Result := '';
end;

function BuiltinIndex(const AStyle: IParagraphStyle): Integer;
begin
  if (AStyle <> nil) and AStyle.Builtin then
    for Result := 0 to High(BuiltinIds) do
      if BuiltinIds[Result] = AStyle.Id then
        Exit;
  Result := -1;
end;

function IsStockOdfStyle(const AName: UnicodeString): Boolean;
const
  Exact: array[0..27] of UnicodeString = ('Standard', 'Default', 'Default_20_Paragraph_20_Style',
    'Text_20_body', 'Heading', 'Subtitle', 'List', 'Caption', 'Index', 'Header', 'Footer',
    'Header_20_and_20_Footer', 'Header_20_left', 'Header_20_right', 'Footer_20_left',
    'Footer_20_right', 'Footnote', 'Endnote', 'Frame_20_contents', 'Text_20_body_20_indent',
    'First_20_line_20_indent', 'Hanging_20_indent', 'Preformatted_20_Text', 'Signature',
    'Salutation', 'Horizontal_20_Line', 'Marginalia', 'Quotations');
  Prefixes: array[0..9] of UnicodeString = ('Heading_20_', 'List_20_', 'Numbering_20_',
    'Contents_20_', 'Index_20_', 'Table_20_', 'Illustration', 'Drawing', 'Figure', 'Text_20_');
var
  I: Integer;
begin
  for I := 0 to High(Exact) do
    if AName = Exact[I] then
      Exit(True);
  for I := 0 to High(Prefixes) do
    if Copy(AName, 1, Length(Prefixes[I])) = Prefixes[I] then
      Exit(True);
  Result := (AName = 'Table') or (AName = 'Text') or (AName = 'Sender') or
    (AName = 'Addressee');
end;

function Make(const AId, AName: UnicodeString;
  const ACodes: array of TInlineElement): IParagraphStyle;
var
  I: Integer;
begin
  Result := TParagraphStyle.Create(AId, AName, True);
  try
    Result.SetCodes(ACodes);
  finally
    for I := 0 to High(ACodes) do
      ACodes[I].Free;
  end;
end;

function NewBuiltinStyle(const AId: UnicodeString): IParagraphStyle;
begin
  if AId = StyleTitle then
    Result := Make(StyleTitle, UTF8Decode(rsStyleTitle), [TFontSizeElement.Create(RelativeSize(200)),
      TToggleElement.Create(tgBold, True), TAlignmentElement.Create(paCenter)])
  else if AId = StyleHeading1 then
    Result := Make(StyleHeading1, UTF8Decode(rsStyleHeading1), [TFontSizeElement.Create(RelativeSize(150)),
      TToggleElement.Create(tgBold, True)])
  else if AId = StyleHeading2 then
    Result := Make(StyleHeading2, UTF8Decode(rsStyleHeading2), [TFontSizeElement.Create(RelativeSize(125)),
      TToggleElement.Create(tgBold, True)])
  else if AId = StyleHeading3 then
    Result := Make(StyleHeading3, UTF8Decode(rsStyleHeading3), [TToggleElement.Create(tgBold, True),
      TToggleElement.Create(tgItalic, True)])
  else if AId = StyleQuote then
    Result := Make(StyleQuote, UTF8Decode(rsStyleQuote), [TIndentElement.Create(36, 36, 0),
      TToggleElement.Create(tgItalic, True)])
  else
    Result := nil;
end;

function NewBuiltinStyles: TParagraphStyleArray;
const
  Ids: array[0..4] of UnicodeString = (StyleTitle, StyleHeading1, StyleHeading2,
    StyleHeading3, StyleQuote);
var
  I: Integer;
begin
  Result := nil;
  SetLength(Result, Length(Ids));
  for I := 0 to High(Ids) do
    Result[I] := NewBuiltinStyle(Ids[I]);
end;

function OdfStyleName(const AStyle: IParagraphStyle): UnicodeString;
var
  I: Integer;
  C: WideChar;
begin
  I := BuiltinIndex(AStyle);
  if I >= 0 then
    Exit(OdfNames[I]);
  { As LibreOffice does: what is not a letter or digit becomes _hex_. }
  Result := '';
  for C in AStyle.Name do
    if ((C >= 'A') and (C <= 'Z')) or ((C >= 'a') and (C <= 'z')) or
      ((C >= '0') and (C <= '9') and (Result <> '')) then
      Result := Result + C
    else
      Result := Result + '_' + UnicodeString(LowerCase(IntToHex(Ord(C), 2))) + '_';
end;

function WordStyleId(const AStyle: IParagraphStyle): UnicodeString;
begin
  Result := AStyle.Id;
end;

function WordStyleName(const AStyle: IParagraphStyle): UnicodeString;
var
  I: Integer;
begin
  I := BuiltinIndex(AStyle);
  if I >= 0 then
    Result := WordNames[I]
  else
    Result := AStyle.Name;
end;

end.
