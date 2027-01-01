{
  Noise reduction for the final render.

  Statistical: the noise of each place is known, because it is that of the number of its points. See StatisticalNoise.

  Adaptive density: where few points have fallen, each point is spread over a disc wide enough to hold
  a given number of points; where they are many nothing changes, so the dense parts stay sharp. It works
  on the counters, before the logarithm of the brightness, and therefore keeps the brightness of the flame.

  Non-local means, bilateral, median and the removal of isolated points work on the developed picture,
  before gamma, curves and background: they compare the pixels as they will be seen, and average the
  values with the precision of the renderer.

  Each method has its own parameters (NoiseRanges), kept when another one is chosen. The amount says how much of
  all of it is wanted: below 100 % the correction is weaker everywhere, above it the parameters themselves are raised.

  In 2D the near points of the picture are treated alike, whatever they belong to. In 3D what is near in
  the picture but at another distance from the camera counts less, or nothing: the grain of a surface is not
  mixed with what is in front of it or behind it. The distance of a single point says little, because a flame is
  often a cloud seen through: each place has a mean distance and a spread, and two places are kept apart
  only when they differ by more than their spreads (see BuildDepths).

  This program is free software; you can redistribute it and/or modify it under the terms of the
  GNU General Public License as published by the Free Software Foundation; either version 2 of the
  License, or (at your option) any later version.
}
unit NoiseReduction;

{$mode delphi}{$H+}{$pointermath on}

interface

uses
  Types, RenderingCommon;

const
  MAX_NOISE_LAYERS = 9;

type
  TNoiseMethod = (nmNone, nmStatistical, nmAdaptive, nmNonLocal, nmAdaptiveNonLocal, nmBilateral, nmMedian);

  TNoiseSpace = (nsFlat, nsDepth);

  TNoiseParam = (
    npPoints,      // adaptive: points gathered in each disc
    npSpread,      // adaptive: widest disc, pixels
    npMinimum,     // adaptive: narrowest disc, tenths of a pixel; it softens the dense parts too
    npUniform,     // adaptive: how much wider the discs are where the points are few, for an even background
    npStrength,    // non-local means, bilateral: how different the averaged pixels can be
    npRadius,      // the others: pixels searched on each side
    npPatch,       // non-local means: pixels compared on each side
    npFalloff,     // bilateral: how fast the far pixels lose weight, % of the radius
    npThreshold,   // median: smallest difference that is corrected
    npScales);     // statistical: how many times the picture is looked at, each time from twice as far

  // part of the picture, in parts of ZONE_UNIT of its sides; empty: all of it
  TNoiseZone = record
    Left, Top, Right, Bottom: integer;
    function Used: boolean;
    function Text: string;      // percentages: left,top,right,bottom
    function FromText(const s: string): boolean;
    procedure SetRect(const r: TRect; width, height: integer);
    function GetRect(width, height: integer): TRect;
    function Part(x, y, width, height: integer): double;    // 1 inside, 0 far from it
  end;

  // A reduction of its own for one kind of place, above the general one. The places are told apart by how many points
  // there are around them and by how much there is to see: both from 0 to 100, for this flame (see BuildDensity)
  TNoiseLayer = record
    PointsFrom, PointsTo: integer;     // 50 is the middle density of the picture
    ShapesFrom, ShapesTo: integer;     // 0 is a flat place, once the noise is taken away
    Soft: integer;                     // width of its borders: there it is mixed with what is below it
    Method: TNoiseMethod;              // none, or one of those that work on the counters
    Values: array[TNoiseParam] of integer;
    Detail: integer;
    Amount: integer;
    function Has(p: TNoiseParam): boolean;
    function Part(points, shapes: double): double;       // 0 to 1: how much of this layer there is in such a place
    procedure Limit;
    procedure Reset(newMethod: TNoiseMethod);            // usual values of a method
    function Text: string;                               // density=0-33/shapes=0-100/soft=10/method=statistical/strength=80...
    function FromText(const s: string; out wrong: string): boolean;     // what is not written is usual
  end;

  TNoiseSettings = record
  private
    function GetParam(p: TNoiseParam): integer;
    procedure SetParam(p: TNoiseParam; value: integer);
  public
    Method: TNoiseMethod;
    Values: array[TNoiseMethod, TNoiseParam] of integer;
    Speckles: integer;    // removal of isolated bright points, 0 (none) to 100
    Detail: integer;      // part of the original left in the result, 0 to 100 %
    Space: TNoiseSpace;
    Balance: integer;     // above 0 less strength where the points are many, below 0 where they are few; -100 to 100
    Spots: integer;       // removal of the small spots of another colour, 0 (none) to 100: more of it, smaller differences
    SpotSize: integer;    // the widest one that is removed, pixels
    Zone: TNoiseZone;     // the part that matters
    Amount: integer;      // how much noise reduction is wanted, %: 100 is what the parameters say
    Rest: integer;        // out of the zone, % of what is done inside it: 0 is nothing
    Tolerance: integer;   // 3D: distance at which two points are no longer together, 1 to 100 % of the depth of the flame
    LayerCount: integer;
    Layers: array[0..MAX_NOISE_LAYERS - 1] of TNoiseLayer;     // the last one is above the others
    function Layered: boolean;
    function LayerSettings(index: integer): TNoiseSettings;    // as if that layer were everywhere
    function Ground: TNoiseSettings;                           // without the layers
    procedure AddLayer(const layer: TNoiseLayer);
    procedure RemoveLayer(index: integer);
    procedure LeaveOriginal(percent: integer);    // % of it, everywhere: more than there is already
    function ByDensity: boolean;   // the density of each place is needed
    function Has(p: TNoiseParam): boolean;    // the method has this parameter
    function Active: boolean;
    function OnBuckets: boolean;   // the method changes the counters
    function OnPixels: boolean;    // the method or the speckles change the picture
    function Filters: boolean;     // the method is one of those that work on the picture
    function InDepth: boolean;     // the distances are needed
    function Balanced: boolean;    // the density of each place is needed
    function Local: boolean;       // the strength is not the same everywhere
    function PixelBorder: integer; // pixels needed around the picture
    function WidestDisc: integer;  // adaptive: pixels, where the points are few
    function Margin(oversample: integer): integer;   // buckets needed around the picture
    procedure Fit(pixels: integer);   // less width, if the picture has not so many pixels around it
    procedure Everywhere;          // no zone
    function Applied: TNoiseSettings;   // with the amount, if it is above 100, already in the parameters
    function Part: double;         // the amount as a part of the correction, 0 to 1
    procedure Limit;               // brings every value into its range
    procedure Reset;               // default values for this method and for what is common to all
    function Changed: boolean;     // some of those values is not the default one
    property Params[p: TNoiseParam]: integer read GetParam write SetParam;   // of the method in use
  end;

  TNoiseRange = record
    Low, High, Default: integer;   // High = 0: the method does not have it
  end;

  // developed pixel: red, green, blue, opacity
  TNoisePixel = array[0..3] of single;
  TNoisePixels = array of array of TNoisePixel;
  TNoiseColor = array[0..2] of single;

const
  DEFAULT_SOFT = 10;
  MAX_NOISE_MARGIN = 90;   // pixels around the picture that are enough for all the settings
  DEFAULT_TOLERANCE = 10;
  DEFAULT_UNIFORM = 60;
  ZONE_UNIT = 10000;
  DEFAULT_SPOT_SIZE = 3;
  USUAL_SPOT_SIZE = 6;
  MAX_SPOT_SIZE = 12;
  // command line and settings names, in the order of the types
  NoiseMethodNames: array[TNoiseMethod] of string = ('none', 'statistical', 'adaptive', 'nlm', 'adaptive+nlm', 'bilateral', 'median');
  NoiseParamNames: array[TNoiseParam] of string = ('points', 'spread', 'minimum', 'uniform', 'strength', 'radius', 'patch', 'falloff', 'threshold', 'scales');
  NoiseSpaceNames: array[TNoiseSpace] of string = ('2d', '3d');

  // the ranges are those of the sliders; who types a number, or writes it in the command line, can go on up to these
  NoiseMost: array[TNoiseParam] of integer = (100000, 50, 500, 100, 1000, 50, 10, 1000, 100, 4);
  MAX_BALANCE = 1000;
  MAX_TOLERANCE = 1000;
  USUAL_AMOUNT = 200;      // end of the slider
  MAX_AMOUNT = 500;

  NoiseRanges: array[TNoiseMethod, TNoiseParam] of TNoiseRange = (
    // none
    ((Low: 0; High: 0; Default: 0), (Low: 0; High: 0; Default: 0), (Low: 0; High: 0; Default: 0), (Low: 0; High: 0; Default: 0), (Low: 0; High: 0; Default: 0),
     (Low: 0; High: 0; Default: 0), (Low: 0; High: 0; Default: 0), (Low: 0; High: 0; Default: 0), (Low: 0; High: 0; Default: 0), (Low: 0; High: 0; Default: 0)),
    // statistical
    ((Low: 0; High: 200; Default: 16), (Low: 0; High: 0; Default: 0), (Low: 0; High: 0; Default: 0), (Low: 0; High: 0; Default: 0), (Low: 1; High: 100; Default: 50),
     (Low: 1; High: 8; Default: 5), (Low: 1; High: 3; Default: 3), (Low: 0; High: 0; Default: 0), (Low: 0; High: 0; Default: 0), (Low: 1; High: 3; Default: 3)),
    // adaptive
    ((Low: 2; High: 200; Default: 16), (Low: 1; High: 20; Default: 8), (Low: 0; High: 30; Default: 0), (Low: 0; High: 100; Default: DEFAULT_UNIFORM), (Low: 0; High: 0; Default: 0),
     (Low: 0; High: 0; Default: 0), (Low: 0; High: 0; Default: 0), (Low: 0; High: 0; Default: 0), (Low: 0; High: 0; Default: 0), (Low: 0; High: 0; Default: 0)),
    // non-local means
    ((Low: 0; High: 0; Default: 0), (Low: 0; High: 0; Default: 0), (Low: 0; High: 0; Default: 0), (Low: 0; High: 0; Default: 0), (Low: 1; High: 100; Default: 50),
     (Low: 1; High: 12; Default: 8), (Low: 1; High: 3; Default: 1), (Low: 0; High: 0; Default: 0), (Low: 0; High: 0; Default: 0), (Low: 0; High: 0; Default: 0)),
    // both: the adaptive density has already removed most of the grain, the second step is lighter
    ((Low: 2; High: 200; Default: 16), (Low: 1; High: 20; Default: 8), (Low: 0; High: 30; Default: 0), (Low: 0; High: 100; Default: DEFAULT_UNIFORM), (Low: 1; High: 100; Default: 25),
     (Low: 1; High: 12; Default: 8), (Low: 1; High: 3; Default: 1), (Low: 0; High: 0; Default: 0), (Low: 0; High: 0; Default: 0), (Low: 0; High: 0; Default: 0)),
    // bilateral
    ((Low: 0; High: 0; Default: 0), (Low: 0; High: 0; Default: 0), (Low: 0; High: 0; Default: 0), (Low: 0; High: 0; Default: 0), (Low: 1; High: 100; Default: 50),
     (Low: 1; High: 20; Default: 8), (Low: 0; High: 0; Default: 0), (Low: 10; High: 200; Default: 50), (Low: 0; High: 0; Default: 0), (Low: 0; High: 0; Default: 0)),
    // median: a wider one erases the shapes
    ((Low: 0; High: 0; Default: 0), (Low: 0; High: 0; Default: 0), (Low: 0; High: 0; Default: 0), (Low: 0; High: 0; Default: 0), (Low: 0; High: 0; Default: 0),
     (Low: 1; High: 5; Default: 2), (Low: 0; High: 0; Default: 0), (Low: 0; High: 0; Default: 0), (Low: 0; High: 100; Default: 0), (Low: 0; High: 0; Default: 0)));

function DefaultNoise: TNoiseSettings;
function NoiseMethodFromName(const s: string; out method: TNoiseMethod): boolean;
function NoiseSpaceFromName(const s: string; out space: TNoiseSpace): boolean;

type
  TDepthGuide = record
    Mean, Spread: TDepthArray;     // distance and its variance; nil if they are not known
    Cell: integer;                 // buckets on each side of a place
    Density: TDepthArray;          // points around each place, 1 is the middle one of the picture; nil if not needed
    Shapes: TDepthArray;           // how much there is to see around each place, for the layers; nil if not needed
    Zone: TDepthArray;             // part of the correction that the zone lets through; nil: all of it everywhere
    FirstRow: integer;             // where the first place is, in pixels of the whole picture
    Gutter: integer;               // buckets before the first one of a pixel, because of the filter of the picture
    Groups: integer;               // how many of the parts of the buckets, the first ones, are the points of a group
    function Strength(x, y, balance: integer): double;     // of the correction, with both of them
    procedure SetZone(const area: TNoiseZone; rest, columns, rows, left, top, width, height: integer);   // left, top: pixel of the first place
  end;

const
  NoDepths: TDepthGuide = (Mean: nil; Spread: nil; Cell: 1; Density: nil; Shapes: nil; Zone: nil; FirstRow: 0; Gutter: 0; Groups: 0);

// One place for each pixel, from the distances of the buckets
function BuildDepths(buckets: TBucketArray; depths: TDepthArray; oversample: integer): TDepthGuide;
// How many points there are around each pixel, compared with those that a bucket of middle density has
function BuildDensity(buckets: TBucketArray; oversample: integer; middle: double): TDepthArray;
// How different the pixels around each one are, compared with their mean, without what the noise alone would make
function BuildShapes(buckets: TBucketArray; oversample: integer): TDepthArray;
// Those numbers, that have no end, from 0 to 100: 1 is 50
function PlaceLevel(value: double): double; inline;
// Part of the correction that is applied there, 0 to 1
function BalancedStrength(density: double; balance: integer): double;
// Adaptive density. The buckets are changed in place. Without distances it works in 2D.
// "Parts" are buckets that hold a part of the same points: they are spread with the discs of the total, so that
// they remain its parts.
procedure ReduceBuckets(buckets: TBucketArray; const depths: TDepthGuide; width, height: integer; const noise: TNoiseSettings;
  oversample, threads: integer); overload;
procedure ReduceBuckets(buckets: TBucketArray; const parts: array of TBucketArray; const depths: TDepthGuide; width, height: integer;
  const noise: TNoiseSettings; oversample, threads: integer); overload;
// The other methods. The arrays include "border" pixels on each side, which are only read.
procedure ReducePixels(pixels: TNoisePixels; const depths: TDepthGuide; width, height, border: integer; const noise: TNoiseSettings;
  gamma, vibrancy: double; const background: TNoiseColor; threads: integer);

implementation

uses
  Classes, SysUtils, Math, FastMath, WinCompat, CpuLimit, StatisticalNoise;

const
  UNIFORM_WIDER = 3;     // times the usual disc, with the whole uniformity
  MAX_DISC = 40;         // pixels
  STEPS = 4;    // kernels for each bucket of radius
  DECAY_STEPS = 1024;
  DENSITY_REACH = 3;     // pixels on each side that make the density of a place
  SHAPES_REACH = 7;      // more of them, because a difference is known worse than a mean
  DECAY_END = 8;     // beyond this exponent the weight is nothing

type
  TDecay = array[0..DECAY_STEPS - 1] of single;    // exp(-x), x from 0 to DECAY_END

  TKernel = record
    half: integer;
    span: array of integer;             // half width of each row
    weight: array of array of single;   // row, column
  end;

  TNoiseJob = class
    buckets: TBucketArray;
    whole: TBucketArray;                // decides the discs
    width, height, maxRadius: integer;
    needed: double;                     // points in a disc
    sums: array of array of double;     // summed area table of the counters
    kernels: array of TKernel;
    cell: integer;
    strength: TDepthArray;     // part of the disc that is used in each place; nil: all of it everywhere
    keep: double;                       // part of the original in the result
    narrowest: integer;                 // kernel of the dense parts
    uniform: double;                    // 0 to 1
    usual, enough: double;              // disc that is never passed without it, and disc that begins to grow
    // 3D only, instead of the summed area table
    deep: boolean;
    depths: TDepthGuide;
    place: array of integer;            // column of each bucket in it
    counts: array of array of single;
    tolerance: single;
    decay: TDecay;
    constructor Create(ABuckets: TBucketArray; const ADepths: TDepthGuide; w, h: integer; const noise: TNoiseSettings; oversample: integer);
    function CountAround(x, y, r: integer): double;
    function Alike(own, spread, other, otherSpread: single): single;   // 1 at the same distance, 0 when far away
    function RingAround(x, y, r: integer): double;
  end;

  // One horizontal band of the result. The rows of the neighbours it needs are copied beforehand,
  // then each finished row can replace the original one.
  TNoiseBand = class(TThread)
    job: TNoiseJob;
    first, last: integer;               // last is excluded
    above, below: TBucketArray;
    ring: TBucketArray;
    function Kernel(x, y: integer; count: double; var r: integer): integer;
    procedure Spread(y: integer; row: PBucket);
    procedure SpreadInDepth(x, y, k: integer; const source: TBucket);
    procedure Store(y: integer);
    procedure Execute; override;
    constructor Create(AJob: TNoiseJob; AFirst, ALast: integer);
  end;

{ TNoiseZone }

function TNoiseZone.Used: boolean;
begin
  Result := (Right > Left) and (Bottom > Top);
end;

function TNoiseZone.Text: string;
begin
  if not Used then exit('');
  Result := StringReplace(Format('%.6g;%.6g;%.6g;%.6g', [Left * 100 / ZONE_UNIT, Top * 100 / ZONE_UNIT, Right * 100 / ZONE_UNIT,
    Bottom * 100 / ZONE_UNIT]), FormatSettings.DecimalSeparator, '.', [rfReplaceAll]);
  Result := StringReplace(Result, ';', ',', [rfReplaceAll]);
end;

function TNoiseZone.FromText(const s: string): boolean;
var
  list: TStringList;
  values: array[0..3] of double;
  i, code: integer;
begin
  list := TStringList.Create;
  try
    list.StrictDelimiter := true;
    list.Delimiter := ',';
    list.DelimitedText := s;
    Result := list.Count = 4;
    for i := 0 to 3 do
      if Result then begin
        Val(Trim(list[i]), values[i], code);
        Result := (code = 0) and (values[i] >= 0) and (values[i] <= 100);
      end;
  finally
    list.Free;
  end;
  Result := Result and (values[2] > values[0]) and (values[3] > values[1]);
  if not Result then exit;
  Left := Round(values[0] * ZONE_UNIT / 100);
  Top := Round(values[1] * ZONE_UNIT / 100);
  Right := Max(Left + 1, Round(values[2] * ZONE_UNIT / 100));
  Bottom := Max(Top + 1, Round(values[3] * ZONE_UNIT / 100));
end;

procedure TNoiseZone.SetRect(const r: TRect; width, height: integer);
begin
  Left := EnsureRange(Round(r.Left / width * ZONE_UNIT), 0, ZONE_UNIT);
  Right := EnsureRange(Round(r.Right / width * ZONE_UNIT), 0, ZONE_UNIT);
  Top := EnsureRange(Round(r.Top / height * ZONE_UNIT), 0, ZONE_UNIT);
  Bottom := EnsureRange(Round(r.Bottom / height * ZONE_UNIT), 0, ZONE_UNIT);
end;

function TNoiseZone.GetRect(width, height: integer): TRect;
begin
  if not Used then exit(Rect(0, 0, width, height));
  Result.Left := Round(Left / ZONE_UNIT * width);
  Result.Top := Round(Top / ZONE_UNIT * height);
  Result.Right := Max(Result.Left + 1, Round(Right / ZONE_UNIT * width));
  Result.Bottom := Max(Result.Top + 1, Round(Bottom / ZONE_UNIT * height));
end;

function TNoiseZone.Part(x, y, width, height: integer): double;
var
  r: TRect;
  dx, dy, fade: double;
begin
  r := GetRect(width, height);
  // it goes on beyond the sides of the picture that it touches
  dx := 0;
  dy := 0;
  if (Left > 0) and (x < r.Left) then dx := r.Left - x;
  if (Right < ZONE_UNIT) and (x >= r.Right) then dx := x - r.Right + 1;
  if (Top > 0) and (y < r.Top) then dy := r.Top - y;
  if (Bottom < ZONE_UNIT) and (y >= r.Bottom) then dy := y - r.Bottom + 1;
  // the border must not be seen
  fade := Max(4, 0.015 * Min(width, height));
  Result := Max(0, 1 - Sqrt(dx * dx + dy * dy) / fade);
  Result := Result * Result * (3 - 2 * Result);
end;

{ TDepthGuide }

function TDepthGuide.Strength(x, y, balance: integer): double;
begin
  Result := 1;
  if Density <> nil then Result := BalancedStrength(Density[y][x], balance);
  if Zone <> nil then Result := Result * Zone[y][x];
end;

procedure TDepthGuide.SetZone(const area: TNoiseZone; rest, columns, rows, left, top, width, height: integer);
var
  x, y: integer;
  least: double;
begin
  Zone := nil;
  if not area.Used then exit;
  least := EnsureRange(rest, 0, 100) / 100;
  SetLength(Zone, rows, columns);
  for y := 0 to rows - 1 do
    for x := 0 to columns - 1 do Zone[y][x] := least + (1 - least) * area.Part(left + x, top + y, width, height);
end;

{ TNoiseLayer }

function TNoiseLayer.Has(p: TNoiseParam): boolean;
begin
  Result := NoiseRanges[Method, p].High > 0;
end;

function TNoiseLayer.Part(points, shapes: double): double;

  function Inside(value: double; from, till: integer): double;
  begin
    Result := 1;
    // nothing is beyond the ends of the scale: no border there
    if from > 0 then
      if Soft > 0 then Result := EnsureRange((value - from) / Soft + 0.5, 0, 1) else Result := Ord(value >= from);
    if till < 100 then
      if Soft > 0 then Result := Min(Result, EnsureRange((till - value) / Soft + 0.5, 0, 1)) else Result := Min(Result, Ord(value < till));
  end;

begin
  Result := Inside(points, PointsFrom, PointsTo);
  if Result > 0 then Result := Result * Inside(shapes, ShapesFrom, ShapesTo);
end;

procedure TNoiseLayer.Limit;
var
  p: TNoiseParam;
begin
  if not (Method in [nmStatistical, nmAdaptive]) then Method := nmNone;
  PointsFrom := EnsureRange(PointsFrom, 0, 100);
  PointsTo := EnsureRange(PointsTo, PointsFrom, 100);
  ShapesFrom := EnsureRange(ShapesFrom, 0, 100);
  ShapesTo := EnsureRange(ShapesTo, ShapesFrom, 100);
  Soft := EnsureRange(Soft, 0, 100);
  Detail := EnsureRange(Detail, 0, 100);
  Amount := EnsureRange(Amount, 0, MAX_AMOUNT);
  for p := Low(TNoiseParam) to High(TNoiseParam) do
    if Has(p) then Values[p] := EnsureRange(Values[p], NoiseRanges[Method, p].Low, NoiseMost[p])
    else Values[p] := 0;
end;

procedure TNoiseLayer.Reset(newMethod: TNoiseMethod);
var
  p: TNoiseParam;
begin
  Method := newMethod;
  for p := Low(TNoiseParam) to High(TNoiseParam) do Values[p] := NoiseRanges[Method, p].Default;
  Detail := 0;
  Amount := 100;
end;

function TNoiseLayer.Text: string;
var
  p: TNoiseParam;
begin
  Result := Format('density=%d-%d/shapes=%d-%d/soft=%d/method=%s', [PointsFrom, PointsTo, ShapesFrom, ShapesTo, Soft, NoiseMethodNames[Method]]);
  for p := Low(TNoiseParam) to High(TNoiseParam) do
    if Has(p) then Result := Result + Format('/%s=%d', [NoiseParamNames[p], Values[p]]);
  if Detail > 0 then Result := Result + Format('/detail=%d', [Detail]);
  if Amount <> 100 then Result := Result + Format('/amount=%d', [Amount]);
end;

function TNoiseLayer.FromText(const s: string; out wrong: string): boolean;
var
  list: TStringList;
  i, turn, at, first, last, number: integer;
  name, value: string;
  m: TNoiseMethod;
  p: TNoiseParam;
  known: boolean;

  function Range: boolean;
  begin
    at := Pos('-', value);
    Result := (at > 0) and TryStrToInt(Copy(value, 1, at - 1), first) and TryStrToInt(Copy(value, at + 1, MaxInt), last)
      and (first >= 0) and (last > first) and (last <= 100);
  end;

  function Number_(low, high: integer): boolean;
  begin
    Result := TryStrToInt(value, number) and (number >= low) and (number <= high);
  end;

begin
  self := Default(TNoiseLayer);
  PointsTo := 100;
  ShapesTo := 100;
  Soft := DEFAULT_SOFT;
  Reset(nmStatistical);
  wrong := '';
  list := TStringList.Create;
  try
    list.StrictDelimiter := true;
    list.Delimiter := '/';
    list.DelimitedText := s;
    // the method first: the others are its values
    for turn := 0 to 1 do
      for i := 0 to list.Count - 1 do begin
        wrong := list[i];
        at := Pos('=', wrong);
        name := LowerCase(Trim(Copy(wrong, 1, at - 1)));
        value := Trim(Copy(wrong, at + 1, MaxInt));
        if (name = 'method') <> (turn = 0) then continue;
        if name = 'method' then begin
          if not NoiseMethodFromName(value, m) or not (m in [nmNone, nmStatistical, nmAdaptive]) then exit(false);
          Reset(m);
        end
        else if name = 'density' then begin
          if not Range then exit(false);
          PointsFrom := first;
          PointsTo := last;
        end
        else if name = 'shapes' then begin
          if not Range then exit(false);
          ShapesFrom := first;
          ShapesTo := last;
        end
        else if name = 'soft' then begin
          if not Number_(0, 100) then exit(false);
          Soft := number;
        end
        else if name = 'detail' then begin
          if not Number_(0, 100) then exit(false);
          Detail := number;
        end
        else if name = 'amount' then begin
          if not Number_(0, MAX_AMOUNT) then exit(false);
          Amount := number;
        end
        else begin
          known := false;
          for p := Low(TNoiseParam) to High(TNoiseParam) do
            if Has(p) and (name = NoiseParamNames[p]) then begin
              if not Number_(NoiseRanges[Method, p].Low, NoiseMost[p]) then exit(false);
              Values[p] := number;
              known := true;
            end;
          if not known then exit(false);
        end;
      end;
    wrong := '';
    Result := list.Count > 0;
  finally
    list.Free;
  end;
end;

{ TNoiseSettings }

function TNoiseSettings.Layered: boolean;
begin
  Result := LayerCount > 0;
end;

function TNoiseSettings.Ground: TNoiseSettings;
begin
  Result := self;
  Result.LayerCount := 0;
  FillChar(Result.Layers, SizeOf(Layers), 0);
end;

// Where it is, how far the reduction goes on the whole and the distances are the same for all of them
function TNoiseSettings.LayerSettings(index: integer): TNoiseSettings;
var
  p: TNoiseParam;
begin
  Result := Ground;
  Result.Speckles := 0;
  Result.Spots := 0;
  Result.Balance := 0;
  with Layers[index] do begin
    Result.Method := Method;
    for p := Low(TNoiseParam) to High(TNoiseParam) do Result.Values[Method, p] := Values[p];
    Result.Detail := Detail;
    Result.Amount := EnsureRange(Round(Amount * self.Amount / 100), 0, MAX_AMOUNT);
  end;
end;

procedure TNoiseSettings.AddLayer(const layer: TNoiseLayer);
begin
  if LayerCount > High(Layers) then exit;
  Layers[LayerCount] := layer;
  Layers[LayerCount].Limit;
  inc(LayerCount);
end;

procedure TNoiseSettings.RemoveLayer(index: integer);
var
  i: integer;
begin
  if (index < 0) or (index >= LayerCount) then exit;
  for i := index to LayerCount - 2 do Layers[i] := Layers[i + 1];
  dec(LayerCount);
  Layers[LayerCount] := Default(TNoiseLayer);
end;

procedure TNoiseSettings.LeaveOriginal(percent: integer);
var
  i: integer;
begin
  Detail := Detail + Round((100 - Detail) * percent / 100);
  for i := 0 to LayerCount - 1 do
    with Layers[i] do Detail := Detail + Round((100 - Detail) * percent / 100);
end;

function TNoiseSettings.ByDensity: boolean;
begin
  Result := Balanced or (Active and Layered);
end;

function TNoiseSettings.Has(p: TNoiseParam): boolean;
begin
  Result := NoiseRanges[Method, p].High > 0;
end;

function TNoiseSettings.GetParam(p: TNoiseParam): integer;
begin
  Result := Values[Method, p];
end;

procedure TNoiseSettings.SetParam(p: TNoiseParam; value: integer);
begin
  if NoiseRanges[Method, p].High > 0 then Values[Method, p] := EnsureRange(value, NoiseRanges[Method, p].Low, NoiseMost[p])
  else Values[Method, p] := 0;
end;

function TNoiseSettings.OnBuckets: boolean;
begin
  Result := (Method in [nmStatistical, nmAdaptive, nmAdaptiveNonLocal]) or Layered;
end;

function TNoiseSettings.Filters: boolean;
begin
  Result := not (Method in [nmNone, nmStatistical, nmAdaptive]);
end;

function TNoiseSettings.OnPixels: boolean;
begin
  Result := Filters or (Speckles > 0) or (Spots > 0);
end;

function TNoiseSettings.Active: boolean;
begin
  Result := (Amount > 0) and (OnBuckets or OnPixels);
end;

function TNoiseSettings.InDepth: boolean;
begin
  // an isolated point is such at any distance
  Result := (Space = nsDepth) and ((Method <> nmNone) or Layered);
end;

function TNoiseSettings.Balanced: boolean;
begin
  Result := Active and (Balance <> 0);
end;

function TNoiseSettings.Local: boolean;
begin
  Result := Active and ((Balance <> 0) or Zone.Used or (Amount < 100));
end;

function TNoiseSettings.Part: double;
begin
  Result := EnsureRange(Amount, 0, 100) / 100;
end;

function TNoiseSettings.Applied: TNoiseSettings;
var
  i: integer;
  more: double;

  procedure Raise_(p: TNoiseParam; times: double);
  begin
    if Result.Has(p) then Result.Params[p] := Round(Min(1e6, Params[p] * times));
  end;

begin
  Result := self;
  if Amount <= 100 then exit;
  more := Amount / 100;
  Result.Amount := 100;
  // the points of a disc grow with its area
  Raise_(npPoints, more * more);
  Raise_(npSpread, more);
  Raise_(npMinimum, more);
  Raise_(npStrength, more);
  Raise_(npRadius, Sqrt(more));
  Raise_(npThreshold, 1 / more);
  Result.Speckles := Min(100, Round(Speckles * more));
  Result.Spots := Min(100, Round(Spots * more));
  Result.Detail := Round(Detail / more);
  for i := 0 to LayerCount - 1 do Result.Layers[i].Amount := Min(MAX_AMOUNT, Round(Layers[i].Amount * more));
end;

function TNoiseSettings.PixelBorder: integer;
begin
  if Amount > 100 then exit(Applied.PixelBorder);
  Result := 0;
  if not OnPixels then exit;
  if Filters then Result := Params[npRadius] + Max(1, Params[npPatch]);
  if Speckles > 0 then inc(Result, 2);
  if Spots > 0 then inc(Result, SpotSize + 1);
end;

function TNoiseSettings.WidestDisc: integer;
begin
  if Amount > 100 then exit(Applied.WidestDisc);
  Result := Max(Params[npSpread], Min(MAX_DISC, Round(Params[npSpread] * (1 + (UNIFORM_WIDER - 1) * Params[npUniform] / 100))));
end;

function TNoiseSettings.Margin(oversample: integer): integer;
var
  i: integer;
begin
  if Layered then begin
    Result := Ground.Margin(1);
    for i := 0 to LayerCount - 1 do Result := Max(Result, LayerSettings(i).Margin(1) + PixelBorder);
    exit(Max(Result, SHAPES_REACH) * oversample);
  end;
  if Amount > 100 then exit(Applied.Margin(oversample));
  Result := PixelBorder;
  // the points that reach the picture, and those that decide how wide their discs are
  if Method = nmStatistical then
    // each picture of half the size reaches twice as far
    inc(Result, (Params[npRadius] + Params[npPatch] + 1) * (1 shl Params[npScales] - 1))
  else if Method in [nmAdaptive, nmAdaptiveNonLocal] then inc(Result, Params[npSpread] + WidestDisc);
  if Balanced then inc(Result, DENSITY_REACH);
  Result := Result * oversample;
end;

procedure TNoiseSettings.Fit(pixels: integer);
var
  i: integer;
  own: TNoiseSettings;
  p: TNoiseParam;
begin
  if Layered then begin
    for i := 0 to LayerCount - 1 do begin
      own := LayerSettings(i);
      if own.Margin(1) + PixelBorder <= pixels then continue;
      own.Fit(pixels - PixelBorder);
      for p := Low(TNoiseParam) to High(TNoiseParam) do Layers[i].Values[p] := own.Params[p];
      if Amount > 0 then Layers[i].Amount := Min(Layers[i].Amount, own.Amount * 100 div Amount);
    end;
    own := Ground;
    own.Fit(pixels);
    own.LayerCount := LayerCount;
    own.Layers := Layers;
    self := own;
    exit;
  end;
  while Margin(1) > pixels do
    if Amount > 100 then Amount := Max(100, Amount - 5)
    else if Params[npScales] > 1 then Params[npScales] := Params[npScales] - 1
    else if (Method = nmStatistical) and (Params[npRadius] > 1) then Params[npRadius] := Params[npRadius] - 1
    else if OnBuckets and (Params[npUniform] > 0) then Params[npUniform] := Max(0, Params[npUniform] - 5)
    else if Has(npSpread) and (Params[npSpread] > NoiseRanges[Method, npSpread].High) then Params[npSpread] := Params[npSpread] - 1
    else if Filters and (Params[npRadius] > 1) then Params[npRadius] := Params[npRadius] - 1
    else if Has(npSpread) and (Params[npSpread] > 1) then Params[npSpread] := Params[npSpread] - 1
    else if (Spots > 0) and (SpotSize > 1) then dec(SpotSize)
    else if Has(npPatch) and (Params[npPatch] > 1) then Params[npPatch] := Params[npPatch] - 1
    else break;
end;

procedure TNoiseSettings.Everywhere;
begin
  Zone := Default(TNoiseZone);
end;

procedure TNoiseSettings.Limit;
var
  i: integer;
  m: TNoiseMethod;
  p: TNoiseParam;
begin
  for m := Low(TNoiseMethod) to High(TNoiseMethod) do
    for p := Low(TNoiseParam) to High(TNoiseParam) do
      if NoiseRanges[m, p].High > 0 then Values[m, p] := EnsureRange(Values[m, p], NoiseRanges[m, p].Low, NoiseMost[p])
      else Values[m, p] := 0;
  Zone.Left := EnsureRange(Zone.Left, 0, ZONE_UNIT);
  Zone.Top := EnsureRange(Zone.Top, 0, ZONE_UNIT);
  Zone.Right := EnsureRange(Zone.Right, 0, ZONE_UNIT);
  Zone.Bottom := EnsureRange(Zone.Bottom, 0, ZONE_UNIT);
  Amount := EnsureRange(Amount, 0, MAX_AMOUNT);
  Rest := EnsureRange(Rest, 0, 100);
  Speckles := EnsureRange(Speckles, 0, 100);
  Detail := EnsureRange(Detail, 0, 100);
  Balance := EnsureRange(Balance, -MAX_BALANCE, MAX_BALANCE);
  Spots := EnsureRange(Spots, 0, 100);
  SpotSize := EnsureRange(SpotSize, 1, MAX_SPOT_SIZE);
  Tolerance := EnsureRange(Tolerance, 1, MAX_TOLERANCE);
  LayerCount := EnsureRange(LayerCount, 0, MAX_NOISE_LAYERS);
  for i := 0 to High(Layers) do
    if i < LayerCount then Layers[i].Limit else Layers[i] := Default(TNoiseLayer);
end;

procedure TNoiseSettings.Reset;
var
  p: TNoiseParam;
begin
  for p := Low(TNoiseParam) to High(TNoiseParam) do Values[Method, p] := NoiseRanges[Method, p].Default;
  Amount := 100;
  Rest := 0;
  Speckles := 0;
  Detail := 0;
  Balance := 0;
  Spots := 0;
  SpotSize := DEFAULT_SPOT_SIZE;
  Space := nsFlat;
  Tolerance := DEFAULT_TOLERANCE;
  LayerCount := 0;
  FillChar(Layers, SizeOf(Layers), 0);
end;

function TNoiseSettings.Changed: boolean;
var
  p: TNoiseParam;
begin
  Result := (Amount <> 100) or (Rest <> 0) or (Speckles <> 0) or (Detail <> 0) or (Balance <> 0) or (Spots <> 0) or (SpotSize <> DEFAULT_SPOT_SIZE)
    or (Space <> nsFlat) or (Tolerance <> DEFAULT_TOLERANCE) or Zone.Used or Layered;
  for p := Low(TNoiseParam) to High(TNoiseParam) do
    if Values[Method, p] <> NoiseRanges[Method, p].Default then Result := true;
end;

function DefaultNoise: TNoiseSettings;
var
  m: TNoiseMethod;
begin
  Result := Default(TNoiseSettings);
  for m := High(TNoiseMethod) downto Low(TNoiseMethod) do begin
    Result.Method := m;    // the last one is nmNone
    Result.Reset;
  end;
end;

function NoiseSpaceFromName(const s: string; out space: TNoiseSpace): boolean;
var
  n: TNoiseSpace;
begin
  for n := Low(TNoiseSpace) to High(TNoiseSpace) do
    if SameText(s, NoiseSpaceNames[n]) then begin
      space := n;
      exit(true);
    end;
  space := nsFlat;
  Result := false;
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

procedure BuildDecay(out decay: TDecay);
var
  i: integer;
begin
  for i := 0 to High(decay) do decay[i] := Exp(-DECAY_END * i / Length(decay));
end;

// Position in TDecay for two places; tolerance is twice the square of that of the settings
function DepthStep(own, spread, other, otherSpread, tolerance: single): single; inline;
begin
  Result := Sqr(own - other) / (tolerance + 2 * (spread + otherSpread)) * (DECAY_STEPS / DECAY_END);
end;

function ToleranceOf(const noise: TNoiseSettings): single;
begin
  Result := 2 * Sqr(noise.Tolerance / 100);
end;

// Gives the places without points the distance of the nearest one that has it
procedure FillDepths(var guide: TDepthGuide);
const
  SIDE = 1;
  CORNER = 1.41421356;
var
  away: array of array of single;    // how far the nearest known distance is
  x, y, w, h: integer;

  procedure Take(dx, dy: integer; step: single);
  begin
    if (x + dx < 0) or (x + dx >= w) or (y + dy < 0) or (y + dy >= h) then exit;
    if away[y + dy][x + dx] + step < away[y][x] then begin
      away[y][x] := away[y + dy][x + dx] + step;
      guide.Mean[y][x] := guide.Mean[y + dy][x + dx];
      guide.Spread[y][x] := guide.Spread[y + dy][x + dx];
    end;
  end;

begin
  h := Length(guide.Mean);
  w := Length(guide.Mean[0]);
  SetLength(away, h, w);
  for y := 0 to h - 1 do
    for x := 0 to w - 1 do begin
      if guide.Mean[y][x] <> NO_DEPTH then continue;    // zero
      away[y][x] := 1e9;
      Take(-1, 0, SIDE); Take(0, -1, SIDE); Take(-1, -1, CORNER); Take(1, -1, CORNER);
    end;
  for y := h - 1 downto 0 do
    for x := w - 1 downto 0 do begin
      if away[y][x] = 0 then continue;
      Take(1, 0, SIDE); Take(0, 1, SIDE); Take(1, 1, CORNER); Take(-1, 1, CORNER);
    end;
end;

// Mean and variance around each place. Of nine squares that contain it, the one with the most uniform
// distance is used: next to an edge it lies on one side only. With few points a low variance can be
// a coincidence: it is corrected with that of the whole surroundings. A place with points of its own does
// not take the distance of a surface it does not belong to.
function BuildDepths(buckets: TBucketArray; depths: TDepthArray; oversample: integer): TDepthGuide;
const
  HALF = 2;
  PRIOR = 6;     // points that the variance of the surroundings is worth
type
  TSums = record
    count, sum, squares: double;
  end;
var
  table: array of array of TSums;
  x, y, w, h, dx, dy: integer;
  around, square, own: TSums;
  variance, wide, best, cost, away: double;

  function Within(cx, cy, r: integer): TSums;
  var
    x0, x1, y0, y1: integer;
  begin
    x0 := Max(cx - r, 0);
    y0 := Max(cy - r, 0);
    x1 := Min(cx + r + 1, w);
    y1 := Min(cy + r + 1, h);
    Result.count := 0;
    if (x0 >= x1) or (y0 >= y1) then exit;
    Result.count := table[y1][x1].count - table[y0][x1].count - table[y1][x0].count + table[y0][x0].count;
    Result.sum := table[y1][x1].sum - table[y0][x1].sum - table[y1][x0].sum + table[y0][x0].sum;
    Result.squares := table[y1][x1].squares - table[y0][x1].squares - table[y1][x0].squares + table[y0][x0].squares;
  end;

begin
  Result := NoDepths;
  if (depths = nil) or (buckets = nil) then exit;
  h := (Length(depths) + oversample - 1) div oversample;
  w := (Length(depths[0]) + oversample - 1) div oversample;
  SetLength(table, h + 1, w + 1);
  for y := 0 to High(depths) do
    for x := 0 to High(depths[0]) do
      if (buckets[y][x].Count > 0) and (depths[y][x] <> NO_DEPTH) then
        with table[y div oversample + 1][x div oversample + 1] do begin
          count := count + buckets[y][x].Count;
          sum := sum + buckets[y][x].Count * depths[y][x];
          squares := squares + buckets[y][x].Count * Sqr(depths[y][x]);
        end;
  for y := 1 to h do
    for x := 1 to w do
      with table[y][x] do begin
        count := count + table[y - 1][x].count + table[y][x - 1].count - table[y - 1][x - 1].count;
        sum := sum + table[y - 1][x].sum + table[y][x - 1].sum - table[y - 1][x - 1].sum;
        squares := squares + table[y - 1][x].squares + table[y][x - 1].squares - table[y - 1][x - 1].squares;
      end;

  Result.Cell := oversample;
  SetLength(Result.Mean, h, w);
  SetLength(Result.Spread, h, w);
  for y := 0 to h - 1 do
    for x := 0 to w - 1 do begin
      Result.Mean[y][x] := NO_DEPTH;
      around := Within(x, y, 2 * HALF);
      if around.count < PRIOR then around := Within(x, y, 4 * HALF);
      if around.count < 0.5 then continue;
      wide := Max(0, around.squares / around.count - Sqr(around.sum / around.count));
      best := -1;
      own := Within(x, y, 0);
      for dy := -1 to 1 do
        for dx := -1 to 1 do begin
          square := Within(x + dx * HALF, y + dy * HALF, HALF);
          if square.count < 0.5 then continue;
          variance := Max(0, square.squares - Sqr(square.sum) / square.count);
          variance := (variance + PRIOR * wide) / (square.count + PRIOR);
          cost := variance;
          if own.count >= 0.5 then begin
            away := square.sum / square.count - own.sum / own.count;
            cost := cost + Sqr(away);
          end;
          if (best >= 0) and (cost >= best) then continue;
          best := cost;
          Result.Mean[y][x] := square.sum / square.count;
          Result.Spread[y][x] := variance;
        end;
      if best < 0 then begin
        Result.Mean[y][x] := around.sum / around.count;
        Result.Spread[y][x] := wide;
      end;
    end;
  FillDepths(Result);
end;

function BuildDensity(buckets: TBucketArray; oversample: integer; middle: double): TDepthArray;
var
  sums: array of array of double;
  x, y, i, w, h, x0, x1, y0, y1: integer;
  line: double;
begin
  Result := nil;
  if (Length(buckets) = 0) or (middle <= 0) then exit;
  h := (Length(buckets) + oversample - 1) div oversample;
  w := (Length(buckets[0]) + oversample - 1) div oversample;
  SetLength(sums, h + 1, w + 1);
  for y := 0 to High(buckets) do
    for x := 0 to High(buckets[0]) do
      sums[y div oversample + 1][x div oversample + 1] := sums[y div oversample + 1][x div oversample + 1] + buckets[y][x].Count;
  for y := 1 to h do begin
    line := 0;
    for x := 1 to w do begin
      line := line + sums[y][x];
      sums[y][x] := sums[y - 1][x] + line;
    end;
  end;
  SetLength(Result, h, w);
  for y := 0 to h - 1 do
    for x := 0 to w - 1 do begin
      x0 := Max(x - DENSITY_REACH, 0);
      y0 := Max(y - DENSITY_REACH, 0);
      x1 := Min(x + DENSITY_REACH + 1, w);
      y1 := Min(y + DENSITY_REACH + 1, h);
      i := (x1 - x0) * (y1 - y0) * oversample * oversample;
      Result[y][x] := (sums[y1][x1] - sums[y0][x1] - sums[y1][x0] + sums[y0][x0]) / (i * middle);
    end;
end;

function PlaceLevel(value: double): double;
begin
  if value > 0 then Result := 100 * value / (1 + value) else Result := 0;
end;

function BuildShapes(buckets: TBucketArray; oversample: integer): TDepthArray;
var
  sums, squares: array of array of double;
  x, y, w, h, n, x0, x1, y0, y1: integer;
  line, square, mean, more: double;
begin
  Result := nil;
  if Length(buckets) = 0 then exit;
  h := (Length(buckets) + oversample - 1) div oversample;
  w := (Length(buckets[0]) + oversample - 1) div oversample;
  SetLength(sums, h + 1, w + 1);
  SetLength(squares, h + 1, w + 1);
  for y := 0 to High(buckets) do
    for x := 0 to High(buckets[0]) do
      sums[y div oversample + 1][x div oversample + 1] := sums[y div oversample + 1][x div oversample + 1] + buckets[y][x].Count;
  for y := 1 to h do begin
    line := 0;
    square := 0;
    for x := 1 to w do begin
      square := square + Sqr(sums[y][x]);
      line := line + sums[y][x];
      sums[y][x] := sums[y - 1][x] + line;
      squares[y][x] := squares[y - 1][x] + square;
    end;
  end;
  SetLength(Result, h, w);
  for y := 0 to h - 1 do
    for x := 0 to w - 1 do begin
      x0 := Max(x - SHAPES_REACH, 0);
      y0 := Max(y - SHAPES_REACH, 0);
      x1 := Min(x + SHAPES_REACH + 1, w);
      y1 := Min(y + SHAPES_REACH + 1, h);
      n := (x1 - x0) * (y1 - y0);
      mean := (sums[y1][x1] - sums[y0][x1] - sums[y1][x0] + sums[y0][x0]) / n;
      if mean <= 0 then continue;
      // the variance of a number of points is that number
      more := (squares[y1][x1] - squares[y0][x1] - squares[y1][x0] + squares[y0][x0]) / n - Sqr(mean) - mean;
      if more > 0 then Result[y][x] := Sqrt(more) / mean;
    end;
end;

function BalancedStrength(density: double; balance: integer): double;
var
  part: double;
begin
  Result := 1;
  if balance = 0 then exit;
  part := Sqr(EnsureRange(density, 0, 1e6));
  if balance > 0 then part := 1 / (1 + part)
  else part := part / (1 + part);
  if part <= 0 then Result := 0
  else Result := Power(part, Abs(balance) / 50);
end;

{ TNoiseJob }

constructor TNoiseJob.Create(ABuckets: TBucketArray; const ADepths: TDepthGuide; w, h: integer; const noise: TNoiseSettings; oversample: integer);
var
  x, y, i, dx, dy: integer;
  line, radius, d, total: double;
begin
  buckets := ABuckets;
  whole := ABuckets;
  width := w;
  height := h;
  keep := noise.Detail / 100;
  uniform := noise.Params[npUniform] / 100;
  usual := Min(noise.Params[npSpread] * oversample, 100);
  enough := Min(1.5 * oversample, usual / 2);
  maxRadius := Min(noise.WidestDisc * oversample, 100);   // the kernels of wider discs would be huge
  // the default of 16 points lowers the grain to a quarter and leaves the thin lines
  needed := noise.Params[npPoints];
  narrowest := Min(Round(noise.Params[npMinimum] / 10 * oversample * STEPS), Round(usual * STEPS));

  cell := ADepths.Cell;
  if (ADepths.Density = nil) and (ADepths.Zone = nil) then cell := oversample;     // the amount alone: nobody has made a guide
  if noise.Local and ((ADepths.Density <> nil) or (ADepths.Zone <> nil) or (noise.Amount < 100)) then begin
    SetLength(strength, (height + cell - 1) div cell, (width + cell - 1) div cell);
    for y := 0 to High(strength) do
      for x := 0 to High(strength[0]) do strength[y][x] := ADepths.Strength(x, y, noise.Balance) * noise.Part;
  end;

  deep := noise.InDepth and (ADepths.Mean <> nil);
  if deep then begin
    depths := ADepths;
    tolerance := ToleranceOf(noise);
    BuildDecay(decay);
    SetLength(place, width);
    for x := 0 to width - 1 do place[x] := x div depths.Cell;
    SetLength(counts, height, width);
    for y := 0 to height - 1 do
      for x := 0 to width - 1 do counts[y][x] := buckets[y][x].Count;
  end
  else
    SetLength(sums, height + 1, width + 1);
  if not deep then for y := 0 to height - 1 do begin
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

function TNoiseJob.Alike(own, spread, other, otherSpread: single): single;
var
  d: single;
begin
  d := DepthStep(own, spread, other, otherSpread, tolerance);
  if d < DECAY_STEPS then Result := decay[Trunc(d)]
  else Result := 0;
end;

// points on the sides of the square, as many as they are at the distance of the middle
function TNoiseJob.RingAround(x, y, r: integer): double;
var
  own, spread: single;
  row, column, step: integer;
  mean, spreads: PSingle;
begin
  Result := 0;
  own := depths.Mean[y div depths.Cell][place[x]];
  spread := depths.Spread[y div depths.Cell][place[x]];
  for row := Max(y - r, 0) to Min(y + r, height - 1) do begin
    mean := @depths.Mean[row div depths.Cell][0];
    spreads := @depths.Spread[row div depths.Cell][0];
    if Abs(row - y) = r then step := 1 else step := 2 * r;
    column := x - r;
    while column <= x + r do begin
      if (column >= 0) and (column < width) and (counts[row][column] > 0) then
        Result := Result + counts[row][column] * Alike(own, spread, mean[place[column]], spreads[place[column]]);
      inc(column, step);
    end;
  end;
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

// The disc for a bucket with "count" points. r is where the last search ended: a good start for the next one.
function TNoiseBand.Kernel(x, y: integer; count: double; var r: integer): integer;
var
  inside, before, radius, part: double;
begin
  Result := 0;
  if count < job.needed then begin
    // smallest square around the point with enough points
    if job.deep then begin
      r := 0;
      inside := count;
    end
    else begin
      while (r > 0) and (job.CountAround(x, y, r) >= job.needed) do dec(r);
      inside := job.CountAround(x, y, r);
    end;
    before := inside;
    while (inside < job.needed) and (r < job.maxRadius) do begin
      inc(r);
      before := inside;
      if job.deep then inside := inside + job.RingAround(x, y, r)
      else inside := job.CountAround(x, y, r);
    end;
    if inside < job.needed then Result := High(job.kernels)
    else if inside > before then Result := Round((r - 1 + (job.needed - before) / (inside - before)) * STEPS)
    else Result := r * STEPS;
    if job.uniform > 0 then begin
      // The wider the disc had to be, the fewer the points are: there it gathers many more of them, up to nine times as
      // many, or each one would be seen as a spot
      radius := Result / STEPS;
      part := EnsureRange((radius - job.enough) / Max(1, job.usual * (1 - 0.6 * job.uniform) - job.enough), 0, 1);
      part := job.uniform * part * part * (3 - 2 * part);
      Result := Round((Min(radius, job.usual) * (1 - part) + radius * UNIFORM_WIDER * part) * STEPS);
    end;
  end;
  Result := EnsureRange(Result, job.narrowest, High(job.kernels));
  if job.strength <> nil then Result := Round(Result * job.strength[y div job.cell][x div job.cell]);
end;

// The same disc, where what is at another distance receives less. All the points stay in the picture.
procedure TNoiseBand.SpreadInDepth(x, y, k: integer; const source: TBucket);
var
  dy, dx, dx0, dx1: integer;
  own, spread, w, total: single;
  target: PBucket;
  mean, spreads, factor: PSingle;
begin
  own := job.depths.Mean[y div job.depths.Cell][job.place[x]];
  spread := job.depths.Spread[y div job.depths.Cell][job.place[x]];
  with job.kernels[k] do begin
    total := 1;
    for dy := Max(-half, -y) to Min(half, job.height - 1 - y) do begin
      dx0 := Max(-span[dy + half], -x);
      dx1 := Min(span[dy + half], job.width - 1 - x);
      if dx0 > dx1 then continue;
      mean := @job.depths.Mean[(y + dy) div job.depths.Cell][0];
      spreads := @job.depths.Spread[(y + dy) div job.depths.Cell][0];
      factor := @weight[dy + half][dx0 + half];
      for dx := dx0 to dx1 do begin
        total := total - factor^ * (1 - job.Alike(own, spread, mean[job.place[x + dx]], spreads[job.place[x + dx]]));
        inc(factor);
      end;
    end;
    total := 1 / Max(total, weight[half][half]);     // the middle always receives its part
    for dy := Max(-half, first - y) to Min(half, last - 1 - y) do begin
      dx0 := Max(-span[dy + half], -x);
      dx1 := Min(span[dy + half], job.width - 1 - x);
      if dx0 > dx1 then continue;
      target := @ring[(y + dy) mod Length(ring)][x + dx0];
      mean := @job.depths.Mean[(y + dy) div job.depths.Cell][0];
      spreads := @job.depths.Spread[(y + dy) div job.depths.Cell][0];
      factor := @weight[dy + half][dx0 + half];
      for dx := dx0 to dx1 do begin
        w := factor^ * job.Alike(own, spread, mean[job.place[x + dx]], spreads[job.place[x + dx]]) * total;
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

procedure TNoiseBand.Spread(y: integer; row: PBucket);
var
  x, r, dy, dx0, dx1, dx, n, k: integer;
  w, count: double;
  source: TBucket;
  target: PBucket;
  factor: PSingle;
begin
  r := 0;
  n := Length(ring);
  for x := 0 to job.width - 1 do begin
    source := row[x];
    if source.Count <= 0 then continue;
    if job.whole = job.buckets then count := source.Count
    else count := job.whole[y][x].Count;
    k := Kernel(x, y, count, r);

    if k = 0 then begin
      if (y < first) or (y >= last) then continue;
      target := @ring[y mod n][x];
      target.Red := target.Red + source.Red;
      target.Green := target.Green + source.Green;
      target.Blue := target.Blue + source.Blue;
      target.Count := target.Count + source.Count;
      continue;
    end;
    if job.deep then begin
      SpreadInDepth(x, y, k, source);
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
    Breathe;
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
    WaitOnly(threads[i]);
    if (threads[i].FatalException is Exception) and (problem = '') then
      problem := Exception(threads[i].FatalException).Message;
    threads[i].Free;
  end;
  if problem <> '' then raise Exception.Create(what + ': ' + problem);
end;

procedure ReduceBuckets(buckets: TBucketArray; const depths: TDepthGuide; width, height: integer; const noise: TNoiseSettings;
  oversample, threads: integer);
begin
  ReduceBuckets(buckets, [], depths, width, height, noise, oversample, threads);
end;

type
  // a layer over what is already there
  TLayerBand = class(TThread)
    first, last, cell, width: integer;
    target, source: array of TBucketArray;
    part: TDepthArray;
    procedure Execute; override;
  end;

procedure TLayerBand.Execute;
var
  x, y, k: integer;
  w: single;
  t, s: PBucket;
begin
  SetExceptionMask([exInvalidOp, exDenormalized, exZeroDivide, exOverflow, exUnderflow, exPrecision]);
  for k := 0 to High(target) do
    for y := first to last - 1 do begin
      Breathe;
      t := @target[k][y][0];
      s := @source[k][y][0];
      for x := 0 to width - 1 do begin
        w := part[y div cell][x div cell];
        if w >= 1 then t^ := s^
        else if w > 0 then begin
          t.Red := t.Red + (s.Red - t.Red) * w;
          t.Green := t.Green + (s.Green - t.Green) * w;
          t.Blue := t.Blue + (s.Blue - t.Blue) * w;
          t.Count := t.Count + (s.Count - t.Count) * w;
        end;
        inc(t);
        inc(s);
      end;
    end;
end;

// Each layer reduces the points as they were, and then only its places are taken from it
procedure ReduceByLayers(buckets: TBucketArray; const parts: array of TBucketArray; const depths: TDepthGuide; width, height: integer;
  const noise: TNoiseSettings; oversample, threads: integer);
var
  before, work: array of TBucketArray;
  part: TDepthArray;
  bands: TThreads;
  own: TNoiseSettings;
  band: TLayerBand;
  i, k, x, y, n: integer;
  most: single;

  function CopyOf(const source: TBucketArray): TBucketArray;
  var
    y: integer;
  begin
    Result := nil;
    SetLength(Result, Length(source));
    for y := 0 to High(source) do Result[y] := Copy(source[y]);
  end;

begin
  SetLength(before, 1 + Length(parts));
  before[0] := CopyOf(buckets);
  for k := 0 to High(parts) do before[k + 1] := CopyOf(parts[k]);
  ReduceBuckets(buckets, parts, depths, width, height, noise.Ground, oversample, threads);
  if (depths.Density = nil) or (depths.Shapes = nil) then exit;
  SetLength(part, Length(depths.Density), Length(depths.Density[0]));
  SetLength(work, Length(before));
  for i := 0 to noise.LayerCount - 1 do begin
    most := 0;
    for y := 0 to High(part) do
      for x := 0 to High(part[0]) do begin
        part[y][x] := noise.Layers[i].Part(PlaceLevel(depths.Density[y][x]), PlaceLevel(depths.Shapes[y][x]));
        if part[y][x] > most then most := part[y][x];
      end;
    if most = 0 then continue;
    for k := 0 to High(before) do
      if i = noise.LayerCount - 1 then work[k] := before[k] else work[k] := CopyOf(before[k]);
    own := noise.LayerSettings(i);
    if own.Active then ReduceBuckets(work[0], Copy(work, 1, Length(work)), depths, width, height, own, oversample, threads);
    n := BandCount(height, 1, threads);
    SetLength(bands, n);
    for k := 0 to n - 1 do begin
      band := TLayerBand.Create(true);
      band.first := int64(height) * k div n;
      band.last := int64(height) * (k + 1) div n;
      band.cell := oversample;
      band.width := width;
      band.part := part;
      SetLength(band.target, Length(work));
      SetLength(band.source, Length(work));
      band.target[0] := buckets;
      for x := 0 to High(parts) do band.target[x + 1] := parts[x];
      for x := 0 to High(work) do band.source[x] := work[x];
      bands[k] := band;
    end;
    RunAll(bands, 'noise reduction');
  end;
end;

procedure ReduceBuckets(buckets: TBucketArray; const parts: array of TBucketArray; const depths: TDepthGuide; width, height: integer;
  const noise: TNoiseSettings; oversample, threads: integer);
var
  job: TNoiseJob;
  bands: TThreads;
  i, n, turn: integer;
begin
  if not noise.OnBuckets or not noise.Active or (width < 1) or (height < 1) then exit;
  if noise.Layered then begin
    ReduceByLayers(buckets, parts, depths, width, height, noise, oversample, threads);
    exit;
  end;
  if noise.Method = nmStatistical then begin
    ReduceByStatistics(buckets, parts, depths, width, height, noise.Applied, oversample, threads);
    exit;
  end;
  job := TNoiseJob.Create(buckets, depths, width, height, noise.Applied, oversample);
  try
    n := BandCount(height, 2 * job.maxRadius, threads);
    SetLength(bands, n);
    // the total is the last one, because the others need it as it was
    for turn := 0 to Length(parts) do begin
      if turn < Length(parts) then job.buckets := parts[turn] else job.buckets := buckets;
      for i := 0 to n - 1 do
        bands[i] := TNoiseBand.Create(job, int64(height) * i div n, int64(height) * (i + 1) div n);
      RunAll(bands, 'adaptive density');
    end;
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
  TPixelStage = (psGuide, psSpeckles, psSpots, psRims, psFilter);

  TPixelJob = class
    source, target: TNoisePixels;    // with the border
    removed: array of array of boolean;   // spots of another colour
    guide: TGuide;                   // the pixels as they will be seen, 0 to 1
    width, height, border: integer;  // without the border
    noise: TNoiseSettings;
    gamma, vibrancy: double;
    background: TNoiseColor;         // 0 to 1; black if the picture is transparent
    radius: integer;
    deep: boolean;
    depths: TDepthGuide;             // with the border
    tolerance: single;
    decay: TDecay;
    function DepthBetween(x0, y0, x1, y1: integer): single;
    procedure Run(stage: TPixelStage; first, last, threads: integer);
  end;

  TPixelBand = class(TThread)
    job: TPixelJob;
    stage: TPixelStage;
    first, last: integer;            // rows, last excluded; negative ones are in the border
    procedure BuildGuide;
    procedure RemoveSpeckles;
    function ColorAround(x, y, r: integer): TGuidePixel;
    procedure TakeAround(x, y, r: integer);
    procedure RemoveSpots;
    procedure RemoveRims;
    procedure NonLocalMeans;
    procedure Bilateral;
    procedure Median;
    procedure Execute; override;
  end;

function TPixelJob.DepthBetween(x0, y0, x1, y1: integer): single;
begin
  Result := DepthStep(depths.Mean[y0][x0], depths.Spread[y0][x0], depths.Mean[y1][x1], depths.Spread[y1][x1], tolerance);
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
    psSpots: RemoveSpots;
    psRims: RemoveRims;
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
    for x := Rested(0) to job.width + 2 * job.border - 1 do begin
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
    for x := Rested(2) to job.width + 2 * job.border - 3 do begin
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

// The value in the middle, without putting them all in order
function MiddleValue(var a: array of single; n: integer): single;
var
  low, high, i, j, k: integer;
  pivot, t: single;
begin
  k := n div 2;
  low := 0;
  high := n - 1;
  while low < high do begin
    pivot := a[(low + high) div 2];
    i := low;
    j := high;
    repeat
      while a[i] < pivot do inc(i);
      while a[j] > pivot do dec(j);
      if i <= j then begin
        t := a[i];
        a[i] := a[j];
        a[j] := t;
        inc(i);
        dec(j);
      end;
    until i > j;
    if k <= j then high := j
    else if k >= i then low := i
    else break;
  end;
  Result := a[k];
end;

const
  WIDEST = 2 * (MAX_SPOT_SIZE + 1) + 1;

function TPixelBand.ColorAround(x, y, r: integer): TGuidePixel;
var
  v: array[0..WIDEST * WIDEST - 1] of single;
  c, n, dx, dy: integer;
  row: ^TGuidePixel;
begin
  for c := 0 to 2 do begin
    n := 0;
    for dy := -r to r do begin
      row := @job.guide[y + dy][x - r];
      for dx := -r to r do begin
        v[n] := row^[c];
        inc(row);
        inc(n);
      end;
    end;
    Result[c] := MiddleValue(v, n);
  end;
end;

procedure TPixelBand.TakeAround(x, y, r: integer);
var
  v: array[0..WIDEST * WIDEST - 1] of single;
  c, n, dx, dy: integer;
begin
  for c := 0 to 3 do begin
    n := 0;
    for dy := -r to r do
      for dx := -r to r do begin
        v[n] := job.source[y + dy][x + dx][c];
        inc(n);
      end;
    job.target[y][x][c] := MiddleValue(v, n);
  end;
end;

// A spot is a group of pixels next to each other that are nearer to the colour of the one in the middle than to that
// of the surroundings. If it reaches the sides of the window it is a line, or a part of a shape, and is left alone.
procedure TPixelBand.RemoveSpots;
var
  x, y, dx, dy, c, n, r, count, place, next, side, turn: integer;
  around: TGuidePixel;
  own: TGuidePixel;
  seen: array[0..WIDEST * WIDEST - 1] of boolean;
  queue: array[0..WIDEST * WIDEST - 1] of integer;
  limit, away, a, b: single;
  shape: boolean;
begin
  r := job.noise.SpotSize + 1;
  side := 2 * r + 1;
  limit := 0.4 * Sqr(1 - job.noise.Spots / 100) + 0.02;
  for y := first + job.border to last + job.border - 1 do
    for x := Rested(r) to job.width + 2 * job.border - 1 - r do begin
      own := job.guide[y][x];
      around := ColorAround(x, y, r);
      away := 0;
      for c := 0 to 2 do away := Max(away, Abs(own[c] - around[c]));
      if away < limit then continue;

      FillChar(seen, SizeOf(seen), 0);
      queue[0] := r * side + r;
      seen[queue[0]] := true;
      count := 1;
      next := 0;
      shape := false;
      while (next < count) and not shape do begin
        place := queue[next];
        inc(next);
        dy := place div side - r;
        dx := place mod side - r;
        if (Abs(dx) = r) or (Abs(dy) = r) then begin
          shape := true;
          break;
        end;
        for turn := 0 to 3 do begin
          case turn of
            0: n := place - 1;
            1: n := place + 1;
            2: n := place - side;
            else n := place + side;
          end;
          if seen[n] then continue;
          seen[n] := true;
          a := 0;
          b := 0;
          for c := 0 to 2 do begin
            a := a + Sqr(job.guide[y + n div side - r][x + n mod side - r][c] - own[c]);
            b := b + Sqr(job.guide[y + n div side - r][x + n mod side - r][c] - around[c]);
          end;
          if a >= b then continue;
          queue[count] := n;
          inc(count);
        end;
      end;
      if shape then continue;

      job.removed[y][x] := true;
      TakeAround(x, y, r);
    end;
end;

// The soft edge of a removed spot, which would remain as a ring: what is next to it and tends to its colour
procedure TPixelBand.RemoveRims;
var
  x, y, dx, dy, c, r, reach: integer;
  around: TGuidePixel;
  known: boolean;
  same: single;
begin
  r := job.noise.SpotSize + 1;
  reach := 1 + job.noise.SpotSize div 4;
  for y := first + job.border to last + job.border - 1 do
    for x := Rested(r) to job.width + 2 * job.border - 1 - r do begin
      if job.removed[y][x] then continue;
      known := false;
      same := 0;
      for dy := -reach to reach do
        for dx := -reach to reach do begin
          if (same > 0) or not job.removed[y + dy][x + dx] then continue;
          if not known then around := ColorAround(x, y, r);
          known := true;
          for c := 0 to 2 do
            same := same + (job.guide[y][x][c] - around[c]) * (job.guide[y + dy][x + dx][c] - around[c]);
        end;
      if same > 0 then TakeAround(x, y, r);
    end;
end;

// Average of the pixels whose surroundings look alike, wherever they are in the window
procedure TPixelBand.NonLocalMeans;
var
  x, y, row, dx, dy, r, w, b, i, half, side: integer;
  diff: array of single;
  lines: array of array of single;     // differences of the last rows, each already summed along x
  near: array of single;
  sum: array of array of single;
  total: TNoisePixels;
  h, scale, d, weight: single;
  running: double;
  p, q: ^TGuidePixel;
  t, s: ^TNoisePixel;
  zp, zq, vp, vq: PSingle;
begin
  r := job.radius;
  w := job.width;
  b := job.border;
  half := job.noise.Params[npPatch];
  side := 2 * half + 1;
  h := 0.01 + 0.24 * Power(job.noise.Params[npStrength] / 100, 1.5);
  scale := 1 / (3 * side * side * h * h) * (DECAY_STEPS / DECAY_END);
  SetLength(diff, w + 2 * half);
  SetLength(lines, side, w);
  SetLength(near, w);
  SetLength(sum, last - first, w);
  SetLength(total, last - first, w);
  zp := nil;
  zq := nil;
  vp := nil;
  vq := nil;

  for dy := -r to r do
    for dx := -r to r do
      for y := first - half to last - 1 + half do begin
        Breathe;
        // squared differences between this row and the shifted one
        p := @job.guide[y + b][b - half];
        q := @job.guide[y + dy + b][b - half + dx];
        for x := 0 to High(diff) do begin
          diff[x] := Sqr(p^[0] - q^[0]) + Sqr(p^[1] - q^[1]) + Sqr(p^[2] - q^[2]);
          inc(p); inc(q);
        end;
        running := 0;
        for x := 0 to side - 2 do running := running + diff[x];
        i := (y + side) mod side;
        for x := 0 to w - 1 do begin
          running := running + diff[x + side - 1];
          lines[i][x] := running;
          running := running - diff[x];
        end;
        row := y - half;
        if row < first then continue;
        // all the lines around this row are ready
        for x := 0 to w - 1 do near[x] := lines[0][x] + lines[1][x] + lines[2][x];
        for i := 3 to side - 1 do
          for x := 0 to w - 1 do near[x] := near[x] + lines[i][x];
        s := @job.source[row + dy + b][b + dx];
        t := @total[row - first][0];
        if job.deep then begin
          zp := @job.depths.Mean[row + b][b];
          zq := @job.depths.Mean[row + dy + b][b + dx];
          vp := @job.depths.Spread[row + b][b];
          vq := @job.depths.Spread[row + dy + b][b + dx];
        end;
        for x := 0 to w - 1 do begin
          d := near[x] * scale;
          if zp <> nil then d := d + DepthStep(zp[x], vp[x], zq[x], vq[x], job.tolerance);
          if d < DECAY_STEPS then begin
            weight := job.decay[Max(0, Trunc(d))];
            t^[0] := t^[0] + weight * s^[0];
            t^[1] := t^[1] + weight * s^[1];
            t^[2] := t^[2] + weight * s^[2];
            t^[3] := t^[3] + weight * s^[3];
            sum[row - first][x] := sum[row - first][x] + weight;
          end;
          inc(s); inc(t);
        end;
      end;

  for y := first to last - 1 do
    for x := Rested(0) to w - 1 do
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
    for dx := -r to r do near[dy + r][dx + r] := Exp(-(dx * dx + dy * dy) / (2 * Sqr(r * job.noise.Params[npFalloff] / 100)));
  d := 0.01 + 0.12 * Power(job.noise.Params[npStrength] / 100, 1.5);
  scale := 1 / (2 * d * d) * (DECAY_STEPS / DECAY_END);

  for y := first to last - 1 do
    for x := Rested(0) to job.width - 1 do begin
      total := Default(TNoisePixel);
      sum := 0;
      p := @soft[y - first + r][x + r];
      for dy := -r to r do begin
        q := @soft[y - first + r + dy][x];
        s := @job.source[y + dy + b][x - r + b];
        for dx := 0 to 2 * r do begin
          d := (Sqr(p^[0] - q^[0]) + Sqr(p^[1] - q^[1]) + Sqr(p^[2] - q^[2])) * scale;
          if job.deep then d := d + job.DepthBetween(x + b, y + b, x - r + dx + b, y + dy + b);
          if d < DECAY_STEPS then begin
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

// The middle one of n values, without sorting everything. Their order changes.
function MiddleOf(var v: array of single; n: integer): single;
var
  lo, hi, l, h: integer;
  pivot, t: single;
begin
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
  Result := v[n div 2];
end;

procedure TPixelBand.Median;
var
  x, y, dx, dy, r, b, i, n: integer;
  v: array of single;
  near: array of TPoint;       // the pixels of the window at the same distance as the middle one
  own, limit: single;

  function Light(const p: TGuidePixel): single;
  begin
    Result := p[0] + p[1] + p[2];
  end;

begin
  r := job.radius;
  b := job.border;
  limit := 1.5 * Sqr(job.noise.Params[npThreshold] / 100);
  SetLength(v, Sqr(2 * r + 1));
  SetLength(near, Sqr(2 * r + 1));
  for y := first to last - 1 do
    for x := Rested(0) to job.width - 1 do begin
      n := 0;
      for dy := y - r + b to y + r + b do
        for dx := x - r + b to x + r + b do begin
          // two tolerances, where the other methods give nearly no weight
          if job.deep and (job.DepthBetween(x + b, y + b, dx, dy) > 2 * DECAY_STEPS / DECAY_END) then continue;
          near[n].X := dx;
          near[n].Y := dy;
          inc(n);
        end;
      if limit > 0 then begin
        own := Light(job.guide[y + b][x + b]);
        for i := 0 to n - 1 do v[i] := Light(job.guide[near[i].Y][near[i].X]);
        if Abs(MiddleOf(v, n) - own) <= limit then continue;     // the target already has the original
      end;
      for i := 0 to 3 do begin
        for dx := 0 to n - 1 do v[dx] := job.source[near[dx].Y][near[dx].X][i];
        job.target[y + b][x + b][i] := MiddleOf(v, n);
      end;
    end;
end;

procedure ReducePixels(pixels: TNoisePixels; const depths: TDepthGuide; width, height, border: integer; const noise: TNoiseSettings;
  gamma, vibrancy: double; const background: TNoiseColor; threads: integer);
var
  job: TPixelJob;
  original: TNoisePixels;
  x, y, c, inner: integer;
  balanced: boolean;
  kept: double;

  function CopyOf(const a: TNoisePixels): TNoisePixels;
  var
    n: integer;
  begin
    SetLength(Result, Length(a));
    for n := 0 to High(a) do Result[n] := Copy(a[n]);
  end;

begin
  if not noise.OnPixels or not noise.Active or (width < 1) or (height < 1) then exit;
  if noise.Amount > 100 then begin
    ReducePixels(pixels, depths, width, height, border, noise.Applied, gamma, vibrancy, background, threads);
    exit;
  end;
  job := TPixelJob.Create;
  try
    job.width := width;
    job.height := height;
    job.border := border;
    job.noise := noise;
    job.gamma := gamma;
    job.vibrancy := EnsureRange(vibrancy, 0, 1);
    job.background := background;
    job.radius := noise.Params[npRadius];
    BuildDecay(job.decay);
    job.deep := noise.InDepth and (depths.Mean <> nil);
    job.depths := depths;
    job.tolerance := ToleranceOf(noise);
    original := nil;
    balanced := noise.Local and ((depths.Density <> nil) or (depths.Zone <> nil) or (noise.Amount < 100));
    if (noise.Detail > 0) or balanced then original := CopyOf(pixels);
    SetLength(job.guide, height + 2 * border, width + 2 * border);
    job.source := pixels;
    job.Run(psGuide, -border, height + border, threads);

    inner := border;
    if noise.Speckles > 0 then begin
      job.target := CopyOf(pixels);
      dec(inner, 2);             // the outermost pixels have no surroundings
      job.Run(psSpeckles, -inner, height + inner, threads);
      job.source := job.target;
      job.Run(psGuide, -border, height + border, threads);
    end;
    if noise.Spots > 0 then begin
      SetLength(job.target, 0);
      job.target := CopyOf(job.source);
      dec(inner, noise.SpotSize + 1);
      SetLength(job.removed, Length(pixels), Length(pixels[0]));
      job.Run(psSpots, -inner, height + inner, threads);
      job.Run(psRims, -inner, height + inner, threads);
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
        if original = nil then continue;
        kept := noise.Detail / 100;
        if balanced then kept := 1 - (1 - kept) * depths.Strength(x, y, noise.Balance) * noise.Part;
        if kept >= 1 then pixels[y][x] := original[y][x]     // without rounding
        else for c := 0 to 3 do pixels[y][x][c] := pixels[y][x][c] + (original[y][x][c] - pixels[y][x][c]) * kept;
      end;
  finally
    job.Free;
  end;
end;

end.
