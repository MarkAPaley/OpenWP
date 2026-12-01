unit TestIndent;

{ Tests for the first-line indent code and the length parser. }

{$I defines.inc}

interface

uses
  SysUtils, Classes, fpcunit, testregistry, DocumentTokens, Formatting,
  DocumentModel, Editor;

type
  TFirstLineIndentTests = class(TTestCase)
  private
    Doc: TDocument;
    Ed: TEditor;
    function FirstOf(AParagraph: Integer): Double;
    function IndentCodes(AParagraph: Integer): Integer;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure FromHereCarriesToEveryLaterParagraph;
    procedure ThisParagraphOnlyRestoresAfterwards;
    procedure RepeatingReplacesTheCode;
    procedure OneUndoStep;
    procedure LeftAndRightAreKept;
    procedure ZeroRemovesTheIndent;
    procedure HangingIndentBeyondTheLeftIsRefused;
    procedure ASelectionStartsAtItsFirstParagraph;
    procedure AnIndentCodeWithItsOwnValueIsKept;
    procedure LengthsInAllUnits;
    procedure BadLengthsAreRefused;
  end;

implementation

procedure TFirstLineIndentTests.SetUp;
var
  I: Integer;
  P: TParagraph;
begin
  Doc := TDocument.Create;
  for I := 0 to 3 do
  begin
    if I = 0 then
      P := Doc.Paragraphs[0]
    else
      P := Doc.AppendParagraph;
    Doc.AppendText(P, UnicodeString('Paragraph ' + IntToStr(I)));
  end;
  Ed := TEditor.Create(Doc);
end;

procedure TFirstLineIndentTests.TearDown;
begin
  Ed.Free;
  Doc.Free;
end;

function TFirstLineIndentTests.FirstOf(AParagraph: Integer): Double;
begin
  Result := Doc.GetFormattingAt(Doc.SlotToPosition(AParagraph,
    Doc.SlotCount(AParagraph))).FirstLineIndent;
end;

function TFirstLineIndentTests.IndentCodes(AParagraph: Integer): Integer;
var
  I: Integer;
begin
  Result := 0;
  for I := 0 to Doc.Paragraphs[AParagraph].Count - 1 do
    if Doc.Paragraphs[AParagraph][I].Kind = ikIndent then
      Inc(Result);
end;

procedure TFirstLineIndentTests.FromHereCarriesToEveryLaterParagraph;
begin
  Ed.SetCaret(1, 3, False);
  Ed.SetFirstLineIndent(36, True);
  AssertEquals('before the code', 0.0, FirstOf(0), 0.0001);
  AssertEquals('this paragraph', 36.0, FirstOf(1), 0.0001);
  AssertEquals('next', 36.0, FirstOf(2), 0.0001);
  AssertEquals('last', 36.0, FirstOf(3), 0.0001);
  AssertEquals('one code only', 1, IndentCodes(1) + IndentCodes(2) + IndentCodes(3));
end;

procedure TFirstLineIndentTests.ThisParagraphOnlyRestoresAfterwards;
begin
  Ed.SetCaret(1, 3, False);
  Ed.SetFirstLineIndent(36, False);
  AssertEquals('this paragraph', 36.0, FirstOf(1), 0.0001);
  AssertEquals('next goes back', 0.0, FirstOf(2), 0.0001);
  AssertEquals('last', 0.0, FirstOf(3), 0.0001);
end;

procedure TFirstLineIndentTests.RepeatingReplacesTheCode;
begin
  Ed.SetCaret(0, 2, False);
  Ed.SetFirstLineIndent(36, True);
  Ed.SetFirstLineIndent(18, True);
  AssertEquals('one code in the paragraph', 1, IndentCodes(0));
  AssertEquals('latest value everywhere', 18.0, FirstOf(3), 0.0001);
end;

procedure TFirstLineIndentTests.OneUndoStep;
begin
  Ed.SetCaret(1, 0, False);
  Ed.SetFirstLineIndent(36, True);
  AssertTrue(Ed.CanUndo);
  Ed.Undo;
  AssertFalse('a single step', Ed.CanUndo);
  AssertEquals(0.0, FirstOf(2), 0.0001);
  AssertEquals(0, IndentCodes(1));
end;

procedure TFirstLineIndentTests.LeftAndRightAreKept;
var
  St: TFormattingState;
begin
  Ed.SetCaret(0, 0, False);
  Ed.SetIndents(18, 9, 0);          { this paragraph only; paragraph 1 restores }
  Ed.SetFirstLineIndent(36, True);
  St := Doc.GetFormattingAt(Doc.SlotToPosition(0, Doc.SlotCount(0)));
  AssertEquals('left', 18.0, St.LeftIndent, 0.0001);
  AssertEquals('right', 9.0, St.RightIndent, 0.0001);
  AssertEquals('first', 36.0, St.FirstLineIndent, 0.0001);
  { The restoring code after it keeps its own left and right but takes the
    new first-line indent, so the indent reaches paragraph 2 and 3. }
  St := Doc.GetFormattingAt(Doc.SlotToPosition(2, Doc.SlotCount(2)));
  AssertEquals('later left', 0.0, St.LeftIndent, 0.0001);
  AssertEquals('later first', 36.0, St.FirstLineIndent, 0.0001);
end;

procedure TFirstLineIndentTests.ZeroRemovesTheIndent;
begin
  Ed.SetCaret(0, 0, False);
  Ed.SetFirstLineIndent(36, True);
  Ed.SetFirstLineIndent(0, True);
  AssertEquals(0.0, FirstOf(3), 0.0001);
end;

procedure TFirstLineIndentTests.HangingIndentBeyondTheLeftIsRefused;
var
  Raised: Boolean;
begin
  Ed.SetCaret(0, 0, False);
  Raised := False;
  try
    Ed.SetFirstLineIndent(-10, True);
  except
    on EDocumentError do
      Raised := True;
  end;
  AssertTrue('refused', Raised);
  AssertFalse('nothing changed', Ed.CanUndo);
  Ed.SetIndents(36, 0, 0);
  Ed.SetFirstLineIndent(-36, True);
  AssertEquals('hanging', -36.0, FirstOf(0), 0.0001);
  { The restoring code of paragraph 1 has no left indent to hang from: its
    first line stays flush. }
  AssertEquals('limited by its own left indent', 0.0, FirstOf(2), 0.0001);
end;

procedure TFirstLineIndentTests.AnIndentCodeWithItsOwnValueIsKept;
begin
  Ed.SetCaret(2, 0, False);
  Ed.SetIndents(0, 0, 72);           { deliberate: 72, restored to 0 after }
  Ed.SetCaret(0, 0, False);
  Ed.SetFirstLineIndent(36, True);
  AssertEquals(36.0, FirstOf(1), 0.0001);
  AssertEquals('its own value stays', 72.0, FirstOf(2), 0.0001);
  AssertEquals('and the restore after it follows the new indent', 36.0, FirstOf(3), 0.0001);
end;

procedure TFirstLineIndentTests.ASelectionStartsAtItsFirstParagraph;
begin
  Ed.SetCaret(1, 2, False);
  Ed.SetCaret(2, 4, True);
  Ed.SetFirstLineIndent(36, True);
  AssertEquals('before the selection', 0.0, FirstOf(0), 0.0001);
  AssertEquals(36.0, FirstOf(1), 0.0001);
  AssertEquals(36.0, FirstOf(3), 0.0001);
end;

procedure TFirstLineIndentTests.LengthsInAllUnits;
var
  V: Double;
begin
  AssertTrue(TryParseLength('0.5', V));      AssertEquals(36.0, V, 0.0001);
  AssertTrue(TryParseLength('0.5"', V));     AssertEquals(36.0, V, 0.0001);
  AssertTrue(TryParseLength(' 0.5 in ', V)); AssertEquals(36.0, V, 0.0001);
  AssertTrue(TryParseLength('36pt', V));     AssertEquals(36.0, V, 0.0001);
  AssertTrue(TryParseLength('2.54cm', V));   AssertEquals(72.0, V, 0.0001);
  AssertTrue(TryParseLength('25.4MM', V));   AssertEquals(72.0, V, 0.0001);
  AssertTrue(TryParseLength('-0.25', V));    AssertEquals(-18.0, V, 0.0001);
  AssertTrue(TryParseLength('0', V));        AssertEquals(0.0, V, 0.0001);
  AssertTrue(TryParseLength('2,54cm', V));   AssertEquals(72.0, V, 0.0001);
  AssertTrue(TryParseLength('25,4 mm', V));  AssertEquals(72.0, V, 0.0001);
end;

procedure TFirstLineIndentTests.BadLengthsAreRefused;
var
  V: Double;
begin
  AssertFalse(TryParseLength('', V));
  AssertFalse(TryParseLength('abc', V));
  AssertFalse(TryParseLength('0.5 furlongs', V));
  AssertFalse(TryParseLength('"', V));
end;

initialization
  RegisterTest(TFirstLineIndentTests);

end.
