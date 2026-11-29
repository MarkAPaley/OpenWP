unit AppSetup;

{ Process-wide setup shared by every program (console demo, test runner,
  and later the GUI).  Call SetupUtf8 first thing in the main program.

  On Unix-like systems the main program must also list `cwstring` first in
  its uses clause; that unit installs the widestring manager needed for
  correct Unicode case conversion and comparison.  It cannot be pulled in
  from here without being first in the program. }

{$I defines.inc}

interface

{ Makes UTF-8 the default code page for AnsiString conversion, the file
  system and the RTL, regardless of the user's locale. }
procedure SetupUtf8;

implementation

procedure SetupUtf8;
begin
  SetMultiByteConversionCodePage(CP_UTF8);
  SetMultiByteFileSystemCodePage(CP_UTF8);
  SetMultiByteRTLFileSystemCodePage(CP_UTF8);
end;

end.
