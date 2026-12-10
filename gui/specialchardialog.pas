unit SpecialCharDialog;

{ Insert > Special character: the characters of unit SpecialChars in a grid,
  by group, with a search box that looks through their English names and
  takes a code (U+00A7) or the character itself.  The characters are drawn
  in the font at the caret, so what is shown is what goes in; where that
  font lacks one, the system's font fallback draws it, as in the document.

  Nothing about what was inserted is remembered.  Built in code, so it needs
  no form resource. }

{$I defines.inc}

interface

uses
  Buttons, Classes, SysUtils, Forms, Controls, StdCtrls, Grids, UIStrings;

{ AFontFamily is the font at the caret ('' for the default).  Returns True
  with the chosen character in ACode. }
function AskSpecialChar(const AFontFamily: string; out ACode: Cardinal): Boolean;

implementation

uses
  Types, Math, Graphics, LCLType, DialogFit, SpecialChars;

const
  Columns = 10;
  CellSize = 40;      { design pixels }

type
  TPicker = class
    Filling: Boolean;
    Form: TForm;
    Grid: TDrawGrid;
    Groups: TListBox;
    InsertBtn: TBitBtn;
    Search: TEdit;
    Shown: TIndexList;          { indexes into the list, in grid order }
    Status: TLabel;
    procedure GridDblClick(Sender: TObject);
    procedure GridDraw(Sender: TObject; ACol, ARow: Integer; ARect: TRect;
      AState: TGridDrawState);
    procedure GridSelectCell(Sender: TObject; ACol, ARow: Integer; var CanSelect: Boolean);
    procedure GridSelection(Sender: TObject; ACol, ARow: Integer);
    procedure GroupClick(Sender: TObject);
    procedure Refill;
    procedure SearchChange(Sender: TObject);
    procedure SearchKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    function Selected: Integer;
    procedure ShowSelected;
  end;

function CharText(ACode: Cardinal): string;
begin
  Result := UTF8Encode(UnicodeString(WideChar(ACode)));
end;

function GroupName(AGroup: TCharGroup): string;
begin
  case AGroup of
    cgPunctuation: Result := rsCharGroupPunctuation;
    cgLegal: Result := rsCharGroupLegal;
    cgCurrency: Result := rsCharGroupCurrency;
    cgMaths: Result := rsCharGroupMaths;
    cgNumbers: Result := rsCharGroupNumbers;
    cgArrows: Result := rsCharGroupArrows;
    cgGreek: Result := rsCharGroupGreek;
    cgShapes: Result := rsCharGroupShapes;
    cgLetters: Result := rsCharGroupLetters;
  end;
end;

procedure TPicker.GridDblClick(Sender: TObject);
begin
  if Selected >= 0 then
    Form.ModalResult := mrOk;
end;

procedure TPicker.GridDraw(Sender: TObject; ACol, ARow: Integer; ARect: TRect;
  AState: TGridDrawState);
var
  I: Integer;
  S: string;
  Cv: TCanvas;
  Sz: TSize;
begin
  Cv := Grid.Canvas;
  I := ARow * Columns + ACol;
  if (I <= High(Shown)) and (gdSelected in AState) then
  begin
    Cv.Brush.Color := clHighlight;
    Cv.Font.Color := clHighlightText;
  end
  else
  begin
    Cv.Brush.Color := clWindow;
    Cv.Font.Color := clWindowText;
  end;
  Cv.FillRect(ARect);
  if I > High(Shown) then
    Exit;
  S := CharText(SpecialCharAt(Shown[I]).Code);
  Sz := Cv.TextExtent(S);
  Cv.Brush.Style := bsClear;
  Cv.TextOut(ARect.Left + (ARect.Right - ARect.Left - Sz.cx) div 2,
    ARect.Top + (ARect.Bottom - ARect.Top - Sz.cy) div 2, S);
  Cv.Brush.Style := bsSolid;
end;

{ The empty cells after the last character cannot be chosen. }
procedure TPicker.GridSelectCell(Sender: TObject; ACol, ARow: Integer; var CanSelect: Boolean);
begin
  CanSelect := Filling or (ARow * Columns + ACol <= High(Shown));
end;

procedure TPicker.GridSelection(Sender: TObject; ACol, ARow: Integer);
begin
  if not Filling then
    ShowSelected;
end;

procedure TPicker.GroupClick(Sender: TObject);
begin
  Refill;
end;

{ The characters of the chosen group that match the search: row 0 of the
  list is every group. }
procedure TPicker.Refill;
var
  All: Boolean;
  G: TCharGroup;
begin
  All := Groups.ItemIndex <= 0;
  if All then
    G := Low(TCharGroup)
  else
    G := TCharGroup(Groups.ItemIndex - 1);
  Shown := FindSpecialChars(G, All, Search.Text);
  Filling := True;
  try
    Grid.RowCount := Max(1, (Length(Shown) + Columns - 1) div Columns);
    Grid.Col := 0;
    Grid.Row := 0;
    Grid.TopRow := 0;
  finally
    Filling := False;
  end;
  Grid.Invalidate;
  ShowSelected;
end;

procedure TPicker.SearchChange(Sender: TObject);
begin
  { A search looks through every group. }
  if (Search.Text <> '') and (Groups.ItemIndex <> 0) then
    Groups.ItemIndex := 0;
  Refill;
end;

{ Down arrow from the search box goes on to the characters. }
procedure TPicker.SearchKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  if (Key = VK_DOWN) and (Length(Shown) > 0) then
  begin
    Grid.SetFocus;
    Key := 0;
  end;
end;

{ The index into Shown of the selected cell, or -1. }
function TPicker.Selected: Integer;
begin
  Result := Grid.Row * Columns + Grid.Col;
  if (Result < 0) or (Result > High(Shown)) then
    Result := -1;
end;

procedure TPicker.ShowSelected;
var
  I: Integer;
  C: TSpecialChar;
  Name: string;
begin
  I := Selected;
  InsertBtn.Enabled := I >= 0;
  if I < 0 then
  begin
    if Length(Shown) = 0 then
      Status.Caption := rsSpecialCharNone
    else
      Status.Caption := '';
    Exit;
  end;
  C := SpecialCharAt(Shown[I]);
  Name := C.Name;
  if Name <> '' then
    Name[1] := UpCase(Name[1]);
  Status.Caption := CharText(C.Code) + '    ' + Name + '    ' + CodeText(C.Code);
end;

function AskSpecialChar(const AFontFamily: string; out ACode: Cardinal): Boolean;
var
  F: TForm;
  P: TPicker;
  Lbl, Hint: TLabel;
  Cancel: TBitBtn;
  G: TCharGroup;
  Y, GridH: Integer;
begin
  Result := False;
  ACode := 0;
  P := TPicker.Create;
  F := TForm.CreateNew(nil);
  try
    P.Form := F;
    F.Caption := rsSpecialCharTitle;
    F.BorderStyle := bsDialog;
    F.Position := poMainFormCenter;
    F.ClientWidth := 600;

    Lbl := TLabel.Create(F);
    Lbl.Parent := F;
    Lbl.Caption := rsSpecialCharSearch;
    Lbl.SetBounds(12, 12, 400, 20);
    P.Search := TEdit.Create(F);
    P.Search.Parent := F;
    P.Search.SetBounds(12, 32, 576, 26);
    Lbl.FocusControl := P.Search;

    GridH := 7 * CellSize + 4;
    P.Groups := TListBox.Create(F);
    P.Groups.Parent := F;
    P.Groups.Items.Add(rsCharGroupAll);
    for G := Low(TCharGroup) to High(TCharGroup) do
      P.Groups.Items.Add(GroupName(G));
    P.Groups.ItemIndex := 0;
    P.Groups.SetBounds(12, 68, 156, GridH);

    P.Grid := TDrawGrid.Create(F);
    P.Grid.Parent := F;
    P.Grid.FixedCols := 0;
    P.Grid.FixedRows := 0;
    P.Grid.ColCount := Columns;
    P.Grid.RowCount := 1;
    P.Grid.DefaultColWidth := CellSize;
    P.Grid.DefaultRowHeight := CellSize;
    P.Grid.DefaultDrawing := False;
    P.Grid.Options := [goVertLine, goHorzLine, goDrawFocusSelected, goThumbTracking];
    P.Grid.ScrollBars := ssAutoVertical;
    { Ten cells and room for the scroll bar. }
    P.Grid.SetBounds(176, 68, Columns * CellSize + 24, GridH);

    Y := 68 + GridH + 8;
    P.Status := TLabel.Create(F);
    P.Status.Parent := F;
    P.Status.AutoSize := False;
    P.Status.Layout := tlCenter;
    P.Status.SetBounds(176, Y, 412, 26);

    Y := Y + 32;
    Hint := TLabel.Create(F);
    Hint.Parent := F;
    Hint.AutoSize := False;
    Hint.WordWrap := True;
    Hint.Caption := rsSpecialCharHint;
    Hint.SetBounds(12, Y, 576, 36);

    Y := Hint.Top + Hint.Height + 12;
    P.InsertBtn := StockButton(F, bkOK);
    P.InsertBtn.Parent := F;
    P.InsertBtn.Caption := rsSpecialCharInsert;
    P.InsertBtn.Default := True;
    P.InsertBtn.ModalResult := mrOk;
    P.InsertBtn.SetBounds(F.ClientWidth - 180, Y, 80, 28);
    Cancel := StockButton(F, bkCancel);
    Cancel.Parent := F;
    Cancel.Caption := rsCancel;
    Cancel.Cancel := True;
    Cancel.ModalResult := mrCancel;
    Cancel.SetBounds(F.ClientWidth - 92, Y, 80, 28);
    F.ClientHeight := Y + 40;

    ScaleToScreen(F);
    FitToText(F);
    { After scaling: a point size is not scaled again. }
    if AFontFamily <> '' then
      P.Grid.Font.Name := AFontFamily;
    P.Grid.Font.Size := ScaledPt(16);
    P.Status.Font.Size := ScaledPt(11);

    P.Search.OnChange := @P.SearchChange;
    P.Search.OnKeyDown := @P.SearchKeyDown;
    P.Groups.OnClick := @P.GroupClick;
    P.Grid.OnDrawCell := @P.GridDraw;
    P.Grid.OnSelectCell := @P.GridSelectCell;
    P.Grid.OnSelection := @P.GridSelection;
    P.Grid.OnDblClick := @P.GridDblClick;
    P.Refill;
    F.ActiveControl := P.Search;

    if (F.ShowModal = mrOk) and (P.Selected >= 0) then
    begin
      ACode := SpecialCharAt(P.Shown[P.Selected]).Code;
      Result := True;
    end;
  finally
    F.Free;
    P.Free;
  end;
end;

end.
