unit Serialization;

{ XML serialization of the canonical model (specification section 17.1).

  document.xml  the paragraphs and their ordered inline elements
  styles.xml    document defaults, the label sheet and the paragraph styles
                (each style's codes as a one-paragraph <document>)
  metadata.xml  title, the legal filing setting and generator

  Example document.xml:

    <document format="1">
      <paragraph>
        <text>Hello </text>
        <toggle name="bold" on="true"/>
        <text>world</text>
        <toggle name="bold" on="false"/>
        <text>!</text>
      </paragraph>
    </document>

  Forward compatibility: an unrecognized element inside a paragraph is kept
  as raw XML and written back unchanged.  Unrecognized attributes on known
  elements and unrecognized top-level elements are not preserved yet. }

{$I defines.inc}

interface

uses
  SysUtils, Classes, AppInfo, DocumentTokens, Formatting, DocumentModel, WpImage, SheetForms;

const
  CurrentFormatVersion = 1;
  GeneratorName = AppName + ' ' + AppVersion;

type
  EDocumentFormatError = class(Exception);

{ document.xml }
procedure SaveDocumentXml(Doc: TDocument; AStream: TStream);
{ Replaces the content of Doc (paragraphs only; defaults and title are not
  touched).  Raises EDocumentFormatError on malformed or too-new input. }
procedure LoadDocumentXml(Doc: TDocument; AStream: TStream);

{ styles.xml }
procedure SaveStylesXml(Doc: TDocument; AStream: TStream);
procedure LoadStylesXml(Doc: TDocument; AStream: TStream);

{ metadata.xml }
procedure SaveMetadataXml(Doc: TDocument; AStream: TStream);
procedure LoadMetadataXml(Doc: TDocument; AStream: TStream);

implementation

uses
  DOM, XMLRead, XMLWrite, base64, ParagraphStyles, CoreStrings;

function BoolToXml(B: Boolean): UnicodeString;
begin
  if B then Result := 'true' else Result := 'false';
end;

procedure CheckRoot(XDoc: TXMLDocument; const AName: UnicodeString);
var
  Root: TDOMElement;
  Ver: Integer;
begin
  Root := XDoc.DocumentElement;
  if (Root = nil) or (Root.NodeName <> AName) then
    raise EDocumentFormatError.CreateFmt(rsErrExpectedASRootElement, [AName]);
  if not TryStrToInt(AnsiString(Root.GetAttribute('format')), Ver) then
    raise EDocumentFormatError.CreateFmt(rsErrSHasNoValidFormatVersion, [AName]);
  if Ver > CurrentFormatVersion then
    raise EDocumentFormatError.CreateFmt(rsErrFileVersion, [Ver, CurrentFormatVersion]);
  if Ver < 1 then
    raise EDocumentFormatError.CreateFmt(rsErrInvalidFormatVersionD, [Ver]);
end;

function NumToStr(V: Double): UnicodeString;
var
  FS: TFormatSettings;
begin
  FS := DefaultFormatSettings;
  FS.DecimalSeparator := '.';
  Result := UnicodeString(FloatToStrF(V, ffGeneral, 15, 0, FS));
end;

function ReadXmlStream(AStream: TStream): TXMLDocument;
var
  Parser: TDOMParser;
  Source: TXMLInputSource;
begin
  Result := nil;
  Parser := TDOMParser.Create;
  try
    { Text such as "  indented" or a single space is document content, so
      whitespace must be preserved exactly. }
    Parser.Options.PreserveWhitespace := True;
    Source := TXMLInputSource.Create(AStream);
    try
      try
        Parser.Parse(Source, Result);
      except
        on E: EXMLReadError do
        begin
          { A failed parse can leave a partial document behind. }
          FreeAndNil(Result);
          raise EDocumentFormatError.CreateFmt(rsErrMalformedXml, [AnsiString(UnicodeString(E.Message))]);
        end;
      end;
    finally
      Source.Free;
    end;
  finally
    Parser.Free;
  end;
end;

function StrToNum(const S: UnicodeString; out V: Double): Boolean;
var
  FS: TFormatSettings;
begin
  FS := DefaultFormatSettings;
  FS.DecimalSeparator := '.';
  Result := TryStrToFloat(AnsiString(S), V, FS);
end;

{ ---- document.xml ---- }

function XmlEscape(const S: UnicodeString; AForAttribute: Boolean): UnicodeString;
var
  SB: TUnicodeStringBuilder;
  I: Integer;
  C: WideChar;
begin
  SB := TUnicodeStringBuilder.Create;
  try
    for I := 1 to Length(S) do
    begin
      C := S[I];
      case C of
        '&': SB.Append(UnicodeString('&amp;'));
        '<': SB.Append(UnicodeString('&lt;'));
        '>': SB.Append(UnicodeString('&gt;'));
        '"':
          if AForAttribute then
            SB.Append(UnicodeString('&quot;'))
          else
            SB.Append(C);
        #9:
          if AForAttribute then
            SB.Append(UnicodeString('&#9;'))
          else
            SB.Append(C);
      else
        SB.Append(C);
      end;
    end;
    Result := SB.ToString;
  finally
    SB.Free;
  end;
end;

const
  LineAlignNames: array[TLineAlign] of UnicodeString = ('full', 'left', 'right', 'center', 'set');
  LineStyleNames: array[TLineStyle] of UnicodeString = ('single', 'double', 'dashed', 'dotted',
    'thick', 'extrathick', 'thickthin', 'thinthick');

{ The attributes of a horizontal line's options that differ from a plain
  line's, each with a leading space. }
function LineOptionsXml(const O: THorzLineOptions): UnicodeString;
begin
  Result := '';
  if O.Align <> laFull then
    Result := Result + ' align="' + LineAlignNames[O.Align] + '"';
  if O.Align = laSet then
    Result := Result + ' position="' + NumToStr(O.Position) + '"';
  if O.Length > 0 then
    Result := Result + ' length="' + NumToStr(O.Length) + '"';
  if O.Thickness > 0 then
    Result := Result + ' thickness="' + NumToStr(O.Thickness) + '"';
  if O.Style <> lnSingle then
    Result := Result + ' style="' + LineStyleNames[O.Style] + '"';
  if O.SpaceAbove >= 0 then
    Result := Result + ' above="' + NumToStr(O.SpaceAbove) + '"';
  if O.SpaceBelow >= 0 then
    Result := Result + ' below="' + NumToStr(O.SpaceBelow) + '"';
end;

{ Compact, exact serialization of a DOM subtree (no added whitespace), used
  to keep unknown elements verbatim. }
function NodeToXml(Node: TDOMNode): UnicodeString;
var
  SB: TUnicodeStringBuilder;
  I: Integer;
  Child: TDOMNode;
begin
  case Node.NodeType of
    TEXT_NODE:
      Exit(XmlEscape(Node.NodeValue, False));
    CDATA_SECTION_NODE:
      Exit('<![CDATA[' + Node.NodeValue + ']]>');
    COMMENT_NODE:
      Exit('<!--' + Node.NodeValue + '-->');
    ELEMENT_NODE: ;
  else
    Exit('');
  end;
  SB := TUnicodeStringBuilder.Create;
  try
    SB.Append(UnicodeString('<')).Append(Node.NodeName);
    for I := 0 to Node.Attributes.Length - 1 do
      SB.Append(UnicodeString(' ')).Append(Node.Attributes[I].NodeName).
        Append(UnicodeString('="')).
        Append(XmlEscape(Node.Attributes[I].NodeValue, True)).
        Append(UnicodeString('"'));
    Child := Node.FirstChild;
    if Child = nil then
      SB.Append(UnicodeString('/>'))
    else
    begin
      SB.Append(UnicodeString('>'));
      while Child <> nil do
      begin
        SB.Append(NodeToXml(Child));
        Child := Child.NextSibling;
      end;
      SB.Append(UnicodeString('</')).Append(Node.NodeName).Append(UnicodeString('>'));
    end;
    Result := SB.ToString;
  finally
    SB.Free;
  end;
end;

{ A horizontal line's options from its element; what is missing or not
  understood (from a newer version) stays as a plain line has it. }
function ReadLineOptions(XE: TDOMElement): THorzLineOptions;
var
  A: TLineAlign;
  St: TLineStyle;
  V: Double;
  T: UnicodeString;
begin
  Result := DefaultLineOptions;
  T := XE.GetAttribute('align');
  for A := Low(TLineAlign) to High(TLineAlign) do
    if T = LineAlignNames[A] then
      Result.Align := A;
  T := XE.GetAttribute('style');
  for St := Low(TLineStyle) to High(TLineStyle) do
    if T = LineStyleNames[St] then
      Result.Style := St;
  if StrToNum(XE.GetAttribute('position'), V) and (V >= 0) then
    Result.Position := V;
  if StrToNum(XE.GetAttribute('length'), V) and (V > 0) then
    Result.Length := V;
  if StrToNum(XE.GetAttribute('thickness'), V) and (V > 0) then
    Result.Thickness := V;
  if StrToNum(XE.GetAttribute('above'), V) and (V >= 0) then
    Result.SpaceAbove := V;
  if StrToNum(XE.GetAttribute('below'), V) and (V >= 0) then
    Result.SpaceBelow := V;
end;

procedure LoadDocumentXml(Doc: TDocument; AStream: TStream);
var
  XDoc: TXMLDocument;
  Node: TDOMNode;
  MediaKeys: array of UnicodeString;
  MediaImages: array of IWpImage;
  Img: IWpImage;
  RawBytes: TBytes;
  RawStr: string;

  function ReadTableDef(XE: TDOMElement): TTableDef;
  var
    Parts: TStringArray;
    I, N: Integer;
    V: Double;
  begin
    Result := NoTable;
    Parts := string(XE.GetAttribute('widths')).Split([' '], TStringSplitOptions.ExcludeEmpty);
    N := 0;
    SetLength(Result.Widths, Length(Parts));
    for I := 0 to High(Parts) do
    begin
      if not StrToNum(UnicodeString(Parts[I]), V) then
        raise EDocumentFormatError.Create(rsErrInvalidTableDefinition);
      Result.Widths[N] := V;
      Inc(N);
    end;
    if not TryCellSidesFromKey(XE.GetAttribute('lines'), Result.Lines) or
      not TableDefValid(Result) then
      raise EDocumentFormatError.Create(rsErrInvalidTableDefinition);
  end;

  { The <paragraph> children of AParent into ADoc, which is empty. }
  procedure ReadParagraphs(ADoc: TDocument; AParent: TDOMNode);
  var
    Node, Child: TDOMNode;
    XP, XE: TDOMElement;
    P: TParagraph;
    First: Boolean;
    Name, Attr: UnicodeString;
    Toggle: TToggleKind;
    Dir: TTextDirection;
    V: Double;
    Size: TFontSize;
    On_: Boolean;
    Align: TParagraphAlign;
    V1, V2, V3: Double;
    LStyle: TListStyle;
    LScheme: TNumberScheme;
    LLevel, LStart: Integer;
    PnPos: TPageNumPosition;
    PnStyle: TPageNumStyle;
    Supp: TSuppressSet;
    Stops: TTabSet;
    Setup: TPageSetup;
    Cols: TColumnDef;
    Sides: TCellSides;
    CellSpan: Integer;
    Img: IWpImage;
    Place: TImagePlacement;
    K: Integer;
    Occ: THFOccurrence;
    PStyle: IParagraphStyle;
    Content: TDocument;
  begin
    First := True;
    Node := AParent.FirstChild;
    while Node <> nil do
    begin
      if (Node.NodeType = ELEMENT_NODE) and (Node.NodeName = 'paragraph') then
      begin
        XP := TDOMElement(Node);
        if First then
        begin
          P := ADoc.Paragraphs[0];
          First := False;
        end
        else
          P := ADoc.AppendParagraph;
        Child := XP.FirstChild;
        while Child <> nil do
        begin
              if Child.NodeType = ELEMENT_NODE then
              begin
                XE := TDOMElement(Child);
                Name := XE.NodeName;
                if Name = 'text' then
                  ADoc.AppendText(P, XE.TextContent)
                else if Name = 'toggle' then
                begin
                  if not TryToggleFromName(XE.GetAttribute('name'), Toggle) then
                    raise EDocumentFormatError.CreateFmt(rsErrUnknownToggle,
                      [AnsiString(XE.GetAttribute('name'))]);
                  Attr := XE.GetAttribute('on');
                  if (Attr <> 'true') and (Attr <> 'false') then
                    raise EDocumentFormatError.Create(rsErrToggleOnMustBeTrueOr);
                  On_ := Attr = 'true';
                  ADoc.AppendElement(P, TToggleElement.Create(Toggle, On_));
                end
                else if Name = 'font' then
                  ADoc.AppendElement(P, TFontFamilyElement.Create(XE.GetAttribute('family')))
                else if Name = 'size' then
                begin
                  Attr := XE.GetAttribute('mode');
                  if not StrToNum(XE.GetAttribute('value'), V) or (V <= 0) then
                    raise EDocumentFormatError.Create(rsErrInvalidFontSizeValue);
                  if Attr = 'absolute' then
                    Size := AbsoluteSize(V)
                  else if Attr = 'relative' then
                    Size := RelativeSize(V)
                  else
                    raise EDocumentFormatError.Create(rsErrFontSizeModeMustBeAbsolute);
                  ADoc.AppendElement(P, TFontSizeElement.Create(Size));
                end
                else if Name = 'language' then
                  ADoc.AppendElement(P, TLanguageElement.Create(XE.GetAttribute('tag')))
                else if Name = 'align' then
                begin
                  if not TryAlignmentFromName(XE.GetAttribute('value'), Align) then
                    raise EDocumentFormatError.Create(rsErrUnknownParagraphAlignment);
                  ADoc.AppendElement(P, TAlignmentElement.Create(Align));
                end
                else if Name = 'indent' then
                begin
                  if not (StrToNum(XE.GetAttribute('left'), V1) and StrToNum(XE.GetAttribute('right'), V2) and
                    StrToNum(XE.GetAttribute('first'), V3)) or (V1 < 0) or (V2 < 0) then
                    raise EDocumentFormatError.Create(rsErrInvalidIndent);
                  ADoc.AppendElement(P, TIndentElement.Create(V1, V2, V3));
                end
                else if Name = 'spacing' then
                begin
                  if not (StrToNum(XE.GetAttribute('before'), V1) and StrToNum(XE.GetAttribute('after'), V2) and
                    StrToNum(XE.GetAttribute('line'), V3)) or (V1 < 0) or (V2 < 0) or (V3 <= 0) then
                    raise EDocumentFormatError.Create(rsErrInvalidParagraphSpacing);
                  ADoc.AppendElement(P, TSpacingElement.Create(V1, V2, V3));
                end
                else if Name = 'lineheight' then
                begin
                  if not StrToNum(XE.GetAttribute('value'), V1) or (V1 < 0) then
                    raise EDocumentFormatError.Create(rsErrInvalidLineHeight);
                  ADoc.AppendElement(P, TLineHeightElement.Create(V1));
                end
                else if Name = 'tabs' then
                begin
                  if not TryParseTabSet(XE.GetAttribute('stops'), False, Stops) then
                    raise EDocumentFormatError.Create(rsErrInvalidTabStops);
                  ADoc.AppendElement(P, TTabSetElement.Create(Stops));
                end
                else if Name = 'style' then
                begin
                  { Styles come from styles.xml, read first; a style that is
                    missing there is kept as an empty one of that name. }
                  Attr := XE.GetAttribute('ref');
                  if Attr = '' then
                    raise EDocumentFormatError.Create(rsErrStyleCodeWithoutAStyle);
                  PStyle := Doc.FindStyle(Attr);
                  if PStyle = nil then
                  begin
                    PStyle := TParagraphStyle.Create(Attr, Attr);
                    Doc.AddStyle(PStyle);
                  end;
                  ADoc.AppendElement(P, TStyleElement.Create(PStyle));
                end
                else if Name = 'list' then
                begin
                  if not TryListStyleFromName(XE.GetAttribute('style'), LStyle) or
                    not TryStrToInt(string(XE.GetAttribute('level')), LLevel) or
                    (LLevel < 1) or (LLevel > MaxListLevel) then
                    raise EDocumentFormatError.Create(rsErrInvalidListCode);
                  LStart := 0;
                  if XE.HasAttribute('start') and
                    (not TryStrToInt(string(XE.GetAttribute('start')), LStart) or (LStart < 0)) then
                    raise EDocumentFormatError.Create(rsErrInvalidListStart);
                  LScheme := nsParagraph;
                  if XE.HasAttribute('scheme') and
                    not TryNumberSchemeFromName(XE.GetAttribute('scheme'), LScheme) then
                    raise EDocumentFormatError.Create(rsErrInvalidListScheme);
                  ADoc.AppendElement(P, TListElement.Create(LStyle, LLevel, LStart, LScheme));
                end
                else if Name = 'page' then
                begin
                  Setup.Width := 0;
                  if not (StrToNum(XE.GetAttribute('width'), Setup.Width) and
                    StrToNum(XE.GetAttribute('height'), Setup.Height) and
                    StrToNum(XE.GetAttribute('left'), Setup.MarginLeft) and
                    StrToNum(XE.GetAttribute('right'), Setup.MarginRight) and
                    StrToNum(XE.GetAttribute('top'), Setup.MarginTop) and
                    StrToNum(XE.GetAttribute('bottom'), Setup.MarginBottom)) or
                    not PageSetupValid(Setup) then
                    raise EDocumentFormatError.Create(rsErrInvalidPageSetup);
                  ADoc.AppendElement(P, TPageSetupElement.Create(Setup));
                end
                else if Name = 'pagebreak' then
                  ADoc.AppendElement(P, TPageBreakElement.Create)
                else if Name = 'columns' then
                begin
                  Cols := NoColumns;
                  if not TryStrToInt(string(XE.GetAttribute('count')), Cols.Count) or
                    not StrToNum(XE.GetAttribute('gap'), Cols.Gap) then
                    raise EDocumentFormatError.Create(rsErrInvalidColumnsCode);
                  Cols.Balanced := XE.GetAttribute('balanced') = 'true';
                  if not ColumnDefValid(Cols) then
                    raise EDocumentFormatError.Create(rsErrInvalidColumnsCode);
                  ADoc.AppendElement(P, TColumnsElement.Create(MakeColumnDef(Cols.Count,
                    Cols.Gap, Cols.Balanced)));
                end
                else if Name = 'columnbreak' then
                  ADoc.AppendElement(P, TColumnBreakElement.Create)
                else if Name = 'horizontalline' then
                  ADoc.AppendElement(P, THorzLineElement.Create(ReadLineOptions(XE)))
                else if Name = 'endnoteplacement' then
                  ADoc.AppendElement(P, TEndnotePlaceElement.Create(XE.GetAttribute('restart') = 'true'))
                else if Name = 'tabledef' then
                  ADoc.AppendElement(P, TTableDefElement.Create(ReadTableDef(XE)))
                else if Name = 'row' then
                  ADoc.AppendElement(P, TTableRowElement.Create)
                else if Name = 'cell' then
                begin
                  CellSpan := 1;
                  if XE.HasAttribute('span') and (not TryStrToInt(string(XE.GetAttribute('span')),
                    CellSpan) or (CellSpan < 1) or (CellSpan > MaxTableColumns)) then
                    raise EDocumentFormatError.Create(rsErrInvalidCellCode);
                  if XE.HasAttribute('lines') then
                  begin
                    if not TryCellSidesFromKey(XE.GetAttribute('lines'), Sides) then
                      raise EDocumentFormatError.Create(rsErrInvalidCellCode);
                    ADoc.AppendElement(P, TTableCellElement.Create(True, Sides, CellSpan));
                  end
                  else
                    ADoc.AppendElement(P, TTableCellElement.Create(False, [], CellSpan));
                end
                else if Name = 'tableoff' then
                  ADoc.AppendElement(P, TTableOffElement.Create)
                else if Name = 'image' then
                begin
                  Img := nil;
                  for K := 0 to High(MediaKeys) do
                    if MediaKeys[K] = XE.GetAttribute('media') then
                      Img := MediaImages[K];
                  V := 0;
                  if (Img = nil) or (XE.HasAttribute('width') and
                    not StrToNum(XE.GetAttribute('width'), V)) or (V < 0) then
                    raise EDocumentFormatError.Create(rsErrInvalidPictureReference);
                  Place := InlinePlacement;
                  if XE.GetAttribute('anchor') = 'page' then
                  begin
                    Place.Anchor := iaPage;
                    if XE.HasAttribute('hpos') and
                      not TryImageHPosFromName(string(UTF8Encode(XE.GetAttribute('hpos'))), Place.HPos) then
                      raise EDocumentFormatError.Create(rsErrInvalidPicturePosition);
                    if XE.HasAttribute('vpos') and
                      not TryImageVPosFromName(string(UTF8Encode(XE.GetAttribute('vpos'))), Place.VPos) then
                      raise EDocumentFormatError.Create(rsErrInvalidPicturePosition);
                  end
                  else if XE.GetAttribute('anchor') = 'float' then
                  begin
                    if not TryImageHPosFromName(string(UTF8Encode(XE.GetAttribute('hpos'))), Place.HPos) or
                      (Place.HPos = ihCenter) then
                      raise EDocumentFormatError.Create(rsErrInvalidPicturePosition);
                    Place := FloatPlacement(Place.HPos);
                  end;
                  ADoc.AppendElement(P, TImageElement.CreatePlaced(Img, V, XE.GetAttribute('name'), Place));
                end
                else if Name = 'direction' then
                begin
                  if not TryDirectionFromName(XE.GetAttribute('value'), Dir) then
                    raise EDocumentFormatError.Create(rsErrDirectionMustBeLtrOrRtl);
                  ADoc.AppendElement(P, TDirectionElement.Create(Dir));
                end
                else if (Name = 'header') or (Name = 'footer') then
                begin
                  Attr := XE.GetAttribute('which');
                  if Attr = 'A' then K := 0
                  else if Attr = 'B' then K := 1
                  else
                    raise EDocumentFormatError.Create(rsErrAHeaderOrFooterMustBe);
                  if Name = 'footer' then
                    Inc(K, 2);
                  Attr := XE.GetAttribute('occurs');
                  if Attr = 'every' then Occ := hoEveryPage
                  else if Attr = 'odd' then Occ := hoOddPages
                  else if Attr = 'even' then Occ := hoEvenPages
                  else if Attr = 'discontinue' then Occ := hoDiscontinue
                  else
                    raise EDocumentFormatError.Create(rsErrUnknownHeaderOrFooterOccurrence);
                  Content := NewContentDocument(ADoc.Defaults);
                  Content.ShareStyles(Doc);
                  try
                    ReadParagraphs(Content, XE);
                  except
                    Content.Free;
                    raise;
                  end;
                  ADoc.AppendElement(P, THeaderFooterElement.Create(THeaderFooterKind(K), Occ, Content));
                end
                else if (Name = 'footnote') or (Name = 'endnote') then
                begin
                  Content := NewContentDocument(ADoc.Defaults);
                  Content.ShareStyles(Doc);
                  try
                    ReadParagraphs(Content, XE);
                  except
                    Content.Free;
                    raise;
                  end;
                  ADoc.AppendElement(P, TFootnoteElement.Create(Content, Name = 'endnote'));
                end
                else if Name = 'pagenumber' then
                  ADoc.AppendElement(P, TPageNumberElement.Create)
                else if Name = 'pleading' then
                begin
                  if not TryStrToInt(string(XE.GetAttribute('lines')), LStart) or
                    (LStart < 0) or (LStart > PleadingMaxLines) or
                    not StrToNum(XE.GetAttribute('spacing'), V1) or (V1 <= 0) or (V1 > 1000) then
                    raise EDocumentFormatError.Create(rsErrInvalidPleading);
                  ADoc.AppendElement(P, TPleadingElement.Create(LStart, V1));
                end
                else if Name = 'pagenumbering' then
                begin
                  if XE.HasAttribute('restart') then
                  begin
                    if not TryStrToInt(string(XE.GetAttribute('restart')), LStart) or
                      (LStart < 1) then
                      raise EDocumentFormatError.Create(rsErrInvalidNewPageNumber);
                    ADoc.AppendElement(P, TPageNumberingElement.CreateRestart(LStart));
                  end
                  else if XE.GetAttribute('suppress') = 'true' then
                    ADoc.AppendElement(P, TPageNumberingElement.CreateSuppress)
                  else if XE.HasAttribute('suppress') then
                  begin
                    if not TrySuppressFromNames(XE.GetAttribute('suppress'), Supp) then
                      raise EDocumentFormatError.Create(rsErrInvalidPageNumbering);
                    ADoc.AppendElement(P, TPageNumberingElement.CreateSuppress(Supp));
                  end
                  else
                  begin
                    if not TryPageNumPositionFromName(XE.GetAttribute('position'), PnPos) or
                      not TryPageNumStyleFromName(XE.GetAttribute('style'), PnStyle) then
                      raise EDocumentFormatError.Create(rsErrInvalidPageNumbering);
                    ADoc.AppendElement(P, TPageNumberingElement.CreateFormat(PnPos, PnStyle));
                  end;
                end
                else
                  ADoc.AppendElement(P, TUnknownElement.Create(Name, NodeToXml(XE)));
              end;
              Child := Child.NextSibling;
        end;
      end;
      Node := Node.NextSibling;
    end;
  end;

begin
  XDoc := ReadXmlStream(AStream);
  try
    CheckRoot(XDoc, 'document');
    Doc.ClearContent;
    MediaKeys := nil;
    MediaImages := nil;
    Node := XDoc.DocumentElement.FirstChild;
    while Node <> nil do
    begin
      if (Node.NodeType = ELEMENT_NODE) and (Node.NodeName = 'media') then
      begin
        try
          RawStr := DecodeStringBase64(string(Trim(Node.TextContent)));
          RawBytes := nil;
          SetLength(RawBytes, Length(RawStr));
          if Length(RawStr) > 0 then
            Move(RawStr[1], RawBytes[0], Length(RawStr));
          Img := CreateImage(RawBytes);
        except
          on E: Exception do
            raise EDocumentFormatError.Create(rsErrAPictureInTheDocumentCannot);
        end;
        SetLength(MediaKeys, Length(MediaKeys) + 1);
        MediaKeys[High(MediaKeys)] := TDOMElement(Node).GetAttribute('id');
        SetLength(MediaImages, Length(MediaKeys));
        MediaImages[High(MediaKeys)] := Img;
      end;
      Node := Node.NextSibling;
    end;
    ReadParagraphs(Doc, XDoc.DocumentElement);
  finally
    XDoc.Free;
  end;
end;

function SizeModeName(const S: TFontSize): UnicodeString;
begin
  if S.Mode = fsmAbsolute then Result := 'absolute' else Result := 'relative';
end;

procedure SaveDocumentXml(Doc: TDocument; AStream: TStream);
var
  SB: TUnicodeStringBuilder;
  Bytes: UTF8String;
  MediaIDs: array of IWpImage;

  function MediaIndex(const AImage: IWpImage): Integer;
  var
    K: Integer;
  begin
    Result := -1;
    for K := 0 to High(MediaIDs) do
      if SameImage(MediaIDs[K], AImage) then
        Exit(K);
  end;

  { Pictures are stored once, up front, and referred to by number; those in
    headers, footers and notes too. }
  procedure CollectMedia(ADoc: TDocument);
  var
    PI, EI: Integer;
    E: TInlineElement;
    Raw: string;
  begin
    for PI := 0 to ADoc.ParagraphCount - 1 do
      for EI := 0 to ADoc.Paragraphs[PI].Count - 1 do
      begin
        E := ADoc.Paragraphs[PI][EI];
        if E.Kind = ikHeaderFooter then
          CollectMedia(THeaderFooterElement(E).Content)
        else if E.Kind = ikFootnote then
          CollectMedia(TFootnoteElement(E).Content)
        else if (E.Kind = ikImage) and (MediaIndex(TImageElement(E).Image) < 0) then
        begin
          SetLength(MediaIDs, Length(MediaIDs) + 1);
          MediaIDs[High(MediaIDs)] := TImageElement(E).Image;
          Raw := '';
          SetLength(Raw, Length(TImageElement(E).Image.Data));
          if Length(Raw) > 0 then
            Move(TImageElement(E).Image.Data[0], Raw[1], Length(Raw));
          SB.Append(UnicodeString('  <media id="' + IntToStr(High(MediaIDs) + 1) + '" format="'));
          if TImageElement(E).Image.Format = ifPng then
            SB.Append(UnicodeString('png'))
          else
            SB.Append(UnicodeString('jpeg'));
          SB.Append(UnicodeString('">')).Append(UnicodeString(EncodeStringBase64(Raw))).
            Append(UnicodeString('</media>' + #10));
        end;
      end;
  end;

  procedure WriteParagraphs(ADoc: TDocument; const AIndent: UnicodeString); forward;

  { <header which="A" occurs="every"> paragraphs </header>, or <footer ...>. }
  procedure WriteHeaderFooter(H: THeaderFooterElement; const AIndent: UnicodeString);
  const
    Letter: array[THeaderFooterKind] of UnicodeString = ('A', 'B', 'A', 'B');
    Occ: array[THFOccurrence] of UnicodeString = ('every', 'odd', 'even', 'discontinue');
  var
    Tag: UnicodeString;
  begin
    if H.IsHeader then Tag := 'header' else Tag := 'footer';
    SB.Append(UnicodeString('<') + Tag + UnicodeString(' which="') + Letter[H.Which] +
      UnicodeString('" occurs="') + Occ[H.Occurrence] + UnicodeString('">' + #10));
    WriteParagraphs(H.Content, AIndent + '    ');
    SB.Append(AIndent + UnicodeString('  </') + Tag + UnicodeString('>'));
  end;

  procedure WriteParagraphs(ADoc: TDocument; const AIndent: UnicodeString);
  var
    P: TParagraph;
    E: TInlineElement;
    PI, EI, K: Integer;
    Tag: UnicodeString;
  begin
    for PI := 0 to ADoc.ParagraphCount - 1 do
    begin
      P := ADoc.Paragraphs[PI];
      SB.Append(AIndent + UnicodeString('  <paragraph>' + #10));
      for EI := 0 to P.Count - 1 do
      begin
        E := P[EI];
        SB.Append(AIndent + UnicodeString('    '));
        case E.Kind of
          ikText:
            SB.Append(UnicodeString('<text>')).
              Append(XmlEscape(TTextElement(E).Text, False)).
              Append(UnicodeString('</text>'));
          ikToggle:
            SB.Append(UnicodeString('<toggle name="')).
              Append(ToggleName(TToggleElement(E).Toggle)).
              Append(UnicodeString('" on="')).
              Append(BoolToXml(TToggleElement(E).IsOn)).
              Append(UnicodeString('"/>'));
          ikFontFamily:
            SB.Append(UnicodeString('<font family="')).
              Append(XmlEscape(TFontFamilyElement(E).Family, True)).
              Append(UnicodeString('"/>'));
          ikFontSize:
            SB.Append(UnicodeString('<size mode="')).
              Append(SizeModeName(TFontSizeElement(E).Size)).
              Append(UnicodeString('" value="')).
              Append(NumToStr(TFontSizeElement(E).Size.Value)).
              Append(UnicodeString('"/>'));
          ikLanguage:
            SB.Append(UnicodeString('<language tag="')).
              Append(XmlEscape(TLanguageElement(E).Tag, True)).
              Append(UnicodeString('"/>'));
          ikDirection:
            SB.Append(UnicodeString('<direction value="')).
              Append(DirectionName(TDirectionElement(E).Direction)).
              Append(UnicodeString('"/>'));
          ikAlignment:
            SB.Append(UnicodeString('<align value="')).
              Append(AlignmentName(TAlignmentElement(E).Align)).Append(UnicodeString('"/>'));
          ikIndent:
            SB.Append(UnicodeString('<indent left="')).Append(NumToStr(TIndentElement(E).Left)).
              Append(UnicodeString('" right="')).Append(NumToStr(TIndentElement(E).Right)).
              Append(UnicodeString('" first="')).Append(NumToStr(TIndentElement(E).First)).
              Append(UnicodeString('"/>'));
          ikSpacing:
            SB.Append(UnicodeString('<spacing before="')).Append(NumToStr(TSpacingElement(E).Before)).
              Append(UnicodeString('" after="')).Append(NumToStr(TSpacingElement(E).After)).
              Append(UnicodeString('" line="')).Append(NumToStr(TSpacingElement(E).Line)).
              Append(UnicodeString('"/>'));
          ikLineHeight:
            SB.Append(UnicodeString('<lineheight value="')).
              Append(NumToStr(TLineHeightElement(E).Height)).Append(UnicodeString('"/>'));
          ikTabSet:
            SB.Append(UnicodeString('<tabs stops="')).
              Append(TabSetToText(TTabSetElement(E).Tabs, False)).Append(UnicodeString('"/>'));
          ikPageSetup:
            SB.Append(UnicodeString('<page width="')).
              Append(NumToStr(TPageSetupElement(E).Setup.Width)).
              Append(UnicodeString('" height="')).Append(NumToStr(TPageSetupElement(E).Setup.Height)).
              Append(UnicodeString('" left="')).Append(NumToStr(TPageSetupElement(E).Setup.MarginLeft)).
              Append(UnicodeString('" right="')).Append(NumToStr(TPageSetupElement(E).Setup.MarginRight)).
              Append(UnicodeString('" top="')).Append(NumToStr(TPageSetupElement(E).Setup.MarginTop)).
              Append(UnicodeString('" bottom="')).Append(NumToStr(TPageSetupElement(E).Setup.MarginBottom)).
              Append(UnicodeString('"/>'));
          ikPageBreak:
            SB.Append(UnicodeString('<pagebreak/>'));
          ikColumns:
            begin
              SB.Append(UnicodeString('<columns count="' +
                IntToStr(TColumnsElement(E).Def.Count) + '" gap="')).
                Append(NumToStr(TColumnsElement(E).Def.Gap)).Append(UnicodeString('"'));
              if TColumnsElement(E).Def.Balanced then
                SB.Append(UnicodeString(' balanced="true"'));
              SB.Append(UnicodeString('/>'));
            end;
          ikColumnBreak:
            SB.Append(UnicodeString('<columnbreak/>'));
          ikHorzLine:
            SB.Append(UnicodeString('<horizontalline')).
              Append(LineOptionsXml(THorzLineElement(E).Options)).
              Append(UnicodeString('/>'));
          ikEndnotePlace:
            if TEndnotePlaceElement(E).Restart then
              SB.Append(UnicodeString('<endnoteplacement restart="true"/>'))
            else
              SB.Append(UnicodeString('<endnoteplacement/>'));
          ikTableDef:
            begin
              SB.Append(UnicodeString('<tabledef widths="'));
              for K := 0 to High(TTableDefElement(E).Def.Widths) do
              begin
                if K > 0 then
                  SB.Append(UnicodeString(' '));
                SB.Append(NumToStr(TTableDefElement(E).Def.Widths[K]));
              end;
              SB.Append(UnicodeString('" lines="')).
                Append(CellSidesKey(TTableDefElement(E).Def.Lines)).Append(UnicodeString('"/>'));
            end;
          ikTableRow:
            SB.Append(UnicodeString('<row/>'));
          ikTableCell:
            begin
              SB.Append(UnicodeString('<cell'));
              if TTableCellElement(E).Span > 1 then
                SB.Append(UnicodeString(' span="' + IntToStr(TTableCellElement(E).Span) + '"'));
              if TTableCellElement(E).OwnLines then
                SB.Append(UnicodeString(' lines="')).
                  Append(CellSidesKey(TTableCellElement(E).Lines)).Append(UnicodeString('"'));
              SB.Append(UnicodeString('/>'));
            end;
          ikTableOff:
            SB.Append(UnicodeString('<tableoff/>'));
          ikImage:
            begin
            SB.Append(UnicodeString('<image media="' +
              IntToStr(MediaIndex(TImageElement(E).Image) + 1) + '" width="')).
              Append(NumToStr(TImageElement(E).Width)).
              Append(UnicodeString('" name="')).
              Append(XmlEscape(TImageElement(E).Name, True)).Append(UnicodeString('"'));
            if TImageElement(E).Placement.Anchor = iaPage then
              SB.Append(UnicodeString(' anchor="page" hpos="' +
                UnicodeString(ImageHPosName(TImageElement(E).Placement.HPos)) + '" vpos="' +
                UnicodeString(ImageVPosName(TImageElement(E).Placement.VPos)) + '"'))
            else if TImageElement(E).Placement.Anchor = iaFloat then
              SB.Append(UnicodeString(' anchor="float" hpos="' +
                UnicodeString(ImageHPosName(TImageElement(E).Placement.HPos)) + '"'));
            SB.Append(UnicodeString('/>'));
            end;
          ikHeaderFooter:
            WriteHeaderFooter(THeaderFooterElement(E), AIndent);
          ikFootnote:
            begin
              if TFootnoteElement(E).Endnote then
                Tag := 'endnote'
              else
                Tag := 'footnote';
              SB.Append(UnicodeString('<' + Tag + '>' + #10));
              WriteParagraphs(TFootnoteElement(E).Content, AIndent + '    ');
              SB.Append(AIndent + UnicodeString('  </' + Tag + '>'));
            end;
          ikPageNumber:
            SB.Append(UnicodeString('<pagenumber/>'));
          ikPleading:
            SB.Append(UnicodeString('<pleading lines="' + IntToStr(TPleadingElement(E).Lines) +
              '" spacing="')).Append(NumToStr(TPleadingElement(E).Spacing)).
              Append(UnicodeString('"/>'));
          ikPageNumbering:
            with TPageNumberingElement(E) do
              case Action of
                pnaRestart: SB.Append(UnicodeString('<pagenumbering restart="' +
                  IntToStr(Number) + '"/>'));
                { "true" is the page number alone, as files before
                  headers and footers could be suppressed have it. }
                pnaSuppress:
                  if Suppress = [spPageNumber] then
                    SB.Append(UnicodeString('<pagenumbering suppress="true"/>'))
                  else
                    SB.Append(UnicodeString('<pagenumbering suppress="')).
                      Append(SuppressNames(Suppress)).Append(UnicodeString('"/>'));
              else
                SB.Append(UnicodeString('<pagenumbering position="')).
                  Append(PageNumPositionName(Position)).
                  Append(UnicodeString('" style="')).Append(PageNumStyleName(Style)).
                  Append(UnicodeString('"/>'));
              end;
          ikList:
            begin
              SB.Append(UnicodeString('<list style="')).
                Append(ListStyleName(TListElement(E).Style)).
                Append(UnicodeString('" level="')).
                Append(UnicodeString(IntToStr(TListElement(E).Level))).Append(UnicodeString('"'));
              if TListElement(E).Scheme <> nsParagraph then
                SB.Append(UnicodeString(' scheme="')).
                  Append(NumberSchemeName(TListElement(E).Scheme)).Append(UnicodeString('"'));
              if TListElement(E).Start > 0 then
                SB.Append(UnicodeString(' start="')).
                  Append(UnicodeString(IntToStr(TListElement(E).Start))).Append(UnicodeString('"'));
              SB.Append(UnicodeString('/>'));
            end;
          ikStyle:
            if TStyleElement(E).Style <> nil then
              SB.Append(UnicodeString('<style ref="')).
                Append(XmlEscape(TStyleElement(E).Style.Id, True)).
                Append(UnicodeString('"/>'));
          ikUnknown:
            SB.Append(TUnknownElement(E).RawXml);
        end;
        SB.Append(WideChar(#10));
      end;
      SB.Append(AIndent + UnicodeString('  </paragraph>' + #10));
    end;
  end;

begin
  { Written directly rather than through a DOM writer so that nothing but
    the structure gets whitespace added: text content is exact, and unknown
    elements are embedded byte for byte. }
  SB := TUnicodeStringBuilder.Create;
  try
    SB.Append(UnicodeString('<?xml version="1.0" encoding="UTF-8"?>' + #10));
    SB.Append(UnicodeString('<document format="' + IntToStr(CurrentFormatVersion) + '">' + #10));
    MediaIDs := nil;
    CollectMedia(Doc);
    WriteParagraphs(Doc, '');
    SB.Append(UnicodeString('</document>' + #10));
    Bytes := UTF8Encode(SB.ToString);
  finally
    SB.Free;
  end;
  if Length(Bytes) > 0 then
    AStream.WriteBuffer(Bytes[1], Length(Bytes));
end;

{ ---- styles.xml ---- }


{ The footnote separator from its element; what is missing or not
  understood (from a newer version) keeps the default. }
function ReadNoteSeparator(XE: TDOMElement): TNoteSeparator;
var
  A: TLineAlign;
  St: TLineStyle;
  V: Double;
  T: UnicodeString;
begin
  Result := DefaultNoteSeparator;
  T := XE.GetAttribute('align');
  for A := Low(TLineAlign) to High(TLineAlign) do
    if (T = LineAlignNames[A]) and (A <> laSet) then
      Result.Align := A;
  T := XE.GetAttribute('style');
  for St := Low(TLineStyle) to High(TLineStyle) do
    if T = LineStyleNames[St] then
      Result.Style := St;
  if StrToNum(XE.GetAttribute('length'), V) and (V > 0) then
    Result.Length := V;
  if StrToNum(XE.GetAttribute('above'), V) and (V >= 0) then
    Result.SpaceAbove := V;
  if StrToNum(XE.GetAttribute('below'), V) and (V >= 0) then
    Result.SpaceBelow := V;
  if StrToNum(XE.GetAttribute('spacing'), V) and (V >= 0) then
    Result.NoteSpacing := V;
end;

procedure LoadMetadataXml(Doc: TDocument; AStream: TStream);
var
  XDoc: TXMLDocument;
  Node: TDOMNode;
  Style: TPageNumStyle;
begin
  XDoc := ReadXmlStream(AStream);
  try
    CheckRoot(XDoc, 'metadata');
    Doc.Title := '';
    Doc.LegalFiling := False;
    Doc.FootnoteStyle := psArabic;
    Doc.EndnoteStyle := psLowerRoman;
    Doc.NoteSeparator := DefaultNoteSeparator;
    Node := XDoc.DocumentElement.FirstChild;
    while Node <> nil do
    begin
      if (Node.NodeType = ELEMENT_NODE) and (Node.NodeName = 'title') then
        Doc.Title := Node.TextContent
      else if (Node.NodeType = ELEMENT_NODE) and (Node.NodeName = 'legal-filing') then
        Doc.LegalFiling := Trim(Node.TextContent) = 'true'
      else if (Node.NodeType = ELEMENT_NODE) and (Node.NodeName = 'footnote-numbers') then
      begin
        if TryPageNumStyleFromName(Trim(Node.TextContent), Style) then
          Doc.FootnoteStyle := Style;
      end
      else if (Node.NodeType = ELEMENT_NODE) and (Node.NodeName = 'endnote-numbers') then
      begin
        if TryPageNumStyleFromName(Trim(Node.TextContent), Style) then
          Doc.EndnoteStyle := Style;
      end
      else if (Node.NodeType = ELEMENT_NODE) and (Node.NodeName = 'footnote-separator') then
        Doc.NoteSeparator := ReadNoteSeparator(TDOMElement(Node));
      Node := Node.NextSibling;
    end;
  finally
    XDoc.Free;
  end;
end;

procedure ReadNum(E: TDOMElement; const AName: UnicodeString; var AValue: Double);
var
  V: Double;
begin
  if not E.HasAttribute(AName) then
    Exit;
  if not StrToNum(E.GetAttribute(AName), V) then
    raise EDocumentFormatError.CreateFmt(rsErrStyleNumber, [AnsiString(AName)]);
  AValue := V;
end;

{ The codes of a <paragraph-style>'s <document>. }
procedure ReadStyleCodes(ANode: TDOMNode; const AStyle: IParagraphStyle);
var
  Temp: TDocument;
  M: TMemoryStream;
  Child: TDOMNode;
  Codes: array of TInlineElement;
  I: Integer;
begin
  Child := ANode.FirstChild;
  while (Child <> nil) and not ((Child.NodeType = ELEMENT_NODE) and
    (Child.NodeName = 'document')) do
    Child := Child.NextSibling;
  if Child = nil then
    Exit;
  Temp := TDocument.Create;
  M := TMemoryStream.Create;
  try
    WriteXML(Child, M);
    M.Position := 0;
    LoadDocumentXml(Temp, M);
    Codes := nil;
    SetLength(Codes, Temp.Paragraphs[0].Count);
    for I := 0 to Temp.Paragraphs[0].Count - 1 do
      Codes[I] := Temp.Paragraphs[0][I];
    AStyle.SetCodes(Codes);
  finally
    M.Free;
    Temp.Free;
  end;
end;

procedure LoadStylesXml(Doc: TDocument; AStream: TStream);
var
  XDoc: TXMLDocument;
  Node: TDOMNode;
  D: TDocumentDefaults;
  V: Double;
  Dir: TTextDirection;
  Found: Boolean;
  Form: TSheetForm;
  Cell: TDOMNode;
  Styles, Builtins: TParagraphStyleArray;
  St: IParagraphStyle;
  Id, StName: UnicodeString;
  I: Integer;
begin
  XDoc := ReadXmlStream(AStream);
  try
    CheckRoot(XDoc, 'styles');
    D := StandardDefaults;
    Found := False;
    Node := XDoc.DocumentElement.FirstChild;
    while Node <> nil do
    begin
      if (Node.NodeType = ELEMENT_NODE) and (Node.NodeName = 'defaults') then
      begin
        with TDOMElement(Node) do
        begin
          D.FontFamily := GetAttribute('fontFamily');
          if not StrToNum(GetAttribute('baseFontSize'), V) or (V <= 0) then
            raise EDocumentFormatError.Create(rsErrInvalidBaseFontSize);
          D.BaseFontSize := V;
          D.Language := GetAttribute('language');
          if not TryDirectionFromName(GetAttribute('direction'), Dir) then
            raise EDocumentFormatError.Create(rsErrInvalidDefaultDirection);
          D.Direction := Dir;
          { Paragraph and page defaults are optional (older files lack them). }
          if HasAttribute('alignment') and not TryAlignmentFromName(GetAttribute('alignment'), D.Alignment) then
            raise EDocumentFormatError.Create(rsErrInvalidDefaultAlignment);
          ReadNum(TDOMElement(Node), 'leftIndent', D.LeftIndent);
          ReadNum(TDOMElement(Node), 'rightIndent', D.RightIndent);
          ReadNum(TDOMElement(Node), 'firstLineIndent', D.FirstLineIndent);
          ReadNum(TDOMElement(Node), 'spaceBefore', D.SpaceBefore);
          ReadNum(TDOMElement(Node), 'spaceAfter', D.SpaceAfter);
          ReadNum(TDOMElement(Node), 'lineSpacing', D.LineSpacing);
          ReadNum(TDOMElement(Node), 'defaultTabInterval', D.DefaultTabInterval);
          if HasAttribute('tabStops') and not TryParseTabSet(GetAttribute('tabStops'), False, D.TabStops) then
            raise EDocumentFormatError.Create(rsErrInvalidDefaultTabStops);
          ReadNum(TDOMElement(Node), 'pageWidth', D.PageSetup.Width);
          ReadNum(TDOMElement(Node), 'pageHeight', D.PageSetup.Height);
          ReadNum(TDOMElement(Node), 'marginLeft', D.PageSetup.MarginLeft);
          ReadNum(TDOMElement(Node), 'marginRight', D.PageSetup.MarginRight);
          ReadNum(TDOMElement(Node), 'marginTop', D.PageSetup.MarginTop);
          ReadNum(TDOMElement(Node), 'marginBottom', D.PageSetup.MarginBottom);
          if (D.LineSpacing <= 0) or (D.DefaultTabInterval <= 0) or
            (D.LeftIndent < 0) or (D.RightIndent < 0) or (D.SpaceBefore < 0) or
            (D.SpaceAfter < 0) or not PageSetupValid(D.PageSetup) then
            raise EDocumentFormatError.Create(rsErrInvalidParagraphOrPageDefaults);
        end;
        Found := True;
      end;
      Node := Node.NextSibling;
    end;
    if not Found then
      raise EDocumentFormatError.Create(rsErrStylesXmlHasNoDefaultsElement);
    Doc.Defaults := D;
    Form := NoSheet;
    Node := XDoc.DocumentElement.FirstChild;
    while Node <> nil do
    begin
      if (Node.NodeType = ELEMENT_NODE) and (Node.NodeName = 'sheet') then
      begin
        Form.Active := True;
        Form.Name := TDOMElement(Node).GetAttribute('name');
        Form.Title := TDOMElement(Node).GetAttribute('title');
        ReadNum(TDOMElement(Node), 'sheetWidth', Form.SheetWidth);
        ReadNum(TDOMElement(Node), 'sheetHeight', Form.SheetHeight);
        ReadNum(TDOMElement(Node), 'cellWidth', Form.CellWidth);
        ReadNum(TDOMElement(Node), 'cellHeight', Form.CellHeight);
        ReadNum(TDOMElement(Node), 'innerMargin', Form.InnerMargin);
        Cell := Node.FirstChild;
        while Cell <> nil do
        begin
          if (Cell.NodeType = ELEMENT_NODE) and (Cell.NodeName = 'cell') then
          begin
            SetLength(Form.Cells, Length(Form.Cells) + 1);
            Form.Cells[High(Form.Cells)].X := 0;
            Form.Cells[High(Form.Cells)].Y := 0;
            ReadNum(TDOMElement(Cell), 'x', Form.Cells[High(Form.Cells)].X);
            ReadNum(TDOMElement(Cell), 'y', Form.Cells[High(Form.Cells)].Y);
            Form.Cells[High(Form.Cells)].Name := TDOMElement(Cell).GetAttribute('name');
          end;
          Cell := Cell.NextSibling;
        end;
        if not SheetFormValid(Form) then
          raise EDocumentFormatError.Create(rsErrInvalidLabelOrEnvelopeDefinition);
      end;
      Node := Node.NextSibling;
    end;
    Doc.Sheet := Form;
    { Paragraph styles; older files have none.  The built-in ones are always
      there (they cannot be deleted). }
    Styles := nil;
    Node := XDoc.DocumentElement.FirstChild;
    while Node <> nil do
    begin
      if (Node.NodeType = ELEMENT_NODE) and (Node.NodeName = 'paragraph-style') then
      begin
        Id := TDOMElement(Node).GetAttribute('id');
        if Id = '' then
          raise EDocumentFormatError.Create(rsErrParagraphStyleWithoutAnId);
        StName := TDOMElement(Node).GetAttribute('name');
        if StName = '' then
          StName := Id;
        St := TParagraphStyle.Create(Id, StName,
          TDOMElement(Node).GetAttribute('builtin') = 'true');
        ReadStyleCodes(Node, St);
        SetLength(Styles, Length(Styles) + 1);
        Styles[High(Styles)] := St;
      end;
      Node := Node.NextSibling;
    end;
    Doc.SetStyles(Styles);
    Builtins := NewBuiltinStyles;
    for I := 0 to High(Builtins) do
      if Doc.FindStyle(Builtins[I].Id) = nil then
        Doc.AddStyle(Builtins[I]);
  finally
    XDoc.Free;
  end;
end;

{ ---- metadata.xml ---- }

procedure SaveMetadataXml(Doc: TDocument; AStream: TStream);
var
  XDoc: TXMLDocument;
  Root, T, G, L: TDOMElement;
begin
  XDoc := TXMLDocument.Create;
  try
    Root := XDoc.CreateElement('metadata');
    Root.SetAttribute('format', UnicodeString(IntToStr(CurrentFormatVersion)));
    XDoc.AppendChild(Root);
    T := XDoc.CreateElement('title');
    T.AppendChild(XDoc.CreateTextNode(Doc.Title));
    Root.AppendChild(T);
    { Only when set, so other documents are saved as before. }
    if Doc.LegalFiling then
    begin
      L := XDoc.CreateElement('legal-filing');
      L.AppendChild(XDoc.CreateTextNode('true'));
      Root.AppendChild(L);
    end;
    { Note numbers, only when not 1, 2, 3 and i, ii, iii. }
    if Doc.FootnoteStyle <> psArabic then
    begin
      L := XDoc.CreateElement('footnote-numbers');
      L.AppendChild(XDoc.CreateTextNode(PageNumStyleName(Doc.FootnoteStyle)));
      Root.AppendChild(L);
    end;
    if Doc.EndnoteStyle <> psLowerRoman then
    begin
      L := XDoc.CreateElement('endnote-numbers');
      L.AppendChild(XDoc.CreateTextNode(PageNumStyleName(Doc.EndnoteStyle)));
      Root.AppendChild(L);
    end;
    { The footnote separator, only when not the default; every value then,
      so a later default cannot change it. }
    if not NoteSeparatorEqual(Doc.NoteSeparator, DefaultNoteSeparator) then
    begin
      L := XDoc.CreateElement('footnote-separator');
      L.SetAttribute('align', LineAlignNames[Doc.NoteSeparator.Align]);
      L.SetAttribute('length', NumToStr(Doc.NoteSeparator.Length));
      L.SetAttribute('style', LineStyleNames[Doc.NoteSeparator.Style]);
      L.SetAttribute('above', NumToStr(Doc.NoteSeparator.SpaceAbove));
      L.SetAttribute('below', NumToStr(Doc.NoteSeparator.SpaceBelow));
      L.SetAttribute('spacing', NumToStr(Doc.NoteSeparator.NoteSpacing));
      Root.AppendChild(L);
    end;
    G := XDoc.CreateElement('generator');
    G.AppendChild(XDoc.CreateTextNode(GeneratorName));
    Root.AppendChild(G);
    WriteXMLFile(XDoc, AStream);
  finally
    XDoc.Free;
  end;
end;

{ A style's codes as a <document> of one paragraph, written by the same code
  as document.xml. }
function StyleCodesNode(XDoc: TXMLDocument; const AStyle: IParagraphStyle): TDOMNode;
var
  Temp: TDocument;
  M: TMemoryStream;
  X: TXMLDocument;
  I: Integer;
begin
  Temp := TDocument.Create;
  M := TMemoryStream.Create;
  try
    for I := 0 to AStyle.CodeCount - 1 do
      Temp.AppendElement(Temp.Paragraphs[0], AStyle.Codes[I].Clone);
    SaveDocumentXml(Temp, M);
    M.Position := 0;
    X := ReadXmlStream(M);
    try
      Result := XDoc.ImportNode(X.DocumentElement, True);
    finally
      X.Free;
    end;
  finally
    M.Free;
    Temp.Free;
  end;
end;

procedure SaveStylesXml(Doc: TDocument; AStream: TStream);
var
  XDoc: TXMLDocument;
  Root, D, Sh, C: TDOMElement;
  I: Integer;
  St: IParagraphStyle;
begin
  XDoc := TXMLDocument.Create;
  try
    Root := XDoc.CreateElement('styles');
    Root.SetAttribute('format', UnicodeString(IntToStr(CurrentFormatVersion)));
    XDoc.AppendChild(Root);
    D := XDoc.CreateElement('defaults');
    D.SetAttribute('fontFamily', Doc.Defaults.FontFamily);
    D.SetAttribute('baseFontSize', NumToStr(Doc.Defaults.BaseFontSize));
    D.SetAttribute('language', Doc.Defaults.Language);
    D.SetAttribute('direction', DirectionName(Doc.Defaults.Direction));
    D.SetAttribute('alignment', AlignmentName(Doc.Defaults.Alignment));
    D.SetAttribute('leftIndent', NumToStr(Doc.Defaults.LeftIndent));
    D.SetAttribute('rightIndent', NumToStr(Doc.Defaults.RightIndent));
    D.SetAttribute('firstLineIndent', NumToStr(Doc.Defaults.FirstLineIndent));
    D.SetAttribute('spaceBefore', NumToStr(Doc.Defaults.SpaceBefore));
    D.SetAttribute('spaceAfter', NumToStr(Doc.Defaults.SpaceAfter));
    D.SetAttribute('lineSpacing', NumToStr(Doc.Defaults.LineSpacing));
    D.SetAttribute('tabStops', TabSetToText(Doc.Defaults.TabStops, False));
    D.SetAttribute('defaultTabInterval', NumToStr(Doc.Defaults.DefaultTabInterval));
    D.SetAttribute('pageWidth', NumToStr(Doc.Defaults.PageSetup.Width));
    D.SetAttribute('pageHeight', NumToStr(Doc.Defaults.PageSetup.Height));
    D.SetAttribute('marginLeft', NumToStr(Doc.Defaults.PageSetup.MarginLeft));
    D.SetAttribute('marginRight', NumToStr(Doc.Defaults.PageSetup.MarginRight));
    D.SetAttribute('marginTop', NumToStr(Doc.Defaults.PageSetup.MarginTop));
    D.SetAttribute('marginBottom', NumToStr(Doc.Defaults.PageSetup.MarginBottom));
    Root.AppendChild(D);
    if Doc.Sheet.Active then
    begin
      Sh := XDoc.CreateElement('sheet');
      Sh.SetAttribute('name', Doc.Sheet.Name);
      Sh.SetAttribute('title', Doc.Sheet.Title);
      Sh.SetAttribute('sheetWidth', NumToStr(Doc.Sheet.SheetWidth));
      Sh.SetAttribute('sheetHeight', NumToStr(Doc.Sheet.SheetHeight));
      Sh.SetAttribute('cellWidth', NumToStr(Doc.Sheet.CellWidth));
      Sh.SetAttribute('cellHeight', NumToStr(Doc.Sheet.CellHeight));
      Sh.SetAttribute('innerMargin', NumToStr(Doc.Sheet.InnerMargin));
      for I := 0 to High(Doc.Sheet.Cells) do
      begin
        C := XDoc.CreateElement('cell');
        C.SetAttribute('x', NumToStr(Doc.Sheet.Cells[I].X));
        C.SetAttribute('y', NumToStr(Doc.Sheet.Cells[I].Y));
        if Doc.Sheet.Cells[I].Name <> '' then
          C.SetAttribute('name', Doc.Sheet.Cells[I].Name);
        Sh.AppendChild(C);
      end;
      Root.AppendChild(Sh);
    end;
    for I := 0 to Doc.StyleCount - 1 do
    begin
      St := Doc.Styles[I];
      C := XDoc.CreateElement('paragraph-style');
      C.SetAttribute('id', St.Id);
      C.SetAttribute('name', St.Name);
      if St.Builtin then
        C.SetAttribute('builtin', 'true');
      C.AppendChild(StyleCodesNode(XDoc, St));
      Root.AppendChild(C);
    end;
    WriteXMLFile(XDoc, AStream);
  finally
    XDoc.Free;
  end;
end;

end.
