{ Automatic choice of brightness, gamma, contrast and vibrancy, from the points of a finished render: nothing is
  calculated again.

  The light of a place is a logarithm of its points, times the brightness, and then the gamma. Two conditions are enough
  for both: the brightest places have to arrive just below the white, and those that make most of the picture have to be
  well visible, neither dark nor washed out. The colours of the palette count too: a dark one needs more light. }
unit ToneTuning;

{$mode delphi}{$H+}

interface

uses
  ControlPoint, RenderingInterface, BackdropFilter;

type
  TTones = record
    Brightness, Gamma, Contrast, Vibrancy: double;
    Threshold: double;            // of the gamma; below 0: it follows the brightness
    procedure Take(cp: TControlPoint);
    procedure Give(cp: TControlPoint);
    function Text: string;                            // for the files
    function FromText(const s: string): boolean;
  end;

// False if there is nothing to be seen: "tones" are then those of the flame
function ChooseTones(renderer: TBaseRenderer; out tones: TTones): boolean;

// Good values for the filters between the fractal and its background, with the tones that the flame has. It makes a
// small picture of it; false if it is empty, or if there is no background
function ChooseBackdrop(cp: TControlPoint; out backdrop: TBackdrop): boolean;

implementation

uses
  RenderingImplementation,
  Classes, SysUtils, Math, ImageMaker, NoiseReduction, CounterPacker;

const
  BINS = 2000;
  LOWEST = -20.0;        // logarithm of the light
  HIGHEST = 10.0;
  WHITE_PART = 0.985;    // of the visible places, that must not be burnt
  WHITE_LIGHT = 1.4;       // over the white a colour only gets a little paler
  MIDDLE_LIGHT = 0.88;

procedure TTones.Take(cp: TControlPoint);
begin
  Brightness := cp.brightness;
  Gamma := cp.gamma;
  Contrast := cp.contrast;
  Vibrancy := cp.vibrancy;
  Threshold := cp.gamma_threshold;
end;

procedure TTones.Give(cp: TControlPoint);
begin
  cp.brightness := Brightness;
  cp.gamma := Gamma;
  cp.contrast := Contrast;
  cp.vibrancy := Vibrancy;
  if Threshold >= 0 then cp.gamma_threshold := Threshold;     // the brightness has changed it
end;

function TTones.Text: string;
begin
  Result := StringReplace(Format('%.6g %.6g %.6g %.6g', [Brightness, Gamma, Contrast, Vibrancy]), FormatSettings.DecimalSeparator, '.', [rfReplaceAll]);
  if Threshold >= 0 then Result := Result + ' ' + StringReplace(Format('%.6g', [Threshold]), FormatSettings.DecimalSeparator, '.', [rfReplaceAll]);
end;

function TTones.FromText(const s: string): boolean;
var
  list: TStringList;
  v: array[0..4] of double;
  i, code: integer;
begin
  list := TStringList.Create;
  try
    list.Delimiter := ' ';
    list.DelimitedText := s;
    Result := list.Count in [4, 5];
    v[4] := -1;
    for i := 0 to list.Count - 1 do
      if Result then begin
        Val(list[i], v[i], code);
        Result := (code = 0) and (v[i] >= 0) and (v[i] <= 1000);
      end;
  finally
    list.Free;
  end;
  if not Result then exit;
  Brightness := v[0];
  Gamma := v[1];
  Contrast := v[2];
  Vibrancy := v[3];
  Threshold := v[4];
end;

function ChooseTones(renderer: TBaseRenderer; out tones: TTones): boolean;
var
  flame: TControlPoint;
  maker: TImageMaker;
  rows: TRowPlanes;
  side, x, y, i, j, first, wide: integer;
  points, light, value, best, r, g, b, seen, middle, high, colour, saturation, weight: double;
  bins_: array[0..BINS - 1] of double;
  weights: array[0..BINS - 1] of double;

  function At(const hist: array of double; part: double): double;
  var
    k: integer;
    total, sum: double;
  begin
    total := 0;
    for k := 0 to BINS - 1 do total := total + hist[k];
    sum := 0;
    k := 0;
    while (k < BINS - 1) and (sum + hist[k] < part * total) do begin
      sum := sum + hist[k];
      inc(k);
    end;
    Result := Exp(LOWEST + (k + 0.5) * (HIGHEST - LOWEST) / BINS);
  end;

begin
  tones.Take(renderer.Flame);
  Result := false;
  FillChar(bins_, SizeOf(bins_), 0);
  FillChar(weights, SizeOf(weights), 0);
  flame := renderer.Flame.Clone;
  maker := TImageMaker.Create;
  seen := 0;
  colour := 0;
  saturation := 0;
  try
    flame.actual_density := renderer.Flame.actual_density;    // Clone leaves it out
    flame.brightness := 1;
    flame.contrast := 1;
    flame.Prepare;
    maker.SetCP(flame);
    maker.CreateFilter;
    maker.PrepareLight;
    // small squares, to see the light and not the single points
    side := Max(2, flame.Width div 600) * flame.spatial_oversample;
    y := 0;
    wide := flame.Width * flame.spatial_oversample;
    while y + side <= flame.Height * flame.spatial_oversample do begin
      rows := renderer.CopyArea(renderer.FirstBucket, renderer.FirstBucket + y, wide, side);
      for x := 0 to wide div side - 1 do begin
        points := 0;
        r := 0;
        g := 0;
        b := 0;
        first := x * side;
        for i := 0 to side - 1 do
          for j := first to first + side - 1 do
            with rows.Buckets[i][j] do begin
              points := points + Count;
              r := r + Red;
              g := g + Green;
              b := b + Blue;
            end;
        if points <= 0 then continue;
        light := maker.OpacityOf(points / Sqr(side));
        if light <= 0 then continue;
        seen := seen + 1;
        i := EnsureRange(Trunc((Ln(light) - LOWEST) / (HIGHEST - LOWEST) * BINS), 0, BINS - 1);
        bins_[i] := bins_[i] + 1;
        weight := Sqrt(light);
        weights[i] := weights[i] + weight;
        value := Max(r, Max(g, b)) / points / 255;
        best := Min(r, Min(g, b)) / points / 255;
        colour := colour + weight * value;
        if value > 0 then saturation := saturation + weight * (value - best) / value;
      end;
      inc(y, side);
    end;
  finally
    maker.Free;
    flame.Free;
  end;
  if seen < 1 then exit;
  value := 0;
  for i := 0 to BINS - 1 do value := value + weights[i];
  colour := colour / value;
  saturation := saturation / value;
  high := At(bins_, WHITE_PART);
  middle := At(weights, 0.5);
  // the light that is seen is also that of the palette
  light := EnsureRange(MIDDLE_LIGHT * Sqrt(0.7 / Max(colour, 0.1)), 0.78, 1.02);
  if high <= middle * 1.05 then tones.Gamma := 2.2
  else tones.Gamma := EnsureRange(Ln(high / middle) / Ln(WHITE_LIGHT / light), 2.4, 4.5);
  // what cannot be satisfied is shared between the two
  tones.Brightness := Power(WHITE_LIGHT, tones.Gamma) / high;
  value := Power(light, tones.Gamma) / middle;
  if value > tones.Brightness then tones.Brightness := Min(value, tones.Brightness * 1.6)
  else tones.Brightness := Sqrt(value * tones.Brightness);
  tones.Brightness := EnsureRange(RoundTo(tones.Brightness, -2), 0.05, 100);
  tones.Gamma := RoundTo(tones.Gamma, -2);
  tones.Contrast := 1;
  // full colours, unless they are already very strong
  tones.Vibrancy := RoundTo(EnsureRange(1.35 - 0.45 * saturation, 0.85, 1), -2);
  if renderer.Flame.brightness > 0 then tones.Threshold := tones.Threshold / renderer.Flame.brightness * tones.Brightness;
  // exactly what will be read from a file
  tones.FromText(tones.Text);
  Result := true;
end;

function ChooseBackdrop(cp: TControlPoint; out backdrop: TBackdrop): boolean;
const
  SIDE = 240;
  QUALITY = 40;
var
  small: TBaseRenderer;
  flame: TControlPoint;
  look: TBackdropLook;
begin
  backdrop := DefaultBackdrop;
  Result := false;
  if cp.Transparency or (cp.NumXForms < 1) or (cp.Width < 1) or (cp.Height < 1) then exit;
  flame := cp.Clone;
  small := TRenderWorkerST.Create;
  try
    if cp.Width >= cp.Height then flame.AdjustScale(SIDE, Max(1, Round(SIDE * cp.Height / cp.Width)))
    else flame.AdjustScale(Max(1, Round(SIDE * cp.Width / cp.Height)), SIDE);
    flame.spatial_oversample := 1;
    flame.sample_density := QUALITY / Sqr(Power(2, flame.zoom));
    flame.actual_density := 0;
    flame.backdrop := DefaultBackdrop;
    small.SetCP(flame);
    small.Render;
    look := small.LookAtBackdrop(DefaultBackdrop);
    Result := look.Seen > 0;
    if Result then backdrop := BackdropFor(look);
  finally
    small.Free;
    flame.Free;
  end;
end;

end.
