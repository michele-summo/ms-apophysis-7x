{ Trame fini: le trasformazioni calcolate su molti punti insieme devono dare gli stessi punti delle formule di sempre. }
unit testfine;
{$mode delphi}{$H+}
interface
uses Classes, SysUtils, Math, fpcunit, testregistry, ControlPoint, XForm, XFormMan, FineTextures, FineWalk, FastRandom, BaseVariation, testengine;
type
  TTestFine = class(TTestCase)
  private
    function Flame(const body: string; const attributes: string = ''): TControlPoint;
    procedure CheckSamePicture(const name: string; cp: TControlPoint; batches: Integer; loss: Double = 0.02);
    procedure CheckVariation(const name: string; level: Integer);
  protected
    procedure TearDown; override;
  published
    procedure TheProcessorCan;
    procedure EveryVariationHasTheSameFormula;
    procedure EveryVariationOnTwoPoints;
    procedure ThePluginsGoOnByThemselves;
    procedure PluginAmongTheOthers;
    procedure BlursHaveTheSameShape;
    procedure SamePicture;
    procedure SamePictureInPerspective;
    procedure SamePictureOutOfFocus;
    procedure SameXaosAndFinal;
    procedure PointsWithoutValue;
    procedure NowhereToGo;
    procedure TwoSeparateParts;
    procedure OffIsAsBefore;
    procedure HowMuchFaster;
  end;
implementation

const HEAD = '<flame name="t" version="t" size="320 180" center="0 0" scale="45" angle="0" oversample="1" filter="0.4" quality="30" background="0 0 0" brightness="6" gamma="3" new_linear="1" ';

procedure TTestFine.TearDown;
begin FineTexturesOn := True; UseFineLevel(2); end;

function TTestFine.Flame(const body, attributes: string): TControlPoint;
begin Result := ParseFlame(HEAD + attributes + '>'#10 + body + #10 + Palette(200, 100, 50) + '</flame>'); end;

procedure TTestFine.TheProcessorCan;
begin
  AssertTrue('livello ' + IntToStr(FineBest), FineBest in [0..2]);
  AssertEquals('grandezza di un punto', 48, SizeOf(TCPPoint)); AssertEquals('di una operazione', 104, SizeOf(TFineOp));
  AssertEquals('di un blocco', 13 * 256 * 8 + 256, SizeOf(TFineBlock));
end;

type TPoint3 = array[0..3] of Double;
// valori sensati per i parametri, diversi a ogni giro
procedure Prepare(xf: TXForm; v, turn: Integer);
var i: Integer; w: Double;
begin
  xf.Clear; xf.SetVariation(0, 0); xf.SetVariation(v, 0.3 + 0.9 * Random); xf.density := 1; xf.color := 0.3;
  for i := 0 to 2 do begin xf.c[i, 0] := 1.6 * Random - 0.8; xf.c[i, 1] := 1.6 * Random - 0.8; end;
  if turn > 0 then xf.RandomizeVariables(v);
  if turn mod 3 = 2 then begin xf.p[0, 1] := 0.2; xf.p[2, 0] := -0.3; end;
  // una sola pre_ o post_ non fa niente: con linear
  if (Pos('pre_', Varnames(v)) = 1) or (Pos('post_', Varnames(v)) = 1) or (Varnames(v) = 'flatten') then begin w := 0.8; xf.SetVariation(0, w); end;
end;

procedure TTestFine.CheckVariation(const name: string; level: Integer);
const N = 256;
var cp: TControlPoint; xf: TXForm; v, turn, i, k, far: Integer; mem: Pointer; b: PFineBlock; start, q: array[0..N - 1] of TCPPoint; x, y: TPoint3; d, big: Double;
    good, random: Boolean; slack: Double; sx, sy, sxx, syy: TPoint3; m: Integer; chance: TRandomState;
begin
  UseFineLevel(level); v := GetVariationIndex(name); AssertTrue(name + ': manca', v >= 0);
  random := (Pos('blur', name) > 0) or (Pos('julia', name) = 1) or (name = 'noise') or (name = 'epispiral') or (Pos('crop', name) > 0);
  slack := 0.06; if Pos('blur', name) > 0 then slack := 0.15;      // le formule di sempre riusano tre numeri su quattro: per quelle c'è BlursHaveTheSameShape
  GetMem(mem, SizeOf(TFineBlock) + 64); b := Pointer((PtrUInt(mem) + 63) and not PtrUInt(63)); chance.Seed;
  cp := TControlPoint.Create;
  try
    for i := 0 to 3 do for k := 0 to 7 do b.s[i, k] := QWord(chance.Below(MaxInt)) * 4294967291 + 1;
    for turn := 0 to 7 do begin
      xf := cp.xform[0]; Prepare(xf, v, turn); xf.RandomState := @cp.Chance; cp.Chance.Seed; xf.Prepare;
      AssertTrue(name + ': non è fra quelle veloci', xf.IsFine > 0); far := 0;
      if not random then begin
        for i := 0 to N - 1 do begin start[i].x := 4 * System.Random - 2; start[i].y := 4 * System.Random - 2; start[i].z := 2 * System.Random - 1; start[i].c := System.Random;
          b.px[i] := start[i].x; b.py[i] := start[i].y; b.pz[i] := start[i].z; b.c[i] := start[i].c; end;
        good := xf.NextPoints(b, N); if not good then Inc(far, N);
        if good then for i := 0 to N - 1 do begin
          q[i] := start[i]; try xf.NextPoint(q[i]); except on EMathError do begin Inc(far); continue; end; end;
          x[0] := q[i].x; x[1] := q[i].y; x[2] := q[i].z; x[3] := q[i].c; y[0] := b.px[i]; y[1] := b.py[i]; y[2] := b.pz[i]; y[3] := b.c[i];
          for k := 0 to 3 do begin
            if IsNan(y[k]) or IsInfinite(y[k]) or IsNan(x[k]) then begin Inc(far); break; end;      // li rifanno le formule di sempre
            big := Max(1, Max(Abs(x[0]), Max(Abs(x[1]), Abs(x[2])))); d := Abs(x[k] - y[k]) / big;
            if d > 1e-9 then Fail(Format('%s, giro %d, coordinata %d da (%g, %g, %g): %g invece di %g', [name, turn, k, start[i].x, start[i].y, start[i].z, y[k], x[k]]));
          end;
        end;
        AssertTrue(Format('%s, giro %d: %d punti senza valore', [name, turn, far]), far <= N div 4);
      end
      else begin
        // a caso: dallo stesso posto, la stessa media e la stessa larghezza
        FillChar(sx, SizeOf(sx), 0); sy := sx; sxx := sx; syy := sx; start[0].x := 1.3 * System.Random + 0.1; start[0].y := 1.3 * System.Random + 0.1; start[0].z := System.Random; start[0].c := 0.5; m := 0;
        for k := 1 to 60 do begin
          for i := 0 to N - 1 do begin b.px[i] := start[0].x; b.py[i] := start[0].y; b.pz[i] := start[0].z; b.c[i] := 0.5; end;
          if not xf.NextPoints(b, N) then begin Inc(far); continue; end;
          for i := 0 to N - 1 do begin
            q[i] := start[0]; xf.NextPoint(q[i]); Inc(m); x[0] := q[i].x; x[1] := q[i].y; x[2] := q[i].z; y[0] := b.px[i]; y[1] := b.py[i]; y[2] := b.pz[i];
            for far := 0 to 2 do begin
              if name = 'epispiral' then begin x[far] := ArcTan(x[far]); y[far] := ArcTan(y[far]); end;
              sx[far] := sx[far] + x[far]; sy[far] := sy[far] + y[far]; sxx[far] := sxx[far] + Sqr(x[far]); syy[far] := syy[far] + Sqr(y[far]); end; far := 0;
          end;
        end;
        AssertTrue(name + ': sempre senza valore', m > 5000);
        for k := 0 to 2 do begin
          big := Sqrt(Max(0, sxx[k] / m - Sqr(sx[k] / m))); d := Sqrt(Max(0, syy[k] / m - Sqr(sy[k] / m)));
          AssertEquals(Format('%s, giro %d, media %d', [name, turn, k]), sx[k] / m, sy[k] / m, Slack * big + 1e-9);
          AssertEquals(Format('%s, giro %d, larghezza %d', [name, turn, k]), big, d, Slack * big + 1e-9);
        end;
      end;
    end;
  finally cp.Free; FreeMem(mem); end;
end;

function Own(v: Integer): Boolean;       // non delle plugin
var s: string;
begin s := Varnames(v); Result := (v < NRLOCVAR) or (GetRegisteredVariation(v - NRLOCVAR) is TVariationClassLoader); end;

procedure TTestFine.EveryVariationHasTheSameFormula;
var v, n: Integer; slow: string;
begin
  if FineBest < 2 then exit; RandSeed := 7; n := 0; slow := '';
  for v := 0 to NrVar - 1 do if Own(v) then
    if (Pos('falloff2', Varnames(v)) > 0) or (Varnames(v) = 'post_curl3D') then slow := slow + ' ' + Varnames(v) else begin CheckVariation(Varnames(v), 2); Inc(n); end;
  AssertTrue(Format('solo %d variazioni', [n]), n >= 85);
end;

procedure TTestFine.EveryVariationOnTwoPoints;
var v: Integer;
begin
  if FineBest < 1 then exit; RandSeed := 8;
  for v := 0 to NrVar - 1 do if Own(v) then if not ((Pos('falloff2', Varnames(v)) > 0) or (Varnames(v) = 'post_curl3D')) then CheckVariation(Varnames(v), 1);
end;

// densità in caselle, con e senza; il rumore si misura su due calcoli uguali
procedure TTestFine.CheckSamePicture(const name: string; cp: TControlPoint; batches: Integer; loss: Double = 0.02);
const W = 64; H = 36;
type TGrid = array[0..W * H - 1] of Double;
var grid: array[0..3] of TGrid; tone: array[0..3] of Double; pts: TPointsArray; turn, k, i, u, v, seen: Integer; same, other: Double; a: TControlPoint; lit: array[0..3] of Double; deep: array[0..3] of Double;
begin
  SetLength(pts, SUB_BATCH_SIZE); FillChar(grid, SizeOf(grid), 0);
  for turn := 0 to 3 do begin
    FineTexturesOn := turn >= 2; a := cp.Clone; tone[turn] := 0; lit[turn] := 0; deep[turn] := 0;
    try
      a.Prepare; AssertTrue(name + ': non usa i molti punti', TFineWalk.Useful(a) = FineTexturesOn);
      for k := 1 to batches do begin
        a.IterateXYC(SUB_BATCH_SIZE, pts);
        for i := 0 to SUB_BATCH_SIZE - 1 do with pts[i] do begin
          if not ((Abs(x) < 4) and (Abs(y) < 2)) or (o <= 0) then continue;
          u := Min(W - 1, Trunc((x + 4) * W / 8)); v := Min(H - 1, Trunc((y + 2) * H / 4)); grid[turn][v * W + u] := grid[turn][v * W + u] + o; lit[turn] := lit[turn] + 1; tone[turn] := tone[turn] + pts[i].c; deep[turn] := deep[turn] + ArcTan(pts[i].z);
        end;
      end;
    finally a.Free; end;
  end;
  same := 0; other := 0; seen := 0;
  for turn := 2 to 3 do for i := 0 to W * H - 1 do grid[turn][i] := grid[turn][i] * (lit[0] + lit[1]) / (lit[2] + lit[3]);
  for i := 0 to W * H - 1 do begin
    if grid[0][i] + grid[1][i] + grid[2][i] + grid[3][i] > 20 then Inc(seen);
    same := same + Sqr(Sqrt(grid[0][i]) - Sqrt(grid[1][i])) + Sqr(Sqrt(grid[2][i]) - Sqrt(grid[3][i]));
    other := other + Sqr(Sqrt(grid[0][i]) - Sqrt(grid[2][i])) + Sqr(Sqrt(grid[1][i]) - Sqrt(grid[3][i]));
  end;
  AssertTrue(name + ': non si vede niente', seen > 10);
  AssertEquals(name + ': punti nel quadro', 1, (lit[2] + lit[3]) / (lit[0] + lit[1]), loss);
  AssertEquals(name + ': colore medio', tone[0] / lit[0], tone[2] / lit[2], 0.01); AssertEquals(name + ': profondità media', deep[0] / lit[0], deep[2] / lit[2], 0.03);
  AssertTrue(Format('%s: diverse, %.2f volte il rumore', [name, other / same]), other < 1.35 * same);
end;

const
  FLAT = '<xform weight="2.2" color="0" linear="0.1" julian="0.85" julian_power="5" julian_dist="1" coefs="0.82114 0.43661 -0.43661 0.82114 0.25 0.1"/>'#10 +
    '<xform weight="0.8" color="0.6" linear="0.42" waves2="0.12" waves2_freqx="7" waves2_scalex="0.35" waves2_freqy="9" waves2_scaley="0.3" coefs="0.65532 -0.45886 0.45886 0.65532 0.45 -0.2"/>'#10 +
    '<xform weight="0.5" color="1" spherical="0.33" coefs="0.25652 0.70477 -0.70477 0.25652 -0.3 0.35" post="1 0.1 0 0.9 0.05 0"/>';
  DEEP = '<xform weight="2" color="0" julia3Dz="0.8" julia3Dz_power="5" ztranslate="0.1" coefs="0.8 0.4 -0.4 0.8 0.3 0.1"/>'#10 +
    '<xform weight="0.9" color="0.5" linear="0.5" waves2="0.1" waves2_freqx="6" waves2_scalex="0.3" waves2_freqz="4" waves2_scalez="0.5" ztranslate="-0.15" coefs="0.7 -0.3 0.3 0.7 0.4 -0.2"/>'#10 +
    '<xform weight="0.7" color="1" bubble="0.6" linear="0.1" coefs="0.9 0.2 -0.2 0.9 -0.3 0.3" symmetry="0.3"/>';

// molti punti: larghezza e code
procedure TTestFine.BlursHaveTheSameShape;
const N = 256; TURNS = 3000; NAMES: array[0..7] of string = ('blur', 'gaussian_blur', 'zblur', 'blur3D', 'noise', 'pre_blur', 'radial_blur', 'blur_circle');
var cp: TControlPoint; xf: TXForm; mem: Pointer; b: PFineBlock; i, k, t, j: Integer; q: TCPPoint; name: string; m: array[0..1, 0..2, 0..1] of Double; d: Double; chance: TRandomState;
  procedure Put(t, k: Integer; v: Double); begin m[t, k, 0] := m[t, k, 0] + Sqr(v); m[t, k, 1] := m[t, k, 1] + Sqr(Sqr(v)); end;
begin
  GetMem(mem, SizeOf(TFineBlock) + 64); b := Pointer((PtrUInt(mem) + 63) and not PtrUInt(63)); chance.Seed; for i := 0 to 3 do for k := 0 to 7 do b.s[i, k] := QWord(chance.Below(MaxInt)) * 4294967291 + 1;
  cp := TControlPoint.Create;
  try
    for name in NAMES do begin
      xf := cp.xform[0]; xf.Clear; xf.SetVariation(0, Ord(name = 'pre_blur')); xf.SetVariation(GetVariationIndex(name), 1); xf.density := 1; xf.RandomState := @cp.Chance; cp.Chance.Seed; xf.Prepare; FillChar(m, SizeOf(m), 0);
      for t := 1 to TURNS do begin
        for i := 0 to N - 1 do begin b.px[i] := 0.4; b.py[i] := 0.3; b.pz[i] := 0; b.c[i] := 0; end;
        AssertTrue(xf.NextPoints(b, N));
        for i := 0 to N - 1 do begin
          q.x := 0.4; q.y := 0.3; q.z := 0; q.c := 0; xf.NextPoint(q);
          Put(0, 0, q.x); Put(0, 1, q.y); Put(0, 2, q.z); Put(1, 0, b.px[i]); Put(1, 1, b.py[i]); Put(1, 2, b.pz[i]);
        end;
      end;
      for k := 0 to 2 do for j := 0 to 1 do begin d := m[0, k, j] / (N * TURNS); AssertEquals(Format('%s, %d, potenza %d', [name, k, 2 * j + 2]), d, m[1, k, j] / (N * TURNS), (0.012 + 0.02 * j) * d + 1e-12); end;
    end;
  finally cp.Free; FreeMem(mem); end;
end;

procedure TTestFine.SamePicture;
var cp: TControlPoint;
begin cp := Flame(FLAT); try CheckSamePicture('piana', cp, 150); UseFineLevel(1); CheckSamePicture('piana, due punti', cp, 100); finally cp.Free; end; end;

procedure TTestFine.SamePictureInPerspective;
var cp: TControlPoint;
begin
  cp := Flame(DEEP, 'cam_pitch="0.9" cam_yaw="0.35" cam_perspective="0.2" cam_zpos="0.1"'); try CheckSamePicture('3D', cp, 150); finally cp.Free; end;
  cp := Flame(DEEP, 'cam_pitch="0.7"'); try CheckSamePicture('3D, solo inclinata', cp, 60); finally cp.Free; end;
end;

procedure TTestFine.SamePictureOutOfFocus;
var cp: TControlPoint;
begin cp := Flame(DEEP, 'cam_pitch="0.9" cam_yaw="0.35" cam_perspective="0.2" cam_dof="0.5"'); try CheckSamePicture('sfocata', cp, 100); finally cp.Free; end; end;

procedure TTestFine.SameXaosAndFinal;
var cp: TControlPoint;
begin
  cp := Flame(StringReplace(StringReplace(FLAT, 'julian_dist="1"', 'julian_dist="1" chaos="0.2 1 2" opacity="0.5"', []), 'spherical="0.33"', 'spherical="0.33" chaos="1 0 0.5"', []) +
    #10'<finalxform enabled="1" color="0.1" symmetry="0.7" bubble="0.9" julian="0.2" julian_power="2" julian_dist="1" coefs="1 0 0 1 0.1 0"/>');
  try CheckSamePicture('xaos e finale', cp, 150); finally cp.Free; end;
end;

// punti che le formule mandano dove non hanno valore: il calcolo continua, come prima
procedure TTestFine.PointsWithoutValue;
var cp: TControlPoint;
begin
  cp := Flame('<xform weight="1" color="0" exponential="0.9" coefs="2.2 0 0 1 0.5 0"/>'#10'<xform weight="1" color="1" linear="0.5" coefs="1 0 0 1 0.3 0.2"/>'#10'<xform weight="0.2" color="1" cosine="1.4" coefs="1 0 0 2 0.3 0.2"/>');
  try
    // dopo cento ripartenze in una volta il vecchio calcolo lasciava vuoto il resto: qui se ne perdono di meno
    // su Windows il processore segnala gli errori, su Linux no: il risultato è lo stesso
    CheckSamePicture('esplode, senza segnalazioni', cp, 100, 0.3);
    SetExceptionMask([exDenormalized, exUnderflow, exPrecision]);
    try CheckSamePicture('esplode', cp, 100, 0.3); finally ClearExceptions(False); SetExceptionMask([exInvalidOp, exDenormalized, exZeroDivide, exOverflow, exUnderflow, exPrecision]); end;
  finally cp.Free; end;
end;

procedure TTestFine.NowhereToGo;
var cp: TControlPoint; pts: TPointsArray; i: Integer;
begin
  cp := Flame('<xform weight="1" linear="0.5" coefs="1 0 0 1 0.3 0" chaos="0 1"/>'#10'<xform weight="1" linear="0.5" coefs="1 0 0 1 0 0.3" chaos="0 0"/>');
  try
    cp.Prepare; SetLength(pts, SUB_BATCH_SIZE);
    for i := 1 to 3 do cp.IterateXYC(SUB_BATCH_SIZE, pts);
    for i := 0 to High(pts) do AssertTrue('un punto che non c''è', (pts[i].o = 0) or ((Abs(pts[i].x) < 10) and (pts[i].g in [0..1])));
  finally cp.Free; end;
end;

// dalle due parti non si esce: le proporzioni sono quelle di sempre
procedure TTestFine.TwoSeparateParts;
var cp: TControlPoint; pts: TPointsArray; t, i, k: Integer; n: array[0..1] of Double;
begin
  cp := Flame('<xform weight="1" linear="0.5" coefs="1 0 0 1 1 0" chaos="1 1 0"/>'#10'<xform weight="1" linear="0.5" coefs="1 0 0 1 0 1" chaos="1 1 0"/>'#10'<xform weight="5" linear="0.5" coefs="1 0 0 1 -1 -1" chaos="0 0 1"/>');
  try
    SetLength(pts, SUB_BATCH_SIZE);
    for t := 0 to 1 do begin FineTexturesOn := t = 1; cp.Prepare; n[t] := 0; for k := 1 to 20 do begin cp.IterateXYC(SUB_BATCH_SIZE, pts); for i := 0 to High(pts) do if pts[i].g = 2 then n[t] := n[t] + 1; end; end;
    AssertEquals('punti della parte irraggiungibile', n[0], n[1], 1);
  finally cp.Free; end;
end;

procedure TTestFine.OffIsAsBefore;
var cp: TControlPoint; pts: TPointsArray;
begin
  cp := Flame(FLAT);
  try
    SetLength(pts, SUB_BATCH_SIZE); FineTexturesOn := False; cp.Prepare; cp.IterateXYC(SUB_BATCH_SIZE, pts); AssertTrue('spento', cp.ManyPoints = nil);
    FineTexturesOn := True; cp.Prepare; cp.IterateXYC(SUB_BATCH_SIZE, pts); AssertTrue('acceso', cp.ManyPoints <> nil);
    FineTexturesOn := False; cp.Prepare; AssertTrue('spento di nuovo', cp.ManyPoints = nil);
  finally cp.Free; end;
end;

function PluginVariation: Integer;
var v: Integer;
begin Result := -1; for v := NRLOCVAR to NrVar - 1 do if not Own(v) then exit(v); end;

procedure TTestFine.ThePluginsGoOnByThemselves;
var cp: TControlPoint; v: Integer;
begin
  v := PluginVariation; if v < 0 then exit;
  cp := Flame(FLAT); try cp.xform[0].SetVariation(0, 0); cp.xform[0].SetVariation(GetVariationIndex('julian'), 0); cp.xform[0].SetVariation(v, 0.7); cp.Prepare; AssertEquals(Varnames(v), 0, cp.xform[0].IsFine); AssertTrue('le altre', cp.xform[1].IsFine > 0); finally cp.Free; end;
end;

procedure TTestFine.PluginAmongTheOthers;
const NAMES: array[0..3] of string = ('falloff2', 'post_curl3D', 'post_falloff2', 'pre_falloff2');
var cp: TControlPoint; n: string;
begin
  for n in NAMES do begin
    AssertTrue(n, GetVariationIndex(n) >= 0);
    cp := Flame(FLAT); try cp.xform[1].SetVariation(GetVariationIndex(n), 0.4); CheckSamePicture('con ' + n, cp, 60); finally cp.Free; end;
  end;
end;

procedure TTestFine.HowMuchFaster;
var cp: TControlPoint; pts: TPointsArray; t, k, j, r: Integer; t0: QWord; ns, best: array[0..2] of Double; bodies: array[0..1] of string;
begin
  if FineBest < 2 then exit; bodies[0] := FLAT; bodies[1] := DEEP; SetLength(pts, SUB_BATCH_SIZE);
  for j := 0 to 1 do begin
    cp := Flame(bodies[j], 'cam_pitch="0.9" cam_yaw="0.35" cam_perspective="0.2"');
    try
      for t := 0 to 2 do begin
        FineTexturesOn := t > 0; UseFineLevel(t); cp.Prepare; best[t] := 1e9; for k := 1 to 40 do cp.IterateXYC(SUB_BATCH_SIZE, pts);
        for r := 1 to 4 do begin t0 := GetTickCount64; for k := 1 to 100 do cp.IterateXYC(SUB_BATCH_SIZE, pts); ns[t] := (GetTickCount64 - t0); best[t] := Min(best[t], ns[t]); end;
      end;
      if GetEnvironmentVariable('APO_VERBOSE') <> '' then WriteLn(Format('  ns a punto: %.0f; a due %.0f; a quattro %.0f; da soli %d', [best[0], best[1], best[2], TFineWalk(cp.ManyPoints).Alone]));
      AssertTrue(Format('non è più veloce: %.0f e %.0f ns', [best[0], best[2]]), best[2] < 0.6 * best[0]);
    finally cp.Free; end;
  end;
end;

initialization
  RegisterTest('TrameFini', TTestFine.Suite);
end.
