{ Automatic choice of the noise reduction, for a flame and for the part of it where the noise has to go away.

  Nobody knows the picture without noise, but it is not needed. Some more points are calculated, with other random
  numbers: they have the same picture under them, and a noise that has nothing to do with that of the render. The
  settings are good when the reduced picture foresees those points well: noise that was left, or details that were
  erased, make the forecast worse in the same way. The mean error is that of the real picture plus a constant, the
  noise of the points used to check, so that the best settings are the same even if these are few.

  The errors are weighted as they are seen, after the logarithm and the gamma, and only where the user wants. It is
  done on some areas of the picture, those where the noise can be seen most.

  How much of it is wanted can be chosen alone, with the method and the values that the user has given. Where only a
  part of the picture matters, the rest is looked at on its own, and always receives less. }
unit NoiseTuning;

{$mode delphi}{$H+}

interface

uses
  Types, Classes, SysUtils, SyncObjs, ControlPoint, RenderingCommon, RenderingInterface, NoiseReduction, CounterPacker, FastRandom;

type
  TTuneWhere = (twWhole, twSparse, twDense, twZone);

const
  TuneWhereNames: array[TTuneWhere] of string = ('whole', 'sparse', 'dense', 'zone');

type
  TTuneArea = class
    Zone: TRect;               // pixels
    Points: TRowPlanes;        // of the render, with those around the area
    Weight, Tint: array of array of single;            // how much each pixel counts, and its colour
    Likely: array of array of single;                  // points that it has more or less
    Doubt: array of array of single;                   // how far from the truth the number to foresee can be, squared
    Pilot: array of array of array[0..2] of single;    // colour that it has more or less
    Checks: array of array of array[0..3] of single;   // colours and number of the points to foresee
  end;

  TNoiseTuner = class
  private
    FRenderer: TBaseRenderer;
    FWhere: TTuneWhere;
    FZone: TRect;
    FThreads, FReach, FOversample: integer;
    FMiddle, FScale: double;
    FAreas: array of TTuneArea;
    FFalling: TBucketAreas;
    FLock: TCriticalSection;
    FStarted, FDone, FTried: longint;
    FPart: double;                 // progress: it never goes back
    FOutside: boolean;             // only what is out of the zone
    FHalf: boolean;                // one area out of two: enough to begin with
    FPaused, FDeep: boolean;
    FProblem: string;
    FTrying, FPilot: TNoiseSettings;
    FFound: array of double;
    FBegin: QWord;
    procedure ChooseAreas;
    procedure CalculateChecks;
    procedure PrepareArea(area: TTuneArea; const falling: TBucketArea);
    procedure AddBatch(const points: TPointsArray; var work: TPointWork; var chance: TRandomState);
    function Reduce(area: TTuneArea; const noise: TNoiseSettings; maker: TObject): TNoisePixels;
    function ErrorOf(area: TTuneArea; const noise: TNoiseSettings): double;
    procedure Advance(part: double);
    procedure ChooseRest(var noise: TNoiseSettings);
  public
    OnProgress: procedure(prog: double) of object;     // the thread that called Run
    Stopped: boolean;                                  // any thread can ask it
    // The renderer has finished, and kept its counters
    constructor Create(renderer: TBaseRenderer; where: TTuneWhere; const zone: TNoiseZone; threads: integer);
    destructor Destroy; override;
    // The zone stays as it is in "noise". False if it was stopped, or if there are not enough points to say something
    function Run(var noise: TNoiseSettings): boolean;
    // Only the amount, and how much less it is where it matters less: the method and its values stay
    function RunAmount(var noise: TNoiseSettings): boolean;
    // how wrong the forecast is: the lower the better. After Run or Prepare
    function Error(const noise: TNoiseSettings): double;
    function Prepare: boolean;
    property Tried: longint read FTried;
    function AreaCount: integer;
    property Problem: string read FProblem;
  end;

function TuneWhereFromName(const s: string; out where: TTuneWhere): boolean;

implementation

uses
  Math, ImageMaker, BucketFillerThread, WinCompat;

const
  SIDE = 96;             // of an area, pixels
  MOST_AREAS = 6;
  MOST_REST = 75;        // %, out of the zone: it is what matters less
  WHOLE = 60000;         // pixels of a picture that is used as it is
  REACH = 58;            // pixels around them
  CHECK_TIME = 4000;     // ms
  BLOCK = 8;             // pixels of the side of the squares
  EVEN = 2;              // how much they count, compared with the pixels
  FEW = 0.1;             // points: below it the curve of the light rises too fast to be measured
  MOST_CHECKS = 4;       // times the points of the render
  LEAST_POINTS = 200;    // in the areas, to say something

type
  TTuneThread = class(TThread)
    Tuner: TNoiseTuner;
    procedure Execute; override;
  end;

function TuneWhereFromName(const s: string; out where: TTuneWhere): boolean;
var
  w: TTuneWhere;
begin
  Result := true;
  where := twWhole;
  for w := Low(TTuneWhere) to High(TTuneWhere) do
    if SameText(s, TuneWhereNames[w]) then begin
      where := w;
      exit;
    end;
  Result := false;
end;

constructor TNoiseTuner.Create(renderer: TBaseRenderer; where: TTuneWhere; const zone: TNoiseZone; threads: integer);
begin
  inherited Create;
  FRenderer := renderer;
  FWhere := where;
  FZone := zone.GetRect(renderer.Flame.Width, renderer.Flame.Height);
  FThreads := Max(1, threads);
  FOversample := renderer.Flame.spatial_oversample;
  FLock := TCriticalSection.Create;
end;

destructor TNoiseTuner.Destroy;
var
  i: integer;
begin
  for i := 0 to High(FAreas) do FAreas[i].Free;
  FLock.Free;
  inherited;
end;

procedure TNoiseTuner.Advance(part: double);
begin
  FPart := Max(FPart, EnsureRange(part, 0, 1));
  if Assigned(OnProgress) then OnProgress(FPart);
end;

// the flame as if the picture were only an area of it, with the same scale of the light
function AreaFlame(flame: TControlPoint; const zone: TRect): TControlPoint;
begin
  Result := flame.Clone;
  Result.actual_density := flame.actual_density * (1.0 * flame.Width * flame.Height) / (1.0 * zone.Width * zone.Height);
  Result.Width := zone.Width;
  Result.Height := zone.Height;
  Result.Prepare;
end;

function MakerFor(flame: TControlPoint): TImageMaker;
begin
  Result := TImageMaker.Create;
  Result.SetCP(flame);
  Result.CreateFilter;
end;

procedure TNoiseTuner.ChooseAreas;
type
  TCell = record
    zone: TRect;
    worth: double;
  end;
var
  cells: array of TCell;
  t: TCell;
  flame, own: TControlPoint;
  maker: TImageMaker;
  bounds: TRect;
  x, y, i, j, n, columns, rows, first: integer;
  row: TRowPlanes;
  count, density, worth, slope: double;

  procedure Take(const zone: TRect);
  var
    a: TTuneArea;
  begin
    a := TTuneArea.Create;
    a.Zone := zone;
    SetLength(FAreas, Length(FAreas) + 1);
    FAreas[High(FAreas)] := a;
  end;

begin
  flame := FRenderer.Flame;
  bounds := Rect(0, 0, flame.Width, flame.Height);
  if (FWhere = twZone) and not FOutside then begin
    bounds := Rect(EnsureRange(FZone.Left, 0, flame.Width - 1), EnsureRange(FZone.Top, 0, flame.Height - 1),
      EnsureRange(FZone.Right, 1, flame.Width), EnsureRange(FZone.Bottom, 1, flame.Height));
    // a few pixels do not say anything
    while (bounds.Width < Min(48, flame.Width)) or (bounds.Height < Min(48, flame.Height)) do begin
      if bounds.Width < 48 then begin
        bounds.Left := Max(0, bounds.Left - 1);
        bounds.Right := Min(flame.Width, bounds.Right + 1);
      end;
      if bounds.Height < 48 then begin
        bounds.Top := Max(0, bounds.Top - 1);
        bounds.Bottom := Min(flame.Height, bounds.Bottom + 1);
      end;
    end;
  end;
  if int64(bounds.Width) * bounds.Height <= WHOLE then begin
    // all of it, in pieces for the threads
    columns := EnsureRange(bounds.Width div 48, 1, 3);
    rows := EnsureRange(bounds.Height div 48, 1, 2);
    for y := 0 to rows - 1 do
      for x := 0 to columns - 1 do
        Take(Rect(bounds.Left + bounds.Width * x div columns, bounds.Top + bounds.Height * y div rows,
          bounds.Left + bounds.Width * (x + 1) div columns, bounds.Top + bounds.Height * (y + 1) div rows));
    exit;
  end;

  // where the noise is seen most: what one point more or less changes, for how much the points change by themselves
  columns := Max(1, bounds.Width div SIDE);
  rows := Max(1, bounds.Height div SIDE);
  SetLength(cells, columns * rows);
  own := AreaFlame(flame, Rect(0, 0, 8, 8));
  maker := MakerFor(own);
  try
    // the scale of the light is known after a picture
    row := FRenderer.CopyArea(0, 0, 8 * FOversample + 2 * MAX_FILTER_WIDTH, 8 * FOversample + 2 * MAX_FILTER_WIDTH);
    maker.SetBucketData(Pointer(row.Buckets), Length(row.Buckets[0]), Length(row.Buckets), 64, 0);
    maker.Noise := DefaultNoise;
    maker.FilteredPixels;
    n := 0;
    for y := 0 to rows - 1 do begin
      first := bounds.Top + (bounds.Height - rows * SIDE) div 2 + y * SIDE;
      row := FRenderer.CopyArea(FRenderer.FirstBucket, FRenderer.FirstBucket + first * FOversample, flame.Width * FOversample, SIDE * FOversample);
      for x := 0 to columns - 1 do begin
        cells[n].zone.Left := bounds.Left + (bounds.Width - columns * SIDE) div 2 + x * SIDE;
        cells[n].zone.Top := first;
        cells[n].zone.Right := cells[n].zone.Left + SIDE;
        cells[n].zone.Bottom := first + SIDE;
        worth := 0;
        // small squares, not to see the noise itself
        for i := 0 to SIDE div 8 - 1 do
          for j := 0 to SIDE div 8 - 1 do begin
            count := 0;
            for first := 0 to Sqr(8 * FOversample) - 1 do
              count := count + row.Buckets[i * 8 * FOversample + first div (8 * FOversample)][(cells[n].zone.Left + j * 8) * FOversample + first mod (8 * FOversample)].Count;
            count := count / Sqr(8 * FOversample);
            if count = 0 then continue;
            slope := (maker.Shown(maker.OpacityOf(count + 1)) - maker.Shown(maker.OpacityOf(count)));
            density := 1;
            if FMiddle > 0 then
              if FWhere = twSparse then density := BalancedStrength(count / FMiddle, 100)
              else if FWhere = twDense then density := BalancedStrength(count / FMiddle, -100);
            worth := worth + Sqr(slope) * count * density;
          end;
        if FOutside and FZone.Contains(cells[n].zone.CenterPoint) then worth := 0;
        cells[n].worth := worth;
        first := cells[n].zone.Top;
        inc(n);
      end;
    end;
  finally
    maker.Free;
    own.Free;
  end;
  for i := 1 to High(cells) do begin
    t := cells[i];
    j := i - 1;
    while (j >= 0) and (cells[j].worth < t.worth) do begin
      cells[j + 1] := cells[j];
      dec(j);
    end;
    cells[j + 1] := t;
  end;
  n := 0;
  while (n < Length(cells)) and (cells[n].worth > 0) do inc(n);
  // the worst ones, and some of the others: what is good there must not ruin the rest
  first := -1;
  for i := 0 to MOST_AREAS - 1 do begin
    j := Round(Sqr(i / (MOST_AREAS - 1)) * 0.9 * (n - 1));
    if j <= first then j := first + 1;
    if j >= n then break;
    first := j;
    Take(cells[j].zone);
  end;
end;

procedure TNoiseTuner.AddBatch(const points: TPointsArray; var work: TPointWork; var chance: TRandomState);
begin
  FRenderer.AddToAreas(points, work, chance, FFalling, FLock);
end;

// Other points of the same flame, for some seconds: more than those of the render, if they are few
procedure TNoiseTuner.CalculateChecks;
var
  i, running, batches: integer;
  made: double;
  threads: array of TBucketFillerThread;
  start: QWord;
begin
  SetLength(FFalling, Length(FAreas));
  for i := 0 to High(FAreas) do
    with FFalling[i] do begin
      X := FRenderer.FirstBucket + FAreas[i].Zone.Left * FOversample;
      Y := FRenderer.FirstBucket + FAreas[i].Zone.Top * FOversample;
      Width := FAreas[i].Zone.Width * FOversample + MAX_FILTER_WIDTH;
      Height := FAreas[i].Zone.Height * FOversample + MAX_FILTER_WIDTH;
      Buckets := nil;
      SetLength(Buckets, Height, Width);
    end;
  made := Max(1, FRenderer.PointsMade / SUB_BATCH_SIZE);
  batches := Round(Min(made * MOST_CHECKS, 1e9));
  FStarted := 0;
  FDone := 0;
  start := GetTickCount64;
  SetLength(threads, FThreads);
  for i := 0 to High(threads) do begin
    threads[i] := TBucketFillerThread.Create(FRenderer.Flame);
    threads[i].AddBatch := AddBatch;
    threads[i].Batches := batches;
    threads[i].Started := @FStarted;
    threads[i].Done := @FDone;
    threads[i].Paused := @FPaused;
  end;
  for i := 0 to High(threads) do threads[i].Start;
  repeat
    Sleep(5);
    running := 0;
    for i := 0 to High(threads) do
      if not threads[i].Finished then inc(running);
    Advance(0.3 * Max(FDone / batches, (GetTickCount64 - start) / CHECK_TIME));
  until (running = 0) or Stopped or (GetTickCount64 - start > CHECK_TIME);
  for i := 0 to High(threads) do threads[i].Terminate;
  for i := 0 to High(threads) do begin
    WaitOnly(threads[i]);
    if (threads[i].FatalException is Exception) and (FProblem = '') then FProblem := Exception(threads[i].FatalException).Message;
    threads[i].Free;
  end;
  if FDone > 0 then FScale := made / FDone else FScale := 0;
end;

function CutTo(const all: TRowPlanes; skip, width, height: integer; deep: boolean): TRowPlanes;
var
  y: integer;
begin
  Result.Buckets := nil;
  Result.Depths := nil;
  Result.Layers.Clear;
  SetLength(Result.Buckets, height);
  for y := 0 to height - 1 do Result.Buckets[y] := Copy(all.Buckets[skip + y], skip, width);
  if not deep or (all.Depths = nil) then exit;
  SetLength(Result.Depths, height);
  for y := 0 to height - 1 do Result.Depths[y] := Copy(all.Depths[skip + y], skip, width);
end;

// the area as these settings make it: pixels before the gamma
function TNoiseTuner.Reduce(area: TTuneArea; const noise: TNoiseSettings; maker: TObject): TNoisePixels;
var
  own: TRowPlanes;
  guide: TDepthGuide;
  margin, width, height: integer;
  developer: TImageMaker;
begin
  margin := Min(noise.Margin(FOversample), FReach * FOversample);
  width := area.Zone.Width * FOversample + 2 * margin + MAX_FILTER_WIDTH;
  height := area.Zone.Height * FOversample + 2 * margin + MAX_FILTER_WIDTH;
  own := CutTo(area.Points, FReach * FOversample - margin, width, height, noise.InDepth);
  guide := NoDepths;
  if noise.InDepth then guide := BuildDepths(own.Buckets, own.Depths, FOversample);
  guide.Cell := FOversample;
  if noise.Balanced then guide.Density := BuildDensity(own.Buckets, FOversample, FMiddle);
  if noise.OnBuckets then ReduceBuckets(own.Buckets, guide, width, height, noise, FOversample, 1);
  developer := TImageMaker(maker);
  developer.SetBucketData(Pointer(own.Buckets), width, height, 64, margin);
  developer.Reduced := noise.OnBuckets;
  developer.Noise := noise;
  developer.Depths := guide;
  developer.Threads := 1;
  Result := developer.FilteredPixels;
  developer.SetBucketData(nil, 0, 0, 64, 0);
end;

// from the points that fell there: what has to be foreseen, and how much it matters
procedure TNoiseTuner.PrepareArea(area: TTuneArea; const falling: TBucketArea);
var
  flame: TControlPoint;
  maker: TImageMaker;
  pixels: TNoisePixels;
  density: TDepthArray;
  own: TRowPlanes;
  x, y, i, j, size, c: integer;
  f, count, more, wanted: double;
begin
  flame := AreaFlame(FRenderer.Flame, area.Zone);
  maker := MakerFor(flame);
  try
    pixels := Reduce(area, FPilot, maker);
    size := maker.GetFilterSize;
    own := CutTo(area.Points, FReach * FOversample, area.Zone.Width * FOversample + size, area.Zone.Height * FOversample + size, false);
    density := nil;
    if FWhere in [twSparse, twDense] then density := BuildDensity(own.Buckets, FOversample, FMiddle);
    SetLength(area.Weight, area.Zone.Height, area.Zone.Width);
    SetLength(area.Likely, area.Zone.Height, area.Zone.Width);
    SetLength(area.Tint, area.Zone.Height, area.Zone.Width);
    SetLength(area.Pilot, area.Zone.Height, area.Zone.Width);
    area.Checks := nil;
    area.Doubt := nil;
    SetLength(area.Checks, area.Zone.Height, area.Zone.Width);
    SetLength(area.Doubt, area.Zone.Height, area.Zone.Width);
    for y := 0 to area.Zone.Height - 1 do
      for x := 0 to area.Zone.Width - 1 do begin
        for i := 0 to size - 1 do
          for j := 0 to size - 1 do begin
            f := maker.FilterAt(i, j) * FScale;
            with falling.Buckets[y * FOversample + i][x * FOversample + j] do begin
              area.Checks[y][x][0] := area.Checks[y][x][0] + f * Red;
              area.Checks[y][x][1] := area.Checks[y][x][1] + f * Green;
              area.Checks[y][x][2] := area.Checks[y][x][2] + f * Blue;
              area.Checks[y][x][3] := area.Checks[y][x][3] + f * Count;
              area.Doubt[y][x] := area.Doubt[y][x] + Sqr(f) * Count;
            end;
          end;
        count := maker.CountOf(pixels[y][x][3]);
        more := maker.Shown(maker.OpacityOf(count + 1));
        for c := 0 to 2 do
          if pixels[y][x][3] > 0 then area.Pilot[y][x][c] := pixels[y][x][c] / pixels[y][x][3] * flame.White_level;
        wanted := 1;
        if density <> nil then
          wanted := BalancedStrength(density[Min(y, High(density))][Min(x, High(density[0]))], IfThen(FWhere = twSparse, 100, -100));
        if FOutside and FZone.Contains(Point(area.Zone.Left + x, area.Zone.Top + y)) then wanted := 0;
        area.Weight[y][x] := wanted;
        area.Likely[y][x] := count;
        area.Tint[y][x] := more / (count + 1) / flame.White_level;
      end;
  finally
    maker.Free;
    flame.Free;
  end;
end;

function TNoiseTuner.ErrorOf(area: TTuneArea; const noise: TNoiseSettings): double;
var
  flame: TControlPoint;
  maker: TImageMaker;
  pixels: TNoisePixels;
  x, y, c: integer;
  count, off, tone, color, likely, slope, less, more, spread: double;
  wide, doubt: array of double;
begin
  Result := 0;
  flame := AreaFlame(FRenderer.Flame, area.Zone);
  maker := MakerFor(flame);
  try
    pixels := Reduce(area, noise, maker);
    SetLength(wide, area.Zone.Width div BLOCK + 1);
    SetLength(doubt, Length(wide));
    // near pixels have points in common, through the filter: their doubts go together
    spread := 0;
    for y := 0 to maker.GetFilterSize - 1 do
      for x := 0 to maker.GetFilterSize - 1 do spread := spread + Sqr(maker.FilterAt(y, x));
    spread := 1 / (spread * Sqr(FOversample));
    for y := 0 to area.Zone.Height - 1 do begin
      for x := 0 to area.Zone.Width - 1 do begin
        count := maker.CountOf(pixels[y][x][3]);
        // What is seen of the difference. The curve of the light is far from being a line where the points are few, then
        // its slope is that between the two values, and the noise of the points used to check has to be taken away
        likely := area.Likely[y][x];
        less := Max(likely, FEW);
        more := Max(count, FEW);
        if Abs(more - less) < 0.01 * less then more := less * 1.01;
        slope := (maker.Shown(maker.OpacityOf(more)) - maker.Shown(maker.OpacityOf(less))) / (more - less);
        off := Sqr(count - area.Checks[y][x][3]) - area.Doubt[y][x];
        tone := 0;
        for c := 0 to 2 do begin
          // the colour that is left after the light: the same mean colour is not an error
          if pixels[y][x][3] > 0 then color := count * pixels[y][x][c] / pixels[y][x][3] * flame.White_level else color := 0;
          tone := tone + Sqr((color - area.Pilot[y][x][c] * count) - (area.Checks[y][x][c] - area.Pilot[y][x][c] * area.Checks[y][x][3]));
        end;
        Result := Result + area.Weight[y][x] * (off * Sqr(slope) + Sqr(area.Tint[y][x]) * tone / 3);
        // the same in small squares: spots are seen more than the grain, which is lost in the mean
        slope := slope * Sqrt(area.Weight[y][x]);
        wide[x div BLOCK] := wide[x div BLOCK] + slope * (count - area.Checks[y][x][3]);
        doubt[x div BLOCK] := doubt[x div BLOCK] + Sqr(slope) * area.Doubt[y][x];
      end;
      if ((y + 1) mod BLOCK > 0) and (y < area.Zone.Height - 1) then continue;
      for x := 0 to High(wide) do Result := Result + EVEN * (Sqr(wide[x]) / Sqr(BLOCK) - doubt[x] * spread / Sqr(BLOCK));
      FillChar(wide[0], Length(wide) * SizeOf(double), 0);
      FillChar(doubt[0], Length(doubt) * SizeOf(double), 0);
    end;
  finally
    maker.Free;
    flame.Free;
  end;
end;

procedure TTuneThread.Execute;
var
  i: integer;
begin
  try
    repeat
      i := InterlockedIncrement(Tuner.FStarted) - 1;
      if (i > High(Tuner.FAreas)) or Tuner.Stopped then exit;
      if Tuner.FFound = nil then Tuner.PrepareArea(Tuner.FAreas[i], Tuner.FFalling[i])
      else if not Tuner.FHalf or not Odd(i) then Tuner.FFound[i] := Tuner.ErrorOf(Tuner.FAreas[i], Tuner.FTrying);
    until false;
  except
    on E: Exception do Tuner.FProblem := E.ClassName + ': ' + E.Message;
  end;
end;

procedure RunAll(tuner: TNoiseTuner);
var
  threads: array of TTuneThread;
  i: integer;
begin
  tuner.FStarted := 0;
  SetLength(threads, Min(tuner.FThreads, Length(tuner.FAreas)));
  for i := 0 to High(threads) do begin
    threads[i] := TTuneThread.Create(true);
    threads[i].Tuner := tuner;
    threads[i].Start;
  end;
  for i := 0 to High(threads) do begin
    WaitOnly(threads[i]);
    threads[i].Free;
  end;
end;

function TNoiseTuner.AreaCount: integer;
begin
  Result := Length(FAreas);
end;

function TNoiseTuner.Error(const noise: TNoiseSettings): double;
var
  i: integer;
begin
  FTrying := noise;
  FTrying.Zone := Default(TNoiseZone);      // the areas are inside it
  FTrying.Limit;
  FTrying.Fit(FReach);
  FFound := nil;
  SetLength(FFound, Length(FAreas));
  RunAll(self);
  Result := 0;
  for i := 0 to High(FFound) do Result := Result + FFound[i];
  inc(FTried);
end;

function TNoiseTuner.Prepare: boolean;
var
  i, x, y, size: integer;
  points: double;
begin
  FBegin := GetTickCount64;
  FMiddle := FRenderer.MiddlePoints;
  FReach := REACH;
  if FRenderer.FirstBucket > 0 then FReach := Min(REACH, FRenderer.FirstBucket div FOversample);
  ChooseAreas;
  if Length(FAreas) = 0 then exit(false);
  CalculateChecks;
  if Stopped or (FProblem <> '') or (FScale = 0) then exit(false);
  points := 0;
  FDeep := false;
  for i := 0 to High(FAreas) do begin
    size := 2 * FReach * FOversample + MAX_FILTER_WIDTH;
    FAreas[i].Points := FRenderer.CopyArea(FRenderer.FirstBucket + (FAreas[i].Zone.Left - FReach) * FOversample,
      FRenderer.FirstBucket + (FAreas[i].Zone.Top - FReach) * FOversample, FAreas[i].Zone.Width * FOversample + size, FAreas[i].Zone.Height * FOversample + size);
    FDeep := FAreas[i].Points.Depths <> nil;
    for y := 0 to High(FFalling[i].Buckets) do
      for x := 0 to High(FFalling[i].Buckets[y]) do points := points + FFalling[i].Buckets[y][x].Count;
  end;
  if points < LEAST_POINTS then exit(false);
  FPilot := DefaultNoise;
  FPilot.Method := nmAdaptive;
  FFound := nil;
  RunAll(self);
  Result := not Stopped and (FProblem = '');
end;

// What is good for the parts that matter may be too much, or too little, for the others: they have less points, or less
// noise. They are measured on areas of their own
procedure TNoiseTuner.ChooseRest(var noise: TNoiseSettings);
var
  i, value, best: integer;
  own, least: double;
  t: TNoiseSettings;
begin
  noise.Rest := 0;
  if (FWhere <> twZone) or not noise.Active or Stopped then exit;
  for i := 0 to High(FAreas) do FAreas[i].Free;
  FAreas := nil;
  FOutside := true;
  try
    // nothing around the zone, or nothing to say about it
    if not Prepare then exit;
    FHalf := false;
    t := noise;
    t.Amount := 0;
    least := Error(t);
    best := 0;
    for value in TArray<integer>.Create(15, 30, 45, 60, MOST_REST) do begin
      if Stopped or (FProblem <> '') then exit;
      t := noise.Applied;
      t.Amount := Round(t.Amount * value / 100);
      own := Error(t);
      if own >= least * 0.9995 then continue;
      least := own;
      best := value;
    end;
    noise.Rest := best;
  finally
    FOutside := false;
  end;
end;

function TNoiseTuner.RunAmount(var noise: TNoiseSettings): boolean;
const
  AMOUNTS: array[0..11] of integer = (0, 10, 20, 35, 50, 65, 80, 100, 125, 150, 175, USUAL_AMOUNT);
  USUAL = 7;
var
  errors: array[0..High(AMOUNTS)] of double;
  best: TNoiseSettings;
  i, at, way, value, before: integer;
  least, own: double;

  function ErrorAt(k: integer): double;
  var
    t: TNoiseSettings;
  begin
    if errors[k] < 0 then begin
      t := best;
      t.Amount := AMOUNTS[k];
      errors[k] := Error(t);
      Advance(0.3 + 0.6 * (1 - Exp(-FTried / 5)));
    end;
    Result := errors[k];
  end;

begin
  Result := false;
  best := noise;
  best.Amount := 100;
  if not best.Active or not Prepare then exit;
  FHalf := false;
  // the parts that matter less: the density decides which they are
  if (FWhere = twSparse) and (best.Balance <= 0) then best.Balance := 50;
  if (FWhere = twDense) and (best.Balance >= 0) then best.Balance := -50;
  for i := 0 to High(errors) do errors[i] := -1;
  at := USUAL;
  // the curve can have more than one valley, because the values are whole numbers: one step more is always tried
  for way := 0 to 1 do begin
    i := USUAL;
    value := 0;
    repeat
      if way = 0 then inc(i) else dec(i);
      if (i < 0) or (i > High(AMOUNTS)) or Stopped or (FProblem <> '') then break;
      best.Amount := AMOUNTS[i];
      if best.Margin(1) > FReach then break;
      if ErrorAt(i) < ErrorAt(at) * 0.9995 then begin
        at := i;
        value := 0;
      end
      else inc(value);
    until value = 2;
  end;
  best.Amount := AMOUNTS[at];
  if (FWhere in [twSparse, twDense]) and not Stopped and (FProblem = '') and (at > 0) then begin
    least := ErrorAt(at);
    for value in TArray<integer>.Create(25, 100) do begin
      if Stopped then exit;
      before := best.Balance;
      best.Balance := value * IfThen(FWhere = twSparse, 1, -1);
      own := Error(best);
      if own < least * 0.9995 then least := own
      else best.Balance := before;
    end;
  end;
  if Stopped or (FProblem <> '') then exit;
  ChooseRest(best);
  if Stopped or (FProblem <> '') then exit;
  noise := best;
  Advance(1);
  Result := true;
end;

function TNoiseTuner.Run(var noise: TNoiseSettings): boolean;
const
  STEPS_OF: array[TNoiseParam, 0..7] of integer = (
    (3, 5, 9, 16, 30, 55, 100, 200),       // points
    (1, 2, 3, 5, 8, 11, 15, 15),           // spread
    (0, 3, 6, 10, 15, 20, 25, 30),         // minimum
    (0, 15, 30, 45, 60, 75, 90, 100),      // uniformity
    (5, 12, 25, 37, 50, 65, 80, 100),      // strength
    (1, 2, 3, 4, 5, 6, 8, 10),             // radius
    (1, 2, 2, 2, 2, 2, 2, 2),              // patch
    (15, 25, 35, 50, 75, 110, 150, 200),   // falloff
    (0, 2, 5, 9, 15, 25, 40, 70));         // threshold
  ALMOST = 1.03;
  UNEVEN = 0.1;
  WORTH = 0.97;
  BETTER = 0.9995;                         // the simplest, when they are the same
var
  best, try_: TNoiseSettings;
  bestError, own, none: double;
  tries, value, k: integer;
  begun: double;
  methods: array[TNoiseMethod] of double;
  m, second: TNoiseMethod;
  first: TNoiseSettings;
  good: array[0..1] of TNoiseSettings;

  function Attempt(const settings: TNoiseSettings; var kept: TNoiseSettings; var keptError: double): boolean;
  var
    e: double;
  begin
    if Stopped or (FProblem <> '') then exit(false);
    e := Error(settings);
    inc(tries);
    Advance(0.3 + 0.7 * (1 - Exp(-tries / 35)));
    Result := e < keptError * BETTER;
    if not Result then exit;
    kept := settings;
    keptError := e;
  end;

  procedure Walk(var kept: TNoiseSettings; var keptError: double; p: TNoiseParam);
  var
    i, at, way, value: integer;
    t: TNoiseSettings;
    moved: boolean;
  begin
    if not kept.Has(p) then exit;
    at := 0;
    for i := 1 to 7 do
      if Abs(STEPS_OF[p, i] - kept.Params[p]) < Abs(STEPS_OF[p, at] - kept.Params[p]) then at := i;
    for way := 0 to 1 do begin
      i := at;
      moved := false;
      repeat
        if way = 0 then inc(i) else dec(i);
        if (i < 0) or (i > 7) then break;
        value := STEPS_OF[p, i];
        if (value = kept.Params[p]) or (value > NoiseRanges[kept.Method, p].High) or (value < NoiseRanges[kept.Method, p].Low) then break;
        t := kept;
        t.Params[p] := value;
        if t.Margin(1) > FReach then break;
        if not Attempt(t, kept, keptError) then break;
        moved := true;
      until false;
      if moved then break;
    end;
  end;

  procedure Refine(var kept: TNoiseSettings; var keptError: double);
  var
    p: TNoiseParam;
  begin
    for p in [npStrength, npPoints, npUniform, npSpread, npRadius, npMinimum, npThreshold, npPatch, npFalloff] do Walk(kept, keptError, p);
  end;

begin
  Result := false;
  if not Prepare then exit;
  tries := 0;
  best := noise;
  best.Reset;
  best.Detail := 0;
  // where the noise has to go away: the rest of the picture must stay as it is
  best.Balance := 0;
  if FWhere = twSparse then best.Balance := 50
  else if FWhere = twDense then best.Balance := -50;
  first := best;
  best.Method := nmNone;
  FHalf := Length(FAreas) > 2;
  none := Error(best);
  bestError := none;
  for m := Succ(nmNone) to High(TNoiseMethod) do begin
    try_ := first;
    try_.Method := m;
    try_.Reset;
    try_.Balance := first.Balance;
    if Stopped then exit;
    methods[m] := Error(try_);
    inc(tries);
  end;
  // the two that begin better; the second one only if it is not much worse
  begun := 0;
  for k := 0 to 1 do begin
    good[k] := best;
    second := nmNone;
    for m := Succ(nmNone) to High(TNoiseMethod) do
      if (methods[m] < 1e300) and ((second = nmNone) or (methods[m] < methods[second])) then second := m;
    if second = nmNone then continue;
    if k = 0 then begun := methods[second]
    else if methods[second] > 1.25 * begun then continue;
    try_ := first;
    try_.Method := second;
    try_.Reset;
    try_.Balance := first.Balance;
    own := methods[second];
    methods[second] := 1e301;
    Refine(try_, own);
    good[k] := try_;
    if own < bestError * BETTER then begin
      best := try_;
      bestError := own;
    end;
  end;
  // now with all the areas
  FHalf := false;
  if (best.Method <> nmNone) and not Stopped then begin
    // nearer to the real picture than the first idea of it; one with some grain left would take its own side
    for k := 1 downto 0 do
      if good[k].Method in [nmAdaptive, nmAdaptiveNonLocal] then FPilot := good[k];
    FPilot.Zone := Default(TNoiseZone);
    FPilot.Fit(FReach);
    FFound := nil;
    RunAll(self);
  end;
  FFalling := nil;
  try_ := first;
  try_.Method := nmNone;
  none := Error(try_);
  best := try_;
  bestError := none;
  // only the one that is chosen will be improved: when they are near, it is the one that makes the background even
  begun := 1e300;
  for k := 0 to 1 do
    if (good[k].Method <> nmNone) and not Stopped and (FProblem = '') then begin
      own := Error(good[k]);
      inc(tries);
      value := Ord(not good[k].Has(npUniform));
      if (own * (1 + UNEVEN * value) >= begun) or (own >= none * BETTER) then continue;
      begun := own * (1 + UNEVEN * value);
      best := good[k];
      bestError := own;
    end;
  if best.Method <> nmNone then begin
    Refine(best, bestError);
    if FWhere = twSparse then begin
      try_ := best; try_.Balance := 100; Attempt(try_, best, bestError);
      try_ := best; try_.Balance := 25; Attempt(try_, best, bestError);
    end
    else if FWhere = twDense then begin
      try_ := best; try_.Balance := -100; Attempt(try_, best, bestError);
      try_ := best; try_.Balance := -25; Attempt(try_, best, bestError);
    end
    else begin
      try_ := best; try_.Balance := 30;
      if Attempt(try_, best, bestError) then begin try_.Balance := 70; Attempt(try_, best, bestError); end
      else begin
        try_.Balance := -30;
        if Attempt(try_, best, bestError) then begin try_.Balance := -70; Attempt(try_, best, bestError); end;
      end;
    end;
    if FDeep then begin
      try_ := best;
      try_.Space := nsDepth;
      for k := 0 to 2 do begin
        try_.Tolerance := 5 * (1 shl k);
        Attempt(try_, best, bestError);
      end;
    end;
    // more points may be good now
    Walk(best, bestError, npStrength);
    Walk(best, bestError, npPoints);
  end;
  // the spots of an empty background are seen more than these errors say: among settings that are worth almost the same,
  // the most even one
  if best.Has(npUniform) then
    for value in TArray<integer>.Create(100, 80, 60, 40) do begin
      if (value <= best.Params[npUniform]) or Stopped then break;
      try_ := best;
      try_.Params[npUniform] := value;
      if try_.Margin(1) > FReach then continue;
      own := Error(try_);
      if own > bestError * ALMOST then continue;
      best := try_;
      bestError := own;
      break;
    end;
  try_ := best; try_.Speckles := 40;
  if Attempt(try_, best, bestError) then begin try_.Speckles := 80; Attempt(try_, best, bestError); end;
  // the small spots of another colour
  if best.Method <> nmNone then
    for value in TArray<integer>.Create(3, 6) do begin
      try_ := best;
      try_.Spots := 60;
      try_.SpotSize := value;
      Attempt(try_, best, bestError);
    end;
  // part of the original, if it is worth it
  if best.Method <> nmNone then begin
    try_ := best;
    try_.Detail := 12;
    if Attempt(try_, best, bestError) then begin try_.Detail := 25; Attempt(try_, best, bestError); end;
  end;
  if Stopped or (FProblem <> '') then exit;
  // it has to be worth it: a picture that is almost clean stays as it is
  if bestError > none * WORTH then begin
    best := first;
    best.Method := nmNone;
  end;
  ChooseRest(best);
  if Stopped or (FProblem <> '') then exit;
  noise := best;
  Advance(1);
  Result := true;
end;

end.
