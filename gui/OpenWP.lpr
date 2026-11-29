program OpenWP;

{$I defines.inc}

uses
  {$IFDEF UNIX}cwstring,{$ENDIF}
  {$IFDEF UNIX}cthreads,{$ENDIF}
  Interfaces, Forms, AppSetup, FontRegister, AppIcon, MainForm;

var
  Main: TMainForm;

{$R *.res}

begin
  SetupUtf8;
  RegisterBuiltInFonts;
  Application.Title := 'OpenWP';
  Application.Scaled := True;
  Application.Initialize;
  ApplyAppIcon;
  Application.CreateForm(TMainForm, Main);
  if ParamCount > 0 then
    Main.OpenOnStart(ParamStr(1));
  Application.Run;
end.
