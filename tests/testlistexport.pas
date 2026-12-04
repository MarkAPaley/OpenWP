unit TestListExport;

{ Lists written to Word and ODT files as real lists: read back (by our own
  importers) they number and indent as they did. }

{$I defines.inc}

interface

uses
  SysUtils, Classes, fpcunit, testregistry, DocumentTokens, DocumentModel,
  Layout, DocPackage, DocxExport, DocxFormat, OdfFormat, TestLayout;

type
  TListExportTests = class(TTestCase)
  private
    Doc: TDocument;
    M: TFixedMeasurer;
    procedure Add(const AText: UnicodeString; AStyle: TListStyle; ALevel: Integer = 1;
      AScheme: TNumberScheme = nsParagraph; AStart: Integer = 0);
    function Look(D: TDocument): string;
    function RoundTrip(AOdt: Boolean): TDocument;
    procedure CheckBoth(const AWhat: string);
    function DocxPart(const AName: string): string;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure NumbersAndNestedLevels;
    procedure BulletsBetweenNumbers;
    procedure ARestartCode;
    procedure AParagraphOutsideStartsAgain;
    procedure BodyTextKeepsTheCount;
    procedure OutlineAndLegal;
    procedure LegalStartingBelowTheTop;
    procedure WordGetsANumberingPart;
    procedure ListsAroundATableAndColumns;
    procedure OdtItemHoldingOnlyAListStartsItsLevel;
  end;

implementation

procedure TListExportTests.SetUp;
begin
  Doc := TDocument.Create;
  M := TFixedMeasurer.Create;
end;

procedure TListExportTests.TearDown;
begin
  M.Free;
  Doc.Free;
end;

{ A paragraph with its own list code (lsNone for one outside a list). }
procedure TListExportTests.Add(const AText: UnicodeString; AStyle: TListStyle;
  ALevel: Integer; AScheme: TNumberScheme; AStart: Integer);
var
  P: TParagraph;
begin
  if (Doc.ParagraphCount = 1) and (Doc.Paragraphs[0].Count = 0) then
    P := Doc.Paragraphs[0]
  else
    P := Doc.AppendParagraph;
  Doc.AppendElement(P, TListElement.Create(AStyle, ALevel, AStart, AScheme));
  Doc.AppendText(P, AText);
end;

{ Every paragraph as laid out: its marker, where the marker and the text
  start, and the text. }
function TListExportTests.Look(D: TDocument): string;
var
  L: TDocumentLayout;
  I: Integer;
begin
  Result := '';
  L := TDocumentLayout.Create(D, M, 600, 0);
  try
    L.Build;
    for I := 0 to L.ParagraphCount - 1 do
      with L.Paragraphs[I].Lines[0] do
        Result := Result + Format('[%s @%.1f %.1f %s] ', [UTF8Encode(Marker), MarkerX, X,
          UTF8Encode(D.Paragraphs[I].PlainText)]);
  finally
    L.Free;
  end;
end;

function TListExportTests.RoundTrip(AOdt: Boolean): TDocument;
var
  Parts: TPackageParts;
begin
  Result := TDocument.Create;
  Parts := TPackageParts.Create;
  try
    if AOdt then
    begin
      BuildOdtParts(Doc, Parts);
      LoadDocumentFromOdtParts(Result, Parts);
    end
    else
    begin
      BuildDocxParts(Doc, Parts);
      LoadDocumentFromDocxParts(Result, Parts);
    end;
  finally
    Parts.Free;
  end;
end;

procedure TListExportTests.CheckBoth(const AWhat: string);
var
  B: TDocument;
  Want: string;
begin
  Want := Look(Doc);
  B := RoundTrip(False);
  try
    AssertEquals(AWhat + ' (docx)', Want, Look(B));
  finally
    B.Free;
  end;
  B := RoundTrip(True);
  try
    AssertEquals(AWhat + ' (odt)', Want, Look(B));
  finally
    B.Free;
  end;
end;

function PartString(Parts: TPackageParts; const AName: string): string;
var
  S: TStream;
begin
  Result := '';
  S := Parts.OpenPart(AName);
  try
    SetLength(Result, S.Size);
    if S.Size > 0 then
      S.ReadBuffer(Result[1], S.Size);
  finally
    S.Free;
  end;
end;

function TListExportTests.DocxPart(const AName: string): string;
var
  Parts: TPackageParts;
  S: TStream;
  B: TBytes;
begin
  Parts := TPackageParts.Create;
  try
    BuildDocxParts(Doc, Parts);
    if not Parts.Has(AName) then
      Exit('');
    S := Parts.OpenPart(AName);
    try
      B := nil;
      SetLength(B, S.Size);
      if S.Size > 0 then
        S.ReadBuffer(B[0], S.Size);
      Result := string(TEncoding.UTF8.GetAnsiString(B));
    finally
      S.Free;
    end;
  finally
    Parts.Free;
  end;
end;

procedure TListExportTests.NumbersAndNestedLevels;
begin
  Add('one', lsNumber);
  Add('one a', lsNumber, 2);
  Add('one b', lsNumber, 2);
  Add('one b i', lsNumber, 3);
  Add('two', lsNumber);
  Add('two a', lsNumber, 2);
  CheckBoth('nested');
end;

procedure TListExportTests.BulletsBetweenNumbers;
begin
  Add('one', lsNumber);
  Add('one a', lsNumber, 2);
  Add('a bullet', lsBullet, 2);
  Add('one b', lsNumber, 2);
  Add('two', lsNumber);
  Add('deep bullet', lsBullet, 3);
  Add('a bullet at the top', lsBullet);
  Add('one again', lsNumber, 2);
  CheckBoth('bullets');
end;

procedure TListExportTests.ARestartCode;
begin
  Add('one', lsNumber);
  Add('two', lsNumber);
  Add('five', lsNumber, 1, nsParagraph, 5);
  Add('six', lsNumber);
  Add('six a', lsNumber, 2, nsParagraph, 3);
  Add('six b', lsNumber, 2);
  Add('seven', lsNumber);
  CheckBoth('restart');
end;

procedure TListExportTests.AParagraphOutsideStartsAgain;
begin
  Add('one', lsNumber);
  Add('two', lsNumber);
  Add('plain', lsNone);
  Add('one again', lsNumber);
  Add('two again', lsNumber);
  CheckBoth('outside');
end;

procedure TListExportTests.BodyTextKeepsTheCount;
begin
  Add('one', lsNumber);
  Add('more about one', lsBody);
  Add('two', lsNumber);
  Add('two a', lsNumber, 2);
  Add('more about two a', lsBody, 2);
  Add('two b', lsNumber, 2);
  CheckBoth('body');
end;

procedure TListExportTests.OutlineAndLegal;
begin
  Add('I', lsNumber, 1, nsOutline);
  Add('A', lsNumber, 2, nsOutline);
  Add('1', lsNumber, 3, nsOutline);
  Add('II', lsNumber, 1, nsOutline);
  Add('plain', lsNone);
  Add('1', lsNumber, 1, nsLegal);
  Add('1.1', lsNumber, 2, nsLegal);
  Add('1.2', lsNumber, 2, nsLegal);
  Add('1.2.1', lsNumber, 3, nsLegal);
  Add('2', lsNumber, 1, nsLegal);
  Add('2.1', lsNumber, 2, nsLegal);
  CheckBoth('outline and legal');
end;

{ Legal numbers for an item below a level that has none yet count it as 1;
  a restart below keeps the numbers above. }
procedure TListExportTests.LegalStartingBelowTheTop;
begin
  Add('2', lsNumber, 1, nsLegal);
  Add('2.1', lsNumber, 2, nsLegal);
  Add('plain', lsNone);
  Add('1.1', lsNumber, 2, nsLegal);
  Add('1.2', lsNumber, 2, nsLegal);
  Add('1', lsNumber, 1, nsLegal);
  Add('1.7', lsNumber, 2, nsLegal, 7);
  Add('1.8', lsNumber, 2, nsLegal);
  Add('2', lsNumber, 1, nsLegal);
  Add('2.1', lsNumber, 2, nsLegal);
  CheckBoth('legal below the top');
end;

procedure TListExportTests.WordGetsANumberingPart;
var
  Body, Num: string;
begin
  Add('one', lsNumber);
  Add('two', lsNumber);
  Add('plain', lsNone);
  Add('again', lsNumber);
  Body := DocxPart('word/document.xml');
  Num := DocxPart('word/numbering.xml');
  AssertTrue('an item names its list', Pos('<w:numPr><w:ilvl w:val="0"/><w:numId w:val="1"/>', Body) > 0);
  AssertTrue('no number written as text', (Pos('>1.<', Body) = 0) and (Pos('<w:tab/>', Body) = 0));
  AssertTrue('the next list is another w:num', Pos('<w:numId w:val="2"/>', Body) > 0);
  AssertTrue('Paragraph scheme, level 2', Pos('<w:numFmt w:val="lowerLetter"/><w:lvlText w:val="%2."/>', Num) > 0);
  AssertTrue('two lists, each its own definition', Pos('<w:num w:numId="2"><w:abstractNumId w:val="2"/>', Num) > 0);
  AssertTrue('related', Pos('numbering.xml', DocxPart('word/_rels/document.xml.rels')) > 0);
  AssertTrue('typed', Pos('/word/numbering.xml', DocxPart('[Content_Types].xml')) > 0);
  Doc.Reset;
  Add('no list', lsNone);
  AssertEquals('none without lists', '', DocxPart('word/numbering.xml'));
end;

{ A list goes on across a table (with an item inside a cell) and a change
  of columns, which the files keep outside their lists. }
procedure TListExportTests.ListsAroundATableAndColumns;
var
  P: TParagraph;
begin
  Add('one', lsNumber);
  Add('two', lsNumber);
  Add('in a cell', lsNumber);
  P := Doc.Paragraphs[2];
  Doc.InsertCode(Doc.SlotToPosition(2, 0), TTableCellElement.Create(False, []));
  Doc.InsertCode(Doc.SlotToPosition(2, 0), TTableRowElement.Create);
  Doc.InsertCode(Doc.SlotToPosition(2, 0), TTableDefElement.Create(MakeTableDef([200, 200], [])));
  Add('cell a', lsNumber, 2);
  Doc.InsertCode(Doc.SlotToPosition(3, 0), TTableCellElement.Create(False, []));
  Add('after the table', lsNumber);
  Doc.InsertCode(Doc.SlotToPosition(4, 0), TTableOffElement.Create);
  Add('in columns', lsNumber);
  Doc.InsertCode(Doc.SlotToPosition(5, 0), TColumnsElement.Create(MakeColumnDef(2, 18, False)));
  Add('columns b', lsNumber, 2);
  Add('one column again', lsNumber);
  Doc.InsertCode(Doc.SlotToPosition(7, 0), TColumnsElement.Create(NoColumns));
  AssertTrue('in a table', P.Count > 2);
  CheckBoth('around a table and columns');
end;

procedure TListExportTests.OdtItemHoldingOnlyAListStartsItsLevel;
var
  Parts: TPackageParts;
  S: TStringStream;
  B: TDocument;
begin
  { Built by exporting, then the content replaced: LibreOffice shows 1.1,
    1.2 and then 2 for this. }
  Add('x', lsNumber, 1, nsLegal);
  Parts := TPackageParts.Create;
  B := TDocument.Create;
  try
    BuildOdtParts(Doc, Parts);
    S := TStringStream.Create(StringReplace(StringReplace(
      PartString(Parts, 'content.xml'),
      '<text:list-item><text:p', '<text:list-item><text:list><text:list-item><text:p>1.1</text:p>' +
      '</text:list-item><text:list-item><text:p>1.2</text:p></text:list-item></text:list>' +
      '</text:list-item><text:list-item><text:p', []), '>x<', '>2<', []));
    try
      Parts.SetPart('content.xml', S);
    finally
      S.Free;
    end;
    LoadDocumentFromOdtParts(B, Parts);
    AssertEquals('[1.1 @36.0 72.0 1.1] [1.2 @36.0 72.0 1.2] [2 @0.0 36.0 2] ', Look(B));
  finally
    B.Free;
    Parts.Free;
  end;
end;

initialization
  RegisterTest(TListExportTests);

end.
