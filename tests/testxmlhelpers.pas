unit TestXmlHelpers;

{ Tests for the XML helpers shared by the Word and OpenDocument formats. }

{$I defines.inc}

interface

uses
  SysUtils, Classes, fpcunit, testregistry, DOM, XMLRead, XmlHelpers;

type
  TXmlHelperTests = class(TTestCase)
  published
    procedure MarkupIsEscaped;
    procedure ForbiddenCharactersAreDropped;
    procedure SurrogatePairsAreKeptLoneOnesDropped;
    procedure EscapedTextParsesBack;
    procedure AttributesAreRead;
  end;

implementation

procedure TXmlHelperTests.MarkupIsEscaped;
begin
  AssertEquals('a &amp; b &lt;c&gt; &quot;d&quot; ''e''',
    string(UTF8Encode(XmlEsc('a & b <c> "d" ''e'''))));
end;

procedure TXmlHelperTests.ForbiddenCharactersAreDropped;
var
  S: UnicodeString;
begin
  S := 'a' + #1 + 'b' + #11 + 'c' + #31 + 'd' + WideChar($FFFE) + WideChar($FFFF) +
    #9 + #10 + #13 + 'e';
  AssertTrue(XmlEsc(S) = 'abcd' + #9 + #10 + #13 + 'e');
end;

procedure TXmlHelperTests.SurrogatePairsAreKeptLoneOnesDropped;
var
  Pair: UnicodeString;
begin
  Pair := WideChar($D83D) + WideChar($DE00);
  AssertTrue('pair kept', XmlEsc('x' + Pair + 'y') = 'x' + Pair + 'y');
  AssertTrue('lone high', XmlEsc('x' + WideChar($D83D) + 'y') = 'xy');
  AssertTrue('lone low', XmlEsc('x' + WideChar($DE00) + 'y') = 'xy');
  AssertTrue('high at the end', XmlEsc('x' + WideChar($D83D)) = 'x');
end;

procedure TXmlHelperTests.EscapedTextParsesBack;
var
  Original, Xml: UnicodeString;
  Doc: TXMLDocument;
  S: TStringStream;
begin
  Original := 'Tom & Jerry <say> "hi"' + #1 + ' ' + WideChar($05E9) + WideChar($05DC);
  Xml := '<r a="' + XmlEsc(Original) + '">' + XmlEsc(Original) + '</r>';
  S := TStringStream.Create(UTF8Encode(Xml));
  try
    ReadXMLFile(Doc, S);
    try
      AssertTrue('attribute', Doc.DocumentElement.GetAttribute('a') =
        'Tom & Jerry <say> "hi" ' + WideChar($05E9) + WideChar($05DC));
      AssertTrue('content', Doc.DocumentElement.TextContent =
        'Tom & Jerry <say> "hi" ' + WideChar($05E9) + WideChar($05DC));
    finally
      Doc.Free;
    end;
  finally
    S.Free;
  end;
end;

procedure TXmlHelperTests.AttributesAreRead;
var
  Doc: TXMLDocument;
  El: TDOMElement;
begin
  Doc := TXMLDocument.Create;
  try
    El := Doc.CreateElement('e');
    Doc.AppendChild(El);
    El.SetAttribute('name', 'Caf' + WideChar($E9));
    El.SetAttribute('empty', '');
    AssertEquals('utf-8', 'Caf'#$C3#$A9, AttrUtf8(El, 'name'));
    AssertEquals('missing', '', AttrUtf8(El, 'none'));
    AssertTrue('has', HasAttr(El, 'name'));
    AssertTrue('has empty', HasAttr(El, 'empty'));
    AssertFalse('has not', HasAttr(El, 'none'));
  finally
    Doc.Free;
  end;
end;

initialization
  RegisterTest(TXmlHelperTests);

end.
