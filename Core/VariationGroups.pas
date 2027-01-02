{
  The variations in groups, as in the page of the formulas of the web site: the lists of the program are in this order.
  Here are only those inside the program: each plugin says its own group (APO_GROUP in apoplugin.h).

  This program is free software; you can redistribute it and/or modify it under the terms of the
  GNU General Public License as published by the Free Software Foundation; either version 2 of the
  License, or (at your option) any later version.
}
unit VariationGroups;

{$mode delphi}{$H+}

interface

const
  OTHER_VARIATIONS = 10;        // the group of the plugins that do not say theirs

type
  // a variation, or -1 - group for the title of a group
  TGroupedVariations = array of integer;

function GroupOfVariation(const name: string): integer;
function VariationGroupName(group: integer): string;
// all of them, each group after its title and in alphabetical order. The empty groups are not there
function GroupedVariations: TGroupedVariations;
// where a variation comes from: 0 the first ones of Apophysis, 1 the others that are in the program, 2 the plugins,
// 3 those with the formula of an old version (APO_LEGACY)
function VariationKind(variation: integer): integer;
// one that is in no group, and that random flames and mutations do not use: GroupedVariations leaves it out
function StandsAlone(const name: string): boolean;
// for the editor: 'linear' comes first and is in no group, and so the ones that stand alone; in each group the kinds one after the other, or only the names
function EditorVariations(byName: boolean): TGroupedVariations;

implementation

uses
  SysUtils, Classes, Math, XFormMan, varPreDcImage, Translation;

const
  GroupKeys: array[0..OTHER_VARIATIONS] of string = ('linear', 'polar', 'complex', 'julia', 'waves', 'grids', 'shapes', 'blurs', 'depth', 'colour', 'others');

  GroupNames: array[0..OTHER_VARIATIONS - 1] of string = (
    'bent flatten linear post_rotate_x post_rotate_y pre_rotate_x pre_rotate_y pre_zscale ' +
    'pre_ztranslate separation splits zcone zscale ztranslate',
    'blob diamond disc epispiral eyefish fan fan2 heart horseshoe hyperbolic lazysusan log polar ' +
    'polar2 power pre_disc rings rings2 spiral swirl wedge',
    'bipolar bubble cosine curl elliptic escher exponential foci mobius post_curl pre_spherical scry ' +
    'sinq spherical',
    'julia julia3D julia3Dz julian juliascope',
    'auger cylinder pdj popcorn pre_sinusoidal sinusoidal waves waves2',
    'bwraps post_bwraps pre_bwraps rectangles',
    'crop cross loonie ngon post_crop pre_crop',
    'blur blur3D blur_circle blur_pixelize blur_zoom falloff2 gaussian_blur noise post_falloff2 ' +
    'pre_blur pre_falloff2 radial_blur zblur',
    'curl3D hemisphere perspective post_curl3D',
    '');

function GroupOfVariation(const name: string): integer;

  function Find(const s: string): integer;
  var
    i: integer;
    key: string;
  begin
    for Result := 0 to OTHER_VARIATIONS - 1 do
      if Pos(' ' + s + ' ', ' ' + GroupNames[Result] + ' ') > 0 then exit;
    i := GetVariationIndex(s);
    if i >= NumBuiltinVars then begin
      key := GetRegisteredVariation(i - NRLOCVAR).GroupKey;
      for Result := 0 to OTHER_VARIATIONS - 1 do
        if GroupKeys[Result] = key then exit;
    end;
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
  else if GetRegisteredVariation(variation - NRLOCVAR).IsLegacy then Result := 3
  else Result := 2;
end;

function StandsAlone(const name: string): boolean;
begin
  Result := name = PICTURE_VARIATION;
end;

function EditorVariations(byName: boolean): TGroupedVariations;
var
  all: TGroupedVariations;
  i, next, n, first, kind: integer;
begin
  all := GroupedVariations;
  SetLength(Result, Length(all) + NrVar);
  n := 0;
  for i in all do
    if (i >= 0) and (Varnames(i) = 'linear') then begin
      Result[n] := i;
      inc(n);
    end;
  for i := 0 to NrVar - 1 do
    if StandsAlone(Varnames(i)) then begin
      Result[n] := i;
      inc(n);
    end;
  first := 0;
  while first < Length(all) do begin
    Result[n] := all[first];      // the title
    inc(n);
    next := first + 1;
    while (next < Length(all)) and (all[next] >= 0) do inc(next);
    for kind := 0 to IfThen(byName, 0, 3) do
      for i := first + 1 to next - 1 do
        if (byName or (VariationKind(all[i]) = kind)) and (Varnames(all[i]) <> 'linear') then begin
          Result[n] := all[i];
          inc(n);
        end;
    first := next;
  end;
  SetLength(Result, n);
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
    for i := 0 to NrVar - 1 do
      if not StandsAlone(Varnames(i)) then lists[GroupOfVariation(Varnames(i))].AddObject(LowerCase(Varnames(i)), TObject(PtrInt(i)));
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
