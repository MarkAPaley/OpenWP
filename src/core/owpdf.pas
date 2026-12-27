{
    This file is part of the Free Component Library (FCL)
    Copyright (c) 2014 by Michael Van Canneyt

    This unit generates PDF files, without dependencies on GUI libraries.
    (Based on original ideas from the fpGUI pdf generator by Jean-Marc Levecque
     <jmarc.levecque@jmlesite.web4me.fr>)

    See the file COPYING.FPC, included in this distribution,
    for details about the copyright.

    This program is distributed in the hope that it will be useful,
    but WITHOUT ANY WARRANTY; without even the implied warranty of
    MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.


    MODIFIED FOR OPENWP: this is the FCL unit fpPDF (Free Pascal 3.2.2,
    packages/fcl-pdf) with these changes only, so that fractional font sizes
    such as 10.5pt or 10.25pt are written to the PDF instead of being rounded
    to whole points:
      * the unit is named OwPdf;
      * TPDFEmbeddedFont.PointSize is a Single (parsed from the size text)
        instead of an Integer;
      * new TPDFPage.SetFontPoints and TPDFDocument.CreateEmbeddedFontSized
        take the size as a floating point number.
    Everything else is unchanged and keeps the original license terms.

    LOCALISATION NOTICE:
       Most of the string constants in this unit should NOT be localised,
       as they are specific constants used in the PDF Specification document.
       If you do localise anything, make sure you know what you are doing.

 **********************************************************************}
unit OwPdf;

{$mode objfpc}{$H+}
{$warn 5024 off}{ parameter not used: overrides keep their signature }

{ enable compiler define for extra console debug output }
{.$define gdebug}

interface

uses
  Classes,
  SysUtils,
  StrUtils,
  contnrs,
  fpImage,
  FPReadJPEG, FPReadPNG, FPReadBMP,
  // these are required for auto image-handler functionality
  zstream,
  fpparsettf,
  fpTTFSubsetter,
  FPFontTextMapping;

const
  { Some popular predefined colors. Channel format is: RRGGBB }
  clBlack = $000000;
  clWhite = $FFFFFF;
  clBlue = $0000FF;
  clGreen = $008000;
  clRed = $FF0000;
  clAqua = $00FFFF;
  clMagenta = $FF00FF;
  clYellow = $FFFF00;
  clLtGray = $C0C0C0;
  clMaroon = $800000;
  clOlive = $808000;
  clDkGray = $808080;
  clTeal = $008080;
  clNavy = $000080;
  clPurple = $800080;
  clLime = $00FF00;
  clWaterMark = $F0F0F0;

type
  TPDFPaperType = (ptCustom, ptA4, ptA5, ptLetter, ptLegal,
    ptExecutive, ptComm10, ptMonarch, ptDL, ptC5, ptB5);
  TPDFPaperOrientation = (ppoPortrait, ppoLandscape);
  TPDFPenStyle = (ppsSolid, ppsDash, ppsDot, ppsDashDot, ppsDashDotDot);
  TPDFLineCapStyle = (plcsButtCap, plcsRoundCap, plcsProjectingSquareCap);
  TPDFPageLayout = (lSingle, lTwo, lContinuous);
  TPDFUnitOfMeasure = (uomInches, uomMillimeters, uomCentimeters, uomPixels);

  TPDFOption = (poOutLine, poCompressText, poCompressFonts,
    poCompressImages, poUseRawJPEG, poNoEmbeddedFonts,
    poPageOriginAtTop, poSubsetFont, poMetadataEntry, poNoTrailerID,
    poUseImageTransparency, poUTF16info);
  TPDFOptions = set of TPDFOption;

  EPDF = class(Exception);

  // forward declarations
  TPDFDocument = class;
  TPDFAnnotList = class;
  TPDFLineStyleDef = class;
  TPDFPage = class;

  TARGBColor = cardinal;
  TPDFFloat = single;

  {$IF FPC_FULLVERSION < 30000}
  rawbytestring = type ansistring;
  {$ENDIF}

  TPDFDimensions = record
    T, L, R, B: TPDFFloat;
  end;


  TPDFPaper = record
    H, W: Integer;
    Printable: TPDFDimensions;
  end;


  TPDFCoord = record
    X, Y: TPDFFloat;
  end;


  TPDFCoordArray = array of TPDFCoord;

  { We use a special 3x3 matrix for transformations of coordinates. As the
    only allowed transformations are translations and scalations, we need a
    matrix with the following content ([x,y] is a variable):
        [0,0]   0   [2,0]
          0   [1,1] [2,1]
          0     0     1
    [0,0]: X scalation
    [2,0]: X translation
    [1,1]: Y scalation
    [2,1]: Y translation
  }
  TPDFMatrix = object
    _00, _20, _11, _21: TPDFFloat;
    function ReverseTransform(APoint: TPDFCoord): TPDFCoord;
    procedure SetXScalation(const AValue: TPDFFloat);
    procedure SetXTranslation(const AValue: TPDFFloat);
    procedure SetYScalation(const AValue: TPDFFloat);
    procedure SetYTranslation(const AValue: TPDFFloat);
    function Transform(APoint: TPDFCoord): TPDFCoord; overload;
    function Transform(X, Y: TPDFFloat): TPDFCoord; overload;
  end;

  // CharWidth array of standard PDF fonts
  TPDFFontWidthArray = array[0..255] of Integer;


  TPDFObject = class(TObject)
  protected
    class function FloatStr(F: TPDFFloat): String;
    class procedure WriteString(const AValue: rawbytestring; AStream: TStream);
    procedure Write(const AStream: TStream); virtual;

  public
    constructor Create(const ADocument: TPDFDocument); virtual; overload;
  end;


  TPDFDocumentObject = class(TPDFObject)
  private
    FDocument: TPDFDocument;
    FLineCapStyle: TPDFLineCapStyle;
  public
    constructor Create(const ADocument: TPDFDocument); override; overload;
    procedure SetWidth(AWidth: TPDFFloat; AStream: TStream);
    property Document: TPDFDocument read FDocument;
  end;


  TPDFBoolean = class(TPDFDocumentObject)
  private
    FValue: Boolean;
  protected
    procedure Write(const AStream: TStream); override;
  public
    constructor Create(const ADocument: TPDFDocument;
      const AValue: Boolean); overload;
  end;


  TPDFMoveTo = class(TPDFDocumentObject)
  private
    FPos: TPDFCoord;
  protected
    procedure Write(const AStream: TStream); override;
  public
    class function Command(APos: TPDFCoord): String;
    class function Command(AX, AY: TPDFFloat): String;
    constructor Create(const ADocument: TPDFDocument;
      const AX, AY: TPDFFloat); overload;
    constructor Create(const ADocument: TPDFDocument;
      const APos: TPDFCoord); overload;
  end;


  TPDFResetPath = class(TPDFDocumentObject)
  protected
    procedure Write(const AStream: TStream); override;
  public
    class function Command: String;
  end;


  TPDFClosePath = class(TPDFDocumentObject)
  protected
    procedure Write(const AStream: TStream); override;
  public
    class function Command: String;
  end;


  TPDFStrokePath = class(TPDFDocumentObject)
  protected
    procedure Write(const AStream: TStream); override;
  public
    class function Command: String;
  end;

  { TPDFClipPath }

  TPDFClipPath = class(TPDFDocumentObject)
  protected
    procedure Write(const AStream: TStream); override;
  public
    class function Command: String;
  end;


  TPDFPushGraphicsStack = class(TPDFDocumentObject)
  protected
    procedure Write(const AStream: TStream); override;
  public
    class function Command: String;
  end;


  TPDFPopGraphicsStack = class(TPDFDocumentObject)
  protected
    procedure Write(const AStream: TStream); override;
  public
    class function Command: String;
  end;


  TPDFInteger = class(TPDFDocumentObject)
  private
    FInt: Integer;
  protected
    procedure Inc;
    procedure Write(const AStream: TStream); override;
  public
    constructor Create(const ADocument: TPDFDocument;
      const AValue: Integer); overload;
    property Value: Integer read FInt write FInt;
  end;


  TPDFReference = class(TPDFDocumentObject)
  private
    FValue: Integer;
  protected
    procedure Write(const AStream: TStream); override;
  public
    constructor Create(const ADocument: TPDFDocument;
      const AValue: Integer); overload;
    property Value: Integer read FValue write FValue;
  end;


  TPDFName = class(TPDFDocumentObject)
  private
    FMustEscape: Boolean;
    FName: String;
    function ConvertCharsToHex: String;

  protected
    procedure Write(const AStream: TStream); override;

  public
    constructor Create(const ADocument: TPDFDocument;
      const AValue: String; const AMustEscape: Boolean = True); overload;
    property MustScape: Boolean read FMustEscape;
    property Name: String read FName;
  end;


  TPDFAbstractString = class(TPDFDocumentObject)
  protected
    FFontIndex: Integer;
    // These symbols must be preceded by a backslash:  "(", ")", "\"
    function InsertEscape(const AValue: String): String;
  public
    property FontIndex: Integer read FFontIndex;
  end;


  TPDFString = class(TPDFAbstractString)
  private
    FValue: ansistring;
  protected
    procedure Write(const AStream: TStream); override;
  public
    constructor Create(const ADocument: TPDFDocument;
      const AValue: ansistring); overload;
    property Value: ansistring read FValue;
  end;

  TPDFUTF16String = class(TPDFAbstractString)
  private
    FValue: unicodestring;
  protected
    procedure Write(const AStream: TStream); override;
  public
    constructor Create(const ADocument: TPDFDocument;
      const AValue: unicodestring; const AFontIndex: Integer); overload;
    property Value: unicodestring read FValue;
  end;

  { TPDFRawHexString }

  TPDFRawHexString = class(TPDFDocumentObject)
  private
    FValue: String;
  protected
    procedure Write(const AStream: TStream); override;
  public
    constructor Create(const ADocument: TPDFDocument;
      const AValue: String); overload;
    property Value: String read FValue;
  end;

  TPDFUTF8String = class(TPDFAbstractString)
  private
    FValue: utf8string;
    { Remap each character to the equivalant dictionary character code }
    function RemapedText: ansistring;
  protected
    procedure Write(const AStream: TStream); override;
  public
    constructor Create(const ADocument: TPDFDocument;
      const AValue: utf8string; const AFontIndex: Integer); overload;
    property Value: utf8string read FValue;
  end;

  { Is useful to populate an array with free-form space separated values. This
    class is similar to TPDFString, except it doesn't wrap the string content with
    '(' and ')' symbols and doesn't escape the content. }
  TPDFFreeFormString = class(TPDFAbstractString)
  private
    FValue: String;
  protected
    procedure Write(const AStream: TStream); override;
  public
    constructor Create(const ADocument: TPDFDocument;
      const AValue: String); overload;
    property Value: String read FValue;
  end;


  TPDFArray = class(TPDFDocumentObject)
  private
    FArray: TFPObjectList;

  protected
    procedure AddFreeFormArrayValues(S: String);
    // Add integers in S as TPDFInteger elements to the array
    procedure AddIntArray(S: String);
    procedure AddItem(const AValue: TPDFObject);
    procedure Write(const AStream: TStream); override;

  public
    constructor Create(const ADocument: TPDFDocument); override;
    destructor Destroy; override;
  end;


  TPDFStream = class(TPDFDocumentObject)
  private
    FCompressionProhibited: Boolean;
    FItems: TFPObjectList;

  protected
    procedure AddItem(const AValue: TPDFObject);
    procedure Write(const AStream: TStream); override;

  public
    constructor Create(const ADocument: TPDFDocument;
      OwnsObjects: Boolean = True); overload;
    destructor Destroy; override;
    property CompressionProhibited: Boolean
      read FCompressionProhibited write FCompressionProhibited;
  end;

  { TPDFMemoryStream }

  TPDFMemoryStream = class(TPDFDocumentObject)
  private
    FBuffer: TMemoryStream;
  protected
    procedure Write(const AStream: TStream); override;
  public
    constructor Create(const ADocument: TPDFDocument;
      AStream: TStream); overload;
    destructor Destroy; override;
  end;

  TPDFEmbeddedFont = class(TPDFDocumentObject)
  private
    FPage: TPDFPage;
    FTxtFont: Integer;
    FTxtSize: String;
    function GetPointSize: single;

  protected
    class function WriteEmbeddedFont(const ADocument: TPDFDocument;
      const Src: TMemoryStream; const AStream: TStream): int64;
    class function WriteEmbeddedSubsetFont(const ADocument: TPDFDocument;
      const AFontNum: Integer; const AOutStream: TStream): int64;
    procedure Write(const AStream: TStream); override;

  public
    constructor Create(const ADocument: TPDFDocument;
      const APage: TPDFPage; const AFont: Integer; const ASize: String);
      overload;
    property FontIndex: Integer read FTxtFont;
    property Page: TPDFPage read FPage;
    property PointSize: single read GetPointSize;
  end;


  TPDFBaseText = class(TPDFDocumentObject)
  private
    FColor: TARGBColor;
    FDegrees: single;
    FFont: TPDFEmbeddedFont;
    FStrikeThrough: Boolean;
    FUnderline: Boolean;
    FX: TPDFFloat;
    FY: TPDFFloat;

  public
    constructor Create(const ADocument: TPDFDocument); override;
    property Color: TARGBColor read FColor write FColor;
    property Degrees: single read FDegrees write FDegrees;
    property Font: TPDFEmbeddedFont read FFont write FFont;
    property StrikeThrough: Boolean read FStrikeThrough write FStrikeThrough;
    property Underline: Boolean read FUnderline write FUnderline;
    property X: TPDFFloat read FX write FX;
    property Y: TPDFFloat read FY write FY;
  end;


  TPDFText = class(TPDFBaseText)
  private
    FString: TPDFString;
    function GetTextHeight: single;
    function GetTextWidth: single;

  protected
    procedure Write(const AStream: TStream); override;

  public
    constructor Create(const ADocument: TPDFDocument;
      const AX, AY: TPDFFloat; const AText: ansistring;
      const AFont: TPDFEmbeddedFont; const ADegrees: single;
      const AUnderline: Boolean; const AStrikethrough: Boolean); overload;
    destructor Destroy; override;
    property Text: TPDFString read FString;
  end;


  TPDFUTF8Text = class(TPDFBaseText)
  private
    FString: TPDFUTF8String;
  protected
    procedure Write(const AStream: TStream); override;
  public
    constructor Create(const ADocument: TPDFDocument;
      const AX, AY: TPDFFloat; const AText: utf8string;
      const AFont: TPDFEmbeddedFont; const ADegrees: single;
      const AUnderline: Boolean; const AStrikethrough: Boolean); overload;
    destructor Destroy; override;
    property Text: TPDFUTF8String read FString;
  end;

  TPDFUTF16Text = class(TPDFBaseText)
  private
    FString: TPDFUTF16String;
  protected
    procedure Write(const AStream: TStream); override;
  public
    constructor Create(const ADocument: TPDFDocument;
      const AX, AY: TPDFFloat; const AText: unicodestring;
      const AFont: TPDFEmbeddedFont; const ADegrees: single;
      const AUnderline: Boolean; const AStrikethrough: Boolean); overload;
    destructor Destroy; override;
    property Text: TPDFUTF16String read FString;
  end;


  TPDFLineSegment = class(TPDFDocumentObject)
  private
    FStroke: Boolean;
    FWidth: TPDFFloat;
    P1, p2: TPDFCoord;

  protected
    procedure Write(const AStream: TStream); override;

  public
    class function Command(APos: TPDFCoord): String; overload;
    class function Command(x1, y1: TPDFFloat): String; overload;
    class function Command(APos1, APos2: TPDFCoord): String; overload;
    constructor Create(const ADocument: TPDFDocument;
      const AWidth, x1, y1, X2, Y2: TPDFFloat; const AStroke: Boolean = True);
      overload;
  end;


  TPDFRectangle = class(TPDFDocumentObject)
  private
    FDimensions: TPDFCoord;
    FFill: Boolean;
    FStroke: Boolean;
    FTopLeft: TPDFCoord;
    FWidth: TPDFFloat;

  protected
    procedure Write(const AStream: TStream); override;

  public
    constructor Create(const ADocument: TPDFDocument;
      const APosX, APosY, AWidth, AHeight, ALineWidth: TPDFFloat;
      const AFill, AStroke: Boolean); overload;
  end;


  TPDFRoundedRectangle = class(TPDFDocumentObject)
  private
    FBottomLeft: TPDFCoord;
    FDimensions: TPDFCoord;
    FFill: Boolean;
    FRadius: TPDFFloat;
    FStroke: Boolean;
    FWidth: TPDFFloat;

  protected
    procedure Write(const AStream: TStream); override;

  public
    constructor Create(const ADocument: TPDFDocument;
      const APosX, APosY, AWidth, AHeight, ARadius, ALineWidth: TPDFFloat;
      const AFill, AStroke: Boolean); overload;
  end;


  TPDFCurveC = class(TPDFDocumentObject)
  private
    FCtrl1, FCtrl2, FTo: TPDFCoord;
    FStroke: Boolean;
    FWidth: TPDFFloat;

  protected
    procedure Write(const AStream: TStream); override;

  public
    class function Command(
      const xCtrl1, yCtrl1, xCtrl2, yCtrl2, xTo, yTo: TPDFFloat): String;
      overload;
    class function Command(const ACtrl1, ACtrl2, ATo3: TPDFCoord): String;
      overload;
    constructor Create(const ADocument: TPDFDocument;
      const xCtrl1, yCtrl1, xCtrl2, yCtrl2, xTo, yTo, AWidth: TPDFFloat;
      AStroke: Boolean = True); overload;
    constructor Create(const ADocument: TPDFDocument;
      const ACtrl1, ACtrl2, ATo3: TPDFCoord; AWidth: TPDFFloat;
      AStroke: Boolean = True); overload;
  end;


  TPDFCurveV = class(TPDFDocumentObject)
  private
    FP2, FP3: TPDFCoord;
    FStroke: Boolean;
    FWidth: TPDFFloat;

  protected
    procedure Write(const AStream: TStream); override;

  public
    constructor Create(const ADocument: TPDFDocument;
      const X2, Y2, X3, Y3, AWidth: TPDFFloat; AStroke: Boolean = True);
      overload;
    constructor Create(const ADocument: TPDFDocument;
      const AP2, AP3: TPDFCoord; AWidth: TPDFFloat;
      AStroke: Boolean = True); overload;
  end;


  TPDFCurveY = class(TPDFDocumentObject)
  private
    FP1, FP3: TPDFCoord;
    FStroke: Boolean;
    FWidth: TPDFFloat;

  protected
    procedure Write(const AStream: TStream); override;

  public
    constructor Create(const ADocument: TPDFDocument;
      const x1, y1, X3, Y3, AWidth: TPDFFloat; AStroke: Boolean = True);
      overload;
    constructor Create(const ADocument: TPDFDocument;
      const AP1, AP3: TPDFCoord; AWidth: TPDFFloat;
      AStroke: Boolean = True); overload;
  end;


  TPDFEllipse = class(TPDFDocumentObject)
  private
    FCenter, FDimensions: TPDFCoord;
    FFill: Boolean;
    FLineWidth: TPDFFloat;
    FStroke: Boolean;

  protected
    procedure Write(const AStream: TStream); override;

  public
    constructor Create(const ADocument: TPDFDocument;
      const APosX, APosY, AWidth, AHeight, ALineWidth: TPDFFloat;
      const AFill: Boolean = True; AStroke: Boolean = True); overload;
  end;


  TPDFSurface = class(TPDFDocumentObject)
  private
    FClose: Boolean;
    FFill: Boolean;
    FPoints: TPDFCoordArray;

  protected
    procedure Write(const AStream: TStream); override;

  public
    constructor Create(const ADocument: TPDFDocument;
      const APoints: TPDFCoordArray; AClose: Boolean;
      AFill: Boolean = True); overload;
  end;


  TPDFImage = class(TPDFDocumentObject)
  private
    FNumber: Integer;
    FPos: TPDFCoord;
    FSize: TPDFCoord;
  protected
    procedure Write(const AStream: TStream); override;
  public
    constructor Create(const ADocument: TPDFDocument;
      const ALeft, ABottom, AWidth, AHeight: TPDFFloat;
      ANumber: Integer); overload;
  end;


  TPDFLineStyle = class(TPDFDocumentObject)
  private
    FLineWidth: TPDFFloat;
    FPhase: Integer;
    FStyle: TPDFPenStyle;

  protected
    procedure Write(const AStream: TStream); override;

  public
    constructor Create(const ADocument: TPDFDocument;
      AStyle: TPDFPenStyle; APhase: Integer; ALineWidth: TPDFFloat); overload;
  end;


  TPDFColor = class(TPDFDocumentObject)
  private
    FBlue: String;
    FColor: TARGBColor;
    FGreen: String;
    FRed: String;
    FStroke: Boolean;

  protected
    procedure Write(const AStream: TStream); override;

  public
    class function Command(const AStroke: Boolean;
      const AColor: TARGBColor): String;
    constructor Create(const ADocument: TPDFDocument;
      const AStroke: Boolean; AColor: TARGBColor); overload;
    property Color: TARGBColor read FColor;
  end;


  TPDFDictionaryItem = class(TPDFDocumentObject)
  private
    FKey: TPDFName;
    FObj: TPDFObject;
  protected
    procedure Write(const AStream: TStream); override;
  public
    constructor Create(const ADocument: TPDFDocument;
      const AKey: String; const AValue: TPDFObject);
    destructor Destroy; override;
    property Value: TPDFObject read FObj;
  end;


  TPDFDictionary = class(TPDFDocumentObject)
  private
    FElements: TFPObjectList; // list of TPDFDictionaryItem
    function GetE(AIndex: Integer): TPDFDictionaryItem;
    function GetEC: Integer;
    function GetV(AIndex: Integer): TPDFObject;

  protected
    procedure AddElement(const AKey: String; const AValue: TPDFObject);
    procedure AddInteger(const AKey: String; AInteger: Integer);
    procedure AddName(const AKey, AName: String;
      const AMustEscape: Boolean = True);
    procedure AddReference(const AKey: String; AReference: Integer);
    procedure AddString(const AKey, AString: String);
    procedure AddString(const AKey: String; const AString: unicodestring);
    function IndexOfKey(const AValue: String): Integer;
    procedure Write(const AStream: TStream); override;
    procedure WriteDictionary(const AObject: Integer; const AStream: TStream);

  public
    constructor Create(const ADocument: TPDFDocument); override;
    function ElementByName(const AKey: String): TPDFDictionaryItem;
    function FindElement(const AKey: String): TPDFDictionaryItem;
    function FindValue(const AKey: String): TPDFObject;
    function LastElement: TPDFDictionaryItem;
    function LastValue: TPDFObject;
    function ValueByName(const AKey: String): TPDFObject;
    destructor Destroy; override;
    property ElementCount: Integer read GetEC;
    property Elements[AIndex: Integer]: TPDFDictionaryItem read GetE;
    property Values[AIndex: Integer]: TPDFObject read GetV;
  end;


  TPDFXRef = class(TPDFDocumentObject)
  private
    FDict: TPDFDictionary;
    FOffset: Integer;
    FStream: TPDFStream;

  protected
    procedure Write(const AStream: TStream); override;

  public
    constructor Create(const ADocument: TPDFDocument); override;
    destructor Destroy; override;
    property Dict: TPDFDictionary read FDict;
    property Offset: Integer read FOffset write FOffset;
  end;


  TPDFInfos = class(TPersistent)
  private
    FApplicationName: String;
    FAuthor: String;
    FCreationDate: TDateTime;
    FKeywords: String;
    FProducer: String;
    FTitle: String;

  public
    constructor Create; virtual;
    property ApplicationName: String read FApplicationName
      write FApplicationName;
    property Author: String read FAuthor write FAuthor;
    property CreationDate: TDateTime read FCreationDate write FCreationDate;
    property Keywords: String read FKeywords write FKeywords;
    property Producer: String read FProducer write FProducer;
    property Title: String read FTitle write FTitle;
  end;


  { When the WriteXXX() and DrawXXX() methods specify coordinates, they do it as
    per the PDF specification, from the bottom-left. }

  { TPDFPage }

  TPDFPage = class(TPDFDocumentObject)
  private
    FAnnots: TPDFAnnotList;
    FLastFont: TPDFEmbeddedFont;
    FLastFontColor: TARGBColor;
    FMatrix: TPDFMatrix;
    FObjects: TObjectList;
    FOrientation: TPDFPaperOrientation;
    FPaper: TPDFPaper;
    FPaperType: TPDFPaperType;
    FUnitOfMeasure: TPDFUnitOfMeasure;
    procedure AddTextToLookupLists(AText: utf8string);
    procedure CalcPaperSize;
    function CreateAnnotList: TPDFAnnotList; virtual;
    function GetO(AIndex: Integer): TPDFObject;
    function GetObjectCount: Integer;
    procedure SetOrientation(AValue: TPDFPaperOrientation);
    procedure SetPaperType(AValue: TPDFPaperType);
    procedure SetUnitOfMeasure(AValue: TPDFUnitOfMeasure);

  protected
    procedure AdjustMatrix; virtual;
    procedure CreateStdFontText(X, Y: TPDFFloat; AText: ansistring;
      const AFont: TPDFEmbeddedFont; const ADegrees: single;
      const AUnderline: Boolean; const AStrikethrough: Boolean); virtual;
    procedure CreateTTFFontText(X, Y: TPDFFloat; AText: utf8string;
      const AFont: TPDFEmbeddedFont; const ADegrees: single;
      const AUnderline: Boolean; const AStrikethrough: Boolean); virtual;
    procedure DoUnitConversion(var APoint: TPDFCoord); virtual;

  public
    constructor Create(const ADocument: TPDFDocument); override;
    { Define a rectangle that becomes a clickable hotspot, referencing the URI argument. }
    procedure AddExternalLink(const APosX, APosY, AWidth, AHeight: TPDFFloat;
      const AURI: String; ABorder: Boolean = False);
    procedure AddObject(AObject: TPDFObject);
    procedure ClipPath;
    { Close the current subpath by appending a straight line segment from the current point to the starting point of the subpath. }
    procedure ClosePath;
    procedure ClosePathStroke;
    { Append a cubic Bezier curve to the current path
      - The curve extends from the current point to the point (xTo, yTo),
        using (xCtrl1, yCtrl1) and (xCtrl2, yCtrl2) as the Bezier control points
      - The new current point is (xTo, yTo) }
    procedure CubicCurveTo(
      const xCtrl1, yCtrl1, xCtrl2, yCtrl2, xTo, yTo, ALineWidth: TPDFFloat;
      AStroke: Boolean = True); overload;
    procedure CubicCurveTo(ACtrl1, ACtrl2, ATo: TPDFCoord;
      const ALineWidth: TPDFFloat; AStroke: Boolean = True); overload;
    { Append a cubic Bezier curve to the current path
      - The curve extends from the current point to the point (xTo, yTo),
        using the current point and (xCtrl2, yCtrl2) as the Bezier control points
      - The new current point is (xTo, yTo) }
    procedure CubicCurveToV(xCtrl2, yCtrl2, xTo, yTo: TPDFFloat;
      const ALineWidth: TPDFFloat; AStroke: Boolean = True); overload;
    procedure CubicCurveToV(ACtrl2, ATo: TPDFCoord;
      const ALineWidth: TPDFFloat; AStroke: Boolean = True); overload;
    { Append a cubic Bezier curve to the current path
      - The curve extends from the current point to the point (xTo, yTo),
        using (xCtrl1, yCtrl1) and (xTo, yTo) as the Bezier control points
      - The new current point is (xTo, yTo) }
    procedure CubicCurveToY(xCtrl1, yCtrl1, xTo, yTo: TPDFFloat;
      const ALineWidth: TPDFFloat; AStroke: Boolean = True); overload;
    procedure CubicCurveToY(ACtrl1, ATo: TPDFCoord;
      const ALineWidth: TPDFFloat; AStroke: Boolean = True); overload;
    { X, Y coordinates are the bottom-left coordinate of the boundry rectangle.
      The W and H parameters are in the UnitOfMeasure units. A negative AWidth will
      cause the ellpise to draw to the left of the origin point. }
    procedure DrawEllipse(
      const APosX, APosY, AWidth, AHeight, ALineWidth: TPDFFloat;
      const AFill: Boolean = True; AStroke: Boolean = True;
      const ADegrees: single = 0.0); overload;
    procedure DrawEllipse(const APos: TPDFCoord;
      const AWidth, AHeight, ALineWidth: TPDFFloat;
      const AFill: Boolean = True; AStroke: Boolean = True;
      const ADegrees: single = 0.0); overload;
    { X, Y coordinates are the bottom-left coordinate of the image. AWidth and AHeight are in UnitOfMeasure units. }
    procedure DrawImage(const X, Y: TPDFFloat;
      const AWidth, AHeight: TPDFFloat; const ANumber: Integer;
      const ADegrees: single = 0.0); overload;
    procedure DrawImage(const APos: TPDFCoord;
      const AWidth, AHeight: TPDFFloat; const ANumber: Integer;
      const ADegrees: single = 0.0); overload;
    { X, Y coordinates are the bottom-left coordinate of the image. AWidth and AHeight are in image pixels. }
    procedure DrawImageRawSize(const X, Y: TPDFFloat;
      const APixelWidth, APixelHeight, ANumber: Integer;
      const ADegrees: single = 0.0); overload;
    procedure DrawImageRawSize(const APos: TPDFCoord;
      const APixelWidth, APixelHeight, ANumber: Integer;
      const ADegrees: single = 0.0); overload;
    procedure DrawLine(x1, y1, X2, Y2, ALineWidth: TPDFFloat;
      const AStroke: Boolean = True); overload;
    procedure DrawLine(APos1, APos2: TPDFCoord; ALineWidth: TPDFFloat;
      const AStroke: Boolean = True); overload;
    procedure DrawLineStyle(x1, y1, X2, Y2: TPDFFloat;
      AStyle: Integer); overload;
    procedure DrawLineStyle(APos1, APos2: TPDFCoord; AStyle: Integer);
      overload;
    procedure DrawPolygon(const APoints: array of TPDFCoord;
      const ALineWidth: TPDFFloat);
    procedure DrawPolyLine(const APoints: array of TPDFCoord;
      const ALineWidth: TPDFFloat);
    { X, Y coordinates are the bottom-left coordinate of the rectangle. The W and H parameters are in the UnitOfMeasure units. }
    procedure DrawRect(const X, Y, W, H, ALineWidth: TPDFFloat;
      const AFill, AStroke: Boolean; const ADegrees: single = 0.0); overload;
    procedure DrawRect(const APos: TPDFCoord;
      const W, H, ALineWidth: TPDFFloat; const AFill, AStroke: Boolean;
      const ADegrees: single = 0.0); overload;
    { X, Y coordinates are the bottom-left coordinate of the rectangle. The W and H parameters are in the UnitOfMeasure units. }
    procedure DrawRoundedRect(const X, Y, W, H, ARadius, ALineWidth: TPDFFloat;
      const AFill, AStroke: Boolean; const ADegrees: single = 0.0);
    { Fill using the Even-Odd rule. }
    procedure FillEvenOddStrokePath;
    { Fill using the nonzero winding number rule. }
    procedure FillStrokePath;
    { This returns the paper height, converted to whatever UnitOfMeasure is set too }
    function GetPaperHeight: TPDFFloat;
    function HasImages: Boolean;
    { Move the current drawing position to (x, y) }
    procedure MoveTo(X, Y: TPDFFloat); overload;
    procedure MoveTo(APos: TPDFCoord); overload;
    procedure PopGraphicsStack;
    { Graphic stack management }
    procedure PushGraphicsStack;
    { start a new subpath }
    procedure ResetPath;
    // used for stroking and nonstroking colors - purpose determined by the AStroke parameter
    procedure SetColor(AColor: TARGBColor; AStroke: Boolean = True); virtual;
    // Commands. These will create objects in the objects list of the page.
    procedure SetFont(AFontIndex: Integer; AFontSize: Integer); virtual;
    // Like SetFont, but with a fractional size in points (OpenWP addition).
    procedure SetFontPoints(AFontIndex: Integer; ASize: double);
    // Set color and pen style from line style
    procedure SetLineStyle(AIndex: Integer; AStroke: Boolean = True);
      overload;
    procedure SetLineStyle(S: TPDFLineStyleDef; AStroke: Boolean = True);
      overload;
    procedure SetPenStyle(AStyle: TPDFPenStyle;
      const ALineWidth: TPDFFloat = 1.0); virtual;
    { render the actual path }
    procedure StrokePath;
    { output coordinate is the font baseline. }
    procedure WriteText(X, Y: TPDFFloat; AText: utf8string;
      const ADegrees: single = 0.0; const AUnderline: Boolean = False;
      const AStrikethrough: Boolean = False); overload;
    procedure WriteText(APos: TPDFCoord; AText: utf8string;
      const ADegrees: single = 0.0; const AUnderline: Boolean = False;
      const AStrikethrough: Boolean = False); overload;
    destructor Destroy; override;
    property Annots: TPDFAnnotList read FAnnots;
    // returns the last font object created by SetFont()
    property LastFont: TPDFEmbeddedFont read FLastFont;
    { A 3x3 matrix used to translate the PDF Cartesian coordinate system to an Image coordinate system. }
    property Matrix: TPDFMatrix read FMatrix write FMatrix;
    property ObjectCount: Integer read GetObjectCount;
    property Objects[AIndex: Integer]: TPDFObject read GetO; default;
    property Orientation: TPDFPaperOrientation
      read FOrientation write SetOrientation;
    // Set this if you want custom paper size. You must set this before setting PaperType = ptCustom.
    property Paper: TPDFPaper read FPaper write FPaper;
    // Quick settings for Paper.
    property PaperType: TPDFPaperType
      read FPaperType write SetPaperType default ptA4;
    // Unit of Measure - how the PDF Page should convert the coordinates and dimensions
    property UnitOfMeasure: TPDFUnitOfMeasure
      read FUnitOfMeasure write SetUnitOfMeasure default uomMillimeters;
  end;


  TPDFPageClass = class of TPDFPage;


  TPDFSection = class(TCollectionItem)
  private
    FPages: TFPList; // not owned
    FTitle: String;
    function GetP(AIndex: Integer): TPDFPage;
    function GetP: Integer;

  public
    procedure AddPage(APage: TPDFPage);
    destructor Destroy; override;
    property PageCount: Integer read GetP;
    property Pages[AIndex: Integer]: TPDFPage read GetP;
    property Title: String read FTitle write FTitle;
  end;


  TPDFSectionList = class(TCollection)
  private
    function GetS(AIndex: Integer): TPDFSection;
  public
    function AddSection: TPDFSection;
    property Section[AIndex: Integer]: TPDFSection read GetS; default;
  end;


  TPDFFont = class(TCollectionItem)
  private
    FFontFilename: String;
    FIsStdFont: Boolean;
    FName: String;
    FSubsetFont: TStream;
    { stores mapping of Char IDs to font Glyph IDs }
    FTextMappingList: TTextMappingList;
    FTrueTypeFile: TTFFileInfo;
    procedure GenerateSubsetFont;
    procedure PrepareTextMapping;
    procedure SetFontFilename(AValue: String);

  public
    constructor Create(ACollection: TCollection); override;
    procedure AddTextToMappingList(const AText: unicodestring);
    { Returns a string where each character is replaced with a glyph index value instead. }
    function GetGlyphIndices(const AText: unicodestring): ansistring;
    destructor Destroy; override;
    property FontFile: String read FFontFilename write SetFontFilename;
    property IsStdFont: Boolean read FIsStdFont write FIsStdFont;
    property Name: String read FName write FName;
    property SubsetFont: TStream read FSubsetFont;
    property TextMapping: TTextMappingList read FTextMappingList;
  end;


  TPDFTrueTypeCharWidths = class(TPDFDocumentObject)
  private
    FEmbeddedFontNum: Integer;
    FFontIndex: Integer;
  protected
    procedure Write(const AStream: TStream); override;
  public
    constructor Create(const ADocument: TPDFDocument;
      const AEmbeddedFontNum: Integer); overload;
    property EmbeddedFontNum: Integer read FEmbeddedFontNum;
    property FontIndex: Integer read FFontIndex write FFontIndex;
  end;


  { TPDFFontDefs }

  TPDFFontDefs = class(TCollection)
  private
    function GetF(AIndex: Integer): TPDFFont;

  public
    function AddFontDef: TPDFFont;
    function FindFont(const AName: String): Integer;
    property FontDefs[AIndex: Integer]: TPDFFont read GetF; default;
  end;


  TPDFPages = class(TPDFDocumentObject)
  private
    FList: TFPObjectList;
    FPageClass: TPDFPageClass;
    function GetP(AIndex: Integer): TPDFPage;
    function GetPageCount: Integer;

  public
    constructor Create(const ADocument: TPDFDocument); override; overload;
    procedure Add(APage: TPDFPage);
    function AddPage: TPDFPage;
    destructor Destroy; override;
    property Count: Integer read GetPageCount;
    property PageClass: TPDFPageClass read FPageClass write FPageClass;
    property Pages[AIndex: Integer]: TPDFPage read GetP; default;
  end;


  TPDFAnnot = class(TPDFObject)
  private
    FBorder: Boolean;
    FBottom: TPDFFloat;
    FHeight: TPDFFloat;
    FLeft: TPDFFloat;
    FURI: String;
    FWidth: TPDFFloat;

  public
    constructor Create(const ADocument: TPDFDocument); override; overload;
    constructor Create(const ADocument: TPDFDocument;
      const ALeft, ABottom, AWidth, AHeight: TPDFFloat;
      const AURI: String; const ABorder: Boolean = False); overload;
  end;


  TPDFAnnotList = class(TPDFDocumentObject)
  private
    FList: TFPObjectList;
    procedure CheckList;
    function GetAnnot(AIndex: Integer): TPDFAnnot;

  public
    procedure Add(AAnnot: TPDFAnnot);
    function AddAnnot: TPDFAnnot;
    function Count: Integer;
    destructor Destroy; override;
    property Annots[AIndex: Integer]: TPDFAnnot read GetAnnot; default;
  end;


  TPDFImageCompression = (icNone, icDeflate, icJPEG);
  TPDFImageStreamOption = (isoCompressed, isoTransparent);
  TPDFImageStreamOptions = set of TPDFImageStreamOption;

  TPDFImageItem = class(TCollectionItem)
  private
    FCompression: TPDFImageCompression;
    FCompressionMask: TPDFImageCompression;
    FImage: TFPCustomImage;
    FOwnsImage: Boolean;
    FStreamed: TBytes;
    FStreamedMask: TBytes;
    FWidth, FHeight: Integer;
    function GetHasMask: Boolean;
    function GetHeight: Integer;
    function GetStreamed: TBytes;
    function GetStreamedMask: TBytes;
    function GetWidth: Integer;
    procedure SetImage(AValue: TFPCustomImage);
    procedure SetStreamed(AValue: TBytes);

  protected
    function WriteStream(const AStreamedData: TBytes; AStream: TStream): int64;
      virtual;

  public
    procedure CreateStreamedData(AUseCompression: Boolean); overload;
    procedure CreateStreamedData(aOptions: TPDFImageStreamOptions); overload;
    procedure DetachImage;
    function Equals(AImage: TFPCustomImage): Boolean; reintroduce;
    procedure SetStreamedMask(const AValue: TBytes;
      const ACompression: TPDFImageCompression);
    function WriteImageStream(AStream: TStream): int64;
    function WriteMaskStream(AStream: TStream): int64;
    destructor Destroy; override;
    property HasMask: Boolean read GetHasMask;
    property Height: Integer read GetHeight;
    property Image: TFPCustomImage read FImage write SetImage;
    property OwnsImage: Boolean read FOwnsImage write FOwnsImage;
    property StreamedData: TBytes read GetStreamed write SetStreamed;
    property StreamedMask: TBytes read GetStreamedMask;
    property Width: Integer read GetWidth;
  end;


  TPDFImages = class(TCollection)
  private
    FOwner: TPDFDocument;
    function GetI(AIndex: Integer): TPDFImageItem;

  protected
    function GetOwner: TPersistent; override;

  public
    constructor Create(AOwner: TPDFDocument;
      AItemClass: TCollectionItemClass);
    function AddFromFile(const AFileName: String;
      KeepImage: Boolean = False): Integer;
    function AddFromStream(const AStream: TStream;
      Handler: TFPCustomImageReaderClass;
      KeepImage: Boolean = False): Integer;
    function AddImageItem: TPDFImageItem;
    function AddJPEGStream(const AStream: TStream;
      Width, Height: Integer): Integer;
    property Images[AIndex: Integer]: TPDFImageItem read GetI; default;
    property Owner: TPDFDocument read FOwner;
  end;

  TXMPStream = class(TPDFDocumentObject)
    procedure Write(const AStream: TStream); override;
  end;

  TPDFFontNumBaseObject = class(TPDFDocumentObject)
  protected
    FFontNum: Integer;
  public
    constructor Create(const ADocument: TPDFDocument;
      const AFontNum: Integer); overload;
    property FontNum: Integer read FFontNum;
  end;


  TPDFToUnicode = class(TPDFFontNumBaseObject)
  protected
    procedure Write(const AStream: TStream); override;
  end;


  TCIDToGIDMap = class(TPDFFontNumBaseObject)
  protected
    procedure Write(const AStream: TStream); override;
  end;


  TPDFCIDSet = class(TPDFFontNumBaseObject)
  protected
    procedure Write(const AStream: TStream); override;
  end;


  TPDFLineStyleDef = class(TCollectionItem)
  private
    FColor: TARGBColor;
    FLineWidth: TPDFFloat;
    FPenStyle: TPDFPenStyle;

  public
    procedure Assign(Source: TPersistent); override;

  published
    property Color: TARGBColor read FColor write FColor default clBlack;
    property LineWidth: TPDFFloat read FLineWidth write FLineWidth;
    property PenStyle: TPDFPenStyle
      read FPenStyle write FPenStyle default ppsSolid;
  end;


  TPDFLineStyleDefs = class(TCollection)
  private
    function GetI(AIndex: Integer): TPDFLineStyleDef;
  public
    function AddLineStyleDef: TPDFLineStyleDef;
    property Defs[AIndex: Integer]: TPDFLineStyleDef read GetI; default;
  end;

  { TPDFDocument }

  TPDFDocument = class(TComponent)
  private
    FCatalogue: Integer;
    FCurrentColor: String;
    FCurrentWidth: String;
    FDefaultOrientation: TPDFPaperOrientation;
    FDefaultPaperType: TPDFPaperType;
    FFontDirectory: String;
    FFontFiles: TStrings;
    FFonts: TPDFFontDefs;
    FGlobalXRefs: TFPObjectList; // list of TPDFXRef
    FImages: TPDFImages;
    FInfos: TPDFInfos;
    FLineCapStyle: TPDFLineCapStyle;
    FLineStyleDefs: TPDFLineStyleDefs;
    FObjectCount: Integer;
    FOptions: TPDFOptions;
    FPageLayout: TPDFPageLayout;
    FPages: TPDFPages;
    FPreferences: Boolean;
    FSections: TPDFSectionList;
    FTrailer: TPDFDictionary;
    FUnitOfMeasure: TPDFUnitOfMeasure;
    FZoomValue: String;
    function GetFontNamePrefix(const AFontNum: Integer): String;
    function GetStdFontCharWidthsArray(
      const AFontName: String): TPDFFontWidthArray;
    function GetTotalAnnotsCount: Integer;
    function GetX(AIndex: Integer): TPDFXRef;
    function GetXC: Integer;
    procedure SetFontFiles(AValue: TStrings);
    procedure SetFonts(AValue: TPDFFontDefs);
    procedure SetInfos(AValue: TPDFInfos);
    procedure SetLineStyles(AValue: TPDFLineStyleDefs);
    procedure SetOptions(AValue: TPDFOptions);

  protected
    procedure AddFontNameToPages(const AName: String; ANum: Integer);
    function AddGlobalXRef(AXRef: TPDFXRef): Integer;
    procedure CreateAnnotEntries(const APageNum: Integer;
      const APageDict: TPDFDictionary); virtual;
    function CreateAnnotEntry(const APageNum, AnnotNum: Integer): Integer;
      virtual;
    function CreateCatalogEntry: Integer; virtual;
    procedure CreateCIDSet(const AFontNum: Integer); virtual;
    function CreateCIDToGIDMap(const AFontNum: Integer): Integer; virtual;
    function CreateContentsEntry(const APageNum: Integer): Integer; virtual;
    function CreateFontDefs: TPDFFontDefs; virtual;
    procedure CreateFontDescriptor(const EmbeddedFontNum: Integer); virtual;
    procedure CreateFontEntries; virtual;
    procedure CreateFontFileEntry(const AFontNum: Integer); virtual;
    function CreateGlobalXRef: TPDFXRef;
    procedure CreateImageEntries; virtual;
    procedure CreateImageEntry(ImgWidth, ImgHeight, NumImg: Integer;
      out ImageDict: TPDFDictionary); virtual;
    procedure CreateImageMaskEntry(ImgWidth, ImgHeight, NumImg: Integer;
      ImageDict: TPDFDictionary); virtual;
    procedure CreateInfoEntry(UseUTF16: Boolean); virtual;
    function CreateLineStyles: TPDFLineStyleDefs; virtual;
    procedure CreateMetadataEntry; virtual;
    function CreateOutlineEntry(Parent, SectNo, PageNo: Integer;
      ATitle: String): Integer; virtual;
    function CreateOutlines: Integer; virtual;
    function CreatePageEntry(Parent, PageNum: Integer): Integer; virtual;
    function CreatePagesEntry(Parent: Integer): Integer; virtual;
    procedure CreatePageStream(APage: TPDFPage; PageNum: Integer);
    function CreatePDFImages: TPDFImages; virtual;
    function CreatePDFInfos: TPDFInfos; virtual;
    // Create all kinds of things, virtual so they can be overridden to create descendents instead
    function CreatePDFPages: TPDFPages; virtual;
    procedure CreatePreferencesEntry; virtual;
    procedure CreateRefTable; virtual;
    function CreateSectionList: TPDFSectionList; virtual;
    // Returns next prevoutline
    function CreateSectionOutLine(
      const SectionIndex, OutLineRoot, ParentOutLine, NextSect,
      PrevSect: Integer): Integer; virtual;
    function CreateSectionPageOutLine(const S: TPDFSection;
      const PageOutLine, PageIndex, NewPage, ParentOutLine,
      NextOutline, PrevOutLine: Integer): Integer; virtual;
    function CreateSectionsOutLine: Integer; virtual;
    procedure CreateStdFont(EmbeddedFontName: String;
      EmbeddedFontNum: Integer); virtual;
    function CreateString(const AValue: String): TPDFString;
    procedure CreateToUnicode(const AFontNum: Integer); virtual;
    procedure CreateTp1Font(const EmbeddedFontNum: Integer); virtual;
    procedure CreateTrailer; virtual;
    procedure CreateTrailerID; virtual;
    procedure CreateTTFCIDSystemInfo; virtual;
    procedure CreateTTFDescendantFont(const EmbeddedFontNum: Integer); virtual;
    procedure CreateTTFFont(const EmbeddedFontNum: Integer); virtual;
    function CreateUTF16String(const AValue: unicodestring;
      const AFontIndex: Integer): TPDFUTF16String;
    function CreateUTF8String(const AValue: utf8string;
      const AFontIndex: Integer): TPDFUTF8String;
    function FindGlobalXRef(const AName: String): TPDFXRef;
    function GlobalXRefByName(const AName: String): TPDFXRef;
    function IndexOfGlobalXRef(const AValue: String): Integer;
    function LoadFont(AFont: TPDFFont): Boolean;
    procedure WriteObject(const AObject: Integer; const AStream: TStream);
    procedure WriteXRefTable(const AStream: TStream);
    property CurrentColor: String read FCurrentColor write FCurrentColor;
    property CurrentWidth: String read FCurrentWidth write FCurrentWidth;
    property GlobalXRefCount: Integer read GetXC;
    property GlobalXRefs[AIndex: Integer]: TPDFXRef read GetX;

  public
    constructor Create(AOwner: TComponent); override;
    function AddFont(AName: String): Integer; overload;
    function AddFont(AFontFile: String; AName: String): Integer; overload;
    function AddLineStyleDef(ALineWidth: TPDFFloat;
      AColor: TARGBColor = clBlack;
      APenStyle: TPDFPenStyle = ppsSolid): Integer;
    procedure AddOutputIntent(
      const Subtype, OutputConditionIdentifier, Info: String;
      ICCProfile: TStream);
    procedure AddPDFA1sRGBOutputIntent; virtual;
    function CreateArray: TPDFArray;
    function CreateBoolean(AValue: Boolean): TPDFBoolean;
    function CreateColor(AColor: TARGBColor; AStroke: Boolean): TPDFColor;
    function CreateDictionary: TPDFDictionary;
    // Create objects, owned by this document.
    function CreateEmbeddedFont(const APage: TPDFPage;
      AFontIndex, AFontSize: Integer): TPDFEmbeddedFont;
    function CreateEmbeddedFontSized(const APage: TPDFPage;
      AFontIndex: Integer; ASize: double): TPDFEmbeddedFont;
    function CreateImage(const ALeft, ABottom, AWidth, AHeight: TPDFFloat;
      ANumber: Integer): TPDFImage;
    function CreateInteger(AValue: Integer): TPDFInteger;
    function CreateLineStyle(APenStyle: TPDFPenStyle;
      const ALineWidth: TPDFFloat): TPDFLineStyle;
    function CreateName(AValue: String;
      const AMustEscape: Boolean = True): TPDFName;
    function CreateRectangle(const X, Y, W, H, ALineWidth: TPDFFloat;
      const AFill, AStroke: Boolean): TPDFRectangle;
    function CreateReference(AValue: Integer): TPDFReference;
    function CreateRoundedRectangle(
      const X, Y, W, H, ARadius, ALineWidth: TPDFFloat;
      const AFill, AStroke: Boolean): TPDFRoundedRectangle;
    function CreateStream(OwnsObjects: Boolean = True): TPDFStream;
    function CreateText(X, Y: TPDFFloat; AText: ansistring;
      const AFont: TPDFEmbeddedFont; const ADegrees: single;
      const AUnderline: Boolean; const AStrikethrough: Boolean): TPDFText;
      overload;
    function CreateText(X, Y: TPDFFloat; AText: utf8string;
      const AFont: TPDFEmbeddedFont; const ADegrees: single;
      const AUnderline: Boolean; const AStrikethrough: Boolean): TPDFUTF8Text;
      overload;
    function CreateText(X, Y: TPDFFloat; AText: unicodestring;
      const AFont: TPDFEmbeddedFont; const ADegrees: single;
      const AUnderline: Boolean; const AStrikethrough: Boolean): TPDFUTF16Text;
      overload;
    function CreateXRef: TPDFXRef;
    function ImageStreamOptions: TPDFImageStreamOptions;
    function IsStandardPDFFont(AFontName: String): Boolean;
    procedure Reset;
    procedure SaveToFile(const AFileName: String);
    procedure SaveToStream(const AStream: TStream); virtual;
    procedure StartDocument;
    destructor Destroy; override;
    property Catalogue: Integer read FCatalogue;
    property FontDirectory: String read FFontDirectory write FFontDirectory;
    property FontFiles: TStrings read FFontFiles write SetFontFiles;
    property Fonts: TPDFFontDefs read FFonts write SetFonts;
    property Images: TPDFImages read FImages;
    property LineCapStyle: TPDFLineCapStyle
      read FLineCapStyle write FLineCapStyle;
    property ObjectCount: Integer read FObjectCount;
    property Pages: TPDFPages read FPages;
    property Sections: TPDFSectionList read FSections;
    property Trailer: TPDFDictionary read FTrailer;

  published
    property DefaultOrientation: TPDFPaperOrientation
      read FDefaultOrientation write FDefaultOrientation;
    property DefaultPaperType: TPDFPaperType
      read FDefaultPaperType write FDefaultPaperType;
    property DefaultUnitOfMeasure: TPDFUnitOfMeasure
      read FUnitOfMeasure write FUnitOfMeasure default uomMillimeters;
    property Infos: TPDFInfos read FInfos write SetInfos;
    property LineStyles: TPDFLineStyleDefs
      read FLineStyleDefs write SetLineStyles;
    property Options: TPDFOptions read FOptions write SetOptions;
    property PageLayout: TPDFPageLayout
      read FPageLayout write FPageLayout default lSingle;
  end;


const
  CRLF = #13#10;
  PDF_VERSION = '%PDF-1.3';
  PDF_BINARY_BLOB = '%'#$C3#$A4#$C3#$BC#$C3#$B6#$C3#$9F;
  PDF_FILE_END = '%%EOF';
  PDF_MAX_GEN_NUM = 65535;
  PDF_UNICODE_HEADER = 'FEFF001B%s001B';
  PDF_LANG_STRING = 'en';
  PDF_NUMBER_MASK = '0.####';

  { Info from http://www.papersizes.org/a-sizes-all-units.htm }
  PDFPaperSizes: array[TPDFPaperType, 0..1] of Integer = (
    // Height,Width (units in pixels (or Points))
    (0, 0),          // ptCustom
    (842, 595),      // ptA4
    (595, 420),      // ptA5
    (792, 612),      // ptLetter
    (1008, 612),     // ptLegal
    (756, 522),      // ptExecutive
    (684, 297),      // ptComm10
    (540, 279),      // ptMonarch
    (624, 312),      // ptDL
    (649, 459),      // ptC5
    (709, 499)       // ptB5
    );

  PDFPaperPrintables: array[TPDFPaperType, 0..3] of Integer = (
    // Top,Left,Right,Bottom (units in pixels)
    (0, 0, 0, 0),          // ptCustom
    (10, 11, 586, 822),    // ptA4
    (10, 11, 407, 588),    // ptA5
    (13, 13, 599, 780),    // ptLetter
    (13, 13, 599, 996),    // ptLegal
    (14, 13, 508, 744),    // ptExecutive
    (13, 13, 284, 672),    // ptComm10
    (13, 13, 266, 528),    // ptMonarch
    (14, 13, 297, 611),    // ptDL
    (13, 13, 446, 637),    // ptC5
    (14, 13, 485, 696)     // ptB5
    );

  PageLayoutNames: array[TPDFPageLayout] of String =
    ('SinglePage', 'TwoColumnLeft', 'OneColumn');


// Helper procedures - made them global for unit testing purposes
procedure CompressStream(AFrom: TStream; ATo: TStream;
  ACompressLevel: TCompressionLevel = clDefault; ASkipHeader: Boolean = False);
procedure CompressString(const AFrom: String; var ATo: String);
procedure DecompressStream(AFrom: TStream; ATo: TStream);

function mmToPDF(mm: single): TPDFFloat;
function PDFTomm(APixels: TPDFFloat): single;
function cmToPDF(cm: single): TPDFFloat;
function PDFtoCM(APixels: TPDFFloat): single;
function InchesToPDF(Inches: single): TPDFFloat;
function PDFtoInches(APixels: TPDFFloat): single;

function PDFCoord(X, Y: TPDFFloat): TPDFCoord;

implementation

uses
  Math,
  md5,
  fpttf;

resourcestring
  rsErrReportFontFileMissing = 'Font File "%s" does not exist.';
  rsErrDictElementNotFound = 'Error: Dictionary element "%s" not found.';
  rsErrInvalidSectionPage = 'Error: Invalid section page index.';
  rsErrNoGlobalDict = 'Error: no global XRef named "%s".';
  rsErrInvalidPageIndex = 'Invalid page index: %d';
  rsErrInvalidAnnotIndex = 'Invalid annot index: %d';
  rsErrNoFontDefined = 'No Font was set - please use SetFont() first.';
  rsErrNoImageReader = 'Unsupported image format - no image reader available.';
  rsErrUnknownStdFont = 'Unknown standard PDF font name <%s>.';

{ Includes font metrics constant arrays for the standard PDF fonts. They are
  not used at the moment, but in future we might want to do something with
  them. }
  {$I fontmetrics_stdpdf.inc }

type
  // to get access to protected methods
  TTTFFriendClass = class(TTFFileInfo)
  end;


const
  cInchToMM = 25.4;
  cInchToCM = 2.54;
  cDefaultDPI = 72;
  // mm = (pixels * 25.4) / dpi
  // pixels = (mm * dpi) / 25.4
  // cm = ((pixels * 25.4) / dpi) / 10

  // see http://paste.lisp.org/display/1105
  BEZIER: single = 0.5522847498; // = 4/3 * (sqrt(2) - 1);

var
  PDFFormatSettings: TFormatSettings;

procedure CompressStream(AFrom: TStream; ATo: TStream;
  ACompressLevel: TCompressionLevel = clDefault; ASkipHeader: Boolean = False);
var
  c: TCompressionStream;
begin
  if AFrom.Size = 0 then
  begin
    ATo.Size := 0;
    Exit; //==>
  end;

  c := TCompressionStream.Create(ACompressLevel, ATo, ASkipHeader);
  try
    AFrom.Position := 0;
    c.CopyFrom(AFrom, AFrom.Size);
    //c.Flush; called in c.Free
  finally
    c.Free;
  end;
end;

procedure CompressString(const AFrom: String; var ATo: String);
var
  lStreamFrom: TStringStream;
  lStreamTo: TStringStream;
begin
  { TODO : Possible improvement would be to perform this compression directly on
           the string as a buffer, and not go through the stream stage. }
  lStreamFrom := TStringStream.Create(AFrom);
  try
    lStreamTo := TStringStream.Create('');
    try
      lStreamFrom.Position := 0;
      lStreamTo.Size := 0;
      CompressStream(lStreamFrom, lStreamTo);
      ATo := lStreamTo.DataString;
    finally
      lStreamTo.Free;
    end;
  finally
    lStreamFrom.Free;
  end;
end;

function FormatPDFInt(const Value: Integer; PadLen: Integer): String;
begin
  Result := IntToStr(Value);
  Dec(PadLen, Length(Result));
  if PadLen > 0 then Result := StringOfChar('0', PadLen) + Result;
end;

//Works correctly ony with Now (problem with DST depended on time)
//Is used only for CreationDate and it is usualy Now
function GetLocalTZD(ISO8601: Boolean): String;
var
  i: Integer;
  fmt: String;
begin
  if ISO8601 then fmt := '%.2d:%.2d'
  else
    fmt := '%.2d''%.2d''';
  i := GetLocalTimeOffset; //min
  if i < 0 then Result := '+'
  else if i = 0 then
  begin
    Result := 'Z';
    Exit;
  end
  else
    Result := '-';
  i := Abs(i);
  Result := Result + Format(fmt, [i div 60, i mod 60]);
end;

function DateToPdfDate(const ADate: TDateTime): String;
begin
  Result := FormatDateTime('"D:"yyyymmddhhnnss', ADate) + GetLocalTZD(False);
end;

procedure DecompressStream(AFrom: TStream; ATo: TStream);

{$IFDEF VER2_6}
{$DEFINE NOHEADERWORKADOUND}
{$ENDIF}
{$IFDEF VER3_0}
{$DEFINE NOHEADERWORKADOUND}
{$ENDIF}
const
  BufSize = 1024; // 1K
type
  TBuffer = array[0..BufSize - 1] of byte;
var
  d: TDecompressionStream;
  {$IFDEF NOHEADERWORKADOUND}
  I: integer;
  {$ENDIF}
  Count: Integer;
  Buffer: TBuffer;
begin
  if AFrom.Size = 0 then
  begin
    ATo.Size := 0;
    Exit; //==>
  end;
  FillMem(@Buffer, SizeOf(TBuffer), 0);

  AFrom.Position := 0;
  AFrom.Seek(0, soFromEnd);
  {$IFDEF NOHEADERWORKADOUND}
  // Work around a paszlib bug, FPC bugtracker 26827
  I:=0;
  AFrom.Write(I,SizeOf(I));
  AFrom.Position:=0;
  {$ENDIF}
  d := TDecompressionStream.Create(AFrom, False);
  try
    repeat
      Count := d.Read(Buffer, BufSize);
      ATo.WriteBuffer(Buffer, Count);
    until (Count < BufSize);
  finally
    d.Free;
  end;
end;

function cmToPDF(cm: single): TPDFFloat;
begin
  Result := cm * (cDefaultDPI / cInchToCM);
end;

function InchesToPDF(Inches: single): TPDFFloat;
begin
  Result := Inches * cDefaultDPI;
end;

function mmToPDF(mm: single): TPDFFloat;
begin
  Result := mm * (cDefaultDPI / cInchToMM);
end;

function PDFCoord(X, Y: TPDFFloat): TPDFCoord;
begin
  Result.X := X;
  Result.Y := Y;
end;

function PDFtoCM(APixels: TPDFFloat): single;
begin
  Result := (APixels * cInchToCM) / cDefaultDPI;
end;

function PDFtoInches(APixels: TPDFFloat): single;
begin
  Result := APixels / cDefaultDPI;
end;

function PDFTomm(APixels: TPDFFloat): single;
begin
  Result := (APixels * cInchToMM) / cDefaultDPI;
end;

function XMLEscape(const Data: String): String;
var
  iPos, i: Integer;

  procedure Encode(const AStr: String);
  begin
    Move(AStr[1], Result[iPos], Length(AStr) * SizeOf(char));
    Inc(iPos, Length(AStr));
  end;

begin
  Result := '';
  SetLength(Result, Length(Data) * 6);
  iPos := 1;
  for i := 1 to Length(Data) do case Data[i] of
      '<': Encode('&lt;');
      '>': Encode('&gt;');
      '&': Encode('&amp;');
      '"': Encode('&quot;');
      else
        Result[iPos] := Data[i];
        Inc(iPos);
    end;
  SetLength(Result, iPos - 1);
end;

{ TPDFMemoryStream }

constructor TPDFMemoryStream.Create(const ADocument: TPDFDocument;
  AStream: TStream);
begin
  FBuffer := TMemoryStream.Create;
  FBuffer.LoadFromStream(AStream);
end;

procedure TPDFMemoryStream.Write(const AStream: TStream);
begin
  FBuffer.Position := 0;
  AStream.CopyFrom(FBuffer, FBuffer.Size);
end;

destructor TPDFMemoryStream.Destroy;
begin
  FreeAndNil(FBuffer);
  inherited Destroy;
end;

{ TXMPStream }

procedure TXMPStream.Write(const AStream: TStream);

  procedure Add(const Tag, Value: String);
  begin
    WriteString('<' + Tag + '>', AStream);
    WriteString(Value, AStream);
    WriteString('</' + Tag + '>' + CRLF, AStream);
  end;

  function DateToISO8601Date(T: TDateTime): String;
  begin
    Result := FormatDateTime('yyyy-mm-dd"T"hh:nn:ss', T) + GetLocalTZD(True);
  end;

var
  i: Integer;
const
  NBSP: unicodechar = unicodechar($FEFF);
begin
  WriteString('<?xpacket begin="' + UTF8Encode(unicodestring(NBSP)) +
    '" id="W5M0MpCehiHzreSzNTczkc9d"?>' + CRLF, AStream);
  WriteString('<x:xmpmeta xmlns:x="adobe:ns:meta/">' + CRLF, AStream);
  WriteString('<rdf:RDF xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#">'
    + CRLF, AStream);

  WriteString('<rdf:Description rdf:about=""', AStream);
  WriteString(' xmlns:pdfaid="http://www.aiim.org/pdfa/ns/id/"', AStream);
  WriteString('>' + CRLF, AStream);
  //PDF/A
  Add('pdfaid:part', '1');
  Add('pdfaid:conformance', 'B');
  WriteString('</rdf:Description>' + CRLF, AStream);

  WriteString('<rdf:Description rdf:about=""', AStream);
  WriteString(' xmlns:pdf="http://ns.adobe.com/pdf/1.3/"', AStream);
  WriteString('>' + CRLF, AStream);
  Add('pdf:Producer', XMLEscape(Document.Infos.Producer));
  if Document.Infos.Keywords <> '' then
    Add('pdf:Keywords', XMLEscape(Document.Infos.Keywords));
  WriteString('</rdf:Description>' + CRLF, AStream);

  WriteString('<rdf:Description rdf:about=""', AStream);
  WriteString(' xmlns:xmp="http://ns.adobe.com/xap/1.0/"', AStream);
  WriteString('>' + CRLF, AStream);
  if Document.Infos.ApplicationName <> '' then
    Add('xmp:CreatorTool', XMLEscape(Document.Infos.ApplicationName));
  if Document.Infos.CreationDate <> 0 then
    Add('xmp:CreateDate', DateToISO8601Date(Document.Infos.CreationDate));
  WriteString('</rdf:Description>' + CRLF, AStream);

  if (Document.Infos.Title <> '') or (Document.Infos.Author <> '') then
  begin
    WriteString('<rdf:Description rdf:about=""', AStream);
    WriteString(' xmlns:dc="http://purl.org/dc/elements/1.1/"', AStream);
    WriteString('>' + CRLF, AStream);

    if Document.Infos.Title <> '' then
      Add('dc:title', '<rdf:Alt><rdf:li xml:lang="x-default">' +
        XMLEscape(Document.Infos.Title) + '</rdf:li></rdf:Alt>');
    if Document.Infos.Author <> '' then
      Add('dc:creator', '<rdf:Seq><rdf:li>' + XMLEscape(Document.Infos.Author) +
        '</rdf:li></rdf:Seq>');
    WriteString('</rdf:Description>' + CRLF, AStream);
  end;

  WriteString('</rdf:RDF>' + CRLF, AStream);
  WriteString('</x:xmpmeta>' + CRLF, AStream);

  //Recomended whitespace padding for inplace editing
  for i := 1 to 21 do WriteString(
      '                                                                                                   '
      + CRLF, AStream);
  WriteString('<?xpacket end="w"?>', AStream);
end;

{ TPDFRawHexString }

constructor TPDFRawHexString.Create(const ADocument: TPDFDocument;
  const AValue: String);
begin
  inherited Create(ADocument);
  FValue := AValue;
end;

procedure TPDFRawHexString.Write(const AStream: TStream);
begin
  WriteString('<' + FValue + '>', AStream);
end;

{ TPDFMatrix }

function TPDFMatrix.ReverseTransform(APoint: TPDFCoord): TPDFCoord;
begin
  Result.X := (APoint.X - _20) / _00;
  Result.Y := (APoint.Y - _21) / _11;
end;

procedure TPDFMatrix.SetXScalation(const AValue: TPDFFloat);
begin
  _00 := AValue;
end;

procedure TPDFMatrix.SetXTranslation(const AValue: TPDFFloat);
begin
  _20 := AValue;
end;

procedure TPDFMatrix.SetYScalation(const AValue: TPDFFloat);
begin
  _11 := AValue;
end;

procedure TPDFMatrix.SetYTranslation(const AValue: TPDFFloat);
begin
  _21 := AValue;
end;

function TPDFMatrix.Transform(APoint: TPDFCoord): TPDFCoord;
begin
  Result.X := _00 * APoint.X + _20;
  Result.Y := _11 * APoint.Y + _21;
end;

function TPDFMatrix.Transform(X, Y: TPDFFloat): TPDFCoord;
begin
  Result.X := _00 * X + _20;
  Result.Y := _11 * Y + _21;
end;

{ TPDFFont }

constructor TPDFFont.Create(ACollection: TCollection);
begin
  inherited Create(ACollection);
  FSubsetFont := nil;
end;

procedure TPDFFont.AddTextToMappingList(const AText: unicodestring);
var
  i: Integer;
  c: uint16; // Unicode codepoint
  gid: uint16;
begin
  if AText = '' then Exit;
  for i := 1 to Length(AText) do
  begin
    c := uint16(AText[i]);
    gid := FTrueTypeFile.GetGlyphIndex(c);
    FTextMappingList.Add(c, gid);
  end;
end;

procedure TPDFFont.GenerateSubsetFont;
var
  F: TFontSubsetter;
  {$ifdef gdebug}
  fs: TFileStream;
  {$endif}
begin
  if Assigned(FSubsetFont) then FreeAndNil(FSubsetFont);
  F := TFontSubsetter.Create(FTrueTypeFile, FTextMappingList);
  try
    FSubsetFont := TMemoryStream.Create;
    F.SaveToStream(FSubsetFont);
    {$ifdef gdebug}
    fs := TFileStream.Create(FTrueTypeFile.PostScriptName + '-subset.ttf', fmCreate);
    FSubSetFont.Position := 0;
    TMemoryStream(FSubsetFont).SaveToStream(fs);
    fs.Free;
    {$endif}
  finally
    F.Free;
  end;
end;

function TPDFFont.GetGlyphIndices(const AText: unicodestring): ansistring;
var
  i: Integer;
  c: word;
  n: Integer;
begin
  Result := '';
  if Length(AText) = 0 then Exit;
  for i := 1 to Length(AText) do
  begin
    c := word(AText[i]);
    for n := 0 to FTextMappingList.Count - 1 do
    begin
      if FTextMappingList[n].CharID = c then
      begin
        Result := Result + IntToHex(FTextMappingList[n].GlyphID, 4);
        break;
      end;
    end;
  end;
end;

procedure TPDFFont.PrepareTextMapping;
begin
  if FFontFilename <> '' then
  begin
    // only create objects when needed
    FTextMappingList := TTextMappingList.Create;
    FTrueTypeFile := TTFFileInfo.Create;
    FTrueTypeFile.LoadFromFile(FFontFilename);
    FTrueTypeFile.PrepareFontDefinition('cp1252', True);
  end;
end;

procedure TPDFFont.SetFontFilename(AValue: String);
begin
  if FFontFilename = AValue then Exit;
  FFontFilename := AValue;
  PrepareTextMapping;
end;

destructor TPDFFont.Destroy;
begin
  FTextMappingList.Free;
  FTrueTypeFile.Free;
  FSubsetFont.Free;
  inherited Destroy;
end;

{ TPDFTrueTypeCharWidths }

constructor TPDFTrueTypeCharWidths.Create(const ADocument: TPDFDocument;
  const AEmbeddedFontNum: Integer);
begin
  inherited Create(ADocument);
  FEmbeddedFontNum := AEmbeddedFontNum;
end;

// TODO: (optional improvement) CID -> Unicode mappings, use ranges to generate a smaller CMap
//       See pdfbox's writeTo() method in ToUnicodeWriter.java
procedure TPDFTrueTypeCharWidths.Write(const AStream: TStream);
var
  i: Integer;
  S: String;
  lst: TTextMappingList;
  lFont: TTFFileInfo;
  lWidthIndex: Integer;
begin
  S := '';
  lst := Document.Fonts[EmbeddedFontNum].TextMapping;
  lst.Sort;
  lFont := Document.Fonts[EmbeddedFontNum].FTrueTypeFile;

  {$IFDEF gdebug}
  System.WriteLn('****** isFixedPitch = ', BoolToStr(lFont.PostScript.isFixedPitch > 0, True));
  System.WriteLn('****** Head.UnitsPerEm := ', lFont.Head.UnitsPerEm );
  System.WriteLn('****** HHead.numberOfHMetrics := ', lFont.HHead.numberOfHMetrics );
  {$ENDIF}

  { NOTE: Monospaced fonts may not have a width for every glyph
          the last one is for subsequent glyphs.  }
  for i := 0 to lst.Count - 1 do
  begin
    if lst[i].GlyphID < lFont.HHead.numberOfHMetrics then
      lWidthIndex := lst[i].GlyphID
    else
      lWidthIndex := lFont.HHead.numberOfHMetrics - 1;
    S := S + Format(' %d [%d]', [lst[i].GlyphID,
      TTTFFriendClass(lFont).ToNatural(
      lFont.Widths[lWidthIndex].AdvanceWidth)]);
  end;

  WriteString(S, AStream);
end;

{ TPDFMoveTo }

constructor TPDFMoveTo.Create(const ADocument: TPDFDocument;
  const AX, AY: TPDFFloat);
begin
  inherited Create(ADocument);
  FPos.X := AX;
  FPos.Y := AY;
end;

constructor TPDFMoveTo.Create(const ADocument: TPDFDocument;
  const APos: TPDFCoord);
begin
  inherited Create(ADocument);
  FPos := APos;
end;

class function TPDFMoveTo.Command(APos: TPDFCoord): String;
begin
  Result := Command(APos.X, APos.Y);
end;

class function TPDFMoveTo.Command(AX, AY: TPDFFloat): String;
begin
  Result := FloatStr(AX) + ' ' + FloatStr(AY) + ' m' + CRLF;
end;

procedure TPDFMoveTo.Write(const AStream: TStream);
begin
  WriteString(Command(FPos), AStream);
end;

{ TPDFResetPath }

class function TPDFResetPath.Command: String;
begin
  Result := 'n' + CRLF;
end;

procedure TPDFResetPath.Write(const AStream: TStream);
begin
  WriteString(Command, AStream);
end;

{ TPDFClosePath }

class function TPDFClosePath.Command: String;
begin
  Result := 'h' + CRLF;
end;

procedure TPDFClosePath.Write(const AStream: TStream);
begin
  WriteString(Command, AStream);
end;

{ TPDFStrokePath }

class function TPDFStrokePath.Command: String;
begin
  Result := 'S' + CRLF;
end;

procedure TPDFStrokePath.Write(const AStream: TStream);
begin
  WriteString(Command, AStream);
end;

{ TPDFClipPath }

class function TPDFClipPath.Command: String;
begin
  Result := 'W n' + CRLF;
end;

procedure TPDFClipPath.Write(const AStream: TStream);
begin
  WriteString(Command, AStream);
end;


{ TPDFPushGraphicsStack }

class function TPDFPushGraphicsStack.Command: String;
begin
  Result := 'q' + CRLF;
end;

procedure TPDFPushGraphicsStack.Write(const AStream: TStream);
begin
  WriteString(Command, AStream);
end;

{ TPDFPopGraphicsStack }

class function TPDFPopGraphicsStack.Command: String;
begin
  Result := 'Q' + CRLF;
end;

procedure TPDFPopGraphicsStack.Write(const AStream: TStream);
begin
  WriteString(Command, AStream);
  // disable cache
  Self.Document.CurrentWidth := '';
  Self.Document.CurrentColor := '';
end;

{ TPDFEllipse }

constructor TPDFEllipse.Create(const ADocument: TPDFDocument;
  const APosX, APosY, AWidth, AHeight, ALineWidth: TPDFFloat;
  const AFill: Boolean; AStroke: Boolean);
begin
  inherited Create(ADocument);
  FLineWidth := ALineWidth;
  FCenter.X := APosX;
  FCenter.Y := APosY;
  FDimensions.X := AWidth;
  FDimensions.Y := AHeight;
  FFill := AFill;
  FStroke := AStroke;
end;

procedure TPDFEllipse.Write(const AStream: TStream);
var
  X, Y, W2, H2, WS, HS: TPDFFloat;
begin
  if FStroke then SetWidth(FLineWidth, AStream);

  X := FCenter.X;
  Y := FCenter.Y;
  W2 := FDimensions.X / 2;
  H2 := FDimensions.Y / 2;
  WS := W2 * BEZIER;
  HS := H2 * BEZIER;
  // Starting point
  WriteString(TPDFMoveTo.Command(X, Y + H2), AStream);
  WriteString(TPDFCurveC.Command(X, Y + H2 - HS, X + W2 - WS,
    Y, X + W2, Y), AStream);
  WriteString(TPDFCurveC.Command(X + W2 + WS, Y, X + W2 * 2,
    Y + H2 - HS, X + W2 * 2, Y + H2), AStream);
  WriteString(TPDFCurveC.Command(X + W2 * 2, Y + H2 + HS, X +
    W2 + WS, Y + H2 * 2, X + W2, Y + H2 * 2), AStream);
  WriteString(TPDFCurveC.Command(X + W2 - WS, Y + H2 * 2, X,
    Y + H2 + HS, X, Y + H2), AStream);

  if FStroke and FFill then WriteString('b' + CRLF, AStream)
  else if FFill then WriteString('f' + CRLF, AStream)
  else if FStroke then WriteString('S' + CRLF, AStream);
  (*
  // should we default to this if no stroking or filling is required?
  else
    WriteString('n'+CRLF, AStream); // see PDF 1.3 Specification document on page 152
  *)
end;

{ TPDFCurveY }

constructor TPDFCurveY.Create(const ADocument: TPDFDocument;
  const x1, y1, X3, Y3, AWidth: TPDFFloat; AStroke: Boolean);
begin
  inherited Create(ADocument);
  FP1.X := x1;
  FP1.Y := y1;
  FP3.X := X3;
  FP3.Y := Y3;
  FWidth := AWidth;
  FStroke := AStroke;
end;

constructor TPDFCurveY.Create(const ADocument: TPDFDocument;
  const AP1, AP3: TPDFCoord; AWidth: TPDFFloat; AStroke: Boolean);
begin
  inherited Create(ADocument);
  FP1 := AP1;
  FP3 := AP3;
  FWidth := AWidth;
  FStroke := AStroke;
end;

procedure TPDFCurveY.Write(const AStream: TStream);
begin
  if FStroke then SetWidth(FWidth, AStream);
  WriteString(FloatStr(FP1.X) + ' ' + FloatStr(FP1.Y) + ' ' +
    FloatStr(FP3.X) + ' ' + FloatStr(FP3.Y) + ' y' + CRLF, AStream);
  if FStroke then WriteString('S' + CRLF, AStream);
end;


{ TPDFCurveV }

constructor TPDFCurveV.Create(const ADocument: TPDFDocument;
  const X2, Y2, X3, Y3, AWidth: TPDFFloat; AStroke: Boolean = True);
begin
  inherited Create(ADocument);
  FP2.X := X2;
  FP2.Y := Y2;
  FP3.X := X3;
  FP3.Y := Y3;
  FWidth := AWidth;
  FStroke := AStroke;
end;

constructor TPDFCurveV.Create(const ADocument: TPDFDocument;
  const AP2, AP3: TPDFCoord; AWidth: TPDFFloat; AStroke: Boolean = True);
begin
  inherited Create(ADocument);
  FP2 := AP2;
  FP3 := AP3;
  FWidth := AWidth;
  FStroke := AStroke;
end;

procedure TPDFCurveV.Write(const AStream: TStream);
begin
  if FStroke then SetWidth(FWidth, AStream);
  WriteString(FloatStr(FP2.X) + ' ' + FloatStr(FP2.Y) + ' ' +
    FloatStr(FP3.X) + ' ' + FloatStr(FP3.Y) + ' v' + CRLF, AStream);
  if FStroke then WriteString('S' + CRLF, AStream);
end;

{ TPDFCurveC }

constructor TPDFCurveC.Create(const ADocument: TPDFDocument;
  const xCtrl1, yCtrl1, xCtrl2, yCtrl2, xTo, yTo, AWidth: TPDFFloat;
  AStroke: Boolean);
begin
  inherited Create(ADocument);
  FCtrl1.X := xCtrl1;
  FCtrl1.Y := yCtrl1;
  FCtrl2.X := xCtrl2;
  FCtrl2.Y := yCtrl2;
  FTo.X := xTo;
  FTo.Y := yTo;
  FWidth := AWidth;
  FStroke := AStroke;
end;

constructor TPDFCurveC.Create(const ADocument: TPDFDocument;
  const ACtrl1, ACtrl2, ATo3: TPDFCoord; AWidth: TPDFFloat; AStroke: Boolean);
begin
  inherited Create(ADocument);
  FCtrl1 := ACtrl1;
  FCtrl2 := ACtrl2;
  FTo := ATo3;
  FWidth := AWidth;
  FStroke := AStroke;
end;

class function TPDFCurveC.Command(
  const xCtrl1, yCtrl1, xCtrl2, yCtrl2, xTo, yTo: TPDFFloat): String;
begin
  Result := FloatStr(xCtrl1) + ' ' + FloatStr(yCtrl1) + ' ' +
    FloatStr(xCtrl2) + ' ' + FloatStr(yCtrl2) + ' ' +
    FloatStr(xTo) + ' ' + FloatStr(yTo) + ' c' + CRLF;
end;

class function TPDFCurveC.Command(
  const ACtrl1, ACtrl2, ATo3: TPDFCoord): String;
begin
  Result := Command(ACtrl1.X, ACtrl1.Y, ACtrl2.X, ACtrl2.Y, ATo3.X, ATo3.Y);
end;

procedure TPDFCurveC.Write(const AStream: TStream);
begin
  if FStroke then SetWidth(FWidth, AStream);
  WriteString(Command(FCtrl1, FCtrl2, FTo), AStream);
  if FStroke then WriteString('S' + CRLF, AStream);
end;

{ TPDFLineStyleDef }

procedure TPDFLineStyleDef.Assign(Source: TPersistent);
var
  L: TPDFLineStyleDef;
begin
  if Source is TPDFLineStyleDef then
  begin
    L := Source as TPDFLineStyleDef;
    LineWidth := L.LineWidth;
    Color := L.Color;
    PenStyle := L.PenStyle;
  end
  else
    inherited;
end;


{ TPDFLineStyleDefs }

function TPDFLineStyleDefs.AddLineStyleDef: TPDFLineStyleDef;
begin
  Result := Add as TPDFLineStyleDef;
end;

function TPDFLineStyleDefs.GetI(AIndex: Integer): TPDFLineStyleDef;
begin
  Result := TPDFLineStyleDef(Items[AIndex]);
end;

{ TPDFPages }

constructor TPDFPages.Create(const ADocument: TPDFDocument);
begin
  inherited Create(ADocument);
  FPageClass := TPDFPage;
end;

procedure TPDFPages.Add(APage: TPDFPage);
begin
  if (FList = nil) then FList := TFPObjectList.Create;
  FList.Add(APage);
end;

function TPDFPages.AddPage: TPDFPage;
begin
  if (FList = nil) then FList := TFPObjectList.Create;
  Result := PageClass.Create(Document);
  FList.Add(Result);
end;

function TPDFPages.GetP(AIndex: Integer): TPDFPage;
begin
  if Assigned(FList) then Result := TPDFPage(FList[AIndex])
  else
    raise EListError.CreateFmt(rsErrInvalidPageIndex, [AIndex]);
end;

function TPDFPages.GetPageCount: Integer;
begin
  Result := FList.Count;
end;

destructor TPDFPages.Destroy;
begin
  FreeAndNil(FList);
  inherited Destroy;
end;

{ TPDFAnnot }

constructor TPDFAnnot.Create(const ADocument: TPDFDocument);
begin
  inherited Create(ADocument);
end;

constructor TPDFAnnot.Create(const ADocument: TPDFDocument;
  const ALeft, ABottom, AWidth, AHeight: TPDFFloat; const AURI: String;
  const ABorder: Boolean);
begin
  Create(ADocument);
  FLeft := ALeft;
  FBottom := ABottom;
  FWidth := AWidth;
  FHeight := AHeight;
  FURI := AURI;
  FBorder := ABorder;
end;

{ TPDFAnnotList }

procedure TPDFAnnotList.Add(AAnnot: TPDFAnnot);
begin
  CheckList;
  FList.Add(AAnnot);
end;

function TPDFAnnotList.AddAnnot: TPDFAnnot;
begin
  CheckList;
  Result := TPDFAnnot.Create(Document);
  FList.Add(Result);
end;

procedure TPDFAnnotList.CheckList;
begin
  if (FList = nil) then FList := TFPObjectList.Create;
end;

function TPDFAnnotList.Count: Integer;
begin
  if Assigned(FList) then Result := FList.Count
  else
    Result := 0;
end;

function TPDFAnnotList.GetAnnot(AIndex: Integer): TPDFAnnot;
begin
  if Assigned(FList) then Result := TPDFAnnot(FList[AIndex])
  else
    raise EListError.CreateFmt(rsErrInvalidAnnotIndex, [AIndex]);
end;

destructor TPDFAnnotList.Destroy;
begin
  FreeAndNil(FList);
  inherited Destroy;
end;


{ TPDFPage }

constructor TPDFPage.Create(const ADocument: TPDFDocument);
begin
  inherited Create(ADocument);
  FLastFont := nil;
  FLastFontColor := clBlack;
  FPaperType := ptA4;
  FUnitOfMeasure := uomMillimeters;
  CalcPaperSize;
  if Assigned(ADocument) then
  begin
    PaperType := ADocument.DefaultPaperType;
    Orientation := ADocument.DefaultOrientation;
    FUnitOfMeasure := ADocument.DefaultUnitOfMeasure;
  end;

  FMatrix._00 := 1;
  FMatrix._20 := 0;
  AdjustMatrix;

  FAnnots := CreateAnnotList;
end;

procedure TPDFPage.AddExternalLink(
  const APosX, APosY, AWidth, AHeight: TPDFFloat; const AURI: String;
  ABorder: Boolean);
var
  an: TPDFAnnot;
  P1, p2: TPDFCoord;
begin
  P1 := Matrix.Transform(APosX, APosY);
  DoUnitConversion(P1);
  p2.X := AWidth;
  p2.Y := AHeight;
  DoUnitConversion(p2);
  an := TPDFAnnot.Create(Document, P1.X, P1.Y, p2.X, p2.Y, AURI, ABorder);
  Annots.Add(an);
end;

procedure TPDFPage.AddObject(AObject: TPDFObject);
begin
  if FObjects = nil then FObjects := TObjectList.Create;
  FObjects.Add(AObject);
end;

procedure TPDFPage.AddTextToLookupLists(AText: utf8string);
var
  str: unicodestring;
begin
  if AText = '' then Exit;
  str := UTF8Decode(AText);
  Document.Fonts[FLastFont.FontIndex].AddTextToMappingList(str);
end;

procedure TPDFPage.AdjustMatrix;
begin
  if poPageOriginAtTop in Document.Options then
  begin
    FMatrix._11 := -1;
    FMatrix._21 := GetPaperHeight;
  end
  else
  begin
    FMatrix._11 := 1;
    FMatrix._21 := 0;
  end;
end;

procedure TPDFPage.CalcPaperSize;
var
  PP: TPDFPaper;
  O1, O2: Integer;
begin
  if PaperType = ptCustom then Exit;
  O1 := 0;
  O2 := 1;
  if Orientation = ppoLandscape then
  begin
    O1 := 1;
    O2 := 0;
  end;
  PP.H := PDFPaperSizes[PaperType][O1];
  PP.W := PDFPaperSizes[PaperType][O2];
  PP.Printable.T := PDFPaperPrintables[PaperType][O1];
  PP.Printable.L := PDFPaperPrintables[PaperType][O2];
  PP.Printable.R := PDFPaperPrintables[PaperType][2 + O1];
  PP.Printable.B := PDFPaperPrintables[PaperType][2 + O2];
  Paper := PP;
end;

procedure TPDFPage.ClipPath;
begin
  AddObject(TPDFClipPath.Create(Document));
end;

procedure TPDFPage.ClosePath;
begin
  AddObject(TPDFClosePath.Create(Document));
end;

procedure TPDFPage.ClosePathStroke;
begin
  AddObject(TPDFFreeFormString.Create(Document, 's' + CRLF));
end;

function TPDFPage.CreateAnnotList: TPDFAnnotList;
begin
  Result := TPDFAnnotList.Create(Document);
end;

procedure TPDFPage.CreateStdFontText(X, Y: TPDFFloat;
  AText: ansistring; const AFont: TPDFEmbeddedFont; const ADegrees: single;
  const AUnderline: Boolean; const AStrikethrough: Boolean);
var
  T: TPDFText;
begin
  T := Document.CreateText(X, Y, AText, AFont, ADegrees, AUnderline,
    AStrikethrough);
  AddObject(T);
end;

procedure TPDFPage.CreateTTFFontText(X, Y: TPDFFloat;
  AText: utf8string; const AFont: TPDFEmbeddedFont; const ADegrees: single;
  const AUnderline: Boolean; const AStrikethrough: Boolean);
var
  T: TPDFUTF8Text;
begin
  AddTextToLookupLists(AText);
  T := Document.CreateText(X, Y, AText, AFont, ADegrees, AUnderline,
    AStrikethrough);
  AddObject(T);
end;

procedure TPDFPage.CubicCurveTo(
  const xCtrl1, yCtrl1, xCtrl2, yCtrl2, xTo, yTo, ALineWidth: TPDFFloat;
  AStroke: Boolean);
var
  P1, p2, p3: TPDFCoord;
begin
  P1 := Matrix.Transform(xCtrl1, yCtrl1);
  DoUnitConversion(P1);
  p2 := Matrix.Transform(xCtrl2, yCtrl2);
  DoUnitConversion(p2);
  p3 := Matrix.Transform(xTo, yTo);
  DoUnitConversion(p3);
  AddObject(TPDFCurveC.Create(Document, P1.X, P1.Y, p2.X, p2.Y,
    p3.X, p3.Y, ALineWidth, AStroke));
end;

procedure TPDFPage.CubicCurveTo(ACtrl1, ACtrl2, ATo: TPDFCoord;
  const ALineWidth: TPDFFloat; AStroke: Boolean);
begin
  CubicCurveTo(ACtrl1.X, ACtrl1.Y, ACtrl2.X, ACtrl2.Y, ATo.X,
    ATo.Y, ALineWidth, AStroke);
end;

procedure TPDFPage.CubicCurveToV(xCtrl2, yCtrl2, xTo, yTo: TPDFFloat;
  const ALineWidth: TPDFFloat; AStroke: Boolean);
var
  p2, p3: TPDFCoord;
begin
  p2 := Matrix.Transform(xCtrl2, yCtrl2);
  DoUnitConversion(p2);
  p3 := Matrix.Transform(xTo, yTo);
  DoUnitConversion(p3);
  AddObject(TPDFCurveV.Create(Document, p2.X, p2.Y, p3.X, p3.Y,
    ALineWidth, AStroke));
end;

procedure TPDFPage.CubicCurveToV(ACtrl2, ATo: TPDFCoord;
  const ALineWidth: TPDFFloat; AStroke: Boolean);
begin
  CubicCurveToV(ACtrl2.X, ACtrl2.Y, ATo.X, ATo.Y, ALineWidth, AStroke);
end;

procedure TPDFPage.CubicCurveToY(xCtrl1, yCtrl1, xTo, yTo: TPDFFloat;
  const ALineWidth: TPDFFloat; AStroke: Boolean);
var
  P1, p3: TPDFCoord;
begin
  P1 := Matrix.Transform(xCtrl1, yCtrl1);
  DoUnitConversion(P1);
  p3 := Matrix.Transform(xTo, yTo);
  DoUnitConversion(p3);
  AddObject(TPDFCurveY.Create(Document, P1.X, P1.Y, p3.X, p3.Y,
    ALineWidth, AStroke));
end;

procedure TPDFPage.CubicCurveToY(ACtrl1, ATo: TPDFCoord;
  const ALineWidth: TPDFFloat; AStroke: Boolean);
begin
  CubicCurveToY(ACtrl1.X, ACtrl1.Y, ATo.X, ATo.Y, ALineWidth, AStroke);
end;

procedure TPDFPage.DoUnitConversion(var APoint: TPDFCoord);
begin
  case FUnitOfMeasure of
    uomMillimeters:
    begin
      APoint.X := mmToPDF(APoint.X);
      APoint.Y := mmToPDF(APoint.Y);
    end;
    uomCentimeters:
    begin
      APoint.X := cmToPDF(APoint.X);
      APoint.Y := cmToPDF(APoint.Y);
    end;
    uomInches:
    begin
      APoint.X := InchesToPDF(APoint.X);
      APoint.Y := InchesToPDF(APoint.Y);
    end;
    else
      ;  { already in PDF units }
  end;
end;

procedure TPDFPage.DrawEllipse(
  const APosX, APosY, AWidth, AHeight, ALineWidth: TPDFFloat;
  const AFill: Boolean; AStroke: Boolean; const ADegrees: single);
var
  P1, p2: TPDFCoord;
  t1, t2, t3: String;
  rad: single;
begin
  P1 := Matrix.Transform(APosX, APosY);
  DoUnitConversion(P1);
  p2.X := AWidth;
  p2.Y := AHeight;
  DoUnitConversion(p2);

  if ADegrees <> 0.0 then
  begin
    rad := DegToRad(-ADegrees);
    t1 := FormatFloat(PDF_NUMBER_MASK, Cos(rad), PDFFormatSettings);
    t2 := FormatFloat(PDF_NUMBER_MASK, -Sin(rad), PDFFormatSettings);
    t3 := FormatFloat(PDF_NUMBER_MASK, Sin(rad), PDFFormatSettings);
    AddObject(TPDFPushGraphicsStack.Create(Document));
    // PDF v1.3 page 132 & 143
    AddObject(TPDFFreeFormString.Create(Document,
      Format('%s %s %s %s %.4f %.4f cm', [t1, t2, t3, t1, P1.X, P1.Y],
      PDFFormatSettings) + CRLF));
    // co-ordinates are now based on the newly transformed matrix co-ordinates.
    AddObject(TPDFEllipse.Create(Document, 0, 0, p2.X, p2.Y,
      ALineWidth, AFill, AStroke));
  end
  else
    AddObject(TPDFEllipse.Create(Document, P1.X, P1.Y, p2.X,
      p2.Y, ALineWidth, AFill, AStroke));

  if ADegrees <> 0.0 then AddObject(TPDFPopGraphicsStack.Create(Document));
end;

procedure TPDFPage.DrawEllipse(const APos: TPDFCoord;
  const AWidth, AHeight, ALineWidth: TPDFFloat; const AFill: Boolean;
  AStroke: Boolean; const ADegrees: single);
begin
  DrawEllipse(APos.X, APos.Y, AWidth, AHeight, ALineWidth, AFill,
    AStroke, ADegrees);
end;

procedure TPDFPage.DrawImage(const X, Y: TPDFFloat;
  const AWidth, AHeight: TPDFFloat; const ANumber: Integer;
  const ADegrees: single);
var
  P1, p2: TPDFCoord;
  t1, t2, t3: String;
  rad: single;
begin
  P1 := Matrix.Transform(X, Y);
  DoUnitConversion(P1);
  p2.X := AWidth;
  p2.Y := AHeight;
  DoUnitConversion(p2);

  if ADegrees <> 0.0 then
  begin
    rad := DegToRad(-ADegrees);
    t1 := FormatFloat(PDF_NUMBER_MASK, Cos(rad), PDFFormatSettings);
    t2 := FormatFloat(PDF_NUMBER_MASK, -Sin(rad), PDFFormatSettings);
    t3 := FormatFloat(PDF_NUMBER_MASK, Sin(rad), PDFFormatSettings);
    AddObject(TPDFPushGraphicsStack.Create(Document));
    // PDF v1.3 page 132 & 143
    AddObject(TPDFFreeFormString.Create(Document,
      Format('%s %s %s %s %.4f %.4f cm', [t1, t2, t3, t1, P1.X, P1.Y],
      PDFFormatSettings) + CRLF));
    // co-ordinates are now based on the newly transformed matrix co-ordinates.
    AddObject(Document.CreateImage(0, 0, p2.X, p2.Y, ANumber));
  end
  else
    AddObject(Document.CreateImage(P1.X, P1.Y, p2.X, p2.Y, ANumber));

  if ADegrees <> 0.0 then AddObject(TPDFPopGraphicsStack.Create(Document));
end;

procedure TPDFPage.DrawImage(const APos: TPDFCoord;
  const AWidth, AHeight: TPDFFloat; const ANumber: Integer;
  const ADegrees: single);
begin
  DrawImage(APos.X, APos.Y, AWidth, AHeight, ANumber, ADegrees);
end;

procedure TPDFPage.DrawImageRawSize(const X, Y: TPDFFloat;
  const APixelWidth, APixelHeight, ANumber: Integer; const ADegrees: single);
var
  P1: TPDFCoord;
  t1, t2, t3: String;
  rad: single;
begin
  P1 := Matrix.Transform(X, Y);
  DoUnitConversion(P1);
  if ADegrees <> 0.0 then
  begin
    rad := DegToRad(-ADegrees);
    t1 := FormatFloat(PDF_NUMBER_MASK, Cos(rad), PDFFormatSettings);
    t2 := FormatFloat(PDF_NUMBER_MASK, -Sin(rad), PDFFormatSettings);
    t3 := FormatFloat(PDF_NUMBER_MASK, Sin(rad), PDFFormatSettings);
    AddObject(TPDFPushGraphicsStack.Create(Document));
    // PDF v1.3 page 132 & 143
    AddObject(TPDFFreeFormString.Create(Document,
      Format('%s %s %s %s %.4f %.4f cm', [t1, t2, t3, t1, P1.X, P1.Y],
      PDFFormatSettings) + CRLF));
    // co-ordinates are now based on the newly transformed matrix co-ordinates.
    AddObject(Document.CreateImage(0, 0, APixelWidth, APixelHeight, ANumber));
  end
  else
    AddObject(Document.CreateImage(P1.X, P1.Y, APixelWidth,
      APixelHeight, ANumber));

  if ADegrees <> 0.0 then AddObject(TPDFPopGraphicsStack.Create(Document));
end;

procedure TPDFPage.DrawImageRawSize(const APos: TPDFCoord;
  const APixelWidth, APixelHeight, ANumber: Integer; const ADegrees: single);
begin
  DrawImage(APos.X, APos.Y, APixelWidth, APixelHeight, ANumber, ADegrees);
end;

procedure TPDFPage.DrawLine(x1, y1, X2, Y2, ALineWidth: TPDFFloat;
  const AStroke: Boolean = True);
var
  L: TPDFLineSegment;
  P1, p2: TPDFCoord;
begin
  P1 := Matrix.Transform(x1, y1);
  p2 := Matrix.Transform(X2, Y2);
  DoUnitConversion(P1);
  DoUnitConversion(p2);
  L := TPDFLineSegment.Create(Document, ALineWidth, P1.X, P1.Y,
    p2.X, p2.Y, AStroke);
  AddObject(L);
end;

procedure TPDFPage.DrawLine(APos1, APos2: TPDFCoord;
  ALineWidth: TPDFFloat; const AStroke: Boolean);
begin
  DrawLine(APos1.X, APos1.Y, APos2.X, APos2.Y, ALineWidth, AStroke);
end;

procedure TPDFPage.DrawLineStyle(x1, y1, X2, Y2: TPDFFloat; AStyle: Integer);
var
  S: TPDFLineStyleDef;
begin
  S := Document.LineStyles[AStyle];
  SetLineStyle(S);
  DrawLine(x1, y1, X2, Y2, S.LineWidth);
end;

procedure TPDFPage.DrawLineStyle(APos1, APos2: TPDFCoord; AStyle: Integer);
begin
  DrawLineStyle(APos1.X, APos1.Y, APos2.X, APos2.Y, AStyle);
end;

procedure TPDFPage.DrawPolygon(const APoints: array of TPDFCoord;
  const ALineWidth: TPDFFloat);
begin
  DrawPolyLine(APoints, ALineWidth);
  ClosePath;
end;

procedure TPDFPage.DrawPolyLine(const APoints: array of TPDFCoord;
  const ALineWidth: TPDFFloat);
var
  i: Integer;
begin
  if Length(APoints) < 2 then Exit;
  { not enough points to draw a line. Should this raise an exception? }
  MoveTo(APoints[0].X, APoints[0].Y);
  for i := Low(APoints) + 1 to High(APoints) do
    DrawLine(APoints[i - 1].X, APoints[i - 1].Y, APoints[i].X,
      APoints[i].Y, ALineWidth, False);
end;

procedure TPDFPage.DrawRect(const X, Y, W, H, ALineWidth: TPDFFloat;
  const AFill, AStroke: Boolean; const ADegrees: single);
var
  R: TPDFRectangle;
  P1, p2: TPDFCoord;
  t1, t2, t3: String;
  rad: single;
begin
  P1 := Matrix.Transform(X, Y);
  DoUnitConversion(P1);
  p2.X := W;
  p2.Y := H;
  DoUnitConversion(p2);

  if ADegrees <> 0.0 then
  begin
    rad := DegToRad(-ADegrees);
    t1 := FormatFloat(PDF_NUMBER_MASK, Cos(rad), PDFFormatSettings);
    t2 := FormatFloat(PDF_NUMBER_MASK, -Sin(rad), PDFFormatSettings);
    t3 := FormatFloat(PDF_NUMBER_MASK, Sin(rad), PDFFormatSettings);
    AddObject(TPDFPushGraphicsStack.Create(Document));
    // PDF v1.3 page 132 & 143
    AddObject(TPDFFreeFormString.Create(Document,
      Format('%s %s %s %s %.4f %.4f cm', [t1, t2, t3, t1, P1.X, P1.Y],
      PDFFormatSettings) + CRLF));
    // co-ordinates are now based on the newly transformed matrix co-ordinates.
    R := Document.CreateRectangle(0, 0, p2.X, p2.Y, ALineWidth,
      AFill, AStroke);
  end
  else
    R := Document.CreateRectangle(P1.X, P1.Y, p2.X, p2.Y,
      ALineWidth, AFill, AStroke);

  AddObject(R);

  if ADegrees <> 0.0 then AddObject(TPDFPopGraphicsStack.Create(Document));
end;

procedure TPDFPage.DrawRect(const APos: TPDFCoord;
  const W, H, ALineWidth: TPDFFloat; const AFill, AStroke: Boolean;
  const ADegrees: single);
begin
  DrawRect(APos.X, APos.Y, W, H, ALineWidth, AFill, AStroke, ADegrees);
end;

procedure TPDFPage.DrawRoundedRect(
  const X, Y, W, H, ARadius, ALineWidth: TPDFFloat;
  const AFill, AStroke: Boolean; const ADegrees: single);
var
  R: TPDFRoundedRectangle;
  P1, p2, p3: TPDFCoord;
  t1, t2, t3: String;
  rad: single;
begin
  P1 := Matrix.Transform(X, Y);
  DoUnitConversion(P1);
  p2.X := W;
  p2.Y := H;
  DoUnitConversion(p2);
  p3.X := ARadius;
  p3.Y := 0;
  DoUnitConversion(p3);
  if ADegrees <> 0.0 then
  begin
    rad := DegToRad(-ADegrees);
    t1 := FormatFloat(PDF_NUMBER_MASK, Cos(rad), PDFFormatSettings);
    t2 := FormatFloat(PDF_NUMBER_MASK, -Sin(rad), PDFFormatSettings);
    t3 := FormatFloat(PDF_NUMBER_MASK, Sin(rad), PDFFormatSettings);
    AddObject(TPDFPushGraphicsStack.Create(Document));
    // PDF v1.3 page 132 & 143
    AddObject(TPDFFreeFormString.Create(Document,
      Format('%s %s %s %s %.4f %.4f cm', [t1, t2, t3, t1, P1.X, P1.Y],
      PDFFormatSettings) + CRLF));
    // co-ordinates are now based on the newly transformed matrix co-ordinates.
    R := Document.CreateRoundedRectangle(0, 0, p2.X, p2.Y, p3.X,
      ALineWidth, AFill, AStroke);
  end
  else
    R := Document.CreateRoundedRectangle(P1.X, P1.Y, p2.X, p2.Y,
      p3.X, ALineWidth, AFill, AStroke);

  AddObject(R);

  if ADegrees <> 0.0 then AddObject(TPDFPopGraphicsStack.Create(Document));
end;

procedure TPDFPage.FillEvenOddStrokePath;
begin
  AddObject(TPDFFreeFormString.Create(Document, 'B*' + CRLF));
end;

procedure TPDFPage.FillStrokePath;
begin
  AddObject(TPDFFreeFormString.Create(Document, 'B' + CRLF));
end;

function TPDFPage.GetO(AIndex: Integer): TPDFObject;
begin
  Result := TPDFObject(FObjects[AIndex]);
end;

function TPDFPage.GetObjectCount: Integer;
begin
  if FObjects = nil then Result := 0
  else
    Result := FObjects.Count;
end;

function TPDFPage.GetPaperHeight: TPDFFloat;
begin
  case FUnitOfMeasure of
    uomMillimeters:
    begin
      Result := PDFTomm(Paper.H);
    end;
    uomCentimeters:
    begin
      Result := PDFtoCM(Paper.H);
    end;
    uomInches:
    begin
      Result := PDFtoInches(Paper.H);
    end;
    uomPixels:
    begin
      Result := Paper.H;
    end;
  end;
end;

function TPDFPage.HasImages: Boolean;
var
  i, M: Integer;
begin
  Result := False;
  M := ObjectCount;
  i := 0;
  while (not Result) and (i < M) do
  begin
    Result := FObjects[i] is TPDFImage;
    Inc(i);
  end;
end;

procedure TPDFPage.MoveTo(X, Y: TPDFFloat);
var
  P1: TPDFCoord;
begin
  P1 := Matrix.Transform(X, Y);
  DoUnitConversion(P1);
  AddObject(TPDFMoveTo.Create(Document, P1.X, P1.Y));
end;

procedure TPDFPage.MoveTo(APos: TPDFCoord);
begin
  MoveTo(APos.X, APos.Y);
end;

procedure TPDFPage.PopGraphicsStack;
begin
  AddObject(TPDFPopGraphicsStack.Create(Document));
end;

procedure TPDFPage.PushGraphicsStack;
begin
  AddObject(TPDFPushGraphicsStack.Create(Document));
end;

procedure TPDFPage.ResetPath;
begin
  AddObject(TPDFResetPath.Create(Document));
end;

procedure TPDFPage.SetColor(AColor: TARGBColor; AStroke: Boolean = True);
var
  c: TPDFColor;
begin
  c := Document.CreateColor(AColor, AStroke);
  if not AStroke then FLastFontColor := AColor;
  AddObject(c);
end;

procedure TPDFPage.SetFont(AFontIndex: Integer; AFontSize: Integer);
var
  F: TPDFEmbeddedFont;
begin
  F := Document.CreateEmbeddedFont(Self, AFontIndex, AFontSize);
  AddObject(F);
  FLastFont := F;
end;

procedure TPDFPage.SetFontPoints(AFontIndex: Integer; ASize: double);
var
  F: TPDFEmbeddedFont;
begin
  F := Document.CreateEmbeddedFontSized(Self, AFontIndex, ASize);
  AddObject(F);
  FLastFont := F;
end;

procedure TPDFPage.SetLineStyle(AIndex: Integer; AStroke: Boolean = True);
begin
  SetLineStyle(Document.LineStyles[AIndex], AStroke);
end;

procedure TPDFPage.SetLineStyle(S: TPDFLineStyleDef; AStroke: Boolean = True);
begin
  SetColor(S.Color, AStroke);
  SetPenStyle(S.PenStyle, S.LineWidth);
end;

procedure TPDFPage.SetOrientation(AValue: TPDFPaperOrientation);
begin
  if FOrientation = AValue then Exit;
  FOrientation := AValue;
  CalcPaperSize;
  AdjustMatrix;
end;

procedure TPDFPage.SetPaperType(AValue: TPDFPaperType);
begin
  if FPaperType = AValue then Exit;
  FPaperType := AValue;
  CalcPaperSize;
  AdjustMatrix;
end;

procedure TPDFPage.SetPenStyle(AStyle: TPDFPenStyle;
  const ALineWidth: TPDFFloat);
var
  L: TPDFLineStyle;
begin
  L := Document.CreateLineStyle(AStyle, ALineWidth);
  AddObject(L);
end;

procedure TPDFPage.SetUnitOfMeasure(AValue: TPDFUnitOfMeasure);
begin
  if FUnitOfMeasure = AValue then Exit;
  FUnitOfMeasure := AValue;
  AdjustMatrix;
end;

procedure TPDFPage.StrokePath;
begin
  AddObject(TPDFStrokePath.Create(Document));
end;

procedure TPDFPage.WriteText(X, Y: TPDFFloat; AText: utf8string;
  const ADegrees: single; const AUnderline: Boolean;
  const AStrikethrough: Boolean);
var
  p: TPDFCoord;
begin
  if not Assigned(FLastFont) then raise EPDF.Create(rsErrNoFontDefined);
  p := Matrix.Transform(X, Y);
  DoUnitConversion(p);
  if Document.Fonts[FLastFont.FontIndex].IsStdFont then
    CreateStdFontText(p.X, p.Y, AText, FLastFont, ADegrees, AUnderline,
      AStrikethrough)
  else
    CreateTTFFontText(p.X, p.Y, AText, FLastFont, ADegrees,
      AUnderline, AStrikethrough);
end;

procedure TPDFPage.WriteText(APos: TPDFCoord; AText: utf8string;
  const ADegrees: single; const AUnderline: Boolean;
  const AStrikethrough: Boolean);
begin
  WriteText(APos.X, APos.Y, AText, ADegrees, AUnderline, AStrikethrough);
end;

destructor TPDFPage.Destroy;
begin
  FreeAndNil(FObjects);
  FreeAndNil(FAnnots);
  inherited Destroy;
end;

{ TPDFFontDefs }

function TPDFFontDefs.AddFontDef: TPDFFont;
begin
  Result := Add as TPDFFont;
end;

function TPDFFontDefs.FindFont(const AName: String): Integer;
var
  i: Integer;
begin
  Result := -1;
  for i := 0 to Count - 1 do
  begin
    if GetF(i).Name = AName then
    begin
      Result := i;
      Exit;
    end;
  end;
end;

function TPDFFontDefs.GetF(AIndex: Integer): TPDFFont;
begin
  Result := Items[AIndex] as TPDFFont;
end;

{ TPDFSection }

procedure TPDFSection.AddPage(APage: TPDFPage);
begin
  if not Assigned(FPages) then FPages := TFPList.Create;
  FPages.Add(APage);
end;

function TPDFSection.GetP(AIndex: Integer): TPDFPage;
begin
  if Assigned(FPages) then Result := TPDFPage(FPages[AIndex])
  else
    raise EPDF.CreateFmt(rsErrInvalidSectionPage, [AIndex]);
end;

function TPDFSection.GetP: Integer;
begin
  if Assigned(FPages) then Result := FPages.Count
  else
    Result := 0;
end;

destructor TPDFSection.Destroy;
begin
  FreeAndNil(FPages);
  inherited Destroy;
end;

{ TPDFSectionList }

function TPDFSectionList.AddSection: TPDFSection;
begin
  Result := Add as TPDFSection;
end;

function TPDFSectionList.GetS(AIndex: Integer): TPDFSection;
begin
  Result := Items[AIndex] as TPDFSection;
end;

{ TPDFDocumentObject }

constructor TPDFDocumentObject.Create(const ADocument: TPDFDocument);
begin
  inherited Create(ADocument);
  FDocument := ADocument;
  if Assigned(FDocument) then FLineCapStyle := FDocument.LineCapStyle;
end;

procedure TPDFDocumentObject.SetWidth(AWidth: TPDFFloat; AStream: TStream);
var
  S: String;
begin
  S := FloatStr(AWidth) + ' w'; // stroke width
  if (S <> Document.CurrentWidth) then
  begin
    WriteString(IntToStr(Ord(FLineCapStyle)) + ' J' + CRLF, AStream);
    //set line cap
    WriteString(S + CRLF, AStream);
    Document.CurrentWidth := S;
  end;
end;

// Font=Name-Size:x:y
function ExtractBaseFontName(const AValue: String): String;
var
  FontName, S1, S2: String;
  p: Integer;
begin
  S1 := '';
  p := RPos('-', AValue);
  if (p > 0) then FontName := Copy(AValue, 1, p - 1)
  else
    FontName := '';
  p := Pos(':', AValue); // First attribute
  if (p > 0) then
  begin
    S1 := Copy(AValue, p + 1, Length(AValue) - p);
    S1 := Upcase(S1[1]) + Copy(S1, 2, Pred(Length(S1)));
    p := Pos(':', S1);
    if (p > 0) then
    begin
      S2 := Copy(S1, p + 1, Length(S1) - p);
      if Length(S2) > 0 then S2[1] := Upcase(S2[1]);
      S1 := Copy(S1, 1, p - 1);
      if Length(S1) > 0 then S1[1] := Upcase(S1[1]);
      S1 := S1 + S2;
    end;
    S1 := '-' + S1;
  end;
  Result := FontName + S1;
end;

{ TPDFImageItem }

procedure TPDFImageItem.CreateStreamedData(AUseCompression: Boolean);
begin
  CreateStreamedData([isoCompressed]);
end;

procedure TPDFImageItem.CreateStreamedData(aOptions: TPDFImageStreamOptions);


  function NeedsTransparency: Boolean;
  var
    Y, X: Integer;
  begin
    for Y := 0 to FHeight - 1 do for X := 0 to FWidth - 1 do
      begin
        if Image.Colors[X, Y].alpha < $FFFF then // has alpha channel
          Exit(True);
      end;
    Result := False;
  end;

  procedure CreateStream(out MS: TMemoryStream; out str: TStream;
    out Compression: TPDFImageCompression);
  begin
    MS := TMemoryStream.Create;
    if (isoCompressed in aOptions) then
    begin
      Compression := icDeflate;
      str := TCompressionStream.Create(clDefault, MS);
    end
    else
    begin
      Compression := icNone;
      str := MS;
    end;
  end;

  procedure StreamToBuffer(const MS: TMemoryStream; var str: TStream;
    out Buffer: TBytes);
  begin
    if str <> MS then str.Free;
    str := nil;
    Buffer := nil;
    SetLength(Buffer, MS.Size);
    MS.Position := 0;
    if MS.Size > 0 then MS.ReadBuffer(Buffer[0], MS.Size);
  end;

var
  X, Y: Integer;
  c: TFPColor;
  MS, MSMask: TMemoryStream;
  str, StrMask: TStream;
  CWhite: TFPColor; // white color
  CreateMask: Boolean;
begin
  FillMem(@CWhite, SizeOf(CWhite), $FF);
  FWidth := Image.Width;
  FHeight := Image.Height;
  CreateMask := (isoTransparent in aOptions) and NeedsTransparency;
  MS := nil;
  str := nil;
  MSMask := nil;
  StrMask := nil;
  try
    CreateStream(MS, str, FCompression);
    if CreateMask then CreateStream(MSMask, StrMask, FCompressionMask);
    for Y := 0 to FHeight - 1 do for X := 0 to FWidth - 1 do
      begin
        c := Image.Colors[X, Y];
        if CreateMask then StrMask.WriteByte(c.alpha shr 8)
        else
        if (c.alpha < $FFFF) then
          // remove alpha channel - assume white background
          c := AlphaBlend(CWhite, c);

        str.WriteByte(c.Red shr 8);
        str.WriteByte(c.Green shr 8);
        str.WriteByte(c.Blue shr 8);
      end;
    StreamToBuffer(MS, str, FStreamed);
    if CreateMask then StreamToBuffer(MSMask, StrMask, FStreamedMask);
  finally
    str.Free;
    StrMask.Free;
    MS.Free;
    MSMask.Free;
  end;
end;

procedure TPDFImageItem.DetachImage;
begin
  FImage := nil;
end;

function TPDFImageItem.Equals(AImage: TFPCustomImage): Boolean;
var
  X, Y: Integer;
begin
  if AImage = nil then
  begin
    Result := False;
    Exit;
  end;

  { if dimensions don't match, we know we can exit early }
  Result := (Image.Width = AImage.Width) and (Image.Height = AImage.Height);
  if not Result then Exit;

  for X := 0 to Image.Width - 1 do for Y := 0 to Image.Height - 1 do
      if Image.Colors[X, Y] <> AImage.Colors[X, Y] then
      begin
        Result := False;
        Exit;
      end;
end;

function TPDFImageItem.GetHasMask: Boolean;
begin
  Result := Length(FStreamedMask) > 0;
end;

function TPDFImageItem.GetHeight: Integer;
begin
  if Assigned(FImage) then Result := FImage.Height
  else
    Result := FHeight;
end;

function TPDFImageItem.GetStreamed: TBytes;
var
  Opts: TPDFImageStreamOptions;
begin
  Opts := [];
  if Length(FStreamed) = 0 then
  begin
    if Collection.Owner is TPDFDocument then
      Opts := TPDFDocument(Collection.Owner).ImageStreamOptions
    else
      Opts := [isoCompressed, isoTransparent];
    CreateStreamedData(Opts);
  end;
  Result := FStreamed;
end;

function TPDFImageItem.GetStreamedMask: TBytes;
begin
  GetStreamed; // calls CreateStreamedData
  Result := FStreamedMask;
end;

function TPDFImageItem.GetWidth: Integer;
begin
  if Assigned(FImage) then Result := FImage.Width
  else
    Result := FWidth;
end;

procedure TPDFImageItem.SetImage(AValue: TFPCustomImage);
begin
  if FImage = AValue then Exit;
  FImage := AValue;
  SetLength(FStreamed, 0);
end;

procedure TPDFImageItem.SetStreamed(AValue: TBytes);
begin
  if AValue = FStreamed then Exit;
  SetLength(FStreamed, 0);
  FStreamed := AValue;
end;

procedure TPDFImageItem.SetStreamedMask(const AValue: TBytes;
  const ACompression: TPDFImageCompression);
begin
  if AValue = FStreamedMask then Exit;
  SetLength(FStreamedMask, 0);
  FStreamedMask := AValue;
  FCompressionMask := ACompression;
end;

function TPDFImageItem.WriteImageStream(AStream: TStream): int64;
begin
  Result := WriteStream(FStreamed, AStream);
end;

function TPDFImageItem.WriteMaskStream(AStream: TStream): int64;
begin
  Result := WriteStream(FStreamedMask, AStream);
end;

function TPDFImageItem.WriteStream(const AStreamedData: TBytes;
  AStream: TStream): int64;
var
  Img: TBytes;
begin
  TPDFObject.WriteString(CRLF + 'stream' + CRLF, AStream);
  Img := AStreamedData;
  Result := Length(Img);
  AStream.WriteBuffer(Img[0], Result);
  TPDFObject.WriteString(CRLF, AStream);
  TPDFObject.WriteString('endstream', AStream);
end;

destructor TPDFImageItem.Destroy;
begin
  if FOwnsImage then FreeAndNil(FImage);
  inherited Destroy;
end;

{ TPDFImages }

constructor TPDFImages.Create(AOwner: TPDFDocument;
  AItemClass: TCollectionItemClass);
begin
  inherited Create(AItemClass);
  FOwner := AOwner;
end;

function TPDFImages.AddFromFile(const AFileName: String;
  KeepImage: Boolean): Integer;

  {$IF NOT (FPC_FULLVERSION >= 30101)}
  function FindReaderFromExtension(extension: String):
  TFPCustomImageReaderClass;
  var
    S: String;
    R: Integer;
  begin
    extension := lowercase(extension);
    if (extension <> '') and (extension[1] = '.') then
      system.Delete(extension, 1, 1);
    with ImageHandlers do
    begin
      R := Count - 1;
      S := extension + ';';
      while (R >= 0) do
      begin
        Result := ImageReader[TypeNames[R]];
        if (Pos(S,{$if (FPC_FULLVERSION = 20604)}Extentions
          {$else}Extensions{$endif}[TypeNames[R]] + ';') <> 0) then Exit;
        Dec(R);
      end;
    end;
    Result := nil;
  end;

  function FindReaderFromFileName(const filename: String):
  TFPCustomImageReaderClass;
  begin
    Result := FindReaderFromExtension(ExtractFileExt(filename));
  end;
  {$ENDIF}
var
  FS: TFileStream;
begin
  FS := TFileStream.Create(AFileName, fmOpenRead or fmShareDenyNone);
  try
    Result := AddFromStream(FS,
      {$IF (FPC_FULLVERSION >= 30101)}TFPCustomImage.{$ENDIF}
      FindReaderFromFileName(AFileName), KeepImage);
  finally
    FS.Free;
  end;
end;

function TPDFImages.AddFromStream(const AStream: TStream;
  Handler: TFPCustomImageReaderClass; KeepImage: Boolean): Integer;
var
  i: TFPMemoryImage;
  IP: TPDFImageItem;
  JPEG: TFPReaderJPEG;
  Reader: TFPCustomImageReader;
  {$IF (FPC_FULLVERSION >= 30101)}
  Size: TPoint;
  {$ELSE}
  startPos: Int64;
  {$ENDIF}
begin
  if (poUseRawJPEG in Owner.Options) and
    Handler.InheritsFrom(TFPReaderJPEG) then
  begin
    JPEG := TFPReaderJPEG.Create;
    try
      {$IF (FPC_FULLVERSION >= 30101)}
      Size := JPEG.ImageSize(AStream);
      Result := AddJPEGStream(AStream, Size.X, Size.Y);
      {$ELSE}
      I:=TFPMemoryImage.Create(0,0);
      try
        startPos := AStream.Position;
        I.LoadFromStream(AStream, JPEG);
        AStream.Position := startPos;
        Result := AddJPEGStream(AStream, I.Width, I.Height);
      finally
        I.Free;
      end;
      {$ENDIF}
    finally
      JPEG.Free;
    end;
  end
  else
  begin
    IP := AddImageItem;
    i := TFPMemoryImage.Create(0, 0);
    if not Assigned(Handler) then raise EPDF.Create(rsErrNoImageReader);
    Reader := Handler.Create;
    try
      i.LoadFromStream(AStream, Reader);
    finally
      Reader.Free;
    end;
    IP.Image := i;
    if KeepImage then IP.OwnsImage := True
    else
    begin
      IP.CreateStreamedData(Owner.ImageStreamOptions);
      IP.DetachImage; // not through property, that would clear the image
      i.Free;
    end;
  end;
  Result := Count - 1;
end;

function TPDFImages.AddImageItem: TPDFImageItem;
begin
  Result := Add as TPDFImageItem;
end;

function TPDFImages.AddJPEGStream(const AStream: TStream;
  Width, Height: Integer): Integer;
var
  IP: TPDFImageItem;
begin
  IP := AddImageItem;
  IP.FWidth := Width;
  IP.FHeight := Height;
  IP.FCompression := icJPEG;
  SetLength(IP.FStreamed, AStream.Size - AStream.Position);
  if Length(IP.FStreamed) > 0 then
    AStream.ReadBuffer(IP.FStreamed[0], Length(IP.FStreamed));
  Result := Count - 1;
end;

function TPDFImages.GetI(AIndex: Integer): TPDFImageItem;
begin
  Result := Items[AIndex] as TPDFImageItem;
end;

function TPDFImages.GetOwner: TPersistent;
begin
  Result := FOwner;
end;

{ TPDFObject }

constructor TPDFObject.Create(const ADocument: TPDFDocument);
begin
  if Assigned(ADocument) then Inc(ADocument.FObjectCount);
end;

{ We opted to use the Str() function instead of FormatFloat(), because it is
  considerably faster. This also works around the problem of locale specific
  DecimalSeparator causing float formatting problems in the generated PDF. }
class function TPDFObject.FloatStr(F: TPDFFloat): String;
begin
  if ((Round(F * 100) mod 100) = 0) then str(F: 4: 0, Result)
  else
    str(F: 4: 2, Result);
  Result := trim(Result);
end;

procedure TPDFObject.Write(const AStream: TStream);
begin
  Assert(AStream <> nil);
end;

class procedure TPDFObject.WriteString(const AValue: rawbytestring;
  AStream: TStream);
var
  L: Integer;
begin
  L := Length(AValue);
  if L > 0 then AStream.Write(AValue[1], L);
end;

constructor TPDFBoolean.Create(const ADocument: TPDFDocument;
  const AValue: Boolean);
begin
  inherited Create(ADocument);
  FValue := AValue;
end;

procedure TPDFBoolean.Write(const AStream: TStream);
begin
  if FValue then WriteString('true', AStream)
  else
    WriteString('false', AStream);
end;

constructor TPDFInteger.Create(const ADocument: TPDFDocument;
  const AValue: Integer);
begin
  inherited Create(ADocument);
  FInt := AValue;
end;

procedure TPDFInteger.Inc;
begin
  system.Inc(FInt);
end;

procedure TPDFInteger.Write(const AStream: TStream);
begin
  WriteString(IntToStr(FInt), AStream);
end;

constructor TPDFReference.Create(const ADocument: TPDFDocument;
  const AValue: Integer);
begin
  inherited Create(ADocument);
  FValue := AValue;
end;

procedure TPDFReference.Write(const AStream: TStream);
begin
  WriteString(IntToStr(FValue) + ' 0 R', AStream);
end;

constructor TPDFName.Create(const ADocument: TPDFDocument;
  const AValue: String; const AMustEscape: Boolean = True);
begin
  inherited Create(ADocument);
  FName := AValue;
  FMustEscape := AMustEscape;
end;

function TPDFName.ConvertCharsToHex: String;
var
  S: String;
  i: Integer;
  d: Integer;
begin
  S := '';
  for i := 1 to Length(Name) do
  begin
    d := Ord(Name[i]);
    if (d < 33) or (d > 126) then S := S + '#' + IntToHex(d, 2)
    else
      S := S + Name[i];
  end;
  Result := S;
end;

procedure TPDFName.Write(const AStream: TStream);
begin
  if FName <> '' then if Pos('Length1', FName) > 0 then
      WriteString('/Length1', AStream)
    else
    begin
      if FMustEscape then WriteString('/' + ConvertCharsToHex, AStream)
      else
        WriteString('/' + FName, AStream);
    end;
end;

{ TPDFAbstractString }

function TPDFAbstractString.InsertEscape(const AValue: String): String;
var
  S: String;
begin
  Result := '';
  S := AValue;
  if Pos('\', S) > 0 then S := AnsiReplaceStr(S, '\', '\\');
  if Pos('(', S) > 0 then S := AnsiReplaceStr(S, '(', '\(');
  if Pos(')', S) > 0 then S := AnsiReplaceStr(S, ')', '\)');
  Result := S;
end;

{ TPDFString }

constructor TPDFString.Create(const ADocument: TPDFDocument;
  const AValue: String);
begin
  inherited Create(ADocument);
  FValue := AValue;
  if (Pos('(', FValue) > 0) or (Pos(')', FValue) > 0) or
    (Pos('\', FValue) > 0) then FValue := InsertEscape(FValue);
end;

procedure TPDFString.Write(const AStream: TStream);
var
  S: ansistring;
begin
  S := Utf8ToAnsi(FValue);
  WriteString('(' + S + ')', AStream);
end;


{ TPDFUTF16String }

constructor TPDFUTF16String.Create(const ADocument: TPDFDocument;
  const AValue: unicodestring; const AFontIndex: Integer);
begin
  inherited Create(ADocument);
  FValue := AValue;
  FFontIndex := AFontIndex;
end;

function oct_str(B: byte): String;
begin
  Result := '';
  repeat
    Result := IntToStr(B and $7) + Result;
    B := B shr 3;
  until B = 0;
end;

procedure TPDFUTF16String.Write(const AStream: TStream);
var
  i: Integer;
  us: utf8string;
  S: ansistring;
  wv: word;
begin
  us := UTF8Encode(FValue);
  if (Length(us) <> Length(FValue)) then // quote
  begin
    S := '\376\377'; // UTF-16BE BOM
    for i := 1 to Length(FValue) do
    begin
      wv := word(FValue[i]);
      S := S + '\' + oct_str(hi(wv));
      S := S + '\' + oct_str(lo(wv));
    end;
  end
  else
  begin
    if (Pos('(', FValue) > 0) or (Pos(')', FValue) > 0) or
      (Pos('\', FValue) > 0) then S := InsertEscape(ansistring(FValue))
    { all ASCII here: length check above }
    else
      S := ansistring(FValue);
  end;
  WriteString('(' + S + ')', AStream);
end;



{ TPDFUTF8String }

constructor TPDFUTF8String.Create(const ADocument: TPDFDocument;
  const AValue: utf8string; const AFontIndex: Integer);
begin
  inherited Create(ADocument);
  FValue := AValue;
  FFontIndex := AFontIndex;
end;

function TPDFUTF8String.RemapedText: ansistring;
var
  S: unicodestring;
begin
  S := UTF8Decode(FValue);
  Result := Document.Fonts[FontIndex].GetGlyphIndices(S);
end;

procedure TPDFUTF8String.Write(const AStream: TStream);
begin
  WriteString('<' + RemapedText + '>', AStream);
end;

{ TPDFFreeFormString }

constructor TPDFFreeFormString.Create(const ADocument: TPDFDocument;
  const AValue: String);
begin
  inherited Create(ADocument);
  FValue := AValue;
end;

procedure TPDFFreeFormString.Write(const AStream: TStream);
var
  S: ansistring;
begin
  S := Utf8ToAnsi(FValue);
  WriteString(S, AStream);
end;


{ TPDFArray }

constructor TPDFArray.Create(const ADocument: TPDFDocument);
begin
  inherited Create(ADocument);
  FArray := TFPObjectList.Create;
end;

procedure TPDFArray.AddFreeFormArrayValues(S: String);
begin
  AddItem(TPDFFreeFormString.Create(nil, S));
end;

procedure TPDFArray.AddIntArray(S: String);
var
  p: Integer;
begin
  p := Pos(' ', S);
  while (p > 0) do
  begin
    AddItem(Document.CreateInteger(StrToInt(Copy(S, 1, Pred(p)))));
    Delete(S, 1, p);
    p := Pos(' ', S);
  end;
  if S <> '' then AddItem(Document.CreateInteger(StrToInt(S)));
end;

procedure TPDFArray.AddItem(const AValue: TPDFObject);
begin
  FArray.Add(AValue);
end;

procedure TPDFArray.Write(const AStream: TStream);
var
  i: Integer;
begin
  WriteString('[', AStream);
  for i := 0 to Pred(FArray.Count) do
  begin
    if i > 0 then WriteString(' ', AStream);
    TPDFObject(FArray[i]).Write(AStream);
  end;
  WriteString(']', AStream);
end;

destructor TPDFArray.Destroy;
begin
  // TPDFInteger, TPDFReference, TPDFName
  FreeAndNil(FArray);
  inherited;
end;

constructor TPDFStream.Create(const ADocument: TPDFDocument;
  OwnsObjects: Boolean = True);
begin
  inherited Create(ADocument);
  FItems := TFPObjectList.Create(OwnsObjects);
end;

procedure TPDFStream.AddItem(const AValue: TPDFObject);
begin
  FItems.Add(AValue);
end;

procedure TPDFStream.Write(const AStream: TStream);
var
  i: Integer;
begin
  for i := 0 to FItems.Count - 1 do TPDFObject(FItems[i]).Write(AStream);
end;

destructor TPDFStream.Destroy;
begin
  FreeAndNil(FItems);
  inherited;
end;

constructor TPDFEmbeddedFont.Create(const ADocument: TPDFDocument;
  const APage: TPDFPage; const AFont: Integer; const ASize: String);
begin
  inherited Create(ADocument);
  FTxtFont := AFont;
  FTxtSize := ASize;
  FPage := APage;
end;

function TPDFEmbeddedFont.GetPointSize: single;
var
  FS: TFormatSettings;
begin
  FS := DefaultFormatSettings;
  FS.DecimalSeparator := '.';
  Result := StrToFloat(FTxtSize, FS);
end;

procedure TPDFEmbeddedFont.Write(const AStream: TStream);
begin
  WriteString('/F' + IntToStr(FTxtFont) + ' ' + FTxtSize + ' Tf' +
    CRLF, AStream);
end;

class function TPDFEmbeddedFont.WriteEmbeddedFont(
  const ADocument: TPDFDocument; const Src: TMemoryStream;
  const AStream: TStream): int64;
var
  PS: int64;
  CompressedStream: TMemoryStream;
begin
  WriteString(CRLF + 'stream' + CRLF, AStream);
  PS := AStream.Position;
  if poCompressFonts in ADocument.Options then
  begin
    CompressedStream := TMemoryStream.Create;
    CompressStream(Src, CompressedStream);
    CompressedStream.Position := 0;
    CompressedStream.SaveToStream(AStream);
    CompressedStream.Free;
  end
  else
  begin
    Src.Position := 0;
    Src.SaveToStream(AStream);
  end;
  Result := AStream.Position - PS;
  WriteString(CRLF, AStream);
  WriteString('endstream', AStream);
end;

class function TPDFEmbeddedFont.WriteEmbeddedSubsetFont(
  const ADocument: TPDFDocument; const AFontNum: Integer;
  const AOutStream: TStream): int64;
var
  PS: int64;
  CompressedStream: TMemoryStream;
begin
  if ADocument.Fonts[AFontNum].SubsetFont = nil then
    raise Exception.Create(
      'WriteEmbeddedSubsetFont: SubsetFont stream was not initialised.');
  WriteString(CRLF + 'stream' + CRLF, AOutStream);
  PS := AOutStream.Position;
  if poCompressFonts in ADocument.Options then
  begin
    CompressedStream := TMemoryStream.Create;
    CompressStream(ADocument.Fonts[AFontNum].SubsetFont, CompressedStream);
    CompressedStream.Position := 0;
    CompressedStream.SaveToStream(AOutStream);
    CompressedStream.Free;
  end
  else
  begin
    ADocument.Fonts[AFontNum].SubsetFont.Position := 0;
    TMemoryStream(ADocument.Fonts[AFontNum].SubsetFont).SaveToStream(
      AOutStream);
  end;
  Result := AOutStream.Position - PS;

  WriteString(CRLF, AOutStream);
  WriteString('endstream', AOutStream);
end;

{ TPDFBaseText }

constructor TPDFBaseText.Create(const ADocument: TPDFDocument);
begin
  inherited Create(ADocument);
  FX := 0.0;
  FY := 0.0;
  FFont := nil;
  FDegrees := 0.0;
  FUnderline := False;
  FColor := clBlack;
  FStrikeThrough := False;
end;

{ TPDFText }

constructor TPDFText.Create(const ADocument: TPDFDocument;
  const AX, AY: TPDFFloat; const AText: ansistring;
  const AFont: TPDFEmbeddedFont; const ADegrees: single;
  const AUnderline: Boolean; const AStrikethrough: Boolean);
begin
  inherited Create(ADocument);
  X := AX;
  Y := AY;
  Font := AFont;
  Degrees := ADegrees;
  Underline := AUnderline;
  StrikeThrough := AStrikethrough;
  if Assigned(AFont) and Assigned(AFont.Page) then
    Color := AFont.Page.FLastFontColor;
  FString := ADocument.CreateString(AText);
end;

function TPDFText.GetTextHeight: single;
var
  lFontName: String;
begin
  lFontName := Document.Fonts[Font.FontIndex].Name;
  Result := 0;
  case lFontName of
    'Courier': Result := FONT_TIMES_COURIER_CAPHEIGHT;
    'Courier-Bold': Result := FONT_TIMES_COURIER_CAPHEIGHT;
    'Courier-Oblique': Result := FONT_TIMES_COURIER_CAPHEIGHT;
    'Courier-BoldOblique': Result := FONT_TIMES_COURIER_CAPHEIGHT;
    'Helvetica': Result := FONT_HELVETICA_ARIAL_CAPHEIGHT;
    'Helvetica-Bold': Result := FONT_HELVETICA_ARIAL_BOLD_CAPHEIGHT;
    'Helvetica-Oblique': Result := FONT_HELVETICA_ARIAL_ITALIC_CAPHEIGHT;
    'Helvetica-BoldOblique': Result :=
        FONT_HELVETICA_ARIAL_BOLD_ITALIC_CAPHEIGHT;
    'Times-Roman': Result := FONT_TIMES_CAPHEIGHT;
    'Times-Bold': Result := FONT_TIMES_BOLD_CAPHEIGHT;
    'Times-Italic': Result := FONT_TIMES_ITALIC_CAPHEIGHT;
    'Times-BoldItalic': Result := FONT_TIMES_BOLD_ITALIC_CAPHEIGHT;
    'Symbol': Result := 300;
    'ZapfDingbats': Result := 300;
    else
      raise EPDF.CreateFmt(rsErrUnknownStdFont, [lFontName]);
  end;
  Result := Result * Font.PointSize / 1540;
end;

function TPDFText.GetTextWidth: single;
var
  i: Integer;
  lWidth: double;
  lFontName: String;
begin
  lFontName := Document.Fonts[Font.FontIndex].Name;
  if not Document.IsStandardPDFFont(lFontName) then
    raise EPDF.CreateFmt(rsErrUnknownStdFont, [lFontName]);

  lWidth := 0;
  for i := 1 to Length(FString.Value) do
    lWidth := lWidth + Document.GetStdFontCharWidthsArray(lFontName)
      [Ord(FString.Value[i])];
  Result := lWidth * Font.PointSize / 1540;
end;

procedure TPDFText.Write(const AStream: TStream);
var
  t1, t2, t3: String;
  rad: single;
  lWidth: single;
  lTextWidthInMM: single;
  lHeight: single;
  lTextHeightInMM: single;
  lColor: String;
  lLineWidth: String;
begin
  t1 := '';
  t2 := '';
  t3 := '';
  inherited Write(AStream);
  WriteString('BT' + CRLF, AStream);
  if Degrees <> 0.0 then
  begin
    rad := DegToRad(-Degrees);
    t1 := FloatStr(Cos(rad));
    t2 := FloatStr(-Sin(rad));
    t3 := FloatStr(Sin(rad));
    WriteString(Format('%s %s %s %s %s %s Tm',
      [t1, t2, t3, t1, FloatStr(X), FloatStr(Y)]) + CRLF, AStream);
  end
  else
  begin
    WriteString(FloatStr(X) + ' ' + FloatStr(Y) + ' TD' + CRLF, AStream);
  end;
  FString.Write(AStream);
  WriteString(' Tj' + CRLF, AStream);
  WriteString('ET' + CRLF, AStream);

  if (not Underline) and (not StrikeThrough) then Exit;

  // result is in Font Units
  lWidth := GetTextWidth;
  lHeight := GetTextHeight;
  { convert the Font Units to Millimeters. This is also because fontcache DPI (default 96) could differ from PDF DPI (72). }
  lTextWidthInMM := (lWidth * cInchToMM) / gTTFontCache.DPI;
  lTextHeightInMM := (lHeight * cInchToMM) / gTTFontCache.DPI;

  if Degrees <> 0.0 then // angled text
    WriteString(Format('q %s %s %s %s %s %s cm',
      [t1, t2, t3, t1, FloatStr(X), FloatStr(Y)]) + CRLF, AStream)
  else
    // horizontal text
    WriteString(Format('q 1 0 0 1 %s %s cm', [FloatStr(X), FloatStr(Y)]) +
      CRLF, AStream);

  { set up a pen width and stroke color }
  lColor := TPDFColor.Command(True, Color);
  lLineWidth := FloatStr(mmToPDF(lTextHeightInMM / 12)) + ' w ';
  WriteString(lLineWidth + lColor + CRLF, AStream);

  { line segment is relative to matrix translation coordinate, set above }
  if Underline then WriteString(Format('0 -1.5 m %s -1.5 l S',
      [FloatStr(mmToPDF(lTextWidthInMM))]) + CRLF, AStream);
  if StrikeThrough then WriteString(Format('0 %s m %s %0:s l S',
      [FloatStr(mmToPDF(lTextHeightInMM) / 2),
      FloatStr(mmToPDF(lTextWidthInMM))]) + CRLF, AStream);

  { restore graphics state to before the translation matrix adjustment }
  WriteString('Q' + CRLF, AStream);
end;

destructor TPDFText.Destroy;
begin
  FreeAndNil(FString);
  inherited;
end;

{ TPDFUTF8Text }

constructor TPDFUTF8Text.Create(const ADocument: TPDFDocument;
  const AX, AY: TPDFFloat; const AText: utf8string;
  const AFont: TPDFEmbeddedFont; const ADegrees: single;
  const AUnderline: Boolean; const AStrikethrough: Boolean);
begin
  inherited Create(ADocument);
  X := AX;
  Y := AY;
  Font := AFont;
  Degrees := ADegrees;
  Underline := AUnderline;
  if Assigned(AFont) and Assigned(AFont.Page) then
    Color := AFont.Page.FLastFontColor;
  StrikeThrough := AStrikethrough;
  FString := ADocument.CreateUTF8String(AText, AFont.FontIndex);
end;

procedure TPDFUTF8Text.Write(const AStream: TStream);
var
  t1, t2, t3: String;
  rad: single;
  lFC: TFPFontCacheItem;
  lWidth: single;
  lTextWidthInMM: single;
  lHeight: single;
  lTextHeightInMM: single;
  lColor: String;
  lLineWidth: String;
  lDescender: single;
begin
  t1 := '';
  t2 := '';
  t3 := '';
  inherited Write(AStream);
  WriteString('BT' + CRLF, AStream);
  if Degrees <> 0.0 then
  begin
    rad := DegToRad(-Degrees);
    t1 := FloatStr(Cos(rad));
    t2 := FloatStr(-Sin(rad));
    t3 := FloatStr(Sin(rad));
    WriteString(Format('%s %s %s %s %s %s Tm',
      [t1, t2, t3, t1, FloatStr(X), FloatStr(Y)]) + CRLF, AStream);
  end
  else
  begin
    WriteString(FloatStr(X) + ' ' + FloatStr(Y) + ' TD' + CRLF, AStream);
  end;
  FString.Write(AStream);
  WriteString(' Tj' + CRLF, AStream);
  WriteString('ET' + CRLF, AStream);

  if (not Underline) and (not StrikeThrough) then Exit;

  // implement Underline and Strikethrough here
  lFC := gTTFontCache.Find(Document.Fonts[Font.FontIndex].Name);
  if not Assigned(lFC) then Exit;  // we can't do anything further

  // result is in Font Units
  lWidth := lFC.TextWidth(FString.Value, Font.PointSize);
  lHeight := lFC.TextHeight(FString.Value, Font.PointSize, lDescender);
  { convert the Font Units to Millimeters. This is also because fontcache DPI (default 96) could differ from PDF DPI (72). }
  lTextWidthInMM := (lWidth * cInchToMM) / gTTFontCache.DPI;
  lTextHeightInMM := (lHeight * cInchToMM) / gTTFontCache.DPI;

  if Degrees <> 0.0 then // angled text
    WriteString(Format('q %s %s %s %s %s %s cm',
      [t1, t2, t3, t1, FloatStr(X), FloatStr(Y)]) + CRLF, AStream)
  else
    // horizontal text
    WriteString(Format('q 1 0 0 1 %s %s cm', [FloatStr(X), FloatStr(Y)]) +
      CRLF, AStream);

  { set up a pen width and stroke color }
  lColor := TPDFColor.Command(True, Color);
  lLineWidth := FloatStr(mmToPDF(lTextHeightInMM / 12)) + ' w ';
  WriteString(lLineWidth + lColor + CRLF, AStream);

  { line segment is relative to matrix translation coordinate, set above }
  if Underline then WriteString(Format('0 -1.5 m %s -1.5 l S',
      [FloatStr(mmToPDF(lTextWidthInMM))]) + CRLF, AStream);
  if StrikeThrough then WriteString(Format('0 %s m %s %0:s l S',
      [FloatStr(mmToPDF(lTextHeightInMM) / 2),
      FloatStr(mmToPDF(lTextWidthInMM))]) + CRLF, AStream);

  { restore graphics state to before the translation matrix adjustment }
  WriteString('Q' + CRLF, AStream);

end;

destructor TPDFUTF8Text.Destroy;
begin
  FreeAndNil(FString);
  inherited Destroy;
end;

{ TPDFUTF16Text }

constructor TPDFUTF16Text.Create(const ADocument: TPDFDocument;
  const AX, AY: TPDFFloat; const AText: unicodestring;
  const AFont: TPDFEmbeddedFont; const ADegrees: single;
  const AUnderline: Boolean; const AStrikethrough: Boolean);
begin
  inherited Create(ADocument);
  X := AX;
  Y := AY;
  Font := AFont;
  Degrees := ADegrees;
  Underline := AUnderline;
  if Assigned(AFont) and Assigned(AFont.Page) then
    Color := AFont.Page.FLastFontColor;
  StrikeThrough := AStrikethrough;
  FString := ADocument.CreateUTF16String(AText, AFont.FontIndex);
end;

procedure TPDFUTF16Text.Write(const AStream: TStream);
var
  t1, t2, t3: String;
  rad: single;
  lFC: TFPFontCacheItem;
  lWidth: single;
  lTextWidthInMM: single;
  lHeight: single;
  lTextHeightInMM: single;
  lColor: String;
  lLineWidth: String;
  lDescender: single;
  v: utf8string;
begin
  t1 := '';
  t2 := '';
  t3 := '';
  inherited Write(AStream);
  WriteString('BT' + CRLF, AStream);
  if Degrees <> 0.0 then
  begin
    rad := DegToRad(-Degrees);
    t1 := FloatStr(Cos(rad));
    t2 := FloatStr(-Sin(rad));
    t3 := FloatStr(Sin(rad));
    WriteString(Format('%s %s %s %s %s %s Tm',
      [t1, t2, t3, t1, FloatStr(X), FloatStr(Y)]) + CRLF, AStream);
  end
  else
  begin
    WriteString(FloatStr(X) + ' ' + FloatStr(Y) + ' TD' + CRLF, AStream);
  end;
  FString.Write(AStream);
  WriteString(' Tj' + CRLF, AStream);
  WriteString('ET' + CRLF, AStream);

  if (not Underline) and (not StrikeThrough) then Exit;

  // implement Underline and Strikethrough here
  lFC := gTTFontCache.Find(Document.Fonts[Font.FontIndex].Name);
  if not Assigned(lFC) then Exit;  // we can't do anything further

  // result is in Font Units
  v := UTF8Encode(FString.Value);
  lWidth := lFC.TextWidth(v, Font.PointSize);
  lHeight := lFC.TextHeight(v, Font.PointSize, lDescender);
  { convert the Font Units to Millimeters. This is also because fontcache DPI (default 96) could differ from PDF DPI (72). }
  lTextWidthInMM := (lWidth * cInchToMM) / gTTFontCache.DPI;
  lTextHeightInMM := (lHeight * cInchToMM) / gTTFontCache.DPI;

  if Degrees <> 0.0 then // angled text
    WriteString(Format('q %s %s %s %s %s %s cm',
      [t1, t2, t3, t1, FloatStr(X), FloatStr(Y)]) + CRLF, AStream)
  else
    // horizontal text
    WriteString(Format('q 1 0 0 1 %s %s cm', [FloatStr(X), FloatStr(Y)]) +
      CRLF, AStream);

  { set up a pen width and stroke color }
  lColor := TPDFColor.Command(True, Color);
  lLineWidth := FloatStr(mmToPDF(lTextHeightInMM / 12)) + ' w ';
  WriteString(lLineWidth + lColor + CRLF, AStream);

  { line segment is relative to matrix translation coordinate, set above }
  if Underline then WriteString(Format('0 -1.5 m %s -1.5 l S',
      [FloatStr(mmToPDF(lTextWidthInMM))]) + CRLF, AStream);
  if StrikeThrough then WriteString(Format('0 %s m %s %0:s l S',
      [FloatStr(mmToPDF(lTextHeightInMM) / 2),
      FloatStr(mmToPDF(lTextWidthInMM))]) + CRLF, AStream);

  { restore graphics state to before the translation matrix adjustment }
  WriteString('Q' + CRLF, AStream);

end;

destructor TPDFUTF16Text.Destroy;
begin
  FreeAndNil(FString);
  inherited Destroy;
end;

{ TPDFLineSegment  }

constructor TPDFLineSegment.Create(const ADocument: TPDFDocument;
  const AWidth, x1, y1, X2, Y2: TPDFFloat; const AStroke: Boolean);
begin
  inherited Create(ADocument);
  FWidth := AWidth;
  P1.X := x1;
  P1.Y := y1;
  p2.X := X2;
  p2.Y := Y2;
  FStroke := AStroke;
end;

class function TPDFLineSegment.Command(APos: TPDFCoord): String;
begin
  Result := FloatStr(APos.X) + ' ' + FloatStr(APos.Y) + ' l' + CRLF;
end;

class function TPDFLineSegment.Command(x1, y1: TPDFFloat): String;
begin
  Result := FloatStr(x1) + ' ' + FloatStr(y1) + ' l' + CRLF;
end;

class function TPDFLineSegment.Command(APos1, APos2: TPDFCoord): String;
begin
  Result := TPDFMoveTo.Command(APos1) + Command(APos2);
end;

procedure TPDFLineSegment.Write(const AStream: TStream);
begin
  SetWidth(FWidth, AStream);
  if FStroke then WriteString(TPDFMoveTo.Command(P1), AStream);
  WriteString(Command(p2), AStream);
  if FStroke then WriteString('S' + CRLF, AStream);
end;

{ TPDFRectangle }

constructor TPDFRectangle.Create(const ADocument: TPDFDocument;
  const APosX, APosY, AWidth, AHeight, ALineWidth: TPDFFloat;
  const AFill, AStroke: Boolean);
begin
  inherited Create(ADocument);
  FTopLeft.X := APosX;
  FTopLeft.Y := APosY;
  FDimensions.X := AWidth;
  FDimensions.Y := AHeight;
  FWidth := ALineWidth;
  FFill := AFill;
  FStroke := AStroke;
end;

procedure TPDFRectangle.Write(const AStream: TStream);
begin
  if FStroke then SetWidth(FWidth, AStream);
  WriteString(FloatStr(FTopLeft.X) + ' ' + FloatStr(FTopLeft.Y) +
    ' ' + FloatStr(FDimensions.X) + ' ' + FloatStr(FDimensions.Y) +
    ' re' + CRLF, AStream);
  if FStroke and FFill then WriteString('b' + CRLF, AStream)
  else if FFill then WriteString('f' + CRLF, AStream)
  else if FStroke then WriteString('S' + CRLF, AStream);
  (*
  // should we default to this if no stroking or filling is required?
  else
    WriteString('n'+CRLF, AStream); // see PDF 1.3 Specification document on page 152
  *)
end;

{ TPDFRoundedRectangle }

constructor TPDFRoundedRectangle.Create(const ADocument: TPDFDocument;
  const APosX, APosY, AWidth, AHeight, ARadius, ALineWidth: TPDFFloat;
  const AFill, AStroke: Boolean);
begin
  inherited Create(ADocument);
  FBottomLeft.X := APosX;
  FBottomLeft.Y := APosY;
  FDimensions.X := AWidth;
  FDimensions.Y := AHeight;
  FWidth := ALineWidth;
  FFill := AFill;
  FStroke := AStroke;
  FRadius := ARadius;
end;

procedure TPDFRoundedRectangle.Write(const AStream: TStream);
var
  c: TPDFFloat;
  x1, y1, X2, Y2: TPDFFloat;
begin
  if FStroke then SetWidth(FWidth, AStream);

  // bottom left
  x1 := FBottomLeft.X;
  y1 := FBottomLeft.Y;

  // top right
  X2 := FBottomLeft.X + FDimensions.X;
  Y2 := FBottomLeft.Y + FDimensions.Y;

  // radius
  c := FRadius;

  // Starting point is bottom left, then drawing anti-clockwise
  WriteString(TPDFMoveTo.Command(x1 + c, y1), AStream);
  WriteString(TPDFLineSegment.Command(X2 - c, y1), AStream);

  WriteString(TPDFCurveC.Command(X2 - c + BEZIER * c, y1, X2,
    y1 + c - BEZIER * c, X2, y1 + c), AStream);
  WriteString(TPDFLineSegment.Command(X2, Y2 - c), AStream);

  WriteString(TPDFCurveC.Command(X2, Y2 - c + BEZIER * c, X2 -
    c + BEZIER * c, Y2, X2 - c, Y2), AStream);
  WriteString(TPDFLineSegment.Command(x1 + c, Y2), AStream);

  WriteString(TPDFCurveC.Command(x1 + c - BEZIER * c, Y2, x1,
    Y2 - c + BEZIER * c, x1, Y2 - c), AStream);
  WriteString(TPDFLineSegment.Command(x1, y1 + c), AStream);

  WriteString(TPDFCurveC.Command(x1, y1 + c - BEZIER * c, x1 +
    c - BEZIER * c, y1, x1 + c, y1), AStream);
  WriteString('h' + CRLF, AStream);

  if FStroke and FFill then WriteString('b' + CRLF, AStream)
  else if FFill then WriteString('f' + CRLF, AStream)
  else if FStroke then WriteString('S' + CRLF, AStream);
end;

{ TPDFSurface }

constructor TPDFSurface.Create(const ADocument: TPDFDocument;
  const APoints: TPDFCoordArray; AClose: Boolean; AFill: Boolean = True);
begin
  inherited Create(ADocument);
  FPoints := APoints;
  FClose := AClose;
  FFill := AFill;
end;

procedure TPDFSurface.Write(const AStream: TStream);
var
  i: Integer;
begin
  WriteString(TPDFMoveTo.Command(FPoints[0].X, FPoints[0].Y), AStream);
  for i := 1 to Pred(Length(FPoints)) do
    WriteString(FloatStr(FPoints[i].X) + ' ' + FloatStr(
      FPoints[i].Y) + ' l' + CRLF, AStream);
  if FClose then WriteString('h' + CRLF, AStream);
  if FFill then WriteString('f' + CRLF, AStream);
end;

constructor TPDFImage.Create(const ADocument: TPDFDocument;
  const ALeft, ABottom, AWidth, AHeight: TPDFFloat; ANumber: Integer);
begin
  inherited Create(ADocument);
  FNumber := ANumber;
  FPos.X := ALeft;
  FPos.Y := ABottom;
  FSize.X := AWidth;
  FSize.Y := AHeight;
end;

procedure TPDFImage.Write(const AStream: TStream);
begin
  WriteString(TPDFPushGraphicsStack.Command, AStream);   // save graphics state
  WriteString(FloatStr(FSize.X) + ' 0 0 ' + FloatStr(FSize.Y) +
    ' ' + FloatStr(FPos.X) + ' ' + FloatStr(FPos.Y) + ' cm' + CRLF, AStream);
  WriteString('/I' + IntToStr(FNumber) + ' Do' + CRLF, AStream);
  WriteString(TPDFPopGraphicsStack.Command, AStream);
  // restore graphics state
end;

constructor TPDFLineStyle.Create(const ADocument: TPDFDocument;
  AStyle: TPDFPenStyle; APhase: Integer; ALineWidth: TPDFFloat);
begin
  inherited Create(ADocument);
  FStyle := AStyle;
  FPhase := APhase;
  FLineWidth := ALineWidth;
end;

// Dot = linewidth; Dash = (5 x linewidth); Gap = (3 x linewidth);
procedure TPDFLineStyle.Write(const AStream: TStream);
var
  lMask: String;
  W: TPDFFloat;
begin
  W := FLineWidth;
  case FStyle of
    ppsSolid:
    begin
      lMask := '';
    end;
    ppsDash:
    begin
      lMask := FloatStr(5 * W) + ' ' + FloatStr(5 * W);
    end;
    ppsDot:
    begin
      lMask := FloatStr(0.8 * W) + ' ' + FloatStr(4 * W);
    end;
    ppsDashDot:
    begin
      lMask := FloatStr(5 * W) + ' ' + FloatStr(3 * W) + ' ' +
        FloatStr(0.8 * W) + ' ' + FloatStr(3 * W);
    end;
    ppsDashDotDot:
    begin
      lMask := FloatStr(5 * W) + ' ' + FloatStr(3 * W) + ' ' +
        FloatStr(0.8 * W) + ' ' + FloatStr(3 * W) + ' ' +
        FloatStr(0.8 * W) + ' ' + FloatStr(3 * W);
    end;
  end;
  WriteString(Format('[%s] %d d' + CRLF, [lMask, FPhase]), AStream);
end;

function ARGBGetAlpha(AColor: TARGBColor): byte;
begin
  Result := ((AColor shr 24) and $FF);
end;

function ARGBGetBlue(AColor: TARGBColor): byte;
begin
  Result := AColor and $FF;
end;

function ARGBGetGreen(AColor: TARGBColor): byte;
begin
  Result := ((AColor shr 8) and $FF);
end;

function ARGBGetRed(AColor: TARGBColor): byte;
begin
  Result := ((AColor shr 16) and $FF);
end;

constructor TPDFColor.Create(const ADocument: TPDFDocument;
  const AStroke: Boolean; AColor: TARGBColor);
begin
  inherited Create(ADocument);
  FColor := AColor;
  FRed := FloatStr(ARGBGetRed(AColor) / 256);
  FGreen := FloatStr(ARGBGetGreen(AColor) / 256);
  FBlue := FloatStr(ARGBGetBlue(AColor) / 256);
  FStroke := AStroke;
end;

class function TPDFColor.Command(const AStroke: Boolean;
  const AColor: TARGBColor): String;
var
  lR, lG, lB: String;
begin
  lR := FloatStr(ARGBGetRed(AColor) / 256);
  lG := FloatStr(ARGBGetGreen(AColor) / 256);
  lB := FloatStr(ARGBGetBlue(AColor) / 256);
  Result := lR + ' ' + lG + ' ' + lB + ' ';
  if AStroke then Result := Result + 'RG'
  else
    Result := Result + 'rg';
end;

procedure TPDFColor.Write(const AStream: TStream);
var
  S: String;
begin
  S := FRed + ' ' + FGreen + ' ' + FBlue;
  if FStroke then S := S + ' RG'
  else
    S := S + ' rg';
  if (S <> Document.CurrentColor) then
  begin
    WriteString(S + CRLF, AStream);
    Document.CurrentColor := S;
  end;
end;

constructor TPDFDictionaryItem.Create(const ADocument: TPDFDocument;
  const AKey: String; const AValue: TPDFObject);
begin
  inherited Create(ADocument);
  FKey := ADocument.CreateName(AKey);
  FObj := AValue;
end;

procedure TPDFDictionaryItem.Write(const AStream: TStream);
begin
  FKey.Write(AStream);
  TPDFObject.WriteString(' ', AStream);
  FObj.Write(AStream);
  TPDFObject.WriteString(CRLF, AStream);
end;

destructor TPDFDictionaryItem.Destroy;
begin
  FreeAndNil(FKey);
  // TPDFBoolean,TPDFDictionary,TPDFInteger,TPDFName,TPDFReference,TPDFString,TPDFArray
  FreeAndNil(FObj);
  inherited;
end;

constructor TPDFDictionary.Create(const ADocument: TPDFDocument);
begin
  inherited Create(ADocument);
  FElements := TFPObjectList.Create;
end;

procedure TPDFDictionary.AddElement(const AKey: String;
  const AValue: TPDFObject);
var
  DicElement: TPDFDictionaryItem;
begin
  DicElement := TPDFDictionaryItem.Create(Document, AKey, AValue);
  FElements.Add(DicElement);
end;

procedure TPDFDictionary.AddInteger(const AKey: String; AInteger: Integer);
begin
  AddElement(AKey, Document.CreateInteger(AInteger));
end;

procedure TPDFDictionary.AddName(const AKey, AName: String;
  const AMustEscape: Boolean = True);
begin
  AddElement(AKey, Document.CreateName(AName, AMustEscape));
end;

procedure TPDFDictionary.AddReference(const AKey: String; AReference: Integer);
begin
  AddElement(AKey, Document.CreateReference(AReference));
end;

procedure TPDFDictionary.AddString(const AKey, AString: String);
begin
  AddElement(AKey, Document.CreateString(AString));
end;

procedure TPDFDictionary.AddString(const AKey: String;
  const AString: unicodestring);
begin
  AddElement(AKey, Document.CreateUTF16String(AString, -1));
end;

function TPDFDictionary.ElementByName(const AKey: String): TPDFDictionaryItem;
begin
  Result := FindElement(AKey);
  if (Result = nil) then
    raise EPDF.CreateFmt(rsErrDictElementNotFound, [AKey]);
end;

function TPDFDictionary.FindElement(const AKey: String): TPDFDictionaryItem;
var
  i: Integer;
begin
  i := IndexOfKey(AKey);
  if i = -1 then Result := nil
  else
    Result := GetE(i);
end;

function TPDFDictionary.FindValue(const AKey: String): TPDFObject;
var
  DI: TPDFDictionaryItem;
begin
  DI := FindElement(AKey);
  if Assigned(DI) then Result := DI.Value
  else
    Result := nil;
end;

function TPDFDictionary.GetE(AIndex: Integer): TPDFDictionaryItem;
begin
  Result := TPDFDictionaryItem(FElements[AIndex]);
end;

function TPDFDictionary.GetEC: Integer;
begin
  Result := FElements.Count;
end;

function TPDFDictionary.GetV(AIndex: Integer): TPDFObject;
begin
  Result := Elements[AIndex].Value;
end;

function TPDFDictionary.IndexOfKey(const AValue: String): Integer;
var
  i: Integer;
begin
  Result := -1;
  i := 0;
  while (Result = -1) and (i < ElementCount) do
  begin
    if GetE(i).FKey.Name = AValue then Result := i;
    Inc(i);
  end;
end;

function TPDFDictionary.LastElement: TPDFDictionaryItem;
begin
  if (ElementCount = 0) then Result := nil
  else
    Result := GetE(ElementCount - 1);
end;

function TPDFDictionary.LastValue: TPDFObject;
var
  DE: TPDFDictionaryItem;
begin
  DE := LastElement;
  if Assigned(DE) then Result := DE.Value
  else
    Result := nil;
end;

function TPDFDictionary.ValueByName(const AKey: String): TPDFObject;
begin
  Result := ElementByName(AKey).Value;
end;

procedure TPDFDictionary.Write(const AStream: TStream);
begin
  WriteDictionary(-1, AStream);
end;

procedure TPDFDictionary.WriteDictionary(const AObject: Integer;
  const AStream: TStream);
var
  ISize, i, NumImg, NumFnt, BufSize: Integer;
  Value: String;
  M, Buf: TMemoryStream;
  E: TPDFDictionaryItem;
  d: TPDFDictionary;
begin
  if GetE(0).FKey.Name = '' then
    GetE(0).Write(AStream)  // write a charwidth array of a font
  else
  begin
    WriteString('<<' + CRLF, AStream);
    for i := 0 to ElementCount - 1 do GetE(i).Write(AStream);
    NumImg := -1;
    NumFnt := -1;
    for i := 0 to ElementCount - 1 do
    begin
      E := GetE(i);
      if AObject > -1 then
      begin
        if (E.FKey.Name = 'Name') then
        begin
          if (TPDFObject(E.Value) is TPDFName) and
            (TPDFName(E.Value).Name[1] = 'M') then
          begin
            NumImg := StrToInt(Copy(TPDFName(E.Value).Name, 2,
              Length(TPDFName(E.Value).Name) - 1));
            // write image stream length in xobject dictionary
            ISize := Length(Document.Images[NumImg].StreamedMask);
            d := Document.GlobalXRefs[AObject].Dict;
            d.AddInteger('Length', ISize);
            LastElement.Write(AStream);
            case Document.Images[NumImg].FCompressionMask of
              icJPEG: WriteString('/Filter /DCTDecode' + CRLF, AStream);
              icDeflate: WriteString('/Filter /FlateDecode' + CRLF, AStream);
              icNone: ;
            end;
            WriteString('>>', AStream);
            // write image stream in xobject dictionary
            Document.Images[NumImg].WriteMaskStream(AStream);
          end
          else
          if (TPDFObject(E.Value) is TPDFName) and
            (TPDFName(E.Value).Name[1] = 'I') then
          begin
            NumImg := StrToInt(Copy(TPDFName(E.Value).Name, 2,
              Length(TPDFName(E.Value).Name) - 1));
            // write image stream length in xobject dictionary
            ISize := Length(Document.Images[NumImg].StreamedData);
            d := Document.GlobalXRefs[AObject].Dict;
            d.AddInteger('Length', ISize);
            LastElement.Write(AStream);
            case Document.Images[NumImg].FCompression of
              icJPEG: WriteString('/Filter /DCTDecode' + CRLF, AStream);
              icDeflate: WriteString('/Filter /FlateDecode' + CRLF, AStream);
              icNone: ;
            end;
            WriteString('>>', AStream);
            // write image stream in xobject dictionary
            Document.Images[NumImg].WriteImageStream(AStream);
          end;
        end;
        if Pos('Length1', E.FKey.Name) > 0 then
        begin
          Value := E.FKey.Name;
          NumFnt := StrToInt(Copy(Value, Succ(Pos(' ', Value)),
            Length(Value) - Pos(' ', Value)));
          if poSubsetFont in Document.Options then
          begin

            Buf := TMemoryStream.Create;
            try
              // write fontfile stream (could be compressed or not) to a temporary buffer so we can get the size
              BufSize :=
                TPDFEmbeddedFont.WriteEmbeddedSubsetFont(Document,
                NumFnt, Buf);
              Buf.Position := 0;
              // write fontfile stream length in xobject dictionary
              d := Document.GlobalXRefs[AObject].Dict;
              d.AddInteger('Length', BufSize);
              LastElement.Write(AStream);
              WriteString('>>', AStream);
              // write fontfile buffer stream in xobject dictionary
              Buf.SaveToStream(AStream);
            finally
              Buf.Free;
            end;

          end
          else
          begin
            M := TMemoryStream.Create;
            try
              M.LoadFromFile(Document.FontFiles[NumFnt]);
              Buf := TMemoryStream.Create;
              try
                // write fontfile stream (could be compressed or not) to a temporary buffer so we can get the size
                BufSize :=
                  TPDFEmbeddedFont.WriteEmbeddedFont(Document, M, Buf);
                Buf.Position := 0;
                // write fontfile stream length in xobject dictionary
                d := Document.GlobalXRefs[AObject].Dict;
                d.AddInteger('Length', BufSize);
                LastElement.Write(AStream);
                WriteString('>>', AStream);
                // write fontfile buffer stream in xobject dictionary
                Buf.SaveToStream(AStream);
              finally
                Buf.Free;
              end;
            finally
              M.Free;
            end;
          end;
        end;
      end;
    end; { for i... }
  end; { if FElement.Count... }
  if (NumImg = -1) and (NumFnt = -1) then WriteString('>>', AStream);
end; { if/else }

destructor TPDFDictionary.Destroy;
begin
  FreeAndNil(FElements);
  inherited;
end;

constructor TPDFXRef.Create(const ADocument: TPDFDocument);
begin
  inherited Create;
  FOffset := 0;
  FDict := ADocument.CreateDictionary;
  FStream := nil;
end;

procedure TPDFXRef.Write(const AStream: TStream);
begin
  TPDFObject.WriteString(FormatPDFInt(FOffset, 10) + ' ' +
    FormatPDFInt(0, 5) + ' n' + CRLF, AStream);
end;

destructor TPDFXRef.Destroy;
begin
  FreeAndNil(FDict);
  FreeAndNil(FStream);
  inherited;
end;

{ TPDFInfos }

constructor TPDFInfos.Create;
begin
  inherited Create;
  FProducer := 'fpGUI Toolkit 1.4';
  FKeywords := '';
end;

{ TPDFFontNumBaseObject }

constructor TPDFFontNumBaseObject.Create(const ADocument: TPDFDocument;
  const AFontNum: Integer);
begin
  inherited Create(ADocument);
  FFontNum := AFontNum;
end;

{ TPDFToUnicode }

procedure TPDFToUnicode.Write(const AStream: TStream);
var
  lst: TTextMappingList;
  i: Integer;
begin
  lst := Document.Fonts[FontNum].TextMapping;

  WriteString('/CIDInit /ProcSet findresource begin' + CRLF, AStream);
  WriteString('12 dict begin' + CRLF, AStream);
  WriteString('begincmap' + CRLF, AStream);
  WriteString('/CIDSystemInfo' + CRLF, AStream);
  WriteString('<</Registry (Adobe)' + CRLF, AStream);

  if poSubsetFont in Document.Options then
    WriteString('/Ordering (UCS)' + CRLF, AStream)
  else
    WriteString('/Ordering (Identity)' + CRLF, AStream);

  WriteString('/Supplement 0' + CRLF, AStream);
  WriteString('>> def' + CRLF, AStream);

  if poSubsetFont in Document.Options then
    WriteString('/CMapName /Adobe-Identity-UCS def' + CRLF, AStream)
  else
    WriteString(Format('/CMapName /%s def',
      [Document.Fonts[FontNum].FTrueTypeFile.PostScriptName]) + CRLF, AStream);

  WriteString('/CMapType 2 def' + CRLF, AStream);  // 2 = ToUnicode

  // ToUnicode always uses 16-bit CIDs
  WriteString('1 begincodespacerange' + CRLF, AStream);
  WriteString('<0000> <FFFF>' + CRLF, AStream);
  WriteString('endcodespacerange' + CRLF, AStream);

  if poSubsetFont in Document.Options then
  begin
    { TODO: Future Improvement - We can reduce the entries in the beginbfrange
            by actually using ranges for consecutive numbers.
            eg:
                 <0051> <0053> <006E>
              vs
                 <0051> <0051> <006E>
                 <0052> <0052> <006F>
                 <0053> <0053> <0070>
    }
    // use hex values in the output
    WriteString(Format('%d beginbfrange', [lst.Count - 1]) + CRLF, AStream);
    for i := 1 to lst.Count - 1 do
      WriteString(Format('<%s> <%0:s> <%s>',
        [IntToHex(lst[i].GlyphID, 4), IntToHex(lst[i].CharID, 4)]) +
        CRLF, AStream);
    WriteString('endbfrange' + CRLF, AStream);
  end
  else
  begin
    WriteString(Format('%d beginbfchar', [lst.Count]) + CRLF, AStream);
    for i := 0 to lst.Count - 1 do
      WriteString(Format('<%s> <%s>', [IntToHex(lst[i].GlyphID, 4),
        IntToHex(lst[i].CharID, 4)]) + CRLF, AStream);
    WriteString('endbfchar' + CRLF, AStream);
  end;
  WriteString('endcmap' + CRLF, AStream);
  WriteString('CMapName currentdict /CMap defineresource pop' + CRLF, AStream);
  WriteString('end' + CRLF, AStream);
  WriteString('end' + CRLF, AStream);
end;


{ TCIDToGIDMap }

procedure TCIDToGIDMap.Write(const AStream: TStream);
var
  lst: TTextMappingList;
  i: Integer;
  cid, gid: uint16;
  ba: TBytes;
  lMaxCID: Integer;
begin
  lst := Document.Fonts[FontNum].TextMapping;
  lst.Sort;
  lMaxCID := lst.GetMaxGlyphID;
  ba := nil;
  SetLength(ba, (lMaxCID + 1) * 2);
  // initialize array to 0's
  for i := 0 to Length(ba) - 1 do ba[i] := 0;
  for i := 0 to lst.Count - 1 do
  begin
    cid := lst[i].GlyphID;
    gid := lst[i].NewGlyphID;

    ba[2 * cid] := hi(gid); // Byte((gid shr 8) and $FF); //Hi(gid);
    ba[(2 * cid) + 1] := lo(gid); //Byte(gid and $FF); //Lo(gid);
  end;

  AStream.WriteBuffer(ba[0], Length(ba));
  //WriteString(CRLF, AStream);
  SetLength(ba, 0);
end;

{ TPDFCIDSet }

{ CIDSet uses the bits of each byte for optimised storage. }
procedure TPDFCIDSet.Write(const AStream: TStream);
var
  lst: TTextMappingList;
  i: Integer;
  cid, gid: uint16;
  ba: TBytes;
  mask: uint8;
  lSize: Integer;
begin
  lst := Document.Fonts[FontNum].TextMapping;
  lst.Sort;
  lSize := (lst.GetMaxGlyphID div 8) + 1;
  ba := nil;
  SetLength(ba, lSize);
  for i := 0 to lst.Count - 1 do
  begin
    cid := lst[i].GlyphID;
    mask := 1 shl (7 - (cid mod 8));
    if cid = 0 then gid := 0
    else
      gid := cid div 8;
    ba[gid] := ba[gid] or mask;
  end;
  AStream.WriteBuffer(ba[0], Length(ba));
  //WriteString(CRLF, AStream);
  SetLength(ba, 0);
end;

{ TPDFDocument }

{ICC v2 sRGB profile http://www.color.org/srgbprofiles.xalter
This profile is made available by the International Color Consortium, and may be copied, distributed, embedded, made,
used, and sold without restriction. Altered versions of this profile shall have the original identification and copyright
information removed and shall not be misrepresented as the original profile.}

const ICC_sRGB2014: array [1..3024] of byte =
    ($00, $00, $0B, $D0, $00, $00, $00, $00, $02, $00, $00,
    $00, $6D, $6E, $74, $72, $52, $47, $42, $20, $58, $59, $5A,
    $20, $07, $DF, $00, $02, $00, $0F, $00, $00, $00, $00, $00,
    $00, $61, $63, $73, $70, $00, $00, $00, $00, $00, $00, $00,
    $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00,
    $01, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $F6,
    $D6, $00, $01, $00, $00, $00, $00, $D3, $2D, $00, $00, $00,
    $00, $3D, $0E, $B2, $DE, $AE, $93, $97, $BE, $9B, $67, $26,
    $CE, $8C, $0A, $43, $CE, $00, $00, $00, $00, $00, $00, $00,
    $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00,
    $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00,
    $10, $64, $65, $73, $63, $00, $00, $01, $44, $00, $00, $00,
    $63, $62, $58, $59, $5A, $00, $00, $01, $A8, $00, $00, $00,
    $14, $62, $54, $52, $43, $00, $00, $01, $BC, $00, $00, $08,
    $0C, $67, $54, $52, $43, $00, $00, $01, $BC, $00, $00, $08,
    $0C, $72, $54, $52, $43, $00, $00, $01, $BC, $00, $00, $08,
    $0C, $64, $6D, $64, $64, $00, $00, $09, $C8, $00, $00, $00,
    $88, $67, $58, $59, $5A, $00, $00, $0A, $50, $00, $00, $00,
    $14, $6C, $75, $6D, $69, $00, $00, $0A, $64, $00, $00, $00,
    $14, $6D, $65, $61, $73, $00, $00, $0A, $78, $00, $00, $00,
    $24, $62, $6B, $70, $74, $00, $00, $0A, $9C, $00, $00, $00,
    $14, $72, $58, $59, $5A, $00, $00, $0A, $B0, $00, $00, $00,
    $14, $74, $65, $63, $68, $00, $00, $0A, $C4, $00, $00, $00,
    $0C, $76, $75, $65, $64, $00, $00, $0A, $D0, $00, $00, $00,
    $87, $77, $74, $70, $74, $00, $00, $0B, $58, $00, $00, $00,
    $14, $63, $70, $72, $74, $00, $00, $0B, $6C, $00, $00, $00,
    $37, $63, $68, $61, $64, $00, $00, $0B, $A4, $00, $00, $00,
    $2C, $64, $65, $73, $63, $00, $00, $00, $00, $00, $00, $00,
    $09, $73, $52, $47, $42, $32, $30, $31, $34, $00, $00, $00,
    $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00,
    $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00,
    $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00,
    $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00,
    $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00,
    $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00,
    $00, $00, $00, $00, $00, $58, $59, $5A, $20, $00, $00, $00,
    $00, $00, $00, $24, $A0, $00, $00, $0F, $84, $00, $00, $B6,
    $CF, $63, $75, $72, $76, $00, $00, $00, $00, $00, $00, $04,
    $00, $00, $00, $00, $05, $00, $0A, $00, $0F, $00, $14, $00,
    $19, $00, $1E, $00, $23, $00, $28, $00, $2D, $00, $32, $00,
    $37, $00, $3B, $00, $40, $00, $45, $00, $4A, $00, $4F, $00,
    $54, $00, $59, $00, $5E, $00, $63, $00, $68, $00, $6D, $00,
    $72, $00, $77, $00, $7C, $00, $81, $00, $86, $00, $8B, $00,
    $90, $00, $95, $00, $9A, $00, $9F, $00, $A4, $00, $A9, $00,
    $AE, $00, $B2, $00, $B7, $00, $BC, $00, $C1, $00, $C6, $00,
    $CB, $00, $D0, $00, $D5, $00, $DB, $00, $E0, $00, $E5, $00,
    $EB, $00, $F0, $00, $F6, $00, $FB, $01, $01, $01, $07, $01,
    $0D, $01, $13, $01, $19, $01, $1F, $01, $25, $01, $2B, $01,
    $32, $01, $38, $01, $3E, $01, $45, $01, $4C, $01, $52, $01,
    $59, $01, $60, $01, $67, $01, $6E, $01, $75, $01, $7C, $01,
    $83, $01, $8B, $01, $92, $01, $9A, $01, $A1, $01, $A9, $01,
    $B1, $01, $B9, $01, $C1, $01, $C9, $01, $D1, $01, $D9, $01,
    $E1, $01, $E9, $01, $F2, $01, $FA, $02, $03, $02, $0C, $02,
    $14, $02, $1D, $02, $26, $02, $2F, $02, $38, $02, $41, $02,
    $4B, $02, $54, $02, $5D, $02, $67, $02, $71, $02, $7A, $02,
    $84, $02, $8E, $02, $98, $02, $A2, $02, $AC, $02, $B6, $02,
    $C1, $02, $CB, $02, $D5, $02, $E0, $02, $EB, $02, $F5, $03,
    $00, $03, $0B, $03, $16, $03, $21, $03, $2D, $03, $38, $03,
    $43, $03, $4F, $03, $5A, $03, $66, $03, $72, $03, $7E, $03,
    $8A, $03, $96, $03, $A2, $03, $AE, $03, $BA, $03, $C7, $03,
    $D3, $03, $E0, $03, $EC, $03, $F9, $04, $06, $04, $13, $04,
    $20, $04, $2D, $04, $3B, $04, $48, $04, $55, $04, $63, $04,
    $71, $04, $7E, $04, $8C, $04, $9A, $04, $A8, $04, $B6, $04,
    $C4, $04, $D3, $04, $E1, $04, $F0, $04, $FE, $05, $0D, $05,
    $1C, $05, $2B, $05, $3A, $05, $49, $05, $58, $05, $67, $05,
    $77, $05, $86, $05, $96, $05, $A6, $05, $B5, $05, $C5, $05,
    $D5, $05, $E5, $05, $F6, $06, $06, $06, $16, $06, $27, $06,
    $37, $06, $48, $06, $59, $06, $6A, $06, $7B, $06, $8C, $06,
    $9D, $06, $AF, $06, $C0, $06, $D1, $06, $E3, $06, $F5, $07,
    $07, $07, $19, $07, $2B, $07, $3D, $07, $4F, $07, $61, $07,
    $74, $07, $86, $07, $99, $07, $AC, $07, $BF, $07, $D2, $07,
    $E5, $07, $F8, $08, $0B, $08, $1F, $08, $32, $08, $46, $08,
    $5A, $08, $6E, $08, $82, $08, $96, $08, $AA, $08, $BE, $08,
    $D2, $08, $E7, $08, $FB, $09, $10, $09, $25, $09, $3A, $09,
    $4F, $09, $64, $09, $79, $09, $8F, $09, $A4, $09, $BA, $09,
    $CF, $09, $E5, $09, $FB, $0A, $11, $0A, $27, $0A, $3D, $0A,
    $54, $0A, $6A, $0A, $81, $0A, $98, $0A, $AE, $0A, $C5, $0A,
    $DC, $0A, $F3, $0B, $0B, $0B, $22, $0B, $39, $0B, $51, $0B,
    $69, $0B, $80, $0B, $98, $0B, $B0, $0B, $C8, $0B, $E1, $0B,
    $F9, $0C, $12, $0C, $2A, $0C, $43, $0C, $5C, $0C, $75, $0C,
    $8E, $0C, $A7, $0C, $C0, $0C, $D9, $0C, $F3, $0D, $0D, $0D,
    $26, $0D, $40, $0D, $5A, $0D, $74, $0D, $8E, $0D, $A9, $0D,
    $C3, $0D, $DE, $0D, $F8, $0E, $13, $0E, $2E, $0E, $49, $0E,
    $64, $0E, $7F, $0E, $9B, $0E, $B6, $0E, $D2, $0E, $EE, $0F,
    $09, $0F, $25, $0F, $41, $0F, $5E, $0F, $7A, $0F, $96, $0F,
    $B3, $0F, $CF, $0F, $EC, $10, $09, $10, $26, $10, $43, $10,
    $61, $10, $7E, $10, $9B, $10, $B9, $10, $D7, $10, $F5, $11,
    $13, $11, $31, $11, $4F, $11, $6D, $11, $8C, $11, $AA, $11,
    $C9, $11, $E8, $12, $07, $12, $26, $12, $45, $12, $64, $12,
    $84, $12, $A3, $12, $C3, $12, $E3, $13, $03, $13, $23, $13,
    $43, $13, $63, $13, $83, $13, $A4, $13, $C5, $13, $E5, $14,
    $06, $14, $27, $14, $49, $14, $6A, $14, $8B, $14, $AD, $14,
    $CE, $14, $F0, $15, $12, $15, $34, $15, $56, $15, $78, $15,
    $9B, $15, $BD, $15, $E0, $16, $03, $16, $26, $16, $49, $16,
    $6C, $16, $8F, $16, $B2, $16, $D6, $16, $FA, $17, $1D, $17,
    $41, $17, $65, $17, $89, $17, $AE, $17, $D2, $17, $F7, $18,
    $1B, $18, $40, $18, $65, $18, $8A, $18, $AF, $18, $D5, $18,
    $FA, $19, $20, $19, $45, $19, $6B, $19, $91, $19, $B7, $19,
    $DD, $1A, $04, $1A, $2A, $1A, $51, $1A, $77, $1A, $9E, $1A,
    $C5, $1A, $EC, $1B, $14, $1B, $3B, $1B, $63, $1B, $8A, $1B,
    $B2, $1B, $DA, $1C, $02, $1C, $2A, $1C, $52, $1C, $7B, $1C,
    $A3, $1C, $CC, $1C, $F5, $1D, $1E, $1D, $47, $1D, $70, $1D,
    $99, $1D, $C3, $1D, $EC, $1E, $16, $1E, $40, $1E, $6A, $1E,
    $94, $1E, $BE, $1E, $E9, $1F, $13, $1F, $3E, $1F, $69, $1F,
    $94, $1F, $BF, $1F, $EA, $20, $15, $20, $41, $20, $6C, $20,
    $98, $20, $C4, $20, $F0, $21, $1C, $21, $48, $21, $75, $21,
    $A1, $21, $CE, $21, $FB, $22, $27, $22, $55, $22, $82, $22,
    $AF, $22, $DD, $23, $0A, $23, $38, $23, $66, $23, $94, $23,
    $C2, $23, $F0, $24, $1F, $24, $4D, $24, $7C, $24, $AB, $24,
    $DA, $25, $09, $25, $38, $25, $68, $25, $97, $25, $C7, $25,
    $F7, $26, $27, $26, $57, $26, $87, $26, $B7, $26, $E8, $27,
    $18, $27, $49, $27, $7A, $27, $AB, $27, $DC, $28, $0D, $28,
    $3F, $28, $71, $28, $A2, $28, $D4, $29, $06, $29, $38, $29,
    $6B, $29, $9D, $29, $D0, $2A, $02, $2A, $35, $2A, $68, $2A,
    $9B, $2A, $CF, $2B, $02, $2B, $36, $2B, $69, $2B, $9D, $2B,
    $D1, $2C, $05, $2C, $39, $2C, $6E, $2C, $A2, $2C, $D7, $2D,
    $0C, $2D, $41, $2D, $76, $2D, $AB, $2D, $E1, $2E, $16, $2E,
    $4C, $2E, $82, $2E, $B7, $2E, $EE, $2F, $24, $2F, $5A, $2F,
    $91, $2F, $C7, $2F, $FE, $30, $35, $30, $6C, $30, $A4, $30,
    $DB, $31, $12, $31, $4A, $31, $82, $31, $BA, $31, $F2, $32,
    $2A, $32, $63, $32, $9B, $32, $D4, $33, $0D, $33, $46, $33,
    $7F, $33, $B8, $33, $F1, $34, $2B, $34, $65, $34, $9E, $34,
    $D8, $35, $13, $35, $4D, $35, $87, $35, $C2, $35, $FD, $36,
    $37, $36, $72, $36, $AE, $36, $E9, $37, $24, $37, $60, $37,
    $9C, $37, $D7, $38, $14, $38, $50, $38, $8C, $38, $C8, $39,
    $05, $39, $42, $39, $7F, $39, $BC, $39, $F9, $3A, $36, $3A,
    $74, $3A, $B2, $3A, $EF, $3B, $2D, $3B, $6B, $3B, $AA, $3B,
    $E8, $3C, $27, $3C, $65, $3C, $A4, $3C, $E3, $3D, $22, $3D,
    $61, $3D, $A1, $3D, $E0, $3E, $20, $3E, $60, $3E, $A0, $3E,
    $E0, $3F, $21, $3F, $61, $3F, $A2, $3F, $E2, $40, $23, $40,
    $64, $40, $A6, $40, $E7, $41, $29, $41, $6A, $41, $AC, $41,
    $EE, $42, $30, $42, $72, $42, $B5, $42, $F7, $43, $3A, $43,
    $7D, $43, $C0, $44, $03, $44, $47, $44, $8A, $44, $CE, $45,
    $12, $45, $55, $45, $9A, $45, $DE, $46, $22, $46, $67, $46,
    $AB, $46, $F0, $47, $35, $47, $7B, $47, $C0, $48, $05, $48,
    $4B, $48, $91, $48, $D7, $49, $1D, $49, $63, $49, $A9, $49,
    $F0, $4A, $37, $4A, $7D, $4A, $C4, $4B, $0C, $4B, $53, $4B,
    $9A, $4B, $E2, $4C, $2A, $4C, $72, $4C, $BA, $4D, $02, $4D,
    $4A, $4D, $93, $4D, $DC, $4E, $25, $4E, $6E, $4E, $B7, $4F,
    $00, $4F, $49, $4F, $93, $4F, $DD, $50, $27, $50, $71, $50,
    $BB, $51, $06, $51, $50, $51, $9B, $51, $E6, $52, $31, $52,
    $7C, $52, $C7, $53, $13, $53, $5F, $53, $AA, $53, $F6, $54,
    $42, $54, $8F, $54, $DB, $55, $28, $55, $75, $55, $C2, $56,
    $0F, $56, $5C, $56, $A9, $56, $F7, $57, $44, $57, $92, $57,
    $E0, $58, $2F, $58, $7D, $58, $CB, $59, $1A, $59, $69, $59,
    $B8, $5A, $07, $5A, $56, $5A, $A6, $5A, $F5, $5B, $45, $5B,
    $95, $5B, $E5, $5C, $35, $5C, $86, $5C, $D6, $5D, $27, $5D,
    $78, $5D, $C9, $5E, $1A, $5E, $6C, $5E, $BD, $5F, $0F, $5F,
    $61, $5F, $B3, $60, $05, $60, $57, $60, $AA, $60, $FC, $61,
    $4F, $61, $A2, $61, $F5, $62, $49, $62, $9C, $62, $F0, $63,
    $43, $63, $97, $63, $EB, $64, $40, $64, $94, $64, $E9, $65,
    $3D, $65, $92, $65, $E7, $66, $3D, $66, $92, $66, $E8, $67,
    $3D, $67, $93, $67, $E9, $68, $3F, $68, $96, $68, $EC, $69,
    $43, $69, $9A, $69, $F1, $6A, $48, $6A, $9F, $6A, $F7, $6B,
    $4F, $6B, $A7, $6B, $FF, $6C, $57, $6C, $AF, $6D, $08, $6D,
    $60, $6D, $B9, $6E, $12, $6E, $6B, $6E, $C4, $6F, $1E, $6F,
    $78, $6F, $D1, $70, $2B, $70, $86, $70, $E0, $71, $3A, $71,
    $95, $71, $F0, $72, $4B, $72, $A6, $73, $01, $73, $5D, $73,
    $B8, $74, $14, $74, $70, $74, $CC, $75, $28, $75, $85, $75,
    $E1, $76, $3E, $76, $9B, $76, $F8, $77, $56, $77, $B3, $78,
    $11, $78, $6E, $78, $CC, $79, $2A, $79, $89, $79, $E7, $7A,
    $46, $7A, $A5, $7B, $04, $7B, $63, $7B, $C2, $7C, $21, $7C,
    $81, $7C, $E1, $7D, $41, $7D, $A1, $7E, $01, $7E, $62, $7E,
    $C2, $7F, $23, $7F, $84, $7F, $E5, $80, $47, $80, $A8, $81,
    $0A, $81, $6B, $81, $CD, $82, $30, $82, $92, $82, $F4, $83,
    $57, $83, $BA, $84, $1D, $84, $80, $84, $E3, $85, $47, $85,
    $AB, $86, $0E, $86, $72, $86, $D7, $87, $3B, $87, $9F, $88,
    $04, $88, $69, $88, $CE, $89, $33, $89, $99, $89, $FE, $8A,
    $64, $8A, $CA, $8B, $30, $8B, $96, $8B, $FC, $8C, $63, $8C,
    $CA, $8D, $31, $8D, $98, $8D, $FF, $8E, $66, $8E, $CE, $8F,
    $36, $8F, $9E, $90, $06, $90, $6E, $90, $D6, $91, $3F, $91,
    $A8, $92, $11, $92, $7A, $92, $E3, $93, $4D, $93, $B6, $94,
    $20, $94, $8A, $94, $F4, $95, $5F, $95, $C9, $96, $34, $96,
    $9F, $97, $0A, $97, $75, $97, $E0, $98, $4C, $98, $B8, $99,
    $24, $99, $90, $99, $FC, $9A, $68, $9A, $D5, $9B, $42, $9B,
    $AF, $9C, $1C, $9C, $89, $9C, $F7, $9D, $64, $9D, $D2, $9E,
    $40, $9E, $AE, $9F, $1D, $9F, $8B, $9F, $FA, $A0, $69, $A0,
    $D8, $A1, $47, $A1, $B6, $A2, $26, $A2, $96, $A3, $06, $A3,
    $76, $A3, $E6, $A4, $56, $A4, $C7, $A5, $38, $A5, $A9, $A6,
    $1A, $A6, $8B, $A6, $FD, $A7, $6E, $A7, $E0, $A8, $52, $A8,
    $C4, $A9, $37, $A9, $A9, $AA, $1C, $AA, $8F, $AB, $02, $AB,
    $75, $AB, $E9, $AC, $5C, $AC, $D0, $AD, $44, $AD, $B8, $AE,
    $2D, $AE, $A1, $AF, $16, $AF, $8B, $B0, $00, $B0, $75, $B0,
    $EA, $B1, $60, $B1, $D6, $B2, $4B, $B2, $C2, $B3, $38, $B3,
    $AE, $B4, $25, $B4, $9C, $B5, $13, $B5, $8A, $B6, $01, $B6,
    $79, $B6, $F0, $B7, $68, $B7, $E0, $B8, $59, $B8, $D1, $B9,
    $4A, $B9, $C2, $BA, $3B, $BA, $B5, $BB, $2E, $BB, $A7, $BC,
    $21, $BC, $9B, $BD, $15, $BD, $8F, $BE, $0A, $BE, $84, $BE,
    $FF, $BF, $7A, $BF, $F5, $C0, $70, $C0, $EC, $C1, $67, $C1,
    $E3, $C2, $5F, $C2, $DB, $C3, $58, $C3, $D4, $C4, $51, $C4,
    $CE, $C5, $4B, $C5, $C8, $C6, $46, $C6, $C3, $C7, $41, $C7,
    $BF, $C8, $3D, $C8, $BC, $C9, $3A, $C9, $B9, $CA, $38, $CA,
    $B7, $CB, $36, $CB, $B6, $CC, $35, $CC, $B5, $CD, $35, $CD,
    $B5, $CE, $36, $CE, $B6, $CF, $37, $CF, $B8, $D0, $39, $D0,
    $BA, $D1, $3C, $D1, $BE, $D2, $3F, $D2, $C1, $D3, $44, $D3,
    $C6, $D4, $49, $D4, $CB, $D5, $4E, $D5, $D1, $D6, $55, $D6,
    $D8, $D7, $5C, $D7, $E0, $D8, $64, $D8, $E8, $D9, $6C, $D9,
    $F1, $DA, $76, $DA, $FB, $DB, $80, $DC, $05, $DC, $8A, $DD,
    $10, $DD, $96, $DE, $1C, $DE, $A2, $DF, $29, $DF, $AF, $E0,
    $36, $E0, $BD, $E1, $44, $E1, $CC, $E2, $53, $E2, $DB, $E3,
    $63, $E3, $EB, $E4, $73, $E4, $FC, $E5, $84, $E6, $0D, $E6,
    $96, $E7, $1F, $E7, $A9, $E8, $32, $E8, $BC, $E9, $46, $E9,
    $D0, $EA, $5B, $EA, $E5, $EB, $70, $EB, $FB, $EC, $86, $ED,
    $11, $ED, $9C, $EE, $28, $EE, $B4, $EF, $40, $EF, $CC, $F0,
    $58, $F0, $E5, $F1, $72, $F1, $FF, $F2, $8C, $F3, $19, $F3,
    $A7, $F4, $34, $F4, $C2, $F5, $50, $F5, $DE, $F6, $6D, $F6,
    $FB, $F7, $8A, $F8, $19, $F8, $A8, $F9, $38, $F9, $C7, $FA,
    $57, $FA, $E7, $FB, $77, $FC, $07, $FC, $98, $FD, $29, $FD,
    $BA, $FE, $4B, $FE, $DC, $FF, $6D, $FF, $FF, $64, $65, $73,
    $63, $00, $00, $00, $00, $00, $00, $00, $2E, $49, $45, $43,
    $20, $36, $31, $39, $36, $36, $2D, $32, $2D, $31, $20, $44,
    $65, $66, $61, $75, $6C, $74, $20, $52, $47, $42, $20, $43,
    $6F, $6C, $6F, $75, $72, $20, $53, $70, $61, $63, $65, $20,
    $2D, $20, $73, $52, $47, $42, $00, $00, $00, $00, $00, $00,
    $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00,
    $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00,
    $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00,
    $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00,
    $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00,
    $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00,
    $00, $58, $59, $5A, $20, $00, $00, $00, $00, $00, $00, $62,
    $99, $00, $00, $B7, $85, $00, $00, $18, $DA, $58, $59, $5A,
    $20, $00, $00, $00, $00, $00, $00, $00, $00, $00, $50, $00,
    $00, $00, $00, $00, $00, $6D, $65, $61, $73, $00, $00, $00,
    $00, $00, $00, $00, $01, $00, $00, $00, $00, $00, $00, $00,
    $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00,
    $00, $00, $00, $00, $02, $58, $59, $5A, $20, $00, $00, $00,
    $00, $00, $00, $00, $9E, $00, $00, $00, $A4, $00, $00, $00,
    $87, $58, $59, $5A, $20, $00, $00, $00, $00, $00, $00, $6F,
    $A2, $00, $00, $38, $F5, $00, $00, $03, $90, $73, $69, $67,
    $20, $00, $00, $00, $00, $43, $52, $54, $20, $64, $65, $73,
    $63, $00, $00, $00, $00, $00, $00, $00, $2D, $52, $65, $66,
    $65, $72, $65, $6E, $63, $65, $20, $56, $69, $65, $77, $69,
    $6E, $67, $20, $43, $6F, $6E, $64, $69, $74, $69, $6F, $6E,
    $20, $69, $6E, $20, $49, $45, $43, $20, $36, $31, $39, $36,
    $36, $2D, $32, $2D, $31, $00, $00, $00, $00, $00, $00, $00,
    $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00,
    $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00,
    $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00,
    $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00,
    $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00,
    $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00,
    $00, $58, $59, $5A, $20, $00, $00, $00, $00, $00, $00, $F6,
    $D6, $00, $01, $00, $00, $00, $00, $D3, $2D, $74, $65, $78,
    $74, $00, $00, $00, $00, $43, $6F, $70, $79, $72, $69, $67,
    $68, $74, $20, $49, $6E, $74, $65, $72, $6E, $61, $74, $69,
    $6F, $6E, $61, $6C, $20, $43, $6F, $6C, $6F, $72, $20, $43,
    $6F, $6E, $73, $6F, $72, $74, $69, $75, $6D, $2C, $20, $32,
    $30, $31, $35, $00, $00, $73, $66, $33, $32, $00, $00, $00,
    $00, $00, $01, $0C, $44, $00, $00, $05, $DF, $FF, $FF, $F3,
    $26, $00, $00, $07, $94, $00, $00, $FD, $8F, $FF, $FF, $FB,
    $A1, $FF, $FF, $FD, $A2, $00, $00, $03, $DB, $00, $00, $C0, $75);

constructor TPDFDocument.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FFontFiles := TStringList.Create;
  FLineStyleDefs := CreateLineStyles;
  FSections := CreateSectionList;
  FFonts := CreateFontDefs;
  FInfos := CreatePDFInfos;
  FImages := CreatePDFImages;
  FPages := CreatePDFPages;
  FPreferences := True;
  FPageLayout := lSingle;
  FDefaultPaperType := ptA4;
  FDefaultOrientation := ppoPortrait;
  FZoomValue := '100';
  FOptions := [poCompressFonts, poCompressImages];
  FUnitOfMeasure := uomMillimeters;
  FLineCapStyle := plcsRoundCap;
end;

function TPDFDocument.AddFont(AName: String): Integer;
var
  F: TPDFFont;
begin
  { reuse existing font definition if it exists }
  Result := Fonts.FindFont(AName);
  if Result >= 0 then Exit;
  F := Fonts.AddFontDef;
  F.Name := AName;
  F.IsStdFont := True;
  Result := Fonts.Count - 1;
end;

function TPDFDocument.AddFont(AFontFile: String; AName: String): Integer;
var
  F: TPDFFont;
  lFName: String;
begin
  { reuse existing font definition if it exists }
  Result := Fonts.FindFont(AName);
  if Result >= 0 then Exit;
  F := Fonts.AddFontDef;
  if ExtractFilePath(AFontFile) <> '' then
    // assume AFontFile is the full path to the TTF file
    lFName := AFontFile
  else
    // assume it's just the TTF filename
    lFName := IncludeTrailingPathDelimiter(FontDirectory) + AFontFile;
  F.FontFile := lFName;
  F.Name := AName;
  F.IsStdFont := False;
  Result := Fonts.Count - 1;
end;

procedure TPDFDocument.AddFontNameToPages(const AName: String; ANum: Integer);
var
  i: Integer;
  ADict: TPDFDictionary;
begin
  for i := 1 to GlobalXRefCount - 1 do
  begin
    ADict := GlobalXRefs[i].Dict;
    if (ADict.ElementCount > 0) then
      if (ADict.Values[0] is TPDFName) and
        ((ADict.Values[0] as TPDFName).Name = 'Page') then
      begin
        ADict := ADict.ValueByName('Resources') as TPDFDictionary;
        ADict := ADict.ValueByName('Font') as TPDFDictionary;
        ADict.AddReference(AName, ANum);
      end;
  end;
end;

function TPDFDocument.AddGlobalXRef(AXRef: TPDFXRef): Integer;
begin
  Result := FGlobalXRefs.Add(AXRef);
end;

function TPDFDocument.AddLineStyleDef(ALineWidth: TPDFFloat;
  AColor: TARGBColor; APenStyle: TPDFPenStyle): Integer;
var
  F: TPDFLineStyleDef;
begin
  F := FLineStyleDefs.AddLineStyleDef;
  F.LineWidth := ALineWidth;
  F.Color := AColor;
  F.PenStyle := APenStyle;
  Result := FLineStyleDefs.Count - 1;
end;

procedure TPDFDocument.AddOutputIntent(
  const Subtype, OutputConditionIdentifier, Info: String; ICCProfile: TStream);
var
  OutputIntents: TPDFObject;
  OIDict: TPDFDictionary;
  OIRef: Integer;
  Profile: TPDFXRef;
begin
  OIRef := GlobalXRefCount;
  OIDict := CreateGlobalXRef.Dict;
  OIDict.AddName('Type', 'OutputIntent');
  OIDict.AddName('S', Subtype);
  OIDict.AddString('OutputConditionIdentifier', OutputConditionIdentifier);
  if Info <> '' then OIDict.AddString('Info', Info);
  if Assigned(ICCProfile) then
  begin
    Profile := CreateGlobalXRef;
    Profile.Dict.AddInteger('N', 3);
    Profile.FStream := CreateStream(True);
    Profile.FStream.AddItem(TPDFMemoryStream.Create(Self, ICCProfile));
    OIDict.AddReference('DestOutputProfile', GlobalXRefCount - 1);
  end;

  OutputIntents := GlobalXRefs[Catalogue].Dict.FindValue('OutputIntents');
  if not Assigned(OutputIntents) then
  begin
    OutputIntents := CreateArray;
    GlobalXRefs[Catalogue].Dict.AddElement('OutputIntents', OutputIntents);
  end;
  (OutputIntents as TPDFArray).AddItem(CreateReference(OIRef));
end;

procedure TPDFDocument.AddPDFA1sRGBOutputIntent;
var
  st: TMemoryStream;
begin
  st := TMemoryStream.Create;
  try
    st.SetSize(High(ICC_sRGB2014));
    st.Write(ICC_sRGB2014[1], High(ICC_sRGB2014));
    AddOutputIntent('GTS_PDFA1', 'Custom', 'sRGB', st);
    //GTS_PDFA1 required for PDF/A
  finally
    st.Free;
  end;
end;

procedure TPDFDocument.CreateAnnotEntries(const APageNum: Integer;
  const APageDict: TPDFDictionary);
var
  i: Integer;
  refnum: Integer;
  ar: TPDFArray;
begin
  if GetTotalAnnotsCount = 0 then Exit;
  ar := CreateArray;
  APageDict.AddElement('Annots', ar);
  for i := 0 to Pages[APageNum].Annots.Count - 1 do
  begin
    refnum := CreateAnnotEntry(APageNum, i);
    ar.AddItem(CreateReference(refnum));
  end;
end;

function TPDFDocument.CreateAnnotEntry(
  const APageNum, AnnotNum: Integer): Integer;
var
  lDict, ADict: TPDFDictionary;
  an: TPDFAnnot;
  ar: TPDFArray;
  lXRef: TPDFXRef;
  S: String;
begin
  an := Pages[APageNum].Annots[AnnotNum];
  lXRef := CreateGlobalXRef;
  lDict := lXRef.Dict;
  lDict.AddName('Type', 'Annot');
  lDict.AddName('Subtype', 'Link');
  { Invert link on click - PDF 1.3 spec pg.410. It is the default value, but
    some PDF viewers don't apply that if not explicity specified. }
  lDict.AddName('H', 'I');

  { Border array consists of 3 or 4 values. The first three elements describe
    the horizontal corner radius, the vertical corner radius and the border
    width. A 0 border width means no border is drawn. The optional 4th element
    is an array defining a dash pattern. For example:  /Border [16 16 2 [2 1]] }
  ar := CreateArray;
  lDict.AddElement('Border', ar);
  if an.FBorder then S := '1'
  else
    S := '0';
  ar.AddFreeFormArrayValues('0 0 ' + S);

  ar := CreateArray;
  lDict.AddElement('Rect', ar);
  S := ar.FloatStr(an.FLeft);
  S := S + ' ' + ar.FloatStr(an.FBottom);
  S := S + ' ' + ar.FloatStr(an.FLeft + an.FWidth);
  S := S + ' ' + ar.FloatStr(an.FBottom + an.FHeight);
  ar.AddFreeFormArrayValues(S);

  ADict := CreateDictionary;
  lDict.AddElement('A', ADict);
  ADict.AddName('Type', 'Action');
  ADict.AddName('S', 'URI');
  ADict.AddString('URI', an.FURI);

  Result := GlobalXRefCount - 1;
end;

function TPDFDocument.CreateArray: TPDFArray;
begin
  Result := TPDFArray.Create(Self);
end;

function TPDFDocument.CreateBoolean(AValue: Boolean): TPDFBoolean;
begin
  Result := TPDFBoolean.Create(Self, AValue);
end;

function TPDFDocument.CreateCatalogEntry: Integer;
var
  CDict: TPDFDictionary;
begin
  CDict := CreateGlobalXRef.Dict;
  Trailer.AddReference('Root', GlobalXRefCount - 1);
  CDict.AddName('Type', 'Catalog');
  CDict.AddName('PageLayout', PageLayoutNames[FPageLayout]);
  CDict.AddElement('OpenAction', CreateArray);
  Result := GlobalXRefCount - 1;
end;

procedure TPDFDocument.CreateCIDSet(const AFontNum: Integer);
var
  lXRef: TPDFXRef;
begin
  lXRef := CreateGlobalXRef;
  lXRef.FStream := CreateStream(True);
  lXRef.FStream.AddItem(TPDFCIDSet.Create(Self, AFontNum));
end;

function TPDFDocument.CreateCIDToGIDMap(const AFontNum: Integer): Integer;
var
  lXRef: TPDFXRef;
begin
  lXRef := CreateGlobalXRef;
  Result := GlobalXRefCount - 1;

  lXRef.FStream := CreateStream(True);
  lXRef.FStream.AddItem(TCIDToGIDMap.Create(Self, AFontNum));
end;

function TPDFDocument.CreateColor(AColor: TARGBColor;
  AStroke: Boolean): TPDFColor;
begin
  Result := TPDFColor.Create(Self, AStroke, AColor);
end;

function TPDFDocument.CreateContentsEntry(const APageNum: Integer): Integer;
var
  Contents: TPDFXRef;
  i: Integer;
begin
  Contents := CreateGlobalXRef;
  Contents.FStream := CreateStream(False);
  Result := GlobalXRefCount - 1;
  { TODO: This is terrible code. See if we can make a better plan getting hold
          of the reference to the Page dictionary. }
  i := 2 + Pages[APageNum].Annots.Count; // + GetTotalAnnotsCount;
  GlobalXRefs[GlobalXRefCount - i].Dict.AddReference('Contents', Result);
end;

function TPDFDocument.CreateDictionary: TPDFDictionary;
begin
  Result := TPDFDictionary.Create(Self);
end;

function TPDFDocument.CreateEmbeddedFont(const APage: TPDFPage;
  AFontIndex, AFontSize: Integer): TPDFEmbeddedFont;
begin
  Result := TPDFEmbeddedFont.Create(Self, APage, AFontIndex,
    IntToStr(AFontSize));
end;

function TPDFDocument.CreateEmbeddedFontSized(const APage: TPDFPage;
  AFontIndex: Integer; ASize: double): TPDFEmbeddedFont;
var
  FS: TFormatSettings;
  T: String;
begin
  FS := DefaultFormatSettings;
  FS.DecimalSeparator := '.';
  { Hundredths of a point, without trailing zeros: "10.5", "10.25", "12". }
  T := FloatToStrF(ASize, ffFixed, 15, 2, FS);
  if Pos('.', T) > 0 then
  begin
    while T[Length(T)] = '0' do Delete(T, Length(T), 1);
    if T[Length(T)] = '.' then Delete(T, Length(T), 1);
  end;
  Result := TPDFEmbeddedFont.Create(Self, APage, AFontIndex, T);
end;

function TPDFDocument.CreateFontDefs: TPDFFontDefs;
begin
  Result := TPDFFontDefs.Create(TPDFFont);
end;

procedure TPDFDocument.CreateFontDescriptor(const EmbeddedFontNum: Integer);
var
  Arr: TPDFArray;
  FDict: TPDFDictionary;
begin
  FDict := CreateGlobalXRef.Dict;
  FDict.AddName('Type', 'FontDescriptor');

  if poSubsetFont in Options then
  begin
    FDict.AddName('FontName', GetFontNamePrefix(EmbeddedFontNum) +
      Fonts[EmbeddedFontNum].Name);
    FDict.AddInteger('Flags', 4);
  end
  else
  begin
    FDict.AddName('FontName', Fonts[EmbeddedFontNum].Name);
    FDict.AddName('FontFamily',
      Fonts[EmbeddedFontNum].FTrueTypeFile.FamilyName);
    FDict.AddInteger('Flags', 32);
  end;

  FDict.AddInteger('Ascent', Fonts[EmbeddedFontNum].FTrueTypeFile.Ascender);
  FDict.AddInteger('Descent', Fonts[EmbeddedFontNum].FTrueTypeFile.Descender);
  FDict.AddInteger('CapHeight',
    Fonts[EmbeddedFontNum].FTrueTypeFile.CapHeight);
  Arr := CreateArray;
  FDict.AddElement('FontBBox', Arr);
  Arr.AddIntArray(Fonts[EmbeddedFontNum].FTrueTypeFile.BBox);
  FDict.AddInteger('ItalicAngle',
    trunc(Fonts[EmbeddedFontNum].FTrueTypeFile.ItalicAngle));
  FDict.AddInteger('StemV', Fonts[EmbeddedFontNum].FTrueTypeFile.StemV);
  FDict.AddInteger('MissingWidth',
    Fonts[EmbeddedFontNum].FTrueTypeFile.MissingWidth);
  if not (poNoEmbeddedFonts in Options) then
  begin
    FDict.AddReference('FontFile2', GlobalXRefCount);
    CreateFontFileEntry(EmbeddedFontNum);

    if poSubsetFont in Options then
    begin
      // todo /CIDSet reference
      FDict.AddReference('CIDSet', GlobalXRefCount);
      CreateCIDSet(EmbeddedFontNum);
    end;
  end;
end;

procedure TPDFDocument.CreateFontEntries;
var
  i: Integer;
  NumFont: Integer;
  FontName: String;
begin
  // select the font type
  NumFont := 0;
  for i := 0 to Fonts.Count - 1 do
  begin
    FontName := Fonts[i].Name;

    if IsStandardPDFFont(FontName) then CreateStdFont(FontName, NumFont)
    else if LoadFont(Fonts[i]) then
    begin
      if poSubsetFont in Options then Fonts[i].GenerateSubsetFont;
      CreateTTFFont(NumFont);
    end
    else
      CreateTp1Font(NumFont);  // not implemented yet

    Inc(NumFont);
  end;
end;

procedure TPDFDocument.CreateFontFileEntry(const AFontNum: Integer);
var
  FDict: TPDFDictionary;
  Len: Integer;
begin
  FDict := CreateGlobalXRef.Dict;
  if poCompressFonts in Options then FDict.AddName('Filter', 'FlateDecode');
  if poSubsetFont in Options then Len := Fonts[AFontNum].SubsetFont.Size
  else
    Len := Fonts[AFontNum].FTrueTypeFile.OriginalSize;
  FDict.AddInteger('Length1 ' + IntToStr(AFontNum), Len);
end;

function TPDFDocument.CreateGlobalXRef: TPDFXRef;
begin
  Result := Self.CreateXRef;
  AddGlobalXRef(Result);
end;

function TPDFDocument.CreateImage(
  const ALeft, ABottom, AWidth, AHeight: TPDFFloat;
  ANumber: Integer): TPDFImage;
begin
  Result := TPDFImage.Create(Self, ALeft, ABottom, AWidth, AHeight, ANumber);
end;

procedure TPDFDocument.CreateImageEntries;
var
  i: Integer;
  IDict: TPDFDictionary;
begin
  for i := 0 to Images.Count - 1 do
  begin
    CreateImageEntry(Images[i].Width, Images[i].Height, i, IDict);
    if Images[i].HasMask then
      CreateImageMaskEntry(Images[i].Width, Images[i].Height, i, IDict);
  end;
end;

procedure TPDFDocument.CreateImageEntry(ImgWidth, ImgHeight, NumImg: Integer;
  out ImageDict: TPDFDictionary);
var
  n: TPDFName;
  ADict: TPDFDictionary;
  i: Integer;
  lXRef: Integer;
begin
  lXRef := GlobalXRefCount; // reference to be used later

  ImageDict := CreateGlobalXRef.Dict;
  ImageDict.AddName('Type', 'XObject');
  ImageDict.AddName('Subtype', 'Image');
  ImageDict.AddInteger('Width', ImgWidth);
  ImageDict.AddInteger('Height', ImgHeight);
  ImageDict.AddName('ColorSpace', 'DeviceRGB');
  ImageDict.AddInteger('BitsPerComponent', 8);
  n := CreateName('I' + IntToStr(NumImg)); // Needed later
  ImageDict.AddElement('Name', n);

  // now find where we must add the image xref - we are looking for "Resources"
  for i := 1 to GlobalXRefCount - 1 do
  begin
    ADict := GlobalXRefs[i].Dict;
    if ADict.ElementCount > 0 then
    begin
      if (ADict.Values[0] is TPDFName) and
        ((ADict.Values[0] as TPDFName).Name = 'Page') then
      begin
        ADict := ADict.ValueByName('Resources') as TPDFDictionary;
        ADict := TPDFDictionary(ADict.FindValue('XObject'));
        if Assigned(ADict) then
        begin
          ADict.AddReference(n.Name, lXRef);
        end;
      end;
    end;
  end;
end;

procedure TPDFDocument.CreateImageMaskEntry(ImgWidth, ImgHeight,
  NumImg: Integer;
  ImageDict: TPDFDictionary);
var
  n: TPDFName;
  MDict: TPDFDictionary;
  lXRef: Integer;
begin
  lXRef := GlobalXRefCount; // reference to be used later

  MDict := CreateGlobalXRef.Dict;
  MDict.AddName('Type', 'XObject');
  MDict.AddName('Subtype', 'Image');
  MDict.AddInteger('Width', ImgWidth);
  MDict.AddInteger('Height', ImgHeight);
  MDict.AddName('ColorSpace', 'DeviceGray');
  MDict.AddInteger('BitsPerComponent', 8);
  n := CreateName('M' + IntToStr(NumImg)); // Needed later
  MDict.AddElement('Name', n);
  ImageDict.AddReference('SMask', lXRef);
end;

procedure TPDFDocument.CreateInfoEntry(UseUTF16: Boolean);
var
  IDict: TPDFDictionary;

  procedure DoEntry(AName, AValue: String; NoUnicode: Boolean = False);
  begin
    if AValue = '' then Exit;
    if UseUTF16 and not NoUnicode then
      IDict.AddString(AName, UTF8Decode(AValue))
    else
      IDict.AddString(AName, AValue);
  end;

begin
  IDict := CreateGlobalXRef.Dict;
  Trailer.AddReference('Info', GlobalXRefCount - 1);
  (Trailer.ValueByName('Size') as TPDFInteger).Value := GlobalXRefCount;
  DoEntry('Title', Infos.Title);
  DoEntry('Author', Infos.Author);
  DoEntry('Creator', Infos.ApplicationName);
  DoEntry('Producer', Infos.Producer);
  DoEntry('CreationDate', DateToPdfDate(Infos.CreationDate), True);
  DoEntry('Keywords', Infos.Keywords);
end;

function TPDFDocument.CreateInteger(AValue: Integer): TPDFInteger;
begin
  Result := TPDFInteger.Create(Self, AValue);
end;

function TPDFDocument.CreateLineStyle(APenStyle: TPDFPenStyle;
  const ALineWidth: TPDFFloat): TPDFLineStyle;
begin
  Result := TPDFLineStyle.Create(Self, APenStyle, 0, ALineWidth);
end;

function TPDFDocument.CreateLineStyles: TPDFLineStyleDefs;
begin
  Result := TPDFLineStyleDefs.Create(TPDFLineStyleDef);
end;

procedure TPDFDocument.CreateMetadataEntry;
var
  lXRef: TPDFXRef;
begin
  lXRef := CreateGlobalXRef;
  lXRef.Dict.AddName('Type', 'Metadata');
  lXRef.Dict.AddName('Subtype', 'XML');
  lXRef.FStream := CreateStream(True);
  lXRef.FStream.AddItem(TXMPStream.Create(Self));
  lXRef.FStream.CompressionProhibited := True;

  GlobalXRefs[Catalogue].Dict.AddReference('Metadata', GlobalXRefCount - 1);
end;

function TPDFDocument.CreateName(AValue: String;
  const AMustEscape: Boolean = True): TPDFName;
begin
  Result := TPDFName.Create(Self, AValue, AMustEscape);
end;

function TPDFDocument.CreateOutlineEntry(Parent, SectNo, PageNo: Integer;
  ATitle: String): Integer;
var
  ODict: TPDFDictionary;
  S: String;
begin
  ODict := CreateGlobalXRef.Dict;
  S := ATitle;
  if (S = '') then S := 'Section ' + IntToStr(SectNo);
  if (PageNo > -1) then S := S + ' Page ' + IntToStr(PageNo);
  ODict.AddString('Title', S);
  ODict.AddReference('Parent', Parent);
  ODict.AddInteger('Count', 0);
  ODict.AddElement('Dest', CreateArray);
  Result := GlobalXRefCount - 1;
end;

function TPDFDocument.CreateOutlines: Integer;
var
  ODict: TPDFDictionary;
begin
  ODict := CreateGlobalXRef.Dict;
  ODict.AddName('Type', 'Outlines');
  ODict.AddInteger('Count', 0);
  Result := GlobalXRefCount - 1;
end;

function TPDFDocument.CreatePageEntry(Parent, PageNum: Integer): Integer;
var
  PDict, ADict: TPDFDictionary;
  Arr: TPDFArray;
  PP: TPDFPage;
begin
  // add xref entry
  PP := Pages[PageNum];
  PDict := CreateGlobalXRef.Dict;

  PDict.AddName('Type', 'Page');
  PDict.AddReference('Parent', Parent);
  ADict := GlobalXRefs[Parent].Dict;
  (ADict.ValueByName('Count') as TPDFInteger).Inc;
  (ADict.ValueByName('Kids') as TPDFArray).AddItem(
    CreateReference(GlobalXRefCount - 1));
  Arr := CreateArray;
  Arr.AddItem(CreateInteger(0));
  Arr.AddItem(CreateInteger(0));
  Arr.AddItem(CreateInteger(PP.Paper.W));
  Arr.AddItem(CreateInteger(PP.Paper.H));
  PDict.AddElement('MediaBox', Arr);
  CreateAnnotEntries(PageNum, PDict);
  ADict := CreateDictionary;
  PDict.AddElement('Resources', ADict);
  Arr := CreateArray; // procset
  ADict.AddElement('ProcSet', Arr);
  Arr.AddItem(CreateName('PDF'));
  Arr.AddItem(CreateName('Text'));
  Arr.AddItem(CreateName('ImageC'));
  if (Fonts.Count > 0) then ADict.AddElement('Font', CreateDictionary);
  if PP.HasImages then ADict.AddElement('XObject', CreateDictionary);

  Result := GlobalXRefCount - 1;
end;

function TPDFDocument.CreatePagesEntry(Parent: Integer): Integer;
var
  EDict, ADict: TPDFDictionary;
begin
  EDict := CreateGlobalXRef.Dict;
  Result := GlobalXRefCount - 1;
  EDict.AddName('Type', 'Pages');
  EDict.AddElement('Kids', CreateArray);
  EDict.AddInteger('Count', 0);
  if Parent = 0 then GlobalXRefByName('Catalog').Dict.AddReference(
      'Pages', Result)
  else
  begin
    EDict.AddReference('Parent', Parent);
    ADict := GlobalXRefs[Parent].Dict;
    (ADict.ValueByName('Count') as TPDFInteger).Inc;
    (ADict.ValueByName('Kids') as TPDFArray).AddItem(CreateReference(Result));
  end;
end;

procedure TPDFDocument.CreatePageStream(APage: TPDFPage; PageNum: Integer);
var
  i: Integer;
  PageStream: TPDFStream;
begin
  PageStream := GlobalXRefs[PageNum].FStream;
  for i := 0 to APage.ObjectCount - 1 do
  begin
    PageStream.AddItem(APage.Objects[i]);
  end;
end;

function TPDFDocument.CreatePDFImages: TPDFImages;
begin
  Result := TPDFImages.Create(Self, TPDFImageItem);
end;

function TPDFDocument.CreatePDFInfos: TPDFInfos;
begin
  Result := TPDFInfos.Create;
end;

function TPDFDocument.CreatePDFPages: TPDFPages;
begin
  Result := TPDFPages.Create(Self);
end;

procedure TPDFDocument.CreatePreferencesEntry;
var
  VDict: TPDFDictionary;
begin
  VDict := CreateGlobalXRef.Dict;
  VDict.AddName('Type', 'ViewerPreferences');
  VDict.AddElement('FitWindow', CreateBoolean(True));
  VDict := GlobalXRefByName('Catalog').Dict;
  VDict.AddReference('ViewerPreferences', GlobalXRefCount - 1);
end;

function TPDFDocument.CreateRectangle(const X, Y, W, H, ALineWidth: TPDFFloat;
  const AFill, AStroke: Boolean): TPDFRectangle;
begin
  Result := TPDFRectangle.Create(Self, X, Y, W, H, ALineWidth, AFill, AStroke);
end;

function TPDFDocument.CreateReference(AValue: Integer): TPDFReference;
begin
  Result := TPDFReference.Create(Self, AValue);
end;

procedure TPDFDocument.CreateRefTable;
begin
  FGlobalXRefs := TFPObjectList.Create;
  FGlobalXRefs.Add(CreateXRef);
end;

function TPDFDocument.CreateRoundedRectangle(
  const X, Y, W, H, ARadius, ALineWidth: TPDFFloat;
  const AFill, AStroke: Boolean): TPDFRoundedRectangle;
begin
  Result := TPDFRoundedRectangle.Create(Self, X, Y, W, H, ARadius,
    ALineWidth, AFill, AStroke);
end;

function TPDFDocument.CreateSectionList: TPDFSectionList;
begin
  Result := TPDFSectionList.Create(TPDFSection);
end;

function TPDFDocument.CreateSectionOutLine(
  const SectionIndex, OutLineRoot, ParentOutLine, NextSect,
  PrevSect: Integer): Integer; // Previous section
var
  ADict: TPDFDictionary;
begin
  Result := PrevSect;
  ADict := GlobalXRefs[OutLineRoot].Dict;
  (ADict.ValueByName('Count') as TPDFInteger).Inc;
  if (SectionIndex = 0) then
  begin
    GlobalXRefs[OutLineRoot].Dict.AddReference('First', GlobalXRefCount - 1);
    Result := GlobalXRefCount - 1;
  end
  else
  begin
    GlobalXRefs[NextSect].Dict.AddReference('Next', GlobalXRefCount - 1);
    GlobalXRefs[ParentOutLine].Dict.AddReference('Prev', PrevSect);
    if (SectionIndex < Sections.Count - 1) then Result := GlobalXRefCount - 1;
  end;
  if SectionIndex = Sections.Count - 1 then
    GlobalXRefs[OutLineRoot].Dict.AddReference('Last', GlobalXRefCount - 1);
end;

function TPDFDocument.CreateSectionPageOutLine(const S: TPDFSection;
  const PageOutLine, PageIndex, NewPage, ParentOutLine, NextOutline,
  PrevOutLine: Integer): Integer; // Return pages ID
var
  ADict: TPDFDictionary;
  Arr: TPDFArray;
begin
  ADict := GlobalXRefs[ParentOutLine].Dict;
  (ADict.ValueByName('Count') as TPDFInteger).Inc;
  // add page reference to outline destination
  ADict := GlobalXRefs[PageOutLine].Dict;
  Arr := (ADict.ValueByName('Dest') as TPDFArray);
  Arr.AddItem(CreateReference(NewPage));
  Arr.AddItem(CreateName('Fit'));
  Result := PrevOutLine;
  if PageIndex = 0 then
  begin
    GlobalXRefs[ParentOutLine].Dict.AddReference('First', GlobalXRefCount - 1);
    Result := GlobalXRefCount - 1;
    // add page reference to parent outline destination
    ADict := GlobalXRefs[ParentOutLine].Dict;
    Arr := (ADict.ValueByName('Dest') as TPDFArray);
    Arr.AddItem(CreateReference(NewPage));
    Arr.AddItem(CreateName('Fit'));
  end
  else
  begin
    GlobalXRefs[NextOutline].Dict.AddReference('Next', GlobalXRefCount - 1);
    GlobalXRefs[PageOutLine].Dict.AddReference('Prev', PrevOutLine);
    if (PageIndex < S.PageCount) then Result := GlobalXRefCount - 1;
  end;
  if PageIndex = S.PageCount - 1 then
    GlobalXRefs[ParentOutLine].Dict.AddReference('Last', GlobalXRefCount - 1);
end;

function TPDFDocument.CreateSectionsOutLine: Integer; // Parent page ID
var
  pc, j: Integer;
  ParentOutLine, TreeRoot, OutLineRoot: Integer;
  K, PageNum: Integer;
  PageOutLine, NextOutline, NextSect, NewPage, PrevOutLine, PrevSect: Integer;
  ADict: TPDFDictionary;
  Arr: TPDFArray;
  S: TPDFSection;
begin
  OutLineRoot := 0;
  ParentOutLine := 0;
  Result := 0;
  TreeRoot := 0;
  if (Sections.Count > 1) then
  begin
    if (poOutLine in Options) then
    begin
      OutLineRoot := CreateOutlines;
      // add outline reference to catalog dictionary
      GlobalXRefs[Catalogue].Dict.AddReference('Outlines',
        GlobalXRefCount - 1);
      // add useoutline element to catalog dictionary
      GlobalXRefs[Catalogue].Dict.AddName('PageMode', 'UseOutlines');
    end;
    TreeRoot := CreatePagesEntry(Result);
  end
  else
  begin
    Result := CreatePagesEntry(Result);
    TreeRoot := Result;
  end;

  NextSect := 0;
  PrevSect := 0;
  PrevOutLine := 0;
  NextOutline := 0;
  for j := 0 to Sections.Count - 1 do
  begin
    S := Sections[j];
    if (poOutLine in Options) then
    begin
      ParentOutLine := CreateOutlineEntry(OutLineRoot, j + 1, -1, S.Title);
      PrevSect := CreateSectionOutLine(j, OutLineRoot,
        ParentOutLine, NextSect, PrevSect);
      NextSect := ParentOutLine;
      Result := CreatePagesEntry(TreeRoot);
    end;
    for K := 0 to S.PageCount - 1 do
    begin
      with S do NewPage := CreatePageEntry(Result, K);
      // add zoom factor to catalog dictionary
      if (j = 0) and (K = 0) then
      begin
        ADict := GlobalXRefByName('Catalog').Dict;
        Arr := ADict.ValueByName('OpenAction') as TPDFArray;
        Arr.AddItem(CreateReference(GlobalXRefCount - 1));
        Arr.AddItem(CreateName('XYZ null null ' + TPDFObject.FloatStr(
          StrToInt(FZoomValue) / 100), False));
      end;
      PageNum := CreateContentsEntry(K);
      // pagenum = object number in the pdf file
      CreatePageStream(S.Pages[K], PageNum);
      if (Sections.Count > 1) and (poOutLine in Options) then
      begin
        PageOutLine := CreateOutlineEntry(ParentOutLine, j +
          1, K + 1, S.Title);
        CreateSectionPageOutLine(S, PageOutLine, K, NewPage,
          ParentOutLine, NextOutline, PrevOutLine);
        NextOutline := PageOutLine;
      end;
    end;
  end;
  // update count in root parent pages dictionary
  ADict := GlobalXRefs[TreeRoot].Dict;
  pc := 0;
  for j := 0 to Sections.Count - 1 do Inc(pc, Sections[j].PageCount);
  (ADict.ValueByName('Count') as TPDFInteger).Value := pc;
end;

procedure TPDFDocument.CreateStdFont(EmbeddedFontName: String;
  EmbeddedFontNum: Integer);
var
  FDict: TPDFDictionary;
  n: TPDFName;
  lFontXRef: Integer;
begin
  lFontXRef := GlobalXRefCount;
  // will be used a few lines down in AddFontNameToPages()
  // add xref entry
  FDict := CreateGlobalXRef.Dict;
  FDict.AddName('Type', 'Font');
  FDict.AddName('Subtype', 'Type1');
  FDict.AddName('Encoding', 'WinAnsiEncoding');
  FDict.AddInteger('FirstChar', 32);
  FDict.AddInteger('LastChar', 255);
  FDict.AddName('BaseFont', EmbeddedFontName);
  n := CreateName('F' + IntToStr(EmbeddedFontNum));
  FDict.AddElement('Name', n);
  // add font reference to global page dictionary
  AddFontNameToPages(n.Name, lFontXRef);

  FontFiles.Add('');
end;

function TPDFDocument.CreateStream(OwnsObjects: Boolean = True): TPDFStream;
begin
  Result := TPDFStream.Create(Self, OwnsObjects);
end;

function TPDFDocument.CreateString(const AValue: String): TPDFString;
begin
  Result := TPDFString.Create(Self, AValue);
end;

function TPDFDocument.CreateText(X, Y: TPDFFloat; AText: ansistring;
  const AFont: TPDFEmbeddedFont; const ADegrees: single;
  const AUnderline: Boolean; const AStrikethrough: Boolean): TPDFText;
begin
  Result := TPDFText.Create(Self, X, Y, AText, AFont, ADegrees,
    AUnderline, AStrikethrough);
end;

function TPDFDocument.CreateText(X, Y: TPDFFloat; AText: utf8string;
  const AFont: TPDFEmbeddedFont; const ADegrees: single;
  const AUnderline: Boolean; const AStrikethrough: Boolean): TPDFUTF8Text;
begin
  Result := TPDFUTF8Text.Create(Self, X, Y, AText, AFont,
    ADegrees, AUnderline, AStrikethrough);
end;

function TPDFDocument.CreateText(X, Y: TPDFFloat; AText: unicodestring;
  const AFont: TPDFEmbeddedFont; const ADegrees: single;
  const AUnderline: Boolean; const AStrikethrough: Boolean): TPDFUTF16Text;
begin
  Result := TPDFUTF16Text.Create(Self, X, Y, AText, AFont,
    ADegrees, AUnderline, AStrikethrough);
end;

procedure TPDFDocument.CreateToUnicode(const AFontNum: Integer);
var
  lXRef: TPDFXRef;
begin
  lXRef := CreateGlobalXRef;
  lXRef.FStream := CreateStream(True);
  lXRef.FStream.AddItem(TPDFToUnicode.Create(Self, AFontNum));
end;

procedure TPDFDocument.CreateTp1Font(const EmbeddedFontNum: Integer);
begin
  Assert(EmbeddedFontNum <> -1);
end;

procedure TPDFDocument.CreateTrailer;
begin
  FTrailer := CreateDictionary;
  Trailer.AddInteger('Size', GlobalXRefCount);
end;

procedure TPDFDocument.CreateTrailerID;
var
  S: String;
  ID: TPDFArray;
begin
  S := DateToPdfDate(Now) + IntToStr(GlobalXRefCount) +
    Infos.Title + Infos.Author + Infos.ApplicationName +
    Infos.Producer + DateToPdfDate(Infos.CreationDate);
  S := MD5Print(MD5String(S));
  ID := CreateArray;
  ID.AddItem(TPDFRawHexString.Create(Self, S));
  ID.AddItem(TPDFRawHexString.Create(Self, S));
  Trailer.AddElement('ID', ID);
end;

procedure TPDFDocument.CreateTTFCIDSystemInfo;
var
  FDict: TPDFDictionary;
begin
  FDict := CreateGlobalXRef.Dict;
  FDict.AddString('Registry', 'Adobe');
  FDict.AddString('Ordering', 'Identity');
  FDict.AddInteger('Supplement', 0);
end;

procedure TPDFDocument.CreateTTFDescendantFont(const EmbeddedFontNum: Integer);
var
  FDict: TPDFDictionary;
  Arr: TPDFArray;
begin
  // add xref entry
  FDict := CreateGlobalXRef.Dict;
  FDict.AddName('Type', 'Font');
  FDict.AddName('Subtype', 'CIDFontType2');
  if poSubsetFont in Options then
    FDict.AddName('BaseFont', GetFontNamePrefix(EmbeddedFontNum) +
      Fonts[EmbeddedFontNum].Name)
  else
    FDict.AddName('BaseFont', Fonts[EmbeddedFontNum].Name);

  FDict.AddReference('CIDSystemInfo', GlobalXRefCount);
  CreateTTFCIDSystemInfo;

  // add fontdescriptor reference to font dictionary
  FDict.AddReference('FontDescriptor', GlobalXRefCount);
  CreateFontDescriptor(EmbeddedFontNum);

  Arr := CreateArray;
  FDict.AddElement('W', Arr);
  Arr.AddItem(TPDFTrueTypeCharWidths.Create(Self, EmbeddedFontNum));

  // TODO: Implement CIDToGIDMap here
  { It's an array of 256*256*2, loop through the CID values (from <xxx> Tj) and if
    CID matches the loop variable, then populate the 2-byte data, otherwise write
    $0 to the two bytes. Then stream the array as a PDF Reference Object and
    use compression (if defined in PDFDocument.Options. }
  if (poSubsetFont in Options) then
  begin
    FDict.AddReference('CIDToGIDMap', CreateCIDToGIDMap(EmbeddedFontNum));
  end;
end;

procedure TPDFDocument.CreateTTFFont(const EmbeddedFontNum: Integer);
var
  FDict: TPDFDictionary;
  n: TPDFName;
  Arr: TPDFArray;
  lFontXRef: Integer;
begin
  lFontXRef := GlobalXRefCount;
  // will be used a few lines down in AddFontNameToPages()

  // add xref entry
  FDict := CreateGlobalXRef.Dict;
  FDict.AddName('Type', 'Font');
  FDict.AddName('Subtype', 'Type0');

  if poSubsetFont in Options then
    FDict.AddName('BaseFont', GetFontNamePrefix(EmbeddedFontNum) +
      Fonts[EmbeddedFontNum].Name)
  else
    FDict.AddName('BaseFont', Fonts[EmbeddedFontNum].Name);

  FDict.AddName('Encoding', 'Identity-H');

  // add name element to font dictionary
  n := CreateName('F' + IntToStr(EmbeddedFontNum));
  FDict.AddElement('Name', n);
  AddFontNameToPages(n.Name, lFontXRef);

  Arr := CreateArray;
  Arr.AddItem(TPDFReference.Create(Self, GlobalXRefCount));
  FDict.AddElement('DescendantFonts', Arr);
  CreateTTFDescendantFont(EmbeddedFontNum);

  if not (poNoEmbeddedFonts in Options) then
  begin
    FDict.AddReference('ToUnicode', GlobalXRefCount);
    CreateToUnicode(EmbeddedFontNum);
  end;
  FontFiles.Add(Fonts[EmbeddedFontNum].FTrueTypeFile.filename);
end;

function TPDFDocument.CreateUTF16String(const AValue: unicodestring;
  const AFontIndex: Integer): TPDFUTF16String;
begin
  Result := TPDFUTF16String.Create(Self, AValue, AFontIndex);
end;

function TPDFDocument.CreateUTF8String(const AValue: utf8string;
  const AFontIndex: Integer): TPDFUTF8String;
begin
  Result := TPDFUTF8String.Create(Self, AValue, AFontIndex);
end;

function TPDFDocument.CreateXRef: TPDFXRef;
begin
  Result := TPDFXRef.Create(Self);
end;

function TPDFDocument.FindGlobalXRef(const AName: String): TPDFXRef;
var
  i: Integer;
begin
  i := IndexOfGlobalXRef(AName);
  if i = -1 then Result := nil
  else
    Result := GlobalXRefs[i];
end;

function TPDFDocument.GetFontNamePrefix(const AFontNum: Integer): String;
begin
  // TODO: it must be 6 uppercase characters - no numbers!
  Result := 'GRAEA' + char(65 + AFontNum) + '+';
end;

function TPDFDocument.GetStdFontCharWidthsArray(
  const AFontName: String): TPDFFontWidthArray;
begin
  case AFontName of
    'Courier': Result := FONT_COURIER_FULL;
    'Courier-Bold': Result := FONT_COURIER_FULL;
    'Courier-Oblique': Result := FONT_COURIER_FULL;
    'Courier-BoldOblique': Result := FONT_COURIER_FULL;
    'Helvetica': Result := FONT_HELVETICA_ARIAL;
    'Helvetica-Bold': Result := FONT_HELVETICA_ARIAL_BOLD;
    'Helvetica-Oblique': Result := FONT_HELVETICA_ARIAL_ITALIC;
    'Helvetica-BoldOblique': Result := FONT_HELVETICA_ARIAL_BOLD_ITALIC;
    'Times-Roman': Result := FONT_TIMES;
    'Times-Bold': Result := FONT_TIMES_BOLD;
    'Times-Italic': Result := FONT_TIMES_ITALIC;
    'Times-BoldItalic': Result := FONT_TIMES_BOLD_ITALIC;
    'Symbol': Result := FONT_SYMBOL;
    'ZapfDingbats': Result := FONT_ZAPFDINGBATS;
    else
      raise EPDF.CreateFmt(rsErrUnknownStdFont, [AFontName]);
  end;
end;

function TPDFDocument.GetTotalAnnotsCount: Integer;
var
  i: Integer;
begin
  Result := 0;
  for i := 0 to Pages.Count - 1 do Result := Result + Pages[i].Annots.Count;
end;

function TPDFDocument.GetX(AIndex: Integer): TPDFXRef;
begin
  Result := FGlobalXRefs[AIndex] as TPDFXRef;
end;

function TPDFDocument.GetXC: Integer;
begin
  Result := FGlobalXRefs.Count;
end;

function TPDFDocument.GlobalXRefByName(const AName: String): TPDFXRef;
begin
  Result := FindGlobalXRef(AName);
  if Result = nil then raise EPDF.CreateFmt(rsErrNoGlobalDict, [AName]);
end;

function TPDFDocument.ImageStreamOptions: TPDFImageStreamOptions;
begin
  Result := [];
  if (poCompressImages in Options) then Include(Result, isoCompressed);
  if (poUseImageTransparency in Options) then Include(Result, isoTransparent);
end;

function TPDFDocument.IndexOfGlobalXRef(const AValue: String): Integer;
var
  i: Integer;
  p: TPDFObject;
begin
  Result := -1;
  i := 1;
  while (Result = -1) and (i < FGlobalXRefs.Count) do
  begin
    p := GetX(i).Dict.Elements[0].Value;
    if (p is TPDFName) and (TPDFName(p).Name = AValue) then Result := i;
    Inc(i);
  end;
end;

function TPDFDocument.IsStandardPDFFont(AFontName: String): Boolean;
begin
  { Acrobat Reader expects us to be case sensitive. Other PDF viewers are case-insensitive. }
  if (AFontName = 'Courier') or (AFontName = 'Courier-Bold') or
    (AFontName = 'Courier-Oblique') or (AFontName = 'Courier-BoldOblique') or
    (AFontName = 'Helvetica') or (AFontName = 'Helvetica-Bold') or
    (AFontName = 'Helvetica-Oblique') or
    (AFontName = 'Helvetica-BoldOblique') or (AFontName = 'Times-Roman') or
    (AFontName = 'Times-Bold') or (AFontName = 'Times-Italic') or
    (AFontName = 'Times-BoldItalic') or (AFontName = 'Symbol') or
    (AFontName = 'ZapfDingbats') then Result := True
  else
    Result := False;
end;

function TPDFDocument.LoadFont(AFont: TPDFFont): Boolean;
var
  lFName: String;
  S: String;
begin
  Result := False;
  if ExtractFilePath(AFont.FontFile) <> '' then
    // assume AFont.FontFile is the full path to the TTF file
    lFName := AFont.FontFile
  else
    // assume it's just a TTF filename
    lFName := IncludeTrailingPathDelimiter(FontDirectory) + AFont.FontFile;

  if FileExists(lFName) then
  begin
    S := lowercase(ExtractFileExt(lFName));
    Result := (S = '.ttf') or (S = '.otf');
  end
  else
    raise EPDF.CreateFmt(rsErrReportFontFileMissing, [lFName]);
end;

procedure TPDFDocument.Reset;
begin
  FLineStyleDefs.Clear;
  FFonts.Clear;
  FImages.Clear;
  FFontFiles.Clear;
  FreeAndNil(FPages);
  FPages := CreatePDFPages;
  FreeAndNil(FSections);
  FSections := CreateSectionList;
end;

procedure TPDFDocument.SaveToFile(const AFileName: String);
var
  F: TFileStream;
begin
  F := TFileStream.Create(AFileName, fmCreate);
  try
    SaveToStream(F);
  finally
    F.Free;
  end;
end;

procedure TPDFDocument.SaveToStream(const AStream: TStream);
var
  i, XRefPos: Integer;
begin
  CreateSectionsOutLine;
  CreateFontEntries;
  CreateImageEntries;
  (Trailer.ValueByName('Size') as TPDFInteger).Value := GlobalXRefCount;
  AStream.Position := 0;
  TPDFObject.WriteString(PDF_VERSION + CRLF, AStream);
  TPDFObject.WriteString(PDF_BINARY_BLOB + CRLF, AStream);
  // write some binary data as recommended in PDF Spec section 3.4.1 (File Header)
  // write numbered indirect objects
  for i := 1 to GlobalXRefCount - 1 do
  begin
    XRefPos := AStream.Position;
    WriteObject(i, AStream);
    GlobalXRefs[i].Offset := XRefPos;
  end;
  XRefPos := AStream.Position;
  // write xref table
  TPDFObject.WriteString('xref' + CRLF + '0 ' +
    IntToStr(GlobalXRefCount) + CRLF,
    AStream);
  with GlobalXRefs[0] do TPDFObject.WriteString(FormatPDFInt(Offset, 10) +
      ' ' + FormatPDFInt(PDF_MAX_GEN_NUM, 5) + ' f' + CRLF, AStream);
  WriteXRefTable(AStream);
  // write trailer
  TPDFObject.WriteString('trailer' + CRLF, AStream);
  Trailer.Write(AStream);
  // write offset of last xref table
  TPDFObject.WriteString(CRLF + 'startxref' + CRLF + IntToStr(XRefPos) + CRLF,
    AStream);
  TPDFObject.WriteString(PDF_FILE_END, AStream);
end;

procedure TPDFDocument.SetFontFiles(AValue: TStrings);
begin
  if FFontFiles = AValue then Exit;
  FFontFiles.Assign(AValue);
end;

procedure TPDFDocument.SetFonts(AValue: TPDFFontDefs);
begin
  if FFonts = AValue then Exit;
  FFonts := AValue;
end;

procedure TPDFDocument.SetInfos(AValue: TPDFInfos);
begin
  if FInfos = AValue then Exit;
  FInfos.Assign(AValue);
end;

procedure TPDFDocument.SetLineStyles(AValue: TPDFLineStyleDefs);
begin
  if FLineStyleDefs = AValue then Exit;
  FLineStyleDefs.Assign(AValue);
end;

procedure TPDFDocument.SetOptions(AValue: TPDFOptions);
begin
  if FOptions = AValue then Exit;
  if (poNoEmbeddedFonts in AValue) then Exclude(AValue, poSubsetFont);
  FOptions := AValue;
end;

procedure TPDFDocument.StartDocument;
begin
  Reset;
  CreateRefTable;
  CreateTrailer;
  FCatalogue := CreateCatalogEntry;
  CreateInfoEntry(poUTF16info in Options);
  if poMetadataEntry in Options then CreateMetadataEntry;
  if not (poNoTrailerID in Options) then CreateTrailerID;
  CreatePreferencesEntry;
  if (FontDirectory = '') then FontDirectory := ExtractFilePath(ParamStr(0));
end;

procedure TPDFDocument.WriteObject(const AObject: Integer;
  const AStream: TStream);
var
  M: TMemoryStream;
  MCompressed: TMemoryStream;
  X: TPDFXRef;
  d: Integer;
begin
  MCompressed := nil;
  TPDFObject.WriteString(IntToStr(AObject) + ' 0 obj' + CRLF, AStream);
  X := GlobalXRefs[AObject];
  if X.FStream = nil then X.Dict.WriteDictionary(AObject, AStream)
  else
  begin
    CurrentColor := '';
    CurrentWidth := '';

    M := TMemoryStream.Create;
    X.FStream.Write(M);
    d := M.Size;

    if (poCompressText in Options) and not X.FStream.CompressionProhibited then
    begin
      MCompressed := TMemoryStream.Create;
      CompressStream(M, MCompressed);
      X.Dict.AddName('Filter', 'FlateDecode');
      //X.Dict.AddInteger('Length1', MCompressed.Size); //Missing 'endstream' or incorrect stream length|stream Length incorrect
      d := MCompressed.Size;
    end;
    X.Dict.AddInteger('Length', d);

    X.Dict.Write(AStream);

    // write stream in contents dictionary
    CurrentColor := '';
    CurrentWidth := '';
    TPDFObject.WriteString(CRLF + 'stream' + CRLF, AStream);
    if (poCompressText in Options) and not
      X.FStream.CompressionProhibited then
    begin
      MCompressed.Position := 0;
      MCompressed.SaveToStream(AStream);
      MCompressed.Free;
    end
    else
    begin
      M.Position := 0;
      M.SaveToStream(AStream);
      //      X.FStream.Write(AStream);
    end;

    M.Free;
    TPDFObject.WriteString(CRLF, AStream);
    TPDFObject.WriteString('endstream', AStream);
  end;
  TPDFObject.WriteString(CRLF + 'endobj' + CRLF + CRLF, AStream);
end;

procedure TPDFDocument.WriteXRefTable(const AStream: TStream);
var
  i: Integer;
begin
  if FGlobalXRefs.Count > 1 then for i := 1 to FGlobalXRefs.Count - 1 do
      GetX(i).Write(AStream);
end;

destructor TPDFDocument.Destroy;
begin
  FreeAndNil(FLineStyleDefs);
  FreeAndNil(FInfos);
  FreeAndNil(FFonts);
  FreeAndNil(FImages);
  FreeAndNil(FFontFiles);
  FreeAndNil(FPages);
  FreeAndNil(FSections);
  Trailer.Free;
  FGlobalXRefs.Free;
  inherited;
end;


initialization
  PDFFormatSettings := DefaultFormatSettings;
  PDFFormatSettings.DecimalSeparator := '.';
  PDFFormatSettings.ThousandSeparator := ',';
  PDFFormatSettings.DateSeparator := '/';
  PDFFormatSettings.TimeSeparator := ':';
end.
