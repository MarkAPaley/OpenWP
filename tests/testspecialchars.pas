unit TestSpecialChars;

{$I defines.inc}

interface

uses
  SysUtils, fpcunit, testregistry, SpecialChars;

type
  TSpecialCharTests = class(TTestCase)
  private
    function Codes(const AList: TIndexList): string;
  published
    procedure EveryCharacterOnceAndNamed;
    procedure EveryGroupHasCharacters;
    procedure GroupFilters;
    procedure SearchByWordsIgnoringCase;
    procedure SearchByCode;
    procedure SearchByTheCharacterItself;
    procedure EmptyQueryMatchesTheGroup;
  end;

implementation

function TSpecialCharTests.Codes(const AList: TIndexList): string;
var
  I: Integer;
begin
  Result := '';
  for I := 0 to High(AList) do
  begin
    if Result <> '' then
      Result := Result + ' ';
    Result := Result + IntToHex(SpecialCharAt(AList[I]).Code, 4);
  end;
end;

procedure TSpecialCharTests.EveryCharacterOnceAndNamed;
var
  I, J: Integer;
  C: TSpecialChar;
begin
  AssertTrue('a list of some size', SpecialCharCount > 150);
  for I := 0 to SpecialCharCount - 1 do
  begin
    C := SpecialCharAt(I);
    AssertTrue('named: ' + CodeText(C.Code), C.Name <> '');
    AssertEquals('names in lower case: ' + C.Name, LowerCase(C.Name), C.Name);
    AssertTrue('no control characters', C.Code >= $A0);
    for J := I + 1 to SpecialCharCount - 1 do
      AssertFalse('listed twice: ' + CodeText(C.Code), SpecialCharAt(J).Code = C.Code);
  end;
end;

procedure TSpecialCharTests.EveryGroupHasCharacters;
var
  G: TCharGroup;
begin
  for G := Low(TCharGroup) to High(TCharGroup) do
    AssertTrue('group ' + IntToStr(Ord(G)), Length(FindSpecialChars(G, False, '')) > 0);
end;

procedure TSpecialCharTests.GroupFilters;
begin
  AssertEquals('dashes only among the punctuation', '2014 2013 2012 2015',
    Codes(FindSpecialChars(cgPunctuation, False, 'dash')));
  AssertEquals('no dash among the currency signs', '',
    Codes(FindSpecialChars(cgCurrency, False, 'dash')));
end;

procedure TSpecialCharTests.SearchByWordsIgnoringCase;
begin
  AssertEquals('section sign', '00A7', Codes(FindSpecialChars(cgLetters, True, 'SECTION')));
  AssertEquals('the start of a word: not intersection', '00A7',
    Codes(FindSpecialChars(cgLetters, True, 'sect')));
  AssertEquals('after a hyphen', '00B1', Codes(FindSpecialChars(cgLetters, True, 'minus sign plus')));
  AssertEquals('every word must be there', '2122',
    Codes(FindSpecialChars(cgLetters, True, 'trade mark')));
  AssertEquals('words in any order', '2153',
    Codes(FindSpecialChars(cgLetters, True, 'third one')));
  AssertEquals('pilcrow by its other name', '00B6',
    Codes(FindSpecialChars(cgLetters, True, 'paragraph sign')));
end;

procedure TSpecialCharTests.SearchByCode;
begin
  AssertEquals('U+00A7', '00A7', Codes(FindSpecialChars(cgLetters, True, 'U+00A7')));
  AssertEquals('short form after U+', '00A7', Codes(FindSpecialChars(cgLetters, True, 'u+a7')));
  AssertEquals('four hex digits', '2014', Codes(FindSpecialChars(cgLetters, True, '2014')));
  AssertEquals('a code not on the list', '', Codes(FindSpecialChars(cgLetters, True, 'U+0041')));
  { "beta" is a word, not the hex number BETA: three letters or more that
    are not four hex digits search the names. }
  AssertEquals('a name made of hex letters', '03B2',
    Codes(FindSpecialChars(cgLetters, True, 'beta')));
  { Four hex letters are a code or a word: here the word. }
  AssertEquals('"care" is a name, not U+CARE', '2105',
    Codes(FindSpecialChars(cgLetters, True, 'care')));
end;

procedure TSpecialCharTests.SearchByTheCharacterItself;
begin
  AssertEquals('em dash pasted in', '2014',
    Codes(FindSpecialChars(cgLetters, True, UTF8Encode(UnicodeString(WideChar($2014))))));
end;

procedure TSpecialCharTests.EmptyQueryMatchesTheGroup;
begin
  AssertEquals('the whole list', SpecialCharCount, Length(FindSpecialChars(cgLetters, True, '  ')));
end;

initialization
  RegisterTest(TSpecialCharTests);
end.
