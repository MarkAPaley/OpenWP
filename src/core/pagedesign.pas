unit PageDesign;

{ Headers, footers and page numbers for the Word and OpenDocument exporters.

  In OpenWP a header, footer or page numbering code takes effect on the page
  it is on (when on that page's first line) or the next page, wherever pages
  happen to break.  Word and OpenDocument attach headers, footers and number
  formats to sections (page styles), which start at a paragraph.  So the
  document is laid out as for the PDF, and the pages are grouped into
  sections: a new section starts at a page whose headers, footers or page
  number differ from what the section so far has for pages of that parity
  (odd or even), or whose number does not follow on.  A section starts at the
  paragraph that begins its first page; when a page begins in the middle of a
  paragraph, the change waits for the next page that begins with one.

  A page's "look" is what is printed around its text: the headers and the
  footers active on it (A before B) and where the page number goes (the
  outside corner resolved to left or right for the page; no number on a
  suppressed page).

  A suppress code on the first page of a section does not start another
  section: that page's look (the section's minus what is suppressed) is the
  section's first-page look, which Word writes as a title page and
  OpenDocument as a first-page master. }

{$I defines.inc}

interface

uses
  SysUtils, DocumentTokens, DocumentModel, Layout;

type
  TPageLook = record
    Known: Boolean;               { a page of this parity was seen }
    Headers, Footers: THeaderFooterArray;
    NumPos: TPageNumPosition;     { ppNone or one of the six fixed places }
  end;

  TDesignSection = record
    FirstPage: Integer;           { page index (0 is page 1) }
    Paragraph: Integer;           { body paragraph that begins it }
    Odd, Even: TPageLook;         { pages 1, 3, 5 ... and 2, 4, 6 ... }
    HasFirst: Boolean;            { its first page has a look of its own }
    First: TPageLook;             { ... that one (a suppress code's) }
    Start: Integer;               { number of its first page if it restarts, else 0 }
    FirstNumber: Integer;         { the number of its first page }
    Style: TPageNumStyle;
  end;
  TDesignSections = array of TDesignSection;

{ True when Doc has header, footer or page numbering codes in its body. }
function HasPageDesign(Doc: TDocument): Boolean;

{ The sections, from a layout of Doc as for the PDF; empty when the document
  has no page design (or is a label sheet). }
function DesignSections(Doc: TDocument): TDesignSections;

function LooksEqual(const A, B: TPageLook): Boolean;

{ The look of even pages in S: its own when known, otherwise the odd one. }
function EvenLook(const S: TDesignSection): TPageLook;

{ The looks by page number, as Word and OpenDocument choose odd and even
  pages (OpenWP by the page itself: after a restart the two can disagree,
  and the looks are then exchanged so that each page prints the same). }
function OddNumberLook(const S: TDesignSection): TPageLook;
function EvenNumberLook(const S: TDesignSection): TPageLook;

{ True when some section prints different things on odd and even pages. }
function NeedsEvenPages(const S: TDesignSections): Boolean;

{ The index of the section paragraph AParagraph belongs to. }
function SectionOfParagraph(const S: TDesignSections; AParagraph: Integer): Integer;

{ True when AParagraph begins a section other than the first. }
function StartsSection(const S: TDesignSections; AParagraph: Integer): Boolean;

{ A string that is the same for looks that print the same in a header
  (AFooter False) or footer. }
function LookKey(const L: TPageLook; AFooter: Boolean): string;

{ Whether the page number is printed at the top (in the header) or bottom. }
function NumberAtTop(P: TPageNumPosition): Boolean;
function NumberAtBottom(P: TPageNumPosition): Boolean;

implementation

uses
  SheetForms, PdfExport;

function EvenLook(const S: TDesignSection): TPageLook;
begin
  if S.Even.Known then
    Result := S.Even
  else
    Result := S.Odd;
end;

function HasPageDesign(Doc: TDocument): Boolean;
var
  I, J: Integer;
  P: TParagraph;
begin
  for I := 0 to Doc.ParagraphCount - 1 do
  begin
    P := Doc.Paragraphs[I];
    for J := 0 to P.Count - 1 do
      if P[J].Kind in [ikHeaderFooter, ikPageNumbering] then
        Exit(True);
  end;
  Result := False;
end;

function LookKey(const L: TPageLook; AFooter: Boolean): string;
var
  I: Integer;
  List: THeaderFooterArray;
begin
  if AFooter then List := L.Footers else List := L.Headers;
  Result := '';
  for I := 0 to High(List) do
    Result := Result + IntToStr(List[I].ID) + ',';
  if (AFooter and NumberAtBottom(L.NumPos)) or (not AFooter and NumberAtTop(L.NumPos)) then
    Result := Result + 'n' + IntToStr(Ord(L.NumPos));
end;

function NeedsEvenPages(const S: TDesignSections): Boolean;
var
  I: Integer;
begin
  for I := 0 to High(S) do
    if S[I].Even.Known and S[I].Odd.Known and not LooksEqual(S[I].Odd, S[I].Even) then
      Exit(True);
  Result := False;
end;

function NumberAtBottom(P: TPageNumPosition): Boolean;
begin
  Result := P in [ppBottomLeft, ppBottomCenter, ppBottomRight, ppBottomOutside];
end;

function NumberAtTop(P: TPageNumPosition): Boolean;
begin
  Result := P in [ppTopLeft, ppTopCenter, ppTopRight, ppTopOutside];
end;

{ What is printed around a page's text; with AWithSuppressed what would be
  but for a suppress code. }
function PageLook(L: TDocumentLayout; APage: Integer; AWithSuppressed: Boolean = False): TPageLook;
var
  N: TPageNumInfo;
begin
  Result.Known := True;
  Result.Headers := L.PageHeaderFooters(APage, False, AWithSuppressed);
  Result.Footers := L.PageHeaderFooters(APage, True, AWithSuppressed);
  N := L.PageNumInfo(APage);
  if N.Suppressed and not AWithSuppressed then
    Result.NumPos := ppNone
  else
    Result.NumPos := N.Position;
  { The outside corner: right on odd pages, left on even ones. }
  if Result.NumPos = ppTopOutside then
    if Odd(APage) then Result.NumPos := ppTopLeft else Result.NumPos := ppTopRight;
  if Result.NumPos = ppBottomOutside then
    if Odd(APage) then Result.NumPos := ppBottomLeft else Result.NumPos := ppBottomRight;
end;

function DesignSections(Doc: TDocument): TDesignSections;
var
  Secs: TDesignSections;
  Provider: TPdfFontProvider;
  Measurer: TPdfMeasurer;
  L: TDocumentLayout;
  Anchor: array of Integer;
  I, Pg, N, Expected: Integer;
  Para: TLayoutParagraph;
  Look: TPageLook;
  Info: TPageNumInfo;
  Pending, Change: Boolean;
  Cur: Integer;
  FirstNumber: Integer;

  procedure NewSection(APage: Integer; const AInfo: TPageNumInfo; AExpected: Integer);
  begin
    SetLength(Secs, Length(Secs) + 1);
    Cur := High(Secs);
    Secs[Cur].FirstPage := APage;
    Secs[Cur].Paragraph := Anchor[APage];
    Secs[Cur].Odd.Known := False;
    Secs[Cur].Even.Known := False;
    Secs[Cur].HasFirst := False;
    Secs[Cur].Style := AInfo.Style;
    if AInfo.Number <> AExpected then
      Secs[Cur].Start := AInfo.Number
    else
      Secs[Cur].Start := 0;
    FirstNumber := AInfo.Number;
    Secs[Cur].FirstNumber := AInfo.Number;
  end;

  { Records the look for the page's parity; False when it conflicts. }
  function Fits(APage: Integer; const ALook: TPageLook; ARecord: Boolean): Boolean;
  begin
    if not Odd(APage) then
    begin
      if Secs[Cur].Odd.Known then
        Exit(LooksEqual(Secs[Cur].Odd, ALook));
      if ARecord then
        Secs[Cur].Odd := ALook;
    end
    else
    begin
      if Secs[Cur].Even.Known then
        Exit(LooksEqual(Secs[Cur].Even, ALook));
      if ARecord then
        Secs[Cur].Even := ALook;
    end;
    Result := True;
  end;

  { Starts the section's looks at its first page: with a suppress code the
    page's own look is the first-page look, and the parity takes the look
    it would have but for the code. }
  procedure FirstPageLook(APage: Integer);
  var
    Own: TPageLook;
  begin
    Own := PageLook(L, APage);
    if L.PageSuppress(APage) <> [] then
    begin
      Fits(APage, PageLook(L, APage, True), True);
      if not LooksEqual(Own, PageLook(L, APage, True)) then
      begin
        Secs[Cur].HasFirst := True;
        Secs[Cur].First := Own;
      end;
    end
    else
      Fits(APage, Own, True);
  end;

begin
  Result := nil;
  Secs := nil;
  if (not HasPageDesign(Doc)) or Doc.Sheet.Active then
    Exit;
  Provider := TPdfFontProvider.Create;
  Measurer := TPdfMeasurer.Create(Provider);
  L := TDocumentLayout.Create(Doc, Measurer, 0, 0);
  try
    L.UsePageSetup := True;
    L.UnitsPerPoint := 1;
    L.Build;
    N := L.PageCount;
    if N < 1 then
      Exit;
    { The paragraph that begins each page, if one does. }
    Anchor := nil;
    SetLength(Anchor, N);
    for Pg := 0 to N - 1 do
      Anchor[Pg] := -1;
    for I := 0 to L.ParagraphCount - 1 do
    begin
      Para := L.Paragraphs[I];
      if Length(Para.Lines) = 0 then
        Continue;
      Pg := Para.Lines[0].Page;
      if (Pg < 0) or (Pg >= N) or (Anchor[Pg] >= 0) then
        Continue;
      if (I = 0) or (Length(L.Paragraphs[I - 1].Lines) = 0) or
        (L.Paragraphs[I - 1].Lines[High(L.Paragraphs[I - 1].Lines)].Page < Pg) then
        Anchor[Pg] := I;
    end;
    Anchor[0] := 0;

    Info := L.PageNumInfo(0);
    NewSection(0, Info, 1);
    FirstPageLook(0);
    Pending := False;
    for Pg := 1 to N - 1 do
    begin
      Info := L.PageNumInfo(Pg);
      Look := PageLook(L, Pg);
      Expected := FirstNumber + (Pg - Secs[Cur].FirstPage);
      Change := Pending or (Info.Style <> Secs[Cur].Style) or (Info.Number <> Expected) or
        not Fits(Pg, Look, False);
      if Change then
      begin
        if Anchor[Pg] >= 0 then
        begin
          NewSection(Pg, Info, Expected);
          FirstPageLook(Pg);
          Pending := False;
        end
        else
          Pending := True;     { the page begins inside a paragraph: wait }
      end
      else
        Fits(Pg, Look, True);
    end;
    { A section that only ever had even pages (it cannot: it starts on a
      page of either parity, and the next page has the other) still needs
      an odd look. }
    for I := 0 to High(Secs) do
      if not Secs[I].Odd.Known then
      begin
        Secs[I].Odd := Secs[I].Even;
        Secs[I].Odd.Known := True;
      end;
    Result := Secs;
  finally
    L.Free;
    Measurer.Free;
    Provider.Free;
  end;
end;

function SameList(const A, B: THeaderFooterArray): Boolean;
var
  I: Integer;
begin
  if Length(A) <> Length(B) then
    Exit(False);
  for I := 0 to High(A) do
    if A[I] <> B[I] then
      Exit(False);
  Result := True;
end;

function LooksEqual(const A, B: TPageLook): Boolean;
begin
  Result := SameList(A.Headers, B.Headers) and SameList(A.Footers, B.Footers) and
    (A.NumPos = B.NumPos);
end;

function SectionOfParagraph(const S: TDesignSections; AParagraph: Integer): Integer;
var
  I: Integer;
begin
  Result := 0;
  for I := 0 to High(S) do
    if S[I].Paragraph <= AParagraph then
      Result := I;
end;

function StartsSection(const S: TDesignSections; AParagraph: Integer): Boolean;
var
  I: Integer;
begin
  for I := 1 to High(S) do
    if S[I].Paragraph = AParagraph then
      Exit(True);
  Result := False;
end;

function Swapped(const S: TDesignSection): Boolean;
begin
  Result := Odd(S.FirstNumber) <> Odd(S.FirstPage + 1);
end;

function EvenNumberLook(const S: TDesignSection): TPageLook;
begin
  if Swapped(S) then
    Result := S.Odd
  else
    Result := EvenLook(S);
end;

function OddNumberLook(const S: TDesignSection): TPageLook;
begin
  if Swapped(S) then
    Result := EvenLook(S)
  else
    Result := S.Odd;
end;

end.
