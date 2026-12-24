unit AboutDialog;

{ Help > About: the name and version, copyright, license and warranty, the
  project's website (a link), the WordPerfect trademark notice, the parts
  made by others, and the build details, with buttons to copy those details
  (for a bug report) and to read the licenses.  Built in code, so it needs
  no form resource. }

{$I defines.inc}

interface

uses
  Forms;

{ AVersionLine is the name, version and build ("OpenWP 0.24"); ADetails the
  lines about the build, the settings file and memory. }
procedure ShowAbout(const AVersionLine, ADetails: string);

{ The dialog built and fitted but not shown, owning its helper; for
  ShowAbout, and for checking the layout. }
function CreateAboutForm(const AVersionLine, ADetails: string): TForm;

implementation

uses
  OwnedObjects, Classes, SysUtils, Controls, StdCtrls, ExtCtrls, Buttons, Graphics,
  Math, Clipbrd, LCLIntf, DialogFit, AppIcon, AppInfo, LegalTexts, TextWindow,
  UIStrings;

const
  ProjectURL = 'https://github.com/MarkAPaley/OpenWP';
  StoreName = 'Open Word Processor';

type
  TAboutHelper = class(TComponent)
  public
    CopyBtn: TBitBtn;
    VersionLine, Details: string;
    procedure CopyClick(Sender: TObject);
    procedure LicenseClick(Sender: TObject);
    procedure LinkClick(Sender: TObject);
  end;

procedure TAboutHelper.CopyClick(Sender: TObject);
begin
  Clipboard.AsText := VersionLine + LineEnding + ProjectURL + LineEnding + Details;
  CopyBtn.Caption := rsAboutCopied;
end;

procedure TAboutHelper.LicenseClick(Sender: TObject);
begin
  ShowTextWindow(Format(rsLicenseTitle, [AppName]), LicenseText);
end;

procedure TAboutHelper.LinkClick(Sender: TObject);
begin
  OpenURL(ProjectURL);
end;

{ A label that wraps; FitWrappedLabels makes it as tall as its text. }
function AddText(F: TForm; const ACaption: string; ALeft, ATop, AWidth: Integer): TLabel;
begin
  Result := TLabel.Create(F);
  Result.Parent := F;
  Result.AutoSize := False;
  Result.WordWrap := True;
  Result.ShowAccelChar := False;
  Result.Caption := ACaption;
  Result.SetBounds(ALeft, ATop, AWidth, 4);
end;

{ AText with every line too wide for AWidth (in ACanvas's font) broken after
  a folder separator, so that a long path, which has no spaces for word
  wrapping, still fits.  A line with no separator to break at is left as it
  is. }
function BreakLongPaths(ACanvas: TCanvas; const AText: string; AWidth: Integer): string;
var
  Lines: TStringList;
  LinesOwner: specialize TOwned<TStringList>;
  I, Cut, K: Integer;
  Line, Rest: string;
begin
  Lines := LinesOwner.Own(TStringList.Create);
  Lines.Text := AText;
  Result := '';
  for I := 0 to Lines.Count - 1 do
  begin
    Rest := Lines[I];
    Line := '';
    while ACanvas.TextWidth(Rest) > AWidth do
    begin
      { The last separator that keeps the first part within the width. }
      Cut := 0;
      for K := 1 to Length(Rest) do
        if (Rest[K] in ['/', '\']) and (ACanvas.TextWidth(Copy(Rest, 1, K)) <= AWidth) then
          Cut := K;
      if Cut = 0 then
        Break;
      Line := Line + Copy(Rest, 1, Cut) + LineEnding;
      Delete(Rest, 1, Cut);
    end;
    if I > 0 then
      Result := Result + LineEnding;
    Result := Result + Line + Rest;
  end;
end;

procedure LoadIcon(AImage: TImage);
var
  Bytes: TBytes;
  S: TBytesStream;
  SOwner: specialize TOwned<TBytesStream>;
  Png: TPortableNetworkGraphic;
  PngOwner: specialize TOwned<TPortableNetworkGraphic>;
begin
  Bytes := PngIconBytes;
  if Length(Bytes) = 0 then
    Exit;
  S := SOwner.Own(TBytesStream.Create(Bytes));
  Png := PngOwner.Own(TPortableNetworkGraphic.Create);
  try
    Png.LoadFromStream(S);
    AImage.Picture.Assign(Png);
  except
    { No picture then: the dialog is complete without it. }
  end;
end;

function CreateAboutForm(const AVersionLine, ADetails: string): TForm;
const
  W = 520;           { client width, design pixels }
  M = 16;            { margin }
  TextX = 96;        { the text beside the icon }
  Gap = 10;          { between paragraphs }
var
  F: TForm;
  H: TAboutHelper;
  Icon: TImage;
  Title, Sub, Link, First, DetailsLbl: TLabel;
  LicenseBtn, OK: TBitBtn;
  Y, I, Need: Integer;
begin
  F := TForm.CreateNew(nil);
  try
    H := TAboutHelper.Create(F);       { freed with the form }
    H.VersionLine := AVersionLine;
    H.Details := ADetails;
    F.Caption := Format(rsAboutTitle, [AppName]);
    F.BorderStyle := bsDialog;
    F.Position := poMainFormCenter;
    F.ClientWidth := W;

    Icon := TImage.Create(F);
    Icon.Parent := F;
    Icon.SetBounds(M, M, 64, 64);
    Icon.Stretch := True;
    Icon.Proportional := True;
    Icon.Center := True;
    LoadIcon(Icon);

    { The text runs down in wrapped labels a Gap apart, each 4 pixels tall
      here: FitWrappedLabels grows them and moves what is below. }
    Title := AddText(F, AVersionLine, TextX, M, W - TextX - M);
    Sub := AddText(F, StoreName + LineEnding + AppTagline, TextX, M + 4 + 4, W - TextX - M);
    { Right under the subtitle for now; moved below the icon once the
      title's height is known. }
    Y := M + 4 + 4 + 4 + Gap;
    First := AddText(F, 'Copyright (C) 2026 Mark A Paley', M, Y, W - 2 * M);
    Inc(Y, 4 + Gap);
    AddText(F, rsAboutLicense, M, Y, W - 2 * M);
    Inc(Y, 4 + 4);

    Link := TLabel.Create(F);
    Link.Parent := F;
    Link.Caption := ProjectURL;
    Link.Font.Color := clBlue;
    Link.Font.Style := [fsUnderline];
    Link.Cursor := crHandPoint;
    Link.Hint := rsAboutWebsiteHint;
    Link.ShowHint := True;
    Link.OnClick := @H.LinkClick;
    Link.SetBounds(M, Y, 300, 20);
    Inc(Y, 20 + Gap);

    AddText(F, rsAboutInspired + ' ' + Format(rsAboutTrademark, [AppName]), M, Y, W - 2 * M);
    Inc(Y, 4 + Gap);
    AddText(F, rsAboutIncludes, M, Y, W - 2 * M);
    Inc(Y, 4 + Gap);
    DetailsLbl := AddText(F, ADetails, M, Y, W - 2 * M);
    Inc(Y, 4 + Gap + 6);

    H.CopyBtn := TBitBtn.Create(F);
    H.CopyBtn.Parent := F;
    { The longer caption while the buttons are fitted, so either fits. }
    if Length(rsAboutCopied) > Length(rsAboutCopyDetails) then
      H.CopyBtn.Caption := rsAboutCopied
    else
      H.CopyBtn.Caption := rsAboutCopyDetails;
    H.CopyBtn.OnClick := @H.CopyClick;
    H.CopyBtn.SetBounds(M, Y, 120, 28);

    LicenseBtn := TBitBtn.Create(F);
    LicenseBtn.Parent := F;
    LicenseBtn.Caption := rsMenuLicense;
    LicenseBtn.OnClick := @H.LicenseClick;
    LicenseBtn.SetBounds(M + 128, Y, 110, 28);

    OK := StockButton(F, bkOK);
    OK.Parent := F;
    OK.Caption := rsOK;
    OK.ModalResult := mrOk;
    OK.Default := True;
    OK.Cancel := True;
    OK.SetBounds(W - M - 84, Y, 84, 28);
    OK.Anchors := [akRight, akTop];
    F.ClientHeight := Y + 28 + M;

    ScaleToScreen(F);
    Title.Font.Size := ScaledPt(15);
    Title.Font.Style := [fsBold];
    F.HandleNeeded;
    F.Canvas.Font := DetailsLbl.Font;
    DetailsLbl.Caption := BreakLongPaths(F.Canvas, ADetails, DetailsLbl.Width);
    FitToText(F);
    { The text below starts under the icon or the subtitle, whichever ends
      lower. }
    Need := Max(Icon.Top + Icon.Height, Sub.Top + Sub.Height) +
      ScreenPx(F, Gap) - First.Top;
    if Need > 0 then
    begin
      Y := First.Top;
      for I := 0 to F.ControlCount - 1 do
        if F.Controls[I].Top >= Y then
          F.Controls[I].Top := F.Controls[I].Top + Need;
      F.ClientHeight := F.ClientHeight + Need;
    end;
    H.CopyBtn.Caption := rsAboutCopyDetails;
    F.ActiveControl := OK;
  except
    F.Free;
    raise;
  end;
  Result := F;
end;

procedure ShowAbout(const AVersionLine, ADetails: string);
var
  F: TForm;
  FormOwner: specialize TOwned<TForm>;
begin
  F := FormOwner.Own(CreateAboutForm(AVersionLine, ADetails));
  F.ShowModal;
end;

end.
