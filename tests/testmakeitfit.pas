unit TestMakeItFit;

{ Tests for Make It Fit.  The fixed-width measurer of the layout tests is used:
  ten points per letter at 12pt, so the numbers are predictable. }

{$I defines.inc}

interface

uses
  SysUtils, Classes, fpcunit, testregistry, DocumentTokens, Formatting,
  DocumentModel, Layout, Editor, MakeFit, TestLayout;

type
  TMakeItFitTests = class(TTestCase)
  private
    Doc: TDocument;
    Ed: TEditor;
    M: TFixedMeasurer;
    procedure Fill(AParagraphs: Integer);
    function Opt(APages: Integer): TFitOptions;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure ShrinksToFewerPages;
    procedure AlreadyFitsChangesNothing;
    procedure ImpossibleChangesNothing;
    procedure OneUndoRestoresEverything;
    procedure AbsoluteSizeCodesScaleRelativeOnesFollowTheBase;
    procedure OnlyTheChosenThingsChange;
    procedure NothingChosen;
    procedure EnlargingNeedsPermission;
    procedure EnlargingFillsButNotBeyond;
    procedure ValuesAreRounded;
    procedure MarginsKeepAHalfInch;
    procedure LineSpacingNeverBelowMinimum;
    procedure FactorsAtTheLimits;
    procedure CourtMinimumsHold;
    procedure ValueBelowMinimumIsKept;
    procedure MinimumsCanStopTheFit;
    procedure ReportListsTheChanges;
    procedure BadMinimumsAreRefused;
    procedure LegalFilingIsRefused;
    procedure MarkingALegalFilingIsOneUndoStep;
  end;

implementation

const
  Sentence = 'The quick brown fox jumps over the lazy dog and keeps running. ';

procedure TMakeItFitTests.SetUp;
begin
  Doc := TDocument.Create;
  Ed := TEditor.Create(Doc);
  M := TFixedMeasurer.Create;
end;

procedure TMakeItFitTests.TearDown;
begin
  M.Free;
  Ed.Free;
  Doc.Free;
end;

procedure TMakeItFitTests.Fill(AParagraphs: Integer);
var
  I: Integer;
  P: TParagraph;
begin
  for I := 1 to AParagraphs do
  begin
    if I = 1 then
      P := Doc.Paragraphs[0]
    else
      P := Doc.AppendParagraph;
    Doc.AppendText(P, Sentence + Sentence + Sentence + Sentence);
  end;
end;

function TMakeItFitTests.Opt(APages: Integer): TFitOptions;
begin
  Result := DefaultFitOptions(APages);
end;

procedure TMakeItFitTests.ShrinksToFewerPages;
var
  Before: Integer;
  R: TFitReport;
begin
  Fill(60);
  Before := PageCountOf(Doc, M);
  AssertTrue('needs several pages', Before >= 4);
  R := MakeItFit(Ed, M, Opt(Before - 1));
  AssertTrue('fitted', R.Outcome = foFitted);
  AssertEquals('before', Before, R.PagesBefore);
  AssertTrue('now fits', PageCountOf(Doc, M) <= Before - 1);
  AssertEquals('report matches', PageCountOf(Doc, M), R.PagesAfter);
  AssertTrue('font got smaller', Doc.Defaults.BaseFontSize < 12);
  AssertTrue('not by more than the limit', Doc.Defaults.BaseFontSize >= 8.4 - 0.05);
end;

procedure TMakeItFitTests.AlreadyFitsChangesNothing;
var
  Pages: Integer;
  R: TFitReport;
  D: TDocumentDefaults;
begin
  Fill(3);
  Pages := PageCountOf(Doc, M);
  D := Doc.Defaults;
  R := MakeItFit(Ed, M, Opt(Pages + 2));
  AssertTrue('already fits', R.Outcome = foAlreadyFits);
  AssertEquals('same font', D.BaseFontSize, Doc.Defaults.BaseFontSize, 0.0001);
  AssertFalse('no undo step', Ed.CanUndo);
end;

procedure TMakeItFitTests.ImpossibleChangesNothing;
var
  R: TFitReport;
begin
  Fill(80);
  R := MakeItFit(Ed, M, Opt(1));
  AssertTrue('cannot fit', R.Outcome = foCannotFit);
  AssertEquals('font unchanged', 12.0, Doc.Defaults.BaseFontSize, 0.0001);
  AssertFalse('no undo step', Ed.CanUndo);
  AssertTrue('message says why', Pos('limit', R.Message) > 0);
end;

procedure TMakeItFitTests.OneUndoRestoresEverything;
var
  P: TParagraph;
  Before, Pages: Integer;
  R: TFitReport;
  Paper: TPageSetup;
begin
  Fill(60);
  P := Doc.Paragraphs[0];
  Doc.InsertCode(Doc.SlotToPosition(0, 0), TFontSizeElement.Create(AbsoluteSize(14)));
  Doc.InsertCode(Doc.SlotToPosition(0, 0), TSpacingElement.Create(0, 6, 1.5));
  Paper := LetterPage;
  Doc.InsertCode(Doc.SlotToPosition(0, 0), TPageSetupElement.Create(Paper));
  Pages := PageCountOf(Doc, M);
  Before := Pages;
  R := MakeItFit(Ed, M, Opt(Pages - 2));
  AssertTrue('fitted', R.Outcome = foFitted);
  AssertTrue('undoable', Ed.CanUndo);
  Ed.Undo;
  AssertFalse('a single step', Ed.CanUndo);
  AssertEquals('pages as before', Before, PageCountOf(Doc, M));
  AssertEquals('base size', 12.0, Doc.Defaults.BaseFontSize, 0.0001);
  AssertEquals('size code', 14.0, TFontSizeElement(P[2]).Size.Value, 0.0001);
  AssertEquals('spacing code', 1.5, TSpacingElement(P[1]).Line, 0.0001);
  AssertEquals('margin', Paper.MarginLeft, TPageSetupElement(P[0]).Setup.MarginLeft, 0.0001);
end;

procedure TMakeItFitTests.AbsoluteSizeCodesScaleRelativeOnesFollowTheBase;
var
  P: TParagraph;
  R: TFitReport;
  I: Integer;
  AbsCode, RelCode: TFontSizeElement;
begin
  Fill(60);
  Doc.InsertCode(Doc.SlotToPosition(0, 0), TFontSizeElement.Create(RelativeSize(150)));
  Doc.InsertCode(Doc.SlotToPosition(1, 0), TFontSizeElement.Create(AbsoluteSize(20)));
  R := MakeItFit(Ed, M, Opt(PageCountOf(Doc, M) - 1));
  AssertTrue('fitted', R.Outcome = foFitted);
  AbsCode := nil;
  RelCode := nil;
  for I := 0 to Doc.Paragraphs[0].Count - 1 do
    if Doc.Paragraphs[0][I].Kind = ikFontSize then
      RelCode := TFontSizeElement(Doc.Paragraphs[0][I]);
  P := Doc.Paragraphs[1];
  for I := 0 to P.Count - 1 do
    if P[I].Kind = ikFontSize then
      AbsCode := TFontSizeElement(P[I]);
  AssertTrue(Assigned(RelCode) and Assigned(AbsCode));
  AssertEquals('relative stays 150%', 150.0, RelCode.Size.Value, 0.0001);
  AssertTrue('absolute is smaller', AbsCode.Size.Value < 20);
  AssertEquals('same factor as the base',
    Doc.Defaults.BaseFontSize / 12.0, AbsCode.Size.Value / 20.0, 0.01);
end;

procedure TMakeItFitTests.OnlyTheChosenThingsChange;
var
  O: TFitOptions;
  R: TFitReport;
  D0: TDocumentDefaults;
begin
  Fill(60);
  D0 := Doc.Defaults;
  O := Opt(PageCountOf(Doc, M) - 1);
  O.FontSize := False;
  O.LineSpacing := False;
  O.TopBottomMargins := False;
  R := MakeItFit(Ed, M, O);
  AssertTrue('fitted by the side margins alone', R.Outcome in [foFitted, foCannotFit]);
  AssertEquals('font', D0.BaseFontSize, Doc.Defaults.BaseFontSize, 0.0001);
  AssertEquals('line', D0.LineSpacing, Doc.Defaults.LineSpacing, 0.0001);
  AssertEquals('top', D0.PageSetup.MarginTop, Doc.Defaults.PageSetup.MarginTop, 0.0001);
  if R.Outcome = foFitted then
    AssertTrue('sides narrower', Doc.Defaults.PageSetup.MarginLeft < D0.PageSetup.MarginLeft);
end;

procedure TMakeItFitTests.NothingChosen;
var
  O: TFitOptions;
begin
  Fill(10);
  O := Opt(1);
  O.FontSize := False;
  O.LineSpacing := False;
  O.SideMargins := False;
  O.TopBottomMargins := False;
  AssertTrue(MakeItFit(Ed, M, O).Outcome = foNothingChosen);
end;

procedure TMakeItFitTests.EnlargingNeedsPermission;
var
  O: TFitOptions;
begin
  Fill(8);
  O := Opt(PageCountOf(Doc, M) + 1);
  AssertTrue(MakeItFit(Ed, M, O).Outcome = foAlreadyFits);
  AssertEquals(12.0, Doc.Defaults.BaseFontSize, 0.0001);
end;

procedure TMakeItFitTests.EnlargingFillsButNotBeyond;
var
  O: TFitOptions;
  R: TFitReport;
  Pages: Integer;
begin
  Fill(8);
  Pages := PageCountOf(Doc, M);
  O := Opt(Pages + 1);
  O.AllowEnlarge := True;
  R := MakeItFit(Ed, M, O);
  AssertTrue('fitted', R.Outcome = foFitted);
  AssertTrue('larger', Doc.Defaults.BaseFontSize > 12);
  AssertTrue('never above the limit', Doc.Defaults.BaseFontSize <= 15.7);
  AssertTrue('within the pages', PageCountOf(Doc, M) <= Pages + 1);
end;

procedure TMakeItFitTests.ValuesAreRounded;
var
  R: TFitReport;
  V: Double;
begin
  Fill(60);
  R := MakeItFit(Ed, M, Opt(PageCountOf(Doc, M) - 1));
  AssertTrue(R.Outcome = foFitted);
  V := Doc.Defaults.BaseFontSize * 10;
  AssertEquals('tenths of a point', Round(V), V, 0.0001);
  V := Doc.Defaults.LineSpacing * 100;
  AssertEquals('hundredths of a line', Round(V), V, 0.0001);
end;

procedure TMakeItFitTests.MarginsKeepAHalfInch;
var
  R: TFitReport;
begin
  Fill(100);
  R := MakeItFit(Ed, M, Opt(PageCountOf(Doc, M) - 1));
  AssertTrue(R.Outcome = foFitted);
  AssertTrue('left', Doc.Defaults.PageSetup.MarginLeft >= 36 - 0.01);
  AssertTrue('top', Doc.Defaults.PageSetup.MarginTop >= 36 - 0.01);
end;

procedure TMakeItFitTests.LineSpacingNeverBelowMinimum;
var
  R: TFitReport;
begin
  Fill(100);
  R := MakeItFit(Ed, M, Opt(PageCountOf(Doc, M) - 1));
  AssertTrue(R.Outcome = foFitted);
  AssertTrue(Doc.Defaults.LineSpacing >= 0.9 - 0.0001);
end;

procedure TMakeItFitTests.FactorsAtTheLimits;
begin
  AssertEquals(1.0, FontFactor(0), 0.0001);
  AssertEquals(0.7, FontFactor(1), 0.0001);
  AssertEquals(1.3, FontFactor(-1), 0.0001);
  AssertEquals(0.9, SpacingFactor(1), 0.0001);
  AssertEquals(0.6, MarginFactor(1), 0.0001);
  AssertEquals(1.4, MarginFactor(-1), 0.0001);
end;

{ A double-spaced filing in 14 point with 1.25" margins, shrunk with a court's
  minimums of 12 point, double spacing and inch margins. }
procedure TMakeItFitTests.CourtMinimumsHold;
var
  D: TDocumentDefaults;
  O: TFitOptions;
  R: TFitReport;
begin
  D := Doc.Defaults;
  D.BaseFontSize := 14;
  D.LineSpacing := 2;
  D.PageSetup.MarginLeft := 90;
  D.PageSetup.MarginRight := 90;
  D.PageSetup.MarginTop := 90;
  D.PageSetup.MarginBottom := 90;
  Doc.Defaults := D;
  Fill(60);
  O := Opt(PageCountOf(Doc, M) - 1);
  O.MinFontSize := 12;
  O.MinLineSpacing := 2;
  O.MinMargin := 72;
  R := MakeItFit(Ed, M, O);
  AssertTrue('fitted', R.Outcome = foFitted);
  AssertTrue('font not below 12', Doc.Defaults.BaseFontSize >= 12 - 0.0001);
  AssertEquals('still double-spaced', 2.0, Doc.Defaults.LineSpacing, 0.0001);
  AssertTrue('left not below an inch', Doc.Defaults.PageSetup.MarginLeft >= 72 - 0.0001);
  AssertTrue('top not below an inch', Doc.Defaults.PageSetup.MarginTop >= 72 - 0.0001);
end;

procedure TMakeItFitTests.ValueBelowMinimumIsKept;
var
  O: TFitOptions;
  R: TFitReport;
  I: Integer;
  Code: TFontSizeElement;
begin
  Fill(60);
  Doc.InsertCode(Doc.SlotToPosition(1, 0), TFontSizeElement.Create(AbsoluteSize(10)));
  O := Opt(PageCountOf(Doc, M) - 1);
  O.MinFontSize := 11;
  R := MakeItFit(Ed, M, O);
  AssertTrue('fitted', R.Outcome = foFitted);
  Code := nil;
  for I := 0 to Doc.Paragraphs[1].Count - 1 do
    if Doc.Paragraphs[1][I].Kind = ikFontSize then
      Code := TFontSizeElement(Doc.Paragraphs[1][I]);
  AssertTrue(Assigned(Code));
  AssertEquals('10 point stays, not raised to 11', 10.0, Code.Size.Value, 0.0001);
  AssertTrue('base not below 11', Doc.Defaults.BaseFontSize >= 11 - 0.0001);
end;

procedure TMakeItFitTests.MinimumsCanStopTheFit;
var
  O: TFitOptions;
  R: TFitReport;
begin
  Fill(60);
  O := Opt(PageCountOf(Doc, M) - 1);
  O.MinFontSize := 12;
  O.MinLineSpacing := 1;
  O.MinMargin := 72;
  R := MakeItFit(Ed, M, O);
  AssertTrue('nothing may shrink', R.Outcome = foCannotFit);
  AssertEquals('font unchanged', 12.0, Doc.Defaults.BaseFontSize, 0.0001);
  AssertFalse('no undo step', Ed.CanUndo);
end;

procedure TMakeItFitTests.ReportListsTheChanges;
var
  D: TDocumentDefaults;
  O: TFitOptions;
  R: TFitReport;
begin
  D := Doc.Defaults;
  D.LineSpacing := 2;
  Doc.Defaults := D;
  Fill(60);
  O := Opt(PageCountOf(Doc, M) - 1);
  O.MinLineSpacing := 2;
  O.TopBottomMargins := False;
  R := MakeItFit(Ed, M, O);
  AssertTrue('fitted', R.Outcome = foFitted);
  AssertTrue('font change listed: ' + R.Changes,
    Pos(string(UTF8Encode('Font size: 12 pt → ' + FormatNumber(Doc.Defaults.BaseFontSize) + ' pt')),
    R.Changes) > 0);
  AssertTrue('spacing unchanged: ' + R.Changes, Pos('Line spacing: 2 (unchanged)', R.Changes) > 0);
  AssertTrue('side margins listed', Pos('Left and right margins: 1"', R.Changes) > 0);
  AssertEquals('top and bottom not chosen, not listed', 0, Pos('Top and bottom', R.Changes));
  AssertTrue('in the message', Pos(R.Changes, R.Message) > 0);
end;

procedure TMakeItFitTests.BadMinimumsAreRefused;
var
  O: TFitOptions;
begin
  Fill(60);
  O := Opt(1);
  O.MinFontSize := 2;
  AssertTrue('font', MakeItFit(Ed, M, O).Outcome = foBadMinimums);
  O := Opt(1);
  O.MinLineSpacing := 0;
  AssertTrue('line', MakeItFit(Ed, M, O).Outcome = foBadMinimums);
  O := Opt(1);
  O.MinMargin := -1;
  AssertTrue('margin', MakeItFit(Ed, M, O).Outcome = foBadMinimums);
  AssertEquals('defaults are fine', '', CheckFitMinimums(Opt(1)));
end;

{ Court rules may fix more than minimums can keep, so nothing is changed. }
procedure TMakeItFitTests.LegalFilingIsRefused;
var
  Before: TDocument;
  O: TFitOptions;
  R: TFitReport;
begin
  Fill(60);
  AssertEquals('allowed before', '', FitRefusal(Doc));
  Ed.SetDocumentSettings('Motion', True, psArabic, psLowerRoman);
  AssertTrue('refusal given', FitRefusal(Doc) <> '');
  Before := CopyDocument(Doc);
  try
    O := Opt(1);
    O.AllowEnlarge := True;
    R := MakeItFit(Ed, M, O);
    AssertTrue('refused', R.Outcome = foLegalFiling);
    AssertEquals('message', FitRefusal(Doc), R.Message);
    AssertTrue('nothing changed', DocumentsEqual(Before, Doc));
  finally
    Before.Free;
  end;
  Ed.SetDocumentSettings('Motion', False, psArabic, psLowerRoman);
  AssertTrue('allowed again', MakeItFit(Ed, M, Opt(1)).Outcome <> foLegalFiling);
end;

procedure TMakeItFitTests.MarkingALegalFilingIsOneUndoStep;
begin
  Doc.Title := 'Draft';
  Ed.SetDocumentSettings('Motion to Dismiss', True, psArabic, psLowerRoman);
  AssertTrue('marked', Doc.LegalFiling);
  AssertEquals('title', 'Motion to Dismiss', string(UTF8Encode(Doc.Title)));
  Ed.Undo;
  AssertFalse('undone', Doc.LegalFiling);
  AssertEquals('title undone', 'Draft', string(UTF8Encode(Doc.Title)));
  Ed.Redo;
  AssertTrue('redone', Doc.LegalFiling);
  AssertEquals('title redone', 'Motion to Dismiss', string(UTF8Encode(Doc.Title)));
end;

initialization
  RegisterTest(TMakeItFitTests);

end.
