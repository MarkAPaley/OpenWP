unit PlatformKeys;

{ The keys each system's users expect.  The program is written with Ctrl
  throughout; on macOS this unit turns that into Command, and the Mac's own
  ways of moving about in text into the ones the editor knows.  Everywhere
  else it changes nothing. }

{$I defines.inc}

interface

uses
  Classes, SysUtils, Controls, Menus, LCLType;

{ The shortcut for a menu command.  On macOS Ctrl becomes Command, except
  with H, M and Space, which with Command mean Hide, Minimise and Spotlight
  there: those stay with Ctrl. }
function CommandShortCut(AKey: Word; AShift: TShiftState): TShortCut;

{ A key pressed in an editor, as the editor knows it.  On macOS:
    Command+Left, Right     start and end of the line (Home, End)
    Command+Up, Down        start and end of the document (Ctrl+Home, End)
    Option+arrows, Delete   by word or paragraph (Ctrl)
    Command+anything else   Ctrl
  A key already translated is left as it is, so a control may do this again
  before passing the key to its ancestor. }
procedure TranslateEditingKey(var AKey: Word; var AShift: TShiftState);

{ AText, which names keys as "Ctrl+S", with the Mac's Command sign in place
  of Ctrl on macOS. }
function KeyNames(const AText: string): string;

implementation

function CommandShortCut(AKey: Word; AShift: TShiftState): TShortCut;
begin
  {$IFDEF DARWIN}
  if (ssCtrl in AShift) and not (AKey in [VK_H, VK_M, VK_SPACE]) then
    AShift := AShift - [ssCtrl] + [ssMeta];
  {$ENDIF}
  Result := ShortCut(AKey, AShift);
end;

function KeyNames(const AText: string): string;
begin
  Result := AText;
  {$IFDEF DARWIN}
  { "Strg" is German. }
  Result := StringReplace(Result, 'Ctrl+', #$E2#$8C#$98, [rfReplaceAll]);
  Result := StringReplace(Result, 'Strg+', #$E2#$8C#$98, [rfReplaceAll]);
  {$ENDIF}
end;

procedure TranslateEditingKey(var AKey: Word; var AShift: TShiftState);
begin
  {$IFDEF DARWIN}
  if ssMeta in AShift then
  begin
    AShift := AShift - [ssMeta] + [ssCtrl];
    case AKey of
      VK_LEFT, VK_RIGHT:
        begin
          if AKey = VK_LEFT then AKey := VK_HOME else AKey := VK_END;
          Exclude(AShift, ssCtrl);
        end;
      VK_UP: AKey := VK_HOME;
      VK_DOWN: AKey := VK_END;
    end;
  end
  else if (ssAlt in AShift) and
    (AKey in [VK_LEFT, VK_RIGHT, VK_UP, VK_DOWN, VK_BACK, VK_DELETE]) then
    AShift := AShift - [ssAlt] + [ssCtrl];
  {$ENDIF}
end;

end.
