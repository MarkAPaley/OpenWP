unit TestFloats;

{ Floating pictures: against the left or right edge of the column, the text
  wrapping down the other side, kept whole on a page. }

{$I defines.inc}

interface

uses
  SysUtils, Classes, fpcunit, testregistry, DocumentTokens, DocumentModel,
  DocPackage, Layout, WpImage, DocxExport, DocxFormat, OdfFormat, Editor, TestLayout, TestHelpers;

type
  TFloatTests = class(TTestCase)
  private
    Doc: TDocument;
    M: TFixedMeasurer;
    L: TDocumentLayout;
    function Square: IWpImage;
    function Words(N: Integer): UnicodeString;
    procedure AddFloat(P: TParagraph; AWidth: Double; ASide: TImageHPos);
    procedure Make(APageHeight: Double = 0);
    function Chars(APara, ALine: Integer): Integer;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TextWrapsBesideALeftFloat;
    procedure TextWrapsBesideARightFloat;
    procedure WrapGoesOnIntoTheNextParagraph;
    procedure FitTakesAShareOfTheColumn;
    procedure FloatsOnOneSideStack;
    procedure AFloatIsKeptWholeOnItsPage;
    procedure AHardPageBreakEndsTheWrap;
    procedure AddingAFloatRelaysTheParagraphsAfter;
    procedure CodeLabelAndEquality;
    procedure SurvivesSavingAndLoading;
    procedure SurvivesWordAndOdt;
    procedure WidowControlLeavesTiedLinesBesideIt;
    procedure TheLinesBesideItAreKeptWithIt;
    procedure BlockProtectDoesNotPartLinesFromIt;
    procedure AHardBreakInsideAParagraphEndsTheWrap;
    procedure OtherColumnsEndTheWrap;
    procedure BalancedColumnsKeepTiedLinesTogether;
    procedure TypingBesideItMovesItIncrementally;
    procedure CutAndPasteMovesAPicture;
  end;

implementation

{ A 100 x 100 pixel picture (only its header: the layout needs no more). }
function TFloatTests.Square: IWpImage;
var
  B: TBytes;
  I: Integer;
const
  Sig: array[0..15] of Byte = ($89, $50, $4E, $47, $0D, $0A, $1A, $0A, 0, 0, 0, 13, $49, $48, $44, $52);
begin
  B := nil;
  SetLength(B, 33);
  FillChar(B[0], 33, 0);
  for I := 0 to 15 do
    B[I] := Sig[I];
  B[19] := 100;
  B[23] := 100;
  Result := CreateImage(B);
end;

{ N words "aaaa ": with the fixed measurer 50 wide each, so six fit on a
  300-wide line and four beside a 100-wide picture. }
function TFloatTests.Words(N: Integer): UnicodeString;
var
  I: Integer;
begin
  Result := '';
  for I := 1 to N do
    Result := Result + 'aaaa ';
end;

procedure TFloatTests.AddFloat(P: TParagraph; AWidth: Double; ASide: TImageHPos);
begin
  Doc.AppendElement(P, TImageElement.CreatePlaced(Square, AWidth, 'pic', FloatPlacement(ASide)));
  Doc.AppendText(P, UnicodeString(WideChar(ObjectCharacter)));
end;

procedure TFloatTests.Make(APageHeight: Double);
begin
  L.Free;
  L := TDocumentLayout.Create(Doc, M, 300, 0);
  L.PageHeight := APageHeight;
  L.Build;
end;

function TFloatTests.Chars(APara, ALine: Integer): Integer;
begin
  with L.Paragraphs[APara].Lines[ALine] do
    Result := EndCol - StartCol;
end;

procedure TFloatTests.SetUp;
begin
  Doc := TDocument.Create;
  M := TFixedMeasurer.Create;
  L := nil;
end;

procedure TFloatTests.TearDown;
begin
  L.Free;
  M.Free;
  Doc.Free;
end;

{ A 100-point picture and 9 points of room: lines whose top is above 109
  (lines of 12, so the first ten) start at 109 and hold four words. }
procedure TFloatTests.TextWrapsBesideALeftFloat;
var
  O: TPageObjectArray;
begin
  AddFloat(Doc.Paragraphs[0], 100, ihLeft);
  Doc.AppendText(Doc.Paragraphs[0], Words(80));
  Make;
  AssertEquals('beside it', 109.0, L.Paragraphs[0].Lines[0].X, 1e-6);
  AssertEquals('four words', 20 + 1, Chars(0, 0));    { (the object character too) }
  AssertEquals('the tenth line still beside it', 20, Chars(0, 9));
  AssertEquals('below it: the whole width', 0.0, L.Paragraphs[0].Lines[10].X, 1e-6);
  AssertEquals('six words', 30, Chars(0, 10));
  O := L.FloatObjects(0);
  AssertEquals('one picture', 1, Length(O));
  AssertEquals('at the left', 0.0, O[0].X, 1e-6);
  AssertEquals('level with the first line', L.Paragraphs[0].Lines[0].PageY, O[0].Y, 1e-6);
  AssertEquals('width', 100.0, O[0].W, 1e-6);
  AssertEquals('height', 100.0, O[0].H, 1e-6);
  AssertEquals('not a page picture', 0, Length(L.PageObjects(0)));
end;

procedure TFloatTests.TextWrapsBesideARightFloat;
var
  O: TPageObjectArray;
begin
  Doc.AppendText(Doc.Paragraphs[0], Words(3));
  AddFloat(Doc.Paragraphs[0], 100, ihRight);
  Doc.AppendText(Doc.Paragraphs[0], Words(80));
  Make;
  AssertEquals('from the left margin', 0.0, L.Paragraphs[0].Lines[0].X, 1e-6);
  AssertEquals('four words on the first line', 21, Chars(0, 0));
  AssertEquals('below it', 30, Chars(0, 10));
  O := L.FloatObjects(0);
  AssertEquals('at the right', 200.0, O[0].X, 1e-6);
end;

procedure TFloatTests.WrapGoesOnIntoTheNextParagraph;
begin
  AddFloat(Doc.Paragraphs[0], 100, ihLeft);
  Doc.AppendText(Doc.Paragraphs[0], 'aaaa');
  Doc.AppendText(Doc.AppendParagraph, Words(80));
  Make;
  { The second paragraph starts at 12: its lines at 12 + 12k are beside the
    picture up to k = 8 (108). }
  AssertEquals('beside it', 20, Chars(1, 0));
  AssertEquals('the last line beside it', 20, Chars(1, 8));
  AssertEquals('below it', 30, Chars(1, 9));
end;

procedure TFloatTests.FitTakesAShareOfTheColumn;
var
  O: TPageObjectArray;
begin
  AddFloat(Doc.Paragraphs[0], 0, ihLeft);
  Doc.AppendText(Doc.Paragraphs[0], Words(10));
  Make;
  O := L.FloatObjects(0);
  AssertEquals('40% of 300', 120.0, O[0].W, 1e-6);
  AssertEquals('beside it', 129.0, L.Paragraphs[0].Lines[0].X, 1e-6);
end;

procedure TFloatTests.FloatsOnOneSideStack;
var
  O: TPageObjectArray;
begin
  AddFloat(Doc.Paragraphs[0], 50, ihLeft);
  AddFloat(Doc.Paragraphs[0], 50, ihLeft);
  Doc.AppendText(Doc.Paragraphs[0], Words(80));
  Make;
  O := L.FloatObjects(0);
  AssertEquals('two', 2, Length(O));
  AssertEquals('the first at the top', L.Paragraphs[0].Lines[0].PageY, O[0].Y, 1e-6);
  AssertEquals('the second below it', L.Paragraphs[0].Lines[0].PageY + 59, O[1].Y, 1e-6);
  { Beside both: tops up to 117 (59 + 50 + 9 = 118). }
  AssertEquals('beside the second', 59.0, L.Paragraphs[0].Lines[9].X, 1e-6);
  AssertEquals('below both', 0.0, L.Paragraphs[0].Lines[10].X, 1e-6);
end;

{ Twelve lines (144 of a 200 page), then a paragraph with a 100-high
  picture: it does not fit below them, so the paragraph starts page 2. }
procedure TFloatTests.AFloatIsKeptWholeOnItsPage;
var
  P: TParagraph;
begin
  Doc.AppendText(Doc.Paragraphs[0], Words(72));
  P := Doc.AppendParagraph;
  AddFloat(P, 100, ihLeft);
  Doc.AppendText(P, Words(10));
  Make(200);
  AssertEquals('twelve lines', 12, Length(L.Paragraphs[0].Lines));
  AssertEquals('the picture''s paragraph on page 2', 1, L.Paragraphs[1].Lines[0].Page);
  AssertEquals('none on page 1', 0, Length(L.FloatObjects(0)));
  AssertEquals('on page 2', 1, Length(L.FloatObjects(1)));
  AssertEquals('at its top', 0.0, L.FloatObjects(1)[0].Y, 1e-6);
end;

procedure TFloatTests.AHardPageBreakEndsTheWrap;
begin
  AddFloat(Doc.Paragraphs[0], 100, ihLeft);
  Doc.AppendText(Doc.Paragraphs[0], 'aaaa');
  Doc.AppendElement(Doc.Paragraphs[0], TPageBreakElement.Create);
  Doc.AppendText(Doc.AppendParagraph, Words(20));
  Make(400);
  AssertEquals('the next page has the whole width', 30, Chars(1, 0));
end;

procedure TFloatTests.AddingAFloatRelaysTheParagraphsAfter;
var
  Fresh: TDocumentLayout;
begin
  Doc.AppendText(Doc.Paragraphs[0], 'aaaa');
  Doc.AppendText(Doc.AppendParagraph, Words(80));
  Make(400);
  AssertEquals('no picture yet', 30, Chars(1, 0));
  Doc.InsertCode(DocPos(0, 0, 0), TImageElement.CreatePlaced(Square, 100, 'pic', FloatPlacement(ihRight)));
  Doc.InsertText(DocPos(0, 1, 0), UnicodeString(WideChar(ObjectCharacter)));
  L.Update;
  AssertEquals('the next paragraph wraps now', 20, Chars(1, 0));
  Fresh := TDocumentLayout.Create(Doc, M, 300, 0);
  try
    Fresh.PageHeight := 400;
    Fresh.Build;
    AssertTrue('same as a fresh layout', LayoutsEqual(L, Fresh));
  finally
    Fresh.Free;
  end;
end;

procedure TFloatTests.CodeLabelAndEquality;
var
  E: TImageElement;
begin
  E := TImageElement.CreatePlaced(Square, 72, 'pic', FloatPlacement(ihRight));
  try
    AssertU('label', 'GRAPHIC:pic 1" float right', E.CodeLabel);
  finally
    E.Free;
  end;
  AssertTrue('left and right differ', not PlacementEquals(FloatPlacement(ihLeft), FloatPlacement(ihRight)));
  AssertTrue('a float is not in line', not PlacementEquals(FloatPlacement(ihLeft), InlinePlacement));
  AssertTrue('centre is taken as left', FloatPlacement(ihCenter).HPos = ihLeft);
end;

procedure TFloatTests.SurvivesSavingAndLoading;
var
  Back: TDocument;
  Parts: TPackageParts;
  E: TImageElement;
begin
  AddFloat(Doc.Paragraphs[0], 90, ihRight);
  Doc.AppendText(Doc.Paragraphs[0], 'after');
  Back := TDocument.Create;
  Parts := TPackageParts.Create;
  try
    BuildPackageParts(Doc, Parts);
    LoadDocumentFromParts(Back, Parts);
    AssertTrue('documents equal', DocumentsEqual(Doc, Back));
    E := TImageElement(Back.Paragraphs[0][0]);
    AssertTrue('a float', E.Placement.Anchor = iaFloat);
    AssertTrue('on the right', E.Placement.HPos = ihRight);
  finally
    Parts.Free;
    Back.Free;
  end;
end;

{ A float exported to .docx and .odt comes back as the same float. }
procedure TFloatTests.SurvivesWordAndOdt;
var
  Back: TDocument;
  Side: TImageHPos;
  Fmt: Integer;
  Path: string;
  E: TImageElement;
begin
  for Side in [ihLeft, ihRight] do
    for Fmt := 0 to 1 do
    begin
      Doc.Reset;
      Doc.AppendText(Doc.Paragraphs[0], 'before ');
      AddFloat(Doc.Paragraphs[0], 90, Side);
      Doc.AppendText(Doc.Paragraphs[0], 'after');
      Back := TDocument.Create;
      try
        if Fmt = 0 then
        begin
          Path := TempFilePath('float.docx');
          SaveDocumentAsDocx(Doc, Path);
          LoadDocumentFromDocx(Back, Path);
        end
        else
        begin
          Path := TempFilePath('float.odt');
          SaveDocumentAsOdt(Doc, Path);
          LoadDocumentFromOdt(Back, Path);
        end;
        AssertU('text', 'before ' + UnicodeString(WideChar(ObjectCharacter)) + 'after',
          Back.Paragraphs[0].PlainText);
        AssertEquals('one picture', 1, Length(ImagesIn(Back.Paragraphs[0])));
        E := ImagesIn(Back.Paragraphs[0])[0];
        AssertTrue('a float, format ' + IntToStr(Fmt),
          PlacementEquals(E.Placement, FloatPlacement(Side)));
        AssertEquals('width', 90.0, E.Width, 0.01);
      finally
        Back.Free;
      end;
    end;
end;

{ Six lines of filler (72), then a picture's paragraph: ten lines beside
  it (tops 0 to 108, all on page 1 down to 192) and an eleventh below.
  Widow control would pull the tenth line over to keep the eleventh
  company, narrowed on page 2; it stays, and the last line goes alone. }
procedure TFloatTests.WidowControlLeavesTiedLinesBesideIt;
var
  P: TParagraph;
begin
  Doc.AppendText(Doc.Paragraphs[0], Words(36));
  P := Doc.AppendParagraph;
  AddFloat(P, 100, ihLeft);
  Doc.AppendText(P, Words(42));
  Make(200);
  AssertEquals('eleven lines', 11, Length(L.Paragraphs[1].Lines));
  AssertTrue('the tenth is tied', L.Paragraphs[1].Lines[9].Tied);
  AssertTrue('the first is not (the picture goes with it)', not L.Paragraphs[1].Lines[0].Tied);
  AssertEquals('the tenth line stays beside the picture', 0, L.Paragraphs[1].Lines[9].Page);
  AssertEquals('the last goes on', 1, L.Paragraphs[1].Lines[10].Page);
end;

{ Eight lines of filler (96): the picture (100) would fit below them, but
  the next paragraph's lines beside it reach to 120 below its paragraph's
  top: all of it starts page 2. }
procedure TFloatTests.TheLinesBesideItAreKeptWithIt;
var
  P: TParagraph;
  I: Integer;
begin
  Doc.AppendText(Doc.Paragraphs[0], Words(48));
  P := Doc.AppendParagraph;
  AddFloat(P, 100, ihLeft);
  Doc.AppendText(P, 'aaaa');
  Doc.AppendText(Doc.AppendParagraph, Words(80));
  Make(200);
  AssertEquals('the picture''s paragraph on page 2', 1, L.Paragraphs[1].Lines[0].Page);
  for I := 0 to 8 do
  begin
    AssertTrue('tied', L.Paragraphs[2].Lines[I].Tied);
    AssertEquals('beside it, on its page', 1, L.Paragraphs[2].Lines[I].Page);
  end;
  AssertTrue('below it: free', not L.Paragraphs[2].Lines[9].Tied);
end;

{ A protected paragraph beside a picture that does not fit in what is
  left of the page: it is divided rather than moved away from the picture. }
procedure TFloatTests.BlockProtectDoesNotPartLinesFromIt;
var
  P: TParagraph;
begin
  Doc.AppendText(Doc.Paragraphs[0], Words(84));
  P := Doc.AppendParagraph;
  AddFloat(P, 100, ihLeft);
  Doc.AppendText(P, 'aaaa');
  P := Doc.AppendParagraph;
  Doc.AppendElement(P, TToggleElement.Create(tgBlockProtect, True));
  Doc.AppendText(P, Words(80));
  Make(300);
  AssertEquals('fourteen lines of filler', 14, Length(L.Paragraphs[0].Lines));
  AssertEquals('the picture on page 1', 0, L.Paragraphs[1].Lines[0].Page);
  AssertEquals('the protected paragraph starts beside it', 0, L.Paragraphs[2].Lines[0].Page);
  AssertEquals('its last line beside it too', 0, L.Paragraphs[2].Lines[8].Page);
  AssertEquals('and it goes on over the page', 1,
    L.Paragraphs[2].Lines[High(L.Paragraphs[2].Lines)].Page);
end;

procedure TFloatTests.AHardBreakInsideAParagraphEndsTheWrap;
begin
  AddFloat(Doc.Paragraphs[0], 100, ihLeft);
  Doc.AppendText(Doc.Paragraphs[0], 'aaaa');
  Doc.AppendElement(Doc.Paragraphs[0], TPageBreakElement.Create);
  Doc.AppendText(Doc.Paragraphs[0], Words(20));
  Make(400);
  AssertEquals('after the break', 1, L.Paragraphs[0].Lines[1].Page);
  AssertEquals('the whole width', 30, Chars(0, 1));
  AssertEquals('from the margin', 0.0, L.Paragraphs[0].Lines[1].X, 1e-6);
end;

procedure TFloatTests.OtherColumnsEndTheWrap;
var
  P: TParagraph;
begin
  Doc.AppendElement(Doc.Paragraphs[0], TColumnsElement.Create(MakeColumnDef(2, 10, False)));
  AddFloat(Doc.Paragraphs[0], 50, ihLeft);
  Doc.AppendText(Doc.Paragraphs[0], 'aaaa');
  P := Doc.AppendParagraph;
  Doc.AppendElement(P, TColumnsElement.Create(NoColumns));
  Doc.AppendText(P, Words(20));
  Make(400);
  AssertEquals('one column again: the whole width', 30, Chars(1, 0));
  AssertTrue('not tied', not L.Paragraphs[1].Lines[0].Tied);
end;

{ Two balanced columns 145 wide: beside a 50-point picture one word a line
  (tops 0 to 48), then three.  Seven lines would balance to 50 (the
  picture's height): four lines, putting the fifth, still beside the
  picture, in the second column; the first column takes five instead. }
procedure TFloatTests.BalancedColumnsKeepTiedLinesTogether;
var
  I: Integer;
begin
  Doc.AppendElement(Doc.Paragraphs[0], TColumnsElement.Create(MakeColumnDef(2, 10, True)));
  AddFloat(Doc.Paragraphs[0], 50, ihLeft);
  Doc.AppendText(Doc.Paragraphs[0], Words(10));
  Make(400);
  AssertEquals('seven lines', 7, Length(L.Paragraphs[0].Lines));
  for I := 0 to 4 do
    AssertEquals('beside the picture, in its column', 0, L.Paragraphs[0].Lines[I].Col);
  AssertEquals('then the second column', 1, L.Paragraphs[0].Lines[5].Col);
end;

{ As TheLinesBesideItAreKeptWithIt, but the paragraph beside the picture
  grows by typing: the picture's paragraph (not changed itself) moves. }
procedure TFloatTests.TypingBesideItMovesItIncrementally;
var
  P: TParagraph;
  Fresh: TDocumentLayout;
begin
  Doc.AppendText(Doc.Paragraphs[0], Words(48));
  P := Doc.AppendParagraph;
  AddFloat(P, 100, ihLeft);
  Doc.AppendText(P, 'aaaa');
  Doc.AppendText(Doc.AppendParagraph, 'aaaa');
  Make(200);
  AssertEquals('it fits on page 1', 0, L.Paragraphs[1].Lines[0].Page);
  Doc.InsertText(DocPos(2, 0, 4), ' ' + Words(80));
  L.Update;
  AssertEquals('now it starts page 2', 1, L.Paragraphs[1].Lines[0].Page);
  Fresh := TDocumentLayout.Create(Doc, M, 300, 0);
  try
    Fresh.PageHeight := 200;
    Fresh.Build;
    AssertTrue('same as a fresh layout', LayoutsEqual(L, Fresh));
  finally
    Fresh.Free;
  end;
end;

{ A picture is a code and its object character: cut together, pasted
  elsewhere, it keeps its image, width and placement. }
procedure TFloatTests.CutAndPasteMovesAPicture;
var
  Ed: TEditor;
  Got: TImageElementArray;
begin
  Doc.AppendText(Doc.Paragraphs[0], 'ab');
  AddFloat(Doc.Paragraphs[0], 90, ihRight);
  Doc.AppendText(Doc.Paragraphs[0], 'cd');
  Doc.AppendText(Doc.AppendParagraph, 'xy');
  Ed := TEditor.Create(Doc);
  try
    Ed.SetCaret(0, 2, False);
    Ed.MoveRight(True);
    Ed.Cut;
    AssertU('cut', 'abcd', Doc.Paragraphs[0].PlainText);
    AssertEquals('no picture left', 0, Length(ImagesIn(Doc.Paragraphs[0])));
    Ed.SetCaret(1, 1, False);
    Ed.Paste;
    Ed.Paste;
    AssertU('pasted twice', 'x' + UnicodeString(WideChar(ObjectCharacter)) +
      UnicodeString(WideChar(ObjectCharacter)) + 'y', Doc.Paragraphs[1].PlainText);
    Got := ImagesIn(Doc.Paragraphs[1]);
    AssertEquals('two pictures', 2, Length(Got));
    AssertTrue('same image', SameImage(Got[1].Image, Square));
    AssertEquals('width', 90.0, Got[1].Width, 1e-9);
    AssertTrue('still a right float', PlacementEquals(Got[1].Placement, FloatPlacement(ihRight)));
    Ed.Undo;
    Ed.Undo;
    Ed.Undo;
    AssertEquals('undone: back where it was', 1, Length(ImagesIn(Doc.Paragraphs[0])));
    AssertU('undone text', 'xy', Doc.Paragraphs[1].PlainText);
  finally
    Ed.Free;
  end;
end;

initialization
  RegisterTest(TFloatTests);

end.
