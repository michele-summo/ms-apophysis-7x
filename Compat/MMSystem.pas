{ sndPlaySound tramite i lettori audio di sistema. }
unit MMSystem;
{$mode delphi}{$H+}
interface
const SND_ASYNC = 1; SND_FILENAME = $20000; SND_NODEFAULT = 2; SND_LOOP = 8; SND_SYNC = 0;
  SND_NOSTOP = 16; SND_ALIAS_ID = $110000;
  // identificativi dei suoni di sistema di Windows: su Linux equivalgono a un segnale acustico
  SND_ALIAS_SYSTEMASTERISK = $2A53; SND_ALIAS_SYSTEMEXCLAMATION = $2153;
function sndPlaySound(name: PChar; flags: Cardinal): Boolean;
implementation
{$ifdef MSWINDOWS}
function PlaySoundW(name: PWideChar; module: THandle; flags: Cardinal): LongBool; stdcall; external 'winmm.dll';
function sndPlaySound(name: PChar; flags: Cardinal): Boolean;
begin
  // gli identificativi dei suoni di sistema sono numeri, non testi
  if flags and SND_ALIAS_ID = SND_ALIAS_ID then Result := PlaySoundW(PWideChar(name), 0, flags)
  else Result := PlaySoundW(PWideChar(UTF8Decode(string(name))), 0, flags);
end;
{$else}
uses Classes, SysUtils, Process, FileUtil;
function sndPlaySound(name: PChar; flags: Cardinal): Boolean;
const players: array[0..2] of string = ('paplay', 'pw-play', 'aplay');
var p: TProcess; i: Integer; exe: string;
begin
  Result := False;
  if flags and SND_ALIAS_ID = SND_ALIAS_ID then begin SysUtils.Beep; Exit(True); end;
  if (name = nil) or not FileExists(string(name)) then Exit;
  for i := 0 to High(players) do begin
    exe := FindDefaultExecutablePath(players[i]); if exe = '' then Continue;
    p := TProcess.Create(nil);
    try
      p.Executable := exe; p.Parameters.Add(string(name)); p.Execute; Exit(True);
    finally p.Free; end;
  end;
end;
{$endif}
end.
