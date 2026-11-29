unit sheetforms;

{ Label sheets and envelopes.

  A form is a physical sheet of paper carrying several cells (labels, or the
  return-address and delivery-address areas of an envelope).  Every cell has
  the same size.  The document is laid out one cell per logical page, exactly
  like WordPerfect: a hard page break moves on to the next label.  The views
  and the PDF export then place logical page N on the sheet: sheet
  N div CellCount, cell N mod CellCount.

  All lengths are points (1/72 inch). }

{$mode objfpc}{$H+}

interface

uses
  SysUtils, DocumentTokens;

type
  TSheetCell = record
    X, Y: Double;               { top-left corner on the sheet }
    Name: UnicodeString;        { shown beside the cell, may be empty }
  end;

  TSheetForm = record
    Active: Boolean;            { False: ordinary pages }
    Name: UnicodeString;        { short id, for example OL100 }
    Title: UnicodeString;       { description for menus }
    SheetWidth, SheetHeight: Double;
    CellWidth, CellHeight: Double;
    InnerMargin: Double;        { space kept free inside every cell }
    Cells: array of TSheetCell;
  end;

const
  PointsPerInch = 72;

function NoSheet: TSheetForm;
function CopySheetForm(const A: TSheetForm): TSheetForm;
function SheetFormEqual(const A, B: TSheetForm): Boolean;
function SheetFormValid(const A: TSheetForm): Boolean;

{ A regular grid of labels.  Pitch is the distance from one label's left (top)
  edge to the next one's. }
function GridSheet(const AName, ATitle: UnicodeString; ASheetW, ASheetH,
  ACellW, ACellH: Double; AColumns, ARows: Integer; ALeft, ATop, APitchX,
  APitchY, AInner: Double): TSheetForm;

{ OnlineLabels OL100: 4" x 1.32" mailing labels, 2 across by 7 down. }
function LabelsOL100: TSheetForm;
{ OnlineLabels OL25: 1.75" x 0.5" return address labels, 4 across by 20 down. }
function LabelsOL25: TSheetForm;
{ OnlineLabels OL125: 4" x 2" shipping labels, 2 across by 5 down. }
function LabelsOL125: TSheetForm;
{ One column of an OL125 sheet cut in half down the middle: a 4.25" x 11"
  half sheet with five 4" x 2" labels. }
function LabelsOL125Half: TSheetForm;
{ A #10 envelope (4 1/8" x 9 1/2") with a return-address and a mailing-address
  area. }
function Envelope10: TSheetForm;

{ The paper of one logical page: the cell, less the inner margin. }
function SheetPageSetup(const A: TSheetForm): TPageSetup;

function SheetCellCount(const A: TSheetForm): Integer;
{ Sheets needed for a number of logical pages (at least one). }
function SheetsForPages(const A: TSheetForm; APages: Integer): Integer;

implementation

function NoSheet: TSheetForm;
begin
  Result.Active := False;
  Result.Name := '';
  Result.Title := '';
  Result.SheetWidth := 0;
  Result.SheetHeight := 0;
  Result.CellWidth := 0;
  Result.CellHeight := 0;
  Result.InnerMargin := 0;
  Result.Cells := nil;
end;

function CopySheetForm(const A: TSheetForm): TSheetForm;
begin
  Result := A;
  Result.Cells := Copy(A.Cells, 0, Length(A.Cells));
end;

function SheetFormEqual(const A, B: TSheetForm): Boolean;
var
  I: Integer;
begin
  Result := False;
  if A.Active <> B.Active then
    Exit;
  if not A.Active then
    Exit(True);
  if (A.Name <> B.Name) or (Abs(A.SheetWidth - B.SheetWidth) > 1e-6) or
    (Abs(A.SheetHeight - B.SheetHeight) > 1e-6) or (Abs(A.CellWidth - B.CellWidth) > 1e-6) or
    (Abs(A.CellHeight - B.CellHeight) > 1e-6) or (Abs(A.InnerMargin - B.InnerMargin) > 1e-6) or
    (Length(A.Cells) <> Length(B.Cells)) then
    Exit;
  for I := 0 to High(A.Cells) do
    if (Abs(A.Cells[I].X - B.Cells[I].X) > 1e-6) or (Abs(A.Cells[I].Y - B.Cells[I].Y) > 1e-6) or
      (A.Cells[I].Name <> B.Cells[I].Name) then
      Exit;
  Result := True;
end;

function SheetFormValid(const A: TSheetForm): Boolean;
var
  I: Integer;
begin
  Result := False;
  if not A.Active then
    Exit(True);
  if (A.SheetWidth < 20) or (A.SheetHeight < 20) or (A.CellWidth < 10) or (A.CellHeight < 10) or
    (A.InnerMargin < 0) or (A.InnerMargin * 2 + 4 >= A.CellWidth) or
    (A.InnerMargin * 2 + 4 >= A.CellHeight) or (Length(A.Cells) = 0) or (Length(A.Cells) > 400) then
    Exit;
  for I := 0 to High(A.Cells) do
    if (A.Cells[I].X < -0.01) or (A.Cells[I].Y < -0.01) or
      (A.Cells[I].X + A.CellWidth > A.SheetWidth + 0.5) or
      (A.Cells[I].Y + A.CellHeight > A.SheetHeight + 0.5) then
      Exit;
  Result := True;
end;

function GridSheet(const AName, ATitle: UnicodeString; ASheetW, ASheetH,
  ACellW, ACellH: Double; AColumns, ARows: Integer; ALeft, ATop, APitchX,
  APitchY, AInner: Double): TSheetForm;
var
  R, C, N: Integer;
begin
  Result := NoSheet;
  Result.Active := True;
  Result.Name := AName;
  Result.Title := ATitle;
  Result.SheetWidth := ASheetW;
  Result.SheetHeight := ASheetH;
  Result.CellWidth := ACellW;
  Result.CellHeight := ACellH;
  Result.InnerMargin := AInner;
  SetLength(Result.Cells, AColumns * ARows);
  N := 0;
  for R := 0 to ARows - 1 do
    for C := 0 to AColumns - 1 do
    begin
      Result.Cells[N].X := ALeft + C * APitchX;
      Result.Cells[N].Y := ATop + R * APitchY;
      Result.Cells[N].Name := '';
      Inc(N);
    end;
end;

function LabelsOL100: TSheetForm;
const
  P = PointsPerInch;
begin
  { 14 labels of 4" x 1.32", 0.195" between the columns, no gap between the
    rows, 0.1525" at the sides, 0.88" top and bottom (OnlineLabels). }
  Result := GridSheet('OL100', 'OL100 mailing labels, 4" x 1.32", 14 per sheet',
    8.5 * P, 11 * P, 4 * P, 1.32 * P, 2, 7, 0.1525 * P, 0.88 * P, (4 + 0.195) * P,
    1.32 * P, 0.1 * P);
end;

function LabelsOL25: TSheetForm;
const
  P = PointsPerInch;
begin
  { 80 labels of 1.75" x 0.5", 0.28125" between the columns, no gap between
    the rows, 0.32812" at the sides, 0.5" top and bottom (OnlineLabels).
    A label is only half an inch tall, so less is kept free inside it. }
  Result := GridSheet('OL25', 'OL25 return address labels, 1.75" x 0.5", 80 per sheet',
    8.5 * P, 11 * P, 1.75 * P, 0.5 * P, 4, 20, 0.32812 * P, 0.5 * P,
    (1.75 + 0.28125) * P, 0.5 * P, 0.05 * P);
end;

function LabelsOL125: TSheetForm;
const
  P = PointsPerInch;
begin
  { 10 labels of 4" x 2", 0.14" between the columns, no gap between the rows,
    0.18" at the sides, 0.5" top and bottom (OnlineLabels). }
  Result := GridSheet('OL125', 'OL125 shipping labels, 4" x 2", 10 per sheet',
    8.5 * P, 11 * P, 4 * P, 2 * P, 2, 5, 0.18 * P, 0.5 * P, (4 + 0.14) * P,
    2 * P, 0.1 * P);
end;

function LabelsOL125Half: TSheetForm;
const
  P = PointsPerInch;
begin
  { Cut down the middle, the left half has its labels 0.18" from the left
    edge and the right half 0.07" from it: the label is centred (0.125" each
    side), which is within 0.055" of either, well inside the 0.1" kept free. }
  Result := GridSheet('OL125H', 'OL125 shipping labels, half sheet (1 column, 5 labels)',
    4.25 * P, 11 * P, 4 * P, 2 * P, 1, 5, 0.125 * P, 0.5 * P, 4 * P, 2 * P, 0.1 * P);
end;

function Envelope10: TSheetForm;
const
  P = PointsPerInch;
begin
  { Landscape envelope.  The two areas are the same size so that they behave
    like two labels: the return address first, then the mailing address. }
  Result := NoSheet;
  Result.Active := True;
  Result.Name := 'ENV10';
  Result.Title := '#10 envelope, 4 1/8" x 9 1/2"';
  Result.SheetWidth := 9.5 * P;
  Result.SheetHeight := 4.125 * P;
  Result.CellWidth := 3.75 * P;
  Result.CellHeight := 1.25 * P;
  Result.InnerMargin := 0.1 * P;
  SetLength(Result.Cells, 2);
  Result.Cells[0].X := 0.5 * P;
  Result.Cells[0].Y := 0.5 * P;
  Result.Cells[0].Name := 'Return address';
  Result.Cells[1].X := 4.5 * P;
  Result.Cells[1].Y := 1.75 * P;
  Result.Cells[1].Name := 'Mailing address';
end;

function SheetPageSetup(const A: TSheetForm): TPageSetup;
begin
  Result.Width := A.CellWidth;
  Result.Height := A.CellHeight;
  Result.MarginLeft := A.InnerMargin;
  Result.MarginRight := A.InnerMargin;
  Result.MarginTop := A.InnerMargin;
  Result.MarginBottom := A.InnerMargin;
end;

function SheetCellCount(const A: TSheetForm): Integer;
begin
  Result := Length(A.Cells);
end;

function SheetsForPages(const A: TSheetForm; APages: Integer): Integer;
var
  N: Integer;
begin
  N := Length(A.Cells);
  if N < 1 then
    Exit(1);
  Result := (APages + N - 1) div N;
  if Result < 1 then
    Result := 1;
end;

end.
