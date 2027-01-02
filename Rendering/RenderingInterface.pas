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
  FineTextures,
  NoiseReduction, FastRandom,
  LCLIntf, LCLType, WinCompat, Graphics, Classes, RenderingCommon,
  XForm, ControlPoint, ImageMaker, PngImage, Translation, ColorReactions, RenderStore, BackdropFilter, CounterPacker, SyncObjs;

///////////////////////////////////////////////////////////////////////////////
//
//  { TBaseRenderer }
//
///////////////////////////////////////////////////////////////////////////////

const
  opRendering: integer = 0;
  opSampling: integer = 1;

type
  TOnOutput = procedure(s: string) of object;
  TOnOperation = procedure(op: integer) of object;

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
    tint: TPackedTint;  // the colour of an image, if the flame has some
    z: double;
  end;

  // memory of one thread
  TPointWork = record
    placed: array of TPlacedPoint;
    order: array of integer;     // the points of each band together
    places, sorted: array of TFinePlace;      // the same, when nothing else is kept of them
    seed: uint64;
  end;

//const
  //SizeOfBucket: array[0..3] of byte = (32, 32, 32, 32);

function TimeToString(t: TDateTime): string;

type
  TBucketArea = record
    X, Y, Width, Height: integer;
    Buckets: TBucketArray;
  end;
  TBucketAreas = array of TBucketArea;

  TBaseRenderer = class
  private
    FOnProgress: TOnProgress;
    FOnOperation: TOnOperation;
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
    procedure SetPictureScale(value: double);
    procedure ReduceNoise(work: TBucketArray; const layers: TReactionLayers);
    procedure AllocateBuckets;
    procedure ClearBuckets;

  protected
    camX0, camX1, camY0, camY1, // camera bounds
    camW, camH,                 // camera sizes
    bws, bhs, cosa, sina, rcX, rcY: double;
    ppux, ppuy: extended;

    BucketWidth, BucketHeight: int64;
    SampledSize: int64;         // buckets of the whole picture without the margin: the number of points depends on them
    FWholeRows: integer;        // the picture may be calculated in slices: "Buckets" are the rows from FFirstRow
    FFirstRow: integer;
    FSliceRows: integer;        // rows of the picture in each slice; the last one begins earlier, if it would be shorter
    FFullHeight: integer;       // of the picture
    FMargin: integer;           // buckets around the picture, for the noise reduction
    FNoise: TNoiseSettings;
    FReserve: integer;
    FOnAllPoints: TNotifyEvent;
    FKeepBuckets, FKeepDepths, FBucketsReduced: boolean;

    sample_density: extended;
    oversample: integer;
    gutter_width: Integer;
    max_gutter_width: Integer;

    FCP: TControlPoint;
    FStop: integer;//boolean;
    FSaveOnStop, FHibernated: boolean;
    FKeepWhole: boolean;
    FDisk: TDiskMemory;         // counters of all the slices, if they are needed later
    FStored: TRowPlanes;        // those in it
    FPartial: TPartialRender;   // where the render was left
    FPartialFile, FFlameText, FRawFile: string;
    FTinted: boolean;             // the points have colours of images too
    FTintWhite: double;
    FSaveRaw, FRawSaved: boolean;
    FAsItIs: boolean;           // no more points
    FAllPoints: boolean;
    FFixedMargin: integer;      // that of the file, or -1
    FNoStore: boolean;          // there was no room
    // what can be changed while it calculates, until the first pixel is made
    FChanges: TCriticalSection;
    FDevelopBegun, FNoiseChanged: boolean;
    FNewNoise: TNoiseSettings;
    FNewTransparency: integer;  // -1: as it was
    FExtra: TStringList;
    FSaveEvery: integer;
    FLastSave: QWord;
    FHasWindow: boolean;        // the counters of the current slice have some points
    FPaused: boolean;

    FImageMaker: TImageMaker;

    ColorMap: TColorMapArray;

    FMaxMem: integer;
    FSlice, FNumSlices: integer;
    FCompatibility: integer;
    FNumThreads: integer;
    FNumBatches: integer;//int64;
    FBatch: integer;
    FWantBatches: integer;      // for the wanted quality
    FFirstBatch: integer;       // those before it are in the counters already
    FThreadPriority: TThreadPriority;

    FMinDensity: double;
    FMinBatches: integer;
    FRenderOver: boolean;

    FDoExportBuffer: boolean;

    StartTime, RenderTime, PauseTime: TDateTime;

    procedure Progress(value: double);
    procedure Operation(op: integer);

    procedure SetMinDensity(const q: double);

    procedure CreateColorMap; virtual;
    procedure CreateCamera;
    procedure Prepare; virtual; abstract;
    procedure SetPixels; virtual; abstract;

    procedure CalcBufferSize; virtual;
    // memory for a slice of so many rows of the picture, bytes
    function MemoryFor(rows: integer): int64;
    procedure ChooseSlices;
    function SliceTop(i: integer): integer;
    procedure StartSlice(i: integer);
    procedure FinishSlice(i: integer);
    procedure DevelopStored;
    procedure MakeStore;
    procedure TakeWaiting;
    procedure TakeChanges;
    procedure SaveRawFile;
    procedure WritePartial(const fileName: string; complete: boolean);
    function GetCanChange: boolean;
    function GetStopAsked: boolean;
    function Planes: TRowPlanes;
    procedure UsePlanes(const p: TRowPlanes);
    procedure ForgetPlanes;
    procedure CountBatches;
    function SaveIsDue: boolean;
    procedure SavePartial;
    function SizeText: string;
    function InitBuffers: boolean;

    procedure Trace(const str: string);
    procedure TimeTrace(const str: string);
    procedure Develop(YOffset: integer = 0);
    procedure CalcMargin;
    procedure PrepareDepth;
    procedure AddDepth(x, y: integer; z, count: double); inline;
    procedure AddColor(bucket: PBucket; const p: TPlacedPoint); inline;
    // locks is nil if there is only one thread
    procedure AddPoints(const points: TPointsArray; var work: TPointWork; var chance: TRandomState; locks: PBandLocks);
    function HasDepths: boolean;
    function GetCanUpdate: boolean;
  public
    constructor Create; virtual;
    destructor Destroy; override;

    procedure DoDestroy;

    // Continues a render that was left half done: to be called before Render, after SetCP with the same flame.
    // The noise settings, and what is kept for later, are those of the file. The renderer frees it.
    procedure ResumeFrom(partial: TPartialRender);
    // The render ends, and what was calculated is written in PartialFile. Any thread can call it.
    procedure StopAndSave;
    // These can be called by any thread while it calculates; false if it is too late, or if there is no memory for it
    function ChangeNoise(const settings: TNoiseSettings): boolean;
    function ChangeTransparency(value: boolean): boolean;
    function KeepForRetouch: boolean;
    function ChangeSaveRaw(value: boolean): boolean;
    procedure ChangeExtra(const name, value: string);     // a line of Extra
    // for who wants to know it before: slices and memory (bytes) of a render with these settings
    procedure Foresee(out slices: integer; out memory: int64);

    procedure SetCP(CP: TControlPoint);
    procedure Render; virtual;
    function  GetImage: TBitmap; virtual;
    procedure GetImageAndDelete(target:tBitmap); virtual;
    function  GetTransparentImage: TPngObject;
    procedure UpdateImage(CP: TControlPoint);
    function LookAtBackdrop(const settings: TBackdrop): TBackdropLook;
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

    property OnProgress: TOnProgress
//      read FOnProgress
       write FOnProgress;
    property OnOperation: TOnOperation
       write FOnOperation;
    // MB that can be used; 0: what is free. With less than the picture needs it is calculated in slices.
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
    // the size of the picture that will be seen, if this one is larger: the lights and shadows are as long as in it
    property PictureScale: double
       write SetPictureScale;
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
    // never in slices: for who reads the counters, or calculates more points later
    property KeepWhole: boolean
       write FKeepWhole;
    property PartialFile: string        // see StopAndSave
        read FPartialFile
       write FPartialFile;
    property SaveEvery: integer         // seconds; 0: only when it is stopped
       write FSaveEvery;
    property FlameText: string          // written in it, with the lines of Extra, for who will open it
       write FFlameText;
    property Extra: TStringList
        read FExtra;
    // false if the settings can no longer be changed: slices, without room on the disk for their counters
    property CanUpdate: boolean
        read GetCanUpdate;
    // For the choice of the noise settings (see NoiseTuning). The buckets are counted in the whole picture, that begins
    // at FirstBucket; what is outside is empty
    function CopyArea(x, y, w, h: integer): TRowPlanes;
    // points that fall there, with their colour
    procedure AddToAreas(const points: TPointsArray; var work: TPointWork; var chance: TRandomState; const areas: TBucketAreas; lock: TCriticalSection);
    function FirstBucket: integer;
    property Gutter: integer read gutter_width;    // buckets before the first pixel, besides those
    // points that a bucket of middle density has
    function MiddlePoints: double;
    function PointsMade: double;
    // between the last point and the picture: the noise settings can still be chosen here. It is called only if the
    // counters are all there, in the memory or in a file
    property StopAsked: boolean
        read GetStopAsked;
    procedure Tell(const text: string);      // in the output of the render
    property OnAllPoints: TNotifyEvent
        write FOnAllPoints;
    property Flame: TControlPoint
        read FCP;
    property CanChange: boolean         // see ChangeNoise
        read GetCanChange;
    // All the counters are written there when they are ready, before the noise reduction. It is the same kind of file
    property RawFile: string
        read FRawFile
       write FRawFile;
    property SaveRaw: boolean
        read FSaveRaw
       write FSaveRaw;
    property RawSaved: boolean
        read FRawSaved;
    // The picture is made with the points of the file that is resumed, even if they are not all of them
    property AsItIs: boolean
       write FAsItIs;
    // the counters are no more as they were: the noise reduction worked on them, and they were not kept
    property Reduced: boolean
        read FBucketsReduced;
    // false if the picture was made with fewer points than were wanted
    property AllPoints: boolean
        read FAllPoints;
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
    FCP: TControlPoint;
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

    function GetImage: TBitmap;
    procedure GetImageAndDelete(target: TBitmap);
    function  GetTransparentImage: TPngObject;
    procedure Stop;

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
    property NrThreads: integer        // 0: those of the previews, in the options
      read FNrThreads
     write FNrThreads;
  end;

implementation

uses
  Math, SysUtils, Forms,
  RenderingImplementation,
  Binary, Global;

const
  NOTHING: single = NO_DEPTH;

///////////////////////////////////////////////////////////////////////////////
//
//  { TBaseRenderer }
//
///////////////////////////////////////////////////////////////////////////////
// Which layers have their own buckets: all those that can be seen, except the first, which is what the
// others leave of the total
procedure TBaseRenderer.PrepareLayers;
var
  i, n, counters, positions: integer;
  groups: TIntegerArray;
begin
  if FRenderOver then exit;    // more points on the same ones
  FLayers.Clear;
  for i := 0 to High(FLayerOf) do FLayerOf[i] := -1;
  fcp.LayersNeeded(FKeepLayers, counters, positions);
  if counters + positions = 0 then exit;
  if counters = 0 then begin
    // only the positions of all the points
    SetLength(FLayers.Index, 1, BucketHeight, BucketWidth);
    exit;
  end;
  groups := fcp.ReactionLayers(FLayerOf);
  n := counters + 1;
  for i := 0 to High(FLayerOf) do
    if FLayerOf[i] >= 0 then dec(FLayerOf[i]);
  FLayers.Rest := groups[0];
  SetLength(FLayers.Groups, n - 1);
  for i := 1 to n - 1 do FLayers.Groups[i - 1] := groups[i];
  SetLength(FLayers.Buckets, n - 1);
  for i := 0 to n - 2 do SetLength(FLayers.Buckets[i], BucketHeight, BucketWidth);
  SetLength(FLayers.Index, positions);
  for i := 0 to positions - 1 do SetLength(FLayers.Index[i], BucketHeight, BucketWidth);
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

procedure TBaseRenderer.AddColor(bucket: PBucket; const p: TPlacedPoint);
var
  color: PColorMapColor;
  rest: double;
begin
  color := @ColorMap[p.color];
  if FTinted and (p.tint.share > 0) then begin
    rest := 1 - p.tint.share / 255;
    bucket.Red := bucket.Red + color.Red * rest + p.tint.r * FTintWhite;
    bucket.Green := bucket.Green + color.Green * rest + p.tint.g * FTintWhite;
    bucket.Blue := bucket.Blue + color.Blue * rest + p.tint.b * FTintWhite;
  end
  else begin
    bucket.Red := bucket.Red + color.Red;
    bucket.Green := bucket.Green + color.Green;
    bucket.Blue := bucket.Blue + color.Blue;
  end;
  bucket.Count := bucket.Count + 1;
end;

procedure TBaseRenderer.AddPoints(const points: TPointsArray; var work: TPointWork; var chance: TRandomState; locks: PBandLocks);
const
  AHEAD = 12;
var
  first: array[0..BANDS] of integer;
  i, n, band, turn, start, row: integer;
  px, py: double;
  rotated, deep, layered, tinted: boolean;

  procedure AddToLayer(const p: TPlacedPoint);
  var
    all: integer;
  begin
    all := High(FLayers.Index);
    if all >= 0 then FLayers.Index[all][p.y][p.x] := FLayers.Index[all][p.y][p.x] + p.color / 255;
    if p.layer < 0 then exit;
    if all >= 0 then FLayers.Index[p.layer][p.y][p.x] := FLayers.Index[p.layer][p.y][p.x] + p.color / 255;
    AddColor(@FLayers.Buckets[p.layer][p.y][p.x], p);
  end;

  procedure Add(const p: TPlacedPoint); inline;
  var
    bucket: PBucket;
  begin
    bucket := @Buckets[p.y][p.x];
    AddColor(bucket, p);
    if deep then AddDepth(p.x, p.y, p.z, bucket.Count);
    if layered then AddToLayer(p);
  end;

  // many at a time, see FineTextures
  procedure AddMany;
  var
    view: array[0..8] of double;
    colors: array[0..255, 0..3] of double;
    ends: TFineEnds;
    i, n, turn, band, start, from: integer;
  begin
    if Length(work.places) < Length(points) then begin
      SetLength(work.places, Length(points));
      SetLength(work.sorted, Length(points));
      work.seed := uint64(chance.Below(MaxInt)) shl 32 or uint64(chance.Below(MaxInt)) or 1;
    end;
    view[0] := 1; view[1] := 0; view[2] := -camX0; view[3] := -camY0;
    if rotated then begin
      view[0] := cosa; view[1] := sina; view[2] := rcX; view[3] := rcY;
    end;
    view[4] := camW; view[5] := camH; view[6] := bws; view[7] := bhs; view[8] := BucketHeight;
    for i := 0 to 255 do begin
      colors[i, 0] := ColorMap[i].Red;
      colors[i, 1] := ColorMap[i].Green;
      colors[i, 2] := ColorMap[i].Blue;
      colors[i, 3] := 1;
    end;
    n := FinePlaces(@points[0], Length(points), @view[0], FFirstRow, BucketHeight, @work.seed, @work.places[0]);
    if locks = nil then begin
      FineAdd(@Buckets[0], @work.places[0], n, n, @colors[0, 0]);
      exit;
    end;
    FineSort(@work.places[0], n, @work.sorted[0], @ends[0]);
    start := chance.Below(BANDS);
    for turn := 0 to BANDS - 1 do begin
      band := (start + turn) mod BANDS;
      if band = 0 then from := 0 else from := ends[band - 1];
      if from = ends[band] then continue;
      EnterCriticalSection(locks[band]);
      try
        FineAdd(@Buckets[0], @work.sorted[from], ends[band] - from, n - from, @colors[0, 0]);
      finally
        LeaveCriticalSection(locks[band]);
      end;
    end;
  end;

begin
  rotated := FCP.FAngle <> 0;
  deep := FDepthScale > 0;
  layered := FLayers.Used;
  tinted := FTinted;
  if FineTexturesWork and not tinted and not deep and not layered then begin
    AddMany;
    exit;
  end;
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
      row := Round(bhs * py) - FFirstRow;
      if (row < 0) or (row >= BucketHeight) then continue;      // of another slice
      work.placed[n].y := row;
      // some plugins bring the colour out of its range
      if not (c > 0) then work.placed[n].color := 0
      else if c >= 1 then work.placed[n].color := 255
      else work.placed[n].color := Round(c * 255);
      if deep then work.placed[n].z := z;
      if layered then work.placed[n].layer := FLayerOf[g];
      if tinted then work.placed[n].tint := tint;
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
constructor TBaseRenderer.Create;
begin
  inherited Create;

  FNumSlices := 1;
  FSlice := 0;
  FStop := 0; // False;
  FThreadPriority := tpNormal;
  FNoise := DefaultNoise;

  FImageMaker := TImageMaker.Create;
  FExtra := TStringList.Create;
  FChanges := TCriticalSection.Create;
  FFixedMargin := -1;
  FNewTransparency := -1;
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

    ForgetPlanes;
    FStored := Planes;
    FreeAndNil(FDisk);
    FreeAndNil(FPartial);
    FExtra.Free;
    FChanges.Free;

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
  FCP.gamma_threshold := cp.gamma_threshold;
  FCP.reactions := cp.reactions;
  FCP.backdrop := cp.backdrop;

  if not CanUpdate then exit;
  FImageMaker.SetCP(FCP);
  FImageMaker.Init;

  if FDisk <> nil then DevelopStored
  else if FNumSlices = 1 then Develop;
  FImageMaker.Finish;
end;

procedure TBaseRenderer.SetPictureScale(value: double);
begin
  FImageMaker.PictureScale := value;
end;

function TBaseRenderer.LookAtBackdrop(const settings: TBackdrop): TBackdropLook;
begin
  Result := FImageMaker.LookAtBackdrop(settings);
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
  FTinted := fcp.UsesPictures;
  FTintWhite := fcp.white_level / 256;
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
  bhs := (FWholeRows - 0.5) * Ysize;

  if FCP.FAngle <> 0 then
  begin
    cosa := cos(FCP.FAngle);
    sina := sin(FCP.FAngle);
    rcX := FCP.Center[0]*(1 - cosa) - FCP.Center[1]*sina - camX0;
    rcY := FCP.Center[1]*(1 - cosa) + FCP.Center[0]*sina - camY0;
  end;
end;

///////////////////////////////////////////////////////////////////////////////
///////////////////////////////////////////////////////////////////////////////
procedure TBaseRenderer.CalcBufferSize;
begin
  oversample := fcp.spatial_oversample;
  max_gutter_width := (MAX_FILTER_WIDTH - oversample) div 2;
  gutter_width := (FImageMaker.GetFilterSize - oversample) div 2;
  BucketWidth := oversample * fcp.Width + 2 * max_gutter_width;
  FWholeRows := oversample * FFullHeight + 2 * max_gutter_width;
  CalcMargin;
  SampledSize := BucketWidth * FWholeRows;
  inc(BucketWidth, 2 * FMargin);
  inc(FWholeRows, 2 * FMargin);
end;

///////////////////////////////////////////////////////////////////////////////
function TBaseRenderer.MemoryFor(rows: integer): int64;
var
  counters, positions: integer;
  buckets, pixels, own, work: int64;
begin
  buckets := (int64(oversample) * rows + 2 * max_gutter_width + 2 * FMargin) * BucketWidth;
  pixels := buckets div Sqr(oversample);
  fcp.LayersNeeded(FKeepLayers, counters, positions);
  own := (1 + counters) * SizeOf(TBucket) + positions * SizeOf(double);
  if FKeepDepths or FNoise.InDepth then inc(own, SizeOf(single));
  // what the noise reduction needs besides them: copies, tables, positions as colours
  work := 0;
  if FNoise.OnBuckets then begin
    inc(work, 16 + positions * SizeOf(TBucket));
    if FKeepBuckets then inc(work, own);
    if FNoise.Layered then inc(work, 2 * (own + positions * SizeOf(TBucket)));
  end;
  Result := buckets * (own + work);
  // it works on a piece of the picture at a time
  if (FNoise.Method = nmStatistical) or FNoise.Layered then inc(Result, Min(pixels, 2000000) * 140);
  if FNoise.InDepth then inc(Result, pixels * 48);
  if FNoise.Local then inc(Result, pixels * 12);
  if FNoise.Layered then inc(Result, pixels * 28);
  if FNoise.OnPixels then inc(Result, pixels * 64);
end;

// The whole picture if there is memory for it. Otherwise slices: each one needs the calculation of all the points,
// but the disk used as memory would be far slower.
procedure TBaseRenderer.ChooseSlices;
const
  LEAST = 8;
var
  room: int64;
  low, high, middle: integer;
begin
  if FPartial <> nil then begin
    FNumSlices := Max(1, FPartial.Int('slices'));
    FSliceRows := EnsureRange(FPartial.Int('slice-rows'), 1, FFullHeight);
    if FNumSlices > 1 then exit;         // as it was begun
  end;
  FNumSlices := 1;
  FSliceRows := FFullHeight;
  if FKeepWhole or FRenderOver then exit;
  // pixels: those that are shown, the new ones and the bitmap
  if FMaxMem > 0 then room := int64(FMaxMem) shl 20
  else begin
    room := UsableMemory;
    if room = 0 then exit;               // not known
    room := room - Max(room div 10, 64 shl 20);
  end;
  dec(room, int64(12) * fcp.Width * FFullHeight);
  if MemoryFor(FFullHeight) <= room then exit;
  low := Min(LEAST, FFullHeight);
  high := FFullHeight;
  while low < high do begin
    middle := (low + high + 1) div 2;
    if MemoryFor(middle) <= room then low := middle else high := middle - 1;
  end;
  FNumSlices := (FFullHeight + low - 1) div low;
  FSliceRows := (FFullHeight + FNumSlices - 1) div FNumSlices;
end;

procedure TBaseRenderer.Foresee(out slices: integer; out memory: int64);
begin
  FImageMaker.SetCP(FCP);
  FImageMaker.CreateFilter;
  FFullHeight := fcp.Height;
  CalcBufferSize;
  ChooseSlices;
  slices := FNumSlices;
  memory := MemoryFor(FFullHeight) + int64(12) * fcp.Width * FFullHeight;
end;

function TBaseRenderer.SliceTop(i: integer): integer;
begin
  Result := Min(i * FSliceRows, FFullHeight - FSliceRows);
end;

// Someone will change the settings later, or wants the counters: those of all the slices are needed then
procedure TBaseRenderer.MakeStore;
var
  p: TRowPlanes;
  space: int64;
  i: integer;
begin
  if (FDisk <> nil) or FNoStore or FDevelopBegun then exit;
  p := Planes;
  space := 0;
  for i := 0 to p.Count - 1 do inc(space, FWholeRows * TDiskMemory.RowSpace(BucketWidth, p.ItemSize(i)));
  try
    FDisk := TDiskMemory.Create(space);
    FStored := NewPlanes(p, FWholeRows, BucketWidth, FDisk);
    TimeTrace(Format(TextByKey('common-trace-ondisk'), [space div 1048576]));
  except
    on E: Exception do begin
      FreeAndNil(FDisk);
      FNoStore := true;
      TimeTrace(E.Message);
      TimeTrace(TextByKey('common-trace-noretouch'));
    end;
  end;
end;

function TBaseRenderer.InitBuffers: boolean;
var
  ready: boolean;
begin
  Result := true;
  CalcBufferSize;
  if FRenderOver and (Buckets <> nil) then exit;
  FImageMaker.SetBucketData(nil, 0, 0, 64, 0);
  ForgetPlanes;
  FStored := Planes;
  FreeAndNil(FDisk);
  TrimWorkingSet;
  ChooseSlices;
  repeat
    if FNumSlices > 1 then TimeTrace(Format(TextByKey('common-trace-slices'), [MemoryFor(FFullHeight) div 1048576, FNumSlices]));
    TimeTrace(Format(TextByKey('common-trace-allocating'), [MemoryFor(FSliceRows) / 1048576]));
    BucketHeight := oversample * FSliceRows + 2 * max_gutter_width + 2 * FMargin;
    ready := true;
    try
      AllocateBuckets;
    except
      on EOutOfMemory do begin
        // less than it seemed
        ForgetPlanes;
        if FKeepWhole or (FPartial <> nil) or (FSliceRows <= 8) then begin
          TimeTrace(TextByKey('common-trace-notenoughmemory'));
          FStop := 1;
          TrimWorkingSet;
          exit(false);
        end;
        ready := false;
        FNumSlices := (FFullHeight + FSliceRows div 2 - 1) div (FSliceRows div 2);
        FSliceRows := (FFullHeight + FNumSlices - 1) div FNumSlices;
      end;
    end;
  until ready;

  if FNumSlices > 1 then begin
    FNoStore := false;
    if FKeepBuckets or FKeepDepths or FKeepLayers or FSaveRaw or Assigned(FOnAllPoints) then MakeStore;
  end;

  // share the buffer with imagemaker
  FImageMaker.SetBucketData(Pointer(Buckets), BucketWidth, BucketHeight, 64, FMargin);
end;

function TBaseRenderer.GetCanUpdate: boolean;
begin
  Result := (FNumSlices = 1) or (FDisk <> nil);
end;

function TBaseRenderer.GetCanChange: boolean;
begin
  Result := not FDevelopBegun;
end;

// from now on the settings are those of the picture
procedure TBaseRenderer.TakeChanges;
begin
  FChanges.Enter;
  try
    FDevelopBegun := true;
    TakeWaiting;
  finally
    FChanges.Leave;
  end;
end;

// what was chosen up to now; it can still be changed
procedure TBaseRenderer.TakeWaiting;
begin
  FChanges.Enter;
  try
    if FNoiseChanged then FNoise := FNewNoise;
    FNoiseChanged := false;
    if FNewTransparency >= 0 then FCP.Transparency := FNewTransparency > 0;
    FNewTransparency := -1;
  finally
    FChanges.Leave;
  end;
end;

function TBaseRenderer.ChangeNoise(const settings: TNoiseSettings): boolean;
var
  need: int64;
  size: int64;
begin
  size := BucketWidth * BucketHeight;
  need := 0;
  if settings.OnBuckets then inc(need, size * (16 + SizeOf(TBucket) * Ord(FKeepBuckets)));
  if settings.Layered then inc(need, size * 2 * SizeOf(TBucket));
  if settings.OnPixels then inc(need, size div Max(1, Sqr(oversample)) * 64);
  if settings.InDepth then inc(need, size div Max(1, Sqr(oversample)) * 48);
  if (need > 0) and (UsableMemory > 0) and (need > UsableMemory) then exit(false);
  FChanges.Enter;
  try
    Result := not FDevelopBegun;
    if not Result then exit;
    FNewNoise := settings;
    FNoiseChanged := true;
  finally
    FChanges.Leave;
  end;
end;

function TBaseRenderer.GetStopAsked: boolean;
begin
  Result := FStop > 0;
end;

procedure TBaseRenderer.Tell(const text: string);
begin
  TimeTrace(text);
end;

function TBaseRenderer.ChangeTransparency(value: boolean): boolean;
begin
  FChanges.Enter;
  try
    Result := not FDevelopBegun;
    if Result then FNewTransparency := Ord(value);
  finally
    FChanges.Leave;
  end;
end;

function TBaseRenderer.KeepForRetouch: boolean;
begin
  FChanges.Enter;
  try
    Result := not FDevelopBegun;
    if Result then FKeepBuckets := true;
  finally
    FChanges.Leave;
  end;
end;

procedure TBaseRenderer.ChangeExtra(const name, value: string);
begin
  FChanges.Enter;
  try
    FExtra.Values[name] := value;
  finally
    FChanges.Leave;
  end;
end;

function TBaseRenderer.ChangeSaveRaw(value: boolean): boolean;
begin
  FChanges.Enter;
  try
    Result := not FDevelopBegun;
    if Result then FSaveRaw := value;
  finally
    FChanges.Leave;
  end;
end;

function TBaseRenderer.Planes: TRowPlanes;
begin
  Result.Buckets := Buckets;
  Result.Depths := Depths;
  Result.Layers := FLayers;
end;

procedure TBaseRenderer.UsePlanes(const p: TRowPlanes);
begin
  Buckets := p.Buckets;
  Depths := p.Depths;
  FLayers := p.Layers;
  FDepthGuide := NoDepths;
  FBucketsReduced := false;
end;

procedure TBaseRenderer.ForgetPlanes;
begin
  Buckets := nil;
  Depths := nil;
  FLayers.Clear;
  FDepthGuide := NoDepths;
end;

procedure TBaseRenderer.CalcMargin;
begin
  if FFixedMargin >= 0 then FMargin := FFixedMargin
  else FMargin := Max(FNoise.Margin(oversample), FReserve * oversample);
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
  FDepthGuide.Groups := n;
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
  small.KeepWhole := true;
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

function TBaseRenderer.MiddlePoints: double;
var
  points: double;
begin
  if FMiddle = 0 then FMiddle := MiddleDensity;
  points := sample_density;
  if fcp.actual_density > 0 then points := points * fcp.actual_density / fcp.sample_density;
  Result := FMiddle * points * SampledSize / (1.0 * Sqr(oversample * oversample) * fcp.Width * FFullHeight);
end;

function TBaseRenderer.PointsMade: double;
begin
  Result := 1.0 * FBatch * SUB_BATCH_SIZE;
end;

function TBaseRenderer.FirstBucket: integer;
begin
  Result := FMargin;
end;

function TBaseRenderer.CopyArea(x, y, w, h: integer): TRowPlanes;
var
  source: TRowPlanes;
  row, first, count: integer;
begin
  if FDisk <> nil then source := FStored else source := Planes;
  Result.Buckets := nil;
  Result.Depths := nil;
  Result.Layers.Clear;
  SetLength(Result.Buckets, h, w);
  if source.Depths <> nil then SetLength(Result.Depths, h, w);
  first := Max(0, x);
  count := Min(x + w, BucketWidth) - first;
  for row := 0 to h - 1 do begin
    if Result.Depths <> nil then FillDWord(Result.Depths[row][0], w, PLongWord(@NOTHING)^);
    if (count <= 0) or (y + row < 0) or (y + row > High(source.Buckets)) then continue;
    Move(source.Buckets[y + row][first], Result.Buckets[row][first - x], count * SizeOf(TBucket));
    if Result.Depths <> nil then Move(source.Depths[y + row][first], Result.Depths[row][first - x], count * SizeOf(single));
  end;
end;

procedure TBaseRenderer.AddToAreas(const points: TPointsArray; var work: TPointWork; var chance: TRandomState; const areas: TBucketAreas; lock: TCriticalSection);
var
  i, n, a, column, row: integer;
  px, py: double;
begin
  if Length(work.placed) < Length(points) * Length(areas) then SetLength(work.placed, Length(points) * Length(areas));
  n := 0;
  for i := 0 to High(points) do
    with points[i] do begin
      if FCP.FAngle <> 0 then begin
        px := x * cosa + y * sina + rcX;
        py := y * cosa - x * sina + rcY;
      end else begin
        px := x - camX0;
        py := y - camY0;
      end;
      if not ((px >= 0) and (px <= camW) and (py >= 0) and (py <= camH)) then continue;
      if (o < 1) and (chance.Real >= o) then continue;
      column := Round(bws * px);
      row := Round(bhs * py);
      for a := 0 to High(areas) do
        if (column >= areas[a].X) and (row >= areas[a].Y) and (column < areas[a].X + areas[a].Width) and (row < areas[a].Y + areas[a].Height) then begin
          work.placed[n].x := column - areas[a].X;
          work.placed[n].y := row - areas[a].Y;
          work.placed[n].layer := a;
          if FTinted then work.placed[n].tint := tint;
          if not (c > 0) then work.placed[n].color := 0
          else if c >= 1 then work.placed[n].color := 255
          else work.placed[n].color := Round(c * 255);
          inc(n);
        end;
    end;
  if n = 0 then exit;
  lock.Enter;
  try
    for i := 0 to n - 1 do
      with work.placed[i] do AddColor(@areas[layer].Buckets[y][x], work.placed[i]);
  finally
    lock.Leave;
  end;
end;

// Distance and density of each place, if the noise reduction needs them
procedure TBaseRenderer.PrepareGuide;
var
  density, shapes: TDepthArray;
begin
  FDepthGuide.Zone := nil;
  FDepthGuide.FirstRow := (FFirstRow - FMargin) div oversample;
  FDepthGuide.Gutter := FMargin + gutter_width;
  if FNoise.InDepth and (FDepthGuide.Mean = nil) then begin
    density := FDepthGuide.Density;
    shapes := FDepthGuide.Shapes;
    FDepthGuide := BuildDepths(Buckets, Depths, oversample);
    FDepthGuide.Cell := oversample;
    FDepthGuide.Density := density;
    FDepthGuide.Shapes := shapes;
    FDepthGuide.FirstRow := (FFirstRow - FMargin) div oversample;
  FDepthGuide.Gutter := FMargin + gutter_width;
  end;
  if FNoise.Local and FNoise.Zone.Used then begin
    FDepthGuide.Cell := oversample;
    FDepthGuide.SetZone(FNoise.Zone, FNoise.Rest, (BucketWidth + oversample - 1) div oversample, (BucketHeight + oversample - 1) div oversample,
      -(FMargin div oversample), (FFirstRow - FMargin) div oversample, fcp.Width, FFullHeight);
  end;
  if not FNoise.ByDensity then exit;
  FDepthGuide.Cell := oversample;
  if FDepthGuide.Density = nil then FDepthGuide.Density := BuildDensity(Buckets, oversample, MiddlePoints);
  if FNoise.Layered and (FDepthGuide.Shapes = nil) then FDepthGuide.Shapes := BuildShapes(Buckets, oversample);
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
  if fcp.ReactionMemory = 0 then layers.Clear;    // kept for later
  TakeChanges;
  if FNoise.Active then TimeTrace(TextByKey('common-trace-reducingnoise'));
  FNoise.Fit(FMargin div oversample);    // changed after the points were made
  PrepareGuide;
  if FNoise.OnBuckets and not FBucketsReduced then begin
    if FKeepBuckets or (FDisk <> nil) then begin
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
    if fcp.ReactionMemory = 0 then layers.Clear;
  end;
  FImageMaker.SetBucketData(work, BucketWidth, BucketHeight, 64, FMargin);
  FImageMaker.Reduced := FBucketsReduced or (work <> Buckets);
  FImageMaker.Layers := layers;
  FImageMaker.Noise := FNoise;
  FImageMaker.Depths := FDepthGuide;
  FImageMaker.Threads := FNumThreads;
  FImageMaker.OnProgress := FOnProgress;
  FImageMaker.CreateImage(YOffset);
  if work <> Buckets then FImageMaker.SetBucketData(Pointer(Buckets), BucketWidth, BucketHeight, 64, FMargin);
  layers.Clear;
  FImageMaker.Layers := layers;    // nobody else keeps them
end;

///////////////////////////////////////////////////////////////////////////////
procedure TBaseRenderer.CountBatches;
begin
  FWantBatches := Max(1, Round(sample_density * SampledSize / (oversample * oversample) / (fcp.nbatches * SUB_BATCH_SIZE)));
  FNumBatches := FWantBatches;
  FMinBatches := Max(1, Round(FNumBatches * FMinDensity / fcp.sample_density));
  FFirstBatch := Min(FFirstBatch, FNumBatches);
  FBatch := FFirstBatch;
  if FAsItIs then FNumBatches := FFirstBatch;
  FHasWindow := true;
end;

// The counters of a slice: empty, or as they were left
procedure TBaseRenderer.StartSlice(i: integer);
begin
  FSlice := i;
  FFirstRow := oversample * SliceTop(i);
  FFirstBatch := 0;
  FHasWindow := false;
  FBucketsReduced := false;
  if FRenderOver then exit;
  fcp.actual_density := 0;
  if FPartial <> nil then begin
    FDepthGuide := NoDepths;
    if FPartial.Has(psWindow) and (FPartial.Int('slice') = i) then begin
      FPartial.ReadRows(psWindow, Planes, 0, BucketHeight, BucketWidth, FNumThreads);
      FFirstBatch := FPartial.Int('batch');
      FPartial.Forget(psWindow);
    end
    else if FPartial.Has(psRest) then begin
      FPartial.ReadRows(psRest, Planes, FFirstRow, FWholeRows, BucketWidth, FNumThreads);
      FFirstBatch := FPartial.Int('rest-batch');
    end
    else ClearBuckets;
    // the file is open as long as there is something to read in it
    if not FPartial.Has(psRest) or (i = FNumSlices - 1) then FreeAndNil(FPartial);
  end
  else ClearBuckets;
end;

procedure TBaseRenderer.FinishSlice(i: integer);
begin
  if FKeepBuckets or FSaveRaw or Assigned(FOnAllPoints) then MakeStore;      // it may have been asked in the meantime
  if FDisk <> nil then begin
    CopyRows(Planes, FStored, FFirstRow, BucketWidth);
    exit;
  end;
  if FNumSlices > 1 then TimeTrace(TextByKey('common-trace-creating-simple'));
  fcp.height := FSliceRows;
  try
    Develop(SliceTop(i));
  finally
    fcp.height := FFullHeight;
  end;
end;

procedure TBaseRenderer.DevelopStored;
var
  i: integer;
begin
  try
    fcp.height := FSliceRows;
    for i := 0 to FNumSlices - 1 do begin
      FFirstRow := oversample * SliceTop(i);
      UsePlanes(FStored.Part(FFirstRow, BucketHeight));
      Develop(SliceTop(i));
    end;
  finally
    fcp.height := FFullHeight;
  end;
end;

procedure TBaseRenderer.Render;
var
  i, first: integer;
  whole: boolean;
  colors, alpha, rules: TByteRows;
begin
  if fcp.NumXForms <= 0 then
  begin
    exit;
  end;
  if FStop < 0 then FStop := 0;          // who asked to stop before the beginning has not to wait for the end
  FHibernated := false;
  FDevelopBegun := false;
  FFullHeight := fcp.Height;

  FImageMaker.SetCP(FCP);
  FImageMaker.Init;

  if FPartial = nil then begin
    PrepareDepth;
    if not FRenderOver then FMiddle := 0;
  end;
  if not InitBuffers then exit;

  CreateColorMap;
  Prepare;
  CreateCamera;
  first := 0;
  if FPartial <> nil then begin
    if FPartial['size'] <> SizeText then raise EPartialRender.Create(TextByKey('partial-other'));
    first := EnsureRange(FPartial.Int('slice'), 0, FNumSlices);
    if (FNumSlices > 1) and (FPartial.Int('slices') = 1) and FPartial.Has(psWindow) then FPartial.UseAsRest(psWindow, FPartial.Int('batch'));
    if FPartial.Has(psPixels) then begin
      FImageMaker.Ruled := FPartial.Int('rules') = 1;
      FImageMaker.PixelRows(false, colors, alpha, rules);
      FPartial.ReadPixels(colors, alpha, rules, fcp.Width);
      FImageMaker.ShowPixels;         // they are saved again, if it is stopped before the next slice is ready
      TakeChanges;         // the slices that are ready have the settings they had
    end;
    if FPartial.Has(psStore) then begin
      MakeStore;
      if FDisk = nil then raise EPartialRender.Create(TextByKey('common-trace-noretouch'));
      FPartial.ReadRows(psStore, FStored, 0, FWholeRows, BucketWidth, FNumThreads);
    end;
  end
  // the slices must agree
  else if (FNumSlices > 1) and FNoise.ByDensity then FMiddle := MiddleDensity;

  Operation(opRendering);

  StartTime := Now;
  RenderTime := Now;
  FLastSave := GetTickCount64;
  whole := true;
  for i := first to FNumSlices - 1 do begin
    if (FStop = 0) or (i = first) then StartSlice(i)
    else begin
      FSlice := i;
      FHasWindow := false;
      whole := false;
      break;
    end;
    SetPixels;
    if FStop > 0 then begin
      whole := FBatch >= FWantBatches;
      if not whole then break;
    end;
    if FNumSlices > 1 then FinishSlice(i);
  end;
  RenderTime := Now - RenderTime;

  if FSaveOnStop then begin
    if whole then FStop := 0              // it was the last moment: there is nothing left to do later
    else begin
      SavePartial;
      FHibernated := true;
    end;
  end;
  FreeAndNil(FPartial);
  FAllPoints := whole and (FStop = 0) and not (FAsItIs and (FBatch < FWantBatches));

  // the counters are still all there
  if (FStop <= 0) and Assigned(FOnAllPoints) and ((FNumSlices = 1) or (FDisk <> nil)) then begin
    TakeWaiting;
    FOnAllPoints(self);
    if FSaveOnStop then FStop := 0;        // nothing was left to calculate
  end;
  if (FStop <= 0) and FSaveRaw then SaveRawFile;

  if FStop <= 0 then begin
    if fcp.sample_density = fcp.actual_density then
      TimeTrace(TextByKey('common-trace-creating-simple'))
    else
      TimeTrace(Format(TextByKey('common-trace-creating-detailed'), [fcp.actual_density]));

    Operation(opSampling);
    if FDisk <> nil then DevelopStored
    else if FNumSlices = 1 then Develop;
    FImageMaker.Finish;
    if FSaveOnStop then FStop := 0;
  end;
end;

///////////////////////////////////////////////////////////////////////////////
//  Renders left half done
///////////////////////////////////////////////////////////////////////////////

procedure TBaseRenderer.StopAndSave;
begin
  FSaveOnStop := true;
  FStop := 1;
end;

function TBaseRenderer.SaveIsDue: boolean;
begin
  Result := (FSaveEvery > 0) and (FPartialFile <> '') and (GetTickCount64 - FLastSave >= QWord(FSaveEvery) * 1000);
end;

// what must be the same when the render is resumed
function TBaseRenderer.SizeText: string;
begin
  Result := Format('%dx%d %d %d %s', [fcp.Width, FFullHeight, BucketWidth, FWholeRows, Planes.Text]);
end;

procedure TBaseRenderer.SavePartial;
begin
  if FPartialFile = '' then raise EPartialRender.Create('no file for the partial render');
  TimeTrace(Format(TextByKey('common-trace-saving-partial'), [FPartialFile]));
  WritePartial(FPartialFile, false);
  FLastSave := GetTickCount64;
end;

procedure TBaseRenderer.SaveRawFile;
begin
  if (FRawFile = '') or not ((FNumSlices = 1) or (FDisk <> nil)) then exit;
  TakeChanges;      // the file has the settings of the picture
  TimeTrace(Format(TextByKey('common-trace-saving-raw'), [FRawFile]));
  try
    WritePartial(FRawFile, true);
    FRawSaved := true;
  except
    // the picture is worth more
    on E: Exception do TimeTrace(E.Message);
  end;
end;

// "complete": no more points will be calculated. The file can hold fewer than were wanted, if it was interrupted
procedure TBaseRenderer.WritePartial(const fileName: string; complete: boolean);
var
  colors, alpha, rules: TByteRows;
  window: boolean;
  settings: TNoiseSettings;
  slice: integer;
  header: TStringList;
  writer: TPartialWriter;
  sizes: array[0..3] of int64;
  now_: TRowPlanes;
  rest, ruled: boolean;
  done: double;
begin
  slice := FSlice;
  window := FHasWindow;
  if complete and (FDisk <> nil) then begin
    slice := FNumSlices;
    window := false;
  end;
  now_ := Planes;
  rest := (FPartial <> nil) and FPartial.Has(psRest);
  FillChar(sizes, SizeOf(sizes), 0);
  ruled := false;
  if FDisk <> nil then sizes[Ord(psStore)] := FStored.RowSize(BucketWidth) * FWholeRows
  else if FNumSlices > 1 then begin
    // those of the slices that are ready
    if slice > 0 then sizes[Ord(psPixels)] := FImageMaker.PixelSize;
    ruled := (slice > 0) and FImageMaker.Ruled;
  end;
  if window then sizes[Ord(psWindow)] := now_.RowSize(BucketWidth) * BucketHeight;
  if rest then sizes[Ord(psRest)] := now_.RowSize(BucketWidth) * FWholeRows;

  header := TStringList.Create;
  writer := nil;
  try
    FChanges.Enter;
    try
      header.Assign(FExtra);
      settings := FNoise;
      if FNoiseChanged then settings := FNewNoise;
      if FNewTransparency >= 0 then header.Values['transparent'] := IntToStr(FNewTransparency)
      else if header.Values['transparent'] <> '' then header.Values['transparent'] := IntToStr(Ord(FCP.Transparency));
    finally
      FChanges.Leave;
    end;
    header.Values['size'] := SizeText;
    header.Values['rules'] := IntToStr(Ord(ruled));
    header.Values['slices'] := IntToStr(FNumSlices);
    header.Values['slice-rows'] := IntToStr(FSliceRows);
    header.Values['slice'] := IntToStr(slice);
    header.Values['batch'] := IntToStr(FBatch);
    if rest then header.Values['rest-batch'] := FPartial['rest-batch'];
    done := slice;
    if window then done := done + FBatch / FWantBatches;
    if rest then done := done + (FNumSlices - slice - Ord(window)) * FPartial.Int('rest-batch') / FWantBatches;
    header.Values['done'] := NumberToText(done / FNumSlices);
    header.Values['depth-middle'] := NumberToText(FDepthMiddle);
    header.Values['depth-scale'] := NumberToText(FDepthScale);
    header.Values['middle-density'] := NumberToText(FMiddle);
    header.Values['noise'] := NoiseToText(settings);
    header.Values['reserve'] := IntToStr(FReserve);
    header.Values['margin'] := IntToStr(FMargin);
    header.Values['keep'] := IntToStr(Ord(FKeepBuckets) + 2 * Ord(FKeepDepths) + 4 * Ord(FKeepLayers));
    writer := TPartialWriter.Create(fileName, FFlameText, header, sizes);
    if sizes[Ord(psPixels)] > 0 then begin
      FImageMaker.PixelRows(true, colors, alpha, rules);
      writer.WritePixels(colors, alpha, rules, fcp.Width);
    end;
    if FDisk <> nil then writer.WriteRows(psStore, FStored, BucketWidth, FNumThreads);
    if window then writer.WriteRows(psWindow, now_, BucketWidth, FNumThreads);
    if rest then FPartial.CopyTo(writer, psRest, now_, FWholeRows, BucketWidth);
    // it may be the file that is about to be replaced
    FreeAndNil(FPartial);
    writer.Finish;
    if rest then FPartial := TPartialRender.Create(fileName);
  finally
    writer.Free;
    header.Free;
  end;
end;

procedure TBaseRenderer.ResumeFrom(partial: TPartialRender);
var
  keep: integer;
begin
  // if it is refused, it still belongs to the caller
  if not NoiseFromText(partial['noise'], FNoise) then raise EPartialRender.Create(TextByKey('partial-other'));
  FreeAndNil(FPartial);
  FPartial := partial;
  FReserve := partial.Int('reserve');
  keep := partial.Int('keep');
  FKeepBuckets := FKeepBuckets or (keep and 1 <> 0);
  FKeepDepths := keep and 2 <> 0;
  FKeepLayers := keep and 4 <> 0;
  FDepthMiddle := partial.Number('depth-middle');
  FDepthScale := partial.Number('depth-scale');
  FMiddle := partial.Number('middle-density');
  // the noise settings can be others then, within it
  FFixedMargin := StrToIntDef(partial['margin'], Max(FNoise.Margin(FCP.spatial_oversample), FReserve * FCP.spatial_oversample));
  if not partial.Whole then exit;
  // everything is there: it is only read, in as many parts as the memory of this computer asks for
  if partial.Has(psStore) then partial.UseAsRest(psStore, partial.Int('batch'))
  else if partial.Has(psWindow) then partial.UseAsRest(psWindow, partial.Int('batch'));
  partial.Header.Values['slices'] := '1';
  partial.Header.Values['slice-rows'] := IntToStr(MaxInt);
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
procedure TRenderer.Render;
var
  backdrop: TBackdrop;
begin
  if assigned(FRenderer) then
    FRenderer.Free;

    if FNrThreads = 0 then FNrThreads := PreviewThreads;
    if FNrThreads <= 1 then
      FRenderer := TRenderWorkerST.Create

    else begin
      FRenderer := TRenderWorkerMT.Create;
      FRenderer.NumThreads := FNrThreads;
    end;

  FRenderer.SetCP(FCP);
  FRenderer.OnProgress := FOnProgress;
  FRenderer.OnOperation := FOnOperation;
  // these are the previews: as in the main view, without a background there is nothing to act on
  backdrop := FCP.backdrop;
  if ShowTransparency then FCP.backdrop := DefaultBackdrop;
  try
    FRenderer.Render;
  finally
    FCP.backdrop := backdrop;
  end;
end;

///////////////////////////////////////////////////////////////////////////////
procedure TRenderer.Stop;
begin
  if assigned(FRenderer) then
    FRenderer.Stop;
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

