{
  The texts of the interface.

  English is written here. German, Spanish, French, Italian, Portuguese and Russian are in
  Languages/<code>.txt, one key=text for each line in UTF-8, and are built into the program through
  Resources/languages.rc: linux/languages.sh makes languages.res again after a change. A text missing
  from a language stays in English.

  Files .xml in the folder Languages beside the program, as in Apophysis 7X, can be chosen too.
}
unit Translation;

{$mode delphi}{$H+}

interface

uses Global, Classes, Forms, LibXmlParser, LibXmlComps, SysUtils, RegexHelper;

type
  TBuiltinLanguage = record
    Code, Name, LocalName: string;
  end;

const
  BuiltinLanguages: array[0..6] of TBuiltinLanguage = (
    (Code: 'en'; Name: 'English'; LocalName: 'English'),
    (Code: 'de'; Name: 'German'; LocalName: 'Deutsch'),
    (Code: 'es'; Name: 'Spanish'; LocalName: 'Español'),
    (Code: 'fr'; Name: 'French'; LocalName: 'Français'),
    (Code: 'it'; Name: 'Italian'; LocalName: 'Italiano'),
    (Code: 'pt'; Name: 'Portuguese'; LocalName: 'Português'),
    (Code: 'ru'; Name: 'Russian'; LocalName: 'Русский'));

// The choices of the settings: '' is the language of the system, then the codes of the built-in ones, then files
procedure ListLanguages;
procedure LanguageInfo(path: string; var name, localName: string);
function LanguageAuthor(path: string): string;
// '', a code or a file: what it cannot find is in English
procedure LoadLanguage(path: string);
function SystemLanguage: string;
function PickLanguage(const wanted: string): string;   // it_IT.UTF-8 -> it, one that is not here -> en
function CurrentLanguage: string;
function BuiltinIndex(const code: string): integer;    // -1 if it is not one of them
function TextByKey(key: string): string;
// For the tests: every text as key=English, and a built-in language as it is written
procedure ListTexts(list: TStrings);
function BuiltinSource(const code: string): string;
// For the texts written in a form and not set by its code
function TranslateText(const english: string): string;
procedure TranslateForm(form: TComponent);
procedure TranslateFormsWhenShown;

type
  TParser = class
    public
      constructor Create;
      destructor Destroy; override;

      procedure ListXmlScannerStartTag(Sender: TObject; TagName: string; Attributes: TAttrList);
      procedure ListXmlScannerEndTag(Sender: TObject; TagName: string);
      procedure ListXmlScannerEmptyTag(Sender: TObject; TagName: string; Attributes: TAttrList);
      procedure ListXmlScannerContent(Sender: TObject; Content: string);
    private
      currentTagname: string;
      parentTagnames: TStringList;
  end;

implementation

uses
  LCLType, ComCtrls, TypInfo, contnrs{$ifndef MSWINDOWS}, gettext{$endif};

{$R '../Resources/languages.res'}

type
  TText = class
    Key, English, Translated: string;
  end;

  TFormWatcher = class
    procedure Shown(Sender: TObject; Form: TCustomForm);
  end;

var
  Texts: TFPHashObjectList;        // by key, with every English text
  ByEnglish: TFPHashObjectList;    // the same objects by English text
  Current: string = 'en';
  Watcher: TFormWatcher;

procedure LoadEnglish; forward;

procedure Need;
begin
  if Texts <> nil then exit;
  ByEnglish := TFPHashObjectList.Create(false);
  Texts := TFPHashObjectList.Create(true);
  LoadEnglish;
end;

procedure Add(const key, value: string);
var
  t: TText;
begin
  t := TText.Create;
  t.Key := key;
  t.English := value;
  t.Translated := value;
  Texts.Add(LowerCase(key), t);
  // the names of a hash list are short
  if (Length(value) <= 200) and (value <> '') and (ByEnglish.FindIndexOf(Trim(value)) < 0) then ByEnglish.Add(Trim(value), t);
end;

procedure Translate(const key, value: string);
var
  t: TText;
begin
  t := TText(Texts.Find(LowerCase(key)));
  if (t <> nil) and (value <> '') then t.Translated := value;
end;

function BuiltinIndex(const code: string): integer;
begin
  for Result := 0 to High(BuiltinLanguages) do
    if SameText(BuiltinLanguages[Result].Code, code) then exit;
  Result := -1;
end;

procedure ListLanguages;
var
  searchResult: TSearchRec;
  i: integer;
begin
  for i := 0 to High(BuiltinLanguages) do AvailableLanguages.Add(BuiltinLanguages[i].Code);
  if FindFirst(ExtractFilePath(Application.ExeName) + 'Languages' + PathDelim + '*.xml', faAnyFile, searchResult) = 0 then
  begin
    repeat
      AvailableLanguages.Add(ExtractFilePath(Application.ExeName) + 'Languages' + PathDelim + searchResult.Name);
    until (FindNext(searchResult) <> 0);
    SysUtils.FindClose(searchResult);
  end;
end;

function ReadHeader(const path, exp: string): string;
var
  sl: TStringList;
begin
  sl := TStringList.Create;
  try
    sl.LoadFromFile(path);
    Result := GetStringPart(sl.Text, exp, 1, '');
  finally
    sl.Free;
  end;
end;

procedure LanguageInfo(path: string; var name, localName: string);
var
  i: integer;
begin
  i := BuiltinIndex(path);
  if i >= 0 then begin
    name := BuiltinLanguages[i].Name;
    localName := BuiltinLanguages[i].LocalName;
    exit;
  end;
  name := '';
  localName := '';
  if not FileExists(path) then exit;
  name := ReadHeader(path, '\stitle="([^"]*)"');
  localName := ReadHeader(path, '\slocalized-title="([^"]*)"');
end;

function LanguageAuthor(path: string): string;
begin
  Result := '';
  if (BuiltinIndex(path) < 0) and FileExists(path) then Result := ReadHeader(path, '\sauthor="([^"]*)"');
end;

function PickLanguage(const wanted: string): string;
var
  n: integer;
begin
  n := 1;
  while (n <= Length(wanted)) and (wanted[n] in ['A'..'Z', 'a'..'z']) do Inc(n);
  Result := LowerCase(Copy(wanted, 1, n - 1));
  if BuiltinIndex(Result) < 0 then Result := 'en';
end;

{$ifdef MSWINDOWS}
// the language of the menus of Windows, which may differ from that of dates and numbers
function GetUserDefaultUILanguage: Word; stdcall; external 'kernel32.dll';

function SystemLanguage: string;
begin
  case GetUserDefaultUILanguage and $3FF of
    $07: Result := 'de';
    $0A: Result := 'es';
    $0C: Result := 'fr';
    $10: Result := 'it';
    $16: Result := 'pt';
    $19: Result := 'ru';
  else
    Result := 'en';
  end;
end;
{$else}
function SystemLanguage: string;
var
  long, short: string;
begin
  GetLanguageIDs(long, short);
  if long = '' then long := short;
  Result := PickLanguage(long);
end;
{$endif}

function CurrentLanguage: string;
begin
  Result := Current;
end;

function BuiltinSource(const code: string): string;
var
  r: TResourceStream;
begin
  r := TResourceStream.Create(HInstance, 'LANG_' + UpperCase(code), RT_RCDATA);
  try
    SetLength(Result, r.Size);
    if Result <> '' then r.ReadBuffer(Result[1], r.Size);
  finally
    r.Free;
  end;
end;

procedure ListTexts(list: TStrings);
var
  i: integer;
begin
  Need;
  for i := 0 to Texts.Count - 1 do list.Add(TText(Texts[i]).Key + '=' + TText(Texts[i]).English);
end;

procedure LoadBuiltin(const code: string);
var
  sl: TStringList;
  i, n: integer;
begin
  sl := TStringList.Create;
  try
    sl.Text := BuiltinSource(code);
    for i := 0 to sl.Count - 1 do begin
      n := Pos('=', sl[i]);
      if (n > 1) and (sl[i][1] <> '#') then Translate(Copy(sl[i], 1, n - 1), Copy(sl[i], n + 1, MaxInt));
    end;
  finally
    sl.Free;
  end;
end;

procedure LoadFile(const path: string);
var
  parser: TParser;
  scanner: TEasyXmlScanner;
begin
  parser := TParser.Create;
  scanner := TEasyXmlScanner.Create(nil);
  try
    scanner.OnStartTag := parser.ListXmlScannerStartTag;
    scanner.OnEndTag := parser.ListXmlScannerEndTag;
    scanner.OnEmptyTag := parser.ListXmlScannerEmptyTag;
    scanner.OnContent := parser.ListXmlScannerContent;
    scanner.Filename := path;
    scanner.Execute;
  finally
    scanner.Free;
    parser.Free;
  end;
end;

procedure LoadLanguage(path: string);
var
  i: integer;
begin
  Need;
  for i := 0 to Texts.Count - 1 do TText(Texts[i]).Translated := TText(Texts[i]).English;
  if path = '' then path := SystemLanguage;
  if BuiltinIndex(path) > 0 then LoadBuiltin(BuiltinLanguages[BuiltinIndex(path)].Code)
  else if (BuiltinIndex(path) < 0) and FileExists(path) then LoadFile(path)
  else path := 'en';
  Current := path;
end;

function TextByKey(key: string): string;
var
  t: TText;
begin
  Need;
  t := TText(Texts.Find(LowerCase(key)));
  if t <> nil then Result := t.Translated else Result := '#ERR_NO_TEXT#';
end;

function TranslateText(const english: string): string;
var
  t: TText;
begin
  Need;
  Result := english;
  if (Length(english) < 2) or (Length(english) > 200) then exit;
  t := TText(ByEnglish.Find(Trim(english)));
  if t <> nil then Result := t.Translated;
end;

procedure TranslateForm(form: TComponent);

  procedure One(c: TComponent; const prop: string);
  var
    before, after: string;
  begin
    if not IsPublishedProp(c, prop) then exit;
    before := GetStrProp(c, prop);
    after := TranslateText(before);
    if after <> before then SetStrProp(c, prop, after);
  end;

var
  i, j: integer;
  c: TComponent;
begin
  if Current = 'en' then exit;
  for i := -1 to form.ComponentCount - 1 do begin
    if i < 0 then c := form else c := form.Components[i];
    One(c, 'Caption');
    One(c, 'Hint');
    if c is TListView then
      for j := 0 to TListView(c).Columns.Count - 1 do
        TListView(c).Columns[j].Caption := TranslateText(TListView(c).Columns[j].Caption);
  end;
end;

procedure TFormWatcher.Shown(Sender: TObject; Form: TCustomForm);
begin
  if Form.Visible then TranslateForm(Form);
end;

procedure TranslateFormsWhenShown;
begin
  if Watcher <> nil then exit;
  Watcher := TFormWatcher.Create;
  Screen.AddHandlerFormVisibleChanged(Watcher.Shown);
end;

constructor TParser.Create;
begin
  self.parentTagnames := TStringList.Create;
end;

destructor TParser.Destroy;
begin
  self.parentTagnames.Free;
  inherited;
end;

procedure TParser.ListXmlScannerStartTag(Sender: TObject; TagName: string; Attributes: TAttrList);
begin
  self.parentTagnames.Add(self.currentTagname);
  self.currentTagname := TagName;
end;
procedure TParser.ListXmlScannerEndTag(Sender: TObject; TagName: string);
var lastIndex : integer;
begin
  lastIndex := self.parentTagnames.Count - 1;
  self.currentTagname := self.parentTagnames.Strings[lastIndex];
  self.parentTagnames.Delete(lastIndex);
end;
procedure TParser.ListXmlScannerEmptyTag(Sender: TObject; TagName: string; Attributes: TAttrList);
var lastIndex : integer;
begin
  self.parentTagnames.Add(self.currentTagname);
  self.currentTagname := TagName;
  self.ListXmlScannerContent(Sender, '');
  lastIndex := self.parentTagnames.Count - 1;
  self.currentTagname := self.parentTagnames.Strings[lastIndex];
  self.parentTagnames.Delete(lastIndex);
end;
procedure TParser.ListXmlScannerContent(Sender: TObject; Content: string);
const root: string = 'stringtable';
var key, tn: string; i: integer;
begin
  key := '';
  for i:=0 to self.parentTagnames.Count - 1 do begin
    tn := self.parentTagnames.Strings[i];
    if not (tn = '') and not (tn = root) then key := key + tn + '-';
  end;
  key := key + self.currentTagname;
  Translate(key, Content);
end;

procedure LoadEnglish;
begin
  Add('common-ok', 'OK');
  Add('common-cancel', 'Cancel');
  Add('common-apply', 'Apply');
  Add('common-yes', 'Yes');
  Add('common-no', 'No');
  Add('common-lowquality', 'Low Quality');
  Add('common-mediumquality', 'Medium Quality');
  Add('common-highquality', 'High Quality');
  Add('common-copy', 'Copy');
  Add('common-paste', 'Paste');
  Add('common-delete', 'Delete');
  Add('common-rename', 'Rename');
  Add('common-undo', 'Undo');
  Add('common-redo', 'Redo');
  Add('common-width', 'Width');
  Add('common-height', 'Height');
  Add('common-size', 'Size');
  Add('common-pixels', 'Pixels');
  Add('common-keepaspect', 'Maintain aspect ratio');
  Add('common-destination', 'Destination');
  Add('common-filename', 'File name');
  Add('common-browse', 'Browse...');
  Add('common-quality', 'Quality');
  Add('common-filterradius', 'Filter Radius');
  Add('common-density', 'Density');
  Add('common-oversample', 'Oversample');
  Add('common-gamma', 'Gamma');
  Add('common-brightness', 'Brightness');
  Add('common-contrast', 'Contrast');
  Add('common-vibrancy', 'Vibrancy');
  Add('common-background', 'Background');
  Add('common-gammathreshold', 'Gamma Threshold');
  Add('common-start', 'Start');
  Add('common-pause', 'Pause');
  Add('common-resume', 'Resume');
  Add('common-close', 'Close');
  Add('common-clear', 'Clear');
  Add('common-enabled', 'Enabled');
  Add('common-disabled', 'Disabled');
  Add('common-minimum', 'Minimum');
  Add('common-maximum', 'Maximum');
  Add('common-resetlocation', 'Reset location');
  Add('common-genericopenfailure', 'Unable to open "%s".');
  Add('common-genericsavefailure', 'Unable to save "%s".');
  Add('common-invalidformat', 'Invalid format.');
  Add('common-confirmexit', 'Do you really want to exit? All unsaved data will be lost!');
  Add('common-confirmdelete', 'Are you sure you want to permanently delete "%s"?');
  Add('common-dragpanelhint', 'Click and drag to change value');
  Add('common-trace-pausing', 'Pausing render');
  Add('common-trace-resuming', 'Resuming render');
  Add('common-trace-terminating', 'Terminating render');
  Add('common-trace-stopping', 'Stopping render');
  Add('common-trace-saving', 'Saving image...');
  Add('common-trace-creating-simple', 'Creating image...');
  Add('common-trace-reducingnoise', 'Reducing noise...');
  Add('noise-title', 'Noise reduction');
  Add('noise-summary-changed', 'own values');
  Add('noise-summary-speckles', 'isolated points %d');
  Add('noise-open', 'Settings and preview...');
  Add('noise-method', 'Algorithm');
  Add('noise-method-none', 'None');
  Add('noise-method-statistical', 'Statistical (from the number of points)');
  Add('noise-method-adaptive', 'Adaptive density');
  Add('noise-method-nlm', 'Non-local means');
  Add('noise-method-adaptivenlm', 'Adaptive density + non-local means');
  Add('noise-method-bilateral', 'Bilateral');
  Add('noise-method-median', 'Median');
  Add('noise-hint-none', 'The picture is left as it is, except for the isolated points.');
  Add('noise-hint-statistical', 'Knows how much noise each place has, and joins only the parts that differ because of it. The most precise: try it first.');
  Add('noise-hint-adaptive', 'Spreads the points where they are few. Fast: it keeps lines and brightness.');
  Add('noise-hint-nlm', 'Averages the parts of the picture that look alike. Good for fine, regular textures.');
  Add('noise-hint-adaptivenlm', 'Both, one after the other. The smoothest and the slowest.');
  Add('noise-hint-bilateral', 'Averages near pixels with similar colours. Good for soft surfaces with sharp edges.');
  Add('noise-hint-median', 'The middle value of the near pixels. Removes grain, but rounds the thin lines.');
  Add('noise-param-points', 'Points in each disc');
  Add('noise-param-spread', 'Widest disc (pixels)');
  Add('noise-param-minimum', 'Narrowest disc (pixels/10)');
  Add('noise-param-strength', 'Strength');
  Add('noise-param-radius', 'Radius (pixels)');
  Add('noise-param-patch', 'Compared area (pixels)');
  Add('noise-param-falloff', 'Weight of far pixels (%)');
  Add('noise-param-threshold', 'Smallest difference');
  Add('noise-param-scales', 'Looks at the picture');
  Add('noise-tip-points', 'Where fewer points have fallen, each is spread until its disc holds this many: more points, smoother picture.');
  Add('noise-tip-spread', 'The disc never grows beyond this: lower it if thin lines fade.');
  Add('noise-tip-minimum', 'Spreads the dense parts too, by tenths of a pixel. 0 leaves them sharp.');
  Add('noise-param-uniform', 'Even background');
  Add('noise-tip-uniform', 'Widens the discs only where the points are few, so that they do not become spots. The dense parts do not change.');
  Add('noise-tip-strength', 'How different the pixels averaged together can be: too much of it merges the shapes.');
  Add('noise-tip-radius', 'How far around each pixel the others are searched. Wider is slower.');
  Add('noise-tip-patch', 'Pixels compared on each side: 1 for grain, 3 for regular textures.');
  Add('noise-tip-falloff', 'How much the pixels far from the middle count, as a percentage of the radius.');
  Add('noise-tip-threshold', 'Smaller differences are left as they are. 0 corrects everything.');
  Add('noise-tip-scales', '1 is only the fine grain. Each one more looks from twice as far, and removes the wide, slow blotches too.');
  Add('noise-space', 'Correction');
  Add('noise-space-flat', '2D: the picture as it is');
  Add('noise-space-depth', '3D: by distance');
  Add('noise-space-tip', '2D treats near points alike. 3D keeps apart what is in front and what is behind, for flames with depth.');
  Add('noise-tolerance', '3D: separation (% of depth)');
  Add('noise-tolerance-tip', 'Distance at which two parts are no longer mixed. Lower values separate more, and clean less.');
  Add('noise-flat', 'This flame has no depth: 3D works as 2D.');
  Add('noise-speckles', 'Remove isolated points');
  Add('noise-spots', 'Remove points of another colour');
  Add('noise-spots-tip', 'Small spots whose colour differs from that around, dark ones too, take the colour around them. Higher: smaller differences are enough. Lines and shapes stay.');
  Add('noise-spotsize', 'Size of the points (pixels)');
  Add('noise-spotsize-tip', 'The widest spot that is removed. Higher: large ones too, but small details can disappear.');
  Add('noise-detail', 'Original detail kept (%)');
  Add('noise-amount', 'Amount (%)');
  Add('noise-amount-tip', 'How much noise reduction: 100 is what the values below say, less is weaker, 0 is nothing, more is stronger.');
  Add('noise-amount-done', 'amount %d%%');
  Add('noise-rest', 'Out of the zone (%)');
  Add('noise-rest-tip', 'Amount for the rest of the picture, compared with the zone: 0 leaves it as it is, 100 treats it like the zone.');
  Add('noise-balance', 'Less strength where it is dense');
  Add('noise-balance-tip', 'Above 0 the correction is full where the points are few and fades where they are many. Below 0 the opposite. 0: the same everywhere.');
  Add('noise-zoom', 'Zoom');
  Add('noise-zoom-fit', 'Fit');
  Add('noise-compare', 'Original on the left (drag the line)');
  Add('noise-reset', 'Defaults');
  Add('noise-reset-tip', 'Default values for this algorithm. Those of the others do not change.');
  Add('noise-where', 'Where the noise is:');
  Add('noise-where-whole', 'the whole picture');
  Add('noise-where-sparse', 'parts with few points');
  Add('noise-where-dense', 'parts with many points');
  Add('noise-where-zone', 'a zone that I draw');
  Add('noise-place', 'Apply to');
  Add('noise-place-zone', 'only the drawn zone');
  Add('noise-place-tip', 'The part of the picture that is corrected. "Out of the zone" says how much of the correction the rest receives.');
  Add('noise-where-tip', 'Where the tuning looks: the whole picture, the parts where the points are few or many, or a zone drawn with the mouse. Nothing changes until it starts.');
  Add('noise-where-waits', 'The zone was drawn again: the picture still has the one before');
  Add('noise-where-apply-tip', 'Applies the new zone with the present values. Any change in the panel on the right does it too.');
  Add('noise-goal', 'Noise to remove:');
  Add('noise-goal-best', 'as much as it is good');
  Add('noise-goal-tip', 'How much of the grain has to go away: with 100, two renders of this flame would be identical. More of it also blurs the fine details. "As much as it is good" stops where the details would be lost. A number from 1 to 99 can be typed; the render window uses it too, when it chooses by itself.');
  Add('noise-keep', 'Algorithm:');
  Add('noise-keep-best', 'the most suitable');
  Add('noise-keep-own', 'the one on the right');
  Add('noise-keep-tip', 'The tuning can choose the algorithm too, or only find the values of the one chosen in the panel on the right.');
  Add('noise-auto', 'Start tuning');
  Add('noise-auto-stop', 'Stop');
  Add('noise-auto-tip', 'Tries the algorithms and their values on this flame: the lists and the sliders on the right move by themselves while it searches. It can take some minutes; "Stop" ends it whenever you want, and keeps the best values found until then. Each trial is measured: to a clean picture, made again from this flame, its own noise is added, and the values are judged by how near they bring it back. The error is the distance that remains, between the grain that is left and the details that were lost; without any correction it is 100.');
  Add('noise-auto-idle', '"Start tuning" finds the algorithm and its values, and writes them on the right. Until then nothing changes.');
  Add('noise-auto-method', 'First choose an algorithm on the right');
  Add('noise-auto-trying', 'Trial %d: %s');
  Add('noise-auto-best', 'The best until now: removes %d%% of the noise, error at %d%%');
  Add('noise-auto-stopped', 'stopped, removes %d%% of the noise, error at %d%% (%d trials), values on the right');
  Add('noise-auto-early', 'Stopped before finding better values: nothing has changed');
  Add('noise-auto-draw', 'Draw the zone on the picture');
  Add('noise-auto-working', 'Trying the settings...');
  Add('noise-auto-done', 'chosen from %d trials, values on the right');
  Add('noise-auto-removed', 'removes %d%% of the noise, error at %d%% (%d trials), values on the right');
  Add('noise-auto-less', 'removes %d%% of the noise, %d%% cannot be reached here; values on the right');
  Add('noise-auto-nothing', 'already clean: a correction would remove more details than noise');
  Add('noise-auto-few', 'Too few points to choose');
  Add('noise-summary-zone', 'only in a zone');
  Add('noise-summary-layers', '%d layers');
  Add('noise-tab-whole', 'Whole picture');
  Add('noise-tab-layers', 'Layers (%d)');
  Add('noise-tab-tip', 'The layers are reductions for one kind of place only, above that of the whole picture. The tuning creates those that are worth it.');
  Add('noise-layer-hint', 'Each column is a reduction for one kind of place, with its own values. Density: 50 is the middle of the picture. Shapes: 0 is flat, high values are lines and textures.');
  Add('noise-layer-density-from', 'Density from');
  Add('noise-layer-density-to', 'Density up to');
  Add('noise-layer-shapes-from', 'Shapes from');
  Add('noise-layer-shapes-to', 'Shapes up to');
  Add('noise-layer-soft', 'Soft border');
  Add('noise-layer-none', 'none');
  Add('noise-layer-statistical', 'statistical');
  Add('noise-layer-adaptive', 'adaptive');
  Add('noise-layer-add', 'Add a layer');
  Add('noise-layer-remove', 'Remove this one');
  Add('auto-tones-chosen', 'Tones chosen: brightness %.4g, gamma %.4g, contrast %.4g, vibrancy %.4g');
  Add('auto-noise-chosen', 'Noise reduction chosen:');
  Add('auto-noise-removed', 'It removes %d%% of the noise');
  Add('auto-mode-none', 'Automatic: none');
  Add('auto-mode-noise', 'Automatic: noise');
  Add('auto-mode-all', 'Automatic: tones and noise');
  Add('auto-mode-values', 'Automatic: noise, algorithm as set');
  Add('auto-amount-nothing', 'No noise reduction was chosen: there are no values to find');
  Add('auto-mode-tip', 'When the points are ready it chooses by itself, for this flame, the noise reduction, only its values with the algorithm you have set, or also brightness, gamma, contrast and vibrancy. How much noise to remove is that of the noise window. It can still be changed while it calculates.');
  Add('postprocess-tones', 'Automatic tones');
  Add('postprocess-tones-tip', 'Chooses brightness, gamma, contrast and vibrancy for this flame');
  Add('postprocess-all', 'All automatic');
  Add('postprocess-all-tip', 'Chooses the tones, then starts the tuning of the noise as it is set below. Every value can still be changed by hand.');
  Add('backdrop-title', 'Fractal and background');
  Add('backdrop-info', 'How the fractal reacts with its background. It works only if the background is not transparent; at the beginning everything is off.');
  Add('adjustment-tab-backdrop-title', 'Background reaction');
  Add('backdrop-for', 'Applies to');
  Add('backdrop-for-tip', 'The whole fractal, or one of its groups of transforms: they are chosen in the colour reactions');
  Add('backdrop-whole', 'The whole fractal');
  Add('backdrop-own', 'Its own values');
  Add('backdrop-own-tip', 'Off: this group has the values of the whole fractal');
  Add('backdrop-without', 'Transparent background');
  Add('backdrop-without-tip', 'Without a background there is nothing to react with: these settings wait until there is one again');
  Add('backdrop-follows', 'This group has the values of the whole fractal. If you change one here, it gets its own.');
  Add('backdrop-nothing', 'With this background, this way of reacting changes nothing: choose another one, or another colour.');
  Add('backdrop-vanishes', 'With this background, this way of reacting makes the fractal disappear: choose another one, or another colour.');
  Add('backdrop-param-opacity', 'Opacity (%)');
  Add('backdrop-tip-opacity', 'How much the fractal covers the background: under 100 it fades into it, over 100 its thin parts become fuller');
  Add('backdrop-param-speed', 'Speed');
  Add('backdrop-tip-speed', 'The denser the fractal, the more it reacts. High: even the thinnest parts react completely, at once');
  Add('backdrop-param-angle', 'Rotation (°)');
  Add('backdrop-tip-angle', 'How far the gradient, or the hue, turns; 360 is the whole turn');
  Add('backdrop-param-position', 'Point of the gradient');
  Add('backdrop-tip-position', 'Where the colours arrive, in thousandths of the gradient');
  Add('backdrop-param-color', 'Colour');
  Add('backdrop-tip-color', 'The colour that the fractal takes, the more the denser it is');
  Add('backdrop-mode-contrast', 'Contrast with the background');
  Add('backdrop-tip-mode-contrast', 'Darker and more colourful on a bright background, brighter on a dark one: it is always seen.');
  Add('backdrop-mode-gradient', 'Turn the gradient');
  Add('backdrop-tip-mode-gradient', 'The denser the fractal, the further its colours move along the gradient.');
  Add('backdrop-mode-gradient-to', 'Gradient towards a point');
  Add('backdrop-tip-mode-gradient-to', 'The denser the fractal, the nearer its colours come to that point of the gradient.');
  Add('backdrop-mode-color', 'Towards a colour');
  Add('backdrop-tip-mode-color', 'The denser the fractal, the more it takes the chosen colour.');
  Add('backdrop-mode-hue', 'Turn the hue');
  Add('backdrop-tip-mode-hue', 'The denser the fractal, the more its hue turns; its light stays.');
  Add('backdrop-mode-opposite', 'Opposite of the background');
  Add('backdrop-tip-mode-opposite', 'The hue on the other side of that of the background; if the background is grey, of its own.');
  Add('backdrop-mode-exclude', 'Dig it out');
  Add('backdrop-tip-mode-exclude', 'Where the fractal is dense the background is seen: only its thin parts remain.');
  Add('backdrop-mode-saturate', 'Stronger colours');
  Add('backdrop-tip-mode-saturate', 'The denser the fractal, the stronger its colours.');
  Add('backdrop-mode-gray', 'Greys');
  Add('backdrop-tip-mode-gray', 'The denser the fractal, the more it loses its colours; its light stays.');
  Add('backdrop-tip-mode-overlay', 'The fractal over the background with more contrast. On pure white and black it is seen little.');
  Add('backdrop-tip-mode-multiply', 'The fractal as coloured glass on the background: for bright backgrounds.');
  Add('backdrop-tip-mode-screen', 'The two lights together, without burning: for dark backgrounds.');
  Add('backdrop-tip-mode-add', 'The light of the fractal on top of that of the background: for dark backgrounds.');
  Add('backdrop-tip-mode-difference', 'How far the fractal and the background are from each other: on white it is a negative.');
  Add('backdrop-transparent', 'The background is transparent: these settings wait. Take the tick away, or choose a background colour, to use them.');
  Add('backdrop-param-light', 'Light on the background (%)');
  Add('backdrop-param-light-size', 'Width of the light');
  Add('backdrop-param-shadow', 'Shadow (%)');
  Add('backdrop-param-shadow-size', 'Softness of the shadow');
  Add('backdrop-param-shadow-distance', 'Distance of the shadow');
  Add('backdrop-param-shadow-angle', 'Direction of the shadow (°)');
  Add('backdrop-param-reflection', 'Background on the fractal (%)');
  Add('backdrop-param-blend-strength', 'Strength (%)');
  Add('backdrop-mode', 'Reaction');
  Add('backdrop-mode-normal', 'Normal: it covers');
  Add('backdrop-mode-add', 'Sum of the lights');
  Add('backdrop-mode-screen', 'Screen: lighter');
  Add('backdrop-mode-multiply', 'Multiply: darker');
  Add('backdrop-mode-overlay', 'Overlay: more contrast');
  Add('backdrop-mode-difference', 'Difference');
  Add('backdrop-tip-light', 'The fractal lights up the background around it, with its colours');
  Add('backdrop-tip-light-size', 'How far it arrives, in thousandths of the picture: a preview looks like the final render');
  Add('backdrop-tip-shadow', 'The fractal casts a shadow on the background: it can be seen if the background is not black');
  Add('backdrop-tip-shadow-size', 'Low: a sharp shadow; high: a soft one. In thousandths of the picture');
  Add('backdrop-tip-shadow-distance', 'How far the background is behind the fractal, in thousandths of the picture');
  Add('backdrop-tip-shadow-angle', '0 to the right, 90 down, 180 to the left, 270 up');
  Add('backdrop-tip-reflection', 'The fractal takes the colour of the background, the more the thinner it is');
  Add('backdrop-tip-mode', 'What the background does to the colours of the fractal: the denser it is, the more it reacts');
  Add('backdrop-tip-blend-strength', 'How far the colours can go: 0 is no reaction, over 100 beyond it');
  Add('backdrop-auto-tip', 'Chooses all the values from the light and the colours of the fractal and of its background');
  Add('backdrop-none', 'All off');
  Add('backdrop-none-tip', 'The background stays as it was chosen, and the values are the usual ones again');
  Add('postprocess-backdrop', 'Background...');
  Add('postprocess-backdrop-tip', 'Light, shadow and blend between the fractal and the background');
  Add('noise-preview-info', 'Preview %dx%d, quality %g: the same grain, pixel by pixel, as the final render.');
  Add('noise-final-info', 'Finished render, %dx%d.');
  Add('noise-failed', 'The preview could not be rendered.');
  Add('reaction-title', 'Color reactions');
  Add('reaction-transforms', 'Transforms and their groups');
  Add('reaction-group', 'Group');
  Add('reaction-groups', 'Groups in use, from the highest to the lowest');
  Add('reaction-up', 'Up');
  Add('reaction-down', 'Down');
  Add('reaction-base', 'base');
  Add('reaction-invisible', '(invisible)');
  Add('reaction-mode', 'Reaction with what is below');
  Add('reaction-inside', 'Also with itself');
  Add('reaction-inside-tip', 'The transforms of the group react with each other too, where they cross. It works even if there is only one group.');
  Add('reaction-hint-base', 'The lowest group is the base: the others react with it. Choose another group to set its reaction.');
  Add('reaction-order', 'The order of the groups matters.');
  Add('reaction-noorder', 'With two groups the order does not matter.');
  Add('reaction-mode-original', 'Original');
  Add('reaction-mode-gradient', 'Gradient: rotation');
  Add('reaction-mode-gradient-to', 'Gradient: towards a position');
  Add('reaction-mode-gradient-color', 'Gradient: towards a color');
  Add('reaction-mode-gradient-around', 'Gradient: around a point of the picture');
  Add('reaction-mode-add', 'Additive');
  Add('reaction-mode-screen', 'Screen');
  Add('reaction-mode-difference', 'Difference');
  Add('reaction-mode-opposite', 'Opposite hue');
  Add('reaction-mode-saturate', 'Full saturation');
  Add('reaction-mode-exclude', 'Exclusion');
  Add('reaction-mode-vivid', 'In-between hue, vivid');
  Add('reaction-mode-hue', 'Rotated hue');
  Add('reaction-mode-gray', 'No saturation');
  Add('reaction-mode-top-hue', 'Hue of the group above');
  Add('reaction-mode-top-light', 'Brightness of the group above');
  Add('reaction-mode-top-color', 'Color of the group above');
  Add('reaction-mode-cover', 'Cover');
  Add('reaction-mode-subtract', 'Subtractive');
  Add('reaction-mode-multiply', 'Multiply');
  Add('reaction-mode-intersect', 'Only the intersection');
  Add('reaction-hint-original', 'No reaction: the colors are averaged, as Apophysis has always done.');
  Add('reaction-hint-gradient', 'Where the groups overlap the gradient turns by the chosen angle: 360° is the whole gradient.');
  Add('reaction-hint-gradient-to', 'The gradient moves forward to the chosen position. A color that is already past it goes on to the end, starts again and arrives there.');
  Add('reaction-hint-gradient-color', 'The more the groups cross, the more the intersection becomes the chosen color: few points hint at it, many reach it. Meanwhile the gradient turns.');
  Add('reaction-hint-gradient-around', 'The gradient turns in rings around a point: click on the picture to choose it.');
  Add('reaction-hint-add', 'Adds the colors, like two lights: the intersection glows. Best on dark backgrounds.');
  Add('reaction-hint-screen', 'Lightens like the additive one, but more softly and without burning the colors.');
  Add('reaction-hint-difference', 'Leaves what the two colors do not have in common: new hues, and black where they are the same.');
  Add('reaction-hint-opposite', 'The intersection takes the hue opposite to the mixture of the two, with the same brightness.');
  Add('reaction-hint-saturate', 'The mixture of the two colors, as saturated as possible.');
  Add('reaction-hint-exclude', 'The intersection disappears and the background is seen, as through a hole.');
  Add('reaction-hint-vivid', 'The hue halfway between the two, without the gray of the average.');
  Add('reaction-hint-hue', 'The hue halfway between the two, turned by the chosen angle.');
  Add('reaction-hint-gray', 'The intersection becomes gray, with the same brightness.');
  Add('reaction-hint-top-hue', 'The hue of the group above, with the saturation and the brightness of what is below.');
  Add('reaction-hint-top-light', 'The brightness of the group above, on the color of what is below.');
  Add('reaction-hint-top-color', 'Hue and saturation of the group above, with the brightness of what is below.');
  Add('reaction-hint-cover', 'The group above hides what is below, as if it were opaque.');
  Add('reaction-hint-subtract', 'Takes the color of the group above away from what is below.');
  Add('reaction-hint-multiply', 'Darkens, like two inks one on the other. Best on light backgrounds.');
  Add('reaction-hint-intersect', 'Only the intersection is seen: the rest disappears.');
  Add('reaction-param-strength', 'Strength');
  Add('reaction-param-speed', 'Intersection speed');
  Add('reaction-param-angle', 'Angle');
  Add('reaction-param-position', 'Position in the gradient');
  Add('reaction-param-color', 'Color');
  Add('reaction-param-x', 'Point, horizontal');
  Add('reaction-param-y', 'Point, vertical');
  Add('reaction-param-radius', 'Radius');
  Add('reaction-tip-strength', 'How much of the reaction is seen: 0 leaves the original color.');
  Add('reaction-tip-speed', 'The more points cross, the more they react: the speed says how soon. Low: the full effect only where many cross, with soft edges. Very high: it is full at once, as soon as the groups touch.');
  Add('reaction-tip-angle', 'How far the colors turn: 360° is a whole turn, negative values go the other way.');
  Add('reaction-tip-position', 'Where the colors arrive, from 0 to 1 as for the transform color. You can also click on the gradient.');
  Add('reaction-tip-color', 'The color that the intersection becomes.');
  Add('reaction-tip-x', 'Position from the left, as a percentage of the width.');
  Add('reaction-tip-y', 'Position from the top, as a percentage of the height.');
  Add('reaction-tip-radius', 'Where the rotation ends, as a percentage of half the shorter side.');
  Add('reaction-reset-tip', 'Default values for this reaction. The others do not change.');
  Add('reaction-onegroup', 'All the visible transforms are in the same group: give another group to some of them, or let the group react also with itself.');
  Add('reaction-preview-info', 'Preview %dx%d. The points do not move: only the colors change where the groups overlap.');
  Add('common-trace-creating-detailed', 'Creating image with quality: %f...');
  Add('common-trace-rendering-oneslice', 'Rendering...');
  Add('common-trace-rendering-multipleslices', 'Rendering slice %d of %d...');
  Add('common-trace-allocating', 'Allocating %n Mb of memory...');
  Add('common-trace-notenoughmemory', 'ERROR: Not enough memory for this render!');
  Add('common-trace-slices', 'Not enough free memory for all of it (%d MB): the picture is calculated in %d parts, which takes longer');
  Add('common-trace-ondisk', 'The counters are kept on the disk for the post-processing: %d MB');
  Add('common-trace-nodisk', 'Not enough room on the disk: %d MB are needed in %s');
  Add('common-trace-noretouch', 'The post-processing is not possible without that room');
  Add('common-trace-saving-partial', 'Saving the half-done render in %s...');
  Add('common-trace-saving-raw', 'Saving the RAW in %s');
  Add('partial-notone', '%s is not a half-done render of Apophysis MS');
  Add('partial-damaged', '%s is damaged or incomplete');
  Add('partial-other', 'The half-done render does not match its flame, or comes from another version');
  Add('common-statistics-title-oneslice', 'Render Statistics:');
  Add('common-statistics-title-multipleslices', 'Render Statistics for the last slice:');
  Add('common-statistics-maxpossiblebits', 'Max possible bits: %2.3f');
  Add('common-statistics-maxred', 'Max Red:   %2.3f bits');
  Add('common-statistics-maxgreen', 'Max Green: %2.3f bits');
  Add('common-statistics-maxblue', 'Max Blue:  %2.3f bits');
  Add('common-statistics-maxcounter', 'Max Count: %2.3f bits');
  Add('common-statistics-pointhitratio', 'Point hit ratio: %2.2f%%');
  Add('common-statistics-averagespeed', 'Average speed: %n iterations per second');
  Add('common-statistics-purerenderingtime', 'Pure rendering time:');
  Add('common-seconds', 'second(s)');
  Add('common-minutes', 'minute(s)');
  Add('common-hours', 'hour(s)');
  Add('common-days', 'day(s)');
  Add('common-filter-flamefiles', 'Apophysis Flame Library (*.flame;*.xml)');
  Add('common-filter-gradientfiles', 'Gradient files (*.gradient;*.ugr)');
  Add('common-filter-fractintfiles', 'Fractint maps (*.map)');
  Add('common-filter-allimages', 'All images (*.png;*.webp;*.jpg;*.jpeg;*.bmp;*.dib)');
  Add('common-filter-bitmap', 'Windows Bitmap (*.bmp;*.dib)');
  Add('common-filter-jpeg', 'JPEG (*.jpg;*.jpeg)');
  Add('common-filter-png', 'Portable Network Graphics (*.png)');
  Add('common-filter-webp', 'WebP (*.webp)');
  Add('common-filter-allfiles', 'All files (*.*)');
  Add('splash-loadingui', 'Loading user interface...');
  Add('splash-loadingsettings', 'Loading settings...');
  Add('splash-loadingplugins', 'Loading plugins...');
  Add('splash-initrenderer', 'Initializing renderer...');
  Add('splash-initcolormap', 'Initializing gradients...');
  Add('splash-initbatch', 'Creating random batch...');
  Add('adjustment-title', 'Adjustment');
  Add('adjustment-common-depthblur', 'Depth Blur');
  Add('adjustment-common-pitch', 'Pitch');
  Add('adjustment-common-yaw', 'Yaw');
  Add('adjustment-common-height', 'Height');
  Add('adjustment-common-perspective', 'Perspective');
  Add('adjustment-common-scale', 'Scale');
  Add('adjustment-tab-camera-title', 'Camera');
  Add('adjustment-tab-camera-zoom', 'Zoom');
  Add('adjustment-tab-camera-xpos', 'X-Position');
  Add('adjustment-tab-camera-ypos', 'Y-Position');
  Add('adjustment-tab-camera-rotation', 'Rotation');
  Add('adjustment-tab-rendering-title', 'Rendering');
  Add('adjustment-tab-rendering-istransparent', 'Transparent');
  Add('adjustment-tab-rendering-invertluminance', 'Invert luminance');
  Add('adjustment-tab-gradient-title', 'Gradient');
  Add('adjustment-tab-gradient-moderotate', 'Rotate');
  Add('adjustment-tab-gradient-modehue', 'Hue');
  Add('adjustment-tab-gradient-modesaturation', 'Saturation');
  Add('adjustment-tab-gradient-modebrightness', 'Brightness');
  Add('adjustment-tab-gradient-modecontrast', 'Contrast');
  Add('adjustment-tab-gradient-modeblur', 'Blur');
  Add('adjustment-tab-gradient-modefrequency', 'Frequency');
  Add('adjustment-tab-gradient-preset', 'Preset');
  Add('adjustment-tab-gradient-reset', 'Reset');
  Add('adjustment-tab-gradient-modehint', 'Click for menu');
  Add('adjustment-tab-gradient-presethint', 'Click to choose random preset');
  Add('adjustment-tab-reactions-title', 'Adjust colors');
  Add('adjustment-tab-reactions-transform', 'Transform');
  Add('adjustment-tab-reactions-mode', 'Group reaction');
  Add('adjustment-tab-reactions-window', 'With preview...');
  Add('adjustment-tab-size-title', 'Image size');
  Add('adjustment-tab-size-preset', 'Empty preset');
  Add('adjustment-tab-size-resizemain', 'Resize main window');
  Add('adjustment-tab-curves-title', 'Curves');
  Add('adjustment-tab-curves-reset', 'Reset');
  Add('adjustment-tab-curves-selected', 'Selected curve:');
  Add('adjustment-tab-curves-overall', 'Overall');
  Add('adjustment-tab-curves-red', 'Red');
  Add('adjustment-tab-curves-green', 'Green');
  Add('adjustment-tab-curves-blue', 'Blue');
  Add('adjustment-popup-quality-instantpreview', 'Instant preview');
  Add('adjustment-popup-gradient-randomize', 'Randomize');
  Add('adjustment-popup-gradient-invert', 'Invert');
  Add('adjustment-popup-gradient-reverse', 'Reverse');
  Add('adjustment-popup-gradient-smooth', 'Smooth Palette...');
  Add('adjustment-popup-gradient-browser', 'Gradient Browser...');
  Add('adjustment-popup-gradient-saveasugr', 'Save Gradient...');
  Add('adjustment-popup-gradient-saveasmap', 'Save as Map File...');
  Add('adjustment-popup-gradient-saveasdefault', 'Save as default');
  Add('editor-title', 'Editor');
  Add('editor-common-transform', 'Transform:');
  Add('editor-common-name', 'Name:');
  Add('editor-common-weight', 'Weight:');
  Add('editor-common-finalxformlistitem', 'Final');
  Add('editor-tab-variations-title', 'Variations');
  Add('editor-tab-variations-name', 'Name');
  Add('editor-tab-variations-value', 'Value');
  Add('editor-tab-variations-sortbyname', 'Now each group has first the original variations (white), then the added ones (light blue), then the plugins (yellow), then those of old versions (pink). Click: in alphabetical order');
  Add('editor-tab-variations-sortbykind', 'Now each group is in alphabetical order. Click: first the original variations (white), then the added ones (light blue), then the plugins (yellow), then those of old versions (pink)');
  Add('editor-tab-variations-togglehideunused', 'Hide unused variations');
  Add('editor-tab-variables-title', 'Variables');
  Add('editor-tab-variables-name', 'Name');
  Add('editor-tab-variables-value', 'Value');
  Add('editor-tab-variables-toggleshowall', 'Show all variables');
  Add('editor-tab-variables-random', 'Random');
  Add('editor-tab-variables-randomtip', 'Gives the parameters of %s random values which suit its formula');
  Add('editor-tab-variables-norandomtip', '%s does not say which random values suit it');
  Add('picture-notfound', 'The image is not there: %s');
  Add('picture-toobig', 'The image is too large: at most %d million pixels and %d MB');
  Add('picture-format', 'The program cannot read this file: the images can be PNG, JPEG, WebP, SVG, GIF, BMP or TIFF');
  Add('picture-damaged', 'The image is damaged, or cannot be read');
  Add('picture-nolibrary', 'To read %s images the program needs the library %s next to it');
  Add('editor-pre-dc-image-open', 'Image...');
  Add('editor-pre-dc-image-opentip', 'Chooses the image to put in the fractal');
  Add('editor-pre-dc-image-none', 'none: click to choose');
  Add('editor-pre-dc-image-missing', '%s (missing)');
  Add('editor-pre-dc-image-filter', 'Images');
  Add('editor-pre-dc-image-file-tip', 'The image: PNG, JPEG, WebP, SVG, GIF, BMP or TIFF. Click to choose it, Del to remove it');
  Add('editor-pre-dc-image-save-tip', 'Where the image is kept when the flame is saved. With a relative path it is copied into the folder "images" next to the flame, unless it is already in that folder');
  Add('editor-pre-dc-image-save-0', 'inside the flame (base64)');
  Add('editor-pre-dc-image-save-1', 'relative path');
  Add('editor-pre-dc-image-save-2', 'absolute path');
  Add('editor-pre-dc-image-mode-tip', 'Insert: the points are those of the image, which follows the triangle. Paint: the points of the flame take the colour the image has there, and where it is transparent there are none');
  Add('editor-pre-dc-image-mode-0', 'insert the image');
  Add('editor-pre-dc-image-mode-1', 'paint the flame');
  Add('editor-pre-dc-image-colors-tip', 'Whether the colours are those of the image, or its brightness is a position in the gradient');
  Add('editor-pre-dc-image-colors-0', 'of the image');
  Add('editor-pre-dc-image-colors-1', 'of the gradient');
  Add('editor-pre-dc-image-x-tip', 'Moves the image sideways in the triangle');
  Add('editor-pre-dc-image-y-tip', 'Moves the image up or down in the triangle');
  Add('editor-pre-dc-image-angle-tip', 'Turns the image, in degrees');
  Add('editor-pre-dc-image-resolution-tip', 'Only for SVG: the longest side in pixels, from 16 to 8192');
  Add('editor-tab-chaos-title', 'Xaos');
  Add('editor-tab-chaos-from', 'From');
  Add('editor-tab-chaos-to', 'To');
  Add('editor-tab-chaos-transforms', 'Between transforms');
  Add('editor-tab-chaos-groups', 'Between groups');
  Add('editor-tab-chaos-groupstip', 'Between groups: the weight holds for all the transforms of the group of the selected one, and multiplies the one between the single transforms. The group is chosen in the Colors tab.');
  Add('editor-tab-triangle-title', 'Triangle');
  Add('editor-tab-triangle-pivot', 'Pivot');
  Add('editor-tab-triangle-modelocal', 'Local');
  Add('editor-tab-triangle-modeworld', 'World');
  Add('editor-tab-triangle-resetpivot', 'Reset pivot point');
  Add('editor-tab-triangle-pickpivot', 'Pick pivot point');
  Add('editor-tab-triangle-rotateleft', 'Rotate triangle counter-clockwise');
  Add('editor-tab-triangle-rotateright', 'Rotate triangle clockwise');
  Add('editor-tab-triangle-moveup', 'Move triangle up');
  Add('editor-tab-triangle-movedown', 'Move triangle down');
  Add('editor-tab-triangle-moveleft', 'Move triangle left');
  Add('editor-tab-triangle-moveright', 'Move triangle right');
  Add('editor-tab-triangle-scaledown', 'Scale triangle down');
  Add('editor-tab-triangle-scaleup', 'Scale triangle up');
  Add('editor-tab-triangle-autoweight', 'Auto-balance weights');
  Add('editor-tab-transform-title', 'Transform');
  Add('editor-tab-transform-reset', 'Reset transform');
  Add('editor-tab-transform-resethint', 'Reset all vectors to default position');
  Add('editor-tab-transform-rectangular', 'Rectangular');
  Add('editor-tab-transform-rectangularhint', 'Show vectors in rectangular (cartesian) coordinates');
  Add('editor-tab-transform-polar', 'Polar (deg)');
  Add('editor-tab-transform-polarhint', 'Show vector in polar coordinates');
  Add('editor-tab-transform-resetpost', 'Reset post transform');
  Add('editor-tab-transform-resetposthint', 'Reset all post-transform vectors to default position');
  Add('editor-tab-transform-autozscale', 'Auto-calculate pre_zscale');
  Add('editor-tab-transform-resetxhint', 'Reset vector X');
  Add('editor-tab-transform-resetyhint', 'Reset vector Y');
  Add('editor-tab-transform-resetohint', 'Reset vector O');
  Add('editor-tab-color-title', 'Colors');
  Add('editor-tab-color-transformcolor', 'Transform color');
  Add('editor-tab-color-colorspeed', 'Color speed');
  Add('editor-tab-color-opacity', 'Opacity');
  Add('editor-tab-color-directcolor', 'Direct color');
  Add('editor-tab-color-reactions', 'Reactions...');
  Add('editor-tab-color-grouptip', 'Transforms of different groups react where they overlap: see the color reactions.');
  Add('editor-tab-color-of', 'Change:');
  Add('editor-tab-color-of-transform', 'this transform');
  Add('editor-tab-color-of-group', 'the whole group');
  Add('editor-tab-color-oftip', 'With the whole group, colour, speed, opacity and direct colour are given to all its transforms. An empty box: they have different values.');
  Add('editor-tab-color-ofgroup', 'Colors of group %s: %d transforms');
  Add('editor-tab-color-fromtip', 'Where the colours of the group begin in the gradient');
  Add('editor-tab-color-totip', 'Where they end: the transforms are spread between the two. The same number gives them all one colour.');
  Add('editor-tab-color-togglesolo', 'Solo');
  Add('editor-tab-color-togglesoloformat', 'Solo transform #%d');
  Add('editor-tab-color-varpreview', 'Variation preview');
  Add('editor-tab-color-previewrange', 'Range');
  Add('editor-tab-color-previewdepth', 'Depth');
  Add('editor-tab-color-previewdensity', 'Density');
  Add('editor-toolbar-newflame', 'New flame');
  Add('editor-toolbar-newtransform', 'New transform');
  Add('editor-toolbar-addlinkedtransform', 'Add linked transform');
  Add('editor-toolbar-duplicatetransform', 'Duplicate transform');
  Add('editor-toolbar-removetransform', 'Remove transform');
  Add('editor-toolbar-modeselect', 'Selection mode');
  Add('editor-toolbar-modemove', 'Movement mode');
  Add('editor-toolbar-moderotate', 'Rotation mode');
  Add('editor-toolbar-modescale', 'Scale mode');
  Add('editor-toolbar-toggleworldpivot', 'Toggle world pivot');
  Add('editor-toolbar-rotate90ccw', 'Rotate 90° counter-clockwise');
  Add('editor-toolbar-rotate90cw', 'Rotate 90° clockwise');
  Add('editor-toolbar-fliph', 'Flip horizontal');
  Add('editor-toolbar-flipv', 'Flip vertical');
  Add('editor-toolbar-togglevarpreview', 'Show variation preview');
  Add('editor-toolbar-toggleposttransform', 'Enable/edit post-transform');
  Add('editor-toolbar-togglefinaltransform', 'Enable final transform');
  Add('editor-popup-panel-autozoom', 'Zoom automatically');
  Add('editor-popup-panel-toggleextendededit', 'Toggle extended edit mode');
  Add('editor-popup-panel-locktransformaxes', 'Lock transform axes');
  Add('editor-popup-panel-allfliph', 'Flip all horizontally');
  Add('editor-popup-panel-allflipv', 'Flip all vertically');
  Add('editor-popup-quality-autoreset', 'Auto-reset location');
  Add('editor-popup-transform-resetposition', 'Reset position');
  Add('editor-popup-transform-resetrotation', 'Reset rotation');
  Add('editor-popup-transform-resetscale', 'Reset scale');
  Add('editor-popup-transform-copycoords', 'Copy triangle coordinates');
  Add('editor-popup-transform-pastecoords', 'Paste triangle coordinates');
  Add('editor-popup-transform-resetentiretriangle', 'Reset triangle');
  Add('editor-popup-chaos-rebuildlinks', 'Rebuild links');
  Add('editor-popup-chaos-clearall', 'Clear all');
  Add('editor-popup-chaos-setall', 'Set all');
  Add('editor-status-zoomformat', 'Zoom: %f');
  Add('editor-status-xformat', 'X: %f');
  Add('editor-status-yformat', 'Y: %f');
  Add('editor-status-rotateformat', 'Rotate: %3.2f°  Inner angle: %3.2f°');
  Add('editor-status-rotateformat2', 'Rotate: %3.2f°  Local axis: %3.2f°');
  Add('editor-status-rotateformat3', 'Rotate: %3.2f°');
  Add('editor-status-scaleformat', 'Distance: %3.3f  Scale: %3.2f%%');
  Add('editor-status-scaleformat2', 'Scale: %3.2f%%');
  Add('editor-status-moveformat', 'Move: %3.3f ; %3.3f');
  Add('editor-status-moveformat2', 'Move: %3.3f ; %3.3f');
  Add('editor-status-transformformat', 'Transform #%d');
  Add('editor-status-selecton', 'Select ON');
  Add('editor-status-selectoff', 'Select OFF');
  Add('export-paramoptions-title', 'Parameter options');
  Add('export-paramoptions-bufferdepth', 'Buffer depth');
  Add('export-paramoptions-strips', 'Strips');
  Add('export-paramoptions-estimatorradius', 'DE radius');
  Add('export-paramoptions-estimatorcurve', 'DE curve');
  Add('export-paramoptions-estimatormin', 'DE minimum');
  Add('export-paramoptions-dorender', 'Render');
  Add('export-paramoptions-warningtitle', 'WARNING');
  Add('export-paramoptions-warningtext', 'Fractals created with this version of Apophysis are not supported by flam3! To render 2D-only fractals, download the latest version of flam3 from http://www.flam3.com');
  Add('fullscreen-popup-rendermore', 'Render more');
  Add('fullscreen-popup-stoprender', 'Stop render');
  Add('gradientbrowser-title', 'Gradient Browser');
  Add('postprocess-title', 'Post-process render');
  Add('postprocess-name-tip', 'Drag to change the value, double-click to put it back. The box takes numbers beyond the end of the slider.');
  Add('postprocess-save', 'Save');
  Add('render-title', 'Render flame');
  Add('render-common-gotofolder', 'Open target folder...');
  Add('render-tab-settings-title', 'Settings');
  Add('render-tab-output-title', 'Output');
  Add('render-format-title', 'Format');
  Add('render-format-compression', 'Compression: %d%% (quality %d)');
  Add('render-format-lossless', 'Lossless');
  Add('render-format-losslessinfo', 'Compressed without any loss');
  Add('render-format-uncompressed', 'Not compressed: very large file');
  Add('render-format-nolibrary', 'WebP needs the library %s, which was not found');
  Add('render-format-toolarge', 'WebP images cannot have sides longer than %d pixels: choose another format');
  Add('render-resourceusage-title', 'Resource usage');
  Add('render-resourceusage-infotext', 'The render process will use %u MB of %u MB available physical memory');
  Add('render-resourceusage-infotext2', 'Apophysis will try to use %u processor cores (%u available) - change this in the options');
  Add('render-resourceusage-fine', 'Fine textures');
  Add('render-resourceusage-fine-tip', 'Calculates many points together: the same picture in much less time, for the fine textures which need very high densities. It depends on the variations; the plugins keep their speed.');
  Add('render-resourceusage-maxcpu', 'CPU: at most %d %%');
  Add('render-resourceusage-limit', 'Memory limit');
  Add('render-resourceusage-nolimit', 'Automatic');
  Add('render-resourceusage-bufferdepth', 'Buffer depth');
  Add('render-output-saveparams', 'Save parameters');
  Add('render-output-title', 'Image and files');
  Add('render-output-transparent', 'Transparent background');
  Add('render-output-transparent-tip', 'PNG and WebP only. If it is off, the image has the background color of the flame');
  Add('render-completion-title', 'Completion options');
  Add('render-completion-postprocess', 'Post-process after rendering');
  Add('render-completion-shutdown', 'Shut down after rendering');
  Add('render-completion-saveincomplete', 'Save incomplete renders');
  Add('render-status-rendererror-log', 'Rendering failed!');
  Add('render-status-rendererror-message', 'Error while rendering!');
  Add('render-status-saveerror-log', 'Error saving image!');
  Add('render-status-saveerror-message1', 'An error occured while saving the image:');
  Add('render-status-saveerror-message2', 'Check your free disk space and try again.');
  Add('render-status-totaltime', 'Total time:');
  Add('render-status-renderterminated', 'Rendering terminated!');
  Add('render-status-renderhibernated', 'Rendering paused and progress saved!');
  Add('render-resourceusage-slices', 'This render needs %u MB and %u MB can be used: it will be calculated in %d parts, which takes longer');
  Add('render-half-save', 'Finish later');
  Add('render-half-save-tip', 'Stops the render and saves what was calculated beside the image: it can be completed at any time, even after a restart');
  Add('render-half-open', 'Open a RAW...');
  Add('render-half-open-tip', 'Retouches a finished render without calculating it again, or completes one that was left half done');
  Add('render-half-filter', 'RAW renders');
  Add('render-half-saved', 'Saved in %s: open it with "Open a RAW..." to complete it');
  Add('render-half-resumed', 'Resumed from %s: %d%% was done');
  Add('render-raw-save', 'Save the RAW');
  Add('render-raw-save-tip', 'Saves the points in the file given here, compressed without losses: opening that file the image can be retouched without rendering it again');
  Add('render-raw-browse', 'Choose where to save the RAW');
  Add('render-raw-saved', 'RAW saved in %s (%d KB)');
  Add('render-raw-savedpart', 'Incomplete RAW saved in %s (%d KB): it can be completed later');
  Add('render-raw-notsaved', 'The RAW was not saved');
  Add('render-raw-ask', 'This RAW is at %d%%. Do you want to complete the render, or to retouch it as it is, with more noise?');
  Add('render-raw-complete', 'Complete it');
  Add('render-raw-asitis', 'Retouch as it is');
  Add('render-late', 'Too late: the image is already being made');
  Add('render-status-elapsed', 'Elapsed');
  Add('render-status-remaining', 'Remaining');
  Add('render-status-slicestatus', 'Slice %d of %d');
  Add('render-status-nofilename', 'Please enter a file name.');
  Add('render-status-fileexists-message1', '"%s" already exists');
  Add('render-status-fileexists-message2', 'Do you want to replace it?');
  Add('render-status-pathdoesnotexist', 'The directory does not exist.');
  Add('render-status-invaliddensity', 'Invalid Sample Density value');
  Add('render-status-invalidfilterradius', 'Invalid Filter Radius value');
  Add('render-status-invalidoversample', 'Invalid Oversample value');
  Add('render-status-invalidwidth', 'Invalid image width');
  Add('render-status-invalidheight', 'Invalid image height');
  Add('render-status-shuttingdownrender', 'Shutting down previous render...');
  Add('render-status-log-title', 'Rendering "%s"');
  Add('render-status-log-size', 'Size: %dx%d');
  Add('render-status-log-filesize', 'File %s: %d KB, %.1f%% smaller than the uncompressed picture');
  Add('render-status-log-quality', 'Quality: %g');
  Add('render-status-log-oversampling', 'Oversample: %d, Filter: %g');
  Add('render-status-log-bufferdepth', 'Buffer depth: %s');
  Add('render-status-log-memorylimit', 'Memory limit: %d MB');
  Add('render-status-log-largepng-message1', '*** WARNING *** You have selected PNG format and an image size which exceeds 20 megapixels');
  Add('render-status-log-largepng-message2', 'PNG format with extreme high-resolution images is not recommended!');
  Add('render-status-log-largepng-message3', 'To avoid slowdown (and possible memory problems) use BMP file format instead.');
  Add('render-status-confirmstop', 'Do you want to stop the current render?');
  Add('messages-title', 'Messages');
  Add('messages-openautomatically', 'Automatically open this window');
  Add('mutation-title', 'Mutation');
  Add('mutation-directions', 'Directions');
  Add('mutation-speed', 'Speed');
  Add('mutation-trend', 'Trend');
  Add('mutation-keepnumberoftransforms', 'Keep transform count');
  Add('mutation-randomtrend', 'Random');
  Add('mutation-maintainsymmetry', 'Maintain symmetry');
  Add('mutation-previous', 'Previous');
  Add('options-title', 'Settings ');
  Add('options-restartnotice', 'You must restart Apophysis MS to make your changes have effect');
  Add('options-tab-general-title', 'General ');
  Add('options-tab-general-language', 'Language file');
  Add('options-tab-general-multithreading', 'Render threads');
  Add('options-tab-general-threads-all', 'All (%d)');
  Add('options-tab-general-threads-tip', 'Threads of the final render. With all of them it is as fast as possible');
  Add('options-tab-general-previewthreads', 'Preview threads');
  Add('options-tab-general-previewthreads-tip', 'Threads of the previews: main window, editor, adjustment, mutations, thumbnails, noise and reactions');
  Add('options-tab-general-maxcpu', 'Greatest CPU use (%)');
  Add('options-tab-general-maxcpu-tip', 'Share of all the processors together that renders and previews may use: with less the computer stays free and cooler, and the render takes longer. It also works on the render that is going on.');
  Add('options-tab-general-bufferdepth', 'Buffer depth ');
  Add('options-tab-general-jpegquality', 'JPEG quality ');
  Add('options-tab-general-pngtransparency', 'Transparent back.');
  Add('options-tab-general-showextendedstatistics', 'Show extended render statistics ');
  Add('options-tab-general-confirmdelete', 'Confirm delete ');
  Add('options-tab-general-confirmexit', 'Confirm exit ');
  Add('options-tab-general-confirmrenderstop', 'Confirm stop rendering ');
  Add('options-tab-general-oldgradientformat', 'Use old gradient format ');
  Add('options-tab-general-alwaysblankflame', 'Disable templates ');
  Add('options-tab-general-enablemissingpluginswarning', 'Warn on missing plugins ');
  Add('options-tab-general-enablethumbnailembedding', 'Enable thumbnail embedding ');
  Add('options-tab-general-rotatemode', 'Rotate mode ');
  Add('options-tab-general-rotateimage', 'Rotate image ');
  Add('options-tab-general-rotateframe', 'Rotate frame ');
  Add('options-tab-general-zoommode', 'Zoom mode ');
  Add('options-tab-general-preservequality', 'Preserve quality ');
  Add('options-tab-general-preservespeed', 'Preserve speed ');
  Add('options-tab-general-guides', 'Guidelines ');
  Add('options-tab-general-enableguides', 'Enable guides ');
  Add('options-tab-general-guidecentercolor', 'Center ');
  Add('options-tab-general-guidethirdscolor', 'Thirds ');
  Add('options-tab-general-guidegoldenratiocolor', 'Golden ratio ');
  Add('options-tab-general-singleprecision', 'Use single-precision buffers ');
  Add('options-tab-general-pluginpath', 'Plugin folder ');
  Add('options-tab-editor-title', 'Editor ');
  Add('options-tab-editor-editorgraph', 'Graph ');
  Add('options-tab-editor-editordefaults', 'Defaults ');
  Add('options-tab-editor-referencetriangle', 'Reference triangle ');
  Add('options-tab-editor-usetransformcolor', 'Use transform color ');
  Add('options-tab-editor-helperlines', 'Show helper lines ');
  Add('options-tab-editor-alwaysshowbothtransformtypes', 'Always show both transform types ');
  Add('options-tab-editor-backgroundcolor', 'Background ');
  Add('options-tab-editor-gridcolors', 'Grid ');
  Add('options-tab-editor-referencecolor', 'Reference ');
  Add('options-tab-editor-helpercolors', 'Helpers ');
  Add('options-tab-editor-extendededit', 'Extended edit mode ');
  Add('options-tab-editor-locktransformaxes', 'Lock transform axes ');
  Add('options-tab-editor-rebuildxaoslinks', 'Rebuild links ');
  Add('options-tab-editor-normalreference', 'Normal ');
  Add('options-tab-editor-proportionalreference', 'Proportional ');
  Add('options-tab-editor-wanderingreference', 'Wandering (old style) ');
  Add('options-tab-editor-enablepreview', 'Enable editor preview');
  Add('options-tab-editor-previewtransparency', 'Transparency');
  Add('options-tab-display-title', 'Display ');
  Add('options-tab-display-rendering', 'Rendering ');
  Add('options-tab-display-previewdensity', 'Preview density ');
  Add('options-tab-display-mainpreview', 'Main window preview ');
  Add('options-tab-display-extendpreviewbuffer', 'Extend preview buffer ');
  Add('options-tab-display-extenspreviewbufferlabel', 'Buffer extension ');
  Add('options-tab-display-showtransparency', 'Show transparency ');
  Add('options-tab-display-usesmallthumbs', 'Use small thumbnails (like Apophysis 2.09) ');
  Add('options-tab-random-title', 'Random ');
  Add('options-tab-random-numberoftransforms', 'Number of transforms ');
  Add('options-tab-random-mutationtransforms', 'Mutation transforms ');
  Add('options-tab-random-randombatch', 'Random batch ');
  Add('options-tab-random-forcedsymmetry', 'Forced symmetry ');
  Add('options-tab-random-batchsize', 'Batch size ');
  Add('options-tab-random-titleprefix', 'Title prefix ');
  Add('options-tab-random-keepbackground', 'Keep background color ');
  Add('options-tab-random-symtype', 'Type ');
  Add('options-tab-random-symorder', 'Order ');
  Add('options-tab-random-symlimit', 'Limit ');
  Add('options-tab-random-type-none', 'None ');
  Add('options-tab-random-type-bilateral', 'Bilateral ');
  Add('options-tab-random-type-rotational', 'Rotational ');
  Add('options-tab-random-type-dihedral', 'Dihedral ');
  Add('options-tab-random-onrandom', 'On random flame use... ');
  Add('options-tab-random-userandom', 'Random preset ');
  Add('options-tab-random-usedefault', 'Default gradient ');
  Add('options-tab-random-usecurrent', 'Current gradient ');
  Add('options-tab-random-randomcalculated', 'Random gradient ');
  Add('options-tab-random-randomfromfile', 'Random from file ');
  Add('options-tab-random-filetouse', 'Random file to use ');
  Add('options-tab-variations-title', 'Variations ');
  Add('options-tab-variations-setall', 'Set all ');
  Add('options-tab-variations-clearall', 'Clear all ');
  Add('options-tab-gradient-title', 'Gradient ');
  Add('options-tab-gradient-numberofnodes', 'Number of nodes ');
  Add('options-tab-gradient-smoothpalette', 'Smooth palette ');
  Add('options-tab-gradient-huebetween', 'Hue range ');
  Add('options-tab-gradient-satbetween', 'Saturation range ');
  Add('options-tab-gradient-lumbetween', 'Luminance range ');
  Add('options-tab-gradient-numtries', 'Number of tries ');
  Add('options-tab-gradient-trylength', 'Try length ');
  Add('options-tab-environment-title', 'Environment');
  Add('options-tab-environment-defaultparams', 'Default parameters ');
  Add('options-tab-environment-smoothpalette', 'Smooth palette ');
  Add('options-tab-environment-exportrenderer', 'Export renderer ');
  Add('options-tab-environment-helpfile', 'Help file ');
  Add('options-tab-environment-rememberlastopen', 'Remember last open parameters ');
  Add('options-tab-environment-autosave', 'Enable autosave ');
  Add('options-tab-environment-savefrequency', 'Save frequency ');
  Add('save-name', 'Name');
  Add('save-oldformat', 'Use old format');
  Add('save-newformat', 'Use new format');
  Add('save-type-parameters', 'Save Parameters');
  Add('save-type-allparameters', 'Save All Parameters');
  Add('save-type-gradient', 'Save Gradient');
  Add('save-status-notitle', 'No item name given.');
  Add('save-status-invalidfilename', 'Invalid file name.');
  Add('save-status-alreadyexists', '"%s" in "%s" already exists. Do you want to replace it?');
  Add('save-status-alreadyexists2', '"%s" already exists. Do you want to replace it?');
  Add('savepreset-title', 'Save preset');
  Add('savepreset-name', 'Name');
  Add('savepreset-notitle', 'No preset name given.');
  Add('template-title', 'Templates');
  Add('main-common-title-lite', 'Lite Version');
  Add('main-common-title-t500', 'High-Memory Version');
  Add('main-common-randombatch', 'Random Batch');
  Add('main-menu-file-title', 'File');
  Add('main-menu-file-new', 'New');
  Add('main-menu-file-open', 'Open...');
  Add('main-menu-file-restoreautosave', 'Restore last autosave');
  Add('main-menu-file-saveparams', 'Save parameters...');
  Add('main-menu-file-saveallparams', 'Save all parameters...');
  Add('main-menu-file-smoothpalette', 'Smooth palette...');
  Add('main-menu-file-gradientbrowser', 'Gradient browser...');
  Add('main-menu-file-exportflame', 'Export to flam3...');
  Add('main-menu-file-importgimp', 'Import GIMP parameters...');
  Add('main-menu-file-submitsheep', 'Submit sheep');
  Add('main-menu-file-randombatch', 'Random batch');
  Add('main-menu-file-exit', 'Exit');
  Add('main-menu-edit-title', 'Edit');
  Add('main-menu-edit-saveundo', 'Save undo stack...');
  Add('main-menu-view-title', 'View');
  Add('main-menu-view-fullscreen', 'Full screen');
  Add('main-menu-view-editor', 'Editor');
  Add('main-menu-view-adjustment', 'Adjustment');
  Add('main-menu-view-gradient', 'Gradient');
  Add('main-menu-view-mutation', 'Mutation');
  Add('main-menu-view-imagesize', 'Image size');
  Add('main-menu-view-messages', 'Messages');
  Add('main-menu-view-curves', 'Curves');
  Add('main-menu-view-reactions', 'Color reactions...');
  Add('main-menu-flame-title', 'Flame');
  Add('main-menu-flame-reset', 'Reset location');
  Add('main-menu-flame-randomize', 'Randomize');
  Add('main-menu-flame-randomweights', 'Randomize weights');
  Add('main-menu-flame-equalweights', 'Equalize weights');
  Add('main-menu-flame-computeweights', 'Normalize weights');
  Add('main-menu-flame-calculatecolors', 'Calculate colors');
  Add('main-menu-flame-randomizecolors', 'Randomize colors');
  Add('main-menu-flame-rendertodisk', 'Render flame...');
  Add('main-menu-flame-renderallflames', 'Render all flames...');
  Add('main-menu-flame-resumeunfinished', 'Resume unfinished render process...');
  Add('main-menu-flame-generatereport', 'Summarize flame...');
  Add('main-menu-variation-title', 'Variation');
  Add('main-menu-variation-random', 'Random');
  Add('variation-group-linear', 'Linear and affine');
  Add('variation-group-polar', 'Polar maps and spirals');
  Add('variation-group-complex', 'Inversions and complex functions');
  Add('variation-group-julia', 'Roots and Julia sets');
  Add('variation-group-waves', 'Waves and trigonometric functions');
  Add('variation-group-grids', 'Grids, tiles and stripes');
  Add('variation-group-shapes', 'Circles, polygons and crops');
  Add('variation-group-blurs', 'Blurs and randomness');
  Add('variation-group-depth', 'Three dimensions');
  Add('variation-group-colour', 'Direct colour');
  Add('variation-group-others', 'Others');
  Add('main-menu-options-title', 'Tools');
  Add('main-menu-options-togglemaintoolbar', 'Show toolbar');
  Add('main-menu-options-togglestatusbar', 'Show status bar');
  Add('main-menu-options-togglefilelist', 'Show parameter list');
  Add('main-menu-options-resetfilelistwidth', 'Reset layout');
  Add('main-menu-options-showoptions', 'Settings...');
  Add('main-menu-help-title', '?');
  Add('main-menu-help-contents', 'Contents');
  Add('main-menu-help-aboutalgorithm', 'About fractal flames...');
  Add('main-menu-help-aboutapophysis', 'About Apophysis MS...');
  Add('main-toolbar-listviewmode-classic', 'Classic view');
  Add('main-toolbar-listviewmode-icons', 'Thumbnail view');
  Add('main-toolbar-togglealpha', 'Show transparency');
  Add('main-toolbar-toggleguides', 'Show guidelines');
  Add('main-toolbar-modemove', 'Pan camera');
  Add('main-toolbar-moderotate', 'Rotate camera');
  Add('main-toolbar-modezoomin', 'Zoom in');
  Add('main-toolbar-modezoomout', 'Zoom out');
  Add('main-status-batchgenerate', 'Generating %d of %s...');
  Add('main-status-batcherror', 'Error creating batch.');
  Add('main-status-calculatingpalette', 'Calculating palette (%d%%)...');
  Add('main-status-noflam3', 'Unable to find flam3 executable. Please verify your settings.');
  Add('main-status-nohelpfile', 'Please specify a help file path in the options dialog first.');
  Add('main-status-variationsorvariables', 'variations or variables');
  Add('main-status-plugins', 'plugins');
  Add('main-status-pluginpath-ioerror', 'Failed to write the setting for the plugin directory. Apophysis will use the default setting.');
  Add('main-status-noloadingerrors', 'Flame loaded without errors');
  Add('main-status-loadingerrorcount', '%d errors in flame');
  Add('main-status-morepluginsneeded', 'The flame "%s" requires the following additional %s:');
  Add('main-status-noautosave', 'No autosave present.');
  Add('main-report-transformcount', 'Transform count: %d');
  Add('main-report-finaltransform', 'Has final transform: %s');
  Add('main-report-usedplugins', 'Used plugins:');
  Add('main-report-noplugins', '(none)');
  Add('options-language-automatic', 'Automatic (system language)');
  Add('about-version', 'Version %s by %s');
  Add('about-translation', 'Translation into %s: %s');
  Add('about-createdusing', 'This application was created using:');
  Add('about-contributors', 'Contributors');
  Add('template-blank', 'Blank Flame');
  Add('template-file', 'Template file: %s');
  Add('main-confirmopen', 'Do you really want to open another flame? All changes made to the current flame will be lost.');
  Add('main-confirmnew', 'Start a new flame? It takes the place of the current one, which comes back with Undo.');
  Add('render-preset-saveerror', 'Cannot save preset.');
  Add('plugins-warningtitle', 'Warning');
  Add('plugins-problems', 'There were problems with some of the plugins:');
  Add('plugins-cannotopen', 'Cannot open plugin file: %s (error %d - %s)');
  Add('plugins-invalid', 'Invalid plugin type: "%s" is not a plugin');
  Add('plugins-changed', 'Plugin file changed while the program was running: %s');
  Add('plugins-duplicate', 'Cannot load plugin from %s: variation "%s" already exists!');
  Add('options-soundfilter', 'Waveform files (*.wav)');
  Add('options-openfile', 'Open file...');
  Add('options-choosepluginfolder', 'Please specify the plugin folder');
  Add('messages-level-none', 'No trace');
  Add('messages-level-minimal', 'Minimal trace');
  Add('messages-level-full', 'Full trace');
  Add('text-main', 'Main');
  Add('text-fullscreen', 'Fullscreen');
  Add('text-title', 'Title');
  Add('text-invluminance', 'Inv Luminance');
  Add('text-firstweight', 'First CP weight:');
  Add('text-secondweight', 'Second CP weight:');
  Add('text-pastetriangle', 'Paste triangle');
  Add('text-pivotcoordinates', 'Pivot point coordinates in chosen coordinate system');
  Add('text-transformvisibility', 'Transform visibility');
  Add('text-invisible', 'Invisible');
  Add('text-search', 'Search:');
  Add('text-loadvariation', 'Load variation...');
  Add('text-weighthint', '"Weight" is the probability of this transform to be applied');
  Add('text-addtriangle', 'Add new triangle');
  Add('text-zoomtriangles', 'Zoom to fit all triangles');
  Add('text-togglevarpreview', 'Show/hide variation preview');
  Add('text-flipallv', 'Flip All Vertical');
  Add('text-flipallvhint', 'Flip all triangles vertical');
  Add('text-flipallh', 'Flip All Horizontal');
  Add('text-flipallhhint', 'Flip all triangles horizontal');
  Add('text-duplicatetriangle', 'Duplicate selected triangle');
  Add('text-deletetriangle', 'Delete selected triangle');
  Add('text-fliptriangleh', 'Flip triangle horizontal');
  Add('text-fliptrianglev', 'Flip triangle vertical');
  Add('text-rebuildxaos', 'Rebuild xaos links when deleting transforms');
  Add('text-addprelinked', 'Add pre-linked xform');
  Add('text-savepreset', 'Save Preset');
  Add('text-deletepreset', 'Delete Preset');
  Add('text-pixels', 'pixels');
  Add('text-nostats', '- No render stats -');
  Add('text-maxbits', 'Max bits per sample:');
  Add('text-limitmemory', 'Limit memory usage to:');
  Add('text-onrendercomplete', 'On render complete');
  Add('text-play', 'Play');
  Add('text-playsound', 'Play sound');
  Add('text-filenamelabel', 'File name:');
  Add('text-usermanual', 'Apophysis User Manual');
  Add('text-hint-open', 'Open parameter file for browsing');
  Add('text-hint-save', 'Save parameters to file');
  Add('text-hint-saveall', 'Save all parameters to file');
  Add('text-hint-smooth', 'Create a smooth gradient from an image');
  Add('text-hint-browser', 'Show the gradient browser');
  Add('text-hint-gimp', 'Import Gimp parameters');
  Add('text-hint-batch', 'Create and load a file containing random flame parameters');
  Add('text-hint-exit', 'Quit Apophysis');
  Add('text-hint-undo', 'Undo last action');
  Add('text-hint-redo', 'Redo last action');
  Add('text-hint-saveundo', 'Save undo list to a parameter file');
  Add('text-hint-copy', 'Copy |Copies a flame to the clipboard');
  Add('text-hint-fullscreen', 'Show the flame in fullscreen mode');
  Add('text-hint-editor', 'Show the Transform Editor');
  Add('text-hint-adjust', 'Show the Adjust window');
  Add('text-hint-gradient', 'Show the Gradient window');
  Add('text-hint-mutation', 'Show the Mutation window');
  Add('text-hint-resetlocation', 'Recalculate flame location');
  Add('text-hint-randomize', 'Randomize flame parameters');
  Add('text-hint-randomweights', 'Randomize transform weights');
  Add('text-hint-equalweights', 'Set all weights to the same value');
  Add('text-hint-computeweights', 'Compute weights from triangle areas');
  Add('text-hint-calculatecolors', 'Spread the transform color parameters evenly');
  Add('text-hint-randomcolors', 'Randomize color parameters');
  Add('text-hint-render', 'Render flame to disk');
  Add('text-hint-renderall', 'Render all flame in a batch to disk');
  Add('text-hint-toolbar', 'Show or hide the toolbar');
  Add('text-hint-statusbar', 'Show or hide the status bar');
  Add('text-hint-filelist', 'Show or hide the file contents list');
  Add('text-hint-options', 'Show the Options dialog');
  Add('text-hint-help', 'Open the Apophysis help file');
  Add('text-hint-about', 'Show copyright and version information');
  Add('text-hint-delete', 'Deletes the selected IFS from the file.');
  Add('text-hint-rename', 'Renames the selected IFS.');
end;

finalization
  if Watcher <> nil then begin
    Screen.RemoveHandlerFormVisibleChanged(Watcher.Shown);
    Watcher.Free;
  end;
  Texts.Free;
  ByEnglish.Free;
end.
