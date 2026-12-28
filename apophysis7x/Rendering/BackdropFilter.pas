{
  How the fractal and its background act on each other: the light of the fractal on the background, its shadow, the
  colour of the background on the fractal, and the way in which the two are put together.

  It is done on the finished picture, when it is not transparent: there must be a background. The part of each pixel
  that belongs to the fractal is what remains without the background. The lengths are in thousandths of the size of the
  picture (the square root of width by height), so that a preview looks like the final render. }
unit BackdropFilter;

{$mode delphi}{$H+}

interface

uses
  Classes, SysUtils, ScanBuf;

type
  TBackdropParam = (bpLight, bpLightSize, bpShadow, bpShadowSize, bpShadowDistance, bpShadowAngle, bpReflection, bpBlend);
  TBlendMode = (bmNormal, bmAdd, bmScreen, bmMultiply, bmOverlay, bmDifference);

  TBackdrop = record
    Mode: TBlendMode;
    Params: array[TBackdropParam] of integer;
    function Active: boolean;
    function AsText: string;                           // '' if it does nothing
    function FromText(const s: string): boolean;       // false: it is as it was
    procedure Limit;
    function Same(const other: TBackdrop): boolean;
    // whether the parameter counts with these settings
    function Counts(p: TBackdropParam): boolean;
  end;

  TBackdropColor = array[0..2] of byte;                // red, green, blue

  // What the automatic choice looks at
  TBackdropLook = record
    Lit: double;              // mean light of the fractal where it is seen, 0 to 1
    Back: double;             // light of the background
    Colour: double;           // how far the background is from a grey
    Spread, Shade: double;    // of the light and of the shadow on the background near the fractal, at full strength
    Seen: double;             // part of the picture where the fractal is
  end;

const
  BackdropParamNames: array[TBackdropParam] of string = ('light', 'light-size', 'shadow', 'shadow-size',
    'shadow-distance', 'shadow-angle', 'reflection', 'blend-strength');
  BlendModeNames: array[TBlendMode] of string = ('normal', 'add', 'screen', 'multiply', 'overlay', 'difference');
  BackdropLow: array[TBackdropParam] of integer = (0, 1, 0, 1, 0, 0, 0, 0);
  BackdropHigh: array[TBackdropParam] of integer = (200, 200, 100, 200, 100, 359, 100, 100);
  BackdropDefault: array[TBackdropParam] of integer = (0, 25, 0, 10, 8, 45, 0, 100);

function DefaultBackdrop: TBackdrop;
function BlendModeFromName(const name: string; out mode: TBlendMode): boolean;

// colors: rows of blue, green, red; alpha: how much of each pixel is the fractal
procedure ApplyBackdrop(colors, alpha: TScanBuffer; const back: TBackdropColor; const backdrop: TBackdrop; threads: integer);
function LookAtBackdrop(colors, alpha: TScanBuffer; const back: TBackdropColor; const backdrop: TBackdrop): TBackdropLook;
// good values for a picture
function BackdropFor(const look: TBackdropLook): TBackdrop;

implementation

uses
  Math, WinCompat;

type
  TField = array of array of array[0..3] of single;    // red, green, blue, opacity; one cell for some pixels

  // the picture, blurred: it is calculated on a small one
  TBlur = record
    Cells: TField;
    Side: integer;            // pixels in a cell
    procedure Make(colors, alpha: TScanBuffer; const back: TBackdropColor; radius: double);
    procedure At(x, y: double; out value: array of single);
  end;

  TBackdropJob = class
    Colors, Alpha: TScanBuffer;
    Back: TBackdropColor;
    Settings: TBackdrop;
    Near, Far, Dark: TBlur;
    ShiftX, ShiftY: double;
    Next: longint;
    procedure Run;
    procedure DoRow(y: integer);
  end;

  TBackdropThread = class(TThread)
  private
    FJob: TBackdropJob;
  protected
    procedure Execute; override;
  end;

const
  RED_LIGHT = 0.299;
  GREEN_LIGHT = 0.587;
  BLUE_LIGHT = 0.114;

{ TBackdrop }

function DefaultBackdrop: TBackdrop;
var
  p: TBackdropParam;
begin
  Result.Mode := bmNormal;
  for p := Low(p) to High(p) do Result.Params[p] := BackdropDefault[p];
end;

function BlendModeFromName(const name: string; out mode: TBlendMode): boolean;
var
  m: TBlendMode;
begin
  Result := false;
  mode := bmNormal;
  for m := Low(m) to High(m) do
    if SameText(name, BlendModeNames[m]) then begin
      mode := m;
      Result := true;
    end;
end;

function TBackdrop.Counts(p: TBackdropParam): boolean;
begin
  case p of
    bpLightSize: Result := Params[bpLight] > 0;
    bpShadowSize, bpShadowDistance: Result := Params[bpShadow] > 0;
    bpShadowAngle: Result := (Params[bpShadow] > 0) and (Params[bpShadowDistance] > 0);
    bpBlend: Result := Mode <> bmNormal;
  else
    Result := true;
  end;
end;

function TBackdrop.Active: boolean;
begin
  Result := (Params[bpLight] > 0) or (Params[bpShadow] > 0) or (Params[bpReflection] > 0) or ((Mode <> bmNormal) and (Params[bpBlend] > 0));
end;

procedure TBackdrop.Limit;
var
  p: TBackdropParam;
begin
  for p := Low(p) to High(p) do Params[p] := EnsureRange(Params[p], BackdropLow[p], BackdropHigh[p]);
end;

function TBackdrop.Same(const other: TBackdrop): boolean;
begin
  Result := AsText = other.AsText;
end;

function TBackdrop.AsText: string;
var
  p: TBackdropParam;
begin
  Result := '';
  if not Active then exit;
  for p := Low(p) to High(p) do
    if Counts(p) and ((Params[p] > 0) or (p in [bpShadowDistance, bpShadowAngle])) then
      Result := Result + '/' + BackdropParamNames[p] + '=' + IntToStr(Params[p]);
  if (Mode <> bmNormal) and (Params[bpBlend] > 0) then Result := Result + '/blend=' + BlendModeNames[Mode];
  Delete(Result, 1, 1);
end;

function TBackdrop.FromText(const s: string): boolean;
var
  list: TStringList;
  found: TBackdrop;
  i, value: integer;
  p: TBackdropParam;
  known: boolean;
begin
  Result := false;
  found := DefaultBackdrop;
  list := TStringList.Create;
  try
    list.StrictDelimiter := true;
    list.Delimiter := '/';
    list.DelimitedText := Trim(s);
    if list.Count = 0 then exit;
    for i := 0 to list.Count - 1 do begin
      known := false;
      if SameText(list.Names[i], 'blend') then known := BlendModeFromName(list.ValueFromIndex[i], found.Mode)
      else
        for p := Low(p) to High(p) do
          if SameText(list.Names[i], BackdropParamNames[p]) then begin
            known := TryStrToInt(list.ValueFromIndex[i], value) and (value >= BackdropLow[p]) and (value <= BackdropHigh[p]);
            if known then found.Params[p] := value;
          end;
      if not known then exit;
    end;
  finally
    list.Free;
  end;
  self := found;
  Result := true;
end;

{ TBlur }

// what the fractal has given to the pixel, 0 to 1
procedure OwnPart(colors, alpha: PByte; x: integer; const back: TBackdropColor; out value: array of single);
var
  c: integer;
begin
  value[3] := alpha[x] / 255;
  for c := 0 to 2 do value[c] := Max(0, (colors[3 * x + 2 - c] - (1 - value[3]) * back[c]) / 255);
end;

procedure TBlur.Make(colors, alpha: TScanBuffer; const back: TBackdropColor; radius: double);
var
  x, y, i, c, w, h, reach: integer;
  v: array[0..3] of single;
  counts: array of integer;
  weights: array of double;
  sum: array[0..3] of double;
  sigma, total: double;
  other: TField;
begin
  // the cell is a third of the deviation, that is half of the radius
  Side := Max(1, Trunc(radius / 6));
  w := (colors.Width + Side - 1) div Side;
  h := (colors.Height + Side - 1) div Side;
  Cells := nil;
  SetLength(Cells, h, w);
  SetLength(counts, w);
  for y := 0 to colors.Height - 1 do begin
    if y mod Side = 0 then FillDWord(counts[0], w, 0);
    for x := 0 to colors.Width - 1 do begin
      OwnPart(PByte(colors.Row[y]), PByte(alpha.Row[y]), x, back, v);
      for c := 0 to 3 do Cells[y div Side][x div Side][c] := Cells[y div Side][x div Side][c] + v[c];
      inc(counts[x div Side]);
    end;
    if (y mod Side = Side - 1) or (y = colors.Height - 1) then
      for x := 0 to w - 1 do
        for c := 0 to 3 do Cells[y div Side][x][c] := Cells[y div Side][x][c] / counts[x];
  end;
  sigma := Max(0.3, radius / 2 / Side);
  reach := Ceil(3 * sigma);
  SetLength(weights, reach + 1);
  total := 0;
  for i := 0 to reach do begin
    weights[i] := Exp(-Sqr(i / sigma) / 2);
    total := total + weights[i] * (1 + Ord(i > 0));
  end;
  for i := 0 to reach do weights[i] := weights[i] / total;
  // beyond the sides there is no fractal
  SetLength(other, h, w);
  for y := 0 to h - 1 do
    for x := 0 to w - 1 do begin
      FillChar(sum, SizeOf(sum), 0);
      for i := Max(-reach, -x) to Min(reach, w - 1 - x) do
        for c := 0 to 3 do sum[c] := sum[c] + weights[Abs(i)] * Cells[y][x + i][c];
      for c := 0 to 3 do other[y][x][c] := sum[c];
    end;
  for y := 0 to h - 1 do
    for x := 0 to w - 1 do begin
      FillChar(sum, SizeOf(sum), 0);
      for i := Max(-reach, -y) to Min(reach, h - 1 - y) do
        for c := 0 to 3 do sum[c] := sum[c] + weights[Abs(i)] * other[y + i][x][c];
      for c := 0 to 3 do Cells[y][x][c] := sum[c];
    end;
end;

procedure TBlur.At(x, y: double; out value: array of single);
var
  c, x0, y0, x1, y1, w, h: integer;
  fx, fy: double;
begin
  w := Length(Cells[0]);
  h := Length(Cells);
  x := (x + 0.5) / Side - 0.5;
  y := (y + 0.5) / Side - 0.5;
  if (x < -1) or (y < -1) or (x > w) or (y > h) then begin
    for c := 0 to 3 do value[c] := 0;
    exit;
  end;
  x := EnsureRange(x, 0, w - 1);
  y := EnsureRange(y, 0, h - 1);
  x0 := Trunc(x);
  y0 := Trunc(y);
  x1 := Min(x0 + 1, w - 1);
  y1 := Min(y0 + 1, h - 1);
  fx := x - x0;
  fy := y - y0;
  for c := 0 to 3 do
    value[c] := (1 - fy) * ((1 - fx) * Cells[y0][x0][c] + fx * Cells[y0][x1][c]) + fy * ((1 - fx) * Cells[y1][x0][c] + fx * Cells[y1][x1][c]);
end;

{ TBackdropJob }

function Blend(mode: TBlendMode; back, front: double): double; inline;
begin
  case mode of
    bmAdd: Result := Min(1, back + front);
    bmScreen: Result := back + front - back * front;
    bmMultiply: Result := back * front;
    bmOverlay: if back <= 0.5 then Result := 2 * back * front else Result := 1 - 2 * (1 - back) * (1 - front);
    bmDifference: Result := Abs(back - front);
  else
    Result := front;
  end;
end;

procedure TBackdropJob.DoRow(y: integer);
var
  x, c, before: integer;
  colorRow, alphaRow: PByte;
  own_, a, b: array[0..3] of single;
  behind, colour: array[0..2] of double;
  opacity, light, dark_, own, tint, ground, result_, strength, mix: double;
begin
  colorRow := PByte(Colors.Row[y]);
  alphaRow := PByte(Alpha.Row[y]);
  ground := (RED_LIGHT * Back[0] + GREEN_LIGHT * Back[1] + BLUE_LIGHT * Back[2]) / 255;
  strength := Settings.Params[bpBlend] / 100;
  for x := 0 to Colors.Width - 1 do begin
    OwnPart(colorRow, alphaRow, x, Back, own_);
    opacity := own_[3];
    for c := 0 to 2 do behind[c] := Back[c] / 255;
    if Settings.Params[bpShadow] > 0 then begin
      Dark.At(x - ShiftX, y - ShiftY, a);
      dark_ := 1 - Settings.Params[bpShadow] / 100 * Min(1, a[3]);
      for c := 0 to 2 do behind[c] := behind[c] * dark_;
    end;
    if Settings.Params[bpLight] > 0 then begin
      Near.At(x, y, a);
      Far.At(x, y, b);
      for c := 0 to 2 do begin
        light := Settings.Params[bpLight] / 100 * (0.6 * a[c] + 0.4 * b[c]);
        behind[c] := 1 - (1 - behind[c]) * (1 - Min(1, light));
      end;
    end;
    if opacity > 0 then begin
      for c := 0 to 2 do colour[c] := own_[c] / opacity;
      // the thinner, the more it takes the colour of what is behind; its light does not change
      if (Settings.Params[bpReflection] > 0) and (ground > 0.02) then begin
        own := RED_LIGHT * colour[0] + GREEN_LIGHT * colour[1] + BLUE_LIGHT * colour[2];
        tint := Settings.Params[bpReflection] / 100 * (1 - opacity / 2);
        for c := 0 to 2 do colour[c] := (1 - tint) * colour[c] + tint * own * Back[c] / 255 / ground;
      end;
    end;
    for c := 0 to 2 do begin
      // only the differences: the colours can be stronger than their opacity
      result_ := colorRow[3 * x + 2 - c] / 255 + (1 - opacity) * (behind[c] - Back[c] / 255);
      if opacity > 0 then begin
        mix := colour[c];
        if Settings.Mode <> bmNormal then mix := (1 - strength) * mix + strength * Blend(Settings.Mode, behind[c], Min(1, mix));
        result_ := result_ + opacity * mix - own_[c];
      end;
      result_ := 255 * EnsureRange(result_, 0, 1);
      before := colorRow[3 * x + 2 - c];
      if Abs(result_ - before) < 0.02 then continue;
      // shades this light would have visible steps
      result_ := result_ + (((x * 73 + y * 151 + (x xor y) * 37 + c * 85) and 255) / 256) - 0.5;
      colorRow[3 * x + 2 - c] := EnsureRange(Round(result_), 0, 255);
    end;
  end;
end;

procedure TBackdropJob.Run;
var
  y: integer;
begin
  repeat
    y := InterlockedIncrement(Next) - 1;
    if y >= Colors.Height then break;
    DoRow(y);
  until false;
end;

procedure TBackdropThread.Execute;
begin
  FJob.Run;
end;

function SizeOf_(buffer: TScanBuffer): double;
begin
  Result := Sqrt(1.0 * buffer.Width * buffer.Height) / 1000;
end;

procedure ApplyBackdrop(colors, alpha: TScanBuffer; const back: TBackdropColor; const backdrop: TBackdrop; threads: integer);
var
  job: TBackdropJob;
  others: array of TBackdropThread;
  i: integer;
  s: double;
begin
  if not backdrop.Active or (colors.Width < 1) or (colors.Height < 1) then exit;
  job := TBackdropJob.Create;
  try
    job.Colors := colors;
    job.Alpha := alpha;
    job.Back := back;
    job.Settings := backdrop;
    s := SizeOf_(colors);
    if backdrop.Params[bpLight] > 0 then begin
      job.Near.Make(colors, alpha, back, s * backdrop.Params[bpLightSize]);
      job.Far.Make(colors, alpha, back, 3 * s * backdrop.Params[bpLightSize]);
    end;
    if backdrop.Params[bpShadow] > 0 then begin
      job.Dark.Make(colors, alpha, back, s * backdrop.Params[bpShadowSize]);
      job.ShiftX := s * backdrop.Params[bpShadowDistance] * Cos(DegToRad(backdrop.Params[bpShadowAngle]));
      job.ShiftY := s * backdrop.Params[bpShadowDistance] * Sin(DegToRad(backdrop.Params[bpShadowAngle]));
    end;
    SetLength(others, EnsureRange(threads, 1, Max(1, colors.Height div 16)) - 1);
    for i := 0 to High(others) do begin
      others[i] := TBackdropThread.Create(true);
      others[i].FJob := job;
      others[i].Start;
    end;
    job.Run;
    for i := 0 to High(others) do begin
      WaitOnly(others[i]);
      others[i].Free;
    end;
  finally
    job.Free;
  end;
end;

{ The automatic choice }

function LookAtBackdrop(colors, alpha: TScanBuffer; const back: TBackdropColor; const backdrop: TBackdrop): TBackdropLook;
var
  near_, dark_: TBlur;
  x, y, c: integer;
  v, a: array[0..3] of single;
  s, light, shade, spread, around, seen: double;
begin
  FillChar(Result, SizeOf(Result), 0);
  Result.Back := (RED_LIGHT * back[0] + GREEN_LIGHT * back[1] + BLUE_LIGHT * back[2]) / 255;
  Result.Colour := (MaxIntValue([back[0], back[1], back[2]]) - MinIntValue([back[0], back[1], back[2]])) / 255;
  s := SizeOf_(colors);
  near_.Make(colors, alpha, back, s * backdrop.Params[bpLightSize]);
  dark_.Make(colors, alpha, back, s * backdrop.Params[bpShadowSize]);
  light := 0;
  seen := 0;
  around := 0;
  shade := 0;
  spread := 0;
  for y := 0 to colors.Height - 1 do
    for x := 0 to colors.Width - 1 do begin
      OwnPart(PByte(colors.Row[y]), PByte(alpha.Row[y]), x, back, v);
      if v[3] > 0.05 then begin
        light := light + RED_LIGHT * v[0] + GREEN_LIGHT * v[1] + BLUE_LIGHT * v[2];
        seen := seen + v[3];
        Result.Seen := Result.Seen + 1;
      end;
      if v[3] > 0.3 then continue;
      // the background that is near the fractal
      near_.At(x, y, a);
      if a[3] < 0.03 then continue;
      around := around + 1;
      for c := 0 to 2 do spread := spread + a[c] / 3;
      dark_.At(x, y, a);
      shade := shade + a[3];
    end;
  if seen > 0 then Result.Lit := light / seen;
  if around > 0 then begin
    Result.Spread := spread / around;
    Result.Shade := shade / around;
  end;
  Result.Seen := Result.Seen / (1.0 * colors.Width * colors.Height);
end;

function BackdropFor(const look: TBackdropLook): TBackdrop;
const
  LIGHT_WANTED = 0.09;        // that the background gets near the fractal, over what it can still get
  SHADE_WANTED = 0.13;
var
  bright, free: double;
begin
  Result := DefaultBackdrop;
  if look.Seen <= 0 then exit;
  // where the fractal is nearly everywhere there is little background: more light would only wash it out
  free := EnsureRange(3 * (1 - look.Seen), 0.3, 1);
  // a dark background shows light, a bright one shows shadows: between the two there are both
  bright := EnsureRange((look.Back - 0.15) / 0.45, 0, 1);
  if look.Spread > 0 then
    Result.Params[bpLight] := EnsureRange(Round(100 * LIGHT_WANTED * free * (1 - bright) / look.Spread), 0, 100);
  if look.Shade > 0 then
    Result.Params[bpShadow] := EnsureRange(Round(100 * SHADE_WANTED * Sqrt(free) * bright / look.Shade), 0, 65);
  // a grey background has no colour to give
  if look.Back > 0.02 then Result.Params[bpReflection] := Round(35 * EnsureRange(2 * look.Colour, 0, 1));
  // the light of the fractal is added to a dark coloured background, instead of covering it
  if (look.Back > 0.02) and (look.Back < 0.45) then begin
    Result.Mode := bmScreen;
    Result.Params[bpBlend] := Round(60 * free * (1 - bright));
    if Result.Params[bpBlend] = 0 then Result.Mode := bmNormal;
  end;
  Result.Limit;
end;

end.
