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
  ExtCtrls, ComCtrls, Spin, ControlPoint, RenderingInterface, RenderThread, NoiseReduction, NoiseTuning, NumberBox, LayerGrid;

type
  // looks for the best settings while the window goes on
  TNoiseChooser = class(TThread)
  private
    FOwner: TObject;
    FTuner: TNoiseTuner;
    FShown: integer;
    FZone: TNoiseZone;
    FNumber: PtrInt;       // an old message must not be taken for that of the next one
    procedure Advance(prog: double);
  protected
    procedure Execute; override;
  public
    Noise: TNoiseSettings;
    Found: boolean;
    Problem: string;
    Part: integer;         // 0 to 100
    constructor Create(owner: TObject; renderer: TBaseRenderer; where: TTuneWhere; const start: TNoiseSettings);
    destructor Destroy; override;
    procedure Stop;
    property Tuner: TNoiseTuner read FTuner;
  end;

  TNoiseWindow = class(TForm)
    pnlSide: TPanel;
    lblMethod: TLabel;
    cbMethod: TComboBox;
    lblHint: TLabel;
    lblSpeckles: TLabel;
    tbSpeckles: TTrackBar;
    lblDetail: TLabel;
    tbDetail: TTrackBar;
    lblAmount: TLabel;
    tbAmount: TTrackBar;
    lblRest: TLabel;
    tbRest: TTrackBar;
    lblBalance: TLabel;
    tbBalance: TTrackBar;
    lblSpots: TLabel;
    tbSpots: TTrackBar;
    lblSpotSize: TLabel;
    tbSpotSize: TTrackBar;
    lblPlace: TLabel;
    cbPlace: TComboBox;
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
    pnlPicture: TPanel;
    pnlWhere: TPanel;
    lblWhere: TLabel;
    cbWhere: TComboBox;
    btnAuto: TButton;
    lblGoal: TLabel;
    cbGoal: TComboBox;            // a number can be typed too
    lblKeep: TLabel;
    cbKeep: TComboBox;
    btnApply: TButton;            // only while a new zone waits
    lblAuto: TLabel;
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
    procedure ViewMouseUp(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
    procedure WhereChange(Sender: TObject);
    procedure btnAutoClick(Sender: TObject);
    procedure GoalChange(Sender: TObject);
    procedure ScrollResize(Sender: TObject);
    procedure btnApplyClick(Sender: TObject);
  private
    FShownAt: QWord;             // when the panel was changed by the tuning
    FChooser: TNoiseChooser;      // nil: nothing is being chosen
    FBoxHeight, FSliderHeight: integer;
    FHasAmount: boolean;          // settings of before, or of the command line: the amount is not 100 %
    FDrawing: boolean;
    FStartPoint: TPoint;
    FZone, FZoneBefore: TNoiseZone;   // the last one that was drawn, and that before it
    FThread: TRenderThread;       // calculates the preview
    FRenderer: TBaseRenderer;     // the finished one: ours, or that of the caller
    FOwned: boolean;
    FCP: TControlPoint;
    FOriginal, FResult: TBitmap;
    FNoise: TNoiseSettings;
    FSeen: TNoiseSettings;        // those of the picture that is shown
    FWaits: boolean;              // the zone in use was drawn again, and nobody asked to apply it yet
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
    FTabs: TTabControl;                   // the settings of the whole picture, or the table of the layers
    FLayers: TLayerGrid;
    FAddLayer, FRemoveLayer: TButton;
    FLayersHint: TLabel;
    procedure MakeLayers;
    procedure TabChange(Sender: TObject);
    procedure LayersChange(Sender: TObject);
    procedure AddLayerClick(Sender: TObject);
    procedure RemoveLayerClick(Sender: TObject);
    procedure ShowLayers;
    function LayersSeen: boolean;
    procedure SetNoise(const value: TNoiseSettings);
    procedure StartChoice;
    procedure Say(const text: string);
    procedure ShowIdle;
    function ZoneSeen: boolean;
    procedure PlaceWhere;
    procedure WhereResize(Sender: TObject);
    procedure ShowWhere;
    function Changes(const old, new: TNoiseSettings): string;
    procedure ShowChoice(Data: PtrInt);
    procedure TakeChoice(Data: PtrInt);
    function Drawn(X, Y: integer): TNoiseZone;
    procedure AddBox(slider: TTrackBar; name: TLabel);
    procedure BoxChange(Sender: TObject);
    function ValueOf(slider: TControl; out most: integer): integer;
    procedure SetValue(slider: TControl; value: integer);
    procedure Later;
    procedure WaitForUser;
    procedure Develop;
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
    // what waits counts from the next development
    procedure Accept;
    property Waits: boolean read FWaits;
    // "keep": the best values that it has found until now remain. True if there were
    function StopChoice(keep: boolean = false): boolean;
    procedure Choose;             // as with the button
    function Choosing: boolean;
    function BoxOf(slider: TControl): TNumberBox;
    function MarkColor: TColor;                // of what a trial changes
    function TuningHasBest: boolean;           // stopping it now would leave something
    property Noise: TNoiseSettings read FNoise write SetNoise;
    property LayerTable: TLayerGrid read FLayers;
    property Tabs: TTabControl read FTabs;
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
// true if the user confirmed; cp has the size and the quality of the final render, which can be changed too, unless
// only the noise can be
function EditNoise(var noise: TNoiseSettings; cp: TControlPoint; onlyNoise: boolean = false): boolean;

implementation

uses
  Math, Global, Translation;

{$R *.lfm}

const
  MethodKeys: array[TNoiseMethod] of string = ('none', 'statistical', 'adaptive', 'nlm', 'adaptivenlm', 'bilateral', 'median');

function NoiseSummary(const noise: TNoiseSettings): string;
begin
  Result := TextByKey('noise-method-' + MethodKeys[noise.Method]);
  if noise.InDepth then Result := Result + ', 3D';
  if (noise.Method <> nmNone) and noise.Changed then Result := Result + ', ' + TextByKey('noise-summary-changed');
  if (noise.Amount <> 100) and (noise.OnBuckets or noise.OnPixels) then Result := Result + ', ' + Format(TextByKey('noise-amount-done'), [noise.Amount]);
  if noise.Layered then Result := Result + ', ' + Format(TextByKey('noise-summary-layers'), [noise.LayerCount]);
  if noise.Zone.Used and noise.Active then Result := Result + ', ' + TextByKey('noise-summary-zone');
  if noise.Speckles > 0 then
    Result := Result + ', ' + Format(TextByKey('noise-summary-speckles'), [noise.Speckles]);
end;

function EditNoise(var noise: TNoiseSettings; cp: TControlPoint; onlyNoise: boolean): boolean;
var
  window: TNoiseWindow;
begin
  window := TNoiseWindow.Create(Application);
  try
    window.Noise := noise;
    window.StartPreview(cp, PREVIEW_WIDTH, PREVIEW_HEIGHT);
    if onlyNoise then window.ShowQuality(false);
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

{ TNoiseChooser }

var
  Choosers: PtrInt = 0;

constructor TNoiseChooser.Create(owner: TObject; renderer: TBaseRenderer; where: TTuneWhere; const start: TNoiseSettings);
begin
  inherited Create(true);
  inc(Choosers);
  FNumber := Choosers;
  FOwner := owner;
  Noise := start;
  FZone := start.Zone;
  FTuner := TNoiseTuner.Create(renderer, where, start.Zone, PreviewThreads);
  FTuner.OnProgress := Advance;
end;

destructor TNoiseChooser.Destroy;
begin
  FTuner.Free;
  inherited;
end;

procedure TNoiseChooser.Stop;
begin
  FTuner.Stopped := true;
end;

procedure TNoiseChooser.Advance(prog: double);
begin
  Part := Round(100 * prog);
  // each trial is told, also when the progress is the same
  if FTuner.Tried * 1000 + Part = FShown then exit;
  FShown := FTuner.Tried * 1000 + Part;
  Application.QueueAsyncCall((FOwner as TNoiseWindow).ShowChoice, 0);
end;

procedure TNoiseChooser.Execute;
begin
  try
    Found := FTuner.Run(Noise);
    Problem := FTuner.Problem;
  except
    on E: Exception do Problem := E.Message;
  end;
  Application.QueueAsyncCall((FOwner as TNoiseWindow).TakeChoice, FNumber);
end;

{ TNoiseWindow }

function TNoiseWindow.TuningHasBest: boolean;
var
  best: TNoiseSettings;
  removed, wrong: double;
begin
  Result := Choosing and FChooser.Tuner.BestSoFar(best, removed, wrong);
end;

function TNoiseWindow.Choosing: boolean;
begin
  Result := FChooser <> nil;
end;

// The renderer is about to change, or somebody has something else to do
function TNoiseWindow.StopChoice(keep: boolean): boolean;
var
  best: TNoiseSettings;
  removed, wrong: double;
  tried: integer;
begin
  Result := false;
  if FChooser = nil then exit;
  FChooser.Stop;
  WaitOnly(FChooser);
  // it may have ended just now
  if FChooser.Found then begin
    best := FChooser.Noise;
    removed := FChooser.Tuner.Removed;
    wrong := FChooser.Tuner.ErrorLeft;
    Result := keep;
  end
  else Result := FChooser.Tuner.BestSoFar(best, removed, wrong) and keep;
  tried := FChooser.Tuner.Tried;
  FreeAndNil(FChooser);
  if Result then begin
    FNoise := best;
    FHasAmount := false;
    FCurrent := false;
    Accept;
  end;
  Progress.Position := 0;
  ShowIdle;
  ShowSettings;       // the panel had the values of the last trial
  Changes(FNoise, FNoise);
  if not keep then exit;
  if not Result then Say(TextByKey('noise-auto-early'))
  else if best.Method = nmNone then Say(TextByKey('noise-auto-nothing'))
  else Say(TextByKey('noise-method-' + MethodKeys[best.Method]) + ': ' + Format(TextByKey('noise-auto-stopped'), [Max(0, Round(100 * removed)), Round(100 * wrong), tried]));
end;

procedure TNoiseWindow.btnAutoClick(Sender: TObject);
begin
  StartChoice;
end;

procedure TNoiseWindow.Say(const text: string);
begin
  lblAuto.Caption := text;
  lblAuto.Hint := text;
end;

// what there is to do before it starts
procedure TNoiseWindow.ShowIdle;
begin
  if FWaits then Say(TextByKey('noise-where-waits'))
  else if (cbWhere.ItemIndex = Ord(twZone)) and not FZone.Used then Say(TextByKey('noise-auto-draw'))
  else Say(TextByKey('noise-auto-idle'));
end;

// the user can draw it, and sees it
function TNoiseWindow.ZoneSeen: boolean;
begin
  Result := (cbWhere.ItemIndex = Ord(twZone)) or FNoise.Zone.Used;
end;

// "80", "80 %"; whatever is not a number leaves the choice to the program
function GoalOf(const text: string): integer;
var
  c: char;
begin
  Result := 0;
  for c in text do
    if (c in ['0'..'9']) and (Result < 1000) then Result := 10 * Result + Ord(c) - Ord('0')
    else if (Result > 0) and (c in [',', '.']) then break;
  Result := EnsureRange(Result, 0, 99);
end;

procedure TNoiseWindow.GoalChange(Sender: TObject);
begin
  if FLoading then exit;
  StopChoice;
  NoiseGoal := GoalOf(cbGoal.Text);
  ShowIdle;
end;

procedure TNoiseWindow.btnApplyClick(Sender: TObject);
begin
  Apply;
end;

procedure TNoiseWindow.StartChoice;
var
  start: TNoiseSettings;
  where: TTuneWhere;
begin
  if Choosing then begin
    // first the panel is seen, then the picture follows: a large one takes some seconds
    if StopChoice(true) then Timer.Enabled := true;
    exit;
  end;
  if FRenderer = nil then exit;
  where := TTuneWhere(Max(0, cbWhere.ItemIndex));
  if (where = twZone) and not FZone.Used then begin
    Say(TextByKey('noise-auto-draw'));
    exit;
  end;
  if (cbKeep.ItemIndex = 1) and (FNoise.Method = nmNone) then begin
    Say(TextByKey('noise-auto-method'));
    exit;
  end;
  Timer.Enabled := false;
  start := FNoise;
  start.Everywhere;
  if where = twZone then start.Zone := FZone;
  FChooser := TNoiseChooser.Create(self, FRenderer, where, start);
  FChooser.Tuner.Goal := GoalOf(cbGoal.Text);
  FChooser.Tuner.KeepMethod := cbKeep.ItemIndex = 1;
  Say(TextByKey('noise-auto-working'));
  FShownAt := 0;
  ShowWhere;
  FChooser.Start;
end;

procedure TNoiseWindow.Choose;
begin
  if not Choosing then btnAutoClick(btnAuto);
end;

// the system has colours for this, but they cannot be read on every theme
function TNoiseWindow.MarkColor: TColor;
var
  back: TColor;
begin
  back := ColorToRGB(clBtnFace);
  if 299 * Red(back) + 587 * Green(back) + 114 * Blue(back) > 128000 then Result := RGBToColor(0, 84, 180)
  else Result := RGBToColor(120, 190, 255);
end;

// "Strength 12 → 5", with the names of those that changed in another colour. Empty if they are too many to be told
function TNoiseWindow.Changes(const old, new: TNoiseSettings): string;
var
  p: TNoiseParam;
  count: integer;

  procedure Look(name: TLabel; const before, after: string); overload;
  begin
    if (before = after) or (old.Method <> new.Method) then begin
      name.Font.Color := clDefault;
      name.Font.Style := [];
      exit;
    end;
    name.Font.Color := MarkColor;
    name.Font.Style := [fsBold];
    inc(count);
    if Result <> '' then Result := Result + ', ';
    Result := Result + name.Caption + ' ' + before + ' → ' + after;
  end;

  procedure Look(name: TLabel; before, after: integer); overload;
  begin
    Look(name, IntToStr(before), IntToStr(after));
  end;

begin
  Result := '';
  count := 0;
  for p := Low(TNoiseParam) to High(TNoiseParam) do
    if new.Has(p) then Look(FLabels[p], old.Params[p], new.Params[p]);
  Look(lblDetail, old.Detail, new.Detail);
  Look(lblBalance, old.Balance, new.Balance);
  Look(lblSpace, UpperCase(NoiseSpaceNames[old.Space]), UpperCase(NoiseSpaceNames[new.Space]));
  if new.InDepth then Look(lblTolerance, old.Tolerance, new.Tolerance);
  Look(lblSpeckles, old.Speckles, new.Speckles);
  Look(lblSpots, old.Spots, new.Spots);
  if new.Spots > 0 then Look(lblSpotSize, old.SpotSize, new.SpotSize);
  if new.Zone.Used then Look(lblRest, old.Rest, new.Rest);
  if count > 3 then Result := '';
end;

// the lists and the sliders follow the trials; what the user has remains his until the end
procedure TNoiseWindow.ShowChoice(Data: PtrInt);
const
  PAUSE = 120;       // ms: with small pictures the trials are faster than the eyes
var
  trial, from, best, own: TNoiseSettings;
  removed, wrong: double;
  text: string;
  i: integer;
begin
  if not Choosing then exit;
  Progress.Position := EnsureRange(FChooser.Part, 0, 100);
  if not FChooser.Tuner.Trial(trial, from) or (GetTickCount64 - FShownAt < PAUSE) then exit;
  FShownAt := GetTickCount64;
  // what it changes is marked in the panel too
  text := Changes(from, trial);
  if text = '' then text := TextByKey('noise-method-' + MethodKeys[trial.Method]);
  text := Format(TextByKey('noise-auto-trying'), [FChooser.Tuner.Tried + 1, text]);
  if FChooser.Tuner.BestSoFar(best, removed, wrong) then
    text := text + '. ' + Format(TextByKey('noise-auto-best'), [Max(0, Round(100 * removed)), Round(100 * wrong)]);
  Say(text);
  // somebody is using them: the change will stop the tuning
  if cbMethod.DroppedDown or cbSpace.DroppedDown or cbPlace.DroppedDown then exit;
  for i := 0 to High(FBoxes) do
    if FBoxes[i].Focused and FBoxes[i].Modified then exit;
  if LayersSeen and FLayers.EditorMode then exit;
  own := FNoise;
  trial.Zone := FChooser.FZone;
  // the search has come to the layers: they are what moves
  if trial.Layered and not FLayers.Noise.Layered then FTabs.TabIndex := 1;
  FNoise := trial;
  try
    ShowSettings;
    if trial.Layered then FLayers.Show(trial, from);
  finally
    FNoise := own;
  end;
end;

procedure TNoiseWindow.TakeChoice(Data: PtrInt);
var
  found: boolean;
  text: string;
  goal, removed: integer;
begin
  if (FChooser = nil) or (FChooser.FNumber <> Data) then exit;
  WaitOnly(FChooser);
  found := FChooser.Found;
  if found then begin
    // everything that it found is in the panel, and nowhere else
    FNoise := FChooser.Noise;
    FHasAmount := false;
    goal := FChooser.Tuner.Goal;
    removed := Round(100 * FChooser.Tuner.Removed);
    if not FNoise.Active then text := TextByKey('noise-auto-nothing')
    else if removed < 0 then text := Format(TextByKey('noise-auto-done'), [FChooser.Tuner.Tried])
    else if (goal > 0) and (removed < goal - 1) then text := Format(TextByKey('noise-auto-less'), [removed, goal])
    else text := Format(TextByKey('noise-auto-removed'), [removed, Round(100 * FChooser.Tuner.ErrorLeft), FChooser.Tuner.Tried]);
    if FNoise.Method <> nmNone then text := TextByKey('noise-method-' + MethodKeys[FNoise.Method]) + ': ' + text;
  end
  else if FChooser.Problem <> '' then text := FChooser.Problem
  else text := TextByKey('noise-auto-few');
  FreeAndNil(FChooser);
  Progress.Position := 0;
  if found then begin
    Accept;
    ShowSettings;
    Changes(FNoise, FNoise);
    Timer.Enabled := true;      // the panel first, then the picture
  end;
  Say(text);
  ShowWhere;
end;

// one after the other, however long their texts are, in as many rows as they need; the message is below them
procedure TNoiseWindow.PlaceWhere;
var
  x, height, line: integer;
  previous, row: TControl;

  procedure Put(c: TControl; gap: integer);
  begin
    c.AnchorSideLeft.Control := previous;
    if previous = pnlWhere then c.AnchorSideLeft.Side := asrLeft else c.AnchorSideLeft.Side := asrRight;
    c.BorderSpacing.Left := Scale96ToForm(gap);
    c.BorderSpacing.Top := 0;
    if row = nil then begin
      c.AnchorSideTop.Control := pnlWhere;
      c.AnchorSideTop.Side := asrTop;
      c.BorderSpacing.Top := height + Max(0, (line - c.Height) div 2);
      row := c;
    end
    else begin
      c.AnchorSideTop.Control := row;
      c.AnchorSideTop.Side := asrCenter;
    end;
    c.Anchors := c.Anchors + [akLeft, akTop];
    previous := c;
  end;

  // the name and its box stay together
  procedure Add(name, box: TControl);
  var
    needed: integer;
  begin
    needed := box.Width + Scale96ToForm(14);
    if name <> nil then inc(needed, name.Width + Scale96ToForm(6));
    if (x > 0) and (x + needed > pnlWhere.ClientWidth) then begin
      x := 0;
      inc(height, line);
      previous := pnlWhere;
      row := nil;
    end;
    // the box is the highest: the row is where it is
    if row = nil then begin
      if name <> nil then begin
        Put(box, 0);
        previous := pnlWhere;
        Put(name, 8);
        previous := name;
        box.AnchorSideLeft.Control := name;
        box.AnchorSideLeft.Side := asrRight;
        box.BorderSpacing.Left := Scale96ToForm(6);
        previous := box;
      end
      else Put(box, 8);
    end
    else begin
      if name <> nil then Put(name, 14);
      Put(box, 6 + 8 * Ord(name = nil));
    end;
    inc(x, needed);
  end;

begin
  line := Scale96ToForm(32);
  height := Scale96ToForm(2);
  x := 0;
  previous := pnlWhere;
  row := nil;
  Add(lblWhere, cbWhere);
  Add(lblGoal, cbGoal);
  Add(lblKeep, cbKeep);
  Add(nil, btnAuto);
  inc(height, line);
  // always with the height of the button: the picture must not move when it appears
  previous := pnlWhere;
  row := nil;
  Put(btnApply, 8);
  if not btnApply.Visible then previous := pnlWhere;
  // on its own: a control that is not seen holds nothing in its place
  row := nil;
  Put(lblAuto, 8);
  inc(height, line);
  if pnlWhere.Height <> height then pnlWhere.Height := height;
end;

procedure TNoiseWindow.WhereResize(Sender: TObject);
begin
  PlaceWhere;
end;

procedure TNoiseWindow.ShowWhere;
begin
  if Choosing then btnAuto.Caption := TextByKey('noise-auto-stop')
  else btnAuto.Caption := TextByKey('noise-auto');
  btnAuto.Enabled := FRenderer <> nil;
  if cbWhere.ItemIndex < 0 then cbWhere.ItemIndex := 0;
  if ZoneSeen then View.Cursor := crCross else View.Cursor := crDefault;
  if btnApply.Visible <> FWaits then begin
    btnApply.Visible := FWaits;
    PlaceWhere;
  end;
end;

// Drawing an area again needs the picture as it is: it changes when the user asks for it
procedure TNoiseWindow.WaitForUser;
begin
  StopChoice;
  Timer.Enabled := false;
  FWaits := (FNoise.Active or FSeen.Active) and not CompareMem(@FNoise, @FSeen, SizeOf(FNoise));
  ShowIdle;
end;

procedure TNoiseWindow.Accept;
var
  waited: boolean;
begin
  waited := FWaits;
  FWaits := false;
  FSeen := FNoise;
  if waited then ShowIdle;
  ShowWhere;
end;

// it only says where the automatic choice will look
procedure TNoiseWindow.WhereChange(Sender: TObject);
begin
  if FLoading then exit;
  StopChoice;
  ShowIdle;
  ShowSettings;
  View.Invalidate;
end;

function TNoiseWindow.Drawn(X, Y: integer): TNoiseZone;
begin
  Result.SetRect(Rect(Min(X, FStartPoint.X), Min(Y, FStartPoint.Y), Max(X, FStartPoint.X), Max(Y, FStartPoint.Y)),
    Max(1, View.Width), Max(1, View.Height));
end;

function TNoiseWindow.ScrollingPart: TWinControl;
begin
  Result := pnlSide;
end;

procedure TNoiseWindow.FormCreate(Sender: TObject);
var
  w: TTuneWhere;
  m: TNoiseMethod;
  p: TNoiseParam;
  goal: integer;
begin
  Noise := DefaultNoise;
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
  AddBox(tbAmount, lblAmount);
  AddBox(tbRest, lblRest);
  AddBox(tbDetail, lblDetail);
  AddBox(tbBalance, lblBalance);
  AddBox(tbTolerance, lblTolerance);
  AddBox(tbSpeckles, lblSpeckles);
  AddBox(tbSpots, lblSpots);
  AddBox(tbSpotSize, lblSpotSize);
  MakeLayers;
  lblPlace.Caption := TextByKey('noise-place');
  cbPlace.Items.Add(TextByKey('noise-where-whole'));
  cbPlace.Items.Add(TextByKey('noise-place-zone'));
  lblPlace.Hint := TextByKey('noise-place-tip');
  cbPlace.Hint := lblPlace.Hint;
  lblSpace.Caption := TextByKey('noise-space');
  cbSpace.Items.Add(TextByKey('noise-space-flat'));
  cbSpace.Items.Add(TextByKey('noise-space-depth'));
  lblSpace.Hint := TextByKey('noise-space-tip');
  cbSpace.Hint := lblSpace.Hint;
  lblTolerance.Hint := TextByKey('noise-tolerance-tip');
  tbTolerance.Hint := lblTolerance.Hint;
  lblAmount.Hint := TextByKey('noise-amount-tip');
  tbAmount.Hint := lblAmount.Hint;
  lblRest.Hint := TextByKey('noise-rest-tip');
  tbRest.Hint := lblRest.Hint;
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
  lblWhere.Caption := TextByKey('noise-where');
  for w := Low(TTuneWhere) to High(TTuneWhere) do cbWhere.Items.Add(TextByKey('noise-where-' + TuneWhereNames[w]));
  cbWhere.ItemIndex := 0;
  cbWhere.Hint := TextByKey('noise-where-tip');
  lblWhere.Hint := cbWhere.Hint;
  lblGoal.Caption := TextByKey('noise-goal');
  lblGoal.Hint := TextByKey('noise-goal-tip');
  cbGoal.Hint := lblGoal.Hint;
  cbGoal.Items.Add(TextByKey('noise-goal-best'));
  for goal in TArray<integer>.Create(50, 70, 80, 90, 95) do cbGoal.Items.Add(IntToStr(goal) + ' %');
  FLoading := true;
  if NoiseGoal = 0 then cbGoal.Text := cbGoal.Items[0] else cbGoal.Text := IntToStr(NoiseGoal) + ' %';
  FLoading := false;
  lblKeep.Caption := TextByKey('noise-keep');
  lblKeep.Hint := TextByKey('noise-keep-tip');
  cbKeep.Hint := lblKeep.Hint;
  cbKeep.Items.Add(TextByKey('noise-keep-best'));
  cbKeep.Items.Add(TextByKey('noise-keep-own'));
  cbKeep.ItemIndex := 0;
  btnAuto.Hint := TextByKey('noise-auto-tip');
  btnApply.Caption := TextByKey('common-apply');
  btnApply.Hint := TextByKey('noise-where-apply-tip');
  PlaceWhere;
  pnlWhere.OnResize := WhereResize;
  Scroll.OnResize := ScrollResize;
  ShowIdle;
  ShowWhere;
end;

// name, box with the value, slider
// What is for one kind of place only: a table, because each layer has as many values as the whole picture
procedure TNoiseWindow.MakeLayers;
var
  c: TControl;
  lower: integer;

  function Button(const key: string; click: TNotifyEvent): TButton;
  begin
    Result := TButton.Create(self);
    Result.Parent := pnlSide;
    Result.Caption := TextByKey(key);
    Result.Height := btnReset.Height;
    Result.OnClick := click;
  end;

begin
  FTabs := TTabControl.Create(self);
  FTabs.Parent := pnlSide;
  FTabs.Tabs.Add(TextByKey('noise-tab-whole'));
  FTabs.Tabs.Add(Format(TextByKey('noise-tab-layers'), [0]));
  FTabs.Hint := TextByKey('noise-tab-tip');
  FTabs.ShowHint := true;
  FTabs.TabOrder := 0;
  FTabs.SetBounds(lblMethod.Left, Scale96ToForm(6), lblMethod.Width, Scale96ToForm(28));
  FTabs.OnChange := TabChange;
  lower := Scale96ToForm(28);
  for c in TArray<TControl>.Create(lblMethod, cbMethod, lblHint) do c.Top := c.Top + lower;
  FLayers := TLayerGrid.Create(self);
  FLayers.Parent := pnlSide;
  FLayers.OnChanged := LayersChange;
  FAddLayer := Button('noise-layer-add', AddLayerClick);
  FRemoveLayer := Button('noise-layer-remove', RemoveLayerClick);
  FLayersHint := TLabel.Create(self);
  FLayersHint.Parent := pnlSide;
  FLayersHint.AutoSize := false;
  FLayersHint.WordWrap := true;
  FLayersHint.Caption := TextByKey('noise-layer-hint');
end;

function TNoiseWindow.LayersSeen: boolean;
begin
  Result := (FTabs <> nil) and (FTabs.TabIndex = 1);
end;

procedure TNoiseWindow.TabChange(Sender: TObject);
begin
  if FLoading then exit;
  PlaceLines;
end;

procedure TNoiseWindow.LayersChange(Sender: TObject);
var
  own: TNoiseSettings;
begin
  own := FLayers.Noise;
  StopChoice(true);
  FNoise.LayerCount := own.LayerCount;
  FNoise.Layers := own.Layers;
  ShowSettings;
  Later;
end;

procedure TNoiseWindow.AddLayerClick(Sender: TObject);
begin
  FLayers.AddOne;
end;

procedure TNoiseWindow.RemoveLayerClick(Sender: TObject);
begin
  FLayers.RemoveOne;
end;

procedure TNoiseWindow.ShowLayers;
begin
  FLayers.MarkColor := MarkColor;
  FLayers.Show(FNoise);
  FTabs.Tabs[1] := Format(TextByKey('noise-tab-layers'), [FNoise.LayerCount]);
end;

procedure TNoiseWindow.AddBox(slider: TTrackBar; name: TLabel);
var
  box: TNumberBox;
begin
  box := TNumberBox.Create(self);
  box.Tag := PtrInt(slider);
  box.Parent := slider.Parent;
  box.AutoSize := false;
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
  else if slider = tbRest then Result := FNoise.Rest
  else if slider = tbAmount then begin
    Result := FNoise.Amount;
    most := MAX_AMOUNT;
  end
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

// what is seen in the window is what the user wants
procedure TNoiseWindow.SetNoise(const value: TNoiseSettings);
begin
  FNoise := value;
  FSeen := value;
  FWaits := false;
  FHasAmount := value.Amount <> 100;
  if not value.Zone.Used then exit;
  FZone := value.Zone;
  cbWhere.ItemIndex := Ord(twZone);
end;

procedure TNoiseWindow.SetValue(slider: TControl; value: integer);
var
  p: TNoiseParam;
begin
  for p := Low(TNoiseParam) to High(TNoiseParam) do
    if (slider = FSliders[p]) and FNoise.Has(p) then FNoise.Params[p] := value;
  if slider = tbSpeckles then FNoise.Speckles := value
  else if slider = tbDetail then FNoise.Detail := value
  else if slider = tbRest then FNoise.Rest := value
  else if slider = tbAmount then FNoise.Amount := value
  else if slider = tbSpots then FNoise.Spots := value
  else if slider = tbBalance then FNoise.Balance := value
  else if slider = tbTolerance then FNoise.Tolerance := value
  else if slider = tbSpotSize then FNoise.SpotSize := value;
end;

procedure TNoiseWindow.BoxChange(Sender: TObject);
var
  value: integer;
begin
  if FLoading then exit;
  value := TNumberBox(Sender).Number;
  StopChoice(true);
  SetValue(TControl((Sender as TNumberBox).Tag), value);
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
  StopChoice;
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
  StopChoice(ModalResult = mrOK);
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
  FReserve := Max(MAX_NOISE_MARGIN, Max(FNoise.Margin(1), FSeen.Margin(1)));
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
  FSeen := FRenderer.Noise;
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
  StopChoice;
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
  StopChoice(true);
  FCP.Free;
  FCP := cp.Clone;
  ShowQuality(false);
  FHasOriginal := false;
  NeedOriginal;
  if FWaits then Develop else Apply;
end;

procedure TNoiseWindow.Finish;
begin
  StopChoice(true);
  if (FRenderer <> nil) and (Timer.Enabled or FWaits or not FCurrent) then Apply;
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
  StopChoice;
  StopThread;
  if FOwned then FRenderer.Free;
  FRenderer := nil;
  FOwned := false;
  Progress.Position := 0;
  btnAuto.Enabled := false;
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
  ShowWhere;
  if FWaits then Develop else Apply;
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
  StopChoice;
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
  // the tuning uses the renderer: the original comes when it has finished
  if FHasOriginal or (FRenderer = nil) or Choosing or not chkCompare.Checked then exit;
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
  Accept;
  NeedOriginal;      // asked during a tuning
  Develop;
end;

// the picture with the settings that were applied, whatever waits
procedure TNoiseWindow.Develop;
begin
  Timer.Enabled := false;
  if FRenderer = nil then exit;       // the points are still being calculated
  StopChoice;
  if FOwned and (FSeen.Margin(1) > FReserve) then begin
    // wider than usual: it needs points farther from the picture than those there are
    Restart;
    exit;
  end;
  Screen.Cursor := crHourGlass;
  try
    FRenderer.Noise := FSeen;
    FRenderer.UpdateImage(FCP);
    FResult.Assign(FRenderer.GetImage);
    FCurrent := true;
    if not FOwned and (FRenderer.Noise.Margin(1) < FSeen.Margin(1)) then begin
      // a finished render has the points it has: the widest that they allow
      FSeen := FRenderer.Noise;
      if not FWaits then begin
        FNoise := FSeen;
        ShowSettings;
      end;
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
  y, step, count, bottom: integer;
  counting: boolean;

  procedure Place(l: TLabel; c: TControl; shown: boolean);
  var
    box: TNumberBox;
    high_: integer;
  begin
    if counting then begin
      // the lists are as high as the system wants
      if shown and (c is TComboBox) then dec(bottom, c.Height) else inc(count, Ord(shown));
      exit;
    end;
    shown := shown and not LayersSeen;
    l.Visible := shown;
    c.Visible := shown;
    box := BoxOf(c);
    if box <> nil then box.Visible := shown;
    if not shown then exit;
    if c is TTrackBar then c.Height := Min(FSliderHeight, step);
    high_ := step;
    if c is TComboBox then high_ := Max(step, c.Height);
    c.Top := y + (high_ - c.Height) div 2;
    if box <> nil then begin
      box.Height := Min(FBoxHeight, step);
      box.Top := y + (step - box.Height) div 2;
    end;
    l.Top := y + (high_ - l.Height) div 2;
    inc(y, high_);
  end;

  procedure AllLines;
  var
    p: TNoiseParam;
  begin
    Place(lblAmount, tbAmount, FHasAmount);
    for p := Low(TNoiseParam) to High(TNoiseParam) do Place(FLabels[p], FSliders[p], FNoise.Has(p));
    Place(lblDetail, tbDetail, FNoise.Method <> nmNone);
    Place(lblBalance, tbBalance, FNoise.Method <> nmNone);
    Place(lblSpace, cbSpace, FNoise.Method <> nmNone);
    Place(lblTolerance, tbTolerance, FNoise.InDepth);
    Place(lblSpeckles, tbSpeckles, true);
    Place(lblSpots, tbSpots, true);
    Place(lblSpotSize, tbSpotSize, FNoise.Spots > 0);
    Place(lblPlace, cbPlace, FZone.Used);
    Place(lblRest, tbRest, FNoise.Zone.Used);
  end;

begin
  // the first time they are as high as the system makes them
  if FBoxHeight = 0 then FBoxHeight := FBoxes[0].Height;
  if FSliderHeight = 0 then FSliderHeight := tbSpeckles.Height;
  // with many lines they are nearer: what is below them stays where it is
  y := lblHint.Top + lblHint.Height + Scale96ToForm(4);
  bottom := lblZoom.Top;
  if lblDensity.Visible then bottom := lblDensity.Top;
  count := 0;
  counting := true;
  AllLines;
  counting := false;
  step := Min(Scale96ToForm(24), Max(Scale96ToForm(17), (bottom - y) div Max(1, count)));
  AllLines;
  lblMethod.Visible := not LayersSeen;
  cbMethod.Visible := not LayersSeen;
  lblHint.Visible := not LayersSeen;
  FLayers.Visible := LayersSeen;
  FAddLayer.Visible := LayersSeen;
  FRemoveLayer.Visible := LayersSeen;
  FLayersHint.Visible := LayersSeen;
  if LayersSeen then begin
    bottom := lblZoom.Top;
    if lblDensity.Visible then bottom := lblDensity.Top;
    dec(bottom, FAddLayer.Height + Scale96ToForm(8));
    FLayersHint.SetBounds(lblHint.Left, lblMethod.Top, lblHint.Width, Scale96ToForm(64));
    y := FLayersHint.Top + FLayersHint.Height + Scale96ToForm(4);
    FLayers.SetBounds(lblHint.Left, y, lblHint.Width, Max(Scale96ToForm(60), bottom - y));
    FLayers.DefaultRowHeight := EnsureRange((FLayers.ClientHeight - 2) div FLayers.RowCount, Scale96ToForm(17), Scale96ToForm(24));
    FLayers.DefaultColWidth := Scale96ToForm(60);
    FLayers.ColWidths[0] := Scale96ToForm(148);
    FAddLayer.SetBounds(lblHint.Left, bottom + Scale96ToForm(4), (lblHint.Width - Scale96ToForm(8)) div 2, FAddLayer.Height);
    FRemoveLayer.SetBounds(FAddLayer.Left + FAddLayer.Width + Scale96ToForm(8), FAddLayer.Top, FAddLayer.Width, FAddLayer.Height);
    FAddLayer.Enabled := FNoise.LayerCount < MAX_NOISE_LAYERS;
    FRemoveLayer.Enabled := FNoise.Layered;
  end;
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
  tbAmount.Position := FNoise.Amount;
  tbRest.Position := FNoise.Rest;
  tbDetail.Position := FNoise.Detail;
  tbBalance.Position := FNoise.Balance;
  tbSpots.Position := FNoise.Spots;
  tbSpotSize.Position := FNoise.SpotSize;
  cbSpace.ItemIndex := Ord(FNoise.Space);
  cbPlace.ItemIndex := Ord(FNoise.Zone.Used);
  tbTolerance.Position := FNoise.Tolerance;
  ShowLayers;
  FLoading := false;
  ShowWhere;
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
  lblAmount.Caption := TextByKey('noise-amount');
  lblRest.Caption := TextByKey('noise-rest');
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
var
  value: integer;
begin
  if FLoading then exit;
  // during the tuning: it stops, and what it has found is where the change begins
  value := 0;
  if Sender is TTrackBar then value := TTrackBar(Sender).Position
  else if Sender is TComboBox then value := Max(0, TComboBox(Sender).ItemIndex);
  StopChoice(true);
  // each method comes back with the values it had
  if Sender = cbMethod then FNoise.Method := TNoiseMethod(value)
  else if Sender = cbSpace then FNoise.Space := TNoiseSpace(value)
  else if Sender = cbPlace then begin
    FNoise.Everywhere;
    if value = 1 then FNoise.Zone := FZone;
    View.Invalidate;
  end
  // only the one that moved: the others may stand for a value beyond their end
  else if Sender is TTrackBar then SetValue(TTrackBar(Sender), value);
  ShowSettings;
  Later;
end;

// wait until the slider stops
procedure TNoiseWindow.Later;
begin
  StopChoice;
  Accept;
  Timer.Enabled := false;
  Timer.Enabled := true;
end;

procedure TNoiseWindow.btnResetClick(Sender: TObject);
begin
  StopChoice;
  FNoise.Reset;
  FHasAmount := false;
  FNoise.Everywhere;
  View.Invalidate;
  ShowSettings;
  Later;
  ShowIdle;
end;

procedure TNoiseWindow.ZoomChange(Sender: TObject);
var
  w, h: integer;
  scale, x, y: double;
begin
  if FCP = nil then exit;       // the window is being created
  w := Max(1, FCP.Width);
  h := Max(1, FCP.Height);
  if FResult.Width > 0 then begin
    w := FResult.Width;
    h := FResult.Height;
  end;
  // the same point stays in the middle
  x := (Scroll.HorzScrollBar.Position + Scroll.ClientWidth / 2 - View.Left) / Max(1, View.Width);
  y := (Scroll.VertScrollBar.Position + Scroll.ClientHeight / 2 - View.Top) / Max(1, View.Height);
  // the place of a control does not follow the bars: what was scrolled must not be counted in it
  Scroll.HorzScrollBar.Position := 0;
  Scroll.VertScrollBar.Position := 0;
  // a picture that fits needs no bars, and they would take room from it
  Scroll.AutoScroll := cbZoom.ItemIndex <> 0;
  case cbZoom.ItemIndex of
    0: scale := Min(Max(50, Scroll.ClientWidth) / w, Max(50, Scroll.ClientHeight) / h);
    2: scale := 2;
    3: scale := 4;
    else scale := 1;
  end;
  w := Max(1, Round(w * scale));
  h := Max(1, Round(h * scale));
  View.SetBounds(Max(0, (Scroll.ClientWidth - w) div 2), Max(0, (Scroll.ClientHeight - h) div 2), w, h);
  if Scroll.AutoScroll then begin
    Scroll.InvalidatePreferredSize;     // the size of before would limit the position
    Scroll.UpdateScrollbars;
    Scroll.HorzScrollBar.Position := Max(0, Round(x * w - Scroll.ClientWidth / 2));
    Scroll.VertScrollBar.Position := Max(0, Round(y * h - Scroll.ClientHeight / 2));
  end;
  View.Invalidate;
end;

// also when the row above it takes more or less room
procedure TNoiseWindow.ScrollResize(Sender: TObject);
begin
  if cbZoom.ItemIndex = 0 then ZoomChange(Sender);
end;

procedure TNoiseWindow.ViewPaint(Sender: TObject);
var
  line, cut: integer;

  procedure DrawZone;
  var
    r: TRect;
  begin
    if not ZoneSeen or not FZone.Used then exit;
    r := FZone.GetRect(View.Width, View.Height);
    View.Canvas.Brush.Style := bsClear;
    // seen on any colour
    View.Canvas.Pen.Style := psSolid;
    View.Canvas.Pen.Color := clBlack;
    View.Canvas.Rectangle(r);
    View.Canvas.Pen.Style := psDash;
    View.Canvas.Pen.Color := clWhite;
    View.Canvas.Rectangle(r);
    View.Canvas.Pen.Style := psSolid;
    View.Canvas.Brush.Style := bsSolid;
  end;

begin
  if FResult.Width = 0 then begin
    View.Canvas.Brush.Color := clBlack;
    View.Canvas.FillRect(0, 0, View.Width, View.Height);
    exit;
  end;
  // smaller: every pixel counts; larger: they are seen one by one
  SmoothPictures(View.Canvas, View.Width < FResult.Width);
  View.Canvas.StretchDraw(Rect(0, 0, View.Width, View.Height), FResult);
  if not chkCompare.Checked or not FHasOriginal then begin
    SmoothPictures(View.Canvas, false);
    DrawZone;
    exit;
  end;
  // the original up to a whole pixel, so that the two halves match at every zoom
  cut := EnsureRange(Round(FSplit * FOriginal.Width), 0, FOriginal.Width);
  line := Round(cut * View.Width / FOriginal.Width);
  if cut > 0 then
    View.Canvas.CopyRect(Rect(0, 0, line, View.Height), FOriginal.Canvas, Rect(0, 0, cut, FOriginal.Height));
  SmoothPictures(View.Canvas, false);
  View.Canvas.Pen.Color := clWhite;
  View.Canvas.Line(line, 0, line, View.Height);
  DrawZone;
end;

procedure TNoiseWindow.ViewMouseDown(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  if ZoneSeen and (Button = mbLeft) and (FResult.Width > 0)
    and not (chkCompare.Checked and FHasOriginal and (Abs(X - FSplit * View.Width) <= Scale96ToForm(6))) then begin
    FDrawing := true;
    FZoneBefore := FZone;
    FStartPoint := Point(X, Y);
    exit;
  end;
  ViewMouseMove(Sender, Shift, X, Y);
end;

procedure TNoiseWindow.ViewMouseUp(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  if not FDrawing then exit;
  FDrawing := false;
  if (Abs(X - FStartPoint.X) >= 4) and (Abs(Y - FStartPoint.Y) >= 4) then begin
    FZone := Drawn(X, Y);
    StopChoice;
    if FNoise.Zone.Used then begin
      FNoise.Zone := FZone;
      WaitForUser;
    end;
    ShowIdle;
  end
  // a click changes nothing
  else FZone := FZoneBefore;
  ShowSettings;
  View.Invalidate;
end;

procedure TNoiseWindow.ViewMouseMove(Sender: TObject; Shift: TShiftState; X, Y: Integer);
begin
  if FDrawing then begin
    FZone := Drawn(X, Y);
    View.Invalidate;
    exit;
  end;
  if not (ssLeft in Shift) or not chkCompare.Checked then exit;
  FSplit := EnsureRange(X / Max(1, View.Width), 0, 1);
  View.Invalidate;
end;

end.
