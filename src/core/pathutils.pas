unit PathUtils;

{ Cross-platform path joining.
  Never join a directory and a file name with a raw '+'.  Always call
  CombinePath so separators are correct on every platform, which matters
  most before any CompareStr on full paths.

  NOTE: the project convention is for CombinePath to wrap
  uUtils.TFilePath.Combine.  That unit is not part of this repository, so
  this implementation uses the RTL's ConcatPaths.  To switch, replace the
  body of CombinePath with a call to uUtils.TFilePath.Combine. }

{$I defines.inc}

interface

function CombinePath(const ADir, AName: string): string;
function CombinePath(const AParts: array of string): string;

implementation

uses
  SysUtils;

function CombinePath(const ADir, AName: string): string;
begin
  Result := ConcatPaths([ADir, AName]);
end;

function CombinePath(const AParts: array of string): string;
begin
  Result := ConcatPaths(AParts);
end;

end.
