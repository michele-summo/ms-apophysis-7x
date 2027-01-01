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
  ControlPoint, RenderingInterface, NoiseReduction, AutoFinish,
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
    FPictureScale: double;
    FNumber: PtrInt;
    FAuto: TAutoFinish;
    FOutput: TStrings;
    FExportBuffer: boolean;
    FPartial: TPartialRender;
    FPartialFile, FFlameText: string;
    FExtra: TStringList;
    FSaving: boolean;
    FRawFile: string;
    FSaveRaw, FAsItIs, FNoiseChanged, FTaken: boolean;
    FChanges: SyncObjs.TCriticalSection;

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
    procedure AutoChosen(Sender: TObject);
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
    // see TBaseRenderer
    function CanChange: boolean;
    function ChangeNoise(const settings: TNoiseSettings): boolean;
    function ChangeTransparency(value: boolean): boolean;
    function KeepForRetouch: boolean;
    function ChangeSaveRaw(value: boolean): boolean;
    function ChangeRawFile(const name: string): boolean;       // also that of a render stopped to be completed later
    procedure ChangeExtra(const name, value: string);
    function RawSaved: boolean;
    function AllPoints: boolean;
    property RawFile: string
        read FRawFile
       write FRawFile;
    property SaveRaw: boolean         // before the start; then ChangeSaveRaw
       write FSaveRaw;
    property AsItIs: boolean
       write FAsItIs;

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
    // what is chosen at the end; it belongs to the thread, and can be set while it calculates
    property Auto: TAutoFinish
        read FAuto;
    function ChangeAuto(mode: TAutoMode): boolean;
    function GetTones(cp: TControlPoint): boolean;       // those that were chosen, if they were
    // The system gives the number of a thread that has ended to another one: a late message of the previous render
    // would be taken for one of the next. This one is never used again.
    property ThreadID: PtrInt read FNumber;
    property PictureScale: double      // 0: this is the whole picture
       write FPictureScale;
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
  Math, SysUtils,Tracer, ThreadLines, Translation, ToneTuning;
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
  FChanges.Free;
  FExtra.Free;
  FAuto.Free;
  FPartial.Free;
end;

// from this thread
procedure TRenderThread.AutoChosen(Sender: TObject);
var
  tones: TTones;
begin
  if tones.FromText(FAuto.ToneText) then
    FRenderer.Tell(Format(TextByKey('auto-tones-chosen'), [tones.Brightness, tones.Gamma, tones.Contrast, tones.Vibrancy]));
  if FAuto.NoiseText <> '' then FRenderer.Tell(TextByKey('auto-noise-chosen') + ' ' + FAuto.NoiseText);
  if FAuto.Removed >= 0 then FRenderer.Tell(Format(TextByKey('auto-noise-removed'), [Round(100 * FAuto.Removed)]));
  if FAuto.NoMethod then FRenderer.Tell(TextByKey('auto-amount-nothing'));
  if FAuto.Problem <> '' then FRenderer.Tell(TextByKey('noise-auto-few'));
end;

function TRenderThread.GetTones(cp: TControlPoint): boolean;
var
  tones: TTones;
begin
  Result := tones.FromText(FAuto.ToneText);
  if Result then tones.Give(cp);
end;

function TRenderThread.ChangeAuto(mode: TAutoMode): boolean;
begin
  FChanges.Enter;
  try
    Result := (FRenderer = nil) or (mode = amNone) or FRenderer.KeepForRetouch;
    if not Result then exit;
    FAuto.Mode := mode;
    if (FRenderer <> nil) and (mode <> amNone) then FRenderer.OnAllPoints := FAuto.Go;
  finally
    FChanges.Leave;
  end;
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
var
  LastNumber: longint = 0;

constructor TRenderThread.Create;
begin
  FNumber := InterlockedIncrement(LastNumber);
  MaxMem := 0;
  BitsPerSample := InternalBitsPerSample;
  FreeOnTerminate := false;
  WaitForMore := false;

  FChanges := SyncObjs.TCriticalSection.Create;
  FMore := TEvent.Create(nil, false, false, '');
  FExtra := TStringList.Create;
  FAuto := TAutoFinish.Create;
  FAuto.OnChosen := AutoChosen;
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
  if FPictureScale > 0 then FRenderer.PictureScale := FPictureScale;
  FRenderer.RawFile := FRawFile;
  FRenderer.SaveRaw := FSaveRaw;
  FAuto.Threads := Max(1, NrThreads);
  if FAuto.Used then FRenderer.OnAllPoints := FAuto.Go;
  FRenderer.AsItIs := FAsItIs;
  FRenderer.OnProgress := ThreadProgress;
  FRenderer.Output := FOutput;
  if FPartial <> nil then FRenderer.ResumeFrom(FPartial);
  FPartial := nil;
  if FNoiseChanged then FRenderer.ChangeNoise(FNoise);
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
  FChanges.Enter;
  try
    CreateRenderer;
  finally
    FChanges.Leave;
  end;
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
  Result := assigned(FRenderer) and FRenderer.CanUpdate and not FRenderer.Reduced;
end;

// The renderer may not be there yet: then its settings are those that it will be given
function TRenderThread.CanChange: boolean;
begin
  FChanges.Enter;
  try
    if FRenderer = nil then Result := not Finished and (FProblem = '') and not FTaken else Result := FRenderer.CanChange;
  finally
    FChanges.Leave;
  end;
end;

function TRenderThread.ChangeNoise(const settings: TNoiseSettings): boolean;
begin
  FChanges.Enter;
  try
    Result := CanChange;
    if FRenderer <> nil then Result := FRenderer.ChangeNoise(settings)
    else if Result then begin
      FNoise := settings;
      FNoiseChanged := true;
    end;
  finally
    FChanges.Leave;
  end;
end;

function TRenderThread.ChangeTransparency(value: boolean): boolean;
begin
  FChanges.Enter;
  try
    Result := CanChange;
    if FRenderer <> nil then Result := FRenderer.ChangeTransparency(value)
    else if Result then FCP.Transparency := value;
  finally
    FChanges.Leave;
  end;
end;

function TRenderThread.KeepForRetouch: boolean;
begin
  FChanges.Enter;
  try
    Result := CanChange;
    if FRenderer <> nil then Result := FRenderer.KeepForRetouch
    else if Result then FKeepBuckets := true;
  finally
    FChanges.Leave;
  end;
end;

function TRenderThread.ChangeSaveRaw(value: boolean): boolean;
begin
  FChanges.Enter;
  try
    Result := CanChange;
    if FRenderer <> nil then Result := FRenderer.ChangeSaveRaw(value)
    else if Result then FSaveRaw := value;
  finally
    FChanges.Leave;
  end;
end;

function TRenderThread.ChangeRawFile(const name: string): boolean;
begin
  FChanges.Enter;
  try
    Result := CanChange;
    if not Result then exit;
    FRawFile := name;
    FPartialFile := name;
    if FRenderer <> nil then begin
      FRenderer.RawFile := name;
      FRenderer.PartialFile := name;
    end;
  finally
    FChanges.Leave;
  end;
end;

procedure TRenderThread.ChangeExtra(const name, value: string);
begin
  FChanges.Enter;
  try
    if FRenderer <> nil then FRenderer.ChangeExtra(name, value) else FExtra.Values[name] := value;
  finally
    FChanges.Leave;
  end;
end;

function TRenderThread.RawSaved: boolean;
begin
  Result := assigned(FRenderer) and FRenderer.RawSaved;
end;

function TRenderThread.AllPoints: boolean;
begin
  Result := assigned(FRenderer) and FRenderer.AllPoints;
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
  FTaken := true;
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
