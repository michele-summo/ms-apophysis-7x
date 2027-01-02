{
  The images of pre_dc_image: reading them, keeping them while the program is open, writing them with a flame.

  Each image has a number, which is the value of the parameter "pre_dc_image_file": copies of a flame, undo and
  calculations carry only that. The same bytes are kept only once. An image is never forgotten before the program ends,
  since an undo may need it again.

  In a flame the parameter is written as
    #0123456789abcdef   the image is inside the flame, in an element <image id="0123456789abcdef" name="..." data="..."/>
    folder/photo.png    from the folder of the flame
    /home/me/photo.png  or C:\photo.png

  PNG, JPEG, BMP and TIFF are read by Free Pascal; GIF here, since its reader refuses good files and writes outside the
  memory with bad ones; WebP by libwebp, see ImageFormats; SVG by the library next to
  the program made by linux/svg.sh. An image cannot make the program read other files.

  This program is free software; you can redistribute it and/or modify it under the terms of the
  GNU General Public License as published by the Free Software Foundation; either version 2 of the
  License, or (at your option) any later version.
}
unit FlameImages;

{$mode delphi}{$H+}

interface

uses
  SysUtils, Classes, SyncObjs, FastRandom;

const
  PICTURE_FILE_MAX = 64 * 1024 * 1024;       // bytes
  PICTURE_PIXELS_MAX = 64 * 1024 * 1024;
  SVG_SIDE_MIN = 16;
  SVG_SIDE_MAX = 8192;
  SVG_SIDE_DEFAULT = 2048;

  // where an image is kept: the values of "pre_dc_image_save"
  PICTURE_INSIDE = 0;
  PICTURE_RELATIVE = 1;
  PICTURE_ABSOLUTE = 2;

type
  EPicture = class(Exception);

  TPictureColor = record
    r, g, b: single;       // 0 to 1
  end;

  // the pixels, and how to choose one of them as often as it is opaque
  TRaster = class(TInterfacedObject)
  private
    FPixels: array of cardinal;        // the bytes are red, green, blue, opacity
    FColumns: integer;                 // of tiles
    FTiles: array of integer;          // those where something can be seen
    FShare: array of single;           // alias method: this tile, otherwise the other one
    FOther: array of integer;
    FMost: array of byte;              // the most opaque pixel of the tile
    procedure PrepareTiles;
  public
    Width, Height: integer;
    constructor Create(w, h: integer);
    procedure Ready;                   // all the pixels are there
    function Row(y: integer): PCardinal;
    function Empty: boolean;           // nothing can be seen
    function Opacity(x, y: integer): integer; inline;
    // a place in the pixels that can be seen, in pixels. Never in one that is completely transparent
    procedure Pick(var chance: TRandomState; out x, y: double);
    // the colour there, between those of the pixels around
    function Color(x, y: double): TPictureColor;
  end;

  TPictureKind = (pkUnknown, pkPNG, pkJPEG, pkGIF, pkBMP, pkTIFF, pkWebP, pkSVG);

  TPicture = class
  private
    FRaster: TRaster;
    FKeep: IInterface;                 // FRaster
    FSide: integer;
    FTime: TDateTime;                  // of the file, when it was read
    FSize: int64;
    FProblem: string;
  public
    Id, Name: string;
    FileName: string;                  // complete; empty if it came inside a flame
    Written: string;                   // as the flame says, for one that is not there
    Kind: TPictureKind;
    Bytes: TBytes;                     // as in the file; none if it is not there
    function Missing: boolean;
  end;

// a file chosen by the user; raises EPicture if it is not an image
function PictureFromFile(const fileName: string): integer;
// what a flame says; an image that is not there has a number too. Empty: 0
function PictureFromFlame(const written: string): integer;
// an element <image>
procedure TakePicture(const id, name, data: string);
function PictureOf(number: integer): TPicture;        // nil if there is none
function PictureName(number: integer): string;
// the pixels of an image, for an SVG with the longest side as long as asked; nil if they cannot be had.
// "keep" holds them until it is cleared, also if others ask for another size
function RasterOf(number, side: integer; out keep: IInterface): TRaster;
function PictureProblem(number: integer): string;     // why it cannot be drawn, for the user; empty if it can

// Writing a flame: between the two, PictureText gives the parameter and the images that go inside it are collected
procedure StartPictures(const folder: string; allInside: boolean = false);   // no folder: not in a file
function PictureText(number, save: integer): string;
function EndPictures: string;                         // the elements <image>, each with its end of line

// the folder of the flame that is being read: empty if it does not come from a file
var
  PictureFolder: string = '';

function SVGAvailable: boolean;
function SVGLibraryName: string;
function XMLText(const s: string): string;            // for an attribute

implementation

uses
  {$ifdef UNIX}BaseUnix,{$endif}
  Math, dynlibs, FPImage, FPReadPNG, FPReadJPEG, FPReadBMP, FPReadTIFF, ImageFormats, Translation;

const
  TILE = 8;
  IMAGES_FOLDER = 'images';

type
  // what Free Pascal reads goes directly into the raster: its own image takes twice the memory
  TRasterImage = class(TFPCustomImage)
  protected
    procedure SetInternalColor(x, y: integer; const Value: TFPColor); override;
    function GetInternalColor(x, y: integer): TFPColor; override;
    procedure SetInternalPixel(x, y: integer; Value: integer); override;
    function GetInternalPixel(x, y: integer): integer; override;
  public
    Raster: TRaster;
    destructor Destroy; override;
    procedure SetSize(AWidth, AHeight: integer); override;
  end;

  TSVGSize = function(data: pointer; size: PtrUInt; out width, height: double): integer; cdecl;
  TSVGDraw = function(data: pointer; size: PtrUInt; width, height: integer; pixels: pointer): integer; cdecl;

var
  Lock: TCriticalSection;
  List: array of TPicture;
  // the number of an image is this + its place: another one each time the program starts. In an undo saved as a file the
  // numbers of then mean nothing, instead of another image
  First: integer;
  SVGLib: TLibHandle = NilHandle;
  SVGSize: TSVGSize;
  SVGDraw: TSVGDraw;
  // while a flame is written
  Folder: string;
  Inside: boolean;
  Elements: TStringList;               // the numbers of the images inside it
  Parts: array[0..255] of single;      // of 1

{ Small things }

function XMLText(const s: string): string;
begin
  Result := StringReplace(s, '&', '&amp;', [rfReplaceAll]);
  Result := StringReplace(Result, '<', '&lt;', [rfReplaceAll]);
  Result := StringReplace(Result, '>', '&gt;', [rfReplaceAll]);
  Result := StringReplace(Result, '"', '&quot;', [rfReplaceAll]);
end;

{$push}{$Q-}{$R-}
// FNV-1a
function HashOf(const data: TBytes): string;
var
  h: uint64;
  p, last: PByte;
begin
  h := uint64($CBF29CE484222325);
  if Length(data) > 0 then begin
    p := @data[0];
    last := p + Length(data);
    while p < last do begin
      h := (h xor p^) * uint64($100000001B3);
      inc(p);
    end;
  end;
  Result := LowerCase(IntToHex(int64(h), 16));
end;
{$pop}

const
  Digits: array[0..63] of AnsiChar = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/';

function ToBase64(const data: TBytes): string;
var
  i, n: integer;
  v: cardinal;
  p: PAnsiChar;
begin
  n := Length(data);
  SetLength(Result, (n + 2) div 3 * 4);
  if n = 0 then exit;
  p := PAnsiChar(Result);
  i := 0;
  while i < n do begin
    v := data[i] shl 16;
    if i + 1 < n then v := v or data[i + 1] shl 8;
    if i + 2 < n then v := v or data[i + 2];
    p[0] := Digits[v shr 18];
    p[1] := Digits[v shr 12 and 63];
    if i + 1 < n then p[2] := Digits[v shr 6 and 63] else p[2] := '=';
    if i + 2 < n then p[3] := Digits[v and 63] else p[3] := '=';
    inc(p, 4);
    inc(i, 3);
  end;
end;

// spaces and ends of line are left out; nothing if there is something else that does not belong there
function FromBase64(const s: string): TBytes;
var
  values: array[AnsiChar] of integer;
  c: AnsiChar;
  i, n, bits: integer;
  v: cardinal;
begin
  for c := #0 to #255 do values[c] := -1;
  for i := 0 to 63 do values[Digits[i]] := i;
  SetLength(Result, Length(s) div 4 * 3 + 3);
  n := 0;
  bits := 0;
  v := 0;
  for i := 1 to Length(s) do begin
    c := s[i];
    if c in [' ', #9, #10, #13] then continue;
    if c = '=' then break;
    if values[c] < 0 then exit(nil);
    v := (v shl 6 or cardinal(values[c])) and $FFFFFF;
    inc(bits, 6);
    if bits >= 8 then begin
      dec(bits, 8);
      Result[n] := v shr bits and $FF;
      inc(n);
    end;
  end;
  SetLength(Result, n);
end;

{ TRaster }

constructor TRaster.Create(w, h: integer);
begin
  if (w < 1) or (h < 1) then raise EPicture.Create(TextByKey('picture-damaged'));
  if int64(w) * h > PICTURE_PIXELS_MAX then raise EPicture.CreateFmt(TextByKey('picture-toobig'), [PICTURE_PIXELS_MAX div (1024 * 1024), PICTURE_FILE_MAX div (1024 * 1024)]);
  Width := w;
  Height := h;
  SetLength(FPixels, w * h);
end;

function TRaster.Row(y: integer): PCardinal;
begin
  Result := @FPixels[y * Width];
end;

function TRaster.Opacity(x, y: integer): integer;
begin
  Result := PByte(@FPixels[y * Width + x])[3];
end;

procedure TRaster.Ready;
begin
  PrepareTiles;
end;

function TRaster.Empty: boolean;
begin
  Result := Length(FTiles) = 0;
end;

// The image in tiles of 8 x 8 pixels: one is chosen as often as the sum of its opacities, then a pixel in it. Little
// memory, and the tiles where nothing can be seen are not in the list
procedure TRaster.PrepareTiles;
var
  tx, ty, x, y, n, i, sum, most, few, many: integer;
  total: double;
  sums: array of single;
  small, large: array of integer;
begin
  FColumns := (Width + TILE - 1) div TILE;
  n := FColumns * ((Height + TILE - 1) div TILE);
  SetLength(FTiles, n);
  SetLength(FMost, n);
  SetLength(sums, n);
  n := 0;
  total := 0;
  for ty := 0 to (Height - 1) div TILE do
    for tx := 0 to FColumns - 1 do begin
      sum := 0;
      most := 0;
      for y := ty * TILE to Min(ty * TILE + TILE, Height) - 1 do
        for x := tx * TILE to Min(tx * TILE + TILE, Width) - 1 do begin
          i := Opacity(x, y);
          inc(sum, i);
          if i > most then most := i;
        end;
      if most = 0 then continue;
      FTiles[n] := ty * FColumns + tx;
      FMost[n] := most;
      sums[n] := sum;
      total := total + sum;
      inc(n);
    end;
  SetLength(FTiles, n);
  SetLength(FMost, n);
  SetLength(FShare, n);
  SetLength(FOther, n);
  if n = 0 then exit;
  SetLength(small, n);
  SetLength(large, n);
  few := 0;
  many := 0;
  for i := 0 to n - 1 do begin
    FShare[i] := sums[i] * n / total;
    FOther[i] := i;
    if FShare[i] < 1 then begin small[few] := i; inc(few); end
    else begin large[many] := i; inc(many); end;
  end;
  while (few > 0) and (many > 0) do begin
    dec(few);
    i := small[few];
    x := large[many - 1];
    FOther[i] := x;
    FShare[x] := FShare[x] - (1 - FShare[i]);
    if FShare[x] < 1 then begin
      dec(many);
      small[few] := x;
      inc(few);
    end;
  end;
  // what is left is 1, but for the rounding
  for i := 0 to few - 1 do FShare[small[i]] := 1;
  for i := 0 to many - 1 do FShare[large[i]] := 1;
end;

procedure TRaster.Pick(var chance: TRandomState; out x, y: double);
var
  i, left, top, most, px, py: integer;
begin
  i := chance.Below(Length(FTiles));
  if chance.Real >= FShare[i] then i := FOther[i];
  top := FTiles[i] div FColumns;
  left := (FTiles[i] - top * FColumns) * TILE;
  top := top * TILE;
  most := FMost[i];
  // as many as 64 at worst, for the tiles that are chosen least
  repeat
    x := left + chance.Real * TILE;
    y := top + chance.Real * TILE;
    px := Trunc(x);
    py := Trunc(y);
    if (px < Width) and (py < Height) then i := Opacity(px, py) else i := 0;
  until (i = most) or ((i > 0) and (chance.Real * most < i));
end;

function TRaster.Color(x, y: double): TPictureColor;
var
  x0, y0, x1, y1, i: integer;
  fx, fy, sum, r, g, b: double;
  c: array[0..3] of cardinal;
  w: array[0..3] of double;
begin
  // x and y are at least 0: the pixels whose middles are around it
  x := x + 0.5;
  y := y + 0.5;
  x1 := Trunc(x);
  y1 := Trunc(y);
  fx := x - x1;
  fy := y - y1;
  x0 := x1 - 1;
  y0 := y1 - 1;
  if x0 < 0 then x0 := 0;
  if y0 < 0 then y0 := 0;
  if x1 >= Width then x1 := Width - 1;
  if y1 >= Height then y1 := Height - 1;
  c[0] := FPixels[y0 * Width + x0];
  c[1] := FPixels[y0 * Width + x1];
  c[2] := FPixels[y1 * Width + x0];
  c[3] := FPixels[y1 * Width + x1];
  if (c[0] = c[1]) and (c[0] = c[2]) and (c[0] = c[3]) then begin
    Result.r := Parts[c[0] and $FF];
    Result.g := Parts[c[0] shr 8 and $FF];
    Result.b := Parts[c[0] shr 16 and $FF];
    exit;
  end;
  // the colour of what cannot be seen does not count
  w[0] := (1 - fx) * (1 - fy) * (c[0] shr 24);
  w[1] := fx * (1 - fy) * (c[1] shr 24);
  w[2] := (1 - fx) * fy * (c[2] shr 24);
  w[3] := fx * fy * (c[3] shr 24);
  r := 0;
  g := 0;
  b := 0;
  for i := 0 to 3 do begin
    r := r + w[i] * (c[i] and $FF);
    g := g + w[i] * (c[i] shr 8 and $FF);
    b := b + w[i] * (c[i] shr 16 and $FF);
  end;
  sum := w[0] + w[1] + w[2] + w[3];
  if sum > 0 then sum := 1 / (sum * 255);
  Result.r := r * sum;
  Result.g := g * sum;
  Result.b := b * sum;
end;

{ TRasterImage }

destructor TRasterImage.Destroy;
begin
  Raster.Free;
  inherited;
end;

procedure TRasterImage.SetSize(AWidth, AHeight: integer);
begin
  if (AWidth > 0) and (AHeight > 0) then begin
    FreeAndNil(Raster);
    Raster := TRaster.Create(AWidth, AHeight);       // or it says that it is too large, before reading it
  end;
  inherited SetSize(AWidth, AHeight);
end;

procedure TRasterImage.SetInternalColor(x, y: integer; const Value: TFPColor);
begin
  PCardinal(Raster.Row(y))[x] := cardinal(Value.Red shr 8) or cardinal(Value.Green shr 8) shl 8 or
    cardinal(Value.Blue shr 8) shl 16 or cardinal(Value.Alpha shr 8) shl 24;
end;

function TRasterImage.GetInternalColor(x, y: integer): TFPColor;
var
  v: cardinal;
begin
  v := PCardinal(Raster.Row(y))[x];
  Result := FPColor((v and $FF) * 257, (v shr 8 and $FF) * 257, (v shr 16 and $FF) * 257, (v shr 24) * 257);
end;

procedure TRasterImage.SetInternalPixel(x, y: integer; Value: integer);
begin
  SetInternalColor(x, y, Palette.Color[Value]);
end;

function TRasterImage.GetInternalPixel(x, y: integer): integer;
begin
  Result := Palette.IndexOf(GetInternalColor(x, y));
end;

{ Reading }

function SVGLibraryName: string;
begin
  {$ifdef MSWINDOWS}Result := 'apophysis-svg.dll'{$else}Result := 'libapophysis-svg.so'{$endif};
end;

// only the one that comes with the program: no other one is called so
function SVGAvailable: boolean;
var
  path: string;
begin
  if SVGLib = NilHandle then begin
    path := ExtractFilePath(ParamStr(0));
    SVGLib := LoadLibrary(path + SVGLibraryName);
    {$ifndef MSWINDOWS}
    if SVGLib = NilHandle then SVGLib := LoadLibrary(path + 'lib/' + SVGLibraryName);
    {$endif}
    if SVGLib <> NilHandle then begin
      SVGSize := TSVGSize(GetProcAddress(SVGLib, 'apo_svg_size'));
      SVGDraw := TSVGDraw(GetProcAddress(SVGLib, 'apo_svg_draw'));
    end;
  end;
  Result := (SVGLib <> NilHandle) and Assigned(SVGSize) and Assigned(SVGDraw);
end;

// by what is in it: the name may be wrong
function KindOf(const data: TBytes): TPictureKind;
var
  start: string;

  function Has(const s: string; at: integer = 0): boolean;
  begin
    Result := Copy(start, at + 1, Length(s)) = s;
  end;

begin
  SetString(start, PAnsiChar(data), Min(Length(data), 4096));
  if Has(#$89'PNG'#13#10) then Result := pkPNG
  else if Has(#$FF#$D8#$FF) then Result := pkJPEG
  else if Has('GIF87a') or Has('GIF89a') then Result := pkGIF
  else if Has('RIFF') and Has('WEBP', 8) then Result := pkWebP
  else if Has('II*'#0) or Has('MM'#0'*') then Result := pkTIFF
  else if Has('BM') then Result := pkBMP
  else if Pos('<svg', start) > 0 then Result := pkSVG
  else Result := pkUnknown;
end;

// how the camera was held, 1 to 8: written in the JPEG
function JPEGOrientation(const d: TBytes): integer;
var
  p, size, tiff, i, n, entry: integer;
  intel: boolean;

  function Word_(at: integer): integer;
  begin
    if at + 1 > High(d) then exit(0);
    if intel then Result := d[at] or d[at + 1] shl 8 else Result := d[at] shl 8 or d[at + 1];
  end;

  function Long_(at: integer): integer;
  begin
    if intel then Result := Word_(at) or (Word_(at + 2) and $7FFF) shl 16 else Result := (Word_(at) and $7FFF) shl 16 or Word_(at + 2);
  end;

begin
  Result := 1;
  p := 2;
  while p + 10 < Length(d) do begin
    if d[p] <> $FF then exit;
    intel := false;
    size := Word_(p + 2);
    if (d[p + 1] = $DA) or (size < 2) then exit;
    if (d[p + 1] = $E1) and (d[p + 4] = Ord('E')) and (d[p + 5] = Ord('x')) and (d[p + 6] = Ord('i')) and (d[p + 7] = Ord('f')) then begin
      tiff := p + 10;
      if tiff + 8 > High(d) then exit;
      intel := d[tiff] = Ord('I');
      entry := Long_(tiff + 4);
      if (entry < 8) or (entry > size) then exit;
      entry := tiff + entry;
      n := Word_(entry);
      for i := 0 to n - 1 do
        if Word_(entry + 2 + i * 12) = $0112 then begin
          Result := Word_(entry + 10 + i * 12);
          if (Result < 1) or (Result > 8) then Result := 1;
          exit;
        end;
      exit;
    end;
    p := p + 2 + size;
  end;
end;

// the raster as it was seen; frees the old one if it is another
function Turned(old: TRaster; orientation: integer): TRaster;
var
  x, y, w, h: integer;
  from: PCardinal;
begin
  if orientation = 1 then exit(old);
  w := old.Width;
  h := old.Height;
  if orientation >= 5 then Result := TRaster.Create(h, w) else Result := TRaster.Create(w, h);
  for y := 0 to h - 1 do begin
    from := old.Row(y);
    for x := 0 to w - 1 do
      case orientation of
        2: PCardinal(Result.Row(y))[w - 1 - x] := from[x];
        3: PCardinal(Result.Row(h - 1 - y))[w - 1 - x] := from[x];
        4: PCardinal(Result.Row(h - 1 - y))[x] := from[x];
        5: PCardinal(Result.Row(x))[y] := from[x];
        6: PCardinal(Result.Row(x))[h - 1 - y] := from[x];
        7: PCardinal(Result.Row(w - 1 - x))[h - 1 - y] := from[x];
        8: PCardinal(Result.Row(w - 1 - x))[y] := from[x];
      end;
  end;
  old.Free;
end;

function ReadWithPascal(const data: TBytes; kind: TPictureKind): TRaster;
var
  image: TRasterImage;
  reader: TFPCustomImageReader;
  stream: TBytesStream;
begin
  case kind of
    pkPNG: reader := TFPReaderPNG.Create;
    pkJPEG: reader := TFPReaderJPEG.Create;
    pkTIFF: reader := TFPReaderTIFF.Create;
    else reader := TFPReaderBMP.Create;
  end;
  stream := TBytesStream.Create(data);
  image := TRasterImage.Create(0, 0);
  try
    image.LoadFromStream(stream, reader);
    Result := image.Raster;
    image.Raster := nil;
  finally
    image.Free;
    stream.Free;
    reader.Free;
  end;
end;

// The first picture of a GIF. What it leaves uncovered is transparent, and the colour number that is transparent may be
// one that the palette does not have
function ReadGIF(const d: TBytes): TRaster;
const
  NONE = -1;
  FirstRow: array[0..3] of integer = (0, 4, 2, 1);
  RowStep: array[0..3] of integer = (8, 8, 4, 2);
var
  p, transparent, left, top, w, h, flags: integer;
  colours: array[0..255] of cardinal;
  // the pixels come one after the other
  x, y, pass, still: integer;
  interlaced: boolean;

  procedure Damaged;
  begin
    raise EPicture.Create(TextByKey('picture-damaged'));
  end;

  function NextByte: integer;
  begin
    if p > High(d) then Damaged;
    Result := d[p];
    inc(p);
  end;

  function NextWord: integer;
  begin
    Result := NextByte;
    Result := Result or NextByte shl 8;
  end;

  procedure ReadColours(n: integer);
  var
    i, v: integer;
  begin
    for i := 0 to 255 do colours[i] := $FF000000;
    for i := 0 to n - 1 do begin
      v := NextByte;
      v := v or NextByte shl 8;
      colours[i] := $FF000000 or cardinal(v or NextByte shl 16);
    end;
  end;

  procedure SkipBlocks;
  var
    n: integer;
  begin
    repeat
      n := NextByte;
      inc(p, n);
    until n = 0;
  end;

  procedure PutPixel(number: integer);
  begin
    if still = 0 then exit;
    if number <> transparent then PCardinal(Result.Row(top + y))[left + x] := colours[number];
    dec(still);
    inc(x);
    if x < w then exit;
    x := 0;
    if not interlaced then inc(y)
    else begin
      inc(y, RowStep[pass]);
      while (y >= h) and (pass < 3) do begin
        inc(pass);
        y := FirstRow[pass];
      end;
    end;
  end;

  procedure ReadPicture;
  var
    prefix: array[0..4095] of integer;
    suffix, first: array[0..4095] of byte;
    stack: array[0..4096] of byte;
    start, size, clear, free, old, code, from, n, bits, block: integer;
    buffer: cardinal;
  begin
    start := NextByte;
    if (start < 1) or (start > 8) then Damaged;
    clear := 1 shl start;
    for n := 0 to clear - 1 do begin
      prefix[n] := NONE;
      suffix[n] := n;
      first[n] := n;
    end;
    size := start + 1;
    free := clear + 2;
    old := NONE;
    bits := 0;
    buffer := 0;
    block := 0;
    while still > 0 do begin
      while bits < size do begin
        if block = 0 then begin
          block := NextByte;
          if block = 0 then exit;
        end;
        buffer := buffer or cardinal(NextByte) shl bits;
        inc(bits, 8);
        dec(block);
      end;
      code := buffer and (1 shl size - 1);
      buffer := buffer shr size;
      dec(bits, size);
      if code = clear then begin
        size := start + 1;
        free := clear + 2;
        old := NONE;
        continue;
      end;
      if code = clear + 1 then exit;
      if old = NONE then begin
        if code > clear then Damaged;
        PutPixel(code);
        old := code;
        continue;
      end;
      if code > free then Damaged;
      // one that is being made now: the one before, and its first pixel again
      n := 0;
      from := code;
      if code = free then begin
        stack[0] := first[old];
        n := 1;
        from := old;
      end;
      while from <> NONE do begin
        stack[n] := suffix[from];
        inc(n);
        from := prefix[from];
      end;
      if free < 4096 then begin
        prefix[free] := old;
        first[free] := first[old];
        suffix[free] := stack[n - 1];
        inc(free);
        if (free = 1 shl size) and (size < 12) then inc(size);
      end;
      while n > 0 do begin
        dec(n);
        PutPixel(stack[n]);
      end;
      old := code;
    end;
  end;

begin
  p := 6;
  transparent := NONE;
  w := NextWord;
  h := NextWord;
  flags := NextByte;
  inc(p, 2);
  ReadColours(0);
  if flags and $80 <> 0 then ReadColours(2 shl (flags and 7));
  repeat
    case NextByte of
      $21: begin
        if (NextByte = $F9) and (p + 4 <= High(d)) and (d[p] = 4) then
          if d[p + 1] and 1 <> 0 then transparent := d[p + 4] else transparent := NONE;
        SkipBlocks;
      end;
      $2C: break;
      else Damaged;
    end;
  until false;
  left := NextWord;
  top := NextWord;
  x := NextWord;
  y := NextWord;
  Result := TRaster.Create(Max(w, left + x), Max(h, top + y));
  try
    w := x;
    h := y;
    if (w = 0) or (h = 0) then Damaged;
    flags := NextByte;
    interlaced := flags and $40 <> 0;
    if flags and $80 <> 0 then ReadColours(2 shl (flags and 7));
    x := 0;
    y := 0;
    pass := 0;
    still := w * h;
    ReadPicture;
    if still > 0 then Damaged;
  except
    Result.Free;
    raise;
  end;
end;

function ReadWebP(const data: TBytes): TRaster;
var
  w, h: integer;
begin
  if not WebPCanRead then raise EPicture.CreateFmt(TextByKey('picture-nolibrary'), ['WebP', WebPLibraryName]);
  if not WebPSize(@data[0], Length(data), w, h) then raise EPicture.Create(TextByKey('picture-damaged'));
  Result := TRaster.Create(w, h);
  if not ReadWebPPixels(@data[0], Length(data), Result.Row(0), w, h) then begin
    FreeAndNil(Result);
    raise EPicture.Create(TextByKey('picture-damaged'));
  end;
end;

function ReadSVG(const data: TBytes; side: integer): TRaster;
var
  w, h: double;
  scale: double;
begin
  if not SVGAvailable then raise EPicture.CreateFmt(TextByKey('picture-nolibrary'), ['SVG', SVGLibraryName]);
  w := 0;
  h := 0;
  if (SVGSize(@data[0], Length(data), w, h) = 0) or not (w > 0) or not (h > 0) or not (Max(w, h) < 1e9) then
    raise EPicture.Create(TextByKey('picture-damaged'));
  scale := side / Max(w, h);
  Result := TRaster.Create(Max(1, Round(w * scale)), Max(1, Round(h * scale)));
  if SVGDraw(@data[0], Length(data), Result.Width, Result.Height, Result.Row(0)) = 0 then begin
    FreeAndNil(Result);
    raise EPicture.Create(TextByKey('picture-damaged'));
  end;
end;

// raises EPicture, with what to tell the user
function ReadPixels(const data: TBytes; kind: TPictureKind; side: integer): TRaster;
begin
  try
    case kind of
      pkUnknown: raise EPicture.Create(TextByKey('picture-format'));
      pkWebP: Result := ReadWebP(data);
      pkGIF: Result := ReadGIF(data);
      pkSVG: Result := ReadSVG(data, side);
      else Result := ReadWithPascal(data, kind);
    end;
    if Result = nil then raise EPicture.Create(TextByKey('picture-damaged'));
    if kind = pkJPEG then Result := Turned(Result, JPEGOrientation(data));
    Result.Ready;
  except
    on EPicture do raise;
    on EOutOfMemory do raise;
    on Exception do raise EPicture.Create(TextByKey('picture-damaged'));
  end;
end;

// Only files that are there and end: not a device, nor a folder of the network that a flame made by others could name,
// to which Windows would introduce itself
function GoodFile(const name: string; out size: int64; out time: TDateTime): boolean;
var
  found: TSearchRec;
  {$ifdef UNIX}info: stat;{$endif}
begin
  Result := false;
  if (name = '') or (Pos('://', name) > 0) or (Copy(name, 1, 2) = '\\') or (Copy(name, 1, 2) = '//') then exit;
  {$ifdef UNIX}
  if (fpStat(name, info) <> 0) or not fpS_ISREG(info.st_mode) then exit;
  {$endif}
  if FindFirst(name, faAnyFile, found) <> 0 then exit;
  try
    Result := (found.Attr and faDirectory = 0) and (Pos('*', name) = 0) and (Pos('?', name) = 0);
    size := found.Size;
    time := found.TimeStamp;
  finally
    FindClose(found);
  end;
end;

function ReadAll(const name: string; size: int64): TBytes;
var
  f: TFileStream;
begin
  if size > PICTURE_FILE_MAX then raise EPicture.CreateFmt(TextByKey('picture-toobig'), [PICTURE_PIXELS_MAX div (1024 * 1024), PICTURE_FILE_MAX div (1024 * 1024)]);
  f := TFileStream.Create(name, fmOpenRead or fmShareDenyNone);
  try
    SetLength(Result, Min(f.Size, size));
    if Length(Result) > 0 then f.ReadBuffer(Result[0], Length(Result));
  finally
    f.Free;
  end;
end;

{ The list }

function TPicture.Missing: boolean;
begin
  Result := Length(Bytes) = 0;
end;

function FindId(const id: string): integer;
begin
  for Result := 0 to High(List) do
    if List[Result].Id = id then exit;
  Result := -1;
end;

function NewPicture: integer;
begin
  Result := Length(List);
  SetLength(List, Result + 1);
  List[Result] := TPicture.Create;
end;

// these bytes, which may already be there
function AddBytes(const data: TBytes; const name: string): integer;
var
  id: string;
begin
  id := HashOf(data);
  Result := FindId(id);
  if Result < 0 then begin
    Result := NewPicture;
    List[Result].Id := id;
  end;
  if List[Result].Missing then begin
    List[Result].Bytes := data;
    List[Result].Kind := KindOf(data);
    List[Result].FProblem := '';
  end;
  if (name <> '') and (List[Result].FileName = '') then List[Result].Name := ExtractFileName(name);
end;

// from a file; -1 if it cannot be read
function AddFile(const path: string): integer;
var
  size: int64;
  time: TDateTime;
  data: TBytes;
begin
  if not GoodFile(path, size, time) then exit(-1);
  for Result := 0 to High(List) do
    if (List[Result].FileName = path) and not List[Result].Missing and (List[Result].FSize = size) and (List[Result].FTime = time) then exit;
  data := ReadAll(path, size);
  if Length(data) = 0 then exit(-1);
  Result := AddBytes(data, path);
  List[Result].FileName := path;
  List[Result].Name := ExtractFileName(path);
  List[Result].FSize := size;
  List[Result].FTime := time;
end;

function PictureFromFile(const fileName: string): integer;
var
  name: string;
  i: integer;
  keep: IInterface;
begin
  name := ExpandFileName(fileName);
  Lock.Enter;
  try
    i := AddFile(name);
  finally
    Lock.Leave;
  end;
  if i < 0 then raise EPicture.CreateFmt(TextByKey('picture-notfound'), [name]);
  Result := First + i;
  if RasterOf(Result, SVG_SIDE_DEFAULT, keep) = nil then raise EPicture.Create(PictureProblem(Result));
end;

function IsAbsolute(const name: string): boolean;
begin
  Result := (Copy(name, 1, 1) = '/') or (Copy(name, 1, 1) = '\') or ((Length(name) > 2) and (name[2] = ':'));
end;

function PictureFromFlame(const written: string): integer;
var
  i: integer;
  name: string;
begin
  if (written = '') or (written = '0') then exit(0);
  Lock.Enter;
  try
    if written[1] = '#' then begin
      i := FindId(LowerCase(Copy(written, 2, MaxInt)));
      if i < 0 then begin
        i := NewPicture;           // it may come later in the flame
        List[i].Id := LowerCase(Copy(written, 2, MaxInt));
        List[i].Written := written;
      end;
      exit(First + i);
    end;
    name := written;
    if not IsAbsolute(name) then
      if PictureFolder = '' then name := ''
      else begin
        name := IncludeTrailingPathDelimiter(PictureFolder) + name;
        {$ifndef MSWINDOWS}
        if not FileExists(name) then name := StringReplace(name, '\', '/', [rfReplaceAll]);     // written by hand on Windows
        {$endif}
        name := ExpandFileName(name);
      end;
    try
      i := AddFile(name);
    except
      i := -1;
    end;
    if i < 0 then begin
      for i := 0 to High(List) do
        if List[i].Missing and (List[i].Written = written) then exit(First + i);
      i := NewPicture;
      List[i].Written := written;
      List[i].Name := ExtractFileName(StringReplace(written, '\', '/', [rfReplaceAll]));
    end;
    Result := First + i;
  finally
    Lock.Leave;
  end;
end;

procedure TakePicture(const id, name, data: string);
var
  bytes: TBytes;
  i: integer;
begin
  if Length(data) div 4 * 3 > PICTURE_FILE_MAX then exit;
  Lock.Enter;
  try
    i := FindId(LowerCase(id));
    if (i >= 0) and not List[i].Missing then exit;       // it is the same one
    bytes := FromBase64(data);
    // damaged: it stays missing, otherwise the image of another flame could be taken for this one
    if (Length(bytes) = 0) or (HashOf(bytes) <> LowerCase(id)) then begin
      if i >= 0 then List[i].Name := ExtractFileName(name);
      exit;
    end;
    AddBytes(bytes, StringReplace(name, '\', '/', [rfReplaceAll]));
  finally
    Lock.Leave;
  end;
end;

function PictureOf(number: integer): TPicture;
begin
  Lock.Enter;
  try
    if (number >= First) and (number < First + Length(List)) then Result := List[number - First] else Result := nil;
  finally
    Lock.Leave;
  end;
end;

function PictureName(number: integer): string;
var
  p: TPicture;
begin
  p := PictureOf(number);
  if p = nil then Result := ''
  else if p.Name <> '' then Result := p.Name
  else Result := p.Written;
end;

function RasterOf(number, side: integer; out keep: IInterface): TRaster;
var
  p: TPicture;
begin
  Result := nil;
  keep := nil;
  p := PictureOf(number);
  if p = nil then exit;
  side := EnsureRange(side, SVG_SIDE_MIN, SVG_SIDE_MAX);
  Lock.Enter;            // the threads that calculate ask all together: one reads it
  try
    if p.Kind <> pkSVG then side := 0;
    if (p.FRaster = nil) or (p.FSide <> side) then begin
      if p.Missing or ((p.FProblem <> '') and (p.FSide = side)) then exit;
      p.FSide := side;
      p.FProblem := '';
      p.FRaster := nil;
      p.FKeep := nil;
      try
        p.FRaster := ReadPixels(p.Bytes, p.Kind, side);
        p.FKeep := p.FRaster;
      except
        on E: Exception do begin
          p.FProblem := E.Message;
          exit;
        end;
      end;
    end;
    Result := p.FRaster;
    keep := p.FKeep;
  finally
    Lock.Leave;
  end;
end;

function PictureProblem(number: integer): string;
var
  p: TPicture;
begin
  p := PictureOf(number);
  if p = nil then Result := ''
  else if p.Missing then Result := Format(TextByKey('picture-notfound'), [PictureName(number)])
  else if p.FProblem <> '' then Result := PictureName(number) + ': ' + p.FProblem
  else Result := '';
end;

{ Writing }

// a name that every system accepts
function SafeName(p: TPicture): string;
const
  Exts: array[TPictureKind] of string = ('', '.png', '.jpg', '.gif', '.bmp', '.tif', '.webp', '.svg');
var
  i: integer;
begin
  Result := ChangeFileExt(p.Name, '');
  for i := 1 to Length(Result) do
    if not (Result[i] in ['A'..'Z', 'a'..'z', '0'..'9', '-', '_', '.', ' ', #128..#255]) then Result[i] := '_';
  Result := Trim(Result);
  while (Result <> '') and (Result[1] = '.') do Delete(Result, 1, 1);
  while (Result <> '') and (Result[Length(Result)] = '.') do SetLength(Result, Length(Result) - 1);
  if Result = '' then Result := p.Id;
  Result := Result + Exts[p.Kind];
end;

// whether the file still has the same bytes
function StillThere(p: TPicture; const fileName: string): boolean;
var
  size: int64;
  time: TDateTime;
begin
  Result := GoodFile(fileName, size, time) and (size = Length(p.Bytes));
  if not Result or ((fileName = p.FileName) and (time = p.FTime)) then exit;
  try
    Result := HashOf(ReadAll(fileName, size)) = p.Id;
  except
    Result := false;
  end;
end;

// the image in the folder "images" next to the flame; empty if it cannot be written
function PutBeside(p: TPicture): string;
var
  path, name: string;
  f: TFileStream;
  size: int64;
begin
  Result := '';
  path := Folder + IMAGES_FOLDER + PathDelim;
  name := SafeName(p);
  if FileExists(path + name) and not StillThere(p, path + name) then
    name := ChangeFileExt(name, '') + '-' + Copy(p.Id, 1, 8) + ExtractFileExt(name);      // another image with that name
  if not StillThere(p, path + name) then
    try
      if not ForceDirectories(path) then exit;
      f := TFileStream.Create(path + name, fmCreate);
      try
        f.WriteBuffer(p.Bytes[0], Length(p.Bytes));
      finally
        f.Free;
      end;
    except
      exit;
    end;
  Result := path + name;
  // the one that was chosen, if it is still there, is what an absolute path names
  if (p.FileName <> '') and StillThere(p, p.FileName) then exit;
  p.FileName := Result;
  GoodFile(Result, size, p.FTime);
  p.FSize := size;
end;

procedure StartPictures(const folder: string; allInside: boolean);
begin
  if folder = '' then FlameImages.Folder := '' else FlameImages.Folder := IncludeTrailingPathDelimiter(ExpandFileName(folder));
  Inside := allInside;
  Elements.Clear;
end;

function PictureText(number, save: integer): string;
var
  p: TPicture;
  path: string;
begin
  p := PictureOf(number);
  if p = nil then exit('');
  if p.Missing then exit(XMLText(p.Written));          // as it was: it may be there on another computer
  path := '';
  if not Inside then begin
    if save = PICTURE_ABSOLUTE then begin
      if (p.FileName <> '') and StillThere(p, p.FileName) then path := p.FileName
      else if Folder <> '' then path := PutBeside(p);
    end
    else if (save = PICTURE_RELATIVE) and (Folder <> '') then begin
      path := p.FileName;
      if (path = '') or not SameFileName(Copy(path, 1, Length(Folder)), Folder) or not StillThere(p, path) then path := PutBeside(p);
      path := Copy(path, Length(Folder) + 1, MaxInt);
      {$ifdef MSWINDOWS}path := StringReplace(path, '\', '/', [rfReplaceAll]);{$endif}
    end;
  end;
  if path <> '' then exit(XMLText(path));
  if Elements.IndexOf(IntToStr(number)) < 0 then Elements.Add(IntToStr(number));
  Result := '#' + p.Id;
end;

function EndPictures: string;
var
  i: integer;
  p: TPicture;
begin
  Result := '';
  for i := 0 to Elements.Count - 1 do begin
    p := PictureOf(StrToInt(Elements[i]));
    Result := Result + '   <image id="' + p.Id + '" name="' + XMLText(p.Name) + '" data="' + ToBase64(p.Bytes) + '" />' + LineEnding;
  end;
  Elements.Clear;
  Folder := '';
  Inside := false;
end;

var
  i: integer;

initialization
  First := (1 + (GetTickCount64 xor uint64(GetProcessID) * 7919) mod 900000) * 1000;
  for i := 0 to 255 do Parts[i] := i / 255;
  Lock := TCriticalSection.Create;
  Elements := TStringList.Create;

finalization
  for i := 0 to High(List) do List[i].Free;
  Elements.Free;
  Lock.Free;
end.
