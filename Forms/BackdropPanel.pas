{
  The settings of the fractal on its background (see BackdropFilter): in a tab of the Adjust window for the flame, and
  in a window of its own next to a finished render. Who shows it is told when they change, a moment after the last
  movement. They are those of the whole fractal, or of one of its groups of transforms.

  This program is free software; you can redistribute it and/or modify it under the terms of the
  GNU General Public License as published by the Free Software Foundation; either version 2 of the
  License, or (at your option) any later version.
}
unit BackdropPanel;

{$mode delphi}{$H+}

interface

uses
  Classes, SysUtils, Controls, Graphics, StdCtrls, ComCtrls, ExtCtrls, Dialogs, ControlPoint, BackdropFilter, NumberBox;

const
  // drawn for 96 points per inch
  BACKDROP_WIDTH = 690;
  BACKDROP_HEIGHT = 252;

type
  TBackdropPanel = class(TCustomPanel)
  private
    FCP: TControlPoint;
    FSettings: TBackdrop;
    FGroup: integer;                 // -1: the whole fractal
    FLoading, FTransparent: boolean;
    FTimer: TTimer;
    FLabels: array[TBackdropParam] of TLabel;
    FSliders: array[TBackdropParam] of TTrackBar;
    FBoxes: array[TBackdropParam] of TNumberBox;
    FOnChange, FOnTransparent: TNotifyEvent;
    function Scaled(size: integer): integer;
    function GetSlider(p: TBackdropParam): TTrackBar;
    function GetBox(p: TBackdropParam): TNumberBox;
    procedure Give(p: TBackdropParam; value: integer);
    procedure FillGroups;
    procedure Changed(atOnce: boolean);
    procedure GroupChange(Sender: TObject);
    procedure OwnClick(Sender: TObject);
    procedure TransparentClick(Sender: TObject);
    procedure ModeChange(Sender: TObject);
    procedure SliderChange(Sender: TObject);
    procedure BoxChange(Sender: TObject);
    procedure ColorChange(Sender: TObject);
    procedure AutoClick(Sender: TObject);
    procedure ResetClick(Sender: TObject);
    procedure TimerTimer(Sender: TObject);
  public
    lblGroup, lblMode, lblInfo: TLabel;
    cbGroup, cbMode: TComboBox;
    chkOwn, chkTransparent: TCheckBox;
    btnColor: TColorButton;
    btnAuto, btnReset: TButton;
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    // after the parent is known: the places of everything
    procedure Build;
    // the flame whose settings are shown, and whether it is seen without its background
    procedure UseFlame(cp: TControlPoint; transparent: boolean);
    procedure ShowSettings;
    // what waits is told now
    procedure Finish;
    procedure Forget;
    property Settings: TBackdrop read FSettings;
    property Group: integer read FGroup;
    property Transparent: boolean read FTransparent;
    property Sliders[p: TBackdropParam]: TTrackBar read GetSlider;
    property Boxes[p: TBackdropParam]: TNumberBox read GetBox;
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
    property OnTransparent: TNotifyEvent read FOnTransparent write FOnTransparent;
  end;

implementation

uses
  Forms, Math, ColorReactions, ReactionForm, ImageMaker, ToneTuning, Translation;

const
  ROW = 25;

constructor TBackdropPanel.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  BevelOuter := bvNone;
  Caption := '';
  ShowHint := true;
  FGroup := -1;
  FSettings := DefaultBackdrop;
  FTimer := TTimer.Create(self);
  FTimer.Enabled := false;
  FTimer.Interval := 300;
  FTimer.OnTimer := TimerTimer;
end;

destructor TBackdropPanel.Destroy;
begin
  FCP.Free;
  inherited;
end;

function TBackdropPanel.Scaled(size: integer): integer;
begin
  Result := Scale96ToForm(size);
end;

function TBackdropPanel.GetSlider(p: TBackdropParam): TTrackBar;
begin
  Result := FSliders[p];
end;

function TBackdropPanel.GetBox(p: TBackdropParam): TNumberBox;
begin
  Result := FBoxes[p];
end;

procedure TBackdropPanel.Build;
const
  LABEL_WIDTH = 160;
  BOX_WIDTH = 50;
  RIGHT_SIDE = 352;
  CONTROL_WIDTH = 174;
var
  m: TBlendMode;
  top_: integer;

  function NewLabel(x, y, w: integer; const text, tip: string): TLabel;
  begin
    Result := TLabel.Create(self);
    Result.Parent := self;
    Result.AutoSize := false;
    Result.Layout := tlCenter;
    Result.SetBounds(Scaled(x), Scaled(y), Scaled(w), Scaled(ROW - 4));
    Result.Caption := text;
    Result.Hint := tip;
  end;

  procedure Put(p: TBackdropParam; x, line: integer);
  var
    y: integer;
  begin
    y := top_ + line * ROW;
    FLabels[p] := NewLabel(x, y, LABEL_WIDTH, TextByKey('backdrop-param-' + BackdropParamNames[p]), TextByKey('backdrop-tip-' + BackdropParamNames[p]));
    if p = bpColor then begin
      btnColor := TColorButton.Create(self);
      btnColor.Parent := self;
      btnColor.SetBounds(Scaled(x + LABEL_WIDTH), Scaled(y), Scaled(CONTROL_WIDTH), Scaled(ROW - 3));
      btnColor.Hint := FLabels[p].Hint;
      btnColor.OnColorChanged := ColorChange;
      exit;
    end;
    FBoxes[p] := TNumberBox.Create(self);
    FBoxes[p].Tag := Ord(p);
    FBoxes[p].Parent := self;
    FBoxes[p].Hint := FLabels[p].Hint;
    if p = bpSpeed then FBoxes[p].SetRange(BackdropLeast[p], BackdropMost[p], 100, 2)
    else FBoxes[p].SetRange(BackdropLeast[p], BackdropMost[p]);
    FBoxes[p].SetBounds(Scaled(x + LABEL_WIDTH), Scaled(y), Scaled(BOX_WIDTH), Scaled(ROW - 3));
    FBoxes[p].OnNumber := BoxChange;
    FLabels[p].FocusControl := FBoxes[p];
    FSliders[p] := TTrackBar.Create(self);
    FSliders[p].Tag := Ord(p);
    FSliders[p].Parent := self;
    FSliders[p].TickStyle := tsNone;
    FSliders[p].Hint := FLabels[p].Hint;
    if p = bpSpeed then begin
      FSliders[p].Min := 0;
      FSliders[p].Max := 100;
    end
    else begin
      FSliders[p].Min := BackdropLow[p];
      FSliders[p].Max := BackdropHigh[p];
    end;
    FSliders[p].PageSize := Max(1, (FSliders[p].Max - FSliders[p].Min) div 10);
    FSliders[p].SetBounds(Scaled(x + LABEL_WIDTH + BOX_WIDTH + 2), Scaled(y), Scaled(CONTROL_WIDTH - BOX_WIDTH - 2), Scaled(ROW - 3));
    FSliders[p].OnChange := SliderChange;
  end;

begin
  FLoading := true;
  lblGroup := NewLabel(4, 4, 74, TextByKey('backdrop-for'), TextByKey('backdrop-for-tip'));
  cbGroup := TComboBox.Create(self);
  cbGroup.Parent := self;
  cbGroup.Style := csDropDownList;
  cbGroup.SetBounds(Scaled(80), Scaled(3), Scaled(170), Scaled(ROW - 2));
  cbGroup.Hint := lblGroup.Hint;
  cbGroup.OnChange := GroupChange;
  chkOwn := TCheckBox.Create(self);
  chkOwn.Parent := self;
  chkOwn.Caption := TextByKey('backdrop-own');
  chkOwn.Hint := TextByKey('backdrop-own-tip');
  chkOwn.SetBounds(Scaled(262), Scaled(5), Scaled(180), Scaled(19));
  chkOwn.OnClick := OwnClick;
  chkTransparent := TCheckBox.Create(self);
  chkTransparent.Parent := self;
  chkTransparent.Caption := TextByKey('backdrop-without');
  chkTransparent.Hint := TextByKey('backdrop-without-tip');
  chkTransparent.SetBounds(Scaled(460), Scaled(5), Scaled(226), Scaled(19));
  chkTransparent.OnClick := TransparentClick;
  lblInfo := NewLabel(4, 28, BACKDROP_WIDTH - 8, '', '');
  lblInfo.Height := Scaled(34);
  lblInfo.WordWrap := true;

  top_ := 65;
  lblMode := NewLabel(4, top_, LABEL_WIDTH, TextByKey('backdrop-mode'), TextByKey('backdrop-tip-mode'));
  cbMode := TComboBox.Create(self);
  cbMode.Parent := self;
  cbMode.Style := csDropDownList;
  cbMode.DropDownCount := 20;
  cbMode.SetBounds(Scaled(80), Scaled(top_), Scaled(258), Scaled(ROW - 2));
  lblMode.Width := Scaled(74);
  cbMode.Hint := lblMode.Hint;
  for m := Low(m) to High(m) do cbMode.Items.Add(TextByKey('backdrop-mode-' + BlendModeNames[m]));
  cbMode.OnChange := ModeChange;
  Put(bpBlend, 4, 1);
  Put(bpSpeed, 4, 2);
  Put(bpAngle, 4, 3);          // only one of the three is needed at a time
  Put(bpPosition, 4, 3);
  Put(bpColor, 4, 3);
  Put(bpOpacity, 4, 4);
  Put(bpLight, RIGHT_SIDE + 4, 0);
  Put(bpLightSize, RIGHT_SIDE + 4, 1);
  Put(bpShadow, RIGHT_SIDE + 4, 2);
  Put(bpShadowSize, RIGHT_SIDE + 4, 3);
  Put(bpShadowDistance, RIGHT_SIDE + 4, 4);
  Put(bpShadowAngle, RIGHT_SIDE + 4, 5);
  Put(bpReflection, RIGHT_SIDE + 4, 6);
  btnAuto := TButton.Create(self);
  btnAuto.Parent := self;
  btnAuto.Caption := TextByKey('noise-auto');
  btnAuto.Hint := TextByKey('backdrop-auto-tip');
  btnAuto.SetBounds(Scaled(4), Scaled(top_ + 5 * ROW + 14), Scaled(163), Scaled(27));
  btnAuto.OnClick := AutoClick;
  btnReset := TButton.Create(self);
  btnReset.Parent := self;
  btnReset.Caption := TextByKey('backdrop-none');
  btnReset.Hint := TextByKey('backdrop-none-tip');
  btnReset.SetBounds(Scaled(175), Scaled(top_ + 5 * ROW + 14), Scaled(163), Scaled(27));
  btnReset.OnClick := ResetClick;
  FLoading := false;
  FillGroups;
  ShowSettings;
end;

procedure TBackdropPanel.UseFlame(cp: TControlPoint; transparent: boolean);
var
  waiting: boolean;
begin
  // the picture of the last change is being made, and there is already another one
  waiting := FTimer.Enabled and (FCP <> nil) and FCP.backdrop.Same(cp.backdrop);
  FreeAndNil(FCP);
  FCP := cp.Clone;
  if not waiting then begin
    FTimer.Enabled := false;
    FSettings := cp.backdrop;
  end;
  FTransparent := transparent;
  FillGroups;
  ShowSettings;
end;

procedure TBackdropPanel.Forget;
begin
  FTimer.Enabled := false;
  FreeAndNil(FCP);
end;

// the groups that can be seen, if they are more than one; those that have already their own values
procedure TBackdropPanel.FillGroups;
var
  i, n, chosen: integer;
  groups: TGroupSet;
begin
  FLoading := true;
  try
    groups := [];
    if FCP <> nil then groups := FCP.VisibleGroups;
    n := 0;
    for i := 0 to MAX_GROUPS - 1 do
      if i in groups then inc(n);
    cbGroup.Items.BeginUpdate;
    cbGroup.Items.Clear;
    cbGroup.Items.AddObject(TextByKey('backdrop-whole'), TObject(PtrInt(-1)));
    for i := 0 to MAX_GROUPS - 1 do
      if ((i in groups) and (n > 1)) or FSettings.Own[i] then
        cbGroup.Items.AddObject(TextByKey('reaction-group') + ' ' + GroupName(i), TObject(PtrInt(i)));
    cbGroup.Items.EndUpdate;
    chosen := cbGroup.Items.IndexOfObject(TObject(PtrInt(FGroup)));
    cbGroup.ItemIndex := Max(0, chosen);
    if chosen < 0 then FGroup := -1;
  finally
    FLoading := false;
  end;
end;

procedure TBackdropPanel.ShowSettings;
var
  p: TBackdropParam;
  possible, on_: boolean;
  rule: TBackdropRule;
  back: TBackdropColor;
  info: string;
  c: integer;
begin
  FLoading := true;
  try
    possible := (FCP <> nil) and not FTransparent;
    rule := FSettings.Rules[FGroup];
    chkTransparent.Checked := FTransparent;
    chkOwn.Visible := FGroup >= 0;
    chkOwn.Checked := (FGroup >= 0) and FSettings.Own[FGroup];
    chkOwn.Enabled := possible;
    cbGroup.Enabled := possible;
    lblGroup.Enabled := possible;
    cbMode.ItemIndex := Ord(rule.Mode);
    cbMode.Enabled := possible;
    lblMode.Enabled := possible;
    for p := Low(p) to High(p) do begin
      // the first of the three stays there, grey, when none is needed
      if p in [bpAngle, bpPosition, bpColor] then begin
        on_ := rule.Counts(p) or ((p = bpAngle) and not rule.Counts(bpPosition) and not rule.Counts(bpColor));
        FLabels[p].Visible := on_;
        if p = bpColor then btnColor.Visible := on_
        else begin
          FBoxes[p].Visible := on_;
          FSliders[p].Visible := on_;
        end;
      end;
      on_ := possible and rule.Counts(p);
      FLabels[p].Enabled := on_;
      if p = bpColor then begin
        c := rule.Params[p];
        btnColor.ButtonColor := RGBToColor((c shr 16) and 255, (c shr 8) and 255, c and 255);
        btnColor.Enabled := on_;
        continue;
      end;
      FSliders[p].Enabled := on_;
      FBoxes[p].Enabled := on_;
      FBoxes[p].Number := rule.Params[p];
      if p = bpSpeed then FSliders[p].Position := SpeedToSlider(rule.Params[p]) else FSliders[p].Position := rule.Params[p];
    end;
    btnAuto.Enabled := possible;
    btnReset.Enabled := possible and FSettings.Active;

    info := TextByKey('backdrop-info');
    if FTransparent then info := TextByKey('backdrop-transparent')
    else if (FCP <> nil) and (rule.Mode <> bmNormal) then begin
      back := BackgroundOf(FCP);
      case EffectOf(rule, back) of
        beNothing: info := TextByKey('backdrop-nothing');
        beVanishes: info := TextByKey('backdrop-vanishes');
      else
        info := TextByKey('backdrop-tip-mode-' + BlendModeNames[rule.Mode]);
      end;
    end
    else if (FGroup >= 0) and not FSettings.Own[FGroup] then info := TextByKey('backdrop-follows');
    lblInfo.Caption := info;
  finally
    FLoading := false;
  end;
end;

// what is of the scene changes for all; the rest for this group, that from now on has its own values
procedure TBackdropPanel.Give(p: TBackdropParam; value: integer);
var
  rule: TBackdropRule;
begin
  if not (p in OfEachGroup) then FSettings.Params[p] := value
  else begin
    rule := FSettings.Rules[FGroup];
    rule.Params[p] := value;
    FSettings.Rules[FGroup] := rule;
  end;
  Changed(false);
end;

procedure TBackdropPanel.Changed(atOnce: boolean);
begin
  ShowSettings;
  FTimer.Enabled := false;
  if atOnce then TimerTimer(nil) else FTimer.Enabled := true;
end;

procedure TBackdropPanel.TimerTimer(Sender: TObject);
begin
  FTimer.Enabled := false;
  if FCP <> nil then FCP.backdrop := FSettings;
  if Assigned(FOnChange) then FOnChange(self);
end;

procedure TBackdropPanel.Finish;
begin
  if FTimer.Enabled then TimerTimer(nil);
end;

procedure TBackdropPanel.GroupChange(Sender: TObject);
begin
  if FLoading or (cbGroup.ItemIndex < 0) then exit;
  FGroup := PtrInt(cbGroup.Items.Objects[cbGroup.ItemIndex]);
  ShowSettings;
end;

procedure TBackdropPanel.OwnClick(Sender: TObject);
begin
  if FLoading or (FGroup < 0) then exit;
  // it starts from those of the whole fractal
  if chkOwn.Checked then FSettings.Rules[FGroup] := FSettings.Rules[-1]
  else begin
    FSettings.Own[FGroup] := false;
    FSettings.OwnRules[FGroup] := DefaultRule;
  end;
  Changed(true);
end;

procedure TBackdropPanel.TransparentClick(Sender: TObject);
begin
  if FLoading then exit;
  Finish;
  FTransparent := chkTransparent.Checked;
  ShowSettings;
  if Assigned(FOnTransparent) then FOnTransparent(self);
end;

procedure TBackdropPanel.ModeChange(Sender: TObject);
var
  rule: TBackdropRule;
begin
  if FLoading or (cbMode.ItemIndex < 0) then exit;
  rule := FSettings.Rules[FGroup];
  rule.Mode := TBlendMode(cbMode.ItemIndex);
  FSettings.Rules[FGroup] := rule;
  Changed(true);
end;

procedure TBackdropPanel.SliderChange(Sender: TObject);
var
  p: TBackdropParam;
  value: integer;
begin
  if FLoading then exit;
  p := TBackdropParam(TTrackBar(Sender).Tag);
  value := TTrackBar(Sender).Position;
  if p = bpSpeed then value := SliderToSpeed(value);
  Give(p, value);
end;

procedure TBackdropPanel.BoxChange(Sender: TObject);
begin
  if not FLoading then Give(TBackdropParam(TNumberBox(Sender).Tag), TNumberBox(Sender).Number);
end;

procedure TBackdropPanel.ColorChange(Sender: TObject);
var
  c: longint;
begin
  if FLoading then exit;
  c := ColorToRGB(btnColor.ButtonColor);
  Give(bpColor, (Red(c) shl 16) or (Green(c) shl 8) or Blue(c));
end;

procedure TBackdropPanel.AutoClick(Sender: TObject);
var
  found: TBackdrop;
begin
  if FCP = nil then exit;
  Screen.Cursor := crHourGlass;
  try
    if not ChooseBackdrop(FCP, found) then exit;
  finally
    Screen.Cursor := crDefault;
  end;
  FSettings := found;
  Changed(true);
end;

procedure TBackdropPanel.ResetClick(Sender: TObject);
begin
  FSettings := DefaultBackdrop;
  Changed(true);
end;

end.
