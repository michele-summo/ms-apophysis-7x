{
     Apophysis Copyright (C) 2001-2004 Mark Townsend
     Apophysis Copyright (C) 2005-2006 Ronald Hordijk, Piotr Borys, Peter Sdobnov
     Apophysis Copyright (C) 2007-2008 Piotr Borys, Peter Sdobnov
     
     Apophysis "3D hack" Copyright (C) 2007-2008 Peter Sdobnov
     Apophysis "7X" Copyright (C) 2009-2010 Georg Kiehne

     This program is free software; you can redistribute it and/or modify
     it under the terms of the GNU General Public License as published by
     the Free Software Foundation; either version 2 of the License, or
     (at your option) any later version.

     This program is distributed in the hope that it will be useful,
     but WITHOUT ANY WARRANTY; without even the implied warranty of
     MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
     GNU General Public License for more details.

     You should have received a copy of the GNU General Public License
     along with this program; if not, write to the Free Software
     Foundation, Inc., 675 Mass Ave, Cambridge, MA 02139, USA.
}

// REMOVE COMMENT TO COMPILE T-500
//{$define T500}
//{$define Light}

unit XForm;

{$inline on}
interface

uses
  FastRandom, FineTextures,
  XFormMan, BaseVariation, Classes, Generics.Collections,
  VariationDictionary;

const
  MAX_WEIGHT = 1000.0;
  {$ifndef Light}
    {$ifndef T500}
    NXFORMS = 100;
    {$else}
    NXFORMS = 500;
    {$endif}
  {$else}
    NXFORMS = 50;
  {$endif}

type
  // the colour that comes from an image, multiplied by how much of it there is: the rest is of the gradient. Set only
  // if the flame has images
  TPackedTint = packed record
    r, g, b, share: byte;
  end;

  TCPpoint = record
    x, y, z, c, o: double;
    g: integer;      // number of the transform
    tint: TPackedTint;
  end;
  PCPpoint = ^TCPpoint;

  TXYpoint = record
    x, y: double;
  end;
  PXYpoint = ^TXYpoint;

  T2Cpoint = record
    x, y, c1, c2: double;
  end;

  TMatrix = array[0..2, 0..2] of double;


type
  TXForm = class
  public
    RandomState: PRandomState;           // of the calculation; nil: that of the system

    c: array[0..2, 0..1] of double;      // the coefs to the affine part of the function
    p: array[0..2, 0..1] of double;      // post-transform coefs!
    density: double;                     // prob is this function is chosen
    color: double;                       // color coord for this function. 0 - 1
    color2: double;                      // Second color coord for this function. 0 - 1
    vc: double;                          // Calculated color to be passed to the plugin
    symmetry: double;
    group: integer;                      // 0 to 7, see ColorReactions
    number: integer;                     // its place in the flame, set by Prepare
    c00, c01, c10, c11, c20, c21: double;// unnecessary duplicated variables
    p00, p01, p10, p11, p20, p21: double;// :-)
    postXswap: boolean;
    TransformName : string;

    autoZscale: boolean; // for 3d editing
    transOpacity: double;
    pluginColor: double;

//    nx,ny,x,y: double;
//    script: TatPascalScripter;

    modWeights: array [0..NXFORMS] of double;
    //modWeights: array of double;
    PropTable: array of TXForm;
    Picture: TPicturePoint;              // what an image says of the last point, see varPreDcImage

    Orientationtype: integer;
  private
    //vars: array of double; // {normalized} interp coefs between variations
    vars: TVariationDictionary;
    FNrFunctions: Integer;
    FFunctionList: array of TCalcFunction;
    FCalcFunctionList: array of TCalcFunction;
    FFine: TFineOps;             // the same as operations on many points, see FineTextures
    FFineCount: integer;         // 0: none of them exists


    amount: array[0..NRLOCVAR - 1] of double;    // vars of the built-in variations, without searching for them at each point

    FTx, FTy: double; // must remain in this order
    FPx, FPy: double; // some asm code relies on this

    FTz, FPz: double; // 3d hack

    FAngle: double;
    FSinA: double;
    FCosA: double;
    FLength: double;
    colorC1, colorC2: double;

    // precalculated constants for some variations
//    waves_f1, waves_f2,
//    rings_dx,
//    fan_dx, fan_dx2,
//    cosine_var2,
    polar_vpi, disc_vpi: double;

    gauss_rnd: array [0..3] of double;
    gauss_N: integer;

    rx_sin, rx_cos, ry_sin, ry_cos: double;
    px_sin, px_cos, py_sin, py_cos: double;

    FRegVariations: array of TBaseVariation;

    //UsedTrans : TStringList;

    function Random: double; inline;

    procedure PrecalcAngle;
    procedure PrecalcSinCos;
    procedure PrecalcAll;
    procedure DoPostTransform;
    procedure DoInvalidOperation;

    procedure Linear3D;            // var[0]
    procedure Sinusoidal;          // var[1]
    procedure Spherical;           // var[2]
    procedure Swirl;               // var[3]
    procedure Horseshoe;           // var[4]
    procedure Polar;               // var[5]
//    procedure FoldedHandkerchief;  // var[6]
//    procedure Heart;               // var[7]
    procedure Disc;                // var[6]
    procedure Spiral;              // var[7]
    procedure hyperbolic;          // var[8]
    procedure Square;              // var[9]
//    procedure Ex;                  // var[12]
//    procedure Julia;               // var[13]
//    procedure Bent;                // var[14]
//    procedure Waves;               // var[15]
//    procedure Fisheye;             // var[16]
//    procedure Popcorn;             // var[17]
//    procedure Exponential;         // var[11]
//    procedure Power;               // var[19]
//    procedure Cosine;              // var[20]
//    procedure Rings;               // var[21]
//    procedure Fan;                 // var[22]
    procedure Eyefish;
    procedure Bubble;
    procedure Cylinder;
    procedure Noise;
    procedure Blur;
    procedure Gaussian;
    procedure ZBlur;
    procedure Blur3D;

    procedure PreBlur;
    procedure PreZScale;
    procedure PreZTranslate;
    procedure PreRotateX;
    procedure PreRotateY;

    procedure Flatten;
    procedure ZScale;
    procedure ZTranslate;
    procedure ZCone;

    procedure PostRotateX;
    procedure PostRotateY;      

    function Mul33(const M1, M2: TMatrix): TMatrix;
    function Identity: TMatrix;

    procedure BuildFunctionlist;
    procedure AddRegVariations;
    procedure PrepareFine;
    function VariableOf(const name: string): double;

  public
    constructor Create;
    destructor Destroy; override;
    procedure Clear;
    procedure Prepare;
    procedure PrepareInvalidXForm;

    procedure Assign(Xform: TXForm);

    procedure NextPoint(var CPpoint: TCPpoint);
    procedure NextPointTo(var CPpoint, ToPoint: TCPpoint);
    // the same on a block of points; false if some of them must be calculated by NextPoint, from their old place
    function NextPoints(b: PFineBlock; n: integer): boolean;
    property IsFine: integer read FFineCount;
    // images, see varPreDcImage
    function UsesPicture: boolean;       // it can change before Prepare too
    function PictureProblem: string;
    property ColorKept: double read colorC1;      // of the colour that the point had, before the variations
    procedure NextPointXY(var px, py: double);
    procedure NextPoint2C(var p: T2CPoint);

    procedure Rotate(const degrees: double);
    procedure Translate(const x, y: double);
    procedure Multiply(const a, b, c, d: double);
    procedure Scale(const s: double);

    function OwnerOf(variable: integer): TBaseVariation;
    procedure GetVariableAt(variable: integer; var Value: double);
    procedure SetVariableAt(variable: integer; var Value: double);
    procedure ResetVariableAt(variable: integer);
    procedure GetVariable(const name: string; var Value: double);
    procedure SetVariable(const name: string; var Value: double);
    procedure ResetVariable(const name: string);
    // sensible random values for the parameters of a variation; false if it does not know them
    function RandomizeVariables(variation: integer): boolean;

    function GetVariableStr(const name: string): string;
    procedure SetVariableStr(const name: string; var Value: string);
    function SetVariableFromFlame(const name, text: string): boolean;     // false: it is a number
    function IsChoice(const name: string): boolean;

    function ToXMLString: string;
    function FinalToXMLString(IsEnabled: boolean): string;

    function GetVariation(index : integer) : double;
    procedure SetVariation(index : integer; value : double);
    function NumVariations : integer;

    function Variations: TEnumerable<integer>;
  end;

implementation

uses
  SysUtils, Math, StrUtils, FastMath, ColorReactions, FlameImages, varGenericPlugin;

const
  EPS: double = 1E-300;

function TXForm.NumVariations : integer;
begin
  Result := NrVar;
  //Result := vars.Count;
end;
function TXForm.GetVariation(index : integer) : double;
begin
  Result := vars[index];
end;
procedure TXForm.SetVariation(index : integer; value : double);
begin
  if (vars[index] = 0) and (value <> 0) then begin
    // Activate var here
  end else begin
    // Deactivate var here
  end;
  vars[index] := value;
end;


{ TXForm }

///////////////////////////////////////////////////////////////////////////////
constructor TXForm.Create;
begin
  //UsedTrans := TStringList.Create();
  AddRegVariations;
  BuildFunctionlist;
  //SetLength(vars, NRLOCVAR + Length(FRegVariations));
  vars := TVariationDictionary.Create;
  Clear;
end;

procedure TXForm.Clear;
var
  i: Integer;
begin
  density := 0;
  color := 0;
  symmetry := 0;
  group := 0;
  postXswap := false;
  autoZscale := false;

  c[0, 0] := 1;
  c[0, 1] := 0;
  c[1, 0] := 0;
  c[1, 1] := 1;
  c[2, 0] := 0;
  c[2, 1] := 0;

  p[0, 0] := 1;
  p[0, 1] := 0;
  p[1, 0] := 0;
  p[1, 1] := 1;
  p[2, 0] := 0;
  p[2, 1] := 0;

  vars[0] := 1;
  //for i := 1 to High(vars) do
  for i in vars do
    vars[i] := 0;

  for i := 0 to NXFORMS do
    modWeights[i] := 1;

  transOpacity := 1;
  pluginColor := 1;
  TransformName := '';
end;

///////////////////////////////////////////////////////////////////////////////
procedure TXForm.Prepare;
var
  i: integer;
  CalculateAngle, CalculateSinCos, CalculateLength: boolean;
begin
  c00 := c[0][0];
  c01 := c[0][1];
  c10 := c[1][0];
  c11 := c[1][1];
  c20 := c[2][0];
  c21 := c[2][1];

  colorC1 := (1 + symmetry)/2;
  colorC2 := color*(1 - symmetry)/2;

  FNrFunctions := 0;
  for i := 0 to NRLOCVAR - 1 do amount[i] := vars[i];

  for i := 0 to High(FRegVariations) do begin
    FRegVariations[i].FPX := @FPX;
    FRegVariations[i].FPY := @FPY;
    FRegVariations[i].FPz := @FPz;
    FRegVariations[i].FTX := @FTX;
    FRegVariations[i].FTY := @FTY;
    FRegVariations[i].FTz := @FTz;
    FRegVariations[i].a := c00;
    FRegVariations[i].b := c01;
    FRegVariations[i].c := c10;
    FRegVariations[i].d := c11;
    FRegVariations[i].e := c20;
    FRegVariations[i].f := c21;
    FRegVariations[i].color := @vc;
    FRegVariations[i].picture := @Picture;
    FRegVariations[i].RandomState := RandomState;

    FRegVariations[i].vvar := vars[i + NRLOCVAR];
    FRegVariations[i].Prepare;
    FRegVariations[i].GetCalcFunction(FFunctionList[NRLOCVAR + i]);
  end;

  SetLength(FCalcFunctionList, NrVar + 2);

  CalculateAngle := (vars[6] <> 0.0) or (vars[7] <> 0.0);
//  CalculateLength := False;
  CalculateSinCos := (vars[8] <> 0.0) or (vars[10] <> 0.0);

  // Pre- variations
  for i := 0 to NrVar - 1 do begin
    if (vars[i] <> 0.0) and (LeftStr(Varnames(i), 4) = 'pre_') then begin
      FCalcFunctionList[FNrFunctions] := FFunctionList[i];
      Inc(FNrFunctions);
    end;
  end;

  // Precalc must be called after pre- vars
  if CalculateAngle or CalculateSinCos then
  begin
    if CalculateAngle and CalculateSinCos then
      FCalcFunctionList[FNrFunctions] := PrecalcAll
    else if CalculateAngle then
      FCalcFunctionList[FNrFunctions] := PrecalcAngle
    else //if CalculateSinCos then
      FCalcFunctionList[FNrFunctions] := PrecalcSinCos;
    Inc(FNrFunctions);
  end;

  // Normal variations
  for i := 0 to NrVar - 1 do begin
    if (vars[i] <> 0.0) then begin
      if (LeftStr(Varnames(i), 4) = 'pre_') or
        (LeftStr(Varnames(i), 5) = 'post_') or
        (Varnames(i) = 'flatten') then continue;

      FCalcFunctionList[FNrFunctions] := FFunctionList[i];
      Inc(FNrFunctions);
    end;
  end;

  // Post- variations
  for i := 0 to NrVar - 1 do begin
    if (vars[i] <> 0.0) and (
      (LeftStr(Varnames(i), 5) = 'post_') or
      (Varnames(i) = 'flatten')) then begin
      FCalcFunctionList[FNrFunctions] := FFunctionList[i];
      Inc(FNrFunctions);
    end;
  end;

//  waves_f1 := 1 / (sqr(c20) + EPS);
//  waves_f2 := 1 / (sqr(c21) + EPS);

//  rings_dx := sqr(c20) + EPS;
//  fan_dx := PI * (sqr(c20) + EPS);
//  fan_dx2 := fan_dx/2;

//  cosine_var2 := vars[20]/2;

  polar_vpi := vars[6]/pi;
  disc_vpi := vars[7]/pi;

  gauss_rnd[0] := random;
  gauss_rnd[1] := random;
  gauss_rnd[2] := random;
  gauss_rnd[3] := random;
  gauss_N := 0;

  rx_sin := sin(vars[22] * pi/2);
  rx_cos := cos(vars[22] * pi/2);
  ry_sin := sin(vars[23] * pi/2);
  ry_cos := cos(vars[23] * pi/2);

  px_sin := sin(vars[27] * pi/2);
  px_cos := cos(vars[27] * pi/2);
  py_sin := sin(vars[28] * pi/2);
  py_cos := cos(vars[28] * pi/2);

  if (p[0,0]<>1) or (p[0,1]<>0) or(p[1,0]<>0) or (p[1,1]<>1) or (p[2,0]<>0) or (p[2,1]<>0) then
  begin
    p00 := p[0][0];
    p01 := p[0][1];
    p10 := p[1][0];
    p11 := p[1][1];
    p20 := p[2][0];
    p21 := p[2][1];

    FCalcFunctionList[FNrFunctions] := DoPostTransform;
    Inc(FNrFunctions);
  end;

  PrepareFine;
end;

function TXForm.VariableOf(const name: string): double;
begin
  Result := 0;
  GetVariable(name, Result);
end;

// in the order of the list above
procedure TXForm.PrepareFine;
var
  i, pass: integer;
  name: string;
  before, after, plain: boolean;
  ops: TFineOps;
  op: TFineOp;

  procedure Put(const op: TFineOp);
  begin
    if FFineCount > High(FFine) then SetLength(FFine, FFineCount + 16);
    FFine[FFineCount] := op;
    Inc(FFineCount);
  end;

begin
  FFineCount := 0;
  if not FineTexturesWork then exit;
  Put(MakeFineOp(FINE_START, [c00, c01, c10, c11, c20, c21, colorC1, colorC2]));
  plain := true;
  for pass := 0 to 2 do
    for i := 0 to NrVar - 1 do begin
      if vars[i] = 0 then continue;
      name := Varnames(i);
      before := LeftStr(name, 4) = 'pre_';
      after := (LeftStr(name, 5) = 'post_') or (name = 'flatten');
      if (pass = 0) <> before then continue;
      if not before and ((pass = 2) <> after) then continue;
      ops := nil;
      if (i < NRLOCVAR) or not (FRegVariations[i - NRLOCVAR] is TPluginVariation) then
        ops := FineOperation(name, vars[i], VariableOf, [c00, c01, c10, c11, c20, c21]);
      if ops = nil then begin
        ops := [MakeFineOp(FINE_OTHERS, [i])];
        plain := false;
      end;
      for op in ops do Put(op);
    end;
  if FFineCount = 1 then plain := false;
  if (p[0,0]<>1) or (p[0,1]<>0) or (p[1,0]<>0) or (p[1,1]<>1) or (p[2,0]<>0) or (p[2,1]<>0) then
    Put(MakeFineOp(FINE_POST, [p00, p01, p10, p11, p20, p21]));
  if plain then exit;
  Put(MakeFineOp(FINE_COLOR, [pluginColor]));
  // only formulas of its own: point by point it is the same
  for i := 1 to FFineCount - 2 do
    if FFine[i].kind >= FINE_FIRST then exit;
  FFineCount := 0;
end;

function TXForm.NextPoints(b: PFineBlock; n: integer): boolean;
var
  first, last, i: integer;
  f: TCalcFunction;
begin
  Result := false;
  first := 0;
  while first < FFineCount do begin
    last := first;
    while (last < FFineCount) and (FFine[last].kind <> FINE_OTHERS) do Inc(last);
    if last > first then begin
      if FineRun(@FFine[first], last - first, b, (n + 7) and not 7) <> 0 then exit;
      first := last;
    end
    else begin
      f := FFunctionList[Round(FFine[first].p[0])];
      for i := 0 to n - 1 do begin
        FTx := b.tx[i]; FTy := b.ty[i]; FTz := b.tz[i];
        FPx := b.px[i]; FPy := b.py[i]; FPz := b.pz[i];
        vc := b.vc[i];
        f;
        b.tx[i] := FTx; b.ty[i] := FTy; b.tz[i] := FTz;
        b.px[i] := FPx; b.py[i] := FPy; b.pz[i] := FPz;
        b.vc[i] := vc;
      end;
      Inc(first);
    end;
  end;
  Result := true;
end;

procedure TXForm.PrepareInvalidXForm;
begin
  FFineCount := 0;
  c00 := 1;
  c01 := 0;
  c10 := 0;
  c11 := 1;
  c20 := 0;
  c21 := 0;

  colorC1 := 1;
  colorC2 := 0;

  FNrFunctions := 1;
  SetLength(FCalcFunctionList, 1);
  FCalcFunctionList[0] := DoInvalidOperation;
end;

function TXForm.Random: double;
begin
  if RandomState <> nil then Result := RandomState.Real
  else Result := System.Random;
end;

procedure TXForm.PrecalcAngle;
begin
  FAngle := arctan2(FTx, FTy);
end;

procedure TXForm.PrecalcSinCos;
begin
  FLength := sqrt(sqr(FTx) + sqr(FTy)) + EPS;
  FSinA := FTx / FLength;
  FCosA := FTy / FLength;
end;

procedure TXForm.PrecalcAll;
begin
  FLength := sqrt(sqr(FTx) + sqr(FTy)) + EPS;
  FSinA := FTx / FLength;
  FCosA := FTy / FLength;
  FAngle := arctan2(FTx, FTy);
end;

procedure TXForm.DoPostTransform;
var
  tmp: double;
begin
  tmp := FPx;
  FPx := p00 * FPx + p10 * FPy + p20;
  FPy := p01 * tmp + p11 * FPy + p21;
end;

procedure TXForm.DoInvalidOperation;
begin
  raise EMathError.Create('FCalcFunction not initialized!? Probably corrupted flame.');
end;

//--0--////////////////////////////////////////////////////////////////////////
procedure TXForm.Linear3D;
begin
  FPx := FPx + amount[0] * FTx;
  FPy := FPy + amount[0] * FTy;
  FPz := FPz + amount[0] * FTz;
end;

///////////////////////////////////////////////////////////////////////////////
procedure TXForm.Flatten;
begin
  FPz := 0;
end;

//--1--////////////////////////////////////////////////////////////////////////
procedure TXForm.Sinusoidal;
begin
  FPx := FPx + amount[2] * sin(FTx);
  FPy := FPy + amount[2] * sin(FTy);
  FPz := FPz + FTz * amount[2];
end;

//--2--////////////////////////////////////////////////////////////////////////
procedure TXForm.Spherical;
var
  r: double;
begin
  r := amount[3] / (sqr(FTx) + sqr(FTy) + EPS);
  FPx := FPx + FTx * r;
  FPy := FPy + FTy * r;
  FPz := FPz + FTz * amount[3];
end;

//--3--////////////////////////////////////////////////////////////////////////
procedure TXForm.Swirl;
var
  sinr, cosr: double;
begin
  SinCos(sqr(FTx) + sqr(FTy), sinr, cosr);
  FPx := FPx + amount[4] * (sinr * FTx - cosr * FTy);
  FPy := FPy + amount[4] * (cosr * FTx + sinr * FTy);
  FPz := FPz + FTz * amount[4];
end;

//--4--////////////////////////////////////////////////////////////////////////
procedure TXForm.Horseshoe;
var
  r: double;
begin
  r := amount[5] / (sqrt(sqr(FTx) + sqr(FTy)) + EPS);
  FPx := FPx + (FTx - FTy) * (FTx + FTy) * r;
  FPy := FPy + (2*FTx*FTy) * r;
  FPz := FPz + FTz * amount[5];
end;

//--5--////////////////////////////////////////////////////////////////////////
procedure TXForm.Polar;
begin
  FPx := FPx + polar_vpi * FAngle; //amount[5] * FAngle / PI;
  FPy := FPy + amount[6] * (sqrt(sqr(FTx) + sqr(FTy)) - 1.0);
  FPz := FPz + FTz * amount[6];
end;

//--6--////////////////////////////////////////////////////////////////////////
procedure TXForm.Disc;
var
  r, sinr, cosr: double;
begin
  SinCos(PI * sqrt(sqr(FTx) + sqr(FTy)), sinr, cosr);
  r := disc_vpi * FAngle; //amount[7] * FAngle / PI;
  FPx := FPx + sinr * r;
  FPy := FPy + cosr * r;
  FPz := FPz + FTz * amount[7];
end;

//--7--////////////////////////////////////////////////////////////////////////
procedure TXForm.Spiral;
var
  r, sinr, cosr: double;
begin
  r := Flength + 1E-6;
  SinCos(r, sinr, cosr);
  r := amount[8] / r;
  FPx := FPx + (FCosA + sinr) * r;
  FPy := FPy + (FsinA - cosr) * r;
  FPz := FPz + FTz * amount[8];
end;

//--10--///////////////////////////////////////////////////////////////////////
procedure TXForm.Hyperbolic;
begin
  FPx := FPx + amount[9] * FTx / (sqr(FTx) + sqr(FTy) + EPS);
  FPy := FPy + amount[9] * FTy;
  FPz := FPz + FTz * amount[9];
end;

//--11--///////////////////////////////////////////////////////////////////////
procedure TXForm.Square;
var
  sinr, cosr: double;
begin
  SinCos(FLength, sinr, cosr);
  FPx := FPx + amount[10] * FSinA * cosr;
  FPy := FPy + amount[10] * FCosA * sinr;
  FPz := FPz + FTz * amount[10];
end;

//--12--///////////////////////////////////////////////////////////////////////
procedure TXForm.Eyefish;
var
  r: double;
begin
  r := 2 * amount[11] / (sqrt(sqr(FTx) + sqr(FTy)) + 1);
  FPx := FPx + r * FTx;
  FPy := FPy + r * FTy;
  FPz := FPz + FTz * amount[11];
end;

///////////////////////////////////////////////////////////////////////////////
procedure TXForm.Bubble;
var
  r: double;
begin
  r := (sqr(FTx) + sqr(FTy))/4 + 1;
  FPz := FPz + amount[12] * (2 / r - 1);

  r := amount[12] / r;

  FPx := FPx + r * FTx;
  FPy := FPy + r * FTy;
end;

///////////////////////////////////////////////////////////////////////////////
procedure TXForm.Cylinder;
begin
  FPx := FPx + amount[13] * sin(FTx);
  FPy := FPy + amount[13] * FTy;
  FPz := FPz + amount[13] * cos(FTx);
end;

///////////////////////////////////////////////////////////////////////////////
procedure TXForm.Noise;
var
  r, s, sinr, cosr: double;
begin
  SinCos(random * 2*pi, sinr, cosr);
  s := amount[14];
  r := s * random;
  FPx := FPx + FTx * r * cosr;
  FPy := FPy + FTy * r * sinr;
  FPz := FPz + FTz * s;
end;

///////////////////////////////////////////////////////////////////////////////
procedure TXForm.Blur;
var
  r, s, z, sina, cosa: double;
begin
  SinCos(random * 2*pi, sina, cosa);
  s := amount[15]; z := FTz;
  r := s * random;
  FPx := FPx + r * cosa;
  FPy := FPy + r * sina;
  FPz := FPz + s * z;
end;

///////////////////////////////////////////////////////////////////////////////
procedure TXForm.Gaussian;
var
  r, s, z, sina, cosa: double;
begin
  SinCos(random * 2*pi, sina, cosa);
  s := amount[16]; z := FTz;
  r := s * (gauss_rnd[0] + gauss_rnd[1] + gauss_rnd[2] + gauss_rnd[3] - 2);
  gauss_rnd[gauss_N] := random;
  gauss_N := (gauss_N+1) and $3;

  FPx := FPx + r * cosa;
  FPy := FPy + r * sina;
  FPz := FPz + s * z;
end;

///////////////////////////////////////////////////////////////////////////////
procedure TXForm.ZBlur;
begin
  FPz := FPz + amount[17] * (gauss_rnd[0] + gauss_rnd[1] + gauss_rnd[2] + gauss_rnd[3] - 2);
  gauss_rnd[gauss_N] := random;
  gauss_N := (gauss_N+1) and $3;
end;

///////////////////////////////////////////////////////////////////////////////
procedure TXForm.Blur3D;
var
  r, sina, cosa, sinb, cosb: double;
begin
  SinCos(random * 2*pi, sina, cosa);
  r := amount[18] * (gauss_rnd[0] + gauss_rnd[1] + gauss_rnd[2] + gauss_rnd[3] - 2);
  gauss_rnd[gauss_N] := random;
  gauss_N := (gauss_N+1) and $3;

  SinCos(random * pi, sinb, cosb);
  FPx := FPx + r * sinb * cosa;
  FPy := FPy + r * sinb * sina;
  FPz := FPz + r * cosb;
end;

///////////////////////////////////////////////////////////////////////////////
procedure TXForm.PreBlur;
var
  r, sina, cosa: double;
begin
  SinCos(random * 2*pi, sina, cosa);
  r := amount[19] * (gauss_rnd[0] + gauss_rnd[1] + gauss_rnd[2] + gauss_rnd[3] - 2);
  gauss_rnd[gauss_N] := random;
  gauss_N := (gauss_N+1) and $3;

  FTx := FTx + r * cosa;
  FTy := FTy + r * sina;
end;


///////////////////////////////////////////////////////////////////////////////
procedure TXForm.PreZScale;
begin
  FTz := FTz * amount[20];
end;

///////////////////////////////////////////////////////////////////////////////
procedure TXForm.PreZTranslate;
begin
  FTz := FTz + amount[21];
end;

///////////////////////////////////////////////////////////////////////////////
procedure TXForm.PreRotateX;
var
  z: double;
begin
    z := rx_cos * FTz - rx_sin * FTy;
  FTy := rx_sin * FTz + rx_cos * FTy;
  FTz := z;
end;

///////////////////////////////////////////////////////////////////////////////
procedure TXForm.PreRotateY;
var
  x: double;
begin
    x := ry_cos * FTx - ry_sin * FTz;
  FTz := ry_sin * FTx + ry_cos * FTz;
  FTx := x;
end;

///////////////////////////////////////////////////////////////////////////////
procedure TXForm.ZScale;
begin
  FPz := FPz + amount[24] * FTz;
end;

///////////////////////////////////////////////////////////////////////////////
procedure TXForm.ZTranslate;
begin
  FPz := FPz + amount[25];
end;

///////////////////////////////////////////////////////////////////////////////
procedure TXForm.ZCone;
begin
  FPz := FPz + amount[26] * sqrt(sqr(FTx) + sqr(FTy));
end;

///////////////////////////////////////////////////////////////////////////////
procedure TXForm.PostRotateX;
var
  z: double;
begin
    z := px_cos * FPz - px_sin * FPy;
  FPy := px_sin * FPz + px_cos * FPy;
  FPz := z;
end;

///////////////////////////////////////////////////////////////////////////////
procedure TXForm.PostRotateY;
var
  x: double;
begin
    x := py_cos * FPx - py_sin * FPz;
  FPz := py_sin * FPx + py_cos * FPz;
  FPx := x;
end;

///////////////////////////////////////////////////////////////////////////////
procedure TXForm.NextPoint(var CPpoint: TCPpoint);
var
  i: Integer;
begin
  // first compute the color coord
//  CPpoint.c := (CPpoint.c + color) * 0.5 * (1 - symmetry) + symmetry * CPpoint.c;
  CPpoint.c := CPpoint.c * colorC1 + colorC2;
  vc := CPpoint.c;

  FTx := c00 * CPpoint.x + c10 * CPpoint.y + c20;
  FTy := c01 * CPpoint.x + c11 * CPpoint.y + c21;
  FTz := CPpoint.z;

  Fpx := 0;
  Fpy := 0;
  Fpz := 0;

  for i:= 0 to FNrFunctions-1 do
    FCalcFunctionList[i];

  CPpoint.c := CPpoint.c + pluginColor * (vc - CPpoint.c);
  CPpoint.x := FPx;
  CPpoint.y := FPy;
  CPPoint.z := FPz;
end;

procedure TXForm.NextPointTo(var CPpoint, ToPoint: TCPpoint);
var
  i: Integer;
begin
  ToPoint.c := CPpoint.c * colorC1 + colorC2;
  vc := ToPoint.c;

  FTx := c00 * CPpoint.x + c10 * CPpoint.y + c20;
  FTy := c01 * CPpoint.x + c11 * CPpoint.y + c21;
  FTz := CPpoint.z;

  Fpx := 0;
  Fpy := 0;
  Fpz := 0;

  for i:= 0 to FNrFunctions-1 do
    FCalcFunctionList[i];

  ToPoint.c := ToPoint.c + pluginColor * (vc - ToPoint.c);
  ToPoint.x := FPx;
  ToPoint.y := FPy;
  ToPoint.z := FPz; //?
end;

///////////////////////////////////////////////////////////////////////////////
procedure TXForm.NextPoint2C(var p: T2CPoint);
var
  i: Integer;
begin
  // first compute the color coord
//  pc1 := (pc1 + color) * 0.5 * (1 - symmetry) + symmetry * pc1;
//  pc2 := (pc2 + color) * 0.5 * (1 - symmetry) + symmetry * pc2;
  p.c1 := p.c1 * colorC1 + colorC2;
  p.c2 := p.c2 * colorC1 + colorC2;

  FTx := c00 * p.x + c10 * p.y + c20;
  FTy := c01 * p.x + c11 * p.y + c21;

  Fpx := 0;
  Fpy := 0;

  for i:= 0 to FNrFunctions-1 do
    FCalcFunctionList[i];

  p.x := FPx;
  p.y := FPy;
end;

///////////////////////////////////////////////////////////////////////////////
procedure TXForm.NextPointXY(var px, py: double);
var
  i: integer;
begin
  FTx := c00 * px + c10 * py + c20;
  FTy := c01 * px + c11 * py + c21;
  FTz := 0;

  Fpx := 0;
  Fpy := 0;

  for i:= 0 to FNrFunctions-1 do
    FCalcFunctionList[i];

  px := FPx;
  py := FPy;
end;

///////////////////////////////////////////////////////////////////////////////
function TXForm.Mul33(const M1, M2: TMatrix): TMatrix;
begin
  result[0, 0] := M1[0][0] * M2[0][0] + M1[0][1] * M2[1][0] + M1[0][2] * M2[2][0];
  result[0, 1] := M1[0][0] * M2[0][1] + M1[0][1] * M2[1][1] + M1[0][2] * M2[2][1];
  result[0, 2] := M1[0][0] * M2[0][2] + M1[0][1] * M2[1][2] + M1[0][2] * M2[2][2];
  result[1, 0] := M1[1][0] * M2[0][0] + M1[1][1] * M2[1][0] + M1[1][2] * M2[2][0];
  result[1, 1] := M1[1][0] * M2[0][1] + M1[1][1] * M2[1][1] + M1[1][2] * M2[2][1];
  result[1, 2] := M1[1][0] * M2[0][2] + M1[1][1] * M2[1][2] + M1[1][2] * M2[2][2];
  result[2, 0] := M1[2][0] * M2[0][0] + M1[2][1] * M2[1][0] + M1[2][2] * M2[2][0];
  result[2, 0] := M1[2][0] * M2[0][1] + M1[2][1] * M2[1][1] + M1[2][2] * M2[2][1];
  result[2, 0] := M1[2][0] * M2[0][2] + M1[2][1] * M2[1][2] + M1[2][2] * M2[2][2];
end;

///////////////////////////////////////////////////////////////////////////////
function TXForm.Identity: TMatrix;
var
  i, j: integer;
begin
  for i := 0 to 2 do
    for j := 0 to 2 do
      Result[i, j] := 0;
  Result[0][0] := 1;
  Result[1][1] := 1;
  Result[2][2] := 1;
end;

///////////////////////////////////////////////////////////////////////////////
procedure TXForm.Rotate(const degrees: double);
var
  r: double;
  Matrix, M1: TMatrix;
begin
  r := degrees * pi / 180;
  M1 := Identity;
  M1[0, 0] := cos(r);
  M1[0, 1] := -sin(r);
  M1[1, 0] := sin(r);
  M1[1, 1] := cos(r);
  Matrix := Identity;

  Matrix[0][0] := c[0, 0];
  Matrix[0][1] := c[0, 1];
  Matrix[1][0] := c[1, 0];
  Matrix[1][1] := c[1, 1];
  Matrix[0][2] := c[2, 0];
  Matrix[1][2] := c[2, 1];
  Matrix := Mul33(Matrix, M1);
  c[0, 0] := Matrix[0][0];
  c[0, 1] := Matrix[0][1];
  c[1, 0] := Matrix[1][0];
  c[1, 1] := Matrix[1][1];
  c[2, 0] := Matrix[0][2];
  c[2, 1] := Matrix[1][2];
end;

///////////////////////////////////////////////////////////////////////////////
procedure TXForm.Translate(const x, y: double);
var
  Matrix, M1: TMatrix;
begin
  M1 := Identity;
  M1[0, 2] := x;
  M1[1, 2] := y;
  Matrix := Identity;

  Matrix[0][0] := c[0, 0];
  Matrix[0][1] := c[0, 1];
  Matrix[1][0] := c[1, 0];
  Matrix[1][1] := c[1, 1];
  Matrix[0][2] := c[2, 0];
  Matrix[1][2] := c[2, 1];
  Matrix := Mul33(Matrix, M1);
  c[0, 0] := Matrix[0][0];
  c[0, 1] := Matrix[0][1];
  c[1, 0] := Matrix[1][0];
  c[1, 1] := Matrix[1][1];
  c[2, 0] := Matrix[0][2];
  c[2, 1] := Matrix[1][2];
end;

///////////////////////////////////////////////////////////////////////////////
procedure TXForm.Multiply(const a, b, c, d: double);
var
  Matrix, M1: TMatrix;
begin
  M1 := Identity;
  M1[0, 0] := a;
  M1[0, 1] := b;
  M1[1, 0] := c;
  M1[1, 1] := d;
  Matrix := Identity;
  Matrix[0][0] := Self.c[0, 0];
  Matrix[0][1] := Self.c[0, 1];
  Matrix[1][0] := Self.c[1, 0];
  Matrix[1][1] := Self.c[1, 1];
  Matrix[0][2] := Self.c[2, 0];
  Matrix[1][2] := Self.c[2, 1];
  Matrix := Mul33(Matrix, M1);
  Self.c[0, 0] := Matrix[0][0];
  Self.c[0, 1] := Matrix[0][1];
  Self.c[1, 0] := Matrix[1][0];
  Self.c[1, 1] := Matrix[1][1];
  Self.c[2, 0] := Matrix[0][2];
  Self.c[2, 1] := Matrix[1][2];
end;

///////////////////////////////////////////////////////////////////////////////
procedure TXForm.Scale(const s: double);
var
  Matrix, M1: TMatrix;
begin
  M1 := Identity;
  M1[0, 0] := s;
  M1[1, 1] := s;
  Matrix := Identity;
  Matrix[0][0] := c[0, 0];
  Matrix[0][1] := c[0, 1];
  Matrix[1][0] := c[1, 0];
  Matrix[1][1] := c[1, 1];
  Matrix[0][2] := c[2, 0];
  Matrix[1][2] := c[2, 1];
  Matrix := Mul33(Matrix, M1);
  c[0, 0] := Matrix[0][0];
  c[0, 1] := Matrix[0][1];
  c[1, 0] := Matrix[1][0];
  c[1, 1] := Matrix[1][1];
  c[2, 0] := Matrix[0][2];
  c[2, 1] := Matrix[1][2];
end;

///////////////////////////////////////////////////////////////////////////////
destructor TXForm.Destroy;
var
  i: integer;
begin
//  if assigned(Script) then
//    Script.Free;
  vars.Destroy;
  vars := nil;
  for i := 0 to High(FRegVariations) do
    FRegVariations[i].Free;

  inherited;
end;

///////////////////////////////////////////////////////////////////////////////
procedure TXForm.BuildFunctionlist;
begin
  SetLength(FFunctionList, NrVar + Length(FRegVariations));

  //fixed
  FFunctionList[0] := Linear3D;
  FFunctionList[1] := Flatten;
  FFunctionList[2] := Sinusoidal;
  FFunctionList[3] := Spherical;
  FFunctionList[4] := Swirl;
  FFunctionList[5] := Horseshoe;
  FFunctionList[6] := Polar;
  FFunctionList[7] := Disc;
  FFunctionList[8] := Spiral;
  FFunctionList[9] := Hyperbolic;
  FFunctionList[10] := Square;
  FFunctionList[11] := Eyefish;
  FFunctionList[12] := Bubble;
  FFunctionList[13] := Cylinder;
  FFunctionList[14] := Noise;
  FFunctionList[15] := Blur;
  FFunctionList[16] := Gaussian;
  FFunctionList[17] := ZBlur;
  FFunctionList[18] := Blur3D;

  FFunctionList[19] := PreBlur;
  FFunctionList[20] := PreZScale;
  FFunctionList[21] := PreZTranslate;
  FFunctionList[22] := PreRotateX;
  FFunctionList[23] := PreRotateY;

  FFunctionList[24] := ZScale;
  FFunctionList[25] := ZTranslate;
  FFunctionList[26] := ZCone;

  FFunctionList[27] := PostRotateX;
  FFunctionList[28] := PostRotateY;
end;

///////////////////////////////////////////////////////////////////////////////
procedure TXForm.AddRegVariations;
var
  i: integer;
begin
  SetLength(FRegVariations, GetNrRegisteredVariations);
  for i := 0 to GetNrRegisteredVariations - 1 do begin
    FRegVariations[i] := GetRegisteredVariation(i).GetInstance;
  end;
end;

///////////////////////////////////////////////////////////////////////////////
procedure TXForm.Assign(XForm: TXForm);
var
  i,j: integer;
  Name: string;
  Value: double;
begin
  if Not assigned(XForm) then
    Exit;

  //for i := 0 to High(vars) do
  for i in vars do
    vars[i] := XForm.vars[i];

  for i in XForm.vars do
    vars[i] := XForm.vars[i];

  c := Xform.c;
  p := Xform.p;
  density := XForm.density;
  color := XForm.color;
  color2 := XForm.color2;
  symmetry := XForm.symmetry;
  group := XForm.group;
  Orientationtype := XForm.Orientationtype;
  TransformName := XForm.TransformName;

  postXswap := Xform.postXswap;
  autoZscale := Xform.autoZscale;

  for i := 0 to High(FRegVariations)  do begin
    for j := 0 to FRegVariations[i].GetNrVariables - 1 do begin
      Name := FRegVariations[i].GetVariableNameAt(j);
      XForm.FRegVariations[i].GetVariable(Name, Value);
      FRegVariations[i].SetVariable(Name, Value);
    end;
  end;

  for i := 0 to High(modWeights) do
    modWeights[i] := xform.modWeights[i];

  transOpacity := xform.transOpacity;
  pluginColor := xform.pluginColor;
end;

function TXForm.UsesPicture: boolean;
var
  i: integer;
begin
  for i := 0 to High(FRegVariations) do
    if (vars[i + NRLOCVAR] <> 0) and FRegVariations[i].UsesPicture then exit(true);
  Result := false;
end;

function TXForm.PictureProblem: string;
var
  i: integer;
begin
  Result := '';
  for i := 0 to High(FRegVariations) do
    if vars[i + NRLOCVAR] <> 0 then begin
      Result := FRegVariations[i].PictureProblem;
      if Result <> '' then exit;
    end;
end;

///////////////////////////////////////////////////////////////////////////////
function TXForm.ToXMLString: string;
var
  i, j: integer;
  Name: string;
  Value: double;
  numChaos: integer;
begin
  result := Format('   <xform weight="%g" color="%g" ', [density, color]);
  if symmetry <> 0 then result := result + format('symmetry="%g" ', [symmetry]);

  for i := 0 to nrvar - 1 do begin
    if vars[i] <> 0 then
      Result := Result + varnames(i) + format('="%g" ', [vars[i]]);
  end;
  Result := Result + Format('coefs="%g %g %g %g %g %g" ', [c[0,0], c[0,1], c[1,0], c[1,1], c[2,0], c[2,1]]);
  if (p[0,0]<>1) or (p[0,1]<>0) or(p[1,0]<>0) or (p[1,1]<>1) or (p[2,0]<>0) or (p[2,1]<>0) then
    Result := Result + Format('post="%g %g %g %g %g %g" ', [p[0,0], p[0,1], p[1,0], p[1,1], p[2,0], p[2,1]]);

  for i := 0 to High(FRegVariations)  do begin
    if vars[i+NRLOCVAR] <> 0 then
      for j := 0 to FRegVariations[i].GetNrVariables - 1 do begin
        Name := FRegVariations[i].GetVariableNameAt(j);
//        FRegVariations[i].GetVariable(Name,Value);
//        Result := Result + Format('%s="%g" ', [name, value]);
        Result := Result + Format('%s="%s" ', [name, FRegVariations[i].VariableForFlame(Name)]);
      end;
  end;

  numChaos := -1;
  for i := NXFORMS-1 downto 0 do
    if modWeights[i] <> 1 then begin
      numChaos := i;
      break;
    end;
  if numChaos >= 0 then begin
    Result := Result + 'chaos="';
    for i := 0 to numChaos do
      Result := Result + Format('%g ', [modWeights[i]]);
    Result := Result + '" ';
  end;

  Result := Result + Format('opacity="%g" ', [transOpacity]);
  if group > 0 then Result := Result + 'group="' + GroupName(group) + '" ';
  
  if TransformName <> '' then
    Result := Result + 'name="' + XMLText(TransformName) + '" ';

  if pluginColor <> 1 then
    Result := Result + Format('var_color="%g" ', [pluginColor]);

  Result := Result + '/>';
end;

function TXForm.FinalToXMLString(IsEnabled: boolean): string;
var
  i, j: integer;
  Name: string;
  Value: double;
begin
  //  result := Format('   <finalxform enabled="%d" color="%g" symmetry="%g" ',
//                   [ifthen(IsEnabled, 1, 0), color, symmetry]);
  result := Format('   <finalxform color="%g" ', [color]);
  if symmetry <> 0 then result := result + format('symmetry="%g" ', [symmetry]);

  for i := 0 to nrvar - 1 do begin
    if vars[i] <> 0 then
      Result := Result + varnames(i) + format('="%g" ', [vars[i]]);
  end;
  Result := Result + Format('coefs="%g %g %g %g %g %g" ', [c[0,0], c[0,1], c[1,0], c[1,1], c[2,0], c[2,1]]);
  if (p[0,0]<>1) or (p[0,1]<>0) or(p[1,0]<>0) or (p[1,1]<>1) or (p[2,0]<>0) or (p[2,1]<>0) then
    Result := Result + Format('post="%g %g %g %g %g %g" ', [p[0,0], p[0,1], p[1,0], p[1,1], p[2,0], p[2,1]]);
  if pluginColor <> 1 then
    Result := Result + Format('var_color="%g" ', [pluginColor]);

  for i := 0 to High(FRegVariations)  do begin
    if vars[i+NRLOCVAR] <> 0 then
      for j := 0 to FRegVariations[i].GetNrVariables - 1 do begin
        Name := FRegVariations[i].GetVariableNameAt(j);
//        FRegVariations[i].GetVariable(Name,Value);
//        Result := Result + Format('%s="%g" ', [name, value]);
        Result := Result + Format('%s="%s" ', [name, FRegVariations[i].VariableForFlame(Name)]);
      end;
  end;

  Result := Result + '/>';
end;

///////////////////////////////////////////////////////////////////////////////
// the same, for the variable of this number: without asking all the variations for each name
function TXForm.OwnerOf(variable: integer): TBaseVariation;
begin
  Result := FRegVariations[GetVariationIndexFromVariableNameIndex(variable) - NRLOCVAR];
end;

procedure TXForm.GetVariableAt(variable: integer; var Value: double);
begin
  OwnerOf(variable).GetVariable(XFormMan.GetVariableNameAt(variable), Value);
end;

procedure TXForm.SetVariableAt(variable: integer; var Value: double);
begin
  OwnerOf(variable).SetVariable(XFormMan.GetVariableNameAt(variable), Value);
end;

procedure TXForm.ResetVariableAt(variable: integer);
begin
  OwnerOf(variable).ResetVariable(XFormMan.GetVariableNameAt(variable));
end;

procedure TXForm.GetVariable(const name: string; var Value: double);
var
  i: integer;
begin
  for i := 0 to High(FRegVariations) do
    if FRegVariations[i].GetVariable(name, value) then
      break;
end;

procedure TXForm.SetVariable(const name: string; var Value: double);
var
  i: integer;
begin
  for i := 0 to High(FRegVariations) do
    if FRegVariations[i].SetVariable(name, value) then
      break;
end;

function TXForm.RandomizeVariables(variation: integer): boolean;
begin
  Result := (variation >= NRLOCVAR) and (variation - NRLOCVAR <= High(FRegVariations)) and FRegVariations[variation - NRLOCVAR].Randomize;
end;

procedure TXForm.ResetVariable(const name: string);
var
  i: integer;
begin
  for i := 0 to High(FRegVariations) do
    if FRegVariations[i].ResetVariable(name) then
      break;
end;

///////////////////////////////////////////////////////////////////////////////
function TXForm.GetVariableStr(const name: string): string;
var
  i: integer;
begin
  for i := 0 to High(FRegVariations) do begin
    Result := FRegVariations[i].GetVariableStr(name);
    if Result <> '' then break;
  end;
end;

procedure TXForm.SetVariableStr(const name: string; var Value: string);
var
  i: integer;
begin
  for i := 0 to High(FRegVariations) do begin
    if FRegVariations[i].SetVariableStr(name, value) then break;
  end;
end;

function TXForm.SetVariableFromFlame(const name, text: string): boolean;
var
  i: integer;
begin
  Result := false;
  for i := 0 to High(FRegVariations) do
    if FRegVariations[i].SetVariableFromFlame(name, text) then exit(true);
end;

function TXForm.IsChoice(const name: string): boolean;
var
  i: integer;
begin
  Result := false;
  for i := 0 to High(FRegVariations) do
    if FRegVariations[i].IsChoice(name) then exit(true);
end;

function TXForm.Variations: TEnumerable<integer>;
begin
  Result := vars.Keys;
end;

end.
