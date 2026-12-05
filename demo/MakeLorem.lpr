program MakeLorem;

{ Writes the sample document: the lorem ipsum text, the passage of Cicero it
  comes from with Rackham's 1914 translation, and some of OpenWP's features
  (header, footer, page numbers, notes, lists, tabs, a table).  To remake both
  samples:
    ./bin/MakeLorem samples/lorem-ipsum.owp
    ./bin/OdfConvert samples/lorem-ipsum.owp samples/lorem-ipsum.wpd }
{$I defines.inc}
uses {$IFDEF UNIX}cwstring,{$ENDIF} SysUtils, AppSetup, WpImage, DocumentTokens,
  DocumentModel, DocPackage;

const
  Obj = UnicodeString(WideChar(ObjectCharacter));

var
  D: TDocument;
  P: TParagraph;
  C: TDocument;
  Stops: TTabSet;
  Tbl: TTableDef;
  Path: string;

procedure Code(E: TInlineElement);
begin
  D.AppendElement(P, E);
end;

procedure Txt(const S: UnicodeString);
begin
  D.AppendText(P, S);
end;

procedure Styled(T: TToggleKind; const S: UnicodeString);
begin
  Code(TToggleElement.Create(T, True));
  Txt(S);
  Code(TToggleElement.Create(T, False));
end;

procedure Para;
begin
  P := D.AppendParagraph;
end;

procedure Blank;
begin
  Para;
  Para;
end;

procedure Heading(const S: UnicodeString);
begin
  if P.Count > 0 then
    Para;
  Styled(tgBold, S);
end;

{ A footnote (or endnote) with one paragraph of text, at the end of P. }
procedure Note(const S: UnicodeString; AEndnote: Boolean = False);
begin
  C := NewContentDocument(D.Defaults);
  D.AppendText(C.Paragraphs[0], S);
  Code(TFootnoteElement.Create(C, AEndnote));
  Txt(Obj);
end;

procedure Cell(const S: UnicodeString; ABold: Boolean = False; ANewRow: Boolean = False);
begin
  Para;
  if ANewRow then
    Code(TTableRowElement.Create);
  Code(TTableCellElement.Create(False, []));
  if ABold then
    Styled(tgBold, S)
  else
    Txt(S);
end;

begin
  SetupUtf8;
  D := TDocument.Create;
  D.Title := 'Lorem Ipsum';
  P := D.Paragraphs[0];

  { Header A from page 2 on (suppressed on page 1), footer with the page number. }
  C := NewContentDocument(D.Defaults);
  D.AppendElement(C.Paragraphs[0], TToggleElement.Create(tgItalic, True));
  D.AppendText(C.Paragraphs[0], 'Lorem Ipsum and Cicero''s De finibus');
  D.AppendElement(C.Paragraphs[0], TToggleElement.Create(tgItalic, False));
  Code(THeaderFooterElement.Create(hfHeaderA, hoEveryPage, C));
  C := NewContentDocument(D.Defaults);
  D.AppendElement(C.Paragraphs[0], TAlignmentElement.Create(paCenter));
  D.AppendText(C.Paragraphs[0], 'Page ');
  D.AppendElement(C.Paragraphs[0], TPageNumberElement.Create);
  D.AppendText(C.Paragraphs[0], Obj);
  Code(THeaderFooterElement.Create(hfFooterA, hoEveryPage, C));
  Code(TPageNumberingElement.CreateSuppress([spHeaderA]));

  { Title }
  Code(TAlignmentElement.Create(paCenter));
  Code(TFontSizeElement.Create(RelativeSize(150)));
  Styled(tgBold, 'Lorem Ipsum');
  Code(TFontSizeElement.Create(RelativeSize(100)));
  Para;
  Styled(tgItalic, 'The filler text, and the passage of Cicero it comes from');
  Blank;

  { Introduction }
  Code(TAlignmentElement.Create(paJustify));
  Txt('Printers, typesetters and word processors have long used the text below to show ' +
    'what a page will look like before the real words are ready.');
  Note('It is often said to have spread in the 1960s on Letraset''s dry-transfer sheets, ' +
    'and later with desktop publishing software.');
  Txt(' It looks like Latin, and nearly is: it is a scrambled extract from ');
  Styled(tgItalic, 'De finibus bonorum et malorum');
  Txt(' (“On the Ends of Good and Evil”), written by ');
  Styled(tgBold, 'Marcus Tullius Cicero');
  Txt(' in 45 BC.');
  Blank;

  Heading('The filler text');
  Blank;
  Code(TIndentElement.Create(36, 36, 0));
  Txt('Lorem ipsum dolor sit amet, consectetur adipiscing elit, sed do eiusmod tempor ' +
    'incididunt ut labore et dolore magna aliqua. Ut enim ad minim veniam, quis nostrud ' +
    'exercitation ullamco laboris nisi ut aliquip ex ea commodo consequat. Duis aute irure ' +
    'dolor in reprehenderit in voluptate velit esse cillum dolore eu fugiat nulla pariatur. ' +
    'Excepteur sint occaecat cupidatat non proident, sunt in culpa qui officia deserunt ' +
    'mollit anim id est laborum.');
  Blank;
  Code(TIndentElement.Create(0, 0, 0));

  { Tab stops with dot leaders }
  Heading('At a glance');
  Blank;
  TryParseTabSet('6"R.', True, Stops);
  Code(TTabSetElement.Create(Stops));
  Txt('Author' + #9 + 'Marcus Tullius Cicero');
  Para;
  Txt('Written' + #9 + '45 BC, in the 1');
  Styled(tgSuperscript, 'st');
  Txt(' century BC');
  Para;
  Txt('Source of the filler text' + #9 + 'Book 1, sections 32 and 33');
  Para;
  Txt('English translation' + #9 + 'H. Rackham, 1914');
  Para;
  TryParseTabSet('', True, Stops);
  Code(TTabSetElement.Create(Stops));

  { Numbered list }
  Heading('How the filler text was made');
  Blank;
  Code(TListElement.Create(lsNumber, 1));
  Txt('Take the words of section 32 from the middle of “dolorem ipsum”, so that only ' +
    '“lorem ipsum” is left.');
  Para;
  Txt('Drop some words, shorten others, and add a few that are not Latin at all.');
  Para;
  Txt('Go on with altered phrases from later in section 32 and from section 33.');
  Para;
  Code(TListElement.Create(lsNone, 1));

  { Bulleted list }
  Heading('What this document shows');
  Blank;
  Code(TListElement.Create(lsBullet, 1));
  Txt('Bold, italic, underlined and superscript text');
  Para;
  Txt('Centred, justified and indented paragraphs');
  Para;
  Txt('A header that starts on page 2, and the page number in the footer');
  Para;
  Txt('Footnotes, and endnotes printed after the text');
  Para;
  Txt('Tab stops with dot leaders, and a table');
  Para;
  Txt('Numbered and bulleted lists, a page break and one-and-a-half line spacing');
  Para;
  Code(TListElement.Create(lsNone, 1));
  Code(TPageBreakElement.Create);
  Para;

  { The Latin }
  Code(TAlignmentElement.Create(paCenter));
  Code(TFontSizeElement.Create(RelativeSize(125)));
  Styled(tgBold, 'De finibus bonorum et malorum, Book 1');
  Code(TFontSizeElement.Create(RelativeSize(100)));
  Blank;
  Code(TAlignmentElement.Create(paJustify));
  Styled(tgItalic, 'Section 32');
  Para;
  Txt('Sed ut perspiciatis unde omnis iste natus error sit voluptatem accusantium ' +
    'doloremque laudantium, totam rem aperiam, eaque ipsa quae ab illo inventore veritatis ' +
    'et quasi architecto beatae vitae dicta sunt explicabo. Nemo enim ipsam voluptatem quia ' +
    'voluptas sit aspernatur aut odit aut fugit, sed quia consequuntur magni dolores eos qui ' +
    'ratione voluptatem sequi nesciunt. Neque porro quisquam est, qui ');
  Styled(tgUnderline, 'dolorem ipsum');
  Note('The filler text starts in the middle of this word: do-lorem ipsum, “pain itself”.');
  Txt(' quia dolor sit amet, consectetur, adipisci velit, sed quia non numquam eius modi ' +
    'tempora incidunt ut labore et dolore magnam aliquam quaerat voluptatem. Ut enim ad ' +
    'minima veniam, quis nostrum exercitationem ullam corporis suscipit laboriosam, nisi ut ' +
    'aliquid ex ea commodi consequatur? Quis autem vel eum iure reprehenderit qui in ea ' +
    'voluptate velit esse quam nihil molestiae consequatur, vel illum qui dolorem eum fugiat ' +
    'quo voluptas nulla pariatur?');
  Blank;
  Styled(tgItalic, 'Section 33');
  Para;
  Txt('At vero eos et accusamus et iusto odio dignissimos ducimus qui blanditiis praesentium ' +
    'voluptatum deleniti atque corrupti quos dolores et quas molestias excepturi sint ' +
    'occaecati cupiditate non provident, similique sunt in culpa qui officia deserunt ' +
    'mollitia animi, id est laborum et dolorum fuga. Et harum quidem rerum facilis est et ' +
    'expedita distinctio. Nam libero tempore, cum soluta nobis est eligendi optio cumque ' +
    'nihil impedit quo minus id quod maxime placeat facere possimus, omnis voluptas ' +
    'assumenda est, omnis dolor repellendus. Temporibus autem quibusdam et aut officiis ' +
    'debitis aut rerum necessitatibus saepe eveniet ut et voluptates repudiandae sint et ' +
    'molestiae non recusandae. Itaque earum rerum hic tenetur a sapiente delectus, ut aut ' +
    'reiciendis voluptatibus maiores alias consequatur aut perferendis doloribus asperiores ' +
    'repellat.');
  Blank;

  { The English, one and a half spaced }
  Code(TAlignmentElement.Create(paCenter));
  Code(TFontSizeElement.Create(RelativeSize(125)));
  Styled(tgBold, 'The English translation');
  Code(TFontSizeElement.Create(RelativeSize(100)));
  Note('H. Rackham, Cicero: De Finibus Bonorum et Malorum, Loeb Classical Library ' +
    '(London: William Heinemann, 1914). The translation is in the public domain.', True);
  Blank;
  Code(TAlignmentElement.Create(paJustify));
  Code(TSpacingElement.Create(0, 0, 1.5));
  Styled(tgItalic, 'Section 32');
  Para;
  Txt('But I must explain to you how all this mistaken idea of denouncing pleasure and ' +
    'praising pain was born and I will give you a complete account of the system, and ' +
    'expound the actual teachings of the great explorer of the truth, the master-builder of ' +
    'human happiness. No one rejects, dislikes, or avoids pleasure itself, because it is ' +
    'pleasure, but because those who do not know how to pursue pleasure rationally encounter ' +
    'consequences that are extremely painful. Nor again is there anyone who loves or pursues ' +
    'or desires to obtain pain of itself, because it is pain, but because occasionally ' +
    'circumstances occur in which toil and pain can procure him some great pleasure. To take ' +
    'a trivial example, which of us ever undertakes laborious physical exercise, except to ' +
    'obtain some advantage from it? But who has any right to find fault with a man who ' +
    'chooses to enjoy a pleasure that has no annoying consequences, or one who avoids a pain ' +
    'that produces no resultant pleasure?');
  Blank;
  Styled(tgItalic, 'Section 33');
  Para;
  Txt('On the other hand, we denounce with righteous indignation and dislike men who are so ' +
    'beguiled and demoralized by the charms of pleasure of the moment, so blinded by desire, ' +
    'that they cannot foresee the pain and trouble that are bound to ensue; and equal blame ' +
    'belongs to those who fail in their duty through weakness of will, which is the same as ' +
    'saying through shrinking from toil and pain. These cases are perfectly simple and easy ' +
    'to distinguish. In a free hour, when our power of choice is untrammelled and when ' +
    'nothing prevents our being able to do what we like best, every pleasure is to be ' +
    'welcomed and every pain avoided. But in certain circumstances and owing to the claims of ' +
    'duty or the obligations of business it will frequently occur that pleasures have to be ' +
    'repudiated and annoyances accepted. The wise man therefore always holds in these matters ' +
    'to this principle of selection: he rejects pleasures to secure other greater pleasures, ' +
    'or else he endures pains to avoid worse pains.');
  Para;
  Code(TSpacingElement.Create(0, 0, 1));
  Para;

  { A table of phrases }
  Heading('Some phrases, side by side');
  Blank;
  Tbl := Default(TTableDef);
  SetLength(Tbl.Widths, 3);
  Tbl.Widths[0] := 180;
  Tbl.Widths[1] := 180;
  Tbl.Widths[2] := 108;
  Tbl.Lines := [csLeft, csTop, csRight, csBottom];
  Code(TTableDefElement.Create(Tbl));
  Code(TTableRowElement.Create);
  Code(TTableCellElement.Create(False, []));
  Styled(tgBold, 'Latin');
  Cell('English', True);
  Cell('Section', True);
  Cell('dolorem ipsum', False, True);
  Cell('pain itself');
  Cell('32');
  Cell('labore et dolore', False, True);
  Cell('toil and pain');
  Cell('32');
  Cell('voluptas', False, True);
  Cell('pleasure');
  Cell('32 and 33');
  Cell('a sapiente', False, True);
  Cell('by the wise man');
  Cell('33');
  Para;
  Code(TTableOffElement.Create);

  if ParamCount > 0 then Path := ParamStr(1) else Path := 'samples/lorem-ipsum.owp';
  SaveDocumentToFile(D, Path);
  WriteLn('Wrote ', Path);
  D.Free;
end.
