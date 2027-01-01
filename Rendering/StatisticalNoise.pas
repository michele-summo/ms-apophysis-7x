{
  Noise reduction that knows how much noise there is.

  Each pixel is a number of points that have fallen there, and the noise of a number of points is known: its variance is
  the number itself. Two places whose difference is what the lot alone would make are the same place, seen twice, and
  their points can be put together; where the difference is larger it is a detail, and it stays. Therefore the same
  strength is good for the dense parts and for the empty ones, for a draft and for a long render.

  Around each pixel the places that look alike are searched, comparing the small squares around them: how many points
  there are, through a root that makes their noise the same everywhere, and their colours. The first time the squares are
  compared through a mean of 3x3 pixels; the second one through the first result. What does not find anything alike is
  spread as the adaptive density does. All of it is done on the picture reduced to a half and to a quarter too: the slow
  shades, that no small window can see, come from there.

  It works on the counters, by rows of the picture that need a limited memory. With the parts of the points that belong to
  each group, all of them follow the total and remain its parts.

  This program is free software; you can redistribute it and/or modify it under the terms of the GNU General Public License
  as published by the Free Software Foundation; either version 2 of the License, or (at your option) any later version.
}
unit StatisticalNoise;

{$mode delphi}{$H+}{$pointermath on}{$modeswitch nestedprocvars}

interface

uses
  RenderingCommon, NoiseReduction;

// "noise" has the amount already in its parameters. The buckets are changed in place, and the parts with them
procedure ReduceByStatistics(buckets: TBucketArray; const parts: array of TBucketArray; const guide: TDepthGuide; width, height: integer;
  const noise: TNoiseSettings; oversample, threads: integer);

implementation

uses
  Classes, SysUtils, Math, WinCompat, CpuLimit;

const
  AT_ONCE = 1500000;       // pixels, without those around them
  ALIGN = 8;               // rows: the reduced pictures must be the same in every piece of the picture
  SMALLEST = 24;           // side of a picture that is not reduced any more
  FAR_AWAY = 1e6;
  ALONE = 1 / 16;          // how much a pixel alone counts, compared with its square
  FEW = 4;                 // pixels put together that are enough: with less of them the points are spread
  WIDEST = 10;             // pixels, for those

type
  TPlane = array of single;       // four numbers for each pixel: red, green, blue, points. Or only one
  TPlanes = array of TPlane;      // the total, and then the parts
  TThreads = array of TThread;

  TWork = class
    w, h, reach, patch: integer;
    strength: single;                     // square of it
    guide: TPlane;                        // what is compared: all the reds, all the greens, the blues, the points
    groups: TPlanes;                      // the points of each group, as in the guide: they have to be alike too
    noise: TPlane;                        // its variance: 1 is that of the points of a pixel
    source, target: TPlanes;
    total: TPlane;                        // of the weights
    left: TPlane;                         // how much of the noise remains: 1 where nothing was alike
    mean, spread: TPlane;                 // distances; nil: 2D
    tolerance: single;
  end;

  TBand = class(TThread)
    work: TWork;
    first, last: integer;                 // last is excluded
    constructor Create(AWork: TWork; AFirst, ALast: integer);
    procedure Execute; override;
  end;

constructor TBand.Create(AWork: TWork; AFirst, ALast: integer);
begin
  inherited Create(true);
  work := AWork;
  first := AFirst;
  last := ALast;
end;

procedure RunThem(const threads: TThreads);
var
  i: integer;
  problem: string;
begin
  problem := '';
  for i := 0 to High(threads) do threads[i].Start;
  for i := 0 to High(threads) do begin
    WaitOnly(threads[i]);
    if (threads[i].FatalException is Exception) and (problem = '') then problem := Exception(threads[i].FatalException).Message;
    threads[i].Free;
  end;
  if problem <> '' then raise Exception.Create('noise reduction: ' + problem);
end;

type
  TRowsWork = procedure(first, last: integer) is nested;

  TRowsThread = class(TThread)
    what: TRowsWork;
    first, last: integer;
    procedure Execute; override;
  end;

procedure TRowsThread.Execute;
begin
  what(first, last);
end;

// The rows from "first" on, "last" excluded, shared among the threads: each one has some that follow each other
procedure ForRows(first, last, threads: integer; what: TRowsWork);
var
  list: TThreads;
  one: TRowsThread;
  i, n: integer;
begin
  n := (last - first) div 16;
  if n > threads then n := threads;
  if n <= 1 then begin
    if last > first then what(first, last);
    exit;
  end;
  SetLength(list, n);
  for i := 0 to n - 1 do begin
    one := TRowsThread.Create(true);
    one.what := what;
    one.first := first + int64(last - first) * i div n;
    one.last := first + int64(last - first) * (i + 1) div n;
    list[i] := one;
  end;
  RunThem(list);
end;

///////////////////////////////////////////////////////////////////////////////
//  Rows of numbers, four at a time where the processor can
///////////////////////////////////////////////////////////////////////////////

{$ifdef CPUX86_64}{$asmmode intel}{$define FOUR}{$endif}

// target := target + source
procedure AddRow(target, source: PSingle; n: PtrInt);
var
  x, done: PtrInt;
begin
  done := 0;
  {$ifdef FOUR}
  done := n and not 3;
  if done > 0 then
    asm
      mov rax, target
      mov rdx, source
      mov rcx, done
      shl rcx, 2
      add rax, rcx
      add rdx, rcx
      neg rcx
    @next:
      movups xmm0, [rax + rcx]
      movups xmm1, [rdx + rcx]
      addps xmm0, xmm1
      movups [rax + rcx], xmm0
      add rcx, 16
      jnz @next
    end ['rax', 'rcx', 'rdx', 'xmm0', 'xmm1'];
  {$endif}
  for x := done to n - 1 do target[x] := target[x] + source[x];
end;

// target := target * factor
procedure ScaleRow(target, factor: PSingle; n: PtrInt);
var
  x, done: PtrInt;
begin
  done := 0;
  {$ifdef FOUR}
  done := n and not 3;
  if done > 0 then
    asm
      mov rax, target
      mov rdx, factor
      mov rcx, done
      shl rcx, 2
      add rax, rcx
      add rdx, rcx
      neg rcx
    @next:
      movups xmm0, [rax + rcx]
      movups xmm1, [rdx + rcx]
      mulps xmm0, xmm1
      movups [rax + rcx], xmm0
      add rcx, 16
      jnz @next
    end ['rax', 'rcx', 'rdx', 'xmm0', 'xmm1'];
  {$endif}
  for x := done to n - 1 do target[x] := target[x] * factor[x];
end;

type
  TFour = array[0..3] of single;

procedure Fill(out f: TFour; value: single); inline;
begin
  f[0] := value;
  f[1] := value;
  f[2] := value;
  f[3] := value;
end;

// How different two rows are, without what their noise explains, compared with that noise. "plane" is how far the four
// numbers of the same pixel are from each other
procedure CompareRows(target, a, b, va, vb: PSingle; plane, n: PtrInt; kk: single);
const
  LEAST = 1e-4;
var
  x, done: PtrInt;
  d, v: single;
  times, more: TFour;
begin
  done := 0;
  {$ifdef FOUR}
  done := n and not 3;
  Fill(times, kk);
  Fill(more, LEAST);
  if done > 0 then
    asm
      push rsi
      push rdi
      push rbx
      mov rax, a
      mov rdx, b
      mov r8, plane
      shl r8, 2
      mov r9, va
      mov r10, vb
      mov r11, target
      mov rcx, done
      lea rsi, times
      lea rdi, more
      movups xmm5, [rsi]
      movups xmm4, [rdi]
      mov rsi, rax
      add rsi, r8
      add rsi, r8
      mov rdi, rdx
      add rdi, r8
      add rdi, r8
      xor rbx, rbx
    @next:
      movups xmm0, [rax + rbx]
      movups xmm1, [rdx + rbx]
      subps xmm0, xmm1
      mulps xmm0, xmm0
      movups xmm1, [rsi + rbx]
      movups xmm2, [rdi + rbx]
      subps xmm1, xmm2
      mulps xmm1, xmm1
      addps xmm0, xmm1
      add rax, r8
      add rdx, r8
      add rsi, r8
      add rdi, r8
      movups xmm1, [rax + rbx]
      movups xmm2, [rdx + rbx]
      subps xmm1, xmm2
      mulps xmm1, xmm1
      addps xmm0, xmm1
      movups xmm1, [rsi + rbx]
      movups xmm2, [rdi + rbx]
      subps xmm1, xmm2
      mulps xmm1, xmm1
      addps xmm0, xmm1
      sub rax, r8
      sub rdx, r8
      sub rsi, r8
      sub rdi, r8
      movups xmm1, [r9 + rbx]
      movups xmm2, [r10 + rbx]
      subps xmm0, xmm1
      movaps xmm3, xmm1
      minps xmm3, xmm2
      subps xmm0, xmm3
      addps xmm1, xmm2
      mulps xmm1, xmm5
      addps xmm1, xmm4
      divps xmm0, xmm1
      movups [r11 + rbx], xmm0
      add rbx, 16
      sub rcx, 4
      jnz @next
      pop rbx
      pop rdi
      pop rsi
    end ['rax', 'rcx', 'rdx', 'r8', 'r9', 'r10', 'r11', 'xmm0', 'xmm1', 'xmm2', 'xmm3', 'xmm4', 'xmm5'];
  {$endif}
  for x := done to n - 1 do begin
    d := Sqr(a[x] - b[x]) + Sqr(a[x + 2 * plane] - b[x + 2 * plane]) + Sqr(a[x + plane] - b[x + plane]) + Sqr(a[x + 3 * plane] - b[x + 3 * plane]);
    v := va[x];
    if vb[x] < v then v := vb[x];
    target[x] := (d - va[x] - v) / (LEAST + kk * (va[x] + vb[x]));
  end;
end;

// The same for the points of a group alone: the largest difference remains
procedure CompareGroup(target, a, b, va, vb: PSingle; n: PtrInt; kk: single);
var
  x: PtrInt;
  d, v: single;
begin
  for x := 0 to n - 1 do begin
    v := va[x];
    if vb[x] < v then v := vb[x];
    d := (Sqr(a[x] - b[x]) - va[x] - v) / (1e-4 + kk * (va[x] + vb[x]));
    if d > target[x] then target[x] := d;
  end;
end;

// The weight of each difference: nearly exp(-d), and nothing at all from 16 on
procedure WeighRow(row: PSingle; n: PtrInt; factor: single);
var
  x, done: PtrInt;
  d: single;
  times, one: TFour;
begin
  done := 0;
  factor := factor / 16;
  {$ifdef FOUR}
  done := n and not 3;
  Fill(times, factor);
  Fill(one, 1);
  if done > 0 then
    asm
      mov rax, row
      mov rcx, done
      lea rdx, times
      movups xmm4, [rdx]
      lea rdx, one
      movups xmm5, [rdx]
      xorps xmm3, xmm3
    @next:
      movups xmm0, [rax]
      mulps xmm0, xmm4
      movaps xmm1, xmm5
      subps xmm1, xmm0
      minps xmm1, xmm5
      maxps xmm1, xmm3
      mulps xmm1, xmm1
      mulps xmm1, xmm1
      mulps xmm1, xmm1
      mulps xmm1, xmm1
      movups [rax], xmm1
      add rax, 16
      sub rcx, 4
      jnz @next
    end ['rax', 'rcx', 'rdx', 'xmm0', 'xmm1', 'xmm3', 'xmm4', 'xmm5'];
  {$endif}
  for x := done to n - 1 do begin
    d := 1 - row[x] * factor;
    if d > 1 then d := 1;
    if d < 0 then d := 0;
    row[x] := Sqr(Sqr(Sqr(Sqr(d))));
  end;
end;

// row := row * factor; their sum, and that of their squares
procedure CountWeights(row, sum, squares: PSingle; factor: single; n: PtrInt);
var
  x, done: PtrInt;
  times: TFour;
begin
  done := 0;
  {$ifdef FOUR}
  done := n and not 3;
  Fill(times, factor);
  if done > 0 then
    asm
      mov rax, row
      mov rdx, sum
      mov r8, squares
      mov rcx, done
      lea r9, times
      movups xmm4, [r9]
    @next:
      movups xmm0, [rax]
      mulps xmm0, xmm4
      movups [rax], xmm0
      movups xmm1, [rdx]
      addps xmm1, xmm0
      movups [rdx], xmm1
      mulps xmm0, xmm0
      movups xmm2, [r8]
      addps xmm2, xmm0
      movups [r8], xmm2
      add rax, 16
      add rdx, 16
      add r8, 16
      sub rcx, 4
      jnz @next
    end ['rax', 'rcx', 'rdx', 'r8', 'r9', 'xmm0', 'xmm1', 'xmm2', 'xmm4'];
  {$endif}
  for x := done to n - 1 do begin
    row[x] := row[x] * factor;
    sum[x] := sum[x] + row[x];
    squares[x] := squares[x] + row[x] * row[x];
  end;
end;

// target := target + weight * source, for pixels of four numbers
procedure AddPixels(target, source, weight: PSingle; n: PtrInt);
{$ifndef FOUR}
var
  x: PtrInt;
{$endif}
begin
  if n < 1 then exit;
  {$ifdef FOUR}
  asm
    mov rax, target
    mov rdx, source
    mov r8, weight
    mov rcx, n
    xorps xmm3, xmm3
  @next:
    movss xmm0, [r8]
    ucomiss xmm0, xmm3
    je @skip
    shufps xmm0, xmm0, 0
    movups xmm1, [rdx]
    mulps xmm1, xmm0
    movups xmm2, [rax]
    addps xmm2, xmm1
    movups [rax], xmm2
  @skip:
    add r8, 4
    add rax, 16
    add rdx, 16
    dec rcx
    jnz @next
  end ['rax', 'rcx', 'rdx', 'r8', 'xmm0', 'xmm1', 'xmm2', 'xmm3'];
  {$else}
  for x := 0 to n - 1 do begin
    target[4 * x] := target[4 * x] + weight[x] * source[4 * x];
    target[4 * x + 1] := target[4 * x + 1] + weight[x] * source[4 * x + 1];
    target[4 * x + 2] := target[4 * x + 2] + weight[x] * source[4 * x + 2];
    target[4 * x + 3] := target[4 * x + 3] + weight[x] * source[4 * x + 3];
  end;
  {$endif}
end;

// mean of the values from x - r to x + r that there are
procedure MeanOfRow(source, target: PSingle; w, r: integer; share: PSingle);
var
  x, i: integer;
  sum: single;
begin
  if w <= 2 * r then begin
    for x := 0 to w - 1 do begin
      sum := 0;
      for i := Max(0, x - r) to Min(w - 1, x + r) do sum := sum + source[i];
      target[x] := sum * share[x];
    end;
    exit;
  end;
  for x := 0 to r - 1 do begin
    sum := 0;
    for i := 0 to x + r do sum := sum + source[i];
    target[x] := sum;
    sum := 0;
    for i := w - 1 - x - r to w - 1 do sum := sum + source[i];
    target[w - 1 - x] := sum;
  end;
  Move(source^, target[r], (w - 2 * r) * SizeOf(single));
  for i := 1 to 2 * r do AddRow(target + r, source + i, w - 2 * r);
  ScaleRow(target, share, w);
end;

procedure TBand.Execute;
var
  w, h, f, side, r, dx, dy, x, y, row, own, k, from, upto, n: integer;
  different, alike: array of array of single;       // rows, each already a mean along x
  single_: array of array of single;                // the differences of each pixel alone
  line, share: TPlane;
  p, q, t, va, vb: PSingle;
  taper, weight: single;

  procedure Gather(const lines: array of TPlane; middle: integer);
  var
    j: integer;
  begin
    n := 0;
    for j := Max(0, middle - f) to Min(h - 1, middle + f) do begin
      if n = 0 then Move(lines[j mod side][0], line[0], w * SizeOf(single))
      else AddRow(@line[0], @lines[j mod side][0], w);
      inc(n);
    end;
  end;

  procedure Outside(value: single);
  var
    x: integer;
  begin
    for x := 0 to from - 1 do line[x] := value;
    for x := upto + 1 to w - 1 do line[x] := value;
  end;

begin
  {$ifdef FOUR}
  // the smallest weights are nothing: as they are, the processor would take a hundred times longer with them
  SetMXCSR(GetMXCSR or $8040);
  {$endif}
  w := work.w;
  h := work.h;
  f := work.patch;
  r := work.reach;
  side := 2 * f + 1;
  SetLength(different, side, w);
  SetLength(alike, side, w);
  SetLength(single_, side, w);
  SetLength(line, w);
  SetLength(share, w);
  for x := 0 to w - 1 do share[x] := 1 / (Min(w - 1, x + f) - Max(0, x - f) + 1);

  for dy := -r to r do
    for dx := -r to r do begin
      if dx * dx + dy * dy > r * r + r then continue;
      taper := 1 - (dx * dx + dy * dy) / Sqr(r + 1);
      from := Max(0, -dx);
      upto := Min(w, w - dx) - 1;
      if from > upto then continue;
      Breathe;
      for y := Max(0, first - 2 * f) to last - 1 + 2 * f do begin
        if y < h then begin
          // how different each pixel is from the other one
          Outside(FAR_AWAY);
          if (y + dy < 0) or (y + dy >= h) then
            for x := from to upto do line[x] := FAR_AWAY
          else CompareRows(@line[from], @work.guide[y * w + from], @work.guide[(y + dy) * w + from + dx],
            @work.noise[y * w + from], @work.noise[(y + dy) * w + from + dx], PtrInt(w) * h, upto - from + 1, work.strength);
          if (y + dy >= 0) and (y + dy < h) then
            for k := 0 to High(work.groups) do
              CompareGroup(@line[from], @work.groups[k][y * w + from], @work.groups[k][(y + dy) * w + from + dx],
                @work.noise[y * w + from], @work.noise[(y + dy) * w + from + dx], upto - from + 1, work.strength);
          Move(line[0], single_[y mod side][0], w * SizeOf(single));
          MeanOfRow(@line[0], @different[y mod side][0], w, f, @share[0]);
        end;

        row := y - f;
        if (row < 0) or (row < first - f) then continue;
        if row < h then begin
          // the weight of the other one, from the squares around them
          Gather(different, row);
          if (row + dy < 0) or (row + dy >= h) then FillChar(line[0], w * SizeOf(single), 0)
          else begin
            Outside(0);
            if work.mean <> nil then begin
              p := @work.mean[row * w];
              q := @work.mean[(row + dy) * w + dx];
              va := @work.spread[row * w];
              vb := @work.spread[(row + dy) * w + dx];
              for x := from to upto do line[x] := Max(0, line[x]) + n * Sqr(p[x] - q[x]) / (work.tolerance + 2 * (va[x] + vb[x]));
            end;
            WeighRow(@line[from], upto - from + 1, 1 / n);
          end;
          // every square that was compared speaks for all of its pixels
          MeanOfRow(@line[0], @alike[row mod side][0], w, f, @share[0]);
        end;

        own := row - f;
        if (own < first) or (own >= last) or (own + dy < 0) or (own + dy >= h) then continue;
        Gather(alike, own);
        // But not for those that have nothing to do with each other, as an empty one near a line and one of the line: what
        // they lend is little, and it can be seen
        WeighRow(@single_[own mod side][from], upto - from + 1, ALONE);
        ScaleRow(@line[from], @single_[own mod side][from], upto - from + 1);
        p := @work.total[own * w];
        q := @work.left[own * w];
        CountWeights(@line[from], p + from, q + from, taper / n, upto - from + 1);
        for k := 0 to High(work.source) do
          AddPixels(@work.target[k][(own * w + from) * 4], @work.source[k][((own + dy) * w + from + dx) * 4], @line[from], upto - from + 1);
      end;
    end;

  // the means
  for y := first to last - 1 do
    for x := 0 to w - 1 do begin
      weight := 1 / work.total[y * w + x];
      work.left[y * w + x] := work.left[y * w + x] * Sqr(weight);
      for k := 0 to High(work.target) do begin
        t := @work.target[k][(y * w + x) * 4];
        t[0] := t[0] * weight;
        t[1] := t[1] * weight;
        t[2] := t[2] * weight;
        t[3] := t[3] * weight;
      end;
    end;
end;

type
  TPicture = record
    w, h: integer;
    planes: TPlanes;
    groups: integer;             // how many of the parts are the points of a group: what they leave is one more
    mean, spread: TPlane;
  end;

function Blank(w, h, count: integer): TPlanes;
var
  i: integer;
begin
  Result := nil;       // the old one would come back with its values
  SetLength(Result, count);
  for i := 0 to count - 1 do SetLength(Result[i], w * h * 4);
end;

// mean of 3x3 pixels, of those that there are
function Softened(const source: TPlane; w, h, threads: integer): TPlane;
var
  target: TPlane;

  procedure Rows(first, last: integer);
  var
    x, y, i, n: integer;
    a, b, c, t: PSingle;
    row: TPlane;
    share: single;
  begin
    SetLength(row, (w + 2) * 4);        // sums of the three rows, with nothing at the two ends
    for y := first to last - 1 do begin
      n := 0;
      FillChar(row[0], Length(row) * SizeOf(single), 0);
      for i := Max(0, y - 1) to Min(h - 1, y + 1) do begin
        AddRow(@row[4], @source[i * w * 4], w * 4);
        inc(n);
      end;
      a := @row[0];
      b := @row[4];
      c := @row[8];
      t := @target[y * w * 4];
      for x := 0 to w - 1 do begin
        share := 1 / (n * (1 + Ord(x > 0) + Ord(x < w - 1)));
        for i := 0 to 3 do t[i] := (a[i] + b[i] + c[i]) * share;
        inc(a, 4);
        inc(b, 4);
        inc(c, 4);
        inc(t, 4);
      end;
    end;
  end;

begin
  target := nil;
  SetLength(target, w * h * 4);
  ForRows(0, h, threads, Rows);
  Result := target;
end;

// The number of points as something whose noise is 1 everywhere, and the colours in the same measure: all of them together
// count as half of it
function Stabilized(const source: TPlane; threads: integer): TPlane;
var
  target: TPlane;
  n: integer;

  procedure Part(first, last: integer);
  var
    i: integer;
    p: PSingle;
    root, share: single;
  begin
    p := @source[int64(first) * 4];
    for i := first to last - 1 do begin
      root := 2 * Sqrt(Max(0, p[3]) + 0.375);
      if p[3] > 0 then share := Sqrt(0.5) * root / (p[3] * 255) else share := 0;
      target[i] := p[0] * share;
      target[i + n] := p[1] * share;
      target[i + 2 * n] := p[2] * share;
      target[i + 3 * n] := root;
      inc(p, 4);
    end;
  end;

begin
  target := nil;
  SetLength(target, Length(source));
  n := Length(source) div 4;
  ForRows(0, n, threads, Part);
  Result := target;
end;

// the same for the points alone, of each group and of what they leave
function StabilizedGroups(const planes: TPlanes; groups: integer; soft: boolean; w, h, threads: integer): TPlanes;
var
  k: integer;
  own, rest, target: TPlane;

  procedure Part(first, last: integer);
  var
    i: integer;
  begin
    if k <= groups then
      for i := first to last - 1 do begin
        target[i] := 2 * Sqrt(Max(0, own[i * 4 + 3]) + 0.375);
        rest[i] := rest[i] - own[i * 4 + 3];
      end
    else
      for i := first to last - 1 do target[i] := 2 * Sqrt(Max(0, rest[i]) + 0.375);
  end;

begin
  Result := nil;
  if groups = 0 then exit;
  SetLength(Result, groups + 1);
  rest := nil;
  SetLength(rest, w * h);
  if soft then own := Softened(planes[0], w, h, threads) else own := planes[0];
  for k := 0 to w * h - 1 do rest[k] := own[k * 4 + 3];
  for k := 1 to groups + 1 do begin
    if k <= groups then
      if soft then own := Softened(planes[k], w, h, threads) else own := planes[k];
    target := nil;
    SetLength(target, w * h);
    ForRows(0, w * h, threads, Part);
    Result[k - 1] := target;
  end;
end;

// Averages of the places that look alike in "guide"
procedure Average(const picture: TPicture; const guide, variance: TPlane; const groups: TPlanes; const noise: TNoiseSettings; threads: integer;
  out target: TPlanes; out left: TPlane);
var
  work: TWork;
  bands: TThreads;
  i, n: integer;
begin
  work := TWork.Create;
  try
    work.w := picture.w;
    work.h := picture.h;
    work.reach := noise.Params[npRadius];
    work.patch := noise.Params[npPatch];
    work.strength := Sqr(noise.Params[npStrength] / 50);
    work.guide := guide;
    work.noise := variance;
    work.mean := picture.mean;
    work.spread := picture.spread;
    work.tolerance := 2 * Sqr(noise.Tolerance / 100);
    work.source := picture.planes;
    work.groups := groups;
    work.target := Blank(picture.w, picture.h, Length(work.source));
    SetLength(work.total, picture.w * picture.h);
    SetLength(work.left, picture.w * picture.h);
    n := picture.h div 16;
    if n > threads then n := threads;
    if n < 1 then n := 1;
    SetLength(bands, n);
    for i := 0 to n - 1 do bands[i] := TBand.Create(work, int64(picture.h) * i div n, int64(picture.h) * (i + 1) div n);
    RunThem(bands);
    target := work.target;
    left := work.left;
  finally
    work.Free;
  end;
end;

// Where nothing was alike each point is spread until its disc holds enough of them
procedure SpreadTheRest(const picture: TPicture; const noise: TNoiseSettings; const target: TPlanes; const left: TPlane; threads: integer);
var
  adaptive: TNoiseSettings;
  buckets: array of TBucketArray;
  guide: TDepthGuide;
  i, k, y: integer;
  needed: boolean;

  procedure Load(first, last: integer);
  var
    k, x, y: integer;
    p: PSingle;
    b: PBucket;
  begin
    for k := 0 to High(buckets) do
      for y := first to last - 1 do begin
        p := @picture.planes[k][y * picture.w * 4];
        b := @buckets[k][y][0];
        for x := 0 to picture.w - 1 do begin
          b.Red := p[0];
          b.Green := p[1];
          b.Blue := p[2];
          b.Count := p[3];
          inc(p, 4);
          inc(b);
        end;
      end;
  end;

  procedure Mix(first, last: integer);
  var
    k, x, y, at: integer;
    part: single;
    p: PSingle;
  begin
    for y := first to last - 1 do
      for x := 0 to picture.w - 1 do begin
        at := y * picture.w + x;
        part := 1 - (1 / Max(left[at], 1e-6) - 1) / FEW;       // 1: alone; 0: with enough others
        if part <= 0 then continue;
        for k := 0 to High(buckets) do begin
          p := @target[k][at * 4];
          with buckets[k][y][x] do begin
            p[0] := p[0] + (Red - p[0]) * part;
            p[1] := p[1] + (Green - p[1]) * part;
            p[2] := p[2] + (Blue - p[2]) * part;
            p[3] := p[3] + (Count - p[3]) * part;
          end;
        end;
        left[at] := left[at] * (1 - Min(1, part));
      end;
  end;

begin
  if noise.Params[npPoints] < 2 then exit;
  needed := false;
  for i := 0 to High(left) do
    if left[i] * (FEW + 1) > 1 then begin
      needed := true;
      break;
    end;
  if not needed then exit;
  SetLength(buckets, Length(picture.planes));
  for k := 0 to High(buckets) do SetLength(buckets[k], picture.h, picture.w);
  ForRows(0, picture.h, threads, Load);
  adaptive := DefaultNoise;
  adaptive.Method := nmAdaptive;
  adaptive.Params[npPoints] := noise.Params[npPoints];
  adaptive.Params[npSpread] := WIDEST;
  adaptive.Params[npUniform] := 0;
  guide := NoDepths;
  if picture.mean <> nil then begin
    adaptive.Space := nsDepth;
    adaptive.Tolerance := noise.Tolerance;
    SetLength(guide.Mean, picture.h);
    SetLength(guide.Spread, picture.h);
    for y := 0 to picture.h - 1 do begin
      guide.Mean[y] := Copy(picture.mean, y * picture.w, picture.w);
      guide.Spread[y] := Copy(picture.spread, y * picture.w, picture.w);
    end;
  end;
  ReduceBuckets(buckets[0], Copy(buckets, 1, Length(buckets)), guide, picture.w, picture.h, adaptive, 1, threads);
  ForRows(0, picture.h, threads, Mix);
end;

// four pixels in one: their points together
function Halved(const planes: TPlanes; w, h: integer): TPlanes;
var
  k, x, y, i, wide: integer;
  p, q, t: PSingle;
begin
  wide := w div 2;
  Result := Blank(wide, h div 2, Length(planes));
  for k := 0 to High(planes) do
    for y := 0 to h div 2 - 1 do begin
      p := @planes[k][2 * y * w * 4];
      q := @planes[k][(2 * y + 1) * w * 4];
      t := @Result[k][y * wide * 4];
      for x := 0 to wide - 1 do begin
        for i := 0 to 3 do t[i] := p[i] + p[i + 4] + q[i] + q[i + 4];
        inc(p, 8);
        inc(q, 8);
        inc(t, 4);
      end;
    end;
end;

function HalvedMap(const map: TPlane; w, h: integer): TPlane;
var
  x, y: integer;
begin
  Result := nil;
  if map = nil then exit;
  SetLength(Result, (w div 2) * (h div 2));
  for y := 0 to h div 2 - 1 do
    for x := 0 to w div 2 - 1 do
      Result[y * (w div 2) + x] := (map[2 * y * w + 2 * x] + map[2 * y * w + 2 * x + 1] + map[(2 * y + 1) * w + 2 * x] + map[(2 * y + 1) * w + 2 * x + 1]) / 4;
end;

// the four values around a place, and how much each of them counts
procedure Around(place: double; size: integer; out first, second: integer; out part: single); inline;
begin
  first := Trunc(place + 1) - 1;       // never below -1
  part := place - first;
  second := EnsureRange(first + 1, 0, size - 1);
  first := EnsureRange(first, 0, size - 1);
end;

// Adds the slow shades, seen on the picture of half the size
procedure AddSlow(const planes, slow: TPlanes; w, h, threads: integer);
const
  MOST_PART = 0.5;       // of what a group has there

  procedure Rows(first, last: integer);
  var
    k, x, y, i, x0, x1, y0, y1: integer;
    ax, ay, aa, ab, ba, bb, most: single;
    more: TFour;
    t, a, b: PSingle;
  begin
    for y := first to last - 1 do begin
      Around((y - 0.5) / 2, h div 2, y0, y1, ay);
      for k := 0 to High(planes) do begin
        t := @planes[k][y * w * 4];
        a := @slow[k][y0 * (w div 2) * 4];
        b := @slow[k][y1 * (w div 2) * 4];
        for x := 0 to w - 1 do begin
          Around((x - 0.5) / 2, w div 2, x0, x1, ax);
          aa := 0.25 * (1 - ay) * (1 - ax);
          ab := 0.25 * (1 - ay) * ax;
          ba := 0.25 * ay * (1 - ax);
          bb := 0.25 * ay * ax;
          x0 := x0 * 4;
          x1 := x1 * 4;
          for i := 0 to 3 do more[i] := aa * a[x0 + i] + ab * a[x1 + i] + ba * b[x0 + i] + bb * b[x1 + i];
          // where a group has no points it must not have any: the least of them can change the colours of another one.
          // And the points of a place do not end before its colours
          most := MOST_PART * t[3];
          if (Abs(more[3]) > most) and ((k > 0) or (more[3] < 0)) then
            for i := 0 to 3 do more[i] := more[i] * most / Abs(more[3]);
          t[3] := t[3] + more[3];
          for i := 0 to 2 do t[i] := EnsureRange(t[i] + more[i], 0, 256 * t[3]);
          inc(t, 4);
        end;
      end;
    end;
  end;

begin
  ForRows(0, h, threads, Rows);
end;

// The least trace of a group can change the colours of another one: where there were no points of it, and nearly none have
// come, there are none. The points that are of no group in the list are what the others leave
procedure ForgetTraces(const planes, target: TPlanes; groups, w, h, threads: integer);
const
  TRACE = 0.01;         // of all the points of the place

  procedure Rows(first, last: integer);
  var
    i, k, at: integer;
    before, sum: double;
  begin
    for at := first * w to last * w - 1 do begin
      before := planes[0][at * 4 + 3];
      sum := 0;
      for k := 1 to groups do begin
        if (planes[k][at * 4 + 3] <= 0) and (target[k][at * 4 + 3] < TRACE * target[0][at * 4 + 3]) then
          for i := 0 to 3 do target[k][at * 4 + i] := 0;
        before := before - planes[k][at * 4 + 3];
        sum := sum + target[k][at * 4 + 3];
      end;
      if (planes[0][at * 4 + 3] <= 0) or (before >= 0.5) or (Abs(target[0][at * 4 + 3] - sum) > 5 * TRACE * sum) then continue;
      for i := 0 to 3 do begin
        sum := 0;
        for k := 1 to groups do sum := sum + target[k][at * 4 + i];
        target[0][at * 4 + i] := sum;
      end;
    end;
  end;

begin
  if groups > 0 then ForRows(0, h, threads, Rows);
end;

// What a dense part lends to the empty places near it is nearly nothing for it, but on black it can be seen. Where there
// was no point in a whole square, and what has come is only a trace of what is around, it goes away. Where the points are
// few everywhere this does nothing: an empty place among them is only chance
procedure ForgetGlow(const planes, target: TPlanes; reach, w, h, threads: integer);
const
  TRACE = 0.02;         // of the points of the densest place around
  SPARSE = 8;           // points
  SIDE = 4;             // of the empty square
var
  most, most2: TPlane;
  empty: array of boolean;       // in a square without any point

  procedure Along(first, last: integer);
  var
    x, y, i: integer;
    m: single;
    p: PSingle;
  begin
    for y := first to last - 1 do begin
      p := @planes[0][y * w * 4];
      for x := 0 to w - 1 do begin
        m := 0;
        for i := Max(0, x - reach) to Min(w - 1, x + reach) do
          if p[i * 4 + 3] > m then m := p[i * 4 + 3];
        most[y * w + x] := m;
      end;
    end;
  end;

  procedure Across(first, last: integer);
  var
    x, y, i: integer;
    p, q: PSingle;
  begin
    for y := first to last - 1 do begin
      q := @most2[y * w];
      for i := Max(0, y - reach) to Min(h - 1, y + reach) do begin
        p := @most[i * w];
        for x := 0 to w - 1 do
          if p[x] > q[x] then q[x] := p[x];
      end;
    end;
  end;

  procedure Squares;
  var
    x, y, i, j, run: integer;
    down: array of integer;      // empty places in a column, up to here
  begin
    SetLength(down, w);
    for y := 0 to h - 1 do begin
      run := 0;
      for x := 0 to w - 1 do begin
        if planes[0][(y * w + x) * 4 + 3] > 0 then down[x] := 0 else inc(down[x]);
        if down[x] >= SIDE then inc(run) else run := 0;
        if run < SIDE then continue;
        for j := y - SIDE + 1 to y do
          for i := x - SIDE + 1 to x do empty[j * w + i] := true;
      end;
    end;
  end;

  procedure Rows(first, last: integer);
  var
    i, k, at: integer;
    least, part: single;
  begin
    for at := first * w to last * w - 1 do begin
      if not empty[at] or (most2[at] <= SPARSE) then continue;
      least := TRACE * (most2[at] - SPARSE);
      part := target[0][at * 4 + 3] / least - 1;
      if part >= 1 then continue;
      if part < 0 then part := 0;
      for k := 0 to High(target) do
        for i := 0 to 3 do target[k][at * 4 + i] := target[k][at * 4 + i] * part;
    end;
  end;

begin
  SetLength(empty, w * h);
  Squares;
  SetLength(most, w * h);
  SetLength(most2, w * h);
  ForRows(0, h, threads, Along);
  ForRows(0, h, threads, Across);
  ForRows(0, h, threads, Rows);
end;

procedure Clean(const picture: TPicture; const noise: TNoiseSettings; levels, threads: integer; out target: TPlanes; out left: TPlane);
var
  guide, variance: TPlane;
  small: TPicture;
  slow, own, groups: TPlanes;
  ignored: TPlane;
  i, k: integer;
begin
  guide := Stabilized(Softened(picture.planes[0], picture.w, picture.h, threads), threads);
  SetLength(variance, picture.w * picture.h);
  for i := 0 to High(variance) do variance[i] := 1 / 9;
  groups := StabilizedGroups(picture.planes, picture.groups, true, picture.w, picture.h, threads);
  Average(picture, guide, variance, groups, noise, threads, target, left);
  groups := StabilizedGroups(target, picture.groups, false, picture.w, picture.h, threads);
  guide := Stabilized(target[0], threads);
  target := nil;
  // the places that were found by chance are among those: a little more than what the weights say
  for i := 0 to High(variance) do variance[i] := 1.5 * left[i];
  Average(picture, guide, variance, groups, noise, threads, target, left);
  guide := nil;
  groups := nil;
  variance := nil;
  SpreadTheRest(picture, noise, target, left, threads);

  ForgetTraces(picture.planes, target, picture.groups, picture.w, picture.h, threads);
  ForgetGlow(picture.planes, target, noise.Params[npRadius] + noise.Params[npPatch], picture.w, picture.h, threads);

  if (levels <= 1) or (Min(picture.w, picture.h) < 2 * SMALLEST) then exit;
  small.w := picture.w div 2;
  small.h := picture.h div 2;
  small.groups := picture.groups;
  small.planes := Halved(picture.planes, picture.w, picture.h);
  small.mean := HalvedMap(picture.mean, picture.w, picture.h);
  small.spread := HalvedMap(picture.spread, picture.w, picture.h);
  Clean(small, noise, levels - 1, threads, slow, ignored);
  own := Halved(target, picture.w, picture.h);
  for k := 0 to High(own) do
    for i := 0 to High(own[k]) do slow[k][i] := slow[k][i] - own[k][i];
  AddSlow(target, slow, picture.w, picture.h, threads);
  ForgetTraces(picture.planes, target, picture.groups, picture.w, picture.h, threads);
  ForgetGlow(picture.planes, target, noise.Params[npRadius] + noise.Params[npPatch], picture.w, picture.h, threads);
end;

procedure ReduceByStatistics(buckets: TBucketArray; const parts: array of TBucketArray; const guide: TDepthGuide; width, height: integer;
  const noise: TNoiseSettings; oversample, threads: integer);
var
  whole: array of TBucketArray;
  picture: TPicture;
  cleaned, kept: TPlanes;
  left: TPlane;
  even: TPlane;
  rows, begin_, end_, start, inner, margin, phase, shift, i, k, x, y, count: integer;
  aside: single;
  local, deep: boolean;

  // points of each pixel of a row of the picture
  procedure Collect(first, last: integer);
  var
    row, k, x, y, inside: integer;
    p: PSingle;
    b: PBucket;
  begin
    for row := first to last - 1 do
      for k := 0 to High(whole) do
        for y := Max(0, row * oversample + shift) to Min(height, (row + 1) * oversample + shift) - 1 do begin
          b := @whole[k][y][0];
          p := @picture.planes[k][(row - start) * picture.w * 4];
          inside := -shift;
          for x := 0 to width - 1 do begin
            p[0] := p[0] + b.Red;
            p[1] := p[1] + b.Green;
            p[2] := p[2] + b.Blue;
            p[3] := p[3] + b.Count;
            inc(b);
            inc(inside);
            if inside = oversample then begin
              inside := 0;
              inc(p, 4);
            end;
          end;
        end;
  end;

  // How much the buckets of a pixel would lose, or gain, taking the shades from the pixels around it
  procedure Balance(first, last: integer);
  var
    x, y, x0, x1: integer;
    a, b, c: PSingle;
    mean: single;

    function Row(p: PSingle): single; inline;
    begin
      Result := (1 - 2 * aside) * p[x * 4 + 3] + aside * (p[x0 * 4 + 3] + p[x1 * 4 + 3]);
    end;

  begin
    for y := first to last - 1 do begin
      a := @cleaned[0][Max(0, y - 1) * picture.w * 4];
      b := @cleaned[0][y * picture.w * 4];
      c := @cleaned[0][Min(picture.h - 1, y + 1) * picture.w * 4];
      for x := 0 to picture.w - 1 do begin
        x0 := Max(0, x - 1);
        x1 := Min(picture.w - 1, x + 1);
        mean := (1 - 2 * aside) * Row(b) + aside * (Row(a) + Row(c));
        if mean > 0 then even[y * picture.w + x] := b[x * 4 + 3] / mean else even[y * picture.w + x] := 0;
      end;
    end;
  end;

  // the row of buckets, from the pixels
  procedure Store(y: integer);
  var
    x, k, i, row, column, at, x0, x1, y0, y1: integer;
    ax, ay, aa, ab, ba, bb, own, original, share: single;
    now: array[0..3] of single;
    a, b: PSingle;
    t: PBucket;
  begin
    row := (y - shift) div oversample - start;
    y0 := 0;
    y1 := 0;
    ay := 0;
    own := 0;
    if oversample > 1 then Around((y - shift + 0.5) / oversample - 0.5 - start, picture.h, y0, y1, ay);
    for x := 0 to width - 1 do begin
      original := noise.Detail / 100;
      if local then original := 1 - (1 - original) * guide.Strength(x div oversample, y div oversample, noise.Balance) * noise.Part;
      if original >= 1 then continue;           // without rounding
      column := (x - shift) div oversample;
      at := row * picture.w + column;
      if oversample > 1 then begin
        Around((x - shift + 0.5) / oversample - 0.5, picture.w, x0, x1, ax);
        // what is alone keeps its place inside the pixel too
        own := 0;
        if picture.planes[0][at * 4 + 3] > 0 then own := left[at] * cleaned[0][at * 4 + 3] / picture.planes[0][at * 4 + 3];
        share := (1 - left[at]) * even[at] / Sqr(oversample);
        aa := share * (1 - ay) * (1 - ax);
        ab := share * (1 - ay) * ax;
        ba := share * ay * (1 - ax);
        bb := share * ay * ax;
      end;
      for k := 0 to High(whole) do begin
        t := @whole[k][y][x];
        if oversample = 1 then begin
          a := @cleaned[k][at * 4];
          for i := 0 to 3 do now[i] := a[i];
        end
        else begin
          a := @cleaned[k][y0 * picture.w * 4];
          b := @cleaned[k][y1 * picture.w * 4];
          for i := 0 to 3 do now[i] := aa * a[x0 * 4 + i] + ab * a[x1 * 4 + i] + ba * b[x0 * 4 + i] + bb * b[x1 * 4 + i];
          now[0] := now[0] + own * t.Red;
          now[1] := now[1] + own * t.Green;
          now[2] := now[2] + own * t.Blue;
          now[3] := now[3] + own * t.Count;
        end;
        t.Red := now[0] + (t.Red - now[0]) * original;
        t.Green := now[1] + (t.Green - now[1]) * original;
        t.Blue := now[2] + (t.Blue - now[2]) * original;
        t.Count := now[3] + (t.Count - now[3]) * original;
      end;
    end;
  end;

  procedure StoreAll(first, last: integer);
  var
    y: integer;
  begin
    for y := first to last - 1 do begin
      Breathe;
      Store(y);
    end;
  end;

begin
  SetLength(whole, 1 + Length(parts));
  whole[0] := buckets;
  for i := 0 to High(parts) do whole[i + 1] := parts[i];
  // the pixels begin where the filter of the picture puts them
  shift := ((guide.Gutter mod oversample) + oversample) mod oversample;
  if shift > 0 then dec(shift, oversample);
  aside := 0;
  for i := 0 to oversample - 1 do aside := aside + Max(0, (i + 0.5) / oversample - 0.5) / oversample;
  rows := (height - shift + oversample - 1) div oversample;
  picture.w := (width - shift + oversample - 1) div oversample;
  picture.groups := Min(guide.Groups, Length(parts));
  local := noise.Local and ((guide.Density <> nil) or (guide.Zone <> nil) or (noise.Amount < 100));
  deep := noise.InDepth and (guide.Mean <> nil);
  // the pieces, and the rows of each one that belong to the others
  margin := (noise.Margin(1) + ALIGN - 1) div ALIGN * ALIGN;
  phase := ((guide.FirstRow mod ALIGN) + ALIGN) mod ALIGN;
  inner := Max(ALIGN, AT_ONCE div Max(1, picture.w * (1 + Length(parts))) div ALIGN * ALIGN);
  kept := nil;
  begin_ := -phase;
  while begin_ < rows do begin
    end_ := Min(rows, begin_ + inner);
    if rows - end_ < margin then end_ := rows;
    start := Max(-phase, begin_ - margin);
    picture.h := Min(rows, end_ + margin) - start;
    picture.planes := Blank(picture.w, picture.h, Length(whole));
    // the first rows were changed with the piece before this one
    count := 0;
    if kept <> nil then begin
      count := begin_ - start;
      for k := 0 to High(whole) do Move(kept[k][0], picture.planes[k][0], count * picture.w * 4 * SizeOf(single));
    end;
    ForRows(Max(0, start + count), start + picture.h, threads, Collect);
    picture.mean := nil;
    picture.spread := nil;
    if deep then begin
      SetLength(picture.mean, picture.w * picture.h);
      SetLength(picture.spread, picture.w * picture.h);
      for y := 0 to picture.h - 1 do
        for x := 0 to picture.w - 1 do begin
          picture.mean[y * picture.w + x] := guide.Mean[EnsureRange(start + y, 0, High(guide.Mean))][Min(x, High(guide.Mean[0]))];
          picture.spread[y * picture.w + x] := guide.Spread[EnsureRange(start + y, 0, High(guide.Mean))][Min(x, High(guide.Mean[0]))];
        end;
    end;
    Clean(picture, noise, noise.Params[npScales], threads, cleaned, left);
    if end_ < rows then begin
      count := Min(margin, end_ + phase);
      kept := Blank(picture.w, count, Length(whole));
      for k := 0 to High(whole) do
        Move(picture.planes[k][(end_ - count - start) * picture.w * 4], kept[k][0], count * picture.w * 4 * SizeOf(single));
    end;
    if oversample > 1 then begin
      SetLength(even, picture.w * picture.h);
      ForRows(0, picture.h, threads, Balance);
    end;
    ForRows(Max(0, begin_ * oversample + shift), Min(height, end_ * oversample + shift), threads, StoreAll);
    begin_ := end_;
  end;
end;

end.
