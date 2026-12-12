unit EditCommands;

{ Undo and redo (specification section 9.3).

  Every model edit is wrapped in a command that can run and reverse itself.
  Commands are grouped into transactions: one transaction is one visible user
  action, so applying bold to a selection (two inserted codes) or typing a
  word is a single undo step.

  Commands never refer to positions that an earlier edit could have
  invalidated: after every run or reversal they store the position the
  document reports, and use that for the opposite direction. }

{$I defines.inc}

interface

uses
  SysUtils, Classes, Contnrs, DocumentTokens, Formatting, DocumentModel, UnicodeUtils;

type
  { A caret address that survives structural edits: paragraph index and slot
    (see TDocument.SlotToPosition). }
  TCaretPos = record
    Paragraph: Integer;
    Slot: Integer;
  end;

  TEditCommand = class
  protected
    FDoc: TDocument;
  public
    constructor Create(ADoc: TDocument);
    { Runs the command (first time or again after an undo). }
    procedure Redo; virtual; abstract;
    procedure Undo; virtual; abstract;
  end;

  TInsertTextCommand = class(TEditCommand)
  private
    FPos, FStart, FEnd: TDocumentPosition;
    FText: UnicodeString;
  public
    constructor Create(ADoc: TDocument; const APos: TDocumentPosition;
      const AText: UnicodeString);
    procedure Redo; override;
    procedure Undo; override;
  end;

  TInsertCodeCommand = class(TEditCommand)
  private
    FParagraph, FIndex: Integer;
    FPos: TDocumentPosition;
    FTemplate: TInlineElement;    { owned; keeps the ID once assigned }

  public
    constructor Create(ADoc: TDocument; const APos: TDocumentPosition;
      ACode: TInlineElement);
    procedure Redo; override;
    procedure Undo; override;
    destructor Destroy; override;
  end;

  TDeleteRangeCommand = class(TEditCommand)
  private
    FFragment: TDocumentFragment;
    FFrom, FTill, FJoin: TDocumentPosition;

  public
    constructor Create(ADoc: TDocument; const A, B: TDocumentPosition);
    procedure Redo; override;
    procedure Undo; override;
    destructor Destroy; override;
  end;

  TRemoveElementCommand = class(TEditCommand)
  private
    FJoin: TDocumentPosition;
    FParagraph, FIndex: Integer;
    FRemoved: TInlineElement;

  public
    constructor Create(ADoc: TDocument; AParagraph, AIndex: Integer);
    procedure Redo; override;
    procedure Undo; override;
    destructor Destroy; override;
  end;

  { Replaces the document's defaults (base font size, line spacing, paper). }
  TSetDefaultsCommand = class(TEditCommand)
  private
    FOld, FNew: TDocumentDefaults;
  public
    constructor Create(ADoc: TDocument; const ANew: TDocumentDefaults);
    procedure Redo; override;
    procedure Undo; override;
  end;

  { Replaces the document's settings: its title and whether it is a legal
    filing. }
  TSetDocumentSettingsCommand = class(TEditCommand)
  private
    FOldFoot, FNewFoot, FOldEnd, FNewEnd: TPageNumStyle;
    FOldLegal, FNewLegal: Boolean;
    FOldTitle, FNewTitle: UnicodeString;

  public
    constructor Create(ADoc: TDocument; const ATitle: UnicodeString;
      ALegalFiling: Boolean; AFootnoteStyle, AEndnoteStyle: TPageNumStyle);
    procedure Redo; override;
    procedure Undo; override;
  end;

  { Replaces the footnote separator and note spacing. }
  TSetNoteSeparatorCommand = class(TEditCommand)
  private
    FOld, FNew: TNoteSeparator;

  public
    constructor Create(ADoc: TDocument; const ANew: TNoteSeparator);
    procedure Redo; override;
    procedure Undo; override;
  end;

  TInlineElementArray = array of TInlineElement;

  { Gives a paragraph style a new name and new codes (the codes are copied). }
  TSetStyleCommand = class(TEditCommand)
  private
    FOldCodes, FNewCodes: TInlineElementArray;
    FOldName, FNewName: UnicodeString;
    FStyle: IParagraphStyle;
    procedure Put(const AName: UnicodeString; const ACodes: array of TInlineElement);

  public
    constructor Create(ADoc: TDocument; const AStyle: IParagraphStyle;
      const AName: UnicodeString; const ACodes: array of TInlineElement);
    procedure Redo; override;
    procedure Undo; override;
    destructor Destroy; override;
  end;

  { Adds a paragraph style to the document's list, or (ARemove) takes it out;
    the opposite puts it back where it was. }
  TStyleListCommand = class(TEditCommand)
  private
    FIndex: Integer;
    FRemove: Boolean;
    FStyle: IParagraphStyle;
    procedure DoAdd;
    procedure DoRemove;

  public
    constructor Create(ADoc: TDocument; const AStyle: IParagraphStyle; ARemove: Boolean);
    procedure Redo; override;
    procedure Undo; override;
  end;

  TSplitParagraphCommand = class(TEditCommand)
  private
    FPos: TDocumentPosition;
  public
    constructor Create(ADoc: TDocument; const APos: TDocumentPosition);
    procedure Redo; override;
    procedure Undo; override;
  end;

  TMergeParagraphsCommand = class(TEditCommand)
  private
    FIndex: Integer;
    FJoin: TDocumentPosition;
  public
    constructor Create(ADoc: TDocument; AIndex: Integer);
    procedure Redo; override;
    procedure Undo; override;
  end;

  TInsertFragmentCommand = class(TEditCommand)
  private
    FFragment: TDocumentFragment;   { owned }
    FStart, FEnd: TDocumentPosition;

  public
    constructor Create(ADoc: TDocument; const APos: TDocumentPosition;
      AFragment: TDocumentFragment);
    procedure Redo; override;
    procedure Undo; override;
    destructor Destroy; override;
  end;

  { One undo step. }
  TTransaction = class
  private
    FCommands: TObjectList;
    FName: string;
    FTyping: Boolean;

  public
    CaretAfter, AnchorAfter: TCaretPos;
    CaretBefore, AnchorBefore: TCaretPos;
    constructor Create(const AName: string; ATyping: Boolean);
    function Count: Integer;
    { Runs ACmd now and records it; takes ownership. }
    procedure Execute(ACmd: TEditCommand);
    procedure Redo;
    procedure Undo;
    destructor Destroy; override;
    property Name: string read FName;
    property Typing: Boolean read FTyping;
  end;

  TUndoManager = class
  private
    FLimit: Integer;
    FRedo: TObjectList;
    FUndo: TObjectList;

  public
    constructor Create(ALimit: Integer = 1000);
    function CanRedo: Boolean;
    function CanUndo: Boolean;
    procedure Clear;
    { The most recent transaction, or nil. }
    function Last: TTransaction;
    { Records a finished transaction; clears the redo history.  Takes
      ownership.  Empty transactions are discarded. }
    procedure Push(T: TTransaction);
    function Redo: TTransaction;
    function RedoName: string;
    { Moves the transaction between stacks and returns it so the caller can
      restore the caret; nil when there is nothing to do. }
    function Undo: TTransaction;
    function UndoCount: Integer;
    function UndoName: string;
    destructor Destroy; override;
  end;

implementation

{ TEditCommand }

constructor TEditCommand.Create(ADoc: TDocument);
begin
  inherited Create;
  FDoc := ADoc;
end;

{ TInsertTextCommand }

constructor TInsertTextCommand.Create(ADoc: TDocument;
  const APos: TDocumentPosition; const AText: UnicodeString);
begin
  inherited Create(ADoc);
  FPos := APos;
  FText := AText;
end;

procedure TInsertTextCommand.Redo;
begin
  FEnd := FDoc.InsertText(FPos, FText);
  { The inserted text always lies inside one text element, so the start is
    the end moved back by the number of code points inserted. }
  FStart := FEnd;
  FStart.Offset := FEnd.Offset - CodePointLength(FText);
end;

procedure TInsertTextCommand.Undo;
begin
  FPos := FDoc.DeleteRange(FStart, FEnd);
end;

{ TInsertCodeCommand }

constructor TInsertCodeCommand.Create(ADoc: TDocument;
  const APos: TDocumentPosition; ACode: TInlineElement);
begin
  inherited Create(ADoc);
  FPos := APos;
  FTemplate := ACode;
end;

procedure TInsertCodeCommand.Redo;
var
  After: TDocumentPosition;
begin
  FParagraph := FPos.Paragraph;
  After := FDoc.InsertCode(FPos, FTemplate.Clone);
  FIndex := After.Element - 1;
  { Remember the ID the document assigned so a redo restores the same one. }
  FTemplate.ID := FDoc.Paragraphs[FParagraph][FIndex].ID;
end;

procedure TInsertCodeCommand.Undo;
begin
  FPos := FDoc.RemoveElement(FParagraph, FIndex);
end;

destructor TInsertCodeCommand.Destroy;
begin
  FTemplate.Free;
  inherited Destroy;
end;

{ TDeleteRangeCommand }

constructor TDeleteRangeCommand.Create(ADoc: TDocument; const A, B: TDocumentPosition);
begin
  inherited Create(ADoc);
  FFrom := A;
  FTill := B;
end;

procedure TDeleteRangeCommand.Redo;
begin
  if FFragment = nil then
    FFragment := FDoc.ExtractFragment(FFrom, FTill);
  FJoin := FDoc.DeleteRange(FFrom, FTill);
end;

procedure TDeleteRangeCommand.Undo;
var
  Slot: Integer;
begin
  { Restored text can merge into the text before the join point, so the old
    position of the start would be stale: address it by slot and resolve it
    again after the insertion. }
  Slot := FDoc.PositionToSlot(FJoin);
  FTill := FDoc.InsertFragment(FJoin, FFragment, True);
  FFrom := FDoc.SlotToPosition(FJoin.Paragraph, Slot);
end;

destructor TDeleteRangeCommand.Destroy;
begin
  FFragment.Free;
  inherited Destroy;
end;

{ TRemoveElementCommand }

constructor TRemoveElementCommand.Create(ADoc: TDocument; AParagraph, AIndex: Integer);
begin
  inherited Create(ADoc);
  FParagraph := AParagraph;
  FIndex := AIndex;
end;

procedure TRemoveElementCommand.Redo;
begin
  if FRemoved = nil then
    FRemoved := FDoc.Paragraphs[FParagraph][FIndex].Clone;
  FJoin := FDoc.RemoveElement(FParagraph, FIndex);
end;

procedure TRemoveElementCommand.Undo;
begin
  FDoc.InsertCode(FJoin, FRemoved.Clone);
end;

destructor TRemoveElementCommand.Destroy;
begin
  FRemoved.Free;
  inherited Destroy;
end;

{ TSetDefaultsCommand }

constructor TSetDefaultsCommand.Create(ADoc: TDocument; const ANew: TDocumentDefaults);
begin
  inherited Create(ADoc);
  FNew := ANew;
end;

procedure TSetDefaultsCommand.Redo;
begin
  FOld := FDoc.Defaults;
  FDoc.Defaults := FNew;
end;

procedure TSetDefaultsCommand.Undo;
begin
  FDoc.Defaults := FOld;
end;

{ TSetDocumentSettingsCommand }

constructor TSetDocumentSettingsCommand.Create(ADoc: TDocument;
  const ATitle: UnicodeString; ALegalFiling: Boolean; AFootnoteStyle, AEndnoteStyle: TPageNumStyle);
begin
  inherited Create(ADoc);
  FNewTitle := ATitle;
  FNewLegal := ALegalFiling;
  FNewFoot := AFootnoteStyle;
  FNewEnd := AEndnoteStyle;
end;

procedure TSetDocumentSettingsCommand.Redo;
begin
  FOldTitle := FDoc.Title;
  FOldLegal := FDoc.LegalFiling;
  FOldFoot := FDoc.FootnoteStyle;
  FOldEnd := FDoc.EndnoteStyle;
  FDoc.Title := FNewTitle;
  FDoc.LegalFiling := FNewLegal;
  FDoc.FootnoteStyle := FNewFoot;
  FDoc.EndnoteStyle := FNewEnd;
end;

procedure TSetDocumentSettingsCommand.Undo;
begin
  FDoc.Title := FOldTitle;
  FDoc.LegalFiling := FOldLegal;
  FDoc.FootnoteStyle := FOldFoot;
  FDoc.EndnoteStyle := FOldEnd;
end;

{ TSetNoteSeparatorCommand }

constructor TSetNoteSeparatorCommand.Create(ADoc: TDocument; const ANew: TNoteSeparator);
begin
  inherited Create(ADoc);
  FNew := ANew;
end;

procedure TSetNoteSeparatorCommand.Redo;
begin
  FOld := FDoc.NoteSeparator;
  FDoc.NoteSeparator := FNew;
end;

procedure TSetNoteSeparatorCommand.Undo;
begin
  FDoc.NoteSeparator := FOld;
end;

{ TSetStyleCommand }

function CopyCodes(const ACodes: array of TInlineElement): TInlineElementArray;
var
  I: Integer;
begin
  Result := nil;
  SetLength(Result, Length(ACodes));
  for I := 0 to High(ACodes) do
    Result[I] := ACodes[I].Clone;
end;

constructor TSetStyleCommand.Create(ADoc: TDocument; const AStyle: IParagraphStyle;
  const AName: UnicodeString; const ACodes: array of TInlineElement);
var
  I: Integer;
begin
  inherited Create(ADoc);
  FStyle := AStyle;
  FNewName := AName;
  FNewCodes := CopyCodes(ACodes);
  FOldName := AStyle.Name;
  SetLength(FOldCodes, AStyle.CodeCount);
  for I := 0 to AStyle.CodeCount - 1 do
    FOldCodes[I] := AStyle.Codes[I].Clone;
end;

procedure TSetStyleCommand.Put(const AName: UnicodeString;
  const ACodes: array of TInlineElement);
begin
  FStyle.Name := AName;
  FStyle.SetCodes(ACodes);
  FDoc.StylesChanged;
end;

procedure TSetStyleCommand.Redo;
begin
  Put(FNewName, FNewCodes);
end;

procedure TSetStyleCommand.Undo;
begin
  Put(FOldName, FOldCodes);
end;

destructor TSetStyleCommand.Destroy;
var
  I: Integer;
begin
  for I := 0 to High(FOldCodes) do
    FOldCodes[I].Free;
  for I := 0 to High(FNewCodes) do
    FNewCodes[I].Free;
  inherited Destroy;
end;

{ TStyleListCommand }

constructor TStyleListCommand.Create(ADoc: TDocument; const AStyle: IParagraphStyle;
  ARemove: Boolean);
begin
  inherited Create(ADoc);
  FStyle := AStyle;
  FRemove := ARemove;
  FIndex := ADoc.StyleCount;
end;

procedure TStyleListCommand.DoAdd;
begin
  FDoc.InsertStyle(FIndex, FStyle);
end;

procedure TStyleListCommand.DoRemove;
begin
  FIndex := FDoc.IndexOfStyle(FStyle.Id);
  if FIndex >= 0 then
    FDoc.RemoveStyle(FStyle.Id)
  else
    FIndex := FDoc.StyleCount;
end;

procedure TStyleListCommand.Redo;
begin
  if FRemove then
    DoRemove
  else
    DoAdd;
end;

procedure TStyleListCommand.Undo;
begin
  if FRemove then
    DoAdd
  else
    DoRemove;
end;

{ TSplitParagraphCommand }

constructor TSplitParagraphCommand.Create(ADoc: TDocument; const APos: TDocumentPosition);
begin
  inherited Create(ADoc);
  FPos := APos;
end;

procedure TSplitParagraphCommand.Redo;
begin
  FDoc.SplitParagraph(FPos);
end;

procedure TSplitParagraphCommand.Undo;
begin
  FPos := FDoc.MergeWithNext(FPos.Paragraph);
end;

{ TMergeParagraphsCommand }

constructor TMergeParagraphsCommand.Create(ADoc: TDocument; AIndex: Integer);
begin
  inherited Create(ADoc);
  FIndex := AIndex;
end;

procedure TMergeParagraphsCommand.Redo;
begin
  FJoin := FDoc.MergeWithNext(FIndex);
end;

procedure TMergeParagraphsCommand.Undo;
begin
  FDoc.SplitParagraph(FJoin);
end;

{ TInsertFragmentCommand }

constructor TInsertFragmentCommand.Create(ADoc: TDocument;
  const APos: TDocumentPosition; AFragment: TDocumentFragment);
begin
  inherited Create(ADoc);
  FStart := APos;
  FFragment := AFragment;
end;

procedure TInsertFragmentCommand.Redo;
var
  Slot: Integer;
begin
  { Inserted text can merge into the text before the insertion point, which
    makes FStart stale; address the start by slot and resolve it again. }
  Slot := FDoc.PositionToSlot(FStart);
  FEnd := FDoc.InsertFragment(FStart, FFragment, False);
  FStart := FDoc.SlotToPosition(FStart.Paragraph, Slot);
end;

procedure TInsertFragmentCommand.Undo;
begin
  FStart := FDoc.DeleteRange(FStart, FEnd);
end;

destructor TInsertFragmentCommand.Destroy;
begin
  FFragment.Free;
  inherited Destroy;
end;

{ TTransaction }

constructor TTransaction.Create(const AName: string; ATyping: Boolean);
begin
  inherited Create;
  FCommands := TObjectList.Create(True);
  FName := AName;
  FTyping := ATyping;
end;

function TTransaction.Count: Integer;
begin
  Result := FCommands.Count;
end;

procedure TTransaction.Execute(ACmd: TEditCommand);
begin
  try
    ACmd.Redo;
  except
    ACmd.Free;
    raise;
  end;
  FCommands.Add(ACmd);
end;

procedure TTransaction.Redo;
var
  I: Integer;
begin
  for I := 0 to FCommands.Count - 1 do
    TEditCommand(FCommands[I]).Redo;
end;

procedure TTransaction.Undo;
var
  I: Integer;
begin
  for I := FCommands.Count - 1 downto 0 do
    TEditCommand(FCommands[I]).Undo;
end;

destructor TTransaction.Destroy;
begin
  FCommands.Free;
  inherited Destroy;
end;

{ TUndoManager }

constructor TUndoManager.Create(ALimit: Integer);
begin
  inherited Create;
  FLimit := ALimit;
  FUndo := TObjectList.Create(True);
  FRedo := TObjectList.Create(True);
end;

function TUndoManager.CanRedo: Boolean;
begin
  Result := FRedo.Count > 0;
end;

function TUndoManager.CanUndo: Boolean;
begin
  Result := FUndo.Count > 0;
end;

procedure TUndoManager.Clear;
begin
  FUndo.Clear;
  FRedo.Clear;
end;

function TUndoManager.Last: TTransaction;
begin
  if FUndo.Count = 0 then
    Result := nil
  else
    Result := TTransaction(FUndo[FUndo.Count - 1]);
end;

procedure TUndoManager.Push(T: TTransaction);
begin
  if T.Count = 0 then
  begin
    T.Free;
    Exit;
  end;
  FRedo.Clear;
  FUndo.Add(T);
  while (FLimit > 0) and (FUndo.Count > FLimit) do
    FUndo.Delete(0);
end;

function TUndoManager.Redo: TTransaction;
begin
  Result := nil;
  if not CanRedo then
    Exit;
  Result := TTransaction(FRedo.Extract(FRedo[FRedo.Count - 1]));
  Result.Redo;
  FUndo.Add(Result);
end;

function TUndoManager.RedoName: string;
begin
  if CanRedo then
    Result := TTransaction(FRedo[FRedo.Count - 1]).Name
  else
    Result := '';
end;

function TUndoManager.Undo: TTransaction;
begin
  Result := nil;
  if not CanUndo then
    Exit;
  Result := TTransaction(FUndo.Extract(FUndo[FUndo.Count - 1]));
  Result.Undo;
  FRedo.Add(Result);
end;

function TUndoManager.UndoCount: Integer;
begin
  Result := FUndo.Count;
end;

function TUndoManager.UndoName: string;
begin
  if CanUndo then Result := Last.Name else Result := '';
end;

destructor TUndoManager.Destroy;
begin
  FUndo.Free;
  FRedo.Free;
  inherited Destroy;
end;

end.
