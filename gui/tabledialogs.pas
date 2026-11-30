unit TableDialogs;

{ The questions the table commands ask (Table menu, Reveal Codes, and the
  header, footer and footnote window), built on AskFields. }

{$I defines.inc}

interface

uses
  Classes, SysUtils, Dialogs, DocumentTokens, FieldsDialog;

const
  SidesHelp = '"all", "none", or the sides as letters: L left, T top, R right, B bottom';

{ "all", "none", or side letters such as "R B" or "lrtb". }
function ParseSides(const S: string; out ASides: TCellSides): Boolean;
{ A new table: columns, rows, the lines around every cell. }
function AskNewTable(out ACols, ARows: Integer; out ASides: TCellSides): Boolean;
{ A table's column widths (inches) and the lines every cell has.  The
  number of columns stays as it is. }
function AskTableDef(var ADef: TTableDef): Boolean;
{ The lines of one cell: its own, or the table's ("table"). }
function AskCellLines(var AOwn: Boolean; var ALines: TCellSides): Boolean;

implementation

function NumText(V: Double): string;
begin
  Result := string(UTF8Encode(FormatNumber(V)));
end;

function ParseSides(const S: string; out ASides: TCellSides): Boolean;
var
  T: string;
begin
  T := LowerCase(Trim(S));
  if T = 'all' then
  begin
    ASides := AllCellSides;
    Exit(True);
  end;
  if (T = 'none') or (T = '') then
  begin
    ASides := [];
    Exit(True);
  end;
  Result := TryCellSidesFromKey(UTF8Decode(T), ASides);
end;

function AskNewTable(out ACols, ARows: Integer; out ASides: TCellSides): Boolean;
var
  Vals: array[0..2] of string;
begin
  Result := False;
  ACols := 0;
  ARows := 0;
  ASides := [];
  Vals[0] := '2';
  Vals[1] := '2';
  Vals[2] := 'all';
  if not AskFields('Create table', [Format('Columns (1 to %d)', [MaxTableColumns]),
    'Rows', 'Lines around every cell: ' + SidesHelp], Vals) then
    Exit;
  if not TryStrToInt(Trim(Vals[0]), ACols) or (ACols < 1) or (ACols > MaxTableColumns) then
  begin
    ShowMessage(Format('Please enter a number of columns from 1 to %d.', [MaxTableColumns]));
    Exit;
  end;
  if not TryStrToInt(Trim(Vals[1]), ARows) or (ARows < 1) or (ARows > 1000) then
  begin
    ShowMessage('Please enter a number of rows from 1 to 1000.');
    Exit;
  end;
  if not ParseSides(Vals[2], ASides) then
  begin
    ShowMessage('Please enter the lines as ' + SidesHelp + '.');
    Exit;
  end;
  Result := True;
end;

function AskTableDef(var ADef: TTableDef): Boolean;
var
  Vals: array[0..1] of string;
  Parts: TStringArray;
  Ws: array of Double;
  I: Integer;
  Sides: TCellSides;
begin
  Result := False;
  Vals[0] := '';
  for I := 0 to High(ADef.Widths) do
  begin
    if I > 0 then
      Vals[0] := Vals[0] + ' ';
    Vals[0] := Vals[0] + NumText(Round(ADef.Widths[I] / 72 * 1000) / 1000);
  end;
  Vals[1] := LowerCase(string(UTF8Encode(CellSidesLabel(ADef.Lines))));
  if not AskFields('Table', [Format('Widths of the %d columns (inches, separated by spaces)',
    [Length(ADef.Widths)]), 'Lines around every cell: ' + SidesHelp], Vals) then
    Exit;
  Parts := Trim(Vals[0]).Split([' ', ','], TStringSplitOptions.ExcludeEmpty);
  if Length(Parts) <> Length(ADef.Widths) then
  begin
    ShowMessage(Format('Please enter %d widths. To add or remove a column, use ' +
      'Table > Insert column or Delete column.', [Length(ADef.Widths)]));
    Exit;
  end;
  Ws := nil;
  SetLength(Ws, Length(Parts));
  for I := 0 to High(Parts) do
    if not TryParseNumber(UTF8Decode(Parts[I]), Ws[I]) or (Ws[I] < 0.02) or (Ws[I] > 100) then
    begin
      ShowMessage('Please enter each width as a number of inches, such as 1.5.');
      Exit;
    end
    else
      Ws[I] := Ws[I] * 72;
  if not ParseSides(Vals[1], Sides) then
  begin
    ShowMessage('Please enter the lines as ' + SidesHelp + '.');
    Exit;
  end;
  ADef := MakeTableDef(Ws, Sides);
  Result := True;
end;

function AskCellLines(var AOwn: Boolean; var ALines: TCellSides): Boolean;
var
  Vals: array[0..0] of string;
  Sides: TCellSides;
begin
  Result := False;
  if AOwn then
    Vals[0] := LowerCase(string(UTF8Encode(CellSidesLabel(ALines))))
  else
    Vals[0] := 'table';
  if not AskFields('Cell lines', ['Lines of this cell: "table" (as the table says), ' +
    SidesHelp], Vals) then
    Exit;
  if LowerCase(Trim(Vals[0])) = 'table' then
  begin
    AOwn := False;
    ALines := [];
    Exit(True);
  end;
  if not ParseSides(Vals[0], Sides) then
  begin
    ShowMessage('Please enter "table" or ' + SidesHelp + '.');
    Exit;
  end;
  AOwn := True;
  ALines := Sides;
  Result := True;
end;

end.
