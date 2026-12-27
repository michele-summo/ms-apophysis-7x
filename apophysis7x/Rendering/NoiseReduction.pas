{
  Noise reduction for the final render.

  Adaptive density: where few points have fallen, each point is spread over a disc wide enough to hold
  a given number of points; where they are many nothing changes, so the dense parts stay sharp. It works
  on the counters, before the logarithm of the brightness, and therefore keeps the brightness of the flame.

  Non-local means, bilateral, median and the removal of isolated points work on the developed picture,
  before gamma, curves and background: they compare the pixels as they will be seen, and average the
  values with the precision of the renderer.

  This program is free software; you can redistribute it and/or modify it under the terms of the
  GNU General Public License as published by the Free Software Foundation; either version 2 of the
  License, or (at your option) any later version.
}
unit NoiseReduction;

{$mode delphi}{$H+}{$pointermath on}

interface

uses
  RenderingCommon;

type
  TNoiseMethod = (nmNone, nmAdaptive, nmNonLocal, nmAdaptiveNonLocal, nmBilateral, nmMedian);

  TNoiseSettings = record
    Method: TNoiseMethod;
    Strength: integer;    // 0 to 100
    Radius: integer;      // pixels of the picture, 1 to MAX_NOISE_RADIUS
    Speckles: integer;    // removal of isolated bright points, 0 (none) to 100
    Detail: integer;      // part of the original left in the result, 0 to 100 %
    function Active: boolean;
    function OnBuckets: boolean;   // the method changes the counters
    function OnPixels: boolean;    // the method or the speckles change the picture
    function Filters: boolean;     // the method is one of those that work on the picture
    function PixelBorder: integer; // pixels needed around the picture
    function Margin(oversample: integer): integer;   // buckets needed around the picture
    procedure Limit;               // brings every value into its range
  end;

  // developed pixel: red, green, blue, opacity
  TNoisePixel = array[0..3] of single;
  TNoisePixels = array of array of TNoisePixel;
  TNoiseColor = array[0..2] of single;

const
  MAX_NOISE_RADIUS = 20;
  // command line and settings names, in the order of TNoiseMethod
  NoiseMethodNames: array[TNoiseMethod] of string = ('none', 'adaptive', 'nlm', 'adaptive+nlm', 'bilateral', 'median');
  DefaultNoise: TNoiseSettings = (Method: nmNone; Strength: 50; Radius: 8; Speckles: 0; Detail: 0);

function NoiseMethodFromName(const s: string; out method: TNoiseMethod): boolean;

// Adaptive density. The buckets are changed in place.
procedure ReduceBuckets(buckets: TBucketArray; width, height: integer; const noise: TNoiseSettings;
  oversample, threads: integer);
// The other methods. The array includes "border" pixels on each side, which are only read.
procedure ReducePixels(pixels: TNoisePixels; width, height, border: integer; const noise: TNoiseSettings;
  gamma, vibrancy: double; const background: TNoiseColor; threads: integer);

implementation

uses
  Classes, SysUtils, Math;

const
  STEPS = 4;    // kernels for each bucket of radius

type
  TKernel = record
    half: integer;
    span: array of integer;             // half width of each row
    weight: array of array of single;   // row, column
  end;

  TNoiseJob = class
    buckets: TBucketArray;
    width, height, maxRadius: integer;
    needed: double;                     // points in a disc
    sums: array of array of double;     // summed area table of the counters
    kernels: array of TKernel;
    keep: double;                       // part of the original in the result
    constructor Create(ABuckets: TBucketArray; w, h: integer; const noise: TNoiseSettings; oversample: integer);
    function CountAround(x, y, r: integer): double;
  end;

  // One horizontal band of the result. The rows of the neighbours it needs are copied beforehand,
  // then each finished row can replace the original one.
  TNoiseBand = class(TThread)
    job: TNoiseJob;
    first, last: integer;               // last is excluded
    above, below: TBucketArray;
    ring: TBucketArray;
    procedure Spread(y: integer; row: PBucket);
    procedure Store(y: integer);
    procedure Execute; override;
    constructor Create(AJob: TNoiseJob; AFirst, ALast: integer);
  end;

{ TNoiseSettings }

function TNoiseSettings.OnBuckets: boolean;
begin
  Result := (Method in [nmAdaptive, nmAdaptiveNonLocal]) and (Strength > 0);
end;

function TNoiseSettings.Filters: boolean;
begin
  Result := (Strength > 0) and not (Method in [nmNone, nmAdaptive]);
end;

function TNoiseSettings.OnPixels: boolean;
begin
  Result := Filters or (Speckles > 0);
end;

function TNoiseSettings.Active: boolean;
begin
  Result := OnBuckets or OnPixels;
end;

function PixelRadius(const noise: TNoiseSettings): integer;
begin
  Result := noise.Radius;
  // wider windows cost more and find nothing better
  case noise.Method of
    nmNonLocal, nmAdaptiveNonLocal: Result := Min(Result, 10);
    nmMedian: Result := (Result + 3) div 4;    // 1 to 5: a wider median erases the shapes
  end;
end;

function TNoiseSettings.PixelBorder: integer;
begin
  Result := 0;
  if not OnPixels then exit;
  if Filters then Result := PixelRadius(self) + 1;
  if Speckles > 0 then inc(Result, 2);
end;

function TNoiseSettings.Margin(oversample: integer): integer;
begin
  Result := PixelBorder;
  // the points that reach the picture, and those that decide how wide their discs are
  if OnBuckets then inc(Result, 2 * Radius);
  Result := Result * oversample;
end;

procedure TNoiseSettings.Limit;
begin
  Strength := EnsureRange(Strength, 0, 100);
  Radius := EnsureRange(Radius, 1, MAX_NOISE_RADIUS);
  Speckles := EnsureRange(Speckles, 0, 100);
  Detail := EnsureRange(Detail, 0, 100);
end;

function NoiseMethodFromName(const s: string; out method: TNoiseMethod): boolean;
var
  m: TNoiseMethod;
begin
  for m := Low(TNoiseMethod) to High(TNoiseMethod) do
    if SameText(s, NoiseMethodNames[m]) then begin
      method := m;
      exit(true);
    end;
  method := nmNone;
  Result := false;
end;

{ TNoiseJob }

constructor TNoiseJob.Create(ABuckets: TBucketArray; w, h: integer; const noise: TNoiseSettings; oversample: integer);
var
  x, y, i, dx, dy: integer;
  line, radius, d, total: double;
begin
  buckets := ABuckets;
  width := w;
  height := h;
  keep := noise.Detail / 100;
  maxRadius := Min(noise.Radius * oversample, 100);   // the kernels of wider discs would be huge
  // 50 gives 16 points for each disc: the grain falls to a quarter and the thin lines stay
  needed := 1 + 60 * Power(noise.Strength / 100, 2);

  SetLength(sums, height + 1, width + 1);
  for y := 0 to height - 1 do begin
    line := 0;
    for x := 0 to width - 1 do begin
      line := line + buckets[y][x].Count;
      sums[y + 1][x + 1] := sums[y][x + 1] + line;
    end;
  end;

  SetLength(kernels, maxRadius * STEPS + 1);
  for i := 1 to High(kernels) do
    with kernels[i] do begin
      radius := i / STEPS + 1;
      half := Ceil(radius) - 1;
      SetLength(span, 2 * half + 1);
      SetLength(weight, 2 * half + 1, 2 * half + 1);
      total := 0;
      for dy := -half to half do begin
        span[dy + half] := -1;
        for dx := -half to half do begin
          d := 1 - (dx * dx + dy * dy) / (radius * radius);
          if d <= 0 then continue;
          weight[dy + half][dx + half] := d;
          total := total + d;
          span[dy + half] := Max(span[dy + half], Abs(dx));
        end;
      end;
      for dy := 0 to 2 * half do
        for dx := 0 to 2 * half do weight[dy][dx] := weight[dy][dx] / total;
    end;
end;

function TNoiseJob.CountAround(x, y, r: integer): double;
var
  x0, x1, y0, y1: integer;
begin
  x0 := x - r; if x0 < 0 then x0 := 0;
  y0 := y - r; if y0 < 0 then y0 := 0;
  x1 := x + r + 1; if x1 > width then x1 := width;
  y1 := y + r + 1; if y1 > height then y1 := height;
  Result := sums[y1][x1] - sums[y0][x1] - sums[y1][x0] + sums[y0][x0];
end;

{ TNoiseBand }

constructor TNoiseBand.Create(AJob: TNoiseJob; AFirst, ALast: integer);
var
  i, n: integer;
begin
  inherited Create(true);
  job := AJob;
  first := AFirst;
  last := ALast;
  n := Min(job.maxRadius, first);
  SetLength(above, n);
  for i := 0 to n - 1 do above[i] := Copy(job.buckets[first - n + i]);
  n := Min(job.maxRadius, job.height - last);
  SetLength(below, n);
  for i := 0 to n - 1 do below[i] := Copy(job.buckets[last + i]);
  SetLength(ring, 2 * job.maxRadius + 1, job.width);   // starts at zero
end;

procedure TNoiseBand.Spread(y: integer; row: PBucket);
var
  x, r, dy, dx0, dx1, dx, n, k: integer;
  inside, before, w: double;
  source: TBucket;
  target: PBucket;
  factor: PSingle;
begin
  r := 0;
  n := Length(ring);
  for x := 0 to job.width - 1 do begin
    source := row[x];
    if source.Count <= 0 then continue;
    k := 0;
    if source.Count < job.needed then begin
      // smallest square around the point with enough points; the last search is a good start
      while (r > 0) and (job.CountAround(x, y, r) >= job.needed) do dec(r);
      inside := job.CountAround(x, y, r);
      before := inside;
      while (inside < job.needed) and (r < job.maxRadius) do begin
        inc(r);
        before := inside;
        inside := job.CountAround(x, y, r);
      end;
      if inside < job.needed then k := High(job.kernels)
      else if inside > before then k := Round((r - 1 + (job.needed - before) / (inside - before)) * STEPS)
      else k := r * STEPS;
      k := EnsureRange(k, 0, High(job.kernels));
    end;

    if k = 0 then begin
      if (y < first) or (y >= last) then continue;
      target := @ring[y mod n][x];
      target.Red := target.Red + source.Red;
      target.Green := target.Green + source.Green;
      target.Blue := target.Blue + source.Blue;
      target.Count := target.Count + source.Count;
      continue;
    end;

    with job.kernels[k] do
      for dy := Max(-half, first - y) to Min(half, last - 1 - y) do begin
        dx0 := Max(-span[dy + half], -x);
        dx1 := Min(span[dy + half], job.width - 1 - x);
        if dx0 > dx1 then continue;
        target := @ring[(y + dy) mod n][x + dx0];
        factor := @weight[dy + half][dx0 + half];
        for dx := dx0 to dx1 do begin
          w := factor^;
          target.Red := target.Red + w * source.Red;
          target.Green := target.Green + w * source.Green;
          target.Blue := target.Blue + w * source.Blue;
          target.Count := target.Count + w * source.Count;
          inc(target);
          inc(factor);
        end;
      end;
  end;
end;

procedure TNoiseBand.Store(y: integer);
var
  bytes, x: integer;
  a, b: PBucket;
begin
  if (y < first) or (y >= last) then exit;
  if job.keep > 0 then begin
    a := @ring[y mod Length(ring)][0];
    b := @job.buckets[y][0];
    for x := 0 to job.width - 1 do begin
      a.Red := a.Red + (b.Red - a.Red) * job.keep;
      a.Green := a.Green + (b.Green - a.Green) * job.keep;
      a.Blue := a.Blue + (b.Blue - a.Blue) * job.keep;
      a.Count := a.Count + (b.Count - a.Count) * job.keep;
      inc(a);
      inc(b);
    end;
  end;
  bytes := job.width * SizeOf(TBucket);
  Move(ring[y mod Length(ring)][0], job.buckets[y][0], bytes);
  FillChar(ring[y mod Length(ring)][0], bytes, 0);
end;

procedure TNoiseBand.Execute;
var
  y: integer;
begin
  for y := first - Length(above) to last + Length(below) - 1 do begin
    if y < first then Spread(y, @above[y - first + Length(above)][0])
    else if y >= last then Spread(y, @below[y - last][0])
    else Spread(y, @job.buckets[y][0]);
    Store(y - job.maxRadius);
  end;
  for y := last + Length(below) - job.maxRadius to last - 1 do Store(y);
end;

type
  TThreads = array of TThread;

// How many bands of at least "rows" rows. It is a function of its own because Free Pascal 3.2.2 with
// -O2 loses the variable in "n := EnsureRange(...); SetLength(a, n)" when the call is expanded in place.
function BandCount(height, rows, threads: integer): integer;
begin
  Result := height div rows;
  if Result > threads then Result := threads;
  if Result < 1 then Result := 1;
end;

// Runs the threads and frees them; the first error is raised again here
procedure RunAll(const threads: TThreads; const what: string);
var
  i: integer;
  problem: string;
begin
  problem := '';
  for i := 0 to High(threads) do threads[i].Start;
  for i := 0 to High(threads) do begin
    threads[i].WaitFor;
    if (threads[i].FatalException is Exception) and (problem = '') then
      problem := Exception(threads[i].FatalException).Message;
    threads[i].Free;
  end;
  if problem <> '' then raise Exception.Create(what + ': ' + problem);
end;

procedure ReduceBuckets(buckets: TBucketArray; width, height: integer; const noise: TNoiseSettings; oversample, threads: integer);
var
  job: TNoiseJob;
  bands: TThreads;
  i, n: integer;
begin
  if not noise.OnBuckets or (width < 1) or (height < 1) then exit;
  job := TNoiseJob.Create(buckets, width, height, noise, oversample);
  try
    n := BandCount(height, 2 * job.maxRadius, threads);
    SetLength(bands, n);
    for i := 0 to n - 1 do
      bands[i] := TNoiseBand.Create(job, int64(height) * i div n, int64(height) * (i + 1) div n);
    RunAll(bands, 'adaptive density');
  finally
    job.Free;
  end;
end;

///////////////////////////////////////////////////////////////////////////////
//  Filters on the pixels
///////////////////////////////////////////////////////////////////////////////

type
  TGuidePixel = array[0..2] of single;
  TGuide = array of array of TGuidePixel;
  TPixelStage = (psGuide, psSpeckles, psFilter);

  TPixelJob = class
    source, target: TNoisePixels;    // with the border
    guide: TGuide;                   // the pixels as they will be seen, 0 to 1
    width, height, border: integer;  // without the border
    noise: TNoiseSettings;
    gamma, vibrancy: double;
    background: TNoiseColor;         // 0 to 1; black if the picture is transparent
    radius: integer;
    decay: array[0..1023] of single; // exp(-x), x from 0 to 8
    procedure Run(stage: TPixelStage; first, last, threads: integer);
  end;

  TPixelBand = class(TThread)
    job: TPixelJob;
    stage: TPixelStage;
    first, last: integer;            // rows, last excluded; negative ones are in the border
    procedure BuildGuide;
    procedure RemoveSpeckles;
    procedure NonLocalMeans;
    procedure Bilateral;
    procedure Median;
    procedure Execute; override;
  end;

procedure TPixelJob.Run(stage: TPixelStage; first, last, threads: integer);
var
  bands: TThreads;
  i, n: integer;
  b: TPixelBand;
begin
  n := BandCount(last - first, 16, threads);
  SetLength(bands, n);
  for i := 0 to n - 1 do begin
    b := TPixelBand.Create(true);
    b.job := self;
    b.stage := stage;
    b.first := first + int64(last - first) * i div n;
    b.last := first + int64(last - first) * (i + 1) div n;
    bands[i] := b;
  end;
  RunAll(bands, 'noise reduction');
end;

procedure TPixelBand.Execute;
begin
  // a tiny or huge value must not stop the render
  SetExceptionMask([exInvalidOp, exDenormalized, exZeroDivide, exOverflow, exUnderflow, exPrecision]);
  case stage of
    psGuide: BuildGuide;
    psSpeckles: RemoveSpeckles;
    psFilter:
      case job.noise.Method of
        nmNonLocal, nmAdaptiveNonLocal: NonLocalMeans;
        nmBilateral: Bilateral;
        nmMedian: Median;
      end;
  end;
end;

procedure TPixelBand.BuildGuide;
var
  x, y, c: integer;
  p: TNoisePixel;
  a, v, opacity: double;
begin
  for y := first + job.border to last + job.border - 1 do
    for x := 0 to job.width + 2 * job.border - 1 do begin
      p := job.source[y][x];
      if p[3] <= 0 then begin
        for c := 0 to 2 do job.guide[y][x][c] := job.background[c];
        continue;
      end;
      opacity := Power(p[3], job.gamma);
      a := job.vibrancy * opacity / p[3];
      opacity := Min(opacity, 1);
      for c := 0 to 2 do begin
        v := a * p[c];
        if job.vibrancy < 1 then v := v + (1 - job.vibrancy) * Power(Max(p[c], 0), job.gamma);
        job.guide[y][x][c] := EnsureRange(v + (1 - opacity) * job.background[c], 0, 1);
      end;
    end;
end;

procedure Sort(var a: array of single; n: integer);
var
  i, j: integer;
  v: single;
begin
  for i := 1 to n - 1 do begin
    v := a[i];
    j := i - 1;
    while (j >= 0) and (a[j] > v) do begin
      a[j + 1] := a[j];
      dec(j);
    end;
    a[j + 1] := v;
  end;
end;

// A pixel much brighter (or, on a light background, darker) than nearly everything around it is replaced by the median of its surroundings
procedure TPixelBand.RemoveSpeckles;
var
  x, y, dx, dy, c, n: integer;
  light, v: array[0..23] of single;
  own, limit: single;
begin
  limit := 0.5 * Sqr(1 - job.noise.Speckles / 100) + 0.02;
  for y := first + job.border to last + job.border - 1 do
    for x := 2 to job.width + 2 * job.border - 3 do begin
      own := job.guide[y][x][0] + job.guide[y][x][1] + job.guide[y][x][2];
      n := 0;
      for dy := -2 to 2 do
        for dx := -2 to 2 do
          if (dx <> 0) or (dy <> 0) then begin
            light[n] := job.guide[y + dy][x + dx][0] + job.guide[y + dy][x + dx][1] + job.guide[y + dy][x + dx][2];
            inc(n);
          end;
      Sort(light, n);
      // nearly all the surroundings must be different: lines, edges and small groups are left alone
      if (own - light[21] < 3 * limit) and (light[2] - own < 3 * limit) then continue;
      for c := 0 to 3 do begin
        n := 0;
        for dy := -2 to 2 do
          for dx := -2 to 2 do
            if (dx <> 0) or (dy <> 0) then begin
              v[n] := job.source[y + dy][x + dx][c];
              inc(n);
            end;
        Sort(v, n);
        job.target[y][x][c] := v[11];
      end;
    end;
end;

// Average of the pixels whose surroundings (3x3) look alike, wherever they are in the window
procedure TPixelBand.NonLocalMeans;
var
  x, y, dx, dy, r, w, b, i, k: integer;
  diff: array[0..2] of array of single;
  sum: array of array of single;
  total: TNoisePixels;
  h, scale, d, weight: single;
  p, q: ^TGuidePixel;
  t, s: ^TNoisePixel;
  d0, d1, d2: PSingle;
begin
  r := job.radius;
  w := job.width;
  b := job.border;
  h := job.noise.Strength / 100;
  // the adaptive density has already removed most of the grain
  if job.noise.Method = nmAdaptiveNonLocal then h := h / 2;
  h := 0.01 + 0.24 * Power(h, 1.5);
  scale := 1 / (27 * h * h) * (Length(job.decay) / 8);
  for i := 0 to 2 do SetLength(diff[i], w + 2);
  SetLength(sum, last - first, w);
  SetLength(total, last - first, w);

  for dy := -r to r do
    for dx := -r to r do
      for y := first - 1 to last do begin
        // squared differences between this row and the shifted one
        p := @job.guide[y + b][b - 1];
        q := @job.guide[y + dy + b][b - 1 + dx];
        d0 := @diff[(y + 3) mod 3][0];
        for x := 0 to w + 1 do begin
          d0^ := Sqr(p^[0] - q^[0]) + Sqr(p^[1] - q^[1]) + Sqr(p^[2] - q^[2]);
          inc(p); inc(q); inc(d0);
        end;
        if y < first + 1 then continue;
        // the previous row now has its three rows
        d0 := @diff[0][0];
        d1 := @diff[1][0];
        d2 := @diff[2][0];
        s := @job.source[y - 1 + dy + b][b + dx];
        t := @total[y - 1 - first][0];
        for x := 0 to w - 1 do begin
          d := d0[x] + d0[x + 1] + d0[x + 2] + d1[x] + d1[x + 1] + d1[x + 2] + d2[x] + d2[x + 1] + d2[x + 2];
          d := d * scale;
          if d < Length(job.decay) then begin
            k := Trunc(d);
            weight := job.decay[k];
            t^[0] := t^[0] + weight * s^[0];
            t^[1] := t^[1] + weight * s^[1];
            t^[2] := t^[2] + weight * s^[2];
            t^[3] := t^[3] + weight * s^[3];
            sum[y - 1 - first][x] := sum[y - 1 - first][x] + weight;
          end;
          inc(s); inc(t);
        end;
      end;

  for y := first to last - 1 do
    for x := 0 to w - 1 do
      for i := 0 to 3 do job.target[y + b][x + b][i] := total[y - first][x][i] / sum[y - first][x];
end;

// Average of the near pixels with a similar colour; the colour compared is the mean of 3x3 pixels
procedure TPixelBand.Bilateral;
var
  x, y, dx, dy, r, b, i, k: integer;
  soft: array of array of TGuidePixel;
  near: array of array of single;
  scale, d, weight, sum: single;
  total: TNoisePixel;
  p, q: ^TGuidePixel;
  s: ^TNoisePixel;
begin
  r := job.radius;
  b := job.border;
  SetLength(soft, last - first + 2 * r, job.width + 2 * r);
  for y := 0 to High(soft) do
    for x := 0 to job.width + 2 * r - 1 do
      for i := 0 to 2 do begin
        d := 0;
        for dy := -1 to 1 do
          for dx := -1 to 1 do d := d + job.guide[y + first - r + b + dy][x - r + b + dx][i];
        soft[y][x][i] := d / 9;
      end;
  SetLength(near, 2 * r + 1, 2 * r + 1);
  for dy := -r to r do
    for dx := -r to r do near[dy + r][dx + r] := Exp(-2 * (dx * dx + dy * dy) / (r * r));
  d := 0.01 + 0.12 * Power(job.noise.Strength / 100, 1.5);
  scale := 1 / (2 * d * d) * (Length(job.decay) / 8);

  for y := first to last - 1 do
    for x := 0 to job.width - 1 do begin
      total := Default(TNoisePixel);
      sum := 0;
      p := @soft[y - first + r][x + r];
      for dy := -r to r do begin
        q := @soft[y - first + r + dy][x];
        s := @job.source[y + dy + b][x - r + b];
        for dx := 0 to 2 * r do begin
          d := (Sqr(p^[0] - q^[0]) + Sqr(p^[1] - q^[1]) + Sqr(p^[2] - q^[2])) * scale;
          if d < Length(job.decay) then begin
            k := Trunc(d);
            weight := job.decay[k] * near[dy + r][dx];
            total[0] := total[0] + weight * s^[0];
            total[1] := total[1] + weight * s^[1];
            total[2] := total[2] + weight * s^[2];
            total[3] := total[3] + weight * s^[3];
            sum := sum + weight;
          end;
          inc(q); inc(s);
        end;
      end;
      for i := 0 to 3 do job.target[y + b][x + b][i] := total[i] / sum;
    end;
end;

procedure TPixelBand.Median;
var
  x, y, dx, dy, r, b, i, n, lo, hi, l, h: integer;
  v: array of single;
  pivot, t, mix: single;
begin
  r := job.radius;
  b := job.border;
  mix := job.noise.Strength / 100;
  SetLength(v, Sqr(2 * r + 1));
  for y := first to last - 1 do
    for x := 0 to job.width - 1 do
      for i := 0 to 3 do begin
        n := 0;
        for dy := -r to r do
          for dx := -r to r do begin
            v[n] := job.source[y + dy + b][x + dx + b][i];
            inc(n);
          end;
        // the middle value, without sorting everything
        lo := 0;
        hi := n - 1;
        while lo < hi do begin
          pivot := v[n div 2];
          l := lo;
          h := hi;
          repeat
            while v[l] < pivot do inc(l);
            while pivot < v[h] do dec(h);
            if l <= h then begin
              t := v[l]; v[l] := v[h]; v[h] := t;
              inc(l);
              dec(h);
            end;
          until l > h;
          if h < n div 2 then lo := l;
          if n div 2 < l then hi := h;
        end;
        t := job.source[y + b][x + b][i];
        job.target[y + b][x + b][i] := t + (v[n div 2] - t) * mix;
      end;
end;

procedure ReducePixels(pixels: TNoisePixels; width, height, border: integer; const noise: TNoiseSettings;
  gamma, vibrancy: double; const background: TNoiseColor; threads: integer);
var
  job: TPixelJob;
  original: TNoisePixels;
  i, x, y, c, inner: integer;

  function CopyOf(const a: TNoisePixels): TNoisePixels;
  var
    n: integer;
  begin
    SetLength(Result, Length(a));
    for n := 0 to High(a) do Result[n] := Copy(a[n]);
  end;

begin
  if not noise.OnPixels or (width < 1) or (height < 1) then exit;
  job := TPixelJob.Create;
  try
    job.width := width;
    job.height := height;
    job.border := border;
    job.noise := noise;
    job.gamma := gamma;
    job.vibrancy := EnsureRange(vibrancy, 0, 1);
    job.background := background;
    job.radius := PixelRadius(noise);
    for i := 0 to High(job.decay) do job.decay[i] := Exp(-8 * i / Length(job.decay));
    original := nil;
    if noise.Detail > 0 then original := CopyOf(pixels);
    SetLength(job.guide, height + 2 * border, width + 2 * border);
    job.source := pixels;
    job.Run(psGuide, -border, height + border, threads);

    if noise.Speckles > 0 then begin
      job.target := CopyOf(pixels);
      inner := border - 2;       // the outermost pixels have no surroundings
      job.Run(psSpeckles, -inner, height + inner, threads);
      job.source := job.target;
      job.Run(psGuide, -border, height + border, threads);
    end;
    if noise.Filters then begin
      SetLength(job.target, 0);
      job.target := CopyOf(job.source);
      job.Run(psFilter, 0, height, threads);
      job.source := job.target;
    end;

    for y := border to height + border - 1 do
      for x := border to width + border - 1 do begin
        pixels[y][x] := job.source[y][x];
        if original <> nil then
          for c := 0 to 3 do pixels[y][x][c] := pixels[y][x][c] + (original[y][x][c] - pixels[y][x][c]) * noise.Detail / 100;
      end;
  finally
    job.Free;
  end;
end;

end.
