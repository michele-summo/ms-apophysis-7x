{ Test del motore: copia, lettura e scrittura delle fractali, rendering. }
unit testengine;
{$mode delphi}{$H+}
interface
uses Classes, SysUtils, Graphics, fpcunit, testregistry, testutils,
  ControlPoint, XForm, XFormMan, cmap, Global, RenderingCommon, RenderingInterface, RenderingImplementation, RndFlame,
  Main, RenderThread, ScanBuf, BucketFillerThread, Math, FastMath, FastRandom;
type
  TProgressSeen = class Value: Double; procedure Show(prog: Double); end;
  TTestEngine = class(TTestCase)
  private
    function Sample: TControlPoint;
    function Dump(cp: TControlPoint): string;
    function Shot(cp: TControlPoint; threads: Integer): TScanBuffer;
    procedure CheckLit(s: TScanBuffer; minShare: Double);
  published
    procedure CopyIsComplete;
    procedure CloneIsComplete;
    procedure CopyIsIndependent;
    procedure CopyKeepsFinalXform;
    procedure XmlRoundTrip;
    procedure XmlWrappedLinesAreAccepted;
    procedure XmlReadsAllFields;
    procedure RandomFlamesAreValid;
    procedure RenderSingleThread;
    procedure RenderIgnoresLeftoverMemory;
    procedure RenderMultiThreadMatchesSingle;
    procedure RenderUsesPalette;
    procedure RandomNumbersAreUniform;
    procedure FastFunctionsMatchTheOthers;
    procedure BlursNeedNoSeed;
    procedure EveryBatchIsCounted;
    procedure ThreadsLeaveThePicturesToTheMainOne;
    procedure RenderCanBePausedAndStopped;
    procedure ParametersThatWereMixedUp;
    procedure PointsThrownToInfinityAreOutside;
  end;
function ParseFlame(const xml: string): TControlPoint;
function FLAME_TEXT: string;      // da completare con Palette
function Palette(r, g, b: Integer): string;
implementation

procedure TProgressSeen.Show(prog: Double);
begin Value := prog; end;

// confronta riga per riga, cosi' il messaggio mostra solo la prima differenza
procedure CheckSameText(const a, b: string);
var x, y: TStringList; i: Integer;
begin
  x := TStringList.Create; y := TStringList.Create;
  try
    x.Text := a; y.Text := b;
    TAssert.AssertEquals('numero di righe', x.Count, y.Count);
    for i := 0 to x.Count - 1 do TAssert.AssertEquals('riga ' + IntToStr(i), x[i], y[i]);
  finally x.Free; y.Free; end;
end;

const
  FLAME = '<flame name="prova" version="t" size="160 120" center="0.1 -0.2" scale="40" angle="0.3" oversample="1" ' +
    'filter="0.4" quality="30" background="0 0 0" brightness="6" gamma="3" vibrancy="0.8" gamma_threshold="0.02" ' +
    'cam_pitch="0.2" cam_yaw="0.1" cam_perspective="0.05" cam_zpos="0.3" new_linear="1">'#10 +
    '<xform weight="0.7" color="0.25" symmetry="0.3" linear="0.4" julian="0.6" julian_power="3" julian_dist="-1" ' +
    'coefs="0.5123456789 0.1 -0.1 0.5 0.3 0.2" post="1 0.1 0 1 0.05 0" chaos="1 0.5" opacity="0.9" name="Uno"/>'#10 +
    '<xform weight="1.3" color="0.75" spherical="0.5" linear="0.2" coefs="0.7 0 0 0.7 -0.4 0.1"/>'#10 +
    '<finalxform enabled="1" color="0.1" symmetry="1" bubble="0.9" coefs="1 0 0 1 0 0"/>'#10'%s</flame>';

function FLAME_TEXT: string; begin Result := FLAME; end;

function ParseFlame(const xml: string): TControlPoint;
begin
  Result := TControlPoint.Create;
  MainForm.ParseXML(Result, xml, True);
end;

function Palette(r, g, b: Integer): string;
var i: Integer;
begin
  Result := '';
  for i := 0 to 255 do Result := Result + Format('<color index="%d" rgb="%d %d %d"/>'#10, [i, r * i div 255, g * i div 255, b * i div 255]);
end;

function TTestEngine.Sample: TControlPoint;
begin Result := ParseFlame(Format(FLAME, [Palette(255, 200, 100)])); end;

function TTestEngine.Dump(cp: TControlPoint): string;
var l: TStringList; i: Integer;
begin
  l := TStringList.Create;
  try
    cp.SaveToStringlist(l);
    for i := 0 to 255 do l.Add(Format('c %d %d %d', [cp.cmap[i][0], cp.cmap[i][1], cp.cmap[i][2]]));
    for i := 0 to cp.NumXForms do begin
      l.Add(cp.xform[i].TransformName);
      l.Add(Format('%.15g %.15g', [cp.xform[i].c[0, 0], cp.xform[i].c[2, 1]]));
    end;
    Result := l.Text;
  finally l.Free; end;
end;

procedure TTestEngine.CopyIsComplete;
var a, b: TControlPoint;
begin
  a := Sample; b := TControlPoint.Create;
  try b.Copy(a); CheckSameText(Dump(a), Dump(b)); finally a.Free; b.Free; end;
end;

procedure TTestEngine.CloneIsComplete;
var a, b: TControlPoint;
begin
  a := Sample; b := a.Clone;
  try CheckSameText(Dump(a), Dump(b)); finally a.Free; b.Free; end;
end;

procedure TTestEngine.CopyIsIndependent;
var a, b: TControlPoint; before: string; v: Double;
begin
  a := Sample; b := a.Clone;
  try
    before := Dump(a);
    b.xform[0].c[0, 0] := 9; b.xform[0].SetVariation(0, 7); v := 5; b.xform[0].SetVariable('julian_power', v);
    b.cmap[3][1] := 1; b.brightness := 99;
    CheckSameText(before, Dump(a));
  finally a.Free; b.Free; end;
end;

procedure TTestEngine.CopyKeepsFinalXform;
var a, b, c: TControlPoint;
begin
  a := Sample; b := TControlPoint.Create; b.Copy(a); c := a.Clone;
  try
    AssertTrue(a.finalXformEnabled); AssertTrue(b.finalXformEnabled); AssertTrue(c.finalXformEnabled);
    AssertEquals(0.9, b.xform[2].GetVariation(GetVariationIndex('bubble')), 1e-9);
    AssertEquals(0.9, c.xform[2].GetVariation(GetVariationIndex('bubble')), 1e-9);
  finally a.Free; b.Free; c.Free; end;
end;

procedure TTestEngine.XmlRoundTrip;
var a, b: TControlPoint;
begin
  a := Sample; b := ParseFlame(MainForm.RetrieveXML(a));
  try
    AssertEquals(a.NumXForms, b.NumXForms); AssertEquals(a.name, b.name);
    AssertEquals(a.Width, b.Width); AssertEquals(a.Height, b.Height);
    AssertEquals(a.brightness, b.brightness, 1e-6); AssertEquals(a.xform[0].density, b.xform[0].density, 1e-6);
    AssertEquals(a.xform[0].c[2, 0], b.xform[0].c[2, 0], 1e-5);
    AssertEquals(a.xform[1].GetVariation(GetVariationIndex('spherical')), b.xform[1].GetVariation(GetVariationIndex('spherical')), 1e-6);
    AssertEquals(a.xform[0].GetVariableStr('julian_dist'), b.xform[0].GetVariableStr('julian_dist'));
    AssertEquals(Integer(a.cmap[200][1]), Integer(b.cmap[200][1]));
  finally a.Free; b.Free; end;
end;

procedure TTestEngine.XmlWrappedLinesAreAccepted;
var a, b: TControlPoint;
begin
  RandSeed := 7; a := Sample;      // i parametri non scritti nel file sono casuali
  RandSeed := 7; b := ParseFlame(StringReplace(Format(FLAME, [Palette(255, 200, 100)]), '160 120', '160'#10'120', []));
  try CheckSameText(Dump(a), Dump(b)); finally a.Free; b.Free; end;
end;

procedure TTestEngine.XmlReadsAllFields;
var a: TControlPoint; v: Double;
begin
  a := Sample;
  try
    AssertEquals(2, a.NumXForms); AssertEquals('prova', a.name); AssertEquals(160, a.Width);
    AssertEquals(0.1, a.center[0], 1e-9); AssertEquals(-0.2, a.center[1], 1e-9); AssertEquals(0.3, a.FAngle, 1e-9);
    AssertEquals(0.2, a.cameraPitch, 1e-9); AssertEquals(0.3, a.cameraZpos, 1e-9); AssertEquals(0.02, a.gamma_threshold, 1e-9);
    AssertEquals(0.5123456789, a.xform[0].c[0, 0], 1e-12); AssertEquals(0.5, a.xform[0].modWeights[1], 1e-9);
    AssertEquals(0.9, a.xform[0].transOpacity, 1e-9); AssertEquals('Uno', a.xform[0].TransformName);
    a.xform[0].GetVariable('julian_power', v); AssertEquals(3.0, v, 1e-9);
  finally a.Free; end;
end;

procedure TTestEngine.RandomFlamesAreValid;
var i: Integer; a: TControlPoint;
begin
  for i := 1 to 5 do begin
    RandSeed := i; a := RandomFlame(nil, 0);
    try AssertTrue(a.NumXForms >= 1); AssertTrue(a.NumXForms <= NXFORMS); AssertTrue(Pos('<xform', MainForm.RetrieveXML(a)) > 0);
    finally a.Free; end;
  end;
end;

function TTestEngine.Shot(cp: TControlPoint; threads: Integer): TScanBuffer;
var r: TBaseRenderer;
begin
  if threads > 1 then begin r := TRenderWorkerMT.Create; r.NumThreads := threads; end else r := TRenderWorkerST.Create;
  try r.SetCP(cp); r.Render; Result := TScanBuffer.CreateFrom(r.GetImage); finally r.Free; end;
end;

procedure TTestEngine.CheckLit(s: TScanBuffer; minShare: Double);
var x, y, n: Integer; p: PByte;
begin
  n := 0;
  for y := 0 to s.Height - 1 do begin
    p := s[y];
    for x := 0 to s.Width - 1 do begin if p[0] + p[1] + p[2] > 24 then Inc(n); Inc(p, 3); end;
  end;
  AssertTrue(Format('pixel accesi: %d su %d', [n, s.Width * s.Height]), n >= minShare * s.Width * s.Height);
end;

procedure TTestEngine.RenderSingleThread;
var a: TControlPoint; s: TScanBuffer;
begin
  a := Sample; s := Shot(a, 1);
  try AssertEquals(160, s.Width); AssertEquals(120, s.Height); CheckLit(s, 0.05); finally a.Free; s.Free; end;
end;

function BlockSum(s: TScanBuffer; x0, y0: Integer): Int64;
var x, y: Integer;
begin
  Result := 0;
  for y := y0 to y0 + 7 do for x := x0 * 3 to x0 * 3 + 23 do Result := Result + PByte(s[y])[x];
end;

// riempie lo stack di valori non validi: le variabili locali non inizializzate dei calcoli li ereditano
procedure DirtyStack;
var a: array[0..32767] of Double; i: Integer; s: Double;
begin
  FillChar(a, SizeOf(a), $FF); s := 0;
  for i := 0 to High(a) do if PInt64(@a[i])^ = 0 then s := s + 1;
  if s > 0 then WriteLn(s:0:0);
end;

type TDirtyRenderer = class(TRenderWorkerST) protected procedure SetPixels; override; end;
procedure TDirtyRenderer.SetPixels; begin DirtyStack; inherited; end;

procedure TTestEngine.RenderIgnoresLeftoverMemory;
var r: TDirtyRenderer; cp: TControlPoint; s: TScanBuffer;
begin
  cp := Sample; r := TDirtyRenderer.Create;
  try
    r.SetCP(cp); r.Render; s := TScanBuffer.CreateFrom(r.GetImage);
    try CheckLit(s, 0.02); finally s.Free; end;
  finally r.Free; cp.Free; end;
end;

procedure TTestEngine.RenderMultiThreadMatchesSingle;
var a: TControlPoint; s, m: TScanBuffer; x, y: Integer; d, tot: Int64;
begin
  // il risultato e' statistico: si confronta la luminosita' media di blocchi 8x8
  a := Sample; a.sample_density := 200; s := Shot(a, 1); m := Shot(a, 3);
  try
    CheckLit(m, 0.05); d := 0; tot := 0;
    for y := 0 to 14 do for x := 0 to 19 do begin
      d := d + Abs(BlockSum(s, x * 8, y * 8) - BlockSum(m, x * 8, y * 8)); tot := tot + BlockSum(s, x * 8, y * 8);
    end;
    AssertTrue(Format('differenza %.1f%%', [100 * d / tot]), d < tot * 0.05);
  finally a.Free; s.Free; m.Free; end;
end;

procedure TTestEngine.RenderUsesPalette;
var a: TControlPoint; s: TScanBuffer; x, y: Integer; r, g, b: Int64; p: PByte;
begin
  a := ParseFlame(StringReplace(Format(FLAME, [Palette(0, 0, 255)]), 'vibrancy="0.8"', 'vibrancy="1"', []));
  s := Shot(a, 1); r := 0; g := 0; b := 0;
  try
    for y := 0 to s.Height - 1 do begin
      p := s[y];
      for x := 0 to s.Width - 1 do begin b := b + p[0]; g := g + p[1]; r := r + p[2]; Inc(p, 3); end;
    end;
    AssertTrue('la palette blu deve dare un''immagine blu', (b > 0) and (r < b div 10) and (g < b div 10));
  finally a.Free; s.Free; end;
end;

procedure TTestEngine.RandomNumbersAreUniform;
var r, q: TRandomState; i, same: Integer; m, v, x: Double; n: array[0..6] of Integer;
begin
  r.Seed; q.Seed; m := 0; v := 0; same := 0; FillChar(n, SizeOf(n), 0);
  for i := 1 to 700000 do begin
    x := r.Real; if (x < 0) or (x >= 1) then Fail('fuori intervallo'); m := m + x; v := v + x * x; if x = q.Real then Inc(same);
    Inc(n[r.Below(7)]);
  end;
  AssertEquals('media', 0.5, m / 700000, 0.002); AssertEquals('varianza', 1 / 12, v / 700000 - Sqr(m / 700000), 0.001);
  AssertTrue('due calcoli con gli stessi numeri', same < 5);
  for i := 0 to 6 do AssertEquals('interi', 100000, n[i], 1600);
end;

procedure TTestEngine.FastFunctionsMatchTheOthers;
var i: Integer; x, s, c, a, b: Double; p, q: Extended;
begin
  for i := -400 to 400 do begin
    x := i * 0.0371 + 0.001; FastMath.SinCos(x, s, c); AssertEquals(System.Sin(x), s, 1e-14); AssertEquals(System.Cos(x), c, 1e-14);
    FastMath.SinCos(x, p, q); AssertEquals(s, p, 0); AssertEquals(c, q, 0);
    AssertEquals(System.Sin(x), FastMath.Sin(x), 1e-14); AssertEquals(System.Cos(x), FastMath.Cos(x), 1e-14);
    AssertEquals(Math.ArcTan2(x, 1.3 - x), FastMath.ArcTan2(x, 1.3 - x), 1e-14);
    a := System.Exp(x); AssertEquals(1, FastMath.Exp(x) / a, 1e-13); a := Abs(x);
    AssertEquals(System.Ln(a), FastMath.Ln(a), 1e-13); AssertEquals(Math.Log10(a), FastMath.Log10(a), 1e-13);
    b := Math.Power(a, 0.37); AssertEquals(1, FastMath.Power(a, 0.37) / b, 1e-13);
  end;
  AssertEquals(0, FastMath.Power(0, 0.5), 0); AssertEquals(1, FastMath.Power(0, 0), 0); AssertEquals(-8, FastMath.Power(-2, 3), 0);
end;

// le sfocature ripartivano dallo stesso numero a ogni punto: con un solo thread l'immagine usciva quasi vuota
procedure TTestEngine.BlursNeedNoSeed;
const N: array[0..4] of string = ('blur', 'gaussian_blur', 'pre_blur', 'noise', 'blur3D');
var i, t, y, x, lit: Integer; cp: TControlPoint; s: TScanBuffer;
begin
  for i := 0 to High(N) do for t := 1 to 2 do begin
    cp := ParseFlame('<flame name="b" size="80 60" center="0 0" scale="20" oversample="1" filter="0.2" quality="40" background="0 0 0" brightness="4" gamma="4" new_linear="1">' +
      '<xform weight="1" color="0.5" linear="0.4" ' + N[i] + '="1" coefs="1 0 0 1 0.3 0.2"/>' + Palette(200, 200, 200) + '</flame>');
    s := nil;
    try
      s := Shot(cp, t); lit := 0;
      for y := 0 to 59 do for x := 0 to 79 do if PByte(s[y])[x * 3] > 20 then Inc(lit);
      AssertTrue(Format('%s con %d thread: %d pixel accesi', [N[i], t, lit]), lit > 250);
    finally s.Free; cp.Free; end;
  end;
end;

// quanti punti cadono nell'immagine non deve dipendere dai thread, neppure da uno solo
procedure TTestEngine.EveryBatchIsCounted;
var t: Integer; r: TBaseRenderer; cp: TControlPoint; n: array[0..4] of Integer;
begin
  cp := Sample;
  try
    cp.sample_density := 20;
    for t := 0 to 4 do begin
      if t = 0 then r := TRenderWorkerST.Create else begin r := TRenderWorkerMT.Create; r.NumThreads := t; end;
      try r.SetCP(cp); r.Render; n[t] := r.NrBatches; AssertEquals('lotti', r.NrBatches, r.Batch); AssertEquals('con ' + IntToStr(t), n[0], n[t]); finally r.Free; end;
    end;
  finally cp.Free; end;
end;

type
  TManyRenders = class(TThread)
    cp: TControlPoint; Count: Integer; Problem: string; Last: TBaseRenderer;
    procedure Execute; override;
  end;

procedure TManyRenders.Execute;
var i: Integer;
begin
  try
    for i := 1 to Count do begin
      Last.Free; Last := TRenderWorkerST.Create; Last.SetCP(cp); Last.Render;
    end;
  except on E: Exception do Problem := E.ClassName + ': ' + E.Message; end;
end;

// i bitmap sono oggetti della finestra: mentre i thread calcolano, il principale disegna
procedure TTestEngine.ThreadsLeaveThePicturesToTheMainOne;
var a: TControlPoint; t: array[0..3] of TManyRenders; i, busy: Integer; b: TBitmap; s: TScanBuffer;
begin
  a := Sample; a.sample_density := 1;
  try
    for i := 0 to 3 do begin t[i] := TManyRenders.Create(True); t[i].cp := a.Clone; t[i].Count := 150; end;
    for i := 0 to 3 do t[i].Start;
    repeat
      b := TBitmap.Create; b.SetSize(64, 48); b.Canvas.Brush.Color := clRed; b.Canvas.FillRect(0, 0, 64, 48); b.Canvas.TextOut(2, 2, 'prova'); b.Free;
      busy := 0; for i := 0 to 3 do if not t[i].Finished then Inc(busy);
    until busy = 0;
    for i := 0 to 3 do begin
      t[i].WaitFor; AssertEquals('', t[i].Problem); s := TScanBuffer.CreateFrom(t[i].Last.GetImage);
      try AssertEquals(160, s.Width); CheckLit(s, 0.02); finally s.Free; end;
      t[i].Last.Free; t[i].cp.Free; t[i].Free;
    end;
  finally a.Free; end;
end;

procedure TTestEngine.RenderCanBePausedAndStopped;
var a: TControlPoint; r: TRenderThread; k: Integer; start: QWord; before: Double; seen: TProgressSeen;
begin
  a := Sample; seen := TProgressSeen.Create;
  try
    for k := 1 to 2 do begin
      // in pausa non avanza, poi riprende e si interrompe subito
      a.sample_density := 20000; r := TRenderThread.Create; r.NrThreads := k * 2 - 1; r.SetCP(a); r.OnProgress := seen.Show; r.Resume;
      start := GetTickCount64; repeat CheckSynchronize(20) until (seen.Value > 0) or (GetTickCount64 - start > 15000);
      r.Suspend; AssertTrue('in pausa', r.Suspended); for start := 1 to 20 do CheckSynchronize(20); before := seen.Value; for start := 1 to 30 do CheckSynchronize(20);
      AssertEquals('fermo durante la pausa', before, seen.Value, 1e-9);
      r.Resume; AssertFalse('ripreso', r.Suspended); start := GetTickCount64; repeat CheckSynchronize(20) until (seen.Value > before) or (GetTickCount64 - start > 15000);
      AssertTrue('riprende', seen.Value > before); r.Suspend; start := GetTickCount64; r.Terminate; r.WaitFor; AssertTrue('interrotto', GetTickCount64 - start < 3000); r.Free; seen.Value := 0;
    end;
    // interrotto subito dopo la partenza, in ogni momento
    for k := 0 to 60 do begin
      r := TRenderThread.Create; r.NrThreads := 1 + k mod 3; r.SetCP(a); r.Resume; if k mod 4 > 0 then Sleep(k mod 4); start := GetTickCount64; r.Terminate; r.WaitFor;
      AssertTrue('interrotto alla partenza', GetTickCount64 - start < 3000); r.Free;
    end;
    // «continua il rendering» chiesto prima che il thread si metta ad aspettare
    a.sample_density := 1;
    for k := 0 to 40 do begin
      r := TRenderThread.Create; r.NrThreads := 1; r.SetCP(a); r.WaitForMore := true; r.Resume; if k mod 2 = 0 then Sleep(k) ; r.Terminate; r.WaitFor; r.Free;
    end;
  finally seen.Free; a.Free; end;
end;

// un esponenziale manda dei punti all'infinito: su Windows il conto dopo fermava il rendering
procedure TTestEngine.PointsThrownToInfinityAreOutside;
var cp: TControlPoint; p: TPointsArray; i, far: Integer;
begin
  cp := ParseFlame('<flame name="x" size="64 36" center="0 0" scale="10"><xform weight="1" color="1" expo="0.5" coefs="-54 17 -17 -54 0.97 0.248" expo_real="-1" expo_imaginary="1"/>' +
    '<xform weight="0.5" color="0" linear="1" coefs="0.4 -0.1 0.1 0.4 0.2 -0.2"/>' + Palette(255, 255, 255) + '</flame>');
  try
    cp.Prepare; SetLength(p, SUB_BATCH_SIZE); FillChar(p[0], Length(p) * SizeOf(p[0]), 0); cp.IterateXYC(SUB_BATCH_SIZE, p); far := 0;
    for i := 0 to High(p) do begin
      AssertTrue('punto ' + IntToStr(i), (Abs(p[i].x) < 2e100) and (Abs(p[i].y) < 2e100) and (Abs(p[i].z) < 2e100));
      if p[i].x > 9e99 then begin Inc(far); AssertEquals('invisibile', 0, p[i].o, 0); end;
    end;
    AssertTrue('nessun punto lontano: la prova non prova niente', far > 0);
  finally cp.Free; end;
end;

procedure TTestEngine.ParametersThatWereMixedUp;
var a: TControlPoint; v, x, y: Double; i: Integer;
begin
  a := Sample;
  try
    x := 0.3; a.xform[0].SetVariable('blur_zoom_x', x); y := -0.7; a.xform[0].SetVariable('blur_zoom_y', y);
    a.xform[0].GetVariable('blur_zoom_x', v); AssertEquals('blur_zoom_x', 0.3, v, 1e-9); a.xform[0].GetVariable('blur_zoom_y', v); AssertEquals('blur_zoom_y', -0.7, v, 1e-9);
    // il peso si applica una volta, non a ogni preparazione
    x := 0.5; a.xform[0].SetVariable('post_curl_c1', x); x := 0.25; a.xform[0].SetVariable('post_curl_c2', x); a.xform[0].SetVariation(GetVariationIndex('post_curl'), 0.5);
    for i := 1 to 3 do a.Prepare;
    a.xform[0].GetVariable('post_curl_c1', v); AssertEquals('post_curl_c1', 0.5, v, 1e-9); a.xform[0].GetVariable('post_curl_c2', v); AssertEquals('post_curl_c2', 0.25, v, 1e-9);
  finally a.Free; end;
end;

initialization
  RegisterTest('Motore', TTestEngine.Suite);
end.
