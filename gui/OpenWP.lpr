program OpenWP;

{$I defines.inc}

uses
  {$IFDEF UNIX}cwstring,{$ENDIF}
  {$IFDEF UNIX}cthreads,{$ENDIF}
  Interfaces, Forms, AppSetup, FontRegister, AppIcon, UITranslation, EditMenuFix, MainForm;

var
  Main: TMainForm;

{$R *.res}

begin
  SetupUtf8;
  { Before any window is made: they take their text when they are built. }
  ApplyUILanguage;
  RegisterBuiltInFonts;
  Application.Title := 'OpenWP';
  Application.Scaled := True;
  Application.Initialize;
  { Cut, Copy, Paste and Delete in a text field's own right-click menu (GTK2). }
  InstallEditMenuFix;
  ApplyAppIcon;
  Application.CreateForm(TMainForm, Main);
  if ParamCount > 0 then
    Main.OpenOnStart(ParamStr(1));
  Application.Run;
end.
