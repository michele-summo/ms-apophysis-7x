{ Il frattale e lo sfondo: luce, ombra, riflesso e fusione, sull'immagine finita; mai con lo sfondo trasparente. }
unit testbackdrop;
{$mode delphi}{$H+}
interface
uses fpcunit, testregistry;
type
  TTestBackdrop = class(TTestCase)
  published
    procedure OffByDefault;
    procedure WrittenAndRead;
    procedure WrongTexts;
    procedure InTheFlame;
    procedure LightAround;
    procedure ShadowOnItsSide;
    procedure ReflectionKeepsTheLight;
    procedure Blends;
    procedure ThreadsDoTheSame;
    procedure SizesFollowThePicture;
    procedure EmptyAndTinyPictures;
    procedure NothingIfTransparent;
    procedure SlicesDoTheSame;
    procedure ChangedAndRemoved;
    procedure InTheRaw;
    procedure InvertedToo;
    procedure Automatic;
    procedure AutomaticOfNothing;
  end;
implementation
uses SysUtils, Classes, Math, ScanBuf, ControlPoint, BackdropFilter, ToneTuning, RenderingInterface, RenderStore, HalfRender, Main, testengine, testmemory;

const W = 200; H = 150;
type TBack = TBackdropColor;

function Back(r, g, b: Byte): TBack; begin Result[0] := r; Result[1] := g; Result[2] := b; end;

// un quadrato del frattale in mezzo allo sfondo, con l'opacita' data
procedure Square(out c, a: TScanBuffer; const b: TBack; r, g, bl: Integer; opacity: Double; width: Integer = W; height: Integer = H);
var x, y: Integer; inside: Boolean; p: PByte; o: Double;
begin
  c := TScanBuffer.Create(width, height, 24); a := TScanBuffer.Create(width, height, 8);
  for y := 0 to height - 1 do for x := 0 to width - 1 do begin
    inside := (x >= width * 2 div 5) and (x < width * 3 div 5) and (y >= height * 2 div 5) and (y < height * 3 div 5); if inside then o := Round(opacity * 255) / 255 else o := 0;
    PByte(a[y])[x] := Round(o * 255); p := PByte(c[y]) + 3 * x; p[0] := Round(o * bl + (1 - o) * b[2]); p[1] := Round(o * g + (1 - o) * b[1]); p[2] := Round(o * r + (1 - o) * b[0]);
  end;
end;
function At(c: TScanBuffer; x, y, channel: Integer): Integer; begin Result := PByte(c[y])[3 * x + 2 - channel]; end;
function Lum(c: TScanBuffer; x, y: Integer): Double; begin Result := 0.299 * At(c, x, y, 0) + 0.587 * At(c, x, y, 1) + 0.114 * At(c, x, y, 2); end;
function With_(const s: string): TBackdrop; begin TAssert.AssertTrue(s, Result.FromText(s)); end;
function Equal_(a, b: TScanBuffer): Boolean;
var y: Integer;
begin Result := (a.Width = b.Width) and (a.Height = b.Height); for y := 0 to a.Height - 1 do Result := Result and CompareMem(a[y], b[y], a.Width * 3); end;
function Flame(const color: string; density: Double = 20): TControlPoint;
begin
  Result := testmemory.Flame(density); Result.AdjustScale(W, H); Result.sample_density := density; Result.spatial_oversample := 1;
  Result.background[0] := StrToInt('$' + Copy(color, 1, 2)); Result.background[1] := StrToInt('$' + Copy(color, 3, 2)); Result.background[2] := StrToInt('$' + Copy(color, 5, 2));
end;
function Drawn(cp: TControlPoint; memory: Integer = 0): TScanBuffer;
var r: TBaseRenderer;
begin r := NewRenderer(cp, 2, memory); try r.Render; Result := Picture(r); finally r.Free; end; end;

procedure TTestBackdrop.OffByDefault;
var b: TBackdrop; c, a, o, oa: TScanBuffer;
begin
  b := DefaultBackdrop; AssertFalse(b.Active); AssertEquals('', b.AsText); Square(c, a, Back(10, 20, 30), 250, 200, 90, 0.7); Square(o, oa, Back(10, 20, 30), 250, 200, 90, 0.7);
  try
    ApplyBackdrop(c, a, Back(10, 20, 30), b, 2); AssertTrue(Equal_(c, o));
    b.Mode := bmScreen; b.Params[bpBlend] := 0; AssertFalse('fusione senza forza', b.Active); b.Mode := bmNormal; b.Params[bpBlend] := 100; b.Params[bpLightSize] := 90; AssertFalse(b.Active);
  finally c.Free; a.Free; o.Free; oa.Free; end;
end;

procedure TTestBackdrop.WrittenAndRead;
var b, d: TBackdrop; p: TBackdropParam; m: TBlendMode;
begin
  b := DefaultBackdrop; for p := Low(p) to High(p) do b.Params[p] := BackdropLow[p] + 3 + Ord(p); b.Mode := bmOverlay; d := With_(b.AsText); AssertEquals(b.AsText, d.AsText); for p := Low(p) to High(p) do AssertEquals(BackdropParamNames[p], b.Params[p], d.Params[p]);
  for m := Succ(bmNormal) to High(m) do begin b := DefaultBackdrop; b.Mode := m; AssertTrue(b.Active); d := With_(b.AsText); AssertTrue(BlendModeNames[m], d.Mode = m); AssertTrue(d.Same(b)); end;
  // lo zero che conta: ombra senza distanza
  b := With_('shadow=30/shadow-distance=0'); AssertEquals(0, With_(b.AsText).Params[bpShadowDistance]); b := With_('LIGHT=20'); AssertEquals(20, b.Params[bpLight]); AssertEquals('il resto è come al solito', 25, b.Params[bpLightSize]);
  b.Params[bpLight] := 9999; b.Params[bpShadow] := -4; b.Limit; AssertEquals(200, b.Params[bpLight]); AssertEquals(0, b.Params[bpShadow]);
end;

procedure TTestBackdrop.WrongTexts;
var b: TBackdrop; s: string;
begin
  b := With_('light=33');
  for s in TArray<string>.Create('', 'light', 'light=', 'light=x', 'light=201', 'light=-1', 'boh=3', 'blend=boh', 'light=10/', 'light=10/boh=1', 'light 10') do begin AssertFalse(s, b.FromText(s)); AssertEquals('resta com''era: ' + s, 33, b.Params[bpLight]); end;
end;

procedure TTestBackdrop.InTheFlame;
var cp, q: TControlPoint; s: string;
begin
  cp := Flame('203050'); s := 'light=70/light-size=30/shadow=20/shadow-size=12/shadow-distance=9/shadow-angle=200/reflection=15/blend-strength=40/blend=screen'; cp.backdrop := With_(s); q := nil;
  try
    AssertTrue('sul file: ' + s, Pos('backdrop="' + cp.backdrop.AsText + '"', MainForm.RetrieveXML(cp)) > 0); q := ParseFlame(MainForm.RetrieveXML(cp)); AssertEquals('file', cp.backdrop.AsText, q.backdrop.AsText);
    q.Free; q := cp.Clone; AssertEquals('clone', cp.backdrop.AsText, q.backdrop.AsText); q.backdrop := DefaultBackdrop; q.Copy(cp); AssertEquals('copia', cp.backdrop.AsText, q.backdrop.AsText);
    q.Clear; AssertFalse('nuovo', q.backdrop.Active); AssertEquals('un flame senza non ne parla', 0, Pos('backdrop', MainForm.RetrieveXML(q)));
    q.Free; q := ParseFlame(StringReplace(MainForm.RetrieveXML(cp), cp.backdrop.AsText, 'boh=1', [])); AssertFalse('sbagliato: si ignora', q.backdrop.Active);
  finally cp.Free; q.Free; end;
end;

procedure TTestBackdrop.LightAround;
var c, a: TScanBuffer; x: Integer; s: string;
begin
  for s in TArray<string>.Create('light=100/light-size=40', 'light=200/light-size=40') do begin
    Square(c, a, Back(0, 0, 0), 250, 120, 20, 1);
    try
      ApplyBackdrop(c, a, Back(0, 0, 0), With_(s), 2); AssertTrue('vicino', At(c, 82, 75, 0) > 200); AssertTrue(IntToStr(At(c, 76, 75, 0)), At(c, 76, 75, 0) > 25); AssertTrue('del suo colore', At(c, 76, 75, 0) > 1.6 * At(c, 76, 75, 1)); AssertEquals('lontano', 0, At(c, 1, 1, 0), 1);
      AssertEquals('il frattale resta', 250, At(c, 100, 75, 0)); AssertEquals(20, At(c, 100, 75, 2)); for x := 41 to 79 do AssertTrue('scende', At(c, x, 75, 0) >= At(c, x - 1, 75, 0) - 1);
    finally c.Free; a.Free; end;
  end;
end;

procedure TTestBackdrop.ShadowOnItsSide;
var c, a: TScanBuffer; k: Integer; l, r, u, d: Double;
begin
  for k := 0 to 3 do begin
    Square(c, a, Back(220, 210, 200), 90, 90, 200, 1);
    try
      ApplyBackdrop(c, a, Back(220, 210, 200), With_('shadow=60/shadow-size=20/shadow-distance=40/shadow-angle=' + IntToStr(90 * k)), 2);
      l := Lum(c, 77, 75); r := Lum(c, 122, 75); u := Lum(c, 100, 57); d := Lum(c, 100, 92);
      case k of 0: AssertTrue('destra', r < l - 20); 1: AssertTrue('sotto', d < u - 20); 2: AssertTrue('sinistra', l < r - 20); 3: AssertTrue('sopra', u < d - 20); end;
      AssertEquals('lontano', 220, At(c, 2, 2, 0)); AssertEquals('il frattale copre la sua ombra', 200, At(c, 100, 75, 2));
    finally c.Free; a.Free; end;
  end;
end;

procedure TTestBackdrop.ReflectionKeepsTheLight;
var c, a: TScanBuffer; l: Double; blue: Integer;
begin
  Square(c, a, Back(40, 60, 200), 200, 160, 120, 0.4);
  try l := Lum(c, 100, 75); blue := At(c, 100, 75, 2); ApplyBackdrop(c, a, Back(40, 60, 200), With_('reflection=100'), 2); AssertTrue('più blu', At(c, 100, 75, 2) > blue + 15); AssertEquals('stessa luce', l, Lum(c, 100, 75), 4); AssertEquals('lo sfondo non cambia', 200, At(c, 5, 5, 2)); finally c.Free; a.Free; end;
  Square(c, a, Back(0, 0, 0), 200, 160, 120, 0.4); try l := Lum(c, 100, 75); ApplyBackdrop(c, a, Back(0, 0, 0), With_('reflection=100'), 2); AssertEquals('il nero non ha colore', l, Lum(c, 100, 75), 1); finally c.Free; a.Free; end;
end;

procedure TTestBackdrop.Blends;
var c, a: TScanBuffer; m: TBlendMode; s: Integer; f, g, want: Double;
begin
  f := 200 / 255; g := 80 / 255;
  for m := Low(m) to High(m) do for s := 0 to 2 do begin
    case m of bmAdd: want := Min(1, f + g); bmScreen: want := f + g - f * g; bmMultiply: want := f * g; bmOverlay: want := 2 * f * g; bmDifference: want := f - g; else want := f; end;
    want := 255 * (f + s / 2 * (want - f)); Square(c, a, Back(80, 80, 80), 200, 200, 200, 1);
    try ApplyBackdrop(c, a, Back(80, 80, 80), With_('light=1/blend=' + BlendModeNames[m] + '/blend-strength=' + IntToStr(50 * s)), 2); AssertEquals(BlendModeNames[m] + IntToStr(s), want, At(c, 100, 75, 1), 4); finally c.Free; a.Free; end;
  end;
end;

procedure TTestBackdrop.ThreadsDoTheSame;
var c, a, d, e: TScanBuffer; k: Integer; b: TBackdrop;
begin
  b := With_('light=60/shadow=40/reflection=30/blend=overlay'); Square(c, a, Back(90, 100, 160), 250, 200, 90, 0.6);
  try ApplyBackdrop(c, a, Back(90, 100, 160), b, 1); for k in [2, 3, 8, 500] do begin Square(d, e, Back(90, 100, 160), 250, 200, 90, 0.6); try ApplyBackdrop(d, e, Back(90, 100, 160), b, k); AssertTrue(IntToStr(k), Equal_(c, d)); finally d.Free; e.Free; end; end; finally c.Free; a.Free; end;
end;

// l'anteprima e' come il rendering finale
procedure TTestBackdrop.SizesFollowThePicture;
var c, a, d, e: TScanBuffer; x, y: Integer; b: TBackdrop;
begin
  b := With_('light=100/light-size=60/shadow=50/shadow-size=30/shadow-distance=30'); Square(c, a, Back(90, 90, 90), 250, 200, 90, 1); Square(d, e, Back(90, 90, 90), 250, 200, 90, 1, 4 * W, 4 * H);
  try ApplyBackdrop(c, a, Back(90, 90, 90), b, 2); ApplyBackdrop(d, e, Back(90, 90, 90), b, 2); for y := 0 to 14 do for x := 0 to 19 do AssertEquals(Format('%d,%d', [x, y]), At(c, 10 * x + 5, 10 * y + 5, 0), At(d, 40 * x + 22, 40 * y + 22, 0), 9); finally c.Free; a.Free; d.Free; e.Free; end;
end;

procedure TTestBackdrop.EmptyAndTinyPictures;
var c, a: TScanBuffer; k: Integer; b: TBackdrop;
begin
  b := With_('light=200/light-size=200/shadow=100/shadow-size=200/shadow-distance=100/reflection=100/blend=difference');
  for k := 1 to 4 do begin Square(c, a, Back(1, 2, 3), 250, 200, 90, 1, k, 5 - k); try ApplyBackdrop(c, a, Back(1, 2, 3), b, 4); finally c.Free; a.Free; end; end;
  Square(c, a, Back(77, 88, 99), 250, 200, 90, 0); try ApplyBackdrop(c, a, Back(77, 88, 99), b, 3); for k := 0 to H - 1 do begin AssertEquals(77, At(c, k, k, 0)); AssertEquals(99, At(c, W - 1 - k, k, 2)); end; AssertEquals(0, LookAtBackdrop(c, a, Back(77, 88, 99), DefaultBackdrop).Seen, 0); finally c.Free; a.Free; end;
end;

procedure TTestBackdrop.NothingIfTransparent;
var cp: TControlPoint; r: TBaseRenderer; o, d: TScanBuffer;
begin
  cp := Flame('304060'); cp.Transparency := True; r := NewRenderer(cp); o := nil; d := nil;
  try
    r.Render; o := Picture(r); cp.backdrop := With_('light=100/shadow=50/blend=add'); r.UpdateImage(cp); d := Picture(r); AssertTrue('trasparente: nulla', Equal_(o, d)); d.Free; d := nil;
    r.Free; cp.Transparency := False; r := NewRenderer(cp); r.Render; d := Picture(r); AssertFalse(Equal_(o, d));
  finally o.Free; d.Free; r.Free; cp.Free; end;
end;

// a fette si applica una volta sola, quando ci sono tutte
procedure TTestBackdrop.SlicesDoTheSame;
var cp: TControlPoint; o, d: TScanBuffer; y: Integer; worst: Double;
begin
  cp := Flame('304060', 200); cp.backdrop := With_('light=90/light-size=60/shadow=30'); cp.AdjustScale(2 * W, 2 * H); cp.spatial_oversample := 2; o := Drawn(cp); d := nil;
  try d := Drawn(cp, 5); worst := 0; for y := 0 to 9 do worst := Max(worst, Abs(Light(o, 30 * y, 30 * y + 29) - Light(d, 30 * y, 30 * y + 29))); AssertTrue(FloatToStr(worst), worst < 1.5); finally o.Free; d.Free; cp.Free; end;
end;

procedure TTestBackdrop.ChangedAndRemoved;
var cp: TControlPoint; r: TBaseRenderer; o, d, e: TScanBuffer;
begin
  cp := Flame('304060'); r := NewRenderer(cp); r.KeepBuckets := True; o := nil; d := nil; e := nil;
  try
    r.Render; o := Picture(r); cp.backdrop := With_('light=100'); r.UpdateImage(cp); d := Picture(r); AssertFalse(Equal_(o, d)); r.UpdateImage(cp); e := Picture(r); AssertTrue('non si somma', Equal_(d, e)); e.Free;
    cp.backdrop := DefaultBackdrop; r.UpdateImage(cp); e := Picture(r); AssertTrue('torna com''era', Equal_(o, e));
  finally o.Free; d.Free; e.Free; r.Free; cp.Free; end;
end;

procedure TTestBackdrop.InTheRaw;
var cp, q: TControlPoint; r, s: TBaseRenderer; o, d: TScanBuffer; f: string; p: TPartialRender; half: THalfRender; lines: TStringList;
begin
  f := GetTempDir + 'sfondo.aporender'; cp := Flame('304060'); cp.backdrop := With_('light=100/shadow=20'); r := NewRenderer(cp); s := nil; o := nil; d := nil; q := nil; p := nil; lines := TStringList.Create;
  try
    r.FlameText := MainForm.RetrieveXML(cp); DescribeHalf(cp, f, False, r.Extra); r.RawFile := f; r.SaveRaw := True; r.Render; o := Picture(r); p := TPartialRender.Create(f); q := FlameOfHalf(p, half); AssertEquals('nel RAW', cp.backdrop.AsText, q.backdrop.AsText);
    s := NewRenderer(q); s.ResumeFrom(p); p := nil; s.AsItIs := True; s.Render; d := Picture(s); AssertTrue('uguale', Equal_(o, d));
  finally lines.Free; o.Free; d.Free; r.Free; s.Free; p.Free; cp.Free; q.Free; DeleteFile(f); end;
end;

procedure TTestBackdrop.InvertedToo;
var cp: TControlPoint; o, d: TScanBuffer;
begin
  cp := Flame('000000'); cp.invert_luminance := True; o := Drawn(cp); d := nil;
  try cp.backdrop := With_('shadow=60/shadow-size=20'); d := Drawn(cp); AssertTrue(Format('ombra %.2f %.2f', [Light(o, 0, H - 1), Light(d, 0, H - 1)]), Light(d, 0, H - 1) < Light(o, 0, H - 1) - 1); finally o.Free; d.Free; cp.Free; end;
end;

// luce sugli sfondi scuri, ombra su quelli chiari; i valori sono sempre leggibili dai file
procedure TTestBackdrop.Automatic;
var cp: TControlPoint; b, again: TBackdrop; o, d: TScanBuffer; s: string;
begin
  for s in TArray<string>.Create('000000', '101840', '808080', 'F0ECE0') do begin
    cp := Flame(s); o := nil; d := nil;
    try
      cp.backdrop := With_('light=5'); AssertTrue(s, ChooseBackdrop(cp, b)); AssertEquals('il flame non si tocca', 5, cp.backdrop.Params[bpLight]); AssertTrue(s, b.Active); again := With_(b.AsText); AssertTrue(again.Same(b));
      if (s = '000000') or (s = '101840') then begin AssertTrue('luce', b.Params[bpLight] > 10); AssertEquals(s, 0, b.Params[bpShadow]); end; if s = 'F0ECE0' then begin AssertTrue('ombra', b.Params[bpShadow] > 10); AssertEquals(0, b.Params[bpLight]); end;
      cp.backdrop := DefaultBackdrop; o := Drawn(cp); cp.backdrop := b; d := Drawn(cp); AssertFalse(Equal_(o, d)); AssertTrue(Format('con misura %s: %.1f %.1f %s', [s, Light(o, 0, H - 1), Light(d, 0, H - 1), b.AsText]), Abs(Light(o, 0, H - 1) - Light(d, 0, H - 1)) < 35);
    finally o.Free; d.Free; cp.Free; end;
  end;
end;

procedure TTestBackdrop.AutomaticOfNothing;
var cp: TControlPoint; b: TBackdrop;
begin
  cp := Flame('304060'); try cp.Transparency := True; AssertFalse('trasparente', ChooseBackdrop(cp, b)); AssertFalse(b.Active); cp.Transparency := False; cp.center[0] := 500; AssertFalse('vuoto', ChooseBackdrop(cp, b)); AssertFalse(b.Active); finally cp.Free; end;
end;

initialization
  RegisterTest('Sfondo', TTestBackdrop.Suite);
end.
