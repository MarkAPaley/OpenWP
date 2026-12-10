unit wpimage;

{ Embedded pictures.  The document keeps the original PNG or JPEG bytes; the
  pixel size is read from the file header so that layout needs no image
  library.  Other formats are converted to PNG by the host before they get
  here. }

{$mode objfpc}{$H+}

interface

uses
  SysUtils;

const
  { The character a picture occupies in the text, as in Unicode. }
  ObjectCharacter = $FFFC;

type
  TImageFormat = (ifPng, ifJpeg);

  IWpImage = interface
    ['{7C1B7E52-3E61-4B3C-9B58-0F6C1D5A4A10}']
    function GetData: TBytes;
    function GetFormat: TImageFormat;
    function GetPixelWidth: Integer;
    function GetPixelHeight: Integer;
    function GetUniqueID: QWord;
    property Data: TBytes read GetData;
    property Format: TImageFormat read GetFormat;
    property PixelWidth: Integer read GetPixelWidth;
    property PixelHeight: Integer read GetPixelHeight;
    { Differs between pictures created in this run. }
    property UniqueID: QWord read GetUniqueID;
  end;

  EImageError = class(Exception);

{ Builds a picture from file bytes; raises EImageError when they are not a
  readable PNG or JPEG. }
function CreateImage(const AData: TBytes): IWpImage;

{ Reads the format and pixel size from a PNG or JPEG header. }
function SniffImage(const AData: TBytes; out AFormat: TImageFormat;
  out AWidth, AHeight: Integer): Boolean;

{ True for the same picture object, or two pictures with the same bytes. }
function SameImage(const A, B: IWpImage): Boolean;

{ File extension for a format, with the dot. }
function ImageExtension(AFormat: TImageFormat): string;

implementation


uses
  CoreStrings;
type
  TWpImage = class(TInterfacedObject, IWpImage)
  private
    FData: TBytes;
    FFormat: TImageFormat;
    FID: QWord;
    FW, FH: Integer;

  public
    constructor Create(const AData: TBytes; AFormat: TImageFormat; AW, AH: Integer);
    function GetData: TBytes;
    function GetFormat: TImageFormat;
    function GetPixelHeight: Integer;
    function GetPixelWidth: Integer;
    function GetUniqueID: QWord;
  end;

var
  NextID: QWord = 0;

constructor TWpImage.Create(const AData: TBytes; AFormat: TImageFormat; AW, AH: Integer);
begin
  inherited Create;
  FData := AData;
  FFormat := AFormat;
  FW := AW;
  FH := AH;
  Inc(NextID);
  FID := NextID;
end;

function TWpImage.GetData: TBytes;
begin
  Result := FData;
end;

function TWpImage.GetFormat: TImageFormat;
begin
  Result := FFormat;
end;

function TWpImage.GetPixelHeight: Integer;
begin
  Result := FH;
end;

function TWpImage.GetPixelWidth: Integer;
begin
  Result := FW;
end;

function TWpImage.GetUniqueID: QWord;
begin
  Result := FID;
end;

function Be32(const D: TBytes; I: Integer): Cardinal;
begin
  Result := (Cardinal(D[I]) shl 24) or (Cardinal(D[I + 1]) shl 16) or
    (Cardinal(D[I + 2]) shl 8) or Cardinal(D[I + 3]);
end;

function CreateImage(const AData: TBytes): IWpImage;
var
  F: TImageFormat;
  W, H: Integer;
begin
  if not SniffImage(AData, F, W, H) then
    raise EImageError.Create(rsErrNotAReadablePNGOrJPEG);
  Result := TWpImage.Create(AData, F, W, H);
end;

function ImageExtension(AFormat: TImageFormat): string;
begin
  if AFormat = ifPng then
    Result := '.png'
  else
    Result := '.jpg';
end;

function SameImage(const A, B: IWpImage): Boolean;
begin
  if A = B then
    Exit(True);
  if (A = nil) or (B = nil) then
    Exit(False);
  Result := (A.Format = B.Format) and (Length(A.Data) = Length(B.Data)) and
    ((Length(A.Data) = 0) or (CompareByte(A.Data[0], B.Data[0], Length(A.Data)) = 0));
end;

function SniffImage(const AData: TBytes; out AFormat: TImageFormat;
  out AWidth, AHeight: Integer): Boolean;
const
  PngSig: array[0..7] of Byte = ($89, $50, $4E, $47, $0D, $0A, $1A, $0A);
var
  N, I, Len: Integer;
  M: Byte;
begin
  Result := False;
  AWidth := 0;
  AHeight := 0;
  N := Length(AData);
  if N < 24 then
    Exit;
  { PNG: signature, then the IHDR chunk with width and height. }
  if CompareByte(AData[0], PByte(@PngSig)^, 8) = 0 then
  begin
    if (AData[12] <> Ord('I')) or (AData[13] <> Ord('H')) or (AData[14] <> Ord('D')) or
      (AData[15] <> Ord('R')) then
      Exit;
    AFormat := ifPng;
    AWidth := Integer(Be32(AData, 16));
    AHeight := Integer(Be32(AData, 20));
    Result := (AWidth > 0) and (AHeight > 0) and (AWidth < 65536 * 4) and (AHeight < 65536 * 4);
    Exit;
  end;
  { JPEG: walk the markers up to a start-of-frame segment. }
  if (AData[0] = $FF) and (AData[1] = $D8) then
  begin
    AFormat := ifJpeg;
    I := 2;
    while I + 9 < N do
    begin
      if AData[I] <> $FF then
      begin
        Inc(I);
        Continue;
      end;
      M := AData[I + 1];
      if (M = $FF) then
      begin
        Inc(I);
        Continue;
      end;
      if (M = $D8) or (M = $01) or ((M >= $D0) and (M <= $D7)) or (M = 0) then
      begin
        Inc(I, 2);
        Continue;
      end;
      Len := (Integer(AData[I + 2]) shl 8) or AData[I + 3];
      if (M >= $C0) and (M <= $CF) and (M <> $C4) and (M <> $C8) and (M <> $CC) then
      begin
        AHeight := (Integer(AData[I + 5]) shl 8) or AData[I + 6];
        AWidth := (Integer(AData[I + 7]) shl 8) or AData[I + 8];
        Result := (AWidth > 0) and (AHeight > 0);
        Exit;
      end;
      if Len < 2 then
        Exit;
      Inc(I, 2 + Len);
    end;
  end;
end;

end.
