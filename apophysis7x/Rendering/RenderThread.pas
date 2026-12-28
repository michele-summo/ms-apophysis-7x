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
unit RenderThread;

interface

uses
  Classes, SyncObjs, LCLIntf, LCLType, WinCompat, LMessages, Graphics,
  ControlPoint, RenderingInterface, NoiseReduction,
  Global, RenderingCommon, PngImage, RenderStore,
  RenderingImplementation;

  //Disabled:
  
  //Render64, Render64MT,
  //Render48, Render48MT,
  //Render32f, Render32fMT;

const
  WM_THREAD_COMPLETE = WM_APP + 5437;
  WM_THREAD_TERMINATE = WM_APP + 5438;

type
  TRenderThread = class(TThread)
  private
    FRenderer: TBaseRenderer;

    FOnProgress: TOnProgress;
    FCP: TControlPoint;
    FMaxMem: int64;
    FNrThreads: Integer;
    FBitsPerSample: integer;
    FMinDensity: double;
    FNoise: TNoiseSettings;
    FReserve: integer;
    FKeepBuckets, FKeepDepths, FKeepLayers: boolean;
    FOutput: TStrings;
    FExportBuffer: boolean;
    FPartial: TPartialRender;
    FPartialFile, FFlameText: string;
    FExtra: TStringList;
    FSaving: boolean;

    FPaused: boolean;
    FWaiting: boolean;            // the picture is ready, and there may be more to calculate
    FMore: TEvent;
    function GetSuspended: boolean;

    procedure CreateRenderer;
    function GetNrSlices: integer;
    function GetSlice: integer;
    procedure SetBitsPerSample(const bits: Integer);

    function GetExportBuffer: boolean;
    procedure SetExportBuffer(value: boolean);

    procedure Trace(const str: string);
  private
    FProg: double;
    FOnFinished: TNotifyEvent;
    FProblem: string;
    FProgTick: QWord;
    procedure ThreadProgress(prog: double);  // called by the renderer, any thread
    procedure MainProgress;                  // runs in the main thread
    procedure MainFinished;
    procedure SetOutput(value: TStrings);

  public
    TargetHandle: HWND;
    WaitForMore, More: boolean;

    constructor Create;
    destructor Destroy; override;

    procedure SetCP(CP: TControlPoint);
    function  GetImage: TBitmap;
    function  GetTransparentImage: TPngObject;
    procedure SaveImage(const FileName: String);

    procedure Execute; override;
    procedure ExecuteRender;
    function  GetRenderer: TBaseRenderer;

    procedure Terminate;
    // On Linux a thread cannot suspend another one, and on Windows it could stop it while it holds the memory or the
    // queue of the messages, blocking everything: the renderer stops by itself, between a batch of points and the next
    procedure Suspend;
    procedure Resume;
    property Suspended: boolean read GetSuspended;   // in pause, waiting for more, or not started
    procedure BreakRender;
    procedure StopAndSave;       // see TBaseRenderer
    function Hibernated: boolean;
    function CanUpdate: boolean;

//    procedure GetBucketStats(var Stats: TBucketStats);
    procedure ShowBigStats;
    procedure ShowSmallStats;

    property OnProgress: TOnProgress
//      read FOnProgress
       write FOnProgress;

    // called in the main thread at the end, whatever happened: unlike the messages to TargetHandle it cannot
    // be lost, because Windows gives a new handle to a window that is opened with ShowModal
    property OnFinished: TNotifyEvent
        read FOnFinished
       write FOnFinished;
    property Problem: string           // empty if the picture is ready
        read FProblem;

    property Slice: integer
        read GetSlice;
    property NrSlices: integer
        read GetNrSlices;
    property MaxMem: int64
        read FMaxMem
       write FMaxMem;
//    property compatibility: Integer read Fcompatibility write Fcompatibility;
    property NrThreads: Integer
        read FNrThreads
       write FNrThreads;
    property BitsPerSample: Integer
        read FBitsPerSample
       write SetBitsPerSample;
    property Output: TStrings
       write SetOutput;
    property MinDensity: double
       write FMinDensity;
    property Noise: TNoiseSettings
       write FNoise;
    property ReserveMargin: integer    // see TBaseRenderer
       write FReserve;
    property KeepBuckets: boolean
       write FKeepBuckets;
    property KeepDepths: boolean
       write FKeepDepths;
    property KeepLayers: boolean
       write FKeepLayers;
    // the render that was left half done: to be set before the start; the thread frees it
    property Partial: TPartialRender
       write FPartial;
    property PartialFile: string
        read FPartialFile
       write FPartialFile;
    property FlameText: string
       write FFlameText;
    property Extra: TStringList
        read FExtra;
    property ExportBuffer: boolean
        read GetExportBuffer
       write SetExportBuffer;
  end;

implementation

uses
  Math, SysUtils,Tracer, ThreadLines, Translation;
{ TRenderThread }

///////////////////////////////////////////////////////////////////////////////
destructor TRenderThread.Destroy;
begin
  if assigned(FRenderer) then
    FRenderer.Free;
  FRenderer := nil;

  if assigned(FCP) then FCP.Free;

  inherited;
  FOutput.Free;
  FMore.Free;
  FExtra.Free;
  FPartial.Free;
end;

procedure TRenderThread.SetOutput(value: TStrings);
begin
  FreeAndNil(FOutput);
  if value <> nil then FOutput := TThreadLines.Create(value);
end;

procedure TRenderThread.ThreadProgress(prog: double);
begin
  if (prog < 1) and (GetTickCount64 - FProgTick < 50) then exit;
  FProgTick := GetTickCount64;
  FProg := prog;
  if GetCurrentThreadId = MainThreadID then MainProgress else Queue(MainProgress);
end;

procedure TRenderThread.MainProgress;
begin
  if assigned(FOnProgress) then FOnProgress(FProg);
end;

procedure TRenderThread.MainFinished;
begin
  if assigned(FOnFinished) then FOnFinished(self);
end;

function TRenderThread.GetExportBuffer: boolean;
begin
  if assigned(FRenderer) then
    Result := FRenderer.ExportBuffer
  else Result := FExportBuffer;
end;
procedure TRenderThread.SetExportBuffer(value: boolean);
begin
  if assigned(FRenderer) then
    FRenderer.ExportBuffer := value;
  FExportBuffer := value;
end;

///////////////////////////////////////////////////////////////////////////////
function TRenderThread.GetImage: TBitmap;
begin
  Result := nil;
  if assigned(FRenderer) then
    Result := FRenderer.GetImage;
end;

///////////////////////////////////////////////////////////////////////////////
function TRenderThread.GetTransparentImage: TPngObject;
begin
  Result := nil;
  if assigned(FRenderer) then
    Result := FRenderer.GetTransparentImage;
end;

///////////////////////////////////////////////////////////////////////////////
procedure TRenderThread.SetCP(CP: TControlPoint);
begin

  FCP := CP.Clone;
end;

///////////////////////////////////////////////////////////////////////////////
constructor TRenderThread.Create;
begin
  MaxMem := 0;
  BitsPerSample := InternalBitsPerSample;
  FreeOnTerminate := false;
  WaitForMore := false;

  FMore := TEvent.Create(nil, false, false, '');
  FExtra := TStringList.Create;
  FNoise := DefaultNoise;
  inherited Create(True);               // Create Suspended;
end;

///////////////////////////////////////////////////////////////////////////////
procedure TRenderThread.CreateRenderer;
begin
  if assigned(FRenderer) then begin
    Trace('Destroying previous renderer (?)');
    FRenderer.Free;
  end;
  Trace('Creating renderer');

  if NrThreads <= 1 then FRenderer := TRenderWorkerST.Create
  else begin
    FRenderer := TRenderWorkerMT.Create;
    FRenderer.NumThreads := NrThreads;
  end;
  FRenderer.MaxMem := MaxMem;
  FRenderer.KeepWhole := WaitForMore;
  FRenderer.PartialFile := FPartialFile;
  FRenderer.FlameText := FFlameText;
  FRenderer.Extra.Assign(FExtra);

  FRenderer.ExportBuffer := FExportbuffer;
  FRenderer.SetCP(FCP);
  FRenderer.MinDensity := FMinDensity;
  FRenderer.Noise := FNoise;
  FRenderer.ReserveMargin := FReserve;
  FRenderer.KeepBuckets := FKeepBuckets;
  FRenderer.KeepDepths := FKeepDepths;
  FRenderer.KeepLayers := FKeepLayers;
  FRenderer.OnProgress := ThreadProgress;
  FRenderer.Output := FOutput;
  if FPartial <> nil then FRenderer.ResumeFrom(FPartial);
  FPartial := nil;
  if FSaving then FRenderer.StopAndSave;
  if FPaused then FRenderer.Pause;
end;

///////////////////////////////////////////////////////////////////////////////
procedure TRenderThread.Execute;
begin
  try
    ExecuteRender;
  except
    on E: Exception do begin
      FProblem := E.ClassName + ': ' + E.Message;
      // a windowed program has no StdErr on Windows: writing there would be another error
      if {$ifdef MSWINDOWS}IsConsole{$else}true{$endif} then begin
        WriteLn(StdErr, 'RenderThread: ', FProblem);
        DumpExceptionBackTrace(StdErr);
      end;
      if TargetHandle <> 0 then PostMessage(TargetHandle, WM_THREAD_TERMINATE, 0, LPARAM(ThreadID));
    end;
  end;
  if assigned(FOnFinished) then Queue(MainFinished);
end;

procedure TRenderThread.ExecuteRender;
label RenderMore;
var
  waits: boolean;     // Resume changes FWaiting
begin
  CreateRenderer;
  if Terminated then begin          // see Terminate
    PostMessage(TargetHandle, WM_THREAD_TERMINATE, 0, ThreadID);
    exit;
  end;

RenderMore:
  assert(assigned(FRenderer));

  Trace('Rendering');
  FRenderer.Render;

  if Terminated or FRenderer.Failed then begin
    Trace('Sending WM_THREAD_TERMINATE');
    if not Terminated and not FRenderer.Hibernated then FProblem := TextByKey('render-status-rendererror-message');
    PostMessage(TargetHandle, WM_THREAD_TERMINATE, 0, ThreadID);
    Trace('Terminated');
    exit;
  end
  else begin
    Trace('Sending WM_THREAD_COMPLETE');
    // from now on Resume and Terminate can come at any moment, even before the wait
    FMore.ResetEvent;
    waits := WaitForMore;
    if waits then FRenderer.RenderMore := true;
    FWaiting := waits;
    PostMessage(TargetHandle, WM_THREAD_COMPLETE, 0, ThreadID);
  end;

  if waits then begin
    Trace('Waiting for more');
    if WaitForMore and not Terminated then FMore.WaitFor(INFINITE);
    FWaiting := false;
    if WaitForMore and not Terminated and (FRenderer <> nil) then goto RenderMore;
  end;

  Trace('Finished');
end;

///////////////////////////////////////////////////////////////////////////////
procedure TRenderThread.Terminate;
begin
  WaitForMore := false;
  // first this: the thread looks at it as soon as its renderer exists
  inherited Terminate;
  if assigned(FRenderer) then FRenderer.Stop;
  FMore.SetEvent;
end;

function TRenderThread.GetSuspended: boolean;
begin
  Result := FPaused or FWaiting or inherited Suspended;
end;

procedure TRenderThread.Suspend;
begin
  FPaused := true;
  if assigned(FRenderer) then FRenderer.Pause;
end;

procedure TRenderThread.Resume;
begin
  FPaused := false;
  if assigned(FRenderer) then FRenderer.UnPause;
  if inherited Suspended then inherited Start
  else if FWaiting then begin
    FWaiting := false;
    FMore.SetEvent;
  end;
end;

procedure TRenderThread.BreakRender;
begin
  if assigned(FRenderer) then
    FRenderer.BreakRender;
end;

// not through GetRenderer, that takes it away
function TRenderThread.Hibernated: boolean;
begin
  Result := assigned(FRenderer) and FRenderer.Hibernated;
end;

function TRenderThread.CanUpdate: boolean;
begin
  Result := assigned(FRenderer) and FRenderer.CanUpdate;
end;

procedure TRenderThread.StopAndSave;
begin
  WaitForMore := false;
  FSaving := true;
  if assigned(FRenderer) then FRenderer.StopAndSave;
  Resume;
end;

///////////////////////////////////////////////////////////////////////////////
function TRenderThread.GetNrSlices: integer;
begin
  if assigned(FRenderer) then
    Result := FRenderer.NrSlices
  else
    Result := 1;
end;

///////////////////////////////////////////////////////////////////////////////
function TRenderThread.GetSlice: integer;
begin
  if assigned(FRenderer) then
    Result := FRenderer.Slice
  else
    Result := 1;
end;

//////////////////////////////////////////////////////////////////////////////
function TRenderThread.GetRenderer: TBaseRenderer;
begin
  Result := FRenderer;
  FRenderer := nil;
  if Result = nil then exit;
  // these belong to the thread, which the renderer will outlive
  Result.OnProgress := nil;
  Result.Output := nil;
end;

///////////////////////////////////////////////////////////////////////////////
procedure TRenderThread.SetBitsPerSample(const bits: Integer);
begin
  if FRenderer = nil then FBitsPerSample := bits
  else assert(false);
end;

///////////////////////////////////////////////////////////////////////////////
procedure TRenderThread.SaveImage(const FileName: String);
begin
  if assigned(FRenderer) then begin
    FRenderer.SaveImage(FileName);
  end;
end;

///////////////////////////////////////////////////////////////////////////////
procedure TRenderThread.Trace(const str: string);
begin
  if assigned(FOutput) and (TraceLevel >= 2) then
    FOutput.Add('. . > RenderThread #' + IntToStr(ThreadID) + ': ' + str);
end;

///////////////////////////////////////////////////////////////////////////////
procedure TRenderThread.ShowBigStats;
begin
  if assigned(FRenderer) then
    FRenderer.ShowBigStats;
end;

procedure TRenderThread.ShowSmallStats;
begin
  if assigned(FRenderer) then
    FRenderer.ShowSmallStats;
end;
///////////////////////////////////////////////////////////////////////////////

end.
