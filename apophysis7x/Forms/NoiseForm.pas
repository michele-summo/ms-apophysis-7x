{
  Noise reduction: choice of the algorithm and of its parameters, with a preview.

  The preview is a complete render of the flame at a reduced size but with the quality of the final
  one: the grain depends on the points for each pixel, therefore it is the same. The points are
  calculated once; each change of the settings only develops the picture again.

  This program is free software; you can redistribute it and/or modify it under the terms of the
  GNU General Public License as published by the Free Software Foundation; either version 2 of the
  License, or (at your option) any later version.
}
unit NoiseForm;

{$mode delphi}{$H+}

interface

uses
  LCLIntf, LCLType, WinCompat, LMessages, SysUtils, Classes, Types, Graphics, Controls, Forms, StdCtrls,
  ExtCtrls, ComCtrls, ControlPoint, RenderingInterface, RenderThread, NoiseReduction;

type
  TNoiseWindow = class(TForm)
    pnlSide: TPanel;
    lblMethod: TLabel;
    cbMethod: TComboBox;
    lblHint: TLabel;
    lblSpeckles: TLabel;
    tbSpeckles: TTrackBar;
    lblDetail: TLabel;
    tbDetail: TTrackBar;
    lblSpace: TLabel;
    cbSpace: TComboBox;
    lblTolerance: TLabel;
    tbTolerance: TTrackBar;
    lblZoom: TLabel;
    cbZoom: TComboBox;
    chkCompare: TCheckBox;
    btnReset: TButton;
    btnOK: TButton;
    btnCancel: TButton;
    lblInfo: TLabel;
    Progress: TProgressBar;
    Scroll: TScrollBox;
    View: TPaintBox;
    Timer: TTimer;
    procedure FormCreate(Sender: TObject);
    procedure FormDestroy(Sender: TObject);
    procedure FormCloseQuery(Sender: TObject; var CanClose: Boolean);
    procedure SettingsChange(Sender: TObject);
    procedure btnResetClick(Sender: TObject);
    procedure TimerTimer(Sender: TObject);
    procedure ZoomChange(Sender: TObject);
    procedure ViewPaint(Sender: TObject);
    procedure ViewMouseDown(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
    procedure ViewMouseMove(Sender: TObject; Shift: TShiftState; X, Y: Integer);
  private
    FThread: TRenderThread;       // calculates the preview
    FRenderer: TBaseRenderer;     // the finished one: ours, or that of the caller
    FOwned: boolean;
    FCP: TControlPoint;
    FOriginal, FResult: TBitmap;
    FNoise: TNoiseSettings;
    FSplit: double;               // position of the line, 0 to 1
    FLoading: boolean;
    FInfo: string;
    // one line for each parameter: only those of the method in use are visible
    FLabels: array[TNoiseParam] of TLabel;
    FSliders: array[TNoiseParam] of TTrackBar;
    function GetSlider(p: TNoiseParam): TTrackBar;
    procedure PlaceLines;
    procedure ShowSettings;
    procedure ShowLabels;
    procedure ShowProgress(prog: double);
    procedure ThreadDone(var Message: TMessage); message WM_THREAD_COMPLETE;
    procedure ThreadStopped(var Message: TMessage); message WM_THREAD_TERMINATE;
    procedure StopThread;
    procedure DevelopOriginal;
  public
    procedure StartPreview(cp: TControlPoint; maxWidth, maxHeight: integer);
    procedure UseRenderer(renderer: TBaseRenderer; cp: TControlPoint);
    procedure Apply;
    property Noise: TNoiseSettings read FNoise write FNoise;
    property Ready: TBaseRenderer read FRenderer;
    property Original: TBitmap read FOriginal;
    property Reduced: TBitmap read FResult;
    property Sliders[p: TNoiseParam]: TTrackBar read GetSlider;
  end;

const
  PREVIEW_WIDTH = 640;
  PREVIEW_HEIGHT = 480;

// one line for the other windows
function NoiseSummary(const noise: TNoiseSettings): string;
// true if the user confirmed; cp has the size and the quality of the final render
function EditNoise(var noise: TNoiseSettings; cp: TControlPoint): boolean;
// the same on a finished render, whose settings are changed only if the user confirms
function EditNoiseOf(renderer: TBaseRenderer; cp: TControlPoint): boolean;

implementation

uses
  Math, Global, Translation;

{$R *.lfm}

const
  MethodKeys: array[TNoiseMethod] of string = ('none', 'adaptive', 'nlm', 'adaptivenlm', 'bilateral', 'median');

function NoiseSummary(const noise: TNoiseSettings): string;
begin
  Result := TextByKey('noise-method-' + MethodKeys[noise.Method]);
  if noise.InDepth then Result := Result + ', 3D';
  if (noise.Method <> nmNone) and noise.Changed then Result := Result + ', ' + TextByKey('noise-summary-changed');
  if noise.Speckles > 0 then
    Result := Result + ', ' + Format(TextByKey('noise-summary-speckles'), [noise.Speckles]);
end;

function EditNoise(var noise: TNoiseSettings; cp: TControlPoint): boolean;
var
  window: TNoiseWindow;
begin
  window := TNoiseWindow.Create(Application);
  try
    window.Noise := noise;
    window.StartPreview(cp, PREVIEW_WIDTH, PREVIEW_HEIGHT);
    Result := window.ShowModal = mrOk;
    if Result then noise := window.Noise;
  finally
    window.Free;
  end;
end;

function EditNoiseOf(renderer: TBaseRenderer; cp: TControlPoint): boolean;
var
  window: TNoiseWindow;
  before: TNoiseSettings;
begin
  before := renderer.Noise;
  window := TNoiseWindow.Create(Application);
  try
    window.Noise := before;
    window.UseRenderer(renderer, cp);
    Result := window.ShowModal = mrOk;
    if Result then renderer.Noise := window.Noise
    else renderer.Noise := before;
  finally
    window.Free;
  end;
end;

{ TNoiseWindow }

procedure TNoiseWindow.FormCreate(Sender: TObject);
var
  m: TNoiseMethod;
  p: TNoiseParam;
begin
  FNoise := DefaultNoise;
  FSplit := 0.5;
  FOriginal := TBitmap.Create;
  FResult := TBitmap.Create;
  Caption := TextByKey('noise-title');
  lblMethod.Caption := TextByKey('noise-method');
  for m := Low(TNoiseMethod) to High(TNoiseMethod) do cbMethod.Items.Add(TextByKey('noise-method-' + MethodKeys[m]));
  for p := Low(TNoiseParam) to High(TNoiseParam) do begin
    FLabels[p] := TLabel.Create(self);
    FLabels[p].Parent := pnlSide;
    FLabels[p].AutoSize := false;
    FLabels[p].BoundsRect := lblSpeckles.BoundsRect;
    FLabels[p].Hint := TextByKey('noise-tip-' + NoiseParamNames[p]);
    FSliders[p] := TTrackBar.Create(self);
    FSliders[p].Parent := pnlSide;
    FSliders[p].TickStyle := tsNone;
    FSliders[p].BoundsRect := tbSpeckles.BoundsRect;
    FSliders[p].Hint := FLabels[p].Hint;
    FSliders[p].TabOrder := cbMethod.TabOrder + 1 + Ord(p);
    FSliders[p].OnChange := SettingsChange;
  end;
  lblSpace.Caption := TextByKey('noise-space');
  cbSpace.Items.Add(TextByKey('noise-space-2d'));
  cbSpace.Items.Add(TextByKey('noise-space-3d'));
  lblSpace.Hint := TextByKey('noise-space-tip');
  cbSpace.Hint := lblSpace.Hint;
  lblTolerance.Hint := TextByKey('noise-tolerance-tip');
  tbTolerance.Hint := lblTolerance.Hint;
  btnReset.Hint := TextByKey('noise-reset-tip');
  lblZoom.Caption := TextByKey('noise-zoom');
  cbZoom.Items[0] := TextByKey('noise-zoom-fit');
  cbZoom.ItemIndex := 1;
  chkCompare.Caption := TextByKey('noise-compare');
  btnReset.Caption := TextByKey('noise-reset');
  btnOK.Caption := TextByKey('common-ok');
  btnCancel.Caption := TextByKey('common-cancel');
  Scroll.DoubleBuffered := true;
end;

procedure TNoiseWindow.FormDestroy(Sender: TObject);
begin
  StopThread;
  if FOwned then FRenderer.Free
  else if FRenderer <> nil then FRenderer.OnProgress := nil;
  FCP.Free;
  FOriginal.Free;
  FResult.Free;
end;

procedure TNoiseWindow.FormCloseQuery(Sender: TObject; var CanClose: Boolean);
begin
  Timer.Enabled := false;
  StopThread;
end;

procedure TNoiseWindow.StopThread;
begin
  if FThread = nil then exit;
  FThread.OnProgress := nil;
  FThread.Terminate;
  FThread.WaitFor;
  FreeAndNil(FThread);
end;

procedure TNoiseWindow.StartPreview(cp: TControlPoint; maxWidth, maxHeight: integer);
var
  scale: double;
begin
  FCP := cp.Clone;
  scale := Min(1, Min(maxWidth / cp.Width, maxHeight / cp.Height));
  FCP.AdjustScale(Max(1, Round(cp.Width * scale)), Max(1, Round(cp.Height * scale)));
  FCP.Transparency := false;
  FInfo := Format(TextByKey('noise-preview-info'), [FCP.Width, FCP.Height, FCP.sample_density]);
  lblInfo.Caption := FInfo;
  ShowSettings;
  ZoomChange(nil);

  FThread := TRenderThread.Create;
  FThread.TargetHandle := Handle;
  FThread.OnProgress := ShowProgress;
  FThread.NrThreads := NrTreads;
  FThread.ReserveMargin := MAX_NOISE_MARGIN;
  FThread.KeepBuckets := true;
  FThread.KeepDepths := true;
  FThread.SetCP(FCP);
  FThread.Resume;
end;

procedure TNoiseWindow.UseRenderer(renderer: TBaseRenderer; cp: TControlPoint);
begin
  FCP := cp.Clone;
  FRenderer := renderer;
  FRenderer.OnProgress := ShowProgress;
  FInfo := Format(TextByKey('noise-final-info'), [renderer.GetImage.Width, renderer.GetImage.Height]);
  ShowSettings;
  DevelopOriginal;
  Timer.Enabled := true;
end;

procedure TNoiseWindow.ThreadDone(var Message: TMessage);
begin
  if (FThread = nil) or (FThread.ThreadID <> Message.LParam) then exit;
  FThread.WaitFor;
  FRenderer := FThread.GetRenderer;
  FOwned := true;
  FreeAndNil(FThread);
  FRenderer.OnProgress := ShowProgress;
  DevelopOriginal;
  Apply;
end;

procedure TNoiseWindow.ThreadStopped(var Message: TMessage);
begin
  if (FThread = nil) or (FThread.ThreadID <> Message.LParam) then exit;
  FThread.WaitFor;
  FreeAndNil(FThread);
  lblInfo.Caption := TextByKey('noise-failed');
end;

procedure TNoiseWindow.ShowProgress(prog: double);
begin
  Progress.Position := EnsureRange(Round(100 * prog), 0, 100);
  if FRenderer <> nil then Progress.Update;     // developing: here, without returning to the message loop
end;

procedure TNoiseWindow.DevelopOriginal;
var
  nothing: TNoiseSettings;
begin
  nothing := DefaultNoise;
  FRenderer.Noise := nothing;
  FRenderer.UpdateImage(FCP);
  FOriginal.Assign(FRenderer.GetImage);
  FResult.Assign(FOriginal);
  ZoomChange(nil);
  if not FRenderer.DepthsKnown then FInfo := FInfo + ' ' + TextByKey('noise-flat');
  lblInfo.Caption := FInfo;
end;

procedure TNoiseWindow.Apply;
begin
  Timer.Enabled := false;
  if FRenderer = nil then exit;       // the points are still being calculated
  Screen.Cursor := crHourGlass;
  try
    FRenderer.Noise := FNoise;
    FRenderer.UpdateImage(FCP);
    FResult.Assign(FRenderer.GetImage);
  finally
    Screen.Cursor := crDefault;
  end;
  View.Invalidate;
end;

procedure TNoiseWindow.TimerTimer(Sender: TObject);
begin
  Apply;
end;

function TNoiseWindow.GetSlider(p: TNoiseParam): TTrackBar;
begin
  Result := FSliders[p];
end;

// The lines of the method in use, one below the other, then those common to all
procedure TNoiseWindow.PlaceLines;
const
  STEP = 26;
var
  p: TNoiseParam;
  y: integer;

  procedure Place(l: TLabel; c: TControl; shown: boolean);
  begin
    l.Visible := shown;
    c.Visible := shown;
    if not shown then exit;
    c.Top := y;
    l.Top := y + (c.Height - l.Height) div 2;
    inc(y, STEP);
  end;

begin
  y := lblHint.Top + lblHint.Height + 4;
  for p := Low(TNoiseParam) to High(TNoiseParam) do Place(FLabels[p], FSliders[p], FNoise.Has(p));
  Place(lblDetail, tbDetail, FNoise.Method <> nmNone);
  Place(lblSpace, cbSpace, FNoise.Method <> nmNone);
  Place(lblTolerance, tbTolerance, FNoise.InDepth);
  Place(lblSpeckles, tbSpeckles, true);
end;

procedure TNoiseWindow.ShowSettings;
var
  p: TNoiseParam;
begin
  FLoading := true;
  cbMethod.ItemIndex := Ord(FNoise.Method);
  for p := Low(TNoiseParam) to High(TNoiseParam) do
    if FNoise.Has(p) then begin
      // wide limits first: the old position must not push the new ones
      FSliders[p].Min := 0;
      FSliders[p].Max := 1000;
      FSliders[p].Position := FNoise.Params[p];
      FSliders[p].Min := NoiseRanges[FNoise.Method, p].Low;
      FSliders[p].Max := NoiseRanges[FNoise.Method, p].High;
    end;
  tbSpeckles.Position := FNoise.Speckles;
  tbDetail.Position := FNoise.Detail;
  cbSpace.ItemIndex := Ord(FNoise.Space);
  tbTolerance.Position := FNoise.Tolerance;
  FLoading := false;
  PlaceLines;
  ShowLabels;
end;

procedure TNoiseWindow.ShowLabels;
var
  p: TNoiseParam;
begin
  lblHint.Caption := TextByKey('noise-hint-' + MethodKeys[FNoise.Method]);
  for p := Low(TNoiseParam) to High(TNoiseParam) do
    FLabels[p].Caption := TextByKey('noise-param-' + NoiseParamNames[p]) + ': ' + IntToStr(FNoise.Params[p]);
  lblSpeckles.Caption := TextByKey('noise-speckles') + ': ' + IntToStr(FNoise.Speckles);
  lblDetail.Caption := TextByKey('noise-detail') + ': ' + IntToStr(FNoise.Detail);
  lblTolerance.Caption := TextByKey('noise-tolerance') + ': ' + IntToStr(FNoise.Tolerance);
  btnReset.Enabled := FNoise.Changed;
end;

procedure TNoiseWindow.SettingsChange(Sender: TObject);
var
  p: TNoiseParam;
begin
  if FLoading then exit;
  if Ord(FNoise.Method) <> cbMethod.ItemIndex then begin
    // each method comes back with the values it had
    FNoise.Method := TNoiseMethod(Max(0, cbMethod.ItemIndex));
    ShowSettings;
  end
  else begin
    for p := Low(TNoiseParam) to High(TNoiseParam) do
      if FNoise.Has(p) then FNoise.Params[p] := FSliders[p].Position;
    FNoise.Speckles := tbSpeckles.Position;
    FNoise.Detail := tbDetail.Position;
    FNoise.Tolerance := tbTolerance.Position;
    if Ord(FNoise.Space) <> cbSpace.ItemIndex then begin
      FNoise.Space := TNoiseSpace(Max(0, cbSpace.ItemIndex));
      PlaceLines;
    end;
    ShowLabels;
  end;
  // wait until the slider stops
  Timer.Enabled := false;
  Timer.Enabled := true;
end;

procedure TNoiseWindow.btnResetClick(Sender: TObject);
begin
  FNoise.Reset;
  ShowSettings;
  Timer.Enabled := false;
  Timer.Enabled := true;
end;

procedure TNoiseWindow.ZoomChange(Sender: TObject);
var
  w, h: integer;
  scale: double;
begin
  if FCP = nil then exit;       // the window is being created
  w := Max(1, FCP.Width);
  h := Max(1, FCP.Height);
  if FOriginal.Width > 0 then begin
    w := FOriginal.Width;
    h := FOriginal.Height;
  end;
  case cbZoom.ItemIndex of
    0: scale := Min(Max(50, Scroll.ClientWidth) / w, Max(50, Scroll.ClientHeight) / h);
    2: scale := 2;
    3: scale := 4;
    else scale := 1;
  end;
  View.SetBounds(View.Left, View.Top, Max(1, Round(w * scale)), Max(1, Round(h * scale)));
  View.Invalidate;
end;

procedure TNoiseWindow.ViewPaint(Sender: TObject);
var
  line, cut: integer;
begin
  if (FResult.Width = 0) or (FOriginal.Width = 0) then begin
    View.Canvas.Brush.Color := clBlack;
    View.Canvas.FillRect(0, 0, View.Width, View.Height);
    exit;
  end;
  View.Canvas.StretchDraw(Rect(0, 0, View.Width, View.Height), FResult);
  if not chkCompare.Checked then exit;
  // the original up to a whole pixel, so that the two halves match at every zoom
  cut := EnsureRange(Round(FSplit * FOriginal.Width), 0, FOriginal.Width);
  line := Round(cut * View.Width / FOriginal.Width);
  if cut > 0 then
    View.Canvas.CopyRect(Rect(0, 0, line, View.Height), FOriginal.Canvas, Rect(0, 0, cut, FOriginal.Height));
  View.Canvas.Pen.Color := clWhite;
  View.Canvas.Line(line, 0, line, View.Height);
end;

procedure TNoiseWindow.ViewMouseDown(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  ViewMouseMove(Sender, Shift, X, Y);
end;

procedure TNoiseWindow.ViewMouseMove(Sender: TObject; Shift: TShiftState; X, Y: Integer);
begin
  if not (ssLeft in Shift) or not chkCompare.Checked then exit;
  FSplit := EnsureRange(X / Max(1, View.Width), 0, 1);
  View.Invalidate;
end;

end.
