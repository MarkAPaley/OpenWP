unit PdfExport;

{ Writes a document laid out by TDocumentLayout to a PDF file.

  ExportPdf measures with real TrueType fonts (found through the fcl-pdf
  font cache) and lays the document out in points.  ExportLayoutPdf takes a
  layout already made, such as the editor window's, and scales its units to
  points instead of laying the document out again.  Either way every
  fragment is drawn at the position the layout gave it.  Right to left fragments are written in
  visual order, because the PDF writer does not reorder text itself. }

{$I defines.inc}

interface

uses
  Classes, SysUtils, fpttf, OwPdf, DocumentTokens, DocumentModel, Layout,
  PathUtils, Bidi, SheetForms, WpImage, FPReadPNG, BuiltinFonts;

type
  EPdfExport = class(Exception);

  { A stretch of text drawn with one font file. }
  TPdfFontRun = record
    Item: TFPFontCacheItem;
    Text: UnicodeString;
  end;
  TPdfFontRuns = array of TPdfFontRun;

  { Finds font files for font specs, with substitutes for common names, and
    a font with the glyphs for characters the chosen font lacks (Hebrew in
    a Latin-only font, say), as the screen does through its own fallback. }
  TPdfFontProvider = class
  private
    FFallback: TStringList;   { file + code point -> covering font (sorted) }
    FFiles: TStringList;      { key -> file name }
    function FindCovering(const AFamily: string; ABold, AItalic: Boolean;
      ACode: Cardinal): TFPFontCacheItem;
    function ItemForChar(APrimary: TFPFontCacheItem; const AFont: TFontSpec;
      ACode: Cardinal): TFPFontCacheItem;
    function Substitute(const AFamily: UnicodeString): string;

  public
    constructor Create;
    { File name of the best font for the spec; raises if none is installed. }
    function FileFor(const AFont: TFontSpec): string;
    function Item(const AFont: TFontSpec): TFPFontCacheItem;
    { The text cut into runs, each with a font that has its glyphs. }
    function Runs(const AFont: TFontSpec; const AText: UnicodeString): TPdfFontRuns;
    destructor Destroy; override;
  end;

  TPdfMeasurer = class(TTextMeasurer)
  private
    FProvider: TPdfFontProvider;

  public
    constructor Create(AProvider: TPdfFontProvider);
    procedure FontMetrics(const AFont: TFontSpec; out AAscent, ADescent: Double); override;
    function TextWidth(const AFont: TFontSpec; const AText: UnicodeString): Double; override;
  end;

{ Exports the document; returns the number of pages written.  The document
  is laid out afresh, measured with the fonts the PDF embeds. }
function ExportPdf(ADoc: TDocument; const AFileName: string): Integer;

{ Exports a layout that is already made (the editor window's, in page view)
  instead of laying the document out again, so the PDF breaks lines and
  pages exactly where that layout does.  ALayout must use the page setup;
  it may be in any units (its UnitsPerPoint).  Returns the pages written. }
function ExportLayoutPdf(ADoc: TDocument; ALayout: TDocumentLayout;
  const AFileName: string): Integer;

implementation

uses
  fpparsettf, CoreStrings;

var
  FontCacheReady: Boolean = False;

{$IFDEF DARWIN}
{ Adds the fonts in AFolder and the folders in it.  Not left to the cache's
  own search: it would raise, at some later lookup, for any font it cannot
  read, and Apple's folders hold a few unusual ones.  Those are left out. }
procedure AddFontsIn(const AFolder: string);
var
  SR: TSearchRec;
  Ext: string;
  It: TFPFontCacheItem;
begin
  if FindFirst(CombinePath(AFolder, '*'), faAnyFile, SR) <> 0 then
    Exit;
  try
    repeat
      if (SR.Name = '.') or (SR.Name = '..') then
        Continue;
      if (SR.Attr and faDirectory) <> 0 then
      begin
        AddFontsIn(CombinePath(AFolder, SR.Name));
        Continue;
      end;
      Ext := LowerCase(ExtractFileExt(SR.Name));
      if (Ext <> '.ttf') and (Ext <> '.otf') then
        Continue;
      It := nil;
      try
        It := TFPFontCacheItem.Create(CombinePath(AFolder, SR.Name));
        if It.FamilyName <> '' then     { reads the file }
        begin
          gTTFontCache.Add(It);
          It := nil;
        end;
      except
        { Not a font this program can use. }
      end;
      It.Free;
    until FindNext(SR) <> 0;
  finally
    FindClose(SR);
  end;
end;
{$ENDIF}

procedure EnsureFontCache;
var
  Dirs: array[0..1] of string = ('/usr/share/fonts/', '/usr/local/share/fonts/');
  I: Integer;
  Home, Data: string;
begin
  if FontCacheReady then
    Exit;
  { The built-in Postal Address font is always found. }
  Home := BuiltinFontFolder;
  if Home <> '' then
    gTTFontCache.SearchPath.Add(Home);
  for I := 0 to High(Dirs) do
    if DirectoryExists(Dirs[I]) then
      gTTFontCache.SearchPath.Add(Dirs[I]);
  { Fonts installed for one user only: ~/.fonts (old), the XDG data folder
    (~/.local/share/fonts), and on Windows 10 and later the per-user folder. }
  Home := SysUtils.GetEnvironmentVariable('HOME');
  if (Home <> '') and DirectoryExists(CombinePath(Home, '.fonts')) then
    gTTFontCache.SearchPath.Add(CombinePath(Home, '.fonts'));
  Data := SysUtils.GetEnvironmentVariable('XDG_DATA_HOME');
  if (Data = '') and (Home <> '') then
    Data := CombinePath(Home, '.local/share');
  if (Data <> '') and DirectoryExists(CombinePath(Data, 'fonts')) then
    gTTFontCache.SearchPath.Add(CombinePath(Data, 'fonts'));
  {$IFDEF MSWINDOWS}
  gTTFontCache.SearchPath.Add(SysUtils.GetEnvironmentVariable('windir') + '\Fonts\');
  Data := SysUtils.GetEnvironmentVariable('LOCALAPPDATA');
  if (Data <> '') and DirectoryExists(Data + '\Microsoft\Windows\Fonts') then
    gTTFontCache.SearchPath.Add(Data + '\Microsoft\Windows\Fonts\');
  {$ENDIF}
  if gTTFontCache.SearchPath.Count > 0 then
    gTTFontCache.BuildFontCache;
  {$IFDEF DARWIN}
  { The user's own, those for everyone, and Apple's. }
  if Home <> '' then
    AddFontsIn(CombinePath(Home, 'Library/Fonts'));
  AddFontsIn('/Library/Fonts');
  AddFontsIn('/System/Library/Fonts');
  {$ENDIF}
  FontCacheReady := True;
end;

{ The name a font gets in the PDF.  It must be the font's PostScript name:
  the PDF writer finds the font again by that name to measure text for the
  underline, so a made-up name ("F1") meant that underlines were never
  drawn.  A made-up name is only the fallback. }
function PdfFontName(const AFileName: string; AIndex: Integer): string;
var
  I: Integer;
  Item: TFPFontCacheItem;
begin
  for I := 0 to gTTFontCache.Count - 1 do
  begin
    Item := gTTFontCache.Items[I];
    if SameFileName(Item.FileName, AFileName) and (Item.PostScriptName <> '') then
      Exit(Item.PostScriptName);
  end;
  Result := 'F' + IntToStr(AIndex);
end;

{ Sizes are written to the PDF in hundredths of a point (10.5pt stays 10.5pt);
  text is measured at the same size.  Never smaller than one point. }
function PdfFontSize(ASize: Double): Double;
begin
  Result := Round(ASize * 100) / 100;
  if Result < 1 then
    Result := 1;
end;

{ ---- TPdfFontProvider ---- }

constructor TPdfFontProvider.Create;
begin
  inherited Create;
  EnsureFontCache;
  FFiles := TStringList.Create;
  FFiles.CaseSensitive := True;
  FFallback := TStringList.Create;
  FFallback.CaseSensitive := True;
  FFallback.Sorted := True;
end;

function TPdfFontProvider.FileFor(const AFont: TFontSpec): string;
begin
  Result := Item(AFont).FileName;
end;

function TPdfFontProvider.Item(const AFont: TFontSpec): TFPFontCacheItem;
const
  Fallbacks: array[0..4] of string = ('Liberation Serif', 'DejaVu Serif',
    'Liberation Sans', 'DejaVu Sans', 'FreeSerif');
var
  Name: string;
  I: Integer;
begin
  Name := UTF8Encode(ResolveFontFamily(AFont.Family));
  Result := gTTFontCache.Find(Name, AFont.Bold, AFont.Italic);
  { The chosen address font may be installed where the PDF export does not
    look; the built-in one is always found. }
  if (Result = nil) and (Name = UTF8Encode(AddressFont)) then
    Result := gTTFontCache.Find(AddressFontFamily, AFont.Bold, AFont.Italic);
  if Result = nil then
  begin
    Name := Substitute(AFont.Family);
    if Name <> '' then
      Result := gTTFontCache.Find(Name, AFont.Bold, AFont.Italic);
    {$IFDEF DARWIN}
    { Times and Helvetica are font collections there, which cannot be
      embedded, and Liberation is seldom installed. }
    if Result = nil then
    begin
      case Name of
        'Liberation Serif': Name := 'Times New Roman';
        'Liberation Sans': Name := 'Arial';
        'Liberation Mono': Name := 'Courier New';
      end;
      Result := gTTFontCache.Find(Name, AFont.Bold, AFont.Italic);
    end;
    {$ENDIF}
  end;
  I := 0;
  while (Result = nil) and (I <= High(Fallbacks)) do
  begin
    Result := gTTFontCache.Find(Fallbacks[I], AFont.Bold, AFont.Italic);
    Inc(I);
  end;
  if Result = nil then
    raise EPdfExport.CreateFmt(rsErrNoTrueTypeFont, [UTF8Encode(AFont.Family)]);
end;

function TPdfFontProvider.Substitute(const AFamily: UnicodeString): string;
var
  L: string;
begin
  L := LowerCase(UTF8Encode(AFamily));
  if (L = 'times new roman') or (L = 'times') or (L = 'serif') or (L = 'georgia') then
    Result := 'Liberation Serif'
  else if (L = 'arial') or (L = 'helvetica') or (L = 'sans-serif') or (L = 'calibri') or
    (L = 'verdana') or (L = 'tahoma') then
    Result := 'Liberation Sans'
  else if (L = 'courier new') or (L = 'courier') or (L = 'monospace') or
    (L = 'consolas') then
    Result := 'Liberation Mono'
  else
    Result := '';
end;

destructor TPdfFontProvider.Destroy;
begin
  FFallback.Free;
  FFiles.Free;
  inherited Destroy;
end;

{ True when the font has a glyph for the character.  The font's character
  map covers the Basic Multilingual Plane only; characters beyond it, and
  control characters, are left to the font they are already in. }
function FontCovers(AItem: TFPFontCacheItem; ACode: Cardinal): Boolean;
var
  Info: TTFFileInfo;
begin
  if (ACode < 32) or (ACode > $FFFF) then
    Exit(True);
  try
    Info := AItem.FontData;
  except
    Exit(False);
  end;
  Result := (Info <> nil) and (ACode <= Cardinal(High(Info.Chars))) and
    (Info.Chars[ACode] <> 0);
end;

{ Spaces, digits and punctuation: they stay in the font of the text around
  them rather than splitting a run of fallback text. }
function IsNeutralChar(ACode: Cardinal): Boolean;
begin
  if ACode < 128 then
    Result := not (Chr(ACode) in ['A'..'Z', 'a'..'z'])
  else
    Result := (ACode = $A0) or ((ACode >= $2000) and (ACode <= $206F));
end;

{ A font of the family that has the character, in the asked-for style when
  there is one. }
function TPdfFontProvider.FindCovering(const AFamily: string; ABold, AItalic: Boolean;
  ACode: Cardinal): TFPFontCacheItem;
var
  I: Integer;
  It: TFPFontCacheItem;
begin
  Result := nil;
  for I := 0 to gTTFontCache.Count - 1 do
  begin
    It := gTTFontCache.Items[I];
    if ((AFamily = '') or SameText(It.FamilyName, AFamily)) and FontCovers(It, ACode) then
    begin
      if (It.IsBold = ABold) and (It.IsItalic = AItalic) then
        Exit(It);
      if Result = nil then
        Result := It;
    end;
  end;
end;

function TPdfFontProvider.ItemForChar(APrimary: TFPFontCacheItem; const AFont: TFontSpec;
  ACode: Cardinal): TFPFontCacheItem;
const
  Fallbacks: array[0..9] of string = ('Liberation Serif', 'Liberation Sans',
    'DejaVu Sans', 'DejaVu Serif', 'FreeSerif', 'FreeSans', 'Noto Serif Hebrew',
    'Noto Sans Hebrew', 'Noto Naskh Arabic', 'Noto Sans Arabic');
var
  Key: string;
  At, I: Integer;
begin
  if FontCovers(APrimary, ACode) then
    Exit(APrimary);
  Key := APrimary.FileName + #1 + IntToHex(ACode, 6);
  if FFallback.Find(Key, At) then
    Exit(TFPFontCacheItem(FFallback.Objects[At]));
  { Another file of the same family first (an older install of a font can
    lack scripts a newer one has), then common fonts, then any font. }
  Result := FindCovering(APrimary.FamilyName, AFont.Bold, AFont.Italic, ACode);
  I := 0;
  while (Result = nil) and (I <= High(Fallbacks)) do
  begin
    Result := FindCovering(Fallbacks[I], AFont.Bold, AFont.Italic, ACode);
    Inc(I);
  end;
  if Result = nil then
    Result := FindCovering('', AFont.Bold, AFont.Italic, ACode);
  if Result = nil then
    Result := APrimary;      { nothing has it: the primary's missing glyph }
  FFallback.AddObject(Key, Result);
end;

function TPdfFontProvider.Runs(const AFont: TFontSpec; const AText: UnicodeString): TPdfFontRuns;
var
  Primary, Cur, It: TFPFontCacheItem;
  I, N, Len: Integer;
  Code: Cardinal;
begin
  Result := nil;
  if AText = '' then
    Exit;
  Primary := Item(AFont);
  Cur := nil;
  N := 0;
  I := 1;
  while I <= Length(AText) do
  begin
    Len := 1;
    Code := Ord(AText[I]);
    if (Code >= $D800) and (Code <= $DBFF) and (I < Length(AText)) then
    begin
      Code := $10000 + ((Code - $D800) shl 10) + (Cardinal(Ord(AText[I + 1])) - $DC00);
      Len := 2;
    end;
    if (Cur <> nil) and IsNeutralChar(Code) and FontCovers(Cur, Code) then
      It := Cur
    else if (Cur <> nil) and (Code > $FFFF) then
      It := Cur
    else
      It := ItemForChar(Primary, AFont, Code);
    if (N = 0) or (It <> Cur) then
    begin
      SetLength(Result, N + 1);
      Result[N].Item := It;
      Result[N].Text := '';
      Inc(N);
      Cur := It;
    end;
    Result[N - 1].Text := Result[N - 1].Text + Copy(AText, I, Len);
    Inc(I, Len);
  end;
end;

{ ---- TPdfMeasurer ---- }

constructor TPdfMeasurer.Create(AProvider: TPdfFontProvider);
begin
  inherited Create;
  FProvider := AProvider;
end;

procedure TPdfMeasurer.FontMetrics(const AFont: TFontSpec; out AAscent, ADescent: Double);
begin
  AAscent := AFont.Size * 0.8;
  ADescent := AFont.Size * 0.2;
end;

function TPdfMeasurer.TextWidth(const AFont: TFontSpec; const AText: UnicodeString): Double;
var
  R: TPdfFontRuns;
  I: Integer;
begin
  Result := 0;
  if AText = '' then
    Exit;
  { Measured run by run with the fonts the text will be drawn in.  The font
    cache measures in pixels at 96 dpi. }
  R := FProvider.Runs(AFont, AText);
  for I := 0 to High(R) do
    Result := Result + R[I].Item.TextWidth(UTF8Encode(R[I].Text),
      PdfFontSize(AFont.Size)) * 72 / 96;
end;

{ ---- export ---- }

function ReverseCodePoints(const S: UnicodeString): UnicodeString;
var
  CP: array of Cardinal;
  I: Integer;
  Rev: array of Cardinal;
begin
  CP := ToCodePoints(S);
  Rev := nil;
  SetLength(Rev, Length(CP));
  { Reversed, with brackets turned round (rule L4): "(" logically first
    is drawn on the right, so it must look like ")". }
  for I := 0 to High(CP) do
    Rev[High(CP) - I] := MirroredCodePoint(CP[I]);
  Result := CodePointsToString(Rev, 0, Length(Rev));
end;

{ Writes the pages of ALayout, which uses the page setup.  Its lengths are
  in layout units (UnitsPerPoint of them to a point); Sc turns them into
  the points the PDF is drawn in.  Font sizes and sheet forms are points
  already. }
function WriteLayoutPdf(ADoc: TDocument; ALayout: TDocumentLayout;
  Provider: TPdfFontProvider; Measurer: TPdfMeasurer; const AFileName: string): Integer;
var
  Sc: Double;
  Pdf: TPdfDocument;
  Pages: array of TPdfPage;
  FontIdx: TStringList;
  Geo: TPageGeometry;
  I, J, K, PageNo, NPages: Integer;
  Sec: TPdfSection;
  Pg: TPdfPage;
  Para: TLayoutParagraph;
  Ln: TLayoutLine;
  Paper: TPdfPaper;
  S: TFileStream;
  OffX, OffY, PageW, PageH: Double;
  Decor: TPageDecor;
  Rules: TRuleArray;
  Form: TSheetForm;
  CellsPer, Slot, Cell, LogPages: Integer;
  Objs, Floats: TPageObjectArray;
  ImgSeen: array of IWpImage;
  ImgIdx: array of Integer;
  UsedNames: TStringList;

  { A page's geometry in points. }
  function GeoOf(APage: Integer): TPageGeometry;
  begin
    Result := ALayout.PageGeometry(APage);
    Result.PageWidth := Result.PageWidth * Sc;
    Result.PageHeight := Result.PageHeight * Sc;
    Result.MarginLeft := Result.MarginLeft * Sc;
    Result.MarginRight := Result.MarginRight * Sc;
    Result.MarginTop := Result.MarginTop * Sc;
    Result.MarginBottom := Result.MarginBottom * Sc;
    Result.TextWidth := Result.TextWidth * Sc;
    Result.TextHeight := Result.TextHeight * Sc;
  end;

  { Index of a font file in the PDF, added on first use.  The PDF writer
    tells fonts apart by name, so a second file with the same PostScript
    name (two installed versions of one font) gets a name of its own. }
  function FontIndexFor(const AFileName: string): Integer;
  var
    At: Integer;
    Name: string;
  begin
    At := FontIdx.IndexOf(AFileName);
    if At >= 0 then
      Exit(Integer(PtrInt(FontIdx.Objects[At])));
    Name := PdfFontName(AFileName, FontIdx.Count + 1);
    if UsedNames.IndexOf(Name) >= 0 then
      Name := Name + '-' + IntToStr(FontIdx.Count + 1);
    UsedNames.Add(Name);
    Result := Pdf.AddFont(AFileName, Name);
    FontIdx.AddObject(AFileName, TObject(PtrInt(Result)));
  end;

  { Index of a picture in the PDF, added on first use.  Pictures with the
    same bytes share one copy, however they got into the document. }
  function ImageIndexFor(const AImage: IWpImage): Integer;
  var
    K: Integer;
    M: TMemoryStream;
  begin
    for K := 0 to High(ImgSeen) do
      if SameImage(ImgSeen[K], AImage) then
        Exit(ImgIdx[K]);
    M := TMemoryStream.Create;
    try
      if Length(AImage.Data) > 0 then
        M.WriteBuffer(AImage.Data[0], Length(AImage.Data));
      M.Position := 0;
      if AImage.Format = ifJpeg then
        Result := Pdf.Images.AddJPEGStream(M, AImage.PixelWidth, AImage.PixelHeight)
      else
        Result := Pdf.Images.AddFromStream(M, TFPReaderPNG, False);
    finally
      M.Free;
    end;
    SetLength(ImgSeen, Length(ImgSeen) + 1);
    ImgSeen[High(ImgSeen)] := AImage;
    SetLength(ImgIdx, Length(ImgIdx) + 1);
    ImgIdx[High(ImgIdx)] := Result;
  end;

  { Text at a baseline, each run in a font that has its glyphs, one after
    the other; the underline is one line under all of them.  Returns the
    width. }
  function DrawText(APg: TPdfPage; AX, AY: Double; const AFont: TFontSpec;
    const AText: UnicodeString): Double;
  var
    Runs: TPdfFontRuns;
    R, Idx: Integer;
    RunW: Double;
  begin
    Result := 0;
    Runs := Provider.Runs(AFont, AText);
    for R := 0 to High(Runs) do
    begin
      Idx := FontIndexFor(Runs[R].Item.FileName);
      APg.SetFontPoints(Idx, PdfFontSize(AFont.Size));
      APg.WriteText(AX + Result, AY, UTF8Encode(Runs[R].Text), 0, False, False);
      RunW := Runs[R].Item.TextWidth(UTF8Encode(Runs[R].Text),
        PdfFontSize(AFont.Size)) * 72 / 96;
      Result := Result + RunW;
    end;
    if AFont.Underline and (Result > 0) then
      APg.DrawLine(AX, AY + 1.5, AX + Result, AY + 1.5, PdfFontSize(AFont.Size) / 16);
  end;

  { One laid-out line; ABaseX/ABaseY is the top left of the area its
    layout is measured from. }
  procedure DrawLine(APg: TPdfPage; const ALn: TLayoutLine; ABaseX, ABaseY: Double);
  var
    K: Integer;
    F: TLayoutFragment;
    Txt: UnicodeString;
    LeaderX, X, Y: Double;
  begin
    if ALn.Marker <> '' then
      DrawText(APg, ABaseX + ALn.MarkerX * Sc, ABaseY + (ALn.PageY + ALn.Ascent) * Sc, ALn.MarkerFont,
        ALn.Marker);
    for K := 0 to High(ALn.Fragments) do
    begin
      F := ALn.Fragments[K];
      if F.Text = '' then
        Continue;
      X := ABaseX + (ALn.X + F.X) * Sc;
      Y := ABaseY + (ALn.PageY + ALn.Ascent) * Sc;
      if F.Mark <> '' then
      begin
        DrawText(APg, X, Y - F.MarkRaise * Sc, F.MarkFont, F.Mark);
        Continue;
      end;
      if F.Image <> nil then
      begin
        APg.DrawImage(X, Y, F.Width * Sc, F.ObjHeight * Sc, ImageIndexFor(F.Image));
        Continue;
      end;
      if F.Text = UnicodeString(WideChar(ObjectCharacter)) then
        Continue;
      LeaderX := 0;
      if F.Text = #9 then
      begin
        if not F.Leader then
          Continue;
        Txt := LeaderText(Measurer, F.Font, F.Width * Sc);
        if Txt = '' then
          Continue;
        LeaderX := F.Width * Sc - Measurer.TextWidth(F.Font, Txt);
      end
      else
      begin
        Txt := DisplayText(F.Text);
        if Odd(F.Level) then
          Txt := ReverseCodePoints(Txt);
      end;
      DrawText(APg, X + LeaderX, Y - F.RaiseBy * Sc, F.Font, Txt);
    end;
  end;

  { Every line of a header's, footer's or note's layout. }
  { Ruled lines measured from (ABaseX, ABaseY) in points: each in its
    strokes, a table's half a point thick (as WordPerfect's single line is
    close to). }
  procedure DrawRules(APg: TPdfPage; const ARules: TRuleArray; ABaseX, ABaseY: Double);
  var
    RI, SI: Integer;
    St: TRuleStrokeArray;
    W: Double;
  begin
    for RI := 0 to High(ARules) do
    begin
      St := RuleStrokes(ARules[RI]);
      for SI := 0 to High(St) do
      begin
        if St[SI].Width <= 0 then
          W := 0.5
        else
          W := St[SI].Width * Sc;
        case St[SI].Dash of
          rdDash: APg.SetPenStyle(ppsDash, W);
          rdDot: APg.SetPenStyle(ppsDot, W);
        else
          ;
        end;
        if ARules[RI].Y1 = ARules[RI].Y2 then
          APg.DrawLine(ABaseX + ARules[RI].X1 * Sc, ABaseY + (ARules[RI].Y1 + St[SI].DY) * Sc,
            ABaseX + ARules[RI].X2 * Sc, ABaseY + (ARules[RI].Y2 + St[SI].DY) * Sc, W)
        else
          APg.DrawLine(ABaseX + (ARules[RI].X1 + St[SI].DY) * Sc, ABaseY + ARules[RI].Y1 * Sc,
            ABaseX + (ARules[RI].X2 + St[SI].DY) * Sc, ABaseY + ARules[RI].Y2 * Sc, W);
        if St[SI].Dash <> rdSolid then
          APg.SetPenStyle(ppsSolid, W);
      end;
    end;
  end;

  procedure DrawBlockLayout(APg: TPdfPage; ALayout: TDocumentLayout; ABaseX, ABaseY: Double);
  var
    PI, LI: Integer;
    BP: TLayoutParagraph;
    BR: TRuleArray;
  begin
    { A header's, footer's or note's own tables: one long page. }
    BR := ALayout.PageRules(0);
    DrawRules(APg, BR, ABaseX, ABaseY);
    for PI := 0 to ALayout.ParagraphCount - 1 do
    begin
      BP := ALayout.Paragraphs[PI];
      for LI := 0 to High(BP.Lines) do
        DrawLine(APg, BP.Lines[LI], ABaseX, ABaseY);
    end;
  end;

begin
  if not ALayout.UsePageSetup or (ALayout.UnitsPerPoint <= 0) then
    raise EPdfExport.Create('The layout has no pages.');
  Sc := 1 / ALayout.UnitsPerPoint;
  Pdf := TPdfDocument.Create(nil);
  FontIdx := TStringList.Create;
  FontIdx.CaseSensitive := True;
  UsedNames := TStringList.Create;
  UsedNames.CaseSensitive := False;
  try
    NPages := ALayout.PageCount;
    if NPages < 1 then
      NPages := 1;
    LogPages := NPages;
    { Labels and envelopes: one PDF page is a whole sheet and every logical
      page is a cell on it. }
    Form := ADoc.Sheet;
    CellsPer := 1;
    if Form.Active and SheetFormValid(Form) then
    begin
      CellsPer := SheetCellCount(Form);
      NPages := SheetsForPages(Form, NPages);
    end
    else
      Form := NoSheet;

    Pdf.Infos.Title := UTF8Encode(ADoc.Title);
    Pdf.Infos.Producer := 'OpenWP';
    Pdf.Options := [poPageOriginAtTop, poSubsetFont, poCompressFonts, poCompressText];
    Pdf.DefaultUnitOfMeasure := uomPixels;
    Pdf.StartDocument;
    Sec := Pdf.Sections.AddSection;
    Pages := nil;
    SetLength(Pages, NPages);
    for I := 0 to NPages - 1 do
    begin
      Geo := GeoOf(I);
      PageW := Geo.PageWidth;
      PageH := Geo.PageHeight;
      if Form.Active then
      begin
        PageW := Form.SheetWidth;
        PageH := Form.SheetHeight;
      end;
      Pg := Pdf.Pages.AddPage;
      Pg.UnitOfMeasure := uomPixels;
      Paper.W := Round(PageW);
      Paper.H := Round(PageH);
      Paper.Printable.L := 0;
      Paper.Printable.T := 0;
      Paper.Printable.R := 0;
      Paper.Printable.B := 0;
      Pg.Paper := Paper;
      Pg.PaperType := ptCustom;
      Sec.AddPage(Pg);
      Pages[I] := Pg;
    end;

    { Page-anchored pictures go first, so that the text lies over them, then
      the floating ones (the text is beside those). }
    for PageNo := 0 to LogPages - 1 do
    begin
      Objs := ALayout.PageObjects(PageNo);
      Floats := ALayout.FloatObjects(PageNo);
      for K := 0 to High(Floats) do
      begin
        SetLength(Objs, Length(Objs) + 1);
        Objs[High(Objs)] := Floats[K];
      end;
      if Objs = nil then
        Continue;
      Geo := GeoOf(PageNo);
      OffX := 0;
      OffY := 0;
      Slot := PageNo;
      if Form.Active then
      begin
        Slot := PageNo div CellsPer;
        Cell := PageNo mod CellsPer;
        OffX := Form.Cells[Cell].X;
        OffY := Form.Cells[Cell].Y;
      end;
      for K := 0 to High(Objs) do
        Pages[Slot].DrawImage(OffX + Geo.MarginLeft + Objs[K].X * Sc,
          OffY + Geo.MarginTop + (Objs[K].Y + Objs[K].H) * Sc, Objs[K].W * Sc, Objs[K].H * Sc,
          ImageIndexFor(Objs[K].Image));
    end;

    { Headers, footers and footnotes. }
    for PageNo := 0 to LogPages - 1 do
    begin
      Decor := ALayout.PageDecor(PageNo);
      if (Length(Decor.Blocks) = 0) and not Decor.HasSeparator and not Decor.HasNumber and
        (Length(Decor.PleadNums) = 0) and (Length(Decor.PleadRules) = 0) then
        Continue;
      Geo := GeoOf(PageNo);
      OffX := 0;
      OffY := 0;
      Slot := PageNo;
      if Form.Active then
      begin
        Slot := PageNo div CellsPer;
        Cell := PageNo mod CellsPer;
        OffX := Form.Cells[Cell].X;
        OffY := Form.Cells[Cell].Y;
      end;
      Pg := Pages[Slot];
      DrawRules(Pg, SeparatorRules(Decor, PageNo), OffX + Geo.MarginLeft, OffY + Geo.MarginTop);
      for K := 0 to High(Decor.Blocks) do
      begin
        DrawBlockLayout(Pg, Decor.Blocks[K].Layout, OffX + Geo.MarginLeft + Decor.Blocks[K].X * Sc,
          OffY + Geo.MarginTop + Decor.Blocks[K].Y * Sc);
        if Decor.Blocks[K].Mark <> '' then
          DrawText(Pg, OffX + Geo.MarginLeft, OffY + Geo.MarginTop + Decor.Blocks[K].MarkBaseline * Sc,
            Decor.Blocks[K].MarkFont, Decor.Blocks[K].Mark);
      end;
      if Decor.HasNumber then
        DrawText(Pg, OffX + Geo.MarginLeft + Decor.NumberX * Sc,
          OffY + Geo.MarginTop + Decor.NumberBaseline * Sc, Decor.NumberFont, Decor.NumberText);
      { Pleading paper's line numbers (its lines are among the rules above). }
      for K := 0 to High(Decor.PleadNums) do
        DrawText(Pg, OffX + Geo.MarginLeft + Decor.PleadNums[K].X * Sc,
          OffY + Geo.MarginTop + Decor.PleadNums[K].Baseline * Sc, Decor.PleadFont,
          Decor.PleadNums[K].Text);
    end;

    { The ruled lines of tables (half a point, as WordPerfect's single line
      is close to). }
    for PageNo := 0 to LogPages - 1 do
    begin
      Rules := ALayout.PageRules(PageNo);
      if Rules = nil then
        Continue;
      Geo := GeoOf(PageNo);
      OffX := 0;
      OffY := 0;
      Slot := PageNo;
      if Form.Active then
      begin
        Slot := PageNo div CellsPer;
        Cell := PageNo mod CellsPer;
        OffX := Form.Cells[Cell].X;
        OffY := Form.Cells[Cell].Y;
      end;
      DrawRules(Pages[Slot], Rules, OffX + Geo.MarginLeft, OffY + Geo.MarginTop);
    end;

    for I := 0 to ALayout.ParagraphCount - 1 do
    begin
      Para := ALayout.Paragraphs[I];
      for J := 0 to High(Para.Lines) do
      begin
        Ln := Para.Lines[J];
        PageNo := Ln.Page;
        if (PageNo < 0) or (PageNo >= LogPages) then
          Continue;
        Geo := GeoOf(PageNo);
        OffX := 0;
        OffY := 0;
        Slot := PageNo;
        if Form.Active then
        begin
          Slot := PageNo div CellsPer;
          Cell := PageNo mod CellsPer;
          OffX := Form.Cells[Cell].X;
          OffY := Form.Cells[Cell].Y;
        end;
        DrawLine(Pages[Slot], Ln, OffX + Geo.MarginLeft, OffY + Geo.MarginTop);
      end;
    end;

    S := TFileStream.Create(AFileName, fmCreate);
    try
      Pdf.SaveToStream(S);
    finally
      S.Free;
    end;
    Result := NPages;
  finally
    UsedNames.Free;
    FontIdx.Free;
    Pdf.Free;
  end;
end;

function ExportLayoutPdf(ADoc: TDocument; ALayout: TDocumentLayout;
  const AFileName: string): Integer;
var
  Provider: TPdfFontProvider;
  Measurer: TPdfMeasurer;
begin
  { The measurer only sizes the dot leaders of tabs here; every position
    comes from ALayout. }
  Provider := TPdfFontProvider.Create;
  Measurer := TPdfMeasurer.Create(Provider);
  try
    Result := WriteLayoutPdf(ADoc, ALayout, Provider, Measurer, AFileName);
  finally
    Measurer.Free;
    Provider.Free;
  end;
end;

function ExportPdf(ADoc: TDocument; const AFileName: string): Integer;
var
  Provider: TPdfFontProvider;
  Measurer: TPdfMeasurer;
  Lay: TDocumentLayout;
begin
  Provider := TPdfFontProvider.Create;
  Measurer := TPdfMeasurer.Create(Provider);
  Lay := TDocumentLayout.Create(ADoc, Measurer, 0, 0);
  try
    Lay.UsePageSetup := True;
    Lay.UnitsPerPoint := 1;
    Lay.Build;
    Result := WriteLayoutPdf(ADoc, Lay, Provider, Measurer, AFileName);
  finally
    Lay.Free;
    Measurer.Free;
    Provider.Free;
  end;
end;

end.
