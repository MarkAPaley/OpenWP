unit Printing;

{ Printing through the system: the document is exported to PDF and the PDF is
  handed to the operating system's print command.

  Unix (Linux, macOS): `lp` (or `lpr`) from CUPS, with print scaling turned
  off so labels and envelopes keep their exact size and position.
  Windows: the shell "print" action of the program that opens PDF files.
  When no print command exists the PDF is opened in the default viewer so it
  can be printed from there.

  The list of printers comes from CUPS (`lpstat`) or, on Windows, from the
  registry.  Every queue is listed, so a "print to PDF" queue (CUPS-PDF,
  Microsoft Print to PDF) is a printer like any other. }

{$I defines.inc}

interface

uses
  Classes, SysUtils;

type
  EPrintError = class(Exception);

  TPrintJob = record
    Command: string;
    Args: array of string;
  end;

{ The command line for printing AFileName with CUPS: `lp` options for the
  printer ('' for the default one), the number of copies and exact scaling. }
function BuildLpCommand(const ALp, AFileName, APrinter: string; ACopies: Integer): TPrintJob;
{ The same with extra job options, one "name=value" per line (each becomes
  `-o name=value`); AOptions may be nil. }
function BuildLpCommandEx(const ALp, AFileName, APrinter: string; ACopies: Integer;
  AOptions: TStrings): TPrintJob;

{ Turns the settings of the GTK print dialog ("key=value" lines, with
  page-ranges already 1-based, e.g. "1-3,5") into CUPS job options for
  BuildLpCommandEx, the number of copies and the page ranges ('' for all
  pages).  Printer-specific choices ("cups-Duplex=...") pass through, except
  the paper size, which the document sets itself. }
procedure GtkSettingsToLpOptions(ASettings, AOptions: TStrings;
  out ACopies: Integer; out APageRanges: string);

{ The Ghostscript command that writes the pages APageRanges ("1-3,5") of a
  PDF to AOutput as PDF (AFormat 'pdf') or PostScript ('ps'). }
function BuildGsExtract(const ATool, AInput, AOutput, AFormat, APageRanges: string): TPrintJob;

{ Prints a PDF to a file: AFormat is 'pdf' (a copy) or 'ps' (converted with
  pdftops, pdftocairo or Ghostscript).  APageRanges ('' for all) needs
  Ghostscript.  Returns a short description; raises EPrintError. }
function SavePdfAs(const APdf, AOutput, AFormat, APageRanges: string): string;

{ True when a print command's error message says the queue cannot take PDF
  files (CUPS without a PDF filter for that printer). }
function IsUnsupportedFormatMessage(const AMessage: string): Boolean;

{ The command that converts a PDF to PostScript with ATool (pdftops,
  pdftocairo or gs); Command is '' for a tool that is not known. }
function BuildPsConversion(const ATool, AInput, AOutput: string): TPrintJob;

{ Fills AList with the names of the printers the system knows (sorted, without
  duplicates) and ADefault with the name of the default printer ('' if none).
  Never raises: when the list cannot be read the result is simply empty. }
procedure ListPrinters(AList: TStrings; out ADefault: string);

{ The parsing steps of ListPrinters, public so they can be tested. }
{ `lpstat -e` / `lpstat -a` output: the first word of every line. }
procedure ParsePrinterNames(const AText: string; AList: TStrings);
{ `lpstat -d` output: "system default destination: NAME"; '' when there is none. }
function ParseDefaultPrinter(const AText: string): string;
{ `lpstat -v` output ("device for NAME: URI"): adds to AList the names of the
  braille embosser queues (device URI cups-brf:), which take only text and
  are left out of the printer list. }
procedure ParseBrailleQueues(const AText: string; AList: TStrings);
{ Windows "Device" value, "NAME,winspool,Ne01:": the name. }
function ParseWindowsDevice(const AValue: string): string;
{ Windows connection key ",,server,printer" as "\\server\printer". }
function WindowsConnectionName(const AKey: string): string;

{ Prints a PDF file.  Returns a short description of what was done ("Sent to
  printer X", or that the PDF was opened for printing).  Raises EPrintError. }
function PrintPdfFile(const AFileName, APrinter: string; ACopies: Integer): string;
{ The same with extra CUPS job options (see BuildLpCommandEx); they are
  ignored on Windows. }
function PrintPdfFileEx(const AFileName, APrinter: string; ACopies: Integer;
  AOptions: TStrings): string;

implementation

uses
  Process, Pipes
  {$IFDEF MSWINDOWS}, Windows, ShellApi, Registry{$ENDIF};

function BuildLpCommand(const ALp, AFileName, APrinter: string; ACopies: Integer): TPrintJob;
begin
  Result := BuildLpCommandEx(ALp, AFileName, APrinter, ACopies, nil);
end;

function BuildLpCommandEx(const ALp, AFileName, APrinter: string; ACopies: Integer;
  AOptions: TStrings): TPrintJob;
var
  N, I: Integer;

  procedure Add(const S: string);
  begin
    SetLength(Result.Args, N + 1);
    Result.Args[N] := S;
    Inc(N);
  end;

begin
  Result.Command := ALp;
  Result.Args := nil;
  N := 0;
  if APrinter <> '' then
  begin
    Add('-d');
    Add(APrinter);
  end;
  if ACopies > 1 then
  begin
    Add('-n');
    Add(IntToStr(ACopies));
  end;
  Add('-o');
  Add('print-scaling=none');
  if AOptions <> nil then
    for I := 0 to AOptions.Count - 1 do
      if Pos('=', AOptions[I]) > 1 then
      begin
        Add('-o');
        Add(AOptions[I]);
      end;
  Add('--');
  Add(AFileName);
end;

function FindProgram(const AName: string): string;
begin
  Result := ExeSearch(AName, SysUtils.GetEnvironmentVariable('PATH'));
end;

function IsUnsupportedFormatMessage(const AMessage: string): Boolean;
begin
  Result := Pos('unsupported document-format', LowerCase(AMessage)) > 0;
end;

function BuildPsConversion(const ATool, AInput, AOutput: string): TPrintJob;
var
  Name: string;

  procedure Args(const A: array of string);
  var
    I: Integer;
  begin
    SetLength(Result.Args, Length(A));
    for I := 0 to High(A) do
      Result.Args[I] := A[I];
  end;

begin
  Result.Command := '';
  Result.Args := nil;
  Name := LowerCase(ChangeFileExt(ExtractFileName(ATool), ''));
  if Name = 'pdftops' then
    { "match" keeps each page's own size, which labels and envelopes need. }
    Args(['-paper', 'match', AInput, AOutput])
  else if Name = 'pdftocairo' then
    Args(['-ps', AInput, AOutput])
  else if (Name = 'gs') or (Name = 'gswin64c') or (Name = 'gswin32c') then
    Args(['-q', '-dNOPAUSE', '-dBATCH', '-sDEVICE=ps2write', '-sOutputFile=' + AOutput, AInput])
  else
    Exit;
  Result.Command := ATool;
end;

procedure GtkSettingsToLpOptions(ASettings, AOptions: TStrings;
  out ACopies: Integer; out APageRanges: string);
var
  I, N: Integer;
  Key, Value, Opt: string;
  HasCupsDuplex: Boolean;
begin
  AOptions.Clear;
  ACopies := 1;
  APageRanges := '';
  HasCupsDuplex := ASettings.IndexOfName('cups-Duplex') >= 0;
  for I := 0 to ASettings.Count - 1 do
  begin
    Key := ASettings.Names[I];
    Value := ASettings.ValueFromIndex[I];
    if (Key = '') or (Value = '') then
      Continue;
    if Key = 'n-copies' then
    begin
      ACopies := StrToIntDef(Value, 1);
      if ACopies < 1 then
        ACopies := 1;
    end
    else if Key = 'page-ranges' then
    begin
      if ASettings.Values['print-pages'] = 'ranges' then
        APageRanges := Value;
    end
    else if (Key = 'collate') and (Value = 'true') then
      AOptions.Add('collate=true')
    else if (Key = 'reverse') and (Value = 'true') then
      AOptions.Add('outputorder=reverse')
    else if Key = 'number-up' then
    begin
      N := StrToIntDef(Value, 1);
      if N > 1 then
        AOptions.Add('number-up=' + IntToStr(N));
    end
    else if (Key = 'duplex') and not HasCupsDuplex then
    begin
      if Value = 'horizontal' then
        AOptions.Add('sides=two-sided-short-edge')
      else if Value = 'vertical' then
        AOptions.Add('sides=two-sided-long-edge');
    end
    else if Pos('cups-', Key) = 1 then
    begin
      Opt := Copy(Key, 6, MaxInt);
      { The PDF has the document's own page size; a paper choice from the
        dialog would make CUPS scale or crop it. }
      if (Opt = '') or SameText(Opt, 'PageSize') or SameText(Opt, 'PageRegion') or
         SameText(Opt, 'media') then
        Continue;
      AOptions.Add(Opt + '=' + Value);
    end;
  end;
  if APageRanges <> '' then
    AOptions.Add('page-ranges=' + APageRanges);
end;

function BuildGsExtract(const ATool, AInput, AOutput, AFormat, APageRanges: string): TPrintJob;
var
  Device: string;
begin
  if AFormat = 'ps' then
    Device := 'ps2write'
  else
    Device := 'pdfwrite';
  Result.Command := ATool;
  SetLength(Result.Args, 7);
  Result.Args[0] := '-q';
  Result.Args[1] := '-dNOPAUSE';
  Result.Args[2] := '-dBATCH';
  Result.Args[3] := '-sDEVICE=' + Device;
  Result.Args[4] := '-sPageList=' + APageRanges;
  Result.Args[5] := '-sOutputFile=' + AOutput;
  Result.Args[6] := AInput;
end;

procedure ParsePrinterNames(const AText: string; AList: TStrings);
var
  Lines: TStringList;
  I, P: Integer;
  Line, Name: string;
begin
  Lines := TStringList.Create;
  try
    Lines.Text := AText;
    for I := 0 to Lines.Count - 1 do
    begin
      Line := Trim(Lines[I]);
      if Line = '' then
        Continue;
      P := Pos(' ', Line);
      if P = 0 then
        P := Pos(#9, Line);
      if P > 0 then
        Name := Copy(Line, 1, P - 1)
      else
        Name := Line;
      { Messages such as "lpstat: No destinations added." are not printers. }
      if (Name = '') or (Name[Length(Name)] = ':') then
        Continue;
      if AList.IndexOf(Name) < 0 then
        AList.Add(Name);
    end;
  finally
    Lines.Free;
  end;
end;

function ParseDefaultPrinter(const AText: string): string;
var
  P: Integer;
begin
  Result := '';
  P := Pos(':', AText);
  if P = 0 then
    Exit;
  Result := Trim(Copy(AText, P + 1, MaxInt));
  { Only the first line matters. }
  P := Pos(#10, Result);
  if P > 0 then
    Result := Trim(Copy(Result, 1, P - 1));
end;

procedure ParseBrailleQueues(const AText: string; AList: TStrings);
var
  Lines: TStringList;
  I, P: Integer;
  Line, Name: string;
begin
  Lines := TStringList.Create;
  try
    Lines.Text := AText;
    for I := 0 to Lines.Count - 1 do
    begin
      Line := Trim(Lines[I]);
      { The words before the name are translated, so find the URI and take
        the last word before its ": ". }
      P := Pos(': cups-brf:', LowerCase(Line));
      if P = 0 then
        Continue;
      Name := Copy(Line, 1, P - 1);
      while Pos(' ', Name) > 0 do
        Delete(Name, 1, Pos(' ', Name));
      if (Name <> '') and (AList.IndexOf(Name) < 0) then
        AList.Add(Name);
    end;
  finally
    Lines.Free;
  end;
end;

function ParseWindowsDevice(const AValue: string): string;
var
  P: Integer;
begin
  P := Pos(',', AValue);
  if P = 0 then
    Result := Trim(AValue)
  else
    Result := Trim(Copy(AValue, 1, P - 1));
end;

function WindowsConnectionName(const AKey: string): string;
begin
  Result := StringReplace(AKey, ',', '\', [rfReplaceAll]);
end;

{ Runs a program and collects what it writes.  AMergeErrors adds its error
  messages to the output (wanted for a print job, not for a list).  The
  program runs in the "C" locale so that its messages can be parsed. }
function RunCapture(const ACommand: string; const AArgs: array of string;
  AMergeErrors: Boolean; out AOutput: string): Boolean;
type
  TPipeBuf = array[0..1023] of Byte;
var
  P: TProcess;
  I: Integer;
  Buf: TPipeBuf;
  N: Integer;
  Text, Errors, Entry: string;

  { Reads whatever S has waiting, without blocking; True if anything came. }
  function TakeAvailable(S: TInputPipeStream; var AInto: string): Boolean;
  var
    K: Integer;
  begin
    Result := False;
    while S.NumBytesAvailable > 0 do
    begin
      K := S.Read(Buf, SizeOf(Buf));
      if K <= 0 then
        Break;
      SetLength(AInto, Length(AInto) + K);
      Move(Buf[0], AInto[Length(AInto) - K + 1], K);
      Result := True;
    end;
  end;

begin
  P := TProcess.Create(nil);
  try
    P.Executable := ACommand;
    for I := 0 to High(AArgs) do
      P.Parameters.Add(AArgs[I]);
    for I := 1 to GetEnvironmentVariableCount do
    begin
      Entry := GetEnvironmentString(I);
      if (Pos('LC_ALL=', Entry) <> 1) and (Pos('LANGUAGE=', Entry) <> 1) then
        P.Environment.Add(Entry);
    end;
    P.Environment.Add('LC_ALL=C');
    P.Environment.Add('LANGUAGE=C');
    P.Options := [poUsePipes];
    if AMergeErrors then
      P.Options := P.Options + [poStderrToOutput];
    P.Execute;
    Text := '';
    Errors := '';
    Buf := Default(TPipeBuf);
    { Read both pipes while it runs: a pipe nobody reads fills up and the
      program then waits forever.  Unmerged error output is not wanted. }
    while P.Running do
      if not TakeAvailable(P.Output, Text) and
        (AMergeErrors or not TakeAvailable(P.Stderr, Errors)) then
        Sleep(5);
    if not AMergeErrors then
      TakeAvailable(P.Stderr, Errors);
    { The program has ended: the rest of its output is all there. }
    repeat
      N := P.Output.Read(Buf, SizeOf(Buf));
      if N > 0 then
      begin
        SetLength(Text, Length(Text) + N);
        Move(Buf[0], Text[Length(Text) - N + 1], N);
      end;
    until N <= 0;
    P.WaitOnExit;
    AOutput := Trim(Text);
    Result := P.ExitStatus = 0;
  finally
    P.Free;
  end;
end;

{$IFNDEF MSWINDOWS}
function RunJob(const AJob: TPrintJob; out AOutput: string): Boolean;
begin
  Result := RunCapture(AJob.Command, AJob.Args, True, AOutput);
end;

function MakeJob(const ALp, AFileName, APrinter: string; ACopies: Integer;
  AOptions: TStrings): TPrintJob;
var
  N, I: Integer;

  procedure Add(const S: string);
  begin
    SetLength(Result.Args, N + 1);
    Result.Args[N] := S;
    Inc(N);
  end;

begin
  if ExtractFileName(ALp) <> 'lpr' then
    Exit(BuildLpCommandEx(ALp, AFileName, APrinter, ACopies, AOptions));
  { lpr has the same options under other names. }
  Result.Command := ALp;
  Result.Args := nil;
  N := 0;
  if APrinter <> '' then
  begin
    Add('-P');
    Add(APrinter);
  end;
  if ACopies > 1 then
  begin
    Add('-#');
    Add(IntToStr(ACopies));
  end;
  if AOptions <> nil then
    for I := 0 to AOptions.Count - 1 do
      if Pos('=', AOptions[I]) > 1 then
      begin
        Add('-o');
        Add(AOptions[I]);
      end;
  Add(AFileName);
end;

function OpenWithViewer(const AFileName: string): Boolean;
var
  Opener, Out: string;
  Job: TPrintJob;
begin
  Opener := FindProgram('xdg-open');
  if Opener = '' then
    Opener := FindProgram('open');
  if Opener = '' then
    Exit(False);
  Job.Command := Opener;
  SetLength(Job.Args, 1);
  Job.Args[0] := AFileName;
  Result := RunJob(Job, Out);
end;
{$ENDIF}

procedure ListPrinters(AList: TStrings; out ADefault: string);
{$IFNDEF MSWINDOWS}
var
  Lpstat, Text: string;
  Braille: TStringList;
  I, K: Integer;
begin
  AList.Clear;
  ADefault := '';
  try
    Lpstat := FindProgram('lpstat');
    if Lpstat <> '' then
    begin
      { -e lists every destination, including network printers found by
        driverless discovery; -a is the older way and always works. }
      if RunCapture(Lpstat, ['-e'], False, Text) then
        ParsePrinterNames(Text, AList);
      if (AList.Count = 0) and RunCapture(Lpstat, ['-a'], False, Text) then
        ParsePrinterNames(Text, AList);
      if RunCapture(Lpstat, ['-d'], False, Text) then
        ADefault := ParseDefaultPrinter(Text);
      { Braille embossers (cups-filters adds one) cannot print a PDF. }
      if (AList.Count > 0) and RunCapture(Lpstat, ['-v'], False, Text) then
      begin
        Braille := TStringList.Create;
        try
          ParseBrailleQueues(Text, Braille);
          for I := 0 to Braille.Count - 1 do
          begin
            K := AList.IndexOf(Braille[I]);
            if K >= 0 then
              AList.Delete(K);
          end;
        finally
          Braille.Free;
        end;
      end;
    end;
    if ADefault = '' then
      ADefault := SysUtils.GetEnvironmentVariable('PRINTER');
    if ADefault = '' then
      ADefault := SysUtils.GetEnvironmentVariable('LPDEST');
  except
    { A printing system that cannot be asked is the same as having none. }
  end;
  if AList is TStringList then
    TStringList(AList).Sort;
end;
{$ELSE}
var
  R: TRegistry;
  Keys: TStringList;
  I: Integer;
begin
  AList.Clear;
  ADefault := '';
  try
    R := TRegistry.Create(KEY_READ);
    Keys := TStringList.Create;
    try
      R.RootKey := HKEY_LOCAL_MACHINE;
      if R.OpenKeyReadOnly('SYSTEM\CurrentControlSet\Control\Print\Printers') then
      begin
        R.GetKeyNames(Keys);
        R.CloseKey;
        for I := 0 to Keys.Count - 1 do
          if AList.IndexOf(Keys[I]) < 0 then
            AList.Add(Keys[I]);
      end;
      R.RootKey := HKEY_CURRENT_USER;
      Keys.Clear;
      if R.OpenKeyReadOnly('Printers\Connections') then
      begin
        R.GetKeyNames(Keys);
        R.CloseKey;
        for I := 0 to Keys.Count - 1 do
          if AList.IndexOf(WindowsConnectionName(Keys[I])) < 0 then
            AList.Add(WindowsConnectionName(Keys[I]));
      end;
      if R.OpenKeyReadOnly('Software\Microsoft\Windows NT\CurrentVersion\Windows') then
      begin
        ADefault := ParseWindowsDevice(R.ReadString('Device'));
        R.CloseKey;
      end;
    finally
      Keys.Free;
      R.Free;
    end;
  except
  end;
  if AList is TStringList then
    TStringList(AList).Sort;
end;
{$ENDIF}

function FindGhostscript: string;
begin
  Result := FindProgram('gs');
  {$IFDEF MSWINDOWS}
  if Result = '' then Result := FindProgram('gswin64c');
  if Result = '' then Result := FindProgram('gswin32c');
  {$ENDIF}
end;

function SavePdfAs(const APdf, AOutput, AFormat, APageRanges: string): string;
var
  Tool, Msg: string;
  Job: TPrintJob;
  Src, Dst: TFileStream;
begin
  if not FileExists(APdf) then
    raise EPrintError.Create('There is nothing to print.');
  if AOutput = '' then
    raise EPrintError.Create('No output file was chosen.');
  if (AFormat <> 'pdf') and (AFormat <> 'ps') then
    raise EPrintError.Create('OpenWP cannot print to a ' + UpperCase(AFormat) +
      ' file; choose PDF or PostScript.');
  if APageRanges <> '' then
  begin
    Tool := FindGhostscript;
    if Tool = '' then
      raise EPrintError.Create('Printing only some pages to a file needs ' +
        'Ghostscript (gs).  Install it, or print all pages.');
    Job := BuildGsExtract(Tool, APdf, AOutput, AFormat, APageRanges);
  end
  else if AFormat = 'pdf' then
  begin
    try
      Src := TFileStream.Create(APdf, fmOpenRead or fmShareDenyWrite);
      try
        Dst := TFileStream.Create(AOutput, fmCreate);
        try
          Dst.CopyFrom(Src, 0);
        finally
          Dst.Free;
        end;
      finally
        Src.Free;
      end;
    except
      on E: Exception do
        raise EPrintError.Create('Cannot write ' + AOutput + ': ' + E.Message);
    end;
    Exit('Printed to ' + AOutput + '.');
  end
  else
  begin
    Tool := FindProgram('pdftops');
    if Tool = '' then Tool := FindProgram('pdftocairo');
    if Tool = '' then Tool := FindGhostscript;
    if Tool = '' then
      raise EPrintError.Create('Printing to a PostScript file needs pdftops ' +
        '(poppler-utils) or Ghostscript.');
    Job := BuildPsConversion(Tool, APdf, AOutput);
  end;
  if not RunCapture(Job.Command, Job.Args, True, Msg) then
    raise EPrintError.Create('Cannot write ' + AOutput + ': ' + Msg);
  Result := 'Printed to ' + AOutput + '.';
end;

function PrintPdfFile(const AFileName, APrinter: string; ACopies: Integer): string;
begin
  Result := PrintPdfFileEx(AFileName, APrinter, ACopies, nil);
end;

function PrintPdfFileEx(const AFileName, APrinter: string; ACopies: Integer;
  AOptions: TStrings): string;
{$IFNDEF MSWINDOWS}
var
  Lp, Msg, Ps, Tool: string;
  Job, Conv: TPrintJob;
begin
  if not FileExists(AFileName) then
    raise EPrintError.Create('There is nothing to print.');
  if ACopies < 1 then
    ACopies := 1;
  Lp := FindProgram('lp');
  if Lp = '' then
    Lp := FindProgram('lpr');
  if Lp <> '' then
  begin
    Job := MakeJob(Lp, AFileName, APrinter, ACopies, AOptions);
    if not RunJob(Job, Msg) then
    begin
      if not IsUnsupportedFormatMessage(Msg) then
        raise EPrintError.Create('The print command failed: ' + Msg);
      { The queue has no PDF filter: give it PostScript instead. }
      Ps := ChangeFileExt(AFileName, '.ps');
      Tool := FindProgram('pdftops');
      if Tool = '' then Tool := FindProgram('pdftocairo');
      if Tool = '' then Tool := FindProgram('gs');
      if Tool = '' then
        raise EPrintError.Create('This printer queue cannot take PDF files (' + Msg +
          ') and no PDF-to-PostScript converter was found.' + LineEnding +
          'Install cups-filters, or poppler-utils (pdftops), or ghostscript.');
      Conv := BuildPsConversion(Tool, AFileName, Ps);
      try
        if not RunJob(Conv, Msg) then
          raise EPrintError.Create('Converting the PDF to PostScript failed: ' + Msg);
        Job := MakeJob(Lp, Ps, APrinter, ACopies, AOptions);
        if not RunJob(Job, Msg) then
        begin
          { Neither PDF nor PostScript: a text-only queue such as the
            braille embosser (CUPS-BRF-Printer) that cups-filters installs. }
          if IsUnsupportedFormatMessage(Msg) then
            raise EPrintError.Create('The printer "' + APrinter +
              '" accepts neither PDF nor PostScript; it is probably a ' +
              'text-only or braille queue.  Choose a different printer.' +
              LineEnding + LineEnding + Msg);
          raise EPrintError.Create('The print command failed: ' + Msg);
        end;
      finally
        DeleteFile(Ps);
      end;
    end;
    if APrinter <> '' then
      Result := 'Sent to printer ' + APrinter + '.'
    else
      Result := 'Sent to the default printer.';
    Exit;
  end;
  if OpenWithViewer(AFileName) then
    Exit('No print command was found, so the PDF was opened in your PDF viewer: print it from there.');
  raise EPrintError.Create('No print command (lp) and no PDF viewer were found.');
end;
{$ELSE}
var
  R: PtrUInt;
begin
  if not FileExists(AFileName) then
    raise EPrintError.Create('There is nothing to print.');
  if APrinter <> '' then
    { "printto" prints on a named printer; Adobe Reader and most PDF
      programs support it. }
    R := ShellExecuteW(0, 'printto', PWideChar(UnicodeString(UTF8Decode(AFileName))),
      PWideChar(UnicodeString(UTF8Decode('"' + APrinter + '"'))), nil, SW_HIDE)
  else
    R := ShellExecuteW(0, 'print', PWideChar(UnicodeString(UTF8Decode(AFileName))), nil, nil, SW_HIDE);
  if R <= 32 then
  begin
    R := ShellExecuteW(0, 'open', PWideChar(UnicodeString(UTF8Decode(AFileName))), nil, nil, SW_SHOWNORMAL);
    if R <= 32 then
      raise EPrintError.Create('Windows has no program to print or open PDF files.');
    Exit('No program is set to print PDF files, so the PDF was opened: print it from there.');
  end;
  if APrinter <> '' then
    Result := 'Sent to printer ' + APrinter + ' through your PDF program.'
  else
    Result := 'Sent to the default printer through your PDF program.';
end;
{$ENDIF}

end.
