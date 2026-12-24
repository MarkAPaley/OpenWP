unit RevealCodes;

{ Reveal Codes presentation (specification section 8).

  Everything here is derived from the canonical model on demand and holds
  no state of its own.  The GUI Reveal Codes view will call
  BuildRevealItems and draw the result; the console demo and the tests use
  the text forms.  Nothing in this unit depends on Lazarus. }

{$I defines.inc}

interface

uses
  SysUtils, Types, DocumentTokens, Formatting, DocumentModel;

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

{ Whether a paragraph runs right to left, as the page lays it out: the
  direction in effect at its first text, or at its end when it has none.
  AState is the formatting in effect where the paragraph starts; it comes
  back as it is at the paragraph's end, ready for EndParagraph. }
function RevealParagraphRTL(P: TParagraph; var AState: TFormattingState): Boolean;

{ The bidi level of each Reveal Codes slot of a paragraph, one per code
  point of text and one per code, so that the pane can show each line in
  visual order, as the page does.  Even levels run left to right, odd
  right to left.  A code counts as a neutral character: it takes the
  direction of the text around it. }
function RevealSlotLevels(P: TParagraph; BaseRTL: Boolean): TByteDynArray;

implementation


uses
  OwnedObjects, CoreStrings, Bidi;

const
  { What a code counts as for the bidi algorithm: any neutral character
    will do.  Not U+FFFC, which the Bidi unit takes as left to right. }
  CodeStandIn = $2022;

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
    Result := Result + UTF8Decode(rsExplainDefault)
  else
  begin
    E := FindElementByID(Doc, Src.ElementID);
    if E <> nil then
      Result := Result + UTF8Decode(Format(rsExplainSetBy, [UTF8Encode(E.CodeLabel), Src.ElementID]))
    else
      Result := Result + UTF8Decode(rsExplainGone);
  end;
end;

function RevealCodesLine(P: TParagraph): UnicodeString;
var
  SB: TUnicodeStringBuilder;
  SBOwner: specialize TOwned<TUnicodeStringBuilder>;
  I: Integer;
begin
  SB := SBOwner.Own(TUnicodeStringBuilder.Create);
  for I := 0 to P.Count - 1 do
    if P[I].IsCode then
      SB.Append(UnicodeString('[')).Append(P[I].CodeLabel).Append(UnicodeString(']'))
    else
      SB.Append(RevealTextForm(P[I].CodeLabel));
  SB.Append(UnicodeString(RevealParagraphEnd));
  Result := SB.ToString;
end;

function RevealCodesText(Doc: TDocument): UnicodeString;
var
  SB: TUnicodeStringBuilder;
  SBOwner: specialize TOwned<TUnicodeStringBuilder>;
  I: Integer;
begin
  SB := SBOwner.Own(TUnicodeStringBuilder.Create);
  for I := 0 to Doc.ParagraphCount - 1 do
  begin
    if I > 0 then
      SB.Append(WideChar(#10));
    SB.Append(RevealCodesLine(Doc.Paragraphs[I]));
  end;
  Result := SB.ToString;
end;

function RevealParagraphRTL(P: TParagraph; var AState: TFormattingState): Boolean;
var
  I: Integer;
  SawText: Boolean;
begin
  Result := False;
  SawText := False;
  for I := 0 to P.Count - 1 do
    if P[I].Kind = ikText then
    begin
      if not SawText then
        Result := AState.Direction = tdRTL;
      SawText := True;
    end
    else
      ApplyElement(AState, P[I]);
  if not SawText then
    Result := AState.Direction = tdRTL;
end;

function RevealSlotLevels(P: TParagraph; BaseRTL: Boolean): TByteDynArray;
var
  CPs, TextCPs: TCardinalDynArray;
  I, J, N: Integer;
begin
  CPs := nil;
  for I := 0 to P.Count - 1 do
  begin
    N := Length(CPs);
    if P[I].Kind = ikText then
    begin
      TextCPs := ToCodePoints(TTextElement(P[I]).Text);
      SetLength(CPs, N + Length(TextCPs));
      for J := 0 to High(TextCPs) do
        CPs[N + J] := TextCPs[J];
    end
    else
    begin
      SetLength(CPs, N + 1);
      CPs[N] := CodeStandIn;
    end;
  end;
  Result := ResolveLevels(CPs, BaseRTL);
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

end.
