{ Counters that do not fit in the memory, and renders that are left half done.

  All that is known about the points of a picture is kept in "planes" of rows: the counters, the distances and,
  if the flame needs them, the points of each group. They can be in the memory, in a file of the disk that is
  seen as memory, or in a file that completes the render later. }
unit RenderStore;

{$mode delphi}{$H+}

interface

uses
  Classes, SysUtils, RenderingCommon, ColorReactions, NoiseReduction;

type
  EPartialRender = class(Exception);

  TRowPlanes = record
    Buckets: TBucketArray;
    Depths: TDepthArray;
    Layers: TReactionLayers;
    function Count: integer;
    function ItemSize(plane: integer): integer;
    function RowSize(width: integer): int64;          // of all the planes
    function Row(plane, y: integer): pointer;
    function Text: string;                            // which planes there are
    function Part(first, rows: integer): TRowPlanes;  // the same rows, not a copy
  end;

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

  // file of a render left half done: header, then the sections one after the other
  TPartialSection = (psPixels, psStore, psWindow, psRest);

  TPartialRender = class
  private
    FStream: TFileStream;
    FStart, FSize: array[TPartialSection] of int64;
    function GetText(const name: string): string;
  public
    Header: TStringList;           // name=value
    Flame: string;
    constructor Create(const fileName: string);
    destructor Destroy; override;
    function Has(section: TPartialSection): boolean;
    procedure Forget(section: TPartialSection);
    procedure UseWindowAsRest;     // the whole picture, now calculated in slices
    function Int(const name: string): int64;
    function Number(const name: string): double;
    // rows of a section that has "total" of them
    procedure ReadRows(section: TPartialSection; const planes: TRowPlanes; first, total, width: integer);
    procedure CopyTo(target: TStream; section: TPartialSection);
    function Open(section: TPartialSection): TStream;     // at its beginning
    property Text[const name: string]: string read GetText; default;
  end;

  // It is written with another name, so that the previous one is good until this is complete
  TPartialWriter = class
  private
    FName: string;
    FHeader: TStringList;
    FDone: boolean;
  public
    Stream: TFileStream;
    constructor Create(const fileName, flame: string; header: TStringList; const sizes: array of int64);
    procedure Finish;
    destructor Destroy; override;
  end;

const
  PARTIAL_EXT = '.aporender';

function NewPlanes(const like: TRowPlanes; rows, width: integer; disk: TDiskMemory): TRowPlanes;
procedure WriteRows(target: TStream; const planes: TRowPlanes; width: integer);
procedure CopyRows(const source, target: TRowPlanes; first, width: integer);    // to the rows from "first"
// memory that a program can use without the help of the swap, bytes
function UsableMemory: int64;
function NumberToText(value: double): string;
function NoiseToText(const noise: TNoiseSettings): string;
function NoiseFromText(const text: string; out noise: TNoiseSettings): boolean;

implementation

uses
  {$ifdef MSWINDOWS}Windows,{$else}BaseUnix, Unix,{$endif}
  crc, Math, WinCompat, Translation;

const
  MAGIC = 'APOPHYSIS-HALF-1';
  ENDING = 'COMPLETE';
  LEAVE_FREE = int64(1) shl 30;      // of the disk
  HEADER_ROOM = 32;                  // before each row, for the header of the array; it keeps the rows aligned

{ TRowPlanes }

function TRowPlanes.Count: integer;
begin
  Result := 1 + Ord(Depths <> nil) + Length(Layers.Buckets) + Length(Layers.Index);
end;

function TRowPlanes.ItemSize(plane: integer): integer;
begin
  if plane = 0 then exit(SizeOf(TBucket));
  dec(plane);
  if Depths <> nil then begin
    if plane = 0 then exit(SizeOf(single));
    dec(plane);
  end;
  if plane < Length(Layers.Buckets) then Result := SizeOf(TBucket) else Result := SizeOf(double);
end;

function TRowPlanes.RowSize(width: integer): int64;
var
  i: integer;
begin
  Result := 0;
  for i := 0 to Count - 1 do inc(Result, int64(width) * ItemSize(i));
end;

function TRowPlanes.Row(plane, y: integer): pointer;
begin
  if plane = 0 then exit(@Buckets[y][0]);
  dec(plane);
  if Depths <> nil then begin
    if plane = 0 then exit(@Depths[y][0]);
    dec(plane);
  end;
  if plane < Length(Layers.Buckets) then Result := @Layers.Buckets[plane][y][0]
  else Result := @Layers.Index[plane - Length(Layers.Buckets)][y][0];
end;

function TRowPlanes.Text: string;
var
  i: integer;
begin
  Result := '';
  for i := 0 to Count - 1 do Result := Result + IntToStr(ItemSize(i)) + ',';
end;

function TRowPlanes.Part(first, rows: integer): TRowPlanes;
var
  i: integer;
begin
  Result.Buckets := Copy(Buckets, first, rows);
  Result.Depths := Copy(Depths, first, rows);
  Result.Layers := Layers;
  Result.Layers.Buckets := Copy(Layers.Buckets);
  for i := 0 to High(Layers.Buckets) do Result.Layers.Buckets[i] := Copy(Layers.Buckets[i], first, rows);
  Result.Layers.Index := Copy(Layers.Index);
  for i := 0 to High(Layers.Index) do Result.Layers.Index[i] := Copy(Layers.Index[i], first, rows);
end;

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

procedure WriteRows(target: TStream; const planes: TRowPlanes; width: integer);
var
  plane, y: integer;
begin
  for plane := 0 to planes.Count - 1 do
    for y := 0 to High(planes.Buckets) do target.WriteBuffer(planes.Row(plane, y)^, width * planes.ItemSize(plane));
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

function CheckOf(const s: string): string;
begin
  Result := IntToHex(crc32(0, PByte(PChar(s)), Length(s)), 8);
end;

constructor TPartialRender.Create(const fileName: string);
var
  s: string;
  n: longint;
  i: TPartialSection;
  at: int64;
begin
  inherited Create;
  Header := TStringList.Create;
  FStream := TFileStream.Create(fileName, fmOpenRead or fmShareDenyWrite);
  SetLength(s, Length(MAGIC));
  if FStream.Read(s[1], Length(s)) <> Length(s) then s := '';
  if s <> MAGIC then raise EPartialRender.Create(Format(TextByKey('partial-notone'), [fileName]));
  n := 0;
  if (FStream.Read(n, SizeOf(n)) <> SizeOf(n)) or (n < 8) or (n > FStream.Size - FStream.Position) then raise EPartialRender.Create(Format(TextByKey('partial-damaged'), [fileName]));
  SetLength(s, n);
  FStream.ReadBuffer(s[1], n);
  if CheckOf(Copy(s, 9, MaxInt)) <> Copy(s, 1, 8) then raise EPartialRender.Create(Format(TextByKey('partial-damaged'), [fileName]));
  Delete(s, 1, 8);
  n := Pos(#10#10, s);
  Flame := Copy(s, n + 2, MaxInt);
  Header.Text := Copy(s, 1, n);
  at := FStream.Position;
  for i := Low(i) to High(i) do begin
    FStart[i] := at;
    FSize[i] := Int('section-' + IntToStr(Ord(i)));
    if FSize[i] < 0 then raise EPartialRender.Create(Format(TextByKey('partial-damaged'), [fileName]));
    inc(at, FSize[i]);
  end;
  SetLength(s, Length(ENDING));
  if FStream.Size = at + Length(ENDING) then begin
    FStream.Position := at;
    FStream.ReadBuffer(s[1], Length(s));
  end;
  if s <> ENDING then raise EPartialRender.Create(Format(TextByKey('partial-damaged'), [fileName]));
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

procedure TPartialRender.UseWindowAsRest;
begin
  FStart[psRest] := FStart[psWindow];
  FSize[psRest] := FSize[psWindow];
  FSize[psWindow] := 0;
  Header.Values['rest-batch'] := Header.Values['batch'];
end;

function TPartialRender.Open(section: TPartialSection): TStream;
begin
  FStream.Position := FStart[section];
  Result := FStream;
end;

procedure TPartialRender.ReadRows(section: TPartialSection; const planes: TRowPlanes; first, total, width: integer);
var
  plane, y, size: integer;
  at: int64;
begin
  if FSize[section] <> planes.RowSize(width) * total then raise EPartialRender.Create(TextByKey('partial-other'));
  at := FStart[section];
  for plane := 0 to planes.Count - 1 do begin
    size := width * planes.ItemSize(plane);
    FStream.Position := at + int64(first) * size;
    for y := 0 to High(planes.Buckets) do FStream.ReadBuffer(planes.Row(plane, y)^, size);
    inc(at, int64(total) * size);
  end;
end;

procedure TPartialRender.CopyTo(target: TStream; section: TPartialSection);
begin
  // TStream.CopyFrom takes 0 as "all of it"
  if FSize[section] > 0 then target.CopyFrom(Open(section), FSize[section]);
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
    inc(need, sizes[i]);
  end;
  room := RoomIn(ExtractFilePath(ExpandFileName(fileName)));
  if (room >= 0) and (room < need) then
    raise EInOutError.Create(Format(TextByKey('common-trace-nodisk'), [need div 1048576, ExtractFilePath(ExpandFileName(fileName))]));
  FHeader.LineBreak := #10;
  s := FHeader.Text + #10 + flame;
  s := CheckOf(s) + s;
  Stream := TFileStream.Create(FName + '.new', fmCreate);
  Stream.WriteBuffer(MAGIC[1], Length(MAGIC));
  n := Length(s);
  Stream.WriteBuffer(n, SizeOf(n));
  Stream.WriteBuffer(s[1], n);
end;

procedure TPartialWriter.Finish;
begin
  Stream.WriteBuffer(ENDING[1], Length(ENDING));
  {$ifdef MSWINDOWS}
  FlushFileBuffers(Stream.Handle);
  {$else}
  fpFSync(Stream.Handle);
  {$endif}
  FreeAndNil(Stream);
  {$ifdef MSWINDOWS}
  if SysUtils.FileExists(FName) and not SysUtils.DeleteFile(FName) then RaiseLastOSError;
  {$endif}
  if not SysUtils.RenameFile(FName + '.new', FName) then RaiseLastOSError;
  FDone := true;
end;

destructor TPartialWriter.Destroy;
begin
  if Stream <> nil then begin
    FreeAndNil(Stream);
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

function NoiseToText(const noise: TNoiseSettings): string;
var
  m: TNoiseMethod;
  p: TNoiseParam;
begin
  with noise do Result := Format('%d,%d,%d,%d,%d,%d,%d,%d', [Ord(Method), Ord(Space), Detail, Tolerance, Spots, SpotSize, Speckles, Balance]);
  for m := Low(m) to High(m) do
    for p := Low(p) to High(p) do Result := Result + ',' + IntToStr(noise.Values[m, p]);
end;

function NoiseFromText(const text: string; out noise: TNoiseSettings): boolean;
var
  list: TStringList;
  i: integer;
  m: TNoiseMethod;
  p: TNoiseParam;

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
    Result := list.Count = 8 + (Ord(High(TNoiseMethod)) + 1) * (Ord(High(TNoiseParam)) + 1);
    if not Result then exit;
    noise.Method := TNoiseMethod(EnsureRange(Next, 0, Ord(High(TNoiseMethod))));
    noise.Space := TNoiseSpace(EnsureRange(Next, 0, Ord(High(TNoiseSpace))));
    noise.Detail := Next;
    noise.Tolerance := Next;
    noise.Spots := Next;
    noise.SpotSize := Next;
    noise.Speckles := Next;
    noise.Balance := Next;
    for m := Low(m) to High(m) do
      for p := Low(p) to High(p) do noise.Values[m, p] := Next;
    noise.Limit;
  finally
    list.Free;
  end;
end;

end.
