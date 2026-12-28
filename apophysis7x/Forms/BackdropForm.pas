{
  Fractal and background: a small window next to the picture that it changes, the main window or the retouch of a
  finished render. It only holds the settings; who opened it is told when they change. }
unit BackdropForm;

{$mode delphi}{$H+}

interface

uses
  Classes, SysUtils, Forms, Controls, StdCtrls, ComCtrls, ExtCtrls, ControlPoint, BackdropFilter, NumberBox, FormLayout;

type
  TBackdropWindow = class(TForm)
    lblInfo, lblLight, lblLightSize, lblShadow, lblShadowSize, lblShadowDistance, lblShadowAngle, lblReflection,
    lblMode, lblBlend: TLabel;
    tbLight, tbLightSize, tbShadow, tbShadowSize, tbShadowDistance, tbShadowAngle, tbReflection, tbBlend: TTrackBar;
    cbMode: TComboBox;
    btnAuto, btnReset, btnClose: TButton;
    Timer: TTimer;
    procedure FormCreate(Sender: TObject);
    procedure FormDestroy(Sender: TObject);
    procedure FormClose(Sender: TObject; var Action: TCloseAction);
    procedure SliderChange(Sender: TObject);
    procedure ModeChange(Sender: TObject);
    procedure btnAutoClick(Sender: TObject);
    procedure btnResetClick(Sender: TObject);
    procedure btnCloseClick(Sender: TObject);
    procedure TimerTimer(Sender: TObject);
  private
    FCP: TControlPoint;
    FSettings: TBackdrop;
    FLoading: boolean;
    FLabels: array[TBackdropParam] of TLabel;
    FSliders: array[TBackdropParam] of TTrackBar;
    FBoxes: array[TBackdropParam] of TNumberBox;
    procedure BoxChange(Sender: TObject);
    procedure ShowSettings;
    procedure Changed(atOnce: boolean);
  public
    OnChange: TNotifyEvent;
    // the flame whose settings are shown; what was being changed is told before
    procedure UseFlame(cp: TControlPoint);
    property Settings: TBackdrop read FSettings;
  end;

var
  BackdropWindow: TBackdropWindow;

implementation

uses
  ToneTuning, Translation;

{$R *.lfm}

procedure TBackdropWindow.FormCreate(Sender: TObject);
var
  p: TBackdropParam;
  m: TBlendMode;
begin
  FLabels[bpLight] := lblLight;
  FLabels[bpLightSize] := lblLightSize;
  FLabels[bpShadow] := lblShadow;
  FLabels[bpShadowSize] := lblShadowSize;
  FLabels[bpShadowDistance] := lblShadowDistance;
  FLabels[bpShadowAngle] := lblShadowAngle;
  FLabels[bpReflection] := lblReflection;
  FLabels[bpBlend] := lblBlend;
  FSliders[bpLight] := tbLight;
  FSliders[bpLightSize] := tbLightSize;
  FSliders[bpShadow] := tbShadow;
  FSliders[bpShadowSize] := tbShadowSize;
  FSliders[bpShadowDistance] := tbShadowDistance;
  FSliders[bpShadowAngle] := tbShadowAngle;
  FSliders[bpReflection] := tbReflection;
  FSliders[bpBlend] := tbBlend;
  FSettings := DefaultBackdrop;
  FLoading := true;
  Caption := TextByKey('backdrop-title');
  for m := Low(m) to High(m) do cbMode.Items.Add(TextByKey('backdrop-mode-' + BlendModeNames[m]));
  lblMode.Caption := TextByKey('backdrop-mode');
  lblMode.Hint := TextByKey('backdrop-tip-mode');
  cbMode.Hint := lblMode.Hint;
  for p := Low(p) to High(p) do begin
    FLabels[p].Caption := TextByKey('backdrop-param-' + BackdropParamNames[p]);
    FLabels[p].Hint := TextByKey('backdrop-tip-' + BackdropParamNames[p]);
    FSliders[p].Hint := FLabels[p].Hint;
    FSliders[p].Tag := Ord(p);
    FSliders[p].Min := BackdropLow[p];
    FSliders[p].Max := BackdropHigh[p];
    FBoxes[p] := TNumberBox.Create(self);
    with FBoxes[p] do begin
      Tag := Ord(p);
      Parent := self;
      SetRange(BackdropLow[p], BackdropHigh[p]);
      SetBounds(FSliders[p].Left, FSliders[p].Top, Scale96ToForm(46), FSliders[p].Height);
      TabOrder := FSliders[p].TabOrder;
      Hint := FLabels[p].Hint;
      OnNumber := BoxChange;
    end;
    FLabels[p].FocusControl := FBoxes[p];
    FSliders[p].Width := FSliders[p].Width - FBoxes[p].Width - Scale96ToForm(2);
    FSliders[p].Left := FBoxes[p].Left + FBoxes[p].Width + Scale96ToForm(2);
  end;
  btnAuto.Caption := TextByKey('noise-auto');
  btnAuto.Hint := TextByKey('backdrop-auto-tip');
  btnReset.Caption := TextByKey('backdrop-none');
  btnReset.Hint := TextByKey('backdrop-none-tip');
  btnClose.Caption := TextByKey('common-close');
  FLoading := false;
  ShowSettings;
end;

procedure TBackdropWindow.FormDestroy(Sender: TObject);
begin
  FCP.Free;
end;

procedure TBackdropWindow.FormClose(Sender: TObject; var Action: TCloseAction);
begin
  if Timer.Enabled then TimerTimer(nil);
end;

procedure TBackdropWindow.UseFlame(cp: TControlPoint);
begin
  Timer.Enabled := false;
  FreeAndNil(FCP);
  FCP := cp.Clone;
  FSettings := cp.backdrop;
  ShowSettings;
end;

procedure TBackdropWindow.ShowSettings;
var
  p: TBackdropParam;
  possible: boolean;
begin
  FLoading := true;
  try
    possible := (FCP <> nil) and not FCP.Transparency;
    if possible then lblInfo.Caption := TextByKey('backdrop-info') else lblInfo.Caption := TextByKey('backdrop-transparent');
    cbMode.ItemIndex := Ord(FSettings.Mode);
    cbMode.Enabled := possible;
    for p := Low(p) to High(p) do begin
      FSliders[p].Position := FSettings.Params[p];
      FBoxes[p].Number := FSettings.Params[p];
      FSliders[p].Enabled := possible and FSettings.Counts(p);
      FBoxes[p].Enabled := FSliders[p].Enabled;
      FLabels[p].Enabled := FSliders[p].Enabled;
    end;
    btnAuto.Enabled := possible;
    btnReset.Enabled := possible and not FSettings.Same(DefaultBackdrop);
  finally
    FLoading := false;
  end;
end;

procedure TBackdropWindow.Changed(atOnce: boolean);
begin
  ShowSettings;
  Timer.Enabled := false;
  if atOnce then TimerTimer(nil) else Timer.Enabled := true;
end;

procedure TBackdropWindow.TimerTimer(Sender: TObject);
begin
  Timer.Enabled := false;
  if FCP <> nil then FCP.backdrop := FSettings;
  if Assigned(OnChange) then OnChange(self);
end;

procedure TBackdropWindow.SliderChange(Sender: TObject);
begin
  if FLoading then exit;
  FSettings.Params[TBackdropParam(TTrackBar(Sender).Tag)] := TTrackBar(Sender).Position;
  Changed(false);
end;

procedure TBackdropWindow.BoxChange(Sender: TObject);
begin
  if FLoading then exit;
  FSettings.Params[TBackdropParam(TNumberBox(Sender).Tag)] := TNumberBox(Sender).Number;
  Changed(false);
end;

procedure TBackdropWindow.ModeChange(Sender: TObject);
begin
  if FLoading then exit;
  FSettings.Mode := TBlendMode(cbMode.ItemIndex);
  Changed(true);
end;

procedure TBackdropWindow.btnAutoClick(Sender: TObject);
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

procedure TBackdropWindow.btnResetClick(Sender: TObject);
begin
  FSettings := DefaultBackdrop;
  Changed(true);
end;

procedure TBackdropWindow.btnCloseClick(Sender: TObject);
begin
  Close;
end;

end.
