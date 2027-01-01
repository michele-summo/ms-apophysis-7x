{ Counters that do not fit in the memory, and renders that are left half done.

  All that is known about the points of a picture is kept in "planes" of rows: the counters, the distances and,
  if the flame needs them, the points of each group. They can be in the memory, in a file of the disk that is
  seen as memory, or in a file that completes the render later. }
unit RenderStore;

{$mode delphi}{$H+}

interface

uses
  Classes, SysUtils, RenderingCommon, ColorReactions, NoiseReduction, CounterPacker;

type
  EPartialRender = class(Exception);

  TRowPlanes = CounterPacker.TRowPlanes;

  // Part of a temporary file seen as memory: the system keeps in the real memory only what it can
  TDiskMemory = class
  private
    FBase: PByte;
    FSize, FUsed: int64;
    {$ifdef MSWINDOWS}
    FFile, FMap: THandle;
    {$endif}
  public
    constructor Create(size: int64);
    destructor Destroy; override;
    // a dynamic array inside it, that is never freed by itself
    function NewRow(count, itemSize: integer): pointer;
    class function RowSpace(count, itemSize: integer): int64;
  end;

  // File of a render, whole or left half done: header, sections, and where the blocks of each section are.
  // The blocks are packed without losses (see CounterPacker). Those of version 1.8 were not, and are still read.
  TPartialSection = (psPixels, psStore, psWindow, psRest);

  TPartialBlock = packed record
    Start: int64;
    Size: longint;
    Check: longword;
  end;
  TPartialBlocks = record
    Rows: integer;                 // in each block
    Items: array of TPartialBlock;
  end;

  TPartialWriter = class;

  TPartialRender = class
  private
    FName: string;
    FStream: TFileStream;
    FPacked: boolean;
    FStart, FSize: array[TPartialSection] of int64;       // the size is that before the compression
    FBlocks: array[TPartialSection] of TPartialBlocks;
    function GetText(const name: string): string;
    procedure Damaged;
    function ReadBlock(section: TPartialSection; i: integer): TBytes;
  public
    Header: TStringList;           // name=value
    Flame: string;
    constructor Create(const fileName: string);
    destructor Destroy; override;
    function Has(section: TPartialSection): boolean;
    procedure Forget(section: TPartialSection);
    procedure UseAsRest(section: TPartialSection; batches: int64);   // the whole picture, now calculated in slices
    function Whole: boolean;       // nothing is left to calculate
    function Even: boolean;        // every part of the picture has the same quality
    function Int(const name: string): int64;
    function Number(const name: string): double;
    // rows of a section that has "total" of them
    procedure ReadRows(section: TPartialSection; const planes: TRowPlanes; first, total, width: integer; threads: integer = 1);
    procedure ReadPixels(const colors, alpha, rules: TByteRows; width: integer);
    // "like" says which planes there are
    procedure CopyTo(target: TPartialWriter; section: TPartialSection; const like: TRowPlanes; total, width: integer);
    property Text[const name: string]: string read GetText; default;
  end;

  // It is written with another name, so that the previous one is good until this is complete
  TPartialWriter = class
  private
    FName: string;
    FHeader: TStringList;
    FDone: boolean;
    FStream: TFileStream;
    FBlocks: array[TPartialSection] of TPartialBlocks;
    procedure AddBlock(section: TPartialSection; const data: TBytes);
  public
    constructor Create(const fileName, flame: string; header: TStringList; const sizes: array of int64);
    procedure WriteRows(section: TPartialSection; const planes: TRowPlanes; width, threads: integer);
    procedure WritePixels(const colors, alpha, rules: TByteRows; width: integer);
    procedure Finish;
    destructor Destroy; override;
  end;

const
  PARTIAL_EXT = '.aporender';

function NewPlanes(const like: TRowPlanes; rows, width: integer; disk: TDiskMemory): TRowPlanes;
procedure CopyRows(const source, target: TRowPlanes; first, width: integer);    // to the rows from "first"
// memory that a program can use without the help of the swap, bytes
function UsableMemory: int64;
function NumberToText(value: double): string;
function TextCheck(const s: string): string;
function NoiseToText(const noise: TNoiseSettings): string;
function NoiseFromText(const text: string; out noise: TNoiseSettings): boolean;

implementation

uses
  {$ifdef MSWINDOWS}Windows,{$else}BaseUnix, Unix,{$endif}
  crc, Math, WinCompat, Translation, CpuLimit;

const
  MAGIC = 'APOPHYSIS-HALF-1';
  MAGIC_PACKED = 'APOPHYSIS-RAW--2';
  BLOCK = 1 shl 19;                  // counters in each block
  ENDING = 'COMPLETE';
  LEAVE_FREE = int64(1) shl 30;      // of the disk
  HEADER_ROOM = 32;                  // before each row, for the header of the array; it keeps the rows aligned

function NewPlanes(const like: TRowPlanes; rows, width: integer; disk: TDiskMemory): TRowPlanes;
var
  i, y: integer;
begin
  Result.Buckets := nil;
  Result.Depths := nil;
  Result.Layers := like.Layers;
  Result.Layers.Buckets := nil;
  Result.Layers.Index := nil;
  SetLength(Result.Buckets, rows);
  if like.Depths <> nil then SetLength(Result.Depths, rows);
  SetLength(Result.Layers.Buckets, Length(like.Layers.Buckets), rows);
  SetLength(Result.Layers.Index, Length(like.Layers.Index), rows);
  // the rows are put there without counting who uses them
  for y := 0 to rows - 1 do begin
    PPointer(@Result.Buckets[y])^ := disk.NewRow(width, SizeOf(TBucket));
    if Result.Depths <> nil then PPointer(@Result.Depths[y])^ := disk.NewRow(width, SizeOf(single));
    for i := 0 to High(Result.Layers.Buckets) do PPointer(@Result.Layers.Buckets[i][y])^ := disk.NewRow(width, SizeOf(TBucket));
    for i := 0 to High(Result.Layers.Index) do PPointer(@Result.Layers.Index[i][y])^ := disk.NewRow(width, SizeOf(double));
  end;
end;

procedure CopyRows(const source, target: TRowPlanes; first, width: integer);
var
  plane, y: integer;
begin
  for plane := 0 to source.Count - 1 do
    for y := 0 to High(source.Buckets) do
      Move(source.Row(plane, y)^, target.Row(plane, first + y)^, width * source.ItemSize(plane));
end;

{ TDiskMemory }

function StoreFolder: string;
begin
  {$ifdef MSWINDOWS}
  Result := GetTempDir(false);
  {$else}
  // not the temporary folder, that is often in the memory
  Result := SysUtils.GetEnvironmentVariable('XDG_CACHE_HOME');
  if Result = '' then Result := IncludeTrailingPathDelimiter(SysUtils.GetEnvironmentVariable('HOME')) + '.cache';
  Result := IncludeTrailingPathDelimiter(Result) + 'apophysis-ms' + PathDelim;
  {$endif}
  ForceDirectories(Result);
end;

function RoomIn(const folder: string): int64;    // -1: not known
{$ifdef MSWINDOWS}
var
  total: int64;
begin
  if not GetDiskFreeSpaceExA(PAnsiChar(folder), Result, total, nil) then Result := -1;
end;
{$else}
var
  s: TStatFS;
begin
  if fpStatFS(PChar(folder), @s) = 0 then Result := int64(s.bavail) * s.bsize else Result := -1;
end;

function posix_fallocate(fd: cint; offset, len: int64): cint; cdecl; external 'c';
{$endif}

constructor TDiskMemory.Create(size: int64);
var
  folder, name: string;
  room: int64;
  {$ifdef MSWINDOWS}
  high: LONG;
  {$else}
  f: cint;
  {$endif}
begin
  inherited Create;
  {$ifdef CPU32}if size > 1 shl 30 then raise EOutOfMemory.Create('too large');{$endif}
  folder := StoreFolder;
  room := RoomIn(folder);
  if (room >= 0) and (room < size + LEAVE_FREE) then
    raise EInOutError.Create(Format(TextByKey('common-trace-nodisk'), [size div 1048576, folder]));
  name := folder + 'counters-' + IntToStr(GetProcessID) + '-' + IntToStr(PtrInt(self)) + '.tmp';
  {$ifdef MSWINDOWS}
  FFile := CreateFileA(PAnsiChar(name), GENERIC_READ or GENERIC_WRITE, 0, nil, CREATE_ALWAYS,
    FILE_ATTRIBUTE_TEMPORARY or FILE_FLAG_DELETE_ON_CLOSE, 0);
  if FFile = INVALID_HANDLE_VALUE then begin FFile := 0; RaiseLastOSError; end;
  high := size shr 32;
  FMap := CreateFileMappingA(FFile, nil, PAGE_READWRITE, DWORD(high), DWORD(size and $FFFFFFFF), nil);
  if FMap = 0 then RaiseLastOSError;
  FBase := MapViewOfFile(FMap, FILE_MAP_WRITE, 0, 0, 0);
  if FBase = nil then RaiseLastOSError;
  {$else}
  f := fpOpen(name, O_RDWR or O_CREAT or O_EXCL, &600);
  if f < 0 then RaiseLastOSError;
  // without a name nothing is left of it, however the program ends
  fpUnlink(name);
  try
    // the room is taken now: a full disk later would end the program
    if posix_fallocate(f, 0, size) <> 0 then
      raise EInOutError.Create(Format(TextByKey('common-trace-nodisk'), [size div 1048576, folder]));
    FBase := fpMMap(nil, size, PROT_READ or PROT_WRITE, MAP_SHARED, f, 0);
    if FBase = MAP_FAILED then begin FBase := nil; RaiseLastOSError; end;
  finally
    fpClose(f);
  end;
  {$endif}
  FSize := size;
end;

destructor TDiskMemory.Destroy;
begin
  {$ifdef MSWINDOWS}
  if FBase <> nil then UnmapViewOfFile(FBase);
  if FMap <> 0 then CloseHandle(FMap);
  if FFile <> 0 then CloseHandle(FFile);
  {$else}
  if FBase <> nil then fpMUnMap(FBase, FSize);
  {$endif}
  inherited;
end;

class function TDiskMemory.RowSpace(count, itemSize: integer): int64;
begin
  Result := HEADER_ROOM + (int64(count) * itemSize + 31) and not int64(31);
end;

function TDiskMemory.NewRow(count, itemSize: integer): pointer;
type
  // as Free Pascal keeps it before the first item; a negative counter is that of a constant
  TArrayHeader = record
    References: PtrInt;
    High: SizeInt;
  end;
  PArrayHeader = ^TArrayHeader;
begin
  if FUsed + RowSpace(count, itemSize) > FSize then raise EOutOfMemory.Create('disk memory');
  Result := FBase + FUsed + HEADER_ROOM;
  with PArrayHeader(Result - SizeOf(TArrayHeader))^ do begin
    References := -1;
    High := count - 1;
  end;
  inc(FUsed, RowSpace(count, itemSize));
end;

{ TPartialRender }

function Invariant: TFormatSettings;
begin
  Result := DefaultFormatSettings;
  Result.DecimalSeparator := '.';
  Result.ThousandSeparator := #0;
end;

function NumberToText(value: double): string;
begin
  Result := FloatToStrF(value, ffGeneral, 17, 0, Invariant);
end;

function TextCheck(const s: string): string;
begin
  Result := IntToHex(crc32(0, PByte(PChar(s)), Length(s)), 8);
end;

type
  // some blocks at the same time, one for each thread
  TBlockThread = class(TThread)
  private
    FPlanes: TRowPlanes;
    FFirst, FRows, FWidth: integer;
    FData: TBytes;
    FWrites: boolean;
    FProblem: string;
  protected
    procedure Execute; override;
  public
    constructor Create(const planes: TRowPlanes; first, rows, width: integer; const data: TBytes; writes: boolean);
  end;

constructor TBlockThread.Create(const planes: TRowPlanes; first, rows, width: integer; const data: TBytes; writes: boolean);
begin
  FPlanes := planes;
  FFirst := first;
  FRows := rows;
  FWidth := width;
  FData := data;
  FWrites := writes;
  inherited Create(false);
end;

procedure TBlockThread.Execute;
begin
  try
    if FWrites then FData := PackRows(FPlanes, FFirst, FRows, FWidth)
    else UnpackRows(FData, FPlanes, FFirst, FRows, FWidth);
    Breathe;
  except
    on E: Exception do FProblem := E.ClassName + ': ' + E.Message;
  end;
end;

procedure TPartialRender.Damaged;
begin
  raise EPartialRender.Create(Format(TextByKey('partial-damaged'), [FName]));
end;

constructor TPartialRender.Create(const fileName: string);
var
  s: string;
  n, count, rows: longint;
  i: TPartialSection;
  at, index: int64;
  check: longword;
  data: TBytes;
begin
  inherited Create;
  FName := fileName;
  Header := TStringList.Create;
  FStream := TFileStream.Create(fileName, fmOpenRead or fmShareDenyWrite);
  SetLength(s, Length(MAGIC));
  if FStream.Read(s[1], Length(s)) <> Length(s) then s := '';
  FPacked := s = MAGIC_PACKED;
  if not FPacked and (s <> MAGIC) then raise EPartialRender.Create(Format(TextByKey('partial-notone'), [fileName]));
  n := 0;
  if (FStream.Read(n, SizeOf(n)) <> SizeOf(n)) or (n < 8) or (n > FStream.Size - FStream.Position) then Damaged;
  SetLength(s, n);
  FStream.ReadBuffer(s[1], n);
  if TextCheck(Copy(s, 9, MaxInt)) <> Copy(s, 1, 8) then Damaged;
  Delete(s, 1, 8);
  n := Pos(#10#10, s);
  Flame := Copy(s, n + 2, MaxInt);
  Header.Text := Copy(s, 1, n);
  at := FStream.Position;
  for i := Low(i) to High(i) do begin
    FStart[i] := at;
    FSize[i] := Int('section-' + IntToStr(Ord(i)));
    if FSize[i] < 0 then Damaged;
    inc(at, FSize[i]);
  end;
  if FPacked then at := FStream.Size - Length(ENDING);
  SetLength(s, Length(ENDING));
  if FStream.Size = at + Length(ENDING) then begin
    FStream.Position := at;
    FStream.ReadBuffer(s[1], Length(s));
  end;
  if s <> ENDING then Damaged;
  if not FPacked then exit;

  // where the blocks are
  if at < FStart[psPixels] + 12 then Damaged;
  FStream.Position := at - 12;
  FStream.ReadBuffer(index, SizeOf(index));
  FStream.ReadBuffer(check, SizeOf(check));
  if (index < FStart[psPixels]) or (index > at - 12) then Damaged;
  data := nil;
  SetLength(data, at - 12 - index);
  if Length(data) < 8 * 4 then Damaged;
  FStream.Position := index;
  FStream.ReadBuffer(data[0], Length(data));
  if crc32(0, @data[0], Length(data)) <> check then Damaged;
  n := 0;
  for i := Low(i) to High(i) do begin
    if n + 8 > Length(data) then Damaged;
    Move(data[n], rows, 4);
    Move(data[n + 4], count, 4);
    inc(n, 8);
    if (count < 0) or (int64(count) * SizeOf(TPartialBlock) > Length(data) - n) then Damaged;
    FBlocks[i].Rows := rows;
    SetLength(FBlocks[i].Items, count);
    if count > 0 then Move(data[n], FBlocks[i].Items[0], count * SizeOf(TPartialBlock));
    inc(n, count * SizeOf(TPartialBlock));
  end;
end;

function TPartialRender.ReadBlock(section: TPartialSection; i: integer): TBytes;
begin
  Result := nil;
  if i > High(FBlocks[section].Items) then Damaged;
  with FBlocks[section].Items[i] do begin
    if (Size < 1) or (Start < 0) or (Start + Size > FStream.Size) then Damaged;
    SetLength(Result, Size);
    FStream.Position := Start;
    FStream.ReadBuffer(Result[0], Size);
    if crc32(0, @Result[0], Size) <> Check then Damaged;
  end;
end;

destructor TPartialRender.Destroy;
begin
  FStream.Free;
  Header.Free;
  inherited;
end;

function TPartialRender.GetText(const name: string): string;
begin
  Result := Header.Values[name];
end;

function TPartialRender.Int(const name: string): int64;
begin
  Result := StrToInt64Def(Header.Values[name], 0);
end;

function TPartialRender.Number(const name: string): double;
begin
  Result := StrToFloatDef(Header.Values[name], 0, Invariant);
end;

function TPartialRender.Has(section: TPartialSection): boolean;
begin
  Result := FSize[section] > 0;
end;

procedure TPartialRender.Forget(section: TPartialSection);
begin
  FSize[section] := 0;
end;

procedure TPartialRender.UseAsRest(section: TPartialSection; batches: int64);
begin
  FStart[psRest] := FStart[section];
  FSize[psRest] := FSize[section];
  FBlocks[psRest] := FBlocks[section];
  FSize[section] := 0;
  Header.Values['rest-batch'] := IntToStr(batches);
  Header.Values['slice'] := '0';
end;

function TPartialRender.Whole: boolean;
begin
  Result := Number('done') >= 1;
end;

function TPartialRender.Even: boolean;
begin
  Result := Whole or ((Int('slices') = 1) and Has(psWindow) and (Int('batch') > 0));
end;

procedure TPartialRender.ReadRows(section: TPartialSection; const planes: TRowPlanes; first, total, width: integer; threads: integer);
var
  plane, y, size, i, k, n, own, top, bottom: integer;
  at: int64;
  work: array of TBlockThread;
  problem: string;
begin
  if FSize[section] <> planes.RowSize(width) * total then raise EPartialRender.Create(TextByKey('partial-other'));
  if not FPacked then begin
    at := FStart[section];
    for plane := 0 to planes.Count - 1 do begin
      size := width * planes.ItemSize(plane);
      FStream.Position := at + int64(first) * size;
      for y := 0 to High(planes.Buckets) do FStream.ReadBuffer(planes.Row(plane, y)^, size);
      inc(at, int64(total) * size);
    end;
    exit;
  end;

  size := FBlocks[section].Rows;
  if (size < 1) or (Length(FBlocks[section].Items) <> (total + size - 1) div size) then Damaged;
  i := first div size;
  problem := '';
  while (problem = '') and (i * size < first + Length(planes.Buckets)) do begin
    n := Min(Max(1, threads), (first + Length(planes.Buckets) - 1) div size - i + 1);
    work := nil;
    SetLength(work, n);
    try
      for k := 0 to n - 1 do begin
        own := Min(size, total - (i + k) * size);
        top := (i + k) * size - first;
        if (top >= 0) and (top + own <= Length(planes.Buckets)) then
          work[k] := TBlockThread.Create(planes, top, own, width, ReadBlock(section, i + k), false)
        else
          work[k] := TBlockThread.Create(planes.Empty(own, width), 0, own, width, ReadBlock(section, i + k), false);
      end;
    finally
      for k := 0 to n - 1 do
        if work[k] <> nil then begin
          WaitOnly(work[k]);
          if problem = '' then problem := work[k].FProblem;
          top := (i + k) * size - first;
          bottom := top + work[k].FRows;
          if (problem = '') and ((top < 0) or (bottom > Length(planes.Buckets))) then
            // only a part of the block is wanted
            for plane := 0 to planes.Count - 1 do
              for y := Max(0, top) to Min(bottom, Length(planes.Buckets)) - 1 do
                Move(work[k].FPlanes.Row(plane, y - top)^, planes.Row(plane, y)^, width * planes.ItemSize(plane));
          FreeAndNil(work[k]);
        end;
    end;
    inc(i, n);
  end;
  if problem <> '' then Damaged;
end;

procedure TPartialRender.ReadPixels(const colors, alpha, rules: TByteRows; width: integer);
var
  y, rows, i, step: integer;
begin
  if FSize[psPixels] <> int64(Length(colors)) * width * 4 then raise EPartialRender.Create(TextByKey('partial-other'));
  if not FPacked then begin
    FStream.Position := FStart[psPixels];
    for y := 0 to High(colors) do begin
      FStream.ReadBuffer(colors[y]^, width * 3);
      FStream.ReadBuffer(alpha[y]^, width);
    end;
    exit;
  end;
  rows := FBlocks[psPixels].Rows;
  if rows < 1 then Damaged;
  // blocks for each piece: the third one is there if the pixels have different rules (see BackdropFilter)
  step := 2 + Ord(rules <> nil);
  for i := 0 to (Length(colors) - 1) div rows do begin
    UnpackPixels(ReadBlock(psPixels, step * i), Copy(colors, i * rows, rows), width, 3);
    UnpackPixels(ReadBlock(psPixels, step * i + 1), Copy(alpha, i * rows, rows), width, 1);
    if rules <> nil then UnpackPixels(ReadBlock(psPixels, step * i + 2), Copy(rules, i * rows, rows), 4 * width, 1);
  end;
end;

procedure TPartialRender.CopyTo(target: TPartialWriter; section: TPartialSection; const like: TRowPlanes; total, width: integer);
var
  i, rows: integer;
  part: TRowPlanes;
begin
  if FSize[section] = 0 then exit;
  if FPacked then begin
    target.FBlocks[section].Rows := FBlocks[section].Rows;
    for i := 0 to High(FBlocks[section].Items) do target.AddBlock(section, ReadBlock(section, i));
    exit;
  end;
  rows := 1 + BLOCK div width;
  target.FBlocks[section].Rows := rows;
  for i := 0 to (total - 1) div rows do begin
    part := like.Empty(Min(rows, total - i * rows), width);
    ReadRows(section, part, i * rows, total, width);
    target.AddBlock(section, PackRows(part, 0, Length(part.Buckets), width));
  end;
end;

{ TPartialWriter }

constructor TPartialWriter.Create(const fileName, flame: string; header: TStringList; const sizes: array of int64);
var
  s: string;
  n: longint;
  i: integer;
  need, room: int64;
begin
  inherited Create;
  FName := fileName;
  FHeader := TStringList.Create;
  FHeader.Assign(header);
  need := LEAVE_FREE div 16;
  for i := 0 to High(sizes) do begin
    FHeader.Values['section-' + IntToStr(i)] := IntToStr(sizes[i]);
    inc(need, sizes[i] div 4);            // packed they are much less, but how much is not known
  end;
  room := RoomIn(ExtractFilePath(ExpandFileName(fileName)));
  if (room >= 0) and (room < need) then
    raise EInOutError.Create(Format(TextByKey('common-trace-nodisk'), [need div 1048576, ExtractFilePath(ExpandFileName(fileName))]));
  FHeader.LineBreak := #10;
  s := FHeader.Text + #10 + flame;
  s := TextCheck(s) + s;
  FStream := TFileStream.Create(FName + '.new', fmCreate);
  FStream.WriteBuffer(MAGIC_PACKED[1], Length(MAGIC_PACKED));
  n := Length(s);
  FStream.WriteBuffer(n, SizeOf(n));
  FStream.WriteBuffer(s[1], n);
end;

procedure TPartialWriter.AddBlock(section: TPartialSection; const data: TBytes);
var
  b: TPartialBlock;
begin
  b.Start := FStream.Position;
  b.Size := Length(data);
  b.Check := crc32(0, @data[0], Length(data));
  FStream.WriteBuffer(data[0], Length(data));
  with FBlocks[section] do begin
    SetLength(Items, Length(Items) + 1);
    Items[High(Items)] := b;
  end;
end;

procedure TPartialWriter.WriteRows(section: TPartialSection; const planes: TRowPlanes; width, threads: integer);
var
  rows, i, k, n, count: integer;
  work: array of TBlockThread;
  problem: string;
begin
  rows := 1 + BLOCK div width;
  FBlocks[section].Rows := rows;
  count := (Length(planes.Buckets) + rows - 1) div rows;
  i := 0;
  problem := '';
  while (i < count) and (problem = '') do begin
    n := Min(Max(1, threads), count - i);
    work := nil;
    SetLength(work, n);
    for k := 0 to n - 1 do
      work[k] := TBlockThread.Create(planes, (i + k) * rows, Min(rows, Length(planes.Buckets) - (i + k) * rows), width, nil, true);
    try
      for k := 0 to n - 1 do begin
        WaitOnly(work[k]);
        if work[k].FProblem <> '' then problem := work[k].FProblem;
        if problem = '' then AddBlock(section, work[k].FData);
        work[k].FData := nil;
      end;
    finally
      for k := 0 to n - 1 do begin
        WaitOnly(work[k]);
        work[k].Free;
      end;
    end;
    inc(i, n);
  end;
  if problem <> '' then raise EPartialRender.Create(problem);
end;

procedure TPartialWriter.WritePixels(const colors, alpha, rules: TByteRows; width: integer);
var
  i, rows: integer;
begin
  rows := 1 + BLOCK div width;
  FBlocks[psPixels].Rows := rows;
  for i := 0 to (Length(colors) - 1) div rows do begin
    AddBlock(psPixels, PackPixels(Copy(colors, i * rows, rows), width, 3));
    AddBlock(psPixels, PackPixels(Copy(alpha, i * rows, rows), width, 1));
    if rules <> nil then AddBlock(psPixels, PackPixels(Copy(rules, i * rows, rows), 4 * width, 1));
  end;
end;


procedure TPartialWriter.Finish;
var
  index: int64;
  i: TPartialSection;
  data: TBytes;
  n, count: integer;
  check: longword;
begin
  index := FStream.Position;
  n := 0;
  data := nil;
  for i := Low(i) to High(i) do begin
    count := Length(FBlocks[i].Items);
    SetLength(data, n + 8 + count * SizeOf(TPartialBlock));
    Move(FBlocks[i].Rows, data[n], 4);
    Move(count, data[n + 4], 4);
    if count > 0 then Move(FBlocks[i].Items[0], data[n + 8], count * SizeOf(TPartialBlock));
    n := Length(data);
  end;
  check := crc32(0, @data[0], n);
  FStream.WriteBuffer(data[0], n);
  FStream.WriteBuffer(index, SizeOf(index));
  FStream.WriteBuffer(check, SizeOf(check));
  FStream.WriteBuffer(ENDING[1], Length(ENDING));
  {$ifdef MSWINDOWS}
  FlushFileBuffers(FStream.Handle);
  {$else}
  fpFSync(FStream.Handle);
  {$endif}
  FreeAndNil(FStream);
  {$ifdef MSWINDOWS}
  if SysUtils.FileExists(FName) and not SysUtils.DeleteFile(FName) then RaiseLastOSError;
  {$endif}
  if not SysUtils.RenameFile(FName + '.new', FName) then RaiseLastOSError;
  FDone := true;
end;

destructor TPartialWriter.Destroy;
begin
  if FStream <> nil then begin
    FreeAndNil(FStream);
    if not FDone then SysUtils.DeleteFile(FName + '.new');
  end;
  FHeader.Free;
  inherited;
end;

///////////////////////////////////////////////////////////////////////////////

{$ifndef MSWINDOWS}
function ReadAll(const name: string): string;    // these files do not say how long they are
var
  f: TFileStream;
  part: array[0..4095] of char;
  n: integer;
begin
  Result := '';
  if not FileExists(name) then exit;
  try
    f := TFileStream.Create(name, fmOpenRead or fmShareDenyNone);
    try
      repeat
        n := f.Read(part, SizeOf(part));
        if n > 0 then Result := Result + Copy(part, 1, n);
      until n <= 0;
    finally
      f.Free;
    end;
  except
    on EStreamError do Result := '';
  end;
end;

// what is left to the groups of processes this one belongs to: services and containers have their own limits
function MemoryOfGroups(most: int64): int64;
var
  path, s: string;
  p: integer;
  limit, used: int64;

  function Field(const text, name: string): int64;
  var
    i: integer;
  begin
    Result := 0;
    with TStringList.Create do
      try
        Text := StringReplace(text, name + ' ', name + '=', [rfReplaceAll]);
        i := IndexOfName(name);
        if i >= 0 then Result := StrToInt64Def(Trim(ValueFromIndex[i]), 0);
      finally
        Free;
      end;
  end;

begin
  Result := most;
  s := ReadAll('/proc/self/cgroup');
  p := Pos('0::', s);
  if p = 0 then exit;
  path := Trim(Copy(s, p + 3, MaxInt));
  p := Pos(#10, path);
  if p > 0 then SetLength(path, p - 1);
  while true do begin
    if (path <> '') and (path[Length(path)] = '/') then SetLength(path, Length(path) - 1);
    limit := StrToInt64Def(Trim(ReadAll('/sys/fs/cgroup' + path + '/memory.max')), -1);
    if limit > 0 then begin
      s := ReadAll('/sys/fs/cgroup' + path + '/memory.stat');
      // the files that are kept in the memory go away when it is needed
      used := StrToInt64Def(Trim(ReadAll('/sys/fs/cgroup' + path + '/memory.current')), 0)
        - Field(s, 'inactive_file') - Field(s, 'active_file');
      Result := Min(Result, Max(0, limit - Max(0, used)));
    end;
    if path = '' then break;
    path := Copy(path, 1, LastDelimiter('/', path) - 1);
  end;
end;
{$endif}

function UsableMemory: int64;
var
  m: WinCompat.TMemoryStatus;
begin
  m.dwLength := SizeOf(m);
  WinCompat.GlobalMemoryStatus(m);
  Result := m.dwAvailPhys;
  {$ifndef MSWINDOWS}
  Result := MemoryOfGroups(Result);
  {$endif}
end;

const
  // the order in which they are written: what came later is at the end
  StoredMethods: array[0..Ord(High(TNoiseMethod))] of TNoiseMethod = (nmNone, nmAdaptive, nmNonLocal, nmAdaptiveNonLocal, nmBilateral, nmMedian, nmStatistical);
  LAYER_NUMBERS = 8 + Ord(High(TNoiseParam)) + 1;

function NoiseToText(const noise: TNoiseSettings): string;
var
  m, i: integer;
  p: TNoiseParam;
begin
  m := 0;
  for i := 0 to High(StoredMethods) do
    if StoredMethods[i] = noise.Method then m := i;
  with noise do Result := Format('%d,%d,%d,%d,%d,%d,%d,%d', [m, Ord(Space), Detail, Tolerance, Spots, SpotSize, Speckles, Balance]);
  for m := 0 to High(StoredMethods) do
    for p := Low(p) to High(p) do Result := Result + ',' + IntToStr(noise.Values[StoredMethods[m], p]);
  with noise.Zone do Result := Result + Format(',%d,%d,%d,%d', [Left, Top, Right, Bottom]);
  Result := Result + Format(',%d,%d', [noise.Amount, noise.Rest]);
  if not noise.Layered then exit;       // as the versions without layers can read it
  Result := Result + ',' + IntToStr(noise.LayerCount);
  for i := 0 to noise.LayerCount - 1 do
    with noise.Layers[i] do begin
      for m := 0 to High(StoredMethods) do
        if StoredMethods[m] = Method then
          Result := Result + Format(',%d,%d,%d,%d,%d,%d,%d,%d', [PointsFrom, PointsTo, ShapesFrom, ShapesTo, Soft, m, Detail, Amount]);
      for p := Low(p) to High(p) do Result := Result + ',' + IntToStr(Values[p]);
    end;
end;

function NoiseFromText(const text: string; out noise: TNoiseSettings): boolean;
var
  list: TStringList;
  i, count, m, methods: integer;
  old, layered: boolean;
  p, last: TNoiseParam;
  layer: TNoiseLayer;

  function Next: integer;
  begin
    Result := StrToIntDef(list[i], 0);
    inc(i);
  end;

begin
  noise := DefaultNoise;
  list := TStringList.Create;
  try
    list.CommaText := text;
    i := 0;
    // up to 2.4 there were six methods, with nine parameters
    methods := Length(StoredMethods);
    last := High(TNoiseParam);
    if list.Count < 8 + methods * (Ord(last) + 1) then begin
      methods := 6;
      last := npThreshold;
    end;
    count := 8 + methods * (Ord(last) + 1);
    old := list.Count = count - methods;       // those of 1.8 had neither the uniformity nor the zone
    layered := (list.Count > count + 6) and ((list.Count - count - 7) mod LAYER_NUMBERS = 0);
    Result := old or (list.Count = count + 4) or (list.Count = count + 6) or layered;     // up to 2.1 there were neither the amount nor the rest
    if not Result then exit;
    noise.Method := StoredMethods[EnsureRange(Next, 0, methods - 1)];
    noise.Space := TNoiseSpace(EnsureRange(Next, 0, Ord(High(TNoiseSpace))));
    noise.Detail := Next;
    noise.Tolerance := Next;
    noise.Spots := Next;
    noise.SpotSize := Next;
    noise.Speckles := Next;
    noise.Balance := Next;
    for m := 0 to methods - 1 do
      for p := Low(p) to last do
        if old and (p = npUniform) then noise.Values[StoredMethods[m], p] := 0
        else noise.Values[StoredMethods[m], p] := Next;
    if i < list.Count then begin
      noise.Zone.Left := Next;
      noise.Zone.Top := Next;
      noise.Zone.Right := Next;
      noise.Zone.Bottom := Next;
    end;
    if i < list.Count then begin
      noise.Amount := Next;
      noise.Rest := Next;
    end;
    if layered then begin
      Next;
      while i < list.Count do begin
        layer := Default(TNoiseLayer);
        layer.PointsFrom := Next;
        layer.PointsTo := Next;
        layer.ShapesFrom := Next;
        layer.ShapesTo := Next;
        layer.Soft := Next;
        layer.Method := StoredMethods[EnsureRange(Next, 0, High(StoredMethods))];
        layer.Detail := Next;
        layer.Amount := Next;
        for p := Low(p) to High(p) do layer.Values[p] := Next;
        noise.AddLayer(layer);
      end;
    end;
    noise.Limit;
  finally
    list.Free;
  end;
end;

end.
