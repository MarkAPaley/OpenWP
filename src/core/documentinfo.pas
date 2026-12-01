unit DocumentInfo;

{ Counting words and characters, and today's date as text.

  A word is a run of characters between spaces (ordinary or hard), tabs and
  paragraph ends that has at least one letter or digit in it: "well-known"
  is one word, "1.5" is one, and a dash standing alone between spaces is
  none.  Soft hyphens and the object character of a picture or note are not
  characters at all.  The main text is counted; footnotes are counted
  separately, and headers and footers not at all. }

{$I defines.inc}

interface

uses
  SysUtils, DocumentModel;

type
  TTextCounts = record
    Words: Integer;
    Characters: Integer;          { with spaces }
    CharactersNoSpaces: Integer;
    Paragraphs: Integer;          { those with any text }
  end;

  { Counts for a whole document. }
  TDocumentCounts = record
    Body: TTextCounts;
    Notes: TTextCounts;           { the text of footnotes }
    NoteCount: Integer;
  end;

procedure ClearCounts(out C: TTextCounts);

{ Adds one paragraph's text (AText) to C. }
procedure CountParagraphText(const AText: UnicodeString; var C: TTextCounts);

{ Counts of AText, whose paragraphs are separated by line feeds. }
function CountText(const AText: UnicodeString): TTextCounts;

function CountDocument(Doc: TDocument): TDocumentCounts;

{ ADate as text in AFormat (FormatDateTime's format: 'mmmm d, yyyy' gives
  "November 29, 2026"); the default format when AFormat is empty.  ACapitals
  gives it all in capitals, as in the military "29 NOV 26". }
function DateText(ADate: TDateTime; const AFormat: string = '';
  ACapitals: Boolean = False): UnicodeString;
{ The same with the month and day names of AFormatSettings (for instance the
  region's, see SystemLocale.RegionFormatSettings). }
function DateText(ADate: TDateTime; const AFormat: string; ACapitals: Boolean;
  const AFormatSettings: TFormatSettings): UnicodeString;

const
  DefaultDateFormat = 'mmmm d, yyyy';

implementation

uses
  DocumentTokens, TextSearch;

procedure ClearCounts(out C: TTextCounts);
begin
  C.Words := 0;
  C.Characters := 0;
  C.CharactersNoSpaces := 0;
  C.Paragraphs := 0;
end;

function IsGap(CP: Cardinal): Boolean;
begin
  Result := (CP = 32) or (CP = 9) or (CP = $A0) or (CP = 10) or (CP = 13) or
    (CP = $2028) or (CP = $2029);
end;

procedure CountParagraphText(const AText: UnicodeString; var C: TTextCounts);
var
  CPs: TCodePoints;
  I: Integer;
  InWord, HasWordChar, Any: Boolean;
begin
  CPs := ToCodePoints(AText);
  InWord := False;
  HasWordChar := False;
  Any := False;
  for I := 0 to High(CPs) do
  begin
    if (CPs[I] = $AD) or (CPs[I] = $FFFC) then
      Continue;                  { not characters: soft hyphen, object }
    Any := True;
    Inc(C.Characters);
    if IsGap(CPs[I]) then
    begin
      if InWord and HasWordChar then
        Inc(C.Words);
      InWord := False;
      HasWordChar := False;
    end
    else
    begin
      Inc(C.CharactersNoSpaces);
      InWord := True;
      if ClassOfCodePoint(CPs[I]) = ccWord then
        HasWordChar := True;
    end;
  end;
  if InWord and HasWordChar then
    Inc(C.Words);
  if Any then
    Inc(C.Paragraphs);
end;

function CountText(const AText: UnicodeString): TTextCounts;
var
  Start, I: Integer;
begin
  ClearCounts(Result);
  Start := 1;
  for I := 1 to Length(AText) + 1 do
    if (I > Length(AText)) or (AText[I] = #10) then
    begin
      CountParagraphText(Copy(AText, Start, I - Start), Result);
      Start := I + 1;
    end;
end;

procedure CountInto(D: TDocument; var C: TTextCounts; var ANotes: TTextCounts;
  var ANoteCount: Integer; AIsNote: Boolean);
var
  PI, EI: Integer;
  P: TParagraph;
begin
  for PI := 0 to D.ParagraphCount - 1 do
  begin
    P := D.Paragraphs[PI];
    CountParagraphText(P.PlainText, C);
    for EI := 0 to P.Count - 1 do
      if P[EI].Kind = ikFootnote then
      begin
        Inc(ANoteCount);
        CountInto(TFootnoteElement(P[EI]).Content, ANotes, ANotes, ANoteCount, True);
      end;
  end;
end;

function CountDocument(Doc: TDocument): TDocumentCounts;
begin
  ClearCounts(Result.Body);
  ClearCounts(Result.Notes);
  Result.NoteCount := 0;
  CountInto(Doc, Result.Body, Result.Notes, Result.NoteCount, False);
end;

function DateText(ADate: TDateTime; const AFormat: string;
  ACapitals: Boolean): UnicodeString;
begin
  Result := DateText(ADate, AFormat, ACapitals, DefaultFormatSettings);
end;

function DateText(ADate: TDateTime; const AFormat: string; ACapitals: Boolean;
  const AFormatSettings: TFormatSettings): UnicodeString;
var
  F: string;
begin
  F := AFormat;
  if Trim(F) = '' then
    F := DefaultDateFormat;
  Result := UTF8Decode(FormatDateTime(F, ADate, AFormatSettings));
  if ACapitals then
    Result := WideUpperCase(Result);
end;

end.
