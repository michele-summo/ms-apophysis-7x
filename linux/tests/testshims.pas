{ Test degli adattatori che sostituiscono le unita' di Delphi/Windows. }
unit testshims;
{$mode delphi}{$H+}
interface
uses Classes, SysUtils, Graphics, IntfGraphics, FPImage, fpcunit, testregistry,
  ScanBuf, PngImage, RegularExpressionsCore, WinCompat, ThreadLines, Global, Settings, varGenericPlugin;
type
  TTestShims = class(TTestCase)
  published
    procedure PluginFolderMoved;
    procedure PluginFolderFileInUse;
    procedure ScanBufferBgrOrder;
    procedure ScanBufferGray8;
    procedure ScanBufferRoundTrip;
    procedure ScanBufferOutOfRange;
    procedure BlendTowardsColor;
    procedure PngKeepsAlpha;
    procedure RegexGroupsAndMatchAgain;
    procedure RegexCaseAndSingleLine;
    procedure MemoryStatusIsPlausible;
    procedure ThreadLinesFromThread;
  end;
implementation

procedure TTestShims.ScanBufferBgrOrder;
var s: TScanBuffer; b: TBitmap; p: PByte;
begin
  s := TScanBuffer.Create(3, 2); b := TBitmap.Create;
  try
    p := s[1]; Inc(p, 6); p[0] := 10; p[1] := 20; p[2] := 30;     // x=2, y=1: B, G, R
    s.Commit(b);
    AssertEquals(3, b.Width); AssertEquals(2, b.Height);
    AssertEquals(Integer(RGBToColor(30, 20, 10)), Integer(b.Canvas.Pixels[2, 1]));
    AssertEquals(0, Integer(b.Canvas.Pixels[0, 0]));
  finally s.Free; b.Free; end;
end;

procedure TTestShims.ScanBufferGray8;
var s: TScanBuffer; b: TBitmap;
begin
  s := TScanBuffer.Create(5, 1, 8); b := TBitmap.Create;
  try
    PByte(s[0])[3] := 200; s.Commit(b);
    AssertEquals(Integer(RGBToColor(200, 200, 200)), Integer(b.Canvas.Pixels[3, 0]));
  finally s.Free; b.Free; end;
end;

procedure TTestShims.ScanBufferRoundTrip;
var a, c: TScanBuffer; b: TBitmap; x, y: Integer;
begin
  a := TScanBuffer.Create(17, 9); b := TBitmap.Create; c := nil;
  try
    for y := 0 to 8 do for x := 0 to 50 do PByte(a[y])[x] := (x * 7 + y * 31) and 255;
    a.Commit(b); c := TScanBuffer.CreateFrom(b);
    for y := 0 to 8 do for x := 0 to 50 do AssertEquals(PByte(a[y])[x], PByte(c[y])[x]);
  finally a.Free; b.Free; c.Free; end;
end;

procedure TTestShims.ScanBufferOutOfRange;
var s: TScanBuffer; ok: Boolean;
begin
  s := TScanBuffer.Create(2, 2); ok := False;
  try
    try s[2]; except on EInvalidGraphic do ok := True; end;
    AssertTrue('riga fuori dal bitmap accettata', ok);
  finally s.Free; end;
end;

procedure TTestShims.BlendTowardsColor;
var s: TScanBuffer; b: TBitmap;
begin
  s := TScanBuffer.Create(1, 1); b := TBitmap.Create;
  try
    FillChar(s[0]^, 3, 255); s.Commit(b);
    BlendBitmap(b, clBlack, 0);
    AssertEquals(0, Integer(b.Canvas.Pixels[0, 0]));
    s.Commit(b); BlendBitmap(b, RGBToColor(255, 0, 0), 128);
    AssertEquals(Integer(RGBToColor(255, 128, 128)), Integer(b.Canvas.Pixels[0, 0]));
  finally s.Free; b.Free; end;
end;

procedure TTestShims.PngKeepsAlpha;
var p, q: TPngObject; s: TScanBuffer; m: TMemoryStream; i: TLazIntfImage;
begin
  p := TPngObject.Create; q := TPngObject.Create; s := TScanBuffer.Create(2, 1); m := TMemoryStream.Create; i := nil;
  try
    FillChar(s[0]^, 6, 180); s.Commit(p);
    p.CreateAlpha; PByte(p.AlphaScanline[0])[0] := 0; PByte(p.AlphaScanline[0])[1] := 77;
    p.SaveToStream(m); m.Position := 0; q.LoadFromStream(m);
    i := q.CreateIntfImage;
    AssertEquals(0, i.Colors[0, 0].alpha shr 8); AssertEquals(77, i.Colors[1, 0].alpha shr 8);
    AssertEquals(180, i.Colors[1, 0].red shr 8);
  finally p.Free; q.Free; s.Free; m.Free; i.Free; end;
end;

procedure TTestShims.RegexGroupsAndMatchAgain;
var r: TPerlRegEx;
begin
  r := TPerlRegEx.Create;
  try
    r.RegEx := '([a-z]+)="(.*?)"'; r.Subject := 'uno="1" due="2 3"';
    AssertTrue(r.Match); AssertEquals('uno', r.Groups[1]); AssertEquals('1', r.Groups[2]);
    AssertTrue(r.MatchAgain); AssertEquals('due="2 3"', r.MatchedText); AssertEquals(2, r.GroupCount);
    AssertFalse(r.MatchAgain);
    r.Subject := ''; AssertFalse(r.Match);
  finally r.Free; end;
end;

procedure TTestShims.RegexCaseAndSingleLine;
var r: TPerlRegEx;
begin
  r := TPerlRegEx.Create;
  try
    r.RegEx := '<a>(.*?)</a>'; r.Subject := '<A>x' + #10 + 'y</A>';
    r.Options := []; AssertFalse(r.Match);
    r.Options := [preCaseLess, preSingleLine]; AssertTrue(r.Match); AssertEquals('x' + #10 + 'y', r.Groups[1]);
  finally r.Free; end;
end;

procedure TTestShims.MemoryStatusIsPlausible;
var m: TMemoryStatus; i: TSystemInfo;
begin
  GlobalMemoryStatus(m);
  AssertTrue(m.dwTotalPhys > 64 * 1024 * 1024); AssertTrue(m.dwAvailPhys > 0); AssertTrue(m.dwAvailPhys <= m.dwTotalPhys);
  GetSystemInfo(i); AssertTrue(i.dwNumberOfProcessors >= 1);
end;

type
  TWriter = class(TThread) public Lines: TStrings; procedure Execute; override; end;
procedure TWriter.Execute; var i: Integer; begin for i := 1 to 200 do Lines.Add(IntToStr(i)); end;

procedure TTestShims.ThreadLinesFromThread;
var t: TStringList; l: TThreadLines; w: TWriter; i: Integer;
begin
  t := TStringList.Create; l := TThreadLines.Create(t); w := TWriter.Create(True);
  try
    w.Lines := l; w.Start; w.WaitFor; CheckSynchronize; l.Add('fine');
    AssertEquals(201, t.Count);
    for i := 1 to 200 do AssertEquals(IntToStr(i), t[i - 1]);
    AssertEquals('fine', t[200]);
  finally w.Free; l.Free; t.Free; end;
end;

// un'altra copia del programma sta scrivendo il file: si aspetta, senza errori
type TReleaser = class(TThread) public f: TFileStream; procedure Execute; override; end;
procedure TReleaser.Execute; begin Sleep(120); f.Free; end;

procedure WriteFolder(const n, folder: string);
begin
  with TStringList.Create do try Text := folder; SaveToFile(n); finally Free; end;
end;

// il programma e' stato spostato, o il file e' di un vecchio Apophysis: valgono i plugin accanto al programma
procedure TTestShims.PluginFolderMoved;
var n, own, other, old, was, junk: string;
begin
  n := ExtractFilePath(ParamStr(0)) + 'ApoPluginSrc.dat'; own := ExtractFilePath(ParamStr(0)) + 'Plugins' + PathDelim;
  was := ''; if FileExists(n) then with TStringList.Create do try LoadFromFile(n); was := Trim(Text); finally Free; end;
  other := GetTempDir + 'apo-plugin-' + IntToStr(GetProcessID) + PathDelim; ForceDirectories(other);
  old := other + 'vecchio' + Copy(PluginMask, 2, 9); junk := StringOfChar('x', 200);
  try
    WriteFolder(n, other + 'non-esiste'); AssertEquals('spostata', own, ReadPluginDir);
    WriteFolder(n, other); AssertEquals('vuota', own, ReadPluginDir);
    with TFileStream.Create(old, fmCreate) do try WriteBuffer(junk[1], 200); finally Free; end;
    AssertEquals('di un altro tipo', own, ReadPluginDir);
    WriteFolder(n, ''); AssertEquals('niente', own, ReadPluginDir);
    // quella accanto al programma non si scrive: si ritrova anche dopo averlo spostato
    SysUtils.DeleteFile(n); SavePluginDir(own); AssertFalse('scritta', FileExists(n));
    SavePluginDir(other); AssertTrue('scelta', FileExists(n));
  finally
    if was <> '' then WriteFolder(n, was) else SysUtils.DeleteFile(n);
    SysUtils.DeleteFile(old); RemoveDir(other);
  end;
end;

procedure TTestShims.PluginFolderFileInUse;
var n, was: string; r: TReleaser; age: LongInt;
begin
  n := ExtractFilePath(ParamStr(0)) + 'ApoPluginSrc.dat'; was := ExtractFilePath(ParamStr(0)) + 'Plugins' + PathDelim;
  WriteFolder(n, was); AssertEquals(was, ReadPluginDir);
  r := TReleaser.Create(True); r.f := TFileStream.Create(n, fmOpenReadWrite or fmShareExclusive); r.Start;
  try AssertEquals(was, ReadPluginDir); finally r.WaitFor; r.Free; end;
  FileSetDate(n, DateTimeToFileDate(EncodeDate(2020, 1, 1))); age := FileAge(n); SavePluginDir(was);
  AssertEquals('riscritto senza motivo', age, FileAge(n));
end;

initialization
  RegisterTest('Adattatori', TTestShims.Suite);
end.
