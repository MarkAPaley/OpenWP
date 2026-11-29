unit TestHelpers;

{ Shared fixtures and assertions for the test suite. }

{$I defines.inc}

interface

uses
  SysUtils, Classes, fpcunit, DocumentTokens, DocumentModel;

{ U+1D518, a character outside the Basic Multilingual Plane (one code
  point, two UTF-16 units). }
{ A tab set from text in points (for example '72 144R. every 36'). }
function TabSetOf(const AText: UnicodeString): TTabSet;
function Astral: UnicodeString;

{ Hebrew for "hello". }
function HebrewHello: UnicodeString;

{ Compares UnicodeStrings and reports both on failure. }
procedure AssertU(const AMessage: string; const AExpected, AActual: UnicodeString); overload;
procedure AssertU(const AExpected, AActual: UnicodeString); overload;

{ One paragraph:  Text("Hello ")  BOLD ON  Text("world")  BOLD OFF  Text("!")
  Element indexes 0..4. }
procedure BuildHelloWorld(Doc: TDocument);

function ToggleOn(T: TToggleKind): TToggleElement;
function ToggleOff(T: TToggleKind): TToggleElement;

{ True when every element ID in the document is non-zero and unique. }
function ElementIDsUnique(Doc: TDocument): Boolean;

{ Fails unless the document invariants hold: at least one paragraph, no empty
  text element, no two adjacent text elements, unique non-zero IDs. }
procedure AssertInvariants(const AMessage: string; Doc: TDocument);

{ A path in the system temp directory built with CombinePath. }
function TempFilePath(const AName: string): string;

type
  TImageElementArray = array of TImageElement;

{ The picture codes of a paragraph, in order. }
function ImagesIn(P: TParagraph): TImageElementArray;

{ A small picture file ('png', 'bmp' or 'tiff') of the given pixel size. }
function PictureFile(const AKind: string; AW, AH: Integer): TBytes;

{ Bytes as a raw string, for writing into package parts, and back. }
function BytesStr(const B: TBytes): string;
function StrBytes(const S: string): TBytes;

implementation

uses
  PathUtils, FPImage, FPWritePNG, FPWriteBMP, FPWriteTiff;

function TabSetOf(const AText: UnicodeString): TTabSet;
begin
  if not TryParseTabSet(AText, False, Result) then
    raise Exception.Create('bad tab set in test: ' + string(AText));
end;

function Astral: UnicodeString;
begin
  Result := UnicodeString(WideChar($D835)) + UnicodeString(WideChar($DD18));
end;

function HebrewHello: UnicodeString;
begin
  Result := 'שלום';
end;

procedure AssertU(const AMessage: string; const AExpected, AActual: UnicodeString); overload;
begin
  if AExpected <> AActual then
    TAssert.Fail(AMessage + ': expected <' + string(UTF8Encode(AExpected)) +
      '> but was <' + string(UTF8Encode(AActual)) + '>');
end;

procedure AssertU(const AExpected, AActual: UnicodeString);
begin
  AssertU('', AExpected, AActual);
end;

function ToggleOn(T: TToggleKind): TToggleElement;
begin
  Result := TToggleElement.Create(T, True);
end;

function ToggleOff(T: TToggleKind): TToggleElement;
begin
  Result := TToggleElement.Create(T, False);
end;

procedure BuildHelloWorld(Doc: TDocument);
var
  P: TParagraph;
begin
  Doc.Reset;
  P := Doc.Paragraphs[0];
  Doc.AppendText(P, 'Hello ');
  Doc.AppendElement(P, ToggleOn(tgBold));
  Doc.AppendText(P, 'world');
  Doc.AppendElement(P, ToggleOff(tgBold));
  Doc.AppendText(P, '!');
end;

function ElementIDsUnique(Doc: TDocument): Boolean;
var
  Seen: TStringList;
  PI, EI: Integer;
  Key: string;
begin
  Result := True;
  Seen := TStringList.Create;
  try
    Seen.Sorted := True;
    Seen.Duplicates := dupError;
    for PI := 0 to Doc.ParagraphCount - 1 do
      for EI := 0 to Doc.Paragraphs[PI].Count - 1 do
      begin
        if Doc.Paragraphs[PI][EI].ID = 0 then
          Exit(False);
        Key := IntToStr(Doc.Paragraphs[PI][EI].ID);
        if Seen.IndexOf(Key) >= 0 then
          Exit(False);
        Seen.Add(Key);
      end;
  finally
    Seen.Free;
  end;
end;

procedure AssertInvariants(const AMessage: string; Doc: TDocument);
var
  PI, EI: Integer;
  P: TParagraph;
begin
  if Doc.ParagraphCount < 1 then
    TAssert.Fail(AMessage + ': no paragraphs');
  for PI := 0 to Doc.ParagraphCount - 1 do
  begin
    P := Doc.Paragraphs[PI];
    for EI := 0 to P.Count - 1 do
    begin
      if (P[EI].Kind = ikText) and (TTextElement(P[EI]).Text = '') then
        TAssert.Fail(AMessage + ': empty text element');
      if (EI > 0) and (P[EI].Kind = ikText) and (P[EI - 1].Kind = ikText) then
        TAssert.Fail(AMessage + ': adjacent text elements');
    end;
  end;
  if not ElementIDsUnique(Doc) then
    TAssert.Fail(AMessage + ': element IDs are not unique');
end;

function TempFilePath(const AName: string): string;
begin
  Result := CombinePath(GetTempDir, AName);
end;

function ImagesIn(P: TParagraph): TImageElementArray;
var
  I: Integer;
begin
  Result := nil;
  for I := 0 to P.Count - 1 do
    if P[I].Kind = ikImage then
    begin
      SetLength(Result, Length(Result) + 1);
      Result[High(Result)] := TImageElement(P[I]);
    end;
end;

function PictureFile(const AKind: string; AW, AH: Integer): TBytes;
var
  Img: TFPMemoryImage;
  W: TFPCustomImageWriter;
  M: TMemoryStream;
  X, Y: Integer;
begin
  Img := TFPMemoryImage.Create(AW, AH);
  M := TMemoryStream.Create;
  if AKind = 'bmp' then
    W := TFPWriterBMP.Create
  else if AKind = 'tiff' then
    W := TFPWriterTiff.Create
  else
    W := TFPWriterPNG.Create;
  try
    for Y := 0 to AH - 1 do
      for X := 0 to AW - 1 do
        if (X + Y) mod 2 = 0 then
          Img.Colors[X, Y] := colBlack
        else
          Img.Colors[X, Y] := colWhite;
    Img.SaveToStream(M, W);
    Result := nil;
    SetLength(Result, M.Size);
    M.Position := 0;
    if M.Size > 0 then
      M.ReadBuffer(Result[0], M.Size);
  finally
    W.Free;
    M.Free;
    Img.Free;
  end;
end;

function StrBytes(const S: string): TBytes;
begin
  Result := nil;
  SetLength(Result, Length(S));
  if Length(S) > 0 then
    Move(S[1], Result[0], Length(S));
end;

function BytesStr(const B: TBytes): string;
begin
  Result := '';
  SetLength(Result, Length(B));
  if Length(B) > 0 then
    Move(B[0], Result[1], Length(B));
end;

end.
