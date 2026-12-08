unit TestSmartQuotes;

{ Smart quotes: the rule, the marks by language, typing (and Undo giving
  back the straight quote), converting existing quotes both ways, and Find
  treating curly and straight quotes alike. }

{$I defines.inc}

interface

uses
  SysUtils, fpcunit, testregistry, DocumentTokens, DocumentModel, EditCommands,
  Editor, TextSearch, SmartQuotes, TestHelpers;

type
  TSmartQuoteRuleTests = class(TTestCase)
  published
    procedure OpensAfterSpaceAndAtStart;
    procedure ClosesAfterAWord;
    procedure ApostropheInAWord;
    procedure NestedQuotes;
    procedure MarksByLanguage;
    procedure GermanClosingMarksDoNotOpen;
    procedure StraightensEveryMark;
  end;

  TSmartQuoteEditorTests = class(TTestCase)
  private
    Doc: TDocument;
    Ed: TEditor;
    procedure TypeKeys(const S: UnicodeString);
    function Text0: UnicodeString;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TypingCurlsQuotes;
    procedure OffTypesStraightQuotes;
    procedure UndoGivesBackTheStraightQuote;
    procedure TypingOverASelection;
    procedure LanguageCodeChangesTheMarks;
    procedure ConvertTheWholeDocument;
    procedure ConvertKeepsCodesAndIsOneUndoStep;
    procedure ConvertOnlyTheSelection;
    procedure StraightenBack;
    procedure FindIgnoresTheKindOfQuote;
  end;

implementation

const
  LDQ = WideChar($201C);   { “ }
  RDQ = WideChar($201D);   { ” }
  LSQ = WideChar($2018);   { ‘ }
  RSQ = WideChar($2019);   { ’ }

function En: TQuoteStyle;
begin
  Result := QuoteStyleFor('en-US');
end;

{ ---- the rule ---- }

procedure TSmartQuoteRuleTests.OpensAfterSpaceAndAtStart;
begin
  AssertTrue('at the start', SmartQuote('"', 0, En) = LDQ);
  AssertTrue('after a space', SmartQuote('"', Ord(' '), En) = LDQ);
  AssertTrue('after a bracket', SmartQuote('"', Ord('('), En) = LDQ);
  AssertTrue('after an em dash', SmartQuote('"', $2014, En) = LDQ);
  AssertTrue('after a hard space', SmartQuote('''', $A0, En) = LSQ);
end;

procedure TSmartQuoteRuleTests.ClosesAfterAWord;
begin
  AssertTrue('after a letter', SmartQuote('"', Ord('d'), En) = RDQ);
  AssertTrue('after a full stop', SmartQuote('"', Ord('.'), En) = RDQ);
  AssertTrue('single after punctuation', SmartQuote('''', Ord('!'), En) = RSQ);
end;

procedure TSmartQuoteRuleTests.ApostropheInAWord;
begin
  AssertTrue('don''t', SmartQuote('''', Ord('n'), En) = ApostropheChar);
  AssertTrue('1990''s', SmartQuote('''', Ord('0'), En) = ApostropheChar);
  AssertTrue('after an accented letter', SmartQuote('''', $E9, En) = ApostropheChar);
  { German closes single quotes with ‘ but its apostrophe is still ’. }
  AssertTrue('German apostrophe', SmartQuote('''', Ord('t'), QuoteStyleFor('de')) = ApostropheChar);
end;

procedure TSmartQuoteRuleTests.NestedQuotes;
begin
  AssertTrue('single just inside a double', SmartQuote('''', Ord(LDQ), En) = LSQ);
  AssertTrue('double just inside a single', SmartQuote('"', Ord(LSQ), En) = LDQ);
end;

procedure TSmartQuoteRuleTests.MarksByLanguage;
var
  S: TQuoteStyle;
begin
  S := QuoteStyleFor('de-DE');
  AssertEquals('German opens low', $201E, Ord(S.OpenDouble));
  AssertEquals('German closes high', $201C, Ord(S.CloseDouble));
  S := QuoteStyleFor('fr');
  AssertEquals('French guillemets', $00AB, Ord(S.OpenDouble));
  S := QuoteStyleFor('ru-RU');
  AssertEquals('Russian guillemets', $00BB, Ord(S.CloseDouble));
  AssertEquals('Russian inner opens low', $201E, Ord(S.OpenSingle));
  S := QuoteStyleFor('pl');
  AssertEquals('Polish closes high right', $201D, Ord(S.CloseDouble));
  S := QuoteStyleFor('pt-BR');
  AssertEquals('Brazilian uses English marks', Ord(LDQ), Ord(S.OpenDouble));
  S := QuoteStyleFor('');
  AssertEquals('no language: English', Ord(LDQ), Ord(S.OpenDouble));
  S := QuoteStyleFor('de_AT');
  AssertEquals('an underscore too', $201E, Ord(S.OpenDouble));
end;

procedure TSmartQuoteRuleTests.GermanClosingMarksDoNotOpen;
var
  S: TQuoteStyle;
begin
  S := QuoteStyleFor('de');
  { „Er sagte ‚Hallo‘“: the " after the closing ‘ closes. }
  AssertEquals('closes after a German closing single', $201C, Ord(SmartQuote('"', $2018, S)));
  AssertEquals('opens after a German opening double', $201A, Ord(SmartQuote('''', $201E, S)));
end;

procedure TSmartQuoteRuleTests.StraightensEveryMark;
begin
  AssertTrue(StraightQuote($201C) = '"');
  AssertTrue(StraightQuote($201E) = '"');
  AssertTrue(StraightQuote($00BB) = '"');
  AssertTrue(StraightQuote($2019) = '''');
  AssertTrue(StraightQuote($203A) = '''');
  AssertTrue(StraightQuote(Ord('"')) = '"');
  AssertTrue('not a quote', StraightQuote(Ord('a')) = #0);
end;

{ ---- in the editor ---- }

procedure TSmartQuoteEditorTests.SetUp;
begin
  Doc := TDocument.Create;
  Ed := TEditor.Create(Doc);
  Ed.SmartQuotes := True;
end;

procedure TSmartQuoteEditorTests.TearDown;
begin
  Ed.Free;
  Doc.Free;
end;

{ Each character as a key press. }
procedure TSmartQuoteEditorTests.TypeKeys(const S: UnicodeString);
var
  I: Integer;
begin
  for I := 1 to Length(S) do
    Ed.TypeKey(S[I]);
end;

function TSmartQuoteEditorTests.Text0: UnicodeString;
begin
  Result := Doc.Paragraphs[0].PlainText;
end;

procedure TSmartQuoteEditorTests.TypingCurlsQuotes;
begin
  TypeKeys('She said "don''t" and ''no''.');
  AssertU('She said ' + LDQ + 'don' + RSQ + 't' + RDQ + ' and ' + LSQ + 'no' + RSQ + '.', Text0);
  AssertInvariants('after typing', Doc);
end;

procedure TSmartQuoteEditorTests.OffTypesStraightQuotes;
begin
  Ed.SmartQuotes := False;
  TypeKeys('5''10"');
  AssertU('5''10"', Text0);
end;

procedure TSmartQuoteEditorTests.UndoGivesBackTheStraightQuote;
begin
  TypeKeys('5''10');
  AssertU('5' + RSQ + '10', Text0);
  TypeKeys('"');
  AssertU('curled', '5' + RSQ + '10' + RDQ, Text0);
  Ed.Undo;
  AssertU('one undo: the straight quote back', '5' + RSQ + '10"', Text0);
  AssertEquals('the caret after it', 5, Ed.TextColumnOf(Ed.Caret));
  { Typing on after the undo is ordinary typing. }
  TypeKeys(' tall');
  AssertU('5' + RSQ + '10" tall', Text0);
  AssertInvariants('after undo and typing', Doc);
end;

procedure TSmartQuoteEditorTests.TypingOverASelection;
begin
  TypeKeys('say word now');
  Ed.SelectTextRange(0, 4, 8);      { "word" }
  TypeKeys('"');
  AssertU('the selection replaced by an opening mark', 'say ' + LDQ + ' now', Text0);
end;

procedure TSmartQuoteEditorTests.LanguageCodeChangesTheMarks;
var
  P: TParagraph;
begin
  P := Doc.Paragraphs[0];
  Doc.AppendElement(P, TLanguageElement.Create('de-DE'));
  Ed.ResetState;
  Ed.MoveDocumentEnd(False);
  TypeKeys('"Ja"');
  AssertU(WideChar($201E) + 'Ja' + WideChar($201C), P.PlainText);
end;

procedure TSmartQuoteEditorTests.ConvertTheWholeDocument;
begin
  Ed.SmartQuotes := False;
  TypeKeys('"Hi," she said. ''Don''t.''');
  Ed.InsertParagraphBreak;
  TypeKeys('(''quoted'')');
  Ed.SetCaretAtTextColumn(0, 3, False);
  AssertEquals('changed: five and two', 7, Ed.ConvertQuotes(True));
  AssertU(LDQ + 'Hi,' + RDQ + ' she said. ' + LSQ + 'Don' + RSQ + 't.' + RSQ, Text0);
  AssertU('(' + LSQ + 'quoted' + RSQ + ')', Doc.Paragraphs[1].PlainText);
  AssertEquals('the caret put back', 3, Ed.TextColumnOf(Ed.Caret));
  AssertEquals('nothing more to convert', 0, Ed.ConvertQuotes(True));
end;

procedure TSmartQuoteEditorTests.ConvertKeepsCodesAndIsOneUndoStep;
var
  P: TParagraph;
begin
  { "a" BOLD ON "b": the code right after the opening quote stays. }
  P := Doc.Paragraphs[0];
  Doc.AppendText(P, '"a');
  Doc.AppendElement(P, ToggleOn(tgBold));
  Doc.AppendText(P, 'b"');
  Ed.ResetState;
  AssertEquals(2, Ed.ConvertQuotes(True));
  AssertU(LDQ + 'ab' + RDQ, P.PlainText);
  AssertEquals('still three elements', 3, P.Count);
  AssertTrue('the code is still second', P[1] is TToggleElement);
  AssertInvariants('after converting', Doc);
  Ed.Undo;
  AssertU('one undo step', '"ab"', P.PlainText);
end;

procedure TSmartQuoteEditorTests.ConvertOnlyTheSelection;
begin
  Ed.SmartQuotes := False;
  TypeKeys('"one" "two"');
  Ed.SelectTextRange(0, 6, 11);
  AssertEquals(2, Ed.ConvertQuotes(True));
  AssertU('"one" ' + LDQ + 'two' + RDQ, Text0);
  AssertTrue('the selection is kept', Ed.HasSelection);
  AssertU('two', '' + LDQ + 'two' + RDQ, Ed.SelectedText);
end;

procedure TSmartQuoteEditorTests.StraightenBack;
begin
  TypeKeys('"don''t"');
  AssertEquals(3, Ed.ConvertQuotes(False));
  AssertU('"don''t"', Text0);
  AssertEquals('nothing left to straighten', 0, Ed.ConvertQuotes(False));
end;

procedure TSmartQuoteEditorTests.FindIgnoresTheKindOfQuote;
var
  O: TFindOptions;
  At: Integer;
begin
  O.MatchCase := False;
  O.WholeWord := False;
  AssertTrue('straight finds curly',
    FindInText(ToCodePoints('I don' + RSQ + 't know'), ToCodePoints('don''t'), 0, False, O, At));
  AssertEquals(2, At);
  AssertTrue('curly finds straight',
    FindInText(ToCodePoints('say "hi"'), ToCodePoints(LDQ + 'hi' + RDQ), 0, False, O, At));
  AssertFalse('a guillemet is not a straight quote',
    FindInText(ToCodePoints(WideChar($00AB) + 'hi'), ToCodePoints('"hi'), 0, False, O, At));
end;

initialization
  RegisterTest(TSmartQuoteRuleTests);
  RegisterTest(TSmartQuoteEditorTests);
end.
