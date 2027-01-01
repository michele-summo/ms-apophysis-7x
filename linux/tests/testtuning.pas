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
    procedure ZoneInTheRaw; procedure AmountOfEachMethod; procedure RestOfThePicture;
    procedure LayersAreWrittenAndRead;
    procedure LayersOnlyInTheirPlaces;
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
    procedure CleanFlameIsLeftAlone; procedure SmallThingsAreLookedAt;
    procedure ChoiceForAZone;
    procedure ChoiceWithTheCountersOnTheDisk;
    procedure ChoiceBeforeThePicture;
  end;
  TTestGoals = class(TTestCase)
  published
    procedure AmountAlone; procedure AsMuchAsAsked; procedure StoppedInTheMiddle; procedure ValuesOfTheGivenMethod;
  end;
implementation
uses testmemory, testengine, RenderStore, CounterPacker, AutoFinish;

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

// l'intensita': 0 e' l'originale, 100 sono i valori, in mezzo cresce; di piu' e' come alzare i valori
procedure TTestTuning.AmountOfEachMethod;
var cp: TControlPoint; r: TBaseRenderer; o, a: TScanBuffer; m: TNoiseMethod; n: TNoiseSettings; k: Integer; d, before: Double;
begin
  cp := Flame(3); r := Kept(cp); o := Shown(r, cp, DefaultNoise);
  try
    for m := Low(m) to High(m) do begin
      n := Noise(m); if m = nmNone then n.Speckles := 50; before := 0;
      for k in [0, 10, 40, 100, 200] do begin
        n.Amount := k; AssertEquals(k > 0, n.Active); a := Shown(r, cp, n);
        try
          d := Diff(o, a); if k = 0 then AssertEquals(NoiseMethodNames[m] + ': niente', 0, d, 0) else AssertTrue(Format('%s al %d%%: %.3f dopo %.3f', [NoiseMethodNames[m], k, d, before]), d > before * 1.02);
        finally a.Free; end;
        before := d;
      end;
    end;
    // il limite dei cursori e molto oltre: si calcola lo stesso
    n := Noise(nmAdaptiveNonLocal); n.Amount := 100000; n.Rest := -5; n.Limit; AssertEquals(500, n.Amount); AssertEquals(0, n.Rest); a := Shown(r, cp, n); a.Free;
  finally o.Free; r.Free; cp.Free; end;
end;

// il resto dell'immagine: come con l'intensita' piu' bassa, senza toccare la zona
procedure TTestTuning.RestOfThePicture;
var cp: TControlPoint; r: TBaseRenderer; o, all, z, low: TScanBuffer; m: TNoiseMethod; n: TNoiseSettings;
begin
  cp := Flame(3); r := Kept(cp); o := Shown(r, cp, DefaultNoise);
  try
    for m := nmStatistical to nmMedian do begin
      n := Noise(m); all := Shown(r, cp, n); n.Amount := 40; low := Shown(r, cp, n); n.Amount := 100; n.Zone.FromText('0,0,50,100'); n.Rest := 40; z := Shown(r, cp, n);
      try
        AssertEquals(NoiseMethodNames[m] + ': dentro', 0, DiffIn(all, z, 0, 0, 80, H), 0); AssertTrue(NoiseMethodNames[m] + ': fuori come al 40%', DiffIn(low, z, 130, 0, W, H) < 0.05); AssertTrue(DiffIn(o, z, 130, 0, W, H) > 0);
        FreeAndNil(z); n.Rest := 100; z := Shown(r, cp, n); AssertEquals('dappertutto', 0, DiffIn(all, z, 0, 0, W, H), 0);
      finally all.Free; low.Free; z.Free; end;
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
var n, m: TNoiseSettings; s: string; k: Integer;
begin
  n := Noise(nmMedian, '10,20,30,40'); n.Balance := -7; n.Amount := 135; n.Rest := 40; s := NoiseToText(n); AssertTrue(NoiseFromText(s, m)); AssertTrue(CompareMem(@n, @m, SizeOf(n)));
  // quelli della 2.1: con la zona, senza intensita'
  AssertEquals(',135,40', Copy(s, Length(s) - 6, 7)); AssertTrue('2.1', NoiseFromText(Copy(s, 1, Length(s) - 7), m)); AssertEquals(100, m.Amount); AssertEquals(0, m.Rest); AssertEquals('10,20,30,40', m.Zone.Text);
  AssertTrue(Pos(',1000,2000,3000,4000', s) > 0); AssertFalse('tronco', NoiseFromText(Copy(s, 1, Pos(',1000,2000', s) - 1), m));
  // quelli della 1.8: senza zona e senza uniformita', che allora non c'era
  s := '1,0,5,10,0,3,0,-7'; for k := 0 to 5 do s := s + Format(',20,9,3,%d,6,2,70,8', [40 + k]);     // sei algoritmi, nell'ordine di allora
  AssertTrue('vecchio', NoiseFromText(s, m)); AssertFalse(m.Zone.Used); AssertEquals('intera', 100, m.Amount); AssertEquals(0, m.Rest); AssertEquals(-7, m.Balance); AssertEquals(20, m.Values[nmAdaptive, npPoints]); AssertEquals(3, m.Values[nmAdaptive, npMinimum]); AssertEquals('come allora', 0, m.Values[nmAdaptive, npUniform]); AssertEquals(42, m.Values[nmNonLocal, npStrength]); AssertEquals(44, m.Values[nmBilateral, npStrength]); AssertEquals('quello nuovo non c''era', NoiseRanges[nmStatistical, npStrength].Default, m.Values[nmStatistical, npStrength]); AssertEquals(8, m.Values[nmMedian, npThreshold]);
end;

// quanto dista dal frattale quasi senza rumore: la scelta contro tutti gli algoritmi, con piu' valori
procedure TTestChoices.ChoiceIsNearTheBest;
var cp: TControlPoint; r: TBaseRenderer; best, a: TScanBuffer; m: TNoiseMethod; n: TNoiseSettings; plain, least, own, e: Double; k: Integer;
begin
  cp := Flame(800); r := NewRenderer(cp, 3); r.Render; best := Picture(r); r.Free; cp.sample_density := 4; r := Kept(cp);
  try
    a := Shown(r, cp, DefaultNoise); plain := Diff(best, a); a.Free; least := plain;
    for m := nmStatistical to nmMedian do for k := 0 to 2 do begin
      n := Noise(m); if n.Has(npPoints) then n.Params[npPoints] := 6 + 20 * k; if n.Has(npStrength) then n.Params[npStrength] := 20 + 30 * k; if m = nmMedian then n.Params[npRadius] := 1 + k;
      a := Shown(r, cp, n); e := Diff(best, a); a.Free; if e < least then least := e;
    end;
    AssertTrue('scelta', Choose(r, twWhole, n)); a := Shown(r, cp, n); own := Diff(best, a); a.Free;
    if GetEnvironmentVariable('APO_VERBOSE') <> '' then WriteLn(NoiseMethodNames[n.Method], ' ', own:0:2, ' senza ', plain:0:2, ' a mano ', least:0:2);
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

// una nebbia larga e rumorosa, e una trama piccola e nitida: chi sceglie deve guardare anche quella, e non rovinarla
procedure TTestChoices.SmallThingsAreLookedAt;
const
  TEXT = '<flame name="nebbia e trama" size="576 384" center="0 0" scale="96" oversample="1" filter="0.4" quality="%d" background="0 0 0" brightness="12" gamma="3" new_linear="1">' +
    '<xform weight="6" color="0.7" gaussian_blur="0.9" coefs="1 0 0 1 0 0" post="1 0 0 1 -1 0" chaos="1 0.02 0.02 0.02" /><xform weight="1" color="0.3" linear="1" coefs="0.5 0 0 0.5 1.2 0.4" chaos="0.002 1 1 1" />' +
    '<xform weight="1" color="0.6" linear="1" coefs="0.5 0 0 0.5 0.8 0.4" chaos="0.002 1 1 1" /><xform weight="1" color="1" linear="1" coefs="0.5 0 0 0.5 1 0.75" chaos="0.002 1 1 1" />%s</flame>';
  X0 = 442; Y0 = 269; X1 = 518; Y1 = 336;       // la trama
var cp: TControlPoint; r: TBaseRenderer; best, a: TScanBuffer; n: TNoiseSettings; t: TNoiseTuner; k, there: Integer; z: TRect; plain, own: Double;
begin
  cp := ParseFlame(SysUtils.Format(TEXT, [2000, Palette(255, 200, 100)])); r := NewRenderer(cp, 3); r.Render; best := Picture(r); r.Free; cp.Free; a := nil;
  cp := ParseFlame(SysUtils.Format(TEXT, [15, Palette(255, 200, 100)])); r := Kept(cp);
  try
    n := Noise(nmNone); t := TNoiseTuner.Create(r, twWhole, n.Zone, 3);
    try
      AssertTrue(t.Run(n)); there := 0;
      AssertTrue('zone', t.AreaCount > 4);
      for k := 0 to t.AreaCount - 1 do begin z := t.AreaZone(k); if GetEnvironmentVariable('APO_VERBOSE') <> '' then WriteLn(z.Left, ',', z.Top); if TRect.Intersect(z, Rect(X0, Y0, X1, Y1)).Width > 0 then there := there or (1 shl k); end;
      AssertEquals('la più rumorosa non è la trama', 0, there and 1); AssertEquals('la trama fra le prime', 12, there and 12);
    finally t.Free; end;
    a := Shown(r, cp, DefaultNoise); plain := DiffIn(best, a, X0, Y0, X1, Y1); a.Free; a := Shown(r, cp, n); own := DiffIn(best, a, X0, Y0, X1, Y1);
    AssertTrue('toglie', n.Active); AssertTrue(SysUtils.Format('trama %.2f, senza %.2f (%s, punti %d)', [own, plain, NoiseMethodNames[n.Method], n.Spots]), own < plain * 1.1);
  finally best.Free; a.Free; r.Free; cp.Free; end;
end;

procedure TTestChoices.ChoiceForAZone;
var cp: TControlPoint; r: TBaseRenderer; n: TNoiseSettings; o, a: TScanBuffer;
begin
  cp := Flame(4); r := Kept(cp); o := Shown(r, cp, DefaultNoise); a := nil;
  try
    AssertTrue(Choose(r, twZone, n, '50,30,100,80')); AssertEquals('la zona resta', '50,30,100,80', n.Zone.Text); AssertTrue(n.Active); a := Shown(r, cp, n);
    AssertTrue('fuori meno che dentro: ' + IntToStr(n.Rest), (n.Rest >= 0) and (n.Rest <= 75)); AssertEquals('fuori', n.Rest > 0, DiffIn(o, a, 0, 0, 90, H) > 0); AssertTrue('dentro', DiffIn(o, a, 100, 46, W, 120) > 0); AssertEquals(100, n.Amount);
    AssertTrue('una zona piccolissima si allarga da sola', Choose(r, twZone, n, '50,50,50.5,50.5')); AssertEquals('50,50,50.5,50.5', n.Zone.Text);
  finally o.Free; a.Free; r.Free; cp.Free; end;
end;

// solo l'intensita': algoritmo e valori restano, l'errore scende o resta quello, e fuori dalla zona meno che dentro
procedure TTestGoals.AmountAlone;
var cp: TControlPoint; r: TBaseRenderer; best, a: TScanBuffer; n, m, k: TNoiseSettings; t: TNoiseTuner; where: TTuneWhere; given, own, none: Double; v, x: Integer;
begin
  cp := Flame(800); r := NewRenderer(cp, 3); r.Render; best := Picture(r); r.Free; cp.sample_density := 4; r := Kept(cp);
  try
    a := Shown(r, cp, DefaultNoise); none := Diff(best, a); a.Free;
    // troppo forte, troppo debole
    for v := 0 to 1 do begin
      n := Noise(nmAdaptive); if v = 0 then n.Params[npPoints] := 400 else n.Params[npPoints] := 5; if v = 0 then n.Params[npSpread] := 15; k := n; a := Shown(r, cp, n); given := Diff(best, a); a.Free;
      t := TNoiseTuner.Create(r, twWhole, n.Zone, 3); try AssertTrue(t.RunAmount(n)); AssertEquals('', t.Problem); finally t.Free; end;
      if GetEnvironmentVariable('APO_VERBOSE') <> '' then begin Write('v', v, ' scelta ', n.Amount, ':'); m := k; for x in TArray<Integer>.Create(0, 20, 50, 65, 80, 100, 125, 150, 200) do begin m.Amount := x; a := Shown(r, cp, m); Write(' ', x, '=', Diff(best, a):0:2); a.Free; end; WriteLn; end;
      if v = 0 then AssertTrue('meno: ' + IntToStr(n.Amount), n.Amount < 100) else AssertTrue('di piu'': ' + IntToStr(n.Amount), n.Amount > 100);
      a := Shown(r, cp, n); own := Diff(best, a); a.Free; AssertTrue(Format('%d%%: %.2f, prima %.2f, senza %.2f', [n.Amount, own, given, none]), (own < given) and (own < none));
      m := n; m.Amount := 100; AssertTrue('il resto non cambia', CompareMem(@m, @k, SizeOf(m)));
    end;
    for where in [twSparse, twDense, twZone] do begin
      n := Noise(nmNonLocal); if where = twZone then n.Zone.FromText('40,20,80,80'); k := n; t := TNoiseTuner.Create(r, where, n.Zone, 3); try AssertTrue(t.RunAmount(n)); finally t.Free; end;
      case where of twSparse: AssertTrue(n.Balance > 0); twDense: AssertTrue(n.Balance < 0); else AssertTrue((n.Balance = 0) and (n.Rest <= 75)); end; AssertTrue(CompareMem(@n.Values, @k.Values, SizeOf(n.Values)) and (n.Method = k.Method)); AssertEquals(k.Zone.Text, n.Zone.Text);
    end;
    n := Noise(nmNone); t := TNoiseTuner.Create(r, twWhole, n.Zone, 3); try AssertFalse('niente da regolare', t.RunAmount(n)); finally t.Free; end;
  finally best.Free; r.Free; cp.Free; end;
end;

// quanto rumore toglie, contro quello vero: due rendering dello stesso frattale, prima e dopo
procedure TTestGoals.AsMuchAsAsked;
var cp: TControlPoint; r, s: TBaseRenderer; a, b: TScanBuffer; n: TNoiseSettings; t: TNoiseTuner; goal: Integer; before, after: Double;
begin
  cp := Flame(4); r := Kept(cp); s := Kept(cp);
  try
    a := Shown(r, cp, DefaultNoise); b := Shown(s, cp, DefaultNoise); before := Diff(a, b); a.Free; b.Free;
    for goal in TArray<Integer>.Create(40, 70, 0) do begin
      n := Noise(nmNone); t := TNoiseTuner.Create(r, twWhole, n.Zone, 3); t.Goal := goal;
      try
        AssertTrue(t.Run(n)); AssertEquals('', t.Problem); AssertEquals(100, n.Amount); AssertTrue(n.Active); if goal > 0 then AssertEquals('quanto chiesto', goal / 100, t.Removed, 0.03);
        a := Shown(r, cp, n); b := Shown(s, cp, n); after := Diff(a, b); a.Free; b.Free; AssertEquals(Format('%d: dice %.2f', [goal, t.Removed]), 1 - after / before, t.Removed, 0.15);
      finally t.Free; end;
    end;
  finally r.Free; s.Free; cp.Free; end;
end;

type
  // lo ferma dopo un certo numero di prove, anche a metà di una
  THalter = class Tuner: TNoiseTuner; After: Integer; procedure Watch(p: Double); end;
  THalterThread = class(TThread) Tuner: TNoiseTuner; Delay: Integer; procedure Execute; override; end;

procedure THalter.Watch(p: Double); begin if Tuner.Tried >= After then Tuner.Stopped := True; end;
procedure THalterThread.Execute; begin Sleep(Delay); Tuner.Stopped := True; end;

// fermato, il migliore fino a quel momento è davvero migliore di niente, e l'originale non cambia
procedure TTestGoals.StoppedInTheMiddle;
var cp: TControlPoint; r: TBaseRenderer; best, a: TScanBuffer; n, first: TNoiseSettings; t: TNoiseTuner; h: THalter; k: Integer; plain, own, removed, wrong: Double; q: THalterThread; start: QWord;
begin
  cp := Flame(800); r := NewRenderer(cp, 3); r.Render; best := Picture(r); r.Free; cp.sample_density := 4; r := Kept(cp); h := THalter.Create;
  try
    a := Shown(r, cp, DefaultNoise); plain := Diff(best, a); a.Free;
    for k in TArray<Integer>.Create(0, 6, 15) do begin
      n := Noise(nmNone); first := n; t := TNoiseTuner.Create(r, twWhole, n.Zone, 3); h.Tuner := t; h.After := k; t.OnProgress := h.Watch;
      try
        AssertFalse('fermato', t.Run(n)); AssertTrue('non cambia da solo', CompareMem(@n, @first, SizeOf(n))); AssertEquals('ne ha trovato uno', k > 0, t.BestSoFar(n, removed, wrong)); if k = 0 then continue;
        AssertTrue(n.Method <> nmNone); AssertTrue(Format('toglie %.2f', [removed]), (removed > 0.2) and (removed <= 1)); a := Shown(r, cp, n); own := Diff(best, a); a.Free; AssertTrue(Format('%d prove: %.2f, senza %.2f', [k, own, plain]), own < 0.7 * plain);
      finally t.Free; end;
    end;
    // da un altro thread, in un momento qualsiasi: subito, e senza prendere per buona una prova lasciata a metà
    for k in TArray<Integer>.Create(700, 1100, 1700, 2300) do begin
      n := Noise(nmNone); t := TNoiseTuner.Create(r, twWhole, n.Zone, 3); q := THalterThread.Create(True); q.Tuner := t; q.Delay := k; start := GetTickCount64; q.Start;
      try
        AssertFalse('fermato', t.Run(n)); start := GetTickCount64 - start; AssertTrue(Format('si ferma in %d ms', [start - k]), start < k + 3000); if not t.BestSoFar(n, removed, wrong) then continue;
        a := Shown(r, cp, n); own := Diff(best, a); a.Free; AssertTrue(Format('%d ms: %.2f, senza %.2f', [k, own, plain]), own < 0.8 * plain);
      finally q.WaitFor; q.Free; t.Free; end;
    end;
  finally h.Free; r.Free; best.Free; cp.Free; end;
end;

// l'algoritmo resta quello dato, anche se un altro sarebbe migliore; senza, non c'e' niente da fare
procedure TTestGoals.ValuesOfTheGivenMethod;
var cp: TControlPoint; r: TBaseRenderer; best, a: TScanBuffer; n: TNoiseSettings; t: TNoiseTuner; m: TNoiseMethod; given, own: Double;
begin
  cp := Flame(800); r := NewRenderer(cp, 3); r.Render; best := Picture(r); r.Free; cp.sample_density := 4; r := Kept(cp);
  try
    for m in TArray<TNoiseMethod>.Create(nmAdaptive, nmBilateral, nmNone) do begin
      n := Noise(m); if n.Has(npPoints) then n.Params[npPoints] := 3; if n.Has(npStrength) then n.Params[npStrength] := 3; a := Shown(r, cp, n); given := Diff(best, a); a.Free;
      t := TNoiseTuner.Create(r, twWhole, n.Zone, 3); t.KeepMethod := True; try AssertEquals(NoiseMethodNames[m], m <> nmNone, t.Run(n)); AssertEquals('', t.Problem); AssertTrue(n.Method = m); finally t.Free; end;
      if m = nmNone then continue; a := Shown(r, cp, n); own := Diff(best, a); a.Free; AssertTrue(Format('%s: %.2f, prima %.2f', [NoiseMethodNames[m], own, given]), own < given); if GetEnvironmentVariable('APO_VERBOSE') <> '' then WriteLn(NoiseMethodNames[m], ' ', own:0:2, ' prima ', given:0:2);
    end;
  finally best.Free; r.Free; cp.Free; end;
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

// gli strati: ognuno solo nei posti suoi, sopra la regolazione di tutta l'immagine
procedure TTestTuning.LayersAreWrittenAndRead;
var l, m: TNoiseLayer; n, k: TNoiseSettings; s, wrong: string; i: Integer;
begin
  AssertTrue(l.FromText('density=0-33/shapes=20-60/soft=5/method=adaptive/points=40/uniform=0/detail=7/amount=150', wrong)); AssertEquals('', wrong);
  AssertEquals('density=0-33/shapes=20-60/soft=5/method=adaptive/points=40/spread=8/minimum=0/uniform=0/detail=7/amount=150', l.Text); AssertTrue(m.FromText(l.Text, wrong)); AssertTrue('uguale', CompareMem(@l, @m, SizeOf(l)));
  AssertTrue('i valori prima del metodo', m.FromText('points=3/method=adaptive', wrong)); AssertEquals(3, m.Values[npPoints]); AssertEquals(100, m.PointsTo);
  for s in TArray<string>.Create('density=50-20', 'density=0-101', 'density=5', 'shapes=a-b', 'soft=101', 'method=median', 'method=boh', 'spread=5', 'strength=0', 'detail=-1', 'amount=501', 'boh=1', 'x') do begin AssertFalse(s, m.FromText(s, wrong)); AssertEquals(s, wrong); end;
  n := Noise(nmStatistical); AssertFalse(n.Changed); s := NoiseToText(n); n.AddLayer(l); AssertTrue(n.Changed and n.Layered and n.ByDensity); AssertTrue('più lungo', Length(NoiseToText(n)) > Length(s));
  AssertTrue(m.FromText('method=none/shapes=80-100', wrong)); n.AddLayer(m); AssertTrue(NoiseFromText(NoiseToText(n), k)); AssertTrue('nel file', CompareMem(@n, @k, SizeOf(n))); AssertTrue('senza strati, come prima', NoiseFromText(s, k) and not k.Layered);
  AssertTrue('opzioni: ' + NoiseToOptions(n), Pos(' --noise-layer ' + l.Text + ' --noise-layer ' + m.Text, NoiseToOptions(n)) > 0);
  for i := 1 to 12 do n.AddLayer(l); AssertEquals(MAX_NOISE_LAYERS, n.LayerCount); n.RemoveLayer(0); AssertEquals(MAX_NOISE_LAYERS - 1, n.LayerCount); AssertTrue('il secondo è il primo', n.Layers[0].Method = nmNone); n.RemoveLayer(99); n.RemoveLayer(-1); AssertEquals(MAX_NOISE_LAYERS - 1, n.LayerCount);
  n.Reset; AssertFalse(n.Layered);
  // la quantità di tutta l'immagine vale anche per loro
  n := Noise(nmStatistical); n.AddLayer(l); n.Amount := 50; AssertEquals(75, n.LayerSettings(0).Amount); n.Amount := 200; AssertEquals(300, n.Applied.Layers[0].Amount); n.Amount := 0; AssertFalse(n.Active);
  n := Noise(nmStatistical); n.Detail := 20; n.AddLayer(l); n.LeaveOriginal(50); AssertEquals(60, n.Detail); AssertEquals(53, n.Layers[0].Detail);
end;

procedure TTestTuning.LayersOnlyInTheirPlaces;
var cp: TControlPoint; r: TBaseRenderer; o, b, a, c: TScanBuffer; n, g: TNoiseSettings; l: TNoiseLayer; wrong: string; x, y, k: Integer; near_: array[0..2] of Integer; same: Boolean;
begin
  cp := Flame(20); r := Kept(cp); o := Shown(r, cp, DefaultNoise); g := Noise(nmStatistical); g.Params[npStrength] := 80; b := Shown(r, cp, g); a := nil; c := nil;
  try
    AssertTrue('serve una differenza', Diff(o, b) > 1);
    // ovunque: è come se fosse la regolazione di tutta l'immagine
    AssertTrue(l.FromText('method=statistical/strength=80', wrong)); n := Noise(nmNone); n.AddLayer(l); a := Shown(r, cp, n); AssertEquals('uno strato dappertutto', 0, Diff(a, b), 0.001); FreeAndNil(a);
    // e uno vuoto lascia tutto com'era
    AssertTrue(l.FromText('method=none', wrong)); n := g; n.AddLayer(l); a := Shown(r, cp, n); AssertEquals('niente dappertutto', 0, Diff(a, o), 0.001); FreeAndNil(a);
    // dove i punti sono pochi: ogni punto è come sotto, come sopra o sul bordo
    AssertTrue(l.FromText('method=none/density=0-50/soft=0', wrong)); n := g; n.AddLayer(l); a := Shown(r, cp, n); FillChar(near_, SizeOf(near_), 0);
    for y := 0 to a.Height - 1 do for x := 0 to a.Width - 1 do begin
      same := True; for k := 0 to 2 do same := same and (Abs(PByte(a[y])[x * 3 + k] - PByte(o[y])[x * 3 + k]) <= 1); if same then begin Inc(near_[0]); Continue; end;
      same := True; for k := 0 to 2 do same := same and (Abs(PByte(a[y])[x * 3 + k] - PByte(b[y])[x * 3 + k]) <= 1); if same then Inc(near_[1]) else Inc(near_[2]);
    end;
    AssertTrue(Format('com''era %d, ridotti %d, altri %d', [near_[0], near_[1], near_[2]]), (near_[0] > 200) and (near_[1] > 200) and (near_[2] * 12 < a.Width * a.Height));
    AssertTrue(l.FromText('method=adaptive/density=0-60/shapes=0-70', wrong)); n := g; n.AddLayer(l); FreeAndNil(a); a := Shown(r, cp, n);
    AssertTrue('cambia', Diff(a, b) > 0.1); c := Shown(r, cp, n); AssertEquals('ripetibile', 0, Diff(a, c), 0);
  finally o.Free; b.Free; a.Free; c.Free; r.Free; cp.Free; end;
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
  RegisterTest('Scelte', TTestChoices.Suite); RegisterTest('Obiettivi', TTestGoals.Suite);
end.
