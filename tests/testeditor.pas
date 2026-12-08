unit TestEditor;

{ Tests for the editing controller: caret movement in both modes, typing,
  deletion, formatting, clipboard, and undo/redo (specification sections 8, 9). }

{$I defines.inc}

interface

uses
  SysUtils, Classes, fpcunit, testregistry, DocumentTokens, Formatting,
  DocumentModel, EditCommands, Editor, RevealCodes, TestHelpers;

type
  TEditorTestCase = class(TTestCase)
  protected
    Doc: TDocument;
    Ed: TEditor;
    procedure SetUp; override;
    procedure TearDown; override;
    function Reveal: UnicodeString;
    procedure AssertCaret(const AMessage: string; AParagraph, ASlot: Integer);
    { "ab" [BOLD ON] "cd":  items a b [BON] c d, slots 0..5 }
    procedure BuildAbCd;
  end;

  TMovementTests = class(TEditorTestCase)
  published
    procedure ContentModeHopsOverCodes;
    procedure ContentModeLeftStopsAfterCodes;
    procedure CodesModeStepsOverEveryCode;
    procedure MovementCrossesParagraphs;
    procedure CtrlUpAndDownMoveByParagraph;
    procedure CtrlUpSkipsCodesAtTheStart;
    procedure UpAndDownKeepTheGoalColumn;
    procedure ExtendingBuildsASelectionAndPlainMoveCollapsesIt;
  end;

  TTypingAndDeletingTests = class(TEditorTestCase)
  published
    procedure TypingInsertsAtTheCaret;
    procedure TypingReplacesTheSelection;
    procedure LineBreaksBecomeParagraphs;
    procedure ControlCharactersAreDropped;
    procedure BackspaceInContentModeLeavesCodesAlone;
    procedure BackspaceInCodesModeDeletesTheCode;
    procedure DeleteForwardInContentMode;
    procedure BackspaceAtParagraphStartMerges;
    procedure DeleteAtParagraphEndMerges;
    procedure DeleteSelectionRemovesCodesInside;
    procedure TypedAstralCharacterIsOneSlot;
  end;

  TFormattingCommandTests = class(TEditorTestCase)
  published
    procedure BoldOnSelection;
    procedure BoldWithoutSelectionInsertsPairWithCaretBetween;
    procedure ClosingCodeRestoresThePreviousState;
    procedure FontSizeOnSelection;
    procedure FormattingAtCaretReportsState;
    procedure ReplaceCodeChangesTheCodeInPlace;
    procedure ReplaceCodeRejectsText;
    procedure NormalizeIsOneUndoableStep;
    procedure PageBreakSplitsTheParagraphAndUndoes;
  end;

  TClipboardTests = class(TEditorTestCase)
  published
    procedure CopyAndPasteKeepsCodes;
    procedure CutRemovesAndPasteRestores;
    procedure MultiParagraphPaste;
    procedure ExternalTextIsTypedWhenItIsNotOurs;
  end;

  TUndoTests = class(TEditorTestCase)
  published
    procedure UndoAndRedoTyping;
    procedure TypingIsGroupedUntilTheCaretMoves;
    procedure UndoDeleteRestoresTextCodesAndIDs;
    procedure UndoFormattingIsOneStep;
    procedure UndoParagraphSplitAndMerge;
    procedure UndoPasteAndReplaceCode;
    procedure UndoRestoresCaretAndSelection;
    procedure NewEditClearsRedo;
    procedure RandomSessionUndoesAndRedoesEveryStep;
  private
    procedure RunRandomSession(ASeed: Integer);
  end;

  TReadOnlyTests = class(TEditorTestCase)
  private
    procedure AssertRefused(const ACommand: string);
  published
    procedure EveryChangeIsRefusedAndNothingChanges;
    procedure MovingSelectingAndCopyingStillWork;
    procedure UndoAndRedoDoNothing;
    procedure TurningItOffAllowsChangesAgain;
  end;

implementation

{ TEditorTestCase }

procedure TEditorTestCase.SetUp;
begin
  Doc := TDocument.Create;
  Ed := TEditor.Create(Doc);
end;

procedure TEditorTestCase.TearDown;
begin
  Ed.Free;
  Doc.Free;
end;

function TEditorTestCase.Reveal: UnicodeString;
begin
  Result := RevealCodesText(Doc);
end;

procedure TEditorTestCase.AssertCaret(const AMessage: string; AParagraph, ASlot: Integer);
begin
  AssertEquals(AMessage + ' paragraph', AParagraph, Ed.Caret.Paragraph);
  AssertEquals(AMessage + ' slot', ASlot, Ed.Caret.Slot);
end;

procedure TEditorTestCase.BuildAbCd;
begin
  Doc.AppendText(Doc.Paragraphs[0], 'ab');
  Doc.AppendElement(Doc.Paragraphs[0], ToggleOn(tgBold));
  Doc.AppendText(Doc.Paragraphs[0], 'cd');
end;

{ TMovementTests }

procedure TMovementTests.ContentModeHopsOverCodes;
begin
  BuildAbCd;
  Ed.Mode := cmContent;
  AssertCaret('start', 0, 0);
  Ed.MoveRight(False); AssertCaret('after a', 0, 1);
  Ed.MoveRight(False); AssertCaret('after b, before the code', 0, 2);
  Ed.MoveRight(False); AssertCaret('hops the code, after c', 0, 4);
  Ed.MoveRight(False); AssertCaret('after d', 0, 5);
  Ed.MoveRight(False); AssertCaret('document end stays', 0, 5);
end;

procedure TMovementTests.ContentModeLeftStopsAfterCodes;
begin
  BuildAbCd;
  Ed.Mode := cmContent;
  Ed.MoveDocumentEnd(False);
  Ed.MoveLeft(False); AssertCaret('before d', 0, 4);
  Ed.MoveLeft(False); AssertCaret('before c, after the code', 0, 3);
  Ed.MoveLeft(False); AssertCaret('hops the code, before b', 0, 1);
  Ed.MoveLeft(False); AssertCaret('before a', 0, 0);
  Ed.MoveLeft(False); AssertCaret('start stays', 0, 0);
end;

procedure TMovementTests.CodesModeStepsOverEveryCode;
var
  I: Integer;
begin
  BuildAbCd;
  Ed.Mode := cmCodes;
  for I := 1 to 5 do
  begin
    Ed.MoveRight(False);
    AssertCaret('right step', 0, I);
  end;
  for I := 4 downto 0 do
  begin
    Ed.MoveLeft(False);
    AssertCaret('left step', 0, I);
  end;
end;

procedure TMovementTests.MovementCrossesParagraphs;
begin
  Doc.AppendText(Doc.Paragraphs[0], 'ab');
  Doc.AppendText(Doc.AppendParagraph, 'cd');
  Ed.SetCaret(0, 2, False);
  Ed.MoveRight(False); AssertCaret('next paragraph start', 1, 0);
  Ed.MoveLeft(False); AssertCaret('back to previous end', 0, 2);
  Ed.Mode := cmCodes;
  Ed.MoveRight(False); AssertCaret('codes mode crosses too', 1, 0);
end;

procedure TMovementTests.CtrlUpAndDownMoveByParagraph;
var
  A, B: TCaretPos;
begin
  Doc.AppendText(Doc.Paragraphs[0], 'one');
  Doc.AppendText(Doc.AppendParagraph, 'two');
  Doc.AppendText(Doc.AppendParagraph, 'three');
  Ed.SetCaret(1, 2, False);
  Ed.MoveParagraphUp(False); AssertCaret('to the start of its own paragraph', 1, 0);
  Ed.MoveParagraphUp(False); AssertCaret('already there: the one before', 0, 0);
  Ed.MoveParagraphUp(False); AssertCaret('stays at the document start', 0, 0);
  Ed.SetCaret(0, 1, False);
  Ed.MoveParagraphDown(False); AssertCaret('start of the next', 1, 0);
  Ed.MoveParagraphDown(False); AssertCaret('and the next', 2, 0);
  Ed.MoveParagraphDown(False); AssertCaret('the last: to its end', 2, 5);
  { With Shift: whole paragraphs. }
  Ed.SetCaret(0, 0, False);
  Ed.MoveParagraphDown(True);
  Ed.MoveParagraphDown(True);
  Ed.SelectionBounds(A, B);
  AssertEquals('from the first paragraph', 0, A.Paragraph);
  AssertEquals('to the start of the third', 2, B.Paragraph);
  AssertEquals(0, B.Slot);
end;

procedure TMovementTests.CtrlUpSkipsCodesAtTheStart;
begin
  BuildAbCd;
  Doc.AppendElement(Doc.AppendParagraph, ToggleOn(tgItalic));
  Doc.AppendText(Doc.Paragraphs[1], 'x');
  { [ITALIC ON] "x": in the normal view the caret after the code, before
    the x, counts as the start. }
  Ed.SetCaret(1, 1, False);
  AssertCaret('after the code', 1, 1);
  Ed.MoveParagraphUp(False); AssertCaret('codes before the text do not count', 0, 0);
  Ed.Mode := cmCodes;
  Ed.SetCaret(1, 1, False);
  Ed.MoveParagraphUp(False); AssertCaret('in Reveal Codes the code counts', 1, 0);
end;

procedure TMovementTests.UpAndDownKeepTheGoalColumn;
begin
  Doc.AppendText(Doc.Paragraphs[0], 'abcdef');
  Doc.AppendText(Doc.AppendParagraph, 'xy');
  Doc.AppendText(Doc.AppendParagraph, 'ghijkl');
  Ed.SetCaret(0, 5, False);
  Ed.MoveDown(False); AssertCaret('short line clamps', 1, 2);
  Ed.MoveDown(False); AssertCaret('goal column restored', 2, 5);
  Ed.MoveUp(False); AssertCaret('up again', 1, 2);
  Ed.MoveUp(False); AssertCaret('up to first', 0, 5);
  Ed.MoveUp(False); AssertCaret('up at top goes to start', 0, 0);
end;

procedure TMovementTests.ExtendingBuildsASelectionAndPlainMoveCollapsesIt;
var
  A, B: TCaretPos;
begin
  Doc.AppendText(Doc.Paragraphs[0], 'abcd');
  Ed.SetCaret(0, 1, False);
  Ed.MoveRight(True);
  Ed.MoveRight(True);
  AssertTrue('selection', Ed.HasSelection);
  Ed.SelectionBounds(A, B);
  AssertEquals('from', 1, A.Slot);
  AssertEquals('till', 3, B.Slot);
  AssertU('text', 'bc', Ed.SelectedText);
  Ed.MoveLeft(False);
  AssertFalse('collapsed', Ed.HasSelection);
  AssertCaret('to the start of the selection', 0, 1);
end;

{ TTypingAndDeletingTests }

procedure TTypingAndDeletingTests.TypingInsertsAtTheCaret;
begin
  Ed.TypeText('Hello');
  Ed.SetCaret(0, 2, False);
  Ed.TypeText('XY');
  AssertU('text', 'HeXYllo', Doc.Paragraphs[0].PlainText);
  AssertCaret('caret after typed text', 0, 4);
end;

procedure TTypingAndDeletingTests.TypingReplacesTheSelection;
begin
  Ed.TypeText('Hello world');
  Ed.SetCaret(0, 6, False);
  Ed.SetCaret(0, 11, True);
  Ed.TypeText('there');
  AssertU('text', 'Hello there', Doc.Paragraphs[0].PlainText);
  AssertFalse('no selection left', Ed.HasSelection);
end;

procedure TTypingAndDeletingTests.LineBreaksBecomeParagraphs;
begin
  Ed.TypeText('one' + #13#10 + 'two' + #10 + 'three');
  AssertEquals('paragraphs', 3, Doc.ParagraphCount);
  AssertU('reveal', 'one[PARA]' + #10 + 'two[PARA]' + #10 + 'three[PARA]', Reveal);
  AssertCaret('caret at the end', 2, 5);
  Ed.InsertParagraphBreak;
  AssertEquals('enter adds one', 4, Doc.ParagraphCount);
  AssertCaret('caret on the new paragraph', 3, 0);
end;

procedure TTypingAndDeletingTests.ControlCharactersAreDropped;
begin
  Ed.TypeText('a' + #1 + 'b' + #7 + #9 + 'c');
  AssertU('text', 'ab' + #9 + 'c', Doc.Paragraphs[0].PlainText);
  Ed.TypeText(UnicodeString(WideChar($D835)) + 'z');   { lone surrogate }
  AssertU('lone surrogate removed', 'ab' + #9 + 'cz', Doc.Paragraphs[0].PlainText);
end;

procedure TTypingAndDeletingTests.BackspaceInContentModeLeavesCodesAlone;
begin
  BuildAbCd;
  Ed.Mode := cmContent;
  Ed.SetCaret(0, 3, False);          { after the code, before c }
  Ed.DeleteBackward;
  AssertU('b deleted, code kept', 'a[BOLD ON]cd[PARA]', Reveal);
  AssertCaret('caret', 0, 2);
end;

procedure TTypingAndDeletingTests.BackspaceInCodesModeDeletesTheCode;
begin
  BuildAbCd;
  Ed.Mode := cmCodes;
  Ed.SetCaret(0, 3, False);
  Ed.DeleteBackward;
  AssertU('code deleted', 'abcd[PARA]', Reveal);
  AssertCaret('caret', 0, 2);
  AssertEquals('text re-joined', 1, Doc.Paragraphs[0].Count);
end;

procedure TTypingAndDeletingTests.DeleteForwardInContentMode;
begin
  BuildAbCd;
  Ed.Mode := cmContent;
  Ed.SetCaret(0, 2, False);          { before the code }
  Ed.DeleteForward;
  AssertU('c deleted, code kept', 'ab[BOLD ON]d[PARA]', Reveal);
  AssertCaret('caret unchanged', 0, 2);
end;

procedure TTypingAndDeletingTests.BackspaceAtParagraphStartMerges;
begin
  Doc.AppendText(Doc.Paragraphs[0], 'ab');
  Doc.AppendText(Doc.AppendParagraph, 'cd');
  Ed.SetCaret(1, 0, False);
  Ed.DeleteBackward;
  AssertEquals('merged', 1, Doc.ParagraphCount);
  AssertU('text', 'abcd', Doc.Paragraphs[0].PlainText);
  AssertCaret('caret at the join', 0, 2);
end;

procedure TTypingAndDeletingTests.DeleteAtParagraphEndMerges;
begin
  Doc.AppendText(Doc.Paragraphs[0], 'ab');
  Doc.AppendText(Doc.AppendParagraph, 'cd');
  Ed.SetCaret(0, 2, False);
  Ed.DeleteForward;
  AssertEquals('merged', 1, Doc.ParagraphCount);
  AssertU('text', 'abcd', Doc.Paragraphs[0].PlainText);
  AssertCaret('caret unchanged', 0, 2);
end;

procedure TTypingAndDeletingTests.DeleteSelectionRemovesCodesInside;
begin
  BuildAbCd;
  Ed.SetCaret(0, 1, False);
  Ed.SetCaret(0, 4, True);           { selects b, the code and c }
  Ed.DeleteSelection;
  AssertU('reveal', 'ad[PARA]', Reveal);
  AssertCaret('caret', 0, 1);
end;

procedure TTypingAndDeletingTests.TypedAstralCharacterIsOneSlot;
begin
  Ed.TypeText('a' + Astral + 'b');
  AssertCaret('three slots', 0, 3);
  Ed.MoveLeft(False);
  Ed.DeleteBackward;
  AssertU('astral deleted whole', 'ab', Doc.Paragraphs[0].PlainText);
end;

{ TFormattingCommandTests }

procedure TFormattingCommandTests.BoldOnSelection;
begin
  Ed.TypeText('Hello world');
  Ed.SetCaret(0, 6, False);
  Ed.SetCaret(0, 11, True);
  Ed.ToggleBold;
  AssertU('reveal', 'Hello [BOLD ON]world[BOLD OFF][PARA]', Reveal);
  AssertU('selection still the word', 'world', Ed.SelectedText);
end;

procedure TFormattingCommandTests.BoldWithoutSelectionInsertsPairWithCaretBetween;
begin
  Ed.TypeText('ab');
  Ed.ToggleBold;
  AssertU('pair', 'ab[BOLD ON][BOLD OFF][PARA]', Reveal);
  Ed.TypeText('X');
  AssertU('typed between', 'ab[BOLD ON]X[BOLD OFF][PARA]', Reveal);
  AssertTrue('bold at caret', Ed.FormattingAtCaret.Bold);
end;

procedure TFormattingCommandTests.ClosingCodeRestoresThePreviousState;
begin
  { Making part of an already bold run non-bold must resume bold afterwards. }
  Doc.AppendElement(Doc.Paragraphs[0], ToggleOn(tgBold));
  Doc.AppendText(Doc.Paragraphs[0], 'ab cd');
  Doc.AppendElement(Doc.Paragraphs[0], ToggleOff(tgBold));
  Ed.SetCaret(0, 4, False);          { after the code: a b space c d -> slots 1..6 }
  Ed.SetCaret(0, 6, True);
  AssertU('selected', 'cd', Ed.SelectedText);
  Ed.ToggleBold;                     { bold is on here, so this turns it off }
  AssertU('reveal', '[BOLD ON]ab [BOLD OFF]cd[BOLD ON][BOLD OFF][PARA]', Reveal);
  AssertTrue('ab is bold', Doc.GetFormattingAt(DocPos(0, 1, 1)).Bold);
  AssertFalse('cd is not bold', Doc.GetFormattingAt(DocPos(0, 3, 1)).Bold);
end;

procedure TFormattingCommandTests.FontSizeOnSelection;
begin
  Ed.TypeText('Title text');
  Ed.SetCaret(0, 0, False);
  Ed.SetCaret(0, 5, True);
  Ed.SetFontSize(RelativeSize(150));
  AssertU('reveal', '[SIZE:150%]Title[SIZE:100%] text[PARA]', Reveal);
end;

procedure TFormattingCommandTests.FormattingAtCaretReportsState;
begin
  BuildAbCd;
  Ed.SetCaret(0, 2, False);
  AssertFalse('before the code', Ed.FormattingAtCaret.Bold);
  Ed.SetCaret(0, 3, False);
  AssertTrue('after the code', Ed.FormattingAtCaret.Bold);
end;

procedure TFormattingCommandTests.ReplaceCodeChangesTheCodeInPlace;
begin
  Doc.AppendText(Doc.Paragraphs[0], 'a');
  Doc.AppendElement(Doc.Paragraphs[0], TFontSizeElement.Create(RelativeSize(150)));
  Doc.AppendText(Doc.Paragraphs[0], 'b');
  Ed.SetCaret(0, 2, False);
  Ed.ReplaceCode(0, 1, TFontSizeElement.Create(RelativeSize(200)));
  AssertU('reveal', 'a[SIZE:200%]b[PARA]', Reveal);
  AssertCaret('caret unchanged', 0, 2);
  AssertInvariants('after replace', Doc);
end;

procedure TFormattingCommandTests.ReplaceCodeRejectsText;
var
  Raised: Boolean;
begin
  Doc.AppendText(Doc.Paragraphs[0], 'a');
  Raised := False;
  try
    Ed.ReplaceCode(0, 0, ToggleOn(tgBold));
  except
    on EDocumentError do Raised := True;
  end;
  AssertTrue('text is not a code', Raised);
  AssertU('unchanged', 'a[PARA]', Reveal);
end;

procedure TFormattingCommandTests.NormalizeIsOneUndoableStep;
var
  P: TParagraph;
  Before: UnicodeString;
begin
  P := Doc.Paragraphs[0];
  Doc.AppendElement(P, ToggleOff(tgBold));
  Doc.AppendText(P, 'Hello');
  Doc.AppendElement(P, ToggleOn(tgBold));
  Doc.AppendText(P, 'a');
  Doc.AppendElement(P, ToggleOn(tgBold));
  Doc.AppendText(P, 'b');
  Doc.AppendElement(P, ToggleOff(tgBold));
  Before := Reveal;
  AssertEquals('removed', 2, Ed.NormalizeDocument);
  AssertU('normalized', 'Hello[BOLD ON]ab[BOLD OFF][PARA]', Reveal);
  AssertEquals('one step', 1, Ed.UndoDepth);
  Ed.Undo;
  AssertU('restored', Before, Reveal);
  AssertInvariants('after undo', Doc);
  Ed.Redo;
  AssertEquals('nothing to do on a clean document', 0, Ed.NormalizeDocument);
  AssertEquals('and no extra undo step', 1, Ed.UndoDepth);
end;

procedure TFormattingCommandTests.PageBreakSplitsTheParagraphAndUndoes;
begin
  Ed.TypeText('abcd');
  Ed.SetCaret(0, 2, False);
  Ed.InsertPageBreak;
  AssertU('reveal', 'ab[PAGE BREAK][PARA]' + #10 + 'cd[PARA]', Reveal);
  AssertCaret('caret at the start of the new page', 1, 0);
  Ed.Undo;
  AssertU('one step undoes both', 'abcd[PARA]', Reveal);
  Ed.Redo;
  AssertEquals('and redoes', 2, Doc.ParagraphCount);
  AssertEquals('page break is not a redundant code', 0, Ed.NormalizeDocument);
  AssertInvariants('end', Doc);
end;

{ TClipboardTests }

procedure TClipboardTests.CopyAndPasteKeepsCodes;
begin
  BuildAbCd;
  Ed.SetCaret(0, 1, False);
  Ed.SetCaret(0, 5, True);            { b [BON] c d }
  Ed.Copy;
  AssertU('plain text', 'bcd', Ed.ClipboardText);
  Ed.MoveDocumentEnd(False);
  Ed.Paste;
  AssertU('reveal', 'ab[BOLD ON]cdb[BOLD ON]cd[PARA]', Reveal);
  AssertInvariants('after paste', Doc);
end;

procedure TClipboardTests.CutRemovesAndPasteRestores;
begin
  BuildAbCd;
  Ed.SetCaret(0, 0, False);
  Ed.SetCaret(0, 2, True);
  Ed.Cut;
  AssertU('after cut', '[BOLD ON]cd[PARA]', Reveal);
  Ed.Paste;
  AssertU('after paste', 'ab[BOLD ON]cd[PARA]', Reveal);
end;

procedure TClipboardTests.MultiParagraphPaste;
begin
  Doc.AppendText(Doc.Paragraphs[0], 'one');
  Doc.AppendText(Doc.AppendParagraph, 'two');
  Ed.SelectAll;
  Ed.Copy;
  AssertU('text', 'one' + #10 + 'two', Ed.ClipboardText);
  Ed.MoveDocumentEnd(False);
  Ed.Paste;
  AssertU('reveal', 'one[PARA]' + #10 + 'twoone[PARA]' + #10 + 'two[PARA]', Reveal);
  AssertCaret('caret at the end of the pasted text', 2, 3);
end;

procedure TClipboardTests.ExternalTextIsTypedWhenItIsNotOurs;
begin
  Doc.AppendText(Doc.Paragraphs[0], 'ab');
  Ed.SelectAll;
  Ed.Copy;
  Ed.MoveDocumentEnd(False);
  Ed.PasteExternal('zz');
  AssertU('typed', 'abzz', Doc.Paragraphs[0].PlainText);
  Ed.PasteExternal('ab');
  AssertU('own text pasted natively', 'abzzab', Doc.Paragraphs[0].PlainText);
end;

{ TUndoTests }

procedure TUndoTests.UndoAndRedoTyping;
begin
  Ed.TypeText('Hello');
  AssertTrue('can undo', Ed.CanUndo);
  Ed.Undo;
  AssertU('empty', '[PARA]', Reveal);
  AssertFalse('nothing left to undo', Ed.CanUndo);
  Ed.Redo;
  AssertU('back', 'Hello[PARA]', Reveal);
  AssertCaret('caret after redo', 0, 5);
end;

procedure TUndoTests.TypingIsGroupedUntilTheCaretMoves;
var
  C: Char;
begin
  for C in 'Hello' do
    Ed.TypeText(UnicodeString(C));
  AssertEquals('one step for five keystrokes', 1, Ed.UndoDepth);
  Ed.MoveLeft(False);
  Ed.TypeText('X');
  AssertEquals('moving the caret starts a new step', 2, Ed.UndoDepth);
  Ed.Undo;
  AssertU('only the second group undone', 'Hello[PARA]', Reveal);
  Ed.Undo;
  AssertU('first group undone', '[PARA]', Reveal);
end;

procedure TUndoTests.UndoDeleteRestoresTextCodesAndIDs;
var
  Before: UnicodeString;
begin
  BuildHelloWorld(Doc);
  Doc.AppendParagraph;
  Doc.AppendText(Doc.Paragraphs[1], 'second');
  Before := Reveal;
  Ed.SetCaret(0, 3, False);
  Ed.SetCaret(1, 3, True);
  Ed.DeleteSelection;
  AssertEquals('merged', 1, Doc.ParagraphCount);
  Ed.Undo;
  AssertU('restored', Before, Reveal);
  AssertInvariants('after undo', Doc);
  Ed.Redo;
  AssertEquals('deleted again', 1, Doc.ParagraphCount);
  Ed.Undo;
  AssertU('restored again', Before, Reveal);
end;

procedure TUndoTests.UndoFormattingIsOneStep;
begin
  Ed.TypeText('Hello world');
  Ed.SetCaret(0, 6, False);
  Ed.SetCaret(0, 11, True);
  Ed.ToggleBold;
  AssertEquals('typing plus one formatting step', 2, Ed.UndoDepth);
  Ed.Undo;
  AssertU('both codes gone', 'Hello world[PARA]', Reveal);
  Ed.Redo;
  AssertU('both codes back', 'Hello [BOLD ON]world[BOLD OFF][PARA]', Reveal);
  AssertInvariants('after redo', Doc);
end;

procedure TUndoTests.UndoParagraphSplitAndMerge;
begin
  Ed.TypeText('abcd');
  Ed.SetCaret(0, 2, False);
  Ed.InsertParagraphBreak;
  AssertEquals('split', 2, Doc.ParagraphCount);
  Ed.DeleteBackward;                 { merges again }
  AssertEquals('merged', 1, Doc.ParagraphCount);
  Ed.Undo;
  AssertEquals('split restored', 2, Doc.ParagraphCount);
  AssertU('text', 'ab[PARA]' + #10 + 'cd[PARA]', Reveal);
  Ed.Undo;
  AssertEquals('joined', 1, Doc.ParagraphCount);
  AssertU('text', 'abcd[PARA]', Reveal);
end;

procedure TUndoTests.UndoPasteAndReplaceCode;
begin
  BuildAbCd;
  Ed.SetCaret(0, 0, False);
  Ed.SetCaret(0, 5, True);
  Ed.Copy;
  Ed.MoveDocumentEnd(False);
  Ed.Paste;
  AssertU('pasted', 'ab[BOLD ON]cdab[BOLD ON]cd[PARA]', Reveal);
  Ed.Undo;
  AssertU('paste undone', 'ab[BOLD ON]cd[PARA]', Reveal);
  Ed.ReplaceCode(0, 1, ToggleOn(tgItalic));
  AssertU('replaced', 'ab[ITALIC ON]cd[PARA]', Reveal);
  Ed.Undo;
  AssertU('replace undone', 'ab[BOLD ON]cd[PARA]', Reveal);
  AssertInvariants('end', Doc);
end;

procedure TUndoTests.UndoRestoresCaretAndSelection;
begin
  Ed.TypeText('Hello world');
  Ed.SetCaret(0, 6, False);
  Ed.SetCaret(0, 11, True);
  Ed.DeleteSelection;
  AssertCaret('after delete', 0, 6);
  Ed.Undo;
  AssertTrue('selection back', Ed.HasSelection);
  AssertU('same selection', 'world', Ed.SelectedText);
end;

procedure TUndoTests.NewEditClearsRedo;
begin
  Ed.TypeText('a');
  Ed.Undo;
  AssertTrue('redo available', Ed.CanRedo);
  Ed.TypeText('b');
  AssertFalse('redo cleared', Ed.CanRedo);
  Ed.Redo;
  AssertU('redo is a no-op', 'b[PARA]', Reveal);
end;

procedure TUndoTests.RandomSessionUndoesAndRedoesEveryStep;
const
  Seeds: array[0..7] of Integer = (20261113, 1, 2, 3, 42, 777, 31337, 987654);
var
  I: Integer;
begin
  for I := Low(Seeds) to High(Seeds) do
  begin
    Ed.Free;
    Doc.Free;
    Doc := TDocument.Create;
    Ed := TEditor.Create(Doc);
    RunRandomSession(Seeds[I]);
  end;
end;

procedure TUndoTests.RunRandomSession(ASeed: Integer);
const
  Steps = 400;
var
  States: TStringList;       { state after each undo depth, index = depth }
  I, Depth, Op, N: Integer;
  Final: UnicodeString;
begin
  RandSeed := ASeed;
  States := TStringList.Create;
  try
    States.Add(UTF8Encode(Reveal));
    for I := 1 to Steps do
    begin
      Ed.Mode := TCaretMode(Random(2));
      Op := Random(21);
      case Op of
        0..3: Ed.TypeText(UnicodeString(Chr(Ord('a') + Random(26))));
        4: Ed.TypeText('xy' + Astral);
        5: Ed.InsertParagraphBreak;
        6: Ed.DeleteBackward;
        7: Ed.DeleteForward;
        8: Ed.ToggleBold;
        9: Ed.SetFontSize(RelativeSize(100 + 10 * Random(10)));
        10: Ed.MoveLeft(Random(2) = 0);
        11: Ed.MoveRight(Random(2) = 0);
        12: Ed.MoveUp(Random(2) = 0);
        13: Ed.MoveDown(Random(2) = 0);
        14: if Ed.HasSelection then Ed.Cut else Ed.Paste;
        15: if Ed.HasSelection then Ed.Copy else Ed.ToggleItalic;
        16: Ed.SetAlignment(TParagraphAlign(Random(5)));
        17: Ed.ChangeLeftIndent(36 * (Random(3) - 1));
        18: Ed.SetSpacing(Random(12), Random(12), 1 + Random(3) / 2);
        19: if Random(2) = 0 then Ed.SetPageSetup(LegalPage, Random(2) = 0)
            else Ed.SetPageSetup(LetterPage, Random(2) = 0);
        20: Ed.InsertPageBreak;
      end;
      AssertInvariants('step ' + IntToStr(I), Doc);
      Depth := Ed.UndoDepth;
      while States.Count <= Depth do
        States.Add('');
      States[Depth] := UTF8Encode(Reveal);
    end;
    Final := Reveal;
    N := Ed.UndoDepth;
    AssertTrue('the session did something', N > 20);

    { Undo through every step and compare with the recorded states. }
    while Ed.CanUndo do
    begin
      Ed.Undo;
      Depth := Ed.UndoDepth;
      AssertEquals('state at depth ' + IntToStr(Depth), States[Depth], string(UTF8Encode(Reveal)));
      AssertInvariants('undo to depth ' + IntToStr(Depth), Doc);
    end;
    AssertEquals('back at the start', States[0], string(UTF8Encode(Reveal)));

    { And forward again. }
    while Ed.CanRedo do
    begin
      Ed.Redo;
      Depth := Ed.UndoDepth;
      AssertEquals('redo state at depth ' + IntToStr(Depth), States[Depth], string(UTF8Encode(Reveal)));
      AssertInvariants('redo to depth ' + IntToStr(Depth), Doc);
    end;
    AssertU('fully redone', Final, Reveal);
  finally
    States.Free;
  end;
end;

{ TReadOnlyTests }

{ Runs the named command on a read-only editor: it must raise
  EDocumentReadOnly and leave the document exactly as it was. }
procedure TReadOnlyTests.AssertRefused(const ACommand: string);
var
  Before: UnicodeString;
  Raised: Boolean;
begin
  Before := Reveal;
  Raised := False;
  try
    if ACommand = 'type' then Ed.TypeText('X')
    else if ACommand = 'enter' then Ed.InsertParagraphBreak
    else if ACommand = 'backspace' then Ed.DeleteBackward
    else if ACommand = 'delete' then Ed.DeleteForward
    else if ACommand = 'bold' then Ed.ToggleBold
    else if ACommand = 'cut' then Ed.Cut
    else if ACommand = 'paste' then Ed.Paste
    else Fail('unknown command ' + ACommand);
  except
    on E: EDocumentReadOnly do
      Raised := True;
  end;
  AssertTrue(ACommand + ' is refused', Raised);
  AssertU(ACommand + ' changes nothing', Before, Reveal);
end;

procedure TReadOnlyTests.EveryChangeIsRefusedAndNothingChanges;
begin
  Ed.TypeText('Hello world');
  Ed.SetCaret(0, 6, False);
  Ed.SetCaret(0, 11, True);
  Ed.Copy;
  Ed.ReadOnly := True;
  AssertRefused('type');
  AssertRefused('enter');
  AssertRefused('backspace');
  AssertRefused('delete');
  AssertRefused('bold');
  AssertRefused('cut');
  AssertRefused('paste');
  { A refused command leaves no action half open: once allowed again,
    an edit is one undo step. }
  Ed.ReadOnly := False;
  Ed.TypeText('there');
  AssertU('edits work again', 'Hello there', Doc.Paragraphs[0].PlainText);
  Ed.Undo;
  AssertU('one undo step', 'Hello world', Doc.Paragraphs[0].PlainText);
end;

procedure TReadOnlyTests.MovingSelectingAndCopyingStillWork;
begin
  Ed.TypeText('Hello world');
  Ed.ReadOnly := True;
  Ed.SetCaret(0, 0, False);
  Ed.SetCaret(0, 5, True);
  AssertTrue('selection', Ed.HasSelection);
  Ed.Copy;
  AssertU('copied', 'Hello', Ed.ClipboardText);
  AssertCaret('caret moved', 0, 5);
end;

procedure TReadOnlyTests.UndoAndRedoDoNothing;
begin
  Ed.TypeText('Hello');
  Ed.ReadOnly := True;
  AssertFalse('cannot undo', Ed.CanUndo);
  Ed.Undo;
  AssertU('undo did nothing', 'Hello', Doc.Paragraphs[0].PlainText);
  Ed.ReadOnly := False;
  AssertTrue('can undo again', Ed.CanUndo);
end;

procedure TReadOnlyTests.TurningItOffAllowsChangesAgain;
begin
  Ed.ReadOnly := True;
  Ed.ReadOnly := False;
  Ed.TypeText('Hi');
  AssertU('typed', 'Hi', Doc.Paragraphs[0].PlainText);
end;

initialization
  RegisterTest(TMovementTests);
  RegisterTest(TTypingAndDeletingTests);
  RegisterTest(TFormattingCommandTests);
  RegisterTest(TClipboardTests);
  RegisterTest(TUndoTests);
  RegisterTest(TReadOnlyTests);

end.
