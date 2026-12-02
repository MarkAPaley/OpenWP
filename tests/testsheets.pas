unit TestSheets;

{ Tests for label sheets, envelopes and pictures. }

{$I defines.inc}

interface

uses
  SysUtils, Classes, fpcunit, testregistry, FPImage, FPWritePNG, DocumentTokens,
  Formatting, DocumentModel, DocPackage, Layout, Editor, WpImage, SheetForms,
  PdfExport, WpdFormat, OdfFormat, TestLayout, TestHelpers;

type
  TSheetFormTests = class(TTestCase)
  published
    procedure Ol100Geometry;
    procedure Ol25Geometry;
    procedure Ol125Geometry;
    procedure Ol125HalfGeometry;
    procedure EnvelopeAreas;
    procedure BadFormsAreRejected;
    procedure SheetCounts;
  end;

  TPictureTests = class(TTestCase)
  private
    Doc: TDocument;
    M: TFixedMeasurer;
    L: TDocumentLayout;
    function Fake(AW, AH: Integer): IWpImage;
    function RealPng: IWpImage;
    procedure LabelDoc(const AImage: IWpImage; AWidth: Double);
    function FirstPictureFragment(out F: TLayoutFragment): Boolean;
    function ReadAll(const AFileName: string): string;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure SniffReadsPngAndJpegSizes;
    procedure FitsTheTextWidthWithProportionalHeight;
    procedure TallPicturesAreLimitedToTheLabel;
    procedure ExplicitWidthIsRespected;
    procedure LabelWithoutItsPageCodeStillFitsTheLabel;
    procedure PageGraphicTakesNoRoomInTheText;
    procedure PageGraphicFitsInsideTheLabelAndIsCentred;
    procedure PageGraphicPositionsAndWidth;
    procedure PageGraphicOnEachLabel;
    procedure PageGraphicSurvivesSavingAndLoading;
    procedure PageGraphicIsDrawnInThePdf;
    procedure PictureTakesOneColumn;
    procedure InsertGraphicIsOneUndoStep;
    procedure SurvivesSavingAndLoading;
    procedure PdfPutsLabelsOnSheets;
    procedure PdfEnvelopeHasEnvelopePaper;
    procedure ExportersLeaveThePictureOut;
    procedure FillCopiesTheLabelToTheEndOfTheSheet;
    procedure FillMovesTheLabelsAfterIt;
    procedure FillRefusesAnEmptyLabel;
  end;

implementation

{ ---- forms ---- }

procedure TSheetFormTests.Ol100Geometry;
var
  F: TSheetForm;
begin
  F := LabelsOL100;
  AssertTrue('valid', SheetFormValid(F));
  AssertEquals(14, SheetCellCount(F));
  AssertEquals(10.98, F.Cells[0].X, 0.01);
  AssertEquals(63.36, F.Cells[0].Y, 0.01);
  AssertEquals(10.98 + 302.04, F.Cells[1].X, 0.01);
  AssertEquals(63.36 + 95.04, F.Cells[2].Y, 0.01);
  AssertEquals(288.0, F.CellWidth, 0.001);
  AssertEquals(95.04, F.CellHeight, 0.001);
  { The last label ends inside the sheet, with the same margin as the first
    label's left edge on the right. }
  AssertEquals(612.0 - 10.98, F.Cells[13].X + F.CellWidth, 0.05);
  AssertEquals(792.0 - 63.36, F.Cells[13].Y + F.CellHeight, 0.05);
end;

procedure TSheetFormTests.Ol25Geometry;
var
  F: TSheetForm;
begin
  F := LabelsOL25;
  AssertTrue('valid', SheetFormValid(F));
  AssertEquals(80, SheetCellCount(F));
  AssertEquals(126.0, F.CellWidth, 0.001);
  AssertEquals(36.0, F.CellHeight, 0.001);
  AssertEquals(0.32812 * 72, F.Cells[0].X, 0.01);
  AssertEquals(36.0, F.Cells[0].Y, 0.01);
  AssertEquals(F.Cells[0].X + 2.03125 * 72, F.Cells[1].X, 0.01);
  AssertEquals('second row', 72.0, F.Cells[4].Y, 0.01);
  { Four across and twenty down fill the sheet to the same margins. }
  AssertEquals(612.0 - 0.32812 * 72, F.Cells[79].X + F.CellWidth, 0.05);
  AssertEquals(792.0 - 36.0, F.Cells[79].Y + F.CellHeight, 0.05);
  AssertTrue('room for text', SheetPageSetup(F).Height - 2 * SheetPageSetup(F).MarginTop > 25);
end;

procedure TSheetFormTests.Ol125Geometry;
var
  F: TSheetForm;
begin
  F := LabelsOL125;
  AssertTrue('valid', SheetFormValid(F));
  AssertEquals(10, SheetCellCount(F));
  AssertEquals(288.0, F.CellWidth, 0.001);
  AssertEquals(144.0, F.CellHeight, 0.001);
  AssertEquals(12.96, F.Cells[0].X, 0.01);
  AssertEquals(36.0, F.Cells[0].Y, 0.01);
  AssertEquals(12.96 + 298.08, F.Cells[1].X, 0.01);
  AssertEquals(612.0 - 12.96, F.Cells[9].X + F.CellWidth, 0.05);
  AssertEquals(792.0 - 36.0, F.Cells[9].Y + F.CellHeight, 0.05);
end;

procedure TSheetFormTests.Ol125HalfGeometry;
var
  F: TSheetForm;
begin
  F := LabelsOL125Half;
  AssertTrue('valid', SheetFormValid(F));
  AssertEquals(5, SheetCellCount(F));
  AssertEquals('half the width of a letter sheet', 306.0, F.SheetWidth, 0.001);
  AssertEquals(792.0, F.SheetHeight, 0.001);
  AssertEquals('centred', F.SheetWidth - F.CellWidth - F.Cells[0].X, F.Cells[0].X, 0.001);
  AssertEquals('one column', F.Cells[0].X, F.Cells[4].X, 0.001);
  AssertEquals(36.0 + 4 * 144.0, F.Cells[4].Y, 0.01);
  { Either half of a cut sheet is within the 0.1" kept free in a label. }
  AssertTrue('left half', Abs(F.Cells[0].X - 0.18 * 72) < F.InnerMargin);
  AssertTrue('right half', Abs(F.Cells[0].X - 0.07 * 72) < F.InnerMargin);
end;

procedure TSheetFormTests.EnvelopeAreas;
var
  F: TSheetForm;
  S: TPageSetup;
begin
  F := Envelope10;
  AssertTrue('valid', SheetFormValid(F));
  AssertEquals(2, SheetCellCount(F));
  AssertEquals(684.0, F.SheetWidth, 0.001);
  AssertEquals(297.0, F.SheetHeight, 0.001);
  AssertU('return', 'Return address', F.Cells[0].Name);
  AssertU('mailing', 'Mailing address', F.Cells[1].Name);
  AssertTrue('mailing is right of and below the return address',
    (F.Cells[1].X >= F.Cells[0].X + F.CellWidth) and (F.Cells[1].Y > F.Cells[0].Y));
  S := SheetPageSetup(F);
  AssertEquals(F.CellWidth, S.Width, 0.001);
  AssertEquals(F.InnerMargin, S.MarginLeft, 0.001);
end;

procedure TSheetFormTests.BadFormsAreRejected;
var
  F: TSheetForm;
begin
  F := LabelsOL100;
  F.Cells[13].X := 400;
  AssertFalse('cell off the sheet', SheetFormValid(F));
  F := LabelsOL100;
  F.InnerMargin := 60;
  AssertFalse('margin larger than the label', SheetFormValid(F));
  F := LabelsOL100;
  F.Cells := nil;
  AssertFalse('no cells', SheetFormValid(F));
  AssertTrue('inactive forms are always valid', SheetFormValid(NoSheet));
end;

procedure TSheetFormTests.SheetCounts;
begin
  AssertEquals(1, SheetsForPages(LabelsOL100, 0));
  AssertEquals(1, SheetsForPages(LabelsOL100, 14));
  AssertEquals(2, SheetsForPages(LabelsOL100, 15));
  AssertEquals(1, SheetsForPages(Envelope10, 2));
end;

{ ---- pictures ---- }

procedure TPictureTests.SetUp;
begin
  Doc := TDocument.Create;
  M := TFixedMeasurer.Create;
  L := nil;
end;

procedure TPictureTests.TearDown;
begin
  L.Free;
  M.Free;
  Doc.Free;
end;

function TPictureTests.Fake(AW, AH: Integer): IWpImage;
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
  B[16] := (AW shr 24) and $FF; B[17] := (AW shr 16) and $FF; B[18] := (AW shr 8) and $FF; B[19] := AW and $FF;
  B[20] := (AH shr 24) and $FF; B[21] := (AH shr 16) and $FF; B[22] := (AH shr 8) and $FF; B[23] := AH and $FF;
  Result := CreateImage(B);
end;

function TPictureTests.RealPng: IWpImage;
var
  Img: TFPMemoryImage;
  W: TFPWriterPNG;
  M2: TMemoryStream;
  B: TBytes;
  X, Y: Integer;
begin
  Img := TFPMemoryImage.Create(20, 10);
  W := TFPWriterPNG.Create;
  M2 := TMemoryStream.Create;
  try
    for Y := 0 to 9 do
      for X := 0 to 19 do
        Img.Colors[X, Y] := FPColor(X * 3000, Y * 6000, 40000, 65535);
    Img.SaveToStream(M2, W);
    B := nil;
    SetLength(B, M2.Size);
    M2.Position := 0;
    M2.ReadBuffer(B[0], M2.Size);
    Result := CreateImage(B);
  finally
    M2.Free;
    W.Free;
    Img.Free;
  end;
end;

{ A document set up as OL100 labels with one picture in the first label. }
procedure TPictureTests.LabelDoc(const AImage: IWpImage; AWidth: Double);
var
  Defs: TDocumentDefaults;
  P: TParagraph;
begin
  Doc.Sheet := LabelsOL100;
  Defs := Doc.Defaults;
  Defs.PageSetup := SheetPageSetup(Doc.Sheet);
  Doc.Defaults := Defs;
  P := Doc.Paragraphs[0];
  Doc.AppendElement(P, TImageElement.Create(AImage, AWidth, 'pic'));
  Doc.AppendText(P, UnicodeString(WideChar(ObjectCharacter)));
  L.Free;
  L := TDocumentLayout.Create(Doc, M, 0, 0);
  L.UsePageSetup := True;
  L.Build;
end;

function TPictureTests.FirstPictureFragment(out F: TLayoutFragment): Boolean;
var
  I, J: Integer;
begin
  Result := False;
  for I := 0 to L.ParagraphCount - 1 do
    for J := 0 to High(L.Paragraphs[I].Lines) do
      if Length(L.Paragraphs[I].Lines[J].Fragments) > 0 then
        if L.Paragraphs[I].Lines[J].Fragments[0].Image <> nil then
        begin
          F := L.Paragraphs[I].Lines[J].Fragments[0];
          Exit(True);
        end;
end;

function TPictureTests.ReadAll(const AFileName: string): string;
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

procedure TPictureTests.SniffReadsPngAndJpegSizes;
var
  B: TBytes;
  F: TImageFormat;
  W, H: Integer;
  Img: IWpImage;
  Raised: Boolean;
const
  Jpg: array[0..29] of Byte = ($FF, $D8, $FF, $E0, 0, 16, $4A, $46, $49, $46, 0, 1, 1, 0, 0, 1, 0, 1, 0, 0,
    $FF, $C0, 0, 17, 8, $01, $2C, $02, $58, 3);
begin
  Img := Fake(640, 480);
  AssertTrue(Img.Format = ifPng);
  AssertEquals(640, Img.PixelWidth);
  AssertEquals(480, Img.PixelHeight);
  B := nil;
  SetLength(B, Length(Jpg));
  Move(Jpg[0], B[0], Length(Jpg));
  AssertTrue('jpeg', SniffImage(B, F, W, H));
  AssertTrue(F = ifJpeg);
  AssertEquals(600, W);
  AssertEquals(300, H);
  SetLength(B, 40);
  FillChar(B[0], 40, 7);
  Raised := False;
  try
    CreateImage(B);
  except
    on EImageError do
      Raised := True;
  end;
  AssertTrue('garbage rejected', Raised);
end;

procedure TPictureTests.FitsTheTextWidthWithProportionalHeight;
var
  F: TLayoutFragment;
begin
  LabelDoc(Fake(400, 100), 0);
  AssertTrue('picture laid out', FirstPictureFragment(F));
  { 288 pt label less 2 x 7.2 pt inner margin. }
  AssertEquals(273.6, F.Width, 0.001);
  AssertEquals(68.4, F.ObjHeight, 0.001);
  AssertEquals(0.0, F.X, 0.001);
end;

procedure TPictureTests.TallPicturesAreLimitedToTheLabel;
var
  F: TLayoutFragment;
begin
  LabelDoc(Fake(100, 100), 0);
  AssertTrue(FirstPictureFragment(F));
  { The label is 95.04 pt tall: 80.64 pt of text area. }
  AssertEquals(80.64, F.ObjHeight, 0.001);
  AssertEquals(80.64, F.Width, 0.001);
  AssertEquals(1, L.PageCount);
end;

{ A label document whose own page-setup code is missing (deleted, or never
  saved) must still lay out on the label, not on Letter paper. }
procedure TPictureTests.LabelWithoutItsPageCodeStillFitsTheLabel;
var
  P: TParagraph;
  F: TLayoutFragment;
begin
  Doc.Sheet := LabelsOL100;
  P := Doc.Paragraphs[0];
  Doc.AppendElement(P, TImageElement.Create(Fake(1200, 431), 0, 'pic'));
  Doc.AppendText(P, UnicodeString(WideChar(ObjectCharacter)));
  L.Free;
  L := TDocumentLayout.Create(Doc, M, 0, 0);
  L.UsePageSetup := True;
  L.Build;
  AssertTrue(FirstPictureFragment(F));
  AssertTrue(F.Width <= 273.6 + 0.001);
  AssertEquals(80.64, F.ObjHeight, 0.001);
  AssertEquals(288.0, Doc.Defaults.PageSetup.Width, 0.001);
  Doc.Sheet := NoSheet;
  AssertEquals(612.0, Doc.Defaults.PageSetup.Width, 0.001);
end;

{ A label document with one page-anchored picture of 1200 x 431 pixels. }
procedure TPictureTests.PageGraphicTakesNoRoomInTheText;
var
  P: TParagraph;
  F: TLayoutFragment;
  Objs: TPageObjectArray;
begin
  Doc.Sheet := LabelsOL100;
  P := Doc.Paragraphs[0];
  Doc.AppendElement(P, TImageElement.CreatePlaced(Fake(1200, 431), 0, 'pic',
    PagePlacement(ihCenter, ivMiddle)));
  Doc.AppendText(P, UnicodeString(WideChar(ObjectCharacter)) + 'abc');
  L.Free;
  L := TDocumentLayout.Create(Doc, M, 0, 0);
  L.UsePageSetup := True;
  L.Build;
  { No picture in the line: the object character has no width and no height. }
  AssertFalse(FirstPictureFragment(F));
  AssertEquals(1, L.PageCount);
  Objs := L.PageObjects(0);
  AssertEquals(1, Length(Objs));
  { The line still has the height of its text. }
  AssertTrue(L.Paragraphs[0].Lines[0].Height > 5);
  AssertEquals(0, Length(L.PageObjects(1)));
end;

procedure TPictureTests.PageGraphicFitsInsideTheLabelAndIsCentred;
var
  P: TParagraph;
  Objs: TPageObjectArray;
  G: TPageGeometry;
begin
  Doc.Sheet := LabelsOL100;
  P := Doc.Paragraphs[0];
  Doc.AppendElement(P, TImageElement.CreatePlaced(Fake(1200, 431), 0, 'pic',
    PagePlacement(ihCenter, ivMiddle)));
  Doc.AppendText(P, UnicodeString(WideChar(ObjectCharacter)));
  L.Free;
  L := TDocumentLayout.Create(Doc, M, 0, 0);
  L.UsePageSetup := True;
  L.Build;
  G := L.PageGeometry(0);
  Objs := L.PageObjects(0);
  AssertEquals(1, Length(Objs));
  { Text area 273.6 x 80.64 pt: the picture is limited by the height. }
  AssertEquals(80.64, Objs[0].H, 0.001);
  AssertEquals(80.64 * 1200 / 431, Objs[0].W, 0.001);
  AssertTrue(Objs[0].W <= G.TextWidth + 0.001);
  AssertEquals((G.TextWidth - Objs[0].W) / 2, Objs[0].X, 0.001);
  AssertEquals(0.0, Objs[0].Y, 0.001);
end;

procedure TPictureTests.PageGraphicPositionsAndWidth;
var
  P: TParagraph;
  Objs: TPageObjectArray;
begin
  Doc.Sheet := LabelsOL100;
  P := Doc.Paragraphs[0];
  Doc.AppendElement(P, TImageElement.CreatePlaced(Fake(400, 100), 72, 'pic',
    PagePlacement(ihRight, ivBottom)));
  Doc.AppendText(P, UnicodeString(WideChar(ObjectCharacter)));
  L.Free;
  L := TDocumentLayout.Create(Doc, M, 0, 0);
  L.UsePageSetup := True;
  L.Build;
  Objs := L.PageObjects(0);
  AssertEquals(1, Length(Objs));
  AssertEquals(72.0, Objs[0].W, 0.001);
  AssertEquals(18.0, Objs[0].H, 0.001);
  AssertEquals(273.6 - 72, Objs[0].X, 0.001);
  AssertEquals(80.64 - 18, Objs[0].Y, 0.001);
  { A width larger than the text area is cut down to it. }
  TImageElement(Doc.Paragraphs[0][0]).Width := 900;
  L.Free;
  L := TDocumentLayout.Create(Doc, M, 0, 0);
  L.UsePageSetup := True;
  L.Build;
  Objs := L.PageObjects(0);
  AssertEquals(273.6, Objs[0].W, 0.001);
  AssertEquals(0.0, Objs[0].X, 0.001);
end;

procedure TPictureTests.PageGraphicOnEachLabel;
var
  P: TParagraph;
  I: Integer;
  Img: IWpImage;
begin
  Img := Fake(1200, 431);
  Doc.Sheet := LabelsOL100;
  for I := 0 to 2 do
  begin
    if I = 0 then
      P := Doc.Paragraphs[0]
    else
    begin
      P := Doc.AppendParagraph;
      Doc.AppendElement(P, TPageBreakElement.Create);
    end;
    Doc.AppendElement(P, TImageElement.CreatePlaced(Img, 0, 'pic', PagePlacement(ihCenter, ivMiddle)));
    Doc.AppendText(P, UnicodeString(WideChar(ObjectCharacter)));
  end;
  L.Free;
  L := TDocumentLayout.Create(Doc, M, 0, 0);
  L.UsePageSetup := True;
  L.Build;
  AssertEquals(3, L.PageCount);
  AssertEquals(1, Length(L.PageObjects(0)));
  AssertEquals(1, Length(L.PageObjects(1)));
  AssertEquals(1, Length(L.PageObjects(2)));
end;

procedure TPictureTests.PageGraphicSurvivesSavingAndLoading;
var
  Back: TDocument;
  Parts: TPackageParts;
  P: TParagraph;
  E: TImageElement;
begin
  Doc.Sheet := LabelsOL100;
  P := Doc.Paragraphs[0];
  Doc.AppendElement(P, TImageElement.CreatePlaced(RealPng, 90, 'pic', PagePlacement(ihLeft, ivTop)));
  Doc.AppendText(P, UnicodeString(WideChar(ObjectCharacter)));
  Back := TDocument.Create;
  Parts := TPackageParts.Create;
  try
    BuildPackageParts(Doc, Parts);
    LoadDocumentFromParts(Back, Parts);
    E := TImageElement(Back.Paragraphs[0][0]);
    AssertTrue(E.Placement.Anchor = iaPage);
    AssertTrue(E.Placement.HPos = ihLeft);
    AssertTrue(E.Placement.VPos = ivTop);
    AssertEquals(90.0, E.Width, 0.001);
    AssertTrue('documents equal', DocumentsEqual(Doc, Back));
    { A different position makes the documents different. }
    E.Placement := PagePlacement(ihRight, ivTop);
    AssertFalse('placement compared', DocumentsEqual(Doc, Back));
  finally
    Parts.Free;
    Back.Free;
  end;
end;

procedure TPictureTests.PageGraphicIsDrawnInThePdf;
var
  P: TParagraph;
  Path, Data: string;
begin
  Doc.Sheet := LabelsOL100;
  P := Doc.Paragraphs[0];
  Doc.AppendElement(P, TImageElement.CreatePlaced(RealPng, 0, 'pic', PagePlacement(ihCenter, ivMiddle)));
  Doc.AppendText(P, UnicodeString(WideChar(ObjectCharacter)));
  Path := TempFilePath('pagegraphic.pdf');
  AssertEquals(1, ExportPdf(Doc, Path));
  Data := ReadAll(Path);
  AssertTrue('picture embedded', Pos('/Subtype /Image', Data) > 0);
end;

procedure TPictureTests.ExplicitWidthIsRespected;
var
  F: TLayoutFragment;
begin
  LabelDoc(Fake(400, 100), 72);
  AssertTrue(FirstPictureFragment(F));
  AssertEquals(72.0, F.Width, 0.001);
  AssertEquals(18.0, F.ObjHeight, 0.001);
  Doc.Reset;
  LabelDoc(Fake(400, 100), 900);
  AssertTrue(FirstPictureFragment(F));
  AssertEquals(273.6, F.Width, 0.001);
end;

procedure TPictureTests.PictureTakesOneColumn;
var
  P: TParagraph;
begin
  P := Doc.Paragraphs[0];
  Doc.AppendText(P, 'ab');
  Doc.AppendElement(P, TImageElement.Create(Fake(400, 100), 72, 'pic'));
  Doc.AppendText(P, UnicodeString(WideChar(ObjectCharacter)) + 'cd');
  L := TDocumentLayout.Create(Doc, M, 600, 0);
  L.Build;
  AssertEquals(5, L.Paragraphs[0].Cols);
end;

procedure TPictureTests.InsertGraphicIsOneUndoStep;
var
  E: TEditor;
  P, EI: Integer;
begin
  E := TEditor.Create(Doc);
  try
    E.TypeText('ab');
    E.InsertGraphic(Fake(400, 100), 'pic', 0);
    AssertEquals(3, Doc.Paragraphs[0].Count);
    AssertTrue(Doc.Paragraphs[0][1].Kind = ikImage);
    AssertTrue(E.GraphicBeforeCaret(P, EI));
    AssertEquals(1, EI);
    E.Undo;
    AssertEquals(1, Doc.Paragraphs[0].Count);
    E.Redo;
    AssertEquals(3, Doc.Paragraphs[0].Count);
  finally
    E.Free;
  end;
end;

procedure TPictureTests.SurvivesSavingAndLoading;
var
  Back: TDocument;
  Parts: TPackageParts;
  Img: IWpImage;
  E: TImageElement;
begin
  Img := RealPng;
  LabelDoc(Img, 90);
  Doc.AppendText(Doc.Paragraphs[0], 'after');
  Back := TDocument.Create;
  Parts := TPackageParts.Create;
  try
    BuildPackageParts(Doc, Parts);
    LoadDocumentFromParts(Back, Parts);
    AssertTrue('documents equal', DocumentsEqual(Doc, Back));
    AssertTrue('sheet kept', Back.Sheet.Active);
    AssertEquals(14, SheetCellCount(Back.Sheet));
    E := TImageElement(Back.Paragraphs[0][0]);
    AssertEquals(20, E.Image.PixelWidth);
    AssertEquals(90.0, E.Width, 0.001);
    AssertU('name', 'pic', E.Name);
    AssertTrue('same bytes', SameImage(E.Image, Img));
  finally
    Parts.Free;
    Back.Free;
  end;
end;

procedure TPictureTests.PdfPutsLabelsOnSheets;
var
  P: TParagraph;
  I: Integer;
  Path, Data: string;
begin
  LabelDoc(RealPng, 0);
  for I := 2 to 15 do
  begin
    P := Doc.AppendParagraph;
    Doc.AppendElement(P, TPageBreakElement.Create);
    Doc.AppendText(P, UnicodeString('Label ') + UnicodeString(IntToStr(I)));
  end;
  Path := TempFilePath('labels.pdf');
  AssertEquals('two sheets', 2, ExportPdf(Doc, Path));
  Data := ReadAll(Path);
  AssertTrue('letter sheets', Pos('/MediaBox [0 0 612 792]', Data) > 0);
  AssertTrue('picture embedded', Pos('/Subtype /Image', Data) > 0);
end;

procedure TPictureTests.PdfEnvelopeHasEnvelopePaper;
var
  P: TParagraph;
  Defs: TDocumentDefaults;
  Path, Data: string;
begin
  Doc.Sheet := Envelope10;
  Defs := Doc.Defaults;
  Defs.PageSetup := SheetPageSetup(Envelope10);
  Doc.Defaults := Defs;
  Doc.AppendText(Doc.Paragraphs[0], 'Return');
  P := Doc.AppendParagraph;
  Doc.AppendElement(P, TPageBreakElement.Create);
  Doc.AppendText(P, 'Mailing');
  Path := TempFilePath('env.pdf');
  AssertEquals(1, ExportPdf(Doc, Path));
  Data := ReadAll(Path);
  AssertTrue('envelope box', Pos('/MediaBox [0 0 684 297]', Data) > 0);
end;

procedure TPictureTests.ExportersLeaveThePictureOut;
var
  M2: TMemoryStream;
  Parts: TPackageParts;
  S: TMemoryStream;
  Txt: string;
  Lost: Integer;
begin
  LabelDoc(Fake(400, 100), 0);
  Doc.AppendText(Doc.Paragraphs[0], 'hello');
  M2 := TMemoryStream.Create;
  Parts := TPackageParts.Create;
  try
    Lost := BuildWpdStream(Doc, M2);
    AssertEquals('no "?" for the picture', 0, Lost);
    BuildOdtParts(Doc, Parts);
    S := Parts.OpenPart('content.xml');
    try
      Txt := '';
      SetLength(Txt, S.Size);
      S.ReadBuffer(Txt[1], S.Size);
    finally
      S.Free;
    end;
    AssertTrue('text kept', Pos('hello', Txt) > 0);
    AssertTrue('no object character', Pos(#$EF#$BF#$BC, Txt) = 0);
  finally
    Parts.Free;
    M2.Free;
  end;
end;

{ Labels as they are typed: the sheet's [Page] code first, a page break
  after each label but the last. }
function LabelsText(D: TDocument): UnicodeString;
var
  I, K: Integer;
begin
  Result := '';
  for I := 0 to D.ParagraphCount - 1 do
  begin
    for K := 0 to D.Paragraphs[I].Count - 1 do
      case D.Paragraphs[I][K].Kind of
        ikText: Result := Result + TTextElement(D.Paragraphs[I][K]).Text;
        ikPageSetup: Result := Result + '[P]';
        ikPageBreak: Result := Result + '[B]';
      else
        Result := Result + '[?]';
      end;
    Result := Result + '|';
  end;
end;

procedure TPictureTests.FillCopiesTheLabelToTheEndOfTheSheet;
var
  E: TEditor;
  P: TParagraph;
  Defs: TDocumentDefaults;
begin
  Doc.Sheet := LabelsOL100;
  Defs := Doc.Defaults;
  Defs.PageSetup := SheetPageSetup(Doc.Sheet);
  Doc.Defaults := Defs;
  L := TDocumentLayout.Create(Doc, M, 0, 0);
  L.UsePageSetup := True;
  P := Doc.Paragraphs[0];
  Doc.AppendElement(P, TPageSetupElement.Create(SheetPageSetup(Doc.Sheet)));
  Doc.AppendText(P, 'Name');
  Doc.AppendText(Doc.AppendParagraph, 'Street');
  E := TEditor.Create(Doc);
  try
    E.SetCaret(1, 3, False);
    AssertTrue('filled', E.FillLabel(3));
    AssertU('four labels, the [Page] code once',
      '[P]Name|Street[B]|Name|Street[B]|Name|Street[B]|Name|Street|', LabelsText(Doc));
    L.Build;
    AssertEquals('one label each', 4, L.PageCount);
    AssertEquals('the caret at the label copied', 0, E.Caret.Paragraph);
    E.Undo;
    AssertU('one undo step', '[P]Name|Street|', LabelsText(Doc));
  finally
    E.Free;
  end;
end;

procedure TPictureTests.FillMovesTheLabelsAfterIt;
var
  E: TEditor;
  F, La: Integer;
begin
  Doc.AppendText(Doc.Paragraphs[0], 'A');
  Doc.AppendElement(Doc.Paragraphs[0], TPageBreakElement.Create);
  Doc.AppendText(Doc.AppendParagraph, 'B1');
  Doc.AppendText(Doc.AppendParagraph, 'B2');
  Doc.AppendElement(Doc.Paragraphs[2], TPageBreakElement.Create);
  Doc.AppendText(Doc.AppendParagraph, 'C');
  E := TEditor.Create(Doc);
  try
    E.SetCaret(2, 3, False);                    { after B2's page break }
    E.LabelAtCaret(F, La);
    AssertEquals('from', 1, F);
    AssertEquals('till', 2, La);
    AssertTrue(E.FillLabel(1));
    AssertU('B copied, C after it', 'A[B]|B1|B2[B]|B1|B2[B]|C|', LabelsText(Doc));
    E.SetCaret(0, 0, False);
    AssertTrue(E.FillLabel(1));
    AssertU('A copied', 'A[B]|A[B]|B1|B2[B]|B1|B2[B]|C|', LabelsText(Doc));
  finally
    E.Free;
  end;
end;

procedure TPictureTests.FillRefusesAnEmptyLabel;
var
  E: TEditor;
begin
  Doc.AppendElement(Doc.Paragraphs[0], TPageSetupElement.Create(SheetPageSetup(LabelsOL100)));
  Doc.AppendElement(Doc.Paragraphs[0], TPageBreakElement.Create);
  Doc.AppendText(Doc.AppendParagraph, 'B');
  E := TEditor.Create(Doc);
  try
    AssertFalse('nothing to copy', E.FillLabel(5));
    AssertFalse('no copies asked for', E.FillLabel(0));
    AssertU('unchanged', '[P][B]|B|', LabelsText(Doc));
    AssertFalse('nothing to undo', E.CanUndo);
  finally
    E.Free;
  end;
end;

initialization
  RegisterTest(TSheetFormTests);
  RegisterTest(TPictureTests);

end.
