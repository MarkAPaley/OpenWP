unit TestTables;

{ Tables: [TBL DEF], [ROW], [CELL] and [TBL OFF] at the start of paragraphs.
  Layout numbers use the fixed measurer of TestLayout: a character is 10
  wide, a line 12 tall; cells have 6 units of padding at the sides and 3
  above and below the text. }

{$I defines.inc}

interface

uses
  Classes, SysUtils, fpcunit, testregistry, DocumentTokens,
  DocumentModel, Layout, Editor, RevealCodes, Serialization, DocPackage, OdfFormat,
  DocxFormat, DocxExport, WpdFormat, TestHelpers, TestLayout;

type
  TTableLayoutTests = class(TTestCase)
  private
    Doc: TDocument;
    M: TFixedMeasurer;
    L: TDocumentLayout;
    function Para(const AText: UnicodeString): TParagraph;
    procedure StartTable(P: TParagraph; const AWidths: array of Double;
      ALines: TCellSides = AllCellSides);
    procedure Code(P: TParagraph; ACode: TInlineElement);
    procedure Make(APageHeight: Double = 1000);
    function MatchesFreshLayout: Boolean;
    procedure TwoByTwo;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure CellsStandSideBySide;
    procedure LinesWrapAtTheCellWidth;
    procedure RowIsAsTallAsItsTallestCell;
    procedure TextAfterTheTableGoesBelowIt;
    procedure ParagraphWithoutCodesStaysInItsCell;
    procedure CellPastTheLastColumnStartsARow;
    procedure RowThatDoesNotFitMovesToTheNextPage;
    procedure RowsAreKeptWhole;
    procedure AllLinesRuleEveryCell;
    procedure CellsOwnLinesForACaption;
    procedure ClickPicksTheCell;
    procedure UpAndDownMoveByRow;
    procedure WithoutPagesCellsStillStandSideBySide;
    procedure EditsMatchAFreshLayout;
    procedure JoinedCellTakesTheColumns;
  end;

  TTableEditTests = class(TTestCase)
  private
    Doc: TDocument;
    Ed: TEditor;
    function Codes: UnicodeString;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure CreateTableSplitsAtTheCaret;
    procedure TypingGoesIntoTheCell;
    procedure TabMovesThroughTheCells;
    procedure TabInTheLastCellAddsARow;
    procedure ShiftTabGoesBack;
    procedure BackspaceAtACellStartJoinsNothing;
    procedure DeleteBeforeACellJoinsNothing;
    procedure EnterInACellStaysInIt;
    procedure UndoRemovesTheWholeTable;
    procedure InsertRowAboveTheFirstMovesTheDefinition;
    procedure DeleteFirstRowMovesTheDefinition;
    procedure DeletingTheLastRowDeletesTheTable;
    procedure InsertColumnSplitsTheWidth;
    procedure InsertColumnAtTheLeft;
    procedure DeleteFirstColumnKeepsTheRows;
    procedure CellLinesGoOnTheCellCode;
    procedure WidthsChangeTheDefinition;
    procedure NoTableInsideATable;
    procedure CodesSurviveTheFile;
    procedure TablesSurviveOpenDocument;
    procedure TablesSurviveWord;
    procedure TablesSurviveWordPerfect51;
    procedure OpenDocumentSpanningCell;
    procedure HeaderAndNoteTablesAreLaidOut;
    procedure HeaderAndNoteTablesGoToOpenDocument;
    procedure HeaderAndNoteTablesGoToWord;
    procedure JoinCellsKeepsTheirText;
    procedure JoinTheSelectedCells;
    procedure JoinAcrossRowsIsRefused;
    procedure SplitCellGivesTheColumnsBack;
    procedure ColumnsAroundAJoinedCell;
    procedure CellLinesKeepTheSpan;
    procedure JoinedCellsSurviveTheFormats;
  end;

implementation

{ TTableLayoutTests }

procedure TTableLayoutTests.SetUp;
begin
  Doc := TDocument.Create;
  M := TFixedMeasurer.Create;
  L := nil;
end;

procedure TTableLayoutTests.TearDown;
begin
  L.Free;
  M.Free;
  Doc.Free;
end;

function TTableLayoutTests.Para(const AText: UnicodeString): TParagraph;
begin
  if (Doc.ParagraphCount = 1) and (Doc.Paragraphs[0].Count = 0) then
    Result := Doc.Paragraphs[0]
  else
    Result := Doc.AppendParagraph;
  if AText <> '' then
    Doc.AppendText(Result, AText);
end;

procedure TTableLayoutTests.Code(P: TParagraph; ACode: TInlineElement);
var
  I: Integer;
begin
  for I := 0 to Doc.ParagraphCount - 1 do
    if Doc.Paragraphs[I] = P then
    begin
      { After the table codes already there, before the text. }
      Doc.InsertCode(Doc.SlotToPosition(I, P.Count - Ord((P.Count > 0) and
        (P[P.Count - 1].Kind = ikText))), ACode);
      Exit;
    end;
end;

procedure TTableLayoutTests.StartTable(P: TParagraph; const AWidths: array of Double;
  ALines: TCellSides);
begin
  Code(P, TTableDefElement.Create(MakeTableDef(AWidths, ALines)));
  Code(P, TTableRowElement.Create);
  Code(P, TTableCellElement.Create(False, []));
end;

procedure TTableLayoutTests.Make(APageHeight: Double);
begin
  L.Free;
  L := TDocumentLayout.Create(Doc, M, 210, 4);
  L.PageHeight := APageHeight;
  L.Build;
end;

function TTableLayoutTests.MatchesFreshLayout: Boolean;
var
  Fresh: TDocumentLayout;
begin
  Fresh := TDocumentLayout.Create(Doc, M, L.Width, L.ParagraphGap);
  try
    Fresh.PageHeight := L.PageHeight;
    Fresh.Build;
    Result := LayoutsEqual(L, Fresh);
  finally
    Fresh.Free;
  end;
end;

{ aaa / [table 100 100: bb | cc ; dd | ee] / ff }
procedure TTableLayoutTests.TwoByTwo;
var
  P: TParagraph;
begin
  Para('aaa');
  StartTable(Para('bb'), [100, 100]);
  Code(Para('cc'), TTableCellElement.Create(False, []));
  P := Para('dd');
  Code(P, TTableRowElement.Create);
  Code(P, TTableCellElement.Create(False, []));
  Code(Para('ee'), TTableCellElement.Create(False, []));
  Code(Para('ff'), TTableOffElement.Create);
end;

procedure TTableLayoutTests.CellsStandSideBySide;
begin
  TwoByTwo;
  Make;
  { aaa ends at 12, then the gap of 4 and 3 before the table: the row starts
    at 19, its text 3 lower. }
  AssertTrue('in a table', L.Paragraphs[1].InTable);
  AssertEquals('first cell X', 6.0, L.Paragraphs[1].Lines[0].X, 1e-9);
  AssertEquals('second cell X', 106.0, L.Paragraphs[2].Lines[0].X, 1e-9);
  AssertEquals('first cell Y', 22.0, L.Paragraphs[1].Lines[0].PageY, 1e-9);
  AssertEquals('second cell Y', 22.0, L.Paragraphs[2].Lines[0].PageY, 1e-9);
  AssertEquals('second column', 1, L.Paragraphs[2].TblCol);
  AssertTrue('row start', L.Paragraphs[3].TblRowStart);
  { The first row is 12 + 2 * 3 tall: the second starts at 37. }
  AssertEquals('second row Y', 40.0, L.Paragraphs[3].Lines[0].PageY, 1e-9);
  AssertEquals('second row, second cell X', 106.0, L.Paragraphs[4].Lines[0].X, 1e-9);
end;

procedure TTableLayoutTests.LinesWrapAtTheCellWidth;
begin
  Para('');
  StartTable(Doc.Paragraphs[0], [100, 100]);
  Doc.AppendText(Doc.Paragraphs[0], 'aaaa aaaa aaaa');   { 140: the cell's text is 88 wide }
  Make;
  AssertEquals('wrapped in the cell', 3, Length(L.Paragraphs[0].Lines));
  AssertEquals('line width', 88.0, L.Paragraphs[0].Lines[0].ColW, 1e-9);
  AssertEquals('line left', 6.0, L.Paragraphs[0].Lines[0].ColX, 1e-9);
end;

procedure TTableLayoutTests.RowIsAsTallAsItsTallestCell;
var
  P: TParagraph;
begin
  P := Para('');
  StartTable(P, [100, 100]);
  Doc.AppendText(P, 'aaaa aaaa aaaa');                  { three lines }
  Code(Para('cc'), TTableCellElement.Create(False, []));
  P := Para('dd');
  Code(P, TTableRowElement.Create);
  Make;
  AssertEquals('short cell at the top', 3.0, L.Paragraphs[1].Lines[0].PageY, 1e-9);
  { 3 * 12 + 2 * 3 = 42: the next row's text at 45. }
  AssertEquals('next row below the tallest cell', 45.0, L.Paragraphs[2].Lines[0].PageY, 1e-9);
end;

procedure TTableLayoutTests.TextAfterTheTableGoesBelowIt;
begin
  TwoByTwo;
  Make;
  { Rows 19..37 and 37..55, then 3 and the gap of 4. }
  AssertEquals('after the table', 62.0, L.Paragraphs[5].Lines[0].PageY, 1e-9);
  AssertFalse('not in the table', L.Paragraphs[5].InTable);
  AssertEquals('full width again', 0.0, L.Paragraphs[5].Lines[0].X, 1e-9);
end;

procedure TTableLayoutTests.ParagraphWithoutCodesStaysInItsCell;
begin
  StartTable(Para('a'), [100, 100]);
  Para('b');
  Code(Para('c'), TTableCellElement.Create(False, []));
  Make;
  AssertEquals('second paragraph in the first cell', 0, L.Paragraphs[1].TblCol);
  AssertFalse('it does not start a cell', L.Paragraphs[1].TblCellStart);
  AssertEquals('X', 6.0, L.Paragraphs[1].Lines[0].X, 1e-9);
  AssertEquals('below the first, with the gap', 19.0, L.Paragraphs[1].Lines[0].PageY, 1e-9);
  AssertEquals('next cell at the top of the row', 3.0, L.Paragraphs[2].Lines[0].PageY, 1e-9);
  AssertEquals('next cell X', 106.0, L.Paragraphs[2].Lines[0].X, 1e-9);
end;

procedure TTableLayoutTests.CellPastTheLastColumnStartsARow;
begin
  StartTable(Para('a'), [100, 100]);
  Code(Para('b'), TTableCellElement.Create(False, []));
  Code(Para('c'), TTableCellElement.Create(False, []));
  Make;
  AssertEquals('back to the first column', 0, L.Paragraphs[2].TblCol);
  AssertTrue('a new row', L.Paragraphs[2].TblRowStart);
  AssertEquals('below the first row', 21.0, L.Paragraphs[2].Lines[0].PageY, 1e-9);
end;

procedure TTableLayoutTests.RowThatDoesNotFitMovesToTheNextPage;
begin
  TwoByTwo;
  Make(50);
  { The second row would end at 55. }
  AssertEquals('first row on the first page', 0, L.Paragraphs[1].Lines[0].Page);
  AssertEquals('second row on the next page', 1, L.Paragraphs[3].Lines[0].Page);
  AssertEquals('both of its cells', 1, L.Paragraphs[4].Lines[0].Page);
  AssertEquals('at the top', 3.0, L.Paragraphs[4].Lines[0].PageY, 1e-9);
end;

procedure TTableLayoutTests.RowsAreKeptWhole;
var
  P: TParagraph;
begin
  Para('aaa');
  P := Para('');
  StartTable(P, [100, 100]);
  Doc.AppendText(P, 'aaaa aaaa aaaa');      { 3 lines: the row is 42 tall }
  Code(Para('c'), TTableCellElement.Create(False, []));
  Make(50);
  AssertEquals('the whole row moves', 1, L.Paragraphs[1].Lines[0].Page);
  AssertEquals('with all its lines', 1, L.Paragraphs[1].Lines[2].Page);
  AssertEquals('and its other cell', 1, L.Paragraphs[2].Lines[0].Page);
end;

procedure TTableLayoutTests.AllLinesRuleEveryCell;
var
  R: TRuleArray;
begin
  TwoByTwo;
  Make;
  R := L.PageRules(0);
  AssertEquals('4 sides of 4 cells', 16, Length(R));
  AssertEquals('top of the first cell', 19.0, R[0].Y1, 1e-9);
  AssertEquals('from the left', 0.0, R[0].X1, 1e-9);
  AssertEquals('to the right', 100.0, R[0].X2, 1e-9);
  AssertEquals('nothing on page 2', 0, Length(L.PageRules(1)));
end;

procedure TTableLayoutTests.CellsOwnLinesForACaption;
var
  R: TRuleArray;
begin
  { A pleading caption: no lines, except right and below the party names. }
  StartTable(Para('JOHN DOE'), [100, 100], []);
  Doc.RemoveElement(0, 2);
  Doc.InsertCode(Doc.SlotToPosition(0, 2), TTableCellElement.Create(True, [csRight, csBottom]));
  Code(Para('Case 1'), TTableCellElement.Create(False, []));
  Make;
  R := L.PageRules(0);
  AssertEquals('two lines', 2, Length(R));
  AssertEquals('below: Y', 18.0, R[0].Y1, 1e-9);
  AssertEquals('below: to X', 100.0, R[0].X2, 1e-9);
  AssertEquals('right: X', 100.0, R[1].X1, 1e-9);
  AssertEquals('right: from Y', 0.0, R[1].Y1, 1e-9);
  AssertEquals('right: to Y', 18.0, R[1].Y2, 1e-9);
end;

procedure TTableLayoutTests.ClickPicksTheCell;
var
  PI, LI: Integer;
begin
  TwoByTwo;
  Make;
  L.LineAtPoint(0, 150, 23, PI, LI);
  AssertEquals('second cell of the first row', 2, PI);
  L.LineAtPoint(0, 50, 43, PI, LI);
  AssertEquals('first cell of the second row', 3, PI);
  L.LineAtPoint(0, 50, 5, PI, LI);
  AssertEquals('above the table', 0, PI);
end;

procedure TTableLayoutTests.UpAndDownMoveByRow;
var
  PI, LI: Integer;
begin
  TwoByTwo;
  Make;
  AssertTrue('down from the second cell', L.TableVertical(2, 0, 1, PI, LI));
  AssertEquals('to the cell below it', 4, PI);
  AssertTrue('up from there', L.TableVertical(4, 0, -1, PI, LI));
  AssertEquals('back', 2, PI);
  AssertTrue('down from the last row', L.TableVertical(4, 0, 1, PI, LI));
  AssertEquals('below the table', 5, PI);
  AssertTrue('up from the first row', L.TableVertical(1, 0, -1, PI, LI));
  AssertEquals('above the table', 0, PI);
  AssertFalse('outside a table: the usual way', L.TableVertical(0, 0, 1, PI, LI));
end;

procedure TTableLayoutTests.WithoutPagesCellsStillStandSideBySide;
begin
  TwoByTwo;
  Make(0);
  AssertEquals('same line', L.Paragraphs[1].Lines[0].PageY, L.Paragraphs[2].Lines[0].PageY, 1e-9);
  AssertEquals('top follows the placement', L.Paragraphs[1].Top, L.Paragraphs[2].Top, 1e-9);
  AssertEquals('after the table', 62.0, L.Paragraphs[5].Top, 1e-9);
end;

procedure TTableLayoutTests.EditsMatchAFreshLayout;
var
  I: Integer;
begin
  TwoByTwo;
  Para('gg');
  Make(60);
  AssertTrue('first build', MatchesFreshLayout);
  for I := 0 to Doc.ParagraphCount - 1 do
  begin
    Doc.AppendText(Doc.Paragraphs[I], ' aaaa aaaa');
    L.Update;
    AssertTrue('after growing paragraph ' + IntToStr(I), MatchesFreshLayout);
  end;
  Doc.RemoveElement(3, 0);           { the second [ROW] }
  L.Update;
  AssertTrue('after removing a row code', MatchesFreshLayout);
  Doc.RemoveElement(5, 0);           { [TBL OFF] }
  L.Update;
  AssertTrue('after removing the table end', MatchesFreshLayout);
end;

procedure TTableLayoutTests.JoinedCellTakesTheColumns;
var
  R: TRuleArray;
begin
  { [CELL:SPAN 2] over three columns of 60, then one cell. }
  Code(Para('ab'), TTableDefElement.Create(MakeTableDef([60, 60, 60], AllCellSides)));
  Code(Doc.Paragraphs[0], TTableRowElement.Create);
  Code(Doc.Paragraphs[0], TTableCellElement.Create(False, [], 2));
  Code(Para('c'), TTableCellElement.Create(False, []));
  Code(Para('d'), TTableCellElement.Create(False, []));
  Make;
  AssertEquals('joined cell width', 108.0, L.Paragraphs[0].Lines[0].ColW, 1e-9);
  AssertEquals('span', 2, L.Paragraphs[0].TblSpan);
  AssertEquals('next cell in column 3', 2, L.Paragraphs[1].TblCol);
  AssertEquals('X of column 3', 126.0, L.Paragraphs[1].Lines[0].X, 1e-9);
  AssertTrue('then a new row', L.Paragraphs[2].TblRowStart);
  R := L.PageRules(0);
  { Row 1: two cells of 4 sides; row 2: three cells of 4. }
  AssertEquals('no line inside the joined cell', 20, Length(R));
  AssertEquals('its top runs across both columns', 120.0, R[0].X2, 1e-9);
end;

{ TTableEditTests }

procedure TTableEditTests.SetUp;
begin
  Doc := TDocument.Create;
  Doc.AppendText(Doc.Paragraphs[0], 'hello world');
  Ed := TEditor.Create(Doc);
end;

procedure TTableEditTests.TearDown;
begin
  Ed.Free;
  Doc.Free;
end;

function TTableEditTests.Codes: UnicodeString;
begin
  Result := RevealCodesText(Doc);
end;

procedure TTableEditTests.CreateTableSplitsAtTheCaret;
begin
  Ed.SetCaret(0, 6, False);
  Ed.InsertTable(2, 2, AllCellSides);
  AssertU('codes', 'hello [PARA]' + #10 +
    '[TBL DEF:3.25in 3.25in][ROW][CELL][PARA]' + #10 +
    '[CELL][PARA]' + #10 +
    '[ROW][CELL][PARA]' + #10 +
    '[CELL][PARA]' + #10 +
    '[TBL OFF]world[PARA]', Codes);
  AssertEquals('caret in the first cell', 1, Ed.Caret.Paragraph);
  AssertEquals('after its codes', 3, Ed.Caret.Slot);
  AssertTrue('in a table', Ed.InTableAtCaret);
end;

procedure TTableEditTests.TypingGoesIntoTheCell;
begin
  Ed.SetCaret(0, 0, False);
  Ed.InsertTable(2, 1, []);
  Ed.TypeText('x');
  Ed.SetCaretAtTextColumn(1, 0, False);      { column 0 of the second cell }
  Ed.TypeText('y');
  AssertU('codes', '[TBL DEF:3.25in 3.25in, LINES NONE][ROW][CELL]x[PARA]' + #10 +
    '[CELL]y[PARA]' + #10 + '[TBL OFF]hello world[PARA]', Codes);
end;

procedure TTableEditTests.TabMovesThroughTheCells;
begin
  Ed.InsertTable(2, 2, AllCellSides);
  AssertTrue('tab', Ed.MoveToCell(1));
  AssertEquals('second cell', 1, Ed.Caret.Paragraph);
  AssertEquals('after [CELL]', 1, Ed.Caret.Slot);
  Ed.MoveToCell(1);
  AssertEquals('next row', 2, Ed.Caret.Paragraph);
  AssertEquals('after [ROW][CELL]', 2, Ed.Caret.Slot);
  Ed.SetCaret(4, 3, False);
  AssertFalse('not in a table after it', Ed.MoveToCell(1));
end;

procedure TTableEditTests.TabInTheLastCellAddsARow;
begin
  Ed.SetCaret(0, 11, False);
  Ed.InsertTable(2, 1, AllCellSides);
  Ed.MoveToCell(1);
  Ed.MoveToCell(1);
  AssertEquals('two more paragraphs', 6, Doc.ParagraphCount);
  AssertEquals('caret in the new row', 3, Ed.Caret.Paragraph);
  AssertU('codes', 'hello world[PARA]' + #10 +
    '[TBL DEF:3.25in 3.25in][ROW][CELL][PARA]' + #10 + '[CELL][PARA]' + #10 +
    '[ROW][CELL][PARA]' + #10 + '[CELL][PARA]' + #10 + '[TBL OFF][PARA]', Codes);
end;

procedure TTableEditTests.ShiftTabGoesBack;
begin
  Ed.InsertTable(2, 2, AllCellSides);
  Ed.SetCaret(3, 1, False);
  Ed.MoveToCell(-1);
  AssertEquals('first cell of the row', 2, Ed.Caret.Paragraph);
  Ed.MoveToCell(-1);
  AssertEquals('last cell of the row above', 1, Ed.Caret.Paragraph);
  Ed.SetCaret(0, 3, False);
  Ed.MoveToCell(-1);
  AssertEquals('stays in the first cell', 0, Ed.Caret.Paragraph);
end;

procedure TTableEditTests.BackspaceAtACellStartJoinsNothing;
var
  Before: UnicodeString;
begin
  Ed.InsertTable(2, 1, AllCellSides);
  Before := Codes;
  Ed.SetCaretAtTextColumn(1, 0, False);
  Ed.DeleteBackward;
  AssertU('cell kept', Before, Codes);
  Ed.SetCaretAtTextColumn(2, 0, False);       { the text after the table }
  Ed.DeleteBackward;
  AssertU('table end kept', Before, Codes);
end;

procedure TTableEditTests.DeleteBeforeACellJoinsNothing;
var
  Before: UnicodeString;
begin
  Ed.InsertTable(2, 1, AllCellSides);
  Before := Codes;
  Ed.SetCaret(0, Doc.SlotCount(0), False);
  Ed.DeleteForward;
  AssertU('unchanged', Before, Codes);
end;

procedure TTableEditTests.EnterInACellStaysInIt;
var
  Map: TTableMap;
begin
  Ed.InsertTable(2, 1, AllCellSides);
  Ed.TypeText('ab');
  Ed.InsertParagraphBreak;
  Ed.TypeText('cd');
  AssertU('codes', '[TBL DEF:3.25in 3.25in][ROW][CELL]ab[PARA]' + #10 + 'cd[PARA]' + #10 +
    '[CELL][PARA]' + #10 + '[TBL OFF]hello world[PARA]', Codes);
  AssertTrue('map', Ed.TableMapAt(1, Map));
  AssertEquals('one row', 1, Length(Map.Rows));
  AssertEquals('first cell has two paragraphs', 1, Map.Rows[0].Cells[0].Last);
  AssertEquals('second cell', 2, Map.Rows[0].Cells[1].First);
  AssertEquals('after the table', 3, Map.EndPara);
end;

procedure TTableEditTests.UndoRemovesTheWholeTable;
var
  Before: UnicodeString;
begin
  Before := Codes;
  Ed.SetCaret(0, 6, False);
  Ed.InsertTable(3, 3, AllCellSides);
  Ed.Undo;
  AssertU('back as it was', Before, Codes);
  Ed.Redo;
  AssertEquals('again', 11, Doc.ParagraphCount);
end;

procedure TTableEditTests.InsertRowAboveTheFirstMovesTheDefinition;
begin
  Ed.InsertTable(2, 1, AllCellSides);
  Ed.TypeText('a');
  Ed.InsertTableRow(False);
  AssertU('codes', '[TBL DEF:3.25in 3.25in][ROW][CELL][PARA]' + #10 + '[CELL][PARA]' + #10 +
    '[ROW][CELL]a[PARA]' + #10 + '[CELL][PARA]' + #10 + '[TBL OFF]hello world[PARA]', Codes);
  AssertEquals('caret in the new row', 0, Ed.Caret.Paragraph);
end;

procedure TTableEditTests.DeleteFirstRowMovesTheDefinition;
begin
  Ed.InsertTable(2, 2, AllCellSides);
  Ed.SetCaret(2, 2, False);
  Ed.TypeText('a');
  Ed.SetCaret(0, 3, False);
  Ed.DeleteTableRow;
  AssertU('codes', '[TBL DEF:3.25in 3.25in][ROW][CELL]a[PARA]' + #10 + '[CELL][PARA]' + #10 +
    '[TBL OFF]hello world[PARA]', Codes);
end;

procedure TTableEditTests.DeletingTheLastRowDeletesTheTable;
begin
  Ed.SetCaret(0, 6, False);
  Ed.InsertTable(2, 1, AllCellSides);
  Ed.DeleteTableRow;
  AssertU('codes', 'hello [PARA]' + #10 + 'world[PARA]', Codes);
end;

procedure TTableEditTests.InsertColumnSplitsTheWidth;
begin
  Ed.InsertTable(2, 2, AllCellSides);
  Ed.SetCaret(3, 1, False);
  Ed.InsertTableColumn(True);
  AssertU('codes', '[TBL DEF:3.25in 1.625in 1.625in][ROW][CELL][PARA]' + #10 +
    '[CELL][PARA]' + #10 + '[CELL][PARA]' + #10 +
    '[ROW][CELL][PARA]' + #10 + '[CELL][PARA]' + #10 + '[CELL][PARA]' + #10 +
    '[TBL OFF]hello world[PARA]', Codes);
  AssertEquals('caret in the new cell', 5, Ed.Caret.Paragraph);
end;

procedure TTableEditTests.InsertColumnAtTheLeft;
begin
  Ed.InsertTable(2, 2, AllCellSides);
  Ed.TypeText('a');
  Ed.InsertTableColumn(False);
  AssertU('codes', '[TBL DEF:1.625in 1.625in 3.25in][ROW][CELL][PARA]' + #10 +
    '[CELL]a[PARA]' + #10 + '[CELL][PARA]' + #10 +
    '[ROW][CELL][PARA]' + #10 + '[CELL][PARA]' + #10 + '[CELL][PARA]' + #10 +
    '[TBL OFF]hello world[PARA]', Codes);
end;

procedure TTableEditTests.DeleteFirstColumnKeepsTheRows;
begin
  Ed.InsertTable(2, 2, AllCellSides);
  Ed.SetCaret(1, 1, False);
  Ed.TypeText('b');
  Ed.SetCaret(3, 1, False);
  Ed.TypeText('d');
  Ed.SetCaret(0, 3, False);
  Ed.DeleteTableColumn;
  AssertU('codes', '[TBL DEF:6.5in][ROW][CELL]b[PARA]' + #10 +
    '[ROW][CELL]d[PARA]' + #10 + '[TBL OFF]hello world[PARA]', Codes);
end;

procedure TTableEditTests.CellLinesGoOnTheCellCode;
var
  Own: Boolean;
  Sides: TCellSides;
begin
  Ed.InsertTable(2, 1, []);
  Ed.SetCellLines(True, [csRight, csBottom]);
  AssertU('codes', '[TBL DEF:3.25in 3.25in, LINES NONE][ROW][CELL:LINES R B][PARA]' + #10 +
    '[CELL][PARA]' + #10 + '[TBL OFF]hello world[PARA]', Codes);
  AssertTrue('read back', Ed.CellLinesAtCaret(Own, Sides));
  AssertTrue('own', Own);
  AssertTrue('sides', Sides = [csRight, csBottom]);
  Ed.SetCaret(1, 1, False);
  Ed.CellLinesAtCaret(Own, Sides);
  AssertFalse('the table''s', Own);
end;

procedure TTableEditTests.WidthsChangeTheDefinition;
begin
  Ed.InsertTable(2, 1, AllCellSides);
  Ed.SetTableDef(MakeTableDef([144, 72], []));
  AssertU('codes', '[TBL DEF:2in 1in, LINES NONE][ROW][CELL][PARA]',
    Copy(Codes, 1, Length('[TBL DEF:2in 1in, LINES NONE][ROW][CELL][PARA]')));
  try
    Ed.SetTableDef(MakeTableDef([144], []));
    Fail('a different number of columns');
  except
    on EDocumentError do ;
  end;
end;

procedure TTableEditTests.NoTableInsideATable;
begin
  Ed.InsertTable(2, 1, AllCellSides);
  try
    Ed.InsertTable(2, 1, AllCellSides);
    Fail('nested');
  except
    on EDocumentError do ;
  end;
end;

procedure TTableEditTests.CodesSurviveTheFile;
var
  M: TMemoryStream;
  D2: TDocument;
begin
  Ed.InsertTable(2, 1, []);
  Ed.SetCellLines(True, [csLeft, csTop]);
  M := TMemoryStream.Create;
  D2 := TDocument.Create;
  try
    SaveDocumentXml(Doc, M);
    M.Position := 0;
    LoadDocumentXml(D2, M);
    AssertU('same codes', Codes, RevealCodesText(D2));
  finally
    D2.Free;
    M.Free;
  end;
end;

{ A caption table and a grid table out to the format and back. }
procedure MakeTwoTables(Ed: TEditor);
begin
  Ed.SetCaret(0, 6, False);
  Ed.InsertTable(2, 1, []);
  Ed.SetTableDef(MakeTableDef([252, 216], []));
  Ed.SetCellLines(True, [csRight, csBottom]);
  Ed.TypeText('JOHN DOE,');
  Ed.InsertParagraphBreak;
  Ed.TypeText('Plaintiff.');
  Ed.MoveToCell(1);
  Ed.TypeText('Case No. 1');
  Ed.MoveDocumentEnd(False);
  Ed.InsertParagraphBreak;
  Ed.InsertTable(3, 2, AllCellSides);
  Ed.TypeText('a');
  Ed.MoveToCell(1);
  Ed.MoveToCell(1);
  Ed.TypeText('c');
end;

procedure TTableEditTests.TablesSurviveOpenDocument;
var
  Parts: TPackageParts;
  D2: TDocument;
begin
  MakeTwoTables(Ed);
  Parts := TPackageParts.Create;
  D2 := TDocument.Create;
  try
    BuildOdtParts(Doc, Parts);
    LoadDocumentFromOdtParts(D2, Parts);
    AssertU('same codes', Codes, RevealCodesText(D2));
  finally
    D2.Free;
    Parts.Free;
  end;
end;

procedure TTableEditTests.TablesSurviveWord;
var
  Parts: TPackageParts;
  D2: TDocument;
  S: UnicodeString;
begin
  MakeTwoTables(Ed);
  Parts := TPackageParts.Create;
  D2 := TDocument.Create;
  try
    BuildDocxParts(Doc, Parts);
    LoadDocumentFromDocxParts(D2, Parts);
    { (The Word reader states the alignment of the first paragraph.) }
    S := RevealCodesText(D2);
    if Copy(S, 1, 12) = '[ALIGN:LEFT]' then
      Delete(S, 1, 12);
    AssertU('same codes', Codes, S);
  finally
    D2.Free;
    Parts.Free;
  end;
end;

procedure TTableEditTests.TablesSurviveWordPerfect51;
var
  M: TMemoryStream;
  D2: TDocument;
  Expected: UnicodeString;
begin
  MakeTwoTables(Ed);
  M := TMemoryStream.Create;
  D2 := TDocument.Create;
  try
    BuildWpdStream(Doc, M);
    M.Position := 0;
    LoadDocumentFromWpdStream(D2, M);
    { WordPerfect 5 cells come back with all lines (libwpd reads no line
      settings, so none are written). }
    Expected := UnicodeString(StringReplace(StringReplace(string(UTF8Encode(Codes)),
      ', LINES NONE', '', []), ':LINES R B', '', []));
    AssertU('same structure', Expected, RevealCodesText(D2));
  finally
    D2.Free;
    M.Free;
  end;
end;

{ A header holding a letterhead table and a footnote holding a 2 x 2 table. }
procedure MakeHeaderAndNoteTables(Doc: TDocument; Ed: TEditor);
var
  H, N: TDocument;
  E: TEditor;
begin
  H := NewContentDocument(Doc.Defaults);
  E := TEditor.Create(H);
  try
    E.InsertTable(2, 1, [csBottom]);
    E.TypeText('LAW OFFICE');
    E.MoveToCell(1);
    E.TypeText('Main Street');
  finally
    E.Free;
  end;
  Ed.SetCaret(0, 0, False);
  Ed.InsertCode(THeaderFooterElement.Create(hfHeaderA, hoEveryPage, H));
  N := NewContentDocument(Doc.Defaults);
  E := TEditor.Create(N);
  try
    E.TypeText('See:');
    E.InsertParagraphBreak;
    E.InsertTable(2, 2, AllCellSides, 454);
    E.TypeText('Year');
  finally
    E.Free;
  end;
  Ed.MoveDocumentEnd(False);
  Ed.InsertFootnote(N);
end;

function PartText(Parts: TPackageParts; const AName: string): string;
var
  M: TMemoryStream;
begin
  M := Parts.OpenPart(AName);
  try
    Result := '';
    SetLength(Result, M.Size);
    if M.Size > 0 then
      M.ReadBuffer(Result[1], M.Size);
  finally
    M.Free;
  end;
end;

procedure TTableEditTests.HeaderAndNoteTablesAreLaidOut;
var
  M: TFixedMeasurer;
  L: TDocumentLayout;
  Decor: TPageDecor;
  K, WithRules: Integer;
begin
  MakeHeaderAndNoteTables(Doc, Ed);
  M := TFixedMeasurer.Create;
  L := TDocumentLayout.Create(Doc, M, 0, 4);
  try
    L.UsePageSetup := True;
    L.Build;
    Decor := L.PageDecor(0);
    WithRules := 0;
    for K := 0 to High(Decor.Blocks) do
      if Length(Decor.Blocks[K].Layout.PageRules(0)) > 0 then
        Inc(WithRules);
    AssertEquals('header and note each have their lines', 2, WithRules);
  finally
    L.Free;
    M.Free;
  end;
end;

procedure TTableEditTests.HeaderAndNoteTablesGoToOpenDocument;
var
  Parts: TPackageParts;
  Styles, Content, Note: string;
begin
  MakeHeaderAndNoteTables(Doc, Ed);
  Parts := TPackageParts.Create;
  try
    BuildOdtParts(Doc, Parts);
    Styles := PartText(Parts, 'styles.xml');
    Content := PartText(Parts, 'content.xml');
    AssertTrue('header table in styles.xml', Pos('<style:header><table:table', Styles) > 0);
    AssertTrue('its styles there too', Pos('style:name="HCell1"', Styles) > 0);
    Note := Copy(Content, Pos('<text:note-body>', Content), MaxInt);
    Note := Copy(Note, 1, Pos('</text:note-body>', Note));
    AssertTrue('note table, in a frame for LibreOffice',
      Pos('<draw:text-box fo:min-height="0pt"><table:table', Note) > 0);
    AssertTrue('the frame style', Pos('style:name="TblFrame"', Content) > 0);
    AssertTrue('its parent', Pos('style:name="Frame"', Styles) > 0);
  finally
    Parts.Free;
  end;
end;

procedure TTableEditTests.HeaderAndNoteTablesGoToWord;
var
  Parts: TPackageParts;
  I: Integer;
  Header: string;
begin
  MakeHeaderAndNoteTables(Doc, Ed);
  Parts := TPackageParts.Create;
  try
    BuildDocxParts(Doc, Parts);
    Header := '';
    for I := 0 to Parts.Count - 1 do
      if Pos('word/header', Parts.Names[I]) = 1 then
        Header := Header + PartText(Parts, Parts.Names[I]);
    AssertTrue('header table', Pos('<w:tbl>', Header) > 0);
    AssertTrue('note table', Pos('<w:tbl>', PartText(Parts, 'word/footnotes.xml')) > 0);
    AssertEquals('no table in the body', 0,
      Pos('<w:tbl>', PartText(Parts, 'word/document.xml')));
  finally
    Parts.Free;
  end;
end;

procedure TTableEditTests.JoinCellsKeepsTheirText;
begin
  Ed.InsertTable(3, 1, AllCellSides);
  Ed.TypeText('a');
  Ed.MoveToCell(1);
  Ed.TypeText('b');
  Ed.SetCaret(0, 3, False);
  Ed.JoinCells;
  AssertU('codes', '[TBL DEF:2.167in 2.167in 2.167in][ROW][CELL:SPAN 2]a[PARA]' + #10 +
    'b[PARA]' + #10 + '[CELL][PARA]' + #10 + '[TBL OFF]hello world[PARA]', Codes);
  Ed.SetCaret(0, 3, False);
  Ed.JoinCells;
  AssertU('the empty third cell adds no paragraph',
    '[TBL DEF:2.167in 2.167in 2.167in][ROW][CELL:SPAN 3]a[PARA]' + #10 +
    'b[PARA]' + #10 + '[TBL OFF]hello world[PARA]', Codes);
  Ed.Undo;
  Ed.Undo;
  AssertU('undone', '[TBL DEF:2.167in 2.167in 2.167in][ROW][CELL]a[PARA]' + #10 +
    '[CELL]b[PARA]' + #10 + '[CELL][PARA]' + #10 + '[TBL OFF]hello world[PARA]', Codes);
end;

procedure TTableEditTests.JoinTheSelectedCells;
begin
  Ed.InsertTable(3, 2, AllCellSides);
  Ed.SetCaret(3, 2, False);
  Ed.SetCaret(5, 1, True);         { second row, first to third cell }
  Ed.JoinCells;
  AssertU('second row joined', '[ROW][CELL:SPAN 3][PARA]',
    Copy(Codes, Pos(UnicodeString('[ROW][CELL:SPAN'), Codes), 24));
  AssertEquals('one paragraph fewer each', 5, Doc.ParagraphCount);
end;

procedure TTableEditTests.JoinAcrossRowsIsRefused;
begin
  Ed.InsertTable(2, 2, AllCellSides);
  Ed.SetCaret(0, 3, False);
  Ed.SetCaret(2, 2, True);
  try
    Ed.JoinCells;
    Fail('rows');
  except
    on EDocumentError do ;
  end;
  Ed.SetCaret(1, 1, False);
  try
    Ed.JoinCells;
    Fail('nothing to the right');
  except
    on EDocumentError do ;
  end;
end;

procedure TTableEditTests.SplitCellGivesTheColumnsBack;
begin
  Ed.InsertTable(3, 1, AllCellSides);
  Ed.TypeText('a');
  Ed.JoinCells;
  Ed.JoinCells;
  Ed.SplitCell;
  AssertU('codes', '[TBL DEF:2.167in 2.167in 2.167in][ROW][CELL]a[PARA]' + #10 +
    '[CELL][PARA]' + #10 + '[CELL][PARA]' + #10 + '[TBL OFF]hello world[PARA]', Codes);
  try
    Ed.SplitCell;
    Fail('not joined');
  except
    on EDocumentError do ;
  end;
end;

procedure TTableEditTests.ColumnsAroundAJoinedCell;
begin
  Ed.InsertTable(2, 2, AllCellSides);
  Ed.JoinCells;                    { first row: one cell over both columns }
  Ed.SetCaret(1, 2, False);        { second row, first cell }
  Ed.InsertTableColumn(True);
  AssertU('the joined cell takes the new column in',
    '[TBL DEF:1.625in 1.625in 3.25in][ROW][CELL:SPAN 3][PARA]' + #10 +
    '[ROW][CELL][PARA]' + #10 + '[CELL][PARA]' + #10 + '[CELL][PARA]' + #10 +
    '[TBL OFF]hello world[PARA]', Codes);
  Ed.DeleteTableColumn;
  AssertU('and gives it back', '[TBL DEF:3.25in 3.25in][ROW][CELL:SPAN 2][PARA]' + #10 +
    '[ROW][CELL][PARA]' + #10 + '[CELL][PARA]' + #10 + '[TBL OFF]hello world[PARA]', Codes);
end;

procedure TTableEditTests.CellLinesKeepTheSpan;
begin
  Ed.InsertTable(2, 1, AllCellSides);
  Ed.JoinCells;
  Ed.SetCellLines(True, [csBottom]);
  AssertU('both', '[TBL DEF:3.25in 3.25in][ROW][CELL:SPAN 2, LINES B][PARA]',
    Copy(Codes, 1, Length('[TBL DEF:3.25in 3.25in][ROW][CELL:SPAN 2, LINES B][PARA]')));
end;

procedure TTableEditTests.JoinedCellsSurviveTheFormats;
var
  Parts: TPackageParts;
  M: TMemoryStream;
  D2: TDocument;
  S: UnicodeString;
begin
  Ed.InsertTable(3, 2, AllCellSides);
  Ed.TypeText('Title');
  Ed.JoinCells;
  Ed.JoinCells;
  Ed.MoveToCell(1);
  Ed.TypeText('a');
  Ed.MoveToCell(1);
  Ed.JoinCells;
  Ed.TypeText('bc');
  S := Codes;
  AssertTrue('made', Pos(UnicodeString('[CELL:SPAN 3]Title'), S) > 0);
  AssertTrue('made 2', Pos(UnicodeString('[CELL:SPAN 2]bc'), S) > 0);
  D2 := TDocument.Create;
  Parts := TPackageParts.Create;
  M := TMemoryStream.Create;
  try
    SaveDocumentXml(Doc, M);
    M.Position := 0;
    LoadDocumentXml(D2, M);
    AssertU('.owp', S, RevealCodesText(D2));
    BuildOdtParts(Doc, Parts);
    LoadDocumentFromOdtParts(D2, Parts);
    AssertU('ODT', S, RevealCodesText(D2));
    Parts.Free;
    Parts := TPackageParts.Create;
    BuildDocxParts(Doc, Parts);
    LoadDocumentFromDocxParts(D2, Parts);
    { (The Word reader states the first paragraph's alignment.) }
    AssertU('Word', S, UnicodeString(StringReplace(string(UTF8Encode(RevealCodesText(D2))),
      '[ALIGN:LEFT]', '', [])));
    M.Clear;
    BuildWpdStream(Doc, M);
    M.Position := 0;
    LoadDocumentFromWpdStream(D2, M);
    AssertU('WordPerfect 5.1', S, RevealCodesText(D2));
  finally
    M.Free;
    Parts.Free;
    D2.Free;
  end;
end;

procedure TTableEditTests.OpenDocumentSpanningCell;
var
  Parts: TPackageParts;
  M: TMemoryStream;
  X: UTF8String;
begin
  X := '<?xml version="1.0" encoding="UTF-8"?><office:document-content ' +
    'xmlns:office="urn:oasis:names:tc:opendocument:xmlns:office:1.0" ' +
    'xmlns:style="urn:oasis:names:tc:opendocument:xmlns:style:1.0" ' +
    'xmlns:text="urn:oasis:names:tc:opendocument:xmlns:text:1.0" ' +
    'xmlns:table="urn:oasis:names:tc:opendocument:xmlns:table:1.0" ' +
    'xmlns:fo="urn:oasis:names:tc:opendocument:xmlns:xsl-fo-compatible:1.0" office:version="1.2">' +
    '<office:automatic-styles>' +
    '<style:style style:name="C1" style:family="table-column"><style:table-column-properties style:column-width="1in"/></style:style>' +
    '<style:style style:name="Box" style:family="table-cell"><style:table-cell-properties fo:border="0.5pt solid #000000"/></style:style>' +
    '</office:automatic-styles><office:body><office:text>' +
    '<table:table><table:table-column table:style-name="C1" table:number-columns-repeated="2"/>' +
    '<table:table-row><table:table-cell table:style-name="Box" table:number-columns-spanned="2"><text:p>Title</text:p></table:table-cell>' +
    '<table:covered-table-cell/></table:table-row>' +
    '<table:table-row><table:table-cell table:style-name="Box"><text:p>a</text:p></table:table-cell>' +
    '<table:table-cell table:style-name="Box"/></table:table-row></table:table>' +
    '<text:p>after</text:p></office:text></office:body></office:document-content>';
  Parts := TPackageParts.Create;
  M := TMemoryStream.Create;
  try
    M.WriteBuffer(X[1], Length(X));
    M.Position := 0;
    Parts.SetPart('content.xml', M);
    M.Clear;
    X := 'application/vnd.oasis.opendocument.text';
    M.WriteBuffer(X[1], Length(X));
    M.Position := 0;
    Parts.SetPart('mimetype', M);
    LoadDocumentFromOdtParts(Doc, Parts);
    AssertU('codes', '[TBL DEF:1in 1in][ROW][CELL:SPAN 2]Title[PARA]' + #10 +
      '[ROW][CELL]a[PARA]' + #10 + '[CELL][PARA]' + #10 +
      '[TBL OFF]after[PARA]', Codes);
  finally
    M.Free;
    Parts.Free;
  end;
end;

initialization
  RegisterTest(TTableLayoutTests);
  RegisterTest(TTableEditTests);
end.
