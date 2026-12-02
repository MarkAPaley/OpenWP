unit TestGraphemes;

{ Grapheme clusters, and the caret and deletion working by them. }

{$I defines.inc}

interface

uses
  SysUtils, fpcunit, testregistry, DocumentTokens, DocumentModel, Editor,
  Graphemes, TestHelpers;

type
  TGraphemeTests = class(TTestCase)
  private
    Doc: TDocument;
    Ed: TEditor;
    function Bounds(const ACPs: array of Cardinal): string;
    procedure Load(const ACPs: array of Cardinal);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure MarksJoinTheirLetter;
    procedure EmojiSequencesAreOneCluster;
    procedure FlagsPairRegionalIndicators;
    procedure HangulJamoMakeOneSyllable;
    procedure ACodeBreaksACluster;
    procedure ArrowsStepOverWholeClusters;
    procedure BackspacePeelsMarksOneAtATime;
    procedure BackspaceTakesAnEmojiWhole;
    procedure DeleteTakesTheWholeCluster;
    procedure ClicksAndVerticalMovesSnapToAClusterStart;
  end;

implementation

{ A string of code points. }
function S(const ACPs: array of Cardinal): UnicodeString;
var
  I: Integer;
  C: Cardinal;
begin
  Result := '';
  for I := 0 to High(ACPs) do
  begin
    C := ACPs[I];
    if C >= $10000 then
    begin
      Dec(C, $10000);
      Result := Result + WideChar($D800 + (C shr 10)) + WideChar($DC00 + (C and $3FF));
    end
    else
      Result := Result + WideChar(C);
  end;
end;

procedure TGraphemeTests.SetUp;
begin
  Doc := TDocument.Create;
  Ed := TEditor.Create(Doc);
end;

procedure TGraphemeTests.TearDown;
begin
  Ed.Free;
  Doc.Free;
end;

{ The boundaries inside the text, as "1 3 4". }
function TGraphemeTests.Bounds(const ACPs: array of Cardinal): string;
var
  I: Integer;
begin
  Result := '';
  for I := 1 to High(ACPs) do
    if IsGraphemeBoundary(ACPs, I) then
      Result := Result + IntToStr(I) + ' ';
  Result := Trim(Result);
end;

procedure TGraphemeTests.Load(const ACPs: array of Cardinal);
begin
  Doc.AppendText(Doc.Paragraphs[0], S(ACPs));
end;

procedure TGraphemeTests.MarksJoinTheirLetter;
begin
  AssertEquals('e + acute, x', '2', Bounds([Ord('e'), $0301, Ord('x')]));
  { shin + qamats + shin dot, lamed, vav + holam, final mem }
  AssertEquals('Hebrew with nikud', '3 4 6', Bounds([$05E9, $05B8, $05C1, $05DC, $05D5, $05B9, $05DD]));
  AssertEquals('a spacing mark (Devanagari ka + aa)', '', Bounds([$0915, $093E]));
  AssertTrue('a mark', IsCombiningMark($05B8));
  AssertFalse('a letter', IsCombiningMark($05E9));
end;

procedure TGraphemeTests.EmojiSequencesAreOneCluster;
begin
  AssertEquals('family (man ZWJ woman ZWJ girl)', '', Bounds([$1F468, $200D, $1F469, $200D, $1F467]));
  AssertEquals('thumbs up + skin tone, then a', '2', Bounds([$1F44D, $1F3FD, Ord('a')]));
  AssertEquals('heart + emoji selector', '', Bounds([$2764, $FE0F]));
  AssertEquals('a ZWJ after a letter does not join an emoji', '2', Bounds([Ord('a'), $200D, $1F469]));
end;

procedure TGraphemeTests.FlagsPairRegionalIndicators;
begin
  AssertEquals('US, GB', '2', Bounds([$1F1FA, $1F1F8, $1F1EC, $1F1E7]));
  AssertEquals('three: a pair and one', '2', Bounds([$1F1FA, $1F1F8, $1F1EC]));
end;

procedure TGraphemeTests.HangulJamoMakeOneSyllable;
begin
  AssertEquals('L V T', '', Bounds([$1100, $1161, $11A8]));
  AssertEquals('LV + T', '', Bounds([$AC00, $11A8]));
  AssertEquals('two precomposed syllables', '1', Bounds([$D55C, $AE00]));
end;

procedure TGraphemeTests.ACodeBreaksACluster;
begin
  AssertEquals('e, code, mark', '1 2', Bounds([Ord('e'), 0, $0301]));
  AssertEquals('controls break', '1 2', Bounds([Ord('a'), 9, $0301]));
  AssertEquals('next', 3, NextGraphemeBoundary([Ord('e'), $0301, $0302, Ord('x')], 0));
  AssertEquals('previous', 0, PreviousGraphemeBoundary([Ord('e'), $0301, $0302, Ord('x')], 3));
  AssertEquals('at the end', 4, NextGraphemeBoundary([Ord('e'), $0301, $0302, Ord('x')], 3));
end;

procedure TGraphemeTests.ArrowsStepOverWholeClusters;
begin
  Load([$05E9, $05B8, $05C1, $05DC, Ord('a'), $1F44D, $1F3FD]);
  Ed.SetCaret(0, 0, False);
  Ed.MoveRight(False);
  AssertEquals('past shin and its marks', 3, Ed.Caret.Slot);
  Ed.MoveRight(False);
  Ed.MoveRight(False);
  Ed.MoveRight(False);
  AssertEquals('past the emoji and its tone', 7, Ed.Caret.Slot);
  Ed.MoveLeft(False);
  AssertEquals('back before the emoji', 5, Ed.Caret.Slot);
  Ed.SetCaret(0, 3, False);
  Ed.MoveLeft(False);
  AssertEquals('back before shin', 0, Ed.Caret.Slot);
  Ed.MoveRight(True);
  AssertEquals('Shift+Right selects the cluster', 3, Ed.Caret.Slot);
end;

procedure TGraphemeTests.BackspacePeelsMarksOneAtATime;
begin
  Load([Ord('x'), $05E9, $05B8, $05C1]);
  Ed.SetCaret(0, 4, False);
  Ed.DeleteBackward;
  AssertU('the shin dot', S([Ord('x'), $05E9, $05B8]), Doc.Paragraphs[0].PlainText);
  Ed.DeleteBackward;
  AssertU('the qamats', S([Ord('x'), $05E9]), Doc.Paragraphs[0].PlainText);
  Ed.DeleteBackward;
  AssertU('the letter', 'x', Doc.Paragraphs[0].PlainText);
  AssertEquals('caret', 1, Ed.Caret.Slot);
end;

procedure TGraphemeTests.BackspaceTakesAnEmojiWhole;
begin
  Load([Ord('a'), $1F468, $200D, $1F469, $200D, $1F467, $1F1FA, $1F1F8]);
  Ed.SetCaret(0, 8, False);
  Ed.DeleteBackward;
  AssertU('the flag', S([Ord('a'), $1F468, $200D, $1F469, $200D, $1F467]), Doc.Paragraphs[0].PlainText);
  Ed.DeleteBackward;
  AssertU('the family', 'a', Doc.Paragraphs[0].PlainText);
end;

procedure TGraphemeTests.DeleteTakesTheWholeCluster;
begin
  Load([$05E9, $05B8, $05C1, $05DC]);
  Ed.SetCaret(0, 0, False);
  Ed.DeleteForward;
  AssertU('shin with its marks', S([$05DC]), Doc.Paragraphs[0].PlainText);
  Ed.Undo;
  AssertU('one undo step', S([$05E9, $05B8, $05C1, $05DC]), Doc.Paragraphs[0].PlainText);
end;

procedure TGraphemeTests.ClicksAndVerticalMovesSnapToAClusterStart;
begin
  Load([Ord('e'), $0301, $0302, Ord('x')]);
  Doc.AppendText(Doc.AppendParagraph, 'abcdef');
  Ed.SetCaretAtTextColumn(0, 2, False);
  AssertEquals('a click between the marks', 0, Ed.Caret.Slot);
  Ed.SetCaretAtTextColumn(0, 3, False);
  AssertEquals('a click after the cluster', 3, Ed.Caret.Slot);
  Ed.SetCaret(1, 2, False);
  Ed.MoveUp(False);
  AssertEquals('up into the cluster', 0, Ed.Caret.Slot);
end;

initialization
  RegisterTest(TGraphemeTests);

end.
