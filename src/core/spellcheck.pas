unit SpellCheck;

{ The spelling check as a command: walks the words of the document (see
  SpellWords), stops at each one the speller does not know, and changes,
  skips or adds it as asked.  No GUI here; the Spelling window only shows
  the current word and passes the buttons on.

  The body text comes first.  Where to go on from there is always the
  editor's caret (the end of the selection while a word is shown), so
  editing the document by hand while the window is open simply carries on
  from where you typed.  The point where the body check ends is kept as a
  paragraph ID and a distance from the end of that paragraph, so changes
  before it do not move it.  Without a selection the body check runs from the
  caret to the end of the document and then from the start back to the
  caret; with a selection it checks only the words that the selection
  touches.

  Then the headers, footers and footnotes, in document order (all of them, or
  with a selection those whose code lies inside it).  Each is checked by a
  session of its own over a copy of its content, in an editor of its own; a
  change there is written back by replacing the code with one holding the
  changed copy, one undo step like any change in the body.  The main editor
  shows where the note or header is (a footnote's number is selected).  If
  the content was changed meanwhile (undo, or edited by hand), its check
  starts again from its beginning with what it now holds.

  A change replaces only the part of the word that differs (see CommonEnds),
  so a code in the middle of a word stays where it is unless it lies inside
  the part that changes.  Every change is one undo step; Change all changes
  the word everywhere (body, headers, footers and footnotes) as one undo
  step.  Codes nested inside a header or note are not looked into. }

{$I defines.inc}

interface

uses
  SysUtils, Classes, EditCommands, DocumentTokens, DocumentModel, Editor, TextSearch,
  SpellWords;

type
  TWordList = array of UnicodeString;

  { What the check needs from a dictionary. }
  TSpeller = class
  public
    { Known from now on, for as long as this speller lives. }
    procedure AddWord(const AWord: UnicodeString); virtual; abstract;
    function IsCorrect(const AWord: UnicodeString): Boolean; virtual; abstract;
    function Suggest(const AWord: UnicodeString): TWordList; virtual; abstract;
  end;

  { A speller over a plain list of words (tests; also what the personal
    dictionary adds to). }
  TListSpeller = class(TSpeller)
  private
    FWords: TStringList;

  public
    constructor Create;
    procedure AddWord(const AWord: UnicodeString); override;
    function IsCorrect(const AWord: UnicodeString): Boolean; override;
    function Suggest(const AWord: UnicodeString): TWordList; override;
    destructor Destroy; override;
  end;

  TCheckPoint = record
    ParagraphID: QWord;
    FromEnd: Integer;        { text columns between the point and the paragraph end }
  end;

  TSpellPhase = (spBody, spContents, spDone);

  TSpellSession = class
  private
    FBodyDone: Boolean;
    FChecked, FChanged: Integer;
    { headers, footers and footnotes }
    { The content codes to check, in order; for each every element ID it has
      had (a change replaces the code, undo brings the old one back). }
    FCodeIDs: array of array of QWord;
    FCodeIndex: Integer;
    FCurrent: TSpellWord;
    FCurrentRaw: UnicodeString;
    FEditor: TEditor;
    FHasWord: Boolean;
    FIgnore: TStringList;
    FOptions: TSpellWordOptions;
    FParagraph: Integer;
    FPhase: TSpellPhase;
    FSpeller: TSpeller;
    FStartPoint: TCheckPoint;   { the start of the selection }
    FStop: TCheckPoint;      { the start (whole document) or the end of the selection }
    FSub: TSpellSession;
    FSubDoc: TDocument;
    FSubEditor: TEditor;
    FWhere: string;
    { body }
    FWholeDocument: Boolean;
    FWithContents: Boolean;
    FWrapped: Boolean;
    procedure BodyChange(const ANew: UnicodeString);
    function BodyFindNext: Boolean;
    procedure BodySkip;
    procedure CaretAfterCurrent(ADelta: Integer);
    procedure CloseSub;
    procedure CollectCodes;
    procedure CommitSub;
    function GetChanged: Integer;
    function GetChecked: Integer;
    function GetCurrentWord: UnicodeString;
    function GetFinished: Boolean;
    function GetHasWord: Boolean;
    function GetWhere: string;
    function LocateCode(AIndex: Integer; out AParagraph, AElement: Integer): Boolean;
    function OpenSub(AParagraph, AColumn: Integer): Boolean;
    function PointAt(AParagraph, AColumn: Integer): TCheckPoint;
    function Points(AParagraph: Integer): TCodePoints;
    procedure RenameCode(AOld, ANew: QWord);
    function ResolvePoint(const APoint: TCheckPoint; out AParagraph, AColumn: Integer): Boolean;
    procedure SetOptions(const AValue: TSpellWordOptions);
    procedure ShowCodeInMain;
    function StillShown: Boolean;
    function SubReady: Boolean;

  public
    { AIgnore holds the words of Skip all (UTF-8; make it case-sensitive) and
      is shared between checks; the caller owns it and the speller.
      AWithContents adds headers, footers and footnotes after the body. }
    constructor Create(AEditor: TEditor; ASpeller: TSpeller; AIgnore: TStringList;
      const AOptions: TSpellWordOptions; AWithContents: Boolean = True);
    { Adds the current word to the speller (the caller also keeps it in the
      personal dictionary); False when the word is no longer shown. }
    function AddCurrent: Boolean;
    { Replaces the current word.  Call FindNext afterwards. }
    procedure Change(const ANew: UnicodeString);
    { Replaces every occurrence of the current word in the document, headers,
      footers and footnotes included, as one undo step; returns the number of
      words changed. }
    function ChangeAll(const ANew: UnicodeString): Integer;
    { Selects the next unknown word and returns True, or returns False when
      the check is complete. }
    function FindNext: Boolean;
    procedure Skip;
    procedure SkipAll;
    { Fixes the range from the editor's selection or caret. }
    procedure Start;
    { Checks the body from the caret to the end of the document only. }
    procedure StartToEnd;
    { Suggestions for the current word, written as the document writes it. }
    function Suggestions: TWordList;
    { Goes on with another dictionary, checking the current word again. }
    procedure SwitchSpeller(ASpeller: TSpeller);
    destructor Destroy; override;
    property CurrentWord: UnicodeString read GetCurrentWord;
    property Finished: Boolean read GetFinished;
    property HasWord: Boolean read GetHasWord;
    property Options: TSpellWordOptions read FOptions write SetOptions;
    { '' in the body, else 'Header A', 'Footnote 3' and so on. }
    property Where: string read GetWhere;
    property WholeDocument: Boolean read FWholeDocument;
    property WordsChanged: Integer read GetChanged;
    property WordsChecked: Integer read GetChecked;
  end;

{ For the document's right-click menu: the word to check that a text column
  of a paragraph falls in or just after, by the same rules as a spelling
  check.  False when there is none there. }
function SpellWordAt(AEditor: TEditor; AParagraph, AColumn: Integer;
  const AOptions: TSpellWordOptions; out AWord: TSpellWord): Boolean;
{ Replaces such a word as one undo step, leaving codes inside it where they
  are when they lie outside the part that changes, and puts the caret after
  it. }
procedure ChangeSpellWord(AEditor: TEditor; AParagraph: Integer;
  const AWord: TSpellWord; const ANew: UnicodeString);

{ The personal dictionary: one word per line, UTF-8. }
function LoadWordList(const AFileName: string): TWordList;
procedure AppendWordToList(const AFileName: string; const AWord: UnicodeString);

implementation

uses
  OwnedObjects, UnicodeUtils, CoreStrings;

{ ---- TListSpeller ---- }

constructor TListSpeller.Create;
begin
  inherited Create;
  FWords := TStringList.Create;
  FWords.Sorted := True;
  FWords.CaseSensitive := True;
  FWords.Duplicates := dupIgnore;
end;

procedure TListSpeller.AddWord(const AWord: UnicodeString);
begin
  FWords.Add(UTF8Encode(DictionaryForm(AWord)));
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

destructor TListSpeller.Destroy;
begin
  FWords.Free;
  inherited Destroy;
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

function CleanReplacement(const S: UnicodeString): UnicodeString; forward;

function CleanReplacement(const S: UnicodeString): UnicodeString;
var
  I: Integer;
begin
  Result := S;
  for I := 1 to Length(Result) do
    if (Result[I] = #10) or (Result[I] = #13) or (Result[I] = #9) then
      Result[I] := ' ';
end;

function ContentOf(E: TInlineElement): TDocument;
begin
  if E is THeaderFooterElement then
    Result := THeaderFooterElement(E).Content
  else if E is TFootnoteElement then
    Result := TFootnoteElement(E).Content
  else
    Result := nil;
end;

{ ---- word list files ---- }

function LoadWordList(const AFileName: string): TWordList;
var
  L: TStringList;
  LOwner: specialize TOwned<TStringList>;
  I: Integer;
  S: string;
begin
  Result := nil;
  if not FileExists(AFileName) then
    Exit;
  L := LOwner.Own(TStringList.Create);
  L.LoadFromFile(AFileName);
  for I := 0 to L.Count - 1 do
  begin
    S := Trim(L[I]);
    if (S = '') or (S[1] = '#') then
      Continue;
    SetLength(Result, Length(Result) + 1);
    Result[High(Result)] := UTF8Decode(S);
  end;
end;

function ParagraphPoints(AEditor: TEditor; AParagraph: Integer): TCodePoints;
begin
  Result := ToCodePoints(AEditor.Document.Paragraphs[AParagraph].PlainText);
end;

{ Replaces the differing middle of a word; returns the change in length.
  Must run inside an undo group. }
function ApplyChange(FEditor: TEditor; AParagraph: Integer; const AWord: TSpellWord;
  const ANew: UnicodeString): Integer;
var
  Pts, Old, NewPts: TCodePoints;
  Pre, Suf, A, B: Integer;
  Mid: UnicodeString;
begin
  Pts := ParagraphPoints(FEditor, AParagraph);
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

{ Changes every ATarget in an editor's document (no undo group of its own).
  For the word at (ACurPara, ACurFrom), if any, ABefore is the change in
  length of the words before it in its paragraph and AOwn its own. }
function ChangeAllIn(AEditor: TEditor; const AOptions: TSpellWordOptions;
  const ATarget, ANew: UnicodeString; ACurPara, ACurFrom: Integer;
  out ABefore, AOwn: Integer): Integer;
var
  Found: array of TSpellWord;
  P, N, K, Col, Delta: Integer;
  Pts: TCodePoints;
  W: TSpellWord;
begin
  Result := 0;
  ABefore := 0;
  AOwn := 0;
  W := Default(TSpellWord);
  for P := 0 to AEditor.Document.ParagraphCount - 1 do
  begin
    Pts := ParagraphPoints(AEditor, P);
    Found := nil;
    N := 0;
    Col := 0;
    while NextSpellWord(Pts, Col, AOptions, W) do
    begin
      Col := W.Till;
      if W.Word <> ATarget then
        Continue;
      if N >= Length(Found) then
        SetLength(Found, N + 16);
      Found[N] := W;
      Inc(N);
    end;
    { Last first, so the columns of the earlier ones stay right. }
    for K := N - 1 downto 0 do
    begin
      Delta := ApplyChange(AEditor, P, Found[K], ANew);
      if P = ACurPara then
        if Found[K].From < ACurFrom then
          Inc(ABefore, Delta)
        else if Found[K].From = ACurFrom then
          AOwn := Delta;
      Inc(Result);
    end;
  end;
end;

procedure ChangeSpellWord(AEditor: TEditor; AParagraph: Integer;
  const AWord: TSpellWord; const ANew: UnicodeString);
var
  Delta: Integer;
  S: UnicodeString;
begin
  S := CleanReplacement(ANew);
  if S = AWord.Word then
    Exit;
  AEditor.BeginGroup(rsUndoSpelling);
  try
    Delta := ApplyChange(AEditor, AParagraph, AWord, S);
  finally
    AEditor.EndGroup;
  end;
  AEditor.SetCaretAtTextColumn(AParagraph, AWord.Till + Delta, False);
end;

function SpellWordAt(AEditor: TEditor; AParagraph, AColumn: Integer;
  const AOptions: TSpellWordOptions; out AWord: TSpellWord): Boolean;
begin
  AWord := Default(TSpellWord);
  Result := (AParagraph >= 0) and (AParagraph < AEditor.Document.ParagraphCount) and
    NextSpellWord(ParagraphPoints(AEditor, AParagraph), AColumn - 1, AOptions, AWord) and
    (AWord.From <= AColumn);
end;

{ The same code holding ADoc (taken over). }
function WithContent(E: TInlineElement; ADoc: TDocument): TInlineElement;
begin
  if E is THeaderFooterElement then
    Result := THeaderFooterElement.Create(THeaderFooterElement(E).Which,
      THeaderFooterElement(E).Occurrence, ADoc)
  else
    Result := TFootnoteElement.Create(ADoc);
end;

{ ---- TSpellSession ---- }

constructor TSpellSession.Create(AEditor: TEditor; ASpeller: TSpeller;
  AIgnore: TStringList; const AOptions: TSpellWordOptions; AWithContents: Boolean);
begin
  inherited Create;
  FEditor := AEditor;
  FSpeller := ASpeller;
  FIgnore := AIgnore;
  FOptions := AOptions;
  FWithContents := AWithContents;
end;

function TSpellSession.AddCurrent: Boolean;
begin
  Result := False;
  if FPhase = spBody then
  begin
    Result := StillShown;
    if not Result then
      Exit;
    FSpeller.AddWord(FCurrent.Word);
    BodySkip;
  end
  else if SubReady then
    Result := FSub.AddCurrent;
end;

procedure TSpellSession.BodyChange(const ANew: UnicodeString);
var
  Delta: Integer;
  S: UnicodeString;
begin
  if not StillShown then
    Exit;
  S := CleanReplacement(ANew);
  if S = FCurrent.Word then
  begin
    BodySkip;
    Exit;
  end;
  FEditor.BeginGroup(rsUndoSpelling);
  try
    Delta := ApplyChange(FEditor, FParagraph, FCurrent, S);
  finally
    FEditor.EndGroup;
  end;
  CaretAfterCurrent(Delta);
  Inc(FChanged);
  FHasWord := False;
end;

function TSpellSession.BodyFindNext: Boolean;
var
  A, B: TCaretPos;
  P, Col, StopP, StopCol: Integer;
  Pts: TCodePoints;
  W: TSpellWord;
  Key: string;
begin
  Result := False;
  FHasWord := False;
  if FBodyDone then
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
    FBodyDone := True;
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
          FBodyDone := True;
          Exit;
        end;
      end
      else if (P > StopP) or ((P = StopP) and (W.From >= StopCol)) then
      begin
        FBodyDone := True;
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
      FBodyDone := True;
      Exit;
    end;
    Inc(P);
    Col := 0;
    if P >= FEditor.Document.ParagraphCount then
    begin
      if not FWholeDocument or FWrapped then
      begin
        FBodyDone := True;
        Exit;
      end;
      FWrapped := True;
      P := 0;
    end;
  end;
end;

procedure TSpellSession.BodySkip;
begin
  if not StillShown then
    Exit;
  CaretAfterCurrent(0);
  FHasWord := False;
end;

procedure TSpellSession.CaretAfterCurrent(ADelta: Integer);
begin
  FEditor.SetCaretAtTextColumn(FParagraph, FCurrent.Till + ADelta, False);
end;

procedure TSpellSession.Change(const ANew: UnicodeString);
begin
  if FPhase = spBody then
    BodyChange(ANew)
  else if SubReady then
  begin
    if CleanReplacement(ANew) = FSub.CurrentWord then
      FSub.Skip
    else
    begin
      FSub.Change(ANew);
      CommitSub;
      Inc(FChanged);
    end;
  end;
end;

function TSpellSession.ChangeAll(const ANew: UnicodeString): Integer;
var
  S, Target: UnicodeString;
  InBody: Boolean;
  CurIndex, I: Integer;
  OldID: QWord;
  IsCur: Boolean;
  CurPara, CurFrom, SubPara, SubTill, Before, Own, SubBefore, SubOwn, K: Integer;
  P, E: Integer;
  Para: TParagraph;
  Copy: TDocument;
  Ed: TEditor;
  NewCode: TInlineElement;
  Dummy1, Dummy2: Integer;
begin
  Result := 0;
  InBody := FPhase = spBody;
  if InBody then
  begin
    if not StillShown then
      Exit;
    Target := FCurrent.Word;
    CurPara := FParagraph;
    CurFrom := FCurrent.From;
    CurIndex := -1;
    SubPara := -1;
    SubTill := 0;
  end
  else
  begin
    if not SubReady then
      Exit;
    Target := FSub.FCurrent.Word;
    CurPara := -1;
    CurFrom := -1;
    CurIndex := FCodeIndex;
    SubPara := FSub.FParagraph;
    SubTill := FSub.FCurrent.Till;
  end;
  S := CleanReplacement(ANew);
  if S = Target then
  begin
    SkipAll;
    Exit;
  end;
  SubBefore := 0;
  SubOwn := 0;
  FEditor.BeginGroup(rsUndoSpellingChangeAll);
  try
    Inc(Result, ChangeAllIn(FEditor, FOptions, Target, S, CurPara, CurFrom, Before, Own));
    if FWithContents then
      for P := 0 to FEditor.Document.ParagraphCount - 1 do
      begin
        Para := FEditor.Document.Paragraphs[P];
        for E := 0 to Para.Count - 1 do
        begin
          if ContentOf(Para[E]) = nil then
            Continue;
          OldID := Para[E].ID;
          Copy := CopyDocument(ContentOf(Para[E]));
          Ed := TEditor.Create(Copy);
          try
            IsCur := False;
            if CurIndex >= 0 then
              for I := 0 to High(FCodeIDs[CurIndex]) do
                if FCodeIDs[CurIndex][I] = OldID then
                  IsCur := True;
            if IsCur then
              K := ChangeAllIn(Ed, FOptions, Target, S, SubPara, FSub.FCurrent.From,
                SubBefore, SubOwn)
            else
              K := ChangeAllIn(Ed, FOptions, Target, S, -1, -1, Dummy1, Dummy2);
          finally
            Ed.Free;
          end;
          if K = 0 then
          begin
            Copy.Free;
            Continue;
          end;
          NewCode := WithContent(Para[E], Copy);
          FEditor.ReplaceCode(P, E, NewCode);
          RenameCode(OldID, NewCode.ID);
          Inc(Result, K);
        end;
      end;
  finally
    FEditor.EndGroup;
  end;
  Inc(FChanged, Result);
  if InBody then
  begin
    { The caret goes after the current word as it now reads. }
    FCurrent.Till := FCurrent.Till + Before;
    CaretAfterCurrent(Own);
    FHasWord := False;
  end
  else
  begin
    { Go on in the changed note from after the current word. }
    CloseSub;
    OpenSub(SubPara, SubTill + SubBefore + SubOwn);
  end;
end;

procedure TSpellSession.CloseSub;
begin
  if FSub <> nil then
    Inc(FChecked, FSub.WordsChecked);
  FreeAndNil(FSub);
  FreeAndNil(FSubEditor);
  FreeAndNil(FSubDoc);
end;

{ Writes the changed copy back: one undo step. }
procedure TSpellSession.CommitSub;
var
  P, E: Integer;
  Old: QWord;
  NewCode: TInlineElement;
begin
  if not LocateCode(FCodeIndex, P, E) then
    Exit;
  Old := FEditor.Document.Paragraphs[P][E].ID;
  NewCode := WithContent(FEditor.Document.Paragraphs[P][E], CopyDocument(FSubDoc));
  FEditor.BeginGroup(rsUndoSpelling);
  try
    FEditor.ReplaceCode(P, E, NewCode);
  finally
    FEditor.EndGroup;
  end;
  RenameCode(Old, NewCode.ID);
end;

{ ---- the public commands: the body, or the current header or note ---- }

function TSpellSession.FindNext: Boolean;
begin
  Result := False;
  if FPhase = spBody then
  begin
    if BodyFindNext then
      Exit(True);
    if FWithContents then
    begin
      FPhase := spContents;
      CollectCodes;
      FCodeIndex := -1;
    end
    else
      FPhase := spDone;
  end;
  while FPhase = spContents do
  begin
    if FSub <> nil then
    begin
      if FSub.FindNext then
      begin
        ShowCodeInMain;
        Exit(True);
      end;
      CloseSub;
    end;
    Inc(FCodeIndex);
    if FCodeIndex > High(FCodeIDs) then
      FPhase := spDone
    else
      OpenSub(0, 0);
  end;
end;

function TSpellSession.GetChanged: Integer;
begin
  Result := FChanged;
end;

function TSpellSession.GetChecked: Integer;
begin
  Result := FChecked;
  if FSub <> nil then
    Inc(Result, FSub.WordsChecked);
end;

function TSpellSession.GetCurrentWord: UnicodeString;
begin
  if FPhase = spContents then
  begin
    if FSub <> nil then
      Result := FSub.CurrentWord
    else
      Result := '';
  end
  else
    Result := FCurrent.Word;
end;

function TSpellSession.GetFinished: Boolean;
begin
  Result := FPhase = spDone;
end;

function TSpellSession.GetHasWord: Boolean;
begin
  if FPhase = spContents then
    Result := (FSub <> nil) and FSub.HasWord
  else
    Result := (FPhase = spBody) and FHasWord;
end;

function TSpellSession.GetWhere: string;
begin
  if FPhase = spContents then
    Result := FWhere
  else
    Result := '';
end;

function TSpellSession.LocateCode(AIndex: Integer; out AParagraph, AElement: Integer): Boolean;
var
  P, E, I: Integer;
  Para: TParagraph;
begin
  for P := 0 to FEditor.Document.ParagraphCount - 1 do
  begin
    Para := FEditor.Document.Paragraphs[P];
    for E := 0 to Para.Count - 1 do
      for I := 0 to High(FCodeIDs[AIndex]) do
        if Para[E].ID = FCodeIDs[AIndex][I] then
        begin
          AParagraph := P;
          AElement := E;
          Exit(ContentOf(Para[E]) <> nil);
        end;
  end;
  AParagraph := -1;
  AElement := -1;
  Result := False;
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

function TSpellSession.Points(AParagraph: Integer): TCodePoints;
begin
  Result := ToCodePoints(FEditor.Document.Paragraphs[AParagraph].PlainText);
end;

procedure TSpellSession.RenameCode(AOld, ANew: QWord);
var
  I, K: Integer;
begin
  for I := 0 to High(FCodeIDs) do
    for K := 0 to High(FCodeIDs[I]) do
      if FCodeIDs[I][K] = AOld then
      begin
        FCodeIDs[I] := Concat(FCodeIDs[I], [ANew]);
        Exit;
      end;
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

procedure TSpellSession.SetOptions(const AValue: TSpellWordOptions);
begin
  FOptions := AValue;
  if FSub <> nil then
    FSub.Options := AValue;
end;

procedure TSpellSession.Skip;
begin
  if FPhase = spBody then
    BodySkip
  else if SubReady then
    FSub.Skip;
end;

procedure TSpellSession.SkipAll;
begin
  if FPhase = spBody then
  begin
    if not StillShown then
      Exit;
    FIgnore.Add(UTF8Encode(FCurrent.Word));
    BodySkip;
  end
  else if SubReady then
    FSub.SkipAll;
end;

procedure TSpellSession.Start;
var
  A, B: TCaretPos;
begin
  CloseSub;
  FPhase := spBody;
  FCodeIDs := nil;
  FWrapped := False;
  FBodyDone := False;
  FHasWord := False;
  FChecked := 0;
  FChanged := 0;
  if FEditor.HasSelection then
  begin
    FEditor.SelectionBounds(A, B);
    FWholeDocument := False;
    FStartPoint := PointAt(A.Paragraph, FEditor.TextColumnOf(A));
    FStop := PointAt(B.Paragraph, FEditor.TextColumnOf(B));
    FEditor.SetCaretAtTextColumn(A.Paragraph, FEditor.TextColumnOf(A), False);
  end
  else
  begin
    FWholeDocument := True;
    FStop := PointAt(FEditor.Caret.Paragraph, FEditor.TextColumnOf(FEditor.Caret));
    FStartPoint := FStop;
  end;
end;

procedure TSpellSession.StartToEnd;
var
  Last: Integer;
begin
  CloseSub;
  FPhase := spBody;
  FCodeIDs := nil;
  FWrapped := False;
  FBodyDone := False;
  FHasWord := False;
  FChecked := 0;
  FChanged := 0;
  FWholeDocument := False;
  FEditor.SetCaretAtTextColumn(FEditor.Caret.Paragraph, FEditor.TextColumnOf(FEditor.Caret), False);
  FStartPoint := PointAt(FEditor.Caret.Paragraph, FEditor.TextColumnOf(FEditor.Caret));
  Last := FEditor.Document.ParagraphCount - 1;
  FStop := PointAt(Last, FEditor.Document.Paragraphs[Last].TextLength);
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

{ The current note or header still holds what its copy started from.  If
  not (undone, edited by hand or deleted), its check starts again from the
  beginning at the next FindNext. }
function TSpellSession.SubReady: Boolean;
var
  P, E: Integer;
begin
  Result := (FSub <> nil) and FSub.HasWord and LocateCode(FCodeIndex, P, E) and
    ContentsEqual(ContentOf(FEditor.Document.Paragraphs[P][E]), FSubDoc);
  if not Result and (FSub <> nil) then
  begin
    CloseSub;
    Dec(FCodeIndex);
  end;
end;

function TSpellSession.Suggestions: TWordList;
var
  I: Integer;
begin
  Result := nil;
  if FPhase = spContents then
  begin
    if FSub <> nil then
      Result := FSub.Suggestions;
    Exit;
  end;
  if not FHasWord then
    Exit;
  Result := FSpeller.Suggest(FCurrent.Word);
  for I := 0 to High(Result) do
    Result[I] := DocumentForm(Result[I], FCurrent.Word);
end;

procedure TSpellSession.SwitchSpeller(ASpeller: TSpeller);
begin
  FSpeller := ASpeller;
  if FPhase = spContents then
  begin
    if FSub <> nil then
      FSub.SwitchSpeller(ASpeller);
    Exit;
  end;
  if StillShown then
    FEditor.SetCaretAtTextColumn(FParagraph, FCurrent.From, False);
  FHasWord := False;
end;

destructor TSpellSession.Destroy;
begin
  CloseSub;
  inherited Destroy;
end;

{ ---- headers, footers and footnotes ---- }

function CodeColumn(AParagraph: TParagraph; AElement: Integer): Integer;
var
  I: Integer;
begin
  Result := 0;
  for I := 0 to AElement - 1 do
    if AParagraph[I].Kind = ikText then
      Inc(Result, CodePointLength(TTextElement(AParagraph[I]).Text));
end;

procedure TSpellSession.CollectCodes;
var
  P, E, SP, SC, EP, EC, Col, N: Integer;
  Para: TParagraph;
begin
  FCodeIDs := nil;
  N := 0;
  if not FWholeDocument then
  begin
    ResolvePoint(FStartPoint, SP, SC);
    ResolvePoint(FStop, EP, EC);
  end
  else
  begin
    SP := 0;
    SC := 0;
    EP := MaxInt;
    EC := 0;
  end;
  for P := 0 to FEditor.Document.ParagraphCount - 1 do
  begin
    Para := FEditor.Document.Paragraphs[P];
    for E := 0 to Para.Count - 1 do
    begin
      if ContentOf(Para[E]) = nil then
        Continue;
      if not FWholeDocument then
      begin
        Col := CodeColumn(Para, E);
        if (P < SP) or ((P = SP) and (Col < SC)) then
          Continue;
        if (P > EP) or ((P = EP) and (Col >= EC)) then
          Continue;
      end;
      SetLength(FCodeIDs, N + 1);
      FCodeIDs[N] := [Para[E].ID];
      Inc(N);
    end;
  end;
end;

const
  HFNames: array[THeaderFooterKind] of string = (rsSpellHeaderA, rsSpellHeaderB, rsSpellFooterA,
    rsSpellFooterB);

{ Starts the check of the current code's content at (AParagraph, AColumn) of
  a fresh copy.  False when the code is gone. }
function TSpellSession.OpenSub(AParagraph, AColumn: Integer): Boolean;
var
  P, E, I, PI, N: Integer;
  Code: TInlineElement;
begin
  CloseSub;
  Result := LocateCode(FCodeIndex, P, E);
  if not Result then
    Exit;
  Code := FEditor.Document.Paragraphs[P][E];
  if Code is THeaderFooterElement then
    FWhere := HFNames[THeaderFooterElement(Code).Which]
  else
  begin
    N := 0;
    for PI := 0 to P do
      for I := 0 to FEditor.Document.Paragraphs[PI].Count - 1 do
        if ((PI < P) or (I <= E)) and (FEditor.Document.Paragraphs[PI][I].Kind = ikFootnote) then
          Inc(N);
    FWhere := Format(rsSpellFootnote, [N]);
  end;
  FSubDoc := CopyDocument(ContentOf(Code));
  FSubEditor := TEditor.Create(FSubDoc);
  FSub := TSpellSession.Create(FSubEditor, FSpeller, FIgnore, FOptions, False);
  if AParagraph >= FSubDoc.ParagraphCount then
    AParagraph := FSubDoc.ParagraphCount - 1;
  FSubEditor.SetCaretAtTextColumn(AParagraph, AColumn, False);
  FSub.StartToEnd;
end;

{ Shows in the main editor where the current header or note is: a
  footnote's number is selected, for a header the caret goes to its code. }
procedure TSpellSession.ShowCodeInMain;
var
  P, E, Col: Integer;
begin
  if not LocateCode(FCodeIndex, P, E) then
    Exit;
  Col := CodeColumn(FEditor.Document.Paragraphs[P], E);
  if FEditor.Document.Paragraphs[P][E].Kind = ikFootnote then
    FEditor.SelectTextRange(P, Col, Col + 1)
  else
    FEditor.SetCaretAtTextColumn(P, Col, False);
end;

end.
