unit Salvage;

{ Getting what can be got out of a damaged document.xml.

  document.xml is written with one element per line: the <paragraph>,
  <header>, <footer> and <footnote> tags that hold other elements each on a
  line of their own, and every other element (text, codes, pictures) on one
  line.  So damage, which comes as a run of wrong bytes, spoils a few lines and
  leaves the others whole.  SalvageDocumentXml goes through the lines in
  order and keeps every line that is still well-formed XML, rebuilds the
  nesting (a paragraph whose start tag was lost is started again, one whose
  end tag was lost is ended where the next one starts), keeps the readable
  part of a damaged <text> line with U+FFFD where the bytes were bad, and
  drops other damaged lines.  The result is a well-formed document.xml that
  keeps nearly all the text and formatting; what was on the bad lines is
  lost. }

{$I defines.inc}

interface

uses
  Classes, SysUtils;

{ ARaw is document.xml as it was found (possibly cut short).  ALost receives
  the number of lines that had to be dropped or patched.  AWithMedia False
  leaves out pictures (for a second try when a damaged picture spoils the
  document). }
function SalvageDocumentXml(const ARaw: RawByteString; AWithMedia: Boolean;
  out ALost: Integer): RawByteString;

{ The readable text of ARaw, for when even the salvaged XML cannot be read:
  the contents of the <text> lines, a paragraph per <paragraph>. }
function SalvageText(const ARaw: RawByteString): UnicodeString;

implementation

uses
  DOM, XMLRead, DocumentModel, Serialization;

{ The value of attribute AName in ALine, or ''. }
function AttrOf(const ALine, AName: RawByteString): RawByteString;
var
  A, B: Integer;
begin
  Result := '';
  A := Pos(' ' + AName + '="', ALine);
  if A = 0 then
    Exit;
  A := A + Length(AName) + 3;
  B := A;
  while (B <= Length(ALine)) and (ALine[B] <> '"') do
    Inc(B);
  Result := Copy(ALine, A, B - A);
end;

{ The valid UTF-8 of S, with U+FFFD for each run of bad bytes and without
  control characters. }
function CleanUtf8(const S: RawByteString): RawByteString;
const
  Replacement = #$EF#$BF#$BD;
var
  I, N, K: Integer;
  B: Byte;
  Ok, LastBad: Boolean;
begin
  Result := '';
  I := 1;
  LastBad := False;
  while I <= Length(S) do
  begin
    B := Ord(S[I]);
    if B < $80 then N := 1
    else if (B and $E0) = $C0 then N := 2
    else if (B and $F0) = $E0 then N := 3
    else if (B and $F8) = $F0 then N := 4
    else N := 0;
    Ok := (N > 0) and (I + N - 1 <= Length(S));
    if Ok then
      for K := 1 to N - 1 do
        if (Ord(S[I + K]) and $C0) <> $80 then
          Ok := False;
    if Ok and (N = 1) and (B < 32) and (B <> 9) then
      Ok := False;
    if Ok then
    begin
      Result := Result + Copy(S, I, N);
      Inc(I, N);
      LastBad := False;
    end
    else
    begin
      if not LastBad then
        Result := Result + Replacement;
      LastBad := True;
      Inc(I);
    end;
  end;
end;

{ Text with entities and markup characters made safe: known entities are
  kept, any other & < > becomes its entity. }
function EscapeLoose(const S: RawByteString): RawByteString;
const
  Entities: array[0..4] of string = ('&amp;', '&lt;', '&gt;', '&quot;', '&apos;');
var
  I, K, J: Integer;
  Done: Boolean;
begin
  Result := '';
  I := 1;
  while I <= Length(S) do
  begin
    if S[I] = '&' then
    begin
      Done := False;
      for K := 0 to High(Entities) do
        if Copy(S, I, Length(Entities[K])) = Entities[K] then
        begin
          Result := Result + Entities[K];
          Inc(I, Length(Entities[K]));
          Done := True;
          Break;
        end;
      if not Done and (Copy(S, I, 2) = '&#') then
      begin
        J := I + 2;
        while (J <= Length(S)) and (S[J] in ['0'..'9', 'x', 'a'..'f', 'A'..'F']) do
          Inc(J);
        if (J <= Length(S)) and (S[J] = ';') and (J > I + 2) then
        begin
          Result := Result + Copy(S, I, J - I + 1);
          I := J + 1;
          Done := True;
        end;
      end;
      if not Done then
      begin
        Result := Result + '&amp;';
        Inc(I);
      end;
    end
    else if S[I] = '<' then
    begin
      Result := Result + '&lt;';
      Inc(I);
    end
    else if S[I] = '>' then
    begin
      Result := Result + '&gt;';
      Inc(I);
    end
    else
    begin
      Result := Result + S[I];
      Inc(I);
    end;
  end;
end;

{ True when AInner, put in a document, loads: the line is well-formed and its
  values make sense. }
function Loads(const AInner: RawByteString): Boolean;
var
  S: TStringStream;
  D: TDocument;
begin
  Result := False;
  D := TDocument.Create;
  S := TStringStream.Create('<?xml version="1.0" encoding="UTF-8"?>' + LineEnding +
    '<document format="1">' + AInner + '</document>');
  try
    try
      LoadDocumentXml(D, S);
      Result := True;
    except
      Result := False;
    end;
  finally
    S.Free;
    D.Free;
  end;
end;

function StartsWith(const S, APrefix: RawByteString): Boolean;
begin
  Result := Copy(S, 1, Length(APrefix)) = APrefix;
end;

{ The text of a damaged <text> line, or '' when the line does not look like
  one. }
function TextOfDamagedLine(const ALine: RawByteString): RawByteString;
var
  A, B: Integer;
begin
  Result := '';
  A := Pos('<text>', ALine);
  if A > 0 then
    A := A + 6
  else if (Pos('</text>', ALine) > 0) and (Pos('>', ALine) < Pos('</text>', ALine)) then
    A := Pos('>', ALine) + 1
  else
    Exit;
  B := Pos('</text>', ALine);
  if B < A then
    B := Length(ALine) + 1;
  Result := Copy(ALine, A, B - A);
  if Result <> '' then
    Result := '<text>' + EscapeLoose(CleanUtf8(Result)) + '</text>';
end;

function WellFormed(const ALine: RawByteString): Boolean;
var
  S: TStringStream;
  X: TXMLDocument;
begin
  Result := False;
  X := nil;
  S := TStringStream.Create('<r>' + ALine + '</r>');
  try
    try
      ReadXMLFile(X, S);
      Result := True;
    except
      Result := False;
    end;
  finally
    X.Free;
    S.Free;
  end;
end;

type
  TContainer = (ctDocument, ctParagraph, ctHeader, ctFooter, ctFootnote);

function SalvageDocumentXml(const ARaw: RawByteString; AWithMedia: Boolean;
  out ALost: Integer): RawByteString;
var
  Lines: TStringList;
  Stack: array of TContainer;
  Out: TStringList;
  I: Integer;
  L, T: RawByteString;
  SeenParagraph: Boolean;
  MediaIds: TStringList;

  function Top: TContainer;
  begin
    Result := Stack[High(Stack)];
  end;

  procedure Push(C: TContainer; const ALine: RawByteString);
  begin
    SetLength(Stack, Length(Stack) + 1);
    Stack[High(Stack)] := C;
    Out.Add(ALine);
  end;

  procedure Pop;
  begin
    case Top of
      ctParagraph: Out.Add('</paragraph>');
      ctHeader: Out.Add('</header>');
      ctFooter: Out.Add('</footer>');
      ctFootnote: Out.Add('</footnote>');
    else
      ;   { the document itself is closed at the end }
    end;
    SetLength(Stack, Length(Stack) - 1);
  end;

  { Closes containers down to and including the innermost C, if open. }
  procedure CloseTo(C: TContainer);
  var
    K: Integer;
    Found: Boolean;
  begin
    Found := False;
    for K := High(Stack) downto 1 do
      if Stack[K] = C then
        Found := True;
    if not Found then
    begin
      Inc(ALost);
      Exit;
    end;
    while Top <> C do
      Pop;
    Pop;
  end;

  { Content goes inside a paragraph: start one if none is open. }
  procedure NeedParagraph;
  begin
    if Top <> ctParagraph then
      Push(ctParagraph, '<paragraph>');
    SeenParagraph := True;
  end;

  { A paragraph goes in the document, a header, a footer or a note. }
  procedure NewParagraph;
  begin
    if Top = ctParagraph then
    begin
      Pop;           { its end tag was lost }
      Inc(ALost);
    end;
    Push(ctParagraph, '<paragraph>');
    SeenParagraph := True;
  end;

begin
  ALost := 0;
  SeenParagraph := False;
  Lines := TStringList.Create;
  Out := TStringList.Create;
  MediaIds := TStringList.Create;
  try
    Lines.Text := ARaw;
    Out.Add('<?xml version="1.0" encoding="UTF-8"?>');
    Out.Add('<document format="1">');
    Stack := nil;
    SetLength(Stack, 1);
    Stack[0] := ctDocument;
    for I := 0 to Lines.Count - 1 do
    begin
      L := Trim(Lines[I]);
      if (L = '') or StartsWith(L, '<?xml') or StartsWith(L, '<document') or
        (L = '</document>') then
        Continue;
      if L = '<paragraph>' then
        NewParagraph
      else if L = '</paragraph>' then
        CloseTo(ctParagraph)
      else if L = '<footnote>' then
      begin
        NeedParagraph;
        Push(ctFootnote, L);
      end
      else if L = '</footnote>' then
        CloseTo(ctFootnote)
      else if (StartsWith(L, '<header ') or StartsWith(L, '<footer ')) and
        (L[Length(L)] = '>') and (L[Length(L) - 1] <> '/') and
        Loads('<paragraph>' + L + '<paragraph></paragraph></' + Copy(L, 2, 6) +
          '></paragraph>') then
      begin
        NeedParagraph;
        if StartsWith(L, '<header ') then
          Push(ctHeader, L)
        else
          Push(ctFooter, L);
      end
      else if L = '</header>' then
        CloseTo(ctHeader)
      else if L = '</footer>' then
        CloseTo(ctFooter)
      else if StartsWith(L, '<media ') then
      begin
        { Pictures come first, at the top level. }
        if AWithMedia and (Top = ctDocument) and not SeenParagraph and
          Loads(L + '<paragraph></paragraph>') then
        begin
          Out.Add(L);
          MediaIds.Add(AttrOf(L, 'id'));
        end
        else
          Inc(ALost);
      end
      else if StartsWith(L, '<image ') then
      begin
        { A picture whose data was lost cannot be shown. }
        if not AWithMedia then
          Continue;
        if WellFormed(L) and (MediaIds.IndexOf(AttrOf(L, 'media')) >= 0) then
        begin
          NeedParagraph;
          Out.Add(L);
        end
        else
          Inc(ALost);
      end
      else if Loads('<paragraph>' + L + '</paragraph>') then
      begin
        NeedParagraph;
        Out.Add(L);
      end
      else
      begin
        Inc(ALost);
        T := TextOfDamagedLine(L);
        if T <> '' then
        begin
          NeedParagraph;
          Out.Add(T);
        end;
      end;
    end;
    while Length(Stack) > 1 do
      Pop;
    if not SeenParagraph then
      Out.Add('<paragraph>' + LineEnding + '</paragraph>');
    Out.Add('</document>');
    Result := Out.Text;
  finally
    MediaIds.Free;
    Out.Free;
    Lines.Free;
  end;
end;

function SalvageText(const ARaw: RawByteString): UnicodeString;
var
  Lines: TStringList;
  I: Integer;
  L, T: RawByteString;
  Par: RawByteString;
  First: Boolean;
begin
  Result := '';
  Par := '';
  First := True;
  Lines := TStringList.Create;
  try
    Lines.Text := ARaw;
    for I := 0 to Lines.Count - 1 do
    begin
      L := Trim(Lines[I]);
      if L = '<paragraph>' then
      begin
        if not First then
          Result := Result + UTF8Decode(Par) + #10;
        First := False;
        Par := '';
      end
      else
      begin
        T := TextOfDamagedLine(L);
        if T <> '' then
        begin
          T := Copy(T, 7, Length(T) - 13);
          T := StringReplace(T, '&lt;', '<', [rfReplaceAll]);
          T := StringReplace(T, '&gt;', '>', [rfReplaceAll]);
          T := StringReplace(T, '&quot;', '"', [rfReplaceAll]);
          T := StringReplace(T, '&apos;', '''', [rfReplaceAll]);
          T := StringReplace(T, '&amp;', '&', [rfReplaceAll]);
          Par := Par + T;
        end;
      end;
    end;
    Result := Result + UTF8Decode(Par);
  finally
    Lines.Free;
  end;
end;

end.
