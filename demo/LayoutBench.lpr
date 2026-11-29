program LayoutBench;

{ Times a full layout against an incremental update after a one-character
  edit, on a large generated document, with a fixed-width measurer.
    ./bin/LayoutBench [paragraphs]   (default 5000) }

{$I defines.inc}

uses
  {$IFDEF UNIX}cwstring,{$ENDIF}
  SysUtils, DateUtils, AppSetup, DocumentTokens, DocumentModel, Layout;

type
  TFixed = class(TTextMeasurer)
    function TextWidth(const AFont: TFontSpec; const AText: UnicodeString): Double; override;
    procedure FontMetrics(const AFont: TFontSpec; out AAscent, ADescent: Double); override;
  end;

function TFixed.TextWidth(const AFont: TFontSpec; const AText: UnicodeString): Double;
begin
  Result := 7.0 * Length(AText) * AFont.Size / 12.0;
end;

procedure TFixed.FontMetrics(const AFont: TFontSpec; out AAscent, ADescent: Double);
begin
  AAscent := AFont.Size * 0.8;
  ADescent := AFont.Size * 0.2;
end;

const
  Sample = 'The quick brown fox jumps over the lazy dog while the five boxing ' +
    'wizards jump quickly, and pack my box with five dozen liquor jugs. ';

var
  Doc: TDocument;
  M: TFixed;
  L: TDocumentLayout;
  I, N: Integer;
  T0: TDateTime;

function Ms(const AStart: TDateTime): Int64;
begin
  Result := MilliSecondsBetween(Now, AStart);
end;

begin
  SetupUtf8;
  N := 5000;
  if ParamCount > 0 then
    N := StrToIntDef(ParamStr(1), N);
  Doc := TDocument.Create;
  M := TFixed.Create;
  L := TDocumentLayout.Create(Doc, M, 624, 6);
  L.PageHeight := 864;
  try
    for I := 0 to N - 1 do
    begin
      if I > 0 then Doc.AppendParagraph;
      Doc.AppendText(Doc.Paragraphs[I], Sample + Sample + Sample);
    end;
    T0 := Now;
    L.Build;
    WriteLn(Format('Full layout of %d paragraphs: %d ms, %d pages, %d paragraphs measured',
      [N, Ms(T0), L.PageCount, L.RelaidCount]));
    Doc.InsertText(DocPos(N div 2, 0, 10), 'x');
    T0 := Now;
    L.Update;
    WriteLn(Format('After typing one character: %d ms, %d paragraph(s) measured, ' +
      '%d placed on pages again', [Ms(T0), L.RelaidCount, L.PlacedCount]));
    T0 := Now;
    L.Update;
    WriteLn(Format('Update with nothing changed: %d ms', [Ms(T0)]));
  finally
    L.Free;
    M.Free;
    Doc.Free;
  end;
end.
