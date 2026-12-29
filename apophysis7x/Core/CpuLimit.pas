{
  How much of the processor the program may use.

  The number of threads says how many processors work, not how much. Here the time of the processor that
  the whole program has used is compared with what it may use: when it is ahead, the threads that calculate
  sleep until the rest has caught up. All of them call Breathe between one piece of work and the next.

  This program is free software; you can redistribute it and/or modify it under the terms of the
  GNU General Public License as published by the Free Software Foundation; either version 2 of the
  License, or (at your option) any later version.
}
unit CpuLimit;

{$mode delphi}{$H+}

interface

type
  TCpuPriority = (cpNormal, cpLow, cpIdle);

const
  MIN_CPU = 5;
  CpuPriorityNames: array[TCpuPriority] of string = ('normal', 'low', 'idle');

var
  // the windows must go on answering: their thread sleeps only where there are none
  LimitMainThread: boolean = false;

// percentage of all the processors together; 100: no limit. It can change while something is being calculated
function MaxCpu: integer;
procedure SetMaxCpu(percent: integer);
// between two pieces of work, from any thread
procedure Breathe;
// the same at the beginning of a row: for x := Rested(0) to ...
function Rested(first: integer): integer;
// The two that follow are for the command line, before the threads are made: those inherit them.
// How much the program gives way to the others: they take what it would use, but alone it uses it all
procedure SetCpuPriority(priority: TCpuPriority);
// only on these processors, counted from 0: "0-2,4". Returns how many they are; an exception if they cannot be used
function UseProcessors(const list: string): integer;
// seconds of the processor used up to now by the whole program
function CpuSeconds: double;

implementation

uses
  {$ifdef MSWINDOWS}Windows,{$else}BaseUnix, Linux, UnixType,{$endif}
  Classes, SysUtils, Math, Global;

const
  CREDIT = 0.1;        // seconds of rest that can be used later
  MAX_DEBT = 2;        // seconds: something long that never breathed is not paid for minutes
  LONGEST = 250;       // milliseconds: who stops a render does not wait more

var
  Percent: integer = 100;
  Lock: TRTLCriticalSection;
  Known: boolean = false;
  Debt, LastWall, LastCpu: double;

{$ifdef MSWINDOWS}
function CpuSeconds: double;
var
  created, ended, kernel, user: TFileTime;
begin
  if not GetProcessTimes(GetCurrentProcess, created, ended, kernel, user) then exit(0);
  Result := (int64(kernel) + int64(user)) / 1e7;
end;

function WallSeconds: double;
begin
  Result := GetTickCount64 / 1000;
end;
{$else}
function Seconds(clock: clockid_t): double;
var
  t: timespec;
begin
  if clock_gettime(clock, @t) <> 0 then exit(0);
  Result := t.tv_sec + t.tv_nsec / 1e9;
end;

function CpuSeconds: double;
begin
  Result := Seconds(CLOCK_PROCESS_CPUTIME_ID);
end;

function WallSeconds: double;
begin
  Result := Seconds(CLOCK_MONOTONIC);
end;
{$endif}

type
  TProcessorSet = array[0..15] of QWord;     // as many as those of the C library

{$ifdef MSWINDOWS}
procedure SetCpuPriority(priority: TCpuPriority);
const
  Kinds: array[TCpuPriority] of DWORD = ($20, $4000, $40);
begin
  if priority <> cpNormal then SetPriorityClass(GetCurrentProcess, Kinds[priority]);
end;

function SetAffinity(const processors: TProcessorSet): boolean;
var
  mine, all: DWORD_PTR;
begin
  // up to 64: what is over them belongs to another group
  Result := GetProcessAffinityMask(GetCurrentProcess, mine, all) and (processors[1] = 0) and (processors[0] and not QWord(all) = 0)
    and SetProcessAffinityMask(GetCurrentProcess, processors[0]);
end;
{$else}
// that of the C library: the system call, which fpGetPriority uses, answers 20 - nice
function getpriority(which, who: cint): cint; cdecl; external 'c';

procedure SetCpuPriority(priority: TCpuPriority);
const
  Nice: array[TCpuPriority] of cint = (0, 10, 19);
begin
  // whoever started it with a lower one keeps it
  if (priority <> cpNormal) and (getpriority(PRIO_PROCESS, 0) < Nice[priority]) then fpSetPriority(PRIO_PROCESS, 0, Nice[priority]);
end;

function sched_setaffinity(pid: pid_t; size: size_t; processors: pointer): cint; cdecl; external 'c';

function SetAffinity(const processors: TProcessorSet): boolean;
begin
  Result := sched_setaffinity(0, SizeOf(processors), @processors) = 0;
end;
{$endif}

function UseProcessors(const list: string): integer;
var
  chosen: TProcessorSet;
  part: string;
  first, last, i, p: integer;
begin
  Result := 0;
  FillChar(chosen, SizeOf(chosen), 0);
  for part in list.Split([',']) do begin
    p := Pos('-', part);
    if p > 0 then begin
      first := StrToIntDef(Trim(Copy(part, 1, p - 1)), -1);
      last := StrToIntDef(Trim(Copy(part, p + 1, Length(part))), -1);
    end
    else begin
      first := StrToIntDef(Trim(part), -1);
      last := first;
    end;
    if (first < 0) or (last < first) or (last >= 64 * Length(chosen)) then raise EConvertError.Create('invalid processors: ' + list);
    if last >= ProcessorCount then
      raise EConvertError.Create(Format('there is no processor %d: they go from 0 to %d', [last, ProcessorCount - 1]));
    for i := first to last do
      if (chosen[i div 64] shr (i mod 64)) and 1 = 0 then begin
        chosen[i div 64] := chosen[i div 64] or (QWord(1) shl (i mod 64));
        Inc(Result);
      end;
  end;
  if (Result = 0) or not SetAffinity(chosen) then raise EConvertError.Create('these processors cannot be used: ' + list);
end;

function MaxCpu: integer;
begin
  Result := Percent;
end;

procedure SetMaxCpu(percent: integer);
begin
  EnterCriticalSection(Lock);
  CpuLimit.Percent := EnsureRange(percent, 1, 100);
  Known := false;          // what was used before does not count
  LeaveCriticalSection(Lock);
end;

procedure Breathe;
var
  wall, cpu, rate, wait: double;
begin
  if (Percent >= 100) or ((GetCurrentThreadId = MainThreadID) and not LimitMainThread) then exit;
  EnterCriticalSection(Lock);
  try
    rate := ProcessorCount * Percent / 100;
    wall := WallSeconds;
    cpu := CpuSeconds;
    if not Known then Debt := 0
    else Debt := EnsureRange(Debt + cpu - LastCpu - rate * (wall - LastWall), -CREDIT * rate, MAX_DEBT * rate);
    Known := true;
    LastWall := wall;
    LastCpu := cpu;
    wait := Debt / rate;
  finally
    LeaveCriticalSection(Lock);
  end;
  if wait > 0.002 then Sleep(Min(LONGEST, Round(1000 * wait)));
end;

function Rested(first: integer): integer;
begin
  Breathe;
  Result := first;
end;

initialization
  InitCriticalSection(Lock);
finalization
  DoneCriticalSection(Lock);
end.
