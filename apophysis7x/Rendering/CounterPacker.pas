{ Compression of the counters of a render, without losses.

  General purpose compressors do not know what they are reading. Here it is known: the number of points of a place
  is a noisy version of what its neighbours have, their colour is a mean that does not change much, and red, green
  and blue go together, because they come from the same gradient. Each value is foreseen from those already written
  (above and at the left), and only the error is written, with an arithmetic coder that learns how large the errors
  are in each situation.

  The same procedures write and read: "Bit" returns the bit it was given, or the one that was written there. All the
  forecasts are made with whole numbers, so every computer makes the same ones.

  The rows are packed in bands that do not depend on each other, for the threads and to read only some of them. }
unit CounterPacker;

{$mode delphi}{$H+}{$pointermath on}{$Q-}{$R-}

interface

uses
  SysUtils, RenderingCommon, ColorReactions;

type
  // Rows of all that is known about the points of a picture: the counters, the distances if they are needed and
  // the points of each group if the flame has reactions
  TRowPlanes = record
    Buckets: TBucketArray;
    Depths: TDepthArray;
    Layers: TReactionLayers;
    function Count: integer;
    function ItemSize(plane: integer): integer;
    function RowSize(width: integer): int64;          // of all the planes
    function Row(plane, y: integer): pointer;
    function Text: string;                            // which planes there are
    function Part(first, rows: integer): TRowPlanes;  // the same rows, not a copy
    function Empty(rows, width: integer): TRowPlanes; // new ones, with the same planes
  end;

  TByteRows = array of PByte;

  EPacked = class(Exception);

function PackRows(const planes: TRowPlanes; first, rows, width: integer): TBytes;
procedure UnpackRows(const data: TBytes; const planes: TRowPlanes; first, rows, width: integer);
// rows of bytes, "step" for each pixel: the finished part of a picture
function PackPixels(const rows: TByteRows; width, step: integer): TBytes;
procedure UnpackPixels(const data: TBytes; const rows: TByteRows; width, step: integer);

implementation

uses
  Math;

{ TRowPlanes }

function TRowPlanes.Count: integer;
begin
  Result := 1 + Ord(Depths <> nil) + Length(Layers.Buckets) + Length(Layers.Index);
end;

function TRowPlanes.ItemSize(plane: integer): integer;
begin
  if plane = 0 then exit(SizeOf(TBucket));
  dec(plane);
  if Depths <> nil then begin
    if plane = 0 then exit(SizeOf(single));
    dec(plane);
  end;
  if plane < Length(Layers.Buckets) then Result := SizeOf(TBucket) else Result := SizeOf(double);
end;

function TRowPlanes.RowSize(width: integer): int64;
var
  i: integer;
begin
  Result := 0;
  for i := 0 to Count - 1 do inc(Result, int64(width) * ItemSize(i));
end;

function TRowPlanes.Row(plane, y: integer): pointer;
begin
  if plane = 0 then exit(@Buckets[y][0]);
  dec(plane);
  if Depths <> nil then begin
    if plane = 0 then exit(@Depths[y][0]);
    dec(plane);
  end;
  if plane < Length(Layers.Buckets) then Result := @Layers.Buckets[plane][y][0]
  else Result := @Layers.Index[plane - Length(Layers.Buckets)][y][0];
end;

function TRowPlanes.Text: string;
var
  i: integer;
begin
  Result := '';
  for i := 0 to Count - 1 do Result := Result + IntToStr(ItemSize(i)) + ',';
end;

function TRowPlanes.Part(first, rows: integer): TRowPlanes;
var
  i: integer;
begin
  Result.Buckets := Copy(Buckets, first, rows);
  Result.Depths := Copy(Depths, first, rows);
  Result.Layers := Layers;
  Result.Layers.Buckets := Copy(Layers.Buckets);
  for i := 0 to High(Layers.Buckets) do Result.Layers.Buckets[i] := Copy(Layers.Buckets[i], first, rows);
  Result.Layers.Index := Copy(Layers.Index);
  for i := 0 to High(Layers.Index) do Result.Layers.Index[i] := Copy(Layers.Index[i], first, rows);
end;

function TRowPlanes.Empty(rows, width: integer): TRowPlanes;
begin
  Result.Buckets := nil;
  Result.Depths := nil;
  Result.Layers := Layers;
  Result.Layers.Buckets := nil;
  Result.Layers.Index := nil;
  SetLength(Result.Buckets, rows, width);
  if Depths <> nil then SetLength(Result.Depths, rows, width);
  SetLength(Result.Layers.Buckets, Length(Layers.Buckets), rows, width);
  SetLength(Result.Layers.Index, Length(Layers.Index), rows, width);
end;

///////////////////////////////////////////////////////////////////////////////

const
  // probabilities of a number: how many bits it has, then the first ones after the highest
  LENGTHS = 40;
  NUMBER = LENGTHS + 32 * 8;
  SMALL_LEVELS = 16;        // counters that are written as they are, by how many points are expected
  LEVELS = 128;
  CELLS = 64;               // colours that have their own proportions between red, green and blue
  MOST = int64(1) shl 34;   // points of a counter; more than this is written without a forecast
  DEPTH_STEPS = 4096;
  DEPTH_ZERO = 16 * DEPTH_STEPS;

  // where the probabilities of each thing begin
  C_LOW = 0;
  C_FLAGS = 64;
  C_SMALL = C_FLAGS + 1024;
  C_COUNT = C_SMALL + SMALL_LEVELS * 4 * NUMBER;
  C_SIGN = C_COUNT + LEVELS * NUMBER;
  C_COLOR = C_SIGN + 64;
  C_END = C_COLOR + 4 * LEVELS * NUMBER;

type
  TNumbers = array of int64;

  TCoder = class
  private
    FWriting: boolean;
    FLow, FHigh, FCode: cardinal;
    FData: TBytes;
    FAt: integer;
    // two estimates, one that follows the changes and one that is precise
    FFast, FSlow: array of word;
    procedure PutByte(b: byte);
    function NextByte: byte;
  public
    constructor Create(sizes: integer);                          // to write
    constructor CreateFrom(const data: TBytes; sizes: integer);  // to read
    function Bit(place, value: integer): integer;
    function Num(place: integer; value: int64): int64;           // from 0 up
    function Signed(place, sign: integer; value: int64): int64;
    function Finish: TBytes;
  end;

{ TCoder }

constructor TCoder.Create(sizes: integer);
var
  i: integer;
begin
  inherited Create;
  FWriting := true;
  FHigh := $FFFFFFFF;
  SetLength(FFast, sizes);
  SetLength(FSlow, sizes);
  for i := 0 to sizes - 1 do begin
    FFast[i] := 32768;
    FSlow[i] := 32768;
  end;
end;

constructor TCoder.CreateFrom(const data: TBytes; sizes: integer);
var
  i: integer;
begin
  Create(sizes);
  FWriting := false;
  FData := data;
  for i := 1 to 4 do FCode := (FCode shl 8) or NextByte;
end;

procedure TCoder.PutByte(b: byte);
begin
  if FAt = Length(FData) then SetLength(FData, Max(65536, FAt + FAt div 2));
  FData[FAt] := b;
  inc(FAt);
end;

function TCoder.NextByte: byte;
begin
  // the last zeros are not written
  if FAt < Length(FData) then Result := FData[FAt] else Result := 0;
  if FAt > Length(FData) + 16 then raise EPacked.Create('packed data ended');
  inc(FAt);
end;

function TCoder.Bit(place, value: integer): integer;
var
  p, middle: cardinal;
begin
  p := (cardinal(FFast[place]) + FSlow[place]) shr 1;
  if p < 24 then p := 24 else if p > 65512 then p := 65512;
  middle := FLow + cardinal((qword(FHigh - FLow) * p) shr 16);
  if FWriting then Result := value
  else Result := Ord(FCode <= middle);
  if Result <> 0 then begin
    FHigh := middle;
    inc(FFast[place], (65535 - FFast[place]) shr 4);
    inc(FSlow[place], (65535 - FSlow[place]) shr 7);
  end
  else begin
    FLow := middle + 1;
    dec(FFast[place], FFast[place] shr 4);
    dec(FSlow[place], FSlow[place] shr 7);
  end;
  while (FLow xor FHigh) and $FF000000 = 0 do begin
    if FWriting then PutByte(FHigh shr 24) else FCode := (FCode shl 8) or NextByte;
    FLow := FLow shl 8;
    FHigh := (FHigh shl 8) or 255;
  end;
end;

function TCoder.Num(place: integer; value: int64): int64;
var
  bits, i, node, tree, b: integer;
begin
  inc(value);
  if FWriting then bits := BsrQWord(qword(value)) else bits := 62;
  i := 0;
  while (i < 62) and (Bit(place + Min(i, LENGTHS - 1), Ord(i < bits)) <> 0) do inc(i);
  bits := i;
  Result := 1;
  node := 1;
  tree := place + LENGTHS + Min(bits, 31) * 8;
  for i := bits - 1 downto 0 do begin
    if node < 8 then begin
      b := Bit(tree + node, (value shr i) and 1);
      node := node * 2 + b;
    end
    else b := Bit(C_LOW + i, (value shr i) and 1);
    Result := Result * 2 + b;
  end;
  dec(Result);
end;

function TCoder.Signed(place, sign: integer; value: int64): int64;
begin
  Result := Num(place, Abs(value));
  if (Result <> 0) and (Bit(sign, Ord(value < 0)) <> 0) then Result := -Result;
end;

function TCoder.Finish: TBytes;
var
  i: integer;
begin
  // a value between the two ends
  PutByte(FHigh shr 24);
  for i := 1 to 3 do PutByte(0);
  if FLow > (FHigh and $FF000000) then begin
    dec(FAt, 4);
    for i := 3 downto 0 do PutByte(FHigh shr (8 * i));
  end;
  Result := FData;
  SetLength(Result, FAt);
end;

///////////////////////////////////////////////////////////////////////////////

// twice the logarithm, 0 for 0
function Scale(value: int64): integer; inline;
begin
  if value <= 0 then exit(0);
  Result := BsrQWord(qword(value));
  if Result = 0 then Result := 1
  else Result := 2 * Result + (value shr (Result - 1)) and 1;
end;

type
  // One plane of a band, with the rows it looks at: this one, the one above and the one above that.
  // They begin after two empty columns
  TPlaneCoder = class
    coder: TCoder;
    width, colors, base: integer;
    count: array[0..2] of TNumbers;
    color: array[0..2, 0..2] of TNumbers;     // colour, row
    error: array[0..2, 0..1] of TNumbers;     // square of the errors for each point
    last: array[0..2] of int64;               // mean of the last place that had points, * 65536
    // proportions between the errors of the colours
    xx, xy: array[0..2, 0..CELLS - 1] of int64;
    known: array[0..1023] of boolean;         // colour of a single point: from the red the other two
    knownGreen, knownBlue: array[0..1023] of int64;
    constructor Create(ACoder: TCoder; AWidth, AColors, ABase: integer);
    procedure NextRow;
    function Around(const rows: array of TNumbers; x: integer): int64; inline;
    procedure CodeCount(x: integer);
    procedure CodeColor(x: integer);
  end;

constructor TPlaneCoder.Create(ACoder: TCoder; AWidth, AColors, ABase: integer);
var
  i, c: integer;
begin
  coder := ACoder;
  width := AWidth;
  colors := AColors;
  base := ABase;
  for i := 0 to 2 do begin
    SetLength(count[i], width + 4);
    for c := 0 to colors - 1 do SetLength(color[c][i], width + 4);
  end;
  for c := 0 to colors - 1 do
    for i := 0 to 1 do SetLength(error[c][i], width + 4);
end;

procedure TPlaneCoder.NextRow;
var
  c: integer;
  t: TNumbers;
begin
  t := count[2]; count[2] := count[1]; count[1] := count[0]; count[0] := t;
  for c := 0 to colors - 1 do begin
    t := color[c][2]; color[c][2] := color[c][1]; color[c][1] := color[c][0]; color[c][0] := t;
    t := error[c][1]; error[c][1] := error[c][0]; error[c][0] := t;
  end;
end;

function TPlaneCoder.Around(const rows: array of TNumbers; x: integer): int64;
begin
  Result := 2 * (rows[0][x - 1] + rows[1][x]) + rows[1][x - 1] + rows[1][x + 1] + rows[0][x - 2] + rows[2][x];
end;

procedure TPlaneCoder.CodeCount(x: integer);
var
  w, n, nw, ne, sum, expected, change: int64;
  level: integer;
begin
  w := count[0][x - 1];
  n := count[1][x];
  nw := count[1][x - 1];
  ne := count[1][x + 1];
  sum := 2 * (w + n) + nw + ne + count[0][x - 2] + count[2][x];
  if sum < 96 then begin
    level := Scale(sum);
    count[0][x] := coder.Num(base + C_SMALL + (level * 4 + Ord(w = 0) + 2 * Ord(n = 0)) * NUMBER, count[0][x]);
  end
  else begin
    expected := sum shr 3;
    change := Abs(w - n) + Abs(n - ne) + Abs(w - nw);
    level := Min(LEVELS - 1, Scale(change + BsrQWord(qword(sum))));
    count[0][x] := expected + coder.Signed(base + C_COUNT + level * NUMBER, base + C_SIGN + Min(31, level), count[0][x] - expected);
  end;
end;

// the sums of the colours of a place that has points
procedure TPlaneCoder.CodeColor(x: integer);
var
  points, all, sum, value, expected, foreseen, spread, e, places: int64;
  found: array[0..2] of int64;
  c, d, cell, level: integer;
begin
  points := count[0][x];
  all := Around(count, x);
  cell := 0;
  if all > 0 then
    for c := 0 to colors - 1 do begin
      sum := Around(color[c], x);
      last[c] := (sum shl 16) div all;
    end;
  if colors = 3 then
    for c := 0 to 2 do cell := cell * 4 + (last[c] shr 22) and 3;
  for c := 0 to colors - 1 do begin
    value := color[c][0][x];
    if (points = 1) and (c = 1) and known[color[0][0][x] and 1023] then begin
      // a single point has a colour of the gradient: it was probably seen already
      d := color[0][0][x] and 1023;
      if coder.Bit(base + C_FLAGS + 900, Ord((value = knownGreen[d]) and (color[2][0][x] = knownBlue[d]))) <> 0 then begin
        color[1][0][x] := knownGreen[d];
        color[2][0][x] := knownBlue[d];
        error[1][0][x] := error[1][1][x];
        error[2][0][x] := error[2][1][x];
        exit;
      end;
    end;
    expected := (points * last[c] + 32768) shr 16;
    // as much as the colours before it were wrong
    foreseen := expected;
    for d := 0 to c - 1 do
      if xx[c + d - 1][cell] > 0 then
        foreseen := foreseen + SarInt64(found[d] * EnsureRange((xy[c + d - 1][cell] * 4096) div xx[c + d - 1][cell], -65536, 65536), 12);
    // how wrong the neighbours were
    spread := 0;
    places := 0;
    if count[0][x - 1] > 0 then begin inc(spread, 2 * error[c][0][x - 1]); inc(places, 2); end;
    if count[1][x] > 0 then begin inc(spread, 2 * error[c][1][x]); inc(places, 2); end;
    if count[1][x - 1] > 0 then begin inc(spread, error[c][1][x - 1]); inc(places); end;
    if count[1][x + 1] > 0 then begin inc(spread, error[c][1][x + 1]); inc(places); end;
    if places = 0 then level := 1
    else if spread = 0 then level := 0
    else level := Min(LEVELS - 1, 2 + Scale((spread * points) div (places * 16)));
    e := coder.Signed(base + C_COLOR + (c * LEVELS + level) * NUMBER, base + C_SIGN + 32 + c, value - foreseen);
    value := foreseen + e;
    color[c][0][x] := value;
    // the part that the others did not explain
    found[c] := e;
    if Abs(e) > 1 shl 30 then e := 1 shl 30;
    error[c][0][x] := Min(int64(1) shl 24, (16 * e * e) div points);
    for d := 0 to c - 1 do begin
      sum := EnsureRange(found[d], -(1 shl 30), 1 shl 30);
      inc(xx[c + d - 1][cell], (16 * sum * sum) div points);
      inc(xy[c + d - 1][cell], (16 * sum * EnsureRange(value - expected, -(1 shl 30), 1 shl 30)) div points);
      if xx[c + d - 1][cell] > int64(1) shl 36 then begin
        xx[c + d - 1][cell] := xx[c + d - 1][cell] div 2;
        xy[c + d - 1][cell] := xy[c + d - 1][cell] div 2;
      end;
    end;
  end;
  if (points = 1) and (colors = 3) then begin
    d := color[0][0][x] and 1023;
    known[d] := true;
    knownGreen[d] := color[1][0][x];
    knownBlue[d] := color[2][0][x];
  end;
end;

///////////////////////////////////////////////////////////////////////////////

type
  TBand = class
    planes: TRowPlanes;
    first, rows, width: integer;
    coder: TCoder;
    writing: boolean;
    function Regular: boolean;
    procedure CodeRaw;
    procedure CodeMain;
    procedure CodeDepths;
    procedure CodeLayers;
    procedure CodePositions;
  end;

function Whole(v: double): boolean; inline;
begin
  Result := (v >= 0) and (v < MOST) and (v = Trunc(v));
end;

// what the forecasts are made for: whole numbers, and groups that are parts of the total
function TBand.Regular: boolean;
var
  x, y, i, n: integer;
  b, rest: TBucket;
  position, all: double;
begin
  Result := false;
  n := Length(planes.Layers.Buckets);
  for y := first to first + rows - 1 do
    for x := 0 to width - 1 do begin
      b := planes.Buckets[y][x];
      if b.Count = 0 then begin
        if (b.Red <> 0) or (b.Green <> 0) or (b.Blue <> 0) then exit;
      end
      else if not (Whole(b.Count) and (b.Red >= 0) and (b.Red < MOST * 256) and (b.Red = Trunc(b.Red)) and (b.Green >= 0) and (b.Green < MOST * 256)
        and (b.Green = Trunc(b.Green)) and (b.Blue >= 0) and (b.Blue < MOST * 256) and (b.Blue = Trunc(b.Blue))) then exit;
      if planes.Depths <> nil then
        if (b.Count > 0) and not (Abs(planes.Depths[y][x]) <= 8) then exit;
      rest := b;
      for i := 0 to n - 1 do begin
        b := planes.Layers.Buckets[i][y][x];
        if (b.Count < 0) or (b.Count > rest.Count) or (b.Count <> Trunc(b.Count)) then exit;
        if b.Count = 0 then begin
          if (b.Red <> 0) or (b.Green <> 0) or (b.Blue <> 0) then exit;
          continue;
        end;
        if (b.Red < 0) or (b.Red <> Trunc(b.Red)) or (b.Green < 0) or (b.Green <> Trunc(b.Green)) or (b.Blue < 0) or (b.Blue <> Trunc(b.Blue)) then exit;
        if b.Count = rest.Count then
          if (b.Red <> rest.Red) or (b.Green <> rest.Green) or (b.Blue <> rest.Blue) then exit;
        rest.Red := rest.Red - b.Red;
        rest.Green := rest.Green - b.Green;
        rest.Blue := rest.Blue - b.Blue;
        rest.Count := rest.Count - b.Count;
        if (rest.Red < 0) or (rest.Green < 0) or (rest.Blue < 0) then exit;
      end;
      if planes.Layers.Index = nil then continue;
      if Length(planes.Layers.Index) <> n + 1 then exit;
      // sums of positions, each a part of 255
      all := planes.Layers.Index[n][y][x] * 255;
      if not (all >= 0) or (all > planes.Buckets[y][x].Count * 255 + 0.01) or (Abs(all - Round(all)) > 0.01) then exit;
      for i := 0 to n - 1 do begin
        position := planes.Layers.Index[i][y][x] * 255;
        if not (position >= 0) or (position > planes.Layers.Buckets[i][y][x].Count * 255 + 0.01) or (Abs(position - Round(position)) > 0.01) then exit;
      end;
    end;
  Result := true;
end;

// anything: each byte by its place in the number
procedure TBand.CodeRaw;
var
  plane, x, y, i, node, size, k: integer;
  p: PByte;
  b: byte;
begin
  for plane := 0 to planes.Count - 1 do begin
    size := planes.ItemSize(plane);
    for y := first to first + rows - 1 do begin
      p := planes.Row(plane, y);
      for x := 0 to width - 1 do
        for i := 0 to size - 1 do begin
          b := 0;
          if writing then b := p^;
          node := 1;
          for k := 7 downto 0 do node := node * 2 + coder.Bit(C_SMALL + i * 256 + node, (b shr k) and 1);
          if not writing then p^ := byte(node);
          inc(p);
        end;
    end;
  end;
end;

procedure TBand.CodeMain;
var
  coded: TPlaneCoder;
  x, y: integer;
  b: PBucket;
begin
  coded := TPlaneCoder.Create(coder, width, 3, 0);
  try
    for y := first to first + rows - 1 do begin
      coded.NextRow;
      b := @planes.Buckets[y][0];
      for x := 2 to width + 1 do begin
        if writing then begin
          coded.count[0][x] := Trunc(b.Count);
          coded.color[0][0][x] := Trunc(b.Red);
          coded.color[1][0][x] := Trunc(b.Green);
          coded.color[2][0][x] := Trunc(b.Blue);
        end;
        coded.CodeCount(x);
        if coded.count[0][x] > 0 then coded.CodeColor(x)
        else begin
          coded.color[0][0][x] := 0;
          coded.color[1][0][x] := 0;
          coded.color[2][0][x] := 0;
        end;
        if not writing then begin
          b.Count := coded.count[0][x];
          b.Red := coded.color[0][0][x];
          b.Green := coded.color[1][0][x];
          b.Blue := coded.color[2][0][x];
        end;
        inc(b);
      end;
    end;
  finally
    coded.Free;
  end;
end;

// The mean distance of the points of a place is known with less precision than the numbers have
procedure TBand.CodeDepths;
var
  x, y, level: integer;
  now_, above, error, errorAbove, t: TNumbers;
  points: int64;
  sum, places, spread, e, value, lastValue: int64;
  d: PSingle;

  procedure Look(const values, errors: TNumbers; x, weight: integer);
  begin
    if values[x] = 0 then exit;
    inc(sum, weight * values[x]);
    inc(spread, weight * errors[x]);
    inc(places, weight);
  end;

begin
  SetLength(now_, width + 4);
  SetLength(above, width + 4);
  SetLength(error, width + 4);
  SetLength(errorAbove, width + 4);
  lastValue := DEPTH_ZERO;
  for y := first to first + rows - 1 do begin
    t := now_; now_ := above; above := t;
    t := error; error := errorAbove; errorAbove := t;
    d := @planes.Depths[y][0];
    for x := 2 to width + 1 do begin
      points := Trunc(planes.Buckets[y][x - 2].Count);
      if points = 0 then begin
        now_[x] := 0;             // 0 is never the distance of something
        if not writing then d^ := NO_DEPTH;
        inc(d);
        continue;
      end;
      sum := 0;
      places := 0;
      spread := 0;
      Look(now_, error, x - 1, 2);
      Look(above, errorAbove, x, 2);
      Look(above, errorAbove, x - 1, 1);
      Look(above, errorAbove, x + 1, 1);
      level := LEVELS - 1;
      if places > 0 then begin
        lastValue := (sum + places div 2) div places;
        level := Min(LEVELS - 2, Scale(spread div (places * points)));
      end;
      value := 0;
      if writing then value := Round(d^ * DEPTH_STEPS) + DEPTH_ZERO;
      e := coder.Signed(C_COLOR + level * NUMBER, C_SIGN + 32, value - lastValue);
      now_[x] := lastValue + e;
      error[x] := e * e * Min(points, 1 shl 20);
      if not writing then d^ := (now_[x] - DEPTH_ZERO) / DEPTH_STEPS;
      inc(d);
    end;
  end;
end;

// The points of each group: nothing, all that the others left, or a part of it
procedure TBand.CodeLayers;
var
  coded: TPlaneCoder;
  state: array[0..1] of array of byte;
  i, j, x, y, place, points: integer;
  b, rest, r: TBucket;
  t: array of byte;
  kind: byte;
begin
  for i := 0 to High(planes.Layers.Buckets) do begin
    coded := TPlaneCoder.Create(coder, width, 3, 0);
    try
      for j := 0 to 1 do begin
        state[j] := nil;
        SetLength(state[j], width + 4);
      end;
      for y := first to first + rows - 1 do begin
        coded.NextRow;
        t := state[1]; state[1] := state[0]; state[0] := t;
        for x := 2 to width + 1 do begin
          rest := planes.Buckets[y][x - 2];
          for j := 0 to i - 1 do begin
            r := planes.Layers.Buckets[j][y][x - 2];
            rest.Red := rest.Red - r.Red;
            rest.Green := rest.Green - r.Green;
            rest.Blue := rest.Blue - r.Blue;
            rest.Count := rest.Count - r.Count;
          end;
          FillChar(b, SizeOf(b), 0);
          kind := 0;
          if rest.Count > 0 then begin
            if writing then b := planes.Layers.Buckets[i][y][x - 2];
            points := Min(3, Trunc(Min(rest.Count, 100)) - 1);
            place := C_FLAGS + ((state[0][x - 1] * 4 + state[1][x]) * 4 + points) * 2 + 128 * Min(i, 5);
            if coder.Bit(place, Ord(b.Count = 0)) <> 0 then kind := 1
            else if coder.Bit(place + 1, Ord(b.Count = rest.Count)) <> 0 then begin
              kind := 2;
              b := rest;
            end
            else kind := 3;
          end;
          state[0][x] := kind;
          coded.count[0][x] := Trunc(b.Count);
          coded.color[0][0][x] := Trunc(b.Red);
          coded.color[1][0][x] := Trunc(b.Green);
          coded.color[2][0][x] := Trunc(b.Blue);
          for j := 0 to 2 do coded.error[j][0][x] := 256;
          if kind = 3 then begin
            coded.CodeCount(x);
            coded.CodeColor(x);
            b.Count := coded.count[0][x];
            b.Red := coded.color[0][0][x];
            b.Green := coded.color[1][0][x];
            b.Blue := coded.color[2][0][x];
          end;
          if not writing then planes.Layers.Buckets[i][y][x - 2] := b;
        end;
      end;
    finally
      coded.Free;
    end;
  end;
end;

// Sums of the positions in the gradient: those of all the points, then of each group
procedure TBand.CodePositions;
var
  coded: TPlaneCoder;
  i, k, n, x, y: integer;
  points: double;
begin
  n := High(planes.Layers.Index);
  for k := 0 to n do begin
    i := (k + n) mod (n + 1);
    coded := TPlaneCoder.Create(coder, width, 1, 0);
    try
      for y := first to first + rows - 1 do begin
        coded.NextRow;
        for x := 2 to width + 1 do begin
          if i = n then points := planes.Buckets[y][x - 2].Count else points := planes.Layers.Buckets[i][y][x - 2].Count;
          coded.count[0][x] := Trunc(points);
          coded.color[0][0][x] := 0;
          if points = 0 then begin
            if not writing then planes.Layers.Index[i][y][x - 2] := 0;
            continue;
          end;
          if (i < n) and (points = planes.Buckets[y][x - 2].Count) then begin
            // all the points are of this group
            coded.color[0][0][x] := Round(planes.Layers.Index[n][y][x - 2] * 255);
            coded.error[0][0][x] := 256;
            if not writing then planes.Layers.Index[i][y][x - 2] := planes.Layers.Index[n][y][x - 2];
            continue;
          end;
          if writing then coded.color[0][0][x] := Round(planes.Layers.Index[i][y][x - 2] * 255);
          coded.CodeColor(x);
          if not writing then planes.Layers.Index[i][y][x - 2] := coded.color[0][0][x] / 255;
        end;
      end;
    finally
      coded.Free;
    end;
  end;
end;

procedure CodeBand(band: TBand; regular: boolean);
begin
  if not regular then begin
    band.CodeRaw;
    exit;
  end;
  band.CodeMain;
  if band.planes.Depths <> nil then band.CodeDepths;
  band.CodeLayers;
  if band.planes.Layers.Index <> nil then band.CodePositions;
end;

function PackRows(const planes: TRowPlanes; first, rows, width: integer): TBytes;
var
  band: TBand;
  regular: boolean;
begin
  band := TBand.Create;
  band.coder := TCoder.Create(C_END);
  try
    band.planes := planes;
    band.first := first;
    band.rows := rows;
    band.width := width;
    band.writing := true;
    regular := band.Regular;
    band.coder.PutByte(Ord(regular));
    CodeBand(band, regular);
    Result := band.coder.Finish;
  finally
    band.coder.Free;
    band.Free;
  end;
end;

procedure UnpackRows(const data: TBytes; const planes: TRowPlanes; first, rows, width: integer);
var
  band: TBand;
begin
  if (Length(data) < 1) or (data[0] > 1) then raise EPacked.Create('unknown packed data');
  band := TBand.Create;
  band.coder := TCoder.CreateFrom(Copy(data, 1, MaxInt), C_END);
  try
    band.planes := planes;
    band.first := first;
    band.rows := rows;
    band.width := width;
    CodeBand(band, data[0] = 1);
  finally
    band.coder.Free;
    band.Free;
  end;
end;

///////////////////////////////////////////////////////////////////////////////

// Each byte is foreseen from the same colour of the pixels at the left and above, as in PNG but with the errors
// of the neighbours as context
procedure CodePixels(coder: TCoder; const rows: TByteRows; width, step: integer);
var
  x, y, c, w, n, nw, guess, e, level: integer;
  writing: boolean;
  p, above: PByte;

  function At(row: PByte; x: integer): integer; inline;
  begin
    if (row = nil) or (x < 0) then Result := 0 else Result := row[x * step + c];
  end;

begin
  writing := coder.FWriting;
  for y := 0 to High(rows) do begin
    p := rows[y];
    above := nil;
    if y > 0 then above := rows[y - 1];
    for x := 0 to width - 1 do
      for c := 0 to step - 1 do begin
        w := At(p, x - 1);
        n := At(above, x);
        nw := At(above, x - 1);
        guess := EnsureRange(w + n - nw, Min(w, n), Max(w, n));
        level := Scale(Abs(w - nw) + Abs(n - nw));
        e := 0;
        if writing then e := shortint(byte(p[x * step + c] - guess));
        e := coder.Signed(C_COLOR + (Min(c, 3) * LEVELS + level) * NUMBER, C_SIGN + c, e);
        if not writing then p[x * step + c] := byte(guess + e);
      end;
  end;
end;

function PackPixels(const rows: TByteRows; width, step: integer): TBytes;
var
  coder: TCoder;
begin
  coder := TCoder.Create(C_END);
  try
    CodePixels(coder, rows, width, step);
    Result := coder.Finish;
  finally
    coder.Free;
  end;
end;

procedure UnpackPixels(const data: TBytes; const rows: TByteRows; width, step: integer);
var
  coder: TCoder;
begin
  coder := TCoder.CreateFrom(data, C_END);
  try
    CodePixels(coder, rows, width, step);
  finally
    coder.Free;
  end;
end;

end.
