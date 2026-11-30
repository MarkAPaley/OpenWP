unit LegalTexts;

{ The license, the third-party notices and the privacy policy, compiled
  into the program so that every copy carries them (Help > License, Help >
  Privacy Policy).  The texts are in legaltexts.inc, generated from LICENSE,
  docs/LICENSE-*.txt and docs/PRIVACY.md by tools/make_legal_texts.py; a
  test checks that it matches those files. }

{$I defines.inc}

interface

{$I legaltexts.inc}

{ The text of source AIndex (see LegalSourceNames), lines joined by
  LineEnding. }
function LegalSourceText(AIndex: Integer): UnicodeString;

{ OpenWP's license (MPL 2.0), then the notices of the parts from others. }
function LicenseText: UnicodeString;

function PrivacyText: UnicodeString;

implementation

uses
  SysUtils;

function LegalSourceText(AIndex: Integer): UnicodeString;
var
  I: Integer;
begin
  Result := '';
  if (AIndex < 0) or (AIndex >= LegalSourceCount) then
    Exit;
  for I := LegalStarts[AIndex] to LegalStarts[AIndex + 1] - 1 do
  begin
    if I > LegalStarts[AIndex] then
      Result := Result + LineEnding;
    Result := Result + LegalLines[I];
  end;
end;

function LicenseText: UnicodeString;
var
  I: Integer;
begin
  Result := 'OpenWP is free software under the Mozilla Public License 2.0, below.' +
    LineEnding + 'It includes parts made by others, under their own licenses; ' +
    'their notices follow the MPL.' + LineEnding + LineEnding + LegalSourceText(0);
  for I := 1 to LegalSourceCount - 2 do
    Result := Result + LineEnding + LineEnding +
      '------------------------------------------------------------------------' +
      LineEnding + LineEnding + LegalSourceText(I);
end;

function PrivacyText: UnicodeString;
begin
  Result := LegalSourceText(LegalSourceCount - 1);
end;

end.
