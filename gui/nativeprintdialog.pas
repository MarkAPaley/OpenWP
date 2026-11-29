unit NativePrintDialog;

{ The operating system's own Print dialog, where there is one OpenWP can use.

  On Linux (the GTK 2 widgetset) this is GTK's print dialog.  It always offers
  "Print to File" (PDF or PostScript), so a document can be printed to a file
  even when no printer is switched on, and it shows the printer-specific
  choices (two-sided, quality, ...) that CUPS reports.  OpenWP still makes
  the PDF itself and sends it with `lp`, so GTK only asks the questions.

  Elsewhere RunNativePrintDialog returns npUnavailable and the caller uses
  OpenWP's own Print dialog. }

{$I defines.inc}

interface

uses
  Classes, SysUtils, Forms;

type
  TNativePrintResult = (
    npUnavailable, { no native dialog here: use the built-in one }
    npCancelled,
    npPrinter,     { print on APrinter with ACopies and AOptions }
    npFile);       { print to AFile in AFormat ('pdf' or 'ps') }

  TNativePrintChoice = record
    Printer: string;
    Copies: Integer;
    Options: TStringList;   { CUPS job options, "name=value"; owned by caller }
    FileName: string;
    Format: string;
    PageRanges: string;     { '' for all pages, else "1-3,5" }
  end;

{ Shows the native Print dialog.  ADocName names the default output file
  ("Letter.wpd" -> "Letter.pdf"); ASettingsFile is where the dialog's choices
  are kept between runs.  AChoice.Options must be created by the caller. }
function RunNativePrintDialog(AParent: TCustomForm; const ADocName,
  ASettingsFile: string; var AChoice: TNativePrintChoice): TNativePrintResult;

implementation

{$IFDEF LCLgtk2}
uses
  Printing, glib2, gtk2;

const
  GtkLib = 'libgtk-x11-2.0.so';

  GTK_RESPONSE_OK = -5;

  GTK_PRINT_CAPABILITY_COPIES       = 1 shl 1;
  GTK_PRINT_CAPABILITY_COLLATE      = 1 shl 2;
  GTK_PRINT_CAPABILITY_REVERSE      = 1 shl 3;
  GTK_PRINT_CAPABILITY_GENERATE_PDF = 1 shl 5;
  GTK_PRINT_CAPABILITY_GENERATE_PS  = 1 shl 6;
  GTK_PRINT_CAPABILITY_NUMBER_UP    = 1 shl 8;

  GTK_PRINT_PAGES_RANGES = 2;

type
  TGtkPageRange = record
    StartPage, EndPage: gint;
  end;
  PGtkPageRange = ^TGtkPageRange;

  TGtkPrintSettingsFunc = procedure(Key, Value: PGChar; Data: gpointer); cdecl;

function gtk_print_unix_dialog_new(Title: PGChar; Parent: PGtkWindow): PGtkWidget;
  cdecl; external GtkLib;
procedure gtk_print_unix_dialog_set_settings(Dialog: PGtkWidget; Settings: gpointer);
  cdecl; external GtkLib;
function gtk_print_unix_dialog_get_settings(Dialog: PGtkWidget): gpointer;
  cdecl; external GtkLib;
function gtk_print_unix_dialog_get_selected_printer(Dialog: PGtkWidget): gpointer;
  cdecl; external GtkLib;
procedure gtk_print_unix_dialog_set_manual_capabilities(Dialog: PGtkWidget; Caps: guint);
  cdecl; external GtkLib;
function gtk_print_settings_new: gpointer; cdecl; external GtkLib;
function gtk_print_settings_new_from_file(FileName: PGChar; Error: PPGError): gpointer;
  cdecl; external GtkLib;
function gtk_print_settings_to_file(Settings: gpointer; FileName: PGChar;
  Error: PPGError): gboolean; cdecl; external GtkLib;
function gtk_print_settings_get(Settings: gpointer; Key: PGChar): PGChar;
  cdecl; external GtkLib;
procedure gtk_print_settings_set(Settings: gpointer; Key, Value: PGChar);
  cdecl; external GtkLib;
function gtk_print_settings_get_print_pages(Settings: gpointer): gint;
  cdecl; external GtkLib;
function gtk_print_settings_get_page_ranges(Settings: gpointer; NumRanges: Pgint): PGtkPageRange;
  cdecl; external GtkLib;
procedure gtk_print_settings_foreach(Settings: gpointer; Func: TGtkPrintSettingsFunc;
  Data: gpointer); cdecl; external GtkLib;
function gtk_printer_get_name(Printer: gpointer): PGChar; cdecl; external GtkLib;
function gtk_printer_is_virtual(Printer: gpointer): gboolean; cdecl; external GtkLib;

procedure CollectSetting(Key, Value: PGChar; Data: gpointer); cdecl;
begin
  TStrings(Data).Add(StrPas(Key) + '=' + StrPas(Value));
end;

{ The page ranges as "1-3,5" (GTK counts from 0; an open end is "N-"). }
function PageRangesText(Settings: gpointer): string;
var
  Ranges, R: PGtkPageRange;
  N, I: gint;
begin
  Result := '';
  if gtk_print_settings_get_print_pages(Settings) <> GTK_PRINT_PAGES_RANGES then
    Exit;
  N := 0;
  Ranges := gtk_print_settings_get_page_ranges(Settings, @N);
  if Ranges = nil then
    Exit;
  try
    for I := 0 to N - 1 do
    begin
      R := Ranges + I;
      if Result <> '' then
        Result := Result + ',';
      Result := Result + IntToStr(R^.StartPage + 1);
      if R^.EndPage < 0 then
        Result := Result + '-'
      else if R^.EndPage > R^.StartPage then
        Result := Result + '-' + IntToStr(R^.EndPage + 1);
    end;
  finally
    g_free(Ranges);
  end;
end;

function UriToFileName(const AUri: string): string;
var
  P: PGChar;
begin
  Result := '';
  if AUri = '' then
    Exit;
  P := g_filename_from_uri(PGChar(AUri), nil, nil);
  if P <> nil then
  begin
    Result := StrPas(P);
    g_free(P);
  end;
end;

function FileNameToUri(const AFileName: string): string;
var
  P: PGChar;
begin
  Result := '';
  P := g_filename_to_uri(PGChar(AFileName), nil, nil);
  if P <> nil then
  begin
    Result := StrPas(P);
    g_free(P);
  end;
end;

{ Points "Print to File" at ADocName in the folder used last time (or the
  home folder), with the extension of the format chosen last time. }
procedure SetDefaultOutput(Settings: gpointer; const ADocName: string);
var
  Folder, Ext, Base: string;
  P: PGChar;
begin
  P := gtk_print_settings_get(Settings, 'output-file-format');
  if P <> nil then
    Ext := StrPas(P)
  else
    Ext := '';
  if (Ext <> 'pdf') and (Ext <> 'ps') then
    Ext := 'pdf';
  Folder := '';
  P := gtk_print_settings_get(Settings, 'output-uri');
  if P <> nil then
    Folder := ExtractFilePath(UriToFileName(StrPas(P)));
  if (Folder = '') or not DirectoryExists(Folder) then
    Folder := IncludeTrailingPathDelimiter(GetUserDir);
  if ADocName <> '' then
    Base := ChangeFileExt(ExtractFileName(ADocName), '')
  else
    Base := 'Untitled';
  gtk_print_settings_set(Settings, 'output-file-format', PGChar(Ext));
  gtk_print_settings_set(Settings, 'output-uri',
    PGChar(FileNameToUri(Folder + Base + '.' + Ext)));
end;

function RunNativePrintDialog(AParent: TCustomForm; const ADocName,
  ASettingsFile: string; var AChoice: TNativePrintChoice): TNativePrintResult;
var
  Dialog: PGtkWidget;
  Settings, Printer: gpointer;
  All: TStringList;
  Uri, Fmt: string;
  P: PGChar;
  Response: gint;
begin
  Result := npCancelled;
  AChoice.Printer := '';
  AChoice.Copies := 1;
  AChoice.FileName := '';
  AChoice.Format := '';
  AChoice.PageRanges := '';
  AChoice.Options.Clear;

  Settings := nil;
  if (ASettingsFile <> '') and FileExists(ASettingsFile) then
    Settings := gtk_print_settings_new_from_file(PGChar(ASettingsFile), nil);
  if Settings = nil then
    Settings := gtk_print_settings_new;
  SetDefaultOutput(Settings, ADocName);

  if (AParent <> nil) and AParent.HandleAllocated then
    {$push}{$warn 4055 off}  { an LCL gtk2 handle is the widget pointer }
    Dialog := gtk_print_unix_dialog_new('Print', PGtkWindow(Pointer(AParent.Handle)))
    {$pop}
  else
    Dialog := gtk_print_unix_dialog_new('Print', nil);
  try
    { What OpenWP does itself; it also limits "Print to File" to PDF and
      PostScript, the two formats it can write. }
    gtk_print_unix_dialog_set_manual_capabilities(Dialog,
      GTK_PRINT_CAPABILITY_COPIES or GTK_PRINT_CAPABILITY_COLLATE or
      GTK_PRINT_CAPABILITY_REVERSE or GTK_PRINT_CAPABILITY_NUMBER_UP or
      GTK_PRINT_CAPABILITY_GENERATE_PDF or GTK_PRINT_CAPABILITY_GENERATE_PS);
    gtk_print_unix_dialog_set_settings(Dialog, Settings);
    g_object_unref(Settings);
    Settings := nil;

    Response := gtk_dialog_run(PGtkDialog(Dialog));
    if Response <> GTK_RESPONSE_OK then
      Exit(npCancelled);

    Settings := gtk_print_unix_dialog_get_settings(Dialog);
    Printer := gtk_print_unix_dialog_get_selected_printer(Dialog);
    if Settings = nil then
      Exit(npCancelled);
    if Printer = nil then
    begin
      g_object_unref(Settings);
      Exit(npCancelled);
    end;
    try
      if ASettingsFile <> '' then
      begin
        ForceDirectories(ExtractFilePath(ASettingsFile));
        gtk_print_settings_to_file(Settings, PGChar(ASettingsFile), nil);
      end;

      AChoice.PageRanges := PageRangesText(Settings);
      P := gtk_print_settings_get(Settings, 'output-uri');
      if P <> nil then Uri := StrPas(P) else Uri := '';

      if gtk_printer_is_virtual(Printer) and (Uri <> '') then
      begin
        { "Print to File" }
        AChoice.FileName := UriToFileName(Uri);
        P := gtk_print_settings_get(Settings, 'output-file-format');
        if P <> nil then Fmt := StrPas(P) else Fmt := '';
        if Fmt = '' then
          Fmt := LowerCase(Copy(ExtractFileExt(AChoice.FileName), 2, MaxInt));
        if Fmt = '' then
          Fmt := 'pdf';
        AChoice.Format := Fmt;
        Exit(npFile);
      end;

      if gtk_printer_is_virtual(Printer) then
        raise EPrintError.Create('OpenWP cannot print through "' +
          StrPas(gtk_printer_get_name(Printer)) + '"; choose a printer or Print to File.');

      AChoice.Printer := StrPas(gtk_printer_get_name(Printer));
      All := TStringList.Create;
      try
        gtk_print_settings_foreach(Settings, @CollectSetting, All);
        { Replace GTK's 0-based ranges with the 1-based ones CUPS wants. }
        All.Values['page-ranges'] := AChoice.PageRanges;
        GtkSettingsToLpOptions(All, AChoice.Options, AChoice.Copies, Uri);
      finally
        All.Free;
      end;
      Result := npPrinter;
    finally
      g_object_unref(Settings);
    end;
  finally
    gtk_widget_destroy(Dialog);
  end;
end;

{$ELSE}

function RunNativePrintDialog(AParent: TCustomForm; const ADocName,
  ASettingsFile: string; var AChoice: TNativePrintChoice): TNativePrintResult;
begin
  Result := npUnavailable;
end;

{$ENDIF}

end.
