unit OwnedObjects;

{ TOwned<T>, a record that frees an object when the routine it is declared in
  ends: normally, by Exit or by an exception.  It does the work of a
  try..finally:

    var
      SB: TUnicodeStringBuilder;
      SBOwner: specialize TOwned<TUnicodeStringBuilder>;
    begin
      SB := SBOwner.Own(TUnicodeStringBuilder.Create);
      ...

  Several of these in one routine are freed in no particular order, and only
  at its end.  Where the order matters, or the object has to go sooner (a file
  that is closed and then renamed, a dialog before a long export), use
  try..finally or FreeInstance.  Do not copy one that holds an object: both
  copies would free it. }

{$I defines.inc}
{$modeswitch advancedrecords}

interface

type
  generic TOwned<T: class> = record
  private
    FInstance: T;

  public
    class operator Finalize(var ARecord: TOwned);
    class operator Initialize(var ARecord: TOwned);
    { Frees the object before the end of the routine.  Safe to call twice. }
    procedure FreeInstance;
    { Takes AValue, which may be nil, and returns it.  Frees the object held
      before. }
    function Own(AValue: T): T;
  end;

implementation

uses
  SysUtils;

class operator TOwned.Finalize(var ARecord: TOwned);
begin
  ARecord.FreeInstance;
end;

procedure TOwned.FreeInstance;
begin
  FreeAndNil(FInstance);
end;

class operator TOwned.Initialize(var ARecord: TOwned);
begin
  ARecord.FInstance := nil;
end;

function TOwned.Own(AValue: T): T;
begin
  if FInstance <> AValue then
    FreeInstance;
  FInstance := AValue;
  Result := AValue;
end;

end.
