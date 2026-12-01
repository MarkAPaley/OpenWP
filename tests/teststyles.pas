unit TestStyles;

{ Paragraph styles: a [STYLE] code applies its style's codes to the rest of
  its paragraph only (see Formatting.EndParagraph). }

{$I defines.inc}

interface

uses
  SysUtils, Classes, fpcunit, testregistry, DocumentTokens, Formatting,
  DocumentModel, ParagraphStyles, Serialization, DocPackage, Layout, Editor,
  TextFormat, TestHelpers, TestLayout;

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

initialization
  RegisterTest(TStyleTests);
end.
