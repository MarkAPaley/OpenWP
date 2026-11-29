program MakeLabels;

{ Builds a sheet of OL100 labels (with a picture on the first) and a #10
  envelope, and writes labels.owp, labels.pdf, envelope.owp and envelope.pdf.
    ./bin/MakeLabels [picture.png|picture.jpg] }
{$I defines.inc}
uses {$IFDEF UNIX}cwstring,{$ENDIF} Classes, SysUtils, AppSetup, DocumentTokens, DocumentModel,
  DocPackage, Formatting, SheetForms, WpImage, PdfExport, PostNet, BuiltinFonts;

function ReadAll(const AName: string): TBytes;
var
  F: TFileStream;
begin
  F := TFileStream.Create(AName, fmOpenRead or fmShareDenyWrite);
  try
    Result := nil;
    SetLength(Result, F.Size);
    if F.Size > 0 then
      F.ReadBuffer(Result[0], F.Size);
  finally
    F.Free;
  end;
end;

procedure SetSheet(D: TDocument; const AForm: TSheetForm);
var
  Defs: TDocumentDefaults;
begin
  D.Sheet := AForm;
  Defs := D.Defaults;
  Defs.PageSetup := SheetPageSetup(AForm);
  D.Defaults := Defs;
end;

procedure AddLines(D: TDocument; P: TParagraph; const ALines: array of UnicodeString);
var
  I: Integer;
begin
  for I := 0 to High(ALines) do
  begin
    if I > 0 then
      P := D.AppendParagraph;
    D.AppendText(P, ALines[I]);
  end;
end;

var
  D: TDocument;
  P: TParagraph;
  Img: IWpImage;
  I, PW, PH: Integer;
  Digits: string;
  Png: TBytes;
begin
  SetupUtf8;
  Img := nil;
  if ParamCount >= 1 then
    Img := CreateImage(ReadAll(ParamStr(1)));

  D := TDocument.Create;
  try
    SetSheet(D, LabelsOL100);
    P := D.Paragraphs[0];
    if Img <> nil then
      D.AppendElement(P, TImageElement.Create(Img, 0, 'logo'));
    if Img <> nil then
      D.AppendText(P, UnicodeString(WideChar(ObjectCharacter)));
    for I := 1 to 17 do
    begin
      if (I > 1) or (Img <> nil) then
        P := D.AppendParagraph;
      D.AppendElement(P, TPageBreakElement.Create);
      D.AppendText(P, 'Jane Q. Sample');
      P := D.AppendParagraph;
      D.AppendText(P, UnicodeString(IntToStr(100 + I) + ' Maple Street'));
      P := D.AppendParagraph;
      D.AppendText(P, 'Springfield, IL 62701');
    end;
    SaveDocumentToFile(D, 'labels.owp');
    WriteLn('labels.pdf: ', ExportPdf(D, 'labels.pdf'), ' sheet(s)');
  finally
    D.Free;
  end;

  D := TDocument.Create;
  try
    SetSheet(D, Envelope10);
    P := D.Paragraphs[0];
    AddLines(D, P, ['Acme Widgets, Inc.', '1 Industrial Way', 'Springfield, IL 62701']);
    P := D.AppendParagraph;
    D.AppendElement(P, TPageBreakElement.Create);
    { Mailing address in the built-in address font (Liberation Sans), with a POSTNET barcode. }
    D.AppendElement(P, TFontFamilyElement.Create(UnicodeString(AddressFontFamily)));
    AddLines(D, P, ['MR JOHN Q PUBLIC', '742 EVERGREEN TERRACE', 'SPRINGFIELD IL 62704-1234']);
    P := D.AppendParagraph;
    Digits := '627041234';
    Png := RenderPostNet(Digits, PW, PH);
    D.AppendElement(P, TImageElement.Create(CreateImage(Png), PostNetWidthPoints(Digits), 'PostNet'));
    D.AppendText(P, UnicodeString(WideChar(ObjectCharacter)));
    SaveDocumentToFile(D, 'envelope.owp');
    WriteLn('envelope.pdf: ', ExportPdf(D, 'envelope.pdf'), ' sheet(s)');
  finally
    D.Free;
  end;
end.
