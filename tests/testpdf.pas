unit TestPdf;

{ Tests for PDF export.  They check the file structure and page count; the
  look of the output is checked by rendering it (see docs/DESIGN-NOTES.md). }

{$I defines.inc}

interface

uses
  SysUtils, Classes, zstream, fpcunit, testregistry, DocumentTokens, DocumentModel,
  Layout, PdfExport, WpImage, PostNet, TestHelpers;

type
  TPdfExportTests = class(TTestCase)
  private
    function ReadAll(const AFileName: string): string;
    function CountOf(const AHaystack, ANeedle: string): Integer;
    function InflatedStreams(const AData: string): string;
  published
    procedure EmptyDocumentGivesOnePage;
    procedure PagesFollowTheLayoutAndPaperSizes;
    procedure HebrewAndFormattingAreEmbedded;
    procedure MeasurerUsesRealFontMetrics;
    procedure UnknownFamilyFallsBack;
    {$IFDEF DARWIN}
    procedure AppleFontsAreFound;
    {$ENDIF}
    procedure FractionalSizesReachThePdf;
    procedure FractionalSizesAreMeasured;
    procedure UnderlineIsDrawn;
    procedure IdenticalPicturesAreEmbeddedOnce;
    procedure ALayoutInOtherUnitsGivesTheSamePdf;
    procedure ALayoutWithoutPagesIsRefused;
  end;

implementation

type
  { The PDF measurer in units of half a point, as a 144 dpi screen would
    measure. }
  THalfPointMeasurer = class(TTextMeasurer)
  private
    FInner: TPdfMeasurer;
  public
    constructor Create(AInner: TPdfMeasurer);
    function TextWidth(const AFont: TFontSpec; const AText: UnicodeString): Double; override;
    procedure FontMetrics(const AFont: TFontSpec; out AAscent, ADescent: Double); override;
  end;

constructor THalfPointMeasurer.Create(AInner: TPdfMeasurer);
begin
  inherited Create;
  FInner := AInner;
end;

function THalfPointMeasurer.TextWidth(const AFont: TFontSpec;
  const AText: UnicodeString): Double;
begin
  Result := 2 * FInner.TextWidth(AFont, AText);
end;

procedure THalfPointMeasurer.FontMetrics(const AFont: TFontSpec; out AAscent,
  ADescent: Double);
begin
  FInner.FontMetrics(AFont, AAscent, ADescent);
  AAscent := 2 * AAscent;
  ADescent := 2 * ADescent;
end;

function TPdfExportTests.ReadAll(const AFileName: string): string;
var
  S: TFileStream;
begin
  S := TFileStream.Create(AFileName, fmOpenRead);
  try
    Result := '';
    SetLength(Result, S.Size);
    if S.Size > 0 then
      S.ReadBuffer(Result[1], S.Size);
  finally
    S.Free;
  end;
end;

function TPdfExportTests.CountOf(const AHaystack, ANeedle: string): Integer;
var
  P: Integer;
begin
  Result := 0;
  P := Pos(ANeedle, AHaystack);
  while P > 0 do
  begin
    Inc(Result);
    P := Pos(ANeedle, AHaystack, P + Length(ANeedle));
  end;
end;

{ The content of every Flate-compressed stream of the file, concatenated. }
function TPdfExportTests.InflatedStreams(const AData: string): string;
var
  P, Q: Integer;
  Raw: string;
  Src: TStringStream;
  Dec: TDecompressionStream;
  Chunk: string;
  N: Integer;
begin
  Result := '';
  P := Pos('stream', AData);
  while P > 0 do
  begin
    P := P + Length('stream');
    while (P <= Length(AData)) and (AData[P] in [#13, #10]) do
      Inc(P);
    Q := Pos('endstream', AData, P);
    if Q = 0 then
      Break;
    Raw := Copy(AData, P, Q - P);
    try
      Src := TStringStream.Create(Raw);
      try
        Dec := TDecompressionStream.Create(Src);
        try
          Chunk := '';
          SetLength(Chunk, 65536);
          repeat
            N := Dec.Read(Chunk[1], Length(Chunk));
            if N > 0 then
              Result := Result + Copy(Chunk, 1, N);
          until N <= 0;
        finally
          Dec.Free;
        end;
      finally
        Src.Free;
      end;
    except
      { not a compressed stream (a font program, say): skip it }
    end;
    P := Pos('stream', AData, Q + Length('endstream'));
  end;
end;

procedure TPdfExportTests.FractionalSizesReachThePdf;
var
  D: TDocument;
  P: TParagraph;
  Path, Content: string;
begin
  D := TDocument.Create;
  try
    P := D.Paragraphs[0];
    D.AppendElement(P, TFontSizeElement.Create(AbsoluteSize(10.5)));
    D.AppendText(P, 'half ');
    D.AppendElement(P, TFontSizeElement.Create(AbsoluteSize(10.25)));
    D.AppendText(P, 'quarter ');
    D.AppendElement(P, TFontSizeElement.Create(AbsoluteSize(11.1)));
    D.AppendText(P, 'tenth ');
    D.AppendElement(P, TFontSizeElement.Create(AbsoluteSize(14)));
    D.AppendText(P, 'whole');
    Path := TempFilePath('frac.pdf');
    ExportPdf(D, Path);
    Content := InflatedStreams(ReadAll(Path));
    AssertTrue('10.5', Pos(' 10.5 Tf', Content) > 0);
    AssertTrue('10.25', Pos(' 10.25 Tf', Content) > 0);
    AssertTrue('11.1', Pos(' 11.1 Tf', Content) > 0);
    AssertTrue('14, no decimals', Pos(' 14 Tf', Content) > 0);
    AssertTrue('no 11 rounding', Pos(' 11 Tf', Content) = 0);
    DeleteFile(Path);
  finally
    D.Free;
  end;
end;

procedure TPdfExportTests.FractionalSizesAreMeasured;
var
  Prov: TPdfFontProvider;
  M: TPdfMeasurer;
  F: TFontSpec;
  W10, W105, W11: Double;
begin
  Prov := TPdfFontProvider.Create;
  M := TPdfMeasurer.Create(Prov);
  try
    F.Family := 'Times New Roman';
    F.Bold := False;
    F.Italic := False;
    F.Underline := False;
    F.Size := 10;
    W10 := M.TextWidth(F, 'Hello world, hello world');
    F.Size := 10.5;
    W105 := M.TextWidth(F, 'Hello world, hello world');
    F.Size := 11;
    W11 := M.TextWidth(F, 'Hello world, hello world');
    AssertTrue('between the whole sizes', (W10 < W105) and (W105 < W11));
    AssertTrue('in proportion', Abs(W105 / W10 - 1.05) < 0.01);
  finally
    M.Free;
    Prov.Free;
  end;
end;

procedure TPdfExportTests.UnderlineIsDrawn;
var
  D: TDocument;
  P: TParagraph;
  Path, Content: string;
begin
  D := TDocument.Create;
  try
    P := D.Paragraphs[0];
    D.AppendText(P, 'plain text ');
    Path := TempFilePath('plain.pdf');
    ExportPdf(D, Path);
    Content := InflatedStreams(ReadAll(Path));
    AssertEquals('no line without underline', 0,
      CountOf(Content, ' l S') + CountOf(Content, ' l' + #13#10 + 'S'));
    D.AppendElement(P, TToggleElement.Create(tgUnderline, True));
    D.AppendText(P, 'underlined');
    ExportPdf(D, Path);
    Content := InflatedStreams(ReadAll(Path));
    { The underline is a stroked line segment: "x y l" then "S". }
    AssertTrue('a line is drawn',
      CountOf(Content, ' l S') + CountOf(Content, ' l' + #13#10 + 'S') >= 1);
    DeleteFile(Path);
  finally
    D.Free;
  end;
end;

{ The same picture inserted twice from its file is one image in the PDF. }
procedure TPdfExportTests.IdenticalPicturesAreEmbeddedOnce;
var
  D: TDocument;
  P: TParagraph;
  Path: string;
  W, H: Integer;
begin
  D := TDocument.Create;
  try
    P := D.Paragraphs[0];
    D.AppendElement(P, TImageElement.Create(CreateImage(RenderPostNet('12345', W, H)), 72, 'a'));
    D.AppendText(P, UnicodeString(WideChar(ObjectCharacter)));
    D.AppendElement(P, TImageElement.Create(CreateImage(RenderPostNet('12345', W, H)), 72, 'b'));
    D.AppendText(P, UnicodeString(WideChar(ObjectCharacter)));
    D.AppendElement(P, TImageElement.Create(CreateImage(RenderPostNet('99999', W, H)), 72, 'c'));
    D.AppendText(P, UnicodeString(WideChar(ObjectCharacter)));
    Path := TempFilePath('pictures.pdf');
    ExportPdf(D, Path);
    AssertEquals('image objects', 2, CountOf(ReadAll(Path), '/Subtype /Image'));
    DeleteFile(Path);
  finally
    D.Free;
  end;
end;

procedure TPdfExportTests.EmptyDocumentGivesOnePage;
var
  D: TDocument;
  Path, Data: string;
begin
  D := TDocument.Create;
  try
    Path := TempFilePath('empty.pdf');
    AssertEquals('pages', 1, ExportPdf(D, Path));
    Data := ReadAll(Path);
    AssertEquals('header', '%PDF', Copy(Data, 1, 4));
    AssertTrue('trailer', Pos('%%EOF', Data) > 0);
    DeleteFile(Path);
  finally
    D.Free;
  end;
end;

procedure TPdfExportTests.PagesFollowTheLayoutAndPaperSizes;
var
  D: TDocument;
  P: TParagraph;
  I: Integer;
  Path, Data: string;
  Land: TPageSetup;
begin
  D := TDocument.Create;
  try
    P := D.Paragraphs[0];
    for I := 1 to 120 do
    begin
      D.AppendText(P, UnicodeString('Line number ') + UnicodeString(IntToStr(I)) + '.');
      if I < 120 then
        P := D.AppendParagraph;
    end;
    P := D.AppendParagraph;
    Land := LetterPage;
    Land.Width := LetterPage.Height;
    Land.Height := LetterPage.Width;
    D.AppendElement(P, TPageSetupElement.Create(Land));
    D.AppendText(P, 'Landscape page');
    Path := TempFilePath('pages.pdf');
    AssertTrue('several pages', ExportPdf(D, Path) >= 3);
    Data := ReadAll(Path);
    AssertTrue('portrait boxes', Pos('/MediaBox [0 0 612 792]', Data) > 0);
    AssertTrue('landscape box', Pos('/MediaBox [0 0 792 612]', Data) > 0);
    DeleteFile(Path);
  finally
    D.Free;
  end;
end;

procedure TPdfExportTests.HebrewAndFormattingAreEmbedded;
var
  D: TDocument;
  P: TParagraph;
  Path, Data: string;
begin
  D := TDocument.Create;
  try
    P := D.Paragraphs[0];
    D.AppendElement(P, TToggleElement.Create(tgBold, True));
    D.AppendText(P, 'Bold ');
    D.AppendElement(P, TToggleElement.Create(tgBold, False));
    D.AppendElement(P, TToggleElement.Create(tgUnderline, True));
    D.AppendText(P, 'underlined ');
    D.AppendElement(P, TToggleElement.Create(tgUnderline, False));
    D.AppendText(P, HebrewHello);
    Path := TempFilePath('heb.pdf');
    ExportPdf(D, Path);
    Data := ReadAll(Path);
    AssertTrue('fonts embedded', Pos('/FontFile2', Data) > 0);
    AssertTrue('two font faces', CountOf(Data, '/Type /FontDescriptor') >= 2);
    DeleteFile(Path);
  finally
    D.Free;
  end;
end;

procedure TPdfExportTests.MeasurerUsesRealFontMetrics;
var
  Prov: TPdfFontProvider;
  M: TPdfMeasurer;
  F: TFontSpec;
  W12, W24, WBold: Double;
begin
  Prov := TPdfFontProvider.Create;
  M := TPdfMeasurer.Create(Prov);
  try
    F.Family := 'Times New Roman';
    F.Size := 12;
    F.Bold := False;
    F.Italic := False;
    F.Underline := False;
    W12 := M.TextWidth(F, 'Hello world');
    F.Size := 24;
    W24 := M.TextWidth(F, 'Hello world');
    F.Size := 12;
    F.Bold := True;
    WBold := M.TextWidth(F, 'Hello world');
    AssertTrue('positive', W12 > 20);
    AssertTrue('scales with size', Abs(W24 - 2 * W12) < 0.5);
    AssertTrue('bold is wider', WBold > W12);
    AssertEquals('empty', 0.0, M.TextWidth(F, ''), 0.0001);
  finally
    M.Free;
    Prov.Free;
  end;
end;

{$IFDEF DARWIN}
procedure TPdfExportTests.AppleFontsAreFound;
const
  Names: array[0..3] of string = ('Times New Roman', 'Arial', 'Courier New', 'Georgia');
var
  Prov: TPdfFontProvider;
  F: TFontSpec;
  I: Integer;
begin
  Prov := TPdfFontProvider.Create;
  try
    F := Default(TFontSpec);
    F.Size := 12;
    for I := 0 to High(Names) do
    begin
      F.Family := UTF8Decode(Names[I]);
      AssertEquals('regular', Names[I], Prov.Item(F).FamilyName);
      F.Bold := True;
      AssertTrue(Names[I] + ' bold', Prov.Item(F).IsBold);
      F.Bold := False;
    end;
    { A collection (.ttc), which cannot be embedded. }
    F.Family := 'Times';
    AssertEquals('Times New Roman', Prov.Item(F).FamilyName);
  finally
    Prov.Free;
  end;
end;
{$ENDIF}

procedure TPdfExportTests.UnknownFamilyFallsBack;
var
  Prov: TPdfFontProvider;
  F: TFontSpec;
begin
  Prov := TPdfFontProvider.Create;
  try
    F.Family := 'No Such Font Anywhere';
    F.Size := 12;
    F.Bold := False;
    F.Italic := True;
    F.Underline := False;
    AssertTrue('a file is found', FileExists(Prov.FileFor(F)));
  finally
    Prov.Free;
  end;
end;

{ The editor window's layout is in screen pixels; written with
  ExportLayoutPdf it must give the very PDF a fresh layout in points gives. }
procedure TPdfExportTests.ALayoutInOtherUnitsGivesTheSamePdf;
var
  D: TDocument;
  P: TParagraph;
  I: Integer;
  Prov: TPdfFontProvider;
  Inner: TPdfMeasurer;
  M: THalfPointMeasurer;
  Lay: TDocumentLayout;
  PathA, PathB, DataB: string;
  NA, NB: Integer;
begin
  D := TDocument.Create;
  Prov := TPdfFontProvider.Create;
  Inner := TPdfMeasurer.Create(Prov);
  M := THalfPointMeasurer.Create(Inner);
  Lay := nil;
  try
    P := D.Paragraphs[0];
    D.AppendElement(P, TToggleElement.Create(tgBold, True));
    D.AppendText(P, 'Heading ');
    D.AppendElement(P, TToggleElement.Create(tgBold, False));
    D.AppendElement(P, TToggleElement.Create(tgUnderline, True));
    D.AppendText(P, 'underlined');
    D.AppendElement(P, TToggleElement.Create(tgUnderline, False));
    for I := 1 to 200 do
    begin
      P := D.AppendParagraph;
      D.AppendText(P, UnicodeString('Line number ') + UnicodeString(IntToStr(I)) +
        ' with enough words in it to wrap onto a second line of the page, ' +
        HebrewHello + '.');
    end;
    PathA := TempFilePath('fresh.pdf');
    PathB := TempFilePath('reused.pdf');
    NA := ExportPdf(D, PathA);
    Lay := TDocumentLayout.Create(D, M, 0, 0);
    Lay.UsePageSetup := True;
    Lay.UnitsPerPoint := 2;
    Lay.Build;
    NB := ExportLayoutPdf(D, Lay, PathB);
    AssertTrue('several pages: ' + IntToStr(NA), NA >= 3);
    AssertEquals('same pages', NA, NB);
    DataB := ReadAll(PathB);
    AssertTrue('page size in points', Pos('/MediaBox [0 0 612 792]', DataB) > 0);
    AssertEquals('same drawing', InflatedStreams(ReadAll(PathA)), InflatedStreams(DataB));
    DeleteFile(PathA);
    DeleteFile(PathB);
  finally
    Lay.Free;
    M.Free;
    Inner.Free;
    Prov.Free;
    D.Free;
  end;
end;

procedure TPdfExportTests.ALayoutWithoutPagesIsRefused;
var
  D: TDocument;
  Prov: TPdfFontProvider;
  M: TPdfMeasurer;
  Lay: TDocumentLayout;
  Raised: Boolean;
begin
  D := TDocument.Create;
  Prov := TPdfFontProvider.Create;
  M := TPdfMeasurer.Create(Prov);
  Lay := TDocumentLayout.Create(D, M, 400, 0);
  try
    D.AppendText(D.Paragraphs[0], 'Wrapped to a window');
    Lay.Build;
    Raised := False;
    try
      ExportLayoutPdf(D, Lay, TempFilePath('nopages.pdf'));
    except
      on EPdfExport do
        Raised := True;
    end;
    AssertTrue('refused', Raised);
  finally
    Lay.Free;
    M.Free;
    Prov.Free;
    D.Free;
  end;
end;

initialization
  RegisterTest(TPdfExportTests);

end.
