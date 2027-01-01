{ Diagnostica: "kill -USR1 <pid>" stampa su stderr la catena delle chiamate in corso.
  Attiva solo se la variabile d'ambiente APO_DEBUG e' impostata. }
unit DebugTrace;
{$mode delphi}{$H+}
interface
implementation
uses BaseUnix, SysUtils;

procedure OnUsr1(sig: LongInt; info: PSigInfo; ctx: PSigContext); cdecl;
var p: PPtrUInt; n: Integer; s: string; lo, hi: PtrUInt;
begin
  WriteLn(StdErr, 'catena delle chiamate:');
  WriteLn(StdErr, BackTraceStrFunc(CodePointer(ctx^.rip)));
  // scansione dello stack: funziona anche dove il compilatore omette i frame (puo' dare voci in piu')
  p := PPtrUInt(ctx^.rsp); n := 0; lo := PtrUInt(@OnUsr1) and not PtrUInt($FFFFFF); hi := lo + $4000000;
  while (PtrUInt(p) < PtrUInt(StackTop)) and (n < 60) do begin
    if (p^ > $400000) and (p^ < hi) then begin
      s := BackTraceStrFunc(CodePointer(p^));
      if (Pos('build/src', s) > 0) or (Pos('.lpr', s) > 0) then begin WriteLn(StdErr, s); Inc(n); end;
    end;
    Inc(p);
  end;
  Flush(StdErr);
end;

var a: SigActionRec;
initialization
  if GetEnvironmentVariable('APO_DEBUG') <> '' then begin
    FillChar(a, SizeOf(a), 0);
    a.sa_handler := SigActionHandler(@OnUsr1); a.sa_flags := SA_SIGINFO;
    fpSigAction(SIGUSR1, @a, nil);
  end;
end.
