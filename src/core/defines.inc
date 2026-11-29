{ Common compiler settings for every unit in the project.

  Standard Object Pascal (objfpc) only: no Delphi-specific extensions.

  String policy
    * Document text, XML content and anything shown to the user as document
      content is UnicodeString, always spelled out.
    * `string` (AnsiString) is used only where the RTL expects it: file
      names and exception messages.  The project runs with the UTF-8
      default system codepage (see SetupUtf8 in the programs), so those
      are UTF-8.
    * Source files are UTF-8 (codepage directive below) so literals such as
      Hebrew text convert correctly. }
{$mode objfpc}
{$H+}
{$codepage UTF8}

{ "Parameter not used": event handlers and overrides must keep the
  signature they are given, so an unused parameter is normal here. }
{$warn 5024 off}
