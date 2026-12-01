unit TestStyles;

{ Paragraph styles: a [STYLE] code applies its style's codes to the rest of
  its paragraph only (see Formatting.EndParagraph). }

{$I defines.inc}

interface

uses
  SysUtils, Classes, fpcunit, testregistry, DocumentTokens, Formatting,
  DocumentModel, ParagraphStyles, Serialization, DocPackage, Layout, Editor,
  TextFormat, TestHelpers, TestLayout, DocxExport, DocxFormat, OdfFormat;

type
  TStyleTests = class(TTestCase)
  private
    Doc: TDocument;
    function StyleCode(const AId: UnicodeString): TStyleElement;
    { The state just before the first character of a paragraph's text. }
    function TextState(AParagraph: Integer): TFormattingState;
    function SizeOf_(const S: TFormattingState): Double;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure NewDocumentsHaveTheBuiltinStyles;
    procedure StyleAppliesToItsParagraphOnly;
    procedure StyleOverridesAnEarlierCodeInItsParagraphOnly;
    procedure CodeAfterTheStyleCarriesOn;
    procedure SecondStyleReplacesTheFirst;
    procedure NormalizeKeepsStyleCodes;
    procedure NormalizeKeepsCodesThatOverrideTheStyle;
    procedure StylesRoundTripThroughAPackage;
    procedure MissingStyleIsKeptByName;
    procedure OldFilesGetTheBuiltinStyles;
    procedure LayoutFollowsAStyleChange;
    procedure EditorSetsAndClearsTheStyle;
    procedure ParagraphCodesGoAfterTheStyle;
    procedure EnterAfterAHeadingGivesBodyText;
    procedure MergedParagraphKeepsTheFirstStyle;
    procedure UndoRemovesTheStyle;
    procedure PlainTextIgnoresStyles;
    procedure NewStyleTakesTheLeadingCodes;
    procedure LeadingCodeThatCarriesOnStays;
    procedure UpdateStyleChangesEveryUse;
    procedure RenameAndResetAreUndoable;
    procedure DeleteStyleMakesBodyTextEverywhere;
    procedure WordKeepsTheStyles;
    procedure OdtKeepsTheStyles;
  private
    procedure BuildExportSample;
    procedure CheckImported(B: TDocument; const AWhat: string);
  end;

implementation

procedure TStyleTests.SetUp;
begin
  Doc := TDocument.Create;
end;

procedure TStyleTests.TearDown;
begin
  Doc.Free;
end;

function TStyleTests.StyleCode(const AId: UnicodeString): TStyleElement;
begin
  AssertTrue('style ' + string(AId), Doc.FindStyle(AId) <> nil);
  Result := TStyleElement.Create(Doc.FindStyle(AId));
end;

function TStyleTests.TextState(AParagraph: Integer): TFormattingState;
var
  P: TParagraph;
  EI: Integer;
begin
  P := Doc.Paragraphs[AParagraph];
  EI := 0;
  while (EI < P.Count) and (P[EI].Kind <> ikText) do
    Inc(EI);
  Result := Doc.GetFormattingAt(DocPos(AParagraph, EI, 0));
end;

function TStyleTests.SizeOf_(const S: TFormattingState): Double;
begin
  Result := EffectiveFontPoints(S, Doc.Defaults);
end;

procedure TStyleTests.NewDocumentsHaveTheBuiltinStyles;
begin
  AssertEquals('count', 5, Doc.StyleCount);
  AssertU('first', 'Title', Doc.Styles[0].Name);
  AssertU('id', 'Heading1', Doc.Styles[1].Id);
  AssertU('name', 'Heading 1', Doc.Styles[1].Name);
  AssertTrue('built in', Doc.Styles[1].Builtin);
  Doc.Reset;
  AssertEquals('after a reset', 5, Doc.StyleCount);
end;

procedure TStyleTests.StyleAppliesToItsParagraphOnly;
var
  S: TFormattingState;
begin
  Doc.AppendElement(Doc.Paragraphs[0], StyleCode(StyleHeading1));
  Doc.AppendText(Doc.Paragraphs[0], 'Heading');
  Doc.AppendText(Doc.AppendParagraph, 'Body');
  S := TextState(0);
  AssertTrue('heading bold', S.Bold);
  AssertEquals('heading size', 18.0, SizeOf_(S), 1e-9);
  AssertTrue('owned by the style', S.Sources[fpBold].Origin = poStyle);
  S := TextState(1);
  AssertFalse('body not bold', S.Bold);
  AssertEquals('body size', 12.0, SizeOf_(S), 1e-9);
  AssertTrue('body bold is the default again', S.Sources[fpBold].Origin = poDefault);
end;

procedure TStyleTests.StyleOverridesAnEarlierCodeInItsParagraphOnly;
begin
  Doc.AppendElement(Doc.Paragraphs[0], TAlignmentElement.Create(paRight));
  Doc.AppendText(Doc.Paragraphs[0], 'right');
  Doc.AppendElement(Doc.AppendParagraph, StyleCode(StyleTitle));
  Doc.AppendText(Doc.Paragraphs[1], 'Title');
  Doc.AppendText(Doc.AppendParagraph, 'right again');
  AssertTrue('title centred', TextState(1).Alignment = paCenter);
  AssertTrue('after it right', TextState(2).Alignment = paRight);
  AssertTrue('the right code owns it again', TextState(2).Sources[fpAlignment].Origin = poInline);
end;

procedure TStyleTests.CodeAfterTheStyleCarriesOn;
var
  S: TFormattingState;
begin
  { Heading 3 is bold italic; the [ITALIC OFF] and the size code in it are
    ordinary codes and carry on, the style's bold does not. }
  Doc.AppendElement(Doc.Paragraphs[0], StyleCode(StyleHeading3));
  Doc.AppendText(Doc.Paragraphs[0], 'a');
  Doc.AppendElement(Doc.Paragraphs[0], ToggleOff(tgItalic));
  Doc.AppendElement(Doc.Paragraphs[0], TFontSizeElement.Create(RelativeSize(200)));
  Doc.AppendText(Doc.Paragraphs[0], 'b');
  Doc.AppendText(Doc.AppendParagraph, 'c');
  S := TextState(1);
  AssertFalse('bold was the style''s', S.Bold);
  AssertFalse('italic off carries on', S.Italic);
  AssertEquals('size carries on', 24.0, SizeOf_(S), 1e-9);
end;

procedure TStyleTests.SecondStyleReplacesTheFirst;
var
  S: TFormattingState;
begin
  Doc.AppendElement(Doc.Paragraphs[0], StyleCode(StyleTitle));
  Doc.AppendText(Doc.Paragraphs[0], 'a');
  Doc.AppendElement(Doc.Paragraphs[0], StyleCode(StyleQuote));
  Doc.AppendText(Doc.Paragraphs[0], 'b');
  Doc.AppendText(Doc.AppendParagraph, 'c');
  S := Doc.GetFormattingAt(DocPos(0, 3, 0));
  AssertTrue('quote italic', S.Italic);
  AssertFalse('title bold gone', S.Bold);
  AssertEquals('quote indent', 36.0, S.LeftIndent, 1e-9);
  S := TextState(1);
  AssertFalse('after it plain', S.Italic or S.Bold);
  AssertEquals('indent back', 0.0, S.LeftIndent, 1e-9);
end;

procedure TStyleTests.NormalizeKeepsStyleCodes;
var
  Empty: IParagraphStyle;
begin
  Empty := TParagraphStyle.Create('Plain', 'Plain');
  Doc.AddStyle(Empty);
  Doc.AppendElement(Doc.Paragraphs[0], TStyleElement.Create(Empty));
  Doc.AppendText(Doc.Paragraphs[0], 'x');
  Doc.Normalize;
  AssertEquals('still there', 2, Doc.Paragraphs[0].Count);
  AssertTrue('a style code', Doc.Paragraphs[0][0].Kind = ikStyle);
end;

procedure TStyleTests.NormalizeKeepsCodesThatOverrideTheStyle;
begin
  { [BOLD OFF] in a bold heading changes something; [BOLD ON] there changes
    nothing now but must hold if the style stops being bold.  After the
    heading, [ALIGN:START] only repeats what the style's end puts back. }
  Doc.AppendElement(Doc.Paragraphs[0], StyleCode(StyleTitle));
  Doc.AppendElement(Doc.Paragraphs[0], TToggleElement.Create(tgBold, True));
  Doc.AppendText(Doc.Paragraphs[0], 'a');
  Doc.AppendElement(Doc.Paragraphs[0], TToggleElement.Create(tgBold, False));
  Doc.AppendText(Doc.Paragraphs[0], 'b');
  Doc.AppendElement(Doc.AppendParagraph, TAlignmentElement.Create(paStart));
  Doc.AppendText(Doc.Paragraphs[1], 'c');
  AssertEquals('one removed', 1, Doc.Normalize);
  AssertEquals('heading kept', 5, Doc.Paragraphs[0].Count);
  AssertTrue('alignment gone', Doc.Paragraphs[1][0].Kind = ikText);
end;

procedure TStyleTests.StylesRoundTripThroughAPackage;
var
  Mine, Loaded: IParagraphStyle;
  B: TDocument;
  Path: string;
  Note: TDocument;
  C1, C2: TInlineElement;
begin
  Mine := TParagraphStyle.Create('Caption', 'Case caption');
  C1 := TAlignmentElement.Create(paCenter);
  C2 := ToggleOn(tgUnderline);
  try
    Mine.SetCodes([C1, C2]);       { copies them }
  finally
    C1.Free;
    C2.Free;
  end;
  Doc.AddStyle(Mine);
  Doc.AppendElement(Doc.Paragraphs[0], TStyleElement.Create(Mine));
  Doc.AppendText(Doc.Paragraphs[0], 'Smith v. Jones');
  Note := NewContentDocument(Doc.Defaults);
  Note.ShareStyles(Doc);
  Note.AppendElement(Note.Paragraphs[0], StyleCode(StyleQuote));
  Note.AppendText(Note.Paragraphs[0], 'quoted');
  Doc.AppendElement(Doc.Paragraphs[0], TFootnoteElement.Create(Note));
  Path := TempFilePath('styles.owp');
  B := TDocument.Create;
  try
    SaveDocumentToFile(Doc, Path);
    LoadDocumentFromFile(B, Path);
    AssertEquals('styles', 6, B.StyleCount);
    Loaded := B.FindStyle('Caption');
    AssertTrue('found', Loaded <> nil);
    AssertU('name', 'Case caption', Loaded.Name);
    AssertFalse('not built in', Loaded.Builtin);
    AssertEquals('codes', 2, Loaded.CodeCount);
    AssertTrue('centre', TAlignmentElement(Loaded.Codes[0]).Align = paCenter);
    AssertTrue('the code uses the loaded style',
      TStyleElement(B.Paragraphs[0][0]).Style = Loaded);
    Doc.Free;
    Doc := B;
    B := nil;
    AssertTrue('applied', TextState(0).Underline);
    AssertTrue('the note uses the document''s quote style',
      TStyleElement(TFootnoteElement(Doc.Paragraphs[0][2]).Content.Paragraphs[0][0]).Style =
      Doc.FindStyle(StyleQuote));
  finally
    B.Free;
    DeleteFile(Path);
  end;
end;

procedure TStyleTests.MissingStyleIsKeptByName;
var
  M: TStringStream;
begin
  M := TStringStream.Create('<document format="1"><paragraph><style ref="Lost"/>' +
    '<text>x</text></paragraph></document>');
  try
    LoadDocumentXml(Doc, M);
  finally
    M.Free;
  end;
  AssertTrue('made', Doc.FindStyle('Lost') <> nil);
  AssertTrue('used', TStyleElement(Doc.Paragraphs[0][0]).Style = Doc.FindStyle('Lost'));
end;

procedure TStyleTests.OldFilesGetTheBuiltinStyles;
var
  M: TStringStream;
begin
  Doc.AddStyle(TParagraphStyle.Create('Old', 'From before'));
  M := TStringStream.Create('<styles format="1"><defaults fontFamily="Times New Roman" ' +
    'baseFontSize="12" language="en-US" direction="ltr"/></styles>');
  try
    LoadStylesXml(Doc, M);
  finally
    M.Free;
  end;
  AssertEquals('only the built-in ones', 5, Doc.StyleCount);
  AssertTrue('no leftovers', Doc.FindStyle('Old') = nil);
end;

procedure TStyleTests.LayoutFollowsAStyleChange;
var
  M: TFixedMeasurer;
  L: TDocumentLayout;
  H: IParagraphStyle;
begin
  Doc.AppendElement(Doc.Paragraphs[0], StyleCode(StyleHeading1));
  Doc.AppendText(Doc.Paragraphs[0], 'Heading');
  Doc.AppendText(Doc.AppendParagraph, 'Body');
  M := TFixedMeasurer.Create;
  L := TDocumentLayout.Create(Doc, M, 400, 4);
  try
    L.Build;
    AssertEquals('heading line', 18.0, L.Paragraphs[0].Lines[0].Height, 1e-9);
    AssertTrue('heading bold', L.Paragraphs[0].Lines[0].Fragments[0].Font.Bold);
    AssertEquals('body line', 12.0, L.Paragraphs[1].Lines[0].Height, 1e-9);
    H := Doc.FindStyle(StyleHeading1);
    H.SetCodes([]);
    Doc.StylesChanged;
    L.Build;
    AssertEquals('heading now plain size', 12.0, L.Paragraphs[0].Lines[0].Height, 1e-9);
    AssertFalse('and not bold', L.Paragraphs[0].Lines[0].Fragments[0].Font.Bold);
  finally
    L.Free;
    M.Free;
  end;
end;

procedure TStyleTests.EditorSetsAndClearsTheStyle;
var
  Ed: TEditor;
begin
  Doc.AppendText(Doc.Paragraphs[0], 'one');
  Doc.AppendText(Doc.AppendParagraph, 'two');
  Ed := TEditor.Create(Doc);
  try
    Ed.SetCaret(0, 0, False);
    Ed.SetCaret(1, 1, True);
    Ed.SetParagraphStyle(Doc.FindStyle(StyleHeading2));
    AssertTrue('first', Doc.Paragraphs[0][0].Kind = ikStyle);
    AssertTrue('second', Doc.Paragraphs[1][0].Kind = ikStyle);
    Ed.SetCaret(1, 0, False);
    AssertTrue('at caret', Ed.ParagraphStyleAtCaret = Doc.FindStyle(StyleHeading2));
    Ed.SetParagraphStyle(Doc.FindStyle(StyleQuote));
    AssertEquals('replaced, not added', 2, Doc.Paragraphs[1].Count);
    AssertTrue('now quote', TStyleElement(Doc.Paragraphs[1][0]).Style = Doc.FindStyle(StyleQuote));
    Ed.SetParagraphStyle(nil);
    AssertEquals('body text: no code', 1, Doc.Paragraphs[1].Count);
    AssertTrue('nil at caret', Ed.ParagraphStyleAtCaret = nil);
    AssertTrue('first untouched', Doc.Paragraphs[0][0].Kind = ikStyle);
  finally
    Ed.Free;
  end;
end;

procedure TStyleTests.ParagraphCodesGoAfterTheStyle;
var
  Ed: TEditor;
begin
  Doc.AppendElement(Doc.Paragraphs[0], StyleCode(StyleTitle));
  Doc.AppendText(Doc.Paragraphs[0], 'Title');
  Doc.AppendText(Doc.AppendParagraph, 'body');
  Ed := TEditor.Create(Doc);
  try
    Ed.SetCaret(0, 2, False);
    Ed.SetAlignment(paRight);
    AssertTrue('style first', Doc.Paragraphs[0][0].Kind = ikStyle);
    AssertTrue('then the alignment', Doc.Paragraphs[0][1].Kind = ikAlignment);
    AssertTrue('the title is right-aligned', TextState(0).Alignment = paRight);
    { The new code carries on like any other, so the body gets back the
      alignment it had: the default, not the title's centre. }
    AssertTrue('body as before', TextState(1).Alignment = paStart);
    AssertTrue('by a restoring code', Doc.Paragraphs[1][0].Kind = ikAlignment);
    AssertTrue('to the default', TAlignmentElement(Doc.Paragraphs[1][0]).Align = paStart);
  finally
    Ed.Free;
  end;
end;

procedure TStyleTests.EnterAfterAHeadingGivesBodyText;
var
  Ed: TEditor;
begin
  Doc.AppendElement(Doc.Paragraphs[0], StyleCode(StyleHeading1));
  Doc.AppendText(Doc.Paragraphs[0], 'Heading');
  Ed := TEditor.Create(Doc);
  try
    Ed.SetCaret(0, Doc.SlotCount(0), False);
    Ed.InsertParagraphBreak;
    Ed.TypeText('body');
    AssertEquals('two paragraphs', 2, Doc.ParagraphCount);
    AssertFalse('body text', TextState(1).Bold);
    AssertTrue('no style', Ed.ParagraphStyleAtCaret = nil);
  finally
    Ed.Free;
  end;
end;

procedure TStyleTests.MergedParagraphKeepsTheFirstStyle;
var
  Ed: TEditor;
begin
  Doc.AppendText(Doc.Paragraphs[0], 'body');
  Doc.AppendElement(Doc.AppendParagraph, StyleCode(StyleHeading1));
  Doc.AppendText(Doc.Paragraphs[1], 'Heading');
  Ed := TEditor.Create(Doc);
  try
    Ed.SetCaret(1, 0, False);
    Ed.DeleteBackward;
    AssertEquals('merged', 1, Doc.ParagraphCount);
    AssertTrue('no style code left', Ed.ParagraphStyleAtCaret = nil);
    AssertFalse('plain', Doc.GetFormattingAt(DocPos(0, Doc.Paragraphs[0].Count - 1, 0)).Bold);
  finally
    Ed.Free;
  end;
end;

procedure TStyleTests.UndoRemovesTheStyle;
var
  Ed: TEditor;
begin
  Doc.AppendText(Doc.Paragraphs[0], 'one');
  Ed := TEditor.Create(Doc);
  try
    Ed.SetParagraphStyle(Doc.FindStyle(StyleHeading1));
    AssertEquals('added', 2, Doc.Paragraphs[0].Count);
    Ed.Undo;
    AssertEquals('undone', 1, Doc.Paragraphs[0].Count);
    Ed.Redo;
    AssertTrue('redone', Doc.Paragraphs[0][0].Kind = ikStyle);
  finally
    Ed.Free;
  end;
end;

procedure TStyleTests.PlainTextIgnoresStyles;
begin
  Doc.AppendElement(Doc.Paragraphs[0], StyleCode(StyleHeading1));
  Doc.AppendText(Doc.Paragraphs[0], 'Heading');
  Doc.AppendText(Doc.AppendParagraph, 'Body');
  AssertU('text', 'Heading' + #10 + 'Body' + #10, DocumentToText(Doc, #10));
end;

procedure TStyleTests.NewStyleTakesTheLeadingCodes;
var
  Ed: TEditor;
  St: IParagraphStyle;
  N: Integer;
begin
  Doc.AppendElement(Doc.Paragraphs[0], TAlignmentElement.Create(paCenter));
  Doc.AppendElement(Doc.Paragraphs[0], TToggleElement.Create(tgBold, True));
  Doc.AppendText(Doc.Paragraphs[0], 'Chapter');
  Doc.AppendElement(Doc.Paragraphs[0], TToggleElement.Create(tgBold, False));
  Doc.AppendElement(Doc.AppendParagraph, TAlignmentElement.Create(paStart));
  Doc.AppendText(Doc.Paragraphs[1], 'body');
  N := Doc.StyleCount;
  Ed := TEditor.Create(Doc);
  try
    Ed.SetCaret(0, 3, False);
    St := Ed.NewStyleFromParagraph('Chapter heading');
    AssertEquals('listed', N + 1, Doc.StyleCount);
    AssertU('id', 'User1', St.Id);
    AssertEquals('two codes', 2, St.CodeCount);
    AssertTrue('style first', TStyleElement(Doc.Paragraphs[0][0]).Style = St);
    AssertTrue('then the text', Doc.Paragraphs[0][1].Kind = ikText);
    AssertTrue('bold', TextState(0).Bold);
    AssertTrue('centred', TextState(0).Alignment = paCenter);
    AssertFalse('body not bold', TextState(1).Bold);
    AssertTrue('body not centred', TextState(1).Alignment = paStart);
    AssertTrue('at caret', Ed.ParagraphStyleAtCaret = St);
    Ed.Undo;
    AssertEquals('unlisted', N, Doc.StyleCount);
    AssertTrue('codes back', Doc.Paragraphs[0][0].Kind = ikAlignment);
    AssertEquals('all of them', 4, Doc.Paragraphs[0].Count);
  finally
    Ed.Free;
  end;
end;

procedure TStyleTests.LeadingCodeThatCarriesOnStays;
var
  Ed: TEditor;
begin
  Doc.AppendElement(Doc.Paragraphs[0], TAlignmentElement.Create(paCenter));
  Doc.AppendText(Doc.Paragraphs[0], 'one');
  Doc.AppendText(Doc.AppendParagraph, 'two');
  Ed := TEditor.Create(Doc);
  try
    Ed.SetCaret(0, 2, False);
    Ed.NewStyleFromParagraph('Centred');
    AssertEquals('style and code', 3, Doc.Paragraphs[0].Count);
    AssertTrue('the code stays', Doc.Paragraphs[0][1].Kind = ikAlignment);
    AssertTrue('two still centred', TextState(1).Alignment = paCenter);
  finally
    Ed.Free;
  end;
end;

procedure TStyleTests.UpdateStyleChangesEveryUse;
var
  Ed: TEditor;
  H1: IParagraphStyle;
  I: Integer;
  Relative: Boolean;
begin
  H1 := Doc.FindStyle(StyleHeading1);
  Doc.AppendElement(Doc.Paragraphs[0], TStyleElement.Create(H1));
  Doc.AppendText(Doc.Paragraphs[0], 'One');
  Doc.AppendText(Doc.AppendParagraph, 'body');
  Doc.AppendElement(Doc.AppendParagraph, TStyleElement.Create(H1));
  Doc.AppendText(Doc.Paragraphs[2], 'Two');
  Ed := TEditor.Create(Doc);
  try
    Ed.SetCaret(0, 2, False);
    Ed.SetSpacing(12, 6, 1);
    AssertEquals('spacing code added', 3, Doc.Paragraphs[0].Count);
    Ed.UpdateStyleFromParagraph(H1);
    AssertEquals('style has spacing', 3, H1.CodeCount);
    Relative := False;
    for I := 0 to H1.CodeCount - 1 do
      if H1.Codes[I].Kind = ikFontSize then
        Relative := TFontSizeElement(H1.Codes[I]).Size.Mode = fsmRelative;
    AssertTrue('size still relative', Relative);
    AssertEquals('code moved into the style', 2, Doc.Paragraphs[0].Count);
    AssertEquals('one spaced', 12, TextState(0).SpaceBefore, 1e-9);
    AssertEquals('body not', 0, TextState(1).SpaceBefore, 1e-9);
    AssertEquals('two spaced too', 12, TextState(2).SpaceBefore, 1e-9);
    Ed.Undo;
    AssertEquals('style back', 2, H1.CodeCount);
    AssertEquals('code back', 3, Doc.Paragraphs[0].Count);
    AssertEquals('two not spaced', 0, TextState(2).SpaceBefore, 1e-9);
  finally
    Ed.Free;
  end;
end;

procedure TStyleTests.RenameAndResetAreUndoable;
var
  Ed: TEditor;
  H2: IParagraphStyle;
begin
  H2 := Doc.FindStyle(StyleHeading2);
  Doc.AppendText(Doc.Paragraphs[0], 'x');
  Ed := TEditor.Create(Doc);
  try
    Ed.RenameStyle(H2, 'Section');
    AssertU('renamed', 'Section', H2.Name);
    AssertTrue('found by name', Doc.FindStyleByName('SECTION') = H2);
    Ed.Undo;
    AssertU('name back', 'Heading 2', H2.Name);
    Ed.Redo;
    Ed.UpdateStyleFromParagraph(H2);
    AssertEquals('emptied: x has no codes', 0, H2.CodeCount);
    Ed.ResetStyle(H2);
    AssertU('reset name', 'Heading 2', H2.Name);
    AssertEquals('reset codes', 2, H2.CodeCount);
    Ed.Undo;
    AssertU('reset undone', 'Section', H2.Name);
  finally
    Ed.Free;
  end;
end;

procedure TStyleTests.DeleteStyleMakesBodyTextEverywhere;
var
  Ed: TEditor;
  St: IParagraphStyle;
  Content: TDocument;
  N: Integer;

  function HeaderContent: TDocument;
  var
    EI: Integer;
  begin
    Result := nil;
    for EI := 0 to Doc.Paragraphs[1].Count - 1 do
      if Doc.Paragraphs[1][EI].Kind = ikHeaderFooter then
        Result := THeaderFooterElement(Doc.Paragraphs[1][EI]).Content;
    AssertNotNull('header', Result);
  end;

begin
  Doc.AppendElement(Doc.Paragraphs[0], TToggleElement.Create(tgItalic, True));
  Doc.AppendText(Doc.Paragraphs[0], 'mine');
  Doc.AppendText(Doc.AppendParagraph, 'body');
  N := Doc.StyleCount;
  Ed := TEditor.Create(Doc);
  try
    Ed.SetCaret(0, 1, False);
    St := Ed.NewStyleFromParagraph('Mine');
    Content := NewContentDocument(Doc.Defaults);
    Content.ShareStyles(Doc);
    Content.AppendElement(Content.Paragraphs[0], TStyleElement.Create(St));
    Content.AppendText(Content.Paragraphs[0], 'head');
    Ed.SetCaret(1, 0, False);
    Ed.InsertCode(THeaderFooterElement.Create(hfHeaderA, hoEveryPage, Content));
    try
      Ed.DeleteStyle(Doc.FindStyle(StyleHeading1));
      Fail('a built-in style was deleted');
    except
      on EDocumentError do ;
    end;
    Ed.DeleteStyle(St);
    AssertEquals('unlisted', N, Doc.StyleCount);
    { The italic code carries on into "body", so it stayed. }
    AssertTrue('body text', Doc.Paragraphs[0][0].Kind = ikToggle);
    AssertEquals('no style code', 2, Doc.Paragraphs[0].Count);
    AssertEquals('header too', 1, HeaderContent.Paragraphs[0].Count);
    Ed.Undo;
    AssertEquals('listed again', N + 1, Doc.StyleCount);
    AssertTrue('style back', TStyleElement(Doc.Paragraphs[0][0]).Style = St);
    AssertTrue('in the header too', TStyleElement(HeaderContent.Paragraphs[0][0]).Style = St);
  finally
    Ed.Free;
  end;
end;

{ The state where the AText-th text element (0 first) of a paragraph starts. }
function StateAtText(D: TDocument; AParagraph, AText: Integer): TFormattingState;
var
  P: TParagraph;
  EI: Integer;
begin
  P := D.Paragraphs[AParagraph];
  EI := 0;
  while EI < P.Count do
  begin
    if P[EI].Kind = ikText then
    begin
      if AText = 0 then
        Break;
      Dec(AText);
    end;
    Inc(EI);
  end;
  Result := D.GetFormattingAt(DocPos(AParagraph, EI, 0));
end;

function StyleOfParagraph(D: TDocument; AParagraph: Integer): IParagraphStyle;
var
  P: TParagraph;
  EI: Integer;
begin
  Result := nil;
  P := D.Paragraphs[AParagraph];
  for EI := 0 to P.Count - 1 do
    if P[EI].Kind = ikStyle then
      Exit(TStyleElement(P[EI]).Style);
end;

function PartString(Parts: TPackageParts; const AName: string): string;
var
  M: TMemoryStream;
begin
  M := Parts.OpenPart(AName);
  try
    Result := '';
    SetLength(Result, M.Size);
    if M.Size > 0 then
      M.ReadBuffer(Result[1], M.Size);
  finally
    M.Free;
  end;
end;

{ Heading 1 with a plain word in it, body text, and a style of the user's. }
procedure TStyleTests.BuildExportSample;
var
  Mine: IParagraphStyle;
  Ital: TInlineElement;
begin
  Mine := TParagraphStyle.Create(Doc.NewStyleId, 'My Style');
  Ital := TToggleElement.Create(tgItalic, True);
  try
    Mine.SetCodes([Ital]);
  finally
    Ital.Free;
  end;
  Doc.AddStyle(Mine);
  Doc.AppendElement(Doc.Paragraphs[0], StyleCode(StyleHeading1));
  Doc.AppendText(Doc.Paragraphs[0], 'Head ');
  Doc.AppendElement(Doc.Paragraphs[0], TToggleElement.Create(tgBold, False));
  Doc.AppendText(Doc.Paragraphs[0], 'plain');
  Doc.AppendText(Doc.AppendParagraph, 'body');
  Doc.AppendElement(Doc.AppendParagraph, TStyleElement.Create(Mine));
  Doc.AppendText(Doc.Paragraphs[2], 'mine');
end;

procedure TStyleTests.CheckImported(B: TDocument; const AWhat: string);
var
  S: TFormattingState;
begin
  AssertEquals(AWhat + ': paragraphs', 3, B.ParagraphCount);
  AssertTrue(AWhat + ': heading style', StyleOfParagraph(B, 0) = B.FindStyle(StyleHeading1));
  S := StateAtText(B, 0, 0);
  AssertTrue(AWhat + ': heading bold', S.Bold);
  AssertEquals(AWhat + ': heading size', 18, EffectiveFontPoints(S, B.Defaults), 0.01);
  AssertFalse(AWhat + ': plain word', StateAtText(B, 0, 1).Bold);
  AssertTrue(AWhat + ': body has no style', StyleOfParagraph(B, 1) = nil);
  S := StateAtText(B, 1, 0);
  AssertFalse(AWhat + ': body not bold', S.Bold);
  AssertEquals(AWhat + ': body size', 12, EffectiveFontPoints(S, B.Defaults), 0.01);
  AssertNotNull(AWhat + ': user style', StyleOfParagraph(B, 2));
  AssertU(AWhat + ': its name', 'My Style', StyleOfParagraph(B, 2).Name);
  AssertFalse(AWhat + ': not built in', StyleOfParagraph(B, 2).Builtin);
  AssertTrue(AWhat + ': italic', StateAtText(B, 2, 0).Italic);
  { The style holds the italic, so the paragraph needs no code of its own. }
  AssertEquals(AWhat + ': style codes', 1, StyleOfParagraph(B, 2).CodeCount);
  AssertTrue(AWhat + ': the italic', StyleOfParagraph(B, 2).Codes[0].Kind = ikToggle);
  AssertEquals(AWhat + ': style code and text only', 2, B.Paragraphs[2].Count);
end;

procedure TStyleTests.WordKeepsTheStyles;
var
  Parts: TPackageParts;
  X, St: string;
  B: TDocument;
begin
  BuildExportSample;
  Parts := TPackageParts.Create;
  B := TDocument.Create;
  try
    BuildDocxParts(Doc, Parts);
    X := PartString(Parts, 'word/document.xml');
    St := PartString(Parts, 'word/styles.xml');
    AssertTrue('heading pStyle', Pos('<w:pStyle w:val="Heading1"/>', X) > 0);
    AssertTrue('user pStyle', Pos('<w:pStyle w:val="User1"/>', X) > 0);
    AssertTrue('bold off written out', Pos('<w:b w:val="0"/>', X) > 0);
    AssertTrue('Word name', Pos('<w:name w:val="heading 1"/>', St) > 0);
    AssertTrue('outline level', Pos('<w:outlineLvl w:val="0"/>', St) > 0);
    AssertTrue('custom style', Pos('w:customStyle="1" w:styleId="User1"><w:name w:val="My Style"/>', St) > 0);
    LoadDocumentFromDocxParts(B, Parts);
    CheckImported(B, 'docx');
  finally
    B.Free;
    Parts.Free;
  end;
end;

procedure TStyleTests.OdtKeepsTheStyles;
var
  Parts: TPackageParts;
  X, St: string;
  B: TDocument;
begin
  BuildExportSample;
  Parts := TPackageParts.Create;
  B := TDocument.Create;
  try
    BuildOdtParts(Doc, Parts);
    X := PartString(Parts, 'content.xml');
    St := PartString(Parts, 'styles.xml');
    AssertTrue('heading element', Pos('text:outline-level="1"', X) > 0);
    AssertTrue('heading parent', Pos('style:parent-style-name="Heading_20_1"', X) > 0);
    AssertTrue('user parent', Pos('style:parent-style-name="My_20_Style"', X) > 0);
    AssertTrue('LibreOffice name', Pos('style:name="Heading_20_1" style:display-name="Heading 1"', St) > 0);
    AssertTrue('outline level', Pos('style:default-outline-level="1"', St) > 0);
    LoadDocumentFromOdtParts(B, Parts);
    CheckImported(B, 'odt');
  finally
    B.Free;
    Parts.Free;
  end;
end;

initialization
  RegisterTest(TStyleTests);
end.
