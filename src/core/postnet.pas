unit PostNet;

{ POSTNET barcodes (the US Postal Service's bar code for ZIP, ZIP+4 and
  delivery point codes).

  A barcode is a tall frame bar, five bars for each digit (two tall and three
  short), one check digit chosen so the digits add up to a multiple of ten,
  and a closing frame bar.  Bars are 22 to the inch, 0.020 inch wide, 0.125
  inch tall (tall) or 0.050 inch (short).  The barcode is made as a picture
  at 660 dots per inch, which gives whole-pixel bars exactly on that pitch. }

{$I defines.inc}

interface

uses
  SysUtils, Classes, FPImage, FPWritePNG;

const
  PostNetDpi = 660;

{ The ZIP, ZIP+4 or delivery point digits found at the end of ATexts: 5, 9 or
  11 digits, or '' when the text holds none.  "12345", "12345-6789" and
  "12345-6789-01" are recognised, as are the same with spaces. }
function ExtractPostalDigits(const AText: UnicodeString): string;

{ True for exactly 5, 9 or 11 digits. }
function PostNetDigitsValid(const ADigits: string): Boolean;

{ The check digit for the digits (not including any earlier check digit). }
function PostNetCheckDigit(const ADigits: string): Char;

{ The bars for the digits with the check digit and both frame bars: one
  character per bar, '1' for tall and '0' for short. }
function PostNetBars(const ADigits: string): string;

{ The barcode as a PNG file in memory.  PixelWidth and PixelHeight receive the
  size in dots at PostNetDpi. }
function RenderPostNet(const ADigits: string; out APixelWidth, APixelHeight: Integer): TBytes;

{ The width of the barcode in points. }
function PostNetWidthPoints(const ADigits: string): Double;

implementation


uses
  OwnedObjects, CoreStrings;
const
  { Five bars per digit, '1' = tall.  Index = digit. }
  Patterns: array[0..9] of string = ('11000', '00011', '00101', '00110', '01001',
    '01010', '01100', '10001', '10010', '10100');
  Pitch = 30;      { 660 / 22 }
  BarWidth = 13;   { 0.0197 inch }
  TallHeight = 83; { 0.1258 inch }
  ShortHeight = 33; { 0.05 inch }

function BarCount(const ADigits: string): Integer;
begin
  Result := (Length(ADigits) + 1) * 5 + 2;
end;

function ExtractPostalDigits(const AText: UnicodeString): string;
type
  TRun = record
    First, Len: Integer;
  end;
var
  Runs: array of TRun;
  I, N, Start, Last: Integer;
  InRun: Boolean;

  function Joined(AFrom, ATo: Integer): Boolean;
  var
    K: Integer;
  begin
    { Runs AFrom..ATo are separated only by a hyphen or a space. }
    Result := True;
    for K := AFrom to ATo - 1 do
      if Runs[K + 1].First - (Runs[K].First + Runs[K].Len) <> 1 then
        Exit(False)
      else if (AText[Runs[K].First + Runs[K].Len] <> '-') and (AText[Runs[K].First + Runs[K].Len] <> ' ') then
        Exit(False);
  end;

  function Take(AFrom, ATo: Integer): string;
  var
    K, J: Integer;
  begin
    Result := '';
    for K := AFrom to ATo do
      for J := Runs[K].First to Runs[K].First + Runs[K].Len - 1 do
        Result := Result + Char(Ord(AText[J]));
  end;

begin
  Result := '';
  Runs := nil;
  N := 0;
  InRun := False;
  Start := 0;
  for I := 1 to Length(AText) + 1 do
    if (I <= Length(AText)) and (AText[I] >= '0') and (AText[I] <= '9') then
    begin
      if not InRun then
      begin
        InRun := True;
        Start := I;
      end;
    end
    else if InRun then
    begin
      InRun := False;
      SetLength(Runs, N + 1);
      Runs[N].First := Start;
      Runs[N].Len := I - Start;
      Inc(N);
    end;
  { From the end: the last run that can start a ZIP. }
  for Last := N - 1 downto 0 do
  begin
    if Runs[Last].Len = 11 then
      Exit(Take(Last, Last));
    if Runs[Last].Len = 9 then
      Exit(Take(Last, Last));
    if Runs[Last].Len = 5 then
    begin
      if (Last + 2 < N) and (Runs[Last + 1].Len = 4) and (Runs[Last + 2].Len = 2) and
        Joined(Last, Last + 2) then
        Exit(Take(Last, Last + 2));
      if (Last + 1 < N) and (Runs[Last + 1].Len = 4) and Joined(Last, Last + 1) then
        Exit(Take(Last, Last + 1));
      if (Last + 1 < N) and (Runs[Last + 1].Len = 6) and Joined(Last, Last + 1) then
        Exit(Take(Last, Last + 1));
      Exit(Take(Last, Last));
    end;
  end;
end;

function PostNetBars(const ADigits: string): string;
var
  I: Integer;
  All: string;
begin
  if not PostNetDigitsValid(ADigits) then
    raise EConvertError.Create(rsErrAPOSTNETBarcodeNeeds59);
  All := ADigits + PostNetCheckDigit(ADigits);
  Result := '1';
  for I := 1 to Length(All) do
    Result := Result + Patterns[Ord(All[I]) - Ord('0')];
  Result := Result + '1';
end;

function PostNetCheckDigit(const ADigits: string): Char;
var
  I, Sum: Integer;
begin
  Sum := 0;
  for I := 1 to Length(ADigits) do
    Inc(Sum, Ord(ADigits[I]) - Ord('0'));
  Result := Char(Ord('0') + (10 - Sum mod 10) mod 10);
end;

function PostNetDigitsValid(const ADigits: string): Boolean;
var
  I: Integer;
begin
  I := Length(ADigits);
  Result := (I = 5) or (I = 9) or (I = 11);
  if Result then
    for I := 1 to Length(ADigits) do
      if not (ADigits[I] in ['0'..'9']) then
        Exit(False);
end;

function PostNetWidthPoints(const ADigits: string): Double;
begin
  { Rounded to 0.001 inch so the width reads cleanly in the codes. }
  Result := Round(((BarCount(ADigits) - 1) * Pitch + BarWidth) / PostNetDpi * 1000) / 1000 * 72;
end;

function RenderPostNet(const ADigits: string; out APixelWidth, APixelHeight: Integer): TBytes;
var
  Bars: string;
  Img: TFPMemoryImage;
  ImgOwner: specialize TOwned<TFPMemoryImage>;
  W: TFPWriterPNG;
  WOwner: specialize TOwned<TFPWriterPNG>;
  S: TMemoryStream;
  SOwner: specialize TOwned<TMemoryStream>;
  I, X, Y, H: Integer;
  Black, White: TFPColor;
begin
  Bars := PostNetBars(ADigits);
  APixelWidth := (Length(Bars) - 1) * Pitch + BarWidth;
  APixelHeight := TallHeight;
  Black := FPColor(0, 0, 0, 65535);
  White := FPColor(65535, 65535, 65535, 65535);
  Img := ImgOwner.Own(TFPMemoryImage.Create(APixelWidth, APixelHeight));
  W := WOwner.Own(TFPWriterPNG.Create);
  S := SOwner.Own(TMemoryStream.Create);
  for Y := 0 to APixelHeight - 1 do
    for X := 0 to APixelWidth - 1 do
      Img.Colors[X, Y] := White;
  for I := 1 to Length(Bars) do
  begin
    if Bars[I] = '1' then
      H := TallHeight
    else
      H := ShortHeight;
    for Y := APixelHeight - H to APixelHeight - 1 do
      for X := (I - 1) * Pitch to (I - 1) * Pitch + BarWidth - 1 do
        Img.Colors[X, Y] := Black;
  end;
  W.UseAlpha := False;
  W.GrayScale := True;
  W.WordSized := False;
  Img.SaveToStream(S, W);
  Result := nil;
  SetLength(Result, S.Size);
  S.Position := 0;
  S.ReadBuffer(Result[0], S.Size);
end;

end.
