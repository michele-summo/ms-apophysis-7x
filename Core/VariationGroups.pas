{
  The variations in groups, as in the page of the formulas of the web site: the lists of the program are in this order.

  This program is free software; you can redistribute it and/or modify it under the terms of the
  GNU General Public License as published by the Free Software Foundation; either version 2 of the
  License, or (at your option) any later version.
}
unit VariationGroups;

{$mode delphi}{$H+}

interface

const
  OTHER_VARIATIONS = 10;        // the group of the plugins that nobody knows

type
  // a variation, or -1 - group for the title of a group
  TGroupedVariations = array of integer;

function GroupOfVariation(const name: string): integer;
function VariationGroupName(group: integer): string;
// all of them, each group after its title and in alphabetical order. The empty groups are not there
function GroupedVariations: TGroupedVariations;
// where a variation comes from: 0 the first ones of Apophysis, 1 the others that are in the program, 2 the plugins
function VariationKind(variation: integer): integer;
// for the editor: 'linear' comes first and is in no group; in each group the kinds one after the other, or only the names
function EditorVariations(byName: boolean): TGroupedVariations;

implementation

uses
  SysUtils, Classes, Math, XFormMan, Translation;

const
  GroupKeys: array[0..OTHER_VARIATIONS] of string = ('linear', 'polar', 'complex', 'julia', 'waves', 'grids', 'shapes', 'blurs', 'depth', 'colour', 'others');

  GroupNames: array[0..OTHER_VARIATIONS - 1] of string = (
    'barycentroid bent bent2 curve expstretch flatten linear polynomial post_mirror post_mirror_x ' +
    'post_mirror_y post_mirror_z post_rotate_x post_rotate_y powscale pre_rotate_x pre_rotate_y ' +
    'pre_zscale pre_ztranslate separation split splits strangelinear2 zcone zscale ztranslate',
    'atan2_spirals blob cardioid collideoscope diamond disc epispiral ex eyefish fan fan2 fdisc fisheye ' +
    'handkerchief heart hole horseshoe hyperbolic idisc invpolar layered_spiral lazysusan lazyTravis log ' +
    'polar polar2 post_log post_polar2 power pre_disc pre_log rings rings2 rosecurve spiral swirl swirl2 ' +
    'target_sp unpolar wedge wedge_sph whorl',
    'bipolar bubble cosine curl curl2 curl_sp deltaA edisc elliptic escher eSwirl expo exponential ' +
    'fibonacci flux foci hypertile hypertile1 hypertile2 jac_asn jac_cn jac_dn jac_sn loq mobius murl ' +
    'murl2 ortho ovoid plusrecip poincare post_curl post_murl post_spherical pre_curl pre_spherical ' +
    'rational3 scry scry2 sinq spherical tan twoface xcurl2 xhyperbol',
    'cpow cpow2 glynnia GlynnSim2 GlynnSim3 julia julia3D julia3Dz julian julian2 julian3 julian3Dx ' +
    'juliaq juliascope juni npolar post_julian2 pow_block wavesn wedge_julia',
    'auger coswrap cylinder cylindroid gdoffs minkowskope oscilloscope oscilloscope2 pdj petal popcorn ' +
    'popcorn2 pre_sinusoidal ripple sigmoid sigmoidxt sinerot sinusgrid sinusoidal stwin synth waves ' +
    'waves2 waves2_wf waves2b',
    'boarders boarders2 bwrands bwraps cell checkers checks dc_boarders dc_carpet dc_gridout gridout ' +
    'hexes modulus octapol post_bwraps post_stripfit pre_boarders2 pre_bwraps rectangles scrambly stripes ' +
    'stripfit tri_boarders2 Truchet truc_eralex1 truc_eralex2 xtrb',
    'asteria bcircle butterfly circlize circlize2 crop cross loonie loonie2 loonie3 ms_hole ms_ngon ' +
    'ms_ngon_grid ms_parchment ngon polygonal post_circlecrop post_crop pre_circlecrop pre_crop rosoni ' +
    'sinusoidalxy sinusoidalxz sinusoidalyz star SuperShape3d xheart',
    'blur blur3D blur_circle blur_linear blur_pixelize blur_square blur_zoom circleblur crackle falloff ' +
    'falloff2 falloff3 farblur gaussian_blur ms_starblur noise pie post_falloff2 post_falloff3 post_rblur ' +
    'post_stun pre_blur pre_falloff2 pre_falloff3 pre_xfalloff2 radial_blur sineblur starblur zblur',
    'curl3D extrude hemisphere perspective poincare3D post_curl3D post_depth psphere sph3D Spherical3D ' +
    'SPS',
    'dc_bubble dc_cube dc_linear dc_mandelbrot dc_triangle dc_ztransl post_dcztransl pre_dcztransl');

function GroupOfVariation(const name: string): integer;

  function Find(const s: string): integer;
  begin
    for Result := 0 to OTHER_VARIATIONS - 1 do
      if Pos(' ' + s + ' ', ' ' + GroupNames[Result] + ' ') > 0 then exit;
    Result := OTHER_VARIATIONS;
  end;

begin
  Result := Find(name);
  // one that is done before or after is with that from which it comes
  if (Result = OTHER_VARIATIONS) and (Copy(name, 1, 4) = 'pre_') then Result := Find(Copy(name, 5, MaxInt));
  if (Result = OTHER_VARIATIONS) and (Copy(name, 1, 5) = 'post_') then Result := Find(Copy(name, 6, MaxInt));
end;

function VariationGroupName(group: integer): string;
begin
  Result := TextByKey('variation-group-' + GroupKeys[group]);
end;

function VariationKind(variation: integer): integer;
begin
  if variation < NRLOCVAR then Result := 0
  else if variation < NumBuiltinVars then Result := 1
  else Result := 2;
end;

function EditorVariations(byName: boolean): TGroupedVariations;
var
  all: TGroupedVariations;
  i, next, n, first, kind: integer;
begin
  all := GroupedVariations;
  SetLength(Result, Length(all));
  n := 0;
  for i in all do
    if (i >= 0) and (Varnames(i) = 'linear') then begin
      Result[n] := i;
      inc(n);
    end;
  first := 0;
  while first < Length(all) do begin
    Result[n] := all[first];      // the title
    inc(n);
    next := first + 1;
    while (next < Length(all)) and (all[next] >= 0) do inc(next);
    for kind := 0 to IfThen(byName, 0, 2) do
      for i := first + 1 to next - 1 do
        if (byName or (VariationKind(all[i]) = kind)) and (Varnames(all[i]) <> 'linear') then begin
          Result[n] := all[i];
          inc(n);
        end;
    first := next;
  end;
end;

// the same order on every system: the one of TStringList changes with the language
function ByText(list: TStringList; a, b: integer): integer;
begin
  Result := CompareText(list[a], list[b]);
end;

function GroupedVariations: TGroupedVariations;
var
  lists: array[0..OTHER_VARIATIONS] of TStringList;
  g, i, n: integer;
begin
  for g := 0 to High(lists) do lists[g] := TStringList.Create;
  try
    for i := 0 to NrVar - 1 do lists[GroupOfVariation(Varnames(i))].AddObject(LowerCase(Varnames(i)), TObject(PtrInt(i)));
    SetLength(Result, NrVar + Length(lists));
    n := 0;
    for g := 0 to High(lists) do begin
      if lists[g].Count = 0 then continue;
      lists[g].CustomSort(@ByText);
      Result[n] := -1 - g;
      inc(n);
      for i := 0 to lists[g].Count - 1 do begin
        Result[n] := PtrInt(lists[g].Objects[i]);
        inc(n);
      end;
    end;
    SetLength(Result, n);
  finally
    for g := 0 to High(lists) do lists[g].Free;
  end;
end;

end.
