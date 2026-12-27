{ Test della riduzione del rumore: filtri da soli, poi dentro il calcolo dell'immagine. }
unit testnoise;
{$mode delphi}{$H+}
interface
uses Classes, SysUtils, Math, Graphics, fpcunit, testregistry, ScanBuf, ControlPoint, RenderingCommon, RenderingInterface,
  RenderingImplementation, NoiseReduction, testengine;
type
  TTestNoise = class(TTestCase)
  private
    function Settings(m: TNoiseMethod; strength: Integer): TNoiseSettings;
    function Picture(w, h, border: Integer; noise: Single): TNoisePixels;
    function Filter(m: TNoiseMethod; strength, speckles, detail, threads: Integer): TNoisePixels;
  published
    procedure MarginsFollowTheSettings;
    procedure NamesAreRecognized;
    procedure FiltersReduceNoiseAndKeepEdges;
    procedure ResultDoesNotDependOnThreads;
    procedure DetailBringsTheOriginalBack;
    procedure SpecklesRemoveOnlyIsolatedPoints;
    procedure AdaptiveKeepsPointsAndDenseParts;
    procedure SettingsCanChangeAfterTheRender;
    procedure RenderIsCloserToTheReference;
    procedure SlicesHaveNoSeams;
    procedure TransparentRender;
  end;
implementation

const W = 96; H = 64;

function TTestNoise.Settings(m: TNoiseMethod; strength: Integer): TNoiseSettings;
begin Result := DefaultNoise; Result.Method := m; Result.Strength := strength; end;

// meta' sinistra scura, meta' destra chiara, con una grana uniforme
function TTestNoise.Picture(w, h, border: Integer; noise: Single): TNoisePixels;
var x, y, c: Integer; v: Single;
begin
  RandSeed := 7; SetLength(Result, h + 2 * border, w + 2 * border);
  for y := 0 to High(Result) do for x := 0 to High(Result[0]) do begin
    v := IfThen(x - border < w div 2, 0.2, 0.7) + noise * (Random - 0.5);
    for c := 0 to 3 do Result[y][x][c] := v;
  end;
end;

const Black: TNoiseColor = (0, 0, 0);

function TTestNoise.Filter(m: TNoiseMethod; strength, speckles, detail, threads: Integer): TNoisePixels;
var n: TNoiseSettings;
begin
  n := Settings(m, strength); n.Speckles := speckles; n.Detail := detail;
  Result := Picture(W, H, n.PixelBorder, 0.12);
  ReducePixels(Result, W, H, n.PixelBorder, n, 1, 1, Black, threads);
end;

procedure Stats(const a: TNoisePixels; border, x0, x1: Integer; out mean, dev: Double);
var x, y, k: Integer; s, q: Double;
begin
  s := 0; q := 0; k := 0;
  for y := border to High(a) - border do for x := border + x0 to border + x1 do begin
    s := s + a[y][x][0]; q := q + Sqr(a[y][x][0]); Inc(k);
  end;
  mean := s / k; dev := Sqrt(Max(0, q / k - Sqr(mean)));
end;

procedure TTestNoise.MarginsFollowTheSettings;
var n: TNoiseSettings;
begin
  AssertFalse(DefaultNoise.Active); AssertEquals(0, DefaultNoise.Margin(4));
  AssertFalse(Settings(nmNonLocal, 0).Active);
  n := Settings(nmAdaptive, 50); AssertEquals(16 * 3, n.Margin(3)); AssertFalse(n.OnPixels);
  n.Speckles := 10; AssertEquals(18 * 3, n.Margin(3)); AssertTrue(n.OnPixels);
  n.Radius := 99; n.Strength := -4; n.Limit; AssertEquals(MAX_NOISE_RADIUS, n.Radius); AssertEquals(0, n.Strength);
end;

procedure TTestNoise.NamesAreRecognized;
var m, r: TNoiseMethod;
begin
  for m := Low(m) to High(m) do begin AssertTrue(NoiseMethodFromName(UpperCase(NoiseMethodNames[m]), r)); AssertTrue(m = r); end;
  AssertFalse(NoiseMethodFromName('boh', r)); AssertTrue(r = nmNone);
end;

procedure TTestNoise.FiltersReduceNoiseAndKeepEdges;
var m: TNoiseMethod; a: TNoisePixels; n: TNoiseSettings; before, dev, dark, light, d: Double; b: Integer;
begin
  Stats(Picture(W, H, 0, 0.12), 0, 0, W div 2 - 1, dark, before);
  for m := nmNonLocal to nmMedian do begin
    a := Filter(m, 60, 0, 0, 2); n := Settings(m, 60); b := n.PixelBorder;
    Stats(a, b, 0, W div 2 - 1, dark, dev);
    AssertTrue(Format('%s: grana da %.4f a %.4f', [NoiseMethodNames[m], before, dev]), dev < before / 2);
    AssertEquals(NoiseMethodNames[m] + ': luminosita', 0.2, dark, 0.01);
    // i due pixel ai lati del bordo restano di qua e di la'
    Stats(a, b, W div 2 - 1, W div 2 - 1, dark, d); Stats(a, b, W div 2, W div 2, light, d);
    AssertTrue(Format('%s: bordo %.3f %.3f', [NoiseMethodNames[m], dark, light]), light - dark > 0.4);
  end;
end;

procedure TTestNoise.ResultDoesNotDependOnThreads;
var m: TNoiseMethod; a, b: TNoisePixels; x, y, t: Integer; p, q: TBucketArray; n: TNoiseSettings;
begin
  for m := nmNonLocal to nmMedian do begin
    a := Filter(m, 50, 40, 0, 1);
    for t := 2 to 5 do begin
      b := Filter(m, 50, 40, 0, t);
      for y := 0 to High(a) do for x := 0 to High(a[0]) do if a[y][x][0] <> b[y][x][0] then Fail(NoiseMethodNames[m] + ' con ' + IntToStr(t));
    end;
  end;
  n := Settings(nmAdaptive, 50);
  for t := 1 to 4 do begin
    RandSeed := 3; SetLength(q, 0); SetLength(q, 90, 70);
    for y := 0 to 89 do for x := 0 to 69 do begin q[y][x].Count := Random(4); q[y][x].Red := q[y][x].Count * 100; end;
    ReduceBuckets(q, 70, 90, n, 1, t);
    if t = 1 then begin p := q; q := nil; end
    else for y := 0 to 89 do for x := 0 to 69 do AssertEquals(p[y][x].Count, q[y][x].Count, 1e-9);
  end;
end;

procedure TTestNoise.DetailBringsTheOriginalBack;
var a, o: TNoisePixels; n: TNoiseSettings; x, y, b: Integer;
begin
  n := Settings(nmNonLocal, 50); b := n.PixelBorder; o := Picture(W, H, b, 0.12); a := Filter(nmNonLocal, 50, 0, 100, 2);
  for y := b to b + H - 1 do for x := b to b + W - 1 do AssertEquals(o[y][x][1], a[y][x][1], 1e-6);
end;

procedure TTestNoise.SpecklesRemoveOnlyIsolatedPoints;
var a: TNoisePixels; n: TNoiseSettings; x, c, b: Integer;
begin
  n := DefaultNoise; n.Speckles := 60; b := n.PixelBorder; AssertEquals(2, b); AssertTrue(n.Active);
  SetLength(a, 40 + 2 * b, 40 + 2 * b);
  for c := 0 to 3 do begin a[10][10][c] := 1; for x := 0 to High(a) do a[25][x][c] := 1; end;
  ReducePixels(a, 40, 40, b, n, 1, 1, Black, 2);
  AssertEquals('punto isolato', 0, a[10][10][0], 1e-6);
  for x := b to b + 39 do AssertEquals('linea', 1, a[25][x][0], 1e-6);
end;

procedure TTestNoise.AdaptiveKeepsPointsAndDenseParts;
var q, o: TBucketArray; n: TNoiseSettings; x, y: Integer; before, after: Double;
begin
  RandSeed := 5; SetLength(q, 80, 80); SetLength(o, 80, 80); before := 0; after := 0;
  for y := 0 to 79 do for x := 0 to 79 do begin
    if x >= 50 then q[y][x].Count := 5000 + Random(9) else if (x > 25) and (x < 40) and (y > 25) and (y < 55) and (Random < 0.1) then q[y][x].Count := 1;
    q[y][x].Green := 3 * q[y][x].Count; o[y][x] := q[y][x];
    if x < 50 then before := before + q[y][x].Count;
  end;
  n := Settings(nmAdaptive, 50); ReduceBuckets(q, 80, 80, n, 1, 3);
  for y := 0 to 79 do for x := 0 to 79 do begin
    if x < 50 then after := after + q[y][x].Count;
    if x >= 60 then AssertEquals('dove i punti sono molti non cambia nulla', o[y][x].Count, q[y][x].Count, 1e-9);
    AssertEquals('il colore segue i punti', 3 * q[y][x].Count, q[y][x].Green, 1e-6);
  end;
  AssertEquals('i punti sono solo spostati', before, after, before * 1e-6);
end;

function Flame: TControlPoint;
begin Result := ParseFlame(Format(FLAME_TEXT, [Palette(220, 160, 90)])); end;

function Difference(a, b: TScanBuffer): Double;
var x, y: Integer; s: Int64;
begin
  s := 0;
  for y := 0 to a.Height - 1 do for x := 0 to a.Width * 3 - 1 do s := s + Sqr(PByte(a[y])[x] - PByte(b[y])[x]);
  Result := Sqrt(s / (a.Height * a.Width * 3));
end;

function Mean(a: TScanBuffer): Double;
var x, y: Integer; s: Int64;
begin
  s := 0; for y := 0 to a.Height - 1 do for x := 0 to a.Width * 3 - 1 do s := s + PByte(a[y])[x];
  Result := s / (a.Height * a.Width * 3);
end;

function Render(cp: TControlPoint; const n: TNoiseSettings; memory: Integer = 0): TScanBuffer;
var r: TBaseRenderer;
begin
  if memory > 0 then begin r := TRenderWorkerMT_MM.Create; r.MaxMem := memory; end else r := TRenderWorkerMT.Create;
  try
    r.NumThreads := 2; r.Noise := n; r.SetCP(cp); r.Render; Result := TScanBuffer.CreateFrom(r.GetImage);
  finally r.Free; end;
end;

procedure TTestNoise.SettingsCanChangeAfterTheRender;
var r: TBaseRenderer; cp: TControlPoint; o, a: TScanBuffer; m: TNoiseMethod; n: TNoiseSettings;
begin
  cp := Flame; r := TRenderWorkerMT.Create; o := nil;
  try
    cp.sample_density := 5;
    r.NumThreads := 2; r.KeepBuckets := True; r.ReserveMargin := 2 * MAX_NOISE_RADIUS; r.SetCP(cp); r.Render;
    o := TScanBuffer.CreateFrom(r.GetImage);
    for m := nmAdaptive to nmMedian do begin
      n := Settings(m, 60); r.Noise := n; r.UpdateImage(cp); a := TScanBuffer.CreateFrom(r.GetImage);
      try AssertTrue(NoiseMethodNames[m] + ' non cambia l''immagine', Difference(o, a) > 1); finally a.Free; end;
      r.Noise := DefaultNoise; r.UpdateImage(cp); a := TScanBuffer.CreateFrom(r.GetImage);
      try AssertEquals(NoiseMethodNames[m] + ': togliendola torna l''originale', 0, Difference(o, a), 0); finally a.Free; end;
    end;
  finally o.Free; r.Free; cp.Free; end;
end;

procedure TTestNoise.RenderIsCloserToTheReference;
var cp: TControlPoint; best, plain, a: TScanBuffer; m: TNoiseMethod; d, e: Double;
begin
  cp := Flame; best := nil; plain := nil;
  try
    cp.sample_density := 1000; best := Render(cp, DefaultNoise);
    cp.sample_density := 4; plain := Render(cp, DefaultNoise); d := Difference(best, plain);
    for m := nmAdaptive to nmAdaptiveNonLocal do begin
      a := Render(cp, Settings(m, 50));
      try
        e := Difference(best, a);
        AssertTrue(Format('%s: errore %.2f, senza riduzione %.2f', [NoiseMethodNames[m], e, d]), e < d * 0.97);
        AssertEquals(NoiseMethodNames[m] + ': luminosita', Mean(best), Mean(a), Mean(best) * 0.15);
      finally a.Free; end;
    end;
  finally best.Free; plain.Free; cp.Free; end;
end;

procedure TTestNoise.SlicesHaveNoSeams;
var cp: TControlPoint; whole, again, sliced: TScanBuffer; m: TNoiseMethod; d, e: Double;
begin
  // l'immagine divisa in fasce per risparmiare memoria deve essere uguale, giunzioni comprese
  cp := Flame;
  try
    cp.AdjustScale(240, 180); cp.spatial_oversample := 3; cp.sample_density := 40;
    for m := nmNone to nmNonLocal do begin
      whole := Render(cp, Settings(m, 50)); sliced := Render(cp, Settings(m, 50), 3);
      again := Render(cp, Settings(m, 50));     // due calcoli non sono mai uguali: la differenza normale e' questa
      try
        d := Difference(whole, sliced); e := Difference(whole, again); if GetEnvironmentVariable('APO_VERBOSE') <> '' then WriteLn(NoiseMethodNames[m], ' ', d:0:3, ' ', e:0:3, ' ', Mean(whole):0:3, ' ', Mean(sliced):0:3);
        AssertTrue(Format('%s: differenza %.2f, fra due calcoli interi %.2f', [NoiseMethodNames[m], d, e]), d < e * 1.35);
      finally whole.Free; again.Free; sliced.Free; end;
    end;
  finally cp.Free; end;
end;

procedure TTestNoise.TransparentRender;
var cp: TControlPoint; r: TBaseRenderer; f: string; n: TNoiseSettings;
begin
  cp := Flame; r := TRenderWorkerMT.Create; f := GetTempFileName + '.png';
  try
    cp.Transparency := True; n := Settings(nmAdaptiveNonLocal, 50); n.Speckles := 30;
    r.NumThreads := 2; r.Noise := n; r.SetCP(cp); r.Render; r.SaveImage(f);
    AssertTrue(FileExists(f));
  finally r.Free; cp.Free; SysUtils.DeleteFile(f); end;
end;

initialization
  RegisterTest('Rumore', TTestNoise.Suite);
end.
