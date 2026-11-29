program OdfConvert;

{ Converts between .owp, .odt, .wpd, .docx and .txt:  ./bin/OdfConvert in.ext out.ext }
{$I defines.inc}
uses {$IFDEF UNIX}cwstring,{$ENDIF} SysUtils, AppSetup, DocumentModel, DocPackage, OdfFormat, WpdFormat, DocxFormat, DocxExport, TextFormat;
var D: TDocument; Src, Dst, SE, DE: string; Lost: Integer;
begin
  SetupUtf8;
  if ParamCount < 2 then
  begin
    WriteLn('usage: OdfConvert input.(owp|odt|wpd|docx|txt) output.(owp|odt|wpd|docx|txt)');
    Halt(2);
  end;
  Src := ParamStr(1);
  Dst := ParamStr(2);
  SE := LowerCase(ExtractFileExt(Src));
  DE := LowerCase(ExtractFileExt(Dst));
  D := TDocument.Create;
  try
    if SE = OdtExtension then
      LoadDocumentFromOdt(D, Src)
    else if SE = WpdExtension then
      LoadDocumentFromWpd(D, Src)
    else if SE = DocxExtension then
      LoadDocumentFromDocx(D, Src)
    else if SE = TextExtension then
      LoadDocumentFromText(D, Src)
    else
      LoadDocumentFromFile(D, Src);
    Lost := 0;
    if DE = OdtExtension then
      SaveDocumentAsOdt(D, Dst)
    else if DE = DocxExtension then
      SaveDocumentAsDocx(D, Dst)
    else if DE = WpdExtension then
      Lost := SaveDocumentAsWpd(D, Dst)
    else if DE = TextExtension then
      SaveDocumentAsText(D, Dst)
    else
      SaveDocumentToFile(D, Dst);
    WriteLn(D.ParagraphCount, ' paragraph(s) converted');
    if Lost > 0 then
      WriteLn(Lost, ' character(s) have no WordPerfect equivalent and were written as "?"');
  finally
    D.Free;
  end;
end.
