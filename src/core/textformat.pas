unit TextFormat;

{ Plain text (.txt): open and export.

  Reading detects the encoding: a byte order mark means UTF-8, UTF-16 little
  or big endian; without one the file is UTF-8 when it is valid UTF-8, and
  Windows-1252 otherwise (the usual encoding of old text files).  Line ends
  (CR LF, LF, CR) start new paragraphs, tabs stay tabs, other control
  characters are dropped.  A text file has no formatting, so the new document
  uses the default font and page setup.

  Exporting writes UTF-8 without a byte order mark, one line per paragraph and
  the platform's line ending.  Formatting codes, page breaks and pictures
  are not written; list items start with their bullet or number. }

{$I defines.inc}

interface

uses
  Classes, SysUtils, DocumentModel;

const
  TextExtension = '.txt';

type
  TTextEncoding = (teUtf8, teUtf8Bom, teUtf16Le, teUtf16Be, teWindows1252);

  ETextError = class(Exception);

{ Decodes the bytes of a text file; AEncoding receives what was detected. }
function DecodeText(const ABytes: TBytes; out AEncoding: TTextEncoding): UnicodeString;

{ Replaces the document with the text. }
procedure LoadDocumentFromTextString(ADoc: TDocument; const AText: UnicodeString);
function LoadDocumentFromText(ADoc: TDocument; const AFileName: string): TTextEncoding;

{ The text of the document, one line per paragraph. }
function DocumentToText(ADoc: TDocument; const AEol: string): UnicodeString;
procedure SaveDocumentAsText(ADoc: TDocument; const AFileName: string);

implementation

uses
  UnicodeUtils, DocumentTokens, Formatting, ListNumbering;

const
  { Windows-1252 from 0x80 to 0x9F; the five undefined bytes map to themselves. }
  Cp1252: array[0..31] of Word = (
    $20AC, $0081, $201A, $0192, $201E, $2026, $2020, $2021, $02C6, $2030, $0160, $2039,
    $0152, $008D, $017D, $008F, $0090, $2018, $2019, $201C, $201D, $2022, $2013, $2014,
    $02DC, $2122, $0161, $203A, $0153, $009D, $017E, $0178);

{ Drops control characters (except the tab), replaces stray surrogates and the
  object character, and removes a byte order mark inside the text. }
function CleanLine(const S: UnicodeString): UnicodeString;
var
  SB: TUnicodeStringBuilder;
  I: Integer;
  C: WideChar;
begin
  SB := TUnicodeStringBuilder.Create;
  try
    I := 1;
    while I <= Length(S) do
    begin
      C := S[I];
      if IsHighSurrogate(C) and (I < Length(S)) and IsLowSurrogate(S[I + 1]) then
      begin
        SB.Append(C);
        SB.Append(S[I + 1]);
        Inc(I);
      end
      else if IsHighSurrogate(C) or IsLowSurrogate(C) or (C = WideChar($FFFC)) then
        SB.Append(WideChar($FFFD))
      else if (C = #9) or (Ord(C) >= 32) and (C <> WideChar($7F)) and (C <> WideChar($FEFF)) then
        SB.Append(C);
      Inc(I);
    end;
    Result := SB.ToString;
  finally
    SB.Free;
  end;
end;

function DocumentToText(ADoc: TDocument; const AEol: string): UnicodeString;
var
  I, J, EI: Integer;
  T: UnicodeString;
  SB: TUnicodeStringBuilder;
  E, Marker: UnicodeString;
  State, Fmt: TFormattingState;
  Counters: TListCounters;
  P: TParagraph;
begin
  E := UnicodeString(AEol);
  State := DefaultFormattingState(ADoc.Defaults);
  ResetListCounters(Counters);
  SB := TUnicodeStringBuilder.Create;
  try
    for I := 0 to ADoc.ParagraphCount - 1 do
    begin
      P := ADoc.Paragraphs[I];
      { A list item starts with its bullet or number, four spaces in for
        each level below the first; body text in a list is four spaces in
        for each level. }
      Fmt := State;
      for EI := 0 to P.Count - 1 do
        if P[EI].Kind in [ikList, ikStyle] then
          ApplyElement(Fmt, P[EI]);
      for EI := 0 to P.Count - 1 do
        ApplyElement(State, P[EI]);
      EndParagraph(State);
      Marker := NextListMarker(Counters, Fmt.ListStyle, Fmt.ListScheme, Fmt.ListLevel,
        ParagraphListStart(P));
      if Marker <> '' then
      begin
        for J := 2 to Fmt.ListLevel do
          SB.Append(UnicodeString('    '));
        SB.Append(Marker).Append(WideChar(' '));
      end
      else if Fmt.ListStyle = lsBody then
        for J := 1 to Fmt.ListLevel do
          SB.Append(UnicodeString('    '));
      T := P.PlainText;
      { Plain text has no soft hyphens (they would show up as stray
        characters) and a hard hyphen is written as an ordinary one. }
      for J := 1 to Length(T) do
        if T[J] = WideChar($2011) then
          SB.Append(WideChar('-'))
        else if (T[J] <> WideChar($FFFC)) and (T[J] <> WideChar($00AD)) then
          SB.Append(T[J]);
      SB.Append(E);
    end;
    Result := SB.ToString;
  finally
    SB.Free;
  end;
end;

function IsValidUtf8(const B: TBytes; AStart: Integer): Boolean;
var
  I, N, Need: Integer;
  C: Byte;
begin
  Result := False;
  I := AStart;
  N := Length(B);
  while I < N do
  begin
    C := B[I];
    if C < $80 then
      Need := 0
    else if (C >= $C2) and (C <= $DF) then
      Need := 1
    else if (C >= $E0) and (C <= $EF) then
      Need := 2
    else if (C >= $F0) and (C <= $F4) then
      Need := 3
    else
      Exit;
    Inc(I);
    while Need > 0 do
    begin
      if (I >= N) or ((B[I] and $C0) <> $80) then
        Exit;
      Inc(I);
      Dec(Need);
    end;
  end;
  Result := True;
end;

function LoadDocumentFromText(ADoc: TDocument; const AFileName: string): TTextEncoding;
var
  F: TFileStream;
  B: TBytes;
begin
  try
    F := TFileStream.Create(AFileName, fmOpenRead or fmShareDenyWrite);
    try
      B := nil;
      SetLength(B, F.Size);
      if F.Size > 0 then
        F.ReadBuffer(B[0], F.Size);
    finally
      F.Free;
    end;
  except
    on E: EStreamError do
      raise ETextError.Create(E.Message);
    on E: EFOpenError do
      raise ETextError.Create(E.Message);
  end;
  LoadDocumentFromTextString(ADoc, DecodeText(B, Result));
end;

procedure LoadDocumentFromTextString(ADoc: TDocument; const AText: UnicodeString);
var
  I, Start: Integer;
  P: TParagraph;
  First: Boolean;

  procedure Emit(AFrom, ATill: Integer);
  var
    Line: UnicodeString;
  begin
    if First then
      First := False
    else
      ADoc.AppendParagraph;
    P := ADoc.Paragraphs[ADoc.ParagraphCount - 1];
    Line := CleanLine(Copy(AText, AFrom, ATill - AFrom));
    if Line <> '' then
      ADoc.AppendText(P, Line);
  end;

begin
  ADoc.Reset;
  First := True;
  Start := 1;
  I := 1;
  while I <= Length(AText) do
  begin
    if (AText[I] = #13) or (AText[I] = #10) then
    begin
      Emit(Start, I);
      if (AText[I] = #13) and (I < Length(AText)) and (AText[I + 1] = #10) then
        Inc(I);
      Start := I + 1;
    end;
    Inc(I);
  end;
  { A last line without a line end; a file that ends with one has no extra
    empty paragraph. }
  if Start <= Length(AText) then
    Emit(Start, Length(AText) + 1);
end;

procedure SaveDocumentAsText(ADoc: TDocument; const AFileName: string);
var
  S: RawByteString;
  F: TFileStream;
begin
  S := UTF8Encode(DocumentToText(ADoc, LineEnding));
  F := TFileStream.Create(AFileName, fmCreate);
  try
    if Length(S) > 0 then
      F.WriteBuffer(S[1], Length(S));
  finally
    F.Free;
  end;
end;

function Utf16From(const B: TBytes; AStart: Integer; ABigEndian: Boolean): UnicodeString;
var
  N, I: Integer;
  U: Word;
begin
  N := (Length(B) - AStart) div 2;
  Result := '';
  SetLength(Result, N);
  for I := 0 to N - 1 do
  begin
    if ABigEndian then
      U := (Word(B[AStart + 2 * I]) shl 8) or B[AStart + 2 * I + 1]
    else
      U := (Word(B[AStart + 2 * I + 1]) shl 8) or B[AStart + 2 * I];
    Result[I + 1] := WideChar(U);
  end;
end;

function Utf8From(const B: TBytes; AStart: Integer): UnicodeString;
var
  S: RawByteString;
begin
  S := '';
  SetLength(S, Length(B) - AStart);
  if Length(S) > 0 then
    Move(B[AStart], S[1], Length(S));
  SetCodePage(S, CP_UTF8, False);
  Result := UTF8Decode(S);
end;

function DecodeText(const ABytes: TBytes; out AEncoding: TTextEncoding): UnicodeString;
var
  I: Integer;
  C: Byte;
  N: Integer;
begin
  N := Length(ABytes);
  if (N >= 3) and (ABytes[0] = $EF) and (ABytes[1] = $BB) and (ABytes[2] = $BF) then
  begin
    AEncoding := teUtf8Bom;
    Exit(Utf8From(ABytes, 3));
  end;
  if (N >= 2) and (ABytes[0] = $FF) and (ABytes[1] = $FE) then
  begin
    AEncoding := teUtf16Le;
    Exit(Utf16From(ABytes, 2, False));
  end;
  if (N >= 2) and (ABytes[0] = $FE) and (ABytes[1] = $FF) then
  begin
    AEncoding := teUtf16Be;
    Exit(Utf16From(ABytes, 2, True));
  end;
  if IsValidUtf8(ABytes, 0) then
  begin
    AEncoding := teUtf8;
    Exit(Utf8From(ABytes, 0));
  end;
  AEncoding := teWindows1252;
  SetLength(Result, N);
  for I := 0 to N - 1 do
  begin
    C := ABytes[I];
    if (C >= $80) and (C <= $9F) then
      Result[I + 1] := WideChar(Cp1252[C - $80])
    else
      Result[I + 1] := WideChar(C);
  end;
end;

end.
