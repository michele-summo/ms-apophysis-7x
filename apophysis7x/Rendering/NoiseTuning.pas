{ Automatic choice of the noise reduction, for a flame and for the part of it where the noise has to go away.

  Nobody knows the picture without noise, but one that is like it can be made: some more points are calculated, and
  all of them are spread until they are smooth. From that picture two others are drawn by lot, with as many points as the
  render has: they have the same noise as the render, and what is under it is known. The settings are good when they bring
  these two near to the picture they come from: noise that was left, or details that were erased, make it farther in the
  same way. The distance is that of the colours as they are seen, with the gamma and the background, and only where the
  user wants. It is done on some areas of the picture, those where the noise can be seen most.

  Who wants a given part of the noise removed says how much: it is measured. Whatever is different between the two pictures
  is noise, before and after the reduction. The settings are then the nearest among the ones that remove that much.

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
    Weight: array of array of single;                  // how much each pixel counts
    // red, green, blue and number of the points: how many are expected, and two pictures drawn by lot from them
    Drawn: array of array of array[0..2, 0..3] of single;
    Truth: TNoisePixels;                               // what is seen of the first one
  end;

  TTuneTask = (ttPrepare, ttError);

  TNoiseTuner = class
  private
    FTask: TTuneTask;
    FNoiseThere, FNoiseLeft: double;    // in the picture as it is, and with the last settings
    FLeft: array of double;
    FRemoved: double;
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
    FTrying: TNoiseSettings;
    FShown, FBest: TNoiseSettings;  // for who looks at it from another thread: the last trial, and the best one until now
    FHasBest: boolean;
    FBestPart, FBestError: double;
    FFrom: TNoiseSettings;         // what the trial changes
    FErrorThere, FLastError: double;
    FErrorLeft: double;
    FFound: array of double;
    FBegin: QWord;
    procedure ChooseAreas;
    procedure CalculateChecks;
    procedure PrepareArea(area: TTuneArea; const falling: TBucketArea);
    procedure AddBatch(const points: TPointsArray; var work: TPointWork; var chance: TRandomState);
    procedure DrawPoints(area: TTuneArea; const falling: TBucketArea);
    function Seen(area: TTuneArea; const noise: TNoiseSettings; lot: integer): TNoisePixels;
    procedure Compare(area: TTuneArea; const noise: TNoiseSettings; out wrong, left_: double);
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
  EVEN_POINTS = 40;           // points that make a place smooth
  MOST_CHECKS = 50;      // times the points of the render
  UNSEEN = 0.05;         // how much the opacity counts, where it does not change the colour
  LEAST_POINTS = 200;    // in the areas, to say something
  FAR_FROM_GOAL = 20;    // how much worse it is to miss what was asked, by the square of the difference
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

procedure TNoiseTuner.DrawPoints(area: TTuneArea; const falling: TBucketArea);
const
  EACH = 12;       // points in a bucket whose colours are drawn one by one
var
  smooth: TBucketArray;
  noise: TNoiseSettings;
  chance: TRandomState;
  x, y, width, height, lot, k, c: integer;
  part: double;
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

begin
  height := Length(area.Points.Buckets);
  width := Length(area.Points.Buckets[0]);
  SetLength(smooth, height);
  for y := 0 to height - 1 do smooth[y] := Copy(area.Points.Buckets[y]);
  // all the points that there are, counted as if they were those of the render
  part := FScale / (1 + FScale);
  for y := 0 to High(falling.Buckets) do
    for x := 0 to High(falling.Buckets[y]) do
      with smooth[FReach * FOversample + y][FReach * FOversample + x] do begin
        Red := (Red + falling.Buckets[y][x].Red) * part;
        Green := (Green + falling.Buckets[y][x].Green) * part;
        Blue := (Blue + falling.Buckets[y][x].Blue) * part;
        Count := (Count + falling.Buckets[y][x].Count) * part;
      end;
  noise := DefaultNoise;
  noise.Method := nmAdaptive;
  noise.Params[npPoints] := Max(2, Round(EVEN_POINTS * part));
  ReduceBuckets(smooth, NoDepths, width, height, noise, FOversample, 1);
  chance.Seed;
  SetLength(area.Drawn, height, width);
  for y := 0 to height - 1 do
    for x := 0 to width - 1 do
      with smooth[y][x] do begin
        if Count <= 0 then continue;
        area.Drawn[y][x][0][0] := Red;
        area.Drawn[y][x][0][1] := Green;
        area.Drawn[y][x][0][2] := Blue;
        area.Drawn[y][x][0][3] := Count;
        color.Red := Red / Count;
        color.Green := Green / Count;
        color.Blue := Blue / Count;
        color.Count := 1;
        for lot := 1 to 2 do begin
          c := ByLot(Count, chance);
          area.Drawn[y][x][lot][3] := c;
          if c > EACH then
            for k := 0 to 2 do area.Drawn[y][x][lot][k] := area.Drawn[y][x][0][k] / Count * c
          else
            for k := 1 to c do
              with OneNear do begin
                area.Drawn[y][x][lot][0] := area.Drawn[y][x][lot][0] + Red;
                area.Drawn[y][x][lot][1] := area.Drawn[y][x][lot][1] + Green;
                area.Drawn[y][x][lot][2] := area.Drawn[y][x][lot][2] + Blue;
              end;
        end;
      end;
  if area.Points.Depths <> nil then SpreadDepths(area.Points);
end;

// the colours of the area as these settings make them, on the background, and the opacity
function TNoiseTuner.Seen(area: TTuneArea; const noise: TNoiseSettings; lot: integer): TNoisePixels;
var
  own: TRowPlanes;
  guide: TDepthGuide;
  margin, width, height, x, y, c: integer;
  flame: TControlPoint;
  maker: TImageMaker;
  light: double;
  ground: TNoiseColor;
begin
  margin := Min(noise.Margin(FOversample), FReach * FOversample);
  width := area.Zone.Width * FOversample + 2 * margin + MAX_FILTER_WIDTH;
  height := area.Zone.Height * FOversample + 2 * margin + MAX_FILTER_WIDTH;
  own := CutDrawn(area, lot, FReach * FOversample - margin, width, height, noise.InDepth);
  guide := NoDepths;
  if noise.InDepth then guide := BuildDepths(own.Buckets, own.Depths, FOversample);
  guide.Cell := FOversample;
  if noise.Balanced then guide.Density := BuildDensity(own.Buckets, FOversample, FMiddle);
  if noise.OnBuckets then ReduceBuckets(own.Buckets, guide, width, height, noise, FOversample, 1);
  flame := AreaFlame(FRenderer.Flame, area.Zone);
  maker := MakerFor(flame);
  try
    maker.SetBucketData(Pointer(own.Buckets), width, height, 64, margin);
    maker.Reduced := noise.OnBuckets or (lot = 0);     // counters that are not whole numbers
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

// where the noise has to go away
procedure TNoiseTuner.PrepareArea(area: TTuneArea; const falling: TBucketArea);
var
  density: TDepthArray;
  own: TBucketArray;
  x, y, skip: integer;
  wanted: double;
begin
  DrawPoints(area, falling);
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
  area.Points.Buckets := nil;      // from here on only the drawn ones are used
  area.Truth := Seen(area, DefaultNoise, 0);
end;

// how far the two pictures are from the one they come from, and from each other
procedure TNoiseTuner.Compare(area: TTuneArea; const noise: TNoiseSettings; out wrong, left_: double);
const
  COUNTS: array[0..3] of double = (1 / 3, 1 / 3, 1 / 3, UNSEEN);
var
  one, two: TNoisePixels;
  x, y, c: integer;
begin
  wrong := 0;
  left_ := 0;
  one := Seen(area, noise, 1);
  two := Seen(area, noise, 2);
  for y := 0 to area.Zone.Height - 1 do
    for x := 0 to area.Zone.Width - 1 do
      for c := 0 to 3 do begin
        wrong := wrong + area.Weight[y][x] * COUNTS[c] * (Sqr(one[y][x][c] - area.Truth[y][x][c]) + Sqr(two[y][x][c] - area.Truth[y][x][c])) / 2;
        left_ := left_ + area.Weight[y][x] * COUNTS[c] * Sqr(one[y][x][c] - two[y][x][c]);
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
      if Tuner.FTask = ttPrepare then Tuner.PrepareArea(Tuner.FAreas[i], Tuner.FFalling[i])
      else if not Tuner.FHalf or not Odd(i) then Tuner.Compare(Tuner.FAreas[i], Tuner.FTrying, Tuner.FFound[i], Tuner.FLeft[i]);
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
  if there < 1e-9 then Result := 1 else Result := Sqrt(own / there);
end;

// the last trial is the best one until now: it is what remains if the user stops here
procedure TNoiseTuner.Keep(const noise: TNoiseSettings);
begin
  if Stopped or (FProblem <> '') then exit;       // the last trial was not completed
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

function TNoiseTuner.Error(const noise: TNoiseSettings): double;
var
  i: integer;
begin
  FTask := ttError;
  FTrying := noise;
  FTrying.Zone := Default(TNoiseZone);      // the areas are inside it
  FTrying.Limit;
  FTrying.Fit(FReach);
  if not FOutside then Show(FTrying);
  FFound := nil;
  FLeft := nil;
  SetLength(FFound, Length(FAreas));
  SetLength(FLeft, Length(FAreas));
  RunAll(self);
  Result := 0;
  FNoiseLeft := 0;
  for i := 0 to High(FFound) do begin
    Result := Result + FFound[i];
    FNoiseLeft := FNoiseLeft + FLeft[i];
  end;
  FLastError := Result;
  inc(FTried);
end;

function TNoiseTuner.RemovedBy(const noise: TNoiseSettings): double;
begin
  if FNoiseThere < 0 then begin
    FErrorThere := Error(DefaultNoise);
    FNoiseThere := FNoiseLeft;
  end;
  Error(noise);
  Result := PartOf(FNoiseLeft, FNoiseThere);
end;

// the error, and how far it is from what was asked
function TNoiseTuner.Score(const noise: TNoiseSettings; none: double): double;
var
  part: double;
begin
  Result := Error(noise);
  if (Goal <= 0) or Stopped or (FProblem <> '') then exit;
  part := PartOf(FNoiseLeft, FNoiseThere);
  if part >= 0 then Result := Result + none * FAR_FROM_GOAL * Sqr(part - Min(Goal, MOST_GOAL) / 100);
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
  FTask := ttPrepare;
  FNoiseThere := -1;
  RunAll(self);
  FFalling := nil;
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
      if own >= least * 0.9995 then continue;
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
  wanted, part, own: double;
  value, low, high: integer;
begin
  wanted := Min(Goal, MOST_GOAL) / 100;
  part := RemovedBy(noise);
  if (part < 0) or (Abs(part - wanted) <= NEAR_GOAL) then exit;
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
      if own <= part then continue;
      part := own;
      noise.Values := t.Values;
      noise.Detail := 0;
      noise.Speckles := t.Speckles;
      noise.Spots := t.Spots;
      Keep(noise);
      if part >= wanted - NEAR_GOAL then break;
    end;
  if part <= wanted + NEAR_GOAL then exit;
  // too much: some of the original comes back
  t := noise;
  low := noise.Detail;
  high := 100;
  while (high - low > 1) and not Stopped and (FProblem = '') do begin
    t.Detail := (low + high) div 2;
    if RemovedBy(t) >= wanted then low := t.Detail else high := t.Detail;
  end;
  noise.Detail := low;
  RemovedBy(noise);
  Keep(noise);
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
    ShowChange(settings, kept);
    Advance(0.3 + 0.7 * (1 - Exp(-tries / 35)));
    e := Score(settings, none);
    inc(tries);
    // stopped in the middle: the error is only a part of it
    Result := not Stopped and (e < keptError * BETTER);
    if not Result then exit;
    kept := settings;
    keptError := e;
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
    for p in [npStrength, npPoints, npUniform, npSpread, npRadius, npMinimum, npThreshold, npPatch, npFalloff] do Walk(kept, keptError, p);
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
  none := Error(best);
  FNoiseThere := FNoiseLeft;
  FErrorThere := FLastError;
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
  try_ := first;
  try_.Method := nmNone;
  none := Error(try_);
  FNoiseThere := FNoiseLeft;
  FErrorThere := FLastError;
  best := try_;
  bestError := none;
  if Goal > 0 then bestError := Score(try_, none);
  before := bestError;
  if KeepMethod then before := 1e300;
  // only the one that is chosen will be improved: when they are near, it is the one that makes the background even
  begun := 1e300;
  for k := 0 to 1 do
    if (good[k].Method <> nmNone) and not Stopped and (FProblem = '') then begin
      own := Score(good[k], none);
      inc(tries);
      value := Ord(not good[k].Has(npUniform));
      if (own * (1 + UNEVEN * value) >= begun) or (own >= before * BETTER) then continue;
      begun := own * (1 + UNEVEN * value);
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
      if own > bestError * ALMOST then continue;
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
    try_ := best;
    try_.Detail := 12;
    if Attempt(try_, best, bestError) then begin try_.Detail := 25; Attempt(try_, best, bestError); end;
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
