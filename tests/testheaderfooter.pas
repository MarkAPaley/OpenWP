unit TestHeaderFooter;

{ Headers, footers, footnotes and page numbers: the model, saving, and how
  pages make room for them.  Pages are 100 wide and 100 high, lines 12 high
  (fixed measurer, 12 pt), a paragraph of K nine-letter words is K lines,
  and the gap between paragraphs is 4. }

{$I defines.inc}

interface

uses
  SysUtils, Classes, fpcunit, testregistry, DocumentTokens,
  DocumentModel, Layout, Serialization, WpImage, Editor, TestLayout, TestHelpers;

type
  THeaderFooterTests = class(TTestCase)
  private
    Doc: TDocument;
    M: TFixedMeasurer;
    L: TDocumentLayout;
    function Words(K: Integer): UnicodeString;
    function AddPara(K: Integer): TParagraph;
    function Content(const AText: UnicodeString): TDocument;
    procedure AddHeader(P: TParagraph; AWhich: THeaderFooterKind;
      AOcc: THFOccurrence; const AText: UnicodeString);
    procedure AddNote(P: TParagraph; const AText: UnicodeString);
    procedure AddEndnote(P: TParagraph; const AText: UnicodeString);
    function AllMarks: UnicodeString;
    procedure Make;
    function FirstY(APage: Integer): Double;
    function LinesOn(APage: Integer): Integer;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure HeaderTakesRoomOnEveryPage;
    procedure HeaderCodeAfterTextStartsOnTheNextPage;
    procedure OddEvenAndDiscontinue;
    procedure FooterTakesRoomAtTheFoot;
    procedure PageNumberInAHeaderShowsEachPage;
    procedure FootnotesAreNumberedInOrder;
    procedure FootnoteGoesToTheFootOfItsPage;
    procedure LineMovesWhenItsNoteDoesNotFit;
    procedure IncrementalLayoutMatchesAFreshOne;
    procedure CodesAreNeverRedundant;
    procedure SaveAndLoadKeepEverything;
    procedure ClonesAreIndependent;
    procedure EditorInsertsAndDeletesANoteWhole;
    procedure EditorFindsTheHeaderInForce;
    procedure SuppressHidesHeaderAndGivesItsRoom;
    procedure SuppressAfterTextIsForTheNextPage;
    procedure SuppressCodesSaveAndLoad;
    procedure EndnotesGoAfterTheText;
    procedure EndnotesFlowOntoNewPages;
    procedure EndnotePagesKeepTheHeaders;
    procedure EndnotesSaveLoadAndRenumber;
    procedure ALineOfOnlyAMarkHasHeight;
    procedure PlacementPrintsTheEndnotesSoFar;
    procedure PlacementCanRestartTheNumbers;
    procedure PlacementCodesSaveAndLoad;
    procedure NoteNumberStyles;
    procedure SeparatorOptionsPlaceTheLineAndNotes;
    procedure SeparatorSpacingMovesLines;
    procedure SeparatorSavesAndUndoes;
  end;

implementation

const
  Gap = 12;        { HFGapPt at one unit per point }

procedure THeaderFooterTests.SetUp;
begin
  Doc := TDocument.Create;
  M := TFixedMeasurer.Create;
  L := nil;
end;

procedure THeaderFooterTests.TearDown;
begin
  L.Free;
  M.Free;
  Doc.Free;
end;

function THeaderFooterTests.Words(K: Integer): UnicodeString;
var
  I: Integer;
begin
  Result := '';
  for I := 1 to K do
    if I < K then Result := Result + 'aaaaaaaaa ' else Result := Result + 'aaaaaaaaa';
end;

function THeaderFooterTests.AddPara(K: Integer): TParagraph;
begin
  if (Doc.ParagraphCount = 1) and (Doc.Paragraphs[0].Count = 0) then
    Result := Doc.Paragraphs[0]
  else
    Result := Doc.AppendParagraph;
  if K > 0 then
    Doc.AppendText(Result, Words(K));
end;

function THeaderFooterTests.Content(const AText: UnicodeString): TDocument;
begin
  Result := NewContentDocument(Doc.Defaults);
  if AText <> '' then
    Result.AppendText(Result.Paragraphs[0], AText);
end;

procedure THeaderFooterTests.AddHeader(P: TParagraph; AWhich: THeaderFooterKind;
  AOcc: THFOccurrence; const AText: UnicodeString);
begin
  Doc.AppendElement(P, THeaderFooterElement.Create(AWhich, AOcc, Content(AText)));
end;

procedure THeaderFooterTests.AddEndnote(P: TParagraph; const AText: UnicodeString);
begin
  Doc.AppendElement(P, TFootnoteElement.Create(Content(AText), True));
  Doc.AppendText(P, WideChar(ObjectCharacter));
end;

{ The marks of every note printed, page by page. }
function THeaderFooterTests.AllMarks: UnicodeString;
var
  Pg, K: Integer;
  D: TPageDecor;
begin
  Result := '';
  for Pg := 0 to L.PageCount - 1 do
  begin
    D := L.PageDecor(Pg);
    for K := 0 to High(D.Blocks) do
      if D.Blocks[K].Mark <> '' then
        Result := Result + D.Blocks[K].Mark + ' ';
  end;
end;

procedure THeaderFooterTests.AddNote(P: TParagraph; const AText: UnicodeString);
begin
  Doc.AppendElement(P, TFootnoteElement.Create(Content(AText)));
  Doc.AppendText(P, WideChar(ObjectCharacter));
end;

procedure THeaderFooterTests.Make;
begin
  L.Free;
  L := TDocumentLayout.Create(Doc, M, 100, 4);
  L.PageHeight := 100;
  L.Build;
end;

{ Top of the first line on a page. }
function THeaderFooterTests.FirstY(APage: Integer): Double;
var
  I, J: Integer;
begin
  for I := 0 to L.ParagraphCount - 1 do
    for J := 0 to High(L.Paragraphs[I].Lines) do
      if L.Paragraphs[I].Lines[J].Page = APage then
        Exit(L.Paragraphs[I].Lines[J].PageY);
  Result := -1;
end;

function THeaderFooterTests.LinesOn(APage: Integer): Integer;
var
  I, J: Integer;
begin
  Result := 0;
  for I := 0 to L.ParagraphCount - 1 do
    for J := 0 to High(L.Paragraphs[I].Lines) do
      if L.Paragraphs[I].Lines[J].Page = APage then
        Inc(Result);
end;

procedure THeaderFooterTests.HeaderTakesRoomOnEveryPage;
var
  P: TParagraph;
  D: TPageDecor;
begin
  P := AddPara(0);
  AddHeader(P, hfHeaderA, hoEveryPage, 'Head');
  Doc.AppendText(P, Words(20));
  Make;
  { One line of header (12) and the gap below it. }
  AssertEquals('page 1 text starts below the header', 12.0 + Gap, FirstY(0), 1e-6);
  AssertEquals('page 2 too', 12.0 + Gap, FirstY(1), 1e-6);
  { 100 - 24 leaves room for six lines. }
  AssertEquals('lines on page 1', 6, LinesOn(0));
  D := L.PageDecor(1);
  AssertEquals('one block', 1, Length(D.Blocks));
  AssertEquals('at the top', 0.0, D.Blocks[0].Y, 1e-6);
  AssertU('its text', 'Head', D.Blocks[0].Layout.Paragraphs[0].Lines[0].Fragments[0].Text);
  AssertFalse('no footer', D.HasFooter);
end;

procedure THeaderFooterTests.HeaderCodeAfterTextStartsOnTheNextPage;
var
  P: TParagraph;
begin
  AddPara(2);
  P := AddPara(0);
  AddHeader(P, hfHeaderA, hoEveryPage, 'Head');
  Doc.AppendText(P, Words(20));
  Make;
  AssertEquals('page 1 has no header', 0.0, FirstY(0), 1e-6);
  AssertEquals('page 2 has it', 12.0 + Gap, FirstY(1), 1e-6);
  AssertEquals('no block on page 1', 0, Length(L.PageDecor(0).Blocks));
  AssertEquals('a block on page 2', 1, Length(L.PageDecor(1).Blocks));
end;

procedure THeaderFooterTests.OddEvenAndDiscontinue;
var
  P: TParagraph;
begin
  P := AddPara(0);
  AddHeader(P, hfHeaderA, hoOddPages, 'Odd');
  AddHeader(P, hfHeaderB, hoEvenPages, 'Even');
  Doc.AppendText(P, Words(24));
  P := AddPara(0);
  AddHeader(P, hfHeaderA, hoDiscontinue, '');
  AddHeader(P, hfHeaderB, hoDiscontinue, '');
  Doc.AppendText(P, Words(30));
  Make;
  AssertU('page 1: header A', 'Odd',
    L.PageDecor(0).Blocks[0].Layout.Paragraphs[0].Lines[0].Fragments[0].Text);
  AssertU('page 2: header B', 'Even',
    L.PageDecor(1).Blocks[0].Layout.Paragraphs[0].Lines[0].Fragments[0].Text);
  AssertEquals('one header a page', 1, Length(L.PageDecor(2).Blocks));
  AssertEquals('none at the end', 0, Length(L.PageDecor(L.PageCount - 1).Blocks));
  AssertEquals('text at the top again', 0.0, FirstY(L.PageCount - 1), 1e-6);
end;

procedure THeaderFooterTests.FooterTakesRoomAtTheFoot;
var
  P: TParagraph;
  D: TPageDecor;
begin
  P := AddPara(0);
  AddHeader(P, hfFooterA, hoEveryPage, 'Foot');
  Doc.AppendText(P, Words(20));
  Make;
  AssertEquals('text still starts at the top', 0.0, FirstY(0), 1e-6);
  AssertEquals('six lines above the footer', 6, LinesOn(0));
  D := L.PageDecor(0);
  AssertTrue('footer', D.HasFooter);
  AssertEquals('at the foot', 100.0 - 12.0, D.Blocks[0].Y, 1e-6);
end;

procedure THeaderFooterTests.PageNumberInAHeaderShowsEachPage;
var
  P: TParagraph;
  C: TDocument;
  F: TLayoutFragment;
begin
  P := AddPara(0);
  C := Content('Page ');
  C.AppendElement(C.Paragraphs[0], TPageNumberElement.Create);
  C.AppendText(C.Paragraphs[0], WideChar(ObjectCharacter));
  Doc.AppendElement(P, THeaderFooterElement.Create(hfHeaderA, hoEveryPage, C));
  Doc.AppendText(P, Words(20));
  Make;
  F := L.PageDecor(2).Blocks[0].Layout.Paragraphs[0].Lines[0].Fragments[1];
  AssertU('page 3', '3', F.Mark);
  F := L.PageDecor(0).Blocks[0].Layout.Paragraphs[0].Lines[0].Fragments[1];
  AssertU('page 1', '1', F.Mark);
end;

procedure THeaderFooterTests.FootnotesAreNumberedInOrder;
var
  P: TParagraph;
  Fr: TLayoutFragment;
  Ln: TLayoutLine;
  I, Count: Integer;
  Marks: UnicodeString;
begin
  P := AddPara(1);
  AddNote(P, 'One');
  P := AddPara(1);
  AddNote(P, 'Two');
  Doc.AppendText(P, ' more');
  AddNote(P, 'Six');
  Make;
  Marks := '';
  Count := 0;
  for I := 0 to L.ParagraphCount - 1 do
    for Ln in L.Paragraphs[I].Lines do
      for Fr in Ln.Fragments do
        if Fr.Mark <> '' then
        begin
          Marks := Marks + Fr.Mark + ' ';
          Inc(Count);
        end;
  AssertEquals('three marks', 3, Count);
  AssertU('numbers', '1 2 3 ', Marks);
  AssertEquals('notes on page 1', 3, Length(L.PageDecor(0).Blocks));
  AssertTrue('separator', L.PageDecor(0).HasSeparator);
  AssertU('number drawn by the note', '2', L.PageDecor(0).Blocks[1].Mark);
end;

procedure THeaderFooterTests.FootnoteGoesToTheFootOfItsPage;
var
  P: TParagraph;
  D: TPageDecor;
begin
  P := AddPara(1);
  AddNote(P, 'Note');
  Make;
  D := L.PageDecor(0);
  AssertEquals('one note', 1, Length(D.Blocks));
  { Separator room 12, note 12, gap 4: 28 above the foot. }
  AssertEquals('separator', 100.0 - 28 + 6, D.SepY, 1e-6);
  AssertEquals('note', 100.0 - 28 + 12, D.Blocks[0].Y, 1e-6);
  AssertEquals('indented after its number', 14.0, D.Blocks[0].X, 1e-6);
end;

procedure THeaderFooterTests.LineMovesWhenItsNoteDoesNotFit;
var
  P: TParagraph;
begin
  { Five one-line paragraphs take 0..76; a sixth line at 80..92 would fit
    alone, but not with its note (28 more above the foot). }
  AddPara(1); AddPara(1); AddPara(1); AddPara(1); AddPara(1);
  P := AddPara(1);
  AddNote(P, 'Note');
  Make;
  AssertEquals('the line with the note moves', 1, L.Paragraphs[5].FirstPage);
  AssertEquals('and its note goes with it', 0, Length(L.PageDecor(0).Blocks));
  AssertEquals('note on page 2', 1, Length(L.PageDecor(1).Blocks));
end;

procedure THeaderFooterTests.IncrementalLayoutMatchesAFreshOne;
var
  P: TParagraph;
  I: Integer;
  Fresh: TDocumentLayout;
begin
  P := AddPara(0);
  AddHeader(P, hfHeaderA, hoEveryPage, 'Head');
  AddHeader(P, hfFooterA, hoOddPages, 'Foot');
  Doc.AppendText(P, Words(3));
  for I := 1 to 20 do
  begin
    P := AddPara(2);
    if I mod 3 = 0 then
      AddNote(P, 'Note ' + UnicodeString(IntToStr(I)));
  end;
  Make;
  { A note added near the start renumbers every later one. }
  P := Doc.Paragraphs[1];
  Doc.InsertCode(DocPos(1, 0, 0), TFootnoteElement.Create(Content('New')));
  Doc.InsertText(DocPos(1, 1, 0), WideChar(ObjectCharacter));
  L.Update;
  Fresh := TDocumentLayout.Create(Doc, M, 100, 4);
  try
    Fresh.PageHeight := 100;
    Fresh.Build;
    AssertTrue('same as a fresh layout', LayoutsEqual(L, Fresh));
  finally
    Fresh.Free;
  end;
  AssertTrue('paragraph untouched', P = Doc.Paragraphs[1]);
end;

procedure THeaderFooterTests.CodesAreNeverRedundant;
var
  P: TParagraph;
begin
  P := AddPara(1);
  AddHeader(P, hfHeaderA, hoEveryPage, 'Head');
  AddNote(P, 'Note');
  Doc.AppendElement(P, TPageNumberElement.Create);
  Doc.AppendText(P, WideChar(ObjectCharacter));
  AssertEquals('nothing removed', 0, Doc.Normalize);
  AssertEquals('all there', 6, P.Count);
end;

procedure THeaderFooterTests.SaveAndLoadKeepEverything;
var
  P: TParagraph;
  C: TDocument;
  S: TMemoryStream;
  B: TDocument;
  H: THeaderFooterElement;
begin
  P := AddPara(1);
  C := Content('Page ');
  C.AppendElement(C.Paragraphs[0], TToggleElement.Create(tgBold, True));
  C.AppendElement(C.Paragraphs[0], TPageNumberElement.Create);
  C.AppendText(C.Paragraphs[0], WideChar(ObjectCharacter));
  C.AppendText(C.AppendParagraph, 'Second line & <more>');
  Doc.AppendElement(P, THeaderFooterElement.Create(hfFooterB, hoEvenPages, C));
  AddNote(P, 'A note');
  AddHeader(P, hfHeaderA, hoDiscontinue, '');
  S := TMemoryStream.Create;
  B := TDocument.Create;
  try
    SaveDocumentXml(Doc, S);
    S.Position := 0;
    LoadDocumentXml(B, S);
    AssertTrue('same document', ContentsEqual(Doc, B));
    H := THeaderFooterElement(B.Paragraphs[0][1]);
    AssertTrue('footer B', H.Which = hfFooterB);
    AssertTrue('even pages', H.Occurrence = hoEvenPages);
    AssertEquals('two lines in the footer', 2, H.Content.ParagraphCount);
    AssertU('escaped text', 'Second line & <more>', H.Content.Paragraphs[1].PlainText);
    AssertTrue('note', B.Paragraphs[0][2].Kind = ikFootnote);
  finally
    B.Free;
    S.Free;
  end;
end;

{ [SUPPRESS: HEADER A, FOOTER A] at the start: page 1 prints neither and its
  text uses their room; page 2 has both.  Header B is not named and stays. }
procedure THeaderFooterTests.SuppressHidesHeaderAndGivesItsRoom;
var
  P: TParagraph;
  D: TPageDecor;
begin
  P := AddPara(0);
  AddHeader(P, hfHeaderA, hoEveryPage, 'Head');
  AddHeader(P, hfFooterA, hoEveryPage, 'Foot');
  Doc.AppendElement(P, TPageNumberingElement.CreateSuppress([spHeaderA, spFooterA]));
  Doc.AppendText(P, Words(30));
  Make;
  AssertEquals('page 1 text at the top', 0.0, FirstY(0), 1e-6);
  AssertEquals('page 1 is full: eight lines', 8, LinesOn(0));
  AssertEquals('no header or footer on page 1', 0, Length(L.PageDecor(0).Blocks));
  AssertEquals('none listed either', 0, Length(L.PageHeaderFooters(0, False)));
  AssertEquals('page 2 below the header', 12.0 + Gap, FirstY(1), 1e-6);
  D := L.PageDecor(1);
  AssertEquals('both on page 2', 2, Length(D.Blocks));
  AssertTrue('footer on page 2', D.HasFooter);
end;

{ A suppress code after text on its page is for the next page, as header
  codes are; the page number part hides only the number. }
procedure THeaderFooterTests.SuppressAfterTextIsForTheNextPage;
var
  P: TParagraph;
begin
  P := AddPara(0);
  AddHeader(P, hfHeaderA, hoEveryPage, 'Head');
  Doc.AppendElement(P, TPageNumberingElement.CreateFormat(ppBottomCenter, psArabic));
  Doc.AppendText(P, Words(2));
  P := AddPara(0);
  Doc.AppendElement(P, TPageNumberingElement.CreateSuppress(SuppressAll));
  Doc.AppendText(P, Words(30));
  Make;
  AssertEquals('page 1 keeps its header', 12.0 + Gap, FirstY(0), 1e-6);
  AssertFalse('page 1 keeps its number', L.PageNumInfo(0).Suppressed);
  AssertEquals('page 2: text at the top', 0.0, FirstY(1), 1e-6);
  AssertTrue('page 2: no number', L.PageNumInfo(1).Suppressed);
  AssertFalse('page 2: nothing drawn', L.PageDecor(1).HasNumber);
  AssertEquals('page 2 still counts', 2, L.PageNumInfo(1).Number);
  AssertEquals('page 3: back again', 12.0 + Gap, FirstY(2), 1e-6);
  AssertFalse('page 3: its number', L.PageNumInfo(2).Suppressed);
end;

procedure THeaderFooterTests.SuppressCodesSaveAndLoad;
var
  P: TParagraph;
  S: TMemoryStream;
  B: TDocument;
  T: string;
begin
  P := AddPara(1);
  Doc.AppendElement(P, TPageNumberingElement.CreateSuppress);
  Doc.AppendElement(P, TPageNumberingElement.CreateSuppress([spHeaderB, spPageNumber]));
  Doc.AppendElement(P, TPageNumberingElement.CreateSuppress(SuppressAll));
  AssertU('label of the number alone', 'SUPPRESS PAGE NUMBER', P[1].CodeLabel);
  AssertU('label of two', 'SUPPRESS: HEADER B, PAGE NUMBER', P[2].CodeLabel);
  AssertU('label of all', 'SUPPRESS: ALL', P[3].CodeLabel);
  S := TMemoryStream.Create;
  B := TDocument.Create;
  T := '';
  try
    SaveDocumentXml(Doc, S);
    SetLength(T, S.Size);
    Move(S.Memory^, T[1], S.Size);
    AssertTrue('the number alone as before', Pos('<pagenumbering suppress="true"/>', T) > 0);
    AssertTrue('parts by name', Pos('suppress="header-b page-number"', T) > 0);
    S.Position := 0;
    LoadDocumentXml(B, S);
    AssertTrue('same document', ContentsEqual(Doc, B));
    AssertTrue('all parts', TPageNumberingElement(B.Paragraphs[0][3]).Suppress = SuppressAll);
  finally
    B.Free;
    S.Free;
  end;
end;

{ Endnotes are numbered i, ii, iii on their own, take no room at the foot
  and are printed after the last line. }
procedure THeaderFooterTests.EndnotesGoAfterTheText;
var
  P: TParagraph;
  Fr: TLayoutFragment;
  Ln: TLayoutLine;
  I: Integer;
  Marks: UnicodeString;
  D: TPageDecor;
begin
  P := AddPara(0);
  Doc.AppendText(P, 'aaaa');
  AddEndnote(P, 'One');
  P := AddPara(0);
  Doc.AppendText(P, 'aaaa');
  AddEndnote(P, 'Two');
  AddNote(P, 'Foot');
  Make;
  Marks := '';
  for I := 0 to L.ParagraphCount - 1 do
    for Ln in L.Paragraphs[I].Lines do
      for Fr in Ln.Fragments do
        if Fr.Mark <> '' then
          Marks := Marks + Fr.Mark + ' ';
  AssertU('own numbers', 'i ii 1 ', Marks);
  AssertEquals('one page', 1, L.PageCount);
  D := L.PageDecor(0);
  AssertEquals('two endnotes and a footnote', 3, Length(D.Blocks));
  AssertU('first endnote', 'i', D.Blocks[0].Mark);
  AssertU('second', 'ii', D.Blocks[1].Mark);
  AssertU('the footnote', '1', D.Blocks[2].Mark);
  AssertTrue('after the text, with room', D.Blocks[0].Y >= 28 + 12 - 1e-6);
  AssertEquals('one under the other', 12.0 + 4, D.Blocks[1].Y - D.Blocks[0].Y, 1e-6);
  AssertTrue('above the footnote', D.Blocks[1].Y + 12 <= D.SepY);
end;

procedure THeaderFooterTests.EndnotesFlowOntoNewPages;
var
  P: TParagraph;
  I: Integer;
  D: TPageDecor;
begin
  { Six one-line paragraphs fill page 1; the first three hold a note each. }
  for I := 1 to 6 do
  begin
    P := AddPara(0);
    Doc.AppendText(P, 'aaaa');
    if I <= 3 then
      AddEndnote(P, 'Note');
  end;
  Doc.AppendElement(Doc.Paragraphs[0], TPageNumberingElement.CreateFormat(ppBottomCenter, psArabic));
  Make;
  AssertEquals('the text fills page 1', 6, LinesOn(0));
  AssertEquals('a page for the notes', 2, L.PageCount);
  AssertEquals('none on page 1', 0, Length(L.PageDecor(0).Blocks));
  D := L.PageDecor(1);
  AssertEquals('all three on page 2', 3, Length(D.Blocks));
  AssertEquals('from the top', 0.0, D.Blocks[0].Y, 1e-6);
  AssertU('in order', 'iii', D.Blocks[2].Mark);
  AssertEquals('page 2 is numbered', 2, L.PageNumInfo(1).Number);
  AssertTrue('and shows it', D.HasNumber);
end;

procedure THeaderFooterTests.EndnotePagesKeepTheHeaders;
var
  P: TParagraph;
  I: Integer;
  D: TPageDecor;
begin
  P := AddPara(0);
  AddHeader(P, hfHeaderA, hoEveryPage, 'Head');
  Doc.AppendText(P, Words(1));
  for I := 1 to 4 do
  begin
    P := AddPara(0);
    Doc.AppendText(P, 'aaaa');
    AddEndnote(P, 'Note');
  end;
  Make;
  AssertEquals('the text on page 1', 5, LinesOn(0));
  AssertEquals('the notes on page 2', 2, L.PageCount);
  D := L.PageDecor(1);
  AssertTrue('a header on the notes page', (Length(D.Blocks) > 0) and (D.Blocks[0].Mark = ''));
  AssertEquals('notes below it', 12.0 + Gap, D.Blocks[1].Y, 1e-6);
end;

procedure THeaderFooterTests.EndnotesSaveLoadAndRenumber;
var
  P: TParagraph;
  S: TMemoryStream;
  B: TDocument;
  Fresh: TDocumentLayout;
begin
  P := AddPara(1);
  AddEndnote(P, 'Late');
  AddNote(P, 'Foot');
  AssertU('label', 'ENDNOTE: "Late"', P[1].CodeLabel);
  S := TMemoryStream.Create;
  B := TDocument.Create;
  try
    SaveDocumentXml(Doc, S);
    S.Position := 0;
    LoadDocumentXml(B, S);
    AssertTrue('same document', ContentsEqual(Doc, B));
    AssertTrue('still an endnote', TFootnoteElement(B.Paragraphs[0][1]).Endnote);
    AssertFalse('and a footnote', TFootnoteElement(B.Paragraphs[0][3]).Endnote);
  finally
    B.Free;
    S.Free;
  end;
  { One put in front renumbers the other, as a fresh layout does. }
  Make;
  Doc.InsertCode(DocPos(0, 0, 0), TFootnoteElement.Create(Content('Early'), True));
  Doc.InsertText(DocPos(0, 1, 0), WideChar(ObjectCharacter));
  L.Update;
  Fresh := TDocumentLayout.Create(Doc, M, 100, 4);
  try
    Fresh.PageHeight := 100;
    Fresh.Build;
    AssertTrue('same as a fresh layout', LayoutsEqual(L, Fresh));
  finally
    Fresh.Free;
  end;
  AssertU('renumbered', 'ii', L.PageDecor(0).Blocks[1].Mark);
end;

{ A nine-letter word fills most of the 100-wide line, so the wider marks
  wrap onto lines of their own: those lines are as tall as text. }
procedure THeaderFooterTests.ALineOfOnlyAMarkHasHeight;
var
  P: TParagraph;
  I: Integer;
begin
  P := AddPara(1);
  AddEndnote(P, 'One');
  AddEndnote(P, 'Two');
  AddEndnote(P, 'Three');
  Make;
  AssertTrue('the marks wrapped', Length(L.Paragraphs[0].Lines) > 1);
  for I := 0 to High(L.Paragraphs[0].Lines) do
    AssertEquals('line ' + IntToStr(I), 12.0, L.Paragraphs[0].Lines[I].Height, 1e-6);
end;

{ Note i, then [Endnote Placement] in a paragraph of its own: i is printed
  after that paragraph and the text goes on below it; note ii, after the
  code, goes to the end. }
procedure THeaderFooterTests.PlacementPrintsTheEndnotesSoFar;
var
  P: TParagraph;
  D: TPageDecor;
begin
  P := AddPara(0);
  Doc.AppendText(P, 'aaaa');
  AddEndnote(P, 'One');
  P := AddPara(0);
  Doc.AppendText(P, 'here');
  Doc.AppendElement(P, TEndnotePlaceElement.Create(False));
  P := AddPara(0);
  Doc.AppendText(P, 'aaaa');
  AddEndnote(P, 'Two');
  Make;
  D := L.PageDecor(0);
  AssertU('first', 'i', D.Blocks[0].Mark);
  { Lines at 0 and 16, the paragraph ending at 32 with its gap; the note a
    blank line below. }
  AssertEquals('after the placement paragraph', 44.0, D.Blocks[0].Y, 1e-6);
  AssertEquals('the text goes on a blank line below it', 44.0 + 12 + 12,
    L.Paragraphs[2].Lines[0].PageY, 1e-6);
  AssertU('numbering goes on, the second at the end', 'i ii ', AllMarks);
  AssertEquals('the second after the text: a page of its own', 2, L.PageCount);
end;

procedure THeaderFooterTests.PlacementCanRestartTheNumbers;
var
  P: TParagraph;
  Fresh: TDocumentLayout;
  Marks: UnicodeString;
  Pg, K: Integer;
begin
  P := AddPara(0);
  Doc.AppendText(P, 'aaaa');
  AddEndnote(P, 'One');
  AddEndnote(P, 'Two');
  P := AddPara(0);
  Doc.AppendElement(P, TEndnotePlaceElement.Create(True));
  AddEndnote(P, 'Three');
  Make;
  AssertU('two, then restarted', 'i ii i ', AllMarks);
  { An endnote added in front renumbers only those before the code, and
    the reused placement paragraph prints them again. }
  Doc.InsertCode(DocPos(0, 0, 0), TFootnoteElement.Create(Content('Zero'), True));
  Doc.InsertText(DocPos(0, 1, 0), WideChar(ObjectCharacter));
  L.Update;
  Fresh := TDocumentLayout.Create(Doc, M, 100, 4);
  try
    Fresh.PageHeight := 100;
    Fresh.Build;
    AssertTrue('same as a fresh layout', LayoutsEqual(L, Fresh));
    AssertEquals('pages', Fresh.PageCount, L.PageCount);
    Marks := '';
    for Pg := 0 to L.PageCount - 1 do
    begin
      AssertEquals('notes on page ' + IntToStr(Pg), Length(Fresh.PageDecor(Pg).Blocks),
        Length(L.PageDecor(Pg).Blocks));
      for K := 0 to High(L.PageDecor(Pg).Blocks) do
      begin
        AssertEquals('placed alike', Fresh.PageDecor(Pg).Blocks[K].Y, L.PageDecor(Pg).Blocks[K].Y, 1e-6);
        Marks := Marks + L.PageDecor(Pg).Blocks[K].Mark + ' ';
      end;
    end;
  finally
    Fresh.Free;
  end;
  AssertU('three before the code, then restarted', 'i ii iii i ', Marks);
end;

procedure THeaderFooterTests.PlacementCodesSaveAndLoad;
var
  P: TParagraph;
  S: TMemoryStream;
  B: TDocument;
begin
  P := AddPara(1);
  Doc.AppendElement(P, TEndnotePlaceElement.Create(False));
  Doc.AppendElement(P, TEndnotePlaceElement.Create(True));
  AssertU('label', 'ENDNOTE PLACEMENT', P[1].CodeLabel);
  AssertU('label with restart', 'ENDNOTE PLACEMENT: RESTART NUMBERING', P[2].CodeLabel);
  S := TMemoryStream.Create;
  B := TDocument.Create;
  try
    SaveDocumentXml(Doc, S);
    S.Position := 0;
    LoadDocumentXml(B, S);
    AssertTrue('same document', ContentsEqual(Doc, B));
    AssertTrue('restart kept', TEndnotePlaceElement(B.Paragraphs[0][2]).Restart);
  finally
    B.Free;
    S.Free;
  end;
end;

{ The document says how notes are numbered: in the text, beside the notes,
  and on saving; a change re-lays the cached paragraphs. }
function StringOf(S: TMemoryStream): string;
begin
  Result := '';
  SetLength(Result, S.Size);
  if S.Size > 0 then
    Move(S.Memory^, Result[1], S.Size);
end;

procedure THeaderFooterTests.NoteNumberStyles;
var
  P: TParagraph;
  Marks: UnicodeString;
  K: Integer;
  S: TMemoryStream;
  B: TDocument;
begin
  P := AddPara(0);
  Doc.AppendText(P, 'aaaa');
  AddNote(P, 'Foot');
  AddEndnote(P, 'End');
  Make;
  AssertU('defaults (endnotes drawn first)', 'i 1 ', AllMarks);
  Doc.FootnoteStyle := psUpperRoman;
  Doc.EndnoteStyle := psLowerLetter;
  L.Update;
  AssertU('changed', 'a I ', AllMarks);
  Marks := '';
  for K := 0 to High(L.Paragraphs[0].Lines[0].Fragments) do
    Marks := Marks + L.Paragraphs[0].Lines[0].Fragments[K].Mark + ' ';
  AssertU('marks in the text', 'I a', Trim(Marks));
  S := TMemoryStream.Create;
  B := TDocument.Create;
  try
    SaveMetadataXml(Doc, S);
    S.Position := 0;
    LoadMetadataXml(B, S);
    AssertTrue('footnote style kept', B.FootnoteStyle = psUpperRoman);
    AssertTrue('endnote style kept', B.EndnoteStyle = psLowerLetter);
    { The defaults are not written. }
    Doc.FootnoteStyle := psArabic;
    Doc.EndnoteStyle := psLowerRoman;
    S.Clear;
    SaveMetadataXml(Doc, S);
    AssertEquals('nothing written', 0, Pos('numbers', StringOf(S)));
  finally
    B.Free;
    S.Free;
  end;
end;

procedure THeaderFooterTests.ClonesAreIndependent;
var
  F, G: TFootnoteElement;
begin
  F := TFootnoteElement.Create(Content('Original'));
  try
    G := TFootnoteElement(F.Clone);
    try
      AssertTrue('equal', ContentsEqual(F.Content, G.Content));
      G.Content.AppendText(G.Content.Paragraphs[0], ' changed');
      AssertU('the original is untouched', 'Original', F.Content.Paragraphs[0].PlainText);
      AssertEquals('same id', F.ID, G.ID);
    finally
      G.Free;
    end;
  finally
    F.Free;
  end;
end;

procedure THeaderFooterTests.EditorInsertsAndDeletesANoteWhole;
var
  Ed: TEditor;
  P, E: Integer;
begin
  Doc.AppendText(Doc.Paragraphs[0], 'Text');
  Ed := TEditor.Create(Doc);
  try
    Ed.SetCaret(0, 4, False);
    Ed.InsertFootnote(Content('Note'));
    AssertEquals('code and character', 3, Doc.Paragraphs[0].Count);
    AssertTrue('the code', Doc.Paragraphs[0][1].Kind = ikFootnote);
    AssertU('the character', WideChar(ObjectCharacter), TTextElement(Doc.Paragraphs[0][2]).Text);
    AssertTrue('found', Ed.FootnoteNearCaret(P, E));
    AssertEquals('element', 1, E);
    { Backspace after it removes both. }
    Ed.DeleteBackward;
    AssertU('gone', 'Text', Doc.Paragraphs[0].PlainText);
    AssertEquals('no code left', 1, Doc.Paragraphs[0].Count);
    AssertEquals('caret', 4, Ed.Caret.Slot);
    Ed.Undo;
    AssertEquals('undo brings both back', 3, Doc.Paragraphs[0].Count);
    { Delete in front of the code removes both too. }
    Ed.SetCaret(0, 4, False);
    Ed.DeleteForward;
    AssertEquals('gone again', 1, Doc.Paragraphs[0].Count);
    Ed.SetCaret(0, 2, False);
    Ed.InsertPageNumber;
    AssertTrue('page number code', Doc.Paragraphs[0][1].Kind = ikPageNumber);
  finally
    Ed.Free;
  end;
end;

procedure THeaderFooterTests.EditorFindsTheHeaderInForce;
var
  Ed: TEditor;
  P1, P2: TParagraph;
  P, E: Integer;
begin
  P1 := AddPara(1);
  AddHeader(P1, hfHeaderA, hoEveryPage, 'First');
  P2 := AddPara(1);
  AddHeader(P2, hfHeaderA, hoEveryPage, 'Second');
  Doc.AppendText(P2, 'x');
  AddPara(1);
  Ed := TEditor.Create(Doc);
  try
    Ed.SetCaret(2, 0, False);
    AssertTrue('found', Ed.FindHeaderFooter(hfHeaderA, P, E));
    AssertEquals('the later one', 1, P);
    Ed.SetCaret(0, 0, False);
    AssertTrue('found after', Ed.FindHeaderFooter(hfHeaderA, P, E));
    AssertEquals('the first one', 0, P);
    AssertFalse('no footer', Ed.FindHeaderFooter(hfFooterA, P, E));
  finally
    Ed.Free;
  end;
end;

{ Position, length, style, the space above and below, and between notes. }
procedure THeaderFooterTests.SeparatorOptionsPlaceTheLineAndNotes;
var
  P: TParagraph;
  D: TPageDecor;
  S: TNoteSeparator;
  R: TRuleArray;
begin
  P := AddPara(1);
  AddNote(P, 'One');
  AddNote(P, 'Two');
  S := DefaultNoteSeparator;
  S.Align := laCenter;
  S.Length := 40;
  S.Style := lnDouble;
  S.SpaceAbove := 10;
  S.SpaceBelow := 4;
  S.NoteSpacing := 8;
  Doc.NoteSeparator := S;
  Make;
  D := L.PageDecor(0);
  { Room 14, then two notes of 12, each followed by 8: 54 above the foot. }
  AssertEquals('line', 100.0 - 54 + 10, D.SepY, 1e-6);
  AssertEquals('centred', 30.0, D.SepX, 1e-6);
  AssertEquals('length', 40.0, D.SepW, 1e-6);
  AssertTrue('style', D.SepStyle = lnDouble);
  AssertEquals('as thick as a double line', 3.0, D.SepThickness, 1e-6);
  AssertEquals('first note', 100.0 - 54 + 14, D.Blocks[0].Y, 1e-6);
  AssertEquals('second note', 100.0 - 54 + 14 + 12 + 8, D.Blocks[1].Y, 1e-6);
  AssertEquals('the note knows its code', 0, D.Blocks[1].NotePara);
  AssertEquals('second of the paragraph', 1, D.Blocks[1].NoteIndex);
  R := SeparatorRules(D, 0);
  AssertEquals('one rule', 1, Length(R));
  AssertEquals('rule from', 30.0, R[0].X1, 1e-6);
  AssertEquals('rule to', 70.0, R[0].X2, 1e-6);
  S.Align := laRight;
  Doc.NoteSeparator := S;
  L.Update;
  AssertEquals('right', 60.0, L.PageDecor(0).SepX, 1e-6);
  S.Align := laFull;
  Doc.NoteSeparator := S;
  L.Update;
  AssertEquals('full: from the left', 0.0, L.PageDecor(0).SepX, 1e-6);
  AssertEquals('full: across', 100.0, L.PageDecor(0).SepW, 1e-6);
end;

{ Less room for the separator lets a line keep its note on the page, and
  an incremental update agrees with a fresh layout. }
procedure THeaderFooterTests.SeparatorSpacingMovesLines;
var
  P: TParagraph;
  S: TNoteSeparator;
  Fresh: TDocumentLayout;
begin
  { Four one-line paragraphs take 0..60; the fifth line, 64..76, does not
    fit with its note and the default room (28 more), but does with none
    (12 more). }
  AddPara(1); AddPara(1); AddPara(1); AddPara(1);
  P := AddPara(1);
  AddNote(P, 'Note');
  Make;
  AssertEquals('moves by default', 1, L.Paragraphs[4].FirstPage);
  S := DefaultNoteSeparator;
  S.SpaceAbove := 0;
  S.SpaceBelow := 0;
  S.NoteSpacing := 0;
  Doc.NoteSeparator := S;
  L.Update;
  AssertEquals('stays without the room', 0, L.Paragraphs[4].FirstPage);
  AssertEquals('note on page 1', 1, Length(L.PageDecor(0).Blocks));
  Fresh := TDocumentLayout.Create(Doc, M, 100, 4);
  try
    Fresh.PageHeight := 100;
    Fresh.Build;
    AssertTrue('as a fresh layout', LayoutsEqual(L, Fresh));
  finally
    Fresh.Free;
  end;
end;

procedure THeaderFooterTests.SeparatorSavesAndUndoes;
var
  S: TNoteSeparator;
  St: TMemoryStream;
  B: TDocument;
  Ed: TEditor;
begin
  S := DefaultNoteSeparator;
  S.Align := laRight;
  S.Length := 100;
  S.Style := lnThickThin;
  S.SpaceAbove := 3;
  S.SpaceBelow := 9.5;
  S.NoteSpacing := 0;
  St := TMemoryStream.Create;
  B := TDocument.Create;
  try
    SaveMetadataXml(Doc, St);
    AssertEquals('the default is not written', 0, Pos('footnote-separator', StringOf(St)));
    Doc.NoteSeparator := S;
    St.Clear;
    SaveMetadataXml(Doc, St);
    St.Position := 0;
    LoadMetadataXml(B, St);
    AssertTrue('kept', NoteSeparatorEqual(S, B.NoteSeparator));
  finally
    B.Free;
    St.Free;
  end;
  Doc.NoteSeparator := DefaultNoteSeparator;
  Ed := TEditor.Create(Doc);
  try
    Ed.SetNoteSeparator(S);
    AssertTrue('set', NoteSeparatorEqual(S, Doc.NoteSeparator));
    Ed.Undo;
    AssertTrue('undone', NoteSeparatorEqual(DefaultNoteSeparator, Doc.NoteSeparator));
    Ed.Redo;
    AssertTrue('redone', NoteSeparatorEqual(S, Doc.NoteSeparator));
  finally
    Ed.Free;
  end;
end;

initialization
  RegisterTest(THeaderFooterTests);

end.
