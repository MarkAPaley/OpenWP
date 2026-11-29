unit TestModel;

{ Tests for the canonical document model (specification sections 6, 7, 9). }

{$I defines.inc}

interface

uses
  SysUtils, fpcunit, testregistry, DocumentTokens, Formatting, DocumentModel,
  RevealCodes, TestHelpers;

type
  TModelTestCase = class(TTestCase)
  protected
    Doc: TDocument;
    procedure SetUp; override;
    procedure TearDown; override;
    function Reveal: UnicodeString;
    procedure AssertPos(const AMessage: string; const Expected, Actual: TDocumentPosition);
  end;

  TTextEditingTests = class(TModelTestCase)
  published
    procedure NewDocumentHasOneEmptyParagraph;
    procedure InsertTextIntoEmptyParagraph;
    procedure InsertTextInTheMiddle;
    procedure InsertTextCountsCodePointsNotUtf16Units;
    procedure InsertTextBeforeCodeJoinsPreviousText;
    procedure InsertTextBetweenAdjacentCodesCreatesElement;
    procedure InsertTextRejectsLineBreaksAndBadUtf16;
    procedure InvalidPositionsAreRejected;
    procedure ComparePositionsTreatsEquivalentPointsAsEqual;
  end;

  TCodeEditingTests = class(TModelTestCase)
  published
    procedure InsertCodeSplitsText;
    procedure InsertCodeAtBoundaries;
    procedure InsertCodeRejectsText;
    procedure DeleteRangeWithinParagraphRemovesTextAndCodes;
    procedure DeleteRangeIsOrderInsensitive;
    procedure DeleteRangeAcrossParagraphs;
    procedure DeleteRangeOfEverythingLeavesOneEmptyParagraph;
    procedure DeleteRangeOfEquivalentPositionsDoesNothing;
    procedure SplitAndMergeParagraph;
    procedure MergeLastParagraphIsRejected;
    procedure ElementIDsStayUniqueThroughEdits;
  end;

  TFormattingTests = class(TModelTestCase)
  published
    procedure FormattingAtPositions;
    procedure SourceOfAPropertyIsTheCodeThatSetIt;
    procedure DeletingBoldOffMakesFollowingTextBold;
    procedure InsertingBoldOffEndsTheBoldRegionAgain;
    procedure FormattingCarriesAcrossParagraphs;
    procedure SplittingInsideBoldKeepsBoldInNewParagraph;
    procedure RelativeSizeFollowsTheBaseSize;
    procedure AbsoluteSizeIsIndependentOfTheBaseSize;
    procedure LanguageAndDirectionAreSeparateProperties;
  end;

  TFontSizeParseTests = class(TTestCase)
  published
    procedure ParsesPointsPercentAndBareNumbers;
    procedure RejectsGarbageAndNonPositiveSizes;
    procedure RoundTripsWithFontSizeToStr;
  end;

  TNormalizeTests = class(TModelTestCase)
  published
    procedure RemovesRedundantCodesAndMergesText;
    procedure NormalizeDoesNotChangeEffectiveFormatting;
    procedure NormalizeKeepsUnknownElements;
    procedure NormalizeKeepsPageBreaks;
  end;

implementation

{ TModelTestCase }

procedure TModelTestCase.SetUp;
begin
  Doc := TDocument.Create;
end;

procedure TModelTestCase.TearDown;
begin
  Doc.Free;
end;

function TModelTestCase.Reveal: UnicodeString;
begin
  Result := RevealCodesText(Doc);
end;

procedure TModelTestCase.AssertPos(const AMessage: string; const Expected,
  Actual: TDocumentPosition);
begin
  AssertEquals(AMessage + ' paragraph', Expected.Paragraph, Actual.Paragraph);
  AssertEquals(AMessage + ' element', Expected.Element, Actual.Element);
  AssertEquals(AMessage + ' offset', Expected.Offset, Actual.Offset);
end;

{ TTextEditingTests }

procedure TTextEditingTests.NewDocumentHasOneEmptyParagraph;
begin
  AssertEquals('paragraphs', 1, Doc.ParagraphCount);
  AssertEquals('elements', 0, Doc.Paragraphs[0].Count);
  AssertU('reveal', '[PARA]', Reveal);
end;

procedure TTextEditingTests.InsertTextIntoEmptyParagraph;
var
  Pos: TDocumentPosition;
begin
  Pos := Doc.InsertText(DocPos(0, 0, 0), 'Hello');
  AssertPos('after insert', DocPos(0, 0, 5), Pos);
  Pos := Doc.InsertText(Pos, ' world');
  AssertPos('after second insert', DocPos(0, 0, 11), Pos);
  AssertEquals('one merged text element', 1, Doc.Paragraphs[0].Count);
  AssertU('text', 'Hello world', Doc.Paragraphs[0].PlainText);
end;

procedure TTextEditingTests.InsertTextInTheMiddle;
begin
  Doc.InsertText(DocPos(0, 0, 0), 'Hello');
  Doc.InsertText(DocPos(0, 0, 2), 'X');
  AssertU('text', 'HeXllo', Doc.Paragraphs[0].PlainText);
end;

procedure TTextEditingTests.InsertTextCountsCodePointsNotUtf16Units;
var
  Pos: TDocumentPosition;
begin
  Doc.InsertText(DocPos(0, 0, 0), 'a' + Astral + 'b');
  { Offset 2 is after the astral character, which is two UTF-16 units. }
  Pos := Doc.InsertText(DocPos(0, 0, 2), 'X');
  AssertU('text', 'a' + Astral + 'Xb', Doc.Paragraphs[0].PlainText);
  AssertPos('position', DocPos(0, 0, 3), Pos);
  AssertEquals('paragraph length in code points', 4, Doc.Paragraphs[0].TextLength);
end;

procedure TTextEditingTests.InsertTextBeforeCodeJoinsPreviousText;
var
  Pos: TDocumentPosition;
begin
  BuildHelloWorld(Doc);
  { (0,1,0) is just before the BOLD ON code. }
  Pos := Doc.InsertText(DocPos(0, 1, 0), 'X');
  AssertEquals('element count unchanged', 5, Doc.Paragraphs[0].Count);
  AssertU('reveal', 'Hello X[BOLD ON]world[BOLD OFF]![PARA]', Reveal);
  AssertPos('position', DocPos(0, 0, 7), Pos);
  { At the very end the previous text element grows. }
  Doc.InsertText(DocPos(0, 5, 0), '?');
  AssertU('end', 'Hello X[BOLD ON]world[BOLD OFF]!?[PARA]', Reveal);
end;

procedure TTextEditingTests.InsertTextBetweenAdjacentCodesCreatesElement;
var
  P: TParagraph;
begin
  P := Doc.Paragraphs[0];
  Doc.AppendElement(P, ToggleOn(tgBold));
  Doc.AppendElement(P, ToggleOn(tgItalic));
  Doc.InsertText(DocPos(0, 1, 0), 'x');
  AssertU('reveal', '[BOLD ON]x[ITALIC ON][PARA]', Reveal);
end;

procedure TTextEditingTests.InsertTextRejectsLineBreaksAndBadUtf16;
var
  Raised: Boolean;
begin
  Raised := False;
  try
    Doc.InsertText(DocPos(0, 0, 0), 'a' + #10 + 'b');
  except
    on EDocumentError do Raised := True;
  end;
  AssertTrue('line feed rejected', Raised);
  Raised := False;
  try
    Doc.InsertText(DocPos(0, 0, 0), UnicodeString(WideChar($D835)));
  except
    on EDocumentError do Raised := True;
  end;
  AssertTrue('lone surrogate rejected', Raised);
  AssertEquals('nothing was inserted', 0, Doc.Paragraphs[0].Count);
end;

procedure TTextEditingTests.InvalidPositionsAreRejected;

  procedure ExpectInvalid(const AMessage: string; const Pos: TDocumentPosition);
  var
    Raised: Boolean;
  begin
    Raised := False;
    try
      Doc.InsertText(Pos, 'x');
    except
      on EDocumentError do Raised := True;
    end;
    AssertTrue(AMessage, Raised);
  end;

begin
  BuildHelloWorld(Doc);
  ExpectInvalid('paragraph too large', DocPos(5, 0, 0));
  ExpectInvalid('negative paragraph', DocPos(-1, 0, 0));
  ExpectInvalid('element too large', DocPos(0, 9, 0));
  ExpectInvalid('offset beyond text', DocPos(0, 0, 99));
  ExpectInvalid('offset inside a code', DocPos(0, 1, 1));
  ExpectInvalid('offset at the end position', DocPos(0, 5, 1));
  AssertTrue('valid end position', Doc.IsValidPosition(DocPos(0, 5, 0)));
end;

procedure TTextEditingTests.ComparePositionsTreatsEquivalentPointsAsEqual;
begin
  BuildHelloWorld(Doc);
  { End of "Hello " is the same point as the start of the BOLD ON code. }
  AssertEquals('equivalent', 0, Doc.ComparePositions(DocPos(0, 0, 6), DocPos(0, 1, 0)));
  AssertEquals('before', -1, Doc.ComparePositions(DocPos(0, 0, 5), DocPos(0, 1, 0)));
  AssertEquals('after', 1, Doc.ComparePositions(DocPos(0, 2, 3), DocPos(0, 2, 1)));
  AssertEquals('end of paragraph', 0, Doc.ComparePositions(DocPos(0, 4, 1), DocPos(0, 5, 0)));
end;

{ TCodeEditingTests }

procedure TCodeEditingTests.InsertCodeSplitsText;
var
  Pos: TDocumentPosition;
begin
  Doc.InsertText(DocPos(0, 0, 0), 'Hello world');
  Pos := Doc.InsertCode(DocPos(0, 0, 6), ToggleOn(tgBold));
  AssertU('reveal', 'Hello [BOLD ON]world[PARA]', Reveal);
  AssertEquals('three elements', 3, Doc.Paragraphs[0].Count);
  AssertPos('position after the code', DocPos(0, 2, 0), Pos);
end;

procedure TCodeEditingTests.InsertCodeAtBoundaries;
begin
  Doc.InsertText(DocPos(0, 0, 0), 'ab');
  Doc.InsertCode(DocPos(0, 0, 0), ToggleOn(tgBold));
  AssertU('start', '[BOLD ON]ab[PARA]', Reveal);
  Doc.InsertCode(DocPos(0, 2, 0), ToggleOff(tgBold));
  AssertU('end', '[BOLD ON]ab[BOLD OFF][PARA]', Reveal);
end;

procedure TCodeEditingTests.InsertCodeRejectsText;
var
  Raised: Boolean;
begin
  Raised := False;
  try
    Doc.InsertCode(DocPos(0, 0, 0), TTextElement.Create('x'));
  except
    on EDocumentError do Raised := True;
  end;
  AssertTrue('text is not a code', Raised);
  AssertEquals('unchanged', 0, Doc.Paragraphs[0].Count);
end;

procedure TCodeEditingTests.DeleteRangeWithinParagraphRemovesTextAndCodes;
var
  Pos: TDocumentPosition;
begin
  BuildHelloWorld(Doc);
  { From "Hel|lo " to "wo|rld": removes "lo ", BOLD ON and "wo". }
  Pos := Doc.DeleteRange(DocPos(0, 0, 3), DocPos(0, 2, 2));
  AssertU('reveal', 'Helrld[BOLD OFF]![PARA]', Reveal);
  AssertPos('join position', DocPos(0, 0, 3), Pos);
end;

procedure TCodeEditingTests.DeleteRangeIsOrderInsensitive;
begin
  BuildHelloWorld(Doc);
  Doc.DeleteRange(DocPos(0, 2, 2), DocPos(0, 0, 3));
  AssertU('reveal', 'Helrld[BOLD OFF]![PARA]', Reveal);
end;

procedure TCodeEditingTests.DeleteRangeAcrossParagraphs;
var
  Pos: TDocumentPosition;
begin
  Doc.InsertText(DocPos(0, 0, 0), 'Hello');
  Doc.AppendParagraph;
  Doc.AppendText(Doc.Paragraphs[1], 'World');
  Doc.AppendParagraph;
  Doc.AppendText(Doc.Paragraphs[2], 'Again');
  Pos := Doc.DeleteRange(DocPos(0, 0, 3), DocPos(2, 0, 2));
  AssertEquals('one paragraph left', 1, Doc.ParagraphCount);
  AssertU('text', 'Helain', Doc.Paragraphs[0].PlainText);
  AssertEquals('joined into one element', 1, Doc.Paragraphs[0].Count);
  AssertPos('join position', DocPos(0, 0, 3), Pos);
end;

procedure TCodeEditingTests.DeleteRangeOfEverythingLeavesOneEmptyParagraph;
begin
  Doc.InsertText(DocPos(0, 0, 0), 'Hello');
  Doc.AppendParagraph;
  Doc.AppendText(Doc.Paragraphs[1], 'x');
  Doc.DeleteRange(DocPos(0, 0, 0), DocPos(1, 1, 0));
  AssertEquals('paragraphs', 1, Doc.ParagraphCount);
  AssertEquals('elements', 0, Doc.Paragraphs[0].Count);
end;

procedure TCodeEditingTests.DeleteRangeOfEquivalentPositionsDoesNothing;
begin
  BuildHelloWorld(Doc);
  Doc.DeleteRange(DocPos(0, 0, 6), DocPos(0, 1, 0));
  AssertU('unchanged', 'Hello [BOLD ON]world[BOLD OFF]![PARA]', Reveal);
end;

procedure TCodeEditingTests.SplitAndMergeParagraph;
var
  Pos: TDocumentPosition;
begin
  Doc.InsertText(DocPos(0, 0, 0), 'Hello world');
  Pos := Doc.SplitParagraph(DocPos(0, 0, 5));
  AssertPos('start of new paragraph', DocPos(1, 0, 0), Pos);
  AssertEquals('two paragraphs', 2, Doc.ParagraphCount);
  AssertU('first', 'Hello', Doc.Paragraphs[0].PlainText);
  AssertU('second', ' world', Doc.Paragraphs[1].PlainText);
  Pos := Doc.MergeWithNext(0);
  AssertEquals('one paragraph', 1, Doc.ParagraphCount);
  AssertEquals('text re-joined', 1, Doc.Paragraphs[0].Count);
  AssertU('text', 'Hello world', Doc.Paragraphs[0].PlainText);
  AssertPos('join position', DocPos(0, 0, 5), Pos);
end;

procedure TCodeEditingTests.MergeLastParagraphIsRejected;
var
  Raised: Boolean;
begin
  Raised := False;
  try
    Doc.MergeWithNext(0);
  except
    on EDocumentError do Raised := True;
  end;
  AssertTrue('nothing to merge', Raised);
end;

procedure TCodeEditingTests.ElementIDsStayUniqueThroughEdits;
begin
  BuildHelloWorld(Doc);
  Doc.InsertCode(DocPos(0, 0, 2), ToggleOn(tgItalic));
  { After the code insert: "He", ITALIC ON, "llo ", ...; split inside "llo ". }
  Doc.SplitParagraph(DocPos(0, 2, 2));
  Doc.InsertText(DocPos(1, 0, 0), 'abc');
  Doc.DeleteRange(DocPos(0, 0, 1), DocPos(1, 0, 2));
  Doc.SplitParagraph(DocPos(0, 0, 1));
  Doc.MergeWithNext(0);
  AssertTrue('ids unique and non-zero', ElementIDsUnique(Doc));
end;

{ TFormattingTests }

procedure TFormattingTests.FormattingAtPositions;
begin
  BuildHelloWorld(Doc);
  AssertFalse('start', Doc.GetFormattingAt(DocPos(0, 0, 0)).Bold);
  AssertFalse('inside "Hello "', Doc.GetFormattingAt(DocPos(0, 0, 3)).Bold);
  AssertFalse('just before BOLD ON', Doc.GetFormattingAt(DocPos(0, 1, 0)).Bold);
  AssertTrue('start of "world"', Doc.GetFormattingAt(DocPos(0, 2, 0)).Bold);
  AssertTrue('inside "world"', Doc.GetFormattingAt(DocPos(0, 2, 3)).Bold);
  AssertTrue('just before BOLD OFF', Doc.GetFormattingAt(DocPos(0, 3, 0)).Bold);
  AssertFalse('start of "!"', Doc.GetFormattingAt(DocPos(0, 4, 0)).Bold);
  AssertFalse('end of paragraph', Doc.GetFormattingAt(DocPos(0, 5, 0)).Bold);
end;

procedure TFormattingTests.SourceOfAPropertyIsTheCodeThatSetIt;
var
  State: TFormattingState;
begin
  BuildHelloWorld(Doc);
  State := Doc.GetFormattingAt(DocPos(0, 2, 0));
  AssertTrue('bold from an inline code', State.Sources[fpBold].Origin = poInline);
  AssertTrue('the BOLD ON code', State.Sources[fpBold].ElementID = Doc.Paragraphs[0][1].ID);
  AssertTrue('font is a default', State.Sources[fpFontFamily].Origin = poDefault);
end;

procedure TFormattingTests.DeletingBoldOffMakesFollowingTextBold;
begin
  { The key question from the design discussion: what happens to the text
    after a deleted BOLD OFF?  Decision: it stays bold, because state
    carries until the next code (WordPerfect behavior). }
  BuildHelloWorld(Doc);
  Doc.RemoveElement(0, 3);
  AssertU('reveal', 'Hello [BOLD ON]world![PARA]', Reveal);
  AssertEquals('"world" and "!" joined', 3, Doc.Paragraphs[0].Count);
  AssertTrue('"!" is now bold', Doc.GetFormattingAt(DocPos(0, 2, 5)).Bold);
end;

procedure TFormattingTests.InsertingBoldOffEndsTheBoldRegionAgain;
begin
  BuildHelloWorld(Doc);
  Doc.RemoveElement(0, 3);
  Doc.InsertCode(DocPos(0, 2, 5), ToggleOff(tgBold));
  AssertU('restored', 'Hello [BOLD ON]world[BOLD OFF]![PARA]', Reveal);
  AssertFalse('"!" is plain again', Doc.GetFormattingAt(DocPos(0, 4, 0)).Bold);
end;

procedure TFormattingTests.FormattingCarriesAcrossParagraphs;
begin
  Doc.AppendElement(Doc.Paragraphs[0], ToggleOn(tgItalic));
  Doc.AppendText(Doc.Paragraphs[0], 'one');
  Doc.AppendParagraph;
  Doc.AppendText(Doc.Paragraphs[1], 'two');
  AssertTrue('italic carries into paragraph 2', Doc.GetFormattingAt(DocPos(1, 0, 0)).Italic);
  AssertFalse('bold was never set', Doc.GetFormattingAt(DocPos(1, 0, 0)).Bold);
end;

procedure TFormattingTests.SplittingInsideBoldKeepsBoldInNewParagraph;
begin
  BuildHelloWorld(Doc);
  Doc.SplitParagraph(DocPos(0, 2, 3));
  AssertU('reveal', 'Hello [BOLD ON]wor[PARA]' + #10 + 'ld[BOLD OFF]![PARA]', Reveal);
  AssertTrue('start of new paragraph', Doc.GetFormattingAt(DocPos(1, 0, 0)).Bold);
  AssertTrue('before BOLD OFF', Doc.GetFormattingAt(DocPos(1, 1, 0)).Bold);
  AssertFalse('after BOLD OFF', Doc.GetFormattingAt(DocPos(1, 2, 0)).Bold);
end;

procedure TFormattingTests.RelativeSizeFollowsTheBaseSize;
var
  D: TDocumentDefaults;
  State: TFormattingState;
begin
  Doc.AppendElement(Doc.Paragraphs[0], TFontSizeElement.Create(RelativeSize(150)));
  Doc.AppendText(Doc.Paragraphs[0], 'Title');
  State := Doc.GetFormattingAt(DocPos(0, 1, 0));
  AssertEquals('150% of 12pt', 18.0, EffectiveFontPoints(State, Doc.Defaults), 1e-9);
  D := Doc.Defaults;
  D.BaseFontSize := 11;
  Doc.Defaults := D;
  State := Doc.GetFormattingAt(DocPos(0, 1, 0));
  AssertEquals('150% of 11pt', 16.5, EffectiveFontPoints(State, Doc.Defaults), 1e-9);
  AssertTrue('mode is still relative', State.FontSize.Mode = fsmRelative);
end;

procedure TFormattingTests.AbsoluteSizeIsIndependentOfTheBaseSize;
var
  D: TDocumentDefaults;
  State: TFormattingState;
begin
  Doc.AppendElement(Doc.Paragraphs[0], TFontSizeElement.Create(AbsoluteSize(10)));
  Doc.AppendText(Doc.Paragraphs[0], 'small');
  Doc.AppendElement(Doc.Paragraphs[0], TFontSizeElement.Create(RelativeSize(200)));
  Doc.AppendText(Doc.Paragraphs[0], 'big');
  D := Doc.Defaults;
  D.BaseFontSize := 12;
  Doc.Defaults := D;
  State := Doc.GetFormattingAt(DocPos(0, 1, 0));
  AssertEquals('absolute', 10.0, EffectiveFontPoints(State, Doc.Defaults), 1e-9);
  { A relative size resolves against the document base size, not against the
    preceding absolute size.  See docs/DESIGN-NOTES.md. }
  State := Doc.GetFormattingAt(DocPos(0, 3, 0));
  AssertEquals('200% of the base', 24.0, EffectiveFontPoints(State, Doc.Defaults), 1e-9);
end;

procedure TFormattingTests.LanguageAndDirectionAreSeparateProperties;
var
  State: TFormattingState;
  P: TParagraph;
begin
  P := Doc.Paragraphs[0];
  Doc.AppendElement(P, TLanguageElement.Create('he-IL'));
  Doc.AppendText(P, 'a');
  Doc.AppendElement(P, TDirectionElement.Create(tdRTL));
  Doc.AppendText(P, 'b');
  State := Doc.GetFormattingAt(DocPos(0, 2, 0));
  AssertU('language set', 'he-IL', State.Language);
  AssertTrue('direction still default', State.Direction = tdLTR);
  State := Doc.GetFormattingAt(DocPos(0, 4, 0));
  AssertU('language kept', 'he-IL', State.Language);
  AssertTrue('direction set', State.Direction = tdRTL);
end;

{ TFontSizeParseTests }

procedure TFontSizeParseTests.ParsesPointsPercentAndBareNumbers;
var
  S: TFontSize;
begin
  AssertTrue('12pt', TryParseFontSize('12pt', S));
  AssertTrue('absolute', S.Mode = fsmAbsolute);
  AssertEquals('value', 12.0, S.Value, 1e-9);
  AssertTrue('150%', TryParseFontSize(' 150 % ', S));
  AssertTrue('relative', S.Mode = fsmRelative);
  AssertEquals('percent', 150.0, S.Value, 1e-9);
  AssertTrue('10.5 pt', TryParseFontSize('10.5 PT', S));
  AssertEquals('fraction', 10.5, S.Value, 1e-9);
  AssertTrue('bare number is points', TryParseFontSize('14', S));
  AssertTrue('bare absolute', S.Mode = fsmAbsolute);
end;

procedure TFontSizeParseTests.RejectsGarbageAndNonPositiveSizes;
var
  S: TFontSize;
begin
  AssertFalse('empty', TryParseFontSize('', S));
  AssertFalse('text', TryParseFontSize('big', S));
  AssertFalse('zero', TryParseFontSize('0pt', S));
  AssertFalse('negative', TryParseFontSize('-5%', S));
  AssertFalse('huge', TryParseFontSize('99999', S));
  AssertFalse('comma decimal', TryParseFontSize('10,5pt', S));
end;

procedure TFontSizeParseTests.RoundTripsWithFontSizeToStr;
var
  S, T: TFontSize;
begin
  S := RelativeSize(133.5);
  AssertTrue('parse', TryParseFontSize(FontSizeToStr(S), T));
  AssertTrue('same', FontSizeEquals(S, T));
  S := AbsoluteSize(9.25);
  AssertTrue('parse', TryParseFontSize(FontSizeToStr(S), T));
  AssertTrue('same', FontSizeEquals(S, T));
end;

{ TNormalizeTests }

procedure BuildRedundantDocument(Doc: TDocument);
var
  P: TParagraph;
begin
  P := Doc.Paragraphs[0];
  Doc.AppendElement(P, ToggleOff(tgBold));                           { redundant }
  Doc.AppendElement(P, TFontSizeElement.Create(RelativeSize(100)));  { redundant }
  Doc.AppendText(P, 'Hello');
  Doc.AppendElement(P, ToggleOn(tgBold));
  Doc.AppendText(P, 'a');
  Doc.AppendElement(P, ToggleOn(tgBold));                            { redundant }
  Doc.AppendText(P, 'b');
  Doc.AppendElement(P, ToggleOff(tgBold));
end;

procedure TNormalizeTests.RemovesRedundantCodesAndMergesText;
var
  Removed: Integer;
begin
  BuildRedundantDocument(Doc);
  Removed := Doc.Normalize;
  AssertEquals('removed', 3, Removed);
  AssertU('reveal', 'Hello[BOLD ON]ab[BOLD OFF][PARA]', Reveal);
  AssertEquals('second pass finds nothing', 0, Doc.Normalize);
end;

procedure TNormalizeTests.NormalizeDoesNotChangeEffectiveFormatting;
var
  Before, After: Boolean;
begin
  BuildRedundantDocument(Doc);
  { "b" is the last text element before normalization: index 6. }
  Before := Doc.GetFormattingAt(DocPos(0, 6, 0)).Bold;
  Doc.Normalize;
  { After normalization "ab" is element 2; "b" starts one code point in. }
  After := Doc.GetFormattingAt(DocPos(0, 2, 1)).Bold;
  AssertTrue('bold before', Before);
  AssertTrue('bold after', After);
end;

procedure TNormalizeTests.NormalizeKeepsUnknownElements;
begin
  Doc.AppendElement(Doc.Paragraphs[0], TUnknownElement.Create('future', '<future/>'));
  Doc.AppendText(Doc.Paragraphs[0], 'x');
  AssertEquals('nothing removed', 0, Doc.Normalize);
  AssertEquals('both kept', 2, Doc.Paragraphs[0].Count);
end;

procedure TNormalizeTests.NormalizeKeepsPageBreaks;
begin
  Doc.AppendText(Doc.Paragraphs[0], 'a');
  Doc.AppendElement(Doc.Paragraphs[0], TPageBreakElement.Create);
  Doc.AppendElement(Doc.Paragraphs[0], TPageBreakElement.Create);
  AssertEquals('a page break changes no formatting but is content', 0, Doc.Normalize);
  AssertEquals('both kept', 3, Doc.Paragraphs[0].Count);
end;

initialization
  RegisterTest(TTextEditingTests);
  RegisterTest(TCodeEditingTests);
  RegisterTest(TFormattingTests);
  RegisterTest(TNormalizeTests);
  RegisterTest(TFontSizeParseTests);

end.
