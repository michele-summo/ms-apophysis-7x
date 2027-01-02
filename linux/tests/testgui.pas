{ Test dell'interfaccia: le finestre si aprono e l'anteprima viene calcolata e mostrata. }
unit testgui;
{$mode delphi}{$H+}
interface
uses FineTextures, XForm, {$ifdef windows}Windows, {$endif}Classes, SysUtils, Registry, RndFlame, XFormMan, Math, ImgList, IntfGraphics, FPImage, TypInfo, Forms, FormLayout, Controls, StdCtrls, ComCtrls, Buttons, ExtCtrls, Menus, Graphics, LCLIntf, LCLType, ValEdit, Types, fpcunit, testregistry, ScanBuf, RenderStore,
  Main, Tracer, About, Adjust, Browser, Editor, FormExport, formPostProcess, FormRender, Fullscreen, ImageColoring,
  LoadTracker, Mutate, Options, Save, SavePreset, SplashForm, Template, Curves, Global, varGenericPlugin,
  Translation, LayerGrid, NoiseForm, ReactionForm, BackdropForm, BackdropPanel, BackdropFilter, ColorReactions, ControlPoint, Settings, testengine, NoiseReduction, NumberBox, ToneTuning, RenderingInterface, RenderingImplementation, Icons, ImageFormats, CpuLimit{$ifdef LCLQt5}, qt5{$endif}, VariationGroups, CheckLst;
type
  TErrorSink = class procedure Handle(Sender: TObject; E: Exception); end;
  TFormCase = class(TTestCase)
  private FForm: TForm;
  protected procedure RunTest; override;
  public constructor CreateFor(f: TForm);
  end;
  TTestGui = class(TTestCase)
  private procedure WaitLit(const what: string);
  published
    procedure SplashProgress;
    procedure NameIsApophysisMS;
    procedure PreviewIsDrawn;
    procedure SelectingAnotherFlameRedraws;
    procedure MenusOpenWorkingTools;
    procedure FullscreenRenders;
    procedure NoisePreview;
    procedure NoisePreviewAsUsersOpenIt;
    procedure NoiseAfterTheRender;
    procedure NoiseLayers;
    procedure AutomaticNoise; procedure TuningMovesThePanel;
    procedure FractalAndBackground;
    procedure ZoneWithTheMouse; procedure ZoomFromAScrolledPicture;
    procedure NoiseInTheRetouchWindow;
    procedure ReactionWindow;
    procedure GroupInTheEditor; procedure ColorsOfAGroup; procedure RetouchWithSliders; procedure PlaceWaitsInTheRetouch;
    procedure IconsAreDrawn;
    procedure AdjustTabsAreWhole;
    procedure ColorsInAdjust;
    procedure NewFlamesAreWide;
  end;
  TTestAutoRendering = class(TTestCase)
  published
    procedure EverythingAutomatic;
    procedure AutomaticInTheRetouch;
    procedure AutomaticDecidedLater; procedure AutomaticAmount;
    procedure BackgroundInTheRetouch;
  end;
  TTestRendering = class(TTestCase)
  published
    procedure RenderToFile;
    procedure RememberedValuesAreUsed;
    procedure BackgroundIsKept;
    procedure RenderFormats;
    procedure PauseInTheRenderWindow;
    procedure HalfDoneInTheRenderWindow;
    procedure CommandsWhileItRenders;
    procedure NoiseWhileItRenders;
    procedure RawIsRetouched;
    procedure PartialRawAsks;
    procedure RawFromTheOpenCommand;
    procedure InterruptedKeepsItsFile;
    procedure ResumedKeepsTheChoices;
    procedure RetouchWithLittleMemory;
    procedure ThreadsInTheOptions;
    procedure FineTexturesInTheWindow;
    procedure SaveClosesTheDialog;
    procedure ImageNameWhileItRenders;
    procedure RawWhereTheUserWants;
    procedure RawNameWhileItRenders;
    procedure ChosenRawIsResumed;
  end;
  TTestEditor = class(TTestCase)
  published
    procedure FinalTransformOnlyWhenOn;
    procedure RandomFlamesHaveNoFinal;
    procedure VariationsAreListed;
    procedure ListsFillTheirPage;
    procedure RandomValuesFromTheHead;
    procedure UnusedVariationsAreHidden;
    procedure VariationsInOrder;
    procedure KindsHaveTheirColour;
    procedure OptionsTurnOnAWholeGroup;
    procedure VariationTextIsReadable;
    procedure SavedPlaceFollowsTheScale;
  end;
  // preme i pulsanti delle finestre del sistema: vedi sotto
  TSavePresser = class(TTimer)
  public Seen, Questions: Integer; Stuck, Yes, Leave: Boolean; Name: string; Before: procedure;
    constructor Create(AOwner: TComponent); override;
    procedure Look(Sender: TObject);
    procedure Press(button: TSpeedButton);
  private FTries: Integer;
  end;
procedure CreateForms;
procedure Pump(ms: Integer);
procedure Photograph(f: TForm; const suffix: string = '');
procedure RegisterGuiTests;
implementation
uses testimages, testundo;
type TPublicControl = class(TControl) public property Font; end;
var LastError: string; Sink: TErrorSink;

procedure TErrorSink.Handle(Sender: TObject; E: Exception);
begin
  LastError := LastError + E.ClassName + ': ' + E.Message + ' ' + BackTraceStrFunc(ExceptAddr) + LineEnding;
  DumpExceptionBackTrace(StdErr);
end;

procedure Pump(ms: Integer);
var t: QWord;
begin
  t := GetTickCount64;
  repeat Application.ProcessMessages; CheckSynchronize; SysUtils.Sleep(5) until GetTickCount64 - t >= QWord(ms);
end;

// con APO_SHOTS=cartella salva le immagini delle finestre provate
procedure Photograph(f: TForm; const suffix: string);
var b: TBitmap; p: TPortableNetworkGraphic;
begin
  if GetEnvironmentVariable('APO_SHOTS') = '' then exit;
  Pump(300); b := f.GetFormImage; p := TPortableNetworkGraphic.Create;
  try p.Assign(b); p.SaveToFile(IncludeTrailingPathDelimiter(GetEnvironmentVariable('APO_SHOTS')) + f.ClassName + suffix + '.png'); finally p.Free; b.Free; end;
end;

procedure CreateForms;
begin
  Application.OnException := Sink.Handle;
  Application.ShowMainForm := False;
  SplashWindow := TSplashWindow.Create(Application);
  Application.CreateForm(TMainForm, MainForm);
  // la finestra principale apre questo file al posto delle 100 fractali casuali
  RememberLastOpenFile := True; LastOpenFile := GetEnvironmentVariable('APO_FLAME'); LastOpenFileEntry := 1;
  Application.CreateForm(TTraceForm, TraceForm);
  Application.CreateForm(TAboutForm, AboutForm);
  Application.CreateForm(TAdjustForm, AdjustForm);
  Application.CreateForm(TGradientBrowser, GradientBrowser);
  Application.CreateForm(TEditForm, EditForm);
  Application.CreateForm(TExportDialog, ExportDialog);
  Application.CreateForm(TfrmPostProcess, frmPostProcess);
  Application.CreateForm(TRenderForm, RenderForm);
  Application.CreateForm(TFullscreenForm, FullscreenForm);
  Application.CreateForm(TfrmImageColoring, frmImageColoring);
  Application.CreateForm(TLoadForm, LoadForm);
  Application.CreateForm(TMutateForm, MutateForm);
  Application.CreateForm(TOptionsForm, OptionsForm);
  Application.CreateForm(TSaveForm, SaveForm);
  Application.CreateForm(TSavePresetForm, SavePresetForm);
  Application.CreateForm(TTemplateForm, TemplateForm);
  Application.CreateForm(TCurvesForm, CurvesForm);
  Application.CreateForm(TBackdropWindow, BackdropWindow);
end;

constructor TFormCase.CreateFor(f: TForm);
begin inherited CreateWith('RunTest', f.ClassName); FForm := f; TestName := f.ClassName; end;

// con APO_LANG: i testi della finestra rimasti in inglese (APO_LEFT=1 elenca anche quelli non previsti)
function LeftInEnglish(f: TForm): string;
var i: Integer; c: TComponent;
  procedure One(const p: string);
  var v: string;
  begin
    if not IsPublishedProp(c, p) then exit;
    v := GetStrProp(c, p);
    if TranslateText(v) <> v then Result := Result + c.Name + '.' + p + '=' + v + '; '
    else if (GetEnvironmentVariable('APO_LEFT') <> '') and (Length(v) > 2) then WriteLn('TESTO ', f.ClassName, '.', c.Name, '.', p, '=', v);
  end;
begin
  Result := '';
  if CurrentLanguage = 'en' then exit;
  for i := -1 to f.ComponentCount - 1 do begin
    if i < 0 then c := f else c := f.Components[i];
    One('Caption'); One('Hint');
  end;
end;

// APO_FIT=1: elenca le scritte piu' larghe del loro posto
procedure ShowNarrow(f: TForm);
var i, w, room: Integer; c: TControl; v: string; b: TBitmap;
begin
  for i := 0 to f.ComponentCount - 1 do if f.Components[i] is TPageControl then with TPageControl(f.Components[i]) do
    for w := 0 to PageCount - 1 do if Pages[w].TabVisible then begin ActivePageIndex := w; Photograph(f, '-' + IntToStr(w)); end;
  b := TBitmap.Create;
  try
    for i := 0 to f.ComponentCount - 1 do if f.Components[i] is TControl then begin
      c := TControl(f.Components[i]);
      if not c.Visible or (c.Parent = nil) or not IsPublishedProp(c, 'Caption') then continue;
      v := StringReplace(GetStrProp(c, 'Caption'), '&', '', [rfReplaceAll]);
      if (v = '') or (c is TToolButton) or (c is TToolBar) or (c is TCustomPage) then continue;
      b.Canvas.Font.Assign(TPublicControl(c).Font); w := b.Canvas.TextWidth(v); room := c.Width;
      if c is TCustomLabel then begin
        if TLabel(c).WordWrap then continue;
        room := c.Parent.ClientWidth - c.Left; if not TLabel(c).AutoSize then room := Min(room, c.Width);
      end
      else if (c is TCheckBox) or (c is TRadioButton) then begin w := w + 22; room := Min(c.Width, c.Parent.ClientWidth - c.Left) end
      else if (c is TCustomGroupBox) then w := w + 16
      else if (c is TCustomButton) or (c is TSpeedButton) then w := w + 8
      else if c is TCustomPanel then w := w + 2 else continue;
      if w > room then WriteLn('STRETTO ', f.ClassName, '.', c.Name, ' ', w, '>', room, ' ', v);
    end;
  finally b.Free; end;
end;

procedure TFormCase.RunTest;
begin
  LastError := '';
  FForm.Show; Pump(250);
  AssertEquals('errori all''apertura', '', LastError);
  AssertTrue('finestra non visibile', FForm.Visible);
  Photograph(FForm); ShowNarrow(FForm);
  AssertEquals('in inglese', '', LeftInEnglish(FForm));
  if FForm <> MainForm then FForm.Close; Pump(50);
  AssertEquals('errori alla chiusura', '', LastError);
end;

// pixel colorati di un'immagine (i segni bianchi o grigi non contano)
function Colored(g: TGraphic): Integer;
var s: TScanBuffer; x, y: Integer;
begin
  Result := 0;
  if not (g is TCustomBitmap) or g.Empty then Exit;
  s := TScanBuffer.CreateFrom(TCustomBitmap(g));
  try for y := 0 to s.Height - 1 do for x := 0 to s.Width - 1 do
    if Abs(Integer(PByte(s[y])[x * 3]) - Integer(PByte(s[y])[x * 3 + 2])) > 8 then Inc(Result);
  finally s.Free; end;
end;

procedure SaveShot(f: TForm; const n: string);
var b: TBitmap; dir: string;
begin
  dir := GetEnvironmentVariable('APO_SHOTS'); if dir = '' then Exit;
  b := f.GetFormImage;
  try b.SaveToFile(IncludeTrailingPathDelimiter(dir) + n + '.bmp'); finally b.Free; end;
end;

procedure TTestGui.WaitLit(const what: string);
var t: QWord; n: Integer;
begin
  LastError := ''; t := GetTickCount64;
  repeat
    Pump(200); n := Colored(MainForm.Image.Picture.Graphic);
    if n > 500 then Break;
  until GetTickCount64 - t > 15000;
  AssertEquals('', LastError);
  AssertTrue(what + ': anteprima vuota', n > 500);
end;

procedure TTestGui.SplashProgress;
var s: TSplashWindow;
begin
  s := TSplashWindow.Create(nil);
  try
    s.SetInfo('prova', 50); AssertEquals('prova', s.lblInfo.Caption); AssertEquals(s.shpTrack.Width div 2, s.shpBar.Width);
    s.SetProgress(250); AssertEquals(s.shpTrack.Width, s.shpBar.Width);
    s.SetProgress(-3); AssertEquals(0, s.shpBar.Width);
    s.SetInfo('altro'); AssertEquals(0, s.shpBar.Width);
  finally s.Free; end;
end;

// il vecchio nome non deve comparire in nessun testo visibile (il link ai crediti e' ammesso)
procedure TTestGui.NameIsApophysisMS;
  procedure Check(const where, s: string);
  begin
    if Pos('sourceforge', s) > 0 then Exit;
    AssertTrue(where + ': ' + s, (Pos('apophysis 7', LowerCase(s)) = 0) and (Pos('unofficial', LowerCase(s)) = 0));
  end;
var i, j: Integer; f: TCustomForm; c: TComponent;
begin
  AssertEquals('Apophysis MS', APP_NAME);
  AssertTrue(MainForm.Caption, Pos('Apophysis MS', MainForm.Caption) = 1);
  AssertTrue('firma nei file .flame', Pos('version="Apophysis MS', MainForm.RetrieveXML(MainCp)) > 0);
  for i := 0 to Screen.CustomFormCount - 1 do begin
    f := Screen.CustomForms[i]; Check(f.ClassName, f.Caption);
    for j := 0 to f.ComponentCount - 1 do begin
      c := f.Components[j];
      if c is TControl then begin Check(f.ClassName + '.' + c.Name, TControl(c).Caption); Check(f.ClassName + '.' + c.Name, TControl(c).Hint); end;
      if c is TMenuItem then Check(f.ClassName + '.' + c.Name, TMenuItem(c).Caption);
    end;
  end;
end;

procedure TTestGui.PreviewIsDrawn;
begin
  AssertTrue('nessuna fractale in elenco', MainForm.ListView1.Items.Count >= 2);
  WaitLit(MainCp.name);
end;

procedure TTestGui.SelectingAnotherFlameRedraws;
var first: string;
begin
  first := MainCp.name;
  MainForm.ListView1.Selected := MainForm.ListView1.Items[1]; Pump(100);
  AssertTrue('selezione ignorata', MainCp.name <> first);
  WaitLit(MainCp.name);
end;

procedure TTestGui.MenusOpenWorkingTools;
var i: Integer; c: TComponent;
begin
  LastError := '';
  MainForm.mnuMutateClick(nil); Pump(600);
  for i := 0 to 8 do begin
    c := MutateForm.FindComponent('Image' + IntToStr(i)); AssertTrue(c is TImage);
    if Colored(TImage(c).Picture.Graphic) > 50 then Continue;
    AssertTrue('la prima mutazione deve mostrare la fractale di partenza', i > 0);
  end;
  SaveShot(MutateForm, 'menu-mutate'); MutateForm.Close;
  MainForm.mnuAdjustClick(nil); Pump(600);
  AssertTrue('anteprima di Adjust vuota', Colored(AdjustForm.PreviewImage.Picture.Graphic) > 50);
  SaveShot(AdjustForm, 'menu-adjust');
  MainForm.mnuGradClick(nil); Pump(200);
  AssertTrue('sfumatura vuota', Colored(AdjustForm.GradientImage.Picture.Graphic) > 50);
  SaveShot(AdjustForm, 'menu-gradient'); AdjustForm.Close;
  MainForm.mnuEditorClick(nil); Pump(400);
  AssertTrue('anteprima dell''editor vuota', Colored(EditForm.PreviewImage.Picture.Graphic) > 50);
  EditForm.Close; Pump(50);
  AssertEquals('', LastError);
end;

procedure TTestGui.FullscreenRenders;
var t: QWord;
begin
  LastError := ''; MainForm.mnuFullScreenClick(nil); t := GetTickCount64;
  repeat Pump(200) until (Colored(FullscreenForm.Image.Picture.Graphic) > 500) or (GetTickCount64 - t > 15000);
  SaveShot(FullscreenForm, 'fullscreen');
  AssertTrue('schermo intero vuoto', Colored(FullscreenForm.Image.Picture.Graphic) > 500);
  FullscreenForm.Close; Pump(100); AssertEquals('', LastError);
end;

function SameBitmap(a, b: TBitmap): Boolean;
var p, q: TScanBuffer; y: Integer;
begin
  p := TScanBuffer.CreateFrom(a); q := TScanBuffer.CreateFrom(b);
  try
    Result := (p.Width = q.Width) and (p.Height = q.Height);
    for y := 0 to p.Height - 1 do if Result then Result := CompareMem(p[y], q[y], p.Width * 3);
  finally p.Free; q.Free; end;
end;

procedure TTestGui.NoisePreview;
var w: TNoiseWindow; t: QWord; n: TNoiseSettings; b: TBitmap; m: Integer;
begin
  n := DefaultNoise; w := TNoiseWindow.Create(Application); b := TBitmap.Create;
  try
    w.Noise := n; MainCp.sample_density := 5; MainCp.cameraPitch := 0.8; w.StartPreview(MainCp, 320, 240); w.Show; t := GetTickCount64;
    repeat Pump(50) until (w.Ready <> nil) or (GetTickCount64 - t > 20000);
    AssertTrue('anteprima non calcolata', w.Ready <> nil);
    Pump(400); AssertTrue('senza algoritmo resta l''originale', SameBitmap(w.Original, w.Reduced));
    for m := 1 to w.cbMethod.Items.Count - 1 do begin
      b.Assign(w.Reduced);
      w.cbMethod.ItemIndex := m; w.SettingsChange(w.cbMethod); Pump(500);
      AssertFalse(w.cbMethod.Items[m] + ': l''anteprima non cambia', SameBitmap(b, w.Reduced));
      AssertFalse(w.cbMethod.Items[m] + ': descrizione', w.lblHint.Caption = '');
    end;
    // ogni algoritmo ricorda i suoi valori; il tasto riporta solo quello scelto ai predefiniti
    w.cbMethod.ItemIndex := Ord(nmNonLocal); w.SettingsChange(w.cbMethod); w.Sliders[npStrength].Position := 70; Pump(300);
    w.cbMethod.ItemIndex := Ord(nmAdaptive); w.SettingsChange(w.cbMethod); AssertFalse('parametro di un altro', w.Sliders[npStrength].Visible); AssertTrue(w.Sliders[npPoints].Visible);
    w.Sliders[npPoints].Position := 40; w.Sliders[npSpread].Position := 12; w.tbSpeckles.Position := 30; Pump(500);
    AssertEquals(40, w.Noise.Params[npPoints]); AssertEquals(12, w.Noise.Params[npSpread]); AssertEquals(30, w.Noise.Speckles);
    AssertTrue(w.btnReset.Enabled); AssertTrue(Pos('30', NoiseSummary(w.Noise)) > 0);
    // 2D e 3D
    AssertTrue('profondita non calcolata', w.Ready.DepthsKnown); b.Assign(w.Reduced);
    w.cbSpace.ItemIndex := 1; w.SettingsChange(w.cbSpace); Pump(600); AssertTrue(w.tbTolerance.Visible); AssertFalse('3D uguale a 2D', SameBitmap(b, w.Reduced));
    AssertTrue(Pos('3D', NoiseSummary(w.Noise)) > 0);
    for m := 0 to 3 do begin w.cbZoom.ItemIndex := m; w.ZoomChange(nil); Pump(60); end;
    w.cbMethod.ItemIndex := Ord(nmAdaptiveNonLocal); w.SettingsChange(w.cbMethod); Pump(600); Photograph(w, '-lines');
    w.cbMethod.ItemIndex := Ord(nmAdaptive); w.SettingsChange(w.cbMethod); w.btnReset.Click; Pump(400);
    AssertEquals(16, w.Noise.Params[npPoints]); AssertTrue(w.Noise.Method = nmAdaptive); AssertFalse(w.btnReset.Enabled); AssertFalse(w.tbTolerance.Visible);
    w.cbMethod.ItemIndex := Ord(nmNonLocal); w.SettingsChange(w.cbMethod); AssertEquals('gli altri non cambiano', 70, w.Sliders[npStrength].Position); Pump(400);
    // densita', raggio e oversample fanno ripartire il calcolo, da soli
    b.Assign(w.Original); AssertEquals('5', w.cbDensity.Text); w.cbDensity.Text := '12'; w.QualityChange(nil); w.edOversample.Value := 2; w.edFilter.Value := 0.8;
    Pump(900); t := GetTickCount64; repeat Pump(50) until (w.Ready <> nil) or (GetTickCount64 - t > 20000); Pump(300);
    AssertTrue('non ricalcolata', w.Ready <> nil); AssertFalse('stessa anteprima', SameBitmap(b, w.Original)); AssertTrue(Pos('12', w.lblInfo.Caption) > 0);
    AssertEquals('le impostazioni restano', 70, w.Noise.Params[npStrength]); Photograph(w);
    AssertEquals(LastError, '', LastError);
  finally b.Free; w.Free; MainCp.cameraPitch := 0; end;
  // chiusa durante il calcolo
  w := TNoiseWindow.Create(Application); MainCp.sample_density := 2000; w.StartPreview(MainCp, 320, 240); w.Show; Pump(200); w.Close; w.Free;
  MainCp.sample_density := 5;
end;

// Il programma apre la finestra con ShowModal, che ne ricrea l'handle dopo l'inizio del calcolo
type
  TCloser = class(TTimer)
  public
    Window: TNoiseWindow; Since: QWord; Seen: Boolean;
    procedure Look(Sender: TObject);
  end;

procedure TCloser.Look(Sender: TObject);
begin
  Seen := (Window.Ready <> nil) and (Window.Original.Width > 0);
  if not Seen and (GetTickCount64 - Since < 15000) then exit;
  Enabled := False; Photograph(Window, '-modal'); Window.ModalResult := mrOk;
end;

procedure TTestGui.NoisePreviewAsUsersOpenIt;
var w: TNoiseWindow; c: TCloser;
begin
  w := TNoiseWindow.Create(Application); c := TCloser.Create(nil);
  try
    MainCp.sample_density := 5; w.StartPreview(MainCp, 320, 240);
    c.Window := w; c.Since := GetTickCount64; c.Interval := 100; c.OnTimer := c.Look; c.Enabled := True;
    w.ShowModal; AssertTrue('l''anteprima resta nera', c.Seen); AssertEquals(LastError, '', LastError);
  finally c.Free; w.Free; end;
end;

procedure WaitMain;
var t: QWord;
begin t := GetTickCount64; while (MainForm.RedrawTimer.Enabled or (MainForm.Image.Cursor = crAppStart)) and (GetTickCount64 - t < 30000) do Pump(30); Pump(50); end;

// la scheda aspetta un momento dopo l'ultimo movimento, e la macchina puo' essere lenta
function Arrives(p: TBackdropParam; value: Integer): Boolean;
var t: QWord;
begin t := GetTickCount64; while (MainCp.backdrop.Params[p] <> value) and (GetTickCount64 - t < 5000) do Pump(30); Result := MainCp.backdrop.Params[p] = value; end;

// la scheda delle regolazioni: ogni comando, la vista principale che cambia davvero, i gruppi, lo sfondo trasparente e di nuovo opaco
procedure TTestGui.FractalAndBackground;
var p: TBackdropPanel; q: TBackdropParam; i, undo, short, density: Integer; plain, with_, e: TBitmap; old: TControlPoint; keepT: Boolean; keepP: Integer;
  function Seen: TBitmap; begin WaitMain; Result := TBitmap.Create; Result.Assign(MainForm.Image.Picture.Graphic); end;
begin
  LastError := ''; old := MainCp.Clone; keepT := ShowTransparency; keepP := PNGTransparency; plain := nil; with_ := nil; e := nil; density := Round(defSampleDensity); defSampleDensity := 5; p := AdjustForm.BackdropPanel;
  try
    MainCp.backdrop := DefaultBackdrop; MainCp.background[0] := 255; MainCp.background[1] := 255; MainCp.background[2] := 255; for i := 0 to MainCp.NumXForms - 1 do MainCp.xform[i].group := i and 1; MainForm.SetTransparency(False); MainForm.RedrawTimer.Enabled := True; plain := Seen;
    AdjustForm.UpdateDisplay; AdjustForm.Show; AdjustForm.PageControl.ActivePage := AdjustForm.TabSheet1; Pump(100); short := AdjustForm.ClientHeight; AdjustForm.PageControl.ActivePage := AdjustForm.TabSheet8; Pump(150);
    AssertTrue('c''è posto per tutto', AdjustForm.TabSheet8.ClientHeight >= p.Top + p.Height); AssertTrue('#1', p.ClientWidth <= AdjustForm.TabSheet8.ClientWidth + 2); for i := 0 to p.ControlCount - 1 do if p.Controls[i].Visible then AssertTrue(p.Controls[i].Name, (p.Controls[i].Top + p.Controls[i].Height <= p.Height) and (p.Controls[i].Left + p.Controls[i].Width <= p.Width));
    AssertFalse('ampiezza senza luce', p.Sliders[bpLightSize].Enabled); AssertFalse('#3', p.btnReset.Enabled); AssertEquals(Ord(High(TBlendMode)) + 1, p.cbMode.Items.Count); AssertEquals('tutto e i due gruppi', 3, p.cbGroup.Items.Count); AssertFalse('#4', p.chkOwn.Visible);
    undo := MainForm.UndoIndex; p.Sliders[bpShadow].Position := 40; p.Sliders[bpShadow].Position := 60; AssertTrue('flame', Arrives(bpShadow, 60)); AssertEquals('un solo passo', undo + 1, MainForm.UndoIndex); AssertTrue('#5', p.Sliders[bpShadowSize].Enabled);
    with_ := Seen; AssertFalse('la vista principale cambia', SameBitmap(plain, with_)); Photograph(AdjustForm, '-sfondo'); Photograph(MainForm, '-sfondo');
    p.cbMode.ItemIndex := Ord(bmContrast); p.cbMode.OnChange(p.cbMode); AssertTrue('subito', MainCp.backdrop.Mode = bmContrast); AssertTrue('#6', p.Sliders[bpBlend].Enabled and p.Sliders[bpSpeed].Enabled); e := Seen; AssertFalse('#7', SameBitmap(with_, e)); FreeAndNil(e);
    p.cbMode.ItemIndex := Ord(bmScreen); p.cbMode.OnChange(p.cbMode); AssertEquals('sul bianco sparisce', TextByKey('backdrop-vanishes'), p.lblInfo.Caption); p.cbMode.ItemIndex := Ord(bmColor); p.cbMode.OnChange(p.cbMode); AssertTrue('#8', p.btnColor.Visible and p.btnColor.Enabled); AssertFalse('#9', p.Sliders[bpAngle].Visible); p.btnColor.ButtonColor := clRed; AssertTrue('#10', Arrives(bpColor, $FF0000));
    p.cbMode.ItemIndex := Ord(bmGradientTo); p.cbMode.OnChange(p.cbMode); AssertTrue('#11', p.Sliders[bpPosition].Visible); AssertFalse('#12', p.btnColor.Visible);
    for q := Low(q) to High(q) do if (q <> bpColor) and p.Boxes[q].Enabled then begin p.Boxes[q].Text := '7'; AssertTrue('casella ' + BackdropParamNames[q], Arrives(q, IfThen(q = bpSpeed, 700, 7))); end;
    // un gruppo per conto suo
    p.cbGroup.ItemIndex := 2; p.cbGroup.OnChange(p.cbGroup); AssertTrue('#13', p.chkOwn.Visible); AssertFalse('#14', p.chkOwn.Checked); AssertEquals(7, p.Boxes[bpOpacity].Number); p.Sliders[bpOpacity].Position := 150; for i := 1 to 100 do if not MainCp.backdrop.Own[1] then Pump(30); AssertTrue('#15', p.chkOwn.Checked); AssertTrue('#16', MainCp.backdrop.Own[1]); AssertEquals(150, MainCp.backdrop.Rules[1].Params[bpOpacity]); AssertEquals(7, MainCp.backdrop.Params[bpOpacity]); Photograph(AdjustForm, '-sfondo-gruppo');
    p.Sliders[bpShadowSize].Position := 44; AssertTrue('le misure sono di tutti', Arrives(bpShadowSize, 44));
    p.chkOwn.Checked := False; Pump(50); AssertFalse('#17', MainCp.backdrop.Own[1]); p.chkOwn.Checked := True; Pump(50); AssertTrue('#18', MainCp.backdrop.Own[1]);
    p.btnReset.Click; AssertFalse('spento', MainCp.backdrop.Active); p.btnAuto.Click; AssertTrue('automatico', MainCp.backdrop.Active);
    // annulla: la scheda lo segue
    MainForm.Undo; Pump(100); AssertEquals('annulla', MainCp.backdrop.AsText, p.Settings.AsText);
    // si muove mentre la vista si ridisegna: non si perde nulla
    p.cbGroup.ItemIndex := 0; p.cbGroup.OnChange(p.cbGroup); p.Sliders[bpShadow].Position := 20; AssertTrue('#19', Arrives(bpShadow, 20)); p.Sliders[bpShadow].Position := 33; AdjustForm.UpdateDisplay(True); AssertTrue('non si perde', Arrives(bpShadow, 33));
    // senza sfondo si spegne, con un colore torna
    p.chkTransparent.Checked := True; Pump(50); AssertTrue('#20', ShowTransparency and MainForm.tbShowAlpha.Down and AdjustForm.chkTransparent.Checked); AssertEquals(1, PNGTransparency); for q := Low(q) to High(q) do if q <> bpColor then AssertFalse('#21', p.Sliders[q].Enabled); AssertFalse('#22', p.cbMode.Enabled or p.btnAuto.Enabled or p.cbGroup.Enabled or p.btnReset.Enabled); AssertEquals(TextByKey('backdrop-transparent'), p.lblInfo.Caption); Photograph(AdjustForm, '-sfondo-trasparente');
    AssertEquals('il flame le tiene', 33, MainCp.backdrop.Params[bpShadow]); WaitMain; MainForm.tbShowAlpha.Click; if ShowTransparency then begin MainForm.tbShowAlpha.Down := False; MainForm.tbShowAlphaClick(nil); end; Pump(50); AssertFalse('#23', ShowTransparency or AdjustForm.chkTransparent.Checked or p.chkTransparent.Checked); AssertTrue('#24', p.Sliders[bpShadow].Enabled and p.cbMode.Enabled); AssertEquals(33, p.Boxes[bpShadow].Number);
    AdjustForm.PageControl.ActivePage := AdjustForm.TabSheet2; Pump(100); AssertEquals('torna bassa', short, AdjustForm.ClientHeight); AssertTrue('#25', AdjustForm.chkTransparent.Visible and AdjustForm.chkTransparent.Enabled); AdjustForm.chkTransparent.Checked := True; AssertTrue('#26', ShowTransparency); AdjustForm.chkTransparent.Checked := False; AssertFalse('#27', ShowTransparency); Photograph(AdjustForm, '-trasparente'); AssertEquals('', LastError);
  finally defSampleDensity := density; ShowTransparency := keepT; PNGTransparency := keepP; MainForm.tbShowAlpha.Down := keepT; AdjustForm.PageControl.ActivePage := AdjustForm.TabSheet1; AdjustForm.Close; MainCp.Copy(old); old.Free; plain.Free; with_.Free; e.Free; MainForm.RedrawTimer.Enabled := True; WaitMain; end;
end;

function Chosen(w: TNoiseWindow): Boolean;
var t: QWord;
begin t := GetTickCount64; while w.Choosing and (GetTickCount64 - t < 420000) do Pump(50); Result := not w.Choosing; if GetEnvironmentVariable('APO_VERBOSE') <> '' then begin WriteLn(Format('  scelta in %d ms: %s', [GetTickCount64 - t, w.lblAuto.Caption])); Flush(Output); end; Pump(900); end;

function Preview(const n: TNoiseSettings): TNoiseWindow;
var t: QWord;
begin
  Result := TNoiseWindow.Create(Application); Result.Noise := n; MainCp.sample_density := 1; Result.StartPreview(MainCp, 320, 240); Result.Show; t := GetTickCount64;
  repeat Pump(50) until (Result.Ready <> nil) or (GetTickCount64 - t > 20000); Pump(300); TAssert.AssertTrue('anteprima', Result.Ready <> nil);
end;

// gli strati: una tabella a destra, una colonna per ogni casistica
procedure TTestGui.NoiseLayers;
var w: TNoiseWindow; g: TLayerGrid; b: TBitmap; n: TNoiseSettings; l: TNoiseLayer; wrong: string; c: TControl; i: Integer;
begin
  LastError := ''; n := DefaultNoise; n.Method := nmStatistical; w := Preview(n); b := TBitmap.Create;
  try
    g := w.LayerTable; AssertEquals(2, w.Tabs.Tabs.Count); AssertFalse('prima l''immagine', g.Visible); AssertTrue(w.Sliders[npStrength].Visible);
    w.Tabs.TabIndex := 1; w.Tabs.OnChange(w.Tabs); Pump(200); AssertTrue('tabella', g.Visible); AssertFalse('i cursori lasciano il posto', w.Sliders[npStrength].Visible or w.cbMethod.Visible or w.tbDetail.Visible); b.Assign(w.Reduced); AssertEquals(-1, g.Current); g.EditingDone; g.RemoveOne; AssertEquals('vuota, si esce senza errori', 0, w.Noise.LayerCount);
    for i := 0 to w.pnlSide.ControlCount - 1 do if (w.pnlSide.Controls[i] is TButton) and w.pnlSide.Controls[i].Visible and (TButton(w.pnlSide.Controls[i]).Caption = TextByKey('noise-layer-add')) then TButton(w.pnlSide.Controls[i]).Click;
    Pump(900); AssertEquals(1, w.Noise.LayerCount); AssertEquals('30', g.Cells[1, 2]); AssertTrue(Pos('1', w.Tabs.Tabs[1]) > 0);
    AssertTrue('fino a', g.Put(1, llPointsTo, '100')); AssertTrue('metodo', g.Put(1, llMethod, TextByKey('noise-layer-none'))); Pump(900); AssertTrue(w.Noise.Layers[0].Method = nmNone); AssertFalse('immagine', SameBitmap(b, w.Reduced)); AssertFalse('non c''è', g.Put(1, llStrength, '10')); AssertFalse('non è un numero', g.Put(1, llSoft, 'a')); AssertEquals('10', g.Cells[1, 5]);
    AssertTrue(g.Put(1, llMethod, TextByKey('noise-layer-adaptive'))); AssertTrue(g.Put(1, llSpread, '12')); AssertEquals(12, w.Noise.Layers[0].Values[npSpread]); AssertTrue(g.Put(1, llPointsFrom, '100')); AssertEquals('sempre un intervallo', 100, w.Noise.Layers[0].PointsTo); AssertEquals(99, w.Noise.Layers[0].PointsFrom);
    AssertTrue(l.FromText('density=30-60/shapes=0-30/strength=80/points=0', wrong)); n := w.Noise; for i := 1 to 4 do begin n.AddLayer(l); Inc(l.Values[npStrength], 5); end; w.Noise := n; w.Apply; w.SettingsChange(w.cbMethod); Pump(900); AssertEquals(5, w.Noise.LayerCount); AssertEquals(6, g.ColCount); AssertEquals('85', g.Cells[3, 1 + Ord(llStrength)]); Photograph(w, '-strati');
    for i := 0 to w.pnlSide.ControlCount - 1 do begin c := w.pnlSide.Controls[i]; if c.Visible and (c <> g) then AssertFalse('sopra la tabella: ' + c.Name + ' ' + c.ClassName, (c.Top < g.Top + g.Height) and (c.Top + c.Height > g.Top) and (c.Left < g.Left + g.Width) and (c.Left + c.Width > g.Left)); end;
    g.Col := 2; g.RemoveOne; Pump(900); AssertEquals(4, w.Noise.LayerCount); AssertEquals(85, w.Noise.Layers[1].Values[npStrength]);
    w.Tabs.TabIndex := 0; w.Tabs.OnChange(w.Tabs); Pump(200); AssertFalse('di nuovo i cursori', g.Visible); AssertTrue(w.Sliders[npStrength].Visible); AssertTrue(w.btnReset.Enabled); w.btnReset.Click; AssertEquals(0, w.Noise.LayerCount); w.Close; AssertEquals('', LastError);
  finally b.Free; w.Free; end;
end;

// il tasto sceglie da solo; si ferma, e si ferma anche se l'utente fa altro
procedure TTestGui.AutomaticNoise;
var wide, i, k: Integer; w: TNoiseWindow; b: TBitmap; n: TNoiseSettings; c: TControl;
begin
  LastError := ''; w := Preview(DefaultNoise); b := TBitmap.Create;
  try
    AssertTrue('attivo', w.btnAuto.Enabled); AssertEquals(4, w.cbWhere.Items.Count); b.Assign(w.Reduced); w.btnAuto.Click; AssertTrue('in corso', w.Choosing); AssertEquals(TextByKey('noise-auto-stop'), w.btnAuto.Caption); Photograph(w, '-scelta');
    AssertTrue('finisce', Chosen(w)); AssertEquals('', LastError); AssertTrue('scelto: ' + w.lblAuto.Caption, w.Noise.Active); AssertFalse('immagine', SameBitmap(b, w.Reduced)); AssertEquals(TextByKey('noise-auto'), w.btnAuto.Caption); AssertEquals('mostrato', Ord(w.Noise.Method), w.cbMethod.ItemIndex); AssertTrue('reimposta', w.btnReset.Enabled); Photograph(w, '-scelto');
    n := w.Noise; w.btnAuto.Click; Pump(100); w.btnAuto.Click; AssertFalse('fermata', w.Choosing); AssertTrue('resta quella di prima', CompareMem(@n, @w.Noise, SizeOf(n)));
    w.btnAuto.Click; Pump(100); w.cbMethod.ItemIndex := Ord(nmMedian); w.SettingsChange(w.cbMethod); AssertFalse('l''utente ha cambiato idea', w.Choosing); Pump(600); AssertTrue('resta la mediana', w.Noise.Method = nmMedian);
    w.btnAuto.Click; Pump(100); w.cbDensity.Text := '6'; w.QualityChange(nil); Pump(1000); for wide := 1 to 40 do if w.Choosing then Pump(100); AssertFalse('nuovi punti', w.Choosing); w.Close; AssertEquals('', LastError);
  finally FreeAndNil(b); w.Free; end;
  // quanto toglierne lo dice l'utente, prima; tutto quello che trova finisce a destra, senza altri numeri nascosti
  w := Preview(DefaultNoise);
  try
    AssertEquals(TextByKey('noise-auto-idle'), w.lblAuto.Caption); AssertFalse('nessuna intensità', w.tbAmount.Visible); AssertFalse('nessuna zona', w.tbRest.Visible or w.cbPlace.Visible); b := TBitmap.Create; b.Assign(w.Reduced); n := w.Noise;
    // le richieste da sole non cambiano nulla
    w.cbGoal.Text := '55'; w.GoalChange(w.cbGoal); w.cbWhere.ItemIndex := 1; w.WhereChange(w.cbWhere); w.cbKeep.ItemIndex := 1; w.WhereChange(w.cbKeep); Pump(700); AssertTrue('ferma', SameBitmap(b, w.Reduced) and CompareMem(@n, @w.Noise, SizeOf(n)) and not w.Waits); AssertEquals(55, NoiseGoal); FreeAndNil(b);
    w.btnAuto.Click; AssertFalse('serve un algoritmo', w.Choosing); AssertEquals(TextByKey('noise-auto-method'), w.lblAuto.Caption); w.cbWhere.ItemIndex := 0; w.WhereChange(w.cbWhere); w.cbKeep.ItemIndex := 0; w.WhereChange(w.cbKeep);
    w.btnAuto.Click; AssertTrue('finisce con un obiettivo', Chosen(w)); AssertTrue('ha un algoritmo', w.Noise.Method <> nmNone); AssertEquals(100, w.Noise.Amount); AssertTrue(w.lblAuto.Caption, (Pos(w.cbMethod.Text, w.lblAuto.Caption) = 1) and (Pos('%', w.lblAuto.Caption) > 0)); Photograph(w, '-obiettivo');
    w.cbGoal.ItemIndex := 0; w.GoalChange(w.cbGoal); AssertEquals(0, NoiseGoal); w.cbMethod.ItemIndex := Ord(nmMedian); w.SettingsChange(w.cbMethod); Pump(600); w.cbKeep.ItemIndex := 1; w.WhereChange(w.cbKeep); w.btnAuto.Click; AssertTrue('ricomincia', w.Choosing); AssertEquals(TextByKey('noise-auto-stop'), w.btnAuto.Caption); AssertTrue('finisce con lo stesso algoritmo', Chosen(w)); AssertEquals('', LastError);
    AssertTrue('lo stesso algoritmo', w.Noise.Method = nmMedian); AssertEquals(Ord(nmMedian), w.cbMethod.ItemIndex); AssertEquals('nel cursore', w.Noise.Params[npRadius], w.Sliders[npRadius].Position); Photograph(w, '-stesso-algoritmo');
    // impostazioni di prima, con un'intensità: si vede, e reimpostando sparisce
    n := w.Noise; n.Amount := 60; w.Noise := n; w.btnReset.Click; AssertEquals(100, w.Noise.Amount); AssertFalse(w.tbAmount.Visible);
    // stretta: i tasti vanno sotto e restano interi; larga: di nuovo in fila
    AssertTrue('in fila', w.btnAuto.Top < w.cbWhere.Top + 2 * w.cbWhere.Height); wide := w.Width; w.Width := w.Constraints.MinWidth; Pump(200); for c in TArray<TControl>.Create(w.lblWhere, w.cbWhere, w.lblGoal, w.cbGoal, w.lblKeep, w.cbKeep, w.btnAuto, w.lblAuto) do AssertTrue('dentro: ' + c.Name, (c.Left >= 0) and (c.Left + c.Width <= w.pnlWhere.ClientWidth) and (c.Top + c.Height <= w.pnlWhere.ClientHeight)); AssertTrue('il messaggio sotto', w.lblAuto.Top >= w.btnAuto.Top + w.btnAuto.Height); Photograph(w, '-stretta');
    w.Width := wide + 500; Pump(200); AssertTrue('tutto in una fila', Abs(w.btnAuto.Top + w.btnAuto.Height div 2 - w.cbWhere.Top - w.cbWhere.Height div 2) <= 2); Photograph(w, '-larga'); w.Close;
  finally b.Free; w.Free; NoiseGoal := 0; end;
  // tutte le righe insieme: stanno sopra quello che c'è sotto, una sotto l'altra
  n := DefaultNoise; n.Method := nmAdaptiveNonLocal; n.Space := nsDepth; n.Spots := 5; n.Amount := 90; n.Zone.FromText('10,10,60,60'); w := Preview(n);
  try
    Photograph(w, '-tutte'); wide := 0; for i := 0 to w.pnlSide.ControlCount - 1 do begin c := w.pnlSide.Controls[i]; if c.Visible and (c.Top > w.lblHint.Top) and (c.Top < w.lblDensity.Top) then begin Inc(wide); AssertTrue(c.Name + ' sotto', c.Top + c.Height <= w.lblDensity.Top + 2);
      for k := 0 to w.pnlSide.ControlCount - 1 do if w.pnlSide.Controls[k].Visible and (w.pnlSide.Controls[k].ClassType = c.ClassType) and (w.pnlSide.Controls[k].Left = c.Left) and (w.pnlSide.Controls[k].Top > c.Top) and (w.pnlSide.Controls[k].Top < w.lblDensity.Top) then AssertTrue(Format('%s una sotto l''altra: %d+%d, %d', [c.ClassName, c.Top, c.Height, w.pnlSide.Controls[k].Top]), c.Top + c.Height <= w.pnlSide.Controls[k].Top + 1); end; end;
    AssertTrue('righe: ' + IntToStr(wide), wide > 40); Photograph(w, '-tutte'); w.Close;
  finally w.Free; end;
  // chiusa mentre sceglie
  w := Preview(DefaultNoise); w.btnAuto.Click; Pump(150); w.Close; w.Free; Pump(200); AssertEquals('', LastError);
end;

// durante il tuning menu', barre e caselle si muovono da soli; fermandolo resta il meglio trovato fin li'
procedure TTestGui.TuningMovesThePanel;
var w: TNoiseWindow; n: TNoiseSettings; b: TBitmap; seen, methods: TStringList; t: QWord; k, told: Integer;

  function Panel: string;
  var p: TNoiseParam;
  begin
    Result := IntToStr(w.cbMethod.ItemIndex); for p := Low(TNoiseParam) to High(TNoiseParam) do if w.Sliders[p].Visible then begin Result := Result + ' ' + IntToStr(w.Sliders[p].Position); AssertEquals('casella', w.Sliders[p].Position, w.BoxOf(w.Sliders[p]).Number); end;
  end;

  // i nomi di quello che la prova cambia hanno un altro colore, e il messaggio li dice
  function Marked: string;
  var i: Integer;
  begin
    Result := ''; for i := 0 to w.pnlSide.ControlCount - 1 do if w.pnlSide.Controls[i].Visible and (w.pnlSide.Controls[i] is TLabel) and (w.pnlSide.Controls[i].Font.Color = w.MarkColor) then Result := Result + TLabel(w.pnlSide.Controls[i]).Caption + ';';
  end;

  function Light(c: TColor): Integer; begin c := ColorToRGB(c); Result := (299 * Red(c) + 587 * Green(c) + 114 * Blue(c)) div 1000; end;

  // finché ha trovato qualcosa e ha fatto altre prove
  procedure Watch(changes: Integer);
  begin
    t := GetTickCount64; seen.Clear; methods.Clear;
    repeat
      Pump(20); if not w.Choosing then break; seen.Add(Panel); methods.Add(IntToStr(w.cbMethod.ItemIndex)); if Pos('→', w.lblAuto.Caption) > 0 then begin Inc(told); AssertTrue(w.lblAuto.Caption + ' / ' + Marked, (Marked <> '') and (Pos(Copy(Marked, 1, Pos(';', Marked) - 1), w.lblAuto.Caption) > 0)); end; AssertTrue('quelle dell''utente non cambiano', CompareMem(@n, @w.Noise, SizeOf(n))); AssertTrue('nemmeno l''immagine', SameBitmap(b, w.Reduced));
    until ((seen.Count >= changes) and w.TuningHasBest) or (GetTickCount64 - t > 120000);
  end;

begin
  LastError := ''; w := Preview(DefaultNoise); b := TBitmap.Create; seen := TStringList.Create; methods := TStringList.Create; seen.Sorted := True; seen.Duplicates := dupIgnore; methods.Sorted := True; methods.Duplicates := dupIgnore;
  try
    b.Assign(w.Reduced); n := w.Noise; AssertTrue('si legge', Abs(Light(w.MarkColor) - Light(clBtnFace)) > 90); told := 0; w.btnAuto.Click; Watch(9); AssertTrue('dice che cosa cambia', told > 0); AssertTrue('lavora ancora', w.Choosing); AssertTrue('barre: ' + IntToStr(seen.Count), seen.Count >= 9); AssertTrue('menù: ' + methods.CommaText, methods.Count >= 4); AssertTrue(w.lblAuto.Caption, Pos('%', w.lblAuto.Caption) > 0); Photograph(w, '-dal-vivo');
    // il confronto e lo zoom non lo fermano
    w.chkCompare.Checked := not w.chkCompare.Checked; w.cbZoom.ItemIndex := 1; w.ZoomChange(nil); Pump(50); AssertTrue('continua', w.Choosing);
    w.btnAuto.Click; AssertFalse('fermato', w.Choosing); AssertTrue('ha dei valori', w.Noise.Method <> nmNone); AssertEquals(Ord(w.Noise.Method), w.cbMethod.ItemIndex); for k := Ord(Low(TNoiseParam)) to Ord(High(TNoiseParam)) do if w.Noise.Has(TNoiseParam(k)) then AssertEquals('barra ' + IntToStr(k), w.Noise.Params[TNoiseParam(k)], w.Sliders[TNoiseParam(k)].Position);
    Pump(900); AssertFalse('immagine', SameBitmap(b, w.Reduced)); AssertTrue(w.lblAuto.Caption, (Pos(w.cbMethod.Text, w.lblAuto.Caption) = 1) and (Pos('%', w.lblAuto.Caption) > 0)); AssertEquals(TextByKey('noise-auto'), w.btnAuto.Caption); Photograph(w, '-fermato'); AssertEquals('niente di segnato', '', Marked);
    // l'utente sposta una barra mentre cerca: si ferma, e il resto e' quello trovato
    w.btnReset.Click; Pump(700); w.cbMethod.ItemIndex := 0; w.SettingsChange(w.cbMethod); Pump(700); b.Assign(w.Reduced); n := w.Noise; w.btnAuto.Click; Watch(4); w.tbSpeckles.Position := 33; AssertFalse('ferma', w.Choosing); AssertEquals(33, w.Noise.Speckles); AssertTrue('col resto', w.Noise.Method <> nmNone); AssertEquals(Ord(w.Noise.Method), w.cbMethod.ItemIndex); Pump(700);
    // cambia la richiesta: quello che c'era torna nel pannello
    n := w.Noise; b.Assign(w.Reduced); w.btnAuto.Click; Watch(3); w.cbGoal.Text := '40'; w.GoalChange(w.cbGoal); AssertFalse(w.Choosing); AssertTrue('come prima', CompareMem(@n, @w.Noise, SizeOf(n))); AssertEquals(Ord(n.Method), w.cbMethod.ItemIndex); AssertEquals(33, w.tbSpeckles.Position); w.cbGoal.ItemIndex := 0; w.GoalChange(w.cbGoal);
    // OK mentre cerca: vale quello che si vede; Annulla no
    w.btnReset.Click; w.cbMethod.ItemIndex := 0; w.SettingsChange(w.cbMethod); Pump(700); b.Assign(w.Reduced); n := w.Noise; w.btnAuto.Click; Watch(3); w.ModalResult := mrOK; AssertTrue(w.CloseQuery); AssertFalse(w.Choosing); AssertTrue('confermato', w.Noise.Method <> nmNone); AssertEquals('', LastError);
  finally NoiseGoal := 0; seen.Free; methods.Free; b.Free; w.Free; end;
end;

// una zona disegnata: il rumore si toglie solo li'
procedure TTestGui.ZoneWithTheMouse;
var w: TNoiseWindow; n: TNoiseSettings; o, r: TScanBuffer; b: TBitmap; x, y, inside, outside: Integer;
begin
  LastError := ''; n := DefaultNoise; n.Method := nmAdaptive; w := Preview(n); o := nil; r := nil; b := TBitmap.Create;
  try
    b.Assign(w.Reduced); w.cbWhere.ItemIndex := 3; w.WhereChange(w.cbWhere); AssertEquals(TextByKey('noise-auto-draw'), w.lblAuto.Caption); w.btnAuto.Click; AssertFalse('prima la zona', w.Choosing);
    w.chkCompare.Checked := False; w.cbZoom.ItemIndex := 2; w.ZoomChange(nil); w.ViewMouseDown(w.View, mbLeft, [ssLeft], w.View.Width div 2, 10); w.ViewMouseMove(w.View, [ssLeft], w.View.Width - 20, 100); w.ViewMouseMove(w.View, [ssLeft], w.View.Width - 1, w.View.Height - 1); w.ViewMouseUp(w.View, mbLeft, [], w.View.Width - 1, w.View.Height - 1);
    // disegnata: serve al tuning, e l'immagine non cambia; a destra si sceglie di usarla
    Pump(700); AssertFalse('zona solo per il tuning', w.Noise.Zone.Used or w.Waits); AssertTrue('passo 1', SameBitmap(b, w.Reduced)); AssertTrue('passo 2', w.cbPlace.Visible); AssertFalse('passo 3', w.tbRest.Visible); w.cbPlace.ItemIndex := 1; w.SettingsChange(w.cbPlace); Pump(700); AssertTrue('zona', w.Noise.Zone.Used); AssertEquals(5000, w.Noise.Zone.Left, 40); AssertFalse('cambiata', SameBitmap(b, w.Reduced)); Photograph(w, '-zona'); AssertTrue('passo 4', Pos(TextByKey('noise-summary-zone'), NoiseSummary(w.Noise)) > 0);
    o := TScanBuffer.CreateFrom(w.Original); r := TScanBuffer.CreateFrom(w.Reduced); inside := 0; outside := 0;
    for y := 0 to o.Height - 1 do for x := 0 to o.Width * 3 - 1 do if PByte(o[y])[x] <> PByte(r[y])[x] then if x < (o.Width div 2 - 12) * 3 then Inc(outside) else Inc(inside);
    AssertEquals('fuori', 0, outside); AssertTrue('dentro', inside > 100);
    AssertTrue('quanto fuori', w.tbRest.Visible); w.tbRest.Position := 50; Pump(700); AssertEquals(50, w.Noise.Rest); FreeAndNil(r); r := TScanBuffer.CreateFrom(w.Reduced); outside := 0; for y := 0 to o.Height - 1 do for x := 0 to (o.Width div 2 - 12) * 3 - 1 do if PByte(o[y])[x] <> PByte(r[y])[x] then Inc(outside); AssertTrue('adesso anche fuori', outside > 50);
    // un clic non la cancella; la linea del confronto si sposta ancora
    w.ViewMouseDown(w.View, mbLeft, [ssLeft], 30, 30); w.ViewMouseUp(w.View, mbLeft, [], 31, 30); AssertEquals(5000, w.Noise.Zone.Left, 40);
    w.btnAuto.Click; AssertTrue('passo 5', w.Choosing); AssertTrue('passo 6', Chosen(w)); if w.Tabs.TabIndex <> 0 then begin w.Tabs.TabIndex := 0; w.Tabs.OnChange(w.Tabs); end; AssertEquals('la zona resta', 5000, w.Noise.Zone.Left, 40); AssertTrue('fuori lo trova lui', (w.Noise.Rest <= 75) and (w.tbRest.Position = w.Noise.Rest)); AssertEquals(100, w.Noise.Amount); AssertEquals(1, w.cbPlace.ItemIndex);
    // la lista in alto non tocca l'immagine
    b.Assign(w.Reduced); n := w.Noise; w.cbWhere.ItemIndex := 0; w.WhereChange(w.cbWhere); Pump(700); AssertTrue('passo 7', SameBitmap(b, w.Reduced) and CompareMem(@n, @w.Noise, SizeOf(n)) and not w.Waits);
    // la zona in uso, ridisegnata, aspetta «Applica»
    w.ViewMouseDown(w.View, mbLeft, [ssLeft], 4, 4); w.ViewMouseMove(w.View, [ssLeft], 100, 100); w.ViewMouseUp(w.View, mbLeft, [], w.View.Width div 3, w.View.Height - 1); Pump(700); AssertTrue('aspetta', w.Waits and w.btnApply.Visible); AssertTrue('ferma', SameBitmap(b, w.Reduced)); AssertEquals(TextByKey('noise-where-waits'), w.lblAuto.Caption); Photograph(w, '-attesa'); w.btnApply.Click; AssertFalse('applicata', w.Waits or w.btnApply.Visible); AssertFalse('passo 8', SameBitmap(b, w.Reduced)); AssertEquals(TextByKey('noise-auto-idle'), w.lblAuto.Caption);
    // tuning su tutta l'immagine: la zona non si usa più, ma resta disegnata
    w.btnAuto.Click; AssertTrue('passo 9', Chosen(w)); if w.Tabs.TabIndex <> 0 then begin w.Tabs.TabIndex := 0; w.Tabs.OnChange(w.Tabs); end; AssertFalse('passo 10', w.Noise.Zone.Used); AssertEquals(0, w.cbPlace.ItemIndex); AssertTrue('passo 11', w.cbPlace.Visible); w.cbPlace.ItemIndex := 1; w.SettingsChange(w.cbPlace); AssertTrue('torna quella disegnata', w.Noise.Zone.Used); w.btnReset.Click; AssertFalse('passo 12', w.Noise.Zone.Used); AssertEquals('', LastError);
  finally o.Free; r.Free; b.Free; w.Free; end;
end;

// scorsa in fondo e poi «Adatta»: l'immagine sta tutta nella finestra, al centro; e lo zoom tiene il punto che si guarda
procedure TTestGui.ZoomFromAScrolledPicture;
var w: TNoiseWindow; k, times: Integer; x: Double;

  function Middle: Double;
  begin Result := (w.Scroll.HorzScrollBar.Position + w.Scroll.ClientWidth / 2 - w.View.Left) / w.View.Width; end;

  procedure Fits;
  begin
    AssertTrue(Format('dentro: %d,%d %dx%d in %dx%d', [w.View.Left, w.View.Top, w.View.Width, w.View.Height, w.Scroll.ClientWidth, w.Scroll.ClientHeight]), (w.View.Left >= 0) and (w.View.Top >= 0) and (w.View.Left + w.View.Width <= w.Scroll.ClientWidth) and (w.View.Top + w.View.Height <= w.Scroll.ClientHeight));
    AssertTrue('quanto può', (w.View.Width >= w.Scroll.Width - 8) or (w.View.Height >= w.Scroll.Height - 8)); AssertEquals('al centro', w.Scroll.ClientWidth - w.View.Width - w.View.Left, w.View.Left, 1); AssertEquals(w.Scroll.ClientHeight - w.View.Height - w.View.Top, w.View.Top, 1);
    AssertEquals(0, w.Scroll.HorzScrollBar.Position); AssertEquals(0, w.Scroll.VertScrollBar.Position);
  end;

begin
  LastError := ''; w := Preview(DefaultNoise);
  try
    for times := 1 to 2 do for k := 2 to 3 do begin
      w.cbZoom.ItemIndex := k; w.ZoomChange(nil); Pump(60); w.Scroll.HorzScrollBar.Position := 30000; w.Scroll.VertScrollBar.Position := 30000; Pump(60); AssertTrue('si scorre', (w.Scroll.VertScrollBar.Position > 0) or (w.View.Height <= w.Scroll.ClientHeight)); if k = 3 then AssertTrue(w.Scroll.HorzScrollBar.Position > 0);
      w.cbZoom.ItemIndex := 0; w.ZoomChange(nil); Pump(60); Photograph(w, '-adatta'); Fits; w.Width := w.Width + 40; Pump(100); Fits;
    end;
    w.cbZoom.ItemIndex := 3; w.ZoomChange(nil); Pump(60); w.Scroll.HorzScrollBar.Position := 200; Pump(60); x := Middle; w.cbZoom.ItemIndex := 0; w.ZoomChange(nil); Pump(60); w.cbZoom.ItemIndex := 3; w.ZoomChange(nil); Pump(60); AssertEquals(Format('dal centro: %d su %d', [w.Scroll.HorzScrollBar.Position, w.Scroll.HorzScrollBar.Range]), 0.5, Middle, 0.02);
    w.Scroll.HorzScrollBar.Position := 200; Pump(60); x := Middle; w.cbZoom.ItemIndex := 2; w.ZoomChange(nil); Pump(60); if w.View.Width > w.Scroll.ClientWidth + 100 then AssertEquals('lo stesso punto', EnsureRange(x, w.Scroll.ClientWidth / 2 / w.View.Width, 1 - w.Scroll.ClientWidth / 2 / w.View.Width), Middle, 0.02); AssertEquals('', LastError);
  finally w.Free; end;
end;

procedure TTestGui.NoiseAfterTheRender;
var r: TBaseRenderer; w: TNoiseWindow; n: TNoiseSettings;
begin
  r := TRenderWorkerST.Create; w := nil;
  try
    r.KeepBuckets := True; r.ReserveMargin := MAX_NOISE_MARGIN; r.KeepDepths := True; MainCp.sample_density := 5; r.SetCP(MainCp); r.Render;
    n := DefaultNoise; n.Method := nmNonLocal; w := TNoiseWindow.Create(Application); w.Noise := n; w.UseRenderer(r, MainCp); w.Show; Pump(1500);
    AssertFalse('riduzione non applicata', SameBitmap(w.Original, w.Reduced));
    AssertEquals(LastError, '', LastError);
  finally w.Free; r.Free; end;
end;

// tutte le opzioni del rumore anche dopo il rendering, nella finestra di ritocco, e nel file salvato
procedure TTestGui.NoiseInTheRetouchWindow;
var r: TBaseRenderer; v: TNoiseWindow; first, seen: TBitmap; f: string; k: Integer; n: TNoiseSettings; pic: TPicture;
begin
  r := TRenderWorkerST.Create; first := TBitmap.Create; seen := TBitmap.Create; pic := TPicture.Create; LastError := ''; f := GetTempDir + 'ritocco.png'; DeleteFile(f);
  try
    r.KeepBuckets := True; r.KeepDepths := True; r.ReserveMargin := MAX_NOISE_MARGIN; MainCp.sample_density := 5; r.SetCP(MainCp); r.Render;
    frmPostProcess.SetRenderer(r); frmPostProcess.SetControlPoint(MainCp); frmPostProcess.SetImageName(f); frmPostProcess.Show; Pump(400); v := frmPostProcess.View;
    AssertTrue('opzioni in vista', v.pnlSide.IsVisible and v.cbMethod.IsVisible and v.cbMethod.IsEnabled); AssertFalse(v.btnOK.IsVisible); first.Assign(v.Reduced); AssertTrue('immagine', first.Width > 0);
    v.cbMethod.ItemIndex := Ord(nmNonLocal); v.SettingsChange(v.cbMethod); Pump(1500); AssertEquals('', LastError); AssertFalse('rumore non ridotto', SameBitmap(first, v.Reduced)); seen.Assign(v.Reduced);
    v.chkCompare.Checked := True; Pump(500); AssertTrue('originale', SameBitmap(first, v.Original)); AssertTrue('il risultato resta', SameBitmap(seen, v.Reduced)); Photograph(frmPostProcess, '-rumore');
    // nel file c'è l'immagine ridotta, anche se si stava confrontando con l'originale
    frmPostProcess.btnSave.Click; pic.LoadFromFile(f); first.Assign(pic.Bitmap); AssertTrue('nel file', SameBitmap(first, seen));
    v.chkCompare.Checked := False; frmPostProcess.txtGamma.Text := FloatToStr(6); frmPostProcess.btnApply.Click; AssertFalse('gamma', SameBitmap(seen, v.Reduced)); n := r.Noise; AssertTrue('il rumore resta', n.Method = nmNonLocal);
    // salvato prima che il cursore si fermi
    v.tbDetail.Position := 90; frmPostProcess.btnSave.Click; n := r.Noise; AssertEquals(90, n.Detail);
    for k := 0 to 3 do begin v.cbZoom.ItemIndex := k; v.ZoomChange(nil); Pump(30); AssertTrue(v.View.Width > 0); end;
    frmPostProcess.Close; Pump(300); AssertTrue(v.Ready = nil); frmPostProcess.Show; Pump(200); frmPostProcess.Close; AssertEquals('', LastError);
  finally first.Free; seen.Free; pic.Free; end;
end;

procedure WaitFor(w: TReactionWindow);
var t: QWord;
begin
  t := GetTickCount64; repeat Pump(50) until (w.Ready <> nil) or (GetTickCount64 - t > 20000);
  TAssert.AssertTrue('anteprima non calcolata', w.Ready <> nil); Pump(300);
end;

procedure TTestGui.ReactionWindow;
var w: TReactionWindow; t: QWord; b: TBitmap; m: Integer; f: TStringList; cp: TControlPoint; p: TReactionParam;
begin
  f := TStringList.Create; f.LoadFromFile(ExtractFilePath(GetEnvironmentVariable('APO_FLAME')) + 'gruppi.flame');
  cp := ParseFlame(Copy(f.Text, Pos('<flame ', f.Text), Pos('</flame>', f.Text) + 8 - Pos('<flame ', f.Text))); f.Free;
  w := TReactionWindow.Create(Application); b := TBitmap.Create; LastError := '';
  try
    AssertTrue(cp.HasReactions); cp.reactions := DefaultReactions; w.StartPreview(cp, 320, 320); w.Show; WaitFor(w);
    AssertTrue('senza reazioni resta l''originale', SameBitmap(w.Original, w.Changed));
    AssertEquals(2, w.lbTransforms.Items.Count); AssertEquals(2, w.lbGroups.Items.Count); AssertEquals(21, w.cbMode.Items.Count); AssertEquals('il piu'' alto', 1, w.Group); AssertEquals(0, w.cbMode.ItemIndex);
    for m := 1 to w.cbMode.Items.Count - 1 do begin
      b.Assign(w.Changed); w.cbMode.ItemIndex := m; w.SettingsChange(w.cbMode); Pump(260); t := GetTickCount64; while SameBitmap(b, w.Changed) and (GetTickCount64 - t < 5000) do Pump(50);
      AssertFalse(w.cbMode.Items[m] + ': l''anteprima non cambia', SameBitmap(b, w.Changed)); AssertFalse('descrizione', w.lblHint.Caption = '');
      // le righe dei parametri non coprono il resto della finestra
      for p := Low(p) to High(p) do if w.Sliders[p].Visible then AssertTrue(w.cbMode.Items[m], w.Sliders[p].BoundsRect.Bottom <= w.chkCompare.Top);
      if w.Strip.Visible then AssertTrue(w.cbMode.Items[m], w.Strip.BoundsRect.Bottom <= w.chkCompare.Top);
      if TReactionMode(m) in [rmGradientTo, rmGradientColor, rmGradientAround] then Photograph(w, '-' + ReactionModeNames[TReactionMode(m)]);
    end;
    // la striscia sceglie la posizione, l'immagine il punto
    w.cbMode.ItemIndex := Ord(rmGradientTo); w.SettingsChange(w.cbMode); w.StripMouseDown(w.Strip, mbLeft, [ssLeft], w.Strip.Width div 4, 5); Pump(300);
    AssertEquals(250, w.Flame.reactions.Groups[1].Params[rpPosition], 6); w.btnReset.Click; AssertEquals(800, w.Flame.reactions.Groups[1].Params[rpPosition]); AssertFalse(w.btnReset.Enabled);
    w.Sliders[rpSpeed].Position := 100; Pump(200); AssertEquals(10000, w.Flame.reactions.Groups[1].Params[rpSpeed]);
    w.cbMode.ItemIndex := Ord(rmGradientAround); w.SettingsChange(w.cbMode); w.chkCompare.Checked := False; w.ViewMouseDown(w.View, mbLeft, [ssLeft], 0, 0); Pump(200);
    AssertEquals(0, w.Flame.reactions.Groups[1].Params[rpCenterX], 2);
    // ordine: il gruppo che scende diventa la base
    w.btnDown.Click; AssertEquals(1, w.Flame.reactions.Order[0]); AssertFalse(w.cbMode.Enabled); AssertFalse(w.Sliders[rpStrength].Visible); AssertFalse(w.btnDown.Enabled); w.btnUp.Click; AssertEquals(0, w.Flame.reactions.Order[0]); AssertTrue(w.cbMode.Enabled);
    // tutto in un gruppo: si ricalcola e lo si dice
    w.lbTransforms.ItemIndex := 1; w.lbTransformsClick(nil); w.cbGroup.ItemIndex := 0; w.cbGroupChange(nil); Pump(600); WaitFor(w);
    AssertFalse(w.Flame.HasReactions); AssertEquals(TextByKey('reaction-onegroup'), w.lblInfo.Caption); AssertEquals(1, w.lbGroups.Items.Count);
    // con un gruppo solo si puo' farlo reagire con se stesso
    AssertTrue(w.chkInside.Enabled); AssertFalse(w.cbMode.Enabled); w.chkInside.Checked := True; Pump(600); WaitFor(w); AssertTrue(w.cbMode.Enabled); AssertFalse(w.lblInfo.Caption = TextByKey('reaction-onegroup'));
    w.cbMode.ItemIndex := Ord(rmAdd); w.SettingsChange(w.cbMode); Pump(400); AssertTrue(w.Flame.HasReactions); AssertFalse('con se stesso', SameBitmap(w.Original, w.Changed)); AssertEquals('A:add:inside', Copy(w.Flame.reactions.AsText, 1, 12)); Photograph(w, '-inside');
    w.cbMode.ItemIndex := 0; w.SettingsChange(w.cbMode); w.chkInside.Checked := False; Pump(600); WaitFor(w); AssertTrue('spento e'' come prima', SameBitmap(w.Original, w.Changed)); AssertFalse(w.cbMode.Enabled);
    w.cbGroup.ItemIndex := 3; w.cbGroupChange(nil); w.cbMode.ItemIndex := Ord(rmScreen); w.SettingsChange(w.cbMode); Pump(600); WaitFor(w); AssertEquals('A/B:gradient-around:x=0:y=0/C/D:screen', w.Flame.reactions.AsText);
    AssertFalse(SameBitmap(w.Original, w.Changed)); AssertEquals(LastError, '', LastError);
  finally b.Free; w.Free; end;
  // chiusa durante il calcolo
  w := TReactionWindow.Create(Application); cp.sample_density := 5000; w.StartPreview(cp, 600, 600); w.Show; Pump(150); w.Close; w.Free; cp.Free;
end;

procedure TTestGui.GroupInTheEditor;
var n: Integer;
begin
  LastError := ''; EditForm.Show; Pump(200); EditForm.SelectedTriangle := 0; EditForm.UpdateDisplay; Pump(100);
  AssertEquals(8, EditForm.cbGroup.Items.Count); AssertTrue(EditForm.cbGroup.Enabled); AssertEquals(0, EditForm.cbGroup.ItemIndex); n := MainForm.UndoIndex;
  EditForm.cbGroup.ItemIndex := 2; EditForm.cbGroupChange(nil); AssertEquals(2, MainCp.xform[0].group); AssertEquals('annullabile', n + 1, MainForm.UndoIndex);
  EditForm.PageControl.ActivePage := EditForm.tabColors; Pump(200); Photograph(EditForm, '-colors');
  MainForm.Undo; Pump(100); AssertEquals('annulla', 0, MainCp.xform[0].group); AssertEquals(LastError, '', LastError); EditForm.Close;
end;

// i colori di tutto il gruppo dalla scheda «Colori»: gli altri gruppi non cambiano, ogni gesto si annulla con un passo
procedure TTestGui.ColorsOfAGroup;
var i, n: Integer; key: Char;
  procedure Put(e: TEdit; k: TKeyPressEvent; const s: string);
  begin e.Text := s; key := #13; k(e, key); Pump(30); end;
  procedure Colors(const want: string);
  var i: Integer; s: string;
  begin s := ''; for i := 0 to 3 do s := s + Format('%.2f ', [MainCp.xform[i].color]); AssertEquals(want, StringReplace(Trim(s), ',', '.', [rfReplaceAll])); end;
begin
  LastError := '';
  while MainCp.NumXForms < 4 do begin EditForm.Show; EditForm.UpdateDisplay; EditForm.mnuAddClick(nil); Pump(50); end;
  for i := 0 to 3 do with MainCp.xform[i] do begin group := Ord(i = 3); color := 0.2 + 0.1 * i; symmetry := 0.1 * i; transOpacity := 1; pluginColor := 1; end;
  EditForm.Show; EditForm.SelectedTriangle := 1; EditForm.UpdateDisplay; EditForm.PageControl.ActivePage := EditForm.tabColors; Pump(200);
  with EditForm do begin
    AssertEquals(0, cbColorsOf.ItemIndex); AssertFalse(txtColorTo.Visible); AssertTrue(txtXFormColor.Text <> ''); Put(txtSymmetry, txtSymmetrKeyPress, '0.5'); AssertEquals('solo una', 0.2, MainCp.xform[2].symmetry, 1e-6); AssertEquals('scritta', 0.5, MainCp.xform[1].symmetry, 1e-6);
    cbColorsOf.ItemIndex := 1; cbColorsOfChange(nil); Pump(100); AssertTrue(txtColorTo.Visible); AssertTrue('una accanto all''altra', txtXFormColor.Left + txtXFormColor.Width <= txtColorTo.Left); AssertEquals('da', 0.2, StrToFloat(txtXFormColor.Text), 1e-6); AssertEquals('a', 0.4, StrToFloat(txtColorTo.Text), 1e-6);
    AssertEquals('valori diversi', '', txtSymmetry.Text); AssertEquals('1', txtOpacity.Text); AssertTrue(GroupBox1.Caption, (Pos('A', GroupBox1.Caption) > 0) and (Pos('3', GroupBox1.Caption) > 0)); Photograph(EditForm, '-gruppo');
    // guardare non cambia nulla
    n := MainForm.UndoIndex; txtSymmetry.OnExit(txtSymmetry); txtOpacity.OnExit(txtOpacity); txtXFormColor.OnExit(txtXFormColor); txtColorTo.OnExit(txtColorTo); AssertEquals('niente da annullare', n, MainForm.UndoIndex); Colors('0.20 0.30 0.40 0.50');
    Put(txtSymmetry, txtSymmetrKeyPress, '0.25'); for i := 0 to 2 do AssertEquals(0.25, MainCp.xform[i].symmetry, 1e-6); AssertEquals('l''altro gruppo', 0.3, MainCp.xform[3].symmetry, 1e-6); AssertEquals(n + 1, MainForm.UndoIndex); AssertEquals('0.25', StringReplace(txtSymmetry.Text, ',', '.', []));
    MainForm.Undo; Pump(100); AssertEquals('annullata', 0.5, MainCp.xform[1].symmetry, 1e-6); AssertEquals(0, MainCp.xform[0].symmetry, 1e-6); AssertEquals('resta sul gruppo', 1, cbColorsOf.ItemIndex);
    Put(txtOpacity, txtOpacityKeyPress, '0.5'); Put(txtDC, txtDCKeyPress, '0'); for i := 0 to 3 do begin AssertEquals(1 - 0.5 * Ord(i < 3), MainCp.xform[i].transOpacity, 1e-6); AssertEquals(Ord(i = 3), MainCp.xform[i].pluginColor, 1e-6); end;
    // i colori: il tratto del gradiente si allarga, si stringe, si annulla in un punto e si riapre
    Put(txtColorTo, txtColorToKeyPress, '0.8'); Colors('0.20 0.50 0.80 0.50'); Put(txtXFormColor, txtXFormColorKeyPress, '0.6'); Colors('0.60 0.70 0.80 0.50'); Put(txtXFormColor, txtXFormColorKeyPress, '0.9'); Colors('0.90 0.90 0.90 0.50');
    Put(txtXFormColor, txtXFormColorKeyPress, '0'); Colors('0.00 0.45 0.90 0.50'); Put(txtColorTo, txtColorToKeyPress, '7'); Colors('0.00 0.50 1.00 0.50'); Put(txtColorTo, txtColorToKeyPress, 'boh'); Colors('0.00 0.50 1.00 0.50');
    // la barra ha mille passi: mostrare un colore con più cifre non lo arrotonda
    Pump(300); for i := 0 to 2 do MainCp.xform[i].color := 0.12345 * (i + 1); UpdateDisplay; Pump(300); AssertEquals('mostrato', 0.12345, cp.xform[0].color, 1e-7); AssertEquals('mostrato', 0.37035, MainCp.xform[2].color, 1e-7); Put(txtXFormColor, txtXFormColorKeyPress, '0.00012'); Pump(300); AssertEquals('scritto', 0.00012, MainCp.xform[0].color, 1e-7);
    Put(txtXFormColor, txtXFormColorKeyPress, '0'); Put(txtColorTo, txtColorToKeyPress, '1'); Colors('0.00 0.50 1.00 0.50'); Pump(300);
    scrlXFormColor.Position := 500; AssertEquals('cursore, subito', 0.5, cp.xform[0].color, 1e-6); Pump(30); AssertEquals('cursore', 0.5, cp.xform[0].color, 1e-6); AssertEquals(0.75, cp.xform[1].color, 1e-6); AssertEquals(1, cp.xform[2].color, 1e-6);
    // doppio clic: spenta e accesa per tutto il gruppo
    pnlOpacity.OnDblClick(pnlOpacity); for i := 0 to 2 do AssertEquals(1, MainCp.xform[i].transOpacity, 1e-6); pnlOpacity.OnDblClick(pnlOpacity); for i := 0 to 3 do AssertEquals(Ord(i = 3), MainCp.xform[i].transOpacity, 1e-6); pnlOpacity.OnDblClick(pnlOpacity);
    // un gruppo di una sola trasformazione, e la finale che non ne ha
    SelectedTriangle := 3; UpdateDisplay; Pump(50); AssertFalse('una sola', txtColorTo.Visible); Put(txtXFormColor, txtXFormColorKeyPress, '0.1'); AssertEquals(0.1, MainCp.xform[3].color, 1e-6);
    cbColorsOf.ItemIndex := 0; cbColorsOfChange(nil); AssertEquals(TextByKey('editor-tab-color-transformcolor'), GroupBox1.Caption); AssertEquals('', LastError); Close;
  end;
end;

function LightOf(b: TBitmap): Double;
var i: TLazIntfImage; x, y: Integer; c: TFPColor;
begin
  Result := 0; i := b.CreateIntfImage; try for y := 0 to i.Height - 1 do for x := 0 to i.Width - 1 do begin c := i.Colors[x, y]; Result := Result + c.Red + c.Green + c.Blue; end; finally i.Free; end;
end;

// gamma, luminosità e gli altri: casella e cursore, si vede subito, e la casella va oltre il cursore
// nel ritocco la zona aspetta l'utente: i toni non la applicano, «Applica», i cursori del rumore e «Salva» sì
procedure TTestGui.PlaceWaitsInTheRetouch;
var w: TfrmPostProcess; v: TNoiseWindow; r: TBaseRenderer; f: string; b: TBitmap; pic: TPicture; n: TNoiseSettings;

  procedure Draw(x1, y1, x2, y2: Integer);
  begin
    v.ViewMouseDown(v.View, mbLeft, [ssLeft], x1, y1); v.ViewMouseMove(v.View, [ssLeft], x2, y2); v.ViewMouseUp(v.View, mbLeft, [], x2, y2);
  end;

begin
  LastError := ''; f := GetTempDir + 'attesa-' + IntToStr(GetProcessID) + '.png'; w := frmPostProcess; v := w.View; b := TBitmap.Create; pic := TPicture.Create; MainCp.sample_density := 5; MainCp.AdjustScale(200, 150);
  try
    n := DefaultNoise; n.Method := nmAdaptive; r := TRenderWorkerST.Create; r.SetCP(MainCp); r.KeepBuckets := True; r.KeepDepths := True; r.Noise := n; r.Render; w.SetRenderer(r); w.SetControlPoint(MainCp); w.SetImageName(f); w.Show; Pump(500);
    AssertTrue('con il rumore ridotto', v.Noise.Method = nmAdaptive); b.Assign(v.Reduced);
    v.cbWhere.ItemIndex := 3; v.WhereChange(v.cbWhere); Draw(20, 20, v.View.Width div 2, v.View.Height div 2); Pump(700); AssertFalse('solo per il tuning', v.Waits or v.Noise.Zone.Used); AssertTrue('ferma', SameBitmap(b, v.Reduced)); v.cbPlace.ItemIndex := 1; v.SettingsChange(v.cbPlace); Pump(700); AssertTrue(v.Ready.Noise.Zone.Used); AssertFalse('in uso', SameBitmap(b, v.Reduced)); b.Assign(v.Reduced); n := v.Noise;
    Draw(5, 5, v.View.Width div 3, v.View.Height div 3); Pump(700); AssertTrue('aspetta', v.Waits); AssertTrue('ferma', SameBitmap(b, v.Reduced)); AssertEquals(n.Zone.Text, v.Ready.Noise.Zone.Text); Photograph(w, '-attesa');
    w.Sliders[rtGamma].Position := w.Sliders[rtGamma].Position + 700; Pump(900); AssertFalse('i toni si vedono', SameBitmap(b, v.Reduced)); AssertTrue('ma la zona aspetta', v.Waits and (v.Ready.Noise.Zone.Text = n.Zone.Text)); b.Assign(v.Reduced);
    v.btnApply.Click; AssertTrue('applicata', (v.Ready.Noise.Zone.Text <> n.Zone.Text) and v.Ready.Noise.Zone.Used and not v.Waits); AssertFalse(SameBitmap(b, v.Reduced));
    Draw(8, 8, v.View.Width div 2, v.View.Height div 2); AssertTrue(v.Waits); w.btnApply.Click; AssertFalse('anche il tasto dei toni', v.Waits); AssertEquals(v.Noise.Zone.Text, v.Ready.Noise.Zone.Text);
    Draw(12, 12, v.View.Width div 2, v.View.Height div 2); AssertTrue(v.Waits); v.tbDetail.Position := 5; AssertFalse('il cursore', v.Waits); Pump(700); AssertEquals(v.Noise.Zone.Text, v.Ready.Noise.Zone.Text);
    Draw(16, 16, v.View.Width div 2, v.View.Height div 2); AssertTrue(v.Waits); w.btnSave.Click; AssertFalse('salva quello che è scelto', v.Waits); AssertEquals(v.Noise.Zone.Text, v.Ready.Noise.Zone.Text); pic.LoadFromFile(f); AssertTrue('nel file', SameBitmap(pic.Bitmap, v.Reduced));
    // senza algoritmo non c'è niente da aspettare
    v.cbMethod.ItemIndex := 0; v.SettingsChange(v.cbMethod); Pump(700); Draw(5, 5, v.View.Width div 2, v.View.Height div 2); AssertFalse(v.Waits); w.Close; AssertEquals('', LastError);
  finally b.Free; pic.Free; DeleteFile(f); end;
end;

procedure TTestGui.RetouchWithSliders;
var w: TfrmPostProcess; r: TBaseRenderer; q: TRetouch; f: string; b, o: TBitmap; pic: TPicture; k: Integer; before: Double;
begin
  LastError := ''; f := GetTempDir + 'cursori-' + IntToStr(GetProcessID) + '.png'; w := frmPostProcess; b := TBitmap.Create; o := TBitmap.Create; pic := TPicture.Create; before := MainCp.gamma; MainCp.sample_density := 5; MainCp.AdjustScale(200, 150); MainCp.gamma := 4.1234567;
  try
    r := TRenderWorkerST.Create; r.SetCP(MainCp); r.KeepBuckets := True; r.KeepDepths := True; r.Render; w.SetRenderer(r); w.SetControlPoint(MainCp); w.SetImageName(f); w.Show; Pump(400); o.Assign(w.View.Reduced); Photograph(w, '-cursori');
    AssertEquals('solo i decimali che servono', '4.123', StringReplace(w.txtGamma.Text, ',', '.', []));
    for q := Low(TRetouch) to High(TRetouch) do begin
      AssertTrue('casella a sinistra', w.Boxes[q].Left + w.Boxes[q].Width <= w.Sliders[q].Left); AssertTrue('largo', w.Sliders[q].Width > 60); AssertEquals('insieme', w.Boxes[q].Number, w.Sliders[q].Position);
      b.Assign(w.View.Reduced); w.Sliders[q].Position := w.Sliders[q].Max div 3; AssertEquals(w.Sliders[q].Position, w.Boxes[q].Number); Pump(900); AssertFalse('si vede senza «Applica»: ' + IntToStr(Ord(q)), SameBitmap(b, w.View.Reduced));
      // oltre il cursore, e oltre ogni limite
      w.Boxes[q].SetFocus; w.Boxes[q].Text := IntToStr(w.Sliders[q].Max div 1000 + 1); AssertEquals(w.Sliders[q].Max, w.Sliders[q].Position); AssertEquals(w.Sliders[q].Max + 1000, w.Boxes[q].Number); w.Boxes[q].Text := '99999'; w.btnApply.Click; k := w.Boxes[q].Number; AssertTrue('il limite della casella', (k > w.Sliders[q].Max) and (k < 99999000)); AssertEquals(FloatToStr(k / 1000), w.Boxes[q].Text);
      w.Boxes[q].Text := 'boh'; w.btnApply.Click; AssertEquals('resta', k, w.Boxes[q].Number); AssertEquals('', LastError);
      case q of rtGamma: w.pnlGamma.OnDblClick(w.pnlGamma); rtBrightness: w.pnlBrightness.OnDblClick(w.pnlBrightness); rtContrast: w.pnlContrast.OnDblClick(w.pnlContrast); rtVibrancy: w.pnlVibrancy.OnDblClick(w.pnlVibrancy); else w.pnlFilter.OnDblClick(w.pnlFilter); end;
      w.btnApply.Click; AssertTrue('il doppio clic la rimette, senza arrotondare: ' + IntToStr(Ord(q)), SameBitmap(o, w.View.Reduced));
    end;
    // i valori estremi insieme: nessun errore, e molto chiaro resta chiaro
    for k := 0 to 1 do begin w.txtGamma.Text := IntToStr(k * 100); w.txtBrightness.Text := '10000'; w.txtVibrancy.Text := IntToStr(k * 100); w.btnApply.Click; AssertEquals('', LastError); end;
    w.txtGamma.Text := '4'; w.txtVibrancy.Text := '1'; w.txtBrightness.Text := '10000'; w.txtContrast.Text := '100'; w.btnApply.Click; b.Assign(w.View.Reduced); AssertTrue('non torna scuro', LightOf(b) > LightOf(o));
    // salvata subito, prima che il timer abbia finito
    w.txtBrightness.Text := '2'; w.txtContrast.Text := '1'; w.btnSave.Click; pic.LoadFromFile(f); AssertTrue('nel file', SameBitmap(pic.Bitmap, w.View.Reduced)); AssertFalse(SameBitmap(b, w.View.Reduced)); AssertEquals('il flame no', 4.1234567, MainCp.gamma, 1e-9);
    w.Sliders[rtGamma].Position := 3000; w.Close; Pump(500); AssertEquals('chiusa mentre aspetta', '', LastError);
  finally MainCp.gamma := before; b.Free; o.Free; pic.Free; DeleteFile(f); end;
end;

function RenderEnds(ms: Integer): Boolean;
var t: QWord;
begin t := GetTickCount64; repeat Pump(20) until (RenderForm.Renderer = nil) or (GetTickCount64 - t > QWord(ms)); Result := RenderForm.Renderer = nil; end;

procedure TTestRendering.RenderToFile;
var f: string; t: QWord; p: TPicture;
begin
  f := GetTempDir + 'apotest-' + IntToStr(GetProcessID) + '.png'; DeleteFile(f); LastError := '';
  RenderForm.cp.Copy(MainCp); RenderForm.Filename := f; RenderForm.Show; Pump(100);
  RenderForm.txtFilename.Text := f; RenderForm.cbWidth.Text := '200'; RenderForm.cbHeight.Text := '150';
  RenderForm.txtDensity.Text := '20'; Pump(50);
  RenderForm.PageCtrl.ActivePageIndex := 0; Photograph(RenderForm, '-settings');
  RenderForm.btnRender.Click; t := GetTickCount64;
  repeat Pump(100) until (FileExists(f) and not Assigned(RenderForm.Renderer)) or (GetTickCount64 - t > 20000);
  AssertEquals('', LastError); AssertTrue('file non creato', FileExists(f));
  p := TPicture.Create;
  try p.LoadFromFile(f); AssertEquals(200, p.Width); AssertTrue(p.Height > 0); finally p.Free; DeleteFile(f); end;
  RenderForm.Close;
end;

// nessuna icona vuota, nessuna col vecchio fondo magenta, nessun numero che non esiste
procedure TTestGui.IconsAreDrawn;
var i, j, k, x, y, seen: Integer; f: TCustomForm; c: TComponent; list: TCustomImageList; b: TPortableNetworkGraphic; img: TLazIntfImage;
  procedure Valid(l: TCustomImageList; index: Integer; needed: Boolean = False);
  begin
    if (l = nil) or (index < 0) then begin AssertFalse(f.Name + '.' + c.Name + ': senza icona', needed); exit; end;
    AssertTrue(f.Name + '.' + c.Name + ': icona ' + IntToStr(index), index < l.Count);
  end;
begin
  for k := 0 to 2 do begin
    case k of 0: list := MainForm.Buttons; 1: list := EditForm.EditorTB; else list := AppIcons; end;
    AssertTrue(list.Count >= 32);
    for i := 0 to list.Count - 1 do begin
      b := TPortableNetworkGraphic.Create; list.GetBitmap(i, b); img := b.CreateIntfImage; seen := 0;
      for y := 0 to img.Height - 1 do for x := 0 to img.Width - 1 do
        if img.Colors[x, y].Alpha > $8000 then begin
          Inc(seen);
          with img.Colors[x, y] do AssertFalse(Format('lista %d, icona %d: magenta', [k, i]), (Red > $F000) and (Green < $1000) and (Blue > $F000));
        end;
      AssertTrue(Format('lista %d, icona %d vuota', [k, i]), seen > 12); AssertTrue(Format('lista %d, icona %d piena', [k, i]), seen < img.Width * img.Height);
      img.Free; b.Free;
    end;
  end;
  for i := 0 to Screen.CustomFormCount - 1 do begin
    f := Screen.CustomForms[i];
    for j := 0 to f.ComponentCount - 1 do begin
      c := f.Components[j];
      if c is TSpeedButton then Valid(TSpeedButton(c).Images, TSpeedButton(c).ImageIndex, TSpeedButton(c).Caption = '')
      else if (c is TToolButton) and (TToolButton(c).Style <> tbsSeparator) and (TToolButton(c).Style <> tbsDivider) and (TToolButton(c).Parent is TToolBar) then Valid(TToolBar(TToolButton(c).Parent).Images, TToolButton(c).ImageIndex)
      else if (c is TMenuItem) and (TMenuItem(c).GetParentMenu <> nil) then Valid(TMenuItem(c).GetParentMenu.Images, TMenuItem(c).ImageIndex);
    end;
  end;
end;

// la striscia del gradiente si vede e in ogni scheda ci sta tutto
procedure TTestGui.AdjustTabsAreWhole;
var i, j, k: Integer; p: TTabSheet; c: TControl; r: TRect;
begin
  AdjustForm.UpdateDisplay; AdjustForm.Show; Pump(200);
  AssertTrue('striscia del gradiente', AdjustForm.GradientPnl.Height >= 30);
  for i := 0 to AdjustForm.PageControl.PageCount - 1 do begin
    p := AdjustForm.PageControl.Pages[i]; AdjustForm.PageControl.ActivePage := p; Pump(100);
    for k := 0 to p.ControlCount - 1 do begin
      c := p.Controls[k]; if not c.Visible or (c is TBevel) then Continue;
      AssertTrue(Format('%s.%s esce sotto: %d di %d', [p.Name, c.Name, c.BoundsRect.Bottom, p.ClientHeight]), c.BoundsRect.Bottom <= p.ClientHeight);
      AssertTrue(Format('%s.%s esce a destra: %d di %d', [p.Name, c.Name, c.BoundsRect.Right, p.ClientWidth]), c.BoundsRect.Right <= p.ClientWidth);
      for j := 0 to k - 1 do if p.Controls[j].Visible then
        AssertFalse(Format('%s: %s copre %s', [p.Name, c.Name, p.Controls[j].Name]), IntersectRect(r, c.BoundsRect, p.Controls[j].BoundsRect) and (r.Right - r.Left > 2) and (r.Bottom - r.Top > 2));
    end;
    Photograph(AdjustForm, '-' + p.Name);
  end;
  AdjustForm.Close;
end;

// le reazioni dei colori dalla finestra Regolazioni
procedure TTestGui.ColorsInAdjust;
var saved: TControlPoint; pos: TScrollBar; n: Integer;
begin
  saved := MainCp.Clone;
  try
    LastError := ''; MainForm.StopThread; for n := 0 to MainCp.NumXForms - 1 do MainCp.xform[n].group := 0; MainCp.reactions := DefaultReactions;
    AdjustForm.UpdateDisplay; AdjustForm.Show; AdjustForm.PageControl.ActivePage := AdjustForm.TabSheet7; Pump(200);
    AssertEquals(MainCp.NumXForms, AdjustForm.cbReactTransform.Items.Count); AssertTrue(MainCp.NumXForms > 1);
    AssertTrue('un gruppo solo: si spiega cosa fare', AdjustForm.lblReactInfo.Visible); AssertFalse(AdjustForm.cbReactMode.Visible);
    AdjustForm.chkReactInside.Checked := True; Pump(50); AssertTrue(AdjustForm.cbReactMode.Visible); AssertFalse(AdjustForm.lblReactInfo.Visible); AssertTrue(MainCp.reactions.Groups[0].Inside);
    AdjustForm.cbReactMode.ItemIndex := Ord(rmAdd); AdjustForm.ReactionChange(AdjustForm.cbReactMode); Pump(50); AssertTrue(MainCp.HasReactions); Photograph(AdjustForm, '-inside');
    AdjustForm.cbReactMode.ItemIndex := 0; AdjustForm.ReactionChange(AdjustForm.cbReactMode); AdjustForm.chkReactInside.Checked := False; Pump(50); AssertEquals('', MainCp.reactions.AsText);
    AdjustForm.cbReactTransform.ItemIndex := 1; AdjustForm.cbReactTransformChange(nil); AdjustForm.cbReactGroup.ItemIndex := 1; AdjustForm.cbReactGroupChange(nil); Pump(100);
    AssertEquals(1, MainCp.xform[1].group); AssertFalse(AdjustForm.lblReactInfo.Visible); AssertTrue(AdjustForm.cbReactMode.Visible); AssertEquals('B', AdjustForm.cbReactLayer.Text);
    AdjustForm.cbReactMode.ItemIndex := Ord(rmScreen); AdjustForm.ReactionChange(AdjustForm.cbReactMode); Pump(50);
    pos := AdjustForm.barReactStrength; AssertTrue(pos.Visible); pos.Position := 40; n := 40; AdjustForm.barReactScroll(pos, scEndScroll, n); Pump(100);
    AssertTrue(MainCp.HasReactions); AssertEquals(40, MainCp.reactions.Groups[1].Params[rpStrength]); AssertTrue(MainCp.reactions.Groups[1].Mode = rmScreen);
    AdjustForm.barReactSpeed.Position := 100; AdjustForm.barReactScroll(AdjustForm.barReactSpeed, scEndScroll, n); AssertEquals(10000, MainCp.reactions.Groups[1].Params[rpSpeed]);
    Photograph(AdjustForm, '-colori'); AssertEquals('', LastError);
  finally MainForm.StopThread; MainCp.Copy(saved, True); saved.Free; AdjustForm.Close; end;
end;

procedure TTestGui.NewFlamesAreWide;
begin
  AssertEquals(FULL_WIDTH * DEFAULT_HEIGHT, FULL_HEIGHT * DEFAULT_WIDTH); AssertEquals(16 * DEFAULT_HEIGHT, 9 * DEFAULT_WIDTH);
  RenderForm.cp.Copy(MainCp); RenderForm.cp.Width := DEFAULT_WIDTH; RenderForm.cp.Height := DEFAULT_HEIGHT; RenderForm.Filename := GetTempDir + 'x.png'; RenderForm.Show; Pump(100);
  AssertEquals('1920', RenderForm.cbWidth.Text); AssertEquals('1080', RenderForm.cbHeight.Text); RenderForm.Close;
  RenderForm.cp.Width := 700; RenderForm.cp.Height := 500; RenderForm.Show; Pump(100);
  AssertEquals('700', RenderForm.cbWidth.Text); AssertEquals('500', RenderForm.cbHeight.Text); RenderForm.Close;
end;

procedure TTestRendering.PauseInTheRenderWindow;
var f: string; before, k: Integer; confirm: Boolean;
begin
  f := GetTempDir + 'pausa.png'; DeleteFile(f); confirm := ConfirmStopRender; ConfirmStopRender := False;
  RenderForm.cp.Copy(MainCp); RenderForm.Filename := f; RenderForm.Show; Pump(100);
  try
    RenderForm.txtFilename.Text := f; RenderForm.cbWidth.Text := '200'; RenderForm.cbHeight.Text := '150'; RenderForm.txtDensity.Text := '20000'; RenderForm.txtDensityChange(nil); Pump(50);
    RenderForm.btnRender.Click; k := 0; while (k < 150) and (RenderForm.ProgressBar2.Position < 1) do begin Pump(100); Inc(k); end;
    AssertTrue('partito', Assigned(RenderForm.Renderer)); RenderForm.btnPause.Click; AssertEquals(TextByKey('common-resume'), RenderForm.btnPause.Caption); AssertTrue(RenderForm.Renderer.Suspended);
    Pump(1600); before := RenderForm.ProgressBar2.Position; Pump(1300); AssertEquals('fermo durante la pausa', before, RenderForm.ProgressBar2.Position); AssertEquals('tempo rimanente: ' + RenderForm.StatusBar.Panels[1].Text, 0, Pos('-', RenderForm.StatusBar.Panels[1].Text));
    RenderForm.btnPause.Click; AssertEquals(TextByKey('common-pause'), RenderForm.btnPause.Caption); k := 0; while (k < 150) and (RenderForm.ProgressBar2.Position <= before) do begin Pump(100); Inc(k); end;
    AssertTrue('riprende', RenderForm.ProgressBar2.Position > before); RenderForm.btnCancel.Click; k := 0; while (k < 100) and Assigned(RenderForm.Renderer) do begin Pump(100); Inc(k); end;
    AssertFalse('interrotto', Assigned(RenderForm.Renderer));
  finally if Assigned(RenderForm.Renderer) then begin RenderForm.btnCancel.Click; RenderEnds(5000); end; ConfirmStopRender := confirm; RenderForm.Close; end;
end;

// i valori ricordati valgono anche se le caselle li mostravano già: con oversampling 1 «Avvia» diceva che non era valido
procedure TTestRendering.RememberedValuesAreUsed;
var o: Integer; f: Double;
begin
  o := renderOversample; f := renderFilterRadius;
  try
    renderOversample := 1; renderFilterRadius := 0.1; RenderForm.txtOversample.Text := '1'; RenderForm.txtFilterRadius.Text := '0.1'; RenderForm.Oversample := 0; RenderForm.Filter_Radius := 0;
    RenderForm.cp.Copy(MainCp); RenderForm.Show; Pump(50); AssertEquals(1, RenderForm.Oversample); AssertEquals(0.1, RenderForm.Filter_Radius, 1e-9);
  finally RenderForm.Close; renderOversample := o; renderFilterRadius := f; end;
end;

// lo sfondo scelto resta nell'immagine; senza, solo se lo si chiede con la casella
procedure TTestRendering.BackgroundIsKept;
var f, saved, xml: string; k, b, was: Integer; p: TPicture; cp: TControlPoint; png: TPortableNetworkGraphic; image: TLazIntfImage; was3: array[0..2] of Integer; seen: Boolean;
begin
  was := PNGTransparency; for k := 0 to 2 do was3[k] := MainCp.background[k];
  try
    // salvato e riaperto resta quello
    cp := TControlPoint.Create;
    for b := 0 to 255 do begin
      MainCp.background[0] := b; MainCp.background[1] := 255 - b; MainCp.background[2] := (b * 7) mod 256; xml := MainForm.RetrieveXML(MainCp); MainForm.ParseXML(cp, xml, True);
      AssertEquals('rosso', b, cp.background[0]); AssertEquals('verde', 255 - b, cp.background[1]); AssertEquals('blu', (b * 7) mod 256, cp.background[2]);
    end;
    cp.Free; MainCp.background[0] := 50; MainCp.background[1] := 101; MainCp.background[2] := 205; PNGTransparency := 0;
    for k := 0 to 3 do begin
      f := GetTempDir + 'sfondo' + IntToStr(k) + ImageFormatExt[TImageFormat(IfThen(k = 2, Ord(ifBMP), Ord(ifPNG)))]; DeleteFile(f); LastError := ''; MainForm.mnuRender.Click; Pump(100);
      AssertTrue(RenderForm.Visible); RenderForm.txtFilename.Text := f; RenderForm.cbFormat.ItemIndex := RenderForm.cbFormat.Items.IndexOf(ImageFormatNames[TImageFormat(IfThen(k = 2, Ord(ifBMP), Ord(ifPNG)))]); RenderForm.FormatChange(nil); RenderForm.cbWidth.Text := '80'; RenderForm.cbHeight.Text := '60'; RenderForm.txtDensity.Text := '2'; RenderForm.txtDensityChange(nil);
      AssertEquals('casella spenta', False, RenderForm.chkTransparent.Checked); AssertEquals('formato', k <> 2, RenderForm.chkTransparent.Enabled);
      if k = 1 then begin RenderForm.PageCtrl.ActivePageIndex := 0; RenderForm.chkTransparent.Checked := True; if PNGTransparency = 0 then RenderForm.chkTransparentClick(RenderForm.chkTransparent); Photograph(RenderForm, '-trasparente'); end;
      RenderForm.btnRender.Click; AssertTrue(RenderEnds(20000)); AssertTrue(f, FileExists(f)); AssertEquals('', LastError);
      if k = 1 then begin
        png := TPortableNetworkGraphic.Create; png.LoadFromFile(f); image := png.CreateIntfImage; AssertEquals('trasparente', 0, image.Colors[0, 0].alpha shr 8); image.Free; png.Free; RenderForm.chkTransparent.Checked := False; RenderForm.chkTransparentClick(RenderForm.chkTransparent);
      end else begin
        p := TPicture.Create; p.LoadFromFile(f); AssertEquals(f, IntToHex(RGBToColor(50, 101, 205), 6), IntToHex(ColorToRGB(p.Bitmap.Canvas.Pixels[0, 0]), 6)); p.Free;
      end;
      RenderForm.Close; DeleteFile(f);
    end;
  finally if RenderForm.Visible then RenderForm.Close; PNGTransparency := was; for k := 0 to 2 do MainCp.background[k] := was3[k]; end;
end;

procedure TTestRendering.RenderFormats;
var f, sign: string; k: Integer; format: TImageFormat; t: QWord; s: TFileStream; sizes: array[0..5] of Int64; saveJpeg, saveWebP: Integer;
const Order: array[0..5] of TImageFormat = (ifPNG, ifWebP, ifWebP, ifWebP, ifJPEG, ifBMP);
begin
  AssertTrue(WebPLibraryName, WebPAvailable); saveJpeg := JPEGQuality; saveWebP := WebPQuality;
  for k := 0 to 5 do begin
    format := Order[k]; f := GetTempDir + 'apotest-f' + IntToStr(GetProcessID); LastError := '';
    RenderForm.cp.Copy(MainCp); RenderForm.Filename := f + '.png'; RenderForm.Show; Pump(100); RenderForm.PageCtrl.ActivePageIndex := 0;
    RenderForm.txtFilename.Text := f + '.png'; RenderForm.cbFormat.ItemIndex := RenderForm.cbFormat.Items.IndexOf(ImageFormatNames[format]); RenderForm.FormatChange(nil);
    f := f + ImageFormatExt[format]; AssertEquals(f, RenderForm.txtFilename.Text); DeleteFile(f);
    AssertEquals(ImageFormatNames[format], format in [ifJPEG, ifWebP], RenderForm.barCompression.Visible);
    if format in [ifJPEG, ifWebP] then begin
      RenderForm.barCompression.Position := 10 + 60 * Ord(k = 2); RenderForm.CompressionChange(nil);
      AssertTrue(RenderForm.lblCompression.Caption, System.Pos(IntToStr(10 + 60 * Ord(k = 2)) + '%', RenderForm.lblCompression.Caption) > 0);
      Photograph(RenderForm, '-' + ImageFormatNames[format]);
    end;
    if k = 3 then begin RenderForm.chkLossless.Checked := True; RenderForm.CompressionChange(nil); AssertFalse(RenderForm.barCompression.Visible); end;
    RenderForm.cbWidth.Text := '200'; RenderForm.cbHeight.Text := '150'; RenderForm.txtDensity.Text := '20'; Pump(50); RenderForm.btnRender.Click; t := GetTickCount64;
    repeat Pump(100) until (FileExists(f) and not Assigned(RenderForm.Renderer)) or (GetTickCount64 - t > 20000);
    AssertTrue(f, FileExists(f)); s := TFileStream.Create(f, fmOpenRead); SetLength(sign, 16); s.ReadBuffer(sign[1], 16); sizes[k] := s.Size; s.Free; DeleteFile(f);
    case format of
      ifPNG: AssertEquals('PNG', Copy(sign, 2, 3)); ifJPEG: AssertEquals(#$FF#$D8, Copy(sign, 1, 2)); ifBMP: AssertEquals('BM', Copy(sign, 1, 2));
      ifWebP: begin AssertEquals('RIFF', Copy(sign, 1, 4)); AssertEquals('WEBP', Copy(sign, 9, 4)); AssertEquals(Ord(k = 3), Ord(sign[16] = 'L')); end;
    end;
    AssertTrue('la dimensione del file va detta', System.Pos(ExtractFileName(f), RenderForm.Output.Lines.Text) > 0); AssertEquals('', LastError);
    if k = 3 then begin RenderForm.PageCtrl.ActivePageIndex := 0; RenderForm.chkLossless.Checked := False; RenderForm.CompressionChange(nil); end; RenderForm.Close;
  end;
  AssertTrue(IntToStr(sizes[2]) + ' ' + IntToStr(sizes[1]), sizes[2] < sizes[1]); AssertTrue(sizes[1] < sizes[5]); JPEGQuality := saveJpeg; WebPQuality := saveWebP;
end;

// una trasformazione finale spenta resta nel flame, ma nell'editor non si vede
procedure TTestEditor.FinalTransformOnlyWhenOn;
var n: Integer; saved: TControlPoint;
begin
  saved := MainCp.Clone; MainForm.StopThread; n := MainCp.NumXForms;
  try
    MainCp.finalXformEnabled := False; MainCp.xform[n].Clear; MainCp.xform[n].symmetry := 1; MainCp.xform[n].c[2, 0] := 0.7;
    AssertTrue(MainCp.HasFinalXForm);
    EditForm.Show; EditForm.UpdateDisplay; Pump(100);
    AssertEquals('spenta', n, EditForm.cbTransforms.Items.Count); AssertEquals(n - 1, EditForm.LastTriangle);
    EditForm.tbEnableFinalXform.Down := True; EditForm.tbEnableFinalXformClick(nil); Pump(100);
    AssertEquals('accesa', n + 1, EditForm.cbTransforms.Items.Count); AssertEquals(n, EditForm.LastTriangle); AssertEquals(n, EditForm.cbTransforms.ItemIndex);
    AssertEquals('i suoi valori', 0.7, MainCp.xform[n].c[2, 0], 1e-6);
    EditForm.tbEnableFinalXform.Down := False; EditForm.tbEnableFinalXformClick(nil); Pump(100);
    AssertEquals('spenta di nuovo', n, EditForm.cbTransforms.Items.Count); AssertEquals(n - 1, EditForm.cbTransforms.ItemIndex);
    AssertEquals('i valori restano', 0.7, MainCp.xform[n].c[2, 0], 1e-6); AssertFalse(MainCp.finalXformEnabled);
  finally
    MainForm.StopThread; MainCp.Copy(saved); saved.Free; EditForm.UpdateDisplay; EditForm.Close;
  end;
end;

procedure TTestEditor.RandomFlamesHaveNoFinal;
var i, n: Integer; c: TControlPoint;
begin
  n := Transforms; // RandomFlame cambia quelle della finestra principale
  try
    for i := 1 to 40 do begin
      c := RandomFlame(MainCp, 0);
      AssertFalse('acceso', c.finalXformEnabled); AssertFalse('con valori', c.HasFinalXForm); c.Free;
    end;
  finally Transforms := n; end;
end;

// anche nella finestra piu' bassa l'elenco delle variazioni ha spazio
procedure TTestEditor.VariationsAreListed;
var h: Integer;
begin
  EditForm.Show; EditForm.PageControl.ActivePage := EditForm.tabVariations;
  h := EditForm.Height; EditForm.Height := EditForm.Constraints.MinHeight; Pump(200);
  AssertTrue(Format('elenco alto %d', [EditForm.VEVars.Height]), EditForm.VEVars.Height >= 4 * EditForm.VEVars.DefaultRowHeight);
  AssertTrue(EditForm.VEVars.BoundsRect.Bottom <= EditForm.chkCollapseVariations.Top + 2);
  Photograph(EditForm, '-low');
  EditForm.Height := h; Pump(200); EditForm.Close;
end;

// le liste arrivano in fondo alla scheda, qualunque sia l'altezza delle linguette, e si aprono dalla prima riga
procedure TTestEditor.ListsFillTheirPage;
var k, r, last: Integer; low, list: TControl; page: TWinControl;
begin
  EditForm.Show; EditForm.UpdateDisplay; Pump(100);
  try
    // ogni valore e' nella riga del suo nome
    r := 0; for k in EditorVariations(VariationsByName) do begin
      Inc(r); if k < 0 then AssertEquals(VariationGroupName(-1 - k), EditForm.VEVars.Cells[0, r]) else AssertEquals(VarNames(k), EditForm.VEVars.Cells[0, r]); end;
    AssertEquals(r + 1, EditForm.VEVars.RowCount);
    r := 0; last := -1;
    for k := 0 to GetNrVariableNames - 1 do begin
      Inc(r); if GetVariationIndexFromVariableNameIndex(k) <> last then begin
        last := GetVariationIndexFromVariableNameIndex(k); AssertEquals(VarNames(last), EditForm.vleVariables.Cells[0, r]); Inc(r); end;
      AssertEquals(GetVariableNameAt(k), EditForm.vleVariables.Cells[0, r]);
    end;
    AssertEquals(r + 1, EditForm.vleVariables.RowCount);
    AssertEquals('prima riga', 1, EditForm.VEVars.TopRow); AssertEquals('prima riga', 1, EditForm.vleVariables.TopRow);
    for k := 0 to 1 do begin
      case k of 0: begin low := EditForm.bClear; list := EditForm.VEVars; end; else begin low := EditForm.chkCollapseVariables; list := EditForm.vleVariables; end;
      end;
      page := low.Parent; EditForm.PageControl.ActivePage := page as TTabSheet; Pump(100);
      AssertTrue(Format('%s: fondo %d di %d', [low.Name, low.BoundsRect.Bottom, page.ClientHeight]), (low.BoundsRect.Bottom <= page.ClientHeight) and (low.BoundsRect.Bottom >= page.ClientHeight - EditForm.Scale96ToForm(8)));
      AssertTrue(list.Name, (list.BoundsRect.Bottom <= low.Top) and (list.BoundsRect.Bottom >= low.Top - EditForm.Scale96ToForm(40)) and (list.Height > EditForm.Scale96ToForm(100)));
    end;
  finally EditForm.PageControl.ActivePage := EditForm.tabVariations; EditForm.Close; end;
end;

// il pulsante in testa ai parametri di una variazione: valori nuovi, annullabili; spento se la variazione non ne propone
procedure TTestEditor.RandomValuesFromTheHead;
var cp: TControlPoint; v, r, i: Integer; list: TValueListEditor; old, new: string; box: TRect; d: Double; key: Word;
  function Values: string;
  var j: Integer;
  begin
    Result := ''; for j := r + 1 to r + 2 do Result := Result + list.Cells[1, j] + ' ';
  end;
  function OfFlame: string;
  begin
    MainCp.xform[0].GetVariable('julian_power', d); Result := Format('%.6g ', [d]); MainCp.xform[0].GetVariable('julian_dist', d); Result := Result + Format('%.6g ', [d]);
  end;
  procedure Click;
  begin
    box := list.CellRect(1, r);
    list.OnMouseDown(list, mbLeft, [ssLeft], (box.Left + box.Right) div 2, (box.Top + box.Bottom) div 2);
    list.OnMouseUp(list, mbLeft, [], (box.Left + box.Right) div 2, (box.Top + box.Bottom) div 2); Pump(100);
  end;
begin
  cp := MainCp.Clone; v := GetVariationIndex('julian'); list := EditForm.vleVariables;
  for i := 0 to NRVAR - 1 do MainCp.xform[0].SetVariation(i, 0); MainCp.xform[0].SetVariation(0, 0.4); MainCp.xform[0].SetVariation(v, 0.5);
  EditForm.Show; EditForm.UpdateDisplay; EditForm.cbTransforms.ItemIndex := 0; EditForm.cbTransformsChange(EditForm.cbTransforms); EditForm.UpdateDisplay;
  EditForm.PageControl.ActivePage := list.Parent as TTabSheet; Pump(200);
  try
    r := 1; while list.Cells[0, r] <> 'julian' do Inc(r);
    AssertTrue('la testa si vede', list.RowHeights[r] > 0); AssertEquals('la testa di una variazione spenta', 0, list.RowHeights[1]);
    old := Values; AssertEquals(old, OfFlame);
    for i := 1 to 5 do begin Click; if Values <> old then break; end;
    new := Values; AssertTrue('valori nuovi', new <> old); AssertEquals('nel frattale', new, OfFlame);
    AssertTrue('la testa non si scrive', (list.Row = r) and (list.Cells[1, r] = ''));
    Photograph(EditForm, '-random');
    MainForm.mnuUndo.Click; Pump(200); if i = 1 then AssertEquals('annullato', old, OfFlame);
    // dalla tastiera
    old := OfFlame; for i := 1 to 5 do begin key := VK_SPACE; list.Row := r; list.OnKeyDown(list, key, []); if OfFlame <> old then break; end;
    AssertTrue(OfFlame <> old); AssertEquals(Integer(0), key);
    // chi scrive o trascina un parametro trova ancora il suo
    list.Row := r + 1; list.Cells[1, r + 1] := '3'; list.OnValidate(list, 1, r + 1, 'julian_power', '3'); MainCp.xform[0].GetVariable('julian_power', d); AssertEquals(3, d, 0);
    list.Row := r + 2; list.OnDblClick(list); MainCp.xform[0].GetVariable('julian_dist', d); AssertEquals('doppio clic: valore iniziale', 1, d, 0);
    list.Row := r; list.OnDblClick(list);
  finally MainCp.Copy(cp); cp.Free; EditForm.UpdateDisplay; EditForm.PageControl.ActivePage := EditForm.tabVariations; EditForm.Close; end;
end;

procedure TTestEditor.OptionsTurnOnAWholeGroup;
var l: TCheckListBox; g: TGroupedVariations; i, next: Integer; old: array of Boolean;
begin
  g := GroupedVariations; SetLength(old, NrVar); for i := 0 to NrVar - 1 do old[i] := Variations[i];
  OptionsForm.Show; Pump(100); l := OptionsForm.clbVarEnabled; OptionsForm.Tabs.ActivePage := l.Parent as TTabSheet; Pump(100);
  try
    AssertEquals(Length(g), l.Items.Count);
    for i := 0 to High(g) do if g[i] >= 0 then AssertEquals(VarNames(g[i]), Variations[g[i]], l.Checked[i]);
    next := 1; while g[next] >= 0 do Inc(next);
    l.Checked[0] := False; l.OnItemClick(l, 0); for i := 1 to next - 1 do AssertFalse(l.Checked[i]);
    l.Checked[0] := True; l.OnItemClick(l, 0); for i := 1 to next - 1 do AssertTrue(l.Checked[i]);
    l.Checked[2] := False; l.OnItemClick(l, 2); AssertTrue('una parte', l.State[0] = cbGrayed); Pump(100); Photograph(OptionsForm, '-groups');
    l.Checked[2] := True; l.OnItemClick(l, 2); AssertTrue('tutto', l.State[0] = cbChecked);
  finally OptionsForm.Close; for i := 0 to NrVar - 1 do Variations[i] := old[i]; end;
end;

// prima linear, poi in ogni gruppo le bianche, le azzurre, le gialle e le rosa; il pulsante le mette in ordine alfabetico e torna indietro
procedure TTestEditor.VariationsInOrder;
var ed: TValueListEditor; x: TXForm; t, i, r, kinds: Integer; old: array of Double; seen: array of Boolean; hint: string;
  procedure Check(byName: Boolean);
  var r, k, last, v: Integer; name: string;
  begin
    SetLength(seen, 0); SetLength(seen, NRVAR); AssertEquals('linear', ed.Cells[0, 1]); AssertEquals('sotto linear', 'pre_dc_image', ed.Cells[0, 2]); AssertEquals('poi un titolo', VariationGroupName(0), ed.Cells[0, 3]); last := 0; name := ''; kinds := 0;
    for r := 1 to ed.RowCount - 1 do begin
      if ed.Cells[1, r] = '' then begin last := 0; name := ''; continue; end; v := GetVariationIndex(ed.Cells[0, r]); AssertTrue(ed.Cells[0, r], v >= 0);
      AssertEquals(VarNames(v), ed.Cells[0, r]); AssertFalse('una volta sola', seen[v]); seen[v] := True; AssertEquals(VarNames(v), x.GetVariation(v), StrToFloat(ed.Cells[1, r]), 1e-5);
      if r <= 2 then continue; k := VariationKind(v); kinds := kinds or (1 shl k); if k <> last then begin if not byName then begin AssertTrue('ordine: ' + VarNames(v), k > last); name := ''; end; last := k; end;
      AssertTrue(name + ' prima di ' + VarNames(v), CompareText(name, VarNames(v)) < 0); name := LowerCase(VarNames(v));
    end;
    for v := 0 to NRVAR - 1 do AssertTrue(VarNames(v), seen[v]); AssertEquals('tutti i tipi', 15, kinds);
  end;
begin
  AssertFalse('all''inizio per tipo', VariationsByName); EditForm.Show; EditForm.PageControl.ActivePage := EditForm.tabVariations; EditForm.UpdateDisplay; Pump(100); ed := EditForm.VEVars; t := EditForm.cbTransforms.ItemIndex; x := EditForm.cp.xform[t]; SetLength(old, NRVAR); for i := 0 to NRVAR - 1 do old[i] := x.GetVariation(i);
  try
    Check(False); x.SetVariation(GetVariationIndex('julian'), 0.25); x.SetVariation(NRVAR - 1, 0.5); EditForm.UpdateDisplay; Pump(50); Check(False); hint := EditForm.btnSortVariations.Hint; AssertTrue(hint <> ''); Photograph(EditForm, '-per-tipo');
    AssertTrue('intero', EditForm.btnSortVariations.BoundsRect.Right <= EditForm.btnSortVariations.Parent.ClientWidth); AssertTrue('accanto', (EditForm.SpeedButton1.BoundsRect.Right <= EditForm.btnSortVariations.Left) and (EditForm.txtSearchBox.BoundsRect.Right <= EditForm.SpeedButton1.Left));
    r := ed.Cols[0].IndexOf('julian'); ed.Row := r; EditForm.btnSortVariations.Click; Pump(50); Check(True); AssertEquals('resta scelta', 'julian', ed.Cells[0, ed.Row]); AssertTrue(hint <> EditForm.btnSortVariations.Hint); Photograph(EditForm, '-per-nome');
    // si scrive ancora nella riga giusta, e si ricorda
    ed.Cells[1, ed.Row] := '0.75'; EditForm.VEVarsChange(nil); AssertEquals('scritto', 0.75, x.GetVariation(GetVariationIndex('julian')), 1e-9); x := EditForm.cp.xform[t]; Check(True);
    SaveSettings; VariationsByName := False; ReadSettings; AssertTrue('ricordato', VariationsByName);
    ed.Cells[1, ed.Row] := '0.5'; EditForm.btnSortVariations.Click; Pump(50); AssertEquals('anche ciò che si stava scrivendo', 0.5, x.GetVariation(GetVariationIndex('julian')), 1e-9); Check(False); AssertEquals(hint, EditForm.btnSortVariations.Hint); AssertEquals('', LastError);
  finally
    VariationsByName := False; SaveSettings; for i := 0 to NRVAR - 1 do x.SetVariation(i, old[i]); EditForm.UpdateDisplay; EditForm.Close;
  end;
end;

// il colore disegnato in fondo alla cella del valore: bianche le originali, azzurre le aggiunte, gialli i plugin, rosa quelli delle vecchie versioni
procedure TTestEditor.KindsHaveTheirColour;
const names: array[0..3] of string = ('swirl', 'julian', 'ex', 'ex_209'); colours: array[0..3] of string = ('FFFFFF', 'FFE0E0', 'E0FFFF', 'D9CBFF');
var ed: TValueListEditor; i, r: Integer; b: TBitmap; area: TRect; p: TPoint;
begin
  EditForm.Show; EditForm.PageControl.ActivePage := EditForm.tabVariations; EditForm.UpdateDisplay; Pump(100); ed := EditForm.VEVars;
  try
    for i := 0 to 3 do begin
      r := ed.Cols[0].IndexOf(names[i]); AssertTrue(names[i], r > 0); AssertEquals(names[i], i, VariationKind(GetVariationIndex(names[i])));
      ed.Row := 1; ed.TopRow := r - 2; Pump(100); area := ed.CellRect(1, r); AssertTrue(names[i] + ' si vede', area.Bottom > area.Top);
      b := EditForm.GetFormImage;
      try
        p := EditForm.ScreenToClient(ed.ClientToScreen(Point(area.Right - 8, (area.Top + area.Bottom) div 2)));
        AssertEquals(names[i], colours[i], IntToHex(ColorToRGB(b.Canvas.Pixels[p.x, p.y]), 6));
      finally b.Free; end;
      if i = 3 then Photograph(EditForm, '-legacy');
    end;
  finally ed.TopRow := 1; EditForm.Close; end;
end;

procedure TTestEditor.UnusedVariationsAreHidden;
var i, used, shown, titles, all: Integer; ed: TValueListEditor; area: TRect;
  procedure Count;
  var k: Integer;
  begin
    shown := 0; titles := 0;
    for k := 1 to EditForm.VEVars.RowCount - 1 do if EditForm.VEVars.RowHeights[k] > 0 then
      if EditForm.VEVars.Cells[1, k] = '' then Inc(titles) else Inc(shown);
  end;
begin
  EditForm.Show; EditForm.UpdateDisplay; EditForm.PageControl.ActivePage := EditForm.tabVariations; Pump(100);
  used := 0; for i := 0 to NRVAR - 1 do if MainCp.xform[EditForm.cbTransforms.ItemIndex].GetVariation(i) <> 0 then Inc(used);
  AssertTrue(used > 0);
  try
    Count; AssertEquals('tutte', NRVAR, shown); all := titles; AssertTrue(all >= 10); Photograph(EditForm, '-groups');
    // un clic sul titolo chiude il gruppo, un altro lo riapre; chi cerca un nome lo trova anche li'
    ed := EditForm.VEVars; AssertEquals('fuori dai gruppi', 'linear', ed.Cells[0, 1]); AssertEquals('fuori dai gruppi', 'pre_dc_image', ed.Cells[0, 2]); area := ed.CellRect(0, 3);
    EditForm.VEVarsMouseDown(ed, mbLeft, [], area.Left + 5, area.Top + 3); EditForm.VEVarsMouseUp(ed, mbLeft, [], area.Left + 5, area.Top + 3); Pump(50);
    Count; AssertTrue('chiuso', (shown < NRVAR) and (shown > NRVAR - 60)); AssertEquals(all, titles); Photograph(EditForm, '-closed');
    AssertTrue('sempre visibile', ed.RowHeights[1] > 0); EditForm.txtSearchBox.Text := 'bent'; Pump(50); Count; AssertTrue('si trova', ed.RowHeights[ed.Cols[0].IndexOf('bent')] > 0); AssertTrue((shown > 0) and (titles < all)); EditForm.txtSearchBox.Text := '';
    EditForm.VEVarsMouseDown(ed, mbLeft, [], area.Left + 5, area.Top + 3); EditForm.VEVarsMouseUp(ed, mbLeft, [], area.Left + 5, area.Top + 3); Pump(50);
    Count; AssertEquals('riaperto', NRVAR, shown);
    EditForm.chkCollapseVariations.Checked := True; Pump(100); Count; AssertEquals('solo quelle usate', used, shown);
    Photograph(EditForm, '-used');
    EditForm.chkCollapseVariations.Checked := False; EditForm.txtSearchBox.Text := 'SPHER'; Pump(100); Count;
    AssertTrue('ricerca', (shown > 0) and (shown < 20));
  finally
    EditForm.txtSearchBox.Text := ''; EditForm.chkCollapseVariations.Checked := False;
  end;
  Pump(100); Count; AssertEquals('di nuovo tutte', NRVAR, shown); EditForm.Close;
end;

// le righe "nome = valore" non si coprono: tra l'una e l'altra resta del fondo
procedure TTestEditor.VariationTextIsReadable;
var saved: TControlPoint; b: TBitmap; img: TLazIntfImage; x, y, i, lines: Integer; ink, before: Boolean;
begin
  saved := MainCp.Clone; MainForm.StopThread;
  try
    for i := 0 to NRVAR - 1 do MainCp.xform[0].SetVariation(i, 0);
    MainCp.xform[0].SetVariation(GetVariationIndex('spherical'), 0.697768); MainCp.xform[0].SetVariation(GetVariationIndex('horseshoe'), 1); MainCp.xform[0].SetVariation(GetVariationIndex('swirl'), 0.5);
    EditForm.Show; EditForm.UpdateDisplay; EditForm.cbTransforms.ItemIndex := 0; EditForm.cbTransformsChange(nil); Pump(300);
    // dopo gli eventi del puntatore, che all'apertura della finestra puo' trovarsi altrove
    EditForm.HighlightTriangle(0);
    b := EditForm.GetFormImage; img := b.CreateIntfImage;
    try
      lines := 0; before := False;
      for y := EditForm.EditPnl.Top + EditForm.EditPnl.Height - 4 * EditForm.Canvas.TextHeight('Xg') - 12 to EditForm.EditPnl.Top + EditForm.EditPnl.Height - 6 do begin
        ink := False;
        for x := EditForm.RightPanel.Left - 90 to EditForm.RightPanel.Left - 26 do with img.Colors[x, y] do if (Red > $9000) or (Green > $9000) then ink := True;
        if ink and not before then Inc(lines); before := ink;
      end;
      Photograph(EditForm, '-text');
      AssertTrue(Format('righe separate: %d', [lines]), lines >= 3);
    finally img.Free; b.Free; end;
  finally
    MainForm.StopThread; MainCp.Copy(saved); saved.Free; EditForm.HighlightTriangle(-1); EditForm.UpdateDisplay; EditForm.Close;
  end;
end;

// le misure salvate al 100 % valgono anche al 150 % e viceversa
procedure TTestEditor.SavedPlaceFollowsTheScale;
var r: TRegistry; f: TForm;
begin
  r := TRegistry.Create; r.OpenKey('Software\ApoTest', True); f := TForm.CreateNew(nil);
  try
    f.SetBounds(20, 30, 620, 420); f.WritePlace(r, True); TextScale := 150; f.Rescale;
    f.Width := 300; f.Height := 300; f.ReadPlace(r, True); AssertEquals(930, f.Width); AssertEquals(630, f.Height); AssertEquals(20, f.Left);
    r.DeleteValue('SizePPI'); r.WriteInteger('Width', 600); f.ReadPlace(r, True); AssertEquals('salvata dalla 1.5', 900 * Screen.PixelsPerInch div 96, f.Width);
    f.WritePlace(r, True); TextScale := 100; f.Rescale; f.ReadPlace(r, True); AssertEquals(600 * Screen.PixelsPerInch div 96, f.Width);
    r.WriteInteger('Width', 9000); r.WriteInteger('Left', 5000); f.ReadPlace(r, True); AssertTrue('resta sullo schermo', f.Left + f.Width <= Screen.Width);
  finally
    TextScale := 100; f.Free; r.CloseKey; r.DeleteKey('Software\ApoTest'); r.Free;
  end;
end;

procedure PrepareRender(const f: string; w, h: Integer; density: Double);
begin
  DeleteFile(f); renderNoise := DefaultNoise; RenderForm.cp.Copy(MainCp); RenderForm.Filename := f; RenderForm.Show; Pump(100); RenderForm.txtFilename.Text := f;
  RenderForm.chkMaintain.Checked := False; RenderForm.cbWidth.Text := IntToStr(w); RenderForm.cbHeight.Text := IntToStr(h); RenderForm.txtWidthChange(nil); RenderForm.txtHeightChange(nil); RenderForm.txtDensity.Text := FloatToStr(density); RenderForm.txtDensityChange(nil); RenderForm.txtOversample.Text := '1'; RenderForm.txtOversampleChange(nil);
  RenderForm.chkSave.Checked := False; RenderForm.chkPostProcess.Checked := False; RenderForm.cbMaxMemory.ItemIndex := 0; RenderForm.ShowMemoryStatus;
end;

var Asked: Integer; Answer: THalfChoice;
function GiveAnswer(done: Integer): THalfChoice; begin Asked := done; Result := Answer; end;

// «Completa dopo», e poi «Riprendi»: anche dopo aver cambiato le impostazioni della finestra
procedure TTestRendering.HalfDoneInTheRenderWindow;
var f, h: string; p: TPicture; k: Integer; ask: function(done: Integer): THalfChoice;
begin
  ask := AskHalf; AskHalf := GiveAnswer; Answer := hcComplete;
  f := GetTempDir + 'ametà.png'; h := ChangeFileExt(f, '.aporender'); DeleteFile(h); LastError := ''; p := TPicture.Create;
  try
    ConfirmStopRender := False; PrepareRender(f, 400, 300, 1500); AssertTrue(RenderForm.btnHalf.Enabled); AssertEquals(TextByKey('render-half-open'), RenderForm.btnHalf.Caption);
    RenderForm.btnRender.Click; Pump(400); AssertTrue('in corso', RenderForm.Renderer <> nil); AssertEquals(TextByKey('render-half-save'), RenderForm.btnHalf.Caption); Photograph(RenderForm, '-in-corso');
    RenderForm.btnHalf.Click; AssertTrue('si ferma', RenderEnds(10000)); AssertTrue('salvato', FileExists(h)); AssertFalse('immagine incompleta', FileExists(f)); AssertTrue(Pos(h, RenderForm.Output.Text) > 0);
    AssertTrue(RenderForm.btnRender.Enabled); AssertEquals(TextByKey('render-half-open'), RenderForm.btnHalf.Caption);
    for k := 0 to 1 do begin
      RenderForm.cbWidth.Text := '123'; RenderForm.txtDensity.Text := '1'; RenderForm.txtDensityChange(nil); RenderForm.txtFilename.Text := GetTempDir + 'altro.png'; RenderForm.txtOversample.Text := '2'; RenderForm.txtOversampleChange(nil);
      RenderForm.ResumeHalf(h); AssertTrue('ripreso', RenderForm.Renderer <> nil); AssertEquals(400, RenderForm.ImageWidth); AssertEquals(f, RenderForm.txtFilename.Text); AssertEquals('1', RenderForm.txtOversample.Text);
      if k = 0 then begin Pump(200); RenderForm.btnHalf.Click; AssertTrue(RenderEnds(10000)); AssertTrue('ancora', FileExists(h)); end;
    end;
    AssertTrue('finisce', RenderEnds(180000)); AssertTrue('immagine', FileExists(f)); AssertFalse('il file a metà resta', FileExists(h)); p.LoadFromFile(f); AssertEquals(400, p.Width); AssertEquals(300, p.Height);
    Photograph(RenderForm, '-ripreso'); AssertEquals('', LastError);
  finally AskHalf := ask; p.Free; if RenderForm.Renderer <> nil then begin RenderForm.btnCancel.Click; RenderEnds(5000); end; RenderForm.Close; DeleteFile(f); DeleteFile(h); end;
end;

var PowerCalls: Integer;
function NoPower: Boolean; begin Inc(PowerCalls); Result := True; end;
function SizeOf_(const f: string): Int64; var s: TFileStream; begin s := TFileStream.Create(f, fmOpenRead or fmShareDenyNone); Result := s.Size; s.Free; end;

procedure WaitProgress(most: Integer = 15000);
var t: QWord;
begin t := GetTickCount64; repeat Pump(20) until (RenderForm.Renderer = nil) or (RenderForm.ProgressBar2.Position >= 3) or (GetTickCount64 - t > most); TAssert.AssertTrue('avanza', RenderForm.Renderer <> nil); end;

procedure StopRender;
begin if RenderForm.Renderer <> nil then begin RenderForm.btnCancel.Click; RenderEnds(5000); end; frmPostProcess.Close; RenderForm.SetQuietly(RenderForm.chkRaw, False); RenderForm.chkPostProcess.Checked := False; RenderForm.chkShutdown.Checked := False; RenderForm.Close; SaveRawRenders := False; end;

// ciò che si fa alla fine si può decidere mentre calcola: RAW, ritocco, spegnimento, formato e sfondo trasparente
procedure TTestRendering.CommandsWhileItRenders;
var f, w, h: string; power: function: Boolean; was: Integer; size: Int64;
begin
  f := GetTempDir + 'durante.png'; w := ChangeFileExt(f, '.webp'); h := ChangeFileExt(f, '.aporender'); DeleteFile(h); DeleteFile(w); LastError := ''; power := PowerOff; PowerOff := NoPower; PowerCalls := 0; was := PNGTransparency; PNGTransparency := 0; ConfirmStopRender := False;
  try
    PrepareRender(f, 400, 300, 2500); AssertFalse(RenderForm.chkRaw.Checked); RenderForm.btnRender.Click; AssertTrue('subito', RenderForm.chkRaw.Enabled); Pump(300); AssertTrue('in corso', RenderForm.Renderer <> nil); RenderForm.PageCtrl.ActivePageIndex := 0; Pump(50);
    with RenderForm do begin
      AssertTrue('RAW', chkRaw.Enabled); AssertTrue('ritocco', chkPostProcess.Enabled); AssertTrue('spegnimento', chkShutdown.Enabled); AssertTrue('rumore', btnNoise.Enabled); AssertTrue('formato', cbFormat.Enabled); AssertTrue('trasparente', chkTransparent.Enabled); AssertTrue(chkSaveIncompleteRenders.Enabled);
      AssertFalse('nome', txtFilename.Enabled); AssertFalse('misure', cbWidth.Enabled); AssertFalse('qualità', txtDensity.Enabled);
      chkRaw.Checked := True; chkPostProcess.Checked := True; chkShutdown.Checked := True; cbFormat.ItemIndex := cbFormat.Items.IndexOf(ImageFormatNames[ifWebP]); FormatChange(nil); AssertEquals(w, txtFilename.Text); chkTransparent.Checked := True; AssertTrue(chkRaw.Checked and chkPostProcess.Checked and chkTransparent.Checked); Photograph(RenderForm, '-durante');
      // e si può anche cambiare idea
      chkRaw.Checked := False; chkRaw.Checked := True;
    end;
    AssertTrue('finisce', RenderEnds(180000)); AssertTrue(RenderForm.Output.Text, FileExists(w)); AssertFalse('il primo nome', FileExists(f)); AssertTrue('RAW scritto', FileExists(h)); AssertTrue(Pos(h, RenderForm.Output.Text) > 0); AssertTrue('ritocco aperto', frmPostProcess.Visible); AssertEquals('spento', 1, PowerCalls); AssertTrue('trasparente', RenderForm.cp.Transparency); size := SizeOf_(h); AssertTrue(IntToStr(size), size < 3000000);
    AssertTrue(frmPostProcess.View.Ready.CanUpdate); AssertTrue(RenderForm.chkRaw.Enabled and RenderForm.btnRender.Enabled); AssertEquals('', LastError);
  finally PowerOff := power; StopRender; PNGTransparency := was; DeleteFile(f); DeleteFile(w); DeleteFile(h); renderFileFormat := Ord(ifPNG); end;
end;

type
  TNoiseCloser = class(TTimer) public Seen, QualityOpen: Boolean; Method: TNoiseMethod; procedure Look(Sender: TObject); end;
procedure TNoiseCloser.Look(Sender: TObject);
var i: Integer; w: TNoiseWindow;
begin
  for i := 0 to Screen.CustomFormCount - 1 do if (Screen.CustomForms[i] is TNoiseWindow) and Screen.CustomForms[i].Visible and (fsModal in Screen.CustomForms[i].FormState) then begin
    w := TNoiseWindow(Screen.CustomForms[i]); Seen := True; QualityOpen := w.cbDensity.Enabled; w.cbMethod.ItemIndex := Ord(Method); w.SettingsChange(w.cbMethod); Enabled := False; w.ModalResult := mrOk; Exit;
  end;
end;

{ Preme «Salva» nella vera finestra del sistema, come farebbe una persona. Name: ciò che si scrive prima (solo Linux). }
constructor TSavePresser.Create(AOwner: TComponent);
begin inherited; Interval := 150; OnTimer := Look; Enabled := True; end;
procedure TSavePresser.Press(button: TSpeedButton);
begin FTries := 0; button.Click; end;
procedure TSavePresser.Look(Sender: TObject);
{$ifdef LCLQt5}
var d: QWidgetH; w: WideString;
begin
  d := QApplication_activeModalWidget();
  // «il file esiste già: lo sostituisco?»
  if (d <> nil) and QObject_inherits(d, 'QMessageBox') then begin Inc(Questions); if Leave then QDialog_reject(QDialogH(d)) else if Yes then QAbstractButton_click(QMessageBox_button(QMessageBoxH(d), QMessageBoxYes)) else QAbstractButton_click(QMessageBox_button(QMessageBoxH(d), QMessageBoxNo)); Exit; end;
  if (d = nil) or not QObject_inherits(d, 'QFileDialog') then begin FTries := 0; Exit; end;
  Inc(FTries); if FTries < 2 then Exit;
  if FTries = 2 then begin Inc(Seen); if Assigned(Before) then Before; if Name <> '' then begin w := UTF8Decode(Name); if QApplication_focusWidget() <> nil then QWidget_clearFocus(QApplication_focusWidget()); QFileDialog_selectFile(QFileDialogH(d), @w); end; QDialog_accept(QDialogH(d)); end
  else if FTries = 10 then begin Stuck := True; QDialog_reject(QDialogH(d)); end;
end;
{$else}
var d: HWND; p: DWORD;
begin
  d := 0; repeat d := FindWindowEx(0, d, '#32770', nil); if d <> 0 then GetWindowThreadProcessId(d, @p) until (d = 0) or ((p = GetCurrentProcessId) and IsWindowVisible(d));
  if d = 0 then begin FTries := 0; Exit; end;
  Inc(FTries); if FTries < 4 then Exit;
  if FTries = 4 then begin Inc(Seen); if Assigned(Before) then Before; PostMessage(d, WM_COMMAND, IDOK, 0); end
  else if FTries = 14 then begin Stuck := True; PostMessage(d, WM_COMMAND, IDCANCEL, 0); end;
end;
{$endif}

// «Sfoglia» parte dal nome che c'è già: «Salva» deve bastare per chiudere la finestra
procedure TTestRendering.SaveClosesTheDialog;
var f: string; s: TSavePresser;
begin
  f := GetTempDir + 'percorso.png'; LastError := ''; s := TSavePresser.Create(nil);
  try
    PrepareRender(f, 200, 150, 5); s.Press(RenderForm.btnBrowse); AssertEquals('aperta', 1, s.Seen); AssertFalse('resta aperta', s.Stuck); AssertEquals(f, RenderForm.txtFilename.Text);
    // la cartella non c'è più: si apre lo stesso, con il nome
    RenderForm.txtFilename.Text := GetTempDir + 'sparita' + PathDelim + 'percorso.png'; s.Press(RenderForm.btnBrowse); AssertEquals(2, s.Seen); AssertFalse('cartella sparita', s.Stuck); AssertEquals('percorso.png', ExtractFileName(RenderForm.txtFilename.Text)); AssertTrue('cartella: ' + RenderForm.txtFilename.Text, DirectoryExists(ExtractFileDir(RenderForm.txtFilename.Text)));
    // il sistema non deve aggiungere un'altra estensione
    RenderForm.txtFilename.Text := ChangeFileExt(f, '.webp'); s.Press(RenderForm.btnBrowse); AssertFalse('WebP', s.Stuck); AssertEquals(ChangeFileExt(f, '.webp'), RenderForm.txtFilename.Text); RenderForm.txtFilename.Text := ChangeFileExt(f, '.jpg'); s.Press(RenderForm.btnBrowse); AssertEquals(ChangeFileExt(f, '.jpg'), RenderForm.txtFilename.Text);
    RenderForm.txtFilename.Text := f; s.Press(RenderForm.btnRaw); AssertEquals(5, s.Seen); AssertFalse('RAW', s.Stuck); AssertEquals(ChangeFileExt(f, '.aporender'), RenderForm.txtRaw.Text); AssertTrue('scelto il file, si salva', RenderForm.chkRaw.Checked);
    s.FTries := 0; RenderForm.btnSaveLogClick(nil); AssertEquals(6, s.Seen); AssertFalse('registro', s.Stuck); AssertTrue('registro scritto', FileExists(ChangeFileExt(f, '.log')));
    {$ifdef LCLQt5}
    s.Name := GetTempDir + 'però.v2'; s.Press(RenderForm.btnBrowse); AssertEquals('formato di prima', s.Name + '.png', RenderForm.txtFilename.Text); s.Name := GetTempDir + 'scelta.webp'; s.Press(RenderForm.btnBrowse); AssertEquals(s.Name, RenderForm.txtFilename.Text); AssertEquals(ImageFormatNames[ifWebP], RenderForm.cbFormat.Text);
    s.Name := GetTempDir + 'punti'; s.Press(RenderForm.btnRaw); AssertEquals(s.Name + '.aporender', RenderForm.txtRaw.Text);
    {$endif}
    AssertEquals('', LastError);
  finally s.Free; StopRender; DeleteFile(ChangeFileExt(f, '.log')); renderFileFormat := Ord(ifPNG); end;
end;

{$ifdef LCLQt5}
function FolderFor(const name: string): string; begin Result := GetTempDir + name + PathDelim; ForceDirectories(Result); end;
{$endif}

// l'immagine si può mandare altrove mentre calcola; il RAW la segue, se non è stato scelto
procedure TTestRendering.ImageNameWhileItRenders;
{$ifdef LCLQt5}
var f, g, d: string; s: TSavePresser; t: TextFile;
begin
  f := GetTempDir + 'prima.png'; d := FolderFor('altrove'); g := d + 'dopo.webp'; LastError := ''; ConfirmStopRender := False; s := TSavePresser.Create(nil);
  try
    AssignFile(t, d + 'occupato.png'); Rewrite(t); WriteLn(t, 'mio'); CloseFile(t);
    PrepareRender(f, 400, 300, 2000); RenderForm.chkRaw.Checked := True; RenderForm.btnRender.Click; Pump(200); AssertTrue('in corso', RenderForm.Renderer <> nil); AssertTrue('si può', RenderForm.btnBrowse.Enabled); AssertFalse('non si scrive', RenderForm.txtFilename.Enabled);
    s.Name := d + 'occupato.png'; s.Yes := False; s.Press(RenderForm.btnBrowse); AssertEquals('chiede', 1, s.Questions); AssertEquals('No: resta', f, RenderForm.txtFilename.Text); s.Leave := True; s.Press(RenderForm.btnBrowse); AssertEquals(2, s.Questions); AssertEquals('senza risposta resta', f, RenderForm.txtFilename.Text); s.Leave := False; AssertEquals(f, RenderForm.Filename);
    s.Name := g; s.Press(RenderForm.btnBrowse); AssertFalse(s.Stuck); AssertTrue('ancora in corso', RenderForm.Renderer <> nil); AssertEquals(g, RenderForm.txtFilename.Text); AssertEquals(ChangeFileExt(g, '.aporender'), RenderForm.txtRaw.Text); AssertEquals(ChangeFileExt(g, '.aporender'), RenderForm.Renderer.RawFile);
    s.Yes := True; s.Name := d + 'occupato.png'; s.Press(RenderForm.btnBrowse); AssertEquals(3, s.Questions); AssertEquals('Sì', s.Name, RenderForm.txtFilename.Text); s.Name := g; s.Press(RenderForm.btnBrowse); AssertEquals(g, RenderForm.txtFilename.Text);
    AssertTrue('finisce', RenderEnds(90000)); AssertTrue(RenderForm.Output.Text, FileExists(g)); AssertTrue('RAW', FileExists(ChangeFileExt(g, '.aporender'))); AssertFalse('il primo', FileExists(f)); AssertFalse('il primo RAW', FileExists(ChangeFileExt(f, '.aporender'))); AssertEquals(4, SizeOf_(d + 'occupato.png')); AssertEquals('', LastError);
  finally s.Free; StopRender; DeleteFile(g); DeleteFile(ChangeFileExt(g, '.aporender')); DeleteFile(d + 'occupato.png'); RemoveDir(d); renderFileFormat := Ord(ifPNG); end;
end;
{$else}
begin AssertTrue(True); end;
{$endif}

// il RAW va nel file scelto, e l'immagine nel suo; se cambia l'immagine la scelta resta
procedure TTestRendering.RawWhereTheUserWants;
var f, d, h, near: string; r: TPartialRender;
begin
  f := GetTempDir + 'quadro.png'; near := ChangeFileExt(f, '.aporender'); d := GetTempDir + 'grezzi' + PathDelim; ForceDirectories(d); h := d + 'i punti.aporender'; LastError := '';
  try
    DeleteFile(near); PrepareRender(f, 300, 200, 20); RenderForm.chkRaw.Checked := False; AssertFalse('spento', RenderForm.txtRaw.Enabled); AssertEquals('accanto', near, RenderForm.txtRaw.Text); RenderForm.chkRaw.Checked := True; AssertTrue(RenderForm.txtRaw.Enabled);
    RenderForm.txtFilename.Text := GetTempDir + 'altro.png'; AssertEquals('la segue', GetTempDir + 'altro.aporender', RenderForm.txtRaw.Text);
    RenderForm.txtRaw.Text := d + 'i punti'; RenderForm.txtRawExit(nil); AssertEquals(h, RenderForm.txtRaw.Text); RenderForm.txtFilename.Text := f; AssertEquals('scelto', h, RenderForm.txtRaw.Text); Photograph(RenderForm, '-raw-altrove');
    RenderForm.btnRender.Click; AssertTrue(RenderEnds(20000)); AssertTrue('immagine', FileExists(f)); AssertTrue(RenderForm.Output.Text, FileExists(h)); AssertFalse('accanto no', FileExists(near)); AssertTrue(Pos(h, RenderForm.Output.Text) > 0); r := TPartialRender.Create(h); AssertTrue('intero', r.Whole); r.Free;
    // svuotando la casella torna accanto all'immagine
    RenderForm.txtRaw.Text := ''; RenderForm.txtRawExit(nil); AssertEquals(near, RenderForm.txtRaw.Text); AssertEquals('', LastError);
  finally StopRender; DeleteFile(f); DeleteFile(h); DeleteFile(near); RemoveDir(d); end;
end;

// anche il file del RAW si sceglie mentre calcola, e sceglierlo basta per salvarlo
procedure TTestRendering.RawNameWhileItRenders;
{$ifdef LCLQt5}
var f, h, d: string; s: TSavePresser;
begin
  f := GetTempDir + 'corsa.png'; d := FolderFor('grezzi2'); h := d + 'corsa mia.aporender'; LastError := ''; ConfirmStopRender := False; s := TSavePresser.Create(nil);
  try
    PrepareRender(f, 400, 300, 1200); RenderForm.chkRaw.Checked := False; RenderForm.btnRender.Click; Pump(200); AssertTrue('in corso', RenderForm.Renderer <> nil); AssertTrue(RenderForm.btnRaw.Enabled);
    s.Name := h; s.Press(RenderForm.btnRaw); AssertFalse(s.Stuck); AssertTrue('ancora in corso', RenderForm.Renderer <> nil); AssertTrue('si salva', RenderForm.chkRaw.Checked); AssertEquals(h, RenderForm.txtRaw.Text); AssertEquals(0, s.Questions);
    AssertTrue('finisce', RenderEnds(90000)); AssertTrue(FileExists(f)); AssertTrue(RenderForm.Output.Text, FileExists(h)); AssertFalse(FileExists(ChangeFileExt(f, '.aporender'))); AssertEquals('', LastError);
  finally s.Free; StopRender; DeleteFile(f); DeleteFile(h); RemoveDir(d); end;
end;
{$else}
begin AssertTrue(True); end;
{$endif}

// «Completa dopo» usa il file scelto, e chi lo riprende ci trova alla fine il RAW intero
procedure TTestRendering.ChosenRawIsResumed;
var f, d, h, near: string; ask: function(done: Integer): THalfChoice; r: TPartialRender;
begin
  ask := AskHalf; AskHalf := GiveAnswer; Answer := hcComplete; f := GetTempDir + 'ripresa.png'; near := ChangeFileExt(f, '.aporender'); DeleteFile(near); d := GetTempDir + 'grezzi3' + PathDelim; ForceDirectories(d); h := d + 'meta.aporender'; LastError := ''; ConfirmStopRender := False;
  try
    PrepareRender(f, 400, 300, 1500); RenderForm.chkRaw.Checked := True; RenderForm.txtRaw.Text := h; RenderForm.btnRender.Click; WaitProgress; RenderForm.btnHalf.Click; AssertTrue(RenderEnds(10000)); AssertTrue(RenderForm.Output.Text, FileExists(h)); AssertFalse(FileExists(near));
    RenderForm.Close; RenderForm.Show; Pump(50); RenderForm.ResumeHalf(h); AssertTrue('ripreso', RenderForm.Renderer <> nil); AssertEquals(h, RenderForm.txtRaw.Text); AssertTrue(RenderEnds(180000)); AssertTrue(FileExists(f)); AssertTrue('resta', FileExists(h)); AssertFalse(FileExists(near)); r := TPartialRender.Create(h); AssertTrue('intero', r.Whole); r.Free; AssertEquals('', LastError);
  finally AskHalf := ask; StopRender; DeleteFile(f); DeleteFile(h); DeleteFile(near); RemoveDir(d); end;
end;

procedure TTestRendering.NoiseWhileItRenders;
var f, h: string; c: TNoiseCloser; r: TBaseRenderer; a, b: TPicture;
begin
  f := GetTempDir + 'rumore.png'; h := ChangeFileExt(f, '.aporender'); DeleteFile(h); LastError := ''; ConfirmStopRender := False; c := TNoiseCloser.Create(nil); a := TPicture.Create; b := TPicture.Create;
  try
    PrepareRender(f, 300, 200, 6000); RenderForm.chkRaw.Checked := True; RenderForm.btnRender.Click; Pump(200); AssertTrue('partito', RenderForm.Renderer <> nil); c.Method := nmAdaptive; c.OnTimer := c.Look; c.Interval := 60; c.Enabled := True;
    RenderForm.btnNoise.Click; AssertTrue('finestra', c.Seen); AssertFalse('la qualità è decisa', c.QualityOpen); AssertTrue('ancora in corso', RenderForm.Renderer <> nil); AssertTrue('scelto: ' + RenderForm.Output.Text, renderNoise.Method = nmAdaptive); AssertTrue('mostrato', RenderForm.lblNoise.Caption <> TextByKey('noise-method-none'));
    AssertTrue('finisce', RenderEnds(180000)); a.LoadFromFile(f); AssertTrue('RAW: ' + RenderForm.Output.Text, FileExists(h));
    // lo stesso RAW, con e senza
    RenderForm.ResumeHalf(h); AssertTrue('aperto', RenderEnds(20000)); AssertTrue('ritocco', frmPostProcess.Visible); r := frmPostProcess.View.Ready; AssertTrue('il metodo', r.Noise.Method = nmAdaptive); AssertTrue('come dall''inizio', SameBitmap(a.Bitmap, r.GetImage)); AssertEquals('', LastError);
  finally c.Free; a.Free; b.Free; StopRender; renderNoise := DefaultNoise; RenderForm.ShowNoise; DeleteFile(f); DeleteFile(h); end;
end;

// un RAW completo si apre nel ritocco: nulla si ricalcola e l'immagine sul disco non si tocca
procedure TTestRendering.RawIsRetouched;
var f, h: string; t: QWord; first: TBitmap; v: TNoiseWindow; k, density: Integer; when: Int64;
begin
  f := GetTempDir + 'grezzo.png'; h := ChangeFileExt(f, '.aporender'); DeleteFile(h); LastError := ''; first := TBitmap.Create; density := 1500;
  try
    PrepareRender(f, 400, 300, density); RenderForm.PageCtrl.ActivePageIndex := 0; RenderForm.chkRaw.Checked := True; AssertTrue('ricordato', SaveRawRenders); RenderForm.btnRender.Click; AssertTrue(RenderEnds(180000)); AssertTrue(FileExists(f)); AssertTrue(FileExists(h)); AssertFalse('ritocco non chiesto', frmPostProcess.Visible); when := SizeOf_(h);
    DeleteFile(f);
    for k := 0 to 1 do begin
      // anche con poca memoria: le parti stanno sul disco
      RenderForm.cbWidth.Text := '50'; RenderForm.txtDensity.Text := '1'; RenderForm.txtDensityChange(nil); if k = 1 then begin RenderForm.cbMaxMemory.Text := '8'; RenderForm.cbMaxMemory.ItemIndex := RenderForm.cbMaxMemory.Items.Add('8'); end;
      t := GetTickCount64; RenderForm.ResumeHalf(h); AssertTrue('aperto', RenderEnds(20000)); t := GetTickCount64 - t; AssertTrue(Format('%d ms', [t]), t < 4000); AssertTrue('ritocco: ' + RenderForm.Output.Text, frmPostProcess.Visible); AssertFalse('immagine riscritta', FileExists(f)); AssertTrue('il RAW resta', FileExists(h)); AssertEquals(when, SizeOf_(h));
      AssertFalse('ritocco ancora da chiedere', RenderForm.chkPostProcess.Checked); v := frmPostProcess.View; Pump(200); AssertEquals(400, v.Ready.GetImage.Width); AssertEquals('parti', k = 1, v.Ready.NrSlices > 1); first.Assign(v.Reduced); v.cbMethod.ItemIndex := Ord(nmMedian); v.SettingsChange(v.cbMethod); Pump(900); AssertFalse('rumore', SameBitmap(first, v.Reduced));
      frmPostProcess.btnSave.Click; AssertTrue('salvata dal ritocco', FileExists(f)); DeleteFile(f); if k = 0 then Photograph(frmPostProcess, '-raw'); frmPostProcess.Close;
    end;
    AssertEquals('', LastError);
  finally first.Free; if RenderForm.cbMaxMemory.Items.IndexOf('8') >= 0 then RenderForm.cbMaxMemory.Items.Delete(RenderForm.cbMaxMemory.Items.IndexOf('8')); RenderForm.cbMaxMemory.ItemIndex := 0; StopRender; DeleteFile(f); DeleteFile(h); end;
end;

// toni e rumore scelti alla fine del rendering, senza toccare nulla; il RAW se li ricorda
procedure TTestAutoRendering.EverythingAutomatic;
var f, h: string; plain, own: TPicture; p: TPartialRender; t: TTones; n: TNoiseSettings; mode: Integer;
begin
  f := GetTempDir + 'solo.png'; h := ChangeFileExt(f, '.aporender'); DeleteFile(h); LastError := ''; plain := TPicture.Create; own := TPicture.Create;
  try
    for mode := 0 to 2 do begin
      PrepareRender(f, 300, 200, 1); DeleteFile(h); RenderForm.PageCtrl.ActivePageIndex := 0; RenderForm.chkRaw.Checked := True; RenderForm.cbAuto.ItemIndex := mode; RenderForm.cbAutoChange(nil); AssertEquals('ricordata', mode, AutoMode); if mode = 2 then Photograph(RenderForm, '-automatico');
      RenderForm.btnRender.Click; AssertTrue(RenderEnds(180000)); AssertTrue(FileExists(f)); if mode = 0 then begin plain.LoadFromFile(f); Continue; end;
      own.LoadFromFile(f); AssertFalse('l''immagine cambia', SameBitmap(plain.Bitmap, own.Bitmap)); AssertTrue(RenderForm.Output.Text, Pos(TextByKey('auto-noise-chosen'), RenderForm.Output.Text) > 0);
      p := TPartialRender.Create(h); try AssertTrue(NoiseFromText(p['noise'], n)); AssertTrue('nel RAW: ' + RenderForm.Output.Text, n.Active); AssertEquals('toni', mode = 2, t.FromText(p['tones'])); finally p.Free; end;
      // il RAW riaperto ha la stessa immagine e gli stessi valori
      RenderForm.ResumeHalf(h); AssertTrue(RenderEnds(20000)); AssertTrue(frmPostProcess.Visible); AssertTrue(Format('uguale %d: %s / %s', [mode, NoiseToText(n), NoiseToText(frmPostProcess.View.Ready.Noise)]), SameBitmap(own.Bitmap, frmPostProcess.View.Reduced)); if mode = 2 then AssertEquals('gamma', t.Gamma, StrToFloat(frmPostProcess.txtGamma.Text), 1e-6); frmPostProcess.Close; AssertEquals('', LastError);
    end;
  finally plain.Free; own.Free; RenderForm.cbAuto.ItemIndex := 0; RenderForm.cbAutoChange(nil); StopRender; DeleteFile(f); DeleteFile(h); end;
end;

// nel ritocco: solo i toni, o tutto con un tasto
procedure TTestAutoRendering.AutomaticInTheRetouch;
var f: string; v: TNoiseWindow; first: TBitmap; g: string; t: QWord;
begin
  f := GetTempDir + 'tasto.png'; LastError := ''; first := TBitmap.Create;
  try
    PrepareRender(f, 300, 200, 1); RenderForm.chkPostProcess.Checked := True; RenderForm.btnRender.Click; AssertTrue('finisce', RenderEnds(20000)); AssertTrue('ritocco', frmPostProcess.Visible); v := frmPostProcess.View; Pump(200); first.Assign(v.Reduced); g := frmPostProcess.txtBrightness.Text;
    frmPostProcess.txtGamma.Text := '1'; frmPostProcess.btnApply.Click; frmPostProcess.btnTones.Click; AssertFalse('gamma', frmPostProcess.txtGamma.Text = '1'); AssertFalse('toni', SameBitmap(first, v.Reduced)); AssertFalse('solo i toni', v.Noise.Active or v.Choosing); first.Assign(v.Reduced);
    frmPostProcess.btnTones.Click; AssertTrue('la seconda volta non cambia nulla', SameBitmap(first, v.Reduced));
    frmPostProcess.btnAll.Click; AssertTrue('anche il rumore', v.Choosing); t := GetTickCount64; while v.Choosing and (GetTickCount64 - t < 180000) do Pump(50); Pump(1000); Photograph(frmPostProcess, '-tutto'); AssertTrue('rumore: ' + v.lblAuto.Caption, v.Noise.Active); AssertFalse('immagine', SameBitmap(first, v.Reduced));
    // chiuso mentre sceglie
    frmPostProcess.btnAll.Click; Pump(100); frmPostProcess.Close; Pump(200); AssertEquals('', LastError);
  finally first.Free; StopRender; DeleteFile(f); end;
end;

// nel ritocco, senza ricalcolare; si salva cosi', e chiudendo il ritocco si chiude anche la sua finestra
procedure TTestAutoRendering.BackgroundInTheRetouch;
var f: string; v: TNoiseWindow; first: TBitmap; own: TPicture; old: TBackdrop;
begin
  f := GetTempDir + 'fondo.png'; LastError := ''; first := TBitmap.Create; own := TPicture.Create; old := MainCp.backdrop; MainCp.backdrop := DefaultBackdrop;
  try
    PrepareRender(f, 300, 200, 20); RenderForm.chkPostProcess.Checked := True; RenderForm.btnRender.Click; AssertTrue('finisce', RenderEnds(20000)); AssertTrue('ritocco', frmPostProcess.Visible); v := frmPostProcess.View; Pump(200); first.Assign(v.Reduced);
    frmPostProcess.btnBackdrop.Click; AssertTrue(BackdropWindow.Visible); BackdropWindow.Panel.btnAuto.Click; Pump(300); AssertFalse('cambiato', SameBitmap(first, v.Reduced)); AssertFalse('il flame no', MainCp.backdrop.Active); Photograph(frmPostProcess, '-sfondo');
    frmPostProcess.btnSave.Click; own.LoadFromFile(f); AssertTrue('salvato', SameBitmap(own.Bitmap, v.Reduced)); BackdropWindow.Panel.btnReset.Click; Pump(300); AssertTrue('come prima', SameBitmap(first, v.Reduced)); BackdropWindow.Panel.Sliders[bpLight].Position := 50; frmPostProcess.Close; Pump(500); AssertFalse('chiusa anche lei', BackdropWindow.Visible); AssertEquals('', LastError);
  finally first.Free; own.Free; MainCp.backdrop := old; StopRender; DeleteFile(f); end;
end;

// solo i valori dell'algoritmo impostato; senza un algoritmo lo dice e il rendering finisce lo stesso
procedure TTestAutoRendering.AutomaticAmount;
var f, h: string; p: TPartialRender; n, old: TNoiseSettings; k: Integer;
begin
  f := GetTempDir + 'quanta.png'; h := ChangeFileExt(f, '.aporender'); LastError := ''; old := renderNoise;
  try
    for k := 0 to 1 do begin
      PrepareRender(f, 300, 200, 1); if k = 1 then begin renderNoise.Method := nmNonLocal; renderNoise.Params[npStrength] := 100; end; DeleteFile(h); RenderForm.chkRaw.Checked := True; RenderForm.cbAuto.ItemIndex := 3; RenderForm.cbAutoChange(nil); AssertEquals(3, AutoMode); RenderForm.Output.Clear; RenderForm.btnRender.Click; AssertTrue(RenderEnds(180000)); AssertTrue(FileExists(f));
      AssertEquals('niente da regolare', k = 0, Pos(TextByKey('auto-amount-nothing'), RenderForm.Output.Text) > 0); AssertEquals(k = 1, Pos(TextByKey('auto-noise-chosen'), RenderForm.Output.Text) > 0);
      p := TPartialRender.Create(h); try AssertTrue(NoiseFromText(p['noise'], n)); finally p.Free; end; AssertTrue(n.Method = renderNoise.Method); if k = 1 then begin AssertTrue('trovati', n.Params[npStrength] <> 100); AssertEquals('quelli delle opzioni restano', 100, renderNoise.Params[npStrength]); AssertTrue(RenderForm.Output.Text, Pos(Copy(TextByKey('auto-noise-removed'), 1, 8), RenderForm.Output.Text) > 0); end;
    end;
    AssertEquals('', LastError);
  finally renderNoise := old; RenderForm.cbAuto.ItemIndex := 0; RenderForm.cbAutoChange(nil); StopRender; DeleteFile(f); DeleteFile(h); end;
end;

// deciso mentre calcola; interrotto e ripreso, sceglie alla fine
procedure TTestAutoRendering.AutomaticDecidedLater;
var f, h: string; ask: function(done: Integer): THalfChoice;
begin
  f := GetTempDir + 'dopo.png'; h := ChangeFileExt(f, '.aporender'); DeleteFile(h); LastError := ''; ConfirmStopRender := False; ask := AskHalf; AskHalf := GiveAnswer; Answer := hcComplete;
  try
    PrepareRender(f, 300, 200, 6000); RenderForm.btnRender.Click; WaitProgress; AssertTrue('si può ancora', RenderForm.cbAuto.Enabled); RenderForm.cbAuto.ItemIndex := 2; RenderForm.cbAutoChange(nil); AssertEquals(2, RenderForm.cbAuto.ItemIndex); RenderForm.btnHalf.Click; AssertTrue(RenderEnds(10000)); AssertTrue(FileExists(h));
    RenderForm.cbAuto.ItemIndex := 0; RenderForm.cbAutoChange(nil); RenderForm.ResumeHalf(h); AssertTrue('finisce', RenderEnds(240000)); AssertTrue(FileExists(f)); AssertTrue(RenderForm.Output.Text, Pos(Copy(TextByKey('auto-tones-chosen'), 1, 10), RenderForm.Output.Text) > 0); AssertEquals('', LastError);
  finally AskHalf := ask; RenderForm.cbAuto.ItemIndex := 0; RenderForm.cbAutoChange(nil); StopRender; DeleteFile(f); DeleteFile(h); end;
end;

// uno parziale: si finisce, si ritocca così com'è, o niente
procedure TTestRendering.PartialRawAsks;
var f, h: string; ask: function(done: Integer): THalfChoice; quality: Integer;
begin
  f := GetTempDir + 'parziale.png'; h := ChangeFileExt(f, '.aporender'); DeleteFile(h); LastError := ''; ask := AskHalf; AskHalf := GiveAnswer; ConfirmStopRender := False; quality := JPEGQuality;
  try
    PrepareRender(f, 300, 200, 6000); RenderForm.btnRender.Click; WaitProgress; RenderForm.btnHalf.Click; AssertTrue(RenderEnds(10000)); AssertTrue(FileExists(h));
    JPEGQuality := 33; Asked := -1; Answer := hcNothing; RenderForm.ResumeHalf(h); AssertTrue('niente', RenderForm.Renderer = nil); AssertTrue(IntToStr(Asked), (Asked > 0) and (Asked < 100)); AssertEquals('impostazioni intatte', 33, JPEGQuality); AssertTrue(FileExists(h));
    Answer := hcRetouch; RenderForm.ResumeHalf(h); AssertTrue(RenderEnds(10000)); AssertTrue('ritocco', frmPostProcess.Visible); AssertFalse('immagine', FileExists(f)); AssertTrue('resta per finirlo', FileExists(h)); AssertTrue(frmPostProcess.View.Ready.CanUpdate); AssertFalse(frmPostProcess.View.Ready.AllPoints); frmPostProcess.Close;
    // finito, con il RAW al posto di quello parziale
    Answer := hcComplete; RenderForm.chkRaw.Checked := True; RenderForm.ResumeHalf(h); AssertTrue(RenderEnds(180000)); AssertTrue('immagine', FileExists(f)); AssertTrue('RAW al suo posto', FileExists(h)); AssertFalse(frmPostProcess.Visible); Asked := -1; RenderForm.ResumeHalf(h); AssertTrue(RenderEnds(10000)); AssertEquals('ora è completo', -1, Asked); AssertTrue(frmPostProcess.Visible); AssertEquals('', LastError);
  finally AskHalf := ask; StopRender; JPEGQuality := quality; DeleteFile(f); DeleteFile(h); end;
end;

procedure TTestRendering.RawFromTheOpenCommand;
var f, h, name: string;
begin
  f := GetTempDir + 'apri.png'; h := ChangeFileExt(f, '.aporender'); DeleteFile(h); LastError := '';
  try
    PrepareRender(f, 200, 150, 20); RenderForm.chkRaw.Checked := True; RenderForm.btnRender.Click; AssertTrue(RenderEnds(20000)); RenderForm.Close; name := MainForm.Caption;
    MainForm.OpenRaw(h); AssertTrue(RenderEnds(20000)); AssertTrue(frmPostProcess.Visible); AssertEquals('il file dei flame resta aperto', name, MainForm.Caption); AssertEquals('', LastError);
  finally StopRender; DeleteFile(f); DeleteFile(h); end;
end;

// ripreso e poi interrotto tenendo l'immagine incompleta: ciò che era salvato non va perso
procedure TTestRendering.InterruptedKeepsItsFile;
var f, h: string; keep: Boolean; p: TPartialRender; ask: function(done: Integer): THalfChoice;
begin
  f := GetTempDir + 'interrotto.png'; h := ChangeFileExt(f, '.aporender'); DeleteFile(h); LastError := ''; keep := SaveIncompleteRenders; ConfirmStopRender := False; ask := AskHalf; AskHalf := GiveAnswer; Answer := hcComplete;
  try
    PrepareRender(f, 300, 200, 6000); RenderForm.btnRender.Click; WaitProgress; RenderForm.btnHalf.Click; AssertTrue(RenderEnds(10000)); SaveIncompleteRenders := True;
    RenderForm.ResumeHalf(h); Pump(300); AssertTrue(RenderForm.Renderer <> nil); RenderForm.btnCancel.Click; AssertTrue(RenderEnds(10000)); AssertTrue('immagine incompleta', FileExists(f)); AssertTrue('il file a metà', FileExists(h));
    // e con la casella, il RAW di ciò che c'è
    DeleteFile(f); DeleteFile(h); RenderForm.chkRaw.Checked := True; RenderForm.btnRender.Click; WaitProgress; RenderForm.btnCancel.Click; AssertTrue(RenderEnds(10000)); AssertTrue('RAW parziale', FileExists(h)); p := TPartialRender.Create(h); try AssertFalse(p.Whole); AssertTrue(p.Even); finally p.Free; end; AssertTrue(RenderForm.Output.Text, Pos(Format(TextByKey('render-raw-savedpart'), [h, SizeOf_(h) div 1024]), RenderForm.Output.Text) > 0); AssertEquals('', LastError);
  finally SaveIncompleteRenders := keep; AskHalf := ask; StopRender; DeleteFile(f); DeleteFile(h); end;
end;

// il rendering ripreso ha il suo sfondo; la scelta dell'utente per i prossimi non cambia
procedure TTestRendering.ResumedKeepsTheChoices;
var f, h: string; was: Integer;
begin
  f := GetTempDir + 'scelte.png'; h := ChangeFileExt(f, '.aporender'); DeleteFile(h); LastError := ''; was := PNGTransparency; PNGTransparency := 1; ConfirmStopRender := False;
  try
    PrepareRender(f, 200, 150, 30); RenderForm.txtFilenameChange(nil); AssertTrue(RenderForm.chkTransparent.Checked); RenderForm.chkRaw.Checked := True; RenderForm.btnRender.Click; AssertTrue(RenderEnds(20000)); PNGTransparency := 0; RenderForm.txtFilenameChange(nil); AssertFalse(RenderForm.chkTransparent.Checked);
    RenderForm.ResumeHalf(h); AssertTrue('la sua', RenderForm.chkTransparent.Checked); AssertTrue(RenderEnds(20000)); AssertTrue(frmPostProcess.Visible); AssertTrue(frmPostProcess.View.Ready.GetTransparentImage <> nil); AssertFalse('quella dell''utente', RenderForm.chkTransparent.Checked); AssertEquals(0, PNGTransparency); AssertEquals('', LastError);
  finally PNGTransparency := was; StopRender; DeleteFile(f); DeleteFile(h); end;
end;

// memoria limitata e ritocco insieme: i contatori stanno su disco e le opzioni del rumore funzionano lo stesso
procedure TTestRendering.RetouchWithLittleMemory;
var f: string; v: TNoiseWindow; first: TBitmap;
begin
  f := GetTempDir + 'poca.png'; LastError := ''; first := TBitmap.Create;
  try
    PrepareRender(f, 1200, 900, 1); RenderForm.txtOversample.Text := '2'; RenderForm.txtOversampleChange(nil); RenderForm.chkPostProcess.Checked := True; Pump(100); AssertFalse('la memoria basta', Pos(TextByKey('common-trace-slices'), RenderForm.lblMemory.Caption) > 0);
    RenderForm.cbMaxMemory.ItemIndex := 3; RenderForm.cbMaxMemoryChange(nil); AssertTrue('ritocco permesso', RenderForm.chkPostProcess.Enabled); AssertTrue(RenderForm.cbMaxMemory.Text, StrToInt(RenderForm.cbMaxMemory.Text) < 200); RenderForm.PageCtrl.ActivePageIndex := 0; Photograph(RenderForm, '-fette');
    AssertTrue(RenderForm.lblMemory.Caption, RenderForm.FSlices > 1); AssertTrue('dice il limite: ' + RenderForm.lblMemory.Caption, Pos(' 128', RenderForm.lblMemory.Caption) > 0); RenderForm.btnRender.Click; AssertTrue('finisce', RenderEnds(180000)); AssertTrue('ritocco: ' + RenderForm.Output.Text, frmPostProcess.Visible); v := frmPostProcess.View; Pump(200); AssertTrue(v.Ready <> nil); AssertTrue(v.Ready.NrSlices > 1); AssertTrue(v.Ready.CanUpdate);
    first.Assign(v.Reduced); AssertEquals(1200, first.Width); v.cbMethod.ItemIndex := Ord(nmMedian); v.SettingsChange(v.cbMethod); Pump(1500); AssertFalse('rumore non ridotto', SameBitmap(first, v.Reduced)); AssertEquals('', LastError);
  finally frmPostProcess.Close; first.Free; RenderForm.cbMaxMemory.ItemIndex := 0; RenderForm.chkPostProcess.Checked := False; RenderForm.txtOversample.Text := '1'; RenderForm.Close; DeleteFile(f); end;
end;

procedure TTestRendering.FineTexturesInTheWindow;
var f: string;
begin
  f := GetTempDir + 'fine.png';
  try
    FineTexturesOn := True; RenderForm.cp.Copy(MainCp); RenderForm.Filename := f; RenderForm.Show; Pump(100); AssertEquals('si può', FineLevel > 0, RenderForm.chkFine.Enabled); if FineLevel = 0 then exit;
    AssertTrue('acceso', RenderForm.chkFine.Checked); AssertTrue('spiegazione', RenderForm.chkFine.Hint <> ''); RenderForm.PageCtrl.ActivePageIndex := 0; Photograph(RenderForm, '-trame');
    RenderForm.chkFine.Checked := False; AssertFalse('spento', FineTexturesOn); SaveSettings; FineTexturesOn := True; ReadSettings; AssertFalse('ricordato', FineTexturesOn); RenderForm.Close; RenderForm.Show; Pump(50); AssertFalse('anche dopo', RenderForm.chkFine.Checked);
    RenderForm.chkFine.Checked := True; AssertTrue('riacceso', FineTexturesOn); RenderForm.cbWidth.Text := '200'; RenderForm.txtDensity.Text := '40'; RenderForm.btnRender.Click; AssertTrue('finisce', RenderEnds(60000)); AssertTrue('immagine', FileExists(f)); AssertEquals('', LastError);
  finally FineTexturesOn := True; SaveSettings; RenderForm.Close; DeleteFile(f); end;
end;

procedure TTestRendering.ThreadsInTheOptions;
var a, b: Integer;
begin
  a := NrTreads; b := NrPreviewThreads;
  try
    NrTreads := 0; NrPreviewThreads := 0; OptionsForm.Show; Pump(100); AssertEquals(0, OptionsForm.cbNrTheads.ItemIndex); AssertTrue(Pos(IntToStr(ProcessorCount), OptionsForm.cbPreviewThreads.Text) > 0); TTabSheet(OptionsForm.cbPreviewThreads.Parent).PageControl.ActivePage := TTabSheet(OptionsForm.cbPreviewThreads.Parent); Photograph(OptionsForm, '-thread');
    AssertEquals('senza limite', 100, OptionsForm.edMaxCpu.Value); OptionsForm.edMaxCpu.Value := 50;
    OptionsForm.cbNrTheads.ItemIndex := 3; OptionsForm.cbPreviewThreads.ItemIndex := 2; OptionsForm.btnOK.Click; Pump(100); AssertEquals('rendering', 3, NrTreads); AssertEquals('anteprime', 2, NrPreviewThreads);
    AssertEquals('CPU', 50, MaxCpu); SaveSettings; NrTreads := 9; NrPreviewThreads := 9; SetMaxCpu(100); ReadSettings; AssertEquals('salvato', 3, NrTreads); AssertEquals('salvato', 2, NrPreviewThreads); AssertEquals('salvato', 50, MaxCpu);
    OptionsForm.Show; Pump(50); AssertEquals(3, OptionsForm.cbNrTheads.ItemIndex); AssertEquals(2, OptionsForm.cbPreviewThreads.ItemIndex); OptionsForm.Close;
  finally NrTreads := a; NrPreviewThreads := b; SetMaxCpu(100); SaveSettings; end;
end;

procedure RegisterGuiTests;
var s: TTestSuite; i: Integer;
begin
  s := TTestSuite.Create('Interfaccia');
  s.AddTest(TFormCase.CreateFor(MainForm));
  s.AddTestSuiteFromClass(TTestGui);
  GetTestRegistry.AddTest(s);
  s := TTestSuite.Create('Rendering'); s.AddTest(TFormCase.CreateFor(MainForm)); s.AddTestSuiteFromClass(TTestRendering); GetTestRegistry.AddTest(s);
  s := TTestSuite.Create('RenderingAutomatico'); s.AddTest(TFormCase.CreateFor(MainForm)); s.AddTestSuiteFromClass(TTestAutoRendering); GetTestRegistry.AddTest(s);
  s := TTestSuite.Create('Editor'); s.AddTest(TFormCase.CreateFor(MainForm)); s.AddTestSuiteFromClass(TTestEditor); s.AddTestSuiteFromClass(TTestImagesEditor); GetTestRegistry.AddTest(s);
  s := TTestSuite.Create('Annulla'); s.AddTest(TFormCase.CreateFor(MainForm)); s.AddTestSuiteFromClass(TTestUndo); GetTestRegistry.AddTest(s);
  s := TTestSuite.Create('Finestre');
  for i := 0 to Screen.CustomFormCount - 1 do
    if (Screen.CustomForms[i] is TForm) and not (Screen.CustomForms[i] is TSplashWindow) then
      s.AddTest(TFormCase.CreateFor(TForm(Screen.CustomForms[i])));
  GetTestRegistry.AddTest(s);
end;
initialization
  Sink := TErrorSink.Create;
end.
