unit XmlHelpers;

{ Small XML helpers shared by the Word and OpenDocument readers and writers.

  The native format (Serialization) keeps its own escaping, which decides
  exactly what is written to an .owp file, and the ODT writer encodes
  document text with its own routine, because runs of spaces become
  <text:s/> elements there. }

{$I defines.inc}

interface

uses
  DOM;

{ Text for XML content or a double-quoted attribute: markup characters
  escaped, and characters XML 1.0 cannot hold (control characters other
  than tab, line feed and carriage return, U+FFFE, U+FFFF and unpaired
  surrogates) dropped, so the part always stays well-formed. }
function XmlEsc(const S: UnicodeString): UnicodeString;

{ An attribute of an element as a UTF-8 string ('' when it is missing). }
function AttrUtf8(El: TDOMElement; const AName: string): string;

{ Whether the element has the attribute (even an empty one). }
function HasAttr(El: TDOMElement; const AName: string): Boolean;

implementation

uses
  SysUtils;

function XmlEsc(const S: UnicodeString): UnicodeString;
var
  I: Integer;
  C: WideChar;
  SB: TUnicodeStringBuilder;
begin
  SB := TUnicodeStringBuilder.Create;
  try
    I := 1;
    while I <= Length(S) do
    begin
      C := S[I];
      case C of
        '&': SB.Append(UnicodeString('&amp;'));
        '<': SB.Append(UnicodeString('&lt;'));
        '>': SB.Append(UnicodeString('&gt;'));
        '"': SB.Append(UnicodeString('&quot;'));
        #9, #10, #13: SB.Append(C);
        #0..#8, #11, #12, #14..#31, #$FFFE, #$FFFF: ;
        #$D800..#$DBFF:
          if (I < Length(S)) and (S[I + 1] >= #$DC00) and (S[I + 1] <= #$DFFF) then
          begin
            SB.Append(C);
            SB.Append(S[I + 1]);
            Inc(I);
          end;
        #$DC00..#$DFFF: ;     { a lone low surrogate }
      else
        SB.Append(C);
      end;
      Inc(I);
    end;
    Result := SB.ToString;
  finally
    SB.Free;
  end;
end;

function AttrUtf8(El: TDOMElement; const AName: string): string;
begin
  Result := string(UTF8Encode(El.GetAttribute(UnicodeString(AName))));
end;

function HasAttr(El: TDOMElement; const AName: string): Boolean;
begin
  Result := El.hasAttribute(UnicodeString(AName));
end;

end.
