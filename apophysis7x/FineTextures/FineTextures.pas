{
  Fine textures: the transforms calculated on many points at a time.

  The grain of a fine texture is as large as its details: no filter can tell them apart, only more points can. Here they
  are made faster, with the same formulas and the same picture: fine.c calculates each variation on blocks of points with
  the instructions of the processor for more numbers together. This unit says which operation is a variation, and with
  which parameters; those without one, such as the plugins, go on with their own formula in the middle of the others.

  This program is free software; you can redistribute it and/or modify it under the terms of the
  GNU General Public License as published by the Free Software Foundation; either version 2 of the
  License, or (at your option) any later version.
}
unit FineTextures;

{$mode delphi}{$H+}

interface

const
  FINE_BLOCK = 256;       // as BLOCK in fine.c
  FINE_ROW = 1024;        // choices of the next transform for each of the last ones

  // the operations which are not variations
  FINE_OTHERS = 0;        // by the ordinary formula
  FINE_START = 1;
  FINE_POST = 2;
  FINE_COLOR = 3;
  FINE_FIRST = 4;         // linear; then the other built-in ones, in their order

type
  TFineOp = packed record
    kind: int64;
    p: array[0..11] of double;
  end;
  PFineOp = ^TFineOp;
  TFineOps = array of TFineOp;

  TFineRow = array[0..FINE_BLOCK - 1] of double;
  TFineBlock = packed record
    tx, ty, tz, px, py, pz, c, vc: TFineRow;
    r: array[0..4] of TFineRow;
    s: array[0..3, 0..7] of uint64;
  end;
  PFineBlock = ^TFineBlock;

  TFineValue = function(const name: string): double of object;

  TFineRun = function(ops: PFineOp; count: integer; b: PFineBlock; n: integer): integer; cdecl;
  TFineDeal = procedure(b: PFineBlock; table, last: PByte; first, stop: integer; index, start: PInteger; transforms: integer); cdecl;
  TFineTake = procedure(b: PFineBlock; place: PDouble; size: integer; index: PInteger; n: integer); cdecl;
  TFinePut = function(b: PFineBlock; place: PDouble; size: integer; index: PInteger; n: integer; wrong: PInteger): integer; cdecl;
  TFineLook = procedure(place: PDouble; size: integer; last: PByte; opacity, camera: PDouble; points: pointer; n: integer); cdecl;

  TFinePlace = packed record
    x, y, band, color: integer;
  end;
  PFinePlace = ^TFinePlace;
  TFineEnds = array[0..15] of integer;        // the bands of RenderingInterface

  TFinePlaces = function(points: pointer; n: integer; view: PDouble; first, rows: integer; seed: PUInt64; places: PFinePlace): integer; cdecl;
  TFineSort = procedure(places: PFinePlace; n: integer; sorted: PFinePlace; ends: PInteger); cdecl;
  TFineAdd = procedure(rows: PPointer; places: PFinePlace; n, more: integer; colors: PDouble); cdecl;

var
  FineTexturesOn: boolean = true;     // chosen by the user
  FineRun: TFineRun;
  FineDeal: TFineDeal;
  FineTake: TFineTake;
  FinePut: TFinePut;
  FineLook: TFineLook;
  FinePlaces: TFinePlaces;
  FineSort: TFineSort;
  FineAdd: TFineAdd;

// 0: this processor cannot; 1: two points at a time; 2: four. Use changes it, never above Best (for the tests)
function FineLevel: integer;
function FineBest: integer;
procedure UseFineLevel(level: integer);
// on, and possible here
function FineTexturesWork: boolean;

// the operations of a variation of this weight, one or two; none if it has only its formula. coefs: of the affine part
function FineOperation(const name: string; weight: double; value: TFineValue; const coefs: array of double): TFineOps;
function MakeFineOp(kind: integer; const p: array of double): TFineOp;

implementation

uses
  Math;

{$ifdef WIN64}
  {$L win64/cpu.o}{$L win64/sse4.o}{$L win64/avx2.o}
{$else}
  {$L linux/cpu.o}{$L linux/sse4.o}{$L linux/avx2.o}
{$endif}

function fine_level: integer; cdecl; external name 'fine_level';
function fine_sse4_run(ops: PFineOp; count: integer; b: PFineBlock; n: integer): integer; cdecl; external name 'fine_sse4_run';
function fine_avx2_run(ops: PFineOp; count: integer; b: PFineBlock; n: integer): integer; cdecl; external name 'fine_avx2_run';
procedure fine_sse4_deal(b: PFineBlock; table, last: PByte; first, stop: integer; index, start: PInteger; transforms: integer); cdecl; external name 'fine_sse4_deal';
procedure fine_avx2_deal(b: PFineBlock; table, last: PByte; first, stop: integer; index, start: PInteger; transforms: integer); cdecl; external name 'fine_avx2_deal';
procedure fine_sse4_take(b: PFineBlock; place: PDouble; size: integer; index: PInteger; n: integer); cdecl; external name 'fine_sse4_take';
procedure fine_avx2_take(b: PFineBlock; place: PDouble; size: integer; index: PInteger; n: integer); cdecl; external name 'fine_avx2_take';
function fine_sse4_put(b: PFineBlock; place: PDouble; size: integer; index: PInteger; n: integer; wrong: PInteger): integer; cdecl; external name 'fine_sse4_put';
function fine_avx2_put(b: PFineBlock; place: PDouble; size: integer; index: PInteger; n: integer; wrong: PInteger): integer; cdecl; external name 'fine_avx2_put';
procedure fine_sse4_look(place: PDouble; size: integer; last: PByte; opacity, camera: PDouble; points: pointer; n: integer); cdecl; external name 'fine_sse4_look';
procedure fine_avx2_look(place: PDouble; size: integer; last: PByte; opacity, camera: PDouble; points: pointer; n: integer); cdecl; external name 'fine_avx2_look';
function fine_sse4_place(points: pointer; n: integer; view: PDouble; first, rows: integer; seed: PUInt64; places: PFinePlace): integer; cdecl; external name 'fine_sse4_place';
procedure fine_sse4_sort(places: PFinePlace; n: integer; sorted: PFinePlace; ends: PInteger); cdecl; external name 'fine_sse4_sort';
procedure fine_sse4_add(rows: PPointer; places: PFinePlace; n, more: integer; colors: PDouble); cdecl; external name 'fine_sse4_add';
function fine_avx2_place(points: pointer; n: integer; view: PDouble; first, rows: integer; seed: PUInt64; places: PFinePlace): integer; cdecl; external name 'fine_avx2_place';
procedure fine_avx2_sort(places: PFinePlace; n: integer; sorted: PFinePlace; ends: PInteger); cdecl; external name 'fine_avx2_sort';
procedure fine_avx2_add(rows: PPointer; places: PFinePlace; n, more: integer; colors: PDouble); cdecl; external name 'fine_avx2_add';

var
  Level: integer = 0;

function FineLevel: integer;
begin
  Result := Level;
end;

function FineBest: integer;
begin
  Result := fine_level;
end;

procedure UseFineLevel(level: integer);
begin
  FineTextures.Level := Min(level, FineBest);
  if FineTextures.Level = 2 then begin
    FineRun := fine_avx2_run; FineDeal := fine_avx2_deal; FineTake := fine_avx2_take; FinePut := fine_avx2_put; FineLook := fine_avx2_look;
    FinePlaces := fine_avx2_place; FineSort := fine_avx2_sort; FineAdd := fine_avx2_add;
  end
  else begin
    FineRun := fine_sse4_run; FineDeal := fine_sse4_deal; FineTake := fine_sse4_take; FinePut := fine_sse4_put; FineLook := fine_sse4_look;
    FinePlaces := fine_sse4_place; FineSort := fine_sse4_sort; FineAdd := fine_sse4_add;
  end;
end;

function FineTexturesWork: boolean;
begin
  Result := FineTexturesOn and (Level > 0);
end;

function MakeFineOp(kind: integer; const p: array of double): TFineOp;
var
  i: integer;
begin
  Result := Default(TFineOp);
  Result.kind := kind;
  for i := 0 to High(p) do Result.p[i] := p[i];
end;

function FineOperation(const name: string; weight: double; value: TFineValue; const coefs: array of double): TFineOps;
const
  LOCAL: array[0..28] of string = ('linear', 'flatten', 'sinusoidal', 'spherical', 'swirl', 'horseshoe', 'polar', 'disc', 'spiral',
    'hyperbolic', 'diamond', 'eyefish', 'bubble', 'cylinder', 'noise', 'blur', 'gaussian_blur', 'zblur', 'blur3D', 'pre_blur', 'pre_zscale',
    'pre_ztranslate', 'pre_rotate_x', 'pre_rotate_y', 'zscale', 'ztranslate', 'zcone', 'post_rotate_x', 'post_rotate_y');
  SMALL = 1E-10;
  LEAST = 1E-300;      // that of the variations of 2.09
var
  i: integer;
  a, b, c, d, x, y: double;

  procedure Add(kind: integer; const p: array of double);
  begin
    SetLength(Result, Length(Result) + 1);
    Result[High(Result)] := MakeFineOp(kind, p);
  end;

  function Get(const parameter: string): double;
  begin
    Result := value(name + '_' + parameter);
  end;

  procedure AddWrap(kind: integer);
  var
    cell, radius, gain, bubble: double;
  begin
    cell := Get('cellsize');
    if cell = 0 then begin
      if kind = 76 then Add(4, [weight]);
      exit;
    end;
    radius := 0.5 * (cell / (1 + Sqr(Get('space'))));
    gain := Sqr(Get('gain')) / (radius + 1e-6) + 1e-6;
    bubble := gain * radius;
    if bubble > 2 then bubble := 1 else bubble := bubble / (Sqr(bubble) / 4 + 1);
    Add(kind, [weight, cell, Sqr(radius), gain, radius / bubble, Get('inner_twist'), Get('outer_twist')]);
  end;

  procedure AddCut(kind: integer);
  var
    x0, x1, y0, y1, s: double;
  begin
    x0 := Min(Get('left'), Get('right'));
    x1 := Max(Get('left'), Get('right'));
    y0 := Min(Get('top'), Get('bottom'));
    y1 := Max(Get('top'), Get('bottom'));
    s := Get('scatter_area');
    Add(kind, [weight, x0, x1, y0, y1, (x1 - x0) * 0.5 * s, (y1 - y0) * 0.5 * s, Get('zero')]);
  end;

begin
  Result := nil;
  for i := 0 to High(LOCAL) do
    if name = LOCAL[i] then begin
      case i of
        22, 23, 27, 28: Add(FINE_FIRST + i, [Sin(weight * Pi / 2), Cos(weight * Pi / 2)]);
      else
        Add(FINE_FIRST + i, [weight]);
      end;
      exit;
    end;

  if (name = 'julian') or (name = 'juliascope') then begin
    a := Get('power');
    if name = 'julian' then i := 40 else i := 41;
    Add(i, [weight, a, Abs(a), Get('dist') / a / 2]);
  end
  else if name = 'julia3Dz' then begin
    a := Get('power');
    Add(42, [weight, a, Abs(a), 1 / a / 2]);
  end
  else if name = 'julia3D' then begin
    a := Get('power');
    Add(43, [weight, a, Abs(a), (1 / a - 1) / 2]);
  end
  else if name = 'waves2' then begin
    Add(44, [weight, Get('freqx'), Get('scalex'), Get('freqy'), Get('scaley')]);
    if Get('scalez') <> 0 then Add(45, [weight, Get('freqz'), Get('scalez')]);
  end
  else if name = 'bipolar' then Add(46, [weight, weight / (2 * Pi), weight * 2 / Pi, -Pi / 2 * Get('shift')])
  else if name = 'log' then Add(47, [weight, 0.5 / Ln(Get('base'))])
  else if name = 'polar2' then Add(48, [weight])
  else if name = 'curl' then Add(49, [weight, Get('c1'), Get('c2')])
  else if name = 'curl3D' then begin
    a := Get('cx'); b := Get('cy'); c := Get('cz');
    Add(50, [weight, a, b, c, Sqr(a) + Sqr(b) + Sqr(c)]);
  end
  else if name = 'hemisphere' then Add(51, [weight])
  else if name = 'foci' then Add(52, [weight])
  else if name = 'fan2' then Add(53, [weight, Pi * (Sqr(Get('x')) + SMALL), Get('y')])
  else if name = 'rings2' then Add(54, [weight, Sqr(Get('val')) + SMALL])
  else if name = 'cross' then Add(55, [weight])
  else if name = 'elliptic' then Add(56, [weight, weight / (Pi / 2)])
  else if name = 'escher' then begin
    a := Get('beta');
    Add(57, [weight, 0.5 * (1 + Cos(a)), 0.5 * Sin(a)]);
  end
  else if name = 'loonie' then Add(58, [weight])
  else if name = 'mobius' then
    Add(59, [weight, value('Re_A'), value('Im_A'), value('Re_B'), value('Im_B'), value('Re_C'), value('Im_C'), value('Re_D'), value('Im_D')])
  else if name = 'ngon' then Add(60, [weight, -0.5 * Get('power'), 2 * Pi / Get('sides'), Get('corners'), Get('circle')])
  else if name = 'scry' then Add(61, [weight, 1 / weight])
  else if name = 'separation' then Add(62, [weight, Get('x'), Get('y'), Get('xinside'), Get('yinside')])
  else if name = 'splits' then Add(63, [weight, Get('x'), Get('y')])
  else if name = 'wedge' then
    Add(64, [weight, Get('angle'), Get('count'), Get('swirl'), Get('hole'), 1 - Get('angle') * Get('count') / (2 * Pi)])
  else if name = 'pdj' then Add(65, [weight, Get('a'), Get('b'), Get('c'), Get('d')])
  else if name = 'rectangles' then begin
    x := Get('x'); y := Get('y');
    if IsZero(x) then Add(68, [weight]) else Add(66, [weight, x]);
    if IsZero(y) then Add(69, [weight]) else Add(67, [weight, y]);
    Add(28, [weight]);      // z
  end
  else if name = 'lazysusan' then Add(70, [weight, Get('x'), Get('y'), Get('spin'), Get('twist'), Get('space')])
  else if name = 'blur_zoom' then Add(71, [weight, Get('length'), Get('x'), Get('y')])
  else if name = 'radial_blur' then begin
    a := weight * Sin(Get('angle') * Pi / 2);
    b := weight * Cos(Get('angle') * Pi / 2);
    if IsZero(a) then Add(73, [weight, a, b]) else Add(72, [weight, a, b]);
  end
  else if name = 'blur_pixelize' then Add(74, [weight, Get('size'), Get('scale')])
  else if name = 'blur_circle' then Add(75, [weight])
  else if name = 'bwraps' then AddWrap(76)
  else if name = 'pre_bwraps' then AddWrap(77)
  else if name = 'post_bwraps' then AddWrap(78)
  else if name = 'crop' then AddCut(79)
  else if name = 'pre_crop' then AddCut(80)
  else if name = 'post_crop' then AddCut(81)
  else if name = 'pre_spherical' then Add(82, [weight])
  else if name = 'pre_sinusoidal' then Add(83, [weight])
  else if name = 'pre_disc' then Add(84, [weight])
  else if name = 'post_curl' then Add(85, [weight, Get('c1') * weight, Get('c2') * weight])
  else if name = 'auger' then Add(86, [weight, Get('freq'), Get('weight'), Get('scale'), Get('sym')])
  else if name = 'epispiral' then Add(87, [weight, Get('n'), Get('thickness'), Get('holes')])
  // those of Apophysis 2.09: some use the coefficients of the transform
  else if name = 'heart' then Add(100, [weight])
  else if name = 'julia' then Add(101, [weight])
  else if name = 'bent' then Add(102, [weight])
  else if name = 'waves' then Add(103, [weight, coefs[2], 1 / (Sqr(coefs[4]) + LEAST), coefs[3], 1 / (Sqr(coefs[5]) + LEAST)])
  else if name = 'popcorn' then Add(104, [weight, coefs[4], coefs[5]])
  else if name = 'exponential' then Add(105, [weight])
  else if name = 'power' then Add(106, [weight])
  else if name = 'cosine' then Add(107, [weight])
  else if name = 'rings' then Add(108, [weight, Sqr(coefs[4]) + LEAST])
  else if name = 'fan' then Add(53, [weight, Pi * (Sqr(coefs[4]) + LEAST), coefs[5]])
  else if name = 'sinq' then Add(109, [weight])
  else if name = 'blob' then begin
    c := Get('low'); d := Get('high');
    Add(110, [weight, weight * c + weight * (d - c) / 2, weight * (d - c) / 2, Get('waves')]);
  end
  else if name = 'perspective' then begin
    a := Get('angle'); d := Get('dist');
    if a = 0 then Add(4, [weight])
    else Add(111, [weight, d, Sin(a * Pi / 2), weight * d, weight * d * Cos(a * Pi / 2)]);
  end;
end;

initialization
  UseFineLevel(2);

end.
