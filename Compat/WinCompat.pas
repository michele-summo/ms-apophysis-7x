{ Sostituti minimi delle API Windows usate da Apophysis, per Free Pascal/Lazarus.
  Nelle clausole uses LCLIntf, LCLType, WinCompat prendono il posto di Windows. }
unit WinCompat;
{$mode delphi}{$H+}
interface
uses {$ifdef MSWINDOWS}Windows,{$endif} SysUtils, Classes, LCLIntf, LCLType, LMessages, Types;

type
  TMessage = LMessages.TLMessage;
  TWMEraseBkgnd = LMessages.TLMEraseBkgnd;
  TWMSetFocus = LMessages.TLMSetFocus;
  TWMKillFocus = LMessages.TLMKillFocus;
  TWMKey = LMessages.TLMKey;
  PRGBTriple = ^TRGBTriple;
  TRGBTriple = packed record rgbtBlue, rgbtGreen, rgbtRed: Byte; end;
  TMemoryStatus = record
    dwLength, dwMemoryLoad: DWORD;
    dwTotalPhys, dwAvailPhys, dwTotalPageFile, dwAvailPageFile,
    dwTotalVirtual, dwAvailVirtual: Int64;
  end;
  TSystemInfo = record dwNumberOfProcessors: DWORD; end;

const
  {$ifdef MSWINDOWS}
  HKEY_CURRENT_USER = Windows.HKEY_CURRENT_USER;
  HKEY_LOCAL_MACHINE = Windows.HKEY_LOCAL_MACHINE;
  HKEY_CLASSES_ROOT = Windows.HKEY_CLASSES_ROOT;
  {$endif}
  WM_APP = $8000;
  WM_USER = LM_USER;
  WM_ERASEBKGND = LM_ERASEBKGND;
  WM_SETFOCUS = LM_SETFOCUS;
  WM_KILLFOCUS = LM_KILLFOCUS;
  WM_GETDLGCODE = LM_GETDLGCODE;
  WM_SIZE = LM_SIZE;
  WM_PAINT = LM_PAINT;
  LOCALE_SYSTEM_DEFAULT = $800;
  EWX_POWEROFF = 8; EWX_FORCE = 4;
  THREAD_PRIORITY_NORMAL = 0;
  THREAD_PRIORITY_BELOW_NORMAL = -1;

procedure GlobalMemoryStatus(var s: TMemoryStatus);
procedure GetSystemInfo(var s: TSystemInfo);
function InterlockedIncrement(var n: LongInt): LongInt;
function LoadLibrary(name: PChar): TLibHandle;
function GetProcAddress(h: TLibHandle; name: PChar): Pointer;
function FreeLibrary(h: TLibHandle): Boolean;
procedure InitializeCriticalSection(var cs: TRTLCriticalSection);
procedure DeleteCriticalSection(var cs: TRTLCriticalSection);
procedure EnterCriticalSection(var cs: TRTLCriticalSection);
procedure LeaveCriticalSection(var cs: TRTLCriticalSection);
procedure CopyMemory(dst, src: Pointer; n: PtrInt);
procedure Sleep(ms: Cardinal);
// Waits for a thread without doing anything else. In the main thread TThread.WaitFor also runs what other
// threads have queued: a window could start again the very calculation that is waiting.
// Only for threads that never call Synchronize and have no OnTerminate.
procedure WaitOnly(thread: TThread);
procedure OutputDebugString(s: PChar);
function GetLastError: Integer;
function ShellExecute(wnd: THandle; op, fileName, params, dir: PChar; show: Integer): PtrInt;
var OpenInstead: procedure(const what: string) = nil;   // the tests do not open the browser
function CopyFile(src, dst: PChar; failIfExists: Boolean): Boolean;
function CreateDirectory(name: PChar; attrs: Pointer): Boolean;
procedure GetLocaleFormatSettings(lcid: Integer; var fs: TFormatSettings);

implementation
uses dynlibs, FileUtil, LazFileUtils;

procedure WaitOnly(thread: TThread);
begin
  {$ifdef MSWINDOWS}
  WaitForSingleObject(thread.Handle, INFINITE);
  {$else}
  while not thread.Finished do SysUtils.Sleep(1);
  thread.WaitFor;        // it has ended: only its resources are released
  {$endif}
end;

{$ifdef MSWINDOWS}
type
  TMemoryStatusEx = record
    dwLength, dwMemoryLoad: DWORD;
    ullTotalPhys, ullAvailPhys, ullTotalPageFile, ullAvailPageFile,
    ullTotalVirtual, ullAvailVirtual, ullAvailExtendedVirtual: Int64;
  end;

function GlobalMemoryStatusEx(var m: TMemoryStatusEx): LongBool; stdcall; external 'kernel32.dll';

procedure GlobalMemoryStatus(var s: TMemoryStatus);
var m: TMemoryStatusEx;
begin
  FillChar(s, SizeOf(s), 0); FillChar(m, SizeOf(m), 0);
  m.dwLength := SizeOf(m); GlobalMemoryStatusEx(m);
  s.dwLength := SizeOf(s); s.dwMemoryLoad := m.dwMemoryLoad;
  s.dwTotalPhys := m.ullTotalPhys; s.dwAvailPhys := m.ullAvailPhys;
  s.dwTotalPageFile := m.ullTotalPageFile; s.dwAvailPageFile := m.ullAvailPageFile;
  s.dwTotalVirtual := m.ullTotalVirtual; s.dwAvailVirtual := m.ullAvailVirtual;
end;

procedure GetSystemInfo(var s: TSystemInfo);
var i: Windows.TSystemInfo;
begin
  Windows.GetSystemInfo(i);
  s.dwNumberOfProcessors := i.dwNumberOfProcessors;
end;
{$else}
function MemInfo(const key: string): Int64;
var f: TextFile; s: string; p: Integer;
begin
  Result := 0;
  AssignFile(f, '/proc/meminfo'); {$I-} Reset(f); {$I+}
  if IOResult <> 0 then Exit;
  while not Eof(f) do begin
    ReadLn(f, s);
    if Pos(key + ':', s) = 1 then begin
      s := Trim(Copy(s, Length(key) + 2, MaxInt));
      p := Pos(' ', s); if p > 0 then SetLength(s, p - 1);
      Result := StrToInt64Def(s, 0) * 1024; Break;
    end;
  end;
  CloseFile(f);
end;

procedure GlobalMemoryStatus(var s: TMemoryStatus);
begin
  FillChar(s, SizeOf(s), 0);
  s.dwLength := SizeOf(s);
  s.dwTotalPhys := MemInfo('MemTotal'); s.dwAvailPhys := MemInfo('MemAvailable');
  s.dwTotalPageFile := MemInfo('SwapTotal'); s.dwAvailPageFile := MemInfo('SwapFree');
  s.dwTotalVirtual := s.dwTotalPhys + s.dwTotalPageFile;
  s.dwAvailVirtual := s.dwAvailPhys + s.dwAvailPageFile;
end;

function sysconf(n: LongInt): PtrInt; cdecl; external 'c';

procedure GetSystemInfo(var s: TSystemInfo);
begin
  s.dwNumberOfProcessors := sysconf(84 {_SC_NPROCESSORS_ONLN});
  if Integer(s.dwNumberOfProcessors) < 1 then s.dwNumberOfProcessors := 1;
end;
{$endif}

function InterlockedIncrement(var n: LongInt): LongInt;
begin Result := System.InterlockedIncrement(n); end;

function LoadLibrary(name: PChar): TLibHandle;
begin Result := dynlibs.LoadLibrary(string(name)); end;

function GetProcAddress(h: TLibHandle; name: PChar): Pointer;
begin Result := dynlibs.GetProcedureAddress(h, string(name)); end;

function FreeLibrary(h: TLibHandle): Boolean;
begin Result := dynlibs.UnloadLibrary(h); end;

procedure InitializeCriticalSection(var cs: TRTLCriticalSection);
begin System.InitCriticalSection(cs); end;

procedure DeleteCriticalSection(var cs: TRTLCriticalSection);
begin System.DoneCriticalSection(cs); end;

procedure EnterCriticalSection(var cs: TRTLCriticalSection);
begin System.EnterCriticalSection(cs); end;

procedure LeaveCriticalSection(var cs: TRTLCriticalSection);
begin System.LeaveCriticalSection(cs); end;

procedure CopyMemory(dst, src: Pointer; n: PtrInt);
begin Move(src^, dst^, n); end;

procedure Sleep(ms: Cardinal);
begin SysUtils.Sleep(ms); end;

function GetLastError: Integer;
begin Result := GetLastOSError; end;

procedure OutputDebugString(s: PChar);
begin if GetEnvironmentVariable('APO_DEBUG') <> '' then WriteLn(StdErr, s); end;

function ShellExecute(wnd: THandle; op, fileName, params, dir: PChar; show: Integer): PtrInt;
var s: string; ok: Boolean;
begin
  s := fileName;
  if Assigned(OpenInstead) then begin OpenInstead(s); Exit(33); end;
  if (Pos('://', s) > 0) or (Pos('mailto:', s) = 1) then ok := OpenURL(s) else ok := OpenDocument(s);
  if ok then Result := 33 else Result := 2;
end;

function CopyFile(src, dst: PChar; failIfExists: Boolean): Boolean;
begin
  if failIfExists and FileExistsUTF8(dst) then Exit(False);
  Result := FileUtil.CopyFile(src, dst);
end;

function CreateDirectory(name: PChar; attrs: Pointer): Boolean;
begin Result := ForceDirectories(string(name)); end;

procedure GetLocaleFormatSettings(lcid: Integer; var fs: TFormatSettings);
begin fs := DefaultFormatSettings; end;

end.
