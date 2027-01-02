{ Un test per ogni plugin caricato, piu' i controlli sull'insieme. }
unit testplugins;
{$mode delphi}{$H+}
interface
uses Classes, SysUtils, Math, Generics.Collections, fpcunit, testregistry, ControlPoint, XForm, XFormMan, BaseVariation, Global, varGenericPlugin, VariationGroups, Main;
type
  TTestPluginSet = class(TTestCase)
  published
    procedure EveryLibraryIsLoaded;
    procedure NamesAreUnique;
    procedure EveryVariationHasItsGroup;
    procedure ClassicVariationsFollowTheFormulas;
    procedure PluginsLoadWhenUsed;
    procedure PluginsLoadFromAnotherThread;
    procedure RandomPluginsLoadAtStart;
    procedure CatalogDescribesEveryPlugin;
    procedure UnusableFileIsReportedOnce;
    procedure RandomValuesMakeSense;
    procedure RandomValuesAreOptional;
    procedure PluginsSayTheirGroup;
    procedure OldEpispiralAndBubbles;  // i valori vengono dalle plugin di Apophysis 2.09
    procedure OldHoleIsConverted;      // usa un plugin: dopo quelli che li contano
    procedure PetalsInAnyOrder;
    procedure OldNamesStillOpen;
    procedure NoNewCopies;
  end;
  TPluginCase = class(TTestCase)
  private
    FIndex: Integer;
  protected
    procedure RunTest; override;
  public
    constructor CreateFor(index: Integer);
  end;
procedure RegisterPluginTests;      // da chiamare dopo InitializePlugins
implementation

procedure TTestPluginSet.EveryLibraryIsLoaded;
var r: TSearchRec; n: Integer;
begin
  n := 0;
  if FindFirst(PluginPath + PluginMask, faAnyFile, r) = 0 then repeat Inc(n) until FindNext(r) <> 0;
  SysUtils.FindClose(r);
  AssertTrue('nessun plugin in ' + PluginPath, n > 0);
  AssertEquals('librerie presenti e variazioni registrate', n, NrVar - NumBuiltinVars);
end;

procedure TTestPluginSet.NamesAreUnique;
var l: TStringList; i: Integer;
begin
  l := TStringList.Create;
  try
    l.Sorted := True; l.Duplicates := dupError;
    for i := 0 to NrVar - 1 do begin AssertTrue('nome vuoto', VarNames(i) <> ''); l.Add(VarNames(i)); end;
  finally l.Free; end;
end;

procedure TTestPluginSet.EveryVariationHasItsGroup;
var i, n, g: Integer; seen: array of Boolean; l: TGroupedVariations;
begin
  l := GroupedVariations; SetLength(seen, NrVar); n := 0; g := -1;
  for i in l do if i < 0 then begin AssertTrue('gruppi in ordine', -1 - i > g); g := -1 - i; AssertTrue(VariationGroupName(g) <> ''); end
    else begin AssertFalse(VarNames(i), seen[i]); seen[i] := True; Inc(n); AssertEquals(VarNames(i), g, GroupOfVariation(VarNames(i)));
      AssertTrue(VarNames(i) + ' non ha un gruppo', g <> OTHER_VARIATIONS); end;
  for i := 0 to NrVar - 1 do if StandsAlone(VarNames(i)) then begin AssertFalse('da sola', seen[i]); Inc(n); end;
  AssertEquals('ci sono tutte', NrVar, n);
  AssertEquals(OTHER_VARIATIONS, GroupOfVariation('mai_vista')); AssertEquals(GroupOfVariation('julian'), GroupOfVariation('post_julian'));
end;

// quelle di Apophysis 2.09, su un triangolo che non e' quello di partenza: alcune usano i suoi numeri
procedure TTestPluginSet.ClassicVariationsFollowTheFormulas;
const w = 0.8; c = 0.3; d = 1.1; e = 0.7; f = -0.4;
var cp: TControlPoint;
  procedure One(const name: string; tx, ty, x, y: Double; other: Boolean = False);
  var k, v: Integer; p: TCPpoint; ix, iy: Double;
  begin
    v := GetVariationIndex(name); AssertTrue(name + ' manca', v >= 0);
    for k := 0 to NrVar - 1 do cp.xform[0].SetVariation(k, 0); cp.xform[0].SetVariation(v, w);
    cp.xform[0].c[0, 0] := 1; cp.xform[0].c[0, 1] := 0; cp.xform[0].c[1, 0] := c; cp.xform[0].c[1, 1] := d; cp.xform[0].c[2, 0] := e; cp.xform[0].c[2, 1] := f;
    cp.xform[0].Prepare;
    iy := (ty - f) / d; ix := tx - e - c * iy;       // il triangolo porta questo punto in (tx, ty)
    p.x := ix; p.y := iy; p.z := 0; p.c := 0; cp.xform[0].NextPoint(p);
    if other and (Abs(p.x - w * x) > 1e-9) then begin x := -x; y := -y; end;     // julia: una delle due radici, a caso
    AssertEquals(name + ' x', w * x, p.x, 1e-9); AssertEquals(name + ' y', w * y, p.y, 1e-9);
  end;
  procedure All(x, y: Double);
  var r, a, t, dx: Double; v: Double;
  begin
    r := Sqrt(x * x + y * y); a := ArcTan2(x, y);
    One('heart', x, y, r * Sin(r * a), -r * Cos(r * a));
    One('julia', x, y, Sqrt(r) * Cos(a / 2), Sqrt(r) * Sin(a / 2), True);
    One('bent', x, y, IfThen(x < 0, 2 * x, x), IfThen(y < 0, y / 2, y));
    One('waves', x, y, x + c * Sin(y / (e * e)), y + d * Sin(x / (f * f)));
    One('popcorn', x, y, x + e * Sin(Tan(3 * y)), y + f * Sin(Tan(3 * x)));
    One('exponential', x, y, Exp(x - 1) * Cos(Pi * y), Exp(x - 1) * Sin(Pi * y));
    One('power', x, y, Power(r, x / r) * y / r, Power(r, x / r) * x / r);
    One('cosine', x, y, Cos(Pi * x) * Cosh(y), -Sin(Pi * x) * Sinh(y));
    dx := e * e; t := 2 * r - dx * (2 * Int((r / dx + 1) / 2) + r);
    One('rings', x, y, t * y / r, t * x / r);
    dx := Pi * e * e; if Frac((a + f) / dx) > 0.5 then t := a - dx / 2 else t := a + dx / 2;
    One('fan', x, y, r * Cos(t), r * Sin(t));
    One('sinq', x, y, Sin(x) * Cosh(y), Cos(x) * Sinh(Abs(y)) * Sign(y));
    v := 0.4; cp.xform[0].SetVariable('blob_low', v); v := 1.2; cp.xform[0].SetVariable('blob_high', v); v := 3; cp.xform[0].SetVariable('blob_waves', v);
    t := 0.4 + 0.8 * (0.5 + 0.5 * Sin(3 * a)); One('blob', x, y, t * x, t * y);
    v := 0.5; cp.xform[0].SetVariable('perspective_angle', v); v := 2; cp.xform[0].SetVariable('perspective_dist', v);
    t := 2 / (2 - y * Sin(Pi / 4)); One('perspective', x, y, x * t, y * Cos(Pi / 4) * t);
  end;
begin
  cp := TControlPoint.Create;
  try cp.xform[0].density := 1; All(0.37, 0.61); All(-0.9, 0.25); All(0.5, -1.3); All(-0.2, -0.45);
  finally cp.Free; end;
end;

// senza spessore l'epispirale è la curva; "bwraps7" non divideva il guadagno per la misura delle bolle
procedure TTestPluginSet.OldEpispiralAndBubbles;
  procedure One(const what: string; x, y, ex, ey: Double);
  var cp: TControlPoint; p: TCPpoint;
  begin
    cp := TControlPoint.Create;
    try
      MainForm.ParseXML(cp, '<flame name="a" size="100 100" center="0 0" scale="25" background="0 0 0" brightness="4" gamma="4">' +
        '<xform weight="1" color="0" ' + what + ' coefs="1 0 0 1 0 0"/></flame>', True);
      cp.Prepare; cp.xform[0].Prepare; p.x := x; p.y := y; p.z := 0; p.c := 0; cp.xform[0].NextPoint(p);
      AssertEquals(what, ex, p.x, 1e-7); AssertEquals(what, ey, p.y, 1e-7);
    finally cp.Free; end;
  end;
  procedure Bubble(cell, space, gain, twist, x, y: Double);
  var cx, cy, lx, ly, r, g, m, k, s, c: Double;
  begin
    r := 0.5 * cell / (1 + space * space); g := gain * gain + 1e-6; m := g * r; if m > 2 then m := 1 else m := m / (m * m / 4 + 1);
    cx := (Floor(x / cell) + 0.5) * cell; cy := (Floor(y / cell) + 0.5) * cell; lx := (x - cx) * g; ly := (y - cy) * g;
    k := r / m / ((lx * lx + ly * ly) / 4 + 1); lx := lx * k; ly := ly * k; SinCos(twist * (1 - (lx * lx + ly * ly) / (r * r)), s, c);
    One(Format('bwraps7="1" bwraps7_cellsize="%g" bwraps7_space="%g" bwraps7_gain="%g" bwraps7_inner_twist="%g" bwraps7_outer_twist="0"', [cell, space, gain, twist]),
      x, y, cx + c * lx + s * ly, cy - s * lx + c * ly);
  end;
var a: Double;
begin
  a := ArcTan2(0.3, 1.1);
  One('Epispiral="1" Epispiral_n="6" Epispiral_thickness="0" Epispiral_holes="0"', 1.1, 0.3, Cos(a) / Cos(6 * a), Sin(a) / Cos(6 * a));
  AssertEquals('dalla plugin', -37.43525, 1 / Cos(6 * a), 1e-5);
  One('Epispiral="1" Epispiral_n="6" Epispiral_thickness="0" Epispiral_holes="0.3"', 1.1, 0.3, Cos(a) * (1 / Cos(6 * a) - 0.3), Sin(a) * (1 / Cos(6 * a) - 0.3));
  Bubble(1, 0, 1.6, 1.2, 0.3, 0.7); Bubble(0.5, 0.2, 2, 0, 0.3, -0.2); Bubble(2, 0, 2.5, -0.7, 0.8, 1.3);
end;

// il plugin del 2010 aveva solo il raggio, e il peso valeva anche per quello
procedure TTestPluginSet.OldHoleIsConverted;
  procedure One(const what: string; x, y, radius: Double);
  var cp: TControlPoint; p: TCPpoint; r: Double;
  begin
    cp := TControlPoint.Create;
    try
      MainForm.ParseXML(cp, '<flame name="a" size="100 100" center="0 0" scale="25" background="0 0 0" brightness="4" gamma="4">' +
        '<xform weight="1" color="0" ' + what + ' coefs="1 0 0 1 0 0"/></flame>', True);
      cp.Prepare; cp.xform[0].Prepare; p.x := x; p.y := y; p.z := 0; p.c := 0; r := Sqrt(x * x + y * y); cp.xform[0].NextPoint(p);
      AssertEquals(what, radius * x / r, p.x, 1e-9); AssertEquals(what, radius * y / r, p.y, 1e-9);
    finally cp.Free; end;
  end;
begin
  if GetVariationIndex('hole') < 0 then exit;
  One('hole="0.5" hole_radius="0.6"', 0.3, 0.4, 0.5 * (0.5 + 0.6));
  One('hole="0.5" hole_radius="0.6"', -0.3, -0.4, 0.5 * (0.5 + 0.6));
  One('hole="0.5" hole_a="0" hole_inside="0" hole_radius="0.6"', 0.3, 0.4, 0.5 * 0.5 + 0.6);      // salvato da noi: resta com'e'
  One('hole="0.5" hole_a="0" hole_inside="0"', 0.3, 0.4, 0.5 * 0.5 + 1);
end;

// i nomi di prima ("Transform1"...) aprono le variazioni di adesso, con gli stessi valori delle plugin originali
procedure TTestPluginSet.OldNamesStillOpen;
  procedure One(const what: string; x, y, ex, ey: Double);
  var cp: TControlPoint; p: TCPpoint;
  begin
    cp := TControlPoint.Create;
    try
      MainForm.ParseXML(cp, '<flame name="a" size="100 100" center="0 0" scale="25" background="0 0 0" brightness="4" gamma="4">' +
        '<xform weight="1" color="0" ' + what + ' coefs="1 0 0 1 0 0"/></flame>', True);
      cp.Prepare; cp.xform[0].Prepare; p.x := x; p.y := y; p.z := 0; p.c := 0; cp.xform[0].NextPoint(p);
      AssertEquals(what, ex, p.x, 1e-9); AssertEquals(what, ey, p.y, 1e-9);
    finally cp.Free; end;
  end;
var c: Double;
begin
  if GetVariationIndex('sinerot') < 0 then exit;
  One('Transform1="1" Transform1_var1="0.353" Transform1_var2="-3.252"', 0.4, 0.7, 0.4 * 0.353, 0.7 * -3.252);
  One('Transform1="0.5" Transform1_var1="4" Transform1_var2="9"', 0.4, 0.7, 0.8, 2.1);
  c := Power(1.339, 0.4) / Power(0.837, 0.7); One('Variation1="1" Variation1_var1="-1.339" Variation1_var2="0.837"', 0.4, 0.7, 0.4 * c, 0.7 / c);
  c := 0.242 * 2 * Cos(2 * ArcTan2(0.4, 0.7)); One('Variation2="0.242" Variation2_var1="2" Variation2_var2="1"', 0.4, 0.7, c * Cos(ArcTan2(0.4, 0.7)), c * Sin(ArcTan2(0.4, 0.7)));
  One('variation3_1="1" variation3_1_x1="1.307" variation3_1_r="-3.576" variation3_1_y2="10.559"', 0.4, 0.7, Sin(1.307) * 0.4 - 3.576 * 0.7, 3.576 * 0.4 + Sin(10.559 * 0.7));
  One('sigmoid="1" sigmoid_shiftxt="1" sigmoid_shifty="2"', 0.4, 0.7, 3 * (1 / (1 + Exp(-2)) - 0.5), 2 * (1 / (1 + Exp(-7)) - 0.5));
  One('sigmoid="1" sigmoid_shiftx="1" sigmoid_shifty="2"', 0.4, 0.7, 2 * (1 / (1 + Exp(-2)) - 0.5), 2 * (1 / (1 + Exp(-7)) - 0.5));
  AssertTrue('un nome vecchio che conosciamo', ScanVariations('Transform1')); AssertTrue(ScanVariables('Variation2_var2')); AssertFalse(ScanVariations('Transform9'));
end;

// fra le variazioni aggiunte il 1/1/2027 nessuna è identica a un'altra (parenti sì: powscale e strangelinear2 di linear, sigmoidxt di sigmoid, ovoid di spherical). SPS no: uno dei suoi 45 modi è linear
procedure TTestPluginSet.NoNewCopies;
const New: array[0..28] of string = ('GlynnSim2', 'GlynnSim3', 'SuperShape3d', 'Truchet', 'boarders', 'checkers', 'cylindroid', 'expstretch', 'farblur', 'layered_spiral', 'lazyTravis', 'loq', 'ovoid', 'polygonal',
  'pow_block', 'powscale', 'rosecurve', 'sigmoidxt', 'sinerot', 'sinusoidalxy', 'sinusoidalxz', 'sinusoidalyz', 'star', 'strangelinear2', 'swirl2', 'tri_boarders2', 'waves2_wf', 'waves2b', 'wedge_julia');
  N = 60;
type TOut = array[0..N - 1, 0..2] of Double;
var outs: array of TOut; good: array of Boolean; v, k, i, a: Integer; cp: TControlPoint; p: TCPpoint; w, r: Double; again: TOut; found: string; one: string;
  function Run(v: Integer; out o: TOut): Boolean;
  var i, k: Integer;
  begin
    Result := True; cp := TControlPoint.Create;
    try
      cp.xform[0].density := 1; w := 0; cp.xform[0].SetVariation(0, w); w := 0.7; cp.xform[0].SetVariation(v, w);
      // coi valori iniziali molte sono "linear": valori qualunque, gli stessi nello stesso ordine
      k := 0; for i := 0 to GetNrVariableNames - 1 do if GetVariationIndexFromVariableNameIndex(i) = v then begin
        cp.xform[0].GetVariable(GetVariableNameAt(i), w); w := w + 0.37 + 0.41 * k; cp.xform[0].SetVariable(GetVariableNameAt(i), w); Inc(k); end;
      cp.Prepare; cp.xform[0].Prepare;
      for i := 0 to N - 1 do begin
        p.x := 1.7 * Sin(i * 2.399 + 0.3) * Sqrt((i + 1) / N); p.y := 1.7 * Cos(i * 2.399 + 0.3) * Sqrt((i + 1) / N); p.z := 0.4 * Sin(i); p.c := 0.3;
        try cp.xform[0].NextPoint(p) except Result := False; exit end;
        if IsNan(p.x) or IsNan(p.y) or (Abs(p.x) > 1e6) or (Abs(p.y) > 1e6) then begin Result := False; exit; end;
        o[i, 0] := p.x; o[i, 1] := p.y; o[i, 2] := p.z;
      end;
    finally cp.Free; end;
  end;
  function Rest(const a, b: TOut): Double;
  var i, c: Integer;
  begin Result := 0; for i := 0 to N - 1 do for c := 0 to 2 do Result := Max(Result, Abs(a[i, c] - b[i, c])); end;
begin
  if GetVariationIndex('sinerot') < 0 then exit;
  SetLength(outs, NrVar); SetLength(good, NrVar); found := '';
  for v := 0 to NrVar - 1 do begin
    good[v] := Run(v, outs[v]) and Run(v, again);
    if good[v] then for i := 0 to N - 1 do if Abs(outs[v][i, 0] - again[i, 0]) + Abs(outs[v][i, 1] - again[i, 1]) > 1e-12 then good[v] := False;      // a caso: non si confronta
  end;
  k := 0;
  for one in New do begin
    a := GetVariationIndex(one); AssertTrue(one + ': manca', a >= 0); if not good[a] then continue; Inc(k);
    for v := 0 to NrVar - 1 do if (v <> a) and good[v] then begin r := Rest(outs[a], outs[v]); if r < 1e-9 then found := found + ' ' + one + '=' + Varnames(v); end;
  end;
  AssertEquals(Format('%d confrontate', [k]), '', found);
end;

// col minimo piu' grande del massimo bwrands divideva per zero
procedure TTestPluginSet.PetalsInAnyOrder;
var cp: TControlPoint; i, v: Integer; d: Double; p: TCPpoint;
begin
  v := GetVariationIndex('bwrands'); if v < 0 then exit;
  cp := TControlPoint.Create;
  try
    cp.xform[0].density := 1; cp.xform[0].SetVariation(0, 0); cp.xform[0].SetVariation(v, 1);
    d := 7; cp.xform[0].SetVariable('bwrands_minpetals', d); d := 3; cp.xform[0].SetVariable('bwrands_maxpetals', d);
    d := 0; cp.xform[0].SetVariable('bwrands_loonie_chance', d); d := 1; cp.xform[0].SetVariable('bwrands_petals_chance', d); cp.xform[0].Prepare;
    for i := 0 to 400 do begin p.x := i / 100 - 2; p.y := i / 57 - 3; p.z := 0; p.c := 0; cp.xform[0].NextPoint(p); AssertFalse(IsNan(p.x) or IsNan(p.y)); end;
  finally cp.Free; end;
end;

// I test di questo insieme girano prima di quelli dei singoli plugin: nessuno e' ancora stato usato
procedure TTestPluginSet.PluginsLoadWhenUsed;
var cp: TControlPoint; i, v, before: Integer; d: Double; p: TCPpoint;
begin
  v := NumBuiltinVars; before := LoadedPluginCount;
  AssertEquals('all''avvio nessun plugin deve essere caricato', 0, before);
  cp := TControlPoint.Create;
  try
    // leggere i parametri iniziali e preparare una fractal che non lo usa non basta a caricarlo
    for i := 0 to GetNrVariableNames - 1 do begin cp.xform[0].GetVariable(GetVariableNameAt(i), d); AssertFalse(IsNan(d)); end;
    cp.xform[0].density := 1; cp.xform[0].SetVariation(0, 1); cp.Prepare; cp.xform[0].Prepare;
    AssertEquals('non usato', 0, LoadedPluginCount);
    cp.xform[0].SetVariation(v, 1); cp.Prepare; cp.xform[0].Prepare;
    AssertEquals('usato', 1, LoadedPluginCount);
    cp.xform[1].density := 1; cp.xform[1].SetVariation(v, 0.5); cp.Prepare; cp.xform[1].Prepare;
    AssertEquals('una volta sola', 1, LoadedPluginCount);
    p.x := 0.1; p.y := 0.2; p.z := 0; p.c := 0; cp.xform[0].NextPoint(p);
  finally cp.Free; end;
end;

// L'anteprima carica i plugin nel suo thread, dove la memoria sta oltre i primi 4 GB
type
  TUser = class(TThread)
    Problem: string;
    procedure Execute; override;
  end;

procedure TUser.Execute;
var cp: TControlPoint;
begin
  try
    cp := TControlPoint.Create;
    try cp.xform[0].density := 1; cp.xform[0].SetVariation(NumBuiltinVars + 1, 1); cp.Prepare; cp.xform[0].Prepare;
    finally cp.Free; end;
  except on e: Exception do Problem := e.ClassName + ': ' + e.Message; end;
end;

procedure TTestPluginSet.PluginsLoadFromAnotherThread;
var u: TUser; before: Integer;
begin
  before := LoadedPluginCount; u := TUser.Create(True);
  try u.Start; u.WaitFor; AssertEquals('', u.Problem); AssertEquals('caricato', before + 1, LoadedPluginCount);
  finally u.Free; end;
end;

procedure TTestPluginSet.RandomPluginsLoadAtStart;
var before, v: Integer; old: Boolean;
begin
  v := NrVar - 1; before := LoadedPluginCount; old := Variations[v];
  LoadRandomPlugins; AssertEquals('nessuno scelto per le fractal casuali', before, LoadedPluginCount);
  Variations[v] := True;
  try LoadRandomPlugins; AssertEquals('scelto per le fractal casuali', before + 1, LoadedPluginCount);
  finally Variations[v] := old; end;
end;

procedure TTestPluginSet.CatalogDescribesEveryPlugin;
var l: TStringList;
begin
  l := TStringList.Create;
  try
    l.LoadFromFile(PluginCatalogFile);
    AssertEquals('una riga per plugin, piu'' l''intestazione', NrVar - NumBuiltinVars + 1, l.Count);
  finally l.Free; end;
end;

procedure TTestPluginSet.UnusableFileIsReportedOnce;
var l: TVariationPluginLoader; v: TBaseVariation; x, y, z, a, b, c: Double; before: Integer; old: Boolean; m: string; f: TCalcFunction;
begin
  before := PluginFailures; old := PluginErrorsToConsole; m := PluginMessages; PluginErrorsToConsole := True;
  l := TVariationPluginLoader.Create;
  try
    AssertTrue(l.FromCatalog('manca.so'#9#9'manca'#9'3'#9#9'manca_a=2.5'));
    v := l.GetInstance;
    try
      a := 0; AssertTrue(v.GetVariable('manca_a', a)); AssertEquals(2.5, a, 1e-12);
      x := 1; y := 2; z := 3; a := 4; b := 5; c := 6;
      v.FTx := @x; v.FTy := @y; v.FTz := @z; v.FPx := @a; v.FPy := @b; v.FPz := @c; v.vvar := 1;
      v.Prepare; v.GetCalcFunction(f); f; v.Prepare; v.GetCalcFunction(f); f;
      AssertEquals('il punto resta com''era', 15, a + b + c, 1e-12);
    finally v.Free; end;
    AssertEquals('un solo avviso', before + 1, PluginFailures);
    AssertTrue('nessuna spiegazione', PluginMessages <> m);
  finally l.Free; PluginFailures := before; PluginMessages := m; PluginErrorsToConsole := old; end;
end;

// il tasto dei valori casuali: per ogni variazione con parametri, interna o di un plugin, tante prove. I valori sono
// accettati cosi' come sono, i punti restano finiti, non enormi e non cadono tutti nello stesso posto
// (post_mirror manda apposta fuori dal disegno i punti che scarta)
procedure TTestPluginSet.RandomValuesMakeSense;
const TRIES = 40;
var cp: TControlPoint; x: TXForm; v, i, j, k, good, far, few, wide, changed: Integer; p: TCPpoint; q, w: Double; n, bad, said: string;
  x0, x1, y0, y1, z0, z1: Double; vars: TList<Integer>; before: array of Double; around: Boolean;
begin
  bad := ''; RandSeed := 7;
  for v := NRLOCVAR to NrVar - 1 do begin
    vars := GetVariables(v); if vars.Count = 0 then begin AssertFalse(VarNames(v), GetRegisteredVariation(v - NRLOCVAR).CanRandomize); continue; end;
    n := VarNames(v); said := ''; if StandsAlone(n) then begin AssertFalse(n, GetRegisteredVariation(v - NRLOCVAR).CanRandomize); continue; end;
    if not GetRegisteredVariation(v - NRLOCVAR).CanRandomize then begin bad := bad + n + ': manca' + LineEnding; continue; end;
    around := (Pos('pre_', n) = 1) or (Pos('post_', n) = 1);
    cp := TControlPoint.Create;
    try
      x := cp.xform[0]; x.Clear; x.density := 1; x.SetVariation(0, 0); if around then x.SetVariation(0, 1);
      x.SetVariation(v, IfThen(n = 'radial_blur', 0.15, 0.8));
      SetLength(before, vars.Count); few := 0; wide := 0; changed := 0;
      for i := 1 to TRIES do begin
        AssertTrue(n, x.RandomizeVariables(v));
        for j := 0 to vars.Count - 1 do begin
          q := NaN; x.GetVariable(GetVariableNameAt(vars[j]), q);
          if IsNan(q) or IsInfinite(q) then said := said + ' non finito ' + GetVariableNameAt(vars[j]);
          w := q; x.SetVariable(GetVariableNameAt(vars[j]), w); x.GetVariable(GetVariableNameAt(vars[j]), w);
          if Abs(q - w) > 1e-9 * Max(1, Abs(q)) then said := said + Format(' %s=%g non accettato (%g)', [GetVariableNameAt(vars[j]), q, w]);
          if (i > 1) and (q <> before[j]) then Inc(changed);
          before[j] := q;
        end;
        cp.Prepare; x.Prepare; good := 0; far := 0; x0 := 1e30; y0 := 1e30; z0 := 1e30; x1 := -1e30; y1 := -1e30; z1 := -1e30;
        for k := 1 to 300 do begin
          p.x := Random * 2 - 1; p.y := Random * 2 - 1; p.z := Random * 0.4 - 0.2; p.c := Random;
          x.NextPoint(p);
          if IsNan(p.x) or IsInfinite(p.x) or IsNan(p.y) or IsInfinite(p.y) then continue;
          Inc(good); if Hypot(p.x, p.y) > 20 then begin Inc(far); continue; end;
          x0 := Min(x0, p.x); x1 := Max(x1, p.x); y0 := Min(y0, p.y); y1 := Max(y1, p.y); z0 := Min(z0, p.z); z1 := Max(z1, p.z);
        end;
        if good < 285 then Inc(few);
        if (good - far < 150) or (Max(Max(x1 - x0, y1 - y0), z1 - z0) < 0.05) then Inc(wide);
      end;
      if few > 0 then said := said + Format(' punti non validi in %d prove', [few]);
      if (wide > 2) and (n <> 'post_mirror') then said := said + Format(' lontani o schiacciati in %d prove', [wide]);
      if changed < TRIES div 2 then said := said + Format(' cambiati solo %d valori', [changed]);
      if said <> '' then bad := bad + n + ':' + Copy(said, 1, 200) + LineEnding;
    finally cp.Free; end;
  end;
  AssertEquals('', bad);
end;

// un plugin di altri, senza la funzione: il tasto e' spento e la richiesta non cambia nulla
procedure TTestPluginSet.RandomValuesAreOptional;
var l: TVariationPluginLoader; v: TBaseVariation; a: Double;
begin
  l := TVariationPluginLoader.Create;
  try
    AssertTrue(l.FromCatalog('altro.so'#9#9'altro'#9'3C'#9#9'altro_a=2.5')); AssertFalse(l.CanRandomize);
    v := l.GetInstance; try AssertFalse(v.Randomize); a := 0; v.GetVariable('altro_a', a); AssertEquals(2.5, a, 0); finally v.Free; end;
    AssertTrue(l.FromCatalog('altro.so'#9#9'altro'#9'3CR'#9#9'altro_a=2.5')); AssertTrue(l.CanRandomize);
    AssertTrue(Pos(#9'3CR'#9, l.ToCatalog) > 0);
  finally l.Free; end;
end;

// gruppo e vecchia versione li dice il plugin, e restano nel catalogo; uno di altri, che non li dice, sta fra gli altri
procedure TTestPluginSet.PluginsSayTheirGroup;
var l: TVariationPluginLoader; i, old: Integer; n: string;
begin
  l := TVariationPluginLoader.Create;
  try
    AssertTrue(l.FromCatalog('altro.so'#9#9'altro'#9'3'#9#9'altro_a=2.5')); AssertEquals('', l.GroupKey); AssertFalse(l.IsLegacy);
    AssertTrue(l.FromCatalog('altro.so'#9#9'altro'#9'3L'#9'polar'#9'altro_a=2.5')); AssertEquals('polar', l.GroupKey); AssertTrue(l.IsLegacy);
    AssertEquals('altro.so'#9#9'altro'#9'3L'#9'polar'#9'altro_a=2.5', l.ToCatalog);
  finally l.Free; end;
  old := 0;
  for i := NumBuiltinVars to NrVar - 1 do begin
    n := VarNames(i); AssertTrue(n + ' non dice il suo gruppo', GetRegisteredVariation(i - NRLOCVAR).GroupKey <> '');
    AssertEquals(n, Pos('_209', n) > 0, GetRegisteredVariation(i - NRLOCVAR).IsLegacy);
    if VariationKind(i) = 3 then begin Inc(old); AssertEquals(n, GroupOfVariation(Copy(n, 1, Pos('_209', n) - 1)), GroupOfVariation(n)); end;
  end;
  AssertEquals('delle vecchie versioni', 4, old); AssertEquals(0, VariationKind(0)); AssertEquals(1, VariationKind(GetVariationIndex('julian')));
end;

constructor TPluginCase.CreateFor(index: Integer);
begin inherited CreateWith('RunTest', VarNames(index)); FIndex := index; TestName := VarNames(index); end;

procedure TPluginCase.RunTest;
var cp: TControlPoint; x: TXForm; i, k, good, moved: Integer; p: TCPpoint; v, w: Double; n: string;
begin
  cp := TControlPoint.Create;
  try
    x := cp.xform[0]; x.Clear; x.density := 1; x.SetVariation(0, 0);
    // parametri: nome presente, valore letto finito, scrittura e ripristino senza errori
    for i := 0 to GetNrVariableNames - 1 do
      if GetVariationIndexFromVariableNameIndex(i) = FIndex then begin
        n := GetVariableNameAt(i); AssertTrue('parametro senza nome', n <> '');
        v := NaN; x.GetVariable(n, v);
        AssertFalse(n + ': valore iniziale non valido', IsNan(v) or IsInfinite(v));
        w := v; x.SetVariable(n, w); w := NaN; x.GetVariable(n, w);
        AssertEquals(n + ': valore riscritto', v, w, 1e-9 * Max(1, Abs(v)));
        x.ResetVariable(n);
        x.SetVariable(n, v);
      end;
    // pre_, post_ e farblur lavorano sul risultato di un'altra variazione
    if (Pos('pre_', VarNames(FIndex)) = 1) or (Pos('post_', VarNames(FIndex)) = 1) or (VarNames(FIndex) = 'farblur') then x.SetVariation(0, 1);
    x.SetVariation(FIndex, 1);
    cp.Prepare; x.Prepare;
    RandSeed := 1; good := 0; moved := 0;
    for i := -20 to 20 do for k := -20 to 20 do begin
      p.x := i / 10 + 0.013; p.y := k / 10 - 0.017; p.z := 0.05; p.c := 0.5;
      x.NextPoint(p);
      if not (IsNan(p.x) or IsInfinite(p.x) or IsNan(p.y) or IsInfinite(p.y)) then begin
        Inc(good); if (Abs(p.x) > 1e-12) or (Abs(p.y) > 1e-12) or (Abs(p.z) > 1e-12) then   // extrude agisce solo su z
          Inc(moved);
      end;
    end;
    AssertTrue(Format('risultati finiti: %d su 1681', [good]), good > 1681 div 2);
    AssertTrue('la variazione non produce nulla', moved > 0);
  finally cp.Free; end;
end;

procedure RegisterPluginTests;
var s: TTestSuite; i: Integer;
begin
  s := TTestSuite.Create('Plugin');
  s.AddTestSuiteFromClass(TTestPluginSet);
  for i := NumBuiltinVars to NrVar - 1 do s.AddTest(TPluginCase.CreateFor(i));
  GetTestRegistry.AddTest(s);
end;
end.
