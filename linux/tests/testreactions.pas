{ Test delle reazioni dei colori: regole da sole, poi dentro il calcolo dell'immagine e nei file. }
unit testreactions;
{$mode delphi}{$H+}
interface
uses Classes, SysUtils, Math, Graphics, fpcunit, testregistry, ScanBuf, ControlPoint, cmap, RenderingCommon, RenderingInterface,
  RenderingImplementation, NoiseReduction, ColorReactions, GroupXaos, XForm, Main, testengine;
type
  TTestReactions = class(TTestCase)
  published
    procedure GradientGoesForward;
    procedure OriginalIsTheFirst;
    procedure TextRoundTrip;
    procedure InvalidTextIsRefused;
    procedure MovingGroups;
    procedure GroupsAreSaved;
    procedure FlameWithoutReactionsIsTheSame;
    procedure OnlyTheIntersectionChanges;
    procedure EachModeDoesWhatItSays;
    procedure GradientArrivesAtTheChosenPosition;
    procedure MoreCrossingMoreColor;
    procedure EveryReactionFollowsTheCrossing;
    procedure SpeedAndStrength;
    procedure OrderCounts;
    procedure ThreeGroups;
    procedure ReactionsCanChangeAfterTheRender;
    procedure SlicesAreTheSame;
    procedure NoiseReductionKeepsTheParts;
    procedure StatisticalKeepsTheGroupsApart;
    procedure BackgroundIsSeenThroughTheHole;
    procedure GroupReactsWithItself;
    procedure XaosBetweenGroups;
    procedure XaosBetweenGroupsIsSaved;
    procedure InsideIsLikeSeparateGroups;
  end;
implementation

const
  SIDE = 120;
type TSpot = array[0..2] of Double;

// tre quadrati uguali, disegnati a punti uniformi: 0 solo a sinistra, 1 solo a destra, in mezzo tutti e due
function Squares(const reactions: string; const groups: string = 'AB'; const background: string = '0 0 0'): TControlPoint;
var i: Integer; s: string;
const c: array[0..2] of string = ('0.06', '0.5', '0.3'); p: array[0..2] of string = ('-0.4 0', '0.4 0', '0 0.4');
begin
  s := '<flame name="q" size="120 120" center="0 0" scale="40" oversample="1" filter="0.4" quality="400" background="' + background + '" brightness="4" gamma="2.5" new_linear="1"';
  if reactions <> '' then s := s + ' reactions="' + reactions + '"';
  s := s + '>';
  for i := 1 to Length(groups) do
    s := s + '<xform weight="1" color="' + c[i - 1] + '" symmetry="-1" blur_square="1" coefs="1 0 0 1 0 0" post="1 0 0 1 ' + p[i - 1] + '" opacity="1" group="' + groups[i] + '"/>';
  // il gradiente va dal rosso al verde e al blu, senza grigi
  for i := 0 to 255 do
    s := s + Format('<color index="%d" rgb="%d %d %d"/>', [i, Max(0, 255 - Abs(i) * 3), Max(0, 255 - Abs(i - 100) * 3), Max(0, 255 - Abs(i - 200) * 2)]);
  Result := ParseFlame(s + '</flame>');
end;

function Render(cp: TControlPoint; memory: Integer = 0): TScanBuffer;
var r: TBaseRenderer;
begin
  if memory > 0 then begin r := TRenderWorkerMT.Create; r.MaxMem := memory; end else r := TRenderWorkerMT.Create;
  try r.NumThreads := 2; r.SetCP(cp); r.Render; Result := TScanBuffer.CreateFrom(r.GetImage); finally r.Free; end;
end;

// media dei colori (rosso, verde, blu) di un quadretto attorno a un punto
function Spot(s: TScanBuffer; cx, cy: Integer): TSpot;
var x, y, c: Integer;
begin
  for c := 0 to 2 do Result[c] := 0;
  for y := cy - 5 to cy + 5 do for x := cx - 5 to cx + 5 do
    for c := 0 to 2 do Result[c] := Result[c] + PByteArray(s[y])[x * 3 + 2 - c] / 121;
end;

function Far(const a, b: TSpot): Double;
begin Result := Max(Abs(a[0] - b[0]), Max(Abs(a[1] - b[1]), Abs(a[2] - b[2]))); end;

function Text(const a: TSpot): string;
begin Result := Format('%.0f %.0f %.0f', [a[0], a[1], a[2]]); end;

function Same(a, b: TScanBuffer): Boolean;
var y: Integer;
begin
  Result := (a.Width = b.Width) and (a.Height = b.Height);
  for y := 0 to a.Height - 1 do if Result then Result := CompareMem(a[y], b[y], a.Width * 3);
end;

const LEFT_ = 28; MIDDLE = 60; RIGHT_ = 92;     // colonne: solo il primo, tutti e due, solo il secondo

function Look(const reactions: string; x: Integer = MIDDLE; y: Integer = 60; const groups: string = 'AB'; const background: string = '0 0 0'): TSpot;
var cp: TControlPoint; s: TScanBuffer;
begin
  cp := Squares(reactions, groups, background); s := nil;
  try s := Render(cp); Result := Spot(s, x, y); finally s.Free; cp.Free; end;
end;

// con quali trasformazioni prosegue ognuna: quante volte su mille
function Follows(cp: TControlPoint; from, dest: Integer): Integer;
var i: Integer;
begin
  cp.Prepare; Result := 0;
  for i := 0 to 999 do if cp.xform[from].PropTable[i * PROP_TABLE_SIZE div 1000] = cp.xform[dest] then Inc(Result);
end;

procedure TTestReactions.XaosBetweenGroups;
var a, b: TControlPoint; i, k: Integer;
begin
  a := Squares('', 'ABA'); b := Squares('', 'ABA');
  try
    for i := 0 to 2 do for k := 0 to 2 do AssertEquals(333, Follows(a, i, k), 8);
    AssertTrue(a.groupXaos.FromText('A-B:0/B-A:3'));
    AssertEquals('mai da A a B', 0, Follows(a, 0, 1)); AssertEquals(0, Follows(a, 2, 1)); AssertEquals(500, Follows(a, 0, 2), 8); AssertEquals(143, Follows(a, 1, 1), 8);
    // lo stesso di pesi messi a mano fra le trasformazioni
    b.xform[0].modWeights[1] := 0; b.xform[2].modWeights[1] := 0; b.xform[1].modWeights[0] := 3; b.xform[1].modWeights[2] := 3;
    for i := 0 to 2 do for k := 0 to 2 do AssertEquals(Follows(b, i, k), Follows(a, i, k), 0);
    // i due si moltiplicano
    a.xform[1].modWeights[0] := 0; AssertEquals(0, Follows(a, 1, 0)); AssertEquals(750, Follows(a, 1, 2), 8);
  finally a.Free; b.Free; end;
end;

procedure TTestReactions.XaosBetweenGroupsIsSaved;
var a, b: TControlPoint; g: TGroupXaos; t: string;
const bad: array[0..5] of string = ('A-B', 'A-Z:1', 'A-B:x', 'A-B:-1', 'boh', 'A-B:1;B-A:2');
begin
  a := Squares('', 'AB'); b := nil;
  try
    AssertEquals('senza pesi nel file non c''è niente', 0, Pos('group_chaos', MainForm.RetrieveXML(a)));
    AssertTrue(a.groupXaos.FromText('A-B:0/B-A:2.5')); AssertEquals('A-B:0/B-A:2.5', a.groupXaos.AsText);
    b := ParseFlame(MainForm.RetrieveXML(a)); AssertEquals('file', a.groupXaos.AsText, b.groupXaos.AsText); FreeAndNil(b);
    b := a.Clone; AssertEquals('clone', a.groupXaos.AsText, b.groupXaos.AsText); b.Clear; AssertEquals('vuoto', '', b.groupXaos.AsText); b.Copy(a); AssertEquals('copia', a.groupXaos.AsText, b.groupXaos.AsText);
    g := a.groupXaos; for t in bad do begin AssertFalse(t, g.FromText(t)); AssertEquals(t, 'A-B:0/B-A:2.5', g.AsText); end;
  finally a.Free; b.Free; end;
end;

procedure TTestReactions.GradientGoesForward;
var i, k: Integer; a, p, v, last: Double;
begin
  // a <= p: da a fino a p
  AssertEquals(0.5, GradientForward(0.2, 0.8, 0.5), 1e-9); AssertEquals(0.8, GradientForward(0.2, 0.8, 1), 1e-9);
  // a > p: avanti fino alla fine, poi dall'inizio
  AssertEquals(0.95, GradientForward(0.8, 0.2, 0.375), 1e-9); AssertEquals(0.1, GradientForward(0.8, 0.2, 0.75), 1e-9);
  AssertEquals(0.2, GradientForward(0.8, 0.2, 1), 1e-9); AssertEquals(0.3, GradientForward(0.3, 0.3, 0.6), 1e-9);
  for i := 0 to 10 do for k := 0 to 10 do begin
    a := i / 10; p := k / 10; last := a; AssertEquals(a, GradientForward(a, p, 0), 1e-9);
    AssertTrue(Abs(Frac(GradientForward(a, p, 1) - p + 1.5) - 0.5) < 1e-9);
    v := GradientForward(a, p, 0.1); if v < last then v := v + 1; AssertTrue('torna indietro', v >= last - 1e-9);
  end;
end;

procedure TTestReactions.OriginalIsTheFirst;
var m, k: TReactionMode; r: TReaction;
begin
  AssertEquals(0, Ord(rmOriginal)); AssertEquals(20, Ord(High(TReactionMode)));
  r := DefaultReactions.Groups[0]; AssertFalse(r.Active); AssertFalse(r.Has(rpStrength));
  for m := Low(m) to High(m) do begin
    AssertTrue(ReactionModeFromName(UpperCase(ReactionModeNames[m]), k) and (k = m));
    r.Mode := m; AssertFalse(r.Changed); if m <> rmOriginal then begin r.Params[rpSpeed] := 7; AssertTrue(r.Changed); r.Reset; AssertFalse(r.Changed); end;
  end;
end;

procedure TTestReactions.TextRoundTrip;
var a, b: TReactions; g: Integer; p: TReactionParam; s: string;
begin
  a := DefaultReactions; AssertEquals('', a.AsText);
  s := 'A:add:inside/B:original:inside/C:gradient-color:inside:color=FF8000'; AssertTrue(a.FromText(s)); AssertEquals(s, a.AsText); AssertTrue(a.Groups[0].Inside and a.Groups[1].Inside and not a.Groups[3].Inside);
  s := 'A/B:screen:speed=300/C:gradient-color:color=FF8000'; AssertTrue(a.FromText(s)); AssertEquals(s, a.AsText);
  AssertEquals($FF8000, a.Groups[2].Params[rpColor]); AssertTrue(a.FromText('B/A:add')); AssertEquals('B/A:add', a.AsText); AssertEquals(1, a.Order[0]);
  RandSeed := 3;
  for g := 1 to 300 do begin
    a := DefaultReactions; a.Move(Random(8), Random(9) - 4); a.Move(Random(8), Random(9) - 4);
    a.Groups[Random(8)].Mode := TReactionMode(Random(21)); a.Groups[Random(8)].Inside := Random(2) = 0;
    with a.Groups[Random(8)] do begin
      Mode := TReactionMode(1 + Random(20));
      for p := Low(p) to High(p) do if Has(p) then Params[p] := ReactionRanges[p].Low + Random(ReactionRanges[p].High - ReactionRanges[p].Low + 1);
    end;
    s := a.AsText; AssertTrue(s, b.FromText(s)); AssertEquals(s, b.AsText); AssertTrue(s, CompareMem(@a.Order, @b.Order, SizeOf(a.Order)));
    // l'annulla separa le parole con spazi e virgole
    AssertEquals(0, Pos(' ', s) + Pos(',', s) + Pos(';', s) + Pos('"', s));
  end;
end;

procedure TTestReactions.InvalidTextIsRefused;
const Wrong: array[0..9] of string = ('A/B:boh', 'Z', 'A/A', 'A/B:add:speed', 'A/B:add:speed=x', 'A/B:add:speed=1000001', 'A/B:add:angle=20', 'A/B:gradient-color:color=ZZ', '//', 'AB');
var a: TReactions; s: string;
begin
  a := DefaultReactions; AssertTrue(a.FromText('A/B:add'));
  for s in Wrong do begin
    AssertFalse(s, a.FromText(s)); AssertEquals('A/B:add', a.AsText);
  end;
end;

procedure TTestReactions.MovingGroups;
var a: TReactions;
begin
  a := DefaultReactions; a.Move(0, 2); AssertEquals(1, a.Order[0]); AssertEquals(2, a.Order[1]); AssertEquals(0, a.Order[2]);
  a.Move(0, -2); AssertEquals('', a.AsText); a.Move(7, 5); a.Move(0, -5); AssertEquals('', a.AsText);
end;

procedure TTestReactions.GroupsAreSaved;
var cp, q: TControlPoint; l: TStringList; s: string;
begin
  s := 'B/A:gradient-to:speed=250:position=333'; cp := Squares(s, 'ACB'); q := TControlPoint.Create; l := TStringList.Create;
  try
    AssertEquals(s, cp.reactions.AsText); AssertEquals(0, cp.xform[0].group); AssertEquals(2, cp.xform[1].group); AssertEquals(1, cp.xform[2].group);
    // file
    q.Free; q := ParseFlame(MainForm.RetrieveXML(cp)); AssertEquals('file', s, q.reactions.AsText); AssertEquals('file', 2, q.xform[1].group);
    // annulla
    cp.SaveToStringlist(l); q.Free; q := TControlPoint.Create; q.ParseStringList(l); AssertEquals('annulla', s, q.reactions.AsText); AssertEquals('annulla', 2, q.xform[1].group); AssertEquals('annulla', 1, q.xform[2].group);
    // copie
    q.Free; q := cp.Clone; AssertEquals('clone', s, q.reactions.AsText); AssertEquals('clone', 2, q.xform[1].group);
    q.Clear; AssertEquals('clear', '', q.reactions.AsText); AssertEquals('clear', 0, q.xform[1].group);
    q.Copy(cp); AssertEquals('copy', s, q.reactions.AsText); AssertEquals('copy', 2, q.xform[1].group);
    // chi non le usa ha il file di sempre
    q.reactions := DefaultReactions; q.xform[1].group := 0; q.xform[2].group := 0; s := MainForm.RetrieveXML(q);
    AssertEquals(0, Pos('reactions', s) + Pos('group=', s));
  finally l.Free; q.Free; cp.Free; end;
end;

// Lo stesso calcolo con reazioni che non fanno niente: strati compresi, ogni pixel resta quello di sempre
procedure TTestReactions.FlameWithoutReactionsIsTheSame;
const Idle: array[0..2] of string = ('A/B:add:strength=0', 'A:add/B', 'A/B/C:add');
var cp: TControlPoint; r: TBaseRenderer; o, a: TScanBuffer; t: string;
begin
  cp := Squares(''); r := TRenderWorkerMT.Create; o := nil;
  try
    r.NumThreads := 2; r.KeepBuckets := True; r.KeepLayers := True; r.SetCP(cp); r.Render; o := TScanBuffer.CreateFrom(r.GetImage);
    for t in Idle do begin
      AssertTrue(cp.reactions.FromText(t)); AssertFalse(t, cp.HasReactions); AssertEquals(0, cp.ReactionMemory);
      r.UpdateImage(cp); a := TScanBuffer.CreateFrom(r.GetImage); try AssertTrue(t, Same(o, a)); finally a.Free; end;
    end;
    cp.reactions.FromText('A/B:add'); cp.xform[1].group := 0; AssertFalse('un solo gruppo', cp.HasReactions);
    cp.xform[1].group := 1; AssertTrue(cp.HasReactions); cp.xform[1].transOpacity := 0; AssertFalse('invisibile', cp.HasReactions);
  finally o.Free; r.Free; cp.Free; end;
end;

procedure TTestReactions.OnlyTheIntersectionChanges;
var cp: TControlPoint; r: TBaseRenderer; o, a: TScanBuffer; m: TReactionMode;
begin
  cp := Squares(''); r := TRenderWorkerMT.Create; o := nil;
  try
    r.NumThreads := 2; r.KeepBuckets := True; r.KeepLayers := True; r.SetCP(cp); r.Render; o := TScanBuffer.CreateFrom(r.GetImage);
    for m := Succ(rmOriginal) to High(m) do begin
      cp.reactions.Groups[1].Mode := m; cp.reactions.Groups[1].Params[rpSpeed] := 10000; r.UpdateImage(cp); a := TScanBuffer.CreateFrom(r.GetImage);
      try
        if m = rmIntersect then begin
          AssertTrue('resta l''intersezione', Far(Spot(o, MIDDLE, 60), Spot(a, MIDDLE, 60)) < 3);
          AssertTrue('il resto sparisce', Far(Spot(a, LEFT_, 60), Spot(o, 7, 7)) < 1);
        end else begin
          AssertTrue(ReactionModeNames[m] + ' cambia l''intersezione', Far(Spot(o, MIDDLE, 60), Spot(a, MIDDLE, 60)) > 12);
          AssertEquals(ReactionModeNames[m] + ': fuori', 0, Far(Spot(o, LEFT_, 60), Spot(a, LEFT_, 60)) + Far(Spot(o, RIGHT_, 60), Spot(a, RIGHT_, 60)), 0);
        end;
      finally a.Free; end;
    end;
  finally o.Free; r.Free; cp.Free; end;
end;

procedure TTestReactions.EachModeDoesWhatItSays;
var l, r, o, v: TSpot; c: Integer; b: Double;
  procedure Near(const name: string; const want, got: TSpot; tolerance: Double);
  begin AssertTrue(name + ': atteso ' + Text(want) + ', trovato ' + Text(got), Far(want, got) <= tolerance); end;
  function Grey(const a: TSpot): Double; begin Result := MaxValue(a) - MinValue(a); end;
  function Bright(const a: TSpot): Double; begin Result := 0.3 * a[0] + 0.59 * a[1] + 0.11 * a[2]; end;
begin
  l := Look('', LEFT_); r := Look('', RIGHT_); o := Look('');
  // la luminosita' cambia un poco dove i punti sono di piu': i confronti sono sul verso e sull'ordine di grandezza
  v := Look('A/B:cover:speed=10000'); b := MaxValue(v) / MaxValue(r); for c := 0 to 2 do AssertEquals('copertura', r[c] * b, v[c], 12);
  v := Look('A/B:exclude:speed=10000'); Near('esclusione', Look('', 7, 7), v, 4);
  v := Look('A/B:gray:speed=10000'); AssertTrue('grigio', Grey(v) < 3); AssertTrue('stessa luminosita''', Abs(Bright(v) - Bright(o)) < 12);
  v := Look('A/B:saturate:speed=10000'); AssertTrue('satura', Grey(v) > Grey(o));
  v := Look('A/B:add:speed=10000'); AssertTrue('additiva', (v[0] >= o[0]) and (v[1] >= o[1]) and (v[2] >= o[2]) and (Bright(v) > Bright(o) * 1.3));
  o := Look('A/B:screen:speed=10000'); AssertTrue('schermo ' + Text(o) + ', additiva ' + Text(v), Bright(o) <= Bright(v) + 7);
  v := Look('A/B:multiply:speed=10000'); AssertTrue('moltiplica', Bright(v) < Bright(o) * 0.8);
  v := Look('A/B:gradient-color:color=FF8000:speed=10000'); AssertTrue('colore ' + Text(v), (v[0] > 200) and (v[2] < 10) and (Abs(v[1] / v[0] - 128 / 255) < 0.1));
  // un giro intero riporta al colore di partenza, mezzo no
  AssertTrue('giro', Far(Look('A/B:gradient:speed=10000:angle=360'), Look('A/B:gradient:speed=10000:angle=0')) < 8); AssertTrue(Far(Look('A/B:gradient:speed=10000:angle=180'), Look('A/B:gradient:speed=10000:angle=0')) > 40);
  // attorno a un punto: nel centro gira, oltre il raggio no
  AssertTrue('centro', Far(Look('A/B:gradient-around:speed=10000:angle=180:radius=60'), Look('A/B:gradient:speed=10000:angle=0')) > 40);
  AssertTrue('oltre il raggio', Far(Look('A/B:gradient-around:speed=10000:angle=180:radius=20:x=0:y=0'), Look('A/B:gradient:speed=10000:angle=0')) < 8);
end;

procedure TTestReactions.GradientArrivesAtTheChosenPosition;
const StopsAt: array[0..3] of Integer = (100, 400, 800, 1000);
var p, k: Integer; v: TSpot; cp: TControlPoint; c, i: Integer; want: TSpot;
begin
  cp := Squares('');
  try
    // la media delle posizioni e' 0.28: 0.1 si raggiunge dalla fine, 0.8 andando avanti
    for k := 0 to 3 do begin p := StopsAt[k];
      v := Look('A/B:gradient-to:speed=10000:position=' + IntToStr(p)); i := Round(p / 1000 * 255);
      for c := 0 to 2 do want[c] := cp.cmap[i][c];
      // stesso colore, qualunque sia la luminosita'
      for c := 0 to 2 do AssertEquals(Format('posizione %d, canale %d: %s contro %s', [p, c, Text(v), Text(want)]), want[c] / MaxValue(want), v[c] / MaxValue(v), 0.06);
    end;
  finally cp.Free; end;
end;

// piu' punti si incrociano, piu' l'intersezione e' del colore scelto; il solo equilibrio fra i gruppi non basta
procedure TTestReactions.MoreCrossingMoreColor;
const Lights: array[0..3] of Double = (0.02, 0.1, 0.5, 6); Weights: array[0..3] of Double = (0.01, 0.05, 0.2, 1);
var cp: TControlPoint; s: TScanBuffer; i, k: Integer; v: TSpot; d: array[0..3] of Double;
begin
  // il verde puro: quanto manca al resto dei canali, e si confrontano rapporti perche' la luminosita' cambia
  for k := 0 to 1 do begin
    cp := Squares('A/B:gradient-color:color=00FF00:angle=0');
    try
      for i := 0 to 3 do begin
        if k = 0 then cp.brightness := Lights[i]
        else begin cp.brightness := 0.5; cp.xform[1].density := Weights[i]; end;    // solo il secondo gruppo si infittisce
        s := Render(cp); v := Spot(s, MIDDLE, 60); s.Free; d[i] := Max(v[0], v[2]) / Max(1, v[1]);
      end;
      for i := 1 to 3 do AssertTrue(Format('caso %d: %.2f %.2f %.2f %.2f', [k, d[0], d[1], d[2], d[3]]), d[i] < d[i - 1] - 0.03);
      if k = 0 then AssertTrue('arriva al colore', d[3] < 0.1);
      // con la velocita' piu' alta e' subito quel colore, anche dove si incrociano pochi punti
      if k = 0 then cp.brightness := Lights[1] else cp.xform[1].density := Weights[1];
      cp.reactions.Groups[1].Params[rpSpeed] := 10000; s := Render(cp); v := Spot(s, MIDDLE, 60); s.Free;
      AssertTrue(Format('caso %d, subito: %s, prima %.2f', [k, Text(v), d[1]]), Max(v[0], v[2]) / Max(1, v[1]) < 0.1);
    finally cp.Free; end;
  end;
end;

// La regola da sola, senza grana: piu' punti si incrociano piu' ogni reazione e' vicina a quella piena; alla velocita' piu' alta lo e' subito
procedure TTestReactions.EveryReactionFollowsTheCrossing;
const Depth: array[0..3] of Double = (0.1, 0.3, 0.6, 1); A: array[0..2] of Double = (0.8, 0.5, 0.1); B: array[0..2] of Double = (0.1, 0.2, 0.4);
var all: TReactions; l: TReactionLayers; m: TReactionMode; map: TColorMap; p: array[0..1] of TReactionPart; i: Integer; full: TDeveloped; e, last: Double;
  function React(speed: Integer; o: Double): TDeveloped;
  var r: TReactor; k: Integer; begin
    all.Groups[1].Params[rpSpeed] := speed; r := TReactor.Create(all, l, map, 1, 100, 100);
    try
      FillChar(p, SizeOf(p), 0); p[0].Count := 1; p[1].Count := 1; p[0].Index := 0.2; p[1].Index := 0.6;
      for k := 0 to 2 do begin p[0].Light[k] := A[k] * o; p[1].Light[k] := B[k] * o; p[1].Below[k] := (A[k] + B[k]) / 2 * o; end;
      p[0].Light[3] := o; p[1].Light[3] := o; p[1].Below[3] := o; p[0].Below := p[0].Light; Result := p[1].Below; r.React(p, 50, 50, Result);
      if all.Groups[1].Mode in [rmExclude, rmIntersect] then Result[3] := Result[3] / o else for k := 0 to 2 do Result[k] := Result[k] / Result[3];
    finally r.Free; end;
  end;
  function Distance(const x, y: TDeveloped): Double;
  begin if all.Groups[1].Mode in [rmExclude, rmIntersect] then Result := Abs(x[3] - y[3]) else Result := Max(Abs(x[0] - y[0]), Max(Abs(x[1] - y[1]), Abs(x[2] - y[2]))); end;
begin
  l.Clear; l.Rest := 0; SetLength(l.Groups, 1); l.Groups[0] := 1; all := DefaultReactions;
  for i := 0 to 255 do begin map[i][0] := i; map[i][1] := i div 2; map[i][2] := 255 - i; end;
  for m := Succ(rmOriginal) to High(m) do begin
    all.Groups[1].Mode := m; full := React(100, 1); last := 10;
    for i := 0 to 3 do begin
      e := Distance(React(100, Depth[i]), full);
      // il gradiente che gira passa per altri colori: li' conta solo l'arrivo
      if not all.Groups[1].UsesGradient or (m = rmGradientColor) then AssertTrue(Format('%s, incrocio %.1f: %.3f dopo %.3f', [ReactionModeNames[m], Depth[i], e, last]), e < last);
      last := e;
    end;
    AssertEquals(ReactionModeNames[m], 0, last, 1e-9);
    AssertTrue(ReactionModeNames[m] + ': subito', Distance(React(10000, 0.1), full) < 0.01);
    if m <> rmIntersect then AssertTrue(ReactionModeNames[m] + ': lenta', Distance(React(5, 0.1), full) > 0.05);
  end;
end;

procedure TTestReactions.SpeedAndStrength;
const Speeds: array[0..2] of Integer = (20, 100, 10000);
var o, full, a: TSpot; cp: TControlPoint; s: TScanBuffer; i: Integer; d: array[0..2] of Double;
begin
  o := Look(''); full := Look('A/B:gray:speed=10000'); a := Look('A/B:gray:speed=10000:strength=50');
  AssertTrue('intensita''', (Far(a, o) > 3) and (Far(a, full) > 3) and (Far(a, o) < Far(full, o)));
  AssertTrue('intensita'' 0', Far(Look('A/B:gray:speed=10000:strength=0'), o) < 7);
  // un quadrato molto piu' debole dell'altro: la velocita' decide quanto reagisce
  cp := Squares('A/B:gray:speed=10000'); cp.xform[1].density := 0.05; cp.brightness := 1;
  try
    for i := 0 to 2 do begin
      cp.reactions.Groups[1].Params[rpSpeed] := Speeds[i]; s := Render(cp); a := Spot(s, MIDDLE, 60); s.Free; d[i] := MaxValue(a) - MinValue(a);
    end;
    AssertTrue(Format('colore che resta: %.1f %.1f %.1f', [d[0], d[1], d[2]]), (d[0] > d[1] + 3) and (d[1] > d[2] + 3) and (d[2] < 10));
  finally cp.Free; end;
end;

procedure TTestReactions.OrderCounts;
begin
  AssertTrue('copertura', Far(Look('A/B:cover:speed=10000'), Look('B/A:cover:speed=10000')) > 60);
  AssertTrue('sottrattiva', Far(Look('A/B:subtract:speed=10000'), Look('B/A:subtract:speed=10000')) > 60);
  AssertTrue('differenza', Far(Look('A/B:difference:speed=10000'), Look('B/A:difference:speed=10000')) < 8);
  AssertTrue('schermo', Far(Look('A/B:screen:speed=10000'), Look('B/A:screen:speed=10000')) < 8);
end;

procedure TTestReactions.ThreeGroups;
var a, b: TSpot;
begin
  // C reagisce con cio' che resta sotto, e solo dove c'e'; B fa la sua parte senza C
  a := Look('A/B:gradient-color:color=FF0000:speed=10000/C:gradient-color:color=0000FF:speed=10000', MIDDLE, 27, 'ABC'); AssertTrue('A e B: ' + Text(a), (a[0] > 150) and (a[2] < 40));
  b := Look('A/B:gradient-color:color=FF0000:speed=10000/C:gradient-color:color=0000FF:speed=10000', MIDDLE, 66, 'ABC'); AssertTrue('tutti: ' + Text(b), (b[2] > 150) and (b[2] > 3 * b[0]));
  // un gruppo originale in mezzo non ferma quello sopra
  b := Look('A/B/C:gradient-color:color=0000FF:speed=10000', MIDDLE, 66, 'ABC'); AssertTrue('sopra l''originale: ' + Text(b), (b[2] > 150) and (b[2] > 3 * b[0]));
end;

procedure TTestReactions.ReactionsCanChangeAfterTheRender;
var cp: TControlPoint; r: TBaseRenderer; o, a, b: TScanBuffer; n: TNoiseSettings; k: Integer;
begin
  cp := Squares(''); n := DefaultNoise;
  try
    for k := 1 to 3 do begin
      if k = 1 then r := TRenderWorkerST.Create else r := TRenderWorkerMT.Create;
      if k = 3 then begin n.Method := nmAdaptiveNonLocal; n.Speckles := 20; end;
      o := nil; a := nil; b := nil;
      try
        cp.reactions := DefaultReactions; r.NumThreads := 2; r.KeepBuckets := True; r.KeepLayers := True; r.ReserveMargin := MAX_NOISE_MARGIN; r.Noise := n; r.SetCP(cp); r.Render;
        o := TScanBuffer.CreateFrom(r.GetImage); cp.reactions.FromText('A/B:exclude:speed=10000'); r.UpdateImage(cp); a := TScanBuffer.CreateFrom(r.GetImage); AssertFalse('nessun effetto', Same(o, a));
        AssertTrue('foro', Far(Spot(a, MIDDLE, 60), Spot(o, 7, 7)) < 4);
        cp.reactions := DefaultReactions; r.UpdateImage(cp); b := TScanBuffer.CreateFrom(r.GetImage); AssertTrue('togliendole torna l''originale', Same(o, b));
      finally o.Free; a.Free; b.Free; r.Free; end;
    end;
  finally cp.Free; end;
end;

procedure TTestReactions.SlicesAreTheSame;
var cp: TControlPoint; a, b, c: TScanBuffer; d, e: Double;
  // la riga peggiore: una giunzione sbagliata si vede li', la grana si divide su tutta la larghezza
  function WorstRow(p, q: TScanBuffer): Double;
  var x, y, k: Integer; t: array[0..2] of Double; begin
    Result := 0;
    // senza le righe del bordo dei quadrati: li' le fasce sono spostate di una frazione di pixel, anche senza reazioni
    for y := 22 to 97 do begin
      for k := 0 to 2 do t[k] := 0;
      for x := 36 to 83 do for k := 0 to 2 do t[k] := t[k] + (PByteArray(p[y])[x * 3 + k] - PByteArray(q[y])[x * 3 + k]) / 48;
      for k := 0 to 2 do Result := Max(Result, Abs(t[k]));
    end;
  end;
begin
  cp := Squares('A/B:gradient-around:angle=240:x=40:y=70'); cp.spatial_oversample := 3; cp.sample_density := 600; a := nil; b := nil; c := nil;
  try
    a := Render(cp); b := Render(cp, 3); c := Render(cp); AssertEquals(a.Height, b.Height); d := WorstRow(a, b); e := WorstRow(a, c);
    if GetEnvironmentVariable('APO_VERBOSE') <> '' then WriteLn(Format('fasce %.2f, due calcoli interi %.2f', [d, e]));
    AssertTrue(Format('fasce %.2f, due calcoli interi %.2f', [d, e]), d < 12);
  finally a.Free; b.Free; c.Free; cp.Free; end;
end;

// Il rumore va tolto alle parti con gli stessi dischi del totale: la loro somma deve restare il totale
procedure TTestReactions.NoiseReductionKeepsTheParts;
var t, p, q, u: TBucketArray; n: TNoiseSettings; x, y: Integer; worst: Double;
begin
  SetLength(t, 60, 80); SetLength(p, 60, 80); SetLength(q, 60, 80); SetLength(u, 60, 80); RandSeed := 9;
  for y := 0 to 59 do for x := 0 to 79 do begin
    p[y][x].Count := Random(4); p[y][x].Red := p[y][x].Count * 100; q[y][x].Count := Random(3) * Random(9); q[y][x].Blue := q[y][x].Count * 200;
    t[y][x].Count := p[y][x].Count + q[y][x].Count; t[y][x].Red := p[y][x].Red; t[y][x].Blue := q[y][x].Blue; u[y][x] := t[y][x];
  end;
  n := DefaultNoise; n.Method := nmAdaptive; ReduceBuckets(t, [p, q], NoDepths, 80, 60, n, 1, 3); ReduceBuckets(u, NoDepths, 80, 60, n, 1, 1); worst := 0;
  for y := 0 to 59 do for x := 0 to 79 do begin
    worst := Max(worst, Abs(t[y][x].Count - p[y][x].Count - q[y][x].Count)); worst := Max(worst, Abs(t[y][x].Red - p[y][x].Red) / 100); worst := Max(worst, Abs(t[y][x].Blue - q[y][x].Blue) / 200);
    AssertEquals('il totale non dipende dalle parti', u[y][x].Count, t[y][x].Count, 1e-9);
  end;
  AssertTrue(Format('differenza %g', [worst]), worst < 1e-9);
end;

// Tracce minime di un gruppo dove non c'era cambiano i colori dell'altro: con l'esclusione, lungo i bordi dell'intersezione
// si vedeva un alone. Contro lo stesso frattale con molti più punti, senza riduzione
procedure TTestReactions.StatisticalKeepsTheGroupsApart;
var cp: TControlPoint; r: TBaseRenderer; best, plain, a: TScanBuffer; n: TNoiseSettings; s: Integer;
  function Wrong(p, q: TScanBuffer): Integer;     // pixel di un altro colore
  var x, y: Integer;
  begin
    Result := 0;
    for y := 0 to p.Height - 1 do for x := 0 to p.Width - 1 do
      if Sqr(PByteArray(p[y])[x * 3] - PByteArray(q[y])[x * 3]) + Sqr(PByteArray(p[y])[x * 3 + 1] - PByteArray(q[y])[x * 3 + 1]) + Sqr(PByteArray(p[y])[x * 3 + 2] - PByteArray(q[y])[x * 3 + 2]) > 6000 then Inc(Result);
  end;
begin
  cp := Squares('A/B:exclude:speed=10000'); best := nil; plain := nil; r := TRenderWorkerMT.Create;
  try
    cp.sample_density := 2000; best := Render(cp); cp.sample_density := 25;
    r.NumThreads := 2; r.KeepBuckets := True; r.KeepLayers := True; r.ReserveMargin := MAX_NOISE_MARGIN; r.SetCP(cp); r.Render; plain := TScanBuffer.CreateFrom(r.GetImage);
    for s := 1 to 3 do begin
      n := DefaultNoise; n.Method := nmStatistical; n.Params[npScales] := s; r.Noise := n; r.UpdateImage(cp); a := TScanBuffer.CreateFrom(r.GetImage);
      try AssertTrue(Format('%d: pixel di un altro colore %d, senza riduzione %d', [s, Wrong(a, best), Wrong(plain, best)]), Wrong(a, best) <= Wrong(plain, best) + 12); finally a.Free; end;
    end;
  finally best.Free; plain.Free; r.Free; cp.Free; end;
end;

procedure TTestReactions.BackgroundIsSeenThroughTheHole;
const Colors: array[0..2] of string = ('1 1 1', '0.16 0.24 0.47', '0.5 0.5 0.5'); Light: array[0..2] of Double = (255, 40, 127);
var v: TSpot; s: string; k: Integer;
begin
  for k := 0 to 2 do begin
    s := Colors[k]; AssertEquals('sfondo', Light[k], Look('', 7, 7, 'AB', s)[0], 3);
    v := Look('A/B:exclude:speed=10000', MIDDLE, 60, 'AB', s); AssertTrue(s + ': ' + Text(v), Far(v, Look('', 7, 7, 'AB', s)) < 4);
  end;
end;

// un gruppo solo: senza l'opzione niente, con l'opzione reagisce l'incrocio e soltanto quello
procedure TTestReactions.GroupReactsWithItself;
var cp: TControlPoint; m: TReactionMode; o, v: TSpot; t: string;
begin
  cp := Squares('A:add', 'AA'); try AssertFalse(cp.HasReactions); cp.reactions.FromText('A:add:inside'); AssertTrue(cp.HasReactions); AssertEquals(32, cp.ReactionMemory);
    cp.reactions.FromText('A:gradient:inside'); AssertEquals(48, cp.ReactionMemory); cp.reactions.FromText('A:original:inside'); AssertFalse(cp.HasReactions);
    cp.reactions.FromText('A:add:inside'); cp.xform[1].transOpacity := 0; AssertFalse('una sola visibile', cp.HasReactions); finally cp.Free; end;
  o := Look('', MIDDLE, 60, 'AA');
  AssertTrue('spenta', Far(o, Look('A:cover:speed=10000', MIDDLE, 60, 'AA')) < 6);
  for m := Succ(rmOriginal) to High(m) do begin
    t := 'A:' + ReactionModeNames[m] + ':inside:speed=10000'; v := Look(t, MIDDLE, 60, 'AA');
    if m = rmIntersect then AssertTrue('il resto sparisce', MaxValue(Look(t, LEFT_, 60, 'AA')) < 4)
    else begin
      AssertTrue(t + ': incrocio ' + Text(v) + ' contro ' + Text(o), Far(o, v) > 12);
      AssertTrue(t + ': fuori', Far(Look(t, LEFT_, 60, 'AA'), Look('', LEFT_, 60, 'AA')) < 6);
    end;
  end;
end;

// le trasformazioni di un gruppo che reagisce con se stesso fanno come se avessero gruppi diversi con la stessa reazione
procedure TTestReactions.InsideIsLikeSeparateGroups;
begin
  AssertTrue('due', Far(Look('A:screen:inside:speed=500', MIDDLE, 60, 'AA'), Look('A/B:screen:speed=500')) < 6);
  // sopra un altro gruppo: reagisce con quello e al suo interno
  AssertTrue('tre', Far(Look('A/B:add:inside:speed=900', MIDDLE, 45, 'ABB'), Look('A/B:add:speed=900/C:add:speed=900', MIDDLE, 45, 'ABC')) < 6);
  AssertTrue('diverso da senza', Far(Look('A/B:cover:inside:speed=9000', MIDDLE, 45, 'ABB'), Look('A/B:cover:speed=9000', MIDDLE, 45, 'ABB')) > 12);
end;

initialization
  RegisterTest('Reazioni', TTestReactions.Suite);
end.
