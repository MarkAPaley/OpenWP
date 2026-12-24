unit wp6format;

{ WordPerfect 6 and later (.wpd, header major version 2) import.

  WordPerfect 6.0 through the current WordPerfect Office all write this one
  format, so this reader covers every version after 5.1.  Writing stays in the
  5.1 format (WpdFormat), which every later WordPerfect opens.

  Scope, stated plainly:
    * Carried: text, bold, italic, underline (single and double), relative
      sizes (fine .. extra large), font face and point size, line spacing,
      justification, tab sets (left, centre, right, decimal, dot leaders,
      repeating tabs), first-line indent, spacing after paragraphs, left/right
      margins and margin adjustments, [Lft Indent], [Lft/Rgt Indent], hanging
      indents (back tab), [Center] and flush right at the start of a line, page
      size, top/bottom margins, hard page breaks, and the WordPerfect 6
      character sets (Tibetan excepted).
    * Paragraph numbers and bullets come in as plain text in front of the
      paragraph, as WordPerfect last displayed them.
    * Tables become table codes: column widths, rows, cells and the lines
      of each cell (from the cells' "line off" flags, as libwpd reads them;
      a line between two cells shows when both have it).  A cell spanning
      columns becomes a joined cell ([CELL:SPAN n]).  Tables
      in headers, footers and notes are read too.  A line break inside a
      paragraph style starts a new paragraph.
    * Headers, footers, footnotes and endnotes are read from their text
      packets (a page number display in a header or footer becomes a page
      number code).
    * Newspaper columns (plain and balanced) become column codes, and a
      hard end of column inside them a column break; parallel columns are
      read as plain paragraphs.
    * Skipped: comments, graphics and text boxes, watermarks, text that
      WordPerfect marked as deleted (undo), colour and redline.
    * Document Initial Codes kept in the style area are not read; codes in the
      body are.  Password-protected files are rejected by WpdFormat.

  The format was taken from libwpd (MPL 2.0 / LGPL), which LibreOffice uses;
  this is an independent implementation, not a translation. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, DocumentModel;

{ Replaces the document's content with the WordPerfect 6+ document held in
  AData (the whole file, header included).  Raises EWpdError (WpdFormat) when
  the file is damaged beyond reading. }
procedure LoadDocumentFromWp6Data(Doc: TDocument; const AData: TBytes);

implementation

uses
  OwnedObjects, Math, DocumentTokens, Formatting, SheetForms, Wp6Charset, WpdFormat, CoreStrings;

const
  WpuPerInch = 1200;

  { Total size of the fixed-length groups 0xF0..0xFE, both group bytes included. }
  FixedGroupSize: array[$F0..$FE] of Integer = (4, 5, 3, 3, 3, 3, 4, 4, 4, 5, 5, 6, 6, 8, 8);

  { Bytes 0x01..0x20 in the document body are these characters. }
  BodyLowChars: array[1..32] of Word = (
    $E5, $C5, $E6, $C6, $E4, $C4, $E1, $E0, $E2, $E3, $C3, $E7, $C7, $EB, $E9, $C9,
    $E8, $EA, $ED, $F1, $D1, $F8, $D8, $F5, $D5, $F6, $D6, $FC, $DC, $FA, $F9, $DF);

  { Prefix packet types. }
  PktGeneralText = $08;
  PktInitialFont = $25;
  PktFontDescriptor = $55;

  { Variable-length groups. }
  GrpEol = $D0;
  GrpPage = $D1;
  GrpColumn = $D2;
  GrpParagraph = $D3;
  GrpCharacter = $D4;
  GrpHeaderFooter = $D6;
  GrpNote = $D7;
  GrpDisplayNumber = $DA;
  GrpStyle = $DD;
  GrpBox = $DF;                 { subgroup 3: a graphics rule (line) }
  GrpTab = $E0;

  { Fixed-length groups. }
  FixExtChar = $F0;
  FixUndo = $F1;
  FixAttrOn = $F2;
  FixAttrOff = $F3;

  { Attributes (0..4 are the relative sizes). }
  AttrSuperscript = 5;
  AttrItalic = 8;
  AttrDoubleUnderline = 11;
  AttrBold = 12;
  AttrUnderline = 14;
  SizePercent: array[0..4] of Double = (200, 150, 120, 80, 60);

  { Tab group kinds: (subgroup and $F8) shr 3. }
  TabBack = $00;
  TabLeftIndent = $06;
  TabLeftRightIndent = $07;
  TabCenterMargins = $08;
  TabCenterHere = $09;
  TabFlushRight = $10;
  TabBar = $04;

  { System styles whose global text is a note's. }
  SysStyleFootnote = 36;
  SysStyleEndnote = 37;

  FlagIgnore = $40;
  FlagPrefixIds = $80;

function EndsWith(const S, ASuffix: UnicodeString): Boolean;
begin
  Result := (Length(S) > Length(ASuffix)) and
    (Copy(S, Length(S) - Length(ASuffix) + 1, Length(ASuffix)) = ASuffix);
end;

function SizeEqual(const A, B: TFontSize): Boolean;
begin
  Result := (A.Mode = B.Mode) and (Abs(A.Value - B.Value) < 1e-9);
end;

procedure TrimName(var S: UnicodeString);
var
  P: Integer;
begin
  repeat
    P := Pos('  ', S);
    if P > 0 then
      Delete(S, P, 1);
  until P = 0;
  while (Length(S) > 0) and ((S[Length(S)] = ' ') or (S[Length(S)] = '-')) do
    SetLength(S, Length(S) - 1);
  while (Length(S) > 0) and (S[1] = ' ') do
    Delete(S, 1, 1);
end;

{ A font descriptor's name as a family name that can match an installed font:
  the weight words go, as in libwpd ("Times New Roman Regular" -> "Times New
  Roman", "Courier-WP Bold" -> "Courier"), and so do style words, printer and
  font-technology suffixes ("Times New RomanTT", "CG TimesScalable", "Courier
  10cpi") and PostScript spellings ("Arial-BoldMT" -> "Arial", "Times-Roman" ->
  "Times", "TimesNewRomanPSMT" -> "Times New Roman"). }
function CleanFontName(const AName: UnicodeString): UnicodeString;
const
  Words: array[0..13] of UnicodeString = ('Bold', 'Demi', 'Extended', 'Extra',
    'Headline', 'Light', 'Medium', 'Normal', 'Regular', 'Standaard', 'Standard',
    'Italic', 'Oblique', 'Roman');
  Suffixes: array[0..4] of UnicodeString = ('Scalable', 'PSMT', 'MT', 'PS', 'TT');
var
  I, P: Integer;
  Lower, Before: UnicodeString;
  PostScript: Boolean;
  C: WideChar;
begin
  Result := AName;
  PostScript := (Pos(' ', Trim(Result)) = 0) and (Pos('-', Result) > 0);
  for I := Low(Words) to High(Words) do
  begin
    { "Roman" is a style word only in PostScript names ("Times-Roman"), not
      in "Times New Roman". }
    if Words[I] = 'Roman' then
    begin
      if EndsWith(Result, '-Roman') then
        SetLength(Result, Length(Result) - 6);
      Continue;
    end;
    { Both "Bold" and "bold", as libwpd. }
    Result := UnicodeStringReplace(Result, Words[I], '', [rfReplaceAll]);
    Lower := Words[I];
    Lower[1] := WideChar(Ord(Lower[1]) + 32);
    Result := UnicodeStringReplace(Result, Lower, '', [rfReplaceAll]);
  end;
  Result := UnicodeStringReplace(Result, '-WP', '', [rfReplaceAll]);
  TrimName(Result);
  { A suffix glued on after a lower-case letter or a hyphen. }
  for I := Low(Suffixes) to High(Suffixes) do
    if EndsWith(Result, Suffixes[I]) then
    begin
      C := Result[Length(Result) - Length(Suffixes[I])];
      if ((C >= 'a') and (C <= 'z')) or (C = '-') then
      begin
        SetLength(Result, Length(Result) - Length(Suffixes[I]));
        if I <= 3 then
          PostScript := True;
        TrimName(Result);
        Break;
      end;
    end;
  { Printer pitch: "Courier 10cpi". }
  if EndsWith(Result, 'cpi') then
  begin
    P := Length(Result) - 3;
    while (P > 0) and (Result[P] >= '0') and (Result[P] <= '9') do
      Dec(P);
    if (P > 0) and (P < Length(Result) - 3) and (Result[P] = ' ') then
      SetLength(Result, P - 1);
  end;
  { PostScript names run the words together: "TimesNewRoman". }
  if PostScript then
  begin
    Result := UnicodeStringReplace(Result, '-', '', [rfReplaceAll]);
    if Pos(' ', Result) = 0 then
    begin
      Before := Result;
      Result := '';
      for I := 1 to Length(Before) do
      begin
        if (I > 1) and (Before[I] >= 'A') and (Before[I] <= 'Z') and
          (Before[I - 1] >= 'a') and (Before[I - 1] <= 'z') then
          Result := Result + ' ';
        Result := Result + Before[I];
      end;
    end;
  end;
  TrimName(Result);
  if Result = '' then
    Result := Trim(AName);
end;

function WpuToPt(AWpu: Integer): Double;
begin
  Result := AWpu * 72 / WpuPerInch;
end;

type
  TPacketIndex = record
    Kinds: array of Integer;
    Offsets: array of Integer;
    Sizes: array of Integer;
    FontNames: array of UnicodeString;
  end;

  TWp6Reader = class
  private
    { Lasting paragraph settings; [Center], [Indent] and friends override them
      for one paragraph. }
    FBaseAlign: TParagraphAlign;
    FBaseFirst: Double;
    FColLeft, FColRight: Double;     { margin set, relative to the page margins }
    FData: TBytes;
    FDefaultSize, FCurSize: TFontSize;
    FDoc: TDocument;
    FEnd: Integer;
    FFile: TBytes;                         { the whole file (prefix packets) }
    FFirstPid: Integer;
    FGlobalNote: Boolean;
    { The variable group being handled. }
    FGroupFlags: Integer;
    FHaveCurSize: Boolean;
    FHidePageNum: Boolean;
    FNewspaper: Boolean;             { inside newspaper columns }
    FNoteDepth: Integer;
    FPackets: TPacketIndex;
    FPar: TParagraph;
    FParLeft, FParRight: Double;     { paragraph margin adjustment }
    FPendingCodes: array of TInlineElement;  { header/footer codes for the next paragraph }
    FPidCount: Integer;
    FSkipSpace: Boolean;
    FStarted, FFirst, FParOpen: Boolean;
    FStyleEnd: Boolean;
    FSub: Boolean;                         { reading a header, footer or note }
    FTblCells: array of record
      El: TTableCellElement;
      Row, Col, Span: Integer;
      Sides: TCellSides;
    end;
    { Tables: the column widths being defined, the codes waiting for the
      next paragraph (a cell start not yet given a paragraph when
      FTblCellPending), and the cells of the table being read. }
    FTblCollect, FInTbl, FTblCellPending: Boolean;
    FTblDefEl: TTableDefElement;
    FTblPend: array of TInlineElement;
    FTblRow, FTblCol, FSpanExtra: Integer;
    FTblWidths: array of Double;
    FTemp: Boolean;
    FText: TUnicodeStringBuilder;
    { Text that is not part of the body. }
    FUndo: Boolean;
    { Formatting the text should have (FWant) and what has been written (FState). }
    FWant, FState: TFormattingState;
    procedure AddChar(ACode: Cardinal);
    procedure AddTblPend(ACode: TInlineElement);
    procedure ApplyIndents;
    procedure Attribute(AOn: Boolean; AAttr: Integer);
    procedure CellInfo(ADataStart, ANonDeletable: Integer; out AOffBits, ASpan, AJust: Integer);
    procedure CharacterGroup(ASub, ADataStart: Integer);
    procedure CloseIfOpen;
    procedure CloseParagraph;
    procedure ColumnBreak;
    procedure ColumnGroup(ASub, ADataStart, ADataEnd: Integer);
    procedure DefineColumns(ADataStart, ADataEnd: Integer);
    procedure DisplayNumber(ASub: Integer);
    procedure EmitFormatting;
    procedure EolGroup(ASub, ADataStart, ANonDeletable: Integer);
    function Fixed1616(AIndex: Integer): Double;
    procedure FixTableLines;
    procedure FlushTblCell;
    procedure FlushText;
    function FontNameFor(APid: Integer): UnicodeString;
    procedure GraphicsRule(ADataStart, AEnd: Integer);
    procedure HeaderFooterGroup(ASub, ADataStart: Integer);
    function InColumn(ARel: Double; ARight: Boolean = False): Double;
    function LineStart: Boolean;
    procedure NoteOn(AEndnote: Boolean);
    procedure OpenParagraph;
    procedure PageBreak;
    procedure PageGroup(ASub, ADataStart: Integer);
    procedure ParagraphGroup(ASub, ADataStart, ANonDeletable: Integer);
    procedure ReadPrefix;
    function ReadSubDocument(APid: Integer): TDocument;
    procedure ReadTabSet(ADataStart, ADataEnd: Integer);
    function S16(AIndex: Integer): Integer;
    procedure SaveTemp;
    procedure SetPointSize(APoints: Double);
    procedure SingleByte(B: Integer);
    procedure StyleGroup(ASub, ADataStart: Integer);
    procedure TabGroup(ASub, ADataStart, ASize: Integer);
    procedure TableCell(ANewRow: Boolean; AOffBits, ASpan: Integer; AJust: Integer = -1);
    procedure TableDefOff;
    procedure TableOff;
    procedure TableSpanCells;
    function TextHidden: Boolean;
    function TextPacket(APid: Integer): TBytes;
    function U16(AIndex: Integer): Integer;
    function U32(AIndex: Integer): Cardinal;
    function U8(AIndex: Integer): Integer;
    function VarGroup(AIndex: Integer; out ASub, ADataStart, ANonDeletable,
      ASize: Integer): Boolean;

  public
    constructor Create(ADoc: TDocument; const AData: TBytes);
    procedure ParseBody(AStart: Integer);
    procedure Run;
    { Reads a text packet's stream into ADoc (a header, footer or note). }
    procedure RunSub;
    destructor Destroy; override;
  end;

constructor TWp6Reader.Create(ADoc: TDocument; const AData: TBytes);
begin
  inherited Create;
  FDoc := ADoc;
  FData := AData;
  FFile := AData;
  FEnd := Length(AData);
  FText := TUnicodeStringBuilder.Create;
end;

procedure TWp6Reader.AddChar(ACode: Cardinal);
begin
  if (ACode = 0) or TextHidden then
    Exit;
  if FSkipSpace then
  begin
    if (ACode = 9) or (ACode = $20) then
      Exit;
    FSkipSpace := False;
  end;
  if ACode >= $10000 then
  begin
    ACode := ACode - $10000;
    FText.Append(WideChar($D800 + (ACode shr 10)));
    FText.Append(WideChar($DC00 + (ACode and $3FF)));
  end
  else
    FText.Append(WideChar(ACode));
end;

{ ---- tables ---- }

procedure TWp6Reader.AddTblPend(ACode: TInlineElement);
begin
  SetLength(FTblPend, Length(FTblPend) + 1);
  FTblPend[High(FTblPend)] := ACode;
end;

procedure TWp6Reader.ApplyIndents;
begin
  FWant.LeftIndent := Max(0, FColLeft + FParLeft);
  FWant.RightIndent := Max(0, FColRight + FParRight);
end;

procedure TWp6Reader.Attribute(AOn: Boolean; AAttr: Integer);
var
  Points: Double;
begin
  case AAttr of
    AttrBold, AttrItalic, AttrUnderline, AttrDoubleUnderline, AttrSuperscript, 0 .. 4:
      FlushText;
  else
    Exit;
  end;
  case AAttr of
    AttrBold: FWant.Bold := AOn;
    AttrItalic: FWant.Italic := AOn;
    AttrUnderline, AttrDoubleUnderline: FWant.Underline := AOn;
    AttrSuperscript: FWant.Superscript := AOn;
    0 .. 4:
      if not AOn then
        FWant.FontSize := FCurSize
      else if not FHaveCurSize then
        FWant.FontSize := RelativeSize(SizePercent[AAttr])
      else
      begin
        { Relative to the font size in effect, as WordPerfect does. }
        if FCurSize.Mode = fsmRelative then
          Points := FDoc.Defaults.BaseFontSize * FCurSize.Value / 100
        else
          Points := FCurSize.Value;
        Points := Points * SizePercent[AAttr] / 100;
        FWant.FontSize := AbsoluteSize(Round(Points * 2) / 2);
      end;
  end;
end;

{ The cell information in an end-of-line group's non-deletable data: the
  "line off" flags (left 1, right 2, top 4, bottom 8), the number of
  columns it spans, and its own justification (-1: none). }
procedure TWp6Reader.CellInfo(ADataStart, ANonDeletable: Integer; out AOffBits, ASpan, AJust: Integer);
var
  Q, Stop, B, Skip: Integer;
begin
  AOffBits := 0;
  ASpan := 1;
  AJust := -1;
  if ANonDeletable < 2 then
    Exit;
  Q := ADataStart + 2 + U16(ADataStart);
  Stop := ADataStart + ANonDeletable;
  while Q < Stop do
  begin
    B := U8(Q);
    case B of
      $80: Skip := 5;
      $81, $8E, $8F: Skip := U16(Q + 1);
      $82, $83: Skip := 4;
      $84:
        begin
          { Cell information: flags (2: the cell's own justification),
            justification, vertical alignment, attributes. }
          if U8(Q + 1) and 2 <> 0 then
            AJust := U8(Q + 2) and 7;
          Skip := 9;
        end;
      $85:
        begin
          ASpan := U8(Q + 1);
          if (ASpan < 1) or (ASpan >= 128) then
            ASpan := 1;          { (128 and up: covered by the cell above) }
          Skip := 4;
        end;
      $86: Skip := 10;
      $87, $88: Skip := 6;
      $89: Skip := 11;
      $8B:
        begin
          AOffBits := U8(Q + 1);
          Skip := 3;
        end;
      $8C: Skip := 3;
      $8D: Skip := 1;
    else
      Skip := 0;
    end;
    if Skip <= 0 then
      Break;
    Q := Q + Skip;
  end;
end;

procedure TWp6Reader.CharacterGroup(ASub, ADataStart: Integer);
var
  Name: UnicodeString;
  Size: Integer;
begin
  case ASub of
    $1A, $1B:
      begin
        { Font face (matched size at +6) and font size (desired size at +0),
          both with the font descriptor as the first prefix id. }
        if ASub = $1A then
          Size := U16(ADataStart + 6)
        else
          Size := U16(ADataStart);
        if FPidCount > 0 then
        begin
          Name := FontNameFor(FFirstPid);
          if (Name <> '') and (Name <> FWant.FontFamily) then
          begin
            FlushText;
            FWant.FontFamily := Name;
          end;
        end;
        if Size > 0 then
          SetPointSize(Size / 50);
      end;
    $2A:
      begin
        CloseIfOpen;                                  { table definition on }
        FTblCollect := True;
        FTblWidths := nil;
      end;
    $2C:
      if FTblCollect and (Length(FTblWidths) < MaxTableColumns) then
      begin
        { A column: flags, then the width. }
        SetLength(FTblWidths, Length(FTblWidths) + 1);
        FTblWidths[High(FTblWidths)] := Max(1.0, WpuToPt(U16(ADataStart + 1)));
      end;
    $2B:
      if FTblCollect then
        TableDefOff;                                  { definition done: the table starts }
  end;
end;

{ Ends the paragraph if there is one; a table cell or a column break with
  nothing before it adds no empty line. }
procedure TWp6Reader.CloseIfOpen;
begin
  if not LineStart then
    CloseParagraph
  else if FTemp then
  begin
    FTemp := False;
    FWant.Alignment := FBaseAlign;
    FWant.FirstLineIndent := FBaseFirst;
    ApplyIndents;
  end;
end;

procedure TWp6Reader.CloseParagraph;
begin
  FlushText;
  if not FParOpen then
    OpenParagraph;
  FParOpen := False;
  if FTemp then
  begin
    FTemp := False;
    FWant.Alignment := FBaseAlign;
    FWant.FirstLineIndent := FBaseFirst;
    ApplyIndents;
  end;
end;

{ A hard end of column: a column break in newspaper columns; elsewhere (in
  parallel columns, which are read as plain paragraphs) it ends the
  paragraph. }
procedure TWp6Reader.ColumnBreak;
begin
  if not FNewspaper then
  begin
    CloseIfOpen;
    Exit;
  end;
  FlushText;
  OpenParagraph;
  FDoc.AppendElement(FPar, TColumnBreakElement.Create);
  CloseParagraph;
end;

procedure TWp6Reader.ColumnGroup(ASub, ADataStart, ADataEnd: Integer);
var
  M: Double;
begin
  if (FGroupFlags and FlagIgnore) <> 0 then
    Exit;
  if ASub = 2 then
    DefineColumns(ADataStart, ADataEnd);
  if not (ASub in [0, 1]) then
    Exit;
  M := WpuToPt(U16(ADataStart));
  if (M < 0) or (M > 1000) then
    Exit;
  if not FStarted then
  begin
    if ASub = 0 then
      FWant.PageSetup.MarginLeft := M
    else
      FWant.PageSetup.MarginRight := M;
    FColLeft := 0;
    FColRight := 0;
  end
  else if ASub = 0 then
    FColLeft := InColumn(M - FWant.PageSetup.MarginLeft)
  else
    FColRight := InColumn(M - FWant.PageSetup.MarginRight, True);
  if not FTemp then
    ApplyIndents;
end;

{ Define text columns (after libwpd's WP6ColumnGroup): the type (newspaper,
  balanced newspaper, parallel, parallel with block protect), a row spacing
  (16.16), the number of columns, then column and gap widths in turn, each a
  flag byte and a word: in WPU when the flag's low bit is set, otherwise a
  fraction (of 0x10000) of the width between the margins.  0 or 1 columns
  ends them.  The first gap is taken for all. }
procedure TWp6Reader.DefineColumns(ADataStart, ADataEnd: Integer);
var
  Kind, N, Q, Flags: Integer;
  Gap, TextW: Double;
begin
  if ADataStart + 6 > ADataEnd then
    Exit;
  Kind := U8(ADataStart) and $03;
  N := U8(ADataStart + 5);
  if (N <= 1) or (Kind >= 2) then
  begin
    FWant.Columns := NoColumns;
    FNewspaper := False;
    Exit;
  end;
  Gap := 36;
  Q := ADataStart + 6 + 3;             { the first gap follows the first column }
  if Q + 3 <= ADataEnd then
  begin
    Flags := U8(Q);
    if (Flags and $01) <> 0 then
      Gap := WpuToPt(U16(Q + 1))
    else
    begin
      TextW := FWant.PageSetup.Width - FWant.PageSetup.MarginLeft - FWant.PageSetup.MarginRight;
      Gap := U16(Q + 1) / 65536 * TextW;
    end;
    if (Gap < 0) or (Gap > 1000) then
      Gap := 36;
  end;
  FWant.Columns := MakeColumnDef(Min(N, MaxColumns), Gap, Kind = 1);
  FNewspaper := True;
end;

{ Display number codes.  In a header or footer the page number becomes a
  page number code; in a note the note's own number is drawn by OpenWP, so
  WordPerfect's copy (and the space after it) is skipped.  In the body the
  text WordPerfect stored is kept. }
procedure TWp6Reader.DisplayNumber(ASub: Integer);
begin
  if not FSub then
    Exit;
  case ASub of
    $04:
      begin
        FlushText;
        OpenParagraph;
        EmitFormatting;
        FDoc.AppendElement(FPar, TPageNumberElement.Create);
        FDoc.AppendText(FPar, WideChar($FFFC));
        FHidePageNum := True;
      end;
    $05:
      FHidePageNum := False;
    $0E, $10:
      FHidePageNum := True;
    $0F, $11:
      begin
        FHidePageNum := False;
        FSkipSpace := True;
      end;
  end;
end;

{ Writes the character formatting codes that the text from here on needs. }
procedure TWp6Reader.EmitFormatting;
begin
  if FWant.FontFamily <> FState.FontFamily then
  begin
    FDoc.AppendElement(FPar, TFontFamilyElement.Create(FWant.FontFamily));
    FState.FontFamily := FWant.FontFamily;
  end;
  if not SizeEqual(FWant.FontSize, FState.FontSize) then
  begin
    FDoc.AppendElement(FPar, TFontSizeElement.Create(FWant.FontSize));
    FState.FontSize := FWant.FontSize;
  end;
  if FWant.Bold <> FState.Bold then
  begin
    FDoc.AppendElement(FPar, TToggleElement.Create(tgBold, FWant.Bold));
    FState.Bold := FWant.Bold;
  end;
  if FWant.Italic <> FState.Italic then
  begin
    FDoc.AppendElement(FPar, TToggleElement.Create(tgItalic, FWant.Italic));
    FState.Italic := FWant.Italic;
  end;
  if FWant.Underline <> FState.Underline then
  begin
    FDoc.AppendElement(FPar, TToggleElement.Create(tgUnderline, FWant.Underline));
    FState.Underline := FWant.Underline;
  end;
  if FWant.Superscript <> FState.Superscript then
  begin
    FDoc.AppendElement(FPar, TToggleElement.Create(tgSuperscript, FWant.Superscript));
    FState.Superscript := FWant.Superscript;
  end;
end;

procedure TWp6Reader.EolGroup(ASub, ADataStart, ANonDeletable: Integer);
var
  Q, Stop, B, Skip: Integer;
  KeepStyle: Boolean;
begin
  case ASub of
    $01, $02, $03:
      AddChar($20);                                   { soft end of line }
    $04, $05, $06, $17, $18, $19, $1C:
      CloseParagraph;                                 { hard return }
    $07, $08, $1A, $1B:
      ColumnBreak;                                    { hard end of column }
    $09:
      PageBreak;                                      { hard page }
    $0A .. $10:
      if FInTbl then
      begin
        CellInfo(ADataStart, ANonDeletable, B, Skip, Q);
        TableCell(ASub <> $0A, B, Skip, Q);           { table cell, or row and cell }
      end
      else
        CloseIfOpen;
    $11 .. $13:
      if FInTbl then
        TableOff
      else
        CloseIfOpen;                                  { table end }
    $14:
      begin
        { A deletable soft return is a line break inside a paragraph style
          when the "don't end the style" subfunction (0x8D) is present. }
        KeepStyle := False;
        Q := ADataStart + 2 + U16(ADataStart);
        Stop := ADataStart + ANonDeletable;
        while Q < Stop do
        begin
          B := U8(Q);
          case B of
            $80: Skip := 5;
            $81, $8E, $8F: Skip := U16(Q + 1);
            $82, $83, $85: Skip := 4;
            $84: Skip := 9;
            $86: Skip := 10;
            $87, $88: Skip := 6;
            $89: Skip := 11;
            $8B, $8C: Skip := 3;
            $8D:
              begin
                KeepStyle := True;
                Skip := 1;
              end;
          else
            Skip := 0;
          end;
          if Skip <= 0 then
            Break;
          Q := Q + Skip;
        end;
        if KeepStyle then
          CloseParagraph;
      end;
  end;
end;

{ A 16.16 fixed-point number: signed whole part in the high word. }
function TWp6Reader.Fixed1616(AIndex: Integer): Double;
begin
  Result := S16(AIndex + 2) + U16(AIndex) / $FFFF;
end;

{ A line between two cells shows when both have it; then the lines most
  cells have become the table's, and the others the cells' own. }
procedure TWp6Reader.FixTableLines;
var
  Grid: array of array of Integer;
  R, C, K, NR, NC, A, B, Best, Idx: Integer;
  Counts: array[0..15] of Integer;
  Common: TCellSides;
  Sd: TCellSide;
  On: Boolean;
begin
  NR := 0;
  NC := 0;
  for K := 0 to High(FTblCells) do
  begin
    NR := Max(NR, FTblCells[K].Row + 1);
    NC := Max(NC, FTblCells[K].Col + FTblCells[K].Span);
  end;
  Grid := nil;
  SetLength(Grid, NR, NC);
  for R := 0 to NR - 1 do
    for C := 0 to NC - 1 do
      Grid[R][C] := -1;
  { A joined cell fills every column it takes. }
  for K := 0 to High(FTblCells) do
    for C := FTblCells[K].Col to FTblCells[K].Col + FTblCells[K].Span - 1 do
      if Grid[FTblCells[K].Row][C] < 0 then
        Grid[FTblCells[K].Row][C] := K;
  for R := 0 to NR - 1 do
    for C := 0 to NC - 1 do
    begin
      A := Grid[R][C];
      if A < 0 then
        Continue;
      if C + 1 < NC then
      begin
        B := Grid[R][C + 1];
        if (B >= 0) and (B <> A) then
        begin
          On := (csRight in FTblCells[A].Sides) and (csLeft in FTblCells[B].Sides);
          if On then
          begin
            Include(FTblCells[A].Sides, csRight);
            Include(FTblCells[B].Sides, csLeft);
          end
          else
          begin
            Exclude(FTblCells[A].Sides, csRight);
            Exclude(FTblCells[B].Sides, csLeft);
          end;
        end;
      end;
      if R + 1 < NR then
      begin
        B := Grid[R + 1][C];
        if (B >= 0) and (B <> A) then
        begin
          On := (csBottom in FTblCells[A].Sides) and (csTop in FTblCells[B].Sides);
          if On then
          begin
            Include(FTblCells[A].Sides, csBottom);
            Include(FTblCells[B].Sides, csTop);
          end
          else
          begin
            Exclude(FTblCells[A].Sides, csBottom);
            Exclude(FTblCells[B].Sides, csTop);
          end;
        end;
      end;
    end;
  for K := 0 to 15 do
    Counts[K] := 0;
  for K := 0 to High(FTblCells) do
  begin
    Idx := 0;
    for Sd := Low(TCellSide) to High(TCellSide) do
      if Sd in FTblCells[K].Sides then
        Idx := Idx or (1 shl Ord(Sd));
    Inc(Counts[Idx]);
  end;
  Best := 15;
  for K := 0 to 15 do
    if Counts[K] > Counts[Best] then
      Best := K;
  Common := [];
  for Sd := Low(TCellSide) to High(TCellSide) do
    if Best and (1 shl Ord(Sd)) <> 0 then
      Include(Common, Sd);
  if FTblDefEl <> nil then
    FTblDefEl.SetLines(Common);
  for K := 0 to High(FTblCells) do
    FTblCells[K].El.SetLines(FTblCells[K].Sides <> Common, FTblCells[K].Sides);
  FTblCells := nil;
end;

{ A cell start that no text took gets an empty paragraph. }
procedure TWp6Reader.FlushTblCell;
begin
  if FTblCellPending and (Length(FTblPend) > 0) then
  begin
    OpenParagraph;
    CloseParagraph;
  end;
  FTblCellPending := False;
end;

procedure TWp6Reader.FlushText;
var
  S: UnicodeString;
begin
  if FText.Length = 0 then
    Exit;
  S := FText.ToString;
  FText.Clear;
  OpenParagraph;
  EmitFormatting;
  FDoc.AppendText(FPar, S);
end;

function TWp6Reader.FontNameFor(APid: Integer): UnicodeString;
begin
  if (APid > 0) and (APid < Length(FPackets.FontNames)) then
    Result := FPackets.FontNames[APid]
  else
    Result := '';
end;

{ A graphics rule (Box group, subgroup 3): a horizontal one becomes a
  horizontal line code in the paragraph, with its alignment, length,
  thickness and spacing.  A line set at a place down the page is put where
  the code is.  Vertical rules are not read.  The data, after the 14
  reserved bytes: the size of the positioning area, its general flags (bit
  0: vertical; bit 1: thickness set by the user), the horizontal flags
  (bits 0-1: 0 set from the page's left edge, 1 against the margins; bits
  2-4: left, right, centred, full), the horizontal position, a column, the
  vertical flags and position, then thickness, length and the spacing above
  and below, all in WordPerfect units. }
procedure TWp6Reader.GraphicsRule(ADataStart, AEnd: Integer);
var
  Q, GFlags, HFlags: Integer;
  O: THorzLineOptions;
  T: Double;

  function Pts(AWpu: Integer): Double;
  begin
    Result := AWpu * 72 / WpuPerInch;
  end;

begin
  Q := ADataStart + 14;
  if Q + 18 > AEnd then
    Exit;
  GFlags := U8(Q + 2);
  if (GFlags and 1) <> 0 then
    Exit;                                { vertical }
  HFlags := U8(Q + 3);
  O := DefaultLineOptions;
  if (HFlags and 3) = 0 then
  begin
    O.Align := laSet;
    O.Position := Pts(U16(Q + 4));
  end
  else
    case (HFlags shr 2) and 7 of
      0: O.Align := laLeft;
      1: O.Align := laRight;
      2: O.Align := laCenter;
    else
      O.Align := laFull;
    end;
  T := Pts(U16(Q + 10));
  if (T > 0) and (Abs(T - StyleThickness(lnSingle)) > 0.25) then
  begin
    if T >= 4.5 then
      O.Style := lnExtraThick
    else if T >= 2 then
      O.Style := lnThick;
    if Abs(T - StyleThickness(O.Style)) > 0.25 then
      O.Thickness := T;
  end;
  if O.Align <> laFull then
    O.Length := Pts(U16(Q + 12));
  { No spacing at all keeps the automatic room. }
  if (U16(Q + 14) <> 0) or (U16(Q + 16) <> 0) then
  begin
    O.SpaceAbove := Pts(U16(Q + 14));
    O.SpaceBelow := Pts(U16(Q + 16));
  end;
  FlushText;
  OpenParagraph;
  FDoc.AppendElement(FPar, THorzLineElement.Create(O));
end;

{ [Header A] .. [Footer B]: occurrence bits (1 odd, 2 even pages) and the
  text packet as the first prefix id; watermarks (4, 5) are skipped.  The
  code goes into the next paragraph, after its paragraph codes, so that it
  does not fix the page setup early. }
procedure TWp6Reader.HeaderFooterGroup(ASub, ADataStart: Integer);
var
  Bits: Integer;
  Occ: THFOccurrence;
  Content: TDocument;
  N: Integer;
  H: THeaderFooterElement;
begin
  if ASub > 3 then
    Exit;
  Content := nil;
  if FPidCount > 0 then
    Content := ReadSubDocument(FFirstPid);
  Bits := U8(ADataStart);
  if Content = nil then
    Occ := hoDiscontinue
  else if (Bits and 3) = 3 then
    Occ := hoEveryPage
  else if (Bits and 2) <> 0 then
    Occ := hoEvenPages
  else if (Bits and 1) <> 0 then
    Occ := hoOddPages
  else
    Occ := hoEveryPage;
  H := THeaderFooterElement.Create(THeaderFooterKind(ASub), Occ, Content);
  if LineStart then
  begin
    N := Length(FPendingCodes);
    SetLength(FPendingCodes, N + 1);
    FPendingCodes[N] := H;
  end
  else
  begin
    { In the middle of a paragraph: the code goes where it stands. }
    FlushText;
    OpenParagraph;
    FDoc.AppendElement(FPar, H);
  end;
end;

{ Left/right margin set, in WPU from the page edge.  The first one before any
  text is the page margin, later ones are indents (as in the 5.x reader). }
{ In newspaper columns WordPerfect measures margins, margin adjustments and
  indent stops across the page, so in a later column they count the columns
  before it: what is left over is the position inside the column. }
function TWp6Reader.InColumn(ARel: Double; ARight: Boolean): Double;
var
  Pitch, TextW, Off: Double;
  N, K: Integer;
begin
  Result := ARel;
  { In a table cell WordPerfect measures from the table's edge too: the
    cell's left (or right) edge is the margin. }
  if FInTbl and (FTblCol >= 0) and (FTblCol < Length(FTblWidths)) then
  begin
    Off := 0;
    if ARight then
    begin
      TextW := FWant.PageSetup.Width - FWant.PageSetup.MarginLeft - FWant.PageSetup.MarginRight;
      for K := 0 to FTblCol do
        Off := Off + FTblWidths[K];
      Off := Max(0.0, TextW - Off);
    end
    else
      for K := 0 to FTblCol - 1 do
        Off := Off + FTblWidths[K];
    if Result >= Off - 0.5 then
      Result := Max(0.0, Result - Off);
    Exit;
  end;
  N := FWant.Columns.Count;
  if not FNewspaper or (N <= 1) then
    Exit;
  TextW := FWant.PageSetup.Width - FWant.PageSetup.MarginLeft - FWant.PageSetup.MarginRight;
  Pitch := (TextW - (N - 1) * FWant.Columns.Gap) / N + FWant.Columns.Gap;
  if (Pitch > 1) and (Result >= Pitch) then
    Result := Result - Floor(Result / Pitch) * Pitch;
end;

function TWp6Reader.LineStart: Boolean;
begin
  Result := (not FParOpen) and (FText.Length = 0);
end;

{ A footnote or endnote (note group 0 or 2): its code and the object
  character its number is drawn at; the number WordPerfect stored in the
  text is skipped. }
procedure TWp6Reader.NoteOn(AEndnote: Boolean);
var
  Content: TDocument;
begin
  if FPidCount > 0 then
    Content := ReadSubDocument(FFirstPid)
  else
    Content := nil;
  if Content = nil then
    Content := NewContentDocument(FDoc.Defaults);
  FlushText;
  OpenParagraph;
  EmitFormatting;
  FDoc.AppendElement(FPar, TFootnoteElement.Create(Content, AEndnote));
  FDoc.AppendText(FPar, WideChar($FFFC));
end;

procedure TWp6Reader.OpenParagraph;
var
  D: TDocumentDefaults;
  I: Integer;
begin
  if FParOpen then
    Exit;
  if not FStarted then
  begin
    FStarted := True;
    D := FDoc.Defaults;
    D.PageSetup := FWant.PageSetup;
    FDoc.Defaults := D;
    FState := DefaultFormattingState(FDoc.Defaults);
  end;
  if FFirst then
    FFirst := False
  else
    FDoc.AppendParagraph;
  FPar := FDoc.Paragraphs[FDoc.ParagraphCount - 1];
  FParOpen := True;
  { Table codes go first. }
  for I := 0 to High(FTblPend) do
    FDoc.AppendElement(FPar, FTblPend[I]);
  FTblPend := nil;
  FTblCellPending := False;

  if not PageSetupEquals(FWant.PageSetup, FState.PageSetup) then
  begin
    FDoc.AppendElement(FPar, TPageSetupElement.Create(FWant.PageSetup));
    FState.PageSetup := FWant.PageSetup;
  end;
  if not ColumnDefEquals(FWant.Columns, FState.Columns) then
  begin
    FDoc.AppendElement(FPar, TColumnsElement.Create(FWant.Columns));
    FState.Columns := FWant.Columns;
  end;
  if FWant.Alignment <> FState.Alignment then
  begin
    FDoc.AppendElement(FPar, TAlignmentElement.Create(FWant.Alignment));
    FState.Alignment := FWant.Alignment;
  end;
  if (Abs(FWant.LeftIndent - FState.LeftIndent) > 1e-6) or
    (Abs(FWant.RightIndent - FState.RightIndent) > 1e-6) or
    (Abs(FWant.FirstLineIndent - FState.FirstLineIndent) > 1e-6) then
  begin
    FDoc.AppendElement(FPar, TIndentElement.Create(FWant.LeftIndent, FWant.RightIndent,
      FWant.FirstLineIndent));
    FState.LeftIndent := FWant.LeftIndent;
    FState.RightIndent := FWant.RightIndent;
    FState.FirstLineIndent := FWant.FirstLineIndent;
  end;
  if (Abs(FWant.LineSpacing - FState.LineSpacing) > 1e-6) or
    (Abs(FWant.SpaceAfter - FState.SpaceAfter) > 1e-6) then
  begin
    FDoc.AppendElement(FPar, TSpacingElement.Create(FState.SpaceBefore, FWant.SpaceAfter,
      FWant.LineSpacing));
    FState.LineSpacing := FWant.LineSpacing;
    FState.SpaceAfter := FWant.SpaceAfter;
  end;
  if not TabSetEqual(FWant.TabStops, FState.TabStops) then
  begin
    FDoc.AppendElement(FPar, TTabSetElement.Create(FWant.TabStops));
    FState.TabStops := CopyTabSet(FWant.TabStops);
  end;
  for I := 0 to High(FPendingCodes) do
    FDoc.AppendElement(FPar, FPendingCodes[I]);
  FPendingCodes := nil;
end;

procedure TWp6Reader.PageBreak;
begin
  FlushText;
  OpenParagraph;
  FDoc.AppendElement(FPar, TPageBreakElement.Create);
  CloseParagraph;
end;

procedure TWp6Reader.PageGroup(ASub, ADataStart: Integer);
var
  L, W, N: Integer;
  Parts: TSuppressSet;
  C: TPageNumberingElement;
begin
  case ASub of
    $02:
      begin
        { Suppress: the bits as in 5.x.  Placed as a header code is. }
        Parts := SuppressFromBits(U8(ADataStart));
        if Parts <> [] then
        begin
          C := TPageNumberingElement.CreateSuppress(Parts);
          if LineStart then
          begin
            N := Length(FPendingCodes);
            SetLength(FPendingCodes, N + 1);
            FPendingCodes[N] := C;
          end
          else
          begin
            FlushText;
            OpenParagraph;
            FDoc.AppendElement(FPar, C);
          end;
        end;
      end;
    $00:
      FWant.PageSetup.MarginTop := WpuToPt(U16(ADataStart));
    $01:
      FWant.PageSetup.MarginBottom := WpuToPt(U16(ADataStart));
    $11:
      begin
        { Form: 3 bytes of hash, length, width, type, orientation. }
        L := U16(ADataStart + 3);
        W := U16(ADataStart + 5);
        if (L > 0) and (W > 0) and (L < $FFFF) and (W < $FFFF) then
        begin
          FWant.PageSetup.Height := WpuToPt(L);
          FWant.PageSetup.Width := WpuToPt(W);
        end;
      end;
  end;
end;

procedure TWp6Reader.ParagraphGroup(ASub, ADataStart, ANonDeletable: Integer);
var
  V: Double;
begin
  case ASub of
    $01:
      begin
        V := Round(Fixed1616(ADataStart) * 100) / 100;
        if (V >= 0.1) and (V <= 10) then
          FWant.LineSpacing := V;
      end;
    $04:
      ReadTabSet(ADataStart, ADataStart + ANonDeletable);
    $05:
      begin
        case U8(ADataStart) of
          1, 4, 5: FBaseAlign := paJustify;
          2: FBaseAlign := paCenter;
          3: FBaseAlign := paRight;
        else
          FBaseAlign := paStart;
        end;
        if not FTemp then
          FWant.Alignment := FBaseAlign;
      end;
    $0A:
      begin
        { Spacing after a paragraph: a multiple of the line, and from 6.1 on
          the same distance in WPU, which is preferred. }
        if ANonDeletable >= 6 then
          V := WpuToPt(U16(ADataStart + 4))
        else
          V := (Fixed1616(ADataStart) - 1) * FDoc.Defaults.BaseFontSize;
        if (V >= 0) and (V < 720) then
          FWant.SpaceAfter := Round(V * 100) / 100;
      end;
    $0B:
      begin
        FBaseFirst := WpuToPt(S16(ADataStart));
        if not FTemp then
          FWant.FirstLineIndent := FBaseFirst;
      end;
    $0C, $0D:
      begin
        { WordPerfect starts a new paragraph here when one is open. }
        if not LineStart then
          CloseParagraph;
        if ASub = $0C then
          FParLeft := InColumn(WpuToPt(S16(ADataStart)))
        else
          FParRight := InColumn(WpuToPt(S16(ADataStart)), True);
        if not FTemp then
          ApplyIndents;
      end;
  end;
end;

procedure TWp6Reader.ParseBody(AStart: Integer);
var
  P, B, Next, Sub, DS, ND, Size, Sz: Integer;
begin
  FWant := DefaultFormattingState(FDoc.Defaults);
  FState := FWant;
  FDefaultSize := FWant.FontSize;
  FCurSize := FDefaultSize;
  FBaseAlign := FWant.Alignment;
  FBaseFirst := FWant.FirstLineIndent;
  FFirst := True;

  P := AStart;
  while P < FEnd do
  begin
    B := FData[P];
    Next := P + 1;
    if FUndo and (B <> FixUndo) then
    begin
      { Deleted text kept for undo: skip whole groups, look only for its end. }
      if (B >= $D0) and (B <= $EF) then
      begin
        if VarGroup(P, Sub, DS, ND, Size) then
          Next := P + Size;
      end
      else if (B >= $F0) and (B <= $FE) then
      begin
        Sz := FixedGroupSize[B];
        if (P + Sz <= FEnd) and (U8(P + Sz - 1) = B) then
          Next := P + Sz;
      end;
      P := Next;
      Continue;
    end;
    case B of
      $01 .. $20:
        AddChar(BodyLowChars[B]);
      $21 .. $7F:
        AddChar(B);
      $80 .. $CF:
        SingleByte(B);
      $D0 .. $EF:
        if VarGroup(P, Sub, DS, ND, Size) then
        begin
          Next := P + Size;
          case B of
            GrpEol: EolGroup(Sub, DS, ND);
            GrpPage: if not FSub then PageGroup(Sub, DS);
            GrpColumn: if not FSub then ColumnGroup(Sub, DS, Next);
            GrpHeaderFooter: if not FSub then HeaderFooterGroup(Sub, DS);
            GrpDisplayNumber: DisplayNumber(Sub);
            GrpParagraph: ParagraphGroup(Sub, DS, ND);
            GrpCharacter: CharacterGroup(Sub, DS);
            GrpNote:
              case Sub of
                0, 2:
                  begin
                    if FNoteDepth = 0 then
                      NoteOn(Sub = 2);
                    Inc(FNoteDepth);
                  end;
                1, 3: if FNoteDepth > 0 then Dec(FNoteDepth);
              end;
            GrpStyle: StyleGroup(Sub, DS);
            GrpTab: TabGroup(Sub, DS, Size);
            GrpBox: if Sub = 3 then GraphicsRule(DS, Next - 3);
          end;
        end;
      $F0 .. $FE:
        begin
          Sz := FixedGroupSize[B];
          if (P + Sz <= FEnd) and (U8(P + Sz - 1) = B) then
          begin
            Next := P + Sz;
            case B of
              FixExtChar:
                AddChar(Wp6CharToUnicode(U8(P + 2), U8(P + 1)));
              FixUndo:
                case U8(P + 1) of
                  0: FUndo := True;
                  1: FUndo := False;
                end;
              FixAttrOn: Attribute(True, U8(P + 1));
              FixAttrOff: Attribute(False, U8(P + 1));
            end;
          end;
        end;
    end;
    P := Next;
  end;
  FlushText;
  if FParOpen then
    CloseParagraph;
  if FInTbl then
  begin
    { A table running to the end of the document. }
    TableSpanCells;
    FlushTblCell;
    FixTableLines;
    FInTbl := False;
  end;
  if (not FStarted) or (Length(FPendingCodes) > 0) or (Length(FTblPend) > 0) then
    OpenParagraph;
  FDoc.Normalize;
end;

{ The prefix area: an index of packets.  Only fonts are needed: the names of
  the font descriptors, and the initial (default) font and size. }
procedure TWp6Reader.ReadPrefix;
var
  IndexAt, Count, I, Entry, Off, Size, Len, K, W, InitialAt: Integer;
  Name: UnicodeString;
  Cp: Cardinal;
  D: TDocumentDefaults;
begin
  IndexAt := U16(14);
  if IndexAt < 16 then
    IndexAt := 16;
  Count := U16(IndexAt + 2);
  if (Count <= 1) or (IndexAt + 14 + (Count - 1) * 14 > FEnd) then
    Exit;
  SetLength(FPackets.FontNames, Count);
  SetLength(FPackets.Kinds, Count);
  SetLength(FPackets.Offsets, Count);
  SetLength(FPackets.Sizes, Count);
  InitialAt := -1;
  for I := 1 to Count - 1 do
  begin
    Entry := IndexAt + 14 * I;
    Size := Integer(U32(Entry + 6));
    Off := Integer(U32(Entry + 10));
    FPackets.Kinds[I] := -1;
    if (Size <= 0) or (Off < 16) or (Off >= FEnd) or (Size > FEnd - Off) then
      Continue;
    FPackets.Kinds[I] := U8(Entry + 1);
    FPackets.Offsets[I] := Off;
    FPackets.Sizes[I] := Size;
    case U8(Entry + 1) of
      PktFontDescriptor:
        if Size >= 24 then
        begin
          Len := U16(Off + 22) div 2;
          if Len > (Size - 24) div 2 then
            Len := (Size - 24) div 2;
          Name := '';
          for K := 0 to Len - 1 do
          begin
            W := U16(Off + 24 + K * 2);
            if W = 0 then
              Break;
            Cp := Wp6CharToUnicode(W shr 8, W and $FF);
            if (Cp > 0) and (Cp < $10000) then
              Name := Name + WideChar(Cp);
          end;
          FPackets.FontNames[I] := CleanFontName(Name);
        end;
      PktInitialFont:
        if Size >= 6 then
          InitialAt := Off;
    end;
  end;
  if InitialAt >= 0 then
  begin
    D := FDoc.Defaults;
    Name := FontNameFor(U16(InitialAt + 2));
    if Name <> '' then
      D.FontFamily := Name;
    K := U16(InitialAt + 4);
    if (K >= 50 * 4) and (K <= 50 * 144) then
      D.BaseFontSize := Round(K / 50 * 2) / 2;
    FDoc.Defaults := D;
  end;
end;

{ A header's, footer's or note's text, read by a reader of its own that
  shares this file's packets; nil when the packet is missing or empty. }
function TWp6Reader.ReadSubDocument(APid: Integer): TDocument;
var
  Bytes: TBytes;
  R: TWp6Reader;
  ROwner: specialize TOwned<TWp6Reader>;
begin
  Result := nil;
  Bytes := TextPacket(APid);
  if Length(Bytes) = 0 then
    Exit;
  Result := NewContentDocument(FDoc.Defaults);
  R := ROwner.Own(TWp6Reader.Create(Result, Bytes));
  R.FFile := FFile;
  R.FPackets := FPackets;
  R.FSub := True;
  R.RunSub;
end;

procedure TWp6Reader.ReadTabSet(ADataStart, ADataEnd: Integer);
var
  Stops: array of TTabStop;
  N, I, Count, Q, T, V: Integer;
  Adjust, Pos, Step, Base: Double;
  Relative, Grid: Boolean;
  Kind: TTabKind;
  TS: TTabSet;
begin
  Relative := U8(ADataStart) <> 0;
  if Relative then
    Adjust := WpuToPt(U16(ADataStart + 1))
  else
    Adjust := 0;
  Count := U8(ADataStart + 3);
  Q := ADataStart + 4;
  N := 0;
  Stops := nil;
  Step := 0;
  for I := 0 to Count - 1 do
  begin
    if Q + 3 > ADataEnd then
      Break;
    T := U8(Q);
    V := U16(Q + 1);
    Q := Q + 3;
    if (T and $80) <> 0 then
    begin
      { Repeat the last stop every V, (T and $7F) times: a repeating tab set. }
      if ((T and $7F) > 0) and (V > 0) then
      begin
        Step := WpuToPt(V);
        Break;
      end;
      Continue;
    end;
    if V = $FFFF then
      Continue;
    case T and $0F of
      1: Kind := tkCenter;
      2: Kind := tkRight;
      3: Kind := tkDecimal;
    else
      Kind := tkLeft;                       { left, and bar tabs }
    end;
    { Positions are from the page edge, or from the paragraph margin when
      the set is relative (stored absolute with the margin as the adjust). }
    if Relative then
      Pos := WpuToPt(V) - Adjust + FWant.LeftIndent
    else
      Pos := WpuToPt(V) - FWant.PageSetup.MarginLeft;
    if Pos <= 0.01 then
      Continue;
    SetLength(Stops, N + 1);
    Stops[N].Pos := Pos;
    Stops[N].Kind := Kind;
    Stops[N].Leader := (T and $10) <> 0;
    Inc(N);
  end;

  TS := EmptyTabSet;
  { An evenly spaced run of plain left tabs is "repeating tabs". }
  Grid := (N >= 3) or ((N >= 1) and (Step > 0));
  if Grid and (N > 0) then
  begin
    Base := Stops[0].Pos;
    if Step <= 0 then
      Step := Base;
    for I := 0 to N - 1 do
      if (Stops[I].Kind <> tkLeft) or Stops[I].Leader or
        (Abs(Stops[I].Pos - Base - Step * I) > 1.0) or (Abs(Base - Step) > 1.0) then
      begin
        Grid := False;
        Break;
      end;
  end;
  if Grid and (Step > 0) then
  begin
    if Abs(Step - FDoc.Defaults.DefaultTabInterval) > 0.5 then
      TS.RepeatEvery := Step;
  end
  else
  begin
    SetLength(TS.Stops, N);
    for I := 0 to N - 1 do
      TS.Stops[I] := Stops[I];
    if (Step > 0) and ((N > 0) or (Abs(Step - FDoc.Defaults.DefaultTabInterval) > 0.5)) then
      TS.RepeatEvery := Step;
  end;
  FWant.TabStops := TS;
end;

procedure TWp6Reader.Run;
var
  Start: Integer;
begin
  Start := Integer(U32(4));
  if (Start < 16) or (Start > FEnd) then
    raise EWpdError.Create(rsErrTheWordPerfectFileHasNoDocument);
  FDoc.ClearContent;
  FDoc.Sheet := NoSheet;
  FDoc.Defaults := StandardDefaults;
  FDoc.FootnoteStyle := psArabic;
  FDoc.EndnoteStyle := psLowerRoman;
  ReadPrefix;
  ParseBody(Start);
end;

procedure TWp6Reader.RunSub;
begin
  ParseBody(0);
end;

function TWp6Reader.S16(AIndex: Integer): Integer;
begin
  Result := SmallInt(Word(U16(AIndex)));
end;

{ The current paragraph gets its own alignment or indent; the lasting values
  come back when it ends. }
procedure TWp6Reader.SaveTemp;
begin
  FTemp := True;
end;

procedure TWp6Reader.SetPointSize(APoints: Double);
begin
  if (APoints < 1) or (APoints > 1000) then
    Exit;
  FlushText;
  APoints := Round(APoints * 2) / 2;
  { The base size stays "100%", so that the document needs no size code. }
  if Abs(APoints - FDoc.Defaults.BaseFontSize) < 0.01 then
    FCurSize := RelativeSize(100)
  else
    FCurSize := AbsoluteSize(APoints);
  FHaveCurSize := True;
  FWant.FontSize := FCurSize;
end;

procedure TWp6Reader.SingleByte(B: Integer);
begin
  case B of
    $80: AddChar($20);                               { soft space }
    $81: AddChar($A0);                               { hard space }
    $82, $83: AddChar($AD);                          { soft hyphen }
    $84: AddChar($2011);                             { hard hyphen }
    $CD, $CE, $CF: AddChar($20);                     { soft end of line }
    $87, $B7, $B8, $B9, $CA, $CB, $CC:
      CloseParagraph;                                { hard return }
    $B4, $C7:
      PageBreak;                                     { hard page }
    $B5, $B6, $C8, $C9:
      ColumnBreak;                                   { hard end of column }
    $BD .. $BF:
      if FInTbl then TableOff else CloseIfOpen;     { table end }
    $C0 .. $C5:
      if FInTbl then TableCell(True, 0, 1) else CloseIfOpen;   { row }
    $C6:
      if FInTbl then TableCell(False, 0, 1) else CloseIfOpen;  { cell }
  end;
end;

procedure TWp6Reader.StyleGroup(ASub, ADataStart: Integer);
begin
  case ASub of
    $04:
      { A paragraph style begins: it starts a new paragraph. }
      if not LineStart then
        CloseParagraph;
    $08: FStyleEnd := True;
    $09: FStyleEnd := False;
    $0A: FGlobalNote := U8(ADataStart + 2) in [SysStyleFootnote, SysStyleEndnote];
    $0B: FGlobalNote := False;
  end;
end;

procedure TWp6Reader.TabGroup(ASub, ADataStart, ASize: Integer);
var
  Kind, Raw: Integer;
  Pos, Target: Double;
  Known: Boolean;
begin
  if (FGroupFlags and FlagIgnore) <> 0 then
    Exit;
  if TextHidden then
    Exit;
  Kind := (ASub and $F8) shr 3;
  { Where the tab lands, in WPU from the page edge (libwpd's findings). }
  if (ASub and $C0) = 0 then
    Raw := U16(ADataStart)
  else if (ASize >= 12) and (ASize <= 18) then
    Raw := U16(ADataStart + ASize - 12)
  else if ASize > 18 then
    Raw := U16(ADataStart + 6)
  else
    Raw := 0;
  Known := (Raw > 0) and (Raw < $FFFE);
  Pos := InColumn(WpuToPt(Raw) - FWant.PageSetup.MarginLeft);

  if LineStart then
    case Kind of
      TabCenterMargins, TabCenterHere:
        begin
          SaveTemp;
          FWant.Alignment := paCenter;
          Exit;
        end;
      TabFlushRight:
        begin
          SaveTemp;
          FWant.Alignment := paRight;
          Exit;
        end;
      TabLeftIndent, TabLeftRightIndent:
        begin
          SaveTemp;
          if Known then
            Target := Max(0, Pos)
          else
            Target := FWant.LeftIndent + 36;
          if Kind = TabLeftRightIndent then
            FWant.RightIndent := FWant.RightIndent + (Target - FWant.LeftIndent);
          FWant.LeftIndent := Target;
          { The first line starts at the indent too. }
          FWant.FirstLineIndent := 0;
          Exit;
        end;
      TabBack:
        begin
          { Hanging indent: the first line goes back to the stop. }
          SaveTemp;
          if Known then
            FWant.FirstLineIndent := Min(0, Pos - FWant.LeftIndent)
          else
            FWant.FirstLineIndent := -36;
          Exit;
        end;
    end;
  if Kind = TabBack then
    Exit;
  AddChar(9);
  if Kind = TabBar then
    AddChar(Ord('|'));
end;

procedure TWp6Reader.TableCell(ANewRow: Boolean; AOffBits, ASpan, AJust: Integer);
var
  C: TTableCellElement;
  Sides: TCellSides;
begin
  CloseIfOpen;
  TableSpanCells;
  FlushTblCell;
  { A cell's own justification holds for that cell. }
  case AJust of
    -1: FWant.Alignment := FBaseAlign;
    1, 4, 5: FWant.Alignment := paJustify;
    2: FWant.Alignment := paCenter;
    3: FWant.Alignment := paRight;
  else
    FWant.Alignment := paStart;
  end;
  if ANewRow or (FTblRow < 0) then
  begin
    AddTblPend(TTableRowElement.Create);
    Inc(FTblRow);
    FTblCol := 0;
  end
  else
    Inc(FTblCol);
  Sides := AllCellSides;
  if AOffBits and 1 <> 0 then Exclude(Sides, csLeft);
  if AOffBits and 2 <> 0 then Exclude(Sides, csRight);
  if AOffBits and 4 <> 0 then Exclude(Sides, csTop);
  if AOffBits and 8 <> 0 then Exclude(Sides, csBottom);
  if (Length(FTblWidths) > 0) and (FTblCol + ASpan > Length(FTblWidths)) then
    ASpan := Max(1, Length(FTblWidths) - FTblCol);
  C := TTableCellElement.Create(False, [], ASpan);
  AddTblPend(C);
  SetLength(FTblCells, Length(FTblCells) + 1);
  FTblCells[High(FTblCells)].El := C;
  FTblCells[High(FTblCells)].Row := FTblRow;
  FTblCells[High(FTblCells)].Col := FTblCol;
  FTblCells[High(FTblCells)].Span := ASpan;
  FTblCells[High(FTblCells)].Sides := Sides;
  FTblCellPending := True;
  FTblCol := FTblCol + ASpan - 1;          { the next cell starts after it }
end;

procedure TWp6Reader.TableDefOff;
begin
  FTblCollect := False;
  if Length(FTblWidths) = 0 then
    Exit;
  if FInTbl then
    TableOff;
  FTblDefEl := TTableDefElement.Create(MakeTableDef(FTblWidths, AllCellSides));
  AddTblPend(FTblDefEl);
  FInTbl := True;
  FTblRow := -1;
  FTblCol := -1;
  FSpanExtra := 0;
  FTblCells := nil;
end;

procedure TWp6Reader.TableOff;
begin
  if not FInTbl then
    Exit;
  CloseIfOpen;
  TableSpanCells;
  FlushTblCell;
  FixTableLines;
  FInTbl := False;
  FWant.Alignment := FBaseAlign;
  AddTblPend(TTableOffElement.Create);
end;

{ (Kept for the places that end a cell: a joined cell needs nothing more.) }
procedure TWp6Reader.TableSpanCells;
begin
  FSpanExtra := 0;
end;

function TWp6Reader.TextHidden: Boolean;
begin
  Result := (FNoteDepth > 0) or FStyleEnd or FGlobalNote or FHidePageNum;
end;

{ The text stream of a general text packet: a block count, 4 bytes, the
  block sizes, then the blocks one after another. }
function TWp6Reader.TextPacket(APid: Integer): TBytes;
var
  Off, Size, Count, I, Total, At, Len: Integer;

  function F8(AIndex: Integer): Integer;
  begin
    if (AIndex >= 0) and (AIndex < Length(FFile)) then
      Result := FFile[AIndex]
    else
      Result := 0;
  end;

  function F32(AIndex: Integer): Integer;
  begin
    Result := F8(AIndex) or (F8(AIndex + 1) shl 8) or (F8(AIndex + 2) shl 16) or
      (F8(AIndex + 3) shl 24);
  end;

begin
  Result := nil;
  if (APid <= 0) or (APid >= Length(FPackets.Kinds)) or
    (FPackets.Kinds[APid] <> PktGeneralText) then
    Exit;
  Off := FPackets.Offsets[APid];
  Size := FPackets.Sizes[APid];
  Count := F8(Off) or (F8(Off + 1) shl 8);
  if (Count < 1) or (6 + 4 * Count > Size) then
    Exit;
  Total := 0;
  for I := 0 to Count - 1 do
  begin
    Len := F32(Off + 6 + 4 * I);
    if (Len < 0) or (Len > Size) then
      Exit;
    Total := Total + Len;
  end;
  At := Off + 6 + 4 * Count;
  if (Total <= 0) or (At + Total > Off + Size) or (At + Total > Length(FFile)) then
    Exit;
  SetLength(Result, Total);
  Move(FFile[At], Result[0], Total);
end;

function TWp6Reader.U16(AIndex: Integer): Integer;
begin
  Result := U8(AIndex) or (U8(AIndex + 1) shl 8);
end;

function TWp6Reader.U32(AIndex: Integer): Cardinal;
begin
  Result := Cardinal(U16(AIndex)) or (Cardinal(U16(AIndex + 2)) shl 16);
end;

function TWp6Reader.U8(AIndex: Integer): Integer;
begin
  if (AIndex >= 0) and (AIndex < FEnd) then
    Result := FData[AIndex]
  else
    Result := 0;
end;

{ Checks a variable-length group at AIndex and reads its header:
  [id][sub][size:2][flags]([n][n prefix ids:2])[non-deletable size:2]data..[size:2][id] }
function TWp6Reader.VarGroup(AIndex: Integer; out ASub, ADataStart, ANonDeletable,
  ASize: Integer): Boolean;
var
  Q: Integer;
begin
  Result := False;
  ASub := U8(AIndex + 1);
  ASize := U16(AIndex + 2);
  ADataStart := 0;
  ANonDeletable := 0;
  if (ASize < 8) or (AIndex + ASize > FEnd) then
    Exit;
  if (U16(AIndex + ASize - 3) <> ASize) or (U8(AIndex + ASize - 1) <> U8(AIndex)) then
    Exit;
  FGroupFlags := U8(AIndex + 4);
  Q := AIndex + 5;
  FPidCount := 0;
  FFirstPid := 0;
  if (FGroupFlags and FlagPrefixIds) <> 0 then
  begin
    FPidCount := U8(Q);
    Inc(Q);
    if FPidCount > 0 then
      FFirstPid := U16(Q);
    Q := Q + 2 * FPidCount;
  end;
  ANonDeletable := U16(Q);
  ADataStart := Q + 2;
  if ADataStart > AIndex + ASize - 3 then
    Exit;
  if ADataStart + ANonDeletable > AIndex + ASize - 3 then
    ANonDeletable := AIndex + ASize - 3 - ADataStart;
  Result := True;
end;

destructor TWp6Reader.Destroy;
var
  I: Integer;
begin
  for I := 0 to High(FPendingCodes) do
    FPendingCodes[I].Free;
  for I := 0 to High(FTblPend) do
    FTblPend[I].Free;
  FText.Free;
  inherited Destroy;
end;

procedure LoadDocumentFromWp6Data(Doc: TDocument; const AData: TBytes);
var
  R: TWp6Reader;
  ROwner: specialize TOwned<TWp6Reader>;
begin
  R := ROwner.Own(TWp6Reader.Create(Doc, AData));
  R.Run;
end;

end.
