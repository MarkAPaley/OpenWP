unit TestRevealCodes;

{$I defines.inc}

interface

uses
  SysUtils, Types, fpcunit, testregistry, DocumentTokens, Formatting, DocumentModel,
  RevealCodes, TestHelpers;

type
  TRevealCodesTests = class(TTestCase)
  private
    Doc: TDocument;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure LineShowsCodesInBrackets;
    procedure HebrewParagraphWithDirectionAndLanguage;
    procedure DocumentTextJoinsParagraphsWithLineFeed;
    procedure ItemsDescribeEachElement;
    procedure ExplainReportsTheCodeThatSetAProperty;
    procedure ExplainReportsDefaults;
    procedure ExplainFollowsTheCodeAcrossParagraphs;
    procedure ParagraphDirectionIsTheOneAtItsFirstText;
    procedure SlotLevelsRunHebrewRightToLeft;
    procedure CodesTakeTheDirectionOfTheTextAroundThem;
  end;

implementation

procedure TRevealCodesTests.SetUp;
begin
  Doc := TDocument.Create;
end;

procedure TRevealCodesTests.TearDown;
begin
  Doc.Free;
end;

procedure TRevealCodesTests.LineShowsCodesInBrackets;
var
  P: TParagraph;
begin
  BuildHelloWorld(Doc);
  P := Doc.Paragraphs[0];
  AssertU('line', 'Hello [BOLD ON]world[BOLD OFF]![PARA]', RevealCodesLine(P));
  Doc.AppendElement(P, TFontFamilyElement.Create('Arial'));
  Doc.AppendElement(P, TFontSizeElement.Create(RelativeSize(150)));
  Doc.AppendElement(P, TFontSizeElement.Create(AbsoluteSize(10.5)));
  AssertU('value codes',
    'Hello [BOLD ON]world[BOLD OFF]![FONT:Arial][SIZE:150%][SIZE:10.5pt][PARA]',
    RevealCodesLine(P));
end;

procedure TRevealCodesTests.HebrewParagraphWithDirectionAndLanguage;
var
  P: TParagraph;
begin
  P := Doc.Paragraphs[0];
  Doc.AppendElement(P, TDirectionElement.Create(tdRTL));
  Doc.AppendElement(P, TLanguageElement.Create('he-IL'));
  Doc.AppendText(P, HebrewHello);
  AssertU('line', '[DIR:RTL][LANG:he-IL]' + HebrewHello + '[PARA]', RevealCodesLine(P));
end;

procedure TRevealCodesTests.DocumentTextJoinsParagraphsWithLineFeed;
begin
  Doc.AppendText(Doc.Paragraphs[0], 'one');
  Doc.AppendText(Doc.AppendParagraph, 'two');
  AssertU('text', 'one[PARA]' + #10 + 'two[PARA]', RevealCodesText(Doc));
end;

procedure TRevealCodesTests.ItemsDescribeEachElement;
var
  Items: TRevealItems;
begin
  BuildHelloWorld(Doc);
  Items := BuildRevealItems(Doc.Paragraphs[0]);
  AssertEquals('count', 5, Length(Items));
  AssertFalse('text is not a code', Items[0].IsCode);
  AssertTrue('bold on is a code', Items[1].IsCode);
  AssertU('label', 'BOLD ON', Items[1].Text);
  AssertEquals('index', 3, Items[3].ElementIndex);
  AssertTrue('id matches', Items[1].ElementID = Doc.Paragraphs[0][1].ID);
end;

procedure TRevealCodesTests.ExplainReportsTheCodeThatSetAProperty;
var
  Text: UnicodeString;
begin
  BuildHelloWorld(Doc);
  Text := ExplainProperty(Doc, DocPos(0, 2, 0), fpBold);
  AssertTrue('names the value', Pos('Bold = ON', Text) = 1);
  AssertTrue('names the code', Pos('[BOLD ON]', Text) > 0);
end;

procedure TRevealCodesTests.ExplainReportsDefaults;
begin
  BuildHelloWorld(Doc);
  AssertU('font', 'Font = Times New Roman, document default',
    ExplainProperty(Doc, DocPos(0, 2, 0), fpFontFamily));
  AssertU('bold before the code', 'Bold = OFF, document default',
    ExplainProperty(Doc, DocPos(0, 0, 2), fpBold));
end;

procedure TRevealCodesTests.ExplainFollowsTheCodeAcrossParagraphs;
var
  Text: UnicodeString;
begin
  Doc.AppendElement(Doc.Paragraphs[0], TLanguageElement.Create('he-IL'));
  Doc.AppendText(Doc.AppendParagraph, 'later');
  Text := ExplainProperty(Doc, DocPos(1, 0, 0), fpLanguage);
  AssertTrue('value', Pos('Language = he-IL', Text) = 1);
  AssertTrue('code', Pos('[LANG:he-IL]', Text) > 0);
end;

procedure TRevealCodesTests.ParagraphDirectionIsTheOneAtItsFirstText;
var
  State: TFormattingState;
  P: TParagraph;
begin
  P := Doc.Paragraphs[0];
  Doc.AppendElement(P, TDirectionElement.Create(tdRTL));
  Doc.AppendText(P, HebrewHello);
  Doc.AppendElement(P, TDirectionElement.Create(tdLTR));
  State := DefaultFormattingState(Doc.Defaults);
  AssertTrue('the code before the text counts', RevealParagraphRTL(P, State));
  AssertTrue('the state comes back as at the end', State.Direction = tdLTR);

  P := Doc.AppendParagraph;
  Doc.AppendText(P, 'left');
  Doc.AppendElement(P, TDirectionElement.Create(tdRTL));
  State := DefaultFormattingState(Doc.Defaults);
  AssertFalse('a code after the text does not', RevealParagraphRTL(P, State));

  P := Doc.AppendParagraph;
  AssertTrue('no text: the direction at the end', RevealParagraphRTL(P, State));
end;

procedure TRevealCodesTests.SlotLevelsRunHebrewRightToLeft;
var
  P: TParagraph;
  L: TByteDynArray;
  I, N: Integer;
begin
  P := Doc.Paragraphs[0];
  Doc.AppendElement(P, TDirectionElement.Create(tdRTL));
  Doc.AppendText(P, HebrewHello + ' OpenWP');
  N := Length(HebrewHello);
  L := RevealSlotLevels(P, True);
  AssertEquals('one level per slot', Doc.SlotCount(0), Length(L));
  AssertEquals('the code at the start of a right-to-left paragraph', 1, L[0]);
  for I := 1 to N do
    AssertEquals('Hebrew letter ' + IntToStr(I), 1, L[I]);
  AssertEquals('Latin letters in it', 2, L[N + 2]);

  L := RevealSlotLevels(P, False);
  AssertEquals('Hebrew in a left-to-right paragraph', 1, L[1]);
  AssertEquals('Latin in a left-to-right paragraph', 0, L[N + 2]);
end;

procedure TRevealCodesTests.CodesTakeTheDirectionOfTheTextAroundThem;
var
  P: TParagraph;
  L: TByteDynArray;
  N: Integer;
begin
  P := Doc.Paragraphs[0];
  Doc.AppendText(P, HebrewHello);
  Doc.AppendElement(P, TToggleElement.Create(tgBold, True));
  Doc.AppendText(P, HebrewHello);
  N := Length(HebrewHello);
  L := RevealSlotLevels(P, False);
  AssertEquals('a code between Hebrew words', 1, L[N]);

  P := Doc.AppendParagraph;
  Doc.AppendText(P, 'ab');
  Doc.AppendElement(P, TToggleElement.Create(tgBold, True));
  Doc.AppendText(P, 'cd');
  L := RevealSlotLevels(P, True);
  AssertEquals('a code between English words', 2, L[2]);
end;

initialization
  RegisterTest(TRevealCodesTests);

end.
