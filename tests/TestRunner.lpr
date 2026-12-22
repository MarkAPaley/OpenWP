program TestRunner;

{ Console test runner (FPCUnit).  Run with --all, or for example
    ./TestRunner --suite=TFormattingTests --format=plain }

{$I defines.inc}

uses
  {$IFDEF UNIX}cwstring,{$ENDIF}
  Classes, consoletestrunner, AppSetup,
  TestUnicode, TestModel, TestRevealCodes, TestSerialization,
  TestEditor, TestLayout, TestParagraph, TestPdf, TestOdf, TestWpd, TestSheets, TestPostNet, TestFind, TestText, TestDocx, TestDocxExport, TestSettings, TestMakeItFit, TestIndent, TestHeaderFooter, TestLists, TestRecovery, TestStaples, TestSpell, TestTables, TestLegalTexts, TestDesktopEntry, TestStyles, TestUILanguage, TestGraphemes, TestFloats, TestListExport, TestXmlHelpers, TestOpenDocuments, TestSpecialChars, TestSmartQuotes, TestHorzLine, TestSampleFiles, TestPleading;

type
  TMyTestRunner = class(TTestRunner)
  end;

var
  App: TMyTestRunner;

begin
  SetupUtf8;
  App := TMyTestRunner.Create(nil);
  try
    App.Initialize;
    App.Title := 'Word processor core tests';
    App.Run;
  finally
    App.Free;
  end;
end.
