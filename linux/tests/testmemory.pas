{ Rendering che non stanno in memoria (a fette, con i contatori su disco) e rendering lasciati a metà: il risultato
  dev'essere quello di un rendering intero. }
unit testmemory;
{$mode delphi}{$H+}
interface
uses fpcunit, testregistry, ScanBuf, ControlPoint, RenderingInterface;
type
  TTestMemory = class(TTestCase)
  protected
    procedure TearDown; override;
  published
    procedure SlicesFollowTheMemory;
    procedure SlicesLookLikeTheWhole;
    procedure ManySlicesHaveTheSameLight;
    procedure CountersOnTheDisk;
    procedure HalfDoneAndResumed;
    procedure HalfDoneWithEverything;
    procedure HalfDoneInSlices;
    procedure StoppedTwiceInTheSameSlice;
    procedure ResumedWithLessMemory;
    procedure HalfDoneOnTheDisk;
    procedure SavedNowAndThen;
    procedure StoppedAtTheLastMoment;
    procedure DamagedFilesAreRefused;
    procedure ThreadStopsAndSaves;
    procedure ThreadsOfTheOptions;
    procedure LimitOfTheCpu;
    {$ifdef MSWINDOWS}procedure PriorityAndProcessors;{$endif}
    procedure NothingElseRunsWhileRendering;
  end;
function PartialName: string;
function Flame(density: Double; const more: string = ''; const xmore: string = ''): TControlPoint;
function Diff(a, b: TScanBuffer): Double;
function Light(a: TScanBuffer; first, last: Integer): Double;
function NewRenderer(cp: TControlPoint; threads: Integer = 2; memory: Integer = 0): TBaseRenderer;
function Picture(r: TBaseRenderer): TScanBuffer;
procedure CheckLike(const what: string; cp: TControlPoint; r: TBaseRenderer);
// lascia a metà, in PartialName
procedure StopAndSaveAt(cp: TControlPoint; at: Double; memory, slice: Integer);
implementation
uses {$ifdef MSWINDOWS}Windows, {$endif}SysUtils, StrUtils, Classes, Math, Graphics, Global, RenderingImplementation, RenderThread,
  RenderStore, NoiseReduction, CpuLimit, testengine;
type
  // ferma il rendering quando arriva a un certo punto
  TStopper = class Renderer: TBaseRenderer; At: Double; Slice, Calls: Integer; procedure Progress(p: Double); end;

procedure TStopper.Progress(p: Double);
begin
  Inc(Calls); if (Renderer <> nil) and (p < 1) and (p >= At) and (Renderer.Slice >= Slice) then Renderer.StopAndSave;
end;

function PartialName: string; begin Result := GetTempDir + 'prova-meta' + PARTIAL_EXT; end;
procedure TTestMemory.TearDown; begin DeleteFile(PartialName); DeleteFile(PartialName + '.new'); end;

function Flame(density: Double; const more: string = ''; const xmore: string = ''): TControlPoint;
begin
  Result := ParseFlame('<flame name="m" version="Apophysis MS" size="200 151" center="0.1 0.2" scale="60" oversample="2" filter="0.4" quality="' + FloatToStr(density) +
    '" background="0 0 0" brightness="4" gamma="4" ' + more + '>' +
    '<xform weight="0.5" color="0" linear3D="1" coefs="0.6 0.1 -0.1 0.6 0.5 0" ' + xmore + '/><xform weight="0.5" color="0.8" spherical="0.3" linear3D="0.7" coefs="0.5 -0.3 0.3 0.5 -0.5 0.4"/>' +
    '<xform weight="0.3" color="0.4" linear3D="1" coefs="0.4 0 0 0.4 0 -0.8"/>' + Palette(255, 170, 90) + '</flame>');
  Result.spatial_oversample := 2; Result.sample_density := density; Result.spatial_filter_radius := 0.4;
end;

function Diff(a, b: TScanBuffer): Double;
var x, y: Integer; s: Double;
begin
  s := 0; for y := 0 to a.Height - 1 do for x := 0 to a.Width * 3 - 1 do s := s + Sqr(PByte(a[y])[x] - PByte(b[y])[x]);
  Result := Sqrt(s / (a.Height * a.Width * 3));
end;

function Light(a: TScanBuffer; first, last: Integer): Double;
var x, y: Integer;
begin
  Result := 0; for y := first to last do for x := 0 to a.Width * 3 - 1 do Result := Result + PByte(a[y])[x];
  Result := Result / ((last - first + 1) * a.Width * 3);
end;

function NewRenderer(cp: TControlPoint; threads: Integer = 2; memory: Integer = 0): TBaseRenderer;
begin
  if threads > 1 then begin Result := TRenderWorkerMT.Create; Result.NumThreads := threads; end else Result := TRenderWorkerST.Create;
  Result.MaxMem := memory; Result.SetCP(cp); Result.PartialFile := PartialName; Result.FlameText := '<flame/>';
end;

function Picture(r: TBaseRenderer): TScanBuffer; begin Result := TScanBuffer.CreateFrom(r.GetImage); end;

function Whole(cp: TControlPoint): TScanBuffer;
var r: TBaseRenderer;
begin r := NewRenderer(cp); try r.Render; Result := Picture(r); finally r.Free; end; end;

// il rendering riportato: quanto differisce da due rendering interi, in rapporto a quanto differiscono tra loro
procedure CheckLike(const what: string; cp: TControlPoint; r: TBaseRenderer);
var a, b, c: TScanBuffer; own, d: Double;
begin
  a := Whole(cp); b := Whole(cp); c := Picture(r);
  try
    own := Diff(a, b); d := Diff(a, c);
    TAssert.AssertTrue(Format('%s: %.3f contro %.3f', [what, d, own]), d < own * 1.3 + 0.05);
    TAssert.AssertEquals(what + ': luce', Light(a, 0, a.Height - 1), Light(c, 0, a.Height - 1), Light(a, 0, a.Height - 1) * 0.02);
  finally a.Free; b.Free; c.Free; end;
end;

procedure TTestMemory.SlicesFollowTheMemory;
var cp: TControlPoint; r: TBaseRenderer; n, m: Integer; memory: Int64;
begin
  AssertTrue('memoria libera', UsableMemory > 0);
  cp := Flame(5); cp.AdjustScale(1000, 800); m := MaxInt;
  try
    for n in TArray<Integer>.Create(20, 40, 80, 400) do begin
      r := NewRenderer(cp, 2, n); try r.Foresee(m, memory); finally r.Free; end;
      if n = 400 then AssertEquals('basta', 1, m) else AssertTrue(Format('%d MB: %d parti', [n, m]), m > 1);
      AssertTrue(Format('%d byte', [memory]), memory > 100 shl 20);
    end;
    r := NewRenderer(cp); try r.Foresee(m, memory); AssertEquals('automatico', 1, m); finally r.Free; end;
    // un'immagine enorme non va oltre la memoria libera
    cp.AdjustScale(60000, 50000); r := NewRenderer(cp); try r.Foresee(m, memory); AssertTrue('enorme', (m > 1) or (UsableMemory > memory)); finally r.Free; end;
  finally cp.Free; end;
end;

procedure TTestMemory.SlicesLookLikeTheWhole;
var cp: TControlPoint; r: TBaseRenderer; t: Integer; n: TNoiseSettings;
begin
  n := DefaultNoise;
  for t := 1 to 2 do begin
    cp := Flame(60, StrUtils.IfThen(t = 1, '', 'angle="0.5"')); r := NewRenderer(cp, t, 2);
    try r.Noise := n; r.Render; AssertFalse(r.Failed); AssertTrue(Format('%d parti', [r.NrSlices]), r.NrSlices > 2); CheckLike('a fette', cp, r); finally r.Free; cp.Free; end;
  end;
end;

procedure TTestMemory.ManySlicesHaveTheSameLight;
var cp: TControlPoint; r: TBaseRenderer; a, b: TScanBuffer; i: Integer;
begin
  cp := Flame(40); r := NewRenderer(cp, 3, 1); a := Whole(cp); b := nil;
  try
    r.Render; AssertTrue(Format('%d parti', [r.NrSlices]), r.NrSlices >= 10); b := Picture(r);
    // anche l'ultima riga, che l'altezza dispari lascia fuori dalle divisioni esatte
    for i := 0 to 4 do AssertEquals(Format('zona %d', [i]), Light(a, i * 30, i * 30 + 30), Light(b, i * 30, i * 30 + 30), Light(a, i * 30, i * 30 + 30) * 0.05 + 0.1);
  finally a.Free; b.Free; r.Free; cp.Free; end;
end;

// con poca memoria e il ritocco, i contatori stanno su disco e le impostazioni si cambiano lo stesso
procedure TTestMemory.CountersOnTheDisk;
var cp: TControlPoint; r, w: TBaseRenderer; n: TNoiseSettings; a, b, c: TScanBuffer; d: Double; turn: Integer; log: TStringList;
begin
  cp := Flame(60, 'cam_pitch="0.6"'); log := TStringList.Create; r := NewRenderer(cp, 2, 4); w := NewRenderer(cp); a := nil; b := nil; c := nil;
  try
    for turn := 0 to 1 do with TArray<TBaseRenderer>.Create(r, w)[turn] do begin
      KeepBuckets := True; KeepDepths := True; KeepLayers := True; ReserveMargin := MAX_NOISE_MARGIN; Output := log; Render; AssertFalse(Failed); AssertTrue(log.Text, CanUpdate); Output := nil; end;
    AssertTrue(r.NrSlices > 1); AssertEquals(1, w.NrSlices); a := Picture(r);
    for turn := 0 to 1 do begin
      n := DefaultNoise; n.Method := nmAdaptiveNonLocal; if turn = 1 then n.Space := nsDepth;
      r.Noise := n; r.UpdateImage(cp); w.Noise := n; w.UpdateImage(cp); FreeAndNil(b); FreeAndNil(c); b := Picture(r); c := Picture(w);
      d := Diff(b, c); AssertTrue(Format('disco e memoria: %.2f', [d]), d < 2.5); AssertTrue('rumore non ridotto', Diff(a, b) > 1);
    end;
    // e indietro: i contatori non sono cambiati
    n := DefaultNoise; r.Noise := n; r.UpdateImage(cp); FreeAndNil(b); b := Picture(r); AssertEquals('di nuovo l''originale', 0, Diff(a, b), 0);
    cp.gamma := 2; r.UpdateImage(cp); FreeAndNil(b); b := Picture(r); AssertTrue('gamma', Diff(a, b) > 1);
  finally a.Free; b.Free; c.Free; r.Free; w.Free; cp.Free; log.Free; end;
end;

// parte, si ferma, riprende quante volte serve; restituisce il rendering finito
function StopAndGo(cp: TControlPoint; const n: TNoiseSettings; const stops: array of Double; threads, memory, laterMemory, slice: Integer; keep: Boolean = False): TBaseRenderer;
var i: Integer; s: TStopper; p: TPartialRender; done: Double;
begin
  s := TStopper.Create; Result := nil; done := -1;
  try
    for i := 0 to High(stops) + 1 do begin
      FreeAndNil(Result);
      Result := NewRenderer(cp, threads, IfThen(i = 0, memory, laterMemory)); Result.Noise := n; Result.Extra.Values['prova'] := 'sì';
      if keep then begin Result.KeepBuckets := True; Result.KeepDepths := True; Result.ReserveMargin := MAX_NOISE_MARGIN; end;
      if i > 0 then begin
        p := TPartialRender.Create(PartialName); TAssert.AssertEquals('<flame/>', p.Flame); TAssert.AssertEquals('sì', p['prova']);
        TAssert.AssertTrue(Format('avanza: %g dopo %g', [p.Number('done'), done]), (p.Number('done') > done) and (p.Number('done') < 1)); done := p.Number('done'); Result.ResumeFrom(p);
      end;
      s.Renderer := nil; Result.OnProgress := s.Progress;
      if i <= High(stops) then begin s.Renderer := Result; s.At := stops[i]; s.Slice := slice * (i + 1); end;
      Result.Render;
      if i <= High(stops) then begin TAssert.AssertTrue('non salvato', Result.Hibernated and Result.Failed); TAssert.AssertTrue(FileExists(PartialName)); TAssert.AssertFalse(FileExists(PartialName + '.new')); end
      else TAssert.AssertFalse('non finito', Result.Failed or Result.Hibernated);
    end;
  finally s.Free; if Result <> nil then Result.OnProgress := nil; end;
end;

procedure StopAndSaveAt(cp: TControlPoint; at: Double; memory, slice: Integer);
var r: TBaseRenderer; s: TStopper;
begin
  r := NewRenderer(cp, 1, memory); s := TStopper.Create;
  try s.Renderer := r; s.At := at; s.Slice := slice; r.OnProgress := s.Progress; r.Render; TAssert.AssertTrue('a metà', r.Hibernated); finally r.Free; s.Free; end;
end;

procedure TTestMemory.HalfDoneAndResumed;
var cp: TControlPoint; r: TBaseRenderer; t: Integer;
begin
  cp := Flame(1500);      // se finisce troppo presto non si fa in tempo a fermarlo
  try
    for t := 1 to 2 do begin r := StopAndGo(cp, DefaultNoise, [0.3, 0.6], t, 0, 0, 0); try AssertTrue(r.Batch = r.NrBatches); CheckLike('ripreso', cp, r); finally r.Free; end; end;
  finally cp.Free; end;
end;

procedure TTestMemory.HalfDoneWithEverything;
var cp: TControlPoint; r, w: TBaseRenderer; n: TNoiseSettings; a, b: TScanBuffer; k: Integer; own: Double;
begin
  // reazioni con il gradiente, distanze e densità
  cp := Flame(150, 'cam_pitch="0.6"', 'group="B"'); AssertTrue('reazioni', cp.reactions.FromText('B/A:gradient-color:speed=300:color=FF8000')); n := DefaultNoise; n.Method := nmAdaptive; n.Space := nsDepth; n.Balance := 40;
  AssertTrue('reazioni attive', cp.HasReactions); r := nil; w := NewRenderer(cp); a := nil; b := nil;
  try
    w.Noise := n; w.Render; a := Picture(w);
    r := NewRenderer(cp); r.Noise := n; r.Render; b := Picture(r); own := Diff(a, b); FreeAndNil(b); FreeAndNil(r);
    for k := 0 to 1 do begin
      r := StopAndGo(cp, n, [0.4], 1, IfThen(k = 0, 0, 5), IfThen(k = 0, 0, 5), k); b := Picture(r); AssertTrue(Format('%d: %.2f, due interi %.2f', [k, Diff(a, b), own]), Diff(a, b) < own * 1.3 + 0.3); AssertEquals(Format('%d parti', [r.NrSlices]), k = 1, r.NrSlices > 1); FreeAndNil(b); FreeAndNil(r);
    end;
  finally a.Free; b.Free; r.Free; w.Free; cp.Free; end;
end;

procedure TTestMemory.HalfDoneInSlices;
var cp: TControlPoint; r: TBaseRenderer; t: Integer;
begin
  cp := Flame(60);
  try
    // nella prima fetta, e poi nelle altre
    for t := 0 to 1 do begin r := StopAndGo(cp, DefaultNoise, [0.3, 0.5], 1, 2, 2, t); try AssertTrue(Format('%d parti', [r.NrSlices]), r.NrSlices > 2); CheckLike('a fette e ripreso', cp, r); finally r.Free; end; end;
  finally cp.Free; end;
end;

// le fette già pronte non devono andare perse se ci si ferma prima di finirne un'altra
procedure TTestMemory.StoppedTwiceInTheSameSlice;
var cp: TControlPoint; r: TBaseRenderer; k: Integer;
begin
  cp := Flame(60);
  try
    StopAndSaveAt(cp, 0.3, 2, 1);
    for k := 1 to 2 do begin r := NewRenderer(cp, k, 2); r.ResumeFrom(TPartialRender.Create(PartialName)); r.StopAndSave; r.Render; AssertTrue(r.Hibernated); r.Free; end;
    r := NewRenderer(cp, 2, 2); r.ResumeFrom(TPartialRender.Create(PartialName)); try r.Render; AssertFalse(r.Failed); CheckLike('due volte', cp, r); finally r.Free; end;
  finally cp.Free; end;
end;

procedure TTestMemory.ResumedWithLessMemory;
var cp: TControlPoint; r: TBaseRenderer;
begin
  cp := Flame(100); // intero, poi a fette, fermato di nuovo e ripreso
  try r := StopAndGo(cp, DefaultNoise, [0.5, 0.7, 0.8], 1, 0, 2, 0); try AssertTrue(Format('%d parti', [r.NrSlices]), r.NrSlices > 2); CheckLike('con meno memoria', cp, r); finally r.Free; end;
  finally cp.Free; end;
end;

procedure TTestMemory.HalfDoneOnTheDisk;
var cp: TControlPoint; r: TBaseRenderer; n: TNoiseSettings; a, b: TScanBuffer;
begin
  cp := Flame(60); n := DefaultNoise; r := StopAndGo(cp, n, [0.3, 0.3], 1, 4, 4, 1, True); a := Picture(r); b := nil;
  try AssertTrue(r.CanUpdate); AssertTrue(r.NrSlices > 1); CheckLike('su disco e ripreso', cp, r); n.Method := nmMedian; r.Noise := n; r.UpdateImage(cp); b := Picture(r); AssertTrue(Diff(a, b) > 0.5);
  finally a.Free; b.Free; r.Free; cp.Free; end;
end;

procedure TTestMemory.SavedNowAndThen;
var cp: TControlPoint; r: TBaseRenderer; p: TPartialRender; t: Integer; at: LongInt;
begin
  cp := Flame(1500);
  try
    for t := 1 to 2 do begin
      DeleteFile(PartialName); r := NewRenderer(cp, t);
      try
        r.SaveEvery := 1; r.Render; AssertFalse(r.Failed); at := FileAge(PartialName); AssertTrue('mai salvato', at > 0); if t = 2 then CheckLike('salvando ogni tanto', cp, r);
        p := TPartialRender.Create(PartialName); try AssertTrue(p.Number('done') > 0.05); AssertTrue(p.Number('done') < 1); finally p.Free; end;
      finally r.Free; end;
    end;
  finally cp.Free; end;
end;

procedure TTestMemory.StoppedAtTheLastMoment;
var cp: TControlPoint; r: TBaseRenderer; k: Integer;
begin
  cp := Flame(20);
  try
    // chiesto prima di cominciare: resta un file da cui si riparte
    for k := 0 to 1 do begin
      r := NewRenderer(cp, 1 + k); r.StopAndSave; r.Render; AssertTrue(r.Hibernated); r.Free;
      r := NewRenderer(cp, 1 + k); r.ResumeFrom(TPartialRender.Create(PartialName)); r.StopAndSave; r.Render; AssertTrue(r.Hibernated); r.Free;
      r := NewRenderer(cp, 1 + k); r.ResumeFrom(TPartialRender.Create(PartialName)); r.Render; AssertFalse(r.Failed); CheckLike('da zero', cp, r); r.Free;
    end;
  finally cp.Free; end;
end;

procedure TTestMemory.DamagedFilesAreRefused;
var cp, other: TControlPoint; r: TBaseRenderer; k: Integer; m: TMemoryStream; s: string; p: TPartialRender; b: Byte;
begin
  cp := Flame(20); r := NewRenderer(cp); r.StopAndSave; r.Render; r.Free; m := TMemoryStream.Create; other := Flame(20); other.AdjustScale(100, 80);
  try
    m.LoadFromFile(PartialName);
    for k := 0 to 4 do begin
      m.LoadFromFile(PartialName); s := '';
      case k of 0: m.SetSize(m.Size - 1000); 1: m.SetSize(7); 2: m.SetSize(18); 3: begin b := 7; m.Position := 60; m.Write(b, 1); end; 4: begin b := 65; m.Position := 0; m.Write(b, 1); m.Position := 3; m.Write(b, 1); end; end;
      m.SaveToFile(PartialName + '.new'); p := nil;
      try p := TPartialRender.Create(PartialName + '.new'); except on E: Exception do s := E.Message; end; p.Free;
      AssertTrue(Format('accettato: %d', [k]), Pos('.new', s) > 0);
    end;
    // il file di un altro flame
    r := NewRenderer(other); r.ResumeFrom(TPartialRender.Create(PartialName)); s := '';
    try try r.Render; except on E: EPartialRender do s := E.Message; end; finally r.Free; end; AssertFalse('flame diverso', s = '');
    // una cartella che non c'è: errore, e nessun file a metà
    r := NewRenderer(cp); r.PartialFile := GetTempDir + 'non-esiste/x'; r.StopAndSave; s := ''; try try r.Render; except on E: Exception do s := E.Message; end; finally r.Free; end; AssertFalse(s = '');
  finally cp.Free; other.Free; m.Free; end;
end;

procedure TTestMemory.ThreadStopsAndSaves;
var cp: TControlPoint; t: TRenderThread; k: Integer;
begin
  cp := Flame(3000);
  try
    for k := 0 to 3 do begin
      t := TRenderThread.Create;
      try
        t.NrThreads := 1 + k mod 2; t.SetCP(cp); t.PartialFile := PartialName; t.FlameText := '<flame/>'; if k > 0 then t.Partial := TPartialRender.Create(PartialName);
        t.Resume; if k > 0 then Sleep(k * 100); if k = 2 then begin t.Suspend; Sleep(100); end; t.StopAndSave; t.WaitFor;
        AssertTrue(t.Hibernated); AssertEquals('', t.Problem);
      finally t.Free; end;
    end;
  finally cp.Free; end;
end;

type
  TQueuer = class(TThread) Inside, Calls: Integer; Rendering: Boolean; procedure Arrived; procedure Execute; override; end;

procedure TQueuer.Arrived; begin Inc(Calls); if Rendering then Inc(Inside); end;
procedure TQueuer.Execute; begin while not Terminated do begin Queue(Arrived); Sleep(1); end; end;

// la finestra non deve poter ricominciare un'anteprima mentre la sta calcolando: su Windows liberava il motore in uso
procedure TTestMemory.NothingElseRunsWhileRendering;
var r: TRenderer; cp: TControlPoint; q: TQueuer; i: Integer;
begin
  cp := Flame(5); r := TRenderer.Create; q := TQueuer.Create(True);
  try
    r.NrThreads := 4; r.SetCP(cp); q.Start;
    for i := 1 to 100 do begin q.Rendering := True; r.Render; q.Rendering := False; end;
    CheckSynchronize(50); AssertTrue('arrivano', q.Calls > 0); AssertEquals('durante il calcolo', 0, q.Inside);
  finally q.Terminate; q.WaitFor; TThread.RemoveQueuedEvents(q); q.Free; r.Free; cp.Free; end;
end;

// quanto usa davvero il programma, su tutti i processori insieme, nei calcoli e nella riduzione del rumore
procedure TTestMemory.LimitOfTheCpu;
const LIMITS: array[0..2] of Integer = (100, 50, 20);
var cp: TControlPoint; r: TBaseRenderer; k, main: Integer; share: array[0..2, 0..1] of Double; t: QWord; c: Double; n: TNoiseSettings; a, b: TScanBuffer;

  procedure Start; begin t := GetTickCount64; c := CpuSeconds; end;
  function Used: Double; begin Result := 100 * (CpuSeconds - c) / (Max(1, GetTickCount64 - t) / 1000) / ProcessorCount; end;

begin
  main := MaxCpu; a := nil; b := nil;
  try
    SetMaxCpu(0); AssertEquals(1, MaxCpu); SetMaxCpu(500); AssertEquals('senza limite', 100, MaxCpu);
    for k := 0 to 2 do begin
      cp := Flame(1500); r := NewRenderer(cp, ProcessorCount);
      try
        r.KeepBuckets := True; SetMaxCpu(LIMITS[k]); Start; r.Render; share[k, 0] := Used;
        n := DefaultNoise; n.Method := nmNonLocal; n.Params[npRadius] := NoiseRanges[nmNonLocal, npRadius].High; r.Noise := n; Start; r.UpdateImage(cp); share[k, 1] := Used;
        if k = 0 then a := Picture(r) else begin FreeAndNil(b); b := Picture(r); AssertTrue('la stessa immagine: ' + FloatToStr(Diff(a, b)), Diff(a, b) < 3); end;
      finally r.Free; cp.Free; end;
      if LIMITS[k] < 100 then AssertTrue(Format('al %d%%: %.1f nel calcolo', [LIMITS[k], share[k, 0]]), (share[k, 0] < LIMITS[k] * 1.1 + 2) and (share[k, 0] > LIMITS[k] / 4));
    end;
    if GetEnvironmentVariable('APO_VERBOSE') <> '' then for k := 0 to 2 do WriteLn(Format('limite %d: calcolo %.1f, rumore %.1f', [LIMITS[k], share[k, 0], share[k, 1]]));
    AssertTrue(Format('rumore al 50%%: %.1f', [share[1, 1]]), share[1, 1] < 60);
    // cambiato mentre lavora: quello che si è usato prima non si paga
    SetMaxCpu(100); t := GetTickCount64; while GetTickCount64 - t < 300 do; SetMaxCpu(50); LimitMainThread := True; t := GetTickCount64; Breathe; AssertTrue('nessun arretrato', GetTickCount64 - t < 100);
    // la finestra non dorme mai
    LimitMainThread := False; SetMaxCpu(1); t := GetTickCount64; for k := 1 to 1000 do Breathe; AssertTrue('le finestre rispondono', GetTickCount64 - t < 100);
  finally LimitMainThread := False; SetMaxCpu(main); a.Free; b.Free; end;
end;

{$ifdef MSWINDOWS}
// quello che Windows ha davvero preso; su Linux lo guarda test-cli.sh da fuori
procedure TTestMemory.PriorityAndProcessors;
var mine, all: DWORD_PTR; was: DWORD;
begin
  was := GetPriorityClass(GetCurrentProcess); AssertTrue(GetProcessAffinityMask(GetCurrentProcess, mine, all));
  try
    SetCpuPriority(cpLow); AssertEquals('low', $4000, GetPriorityClass(GetCurrentProcess)); SetCpuPriority(cpNormal); AssertEquals('normal non cambia', $4000, GetPriorityClass(GetCurrentProcess));
    SetCpuPriority(cpIdle); AssertEquals('idle', $40, GetPriorityClass(GetCurrentProcess));
    AssertEquals(1, UseProcessors('0')); GetProcessAffinityMask(GetCurrentProcess, mine, all); AssertEquals('solo il primo', 1, Int64(mine));
    if ProcessorCount > 2 then begin AssertEquals(2, UseProcessors('0,2,2')); GetProcessAffinityMask(GetCurrentProcess, mine, all); AssertEquals('il primo e il terzo', 5, Int64(mine)); end;
  finally SetPriorityClass(GetCurrentProcess, was); SetProcessAffinityMask(GetCurrentProcess, all); end;
end;
{$endif}

procedure TTestMemory.ThreadsOfTheOptions;
var a, b: Integer; cp: TControlPoint; r: TRenderer;
begin
  a := NrTreads; b := NrPreviewThreads; cp := Flame(3);
  try
    NrTreads := 0; NrPreviewThreads := 0; AssertEquals(ProcessorCount, RenderThreads); AssertEquals(ProcessorCount, PreviewThreads);
    NrTreads := 3; NrPreviewThreads := 2; AssertEquals(3, RenderThreads); AssertEquals(2, PreviewThreads);
    r := TRenderer.Create; try r.SetCP(cp); r.Render; AssertEquals('anteprime', 2, r.NrThreads); AssertTrue(r.GetImage.Width = 200); finally r.Free; end;
  finally NrTreads := a; NrPreviewThreads := b; cp.Free; end;
end;

initialization
  RegisterTest('Memoria', TTestMemory.Suite);
end.
