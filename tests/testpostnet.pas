unit TestPostNet;

{ Tests for POSTNET barcodes and the built-in fonts. }

{$I defines.inc}

interface

uses
  SysUtils, Classes, fpcunit, testregistry, DocumentTokens,
  Layout, fpttf, WpImage, PostNet, BuiltinFonts, PdfExport, TestHelpers;

type
  TPostNetTests = class(TTestCase)
  published
    procedure CheckDigits;
    procedure BarsForKnownZip;
    procedure RejectsBadLengths;
    procedure FindsTheZipAtTheEnd;
    procedure RenderedPictureHasTheRightSize;
  end;

  TBuiltinFontTests = class(TTestCase)
  published
    procedure FilesAreWrittenIntact;
    procedure PostalAddressMapsToLiberationSans;
    procedure PdfFindsTheAddressFont;
    procedure ChosenAddressFont;
    procedure PdfFallsBackFromAMissingAddressFont;
  end;

implementation

procedure TPostNetTests.CheckDigits;
begin
  AssertEquals('5', PostNetCheckDigit('12345'));
  AssertEquals('1', PostNetCheckDigit('95014'));
  AssertEquals('0', PostNetCheckDigit('00000'));
  { 9+0+2+1+0 + 1+2+3+4 = 22, so 8 }
  AssertEquals('8', PostNetCheckDigit('902101234'));
end;

procedure TPostNetTests.BarsForKnownZip;
var
  B: string;
begin
  B := PostNetBars('12345');
  AssertEquals(32, Length(B));
  AssertEquals('1' + '00011' + '00101' + '00110' + '01001' + '01010' + '01010' + '1', B);
  AssertEquals(52, Length(PostNetBars('902101234')));
  AssertEquals(62, Length(PostNetBars('90210123401')));
end;

procedure TPostNetTests.RejectsBadLengths;
var
  Raised: Boolean;
begin
  AssertFalse(PostNetDigitsValid('1234'));
  AssertFalse(PostNetDigitsValid('123456'));
  AssertFalse(PostNetDigitsValid('12a45'));
  AssertTrue(PostNetDigitsValid('12345'));
  AssertTrue(PostNetDigitsValid('123456789'));
  AssertTrue(PostNetDigitsValid('12345678901'));
  Raised := False;
  try
    PostNetBars('123');
  except
    on EConvertError do
      Raised := True;
  end;
  AssertTrue(Raised);
end;

procedure TPostNetTests.FindsTheZipAtTheEnd;
begin
  AssertEquals('90210', ExtractPostalDigits('Beverly Hills, CA 90210'));
  AssertEquals('902101234', ExtractPostalDigits('Beverly Hills CA 90210-1234'));
  AssertEquals('90210123401', ExtractPostalDigits('Beverly Hills CA 90210-1234-01'));
  { A five digit street number earlier on the line is not the ZIP. }
  AssertEquals('90210', ExtractPostalDigits('12345 Elm St, Beverly Hills CA 90210'));
  AssertEquals('', ExtractPostalDigits('123 Main Street'));
  AssertEquals('', ExtractPostalDigits(''));
end;

procedure TPostNetTests.RenderedPictureHasTheRightSize;
var
  Png: TBytes;
  W, H: Integer;
  Img: IWpImage;
begin
  Png := RenderPostNet('12345', W, H);
  Img := CreateImage(Png);
  AssertEquals(W, Img.PixelWidth);
  AssertEquals(H, Img.PixelHeight);
  { 32 bars at 22 per inch is a little under 1.5 inches. }
  AssertEquals(1.43, PostNetWidthPoints('12345') / 72, 0.02);
  AssertEquals(0.125, H / PostNetDpi, 0.002);
end;

{ ---- built-in fonts ---- }

procedure TBuiltinFontTests.FilesAreWrittenIntact;
type
  TFontHead = array[0..3] of Byte;
var
  Dir: string;
  I: Integer;
  S: TFileStream;
  Head: TFontHead;
begin
  Dir := BuiltinFontFolder;
  AssertTrue('a folder was found', Dir <> '');
  for I := 0 to BuiltinFileCount - 1 do
  begin
    S := TFileStream.Create(Dir + BuiltinFontFileName(I), fmOpenRead or fmShareDenyNone);
    try
      AssertEquals(BuiltinFontFileSize(I), S.Size);
      Head := Default(TFontHead);
      S.ReadBuffer(Head, 4);
      AssertEquals(0, Head[0]);
      AssertEquals(1, Head[1]);
    finally
      S.Free;
    end;
  end;
  AssertFalse('the old font is gone', FileExists(Dir + 'POSTAL.TTF'));
end;

procedure TBuiltinFontTests.PostalAddressMapsToLiberationSans;
begin
  AssertU('postal', 'Liberation Sans', ResolveFontFamily('Postal Address'));
  AssertU('case', 'Liberation Sans', ResolveFontFamily('POSTAL ADDRESS'));
  AssertU('other', 'Times New Roman', ResolveFontFamily('Times New Roman'));
end;

procedure TBuiltinFontTests.PdfFindsTheAddressFont;
var
  Provider: TPdfFontProvider;
  Spec: TFontSpec;
  Bold, Italic: Boolean;
  Item: TFPFontCacheItem;
begin
  Provider := TPdfFontProvider.Create;
  try
    Spec.Family := 'Postal Address';
    Spec.Size := 12;
    Spec.Underline := False;
    for Bold := False to True do
      for Italic := False to True do
      begin
        Spec.Bold := Bold;
        Spec.Italic := Italic;
        Item := Provider.Item(Spec);
        AssertEquals('Liberation Sans', Item.FamilyName);
        AssertEquals(Bold, Item.IsBold);
        AssertEquals(Italic, Item.IsItalic);
      end;
  finally
    Provider.Free;
  end;
end;

procedure TBuiltinFontTests.ChosenAddressFont;
begin
  try
    SetAddressFont('Postal Address');
    AssertU('real postal', 'Postal Address', ResolveFontFamily('POSTAL ADDRESS'));
    AssertU('in use', 'Postal Address', AddressFont);
    SetAddressFont(' OCR-B ');
    AssertU('other font', 'OCR-B', ResolveFontFamily('Postal Address'));
    AssertU('unrelated', 'Arial', ResolveFontFamily('Arial'));
    SetAddressFont('');
    AssertU('built-in', 'Liberation Sans', AddressFont);
    AssertU('back', 'Liberation Sans', ResolveFontFamily('Postal Address'));
  finally
    SetAddressFont('');
  end;
end;

{ A chosen address font the PDF export cannot find still prints in the
  built-in one, not in the serif fallback. }
procedure TBuiltinFontTests.PdfFallsBackFromAMissingAddressFont;
var
  Provider: TPdfFontProvider;
  Spec: TFontSpec;
begin
  SetAddressFont('No Such Address Font 9x');
  Provider := TPdfFontProvider.Create;
  try
    Spec.Family := 'Postal Address';
    Spec.Size := 12;
    Spec.Bold := True;
    Spec.Italic := False;
    Spec.Underline := False;
    AssertEquals('Liberation Sans', Provider.Item(Spec).FamilyName);
  finally
    Provider.Free;
    SetAddressFont('');
  end;
end;

initialization
  RegisterTest(TPostNetTests);
  RegisterTest(TBuiltinFontTests);

end.
