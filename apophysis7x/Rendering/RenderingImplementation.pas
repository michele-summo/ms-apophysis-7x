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
unit RenderingImplementation;


interface

uses
  LCLIntf, LCLType, WinCompat, Classes, Forms, Graphics, Global,
  RenderingInterface, XForm, Math, Translation,
  Binary, RenderingCommon, ControlPoint, Sysutils,
  FastRandom, BucketFillerThread;

type
  TRenderWorkerST = class(TBaseRenderer)

  protected
    procedure Prepare; override;
    procedure SetPixels; override;

end;

type
  TRenderWorkerMT = class(TBaseRenderer)

  protected
    FStarted, FDone: longint;       // batches
    FLocks: TBandLocks;
    WorkingThreads: array of TBucketFillerThread;

    procedure Prepare; override;
    procedure SetPixels; override;
    procedure AddBatch(const points: TPointsArray; var work: TPointWork; var chance: TRandomState);

  public
    procedure Stop; override;
    procedure BreakRender; override;

    procedure Pause; override;
    procedure UnPause; override;

end;

type
  TRenderWorkerST_MM = class(TRenderWorkerST)
  protected
    procedure CalcBufferSize; override;
  public
    procedure Render; override;

end;

type
  TRenderWorkerMT_MM = class(TRenderWorkerMT)
  protected
    procedure CalcBufferSize; override;
  public
    procedure Render; override;
end;

// ----------------------------------------------------------------------------

implementation

////////////////////////////////////////////////////////////////////////////////
// PREPARE
////////////////////////////////////////////////////////////////////////////////
procedure TRenderWorkerST.Prepare;
begin
  fcp.Prepare;
end;
procedure TRenderWorkerMT.Prepare;
begin
  fcp.Prepare;
end;

////////////////////////////////////////////////////////////////////////////////
// SETPIXELS
////////////////////////////////////////////////////////////////////////////////
procedure TRenderWorkerST.SetPixels;
var
  i: integer;
  nsamples: int64;
  points: TPointsArray;
  work: TPointWork;
begin
  if FNumSlices > 1 then
    TimeTrace(Format(TextByKey('common-trace-rendering-multipleslices'), [FSlice + 1, FNumSlices]))
  else
    TimeTrace(TextByKey('common-trace-rendering-oneslice'));

  SetLength(points, SUB_BATCH_SIZE);
  NSamples := Round(sample_density * NrSlices * SampledSize / (oversample * oversample));
  FNumBatches := Round(nsamples / (fcp.nbatches * SUB_BATCH_SIZE));
  if FNumBatches = 0 then FNumBatches := 1;

  FMinBatches := Round(FNumBatches * FMinDensity / fcp.sample_density);
  if FMinBatches = 0 then FMinBatches := 1;

  for i := 0 to FNumBatches-1 do begin
    if FStop <> 0 then begin
      fcp.actual_density := fcp.actual_density + fcp.sample_density * i / FNumBatches;
      FNumBatches := i;
      exit;
    end;

    if ((i and $1F) = 0) then Progress(i / FNumBatches);
    while FPaused and (FStop = 0) do Sleep(50);

    fcp.IterateXYC(SUB_BATCH_SIZE, points);
    AddPoints(points, work, fcp.Chance, nil);
    Inc(FBatch);
  end;

  fcp.actual_density := fcp.actual_density + fcp.sample_density;

  Progress(1);
end;
procedure TRenderWorkerMT.SetPixels;
var
  i, running: integer;
  nSamples: Int64;
  shown: QWord;
begin
  if FNumSlices > 1 then
    TimeTrace(Format(TextByKey('common-trace-rendering-multipleslices'), [FSlice + 1, FNumSlices]))
  else
    TimeTrace(TextByKey('common-trace-rendering-oneslice'));

  nSamples := Round(sample_density * NrSlices * SampledSize / (oversample * oversample));
  FNumBatches := Round(nSamples / (fcp.nbatches * SUB_BATCH_SIZE));
  if FNumBatches = 0 then FNumBatches := 1;
  FMinBatches := Round(FNumBatches * FMinDensity / fcp.sample_density);

  FStarted := 0;
  FDone := 0;
  for i := 0 to High(FLocks) do InitializeCriticalSection(FLocks[i]);
  SetLength(WorkingThreads, Max(1, NumThreads));
  for i := 0 to High(WorkingThreads) do begin
    WorkingThreads[i] := TBucketFillerThread.Create(fcp);
    WorkingThreads[i].AddBatch := AddBatch;
    WorkingThreads[i].Batches := FNumBatches;
    WorkingThreads[i].Started := @FStarted;
    WorkingThreads[i].Done := @FDone;
  end;
  for i := 0 to High(WorkingThreads) do
    WorkingThreads[i].Start;

  // short waits, so that a small picture is ready at once; the progress is shown less often
  shown := GetTickCount64;
  repeat
    Sleep(5);
    running := 0;
    for i := 0 to High(WorkingThreads) do
      if not WorkingThreads[i].Finished then inc(running);
    if GetTickCount64 - shown >= 200 then begin
      shown := GetTickCount64;
      Progress(FDone / FNumBatches);
    end;
  until (running = 0) or (FStop <> 0);

  for i := 0 to High(WorkingThreads) do begin
    WorkingThreads[i].Terminate;
    WorkingThreads[i].WaitFor;
    WorkingThreads[i].Free;
  end;
  SetLength(WorkingThreads, 0);
  for i := 0 to High(FLocks) do DeleteCriticalSection(FLocks[i]);

  fcp.actual_density := fcp.actual_density +
                        fcp.sample_density * FDone / FNumBatches; // actual quality of incomplete render
  FNumBatches := FDone;
  FBatch := FDone;

  Progress(1);
end;

procedure TRenderWorkerMT.AddBatch(const points: TPointsArray; var work: TPointWork; var chance: TRandomState);
begin
  AddPoints(points, work, chance, @FLocks);
end;

////////////////////////////////////////////////////////////////////////////////
// MM OVERRIDES
////////////////////////////////////////////////////////////////////////////////
procedure TRenderWorkerST_MM.CalcBufferSize;
begin
  CalcBufferSizeMM;
end;
procedure TRenderWorkerST_MM.Render;
begin
  RenderMM;
end;
procedure TRenderWorkerMT_MM.CalcBufferSize;
begin
  CalcBufferSizeMM;
end;
procedure TRenderWorkerMT_MM.Render;
begin
  RenderMM;
end;

////////////////////////////////////////////////////////////////////////////////
// THREADING
////////////////////////////////////////////////////////////////////////////////
procedure TRenderWorkerMT.Stop;
var
  i: integer;
begin
  for i := 0 to High(WorkingThreads) do
    WorkingThreads[i].Terminate;

  inherited;
end;
procedure TRenderWorkerMT.BreakRender;
var
  i: integer;
begin
  inherited;

  for i := 0 to High(WorkingThreads) do
    WorkingThreads[i].Terminate;
end;
procedure TRenderWorkerMT.Pause;
var
  i: integer;
begin
  inherited;

  for i := 0 to High(WorkingThreads) do
    WorkingThreads[i].Paused := true;
end;
procedure TRenderWorkerMT.UnPause;
var
  i: integer;
begin
  inherited;

  for i := 0 to High(WorkingThreads) do
    WorkingThreads[i].Paused := false;
end;

end.

