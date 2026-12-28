{
  Noise reduction: choice of the algorithm and of its parameters, with a preview.

  The preview is a complete render of the flame at a reduced size but with the quality of the final
  one: the grain depends on the points for each pixel, therefore it is the same. The points are
  calculated once; each change of the settings only develops the picture again. Only density, filter
  radius and oversampling, which belong to the render, make them start again.

  This program is free software; you can redistribute it and/or modify it under the terms of the
  GNU General Public License as published by the Free Software Foundation; either version 2 of the
  License, or (at your option) any later version.
}
unit NoiseForm;

{$mode delphi}{$H+}

interface

uses
  LCLIntf, LCLType, WinCompat, LMessages, SysUtils, Classes, Types, Graphics, Controls, Forms, FormLayout, StdCtrls,
  ExtCtrls, ComCtrls, Spin, ControlPoint, RenderingInterface, RenderThread, NoiseReduction, NumberBox;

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
    lblBalance: TLabel;
    tbBalance: TTrackBar;
    lblSpots: TLabel;
    tbSpots: TTrackBar;
    lblSpotSize: TLabel;
    tbSpotSize: TTrackBar;
    lblSpace: TLabel;
    cbSpace: TComboBox;
    lblTolerance: TLabel;
    tbTolerance: TTrackBar;
    lblDensity: TLabel;
    cbDensity: TComboBox;
    lblFilter: TLabel;
    edFilter: TFloatSpinEdit;
    lblOversample: TLabel;
    edOversample: TSpinEdit;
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
    RenderTimer: TTimer;
    procedure FormCreate(Sender: TObject);
    procedure FormDestroy(Sender: TObject);
    procedure FormCloseQuery(Sender: TObject; var CanClose: Boolean);
    procedure FormShow(Sender: TObject);
    procedure SettingsChange(Sender: TObject);
    procedure QualityChange(Sender: TObject);
    procedure RenderTimerTimer(Sender: TObject);
    procedure btnResetClick(Sender: TObject);
    procedure TimerTimer(Sender: TObject);
    procedure ZoomChange(Sender: TObject);
    procedure CompareClick(Sender: TObject);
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
    FReserve: integer;            // pixels around the picture that the points of the preview have
    FInfo: string;
    FHasOriginal: boolean;        // FOriginal is that of the settings in use
    FCurrent: boolean;            // the picture in the renderer is the reduced one, not the original
    // one line for each parameter: only those of the method in use are visible
    FLabels: array[TNoiseParam] of TLabel;
    FSliders: array[TNoiseParam] of TTrackBar;
    FBoxes: array of TNumberBox;          // the value of each slider: the tag is the slider
    procedure AddBox(slider: TTrackBar; name: TLabel);
    function BoxOf(slider: TControl): TNumberBox;
    procedure BoxChange(Sender: TObject);
    function ValueOf(slider: TControl; out most: integer): integer;
    procedure SetValue(slider: TControl; value: integer);
    procedure Later;
    procedure Restart;
    function GetSlider(p: TNoiseParam): TTrackBar;
    procedure PlaceLines;
    procedure ShowSettings;
    procedure ShowLabels;
    procedure ShowProgress(prog: double);
    procedure ThreadFinished(Sender: TObject);
    procedure TakePreview(Data: PtrInt);
    procedure StopThread;
    procedure StartThread;
    procedure ShowQuality(editable: boolean);
    function ReadQuality: boolean;
    procedure DevelopOriginal;
    procedure NeedOriginal;
  public
    procedure StartPreview(cp: TControlPoint; maxWidth, maxHeight: integer);
    // on a finished render, that remains of the caller
    procedure UseRenderer(renderer: TBaseRenderer; cp: TControlPoint);
    procedure LeaveRenderer;
    // the same render with other gamma, brightness...
    procedure ChangeFlame(cp: TControlPoint);
    // the renderer has the picture that is shown, ready to be saved
    procedure Finish;
    // as a part of another window
    procedure PutIn(place: TWinControl);
    procedure Apply;
    property Noise: TNoiseSettings read FNoise write FNoise;
    property Ready: TBaseRenderer read FRenderer;
    property Original: TBitmap read FOriginal;
    property Reduced: TBitmap read FResult;
    property Sliders[p: TNoiseParam]: TTrackBar read GetSlider;
    function ScrollingPart: TWinControl; override;
  end;

const
  PREVIEW_WIDTH = 640;
  PREVIEW_HEIGHT = 480;

// one line for the other windows
function NoiseSummary(const noise: TNoiseSettings): string;
// true if the user confirmed; cp has the size and the quality of the final render, which can be changed too
function EditNoise(var noise: TNoiseSettings; cp: TControlPoint): boolean;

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
    if Result then begin
      noise := window.Noise;
      window.ReadQuality;
      cp.sample_density := window.FCP.sample_density;
      cp.spatial_oversample := window.FCP.spatial_oversample;
      cp.spatial_filter_radius := window.FCP.spatial_filter_radius;
    end;
  finally
    window.Free;
  end;
end;

{ TNoiseWindow }

function TNoiseWindow.ScrollingPart: TWinControl;
begin
  Result := pnlSide;
end;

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
  for p := Low(TNoiseParam) to High(TNoiseParam) do AddBox(FSliders[p], FLabels[p]);
  AddBox(tbDetail, lblDetail);
  AddBox(tbBalance, lblBalance);
  AddBox(tbTolerance, lblTolerance);
  AddBox(tbSpeckles, lblSpeckles);
  AddBox(tbSpots, lblSpots);
  AddBox(tbSpotSize, lblSpotSize);
  lblSpace.Caption := TextByKey('noise-space');
  cbSpace.Items.Add(TextByKey('noise-space-flat'));
  cbSpace.Items.Add(TextByKey('noise-space-depth'));
  lblSpace.Hint := TextByKey('noise-space-tip');
  cbSpace.Hint := lblSpace.Hint;
  lblTolerance.Hint := TextByKey('noise-tolerance-tip');
  tbTolerance.Hint := lblTolerance.Hint;
  lblBalance.Hint := TextByKey('noise-balance-tip');
  tbBalance.Hint := lblBalance.Hint;
  lblSpots.Hint := TextByKey('noise-spots-tip');
  tbSpots.Hint := lblSpots.Hint;
  lblSpotSize.Hint := TextByKey('noise-spotsize-tip');
  tbSpotSize.Hint := lblSpotSize.Hint;
  btnReset.Hint := TextByKey('noise-reset-tip');
  lblDensity.Caption := TextByKey('common-density');
  lblFilter.Caption := TextByKey('common-filterradius');
  lblOversample.Caption := TextByKey('common-oversample');
  lblZoom.Caption := TextByKey('noise-zoom');
  cbZoom.Items[0] := TextByKey('noise-zoom-fit');
  cbZoom.ItemIndex := 1;
  chkCompare.Caption := TextByKey('noise-compare');
  btnReset.Caption := TextByKey('noise-reset');
  btnOK.Caption := TextByKey('common-ok');
  btnCancel.Caption := TextByKey('common-cancel');
  Scroll.DoubleBuffered := true;
end;

// name, box with the value, slider
procedure TNoiseWindow.AddBox(slider: TTrackBar; name: TLabel);
var
  box: TNumberBox;
begin
  box := TNumberBox.Create(self);
  box.Tag := PtrInt(slider);
  box.Parent := slider.Parent;
  box.Width := Scale96ToForm(46);
  box.Left := slider.Left;
  box.TabOrder := slider.TabOrder;
  box.OnNumber := BoxChange;
  slider.Width := slider.Width - box.Width - Scale96ToForm(2);
  slider.Left := box.Left + box.Width + Scale96ToForm(2);
  name.FocusControl := box;
  SetLength(FBoxes, Length(FBoxes) + 1);
  FBoxes[High(FBoxes)] := box;
end;

function TNoiseWindow.BoxOf(slider: TControl): TNumberBox;
var
  i: integer;
begin
  Result := nil;
  for i := 0 to High(FBoxes) do
    if FBoxes[i].Tag = PtrInt(slider) then Result := FBoxes[i];
end;

// The value that belongs to a slider: it can be higher than the end of the slider, if it was typed
function TNoiseWindow.ValueOf(slider: TControl; out most: integer): integer;
var
  p: TNoiseParam;
begin
  Result := 0;
  most := 100;
  for p := Low(TNoiseParam) to High(TNoiseParam) do
    if slider = FSliders[p] then begin
      Result := FNoise.Params[p];
      most := NoiseMost[p];
    end;
  if slider = tbSpeckles then Result := FNoise.Speckles
  else if slider = tbDetail then Result := FNoise.Detail
  else if slider = tbSpots then Result := FNoise.Spots
  else if slider = tbBalance then begin
    Result := FNoise.Balance;
    most := MAX_BALANCE;
  end
  else if slider = tbTolerance then begin
    Result := FNoise.Tolerance;
    most := MAX_TOLERANCE;
  end
  else if slider = tbSpotSize then begin
    Result := FNoise.SpotSize;
    most := MAX_SPOT_SIZE;
  end;
end;

procedure TNoiseWindow.SetValue(slider: TControl; value: integer);
var
  p: TNoiseParam;
begin
  for p := Low(TNoiseParam) to High(TNoiseParam) do
    if (slider = FSliders[p]) and FNoise.Has(p) then FNoise.Params[p] := value;
  if slider = tbSpeckles then FNoise.Speckles := value
  else if slider = tbDetail then FNoise.Detail := value
  else if slider = tbSpots then FNoise.Spots := value
  else if slider = tbBalance then FNoise.Balance := value
  else if slider = tbTolerance then FNoise.Tolerance := value
  else if slider = tbSpotSize then FNoise.SpotSize := value;
end;

procedure TNoiseWindow.BoxChange(Sender: TObject);
begin
  if FLoading then exit;
  SetValue(TControl((Sender as TNumberBox).Tag), TNumberBox(Sender).Number);
  ShowSettings;
  Later;
end;

// the bottom of the window, with its buttons, must not be under the taskbar
procedure TNoiseWindow.FormShow(Sender: TObject);
var
  area: TRect;
begin
  if Parent <> nil then exit;
  area := Monitor.WorkareaRect;
  if (area.Right > area.Left) and (area.Bottom > area.Top) then begin
    Left := Max(area.Left, Min(Left, area.Right - Width - 16));
    Top := Max(area.Top, Min(Top, area.Bottom - Height - 40));
  end;
end;

procedure TNoiseWindow.FormDestroy(Sender: TObject);
begin
  StopThread;
  Application.RemoveAsyncCalls(self);
  if FOwned then FRenderer.Free
  else if FRenderer <> nil then FRenderer.OnProgress := nil;
  FCP.Free;
  FOriginal.Free;
  FResult.Free;
end;

procedure TNoiseWindow.FormCloseQuery(Sender: TObject; var CanClose: Boolean);
begin
  Timer.Enabled := false;
  RenderTimer.Enabled := false;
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
  ShowSettings;
  ShowQuality(true);
  ZoomChange(nil);
  StartThread;
end;

procedure TNoiseWindow.StartThread;
begin
  FInfo := Format(TextByKey('noise-preview-info'), [FCP.Width, FCP.Height, FCP.sample_density]);
  lblInfo.Caption := FInfo;
  FThread := TRenderThread.Create;
  FThread.OnFinished := ThreadFinished;
  FThread.OnProgress := ShowProgress;
  FThread.NrThreads := PreviewThreads;
  FReserve := Max(MAX_NOISE_MARGIN, FNoise.Margin(1));
  FThread.ReserveMargin := FReserve;
  FThread.KeepBuckets := true;
  FThread.KeepDepths := true;
  FThread.SetCP(FCP);
  FThread.Resume;
end;

procedure TNoiseWindow.UseRenderer(renderer: TBaseRenderer; cp: TControlPoint);
var
  given: TNoiseSettings;
begin
  LeaveRenderer;
  FCP.Free;
  FCP := cp.Clone;
  FRenderer := renderer;
  FRenderer.OnProgress := ShowProgress;
  // it is already developed: with large pictures it would take time
  FResult.Assign(FRenderer.GetImage);
  FCurrent := true;
  FInfo := Format(TextByKey('noise-final-info'), [FResult.Width, FResult.Height]);
  if not FRenderer.DepthsKnown then FInfo := FInfo + ' ' + TextByKey('noise-flat');
  lblInfo.Caption := FInfo;
  ShowSettings;
  ShowQuality(false);
  NeedOriginal;
  ZoomChange(nil);
  given := FRenderer.Noise;
  if not CompareMem(@given, @FNoise, SizeOf(given)) then Timer.Enabled := true;
end;

procedure TNoiseWindow.LeaveRenderer;
begin
  Timer.Enabled := false;
  if not FOwned and (FRenderer <> nil) then begin
    FRenderer.OnProgress := nil;
    FRenderer := nil;
  end;
  FHasOriginal := false;
  FCurrent := false;
end;

procedure TNoiseWindow.ChangeFlame(cp: TControlPoint);
begin
  FCP.Free;
  FCP := cp.Clone;
  ShowQuality(false);
  FHasOriginal := false;
  NeedOriginal;
  Apply;
end;

procedure TNoiseWindow.Finish;
begin
  if (FRenderer <> nil) and (Timer.Enabled or not FCurrent) then Apply;
end;

procedure TNoiseWindow.PutIn(place: TWinControl);
var
  c: TControl;
begin
  // the points are what they are, and there is nothing to confirm
  for c in TArray<TControl>.Create(lblDensity, cbDensity, lblFilter, edFilter, lblOversample, edOversample, btnOK, btnCancel) do
    c.Visible := false;
  btnOK.Default := false;
  btnCancel.Cancel := false;
  for c in TArray<TControl>.Create(lblZoom, cbZoom, chkCompare, lblInfo, Progress) do c.Top := c.Top - Scale96ToForm(52);
  btnReset.Top := Progress.Top + Progress.Height + Scale96ToForm(8);
  cbZoom.ItemIndex := 0;
  chkCompare.Checked := false;
  Position := poDesigned;
  BorderStyle := bsNone;
  Constraints.MinHeight := 0;
  Constraints.MinWidth := 0;
  Parent := place;
  Align := alClient;
  ShowSettings;
  Visible := true;
end;

procedure TNoiseWindow.ShowQuality(editable: boolean);
begin
  FLoading := true;
  cbDensity.Text := FloatToStr(FCP.sample_density);
  edFilter.Value := FCP.spatial_filter_radius;
  edOversample.Value := FCP.spatial_oversample;
  FLoading := false;
  // the points of a finished render are what they are
  cbDensity.Enabled := editable;
  edFilter.Enabled := editable;
  edOversample.Enabled := editable;
end;

// From the fields to the flame of the preview; true if something is different
function TNoiseWindow.ReadQuality: boolean;
var
  density: double;
begin
  if not TryStrToFloat(Trim(cbDensity.Text), density) or (density <= 0) then density := FCP.sample_density;
  Result := (density <> FCP.sample_density) or (edOversample.Value <> FCP.spatial_oversample)
    or (Abs(edFilter.Value - FCP.spatial_filter_radius) > 0.0005);
  FCP.sample_density := density;
  FCP.spatial_oversample := edOversample.Value;
  if Abs(edFilter.Value - FCP.spatial_filter_radius) > 0.0005 then FCP.spatial_filter_radius := edFilter.Value;
end;

procedure TNoiseWindow.QualityChange(Sender: TObject);
begin
  if FLoading or (FCP = nil) then exit;
  // wait until the number is complete
  RenderTimer.Enabled := false;
  RenderTimer.Enabled := true;
end;

procedure TNoiseWindow.RenderTimerTimer(Sender: TObject);
begin
  RenderTimer.Enabled := false;
  if ReadQuality then Restart;
end;

procedure TNoiseWindow.Restart;
begin
  StopThread;
  if FOwned then FRenderer.Free;
  FRenderer := nil;
  FOwned := false;
  Progress.Position := 0;
  StartThread;          // the old picture stays until the new one is ready
end;

procedure TNoiseWindow.ThreadFinished(Sender: TObject);
begin
  // not here: the thread, which is calling, is about to be destroyed
  if Sender = FThread then Application.QueueAsyncCall(TakePreview, FThread.ThreadID);
end;

procedure TNoiseWindow.TakePreview(Data: PtrInt);
var
  problem: string;
begin
  if (FThread = nil) or (PtrInt(FThread.ThreadID) <> Data) then exit;
  FThread.WaitFor;
  problem := FThread.Problem;
  if problem <> '' then begin
    FreeAndNil(FThread);
    lblInfo.Caption := TextByKey('noise-failed') + ' ' + problem;
    exit;
  end;
  FRenderer := FThread.GetRenderer;
  FOwned := true;
  FreeAndNil(FThread);
  FRenderer.OnProgress := ShowProgress;
  if not FRenderer.DepthsKnown then FInfo := FInfo + ' ' + TextByKey('noise-flat');
  lblInfo.Caption := FInfo;
  DevelopOriginal;
  FResult.Assign(FOriginal);
  ZoomChange(nil);
  Apply;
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
  FCurrent := false;
  FRenderer.Noise := nothing;
  FRenderer.UpdateImage(FCP);
  FOriginal.Assign(FRenderer.GetImage);
  FHasOriginal := true;
end;

// only when it is looked at
procedure TNoiseWindow.NeedOriginal;
begin
  if FHasOriginal or (FRenderer = nil) or not chkCompare.Checked then exit;
  Screen.Cursor := crHourGlass;
  try
    DevelopOriginal;
  finally
    Screen.Cursor := crDefault;
  end;
end;

procedure TNoiseWindow.CompareClick(Sender: TObject);
begin
  NeedOriginal;
  View.Invalidate;
end;

procedure TNoiseWindow.Apply;
begin
  Timer.Enabled := false;
  if FRenderer = nil then exit;       // the points are still being calculated
  if FOwned and (FNoise.Margin(1) > FReserve) then begin
    // wider than usual: it needs points farther from the picture than those there are
    Restart;
    exit;
  end;
  Screen.Cursor := crHourGlass;
  try
    FRenderer.Noise := FNoise;
    FRenderer.UpdateImage(FCP);
    FResult.Assign(FRenderer.GetImage);
    FCurrent := true;
    if not FOwned and (FRenderer.Noise.Margin(1) < FNoise.Margin(1)) then begin
      // a finished render has the points it has: the widest that they allow
      FNoise := FRenderer.Noise;
      ShowSettings;
    end;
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
var
  p: TNoiseParam;
  y, step: integer;

  procedure Place(l: TLabel; c: TControl; shown: boolean);
  var
    box: TNumberBox;
  begin
    l.Visible := shown;
    c.Visible := shown;
    box := BoxOf(c);
    if box <> nil then box.Visible := shown;
    if not shown then exit;
    c.Top := y;
    if box <> nil then box.Top := y + (c.Height - box.Height) div 2;
    l.Top := y + (c.Height - l.Height) div 2;
    inc(y, step);
  end;

begin
  step := Scale96ToForm(26);
  y := lblHint.Top + lblHint.Height + step div 6;
  for p := Low(TNoiseParam) to High(TNoiseParam) do Place(FLabels[p], FSliders[p], FNoise.Has(p));
  Place(lblDetail, tbDetail, FNoise.Method <> nmNone);
  Place(lblBalance, tbBalance, FNoise.Method <> nmNone);
  Place(lblSpace, cbSpace, FNoise.Method <> nmNone);
  Place(lblTolerance, tbTolerance, FNoise.InDepth);
  Place(lblSpeckles, tbSpeckles, true);
  Place(lblSpots, tbSpots, true);
  Place(lblSpotSize, tbSpotSize, FNoise.Spots > 0);
  cbSpace.Parent.Invalidate;     // the combo box leaves its picture where it was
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
  tbBalance.Position := FNoise.Balance;
  tbSpots.Position := FNoise.Spots;
  tbSpotSize.Position := FNoise.SpotSize;
  cbSpace.ItemIndex := Ord(FNoise.Space);
  tbTolerance.Position := FNoise.Tolerance;
  FLoading := false;
  PlaceLines;
  ShowLabels;
end;

procedure TNoiseWindow.ShowLabels;
var
  i, value, most: integer;
  slider: TTrackBar;
  p: TNoiseParam;
begin
  lblHint.Caption := TextByKey('noise-hint-' + MethodKeys[FNoise.Method]);
  for p := Low(TNoiseParam) to High(TNoiseParam) do
    FLabels[p].Caption := TextByKey('noise-param-' + NoiseParamNames[p]);
  lblSpeckles.Caption := TextByKey('noise-speckles');
  lblDetail.Caption := TextByKey('noise-detail');
  lblBalance.Caption := TextByKey('noise-balance');
  lblSpots.Caption := TextByKey('noise-spots');
  lblSpotSize.Caption := TextByKey('noise-spotsize');
  lblTolerance.Caption := TextByKey('noise-tolerance');
  for i := 0 to High(FBoxes) do begin
    slider := TTrackBar(FBoxes[i].Tag);
    value := ValueOf(slider, most);
    if slider = tbBalance then FBoxes[i].SetRange(-most, most)
    else FBoxes[i].SetRange(slider.Min, most);
    FBoxes[i].Number := value;
    FBoxes[i].Hint := slider.Hint;
  end;
  btnReset.Enabled := FNoise.Changed;
end;

procedure TNoiseWindow.SettingsChange(Sender: TObject);
begin
  if FLoading then exit;
  // each method comes back with the values it had
  if Sender = cbMethod then FNoise.Method := TNoiseMethod(Max(0, cbMethod.ItemIndex))
  else if Sender = cbSpace then FNoise.Space := TNoiseSpace(Max(0, cbSpace.ItemIndex))
  // only the one that moved: the others may stand for a value beyond their end
  else if Sender is TTrackBar then SetValue(TTrackBar(Sender), TTrackBar(Sender).Position);
  ShowSettings;
  Later;
end;

// wait until the slider stops
procedure TNoiseWindow.Later;
begin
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
  if FResult.Width > 0 then begin
    w := FResult.Width;
    h := FResult.Height;
  end;
  case cbZoom.ItemIndex of
    0: scale := Min(Max(50, Scroll.ClientWidth) / w, Max(50, Scroll.ClientHeight) / h);
    2: scale := 2;
    3: scale := 4;
    else scale := 1;
  end;
  w := Max(1, Round(w * scale));
  h := Max(1, Round(h * scale));
  View.SetBounds(Max(0, (Scroll.ClientWidth - w) div 2) - Scroll.HorzScrollBar.Position,
    Max(0, (Scroll.ClientHeight - h) div 2) - Scroll.VertScrollBar.Position, w, h);
  View.Invalidate;
end;

procedure TNoiseWindow.ViewPaint(Sender: TObject);
var
  line, cut: integer;
begin
  if FResult.Width = 0 then begin
    View.Canvas.Brush.Color := clBlack;
    View.Canvas.FillRect(0, 0, View.Width, View.Height);
    exit;
  end;
  View.Canvas.StretchDraw(Rect(0, 0, View.Width, View.Height), FResult);
  if not chkCompare.Checked or not FHasOriginal then exit;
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
