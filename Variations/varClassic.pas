{
     Apophysis Copyright (C) 2001-2004 Mark Townsend
     Apophysis Copyright (C) 2005-2006 Ronald Hordijk, Piotr Borys, Peter Sdobnov
     Apophysis Copyright (C) 2007-2008 Piotr Borys, Peter Sdobnov

     The variations that Apophysis 2.09 had and Apophysis 7X took away: without them the flames of
     that time are another picture. The formulas are those of 2.09, z goes through as in the others.
     "sinq" was a plugin of the same years: the sine of the quaternion x + y i + z j.

     This program is free software; you can redistribute it and/or modify
     it under the terms of the GNU General Public License as published by
     the Free Software Foundation; either version 2 of the License, or
     (at your option) any later version.
}
unit varClassic;

{$mode delphi}

interface

uses
  BaseVariation, XFormMan;

type
  // without parameters
  TClassicVariation = class(TBaseVariation)
  public
    function GetNrVariables: integer; override;
    function GetVariableNameAt(const Index: integer): string; override;
    function SetVariable(const Name: string; var value: double): boolean; override;
    function GetVariable(const Name: string; var value: double): boolean; override;
  end;

  TVariationHeart = class(TClassicVariation)
  public
    class function GetName: string; override;
    class function GetInstance: TBaseVariation; override;
    procedure CalcFunction; override;
  end;

  TVariationJulia = class(TClassicVariation)
  public
    class function GetName: string; override;
    class function GetInstance: TBaseVariation; override;
    procedure CalcFunction; override;
  end;

  TVariationBent = class(TClassicVariation)
  public
    class function GetName: string; override;
    class function GetInstance: TBaseVariation; override;
    procedure CalcFunction; override;
  end;

  TVariationWaves = class(TClassicVariation)
  private
    f1, f2: double;
  public
    class function GetName: string; override;
    class function GetInstance: TBaseVariation; override;
    procedure Prepare; override;
    procedure CalcFunction; override;
  end;

  TVariationPopcorn = class(TClassicVariation)
  public
    class function GetName: string; override;
    class function GetInstance: TBaseVariation; override;
    procedure CalcFunction; override;
  end;

  TVariationExponential = class(TClassicVariation)
  public
    class function GetName: string; override;
    class function GetInstance: TBaseVariation; override;
    procedure CalcFunction; override;
  end;

  TVariationPower = class(TClassicVariation)
  public
    class function GetName: string; override;
    class function GetInstance: TBaseVariation; override;
    procedure CalcFunction; override;
  end;

  TVariationCosine = class(TClassicVariation)
  public
    class function GetName: string; override;
    class function GetInstance: TBaseVariation; override;
    procedure CalcFunction; override;
  end;

  TVariationRings = class(TClassicVariation)
  private
    dx: double;
  public
    class function GetName: string; override;
    class function GetInstance: TBaseVariation; override;
    procedure Prepare; override;
    procedure CalcFunction; override;
  end;

  TVariationFan = class(TClassicVariation)
  private
    dx: double;
  public
    class function GetName: string; override;
    class function GetInstance: TBaseVariation; override;
    procedure Prepare; override;
    procedure CalcFunction; override;
  end;

  TVariationSinq = class(TClassicVariation)
  public
    class function GetName: string; override;
    class function GetInstance: TBaseVariation; override;
    procedure CalcFunction; override;
  end;

  TVariationBlob = class(TBaseVariation)
  private
    FLow, FHigh, FWaves: double;
    middle, half: double;
  public
    constructor Create;
    function Randomize: boolean; override;
    class function GetName: string; override;
    class function GetInstance: TBaseVariation; override;
    function GetNrVariables: integer; override;
    function GetVariableNameAt(const Index: integer): string; override;
    function SetVariable(const Name: string; var value: double): boolean; override;
    function GetVariable(const Name: string; var value: double): boolean; override;
    function ResetVariable(const Name: string): boolean; override;
    procedure Prepare; override;
    procedure CalcFunction; override;
  end;

  TVariationPerspective = class(TBaseVariation)
  private
    FAngle, FDist: double;
    vsin, vf, vfcos: double;
  public
    constructor Create;
    function Randomize: boolean; override;
    class function GetName: string; override;
    class function GetInstance: TBaseVariation; override;
    function GetNrVariables: integer; override;
    function GetVariableNameAt(const Index: integer): string; override;
    function SetVariable(const Name: string; var value: double): boolean; override;
    function GetVariable(const Name: string; var value: double): boolean; override;
    function ResetVariable(const Name: string): boolean; override;
    procedure Prepare; override;
    procedure CalcFunction; override;
  end;

implementation

uses
  Math;

const
  EPS = 1E-300;

function TClassicVariation.GetNrVariables: integer;
begin
  Result := 0;
end;

function TClassicVariation.GetVariableNameAt(const Index: integer): string;
begin
  Result := '';
end;

function TClassicVariation.SetVariable(const Name: string; var value: double): boolean;
begin
  Result := false;
end;

function TClassicVariation.GetVariable(const Name: string; var value: double): boolean;
begin
  Result := false;
end;

{ heart }

procedure TVariationHeart.CalcFunction;
var
  r, sinr, cosr: double;
begin
  r := Sqrt(Sqr(FTx^) + Sqr(FTy^));
  SinCos(r * ArcTan2(FTx^, FTy^), sinr, cosr);
  r := r * vvar;
  FPx^ := FPx^ + r * sinr;
  FPy^ := FPy^ - r * cosr;
  FPz^ := FPz^ + vvar * FTz^;
end;

class function TVariationHeart.GetName: string;
begin
  Result := 'heart';
end;

class function TVariationHeart.GetInstance: TBaseVariation;
begin
  Result := TVariationHeart.Create;
end;

{ julia }

procedure TVariationJulia.CalcFunction;
var
  r, sina, cosa: double;
begin
  SinCos(ArcTan2(FTx^, FTy^) / 2 + Pi * Random(2), sina, cosa);
  r := vvar * Sqrt(Sqrt(Sqr(FTx^) + Sqr(FTy^)));
  FPx^ := FPx^ + r * cosa;
  FPy^ := FPy^ + r * sina;
  FPz^ := FPz^ + vvar * FTz^;
end;

class function TVariationJulia.GetName: string;
begin
  Result := 'julia';
end;

class function TVariationJulia.GetInstance: TBaseVariation;
begin
  Result := TVariationJulia.Create;
end;

{ bent }

procedure TVariationBent.CalcFunction;
begin
  if FTx^ < 0 then FPx^ := FPx^ + vvar * FTx^ * 2
  else FPx^ := FPx^ + vvar * FTx^;
  if FTy^ < 0 then FPy^ := FPy^ + vvar * FTy^ / 2
  else FPy^ := FPy^ + vvar * FTy^;
  FPz^ := FPz^ + vvar * FTz^;
end;

class function TVariationBent.GetName: string;
begin
  Result := 'bent';
end;

class function TVariationBent.GetInstance: TBaseVariation;
begin
  Result := TVariationBent.Create;
end;

{ waves: it depends on the triangle too, as popcorn, rings and fan }

procedure TVariationWaves.Prepare;
begin
  f1 := 1 / (Sqr(e) + EPS);
  f2 := 1 / (Sqr(f) + EPS);
end;

procedure TVariationWaves.CalcFunction;
begin
  FPx^ := FPx^ + vvar * (FTx^ + c * Sin(FTy^ * f1));
  FPy^ := FPy^ + vvar * (FTy^ + d * Sin(FTx^ * f2));
  FPz^ := FPz^ + vvar * FTz^;
end;

class function TVariationWaves.GetName: string;
begin
  Result := 'waves';
end;

class function TVariationWaves.GetInstance: TBaseVariation;
begin
  Result := TVariationWaves.Create;
end;

{ popcorn }

procedure TVariationPopcorn.CalcFunction;
begin
  FPx^ := FPx^ + vvar * (FTx^ + e * Sin(Tan(3 * FTy^)));
  FPy^ := FPy^ + vvar * (FTy^ + f * Sin(Tan(3 * FTx^)));
  FPz^ := FPz^ + vvar * FTz^;
end;

class function TVariationPopcorn.GetName: string;
begin
  Result := 'popcorn';
end;

class function TVariationPopcorn.GetInstance: TBaseVariation;
begin
  Result := TVariationPopcorn.Create;
end;

{ exponential }

procedure TVariationExponential.CalcFunction;
var
  r, sinr, cosr: double;
begin
  SinCos(Pi * FTy^, sinr, cosr);
  r := vvar * Exp(FTx^ - 1);
  FPx^ := FPx^ + cosr * r;
  FPy^ := FPy^ + sinr * r;
  FPz^ := FPz^ + vvar * FTz^;
end;

class function TVariationExponential.GetName: string;
begin
  Result := 'exponential';
end;

class function TVariationExponential.GetInstance: TBaseVariation;
begin
  Result := TVariationExponential.Create;
end;

{ power }

procedure TVariationPower.CalcFunction;
var
  r, sina, cosa: double;
begin
  r := Sqrt(Sqr(FTx^) + Sqr(FTy^)) + EPS;
  sina := FTx^ / r;
  cosa := FTy^ / r;
  r := vvar * Math.Power(r, sina);
  FPx^ := FPx^ + r * cosa;
  FPy^ := FPy^ + r * sina;
  FPz^ := FPz^ + vvar * FTz^;
end;

class function TVariationPower.GetName: string;
begin
  Result := 'power';
end;

class function TVariationPower.GetInstance: TBaseVariation;
begin
  Result := TVariationPower.Create;
end;

{ cosine }

procedure TVariationCosine.CalcFunction;
var
  sinr, cosr, e1, e2: double;
begin
  SinCos(FTx^ * Pi, sinr, cosr);
  e1 := Exp(FTy^);
  e2 := Exp(-FTy^);
  FPx^ := FPx^ + vvar * cosr * (e1 + e2) / 2;
  FPy^ := FPy^ - vvar * sinr * (e1 - e2) / 2;
  FPz^ := FPz^ + vvar * FTz^;
end;

class function TVariationCosine.GetName: string;
begin
  Result := 'cosine';
end;

class function TVariationCosine.GetInstance: TBaseVariation;
begin
  Result := TVariationCosine.Create;
end;

{ rings }

procedure TVariationRings.Prepare;
begin
  dx := Sqr(e) + EPS;
end;

procedure TVariationRings.CalcFunction;
var
  r, size: double;
begin
  size := Sqrt(Sqr(FTx^) + Sqr(FTy^)) + EPS;
  r := vvar * (2 * size - dx * (System.Int((size / dx + 1) / 2) * 2 + size)) / size;
  FPx^ := FPx^ + r * FTy^;
  FPy^ := FPy^ + r * FTx^;
  FPz^ := FPz^ + vvar * FTz^;
end;

class function TVariationRings.GetName: string;
begin
  Result := 'rings';
end;

class function TVariationRings.GetInstance: TBaseVariation;
begin
  Result := TVariationRings.Create;
end;

{ fan }

procedure TVariationFan.Prepare;
begin
  dx := Pi * (Sqr(e) + EPS);
end;

procedure TVariationFan.CalcFunction;
var
  r, angle, sinr, cosr: double;
begin
  angle := ArcTan2(FTx^, FTy^);
  if System.Frac((angle + f) / dx) > 0.5 then angle := angle - dx / 2
  else angle := angle + dx / 2;
  SinCos(angle, sinr, cosr);
  r := vvar * Sqrt(Sqr(FTx^) + Sqr(FTy^));
  FPx^ := FPx^ + r * cosr;
  FPy^ := FPy^ + r * sinr;
  FPz^ := FPz^ + vvar * FTz^;
end;

class function TVariationFan.GetName: string;
begin
  Result := 'fan';
end;

class function TVariationFan.GetInstance: TBaseVariation;
begin
  Result := TVariationFan.Create;
end;

{ sinq }

procedure TVariationSinq.CalcFunction;
var
  size, sinr, cosr, e1, e2, r: double;
begin
  size := Sqrt(Sqr(FTy^) + Sqr(FTz^));
  SinCos(FTx^, sinr, cosr);
  e1 := Exp(size);
  e2 := Exp(-size);
  // near 0 the plugin divided by nothing
  if size > 1E-12 then r := vvar * cosr * (e1 - e2) / 2 / size else r := vvar * cosr;
  FPx^ := FPx^ + vvar * sinr * (e1 + e2) / 2;
  FPy^ := FPy^ + r * FTy^;
  FPz^ := FPz^ + r * FTz^;
end;

class function TVariationSinq.GetName: string;
begin
  Result := 'sinq';
end;

class function TVariationSinq.GetInstance: TBaseVariation;
begin
  Result := TVariationSinq.Create;
end;

{ blob }

constructor TVariationBlob.Create;
begin
  inherited Create;
  FWaves := Round(2 + 5 * Random);
  FLow := 0.2 + 0.5 * Random;
  FHigh := 0.8 + 0.4 * Random;
end;

function TVariationBlob.Randomize: boolean;
begin
  Put('blob_low', Between(0.2, 0.7));
  Put('blob_high', Between(0.8, 1.2));
  Put('blob_waves', Whole(2, 9));
  Result := true;
end;

procedure TVariationBlob.Prepare;
begin
  half := vvar * (FHigh - FLow) / 2;
  middle := vvar * FLow + half;
end;

procedure TVariationBlob.CalcFunction;
var
  r: double;
begin
  r := middle + half * Sin(FWaves * ArcTan2(FTx^, FTy^));
  FPx^ := FPx^ + r * FTx^;
  FPy^ := FPy^ + r * FTy^;
  FPz^ := FPz^ + vvar * FTz^;
end;

class function TVariationBlob.GetName: string;
begin
  Result := 'blob';
end;

class function TVariationBlob.GetInstance: TBaseVariation;
begin
  Result := TVariationBlob.Create;
end;

function TVariationBlob.GetNrVariables: integer;
begin
  Result := 3;
end;

function TVariationBlob.GetVariableNameAt(const Index: integer): string;
begin
  case Index of
    0: Result := 'blob_low';
    1: Result := 'blob_high';
    2: Result := 'blob_waves';
  else
    Result := '';
  end;
end;

function TVariationBlob.SetVariable(const Name: string; var value: double): boolean;
begin
  Result := true;
  if Name = 'blob_low' then FLow := value
  else if Name = 'blob_high' then FHigh := value
  else if Name = 'blob_waves' then begin
    value := Round(value);
    FWaves := value;
  end
  else Result := false;
end;

function TVariationBlob.GetVariable(const Name: string; var value: double): boolean;
begin
  Result := true;
  if Name = 'blob_low' then value := FLow
  else if Name = 'blob_high' then value := FHigh
  else if Name = 'blob_waves' then value := FWaves
  else Result := false;
end;

function TVariationBlob.ResetVariable(const Name: string): boolean;
begin
  Result := true;
  if Name = 'blob_low' then FLow := 0.5
  else if Name = 'blob_high' then FHigh := 1
  else if Name = 'blob_waves' then FWaves := 5
  else Result := false;
end;

{ perspective }

constructor TVariationPerspective.Create;
begin
  inherited Create;
  FAngle := Random;
  FDist := 2 * Random + 1;
end;

function TVariationPerspective.Randomize: boolean;
begin
  Put('perspective_angle', Between(0, 1));
  Put('perspective_dist', Between(1, 3));
  Result := true;
end;

procedure TVariationPerspective.Prepare;
begin
  vsin := Sin(FAngle * Pi / 2);
  vf := vvar * FDist;
  vfcos := vf * Cos(FAngle * Pi / 2);
end;

procedure TVariationPerspective.CalcFunction;
var
  t: double;
begin
  if FAngle = 0 then begin
    FPx^ := FPx^ + vvar * FTx^;
    FPy^ := FPy^ + vvar * FTy^;
  end
  else begin
    t := FDist - vsin * FTy^;
    if t = 0 then t := EPS;
    FPx^ := FPx^ + vf * FTx^ / t;
    FPy^ := FPy^ + vfcos * FTy^ / t;
  end;
  FPz^ := FPz^ + vvar * FTz^;
end;

class function TVariationPerspective.GetName: string;
begin
  Result := 'perspective';
end;

class function TVariationPerspective.GetInstance: TBaseVariation;
begin
  Result := TVariationPerspective.Create;
end;

function TVariationPerspective.GetNrVariables: integer;
begin
  Result := 2;
end;

function TVariationPerspective.GetVariableNameAt(const Index: integer): string;
begin
  case Index of
    0: Result := 'perspective_angle';
    1: Result := 'perspective_dist';
  else
    Result := '';
  end;
end;

function TVariationPerspective.SetVariable(const Name: string; var value: double): boolean;
begin
  Result := true;
  if Name = 'perspective_angle' then FAngle := value
  else if Name = 'perspective_dist' then FDist := value
  else Result := false;
end;

function TVariationPerspective.GetVariable(const Name: string; var value: double): boolean;
begin
  Result := true;
  if Name = 'perspective_angle' then value := FAngle
  else if Name = 'perspective_dist' then value := FDist
  else Result := false;
end;

function TVariationPerspective.ResetVariable(const Name: string): boolean;
begin
  Result := true;
  if Name = 'perspective_angle' then FAngle := 0
  else if Name = 'perspective_dist' then FDist := 2
  else Result := false;
end;

initialization
  RegisterVariation(TVariationClassLoader.Create(TVariationHeart), true, false);
  RegisterVariation(TVariationClassLoader.Create(TVariationJulia), true, false);
  RegisterVariation(TVariationClassLoader.Create(TVariationBent), true, false);
  RegisterVariation(TVariationClassLoader.Create(TVariationWaves), true, false);
  RegisterVariation(TVariationClassLoader.Create(TVariationPopcorn), true, false);
  RegisterVariation(TVariationClassLoader.Create(TVariationExponential), true, false);
  RegisterVariation(TVariationClassLoader.Create(TVariationPower), true, false);
  RegisterVariation(TVariationClassLoader.Create(TVariationCosine), true, false);
  RegisterVariation(TVariationClassLoader.Create(TVariationRings), true, false);
  RegisterVariation(TVariationClassLoader.Create(TVariationFan), true, false);
  RegisterVariation(TVariationClassLoader.Create(TVariationBlob), true, false);
  RegisterVariation(TVariationClassLoader.Create(TVariationPerspective), true, false);
  RegisterVariation(TVariationClassLoader.Create(TVariationSinq), true, false);
end.
