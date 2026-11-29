unit TestText;

{ Tests for plain text import and export, and for the print command line. }

{$I defines.inc}

interface

uses
  SysUtils, Classes, fpcunit, testregistry, DocumentTokens, DocumentModel,
  TextFormat, Printing, TestHelpers;

type
  TTextTests = class(TTestCase)
  private
    Doc: TDocument;
    function Bytes(const A: array of Byte): TBytes;
    function Utf8Bytes(const S: UnicodeString): TBytes;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure LinesBecomeParagraphs;
    procedure LineEndingsOfAllKinds;
    procedure Utf8WithAndWithoutBom;
    procedure Utf16BothByteOrders;
    procedure OldFilesAreWindows1252;
    procedure ControlCharactersAndObjectsAreCleaned;
    procedure ExportWritesOneLinePerParagraph;
    procedure ExportThenImportIsStable;
    procedure FileRoundTrip;
    procedure ImportReplacesEverything;
  end;

  TPrintTests = class(TTestCase)
  published
    procedure LpCommandLine;
    procedure LpExtraOptions;
    procedure GtkSettingsMapping;
    procedure GsPageExtract;
    procedure PrintToPdfFileCopies;
    procedure PrintToUnknownFormatIsAnError;
    procedure NothingToPrintIsAnError;
  end;

implementation

procedure TTextTests.SetUp;
begin
  Doc := TDocument.Create;
end;

procedure TTextTests.TearDown;
begin
  Doc.Free;
end;

function TTextTests.Bytes(const A: array of Byte): TBytes;
begin
  Result := nil;
  SetLength(Result, Length(A));
  if Length(A) > 0 then
    Move(A[0], Result[0], Length(A));
end;

function TTextTests.Utf8Bytes(const S: UnicodeString): TBytes;
var
  R: RawByteString;
begin
  R := UTF8Encode(S);
  Result := nil;
  SetLength(Result, Length(R));
  if Length(R) > 0 then
    Move(R[1], Result[0], Length(R));
end;

procedure TTextTests.LinesBecomeParagraphs;
begin
  LoadDocumentFromTextString(Doc, 'one' + #10 + 'two' + #10 + #10 + 'four');
  AssertEquals(4, Doc.ParagraphCount);
  AssertU('1', 'one', Doc.Paragraphs[0].PlainText);
  AssertU('3 is empty', '', Doc.Paragraphs[2].PlainText);
  AssertU('4', 'four', Doc.Paragraphs[3].PlainText);
  { A final line end does not make an extra empty paragraph. }
  LoadDocumentFromTextString(Doc, 'a' + #10 + 'b' + #10);
  AssertEquals(2, Doc.ParagraphCount);
  LoadDocumentFromTextString(Doc, '');
  AssertEquals(1, Doc.ParagraphCount);
end;

procedure TTextTests.LineEndingsOfAllKinds;
begin
  LoadDocumentFromTextString(Doc, 'a' + #13#10 + 'b' + #13 + 'c' + #10 + 'd');
  AssertEquals(4, Doc.ParagraphCount);
  AssertU('c', 'c', Doc.Paragraphs[2].PlainText);
end;

procedure TTextTests.Utf8WithAndWithoutBom;
var
  Enc: TTextEncoding;
  S: UnicodeString;
  B: TBytes;
begin
  S := 'caf' + UnicodeString(WideChar($E9)) + ' ' + UnicodeString(WideChar($4E2D));
  B := Utf8Bytes(S);
  AssertU('plain utf-8', S, DecodeText(B, Enc));
  AssertTrue(Enc = teUtf8);
  B := Bytes([$EF, $BB, $BF, Ord('h'), Ord('i')]);
  AssertU('with BOM', 'hi', DecodeText(B, Enc));
  AssertTrue(Enc = teUtf8Bom);
end;

procedure TTextTests.Utf16BothByteOrders;
var
  Enc: TTextEncoding;
begin
  AssertU('LE', 'A' + UnicodeString(WideChar($E9)),
    DecodeText(Bytes([$FF, $FE, $41, 0, $E9, 0]), Enc));
  AssertTrue(Enc = teUtf16Le);
  AssertU('BE', 'A' + UnicodeString(WideChar($E9)),
    DecodeText(Bytes([$FE, $FF, 0, $41, 0, $E9]), Enc));
  AssertTrue(Enc = teUtf16Be);
end;

procedure TTextTests.OldFilesAreWindows1252;
var
  Enc: TTextEncoding;
begin
  { e acute (0xE9) before a space, euro sign (0x80), curly quote (0x93): not valid UTF-8 }
  AssertU('text', 'caf' + UnicodeString(WideChar($E9)) + ' ' + UnicodeString(WideChar($20AC)) +
    ' ' + UnicodeString(WideChar($201C)),
    DecodeText(Bytes([Ord('c'), Ord('a'), Ord('f'), $E9, $20, $80, $20, $93]), Enc));
  AssertTrue(Enc = teWindows1252);
end;

procedure TTextTests.ControlCharactersAndObjectsAreCleaned;
begin
  LoadDocumentFromTextString(Doc, 'a' + #9 + 'b' + #7 + 'c' + UnicodeString(WideChar($FFFC)) +
    UnicodeString(WideChar($D800)) + UnicodeString(WideChar($FEFF)) + 'd');
  AssertU('cleaned', 'a' + #9 + 'bc' + UnicodeString(WideChar($FFFD)) + UnicodeString(WideChar($FFFD)) + 'd',
    Doc.Paragraphs[0].PlainText);
end;

procedure TTextTests.ExportWritesOneLinePerParagraph;
var
  P: TParagraph;
begin
  P := Doc.Paragraphs[0];
  Doc.AppendElement(P, TToggleElement.Create(tgBold, True));
  Doc.AppendText(P, 'bold');
  Doc.AppendElement(P, TToggleElement.Create(tgBold, False));
  Doc.AppendElement(P, TPageBreakElement.Create);
  P := Doc.AppendParagraph;
  Doc.AppendText(P, 'next ' + UnicodeString(WideChar($FFFC)) + 'line');
  AssertU('text', 'bold' + #10 + 'next line' + #10, DocumentToText(Doc, #10));
  AssertU('crlf', 'bold' + #13#10 + 'next line' + #13#10, DocumentToText(Doc, #13#10));
end;

procedure TTextTests.ExportThenImportIsStable;
var
  Back: TDocument;
  S: UnicodeString;
begin
  S := 'First line' + #10 + #10 + 'caf' + UnicodeString(WideChar($E9)) + ' ' + #9 + 'tab' + #10;
  LoadDocumentFromTextString(Doc, S);
  Back := TDocument.Create;
  try
    LoadDocumentFromTextString(Back, DocumentToText(Doc, #10));
    AssertEquals(Doc.ParagraphCount, Back.ParagraphCount);
    AssertU('same text', DocumentToText(Doc, #10), DocumentToText(Back, #10));
  finally
    Back.Free;
  end;
end;

procedure TTextTests.FileRoundTrip;
var
  Path: string;
  Enc: TTextEncoding;
begin
  Path := TempFilePath('roundtrip.txt');
  LoadDocumentFromTextString(Doc, 'alpha' + #10 + UnicodeString(WideChar($3B1)) + 'beta');
  SaveDocumentAsText(Doc, Path);
  Doc.Reset;
  Enc := LoadDocumentFromText(Doc, Path);
  AssertTrue(Enc = teUtf8);
  AssertEquals(2, Doc.ParagraphCount);
  AssertU('greek', UnicodeString(WideChar($3B1)) + 'beta', Doc.Paragraphs[1].PlainText);
end;

procedure TTextTests.ImportReplacesEverything;
begin
  Doc.AppendText(Doc.Paragraphs[0], 'old');
  Doc.AppendParagraph;
  LoadDocumentFromTextString(Doc, 'new');
  AssertEquals(1, Doc.ParagraphCount);
  AssertU('new', 'new', Doc.Paragraphs[0].PlainText);
  AssertFalse(Doc.Sheet.Active);
end;

{ ---- printing ---- }

procedure TPrintTests.LpCommandLine;
var
  J: TPrintJob;
begin
  J := BuildLpCommand('/usr/bin/lp', '/tmp/a b.pdf', '', 1);
  AssertEquals('/usr/bin/lp', J.Command);
  AssertEquals(4, Length(J.Args));
  AssertEquals('-o', J.Args[0]);
  AssertEquals('print-scaling=none', J.Args[1]);
  AssertEquals('/tmp/a b.pdf', J.Args[3]);
  J := BuildLpCommand('lp', 'x.pdf', 'Labels', 3);
  AssertEquals(8, Length(J.Args));
  AssertEquals('-d', J.Args[0]);
  AssertEquals('Labels', J.Args[1]);
  AssertEquals('-n', J.Args[2]);
  AssertEquals('3', J.Args[3]);
end;

procedure TPrintTests.LpExtraOptions;
var
  J: TPrintJob;
  O: TStringList;
begin
  O := TStringList.Create;
  try
    O.Add('sides=two-sided-long-edge');
    O.Add('bogus');
    J := BuildLpCommandEx('lp', 'x.pdf', '', 1, O);
    AssertEquals(6, Length(J.Args));
    AssertEquals('-o', J.Args[2]);
    AssertEquals('sides=two-sided-long-edge', J.Args[3]);
    AssertEquals('--', J.Args[4]);
  finally
    O.Free;
  end;
end;

procedure TPrintTests.GtkSettingsMapping;
var
  S, O: TStringList;
  Copies: Integer;
  Ranges: string;
begin
  S := TStringList.Create;
  O := TStringList.Create;
  try
    S.Add('printer=Office');
    S.Add('n-copies=3');
    S.Add('collate=true');
    S.Add('reverse=false');
    S.Add('number-up=1');
    S.Add('duplex=vertical');
    S.Add('cups-Duplex=DuplexNoTumble');
    S.Add('cups-PageSize=Letter');
    S.Add('cups-Resolution=600dpi');
    S.Add('print-pages=ranges');
    S.Add('page-ranges=1-3,5');
    GtkSettingsToLpOptions(S, O, Copies, Ranges);
    AssertEquals(3, Copies);
    AssertEquals('1-3,5', Ranges);
    AssertEquals('true', O.Values['collate']);
    AssertEquals('', O.Values['outputorder']);
    AssertEquals('', O.Values['number-up']);
    { cups-Duplex wins over the generic duplex setting }
    AssertEquals('', O.Values['sides']);
    AssertEquals('DuplexNoTumble', O.Values['Duplex']);
    AssertEquals('', O.Values['PageSize']);
    AssertEquals('600dpi', O.Values['Resolution']);
    AssertEquals('1-3,5', O.Values['page-ranges']);
    AssertEquals('', O.Values['printer']);

    S.Clear;
    S.Add('print-pages=all');
    S.Add('page-ranges=1-2');
    S.Add('duplex=horizontal');
    GtkSettingsToLpOptions(S, O, Copies, Ranges);
    AssertEquals(1, Copies);
    AssertEquals('', Ranges);
    AssertEquals('', O.Values['page-ranges']);
    AssertEquals('two-sided-short-edge', O.Values['sides']);
  finally
    O.Free;
    S.Free;
  end;
end;

procedure TPrintTests.GsPageExtract;
var
  J: TPrintJob;
begin
  J := BuildGsExtract('/usr/bin/gs', 'in.pdf', 'out.ps', 'ps', '2-3');
  AssertEquals('/usr/bin/gs', J.Command);
  AssertEquals('-sDEVICE=ps2write', J.Args[3]);
  AssertEquals('-sPageList=2-3', J.Args[4]);
  AssertEquals('-sOutputFile=out.ps', J.Args[5]);
  AssertEquals('in.pdf', J.Args[6]);
  J := BuildGsExtract('gs', 'in.pdf', 'out.pdf', 'pdf', '1');
  AssertEquals('-sDEVICE=pdfwrite', J.Args[3]);
end;

procedure TPrintTests.PrintToPdfFileCopies;
var
  Src, Dst: string;
  L: TStringList;
begin
  Src := GetTempFileName('', 'owpsrc');
  Dst := GetTempFileName('', 'owpdst');
  L := TStringList.Create;
  try
    L.Text := '%PDF-1.4 test';
    L.SaveToFile(Src);
    SavePdfAs(Src, Dst, 'pdf', '');
    L.Clear;
    L.LoadFromFile(Dst);
    AssertEquals('%PDF-1.4 test', Trim(L.Text));
  finally
    L.Free;
    DeleteFile(Src);
    DeleteFile(Dst);
  end;
end;

procedure TPrintTests.PrintToUnknownFormatIsAnError;
var
  Src: string;
  Raised: Boolean;
  L: TStringList;
begin
  Src := GetTempFileName('', 'owpsrc');
  L := TStringList.Create;
  try
    L.Text := '%PDF-1.4';
    L.SaveToFile(Src);
    Raised := False;
    try
      SavePdfAs(Src, Src + '.svg', 'svg', '');
    except
      on EPrintError do
        Raised := True;
    end;
    AssertTrue(Raised);
  finally
    L.Free;
    DeleteFile(Src);
  end;
end;

procedure TPrintTests.NothingToPrintIsAnError;
var
  Raised: Boolean;
begin
  Raised := False;
  try
    PrintPdfFile('/nonexistent/none.pdf', '', 1);
  except
    on EPrintError do
      Raised := True;
  end;
  AssertTrue(Raised);
end;

initialization
  RegisterTest(TTextTests);
  RegisterTest(TPrintTests);

end.
