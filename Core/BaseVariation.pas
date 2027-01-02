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

unit BaseVariation;

{$inline on}
interface

uses
  FastRandom;

type
  TCalcFunction = procedure of object;

  // what a variation that takes the colours from an image says of the point, see varPreDcImage
  TPicturePoint = record
    r, g, b: single;       // 0 to 1
    colored: boolean;      // they are to be used, instead of the gradient
    hidden: boolean;       // nothing can be seen there: no such point
  end;
  PPicturePoint = ^TPicturePoint;

type
  TBaseVariation = class

  protected
    procedure CalcFunction; virtual; abstract;

    // these hide those of the system in all the descendants; without a calculation they are the same
    function Random: double; overload; inline;
    function Random(n: integer): integer; overload; inline;

    // for Randomize: values with three decimals, whole numbers, one sign or the other, x with probability p
    function Between(low, high: double): double;
    function Whole(low, high: integer): integer;
    function Signed(low, high: double): double;
    function SignedWhole(low, high: integer): integer;
    function Either(p, x, y: double): double;
    procedure Put(const Name: string; value: double);

  public
    RandomState: PRandomState;   // of the calculation, set by the transform
    vvar:  double;
    FTx, FTy: ^double;
    FPx, FPy: ^double;
    FTz, FPz: ^double;

    // more params :)
    color : ^double;
    a, b, c, d, e, f : double;
    picture: PPicturePoint;

    class function GetName: string; virtual; abstract;
    class function GetInstance: TBaseVariation; virtual; abstract;

    function GetNrVariables: integer; virtual;
    function GetVariableNameAt(const Index: integer): string; virtual;

    function GetVariable(const Name: string; var Value: double): boolean; virtual;
    function SetVariable(const Name: string; var Value: double): boolean; virtual;
    function ResetVariable(const Name: string): boolean; virtual;

    function GetVariableStr(const Name: string): string; virtual;
    function SetVariableStr(const Name: string; var strValue: string): boolean; virtual;

    // the value as it is written in the files of the flames, and read there. False: it is a number like the others
    function VariableForFlame(const Name: string): string; virtual;
    function SetVariableFromFlame(const Name, text: string): boolean; virtual;
    // one of some values, which cannot be mixed
    function IsChoice(const Name: string): boolean; virtual;

    // the points have a colour that is not in the gradient, or may be refused
    function UsesPicture: boolean; virtual;
    function PictureProblem: string; virtual;      // for the user, empty if there is none

    // Gives the parameters random values which make sense for the formula; false if the variation does not know them
    function Randomize: boolean; virtual;

    procedure Prepare; virtual;

    procedure GetCalcFunction(var Delphi_Suxx: TCalcFunction); virtual;
  end;

  TBaseVariationClass = class of TBaseVariation;

type
  TVariationLoader = class
  public
    Supports3D, SupportsDC : boolean;

    function GetName: string; virtual; abstract;
    function GetInstance: TBaseVariation; virtual; abstract;
    function GetNrVariables: integer; virtual; abstract;
    function GetVariableNameAt(const Index: integer): string; virtual; abstract;
    function CanRandomize: boolean; virtual;   // see TBaseVariation.Randomize
    function GroupKey: string; virtual;        // what a plugin says of itself, see VariationGroups
    function IsLegacy: boolean; virtual;       // the formula of an old version, for the flames of then
  end;

type
  TVariationClassLoader = class (TVariationLoader)
  public
    constructor Create(varClass : TBaseVariationClass);
    function GetName: string; override;
    function GetInstance: TBaseVariation; override;
    function GetNrVariables: integer; override;
    function GetVariableNameAt(const Index: integer): string; override;
    function CanRandomize: boolean; override;

  private
    VariationClass : TBaseVariationClass;
  end;

function fmod(x, y: double) : double;

implementation

uses SysUtils;

function fmod(x, y: double) : double;
begin
  Result := frac(x / y) * y;
end;

{ TBaseVariation }

function TBaseVariation.Random: double;
begin
  if RandomState <> nil then Result := RandomState.Real
  else Result := System.Random;
end;

function TBaseVariation.Random(n: integer): integer;
begin
  if RandomState <> nil then Result := RandomState.Below(n)
  else Result := System.Random(n);
end;

///////////////////////////////////////////////////////////////////////////////
// the numbers of the system: those of a calculation belong to its thread
function TBaseVariation.Between(low, high: double): double;
begin
  Result := Round((low + (high - low) * System.Random) * 1000) / 1000;
end;

function TBaseVariation.Whole(low, high: integer): integer;
begin
  Result := low + System.Random(high - low + 1);
end;

function TBaseVariation.Signed(low, high: double): double;
begin
  Result := (System.Random(2) * 2 - 1) * Between(low, high);
end;

function TBaseVariation.SignedWhole(low, high: integer): integer;
begin
  Result := (System.Random(2) * 2 - 1) * Whole(low, high);
end;

function TBaseVariation.Either(p, x, y: double): double;
begin
  if System.Random < p then Result := x else Result := y;
end;

procedure TBaseVariation.Put(const Name: string; value: double);
begin
  SetVariable(Name, value);
end;

function TBaseVariation.Randomize: boolean;
begin
  Result := false;
end;


///////////////////////////////////////////////////////////////////////////////
function TBaseVariation.GetNrVariables: integer;
begin
  Result := 0;
end;

///////////////////////////////////////////////////////////////////////////////
function TBaseVariation.GetVariable(const Name: string; var value: double): boolean;
begin
  Result := False;
end;

function TBaseVariation.SetVariable(const Name: string; var value: double): boolean;
begin
  Result := False;
end;

function TBaseVariation.ResetVariable(const Name: string): boolean;
var
  zero: double;
begin
  zero := 0;
  Result := SetVariable(Name, zero);
end;

///////////////////////////////////////////////////////////////////////////////
function TBaseVariation.GetVariableStr(const Name: string): string;
var
  value: double;
begin
  if GetVariable(Name, value) then
    Result := Format('%.6g', [value])
  else
    Result := '';
end;

function TBaseVariation.SetVariableStr(const Name: string; var strValue: string): boolean;
var
  v, oldv: double;
begin
  if GetVariable(Name, oldv) then begin
    try
      v := StrToFloat(strValue);
      SetVariable(Name, v);
    except
      v := oldv;
    end;
    strValue := Format('%.6g', [v]);
    Result := true;
  end
  else Result := false;
end;

function TBaseVariation.VariableForFlame(const Name: string): string;
begin
  Result := GetVariableStr(Name);
end;

function TBaseVariation.SetVariableFromFlame(const Name, text: string): boolean;
begin
  Result := false;
end;

function TBaseVariation.IsChoice(const Name: string): boolean;
begin
  Result := false;
end;

function TBaseVariation.UsesPicture: boolean;
begin
  Result := false;
end;

function TBaseVariation.PictureProblem: string;
begin
  Result := '';
end;

///////////////////////////////////////////////////////////////////////////////
function TBaseVariation.GetVariableNameAt(const Index: integer): string;
begin
  Result := ''
end;

///////////////////////////////////////////////////////////////////////////////
procedure TBaseVariation.Prepare;
begin
end;

///////////////////////////////////////////////////////////////////////////////
procedure TBaseVariation.GetCalcFunction(var Delphi_Suxx: TCalcFunction);
begin
  Delphi_Suxx := CalcFunction;   // -X- lol
end;

///////////////////////////////////////////////////////////////////////////////
function TVariationLoader.CanRandomize: boolean;
begin
  Result := false;
end;

function TVariationLoader.GroupKey: string;
begin
  Result := '';
end;

function TVariationLoader.IsLegacy: boolean;
begin
  Result := false;
end;

{ TVariationClassLoader }

function TVariationClassLoader.CanRandomize: boolean;
var
  v: TBaseVariation;
begin
  v := GetInstance;
  Result := v.Randomize;
  v.Free;
end;

constructor TVariationClassLoader.Create(varClass : TBaseVariationClass);
begin
  VariationClass := varClass;
end;

function TVariationClassLoader.GetName: string;
begin
  Result := VariationClass.GetName();
end;

function TVariationClassLoader.GetInstance: TBaseVariation;
begin
  Result := VariationClass.GetInstance();
end;

function TVariationClassLoader.GetNrVariables: integer;
var
  hack : TBaseVariation;
begin
  hack := GetInstance();
  Result := hack.GetNrVariables();
  hack.Free();
end;

function TVariationClassLoader.GetVariableNameAt(const Index: integer): string;
var
  hack : TBaseVariation;
begin
  hack := GetInstance();
  Result := hack.GetVariableNameAt(Index);
  hack.Free();
end;

end.
