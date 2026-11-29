program ExportPdfDemo;

{ Converts an .owp file to PDF:  ./bin/ExportPdfDemo in.owp out.pdf }
{$I defines.inc}
uses {$IFDEF UNIX}cwstring,{$ENDIF} SysUtils, AppSetup, DocumentModel, DocPackage, PdfExport;
var D: TDocument;
begin
  SetupUtf8;
  if ParamCount < 2 then
  begin
    WriteLn('usage: ExportPdfDemo input.owp output.pdf');
    Halt(2);
  end;
  D := TDocument.Create;
  try
    LoadDocumentFromFile(D, ParamStr(1));
    WriteLn(ExportPdf(D, ParamStr(2)), ' page(s) written');
  finally
    D.Free;
  end;
end.
