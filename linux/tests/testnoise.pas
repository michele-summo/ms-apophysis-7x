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
    procedure UniformWhereThePointsAreFew;
    procedure SettingsCanChangeAfterTheRender;
    procedure RenderIsCloserToTheReference;
    procedure SlicesHaveNoSeams;
    procedure TransparentRender;
    procedure EachMethodHasItsOwnValues;
    procedure EveryParameterChangesTheResult;
    procedure EmptyBucketsTakeTheNearestDepth;
    procedure FlatDepthGivesTheSameAs2D;
    procedure DepthKeepsSurfacesApart;
    procedure DepthOfTheRender;
    procedure DepthDoesNotDependOnThreads;
    procedure BalanceFollowsTheDensity;
    procedure BalanceInTheRender;
    procedure SpotsOfAnotherColour;
    procedure StatisticalOnKnownPoints;
    procedure StatisticalKeepsThinThings;
    procedure StatisticalColoursArePossible;
  end;
implementation

const W = 96; H = 64;

function TTestNoise.Settings(m: TNoiseMethod; strength: Integer): TNoiseSettings;
begin Result := DefaultNoise; Result.Method := m; if Result.Has(npStrength) then Result.Params[npStrength] := strength; end;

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
  ReducePixels(Result, NoDepths, W, H, n.PixelBorder, n, 1, 1, Black, threads);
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
var n: TNoiseSettings; m: TNoiseMethod; p: TNoiseParam;
begin
  AssertFalse(DefaultNoise.Active); AssertEquals(0, DefaultNoise.Margin(4));
  for m := nmStatistical to nmMedian do for p := Low(p) to High(p) do begin
    n := Settings(m, 100); if not n.Has(p) then Continue; n.Params[p] := 999999; n.Speckles := 9; n.Limit;
    AssertEquals(NoiseMethodNames[m], NoiseMost[p], n.Params[p]); n.Fit(MAX_NOISE_MARGIN); AssertTrue(n.Margin(1) <= MAX_NOISE_MARGIN); n.Params[p] := NoiseRanges[m, p].High; n.Spots := 9; AssertTrue('valori dei cursori', n.Margin(1) <= MAX_NOISE_MARGIN);
  end;
  n := Settings(nmAdaptive, 50); AssertTrue(n.Params[npUniform] > 0); AssertTrue('dischi piu'' larghi', n.Margin(3) > 16 * 3); n.Params[npUniform] := 0; AssertEquals(16 * 3, n.Margin(3)); AssertFalse(n.OnPixels);
  n.Speckles := 10; AssertEquals(18 * 3, n.Margin(3)); AssertTrue(n.OnPixels);
  n.Values[nmAdaptive, npSpread] := 99; n.Tolerance := -4; n.Limit; AssertEquals(50, n.Params[npSpread]); AssertEquals(1, n.Tolerance);
end;

procedure TTestNoise.NamesAreRecognized;
var m, r: TNoiseMethod; z, t: TNoiseSpace;
begin
  for z := Low(z) to High(z) do begin AssertTrue(NoiseSpaceFromName(UpperCase(NoiseSpaceNames[z]), t)); AssertTrue(z = t); end;
  AssertFalse(NoiseSpaceFromName('4d', t));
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
  for m := nmStatistical to nmAdaptive do for t := 1 to 4 do begin
    n := Settings(m, 50); RandSeed := 3; SetLength(q, 0); SetLength(q, 90, 70);
    for y := 0 to 89 do for x := 0 to 69 do begin q[y][x].Count := Random(4); q[y][x].Red := q[y][x].Count * 100; end;
    ReduceBuckets(q, NoDepths, 70, 90, n, 1, t);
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
  ReducePixels(a, NoDepths, 40, 40, b, n, 1, 1, Black, 2);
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
  n := Settings(nmAdaptive, 50); n.Params[npUniform] := 0; ReduceBuckets(q, NoDepths, 80, 80, n, 1, 3);
  for y := 0 to 79 do for x := 0 to 79 do begin
    if x < 50 then after := after + q[y][x].Count;
    if x >= 60 then AssertEquals('dove i punti sono molti non cambia nulla', o[y][x].Count, q[y][x].Count, 1e-9);
    AssertEquals('il colore segue i punti', 3 * q[y][x].Count, q[y][x].Green, 1e-6);
  end;
  AssertEquals('i punti sono solo spostati', before, after, before * 1e-6);
end;

// sfondo con pochi punti sparsi: con l'uniformita' le macchie spariscono, i punti restano gli stessi e la parte densa non cambia
procedure TTestNoise.UniformWhereThePointsAreFew;
var o, q: TBucketArray; n: TNoiseSettings; x, y, u, os: Integer; s, k, points, before: Double; dev: array[0..2] of Double;
begin
  for os := 1 to 2 do begin
    RandSeed := 5; o := nil; SetLength(o, 260, 260);
    for y := 0 to 259 do for x := 0 to 259 do if x >= 200 then o[y][x].Count := 400 + Random(40) else if Random < 0.04 then o[y][x].Count := 1;
    before := 0; for y := 0 to 259 do for x := 0 to 259 do before := before + o[y][x].Count;
    for u := 0 to 2 do begin
      n := Settings(nmAdaptive, 0); n.Params[npUniform] := 50 * u; SetLength(q, 0); SetLength(q, 260); for y := 0 to 259 do q[y] := Copy(o[y]); ReduceBuckets(q, NoDepths, 260, 260, n, os, 2);
      s := 0; k := 0; for y := 100 to 159 do for x := 60 to 139 do begin s := s + q[y][x].Count; k := k + Sqr(q[y][x].Count); end; s := s / 4800; dev[u] := Sqrt(Max(0, k / 4800 - s * s)) / s;
      AssertEquals('i punti medi', 0.04, s, 0.008); points := 0; for y := 0 to 259 do for x := 0 to 259 do points := points + q[y][x].Count; AssertTrue('nessun punto nuovo', points <= before * 1.000001);
      for y := 80 to 180 do for x := 245 to 259 do AssertEquals('parte densa', o[y][x].Count, q[y][x].Count, 1.5);
    end;
    AssertTrue(Format('%d: %.3f %.3f %.3f', [os, dev[0], dev[1], dev[2]]), (dev[1] < dev[0] * 0.8) and (dev[2] < dev[1]) and (dev[2] < dev[0] * 0.5));
  end;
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
  if memory > 0 then begin r := TRenderWorkerMT.Create; r.MaxMem := memory; end else r := TRenderWorkerMT.Create;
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
    r.NumThreads := 2; r.KeepBuckets := True; r.ReserveMargin := MAX_NOISE_MARGIN; r.KeepDepths := True; r.SetCP(cp); r.Render;
    o := TScanBuffer.CreateFrom(r.GetImage);
    for m := nmStatistical to nmMedian do begin
      n := Settings(m, 60); r.Noise := n; r.UpdateImage(cp); a := TScanBuffer.CreateFrom(r.GetImage);
      try AssertTrue(NoiseMethodNames[m] + ' non cambia l''immagine', Difference(o, a) > 1); finally a.Free; end;
      r.Noise := DefaultNoise; r.UpdateImage(cp); a := TScanBuffer.CreateFrom(r.GetImage);
      try AssertEquals(NoiseMethodNames[m] + ': togliendola torna l''originale', 0, Difference(o, a), 0); finally a.Free; end;
    end;
  finally o.Free; r.Free; cp.Free; end;
end;

procedure TTestNoise.RenderIsCloserToTheReference;
var cp: TControlPoint; best, plain, a: TScanBuffer; m: TNoiseMethod; n: TNoiseSettings; d, e: Double;
begin
  cp := Flame; best := nil; plain := nil;
  try
    cp.sample_density := 1000; best := Render(cp, DefaultNoise);
    cp.sample_density := 4; plain := Render(cp, DefaultNoise); d := Difference(best, plain);
    for m := nmStatistical to nmAdaptiveNonLocal do begin
      n := DefaultNoise; n.Method := m; a := Render(cp, n);
      try
        e := Difference(best, a);
        AssertTrue(Format('%s: errore %.2f, senza riduzione %.2f', [NoiseMethodNames[m], e, d]), e < d * 0.97);
        AssertEquals(NoiseMethodNames[m] + ': luminosita', Mean(best), Mean(a), Mean(best) * 0.15);
      finally a.Free; end;
    end;
  finally best.Free; plain.Free; cp.Free; end;
end;

procedure TTestNoise.SlicesHaveNoSeams;
var cp: TControlPoint; whole, again, sliced: TScanBuffer; m: TNoiseMethod; d, e: Double; n: TNoiseSettings; l: TNoiseLayer; wrong: string;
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
    // anche con gli strati, che guardano quanti punti ci sono intorno
    n := Settings(nmStatistical, 50); AssertTrue(l.FromText('density=0-50/method=adaptive', wrong)); n.AddLayer(l); AssertTrue(l.FromText('density=50-100/shapes=30-100/method=none', wrong)); n.AddLayer(l);
    whole := Render(cp, n); sliced := Render(cp, n, 3); again := Render(cp, n);
    try d := Difference(whole, sliced); e := Difference(whole, again); AssertTrue(Format('strati: differenza %.2f, fra due calcoli interi %.2f', [d, e]), d < e * 1.35); finally whole.Free; again.Free; sliced.Free; end;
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

procedure TTestNoise.EachMethodHasItsOwnValues;
var n: TNoiseSettings;
begin
  n := DefaultNoise; AssertFalse(n.Changed);
  n.Method := nmNonLocal; n.Params[npStrength] := 80; AssertTrue(n.Changed);
  n.Method := nmBilateral; AssertEquals(50, n.Params[npStrength]); AssertFalse(n.Changed); n.Params[npFalloff] := 90; n.Tolerance := 33; n.Space := nsDepth;
  n.Reset; AssertFalse(n.Changed); AssertTrue(n.Method = nmBilateral); AssertEquals(50, n.Params[npFalloff]); AssertTrue(n.Space = nsFlat);
  n.Method := nmNonLocal; AssertEquals('gli altri metodi non cambiano', 80, n.Params[npStrength]);
end;

// punti sparsi: "depth" da' la distanza di ogni colonna
procedure Scatter(out b: TBucketArray; out z: TDepthArray; near, far: Single);
var x, y: Integer;
begin
  RandSeed := 11; SetLength(b, 0); SetLength(z, 0); SetLength(b, 60, 80); SetLength(z, 60, 80);
  for y := 0 to 59 do for x := 0 to 79 do begin
    z[y][x] := NO_DEPTH;
    if x < 40 then b[y][x].Count := Ord(Random < 0.9) * 3 else b[y][x].Count := Ord(Random < 0.2);
    b[y][x].Red := b[y][x].Count * 100;
    if b[y][x].Count > 0 then if x < 40 then z[y][x] := near else z[y][x] := far;
  end;
end;

procedure TTestNoise.EveryParameterChangesTheResult;
var m: TNoiseMethod; p: TNoiseParam; n: TNoiseSettings; a, c: TNoisePixels; q, o: TBucketArray; z: TDepthArray; x, y, v, b: Integer; d: Double; changed: Boolean;
begin
  for m := nmStatistical to nmMedian do for p := Low(p) to High(p) do begin
    n := Settings(m, 30); if not n.Has(p) then Continue;
    changed := False;
    if (m = nmStatistical) or (p in [npPoints, npSpread, npMinimum, npUniform]) then begin
      if (m = nmStatistical) and (p = npPoints) then n.Params[npStrength] := 1;     // serve solo dove niente si somiglia
      Scatter(o, z, 0, 0); ReduceBuckets(o, NoDepths, 80, 60, n, 1, 2); v := NoiseRanges[m, p].High; if (p = npSpread) or (v = n.Params[p]) then v := NoiseRanges[m, p].Low; n.Params[p] := v;
      Scatter(q, z, 0, 0); ReduceBuckets(q, NoDepths, 80, 60, n, 1, 2);
      for y := 0 to 59 do for x := 0 to 79 do changed := changed or (Abs(q[y][x].Count - o[y][x].Count) > 0.01);
    end else begin
      b := 24; a := Picture(W, H, b, 0.12); ReducePixels(a, NoDepths, W, H, b, n, 1, 1, Black, 2);
      v := NoiseRanges[m, p].High; if v = n.Params[p] then v := NoiseRanges[m, p].Low; n.Params[p] := v;
      c := Picture(W, H, b, 0.12); ReducePixels(c, NoDepths, W, H, b, n, 1, 1, Black, 2);
      for y := 0 to High(a) do for x := 0 to High(a[0]) do begin d := Abs(a[y][x][0] - c[y][x][0]); changed := changed or (d > 0.001); end;
    end;
    AssertTrue(NoiseMethodNames[m] + ' ' + NoiseParamNames[p] + ' non ha effetto', changed);
  end;
end;

procedure TTestNoise.EmptyBucketsTakeTheNearestDepth;
var q: TBucketArray; z: TDepthArray; g: TDepthGuide; x, y: Integer; v: Double;
begin
  AssertTrue(BuildDepths(nil, nil, 2).Mean = nil);
  SetLength(q, 60, 90); SetLength(z, 60, 90); for y := 0 to 59 do for x := 0 to 89 do z[y][x] := NO_DEPTH;
  AssertEquals('nessun punto', NO_DEPTH, BuildDepths(q, z, 2).Mean[3][3], 0);
  z[30][10] := -1; q[30][10].Count := 1; z[30][79] := 2; q[30][79].Count := 1; g := BuildDepths(q, z, 2);
  AssertEquals(30, Length(g.Mean)); AssertEquals(45, Length(g.Mean[0]));
  for y := 0 to 29 do begin AssertEquals(-1, g.Mean[y][3], 0); AssertEquals(-1, g.Mean[y][18], 0); AssertEquals(2, g.Mean[y][26], 0); AssertEquals(2, g.Mean[y][44], 0); end;
  // sul confine ciascuno ha la distanza della sua superficie; dove si confondono, la dispersione lo dice
  Scatter(q, z, 0.5, -0.5); g := BuildDepths(q, z, 1);
  for y := 3 to 56 do begin AssertEquals(0.5, g.Mean[y][39], 0.01); AssertEquals(-0.5, g.Mean[y][43], 0.01);
    for x := 40 to 42 do if q[y][x].Count > 0 then AssertEquals(-0.5, g.Mean[y][x], 0.15); end;
  for y := 0 to 59 do for x := 0 to 79 do z[y][x] := IfThen(Random(2) = 0, 0.5, -0.5);
  g := BuildDepths(q, z, 1); v := 0; for y := 0 to 59 do for x := 0 to 39 do v := v + g.Spread[y][x] / 2400; AssertTrue(Format('dispersione %.3f', [v]), (v > 0.1) and (v < 0.3));
end;

procedure TTestNoise.FlatDepthGivesTheSameAs2D;
var m: TNoiseMethod; n: TNoiseSettings; a, c: TNoisePixels; q, o: TBucketArray; z: TDepthArray; g: TDepthGuide; x, y, b: Integer;
begin
  for m := nmStatistical to nmMedian do begin
    n := Settings(m, 50); b := n.PixelBorder;
    if n.OnBuckets then begin
      Scatter(o, z, 0.3, 0.3); ReduceBuckets(o, NoDepths, 80, 60, n, 1, 2);
      n.Space := nsDepth; Scatter(q, z, 0.3, 0.3); ReduceBuckets(q, BuildDepths(q, z, 1), 80, 60, n, 1, 2);
      for y := 0 to 59 do for x := 0 to 79 do AssertEquals(NoiseMethodNames[m], o[y][x].Red, q[y][x].Red, 1e-3);
    end;
    if not n.Filters then Continue;
    g := NoDepths; SetLength(g.Mean, H + 2 * b, W + 2 * b); SetLength(g.Spread, H + 2 * b, W + 2 * b);
    n.Space := nsFlat; a := Picture(W, H, b, 0.12); ReducePixels(a, g, W, H, b, n, 1, 1, Black, 2);
    n.Space := nsDepth; c := Picture(W, H, b, 0.12); ReducePixels(c, g, W, H, b, n, 1, 1, Black, 2);
    for y := b to b + H - 1 do for x := b to b + W - 1 do AssertEquals(NoiseMethodNames[m], a[y][x][0], c[y][x][0], 1e-6);
  end;
end;

procedure TTestNoise.DepthKeepsSurfacesApart;
var m: TNoiseMethod; n: TNoiseSettings; a: array[TNoiseSpace] of Double; p: TNoisePixels; q: TBucketArray; z: TDepthArray; g: TDepthGuide; k: TNoiseSpace; x, y, b: Integer; v, before: Double;
begin
  // a sinistra una superficie vicina, a destra una lontana, con meno punti: in 3D non devono passare dall'una all'altra
  Scatter(q, z, 0.5, -0.5); before := 0; for y := 0 to 59 do for x := 40 to 79 do before := before + q[y][x].Count;
  for k := nsFlat to nsDepth do begin
    n := Settings(nmAdaptive, 50); n.Space := k; Scatter(q, z, 0.5, -0.5);
    for y := 0 to 59 do for x := 0 to 79 do if x >= 40 then q[y][x].Red := 0 else begin q[y][x].Count := Ord(Random < 0.4); q[y][x].Red := 100 * q[y][x].Count; end;
    ReduceBuckets(q, BuildDepths(q, z, 1), 80, 60, n, 1, 3);
    v := 0; for y := 10 to 49 do for x := 40 to 79 do v := v + q[y][x].Red; a[k] := v;
    if k = nsDepth then begin
      v := 0; for y := 0 to 59 do for x := 40 to 79 do v := v + q[y][x].Count;
      AssertTrue(Format('punti della superficie lontana: %.1f, prima %.1f', [v, before]), v <= before * 1.05);
    end;
  end;
  AssertTrue(Format('rosso passato a destra: 2D %.1f, 3D %.1f', [a[nsFlat], a[nsDepth]]), (a[nsFlat] > 500) and (a[nsDepth] < a[nsFlat] / 2));
  // stessi colori quasi uguali, distanze diverse
  for m := nmNonLocal to nmMedian do begin
    for k := nsFlat to nsDepth do begin
      n := Settings(m, 100); n.Space := k; b := n.PixelBorder; RandSeed := 5; SetLength(p, 0); SetLength(p, H + 2 * b, W + 2 * b); g := NoDepths; SetLength(g.Mean, H + 2 * b, W + 2 * b); SetLength(g.Spread, H + 2 * b, W + 2 * b);
      for y := 0 to High(p) do for x := 0 to High(p[0]) do begin
        g.Mean[y][x] := IfThen(x - b < W div 2, 0.5, -0.5); v := IfThen(x - b < W div 2, 0.40, 0.46) + 0.05 * (Random - 0.5);
        p[y][x][0] := v; p[y][x][1] := v; p[y][x][2] := v; p[y][x][3] := v;
      end;
      ReducePixels(p, g, W, H, b, n, 1, 1, Black, 2);
      v := 0; for y := b to b + H - 1 do v := v + (p[y][b + W div 2][0] - p[y][b + W div 2 - 1][0]) / H; a[k] := v;
    end;
    AssertTrue(Format('%s: gradino 2D %.4f, 3D %.4f (vero 0.06)', [NoiseMethodNames[m], a[nsFlat], a[nsDepth]]), (a[nsDepth] > 0.05) and (a[nsDepth] >= a[nsFlat] - 0.004));
  end;
end;

procedure TTestNoise.DepthOfTheRender;
var cp: TControlPoint; r: TBaseRenderer; n: TNoiseSettings; o, a: TScanBuffer; t: Integer;
begin
  n := Settings(nmAdaptiveNonLocal, 50); cp := Flame;
  try
    for t := 1 to 2 do begin
      if t = 1 then r := TRenderWorkerST.Create else r := TRenderWorkerMT.Create;
      o := nil; a := nil;
      try
        cp.sample_density := 5; r.NumThreads := 2; r.KeepBuckets := True; r.KeepDepths := True; r.ReserveMargin := MAX_NOISE_MARGIN; r.Noise := n; r.SetCP(cp); r.Render;
        AssertTrue('la fractal di prova ha profondita', r.DepthsKnown); o := TScanBuffer.CreateFrom(r.GetImage);
        n.Space := nsDepth; r.Noise := n; r.UpdateImage(cp); a := TScanBuffer.CreateFrom(r.GetImage); AssertTrue('3D uguale a 2D', Difference(o, a) > 0.1);
        n.Space := nsFlat; r.Noise := n; r.UpdateImage(cp); a.Free; a := TScanBuffer.CreateFrom(r.GetImage); AssertEquals('di nuovo 2D', 0, Difference(o, a), 0);
      finally o.Free; a.Free; r.Free; end;
    end;
    // a fasce, e senza profondita'
    n.Space := nsDepth; Render(cp, n, 1).Free;
    r := TRenderWorkerST.Create;
    try cp.sample_density := 2; r.Noise := DefaultNoise; r.SetCP(cp); r.Render; AssertFalse('non richieste', r.DepthsKnown); finally r.Free; end;
  finally cp.Free; end;
  cp := ParseFlame('<flame name="piana" size="80 60" center="0 0" scale="20" oversample="1" filter="0.4" quality="5" background="0 0 0" brightness="4" gamma="4" new_linear="1">' +
    '<xform weight="1" color="0" linear="1" coefs="0.5 0 0 0.5 0.5 0"/><xform weight="1" color="1" linear="1" coefs="0.5 0 0 0.5 -0.5 0.5"/>' + Palette(220, 160, 90) + '</flame>');
  r := TRenderWorkerST.Create;
  try r.Noise := n; r.SetCP(cp); r.Render; AssertFalse('una fractal piana non ha profondita', r.DepthsKnown); finally r.Free; cp.Free; end;
end;

procedure TTestNoise.DepthDoesNotDependOnThreads;
var p, q: TBucketArray; z: TDepthArray; n: TNoiseSettings; t, x, y: Integer; before, after: Double;
begin
  n := Settings(nmAdaptive, 50); n.Space := nsDepth; n.Params[npMinimum] := 5; p := nil;
  for t := 1 to 4 do begin
    Scatter(q, z, 0.05, -0.05); before := 0; after := 0;
    for y := 0 to 59 do for x := 0 to 79 do before := before + q[y][x].Count;
    ReduceBuckets(q, BuildDepths(q, z, 1), 80, 60, n, 1, t);
    if t = 1 then p := q else for y := 0 to 59 do for x := 0 to 79 do AssertEquals(p[y][x].Count, q[y][x].Count, 1e-9);
    for y := 0 to 59 do for x := 0 to 79 do after := after + q[y][x].Count;
    AssertTrue('punti creati', after <= before * 1.0001); AssertTrue('punti persi', after > before * 0.9);
    q := nil;
  end;
end;

// a sinistra pochi punti, a destra molti: sopra 0 si corregge solo a sinistra, sotto 0 solo a destra
procedure TTestNoise.BalanceFollowsTheDensity;
var q, o: TBucketArray; n: TNoiseSettings; g: TDepthGuide; b, x, y, t: Integer; change: array[Boolean] of Double; before, after: Double;
begin
  AssertEquals(1, BalancedStrength(5, 0), 0); AssertEquals(1, BalancedStrength(0, 60), 1e-9); AssertEquals(0, BalancedStrength(0, -60), 1e-9);
  AssertTrue(BalancedStrength(4, 100) < 0.01); AssertTrue(BalancedStrength(4, -100) > 0.8); AssertTrue(BalancedStrength(0.2, 100) > 0.9);
  for t := 0 to 2 do begin
    b := (t - 1) * 100; RandSeed := 5; q := nil; o := nil; SetLength(q, 60, 80); SetLength(o, 60, 80); before := 0; after := 0;
    for y := 0 to 59 do for x := 0 to 79 do begin q[y][x].Count := IfThen(x < 40, Random(3), 40 + Random(20)); o[y][x] := q[y][x]; before := before + q[y][x].Count; end;
    n := Settings(nmAdaptive, 0); n.Params[npPoints] := 200; n.Balance := b; g := NoDepths; g.Density := BuildDensity(q, 1, 8); ReduceBuckets(q, g, 80, 60, n, 1, 2);
    change[False] := 0; change[True] := 0;
    for y := 15 to 44 do for x := 0 to 79 do if (x in [10..25]) or (x in [55..70]) then change[x > 40] := change[x > 40] + Abs(q[y][x].Count - o[y][x].Count) / IfThen(x > 40, 10, 1);
    for y := 0 to 59 do for x := 0 to 79 do after := after + q[y][x].Count; AssertEquals('punti conservati', 1, after / before, 0.05);
    if b >= 0 then AssertTrue(Format('%d: radi corretti %g', [b, change[False]]), change[False] > 100) else AssertTrue('radi fermi', change[False] < 1);
    if b <= 0 then AssertTrue(Format('%d: densi corretti %g', [b, change[True]]), change[True] > 100) else AssertTrue('densi fermi', change[True] < 1);
  end;
end;

// macchie scure e colorate di pochi pixel spariscono, linea sottile e forma grande restano
procedure TTestNoise.SpotsOfAnotherColour;
var a, o: TNoisePixels; n: TNoiseSettings; b, i, size, x, y: Integer; line, shape, big: Double;
  procedure Put(x, y, w, h: Integer; const c: TNoiseColor);
  var i, k, j: Integer;
  begin for i := 0 to h - 1 do for k := 0 to w - 1 do for j := 0 to 2 do a[b + y + i][b + x + k][j] := c[j]; end;
const Dark: TNoiseColor = (0.2, 0.2, 0.25); Blue: TNoiseColor = (0.3, 0.6, 0.9);
begin
  for size := 2 to 4 do begin
    n := Settings(nmNone, 0); n.Spots := 60; n.SpotSize := size; b := n.PixelBorder; AssertEquals(size + 1, b); AssertTrue(n.Active);
    a := Picture(W, H, b, 0); for y := 0 to High(a) do for x := 0 to High(a[0]) do a[y][x] := a[b][b + W - 1];
    for i := 0 to 5 do begin Put(6 + i * 12, 8, 1, 1, Dark); Put(6 + i * 12, 20, 2, 2, Blue); end;
    Put(0, 40, W, 1, Dark); Put(20, 48, 12, 12, Blue); Put(70, 48, 5, 5, Dark);
    o := nil; SetLength(o, Length(a)); for y := 0 to High(a) do o[y] := Copy(a[y]);
    ReducePixels(a, NoDepths, W, H, b, n, 1, 1, Black, 3);
    for y := 0 to 35 do for x := 0 to W - 1 do for i := 0 to 2 do AssertEquals(Format('macchia rimasta %d,%d', [x, y]), 0.7, a[b + y][b + x][i], 0.01);
    line := 0; for x := 10 to W - 11 do line := line + Abs(a[b + 40][b + x][0] - o[b + 40][b + x][0]); AssertEquals('linea', 0, line, 0.01);
    shape := 0; for y := 48 to 59 do for x := 20 to 31 do shape := shape + Ord(Abs(a[b + y][b + x][0] - o[b + y][b + x][0]) > 0.01); AssertTrue(Format('forma: %g', [shape]), shape <= 4);
    big := Abs(a[b + 50][b + 72][0] - 0.2); if size = 2 then AssertEquals('macchia più grande della misura', 0, big, 0.01);
  end;
end;

// stesso riferimento per anteprima, rendering a strisce e sovracampionamento
procedure TTestNoise.BalanceInTheRender;
var cp: TControlPoint; p, q, z: TScanBuffer; k: Integer; e: array[0..3] of Double; d: Double; n: TNoiseSettings;
begin
  // la grana che resta e' la differenza fra due calcoli dello stesso frattale
  cp := Flame;
  try
    cp.AdjustScale(120, 90); cp.spatial_oversample := 2; cp.sample_density := 30;
    for k := 0 to 3 do begin
      n := Settings(nmAdaptive, 50); case k of 0: n := DefaultNoise; 2: n.Balance := 100; 3: n.Balance := -100; end;
      p := Render(cp, n); q := Render(cp, n); e[k] := Difference(p, q);
      if k = 2 then begin z := Render(cp, n, 1); d := Difference(p, z); z.Free; AssertTrue(Format('strisce %.2f, intero %.2f', [d, e[k]]), d < e[k] * 1.35); end;
      p.Free; q.Free;
    end;
    AssertTrue(Format('senza %.2f, 0 %.2f, 100 %.2f, -100 %.2f', [e[0], e[1], e[2], e[3]]), (e[1] < e[2]) and (e[1] < e[3]) and (e[2] < e[0]) and (e[3] < e[0]));
  finally cp.Free; end;
end;

// numeri di punti estratti a sorte da un'immagine che si conosce: quanto ci si avvicina, con e senza sovracampionamento
procedure TTestNoise.StatisticalOnKnownPoints;
var q: TBucketArray; t: array of array of Double; n: TNoiseSettings; g: TDepthGuide; os, x, y, i, k, gutter: Integer; before, after, sum, left: Double; edge: array[0..1] of Double;
  function Drawn(e: Double): Integer;
  var p, l: Double;
  begin Result := 0; l := Exp(-e); p := Random; while p > l do begin Inc(Result); p := p * Random; end; end;
begin
  for os := 1 to 2 do for gutter := 0 to os - 1 do begin
    RandSeed := 21; q := nil; t := nil; SetLength(q, 128 * os, 160 * os); SetLength(t, 128 * os, 160 * os); before := 0; after := 0; sum := 0; left := 0;
    for y := 0 to High(q) do for x := 0 to High(q[0]) do begin
      t[y][x] := IfThen((x + gutter) div os < 80, 4, 20) / Sqr(os); q[y][x].Count := Drawn(t[y][x]); sum := sum + q[y][x].Count;
      q[y][x].Red := 200 * q[y][x].Count; before := before + Sqr(q[y][x].Count - t[y][x]);
    end;
    n := Settings(nmStatistical, 50); g := NoDepths; g.Gutter := gutter; ReduceBuckets(q, g, 160 * os, 128 * os, n, os, 2);
    for y := 0 to High(q) do for x := 0 to High(q[0]) do begin after := after + Sqr(q[y][x].Count - t[y][x]); left := left + q[y][x].Count; AssertEquals('il colore segue i punti', 200 * q[y][x].Count, q[y][x].Red, 0.02 + 0.01 * q[y][x].Red); end;
    AssertTrue(Format('sovracampionamento %d, %d: errore %.3f di prima', [os, gutter, Sqrt(after / before)]), after < Sqr(0.3) * before); AssertEquals('i punti restano', 1, left / sum, 0.01);
    // il bordo resta tra gli stessi due pixel
    for i := 0 to 1 do begin edge[i] := 0; for y := 16 * os to 112 * os - 1 do for k := 0 to os - 1 do edge[i] := edge[i] + q[y][(79 + i) * os - gutter + k].Count / 96; end;
    AssertEquals('di qua', 4, edge[0], 1); AssertEquals('di là', 20, edge[1], 2);
  end;
end;

// una linea sottile e dei puntini molto più densi di ciò che hanno attorno non sono rumore
procedure TTestNoise.StatisticalKeepsThinThings;
var q, o: TBucketArray; x, y: Integer;
begin
  RandSeed := 4; SetLength(q, 100, 100); SetLength(o, 100, 100);
  for y := 0 to 99 do for x := 0 to 99 do begin
    q[y][x].Count := Random(3); if y = 50 then q[y][x].Count := 180 + Random(40); if (y = 20) and (x mod 20 = 10) then q[y][x].Count := 400; q[y][x].Green := 128 * q[y][x].Count; o[y][x] := q[y][x]; end;
  ReduceBuckets(q, NoDepths, 100, 100, Settings(nmStatistical, 50), 1, 3);
  for x := 0 to 99 do begin AssertEquals('linea', 200, q[50][x].Count, 40); if x mod 20 = 10 then AssertEquals('puntino', 400, q[20][x].Count, 60); AssertTrue('accanto', q[52][x].Count < 6); end;
end;

// dove i punti sono pochissimi il colore resta uno di quelli che c'erano: nessun pixel di un colore puro
procedure TTestNoise.StatisticalColoursArePossible;
var q: TBucketArray; x, y, s: Integer; c: Double; n: TNoiseSettings;
begin
  for s := 1 to 3 do begin
    RandSeed := 8; q := nil; SetLength(q, 160, 160);
    for y := 0 to 159 do for x := 0 to 159 do begin
      if Abs(x - y) < 12 then q[y][x].Count := Ord(Random < 0.02) else q[y][x].Count := 30 + Random(12);
      q[y][x].Red := 120 * q[y][x].Count; q[y][x].Green := 60 * q[y][x].Count; q[y][x].Blue := 20 * q[y][x].Count; end;
    n := Settings(nmStatistical, 50); n.Params[npScales] := s; ReduceBuckets(q, NoDepths, 160, 160, n, 1, 2);
    for y := 0 to 159 do for x := 0 to 159 do begin
      c := q[y][x].Count; AssertTrue('mai sotto zero', (c >= 0) and (q[y][x].Red >= 0) and (q[y][x].Green >= 0) and (q[y][x].Blue >= 0));
      AssertTrue(Format('%d scale, %d,%d: %g punti, %g %g %g', [s, x, y, c, q[y][x].Red, q[y][x].Green, q[y][x].Blue]), Max(q[y][x].Red, Max(q[y][x].Green, q[y][x].Blue)) <= 256.01 * c + 1e-4); end;
  end;
end;

initialization
  RegisterTest('Rumore', TTestNoise.Suite);
end.
