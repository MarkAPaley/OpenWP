unit RevealCodes;

{ Reveal Codes presentation (specification section 8).

  Everything here is derived from the canonical model on demand and holds
  no state of its own.  The GUI Reveal Codes view will call
  BuildRevealItems and draw the result; the console demo and the tests use
  the text forms.  Nothing in this unit depends on Lazarus. }

{$I defines.inc}

interface

uses
  SysUtils, DocumentTokens, Formatting, DocumentModel;

type
  TRevealItem = record
    ElementIndex: Integer;
    ElementID: QWord;
    IsCode: Boolean;
    Text: UnicodeString;     { the text, or the code label without brackets }
  end;
  TRevealItems = array of TRevealItem;

const
  RevealParagraphEnd = '[PARA]';

{ One item per inline element of a paragraph, in order. }
function BuildRevealItems(P: TParagraph): TRevealItems;

{ One paragraph as a single line, codes in square brackets:
    [BOLD ON]Hello[BOLD OFF][PARA] }
{ The label Reveal Codes shows for a character that looks like another
  (a hard space, a hard hyphen, a soft hyphen), or '' for any other. }
function SpecialCharLabel(CP: Cardinal): UnicodeString;

{ Text with those characters shown by their labels, e.g. Mr.[HSpace]Smith. }
function RevealTextForm(const S: UnicodeString): UnicodeString;

function RevealCodesLine(P: TParagraph): UnicodeString;

{ The whole document, one line per paragraph, joined with LF. }
function RevealCodesText(Doc: TDocument): UnicodeString;

{ "Where did this come from?" for one property at a position, for example
    Bold = ON, set by [BOLD ON] (id 7)
    Font = Times New Roman, document default }
function ExplainProperty(Doc: TDocument; const Pos: TDocumentPosition;
  P: TFormattingProperty): UnicodeString;

implementation

function SpecialCharLabel(CP: Cardinal): UnicodeString;
begin
  case CP of
    $00A0: Result := 'HSpace';
    $2011: Result := 'Hard Hyphen';
    $00AD: Result := 'Soft Hyphen';
  else
    Result := '';
  end;
end;

function RevealTextForm(const S: UnicodeString): UnicodeString;
var
  I: Integer;
  L: UnicodeString;
begin
  Result := '';
  for I := 1 to Length(S) do
  begin
    L := SpecialCharLabel(Ord(S[I]));
    if L <> '' then
      Result := Result + '[' + L + ']'
    else
      Result := Result + S[I];
  end;
end;

function BuildRevealItems(P: TParagraph): TRevealItems;
var
  I: Integer;
begin
  Result := nil;
  SetLength(Result, P.Count);
  for I := 0 to P.Count - 1 do
  begin
    Result[I].ElementIndex := I;
    Result[I].ElementID := P[I].ID;
    Result[I].IsCode := P[I].IsCode;
    Result[I].Text := P[I].CodeLabel;
  end;
end;

function RevealCodesLine(P: TParagraph): UnicodeString;
var
  SB: TUnicodeStringBuilder;
  I: Integer;
begin
  SB := TUnicodeStringBuilder.Create;
  try
    for I := 0 to P.Count - 1 do
      if P[I].IsCode then
        SB.Append(UnicodeString('[')).Append(P[I].CodeLabel).Append(UnicodeString(']'))
      else
        SB.Append(RevealTextForm(P[I].CodeLabel));
    SB.Append(UnicodeString(RevealParagraphEnd));
    Result := SB.ToString;
  finally
    SB.Free;
  end;
end;

function RevealCodesText(Doc: TDocument): UnicodeString;
var
  SB: TUnicodeStringBuilder;
  I: Integer;
begin
  SB := TUnicodeStringBuilder.Create;
  try
    for I := 0 to Doc.ParagraphCount - 1 do
    begin
      if I > 0 then
        SB.Append(WideChar(#10));
      SB.Append(RevealCodesLine(Doc.Paragraphs[I]));
    end;
    Result := SB.ToString;
  finally
    SB.Free;
  end;
end;

function FindElementByID(Doc: TDocument; AID: QWord): TInlineElement;
var
  PI, EI: Integer;
begin
  for PI := 0 to Doc.ParagraphCount - 1 do
    for EI := 0 to Doc.Paragraphs[PI].Count - 1 do
      if Doc.Paragraphs[PI][EI].ID = AID then
        Exit(Doc.Paragraphs[PI][EI]);
  Result := nil;
end;

function ExplainProperty(Doc: TDocument; const Pos: TDocumentPosition;
  P: TFormattingProperty): UnicodeString;
var
  State: TFormattingState;
  Src: TPropertySource;
  E: TInlineElement;
begin
  State := Doc.GetFormattingAt(Pos);
  Src := State.Sources[P];
  Result := FormattingPropertyName(P) + ' = ' + PropertyValueText(State, P);
  if Src.Origin = poDefault then
    Result := Result + ', document default'
  else
  begin
    E := FindElementByID(Doc, Src.ElementID);
    if E <> nil then
      Result := Result + ', set by [' + E.CodeLabel + '] (id ' +
        UnicodeString(IntToStr(Src.ElementID)) + ')'
    else
      Result := Result + ', set by a code that no longer exists';
  end;
end;

end.
