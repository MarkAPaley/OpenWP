unit MakeFit;

{ Make It Fit, after WordPerfect: shrinks (or, when allowed, enlarges) the
  text so that the document takes a chosen number of pages.

  What may be adjusted is chosen with the options: the font size, the line
  spacing, the left and right margins and the top and bottom margins.  All the
  chosen things change together by one amount T:

      T = 0     the document as it is
      T = 1     the most it will shrink: font size x 0.70, line spacing x 0.90,
                margins x 0.60, each never below its chosen minimum (by
                default 4 points, 0.9 and half an inch) unless it already was
      T = -1    the most it will grow (only when enlarging is allowed): font
                size x 1.30, line spacing x 1.10, margins x 1.40

  The smallest amount that gives the page count is found by bisection, with the
  real page layout measuring every candidate, so what is reported is what the
  printed document gets.  The change is then made as one undo step: the base
  font size, line spacing and page setup of the document defaults, and every
  size, line spacing and page setup code already in the text, are replaced.
  Relative sizes (150%) follow the base size.  Values are rounded to a tenth of
  a point, a hundredth of a line and a hundredth of an inch.

  The minimums are there for documents with rules to keep, such as court
  filings that must be double-spaced in 12 point type with inch margins.  The
  report lists every value that changed, old and new, so the result can be
  checked against such rules.

  A document marked as a legal filing (File > Document settings) is refused
  outright: some courts fix not only double spacing but the font, the font
  size, the margins and even the word count, and minimums cannot keep all of
  that.  Labels and envelopes are refused too.

  Not touched: pictures, paragraph spacing, indents and tab stops. }

{$I defines.inc}

interface

uses
  SysUtils, Classes, DocumentTokens, Formatting, DocumentModel, Layout, Editor;

type
  TFitOptions = record
    Pages: Integer;             { the number of pages wanted }
    FontSize: Boolean;
    LineSpacing: Boolean;
    SideMargins: Boolean;       { left and right }
    TopBottomMargins: Boolean;
    AllowEnlarge: Boolean;      { grow the text to fill the pages when it is short }
    { Shrinking never goes below these, unless a value already was lower. }
    MinFontSize: Double;        { points, at least MinFontPoints }
    MinLineSpacing: Double;     { lines, above zero }
    MinMargin: Double;          { points, not negative }
  end;

  TFitOutcome = (
    foFitted,          { the document was changed }
    foAlreadyFits,     { nothing to do }
    foCannotFit,       { even the limits do not give that many pages }
    foNothingChosen,   { no adjustment was selected }
    foNotAvailable,    { labels and envelopes }
    foLegalFiling,     { the document is marked as a legal filing }
    foBadMinimums      { a minimum is out of range, see CheckFitMinimums }
  );

  TFitReport = record
    Outcome: TFitOutcome;
    PagesBefore, PagesAfter: Integer;
    Amount: Double;              { T, see above }
    Message: string;             { includes Changes when fitted }
    Changes: string;             { one line per kind: "Font size: 12 -> 11.2 pt" }
  end;

const
  MinFontPoints = 4.0;           { the smallest minimum font size allowed }
  DefaultMinFontSize = 4.0;
  DefaultMinLineSpacing = 0.9;
  DefaultMinMargin = 36.0;       { half an inch }

function DefaultFitOptions(APages: Integer): TFitOptions;

{ Why Make It Fit cannot be used on ADoc at all (a legal filing, labels or an
  envelope), or an empty string when it can. }
function FitRefusal(ADoc: TDocument): string;

{ An empty string when the minimums are usable, else what is wrong. }
function CheckFitMinimums(const AOptions: TFitOptions): string;

{ Pages the document takes when measured with AMeasurer (as the PDF does). }
function PageCountOf(ADoc: TDocument; AMeasurer: TTextMeasurer): Integer;

{ The factor for the font size, the line spacing and the margins at amount T.
  Public for tests. }
function FontFactor(T: Double): Double;
function SpacingFactor(T: Double): Double;
function MarginFactor(T: Double): Double;

{ Finds and applies the adjustment.  The measurer must measure like the output
  (the PDF measurer).  Raises nothing for "cannot fit"; look at the report. }
function MakeItFit(AEditor: TEditor; AMeasurer: TTextMeasurer;
  const AOptions: TFitOptions): TFitReport;

implementation

const
  MaxShrinkFont = 0.30;        { font x 0.70 at T = 1, x 1.30 at T = -1 }
  MaxShrinkSpacing = 0.10;
  MaxShrinkMargin = 0.40;
  BisectionSteps = 16;
  MaxListed = 4;               { distinct changes listed per kind }

type
  TItemKind = (fkSize, fkLine, fkPaper);

  TFitItem = record
    Paragraph, Index: Integer;
    Kind: TItemKind;
    Size: TFontSize;
    Line: Double;
    Setup: TPageSetup;
  end;

  TFitState = class
  private
    FDoc: TDocument;
    FOptions: TFitOptions;
    FDefaults: TDocumentDefaults;
    FItems: array of TFitItem;
    FCount: Integer;
    procedure Add(const AItem: TFitItem);
    procedure Collect;
  public
    constructor Create(ADoc: TDocument; const AOptions: TFitOptions);
    { Writes the values for amount T straight into the document (no undo, for
      measuring only). }
    procedure Apply(T: Double);
    { Puts every original value back. }
    procedure Restore;
    function NewDefaults(T: Double): TDocumentDefaults;
    function NewSize(const AItem: TFitItem; T: Double): TFontSize;
    function NewLine(const AItem: TFitItem; T: Double): Double;
    function NewSetup(const ASetup: TPageSetup; T: Double): TPageSetup;
    function Changes: Boolean;
    { What amount T changes, one line per chosen kind (see TFitReport). }
    function Describe(T: Double): string;
  end;

function DefaultFitOptions(APages: Integer): TFitOptions;
begin
  Result.Pages := APages;
  Result.FontSize := True;
  Result.LineSpacing := True;
  Result.SideMargins := True;
  Result.TopBottomMargins := True;
  Result.AllowEnlarge := False;
  Result.MinFontSize := DefaultMinFontSize;
  Result.MinLineSpacing := DefaultMinLineSpacing;
  Result.MinMargin := DefaultMinMargin;
end;

function CheckFitMinimums(const AOptions: TFitOptions): string;
begin
  Result := '';
  if (AOptions.MinFontSize < MinFontPoints) or (AOptions.MinFontSize > 200) then
    Result := 'The smallest font size must be between 4 and 200 points.'
  else if (AOptions.MinLineSpacing <= 0) or (AOptions.MinLineSpacing > 10) then
    Result := 'The smallest line spacing must be above 0 and at most 10.'
  else if (AOptions.MinMargin < 0) or (AOptions.MinMargin > 6 * 72) then
    Result := 'The smallest margin must be between 0 and 6 inches.';
end;

{ The floor for a value when shrinking: the minimum, or the value itself when
  it already was lower.  Shrinking never makes anything larger. }
function Floored(AScaled, AOriginal, AMinimum: Double): Double;
begin
  Result := AScaled;
  if AOriginal < AMinimum then
    AMinimum := AOriginal;
  if Result < AMinimum then
    Result := AMinimum;
  if Result > AOriginal then
    Result := AOriginal;
end;

function FontFactor(T: Double): Double;
begin
  Result := 1 - MaxShrinkFont * T;
end;

function SpacingFactor(T: Double): Double;
begin
  Result := 1 - MaxShrinkSpacing * T;
end;

function MarginFactor(T: Double): Double;
begin
  Result := 1 - MaxShrinkMargin * T;
end;

function Round1(V: Double): Double;
begin
  Result := Round(V * 10) / 10;
end;

function Round2(V: Double): Double;
begin
  Result := Round(V * 100) / 100;
end;

function PageCountOf(ADoc: TDocument; AMeasurer: TTextMeasurer): Integer;
var
  L: TDocumentLayout;
begin
  L := TDocumentLayout.Create(ADoc, AMeasurer, 0, 0);
  try
    L.UsePageSetup := True;
    L.UnitsPerPoint := 1;
    L.Build;
    Result := L.PageCount;
    if Result < 1 then
      Result := 1;
  finally
    L.Free;
  end;
end;

{ ---- TFitState ---- }

constructor TFitState.Create(ADoc: TDocument; const AOptions: TFitOptions);
begin
  inherited Create;
  FDoc := ADoc;
  FOptions := AOptions;
  FDefaults := ADoc.Defaults;
  Collect;
end;

procedure TFitState.Add(const AItem: TFitItem);
begin
  if FCount = Length(FItems) then
    SetLength(FItems, FCount * 2 + 16);
  FItems[FCount] := AItem;
  Inc(FCount);
end;

procedure TFitState.Collect;
var
  PI, EI: Integer;
  P: TParagraph;
  E: TInlineElement;
  Item: TFitItem;
begin
  for PI := 0 to FDoc.ParagraphCount - 1 do
  begin
    P := FDoc.Paragraphs[PI];
    for EI := 0 to P.Count - 1 do
    begin
      E := P[EI];
      Item.Paragraph := PI;
      Item.Index := EI;
      case E.Kind of
        ikFontSize:
          if FOptions.FontSize and (TFontSizeElement(E).Size.Mode = fsmAbsolute) then
          begin
            Item.Kind := fkSize;
            Item.Size := TFontSizeElement(E).Size;
            Add(Item);
          end;
        ikSpacing:
          if FOptions.LineSpacing then
          begin
            Item.Kind := fkLine;
            Item.Line := TSpacingElement(E).Line;
            Add(Item);
          end;
        ikPageSetup:
          if FOptions.SideMargins or FOptions.TopBottomMargins then
          begin
            Item.Kind := fkPaper;
            Item.Setup := TPageSetupElement(E).Setup;
            Add(Item);
          end;
      else
        ;  { other codes play no part in Make It Fit }
      end;
    end;
  end;
end;

function ScaleFont(V, T, AMinimum: Double): Double;
begin
  Result := Round1(V * FontFactor(T));
  if T > 0 then
    Result := Floored(Result, V, AMinimum);
end;

function ScaleLine(V, T, AMinimum: Double): Double;
begin
  Result := Round2(V * SpacingFactor(T));
  if T > 0 then
    Result := Floored(Result, V, AMinimum);
end;

function ScaleMargin(M, T, AMinimum: Double): Double;
begin
  Result := Round(M * MarginFactor(T) / 72 * 100) / 100 * 72;   { hundredths of an inch }
  if T > 0 then
    Result := Floored(Result, M, AMinimum);
end;

function TFitState.NewSize(const AItem: TFitItem; T: Double): TFontSize;
begin
  Result := AItem.Size;
  Result.Value := ScaleFont(AItem.Size.Value, T, FOptions.MinFontSize);
end;

function TFitState.NewLine(const AItem: TFitItem; T: Double): Double;
begin
  Result := ScaleLine(AItem.Line, T, FOptions.MinLineSpacing);
end;

function TFitState.NewSetup(const ASetup: TPageSetup; T: Double): TPageSetup;
begin
  Result := ASetup;
  if FOptions.SideMargins then
  begin
    Result.MarginLeft := ScaleMargin(ASetup.MarginLeft, T, FOptions.MinMargin);
    Result.MarginRight := ScaleMargin(ASetup.MarginRight, T, FOptions.MinMargin);
  end;
  if FOptions.TopBottomMargins then
  begin
    Result.MarginTop := ScaleMargin(ASetup.MarginTop, T, FOptions.MinMargin);
    Result.MarginBottom := ScaleMargin(ASetup.MarginBottom, T, FOptions.MinMargin);
  end;
  { Enlarging could leave no room for text: keep the original then. }
  if not PageSetupValid(Result) then
    Result := ASetup;
end;

function TFitState.NewDefaults(T: Double): TDocumentDefaults;
begin
  Result := FDefaults;
  if FOptions.FontSize then
    Result.BaseFontSize := ScaleFont(FDefaults.BaseFontSize, T, FOptions.MinFontSize);
  if FOptions.LineSpacing then
    Result.LineSpacing := ScaleLine(FDefaults.LineSpacing, T, FOptions.MinLineSpacing);
  if FOptions.SideMargins or FOptions.TopBottomMargins then
    Result.PageSetup := NewSetup(FDefaults.PageSetup, T);
end;

procedure TFitState.Apply(T: Double);
var
  I: Integer;
  E: TInlineElement;
begin
  FDoc.Defaults := NewDefaults(T);
  for I := 0 to FCount - 1 do
  begin
    E := FDoc.Paragraphs[FItems[I].Paragraph][FItems[I].Index];
    case FItems[I].Kind of
      fkSize: TFontSizeElement(E).Size := NewSize(FItems[I], T);
      fkLine: TSpacingElement(E).Line := NewLine(FItems[I], T);
      fkPaper: TPageSetupElement(E).Setup := NewSetup(FItems[I].Setup, T);
    end;
  end;
end;

procedure TFitState.Restore;
var
  I: Integer;
  E: TInlineElement;
begin
  FDoc.Defaults := FDefaults;
  for I := 0 to FCount - 1 do
  begin
    E := FDoc.Paragraphs[FItems[I].Paragraph][FItems[I].Index];
    case FItems[I].Kind of
      fkSize: TFontSizeElement(E).Size := FItems[I].Size;
      fkLine: TSpacingElement(E).Line := FItems[I].Line;
      fkPaper: TPageSetupElement(E).Setup := FItems[I].Setup;
    end;
  end;
end;

function TFitState.Changes: Boolean;
begin
  Result := FOptions.FontSize or FOptions.LineSpacing or FOptions.SideMargins or
    FOptions.TopBottomMargins;
end;

{ ---- the report ---- }

type
  { The distinct old -> new pairs of one kind of value, in order of first
    appearance. }
  TPairList = record
    Old, New: array of Double;
    Count: Integer;
  end;

procedure AddPair(var AList: TPairList; AOld, ANew: Double);
var
  I: Integer;
begin
  for I := 0 to AList.Count - 1 do
    if (Abs(AList.Old[I] - AOld) < 1e-6) and (Abs(AList.New[I] - ANew) < 1e-6) then
      Exit;
  if AList.Count = Length(AList.Old) then
  begin
    SetLength(AList.Old, AList.Count * 2 + 4);
    SetLength(AList.New, AList.Count * 2 + 4);
  end;
  AList.Old[AList.Count] := AOld;
  AList.New[AList.Count] := ANew;
  Inc(AList.Count);
end;

const
  Arrow: UnicodeString = ' → ';

type
  TValueText = function(V: Double): string;

function PointsText(V: Double): string;
begin
  Result := string(FormatNumber(Round1(V))) + ' pt';
end;

function LinesText(V: Double): string;
begin
  Result := string(FormatNumber(Round2(V)));
end;

function InchesText(V: Double): string;
begin
  Result := string(FormatNumber(Round2(V / 72))) + '"';
end;

{ "Font size: 12 pt → 11.2 pt, 18 pt → 16.8 pt"; values that stay the same
  are shown once, with "(unchanged)" when nothing of that kind changed. }
function PairLine(const ACaption: string; const AList: TPairList;
  AText: TValueText): string;
var
  I: Integer;
  Any: Boolean;
begin
  Result := '';
  if AList.Count = 0 then
    Exit;
  Any := False;
  for I := 0 to AList.Count - 1 do
    if Abs(AList.Old[I] - AList.New[I]) >= 1e-6 then
      Any := True;
  Result := ACaption + ': ';
  for I := 0 to AList.Count - 1 do
  begin
    if I = MaxListed then
    begin
      Result := Result + ', and others';
      Break;
    end;
    if I > 0 then
      Result := Result + ', ';
    if Abs(AList.Old[I] - AList.New[I]) < 1e-6 then
      Result := Result + AText(AList.Old[I])
    else
      Result := Result + AText(AList.Old[I]) + string(UTF8Encode(Arrow)) +
        AText(AList.New[I]);
  end;
  if not Any then
    Result := Result + ' (unchanged)';
  Result := Result + LineEnding;
end;

function TFitState.Describe(T: Double): string;
var
  Fonts, Lines, Sides, Ends: TPairList;
  D: TDocumentDefaults;
  I: Integer;

  procedure AddSetup(const AOld, ANew: TPageSetup);
  begin
    if FOptions.SideMargins then
    begin
      AddPair(Sides, AOld.MarginLeft, ANew.MarginLeft);
      AddPair(Sides, AOld.MarginRight, ANew.MarginRight);
    end;
    if FOptions.TopBottomMargins then
    begin
      AddPair(Ends, AOld.MarginTop, ANew.MarginTop);
      AddPair(Ends, AOld.MarginBottom, ANew.MarginBottom);
    end;
  end;

begin
  Fonts := Default(TPairList);
  Lines := Default(TPairList);
  Sides := Default(TPairList);
  Ends := Default(TPairList);
  D := NewDefaults(T);
  if FOptions.FontSize then
    AddPair(Fonts, FDefaults.BaseFontSize, D.BaseFontSize);
  if FOptions.LineSpacing then
    AddPair(Lines, FDefaults.LineSpacing, D.LineSpacing);
  if FOptions.SideMargins or FOptions.TopBottomMargins then
    AddSetup(FDefaults.PageSetup, D.PageSetup);
  for I := 0 to FCount - 1 do
    case FItems[I].Kind of
      fkSize: AddPair(Fonts, FItems[I].Size.Value, NewSize(FItems[I], T).Value);
      fkLine: AddPair(Lines, FItems[I].Line, NewLine(FItems[I], T));
      fkPaper: AddSetup(FItems[I].Setup, NewSetup(FItems[I].Setup, T));
    end;
  Result := PairLine('Font size', Fonts, @PointsText) +
    PairLine('Line spacing', Lines, @LinesText) +
    PairLine('Left and right margins', Sides, @InchesText) +
    PairLine('Top and bottom margins', Ends, @InchesText);
  Result := TrimRight(Result);
end;

{ ---- the search ---- }

function PagesAt(AState: TFitState; ADoc: TDocument; AMeasurer: TTextMeasurer;
  T: Double): Integer;
begin
  AState.Apply(T);
  try
    Result := PageCountOf(ADoc, AMeasurer);
  finally
    AState.Restore;
  end;
end;

function Plural(N: Integer): string;
begin
  if N = 1 then
    Result := '1 page'
  else
    Result := IntToStr(N) + ' pages';
end;

function FitRefusal(ADoc: TDocument): string;
begin
  if ADoc.LegalFiling then
    Result := 'Make It Fit is turned off for legal filings, whose court rules ' +
      'may fix the font, the font size, the line spacing, the margins and ' +
      'the word count.' + LineEnding + LineEnding +
      'To use it anyway, clear "Legal filing" in File > Document settings.'
  else if ADoc.Sheet.Active then
    Result := 'Make It Fit is not available for labels and envelopes.'
  else
    Result := '';
end;

function MakeItFit(AEditor: TEditor; AMeasurer: TTextMeasurer;
  const AOptions: TFitOptions): TFitReport;
var
  Doc: TDocument;
  State: TFitState;
  Lo, Hi, Mid, T: Double;
  I, Pages, Limit: Integer;
  Shrinking: Boolean;
  PI, EI: Integer;
  Item: TFitItem;
begin
  Doc := AEditor.Document;
  Result.Outcome := foAlreadyFits;
  Result.Amount := 0;
  Result.Message := '';
  Result.Changes := '';
  Result.PagesBefore := 0;
  Result.PagesAfter := 0;

  Result.Message := FitRefusal(Doc);
  if Result.Message <> '' then
  begin
    if Doc.LegalFiling then
      Result.Outcome := foLegalFiling
    else
      Result.Outcome := foNotAvailable;
    Exit;
  end;
  Result.Message := CheckFitMinimums(AOptions);
  if Result.Message <> '' then
  begin
    Result.Outcome := foBadMinimums;
    Exit;
  end;
  State := TFitState.Create(Doc, AOptions);
  try
    if not State.Changes then
    begin
      Result.Outcome := foNothingChosen;
      Result.Message := 'Choose at least one thing to adjust.';
      Exit;
    end;
    Result.PagesBefore := PageCountOf(Doc, AMeasurer);
    Result.PagesAfter := Result.PagesBefore;
    Shrinking := AOptions.Pages < Result.PagesBefore;
    if (not Shrinking) and not AOptions.AllowEnlarge then
    begin
      Result.Message := 'The document already fits in ' + Plural(AOptions.Pages) +
        ' (it takes ' + Plural(Result.PagesBefore) + ').';
      Exit;
    end;

    { Direction: +1 shrinks, -1 enlarges. }
    if Shrinking then
      Limit := 1
    else
      Limit := -1;
    Pages := PagesAt(State, Doc, AMeasurer, Limit);
    if Shrinking and (Pages > AOptions.Pages) then
    begin
      Result.Outcome := foCannotFit;
      Result.Amount := 1;
      Result.PagesAfter := Result.PagesBefore;
      Result.Message := 'Even with every chosen adjustment at its limit (or its ' +
        'minimum) the document still needs ' + Plural(Pages) + ', not ' +
        Plural(AOptions.Pages) + '.';
      Exit;
    end;

    { Bisection on the distance from the original, 0..1.  Shrinking looks for
      the smallest distance that fits; enlarging for the largest that still
      fits. }
    if Shrinking then
    begin
      Lo := 0;
      Hi := 1;
      for I := 1 to BisectionSteps do
      begin
        Mid := (Lo + Hi) / 2;
        if PagesAt(State, Doc, AMeasurer, Mid) <= AOptions.Pages then
          Hi := Mid
        else
          Lo := Mid;
      end;
      T := Hi;
    end
    else
    begin
      if Pages <= AOptions.Pages then
        T := -1                                    { the limit still fits }
      else
      begin
        Lo := 0;                                   { fits }
        Hi := 1;                                   { does not fit }
        for I := 1 to BisectionSteps do
        begin
          Mid := (Lo + Hi) / 2;
          if PagesAt(State, Doc, AMeasurer, -Mid) <= AOptions.Pages then
            Lo := Mid
          else
            Hi := Mid;
        end;
        T := -Lo;
      end;
      if T = 0 then
      begin
        Result.Message := 'The text cannot be enlarged without needing more than ' +
          Plural(AOptions.Pages) + '.';
        Exit;
      end;
    end;

    { Apply it as one undo step. }
    AEditor.BeginGroup('Make It Fit');
    try
      AEditor.SetDefaults(State.NewDefaults(T));
      { Last code first, so that no index changes under the ones still to do. }
      for I := State.FCount - 1 downto 0 do
      begin
        Item := State.FItems[I];
        PI := Item.Paragraph;
        EI := Item.Index;
        case Item.Kind of
          fkSize:
            AEditor.ReplaceCode(PI, EI, TFontSizeElement.Create(State.NewSize(Item, T)));
          fkLine:
            AEditor.ReplaceCode(PI, EI, TSpacingElement.Create(
              TSpacingElement(Doc.Paragraphs[PI][EI]).Before,
              TSpacingElement(Doc.Paragraphs[PI][EI]).After, State.NewLine(Item, T)));
          fkPaper:
            AEditor.ReplaceCode(PI, EI, TPageSetupElement.Create(State.NewSetup(Item.Setup, T)));
        end;
      end;
    finally
      AEditor.EndGroup;
    end;
    Result.Outcome := foFitted;
    Result.Amount := T;
    Result.Changes := State.Describe(T);
    Result.PagesAfter := PageCountOf(Doc, AMeasurer);
    if T > 0 then
      Result.Message := 'The document now takes ' + Plural(Result.PagesAfter) +
        ' (was ' + Plural(Result.PagesBefore) + ').'
    else
      Result.Message := 'The text was enlarged: the document now takes ' +
        Plural(Result.PagesAfter) + ' (was ' + Plural(Result.PagesBefore) + ').';
    if Result.Changes <> '' then
      Result.Message := Result.Message + LineEnding + LineEnding + Result.Changes;
  finally
    State.Free;
  end;
end;

end.
