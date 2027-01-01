{
  Functions of the C library in place of those of Free Pascal, which on 64 bits are much slower: on Linux
  a power takes 30 ns instead of 380. They have the same names: it is enough to put this unit after
  Math in the uses clause. The results differ by the last digit at most.

  This program is free software; you can redistribute it and/or modify it under the terms of the
  GNU General Public License as published by the Free Software Foundation; either version 2 of the
  License, or (at your option) any later version.
}
unit FastMath;

{$mode delphi}{$H+}{$inline on}

interface

const
  C_LIBRARY = {$ifdef MSWINDOWS}'msvcrt.dll'{$else}'m'{$endif};

function Sin(x: double): double; cdecl; external C_LIBRARY name 'sin';
function Cos(x: double): double; cdecl; external C_LIBRARY name 'cos';
function Exp(x: double): double; cdecl; external C_LIBRARY name 'exp';
function Ln(x: double): double; cdecl; external C_LIBRARY name 'log';
function Log10(x: double): double; cdecl; external C_LIBRARY name 'log10';
function Power(base, exponent: double): double; cdecl; external C_LIBRARY name 'pow';
function ArcTan2(y, x: double): double; cdecl; external C_LIBRARY name 'atan2';

procedure SinCos(x: double; out s, c: double); overload; inline;
{$ifdef FPC_HAS_TYPE_EXTENDED}
procedure SinCos(x: double; out s, c: extended); overload; inline;
{$endif}

implementation

{$ifndef MSWINDOWS}
procedure c_sincos(x: double; out s, c: double); cdecl; external C_LIBRARY name 'sincos';
{$endif}

procedure SinCos(x: double; out s, c: double);
begin
  {$ifdef MSWINDOWS}
  s := Sin(x);
  c := Cos(x);
  {$else}
  c_sincos(x, s, c);
  {$endif}
end;

{$ifdef FPC_HAS_TYPE_EXTENDED}
procedure SinCos(x: double; out s, c: extended);
var
  a, b: double;
begin
  SinCos(x, a, b);
  s := a;
  c := b;
end;
{$endif}

end.
