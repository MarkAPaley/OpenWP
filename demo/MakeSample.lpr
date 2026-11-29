program MakeSample;

{ Writes a sample document with wrapped English, a right-to-left Hebrew
  paragraph and mixed text, to try the layout view:
    ./bin/MakeSample sample.owp && ./bin/OpenWP sample.owp }
{$I defines.inc}
uses {$IFDEF UNIX}cwstring,{$ENDIF} SysUtils, AppSetup, DocumentTokens, Formatting, DocumentModel, DocPackage;
var D: TDocument; P: TParagraph; Path: string; I: Integer; Defs: TDocumentDefaults; Stops: TTabSet; Land: TPageSetup;
begin
  SetupUtf8;
  D := TDocument.Create;
  Defs := D.Defaults;
  Defs.SpaceAfter := 6;
  D.Defaults := Defs;
  D.Title := 'Layout sample';
  P := D.Paragraphs[0];
  D.AppendElement(P, TFontSizeElement.Create(RelativeSize(150)));
  D.AppendElement(P, TToggleElement.Create(tgBold, True));
  D.AppendText(P, 'Line wrapping and right-to-left text');
  D.AppendElement(P, TToggleElement.Create(tgBold, False));
  D.AppendElement(P, TFontSizeElement.Create(RelativeSize(100)));
  P := D.AppendParagraph;
  D.AppendText(P, 'This paragraph is long enough to wrap onto several lines inside the page. It contains ');
  D.AppendElement(P, TToggleElement.Create(tgBold, True));
  D.AppendText(P, 'bold words');
  D.AppendElement(P, TToggleElement.Create(tgBold, False));
  D.AppendText(P, ' and ');
  D.AppendElement(P, TToggleElement.Create(tgItalic, True));
  D.AppendText(P, 'italic words');
  D.AppendElement(P, TToggleElement.Create(tgItalic, False));
  D.AppendText(P, ' so that you can see how fragments with different fonts sit on one line and break at spaces, and a very long word: Supercalifragilisticexpialidocious_Supercalifragilisticexpialidocious_Supercalifragilisticexpialidocious.');
  P := D.AppendParagraph;
  D.AppendElement(P, TDirectionElement.Create(tdRTL));
  D.AppendElement(P, TLanguageElement.Create('he-IL'));
  D.AppendText(P, 'שלום עולם, זהו מסמך בדיקה בעברית שמראה גלישת שורות וכיוון כתיבה מימין לשמאל, עם מספרים כמו 12345 באמצע המשפט ועוד מילים כדי שהפסקה תתפרס על פני כמה שורות.');
  P := D.AppendParagraph;
  D.AppendElement(P, TDirectionElement.Create(tdLTR));
  D.AppendElement(P, TLanguageElement.Create('en-US'));
  D.AppendText(P, 'Mixed: the Hebrew word שלום appears inside an English sentence, and so does עולם יפה, followed by more English text to wrap.');
  { Filler so that the document runs over several pages, with a hard page
    break after the tenth filler paragraph. }
  for I := 1 to 24 do
  begin
    P := D.AppendParagraph;
    D.AppendText(P, 'Filler paragraph ' + UnicodeString(IntToStr(I)) + '. Pages are filled ' +
      'with lines until the next line would not fit; a paragraph is never left with a ' +
      'single line at the foot or at the head of a page, and short paragraphs stay together. ' +
      'Edit anywhere and only the changed paragraph is measured again.');
    if I = 10 then
      D.AppendElement(P, TPageBreakElement.Create);
  end;
  { Paragraph formatting: centred, justified with indents, tab stops. }
  P := D.AppendParagraph;
  D.AppendElement(P, TAlignmentElement.Create(paCenter));
  D.AppendText(P, 'A centred line');
  P := D.AppendParagraph;
  D.AppendElement(P, TAlignmentElement.Create(paJustify));
  D.AppendElement(P, TIndentElement.Create(36, 36, 24));
  D.AppendText(P, 'This paragraph is justified: the spaces between words stretch so that every ' +
    'line but the last reaches both margins. It is indented 36 points on each side, and its ' +
    'first line is indented a further 24 points. The formatting codes that do this appear in ' +
    'the Reveal Codes pane in front of the text.');
  P := D.AppendParagraph;
  D.AppendElement(P, TAlignmentElement.Create(paStart));
  D.AppendElement(P, TIndentElement.Create(0, 0, 0));
  { The Tab Set code: a centre stop and a decimal stop with a dot leader,
    written in decimal inches as in the Reveal Codes pane. }
  TryParseTabSet('2.5"C 4.5"D.', True, Stops);
  D.AppendElement(P, TTabSetElement.Create(Stops));
  D.AppendText(P, 'Item' + #9 + 'Quantity' + #9 + 'Price');
  P := D.AppendParagraph;
  D.AppendText(P, 'Apples' + #9 + '12' + #9 + '3.50');
  P := D.AppendParagraph;
  D.AppendText(P, 'Pears' + #9 + '7' + #9 + '14.25');
  P := D.AppendParagraph;
  D.AppendText(P, 'Plums' + #9 + '120' + #9 + '0.75');
  P := D.AppendParagraph;
  { Right tabs that repeat: every half inch after the last stop. }
  TryParseTabSet('every 0.5"', True, Stops);
  D.AppendElement(P, TTabSetElement.Create(Stops));
  D.AppendText(P, 'Repeating stops:' + #9 + 'a' + #9 + 'b' + #9 + 'c' + #9 + 'd');
  P := D.AppendParagraph;
  TryParseTabSet('', True, Stops);
  D.AppendElement(P, TTabSetElement.Create(Stops));
  Land := LetterPage;
  Land.Width := 792;
  Land.Height := 612;
  D.AppendElement(P, TPageSetupElement.Create(Land));
  D.AppendText(P, 'This last section is on a landscape page: a page setup code starts a new section.');
  P := D.AppendParagraph;
  D.AppendElement(P, TToggleElement.Create(tgBold, True));
  D.AppendText(P, 'The end.');
  D.AppendElement(P, TToggleElement.Create(tgBold, False));
  if ParamCount > 0 then Path := ParamStr(1) else Path := 'sample.owp';
  SaveDocumentToFile(D, Path);
  WriteLn('Wrote ', Path);
  D.Free;
end.
