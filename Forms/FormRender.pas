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
unit FormRender;

interface

uses
  LCLIntf, LCLType, WinCompat, LMessages, SysUtils, Classes, Graphics, Controls, Forms, FormLayout, Dialogs,
  StdCtrls, ComCtrls, Math, Buttons, Registry, ExtCtrls, MMSystem, Windows7, 
  ControlPoint, RenderThread, cmap, RenderingCommon, RenderingInterface, Translation, NoiseReduction, NoiseForm, RenderStore;

type
  TRenderForm = class(TForm)
    btnRender: TButton;
    btnCancel: TButton;
    SaveDialog: TSaveDialog;
    btnPause: TButton;
    btnHalf: TButton;           // while it renders: save and stop; otherwise: resume
    StatusBar: TStatusBar;
    PageCtrl: TPageControl;
    TabSettings: TTabSheet;
    TabOutput: TTabSheet;
    GroupBox5: TGroupBox;
    btnSavePreset: TSpeedButton;
    btnDeletePreset: TSpeedButton;
    cmbPreset: TComboBox;
    GroupBox2: TGroupBox;
    chkMaintain: TCheckBox;
    cbWidth: TComboBox;
    cbHeight: TComboBox;
    GroupBox3: TGroupBox;
    txtOversample: TEdit;
    txtFilterRadius: TEdit;
    udOversample: TUpDown;
    txtDensity: TComboBox;
    GroupBox4: TGroupBox;
    lblApproxMem: TLabel;
    lblPhysical: TLabel;
    lblMaxbits: TLabel;
    Label9: TLabel;
    cbMaxMemory: TComboBox;
    chkLimitMem: TCheckBox;
    Output: TMemo;
    lblMemory: TLabel;
    btnBrowse: TSpeedButton;
    txtFilename: TEdit;
    GroupBox1: TGroupBox;
    chkSave: TCheckBox;
    GroupBox6: TGroupBox;
    chkFine: TCheckBox;
    chkPostProcess: TCheckBox;
    chkShutdown: TCheckBox;
    chkRaw: TCheckBox;
    txtRaw: TEdit;
    btnRaw: TSpeedButton;
    cbAuto: TComboBox;
    Label6: TLabel;
    Label7: TLabel;
    btnGoTo: TSpeedButton;
    pnlWidth: TLabel;
    pnlHeight: TLabel;
    pnlDensity: TLabel;
    pnlFilter: TLabel;
    pnlOversample: TLabel;
    pnlLimit: TLabel;
    pnlTarget: TLabel;
    pnlFormat: TLabel;
    cbFormat: TComboBox;
    chkLossless: TCheckBox;
    chkTransparent: TCheckBox;
    lblCompression: TLabel;
    barCompression: TScrollBar;
    btnSaveLog: TButton;
    chkBinary: TCheckBox;
    ProgressBar2: TProgressBar;
    PBMem: TProgressBar;
    chkSaveIncompleteRenders: TCheckBox;
    lblCPUCores: TLabel;
    GroupBox7: TGroupBox;
    lblNoise: TLabel;
    btnNoise: TButton;
    procedure FormatChange(Sender: TObject);
    procedure CompressionChange(Sender: TObject);
    procedure chkTransparentClick(Sender: TObject);
    procedure chkPostProcessClick(Sender: TObject);
    procedure chkFineClick(Sender: TObject);
    procedure chkRawClick(Sender: TObject);
    procedure txtRawChange(Sender: TObject);
    procedure txtRawExit(Sender: TObject);
    procedure btnRawClick(Sender: TObject);
    procedure cbAutoChange(Sender: TObject);
    procedure btnNoiseClick(Sender: TObject);
    procedure btnSaveLogClick(Sender: TObject);
    procedure cbMaxMemoryChange(Sender: TObject);
    procedure FormCreate(Sender: TObject);
    procedure FormDestroy(Sender: TObject);
    procedure btnRenderClick(Sender: TObject);
    procedure FormShow(Sender: TObject);
    procedure txtWidthChange(Sender: TObject);
    procedure txtHeightChange(Sender: TObject);
    procedure txtOversampleChange(Sender: TObject);
    procedure txtFilenameChange(Sender: TObject);
    procedure btnCancelClick(Sender: TObject);
    procedure txtDensityChange(Sender: TObject);
    procedure txtFilterRadiusChange(Sender: TObject);
    procedure FormClose(Sender: TObject; var Action: TCloseAction);
    procedure btnPauseClick(Sender: TObject);
    procedure btnHalfClick(Sender: TObject);
    procedure FormCloseQuery(Sender: TObject; var CanClose: Boolean);
    procedure btnSavePresetClick(Sender: TObject);
    procedure btnBrowseClick(Sender: TObject);
    procedure btnDeletePresetClick(Sender: TObject);
    procedure cmbPresetChange(Sender: TObject);
    procedure chkMaintainClick(Sender: TObject);
    procedure chkSaveIncompleteRendersClick(Sender: TObject);
    procedure btnGoToClick(Sender: TObject);
  private
    StartTime, EndTime, oldElapsed, edt: TDateTime;
    oldProg: double;

    ApproxSamples: int64;

    procedure DoPostProcess;
    procedure PrepareNoise;
    procedure PrepareHalf;
    procedure ShowHalfButton;
    procedure Foresee;
    function SlicesFor(retouch: boolean; out memory: int64): integer;
    procedure ShowWhatCanChange;
    procedure KeepCompression;
    procedure TooLate;

    function MayReplace(const fileName: string): boolean;
    function FolderExists(const fileName: string): boolean;
    function TakeImageName(const name: string): boolean;
    function RawFilter: string;
    procedure ShowRaw;

    procedure HandleThreadCompletion(var Message: TMessage);
      message WM_THREAD_COMPLETE;
    procedure HandleThreadTermination(var Message: TMessage);
      message WM_THREAD_TERMINATE;
    procedure ListPresets;
    procedure Save(const str:string);
    function IsLimitingMemory():boolean;

  private
    LoadingFormat, SettingBox: boolean;
    procedure ShowFormat;
    procedure ShowFileSize;

  public
    Renderer: TRenderThread;
    PhysicalMemory, ApproxMemory, TotalPhysicalMemory: int64;
    ColorMap: TColorMap;
    cp: TControlPoint;
    Filename: string;
    ImageWidth, ImageHeight, Oversample: Integer;
    BitsPerSample: integer;
    zoom, Sample_Density, Brightness, Gamma, Vibrancy, Filter_Radius: double;
    center: array[0..1] of double;
    MaxMemory: integer;
    FSlices: integer;            // in how many parts it will be calculated
    FHalf: TPartialRender;       // the render to resume
    FHalfName: string;
    FRawName: string;            // the RAW chosen by the user; empty: beside the picture
    FSeries: boolean;            // all the flames of the list, each with its own name
    FRetouchOnly: boolean;       // a RAW is opened: its picture is not saved again
    FAsItIs: boolean;
    bRenderAll: boolean;

    procedure SetQuietly(box: TCheckBox; value: boolean);
    procedure ResumeHalf(const fileName: string);
    function RawName: string;
    procedure OnProgress(prog: double);
    procedure ShowNoise;
    function UsableNow: int64;
    procedure ShowMemoryStatus;
    procedure ResetControls;
    function ScrollingPart: TWinControl; override;
  end;

type
  THalfChoice = (hcComplete, hcRetouch, hcNothing);

var
  RenderForm: TRenderForm;
  // what to do with a RAW that is not complete; the tests have their own
  AskHalf: function(done: integer): THalfChoice;
  PowerOff: function: boolean;
  Ratio: double;

implementation

uses
  Main, Global, SavePreset, formPostProcess, PngImage, ImageMaker,Tracer, Icons, ImageFormats, RenderingImplementation, HalfRender, AutoFinish, CpuLimit, FineTextures;

{$R *.lfm}

function TRenderForm.ScrollingPart: TWinControl;
begin
  Result := TabSettings;
end;

function TRenderForm.IsLimitingMemory():boolean;
begin
  Result := (cbMaxMemory.ItemIndex > 0);
end;

procedure TRenderForm.ResetControls;
begin
  txtFilename.Enabled := true;
  btnBrowse.Enabled := true;
  btnRaw.Enabled := true;
  FSeries := false;
  ShowRaw;
  cbWidth.Enabled := true;
  cbHeight.Enabled := true;
  txtDensity.Enabled := true;
  txtFilterRadius.enabled := true;
  txtOversample.Enabled := true;
  btnNoise.Enabled := true;
  //chkLimitMem.Enabled := true;
  cbMaxMemory.enabled := true;
  //cbBitsPerSample.Enabled := true;
  btnRender.Enabled := true;
  cmbPreset.enabled := true;
  btnSaveLog.Enabled := false;
  chkSave.enabled := true;
  ShowFormat;
  chkPostProcess.enabled := true;
  chkRaw.Enabled := true;
  cbAuto.Enabled := true;
  cbFormat.Enabled := true;
  chkShutdown.enabled := true;
  btnSavePreset.enabled := true;
  btnDeletePreset.enabled := true;
  btnCancel.Caption := TextByKey('common-close');
  btnPause.enabled := false;
  ProgressBar2.Position := 0;
  chkMaintain.Enabled := true;
  ShowHalfButton;

  SetTaskbarProgressValue(
    ProgressBar2.Position - ProgressBar2.Min,
    ProgressBar2.Max - ProgressBar2.Min);
  SetTaskbarProgressState(tbpsNone);

  pnlWidth.Enabled := true;
  pnlHeight.Enabled := true;
  pnlDensity.Enabled := true;
  pnlFilter.Enabled := true;
  pnlOversample.Enabled := true;
  pnlLimit.Enabled := true;
  pnlTarget.Enabled := true;
  //pnlBufferDepth.Enabled := true;

  pnlWidth.Font.Color := clWindowText;
  pnlHeight.Font.Color := clWindowText;
  pnlDensity.Font.Color := clWindowText;
  pnlFilter.Font.Color := clWindowText;
  pnlOversample.Font.Color := clWindowText;
  pnlLimit.Font.Color := clWindowText;
  pnlTarget.Font.Color := clWindowText;
  //pnlBufferDepth.Font.Color := clWindowText;
  ShowMemoryStatus;
end;

procedure WinShellExecute(const Operation, AssociatedFile: string);
var
  a1: string;
begin
  a1 := Operation;
  if a1 = '' then
    a1 := 'open';
  ShellExecute(
    application.handle
    , pchar(a1)
    , pchar(AssociatedFile)
    , ''
    , ''
    , SW_SHOWNORMAL
    );
end;

// what the renderer would do with these settings
function TRenderForm.SlicesFor(retouch: boolean; out memory: int64): integer;
var
  r: TBaseRenderer;
  sample: TControlPoint;
begin
  Result := 1;
  memory := 0;
  if (cp = nil) or (ImageWidth < 1) or (ImageHeight < 1) or (Oversample < 1) or not (Filter_Radius > 0) then exit;
  sample := cp.Clone;
  r := TRenderWorkerST.Create;
  try
    sample.AdjustScale(ImageWidth, ImageHeight);
    sample.spatial_oversample := Oversample;
    sample.spatial_filter_radius := Filter_Radius;
    r.Noise := renderNoise;
    if retouch then begin
      r.ReserveMargin := MAX_NOISE_MARGIN;
      r.KeepBuckets := chkPostProcess.Checked;
      r.KeepDepths := true;
      r.KeepLayers := chkPostProcess.Checked or chkRaw.Checked;
    end;
    if IsLimitingMemory then r.MaxMem := StrToIntDef(cbMaxMemory.Text, 0);
    r.SetCP(sample);
    r.Foresee(Result, memory);
  finally
    r.Free;
    sample.Free;
  end;
end;

procedure TRenderForm.Foresee;
var
  memory: int64;
begin
  FSlices := SlicesFor(chkPostProcess.Checked or chkRaw.Checked or (cbAuto.ItemIndex > 0), memory);
  ApproxMemory := memory div 1048576;
end;

// the free memory, or the limit if it is lower
function TRenderForm.UsableNow: int64;
begin
  Result := PhysicalMemory;
  if IsLimitingMemory then Result := Min(Result, StrToInt64Def(cbMaxMemory.Text, Result));
end;

procedure TRenderForm.ShowMemoryStatus;
begin
  if Renderer <> nil then exit;      // the memory is in use
  PhysicalMemory := UsableMemory div 1048576;
  Foresee;
  if FSlices > 1 then lblMemory.Caption := Format(TextByKey('render-resourceusage-slices'), [ApproxMemory, UsableNow, FSlices])
  else lblMemory.Caption := Format(TextByKey('render-resourceusage-infotext'), [ApproxMemory, PhysicalMemory]);
  lblCPUCores.Caption := Format(TextByKey('render-resourceusage-infotext2'), [RenderThreads, ProcessorCount]);
  if MaxCpu < 100 then lblCPUCores.Caption := lblCPUCores.Caption + '. ' + Format(TextByKey('render-resourceusage-maxcpu'), [MaxCpu]);
  PBMem.Position := EnsureRange(round(100 * (ApproxMemory / Max(1, PhysicalMemory))), 0, 100);

  if RenderThreads > ProcessorCount then
    lblCpuCores.Font.Color := clRed
  else
    lblCpuCores.Font.Color := clWindowText;

  if (ApproxMemory > 0) and (sample_density > 0) then
    lblMaxbits.caption := format('%2.3f', [8 + log2(
      sample_density * sqr(power(2, cp.zoom)) * int64(ImageHeight) * int64(ImageWidth) / sqr(oversample)
    )]);
end;

procedure Trace2(const str: string);
begin
  if TraceLevel >= 2 then
    RenderForm.Output.Lines.Add('. . ' + str);
end;

procedure TRenderForm.Save(const str:string);
begin
  Renderer.SaveImage(FileName);
end;

function KBytesOf(const fileName: string): integer;
var
  f: TFileStream;
begin
  Result := 0;
  if not FileExists(fileName) then exit;
  f := TFileStream.Create(fileName, fmOpenRead or fmShareDenyNone);
  try
    Result := Max(1, f.Size div 1024);
  finally
    f.Free;
  end;
end;

// how much the compression has saved, compared to three bytes for each pixel
procedure TRenderForm.ShowFileSize;
var
  size: int64;
  f: TFileStream;
begin
  if not FileExists(FileName) then exit;
  f := TFileStream.Create(FileName, fmOpenRead or fmShareDenyNone);
  try
    size := f.Size;
  finally
    f.Free;
  end;
  Output.Lines.Add('  ' + Format(TextByKey('render-status-log-filesize'), [ExtractFileName(FileName), Max(1, size div 1024),
    Max(0, 100 * (1 - size / (3.0 * cp.Width * cp.Height)))]));
end;

// the format follows the extension of the file, and the other way round
procedure TRenderForm.ShowFormat;
var
  f: TImageFormat;
  quality: integer;
begin
  f := FormatOfFile(txtFilename.Text);
  LoadingFormat := true;
  cbFormat.ItemIndex := cbFormat.Items.IndexOfObject(TObject(PtrInt(Ord(f))));
  chkLossless.Visible := f = ifWebP;
  chkLossless.Checked := WebPLossless;
  // the other formats always have the background of the flame
  chkTransparent.Enabled := FormatHasAlpha(f) and ((Renderer = nil) or Renderer.CanChange);
  // a render that is resumed has its own
  if FHalf <> nil then chkTransparent.Checked := FHalf.Int('transparent') <> 0
  else if FHalfName <> '' then chkTransparent.Checked := cp.Transparency
  else chkTransparent.Checked := FormatHasAlpha(f) and (PNGTransparency <> 0);
  if f = ifWebP then quality := WebPQuality else quality := JPEGQuality;
  barCompression.Visible := FormatHasQuality(f) and not ((f = ifWebP) and WebPLossless);
  barCompression.Position := 100 - quality;
  if (f = ifWebP) and not WebPAvailable then lblCompression.Caption := Format(TextByKey('render-format-nolibrary'), [WebPLibraryName])
  else if barCompression.Visible then lblCompression.Caption := Format(TextByKey('render-format-compression'), [100 - quality, quality])
  else if f = ifBMP then lblCompression.Caption := TextByKey('render-format-uncompressed')
  else if f <> ifUnknown then lblCompression.Caption := TextByKey('render-format-losslessinfo')
  else lblCompression.Caption := '';
  LoadingFormat := false;
end;

procedure TRenderForm.FormatChange(Sender: TObject);
begin
  if LoadingFormat or (cbFormat.ItemIndex < 0) then exit;
  if not TakeImageName(ChangeFileExt(txtFilename.Text, FormatExt(PtrInt(cbFormat.Items.Objects[cbFormat.ItemIndex])))) then ShowFormat;
end;

// Another name for the picture, also while it is calculated: then what is asked before the start is asked here
function TRenderForm.TakeImageName(const name: string): boolean;
var
  f: TImageFormat;
begin
  Result := false;
  f := FormatOfFile(name);
  if Assigned(Renderer) and (name <> txtFilename.Text) then begin
    if not Renderer.CanChange then begin
      TooLate;
      exit;
    end;
    if not FolderExists(name) or ((f = ifWebP) and (not WebPAvailable or (Max(cp.Width, cp.Height) > WEBP_MAX_SIDE))) or not MayReplace(name) then exit;
    if not Assigned(Renderer) or not Renderer.CanChange then begin       // it ended while the user was answering
      TooLate;
      exit;
    end;
  end;
  if f <> ifUnknown then renderFileFormat := Ord(f);
  txtFilename.Text := name;
  ShowFormat;
  Result := true;
  if Assigned(Renderer) then begin
    cp.Transparency := chkTransparent.Checked;
    Renderer.ChangeTransparency(cp.Transparency);
    Renderer.ChangeExtra('image', ExpandFileName(name));
    KeepCompression;
    // the RAW that the user did not choose stays beside the picture; that of a render that is resumed stays where it is
    if (FHalfName = '') and (Renderer.RawFile <> RawName) and (not chkRaw.Checked or MayReplace(RawName)) and Assigned(Renderer) then Renderer.ChangeRawFile(RawName);
    if Assigned(Renderer) and (Renderer.RawFile <> RawName) then FRawName := Renderer.RawFile;
    ShowRaw;
  end;
end;

function TRenderForm.FolderExists(const fileName: string): boolean;
begin
  Result := DirectoryExists(ExtractFileDir(ExpandFileName(fileName)));
  if not Result then Application.MessageBox(PChar(TextByKey('render-status-pathdoesnotexist')), 'Apophysis', 16);
end;

// where the RAW goes: beside the picture, until the user chooses another file
function TRenderForm.RawName: string;
begin
  Result := HalfNameFor(txtFilename.Text);
  if FRawName = '' then exit;
  Result := FRawName;
  if LowerCase(ExtractFileExt(Result)) <> PARTIAL_EXT then Result := Result + PARTIAL_EXT;
  if ExtractFilePath(Result) = '' then Result := ExtractFilePath(txtFilename.Text) + Result;
end;

procedure TRenderForm.ShowRaw;
var
  before: boolean;
begin
  before := SettingBox;
  SettingBox := true;
  txtRaw.Text := RawName;
  txtRaw.Hint := RawName;
  SettingBox := before;
  txtRaw.Enabled := chkRaw.Checked and txtFilename.Enabled;
end;

procedure TRenderForm.txtRawChange(Sender: TObject);
begin
  if SettingBox then exit;
  FRawName := Trim(txtRaw.Text);
  if FRawName = HalfNameFor(txtFilename.Text) then FRawName := '';
end;

procedure TRenderForm.txtRawExit(Sender: TObject);
begin
  ShowRaw;
end;

procedure TRenderForm.btnRawClick(Sender: TObject);
var
  fn, before: string;
  during: boolean;
begin
  fn := RawName;
  during := Assigned(Renderer);
  if during then fn := Renderer.RawFile;
  // whether it can be replaced is asked at the start, or here if the render has started
  if not OpenSaveFileDialog(RenderForm, PARTIAL_EXT, RawFilter, ExtractFilePath(txtFilename.Text), TextByKey('render-raw-browse'), fn, false, false, false, false) then exit;
  before := FRawName;
  FRawName := fn;
  if FRawName = HalfNameFor(txtFilename.Text) then FRawName := '';
  if during then begin
    if not Assigned(Renderer) or not Renderer.CanChange then begin
      FRawName := before;
      TooLate;
    end
    else if not FolderExists(RawName) or ((RawName <> FHalfName) and not (chkRaw.Checked and (RawName = Renderer.RawFile)) and not MayReplace(RawName)) then FRawName := before
    else if not Assigned(Renderer) or not Renderer.ChangeRawFile(RawName) or not Renderer.ChangeSaveRaw(true) then begin
      FRawName := before;
      TooLate;
    end
    else SetQuietly(chkRaw, true);
  end
  else SetQuietly(chkRaw, true);
  SaveRawRenders := chkRaw.Checked;
  ShowRaw;
  ShowMemoryStatus;
end;

function TRenderForm.RawFilter: string;
begin
  Result := Format('%s (*%s)|*%1:s|%2:s|*.*', [TextByKey('render-half-filter'), PARTIAL_EXT, TextByKey('common-filter-allfiles')]);
end;

function TRenderForm.MayReplace(const fileName: string): boolean;
begin
  Result := not FileExists(fileName) or (Application.MessageBox(PChar(Format(TextByKey('render-status-fileexists-message1'), [fileName]) + #13#10 +
    TextByKey('render-status-fileexists-message2')), 'Apophysis', 52) = ID_YES);
end;

procedure TRenderForm.SetQuietly(box: TCheckBox; value: boolean);
begin
  SettingBox := true;
  box.Checked := value;
  SettingBox := false;
end;

procedure TRenderForm.TooLate;
begin
  Output.Lines.Add(TimeToStr(Now) + ' : ' + TextByKey('render-late'));
  ShowWhatCanChange;
end;

// While it calculates, what is done at the end can still be decided
procedure TRenderForm.ShowWhatCanChange;
var
  can: boolean;
begin
  can := Assigned(Renderer) and Renderer.CanChange and not FRetouchOnly;
  if chkRaw.Enabled = can then exit;
  chkPostProcess.Enabled := can;
  chkRaw.Enabled := can;
  cbAuto.Enabled := can;
  btnNoise.Enabled := can;
  cbFormat.Enabled := can and not FSeries;
  btnBrowse.Enabled := can and not FSeries;
  btnRaw.Enabled := can and not FSeries;
  chkTransparent.Enabled := can and FormatHasAlpha(FormatOfFile(txtFilename.Text));
end;

// at the next flame that is calculated
procedure TRenderForm.chkFineClick(Sender: TObject);
begin
  FineTexturesOn := chkFine.Checked;
end;

procedure TRenderForm.chkPostProcessClick(Sender: TObject);
begin
  if SettingBox then exit;
  if Assigned(Renderer) and chkPostProcess.Checked and not Renderer.KeepForRetouch then begin
    SetQuietly(chkPostProcess, false);
    TooLate;
  end;
  if Assigned(Renderer) then Renderer.ChangeExtra('retouch', IntToStr(Ord(chkPostProcess.Checked)));
  ShowMemoryStatus;
end;

procedure TRenderForm.chkRawClick(Sender: TObject);
begin
  if SettingBox then exit;
  if Assigned(Renderer) then begin
    if chkRaw.Checked and (Renderer.RawFile <> FHalfName) and not MayReplace(Renderer.RawFile) then begin
      SetQuietly(chkRaw, false);
      exit;
    end;
    if Assigned(Renderer) and not Renderer.ChangeSaveRaw(chkRaw.Checked) then begin
      SetQuietly(chkRaw, not chkRaw.Checked);
      TooLate;
      exit;
    end;
  end;
  SaveRawRenders := chkRaw.Checked;
  ShowRaw;
  ShowMemoryStatus;
end;

procedure TRenderForm.cbAutoChange(Sender: TObject);
begin
  if Assigned(Renderer) and not Renderer.ChangeAuto(TAutoMode(Max(0, cbAuto.ItemIndex))) then begin
    cbAuto.ItemIndex := Ord(Renderer.Auto.Mode);
    TooLate;
    exit;
  end;
  AutoMode := Max(0, cbAuto.ItemIndex);
  if Assigned(Renderer) then Renderer.ChangeExtra('auto', AutoModeNames[TAutoMode(AutoMode)]);
  ShowMemoryStatus;
end;

procedure TRenderForm.chkTransparentClick(Sender: TObject);
begin
  if LoadingFormat then exit;
  if Assigned(Renderer) then begin
    if not Renderer.ChangeTransparency(chkTransparent.Checked) then begin
      LoadingFormat := true;
      chkTransparent.Checked := not chkTransparent.Checked;
      LoadingFormat := false;
      TooLate;
      exit;
    end;
    cp.Transparency := chkTransparent.Checked;
  end;
  PNGTransparency := Ord(chkTransparent.Checked);
end;

// for who opens the file of the render that is running
procedure TRenderForm.KeepCompression;
begin
  if not Assigned(Renderer) then exit;
  Renderer.ChangeExtra('jpeg-quality', IntToStr(JPEGQuality));
  Renderer.ChangeExtra('webp-quality', IntToStr(WebPQuality));
  Renderer.ChangeExtra('webp-lossless', IntToStr(Ord(WebPLossless)));
end;

procedure TRenderForm.CompressionChange(Sender: TObject);
begin
  if LoadingFormat then exit;
  WebPLossless := chkLossless.Checked;
  if FormatOfFile(txtFilename.Text) = ifWebP then WebPQuality := 100 - barCompression.Position
  else if FormatOfFile(txtFilename.Text) = ifJPEG then JPEGQuality := 100 - barCompression.Position;
  KeepCompression;
  ShowFormat;
end;

procedure TRenderForm.HandleThreadCompletion(var Message: TMessage);
var
  tryAgain: boolean;
begin
  Trace2(MsgComplete + IntToStr(message.LParam));
  if not assigned(Renderer) then begin
    Trace2(MsgNotAssigned);
    exit;
  end;
  if Renderer.ThreadID <> message.LParam then begin
    Trace2(MsgAnotherRunning);
    exit;
  end;

  EndTime := Now;

  if not FRetouchOnly then repeat
    tryAgain := false;
    try
      Save(FileName);
      ShowFileSize;
    except
      on e: Exception do begin
        Output.Lines.Add(TimeToStr(Now) + ' : ' + TextByKey('render-status-saveerror-log'));
        tryAgain := (Application.MessageBox(PChar(TextByKey('render-status-saveerror-message1') + #13#10 + e.Message +
          #13#10 + TextByKey('render-status-saveerror-message2')), 'Apophysis', MB_RETRYCANCEL or MB_ICONERROR) = IDRETRY);
          SetTaskbarProgressState(tbpsError);
      end;
    end;
  until tryAgain = false;

  if PlaySoundOnRenderComplete and not FRetouchOnly then
    if RenderCompleteSoundFile <> '' then
      sndPlaySound(PChar(RenderCompleteSoundFile), SND_FILENAME or SND_NOSTOP or SND_ASYNC)
    else
      sndPlaySound(pchar(SND_ALIAS_SYSTEMASTERISK), SND_ALIAS_ID or SND_NOSTOP or SND_ASYNC);

  PageCtrl.TabIndex := 1;
  if ShowRenderStats then
    Renderer.ShowBigStats
  else
    Renderer.ShowSmallStats;
  Output.Lines.Add('  ' + TextByKey('render-status-totaltime') + TimeToString(EndTime - StartTime));
  Output.Lines.Add('');

  SetTaskbarProgressState(tbpsNone);

  if Renderer.RawSaved then begin
    if Renderer.AllPoints then Output.Lines.Add('  ' + Format(TextByKey('render-raw-saved'), [Renderer.RawFile, KBytesOf(Renderer.RawFile)]))
    else Output.Lines.Add('  ' + Format(TextByKey('render-raw-savedpart'), [Renderer.RawFile, KBytesOf(Renderer.RawFile)]));
  end
  else if chkRaw.Checked and not FRetouchOnly then Output.Lines.Add('  ' + TextByKey('render-raw-notsaved'));
  // it is complete: the file is of no use any more, unless it is the RAW that was wanted
  if (FHalfName <> '') and not FRetouchOnly and Renderer.AllPoints and FileExists(FileName) and not (Renderer.RawSaved and (FHalfName = Renderer.RawFile)) then
    SysUtils.DeleteFile(FHalfName);
  FHalfName := '';

  Renderer.GetTones(cp);       // for the retouch, that begins from there
  if chkPostProcess.checked or FRetouchOnly then begin
    if Renderer.CanUpdate then DoPostProcess
    else Output.Lines.Add('  ' + TextByKey('common-trace-noretouch'));
  end;

  Renderer.Free;
  Renderer := nil;
  if not bRenderAll then ResetControls;
  if FRetouchOnly then FRetouchOnly := false
  else

  btnSaveLog.Enabled := true;

  if chkShutdown.Checked and not bRenderAll then
    PowerOff;
end;

procedure TRenderForm.HandleThreadTermination(var Message: TMessage);
begin
  Trace2(MsgTerminated + IntToStr(message.LParam));
  if not assigned(Renderer) then begin
    Trace2(MsgNotAssigned);
    exit;
  end;
  if Renderer.ThreadID <> message.LParam then begin
    Trace2(MsgAnotherRunning);
    exit;
  end;

  if Renderer.Hibernated then begin
    Output.Lines.Add(TimeToStr(Now) + ' : ' + TextByKey('render-status-renderhibernated'));
    Output.Lines.Add('  ' + Format(TextByKey('render-half-saved'), [Renderer.PartialFile]));
  end
  else begin
    if Renderer.Problem <> '' then Output.Lines.Add(TimeToStr(Now) + ' : ' + Renderer.Problem);
    Output.Lines.Add(TimeToStr(Now) + ' : ' + TextByKey('render-status-renderterminated'));
  end;
  FHalfName := '';
  FRetouchOnly := false;
  Output.Lines.Add('');
  SetTaskbarProgressState(tbpsNone);
  sndPlaySound(pchar(SND_ALIAS_SYSTEMEXCLAMATION), SND_ALIAS_ID or SND_NOSTOP or SND_ASYNC);

  Renderer.Free;
  Renderer := nil;
  ResetControls;

  btnSaveLog.Enabled := true;
end;

procedure TRenderForm.OnProgress(prog: double);
var
  Elapsed, Remaining, dt: TDateTime;
begin
  if not assigned(Renderer) then exit;
  ShowWhatCanChange;
  Elapsed := Now - StartTime;
  dt := Elapsed - oldElapsed;
  if (prog = 1.0) then begin
    StatusBar.Panels[0].text := Format(TextByKey('render-status-elapsed') + ': %2.2d:%2.2d:%2.2d.%2.2d',
      [Trunc(Elapsed * 24),
       Trunc(Elapsed * 24 * 60) mod 60,
       Trunc(Elapsed * 24 * 60 * 60) mod 60,
       Trunc(Elapsed * 24 * 60 * 60 * 100) mod 100]);
    StatusBar.Panels[1].text := TextByKey('render-status-remaining') + ': 00:00:00.00';
    exit;
  end;

  //if (dt < 1/24/60/60/10) then exit;
  if (dt < 1/24/60/60) then exit; // PB: too much time consuming... was every 1/10th seconds!
  oldElapsed := Elapsed;

  prog := (Renderer.Slice + Prog) / Renderer.NrSlices;
  if ShowProgress then ProgressBar2.Position := round(100 * prog);

  StatusBar.Panels[0].text := Format(TextByKey('render-status-elapsed') + ': %2.2d:%2.2d:%2.2d.%2.2d',
    [Trunc(Elapsed * 24),
     Trunc(Elapsed * 24 * 60) mod 60,
     Trunc(Elapsed * 24 * 60 * 60) mod 60,
     Trunc(Elapsed * 24 * 60 * 60 * 100) mod 100]);

  edt := edt + dt;
  if prog < oldProg then oldProg := 0;       // another render
  // in pause it does not grow, and there is nothing to foresee
  if (edt > 1/24/60/60/2) and (prog > oldProg) then
  begin
    Remaining := (1 - prog) * edt / (prog - oldProg);
    edt := 0;
    oldProg := prog;

    StatusBar.Panels[1].text := Format(TextByKey('render-status-remaining') + ': %2.2d:%2.2d:%2.2d.%2.2d',
      [Trunc(Remaining * 24),
       Trunc(Remaining * 24 * 60) mod 60,
       Trunc(Remaining * 24 * 60 * 60) mod 60,
       Trunc(Remaining * 24 * 60 * 60 * 100) mod 100]);
  end;
  StatusBar.Panels[2].text := Format(TextByKey('render-status-slicestatus'), [(Renderer.Slice + 1), (Renderer.nrSlices)]);
    //'Slice ' + IntToStr(Renderer.Slice + 1) + ' of ' + IntToStr(Renderer.nrSlices);
end;

procedure TRenderForm.FormCreate(Sender: TObject);
var
  auto: TAutoMode;
begin
  SetIcon(btnBrowse, 'open');
  SetIcon(btnRaw, 'open');
  SetIcon(btnGoTo, 'folder-go');
  SetIcon(btnSavePreset, 'save');
  SetIcon(btnDeletePreset, 'delete');
  cbMaxMemory.Items.Add('2048');
  cbMaxMemory.Items.Add('3072');
  cbMaxMemory.Items.Add('4096');

  pnlWidth.Caption := TextByKey('common-width');
	pnlHeight.Caption := TextByKey('common-height');
	GroupBox2.Caption := TextByKey('common-size');
	chkMaintain.Caption := TextByKey('common-keepaspect');
	pnlTarget.Caption := TextByKey('common-destination');
	btnBrowse.Hint := TextByKey('common-browse');
	GroupBox3.Caption := TextByKey('common-quality');
	pnlFilter.Caption := TextByKey('common-filterradius');
	pnlDensity.Caption := TextByKey('common-density');
	pnlOversample.Caption := TextByKey('common-oversample');
	GroupBox7.Caption := TextByKey('noise-title');
	btnNoise.Caption := TextByKey('noise-open');
	btnRender.Caption := TextByKey('common-start');
	btnPause.Caption := TextByKey('common-pause');
	btnCancel.Caption := TextByKey('common-close');
	self.Caption := TextByKey('render-title');
	TabSettings.Caption := TextByKey('render-tab-settings-title');
	TabOutput.Caption := TextByKey('render-tab-output-title');
	btnGoTo.Hint := TextByKey('render-common-gotofolder');
	GroupBox4.Caption := TextByKey('render-resourceusage-title');
	pnlLimit.Caption := TextByKey('render-resourceusage-limit');
	//pnlBufferDepth.Caption := TextByKey('render-resourceusage-bufferdepth');
	chkSave.Caption := TextByKey('render-output-saveparams');
	GroupBox6.Caption := TextByKey('render-completion-title');
	chkPostProcess.Caption := TextByKey('render-completion-postprocess');
	chkFine.Caption := TextByKey('render-resourceusage-fine');
	chkFine.Hint := TextByKey('render-resourceusage-fine-tip');
	chkShutdown.Caption := TextByKey('render-completion-shutdown');
	chkSaveIncompleteRenders.Caption := TextByKey('render-completion-saveincomplete');
  cbMaxMemory.Items[0] := TextByKey('render-resourceusage-nolimit') ;
  Groupbox1.Caption := TextByKey('render-output-title');
  chkTransparent.Caption := TextByKey('render-output-transparent');
  chkRaw.Caption := TextByKey('render-raw-save');
  chkRaw.Hint := TextByKey('render-raw-save-tip');
  btnRaw.Hint := TextByKey('render-raw-browse');
  for auto := Low(TAutoMode) to amValues do cbAuto.Items.Add(TextByKey('auto-mode-' + AutoModeNames[auto]));
  cbAuto.ItemIndex := 0;
  cbAuto.Hint := TextByKey('auto-mode-tip');
  chkTransparent.Hint := TextByKey('render-output-transparent-tip');

  pnlFormat.Caption := TextByKey('render-format-title');
  chkLossless.Caption := TextByKey('render-format-lossless');
  cbFormat.Items.AddObject(ImageFormatNames[ifPNG], TObject(PtrInt(Ord(ifPNG))));
  cbFormat.Items.AddObject(ImageFormatNames[ifWebP], TObject(PtrInt(Ord(ifWebP))));
  cbFormat.Items.AddObject(ImageFormatNames[ifJPEG], TObject(PtrInt(Ord(ifJPEG))));
  cbFormat.Items.AddObject(ImageFormatNames[ifBMP], TObject(PtrInt(Ord(ifBMP))));

  cp := TControlPoint.Create;
  cbMaxMemory.ItemIndex := 0;
  ShowHalfButton;
  //cbBitsPerSample.ItemIndex := 0;
  BitsPerSample := 0;
  bRenderAll := false;
  ListPresets;
end;

procedure TRenderForm.FormDestroy(Sender: TObject);
begin
  if assigned(Renderer) then begin
    Renderer.Terminate;
    Renderer.WaitFor;
    Renderer.Free;
  end;
  FHalf.Free;
  cp.free;
end;

procedure TRenderForm.btnRenderClick(Sender: TObject);
var
  t: string;
  iCurrFlame: integer;
  path, ext: string;
  lim:integer;
  ilm:boolean;
  sl: TStringList;
  tryAgain: boolean;
  cancel: boolean;
  result: integer;
begin
  // overwrite target with 0b file
  // this to test writability in output directory
  {sl := TStringList.Create;
  sl.Text := '';
  repeat
    tryAgain := false;
    cancel := false;
    try
      sl.SaveToFile(txtFileName.Text);
    except
      on e: Exception do begin
        Output.Lines.Add(TimeToStr(Now) + ' : ' + TextByKey('render-status-saveerror-log'));
        result := (Application.MessageBox(PChar(TextByKey('render-status-saveerror-message1') + #13#10 + e.Message +
          #13#10 + TextByKey('render-status-saveerror-message2')), 'Apophysis', MB_RETRYCANCEL or MB_ICONERROR));
        tryAgain := (result = IDRETRY);
        cancel := (result = IDCANCEL);
        ProgressBar2.ProgressBarState := pbstError;
      end;
    end;
  until (tryAgain = false) or (cancel = true);
  sl.Destroy; }

  //if (cancel) then Exit;
  Output.Text := '';
  SetTaskbarProgressValue(
    ProgressBar2.Position - ProgressBar2.Min,
    ProgressBar2.Max - ProgressBar2.Min);
  SetTaskbarProgressState(tbpsNormal);

  ImageWidth := StrToInt(cbWidth.text);
  ImageHeight := StrToInt(cbHeight.text);

  ilm := IsLimitingMemory;
  if (IsLimitingMemory) then begin
    lim := StrToInt(cbMaxMemory.text);
    MaxMemory := lim;
  end
  else lim := PhysicalMemory + 1;

  t := txtFilename.Text;
  if t = '' then
  begin
    Application.MessageBox(PChar(TextByKey('render-status-nofilename')), 'Apophysis', 48);
    Exit;
  end;
  if not FRetouchOnly then
  begin
    if not MayReplace(t) then exit;
    // for the one beside the picture that is replaced, one question is enough
    if chkRaw.Checked and (RawName <> FHalfName) and not bRenderAll and ((FRawName <> '') or not FileExists(t)) and not MayReplace(RawName) then exit;
    if chkRaw.Checked and (FRawName <> '') and not FolderExists(RawName) then exit;
  end;
  if (FormatOfFile(t) = ifWebP) and not WebPAvailable then
  begin
    Application.MessageBox(PChar(Format(TextByKey('render-format-nolibrary'), [WebPLibraryName])), 'Apophysis', 16);
    exit;
  end;
  if (FormatOfFile(t) = ifWebP) and (Max(ImageWidth, ImageHeight) > WEBP_MAX_SIDE) then
  begin
    Application.MessageBox(PChar(Format(TextByKey('render-format-toolarge'), [WEBP_MAX_SIDE])), 'Apophysis', 16);
    exit;
  end;
  if not DirectoryExists(ExtractFileDir(t)) then
  begin
    Application.MessageBox(PChar(TextByKey('render-status-pathdoesnotexist')), 'Apophyis', 16);
    exit;
  end;
  {Check for invalid values }
  if sample_density <= 0 then
  begin
    Application.MessageBox(PChar(TextByKey('render-status-invaliddensity')), 'Apophysis', 16);
    exit;
  end;
  if filter_radius <= 0 then
  begin
    Application.MessageBox(PChar(TextByKey('render-status-invalidfilterradius')), 'Apophysis', 16);
    exit;
  end;
  if Oversample < 1 then
  begin
    Application.MessageBox(PChar(TextByKey('render-status-invalidoversample')), 'Apophysis', 16);
    exit;
  end;
  if ImageWidth < 1 then
  begin
    Application.MessageBox(PChar(TextByKey('render-status-invalidwidth')), 'Apophysis', 16);
    exit;
  end;
  if ImageHeight < 1 then
  begin
    Application.MessageBox(PChar(TextByKey('render-status-invalidheight')), 'Apophysis', 16);
    exit;
  end;
  FSeries := bRenderAll;
  txtFilename.Enabled := false;
  btnBrowse.Enabled := false;
  btnRaw.Enabled := false;
  ShowRaw;
  cbWidth.Enabled := False;
  cbHeight.Enabled := false;
  txtDensity.Enabled := false;
  txtFilterRadius.enabled := false;
  txtOversample.Enabled := false;
  btnNoise.Enabled := false;
  //chkLimitMem.Enabled := true;
  cbMaxMemory.Enabled := false;
  //cbBitsPerSample.Enabled := false;
  cmbPreset.enabled := false;
  chkSave.enabled := false;
  // these can be changed until the picture is made, and the shutdown until the end: see ShowWhatCanChange
  chkTransparent.Enabled := false;
  chkPostProcess.enabled := false;
  chkRaw.Enabled := false;
  cbAuto.Enabled := false;
  cbFormat.Enabled := false;
  btnSavePreset.enabled := false;
  btnDeletePreset.enabled := false;
  btnRender.Enabled := false;
  btnSaveLog.Enabled := false;
  btnPause.enabled := true;
  btnHalf.Caption := TextByKey('render-half-save');
  btnHalf.Hint := TextByKey('render-half-save-tip');
  btnCancel.Caption := TextByKey('common-cancel');
  chkMaintain.Enabled := false;
  StartTime := Now;

  SetTaskbarProgressValue(
    ProgressBar2.Position - ProgressBar2.Min,
    ProgressBar2.Max - ProgressBar2.Min);
  SetTaskbarProgressState(tbpsNormal);

  pnlWidth.Enabled := false;
  pnlHeight.Enabled := false;
  pnlDensity.Enabled := false;
  pnlFilter.Enabled := false;
  pnlOversample.Enabled := false;
  pnlLimit.Enabled := false;
  pnlTarget.Enabled := false;
  //pnlBufferDepth.Enabled := false;

  pnlWidth.Font.Color := clGrayText;
  pnlHeight.Font.Color := clGrayText;
  pnlDensity.Font.Color := clGrayText;
  pnlFilter.Font.Color := clGrayText;
  pnlOversample.Font.Color := clGrayText;
  pnlLimit.Font.Color := clGrayText;
  pnlTarget.Font.Color := clGrayText;
  //pnlBufferDepth.Font.Color := clGrayText;

  PageCtrl.TabIndex := 1;

  if Output.Lines.Count >= 1000 then Output.Lines.Clear;

  if bRenderAll then
  begin
    path := ExtractFilePath(FileName);
    ext := ExtractFileExt(FileName);

    if Assigned(Renderer) then begin
      Output.Lines.Add(TimeToStr(Now) + TextByKey('render-status-shuttingdownrender'));
      Renderer.Terminate;
      Renderer.WaitFor;
      Renderer.Free;
      Renderer := nil;
    end;

    for iCurrFlame := 0 to MainForm.ListView1.Items.Count-1 do
    begin
      MainForm.ListView1.ItemIndex := iCurrFlame;
      cp.Free;
      cp := TControlPoint.Create;
      cp.Copy(MainCP);
      cp.cmap := maincp.cmap;
      zoom := maincp.zoom;
      Center[0] := MainForm.center[0];
      Center[1] := MainForm.center[1];
      FileName := path + cp.name + ext;
      Output.Lines.Add('--- ' + Format(TextByKey('render-status-log-title'), [ExtractFileName(FileName)]) + ' ---');
      Output.Lines.Add('  ' + Format(TextByKey('render-status-log-size'), [ImageWidth, ImageHeight]));
      Output.Lines.Add('  ' + Format(TextByKey('render-status-log-quality'), [sample_density]));
      Output.Lines.Add('  ' + Format(TextByKey('render-status-log-oversampling'), [oversample, RoundTo(filter_radius, -6)]));
      if SingleBuffer then
        Output.Lines.Add('  ' + Format(TextByKey('render-status-log-bufferdepth'), ['32 bit float']))
      else
        Output.Lines.Add('  ' + Format(TextByKey('render-status-log-bufferdepth'), ['64 bit float']));
      
      if (ilm) then
        Output.Lines.Add('  ' + Format(TextByKey('render-status-log-memorylimit'), [MaxMemory]))
      else
        if (UpperCase(ExtractFileExt(FileName)) = '.PNG') and
           (ImageWidth * ImageHeight >= 20000000) then
        begin
          Output.Lines.Add(TextByKey('render-status-log-largepng-message1'));
          Output.Lines.Add(TextByKey('render-status-log-largepng-message2'));
          Output.Lines.Add(TextByKey('render-status-log-largepng-message3'));
        end;

      if not Assigned(Renderer) then
      begin
        // disable screensaver
        SystemParametersInfo(SPI_SETSCREENSAVEACTIVE, 0, nil, 0);

        cp.sample_density := Sample_density;
        cp.spatial_oversample := Oversample;
        cp.spatial_filter_radius := Filter_Radius;
        cp.AdjustScale(ImageWidth, ImageHeight);
        cp.Transparency := (PNGTransparency <> 0) and FormatHasAlpha(FormatOfFile(FileName));
        renderPath := ExtractFilePath(Filename);
        if chkSave.checked then
          MainForm.SaveXMLFlame(cp, ExtractFileName(FileName), renderPath + 'renders7X.flame');

        oldProg:=0;
        oldElapsed:=0;
        edt:=0;
        ApproxSamples := Round(sample_density * sqr(power(2, cp.zoom)) * int64(ImageHeight) * int64(ImageWidth) / sqr(oversample) );

       try

        if not bRenderAll then exit;
        if iCurrFlame = MainForm.ListView1.Items.Count-1 then bRenderAll := false;

        Renderer := TRenderThread.Create;
        assert(Renderer <> nil);
{
        if chkThreadPriority.Checked then
          Renderer.SetPriority(tpLower)
        else
          Renderer.SetPriority(tpNormal);
}
        Renderer.ExportBuffer := chkBinary.Checked;
        Renderer.BitsPerSample := BitsPerSample;
        if (ilm) then
          Renderer.MaxMem := lim;//StrToInt(cbMaxMemory.text);
        Renderer.OnProgress := OnProgress;
        Renderer.TargetHandle := self.Handle;
        Renderer.SetCP(cp);
        Renderer.Priority := tpLower;
        Renderer.NrThreads := RenderThreads;
        PrepareNoise;
        PrepareHalf;
        Renderer.Output := Output.Lines;
        Renderer.Resume;
        if bRenderAll then Renderer.WaitFor;
        while Renderer <> nil do Application.ProcessMessages; // wait for HandleThreadCompletion

       except
        Output.Lines.Add(TimeToStr(Now) + ' : ' + TextByKey('render-status-rendererror-log'));
        //Application.MessageBox('Error while rendering!', 'Apophysis', 48);
       end;
      end;
    end;
  end else
  begin
    Output.Lines.Add('--- ' + Format(TextByKey('render-status-log-title'), [ExtractFileName(FileName)]) + ' ---');
    Output.Lines.Add('  ' + Format(TextByKey('render-status-log-size'), [ImageWidth, ImageHeight]));
    Output.Lines.Add('  ' + Format(TextByKey('render-status-log-quality'), [sample_density]));
    Output.Lines.Add('  ' + Format(TextByKey('render-status-log-oversampling'), [oversample, RoundTo(filter_radius, -6)]));

    if SingleBuffer then
      Output.Lines.Add('  ' + Format(TextByKey('render-status-log-bufferdepth'), ['32 bit float']))
    else
      Output.Lines.Add('  ' + Format(TextByKey('render-status-log-bufferdepth'), ['64 bit float']));
      
    if (ilm) then
      Output.Lines.Add('  ' + Format(TextByKey('render-status-log-memorylimit'), [lim]))
    else
      if (UpperCase(ExtractFileExt(FileName)) = '.PNG') and
        (ImageWidth * ImageHeight >= 20000000) then
      begin
        Output.Lines.Add(TextByKey('render-status-log-largepng-message1'));
        Output.Lines.Add(TextByKey('render-status-log-largepng-message2'));
        Output.Lines.Add(TextByKey('render-status-log-largepng-message3'));
      end;

    if Assigned(Renderer) then begin
      Output.Lines.Add(TimeToStr(Now) + TextByKey('render-status-shuttingdownrender'));
      Renderer.Terminate;
      Renderer.WaitFor;
      Renderer.Free;
      Renderer := nil;
    end;

    if not Assigned(Renderer) then
    begin
      // disable screensaver
      SystemParametersInfo(SPI_SETSCREENSAVEACTIVE, 0, nil, 0);

      cp.sample_density := Sample_density;
      cp.spatial_oversample := Oversample;
      cp.spatial_filter_radius := Filter_Radius;
      cp.AdjustScale(ImageWidth, ImageHeight);
      cp.Transparency := (PNGTransparency <> 0) and FormatHasAlpha(FormatOfFile(FileName));
      if FHalf <> nil then cp.Transparency := FHalf.Int('transparent') <> 0;
      renderPath := ExtractFilePath(Filename);
      if chkSave.checked then
        MainForm.SaveXMLFlame(cp, ExtractFileName(FileName), renderPath + 'renders7X.flame');

      oldProg:=0;
      oldElapsed:=0;
      edt:=0;
      ApproxSamples := Round(sample_density * sqr(power(2, cp.zoom)) * int64(ImageHeight) * int64(ImageWidth) / sqr(oversample) );

     try

      Renderer := TRenderThread.Create;
      assert(Renderer <> nil);
{
      if chkThreadPriority.Checked then
        Renderer.SetPriority(tpLower)
      else
        Renderer.SetPriority(tpNormal);
}
      Renderer.BitsPerSample := BitsPerSample;
      if (ilm) then
        Renderer.MaxMem := lim;//StrToInt(cbMaxMemory.text);
      Renderer.ExportBuffer := chkBinary.Checked;
      Renderer.OnProgress := OnProgress;
      Renderer.TargetHandle := self.Handle;
  //    Renderer.Output := Output.Lines;
  //    Renderer.Compatibility := compatibility;
      Renderer.SetCP(cp);
      Renderer.Priority := tpLower;
      Renderer.NrThreads := RenderThreads;
      PrepareNoise;
      PrepareHalf;

      Renderer.Output := Output.Lines;
      Renderer.Resume;

     except
      Output.Lines.Add(TimeToStr(Now) + ' : ' + TextByKey('render-status-rendererror-log'));
      Application.MessageBox(PChar(TextByKey('render-status-rendererror-message')), 'Apophysis', 48);
     end;
    end;
  end;
  if Assigned(Renderer) then ShowWhatCanChange;
  // enable screensaver
  SystemParametersInfo(SPI_SETSCREENSAVEACTIVE, 1, nil, 0);
end;

procedure TRenderForm.FormShow(Sender: TObject);
var
  Registry: TRegistry;
begin
  KeepInside(self);
  chkFine.Checked := FineTexturesWork;
  chkFine.Enabled := FineLevel > 0;
  { Read position from registry }
  Registry := TRegistry.Create;
  try
    Registry.RootKey := HKEY_CURRENT_USER;
    if Registry.OpenKey('Software\' + APP_REGKEY + '\Forms\Render', False) then
    begin
      ReadPlace(Registry);
    end;
    Registry.CloseKey;
  finally
    Registry.Free;
  end;

  SaveDialog.FileName := Filename;
  txtFilename.Text := ChangeFileExt(SaveDialog.Filename, FormatExt(renderFileFormat));
  ShowFormat;
  // not only the text: OnChange does not come when the box already had it
  Oversample := Max(1, renderOversample);
  txtOversample.Text := IntToStr(Oversample);
  ShowNoise;
  Filter_Radius := renderFilterRadius;
  txtFilterRadius.Text := FloatToStr(renderFilterRadius);
  // the size of a new flame is for working on the screen: the final image is in Full HD
  if (cp.Width = DEFAULT_WIDTH) and (cp.Height = DEFAULT_HEIGHT) then begin
    cbWidth.Text := IntToStr(FULL_WIDTH);
    cbHeight.Text := IntToStr(FULL_HEIGHT);
  end
  else begin
    cbWidth.Text := IntToStr(cp.Width);
    cbHeight.Text := IntToStr(cp.Height);
  end;
  ImageWidth := StrToInt(cbWidth.Text);
  ImageHeight := StrToInt(cbHeight.Text);
  sample_density := renderDensity;
  txtDensity.Text := FloatToStr(sample_density);
  BitsPerSample := renderBitsPerSample;
  ShowMemoryStatus;
  Ratio := ImageWidth / ImageHeight;
  chkSaveIncompleteRenders.Checked := SaveIncompleteRenders;
  if not Assigned(Renderer) then begin
    SetQuietly(chkRaw, SaveRawRenders);
    FRawName := '';
    ShowRaw;
    cbAuto.ItemIndex := AutoMode;
  end;
end;

procedure TRenderForm.txtWidthChange(Sender: TObject);
begin
  try
    ImageWidth := StrToInt(cbWidth.Text);
    if chkMaintain.checked and cbWidth.Focused then
    begin
      ImageHeight := Round(ImageWidth / ratio);
      cbHeight.Text := IntToStr(ImageHeight)
    end;
  except
  end;
  ShowMemoryStatus;
end;

procedure TRenderForm.txtHeightChange(Sender: TObject);
begin
  try
    ImageHeight := StrToInt(cbHeight.Text);
    if chkMaintain.checked and cbHeight.Focused then
    begin
      ImageWidth := Round(ImageHeight * ratio);
      cbWidth.Text := IntToStr(ImageWidth)
    end;
  except
  end;
  ShowMemoryStatus;
end;

procedure TRenderForm.txtOversampleChange(Sender: TObject);
var
  o: integer;
begin
  try
    o := StrToInt(txtOversample.Text);
  except
    txtOversample.Text := IntToStr(Oversample);
    exit;
  end;
  if o > udOversample.Max then
  begin
    o := udOversample.Max;
    txtOversample.Text := IntToStr(o);
  end
  else if o < udOversample.Min then
  begin
    o := udOversample.Min;
    txtOversample.Text := IntToStr(o);
  end;
  Oversample := o;
  ShowMemoryStatus;
end;

procedure TRenderForm.txtFilenameChange(Sender: TObject);
var
  ext : string;
begin
  ShowFormat;
  filename := txtFilename.text;
  ShowRaw;
  ext := LowerCase(ExtractFileExt(filename));
end;

procedure TRenderForm.btnCancelClick(Sender: TObject);
begin
  if Assigned(Renderer) or bRenderAll then
  begin
    if Assigned(Renderer) then
      if Renderer.Suspended then begin
        Renderer.Resume;
        btnPause.caption := TextByKey('common-pause');
      end;

    if ConfirmStopRender then begin
      if Application.MessageBox(PChar(TextByKey('render-status-confirmstop')), 'Apophysis', 36) <> ID_YES then exit;
    end;

    bRenderAll := false;
    if Assigned(Renderer) then
      // a picture made of slices would be left with an empty part
      if SaveIncompleteRenders and (Renderer.NrSlices <= 1) then
      begin
        Renderer.BreakRender;
        Renderer.WaitFor; //?
      end else
      begin
        Renderer.Terminate;
        Renderer.WaitFor; //?
        PageCtrl.TabIndex := 0;
      end;
      SetTaskbarProgressValue(
        ProgressBar2.Position - ProgressBar2.Min,
        ProgressBar2.Max - ProgressBar2.Min);
      SetTaskbarProgressState(tbpsNone);
  end else
    Close;
end;

procedure TRenderForm.txtDensityChange(Sender: TObject);
var
  t: double;
begin
  if TryStrToFloat(txtDensity.Text, t) then
    Sample_Density := t;
  if Sample_Density > 0 then ShowMemoryStatus;
end;

procedure TRenderForm.txtFilterRadiusChange(Sender: TObject);
begin
  try
    Filter_Radius := StrToFloat(txtFilterRadius.Text);
  except
  end;
end;

procedure TRenderForm.FormClose(Sender: TObject; var Action: TCloseAction);
var
  Registry: TRegistry;
begin
  if FormatOfFile(txtFileName.Text) <> ifUnknown then renderFileFormat := Ord(FormatOfFile(txtFileName.Text));
  renderFilterRadius := Filter_Radius;
  renderWidth := ImageWidth;
  renderHeight := ImageHeight;
  renderDensity := Sample_density;
  renderOversample := Oversample;
  renderBitsPerSample := BitsPerSample;
  { Write position to registry }
  Registry := TRegistry.Create;
  try
    Registry.RootKey := HKEY_CURRENT_USER;
    if Registry.OpenKey('\Software\' + APP_REGKEY + '\Forms\Render', True) then
    begin
      WritePlace(Registry);
    end;
  finally
    Registry.Free;
  end;
end;

procedure TRenderForm.btnPauseClick(Sender: TObject);
begin
  if Assigned(Renderer) then
    if Renderer.Suspended = false then begin
      renderer.Suspend;
      btnPause.caption := TextByKey('common-resume');
      SetTaskbarProgressState(tbpsPaused);
    end else begin
      renderer.Resume;
      btnPause.caption := TextByKey('common-pause');
      SetTaskbarProgressState(tbpsNormal);
    end;
end;

procedure TRenderForm.FormCloseQuery(Sender: TObject;
  var CanClose: Boolean);
begin
  if Assigned(Renderer) then
    if Application.MessageBox(PChar(TextByKey('render-status-confirmstop')), 'Apophysis', 36) <> ID_YES then
      CanClose := False
    else
    begin
      if Assigned(Renderer) then begin
        Renderer.Terminate;
        Renderer.WaitFor;
      end;
    end;
end;

procedure TRenderForm.btnSavePresetClick(Sender: TObject);
var
  IFile: TextFile;
  Title, Filename: string;
begin
  SavePresetForm.txtPresetName.Text := cmbPreset.Text;
  if SavePresetForm.ShowModal = mrOK then
  begin
    Title := Trim(SavePresetForm.txtPresetName.Text);
    Filename := AppPath + 'render presets';
    try
      AssignFile(IFile, FileName);
      if FileExists(FileName) then
      begin
        if EntryExists(Title, FileName) then DeleteEntry(Title, FileName);
        Append(IFile);
      end
      else
        ReWrite(IFile);
      WriteLn(IFile, Title + ' {');
      WriteLn(IFile, Trim(cbWidth.text));
      WriteLn(IFile, Trim(cbHeight.text));
      WriteLn(IFile, Trim(txtDensity.text));
      WriteLn(IFile, Trim(txtFilterRadius.text));
      WriteLn(IFile, Trim(txtOversample.text));
      WriteLn(IFile, ExtractFileExt(txtFileName.Text));
      if (not IsLimitingMemory) then
        WriteLn(IFile, 'true')
      else
        WriteLn(IFile, 'false');
      WriteLn(IFile, IntToStr(cbMaxMemory.ItemIndex));
      WriteLn(IFile, cbMaxMemory.Text);
      WriteLn(IFile, '}');
      WriteLn(IFile, '');
      CloseFile(IFile);
    except on EInOutError do
      begin
        Application.MessageBox(PChar(TextByKey('render-preset-saveerror')), 'Apophysis', 16);
        Exit;
      end;
    end;
    ListPresets;
    cmbPreset.ItemIndex := cmbPreset.Items.count - 1;
  end;
end;

procedure TRenderForm.btnBrowseClick(Sender: TObject);
var
  fn, filter, ext: string;
  during: boolean;
begin
  filter := Format('%s|*.png;*.webp;*.jpg;*.jpeg;*.bmp;*.dib|%s|*.png|%s|*.webp|%s|*.jpg;*.jpeg|%s|*.bmp;*.dib|%s|*.*',
        [TextByKey('common-filter-allimages'), TextByKey('common-filter-png'), TextByKey('common-filter-webp'),
         TextByKey('common-filter-jpeg'), TextByKey('common-filter-bitmap'),
         TextByKey('common-filter-allfiles')]);
  // It starts from the present name: without one, "Save" does nothing and the dialog stays open.
  // Whether the file can be replaced is asked at the start, or by TakeImageName if the render has started
  fn := txtFilename.Text;
  // the format that is shown, for a name written without extension
  if FormatOfFile(fn) <> ifUnknown then ext := FormatExt(Ord(FormatOfFile(fn))) else ext := FormatExt(renderFileFormat);
  during := Assigned(Renderer);
  if not OpenSaveFileDialog(RenderForm, Copy(ext, 2, 10), filter, renderPath, TextByKey('common-browse'), fn, false, false, false, false) then exit;
  if FormatOfFile(fn) = ifUnknown then fn := fn + ext
  // Windows adds the first extension of the filter to those it does not know: picture.webp.png
  else if (fn <> txtFilename.Text) and (FormatOfFile(ChangeFileExt(fn, '')) <> ifUnknown) then fn := ChangeFileExt(fn, '');
  if during and not Assigned(Renderer) then begin        // it ended in the meantime
    TooLate;
    exit;
  end;
  if TakeImageName(fn) then renderPath := ExtractFilePath(fn);
end;

procedure TRenderForm.ListPresets;
{ List identifiers in file }
var
  i, p: integer;
  Title: string;
  FStrings: TStringList;
  f: textfile;
begin
  FStrings := TStringList.Create;
  try
    if fileExists(AppPath + 'render presets') then begin
      FStrings.LoadFromFile(AppPath + 'render presets');
      cmbPreset.Clear;
      if (Pos('{', FStrings.Text) <> 0) then begin
        for i := 0 to FStrings.Count - 1 do begin
          p := Pos('{', FStrings[i]);
          if (p <> 0) then  begin
            Title := Trim(Copy(FStrings[i], 1, p - 1));
            if Title <> '' then begin
              cmbPreset.Items.add(Copy(FStrings[i], 1, p - 1));
            end;
          end;
        end;
      end;
    end;
  finally
    FStrings.Free;
  end;
end;

procedure TRenderForm.btnDeletePresetClick(Sender: TObject);
var
  Title, Filename: string;
begin
  Title := Trim(cmbPreset.Text);
  if Title = '' then exit;
  Filename := AppPath + 'render presets';
  if EntryExists(Title, FileName) then DeleteEntry(Title, FileName);
  ListPresets;
end;

procedure TRenderForm.cmbPresetChange(Sender: TObject);
var
  chk: boolean;
  i, j: integer;
  FStrings: TStringList;
  Title, Filename: string;
begin
  Title := Trim(cmbPreset.Text);
  Filename := AppPath + 'render presets';
  if Title = '' then exit;
  if EntryExists(Title, FileName) then
  begin
  // Load preset
    FStrings := TStringList.Create;
    try
      FStrings.LoadFromFile(Filename);
      for i := 0 to FStrings.Count - 1 do
        if Pos(LowerCase(Title) + ' {', Lowercase(FStrings[i])) <> 0 then
        begin
          chk := chkMaintain.checked;
          chkMaintain.Checked := False;
          j := i + 1;
          cbWidth.Text := FStrings[j];
          inc(j);
          cbHeight.text := FStrings[j];
          chkMaintain.Checked := chk;
          inc(j);
          txtDensity.text := FStrings[j];
          inc(j);
          txtFilterRadius.text := FStrings[j];
          inc(j);
          txtOversample.text := FStrings[j];
          inc(j);
          txtFileName.Text := ChangeFileExt(txtFileName.Text, FStrings[j]);
          inc(j);
          //if Fstrings[j] = 'true' then (not IsLimitingMemory) else chkLimitMem.checked := false;
          inc(j);
          cbMaxMemory.ItemIndex := StrToInt(Fstrings[j]);
          //cbMaxMemory.enabled := chkLimitMem.checked;
          inc(j);
          cbMaxMemory.Text := Fstrings[j];
          break;
        end;
    finally
      FStrings.Free;
    end
  end;
  ImageWidth := StrToInt(cbWidth.Text);
  ImageHeight := StrToInt(cbHeight.Text);
  Sample_Density := StrToFloat(txtDensity.Text);
  ShowMemoryStatus;
end;

procedure TRenderForm.chkMaintainClick(Sender: TObject);
begin
  Ratio := ImageWidth / ImageHeight;
end;

procedure TRenderForm.PrepareNoise;
var
  memory: int64;
begin
  Renderer.Noise := renderNoise;
  // The noise settings can be changed after it, and also while it calculates: if there is room, for that too
  if not FRetouchOnly then Renderer.Auto.Mode := TAutoMode(Max(0, cbAuto.ItemIndex));
  Renderer.Auto.Goal := NoiseGoal;
  if chkPostProcess.Checked or chkRaw.Checked or Renderer.Auto.Used or (SlicesFor(true, memory) = 1) then begin
    Renderer.ReserveMargin := MAX_NOISE_MARGIN;
    Renderer.KeepBuckets := chkPostProcess.Checked;
    Renderer.KeepDepths := true;
    // each group can then have its own settings on the background
    Renderer.KeepLayers := chkPostProcess.Checked or chkRaw.Checked;
  end;
end;

// where it will be saved, if the user wants to complete it later
procedure TRenderForm.PrepareHalf;
var
  raw: string;
begin
  // of a series of flames, each has its own file
  if FSeries then raw := ExtractFilePath(RawName) + ExtractFileName(HalfNameFor(FileName)) else raw := RawName;
  Renderer.PartialFile := raw;
  Renderer.FlameText := MainForm.RetrieveXML(cp);
  DescribeHalf(cp, FileName, chkPostProcess.Checked, Renderer.Extra);
  Renderer.Extra.Values['auto'] := AutoModeNames[TAutoMode(Max(0, cbAuto.ItemIndex))];
  Renderer.Extra.Values['noise-goal'] := IntToStr(NoiseGoal);
  Renderer.RawFile := raw;
  Renderer.SaveRaw := chkRaw.Checked and not FRetouchOnly;
  if FHalf = nil then exit;
  Renderer.PartialFile := FHalfName;
  Renderer.AsItIs := FAsItIs;
  if FRetouchOnly then Renderer.KeepBuckets := true;
  Output.Lines.Add('  ' + Format(TextByKey('render-half-resumed'), [FHalfName, Round(100 * FHalf.Number('done'))]));
  Renderer.Partial := FHalf;
  FHalf := nil;
end;

procedure TRenderForm.ShowHalfButton;
begin
  btnHalf.Enabled := true;
  btnHalf.Caption := TextByKey('render-half-open');
  btnHalf.Hint := TextByKey('render-half-open-tip');
end;

procedure TRenderForm.btnHalfClick(Sender: TObject);
var
  fn: string;
begin
  if Assigned(Renderer) then begin
    // the window goes on while it is written; the end of the thread is seen as usual
    bRenderAll := false;
    btnHalf.Enabled := false;
    btnPause.Enabled := false;
    btnPause.Caption := TextByKey('common-pause');
    Renderer.StopAndSave;
    exit;
  end;
  if bRenderAll then exit;
  if OpenSaveFileDialog(RenderForm, PARTIAL_EXT, RawFilter,
    ExtractFilePath(txtFilename.Text), TextByKey('common-browse'), fn, true, false, false, true) then ResumeHalf(fn);
end;

procedure TRenderForm.ResumeHalf(const fileName: string);
var
  partial: TPartialRender;
  half: THalfRender;
  flame: TControlPoint;
  noise: TNoiseSettings;
  place: string;
  choice: THalfChoice;
  kept: array[0..2] of integer;
begin
  if Assigned(Renderer) then exit;
  kept[0] := JPEGQuality;
  kept[1] := WebPQuality;
  kept[2] := Ord(WebPLossless);
  partial := nil;
  try
    partial := TPartialRender.Create(fileName);
    flame := FlameOfHalf(partial, half);
  except
    on E: Exception do begin
      partial.Free;
      Application.MessageBox(PChar(E.Message), 'Apophysis', MB_ICONERROR);
      exit;
    end;
  end;
  // a complete one has nothing to calculate; the other can be finished, or used as it is
  choice := hcRetouch;
  if not partial.Whole then begin
    choice := hcComplete;
    if partial.Even then choice := AskHalf(Round(100 * partial.Number('done')));
  end;
  if choice = hcNothing then begin
    flame.Free;
    partial.Free;
    JPEGQuality := kept[0];
    WebPQuality := kept[1];
    WebPLossless := kept[2] <> 0;
    exit;
  end;
  FRetouchOnly := choice = hcRetouch;
  FAsItIs := FRetouchOnly;
  if not FRetouchOnly and NoiseFromText(partial['noise'], noise) then renderNoise := noise;
  cp.Free;
  cp := flame;
  zoom := cp.zoom;
  Center[0] := cp.center[0];
  Center[1] := cp.center[1];
  // the settings of that render take the place of those of the window
  Ratio := half.Width / half.Height;
  cbWidth.Text := IntToStr(half.Width);
  cbHeight.Text := IntToStr(half.Height);
  txtDensity.Text := FloatToStr(half.Density);
  txtFilterRadius.Text := FloatToStr(half.Filter);
  txtOversample.Text := IntToStr(half.Oversample);
  if not FRetouchOnly then begin
    SetQuietly(chkPostProcess, half.Retouch);
    if partial['auto'] <> '' then cbAuto.ItemIndex := Min(Ord(amValues), Ord(AutoModeFromName(partial['auto'])))      // the amount alone is of the command line
    else if (partial.Int('amount-auto') = 1) or (partial.Int('values-auto') = 1) then cbAuto.ItemIndex := Ord(amValues)
    else if partial['noise-auto'] <> '' then cbAuto.ItemIndex := 1 + Ord(partial.Int('tones-auto') = 1);     // of the command line
    if partial['noise-goal'] <> '' then NoiseGoal := EnsureRange(partial.Int('noise-goal'), 0, 99);
  end;
  ShowNoise;
  ImageWidth := half.Width;
  ImageHeight := half.Height;
  Sample_Density := half.Density;
  Filter_Radius := half.Filter;
  Oversample := half.Oversample;
  // the file may come from another computer
  place := half.ImageName;
  if not DirectoryExists(ExtractFileDir(place)) then
    place := ExtractFilePath(ExpandFileName(fileName)) + ExtractFileName(StringReplace(place, '\', '/', [rfReplaceAll]));
  FHalf := partial;
  FHalfName := fileName;
  // its RAW goes on in the same file
  FRawName := '';
  if not FRetouchOnly and (fileName <> HalfNameFor(place)) then FRawName := fileName;
  txtFilename.Text := place;
  Self.FileName := place;
  ShowFormat;
  bRenderAll := false;
  btnRenderClick(btnRender);
  if not Assigned(Renderer) then begin     // something was refused, or the user changed idea
    FreeAndNil(FHalf);
    FHalfName := '';
    FRawName := '';
    FRetouchOnly := false;
    ShowFormat;
    ShowRaw;
  end;
  FAsItIs := false;
end;

procedure TRenderForm.ShowNoise;
begin
  lblNoise.Caption := NoiseSummary(renderNoise);
end;

procedure TRenderForm.btnNoiseClick(Sender: TObject);
var
  noise: TNoiseSettings;
  sample: TControlPoint;
begin
  if cp = nil then exit;
  sample := cp.Clone;
  try
    sample.AdjustScale(ImageWidth, ImageHeight);
    sample.sample_density := Sample_Density;
    sample.spatial_oversample := Oversample;
    sample.spatial_filter_radius := Filter_Radius;
    if Assigned(Renderer) then begin
      // the size and the quality are decided; the noise is reduced at the end
      noise := renderNoise;
      if not EditNoise(noise, sample, true) then exit;
      if not Assigned(Renderer) then exit;       // it ended in the meantime
      if not Renderer.ChangeNoise(noise) then begin
        if Renderer.CanChange then Output.Lines.Add(TimeToStr(Now) + ' : ' + TextByKey('common-trace-notenoughmemory')) else TooLate;
        exit;
      end;
      renderNoise := noise;
      ShowNoise;
      Output.Lines.Add('  ' + TextByKey('noise-title') + ': ' + NoiseSummary(noise));
    end
    else if EditNoise(renderNoise, sample) then begin
      txtDensity.Text := FloatToStr(sample.sample_density);
      txtFilterRadius.Text := FloatToStr(sample.spatial_filter_radius);
      txtOversample.Text := IntToStr(sample.spatial_oversample);
      ShowNoise;
      ShowMemoryStatus;
    end;
  finally
    sample.Free;
  end;
end;

procedure TRenderForm.DoPostProcess;
begin
  frmPostProcess.cp := cp;
  frmPostProcess.SetRenderer(Renderer.GetRenderer);
  frmPostProcess.SetControlPoint(CP);
  frmPostProcess.SetImageName(FileName);
  frmPostProcess.Show;
end;

function TurnOff: boolean;
begin
  {$ifdef MSWINDOWS}
  Result := SysUtils.ExecuteProcess(SysUtils.GetEnvironmentVariable('SystemRoot') + '\System32\shutdown.exe', ['/s', '/t', '0']) = 0;
  {$else}
  Result := SysUtils.ExecuteProcess('/usr/bin/systemctl', ['poweroff']) = 0;
  {$endif}
end;

procedure TRenderForm.chkSaveIncompleteRendersClick(Sender: TObject);
begin
  SaveIncompleteRenders := chkSaveIncompleteRenders.Checked;
end;

procedure TRenderForm.btnGoToClick(Sender: TObject);
var
  path:string;
begin
  path := ExtractFilePath(txtFilename.Text);
  if (path <> '') then WinShellExecute('open', path);
end;


procedure TRenderForm.cbMaxMemoryChange(Sender: TObject);
begin
  ShowMemoryStatus;
end;

procedure TRenderForm.btnSaveLogClick(Sender: TObject);
var fn: string; sl: TStringList;
begin
 fn := ChangeFileExt(txtFilename.Text, '.log');
 if OpenSaveFileDialog(RenderForm, '.log',
    Format('Render-Log (*.log;*.txt)|*.log;*.txt|%s|*.*', [TextByKey('common-filter-allfiles')]),
    SaveDialog.InitialDir, TextByKey('common-browse'), fn, false, true, false, false)
 then begin
    sl := TStringList.Create;
    sl.Text := Output.Text;
    sl.SaveToFile(fn);
    sl.Destroy;
  end;
end;

function AskTheUser(done: integer): THalfChoice;
begin
  case QuestionDlg('Apophysis', Format(TextByKey('render-raw-ask'), [done]), mtConfirmation,
    [mrYes, TextByKey('render-raw-complete'), mrNo, TextByKey('render-raw-asitis'), mrCancel, TextByKey('common-cancel')], 0) of
    mrYes: Result := hcComplete;
    mrNo: Result := hcRetouch;
  else
    Result := hcNothing;
  end;
end;

initialization
  AskHalf := AskTheUser;
  PowerOff := TurnOff;

end.

