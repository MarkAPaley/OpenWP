unit TestStaples;

{ Tests for the hard space, hard and soft hyphens, line breaks at hyphens,
  word counts and the date as text. }

{$I defines.inc}

interface

uses
  SysUtils, Classes, fpcunit, testregistry, DocumentTokens, DocumentModel, Layout,
  RevealCodes, TextSearch, DocumentInfo, TextFormat, DocPackage, DocxExport, DocxFormat,
  WpdFormat, OdfFormat, Formatting, Editor, PageDesign, TestLayout, TestHelpers;

type
  TStapleTests = class(TTestCase)
  private
    Doc: TDocument;
    M: TFixedMeasurer;
    L: TDocumentLayout;
    { Lays out one paragraph of AText in AWidth units (10 per character) and
      returns its lines' text, joined by '|'. }
    function LinesOf(const AText: UnicodeString; AWidth: Double): UnicodeString;
    function RoundTrip(AFormat: Integer): UnicodeString;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure HardSpaceNeverBreaks;
    procedure HyphenBreaksBetweenLetters;
    procedure HyphenNotBetweenLettersDoesNotBreak;
    procedure HardHyphenNeverBreaks;
    procedure SoftHyphenShowsOnlyAtALineEnd;
    procedure DisplayTextOfTheSpecialCharacters;
    procedure RevealCodesLabelsThem;
    procedure SearchTreatsThemAsTheirLookAlikes;
    procedure WordsAndCharactersAreCounted;
    procedure FootnotesAreCountedApart;
    procedure DateAsText;
    procedure PlainTextExport;
    procedure WordExportAndImport;
    procedure WordPerfectAndOdtRoundTrips;
  end;

type
  TSuperscriptTests = class(TTestCase)
  private
    Doc: TDocument;
    Ed: TEditor;
    procedure MakeEmc2;
    function SuperAt(D: TDocument; ASlotFromEnd: Integer): Boolean;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure ToggleMakesAPairOfCodes;
    procedure LaidOutSmallerAndRaised;
    procedure ListMarkerIsNotRaised;
    procedure SavedAndRoundTripped;
    procedure ExportedAsEachFormatsOwn;
  end;

type
  TBlockProtectTests = class(TTestCase)
  private
    Doc: TDocument;
    M: TFixedMeasurer;
    L: TDocumentLayout;
    (* Paragraphs of one-word lines: each entry is a paragraph's words, '|'
      between words; '{' and '}' put block protect on and off there. *)
    procedure Paras(const ATexts: array of UnicodeString);
    procedure Make(APageHeight: Double);
    function PageOfLine(APara, ALine: Integer): Integer;
    function FreshEqual: Boolean;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure CommandProtectsTheSelectionOrParagraph;
    procedure LinesAreMarked;
    procedure BlockMovesToTheNextPageWhole;
    procedure BlockInsideAParagraphIsNotDivided;
    procedure BlockTallerThanAPageFlowsOn;
    procedure HeadingKeptWithTheNextParagraph;
    procedure EditingLaterTextMovesTheBlock;
    procedure SavedAndExported;
  end;

type
  TPageNumberingTests = class(TTestCase)
  private
    Doc: TDocument;
    M: TFixedMeasurer;
    L: TDocumentLayout;
    { ACount one-line paragraphs; five fit on a page. }
    procedure Lines(ACount: Integer);
    procedure Put(APara: Integer; ACode: TInlineElement);
    procedure Make;
    function Labels: UnicodeString;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure CodesHaveLabelsAndAreSaved;
    procedure NumbersEveryPageFromTheStart;
    procedure TitlePageSuppressedAndRestarted;
    procedure RomanFrontMatterThenArabic;
    procedure CodeInsideAPageTakesEffectOnTheNext;
    procedure OutsideCornerAlternates;
    procedure NoneStopsNumbering;
    procedure HeaderPageNumberFollowsTheNumbering;
    procedure WholeDocumentReplacesTheFirstCode;
  end;

type
  { Headers, footers and page numbers in Word and ODT export. }
  THFExportTests = class(TTestCase)
  private
    Doc: TDocument;
    Parts: TPackageParts;
    procedure MakeBook;
    function PartText(const AName: string): string;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure SectionsFollowThePages;
    procedure NoDesignNoSections;
    procedure WordGetsHeadersFootersAndNumbers;
    procedure OdtGetsMasterPages;
    procedure FootnotesInWord;
    procedure FootnotesInOdt;
  end;

implementation

const
  NBSP = WideChar($00A0);
  HardHyphen = WideChar($2011);
  SoftHyphen = WideChar($00AD);

procedure TStapleTests.SetUp;
begin
  Doc := TDocument.Create;
  M := TFixedMeasurer.Create;
  L := nil;
end;

procedure TStapleTests.TearDown;
begin
  L.Free;
  M.Free;
  Doc.Free;
end;

function TStapleTests.LinesOf(const AText: UnicodeString; AWidth: Double): UnicodeString;
var
  I, J: Integer;
  Ln: TLayoutLine;
begin
  Doc.Reset;
  Doc.AppendText(Doc.Paragraphs[0], AText);
  FreeAndNil(L);
  L := TDocumentLayout.Create(Doc, M, AWidth, 0);
  L.Build;
  Result := '';
  for I := 0 to High(L.Paragraphs[0].Lines) do
  begin
    Ln := L.Paragraphs[0].Lines[I];
    if I > 0 then
      Result := Result + '|';
    for J := 0 to High(Ln.Fragments) do
      Result := Result + DisplayText(Ln.Fragments[J].Text);
  end;
end;

procedure TStapleTests.HardSpaceNeverBreaks;
begin
  AssertU('ordinary space breaks', 'aaaa bbbb |cccc', LinesOf('aaaa bbbb cccc', 100));
  AssertU('hard space does not', 'aaaa |bbbb cccc',
    LinesOf('aaaa bbbb' + NBSP + 'cccc', 100));
end;

procedure TStapleTests.HyphenBreaksBetweenLetters;
begin
  AssertU('after the hyphen', 'see well-|known', LinesOf('see well-known', 100));
end;

procedure TStapleTests.HyphenNotBetweenLettersDoesNotBreak;
begin
  AssertU('a minus sign stays with its number', 'abc |-12345', LinesOf('abc -12345', 80));
  AssertU('a dash between spaces is not a break', 'aaaa - |bbbb', LinesOf('aaaa - bbbb', 70));
end;

procedure TStapleTests.HardHyphenNeverBreaks;
begin
  AssertU('kept whole, drawn as a hyphen', 'see |well-known', LinesOf('see well' + HardHyphen + 'known', 100));
end;

procedure TStapleTests.SoftHyphenShowsOnlyAtALineEnd;
var
  W: Double;
begin
  { Fits: the soft hyphen takes no room and is not drawn. }
  AssertU('invisible', 'in' + 'credible', LinesOf('in' + SoftHyphen + 'credible', 200));
  W := L.Paragraphs[0].Lines[0].Fragments[0].Width;
  if Length(L.Paragraphs[0].Lines[0].Fragments) > 1 then
    W := W + L.Paragraphs[0].Lines[0].Fragments[1].Width;
  AssertEquals('ten characters wide', 100.0, W, 1e-6);
  { Does not fit: the word divides there and a hyphen is shown. }
  AssertU('divided', 'an in-|credible', LinesOf('an in' + SoftHyphen + 'credible', 80));
end;

procedure TStapleTests.DisplayTextOfTheSpecialCharacters;
begin
  AssertU('mapped', 'a b-c' + 'de    f', DisplayText('a' + NBSP + 'b' + HardHyphen + 'c' + SoftHyphen + 'de'#9'f'));
  AssertU('plain text is unchanged', 'plain', DisplayText('plain'));
end;

procedure TStapleTests.RevealCodesLabelsThem;
begin
  Doc.AppendText(Doc.Paragraphs[0], 'Mr.' + NBSP + 'Smith, 555' + HardHyphen + '1234, in' + SoftHyphen + 'credible');
  AssertTrue(UTF8Encode(RevealCodesText(Doc)), Pos('Mr.[HSpace]Smith, 555[Hard Hyphen]1234, in[Soft Hyphen]credible',
    RevealCodesText(Doc)) > 0);
end;

procedure TStapleTests.SearchTreatsThemAsTheirLookAlikes;
var
  O: TFindOptions;
  At: Integer;
begin
  O.MatchCase := True;
  O.WholeWord := False;
  AssertTrue('space finds a hard space', FindInText(ToCodePoints('Dear Mr.' + NBSP + 'Smith'),
    ToCodePoints('Mr. Smith'), 0, False, O, At));
  AssertEquals(5, At);
  AssertTrue('hyphen finds a hard hyphen', FindInText(ToCodePoints('call 555' + HardHyphen + '1234'),
    ToCodePoints('555-1234'), 0, False, O, At));
end;

procedure TStapleTests.WordsAndCharactersAreCounted;
var
  C: TTextCounts;
begin
  C := CountText('Mr.' + NBSP + 'Smith said well-known things - twice.' + #10 + #10 + 'in' + SoftHyphen + 'credible 1.5');
  AssertEquals('words', 8, C.Words);
  AssertEquals('paragraphs with text', 2, C.Paragraphs);
  AssertEquals('characters (no soft hyphen)', 41 + 14, C.Characters);
  AssertEquals('without spaces', 41 + 14 - 7, C.CharactersNoSpaces);
end;

procedure TStapleTests.FootnotesAreCountedApart;
var
  Note: TDocument;
  C: TDocumentCounts;
begin
  Doc.AppendText(Doc.Paragraphs[0], 'Three body words');
  Note := NewContentDocument(Doc.Defaults);
  Note.AppendText(Note.Paragraphs[0], 'Two notes');
  Doc.AppendElement(Doc.Paragraphs[0], TFootnoteElement.Create(Note));
  Doc.AppendText(Doc.Paragraphs[0], WideChar($FFFC));
  C := CountDocument(Doc);
  AssertEquals('body words', 3, C.Body.Words);
  AssertEquals('body characters (not the note mark)', 16, C.Body.Characters);
  AssertEquals('notes', 1, C.NoteCount);
  AssertEquals('note words', 2, C.Notes.Words);
end;

procedure TStapleTests.DateAsText;
begin
  AssertU('default', 'November 29, 2026', DateText(EncodeDate(2026, 11, 29)));
  AssertU('iso', '2026-11-29', DateText(EncodeDate(2026, 11, 29), 'yyyy-mm-dd'));
  AssertU('day first', '29 November 2026', DateText(EncodeDate(2026, 11, 29), 'd mmmm yyyy'));
  AssertU('military', '01 DEC 26', DateText(EncodeDate(2026, 12, 1), 'dd mmm yy', True));
  AssertU('capitals, default format', 'NOVEMBER 29, 2026',
    DateText(EncodeDate(2026, 11, 29), '', True));
end;

procedure TStapleTests.PlainTextExport;
begin
  Doc.AppendText(Doc.Paragraphs[0], 'a' + NBSP + 'b' + HardHyphen + 'c' + SoftHyphen + 'd');
  AssertU('text', 'a' + NBSP + 'b-cd', Trim(DocumentToText(Doc, #10)));
end;

const
  Sample = 'Mr.' + NBSP + 'Smith, well-known, 555' + HardHyphen + '1234, in' + SoftHyphen + 'credible';

{ Sample written in a format and read back: 0 .owp, 1 Word, 2 WordPerfect,
  3 OpenDocument. }
function TStapleTests.RoundTrip(AFormat: Integer): UnicodeString;
var
  Path: string;
  Back: TDocument;
begin
  Doc.Reset;
  Doc.AppendText(Doc.Paragraphs[0], Sample);
  case AFormat of
    1: Path := TempFilePath('owp-staples.docx');
    2: Path := TempFilePath('owp-staples.wpd');
    3: Path := TempFilePath('owp-staples.odt');
  else
    Path := TempFilePath('owp-staples.owp');
  end;
  Back := TDocument.Create;
  try
    case AFormat of
      1: begin SaveDocumentAsDocx(Doc, Path); LoadDocumentFromDocx(Back, Path); end;
      2: begin SaveDocumentAsWpd(Doc, Path); LoadDocumentFromWpd(Back, Path); end;
      3: begin SaveDocumentAsOdt(Doc, Path); LoadDocumentFromOdt(Back, Path); end;
    else
      SaveDocumentToFile(Doc, Path);
      LoadDocumentFromFile(Back, Path);
    end;
    Result := Back.Paragraphs[0].PlainText;
  finally
    Back.Free;
    DeleteFile(Path);
  end;
end;

procedure TStapleTests.WordExportAndImport;
var
  Parts: TPackageParts;
  S: TMemoryStream;
  X: string;
begin
  Doc.AppendText(Doc.Paragraphs[0], Sample);
  Parts := TPackageParts.Create;
  try
    BuildDocxParts(Doc, Parts);
    S := Parts.OpenPart('word/document.xml');
    try
      X := '';
      SetLength(X, S.Size);
      S.ReadBuffer(X[1], S.Size);
    finally
      S.Free;
    end;
  finally
    Parts.Free;
  end;
  AssertTrue('Word''s own no-break hyphen', Pos('<w:noBreakHyphen/>', X) > 0);
  AssertTrue('and soft hyphen', Pos('<w:softHyphen/>', X) > 0);
  AssertU('read back', Sample, RoundTrip(1));
end;

procedure TStapleTests.WordPerfectAndOdtRoundTrips;
begin
  AssertU('.owp', Sample, RoundTrip(0));
  AssertU('WordPerfect', Sample, RoundTrip(2));
  AssertU('OpenDocument', Sample, RoundTrip(3));
end;

{ ---- superscript ---- }

procedure TSuperscriptTests.SetUp;
begin
  Doc := TDocument.Create;
  Ed := TEditor.Create(Doc);
end;

procedure TSuperscriptTests.TearDown;
begin
  Ed.Free;
  Doc.Free;
end;

{ "E=mc2 more" with the 2 superscript, made the way a person would. }
procedure TSuperscriptTests.MakeEmc2;
begin
  Ed.TypeText('E=mc2 more');
  Ed.SetCaret(0, 4, False);
  Ed.SetCaret(0, 5, True);
  Ed.ToggleSuperscript;
end;

{ Whether the text ASlotFromEnd characters before the end of paragraph 0 is
  superscript. }
function TSuperscriptTests.SuperAt(D: TDocument; ASlotFromEnd: Integer): Boolean;
var
  St: TFormattingState;
  P: TParagraph;
  I, J, Col, Target: Integer;
  T: UnicodeString;
begin
  P := D.Paragraphs[0];
  Target := Length(P.PlainText) - 1 - ASlotFromEnd;
  St := DefaultFormattingState(D.Defaults);
  Col := 0;
  for I := 0 to P.Count - 1 do
    if P[I].Kind = ikText then
    begin
      T := TTextElement(P[I]).Text;
      for J := 1 to Length(T) do
      begin
        if Col = Target then
          Exit(St.Superscript);
        Inc(Col);
      end;
    end
    else
      ApplyElement(St, P[I]);
  Result := St.Superscript;
end;

procedure TSuperscriptTests.ToggleMakesAPairOfCodes;
begin
  MakeEmc2;
  AssertTrue(UTF8Encode(RevealCodesText(Doc)),
    Pos('E=mc[SUPERSCRIPT ON]2[SUPERSCRIPT OFF] more', RevealCodesText(Doc)) > 0);
  Ed.Undo;
  AssertTrue('undone', Pos('SUPERSCRIPT', RevealCodesText(Doc)) = 0);
end;

procedure TSuperscriptTests.LaidOutSmallerAndRaised;
var
  M: TFixedMeasurer;
  L: TDocumentLayout;
  Ln: TLayoutLine;
  I: Integer;
  Found: Boolean;
begin
  MakeEmc2;
  M := TFixedMeasurer.Create;
  L := TDocumentLayout.Create(Doc, M, 600, 0);
  try
    L.Build;
    Ln := L.Paragraphs[0].Lines[0];
    Found := False;
    for I := 0 to High(Ln.Fragments) do
      if Ln.Fragments[I].Text = '2' then
      begin
        Found := True;
        AssertEquals('60% of the width', 6.0, Ln.Fragments[I].Width, 1e-6);
        AssertTrue('raised', Ln.Fragments[I].RaiseBy > 0);
        AssertTrue('smaller', Ln.Fragments[I].Font.Size < 12);
      end
      else
        AssertEquals('the rest is not raised', 0.0, Ln.Fragments[I].RaiseBy, 1e-9);
    AssertTrue('the 2 is a fragment of its own', Found);
    { An ordinary superscript fits under the line's own ascent. }
    AssertEquals('line height unchanged', 12.0, Ln.Height, 1e-6);
  finally
    L.Free;
    M.Free;
  end;
end;

procedure TSuperscriptTests.ListMarkerIsNotRaised;
var
  M: TFixedMeasurer;
  L: TDocumentLayout;
begin
  Doc.AppendElement(Doc.Paragraphs[0], TListElement.Create(lsNumber, 1));
  Doc.AppendElement(Doc.Paragraphs[0], TToggleElement.Create(tgSuperscript, True));
  Doc.AppendText(Doc.Paragraphs[0], 'raised item');
  M := TFixedMeasurer.Create;
  L := TDocumentLayout.Create(Doc, M, 600, 0);
  try
    L.Build;
    AssertEquals('the number keeps the full size', 12.0,
      L.Paragraphs[0].Lines[0].MarkerFont.Size, 1e-6);
    AssertFalse(L.Paragraphs[0].Lines[0].MarkerFont.Superscript);
  finally
    L.Free;
    M.Free;
  end;
end;

procedure TSuperscriptTests.SavedAndRoundTripped;
const
  Names: array[0..3] of string = ('owp', 'docx', 'odt', 'wpd');
var
  K: Integer;
  Path: string;
  Back: TDocument;
begin
  MakeEmc2;
  for K := 0 to 3 do
  begin
    Path := TempFilePath('owp-super.' + Names[K]);
    Back := TDocument.Create;
    try
      case K of
        0: begin SaveDocumentToFile(Doc, Path); LoadDocumentFromFile(Back, Path); end;
        1: begin SaveDocumentAsDocx(Doc, Path); LoadDocumentFromDocx(Back, Path); end;
        2: begin SaveDocumentAsOdt(Doc, Path); LoadDocumentFromOdt(Back, Path); end;
        3: begin SaveDocumentAsWpd(Doc, Path); LoadDocumentFromWpd(Back, Path); end;
      end;
      AssertU(Names[K] + ' text', 'E=mc2 more', Back.Paragraphs[0].PlainText);
      AssertTrue(Names[K] + ': the 2 is superscript', SuperAt(Back, 5));
      AssertFalse(Names[K] + ': the c is not', SuperAt(Back, 6));
      AssertFalse(Names[K] + ': nor what follows', SuperAt(Back, 0));
    finally
      Back.Free;
      DeleteFile(Path);
    end;
  end;
end;

procedure TSuperscriptTests.ExportedAsEachFormatsOwn;
var
  Parts: TPackageParts;

  function PartText(const AName: string): string;
  var
    S: TMemoryStream;
  begin
    S := Parts.OpenPart(AName);
    try
      Result := '';
      SetLength(Result, S.Size);
      S.ReadBuffer(Result[1], S.Size);
    finally
      S.Free;
    end;
  end;

begin
  MakeEmc2;
  Parts := TPackageParts.Create;
  try
    BuildDocxParts(Doc, Parts);
    AssertTrue('Word', Pos('<w:vertAlign w:val="superscript"/>', PartText('word/document.xml')) > 0);
  finally
    Parts.Free;
  end;
  Parts := TPackageParts.Create;
  try
    BuildOdtParts(Doc, Parts);
    AssertTrue('OpenDocument', Pos('style:text-position="super 58%"', PartText('content.xml')) > 0);
  finally
    Parts.Free;
  end;
end;

{ ---- block protect ---- }

procedure TBlockProtectTests.SetUp;
begin
  Doc := TDocument.Create;
  M := TFixedMeasurer.Create;
  L := nil;
end;

procedure TBlockProtectTests.TearDown;
begin
  L.Free;
  M.Free;
  Doc.Free;
end;

procedure TBlockProtectTests.Paras(const ATexts: array of UnicodeString);
var
  I, J: Integer;
  P: TParagraph;
  T, Word: UnicodeString;

  procedure FlushWord;
  begin
    if Word <> '' then
      Doc.AppendText(P, Word);
    Word := '';
  end;

begin
  for I := 0 to High(ATexts) do
  begin
    if I = 0 then
      P := Doc.Paragraphs[0]
    else
      P := Doc.AppendParagraph;
    T := ATexts[I];
    Word := '';
    for J := 1 to Length(T) do
      case T[J] of
        '{': begin FlushWord; Doc.AppendElement(P, TToggleElement.Create(tgBlockProtect, True)); end;
        '}': begin FlushWord; Doc.AppendElement(P, TToggleElement.Create(tgBlockProtect, False)); end;
        '|': Word := Word + ' ';
      else
        Word := Word + T[J];
      end;
    FlushWord;
  end;
end;

{ Lines of ten characters (one nine-letter word and a space each), twelve
  units tall; APageHeight 60 holds five. }
procedure TBlockProtectTests.Make(APageHeight: Double);
begin
  FreeAndNil(L);
  L := TDocumentLayout.Create(Doc, M, 100, 0);
  L.PageHeight := APageHeight;
  L.Build;
end;

function TBlockProtectTests.PageOfLine(APara, ALine: Integer): Integer;
begin
  Result := L.Paragraphs[APara].Lines[ALine].Page;
end;

function TBlockProtectTests.FreshEqual: Boolean;
var
  Fresh: TDocumentLayout;
begin
  Fresh := TDocumentLayout.Create(Doc, M, 100, 0);
  try
    Fresh.PageHeight := L.PageHeight;
    Fresh.Build;
    Result := LayoutsEqual(L, Fresh);
  finally
    Fresh.Free;
  end;
end;

procedure TBlockProtectTests.CommandProtectsTheSelectionOrParagraph;
var
  Ed: TEditor;
begin
  Ed := TEditor.Create(Doc);
  try
    Ed.TypeText('one');
    Ed.InsertParagraphBreak;
    Ed.TypeText('two');
    Ed.InsertParagraphBreak;
    Ed.TypeText('three');
    { No selection: the caret's paragraph. }
    Ed.SetCaret(0, 1, False);
    Ed.ToggleBlockProtect;
    AssertTrue(UTF8Encode(RevealCodesText(Doc)),
      Pos('[BLOCK PROTECT ON]one[BLOCK PROTECT OFF]', RevealCodesText(Doc)) > 0);
    Ed.Undo;
    AssertTrue('undone', Pos('BLOCK', RevealCodesText(Doc)) = 0);
    { A selection over paragraphs. }
    Ed.SetCaret(1, 1, False);
    Ed.SetCaret(2, 2, True);
    Ed.ToggleBlockProtect;
    AssertTrue(UTF8Encode(RevealCodesText(Doc)),
      Pos('t[BLOCK PROTECT ON]wo' + RevealParagraphEnd + #10 + 'th[BLOCK PROTECT OFF]ree',
      RevealCodesText(Doc)) > 0);
  finally
    Ed.Free;
  end;
end;

procedure TBlockProtectTests.LinesAreMarked;
begin
  Paras(['aaaaaaaaa|aaaaaaaaa|{bbbbbbbbb|bbbbbbbbb}|aaaaaaaaa', 'ccccccccc']);
  Make(0);
  AssertFalse('before', L.Paragraphs[0].Lines[1].BlockProtected);
  AssertTrue('on here', L.Paragraphs[0].Lines[2].BlockProtected);
  AssertTrue('off inside', L.Paragraphs[0].Lines[3].BlockProtected);
  AssertFalse('after', L.Paragraphs[0].Lines[4].BlockProtected);
  AssertFalse('next paragraph', L.Paragraphs[1].Lines[0].BlockProtected);
end;

procedure TBlockProtectTests.BlockMovesToTheNextPageWhole;
begin
  { Three lines of filler leave room for two; the block is three lines. }
  Paras(['aaaaaaaaa', 'aaaaaaaaa', 'aaaaaaaaa', '{bbbbbbbbb', 'bbbbbbbbb', 'bbbbbbbbb}', 'ccccccccc']);
  Make(60);
  AssertEquals('block starts on page 2', 1, PageOfLine(3, 0));
  AssertEquals('and stays together', 1, PageOfLine(5, 0));
  { Without the protection the block would be divided. }
  Doc.Reset;
  Paras(['aaaaaaaaa', 'aaaaaaaaa', 'aaaaaaaaa', 'bbbbbbbbb', 'bbbbbbbbb', 'bbbbbbbbb', 'ccccccccc']);
  Make(60);
  AssertEquals('unprotected stays on page 1', 0, PageOfLine(3, 0));
  AssertEquals('and divides', 1, PageOfLine(5, 0));
end;

procedure TBlockProtectTests.BlockInsideAParagraphIsNotDivided;
begin
  { One filler line, then eight lines of which the third to fifth are
    protected: four would fit on page 1, but the page ends before the block. }
  Paras(['aaaaaaaaa', 'b0bbbbbbb|b1bbbbbbb|{b2bbbbbbb|b3bbbbbbb|b4bbbbbbb}|b5bbbbbbb|b6bbbbbbb|b7bbbbbbb']);
  Make(60);
  AssertEquals('second line on page 1', 0, PageOfLine(1, 1));
  AssertEquals('block on page 2', 1, PageOfLine(1, 2));
  AssertEquals('block together', 1, PageOfLine(1, 4));
end;

procedure TBlockProtectTests.BlockTallerThanAPageFlowsOn;
begin
  Paras(['aaaaaaaaa', '{b0bbbbbbb|b1bbbbbbb|b2bbbbbbb|b3bbbbbbb|b4bbbbbbb|b5bbbbbbb}']);
  Make(60);
  AssertEquals('starts where it is', 0, PageOfLine(1, 0));
end;

procedure TBlockProtectTests.HeadingKeptWithTheNextParagraph;
begin
  { Four filler lines leave one line: the heading would be left alone at
    the foot of page 1.  Protecting it with the first line of the next
    paragraph moves it over. }
  Paras(['aaaaaaaaa', 'aaaaaaaaa', 'aaaaaaaaa', 'aaaaaaaaa', '{Heading',
    'ccccccccc}|ccccccccc|ccccccccc']);
  Make(60);
  AssertEquals('heading on page 2', 1, PageOfLine(4, 0));
  AssertEquals('with its text', 1, PageOfLine(5, 0));
  Doc.Reset;
  Paras(['aaaaaaaaa', 'aaaaaaaaa', 'aaaaaaaaa', 'aaaaaaaaa', 'Heading',
    'ccccccccc|ccccccccc|ccccccccc']);
  Make(60);
  AssertEquals('unprotected heading left behind', 0, PageOfLine(4, 0));
end;

procedure TBlockProtectTests.EditingLaterTextMovesTheBlock;
var
  At: TDocumentPosition;
begin
  { The block (two one-line paragraphs) fits on page 1; then its second
    paragraph grows, and the block, whose first paragraph did not change,
    must move. }
  Paras(['aaaaaaaaa', 'aaaaaaaaa', '{bbbbbbbbb', 'bbbbbbbbb}', 'ccccccccc']);
  Make(60);
  AssertEquals('fits at first', 0, PageOfLine(2, 0));
  At.Paragraph := 3;
  At.Element := 0;
  At.Offset := 0;
  Doc.InsertText(At, 'ddddddddd eeeeeeeee ');    { inside the block }
  L.Update;
  AssertEquals('moved', 1, PageOfLine(2, 0));
  AssertTrue('same as a fresh layout', FreshEqual);
end;

procedure TBlockProtectTests.SavedAndExported;
var
  Parts: TPackageParts;
  Path: string;
  Back: TDocument;

  function PartText(const AName: string): string;
  var
    S: TMemoryStream;
  begin
    S := Parts.OpenPart(AName);
    try
      Result := '';
      SetLength(Result, S.Size);
      S.ReadBuffer(Result[1], S.Size);
    finally
      S.Free;
    end;
  end;

begin
  Paras(['before', '{Heading', 'text} more', 'after']);
  Path := TempFilePath('owp-protect.owp');
  Back := TDocument.Create;
  try
    SaveDocumentToFile(Doc, Path);
    LoadDocumentFromFile(Back, Path);
    AssertEquals(UTF8Encode(RevealCodesText(Doc)), UTF8Encode(RevealCodesText(Back)));
  finally
    Back.Free;
    DeleteFile(Path);
  end;
  Parts := TPackageParts.Create;
  try
    BuildDocxParts(Doc, Parts);
    AssertTrue('Word keep with next', Pos('<w:keepNext/>', PartText('word/document.xml')) > 0);
    AssertTrue('Word keep lines', Pos('<w:keepLines/>', PartText('word/document.xml')) > 0);
  finally
    Parts.Free;
  end;
  Parts := TPackageParts.Create;
  try
    BuildOdtParts(Doc, Parts);
    AssertTrue('ODT keep with next', Pos('fo:keep-with-next="always"', PartText('content.xml')) > 0);
    AssertTrue('ODT keep together', Pos('fo:keep-together="always"', PartText('content.xml')) > 0);
  finally
    Parts.Free;
  end;
end;

{ ---- page numbering ---- }

procedure TPageNumberingTests.SetUp;
begin
  Doc := TDocument.Create;
  M := TFixedMeasurer.Create;
  L := nil;
end;

procedure TPageNumberingTests.TearDown;
begin
  L.Free;
  M.Free;
  Doc.Free;
end;

procedure TPageNumberingTests.Lines(ACount: Integer);
var
  I: Integer;
  P: TParagraph;
begin
  for I := 0 to ACount - 1 do
  begin
    if I = 0 then
      P := Doc.Paragraphs[0]
    else
      P := Doc.AppendParagraph;
    Doc.AppendText(P, 'line' + UnicodeString(IntToStr(I)));
  end;
end;

{ ACode at the start of paragraph APara. }
procedure TPageNumberingTests.Put(APara: Integer; ACode: TInlineElement);
var
  At: TDocumentPosition;
begin
  At.Paragraph := APara;
  At.Element := 0;
  At.Offset := 0;
  Doc.InsertCode(At, ACode);
end;

procedure TPageNumberingTests.Make;
begin
  FreeAndNil(L);
  L := TDocumentLayout.Create(Doc, M, 100, 0);
  L.PageHeight := 60;
  L.Build;
end;

{ The number printed on each page, '-' where none is: e.g. "-|1|2". }
function TPageNumberingTests.Labels: UnicodeString;
var
  Pg: Integer;
  D: TPageDecor;
begin
  Result := '';
  for Pg := 0 to L.PageCount - 1 do
  begin
    if Pg > 0 then
      Result := Result + '|';
    D := L.PageDecor(Pg);
    if D.HasNumber then
      Result := Result + D.NumberText
    else
      Result := Result + '-';
  end;
end;

procedure TPageNumberingTests.CodesHaveLabelsAndAreSaved;
var
  Path: string;
  Back: TDocument;
begin
  Doc.AppendText(Doc.Paragraphs[0], 'x');
  Put(0, TPageNumberingElement.CreateSuppress);
  Put(0, TPageNumberingElement.CreateRestart(5));
  Put(0, TPageNumberingElement.CreateFormat(ppBottomCenter, psUpperRoman));
  AssertTrue(UTF8Encode(RevealCodesText(Doc)), Pos('[PAGE NUMBERING: BOTTOM CENTER, ROMAN]' +
    '[NEW PAGE NUMBER: 5][SUPPRESS PAGE NUMBER]x', RevealCodesText(Doc)) > 0);
  Path := TempFilePath('owp-pagenum.owp');
  Back := TDocument.Create;
  try
    SaveDocumentToFile(Doc, Path);
    LoadDocumentFromFile(Back, Path);
    AssertEquals(UTF8Encode(RevealCodesText(Doc)), UTF8Encode(RevealCodesText(Back)));
  finally
    Back.Free;
    DeleteFile(Path);
  end;
end;

procedure TPageNumberingTests.NumbersEveryPageFromTheStart;
var
  D: TPageDecor;
begin
  Lines(12);
  Make;
  AssertEquals('three pages', 3, L.PageCount);
  AssertU('no numbering without a code', '-|-|-', Labels);
  Put(0, TPageNumberingElement.CreateFormat(ppBottomCenter, psArabic));
  Make;
  AssertU('1|2|3', Labels);
  D := L.PageDecor(1);
  AssertTrue('in the bottom margin', D.NumberBaseline > L.PageGeometry(1).TextHeight);
  AssertEquals('centred', (100 - 10) / 2, D.NumberX, 1e-6);
end;

procedure TPageNumberingTests.TitlePageSuppressedAndRestarted;
begin
  Lines(12);
  Put(0, TPageNumberingElement.CreateSuppress);
  Put(0, TPageNumberingElement.CreateFormat(ppBottomCenter, psArabic));
  Put(5, TPageNumberingElement.CreateRestart(1));     { first line of page 2 }
  Make;
  AssertU('title page bare, then 1, 2', '-|1|2', Labels);
end;

procedure TPageNumberingTests.RomanFrontMatterThenArabic;
begin
  Lines(15);
  Put(0, TPageNumberingElement.CreateFormat(ppBottomCenter, psLowerRoman));
  Put(10, TPageNumberingElement.CreateRestart(1));
  Put(10, TPageNumberingElement.CreateFormat(ppBottomCenter, psArabic));
  Make;
  AssertU('i|ii|1', Labels);
  AssertU('what a header shows', 'ii', L.PageNumberLabel(1));
end;

procedure TPageNumberingTests.CodeInsideAPageTakesEffectOnTheNext;
begin
  Lines(12);
  Put(2, TPageNumberingElement.CreateFormat(ppTopRight, psArabic));   { third line of page 1 }
  Make;
  AssertU('-|2|3', Labels);
  AssertTrue('in the top margin', L.PageDecor(1).NumberBaseline < 0);
  AssertEquals('on the right', 100 - 10, L.PageDecor(1).NumberX, 1e-6);
end;

procedure TPageNumberingTests.OutsideCornerAlternates;
begin
  Lines(12);
  Put(0, TPageNumberingElement.CreateFormat(ppBottomOutside, psArabic));
  Make;
  AssertEquals('page 1: right', 100 - 10, L.PageDecor(0).NumberX, 1e-6);
  AssertEquals('page 2: left', 0.0, L.PageDecor(1).NumberX, 1e-6);
  AssertEquals('page 3: right', 100 - 10, L.PageDecor(2).NumberX, 1e-6);
end;

procedure TPageNumberingTests.NoneStopsNumbering;
begin
  Lines(12);
  Put(0, TPageNumberingElement.CreateFormat(ppBottomCenter, psArabic));
  Put(10, TPageNumberingElement.CreateFormat(ppNone, psArabic));
  Make;
  AssertU('1|2|-', Labels);
end;

procedure TPageNumberingTests.HeaderPageNumberFollowsTheNumbering;
var
  Content: TDocument;
  D: TPageDecor;
  Ln: TLayoutLine;
  I: Integer;
  Mark: UnicodeString;
begin
  Lines(12);
  Content := NewContentDocument(Doc.Defaults);
  Content.AppendElement(Content.Paragraphs[0], TPageNumberElement.Create);
  Content.AppendText(Content.Paragraphs[0], WideChar($FFFC));
  Doc.AppendElement(Doc.Paragraphs[0], THeaderFooterElement.Create(hfHeaderA, hoEveryPage, Content));
  Put(0, TPageNumberingElement.CreateRestart(7));
  Put(0, TPageNumberingElement.CreateFormat(ppNone, psUpperRoman));
  Make;
  D := L.PageDecor(1);
  AssertTrue('a header', Length(D.Blocks) > 0);
  Ln := D.Blocks[0].Layout.Paragraphs[0].Lines[0];
  Mark := '';
  for I := 0 to High(Ln.Fragments) do
    Mark := Mark + Ln.Fragments[I].Mark;
  AssertU('the second page is VIII', 'VIII', Mark);
  AssertFalse('nothing printed in the margin', D.HasNumber);
end;

procedure TPageNumberingTests.WholeDocumentReplacesTheFirstCode;
var
  Ed: TEditor;
begin
  Ed := TEditor.Create(Doc);
  try
    Ed.TypeText('first');
    Ed.InsertParagraphBreak;
    Ed.TypeText('second');
    Ed.InsertPageNumbering(TPageNumberingElement.CreateFormat(ppBottomCenter, psArabic), True);
    Ed.InsertPageNumbering(TPageNumberingElement.CreateFormat(ppTopRight, psLowerRoman), True);
    AssertTrue(UTF8Encode(RevealCodesText(Doc)),
      Pos('[PAGE NUMBERING: TOP RIGHT, ROMAN]first', RevealCodesText(Doc)) = 1);
    AssertEquals('only one', 1, Length(UTF8Encode(RevealCodesText(Doc))) -
      Length(StringReplace(UTF8Encode(RevealCodesText(Doc)), 'PAGE NUMBERING', 'PAGE NUMBERIN', [])));
    AssertU('the caret stays in the text', 'second', Doc.Paragraphs[Ed.Caret.Paragraph].PlainText);
    { At the caret, with a selection: the text is kept. }
    Ed.SetCaret(1, 0, False);
    Ed.SetCaret(1, 3, True);
    Ed.InsertPageNumbering(TPageNumberingElement.CreateRestart(3), False);
    AssertU('second', Doc.Paragraphs[1].PlainText);
    AssertTrue(Pos('[NEW PAGE NUMBER: 3]second', RevealCodesText(Doc)) > 0);
  finally
    Ed.Free;
  end;
end;

{ ---- headers and footers in export ---- }

procedure THFExportTests.SetUp;
begin
  Doc := TDocument.Create;
  Parts := TPackageParts.Create;
end;

procedure THFExportTests.TearDown;
begin
  Parts.Free;
  Doc.Free;
end;

function HFContent(D: TDocument; const S: UnicodeString; ANum: Boolean): TDocument;
begin
  Result := NewContentDocument(D.Defaults);
  Result.AppendText(Result.Paragraphs[0], S);
  if ANum then
  begin
    Result.AppendElement(Result.Paragraphs[0], TPageNumberElement.Create);
    Result.AppendText(Result.Paragraphs[0], WideChar($FFFC));
  end;
end;

{ Six pages: a bare title page; a preface numbered i, ii; a chapter from 1
  with a header holding the page number and odd and even footers. }
procedure THFExportTests.MakeBook;
var
  I: Integer;
  P: TParagraph;

  procedure Code(APara: Integer; E: TInlineElement);
  begin
    Doc.InsertCode(DocPos(APara, 0, 0), E);
  end;

begin
  Doc.AppendText(Doc.Paragraphs[0], 'Title page');
  for I := 1 to 5 do
  begin
    P := Doc.AppendParagraph;
    Doc.AppendElement(P, TPageBreakElement.Create);
    Doc.AppendText(P, 'Body page ' + UnicodeString(IntToStr(I + 1)));
  end;
  Code(0, TPageNumberingElement.CreateSuppress);
  Code(0, TPageNumberingElement.CreateFormat(ppBottomCenter, psLowerRoman));
  Code(1, TPageNumberingElement.CreateRestart(1));
  Code(3, TPageNumberingElement.CreateRestart(1));
  Code(3, TPageNumberingElement.CreateFormat(ppBottomOutside, psArabic));
  Code(3, THeaderFooterElement.Create(hfHeaderA, hoEveryPage, HFContent(Doc, 'Chapter One - page ', True)));
  Code(3, THeaderFooterElement.Create(hfFooterA, hoOddPages, HFContent(Doc, 'odd footer', False)));
  Code(3, THeaderFooterElement.Create(hfFooterB, hoEvenPages, HFContent(Doc, 'even footer', False)));
end;

function THFExportTests.PartText(const AName: string): string;
var
  S: TMemoryStream;
begin
  S := Parts.OpenPart(AName);
  try
    Result := '';
    SetLength(Result, S.Size);
    if S.Size > 0 then
      S.ReadBuffer(Result[1], S.Size);
  finally
    S.Free;
  end;
end;

{ "Text<note 1> more<note 2> end.", the second note partly bold. }
procedure MakeNotes(D: TDocument);
var
  P: TParagraph;
  N: TDocument;
begin
  P := D.Paragraphs[0];
  D.AppendText(P, 'Text');
  N := NewContentDocument(D.Defaults);
  N.AppendText(N.Paragraphs[0], 'First note.');
  D.AppendElement(P, TFootnoteElement.Create(N));
  D.AppendText(P, WideChar($FFFC) + ' more');
  N := NewContentDocument(D.Defaults);
  N.AppendElement(N.Paragraphs[0], TToggleElement.Create(tgBold, True));
  N.AppendText(N.Paragraphs[0], 'Bold');
  N.AppendElement(N.Paragraphs[0], TToggleElement.Create(tgBold, False));
  N.AppendText(N.Paragraphs[0], ' second note.');
  D.AppendElement(P, TFootnoteElement.Create(N));
  D.AppendText(P, WideChar($FFFC) + ' end.');
end;

procedure THFExportTests.FootnotesInWord;
var
  D, F: string;
begin
  MakeNotes(Doc);
  BuildDocxParts(Doc, Parts);
  D := PartText('word/document.xml');
  F := PartText('word/footnotes.xml');
  AssertTrue('first reference', Pos('<w:footnoteReference w:id="1"/>', D) > 0);
  AssertTrue('second reference', Pos('<w:footnoteReference w:id="2"/>', D) > 0);
  AssertTrue('in order', Pos('w:id="1"', D) < Pos('w:id="2"', D));
  AssertTrue('the text goes on', Pos('> more<', D) > 0);
  AssertTrue('separator', Pos('<w:separator/>', F) > 0);
  AssertTrue('note text', Pos('First note.', F) > 0);
  AssertTrue('its number', Pos('<w:footnoteRef/>', F) > 0);
  AssertTrue('formatting kept', Pos('<w:b/><w:bCs/></w:rPr><w:t xml:space="preserve">Bold</w:t>', F) > 0);
  AssertTrue('related', Pos('relationships/footnotes"', PartText('word/_rels/document.xml.rels')) > 0);
  AssertTrue('typed', Pos('wordprocessingml.footnotes+xml', PartText('[Content_Types].xml')) > 0);
  AssertTrue('separators named', Pos('<w:footnotePr>', PartText('word/settings.xml')) > 0);
end;

procedure THFExportTests.FootnotesInOdt;
var
  C: string;
begin
  MakeNotes(Doc);
  BuildOdtParts(Doc, Parts);
  C := PartText('content.xml');
  AssertTrue('first note', Pos('<text:note text:id="ftn1" text:note-class="footnote">' +
    '<text:note-citation>1</text:note-citation><text:note-body>', C) > 0);
  AssertTrue('its text', Pos('First note.', C) > 0);
  AssertTrue('second note', Pos('<text:note-citation>2</text:note-citation>', C) > 0);
  AssertTrue('the text goes on', Pos('</text:note> more', C) > 0);
  AssertTrue('bold kept in a style of content.xml', Pos('<text:span text:style-name="T', C) > 0);
end;

procedure THFExportTests.SectionsFollowThePages;
var
  S: TDesignSections;
begin
  MakeBook;
  S := DesignSections(Doc);
  AssertEquals('title, preface, chapter', 3, Length(S));
  AssertEquals('preface begins at paragraph 1', 1, S[1].Paragraph);
  AssertEquals('restarts at 1', 1, S[1].Start);
  AssertTrue('roman', S[1].Style = psLowerRoman);
  { The suppress code makes the title page's own look; the section's is
    the one it would have without. }
  AssertTrue('numbered section', S[0].Odd.NumPos = ppBottomCenter);
  AssertTrue('title page of its own', S[0].HasFirst);
  AssertTrue('title page bare', S[0].First.NumPos = ppNone);
  AssertFalse('the others have none', S[1].HasFirst or S[2].HasFirst);
  AssertEquals('chapter begins at paragraph 3', 3, S[2].Paragraph);
  AssertEquals('chapter page 1 is physical page 4', 3, S[2].FirstPage);
  AssertEquals(1, S[2].FirstNumber);
  { Page 4 is even, OpenWP prints the even footer there; by its number (1)
    Word calls it odd, so the looks are exchanged. }
  AssertEquals('odd-numbered pages show the even footer', 'even footer',
    UTF8Encode(OddNumberLook(S[2]).Footers[0].Content.Paragraphs[0].PlainText));
  AssertTrue('odd and even pages differ', NeedsEvenPages(S));
end;

procedure THFExportTests.NoDesignNoSections;
begin
  Doc.AppendText(Doc.Paragraphs[0], 'plain');
  AssertEquals(0, Length(DesignSections(Doc)));
  BuildDocxParts(Doc, Parts);
  AssertFalse('no header parts', Parts.Has('word/header1.xml'));
  AssertTrue(Pos('headerReference', PartText('word/document.xml')) = 0);
end;

procedure THFExportTests.WordGetsHeadersFootersAndNumbers;
var
  D, Settings, Types, Rels, All: string;
  I: Integer;
begin
  MakeBook;
  BuildDocxParts(Doc, Parts);
  D := PartText('word/document.xml');
  Settings := PartText('word/settings.xml');
  Types := PartText('[Content_Types].xml');
  Rels := PartText('word/_rels/document.xml.rels');
  AssertTrue('header references', Pos('<w:headerReference w:type="default"', D) > 0);
  AssertTrue('even footers', Pos('<w:footerReference w:type="even"', D) > 0);
  AssertTrue('even and odd setting', Pos('<w:evenAndOddHeaders/>', Settings) > 0);
  AssertTrue('roman, from 1', Pos('<w:pgNumType w:fmt="lowerRoman" w:start="1"/>', D) > 0);
  AssertTrue('a title page', Pos('<w:titlePg/></w:sectPr>', D) > 0);
  AssertEquals('only one', 1, (Length(D) - Length(StringReplace(D, '<w:titlePg/>', '', [rfReplaceAll]))) div 12);
  AssertTrue('its footer', Pos('<w:footerReference w:type="first"', D) > 0);
  AssertTrue('arabic, from 1', Pos('<w:pgNumType w:fmt="decimal" w:start="1"/>', D) > 0);
  AssertTrue('header type', Pos('wordprocessingml.header+xml', Types) > 0);
  AssertTrue('footer relation', Pos('relationships/footer"', Rels) > 0);
  All := '';
  I := 1;
  while Parts.Has('word/header' + IntToStr(I) + '.xml') or Parts.Has('word/footer' + IntToStr(I) + '.xml') do
  begin
    if Parts.Has('word/header' + IntToStr(I) + '.xml') then
      All := All + PartText('word/header' + IntToStr(I) + '.xml');
    if Parts.Has('word/footer' + IntToStr(I) + '.xml') then
      All := All + PartText('word/footer' + IntToStr(I) + '.xml');
    Inc(I);
  end;
  AssertTrue('header text', Pos('Chapter One - page ', All) > 0);
  AssertTrue('page fields', Pos('w:instr=" PAGE "', All) > 0);
  AssertTrue('footers', (Pos('odd footer', All) > 0) and (Pos('even footer', All) > 0));
  { The section break stands in for the page break of the paragraph that
    begins a section. }
  AssertEquals('five breaks, two of them now section breaks', 3, Length(D) - Length(StringReplace(D, '<w:pageBreakBefore/>',
    '<w:pageBreakBefore/', [rfReplaceAll])));
end;

procedure THFExportTests.OdtGetsMasterPages;
var
  St, C: string;
begin
  MakeBook;
  BuildOdtParts(Doc, Parts);
  St := PartText('styles.xml');
  C := PartText('content.xml');
  AssertTrue('a header', Pos('<style:header>', St) > 0);
  AssertTrue('even footers', Pos('<style:footer-left>', St) > 0);
  AssertTrue('roman numbers', Pos('style:num-format="i"', St) > 0);
  AssertTrue('header text', Pos('Chapter One - page ', St) > 0);
  AssertTrue('three master pages', Pos('style:name="Section3"', St) > 0);
  AssertTrue('a bare first page', Pos('<style:footer-first><text:p/></style:footer-first>', St) > 0);
  AssertTrue('sections begin with their master page', Pos('style:master-page-name="Section2"', C) > 0);
  AssertTrue('and restart the numbering', Pos('style:page-number="1"', C) > 0);
end;

initialization
  RegisterTest(TStapleTests);
  RegisterTest(THFExportTests);
  RegisterTest(TPageNumberingTests);
  RegisterTest(TSuperscriptTests);
  RegisterTest(TBlockProtectTests);
end.
