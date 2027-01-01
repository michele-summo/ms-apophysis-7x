{
  Random numbers for the calculation of the points.

  System.Random has one state for the whole program: with more than one thread they wait for each other,
  and two can receive the same number. Here each calculation has its own state (xoroshiro128+), which
  is also faster. What must be repeatable, such as the random flames, keeps using RandSeed.

  This program is free software; you can redistribute it and/or modify it under the terms of the
  GNU General Public License as published by the Free Software Foundation; either version 2 of the
  License, or (at your option) any later version.
}
unit FastRandom;

{$mode delphi}{$H+}{$inline on}

interface

type
  PRandomState = ^TRandomState;
  TRandomState = record
  private
    a, b: uint64;
    function Next: uint64; inline;
  public
    procedure Seed;                               // different at each call
    function Real: double; inline;                // from 0 to 1, excluded
    function Below(n: integer): integer; inline;  // from 0 to n-1
  end;

implementation

uses
  SysUtils;

var
  Seeds: longint = 0;

{$push}{$Q-}{$R-}
procedure TRandomState.Seed;
var
  x: uint64;

  function Mixed: uint64;      // splitmix64
  begin
    x := x + uint64($9E3779B97F4A7C15);
    Result := x;
    Result := (Result xor (Result shr 30)) * uint64($BF58476D1CE4E5B9);
    Result := (Result xor (Result shr 27)) * uint64($94D049BB133111EB);
    Result := Result xor (Result shr 31);
  end;

begin
  x := uint64(InterlockedIncrement(Seeds)) shl 40 xor GetTickCount64 xor uint64(Trunc(Frac(Now) * 86400000)) shl 20
    xor uint64(GetProcessID) shl 48;
  a := Mixed;
  b := Mixed or 1;     // both zero would stay so
end;

function TRandomState.Next: uint64;
var
  c: uint64;
begin
  Result := a + b;
  c := b xor a;
  a := RolQWord(a, 24) xor c xor (c shl 16);
  b := RolQWord(c, 37);
end;

function TRandomState.Real: double;
begin
  Result := int64(Next shr 11) * (1 / 9007199254740992);
end;

function TRandomState.Below(n: integer): integer;
begin
  Result := ((Next shr 32) * uint64(n)) shr 32;
end;
{$pop}

end.
