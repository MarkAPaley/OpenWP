unit TestSerialization;

{$I defines.inc}

interface

uses
  SysUtils, Classes, fpcunit, testregistry, DocumentTokens, Formatting,
  DocumentModel, RevealCodes, Serialization, DocPackage, WpImage, PostNet,
  TestHelpers;

type
  TXmlTests = class(TTestCase)
  private
    function ToXml(Doc: TDocument): UnicodeString;
    procedure LoadFromString(Doc: TDocument; const AXml: UnicodeString);
    procedure ExpectFormatError(const AMessage, AXml: UnicodeString);
  published
    procedure RoundTripAllElementKinds;
    procedure RoundTripPreservesWhitespaceTabsHebrewAndAstral;
    procedure NumbersAreLocaleIndependent;
    procedure UnknownInlineElementsSurviveARoundTrip;
    procedure RejectsMalformedAndUnsupportedInput;
    procedure StylesAndMetadataRoundTrip;
    procedure LegalFilingRoundTripsCopiesAndCompares;
    procedure PageBreakRoundTrips;
    procedure ColumnCodesRoundTrip;
    procedure IdenticalPicturesAreStoredOnce;
  end;

  TPackageTests = class(TTestCase)
  private
    function SampleDocument: TDocument;
  published
    procedure SaveAndLoadFile;
    procedure SaveReplacesAnExistingFileAndLeavesNoTempFile;
    procedure PackageContainsTheDocumentedParts;
    procedure DamagedPartIsDetected;
    procedure MissingManifestIsRejected;
    procedure NotAZipFileIsRejected;
    procedure MissingFileIsRejected;
  end;

implementation

function MakeRichDocument: TDocument;
var
  P: TParagraph;
  D: TDocumentDefaults;
begin
  Result := TDocument.Create;
  D := Result.Defaults;
  D.FontFamily := 'Liberation Serif';
  D.BaseFontSize := 11.5;
  D.Language := 'en-GB';
  Result.Defaults := D;
  Result.Title := 'Test ' + HebrewHello;
  P := Result.Paragraphs[0];
  Result.AppendText(P, 'Hello ');
  Result.AppendElement(P, ToggleOn(tgBold));
  Result.AppendElement(P, ToggleOn(tgItalic));
  Result.AppendElement(P, ToggleOn(tgUnderline));
  Result.AppendText(P, 'world');
  Result.AppendElement(P, ToggleOff(tgBold));
  Result.AppendElement(P, TFontFamilyElement.Create('Arial'));
  Result.AppendElement(P, TFontSizeElement.Create(RelativeSize(133.33)));
  Result.AppendElement(P, TFontSizeElement.Create(AbsoluteSize(10.5)));
  Result.AppendText(P, '!');
  P := Result.AppendParagraph;
  Result.AppendElement(P, TDirectionElement.Create(tdRTL));
  Result.AppendElement(P, TLanguageElement.Create('he-IL'));
  Result.AppendText(P, HebrewHello);
  Result.AppendParagraph;   { an empty paragraph must survive too }
end;

{ TXmlTests }

function TXmlTests.ToXml(Doc: TDocument): UnicodeString;
var
  M: TMemoryStream;
  Bytes: UTF8String;
begin
  M := TMemoryStream.Create;
  try
    SaveDocumentXml(Doc, M);
    Bytes := '';
    SetLength(Bytes, M.Size);
    M.Position := 0;
    if M.Size > 0 then
      M.ReadBuffer(Bytes[1], M.Size);
    Result := UTF8Decode(Bytes);
  finally
    M.Free;
  end;
end;

procedure TXmlTests.LoadFromString(Doc: TDocument; const AXml: UnicodeString);
var
  M: TMemoryStream;
  Bytes: UTF8String;
begin
  Bytes := UTF8Encode(AXml);
  M := TMemoryStream.Create;
  try
    if Length(Bytes) > 0 then
      M.WriteBuffer(Bytes[1], Length(Bytes));
    M.Position := 0;
    LoadDocumentXml(Doc, M);
  finally
    M.Free;
  end;
end;

procedure TXmlTests.ExpectFormatError(const AMessage, AXml: UnicodeString);
var
  Doc: TDocument;
  Raised: Boolean;
begin
  Doc := TDocument.Create;
  try
    Raised := False;
    try
      LoadFromString(Doc, AXml);
    except
      on EDocumentFormatError do Raised := True;
    end;
    AssertTrue(string(AMessage), Raised);
  finally
    Doc.Free;
  end;
end;

procedure TXmlTests.RoundTripAllElementKinds;
var
  A, B: TDocument;
begin
  A := MakeRichDocument;
  B := TDocument.Create;
  try
    LoadFromString(B, ToXml(A));
    { document.xml carries paragraphs only; defaults and title live in
      styles.xml and metadata.xml, so compare the content part. }
    AssertEquals('paragraph count', A.ParagraphCount, B.ParagraphCount);
    AssertU('reveal codes identical', RevealCodesText(A), RevealCodesText(B));
    AssertEquals('paragraph count', 3, B.ParagraphCount);
    AssertTrue('ids assigned on load', ElementIDsUnique(B));
  finally
    A.Free;
    B.Free;
  end;
end;

procedure TXmlTests.RoundTripPreservesWhitespaceTabsHebrewAndAstral;
var
  A, B: TDocument;
begin
  A := TDocument.Create;
  B := TDocument.Create;
  try
    A.AppendText(A.Paragraphs[0], '  leading and trailing  ');
    A.AppendElement(A.Paragraphs[0], ToggleOn(tgBold));
    A.AppendText(A.Paragraphs[0], ' ');                 { whitespace-only text }
    A.AppendElement(A.Paragraphs[0], ToggleOff(tgBold));
    A.AppendText(A.Paragraphs[0], 'tab' + #9 + 'here ' + HebrewHello + ' ' + Astral);
    LoadFromString(B, ToXml(A));
    AssertTrue('equal', DocumentsEqual(A, B));
    AssertU('whitespace-only text', ' ', TTextElement(B.Paragraphs[0][2]).Text);
    AssertU('last text', 'tab' + #9 + 'here ' + HebrewHello + ' ' + Astral,
      TTextElement(B.Paragraphs[0][4]).Text);
  finally
    A.Free;
    B.Free;
  end;
end;

procedure TXmlTests.NumbersAreLocaleIndependent;
var
  A, B: TDocument;
  Saved: Char;
  Xml: UnicodeString;
begin
  Saved := DefaultFormatSettings.DecimalSeparator;
  A := TDocument.Create;
  B := TDocument.Create;
  try
    DefaultFormatSettings.DecimalSeparator := ',';
    A.AppendElement(A.Paragraphs[0], TFontSizeElement.Create(AbsoluteSize(10.5)));
    Xml := ToXml(A);
    AssertTrue('written with a dot', Pos('value="10.5"', Xml) > 0);
    LoadFromString(B, Xml);
    AssertTrue('read back under a comma locale', DocumentsEqual(A, B));
  finally
    DefaultFormatSettings.DecimalSeparator := Saved;
    A.Free;
    B.Free;
  end;
end;

procedure TXmlTests.UnknownInlineElementsSurviveARoundTrip;
const
  Source = '<document format="1"><paragraph><text>a</text>' +
    '<future-thing level="2"><inner>x</inner></future-thing><text>b</text>' +
    '</paragraph></document>';
var
  A, B: TDocument;
  Xml: UnicodeString;
begin
  A := TDocument.Create;
  B := TDocument.Create;
  try
    LoadFromString(A, Source);
    AssertEquals('three elements', 3, A.Paragraphs[0].Count);
    AssertTrue('middle is unknown', A.Paragraphs[0][1].Kind = ikUnknown);
    AssertU('name', 'future-thing', TUnknownElement(A.Paragraphs[0][1]).Name);
    Xml := ToXml(A);
    AssertTrue('written back with its content', (Pos('future-thing', Xml) > 0) and
      (Pos('<inner>x</inner>', Xml) > 0) and (Pos('level="2"', Xml) > 0));
    LoadFromString(B, Xml);
    AssertTrue('stable', DocumentsEqual(A, B));
    AssertTrue('order kept', (B.Paragraphs[0][0].Kind = ikText) and
      (B.Paragraphs[0][1].Kind = ikUnknown) and (B.Paragraphs[0][2].Kind = ikText));
  finally
    A.Free;
    B.Free;
  end;
end;

procedure TXmlTests.RejectsMalformedAndUnsupportedInput;
begin
  ExpectFormatError('not xml', 'this is not xml');
  ExpectFormatError('wrong root', '<other format="1"/>');
  ExpectFormatError('no version', '<document/>');
  ExpectFormatError('newer version', '<document format="2"><paragraph/></document>');
  ExpectFormatError('bad toggle', '<document format="1"><paragraph>' +
    '<toggle name="sparkle" on="true"/></paragraph></document>');
  ExpectFormatError('bad toggle value', '<document format="1"><paragraph>' +
    '<toggle name="bold" on="yes"/></paragraph></document>');
  ExpectFormatError('bad size', '<document format="1"><paragraph>' +
    '<size mode="absolute" value="-3"/></paragraph></document>');
  ExpectFormatError('bad size mode', '<document format="1"><paragraph>' +
    '<size mode="huge" value="3"/></paragraph></document>');
  ExpectFormatError('bad direction', '<document format="1"><paragraph>' +
    '<direction value="up"/></paragraph></document>');
end;

procedure TXmlTests.StylesAndMetadataRoundTrip;
var
  A, B: TDocument;
  M: TMemoryStream;
  D: TDocumentDefaults;
begin
  A := MakeRichDocument;
  B := TDocument.Create;
  M := TMemoryStream.Create;
  try
    D := A.Defaults;
    D.Direction := tdRTL;
    A.Defaults := D;
    SaveStylesXml(A, M);
    M.Position := 0;
    LoadStylesXml(B, M);
    AssertTrue('defaults', DefaultsEqual(A.Defaults, B.Defaults));
    M.Clear;
    SaveMetadataXml(A, M);
    M.Position := 0;
    LoadMetadataXml(B, M);
    AssertU('title', A.Title, B.Title);
  finally
    M.Free;
    A.Free;
    B.Free;
  end;
end;

procedure TXmlTests.LegalFilingRoundTripsCopiesAndCompares;
var
  A, B, C: TDocument;
  M: TStringStream;
begin
  A := TDocument.Create;
  B := TDocument.Create;
  C := nil;
  M := TStringStream.Create('');
  try
    { Not written for an ordinary document, so its file is as before. }
    SaveMetadataXml(A, M);
    AssertEquals('absent when off', 0, Pos('legal-filing', M.DataString));
    B.LegalFiling := True;
    M.Position := 0;
    LoadMetadataXml(B, M);
    AssertFalse('a file without it is not a filing', B.LegalFiling);

    A.LegalFiling := True;
    M.Size := 0;
    SaveMetadataXml(A, M);
    AssertTrue('written when on', Pos('<legal-filing>true</legal-filing>', M.DataString) > 0);
    M.Position := 0;
    LoadMetadataXml(B, M);
    AssertTrue('read back', B.LegalFiling);

    C := CopyDocument(A);
    AssertTrue('copied', C.LegalFiling);
    AssertTrue('equal', DocumentsEqual(A, C));
    C.LegalFiling := False;
    AssertFalse('compared', DocumentsEqual(A, C));
    A.Reset;
    AssertFalse('reset clears it', A.LegalFiling);
  finally
    M.Free;
    C.Free;
    B.Free;
    A.Free;
  end;
end;

procedure TXmlTests.PageBreakRoundTrips;
var
  A, B: TDocument;
begin
  A := TDocument.Create;
  B := TDocument.Create;
  try
    A.AppendText(A.Paragraphs[0], 'one');
    A.AppendElement(A.Paragraphs[0], TPageBreakElement.Create);
    A.AppendText(A.AppendParagraph, 'two');
    LoadFromString(B, ToXml(A));
    AssertTrue('equal', DocumentsEqual(A, B));
    AssertTrue('kind', B.Paragraphs[0][1].Kind = ikPageBreak);
    AssertU('shown as a code', 'one[PAGE BREAK][PARA]' + #10 + 'two[PARA]', RevealCodesText(B));
  finally
    A.Free;
    B.Free;
  end;
end;

procedure TXmlTests.ColumnCodesRoundTrip;
var
  A, B: TDocument;
begin
  A := TDocument.Create;
  B := TDocument.Create;
  try
    A.AppendElement(A.Paragraphs[0], TColumnsElement.Create(MakeColumnDef(3, 18, True)));
    A.AppendText(A.Paragraphs[0], 'one');
    A.AppendElement(A.Paragraphs[0], TColumnBreakElement.Create);
    A.AppendElement(A.AppendParagraph, TColumnsElement.Create(NoColumns));
    LoadFromString(B, ToXml(A));
    AssertTrue('equal', DocumentsEqual(A, B));
    AssertTrue('balanced kept', TColumnsElement(B.Paragraphs[0][0]).Def.Balanced);
    AssertU('shown as codes', '[COL DEF:3, 0.25in, BALANCED]one[COLUMN BREAK][PARA]' + #10 +
      '[COL DEF:OFF][PARA]', RevealCodesText(B));
  finally
    A.Free;
    B.Free;
  end;
end;

{ Two pictures made separately from the same bytes (the same file inserted
  twice) share one <media> entry; a different picture gets its own. }
procedure TXmlTests.IdenticalPicturesAreStoredOnce;
var
  A, B: TDocument;
  W, H: Integer;
  X: UnicodeString;
  N, At: Integer;
begin
  A := TDocument.Create;
  B := TDocument.Create;
  try
    A.AppendElement(A.Paragraphs[0], TImageElement.Create(CreateImage(RenderPostNet('12345', W, H)), 72, 'a'));
    A.AppendElement(A.Paragraphs[0], TImageElement.Create(CreateImage(RenderPostNet('12345', W, H)), 72, 'b'));
    A.AppendElement(A.Paragraphs[0], TImageElement.Create(CreateImage(RenderPostNet('99999', W, H)), 72, 'c'));
    X := ToXml(A);
    N := 0;
    At := Pos(UnicodeString('<media '), X);
    while At > 0 do
    begin
      Inc(N);
      At := Pos(UnicodeString('<media '), X, At + 1);
    end;
    AssertEquals('media entries', 2, N);
    LoadFromString(B, X);
    AssertTrue('equal', DocumentsEqual(A, B));
  finally
    A.Free;
    B.Free;
  end;
end;

{ TPackageTests }

function TPackageTests.SampleDocument: TDocument;
begin
  Result := MakeRichDocument;
end;

procedure TPackageTests.SaveAndLoadFile;
var
  A, B: TDocument;
  Path: string;
begin
  Path := TempFilePath('mwp-roundtrip' + PackageExtension);
  A := SampleDocument;
  B := TDocument.Create;
  try
    SaveDocumentToFile(A, Path);
    AssertTrue('file exists', FileExists(Path));
    LoadDocumentFromFile(B, Path);
    AssertTrue('documents equal', DocumentsEqual(A, B));
    AssertU('title', A.Title, B.Title);
  finally
    DeleteFile(Path);
    A.Free;
    B.Free;
  end;
end;

procedure TPackageTests.SaveReplacesAnExistingFileAndLeavesNoTempFile;
var
  A, B, C: TDocument;
  Path: string;
begin
  Path := TempFilePath('mwp-replace' + PackageExtension);
  A := TDocument.Create;
  B := SampleDocument;
  C := TDocument.Create;
  try
    SaveDocumentToFile(A, Path);
    SaveDocumentToFile(B, Path);
    AssertFalse('no temp file left', FileExists(Path + '.tmp'));
    LoadDocumentFromFile(C, Path);
    AssertTrue('second save wins', DocumentsEqual(B, C));
  finally
    DeleteFile(Path);
    A.Free;
    B.Free;
    C.Free;
  end;
end;

procedure TPackageTests.PackageContainsTheDocumentedParts;
var
  A: TDocument;
  Parts: TPackageParts;
  Path: string;
begin
  Path := TempFilePath('mwp-parts' + PackageExtension);
  A := SampleDocument;
  Parts := TPackageParts.Create;
  try
    SaveDocumentToFile(A, Path);
    ReadPackageFile(Path, Parts);
    AssertTrue('document.xml', Parts.Has(PartDocument));
    AssertTrue('styles.xml', Parts.Has(PartStyles));
    AssertTrue('metadata.xml', Parts.Has(PartMetadata));
    AssertTrue('manifest.xml', Parts.Has(PartManifest));
  finally
    DeleteFile(Path);
    Parts.Free;
    A.Free;
  end;
end;

procedure TPackageTests.DamagedPartIsDetected;
var
  A, B: TDocument;
  Parts: TPackageParts;
  Tampered: TMemoryStream;
  Raised: Boolean;
  Msg: string;
begin
  A := SampleDocument;
  B := TDocument.Create;
  Parts := TPackageParts.Create;
  Tampered := TMemoryStream.Create;
  try
    BuildPackageParts(A, Parts);
    Tampered.WriteBuffer(PChar('<document format="1"/>')^, 22);
    Parts.SetPart(PartDocument, Tampered);   { manifest still has the old checksum }
    Raised := False;
    Msg := '';
    try
      LoadDocumentFromParts(B, Parts);
    except
      on E: EPackageError do
      begin
        Raised := True;
        Msg := E.Message;
      end;
    end;
    AssertTrue('checksum mismatch raises', Raised);
    AssertTrue('message names the part', Pos(PartDocument, Msg) > 0);
  finally
    Tampered.Free;
    Parts.Free;
    A.Free;
    B.Free;
  end;
end;

procedure TPackageTests.MissingManifestIsRejected;
var
  A, B: TDocument;
  Parts, Without: TPackageParts;
  S: TMemoryStream;
  I: Integer;
  Raised: Boolean;
begin
  A := SampleDocument;
  B := TDocument.Create;
  Parts := TPackageParts.Create;
  Without := TPackageParts.Create;
  try
    BuildPackageParts(A, Parts);
    for I := 0 to Parts.Count - 1 do
      if Parts.Names[I] <> PartManifest then
      begin
        S := Parts.OpenPart(Parts.Names[I]);
        try
          Without.SetPart(Parts.Names[I], S);
        finally
          S.Free;
        end;
      end;
    Raised := False;
    try
      LoadDocumentFromParts(B, Without);
    except
      on EPackageError do Raised := True;
    end;
    AssertTrue('no manifest', Raised);
  finally
    Without.Free;
    Parts.Free;
    A.Free;
    B.Free;
  end;
end;

procedure TPackageTests.NotAZipFileIsRejected;
var
  Path: string;
  F: TStringList;
  B: TDocument;
  Raised: Boolean;
begin
  Path := TempFilePath('mwp-notzip' + PackageExtension);
  F := TStringList.Create;
  B := TDocument.Create;
  try
    F.Text := 'this is plain text, not a ZIP archive';
    F.SaveToFile(Path);
    Raised := False;
    try
      LoadDocumentFromFile(B, Path);
    except
      on EPackageError do Raised := True;
    end;
    AssertTrue('rejected', Raised);
  finally
    DeleteFile(Path);
    F.Free;
    B.Free;
  end;
end;

procedure TPackageTests.MissingFileIsRejected;
var
  B: TDocument;
  Raised: Boolean;
begin
  B := TDocument.Create;
  try
    Raised := False;
    try
      LoadDocumentFromFile(B, TempFilePath('mwp-does-not-exist' + PackageExtension));
    except
      on EPackageError do Raised := True;
    end;
    AssertTrue('rejected', Raised);
  finally
    B.Free;
  end;
end;

initialization
  RegisterTest(TXmlTests);
  RegisterTest(TPackageTests);

end.
