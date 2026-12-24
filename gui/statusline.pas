unit StatusLine;

{ The main window's status bar, drawn by the program itself so that it can
  be shown in any font and size the person chooses (View > Screen fonts):
  the system's status bar on Windows ignores a font set on it.  One line of
  text, cut short with "..." when the window is too narrow, on the colour
  and with the dividing line of a status bar.  Its height follows its font,
  measured with text in several scripts, as a font without Korean, say,
  borrows a taller one for it. }

{$I defines.inc}

interface

uses
  Classes, SysUtils, Controls, Graphics, LCLType, LCLIntf;

type
  TStatusLine = class(TCustomControl)
  private
    FText: string;
    procedure SetText(const AValue: string);

  protected
    procedure FontChanged(Sender: TObject); override;
    procedure Paint; override;

  public
    constructor Create(AOwner: TComponent); override;
    { Makes the bar as tall as its font needs. }
    procedure FitHeight;
    property Font;
    { The text shown (the name kept from TStatusBar). }
    property SimpleText: string read FText write SetText;
  end;

implementation

uses
  OwnedObjects;

const
  { Latin with accents and descenders, Hebrew, Cyrillic and Korean. }
  HeightSample = 'ÉWgjy שלום Жй 한글';

constructor TStatusLine.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  Color := clBtnFace;
  ParentColor := False;
  Height := 24;
end;

procedure TStatusLine.FitHeight;
var
  B: TBitmap;
  BOwner: specialize TOwned<TBitmap>;
begin
  B := BOwner.Own(TBitmap.Create);
  B.Canvas.Font.Assign(Font);
  Height := B.Canvas.TextHeight(HeightSample) + Scale96ToFont(8);
end;

procedure TStatusLine.FontChanged(Sender: TObject);
begin
  inherited FontChanged(Sender);
  FitHeight;
  Invalidate;
end;

procedure TStatusLine.Paint;
var
  R: TRect;
  Style: TTextStyle;
begin
  Canvas.Brush.Color := Color;
  Canvas.FillRect(ClientRect);
  Canvas.Pen.Color := clBtnShadow;
  Canvas.Line(0, 0, ClientWidth, 0);
  Canvas.Font.Assign(Font);
  Canvas.Font.Color := clBtnText;
  R := Rect(Scale96ToFont(4), 1, ClientWidth - Scale96ToFont(4), ClientHeight);
  Style := Canvas.TextStyle;
  Style.Layout := tlCenter;
  Style.SingleLine := True;
  Style.EndEllipsis := True;
  Style.Opaque := False;
  Style.ShowPrefix := False;
  Canvas.TextRect(R, R.Left, R.Top, FText, Style);
end;

procedure TStatusLine.SetText(const AValue: string);
begin
  if FText = AValue then
    Exit;
  FText := AValue;
  Invalidate;
end;

end.
