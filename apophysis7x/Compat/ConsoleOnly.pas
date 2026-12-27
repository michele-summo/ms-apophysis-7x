{ Prima unit di aporender: programma senza finestre, Qt non deve cercare uno schermo. }
unit ConsoleOnly;
{$mode delphi}
interface
implementation
function setenv(name, value: PAnsiChar; overwrite: Integer): Integer; cdecl; external 'c';
initialization
  setenv('QT_QPA_PLATFORM', 'offscreen', 1);
end.
