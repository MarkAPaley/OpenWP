unit TestFind;

{ Tests for word movement, word deletion, find and replace. }

{$I defines.inc}

interface

uses
  SysUtils, Classes, fpcunit, testregistry, DocumentTokens, Formatting,
  DocumentModel, EditCommands, Editor, TextSearch, TestHelpers;

type
  TFindTestCase = class(TTestCase)
  protected
    Doc: TDocument;
    Ed: TEditor;
    Opts: TFindOptions;
    procedure SetUp; override;
    procedure TearDown; override;
    procedure Load(const AText: UnicodeString);
  end;

  TTextSearchTests = class(TTestCase)
  published
    procedure ClassesOfCharacters;
    procedure WordStartsForwardAndBack;
    procedure FoldingKeepsLength;
    procedure FindsWithOptions;
  end;

  TWordMovementTests = class(TFindTestCase)
  published
    procedure CtrlRightGoesToNextWordStart;
    procedure CtrlLeftGoesToWordStart;
    procedure WordMovesCrossParagraphs;
    procedure ExtendSelectsWords;
    procedure DeleteWordBackwardAndForward;
    procedure DeleteWordKeepsCodesOutsideTheRange;
    procedure SelectWordAndParagraph;
    procedure SurrogatePairsAreOnePosition;
  end;

  TFindReplaceTests = class(TFindTestCase)
  published
    procedure FindSelectsTheMatchAndWraps;
    procedure FindBackward;
    procedure MatchCaseAndWholeWord;
    procedure FindAcrossParagraphs;
    procedure ReplaceCurrentThenNext;
    procedure ReplaceAllIsOneUndoStep;
    procedure ReplaceWithEmptyDeletes;
    procedure ReplacementKeepsTheFormatting;
    procedure NothingFoundChangesNothing;
  end;

implementation

procedure TFindTestCase.SetUp;
begin
  Doc := TDocument.Create;
  Ed := TEditor.Create(Doc);
  Opts.MatchCase := False;
  Opts.WholeWord := False;
end;

procedure TFindTestCase.TearDown;
begin
  Ed.Free;
  Doc.Free;
end;

procedure TFindTestCase.Load(const AText: UnicodeString);
begin
  Ed.TypeText(AText);
  Ed.MoveDocumentStart(False);
end;

{ ---- pure functions ---- }

procedure TTextSearchTests.ClassesOfCharacters;
begin
  AssertTrue(ClassOfCodePoint(Ord('a')) = ccWord);
  AssertTrue(ClassOfCodePoint(Ord('7')) = ccWord);
  AssertTrue(ClassOfCodePoint(Ord('_')) = ccWord);
  AssertTrue(ClassOfCodePoint(Ord(' ')) = ccSpace);
  AssertTrue(ClassOfCodePoint(Ord(',')) = ccOther);
  AssertTrue('accented letter', ClassOfCodePoint($E9) = ccWord);
  AssertTrue('Greek', ClassOfCodePoint($3B1) = ccWord);
  AssertTrue('Hebrew', ClassOfCodePoint($5D0) = ccWord);
  AssertTrue('CJK', ClassOfCodePoint($4E2D) = ccWord);
  AssertTrue('no-break space', ClassOfCodePoint($A0) = ccSpace);
  AssertTrue('em dash', ClassOfCodePoint($2014) = ccOther);
end;

procedure TTextSearchTests.WordStartsForwardAndBack;
var
  A: TCodePoints;
begin
  A := ToCodePoints('foo, bar  baz');
  AssertEquals(3, NextWordStart(A, 0));   { foo -> the comma }
  AssertEquals(5, NextWordStart(A, 3));   { , and the space -> bar }
  AssertEquals(10, NextWordStart(A, 5));
  AssertEquals(13, NextWordStart(A, 10));
  AssertEquals(13, NextWordStart(A, 13));
  AssertEquals(10, PreviousWordStart(A, 13));
  AssertEquals(5, PreviousWordStart(A, 10));
  AssertEquals(3, PreviousWordStart(A, 5));
  AssertEquals(0, PreviousWordStart(A, 3));
  AssertEquals(0, PreviousWordStart(A, 0));
end;

procedure TTextSearchTests.FoldingKeepsLength;
var
  H, N: TCodePoints;
  O: TFindOptions;
  At: Integer;
begin
  O.MatchCase := False;
  O.WholeWord := False;
  H := ToCodePoints('Stra' + UnicodeString(WideChar($DF)) + 'e CAF' + UnicodeString(WideChar($C9)));
  N := ToCodePoints('caf' + UnicodeString(WideChar($E9)));
  AssertTrue(FindInText(H, N, 0, False, O, At));
  AssertEquals(7, At);
  AssertEquals(Ord('c'), FoldCodePoint(Ord('C')));
  AssertEquals($E9, FoldCodePoint($C9));
end;

procedure TTextSearchTests.FindsWithOptions;
var
  H, N: TCodePoints;
  O: TFindOptions;
  At: Integer;
begin
  H := ToCodePoints('cat concat Cat');
  N := ToCodePoints('cat');
  O.MatchCase := True;
  O.WholeWord := False;
  AssertTrue(FindInText(H, N, 1, False, O, At));
  AssertEquals(7, At);
  O.MatchCase := False;
  O.WholeWord := True;
  AssertTrue(FindInText(H, N, 1, False, O, At));
  AssertEquals(11, At);
  AssertTrue(FindInText(H, N, 10, True, O, At));
  AssertEquals(0, At);
  AssertFalse(FindInText(H, ToCodePoints(''), 0, False, O, At));
end;

{ ---- words ---- }

procedure TWordMovementTests.CtrlRightGoesToNextWordStart;
begin
  Load('alpha beta  gamma');
  Ed.MoveWordRight(False);
  AssertEquals(6, Ed.TextColumnOf(Ed.Caret));
  Ed.MoveWordRight(False);
  AssertEquals(12, Ed.TextColumnOf(Ed.Caret));
  Ed.MoveWordRight(False);
  AssertEquals(17, Ed.TextColumnOf(Ed.Caret));
end;

procedure TWordMovementTests.CtrlLeftGoesToWordStart;
begin
  Load('alpha beta  gamma');
  Ed.MoveDocumentEnd(False);
  Ed.MoveWordLeft(False);
  AssertEquals(12, Ed.TextColumnOf(Ed.Caret));
  Ed.MoveWordLeft(False);
  AssertEquals(6, Ed.TextColumnOf(Ed.Caret));
  Ed.MoveWordLeft(False);
  AssertEquals(0, Ed.TextColumnOf(Ed.Caret));
end;

procedure TWordMovementTests.WordMovesCrossParagraphs;
begin
  Load('one two' + #10 + 'three');
  Ed.MoveWordRight(False);
  Ed.MoveWordRight(False);
  AssertEquals(0, Ed.Caret.Paragraph);
  AssertEquals(7, Ed.TextColumnOf(Ed.Caret));
  Ed.MoveWordRight(False);
  AssertEquals(1, Ed.Caret.Paragraph);
  AssertEquals(0, Ed.TextColumnOf(Ed.Caret));
  Ed.MoveWordLeft(False);
  AssertEquals(0, Ed.Caret.Paragraph);
  AssertEquals(7, Ed.TextColumnOf(Ed.Caret));
end;

procedure TWordMovementTests.ExtendSelectsWords;
begin
  Load('alpha beta gamma');
  Ed.MoveWordRight(True);
  Ed.MoveWordRight(True);
  AssertU('selection', 'alpha beta ', Ed.SelectedText);
end;

procedure TWordMovementTests.DeleteWordBackwardAndForward;
begin
  Load('alpha beta gamma');
  Ed.MoveDocumentEnd(False);
  Ed.DeleteWordBackward;
  AssertU('after ctrl+backspace', 'alpha beta ', Doc.Paragraphs[0].PlainText);
  Ed.DeleteWordBackward;
  AssertU('again', 'alpha ', Doc.Paragraphs[0].PlainText);
  Ed.MoveDocumentStart(False);
  Ed.DeleteWordForward;
  AssertU('after ctrl+delete', '', Doc.Paragraphs[0].PlainText);
  Ed.Undo;
  AssertU('undo', 'alpha ', Doc.Paragraphs[0].PlainText);
end;

procedure TWordMovementTests.DeleteWordKeepsCodesOutsideTheRange;
begin
  Load('one ');
  Ed.MoveDocumentEnd(False);
  Ed.ToggleBold;
  Ed.TypeText('two');
  Ed.MoveDocumentStart(False);
  Ed.DeleteWordForward;
  { "one " goes; the code that turns bold on before "two" stays. }
  AssertU('text', 'two', Doc.Paragraphs[0].PlainText);
  AssertTrue('the bold code is still there', Doc.Paragraphs[0].Count >= 2);
end;

procedure TWordMovementTests.SelectWordAndParagraph;
begin
  Load('alpha, beta' + #10 + 'second');
  Ed.SelectWordAt(0, 8);
  AssertU('word', 'beta', Ed.SelectedText);
  Ed.SelectWordAt(0, 5);
  AssertU('punctuation run', ',', Ed.SelectedText);
  Ed.SelectParagraphAt(1);
  AssertU('paragraph', 'second', Ed.SelectedText);
end;

procedure TWordMovementTests.SurrogatePairsAreOnePosition;
var
  Clef: UnicodeString;
begin
  Clef := UnicodeString(WideChar($D834)) + UnicodeString(WideChar($DD1E));
  Load('ab ' + Clef + Clef + ' cd');
  Ed.MoveWordRight(False);
  AssertEquals(3, Ed.TextColumnOf(Ed.Caret));
  Ed.MoveWordRight(False);
  AssertEquals(6, Ed.TextColumnOf(Ed.Caret));
  Ed.MoveWordLeft(False);
  AssertEquals(3, Ed.TextColumnOf(Ed.Caret));
end;

{ ---- find and replace ---- }

procedure TFindReplaceTests.FindSelectsTheMatchAndWraps;
begin
  Load('one two one two');
  AssertTrue(Ed.Find('two', Opts, False));
  AssertU('first', 'two', Ed.SelectedText);
  AssertEquals(7, Ed.TextColumnOf(Ed.Caret));
  AssertTrue(Ed.Find('two', Opts, False));
  AssertEquals(15, Ed.TextColumnOf(Ed.Caret));
  AssertTrue('wraps', Ed.Find('two', Opts, False));
  AssertEquals(7, Ed.TextColumnOf(Ed.Caret));
end;

procedure TFindReplaceTests.FindBackward;
begin
  Load('one two one two');
  Ed.MoveDocumentEnd(False);
  AssertTrue(Ed.Find('one', Opts, True));
  AssertEquals(11, Ed.TextColumnOf(Ed.Caret));
  AssertTrue(Ed.Find('one', Opts, True));
  AssertEquals(3, Ed.TextColumnOf(Ed.Caret));
  AssertTrue('wraps backward', Ed.Find('one', Opts, True));
  AssertEquals(11, Ed.TextColumnOf(Ed.Caret));
end;

procedure TFindReplaceTests.MatchCaseAndWholeWord;
begin
  Load('Cat concat cat');
  Opts.MatchCase := True;
  AssertTrue(Ed.Find('cat', Opts, False));
  AssertEquals(10, Ed.TextColumnOf(Ed.Caret));   { in "concat" }
  Opts.WholeWord := True;
  Ed.MoveDocumentStart(False);
  AssertTrue(Ed.Find('cat', Opts, False));
  AssertEquals(14, Ed.TextColumnOf(Ed.Caret));   { the last word }
  Opts.MatchCase := False;
  Ed.MoveDocumentStart(False);
  AssertTrue(Ed.Find('cat', Opts, False));
  AssertEquals(3, Ed.TextColumnOf(Ed.Caret));    { "Cat" }
end;

procedure TFindReplaceTests.FindAcrossParagraphs;
begin
  Load('first' + #10 + 'second' + #10 + 'third');
  AssertTrue(Ed.Find('third', Opts, False));
  AssertEquals(2, Ed.Caret.Paragraph);
  AssertTrue(Ed.Find('FIRST', Opts, False));
  AssertEquals(0, Ed.Caret.Paragraph);
end;

procedure TFindReplaceTests.ReplaceCurrentThenNext;
begin
  Load('a-b a-b a-b');
  AssertTrue(Ed.Find('a-b', Opts, False));
  AssertTrue(Ed.ReplaceCurrent('a-b', 'X', Opts));
  AssertU('first replaced, next selected', 'X a-b a-b', Doc.Paragraphs[0].PlainText);
  AssertU('next match is selected', 'a-b', Ed.SelectedText);
  { Nothing selected that matches: only finds. }
  Ed.MoveDocumentStart(False);
  AssertFalse(Ed.ReplaceCurrent('a-b', 'X', Opts));
  AssertU('unchanged', 'X a-b a-b', Doc.Paragraphs[0].PlainText);
end;

procedure TFindReplaceTests.ReplaceAllIsOneUndoStep;
begin
  Load('cat dog cat' + #10 + 'Cat bird');
  AssertEquals(3, Ed.ReplaceAll('cat', 'horse', Opts));
  AssertU('first', 'horse dog horse', Doc.Paragraphs[0].PlainText);
  AssertU('second', 'horse bird', Doc.Paragraphs[1].PlainText);
  Ed.Undo;
  AssertU('undone first', 'cat dog cat', Doc.Paragraphs[0].PlainText);
  AssertU('undone second', 'Cat bird', Doc.Paragraphs[1].PlainText);
  Ed.Redo;
  AssertU('redone', 'horse dog horse', Doc.Paragraphs[0].PlainText);
end;

procedure TFindReplaceTests.ReplaceWithEmptyDeletes;
begin
  Load('a, b, c');
  AssertEquals(2, Ed.ReplaceAll(', ', '', Opts));
  AssertU('text', 'abc', Doc.Paragraphs[0].PlainText);
end;

procedure TFindReplaceTests.ReplacementKeepsTheFormatting;
begin
  Load('plain ');
  Ed.MoveDocumentEnd(False);
  Ed.ToggleBold;
  Ed.TypeText('heavy');
  Ed.MoveDocumentStart(False);
  AssertEquals(1, Ed.ReplaceAll('heavy', 'strong', Opts));
  AssertU('text', 'plain strong', Doc.Paragraphs[0].PlainText);
  { The new word is still inside the bold span. }
  AssertTrue(Ed.Find('strong', Opts, False));
  AssertTrue(Ed.FormattingAtCaret.Bold);
end;

procedure TFindReplaceTests.NothingFoundChangesNothing;
begin
  Load('abc');
  AssertFalse(Ed.Find('zzz', Opts, False));
  AssertEquals(0, Ed.ReplaceAll('zzz', 'y', Opts));
  AssertFalse(Ed.Find('', Opts, False));
  AssertFalse(Ed.HasSelection);
  AssertU('same', 'abc', Doc.Paragraphs[0].PlainText);
end;

initialization
  RegisterTest(TTextSearchTests);
  RegisterTest(TWordMovementTests);
  RegisterTest(TFindReplaceTests);

end.
