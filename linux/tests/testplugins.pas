{ Un test per ogni plugin caricato, piu' i controlli sull'insieme. }
unit testplugins;
{$mode delphi}{$H+}
interface
uses Classes, SysUtils, Math, Generics.Collections, fpcunit, testregistry, ControlPoint, XForm, XFormMan, BaseVariation, Global, varGenericPlugin;
type
  TTestPluginSet = class(TTestCase)
  published
    procedure EveryLibraryIsLoaded;
    procedure NamesAreUnique;
    procedure PluginsLoadWhenUsed;
    procedure PluginsLoadFromAnotherThread;
    procedure RandomPluginsLoadAtStart;
    procedure CatalogDescribesEveryPlugin;
    procedure UnusableFileIsReportedOnce;
    procedure RandomValuesMakeSense;
    procedure RandomValuesAreOptional;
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
    AssertTrue(l.FromCatalog('manca.so'#9#9'manca'#9'3'#9'manca_a=2.5'));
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
    n := VarNames(v); said := '';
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
    AssertTrue(l.FromCatalog('altro.so'#9#9'altro'#9'3C'#9'altro_a=2.5')); AssertFalse(l.CanRandomize);
    v := l.GetInstance; try AssertFalse(v.Randomize); a := 0; v.GetVariable('altro_a', a); AssertEquals(2.5, a, 0); finally v.Free; end;
    AssertTrue(l.FromCatalog('altro.so'#9#9'altro'#9'3CR'#9'altro_a=2.5')); AssertTrue(l.CanRandomize);
    AssertTrue(Pos(#9'3CR'#9, l.ToCatalog) > 0);
  finally l.Free; end;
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
    // pre_ e post_ lavorano sul risultato di un'altra variazione
    if (Pos('pre_', VarNames(FIndex)) = 1) or (Pos('post_', VarNames(FIndex)) = 1) then x.SetVariation(0, 1);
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
