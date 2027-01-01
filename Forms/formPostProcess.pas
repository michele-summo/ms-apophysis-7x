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

unit formPostProcess;

interface

uses
  LCLIntf, LCLType, WinCompat, LMessages, SysUtils, Variants, Classes, Graphics, Controls, Forms, FormLayout,
  Dialogs, ExtCtrls, RenderingInterface, ControlPoint, StdCtrls, ComCtrls,
  NoiseForm, NumberBox, Translation;

type
  // what can be changed of the finished picture
  TRetouch = (rtGamma, rtBrightness, rtContrast, rtVibrancy, rtFilter);

  TfrmPostProcess = class(TForm)
    Panel1: TPanel;
    pnlBackColor: TPanel;
    ColorDialog: TColorDialog;
    pnlGamma: TLabel;
    pnlBrightness: TLabel;
    pnlContrast: TLabel;
    pnlVibrancy: TLabel;
    pnlFilter: TLabel;
    shBack: TShape;
    pnlBackground: TLabel;
    btnSave: TButton;
    btnApply: TButton;
    btnTones: TButton;
    btnAll: TButton;
    btnBackdrop: TButton;
    Timer: TTimer;
    procedure TimerTimer(Sender: TObject);
    procedure Panel1Resize(Sender: TObject);
    procedure btnBackdropClick(Sender: TObject);
    procedure BackdropChanged(Sender: TObject);
    procedure btnTonesClick(Sender: TObject);
    procedure btnAllClick(Sender: TObject);
    procedure FormCreate(Sender: TObject);
    procedure btnSaveClick(Sender: TObject);
    procedure btnApplyClick(Sender: TObject);
    procedure FormDestroy(Sender: TObject);
    procedure pnlBackColorClick(Sender: TObject);
    procedure FormClose(Sender: TObject; var Action: TCloseAction);
    procedure FormShow(Sender: TObject);

    procedure DragPanelMouseDown(Sender: TObject; Button: TMouseButton;
      Shift: TShiftState; X, Y: Integer);
    procedure DragPanelMouseMove(Sender: TObject; Shift: TShiftState; X,
      Y: Integer);
    procedure DragPanelMouseUp(Sender: TObject; Button: TMouseButton;
      Shift: TShiftState; X, Y: Integer);
    procedure DragPanelDblClick(Sender: TObject);
    procedure shBackMouseUp(Sender: TObject; Button: TMouseButton;
      Shift: TShiftState; X, Y: Integer);
  private
    { Private declarations }
    FRenderer: TBaseRenderer;
    FView: TNoiseWindow;          // the picture, with the noise reduction at its side
    FCP: TControlPoint;
    FImagename: string;

    pnlDragMode, pnlDragged, pnlMM: boolean;
    pnlDragPos, pnlDragOld: integer;
    pnlDragValue: double;
    mousepos: TPoint;

    BkgColor: TColor;
    FBoxes: array[TRetouch] of TNumberBox;
    FSliders: array[TRetouch] of TTrackBar;
    FFirst: array[TRetouch] of double;      // of the flame: a double click on the name puts it back
    FShowing: boolean;

    function GetBox(r: TRetouch): TNumberBox;
    function GetSlider(r: TRetouch): TTrackBar;
    function GetValue(r: TRetouch): double;
    procedure SetValue(r: TRetouch; value: double);
    function NameOf(r: TRetouch): TLabel;
    function OfLabel(Sender: TObject; out r: TRetouch): boolean;
    procedure MakeLines;
    procedure ShowValue(r: TRetouch);
    procedure ShowValues;
    procedure Change(r: TRetouch; value: double);
    procedure BoxChange(Sender: TObject);
    procedure SliderChange(Sender: TObject);
    procedure UpdateFlame;
    procedure SetDefaultValues;

  public
    cp : TControlPoint;

    procedure SetRenderer(Renderer: TBaseRenderer);
    procedure SetControlPoint(CP: TControlPoint);
    procedure SetImageName(imagename: string);
    function ScrollingPart: TWinControl; override;
    property View: TNoiseWindow read FView;
    property txtGamma: TNumberBox read FBoxes[rtGamma];
    property txtBrightness: TNumberBox read FBoxes[rtBrightness];
    property txtContrast: TNumberBox read FBoxes[rtContrast];
    property txtVibrancy: TNumberBox read FBoxes[rtVibrancy];
    property txtFilterRadius: TNumberBox read FBoxes[rtFilter];
    property Boxes[r: TRetouch]: TNumberBox read GetBox;
    property Sliders[r: TRetouch]: TTrackBar read GetSlider;
  end;

var
  frmPostProcess: TfrmPostProcess;

implementation

uses
  Math, Registry, Global, Main, ToneTuning, BackdropForm;

{$R *.lfm}

const
  UNITS = 1000;        // the boxes and the sliders count thousandths
  // the ends of the sliders, and those of the boxes
  LOWEST: array[TRetouch] of double = (0.01, 0.01, 0.01, 0, 0.01);
  USUAL: array[TRetouch] of double = (10, 100, 5, 5, 2);
  HIGHEST: array[TRetouch] of double = (100, 10000, 100, 100, 10);

{ TfrmPostProcess }

///////////////////////////////////////////////////////////////////////////////
procedure TfrmPostProcess.SetRenderer(Renderer: TBaseRenderer);
begin
  FView.LeaveRenderer;
  FRenderer.Free;
  FRenderer := Renderer;
end;

///////////////////////////////////////////////////////////////////////////////
procedure TfrmPostProcess.FormShow(Sender: TObject);
var
  Registry: TRegistry;
begin
  { Read posution from registry }
  Registry := TRegistry.Create;
  try
    Registry.RootKey := HKEY_CURRENT_USER;
    if Registry.OpenKey('Software\' + APP_REGKEY + '\Forms\PostProcess', False) then begin
      ReadPlace(Registry);
    end;
    Registry.CloseKey;
  finally
    Registry.Free;
  end;

end;

///////////////////////////////////////////////////////////////////////////////
procedure TfrmPostProcess.FormClose(Sender: TObject; var Action: TCloseAction);
var
  Registry: TRegistry;
begin
  { Write position to registry }
  Registry := TRegistry.Create;
  try
    Registry.RootKey := HKEY_CURRENT_USER;
    if Registry.OpenKey('\Software\' + APP_REGKEY + '\Forms\PostProcess', True) then
    begin
      WritePlace(Registry);
    end;
  finally
    Registry.Free;
  end;

  Timer.Enabled := false;
  // that window is about this picture
  if TMethod(BackdropWindow.OnChange).Data = pointer(self) then begin
    BackdropWindow.OnChange := nil;
    BackdropWindow.Close;
  end;
  FView.LeaveRenderer;
  FreeAndNil(FRenderer);
  FCP.Free;
  FCP := nil;
end;

///////////////////////////////////////////////////////////////////////////////
procedure TfrmPostProcess.SetDefaultValues;
var
  r: TRetouch;
begin
  BkgColor := RGB(Fcp.background[0], Fcp.background[1], Fcp.background[2]);
  pnlBackColor.Color := BkgColor;
  shBack.Brush.Color := BkgColor;
  // a wide filter with a high oversample would take minutes
  FBoxes[rtFilter].SetRange(Round(LOWEST[rtFilter] * UNITS), Round(Max(USUAL[rtFilter], HIGHEST[rtFilter] / Max(1, FCP.spatial_oversample)) * UNITS), UNITS, -3);
  for r := Low(TRetouch) to High(TRetouch) do FFirst[r] := GetValue(r);
  ShowValues;
end;

function TfrmPostProcess.GetBox(r: TRetouch): TNumberBox;
begin
  Result := FBoxes[r];
end;

function TfrmPostProcess.GetSlider(r: TRetouch): TTrackBar;
begin
  Result := FSliders[r];
end;

function TfrmPostProcess.GetValue(r: TRetouch): double;
begin
  case r of
    rtGamma: Result := FCP.gamma;
    rtBrightness: Result := FCP.brightness;
    rtContrast: Result := FCP.contrast;
    rtVibrancy: Result := FCP.vibrancy;
    else Result := FCP.spatial_filter_radius;
  end;
end;

procedure TfrmPostProcess.SetValue(r: TRetouch; value: double);
begin
  case r of
    rtGamma: FCP.gamma := value;
    rtBrightness: FCP.brightness := value;
    rtContrast: FCP.contrast := value;
    rtVibrancy: FCP.vibrancy := value;
    else FCP.spatial_filter_radius := value;
  end;
end;

function TfrmPostProcess.NameOf(r: TRetouch): TLabel;
begin
  case r of
    rtGamma: Result := pnlGamma;
    rtBrightness: Result := pnlBrightness;
    rtContrast: Result := pnlContrast;
    rtVibrancy: Result := pnlVibrancy;
    else Result := pnlFilter;
  end;
end;

// a box and a slider next to each name
procedure TfrmPostProcess.MakeLines;
var
  r: TRetouch;
begin
  for r := Low(TRetouch) to High(TRetouch) do begin
    FBoxes[r] := TNumberBox.Create(self);
    FBoxes[r].Name := 'box' + Copy(NameOf(r).Name, 4, 20);
    FBoxes[r].Parent := Panel1;
    FBoxes[r].TabOrder := 1 + 2 * Ord(r);
    FBoxes[r].Tag := Ord(r);
    FBoxes[r].SetRange(Round(LOWEST[r] * UNITS), Round(HIGHEST[r] * UNITS), UNITS, -3);
    FBoxes[r].Step := UNITS div 100;
    if r = rtBrightness then FBoxes[r].Step := UNITS div 10;
    FBoxes[r].OnNumber := BoxChange;
    FSliders[r] := TTrackBar.Create(self);
    FSliders[r].Name := 'slider' + Copy(NameOf(r).Name, 4, 20);
    FSliders[r].Parent := Panel1;
    FSliders[r].TabOrder := 2 + 2 * Ord(r);
    FSliders[r].Tag := Ord(r);
    FSliders[r].TickStyle := tsNone;
    FSliders[r].Min := Round(LOWEST[r] * UNITS);
    FSliders[r].Max := Round(USUAL[r] * UNITS);
    FSliders[r].LineSize := FBoxes[r].Step;
    FSliders[r].PageSize := 10 * FBoxes[r].Step;
    FSliders[r].OnChange := SliderChange;
    NameOf(r).FocusControl := FBoxes[r];
  end;
end;

// two columns, as wide as the window lets them be
procedure TfrmPostProcess.Panel1Resize(Sender: TObject);
const
  COLUMN: array[TRetouch] of integer = (0, 0, 1, 1, 1);
  ROW: array[TRetouch] of integer = (0, 1, 0, 1, 2);
var
  r: TRetouch;
  left_, wide, line, x, y: integer;
begin
  if FBoxes[High(TRetouch)] = nil then exit;
  left_ := Scale96ToForm(8);
  wide := (btnAll.Left - left_) div 2;
  line := Scale96ToForm(28);
  for r := Low(TRetouch) to High(TRetouch) do begin
    x := left_ + COLUMN[r] * wide;
    y := Scale96ToForm(4) + ROW[r] * line;
    NameOf(r).SetBounds(x, y, Scale96ToForm(108), line);
    inc(x, NameOf(r).Width + Scale96ToForm(2));
    FBoxes[r].SetBounds(x, y + (line - FBoxes[r].Height) div 2, Scale96ToForm(58), FBoxes[r].Height);
    inc(x, FBoxes[r].Width + Scale96ToForm(2));
    FSliders[r].SetBounds(x, y + Scale96ToForm(1), left_ + (COLUMN[r] + 1) * wide - Scale96ToForm(8) - x, line - Scale96ToForm(2));
  end;
end;

// the box can have more than the slider reaches
procedure TfrmPostProcess.ShowValue(r: TRetouch);
var
  before: boolean;
begin
  before := FShowing;
  FShowing := true;
  FBoxes[r].Number := Round(EnsureRange(GetValue(r), 0, 1e6) * UNITS);
  FSliders[r].Position := EnsureRange(FBoxes[r].Number, FSliders[r].Min, FSliders[r].Max);
  FShowing := before;
end;

procedure TfrmPostProcess.ShowValues;
var
  r: TRetouch;
begin
  for r := Low(TRetouch) to High(TRetouch) do ShowValue(r);
end;

procedure TfrmPostProcess.Change(r: TRetouch; value: double);
begin
  if (FCP = nil) or (FRenderer = nil) or (GetValue(r) = value) then exit;
  SetValue(r, value);
  ShowValue(r);
  // while a slider moves, the picture waits for it
  Timer.Enabled := false;
  Timer.Enabled := true;
end;

procedure TfrmPostProcess.BoxChange(Sender: TObject);
begin
  if not FShowing then Change(TRetouch((Sender as TNumberBox).Tag), (Sender as TNumberBox).Number / UNITS);
end;

procedure TfrmPostProcess.SliderChange(Sender: TObject);
begin
  if not FShowing then Change(TRetouch((Sender as TTrackBar).Tag), (Sender as TTrackBar).Position / UNITS);
end;

procedure TfrmPostProcess.TimerTimer(Sender: TObject);
begin
  UpdateFlame;
end;

///////////////////////////////////////////////////////////////////////////////
procedure TfrmPostProcess.SetControlPoint(CP: TControlPoint);
begin
  if assigned(FCP) then
    FCP.Free;

  FCP := cp.Clone;
  SetDefaultValues;
  // the settings of the render, that can be changed here without calculating the points again
  FView.Noise := FRenderer.Noise;
  FView.UseRenderer(FRenderer, FCP);
end;

///////////////////////////////////////////////////////////////////////////////
procedure TfrmPostProcess.pnlBackColorClick(Sender: TObject);
var
  col: Longint;
begin
  ColorDialog.Color := shBack.Brush.Color;
  if ColorDialog.Execute then begin
    pnlBackColor.Color := ColorDialog.Color;
    shBack.Brush.Color := ColorDialog.Color;
    col := ColorToRGB(ColorDialog.Color);
    Fcp.background[0] := col and 255;
    Fcp.background[1] := (col shr 8) and 255;
    Fcp.background[2] := (col shr 16) and 255;
    UpdateFlame;
  end;
end;

///////////////////////////////////////////////////////////////////////////////
procedure TfrmPostProcess.UpdateFlame;
begin
  Timer.Enabled := false;
  if FRenderer = nil then exit;
  Screen.Cursor := crHourGlass;
  FView.ChangeFlame(FCP);
  Screen.Cursor := crDefault;
end;

///////////////////////////////////////////////////////////////////////////////
procedure TfrmPostProcess.FormDestroy(Sender: TObject);
begin
  FView.LeaveRenderer;
  FRenderer.Free;

  if assigned(FCP) then
    FCP.Free;
end;

///////////////////////////////////////////////////////////////////////////////
procedure TfrmPostProcess.btnApplyClick(Sender: TObject);
var
  r: TRetouch;
begin
  if FRenderer = nil then exit;
  for r := Low(TRetouch) to High(TRetouch) do FBoxes[r].Finish;
  FView.Accept;
  UpdateFlame;
end;

///////////////////////////////////////////////////////////////////////////////
procedure TfrmPostProcess.btnTonesClick(Sender: TObject);
var
  tones: TTones;
begin
  if FRenderer = nil then exit;
  FView.StopChoice;
  if not ChooseTones(FRenderer, tones) then exit;
  tones.Give(FCP);
  ShowValues;
  UpdateFlame;
end;

procedure TfrmPostProcess.btnBackdropClick(Sender: TObject);
begin
  if (FCP = nil) or (FRenderer = nil) then exit;
  BackdropWindow.OnChange := BackdropChanged;
  BackdropWindow.UseFlame(FCP);
  BackdropWindow.Show;
end;

procedure TfrmPostProcess.BackdropChanged(Sender: TObject);
begin
  if (FCP = nil) or (FRenderer = nil) or FCP.backdrop.Same(BackdropWindow.Settings) then exit;
  FCP.backdrop := BackdropWindow.Settings;
  UpdateFlame;
end;

// the noise that is seen depends on the tones: they come first
procedure TfrmPostProcess.btnAllClick(Sender: TObject);
begin
  if FRenderer = nil then exit;
  btnTonesClick(Sender);
  FView.Choose;
end;

///////////////////////////////////////////////////////////////////////////////
procedure TfrmPostProcess.btnSaveClick(Sender: TObject);
begin
  if FRenderer = nil then exit;
  if Timer.Enabled then UpdateFlame;
  FView.Finish;
  FRenderer.SaveImage(FImagename);
end;

///////////////////////////////////////////////////////////////////////////////
procedure TfrmPostProcess.SetImageName(imagename: string);
begin
  FImagename := imagename;
end;

// -----------------------------------------------------------------------------

function TfrmPostProcess.OfLabel(Sender: TObject; out r: TRetouch): boolean;
var
  one: TRetouch;
begin
  for one := Low(TRetouch) to High(TRetouch) do
    if Sender = NameOf(one) then begin
      r := one;
      exit(FCP <> nil);
    end;
  r := rtGamma;
  Result := false;
end;

procedure TfrmPostProcess.DragPanelMouseDown(Sender: TObject;
  Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  r: TRetouch;
begin
  if (Button <> mbLeft) or not OfLabel(Sender, r) then exit;
  pnlDragValue := GetValue(r);
  if r = rtFilter then pnlDragValue := pnlDragValue * 10;

  pnlDragMode := true;
  pnlDragPos := 0;
  pnlDragOld := x;
  pnlMM := false;
  SetCaptureControl(TControl(Sender));
  Screen.Cursor := crHSplit;
  GetCursorPos(mousepos); // hmmm
  pnlDragged := false;
end;

procedure TfrmPostProcess.DragPanelMouseMove(Sender: TObject; Shift: TShiftState;
  X, Y: Integer);
var
  v: double;
  r: TRetouch;
begin
  if pnlMM then // hack: to skip MouseMove event
  begin
    pnlMM:=false;
  end
  else
  if pnlDragMode and (x <> pnlDragOld) then
  begin
    Inc(pnlDragPos, x - pnlDragOld);

    if GetKeyState(VK_MENU) < 0 then v := 100000
    else if GetKeyState(VK_CONTROL) < 0 then v := 10000
    else if GetKeyState(VK_SHIFT) < 0 then v := 100
    else v := 1000;

    v := Round6(pnlDragValue + pnlDragPos / v);

    SetCursorPos(MousePos.x, MousePos.y); // hmmm
    pnlMM:=true;

    if not OfLabel(Sender, r) then exit;
    if r = rtFilter then v := v / 10;
    Change(r, EnsureRange(v, LOWEST[r], HIGHEST[r]));
    pnlDragged := true;
  end;
end;

procedure TfrmPostProcess.DragPanelMouseUp(Sender: TObject; Button: TMouseButton;
  Shift: TShiftState; X, Y: Integer);
begin
  if Button <> mbLeft then exit;

  if pnlDragMode then
  begin
    SetCaptureControl(nil);
    pnlDragMode := false;
    Screen.Cursor := crDefault;

    if pnlDragged then
    begin
      //UpdateFlame;
      pnlDragged := False;
    end;
  end;
end;

procedure TfrmPostProcess.DragPanelDblClick(Sender: TObject);
var
  r: TRetouch;
begin
  if OfLabel(Sender, r) then Change(r, FFirst[r]);
end;

procedure TfrmPostProcess.shBackMouseUp(Sender: TObject;
  Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
   pnlBackColorClick(sender);
end;

procedure TfrmPostProcess.FormCreate(Sender: TObject);
var
  r: TRetouch;
begin
  btnApply.Caption := TextByKey('common-apply');
	pnlFilter.Caption := TextByKey('common-filterradius');
	pnlGamma.Caption := TextByKey('common-gamma');
	pnlBrightness.Caption := TextByKey('common-brightness');
	pnlContrast.Caption := TextByKey('common-contrast');
	pnlVibrancy.Caption := TextByKey('common-vibrancy');
	pnlBackground.Caption := TextByKey('common-background');
	for r := Low(TRetouch) to High(TRetouch) do begin
	  NameOf(r).Hint := TextByKey('postprocess-name-tip');
	  NameOf(r).ShowHint := true;
	end;
	self.Caption := TextByKey('postprocess-title');
	btnSave.Caption := TextByKey('postprocess-save');
  btnTones.Caption := TextByKey('postprocess-tones');
  btnTones.Hint := TextByKey('postprocess-tones-tip');
  btnAll.Caption := TextByKey('postprocess-all');
  btnBackdrop.Caption := TextByKey('postprocess-backdrop');
  btnBackdrop.Hint := TextByKey('postprocess-backdrop-tip');
  btnAll.Hint := TextByKey('postprocess-all-tip');
  MakeLines;
  Panel1Resize(Panel1);
  FView := TNoiseWindow.Create(self);
  FView.PutIn(self);
end;

function TfrmPostProcess.ScrollingPart: TWinControl;
begin
  Result := nil;
  if FView <> nil then Result := FView.ScrollingPart;
end;

end.
