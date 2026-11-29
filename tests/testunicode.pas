unit TestUnicode;

{$I defines.inc}

interface

uses
  SysUtils, fpcunit, testregistry, UnicodeUtils, TestHelpers;

type
  TUnicodeUtilsTests = class(TTestCase)
  published
    procedure CodePointLengthCountsAstralAsOne;
    procedure CodePointLengthOfHebrewAndMarks;
    procedure CodePointToIndexSkipsSurrogatePairs;
    procedure CodePointToIndexRejectsOutOfRange;
    procedure CopyCodePointsIsSurrogateSafe;
    procedure StorableTextRules;
  end;

implementation

procedure TUnicodeUtilsTests.CodePointLengthCountsAstralAsOne;
begin
  AssertEquals('empty', 0, CodePointLength(''));
  AssertEquals('ascii', 3, CodePointLength('abc'));
  AssertEquals('astral is two UTF-16 units', 2, Length(Astral));
  AssertEquals('astral is one code point', 1, CodePointLength(Astral));
  AssertEquals('mixed', 3, CodePointLength('a' + Astral + 'b'));
end;

procedure TUnicodeUtilsTests.CodePointLengthOfHebrewAndMarks;
var
  BetWithMarks: UnicodeString;
begin
  AssertEquals('hebrew word', 4, CodePointLength(HebrewHello));
  { bet + dagesh + shva: one grapheme cluster, three code points.  Cursor
    movement by grapheme comes later; positions count code points. }
  BetWithMarks := UnicodeString(WideChar($05D1)) + UnicodeString(WideChar($05BC)) +
    UnicodeString(WideChar($05B0));
  AssertEquals('letter with marks', 3, CodePointLength(BetWithMarks));
end;

procedure TUnicodeUtilsTests.CodePointToIndexSkipsSurrogatePairs;
var
  S: UnicodeString;
begin
  S := 'a' + Astral + 'b';
  AssertEquals('cp0', 1, CodePointToIndex(S, 0));
  AssertEquals('cp1', 2, CodePointToIndex(S, 1));
  AssertEquals('cp2', 4, CodePointToIndex(S, 2));
  AssertEquals('end', 5, CodePointToIndex(S, 3));
end;

procedure TUnicodeUtilsTests.CodePointToIndexRejectsOutOfRange;
var
  Raised: Boolean;
begin
  Raised := False;
  try
    CodePointToIndex('ab', 3);
  except
    on ERangeError do Raised := True;
  end;
  AssertTrue('beyond end', Raised);
  Raised := False;
  try
    CodePointToIndex('ab', -1);
  except
    on ERangeError do Raised := True;
  end;
  AssertTrue('negative', Raised);
end;

procedure TUnicodeUtilsTests.CopyCodePointsIsSurrogateSafe;
var
  S: UnicodeString;
begin
  S := 'a' + Astral + 'b';
  AssertU('middle', Astral, CopyCodePoints(S, 1, 1));
  AssertU('tail', Astral + 'b', CopyCodePoints(S, 1, 2));
  AssertU('zero count', '', CopyCodePoints(S, 1, 0));
end;

procedure TUnicodeUtilsTests.StorableTextRules;
begin
  AssertTrue('plain', IsStorableText('Hello, world'));
  AssertTrue('tab allowed', IsStorableText('a' + #9 + 'b'));
  AssertTrue('hebrew', IsStorableText(HebrewHello));
  AssertTrue('astral', IsStorableText(Astral));
  AssertFalse('line feed', IsStorableText('a' + #10 + 'b'));
  AssertFalse('carriage return', IsStorableText('a' + #13));
  AssertFalse('nul', IsStorableText(#0));
  AssertFalse('lone high surrogate', IsStorableText(UnicodeString(WideChar($D835))));
  AssertFalse('lone low surrogate', IsStorableText(UnicodeString(WideChar($DD18))));
end;

initialization
  RegisterTest(TUnicodeUtilsTests);

end.
