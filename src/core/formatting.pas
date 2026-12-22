unit Formatting;

{ Effective formatting: what applies at a point in the document, and why.

  Codes are processed in document order.  State carries across paragraph
  boundaries (WordPerfect behavior): a [BOLD ON] stays in effect, in later
  paragraphs too, until a [BOLD OFF] appears.  This is a documented design
  decision (see docs/DESIGN-NOTES.md) that can be revisited.

  Resolution order (specification section 7.2):
    1. Document defaults
    2. Named styles               (not implemented yet)
    3. Section / paragraph props  (not implemented yet)
    4. Inline formatting instructions
    5. Explicit character overrides (not implemented yet)

  For every property the state also records its source, so the application
  can answer "where did this come from?" (the guiding rule, section 2). }

{$I defines.inc}

interface

uses
  SysUtils, DocumentTokens, WpImage;

type
  TFormattingProperty = (fpBold, fpItalic, fpUnderline, fpSuperscript, fpBlockProtect, fpFontFamily,
    fpFontSize, fpLanguage, fpDirection, fpAlignment, fpIndents, fpSpacing,
    fpLineHeight, fpTabStops, fpPageSetup, fpImage, fpList, fpColumns, fpTable);

  { poStyle: set by the paragraph style of a [STYLE] code (ElementID is that
    code's), and put back at the end of the paragraph. }
  TPropertyOrigin = (poDefault, poInline, poStyle);

  TPropertySource = record
    Origin: TPropertyOrigin;
    ElementID: QWord;        { the inline code that set it; 0 for defaults }
  end;

  { Document-wide defaults (level 1 of the resolution order).  BaseFontSize
    is the reference size that relative font sizes resolve against. }
  TDocumentDefaults = record
    FontFamily: UnicodeString;
    BaseFontSize: Double;
    Language: UnicodeString;
    Direction: TTextDirection;
    { Paragraph defaults (points). }
    Alignment: TParagraphAlign;
    LeftIndent, RightIndent, FirstLineIndent: Double;
    SpaceBefore, SpaceAfter: Double;
    LineSpacing: Double;              { multiple of the natural line height }
    TabStops: TTabSet;
    DefaultTabInterval: Double;
    { Paper. }
    PageSetup: TPageSetup;
  end;

  TFormattingState = record
    Bold: Boolean;
    Italic: Boolean;
    Underline: Boolean;
    Superscript: Boolean;
    BlockProtect: Boolean;     { the text is kept on one page (layout only) }
    FontFamily: UnicodeString;
    FontSize: TFontSize;
    Language: UnicodeString;
    Direction: TTextDirection;
    Alignment: TParagraphAlign;
    LeftIndent, RightIndent, FirstLineIndent: Double;
    SpaceBefore, SpaceAfter: Double;
    LineSpacing: Double;
    { Fixed line height in points from a [Line Height] code; 0: automatic. }
    LineHeight: Double;
    TabStops: TTabSet;
    PageSetup: TPageSetup;
    Columns: TColumnDef;
    { The table the text is in (no widths: none), and the cell's column:
      -1 after [TBL DEF] or [ROW] before the first [CELL] (the text there
      is in the first cell). }
    Table: TTableDef;
    TblCol: Integer;
    TblSpan: Integer;          { columns the cell at TblCol takes }
    { List item style and level (1 to MaxListLevel) from the last list code. }
    ListStyle: TListStyle;
    ListLevel: Integer;
    { Numbering scheme from the last numbered list code. }
    ListScheme: TNumberScheme;
    { The picture the next object character shows, and its width (0: fit). }
    Image: IWpImage;
    ImageWidth: Double;
    ImagePlace: TImagePlacement;
    Sources: array[TFormattingProperty] of TPropertySource;
    { The paragraph style in force since a [STYLE] code in this paragraph
      (nil: none), and the state just before it (one item), which
      EndParagraph puts back for the properties the style still owns. }
    Style: IParagraphStyle;
    Saved: array of TFormattingState;
  end;

function StandardDefaults: TDocumentDefaults;
function DefaultsEqual(const A, B: TDocumentDefaults): Boolean;

function DefaultFormattingState(const D: TDocumentDefaults): TFormattingState;

{ Applies one inline element to State.  Text elements and unknown elements
  do not change formatting.  Returns True when the element changed any
  property value (used by normalization to find redundant codes). }
function ApplyElement(var State: TFormattingState; E: TInlineElement): Boolean;

{ The end of a paragraph: what a [STYLE] code in it set goes back to what it
  was before (a code after the style that set the same property keeps its
  value, as codes carry on).  Every walk through a document calls this
  between paragraphs. }
procedure EndParagraph(var State: TFormattingState);

{ Font size in points, resolving a relative size against the base size. }
function EffectiveFontPoints(const State: TFormattingState;
  const D: TDocumentDefaults): Double;

{ The size, in points, at which the picture AState holds is drawn, worked
  out as the layout does: a paragraph-anchored picture fits the text width
  between the paragraph's indents (or takes its given width, no wider), in
  proportion, no taller than a page's text height divided by the line
  spacing; a page-anchored one fits inside the page's text area.  AParaFmt
  is the paragraph formatting.  False when there is no usable picture.
  For exporters; the layout has its own copy. }
function PictureFrameSize(const AState, AParaFmt: TFormattingState;
  out AWidth, AHeight: Double): Boolean;

function FormattingPropertyName(P: TFormattingProperty): UnicodeString;

{ Human-readable value of one property, for example "ON", "Arial", "150%". }
function PropertyValueText(const State: TFormattingState;
  P: TFormattingProperty): UnicodeString;

implementation

uses
  Math, CoreStrings;

{ A [STYLE] code: its style's codes, owned by the style until the paragraph
  ends.  A second style in the same paragraph replaces the first. }
function ApplyStyle(var State: TFormattingState; E: TStyleElement): Boolean;
const
  Unset = High(QWord);
var
  P: TFormattingProperty;
  Snap: TFormattingState;
  I: Integer;
begin
  EndParagraph(State);
  Snap := State;
  Result := True;                  { a style is never redundant }
  if E.Style = nil then
    Exit;
  { Marked, so that the properties the style's codes set can be told. }
  for P := Low(TFormattingProperty) to High(TFormattingProperty) do
  begin
    State.Sources[P].Origin := poDefault;
    State.Sources[P].ElementID := Unset;
  end;
  for I := 0 to E.Style.CodeCount - 1 do
    ApplyElement(State, E.Style.Codes[I]);
  for P := Low(TFormattingProperty) to High(TFormattingProperty) do
    if State.Sources[P].ElementID = Unset then
      State.Sources[P] := Snap.Sources[P]
    else
    begin
      State.Sources[P].Origin := poStyle;
      State.Sources[P].ElementID := E.ID;
    end;
  State.Style := E.Style;
  SetLength(State.Saved, 1);
  State.Saved[0] := Snap;
end;

function ApplyElement(var State: TFormattingState; E: TInlineElement): Boolean;
var
  Prop: TFormattingProperty;
  Changed: Boolean;
  T: TToggleElement;
begin
  Result := False;
  case E.Kind of
    ikStyle:
      Exit(ApplyStyle(State, TStyleElement(E)));
    ikToggle:
      begin
        T := TToggleElement(E);
        case T.Toggle of
          tgBold:
            begin
              Prop := fpBold;
              Changed := State.Bold <> T.IsOn;
              State.Bold := T.IsOn;
            end;
          tgItalic:
            begin
              Prop := fpItalic;
              Changed := State.Italic <> T.IsOn;
              State.Italic := T.IsOn;
            end;
          tgSuperscript:
            begin
              Prop := fpSuperscript;
              Changed := State.Superscript <> T.IsOn;
              State.Superscript := T.IsOn;
            end;
          tgBlockProtect:
            begin
              Prop := fpBlockProtect;
              Changed := State.BlockProtect <> T.IsOn;
              State.BlockProtect := T.IsOn;
            end;
        else
          begin
            Prop := fpUnderline;
            Changed := State.Underline <> T.IsOn;
            State.Underline := T.IsOn;
          end;
        end;
      end;
    ikFontFamily:
      begin
        Prop := fpFontFamily;
        Changed := State.FontFamily <> TFontFamilyElement(E).Family;
        State.FontFamily := TFontFamilyElement(E).Family;
      end;
    ikFontSize:
      begin
        Prop := fpFontSize;
        Changed := not FontSizeEquals(State.FontSize, TFontSizeElement(E).Size);
        State.FontSize := TFontSizeElement(E).Size;
      end;
    ikLanguage:
      begin
        Prop := fpLanguage;
        Changed := State.Language <> TLanguageElement(E).Tag;
        State.Language := TLanguageElement(E).Tag;
      end;
    ikDirection:
      begin
        Prop := fpDirection;
        Changed := State.Direction <> TDirectionElement(E).Direction;
        State.Direction := TDirectionElement(E).Direction;
      end;
    ikAlignment:
      begin
        Prop := fpAlignment;
        Changed := State.Alignment <> TAlignmentElement(E).Align;
        State.Alignment := TAlignmentElement(E).Align;
      end;
    ikIndent:
      begin
        Prop := fpIndents;
        Changed := (Abs(State.LeftIndent - TIndentElement(E).Left) > 1e-9) or
          (Abs(State.RightIndent - TIndentElement(E).Right) > 1e-9) or
          (Abs(State.FirstLineIndent - TIndentElement(E).First) > 1e-9);
        State.LeftIndent := TIndentElement(E).Left;
        State.RightIndent := TIndentElement(E).Right;
        State.FirstLineIndent := TIndentElement(E).First;
      end;
    ikSpacing:
      begin
        Prop := fpSpacing;
        Changed := (Abs(State.SpaceBefore - TSpacingElement(E).Before) > 1e-9) or
          (Abs(State.SpaceAfter - TSpacingElement(E).After) > 1e-9) or
          (Abs(State.LineSpacing - TSpacingElement(E).Line) > 1e-9);
        State.SpaceBefore := TSpacingElement(E).Before;
        State.SpaceAfter := TSpacingElement(E).After;
        State.LineSpacing := TSpacingElement(E).Line;
      end;
    ikLineHeight:
      begin
        Prop := fpLineHeight;
        Changed := Abs(State.LineHeight - TLineHeightElement(E).Height) > 1e-9;
        State.LineHeight := TLineHeightElement(E).Height;
      end;
    ikTabSet:
      begin
        Prop := fpTabStops;
        Changed := not TabSetEqual(State.TabStops, TTabSetElement(E).Tabs);
        State.TabStops := CopyTabSet(TTabSetElement(E).Tabs);
      end;
    ikPageSetup:
      begin
        Prop := fpPageSetup;
        Changed := not PageSetupEquals(State.PageSetup, TPageSetupElement(E).Setup);
        State.PageSetup := TPageSetupElement(E).Setup;
      end;
    ikColumns:
      begin
        Prop := fpColumns;
        Changed := not ColumnDefEquals(State.Columns, TColumnsElement(E).Def);
        State.Columns := TColumnsElement(E).Def;
      end;
    ikTableDef:
      begin
        Prop := fpTable;
        Changed := True;           { structure: never redundant }
        State.Table := TTableDefElement(E).Def;
        State.TblCol := -1;
        State.TblSpan := 1;
      end;
    ikTableRow:
      begin
        Prop := fpTable;
        Changed := True;
        State.TblCol := -1;
        State.TblSpan := 1;
      end;
    ikTableCell:
      begin
        Prop := fpTable;
        Changed := True;
        if InTable(State.Table) then
        begin
          { The next cell starts after the columns the one before takes. }
          if State.TblCol < 0 then
            State.TblCol := 0
          else
            State.TblCol := State.TblCol + State.TblSpan;
          if State.TblCol >= Length(State.Table.Widths) then
            State.TblCol := 0;     { past the last column: a new row }
          State.TblSpan := Min(TTableCellElement(E).Span,
            Length(State.Table.Widths) - State.TblCol);
        end;
      end;
    ikTableOff:
      begin
        Prop := fpTable;
        Changed := True;
        State.Table := NoTable;
        State.TblCol := -1;
        State.TblSpan := 1;
      end;
    ikList:
      begin
        Prop := fpList;
        { A restart number always does something, so the code is never
          redundant. }
        Changed := (State.ListStyle <> TListElement(E).Style) or
          ((TListElement(E).Style <> lsNone) and (State.ListLevel <> TListElement(E).Level)) or
          ((TListElement(E).Style = lsNumber) and ((TListElement(E).Start > 0) or
          (State.ListScheme <> TListElement(E).Scheme)));
        State.ListStyle := TListElement(E).Style;
        State.ListLevel := TListElement(E).Level;
        if TListElement(E).Style = lsNumber then
          State.ListScheme := TListElement(E).Scheme;
      end;
    ikImage:
      begin
        Prop := fpImage;
        Changed := (State.Image <> TImageElement(E).Image) or
          (Abs(State.ImageWidth - TImageElement(E).Width) > 1e-9) or
          not PlacementEquals(State.ImagePlace, TImageElement(E).Placement);
        State.Image := TImageElement(E).Image;
        State.ImageWidth := TImageElement(E).Width;
        State.ImagePlace := TImageElement(E).Placement;
      end;
  else
    Exit(False);
  end;
  { The source is updated even when the value is unchanged: the latest
    explicit code is the one that "owns" the property. }
  State.Sources[Prop].Origin := poInline;
  State.Sources[Prop].ElementID := E.ID;
  Result := Changed;
end;

{ Copies one property (its values and its source) from S to D. }
procedure CopyProperty(var D: TFormattingState; const S: TFormattingState;
  P: TFormattingProperty);
begin
  case P of
    fpBold: D.Bold := S.Bold;
    fpItalic: D.Italic := S.Italic;
    fpUnderline: D.Underline := S.Underline;
    fpSuperscript: D.Superscript := S.Superscript;
    fpBlockProtect: D.BlockProtect := S.BlockProtect;
    fpFontFamily: D.FontFamily := S.FontFamily;
    fpFontSize: D.FontSize := S.FontSize;
    fpLanguage: D.Language := S.Language;
    fpDirection: D.Direction := S.Direction;
    fpAlignment: D.Alignment := S.Alignment;
    fpIndents:
      begin
        D.LeftIndent := S.LeftIndent;
        D.RightIndent := S.RightIndent;
        D.FirstLineIndent := S.FirstLineIndent;
      end;
    fpSpacing:
      begin
        D.SpaceBefore := S.SpaceBefore;
        D.SpaceAfter := S.SpaceAfter;
        D.LineSpacing := S.LineSpacing;
      end;
    fpLineHeight: D.LineHeight := S.LineHeight;
    fpTabStops: D.TabStops := CopyTabSet(S.TabStops);
    fpPageSetup: D.PageSetup := S.PageSetup;
    fpImage:
      begin
        D.Image := S.Image;
        D.ImageWidth := S.ImageWidth;
        D.ImagePlace := S.ImagePlace;
      end;
    fpList:
      begin
        D.ListStyle := S.ListStyle;
        D.ListLevel := S.ListLevel;
        D.ListScheme := S.ListScheme;
      end;
    fpColumns: D.Columns := S.Columns;
    fpTable:
      begin
        D.Table := S.Table;
        D.TblCol := S.TblCol;
        D.TblSpan := S.TblSpan;
      end;
  end;
  D.Sources[P] := S.Sources[P];
end;

function DefaultFormattingState(const D: TDocumentDefaults): TFormattingState;
var
  P: TFormattingProperty;
begin
  Result.Bold := False;
  Result.Italic := False;
  Result.Underline := False;
  Result.Superscript := False;
  Result.BlockProtect := False;
  Result.FontFamily := D.FontFamily;
  Result.FontSize := RelativeSize(100.0);
  Result.Language := D.Language;
  Result.Direction := D.Direction;
  Result.Alignment := D.Alignment;
  Result.LeftIndent := D.LeftIndent;
  Result.RightIndent := D.RightIndent;
  Result.FirstLineIndent := D.FirstLineIndent;
  Result.SpaceBefore := D.SpaceBefore;
  Result.SpaceAfter := D.SpaceAfter;
  Result.LineSpacing := D.LineSpacing;
  Result.LineHeight := 0;
  Result.TabStops := CopyTabSet(D.TabStops);
  Result.PageSetup := D.PageSetup;
  Result.Columns := NoColumns;
  Result.Table := NoTable;
  Result.TblCol := -1;
  Result.TblSpan := 1;
  Result.ListStyle := lsNone;
  Result.ListLevel := 1;
  Result.ListScheme := nsParagraph;
  Result.Image := nil;
  Result.ImageWidth := 0;
  Result.ImagePlace := InlinePlacement;
  Result.Style := nil;
  Result.Saved := nil;
  for P := Low(TFormattingProperty) to High(TFormattingProperty) do
  begin
    Result.Sources[P].Origin := poDefault;
    Result.Sources[P].ElementID := 0;
  end;
end;

function DefaultsEqual(const A, B: TDocumentDefaults): Boolean;
begin
  Result := (A.FontFamily = B.FontFamily) and
    (Abs(A.BaseFontSize - B.BaseFontSize) < 1e-9) and
    (A.Language = B.Language) and (A.Direction = B.Direction) and
    (A.Alignment = B.Alignment) and (Abs(A.LeftIndent - B.LeftIndent) < 1e-9) and
    (Abs(A.RightIndent - B.RightIndent) < 1e-9) and
    (Abs(A.FirstLineIndent - B.FirstLineIndent) < 1e-9) and
    (Abs(A.SpaceBefore - B.SpaceBefore) < 1e-9) and (Abs(A.SpaceAfter - B.SpaceAfter) < 1e-9) and
    (Abs(A.LineSpacing - B.LineSpacing) < 1e-9) and TabSetEqual(A.TabStops, B.TabStops) and
    (Abs(A.DefaultTabInterval - B.DefaultTabInterval) < 1e-9) and
    PageSetupEquals(A.PageSetup, B.PageSetup);
end;

function EffectiveFontPoints(const State: TFormattingState;
  const D: TDocumentDefaults): Double;
begin
  Result := ResolveFontSize(State.FontSize, D.BaseFontSize);
end;

procedure EndParagraph(var State: TFormattingState);
var
  P: TFormattingProperty;
  Before: TFormattingState;
begin
  if Length(State.Saved) = 0 then
    Exit;
  Before := State.Saved[0];
  for P := Low(TFormattingProperty) to High(TFormattingProperty) do
    if State.Sources[P].Origin = poStyle then
      CopyProperty(State, Before, P);
  State.Saved := nil;
  State.Style := nil;
end;

function FormattingPropertyName(P: TFormattingProperty): UnicodeString;
begin
  case P of
    fpBold: Result := UTF8Decode(rsPropBold);
    fpItalic: Result := UTF8Decode(rsPropItalic);
    fpUnderline: Result := UTF8Decode(rsPropUnderline);
    fpSuperscript: Result := UTF8Decode(rsPropSuperscript);
    fpBlockProtect: Result := UTF8Decode(rsPropBlockProtect);
    fpFontFamily: Result := UTF8Decode(rsPropFont);
    fpFontSize: Result := UTF8Decode(rsPropSize);
    fpLanguage: Result := UTF8Decode(rsPropLanguage);
    fpDirection: Result := UTF8Decode(rsPropDirection);
    fpAlignment: Result := UTF8Decode(rsPropAlignment);
    fpIndents: Result := UTF8Decode(rsPropIndents);
    fpSpacing: Result := UTF8Decode(rsPropSpacing);
    fpLineHeight: Result := UTF8Decode(rsPropLineHeight);
    fpTabStops: Result := UTF8Decode(rsPropTabs);
    fpPageSetup: Result := UTF8Decode(rsPropPage);
    fpImage: Result := UTF8Decode(rsPropGraphic);
    fpList: Result := UTF8Decode(rsPropList);
    fpColumns: Result := UTF8Decode(rsPropColumns);
    fpTable: Result := UTF8Decode(rsPropTable);
  end;
end;

function OnOffText(B: Boolean): UnicodeString;
begin
  if B then Result := 'ON' else Result := 'OFF';
end;

function PictureFrameSize(const AState, AParaFmt: TFormattingState;
  out AWidth, AHeight: Double): Boolean;
var
  Setup: TPageSetup;
  TextW, TextH, Avail, Aspect, MaxH: Double;
begin
  AWidth := 0;
  AHeight := 0;
  if (AState.Image = nil) or (AState.Image.PixelWidth < 1) or (AState.Image.PixelHeight < 1) then
    Exit(False);
  Setup := AParaFmt.PageSetup;
  TextW := Setup.Width - Setup.MarginLeft - Setup.MarginRight;
  if TextW < 1 then TextW := 1;
  TextH := Setup.Height - Setup.MarginTop - Setup.MarginBottom;
  if TextH < 1 then TextH := 1;
  Aspect := AState.Image.PixelHeight / AState.Image.PixelWidth;
  if AState.ImagePlace.Anchor = iaPage then
  begin
    Avail := TextW;
    MaxH := TextH;
  end
  else
  begin
    Avail := TextW - AParaFmt.LeftIndent - AParaFmt.RightIndent;
    if Avail < 1 then Avail := 1;
    if AParaFmt.LineSpacing > 1 then
      MaxH := TextH / AParaFmt.LineSpacing
    else
      MaxH := TextH;
  end;
  if AState.ImagePlace.Anchor = iaFloat then
  begin
    { As the layout sizes a floating picture. }
    if AState.ImageWidth <= 0 then
      AWidth := TextW * FloatFitShare
    else
      AWidth := AState.ImageWidth;
    if AWidth > TextW * FloatMaxShare then
      AWidth := TextW * FloatMaxShare;
    MaxH := TextH;
  end
  else if (AState.ImageWidth <= 0) or (AState.ImageWidth > Avail) then
    AWidth := Avail
  else
    AWidth := AState.ImageWidth;
  AHeight := AWidth * Aspect;
  if AHeight > MaxH then
  begin
    AHeight := MaxH;
    AWidth := AHeight / Aspect;
  end;
  Result := True;
end;

function PropertyValueText(const State: TFormattingState;
  P: TFormattingProperty): UnicodeString;
begin
  case P of
    fpBold: Result := OnOffText(State.Bold);
    fpItalic: Result := OnOffText(State.Italic);
    fpUnderline: Result := OnOffText(State.Underline);
    fpSuperscript: Result := OnOffText(State.Superscript);
    fpBlockProtect: Result := OnOffText(State.BlockProtect);
    fpFontFamily: Result := State.FontFamily;
    fpFontSize: Result := FontSizeToStr(State.FontSize);
    fpLanguage: Result := State.Language;
    fpDirection: Result := UpperCase(DirectionName(State.Direction));
    fpAlignment: Result := UpperCase(AlignmentName(State.Alignment));
    fpIndents: Result := 'L' + FormatNumber(State.LeftIndent) + ' R' +
      FormatNumber(State.RightIndent) + ' F' + FormatNumber(State.FirstLineIndent);
    fpSpacing: Result := 'B' + FormatNumber(State.SpaceBefore) + ' A' +
      FormatNumber(State.SpaceAfter) + ' L' + FormatNumber(State.LineSpacing);
    fpLineHeight:
      if State.LineHeight > 0 then
        Result := FormatNumber(State.LineHeight) + 'pt'
      else
        Result := 'AUTO';
    fpTabStops: Result := TabSetToText(State.TabStops, True);
    fpPageSetup: Result := PageSetupLabel(State.PageSetup);
    fpImage:
      if State.Image = nil then
        Result := 'none'
      else
        Result := UnicodeString(IntToStr(State.Image.PixelWidth) + 'x' + IntToStr(State.Image.PixelHeight));
    fpList: Result := UpperCase(ListCodeText(State.ListStyle, State.ListLevel, 0,
      State.ListScheme));
    fpColumns: Result := ColumnDefLabel(State.Columns);
    fpTable:
      if InTable(State.Table) then
        Result := UnicodeString(IntToStr(Length(State.Table.Widths))) + ' columns, cell ' +
          UnicodeString(IntToStr(Max(State.TblCol, 0) + 1))
      else
        Result := 'OFF';
  end;
end;

function StandardDefaults: TDocumentDefaults;
begin
  Result.FontFamily := 'Times New Roman';
  Result.BaseFontSize := 12.0;
  Result.Language := 'en-US';
  Result.Direction := tdLTR;
  Result.Alignment := paStart;
  Result.LeftIndent := 0;
  Result.RightIndent := 0;
  Result.FirstLineIndent := 0;
  Result.SpaceBefore := 0;
  Result.SpaceAfter := 0;
  Result.LineSpacing := 1.0;
  Result.TabStops := EmptyTabSet;
  Result.DefaultTabInterval := 36;
  Result.PageSetup := LetterPage;
end;

end.
