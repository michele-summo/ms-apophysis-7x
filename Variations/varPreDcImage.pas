{
  pre_dc_image: an image in the fractal. It is not a formula with random values like the others: it is in no group, and
  random flames and mutations do not use it.

  Insert (mode 0): the points do not come from the flame, they are chosen among those of the image, as often as they are
  opaque. The image is where the triangle of the transform is, and moves, turns and bends with it.
  Paint (mode 1): the points stay where they are, and take the colour the image has there.
  The longest side goes from -1 to 1, as the circle that fits in the triangle; the weight makes it larger or smaller.

  No point is calculated where the image is completely transparent: in the first mode they are never chosen, in the
  second the flame goes back and makes another one (see TControlPoint.IteratePictures).

  This program is free software; you can redistribute it and/or modify it under the terms of the
  GNU General Public License as published by the Free Software Foundation; either version 2 of the
  License, or (at your option) any later version.
}
unit varPreDcImage;

{$mode delphi}{$H+}

interface

uses
  BaseVariation, XFormMan, FastRandom, FlameImages;

const
  PICTURE_VARIATION = 'pre_dc_image';
  PICTURE_FILE = PICTURE_VARIATION + '_file';          // the number of the image, see FlameImages

type
  TVariationPreDcImage = class(TBaseVariation)
  private
    FNumber, FSave, FMode, FColors, FSide: integer;
    FX, FY, FAngle: double;
    FRaster: TRaster;
    FKeep: IInterface;
    FRow, FColumn: double;             // pixels for each unit, and the middle
    FMiddleX, FMiddleY: double;
    FSin, FCos: double;
    FInverse: array[0..1, 0..1] of double;
    FChance: TRandomState;             // if the calculation has none
    FFlat: boolean;                    // the triangle has no area: nothing to paint
    function Place(const Name: string): integer;
  public
    constructor Create;

    class function GetName: string; override;
    class function GetInstance: TBaseVariation; override;

    function GetNrVariables: integer; override;
    function GetVariableNameAt(const Index: integer): string; override;
    function SetVariable(const Name: string; var value: double): boolean; override;
    function GetVariable(const Name: string; var value: double): boolean; override;
    function ResetVariable(const Name: string): boolean; override;
    function VariableForFlame(const Name: string): string; override;
    function SetVariableFromFlame(const Name, text: string): boolean; override;
    function IsChoice(const Name: string): boolean; override;
    function UsesPicture: boolean; override;
    function PictureProblem: string; override;

    procedure Prepare; override;
    procedure CalcFunction; override;
  end;

implementation

uses
  Math;

const
  Names: array[0..7] of string = (PICTURE_FILE, 'pre_dc_image_save', 'pre_dc_image_mode', 'pre_dc_image_colors',
    'pre_dc_image_x', 'pre_dc_image_y', 'pre_dc_image_angle', 'pre_dc_image_resolution');

constructor TVariationPreDcImage.Create;
begin
  FSide := SVG_SIDE_DEFAULT;
end;

class function TVariationPreDcImage.GetInstance: TBaseVariation;
begin
  Result := TVariationPreDcImage.Create;
end;

class function TVariationPreDcImage.GetName: string;
begin
  Result := PICTURE_VARIATION;
end;

function TVariationPreDcImage.GetNrVariables: integer;
begin
  Result := Length(Names);
end;

function TVariationPreDcImage.GetVariableNameAt(const Index: integer): string;
begin
  if (Index >= 0) and (Index <= High(Names)) then Result := Names[Index] else Result := '';
end;

function TVariationPreDcImage.Place(const Name: string): integer;
begin
  if (Length(Name) < 14) or (Name[1] <> 'p') or (Name[5] <> 'd') then exit(-1);      // all the variations are asked
  for Result := 0 to High(Names) do
    if Names[Result] = Name then exit;
  Result := -1;
end;

function TVariationPreDcImage.GetVariable(const Name: string; var value: double): boolean;
var
  i: integer;
begin
  i := Place(Name);
  Result := i >= 0;
  case i of
    0: value := FNumber;
    1: value := FSave;
    2: value := FMode;
    3: value := FColors;
    4: value := FX;
    5: value := FY;
    6: value := FAngle;
    7: value := FSide;
  end;
end;

function TVariationPreDcImage.SetVariable(const Name: string; var value: double): boolean;
var
  i: integer;
begin
  i := Place(Name);
  Result := i >= 0;
  if not Result then exit;
  if IsNan(value) or (Abs(value) > 1e9) then value := 0;
  case i of
    0: value := Max(0, Round(value));
    1: value := EnsureRange(Round(value), PICTURE_INSIDE, PICTURE_ABSOLUTE);
    2, 3: value := EnsureRange(Round(value), 0, 1);
    7: value := EnsureRange(Round(value), SVG_SIDE_MIN, SVG_SIDE_MAX);
  end;
  case i of
    0: FNumber := Round(value);
    1: FSave := Round(value);
    2: FMode := Round(value);
    3: FColors := Round(value);
    4: FX := value;
    5: FY := value;
    6: FAngle := value;
    7: FSide := Round(value);
  end;
end;

function TVariationPreDcImage.ResetVariable(const Name: string): boolean;
var
  value: double;
begin
  if Name = Names[7] then value := SVG_SIDE_DEFAULT else value := 0;
  Result := SetVariable(Name, value);
end;

function TVariationPreDcImage.VariableForFlame(const Name: string): string;
begin
  if Name = PICTURE_FILE then Result := PictureText(FNumber, FSave) else Result := inherited VariableForFlame(Name);
end;

function TVariationPreDcImage.SetVariableFromFlame(const Name, text: string): boolean;
begin
  Result := Name = PICTURE_FILE;
  if Result then FNumber := PictureFromFlame(text);
end;

// half way between two of them there is nothing
function TVariationPreDcImage.IsChoice(const Name: string): boolean;
begin
  Result := Place(Name) in [0..3, 7];
end;

function TVariationPreDcImage.UsesPicture: boolean;
var
  keep: IInterface;
begin
  Result := RasterOf(FNumber, FSide, keep) <> nil;
end;

function TVariationPreDcImage.PictureProblem: string;
var
  keep: IInterface;
begin
  Result := '';
  if (FNumber > 0) and (RasterOf(FNumber, FSide, keep) = nil) then Result := FlameImages.PictureProblem(FNumber);
end;

procedure TVariationPreDcImage.Prepare;
var
  size, det: double;
begin
  FRaster := nil;
  FKeep := nil;
  if (vvar = 0) or (FNumber = 0) then exit;
  FRaster := RasterOf(FNumber, FSide, FKeep);
  if FRaster = nil then exit;
  if RandomState = nil then begin
    FChance.Seed;
    RandomState := @FChance;
  end;
  size := Max(FRaster.Width, FRaster.Height) / 2;
  FColumn := size;
  FRow := size;
  FMiddleX := FRaster.Width / 2;
  FMiddleY := FRaster.Height / 2;
  FSin := sin(FAngle * pi / 180);
  FCos := cos(FAngle * pi / 180);
  det := a * d - b * c;
  FFlat := Abs(det) < 1e-30;
  if FFlat then exit;
  FInverse[0, 0] := d / det;
  FInverse[0, 1] := -c / det;
  FInverse[1, 0] := -b / det;
  FInverse[1, 1] := a / det;
end;

procedure TVariationPreDcImage.CalcFunction;
var
  x, y, u, v: double;
  color: TPictureColor;
  opacity: integer;
begin
  if FRaster = nil then exit;
  if FRaster.Empty then begin
    picture.hidden := true;
    exit;
  end;
  if FMode = 0 then begin
    FRaster.Pick(RandomState^, u, v);
    x := (u - FMiddleX) / FColumn * vvar;
    y := (v - FMiddleY) / FRow * vvar;
    color := FRaster.Color(u, v);
    u := FX + x * FCos - y * FSin;
    v := FY + x * FSin + y * FCos;
    FTx^ := a * u + c * v + e;
    FTy^ := b * u + d * v + f;
    FTz^ := 0;
  end
  else begin
    if FFlat then begin
      picture.hidden := true;
      exit;
    end;
    // where the point is in the triangle
    x := FTx^ - e;
    y := FTy^ - f;
    u := FInverse[0, 0] * x + FInverse[0, 1] * y - FX;
    v := FInverse[1, 0] * x + FInverse[1, 1] * y - FY;
    x := (u * FCos + v * FSin) / vvar * FColumn + FMiddleX;
    y := (v * FCos - u * FSin) / vvar * FRow + FMiddleY;
    opacity := 0;
    if (x >= 0) and (y >= 0) and (x < FRaster.Width) and (y < FRaster.Height) then opacity := FRaster.Opacity(Trunc(x), Trunc(y));
    if (opacity = 0) or ((opacity < 255) and (Random * 255 >= opacity)) then begin
      picture.hidden := true;
      exit;
    end;
    color := FRaster.Color(x, y);
  end;
  // the position in the gradient, also for what looks at it, as the reactions of the colours
  self.color^ := 0.299 * color.r + 0.587 * color.g + 0.114 * color.b;
  if FColors = 0 then begin
    picture.r := color.r;
    picture.g := color.g;
    picture.b := color.b;
    picture.colored := true;
  end;
end;

initialization
  RegisterVariation(TVariationClassLoader.Create(TVariationPreDcImage), true, true);
end.
