{
  Colour reactions: what happens where the points of different groups of transforms overlap.

  Each transform belongs to a group, A to H. The groups are a stack: the lowest one is the base, and each of
  the others reacts with all that is below it, in its own way. Only the intersection changes: where a group is
  alone the picture is the one it has always been, and with everything in the same group nothing is done.
  A group can also react with itself (Inside): then each of its transforms is one more layer of the stack, in
  their order, and reacts with the previous ones too. This works even for the lowest group, or the only one.

  The renderer keeps the points of each group apart (TReactionLayers); the picture is made from the total, as
  usual, and then the colour of each developed pixel is corrected here (TReactor), before the noise filters,
  gamma, curves and background. The amount of overlap comes from the opacity that the two parts would have
  by themselves, and it is that of the weaker one: the more points cross, the more they react. The speed says how
  soon: at its highest the reaction is complete even where few points cross.

  This program is free software; you can redistribute it and/or modify it under the terms of the
  GNU General Public License as published by the Free Software Foundation; either version 2 of the
  License, or (at your option) any later version.
}
unit ColorReactions;

{$mode delphi}{$H+}

interface

uses
  RenderingCommon, cmap;

const
  MAX_GROUPS = 8;
  // a group that reacts with itself has at most these layers; the other transforms are in the last one
  MAX_INSIDE = 12;

type
  TGroupSet = set of 0..MAX_GROUPS - 1;

  // in the order of the list: first the most useful ones, after the original
  TReactionMode = (
    rmOriginal,        // average of the colours, as Apophysis has always done
    rmGradient,        // the gradient turns
    rmGradientTo,      // the gradient goes on until it reaches a position
    rmGradientColor,   // the gradient turns and becomes a colour
    rmGradientAround,  // the gradient turns around a point of the picture
    rmAdd, rmScreen, rmDifference, rmOpposite, rmSaturate, rmExclude,
    rmVivid, rmHue, rmGray, rmTopHue, rmTopLight, rmTopColor, rmCover, rmSubtract, rmMultiply, rmIntersect);

  TReactionParam = (
    rpStrength,        // %
    rpSpeed,           // %, 100 is proportional to the overlap, the highest is at once
    rpAngle,           // degrees; 360 is the whole gradient, or all the hues
    rpPosition,        // position in the gradient, thousandths
    rpColor,           // $RRGGBB
    rpCenterX, rpCenterY,   // % of the picture
    rpRadius);         // % of half the shorter side

  TReactionRange = record
    Low, High: integer;
  end;

  TReaction = record
  private
    function GetParam(p: TReactionParam): integer;
    procedure SetParam(p: TReactionParam; value: integer);
  public
    Mode: TReactionMode;
    Inside: boolean;           // also between the transforms of the group
    Values: array[TReactionMode, TReactionParam] of integer;   // each mode keeps its own
    function Has(p: TReactionParam): boolean;
    function Active: boolean;
    function UsesGradient: boolean;
    procedure Reset;           // default values of this mode
    function Changed: boolean;
    property Params[p: TReactionParam]: integer read GetParam write SetParam;
  end;

  TReactions = record
    Groups: array[0..MAX_GROUPS - 1] of TReaction;
    Order: array[0..MAX_GROUPS - 1] of integer;      // from the lowest group to the highest
    function AsText: string;                         // empty if nothing was changed; no spaces, no commas
    function FromText(const s: string): boolean;     // false, and nothing changes, if it is not valid
    procedure Move(group, steps: integer);           // up (positive) or down in the stack
  end;

  TIndexArray = array of array of double;

  // The points of each group, or of each transform of the groups that react with themselves: then the same group
  // is there more than once. Those of the layer "Rest" are what the others leave of the total.
  TReactionLayers = record
    Rest: integer;                   // its group
    Groups: array of integer;
    Buckets: array of TBucketArray;
    // sum of the positions in the gradient; the last one is of all the points. It can be alone, if there is one group
    Index: array of TIndexArray;
    function Used: boolean;
    procedure Clear;
  end;

  TReactionColor = array[0..2] of double;

  // developed values: red, green, blue, opacity (before gamma)
  TDeveloped = array[0..3] of double;
  TReactionPart = record
    Light: TDeveloped;               // the group alone
    Below: TDeveloped;               // the group with all those below it
    Count, Index: double;            // of the group
  end;

  TReactor = class
  private
    FGroups: array of TReaction;     // those that have points, from the lowest
    FMap: TColorMap;
    FGamma: double;
    FWidth, FHeight: integer;
  public
    Order: array of integer;
    constructor Create(const reactions: TReactions; const layers: TReactionLayers; const map: TColorMap;
      gamma: double; width, height: integer);
    // parts are in the order of Order; pixel becomes what it is with the reactions
    procedure React(const parts: array of TReactionPart; x, y: integer; var pixel: TDeveloped);
  end;

const
  // for files and command line
  ReactionModeNames: array[TReactionMode] of string = ('original', 'gradient', 'gradient-to', 'gradient-color',
    'gradient-around', 'add', 'screen', 'difference', 'opposite', 'saturate', 'exclude', 'vivid', 'hue', 'gray', 'top-hue',
    'top-light', 'top-color', 'cover', 'subtract', 'multiply', 'intersect');
  ReactionParamNames: array[TReactionParam] of string = ('strength', 'speed', 'angle', 'position', 'color', 'x', 'y', 'radius');

  ReactionRanges: array[TReactionParam] of TReactionRange = (
    (Low: 0; High: 100), (Low: 5; High: 10000), (Low: -360; High: 360), (Low: 0; High: 1000), (Low: 0; High: $FFFFFF),
    (Low: 0; High: 100), (Low: 0; High: 100), (Low: 1; High: 300));

  // the ranges are those of the sliders; who types a number, or writes it in a file, can go on up to these
  ReactionLimits: array[TReactionParam] of TReactionRange = (
    (Low: 0; High: 1000), (Low: 1; High: 1000000), (Low: -36000; High: 36000), (Low: 0; High: 1000), (Low: 0; High: $FFFFFF),
    (Low: -1000; High: 1000), (Low: -1000; High: 1000), (Low: 1; High: 10000));

function DefaultReactions: TReactions;
function ReactionDefault(m: TReactionMode; p: TReactionParam): integer;
function ReactionModeFromName(const s: string; out mode: TReactionMode): boolean;
function GroupName(group: integer): string;
function GroupFromName(const s: string): integer;     // -1 if there is no such group
// Where a point of the gradient goes: always forward, starting again from the beginning after the end
function GradientForward(from, target, part: double): double;
function GradientColor(const map: TColorMap; t: double): TReactionColor;
// colours, 0 to 1
function ColorLight(const c: TReactionColor): double;
function ColorWithLight(const c: TReactionColor; wanted: double): TReactionColor;
function ColorVivid(const c: TReactionColor; saturation: double): TReactionColor;
function ColorTurned(const c: TReactionColor; degrees: double): TReactionColor;

// with a very small gamma, or a very high brightness, the power would not fit in a number
function PowerOf(x, exponent: double): double;

implementation

uses
  SysUtils, Math;

function PowerOf(x, exponent: double): double;
begin
  if (x > 1) and (exponent * Ln(x) > 500) then Result := 1e200
  else Result := Power(x, exponent);
end;

function ReactionDefault(m: TReactionMode; p: TReactionParam): integer;
begin
  case p of
    rpStrength, rpSpeed: Result := 100;
    rpAngle: if m = rmGradientAround then Result := 360 else Result := 120;
    rpPosition: Result := 800;
    rpColor: Result := $FFFFFF;
    rpRadius: Result := 90;
    else Result := 50;
  end;
end;

function DefaultReactions: TReactions;
var
  i: integer;
  m: TReactionMode;
  p: TReactionParam;
begin
  for i := 0 to MAX_GROUPS - 1 do begin
    Result.Order[i] := i;
    Result.Groups[i].Mode := rmOriginal;
    Result.Groups[i].Inside := false;
    for m := Low(TReactionMode) to High(TReactionMode) do
      for p := Low(TReactionParam) to High(TReactionParam) do Result.Groups[i].Values[m, p] := ReactionDefault(m, p);
  end;
end;

function ReactionModeFromName(const s: string; out mode: TReactionMode): boolean;
var
  m: TReactionMode;
begin
  for m := Low(TReactionMode) to High(TReactionMode) do
    if SameText(s, ReactionModeNames[m]) then begin
      mode := m;
      exit(true);
    end;
  mode := rmOriginal;
  Result := false;
end;

function GroupName(group: integer): string;
begin
  Result := Chr(Ord('A') + EnsureRange(group, 0, MAX_GROUPS - 1));
end;

function GroupFromName(const s: string): integer;
begin
  Result := -1;
  if Length(s) = 1 then Result := Ord(UpCase(s[1])) - Ord('A');
  if (Result < 0) or (Result >= MAX_GROUPS) then Result := -1;
end;

function GradientForward(from, target, part: double): double;
begin
  if from > target then target := target + 1;
  Result := from + (target - from) * part;
  if Result > 1 then Result := Result - 1;
end;

{ TReaction }

function TReaction.Has(p: TReactionParam): boolean;
begin
  case p of
    rpStrength, rpSpeed: Result := Mode <> rmOriginal;
    rpAngle: Result := Mode in [rmGradient, rmGradientColor, rmGradientAround, rmHue];
    rpPosition: Result := Mode = rmGradientTo;
    rpColor: Result := Mode = rmGradientColor;
    else Result := Mode = rmGradientAround;
  end;
end;

function TReaction.Active: boolean;
begin
  Result := (Mode <> rmOriginal) and (Params[rpStrength] > 0);
end;

function TReaction.UsesGradient: boolean;
begin
  Result := Mode in [rmGradient..rmGradientAround];
end;

procedure TReaction.Reset;
var
  p: TReactionParam;
begin
  for p := Low(TReactionParam) to High(TReactionParam) do Values[Mode, p] := ReactionDefault(Mode, p);
end;

function TReaction.Changed: boolean;
var
  p: TReactionParam;
begin
  Result := false;
  for p := Low(TReactionParam) to High(TReactionParam) do
    if Has(p) and (Values[Mode, p] <> ReactionDefault(Mode, p)) then Result := true;
end;

function TReaction.GetParam(p: TReactionParam): integer;
begin
  Result := Values[Mode, p];
end;

procedure TReaction.SetParam(p: TReactionParam; value: integer);
begin
  Values[Mode, p] := EnsureRange(value, ReactionLimits[p].Low, ReactionLimits[p].High);
end;

{ TReactions }

// The groups from the lowest, each with its mode and the values that are not the default ones:
// A/B:screen:speed=300/C:gradient-color:inside:color=FF8000
function TReactions.AsText: string;
var
  i, last: integer;
  p: TReactionParam;
begin
  // the groups at the end that are as they were are left out
  last := MAX_GROUPS - 1;
  while (last >= 0) and (Order[last] = last) and (Groups[last].Mode = rmOriginal) and not Groups[last].Inside do dec(last);
  Result := '';
  for i := 0 to last do begin
    if i > 0 then Result := Result + '/';
    Result := Result + GroupName(Order[i]);
    with Groups[Order[i]] do begin
      if (Mode = rmOriginal) and not Inside then continue;
      Result := Result + ':' + ReactionModeNames[Mode];
      if Inside then Result := Result + ':inside';
      for p := Low(TReactionParam) to High(TReactionParam) do
        if Has(p) and (Values[Mode, p] <> ReactionDefault(Mode, p)) then begin
          Result := Result + ':' + ReactionParamNames[p] + '=';
          if p = rpColor then Result := Result + IntToHex(Values[Mode, p], 6)
          else Result := Result + IntToStr(Values[Mode, p]);
        end;
    end;
  end;
end;

function TReactions.FromText(const s: string): boolean;
var
  new: TReactions;
  rest, entry, word, name: string;
  group, i, n, value: integer;
  seen: array[0..MAX_GROUPS - 1] of boolean;
  p, found: TReactionParam;

  function Cut(var from: string; separator: char): string;
  var
    k: integer;
  begin
    k := Pos(separator, from);
    if k = 0 then k := Length(from) + 1;
    Result := Copy(from, 1, k - 1);
    Delete(from, 1, k);
  end;

begin
  Result := false;
  new := DefaultReactions;
  FillChar(seen, SizeOf(seen), 0);
  n := 0;
  rest := Trim(s);
  while rest <> '' do begin
    entry := Cut(rest, '/');
    group := GroupFromName(Cut(entry, ':'));
    if (group < 0) or seen[group] then exit;
    seen[group] := true;
    new.Order[n] := group;
    inc(n);
    if entry = '' then continue;
    if not ReactionModeFromName(Cut(entry, ':'), new.Groups[group].Mode) then exit;
    while entry <> '' do begin
      word := Cut(entry, ':');
      if SameText(word, 'inside') then begin
        new.Groups[group].Inside := true;
        continue;
      end;
      name := Cut(word, '=');
      i := -1;
      found := rpStrength;
      for p := Low(TReactionParam) to High(TReactionParam) do
        if SameText(name, ReactionParamNames[p]) and new.Groups[group].Has(p) then begin
          found := p;
          i := Ord(p);
        end;
      if i < 0 then exit;
      if found = rpColor then word := '$' + word;
      if not TryStrToInt(word, value) or (value < ReactionLimits[found].Low) or (value > ReactionLimits[found].High) then exit;
      new.Groups[group].Params[found] := value;
    end;
  end;
  // those that are not mentioned stay above, in their order
  for i := 0 to MAX_GROUPS - 1 do
    if not seen[i] then begin
      new.Order[n] := i;
      inc(n);
    end;
  self := new;
  Result := true;
end;

procedure TReactions.Move(group, steps: integer);
var
  i, k: integer;
begin
  for i := 0 to MAX_GROUPS - 1 do
    if Order[i] = group then begin
      k := EnsureRange(i + steps, 0, MAX_GROUPS - 1);
      steps := i;
      while steps <> k do begin
        Order[steps] := Order[steps + Sign(k - steps)];
        inc(steps, Sign(k - steps));
      end;
      Order[k] := group;
      exit;
    end;
end;

{ TReactionLayers }

function TReactionLayers.Used: boolean;
begin
  Result := (Length(Groups) > 0) or (Length(Index) > 0);
end;

procedure TReactionLayers.Clear;
begin
  Rest := 0;
  Groups := nil;
  Buckets := nil;
  Index := nil;
end;

{ colours, 0 to 1 }

function Light(const c: TReactionColor): double; inline;
begin
  Result := 0.3 * c[0] + 0.59 * c[1] + 0.11 * c[2];
end;

function Saturation(const c: TReactionColor): double; inline;
begin
  Result := MaxValue(c) - MinValue(c);
end;

function Mix(const a, b: TReactionColor; part: double): TReactionColor;
var
  i: integer;
begin
  for i := 0 to 2 do Result[i] := a[i] + (b[i] - a[i]) * part;
end;

// the same colour with another brightness; what goes out of the range comes back towards the grey
function WithLight(const c: TReactionColor; wanted: double): TReactionColor;
var
  i: integer;
  d, low, high: double;
begin
  d := wanted - Light(c);
  for i := 0 to 2 do Result[i] := c[i] + d;
  low := MinValue(Result);
  if low < 0 then
    for i := 0 to 2 do Result[i] := wanted + (Result[i] - wanted) * wanted / Max(wanted - low, 1e-9);
  high := MaxValue(Result);
  if high > 1 then
    for i := 0 to 2 do Result[i] := wanted + (Result[i] - wanted) * (1 - wanted) / Max(high - wanted, 1e-9);
end;

function WithSaturation(const c: TReactionColor; wanted: double): TReactionColor;
var
  i: integer;
  low, d: double;
begin
  low := MinValue(c);
  d := MaxValue(c) - low;
  for i := 0 to 2 do
    if d > 1e-6 then Result[i] := (c[i] - low) / d * wanted else Result[i] := 0;
end;

// A grey has no hue: near it the effect vanishes, instead of showing the grain in all the colours
function Vivid(const c: TReactionColor; wanted: double): TReactionColor;
var
  sure: double;
begin
  sure := EnsureRange((Saturation(c) - 0.03) / 0.09, 0, 1);
  sure := sure * sure * (3 - 2 * sure);
  Result := WithLight(Mix(c, WithSaturation(c, wanted), sure), Light(c));
end;

// turns around the axis of the greys, with the same brightness
function TurnHue(const c: TReactionColor; degrees: double): TReactionColor;
var
  s, k, m: double;
begin
  s := Sin(DegToRad(degrees)) / Sqrt(3);
  k := Cos(DegToRad(degrees));
  m := (c[0] + c[1] + c[2]) / 3 * (1 - k);
  Result[0] := c[0] * k + (c[2] - c[1]) * s + m;
  Result[1] := c[1] * k + (c[0] - c[2]) * s + m;
  Result[2] := c[2] * k + (c[1] - c[0]) * s + m;
  Result := WithLight(Result, Light(c));
end;

function ColorLight(const c: TReactionColor): double;
begin
  Result := Light(c);
end;

function ColorWithLight(const c: TReactionColor; wanted: double): TReactionColor;
begin
  Result := WithLight(c, wanted);
end;

function ColorVivid(const c: TReactionColor; saturation: double): TReactionColor;
begin
  Result := Vivid(c, saturation);
end;

function ColorTurned(const c: TReactionColor; degrees: double): TReactionColor;
begin
  Result := TurnHue(c, degrees);
end;

// The colour of the full intersection. "average" is what it would be without reactions.
function Blend(const reaction: TReaction; const below, top, average: TReactionColor): TReactionColor;
var
  i: integer;
  strongest: double;
begin
  Result := average;
  strongest := Max(Saturation(below), Saturation(top));
  case reaction.Mode of
    rmAdd: for i := 0 to 2 do Result[i] := Min(1, below[i] + top[i]);
    rmScreen: for i := 0 to 2 do Result[i] := below[i] + top[i] - below[i] * top[i];
    rmDifference: for i := 0 to 2 do Result[i] := Abs(below[i] - top[i]);
    rmSubtract: for i := 0 to 2 do Result[i] := Max(0, below[i] - top[i]);
    rmMultiply: for i := 0 to 2 do Result[i] := below[i] * top[i];
    rmCover: Result := top;
    rmVivid: Result := Vivid(average, strongest);
    rmHue: Result := TurnHue(Vivid(average, strongest), reaction.Params[rpAngle]);
    rmOpposite: Result := TurnHue(Vivid(average, strongest), 180);
    rmSaturate: Result := Vivid(average, 1);
    rmGray: for i := 0 to 2 do Result[i] := Light(average);
    rmTopHue: Result := WithLight(WithSaturation(top, Saturation(below)), Light(below));
    rmTopLight: Result := WithLight(below, Light(top));
    rmTopColor: Result := WithLight(top, Light(below));
  end;
end;

{ TReactor }

constructor TReactor.Create(const reactions: TReactions; const layers: TReactionLayers; const map: TColorMap;
  gamma: double; width, height: integer);
var
  i, j, n: integer;
begin
  inherited Create;
  FMap := map;
  FGamma := gamma;
  FWidth := width;
  FHeight := height;
  n := 0;
  SetLength(Order, Length(layers.Groups) + 1);
  SetLength(FGroups, Length(Order));
  // all the points together, when nobody asked to keep them apart
  Order[0] := -1;
  FGroups[0] := reactions.Groups[0];
  for i := 0 to MAX_GROUPS - 1 do
    for j := -1 to High(layers.Groups) do
      if ((j < 0) and (layers.Rest = reactions.Order[i])) or ((j >= 0) and (layers.Groups[j] = reactions.Order[i])) then begin
        Order[n] := j;               // number of the layer; -1 is the rest
        FGroups[n] := reactions.Groups[reactions.Order[i]];
        inc(n);
      end;
end;

function GradientColor(const map: TColorMap; t: double): TReactionColor;
var
  i, c: integer;
begin
  if (t < 0) or (t > 1) then t := t - Floor(t);
  t := t * 255;
  i := Min(Trunc(t), 254);
  // as the renderer does, the brightest value is 255/256
  for c := 0 to 2 do Result[c] := (map[i][c] + (map[i + 1][c] - map[i][c]) * (t - i)) / 256;
end;

procedure TReactor.React(const parts: array of TReactionPart; x, y: integer; var pixel: TDeveloped);
var
  i, c: integer;
  count, before, index, visible, overlap, reached, strength, position, turn, part, half: double;
  color, old, new, target: TReactionColor;
  touched: boolean;

  function Opacity(const v: TDeveloped): double;
  begin
    if v[3] <= 0 then exit(0);
    if v[3] >= 1 then exit(1);
    Result := PowerOf(v[3], FGamma);
  end;

  function ColorOf(const v: TDeveloped): TReactionColor;
  var
    k: integer;
  begin
    for k := 0 to 2 do
      if v[3] > 0 then Result[k] := v[k] / v[3] else Result[k] := 0;
  end;

begin
  if pixel[3] <= 0 then exit;
  touched := false;
  count := parts[0].Count;
  index := parts[0].Index;
  visible := 1;                      // part of the opacity that the reactions have left
  color := ColorOf(parts[0].Below);
  old := color;                      // the same without reactions
  for i := 1 to High(FGroups) do begin
    strength := FGroups[i].Params[rpStrength] / 100;
    if FGroups[i].Mode = rmOriginal then strength := 0;
    overlap := 0;
    if (parts[i].Count > 0) and (count > 0) then
      // the more points cross, the more they react
      overlap := Min(Opacity(parts[i - 1].Below) * visible, Opacity(parts[i].Light));
    reached := 1 - Power(1 - overlap, FGroups[i].Params[rpSpeed] / 100);

    if parts[i].Count > 0 then begin
      before := count;
      count := count + parts[i].Count;
      index := index + parts[i].Index;
      // what is below keeps the changes it already has, for its share of the points
      new := ColorOf(parts[i].Below);
      target := new;
      for c := 0 to 2 do target[c] := new[c] + (color[c] - old[c]) * before / count;
      visible := (visible * before + parts[i].Count) / count;
      old := new;
      new := color;
      color := target;
    end;

    if strength = 0 then continue;
    case FGroups[i].Mode of
      rmIntersect: begin
        visible := visible * (1 - strength * (1 - reached));
        touched := true;
      end;
      rmExclude:
        if reached > 0 then begin
          visible := visible * (1 - strength * reached);
          touched := true;
        end;
      else
        if reached > 0 then begin
          touched := true;
          if FGroups[i].UsesGradient then begin
            position := EnsureRange(index / count, 0, 1);
            turn := FGroups[i].Params[rpAngle] / 360;
            // the average position has not the average colour: a short passage hides it
            part := 1 - Power(1 - reached, 5);
            case FGroups[i].Mode of
              rmGradientTo: target := GradientColor(FMap, GradientForward(position, FGroups[i].Params[rpPosition] / 1000, reached));
              rmGradientAround: begin
                half := Max(1, Min(FWidth, FHeight) / 2);
                turn := turn * Max(0, 1 - Hypot(x - FGroups[i].Params[rpCenterX] / 100 * FWidth,
                  y - FGroups[i].Params[rpCenterY] / 100 * FHeight) / (half * FGroups[i].Params[rpRadius] / 100));
                target := GradientColor(FMap, position + turn);
              end;
              else target := GradientColor(FMap, position + turn * reached);
            end;
            if FGroups[i].Mode = rmGradientColor then begin
              c := FGroups[i].Params[rpColor];
              new[0] := (c shr 16) / 255;
              new[1] := ((c shr 8) and 255) / 255;
              new[2] := (c and 255) / 255;
              target := Mix(target, new, reached);
            end;
            color := Mix(color, target, part * strength);
          end
          else
            color := Mix(color, Blend(FGroups[i], new, ColorOf(parts[i].Light), color), reached * strength);
        end;
    end;
    // beyond 100 % the colour goes past the one of the reaction, but it remains a colour
    if strength > 1 then begin
      visible := EnsureRange(visible, 0, 1);
      for c := 0 to 2 do color[c] := EnsureRange(color[c], 0, 1);
    end;
  end;
  if not touched then exit;          // exactly the pixel it was
  if visible < 1 then
    if visible <= 0 then pixel[3] := 0
    else if FGamma > 0 then pixel[3] := pixel[3] * Power(visible, 1 / FGamma)
    else pixel[3] := pixel[3] * visible;
  for c := 0 to 2 do pixel[c] := EnsureRange(color[c], 0, 1) * pixel[3];
end;

end.
