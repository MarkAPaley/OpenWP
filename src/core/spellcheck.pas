unit SpellCheck;

{ The spelling check as a command: walks the words of the body text (see
  SpellWords), stops at each one the speller does not know, and changes,
  skips or adds it as asked.  No GUI here; the Spelling window only shows
  the current word and passes the buttons on.

  Where to go on from is always the editor's caret (the end of the selection
  while a word is shown), so editing the document by hand while the window is
  open simply carries on from where you typed.  The point where the check
  ends is kept as a paragraph ID and a distance from the end of that
  paragraph, so changes before it do not move it.

  Without a selection the check runs from the caret to the end of the
  document and then from the start back to the caret.  With a selection it
  checks only the words that the selection touches.

  A change replaces only the part of the word that differs (see CommonEnds),
  so a code in the middle of a word stays where it is unless it lies inside
  the part that changes.  Every change is one undo step; Change all is one
  undo step for all its changes. }

{$I defines.inc}

interface

uses
  SysUtils, Classes, EditCommands, DocumentModel, Editor, TextSearch, SpellWords;

type
  TWordList = array of UnicodeString;

  { What the check needs from a dictionary. }
  TSpeller = class
  public
    function IsCorrect(const AWord: UnicodeString): Boolean; virtual; abstract;
    function Suggest(const AWord: UnicodeString): TWordList; virtual; abstract;
    { Known from now on, for as long as this speller lives. }
    procedure AddWord(const AWord: UnicodeString); virtual; abstract;
  end;

  { A speller over a plain list of words (tests; also what the personal
    dictionary adds to). }
  TListSpeller = class(TSpeller)
  private
    FWords: TStringList;
  public
    constructor Create;
    destructor Destroy; override;
    function IsCorrect(const AWord: UnicodeString): Boolean; override;
    function Suggest(const AWord: UnicodeString): TWordList; override;
    procedure AddWord(const AWord: UnicodeString); override;
  end;

  TCheckPoint = record
    ParagraphID: QWord;
    FromEnd: Integer;        { text columns between the point and the paragraph end }
  end;

  TSpellSession = class
  private
    FEditor: TEditor;
    FSpeller: TSpeller;
    FIgnore: TStringList;
    FOptions: TSpellWordOptions;
    FWholeDocument: Boolean;
    FStop: TCheckPoint;      { the start (whole document) or the end of the selection }
    FWrapped: Boolean;
    FFinished: Boolean;
    FHasWord: Boolean;
    FCurrent: TSpellWord;
    FCurrentRaw: UnicodeString;
    FParagraph: Integer;
    FChecked, FChanged: Integer;
    function PointAt(AParagraph, AColumn: Integer): TCheckPoint;
    function ResolvePoint(const APoint: TCheckPoint; out AParagraph, AColumn: Integer): Boolean;
    function Points(AParagraph: Integer): TCodePoints;
    function ApplyChange(AParagraph: Integer; const AWord: TSpellWord;
      const ANew: UnicodeString): Integer;
    procedure CaretAfterCurrent(ADelta: Integer);
    function StillShown: Boolean;
  public
    { AIgnore holds the words of Skip all (UTF-8; make it case-sensitive) and
      is shared between checks; the caller owns it and the speller. }
    constructor Create(AEditor: TEditor; ASpeller: TSpeller; AIgnore: TStringList;
      const AOptions: TSpellWordOptions);
    { Fixes the range from the editor's selection or caret. }
    procedure Start;
    { Selects the next unknown word and returns True, or returns False when
      the check is complete. }
    function FindNext: Boolean;
    { Suggestions for the current word, written as the document writes it. }
    function Suggestions: TWordList;
    { Replaces the current word.  Call FindNext afterwards. }
    procedure Change(const ANew: UnicodeString);
    { Replaces every occurrence of the current word in the body text, as one
      undo step; returns the number of words changed. }
    function ChangeAll(const ANew: UnicodeString): Integer;
    procedure Skip;
    procedure SkipAll;
    { Adds the current word to the speller (the caller also keeps it in the
      personal dictionary); False when the word is no longer shown. }
    function AddCurrent: Boolean;
    { Goes on with another dictionary, checking the current word again. }
    procedure SwitchSpeller(ASpeller: TSpeller);
    property Options: TSpellWordOptions read FOptions write FOptions;
    property HasWord: Boolean read FHasWord;
    property CurrentWord: UnicodeString read FCurrent.Word;
    property WholeDocument: Boolean read FWholeDocument;
    property Finished: Boolean read FFinished;
    property WordsChecked: Integer read FChecked;
    property WordsChanged: Integer read FChanged;
  end;

{ The personal dictionary: one word per line, UTF-8. }
function LoadWordList(const AFileName: string): TWordList;
procedure AppendWordToList(const AFileName: string; const AWord: UnicodeString);

implementation

{ ---- TListSpeller ---- }

constructor TListSpeller.Create;
begin
  inherited Create;
  FWords := TStringList.Create;
  FWords.Sorted := True;
  FWords.CaseSensitive := True;
  FWords.Duplicates := dupIgnore;
end;

destructor TListSpeller.Destroy;
begin
  FWords.Free;
  inherited Destroy;
end;

function TListSpeller.IsCorrect(const AWord: UnicodeString): Boolean;
var
  I: Integer;
begin
  Result := FWords.Find(UTF8Encode(DictionaryForm(AWord)), I);
end;

function TListSpeller.Suggest(const AWord: UnicodeString): TWordList;
var
  I, K, Diff: Integer;
  W, Key: UnicodeString;
begin
  { Words of the same length that differ in at most two places: enough to
    exercise the check. }
  Result := nil;
  Key := DictionaryForm(AWord);
  for I := 0 to FWords.Count - 1 do
  begin
    W := UTF8Decode(FWords[I]);
    if Length(W) <> Length(Key) then
      Continue;
    Diff := 0;
    for K := 1 to Length(W) do
      if W[K] <> Key[K] then
        Inc(Diff);
    if Diff <= 2 then
    begin
      SetLength(Result, Length(Result) + 1);
      Result[High(Result)] := W;
    end;
  end;
end;

procedure TListSpeller.AddWord(const AWord: UnicodeString);
begin
  FWords.Add(UTF8Encode(DictionaryForm(AWord)));
end;

{ ---- word list files ---- }

function LoadWordList(const AFileName: string): TWordList;
var
  L: TStringList;
  I: Integer;
  S: string;
begin
  Result := nil;
  if not FileExists(AFileName) then
    Exit;
  L := TStringList.Create;
  try
    L.LoadFromFile(AFileName);
    for I := 0 to L.Count - 1 do
    begin
      S := Trim(L[I]);
      if (S = '') or (S[1] = '#') then
        Continue;
      SetLength(Result, Length(Result) + 1);
      Result[High(Result)] := UTF8Decode(S);
    end;
  finally
    L.Free;
  end;
end;

procedure AppendWordToList(const AFileName: string; const AWord: UnicodeString);
var
  F: TFileStream;
  S: string;
begin
  ForceDirectories(ExtractFileDir(AFileName));
  if FileExists(AFileName) then
  begin
    F := TFileStream.Create(AFileName, fmOpenReadWrite or fmShareDenyWrite);
    F.Seek(0, soEnd);
  end
  else
    F := TFileStream.Create(AFileName, fmCreate);
  try
    S := UTF8Encode(AWord) + LineEnding;
    F.WriteBuffer(S[1], Length(S));
  finally
    F.Free;
  end;
end;

{ ---- TSpellSession ---- }

constructor TSpellSession.Create(AEditor: TEditor; ASpeller: TSpeller;
  AIgnore: TStringList; const AOptions: TSpellWordOptions);
begin
  inherited Create;
  FEditor := AEditor;
  FSpeller := ASpeller;
  FIgnore := AIgnore;
  FOptions := AOptions;
end;

function TSpellSession.Points(AParagraph: Integer): TCodePoints;
begin
  Result := ToCodePoints(FEditor.Document.Paragraphs[AParagraph].PlainText);
end;

function TSpellSession.PointAt(AParagraph, AColumn: Integer): TCheckPoint;
var
  P: TParagraph;
begin
  P := FEditor.Document.Paragraphs[AParagraph];
  Result.ParagraphID := P.ID;
  Result.FromEnd := P.TextLength - AColumn;
  if Result.FromEnd < 0 then
    Result.FromEnd := 0;
end;

function TSpellSession.ResolvePoint(const APoint: TCheckPoint;
  out AParagraph, AColumn: Integer): Boolean;
var
  I: Integer;
  P: TParagraph;
begin
  for I := 0 to FEditor.Document.ParagraphCount - 1 do
  begin
    P := FEditor.Document.Paragraphs[I];
    if P.ID = APoint.ParagraphID then
    begin
      AParagraph := I;
      AColumn := P.TextLength - APoint.FromEnd;
      if AColumn < 0 then
        AColumn := 0;
      Exit(True);
    end;
  end;
  { The paragraph is gone (deleted or joined by hand): stop at the end. }
  AParagraph := FEditor.Document.ParagraphCount - 1;
  AColumn := FEditor.Document.Paragraphs[AParagraph].TextLength;
  Result := False;
end;

procedure TSpellSession.Start;
var
  A, B: TCaretPos;
begin
  FWrapped := False;
  FFinished := False;
  FHasWord := False;
  FChecked := 0;
  FChanged := 0;
  if FEditor.HasSelection then
  begin
    FEditor.SelectionBounds(A, B);
    FWholeDocument := False;
    FStop := PointAt(B.Paragraph, FEditor.TextColumnOf(B));
    FEditor.SetCaretAtTextColumn(A.Paragraph, FEditor.TextColumnOf(A), False);
  end
  else
  begin
    FWholeDocument := True;
    FStop := PointAt(FEditor.Caret.Paragraph, FEditor.TextColumnOf(FEditor.Caret));
  end;
end;

function TSpellSession.FindNext: Boolean;
var
  A, B: TCaretPos;
  P, Col, StopP, StopCol: Integer;
  Pts: TCodePoints;
  W: TSpellWord;
  Key: string;
begin
  Result := False;
  FHasWord := False;
  if FFinished then
    Exit;
  W := Default(TSpellWord);
  if FEditor.HasSelection then
  begin
    FEditor.SelectionBounds(A, B);
    P := B.Paragraph;
    Col := FEditor.TextColumnOf(B);
  end
  else
  begin
    P := FEditor.Caret.Paragraph;
    Col := FEditor.TextColumnOf(FEditor.Caret);
  end;
  ResolvePoint(FStop, StopP, StopCol);
  if not FWholeDocument and ((P > StopP) or ((P = StopP) and (Col >= StopCol))) then
  begin
    FFinished := True;
    Exit;
  end;
  while True do
  begin
    Pts := Points(P);
    while NextSpellWord(Pts, Col, FOptions, W) do
    begin
      { Past the stop point?  Before wrapping, a whole-document check runs to
        the end; after it, it stops at the words that end by the start (the
        word under the starting caret was checked first). }
      if FWholeDocument then
      begin
        if FWrapped and ((P > StopP) or ((P = StopP) and (W.Till > StopCol))) then
        begin
          FFinished := True;
          Exit;
        end;
      end
      else if (P > StopP) or ((P = StopP) and (W.From >= StopCol)) then
      begin
        FFinished := True;
        Exit;
      end;
      Col := W.Till;
      Inc(FChecked);
      Key := UTF8Encode(W.Word);
      if FIgnore.IndexOf(Key) >= 0 then
        Continue;
      if FSpeller.IsCorrect(W.Word) then
        Continue;
      FCurrent := W;
      FCurrentRaw := FromCodePoints(Pts, W.From, W.Till - W.From);
      FParagraph := P;
      FHasWord := True;
      FEditor.SelectTextRange(P, W.From, W.Till);
      Exit(True);
    end;
    if (FWrapped or not FWholeDocument) and (P >= StopP) then
    begin
      FFinished := True;
      Exit;
    end;
    Inc(P);
    Col := 0;
    if P >= FEditor.Document.ParagraphCount then
    begin
      if not FWholeDocument or FWrapped then
      begin
        FFinished := True;
        Exit;
      end;
      FWrapped := True;
      P := 0;
    end;
  end;
end;

function TSpellSession.Suggestions: TWordList;
var
  I: Integer;
begin
  Result := nil;
  if not FHasWord then
    Exit;
  Result := FSpeller.Suggest(FCurrent.Word);
  for I := 0 to High(Result) do
    Result[I] := DocumentForm(Result[I], FCurrent.Word);
end;

{ Replaces the differing middle of a word; returns the change in length.
  Must run inside an undo group. }
function TSpellSession.ApplyChange(AParagraph: Integer; const AWord: TSpellWord;
  const ANew: UnicodeString): Integer;
var
  Pts, Old, NewPts: TCodePoints;
  Pre, Suf, A, B: Integer;
  Mid: UnicodeString;
begin
  Pts := Points(AParagraph);
  Old := Copy(Pts, AWord.From, AWord.Till - AWord.From);
  NewPts := ToCodePoints(ANew);
  CommonEnds(Old, NewPts, Pre, Suf);
  A := AWord.From + Pre;
  B := AWord.Till - Suf;
  Mid := FromCodePoints(NewPts, Pre, Length(NewPts) - Pre - Suf);
  if B > A then
  begin
    FEditor.SelectTextRange(AParagraph, A, B);
    if Mid = '' then
      FEditor.DeleteSelection
    else
      FEditor.TypeText(Mid);
  end
  else if Mid <> '' then
  begin
    FEditor.SetCaretAtTextColumn(AParagraph, A, False);
    FEditor.TypeText(Mid);
  end;
  Result := Length(NewPts) - Length(Old);
end;

procedure TSpellSession.CaretAfterCurrent(ADelta: Integer);
begin
  FEditor.SetCaretAtTextColumn(FParagraph, FCurrent.Till + ADelta, False);
end;

function CleanReplacement(const S: UnicodeString): UnicodeString;
var
  I: Integer;
begin
  Result := S;
  for I := 1 to Length(Result) do
    if (Result[I] = #10) or (Result[I] = #13) or (Result[I] = #9) then
      Result[I] := ' ';
end;

{ The current word is still selected and unchanged.  When the document was
  edited by hand meanwhile, the buttons do nothing to it and the next
  FindNext carries on from the caret. }
function TSpellSession.StillShown: Boolean;
var
  A, B: TCaretPos;
  Pts: TCodePoints;
begin
  Result := False;
  if not FHasWord then
    Exit;
  FHasWord := False;
  if not FEditor.HasSelection or (FParagraph >= FEditor.Document.ParagraphCount) then
    Exit;
  FEditor.SelectionBounds(A, B);
  if (A.Paragraph <> FParagraph) or (B.Paragraph <> FParagraph) or
    (FEditor.TextColumnOf(A) <> FCurrent.From) or (FEditor.TextColumnOf(B) <> FCurrent.Till) then
    Exit;
  Pts := Points(FParagraph);
  if FromCodePoints(Pts, FCurrent.From, FCurrent.Till - FCurrent.From) <> FCurrentRaw then
    Exit;
  FHasWord := True;
  Result := True;
end;

procedure TSpellSession.Change(const ANew: UnicodeString);
var
  Delta: Integer;
  S: UnicodeString;
begin
  if not StillShown then
    Exit;
  S := CleanReplacement(ANew);
  if S = FCurrent.Word then
  begin
    Skip;
    Exit;
  end;
  FEditor.BeginGroup('Spelling');
  try
    Delta := ApplyChange(FParagraph, FCurrent, S);
  finally
    FEditor.EndGroup;
  end;
  CaretAfterCurrent(Delta);
  Inc(FChanged);
  FHasWord := False;
end;

function TSpellSession.ChangeAll(const ANew: UnicodeString): Integer;
var
  Found: array of TSpellWord;
  P, N, K, Col, Delta, Before, Own: Integer;
  Pts: TCodePoints;
  W: TSpellWord;
  S, Target: UnicodeString;
begin
  Result := 0;
  if not StillShown then
    Exit;
  S := CleanReplacement(ANew);
  if S = FCurrent.Word then
  begin
    SkipAll;
    Exit;
  end;
  Target := FCurrent.Word;
  W := Default(TSpellWord);
  Before := 0;
  Own := 0;
  FEditor.BeginGroup('Spelling: change all');
  try
    for P := 0 to FEditor.Document.ParagraphCount - 1 do
    begin
      Pts := Points(P);
      Found := nil;
      N := 0;
      Col := 0;
      while NextSpellWord(Pts, Col, FOptions, W) do
      begin
        Col := W.Till;
        if W.Word <> Target then
          Continue;
        if N >= Length(Found) then
          SetLength(Found, N + 16);
        Found[N] := W;
        Inc(N);
      end;
      { Last first, so the columns of the earlier ones stay right. }
      for K := N - 1 downto 0 do
      begin
        Delta := ApplyChange(P, Found[K], S);
        if P = FParagraph then
          if Found[K].From < FCurrent.From then
            Inc(Before, Delta)
          else if Found[K].From = FCurrent.From then
            Own := Delta;
        Inc(Result);
      end;
    end;
  finally
    FEditor.EndGroup;
  end;
  { The caret goes after the current word as it now reads. }
  FCurrent.Till := FCurrent.Till + Before;
  CaretAfterCurrent(Own);
  Inc(FChanged, Result);
  FHasWord := False;
end;

procedure TSpellSession.Skip;
begin
  if not StillShown then
    Exit;
  CaretAfterCurrent(0);
  FHasWord := False;
end;

procedure TSpellSession.SkipAll;
begin
  if not StillShown then
    Exit;
  FIgnore.Add(UTF8Encode(FCurrent.Word));
  Skip;
end;

function TSpellSession.AddCurrent: Boolean;
begin
  Result := StillShown;
  if not Result then
    Exit;
  FSpeller.AddWord(FCurrent.Word);
  Skip;
end;

procedure TSpellSession.SwitchSpeller(ASpeller: TSpeller);
begin
  FSpeller := ASpeller;
  if StillShown then
    FEditor.SetCaretAtTextColumn(FParagraph, FCurrent.From, False);
  FHasWord := False;
end;

end.
