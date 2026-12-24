unit wpdformat;

{ WordPerfect 5.x (.wpd) import and export.

  Scope, stated plainly:
    * Written files use the WordPerfect 5.1 body format: a 16-byte header, then
      the document stream directly (no prefix area, no fonts-used packet).
    * Read files may be WordPerfect 5.x (major version 0 in the header) or
      WordPerfect 6 and later (major version 2), which use a different, much
      larger format and are read by Wp6Format.
    * Carried both ways: text, bold, italic, underline, relative sizes
      (fine .. extra large), left/right margins, line spacing, justification,
      tab sets (with decimal and dot-leader stops), page size and margins,
      hard page breaks, the common extended characters.
    * Tables both ways: column widths, rows and cells, joined cells too
      ([Tbl Def], the table's row, cell and end codes, after libwpd's
      WP5DefinitionGroup and WP5TableEOLGroup).  libwpd gives every WordPerfect 5 cell all four
      lines and reads no line settings, so cell lines are not written (the
      file has the default all lines) and read tables have all lines.
      Indents inside cells are not written.
    * Not carried: font faces, paragraph spacing before/after, first-line
      indent, language and text direction, and graphics (skipped on
      import).  Columns are not written
      either (libwpd, the format reference, does not read WordPerfect 5.x
      column codes, so a written one could not be checked); the text comes
      out in one column and column breaks are left out.  WordPerfect 6 files
      bring their newspaper columns in (see Wp6Format).
    * Headers, footers and footnotes both ways ([Header A] .. [Footer B]
      with their occurrence, after libwpd's WP5HeaderFooterGroup and
      WP5FootnoteEndnoteGroup), endnotes too.  Their text
      is written as WordPerfect keeps it inside the code, with ^B for the page
      number in a header or footer.  LibreOffice (libwpd) reads them all
      back but skips ^B, so its headers show no page number.
    * The Suppress code both ways (page format group 7: the old and the new
      bits, 1 page number, 4 and 8 header A and B, 16 and 32 footer A and B).
      Page numbering itself is not written: libwpd reads no 5.x page number
      code.  libwpd knows pages only from page break codes, and only hard
      ones are written, so it hides a suppressed header up to the next hard
      page break.
    * Written files were checked against libwpd (LibreOffice's WordPerfect
      import); they have not been opened in WordPerfect itself. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, DocumentTokens, DocumentModel;

const
  WpdExtension = '.wpd';

type
  EWpdError = class(Exception);

{ Writes the document to AStream.  Returns the number of characters that have
  no WordPerfect equivalent (written as "?"). }
function BuildWpdStream(Doc: TDocument; AStream: TStream): Integer;
function SaveDocumentAsWpd(Doc: TDocument; const AFileName: string): Integer;

{ Replaces the document's content.  Reads WordPerfect 5.x and WordPerfect 6
  and later; raises EWpdError for anything else. }
procedure LoadDocumentFromWpdStream(Doc: TDocument; AStream: TStream);
procedure LoadDocumentFromWpd(Doc: TDocument; const AFileName: string);

{ A WordPerfect suppress code's bits (5.x and 6 alike; 2, the number at the
  bottom centre instead, and the watermarks of 6 are not kept). }
function SuppressBits(AParts: TSuppressSet): Integer;
function SuppressFromBits(ABits: Integer): TSuppressSet;

implementation

uses
  OwnedObjects, Math, Formatting, WpdCharset, SheetForms, Wp6Format, ListNumbering, CoreStrings;

type
  TGroupBytes8 = array[0..7] of Byte;
  TFormBytes = array[0..193] of Byte;
  TTabSetBytes = array[0..203] of Byte;
  TFileHeader = array[0..15] of Byte;

const
  WpuPerInch = 1200;

  { Total size of each fixed-length group 0xC0..0xCF, both group bytes included. }
  FixedGroupSize: array[0..15] of Integer = (4, 9, 11, 3, 3, 5, 6, 7, 4, 5, 6, 6, 8, 10, 10, 12);

  GrpPageFormat = $D0;
  GrpDefinition = $D2;          { subgroup $0B: define tables }
  GrpHeaderFooter = $D5;        { subgroups: 0 header A, 1 B, 2 footer A, 3 B }
  GrpNote = $D6;                { subgroups: 0 footnote, 1 endnote }
  GrpTableEol = $DC;            { subgroups: 0 cell, 1 row, 2 table off }
  GrpTableEop = $DD;            { the same at the end of a page: 1, 3 row, 2 off }
  SubDefineTables = $0B;

  SubLeftRight = $01;
  SubSpacing = $02;
  SubTabSet = $04;
  SubTopBottom = $05;
  SubJustify = $06;
  SubSuppress = $07;            { the old and the new suppress bits }
  SubForm = $0B;

  { A header or footer's occurrence byte (libwpd's WP5HeaderFooterGroup);
    none of them ends it. }
  OccAll = $01;
  OccOdd = $02;
  OccEven = $04;
  { The bytes before the text: a header or footer has 7, the occurrence and
    10 more; a footnote its flags, number (2), the count of pages it runs on
    after the first (0) and 2 * (that + 1) + 9 more. }
  HFTextAt = 18;
  NoteTextAt = 15;
  EndnoteTextAt = 7;            { flags, number, 4 bytes, then the text }
  PageNumberChar = $02;   { ^B: the page number, in a header or footer }

  AttrExtraLarge = 0;   { 1 very large, 2 large, 3 small: not used }
  AttrFine = 4;
  AttrSuperscript = 5;
  AttrItalic = $08;
  AttrDoubleUnderline = $0B;
  AttrBold = $0C;
  AttrUnderline = $0E;

  { Relative size attributes as percentages, indexed by attribute number. }
  SizePercent: array[0..4] of Double = (200, 150, 120, 80, 60);

function PtToWpu(APoints: Double): Integer;
begin
  Result := Round(APoints * WpuPerInch / 72);
  if Result < 0 then
    Result := 0;
  if Result > $FFFE then
    Result := $FFFE;
end;

function SizeEqual(const A, B: TFontSize): Boolean;
begin
  Result := (A.Mode = B.Mode) and (Abs(A.Value - B.Value) < 1e-9);
end;

function WpuToPt(AWpu: Integer): Double;
begin
  Result := AWpu * 72 / WpuPerInch;
end;

{ =================================================================== }
{ writer                                                               }
{ =================================================================== }

type
  TWpdWriter = class
  private
    FAlignCode: Integer;
    FBold, FItalic, FUnder, FSuper: Boolean;
    FDoc: TDocument;
    FEndNumber: Integer;
    FHavePage: Boolean;
    FInTbl: Boolean;              { inside a table: the paragraphs are cells }
    FLine: Double;
    FMarginL, FMarginR: Integer;
    FNoteNumber: Integer;
    FOut: TStream;
    FPage: TPageSetup;
    FSizeAttr: Integer;
    FSub: Boolean;                { the text of a header, footer or note }
    FTabs: TTabSet;
    FTblCols, FTblCol: Integer;
    FUnmapped: Integer;
    procedure ParagraphFormat(const AFmt: TFormattingState);
    procedure PutAttr(AOn: Boolean; AAttr: Integer);
    procedure PutByte(AValue: Integer);
    procedure PutCodePoint(ACode: Cardinal);
    procedure PutGroup(AGroup, ASub: Integer; const AData: array of Byte);
    procedure PutText(const AText: UnicodeString);
    procedure PutU16(AValue: Integer);
    procedure PutZeros(ACount: Integer);
    function SizeAttrFor(const AState: TFormattingState): Integer;
    function SubDocumentBytes(AContent: TDocument): TBytes;
    procedure SyncAttributes(const AState: TFormattingState);
    procedure TableCodes(P: TParagraph);
    procedure WriteCell(ASpan: Integer);
    procedure WriteFootnote(E: TFootnoteElement);
    procedure WriteHeaderFooter(E: THeaderFooterElement);
    procedure WriteMargins(ALeft, ARight: Integer);
    procedure WritePageGroups(const ASetup: TPageSetup);
    procedure WriteRow;
    procedure WriteTableDef(const ADef: TTableDef);
    procedure WriteTableOff;
    procedure WriteTabSet(const ATabs: TTabSet);

  public
    constructor Create(ADoc: TDocument; AOut: TStream);
    procedure Run;
    property Unmapped: Integer read FUnmapped;
  end;

constructor TWpdWriter.Create(ADoc: TDocument; AOut: TStream);
begin
  inherited Create;
  FDoc := ADoc;
  FOut := AOut;
  FAlignCode := 0;
  FLine := 1.0;
  FTabs := EmptyTabSet;
  FSizeAttr := -1;
  FMarginL := -1;
  FMarginR := -1;
end;

procedure TWpdWriter.ParagraphFormat(const AFmt: TFormattingState);
var
  L, R, Code, Hi, Lo: Integer;
  D2: array[0..3] of Byte;
  D6: array[0..1] of Byte;
begin
  if (not FHavePage) or not PageSetupEquals(FPage, AFmt.PageSetup) then
  begin
    FPage := AFmt.PageSetup;
    FHavePage := True;
    WritePageGroups(FPage);
  end;
  L := PtToWpu(FPage.MarginLeft + Max(AFmt.LeftIndent, 0));
  R := PtToWpu(FPage.MarginRight + Max(AFmt.RightIndent, 0));
  { (WordPerfect measures margins in a cell from the page; they are left as
    they are inside a table.) }
  if not FInTbl and ((L <> FMarginL) or (R <> FMarginR)) then
    WriteMargins(L, R);

  case AFmt.Alignment of
    paJustify: Code := 1;
    paCenter: Code := 2;
    paRight: Code := 3;
  else
    Code := 0;
  end;
  if Code <> FAlignCode then
  begin
    D6[0] := FAlignCode;
    D6[1] := Code;
    PutGroup(GrpPageFormat, SubJustify, D6);
    FAlignCode := Code;
  end;

  if Abs(AFmt.LineSpacing - FLine) > 1e-9 then
  begin
    Hi := Trunc(AFmt.LineSpacing);
    Lo := Round((AFmt.LineSpacing - Hi) * 255);
    if Lo > 255 then
      Lo := 255;
    D2[0] := 0;
    D2[1] := 0;
    D2[2] := Lo;
    D2[3] := Hi;
    PutGroup(GrpPageFormat, SubSpacing, D2);
    FLine := AFmt.LineSpacing;
  end;

  if not TabSetEqual(AFmt.TabStops, FTabs) then
  begin
    WriteTabSet(AFmt.TabStops);
    FTabs := CopyTabSet(AFmt.TabStops);
  end;
end;

procedure TWpdWriter.PutAttr(AOn: Boolean; AAttr: Integer);
var
  G: Integer;
begin
  if AOn then
    G := $C3
  else
    G := $C4;
  PutByte(G);
  PutByte(AAttr);
  PutByte(G);
end;

procedure TWpdWriter.PutByte(AValue: Integer);
begin
  FOut.WriteByte(Byte(AValue and $FF));
end;

procedure TWpdWriter.PutCodePoint(ACode: Cardinal);
var
  S, C: Integer;
begin
  if ACode = $FFFC then
    Exit                 { a picture: not exported }
  else if ACode = Ord('-') then
    PutByte($A9)         { [-]: a hyphen the line may break after }
  else if ACode = $2011 then
    PutByte(Ord('-'))    { the hyphen character, which never breaks }
  else if (ACode >= $20) and (ACode < $7F) then
    PutByte(Integer(ACode))
  else if ACode = 9 then
  begin
    { [Tab]: a left tab with no recorded position. }
    PutByte($C1);
    PutZeros(7);
    PutByte($C1);
  end
  else if ACode = $A0 then
    PutByte($A0)
  else if ACode = $AD then
    PutByte($AC)
  else if ACode < $20 then
    PutByte($20)
  else if UnicodeToWpExtended(ACode, S, C) then
  begin
    PutByte($C0);
    PutByte(C);
    PutByte(S);
    PutByte($C0);
  end
  else
  begin
    PutByte(Ord('?'));
    Inc(FUnmapped);
  end;
end;

procedure TWpdWriter.PutGroup(AGroup, ASub: Integer; const AData: array of Byte);
var
  I, N: Integer;
begin
  N := Length(AData);
  PutByte(AGroup);
  PutByte(ASub);
  PutU16(N + 4);
  for I := 0 to N - 1 do
    PutByte(AData[I]);
  PutU16(N + 4);
  PutByte(ASub);
  PutByte(AGroup);
end;

procedure TWpdWriter.PutText(const AText: UnicodeString);
var
  I: Integer;
  Hi, Lo: Cardinal;
begin
  I := 1;
  while I <= Length(AText) do
  begin
    Hi := Ord(AText[I]);
    Inc(I);
    if (Hi >= $D800) and (Hi < $DC00) and (I <= Length(AText)) then
    begin
      Lo := Ord(AText[I]);
      if (Lo >= $DC00) and (Lo < $E000) then
      begin
        Hi := $10000 + ((Hi - $D800) shl 10) + (Lo - $DC00);
        Inc(I);
      end;
    end;
    PutCodePoint(Hi);
  end;
end;

procedure TWpdWriter.PutU16(AValue: Integer);
begin
  PutByte(AValue and $FF);
  PutByte((AValue shr 8) and $FF);
end;

procedure TWpdWriter.PutZeros(ACount: Integer);
begin
  while ACount > 0 do
  begin
    PutByte(0);
    Dec(ACount);
  end;
end;

function TWpdWriter.SizeAttrFor(const AState: TFormattingState): Integer;
var
  Ratio, Best, Diff: Double;
  I: Integer;
begin
  Result := -1;
  if FDoc.Defaults.BaseFontSize <= 0 then
    Exit;
  Ratio := EffectiveFontPoints(AState, FDoc.Defaults) / FDoc.Defaults.BaseFontSize * 100;
  Best := Abs(Ratio - 100);
  for I := 0 to 4 do
  begin
    Diff := Abs(Ratio - SizePercent[I]);
    if Diff < Best then
    begin
      Best := Diff;
      Result := I;
    end;
  end;
end;

function TWpdWriter.SubDocumentBytes(AContent: TDocument): TBytes;
var
  M: TMemoryStream;
  MOwner: specialize TOwned<TMemoryStream>;
  W: TWpdWriter;
  WOwner: specialize TOwned<TWpdWriter>;
  St: TFormattingState;
begin
  Result := nil;
  M := MOwner.Own(TMemoryStream.Create);
  W := WOwner.Own(TWpdWriter.Create(AContent, M));
  W.FSub := True;
  St := DefaultFormattingState(AContent.Defaults);
  W.FHavePage := True;
  W.FPage := St.PageSetup;
  W.FMarginL := PtToWpu(St.PageSetup.MarginLeft + Max(St.LeftIndent, 0));
  W.FMarginR := PtToWpu(St.PageSetup.MarginRight + Max(St.RightIndent, 0));
  W.FLine := St.LineSpacing;
  W.FTabs := CopyTabSet(St.TabStops);
  W.Run;
  Inc(FUnmapped, W.Unmapped);
  SetLength(Result, M.Size);
  if M.Size > 0 then
    Move(M.Memory^, Result[0], M.Size);
end;

procedure TWpdWriter.SyncAttributes(const AState: TFormattingState);
var
  S: Integer;
begin
  if AState.Bold <> FBold then
  begin
    PutAttr(AState.Bold, AttrBold);
    FBold := AState.Bold;
  end;
  if AState.Italic <> FItalic then
  begin
    PutAttr(AState.Italic, AttrItalic);
    FItalic := AState.Italic;
  end;
  if AState.Underline <> FUnder then
  begin
    PutAttr(AState.Underline, AttrUnderline);
    FUnder := AState.Underline;
  end;
  if AState.Superscript <> FSuper then
  begin
    PutAttr(AState.Superscript, AttrSuperscript);
    FSuper := AState.Superscript;
  end;
  S := SizeAttrFor(AState);
  if S <> FSizeAttr then
  begin
    if FSizeAttr >= 0 then
      PutAttr(False, FSizeAttr);
    if S >= 0 then
      PutAttr(True, S);
    FSizeAttr := S;
  end;
end;

{ [Footnote]: flags (0: the number is a number), the note's number, no
  further pages, 11 bytes, the text.  [Endnote] (subgroup 1): flags, number,
  4 bytes, the text.  The object character after the code, where the number
  is drawn, is not written (PutCodePoint drops U+FFFC). }
procedure TWpdWriter.WriteFootnote(E: TFootnoteElement);
var
  Text, D: TBytes;
  At, N: Integer;
begin
  if E.Endnote then
  begin
    Inc(FEndNumber);
    N := FEndNumber;
    At := EndnoteTextAt;
  end
  else
  begin
    Inc(FNoteNumber);
    N := FNoteNumber;
    At := NoteTextAt;
  end;
  Text := SubDocumentBytes(E.Content);
  if At + Length(Text) + 4 > $FFFF then
    Exit;
  D := nil;
  SetLength(D, At + Length(Text));
  FillChar(D[0], At, 0);
  D[1] := N and $FF;
  D[2] := (N shr 8) and $FF;
  if Length(Text) > 0 then
    Move(Text[0], D[At], Length(Text));
  PutGroup(GrpNote, Ord(E.Endnote), D);
end;

{ [Header A] .. [Footer B]: 7 bytes, the occurrence, 10 bytes, the text.  A
  discontinue code is occurrence 0 with no text.  A header too long for the
  group's 16-bit size is left out rather than cut. }
procedure TWpdWriter.WriteHeaderFooter(E: THeaderFooterElement);
var
  Text, D: TBytes;
  Occ: Integer;
begin
  Text := nil;
  case E.Occurrence of
    hoEveryPage: Occ := OccAll;
    hoOddPages: Occ := OccOdd;
    hoEvenPages: Occ := OccEven;
  else
    Occ := 0;
  end;
  if Occ <> 0 then
    Text := SubDocumentBytes(E.Content);
  if HFTextAt + Length(Text) + 4 > $FFFF then
    Exit;
  D := nil;
  SetLength(D, HFTextAt + Length(Text));
  FillChar(D[0], HFTextAt, 0);
  D[7] := Occ;
  if Length(Text) > 0 then
    Move(Text[0], D[HFTextAt], Length(Text));
  PutGroup(GrpHeaderFooter, Ord(E.Which), D);
end;

procedure TWpdWriter.WriteMargins(ALeft, ARight: Integer);
var
  D: TGroupBytes8;
begin
  D := Default(TGroupBytes8);
  D[4] := ALeft and $FF;
  D[5] := (ALeft shr 8) and $FF;
  D[6] := ARight and $FF;
  D[7] := (ARight shr 8) and $FF;
  PutGroup(GrpPageFormat, SubLeftRight, D);
  FMarginL := ALeft;
  FMarginR := ARight;
end;

procedure TWpdWriter.WritePageGroups(const ASetup: TPageSetup);
var
  Form: TFormBytes;
  TB: TGroupBytes8;
  L, W, T, B: Integer;
begin
  { Form: 95 bytes, length, width, 90 bytes, orientation. }
  Form := Default(TFormBytes);
  L := PtToWpu(ASetup.Height);
  W := PtToWpu(ASetup.Width);
  Form[95] := L and $FF;
  Form[96] := (L shr 8) and $FF;
  Form[97] := W and $FF;
  Form[98] := (W shr 8) and $FF;
  if ASetup.Width > ASetup.Height then
    Form[189] := 1;
  PutGroup(GrpPageFormat, SubForm, Form);
  WriteMargins(PtToWpu(ASetup.MarginLeft), PtToWpu(ASetup.MarginRight));
  TB := Default(TGroupBytes8);
  T := PtToWpu(ASetup.MarginTop);
  B := PtToWpu(ASetup.MarginBottom);
  TB[4] := T and $FF;
  TB[5] := (T shr 8) and $FF;
  TB[6] := B and $FF;
  TB[7] := (B shr 8) and $FF;
  PutGroup(GrpPageFormat, SubTopBottom, TB);
end;

procedure TWpdWriter.WriteTabSet(const ATabs: TTabSet);
var
  Pos: array of Double;
  Kind: array of TTabKind;
  Lead: array of Boolean;
  N, I, J: Integer;
  Width, Next, Step, Left: Double;
  D: TTabSetBytes;
  V: Integer;
  B: Byte;

  procedure Add(APos: Double; AKind: TTabKind; ALeader: Boolean);
  begin
    if N >= 40 then
      Exit;
    SetLength(Pos, N + 1);
    SetLength(Kind, N + 1);
    SetLength(Lead, N + 1);
    Pos[N] := APos;
    Kind[N] := AKind;
    Lead[N] := ALeader;
    Inc(N);
  end;

begin
  Pos := nil;
  Kind := nil;
  Lead := nil;
  N := 0;
  Left := FPage.MarginLeft;
  Width := FPage.Width - FPage.MarginLeft - FPage.MarginRight;
  for I := 0 to High(ATabs.Stops) do
    Add(ATabs.Stops[I].Pos, ATabs.Stops[I].Kind, ATabs.Stops[I].Leader);
  Step := ATabs.RepeatEvery;
  if (Step <= 0) and (Length(ATabs.Stops) = 0) then
    Step := FDoc.Defaults.DefaultTabInterval;
  if Step > 0.5 then
  begin
    if N > 0 then
      Next := Pos[N - 1] + Step
    else
      Next := Step;
    while (Next <= Width + 1e-6) and (N < 40) do
    begin
      Add(Next, tkLeft, False);
      Next := Next + Step;
    end;
  end;
  D := Default(TTabSetBytes);
  { 100 old bytes, then 40 positions. }
  for I := 0 to 39 do
  begin
    if I < N then
      V := PtToWpu(Left + Pos[I])
    else
      V := $FFFF;
    D[100 + I * 2] := V and $FF;
    D[101 + I * 2] := (V shr 8) and $FF;
  end;
  for J := 0 to 19 do
  begin
    B := 0;
    I := J * 2;
    if I < N then
    begin
      B := B or (Ord(Kind[I]) shl 4);
      if Lead[I] then
        B := B or $40;
    end;
    if I + 1 < N then
    begin
      B := B or Ord(Kind[I + 1]);
      if Lead[I + 1] then
        B := B or $04;
    end;
    D[180 + J] := B;
  end;
  D[202] := $FF;
  D[203] := $FF;
  PutGroup(GrpPageFormat, SubTabSet, D);
end;

{ ---- tables ---- }

{ The table codes at the start of a paragraph, as WordPerfect's. }
procedure TWpdWriter.TableCodes(P: TParagraph);
var
  EI: Integer;
  NeedCell, NeedRow: Boolean;
begin
  NeedCell := False;
  NeedRow := False;
  for EI := 0 to P.Count - 1 do
    case P[EI].Kind of
      ikTableDef:
        if TableDefValid(TTableDefElement(P[EI]).Def) then
        begin
          WriteTableOff;
          WriteTableDef(TTableDefElement(P[EI]).Def);
          NeedRow := True;
          NeedCell := True;
        end;
      ikTableRow:
        if FInTbl then
        begin
          WriteRow;
          NeedRow := False;
          NeedCell := True;
        end;
      ikTableCell:
        if FInTbl then
        begin
          if NeedRow then
            WriteRow;
          NeedRow := False;
          WriteCell(TTableCellElement(P[EI]).Span);
          NeedCell := False;
        end;
      ikTableOff:
        begin
          WriteTableOff;
          NeedCell := False;
          NeedRow := False;
        end;
    else
      ;
    end;
  if NeedCell and FInTbl then
  begin
    if NeedRow then
      WriteRow;
    WriteCell(1);
  end;
end;

{ A cell: flags, column number, columns spanned (1), rows spanned (1), four
  bytes, attributes, justification. }
procedure TWpdWriter.WriteCell(ASpan: Integer);
var
  D: TBytes;
  Col: Integer;
begin
  { FTblCol is the last column the cells so far take. }
  Col := FTblCol + 1;
  if Col >= FTblCols then
  begin
    WriteRow;
    Col := 0;
  end;
  ASpan := Max(1, Min(ASpan, FTblCols - Col));
  D := nil;
  SetLength(D, 11);
  FillChar(D[0], Length(D), 0);
  D[1] := Col;
  D[2] := ASpan;
  D[3] := 1;
  PutGroup(GrpTableEol, 0, D);
  FTblCol := Col + ASpan - 1;
end;

procedure TWpdWriter.WriteRow;
var
  D: TBytes;
begin
  D := nil;
  PutGroup(GrpTableEol, 1, D);
  FTblCol := -1;
end;

{ [Tbl Def]: the old values (as WordPerfect keeps them for undo; libwpd
  skips them), then flags (position 0: at the left margin), the number of
  columns, the gutters (the cell padding), the left offset, and per column
  its width, attributes and alignment.  48 + 10 bytes per column. }
procedure TWpdWriter.WriteTableDef(const ADef: TTableDef);
var
  D: TBytes;
  N, K, Q, Gut: Integer;

  procedure Put16(AAt, AValue: Integer);
  begin
    D[AAt] := AValue and $FF;
    D[AAt + 1] := (AValue shr 8) and $FF;
  end;

begin
  N := Length(ADef.Widths);
  D := nil;
  SetLength(D, 48 + 10 * N);
  FillChar(D[0], Length(D), 0);
  Put16(2, N);                       { old number of columns }
  Q := 24 + 5 * N;
  D[Q] := 0;                         { flags: position at the left margin }
  Put16(Q + 2, N);
  Gut := PtToWpu(6);                 { the layout's cell padding }
  Put16(Q + 8, Gut);
  Put16(Q + 10, Gut);
  Put16(Q + 22, 0);                  { left offset }
  for K := 0 to N - 1 do
    Put16(Q + 24 + 2 * K, PtToWpu(ADef.Widths[K]));
  { attributes (2 bytes) and alignment (1 byte) per column stay 0 }
  PutGroup(GrpDefinition, SubDefineTables, D);
  FInTbl := True;
  FTblCols := N;
  FTblCol := -1;
end;

procedure TWpdWriter.WriteTableOff;
var
  D: TBytes;
begin
  if not FInTbl then
    Exit;
  D := nil;
  PutGroup(GrpTableEol, 2, D);
  FInTbl := False;
end;

function HasTableCode(P: TParagraph): Boolean;
var
  I: Integer;
begin
  for I := 0 to P.Count - 1 do
    if IsTableCode(P[I].Kind) then
      Exit(True);
  Result := False;
end;

{ The text of a header, footer or note as WordPerfect keeps it inside the
  code: written by a writer of its own that takes the page, margins,
  alignment, spacing and tabs as they are (the code does not change them),
  so it writes only what the text changes, and leaves no hard return after
  the last paragraph and no attribute on. }
function SuppressBits(AParts: TSuppressSet): Integer;
begin
  Result := 0;
  if spPageNumber in AParts then Result := Result or $01;
  if spHeaderA in AParts then Result := Result or $04;
  if spHeaderB in AParts then Result := Result or $08;
  if spFooterA in AParts then Result := Result or $10;
  if spFooterB in AParts then Result := Result or $20;
end;

function SuppressFromBits(ABits: Integer): TSuppressSet;
begin
  Result := [];
  if (ABits and $01) <> 0 then Include(Result, spPageNumber);
  if (ABits and $04) <> 0 then Include(Result, spHeaderA);
  if (ABits and $08) <> 0 then Include(Result, spHeaderB);
  if (ABits and $10) <> 0 then Include(Result, spFooterA);
  if (ABits and $20) <> 0 then Include(Result, spFooterB);
end;

procedure TWpdWriter.Run;
var
  Header: TFileHeader;
  State, Fmt, MarkState: TFormattingState;
  PI, EI: Integer;
  P: TParagraph;
  E: TInlineElement;
  Counters: TListCounters;
  Marker: UnicodeString;
  Supp: array[0..1] of Byte;
begin
  ResetListCounters(Counters);
  if not FSub then
  begin
    Header := Default(TFileHeader);
    Header[0] := $FF;
    Header[1] := Ord('W');
    Header[2] := Ord('P');
    Header[3] := Ord('C');
    Header[4] := 16;
    Header[8] := 1;     { product: WordPerfect }
    Header[9] := $0A;   { file type: document }
    Header[10] := 0;    { major version: WordPerfect 5.x }
    Header[11] := 1;    { minor version: 5.1 }
    FOut.WriteBuffer(PByte(@Header)^, SizeOf(Header));   { untyped const: FPC misses the read }
  end;

  State := DefaultFormattingState(FDoc.Defaults);
  for PI := 0 to FDoc.ParagraphCount - 1 do
  begin
    P := FDoc.Paragraphs[PI];
    Fmt := State;
    for EI := 0 to P.Count - 1 do
      if IsParagraphCode(P[EI].Kind) then
        ApplyElement(Fmt, P[EI]);
    { WordPerfect 5.1 output has no first-line indent: a list item is its
      marker and a tab, with the margin at the marker. }
    Marker := FlattenListItem(Counters, P, Fmt, False, False);
    TableCodes(P);
    ParagraphFormat(Fmt);
    if Marker <> '' then
    begin
      MarkState := State;
      MarkState.Underline := False;
      MarkState.Superscript := False;
      SyncAttributes(MarkState);
      PutText(Marker + #9);
    end;
    for EI := 0 to P.Count - 1 do
    begin
      E := P[EI];
      case E.Kind of
        ikText:
          begin
            SyncAttributes(State);
            PutText(TTextElement(E).Text);
          end;
        ikPageBreak:
          PutByte($0C);
        ikHeaderFooter:
          if not FSub then
            WriteHeaderFooter(THeaderFooterElement(E));
        ikFootnote:
          if not FSub then
            WriteFootnote(TFootnoteElement(E));
        ikPageNumber:
          if FSub then
            PutByte(PageNumberChar);
        ikPageNumbering:
          if not FSub and (TPageNumberingElement(E).Action = pnaSuppress) then
          begin
            Supp[0] := 0;
            Supp[1] := SuppressBits(TPageNumberingElement(E).Suppress);
            PutGroup(GrpPageFormat, SubSuppress, Supp);
          end;
      else
        ApplyElement(State, E);
      end;
    end;
    { The next cell's code ends a cell: no hard return before it.  The text
      of a header, footer or note ends without one. }
    if not (FInTbl and (PI < FDoc.ParagraphCount - 1) and
      HasTableCode(FDoc.Paragraphs[PI + 1])) and
      not (FInTbl and (PI = FDoc.ParagraphCount - 1)) and
      not (FSub and (PI = FDoc.ParagraphCount - 1)) then
      PutByte($0A);
    EndParagraph(State);
  end;
  WriteTableOff;
  if FSub then
    SyncAttributes(DefaultFormattingState(FDoc.Defaults));
end;

function BuildWpdStream(Doc: TDocument; AStream: TStream): Integer;
var
  W: TWpdWriter;
  WOwner: specialize TOwned<TWpdWriter>;
begin
  W := WOwner.Own(TWpdWriter.Create(Doc, AStream));
  W.Run;
  Result := W.Unmapped;
end;

function SaveDocumentAsWpd(Doc: TDocument; const AFileName: string): Integer;
var
  M: TMemoryStream;
  MOwner: specialize TOwned<TMemoryStream>;
begin
  M := MOwner.Own(TMemoryStream.Create);
  Result := BuildWpdStream(Doc, M);
  M.SaveToFile(AFileName);
end;

{ =================================================================== }
{ reader                                                               }
{ =================================================================== }

type
  TWpdReader = class
  private
    FData: TBytes;
    FDefaultSize: TFontSize;
    FDoc: TDocument;
    FEnd: Integer;
    { Header and footer codes for the end of the next paragraph's codes. }
    FHFPend: array of TInlineElement;
    { Tables: codes for the start of the next paragraph (a cell not yet
      given one when FTblCellPending), the columns, the last column. }
    FInTbl, FTblCellPending: Boolean;
    FLRSet, FTBSet: Boolean;
    FPar: TParagraph;
    FSavedAlign: TParagraphAlign;
    FSavedLeft, FSavedRight: Double;
    FStarted, FFirst, FParOpen: Boolean;
    FSub: Boolean;                { the text of a header, footer or note }
    FTblCols, FTblCol: Integer;
    FTblPend: array of TInlineElement;
    FTempSaved: Boolean;
    FText: TUnicodeStringBuilder;
    FWant, FState: TFormattingState;
    procedure AddChar(ACode: Cardinal);
    procedure AddTblPend(ACode: TInlineElement);
    procedure Attribute(AOn: Boolean; AAttr: Integer);
    procedure CloseParagraph;
    procedure EmitFormatting;
    procedure EndCellText;
    procedure Finish;
    procedure FlushTblCell;
    procedure FlushText;
    procedure HeaderFooter(ASub, ADataStart, ADataLen: Integer);
    procedure IndentCode(AIndex: Integer);
    procedure Note(ASub, ADataStart, ADataLen: Integer);
    procedure OpenParagraph;
    procedure PageFormat(ASub, ADataStart, ADataLen: Integer);
    procedure PageNumber;
    procedure Parse(AFrom, ATo: Integer);
    function ReadSubDocument(AStart, ALen: Integer): TDocument;
    procedure ReadTabSet(ADataStart: Integer);
    procedure SaveTemp;
    procedure TabCode(AIndex: Integer);
    procedure TableCell(ACol, ASpan: Integer);
    procedure TableDef(ADataStart, ADataLen: Integer);
    procedure TableOff;
    procedure TableRow;
    function U16(AIndex: Integer): Integer;
    function U8(AIndex: Integer): Integer;
    function VarGroup(AIndex: Integer; out ADataStart, ADataLen, ANext: Integer): Boolean;

  public
    constructor Create(ADoc: TDocument; const AData: TBytes);
    procedure Run;
    destructor Destroy; override;
  end;

constructor TWpdReader.Create(ADoc: TDocument; const AData: TBytes);
begin
  inherited Create;
  FDoc := ADoc;
  FData := AData;
  FEnd := Length(AData);
  FText := TUnicodeStringBuilder.Create;
end;

procedure TWpdReader.AddChar(ACode: Cardinal);
begin
  if ACode = 0 then
    Exit;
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

procedure TWpdReader.AddTblPend(ACode: TInlineElement);
begin
  SetLength(FTblPend, Length(FTblPend) + 1);
  FTblPend[High(FTblPend)] := ACode;
end;

procedure TWpdReader.Attribute(AOn: Boolean; AAttr: Integer);
begin
  case AAttr of
    AttrBold, AttrItalic, AttrUnderline, AttrDoubleUnderline, AttrSuperscript,
    AttrExtraLarge .. AttrFine:
      FlushText;
  else
    Exit;
  end;
  case AAttr of
    AttrBold: FWant.Bold := AOn;
    AttrItalic: FWant.Italic := AOn;
    AttrUnderline, AttrDoubleUnderline: FWant.Underline := AOn;
    AttrSuperscript: FWant.Superscript := AOn;
    AttrExtraLarge .. AttrFine:
      if AOn then
        FWant.FontSize := RelativeSize(SizePercent[AAttr])
      else
        FWant.FontSize := FDefaultSize;
  end;
end;

procedure TWpdReader.CloseParagraph;
begin
  FlushText;
  if not FParOpen then
    OpenParagraph;
  FParOpen := False;
  if FTempSaved then
  begin
    FWant.Alignment := FSavedAlign;
    FWant.LeftIndent := FSavedLeft;
    FWant.RightIndent := FSavedRight;
    FTempSaved := False;
  end;
end;

{ The attribute codes that bring the open paragraph to the wanted state. }
procedure TWpdReader.EmitFormatting;
begin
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
  if not SizeEqual(FWant.FontSize, FState.FontSize) then
  begin
    FDoc.AppendElement(FPar, TFontSizeElement.Create(FWant.FontSize));
    FState.FontSize := FWant.FontSize;
  end;
end;

{ The text so far ends the cell it is in. }
procedure TWpdReader.EndCellText;
begin
  FlushText;
  if FParOpen then
    CloseParagraph;
end;

procedure TWpdReader.Finish;
begin
  FlushText;
  if FParOpen then
    CloseParagraph;
  if FInTbl then
  begin
    FlushTblCell;
    FInTbl := False;
  end;
  if (not FStarted) or (Length(FTblPend) > 0) or (Length(FHFPend) > 0) then
    OpenParagraph;
  FDoc.Normalize;
end;

{ A cell that no text took gets an empty paragraph. }
procedure TWpdReader.FlushTblCell;
begin
  if FTblCellPending and (Length(FTblPend) > 0) then
  begin
    OpenParagraph;
    CloseParagraph;
  end;
  FTblCellPending := False;
end;

procedure TWpdReader.FlushText;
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

{ [Header A] .. [Footer B] (after libwpd's WP5HeaderFooterGroup): 7 bytes,
  the occurrence byte, 10 bytes, the text.  Occurrence 0 discontinues.  Like
  Wp6Format, a code between paragraphs goes into the next one, after its
  paragraph codes. }
procedure TWpdReader.HeaderFooter(ASub, ADataStart, ADataLen: Integer);
var
  Bits: Integer;
  Occ: THFOccurrence;
  Content: TDocument;
  H: THeaderFooterElement;
begin
  if (ASub > 3) or FSub then
    Exit;
  Bits := U8(ADataStart + 7);
  if (Bits and OccAll) <> 0 then
    Occ := hoEveryPage
  else if (Bits and (OccOdd or OccEven)) = (OccOdd or OccEven) then
    Occ := hoEveryPage
  else if (Bits and OccEven) <> 0 then
    Occ := hoEvenPages
  else if (Bits and OccOdd) <> 0 then
    Occ := hoOddPages
  else
    Occ := hoDiscontinue;
  Content := nil;
  if Occ <> hoDiscontinue then
    Content := ReadSubDocument(ADataStart + HFTextAt, ADataLen - HFTextAt);
  H := THeaderFooterElement.Create(THeaderFooterKind(ASub), Occ, Content);
  if not FParOpen and (FText.Length = 0) then
  begin
    SetLength(FHFPend, Length(FHFPend) + 1);
    FHFPend[High(FHFPend)] := H;
  end
  else
  begin
    FlushText;
    OpenParagraph;
    FDoc.AppendElement(FPar, H);
  end;
end;

procedure TWpdReader.IndentCode(AIndex: Integer);
var
  Pos: Integer;
  Target: Double;
begin
  if FParOpen or (FText.Length > 0) then
  begin
    AddChar(9);
    Exit;
  end;
  SaveTemp;
  Pos := U16(AIndex + 6);
  if (Pos = 0) or (Pos >= $FFFE) then
    Target := FWant.LeftIndent + 36
  else
    Target := Max(0, WpuToPt(Pos) - FWant.PageSetup.MarginLeft);
  FWant.LeftIndent := Target;
  if (U8(AIndex + 1) and 1) <> 0 then
    FWant.RightIndent := Target;
end;

{ A footnote or an endnote (libwpd's WP5FootnoteEndnoteGroup):
  flags and number (3 bytes); a footnote then has the count of further pages
  it runs on, 2 * (that + 1) + 9 bytes, an endnote 4 bytes; then the text.
  The number is drawn by OpenWP at the object character after the code. }
procedure TWpdReader.Note(ASub, ADataStart, ADataLen: Integer);
var
  At: Integer;
  Content: TDocument;
begin
  if (ASub > 1) or FSub then
    Exit;
  if ASub = 0 then
    At := 4 + 2 * (U8(ADataStart + 3) + 1) + 9
  else
    At := EndnoteTextAt;
  Content := ReadSubDocument(ADataStart + At, ADataLen - At);
  if Content = nil then
    Content := NewContentDocument(FDoc.Defaults);
  FlushText;
  OpenParagraph;
  EmitFormatting;
  FDoc.AppendElement(FPar, TFootnoteElement.Create(Content, ASub = 1));
  FDoc.AppendText(FPar, WideChar($FFFC));
end;

procedure TWpdReader.OpenParagraph;
var
  D: TDocumentDefaults;
  Tmp: TParagraph;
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
    FDefaultSize := FState.FontSize;
  end;
  if FFirst then
    FFirst := False
  else
    FDoc.AppendParagraph;
  Tmp := FDoc.Paragraphs[FDoc.ParagraphCount - 1];
  FPar := Tmp;
  FParOpen := True;
  for I := 0 to High(FTblPend) do
    FDoc.AppendElement(FPar, FTblPend[I]);
  FTblPend := nil;
  FTblCellPending := False;

  if not PageSetupEquals(FWant.PageSetup, FState.PageSetup) then
  begin
    FDoc.AppendElement(FPar, TPageSetupElement.Create(FWant.PageSetup));
    FState.PageSetup := FWant.PageSetup;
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
  if Abs(FWant.LineSpacing - FState.LineSpacing) > 1e-6 then
  begin
    FDoc.AppendElement(FPar, TSpacingElement.Create(FState.SpaceBefore, FState.SpaceAfter,
      FWant.LineSpacing));
    FState.LineSpacing := FWant.LineSpacing;
  end;
  if not TabSetEqual(FWant.TabStops, FState.TabStops) then
  begin
    FDoc.AppendElement(FPar, TTabSetElement.Create(FWant.TabStops));
    FState.TabStops := CopyTabSet(FWant.TabStops);
  end;
  for I := 0 to High(FHFPend) do
    FDoc.AppendElement(FPar, FHFPend[I]);
  FHFPend := nil;
end;

procedure TWpdReader.PageFormat(ASub, ADataStart, ADataLen: Integer);
var
  L, R, Code, Hi, Lo: Integer;
  V: Double;
  Parts: TSuppressSet;
begin
  case ASub of
    SubSuppress:
      begin
        { Like a header code: between paragraphs it goes into the next one. }
        Parts := SuppressFromBits(U8(ADataStart + 1));
        if (Parts <> []) and not FSub then
        begin
          if not FParOpen and (FText.Length = 0) then
          begin
            SetLength(FHFPend, Length(FHFPend) + 1);
            FHFPend[High(FHFPend)] := TPageNumberingElement.CreateSuppress(Parts);
          end
          else
          begin
            FlushText;
            OpenParagraph;
            FDoc.AppendElement(FPar, TPageNumberingElement.CreateSuppress(Parts));
          end;
        end;
      end;
    SubLeftRight:
      begin
        L := U16(ADataStart + 4);
        R := U16(ADataStart + 6);
        if not FLRSet then
        begin
          FWant.PageSetup.MarginLeft := WpuToPt(L);
          FWant.PageSetup.MarginRight := WpuToPt(R);
          FWant.LeftIndent := 0;
          FWant.RightIndent := 0;
          FLRSet := True;
        end
        else
        begin
          FWant.LeftIndent := Max(0, WpuToPt(L) - FWant.PageSetup.MarginLeft);
          FWant.RightIndent := Max(0, WpuToPt(R) - FWant.PageSetup.MarginRight);
        end;
      end;
    SubTopBottom:
      if not FTBSet then
      begin
        FWant.PageSetup.MarginTop := WpuToPt(U16(ADataStart + 4));
        FWant.PageSetup.MarginBottom := WpuToPt(U16(ADataStart + 6));
        FTBSet := True;
      end;
    SubSpacing:
      begin
        Lo := U8(ADataStart + 2);
        Hi := U8(ADataStart + 3);
        if Hi > 127 then
          Hi := 0;
        V := Round((Hi + Lo / 255) * 100) / 100;
        if (V >= 0.1) and (V <= 10) then
          FWant.LineSpacing := V;
      end;
    SubTabSet:
      if ADataLen >= 204 then
        ReadTabSet(ADataStart);
    SubJustify:
      begin
        Code := U8(ADataStart + 1);
        case Code of
          1, 4, 5: FWant.Alignment := paJustify;
          2: FWant.Alignment := paCenter;
          3: FWant.Alignment := paRight;
        else
          FWant.Alignment := paStart;
        end;
      end;
    SubForm:
      if ADataLen >= 100 then
      begin
        L := U16(ADataStart + 95);
        R := U16(ADataStart + 97);
        if (L > 0) and (R > 0) then
        begin
          FWant.PageSetup.Height := WpuToPt(L);
          FWant.PageSetup.Width := WpuToPt(R);
        end;
        { A new form starts new page margins. }
        FLRSet := False;
        FTBSet := False;
      end;
  end;
end;

{ ^B in a header or footer: the page number.  (In the body it is skipped.) }
procedure TWpdReader.PageNumber;
begin
  if not FSub then
    Exit;
  FlushText;
  OpenParagraph;
  EmitFormatting;
  FDoc.AppendElement(FPar, TPageNumberElement.Create);
  FDoc.AppendText(FPar, WideChar($FFFC));
end;

procedure TWpdReader.Parse(AFrom, ATo: Integer);
var
  P, B, Next, Sz, DS, DL: Integer;
  Cp: Cardinal;
begin
  P := AFrom;
  while P < ATo do
  begin
    B := FData[P];
    Next := P + 1;
    case B of
      $0A, $8C, $90, $99:
        CloseParagraph;
      $0C:
        begin
          FlushText;
          OpenParagraph;
          FDoc.AppendElement(FPar, TPageBreakElement.Create);
        end;
      PageNumberChar:
        PageNumber;
      $0B, $0D, $93, $94, $95:
        AddChar($20);
      Ord('-'):
        AddChar($2011);  { the hyphen character never breaks; [-] (A9) does }
      $20 .. $2C, $2E .. $7E:
        AddChar(B);
      $A0:
        AddChar($A0);
      $A9, $AA, $AB:
        AddChar(Ord('-'));
      $AC, $AD, $AE:
        AddChar($AD);
      $C0 .. $CF:
        begin
          Sz := FixedGroupSize[B - $C0];
          Next := P + Sz;
          if (Next > FEnd) or (U8(Next - 1) <> B) then
            Next := P + 1
          else
            case B of
              $C0:
                begin
                  Cp := WpExtendedToUnicode(U8(P + 2), U8(P + 1));
                  AddChar(Cp);
                end;
              $C1: TabCode(P);
              $C2: IndentCode(P);
              $C3: Attribute(True, U8(P + 1));
              $C4: Attribute(False, U8(P + 1));
            end;
        end;
      $D0 .. $FF:
        begin
          if VarGroup(P, DS, DL, Next) then
          begin
            if B = GrpPageFormat then
            begin
              FlushText;
              PageFormat(U8(P + 1), DS, DL);
            end
            else if (B = GrpDefinition) and (U8(P + 1) = SubDefineTables) then
            begin
              EndCellText;
              FlushTblCell;
              TableDef(DS, DL);
            end
            else if B = GrpHeaderFooter then
              HeaderFooter(U8(P + 1), DS, DL)
            else if B = GrpNote then
              Note(U8(P + 1), DS, DL)
            else if B = GrpTableEol then
              case U8(P + 1) of
                0: TableCell(U8(DS + 1), U8(DS + 2) and $7F);
                1: TableRow;
                2: TableOff;
              end
            else if B = GrpTableEop then
              case U8(P + 1) of
                1, 3: TableRow;
                2: TableOff;
              end;
          end
          else
            Next := P + 1;
        end;
    end;
    P := Next;
  end;
end;

{ The text of a header, footer or note, read by a reader of its own into a
  document with this one's defaults; nil when there is no text. }
function TWpdReader.ReadSubDocument(AStart, ALen: Integer): TDocument;
var
  R: TWpdReader;
  ROwner: specialize TOwned<TWpdReader>;
begin
  Result := nil;
  if (ALen <= 0) or (AStart < 0) or (AStart + ALen > FEnd) then
    Exit;
  Result := NewContentDocument(FDoc.Defaults);
  R := ROwner.Own(TWpdReader.Create(Result, FData));
  R.FSub := True;
  R.FEnd := AStart + ALen;
  R.FWant := DefaultFormattingState(Result.Defaults);
  R.FState := R.FWant;
  R.FDefaultSize := R.FWant.FontSize;
  R.FFirst := True;
  R.Parse(AStart, AStart + ALen);
  R.Finish;
end;

procedure TWpdReader.ReadTabSet(ADataStart: Integer);
var
  Stops: array of TTabStop;
  N, I, V, B, Offset: Integer;
  Base, Step: Double;
  Grid: Boolean;
  T: TTabSet;
begin
  N := 0;
  Stops := nil;
  for I := 0 to 39 do
  begin
    V := U16(ADataStart + 100 + I * 2);
    if V = $FFFF then
      Break;
    SetLength(Stops, N + 1);
    Stops[N].Pos := WpuToPt(V);
    Stops[N].Kind := tkLeft;
    Stops[N].Leader := False;
    Inc(N);
  end;
  for I := 0 to N - 1 do
  begin
    B := U8(ADataStart + 180 + I div 2);
    if Odd(I) then
    begin
      Stops[I].Kind := TTabKind(B and $03);
      Stops[I].Leader := (B and $04) <> 0;
    end
    else
    begin
      Stops[I].Kind := TTabKind((B shr 4) and $03);
      Stops[I].Leader := (B and $40) <> 0;
    end;
  end;
  { Positions are from the page edge unless an offset says they are relative
    to the current left margin. }
  Base := FWant.PageSetup.MarginLeft;
  Offset := U16(ADataStart + 202);
  for I := 0 to N - 1 do
    if Offset = $FFFF then
      Stops[I].Pos := Stops[I].Pos - Base
    else
      Stops[I].Pos := Stops[I].Pos - WpuToPt(Offset) + FWant.LeftIndent;
  { Drop stops left of the margin. }
  V := 0;
  for I := 0 to N - 1 do
    if Stops[I].Pos > 0.01 then
    begin
      Stops[V] := Stops[I];
      Inc(V);
    end;
  N := V;
  T := EmptyTabSet;
  { A plain evenly spaced run of left tabs is WordPerfect's way of saying
    "repeating tabs". }
  Grid := N >= 3;
  if Grid then
  begin
    Step := Stops[0].Pos;
    for I := 0 to N - 1 do
      if (Stops[I].Kind <> tkLeft) or Stops[I].Leader or
        (Abs(Stops[I].Pos - Step * (I + 1)) > 1.0) then
      begin
        Grid := False;
        Break;
      end;
  end
  else
    Step := 0;
  if Grid then
  begin
    if Abs(Step - FDoc.Defaults.DefaultTabInterval) > 0.5 then
      T.RepeatEvery := Step;
  end
  else if N > 0 then
  begin
    SetLength(T.Stops, N);
    for I := 0 to N - 1 do
      T.Stops[I] := Stops[I];
  end;
  FWant.TabStops := T;
end;

procedure TWpdReader.Run;
var
  Start: Integer;
begin
  Start := Integer(Cardinal(FData[4]) or (Cardinal(FData[5]) shl 8) or
    (Cardinal(FData[6]) shl 16) or (Cardinal(FData[7]) shl 24));
  if (Start < 16) or (Start >= FEnd) then
    raise EWpdError.Create(rsErrTheWordPerfectFileHasNoDocument);

  FDoc.ClearContent;
  FDoc.Sheet := NoSheet;
  FDoc.Defaults := StandardDefaults;
  FDoc.FootnoteStyle := psArabic;
  FDoc.EndnoteStyle := psLowerRoman;
  FWant := DefaultFormattingState(FDoc.Defaults);
  FState := FWant;
  FDefaultSize := FWant.FontSize;
  FFirst := True;
  Parse(Start, FEnd);
  Finish;
end;

procedure TWpdReader.SaveTemp;
begin
  if not FTempSaved then
  begin
    FSavedAlign := FWant.Alignment;
    FSavedLeft := FWant.LeftIndent;
    FSavedRight := FWant.RightIndent;
    FTempSaved := True;
  end;
end;

procedure TWpdReader.TabCode(AIndex: Integer);
var
  Kind: Integer;
begin
  Kind := (U8(AIndex + 1) and $E8) shr 3;
  if (not FParOpen) and (FText.Length = 0) then
    case Kind of
      $1C, $18:
        begin
          { Centre on margins / centre on position, at line start. }
          SaveTemp;
          FWant.Alignment := paCenter;
          Exit;
        end;
      $0C, $0D:
        begin
          { Flush right at line start. }
          SaveTemp;
          FWant.Alignment := paRight;
          Exit;
        end;
    end;
  if Kind = $10 then
    Exit;  { back-tab: no equivalent }
  AddChar(9);
end;

{ A cell of column ACol taking ASpan columns; columns a file skips get
  empty cells. }
procedure TWpdReader.TableCell(ACol, ASpan: Integer);
begin
  if not FInTbl then
    Exit;
  EndCellText;
  FlushTblCell;
  if (ACol >= FTblCols) or (ACol <= FTblCol) then
    ACol := FTblCol + 1;
  while FTblCol + 1 < ACol do
  begin
    AddTblPend(TTableCellElement.Create(False, []));
    FTblCellPending := True;
    FlushTblCell;
    Inc(FTblCol);
  end;
  ASpan := Max(1, Min(ASpan, FTblCols - ACol));
  AddTblPend(TTableCellElement.Create(False, [], ASpan));
  FTblCellPending := True;
  FTblCol := ACol + ASpan - 1;
end;

procedure TWpdReader.TableDef(ADataStart, ADataLen: Integer);
var
  OldN, N, K, Q: Integer;
  Ws: array of Double;
begin
  OldN := U16(ADataStart + 2);
  Q := 24 + 5 * OldN;
  if (OldN > 32) or (Q + 4 > ADataLen) then
    Exit;
  N := U16(ADataStart + Q + 2);
  if (N < 1) or (N > MaxTableColumns) or (Q + 24 + 5 * N > ADataLen) then
    Exit;
  Ws := nil;
  SetLength(Ws, N);
  for K := 0 to N - 1 do
    Ws[K] := Max(1.0, WpuToPt(U16(ADataStart + Q + 24 + 2 * K)));
  TableOff;                      { a new definition ends the table before }
  AddTblPend(TTableDefElement.Create(MakeTableDef(Ws, AllCellSides)));
  FInTbl := True;
  FTblCols := N;
  FTblCol := -1;
end;

procedure TWpdReader.TableOff;
begin
  if not FInTbl then
    Exit;
  EndCellText;
  FlushTblCell;
  AddTblPend(TTableOffElement.Create);
  FInTbl := False;
end;

procedure TWpdReader.TableRow;
begin
  if not FInTbl then
    Exit;
  EndCellText;
  FlushTblCell;
  { (A row code right after [TBL DEF] or another row adds nothing.) }
  if (Length(FTblPend) = 0) or (FTblPend[High(FTblPend)].Kind <> ikTableRow) then
    AddTblPend(TTableRowElement.Create);
  FTblCol := -1;
end;

function TWpdReader.U16(AIndex: Integer): Integer;
begin
  Result := U8(AIndex) or (U8(AIndex + 1) shl 8);
end;

function TWpdReader.U8(AIndex: Integer): Integer;
begin
  if (AIndex >= 0) and (AIndex < FEnd) then
    Result := FData[AIndex]
  else
    Result := 0;
end;

function TWpdReader.VarGroup(AIndex: Integer; out ADataStart, ADataLen, ANext: Integer): Boolean;
var
  Size, Sub, Group: Integer;
begin
  Result := False;
  Group := U8(AIndex);
  Sub := U8(AIndex + 1);
  Size := U16(AIndex + 2);
  ANext := AIndex + Size + 4;
  if (Size < 4) or (ANext > FEnd) then
    Exit;
  if (U16(ANext - 4) <> Size) or (U8(ANext - 2) <> Sub) or (U8(ANext - 1) <> Group) then
    Exit;
  ADataStart := AIndex + 4;
  ADataLen := Size - 4;
  Result := True;
end;

destructor TWpdReader.Destroy;
var
  I: Integer;
begin
  for I := 0 to High(FTblPend) do
    FTblPend[I].Free;
  for I := 0 to High(FHFPend) do
    FHFPend[I].Free;
  FText.Free;
  inherited Destroy;
end;

procedure LoadDocumentFromWpd(Doc: TDocument; const AFileName: string);
var
  F: TFileStream;
  FileOwner: specialize TOwned<TFileStream>;
begin
  F := FileOwner.Own(TFileStream.Create(AFileName, fmOpenRead or fmShareDenyWrite));
  LoadDocumentFromWpdStream(Doc, F);
end;

procedure LoadDocumentFromWpdStream(Doc: TDocument; AStream: TStream);
var
  Data: TBytes;
  R: TWpdReader;
  ROwner: specialize TOwned<TWpdReader>;
begin
  Data := nil;
  SetLength(Data, AStream.Size - AStream.Position);
  if Length(Data) > 0 then
    AStream.ReadBuffer(Data[0], Length(Data));
  if (Length(Data) < 16) or (Data[0] <> $FF) or (Data[1] <> Ord('W')) or
    (Data[2] <> Ord('P')) or (Data[3] <> Ord('C')) then
    raise EWpdError.Create(rsErrNotAWordPerfectDocument);
  if Data[9] <> $0A then
    raise EWpdError.Create(rsErrThisWordPerfectFileIsNotA);
  if not (Data[10] in [0, 2]) then
    raise EWpdError.Create(rsErrWpdVersion);
  if (Data[12] <> 0) or (Data[13] <> 0) then
    raise EWpdError.Create(rsErrThisWordPerfectFileIsPasswordProtected);
  if Data[10] = 2 then
  begin
    LoadDocumentFromWp6Data(Doc, Data);
    Exit;
  end;
  R := ROwner.Own(TWpdReader.Create(Doc, Data));
  R.Run;
end;

end.
