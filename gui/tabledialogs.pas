unit TableDialogs;

{ The questions the table commands ask (Table menu, Reveal Codes, and the
  header, footer and footnote window), built on AskFields. }

{$I defines.inc}

interface

uses
  Classes, SysUtils, Dialogs, DocumentTokens, FieldsDialog, UIStrings;


{ "all", "none", or side letters such as "R B" or "lrtb". }
function ParseSides(const S: String; out ASides: TCellSides): Boolean;
{ A new table: columns, rows, the lines around every cell. }
function AskNewTable(out ACols, ARows: Integer;
  out ASides: TCellSides): Boolean;
{ A table's column widths (inches) and the lines every cell has.  The
  number of columns stays as it is. }
function AskTableDef(var ADef: TTableDef): Boolean;
{ The lines of one cell: its own, or the table's ("table"). }
function AskCellLines(var AOwn: Boolean; var ALines: TCellSides): Boolean;

implementation

function AskCellLines(var AOwn: Boolean; var ALines: TCellSides): Boolean;
var
  Vals: array[0..0] of String;
  Sides: TCellSides;
begin
  Result := False;
  if AOwn then Vals[0] := LowerCase(string(UTF8Encode(CellSidesLabel(ALines))))
  else
    Vals[0] := 'table';
  if not AskFields(rsCellLines, [Format(rsCellLinesPrompt, [rsSidesHelp])],
    Vals) then Exit;
  if LowerCase(Trim(Vals[0])) = 'table' then
  begin
    AOwn := False;
    ALines := [];
    Exit(True);
  end;
  if not ParseSides(Vals[0], Sides) then
  begin
    ShowMessage(Format(rsCellLinesBad, [rsSidesHelp]));
    Exit;
  end;
  AOwn := True;
  ALines := Sides;
  Result := True;
end;

function AskNewTable(out ACols, ARows: Integer;
  out ASides: TCellSides): Boolean;
var
  Vals: array[0..2] of String;
begin
  Result := False;
  ACols := 0;
  ARows := 0;
  ASides := [];
  Vals[0] := '2';
  Vals[1] := '2';
  Vals[2] := 'all';
  if not AskFields(rsCreateTable,
    [Format(rsTableColumns, [MaxTableColumns]), rsTableRows,
    Format(rsTableLines, [rsSidesHelp])], Vals) then Exit;
  if not TryStrToInt(Trim(Vals[0]), ACols) or (ACols < 1) or
    (ACols > MaxTableColumns) then
  begin
    ShowMessage(Format(rsColumnsRange, [MaxTableColumns]));
    Exit;
  end;
  if not TryStrToInt(Trim(Vals[1]), ARows) or (ARows < 1) or
    (ARows > 1000) then
  begin
    ShowMessage(rsTableRowsRange);
    Exit;
  end;
  if not ParseSides(Vals[2], ASides) then
  begin
    ShowMessage(Format(rsTableLinesBad, [rsSidesHelp]));
    Exit;
  end;
  Result := True;
end;

function NumText(V: double): String;
begin
  Result := string(UTF8Encode(FormatNumber(V)));
end;

function AskTableDef(var ADef: TTableDef): Boolean;
var
  Vals: array[0..1] of String;
  Parts: TStringArray;
  Ws: array of double;
  I: Integer;
  Sides: TCellSides;
begin
  Result := False;
  Vals[0] := '';
  for I := 0 to High(ADef.Widths) do
  begin
    if I > 0 then Vals[0] := Vals[0] + ' ';
    Vals[0] := Vals[0] + NumText(Round(ADef.Widths[I] / 72 * 1000) / 1000);
  end;
  Vals[1] := LowerCase(string(UTF8Encode(CellSidesLabel(ADef.Lines))));
  if not AskFields(rsTable, [Format(rsTableWidths, [Length(ADef.Widths)]),
    Format(rsTableLines, [rsSidesHelp])], Vals) then Exit;
  Parts := Trim(Vals[0]).Split([' ', ','], TStringSplitOptions.ExcludeEmpty);
  if Length(Parts) <> Length(ADef.Widths) then
  begin
    ShowMessage(Format(rsTableWidthsCount, [Length(ADef.Widths)]));
    Exit;
  end;
  Ws := nil;
  SetLength(Ws, Length(Parts));
  for I := 0 to High(Parts) do
    if not TryParseNumber(UTF8Decode(Parts[I]), Ws[I]) or
      (Ws[I] < 0.02) or (Ws[I] > 100) then
    begin
      ShowMessage(rsTableWidthBad);
      Exit;
    end
    else
      Ws[I] := Ws[I] * 72;
  if not ParseSides(Vals[1], Sides) then
  begin
    ShowMessage(Format(rsTableLinesBad, [rsSidesHelp]));
    Exit;
  end;
  ADef := MakeTableDef(Ws, Sides);
  Result := True;
end;

function ParseSides(const S: String; out ASides: TCellSides): Boolean;
var
  T: String;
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

end.
