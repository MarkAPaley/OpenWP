unit TestLists;

{ Tests for bulleted and numbered lists: the list code, numbering, layout,
  editor commands, saving and export. }

{$I defines.inc}

interface

uses
  SysUtils, Classes, fpcunit, testregistry, DocumentTokens, Formatting,
  DocumentModel, Editor, Layout, ListNumbering, DocPackage, TextFormat,
  DocxExport, DocxFormat, OdfFormat, TestHelpers, TestLayout;

type
  TListTests = class(TTestCase)
  private
    Doc: TDocument;
    Ed: TEditor;
    M: TFixedMeasurer;
    L: TDocumentLayout;
    procedure Lines(const ATexts: array of UnicodeString);
    procedure Make;
    function Marker(AParagraph: Integer): UnicodeString;
    function StyleOf(AParagraph: Integer): TListStyle;
    function LevelOf(AParagraph: Integer): Integer;
    function ListCodes(AParagraph: Integer): Integer;
    procedure SelectParagraphs(A, B: Integer);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure MarkerTextsByLevel;
    procedure ListCodeTextParses;
    procedure NumbersCountUpAndNest;
    procedure EndingAListResetsTheNumbers;
    procedure RestartNumber;
    procedure ItemsAreIndentedWithTheMarkerInFront;
    procedure RightToLeftItemsHaveTheMarkerOnTheRight;
    procedure WideMarkerPushesTheFirstLine;
    procedure IncrementalLayoutRenumbers;
    procedure ToggleOverASelection;
    procedure ToggleTwiceEndsTheList;
    procedure EnterContinuesTheList;
    procedure EnterInAnEmptyItemEndsTheList;
    procedure EnterInAnEmptyNestedItemMovesItOut;
    procedure TabChangesTheLevel;
    procedure BackspaceAtTheStartRemovesTheMarker;
    procedure SetListStartRestarts;
    procedure NormalizeKeepsARestart;
    procedure SavedAndLoaded;
    procedure PlainTextHasTheMarkers;
    procedure DocxAndOdtGetRealLists;
    procedure OutlineAndLegalSchemesInTheLayout;
    procedure LegalMarkerStartsAtTheLevel;
    procedure BodyTextKeepsTheNumbering;
    procedure BodyTextIsIndentedToItsLevel;
    procedure BodyTextCommandAndKeys;
    procedure SetListSchemeChangesTheWholeList;
    procedure NewItemsTakeTheSchemeInForce;
    procedure SchemesAndBodySavedAndExported;
  end;

implementation

procedure TListTests.SetUp;
begin
  Doc := TDocument.Create;
  Ed := TEditor.Create(Doc);
  M := TFixedMeasurer.Create;
  L := nil;
end;

procedure TListTests.TearDown;
begin
  L.Free;
  M.Free;
  Ed.Free;
  Doc.Free;
end;

procedure TListTests.Lines(const ATexts: array of UnicodeString);
var
  I: Integer;
  P: TParagraph;
begin
  for I := 0 to High(ATexts) do
  begin
    if I = 0 then
      P := Doc.Paragraphs[0]
    else
      P := Doc.AppendParagraph;
    if ATexts[I] <> '' then
      Doc.AppendText(P, ATexts[I]);
  end;
end;

procedure TListTests.Make;
begin
  if L = nil then
  begin
    L := TDocumentLayout.Create(Doc, M, 600, 0);
    L.Build;
  end
  else
    L.Update;
end;

function TListTests.Marker(AParagraph: Integer): UnicodeString;
begin
  Result := L.Paragraphs[AParagraph].Lines[0].Marker;
end;

function TListTests.StyleOf(AParagraph: Integer): TListStyle;
begin
  Result := Doc.GetFormattingAt(Doc.SlotToPosition(AParagraph,
    Doc.SlotCount(AParagraph))).ListStyle;
end;

function TListTests.LevelOf(AParagraph: Integer): Integer;
begin
  Result := Doc.GetFormattingAt(Doc.SlotToPosition(AParagraph,
    Doc.SlotCount(AParagraph))).ListLevel;
end;

function TListTests.ListCodes(AParagraph: Integer): Integer;
var
  I: Integer;
begin
  Result := 0;
  for I := 0 to Doc.Paragraphs[AParagraph].Count - 1 do
    if Doc.Paragraphs[AParagraph][I].Kind = ikList then
      Inc(Result);
end;

procedure TListTests.SelectParagraphs(A, B: Integer);
begin
  Ed.SetCaret(A, 0, False);
  Ed.SetCaret(B, Doc.SlotCount(B), True);
end;

function Ctr(const ANums: array of Integer): TListCounters;
var
  I: Integer;
begin
  ResetListCounters(Result);
  for I := 0 to High(ANums) do
    Result.N[I + 1] := ANums[I];
end;

procedure TListTests.MarkerTextsByLevel;
begin
  AssertU('bullet 1', UnicodeString(WideChar($2022)), ListMarkerText(lsBullet, nsParagraph, 1, Ctr([])));
  AssertU('bullet 2', UnicodeString(WideChar($25E6)), ListMarkerText(lsBullet, nsParagraph, 2, Ctr([])));
  AssertU('bullet 3', UnicodeString(WideChar($25AA)), ListMarkerText(lsBullet, nsParagraph, 3, Ctr([])));
  AssertU('bullet 4 is 1 again', UnicodeString(WideChar($2022)), ListMarkerText(lsBullet, nsLegal, 4, Ctr([])));
  AssertU('number', '12.', ListMarkerText(lsNumber, nsParagraph, 1, Ctr([12])));
  AssertU('letter', 'b.', ListMarkerText(lsNumber, nsParagraph, 2, Ctr([1, 2])));
  AssertU('letter after z', 'aa.', ListMarkerText(lsNumber, nsParagraph, 2, Ctr([1, 27])));
  AssertU('roman', 'iv.', ListMarkerText(lsNumber, nsParagraph, 3, Ctr([1, 1, 4])));
  AssertU('paragraph 4', '(3)', ListMarkerText(lsNumber, nsParagraph, 4, Ctr([1, 1, 1, 3])));
  AssertU('paragraph 6', '(xliv)', ListMarkerText(lsNumber, nsParagraph, 6, Ctr([1, 1, 1, 1, 1, 44])));
  AssertU('paragraph 8', 'b)', ListMarkerText(lsNumber, nsParagraph, 8, Ctr([1, 1, 1, 1, 1, 1, 1, 2])));
  AssertU('outline 1', 'IV.', ListMarkerText(lsNumber, nsOutline, 1, Ctr([4])));
  AssertU('outline 2', 'C.', ListMarkerText(lsNumber, nsOutline, 2, Ctr([1, 3])));
  AssertU('outline 3', '2.', ListMarkerText(lsNumber, nsOutline, 3, Ctr([1, 1, 2])));
  AssertU('outline 5', '(2)', ListMarkerText(lsNumber, nsOutline, 5, Ctr([1, 1, 1, 1, 2])));
  AssertU('outline 7', 'ii)', ListMarkerText(lsNumber, nsOutline, 7, Ctr([1, 1, 1, 1, 1, 1, 2])));
  AssertU('legal 1', '3', ListMarkerText(lsNumber, nsLegal, 1, Ctr([3])));
  AssertU('legal 3', '3.1.2', ListMarkerText(lsNumber, nsLegal, 3, Ctr([3, 1, 2])));
  AssertU('legal missing level', '1.1.2', ListMarkerText(lsNumber, nsLegal, 3, Ctr([0, 0, 2])));
  AssertU('none', '', ListMarkerText(lsNone, nsParagraph, 1, Ctr([1])));
  AssertU('body', '', ListMarkerText(lsBody, nsParagraph, 1, Ctr([1])));
end;

procedure TListTests.ListCodeTextParses;
var
  S: TListStyle;
  Lv, St: Integer;
  Sc: TNumberScheme;
  E: TListElement;
begin
  AssertTrue('bullet', TryParseListCode('bullet', S, Lv, St, Sc));
  AssertTrue('style', S = lsBullet);
  AssertEquals('default level', 1, Lv);
  AssertTrue('number 3 start 7', TryParseListCode(' Number 3  start 7 ', S, Lv, St, Sc));
  AssertTrue('number', S = lsNumber);
  AssertEquals('level', 3, Lv);
  AssertEquals('start', 7, St);
  AssertTrue('none', TryParseListCode('none', S, Lv, St, Sc));
  AssertTrue('none style', S = lsNone);
  AssertFalse('level 0', TryParseListCode('bullet 0', S, Lv, St, Sc));
  AssertFalse('level 10', TryParseListCode('bullet 10', S, Lv, St, Sc));
  AssertFalse('junk', TryParseListCode('square 1', S, Lv, St, Sc));
  AssertFalse('start without number', TryParseListCode('number 1 start', S, Lv, St, Sc));
  AssertFalse('none with level', TryParseListCode('none 2', S, Lv, St, Sc));
  AssertTrue('legal', TryParseListCode('number 2 legal start 3', S, Lv, St, Sc));
  AssertTrue('legal scheme', Sc = nsLegal);
  AssertEquals('legal start', 3, St);
  AssertTrue('outline', TryParseListCode('number outline', S, Lv, St, Sc));
  AssertTrue('outline scheme', Sc = nsOutline);
  AssertEquals('outline level', 1, Lv);
  AssertTrue('body', TryParseListCode('body 3', S, Lv, St, Sc));
  AssertTrue('body style', S = lsBody);
  AssertFalse('body has no scheme', TryParseListCode('body 3 legal', S, Lv, St, Sc));
  AssertFalse('bullet has no start', TryParseListCode('bullet 1 start 2', S, Lv, St, Sc));
  AssertU('text form', 'number 2 start 5', ListCodeText(lsNumber, 2, 5));
  AssertU('text form scheme', 'number 2 legal start 5', ListCodeText(lsNumber, 2, 5, nsLegal));
  AssertU('bullet drops scheme', 'bullet 2', ListCodeText(lsBullet, 2, 5, nsLegal));
  E := TListElement.Create(lsBullet, 1);
  try
    AssertU('label', 'LIST:BULLET 1', E.CodeLabel);
  finally
    E.Free;
  end;
end;

procedure TListTests.NumbersCountUpAndNest;
begin
  Lines(['one', 'two', 'two a', 'two b', 'two b i', 'three', 'dot', 'four']);
  Doc.InsertCode(Doc.SlotToPosition(0, 0), TListElement.Create(lsNumber, 1));
  Doc.InsertCode(Doc.SlotToPosition(2, 0), TListElement.Create(lsNumber, 2));
  Doc.InsertCode(Doc.SlotToPosition(4, 0), TListElement.Create(lsNumber, 3));
  Doc.InsertCode(Doc.SlotToPosition(5, 0), TListElement.Create(lsNumber, 1));
  Doc.InsertCode(Doc.SlotToPosition(6, 0), TListElement.Create(lsBullet, 2));
  Doc.InsertCode(Doc.SlotToPosition(7, 0), TListElement.Create(lsNumber, 1));
  Make;
  AssertU('1', '1.', Marker(0));
  AssertU('2', '2.', Marker(1));
  AssertU('a', 'a.', Marker(2));
  AssertU('b', 'b.', Marker(3));
  AssertU('i', 'i.', Marker(4));
  AssertU('3', '3.', Marker(5));
  AssertU('bullet inside', UnicodeString(WideChar($25E6)), Marker(6));
  AssertU('4 after the bullet', '4.', Marker(7));
end;

procedure TListTests.EndingAListResetsTheNumbers;
begin
  Lines(['one', 'two', 'plain', 'again']);
  Doc.InsertCode(Doc.SlotToPosition(0, 0), TListElement.Create(lsNumber, 1));
  Doc.InsertCode(Doc.SlotToPosition(2, 0), TListElement.Create(lsNone, 1));
  Doc.InsertCode(Doc.SlotToPosition(3, 0), TListElement.Create(lsNumber, 1));
  Make;
  AssertU('2', '2.', Marker(1));
  AssertU('plain', '', Marker(2));
  AssertU('starts again at 1', '1.', Marker(3));
  AssertEquals('plain paragraph not indented', 0.0, L.Paragraphs[2].Lines[0].X, 1e-6);
end;

procedure TListTests.RestartNumber;
begin
  Lines(['one', 'five', 'six']);
  Doc.InsertCode(Doc.SlotToPosition(0, 0), TListElement.Create(lsNumber, 1));
  Doc.InsertCode(Doc.SlotToPosition(1, 0), TListElement.Create(lsNumber, 1, 5));
  Make;
  AssertU('1', '1.', Marker(0));
  AssertU('5', '5.', Marker(1));
  AssertU('6', '6.', Marker(2));
end;

procedure TListTests.ItemsAreIndentedWithTheMarkerInFront;
var
  Ln: TLayoutLine;
begin
  { 12 pt text, 10 units a character: "1." is 20 wide. }
  Lines(['item', 'nested']);
  Doc.InsertCode(Doc.SlotToPosition(0, 0), TListElement.Create(lsNumber, 1));
  Doc.InsertCode(Doc.SlotToPosition(1, 0), TListElement.Create(lsBullet, 2));
  Make;
  Ln := L.Paragraphs[0].Lines[0];
  AssertEquals('marker at 0.25"', 18.0, Ln.MarkerX, 1e-6);
  { 18 + 20 + 4 = 42 is past the 36 of level 1, so the first line moves. }
  AssertEquals('text after the marker', 42.0, Ln.X, 1e-6);
  Ln := L.Paragraphs[1].Lines[0];
  AssertEquals('level 2 marker', 54.0, Ln.MarkerX, 1e-6);
  AssertEquals('level 2 text at 1"', 72.0, Ln.X, 1e-6);
  AssertU('font of the text', 'Times New Roman', Ln.MarkerFont.Family);
end;

procedure TListTests.RightToLeftItemsHaveTheMarkerOnTheRight;
var
  Ln: TLayoutLine;
begin
  Doc.AppendElement(Doc.Paragraphs[0], TDirectionElement.Create(tdRTL));
  Doc.AppendElement(Doc.Paragraphs[0], TListElement.Create(lsBullet, 1));
  Doc.AppendText(Doc.Paragraphs[0], HebrewHello);
  Make;
  Ln := L.Paragraphs[0].Lines[0];
  { width 600: the bullet (10 wide) ends 18 from the right edge. }
  AssertEquals('marker on the right', 600 - 18 - 10, Ln.MarkerX, 1e-6);
  AssertEquals('text ends at 36 from the right', 600 - 36.0,
    Ln.X + 10 * Length(HebrewHello), 1e-6);
end;

procedure TListTests.WideMarkerPushesTheFirstLine;
var
  Ln: TLayoutLine;
begin
  Lines(['x']);
  Doc.InsertCode(Doc.SlotToPosition(0, 0), TListElement.Create(lsNumber, 1, 1000));
  Make;
  Ln := L.Paragraphs[0].Lines[0];
  AssertU('marker', '1000.', Ln.Marker);
  AssertEquals('text after a 50 wide marker', 18 + 50 + 4.0, Ln.X, 1e-6);
end;

procedure TListTests.IncrementalLayoutRenumbers;
var
  Fresh: TDocumentLayout;
begin
  Lines(['one', 'two', 'three']);
  Ed.SetCaret(0, 0, False);
  Ed.SetCaret(2, Doc.SlotCount(2), True);
  Ed.ToggleList(lsNumber);
  Make;
  AssertU('3', '3.', Marker(2));
  Ed.SetCaret(0, Doc.SlotCount(0), False);
  Ed.InsertParagraphBreak;
  Ed.TypeText('one and a half');
  Make;
  AssertU('new item is 2', '2.', Marker(1));
  AssertU('last is now 4', '4.', Marker(3));
  Fresh := TDocumentLayout.Create(Doc, M, 600, 0);
  try
    Fresh.Build;
    AssertTrue('incremental equals fresh', LayoutsEqual(L, Fresh));
  finally
    Fresh.Free;
  end;
end;

procedure TListTests.ToggleOverASelection;
begin
  Lines(['before', 'a', 'b', 'c', 'after']);
  SelectParagraphs(1, 3);
  Ed.ToggleList(lsBullet);
  AssertTrue('before is no item', StyleOf(0) = lsNone);
  AssertTrue('a', StyleOf(1) = lsBullet);
  AssertTrue('b', StyleOf(2) = lsBullet);
  AssertTrue('c', StyleOf(3) = lsBullet);
  AssertTrue('after is no item', StyleOf(4) = lsNone);
  AssertEquals('one code at the start', 1, ListCodes(1));
  AssertEquals('none inside', 0, ListCodes(2));
  AssertEquals('restoring code after', 1, ListCodes(4));
  Ed.Undo;
  AssertTrue('undone', StyleOf(2) = lsNone);
  AssertEquals('no codes left', 0, ListCodes(1) + ListCodes(4));
end;

procedure TListTests.ToggleTwiceEndsTheList;
begin
  Lines(['a', 'b']);
  SelectParagraphs(0, 1);
  Ed.ToggleList(lsNumber);
  AssertTrue('numbered', StyleOf(1) = lsNumber);
  { The other style switches over; the same one again ends the list. }
  SelectParagraphs(0, 1);
  Ed.ToggleList(lsBullet);
  AssertTrue('bulleted', StyleOf(1) = lsBullet);
  SelectParagraphs(0, 1);
  Ed.ToggleList(lsBullet);
  AssertTrue('ended a', StyleOf(0) = lsNone);
  AssertTrue('ended b', StyleOf(1) = lsNone);
  Ed.NormalizeDocument;
  AssertEquals('nothing left over after normalizing', 0, ListCodes(0) + ListCodes(1));
end;

procedure TListTests.EnterContinuesTheList;
begin
  Lines(['a']);
  Ed.ToggleList(lsNumber);
  Ed.SetCaret(0, Doc.SlotCount(0), False);
  Ed.InsertParagraphBreak;
  Ed.TypeText('b');
  AssertEquals('two paragraphs', 2, Doc.ParagraphCount);
  AssertTrue('new paragraph is an item', StyleOf(1) = lsNumber);
  Make;
  AssertU('numbered 2', '2.', Marker(1));
end;

procedure TListTests.EnterInAnEmptyItemEndsTheList;
begin
  Lines(['a']);
  Ed.ToggleList(lsNumber);
  Ed.SetCaret(0, Doc.SlotCount(0), False);
  Ed.InsertParagraphBreak;
  AssertTrue('empty item', StyleOf(1) = lsNumber);
  Ed.InsertParagraphBreak;
  AssertEquals('no new paragraph', 2, Doc.ParagraphCount);
  AssertTrue('list ended', StyleOf(1) = lsNone);
  AssertTrue('first stays', StyleOf(0) = lsNumber);
end;

procedure TListTests.EnterInAnEmptyNestedItemMovesItOut;
begin
  Lines(['a', '']);
  Doc.InsertCode(Doc.SlotToPosition(0, 0), TListElement.Create(lsBullet, 1));
  Doc.InsertCode(Doc.SlotToPosition(1, 0), TListElement.Create(lsBullet, 2));
  Ed.SetCaret(1, Doc.SlotCount(1), False);
  Ed.InsertParagraphBreak;
  AssertEquals('no new paragraph', 2, Doc.ParagraphCount);
  AssertTrue('still a bullet', StyleOf(1) = lsBullet);
  AssertEquals('level 1', 1, LevelOf(1));
end;

procedure TListTests.TabChangesTheLevel;
begin
  Lines(['a', 'b', 'c']);
  SelectParagraphs(0, 2);
  Ed.ToggleList(lsNumber);
  Ed.SetCaret(1, 0, False);
  Ed.Mode := cmContent;
  Ed.SetCaretAtTextColumn(1, 0, False);
  AssertTrue('Tab applies at the start', Ed.ListLevelKeysApply);
  Ed.ChangeListLevel(1);
  AssertEquals('b nested', 2, LevelOf(1));
  AssertEquals('c stays', 1, LevelOf(2));
  AssertEquals('a stays', 1, LevelOf(0));
  Make;
  AssertU('b is a.', 'a.', Marker(1));
  AssertU('c is 2.', '2.', Marker(2));
  Ed.SetCaretAtTextColumn(1, 1, False);
  AssertFalse('not inside the text', Ed.ListLevelKeysApply);
  Ed.SetCaretAtTextColumn(1, 0, False);
  Ed.ChangeListLevel(-1);
  Ed.ChangeListLevel(-1);
  AssertEquals('not below 1', 1, LevelOf(1));
  Ed.SetCaretAtTextColumn(2, 0, False);
  Ed.ToggleList(lsNumber);
  AssertTrue('c ended', StyleOf(2) = lsNone);
  Ed.SetCaretAtTextColumn(2, 0, False);
  AssertFalse('not in a plain paragraph', Ed.ListLevelKeysApply);
end;

procedure TListTests.BackspaceAtTheStartRemovesTheMarker;
begin
  Lines(['a', 'b']);
  SelectParagraphs(0, 1);
  Ed.ToggleList(lsBullet);
  Ed.SetCaretAtTextColumn(1, 0, False);
  Ed.DeleteBackward;
  AssertEquals('not merged yet', 2, Doc.ParagraphCount);
  AssertTrue('b is no item', StyleOf(1) = lsNone);
  AssertTrue('a still is', StyleOf(0) = lsBullet);
  Ed.SetCaretAtTextColumn(1, 0, False);
  Ed.DeleteBackward;
  AssertEquals('merged now', 1, Doc.ParagraphCount);
  AssertU('text', 'ab', Doc.Paragraphs[0].PlainText);
  AssertTrue('merged keeps the bullet', StyleOf(0) = lsBullet);
end;

procedure TListTests.SetListStartRestarts;
begin
  Lines(['a', 'b', 'c']);
  SelectParagraphs(0, 2);
  Ed.ToggleList(lsNumber);
  Ed.SetCaret(1, 1, False);
  Ed.SetListStart(10);
  Make;
  AssertU('a', '1.', Marker(0));
  AssertU('b', '10.', Marker(1));
  AssertU('c', '11.', Marker(2));
  Ed.SetListStart(0);
  Make;
  AssertU('back to 2', '2.', Marker(1));
  Ed.Undo;
  Make;
  AssertU('undo gives 10 again', '10.', Marker(1));
end;

procedure TListTests.NormalizeKeepsARestart;
begin
  Lines(['a', 'b']);
  Doc.InsertCode(Doc.SlotToPosition(0, 0), TListElement.Create(lsNumber, 1));
  Doc.InsertCode(Doc.SlotToPosition(1, 0), TListElement.Create(lsNumber, 1, 4));
  Doc.InsertCode(Doc.SlotToPosition(1, 0), TListElement.Create(lsNumber, 1));
  AssertEquals('only the plain repeat goes', 1, Ed.NormalizeDocument);
  AssertEquals('restart kept', 1, ListCodes(1));
end;

procedure TListTests.SavedAndLoaded;
var
  Parts: TPackageParts;
  B: TDocument;
begin
  Lines(['a', 'b', 'c']);
  Doc.InsertCode(Doc.SlotToPosition(0, 0), TListElement.Create(lsNumber, 1));
  Doc.InsertCode(Doc.SlotToPosition(1, 0), TListElement.Create(lsBullet, 3, 0));
  Doc.InsertCode(Doc.SlotToPosition(2, 0), TListElement.Create(lsNumber, 2, 7));
  Parts := TPackageParts.Create;
  B := TDocument.Create;
  try
    BuildPackageParts(Doc, Parts);
    LoadDocumentFromParts(B, Parts);
    AssertTrue('same content', ContentsEqual(Doc, B));
  finally
    B.Free;
    Parts.Free;
  end;
end;

procedure TListTests.PlainTextHasTheMarkers;
begin
  Lines(['a', 'b', 'c', 'd']);
  Doc.InsertCode(Doc.SlotToPosition(0, 0), TListElement.Create(lsNumber, 1));
  Doc.InsertCode(Doc.SlotToPosition(1, 0), TListElement.Create(lsNumber, 2));
  Doc.InsertCode(Doc.SlotToPosition(2, 0), TListElement.Create(lsBullet, 1));
  Doc.InsertCode(Doc.SlotToPosition(3, 0), TListElement.Create(lsNone, 1));
  AssertU('text', '1. a' + #10 + '    a. b' + #10 + WideChar($2022) + ' c' + #10 + 'd' + #10,
    DocumentToText(Doc, #10));
end;

procedure TListTests.DocxAndOdtGetRealLists;
var
  Parts: TPackageParts;
  B: TDocument;
  Fmt: TFormattingState;
begin
  Lines(['first', 'second']);
  Doc.InsertCode(Doc.SlotToPosition(0, 0), TListElement.Create(lsNumber, 1));
  Parts := TPackageParts.Create;
  B := TDocument.Create;
  try
    BuildDocxParts(Doc, Parts);
    LoadDocumentFromDocxParts(B, Parts);
    { A real Word list: it comes back as list items, OpenWP indenting them. }
    AssertU('docx first', 'first', B.Paragraphs[0].PlainText);
    AssertU('docx second', 'second', B.Paragraphs[1].PlainText);
    Fmt := B.GetFormattingAt(B.SlotToPosition(1, B.SlotCount(1)));
    AssertTrue('docx item', (Fmt.ListStyle = lsNumber) and (Fmt.ListLevel = 1));
    AssertEquals('docx left indent', 0.0, Fmt.LeftIndent, 0.1);
  finally
    B.Free;
    Parts.Free;
  end;
  Parts := TPackageParts.Create;
  B := TDocument.Create;
  try
    BuildOdtParts(Doc, Parts);
    LoadDocumentFromOdtParts(B, Parts);
    AssertU('odt first', 'first', B.Paragraphs[0].PlainText);
    Fmt := B.GetFormattingAt(B.SlotToPosition(1, B.SlotCount(1)));
    AssertTrue('odt item', (Fmt.ListStyle = lsNumber) and (Fmt.ListLevel = 1));
    AssertEquals('odt left indent', 0.0, Fmt.LeftIndent, 0.1);
  finally
    B.Free;
    Parts.Free;
  end;
end;

procedure TListTests.OutlineAndLegalSchemesInTheLayout;
begin
  Lines(['one', 'one a', 'one a 1', 'two', 'two a']);
  Doc.InsertCode(Doc.SlotToPosition(0, 0), TListElement.Create(lsNumber, 1, 0, nsOutline));
  Doc.InsertCode(Doc.SlotToPosition(1, 0), TListElement.Create(lsNumber, 2, 0, nsOutline));
  Doc.InsertCode(Doc.SlotToPosition(2, 0), TListElement.Create(lsNumber, 3, 0, nsOutline));
  Doc.InsertCode(Doc.SlotToPosition(3, 0), TListElement.Create(lsNumber, 1, 0, nsOutline));
  Doc.InsertCode(Doc.SlotToPosition(4, 0), TListElement.Create(lsNumber, 2, 0, nsOutline));
  Make;
  AssertU('I.', 'I.', Marker(0));
  AssertU('A.', 'A.', Marker(1));
  AssertU('1.', '1.', Marker(2));
  AssertU('II.', 'II.', Marker(3));
  AssertU('A. again', 'A.', Marker(4));
  Ed.SetCaret(2, 0, False);
  AssertTrue('scheme set', Ed.SetListScheme(nsLegal));
  Make;
  AssertU('1', '1', Marker(0));
  AssertU('1.1', '1.1', Marker(1));
  AssertU('1.1.1', '1.1.1', Marker(2));
  AssertU('2', '2', Marker(3));
  AssertU('2.1', '2.1', Marker(4));
end;

procedure TListTests.LegalMarkerStartsAtTheLevel;
var
  Ln: TLayoutLine;
begin
  Lines(['a', 'b']);
  Doc.InsertCode(Doc.SlotToPosition(0, 0), TListElement.Create(lsNumber, 1, 0, nsLegal));
  Doc.InsertCode(Doc.SlotToPosition(1, 0), TListElement.Create(lsNumber, 2, 0, nsLegal));
  Make;
  Ln := L.Paragraphs[1].Lines[0];
  AssertEquals('marker at the level', 36.0, Ln.MarkerX, 1e-6);
  { "1.1" is 30 wide: 36 + 30 + 4 = 70 fits before the text at 72. }
  AssertEquals('text at its level', 72.0, Ln.X, 1e-6);
end;

procedure TListTests.BodyTextKeepsTheNumbering;
begin
  Lines(['one', 'about one', 'two', 'plain', 'again']);
  Doc.InsertCode(Doc.SlotToPosition(0, 0), TListElement.Create(lsNumber, 1));
  Doc.InsertCode(Doc.SlotToPosition(1, 0), TListElement.Create(lsBody, 1));
  Doc.InsertCode(Doc.SlotToPosition(2, 0), TListElement.Create(lsNumber, 1));
  Doc.InsertCode(Doc.SlotToPosition(3, 0), TListElement.Create(lsNone, 1));
  Doc.InsertCode(Doc.SlotToPosition(4, 0), TListElement.Create(lsNumber, 1));
  Make;
  AssertU('1', '1.', Marker(0));
  AssertU('body has no marker', '', Marker(1));
  AssertU('2 after the body text', '2.', Marker(2));
  AssertU('a plain paragraph still ends the list', '1.', Marker(4));
end;

procedure TListTests.BodyTextIsIndentedToItsLevel;
begin
  Lines(['item', 'body', 'deeper body']);
  Doc.InsertCode(Doc.SlotToPosition(0, 0), TListElement.Create(lsNumber, 1));
  Doc.InsertCode(Doc.SlotToPosition(1, 0), TIndentElement.Create(0, 0, 24));
  Doc.InsertCode(Doc.SlotToPosition(1, 0), TListElement.Create(lsBody, 1));
  Doc.InsertCode(Doc.SlotToPosition(2, 0), TListElement.Create(lsBody, 2));
  Doc.InsertCode(Doc.SlotToPosition(2, 0), TIndentElement.Create(0, 0, 0));
  Make;
  AssertEquals('body first line keeps its indent', 36 + 24.0, L.Paragraphs[1].Lines[0].X, 1e-6);
  AssertEquals('level 2 body', 72.0, L.Paragraphs[2].Lines[0].X, 1e-6);
end;

procedure TListTests.BodyTextCommandAndKeys;
begin
  Lines(['one', 'note', 'two']);
  SelectParagraphs(0, 2);
  Ed.ToggleList(lsNumber);
  Ed.SetCaret(1, 1, False);
  Ed.ToggleList(lsBody);
  AssertTrue('body', StyleOf(1) = lsBody);
  AssertTrue('two still numbered', StyleOf(2) = lsNumber);
  Make;
  AssertU('two is 2', '2.', Marker(2));
  { Enter continues body text, and an empty body paragraph is just a blank
    line: Enter again makes another one. }
  Ed.SetCaret(1, Doc.SlotCount(1), False);
  Ed.InsertParagraphBreak;
  AssertTrue('new body paragraph', StyleOf(2) = lsBody);
  Ed.InsertParagraphBreak;
  AssertEquals('blank lines allowed', 5, Doc.ParagraphCount);
  { Backspace at the start of body text joins paragraphs as usual. }
  Ed.SetCaretAtTextColumn(3, 0, False);
  Ed.DeleteBackward;
  AssertEquals('joined', 4, Doc.ParagraphCount);
  { Tab moves body text in, like an item. }
  Ed.SetCaretAtTextColumn(1, 0, False);
  AssertTrue('Tab applies', Ed.ListLevelKeysApply);
  Ed.ChangeListLevel(1);
  AssertEquals('body level 2', 2, LevelOf(1));
  AssertTrue('still body', StyleOf(1) = lsBody);
end;

procedure TListTests.SetListSchemeChangesTheWholeList;
var
  Depth: Integer;
begin
  Lines(['a', 'b', 'note', 'c', 'plain', 'other']);
  Doc.InsertCode(Doc.SlotToPosition(0, 0), TListElement.Create(lsNumber, 1));
  Doc.InsertCode(Doc.SlotToPosition(1, 0), TListElement.Create(lsNumber, 2));
  Doc.InsertCode(Doc.SlotToPosition(2, 0), TListElement.Create(lsBody, 2));
  Doc.InsertCode(Doc.SlotToPosition(3, 0), TListElement.Create(lsNumber, 1, 7));
  Doc.InsertCode(Doc.SlotToPosition(4, 0), TListElement.Create(lsNone, 1));
  Doc.InsertCode(Doc.SlotToPosition(5, 0), TListElement.Create(lsNumber, 1));
  Ed.SetCaret(2, 1, False);
  Depth := Ed.UndoDepth;
  AssertTrue('done', Ed.SetListScheme(nsOutline));
  AssertEquals('one undo step', Depth + 1, Ed.UndoDepth);
  Make;
  AssertU('a', 'I.', Marker(0));
  AssertU('b', 'A.', Marker(1));
  AssertU('restart kept', 'VII.', Marker(3));
  AssertU('the next list is not touched', '1.', Marker(5));
  Ed.SetCaret(4, 1, False);
  AssertFalse('not in a list', Ed.SetListScheme(nsLegal));
  Ed.Undo;
  Make;
  AssertU('undone', '1.', Marker(0));
end;

procedure TListTests.NewItemsTakeTheSchemeInForce;
begin
  Lines(['a', 'b', 'c']);
  Doc.InsertCode(Doc.SlotToPosition(0, 0), TListElement.Create(lsNumber, 1, 0, nsLegal));
  Doc.InsertCode(Doc.SlotToPosition(1, 0), TListElement.Create(lsBullet, 1));
  Ed.SetCaret(2, 1, False);
  Ed.ToggleList(lsNumber);
  Make;
  AssertU('bullet between', UnicodeString(WideChar($2022)), Marker(1));
  AssertU('still legal', '2', Marker(2));
end;

procedure TListTests.SchemesAndBodySavedAndExported;
var
  Parts: TPackageParts;
  B: TDocument;
begin
  Lines(['a', 'note', 'b']);
  Doc.InsertCode(Doc.SlotToPosition(0, 0), TListElement.Create(lsNumber, 1, 0, nsOutline));
  Doc.InsertCode(Doc.SlotToPosition(1, 0), TListElement.Create(lsBody, 1));
  Doc.InsertCode(Doc.SlotToPosition(2, 0), TListElement.Create(lsNumber, 2, 0, nsOutline));
  Parts := TPackageParts.Create;
  B := TDocument.Create;
  try
    BuildPackageParts(Doc, Parts);
    LoadDocumentFromParts(B, Parts);
    AssertTrue('same content', ContentsEqual(Doc, B));
  finally
    B.Free;
    Parts.Free;
  end;
  AssertU('text', 'I. a' + #10 + '    note' + #10 + '    A. b' + #10, DocumentToText(Doc, #10));
  Parts := TPackageParts.Create;
  B := TDocument.Create;
  try
    BuildDocxParts(Doc, Parts);
    LoadDocumentFromDocxParts(B, Parts);
    AssertU('docx body', 'note', B.Paragraphs[1].PlainText);
    AssertEquals('docx body indent', 36.0,
      B.GetFormattingAt(B.SlotToPosition(1, B.SlotCount(1))).LeftIndent, 0.1);
    AssertU('docx item', 'b', B.Paragraphs[2].PlainText);
    with B.GetFormattingAt(B.SlotToPosition(2, B.SlotCount(2))) do
      AssertTrue('docx item: outline, level 2', (ListStyle = lsNumber) and (ListLevel = 2) and
        (ListScheme = nsOutline));
  finally
    B.Free;
    Parts.Free;
  end;
end;

initialization
  RegisterTest(TListTests);
end.
