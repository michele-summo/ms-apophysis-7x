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
unit RenderingInterface;

{$inline on}
interface

uses
  NoiseReduction, FastRandom,
  LCLIntf, LCLType, WinCompat, Graphics, Classes, RenderingCommon,
  ControlPoint, ImageMaker, PngImage, Translation, ColorReactions;

///////////////////////////////////////////////////////////////////////////////
//
//  { TBaseRenderer }
//
///////////////////////////////////////////////////////////////////////////////

const
  opRendering: integer = 0;
  opSampling: integer = 1;
  opHibernating: integer = 2;

type
  TOnOutput = procedure(s: string) of object;
  TOnOperation = procedure(op: integer) of object;
  TCopyBufferCallback = procedure(tgr: Pointer; x, y: integer) of object;

type
  TColorMapColor = Record
    Red,
    Green,
    Blue:

    double
    ;
  end;
  PColorMapColor = ^TColorMapColor;
  TColorMapArray = array[0..255] of TColorMapColor;

  TPoint3D = Record
    X,
    Y,
    Z,
    W: Double;
  end;
  TPoint3DArray = array of TPoint3D;

const
  MAX_FILTER_WIDTH = 25;
  BANDS = 16;

type
  // The picture is divided in horizontal bands, each with its lock: the threads that calculate the points
  // seldom need the same one
  TBandLocks = array[0..BANDS - 1] of TRTLCriticalSection;
  PBandLocks = ^TBandLocks;

  TPlacedPoint = record
    x, y: integer;      // bucket
    color: integer;
    layer: integer;     // group, if the points of each are kept
    z: double;
  end;

  // memory of one thread
  TPointWork = record
    placed: array of TPlacedPoint;
    order: array of integer;     // the points of each band together
  end;

//const
  //SizeOfBucket: array[0..3] of byte = (32, 32, 32, 32);

function TimeToString(t: TDateTime): string;

type
  TBaseRenderer = class
  private
    FOnProgress: TOnProgress;
    FOnOperation: TOnOperation;
    FCopyBuffer: TCopyBufferCallback;
    strOutput: TStrings;
    destroyed: boolean;
  protected
    Buckets: TBucketArray;
    Depths: TDepthArray;        // empty if nobody needs it
    FDepthMiddle, FDepthScale: double;
    FDepthGuide: TDepthGuide;   // made from them when it is needed

    FLayers: TReactionLayers;   // points of each group, if the flame needs them
    FLayerOf: TLayerOfXForm;    // -1: among the rest
    FKeepLayers: boolean;
    FMiddle: double;            // see MiddleDensity; 0: not known yet

    function MiddleDensity: double;
    procedure PrepareGuide;
    procedure PrepareLayers;
    procedure ReduceNoise(work: TBucketArray; const layers: TReactionLayers);
    procedure AllocateBuckets;
    procedure ClearBuckets;
    procedure SetBucketsPtr(ptr: pointer);
    function GetBucketsPtr: pointer;

  protected
    camX0, camX1, camY0, camY1, // camera bounds
    camW, camH,                 // camera sizes
    bws, bhs, cosa, sina, rcX, rcY: double;
    ppux, ppuy: extended;

    BucketWidth, BucketHeight: int64;
    BucketSize: int64;
    SampledSize: int64;         // buckets without the margin: the number of points depends on them
    FMargin: integer;           // buckets around the picture, for the noise reduction
    FNoise: TNoiseSettings;
    FReserve: integer;
    FKeepBuckets, FKeepDepths, FBucketsReduced: boolean;

    sample_density: extended;
    oversample: integer;
    gutter_width: Integer;
    max_gutter_width: Integer;

    FCP: TControlPoint;
    FStop: integer;//boolean;
    FHibernated: boolean;
    FPaused: boolean;

    FImageMaker: TImageMaker;

    ColorMap: TColorMapArray;

    FMaxMem: integer;
    FSlice, FNumSlices: integer;
    image_Width, image_Height: Int64;
    image_Center_X, image_Center_Y: double;

    FCompatibility: integer;
    FNumThreads: integer;
    FNumBatches: integer;//int64;
    FBatch: integer;
    FThreadPriority: TThreadPriority;

    FMinDensity: double;
    FMinBatches: integer;
    FRenderOver: boolean;

    FBufferPath: string;
    FDoExportBuffer: boolean;

    StartTime, RenderTime, PauseTime: TDateTime;

    procedure Progress(value: double);
    procedure Operation(op: integer);

    procedure SetMinDensity(const q: double);

    procedure CreateColorMap; virtual;
    procedure CreateCamera;
    procedure CreateCameraMM;
    procedure Prepare; virtual; abstract;
    procedure SetPixels; virtual; abstract;

    procedure CalcBufferSize; virtual;
    procedure CalcBufferSizeMM;
    
    procedure InitBuffers;
    procedure RenderMM;

    procedure Trace(const str: string);
    procedure TimeTrace(const str: string);
    procedure Develop(YOffset: integer = 0);
    procedure CalcMargin;
    procedure PrepareDepth;
    procedure AddDepth(x, y: integer; z, count: double); inline;
    // locks is nil if there is only one thread
    procedure AddPoints(const points: TPointsArray; var work: TPointWork; var chance: TRandomState; locks: PBandLocks);
    function HasDepths: boolean;
  public
    constructor Create; virtual;
    destructor Destroy; override;

    procedure DoDestroy;

    procedure Hibernate(filePath: string);
    procedure Resume(filePath: string);

    procedure SetCP(CP: TControlPoint);
    procedure Render; virtual;
    procedure ProcessBuffer(density: double);
    
    function  GetImage: TBitmap; virtual;
    procedure GetImageAndDelete(target:tBitmap); virtual;
    function  GetTransparentImage: TPngObject;
    procedure UpdateImage(CP: TControlPoint);
    procedure SaveImage(const FileName: String);

    procedure Stop; virtual;
    procedure BreakRender; virtual;
    procedure Pause; virtual;
    procedure UnPause; virtual;
    procedure SetThreadPriority(p: TThreadPriority); virtual;

    function Failed: boolean;
    function Hibernated: boolean;

    procedure ShowBigStats;
    procedure ShowSmallStats;

    property CopyBufferCallback: TCopyBufferCallback
       write FCopyBuffer;
    property OnProgress: TOnProgress
//      read FOnProgress
       write FOnProgress;
    property OnOperation: TOnOperation
       write FOnOperation;
    property MaxMem : integer
        read FMaxMem
       write FMaxMem;
    property NrSlices: integer
        read FNumSlices;
    property Slice: integer
        read FSlice;
    property Noise: TNoiseSettings
        read FNoise
       write FNoise;
    // for who will change the noise settings after the rendering: pixels to calculate around the picture...
    property ReserveMargin: integer
       write FReserve;
    // ...and true to keep the counters as they were (the adaptive density needs a second buffer)
    property KeepBuckets: boolean
       write FKeepBuckets;
    // the same for the distances, that the reduction in 3D needs
    property KeepDepths: boolean
       write FKeepDepths;
    // the points of each group too, if they are more than one: the reactions can then be changed
    property KeepLayers: boolean
       write FKeepLayers;
    // false if they were not kept, or if the flame is flat
    property DepthsKnown: boolean
        read HasDepths;
    property NumThreads: integer
        read FNumThreads
       write FNumThreads;
    property Output: TStrings
       write strOutput;
    property MinDensity: double
       write SetMinDensity;
    property RenderMore: boolean
       write FRenderOver;
    property Batch: integer
        read FBatch;
    property NrBatches: integer
        read FNumBatches;
    property BufferPath: string
        read FBufferPath
       write FBufferPath;
    property ExportBuffer: boolean
        read FDoExportBuffer
       write FDoExportBuffer;
  end;

///////////////////////////////////////////////////////////////////////////////

  { TRenderer }

///////////////////////////////////////////////////////////////////////////////

type
  TRenderer = class
  private
    FRenderer: TBaseRenderer;

    FOnProgress: TOnProgress;
    FOnOperation: TOnOperation;
    FCopyBuffer: TCopyBufferCallback;
    FCP: TControlPoint;
    FMaxMem: int64;
    FBufferPath: string;
    FNrThreads: integer;

    function GetSlice: integer;
    function GetNrSlices: integer;
    function GetBatch: integer;
    function GetNrBatches: integer;
    function GetNrThreads: integer;

    procedure SetNrThreads(v: integer);

  public
    destructor Destroy; override;

    procedure SetCP(CP: TControlPoint);
    procedure Render;
    procedure ProcessBuffer(density: double);

    function GetImage: TBitmap;
    procedure GetImageAndDelete(target: TBitmap);
    function  GetTransparentImage: TPngObject;
    procedure Stop;

    procedure IntermediateSample(imgmkr: TImageMaker);

    property CopyBufferCallback: TCopyBufferCallback
      read FCopyBuffer
      write FCopyBuffer;
    property OnProgress: TOnProgress
      read FOnProgress
      write FOnProgress;
    property OnOperation: TOnOperation
      read FOnOperation
      write FOnOperation;

    property Slice: integer
      read GetSlice;
    property NrSlices: integer
      read GetNrSlices;

    property Batch: integer
      read GetBatch;
    property NrBatches: integer
      read GetNrBatches;
    property NrThreads: integer
      read FNrThreads
     write FNrThreads;
    property BufferPath: string
      read FBufferPath
      write FBufferPath;

    procedure Hibernate(fileName: string);
  end;

implementation

uses
  Math, SysUtils, Forms,
  RenderingImplementation,
  Binary, Global;

///////////////////////////////////////////////////////////////////////////////
//
//  { TBaseRenderer }
//
///////////////////////////////////////////////////////////////////////////////
procedure TBaseRenderer.Hibernate(filePath: string);
begin
  // todo
end;
procedure TBaseRenderer.Resume(filePath: string);
begin
  // todo
end;
procedure TBaseRenderer.CalcBufferSizeMM;
begin
  oversample := fcp.spatial_oversample;
  gutter_width := (FImageMaker.GetFilterSize - oversample) div 2;
  CalcMargin;
  BucketHeight := oversample * image_height + 2 * gutter_width;
  Bucketwidth := oversample * image_width + 2 * gutter_width;
  SampledSize := BucketWidth * BucketHeight;
  inc(BucketWidth, 2 * FMargin);
  inc(BucketHeight, 2 * FMargin);
  BucketSize := BucketWidth * BucketHeight;
end;
procedure TBaseRenderer.RenderMM;
const
  Dividers: array[0..15] of integer = (1, 2, 3, 4, 5, 6, 7, 8, 10, 16, 20, 32, 64, 128, 256, 512);
var
  ApproxMemory, MaxMemory: int64;
  i: integer;
  zoom_scale, center_base, center_y: double;
  t: TDateTime;
begin
  if FStop < 0 then FStop := 0;          // who asked to stop before the beginning has not to wait for the end

  image_Center_X := fcp.center[0];
  image_Center_Y := fcp.center[1];

  image_Height := fcp.Height;
  image_Width := fcp.Width;
  oversample := fcp.spatial_oversample;
  PrepareDepth;     // of the whole picture: the slices must agree
  FMiddle := 0;
  if FNoise.Balanced then FMiddle := MiddleDensity;

  // entered memory - imagesize
  MaxMemory := FMaxMem * 1024 * 1024 - 4 * image_Height * int64(image_Width);

  if (SingleBuffer) then
    ApproxMemory := 16 * sqr(oversample) * image_Height * int64(image_Width)
  else
    ApproxMemory := 32 * sqr(oversample) * image_Height * int64(image_Width);
  ApproxMemory := ApproxMemory + fcp.ReactionMemory * sqr(oversample) * image_Height * int64(image_Width);

  assert(MaxMemory > 0);
  if MaxMemory <= 0 then exit;

  FNumSlices := 1 + ApproxMemory div MaxMemory;

  if FNumSlices > Dividers[High(Dividers)] then begin
    for i := High(Dividers) downto 0 do begin
      if image_height <> (image_height div dividers[i]) * dividers[i] then begin
        FNumSlices := dividers[i];
        break;
      end;
    end;
  end else begin
    for i := 0 to High(Dividers) do begin
      if image_height <> (image_height div dividers[i]) * dividers[i] then
        continue;
      if FNumSlices <= dividers[i] then begin
        FNumSlices := dividers[i];
        break;
      end;
    end;
  end;

  FImageMaker.SetCP(FCP);
  FImageMaker.Init;

  fcp.height := fcp.height div FNumSlices;
  center_y := fcp.center[1];
  zoom_scale := power(2.0, fcp.zoom);
  center_base := center_y - ((FNumSlices - 1) * fcp.height) /  (2 * fcp.pixels_per_unit * zoom_scale);

  image_height := fcp.Height;
  image_Width := fcp.Width;

  InitBuffers;
  CreateColorMap;
  Prepare;

  RenderTime := 0;
  for i := 0 to FNumSlices - 1 do begin
    if FStop <> 0 then Exit;

    FSlice := i;
    fcp.center[1] := center_base + fcp.height * slice / (fcp.pixels_per_unit * zoom_scale);
    CreateCameraMM;
    ClearBuckets;
    FBucketsReduced := false;
    fcp.actual_density := 0;

    t := Now;
    SetPixels;
    RenderTime := RenderTime + (Now - t);

    if FStop = 0 then begin
      TimeTrace(TextByKey('common-trace-creating-simple'));
      Develop(Slice * fcp.height);
    end;
  end;

  fcp.height := fcp.height * FNumSlices;
end;
// Which layers have their own buckets: all those that can be seen, except the first, which is what the
// others leave of the total
procedure TBaseRenderer.PrepareLayers;
var
  i, n: integer;
  groups: TIntegerArray;
  positions: boolean;
begin
  if FRenderOver then exit;    // more points on the same ones
  FLayers.Clear;
  for i := 0 to High(FLayerOf) do FLayerOf[i] := -1;
  if not (FKeepLayers or fcp.HasReactions) then exit;
  positions := FKeepLayers or fcp.ReactionsUseGradient;
  groups := fcp.ReactionLayers(FLayerOf);
  n := Length(groups);
  for i := 0 to High(FLayerOf) do
    if FLayerOf[i] >= 0 then dec(FLayerOf[i]);
  if n < 2 then exit;
  FLayers.Rest := groups[0];
  SetLength(FLayers.Groups, n - 1);
  for i := 1 to n - 1 do FLayers.Groups[i - 1] := groups[i];
  SetLength(FLayers.Buckets, n - 1);
  for i := 0 to n - 2 do SetLength(FLayers.Buckets[i], BucketHeight, BucketWidth);
  if not positions then exit;
  SetLength(FLayers.Index, n);
  for i := 0 to n - 1 do SetLength(FLayers.Index[i], BucketHeight, BucketWidth);
end;

procedure TBaseRenderer.AllocateBuckets;
var
  i, j: integer;
begin
  SetLength(buckets, BucketHeight, BucketWidth);
  PrepareLayers;
  if FRenderOver and (Depths <> nil) then
    // more points on the same ones
  else if FDepthScale > 0 then begin
    SetLength(Depths, BucketHeight, BucketWidth);
    for i := 0 to BucketHeight - 1 do
      for j := 0 to BucketWidth - 1 do Depths[i][j] := NO_DEPTH;
  end
  else
    Depths := nil;
  FDepthGuide := NoDepths;
end;
procedure TBaseRenderer.ClearBuckets;
var
  i, j: integer;
begin
  for j := 0 to BucketHeight - 1 do
    for i := 0 to BucketWidth - 1 do
      with buckets[j][i] do begin
        Red   := 0;
        Green := 0;
        Blue  := 0;
        Count := 0;
      end;
  for i := 0 to High(FLayers.Buckets) do
    for j := 0 to High(FLayers.Buckets[i]) do
      FillChar(FLayers.Buckets[i][j][0], Length(FLayers.Buckets[i][j]) * SizeOf(TBucket), 0);
  for i := 0 to High(FLayers.Index) do
    for j := 0 to High(FLayers.Index[i]) do
      FillChar(FLayers.Index[i][j][0], Length(FLayers.Index[i][j]) * SizeOf(double), 0);
  for j := 0 to High(Depths) do
    for i := 0 to High(Depths[j]) do Depths[j][i] := NO_DEPTH;
  FDepthGuide := NoDepths;
end;

function TBaseRenderer.HasDepths: boolean;
begin
  Result := Depths <> nil;
end;

// The mean without the sum: with millions of points a single would no longer notice the next one
procedure TBaseRenderer.AddDepth(x, y: integer; z, count: double);
begin
  z := (z - FDepthMiddle) * FDepthScale;
  if z > 8 then z := 8
  else if not (z > -8) then z := -8;
  if count <= 1 then Depths[y][x] := z
  else Depths[y][x] := Depths[y][x] + (z - Depths[y][x]) / count;
end;

procedure TBaseRenderer.AddPoints(const points: TPointsArray; var work: TPointWork; var chance: TRandomState; locks: PBandLocks);
const
  AHEAD = 12;
var
  first: array[0..BANDS] of integer;
  i, n, band, turn, start: integer;
  px, py: double;
  rotated, deep, layered: boolean;

  procedure AddToLayer(const p: TPlacedPoint);
  var
    bucket: PBucket;
    color: PColorMapColor;
    all: integer;
  begin
    all := High(FLayers.Index);
    if all >= 0 then FLayers.Index[all][p.y][p.x] := FLayers.Index[all][p.y][p.x] + p.color / 255;
    if p.layer < 0 then exit;
    if all >= 0 then FLayers.Index[p.layer][p.y][p.x] := FLayers.Index[p.layer][p.y][p.x] + p.color / 255;
    bucket := @FLayers.Buckets[p.layer][p.y][p.x];
    color := @ColorMap[p.color];
    bucket.Red := bucket.Red + color.Red;
    bucket.Green := bucket.Green + color.Green;
    bucket.Blue := bucket.Blue + color.Blue;
    bucket.Count := bucket.Count + 1;
  end;

  procedure Add(const p: TPlacedPoint); inline;
  var
    bucket: PBucket;
    color: PColorMapColor;
  begin
    bucket := @Buckets[p.y][p.x];
    color := @ColorMap[p.color];
    bucket.Red := bucket.Red + color.Red;
    bucket.Green := bucket.Green + color.Green;
    bucket.Blue := bucket.Blue + color.Blue;
    bucket.Count := bucket.Count + 1;
    if deep then AddDepth(p.x, p.y, p.z, bucket.Count);
    if layered then AddToLayer(p);
  end;

begin
  rotated := FCP.FAngle <> 0;
  deep := FDepthScale > 0;
  layered := FLayers.Used;
  if Length(work.placed) < Length(points) then begin
    SetLength(work.placed, Length(points));
    SetLength(work.order, Length(points));
  end;

  // where they fall: without locks
  n := 0;
  for i := 0 to High(points) do
    with points[i] do begin
      if rotated then begin
        px := x * cosa + y * sina + rcX;
        py := y * cosa - x * sina + rcY;
      end else begin
        px := x - camX0;
        py := y - camY0;
      end;
      if not ((px >= 0) and (px <= camW) and (py >= 0) and (py <= camH)) then continue;
      if (o < 1) and (chance.Real >= o) then continue;
      work.placed[n].x := Round(bws * px);
      work.placed[n].y := Round(bhs * py);
      // some plugins bring the colour out of its range
      if not (c > 0) then work.placed[n].color := 0
      else if c >= 1 then work.placed[n].color := 255
      else work.placed[n].color := Round(c * 255);
      if deep then work.placed[n].z := z;
      if layered then work.placed[n].layer := FLayerOf[g];
      inc(n);
    end;

  if locks = nil then begin
    for i := 0 to n - 1 do begin
      // the buckets are too many for the cache: the next ones are asked for in advance
      if i + AHEAD < n then Prefetch(Buckets[work.placed[i + AHEAD].y][work.placed[i + AHEAD].x]);
      Add(work.placed[i]);
    end;
    exit;
  end;

  for band := 0 to BANDS do first[band] := 0;
  for i := 0 to n - 1 do inc(first[work.placed[i].y * BANDS div BucketHeight + 1]);
  for band := 1 to BANDS do inc(first[band], first[band - 1]);
  for i := 0 to n - 1 do begin
    band := work.placed[i].y * BANDS div BucketHeight;
    work.order[first[band]] := i;
    inc(first[band]);        // now it is the end of the band, that is the start of the next one
  end;
  start := chance.Below(BANDS);
  for turn := 0 to BANDS - 1 do begin
    band := (start + turn) mod BANDS;
    if band = 0 then i := 0 else i := first[band - 1];
    if i = first[band] then continue;
    EnterCriticalSection(locks[band]);
    try
      for i := i to first[band] - 1 do begin
        if i + AHEAD < n then
          with work.placed[work.order[i + AHEAD]] do Prefetch(Buckets[y][x]);
        Add(work.placed[work.order[i]]);
      end;
    finally
      LeaveCriticalSection(locks[band]);
    end;
  end;
end;

procedure SortDepths(var a: array of double; first, last: integer);
var
  i, j: integer;
  pivot, t: double;
begin
  while first < last do begin
    i := first;
    j := last;
    pivot := a[(first + last) div 2];
    repeat
      while a[i] < pivot do inc(i);
      while pivot < a[j] do dec(j);
      if i <= j then begin
        t := a[i]; a[i] := a[j]; a[j] := t;
        inc(i);
        dec(j);
      end;
    until i > j;
    SortDepths(a, first, j);
    first := i;
  end;
end;

// How deep the visible part of the flame is: the distances are measured with it. Nine tenths of the
// points count, because a few can be anywhere. A flat flame has no depth, and is treated in 2D.
procedure TBaseRenderer.PrepareDepth;
const
  WANTED = 50000;
var
  cp: TControlPoint;
  points: TPointsArray;
  found: array of double;
  i, n, turn: integer;
  scale, x, y, c, s, deep: double;
begin
  if FRenderOver then exit;
  FDepthScale := 0;
  FDepthMiddle := 0;
  if not (FKeepDepths or FNoise.InDepth) then exit;
  cp := FCP.Clone;
  try
    cp.Prepare;
    SetLength(points, SUB_BATCH_SIZE);
    SetLength(found, WANTED);
    scale := cp.pixels_per_unit * power(2, cp.zoom);
    c := cos(cp.FAngle);
    s := sin(cp.FAngle);
    n := 0;
    for turn := 1 to 40 do begin
      FillChar(points[0], Length(points) * SizeOf(points[0]), 0);
      cp.IterateXYC(SUB_BATCH_SIZE, points);
      for i := 0 to High(points) do begin
        if (n = WANTED) or (points[i].o <= 0) then continue;
        x := points[i].x - cp.center[0];
        y := points[i].y - cp.center[1];
        if not (Abs(x * c + y * s) * scale <= cp.Width / 2) then continue;
        if not (Abs(y * c - x * s) * scale <= cp.Height / 2) then continue;
        if not (Abs(points[i].z) < 1e100) then continue;
        found[n] := points[i].z;
        inc(n);
      end;
      if n = WANTED then break;
    end;
    if n < 100 then exit;
    SortDepths(found, 0, n - 1);
    deep := found[n * 19 div 20] - found[n div 20];
    FDepthMiddle := found[n div 2];
    if deep * scale < 1 then exit;     // less than a pixel
    FDepthScale := 1 / deep;
  finally
    cp.Free;
  end;
end;
procedure TBaseRenderer.SetBucketsPtr(ptr: pointer);
begin
  Buckets := TBucketArray(ptr);
end;
function TBaseRenderer.GetBucketsPtr: pointer;
begin
  Result := Buckets;
end;

constructor TBaseRenderer.Create;
begin
  inherited Create;

  FNumSlices := 1;
  FSlice := 0;
  FStop := 0; // False;
  FThreadPriority := tpNormal;

  FImageMaker := TImageMaker.Create;
end;

///////////////////////////////////////////////////////////////////////////////
destructor TBaseRenderer.Destroy;
begin
  DoDestroy;

  inherited;
end;

procedure TBaseRenderer.DoDestroy;
begin
  if not destroyed then
  begin
    FImageMaker.Free;

    SetLength(buckets, 1, 1);
    Depths := nil;
    FLayers.Clear;

    if assigned(FCP) then
      FCP.Free;

    TrimWorkingSet;
  end;
  destroyed := true;
end;

procedure TBaseRenderer.Operation(op: integer);
begin
 if assigned(FOnOperation) then
    FOnOperation(op);
end;
function TRenderer.GetSlice: integer;
begin
  Result := FRenderer.Slice;
end;
function TRenderer.GetNrSlices: integer;
begin
  Result := FRenderer.NrSlices;
end;

function TRenderer.GetBatch: integer;
begin
  Result := FRenderer.Batch;
end;
function TRenderer.GetNrBatches: integer;
begin
  Result := FRenderer.NrBatches;
end;

function TRenderer.GetNrThreads: integer;
begin
  Result := FRenderer.NumThreads;
end;
procedure TRenderer.SetNrThreads(v: integer);
begin
  FRenderer.NumThreads := v;
end;

///////////////////////////////////////////////////////////////////////////////
procedure TBaseRenderer.SetCP(CP: TControlPoint);
begin
  if assigned(FCP) then
    FCP.Free;

  FCP := Cp.Clone;
end;

///////////////////////////////////////////////////////////////////////////////
procedure TBaseRenderer.Trace(const str: string);
begin
  if assigned(strOutput) then
    strOutput.Add(str);
end;

procedure TBaseRenderer.TimeTrace(const str: string);
begin
  if assigned(strOutput) then
    strOutput.Add(TimeToStr(Now) + ' : ' + str);
end;

///////////////////////////////////////////////////////////////////////////////
procedure TBaseRenderer.Pause;
begin
  FPaused := true;
  PauseTime := Now;

  TimeTrace(TextByKey('common-trace-pausing'));
end;

procedure TBaseRenderer.UnPause;
var
  tNow: TDateTime;
begin
  if not FPaused then exit;
  FPaused := false;
  tNow := Now;
  RenderTime := RenderTime + (tNow - PauseTime);

  TimeTrace(TextByKey('common-trace-resuming'));
end;

procedure TBaseRenderer.SetThreadPriority(p: TThreadPriority);
begin
  FThreadPriority := p;
end;

///////////////////////////////////////////////////////////////////////////////
procedure TBaseRenderer.Stop;
begin
  TimeTrace(TextByKey('common-trace-terminating'));

  FStop := 1; //True;
end;

procedure TBaseRenderer.BreakRender;
begin
  TimeTrace(TextByKey('common-trace-stopping'));

  FStop := -1;
end;

///////////////////////////////////////////////////////////////////////////////
procedure TBaseRenderer.Progress(value: double);
begin
  if assigned(FOnprogress) then
    FOnprogress(Value);
end;

///////////////////////////////////////////////////////////////////////////////
procedure TBaseRenderer.SetMinDensity(const q: double);
begin
  if q < fcp.sample_density then FMinDensity := q
  else FMinDensity := fcp.sample_density;
end;

///////////////////////////////////////////////////////////////////////////////
function TBaseRenderer.Failed: boolean;
begin
  Result := (FStop > 0);
end;

function TBaseRenderer.Hibernated: boolean;
begin
  Result := FHibernated;
end;

///////////////////////////////////////////////////////////////////////////////
function TBaseRenderer.GetImage: TBitmap;
begin
  if FStop > 0 then begin
    assert(false);
    Develop;
  end;
  Result := FImageMaker.GetImage;
end;

procedure TBaseRenderer.GetImageAndDelete(target:tBitmap);
begin
  if FStop > 0 then begin
    assert(false);
    Develop;
  end;
  FImageMaker.GetImageAndDelete(target);
end;

procedure TRenderer.GetImageAndDelete(target:tBitmap);
begin
  FRenderer.GetImageAndDelete(target);
end;

///////////////////////////////////////////////////////////////////////////////
function TBaseRenderer.GetTransparentImage: TPngObject;
begin
  if FStop > 0 then begin
    // shouldn't happen. and if it does...WTF?
    Result := nil;
  end
  else
    Result := FImageMaker.GetTransparentImage;
end;

///////////////////////////////////////////////////////////////////////////////
procedure TBaseRenderer.UpdateImage(CP: TControlPoint);
begin
  FCP.background := cp.background;
  FCP.spatial_filter_radius := cp.spatial_filter_radius;
  FCP.gamma := cp.Gamma;
  FCP.vibrancy := cp.vibrancy;
  FCP.contrast := cp.contrast;
  FCP.brightness := cp.brightness;
  FCP.reactions := cp.reactions;

  FImageMaker.SetCP(FCP);
  FImageMaker.Init;

  Develop;
end;

///////////////////////////////////////////////////////////////////////////////
procedure TBaseRenderer.SaveImage(const FileName: String);
begin
  if FStop > 0 then begin
    TimeTrace(Format(TextByKey('common-trace-creating-detailed'), [fcp.actual_density]));
    Develop;
  end;
  TimeTrace(TextByKey('common-trace-saving'));
  FImageMaker.SaveImage(FileName);
end;

///////////////////////////////////////////////////////////////////////////////
procedure TBaseRenderer.CreateColorMap;
var
  i: integer;
begin
  for i := 0 to 255 do
    with ColorMap[i] do begin
      Red   := (fcp.CMap[i][0] * fcp.white_level) div 256;
      Green := (fcp.CMap[i][1] * fcp.white_level) div 256;
      Blue  := (fcp.CMap[i][2] * fcp.white_level) div 256;
    end;
end;

///////////////////////////////////////////////////////////////////////////////
procedure TBaseRenderer.CreateCamera;
var
  scale: double;
  t0, t1: double;
  t2, t3: double;
  corner_x, corner_y, Xsize, Ysize: double;
  shift: Integer;
begin
  scale := power(2, fcp.zoom);
  sample_density := fcp.sample_density * scale * scale;
  ppux := fcp.pixels_per_unit * scale;
  ppuy := fcp.pixels_per_unit * scale;
  shift := 0;

  corner_x := fcp.center[0] - fcp.Width / ppux / 2.0;
  corner_y := fcp.center[1] - fcp.Height / ppuy / 2.0;
  t0 := (gutter_width + FMargin) / (oversample * ppux);
  t1 := (gutter_width + FMargin) / (oversample * ppuy);
  t2 := (2 * max_gutter_width - gutter_width + FMargin) / (oversample * ppux);
  t3 := (2 * max_gutter_width - gutter_width + FMargin) / (oversample * ppuy);

  camX0 := corner_x - t0;
  camY0 := corner_y - t1 + shift;
  camX1 := corner_x + fcp.Width / ppux + t2;
  camY1 := corner_y + fcp.Height / ppuy + t3; //+ shift;

  camW := camX1 - camX0;
  if abs(camW) > 0.01 then
    Xsize := 1.0 / camW
  else
    Xsize := 1;
  camH := camY1 - camY0;
  if abs(camH) > 0.01 then
    Ysize := 1.0 / camH
  else
    Ysize := 1;
  bws := (BucketWidth - 0.5)  * Xsize;
  bhs := (BucketHeight - 0.5) * Ysize;

  if FCP.FAngle <> 0 then
  begin
    cosa := cos(FCP.FAngle);
    sina := sin(FCP.FAngle);
    rcX := FCP.Center[0]*(1 - cosa) - FCP.Center[1]*sina - camX0;
    rcY := FCP.Center[1]*(1 - cosa) + FCP.Center[0]*sina - camY0;
  end;
end;

///////////////////////////////////////////////////////////////////////////////
procedure TBaseRenderer.CreateCameraMM;
var
  scale: double;
  t0, t1: double;
  corner_x, corner_y, Xsize, Ysize: double;
  shift: Integer; 
begin
  scale := power(2, fcp.zoom);
  sample_density := fcp.sample_density * scale * scale;
  ppux := fcp.pixels_per_unit * scale;
  ppuy := fcp.pixels_per_unit * scale;
  // todo field stuff
  shift := 0;
  t0 := (gutter_width + FMargin) / (oversample * ppux);
  t1 := (gutter_width + FMargin) / (oversample * ppuy);
  corner_x := fcp.center[0] - image_width / ppux / 2.0;
  corner_y := fcp.center[1] - image_height / ppuy / 2.0;

  camX0 := corner_x - t0;
  camY0 := corner_y - t1 + shift;
  camX1 := corner_x + image_width / ppux + t0;
  camY1 := corner_y + image_height / ppuy + t1; //+ shift;

  camW := camX1 - camX0;
  if abs(camW) > 0.01 then
    Xsize := 1.0 / camW
  else
    Xsize := 1;
  camH := camY1 - camY0;
  if abs(camH) > 0.01 then
    Ysize := 1.0 / camH
  else
    Ysize := 1;
  bws := (BucketWidth - 0.5)  * Xsize;
  bhs := (BucketHeight - 0.5) * Ysize;

  if FCP.FAngle <> 0 then
  begin
    cosa := cos(FCP.FAngle);
    sina := sin(FCP.FAngle);
    rcX := image_Center_X*(1 - cosa) - image_Center_Y*sina - camX0;
    rcY := image_Center_Y*(1 - cosa) + image_Center_X*sina - camY0;
  end;
end;

///////////////////////////////////////////////////////////////////////////////
procedure TBaseRenderer.CalcBufferSize;
begin
  oversample := fcp.spatial_oversample;
  max_gutter_width := (MAX_FILTER_WIDTH - oversample) div 2;
  gutter_width := (FImageMaker.GetFilterSize - oversample) div 2;
  BucketWidth := oversample * fcp.Width + 2 * max_gutter_width;
  BucketHeight := oversample * fcp.Height + 2 * max_gutter_width;
  CalcMargin;
  SampledSize := BucketWidth * BucketHeight;
  inc(BucketWidth, 2 * FMargin);
  inc(BucketHeight, 2 * FMargin);
  BucketSize := BucketWidth * BucketHeight;
end;

///////////////////////////////////////////////////////////////////////////////
procedure TBaseRenderer.InitBuffers;
var
  error_string : string;
begin
  error_string := TextByKey('common-trace-notenoughmemory');

  CalcBufferSize;

  try
    TrimWorkingSet;
    if SingleBuffer then
      TimeTrace(Format(TextByKey('common-trace-allocating'), [BucketSize * 16 / 1048576]))
    else
      TimeTrace(Format(TextByKey('common-trace-allocating'), [BucketSize * (32 + fcp.ReactionMemory) / 1048576]));

    AllocateBuckets;

  except
    on EOutOfMemory do begin
      if Assigned(strOutput) then
        strOutput.Add(error_string);
      FStop := 1;
      TrimWorkingSet;
      exit;
    end;
  end;

  // share the buffer with imagemaker
  FImageMaker.SetBucketData(GetBucketsPtr, BucketWidth, BucketHeight, 64, FMargin);
end;

procedure TBaseRenderer.CalcMargin;
begin
  FMargin := Max(FNoise.Margin(oversample), FReserve * oversample);
  FBucketsReduced := false;
end;

// From the counters to the picture, with the noise reduction
// The adaptive density, on the total and on the parts of it that belong to each group
procedure TBaseRenderer.ReduceNoise(work: TBucketArray; const layers: TReactionLayers);
var
  parts: array of TBucketArray;
  i, x, y, n: integer;
begin
  n := Length(layers.Buckets);
  SetLength(parts, n + Length(layers.Index));
  for i := 0 to n - 1 do parts[i] := layers.Buckets[i];
  // the positions in the gradient follow their points: for a moment they are a colour
  for i := 0 to High(layers.Index) do begin
    SetLength(parts[n + i], BucketHeight, BucketWidth);
    for y := 0 to BucketHeight - 1 do
      for x := 0 to BucketWidth - 1 do
        if layers.Index[i][y][x] > 0 then begin
          parts[n + i][y][x].Red := layers.Index[i][y][x];
          parts[n + i][y][x].Count := 1;
        end;
  end;
  ReduceBuckets(work, parts, FDepthGuide, BucketWidth, BucketHeight, FNoise, oversample, FNumThreads);
  for i := 0 to High(layers.Index) do
    for y := 0 to BucketHeight - 1 do
      for x := 0 to BucketWidth - 1 do layers.Index[i][y][x] := parts[n + i][y][x].Red;
end;

// Points of the pixel in the middle, from the emptiest to the densest of those that have some, for each unit of
// density. It comes from a small render of the whole picture: previews, slices and final render agree.
function TBaseRenderer.MiddleDensity: double;
const
  SIDE = 160;
  QUALITY = 50;
var
  small: TBaseRenderer;
  cp: TControlPoint;
  noise: TNoiseSettings;
  found: array of double;
  x, y, n, border: integer;
begin
  Result := 0;
  cp := FCP.Clone;
  small := TRenderWorkerST.Create;
  try
    if cp.Width >= cp.Height then cp.AdjustScale(SIDE, Max(1, Round(SIDE * cp.Height / cp.Width)))
    else cp.AdjustScale(Max(1, Round(SIDE * cp.Width / cp.Height)), SIDE);
    cp.spatial_oversample := 1;
    cp.spatial_filter_radius := 0.1;
    cp.sample_density := QUALITY / Sqr(Power(2, cp.zoom));
    cp.actual_density := 0;
    noise := DefaultNoise;
    small.Noise := noise;
    small.SetCP(cp);
    small.Render;
    border := (small.BucketWidth - cp.Width) div 2;
    SetLength(found, cp.Width * cp.Height);
    n := 0;
    for y := 0 to cp.Height - 1 do
      for x := 0 to cp.Width - 1 do
        if small.Buckets[y + border][x + border].Count > 0 then begin
          found[n] := small.Buckets[y + border][x + border].Count;
          inc(n);
        end;
    if n = 0 then exit;
    SortDepths(found, 0, n - 1);
    Result := found[n div 2] * cp.Width * cp.Height / (small.sample_density * small.SampledSize);
  finally
    small.Free;
    cp.Free;
  end;
end;

// Distance and density of each place, if the noise reduction needs them
procedure TBaseRenderer.PrepareGuide;
var
  density: TDepthArray;
  points: double;
begin
  if FNoise.InDepth and (FDepthGuide.Mean = nil) then begin
    density := FDepthGuide.Density;
    FDepthGuide := BuildDepths(Buckets, Depths, oversample);
    FDepthGuide.Cell := oversample;
    FDepthGuide.Density := density;
  end;
  if not FNoise.Balanced or (FDepthGuide.Density <> nil) then exit;
  if FMiddle = 0 then FMiddle := MiddleDensity;
  points := sample_density;
  if fcp.actual_density > 0 then points := points * fcp.actual_density / fcp.sample_density;
  FDepthGuide.Cell := oversample;
  FDepthGuide.Density := BuildDensity(Buckets, oversample,
    FMiddle * points * SampledSize / (1.0 * Sqr(oversample * oversample) * fcp.Width * fcp.Height));
end;

procedure TBaseRenderer.Develop(YOffset: integer);
var
  work: TBucketArray;
  layers: TReactionLayers;
  i, j: integer;
begin
  if (Length(Buckets) = 0) or (oversample < 1) then exit;     // a flame without transforms has no points
  work := Buckets;
  layers := FLayers;
  if not fcp.HasReactions then layers.Clear;    // kept for later
  if FNoise.Active then TimeTrace(TextByKey('common-trace-reducingnoise'));
  FNoise.Fit(FMargin div oversample);    // changed after the points were made
  PrepareGuide;
  if FNoise.OnBuckets and not FBucketsReduced then begin
    if FKeepBuckets then begin
      work := nil;
      SetLength(work, Length(Buckets));
      for i := 0 to High(work) do work[i] := Copy(Buckets[i]);
      layers.Buckets := Copy(layers.Buckets);
      for i := 0 to High(layers.Buckets) do begin
        layers.Buckets[i] := Copy(layers.Buckets[i]);
        for j := 0 to High(layers.Buckets[i]) do layers.Buckets[i][j] := Copy(layers.Buckets[i][j]);
      end;
      layers.Index := Copy(layers.Index);
      for i := 0 to High(layers.Index) do begin
        layers.Index[i] := Copy(layers.Index[i]);
        for j := 0 to High(layers.Index[i]) do layers.Index[i][j] := Copy(layers.Index[i][j]);
      end;
    end
    else begin
      FBucketsReduced := true;
      layers := FLayers;     // all of them: this is done once
    end;
    ReduceNoise(work, layers);
    if not fcp.HasReactions then layers.Clear;
  end;
  FImageMaker.SetBucketData(work, BucketWidth, BucketHeight, 64, FMargin);
  FImageMaker.Reduced := FBucketsReduced or (work <> Buckets);
  FImageMaker.Layers := layers;
  FImageMaker.Noise := FNoise;
  FImageMaker.Depths := FDepthGuide;
  FImageMaker.Threads := FNumThreads;
  FImageMaker.OnProgress := FOnProgress;
  FImageMaker.CreateImage(YOffset);
  if work <> Buckets then FImageMaker.SetBucketData(GetBucketsPtr, BucketWidth, BucketHeight, 64, FMargin);
  layers.Clear;
  FImageMaker.Layers := layers;    // nobody else keeps them
end;

///////////////////////////////////////////////////////////////////////////////
procedure TRenderer.IntermediateSample(imgmkr: TImageMaker);
begin
  FCP.actual_density := FCP.sample_density * FRenderer.FBatch / FRenderer.FNumBatches;
  imgmkr.SetCP(FCP);
  imgmkr.Init;
  imgmkr.SetBucketData(FRenderer.GetBucketsPtr, FRenderer.BucketWidth, FRenderer.BucketHeight, 64, FRenderer.FMargin);
  if FCP.HasReactions then imgmkr.Layers := FRenderer.FLayers;
  imgmkr.CreateImage;
end;

procedure TBaseRenderer.Render;
begin
  if fcp.NumXForms <= 0 then
  begin
    exit;
  end;
  if FStop < 0 then FStop := 0;          // who asked to stop before the beginning has not to wait for the end

  FImageMaker.SetCP(FCP);
  FImageMaker.Init;

  PrepareDepth;
  FMiddle := 0;
  InitBuffers;
  if FStop <> 0 then exit; // memory allocation error?

  CreateColorMap;
  Prepare;

  CreateCamera;
  if not FRenderOver then ClearBuckets;

  Operation(opRendering);

  StartTime := Now;
  RenderTime := Now;
  SetPixels;
  RenderTime := Now - RenderTime;

  if FStop <= 0 then begin
    if fcp.sample_density = fcp.actual_density then
      TimeTrace(TextByKey('common-trace-creating-simple'))
    else
      TimeTrace(Format(TextByKey('common-trace-creating-detailed'), [fcp.actual_density]));

    if (FBufferPath <> '') then begin
      Operation(opHibernating);
      Hibernate(FBufferPath);
    end;

    Operation(opSampling);
    Develop;
  end;
end;

procedure TBaseRenderer.ProcessBuffer(density: double);
var
  nsamples: int64;
  x, y: integer;
  bucket : TBucket;
  ptr: TBucketArray;
begin
  if fcp.NumXForms <= 0 then exit;
  if FStop < 0 then FStop := 0;          // who asked to stop before the beginning has not to wait for the end

  FImageMaker.SetCP(FCP);
  FImageMaker.Init;

  InitBuffers;
  if FStop <> 0 then exit; // memory allocation error?

  CreateColorMap;
  Prepare;

  CreateCamera;
  if not FRenderOver then ClearBuckets;

  Operation(opSampling);

  StartTime := Now;
  RenderTime := Now;
  //////////////// <SetPixels>
  Randomize;

  NSamples := Round(sample_density * NrSlices * SampledSize / (oversample * oversample));
  FNumBatches := Round(nsamples / (fcp.nbatches * SUB_BATCH_SIZE));
  if FNumBatches = 0 then FNumBatches := 1;
  FMinBatches := Round(FNumBatches * FMinDensity / fcp.sample_density);
  if FMinBatches = 0 then FMinBatches := 1;

  ptr := TBucketArray(GetBucketsPtr);
  if (assigned(FCopyBuffer)) then begin
    for y := 0 to BucketHeight - 1 do
    for x := 0 to BucketWidth - 1 do
    begin
      FCopyBuffer(@bucket, x, y);
      ptr[y, x].red := bucket.red;
      ptr[y, x].green := bucket.green;
      ptr[y, x].blue := bucket.blue;
      ptr[y, x].count := bucket.count;
    end;

  end;
  FBatch := FNumBatches;

  fcp.actual_density := density;

  Progress(0);
  //////////////// </SetPixels>
  RenderTime := Now - RenderTime;

  if FStop <= 0 then begin
    if fcp.sample_density = fcp.actual_density then
      TimeTrace(TextByKey('common-trace-creating-simple'))
    else
      TimeTrace(Format(TextByKey('common-trace-creating-detailed'), [fcp.actual_density]));

    //Operation(opSampling);
    Develop;
  end;

end;

///////////////////////////////////////////////////////////////////////////////
//
//  { TRenderer }
//
///////////////////////////////////////////////////////////////////////////////

destructor TRenderer.Destroy;
begin
  if assigned(FRenderer) then
    FRenderer.Free;

  inherited;
end;

///////////////////////////////////////////////////////////////////////////////
function TRenderer.GetImage: TBitmap;
begin
  Result := nil;
  if assigned(FRenderer) then
    Result := FRenderer.GetImage;
end;

///////////////////////////////////////////////////////////////////////////////
procedure TRenderer.SetCP(CP: TControlPoint);
begin
  FCP := CP;
end;

///////////////////////////////////////////////////////////////////////////////
procedure TRenderer.ProcessBuffer(density: double);
begin
  if assigned(FRenderer) then
    FRenderer.Free;

  assert(Fmaxmem=0);
   if FNrThreads <= 1 then
    FRenderer := TRenderWorkerST.Create
   else begin
    FRenderer := TRenderWorkerMT.Create;
    FRenderer.NumThreads := FNrThreads;
   end;

  FRenderer.SetCP(FCP);
  FRenderer.OnProgress := FOnProgress;
  FRenderer.OnOperation := FOnOperation;
  FRenderer.CopyBufferCallback := FCopyBuffer;
  FRenderer.BufferPath := '';
  FRenderer.ProcessBuffer(density);
end;
procedure TRenderer.Render;
begin
  if assigned(FRenderer) then
    FRenderer.Free;

  assert(Fmaxmem=0);
    if FNrThreads <= 1 then
      FRenderer := TRenderWorkerST.Create

    else begin
      FRenderer := TRenderWorkerMT.Create;
      FRenderer.NumThreads := FNrThreads;
    end;

  FRenderer.SetCP(FCP);
  FRenderer.OnProgress := FOnProgress;
  FRenderer.OnOperation := FOnOperation;
  FRenderer.BufferPath := FBufferPath;
  FRenderer.Render;
end;

///////////////////////////////////////////////////////////////////////////////
procedure TRenderer.Stop;
begin
  if assigned(FRenderer) then
    FRenderer.Stop;
end;

procedure TRenderer.Hibernate(fileName: string);
begin
  FRenderer.Hibernate(fileName);
end;

function TRenderer.GetTransparentImage: TPngObject;
begin
  Result := FRenderer.GetTransparentImage;
end;

function TimeToString(t: TDateTime): string;
var
  n: integer;
begin
  n := Trunc(t);
  Result := '';
  if n > 0 then begin
    Result := Result + Format(' %d ' + TextByKey('common-days'), [n]);
    //if n <> 1 then Result := Result + 's';
  end;
  t := t * 24;
  n := Trunc(t) mod 24;
  if n > 0 then begin
    Result := Result + Format(' %d ' + TextByKey('common-hours'), [n]);
    //if n <> 1 then Result := Result + 's';
  end;
  t := t * 60;
  n := Trunc(t) mod 60;
  if n > 0 then begin
    Result := Result + Format(' %d ' + TextByKey('common-minutes'), [n]);
    //if n <> 1 then Result := Result + 's';
  end;
  t := t * 60;
  t := t - (Trunc(t) div 60) * 60;
  Result := Result + Format(' %.2f ' + TextByKey('common-seconds'), [t]);
end;
procedure TBaseRenderer.ShowBigStats;
var
  Stats: TBucketStats;
  TotalSamples: int64;

  Rbits, Gbits, Bbits, Abits: double;
begin
  if not assigned(strOutput) then exit;

  strOutput.Add('');
  if NrSlices = 1 then
    strOutput.Add(TextByKey('common-statistics-title-oneslice'))
  else
    strOutput.Add(TextByKey('common-statistics-title-multipleslices')); // not really useful :-\

  TotalSamples := int64(FNumBatches) * SUB_BATCH_SIZE; // * fcp.nbatches ?
  if TotalSamples <= 0 then begin
    //strOutput.Add('  Nothing to talk about!'); // normally shouldn't happen
    exit;
  end;
  strOutput.Add(Format('  ' + TextByKey('common-statistics-maxpossiblebits'), [8 + log2(TotalSamples)]));
  FImageMaker.GetBucketStats(Stats);
  with Stats do begin
    if MaxR > 0 then Rbits := log2(MaxR) else Rbits := 0;
    if MaxG > 0 then Gbits := log2(MaxG) else Gbits := 0;
    if MaxB > 0 then Bbits := log2(MaxB) else Bbits := 0;
    if MaxA > 0 then Abits := log2(MaxA) else Abits := 0;
    strOutput.Add(Format('  ' + TextByKey('common-statistics-maxred'), [Rbits]));
    strOutput.Add(Format('  ' + TextByKey('common-statistics-maxgreen'), [Gbits]));
    strOutput.Add(Format('  ' + TextByKey('common-statistics-maxblue'), [Bbits]));
    strOutput.Add(Format('  ' + TextByKey('common-statistics-maxcounter'), [Abits]));
    strOutput.Add(Format('  ' + TextByKey('common-statistics-pointhitratio'), [100.0*(TotalA/TotalSamples)]));
    if RenderTime > 0 then // hmm
      strOutput.Add(Format('  ' + TextByKey('common-statistics-averagespeed'), [TotalSamples / (RenderTime * 24 * 60 * 60)]));
    strOutput.Add('  ' + TextByKey('common-statistics-purerenderingtime') + TimeToString(RenderTime));
  end;
end;

procedure TBaseRenderer.ShowSmallStats;
var
  TotalSamples: int64;
begin
  if not assigned(strOutput) then exit;

  TotalSamples := int64(FNumBatches) * SUB_BATCH_SIZE; // * fcp.nbatches ?
  if RenderTime > 0 then // hmm
      strOutput.Add(Format('  ' + TextByKey('common-statistics-averagespeed'), [TotalSamples / (RenderTime * 24 * 60 * 60)]));
    strOutput.Add('  ' + TextByKey('common-statistics-purerenderingtime') + TimeToString(RenderTime));
end;


end.

