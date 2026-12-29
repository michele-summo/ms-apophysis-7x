{
  How the fractal and its background act on each other: how much the fractal covers, how its colours react with that of
  the background, its light and its shadow on it, the colour that it takes from it.

  The settings are those of the whole fractal; each group of transforms can have its own (Own). Two parts:
  - the colours, one pixel at a time while the picture is developed, where the groups are still apart (TGroundReactor).
    As in the reactions between groups, the more points there are the more they react, and the speed says how soon;
  - opacity, light, shadow and tint, on the finished picture (ApplyBackdrop).
  Nothing is done if the picture is transparent: there must be a background. The lengths are in thousandths of the size
  of the picture (the square root of width by height), so that a preview looks like the final render. }
unit BackdropFilter;

{$mode delphi}{$H+}

interface

uses
  Classes, SysUtils, ScanBuf, cmap, ColorReactions;

type
  TBackdropParam = (bpLight, bpLightSize, bpShadow, bpShadowSize, bpShadowDistance, bpShadowAngle, bpReflection, bpBlend,
    bpOpacity, bpSpeed, bpAngle, bpPosition, bpColor);
  // first those that can be seen on any background
  TBlendMode = (bmNormal, bmContrast, bmGradient, bmGradientTo, bmColor, bmHue, bmOpposite, bmExclude,
    bmOverlay, bmMultiply, bmScreen, bmAdd, bmDifference, bmSaturate, bmGray);
  // what a way to react does with a colour of the background: nothing, nearly the same colour as the background
  TBlendEffect = (beSeen, beNothing, beVanishes);

  TBackdropParams = array[TBackdropParam] of integer;
  TBackdropRule = record
    Mode: TBlendMode;
    Params: TBackdropParams;
    function Active: boolean;
    function UsesGradient: boolean;
    // whether the parameter counts with these settings
    function Counts(p: TBackdropParam): boolean;
    function Same(const other: TBackdropRule): boolean;
  end;

  TBackdrop = record
  private
    function GetRule(group: integer): TBackdropRule;
    procedure SetRule(group: integer; const value: TBackdropRule);
  public
    Mode: TBlendMode;
    Params: TBackdropParams;
    Own: array[0..MAX_GROUPS - 1] of boolean;
    OwnRules: array[0..MAX_GROUPS - 1] of TBackdropRule;
    function Active: boolean;
    function AsText: string;                           // '' if it does nothing
    function FromText(const s: string): boolean;       // false: it is as it was
    procedure Limit;
    function Same(const other: TBackdrop): boolean;
    function Counts(p: TBackdropParam): boolean;
    // the settings of a group; -1 is the whole fractal, those of the groups that have not their own
    property Rules[group: integer]: TBackdropRule read GetRule write SetRule;
  end;

  TBackdropColor = array[0..2] of byte;                // red, green, blue

  // What a pixel has of the settings, when it is not the same everywhere: opacity, light, shadow, tint, in parts of
  // the highest value among the groups
  TPixelRule = array[0..3] of byte;
  TRuleScale = array[0..3] of double;                  // of 255

  // The colours of the fractal on its background, while the pixels are developed
  TGroundReactor = class
  private
    FRules: array of TBackdropRule;
    FMap: TColorMap;
    FGamma: double;
    FBack: TReactionColor;
    FInverted, FNeeded, FVaries: boolean;
    FScale: TRuleScale;
    function Position(const color: TReactionColor): double;
  public
    // groups: that of each part
    constructor Create(const backdrop: TBackdrop; const groups: array of integer; const map: TColorMap; gamma: double;
      const back: TBackdropColor; inverted: boolean);
    // a part without points in the gradient has a negative Index
    procedure React(const parts: array of TReactionPart; var pixel: TDeveloped; out rule: TPixelRule);
    property Needed: boolean read FNeeded;             // otherwise the pixels stay as they are
    property Varies: boolean read FVaries;             // the rules of the pixels are not all the same
    property Scale: TRuleScale read FScale;
  end;

  // What the automatic choice looks at
  TBackdropLook = record
    Lit: double;              // mean light of the fractal where it is seen, 0 to 1
    Back: double;             // light of the background
    Colour: double;           // how far the background is from a grey
    Spread, Shade: double;    // of the light and of the shadow on the background near the fractal, at full strength
    Seen: double;             // part of the picture where the fractal is
    Cover: double;            // mean opacity there
  end;

const
  BackdropParamNames: array[TBackdropParam] of string = ('light', 'light-size', 'shadow', 'shadow-size',
    'shadow-distance', 'shadow-angle', 'reflection', 'blend-strength', 'opacity', 'speed', 'angle', 'position', 'color');
  BlendModeNames: array[TBlendMode] of string = ('normal', 'contrast', 'gradient', 'gradient-to', 'color', 'hue', 'opposite', 'exclude',
    'overlay', 'multiply', 'screen', 'add', 'difference', 'saturate', 'gray');
  // the ranges of the sliders; who types a number can go on up to the limits
  BackdropLow: TBackdropParams = (0, 1, 0, 1, 0, 0, 0, 0, 0, 5, -360, 0, 0);
  BackdropHigh: TBackdropParams = (200, 200, 100, 200, 100, 359, 100, 100, 300, 10000, 360, 1000, $FFFFFF);
  BackdropMost: TBackdropParams = (1000, 1000, 200, 1000, 1000, 359, 100, 1000, 2000, 1000000, 36000, 1000, $FFFFFF);
  BackdropLeast: TBackdropParams = (0, 1, 0, 1, 0, 0, 0, 0, 0, 1, -36000, 0, 0);
  BackdropDefault: TBackdropParams = (0, 25, 0, 10, 8, 45, 0, 100, 100, 100, 120, 800, $FF8000);
  // the others are of the whole scene
  OfEachGroup = [bpLight, bpShadow, bpReflection, bpBlend, bpOpacity, bpSpeed, bpAngle, bpPosition, bpColor];

function DefaultRule: TBackdropRule;
function DefaultBackdrop: TBackdrop;
function BlendModeFromName(const name: string; out mode: TBlendMode): boolean;
// what the settings do with this background, at full strength
function EffectOf(const rule: TBackdropRule; const back: TBackdropColor): TBlendEffect;

// colors: rows of blue, green, red; alpha: how much of each pixel is the fractal; rules: 4 bytes for each pixel, or nil if
// it is the same everywhere; unit_: a thousandth of the size of the picture, in pixels (0: of this one)
procedure ApplyBackdrop(colors, alpha, rules: TScanBuffer; const scale: TRuleScale; const back: TBackdropColor;
  const backdrop: TBackdrop; threads: integer; unit_: double = 0);
function RuleScale(const rule: TBackdropRule): TRuleScale;
function LookAtBackdrop(colors, alpha: TScanBuffer; const back: TBackdropColor; const backdrop: TBackdrop): TBackdropLook;
// good values for a picture
function BackdropFor(const look: TBackdropLook): TBackdrop;

implementation

uses
  Math, WinCompat, CpuLimit;

type
  TField = array of array of array[0..3] of single;    // red, green, blue, opacity; one cell for some pixels
  TPart = array[0..3] of single;

  TBackdropJob = class;

  // the picture, blurred: it is calculated on a small one
  TBlur = record
    Cells: TField;
    Side: integer;            // pixels in a cell
    procedure Make(job: TBackdropJob; radius: double);
    procedure At(x, y: double; out value: array of single);
  end;

  TBackdropJob = class
    Colors, Alpha, Rules: TScanBuffer;
    Scale: TRuleScale;
    Back: TBackdropColor;
    Settings: TBackdrop;
    Near, Far, Dark: TBlur;
    ShiftX, ShiftY: double;
    Next: longint;
    procedure Own(x, y: integer; out part: TPart; out before: double; out rule: TRuleScale);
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

{ TBackdropRule }

function TBackdropRule.Counts(p: TBackdropParam): boolean;
begin
  case p of
    bpLightSize: Result := Params[bpLight] > 0;
    bpShadowSize, bpShadowDistance: Result := Params[bpShadow] > 0;
    bpShadowAngle: Result := (Params[bpShadow] > 0) and (Params[bpShadowDistance] > 0);
    bpBlend, bpSpeed: Result := Mode <> bmNormal;
    bpAngle: Result := Mode in [bmGradient, bmHue];
    bpPosition: Result := Mode = bmGradientTo;
    bpColor: Result := Mode = bmColor;
  else
    Result := true;
  end;
end;

function TBackdropRule.Active: boolean;
begin
  Result := (Params[bpLight] > 0) or (Params[bpShadow] > 0) or (Params[bpReflection] > 0) or (Params[bpOpacity] <> 100)
    or ((Mode <> bmNormal) and (Params[bpBlend] > 0));
end;

function TBackdropRule.UsesGradient: boolean;
begin
  Result := (Mode in [bmGradient, bmGradientTo]) and (Params[bpBlend] > 0);
end;

function TBackdropRule.Same(const other: TBackdropRule): boolean;
var
  p: TBackdropParam;
begin
  Result := Mode = other.Mode;
  for p := Low(p) to High(p) do
    if (p in OfEachGroup) and Counts(p) and (Params[p] <> other.Params[p]) then Result := false;
end;

function DefaultRule: TBackdropRule;
begin
  Result.Mode := bmNormal;
  Result.Params := BackdropDefault;
end;

{ TBackdrop }

function DefaultBackdrop: TBackdrop;
var
  i: integer;
begin
  Result.Mode := bmNormal;
  Result.Params := BackdropDefault;
  for i := 0 to MAX_GROUPS - 1 do begin
    Result.Own[i] := false;
    Result.OwnRules[i] := DefaultRule;
  end;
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

function TBackdrop.GetRule(group: integer): TBackdropRule;
var
  p: TBackdropParam;
begin
  if (group < 0) or not Own[group] then begin
    Result.Mode := Mode;
    Result.Params := Params;
    exit;
  end;
  Result := OwnRules[group];
  for p := Low(p) to High(p) do
    if not (p in OfEachGroup) then Result.Params[p] := Params[p];
end;

// what is of the whole scene is changed for all
procedure TBackdrop.SetRule(group: integer; const value: TBackdropRule);
var
  p: TBackdropParam;
begin
  if group < 0 then begin
    Mode := value.Mode;
    Params := value.Params;
    exit;
  end;
  for p := Low(p) to High(p) do
    if not (p in OfEachGroup) then Params[p] := value.Params[p];
  OwnRules[group] := value;
  Own[group] := true;
end;

function TBackdrop.Counts(p: TBackdropParam): boolean;
begin
  Result := Rules[-1].Counts(p);
end;

function TBackdrop.Active: boolean;
var
  i: integer;
begin
  Result := Rules[-1].Active;
  for i := 0 to MAX_GROUPS - 1 do
    if Own[i] and OwnRules[i].Active then Result := true;
end;

procedure TBackdrop.Limit;
var
  p: TBackdropParam;
  i: integer;
begin
  for p := Low(p) to High(p) do begin
    Params[p] := EnsureRange(Params[p], BackdropLeast[p], BackdropMost[p]);
    for i := 0 to MAX_GROUPS - 1 do OwnRules[i].Params[p] := EnsureRange(OwnRules[i].Params[p], BackdropLeast[p], BackdropMost[p]);
  end;
end;

function TBackdrop.Same(const other: TBackdrop): boolean;
begin
  Result := AsText = other.AsText;
end;

function ValueText(p: TBackdropParam; value: integer): string;
begin
  if p = bpColor then Result := IntToHex(value, 6) else Result := IntToStr(value);
end;

// First what is of the whole fractal, then the groups that have their own values:
// light=60/blend=contrast/B:opacity=50:blend=gradient:angle=90
function TBackdrop.AsText: string;
var
  p: TBackdropParam;
  i: integer;
  rule: TBackdropRule;
  scene: boolean;
begin
  Result := '';
  if not Active then exit;
  // the sizes count even if only a group has light or shadow
  scene := false;
  for i := 0 to MAX_GROUPS - 1 do
    if Own[i] and ((OwnRules[i].Params[bpLight] > 0) or (OwnRules[i].Params[bpShadow] > 0)) then scene := true;
  for p := Low(p) to High(p) do
    if (Counts(p) or (scene and not (p in OfEachGroup))) and (Params[p] <> BackdropDefault[p]) then
      Result := Result + '/' + BackdropParamNames[p] + '=' + ValueText(p, Params[p]);
  if Mode <> bmNormal then Result := Result + '/blend=' + BlendModeNames[Mode];
  for i := 0 to MAX_GROUPS - 1 do begin
    if not Own[i] then continue;
    rule := OwnRules[i];
    Result := Result + '/' + GroupName(i) + ':opacity=' + IntToStr(rule.Params[bpOpacity]);
    for p := Low(p) to High(p) do
      if (p in OfEachGroup) and (p <> bpOpacity) and rule.Counts(p) and (rule.Params[p] <> BackdropDefault[p]) then
        Result := Result + ':' + BackdropParamNames[p] + '=' + ValueText(p, rule.Params[p]);
    if rule.Mode <> bmNormal then Result := Result + ':blend=' + BlendModeNames[rule.Mode];
  end;
  Delete(Result, 1, 1);
end;

function TBackdrop.FromText(const s: string): boolean;
var
  list, own_: TStringList;
  found: TBackdrop;
  i, k, group: integer;
  rule: TBackdropRule;

  procedure Split(const text: string; separator: char; target: TStringList);
  begin
    target.StrictDelimiter := true;
    target.Delimiter := separator;
    target.DelimitedText := text;
  end;

  // one setting; of a group, if it has not to be of the whole scene
  function Read_(const item: string; ofGroup: boolean; var mode: TBlendMode; var params: TBackdropParams): boolean;
  var
    p: TBackdropParam;
    name, text: string;
    value: integer;
  begin
    Result := false;
    name := Copy(item, 1, Pos('=', item) - 1);
    text := Copy(item, Pos('=', item) + 1, MaxInt);
    if SameText(name, 'blend') then exit(BlendModeFromName(text, mode));
    for p := Low(p) to High(p) do
      if SameText(name, BackdropParamNames[p]) and (not ofGroup or (p in OfEachGroup)) then begin
        if p = bpColor then text := '$' + text;
        Result := TryStrToInt(text, value) and (value >= BackdropLeast[p]) and (value <= BackdropMost[p]);
        if Result then params[p] := value;
      end;
  end;

begin
  Result := false;
  found := DefaultBackdrop;
  list := TStringList.Create;
  own_ := TStringList.Create;
  try
    Split(Trim(s), '/', list);
    if list.Count = 0 then exit;
    for i := 0 to list.Count - 1 do begin
      if Copy(list[i], 2, 1) <> ':' then begin
        if not Read_(list[i], false, found.Mode, found.Params) then exit;
        continue;
      end;
      group := GroupFromName(Copy(list[i], 1, 1));
      if (group < 0) or found.Own[group] then exit;
      rule := DefaultRule;
      Split(Copy(list[i], 3, MaxInt), ':', own_);
      if own_.Count = 0 then exit;
      for k := 0 to own_.Count - 1 do
        if not Read_(own_[k], true, rule.Mode, rule.Params) then exit;
      found.OwnRules[group] := rule;
      found.Own[group] := true;
    end;
  finally
    list.Free;
    own_.Free;
  end;
  self := found;
  Result := true;
end;

{ The colours }

// Away from the light of the background, with a stronger colour: on white the fractal becomes darker, on black brighter
function Apart(const c, back: TReactionColor): TReactionColor;
var
  own_, wanted: double;
  i: integer;
begin
  own_ := ColorLight(c);
  if ColorLight(back) > 0.5 then wanted := 0.45 * own_ else wanted := own_ + 0.55 * (1 - own_);
  for i := 0 to 2 do Result[i] := EnsureRange(own_ + 1.8 * (c[i] - own_), 0, 1);
  Result := ColorWithLight(Result, wanted);
end;

// the hue on the other side of that of the background; if it is a grey, on the other side of its own
function Opposite(const c, back: TReactionColor): TReactionColor;
var
  strong: double;
  i: integer;
begin
  strong := MaxValue(back) - MinValue(back);
  if strong < 0.05 then exit(ColorTurned(c, 180));
  for i := 0 to 2 do Result[i] := 0.5 - (back[i] - ColorLight(back)) / strong * 0.6;
  Result := ColorWithLight(Result, ColorLight(c));
end;

// the colours that need no more than the two
function Reacted(const rule: TBackdropRule; const c, back: TReactionColor): TReactionColor;
var
  i: integer;
begin
  Result := c;
  case rule.Mode of
    bmContrast: Result := Apart(c, back);
    bmColor: begin
      Result[0] := (rule.Params[bpColor] shr 16) / 255;
      Result[1] := ((rule.Params[bpColor] shr 8) and 255) / 255;
      Result[2] := (rule.Params[bpColor] and 255) / 255;
    end;
    bmHue: Result := ColorTurned(ColorVivid(c, MaxValue(c) - MinValue(c)), rule.Params[bpAngle]);
    bmOpposite: Result := Opposite(c, back);
    bmSaturate: Result := ColorVivid(c, 1);
    bmGray: for i := 0 to 2 do Result[i] := ColorLight(c);
    bmAdd: for i := 0 to 2 do Result[i] := Min(1, back[i] + c[i]);
    bmScreen: for i := 0 to 2 do Result[i] := back[i] + c[i] - back[i] * c[i];
    bmMultiply: for i := 0 to 2 do Result[i] := back[i] * c[i];
    bmOverlay: for i := 0 to 2 do
      if back[i] <= 0.5 then Result[i] := 2 * back[i] * c[i] else Result[i] := 1 - 2 * (1 - back[i]) * (1 - c[i]);
    bmDifference: for i := 0 to 2 do Result[i] := Abs(back[i] - c[i]);
  end;
end;

function EffectOf(const rule: TBackdropRule; const back: TBackdropColor): TBlendEffect;
const
  SAMPLES: array[0..5] of TReactionColor = ((0.7, 0.5, 0.2), (0.2, 0.4, 0.7), (0.3, 0.6, 0.3), (0.6, 0.2, 0.5), (0.5, 0.5, 0.5), (0.8, 0.7, 0.6));
var
  i, c: integer;
  changed, apart_: double;
  ground, now_: TReactionColor;
begin
  Result := beSeen;
  if rule.Mode in [bmNormal, bmGradient, bmGradientTo, bmExclude] then exit;
  for c := 0 to 2 do ground[c] := back[c] / 255;
  changed := 0;
  apart_ := 0;
  for i := 0 to High(SAMPLES) do begin
    now_ := Reacted(rule, SAMPLES[i], ground);
    for c := 0 to 2 do begin
      changed := changed + Abs(now_[c] - SAMPLES[i][c]) / 3 / Length(SAMPLES);
      apart_ := apart_ + Abs(now_[c] - ground[c]) / 3 / Length(SAMPLES);
    end;
  end;
  if changed < 0.04 then Result := beNothing
  else if apart_ < 0.06 then Result := beVanishes;
end;

{ TGroundReactor }

function RuleScale(const rule: TBackdropRule): TRuleScale;
begin
  Result[0] := rule.Params[bpOpacity] / 100;
  Result[1] := rule.Params[bpLight] / 100;
  Result[2] := rule.Params[bpShadow] / 100;
  Result[3] := rule.Params[bpReflection] / 100;
end;

constructor TGroundReactor.Create(const backdrop: TBackdrop; const groups: array of integer; const map: TColorMap;
  gamma: double; const back: TBackdropColor; inverted: boolean);
var
  i, k: integer;
  own_, first: TRuleScale;
begin
  inherited Create;
  FMap := map;
  FGamma := gamma;
  FInverted := inverted;
  for i := 0 to 2 do FBack[i] := back[i] / 255;
  SetLength(FRules, Length(groups));
  for k := 0 to 3 do FScale[k] := 0;
  for i := 0 to High(groups) do begin
    FRules[i] := backdrop.Rules[groups[i]];
    own_ := RuleScale(FRules[i]);
    if i = 0 then first := own_;
    for k := 0 to 3 do begin
      if own_[k] <> first[k] then FVaries := true;
      FScale[k] := Max(FScale[k], own_[k]);
    end;
    if (FRules[i].Mode <> bmNormal) and (FRules[i].Params[bpBlend] > 0) then FNeeded := true;
    if (FRules[i].Mode = bmExclude) and (FRules[i].Params[bpBlend] > 0) then FVaries := true;
  end;
  if FVaries then FNeeded := true;
end;

// where the gradient has a colour like this: for the pictures that were made without the positions of the points
function TGroundReactor.Position(const color: TReactionColor): double;
var
  i: integer;
  d, best: double;
begin
  Result := 0;
  best := MaxDouble;
  for i := 0 to 255 do begin
    d := Sqr(FMap[i][0] / 256 - color[0]) + Sqr(FMap[i][1] / 256 - color[1]) + Sqr(FMap[i][2] / 256 - color[2]);
    if d >= best then continue;
    best := d;
    Result := i / 255;
  end;
end;

function Inverted(const c: TReactionColor): TReactionColor;
var
  d: double;
  i: integer;
begin
  d := 1 - MaxValue(c) - MinValue(c);
  for i := 0 to 2 do Result[i] := c[i] + d;
end;

procedure TGroundReactor.React(const parts: array of TReactionPart; var pixel: TDeveloped; out rule: TPixelRule);
var
  i, c: integer;
  count, share, opacity, reached, strength, seen, place, kept: double;
  whole, mean, own_, target, sum: TReactionColor;
  used: TRuleScale;

  function ColorOf(const v: TDeveloped): TReactionColor;
  var
    k: integer;
  begin
    for k := 0 to 2 do
      if v[3] > 0 then Result[k] := v[k] / v[3] else Result[k] := 0;
  end;

begin
  for c := 0 to 3 do rule[c] := 255;
  if pixel[3] <= 0 then exit;
  count := 0;
  for c := 0 to 2 do begin
    mean[c] := 0;
    sum[c] := 0;
  end;
  for c := 0 to 3 do used[c] := 0;
  for i := 0 to High(parts) do count := count + parts[i].Count;
  if count <= 0 then exit;
  whole := ColorOf(pixel);
  for i := 0 to High(parts) do begin
    if parts[i].Count <= 0 then continue;
    own_ := ColorOf(parts[i].Light);
    for c := 0 to 2 do mean[c] := mean[c] + own_[c] * parts[i].Count / count;
  end;
  seen := 0;
  for i := 0 to High(parts) do begin
    if parts[i].Count <= 0 then continue;
    share := parts[i].Count / count;
    // the colour of the group, with what the reactions between the groups have made of the pixel
    own_ := ColorOf(parts[i].Light);
    for c := 0 to 2 do own_[c] := EnsureRange(own_[c] + whole[c] - mean[c], 0, 1);
    kept := FRules[i].Params[bpOpacity] / 100;
    strength := FRules[i].Params[bpBlend] / 100;
    if (FRules[i].Mode <> bmNormal) and (strength > 0) then begin
      // the more points, the more they react
      opacity := parts[i].Light[3];
      if (opacity > 0) and (opacity < 1) then opacity := Power(opacity, FGamma) else opacity := EnsureRange(opacity, 0, 1);
      reached := 1 - Power(1 - opacity, FRules[i].Params[bpSpeed] / 100);
      if FRules[i].Mode = bmExclude then kept := kept * Max(0, 1 - strength * reached)
      else begin
        if FRules[i].UsesGradient then begin
          if parts[i].Index >= 0 then place := EnsureRange(parts[i].Index / parts[i].Count, 0, 1) else place := Position(own_);
          if FRules[i].Mode = bmGradientTo then
            target := GradientColor(FMap, GradientForward(place, FRules[i].Params[bpPosition] / 1000, reached))
          else
            target := GradientColor(FMap, place + FRules[i].Params[bpAngle] / 360 * reached);
          // the average position has not the average colour: a short passage hides it
          reached := 1 - Power(1 - reached, 5);
        end
        else if FInverted then target := Inverted(Reacted(FRules[i], Inverted(own_), FBack))
        else target := Reacted(FRules[i], own_, FBack);
        for c := 0 to 2 do own_[c] := EnsureRange(own_[c] + (target[c] - own_[c]) * reached * strength, 0, 1);
      end;
    end;
    share := share * kept;
    seen := seen + share;
    for c := 0 to 2 do sum[c] := sum[c] + share * own_[c];
    used[1] := used[1] + share * FRules[i].Params[bpLight] / 100;
    used[2] := used[2] + share * FRules[i].Params[bpShadow] / 100;
    used[3] := used[3] + share * FRules[i].Params[bpReflection] / 100;
  end;
  used[0] := seen;
  if seen > 0 then begin
    for c := 1 to 3 do used[c] := used[c] / seen;
    for c := 0 to 2 do pixel[c] := sum[c] / seen * pixel[3];
  end;
  for c := 0 to 3 do
    if FScale[c] > 0 then rule[c] := EnsureRange(Round(255 * used[c] / FScale[c]), 0, 255);
end;

{ TBlur }

procedure TBlur.Make(job: TBackdropJob; radius: double);
var
  x, y, i, c, w, h, reach: integer;
  v: TPart;
  rule: TRuleScale;
  counts: array of integer;
  weights: array of double;
  sum: array[0..3] of double;
  sigma, total, before: double;
  other: TField;
begin
  // the cell is a third of the deviation, that is half of the radius
  Side := Max(1, Trunc(radius / 6));
  w := (job.Colors.Width + Side - 1) div Side;
  h := (job.Colors.Height + Side - 1) div Side;
  Cells := nil;
  SetLength(Cells, h, w);
  SetLength(counts, w);
  for y := 0 to job.Colors.Height - 1 do begin
    if y mod Side = 0 then FillDWord(counts[0], w, 0);
    for x := 0 to job.Colors.Width - 1 do begin
      job.Own(x, y, v, before, rule);
      // light and shadow of each group have their strength
      for c := 0 to 2 do Cells[y div Side][x div Side][c] := Cells[y div Side][x div Side][c] + v[c] * rule[1];
      Cells[y div Side][x div Side][3] := Cells[y div Side][x div Side][3] + v[3] * rule[2];
      inc(counts[x div Side]);
    end;
    if (y mod Side = Side - 1) or (y = job.Colors.Height - 1) then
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

// what the fractal has given to the pixel, 0 to 1, with its opacity; "before": the opacity that it had
procedure TBackdropJob.Own(x, y: integer; out part: TPart; out before: double; out rule: TRuleScale);
var
  c: integer;
  now_: double;
  p: PByte;
begin
  before := PByte(Alpha.Row[y])[x] / 255;
  p := PByte(Colors.Row[y]) + 3 * x;
  part[3] := before;
  for c := 0 to 2 do part[c] := Max(0, (p[2 - c] - (1 - before) * Back[c]) / 255);
  rule := Scale;
  if Rules <> nil then
    for c := 0 to 3 do rule[c] := rule[c] * PByte(Rules.Row[y])[4 * x + c] / 255;
  if (rule[0] = 1) or (before <= 0) then exit;
  if rule[0] <= 1 then now_ := before * rule[0] else now_ := 1 - Power(1 - before, rule[0]);
  for c := 0 to 2 do part[c] := part[c] * now_ / before;
  part[3] := now_;
end;

procedure TBackdropJob.DoRow(y: integer);
var
  x, c, before: integer;
  colorRow: PByte;
  own_, a, b: TPart;
  rule: TRuleScale;
  behind, colour: array[0..2] of double;
  was, opacity, light, most, dark_, mine, tint, ground, result_: double;
begin
  colorRow := PByte(Colors.Row[y]);
  ground := (RED_LIGHT * Back[0] + GREEN_LIGHT * Back[1] + BLUE_LIGHT * Back[2]) / 255;
  for x := 0 to Colors.Width - 1 do begin
    Own(x, y, own_, was, rule);
    opacity := own_[3];
    for c := 0 to 2 do behind[c] := Back[c] / 255;
    if Dark.Cells <> nil then begin
      Dark.At(x - ShiftX, y - ShiftY, a);
      dark_ := 1 - Min(1, a[3]);
      for c := 0 to 2 do behind[c] := behind[c] * dark_;
    end;
    if Near.Cells <> nil then begin
      Near.At(x, y, a);
      Far.At(x, y, b);
      for c := 0 to 2 do a[c] := 0.6 * a[c] + 0.4 * b[c];
      most := Max(a[0], Max(a[1], a[2]));
      // a bright background cannot become brighter: it takes the hue of the light
      if most > 0 then
        for c := 0 to 2 do begin
          light := Min(1, 2.5 * most) * ground * (1 - a[c] / most);
          behind[c] := (1 - (1 - behind[c]) * (1 - Min(1, a[c]))) * (1 - light);
        end;
    end;
    // only the differences: the colours can be stronger than their opacity
    for c := 0 to 2 do colour[c] := own_[c];
    if (opacity > 0) and (rule[3] > 0) then begin
      // as if the fractal were in the light of the background: the thinner it is, the more it takes its colour
      mine := (RED_LIGHT * own_[0] + GREEN_LIGHT * own_[1] + BLUE_LIGHT * own_[2]) / opacity;
      tint := Min(1, rule[3]) * (1 - opacity / 2);
      for c := 0 to 2 do begin
        if ground > 0.02 then most := mine * Back[c] / 255 / ground else most := own_[c] / opacity;
        colour[c] := (1 - tint) * own_[c] + tint * opacity * (0.55 * Min(1, most) + 0.45 * Back[c] / 255);
      end;
    end;
    for c := 0 to 2 do begin
      before := colorRow[3 * x + 2 - c];
      result_ := before / 255 - Max(0, (before - (1 - was) * Back[c]) / 255) - (1 - was) * Back[c] / 255
        + colour[c] + (1 - opacity) * behind[c];
      result_ := 255 * EnsureRange(result_, 0, 1);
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
    Breathe;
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

procedure ApplyBackdrop(colors, alpha, rules: TScanBuffer; const scale: TRuleScale; const back: TBackdropColor;
  const backdrop: TBackdrop; threads: integer; unit_: double);
var
  job: TBackdropJob;
  near_, far_, dark_: TBlur;
  others: array of TBackdropThread;
  i: integer;
begin
  if (colors.Width < 1) or (colors.Height < 1) then exit;
  if (scale[0] = 1) and (rules = nil) and (scale[1] = 0) and (scale[2] = 0) and (scale[3] = 0) then exit;
  if unit_ <= 0 then unit_ := SizeOf_(colors);
  near_.Cells := nil;
  far_.Cells := nil;
  dark_.Cells := nil;
  job := TBackdropJob.Create;
  try
    job.Colors := colors;
    job.Alpha := alpha;
    job.Rules := rules;
    job.Scale := scale;
    job.Back := back;
    job.Settings := backdrop;
    if scale[1] > 0 then begin
      near_.Make(job, unit_ * backdrop.Params[bpLightSize]);
      far_.Make(job, 3 * unit_ * backdrop.Params[bpLightSize]);
    end;
    if scale[2] > 0 then begin
      dark_.Make(job, unit_ * backdrop.Params[bpShadowSize]);
      job.ShiftX := unit_ * backdrop.Params[bpShadowDistance] * Cos(DegToRad(backdrop.Params[bpShadowAngle]));
      job.ShiftY := unit_ * backdrop.Params[bpShadowDistance] * Sin(DegToRad(backdrop.Params[bpShadowAngle]));
    end;
    job.Near := near_;
    job.Far := far_;
    job.Dark := dark_;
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
  job: TBackdropJob;
  rule: TRuleScale;
  x, y, c: integer;
  v, a: TPart;
  s, light, shade, spread, around, seen, before: double;
begin
  FillChar(Result, SizeOf(Result), 0);
  Result.Back := (RED_LIGHT * back[0] + GREEN_LIGHT * back[1] + BLUE_LIGHT * back[2]) / 255;
  Result.Colour := (MaxIntValue([back[0], back[1], back[2]]) - MinIntValue([back[0], back[1], back[2]])) / 255;
  s := SizeOf_(colors);
  job := TBackdropJob.Create;
  try
  job.Colors := colors;
  job.Alpha := alpha;
  job.Back := back;
  for c := 0 to 3 do job.Scale[c] := 1;
  near_.Make(job, s * backdrop.Params[bpLightSize]);
  dark_.Make(job, s * backdrop.Params[bpShadowSize]);
  light := 0;
  seen := 0;
  around := 0;
  shade := 0;
  spread := 0;
  for y := 0 to colors.Height - 1 do
    for x := 0 to colors.Width - 1 do begin
      job.Own(x, y, v, before, rule);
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
  finally
    job.Free;
  end;
  if seen > 0 then begin
    Result.Lit := light / seen;
    Result.Cover := seen / Result.Seen;
  end;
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
  bright, free, close: double;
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
  // a fractal as bright as its background is not seen: it has to go away from it
  close := EnsureRange(1.6 - Abs(look.Lit - look.Back) / 0.2, 0, 1);
  if (look.Back > 0.08) and (close > 0.2) then begin
    Result.Mode := bmContrast;
    Result.Params[bpBlend] := Round(80 * close);
  end
  // the light of the fractal is added to a dark coloured background, instead of covering it
  else if (look.Back > 0.02) and (look.Back < 0.45) then begin
    Result.Mode := bmScreen;
    Result.Params[bpBlend] := Round(60 * free * (1 - bright));
    if Result.Params[bpBlend] = 0 then Result.Mode := bmNormal;
  end;
  // where it is thin a bright background shines through and washes it out
  if (look.Cover > 0) and (look.Cover < 0.45) then
    Result.Params[bpOpacity] := Round(100 + 100 * bright * Min(1, 0.45 / look.Cover - 1));
  Result.Limit;
end;

end.
