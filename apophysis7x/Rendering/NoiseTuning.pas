{ Automatic choice of the noise reduction, for a flame and for the part of it where the noise has to go away.

  Nobody knows the picture without noise, but other points of the same flame can say how far from it a result is. Some
  more points are calculated; when they are too few a part of those of the render, drawn by lot, goes with them. The
  others are reduced with each of the settings, and the result is compared with the points that it has never seen: noise
  that was left, or details that were erased, make it farther from them in the same way. They have a noise of their own,
  that is known and is subtracted. The distance is that of the colours as they are seen, with the gamma and the
  background, and only where the user wants. It is done on some areas of the picture, those where the noise can be seen
  most.

  Who wants a given part of the noise removed says how much: it is measured. Two pictures are drawn by lot from a smooth
  one: whatever is different between them is noise, before and after the reduction. The settings are then the nearest
  among those that do not spoil the picture: what was asked never wins over the error.

  A setting for the whole picture is a bargain between places that want different things, and the bright ones, where an
  error is larger, always win. So the places are told apart, by how many points there are and by how much there is to
  see: nine kinds. Each trial says how good it is for each of them; a kind that is worth it receives a layer of its own.

  How much of it is wanted can be chosen alone, with the method and the values that the user has given. Where only a
  part of the picture matters, the rest is looked at on its own, and always receives less. }
unit NoiseTuning;

{$mode delphi}{$H+}{$modeswitch nestedprocvars}

interface

uses
  Types, Classes, SysUtils, SyncObjs, ControlPoint, RenderingCommon, RenderingInterface, NoiseReduction, CounterPacker, FastRandom;

type
  TTuneWhere = (twWhole, twSparse, twDense, twZone);

const
  TuneWhereNames: array[TTuneWhere] of string = ('whole', 'sparse', 'dense', 'zone');

const
  // the kinds of place: three densities, three amounts of shapes. Levels from 0 to 100
  CASES = 9;
  CASE_EDGES: array[0..1, 0..3] of integer = ((0, 30, 60, 100), (0, 30, 50, 100));     // density, shapes

type
  TCaseNumbers = array[0..CASES - 1] of double;

  TTuneArea = class
    Zone: TRect;               // pixels
    Points: TRowPlanes;        // of the render, with those around the area
    Weight: array of array of single;                  // how much each pixel counts
    // red, green, blue and number of the points: those of the render that are not with the others, and two pictures drawn
    // by lot from a smooth one
    Drawn: array of array of array[0..2, 0..3] of single;
    Truth: TNoisePixels;                               // what the other points say that should be seen
    Doubt: TCaseNumbers;                               // how far it is, by itself, from the picture without noise
    Kind: array of array of byte;                      // which of the cases each pixel is
    Pixels: TCaseNumbers;                              // how many of each
  end;

  TTuneTask = (ttPrepare, ttError, ttNoise);

  TImprove = procedure(var kept: TNoiseSettings; var keptError: double) is nested;

  TAreaErrors = array of TCaseNumbers;

  TNoiseTuner = class
  private
    FTask: TTuneTask;
    FNoiseThere, FNoiseLeft: double;    // in the picture as it is, and with the last settings
    FLeft: array of TCaseNumbers;
    FRemoved: double;
    FRenderer: TBaseRenderer;
    FWhere: TTuneWhere;
    FZone: TRect;
    FThreads, FReach, FRing, FOversample: integer;
    FMiddle, FScale: double;
    FNoiseKnown: boolean;          // FNoiseLeft is that of the last trial
    FAreas: array of TTuneArea;
    FFalling: array[0..1] of TBucketAreas;    // one batch in the first, one in the second
    FTurn: longint;
    FLock: TCriticalSection;
    FStarted, FDone, FTried: longint;
    FPart: double;                 // progress: it never goes back
    FOutside: boolean;             // only what is out of the zone
    FHalf: boolean;                // one area out of two: enough to begin with
    FPaused, FDeep: boolean;
    FProblem: string;
    FTrying: TNoiseSettings;
    FShown, FBest: TNoiseSettings;  // for who looks at it from another thread: the last trial, and the best one until now
    FHasBest: boolean;
    FBestPart, FBestError: double;
    FFrom: TNoiseSettings;         // what the trial changes
    FErrorThere, FLastError: double;
    FErrorLeft: double;
    FFound: TAreaErrors;
    FShare: TCaseNumbers;          // of the picture, for each case
    FFactor: array[boolean] of TCaseNumbers;      // how much an error in each of them counts, with half of the areas and with all
    FFactorKnown: array[boolean] of boolean;
    FCaseThere: TCaseNumbers;      // error of each one without any reduction, with all the areas
    FCase: integer;                // only this one matters; -1: all of them
    FBelow: TNoiseSettings;        // the layers that were chosen until now, while the one of a case is looked for
    FKnown: array of record        // the trials that were made with these areas: the search comes back to some of them
      Noise: TNoiseSettings;
      Half: boolean;
      Only: integer;               // it was looked at only where this case is
      Parts: TAreaErrors;
    end;
    FUsed: array of boolean;       // the areas that are looked at for that case
    FUsedThere: double;            // and its error in them without any reduction
    FBegin: QWord;
    procedure ChooseAreas;
    procedure CalculateChecks;
    procedure PrepareArea(area: TTuneArea; const first, second: TBucketArea);
    procedure AddBatch(const points: TPointsArray; var work: TPointWork; var chance: TRandomState);
    function Developed(area: TTuneArea; const points: TBucketArray; const noise: TNoiseSettings; const guide: TDepthGuide; margin: integer): TNoisePixels;
    procedure DrawPoints(area: TTuneArea; const first, second: TBucketArea);
    function Seen(area: TTuneArea; const noise: TNoiseSettings; lot: integer): TNoisePixels;
    procedure Compare(area: TTuneArea; const noise: TNoiseSettings; out wrong: TCaseNumbers);
    procedure CompareLots(area: TTuneArea; const noise: TNoiseSettings; out left_: TCaseNumbers);
    procedure WeighCases;
    function Together(const errors: TCaseNumbers): double;
    function SumOf(const parts: TAreaErrors): TCaseNumbers;
    procedure ShowCase(k: integer);
    function ErrorsOf(const noise: TNoiseSettings): TCaseNumbers;
    function WithLayer(const own: TNoiseSettings): TNoiseSettings;
    procedure ChooseLayers(var noise: TNoiseSettings; const improve: TImprove);
    procedure MeasureNoise(const noise: TNoiseSettings);
    function Fitted(const noise: TNoiseSettings): TNoiseSettings;
    function Better(own, than: double): boolean;
    function Score(const noise: TNoiseSettings; none: double): double;
    procedure Advance(part: double);
    procedure Show(const noise: TNoiseSettings);
    procedure ShowChange(const noise, from: TNoiseSettings);
    procedure Keep(const noise: TNoiseSettings);
    procedure ChooseRest(var noise: TNoiseSettings);
    procedure ReachGoal(var noise: TNoiseSettings);
  public
    OnProgress: procedure(prog: double) of object;     // the thread that called Run
    Stopped: boolean;                                  // any thread can ask it
    Goal: integer;                                     // noise to remove, %; 0: as much as it is good
    KeepMethod: boolean;                               // only the values of the one that was given
    // The renderer has finished, and kept its counters
    constructor Create(renderer: TBaseRenderer; where: TTuneWhere; const zone: TNoiseZone; threads: integer);
    destructor Destroy; override;
    // The zone stays as it is in "noise". False if it was stopped, or if there are not enough points to say something
    function Run(var noise: TNoiseSettings): boolean;
    // Only the amount, and how much less it is where it matters less: the method and its values stay
    function RunAmount(var noise: TNoiseSettings): boolean;
    // how far it is from the picture without noise: the lower the better. After Prepare
    function Error(const noise: TNoiseSettings): double;
    function Prepare: boolean;
    // part of the noise that these settings remove, 0 to 1; below 0 if there is none
    function RemovedBy(const noise: TNoiseSettings): double;
    property Removed: double read FRemoved;            // by what was chosen
    // how far it still is from the picture without noise: what is left of the grain and the details that were lost.
    // 1 is the picture as it was
    property ErrorLeft: double read FErrorLeft;
    property Tried: longint read FTried;
    // From any thread, while it works. False if there is nothing yet
    function Trial(out noise, from: TNoiseSettings): boolean;
    function BestSoFar(out noise: TNoiseSettings; out removed, wrong: double): boolean;
    function AreaCount: integer;
    function AreaZone(index: integer): TRect;         // pixels of the picture
    property Problem: string read FProblem;
  end;

function TuneWhereFromName(const s: string; out where: TTuneWhere): boolean;

implementation

uses
  Math, ImageMaker, BucketFillerThread, WinCompat;

const
  SIDE = 96;             // of an area, pixels
  NOISY_AREAS = 4;       // where the noise is seen
  DETAILED_AREAS = 2;    // where there are small things to keep
  CASE_AREAS = 6;        // at most, for the kinds of place that are in none of those
  LEAST_SHARE = 0.02;    // of the picture, to have a say
  LEAST_PIXELS = 1200;   // in the areas
  CASE_PART = 0.8;       // of the pixels of a kind of place that are in the areas: enough to choose for it
  CASE_PIXELS = 12000;
  UNSEEN_NOISE = 0.5;    // of the 255 steps of a colour: below it nobody sees the difference
  LAYER_WORTH = 0.02;    // of the error without any reduction, squared, that a layer has to take away
  LAYER_MATTERS = 0.002; // of the error of the whole picture: an almost empty place says something else at each trial
  MOST_REST = 75;        // %, out of the zone: it is what matters less
  WHOLE = 60000;         // pixels of a picture that is used as it is
  REACH = MAX_NOISE_MARGIN;       // pixels around them
  CHECK_TIME = 4000;     // ms
  LONG_CHECK = 20000;
  ENOUGH_CHECKS = 0.3;   // times the points of the render
  PLENTY = 4;            // times the points of the render: the others alone show the picture
  STEP = 0.1;            // of the way to the other points, to see which way the colours go
  RING = 24;             // pixels around an area where the other points are kept too
  MOST_CHECKS = 50;      // times the points of the render
  UNSEEN = 0.05;         // how much the opacity counts, where it does not change the colour
  CHANNELS: array[0..3] of double = (1 / 3, 1 / 3, 1 / 3, UNSEEN);
  LEAST_POINTS = 200;    // in the areas, to say something
  FAR_FROM_GOAL = 1;     // how much worse it is to miss what was asked, by the square of the difference
  SPOILED = 10;          // the same, for a picture farther from the good one than it was
  MOST_LOSS = 1.3;       // error that can be accepted to remove as much as was asked, compared with the best one
  NEAR_GOAL = 0.01;
  MOST_GOAL = 99;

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
  FShown := DefaultNoise;
  FBest := DefaultNoise;
  FFrom := DefaultNoise;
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

function KindOf(const density, shapes: TDepthArray; x, y: integer): integer;

  function Third(way: integer; const from: TDepthArray; usual: double): integer;
  var
    level: double;
  begin
    level := usual;
    if from <> nil then level := PlaceLevel(from[Min(y, High(from))][Min(x, High(from[0]))]);
    Result := Ord(level >= CASE_EDGES[way, 1]) + Ord(level >= CASE_EDGES[way, 2]);
  end;

begin
  Result := Third(0, density, 50) * 3 + Third(1, shapes, 0);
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
  TSide = array[0..SIDE - 1] of double;
  TCell = record
    zone: TRect;
    worth: double;       // how much its noise is seen
    detail: double;      // how much of it is small things, not noise
    kinds: TCaseNumbers; // pixels of each case
  end;
var
  cells: array of TCell;
  t: TCell;
  flame, own: TControlPoint;
  maker: TImageMaker;
  bounds: TRect;
  x, y, i, j, k, n, columns, rows, first: integer;
  row: TRowPlanes;
  count, density, worth, slope, all: double;
  thick, shapes: TDepthArray;
  have: TCaseNumbers;

  // a row of pixels: their points, their light, and what one point more would change
  procedure Lit(const buckets: TBucketArray; top, left: integer; out points, light, slope: TSide);
  var
    x, i, j: integer;
  begin
    for x := 0 to SIDE - 1 do begin
      points[x] := 0;
      for i := 0 to FOversample - 1 do
        for j := 0 to FOversample - 1 do points[x] := points[x] + buckets[top * FOversample + i][(left + x) * FOversample + j].Count;
      light[x] := maker.Shown(maker.OpacityOf(points[x] / Sqr(FOversample)));
      slope[x] := maker.Shown(maker.OpacityOf((points[x] + 1) / Sqr(FOversample))) - light[x];
    end;
  end;

  // the differences between neighbours that the noise does not explain
  function DetailOf(const buckets: TBucketArray; left: integer): double;
  var
    x, y: integer;
    points, light, slope, morePoints, below, moreSlope: TSide;

    // of a and b points the noise alone would make a square of a + b, whether there is a difference here or not
    procedure Add(a, b, step, slope: double);
    begin
      if a <> b then slope := step / (a - b);
      Result := Result + Sqr(slope) * (Sqr(a - b) - a - b);
    end;

  begin
    Result := 0;
    y := 0;
    while y < SIDE - 1 do begin
      Lit(buckets, y, left, points, light, slope);
      Lit(buckets, y + 1, left, morePoints, below, moreSlope);
      for x := 0 to SIDE - 2 do begin
        Add(points[x], points[x + 1], light[x] - light[x + 1], slope[x]);
        Add(points[x], morePoints[x], light[x] - below[x], slope[x]);
      end;
      inc(y, 3);
    end;
  end;

  procedure Take(const zone: TRect);
  var
    a: TTuneArea;
  begin
    a := TTuneArea.Create;
    a.Zone := zone;
    SetLength(FAreas, Length(FAreas) + 1);
    FAreas[High(FAreas)] := a;
  end;

  function Taken(const zone: TRect): boolean;
  var
    a: TTuneArea;
  begin
    for a in FAreas do
      if a.Zone = zone then exit(true);
    Result := false;
  end;

begin
  FShare := Default(TCaseNumbers);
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
      thick := BuildDensity(row.Buckets, FOversample, FMiddle);
      shapes := BuildShapes(row.Buckets, FOversample);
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
        cells[n].detail := DetailOf(row.Buckets, cells[n].zone.Left);
        if FOutside and FZone.Contains(cells[n].zone.CenterPoint) then begin
          worth := 0;
          cells[n].detail := 0;
        end
        else
          for i := 0 to SIDE - 1 do
            for j := 0 to SIDE - 1 do begin
              k := KindOf(thick, shapes, cells[n].zone.Left + j, i);
              cells[n].kinds[k] := cells[n].kinds[k] + 1;
            end;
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
  // The worst ones, some of the others, and those with most detail: a setting that is good for the noise can ruin the
  // small things of a part that has none. The first half of the search has one of each
  first := -1;
  for i := 0 to NOISY_AREAS - 1 do begin
    if i = NOISY_AREAS div 2 then
      for y := 1 to DETAILED_AREAS do begin
        x := -1;
        for j := 0 to n - 1 do
          if not Taken(cells[j].zone) and (cells[j].detail > 0) and ((x < 0) or (cells[j].detail > cells[x].detail)) then x := j;
        if x >= 0 then Take(cells[x].zone);
      end;
    j := Max(first + 1, Round(Sqr(i / (NOISY_AREAS - 1)) * 0.9 * (n - 1)));
    while (j < n) and Taken(cells[j].zone) do inc(j);
    if j >= n then break;
    first := j;
    Take(cells[j].zone);
  end;
  // every kind of place that the picture has must be in some of them
  all := 0;
  have := Default(TCaseNumbers);
  for j := 0 to High(cells) do
    for k := 0 to CASES - 1 do begin
      all := all + cells[j].kinds[k];
      FShare[k] := FShare[k] + cells[j].kinds[k];
      if Taken(cells[j].zone) then have[k] := have[k] + cells[j].kinds[k];
    end;
  if all = 0 then exit;
  for k := 0 to CASES - 1 do FShare[k] := FShare[k] / all;
  for i := 1 to CASE_AREAS do begin
    // the largest one that is missing
    y := -1;
    for k := 0 to CASES - 1 do
      if (FShare[k] >= LEAST_SHARE) and (have[k] < 2 * LEAST_PIXELS) and ((y < 0) or (FShare[k] > FShare[y])) then y := k;
    if y < 0 then break;
    x := -1;
    for j := 0 to n - 1 do
      if not Taken(cells[j].zone) and (cells[j].kinds[y] > 0) and ((x < 0) or (cells[j].kinds[y] > cells[x].kinds[y])) then x := j;
    if x < 0 then begin
      have[y] := 1e9;      // there are no more
      continue;
    end;
    Take(cells[x].zone);
    for k := 0 to CASES - 1 do have[k] := have[k] + cells[x].kinds[k];
  end;
end;

procedure TNoiseTuner.AddBatch(const points: TPointsArray; var work: TPointWork; var chance: TRandomState);
begin
  FRenderer.AddToAreas(points, work, chance, FFalling[InterlockedIncrement(FTurn) and 1], FLock);
end;

// Other points of the same flame, for some seconds: more than those of the render, if they are few
procedure TNoiseTuner.CalculateChecks;
var
  i, k, running, batches: integer;
  made: double;
  threads: array of TBucketFillerThread;
  start, spent: QWord;
  enough: boolean;
begin
  for k := 0 to 1 do begin
    FFalling[k] := nil;
    SetLength(FFalling[k], Length(FAreas));
  end;
  for k := 0 to 1 do for i := 0 to High(FAreas) do
    with FFalling[k][i] do begin
      X := FRenderer.FirstBucket + (FAreas[i].Zone.Left - FRing) * FOversample;
      Y := FRenderer.FirstBucket + (FAreas[i].Zone.Top - FRing) * FOversample;
      Width := (FAreas[i].Zone.Width + 2 * FRing) * FOversample + MAX_FILTER_WIDTH;
      Height := (FAreas[i].Zone.Height + 2 * FRing) * FOversample + MAX_FILTER_WIDTH;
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
    spent := GetTickCount64 - start;
    // a slow flame has more time: few points say little
    enough := (spent > CHECK_TIME) and ((FDone >= ENOUGH_CHECKS * made) or (spent > LONG_CHECK));
  until (running = 0) or Stopped or enough;
  for i := 0 to High(threads) do threads[i].Terminate;
  for i := 0 to High(threads) do begin
    WaitOnly(threads[i]);
    if (threads[i].FatalException is Exception) and (FProblem = '') then FProblem := Exception(threads[i].FatalException).Message;
    threads[i].Free;
  end;
  if FDone > 0 then FScale := made / FDone else FScale := 0;
end;

// a part of one of the pictures: 0 is the smooth one
function CutDrawn(area: TTuneArea; lot, skip, width, height: integer; deep: boolean): TRowPlanes;
var
  x, y: integer;
begin
  Result.Buckets := nil;
  Result.Depths := nil;
  Result.Layers.Clear;
  SetLength(Result.Buckets, height, width);
  for y := 0 to height - 1 do
    for x := 0 to width - 1 do
      with Result.Buckets[y][x] do begin
        Red := area.Drawn[skip + y][skip + x][lot][0];
        Green := area.Drawn[skip + y][skip + x][lot][1];
        Blue := area.Drawn[skip + y][skip + x][lot][2];
        Count := area.Drawn[skip + y][skip + x][lot][3];
      end;
  if not deep or (area.Points.Depths = nil) then exit;
  SetLength(Result.Depths, height);
  for y := 0 to height - 1 do Result.Depths[y] := Copy(area.Points.Depths[skip + y], skip, width);
end;

// a place without points has no distance, but some may fall there now: that of the nearest one
procedure SpreadDepths(const points: TRowPlanes);
var
  far_: array of array of word;
  x, y, width, height: integer;

  procedure From(px, py: integer);
  begin
    if (px < 0) or (py < 0) or (px >= width) or (py >= height) or (far_[py][px] + 1 >= far_[y][x]) then exit;
    far_[y][x] := far_[py][px] + 1;
    points.Depths[y][x] := points.Depths[py][px];
  end;

begin
  height := Length(points.Buckets);
  width := Length(points.Buckets[0]);
  SetLength(far_, height, width);
  for y := 0 to height - 1 do
    for x := 0 to width - 1 do
      if points.Buckets[y][x].Count <= 0 then far_[y][x] := 60000;
  for y := 0 to height - 1 do
    for x := 0 to width - 1 do begin
      From(x - 1, y);
      From(x, y - 1);
    end;
  for y := height - 1 downto 0 do
    for x := width - 1 downto 0 do begin
      From(x + 1, y);
      From(x, y + 1);
    end;
end;

// how many points fall where this many are expected
function ByLot(expected: double; var chance: TRandomState): integer;
var
  least, product: double;
begin
  if expected <= 0 then exit(0);
  if expected > 40 then
    exit(Max(0, Round(expected + Sqrt(expected) * Sqrt(-2 * Ln(1 - chance.Real)) * Cos(2 * Pi * chance.Real))));
  Result := -1;
  least := Exp(-expected);
  product := 1;
  repeat
    inc(Result);
    product := product * chance.Real;
  until product <= least;
end;

procedure AddPart(var target: TBucket; const source: TBucket; part: double); inline;
begin
  target.Red := target.Red + source.Red * part;
  target.Green := target.Green + source.Green * part;
  target.Blue := target.Blue + source.Blue * part;
  target.Count := target.Count + source.Count * part;
end;

function NewBuckets(height, width: integer): TBucketArray;
begin
  Result := nil;
  SetLength(Result, height, width);
end;

// The points of the area are divided: those that the settings will reduce, and the others that judge them.
procedure TNoiseTuner.DrawPoints(area: TTuneArea; const first, second: TBucketArea);
const
  EACH = 12;       // points in a bucket whose colours are drawn one by one
var
  own, smooth: TBucketArray;
  others: array[0..1] of TBucketArray;
  seen_: array[0..2] of TNoisePixels;
  noise: TNoiseSettings;
  guide: TDepthGuide;
  chance: TRandomState;
  x, y, width, height, lot, k, c, skip, inside: integer;
  share: double;
  color: TBucket;

  // the points of the same place have different colours: that of a real one, near here
  function OneNear: TBucket;
  var
    trial, reach, px, py: integer;
  begin
    for trial := 0 to 5 do begin
      reach := FOversample shl (trial div 2);
      px := EnsureRange(x - reach + chance.Below(2 * reach + 1), 0, width - 1);
      py := EnsureRange(y - reach + chance.Below(2 * reach + 1), 0, height - 1);
      Result := area.Points.Buckets[py][px];
      if Result.Count <= 0 then continue;
      Result.Red := Result.Red / Result.Count;
      Result.Green := Result.Green / Result.Count;
      Result.Blue := Result.Blue / Result.Count;
      exit;
    end;
    Result := color;
  end;

  // the smooth picture, and a step from it to the other points
  function Stepped(const target: TBucketArray; step: double): TNoisePixels;
  var
    x, y: integer;
    work: TBucketArray;
  begin
    work := NewBuckets(area.Zone.Height * FOversample + MAX_FILTER_WIDTH, area.Zone.Width * FOversample + MAX_FILTER_WIDTH);
    for y := 0 to High(work) do
      for x := 0 to High(work[0]) do begin
        AddPart(work[y][x], smooth[skip + y][skip + x], 1 - step);
        if step > 0 then AddPart(work[y][x], target[inside + y][inside + x], step / share);
      end;
    Result := Developed(area, work, DefaultNoise, NoDepths, 0);
  end;

begin
  height := Length(area.Points.Buckets);
  width := Length(area.Points.Buckets[0]);
  skip := FReach * FOversample;
  inside := FRing * FOversample;
  chance.Seed;
  own := NewBuckets(height, width);
  // Points of the same orbit fall near each other, and their noise is more than that of points drawn one by one: only the
  // halves that were calculated apart say how much it is
  others[0] := first.Buckets;
  others[1] := second.Buckets;
  for y := 0 to height - 1 do
    for x := 0 to width - 1 do AddPart(own[y][x], area.Points.Buckets[y][x], 1);
  share := 1 / FScale / 2;      // of the points of the render, in each half

  // the smooth picture: from the points of the render only, not to agree with the others by chance
  noise := DefaultNoise;
  noise.Method := nmStatistical;
  noise.Fit(FReach);
  smooth := NewBuckets(height, width);
  for y := 0 to height - 1 do smooth[y] := Copy(own[y]);
  guide := NoDepths;
  guide.Gutter := skip + FRenderer.Gutter;
  ReduceBuckets(smooth, guide, width, height, noise, FOversample, 1);
  for y := 0 to height - 1 do
    for x := 0 to width - 1 do begin
      area.Drawn[y][x][0][0] := own[y][x].Red;
      area.Drawn[y][x][0][1] := own[y][x].Green;
      area.Drawn[y][x][0][2] := own[y][x].Blue;
      area.Drawn[y][x][0][3] := own[y][x].Count;
      with smooth[y][x] do begin
        if Count <= 0 then continue;
        color.Red := Red / Count;
        color.Green := Green / Count;
        color.Blue := Blue / Count;
        color.Count := 1;
        for lot := 1 to 2 do begin
          c := ByLot(Count, chance);
          area.Drawn[y][x][lot][3] := c;
          if c > EACH then begin
            area.Drawn[y][x][lot][0] := color.Red * c;
            area.Drawn[y][x][lot][1] := color.Green * c;
            area.Drawn[y][x][lot][2] := color.Blue * c;
          end
          else
            for k := 1 to c do
              with OneNear do begin
                area.Drawn[y][x][lot][0] := area.Drawn[y][x][lot][0] + Red;
                area.Drawn[y][x][lot][1] := area.Drawn[y][x][lot][1] + Green;
                area.Drawn[y][x][lot][2] := area.Drawn[y][x][lot][2] + Blue;
              end;
        end;
      end;
    end;
  if 2 * share >= PLENTY then begin
    // the others know more than the render: the smooth picture is theirs
    own := NewBuckets(Length(others[0]), Length(others[0][0]));
    for y := 0 to High(own) do
      for x := 0 to High(own[0]) do begin
        AddPart(own[y][x], others[0][y][x], 1);
        AddPart(own[y][x], others[1][y][x], 1);
      end;
    noise.Fit(Max(FRing, noise.Margin(1) div 2));
    guide.Gutter := inside + FRenderer.Gutter;
    ReduceBuckets(own, guide, Length(own[0]), Length(own), noise, FOversample, 1);
    for y := 0 to High(own) do
      for x := 0 to High(own[0]) do begin
        smooth[skip - inside + y][skip - inside + x] := Default(TBucket);
        AddPart(smooth[skip - inside + y][skip - inside + x], own[y][x], 1 / (2 * share));
      end;
  end;

  // What should be seen, if the other points had no noise: the colours are not proportional to the points, but near the
  // smooth picture they nearly are. The two halves say how much their own noise counts.
  seen_[0] := Stepped(nil, 0);
  seen_[1] := Stepped(others[0], STEP);
  seen_[2] := Stepped(others[1], STEP);
  area.Truth := seen_[0];
  area.Doubt := Default(TCaseNumbers);
  for y := 0 to area.Zone.Height - 1 do
    for x := 0 to area.Zone.Width - 1 do
      for k := 0 to 3 do begin
        area.Truth[y][x][k] := seen_[0][y][x][k] + ((seen_[1][y][x][k] + seen_[2][y][x][k]) / 2 - seen_[0][y][x][k]) / STEP;
        area.Doubt[area.Kind[y][x]] := area.Doubt[area.Kind[y][x]] + area.Weight[y][x] * CHANNELS[k] * Sqr((seen_[1][y][x][k] - seen_[2][y][x][k]) / (2 * STEP));
      end;
  if area.Points.Depths <> nil then SpreadDepths(area.Points);
end;

// the colours of the area on the background, and the opacity
function TNoiseTuner.Developed(area: TTuneArea; const points: TBucketArray; const noise: TNoiseSettings; const guide: TDepthGuide; margin: integer): TNoisePixels;
var
  x, y, c: integer;
  flame: TControlPoint;
  maker: TImageMaker;
  light: double;
  ground: TNoiseColor;
begin
  flame := AreaFlame(FRenderer.Flame, area.Zone);
  maker := MakerFor(flame);
  try
    maker.SetBucketData(Pointer(points), Length(points[0]), Length(points), 64, margin);
    maker.Reduced := true;          // counters that are not whole numbers
    maker.Noise := noise;
    maker.Depths := guide;
    maker.Threads := 1;
    Result := maker.FilteredPixels;
    maker.SetBucketData(nil, 0, 0, 64, 0);
    for c := 0 to 2 do
      if flame.Transparency then ground[c] := 0 else ground[c] := flame.background[c] / 255;
    for y := 0 to area.Zone.Height - 1 do
      for x := 0 to area.Zone.Width - 1 do begin
        light := maker.Shown(Result[y][x][3]);
        for c := 0 to 2 do
          if Result[y][x][3] > 0 then
            Result[y][x][c] := EnsureRange(light * Result[y][x][c] / Result[y][x][3] + (1 - light) * ground[c], 0, 1)
          else Result[y][x][c] := ground[c];
        Result[y][x][3] := light;
      end;
  finally
    maker.Free;
    flame.Free;
  end;
end;

// as these settings make them. Lot 0 is the render, 1 and 2 are those drawn by lot
function TNoiseTuner.Seen(area: TTuneArea; const noise: TNoiseSettings; lot: integer): TNoisePixels;
var
  own: TRowPlanes;
  guide: TDepthGuide;
  margin, width, height: integer;
begin
  margin := Min(noise.Margin(FOversample), FReach * FOversample);
  width := area.Zone.Width * FOversample + 2 * margin + MAX_FILTER_WIDTH;
  height := area.Zone.Height * FOversample + 2 * margin + MAX_FILTER_WIDTH;
  own := CutDrawn(area, lot, FReach * FOversample - margin, width, height, noise.InDepth);
  guide := NoDepths;
  if noise.InDepth then guide := BuildDepths(own.Buckets, own.Depths, FOversample);
  guide.Cell := FOversample;
  guide.Gutter := margin + FRenderer.Gutter;
  if noise.ByDensity then guide.Density := BuildDensity(own.Buckets, FOversample, FMiddle);
  if noise.Layered then guide.Shapes := BuildShapes(own.Buckets, FOversample);
  if noise.OnBuckets then ReduceBuckets(own.Buckets, guide, width, height, noise, FOversample, 1);
  Result := Developed(area, own.Buckets, noise, guide, margin);
end;

// where the noise has to go away
procedure TNoiseTuner.PrepareArea(area: TTuneArea; const first, second: TBucketArea);
var
  density, shapes: TDepthArray;
  own: TBucketArray;
  x, y, skip: integer;
  wanted: double;
begin
  density := nil;
  if FWhere in [twSparse, twDense] then begin
    skip := FReach * FOversample;
    SetLength(own, area.Zone.Height * FOversample);
    for y := 0 to High(own) do own[y] := Copy(area.Points.Buckets[skip + y], skip, area.Zone.Width * FOversample);
    density := BuildDensity(own, FOversample, FMiddle);
  end;
  SetLength(area.Weight, area.Zone.Height, area.Zone.Width);
  for y := 0 to area.Zone.Height - 1 do
    for x := 0 to area.Zone.Width - 1 do begin
      wanted := 1;
      if density <> nil then
        wanted := BalancedStrength(density[Min(y, High(density))][Min(x, High(density[0]))], IfThen(FWhere = twSparse, 100, -100));
      if FOutside and FZone.Contains(Point(area.Zone.Left + x, area.Zone.Top + y)) then wanted := 0;
      area.Weight[y][x] := wanted;
    end;
  density := BuildDensity(area.Points.Buckets, FOversample, FMiddle);
  shapes := BuildShapes(area.Points.Buckets, FOversample);
  SetLength(area.Kind, area.Zone.Height, area.Zone.Width);
  area.Pixels := Default(TCaseNumbers);
  for y := 0 to area.Zone.Height - 1 do
    for x := 0 to area.Zone.Width - 1 do begin
      skip := KindOf(density, shapes, FReach + x, FReach + y);
      area.Kind[y][x] := skip;
      area.Pixels[skip] := area.Pixels[skip] + area.Weight[y][x];
    end;
  SetLength(area.Drawn, Length(area.Points.Buckets), Length(area.Points.Buckets[0]));
  DrawPoints(area, first, second);
  area.Points.Buckets := nil;      // from here on only the drawn ones are used
end;

// how far the render is, with these settings, from what the other points say
procedure TNoiseTuner.Compare(area: TTuneArea; const noise: TNoiseSettings; out wrong: TCaseNumbers);
var
  own: TNoisePixels;
  x, y, c, k: integer;
begin
  own := Seen(area, noise, 0);
  for k := 0 to CASES - 1 do wrong[k] := -area.Doubt[k];
  for y := 0 to area.Zone.Height - 1 do
    for x := 0 to area.Zone.Width - 1 do begin
      k := area.Kind[y][x];
      for c := 0 to 3 do wrong[k] := wrong[k] + area.Weight[y][x] * CHANNELS[c] * Sqr(own[y][x][c] - area.Truth[y][x][c]);
    end;
end;

// how different two pictures of the same flame still are
procedure TNoiseTuner.CompareLots(area: TTuneArea; const noise: TNoiseSettings; out left_: TCaseNumbers);
var
  one, two: TNoisePixels;
  x, y, c, k: integer;
begin
  left_ := Default(TCaseNumbers);
  one := Seen(area, noise, 1);
  two := Seen(area, noise, 2);
  for y := 0 to area.Zone.Height - 1 do
    for x := 0 to area.Zone.Width - 1 do begin
      k := area.Kind[y][x];
      for c := 0 to 3 do left_[k] := left_[k] + area.Weight[y][x] * CHANNELS[c] * Sqr(one[y][x][c] - two[y][x][c]);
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
      if Tuner.FTask = ttPrepare then Tuner.PrepareArea(Tuner.FAreas[i], Tuner.FFalling[0][i], Tuner.FFalling[1][i])
      else if Tuner.FHalf and Odd(i) then continue
      else if (Tuner.FCase >= 0) and not Tuner.FUsed[i] then continue
      else if Tuner.FTask = ttError then Tuner.Compare(Tuner.FAreas[i], Tuner.FTrying, Tuner.FFound[i])
      else Tuner.CompareLots(Tuner.FAreas[i], Tuner.FTrying, Tuner.FLeft[i]);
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

// "NoiseLeft" of the last trial, compared with the picture as it is
function PartOf(left_, there: double): double;
begin
  if there < 1e-9 then exit(-1);
  Result := EnsureRange(1 - Sqrt(left_ / there), 0, 1);
end;

function TNoiseTuner.AreaCount: integer;
begin
  Result := Length(FAreas);
end;

function TNoiseTuner.AreaZone(index: integer): TRect;
begin
  Result := FAreas[index].Zone;
end;

procedure TNoiseTuner.Show(const noise: TNoiseSettings);
begin
  if noise.Method = nmNone then exit;
  FLock.Enter;
  FShown := noise;
  FLock.Leave;
end;

procedure TNoiseTuner.ShowChange(const noise, from: TNoiseSettings);
begin
  FLock.Enter;
  FFrom := from;
  FLock.Leave;
  Show(noise);
end;

function RootOf(own, there: double): double;
begin
  if there < 1e-9 then Result := 1 else Result := Sqrt(Max(0, own) / there);
end;

// the last trial is the best one until now: it is what remains if the user stops here
procedure TNoiseTuner.Keep(const noise: TNoiseSettings);
begin
  if Stopped or (FProblem <> '') then exit;       // the last trial was not completed
  if not FNoiseKnown then MeasureNoise(noise);
  if Stopped then exit;
  FLock.Enter;
  FBest := noise;
  FBestPart := PartOf(FNoiseLeft, FNoiseThere);
  FBestError := RootOf(FLastError, FErrorThere);
  FHasBest := true;
  FLock.Leave;
end;

function TNoiseTuner.Trial(out noise, from: TNoiseSettings): boolean;
begin
  FLock.Enter;
  noise := FShown;
  from := FFrom;
  FLock.Leave;
  Result := noise.Method <> nmNone;
end;

function TNoiseTuner.BestSoFar(out noise: TNoiseSettings; out removed, wrong: double): boolean;
begin
  FLock.Enter;
  noise := FBest;
  removed := FBestPart;
  wrong := FBestError;
  Result := FHasBest;
  FLock.Leave;
end;

function TNoiseTuner.Fitted(const noise: TNoiseSettings): TNoiseSettings;
begin
  Result := noise;
  Result.Zone := Default(TNoiseZone);      // the areas are inside it
  Result.Limit;
  Result.Fit(FReach);
end;

// The areas are not the picture: a kind of place that is in many of them can be rare. And an error is judged against the
// noise that there was in the same places, but not all the way: where it was little it is less important
procedure TNoiseTuner.WeighCases;
var
  i, k: integer;
  there, pixels: TCaseNumbers;
  part, share, mean: double;
begin
  FFactorKnown[FHalf] := true;
  FFactor[FHalf] := Default(TCaseNumbers);
  there := ErrorsOf(DefaultNoise);
  if not FHalf then FCaseThere := there;
  pixels := Default(TCaseNumbers);
  for i := 0 to High(FAreas) do
    if not (FHalf and Odd(i)) then
      for k := 0 to CASES - 1 do pixels[k] := pixels[k] + FAreas[i].Pixels[k];
  share := 0;
  for k := 0 to CASES - 1 do share := share + FShare[k];
  mean := 0;
  part := 0;
  for k := 0 to CASES - 1 do begin
    // all the picture is in the areas
    if share = 0 then FFactor[FHalf][k] := pixels[k] else FFactor[FHalf][k] := FShare[k];
    if (pixels[k] < 1) or ((share > 0) and (pixels[k] < LEAST_PIXELS div 4)) then FFactor[FHalf][k] := 0;
    if FFactor[FHalf][k] = 0 then continue;
    mean := mean + FFactor[FHalf][k] * Max(0, there[k]) / pixels[k];
    part := part + FFactor[FHalf][k];
  end;
  if part = 0 then begin
    for k := 0 to CASES - 1 do FFactor[FHalf][k] := 1;
    exit;
  end;
  mean := Max(mean / part, 1e-12);
  for k := 0 to CASES - 1 do
    if FFactor[FHalf][k] > 0 then
      FFactor[FHalf][k] := FFactor[FHalf][k] / part / pixels[k] / Sqrt(Max(there[k] / pixels[k], 0.02 * mean));
end;

function TNoiseTuner.Together(const errors: TCaseNumbers): double;
var
  k: integer;
begin
  if FCase >= 0 then exit(errors[FCase]);
  Result := 0;
  for k := 0 to CASES - 1 do Result := Result + FFactor[FHalf][k] * errors[k];
end;

// of the areas in use
function TNoiseTuner.SumOf(const parts: TAreaErrors): TCaseNumbers;
var
  i, k: integer;
begin
  Result := Default(TCaseNumbers);
  for i := 0 to High(parts) do
    if (FCase < 0) or FUsed[i] then
      for k := 0 to CASES - 1 do Result[k] := Result[k] + parts[i][k];
end;

// The areas that show a kind of place: those that have most of it. The others would take time and say little
procedure TNoiseTuner.ShowCase(k: integer);
var
  i, most: integer;
  all, have: double;
begin
  FUsed := nil;
  SetLength(FUsed, Length(FAreas));
  all := 0;
  for i := 0 to High(FAreas) do all := all + FAreas[i].Pixels[k];
  have := 0;
  while (have < all * CASE_PART) and (have < CASE_PIXELS) do begin
    most := -1;
    for i := 0 to High(FAreas) do
      if not FUsed[i] and (FAreas[i].Pixels[k] > 0) and ((most < 0) or (FAreas[i].Pixels[k] > FAreas[most].Pixels[k])) then most := i;
    if most < 0 then break;
    FUsed[most] := true;
    have := have + FAreas[most].Pixels[k];
  end;
  FCase := k;
  FUsedThere := ErrorsOf(DefaultNoise)[k];
end;

function TNoiseTuner.ErrorsOf(const noise: TNoiseSettings): TCaseNumbers;
var
  i: integer;
begin
  FTask := ttError;
  FTrying := Fitted(noise);
  FNoiseKnown := false;
  for i := 0 to High(FKnown) do
    if (FKnown[i].Half = FHalf) and ((FKnown[i].Only < 0) or (FKnown[i].Only = FCase)) and CompareMem(@FKnown[i].Noise, @FTrying, SizeOf(FTrying)) then
      exit(SumOf(FKnown[i].Parts));
  FFound := nil;
  SetLength(FFound, Length(FAreas));
  RunAll(self);
  Result := SumOf(FFound);
  inc(FTried);
  if Stopped or (FProblem <> '') then exit;       // not completed
  SetLength(FKnown, Length(FKnown) + 1);
  with FKnown[High(FKnown)] do begin
    Noise := FTrying;
    Half := FHalf;
    Only := FCase;
    Parts := FFound;
  end;
end;

function TNoiseTuner.Error(const noise: TNoiseSettings): double;
begin
  if (FCase < 0) and not FFactorKnown[FHalf] then WeighCases;
  if not FOutside and (FCase < 0) then Show(Fitted(noise));
  Result := Together(ErrorsOf(noise));
  if FCase < 0 then FLastError := Result;
end;

// what remains of it: FNoiseLeft
procedure TNoiseTuner.MeasureNoise(const noise: TNoiseSettings);
var
  i, k: integer;
  all: TCaseNumbers;
begin
  FTask := ttNoise;
  FTrying := Fitted(noise);
  FLeft := nil;
  SetLength(FLeft, Length(FAreas));
  RunAll(self);
  all := Default(TCaseNumbers);
  for i := 0 to High(FLeft) do
    for k := 0 to CASES - 1 do all[k] := all[k] + FLeft[i][k];
  FNoiseLeft := Together(all);
  FNoiseKnown := true;
end;

function TNoiseTuner.RemovedBy(const noise: TNoiseSettings): double;
begin
  if FNoiseThere < 0 then begin
    FErrorThere := Error(DefaultNoise);
    MeasureNoise(DefaultNoise);
    FNoiseThere := FNoiseLeft;
  end;
  Error(noise);
  MeasureNoise(noise);
  Result := PartOf(FNoiseLeft, FNoiseThere);
end;

// enough to change something: the simplest settings remain, when they are the same. The errors can be below zero, because
// what is subtracted from them is an estimate
function TNoiseTuner.Better(own, than: double): boolean;
begin
  if FCase >= 0 then Result := own < than - 0.002 * FUsedThere
  else Result := own < than - 0.0005 * Max(0, FErrorThere);
end;

// the error, and how far it is from what was asked
function TNoiseTuner.Score(const noise: TNoiseSettings; none: double): double;
var
  part: double;
begin
  Result := Error(noise);
  if (Goal <= 0) or (FCase >= 0) or Stopped or (FProblem <> '') then exit;
  // farther from the good picture than it was: it is not what anybody wants, whatever it removes
  if Result > none then Result := Result + SPOILED * (Result - none);
  MeasureNoise(noise);
  part := PartOf(FNoiseLeft, FNoiseThere);
  if part >= 0 then Result := Result + none * FAR_FROM_GOAL * Sqr(part - Min(Goal, MOST_GOAL) / 100);
end;

function TNoiseTuner.Prepare: boolean;
var
  i, x, y, size: integer;
  points, own: double;
begin
  own := 0;
  FBegin := GetTickCount64;
  FKnown := nil;
  FCase := -1;
  FFactorKnown[false] := false;
  FFactorKnown[true] := false;
  FMiddle := FRenderer.MiddlePoints;
  FReach := REACH;
  if FRenderer.FirstBucket > 0 then FReach := Min(REACH, FRenderer.FirstBucket div FOversample);
  FRing := Min(RING, FReach);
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
    size := (FReach - FRing) * FOversample;
    for y := 0 to High(FFalling[0][i].Buckets) do
      for x := 0 to High(FFalling[0][i].Buckets[y]) do begin
        points := points + FFalling[0][i].Buckets[y][x].Count + FFalling[1][i].Buckets[y][x].Count;
        own := own + FAreas[i].Points.Buckets[size + y][size + x].Count;
      end;
  end;
  if (points < LEAST_POINTS) or (own < 1) then exit(false);
  // They are compared: the least difference of brightness would be an error of every setting. In the same places there are
  // as many points as the calculation has made, but for the noise
  if own > LEAST_POINTS then FScale := own / points;
  // Those of the render are never among them: points of the same orbit fall near each other, and the same grain in both
  // would look like something to keep
  FTask := ttPrepare;
  FNoiseThere := -1;
  RunAll(self);
  FFalling[0] := nil;
  FFalling[1] := nil;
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
  best := 0;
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
    for value in TArray<integer>.Create(15, 30, 45, 60, MOST_REST) do begin
      if Stopped or (FProblem <> '') then exit;
      t := noise.Applied;
      t.Amount := Round(t.Amount * value / 100);
      noise.Rest := value;
      Show(noise);
      Advance(FPart);
      own := Error(t);
      if not Better(own, least) then continue;
      least := own;
      best := value;
    end;
  finally
    noise.Rest := best;
    FOutside := false;
  end;
end;

// The trials go near to what was asked: here the rest of the way
procedure TNoiseTuner.ReachGoal(var noise: TNoiseSettings);
var
  t: TNoiseSettings;
  wanted, part, own, most: double;
  value, low, high: integer;
begin
  wanted := Min(Goal, MOST_GOAL) / 100;
  part := RemovedBy(noise);
  if (part < 0) or (Abs(part - wanted) <= NEAR_GOAL) then exit;
  // how far it can go
  most := Min(0.95 * FErrorThere, Max(MOST_LOSS * FLastError, FLastError + 0.03 * FErrorThere));
  if part < wanted then
    // more of everything
    for value in TArray<integer>.Create(100, 115, 135, 160, 200, 260, 330, 400, MAX_AMOUNT) do begin
      t := noise;
      t.Detail := 0;
      t.Amount := value;
      t := t.Applied;
      t.Limit;
      if (t.Margin(1) > FReach) or Stopped or (FProblem <> '') then break;
      own := RemovedBy(t);
      if FLastError > most then break;
      if own <= part then continue;
      part := own;
      noise.Values := t.Values;
      noise.Detail := 0;
      noise.Speckles := t.Speckles;
      noise.Spots := t.Spots;
      noise.Layers := t.Layers;
      Keep(noise);
      if part >= wanted - NEAR_GOAL then break;
    end;
  if part <= wanted + NEAR_GOAL then exit;
  // too much: some of the original comes back
  low := 0;
  high := 100;
  while (high - low > 1) and not Stopped and (FProblem = '') do begin
    value := (low + high) div 2;
    t := noise;
    t.LeaveOriginal(value);
    if RemovedBy(t) >= wanted then low := value else high := value;
  end;
  noise.LeaveOriginal(low);
  RemovedBy(noise);
  Keep(noise);
end;

// those until now, and these settings for the places of FCase only
function TNoiseTuner.WithLayer(const own: TNoiseSettings): TNoiseSettings;
var
  layer: TNoiseLayer;
begin
  Result := FBelow;
  if FCase < 0 then exit;
  layer := Default(TNoiseLayer);
  layer.PointsFrom := CASE_EDGES[0, FCase div 3];
  layer.PointsTo := CASE_EDGES[0, FCase div 3 + 1];
  layer.ShapesFrom := CASE_EDGES[1, FCase mod 3];
  layer.ShapesTo := CASE_EDGES[1, FCase mod 3 + 1];
  layer.Soft := DEFAULT_SOFT;
  layer.Method := own.Method;
  Move(own.Values[own.Method], layer.Values, SizeOf(layer.Values));
  layer.Detail := own.Detail;
  layer.Amount := 100;
  Result.AddLayer(layer);
end;

// What each kind of place would have, if it were alone. It is found with the same trials, without the others
procedure TNoiseTuner.ChooseLayers(var noise: TNoiseSettings; const improve: TImprove);
var
  k, i, j, turn: integer;
  pixels, ground: TCaseNumbers;
  t, start: TNoiseSettings;
  own, under, before: double;
  layer: TNoiseLayer;
  merged: boolean;

  procedure ByWorth(out order: array of integer);
  var
    i, j, a: integer;
  begin
    for i := 0 to CASES - 1 do order[i] := i;
    for i := 1 to CASES - 1 do begin
      a := order[i];
      j := i - 1;
      while (j >= 0) and (FFactor[false][order[j]] * FCaseThere[order[j]] < FFactor[false][a] * FCaseThere[a]) do begin
        order[j + 1] := order[j];
        dec(j);
      end;
      order[j + 1] := a;
    end;
  end;

  function SameValues(const a, b: TNoiseLayer): boolean;
  begin
    Result := (a.Method = b.Method) and (a.Detail = b.Detail) and (a.Amount = b.Amount) and CompareMem(@a.Values, @b.Values, SizeOf(a.Values));
  end;

var
  order: array[0..CASES - 1] of integer;
begin
  if Stopped or (FProblem <> '') or FHalf or not FFactorKnown[false] then exit;
  before := Error(noise);
  ground := ErrorsOf(noise);
  pixels := Default(TCaseNumbers);
  for i := 0 to High(FAreas) do
    for k := 0 to CASES - 1 do pixels[k] := pixels[k] + FAreas[i].Pixels[k];
  ByWorth(order);
  start := noise;
  for turn := 0 to CASES - 1 do begin
    k := order[turn];
    if (FFactor[false][k] = 0) or (pixels[k] < LEAST_PIXELS) or ((FShare[k] > 0) and (FShare[k] < LEAST_SHARE)) then continue;
    if FCaseThere[k] / pixels[k] < Sqr(UNSEEN_NOISE / 255) then continue;
    // not worth the time, whatever is found
    if FFactor[false][k] * ground[k] < LAYER_MATTERS * FErrorThere then continue;
    // the best one for it, among those that were tried for the whole
    t := start.Ground;
    ShowCase(k);
    own := ErrorsOf(start)[k];
    under := own;
    for i := 0 to High(FKnown) do
      with FKnown[i] do
        if not Half and (Only < 0) and (SumOf(Parts)[k] < own) and (Noise.Method in [nmStatistical, nmAdaptive]) and not Noise.Layered and (Noise.Balance = 0)
          and (Noise.Space = start.Space) and (Noise.Tolerance = start.Tolerance) and (Noise.Speckles = start.Speckles) and (Noise.Spots = start.Spots)
          and (Noise.Amount = 100) then begin
          t := Noise;
          own := SumOf(Parts)[k];
        end;
    FCase := -1;
    if (FUsedThere <= 0) or not (t.Method in [nmStatistical, nmAdaptive]) then continue;
    t.Zone := noise.Zone;
    FBelow := noise;
    FCase := k;
    try
      improve(t, own);
    finally
      FCase := -1;
    end;
    if Stopped or (FProblem <> '') then exit;
    if under - own < LAYER_WORTH * FUsedThere then continue;
    if FFactor[false][k] * (under - own) / FUsedThere * FCaseThere[k] < LAYER_MATTERS * FErrorThere then continue;
    FCase := k;
    noise := WithLayer(t);
    FCase := -1;
  end;
  if not noise.Layered then exit;
  // those that want the same, side by side, are one
  repeat
    merged := false;
    for i := 0 to noise.LayerCount - 2 do begin
      for j := i + 1 to noise.LayerCount - 1 do begin
        if not SameValues(noise.Layers[i], noise.Layers[j]) then continue;
        layer := noise.Layers[j];
        with noise.Layers[i] do
          if (PointsFrom = layer.PointsFrom) and (PointsTo = layer.PointsTo) and ((ShapesTo = layer.ShapesFrom) or (ShapesFrom = layer.ShapesTo)) then begin
            ShapesFrom := Min(ShapesFrom, layer.ShapesFrom);
            ShapesTo := Max(ShapesTo, layer.ShapesTo);
            merged := true;
          end
          else if (ShapesFrom = layer.ShapesFrom) and (ShapesTo = layer.ShapesTo) and ((PointsTo = layer.PointsFrom) or (PointsFrom = layer.PointsTo)) then begin
            PointsFrom := Min(PointsFrom, layer.PointsFrom);
            PointsTo := Max(PointsTo, layer.PointsTo);
            merged := true;
          end;
        if not merged then continue;
        noise.RemoveLayer(j);
        break;
      end;
      if merged then break;
    end;
  until not merged;
  // together they have to be better than none of them
  if Better(Error(noise), before) then Keep(noise)
  else noise := start;
end;

function TNoiseTuner.RunAmount(var noise: TNoiseSettings): boolean;
const
  AMOUNTS: array[0..11] of integer = (0, 10, 20, 35, 50, 65, 80, 100, 125, 150, 175, USUAL_AMOUNT);
  USUAL = 7;
  NOT_YET = 1e300;
var
  errors: array[0..High(AMOUNTS)] of double;
  best: TNoiseSettings;
  i, at, way, value, before: integer;
  least, own: double;

  function ErrorAt(k: integer): double;
  var
    t: TNoiseSettings;
  begin
    if errors[k] > NOT_YET / 2 then begin       // not "=": the constant has more digits than a double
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
  RemovedBy(DefaultNoise);      // what there is without any reduction
  for i := 0 to High(errors) do errors[i] := NOT_YET;
  at := USUAL;
  // the curve can have more than one valley, because the values are whole numbers: one step more is always tried
  for way := 0 to 1 do begin
    i := USUAL;
    value := 0;
    repeat
      if way = 0 then inc(i) else dec(i);
      if (i < 0) or (i > High(AMOUNTS)) or Stopped or (FProblem <> '') then break;
      best.Amount := AMOUNTS[i];
      if (way = 0) and (best.Margin(1) > FReach) then break;       // more of it would need wider discs; less of it does not
      if Better(ErrorAt(i), ErrorAt(at)) then begin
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
      if Better(own, least) then least := own
      else best.Balance := before;
    end;
  end;
  if Stopped or (FProblem <> '') then exit;
  FRemoved := RemovedBy(best);
  FErrorLeft := RootOf(FLastError, FErrorThere);
  ChooseRest(best);
  if Stopped or (FProblem <> '') then exit;
  noise := best;
  Advance(1);
  Result := true;
end;

function TNoiseTuner.Run(var noise: TNoiseSettings): boolean;
const
  STEPS_OF: array[TNoiseParam, 0..7] of integer = (
    (0, 4, 9, 16, 30, 55, 100, 200),       // points: none is alone too
    (1, 2, 3, 5, 8, 11, 15, 15),           // spread
    (0, 3, 6, 10, 15, 20, 25, 30),         // minimum
    (0, 15, 30, 45, 60, 75, 90, 100),      // uniformity
    (5, 12, 25, 37, 50, 65, 80, 100),      // strength
    (1, 2, 3, 4, 5, 6, 8, 10),             // radius
    (1, 2, 2, 2, 2, 2, 2, 2),              // patch
    (15, 25, 35, 50, 75, 110, 150, 200),   // falloff
    (0, 2, 5, 9, 15, 25, 40, 70),          // threshold
    (1, 2, 3, 3, 3, 3, 3, 3));             // scales
  // Where the search can begin for the statistical one, besides the usual values: points, strength, radius, patch, scales,
  // detail. One value at a time does not go from one to the other, because between them it is worse
  STARTS: array[0..5, 0..5] of integer = ((0, 50, 8, 3, 3, 0), (4, 50, 8, 1, 3, 12), (16, 25, 6, 1, 1, 12), (16, 80, 8, 2, 3, 12), (55, 50, 4, 2, 1, 0), (0, 80, 8, 1, 3, 25));
  DETAILS: array[0..2] of integer = (0, 12, 25);
  ALMOST = 0.01;
  UNEVEN = 0.1;
  WORTH = 0.97;
var
  best, try_, begin_: TNoiseSettings;
  bestError, own, none, before, keptBest: double;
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
    if FCase >= 0 then ShowChange(WithLayer(settings), WithLayer(kept)) else ShowChange(settings, kept);
    Advance(0.3 + 0.7 * (1 - Exp(-tries / 35)));
    e := Score(settings, none);
    inc(tries);
    // stopped in the middle: the error is only a part of it
    Result := not Stopped and Better(e, keptError);
    if not Result then exit;
    kept := settings;
    keptError := e;
    if FCase >= 0 then exit;       // it is only a part of the picture
    if (e < keptBest) and (settings.Method <> nmNone) then begin
      keptBest := e;
      Keep(settings);
    end;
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
    for p in [npStrength, npPoints, npUniform, npSpread, npRadius, npMinimum, npThreshold, npPatch, npFalloff, npScales] do Walk(kept, keptError, p);
  end;

begin
  Result := false;
  FRemoved := -1;
  if KeepMethod and (noise.Method = nmNone) then exit;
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
  // the noise that is there is that of the areas in use
  FNoiseThere := -1;
  RemovedBy(best);
  none := FErrorThere;
  bestError := none;
  if Goal > 0 then bestError := Score(best, none);
  // that method, whatever it is worth
  if KeepMethod then bestError := 1e300;
  keptBest := bestError;
  for m := Succ(nmNone) to High(TNoiseMethod) do begin
    methods[m] := 1e301;
    if KeepMethod and (m <> noise.Method) then continue;
    try_ := first;
    try_.Method := m;
    try_.Reset;
    try_.Balance := first.Balance;
    if Stopped then exit;
    ShowChange(try_, try_);
    Advance(0.3);
    methods[m] := Score(try_, none);
    inc(tries);
    if methods[m] < keptBest then begin
      keptBest := methods[m];
      Keep(try_);
    end;
  end;
  begin_ := first;
  begin_.Method := nmStatistical;
  begin_.Reset;
  begin_.Balance := first.Balance;
  if methods[nmStatistical] < 1e300 then
    for k := 0 to High(STARTS) do begin
      try_ := first;
      try_.Method := nmStatistical;
      try_.Reset;
      try_.Balance := first.Balance;
      try_.Params[npPoints] := STARTS[k, 0];
      try_.Params[npStrength] := STARTS[k, 1];
      try_.Params[npRadius] := STARTS[k, 2];
      try_.Params[npPatch] := STARTS[k, 3];
      try_.Params[npScales] := STARTS[k, 4];
      try_.Detail := STARTS[k, 5];
      try_.Fit(FReach);
      Attempt(try_, begin_, methods[nmStatistical]);
      if Stopped or (FProblem <> '') then exit;
    end;
  // the two that begin better; the second one only if it is not much worse
  begun := 0;
  for k := 0 to 1 do begin
    good[k] := first;
    good[k].Method := nmNone;
    if KeepMethod and (k = 1) then begin
      // the values that it had can be a better start than the usual ones
      try_ := first;
      try_.Method := noise.Method;
      try_.Values := noise.Applied.Values;
      try_.Fit(FReach);
      if CompareMem(@try_.Values, @first.Values, SizeOf(first.Values)) or Stopped then continue;
      own := Score(try_, none);
      inc(tries);
      Refine(try_, own);
      good[k] := try_;
      continue;
    end;
    second := nmNone;
    for m := Succ(nmNone) to High(TNoiseMethod) do
      if (methods[m] < 1e300) and ((second = nmNone) or (methods[m] < methods[second])) then second := m;
    if second = nmNone then continue;
    if k = 0 then begun := methods[second]
    else if methods[second] > begun + 0.25 * Abs(begun) then continue;
    try_ := first;
    try_.Method := second;
    try_.Reset;
    try_.Balance := first.Balance;
    if second = nmStatistical then try_ := begin_;
    own := methods[second];
    methods[second] := 1e301;
    Refine(try_, own);
    good[k] := try_;
    if Better(own, bestError) then begin
      best := try_;
      bestError := own;
    end;
  end;
  // now with all the areas
  FHalf := false;
  try_ := first;
  try_.Method := nmNone;
  FNoiseThere := -1;
  RemovedBy(try_);
  none := FErrorThere;
  best := try_;
  bestError := none;
  if Goal > 0 then bestError := Score(try_, none);
  before := bestError;
  if KeepMethod then before := 1e300;
  // Only the one that is chosen will be improved. When they are near it is the statistical one, which was the nearest to
  // the renders with many more points; then the one that makes the background even
  begun := 1e300;
  for k := 0 to 1 do
    if (good[k].Method <> nmNone) and not Stopped and (FProblem = '') then begin
      own := Score(good[k], none);
      inc(tries);
      value := 0;
      if good[k].Method <> nmStatistical then value := 2 - Ord(good[k].Has(npUniform));
      if (own + UNEVEN * value * Abs(own) >= begun) or not Better(own, before) then continue;
      begun := own + UNEVEN * value * Abs(own);
      best := good[k];
      bestError := own;
      Keep(best);
    end;
  keptBest := bestError;
  if best.Method <> nmNone then begin
    Refine(best, bestError);
    if FWhere = twSparse then begin
      try_ := best; try_.Balance := 100; Attempt(try_, best, bestError);
      try_ := best; try_.Balance := 25; Attempt(try_, best, bestError);
    end
    else if FWhere = twDense then begin
      try_ := best; try_.Balance := -100; Attempt(try_, best, bestError);
      try_ := best; try_.Balance := -25; Attempt(try_, best, bestError);
    end;
    if FDeep then begin
      try_ := best;
      try_.Space := nsDepth;
      for k := 0 to 2 do begin
        try_.Tolerance := 5 * (1 shl k);
        Attempt(try_, best, bestError);
      end;
    end;
    // with a part of the original another strength may be good
    for value in DETAILS do begin
      if value = best.Detail then continue;
      try_ := best;
      try_.Detail := value;
      Attempt(try_, best, bestError);
    end;
    // more points may be good now, and then the others too
    Walk(best, bestError, npStrength);
    Walk(best, bestError, npPoints);
    for k := 1 to 2 do begin
      own := bestError;
      Refine(best, bestError);
      if bestError > own - 0.005 * Abs(own) then break;
    end;
  end;
  // the spots of an empty background are seen more than these errors say: among settings that are worth almost the same,
  // the most even one
  if best.Has(npUniform) then
    for value in TArray<integer>.Create(100, 80, 60, 40) do begin
      if (value <= best.Params[npUniform]) or Stopped then break;
      try_ := best;
      try_.Params[npUniform] := value;
      if try_.Margin(1) > FReach then continue;
      own := Score(try_, none);
      if own > bestError + ALMOST * none then continue;
      if Stopped then break;
      best := try_;
      bestError := own;
      Keep(best);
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
    for value in DETAILS do begin
      if value = best.Detail then continue;
      try_ := best;
      try_.Detail := value;
      Attempt(try_, best, bestError);
    end;
  end;
  if best.Method in [nmStatistical, nmAdaptive] then begin
    ChooseLayers(best, Refine);
    if best.Layered then bestError := Error(best);
  end;
  if (Goal > 0) and (best.Method <> nmNone) then ReachGoal(best);
  if Stopped or (FProblem <> '') then exit;
  // it has to be worth it: a picture that is almost clean stays as it is, unless somebody asked for it
  if (Goal <= 0) and not KeepMethod and (bestError > none * WORTH) then begin
    best := first;
    best.Method := nmNone;
  end;
  FRemoved := RemovedBy(best);
  FErrorLeft := RootOf(FLastError, FErrorThere);
  ChooseRest(best);
  if Stopped or (FProblem <> '') then exit;
  noise := best;
  Advance(1);
  Result := true;
end;

end.
