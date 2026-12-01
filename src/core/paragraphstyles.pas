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
  DocumentTokens;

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

implementation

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
    Result := Make(StyleTitle, 'Title', [TFontSizeElement.Create(RelativeSize(200)),
      TToggleElement.Create(tgBold, True), TAlignmentElement.Create(paCenter)])
  else if AId = StyleHeading1 then
    Result := Make(StyleHeading1, 'Heading 1', [TFontSizeElement.Create(RelativeSize(150)),
      TToggleElement.Create(tgBold, True)])
  else if AId = StyleHeading2 then
    Result := Make(StyleHeading2, 'Heading 2', [TFontSizeElement.Create(RelativeSize(125)),
      TToggleElement.Create(tgBold, True)])
  else if AId = StyleHeading3 then
    Result := Make(StyleHeading3, 'Heading 3', [TToggleElement.Create(tgBold, True),
      TToggleElement.Create(tgItalic, True)])
  else if AId = StyleQuote then
    Result := Make(StyleQuote, 'Quote', [TIndentElement.Create(36, 36, 0),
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

end.
