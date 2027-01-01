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

unit BucketFillerThread;

interface

uses
  Classes, ControlPoint, RenderingInterface, FastRandom;

type
  // Calculates batches of points until there are enough
  TBucketFillerThread = class(TThread)

  private
    fcp: TControlPoint;
    points: TPointsArray;
    work: TPointWork;

  public
    Batches: integer;
    Started, Done: PLongint;       // shared by the threads
    Paused: PBoolean;              // of the renderer: a thread is never suspended by another one
    AddBatch: procedure(const points: TPointsArray; var work: TPointWork; var chance: TRandomState) of object;

    constructor Create(cp: TControlPoint);
    destructor Destroy; override;

    procedure Execute; override;
  end;

implementation

uses
  CpuLimit;

///////////////////////////////////////////////////////////////////////////////
constructor TBucketFillerThread.Create(cp: TControlPoint);
begin
  inherited Create(True);

  Fcp := cp.Clone;
  SetLength(Points, SUB_BATCH_SIZE);
  fcp.Prepare;
end;

///////////////////////////////////////////////////////////////////////////////
destructor TBucketFillerThread.Destroy;
begin
  FCP.Free;

  inherited;
end;

///////////////////////////////////////////////////////////////////////////////
procedure TBucketFillerThread.Execute;
begin
  while not Terminated and (InterlockedIncrement(Started^) <= Batches) do begin
    while Paused^ and not Terminated do Sleep(50);
    if Terminated then Break;
    fcp.IterateXYC(SUB_BATCH_SIZE, points);
    AddBatch(points, work, fcp.Chance);
    InterlockedIncrement(Done^);
    Breathe;
  end;
end;

end.
