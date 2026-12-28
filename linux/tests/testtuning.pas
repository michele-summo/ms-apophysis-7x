{ Scelta automatica della riduzione del rumore, e riduzione in una sola zona dell'immagine. }
unit testtuning;
{$mode delphi}{$H+}
interface
uses Classes, SysUtils, Math, Types, fpcunit, testregistry, ScanBuf, ControlPoint, RenderingCommon, RenderingInterface, RenderingImplementation, NoiseReduction, NoiseTuning, ToneTuning;
type
  TTestTuning = class(TTestCase)
  published
    procedure ZonesAreWrittenAndRead;
    procedure ZoneInThePictureOnly;
    procedure ZoneInSlices;
    procedure ZoneInTheRaw;
    procedure TooFewPoints;
    procedure StoppedAtOnce;
    procedure RendererIsNotTouched;
    procedure TonesOfAFlame;
    procedure TonesOfNothing;
  end;
  TTestChoices = class(TTestCase)
  published
    procedure ChoiceIsNearTheBest;
    procedure ChoiceWhereThePointsAreFew;
    procedure CleanFlameIsLeftAlone;
    procedure ChoiceForAZone;
    procedure ChoiceWithTheCountersOnTheDisk;
    procedure ChoiceBeforeThePicture;
  end;
implementation
uses testmemory, testengine, RenderStore, CounterPacker;

const W = 200; H = 151;

function Noise(m: TNoiseMethod; const zone: string = ''): TNoiseSettings;
begin Result := DefaultNoise; Result.Method := m; if zone <> '' then Result.Zone.FromText(zone); end;

function Kept(cp: TControlPoint; memory: Integer = 0): TBaseRenderer;
begin Result := NewRenderer(cp, 3, memory); Result.KeepBuckets := True; Result.KeepDepths := True; Result.ReserveMargin := MAX_NOISE_MARGIN; Result.Render; end;

function Shown(r: TBaseRenderer; cp: TControlPoint; const n: TNoiseSettings): TScanBuffer;
begin r.Noise := n; r.UpdateImage(cp); Result := Picture(r); end;

// differenza media in un rettangolo
function DiffIn(a, b: TScanBuffer; x0, y0, x1, y1: Integer): Double;
var x, y: Integer; s: Double;
begin s := 0; for y := y0 to y1 - 1 do for x := x0 * 3 to x1 * 3 - 1 do s := s + Abs(PByte(a[y])[x] - PByte(b[y])[x]); Result := s / ((y1 - y0) * (x1 - x0) * 3); end;

function Choose(r: TBaseRenderer; where: TTuneWhere; out n: TNoiseSettings; const zone: string = ''): Boolean;
var t: TNoiseTuner;
begin
  n := Noise(nmNone, zone); t := TNoiseTuner.Create(r, where, n.Zone, 3);
  try Result := t.Run(n); TAssert.AssertEquals('', t.Problem); finally t.Free; end;
end;

procedure TTestTuning.ZonesAreWrittenAndRead;
var z, e: TNoiseZone; s: string; r: TRect;
begin
  z := Default(TNoiseZone); AssertFalse(z.Used); AssertEquals('', z.Text);
  AssertTrue(z.FromText('10,20.5, 60 ,100')); AssertTrue(z.Used); AssertEquals('10,20.5,60,100', z.Text);
  r := z.GetRect(200, 100); AssertEquals(20, r.Left); AssertEquals(120, r.Right); AssertEquals(100, r.Bottom);
  e := z; for s in TArray<string>.Create('', '1,2,3', '1,2,3,4,5', 'a,0,50,50', '50,0,10,50', '0,0,0,50', '-1,0,50,50', '0,0,101,50', '10;20;30;40') do begin AssertFalse('"' + s + '"', e.FromText(s)); AssertTrue('resta quella di prima', CompareMem(@e, @z, SizeOf(z))); end;
  z.SetRect(Rect(50, 25, 150, 75), 200, 100); AssertEquals('25,25,75,75', z.Text);
  AssertEquals('dentro', 1, z.Part(100, 50, 200, 100), 0); AssertEquals('lontano', 0, z.Part(10, 50, 200, 100), 0);
  AssertTrue('il bordo sfuma', (z.Part(48, 50, 200, 100) > 0) and (z.Part(48, 50, 200, 100) < 1));
end;

procedure TTestTuning.ZoneInThePictureOnly;
var cp: TControlPoint; r: TBaseRenderer; o, a, z: TScanBuffer; m: TNoiseMethod; n: TNoiseSettings; k: Integer;
begin
  cp := Flame(3); r := Kept(cp); o := Shown(r, cp, DefaultNoise);
  try
    for m := nmNone to nmMedian do for k := 0 to 1 do begin
      n := Noise(m); if m = nmNone then n.Speckles := 80; if k = 1 then n.Balance := 40; if (k = 1) and (m = nmNone) then continue;
      a := Shown(r, cp, n); n.Zone.FromText('0,0,50,100'); z := Shown(r, cp, n);
      try
        AssertEquals(NoiseMethodNames[m] + ': fuori non cambia nulla', 0, DiffIn(o, z, 126, 0, W, H), 0);
        AssertEquals(NoiseMethodNames[m] + ': dentro come dappertutto', 0, DiffIn(a, z, 0, 0, 80, H), 0);
        AssertTrue(NoiseMethodNames[m] + ': dentro cambia', DiffIn(o, z, 0, 0, 80, H) > 0);
      finally a.Free; z.Free; end;
    end;
  finally o.Free; r.Free; cp.Free; end;
end;

procedure TTestTuning.ZoneInSlices;
var cp: TControlPoint; r, s: TBaseRenderer; o, z, i: TScanBuffer; n: TNoiseSettings;
begin
  cp := Flame(30); n := Noise(nmAdaptiveNonLocal, '0,60,100,100'); r := Kept(cp, 3); s := Kept(cp); o := Shown(r, cp, DefaultNoise); z := Shown(r, cp, n); i := Shown(s, cp, n);
  try
    AssertTrue('a fette', r.Hibernated = False); AssertEquals('sopra', 0, DiffIn(o, z, 0, 0, W, 60), 0); AssertTrue('sotto', DiffIn(o, z, 0, 95, W, H) > 0);
    AssertTrue('come intera', DiffIn(z, i, 0, 95, W, H) < DiffIn(z, o, 0, 95, W, H) + 1);
  finally o.Free; z.Free; i.Free; r.Free; s.Free; cp.Free; end;
end;

procedure TTestTuning.ZoneInTheRaw;
var n, m: TNoiseSettings; s: string; k: TNoiseMethod;
begin
  n := Noise(nmMedian, '10,20,30,40'); n.Balance := -7; s := NoiseToText(n); AssertTrue(NoiseFromText(s, m)); AssertTrue(CompareMem(@n, @m, SizeOf(n)));
  AssertTrue(Pos(',1000,2000,3000,4000', s) > 0); AssertFalse('tronco', NoiseFromText(Copy(s, 1, Pos(',1000,2000', s) - 1), m));
  // quelli della 1.8: senza zona e senza uniformita', che allora non c'era
  s := '1,0,5,10,0,3,0,-7'; for k := nmNone to nmMedian do s := s + ',20,9,3,40,6,2,70,8';
  AssertTrue('vecchio', NoiseFromText(s, m)); AssertFalse(m.Zone.Used); AssertEquals(-7, m.Balance); AssertEquals(20, m.Values[nmAdaptive, npPoints]); AssertEquals(3, m.Values[nmAdaptive, npMinimum]); AssertEquals('come allora', 0, m.Values[nmAdaptive, npUniform]); AssertEquals(40, m.Values[nmNonLocal, npStrength]); AssertEquals(8, m.Values[nmMedian, npThreshold]);
end;

// quanto dista dal frattale quasi senza rumore: la scelta contro tutti gli algoritmi, con piu' valori
procedure TTestChoices.ChoiceIsNearTheBest;
var cp: TControlPoint; r: TBaseRenderer; best, a: TScanBuffer; m: TNoiseMethod; n: TNoiseSettings; plain, least, own, e: Double; k: Integer;
begin
  cp := Flame(800); r := NewRenderer(cp, 3); r.Render; best := Picture(r); r.Free; cp.sample_density := 4; r := Kept(cp);
  try
    a := Shown(r, cp, DefaultNoise); plain := Diff(best, a); a.Free; least := plain;
    for m := nmAdaptive to nmMedian do for k := 0 to 2 do begin
      n := Noise(m); if n.Has(npPoints) then n.Params[npPoints] := 6 + 20 * k; if n.Has(npStrength) then n.Params[npStrength] := 20 + 30 * k; if m = nmMedian then n.Params[npRadius] := 1 + k;
      a := Shown(r, cp, n); e := Diff(best, a); a.Free; if e < least then least := e;
    end;
    AssertTrue('scelta', Choose(r, twWhole, n)); a := Shown(r, cp, n); own := Diff(best, a); a.Free;
    AssertTrue(Format('%.2f, senza %.2f, la migliore a mano %.2f (%s)', [own, plain, least, NoiseMethodNames[n.Method]]), (own < plain * 0.7) and (own < least * 1.35));
  finally best.Free; r.Free; cp.Free; end;
end;

procedure TTestChoices.ChoiceWhereThePointsAreFew;
var cp: TControlPoint; r: TBaseRenderer; n: TNoiseSettings; o, a: TScanBuffer;
begin
  cp := Flame(4); r := Kept(cp); o := Shown(r, cp, DefaultNoise); a := nil;
  try
    AssertTrue(Choose(r, twSparse, n)); AssertTrue('poco densi: ' + IntToStr(n.Balance), n.Active and (n.Balance > 0)); a := Shown(r, cp, n); AssertTrue(Diff(o, a) > 1);
    AssertTrue(Choose(r, twDense, n)); AssertTrue('densi: ' + IntToStr(n.Balance), not n.Active or (n.Balance < 0) or (n.Method = nmNone));
  finally o.Free; a.Free; r.Free; cp.Free; end;
end;

// senza rumore da togliere non si rovina nulla
procedure TTestChoices.CleanFlameIsLeftAlone;
var cp: TControlPoint; r: TBaseRenderer; n: TNoiseSettings; o, a: TScanBuffer;
begin
  cp := Flame(1200); r := Kept(cp); o := Shown(r, cp, DefaultNoise); a := nil;
  try AssertTrue(Choose(r, twWhole, n)); a := Shown(r, cp, n); AssertTrue(Format('%.2f %s', [Diff(o, a), NoiseMethodNames[n.Method]]), Diff(o, a) < 3); finally o.Free; a.Free; r.Free; cp.Free; end;
end;

procedure TTestChoices.ChoiceForAZone;
var cp: TControlPoint; r: TBaseRenderer; n: TNoiseSettings; o, a: TScanBuffer;
begin
  cp := Flame(4); r := Kept(cp); o := Shown(r, cp, DefaultNoise); a := nil;
  try
    AssertTrue(Choose(r, twZone, n, '50,30,100,80')); AssertEquals('la zona resta', '50,30,100,80', n.Zone.Text); AssertTrue(n.Active); a := Shown(r, cp, n);
    AssertEquals('fuori', 0, DiffIn(o, a, 0, 0, 90, H), 0); AssertTrue('dentro', DiffIn(o, a, 100, 46, W, 120) > 0);
    AssertTrue('una zona piccolissima si allarga da sola', Choose(r, twZone, n, '50,50,50.5,50.5')); AssertEquals('50,50,50.5,50.5', n.Zone.Text);
  finally o.Free; a.Free; r.Free; cp.Free; end;
end;

procedure TTestChoices.ChoiceWithTheCountersOnTheDisk;
var cp: TControlPoint; r: TBaseRenderer; n: TNoiseSettings; o, a: TScanBuffer;
begin
  cp := Flame(4); r := Kept(cp, 3); o := Shown(r, cp, DefaultNoise); a := nil;
  try AssertTrue(Choose(r, twWhole, n)); AssertTrue('su disco', n.Active); a := Shown(r, cp, n); AssertTrue(Diff(o, a) > 1); finally o.Free; a.Free; r.Free; cp.Free; end;
end;

type
  TChooser = class Seen: Boolean; Noise: TNoiseSettings; procedure Go(Sender: TObject); end;
procedure TChooser.Go(Sender: TObject); begin Seen := Choose(Sender as TBaseRenderer, twWhole, Noise); (Sender as TBaseRenderer).Noise := Noise; end;

// il rendering lo chiede da solo prima di fare l'immagine, intero o a fette, e il RAW ha le impostazioni scelte
procedure TTestChoices.ChoiceBeforeThePicture;
var cp: TControlPoint; r: TBaseRenderer; c: TChooser; memory: Integer; p: TPartialRender; n: TNoiseSettings;
begin
  cp := Flame(4);
  try
    for memory in TArray<Integer>.Create(0, 3) do begin
      c := TChooser.Create; r := NewRenderer(cp, 3, memory); r.ReserveMargin := MAX_NOISE_MARGIN; r.OnAllPoints := c.Go; r.SaveRaw := True; r.RawFile := PartialName;
      try
        r.Render; AssertTrue('chiesta', c.Seen and c.Noise.Active); AssertTrue('usata', r.Noise.Method = c.Noise.Method); AssertTrue(r.RawSaved);
        p := TPartialRender.Create(PartialName); try AssertTrue(NoiseFromText(p['noise'], n)); AssertTrue('nel RAW', n.Method = c.Noise.Method); finally p.Free; end;
      finally r.Free; c.Free; SysUtils.DeleteFile(PartialName); end;
    end;
  finally cp.Free; end;
end;

procedure TTestTuning.TooFewPoints;
var cp: TControlPoint; r: TBaseRenderer; n, m: TNoiseSettings; t: TNoiseTuner;
begin
  cp := Flame(4); cp.center[0] := 500; r := Kept(cp); n := Noise(nmMedian); m := n;     // si guarda dove non c'e' nulla
  try t := TNoiseTuner.Create(r, twWhole, n.Zone, 3); try AssertFalse(t.Run(n)); AssertEquals('', t.Problem); finally t.Free; end; AssertTrue('restano quelle di prima', CompareMem(@n, @m, SizeOf(n)));
  finally r.Free; cp.Free; end;
end;

type
  TEnd = class Tuner: TNoiseTuner; At: Double; procedure Look(p: Double); end;
procedure TEnd.Look(p: Double); begin if p >= At then Tuner.Stopped := True; end;

procedure TTestTuning.StoppedAtOnce;
var cp: TControlPoint; r: TBaseRenderer; n: TNoiseSettings; t: TNoiseTuner; e: TEnd; at: Double;
begin
  cp := Flame(4); r := Kept(cp); e := TEnd.Create;
  try for at in TArray<Double>.Create(0, 0.1, 0.4) do begin n := Noise(nmNone); t := TNoiseTuner.Create(r, twWhole, n.Zone, 3); e.Tuner := t; e.At := at; t.OnProgress := e.Look; try AssertFalse('fermata', t.Run(n)); AssertFalse(n.Active); finally t.Free; end; end;
  finally e.Free; r.Free; cp.Free; end;
end;

// la scelta guarda e basta: i contatori e l'immagine restano quelli
procedure TTestTuning.RendererIsNotTouched;
var cp: TControlPoint; r: TBaseRenderer; n: TNoiseSettings; o, a, b: TScanBuffer;
begin
  cp := Flame(4); r := Kept(cp); o := Shown(r, cp, Noise(nmAdaptive)); a := nil; b := nil;
  try Choose(r, twWhole, n); a := Picture(r); b := Shown(r, cp, Noise(nmAdaptive)); AssertEquals(0, Diff(o, a), 0); AssertEquals(0, Diff(o, b), 0); finally o.Free; a.Free; b.Free; r.Free; cp.Free; end;
end;

// i toni non dipendono da quelli che il frattale aveva, e portano la luce dove deve stare
procedure TTestTuning.TonesOfAFlame;
var cp, c: TControlPoint; r: TBaseRenderer; t, u: TTones; a: TScanBuffer; k: Integer; l: Double;
begin
  cp := Flame(20); cp.brightness := 1.49; cp.gamma := 2.678; cp.vibrancy := 0.973; c := cp.Clone; try AssertEquals('copia esatta', 1.49, c.brightness, 0); AssertEquals(2.678, c.gamma, 0); AssertEquals(0.973, c.vibrancy, 0); finally c.Free; end; r := Kept(cp);
  try
    AssertTrue(ChooseTones(r, t)); AssertTrue(t.Text, (t.Gamma >= 1) and (t.Gamma <= 5) and (t.Brightness > 0) and (t.Vibrancy <= 1)); AssertTrue(u.FromText(t.Text)); AssertEquals(t.Gamma, u.Gamma, 1e-9); AssertFalse(u.FromText('1 2 3')); AssertFalse(u.FromText('1 2 x 4')); AssertFalse(u.FromText(''));
    for k := 0 to 1 do begin
      if k = 0 then cp.brightness := 0.2 else cp.brightness := 60; cp.contrast := 1 + k; r.UpdateImage(cp); AssertTrue(ChooseTones(r, u)); AssertEquals('luminosita', t.Brightness, u.Brightness, 0.02); AssertEquals('gamma', t.Gamma, u.Gamma, 0.02);
      u.Give(cp); r.UpdateImage(cp); a := Picture(r); try l := Light(a, 0, H - 1); AssertTrue(FloatToStr(l), (l > 15) and (l < 200)); finally a.Free; end;
    end;
  finally r.Free; cp.Free; end;
end;

procedure TTestTuning.TonesOfNothing;
var cp: TControlPoint; r: TBaseRenderer; t: TTones;
begin
  cp := Flame(4); cp.center[0] := 500; r := Kept(cp);
  try AssertFalse(ChooseTones(r, t)); AssertEquals('restano i suoi', cp.gamma, t.Gamma, 0); finally r.Free; cp.Free; end;
end;

initialization
  RegisterTest('Automatico', TTestTuning.Suite);
  RegisterTest('Scelte', TTestChoices.Suite);
end.
