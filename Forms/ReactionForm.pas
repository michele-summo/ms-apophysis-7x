{
  Colour reactions: which group each transform belongs to, and what each group does where it overlaps those
  below it, with a preview.

  The points of each group are calculated once and kept apart: changing the reactions only develops the
  picture again. Only when a transform goes to another group do they start again.

  This program is free software; you can redistribute it and/or modify it under the terms of the
  GNU General Public License as published by the Free Software Foundation; either version 2 of the
  License, or (at your option) any later version.
}
unit ReactionForm;

{$mode delphi}{$H+}

interface

uses
  LCLIntf, LCLType, WinCompat, LMessages, SysUtils, Classes, Types, Graphics, Controls, Forms, FormLayout, StdCtrls, Dialogs,
  ExtCtrls, ComCtrls, ControlPoint, RenderingInterface, RenderThread, ColorReactions, NumberBox;

type
  TReactionWindow = class(TForm)
    pnlSide: TPanel;
    lblTransforms: TLabel;
    lbTransforms: TListBox;
    lblGroup: TLabel;
    cbGroup: TComboBox;
    lblGroups: TLabel;
    lbGroups: TListBox;
    btnUp: TButton;
    btnDown: TButton;
    lblMode: TLabel;
    cbMode: TComboBox;
    chkInside: TCheckBox;
    lblHint: TLabel;
    btnColor: TColorButton;
    Strip: TPaintBox;
    chkCompare: TCheckBox;
    lblInfo: TLabel;
    Progress: TProgressBar;
    btnReset: TButton;
    btnOK: TButton;
    btnCancel: TButton;
    pnlView: TPanel;
    View: TPaintBox;
    Timer: TTimer;
    RenderTimer: TTimer;
    procedure FormCreate(Sender: TObject);
    procedure FormDestroy(Sender: TObject);
    procedure FormCloseQuery(Sender: TObject; var CanClose: Boolean);
    procedure FormShow(Sender: TObject);
    procedure lbTransformsClick(Sender: TObject);
    procedure cbGroupChange(Sender: TObject);
    procedure lbGroupsClick(Sender: TObject);
    procedure MoveClick(Sender: TObject);
    procedure SettingsChange(Sender: TObject);
    procedure InsideChange(Sender: TObject);
    procedure btnResetClick(Sender: TObject);
    procedure TimerTimer(Sender: TObject);
    procedure RenderTimerTimer(Sender: TObject);
    procedure StripPaint(Sender: TObject);
    procedure StripMouseDown(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
    procedure StripMouseMove(Sender: TObject; Shift: TShiftState; X, Y: Integer);
    procedure chkCompareClick(Sender: TObject);
    procedure ViewPaint(Sender: TObject);
    procedure ViewMouseDown(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
    procedure ViewMouseMove(Sender: TObject; Shift: TShiftState; X, Y: Integer);
    procedure ViewMouseUp(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
  private
    FThread: TRenderThread;       // calculates the preview
    FRenderer: TBaseRenderer;     // the finished one
    FCP: TControlPoint;
    FOriginal, FResult: TBitmap;
    FGroup: integer;              // the one whose settings are shown
    FSplit: double;               // position of the line, 0 to 1
    FMovingLine, FLoading: boolean;
    FLabels: array[TReactionParam] of TLabel;
    FSliders: array[TReactionParam] of TTrackBar;
    FBoxes: array[TReactionParam] of TNumberBox;    // the value, not for the colour
    procedure BoxChange(Sender: TObject);
    function GetSlider(p: TReactionParam): TTrackBar;
    function GroupsInUse: integer;
    function IsBase(group: integer): boolean;    // it has nothing to react with
    function LowestGroup: integer;
    function Picture: TRect;
    procedure ShowTransforms;
    procedure ShowGroups;
    procedure ShowSettings;
    procedure ShowLabels;
    procedure Later;
    procedure ShowProgress(prog: double);
    procedure ThreadFinished(Sender: TObject);
    procedure TakePreview(Data: PtrInt);
    procedure StopThread;
    procedure StartThread;
    procedure ChoosePoint(X, Y: integer);
  public
    procedure StartPreview(cp: TControlPoint; maxWidth, maxHeight: integer);
    procedure Apply;
    property Flame: TControlPoint read FCP;
    property Group: integer read FGroup;
    property Ready: TBaseRenderer read FRenderer;
    property Original: TBitmap read FOriginal;
    property Changed: TBitmap read FResult;
    property Sliders[p: TReactionParam]: TTrackBar read GetSlider;
    function ScrollingPart: TWinControl; override;
  end;

// true if the user confirmed: the groups and the reactions of cp are changed
function EditReactions(cp: TControlPoint): boolean;

// the speed on a slider: from 0 to 100, each step is the same proportion
function SpeedToSlider(speed: integer): integer;
function SliderToSpeed(position: integer): integer;

implementation

uses
  Math, Global, XFormMan, Translation;

{$R *.lfm}

const
  // the grain of the preview must not hide the colours, and the preview must be quick
  LOWEST_DENSITY = 30;
  HIGHEST_DENSITY = 100;
  PREVIEW_WIDTH = 640;
  PREVIEW_HEIGHT = 600;
  // with these the result depends on which of the two groups is above
  OrderMatters = [rmTopHue, rmTopLight, rmTopColor, rmCover, rmSubtract];

function SpeedToSlider(speed: integer): integer;
begin
  Result := Round(100 * Ln(EnsureRange(speed, ReactionRanges[rpSpeed].Low, ReactionRanges[rpSpeed].High) / ReactionRanges[rpSpeed].Low) / Ln(ReactionRanges[rpSpeed].High / ReactionRanges[rpSpeed].Low));
end;

function SliderToSpeed(position: integer): integer;
begin
  Result := Round(ReactionRanges[rpSpeed].Low * Power(ReactionRanges[rpSpeed].High / ReactionRanges[rpSpeed].Low, position / 100));
end;

function EditReactions(cp: TControlPoint): boolean;
var
  window: TReactionWindow;
  i: integer;
begin
  window := TReactionWindow.Create(Application);
  try
    window.StartPreview(cp, PREVIEW_WIDTH, PREVIEW_HEIGHT);
    Result := window.ShowModal = mrOk;
    if not Result then exit;
    cp.reactions := window.Flame.reactions;
    for i := 0 to cp.NumXForms - 1 do cp.xform[i].group := window.Flame.xform[i].group;
  finally
    window.Free;
  end;
end;

{ TReactionWindow }

function TReactionWindow.ScrollingPart: TWinControl;
begin
  Result := pnlSide;
end;

procedure TReactionWindow.FormCreate(Sender: TObject);
var
  m: TReactionMode;
  p: TReactionParam;
  i: integer;
begin
  FSplit := 0.5;
  FOriginal := TBitmap.Create;
  FResult := TBitmap.Create;
  Caption := TextByKey('reaction-title');
  lblTransforms.Caption := TextByKey('reaction-transforms');
  lblGroup.Caption := TextByKey('reaction-group');
  lblGroups.Caption := TextByKey('reaction-groups');
  btnUp.Caption := TextByKey('reaction-up');
  btnDown.Caption := TextByKey('reaction-down');
  lblMode.Caption := TextByKey('reaction-mode');
  chkInside.Caption := TextByKey('reaction-inside');
  chkInside.Hint := TextByKey('reaction-inside-tip');
  for i := 0 to MAX_GROUPS - 1 do cbGroup.Items.Add(GroupName(i));
  for m := Low(TReactionMode) to High(TReactionMode) do cbMode.Items.Add(TextByKey('reaction-mode-' + ReactionModeNames[m]));
  for p := Low(TReactionParam) to High(TReactionParam) do begin
    FLabels[p] := TLabel.Create(self);
    FLabels[p].Parent := pnlSide;
    FLabels[p].AutoSize := false;
    FLabels[p].SetBounds(lblMode.Left, 0, Scale96ToForm(176), lblMode.Height);
    FLabels[p].Hint := TextByKey('reaction-tip-' + ReactionParamNames[p]);
    FSliders[p] := TTrackBar.Create(self);
    FSliders[p].Parent := pnlSide;
    FSliders[p].TickStyle := tsNone;
    FSliders[p].SetBounds(lblMode.Left + Scale96ToForm(176), 0, Scale96ToForm(162), Scale96ToForm(26));
    if p = rpSpeed then FSliders[p].Max := 100
    else if p <> rpColor then begin
      FSliders[p].Max := ReactionRanges[p].High;
      FSliders[p].Min := ReactionRanges[p].Low;
    end;
    FSliders[p].Hint := FLabels[p].Hint;
    FSliders[p].TabOrder := cbMode.TabOrder + 1 + Ord(p);
    FSliders[p].OnChange := SettingsChange;
    if p = rpColor then continue;
    FBoxes[p] := TNumberBox.Create(self);
    FBoxes[p].Parent := pnlSide;
    FBoxes[p].SetBounds(FSliders[p].Left, 0, Scale96ToForm(50), FBoxes[p].Height);
    FBoxes[p].Tag := Ord(p);
    FBoxes[p].Hint := FLabels[p].Hint;
    FBoxes[p].OnNumber := BoxChange;
    FLabels[p].FocusControl := FBoxes[p];
    case p of
      rpSpeed: FBoxes[p].SetRange(ReactionLimits[p].Low, ReactionLimits[p].High, 100, 2);
      rpPosition: FBoxes[p].SetRange(ReactionLimits[p].Low, ReactionLimits[p].High, 1000, 3);
      else FBoxes[p].SetRange(ReactionLimits[p].Low, ReactionLimits[p].High);
    end;
    FSliders[p].Left := FSliders[p].Left + FBoxes[p].Width + Scale96ToForm(2);
    FSliders[p].Width := FSliders[p].Width - FBoxes[p].Width - Scale96ToForm(2);
  end;
  btnColor.Hint := FLabels[rpColor].Hint;
  Strip.Hint := FLabels[rpPosition].Hint;
  chkCompare.Caption := TextByKey('noise-compare');
  btnReset.Caption := TextByKey('noise-reset');
  btnReset.Hint := TextByKey('reaction-reset-tip');
  btnOK.Caption := TextByKey('common-ok');
  btnCancel.Caption := TextByKey('common-cancel');
  pnlView.DoubleBuffered := true;
end;

// the bottom of the window, with its buttons, must not be under the taskbar
procedure TReactionWindow.FormShow(Sender: TObject);
var
  area: TRect;
begin
  area := Monitor.WorkareaRect;
  if (area.Right > area.Left) and (area.Bottom > area.Top) then begin
    Left := Max(area.Left, Min(Left, area.Right - Width - 16));
    Top := Max(area.Top, Min(Top, area.Bottom - Height - 40));
  end;
end;

procedure TReactionWindow.FormDestroy(Sender: TObject);
begin
  StopThread;
  Application.RemoveAsyncCalls(self);
  FRenderer.Free;
  FCP.Free;
  FOriginal.Free;
  FResult.Free;
end;

procedure TReactionWindow.FormCloseQuery(Sender: TObject; var CanClose: Boolean);
begin
  Timer.Enabled := false;
  RenderTimer.Enabled := false;
  StopThread;
end;

procedure TReactionWindow.StopThread;
begin
  if FThread = nil then exit;
  FThread.OnProgress := nil;
  FThread.Terminate;
  FThread.WaitFor;
  FreeAndNil(FThread);
end;

procedure TReactionWindow.StartPreview(cp: TControlPoint; maxWidth, maxHeight: integer);
var
  scale: double;
begin
  FCP := cp.Clone;
  scale := Min(1, Min(maxWidth / cp.Width, maxHeight / cp.Height));
  FCP.AdjustScale(Max(1, Round(cp.Width * scale)), Max(1, Round(cp.Height * scale)));
  FCP.Transparency := false;
  FCP.sample_density := EnsureRange(cp.sample_density, LOWEST_DENSITY, HIGHEST_DENSITY);
  ShowTransforms;
  lbTransforms.ItemIndex := 0;
  lbTransformsClick(nil);
  FGroup := FCP.reactions.Order[MAX_GROUPS - 1];
  ShowGroups;
  StartThread;
end;

procedure TReactionWindow.StartThread;
begin
  Progress.Position := 0;
  FThread := TRenderThread.Create;
  FThread.OnFinished := ThreadFinished;
  FThread.OnProgress := ShowProgress;
  FThread.NrThreads := PreviewThreads;
  FThread.KeepLayers := true;
  FThread.SetCP(FCP);
  FThread.Resume;
end;

procedure TReactionWindow.ThreadFinished(Sender: TObject);
begin
  // not here: the thread, which is calling, is about to be destroyed
  if Sender = FThread then Application.QueueAsyncCall(TakePreview, FThread.ThreadID);
end;

procedure TReactionWindow.TakePreview(Data: PtrInt);
var
  problem: string;
  chosen: TReactions;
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
  FreeAndNil(FThread);
  FRenderer.OnProgress := ShowProgress;
  chosen := FCP.reactions;
  FCP.reactions := DefaultReactions;
  try
    FRenderer.UpdateImage(FCP);
    FOriginal.Assign(FRenderer.GetImage);
  finally
    FCP.reactions := chosen;
  end;
  Apply;
end;

procedure TReactionWindow.ShowProgress(prog: double);
begin
  Progress.Position := EnsureRange(Round(100 * prog), 0, 100);
end;

procedure TReactionWindow.Apply;
begin
  Timer.Enabled := false;
  if FRenderer = nil then exit;       // the points are still being calculated
  FRenderer.UpdateImage(FCP);
  FResult.Assign(FRenderer.GetImage);
  View.Invalidate;
end;

procedure TReactionWindow.TimerTimer(Sender: TObject);
begin
  Apply;
end;

procedure TReactionWindow.RenderTimerTimer(Sender: TObject);
begin
  RenderTimer.Enabled := false;
  StopThread;
  FreeAndNil(FRenderer);
  StartThread;          // the old picture stays until the new one is ready
end;

// wait until the slider stops
procedure TReactionWindow.Later;
begin
  Timer.Enabled := false;
  Timer.Enabled := true;
end;

function TReactionWindow.GetSlider(p: TReactionParam): TTrackBar;
begin
  Result := FSliders[p];
end;

function TReactionWindow.GroupsInUse: integer;
var
  i: integer;
  used: TGroupSet;
begin
  Result := 0;
  used := FCP.VisibleGroups;
  for i := 0 to MAX_GROUPS - 1 do
    if i in used then inc(Result);
end;

function TReactionWindow.IsBase(group: integer): boolean;
begin
  Result := (group = LowestGroup) and not (FCP.reactions.Groups[group].Inside and (FCP.VisibleIn(group) > 1));
end;

function TReactionWindow.LowestGroup: integer;
var
  i: integer;
  used: TGroupSet;
begin
  Result := 0;
  used := FCP.VisibleGroups;
  for i := MAX_GROUPS - 1 downto 0 do
    if FCP.reactions.Order[i] in used then Result := FCP.reactions.Order[i];
end;

procedure TReactionWindow.ShowTransforms;
var
  i, j, chosen: integer;
  line, name: string;
begin
  chosen := lbTransforms.ItemIndex;
  lbTransforms.Items.BeginUpdate;
  lbTransforms.Items.Clear;
  for i := 0 to FCP.NumXForms - 1 do begin
    // its name, or the variations that make it
    name := FCP.xform[i].TransformName;
    if name = '' then
      for j := 0 to NrVar - 1 do
        if (FCP.xform[i].GetVariation(j) <> 0) and (Length(name) < 24) then begin
          if name <> '' then name := name + ', ';
          name := name + VarNames(j);
        end;
    line := Format('%s  %d  %s', [GroupName(FCP.xform[i].group), i + 1, name]);
    if FCP.xform[i].transOpacity <= 0 then line := line + ' ' + TextByKey('reaction-invisible');
    lbTransforms.Items.Add(line);
  end;
  lbTransforms.ItemIndex := Min(chosen, lbTransforms.Items.Count - 1);
  lbTransforms.Items.EndUpdate;
end;

// those in use, the highest first, as they are seen
procedure TReactionWindow.ShowGroups;
var
  i, group, chosen: integer;
  used: TGroupSet;
  name: string;
begin
  used := FCP.VisibleGroups;
  if not (FGroup in used) then
    for i := 0 to MAX_GROUPS - 1 do
      if FCP.reactions.Order[i] in used then FGroup := FCP.reactions.Order[i];
  chosen := -1;
  lbGroups.Items.BeginUpdate;
  lbGroups.Items.Clear;
  for i := MAX_GROUPS - 1 downto 0 do begin
    group := FCP.reactions.Order[i];
    if not (group in used) then continue;
    if IsBase(group) then name := TextByKey('reaction-base')
    else name := cbMode.Items[Ord(FCP.reactions.Groups[group].Mode)];
    if group = FGroup then chosen := lbGroups.Items.Count;
    lbGroups.Items.AddObject(GroupName(group) + '  ' + name, TObject(PtrInt(group)));
  end;
  lbGroups.ItemIndex := chosen;
  lbGroups.Items.EndUpdate;
  btnUp.Enabled := chosen > 0;
  btnDown.Enabled := (chosen >= 0) and (chosen < lbGroups.Items.Count - 1);
  if (GroupsInUse < 2) and IsBase(FGroup) then lblInfo.Caption := TextByKey('reaction-onegroup')
  else lblInfo.Caption := Format(TextByKey('reaction-preview-info'), [FCP.Width, FCP.Height]);
  ShowSettings;
end;

procedure TReactionWindow.ShowSettings;
var
  p: TReactionParam;
  y, step: integer;
  base, shown: boolean;
begin
  FLoading := true;
  base := IsBase(FGroup);
  chkInside.Checked := FCP.reactions.Groups[FGroup].Inside;
  chkInside.Enabled := chkInside.Checked or (FCP.VisibleIn(FGroup) > 1);
  cbMode.Enabled := not base;
  step := Scale96ToForm(26);
  y := lblHint.Top + lblHint.Height + step div 6;
  with FCP.reactions.Groups[FGroup] do begin
    cbMode.ItemIndex := Ord(Mode);
    for p := Low(TReactionParam) to High(TReactionParam) do begin
      shown := Has(p) and not base;
      FLabels[p].Visible := shown;
      FSliders[p].Visible := shown and (p <> rpColor);
      if FBoxes[p] <> nil then begin
        FBoxes[p].Visible := shown;
        FBoxes[p].Top := y + (step - FBoxes[p].Height) div 2;
      end;
      if p = rpColor then btnColor.Visible := shown;
      if not shown then continue;
      FLabels[p].Top := y + (step - FLabels[p].Height) div 2;
      FSliders[p].Top := y;
      if p = rpColor then begin
        btnColor.Top := y;
        btnColor.ButtonColor := RGBToColor(Params[p] shr 16, (Params[p] shr 8) and 255, Params[p] and 255);
      end
      else if p = rpSpeed then FSliders[p].Position := SpeedToSlider(Params[p])
      else FSliders[p].Position := Params[p];
      inc(y, step);
    end;
    Strip.Visible := UsesGradient and not base;
    Strip.Top := y + step div 8;
  end;
  FLoading := false;
  ShowLabels;
end;

procedure TReactionWindow.ShowLabels;
var
  p: TReactionParam;
  value: string;
begin
  with FCP.reactions.Groups[FGroup] do begin
    if IsBase(FGroup) then lblHint.Caption := TextByKey('reaction-hint-base')
    else begin
      lblHint.Caption := TextByKey('reaction-hint-' + ReactionModeNames[Mode]);
      if Mode in OrderMatters then lblHint.Caption := lblHint.Caption + ' ' + TextByKey('reaction-order')
      else if Mode <> rmOriginal then lblHint.Caption := lblHint.Caption + ' ' + TextByKey('reaction-noorder');
    end;
    for p := Low(TReactionParam) to High(TReactionParam) do begin
      // the units after the name: the box has only the number
      case p of
        rpSpeed, rpPosition: value := '';
        rpAngle: value := ' (°)';
        rpColor: value := ': #' + IntToHex(Params[p], 6);
        else value := ' (%)';
      end;
      FLabels[p].Caption := TextByKey('reaction-param-' + ReactionParamNames[p]) + value;
      if FBoxes[p] <> nil then FBoxes[p].Number := Params[p];
    end;
    btnReset.Enabled := Changed and not IsBase(FGroup);
  end;
  Strip.Invalidate;
end;

procedure TReactionWindow.lbTransformsClick(Sender: TObject);
begin
  if lbTransforms.ItemIndex < 0 then exit;
  FLoading := true;
  cbGroup.ItemIndex := FCP.xform[lbTransforms.ItemIndex].group;
  FLoading := false;
end;

procedure TReactionWindow.cbGroupChange(Sender: TObject);
begin
  if FLoading or (lbTransforms.ItemIndex < 0) or (cbGroup.ItemIndex < 0) then exit;
  if FCP.xform[lbTransforms.ItemIndex].group = cbGroup.ItemIndex then exit;
  FCP.xform[lbTransforms.ItemIndex].group := cbGroup.ItemIndex;
  FGroup := cbGroup.ItemIndex;
  ShowTransforms;
  ShowGroups;
  Timer.Enabled := false;
  RenderTimer.Enabled := false;
  RenderTimer.Enabled := true;
end;

procedure TReactionWindow.lbGroupsClick(Sender: TObject);
begin
  if lbGroups.ItemIndex < 0 then exit;
  FGroup := PtrInt(lbGroups.Items.Objects[lbGroups.ItemIndex]);
  ShowGroups;
end;

// above or below the next group in use
procedure TReactionWindow.MoveClick(Sender: TObject);
var
  i, k, other: integer;
begin
  if Sender = btnUp then k := lbGroups.ItemIndex - 1 else k := lbGroups.ItemIndex + 1;
  if (lbGroups.ItemIndex < 0) or (k < 0) or (k >= lbGroups.Items.Count) then exit;
  other := PtrInt(lbGroups.Items.Objects[k]);
  k := 0;
  for i := 0 to MAX_GROUPS - 1 do begin
    if FCP.reactions.Order[i] = other then inc(k, i);
    if FCP.reactions.Order[i] = FGroup then dec(k, i);
  end;
  FCP.reactions.Move(FGroup, k);
  ShowGroups;
  Later;
end;

// the number that was typed, even if the slider has no place for it
procedure TReactionWindow.BoxChange(Sender: TObject);
var
  p: TReactionParam;
begin
  if FLoading or (FCP = nil) then exit;
  p := TReactionParam((Sender as TNumberBox).Tag);
  FCP.reactions.Groups[FGroup].Params[p] := TNumberBox(Sender).Number;
  ShowSettings;
  Later;
end;

procedure TReactionWindow.SettingsChange(Sender: TObject);
var
  p: TReactionParam;
  mode: TReactionMode;
  c: TColor;
begin
  if FLoading or (FCP = nil) then exit;
  mode := TReactionMode(Max(0, cbMode.ItemIndex));
  if FCP.reactions.Groups[FGroup].Mode <> mode then begin
    // each one comes back with the values it had
    FCP.reactions.Groups[FGroup].Mode := mode;
    ShowGroups;
  end
  else begin
    for p := Low(TReactionParam) to High(TReactionParam) do
      if (Sender = FSliders[p]) and (p = rpSpeed) then
        FCP.reactions.Groups[FGroup].Params[p] := SliderToSpeed(FSliders[p].Position)
      else if Sender = FSliders[p] then
        FCP.reactions.Groups[FGroup].Params[p] := FSliders[p].Position;
    if Sender = btnColor then begin
      c := ColorToRGB(btnColor.ButtonColor);
      FCP.reactions.Groups[FGroup].Params[rpColor] := (Red(c) shl 16) or (Green(c) shl 8) or Blue(c);
    end;
    ShowLabels;
  end;
  Later;
end;

// the points have to be kept apart in another way: they are made again
procedure TReactionWindow.InsideChange(Sender: TObject);
begin
  if FLoading or (FCP = nil) or (FCP.reactions.Groups[FGroup].Inside = chkInside.Checked) then exit;
  FCP.reactions.Groups[FGroup].Inside := chkInside.Checked;
  ShowGroups;
  Timer.Enabled := false;
  RenderTimer.Enabled := false;
  RenderTimer.Enabled := true;
end;

procedure TReactionWindow.btnResetClick(Sender: TObject);
begin
  FCP.reactions.Groups[FGroup].Reset;
  ShowSettings;
  Later;
end;

procedure TReactionWindow.StripPaint(Sender: TObject);
var
  x, i: integer;
begin
  if FCP = nil then exit;
  for x := 0 to Strip.Width - 1 do begin
    i := x * 256 div Max(1, Strip.Width);
    Strip.Canvas.Pen.Color := RGBToColor(FCP.cmap[i][0], FCP.cmap[i][1], FCP.cmap[i][2]);
    Strip.Canvas.Line(x, 0, x, Strip.Height);
  end;
  if FCP.reactions.Groups[FGroup].Mode <> rmGradientTo then exit;
  x := Round(FCP.reactions.Groups[FGroup].Params[rpPosition] / 1000 * (Strip.Width - 1));
  Strip.Canvas.Brush.Style := bsClear;
  Strip.Canvas.Pen.Color := clBlack;
  Strip.Canvas.Rectangle(x - 3, 0, x + 4, Strip.Height);
  Strip.Canvas.Pen.Color := clWhite;
  Strip.Canvas.Rectangle(x - 2, 1, x + 3, Strip.Height - 1);
  Strip.Canvas.Brush.Style := bsSolid;
end;

procedure TReactionWindow.StripMouseDown(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  if FCP.reactions.Groups[FGroup].Mode = rmGradientTo then
    FSliders[rpPosition].Position := EnsureRange(Round(1000 * X / Max(1, Strip.Width - 1)), 0, 1000);
end;

procedure TReactionWindow.StripMouseMove(Sender: TObject; Shift: TShiftState; X, Y: Integer);
begin
  if ssLeft in Shift then StripMouseDown(Sender, mbLeft, Shift, X, Y);
end;

procedure TReactionWindow.chkCompareClick(Sender: TObject);
begin
  View.Invalidate;
end;

// where the preview is drawn, as large as it can be
function TReactionWindow.Picture: TRect;
var
  scale: double;
  w, h: integer;
begin
  scale := Min(View.Width / Max(1, FCP.Width), View.Height / Max(1, FCP.Height));
  w := Max(1, Round(FCP.Width * scale));
  h := Max(1, Round(FCP.Height * scale));
  Result := Bounds((View.Width - w) div 2, (View.Height - h) div 2, w, h);
end;

procedure TReactionWindow.ViewPaint(Sender: TObject);
var
  r: TRect;
  line, cut, x, y: integer;
begin
  View.Canvas.Brush.Color := PICTURE_BACK;
  View.Canvas.FillRect(0, 0, View.Width, View.Height);
  if (FCP = nil) or (FResult.Width = 0) then exit;
  r := Picture;
  SmoothPictures(View.Canvas, r.Width < FResult.Width);
  View.Canvas.StretchDraw(r, FResult);
  if chkCompare.Checked then begin
    // the original up to a whole pixel, so that the two halves match
    cut := EnsureRange(Round(FSplit * FOriginal.Width), 0, FOriginal.Width);
    line := r.Left + Round(cut * (r.Right - r.Left) / FOriginal.Width);
    if cut > 0 then
      View.Canvas.CopyRect(Rect(r.Left, r.Top, line, r.Bottom), FOriginal.Canvas, Rect(0, 0, cut, FOriginal.Height));
    SmoothPictures(View.Canvas, false);
    View.Canvas.Pen.Color := clWhite;
    View.Canvas.Line(line, r.Top, line, r.Bottom);
  end;
  with FCP.reactions.Groups[FGroup] do
    if (Mode = rmGradientAround) and not IsBase(FGroup) then begin
      x := r.Left + Round(Params[rpCenterX] / 100 * (r.Right - r.Left));
      y := r.Top + Round(Params[rpCenterY] / 100 * (r.Bottom - r.Top));
      View.Canvas.Pen.Color := clWhite;
      View.Canvas.Line(x - 7, y, x + 8, y);
      View.Canvas.Line(x, y - 7, x, y + 8);
    end;
end;

procedure TReactionWindow.ChoosePoint(X, Y: integer);
var
  r: TRect;
begin
  r := Picture;
  FSliders[rpCenterX].Position := EnsureRange(Round(100 * (X - r.Left) / (r.Right - r.Left)), 0, 100);
  FSliders[rpCenterY].Position := EnsureRange(Round(100 * (Y - r.Top) / (r.Bottom - r.Top)), 0, 100);
  View.Invalidate;
end;

// the line can always be dragged; elsewhere a click chooses the point around which the gradient turns
procedure TReactionWindow.ViewMouseDown(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  r: TRect;
begin
  if FCP = nil then exit;
  r := Picture;
  FMovingLine := chkCompare.Checked and ((FCP.reactions.Groups[FGroup].Mode <> rmGradientAround) or IsBase(FGroup)
    or (Abs(X - r.Left - FSplit * (r.Right - r.Left)) < 8));
  ViewMouseMove(Sender, Shift, X, Y);
end;

procedure TReactionWindow.ViewMouseMove(Sender: TObject; Shift: TShiftState; X, Y: Integer);
var
  r: TRect;
begin
  if not (ssLeft in Shift) or (FCP = nil) then exit;
  r := Picture;
  if FMovingLine then begin
    FSplit := EnsureRange((X - r.Left) / (r.Right - r.Left), 0, 1);
    View.Invalidate;
  end
  else if (FCP.reactions.Groups[FGroup].Mode = rmGradientAround) and not IsBase(FGroup) then ChoosePoint(X, Y);
end;

procedure TReactionWindow.ViewMouseUp(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  FMovingLine := false;
end;

end.
