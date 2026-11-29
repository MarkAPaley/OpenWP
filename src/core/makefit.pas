unit MakeFit;

{ Make It Fit, after WordPerfect: shrinks (or, when allowed, enlarges) the
  text so that the document takes a chosen number of pages.

  What may be adjusted is chosen with the options: the font size, the line
  spacing, the left and right margins and the top and bottom margins.  All the
  chosen things change together by one amount T:

      T = 0     the document as it is
      T = 1     the most it will shrink: font size x 0.70, line spacing x 0.90
                (never below 0.9), margins x 0.60 (never below half an inch
                unless they already were)
      T = -1    the most it will grow (only when enlarging is allowed): font
                size x 1.30, line spacing x 1.10, margins x 1.40

  The smallest amount that gives the page count is found by bisection, with the
  real page layout measuring every candidate, so what is reported is what the
  printed document gets.  The change is then made as one undo step: the base
  font size, line spacing and page setup of the document defaults, and every
  size, line spacing and page setup code already in the text, are replaced.
  Relative sizes (150%) follow the base size.  Values are rounded to a tenth of
  a point, a hundredth of a line and a hundredth of an inch.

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
  end;

  TFitOutcome = (
    foFitted,          { the document was changed }
    foAlreadyFits,     { nothing to do }
    foCannotFit,       { even the limits do not give that many pages }
    foNothingChosen,   { no adjustment was selected }
    foNotAvailable     { labels and envelopes }
  );

  TFitReport = record
    Outcome: TFitOutcome;
    PagesBefore, PagesAfter: Integer;
    Amount: Double;              { T, see above }
    Message: string;
  end;

function DefaultFitOptions(APages: Integer): TFitOptions;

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
  MinLineSpacing = 0.9;
  MinMargin = 36.0;            { half an inch }
  MinFontPoints = 4.0;
  BisectionSteps = 16;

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
  end;

function DefaultFitOptions(APages: Integer): TFitOptions;
begin
  Result.Pages := APages;
  Result.FontSize := True;
  Result.LineSpacing := True;
  Result.SideMargins := True;
  Result.TopBottomMargins := True;
  Result.AllowEnlarge := False;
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

function TFitState.NewSize(const AItem: TFitItem; T: Double): TFontSize;
begin
  Result := AItem.Size;
  Result.Value := Round1(AItem.Size.Value * FontFactor(T));
  if Result.Value < MinFontPoints then
    Result.Value := MinFontPoints;
end;

function TFitState.NewLine(const AItem: TFitItem; T: Double): Double;
begin
  Result := Round2(AItem.Line * SpacingFactor(T));
  { Shrinking never goes below the minimum, unless it was lower already. }
  if (T > 0) and (Result < MinLineSpacing) then
    Result := Round2(MinLineSpacing);
  if (T > 0) and (Result > AItem.Line) then
    Result := AItem.Line;
end;

function ScaleMargin(M, T: Double): Double;
begin
  Result := M * MarginFactor(T);
  if T > 0 then
  begin
    { Never below half an inch, unless the margin already was smaller. }
    if Result < MinMargin then
      Result := MinMargin;
    if Result > M then
      Result := M;
  end;
  Result := Round(Result / 72 * 100) / 100 * 72;     { hundredths of an inch }
end;

function TFitState.NewSetup(const ASetup: TPageSetup; T: Double): TPageSetup;
begin
  Result := ASetup;
  if FOptions.SideMargins then
  begin
    Result.MarginLeft := ScaleMargin(ASetup.MarginLeft, T);
    Result.MarginRight := ScaleMargin(ASetup.MarginRight, T);
  end;
  if FOptions.TopBottomMargins then
  begin
    Result.MarginTop := ScaleMargin(ASetup.MarginTop, T);
    Result.MarginBottom := ScaleMargin(ASetup.MarginBottom, T);
  end;
  { Enlarging could leave no room for text: keep the original then. }
  if not PageSetupValid(Result) then
    Result := ASetup;
end;

function TFitState.NewDefaults(T: Double): TDocumentDefaults;
begin
  Result := FDefaults;
  if FOptions.FontSize then
  begin
    Result.BaseFontSize := Round1(FDefaults.BaseFontSize * FontFactor(T));
    if Result.BaseFontSize < MinFontPoints then
      Result.BaseFontSize := MinFontPoints;
  end;
  if FOptions.LineSpacing then
  begin
    Result.LineSpacing := Round2(FDefaults.LineSpacing * SpacingFactor(T));
    if (T > 0) and (Result.LineSpacing < MinLineSpacing) then
      Result.LineSpacing := Round2(MinLineSpacing);
    if (T > 0) and (Result.LineSpacing > FDefaults.LineSpacing) then
      Result.LineSpacing := FDefaults.LineSpacing;
  end;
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
  Result.PagesBefore := 0;
  Result.PagesAfter := 0;

  if Doc.Sheet.Active then
  begin
    Result.Outcome := foNotAvailable;
    Result.Message := 'Make It Fit is not available for labels and envelopes.';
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
      Result.Message := 'Even with every chosen adjustment at its limit the document ' +
        'still needs ' + Plural(Pages) + ', not ' + Plural(AOptions.Pages) + '.';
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
    Result.PagesAfter := PageCountOf(Doc, AMeasurer);
    if T > 0 then
      Result.Message := 'The document now takes ' + Plural(Result.PagesAfter) +
        ' (was ' + Plural(Result.PagesBefore) + ').'
    else
      Result.Message := 'The text was enlarged: the document now takes ' +
        Plural(Result.PagesAfter) + ' (was ' + Plural(Result.PagesBefore) + ').';
  finally
    State.Free;
  end;
end;

end.
