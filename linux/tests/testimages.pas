{ pre_dc_image: lettura dei formati, punti mai sul trasparente, colori, salvataggio dentro il frattale o con un percorso, copie, annulla, thread, comandi dell'editor. }
unit testimages;
{$mode delphi}{$H+}
interface
uses fpcunit, testregistry;
type
  TTestImages = class(TTestCase)
  protected
    Dir: string;
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure EveryFormat;
    procedure GifsOfEveryKind;
    procedure DamagedFilesDoNoHarm;
    procedure TurnedPhotographs;
    procedure NotAnImage;
    procedure TooLarge;
    procedure SvgSizes;
    procedure SvgReadsNoFiles;
    procedure OpaquePixelsOftenAsTheyAre;
    procedure NoPointsWhereTransparent;
    procedure PaintLeavesOutTheTransparent;
    procedure AllTransparent;
    procedure FollowsTheTriangle;
    procedure ColoursOfTheImage;
    procedure ColoursFadeWithTheSpeed;
    procedure ColoursOfTheGradient;
    procedure KeptInside;
    procedure KeptBeside;
    procedure KeptWhereItIs;
    procedure SameNameOtherImage;
    procedure StrangeNames;
    procedure DamagedInside;
    procedure MissingStaysWritten;
    procedure ForbiddenPaths;
    procedure CopiesAndUndo;
    procedure NeverByChance;
    procedure MixedFlames;
    procedure ThreadsDoTheSame;
    procedure InTheRaw;
    procedure OldFlamesAsBefore;
    procedure UnderLinear;
  end;
  TTestImagesEditor = class(TTestCase)
  published
    procedure ChosenInTheEditor;
  end;
implementation
uses SysUtils, Classes, Math, Types, Base64, Forms, Controls, FileUtil, FPImage, FPWritePNG, FPWriteJPEG, FPWriteBMP, FPWriteTIFF, FlameImages, varPreDcImage, VariationGroups, XFormMan, XForm, BaseVariation, FastRandom, ControlPoint, Global,
  ImageFormats, RenderingInterface, RenderStore, HalfRender, Main, Editor, Options, FineTextures, ScanBuf, testengine, testmemory, testshims, testgui;

const W = 40; H = 20;
{ a sinistra rosso, a destra blu; trasparenti la colonna di mezzo e l'angolo in basso a destra; semitrasparente l'angolo in alto a destra }
function Dot(x, y: Integer): TFPColor;
begin
  if (x >= 18) and (x < 22) or (x >= 30) and (y >= 14) then exit(FPColor(0, $FFFF, 0, 0));
  if x < 18 then Result := FPColor($FFFF, 0, 0) else Result := FPColor(0, 0, $FFFF); if (x >= 30) and (y < 6) then Result.Alpha := $8080;
end;

procedure WriteSample(const name: string; w_: Integer = W; h_: Integer = H; clear: Boolean = False);
var m: TFPMemoryImage; x, y: Integer; wr: TFPCustomImageWriter; e: string;
begin
  m := TFPMemoryImage.Create(w_, h_); e := ExtractFileExt(name);
  if e = '.png' then begin wr := TFPWriterPNG.Create; TFPWriterPNG(wr).UseAlpha := True; TFPWriterPNG(wr).WordSized := False; end
  else if e = '.jpg' then begin wr := TFPWriterJPEG.Create; TFPWriterJPEG(wr).CompressionQuality := 100; end
  else if e = '.tif' then wr := TFPWriterTIFF.Create else begin wr := TFPWriterBMP.Create; TFPWriterBMP(wr).BitsPerPixel := 24; end;
  try for y := 0 to h_ - 1 do for x := 0 to w_ - 1 do if clear then m.Colors[x, y] := FPColor(0, 0, 0, 0) else m.Colors[x, y] := Dot(x mod W, y mod H); m.SaveToFile(name, wr); finally wr.Free; m.Free; end;
end;

procedure WriteText(const name, s: string); var f: TFileStream; begin f := TFileStream.Create(name, fmCreate); try if s <> '' then f.WriteBuffer(s[1], Length(s)); finally f.Free; end; end;
function ReadText(const name: string): string; var f: TFileStream; begin f := TFileStream.Create(name, fmOpenRead); try SetLength(Result, f.Size); if f.Size > 0 then f.ReadBuffer(Result[1], f.Size); finally f.Free; end; end;

function Flame(const attrs: string; const more: string = ''; const name: string = 'img'): string;
begin
  Result := '<flame name="' + name + '" size="120 80" center="0 0" scale="50" oversample="1" filter="0.2" quality="200" background="0 0 0" brightness="4" gamma="4" gamma_threshold="0.01" >'#10 +
    '<xform weight="1" color="0" linear="1" coefs="1 0 0 1 0 0" ' + attrs + '/>'#10 + more + Palette(10, 200, 30) + '</flame>';
end;

procedure Points(cp: TControlPoint; out p: TPointsArray; n: Integer = 20000);
begin cp.Prepare; SetLength(p, n); FillChar(p[0], n * SizeOf(p[0]), 0); cp.IterateXYC(n, p); end;

procedure TTestImages.SetUp; begin Dir := IncludeTrailingPathDelimiter(GetTempFileName('', 'img')); DeleteFile(ExcludeTrailingPathDelimiter(Dir)); ForceDirectories(Dir); PictureFolder := Dir; end;
procedure Erase(const d: string); var r: TSearchRec; begin if FindFirst(d + '*', faAnyFile, r) = 0 then repeat if (r.Name = '.') or (r.Name = '..') then continue; if r.Attr and faDirectory <> 0 then Erase(d + r.Name + PathDelim) else DeleteFile(d + r.Name); until FindNext(r) <> 0; FindClose(r); RemoveDir(d); end;
procedure TTestImages.TearDown; begin PictureFolder := ''; if Pos('img', Dir) > 0 then Erase(Dir); end;

const SVG = '<svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" width="40" height="20"><rect width="18" height="20" fill="#f00"/><path d="M22 0h18v14h-10v6h-8z" fill="#00f"/>%s</svg>';
type TRows = class color, alpha: array of Byte; function C(y: Integer): Pointer; function A(y: Integer): Pointer; end;
function TRows.C(y: Integer): Pointer; begin Result := @color[y * W * 3]; end;
function TRows.A(y: Integer): Pointer; begin Result := @alpha[y * W]; end;
procedure WriteWebP(const name: string);
var r: TRows; x, y: Integer; d: TFPColor;
begin
  r := TRows.Create; SetLength(r.color, W * H * 3); SetLength(r.alpha, W * H);
  for y := 0 to H - 1 do for x := 0 to W - 1 do begin d := Dot(x, y); r.color[(y * W + x) * 3] := d.Blue shr 8; r.color[(y * W + x) * 3 + 1] := d.Green shr 8; r.color[(y * W + x) * 3 + 2] := d.Red shr 8; r.alpha[y * W + x] := d.Alpha shr 8; end;
  try SaveWebP(name, W, H, r.C, r.A, 100, True); finally r.Free; end;
end;

procedure TTestImages.EveryFormat;
var n: Integer; r: TRaster; k: IInterface; e: string; c: TPictureColor; clear: Boolean;
begin
  WriteText(Dir + 'a.svg', Format(SVG, [''])); WriteWebP(Dir + 'a.webp');
  for e in TStringArray.Create('.png', '.jpg', '.bmp', '.tif', '.webp', '.svg') do begin
    if not FileExists(Dir + 'a' + e) then WriteSample(Dir + 'a' + e);
    n := PictureFromFile(Dir + 'a' + e); AssertTrue(e, n > 0); AssertEquals('a' + e, PictureName(n)); r := RasterOf(n, 400, k); AssertTrue(e, r <> nil); clear := (e <> '.jpg') and (e <> '.bmp');
    AssertEquals(e, 2 * r.Height, r.Width); if e <> '.svg' then AssertEquals(e, W, r.Width) else AssertEquals(400, r.Width);
    c := r.Color(r.Width * 0.2, r.Height * 0.5); AssertTrue(e + ' rosso', (c.r > 0.95) and (c.g < 0.05) and (c.b < 0.05)); c := r.Color(r.Width * 0.65, r.Height * 0.5); AssertTrue(e + ' blu', (c.b > 0.95) and (c.r < 0.05));
    AssertEquals(e + ' pieno', 255, r.Opacity(1, 1)); if clear then begin AssertEquals(e + ' mezzo', 0, r.Opacity(r.Width div 2, 1)); AssertEquals(e + ' angolo', 0, r.Opacity(r.Width - 1, r.Height - 1)); end;
    if clear and (e <> '.svg') then AssertEquals(e + ' semitrasparente', 128, r.Opacity(W - 2, 1));
    AssertEquals('lo stesso file, lo stesso numero', n, PictureFromFile(Dir + 'a' + e));
  end;
  // il nome non conta: decide quello che c'e' dentro
  CopyFile(Dir + 'a.png', Dir + 'b.jpg'); AssertEquals('gli stessi byte', PictureFromFile(Dir + 'a.png'), PictureFromFile(Dir + 'b.jpg'));
end;

function Decoded(const s: string): string; var b: TBinArray; n: Integer; begin n := 0; B64Decode(s, b, n); SetLength(Result, n); if n > 0 then Move(b[0], Result[1], n); end;

// fatte da Pillow: il colore n e' (x*x + 3*y + x*y) mod quanti
const
  GIF_PIENA = 'R0lGODdhKAAeAIMAAAAH/xM87iZx3TmmzEzbu18QqnJFmYV6iJivd6vkZr4ZVdFOROSDMwAAAAAAAAAAACwAAAAAKAAeAAAI/wABBCCQYAADBQoYDEhAIIBAggYRKmTocGDBgwkXNgQwoEACAQoOGDigQECCAgM6fgw5suTJlB5BiiRpEuUAAwkCICAgQAABBAESGCiA' +
    'UydPn0CFEs25s+fPoENxAjAQYIGCBQEMAEhw4ECCqVWvZt3a9StVq1i1cvXKgMCCAwUKHFhAgEECBAnavo07t+7dvG7hyqVrFy8DAQgGAGDAEYGABQkSLECsmPEAx5AlU17c+HHkyQUYIDBgAAGDAgAUJFAAIPTo0qdTr24tmrRp1KpZF0jM+bJnzbwtY/68WfjvyQj2' +
    'DvZrODBfwn/1Cu5bGDBWtGPXmg2blqxXsNjVlv0Fe/Sp0qJNkUJdatRp0qhMCcx0aTMmS5ovVcpsWRPmSpIZUfTQRRJpVBFEGE20kUURDRhRgAsiWKCADCZoIEf2zdeffvfR599++NmEXnnvsZeeefC1p95524XnXYtiiffdWTG+KN1zzFk3HXTNKUdddMV1lhlylQlJ' +
    'XHBGauaabbHlRttrt8mmW22w4TbbbkX6NmSQWh6Z5XDA+cijjjhWd+NyZrrFXXbj0didduDVCCdVJK43ont2xocni0ZpmF+G/P35X6D1/TdhhARCeGCiCi7aYIWHOmohhRIqiuGgIX7Y4YaAZnqTniumeGKJd4a6VJxvtrmmjDCm6lVAADs=';
  GIF_RIGHE = 'R0lGODlhKAAeAIMAAAAH/xM87iZx3TmmzEzbu18QqnJFmYV6iJivd6vkZr4ZVdFOROSDMwAAAAAAAAAAACH5BAEAAAMALAAAAAAoAB4AQAj/AAEEIJBgAAMFChgMSEAggECCBhEqZOhwYMGDCRc2BLDgQIECBxYQYJAAQQIGBDp+DDmy5MmUHkGKJGkS5YIEAAwEWKBg' +
    'QQADABIcOIBTJ0+fQIUSzbmz58+gQ4UaOKBAQIICAwYUSCBAwYGpVa9m3dr1K1WrWLVy9WozJkuaL1XKbFkT5sqZLjFO3GgxYkaKDy9K1FgR4kEEAwAwADAAgYCbCRYIQKyYsWPIkikvbvw4QeTJBhIEQEBAgAACCAIkMFAg9OjSp1Ovbi2atGnUqlkbcG07dm7ar2/L' +
    '1l0bNu7ZrBkg2I2AQQEAChIoAFBAOXPn0KVTt26g+fPo0wsY/B8OvPdx4sF9Iy+utixYtGPXmg2blqzX92IHTE68+bLnzPxZ1tlnmgmImQBNIQXVUkY5lVRUTB31lFJFFSbYX3wZNhhgfelFGGP2zQdfe/edlV+I+KVVoYQPMpjghBA2qCCF+1XG2YEF3vhfjf0NCKCN' +
    '/hEYoI5CAunjZC+2uKKDCy45Y4wBiHiifCnG556J9ckXmF97Wcjlhx1uuBFv4/1GpnBmFocmcm3dRVdcbuFVl1xv5VXdct1hB952eHqXXXjc+blnAXTKCaebcLU5V6IplbleeueV5yh6pInppYccaojhpQqQKGWWV9JnZYmiLhQhkxSe+qSLLDYZEAA7';
  GIF_BASSA = 'R0lGODdhCQADAIIAAAAH/xM87iZx3TmmzEzbuwAAAAAAAAAAACwAAAAACQADAAAIFwABBCBAIIBAggMAEAAwIOHCgQUPFgwIADs=';
  GIF_FUORI = 'R0lGODlhFAAQAIIAAAAH/xM87iZx3TmmzEzbu18QqnJFmYV6iCH5BAEAAMgALAAAAAAUABAAQAiKAAEEIBBAIEGDBQcmPKgQocOGChlKXEjx4USLCQ0EMFBAI0ePHTeG5CgggIACJU+mRGmS5UmQMEXGJNlypc2aLQcUCHDgQIACA3Ty9AlUKNGgO3v+RDp06YADBQoc' +
    'GBAgwNOoU6telYqVqlWoUr1unWr0aFmnSdE2LZrULNisX7tqfSs3bti5XQMCADs=';
  GIF_SPOSTATA = 'R0lGODdhEAAMAIICAAAH/xM87iZx3TmmzEzbuwAAAAAAAAAAACwEAAMACgAIAAAIMwABBCBAIIBAggEGACAAYIBChgMGFjw4kcAAAgIEWMSYUePFjBspGpSYcGHDhw1JigQQEAA7';
procedure TTestImages.GifsOfEveryKind;
  procedure Look(const name, data: string; w_, h_, left, top, fw, fh, colours, transparent: Integer);
  var r: TRaster; k: IInterface; x, y, n, i: Integer; c: Cardinal; s: string;
  begin
    WriteText(Dir + name + '.gif', Decoded(data)); r := RasterOf(PictureFromFile(Dir + name + '.gif'), 0, k); AssertEquals(name, w_, r.Width); AssertEquals(name, h_, r.Height);
    for y := 0 to h_ - 1 do for x := 0 to w_ - 1 do begin
      c := PCardinal(r.Row(y))[x]; s := Format('%s %d %d', [name, x, y]);
      if (x < left) or (y < top) or (x >= left + fw) or (y >= top + fh) then begin AssertEquals(s + ' scoperto', 0, c shr 24); continue; end;
      i := x - left; n := y - top; n := (i * i + n * 3 + i * n) mod colours; if n = transparent then begin AssertEquals(s + ' trasparente', 0, c shr 24); continue; end;
      AssertEquals(s, IntToHex($FF000000 or Cardinal((n * 19) mod 256 or ((n * 53 + 7) mod 256) shl 8 or ((255 - n * 17) and 255) shl 16), 8), IntToHex(c, 8));
    end;
  end;
begin
  Look('piena', GIF_PIENA, 40, 30, 0, 0, 40, 30, 13, -1); Look('righe', GIF_RIGHE, 40, 30, 0, 0, 40, 30, 13, 3); Look('bassa', GIF_BASSA, 9, 3, 0, 0, 9, 3, 5, -1);
  Look('fuori', GIF_FUORI, 20, 16, 0, 0, 20, 16, 8, -1); Look('spostata', GIF_SPOSTATA, 16, 12, 4, 3, 10, 8, 5, -1);
end;

// byte cambiati a caso: l'immagine si legge o no, ma il programma resta in piedi
procedure TTestImages.DamagedFilesDoNoHarm;
var e, s, t: string; i, j, seed, bad: Integer;
begin
  WriteText(Dir + 'a.gif', Decoded(GIF_RIGHE)); WriteWebP(Dir + 'a.webp'); WriteText(Dir + 'a.svg', Format(SVG, [''])); seed := RandSeed; RandSeed := 7; bad := 0;
  for e in TStringArray.Create('.gif', '.png', '.jpg', '.bmp', '.tif', '.webp', '.svg') do begin
    if not FileExists(Dir + 'a' + e) then WriteSample(Dir + 'a' + e); s := ReadText(Dir + 'a' + e);
    for i := 1 to 150 do begin
      t := s; for j := 0 to System.Random(4) do t[8 + System.Random(Length(t) - 8)] := Chr(System.Random(256)); if i mod 5 = 0 then SetLength(t, 8 + System.Random(Length(t) - 8)); WriteText(Dir + 'b' + e, t);
      try PictureFromFile(Dir + 'b' + e); except on EPicture do Inc(bad); end;
    end;
  end;
  RandSeed := seed; AssertTrue(IntToStr(bad), bad > 100);
end;

procedure TTestImages.TurnedPhotographs;
var s, t: string; o, n: Integer; r: TRaster; k: IInterface; c: TPictureColor;
begin
  WriteSample(Dir + 'a.jpg'); s := ReadText(Dir + 'a.jpg');
  for o := 1 to 8 do begin
    t := 'Exif'#0#0'MM'#0'*'#0#0#0#8#0#1#1#$12#0#3#0#0#0#1#0 + Chr(o) + #0#0#0#0#0#0;
    WriteText(Dir + IntToStr(o) + '.jpg', Copy(s, 1, 2) + #$FF#$E1#0 + Chr(Length(t) + 2) + t + Copy(s, 3, MaxInt)); n := PictureFromFile(Dir + IntToStr(o) + '.jpg'); r := RasterOf(n, 0, k);
    if o < 5 then AssertEquals(W, r.Width) else AssertEquals(H, r.Width);
    // il rosso, che era a sinistra
    case o of 1, 4: c := r.Color(5, 10); 2, 3: c := r.Color(W - 5, 10); 5, 6: c := r.Color(10, 5); else c := r.Color(10, W - 5); end; AssertTrue('orientamento ' + IntToStr(o), (c.r > 0.9) and (c.b < 0.1));
  end;
end;

procedure TTestImages.NotAnImage;
var s: string; n: Integer;
  function Said(const f: string): string; begin Result := ''; try PictureFromFile(f); except on E: EPicture do Result := E.Message; end; end;
begin
  WriteText(Dir + 'a.png', 'ciao'); AssertTrue(Said(Dir + 'a.png') <> ''); AssertTrue(Said(Dir + 'nessuno.png') <> ''); AssertTrue('una cartella', Said(Dir) <> ''); WriteText(Dir + 'v.png', ''); AssertTrue('vuoto', Said(Dir + 'v.png') <> '');
  // troncati: si dice, non ci si ferma
  WriteSample(Dir + 'b.png'); s := ReadText(Dir + 'b.png'); for n := 1 to 9 do begin WriteText(Dir + 'c.png', Copy(s, 1, Length(s) * n div 10)); Said(Dir + 'c.png'); end;
  WriteText(Dir + 's.svg', '<svg'); AssertTrue('svg a meta''', Said(Dir + 's.svg') <> ''); WriteWebP(Dir + 'b.webp'); s := ReadText(Dir + 'b.webp'); WriteText(Dir + 'c.webp', Copy(s, 1, Length(s) div 2)); AssertTrue(Said(Dir + 'c.webp') <> '');
end;

procedure TTestImages.TooLarge;
var s: string; begin
  WriteSample(Dir + 'a.png'); s := ReadText(Dir + 'a.png'); // le misure scritte nell'intestazione: 65536 x 65536, col suo CRC
  s := Copy(s, 1, 16) + #0#1#0#0#0#1#0#0 + Copy(s, 25, 5) + #$6C#$84#$30#$E3 + Copy(s, 34, MaxInt); WriteText(Dir + 'b.png', s);
  try PictureFromFile(Dir + 'b.png'); Fail('accettata'); except on E: EPicture do ; end;
end;

procedure TTestImages.SvgSizes;
var n: Integer; r: TRaster; k, k2: IInterface;
begin
  WriteText(Dir + 'a.svg', Format(SVG, [''])); n := PictureFromFile(Dir + 'a.svg');
  r := RasterOf(n, 100, k); AssertEquals(100, r.Width); AssertEquals(50, r.Height); AssertEquals('troppo poco', SVG_SIDE_MIN, RasterOf(n, 1, k2).Width); AssertEquals('quello di prima resta a chi lo usa', 100, r.Width); AssertEquals(255, r.Opacity(3, 3));
  WriteText(Dir + 'b.svg', '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 10 40"><rect width="10" height="40"/></svg>'); r := RasterOf(PictureFromFile(Dir + 'b.svg'), 200, k); AssertEquals(50, r.Width); AssertEquals(200, r.Height);
end;

procedure TTestImages.SvgReadsNoFiles;
var r: TRaster; k: IInterface; x, y: Integer;
begin
  WriteSample(Dir + 'a.png'); WriteText(Dir + 'a.svg', '<svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" width="40" height="20"><rect width="1" height="1"/><image width="40" height="20" xlink:href="' + Dir + 'a.png"/><image width="40" height="20" href="a.png"/></svg>');
  r := RasterOf(PictureFromFile(Dir + 'a.svg'), 40, k); for y := 2 to 19 do for x := 2 to 39 do AssertEquals(0, r.Opacity(x, y));
end;

procedure TTestImages.OpaquePixelsOftenAsTheyAre;
var r: TRaster; k: IInterface; c: TRandomState; i, full, half, n, px, py: Integer; x, y: Double; seen: array[0..W * H - 1] of Integer;
begin
  WriteSample(Dir + 'a.png'); r := RasterOf(PictureFromFile(Dir + 'a.png'), 0, k); c.Seed; FillChar(seen, SizeOf(seen), 0);
  for i := 1 to 2000000 do begin r.Pick(c, x, y); px := Trunc(x); py := Trunc(y); AssertTrue((px >= 0) and (px < W) and (py >= 0) and (py < H)); Inc(seen[py * W + px]); end;
  full := 0; half := 0; n := 0;
  for i := 0 to W * H - 1 do case r.Opacity(i mod W, i div W) of 0: AssertEquals('trasparente', 0, seen[i]); 255: begin Inc(n); Inc(full, seen[i]); AssertTrue('uno solo', Abs(seen[i] - 2000000 / 630) < 350); end; else Inc(half, seen[i]); end;
  AssertEquals('meta'' opachi, meta'' dei punti', 128 / 255, (half / 60) / (full / n), 0.01);
end;

procedure TTestImages.NoPointsWhereTransparent;
var cp: TControlPoint; p: TPointsArray; i, x, y: Integer;
begin
  WriteSample(Dir + 'a.png'); cp := ParseFlame(Flame('pre_dc_image="1" pre_dc_image_file="a.png"')); AssertTrue(cp.UsesPictures); AssertEquals('', cp.PictureProblems);
  try Points(cp, p); for i := 0 to High(p) do begin AssertTrue('si vede', p[i].o = 1); x := Floor((p[i].x + 1) * 20); y := Floor((p[i].y + 0.5) * 20); AssertTrue((x >= 0) and (x < W) and (y >= 0) and (y < H)); AssertTrue(Format('%d %d', [x, y]), Dot(x, y).Alpha > 0);
    AssertEquals('tutto dell''immagine', 255, p[i].tint.share); if x < 18 then AssertTrue(p[i].tint.r > 250) else AssertTrue(p[i].tint.b > 250); AssertEquals(0, p[i].tint.g); end; finally cp.Free; end;
end;

// i punti di un altro triangolo che cadono sul trasparente non ci sono, e nemmeno quelli che ne verrebbero
procedure TTestImages.PaintLeavesOutTheTransparent;
const A = 'pre_dc_image="1" pre_dc_image_mode="1" pre_dc_image_file="a.png" ';
var cp: TControlPoint; p: TPointsArray; i, x, y, red: Integer; final: Boolean; more: string;
begin
  WriteSample(Dir + 'a.png');
  for final := False to True do begin
    more := '<xform weight="1" color="1" blur="1.5" coefs="1 0 0 1 0 0"/>'#10; if final then more := more + '<finalxform color="0" symmetry="1" linear="1" coefs="1 0 0 1 0 0" ' + A + '/>'#10;
    if final then cp := ParseFlame(Flame('', more)) else cp := ParseFlame(Flame(A, more)); red := 0;
    try Points(cp, p); for i := 0 to High(p) do begin if not final and (p[i].g <> 0) then continue; AssertTrue(p[i].o = 1); x := Floor((p[i].x + 1) * 20); y := Floor((p[i].y + 0.5) * 20); AssertTrue('fuori', (x >= 0) and (x < W) and (y >= 0) and (y < H)); AssertTrue(Dot(x, y).Alpha > 0);
      if p[i].tint.r > 250 then Inc(red); AssertEquals(255, p[i].tint.share); end; AssertTrue(red > 1000); finally cp.Free; end;
  end;
end;

procedure TTestImages.AllTransparent;
var cp: TControlPoint; p: TPointsArray; i, m: Integer; t: QWord;
begin
  WriteSample(Dir + 'a.png', 30, 30, True); t := GetTickCount64;
  for m := 0 to 1 do begin cp := ParseFlame(Flame('pre_dc_image="1" pre_dc_image_file="a.png" pre_dc_image_mode="' + IntToStr(m) + '"')); try Points(cp, p); for i := 0 to High(p) do AssertTrue(p[i].o = 0); for i := 1 to 200 do cp.IterateXYC(Length(p), p); finally cp.Free; end; end;
  AssertTrue('non si aspetta per sempre', GetTickCount64 - t < 20000);
end;

procedure TTestImages.FollowsTheTriangle;
var cp: TControlPoint; p: TPointsArray; i: Integer; u, v, x, y: Double;
begin
  WriteSample(Dir + 'a.png'); cp := ParseFlame(Flame('pre_dc_image="1" pre_dc_image_file="a.png" pre_dc_image_angle="90" pre_dc_image_x="0.5" pre_dc_image_y="-0.25"'));
  with cp.xform[0] do begin c[0, 0] := 0.4; c[0, 1] := 0.3; c[1, 0] := -0.2; c[1, 1] := 0.6; c[2, 0] := 1; c[2, 1] := 2; SetVariation(GetVariationIndex(PICTURE_VARIATION), 2); end;
  try Points(cp, p); for i := 0 to High(p) do begin x := p[i].x - 1; y := p[i].y - 2; u := (0.6 * x + 0.2 * y) / 0.3 - 0.5; v := (-0.3 * x + 0.4 * y) / 0.3 + 0.25; // 90 gradi: x dell'immagine diventa y
      x := v / 2; y := -u / 2; AssertTrue(Format('%g %g', [x, y]), (Abs(x) <= 1.0001) and (Abs(y) <= 0.5001)); AssertTrue(Dot(EnsureRange(Floor((x + 1) * 20 + 1e-9), 0, W - 1), EnsureRange(Floor((y + 0.5) * 20 + 1e-9), 0, H - 1)).Alpha > 0); if p[i].tint.r > 128 then AssertTrue(x < 0) else AssertTrue(x > 0); end;
  finally cp.Free; end;
end;

function Rendered(cp: TControlPoint; threads: Integer = 2): TScanBuffer;
var r: TBaseRenderer; begin r := NewRenderer(cp, threads, 0); try r.Render; Result := Picture(r); finally r.Free; end; end;
function PixelOf(b: TScanBuffer; x, y: Integer): PByte; begin Result := PByte(b[y]) + 3 * x; end;

procedure TTestImages.ColoursOfTheImage;
var cp: TControlPoint; b: TScanBuffer; p: PByte; fine, on_: Boolean;
begin
  WriteSample(Dir + 'a.png'); cp := ParseFlame(Flame('pre_dc_image="1" pre_dc_image_file="a.png"')); fine := FineTexturesOn;
  try for on_ := False to True do begin FineTexturesOn := on_; b := Rendered(cp); try p := PixelOf(b, 30, 40); AssertTrue(Format('rosso %d %d %d', [p[2], p[1], p[0]]), (p[2] > 150) and (p[1] < 10) and (p[0] < 10)); p := PixelOf(b, 80, 40); AssertTrue('blu', (p[0] > 150) and (p[1] < 10) and (p[2] < 10)); p := PixelOf(b, 60, 40); AssertTrue('trasparente', p[0] + p[1] + p[2] < 12); p := PixelOf(b, 105, 60); AssertTrue('angolo', p[0] + p[1] + p[2] < 12); finally b.Free; end; end;
  finally FineTexturesOn := fine; cp.Free; end;
end;

// nelle copie resta tanto colore quanto ne lascia la velocita' del colore, come per la posizione nel gradiente
procedure TTestImages.ColoursFadeWithTheSpeed;
var cp: TControlPoint; p: TPointsArray; i, n, k: Integer; s: Double;
begin
  WriteSample(Dir + 'a.png');
  for k := 0 to 2 do begin
    s := k * 0.5; cp := ParseFlame(Flame('pre_dc_image="1" pre_dc_image_file="a.png"', Format('<xform weight="1" color="1" symmetry="%g" linear="1" coefs="0.5 0 0 0.5 5 0"/>'#10, [s]))); n := 0;
    try Points(cp, p); for i := 1 to High(p) do if (p[i].g = 1) and (p[i - 1].g = 0) then begin Inc(n); AssertEquals(255 * (1 + s) / 2, p[i].tint.share, 1); end; AssertTrue(n > 1000); finally cp.Free; end;
  end;
  cp := ParseFlame(Flame('pre_dc_image="1" var_color="0.25" pre_dc_image_file="a.png"')); try Points(cp, p); AssertEquals('color diretto al 25 %, poi la meta'' di quel che c''era', 255 * 0.25 / (1 - 0.75 * 0.5), p[High(p)].tint.share, 1); finally cp.Free; end;
end;

procedure TTestImages.ColoursOfTheGradient;
var cp: TControlPoint; p: TPointsArray; i: Integer;
begin
  WriteSample(Dir + 'a.png'); cp := ParseFlame(Flame('pre_dc_image="1" pre_dc_image_colors="1" pre_dc_image_file="a.png"'));
  try Points(cp, p); for i := 0 to High(p) do begin AssertEquals(0, p[i].tint.share); if p[i].x < 0 then AssertEquals(0.299, p[i].c, 0.01) else AssertEquals(0.114, p[i].c, 0.01); end; finally cp.Free; end;
end;

function NumberOf(cp: TControlPoint; i: Integer = 0): Integer; var v: Double; begin v := 0; cp.xform[i].GetVariable(PICTURE_FILE, v); Result := Round(v); end;
procedure SetSave(cp: TControlPoint; v: Double); begin cp.xform[0].SetVariable('pre_dc_image_save', v); end;
function Loaded(const f, name: string): TControlPoint; begin Result := ParseFlame(LoadXMLFlameText(f, name)); end;

procedure TTestImages.KeptInside;
var a, b: TControlPoint; s: string; n: Integer;
begin
  WriteSample(Dir + 'a.png'); a := ParseFlame(Flame('pre_dc_image="1" pre_dc_image_file="a.png"')); n := NumberOf(a); AssertTrue(n > 0); b := nil;
  try
    AssertTrue(MainForm.SaveXMLFlame(a, 'img', Dir + 'x.flame')); s := ReadText(Dir + 'x.flame'); AssertTrue('c''e'' una volta', Pos('<image id="', s) > 0); AssertTrue(Pos('pre_dc_image_file="#' + PictureOf(n).Id + '"', s) > 0); AssertEquals('niente cartella', False, DirectoryExists(Dir + 'images'));
    DeleteFile(Dir + 'a.png'); b := Loaded(Dir + 'x.flame', 'img'); AssertEquals('la stessa', n, NumberOf(b)); AssertTrue(b.UsesPictures);
    // due triangoli, la stessa immagine: una volta sola. E di nuovo nello stesso file
    FreeAndNil(a); a := ParseFlame(MainForm.RetrieveXML(b)); AssertEquals('riletta', n, NumberOf(a)); a.xform[1].Assign(a.xform[0]); s := MainForm.RetrieveXML(a); AssertEquals('seconda', n, NumberOf(a, 1)); AssertEquals('una volta', 1, (Length(s) - Length(StringReplace(s, '<image ', '', [rfReplaceAll]))) div 7);
    b.name := 'due'; AssertTrue(MainForm.SaveXMLFlame(b, 'due', Dir + 'x.flame')); b.name := 'img'; AssertTrue(MainForm.SaveXMLFlame(b, 'img', Dir + 'x.flame')); FreeAndNil(a); a := Loaded(Dir + 'x.flame', 'due'); AssertEquals(n, NumberOf(a));
  finally a.Free; b.Free; end;
end;

procedure TTestImages.KeptBeside;
var a, b: TControlPoint; s: string; n: Integer;
begin
  ForceDirectories(Dir + 'foto'); ForceDirectories(Dir + 'flame/figure'); WriteSample(Dir + 'foto/mia foto è.png'); WriteSample(Dir + 'flame/figure/b.png', W * 2, H); b := nil;
  a := ParseFlame(Flame('pre_dc_image="1" pre_dc_image_save="1" pre_dc_image_file="foto/mia foto è.png"')); n := NumberOf(a); AssertTrue(a.UsesPictures);
  try
    AssertTrue(MainForm.SaveXMLFlame(a, 'img', Dir + 'flame/x.flame')); s := ReadText(Dir + 'flame/x.flame'); AssertTrue(Copy(s, 400, 500), Pos('pre_dc_image_file="images/mia foto è.png"', s) > 0); AssertEquals(0, Pos('<image ', s)); AssertEquals('copiata', ReadText(Dir + 'foto/mia foto è.png'), ReadText(Dir + 'flame/images/mia foto è.png'));
    b := Loaded(Dir + 'flame/x.flame', 'img'); AssertEquals(n, NumberOf(b)); FreeAndNil(b);
    // gia' nella cartella del frattale: resta dov'e'
    PictureFolder := Dir + 'flame/'; FreeAndNil(a); a := ParseFlame(Flame('pre_dc_image="1" pre_dc_image_save="1" pre_dc_image_file="figure/b.png"')); AssertTrue(MainForm.SaveXMLFlame(a, 'img', Dir + 'flame/y.flame')); AssertTrue(Pos('"figure/b.png"', ReadText(Dir + 'flame/y.flame')) > 0); AssertFalse(FileExists(Dir + 'flame/images/b.png'));
    // in un'altra cartella: ci va anche l'immagine. E la cartella si puo' spostare
    AssertTrue(MainForm.SaveXMLFlame(a, 'img', Dir + 'foto/z.flame')); AssertTrue(FileExists(Dir + 'foto/images/b.png')); AssertTrue(RenameFile(Dir + 'foto', Dir + 'altrove')); b := Loaded(Dir + 'altrove/z.flame', 'img'); AssertTrue(b.UsesPictures);
  finally a.Free; b.Free; end;
end;

procedure TTestImages.KeptWhereItIs;
var a, b: TControlPoint; s: string;
begin
  ForceDirectories(Dir + 'foto'); ForceDirectories(Dir + 'flame'); WriteSample(Dir + 'foto/a.png', 50, 20); b := nil; a := ParseFlame(Flame('pre_dc_image="1" pre_dc_image_save="2" pre_dc_image_file="foto/a.png"'));
  try
    AssertTrue(MainForm.SaveXMLFlame(a, 'img', Dir + 'flame/x.flame')); s := ReadText(Dir + 'flame/x.flame'); AssertTrue(Copy(s, 400, 500), Pos('pre_dc_image_file="' + ExpandFileName(Dir + 'foto/a.png') + '"', s) > 0); AssertFalse(DirectoryExists(Dir + 'flame/images')); b := Loaded(Dir + 'flame/x.flame', 'img'); AssertTrue(b.UsesPictures);
    // salvata anche accanto a un altro frattale: il percorso assoluto resta quello dell'originale
    SetSave(a, 1); AssertTrue(MainForm.SaveXMLFlame(a, 'img', Dir + 'flame/y.flame')); AssertTrue(FileExists(Dir + 'flame/images/a.png')); DeleteFile(Dir + 'flame/images/a.png'); SetSave(a, 2);
    AssertTrue(MainForm.SaveXMLFlame(a, 'img', Dir + 'flame/x.flame')); AssertTrue(Pos('"' + ExpandFileName(Dir + 'foto/a.png') + '"', ReadText(Dir + 'flame/x.flame')) > 0);
    // il file e' cambiato dopo averlo scelto: quella che si vede si salva accanto
    WriteSample(Dir + 'foto/a.png', 60, 20); AssertTrue(MainForm.SaveXMLFlame(a, 'img', Dir + 'flame/x.flame')); AssertTrue(FileExists(Dir + 'flame/images/a.png')); FreeAndNil(b); b := Loaded(Dir + 'flame/x.flame', 'img'); AssertEquals(NumberOf(a), NumberOf(b));
  finally a.Free; b.Free; end;
end;

procedure TTestImages.SameNameOtherImage;
var a, b, c: TControlPoint;
begin
  ForceDirectories(Dir + 'uno'); ForceDirectories(Dir + 'due'); ForceDirectories(Dir + 'f'); WriteSample(Dir + 'uno/a.png', 41, 20); WriteSample(Dir + 'due/a.png', 43, 20); c := nil;
  a := ParseFlame(Flame('pre_dc_image="1" pre_dc_image_save="1" pre_dc_image_file="uno/a.png"', '', 'uno')); b := ParseFlame(Flame('pre_dc_image="1" pre_dc_image_save="1" pre_dc_image_file="due/a.png"', '', 'due'));
  try MainForm.SaveXMLFlame(a, 'uno', Dir + 'f/x.flame'); MainForm.SaveXMLFlame(b, 'due', Dir + 'f/x.flame'); AssertTrue(FileExists(Dir + 'f/images/a.png')); AssertTrue(FileExists(Dir + 'f/images/a-' + Copy(PictureOf(NumberOf(b)).Id, 1, 8) + '.png'));
    c := Loaded(Dir + 'f/x.flame', 'uno'); AssertEquals(NumberOf(a), NumberOf(c)); FreeAndNil(c); c := Loaded(Dir + 'f/x.flame', 'due'); AssertEquals(NumberOf(b), NumberOf(c));
  finally a.Free; b.Free; c.Free; end;
end;

procedure TTestImages.StrangeNames;
var a, b: TControlPoint; s, n: string; m: Integer;
begin
  n := {$ifdef MSWINDOWS}'a & b''c;.png'{$else}'a & b''"<c> #1.png'{$endif}; WriteSample(Dir + n, 45, 21); b := nil;
  a := ParseFlame(Flame('pre_dc_image="1" pre_dc_image_file="' + XMLText(n) + '"')); AssertTrue('numero', NumberOf(a) > 0); AssertEquals('nome', n, PictureName(NumberOf(a))); AssertEquals('', a.PictureProblems);
  try for m := 0 to 2 do begin SetSave(a, m); MainForm.SaveXMLFlame(a, 'img', Dir + IntToStr(m) + '.flame'); s := ReadText(Dir + IntToStr(m) + '.flame'); b := Loaded(Dir + IntToStr(m) + '.flame', 'img'); AssertEquals(IntToStr(m), NumberOf(a), NumberOf(b)); AssertEquals(IntToStr(m), '', b.PictureProblems); AssertEquals(a.NumXForms, b.NumXForms); FreeAndNil(b); end; finally a.Free; end;
end;

procedure TTestImages.DamagedInside;
var a, b: TControlPoint; s: string; i: Integer;
begin
  WriteSample(Dir + 'a.png', 47, 20); a := ParseFlame(Flame('pre_dc_image="1" pre_dc_image_file="a.png"')); s := MainForm.RetrieveXML(a);
  // un'altra immagine con il nome di questa, e una mai vista con un carattere cambiato: mancano, non ne mostrano un'altra
  s := StringReplace(s, PictureOf(NumberOf(a)).Id, '00112233aabbccdd', [rfReplaceAll]); b := ParseFlame(s);
  try AssertFalse(b.UsesPictures); AssertTrue(Pos('a.png', b.PictureProblems) > 0); i := Pos('<image', s); FreeAndNil(b); b := ParseFlame(Copy(s, 1, i - 1) + '<image id="0011" name="x" data="!!"/>' + Copy(s, Pos('<color', s), MaxInt)); AssertFalse(b.UsesPictures); finally a.Free; b.Free; end;
end;

procedure TTestImages.MissingStaysWritten;
var a, b: TControlPoint; s: string;
begin
  a := ParseFlame(Flame('pre_dc_image="1" pre_dc_image_save="1" pre_dc_image_file="via/foto &amp; altro.png"')); b := nil;
  try AssertFalse(a.UsesPictures); AssertTrue(Pos('foto & altro.png', a.PictureProblems) > 0); MainForm.SaveXMLFlame(a, 'img', Dir + 'x.flame'); s := ReadText(Dir + 'x.flame'); AssertTrue(Copy(s, 400, 500), Pos('pre_dc_image_file="via/foto &amp; altro.png"', s) > 0); AssertEquals(0, Pos('<image', s));
    // se poi c'e', si vede
    ForceDirectories(Dir + 'via'); WriteSample(Dir + 'via/foto & altro.png', 48, 20); b := Loaded(Dir + 'x.flame', 'img'); AssertTrue(b.UsesPictures);
  finally a.Free; b.Free; end;
end;

procedure TTestImages.ForbiddenPaths;
var s: string; a: TControlPoint;
begin
  for s in TStringArray.Create('http://esempio.it/a.png', 'file:///etc/passwd', '\\server\cartella\a.png', '//server/cartella/a.png', '/dev/zero', '/dev/tty', '.', '..', '*.png', 'CON') do begin a := ParseFlame(Flame('pre_dc_image="1" pre_dc_image_file="' + s + '"')); try AssertFalse(s, a.UsesPictures); AssertTrue(s, a.PictureProblems <> ''); finally a.Free; end; end;
end;

procedure TTestImages.CopiesAndUndo;
var a, b: TControlPoint; sl: TStringList; n: Integer; v: Double;
begin
  WriteSample(Dir + 'a.png'); a := ParseFlame(Flame('pre_dc_image="1" pre_dc_image_save="2" pre_dc_image_mode="1" pre_dc_image_angle="30" pre_dc_image_resolution="512" pre_dc_image_file="a.png"')); n := NumberOf(a); AssertTrue(n > 0); sl := TStringList.Create; b := a.Clone;
  try AssertEquals(n, NumberOf(b)); FreeAndNil(b); b := TControlPoint.Create; b.Copy(a); AssertEquals(n, NumberOf(b)); a.SaveToStringlist(sl); FreeAndNil(b); b := TControlPoint.Create; b.ParseStringList(sl); AssertEquals('annulla', n, NumberOf(b)); AssertTrue(b.UsesPictures);
    v := 0; b.xform[0].GetVariable('pre_dc_image_angle', v); AssertEquals(30, v, 0); b.xform[0].GetVariable('pre_dc_image_resolution', v); AssertEquals(512, v, 0);
    b.xform[0].ResetVariable('pre_dc_image_resolution'); b.xform[0].GetVariable('pre_dc_image_resolution', v); AssertEquals(SVG_SIDE_DEFAULT, v, 0); v := 99; b.xform[0].SetVariable('pre_dc_image_mode', v); AssertEquals(1, v, 0); b.xform[0].ResetVariable(PICTURE_FILE); AssertFalse(b.UsesPictures);
  finally sl.Free; a.Free; b.Free; end;
end;

procedure TTestImages.NeverByChance;
var i, v: Integer; cp: TControlPoint;
begin
  v := GetVariationIndex(PICTURE_VARIATION); AssertTrue(v >= 0); AssertFalse(Variations[v]); AssertFalse(GetRegisteredVariation(v - NRLOCVAR).CanRandomize); cp := TControlPoint.Create;
  try for i := 1 to 200 do begin cp.Clear; cp.RandomCP(2, 5, False); AssertEquals(0, cp.xform[0].GetVariation(v), 0); end; AssertFalse(cp.xform[0].RandomizeVariables(v)); finally cp.Free; end;
  for i in GroupedVariations do AssertTrue('fuori dalle mutazioni e dalle opzioni', i <> v); AssertTrue('non nel menu', MainForm.VarMenus[v] = nil);
end;

// fra due frattali l'immagine e' una o l'altra, mai una terza che sta in mezzo ai numeri
procedure TTestImages.MixedFlames;
var a, b, c, e: TControlPoint; k, n: Integer;
begin
  WriteSample(Dir + 'a.png', 51, 20); WriteSample(Dir + 'b.png', 52, 20); WriteSample(Dir + 'c.png', 53, 20); a := ParseFlame(Flame('pre_dc_image="1" pre_dc_image_file="a.png"')); e := ParseFlame(Flame('pre_dc_image="1" pre_dc_image_file="b.png"')); b := ParseFlame(Flame('pre_dc_image="1" pre_dc_image_file="c.png"')); c := TControlPoint.Create;
  a.time := 0; b.time := 1;
  try for k := 0 to 10 do begin c.InterpolateX(a, b, k / 10); n := NumberOf(c); AssertTrue(IntToStr(k), (n = NumberOf(a)) or (n = NumberOf(b))); end; AssertEquals(NumberOf(b), n); c.InterpolateX(a, b, 0); AssertEquals(NumberOf(a), NumberOf(c)); finally a.Free; b.Free; c.Free; e.Free; end;
end;

function Difference(a, b: TScanBuffer): Double; var y, x: Integer; begin Result := 0; for y := 0 to a.Height - 1 do for x := 0 to 3 * a.Width - 1 do Result := Result + Abs(PByte(a[y])[x] - PByte(b[y])[x]); Result := Result / (3 * a.Width * a.Height); end;

procedure TTestImages.ThreadsDoTheSame;
var cp: TControlPoint; a, b: TScanBuffer; k: Integer;
begin
  WriteSample(Dir + 'a.png'); WriteText(Dir + 'a.svg', Format(SVG, ['']));
  for k := 0 to 1 do begin cp := ParseFlame(Flame('pre_dc_image="1" pre_dc_image_file="a.' + BoolToStr(k = 0, 'png', 'svg') + '"', '<xform weight="0.5" color="1" linear="1" coefs="0.5 0 0 0.5 0.3 0.2"/>'#10)); cp.sample_density := 1000; a := Rendered(cp, 1); b := Rendered(cp, 4); try AssertTrue(FloatToStr(Difference(a, b)), Difference(a, b) < 2); finally a.Free; b.Free; cp.Free; end; end;
end;

procedure TTestImages.InTheRaw;
var cp, q: TControlPoint; r: TBaseRenderer; p: TPartialRender; half: THalfRender; a, b: TScanBuffer; f: string;
begin
  WriteSample(Dir + 'a.png', 54, 22); cp := ParseFlame(Flame('pre_dc_image="1" pre_dc_image_save="1" pre_dc_image_file="a.png"')); f := Dir + 'x.aporender'; r := NewRenderer(cp, 2, 0); q := nil; b := nil;
  try r.FlameText := MainForm.RetrieveXML(cp); DescribeHalf(cp, f, False, r.Extra); r.RawFile := f; r.SaveRaw := True; r.Render; a := Picture(r); DeleteFile(Dir + 'a.png'); AssertTrue('dentro il RAW', Pos('<image id="', ReadText(f)) > 0);
    p := TPartialRender.Create(f); q := FlameOfHalf(p, half); AssertEquals(NumberOf(cp), NumberOf(q)); r.Free; r := NewRenderer(q); r.ResumeFrom(p); r.AsItIs := True; r.Render; b := Picture(r); AssertEquals(0, Difference(a, b), 0);
  finally a.Free; b.Free; r.Free; cp.Free; q.Free; end;
end;

// senza immagini non cambia nulla: ne' il motore ne' i file
procedure TTestImages.OldFlamesAsBefore;
var cp: TControlPoint; fine: Boolean; p: TPointsArray; s: string;
begin
  AssertEquals('il C legge gli stessi punti', 48, SizeOf(TCPpoint)); cp := ParseFlame(Flame('')); fine := FineTexturesOn; FineTexturesOn := True;
  try AssertFalse(cp.UsesPictures); Points(cp, p); AssertFalse(cp.WithPictures); s := MainForm.RetrieveXML(cp); AssertEquals(0, Pos('image', s)); if FineTexturesWork then AssertTrue('motore veloce', cp.ManyPoints <> nil); finally FineTexturesOn := fine; cp.Free; end;
end;

procedure TTestImages.UnderLinear;
var g: TGroupedVariations; i: Integer; byName: Boolean; seen: array of Boolean;
begin
  for byName := False to True do begin g := EditorVariations(byName); AssertEquals('linear', VarNames(g[0])); AssertEquals(PICTURE_VARIATION, VarNames(g[1])); AssertTrue('poi i gruppi', g[2] < 0); seen := nil; SetLength(seen, NrVar); for i in g do if i >= 0 then begin AssertFalse(VarNames(i), seen[i]); seen[i] := True; end; for i := 0 to NrVar - 1 do AssertTrue(VarNames(i), seen[i]); end;
end;

procedure TTestImagesEditor.ChosenInTheEditor;
const Params: array[0..7] of string = ('file', 'save', 'mode', 'colors', 'x', 'y', 'angle', 'resolution');
var old: TControlPoint; d: string; r, k: Integer; rect_: TRect; undo: Integer;
  function RowOf(const n: string): Integer; begin for Result := 1 to EditForm.vleVariables.RowCount - 1 do if EditForm.vleVariables.Keys[Result] = n then exit; Result := -1; end;
begin
  old := MainCp.Clone; d := IncludeTrailingPathDelimiter(GetTempDir) + 'scelta.png'; WriteSample(d); EditForm.Show; EditForm.PageControl.ActivePage := EditForm.TabSheet4; Pump(200);
  try
    EditForm.SelectedTriangle := 0; undo := MainForm.UndoIndex; EditForm.UsePicture(d); Pump(300); AssertEquals('si puo'' annullare', undo + 1, MainForm.UndoIndex); AssertEquals('accesa', 1, MainCp.xform[0].GetVariation(GetVariationIndex(PICTURE_VARIATION)), 0); AssertTrue(MainCp.UsesPictures);
    r := RowOf(PICTURE_FILE); AssertEquals('scelta.png', EditForm.vleVariables.Cells[1, r]); AssertTrue('in parole', StrToFloatDef(EditForm.vleVariables.Cells[1, RowOf('pre_dc_image_save')], -1) = -1); AssertEquals('un numero', '2048', EditForm.vleVariables.Cells[1, RowOf('pre_dc_image_resolution')]); for k := 0 to High(Params) do begin r := RowOf('pre_dc_image_' + Params[k]); AssertTrue(Params[k], r > 0); rect_ := EditForm.vleVariables.CellRect(0, r); EditForm.vleVariables.Hint := ''; EditForm.VEVarsMouseMove(EditForm.vleVariables, [], rect_.Left + 9, rect_.Top + 5); AssertTrue('che cos''e'' ' + Params[k], Length(EditForm.vleVariables.Hint) > 30); AssertEquals('testo mancante', 0, Pos('editor-', EditForm.vleVariables.Hint)); end;
    Photograph(EditForm, '-immagine');
    // trascinare il nome di una scelta non fa nulla; di un numero si'', come per le altre
    rect_ := EditForm.vleVariables.CellRect(0, RowOf(PICTURE_FILE)); EditForm.VEVarsMouseDown(EditForm.vleVariables, mbLeft, [], rect_.Left + 9, rect_.Top + 5); EditForm.VEVarsMouseMove(EditForm.vleVariables, [ssLeft], rect_.Left + 60, rect_.Top + 5); EditForm.VEVarsMouseUp(EditForm.vleVariables, mbLeft, [], rect_.Left + 60, rect_.Top + 5); AssertTrue(MainCp.UsesPictures);
    r := RowOf(PICTURE_FILE);
    // uscire dalla casella non la cambia
    EditForm.vleVariables.Row := r; EditForm.vleVariablesExit(nil); AssertEquals('scelta.png', EditForm.vleVariables.Cells[1, r]); AssertTrue(MainCp.UsesPictures);
    MainForm.mnuUndo.Click; Pump(200); AssertFalse('annullata', MainCp.UsesPictures); MainForm.mnuRedo.Click; Pump(200); AssertTrue('rifatta', MainCp.UsesPictures);
  finally MainCp.Copy(old); old.Free; EditForm.UpdateDisplay; EditForm.PageControl.ActivePage := EditForm.tabVariations; EditForm.Close; DeleteFile(d); end;
end;

initialization
  RegisterTest('Immagini', TTestImages.Suite);
end.
