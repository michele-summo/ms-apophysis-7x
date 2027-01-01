{
     Apophysis Copyright (C) 2001-2004 Mark Townsend
     Apophysis Copyright (C) 2005-2006 Ronald Hordijk, Piotr Borys, Peter Sdobnov
     Apophysis Copyright (C) 2007-2008 Piotr Borys, Peter Sdobnov
     
     Apophysis "3D hack" Copyright (C) 2007-2008 Peter Sdobnov
     Apophysis "7X" Copyright (C) 2009-2010 Georg Kiehne

     This program is free software; you can redistribute it and/or modify
     it under the terms of the GNU General Public License as published by
     the Free Software Foundation; either version 2 of the License, or
     (at your option) any later version.

     This program is distributed in the hope that it will be useful,
     but WITHOUT ANY WARRANTY; without even the implied warranty of
     MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
     GNU General Public License for more details.

     You should have received a copy of the GNU General Public License
     along with this program; if not, write to the Free Software
     Foundation, Inc., 675 Mass Ave, Cambridge, MA 02139, USA.
}

unit ImageMaker;

interface

uses
  LCLIntf, LCLType, WinCompat, Graphics, ControlPoint, RenderingCommon, PngImage, Bezier, ScanBuf, Classes, SyncObjs, NoiseReduction, ColorReactions, CounterPacker, BackdropFilter;

type TPalette = record
    logpal : TLogPalette;
    colors: array[0..255] of TPaletteEntry;
  end;

type
  TImageMaker = class
  private
    FOversample: Integer;
    FFilterSize: Integer;
    FFilter: array of array of double;
    FParameters : String;

    // The threads that calculate never touch a TBitmap: it is an object of the windows, that only the main thread can
    // use. They write in FPixels; at the end these become FShown, and the main thread makes the bitmap from them.
    FBitmap: TBitmap;
    FOld: boolean;                // the bitmap is not that of FShown yet
    FLock: TCriticalSection;      // for FShown, FShownAlpha and FOld
    FShown, FShownAlpha: TScanBuffer;
    // the rule of each pixel on the background, if they are not all the same (see BackdropFilter)
    FRules, FShownRules: TScanBuffer;
    FRuled: boolean;
    FRuleScale: TRuleScale;
    FPictureScale: double;
    FWidth, FHeight: integer;
    AlphaPalette: TPalette;
    FPixels, FAlphaPixels: TScanBuffer; // righe a formato fisso, vedi ScanBuf


    FCP: TControlPoint;

    FBucketHeight: integer;
    FBucketWidth: integer;
    FMargin: integer;             // buckets to skip on the top and on the left
    FNoise: TNoiseSettings;
    FDepths: TDepthGuide;
    FThreads: integer;
    FOnlyPixels: boolean;
    FKept: TNoisePixels;
    FK1, FK2: double;             // of the logarithmic scale
    FPlain: boolean;              // Finish has still to be done
    FReduced: boolean;            // the counters come from the noise reduction: they are not integers
    FBuckets: TBucketArray;
    FLayers: TReactionLayers;     // the same points, for each group; empty if they do not react
    FOnProgress: TOnProgress;
    FGetBucket: function(x, y: integer): TBucket of object;
    function GetBucket(x, y: integer): TBucket;
    function SafeGetBucket(x, y: integer): TBucket;

    procedure NewPixels;
    procedure NormalizeFilter;

    function ColorLine(y: integer): pointer;
    function AlphaLine(y: integer): pointer;
  public
    procedure CreateFilter;                    // Init does it too
    function PixelSize: int64;                 // 0: nothing yet
    // rows of the picture that is ready, or of the one that is being made
    procedure ShowPixels;
    procedure PixelRows(ready: boolean; out colors, alpha, rules: TByteRows);
    property Ruled: boolean read FRuled write FRuled;       // the last one is there
    property PictureScale: double write FPictureScale;
    constructor Create;
    destructor Destroy; override;

    function GetImage: TBitmap;
    procedure GetImageAndDelete(target:tBitmap);
    function GetTransparentImage: TPNGObject;

    procedure SetCP(CP: TControlPoint);
    procedure Init;
    procedure SetBucketData(const Buckets: pointer; BucketWidth, BucketHeight: integer; bits: integer; Margin: integer = 0);

    function GetFilterSize: Integer;

    procedure CreateImage(YOffset: integer = 0);
    // only the pixels before the gamma, without those around the picture: red, green, blue and opacity
    function FilteredPixels: TNoisePixels;
    // the opacity that a counter has, and the other way round
    procedure PrepareLight;               // needed by the next ones, if no picture was made
    function OpacityOf(count: double): double;
    function CountOf(opacity: double): double;
    // what is seen of an opacity, 0 to 1
    function Shown(opacity: double): double;
    function FilterAt(row, column: integer): double;
    // when all the picture is there: the filters between the fractal and the background, if there is one
    procedure Finish;
    function LookAtBackdrop(const settings: TBackdrop): TBackdropLook;
    procedure SaveImage(FileName: String);

    procedure GetBucketStats(var Stats: TBucketStats);

    property OnProgress: TOnProgress
//      read FOnProgress
       write FOnProgress;
    property Reduced: boolean write FReduced;
    // filters on the developed picture; the adaptive density is up to the renderer
    property Noise: TNoiseSettings write FNoise;
    property Depths: TDepthGuide write FDepths;
    property Threads: integer write FThreads;
    property Layers: TReactionLayers write FLayers;
  end;

// the colour that is seen behind the fractal
function BackgroundOf(cp: TControlPoint): TBackdropColor;

implementation

uses
  Math, SysUtils, Global, Types, FastMath, ImageFormats, CpuLimit;

{ TImageMaker }

type
  TRGB = packed Record
    blue: byte;
    green: byte;
    red: byte;
  end;

  PByteArray = ^TByteArray;
  //Use max screen size
  TByteArray = array[0..65535] of byte;
//  PLongintArray = ^TLongintArray;
//  TLongintArray = array[0..0] of Longint;
  PRGBArray = ^TRGBArray;
  TRGBArray = array[0..65535] of TRGB;

///////////////////////////////////////////////////////////////////////////////
constructor TImageMaker.Create;
var
  i: integer;
  size: integer;
begin
  FLock := TCriticalSection.Create;
  FPictureScale := 1;
  AlphaPalette.logpal.palVersion := $300;
  AlphaPalette.logpal.palNumEntries := 256;
  size := Length(AlphaPalette.logpal.palPalEntry);
  if size > 255 then begin
    size := 255;
  end;
  for i := 0 to size - 1 do
    with AlphaPalette.logpal.palPalEntry[i] do begin
      peRed := i;
      peGreen := i;
      peBlue := i;
    end;
end;

///////////////////////////////////////////////////////////////////////////////
destructor TImageMaker.Destroy;
begin
  // the main thread may have asked for the bitmap of a renderer that another thread destroys
  if assigned(FBitmap) then
    if GetCurrentThreadId = MainThreadID then FBitmap.Free else TThread.Queue(nil, FBitmap.Free);
  FPixels.Free;
  FAlphaPixels.Free;
  FShown.Free;
  FShownAlpha.Free;
  FRules.Free;
  FShownRules.Free;
  FLock.Free;

  inherited;
end;

///////////////////////////////////////////////////////////////////////////////
procedure TImageMaker.CreateFilter;
var
  i, j: integer;
  fw: integer;
  adjust: double;
  ii, jj: double;
begin

  FOversample := fcp.spatial_oversample;
  fw := Trunc(2.0 * FILTER_CUTOFF * FOversample * fcp.spatial_filter_radius);
  FFilterSize := fw + 1;

  // make sure it has same parity as oversample
  if odd(FFilterSize + FOversample) then
    inc(FFilterSize);

  if (fw > 0.0) then
  	adjust := (1.0 * FILTER_CUTOFF * FFilterSize) / fw
  else
  	adjust := 1.0;

  setLength(FFilter, FFilterSize, FFilterSize);

  for i := 0 to FFilterSize - 1 do begin
    for j := 0 to FFilterSize - 1 do begin
      ii := ((2.0 * i + 1.0)/ FFilterSize - 1.0) * adjust;
      jj := ((2.0 * j + 1.0)/ FFilterSize - 1.0) * adjust;

      FFilter[i, j] :=  exp(-2.0 * (ii * ii + jj * jj));
    end;
  end;

  Normalizefilter;
end;

///////////////////////////////////////////////////////////////////////////////
procedure TImageMaker.NormalizeFilter;
var
  i, j: integer;
  t: double;
begin
  t := 0;
  for i := 0 to FFilterSize - 1 do
    for j := 0 to FFilterSize - 1 do
      t := t + FFilter[i, j];

  for i := 0 to FFilterSize - 1 do
    for j := 0 to FFilterSize - 1 do
      FFilter[i, j] := FFilter[i, j] / t;
end;

///////////////////////////////////////////////////////////////////////////////
function TImageMaker.GetFilterSize: Integer;
begin
  Result := FFiltersize;
end;

///////////////////////////////////////////////////////////////////////////////
function TImageMaker.GetImage: TBitmap;
begin
  FLock.Enter;
  try
    if (FBitmap = nil) and (FWidth > 0) then begin
      FBitmap := TBitmap.Create;
      FBitmap.PixelFormat := pf24bit;
      FBitmap.SetSize(FWidth, FHeight);
    end;
    if FOld then begin
      FShown.Commit(FBitmap);
      FOld := false;
    end;
  finally
    FLock.Leave;
  end;
  Result := FBitmap;
end;

procedure TImageMaker.GetImageAndDelete(target:tBitmap);
begin
    assert(false);
    //target.Assign(FBitmap);
    //FBitmap.Free;
end;

///////////////////////////////////////////////////////////////////////////////
procedure TImageMaker.Init;
begin
  FWidth := Fcp.Width;
  FHeight := Fcp.Height;
  NewPixels;
  CreateFilter;
end;

procedure TImageMaker.NewPixels;
begin
  FreeAndNil(FPixels);
  FreeAndNil(FAlphaPixels);
  FPixels := TScanBuffer.Create(FWidth, FHeight, 24);
  FAlphaPixels := TScanBuffer.Create(FWidth, FHeight, 8);
  FreeAndNil(FRules);
  if FRuled then FRules := TScanBuffer.Create(FWidth, FHeight, 32);
end;

///////////////////////////////////////////////////////////////////////////////
procedure TImageMaker.SetBucketData(const Buckets: pointer; BucketWidth, BucketHeight: integer; bits: integer; Margin: integer);
begin
  FBuckets := TBucketArray(Buckets);

  FBucketWidth := BucketWidth;
  FBucketHeight := BucketHeight;

  FMargin := Margin;
  FReduced := false;

  FGetBucket := GetBucket;
end;

///////////////////////////////////////////////////////////////////////////////
procedure TImageMaker.SetCP(CP: TControlPoint);
begin
  Fcp := CP;
end;

procedure InvertLuminance(var rgb: TRGB);
var
  max, min, c: byte;
begin
  max := rgb.red;
  min := rgb.red;

  if max < rgb.green then
    max := rgb.green;
  if min > rgb.green then
    min := rgb.green;

  if max < rgb.blue then
    max := rgb.blue;
  if min > rgb.blue then
    min := rgb.blue;

  c := 255 - max - min;

  rgb.red := rgb.red + c;
  rgb.green := rgb.green + c;
  rgb.blue := rgb.blue + c;
end;

function BackgroundOf(cp: TControlPoint): TBackdropColor;
var
  c: TRGB;
begin
  c.red := cp.background[0];
  c.green := cp.background[1];
  c.blue := cp.background[2];
  if cp.invert_luminance then InvertLuminance(c);
  Result[0] := c.red;
  Result[1] := c.green;
  Result[2] := c.blue;
end;

procedure TImageMaker.PrepareLight;
var
  density: double;
begin
  density := fcp.actual_density * Sqr(Power(2, fcp.zoom));
  if density = 0 then density := 0.001;
  FK1 := (fcp.Contrast * BRIGHT_ADJUST * fcp.brightness * 268 * PREFILTER_WHITE) / 256.0;
  FK2 := (FOversample * FOversample) * (fcp.ppux * fcp.ppuy) / (fcp.Contrast * fcp.Width * fcp.Height * fcp.White_level * density);
end;

function TImageMaker.FilteredPixels: TNoisePixels;
begin
  FOnlyPixels := true;
  FWidth := fcp.Width;
  FHeight := fcp.Height;
  try
    CreateImage;
    Result := FKept;
  finally
    FOnlyPixels := false;
    FKept := nil;
  end;
end;

// these are known after CreateImage or FilteredPixels
function TImageMaker.OpacityOf(count: double): double;
begin
  Result := FK1 * log10(1 + fcp.White_level * count * FK2) / PREFILTER_WHITE;
end;

function TImageMaker.CountOf(opacity: double): double;
begin
  if opacity <= 0 then exit(0);
  Result := (Power(10, Min(opacity * PREFILTER_WHITE / FK1, 30)) - 1) / (fcp.White_level * FK2);
end;

function TImageMaker.Shown(opacity: double): double;
var
  gamma, frac: double;
begin
  if opacity <= 0 then exit(0);
  gamma := 1;
  if fcp.gamma > 0 then gamma := 1 / fcp.gamma;
  if opacity > fcp.gamma_threshold then Result := Power(opacity, gamma)
  else begin
    frac := opacity / fcp.gamma_threshold;
    Result := (1 - frac) * opacity * Power(fcp.gamma_threshold, gamma - 1) + frac * Power(opacity, gamma);
  end;
  Result := Min(Result, 1);
end;

function TImageMaker.FilterAt(row, column: integer): double;
begin
  Result := FFilter[row, column];
end;

///////////////////////////////////////////////////////////////////////////////
procedure TImageMaker.CreateImage(YOffset: integer);
var
  gamma: double;
  i, j: integer;
  alpha: double;
  ri, gi, bi: Integer;
  ai, ia: integer;
  bgtot, zero_BG: TRGB;
  ls: double;
  ii, jj: integer;
  fp: array[0..3] of double;
  RowLength: integer;
  AlphaRowLength: integer;
  Row: PRGBArray;
  AlphaRow: PbyteArray;
  vib, notvib: Integer;
  bgi: TRGB;
//  bucketpos: Integer;
  filterValue: double;
//  filterpos: Integer;
  lsa: array[0..1024] of double;
  lsa0: double;
  csa: array[0..3] of array[0..256] of double;
  sample_density: extended;
  gutter_width: integer;
  k1, k2: double;
  area: double;
  frac, funcval: double;
  curvesSet, ruledBefore: boolean;

  GetBucket: function(x, y: integer): TBucket of object;
  bucket: TBucket;
  bx, by: integer;
  border: integer;
  pixels: TNoisePixels;
  reactor: TReactor;
  parts: array of TReactionPart;
  ground: TGroundReactor;
  rule: TPixelRule;

  // which group is each part; -1: more of them together
  procedure PrepareGround;
  var
    groups: TIntegerArray;
    seen: TGroupSet;
    i, k: integer;
  begin
    ground := nil;
    FRuled := false;
    if fcp.Transparency or not fcp.backdrop.Active then exit;
    SetLength(groups, 1 + Length(FLayers.Groups));
    groups[0] := FLayers.Rest;
    if FLayers.Groups = nil then begin
      groups[0] := -1;
      seen := fcp.VisibleGroups;
      for i := 0 to MAX_GROUPS - 1 do
        if seen = [i] then groups[0] := i;
    end
    else
      for i := 0 to High(groups) do begin
        k := reactor.Order[i];
        if k < 0 then groups[i] := FLayers.Rest else groups[i] := FLayers.Groups[k];
      end;
    ground := TGroundReactor.Create(fcp.backdrop, groups, fcp.cmap, gamma, BackgroundOf(fcp), fcp.invert_luminance);
    FRuleScale := ground.Scale;
    FRuled := ground.Varies;
  end;

  label zero_alpha;
  // brightness for a counter which is not an integer (the reduction leaves less than one point too)
  function SmoothScale(count: double): double;
  var
    n: integer;
  begin
    n := Trunc(count);
    if n = 0 then Result := lsa0 + (lsa[1] - lsa0) * count
    else Result := lsa[n] + (lsa[n + 1] - lsa[n]) * (count - n);
  end;

  // the filtered value of the pixel whose first bucket is bx, by
  procedure Accumulate(bx, by: integer);
  var
    ii, jj: integer;
  begin
    if FFilterSize > 1 then begin
      fp[0] := 0;
      fp[1] := 0;
      fp[2] := 0;
      fp[3] := 0;

      for ii := 0 to FFilterSize - 1 do begin
        for jj := 0 to FFilterSize - 1 do begin
          filterValue := FFilter[ii, jj];

          bucket := GetBucket(bx + jj, by + ii);
          if FReduced and (bucket.count < 1024) then
            ls := SmoothScale(bucket.count)
          else if bucket.count < 1024 then
            ls := lsa[Round(bucket.Count)]
          else
            ls := (k1 * log10(1 + fcp.White_level * bucket.count * k2)) / (fcp.White_level * bucket.count);

          fp[0] := fp[0] + filterValue * ls * bucket.Red;
          fp[1] := fp[1] + filterValue * ls * bucket.Green;
          fp[2] := fp[2] + filterValue * ls * bucket.Blue;
          fp[3] := fp[3] + filterValue * ls * bucket.Count;
        end;
      end;

      fp[0] := fp[0] / PREFILTER_WHITE;
      fp[1] := fp[1] / PREFILTER_WHITE;
      fp[2] := fp[2] / PREFILTER_WHITE;
      fp[3] := fcp.white_level * fp[3] / PREFILTER_WHITE;
    end else begin
      bucket := GetBucket(bx, by);
      if FReduced and (bucket.count < 1024) then
        ls := SmoothScale(bucket.count) / PREFILTER_WHITE
      else if bucket.count < 1024 then
        ls := lsa[Round(bucket.count)] / PREFILTER_WHITE
      else
        ls := (k1 * log10(1 + fcp.White_level * bucket.count * k2)) / (fcp.White_level * bucket.count) / PREFILTER_WHITE;

      fp[0] := ls * bucket.Red;
      fp[1] := ls * bucket.Green;
      fp[2] := ls * bucket.Blue;
      fp[3] := ls * bucket.Count * fcp.white_level;
    end;
  end;

  // brightness of a bucket for each of its points
  function Scale(count: double): double;
  begin
    if count >= 1024 then Result := (k1 * log10(1 + fcp.White_level * count * k2)) / (fcp.White_level * count)
    else if FReduced then Result := SmoothScale(count)
    else Result := lsa[Round(count)];
  end;

  procedure Develop(const b: TBucket; weight: double; var light: TDeveloped); inline;
  begin
    weight := weight * Scale(b.Count) / PREFILTER_WHITE;
    light[0] := light[0] + weight * b.Red;
    light[1] := light[1] + weight * b.Green;
    light[2] := light[2] + weight * b.Blue;
    light[3] := light[3] + weight * b.Count * fcp.White_level;
  end;

  // the reactions between the groups in the pixel that has just been accumulated; column and row are in the picture
  procedure ReactAt(bx, by, column, row: integer);
  var
    ii, jj, i, k, x, y: integer;
    weight, index: double;
    total, rest, own, sum: TBucket;
    light: TDeveloped;
  begin
    if fp[3] <= 0 then exit;
    for i := 0 to High(parts) do parts[i] := Default(TReactionPart);
    for ii := 0 to FFilterSize - 1 do
      for jj := 0 to FFilterSize - 1 do begin
        x := EnsureRange(bx + jj, 0, FBucketWidth - 1);
        y := EnsureRange(by + ii, 0, FBucketHeight - 1);
        total := FBuckets[y][x];
        if total.Count <= 0 then continue;
        weight := FFilter[ii, jj];
        rest := total;
        for k := 0 to High(FLayers.Buckets) do
          with FLayers.Buckets[k][y][x] do begin
            rest.Red := rest.Red - Red;
            rest.Green := rest.Green - Green;
            rest.Blue := rest.Blue - Blue;
            rest.Count := rest.Count - Count;
          end;
        // after the noise reduction the difference can be a rounding error
        if rest.Count <= total.Count * 1e-9 then FillChar(rest, SizeOf(rest), 0);
        FillChar(sum, SizeOf(sum), 0);
        for i := 0 to High(parts) do begin
          k := reactor.Order[i];
          if k < 0 then own := rest else own := FLayers.Buckets[k][y][x];
          if own.Count > 0 then begin
            sum.Red := sum.Red + own.Red;
            sum.Green := sum.Green + own.Green;
            sum.Blue := sum.Blue + own.Blue;
            sum.Count := sum.Count + own.Count;
            parts[i].Count := parts[i].Count + weight * own.Count;
            Develop(own, weight, parts[i].Light);
            if FLayers.Index <> nil then begin
              if k >= 0 then index := FLayers.Index[k][y][x]
              else begin
                index := FLayers.Index[High(FLayers.Index)][y][x];
                for k := 0 to High(FLayers.Buckets) do index := index - FLayers.Index[k][y][x];
              end;
              parts[i].Index := parts[i].Index + weight * index;
            end;
          end;
          if sum.Count > 0 then Develop(sum, weight, parts[i].Below);
        end;
      end;
    for i := 0 to 3 do light[i] := fp[i];
    if FLayers.Groups <> nil then reactor.React(parts, column, row, light);
    if ground <> nil then begin
      if FLayers.Index = nil then
        for i := 0 to High(parts) do parts[i].Index := -1;
      ground.React(parts, light, rule);
      if FRuled and (column >= 0) and (column < FWidth) and (row >= 0) and (row < FHeight) then
        TPixelRule(PLongword(PByte(FRules.Row[row]) + 4 * column)^) := rule;
    end;
    for i := 0 to 3 do fp[i] := light[i];
  end;

  // all the pixels, with those around the picture that the filters need
  procedure DevelopPixels;
  var
    x, y, c: integer;
    background: TNoiseColor;
    distances: TDepthGuide;
    row, column: integer;

    // from the places of the buckets to the pixels
    function OfPixels(const places: TDepthArray): TDepthArray;
    var
      x, y, row: integer;
    begin
      Result := nil;
      if places = nil then exit;
      SetLength(Result, Length(pixels), Length(pixels[0]));
      for y := 0 to High(pixels) do begin
        row := EnsureRange((FMargin + (y - border) * FOversample + FFilterSize div 2) div FDepths.Cell, 0, High(places));
        for x := 0 to High(pixels[0]) do
          Result[y][x] := places[row][EnsureRange((FMargin + (x - border) * FOversample + FFilterSize div 2) div FDepths.Cell, 0, High(places[0]))];
      end;
    end;

  begin
    SetLength(pixels, fcp.Height + 2 * border, fcp.Width + 2 * border);
    distances := NoDepths;
    if (FDepths.Mean <> nil) and FNoise.InDepth and FNoise.Filters then begin
      SetLength(distances.Mean, Length(pixels), Length(pixels[0]));
      SetLength(distances.Spread, Length(pixels), Length(pixels[0]));
      for y := 0 to High(pixels) do begin
        row := EnsureRange((FMargin + (y - border) * FOversample + FFilterSize div 2) div FDepths.Cell, 0, High(FDepths.Mean));
        for x := 0 to High(pixels[0]) do begin
          column := EnsureRange((FMargin + (x - border) * FOversample + FFilterSize div 2) div FDepths.Cell, 0, High(FDepths.Mean[0]));
          distances.Mean[y][x] := FDepths.Mean[row][column];
          distances.Spread[y][x] := FDepths.Spread[row][column];
        end;
      end;
    end;
    if FNoise.Balanced then distances.Density := OfPixels(FDepths.Density);
    if FNoise.Local then distances.Zone := OfPixels(FDepths.Zone);
    for y := 0 to High(pixels) do
      for x := 0 to High(pixels[0]) do begin
        Accumulate(FMargin + (x - border) * FOversample, FMargin + (y - border) * FOversample);
        if reactor <> nil then
          ReactAt(FMargin + (x - border) * FOversample, FMargin + (y - border) * FOversample, x - border, YOffset + y - border);
        for c := 0 to 3 do pixels[y][x][c] := fp[c];
      end;
    for c := 0 to 2 do
      if fcp.Transparency then background[c] := 0
      else background[c] := fcp.background[c] / 255;
    ReducePixels(pixels, distances, fcp.Width, fcp.Height, border, FNoise, gamma, fcp.vibrancy, background, FThreads);
  end;

// far beyond the 255 of a color, and still inside an integer
  function Whole(v: double): integer;
  begin
    if v >= 1e6 then Result := 1000000
    else if v > -1e6 then Result := Round(v)
    else Result := -1000000;
  end;

begin
  if fcp.gamma = 0 then
    gamma := fcp.gamma
  else
    gamma := 1 / fcp.gamma;
  vib := round(fcp.vibrancy * 256.0);
  notvib := 256 - vib;

  if fcp.gamma_threshold <> 0 then
    funcval := power(fcp.gamma_threshold, gamma - 1) { / fcp.gamma_threshold; }
  else funcval := 0;

  //MS
  bgi.red := round(fcp.background[0]);
  bgi.green := round(fcp.background[1]);
  bgi.blue := round(fcp.background[2]);
  if fcp.invert_luminance then
    InvertLuminance(bgi);
  bgtot.red := bgi.red;
  bgtot.green := bgi.green;
  bgtot.blue := bgi.blue;
  zero_BG.red := 0;
  zero_BG.green := 0;
  zero_BG.blue := 0;

  curvesSet := true;
  for i := 0 to 3 do
    curvesSet := curvesSet and (
      ((fcp.curvePoints[i][0].x = 0) and (fcp.curvePoints[i][0].y = 0)) and
      ((fcp.curvePoints[i][1].x = 0) and (fcp.curvePoints[i][1].y = 0)) and
      ((fcp.curvePoints[i][2].x = 1) and (fcp.curvePoints[i][2].y = 1)) and
      ((fcp.curvePoints[i][3].x = 1) and (fcp.curvePoints[i][3].y = 1))
    );
  curvesSet := not curvesSet;

  gutter_width := FBucketwidth - FOversample * fcp.Width;
//  gutter_width := 2 * ((25 - Foversample) div 2);
  border := FNoise.PixelBorder;
  if FOnlyPixels then border := Max(border, 1);
  if (border = 0) and (FFilterSize <= gutter_width div 2) then // filter too big when 'post-processing' ?
    GetBucket := FGetBucket
  else
    GetBucket := SafeGetBucket;


  sample_density := fcp.actual_density * sqr( power(2, fcp.zoom) );
  if sample_density = 0 then sample_density := 0.001;
  k1 := (fcp.Contrast * BRIGHT_ADJUST * fcp.brightness * 268 * PREFILTER_WHITE) / 256.0;
  area := 1.0 * FWidth * FHeight / (fcp.ppux * fcp.ppuy);
  k2 := (FOversample * FOversample) / (fcp.Contrast * area * fcp.White_level * sample_density);

  FK1 := k1;
  FK2 := k2;

  lsa0 := k1 * k2 / ln(10);   // limit of the formula below when the counter goes to zero
  csa[0][0] := 0; csa[1][0] := 0; csa[2][0] := 0; csa[3][0] := 0;
  for i := 0 to 1024 do begin
    if i = 0 then lsa[0] := 0
    else lsa[i] := (k1 * log10(1 + fcp.White_level * i * k2)) / (fcp.White_level * i);

    if i <= 256 then begin
      csa[0][i] := BezierFunc(i / 256.0, fcp.curvePoints[0], fcp.curveWeights[0]) * 256;
      csa[1][i] := BezierFunc(i / 256.0, fcp.curvePoints[1], fcp.curveWeights[1]) * 256;
      csa[2][i] := BezierFunc(i / 256.0, fcp.curvePoints[2], fcp.curveWeights[2]) * 256;
      csa[3][i] := BezierFunc(i / 256.0, fcp.curvePoints[3], fcp.curveWeights[3]) * 256;
    end;
  end;

  ls := 0;
  ai := 0;

  reactor := TReactor.Create(fcp.reactions, FLayers, fcp.cmap, gamma, FWidth, FHeight);
  SetLength(parts, Length(reactor.Order));
  ruledBefore := FRuled;
  PrepareGround;
  if (FLayers.Groups = nil) and ((ground = nil) or not ground.Needed) then FreeAndNil(reactor);
  if not FOnlyPixels and ((FPixels = nil) or (FRuled <> ruledBefore)) then begin
    // the others are shown; a picture made of slices comes here once for each, and keeps the previous ones
    NewPixels;
    if (FShown <> nil) and (FShown.Width = FWidth) and (FShown.Height = FHeight) then begin
      FPixels.CopyFrom(FShown);
      FAlphaPixels.CopyFrom(FShownAlpha);
    end;
    if FRuled and (FShownRules <> nil) and (FShownRules.Width = FWidth) and (FShownRules.Height = FHeight) then FRules.CopyFrom(FShownRules)
    else if FRuled then
      for i := 0 to FHeight - 1 do FillChar(PByte(FRules.Row[i])^, 4 * FWidth, 255);
  end;
  try
  if border > 0 then DevelopPixels;
  if FOnlyPixels then begin
    SetLength(FKept, fcp.Height);
    for i := 0 to fcp.Height - 1 do FKept[i] := Copy(pixels[i + border], border, fcp.Width);
    exit;
  end;

  //bucketpos := 0;
  by := FMargin;
  for i := 0 to fcp.Height - 1 do begin
    Breathe;
    bx := FMargin;

    if (i and $3f = 0) and assigned(FOnProgress) then FOnProgress(i / fcp.Height);
    AlphaRow := PByteArray(FAlphaPixels.Row[YOffset + i]);
    Row := PRGBArray(FPixels.Row[YOffset + i]);
    for j := 0 to fcp.Width - 1 do begin
      if border > 0 then begin
        for ii := 0 to 3 do fp[ii] := pixels[i + border][j + border][ii];
      end else begin
        Accumulate(bx, by);
        if reactor <> nil then ReactAt(bx, by, j, YOffset + i);
      end;

      Inc(bx, FOversample);

      if fcp.Transparency then begin // -------------------------- Transparency
        // gamma linearization
        if (fp[3] > 0.0) then begin
          if fp[3] <= fcp.gamma_threshold then begin
            frac := fp[3] / fcp.gamma_threshold;
            alpha := (1 - frac) * fp[3] * funcval + frac * PowerOf(fp[3], gamma);
          end
          else
            alpha := PowerOf(fp[3], gamma);

          ls := vib * alpha / fp[3];
          ai := Whole(alpha * 256);
          if (ai <= 0) then goto zero_alpha // ignore all if alpha = 0
          else if (ai > 255) then ai := 255;
          //ia := 255 - ai;
        end
        else begin
zero_alpha:
          //MS XXX i=0 and j=1 => ERROR
          Row[j] := zero_BG;
          AlphaRow[j] := 0;
          continue;
        end;

        if (notvib > 0) then begin
          ri := Whole(ls * fp[0] + notvib * PowerOf(fp[0], gamma));
          gi := Whole(ls * fp[1] + notvib * PowerOf(fp[1], gamma));
          bi := Whole(ls * fp[2] + notvib * PowerOf(fp[2], gamma));
        end
        else begin
          ri := Whole(ls * fp[0]);
          gi := Whole(ls * fp[1]);
          bi := Whole(ls * fp[2]);
        end;

        // ignoring BG color in transparent renders..
        if (ri >= 0) and (ri <= 256) and (curvesSet) then ri := Round(csa[1][Round(csa[0][ri])]);
        if (gi >= 0) and (gi <= 256) and (curvesSet) then gi := Round(csa[2][Round(csa[0][gi])]);
        if (bi >= 0) and (bi <= 256) and (curvesSet) then bi := Round(csa[3][Round(csa[0][bi])]);

        ri := (ri * 255) div ai; // ai > 0 !
        if (ri < 0) then ri := 0
        else if (ri > 255) then ri := 255;

        gi := (gi * 255) div ai;
        if (gi < 0) then gi := 0
        else if (gi > 255) then gi := 255;

        bi := (bi * 255) div ai;
        if (bi < 0) then bi := 0
        else if (bi > 255) then bi := 255;

        Row[j].red := ri;
        Row[j].green := gi;
        Row[j].blue := bi;

        //MS MUTATION
        if fcp.invert_luminance then
          InvertLuminance(Row[j]);

        AlphaRow[j] := ai;
      end
      else begin // ------------------------------------------- No transparency
        if (fp[3] > 0.0) then begin
          // gamma linearization
          if fp[3] <= fcp.gamma_threshold then begin
            frac := fp[3] / fcp.gamma_threshold;
            alpha := (1 - frac) * fp[3] * funcval + frac * PowerOf(fp[3], gamma);
          end
          else
            alpha := PowerOf(fp[3], gamma);

          ls := vib * alpha / fp[3];
          ai := Whole(alpha * 256);
          if (ai < 0) then ai := 0
          else if (ai > 255) then ai := 255;
          ia := 255 - ai;
        end
        else begin
          // no intensity so simply set the BG;
          //MS XXX
          Row[j] := bgtot;
          AlphaRow[j] := 0;
          if fcp.invert_luminance then
            InvertLuminance(Row[j]);
          continue;
        end;

        if (notvib > 0) then begin
          ri := Whole(ls * fp[0] + notvib * PowerOf(fp[0], gamma));
          gi := Whole(ls * fp[1] + notvib * PowerOf(fp[1], gamma));
          bi := Whole(ls * fp[2] + notvib * PowerOf(fp[2], gamma));
        end
        else begin
          ri := Whole(ls * fp[0]);
          gi := Whole(ls * fp[1]);
          bi := Whole(ls * fp[2]);
        end;

        if (ri >= 0) and (ri <= 256) and (curvesSet) then ri := Round(csa[1][Round(csa[0][ri])]);
        if (gi >= 0) and (gi <= 256) and (curvesSet) then gi := Round(csa[2][Round(csa[0][gi])]);
        if (bi >= 0) and (bi <= 256) and (curvesSet) then bi := Round(csa[3][Round(csa[0][bi])]);

        ri := ri + (ia * bgi.red) shr 8;
        if (ri < 0) then ri := 0
        else if (ri > 255) then ri := 255;

        gi := gi + (ia * bgi.green) shr 8;
        if (gi < 0) then gi := 0
        else if (gi > 255) then gi := 255;

        bi := bi + (ia * bgi.blue) shr 8;
        if (bi < 0) then bi := 0
        else if (bi > 255) then bi := 255;

        Row[j].red := ri;
        Row[j].green := gi;
        Row[j].blue := bi;

        //MS MUTATION
        if fcp.invert_luminance then
          InvertLuminance(Row[j]);

        AlphaRow[j] := ai;//?
      end
    end;

    //Inc(bucketpos, gutter_width);
    //Inc(bucketpos, (FOversample - 1) * FBucketWidth);
    Inc(by, FOversample);
  end;
  finally
    reactor.Free;
    ground.Free;
  end;

  ShowPixels;
  FPlain := true;
  if assigned(FOnProgress) then FOnProgress(1);
end;

procedure TImageMaker.Finish;
begin
  if not FPlain or (FShown = nil) then exit;
  FPlain := false;
  if fcp.Transparency or not fcp.backdrop.Active then exit;
  NewPixels;
  FPixels.CopyFrom(FShown);
  FAlphaPixels.CopyFrom(FShownAlpha);
  if FRules <> nil then FRules.CopyFrom(FShownRules);
  ApplyBackdrop(FPixels, FAlphaPixels, FRules, FRuleScale, BackgroundOf(fcp), fcp.backdrop, FThreads,
    Sqrt(1.0 * FWidth * FHeight) / 1000 / FPictureScale);
  ShowPixels;
end;

function TImageMaker.LookAtBackdrop(const settings: TBackdrop): TBackdropLook;
begin
  Result := BackdropFilter.LookAtBackdrop(FShown, FShownAlpha, BackgroundOf(fcp), settings);
end;

///////////////////////////////////////////////////////////////////////////////
function TImageMaker.ColorLine(y: integer): pointer;
begin
  Result := FShown.Row[y];
end;

// what is ready of a picture made of slices
function TImageMaker.PixelSize: int64;
begin
  if FShown = nil then Result := 0 else Result := int64(FShown.Height) * FShown.Width * 4;
end;

// what was being made is now the picture
procedure TImageMaker.ShowPixels;
begin
  FLock.Enter;
  try
    FShown.Free;
    FShownAlpha.Free;
    FShown := FPixels;
    FShownAlpha := FAlphaPixels;
    FShownRules.Free;
    FShownRules := FRules;
    FRules := nil;
    FPixels := nil;
    FAlphaPixels := nil;
    FOld := true;
  finally
    FLock.Leave;
  end;
end;

procedure TImageMaker.PixelRows(ready: boolean; out colors, alpha, rules: TByteRows);
var
  y: integer;
begin
  if not ready and ((FPixels = nil) or (FRuled <> (FRules <> nil))) then NewPixels;
  rules := nil;
  if FRuled then SetLength(rules, FHeight);
  for y := 0 to High(rules) do
    if ready then rules[y] := PByte(FShownRules.Row[y]) else rules[y] := PByte(FRules.Row[y]);
  colors := nil;
  alpha := nil;
  SetLength(colors, FHeight);
  SetLength(alpha, FHeight);
  for y := 0 to FHeight - 1 do
    if ready then begin
      colors[y] := PByte(FShown.Row[y]);
      alpha[y] := PByte(FShownAlpha.Row[y]);
    end
    else begin
      colors[y] := PByte(FPixels.Row[y]);
      alpha[y] := PByte(FAlphaPixels.Row[y]);
    end;
end;

function TImageMaker.AlphaLine(y: integer): pointer;
begin
  Result := FShownAlpha.Row[y];
end;

procedure TImageMaker.SaveImage(FileName: String);
var
  i,row: integer;
  PngObject: TPngObject;
  rowbm, rowpng: PByteArray;
  JPEGImage: TJPEGImage;
  PNGerror: boolean;
  alpha: TBitmap;
  label BMPhack;
begin
  if UpperCase(ExtractFileExt(FileName)) = '.PNG' then begin
    pngError := false;

    PngObject := TPngObject.Create;
    try
      PngObject.Assign(GetImage);
      if fcp.Transparency then // PNGTransparency <> 0
      begin
        PngObject.CreateAlpha;
        for i:= 0 to FHeight - 1 do begin
          rowbm := PByteArray(FShownAlpha.Row[i]);
          rowpng := PByteArray(PngObject.AlphaScanline[i]);
          for row := 0 to FWidth -1 do begin
            rowpng[row] := rowbm[row];
          end;
        end;
      end;
      //else Exception.CreateFmt('Unexpected value of PNGTransparency [%d]', [PNGTransparency]);

      {if (FParameters <> '') then
        PngObject.AddtEXt('Parameters', FParameters); }
      PngObject.SaveToFile(FileName);
    except
      pngError := true;
    end;
    PngObject.Free;

    if pngError then begin
      FileName := ChangeFileExt(FileName, '.bmp');
      goto BMPHack;
    end;

  end else if (UpperCase(ExtractFileExt(FileName)) = '.JPG') or (UpperCase(ExtractFileExt(FileName)) = '.JPEG') then begin
    JPEGImage := TJPEGImage.Create;
    JPEGImage.Assign(GetImage);
    JPEGImage.CompressionQuality := JPEGQuality;
    JPEGImage.SaveToFile(FileName);
    JPEGImage.Free;

//    with TLinearBitmap.Create do
//    try
//      Assign(Renderer.GetImage);
//      JPEGLoader.Default.Quality := JPEGQuality;
//      SaveToFile(RenderForm.FileName);
//    finally
//      Free;
//    end;
  end else if FormatOfFile(FileName) = ifWebP then begin
    if fcp.Transparency then
      SaveWebP(FileName, FWidth, FHeight, ColorLine, AlphaLine, WebPQuality, WebPLossless)
    else
      SaveWebP(FileName, FWidth, FHeight, ColorLine, nil, WebPQuality, WebPLossless);
  end else begin // bitmap
BMPHack:
    GetImage.SaveToFile(FileName);
    if fcp.Transparency then begin
      FileName := ChangeFileExt(FileName, '_alpha.bmp');
      alpha := TBitmap.Create;
      try
        FShownAlpha.Commit(alpha);
        alpha.SaveToFile(FileName);
      finally
        alpha.Free;
      end;
    end;
  end;
end;

///////////////////////////////////////////////////////////////////////////////
function TImageMaker.GetTransparentImage: TPngObject;
var
  x, y: integer;
  i, row: integer;
  rowbm, rowpng: PByteArray;
begin
  Result := TPngObject.Create;
  Result.Assign(GetImage);

  if ((fcp <> nil) and fcp.Transparency) then begin
    Result.CreateAlpha;
    for i:= 0 to FHeight - 1 do begin
      rowbm := PByteArray(FShownAlpha.Row[i]);
      rowpng := PByteArray(Result.AlphaScanline[i]);
      for row := 0 to FWidth - 1 do begin
        rowpng[row] := rowbm[row];
      end;
    end;
  end;
end;

///////////////////////////////////////////////////////////////////////////////

function TImageMaker.GetBucket(x, y: integer): TBucket;
begin
  with FBuckets[y][x] do begin
    Result.Red   := Red;
    Result.Green := Green;
    Result.Blue  := Blue;
    Result.Count := Count;
  end;
end;

function TImageMaker.SafeGetBucket(x, y: integer): TBucket;
begin
  if x < 0 then x := 0
  else if x >= FBucketWidth then x := FBucketWidth-1;
  if y < 0 then y := 0
  else if y >= FBucketHeight then y := FBucketHeight-1;
  Result := FGetBucket(x, y);
end;

///////////////////////////////////////////////////////////////////////////////

procedure TImageMaker.GetBucketStats(var Stats: TBucketStats);
var
  bucketpos: integer;
  x, y: integer;
  b: TBucket;
begin
  with Stats do begin
    MaxR := 0;
    MaxG := 0;
    MaxB := 0;
    MaxA := 0;
    TotalA := 0;

    for y := 0 to FBucketHeight - 1 do
      for x := 0 to FBucketWidth - 1 do begin
        b := FGetBucket(x, y);
        MaxR := max(MaxR, b.Red);
        MaxG := max(MaxG, b.Green);
        MaxB := max(MaxB, b.Blue);
        MaxA := max(MaxA, b.Count);
        TotalA := TotalA + b.Count
      end;
  end;
end;

end.
