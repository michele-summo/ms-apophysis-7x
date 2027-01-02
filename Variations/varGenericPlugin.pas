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

{
  Variation Plugin DLL support for Apophysis:
  Generic Plugin Support Unit
  Started by Jed Kelsey, June 2007

  
  Portions Copyright (C) 2008 Joel Faber

  February 2008:
   - Remove 30 plugin limit
   - Reset variables
}

unit varGenericPlugin;

interface

uses
  dynlibs, BaseVariation,  XFormMan,  Settings,
  Classes,  //TStrings/TStringList
  SysUtils, //FindFirst/FindNext/FindClose
  Forms;  //MessageBox

type
  TPluginVariationClass = class of TPluginVariation;

  TPluginRandom = function: double; cdecl;

  TPluginData = record
    Instance: Integer;
    PluginHandle: TLibHandle;   // THandle has only 32 bits on Linux
    PluginClass: TPluginVariationClass;

    PluginVarGetName:           function: PAnsiChar; cdecl;
    PluginVarGetNrVariables:    function: Integer; cdecl;
    PluginVarGetVariableNameAt: function(const Index: integer): PAnsiChar; cdecl;

    PluginVarCreate:       function: Pointer; cdecl;
    PluginVarDestroy:      function(var MyVariation: Pointer): LongBool; cdecl;
    PluginVarInit:         function(MyVariation, FPx, FPy, FTx, FTy: Pointer; vvar: double): LongBool; cdecl;
    PluginVarInit3D:       function(MyVariation, FPx, FPy, FPz, FTx, FTy, FTz: Pointer; vvar: double): LongBool; cdecl;
    PluginVarInitDC:       function(MyVariation, FPx, FPy, FPz, FTx, FTy, FTz, color: Pointer; vvar, a, b, c, d, e, f: double): LongBool; cdecl;
    PluginVarPrepare:      function(MyVariation: Pointer): LongBool; cdecl;
    PluginVarCalc:         function(MyVariation: Pointer): LongBool; cdecl;
    PluginVarGetVariable:  function(MyVariation: Pointer; const Name: PAnsiChar; var value: double): LongBool; cdecl;
    PluginVarSetVariable:  function(MyVariation: Pointer; const Name: PAnsiChar; var value: double): LongBool; cdecl;
    PluginVarResetVariable:function(MyVariation: Pointer; const Name: PAnsiChar) : LongBool; cdecl;
    // optional: sensible random values for the parameters
    PluginVarRandomize:    function(MyVariation: Pointer; Random: TPluginRandom): LongBool; cdecl;
    // optional: the group where it is listed, and whether it is the formula of an old version
    PluginVarGetGroup:     function: PAnsiChar; cdecl;
    PluginVarIsLegacy:     function: LongBool; cdecl;
  end;
  PPluginData = ^TPluginData;

  TVariationPluginLoader = class;

  // Proxy for one plugin variation of one transform. The plugin's own data is only created
  // when the variation is used or one of its parameters is changed.
  TPluginVariation = class(TBaseVariation)

  private
    Loader: TVariationPluginLoader;
    MyVariation : Pointer;
    function Activate: boolean;
    procedure Skip;
  public
    constructor Create(ALoader: TVariationPluginLoader);
    destructor Destroy; override;

    class function GetName: string; override;
    class function GetInstance: TBaseVariation; override;

    function GetNrVariables: integer; override;
    function GetVariableNameAt(const Index: integer): string; override;

    function SetVariable(const Name: string; var value: double): boolean; override;
    function GetVariable(const Name: string; var value: double): boolean; override;
    function ResetVariable(const Name: string): boolean; override;
    function Randomize: boolean; override;

    procedure Prepare; override;
    procedure CalcFunction; override;
    procedure GetCalcFunction(var f: TCalcFunction); override;
    property Active: Pointer read MyVariation;
  end;

  // One plugin file. Name and parameters come from the catalog: the file is loaded on first use.
  TVariationPluginLoader = class (TVariationLoader)
  public
    destructor Destroy; override;

    function GetName: string; override;
    function GetInstance: TBaseVariation; override;
    function GetNrVariables: integer; override;
    function GetVariableNameAt(const Index: integer): string; override;

    function CanRandomize: boolean; override;
    function GroupKey: string; override;
    function IsLegacy: boolean; override;

    function Load: boolean;   // thread safe; false if the file cannot be used
    function Loaded: boolean;
    function IndexOfVariable(const AName: string): integer;
    function ToCatalog: string;
    function FromCatalog(const line: string): boolean;

  private
    PluginData : TPluginData;
    FileName, Key, Name, Group: string;
    Has3D, HasDC, HasRandom, Legacy, Ready, Failed: boolean;
    VarNames: array of string;
    Defaults: array of double;
    function Open(out problem: string): boolean;
    procedure Describe;
    procedure ShowProblem(Data: PtrInt);
  end;

var
  // without windows: the problems are left in PluginMessages instead of being shown
  PluginErrorsToConsole: boolean = false;
  PluginMessages: string = '';
  // plugins which could not be loaded when they were needed
  PluginFailures: integer = 0;

procedure InitializePlugins;
// loads the plugins enabled for random flames in the options
procedure LoadRandomPlugins;
function LoadedPluginCount: integer;
// bits of the processor that the file is made for: CurrentPlatform is the good one, 0 is unknown
function GetPlatformOf(dllPath: string): integer;
// name of the file which remembers names and parameters of the plugins
function PluginCatalogFile: string;

var
  // called after each plugin file, e.g. to show the progress (nil = not used)
  PluginProgress: procedure(done, total: integer) = nil;

const PluginMask = {$ifdef MSWINDOWS}'*.dll'{$else}'*.so'{$endif};

const CurrentPlatform =
  $00000040
;

  //////////////////////////////////////////////////////////////////////

implementation

uses
  LCLIntf, LCLType, WinCompat, //LoadLibrary
  Math, StrUtils, SyncObjs,
  Global, Translation;

var
  LoadLock: TCriticalSection;
  CatalogFormat: TFormatSettings;

const
  CatalogVersion = 'ApophysisMS plugins 3';

{ TVariationPluginLoader }

destructor TVariationPluginLoader.Destroy;
begin
  if PluginData.PluginHandle <> 0 then FreeLibrary(PluginData.PluginHandle);
  inherited;
end;

function TVariationPluginLoader.GetName: string;
begin
  Result := Name;
end;

function TVariationPluginLoader.GetInstance: TBaseVariation;
begin
  Result := TPluginVariation.Create(self);
end;

function TVariationPluginLoader.GetNrVariables: integer;
begin
  Result := Length(VarNames);
end;

function TVariationPluginLoader.GetVariableNameAt(const Index: integer): string;
begin
  Result := VarNames[Index];
end;

function TVariationPluginLoader.IndexOfVariable(const AName: string): integer;
begin
  for Result := 0 to High(VarNames) do
    if VarNames[Result] = AName then exit;
  Result := -1;
end;

function TVariationPluginLoader.CanRandomize: boolean;
begin
  Result := HasRandom and (Length(VarNames) > 0);
end;

function TVariationPluginLoader.GroupKey: string;
begin
  Result := Group;
end;

function TVariationPluginLoader.IsLegacy: boolean;
begin
  Result := Legacy;
end;

function TVariationPluginLoader.Loaded: boolean;
begin
  Result := Ready;
end;

///////////////////////////////////////////////////////////////////////////////
// Opens the file and finds its functions
function TVariationPluginLoader.Open(out problem: string): boolean;
begin
  Result := false;
  problem := '';
  with PluginData do begin
    PluginHandle := LoadLibrary(PChar(FileName));
    if PluginHandle = 0 then begin
      problem := Format(TextByKey('plugins-cannotopen'), [ExtractFileName(FileName), Int64(GetLastError), SysErrorMessage(GetLastError)]);
      exit;
    end;
    @PluginVarGetName           := GetProcAddress(PluginHandle,'PluginVarGetName');
    @PluginVarGetNrVariables    := GetProcAddress(PluginHandle,'PluginVarGetNrVariables');
    @PluginVarGetVariableNameAt := GetProcAddress(PluginHandle,'PluginVarGetVariableNameAt');
    @PluginVarCreate            := GetProcAddress(PluginHandle,'PluginVarCreate');
    @PluginVarDestroy           := GetProcAddress(PluginHandle,'PluginVarDestroy');
    @PluginVarInit              := GetProcAddress(PluginHandle,'PluginVarInit');
    @PluginVarInit3D            := GetProcAddress(PluginHandle,'PluginVarInit3D');
    @PluginVarInitDC            := GetProcAddress(PluginHandle,'PluginVarInitDC');
    @PluginVarPrepare           := GetProcAddress(PluginHandle,'PluginVarPrepare');
    @PluginVarCalc              := GetProcAddress(PluginHandle,'PluginVarCalc');
    @PluginVarGetVariable       := GetProcAddress(PluginHandle,'PluginVarGetVariable');
    @PluginVarSetVariable       := GetProcAddress(PluginHandle,'PluginVarSetVariable');
    @PluginVarResetVariable     := GetProcAddress(PluginHandle,'PluginVarResetVariable');
    @PluginVarRandomize         := GetProcAddress(PluginHandle,'PluginVarRandomize');
    @PluginVarGetGroup          := GetProcAddress(PluginHandle,'PluginVarGetGroup');
    @PluginVarIsLegacy          := GetProcAddress(PluginHandle,'PluginVarIsLegacy');
    if (@PluginVarGetName = nil) or (@PluginVarGetNrVariables = nil) or (@PluginVarGetVariableNameAt = nil)
      or (@PluginVarCreate = nil) or (@PluginVarDestroy = nil) or (@PluginVarPrepare = nil) or (@PluginVarCalc = nil)
      or (@PluginVarGetVariable = nil) or (@PluginVarSetVariable = nil)
      or ((@PluginVarInit = nil) and (@PluginVarInit3D = nil) and (@PluginVarInitDC = nil)) then begin
      problem := Format(TextByKey('plugins-invalid'), [ExtractFileName(FileName)]);
      FreeLibrary(PluginHandle);
      PluginHandle := 0;
      exit;
    end;
  end;
  Result := true;
end;

// Reads name, group, parameters and their initial values from the open file
procedure TVariationPluginLoader.Describe;
var
  i: integer;
  v: Pointer;
begin
  with PluginData do begin
    Name := String(PluginVarGetName);
    Has3D := @PluginVarInit3D <> nil;
    HasDC := @PluginVarInitDC <> nil;
    HasRandom := @PluginVarRandomize <> nil;
    if @PluginVarGetGroup <> nil then Group := String(PluginVarGetGroup) else Group := '';
    Legacy := (@PluginVarIsLegacy <> nil) and PluginVarIsLegacy;
    SetLength(VarNames, PluginVarGetNrVariables);
    SetLength(Defaults, Length(VarNames));
    v := PluginVarCreate;
    for i := 0 to High(VarNames) do begin
      VarNames[i] := String(PluginVarGetVariableNameAt(i));
      Defaults[i] := 0;
      PluginVarGetVariable(v, PAnsiChar(AnsiString(VarNames[i])), Defaults[i]);
    end;
    PluginVarDestroy(v);
  end;
end;

function TVariationPluginLoader.Load: boolean;
var
  problem: string;
begin
  if Loaded then exit(true);
  LoadLock.Enter;
  try
    if not Ready and not Failed then begin
      if Open(problem) then begin
        // the file may have been replaced after the catalog was read
        if (String(PluginData.PluginVarGetName) <> Name) or (PluginData.PluginVarGetNrVariables <> Length(VarNames)) then
          problem := Format(TextByKey('plugins-changed'), [ExtractFileName(FileName)]);
      end;
      if problem <> '' then begin
        Failed := true;
        inc(PluginFailures);
        PluginMessages := PluginMessages + problem + #13#10;
        if not PluginErrorsToConsole then Application.QueueAsyncCall(ShowProblem, 0);
      end else begin
        WriteBarrier;   // the other threads look at Ready without the lock
        Ready := true;
      end;
    end;
  finally
    LoadLock.Leave;
  end;
  Result := Loaded;
end;

procedure TVariationPluginLoader.ShowProblem(Data: PtrInt);
var
  s: string;
begin
  LoadLock.Enter;
  s := PluginMessages;
  PluginMessages := '';
  LoadLock.Leave;
  if s <> '' then
    Application.MessageBox(PChar(TextByKey('plugins-problems') + #13#10#13#10 + s), PChar(TextByKey('plugins-warningtitle')), MB_ICONWARNING or MB_OK);
end;

///////////////////////////////////////////////////////////////////////////////
// One line for each file: file, size and date, name, features, group, then parameter=initial value
function TVariationPluginLoader.ToCatalog: string;
var
  i: integer;
begin
  Result := ExtractFileName(FileName) + #9 + Key + #9 + Name + #9 + IfThen(Has3D, '3') + IfThen(HasDC, 'C') + IfThen(HasRandom, 'R')
    + IfThen(Legacy, 'L') + #9 + Group;
  for i := 0 to High(VarNames) do
    Result := Result + #9 + VarNames[i] + '=' + FloatToStrF(Defaults[i], ffGeneral, 17, 0, CatalogFormat);
end;

function TVariationPluginLoader.FromCatalog(const line: string): boolean;
var
  p: TStringList;
  i, n: integer;
begin
  Result := false;
  p := TStringList.Create;
  try
    p.StrictDelimiter := true;
    p.QuoteChar := #0;
    p.Delimiter := #9;
    p.DelimitedText := line;
    if (p.Count < 5) or (p[1] <> Key) or (p[2] = '') then exit;
    if FileName = '' then FileName := PluginPath + p[0];
    Name := p[2];
    Has3D := Pos('3', p[3]) > 0;
    HasDC := Pos('C', p[3]) > 0;
    HasRandom := Pos('R', p[3]) > 0;
    Legacy := Pos('L', p[3]) > 0;
    Group := p[4];
    SetLength(VarNames, p.Count - 5);
    SetLength(Defaults, p.Count - 5);
    for i := 0 to High(VarNames) do begin
      n := Pos('=', p[i + 5]);
      VarNames[i] := Copy(p[i + 5], 1, n - 1);
      if (n < 2) or not TryStrToFloat(Copy(p[i + 5], n + 1, MaxInt), Defaults[i], CatalogFormat) then exit;
    end;
    Result := true;
  finally
    p.Free;
  end;
end;

{ TPluginVariation }

constructor TPluginVariation.Create(ALoader: TVariationPluginLoader);
begin
  Loader := ALoader;
end;

destructor TPluginVariation.Destroy;
begin
  if MyVariation <> nil then Loader.PluginData.PluginVarDestroy(MyVariation);
  inherited;
end;

function TPluginVariation.Activate: boolean;
begin
  if (MyVariation = nil) and Loader.Load then
    MyVariation := Loader.PluginData.PluginVarCreate;
  Result := MyVariation <> nil;
end;

///////////////////////////////////////////////////////////////////////////////
procedure TPluginVariation.Prepare;
begin
  if (vvar = 0) or not Activate then exit;
  with Loader.PluginData do begin
    if @PluginVarInitDC <> nil then
      PluginVarInitDC(MyVariation, Pointer(FPX), Pointer(FPy), Pointer(FPz), Pointer(FTx), Pointer(FTy), Pointer(FTz), Pointer(color), vvar, a, b, c, d, e, f)
    else if @PluginVarInit3D <> nil then
      PluginVarInit3D(MyVariation, Pointer(FPX), Pointer(FPy), Pointer(FPz), Pointer(FTx), Pointer(FTy), Pointer(FTz), vvar)
    else
      PluginVarInit(MyVariation, Pointer(FPX), Pointer(FPy), Pointer(FTx), Pointer(FTy), vvar);
    PluginVarPrepare(MyVariation);
  end;
end;

procedure TPluginVariation.CalcFunction;
begin
  Loader.PluginData.PluginVarCalc(MyVariation);
end;

procedure TPluginVariation.Skip;
begin
end;

procedure TPluginVariation.GetCalcFunction(var f: TCalcFunction);
begin
  if MyVariation = nil then
    f := Skip
  else begin
    // straight to the function of the plugin: the hidden parameter of a method is passed as the first one of C
    TMethod(f).Code := @Loader.PluginData.PluginVarCalc;
    TMethod(f).Data := MyVariation;
  end;
end;

///////////////////////////////////////////////////////////////////////////////
class function TPluginVariation.GetInstance: TBaseVariation;
begin
  Result := nil;
end;

class function TPluginVariation.GetName: string;
begin
  Result := '';
end;

function TPluginVariation.GetNrVariables: integer;
begin
  Result := Loader.GetNrVariables;
end;

function TPluginVariation.GetVariableNameAt(const Index: integer): string;
begin
  Result := Loader.GetVariableNameAt(Index);
end;

///////////////////////////////////////////////////////////////////////////////
function TPluginVariation.SetVariable(const Name: string; var value: double): boolean;
var
  i: integer;
begin
  i := Loader.IndexOfVariable(Name);
  Result := i >= 0;
  // an unused variation already has the initial values
  if not Result or ((MyVariation = nil) and (value = Loader.Defaults[i])) then exit;
  if Activate then
    Result := Loader.PluginData.PluginVarSetVariable(MyVariation, PAnsiChar(AnsiString(Name)), value);
end;

function TPluginVariation.GetVariable(const Name: string; var value: double): boolean;
var
  i: integer;
begin
  i := Loader.IndexOfVariable(Name);
  Result := i >= 0;
  if not Result then exit;
  if MyVariation <> nil then
    Result := Loader.PluginData.PluginVarGetVariable(MyVariation, PAnsiChar(AnsiString(Name)), value)
  else
    value := Loader.Defaults[i];
end;

function TPluginVariation.ResetVariable(const Name: string) : boolean;
var
  dummy: double;
begin
  Result := Loader.IndexOfVariable(Name) >= 0;
  if not Result or (MyVariation = nil) then exit;
  if @Loader.PluginData.PluginVarResetVariable <> nil then
    Result := Loader.PluginData.PluginVarResetVariable(MyVariation, PAnsiChar(AnsiString(Name)))
  else begin
    dummy := 0;
    Result := Loader.PluginData.PluginVarSetVariable(MyVariation, PAnsiChar(AnsiString(Name)), dummy);
  end;
end;

function NextRandom: double; cdecl;
begin
  Result := Random;
end;

function TPluginVariation.Randomize: boolean;
begin
  Result := Loader.CanRandomize and Activate and (@Loader.PluginData.PluginVarRandomize <> nil)
    and Loader.PluginData.PluginVarRandomize(MyVariation, @NextRandom);
end;

// Riconosce le plugin native: ELF per x86-64 su Linux, PE su Windows
function GetPlatformOf(dllPath: string): integer;
var
  fs: TFileStream;
  h: array[0..63] of byte;
  offset: longint;
  machine: word;
begin
  Result := 0;
  fs := TFileStream.Create(dllPath, fmOpenRead or fmShareDenyNone);
  try
    if fs.Read(h, SizeOf(h)) = SizeOf(h) then
      if (h[0] = $7F) and (h[1] = Ord('E')) and (h[2] = Ord('L')) and (h[3] = Ord('F'))
        and (h[4] = 2) and (h[18] = 62) then
        Result := {$ifdef MSWINDOWS}0{$else}$00000040{$endif}
      else if (h[0] = Ord('M')) and (h[1] = Ord('Z')) then begin
        Move(h[60], offset, 4);
        fs.Position := offset + 4;
        if fs.Read(machine, 2) = 2 then
          case machine of
            $8664: Result := {$ifdef MSWINDOWS}$00000040{$else}0{$endif};
            $014C: Result := {$ifdef MSWINDOWS}$00000020{$else}0{$endif};
          end;
      end;
  finally
    fs.Free;
  end;
end;

///////////////////////////////////////////////////////////////////////////////
function PluginCatalogFile: string;
begin
  Result := GetEnvVarValue('APPDATA') + PathDelim + 'ApophysisMS.plugins';
end;

procedure SaveCatalog(catalog: TStringList);
var
  temp: string;
begin
  // written aside and then renamed: another copy of the program may be reading it
  temp := PluginCatalogFile + '.' + IntToStr(GetProcessID);
  try
    ForceDirectories(ExtractFilePath(temp));
    catalog.SaveToFile(temp);
    {$ifdef MSWINDOWS}SysUtils.DeleteFile(PluginCatalogFile);{$endif}
    if not RenameFile(temp, PluginCatalogFile) then SysUtils.DeleteFile(temp);
  except
    // without the catalog the files are simply read again the next time
  end;
end;

procedure InitializePlugins;
var
  searchResult: TSearchRec;
  msg, problem: string;
  loader: TVariationPluginLoader;
  old, new: TStringList;
  lines: TStringList;   // file name -> line of the old catalog
  i, nFiles, nDone: integer;
begin
  NumBuiltinVars := NRLOCVAR + GetNrRegisteredVariations;
  PluginPath := ReadPluginDir;

  nFiles := 0;
  nDone := 0;
  msg := '';
  if assigned(PluginProgress) and (FindFirst(PluginPath + PluginMask, faAnyFile, searchResult) = 0) then
  begin
    repeat inc(nFiles) until FindNext(searchResult) <> 0;
    SysUtils.FindClose(searchResult);
  end;

  old := TStringList.Create;
  new := TStringList.Create;
  lines := TStringList.Create;
  try
    try
      if FileExists(PluginCatalogFile) then old.LoadFromFile(PluginCatalogFile);
    except
      old.Clear;
    end;
    new.Add(CatalogVersion + #9 + PluginPath);
    if (old.Count > 0) and (old[0] = new[0]) then
      for i := 1 to old.Count - 1 do
        lines.AddObject(Copy(old[i], 1, Pos(#9, old[i]) - 1), TObject(PtrInt(i)));
    lines.CaseSensitive := true;
    lines.Sorted := true;

    // Try to find regular files matching the mask in the plugins dir
    if FindFirst(PluginPath + PluginMask, faAnyFile, searchResult) = 0 then
    begin
      repeat
        inc(nDone);
        if assigned(PluginProgress) then PluginProgress(nDone, nFiles);

        loader := TVariationPluginLoader.Create;
        loader.FileName := PluginPath + searchResult.Name;
        loader.Key := IntToStr(searchResult.Size) + '/' + IntToStr(searchResult.Time);
        if not (lines.Find(searchResult.Name, i) and loader.FromCatalog(old[PtrInt(lines.Objects[i])])) then begin
          // new or changed file: it must be opened once to know what it contains
          if CurrentPlatform <> GetPlatformOf(loader.FileName) then begin
            loader.Free;
            continue;
          end;
          if not loader.Open(problem) then begin
            msg := msg + problem + #13#10;
            loader.Free;
            continue;
          end;
          loader.Describe;
          // closed again: like the others, it is loaded when it is used
          FreeLibrary(loader.PluginData.PluginHandle);
          FillChar(loader.PluginData, SizeOf(loader.PluginData), 0);
        end;
        if GetVariationIndex(loader.Name) >= 0 then begin
          msg := msg + Format(TextByKey('plugins-duplicate'), [searchResult.Name, loader.Name]) + #13#10;
          loader.Free;
          continue;
        end;
        new.Add(loader.ToCatalog);
        RegisterVariation(loader, loader.Has3D, loader.HasDC);
        RegisterVariationFile(ExtractFilePath(Application.ExeName) + 'Plugins' + PathDelim + searchResult.Name, loader.Name);
      until (FindNext(searchResult) <> 0);
      SysUtils.FindClose(searchResult);
    end;
    if new.Text <> old.Text then SaveCatalog(new);
  finally
    lines.Free;
    new.Free;
    old.Free;
  end;

  if PluginErrorsToConsole then
    PluginMessages := msg
  else
  if msg <> '' then
    Application.MessageBox(
      PChar(TextByKey('plugins-problems') + #13#10#13#10 + msg),
      PChar(TextByKey('plugins-warningtitle')), MB_ICONWARNING or MB_OK);
end;

///////////////////////////////////////////////////////////////////////////////
function PluginLoader(index: integer): TVariationPluginLoader;
begin
  Result := GetRegisteredVariation(index - NRLOCVAR) as TVariationPluginLoader;
end;

procedure LoadRandomPlugins;
var
  i: integer;
begin
  for i := NumBuiltinVars to NrVar - 1 do
    if Variations[i] then PluginLoader(i).Load;
end;

function LoadedPluginCount: integer;
var
  i: integer;
begin
  Result := 0;
  for i := NumBuiltinVars to NrVar - 1 do
    if PluginLoader(i).Loaded then inc(Result);
end;

///////////////////////////////////////////////////////////////////////////////

initialization
  LoadLock := TCriticalSection.Create;
  CatalogFormat := DefaultFormatSettings;
  CatalogFormat.DecimalSeparator := '.';
finalization
  LoadLock.Free;
end.
