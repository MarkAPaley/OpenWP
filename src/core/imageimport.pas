unit ImageImport;

{ Pictures found inside imported files.  PNG and JPEG are kept as they are;
  BMP, GIF and TIFF are converted to PNG with the FPC image library (a GIF
  or TIFF keeps only its first frame).  Anything else (SVG, EMF, WMF, ...)
  cannot be shown and gives nil. }

{$mode objfpc}{$H+}

interface

uses
  SysUtils, WpImage;

function ImportImage(const AData: TBytes): IWpImage;

implementation

uses
  Classes, FPImage, FPReadBMP, FPReadGif, FPReadTiff, FPWritePNG;

function StartsWith(const AData: TBytes; const ASig: array of Byte): Boolean;
var
  I: Integer;
begin
  if Length(AData) < Length(ASig) then
    Exit(False);
  for I := 0 to High(ASig) do
    if AData[I] <> ASig[I] then
      Exit(False);
  Result := True;
end;

function ImportImage(const AData: TBytes): IWpImage;
var
  F: TImageFormat;
  W, H: Integer;
  Reader: TFPCustomImageReader;
  Writer: TFPWriterPNG;
  Img: TFPMemoryImage;
  Src, Dst: TMemoryStream;
  Png: TBytes;
begin
  Result := nil;
  if SniffImage(AData, F, W, H) then
    Exit(CreateImage(AData));
  if StartsWith(AData, [Ord('B'), Ord('M')]) then
    Reader := TFPReaderBMP.Create
  else if StartsWith(AData, [Ord('G'), Ord('I'), Ord('F'), Ord('8')]) then
    Reader := TFPReaderGif.Create
  else if StartsWith(AData, [Ord('I'), Ord('I'), 42, 0]) or StartsWith(AData, [Ord('M'), Ord('M'), 0, 42]) then
    Reader := TFPReaderTiff.Create
  else
    Exit;
  Img := TFPMemoryImage.Create(0, 0);
  Src := TMemoryStream.Create;
  Dst := TMemoryStream.Create;
  Writer := TFPWriterPNG.Create;
  try
    try
      Src.WriteBuffer(AData[0], Length(AData));
      Src.Position := 0;
      Img.LoadFromStream(Src, Reader);
      if (Img.Width < 1) or (Img.Height < 1) then
        Exit;
      Writer.UseAlpha := True;
      Img.SaveToStream(Dst, Writer);
      Png := nil;
      SetLength(Png, Dst.Size);
      Dst.Position := 0;
      if Dst.Size > 0 then
        Dst.ReadBuffer(Png[0], Dst.Size);
      Result := CreateImage(Png);
    except
      Result := nil;            { a damaged picture is left out, not fatal }
    end;
  finally
    Writer.Free;
    Dst.Free;
    Src.Free;
    Img.Free;
    Reader.Free;
  end;
end;

end.
