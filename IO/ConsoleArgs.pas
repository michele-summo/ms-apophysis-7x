{ Recognizes the command line options (see ConsoleMode).
  It must stay the first unit of ours in the program: on Linux, Qt chooses the display while the
  units are being initialized, and in console mode there must be no need for a display. }
unit ConsoleArgs;

{$mode delphi}{$H+}

interface

// true if the command line asks for console mode (at least one of our options is present)
function ConsoleRequested: boolean;

implementation

const
  OptionNames: array[0..67] of string = (
    '-o', '--output', '-w', '--width', '-H', '--height', '-q', '--quality', '-s', '--oversample',
    '-f', '--filter', '-i', '--index', '-n', '--name', '-j', '--threads', '--fine-textures', '--cpu', '--priority', '--cores', '--jpeg-quality', '--image-quality', '--lossless',
    '-a', '--all', '-t', '--transparent', '--quiet', '--info', '--variations', '--plugins',
    '--noise', '--noise-amount', '--noise-tune', '--noise-remove', '--noise-rest', '--tones', '--noise-where', '--noise-points', '--noise-spread', '--noise-minimum', '--noise-uniform', '--noise-strength', '--noise-radius',
    '--noise-patch', '--noise-falloff', '--noise-threshold', '--noise-detail', '--noise-balance', '--spots', '--spot-size', '--noise-space', '--noise-tolerance', '--speckles',
    '--reactions', '--backdrop', '--memory', '--partial', '--resume', '--save-every', '--raw', '--develop', '--stop-after', '-h', '--help', '--version');

function IsOption(const s: string): boolean;
var
  i, p: integer;
  key: string;
begin
  key := s;
  p := Pos('=', key);
  if (p > 0) and (Copy(key, 1, 2) = '--') then key := Copy(key, 1, p - 1);
  Result := true;
  for i := 0 to High(OptionNames) do
    if key = OptionNames[i] then exit;
  Result := false;
end;

function ConsoleRequested: boolean;
var
  i: integer;
begin
  Result := true;
  for i := 1 to ParamCount do
    if IsOption(ParamStr(i)) then exit;
  Result := false;
end;

{$ifdef UNIX}
function setenv(name, value: PAnsiChar; overwrite: integer): integer; cdecl; external 'c';

initialization
  if ConsoleRequested then
    setenv('QT_QPA_PLATFORM', 'offscreen', 1);
{$endif}

end.
