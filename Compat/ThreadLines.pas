{ Righe di testo scritte da un thread e mostrate dal thread principale: le finestre della LCL
  si possono toccare solo da li'. Sostituisce in modo trasparente il TStrings di un TMemo. }
unit ThreadLines;
{$mode delphi}{$H+}
interface
uses Classes, SysUtils, SyncObjs;
type
  TThreadLines = class(TStringList)
  private
    FTarget: TStrings;
    FPending: TStringList;
    FLock: TCriticalSection;
    procedure Flush;
  public
    constructor Create(ATarget: TStrings);
    destructor Destroy; override;
    function Add(const S: string): Integer; override;
  end;
implementation

constructor TThreadLines.Create(ATarget: TStrings);
begin
  inherited Create;
  FTarget := ATarget; FPending := TStringList.Create; FLock := TCriticalSection.Create;
end;

destructor TThreadLines.Destroy;
begin
  if GetCurrentThreadId = MainThreadID then Flush;
  TThread.RemoveQueuedEvents(Flush);
  FPending.Free; FLock.Free;
  inherited;
end;

function TThreadLines.Add(const S: string): Integer;
begin
  FLock.Enter;
  try FPending.Add(S); Result := FPending.Count - 1; finally FLock.Leave; end;
  if GetCurrentThreadId = MainThreadID then Flush else TThread.Queue(nil, Flush);
end;

procedure TThreadLines.Flush;
var i: Integer; l: TStringList;
begin
  l := TStringList.Create;
  try
    FLock.Enter;
    try l.Assign(FPending); FPending.Clear; finally FLock.Leave; end;
    for i := 0 to l.Count - 1 do FTarget.Add(l[i]);
  finally l.Free; end;
end;
end.
