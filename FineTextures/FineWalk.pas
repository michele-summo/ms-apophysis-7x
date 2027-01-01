{
  The points of a flame calculated on many at a time: see FineTextures.

  Instead of one point that goes on and on, many of them go on together. At each step each of them chooses its next
  transform, as always; then those with the same transform are calculated in one go. Every one of them follows the same
  rules as the single point, so the picture is the same.

  This program is free software; you can redistribute it and/or modify it under the terms of the
  GNU General Public License as published by the Free Software Foundation; either version 2 of the
  License, or (at your option) any later version.
}
unit FineWalk;

{$mode delphi}{$H+}

interface

uses
  ControlPoint, XForm, FineTextures;

type
  TFineWalk = class
  private
    cp: TControlPoint;
    FTransforms, FMany, FCount, FAt, FCalls, FNext, FRestarts, FAlone: integer;
    FDeep: boolean;
    FPlace, FSeen: array of double;      // x, y, z and color of the points, one after the other, MOST of each
    FLast: array of byte;                // their last transform; FTransforms: nowhere
    FIndex, FStart, FWrong, FAll: array of integer;
    FTable: array of byte;
    FOpacity: array of double;
    FCamera: array[0..10] of double;
    FMemory: pointer;
    b: PFineBlock;

    function Start(w: integer): boolean;
    procedure Begin_(w: integer);
    procedure Again(w: integer; xf: TXForm);
    procedure Step(first, stop: integer);
    procedure Settle(first, stop: integer);
    procedure Look;
    procedure Grow;
  public
    constructor Create(flame: TControlPoint);      // prepared
    destructor Destroy; override;
    procedure Points(count: integer; place: PCPPoint);

    property Alone: integer read FAlone;           // steps made by the ordinary formulas because of their values
    class function Useful(flame: TControlPoint): boolean;
  end;

implementation

uses
  SysUtils, Math, FastRandom;

const
  MOST = 2048;            // points that go on together
  FEW = 128;              // to begin with: the small previews need few points
  MAX_RESTARTS = 100;     // for each request, as in TControlPoint.IterateXYC
  LIFE = 10000;           // steps, then another one starts elsewhere
  TURN = 32;
  NOWHERE = 1E200;        // invisible

class function TFineWalk.Useful(flame: TControlPoint): boolean;
var
  i: integer;
begin
  Result := false;
  if FineTexturesWork then
    for i := 0 to flame.NumXForms - 1 do
      if (flame.xform[i].IsFine > 0) and (flame.xform[i].density > 0) then exit(true);
end;

constructor TFineWalk.Create(flame: TControlPoint);
var
  i, k: integer;
  xf: TXForm;
begin
  cp := flame;
  FTransforms := cp.NumXForms;
  GetMem(FMemory, SizeOf(TFineBlock) + 64);
  b := PFineBlock((PtrUInt(FMemory) + 63) and not PtrUInt(63));
  FillChar(b^, SizeOf(b^), 0);
  for i := 0 to 3 do
    for k := 0 to 7 do
      b.s[i, k] := uint64(cp.Chance.Below(MaxInt)) shl 33 xor uint64(cp.Chance.Below(MaxInt)) shl 11 xor uint64(cp.Chance.Below(MaxInt)) or 1;
  SetLength(FPlace, 4 * MOST);
  SetLength(FSeen, 4 * MOST);
  SetLength(FLast, MOST);
  SetLength(FIndex, MOST);
  SetLength(FWrong, MOST);
  SetLength(FAll, MOST);
  for i := 0 to MOST - 1 do FAll[i] := i;
  SetLength(FStart, FTransforms + 2);
  SetLength(FOpacity, FTransforms + 1);
  SetLength(FTable, (FTransforms + 1) * FINE_ROW);
  for i := 0 to FTransforms - 1 do begin
    FOpacity[i] := cp.xform[i].transOpacity;
    for k := 0 to FINE_ROW - 1 do begin
      xf := cp.xform[i].PropTable[k];
      if xf = cp.invalidXform then FTable[i * FINE_ROW + k] := FTransforms else FTable[i * FINE_ROW + k] := xf.number;
    end;
  end;
  FillChar(FTable[FTransforms * FINE_ROW], FINE_ROW, FTransforms);
  for i := 0 to 2 do
    for k := 0 to 2 do FCamera[3 * i + k] := cp.CameraMatrix[i, k];
  FCamera[9] := cp.cameraZpos;
  FCamera[10] := cp.cameraPersp;
  FDeep := cp.cameraDOF <> 0;
end;

destructor TFineWalk.Destroy;
begin
  if FMemory <> nil then FreeMem(FMemory);
  inherited;
end;

// where nothing is known yet
procedure TFineWalk.Begin_(w: integer);
begin
  FPlace[w] := 2 * cp.Chance.Real - 1;
  FPlace[MOST + w] := 2 * cp.Chance.Real - 1;
  FPlace[2 * MOST + w] := 0;
  FPlace[3 * MOST + w] := cp.Chance.Real;
  FLast[w] := 0;
end;

function HasValue(const p: TCPPoint): boolean; inline;
begin
  Result := (Abs(p.x) <= MaxDouble) and (Abs(p.y) <= MaxDouble) and (Abs(p.z) <= MaxDouble) and (Abs(p.c) <= MaxDouble);
end;

// by the ordinary formulas, after one that ended where they have no value; false: nowhere
function TFineWalk.Start(w: integer): boolean;
var
  i: integer;
  p: TCPPoint;
  xf: TXForm;
begin
  Result := false;
  while FRestarts < MAX_RESTARTS do begin
    Inc(FRestarts);
    p.x := 2 * cp.Chance.Real - 1;
    p.y := 2 * cp.Chance.Real - 1;
    p.z := 0;
    p.c := cp.Chance.Real;
    p.o := 0;
    try
      xf := cp.xform[0];
      for i := 0 to FUSE do begin
        xf := xf.PropTable[cp.Chance.Below(PROP_TABLE_SIZE)];
        xf.NextPoint(p);
      end;
      if not HasValue(p) then continue;      // where the exceptions are not active
      FPlace[w] := p.x;
      FPlace[MOST + w] := p.y;
      FPlace[2 * MOST + w] := p.z;
      FPlace[3 * MOST + w] := p.c;
      FLast[w] := xf.number;
      exit(true);
    except
      on EMathError do ;
    end;
  end;
  FPlace[w] := NOWHERE;
  FPlace[MOST + w] := NOWHERE;
  FPlace[2 * MOST + w] := 0;
  FPlace[3 * MOST + w] := 0;
  FLast[w] := FTransforms;
end;

// one step by the ordinary formulas
procedure TFineWalk.Again(w: integer; xf: TXForm);
var
  p: TCPPoint;
begin
  p.x := FPlace[w];
  p.y := FPlace[MOST + w];
  p.z := FPlace[2 * MOST + w];
  p.c := FPlace[3 * MOST + w];
  try
    xf.NextPoint(p);
    if HasValue(p) then begin
      FPlace[w] := p.x;
      FPlace[MOST + w] := p.y;
      FPlace[2 * MOST + w] := p.z;
      FPlace[3 * MOST + w] := p.c;
    end
    else Start(w);
  except
    on EMathError do Start(w);
  end;
end;

procedure TFineWalk.Step(first, stop: integer);
var
  t, i, n, at, wrong: integer;
  xf: TXForm;
  good: boolean;
begin
  FineDeal(b, @FTable[0], @FLast[0], first, stop, @FIndex[0], @FStart[0], FTransforms + 1);
  for t := 0 to FTransforms - 1 do begin
    xf := cp.xform[t];
    at := FStart[t];
    while at < FStart[t + 1] do begin
      n := Min(FINE_BLOCK, FStart[t + 1] - at);
      if xf.IsFine > 0 then begin
        FineTake(b, @FPlace[0], MOST, @FIndex[at], n);
        try
          good := xf.NextPoints(b, n);
        except
          on EMathError do good := false;
        end;
        if good then begin
          wrong := FinePut(b, @FPlace[0], MOST, @FIndex[at], n, @FWrong[0]);
          for i := 0 to wrong - 1 do Again(FWrong[i], xf);
          Inc(FAlone, wrong);
        end
        else begin
          for i := at to at + n - 1 do Again(FIndex[i], xf);
          Inc(FAlone, n);
        end;
      end
      else
        for i := at to at + n - 1 do Again(FIndex[i], xf);
      Inc(at, n);
    end;
  end;
  // the transform after which nothing can come: as after a point without value
  for i := FStart[FTransforms] to FStart[FTransforms + 1] - 1 do
    if FPlace[FIndex[i]] <> NOWHERE then Start(FIndex[i]);
end;

// new ones, until they are on the flame
procedure TFineWalk.Settle(first, stop: integer);
var
  i: integer;
begin
  for i := first to stop - 1 do Begin_(i);
  for i := 0 to FUSE do Step(first, stop);
end;

procedure TFineWalk.Grow;
var
  old: integer;
begin
  old := FMany;
  case FCalls of
    0: FMany := FEW;
    3: FMany := 4 * FEW;
    16: FMany := MOST;
  end;
  if FMany > old then Settle(old, FMany);
end;

// the final transform
procedure TFineWalk.Look;
var
  at, n, i, wrong: integer;
  good: boolean;
  xf: TXForm;

  procedure One(w: integer);
  var
    p, q: TCPPoint;
  begin
    p.x := FPlace[w];
    p.y := FPlace[MOST + w];
    p.z := FPlace[2 * MOST + w];
    p.c := FPlace[3 * MOST + w];
    try
      if p.x = NOWHERE then q := p else xf.NextPointTo(p, q);
    except
      on EMathError do begin
        q := p;
        q.x := NOWHERE;
      end;
    end;
    FSeen[w] := q.x;
    FSeen[MOST + w] := q.y;
    FSeen[2 * MOST + w] := q.z;
    FSeen[3 * MOST + w] := q.c;
  end;

begin
  xf := cp.finalXform;
  at := 0;
  while at < FCount do begin
    n := Min(FINE_BLOCK, FCount - at);
    good := false;
    if xf.IsFine > 0 then begin
      FineTake(b, @FPlace[0], MOST, @FAll[at], n);
      try
        good := xf.NextPoints(b, n);
      except
        on EMathError do ;
      end;
    end;
    if good then begin
      wrong := FinePut(b, @FSeen[0], MOST, @FAll[at], n, @FWrong[0]);
      for i := 0 to wrong - 1 do One(FWrong[i]);
    end
    else
      for i := at to at + n - 1 do One(i);
    Inc(at, n);
  end;
end;

procedure TFineWalk.Points(count: integer; place: PCPPoint);
var
  i, n: integer;
  from: PDouble;
  p: PCPPoint;
begin
  FRestarts := 0;
  Grow;
  Inc(FCalls);
  // one that is in a part of the flame from which there is no way out must leave its place to others
  if FCalls mod TURN = 0 then begin
    n := Max(1, TURN * count div LIFE);
    if FNext + n > FMany then FNext := 0;
    Settle(FNext, Min(FMany, FNext + n));
    Inc(FNext, n);
  end;
  for i := 0 to FMany - 1 do
    if FPlace[i] = NOWHERE then
      if not Start(i) then break;

  while count > 0 do begin
    if FAt >= FCount then begin
      Step(0, FMany);
      FCount := FMany;
      FAt := 0;
      if cp.useFinalXform then Look;
    end;
    n := Min(count, FCount - FAt);
    if cp.useFinalXform then from := @FSeen[FAt] else from := @FPlace[FAt];
    if FDeep then begin
      p := place;
      for i := 0 to n - 1 do begin
        p.x := from[i];
        p.y := from[MOST + i];
        p.z := from[2 * MOST + i];
        p.c := from[3 * MOST + i];
        p.o := FOpacity[FLast[FAt + i]];
        p.g := FLast[FAt + i];
        try
          cp.ProjectionFunc(p);
        except
          on EMathError do p.x := NOWHERE;
        end;
        if not ((Abs(p.x) < 1e100) and (Abs(p.y) < 1e100) and (Abs(p.z) < 1e100)) then begin
          p.x := 1e100;
          p.y := 1e100;
          p.z := 0;
          p.o := 0;
        end;
        Inc(p);
      end;
    end
    else
      FineLook(from, MOST, @FLast[FAt], @FOpacity[0], @FCamera[0], place, n);
    Inc(place, n);
    Inc(FAt, n);
    Dec(count, n);
  end;
end;

end.
