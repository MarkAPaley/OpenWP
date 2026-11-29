program RevealDemo;

{ Console walk-through of milestones 1 and 2 (specification section 21.2):
  builds a document, shows its codes, asks where formatting comes from,
  edits it, normalizes it, then saves and reloads it as a .owp package. }

{$I defines.inc}

uses
  {$IFDEF UNIX}cwstring,{$ENDIF}
  SysUtils, AppSetup, PathUtils, DocumentTokens, Formatting, DocumentModel,
  RevealCodes, DocPackage;

procedure Say(const S: UnicodeString);
begin
  WriteLn(UTF8Encode(S));
end;

procedure Show(const ACaption: string; Doc: TDocument);
begin
  WriteLn;
  WriteLn('== ', ACaption);
  Say(RevealCodesText(Doc));
end;

var
  Doc, Loaded: TDocument;
  P: TParagraph;
  Path: string;
  Pos: TDocumentPosition;
  Hebrew: UnicodeString;

begin
  SetupUtf8;
  Hebrew := 'שלום עולם';
  Doc := TDocument.Create;
  Loaded := TDocument.Create;
  try
    Doc.Title := 'Reveal Codes demo';
    P := Doc.Paragraphs[0];
    Doc.AppendText(P, 'Dear ');
    Doc.AppendElement(P, TToggleElement.Create(tgBold, True));
    Doc.AppendText(P, 'customer');
    Doc.AppendElement(P, TToggleElement.Create(tgBold, False));
    Doc.AppendText(P, ',');
    P := Doc.AppendParagraph;
    Doc.AppendElement(P, TFontSizeElement.Create(RelativeSize(150)));
    Doc.AppendText(P, 'Big heading');
    Doc.AppendElement(P, TFontSizeElement.Create(RelativeSize(100)));
    P := Doc.AppendParagraph;
    Doc.AppendElement(P, TDirectionElement.Create(tdRTL));
    Doc.AppendElement(P, TLanguageElement.Create('he-IL'));
    Doc.AppendText(P, Hebrew);
    Show('Document as Reveal Codes', Doc);

    WriteLn;
    WriteLn('== Where does the formatting come from?');
    Say(ExplainProperty(Doc, DocPos(0, 2, 0), fpBold));
    Say(ExplainProperty(Doc, DocPos(0, 4, 0), fpBold));
    Say(ExplainProperty(Doc, DocPos(1, 1, 0), fpFontSize));
    Say(ExplainProperty(Doc, DocPos(2, 2, 0), fpDirection));
    Say(ExplainProperty(Doc, DocPos(2, 2, 0), fpFontFamily));
    WriteLn(Format('Effective size in the heading: %.1f pt',
      [EffectiveFontPoints(Doc.GetFormattingAt(DocPos(1, 1, 0)), Doc.Defaults)]));

    { Delete the BOLD OFF: the text after it becomes bold. }
    Doc.RemoveElement(0, 3);
    Show('After deleting [BOLD OFF]', Doc);
    Say(ExplainProperty(Doc, DocPos(0, 2, 8), fpBold));

    { Insert text and a code in the middle of "customer". }
    Pos := Doc.InsertText(DocPos(0, 2, 4), '-');
    Doc.InsertCode(Pos, TToggleElement.Create(tgItalic, True));
    Show('After inserting "-" and [ITALIC ON]', Doc);

    Doc.AppendElement(Doc.Paragraphs[0], TToggleElement.Create(tgItalic, True));
    Show('With a redundant second [ITALIC ON] appended', Doc);
    WriteLn('Normalize removed ', Doc.Normalize, ' code(s)');
    Show('After Normalize', Doc);

    Path := CombinePath(GetTempDir, 'reveal-demo' + PackageExtension);
    SaveDocumentToFile(Doc, Path);
    LoadDocumentFromFile(Loaded, Path);
    WriteLn;
    WriteLn('== Saved to ', Path);
    WriteLn('Reloaded document is identical: ', DocumentsEqual(Doc, Loaded));
    DeleteFile(Path);
  finally
    Loaded.Free;
    Doc.Free;
  end;
end.
