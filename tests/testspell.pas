unit TestSpell;

{ Tests for the spelling check: the words it looks at, the minimal change,
  the check itself over a word-list speller, and (when the Hunspell library
  and an en_US dictionary are installed) the Hunspell binding. }

{$I defines.inc}

interface

uses
  SysUtils, Classes, fpcunit, testregistry, DocumentTokens, DocumentModel,
  Editor, TextSearch, SpellWords, SpellCheck, Hunspell, TestHelpers;

type
  TSpellWordTests = class(TTestCase)
  private
    function WordsOf(const AText: UnicodeString; ASkipCaps: Boolean = False): UnicodeString;
  published
    procedure SplitsAtSpacesAndPunctuation;
    procedure SoftHyphenStaysInTheWord;
    procedure HyphensAndHardSpacesSplit;
    procedure ApostrophesOnlyBetweenLetters;
    procedure DigitsAndSingleLettersAreSkipped;
    procedure AddressesAreSkipped;
    procedure CapitalsSkippedWhenAsked;
    procedure ColumnInsideAWordFindsItWhole;
    procedure CommonEndsOfTwoWords;
    procedure ApostropheForms;
  end;

  TSpellSessionTests = class(TTestCase)
  private
    Doc: TDocument;
    Ed: TEditor;
    Speller: TListSpeller;
    Skipped: TStringList;
    Session: TSpellSession;
    procedure Load(const AText: UnicodeString);
    procedure StartSession;
    function Remaining: UnicodeString;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure FindsUnknownWordsInOrder;
    procedure WrapsFromTheCaret;
    procedure SelectionChecksOnlyTheSelection;
    procedure ChangeIsOneUndoStep;
    procedure ChangeKeepsACodeInsideTheWord;
    procedure ChangeWithInsertionKeepsTheCode;
    procedure ChangeAllIsOneUndoStep;
    procedure SkipAllAndAdd;
    procedure WordWithSoftHyphenIsChanged;
    procedure TypographicApostrophesInSuggestions;
    procedure EditingByHandCarriesOn;
    procedure ButtonsAfterAnEditDoNothing;
    procedure SwitchingSpellerChecksTheWordAgain;
    procedure WordAtAColumn;
    procedure ChangeWordFromTheMenu;
  end;

  TSpellContentTests = class(TTestCase)
  private
    Doc: TDocument;
    Ed: TEditor;
    Speller: TListSpeller;
    Skipped: TStringList;
    Session: TSpellSession;
    function Content(const AText: UnicodeString): TDocument;
    { Body "teh cat", Header A "hedaer cat" at the start, a footnote
      "dgo on mat" at the end. }
    procedure BuildSample;
    function CodeText(AKind: TInlineKind): UnicodeString;
    function Remaining: UnicodeString;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure HeadersAndNotesComeAfterTheBody;
    procedure ChangeInANoteIsWrittenBackAsOneUndoStep;
    procedure ChangeAllReachesHeadersAndNotes;
    procedure ChangeAllFromANoteGoesOnInIt;
    procedure SelectionLimitsTheNotes;
    procedure UndoMeanwhileStartsTheNoteAgain;
    procedure TheNoteNumberIsSelected;
  end;

  THunspellTests = class(TTestCase)
  published
    procedure ChecksAndSuggestsWithEnUS;
  end;

implementation

{ ---- words ---- }

function TSpellWordTests.WordsOf(const AText: UnicodeString; ASkipCaps: Boolean): UnicodeString;
var
  A: TCodePoints;
  W: TSpellWord;
  O: TSpellWordOptions;
  Col: Integer;
begin
  O.SkipAllCaps := ASkipCaps;
  A := ToCodePoints(AText);
  Result := '';
  Col := 0;
  while NextSpellWord(A, Col, O, W) do
  begin
    if Result <> '' then
      Result := Result + '|';
    Result := Result + W.Word;
    Col := W.Till;
  end;
end;

procedure TSpellWordTests.SplitsAtSpacesAndPunctuation;
begin
  AssertU('Hello|world|again', WordsOf('Hello, world!  (again)'));
  AssertU('', WordsOf(''));
  AssertU('', WordsOf('... --- !!!'));
end;

procedure TSpellWordTests.SoftHyphenStaysInTheWord;
var
  A: TCodePoints;
  W: TSpellWord;
  O: TSpellWordOptions;
begin
  O.SkipAllCaps := False;
  A := ToCodePoints('nec' + WideChar($AD) + 'essary.');
  AssertTrue(NextSpellWord(A, 0, O, W));
  AssertU('necessary', W.Word);
  AssertEquals('from', 0, W.From);
  AssertEquals('till covers the soft hyphen', 10, W.Till);
  { A soft hyphen at the end of a word is not part of it. }
  AssertU('word', WordsOf('word' + WideChar($AD)));
end;

procedure TSpellWordTests.HyphensAndHardSpacesSplit;
begin
  AssertU('well|known', WordsOf('well-known'));
  AssertU('well|known', WordsOf('well' + WideChar($2011) + 'known'));
  AssertU('ten|dollars', WordsOf('ten' + WideChar($A0) + 'dollars'));
end;

procedure TSpellWordTests.ApostrophesOnlyBetweenLetters;
begin
  AssertU('don''t|stop', WordsOf('don''t stop'));
  AssertU('don' + WideChar($2019) + 't', WordsOf('don' + WideChar($2019) + 't'));
  AssertU('dogs|bones', WordsOf('dogs'' bones'));
  AssertU('quoted', WordsOf('''quoted'''));
end;

procedure TSpellWordTests.DigitsAndSingleLettersAreSkipped;
begin
  AssertU('word', WordsOf('3rd B12 a I word 1999'));
end;

procedure TSpellWordTests.AddressesAreSkipped;
begin
  AssertU('mail|or|see|and|done',
    WordsOf('mail me@example.com or see https://example.org/page and www.test.com done'));
end;

procedure TSpellWordTests.CapitalsSkippedWhenAsked;
begin
  AssertU('NASA|rules', WordsOf('NASA rules'));
  AssertU('rules', WordsOf('NASA rules', True));
  AssertU('Rules', WordsOf('Rules', True));
end;

procedure TSpellWordTests.ColumnInsideAWordFindsItWhole;
var
  A: TCodePoints;
  W: TSpellWord;
  O: TSpellWordOptions;
begin
  O.SkipAllCaps := False;
  A := ToCodePoints('alpha beta gamma');
  AssertTrue(NextSpellWord(A, 8, O, W));
  AssertU('beta', W.Word);
  AssertTrue(NextSpellWord(A, 10, O, W));
  AssertU('a column at the end of a word goes on to the next', 'gamma', W.Word);
  AssertFalse(NextSpellWord(A, 16, O, W));
end;

procedure TSpellWordTests.CommonEndsOfTwoWords;
var
  Pre, Suf: Integer;
begin
  CommonEnds(ToCodePoints('recieve'), ToCodePoints('receive'), Pre, Suf);
  AssertEquals('recieve prefix', 3, Pre);
  AssertEquals('recieve suffix', 2, Suf);
  CommonEnds(ToCodePoints('occured'), ToCodePoints('occurred'), Pre, Suf);
  AssertEquals('occured prefix', 5, Pre);
  AssertEquals('occured suffix', 2, Suf);
  CommonEnds(ToCodePoints('aa'), ToCodePoints('aaa'), Pre, Suf);
  AssertEquals('repeated letters: prefix', 2, Pre);
  AssertEquals('repeated letters: suffix limited', 0, Suf);
  CommonEnds(ToCodePoints('cat'), ToCodePoints('dog'), Pre, Suf);
  AssertEquals(0, Pre);
  AssertEquals(0, Suf);
end;

procedure TSpellWordTests.ApostropheForms;
begin
  AssertU('don''t', DictionaryForm('don' + WideChar($2019) + 't'));
  AssertU('won' + WideChar($2019) + 't', DocumentForm('won''t', 'wont' + WideChar($2019) + 's'));
  AssertU('won''t', DocumentForm('won''t', 'wont'));
end;

{ ---- session ---- }

procedure TSpellSessionTests.SetUp;
var
  W: UnicodeString;
  O: TSpellWordOptions;
begin
  Doc := TDocument.Create;
  Ed := TEditor.Create(Doc);
  Speller := TListSpeller.Create;
  for W in ['the', 'cat', 'sat', 'on', 'mat', 'receive', 'occurred', 'necessary',
    'dog', 'and', 'don''t', 'Paris'] do
    Speller.AddWord(W);
  Skipped := TStringList.Create;
  Skipped.CaseSensitive := True;
  O.SkipAllCaps := True;
  Session := TSpellSession.Create(Ed, Speller, Skipped, O);
end;

procedure TSpellSessionTests.TearDown;
begin
  Session.Free;
  Skipped.Free;
  Speller.Free;
  Ed.Free;
  Doc.Free;
end;

procedure TSpellSessionTests.Load(const AText: UnicodeString);
begin
  Ed.TypeText(AText);
  Ed.MoveDocumentStart(False);
end;

procedure TSpellSessionTests.StartSession;
begin
  Session.Start;
end;

{ The unknown words still found from here on, skipping each. }
function TSpellSessionTests.Remaining: UnicodeString;
begin
  Result := '';
  while Session.FindNext do
  begin
    if Result <> '' then
      Result := Result + '|';
    Result := Result + Session.CurrentWord;
    Session.Skip;
  end;
end;

procedure TSpellSessionTests.FindsUnknownWordsInOrder;
begin
  Load('teh cat sat' + #10 + 'on teh matt');
  StartSession;
  AssertTrue(Session.FindNext);
  AssertU('teh', Session.CurrentWord);
  AssertU('the word is selected', 'teh', Ed.SelectedText);
  Session.Skip;
  AssertU('teh|matt', Remaining);
  AssertTrue(Session.Finished);
  AssertEquals('words checked', 6, Session.WordsChecked);
end;

procedure TSpellSessionTests.WrapsFromTheCaret;
begin
  Load('aaa cat bbb' + #10 + 'ccc');
  Ed.SetCaretAtTextColumn(0, 5, False);   { inside "cat" }
  StartSession;
  AssertU('to the end, then from the start', 'bbb|ccc|aaa', Remaining);
end;

procedure TSpellSessionTests.SelectionChecksOnlyTheSelection;
begin
  Load('aaa bbb ccc ddd');
  Ed.SelectTextRange(0, 5, 10);   { touches "bbb" and "ccc" }
  StartSession;
  AssertFalse(Session.WholeDocument);
  AssertU('bbb|ccc', Remaining);
end;

procedure TSpellSessionTests.ChangeIsOneUndoStep;
begin
  Load('I recieve mail');
  StartSession;
  AssertTrue(Session.FindNext);
  AssertU('recieve', Session.CurrentWord);
  AssertU('receive', Session.Suggestions[0]);
  Session.Change('receive');
  AssertU('I receive mail', Doc.Paragraphs[0].PlainText);
  AssertEquals('caret after the word', 9, Ed.TextColumnOf(Ed.Caret));
  AssertTrue('mail', Session.FindNext);
  AssertU('mail', Session.CurrentWord);
  Ed.Undo;
  AssertU('I recieve mail', Doc.Paragraphs[0].PlainText);
  AssertInvariants('after undo', Doc);
end;

procedure TSpellSessionTests.WordAtAColumn;
var
  W: TSpellWord;
  O: TSpellWordOptions;
begin
  Load('the recieve, NASA mat');
  O.SkipAllCaps := True;
  AssertTrue('at the start', SpellWordAt(Ed, 0, 4, O, W));
  AssertU('recieve', W.Word);
  AssertTrue('inside', SpellWordAt(Ed, 0, 7, O, W));
  AssertU('recieve', W.Word);
  AssertTrue('just after', SpellWordAt(Ed, 0, 11, O, W));
  AssertU('recieve', W.Word);
  AssertEquals(4, W.From);
  AssertEquals(11, W.Till);
  AssertFalse('on the space after the comma', SpellWordAt(Ed, 0, 12, O, W));
  AssertFalse('a word in capitals is not checked', SpellWordAt(Ed, 0, 15, O, W));
  AssertTrue('column 0', SpellWordAt(Ed, 0, 0, O, W));
  AssertU('the', W.Word);
  AssertFalse('no such paragraph', SpellWordAt(Ed, 3, 0, O, W));
end;

procedure TSpellSessionTests.ChangeWordFromTheMenu;
var
  W: TSpellWord;
  O: TSpellWordOptions;
  P: TParagraph;
begin
  P := Doc.Paragraphs[0];
  Doc.AppendText(P, 'I re');
  Doc.AppendElement(P, ToggleOn(tgBold));
  Doc.AppendText(P, 'cieve mail');
  Ed.ResetState;
  O.SkipAllCaps := True;
  AssertTrue(SpellWordAt(Ed, 0, 5, O, W));
  ChangeSpellWord(Ed, 0, W, 'receive');
  AssertU('I receive mail', P.PlainText);
  AssertTrue('the code is still inside the word', P[1] is TToggleElement);
  AssertEquals('caret after the word', 9, Ed.TextColumnOf(Ed.Caret));
  AssertInvariants('after the change', Doc);
  Ed.Undo;
  AssertU('one undo step', 'I recieve mail', P.PlainText);
end;

procedure TSpellSessionTests.ChangeKeepsACodeInsideTheWord;
var
  P: TParagraph;
begin
  P := Doc.Paragraphs[0];
  Doc.AppendText(P, 're');
  Doc.AppendElement(P, ToggleOn(tgBold));
  Doc.AppendText(P, 'cieve');
  Ed.ResetState;
  StartSession;
  AssertTrue(Session.FindNext);
  AssertU('recieve', Session.CurrentWord);
  Session.Change('receive');
  AssertU('receive', P.PlainText);
  AssertEquals('three elements', 3, P.Count);
  AssertTrue('the code is still second', P[1] is TToggleElement);
  AssertU('before the code', 're', TTextElement(P[0]).Text);
  AssertInvariants('after the change', Doc);
end;

procedure TSpellSessionTests.ChangeWithInsertionKeepsTheCode;
var
  P: TParagraph;
begin
  { "occur" BOLD "ed" -> "occurred": the "r" goes in before the code. }
  P := Doc.Paragraphs[0];
  Doc.AppendText(P, 'occur');
  Doc.AppendElement(P, ToggleOn(tgBold));
  Doc.AppendText(P, 'ed');
  Ed.ResetState;
  StartSession;
  AssertTrue(Session.FindNext);
  Session.Change('occurred');
  AssertU('occurred', P.PlainText);
  AssertEquals(3, P.Count);
  AssertU('occurr', TTextElement(P[0]).Text);
  AssertInvariants('after the change', Doc);
end;

procedure TSpellSessionTests.ChangeAllIsOneUndoStep;
begin
  Load('teh cat and teh dog' + #10 + 'teh mat, tehx');
  Ed.SetCaretAtTextColumn(0, 8, False);   { after "cat " }
  StartSession;
  AssertTrue(Session.FindNext);
  AssertU('teh', Session.CurrentWord);
  AssertEquals('the second one, from the caret', 12, Ed.TextColumnOf(Ed.Anchor));
  AssertEquals('changed', 3, Session.ChangeAll('the'));
  AssertU('the cat and the dog', Doc.Paragraphs[0].PlainText);
  AssertU('the mat, tehx', Doc.Paragraphs[1].PlainText);
  AssertEquals('caret after the current word', 15, Ed.TextColumnOf(Ed.Caret));
  AssertU('tehx', Remaining);
  Ed.Undo;
  AssertU('teh cat and teh dog', Doc.Paragraphs[0].PlainText);
  AssertU('teh mat, tehx', Doc.Paragraphs[1].PlainText);
end;

procedure TSpellSessionTests.SkipAllAndAdd;
begin
  Load('foo bar foo bar baz');
  StartSession;
  AssertTrue(Session.FindNext);
  AssertU('foo', Session.CurrentWord);
  Session.SkipAll;
  AssertTrue(Session.FindNext);
  AssertU('bar', Session.CurrentWord);
  Session.AddCurrent;
  AssertTrue(Speller.IsCorrect('bar'));
  AssertU('baz', Remaining);
  { Skip all lasts beyond one check. }
  Ed.MoveDocumentStart(False);
  StartSession;
  AssertU('baz', Remaining);
end;

procedure TSpellSessionTests.WordWithSoftHyphenIsChanged;
begin
  Load('neces' + WideChar($AD) + 'sary nec' + WideChar($AD) + 'esary');
  StartSession;
  AssertTrue(Session.FindNext);
  AssertU('the correct word with a soft hyphen is known', 'necesary', Session.CurrentWord);
  Session.Change('necessary');
  AssertU('neces' + WideChar($AD) + 'sary necessary', Doc.Paragraphs[0].PlainText);
end;

procedure TSpellSessionTests.TypographicApostrophesInSuggestions;
begin
  Load('don' + WideChar($2019) + 't dan' + WideChar($2019) + 't');
  StartSession;
  AssertTrue(Session.FindNext);
  AssertU('dan' + WideChar($2019) + 't', Session.CurrentWord);
  AssertU('don' + WideChar($2019) + 't', Session.Suggestions[0]);
end;

procedure TSpellSessionTests.EditingByHandCarriesOn;
begin
  Load('aaa cat bbb ccc');
  StartSession;
  AssertTrue(Session.FindNext);
  AssertU('aaa', Session.CurrentWord);
  { The user fixes it by typing over the selection, then asks for the next. }
  Ed.TypeText('the');
  AssertTrue(Session.FindNext);
  AssertU('bbb', Session.CurrentWord);
  Session.Skip;
  AssertU('ccc', Remaining);
  AssertU('the cat bbb ccc', Doc.Paragraphs[0].PlainText);
end;

procedure TSpellSessionTests.ButtonsAfterAnEditDoNothing;
begin
  Load('aaa cat bbb');
  StartSession;
  AssertTrue(Session.FindNext);
  AssertU('aaa', Session.CurrentWord);
  Ed.TypeText('xyz');
  Session.Change('the');
  AssertU('the edit stands', 'xyz cat bbb', Doc.Paragraphs[0].PlainText);
  AssertTrue(Session.FindNext);
  AssertU('bbb', Session.CurrentWord);
  Ed.SetCaretAtTextColumn(0, 0, False);
  Session.Skip;
  AssertEquals('Skip leaves the moved caret alone', 0, Ed.TextColumnOf(Ed.Caret));
end;

procedure TSpellSessionTests.SwitchingSpellerChecksTheWordAgain;
var
  Other: TListSpeller;
begin
  Load('cat colour dog');
  StartSession;
  AssertTrue(Session.FindNext);
  AssertU('colour', Session.CurrentWord);
  Other := TListSpeller.Create;
  try
    Other.AddWord('colour');
    Session.SwitchSpeller(Other);
    AssertFalse('colour is known now; dog is not', not Session.FindNext);
    AssertU('dog', Session.CurrentWord);
  finally
    Other.Free;
  end;
end;

{ ---- headers, footers and footnotes ---- }

procedure TSpellContentTests.SetUp;
var
  W: UnicodeString;
  O: TSpellWordOptions;
begin
  Doc := TDocument.Create;
  Ed := TEditor.Create(Doc);
  Speller := TListSpeller.Create;
  for W in ['the', 'cat', 'on', 'mat', 'dog', 'header'] do
    Speller.AddWord(W);
  Skipped := TStringList.Create;
  Skipped.CaseSensitive := True;
  O.SkipAllCaps := True;
  Session := TSpellSession.Create(Ed, Speller, Skipped, O);
end;

procedure TSpellContentTests.TearDown;
begin
  Session.Free;
  Skipped.Free;
  Speller.Free;
  Ed.Free;
  Doc.Free;
end;

function TSpellContentTests.Content(const AText: UnicodeString): TDocument;
begin
  Result := TDocument.Create;
  Result.AppendText(Result.Paragraphs[0], AText);
end;

procedure TSpellContentTests.BuildSample;
begin
  Ed.TypeText('teh cat');
  Ed.MoveDocumentStart(False);
  Ed.InsertCode(THeaderFooterElement.Create(hfHeaderA, hoEveryPage, Content('hedaer cat')));
  Ed.MoveDocumentEnd(False);
  Ed.InsertFootnote(Content('dgo on mat'));
  Ed.MoveDocumentStart(False);
end;

function TSpellContentTests.CodeText(AKind: TInlineKind): UnicodeString;
var
  P, E: Integer;
begin
  for P := 0 to Doc.ParagraphCount - 1 do
    for E := 0 to Doc.Paragraphs[P].Count - 1 do
      if Doc.Paragraphs[P][E].Kind = AKind then
      begin
        if AKind = ikFootnote then
          Exit(TFootnoteElement(Doc.Paragraphs[P][E]).Content.Paragraphs[0].PlainText)
        else
          Exit(THeaderFooterElement(Doc.Paragraphs[P][E]).Content.Paragraphs[0].PlainText);
      end;
  Result := '(none)';
end;

{ The unknown words still found, as where:word, skipping each. }
function TSpellContentTests.Remaining: UnicodeString;
begin
  Result := '';
  while Session.FindNext do
  begin
    if Result <> '' then
      Result := Result + '|';
    if Session.Where <> '' then
      Result := Result + UTF8Decode(Session.Where) + ':';
    Result := Result + Session.CurrentWord;
    Session.Skip;
  end;
end;

procedure TSpellContentTests.HeadersAndNotesComeAfterTheBody;
begin
  BuildSample;
  Session.Start;
  AssertU('teh|Header A:hedaer|Footnote 1:dgo', Remaining);
  AssertTrue(Session.Finished);
  AssertEquals('words checked: 2 + 2 + 3', 7, Session.WordsChecked);
end;

procedure TSpellContentTests.ChangeInANoteIsWrittenBackAsOneUndoStep;
begin
  BuildSample;
  Session.Start;
  AssertTrue(Session.FindNext);
  Session.Skip;                       { teh }
  AssertTrue(Session.FindNext);
  AssertU('hedaer', Session.CurrentWord);
  AssertU('header', Session.Suggestions[0]);
  Session.Change('header');
  AssertU('header cat', CodeText(ikHeaderFooter));
  AssertTrue(Session.FindNext);
  AssertU('dgo', Session.CurrentWord);
  Session.Change('dog');
  AssertU('dog on mat', CodeText(ikFootnote));
  AssertFalse(Session.FindNext);
  AssertEquals('changed', 2, Session.WordsChanged);
  Ed.Undo;
  AssertU('the note change undone', 'dgo on mat', CodeText(ikFootnote));
  AssertU('the header change stays', 'header cat', CodeText(ikHeaderFooter));
  Ed.Undo;
  AssertU('hedaer cat', CodeText(ikHeaderFooter));
  AssertU('the body is untouched', 'teh cat' + WideChar($FFFC), Doc.Paragraphs[0].PlainText);
  AssertInvariants('after undo', Doc);
end;

procedure TSpellContentTests.ChangeAllReachesHeadersAndNotes;
begin
  Ed.TypeText('teh cat');
  Ed.MoveDocumentStart(False);
  Ed.InsertCode(THeaderFooterElement.Create(hfFooterB, hoEveryPage, Content('teh mat')));
  Ed.MoveDocumentEnd(False);
  Ed.InsertFootnote(Content('on teh mat, teh'));
  Ed.MoveDocumentStart(False);
  Session.Start;
  AssertTrue(Session.FindNext);
  AssertU('teh', Session.CurrentWord);
  AssertEquals('changed', 4, Session.ChangeAll('the'));
  AssertU('the cat' + WideChar($FFFC), Doc.Paragraphs[0].PlainText);
  AssertU('the mat', CodeText(ikHeaderFooter));
  AssertU('on the mat, the', CodeText(ikFootnote));
  AssertU('nothing is left', '', Remaining);
  Ed.Undo;
  AssertU('teh cat' + WideChar($FFFC), Doc.Paragraphs[0].PlainText);
  AssertU('teh mat', CodeText(ikHeaderFooter));
  AssertU('on teh mat, teh', CodeText(ikFootnote));
end;

procedure TSpellContentTests.ChangeAllFromANoteGoesOnInIt;
begin
  Ed.TypeText('cat');
  Ed.InsertFootnote(Content('teh dgo on teh xyz'));
  Ed.MoveDocumentStart(False);
  Session.Start;
  AssertTrue(Session.FindNext);
  AssertU('teh', Session.CurrentWord);
  AssertEquals('Footnote 1', Session.Where);
  AssertEquals(2, Session.ChangeAll('the'));
  AssertU('the dgo on the xyz', CodeText(ikFootnote));
  AssertU('carries on after the changed word', 'Footnote 1:dgo|Footnote 1:xyz', Remaining);
end;

procedure TSpellContentTests.SelectionLimitsTheNotes;
begin
  Ed.TypeText('cat ');
  Ed.InsertFootnote(Content('aaa'));
  Ed.TypeText(' cat ');
  Ed.InsertFootnote(Content('bbb'));
  Ed.TypeText(' cat');
  Ed.SelectTextRange(0, 6, 11);   { around the second note only }
  Session.Start;
  AssertU('Footnote 2:bbb', Remaining);
end;

procedure TSpellContentTests.UndoMeanwhileStartsTheNoteAgain;
begin
  Ed.TypeText('cat');
  Ed.InsertFootnote(Content('dgo xyz'));
  Ed.MoveDocumentStart(False);
  Session.Start;
  AssertTrue(Session.FindNext);
  Session.Change('dog');
  AssertTrue(Session.FindNext);
  AssertU('xyz', Session.CurrentWord);
  Ed.Undo;                            { the user undoes the change by hand }
  Session.Skip;                       { does nothing to the stale copy }
  AssertU('dgo xyz', CodeText(ikFootnote));
  AssertU('the note is checked again', 'Footnote 1:dgo|Footnote 1:xyz', Remaining);
end;

procedure TSpellContentTests.TheNoteNumberIsSelected;
begin
  Ed.TypeText('cat');
  Ed.InsertFootnote(Content('dgo'));
  Ed.MoveDocumentStart(False);
  Session.Start;
  AssertTrue(Session.FindNext);
  AssertU(WideChar($FFFC), Ed.SelectedText);
end;

{ ---- Hunspell ---- }

procedure THunspellTests.ChecksAndSuggestsWithEnUS;
var
  L: TStringList;
  Err: string;
  H: THunspellSpeller;
  S: TWordList;
  W: UnicodeString;
  Found: Boolean;
begin
  { Only where the library and an en_US dictionary are installed. }
  if not LoadHunspellLibrary(Err) then
    Exit;
  L := TStringList.Create;
  try
    ListDictionaries(L);
    if L.IndexOfName('en_US') < 0 then
      Exit;
    H := THunspellSpeller.Create(L.Values['en_US']);
    try
      AssertTrue('receive', H.IsCorrect('receive'));
      AssertFalse('recieve', H.IsCorrect('recieve'));
      AssertTrue('typographic apostrophe', H.IsCorrect('don' + WideChar($2019) + 't'));
      S := H.Suggest('recieve');
      Found := False;
      for W in S do
        if W = 'receive' then
          Found := True;
      AssertTrue('receive is suggested', Found);
      AssertFalse(H.IsCorrect('Zyxwvutz'));
      H.AddWord('Zyxwvutz');
      AssertTrue('added', H.IsCorrect('Zyxwvutz'));
    finally
      H.Free;
    end;
  finally
    L.Free;
  end;
end;

initialization
  RegisterTest(TSpellWordTests);
  RegisterTest(TSpellSessionTests);
  RegisterTest(TSpellContentTests);
  RegisterTest(THunspellTests);
end.
