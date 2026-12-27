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
function XmlEsc(const S: unicodestring): unicodestring;

{ An attribute of an element as a UTF-8 string ('' when it is missing). }
function AttrUtf8(El: TDOMElement; const AName: String): String;

{ Whether the element has the attribute (even an empty one). }
function HasAttr(El: TDOMElement; const AName: String): Boolean;

implementation

uses
  OwnedObjects, SysUtils;

function AttrUtf8(El: TDOMElement; const AName: String): String;
begin
  Result := string(UTF8Encode(El.GetAttribute(unicodestring(AName))));
end;

function HasAttr(El: TDOMElement; const AName: String): Boolean;
begin
  Result := El.hasAttribute(unicodestring(AName));
end;

function XmlEsc(const S: unicodestring): unicodestring;
var
  I: Integer;
  C: widechar;
  SB: TUnicodeStringBuilder;
  SBOwner: specialize TOwned<TUnicodeStringBuilder>;
begin
  SB := SBOwner.Own(TUnicodeStringBuilder.Create);
  I := 1;
  while I <= Length(S) do
  begin
    C := S[I];
    case C of
      '&': SB.Append(unicodestring('&amp;'));
      '<': SB.Append(unicodestring('&lt;'));
      '>': SB.Append(unicodestring('&gt;'));
      '"': SB.Append(unicodestring('&quot;'));
      #9, #10, #13: SB.Append(C);
      #0..#8, #11, #12, #14..#31, #$FFFE, #$FFFF: ;
      #$D800..#$DBFF:
        if (I < Length(S)) and (S[I + 1] >= #$DC00) and
          (S[I + 1] <= #$DFFF) then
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
end;

end.
