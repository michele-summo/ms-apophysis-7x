{ I RAW: contatori compressi senza perdite, file completi e parziali, riaperti senza ricalcolare; e ciò che si può
  ancora cambiare mentre si calcola. }
unit testraw;
{$mode delphi}{$H+}
interface
uses fpcunit, testregistry;
type
  TTestRaw = class(TTestCase)
  protected
    procedure TearDown; override;
  published
    procedure PackedIsTheSame;
    procedure PackedWithGroupsAndDistances;
    procedure StrangeNumbersToo;
    procedure RealOnesAreSmall;
    procedure DamagedBlocks;
    procedure PixelsAreTheSame;
    procedure SavedAndOpened;
    procedure SavedInSlices;
    procedure OpenedWithLessMemory;
    procedure OpenedWithOtherNoise;
    procedure PartialAsItIs;
    procedure PartialCompleted;
    procedure InterruptedOnes;
    procedure FilesOfVersion18;
    procedure NotWrittenIfNotWanted;
    procedure NoFolderNoRaw;
    procedure ChangedWhileItCalculates;
    procedure ChangedAndStopped;
    procedure TooLateToChange;
    procedure ChangedInSlices;
  end;
implementation
uses SysUtils, Classes, Math, ScanBuf, ControlPoint, RenderingCommon, ColorReactions, RenderingInterface, RenderingImplementation, RenderThread, RenderStore, CounterPacker, NoiseReduction,
  testengine, testmemory;

function RawName: string; begin Result := GetTempDir + 'prova-raw' + PARTIAL_EXT; end;
procedure TTestRaw.TearDown; begin DeleteFile(RawName); DeleteFile(RawName + '.new'); DeleteFile(PartialName); end;

function Same(const a, b: TRowPlanes; w: Integer): string;
var k, x, y: Integer; pa, pb: PDouble; sa, sb: PSingle;
begin
  Result := '';
  for k := 0 to a.Count - 1 do for y := 0 to High(a.Buckets) do case a.ItemSize(k) of
    32: if not CompareMem(a.Row(k, y), b.Row(k, y), w * 32) then Exit(Format('piano %d riga %d', [k, y]));
    8: begin pa := a.Row(k, y); pb := b.Row(k, y); for x := 0 to w - 1 do begin if Abs(pa^ - pb^) > 1e-6 * (1 + Abs(pa^)) then Exit(Format('posizioni %d riga %d: %g %g', [k, y, pa^, pb^])); Inc(pa); Inc(pb); end; end;
    4: begin sa := a.Row(k, y); sb := b.Row(k, y); for x := 0 to w - 1 do begin if (sa^ > 100) <> (sb^ > 100) then Exit('dove non c''è nulla'); if (sa^ < 100) and (Abs(sa^ - sb^) > 1 / 4096) then Exit(Format('distanza %g %g', [sa^, sb^])); Inc(sa); Inc(sb); end; end;
  end;
end;

function RoundTrip(const p: TRowPlanes; h, w: Integer; out kind, size: Integer): string;
var d: TBytes; q: TRowPlanes;
begin d := PackRows(p, 0, h, w); kind := d[0]; size := Length(d); q := p.Empty(h, w); UnpackRows(d, q, 0, h, w); Result := Same(p, q, w); end;

// punti a caso, sempre più fitti verso destra
procedure Fill(var p: TRowPlanes; h, w, most, groups: Integer; depth, index: Boolean);
var x, y, i, k, n, g: Integer; c: array[0..2] of Integer; l: TReactionLayers;
begin
  FillChar(p, SizeOf(p), 0); SetLength(p.Buckets, h, w); if depth then SetLength(p.Depths, h, w); SetLength(p.Layers.Buckets, groups, h, w); if index then SetLength(p.Layers.Index, groups + 1, h, w);
  for y := 0 to h - 1 do for x := 0 to w - 1 do begin
    n := Random(1 + (most * x) div w); if n > 400 then k := n div 400 else k := 1; if depth then p.Depths[y][x] := NO_DEPTH;
    for i := 1 to (n + k - 1) div k do begin
      c[0] := Random(256); c[1] := (c[0] * 3) mod 256; c[2] := 255 - c[0]; g := Random(groups + 1);
      with p.Buckets[y][x] do begin Red := Red + c[0] * k; Green := Green + c[1] * k; Blue := Blue + c[2] * k; Count := Count + k; end;
      if g < groups then with p.Layers.Buckets[g][y][x] do begin Red := Red + c[0] * k; Green := Green + c[1] * k; Blue := Blue + c[2] * k; Count := Count + k; end;
      if index then begin p.Layers.Index[groups][y][x] := p.Layers.Index[groups][y][x] + k * c[0] / 255; if g < groups then p.Layers.Index[g][y][x] := p.Layers.Index[g][y][x] + k * c[0] / 255; end;
      if depth then p.Depths[y][x] := 16 * Random - 8;
    end;
  end;
end;

procedure TTestRaw.PackedIsTheSame;
var p: TRowPlanes; k, kind, size: Integer; const Sizes: array[0..6, 0..2] of Integer = ((1, 1, 3), (1, 200, 5), (200, 1, 5), (3, 2, 2), (90, 130, 2), (90, 130, 40), (60, 70, 3000000));
begin
  RandSeed := 5;
  for k := 0 to High(Sizes) do begin Fill(p, Sizes[k][0], Sizes[k][1], Sizes[k][2], 0, False, False); AssertEquals(IntToStr(k), '', RoundTrip(p, Sizes[k][0], Sizes[k][1], kind, size)); AssertEquals('previsto', 1, kind); end;
  // vuoto: non occupa nulla
  Fill(p, 100, 100, 0, 0, False, False); AssertEquals('', RoundTrip(p, 100, 100, kind, size)); AssertTrue(Format('vuoto: %d byte', [size]), size < 120);
end;

procedure TTestRaw.PackedWithGroupsAndDistances;
var p: TRowPlanes; k, kind, size: Integer;
begin
  RandSeed := 6;
  for k := 0 to 15 do begin Fill(p, 50, 80, 1 + k * 7, k mod 4, k and 4 <> 0, (k and 8 <> 0) and (k mod 4 > 0)); AssertEquals(IntToStr(k), '', RoundTrip(p, 50, 80, kind, size)); AssertEquals(Format('previsto %d', [k]), 1, kind); end;
end;

// ciò che il motore non scrive mai deve comunque tornare identico
procedure TTestRaw.StrangeNumbersToo;
var p: TRowPlanes; k, kind, size: Integer;
begin
  RandSeed := 7;
  for k := 0 to 8 do begin
    Fill(p, 20, 30, 9, 1, True, True);
    with p.Buckets[7][29] do case k of 0: Red := Red + 0.5; 1: Count := 1e18; 2: Count := -3; 3: Blue := NaN; 4: Green := Infinity; 5: begin Count := 0; Red := 4; end; end;
    case k of 6: p.Layers.Buckets[0][3][29].Count := 1e6; 7: p.Layers.Index[0][3][29] := 0.1234567; 8: p.Depths[3][29] := 900; end;
    if k = 5 then p.Depths[7][29] := NO_DEPTH;
    AssertEquals(Format('caso %d', [k]), '', RoundTrip(p, 20, 30, kind, size)); if k < 8 then AssertEquals(Format('così com''è %d', [k]), 0, kind);
  end;
end;

function SaveRaw(cp: TControlPoint; threads, memory: Integer; const n: TNoiseSettings; keep: Boolean = False): TBaseRenderer;
begin
  Result := NewRenderer(cp, threads, memory); Result.Noise := n; Result.RawFile := RawName; Result.SaveRaw := True; if keep then begin Result.KeepDepths := True; Result.ReserveMargin := MAX_NOISE_MARGIN; end;
  Result.Render; TAssert.AssertTrue('RAW non scritto', Result.RawSaved and FileExists(RawName)); TAssert.AssertFalse(FileExists(RawName + '.new'));
end;

function Reopen(cp: TControlPoint; threads: Integer = 2; memory: Integer = 0; asItIs: Boolean = False): TBaseRenderer;
begin Result := NewRenderer(cp, threads, memory); Result.ResumeFrom(TPartialRender.Create(RawName)); Result.AsItIs := asItIs; Result.Render; TAssert.AssertFalse(Result.Failed); end;

function SizeOfFile(const n: string): Int64; var f: TFileStream; begin f := TFileStream.Create(n, fmOpenRead or fmShareDenyNone); Result := f.Size; f.Free; end;

procedure TTestRaw.RealOnesAreSmall;
var cp: TControlPoint; p: TPartialRender; raw: Int64;
begin
  cp := Flame(200); SaveRaw(cp, 2, 0, DefaultNoise).Free; p := TPartialRender.Create(RawName);
  try raw := p.Int('section-2'); AssertTrue(raw > 4000000); AssertTrue(Format('%d byte invece di %d', [SizeOfFile(RawName), raw]), SizeOfFile(RawName) * 6 < raw); AssertTrue(p.Whole and p.Even); AssertEquals('<flame/>', p.Flame);
  finally p.Free; cp.Free; end;
end;

// un bit cambiato in un punto qualunque: errore, mai un'immagine sbagliata
procedure TTestRaw.DamagedBlocks;
var cp: TControlPoint; r: TBaseRenderer; m: TMemoryStream; k: Integer; b: Byte; s: string;
begin
  cp := Flame(20); SaveRaw(cp, 2, 0, DefaultNoise).Free; m := TMemoryStream.Create;
  try
    for k := 0 to 19 do begin
      if k = 0 then m.LoadFromFile(RawName); m.Position := (m.Size - 1) * k div 19; m.Read(b, 1); b := b xor 16; m.Position := m.Position - 1; m.Write(b, 1); m.SaveToFile(RawName); s := ''; r := NewRenderer(cp);
      try try r.ResumeFrom(TPartialRender.Create(RawName)); r.Render; except on E: EPartialRender do s := E.Message; end; finally r.Free; end;
      AssertTrue(Format('accettato: %d', [k]), s <> ''); m.Position := (m.Size - 1) * k div 19; b := b xor 16; m.Write(b, 1);
    end;
  finally m.Free; cp.Free; end;
end;

procedure TTestRaw.PixelsAreTheSame;
var a, b: TBytes; ra, rb: TByteRows; k, i, y, w, h, step: Integer; d: TBytes;
begin
  RandSeed := 8;
  for k := 0 to 7 do begin
    step := 1 + 2 * (k and 1); w := 1 + 37 * (k div 2); h := 1 + 23 * (k div 2); SetLength(a, w * h * step); b := nil; SetLength(b, w * h * step); for i := 0 to High(a) do if k < 4 then a[i] := Random(256) else a[i] := (i div 7 + Random(3)) and 255;
    SetLength(ra, h); SetLength(rb, h); for y := 0 to h - 1 do begin ra[y] := @a[y * w * step]; rb[y] := @b[y * w * step]; end;
    d := PackPixels(ra, w, step); UnpackPixels(d, rb, w, step); AssertTrue(IntToStr(k), CompareMem(@a[0], @b[0], Length(a)));
  end;
end;

procedure SamePicture(const what: string; a, b: TBaseRenderer; most: Double);
var x, y: TScanBuffer; d: Double;
begin x := Picture(a); y := Picture(b); try d := Diff(x, y); TAssert.AssertTrue(Format('%s: %.4f', [what, d]), d <= most); finally x.Free; y.Free; end; end;

procedure TTestRaw.SavedAndOpened;
var cp: TControlPoint; r, o: TBaseRenderer; t: Integer; n: TNoiseSettings; at: QWord;
begin
  for t := 0 to 3 do begin
    n := DefaultNoise; if t >= 2 then n.Method := nmAdaptive; if t = 3 then n.Space := nsDepth;
    if t = 3 then cp := Flame(60, 'cam_pitch="0.6"', 'group="B"') else cp := Flame(60); if t = 3 then AssertTrue(cp.reactions.FromText('B/A:gradient-color:speed=300:color=FF8000'));
    r := SaveRaw(cp, 1 + t mod 2, 0, n); o := nil;
    try o := Reopen(cp, 2 - t mod 2); SamePicture(Format('riaperto %d', [t]), r, o, IfThen(t = 3, 0.3, 0)); AssertEquals('densità', cp.sample_density, 60, 1e-9);
    finally r.Free; o.Free; cp.Free; end;
  end;
  // non si calcola nulla: anche con una densità altissima è immediato
  cp := Flame(4000); SaveRaw(cp, 4, 0, DefaultNoise).Free; at := GetTickCount64; o := Reopen(cp, 1); at := GetTickCount64 - at; o.Free; cp.Free; AssertTrue(Format('%d ms', [at]), at < 1500);
end;

procedure TTestRaw.SavedInSlices;
var cp: TControlPoint; r, o: TBaseRenderer; p: TPartialRender;
begin
  cp := Flame(60); r := SaveRaw(cp, 2, 4, DefaultNoise); o := nil;
  try
    AssertTrue(r.NrSlices > 1); p := TPartialRender.Create(RawName); try AssertTrue(p.Whole and p.Even); AssertTrue(p.Has(psStore)); AssertFalse(p.Has(psWindow)); finally p.Free; end;
    o := Reopen(cp); AssertEquals('ora intero', 1, o.NrSlices); SamePicture('a fette, riaperto intero', r, o, 0.05); FreeAndNil(o);
    o := Reopen(cp, 1, 2); AssertTrue(o.NrSlices > r.NrSlices); SamePicture('in altre fette', r, o, 0.05);
  finally r.Free; o.Free; cp.Free; end;
end;

procedure TTestRaw.OpenedWithLessMemory;
var cp: TControlPoint; r, o: TBaseRenderer; n: TNoiseSettings;
begin
  cp := Flame(60); r := SaveRaw(cp, 2, 0, DefaultNoise, True); o := nil; n := DefaultNoise; n.Method := nmMedian;
  try
    // e per il ritocco, che vuole i contatori di tutte le fette
    o := NewRenderer(cp, 2, 6); o.ResumeFrom(TPartialRender.Create(RawName)); o.KeepBuckets := True; o.Render; AssertTrue('a fette', o.NrSlices > 1); AssertTrue('ritoccabile', o.CanUpdate); SamePicture('con poca memoria', r, o, 0.05);
    o.Noise := n; o.UpdateImage(cp); r.Noise := n; r.UpdateImage(cp); SamePicture('ritoccato', r, o, 1);
  finally r.Free; o.Free; cp.Free; end;
end;

// il rumore si decide dopo: deve venire come se lo si fosse chiesto prima
procedure TTestRaw.OpenedWithOtherNoise;
var cp: TControlPoint; r, o: TBaseRenderer; n: TNoiseSettings;
begin
  cp := Flame(40); n := DefaultNoise; r := SaveRaw(cp, 2, 0, n, True); r.Free; n.Method := nmAdaptive; r := nil; o := nil;
  try
    o := NewRenderer(cp); o.ResumeFrom(TPartialRender.Create(RawName)); o.Noise := n; o.Render; r := NewRenderer(cp); r.ResumeFrom(TPartialRender.Create(RawName)); r.Render; r.KeepBuckets := True; r.Noise := n; r.UpdateImage(cp); SamePicture('prima e dopo', r, o, 0);
    AssertEquals('nessun taglio', DefaultNoise.Values[nmAdaptive, npSpread], o.Noise.Values[nmAdaptive, npSpread]);
  finally r.Free; o.Free; cp.Free; end;
end;

procedure MakeHalf(cp: TControlPoint; at: Double; memory: Integer = 0; slice: Integer = 0);
begin StopAndSaveAt(cp, at, memory, slice); DeleteFile(RawName); if not RenameFile(PartialName, RawName) then TAssert.Fail('file parziale'); end;

procedure TTestRaw.PartialAsItIs;
var cp, fewer: TControlPoint; w, o: TBaseRenderer; a, b: TScanBuffer; p: TPartialRender; t: Integer; done: Double;
begin
  cp := Flame(300); MakeHalf(cp, 0.3); o := nil; a := nil; b := nil; w := nil; fewer := nil;
  try
    p := TPartialRender.Create(RawName); done := p.Number('done'); AssertTrue(p.Even and not p.Whole); p.Free;
    // com'è un rendering intero con altrettanti punti
    fewer := Flame(300 * done); w := NewRenderer(fewer); w.Render; a := Picture(w);
    for t := 1 to 2 do begin
      o := Reopen(cp, t, 0, True); b := Picture(o); AssertTrue('punti in più', o.Batch < Round(o.NrBatches / done) + 1); AssertEquals('stessa luce', Light(a, 0, a.Height - 1), Light(b, 0, a.Height - 1), Light(a, 0, a.Height - 1) * 0.01); CheckLike('come con meno punti', fewer, o); FreeAndNil(o); FreeAndNil(b);
    end;
    // a fette le parti sono diverse: così com'è non si può
    MakeHalf(cp, 0.3, 2, 1); p := TPartialRender.Create(RawName); AssertFalse(p.Even or p.Whole); p.Free;
  finally a.Free; b.Free; w.Free; o.Free; fewer.Free; cp.Free; end;
end;

procedure TTestRaw.PartialCompleted;
var cp: TControlPoint; r, o: TBaseRenderer; p: TPartialRender; k: Integer;
begin
  cp := Flame(100); r := nil; o := nil;
  try
    for k := 0 to 1 do begin
      // ripreso, finito, e il RAW completo al posto di quello parziale
      MakeHalf(cp, 0.4, 0); r := NewRenderer(cp, 2, IfThen(k = 0, 0, 3)); r.ResumeFrom(TPartialRender.Create(RawName)); r.RawFile := RawName; r.SaveRaw := True; r.Render; AssertTrue(r.RawSaved); AssertEquals(k = 1, r.NrSlices > 1); CheckLike('completato', cp, r);
      p := TPartialRender.Create(RawName); AssertTrue('intero', p.Whole); p.Free; o := Reopen(cp); SamePicture('riaperto', r, o, 0.05); FreeAndNil(r); FreeAndNil(o);
    end;
  finally r.Free; o.Free; cp.Free; end;
end;

type TBreaker = class Renderer: TBaseRenderer; procedure Progress(p: Double); end;
procedure TBreaker.Progress(p: Double); begin if (p >= 0.3) and (p < 1) then Renderer.BreakRender; end;

// fermato tenendo l'immagine incompleta: il RAW dice quanto manca, e si può finire
procedure TTestRaw.InterruptedOnes;
var cp: TControlPoint; r, o: TBaseRenderer; b: TBreaker; p: TPartialRender;
begin
  cp := Flame(300); b := TBreaker.Create; r := NewRenderer(cp, 1); b.Renderer := r; o := nil;
  try
    r.OnProgress := b.Progress; r.RawFile := RawName; r.SaveRaw := True; r.Render; r.OnProgress := nil; AssertTrue(r.RawSaved); p := TPartialRender.Create(RawName); AssertTrue(Format('%g', [p.Number('done')]), (p.Number('done') > 0.25) and (p.Number('done') < 0.6)); AssertTrue(p.Even); p.Free;
    o := Reopen(cp, 1, 0, True); SamePicture('così com''è', r, o, 0); FreeAndNil(o); o := Reopen(cp); CheckLike('finito', cp, o);
  finally b.Free; r.Free; o.Free; cp.Free; end;
end;

// i file scritti dalla 1.8, che non erano compressi
procedure TTestRaw.FilesOfVersion18;
var cp: TControlPoint; r: TBaseRenderer; p: TPartialRender; k, i, w, h, n, y: Integer; planes: TRowPlanes; f: TFileStream; s, name: string; sec: TPartialSection; colors, alpha: TByteRows; store: TBytes;
const Crc = 8;
begin
  cp := Flame(100, 'cam_pitch="0.6"', 'group="B"');
  try
    for k := 0 to 2 do begin
      case k of 0: MakeHalf(cp, 0.4); 1: MakeHalf(cp, 0.4, 3, 1); 2: begin MakeHalf(cp, 0.5); r := NewRenderer(cp, 1, 3); r.ResumeFrom(TPartialRender.Create(RawName)); r.StopAndSave; r.Render; r.Free; AssertTrue(RenameFile(PartialName, RawName) or (DeleteFile(RawName) and RenameFile(PartialName, RawName))); end; end;
      p := TPartialRender.Create(RawName); name := RawName + '.vecchio'; f := TFileStream.Create(name, fmCreate);
      try
        // l'intestazione è la stessa; le parti una dopo l'altra, un piano alla volta
        s := p['size']; s := Copy(s, Pos(' ', s) + 1, 99); w := StrToInt(Copy(s, 1, Pos(' ', s) - 1)); FillChar(planes, SizeOf(planes), 0); s := 'APOPHYSIS-HALF-1'; f.WriteBuffer(s[1], 16); p.Header.LineBreak := #10; s := p.Header.Text + #10 + p.Flame; s := TextCheck(s) + s; n := Length(s); f.WriteBuffer(n, 4); f.WriteBuffer(s[1], n);
        if p.Has(psPixels) then begin SetLength(store, cp.Width * cp.Height * 4); SetLength(colors, cp.Height); SetLength(alpha, cp.Height); for y := 0 to cp.Height - 1 do begin colors[y] := @store[y * cp.Width * 4]; alpha[y] := @store[y * cp.Width * 4 + cp.Width * 3]; end; p.ReadPixels(colors, alpha, nil, cp.Width); f.WriteBuffer(store[0], Length(store)); end;
        for sec := psStore to psRest do if p.Has(sec) then begin h := p.Int('section-' + IntToStr(Ord(sec))) div (w * 32); planes.Buckets := nil; SetLength(planes.Buckets, h, w); p.ReadRows(sec, planes, 0, h, w); for i := 0 to h - 1 do f.WriteBuffer(planes.Buckets[i][0], w * 32); end;
        s := 'COMPLETE'; f.WriteBuffer(s[1], 8);
      finally f.Free; p.Free; end;
      AssertTrue(Format('non compresso %d', [k]), SizeOfFile(name) > 3 * SizeOfFile(RawName)); DeleteFile(RawName); RenameFile(name, RawName);
      // ripreso, anche salvandolo di nuovo a metà
      r := NewRenderer(cp, 2, IfThen(k = 0, 0, 3)); r.ResumeFrom(TPartialRender.Create(RawName)); r.StopAndSave; r.Render; AssertTrue(r.Hibernated); r.Free;
      r := NewRenderer(cp, 2, IfThen(k = 0, 0, 3)); r.ResumeFrom(TPartialRender.Create(PartialName)); try r.Render; AssertFalse(r.Failed); CheckLike(Format('vecchio formato %d', [k]), cp, r); finally r.Free; end;
      r := Reopen(cp, 1, IfThen(k = 0, 0, 3)); try CheckLike(Format('vecchio formato, subito %d', [k]), cp, r); finally r.Free; end;
    end;
  finally cp.Free; end;
end;

procedure TTestRaw.NotWrittenIfNotWanted;
var cp: TControlPoint; r: TBaseRenderer;
begin cp := Flame(5); r := NewRenderer(cp); r.RawFile := RawName; r.Render; AssertFalse(r.RawSaved); AssertFalse(FileExists(RawName)); r.Free; cp.Free; end;

// l'immagine vale di più: se il RAW non si può scrivere, viene lo stesso
procedure TTestRaw.NoFolderNoRaw;
var cp: TControlPoint; r: TBaseRenderer; l: TStringList;
begin
  cp := Flame(20); r := NewRenderer(cp); l := TStringList.Create;
  try r.Output := l; r.RawFile := GetTempDir + 'non-esiste/x' + PARTIAL_EXT; r.SaveRaw := True; r.Render; AssertFalse(r.Failed); AssertFalse(r.RawSaved); CheckLike('senza RAW', cp, r); AssertTrue(l.Text, Pos('non-esiste', l.Text) > 0);
  finally r.Output := nil; l.Free; r.Free; cp.Free; end;
end;

type
  TChanger = class Renderer: TBaseRenderer; Slice: Integer; Noise: TNoiseSettings; Done, Accepted: Boolean; procedure Progress(p: Double); end;
procedure TChanger.Progress(p: Double);
begin
  if Done or (p < 0.3) or (Renderer.Slice < Slice) then Exit; Done := True;
  Accepted := Renderer.ChangeNoise(Noise) and Renderer.ChangeTransparency(True) and Renderer.KeepForRetouch and Renderer.ChangeSaveRaw(True);
end;

procedure TTestRaw.ChangedWhileItCalculates;
var cp, flat: TControlPoint; r, w: TBaseRenderer; c: TChanger; n: TNoiseSettings; t: Integer;
begin
  cp := Flame(60); n := DefaultNoise; n.Method := nmAdaptive; c := TChanger.Create; r := nil; w := nil;
  try
    for t := 1 to 2 do begin
      r := NewRenderer(cp, t); r.ReserveMargin := MAX_NOISE_MARGIN; r.RawFile := RawName; c.Renderer := r; c.Noise := n; c.Done := False; r.OnProgress := c.Progress; r.Render; r.OnProgress := nil; AssertTrue('accettato', c.Accepted); AssertTrue('RAW', r.RawSaved); AssertTrue(r.Noise.Method = nmAdaptive); AssertTrue(r.CanUpdate and not r.Reduced);
      AssertTrue('trasparente', r.GetTransparentImage <> nil);
      // come se lo si fosse chiesto dall'inizio
      cp.Transparency := True; w := NewRenderer(cp); w.ResumeFrom(TPartialRender.Create(RawName)); w.Noise := n; w.Render; cp.Transparency := False; SamePicture('come dall''inizio', w, r, 0); FreeAndNil(w); FreeAndNil(r);
    end;
  finally c.Free; r.Free; w.Free; cp.Free; end;
end;

// ciò che si è cambiato vale anche per chi lo finirà dopo, e per chi cambia prima che il motore esista
procedure TTestRaw.ChangedAndStopped;
var cp: TControlPoint; t: TRenderThread; k: Integer; n, found: TNoiseSettings; p: TPartialRender;
begin
  cp := Flame(3000); n := DefaultNoise; n.Method := nmMedian;
  try
    for k := 0 to 1 do begin
      t := TRenderThread.Create;
      try
        t.NrThreads := 2; t.SetCP(cp); t.PartialFile := RawName; t.FlameText := '<flame/>'; t.Extra.Values['transparent'] := '0'; t.Extra.Values['image'] := 'a.png'; AssertTrue(t.CanChange); if k = 1 then begin t.Resume; Sleep(150); end;
        AssertTrue(t.ChangeNoise(n) and t.ChangeTransparency(True) and t.ChangeSaveRaw(True) and t.KeepForRetouch); t.ChangeExtra('image', 'b.webp'); if k = 0 then begin t.Resume; Sleep(150); end; t.StopAndSave; t.WaitFor; AssertTrue(t.Hibernated); AssertFalse(t.RawSaved);
      finally t.Free; end;
      p := TPartialRender.Create(RawName); try AssertTrue(NoiseFromText(p['noise'], found)); AssertTrue(found.Method = nmMedian); AssertEquals('1', p['transparent']); AssertEquals('b.webp', p['image']); finally p.Free; end;
    end;
  finally cp.Free; end;
end;

procedure TTestRaw.TooLateToChange;
var cp: TControlPoint; r: TBaseRenderer;
begin
  cp := Flame(5); r := NewRenderer(cp); AssertTrue(r.CanChange); r.Render;
  try AssertFalse(r.CanChange); AssertFalse(r.ChangeNoise(DefaultNoise)); AssertFalse(r.ChangeTransparency(True)); AssertFalse(r.KeepForRetouch); AssertFalse(r.ChangeSaveRaw(True)); finally r.Free; cp.Free; end;
end;

// a fette si può finché la prima non è finita: poi le altre verrebbero diverse
procedure TTestRaw.ChangedInSlices;
var cp: TControlPoint; r, o: TBaseRenderer; c: TChanger; k: Integer;
begin
  cp := Flame(60); c := TChanger.Create; r := nil; o := nil;
  try
    for k := 0 to 1 do begin
      DeleteFile(RawName); r := NewRenderer(cp, 1, 4); r.ReserveMargin := MAX_NOISE_MARGIN; r.RawFile := RawName; c.Renderer := r; c.Noise := DefaultNoise; c.Slice := k; c.Done := False; r.OnProgress := c.Progress; r.Render; r.OnProgress := nil; AssertTrue(r.NrSlices > 1); AssertTrue(c.Done); AssertEquals('accettato', k = 0, c.Accepted); AssertEquals('RAW', k = 0, r.RawSaved); AssertEquals('ritocco', k = 0, r.CanUpdate); cp.Transparency := k = 0; CheckLike('a fette', cp, r); cp.Transparency := False;
      if k = 0 then begin o := Reopen(cp); AssertTrue(o.NrSlices = 1); FreeAndNil(o); end; FreeAndNil(r);
    end;
  finally c.Free; r.Free; o.Free; cp.Free; end;
end;

initialization
  RegisterTest('Raw', TTestRaw.Suite);
end.
