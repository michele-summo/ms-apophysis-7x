{ Test dell'interfaccia: le finestre si aprono e l'anteprima viene calcolata e mostrata. }
unit testgui;
{$mode delphi}{$H+}
interface
uses Classes, SysUtils, Registry, RndFlame, XFormMan, Math, ImgList, IntfGraphics, FPImage, TypInfo, Forms, FormLayout, Controls, StdCtrls, ComCtrls, Buttons, ExtCtrls, Menus, Graphics, LCLIntf, fpcunit, testregistry, ScanBuf,
  Main, Tracer, About, Adjust, Browser, Editor, FormExport, formPostProcess, FormRender, Fullscreen, ImageColoring,
  LoadTracker, Mutate, Options, Save, SavePreset, SplashForm, Template, Curves, Global, varGenericPlugin,
  Translation, NoiseForm, ReactionForm, ColorReactions, ControlPoint, Settings, testengine, NoiseReduction, RenderingInterface, RenderingImplementation, Icons, ImageFormats;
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
    procedure NoiseInTheRetouchWindow;
    procedure ReactionWindow;
    procedure GroupInTheEditor;
    procedure IconsAreDrawn;
    procedure AdjustTabsAreWhole;
    procedure ColorsInAdjust;
    procedure NewFlamesAreWide;
  end;
  TTestRendering = class(TTestCase)
  published
    procedure RenderToFile;
    procedure RememberedValuesAreUsed;
    procedure RenderFormats;
    procedure PauseInTheRenderWindow;
    procedure HalfDoneInTheRenderWindow;
    procedure RetouchWithLittleMemory;
    procedure ThreadsInTheOptions;
  end;
  TTestEditor = class(TTestCase)
  published
    procedure FinalTransformOnlyWhenOn;
    procedure RandomFlamesHaveNoFinal;
    procedure VariationsAreListed;
    procedure ListsFillTheirPage;
    procedure UnusedVariationsAreHidden;
    procedure VariationTextIsReadable;
    procedure SavedPlaceFollowsTheScale;
  end;
procedure CreateForms;
procedure Pump(ms: Integer);
procedure Photograph(f: TForm; const suffix: string = '');
procedure RegisterGuiTests;
implementation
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
    w.cbMethod.ItemIndex := 2; w.SettingsChange(w.cbMethod); w.Sliders[npStrength].Position := 70; Pump(300);
    w.cbMethod.ItemIndex := 1; w.SettingsChange(w.cbMethod); AssertFalse('parametro di un altro', w.Sliders[npStrength].Visible); AssertTrue(w.Sliders[npPoints].Visible);
    w.Sliders[npPoints].Position := 40; w.Sliders[npSpread].Position := 12; w.tbSpeckles.Position := 30; Pump(500);
    AssertEquals(40, w.Noise.Params[npPoints]); AssertEquals(12, w.Noise.Params[npSpread]); AssertEquals(30, w.Noise.Speckles);
    AssertTrue(w.btnReset.Enabled); AssertTrue(Pos('30', NoiseSummary(w.Noise)) > 0);
    // 2D e 3D
    AssertTrue('profondita non calcolata', w.Ready.DepthsKnown); b.Assign(w.Reduced);
    w.cbSpace.ItemIndex := 1; w.SettingsChange(w.cbSpace); Pump(600); AssertTrue(w.tbTolerance.Visible); AssertFalse('3D uguale a 2D', SameBitmap(b, w.Reduced));
    AssertTrue(Pos('3D', NoiseSummary(w.Noise)) > 0);
    for m := 0 to 3 do begin w.cbZoom.ItemIndex := m; w.ZoomChange(nil); Pump(60); end;
    w.cbMethod.ItemIndex := 3; w.SettingsChange(w.cbMethod); Pump(600); Photograph(w, '-lines');
    w.cbMethod.ItemIndex := 1; w.SettingsChange(w.cbMethod); w.btnReset.Click; Pump(400);
    AssertEquals(16, w.Noise.Params[npPoints]); AssertTrue(w.Noise.Method = nmAdaptive); AssertFalse(w.btnReset.Enabled); AssertFalse(w.tbTolerance.Visible);
    w.cbMethod.ItemIndex := 2; w.SettingsChange(w.cbMethod); AssertEquals('gli altri non cambiano', 70, w.Sliders[npStrength].Position); Pump(400);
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
var w: TReactionWindow; b: TBitmap; m: Integer; f: TStringList; cp: TControlPoint; p: TReactionParam;
begin
  f := TStringList.Create; f.LoadFromFile(ExtractFilePath(GetEnvironmentVariable('APO_FLAME')) + 'gruppi.flame');
  cp := ParseFlame(Copy(f.Text, Pos('<flame ', f.Text), Pos('</flame>', f.Text) + 8 - Pos('<flame ', f.Text))); f.Free;
  w := TReactionWindow.Create(Application); b := TBitmap.Create; LastError := '';
  try
    AssertTrue(cp.HasReactions); cp.reactions := DefaultReactions; w.StartPreview(cp, 320, 320); w.Show; WaitFor(w);
    AssertTrue('senza reazioni resta l''originale', SameBitmap(w.Original, w.Changed));
    AssertEquals(2, w.lbTransforms.Items.Count); AssertEquals(2, w.lbGroups.Items.Count); AssertEquals(21, w.cbMode.Items.Count); AssertEquals('il piu'' alto', 1, w.Group); AssertEquals(0, w.cbMode.ItemIndex);
    for m := 1 to w.cbMode.Items.Count - 1 do begin
      b.Assign(w.Changed); w.cbMode.ItemIndex := m; w.SettingsChange(w.cbMode); Pump(260);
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

function RenderEnds(ms: Integer): Boolean;
var t: QWord;
begin t := GetTickCount64; repeat Pump(20) until (RenderForm.Renderer = nil) or (GetTickCount64 - t > QWord(ms)); Result := RenderForm.Renderer = nil; end;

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
var k: Integer; low, list: TControl; page: TWinControl;
begin
  EditForm.Show; EditForm.UpdateDisplay; Pump(100);
  try
    // ogni valore e' nella riga del suo nome
    for k := 0 to NRVAR - 1 do AssertEquals(VarNames(k), EditForm.VEVars.Cells[0, k + 1]);
    for k := 0 to GetNrVariableNames - 1 do AssertEquals(GetVariableNameAt(k), EditForm.vleVariables.Cells[0, k + 1]);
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

procedure TTestEditor.UnusedVariationsAreHidden;
var i, used, shown: Integer;
  procedure Count;
  var k: Integer;
  begin
    shown := 0; for k := 1 to EditForm.VEVars.RowCount - 1 do if EditForm.VEVars.RowHeights[k] > 0 then Inc(shown);
  end;
begin
  EditForm.Show; EditForm.UpdateDisplay; EditForm.PageControl.ActivePage := EditForm.tabVariations; Pump(100);
  used := 0; for i := 0 to NRVAR - 1 do if MainCp.xform[EditForm.cbTransforms.ItemIndex].GetVariation(i) <> 0 then Inc(used);
  AssertTrue(used > 0);
  try
    Count; AssertEquals('tutte', NRVAR, shown);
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

// «Completa dopo», e poi «Riprendi»: anche dopo aver cambiato le impostazioni della finestra
procedure TTestRendering.HalfDoneInTheRenderWindow;
var f, h: string; p: TPicture; k: Integer;
begin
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
    AssertTrue('finisce', RenderEnds(60000)); AssertTrue('immagine', FileExists(f)); AssertFalse('il file a metà resta', FileExists(h)); p.LoadFromFile(f); AssertEquals(400, p.Width); AssertEquals(300, p.Height);
    Photograph(RenderForm, '-ripreso'); AssertEquals('', LastError);
  finally p.Free; if RenderForm.Renderer <> nil then begin RenderForm.btnCancel.Click; RenderEnds(5000); end; RenderForm.Close; DeleteFile(f); DeleteFile(h); end;
end;

// memoria limitata e ritocco insieme: i contatori stanno su disco e le opzioni del rumore funzionano lo stesso
procedure TTestRendering.RetouchWithLittleMemory;
var f: string; v: TNoiseWindow; first: TBitmap;
begin
  f := GetTempDir + 'poca.png'; LastError := ''; first := TBitmap.Create;
  try
    PrepareRender(f, 1200, 900, 1); RenderForm.txtOversample.Text := '2'; RenderForm.txtOversampleChange(nil); RenderForm.chkPostProcess.Checked := True; Pump(100); AssertFalse('la memoria basta', Pos(TextByKey('common-trace-slices'), RenderForm.lblMemory.Caption) > 0);
    RenderForm.cbMaxMemory.ItemIndex := 3; RenderForm.cbMaxMemoryChange(nil); AssertTrue('ritocco permesso', RenderForm.chkPostProcess.Enabled); AssertTrue(RenderForm.cbMaxMemory.Text, StrToInt(RenderForm.cbMaxMemory.Text) < 200); RenderForm.PageCtrl.ActivePageIndex := 0; Photograph(RenderForm, '-fette');
    AssertTrue(RenderForm.lblMemory.Caption, RenderForm.FSlices > 1); AssertTrue('dice il limite: ' + RenderForm.lblMemory.Caption, Pos(' 128', RenderForm.lblMemory.Caption) > 0); RenderForm.btnRender.Click; AssertTrue('finisce', RenderEnds(60000)); AssertTrue('ritocco: ' + RenderForm.Output.Text, frmPostProcess.Visible); v := frmPostProcess.View; Pump(200); AssertTrue(v.Ready <> nil); AssertTrue(v.Ready.NrSlices > 1); AssertTrue(v.Ready.CanUpdate);
    first.Assign(v.Reduced); AssertEquals(1200, first.Width); v.cbMethod.ItemIndex := Ord(nmMedian); v.SettingsChange(v.cbMethod); Pump(1500); AssertFalse('rumore non ridotto', SameBitmap(first, v.Reduced)); AssertEquals('', LastError);
  finally frmPostProcess.Close; first.Free; RenderForm.cbMaxMemory.ItemIndex := 0; RenderForm.chkPostProcess.Checked := False; RenderForm.txtOversample.Text := '1'; RenderForm.Close; DeleteFile(f); end;
end;

procedure TTestRendering.ThreadsInTheOptions;
var a, b: Integer;
begin
  a := NrTreads; b := NrPreviewThreads;
  try
    NrTreads := 0; NrPreviewThreads := 0; OptionsForm.Show; Pump(100); AssertEquals(0, OptionsForm.cbNrTheads.ItemIndex); AssertTrue(Pos(IntToStr(ProcessorCount), OptionsForm.cbPreviewThreads.Text) > 0); TTabSheet(OptionsForm.cbPreviewThreads.Parent).PageControl.ActivePage := TTabSheet(OptionsForm.cbPreviewThreads.Parent); Photograph(OptionsForm, '-thread');
    OptionsForm.cbNrTheads.ItemIndex := 3; OptionsForm.cbPreviewThreads.ItemIndex := 2; OptionsForm.btnOK.Click; Pump(100); AssertEquals('rendering', 3, NrTreads); AssertEquals('anteprime', 2, NrPreviewThreads);
    SaveSettings; NrTreads := 9; NrPreviewThreads := 9; ReadSettings; AssertEquals('salvato', 3, NrTreads); AssertEquals('salvato', 2, NrPreviewThreads);
    OptionsForm.Show; Pump(50); AssertEquals(3, OptionsForm.cbNrTheads.ItemIndex); AssertEquals(2, OptionsForm.cbPreviewThreads.ItemIndex); OptionsForm.Close;
  finally NrTreads := a; NrPreviewThreads := b; SaveSettings; end;
end;

procedure RegisterGuiTests;
var s: TTestSuite; i: Integer;
begin
  s := TTestSuite.Create('Interfaccia');
  s.AddTest(TFormCase.CreateFor(MainForm));
  s.AddTestSuiteFromClass(TTestGui);
  GetTestRegistry.AddTest(s);
  s := TTestSuite.Create('Rendering'); s.AddTest(TFormCase.CreateFor(MainForm)); s.AddTestSuiteFromClass(TTestRendering); GetTestRegistry.AddTest(s);
  s := TTestSuite.Create('Editor'); s.AddTest(TFormCase.CreateFor(MainForm)); s.AddTestSuiteFromClass(TTestEditor); GetTestRegistry.AddTest(s);
  s := TTestSuite.Create('Finestre');
  for i := 0 to Screen.CustomFormCount - 1 do
    if (Screen.CustomForms[i] is TForm) and not (Screen.CustomForms[i] is TSplashWindow) then
      s.AddTest(TFormCase.CreateFor(TForm(Screen.CustomForms[i])));
  GetTestRegistry.AddTest(s);
end;
initialization
  Sink := TErrorSink.Create;
end.
