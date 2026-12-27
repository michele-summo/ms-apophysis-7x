{ Test delle lingue: complete, uguali ai file sorgente, scelte dal sistema, con l'inglese per cio' che manca. }
unit testlang;
{$mode delphi}{$H+}
interface
uses Classes, SysUtils, Registry, fpcunit, testregistry, Global, Translation;
type
  TTestLang = class(TTestCase)
  protected procedure TearDown; override;
  published
    procedure EveryTextIsInEveryLanguage;
    procedure ResourceIsMadeFromTheFiles;
    procedure TheSystemChooses;
    procedure ChoicesAreListed;
    procedure ChangingLanguage;
    procedure MissingTextsAreInEnglish;
    procedure FixedTextsAreTranslated;
  end;
// con APO_LANG=codice le finestre si provano in quella lingua
procedure UseTestLanguage;
implementation

procedure UseTestLanguage;
var r: TRegistry;
begin
  if GetEnvironmentVariable('APO_LANG') = '' then exit;
  r := TRegistry.Create;
  try
    r.RootKey := HKEY_CURRENT_USER;
    if r.OpenKey('Software\' + APP_REGKEY + '\Defaults', True) then r.WriteString('LanguageFile', GetEnvironmentVariable('APO_LANG'));
  finally r.Free; end;
end;

procedure TTestLang.TearDown;
begin LoadLanguage('en'); end;

// i segnaposto di Format, nell'ordine
function Marks(const s: string): string;
var i: Integer;
begin
  Result := ''; i := 1;
  while i <= Length(s) do begin
    if s[i] = '%' then begin
      repeat Result := Result + s[i]; Inc(i) until (i > Length(s)) or not (s[i] in ['0'..'9', '.']);
      if i <= Length(s) then Result := Result + s[i] + ' ';
    end;
    Inc(i);
  end;
end;

procedure TTestLang.EveryTextIsInEveryLanguage;
var texts, l: TStringList; i, j, n: Integer; k, v, code: string;
begin
  texts := TStringList.Create; l := TStringList.Create;
  try
    ListTexts(texts); AssertTrue('testi', texts.Count > 600);
    for i := 1 to High(BuiltinLanguages) do begin
      code := BuiltinLanguages[i].Code; l.Text := BuiltinSource(code); n := 0;
      for j := 0 to l.Count - 1 do if (l[j] <> '') and (l[j][1] <> '#') then begin
        Inc(n); k := l.Names[j]; v := l.ValueFromIndex[j];
        AssertTrue(code + ' chiave sconosciuta: ' + l[j], texts.IndexOfName(k) >= 0);
        AssertEquals(code + ' chiave ripetuta', j, l.IndexOfName(k));
        AssertTrue(code + ' senza testo: ' + k, Trim(v) <> '');
        AssertEquals(code + ' segnaposto di ' + k, Marks(texts.Values[k]), Marks(v));
      end;
      AssertEquals(code + ' testi', texts.Count, n);
    end;
  finally l.Free; texts.Free; end;
end;

procedure TTestLang.ResourceIsMadeFromTheFiles;
var i: Integer; dir: string; f: TStringList;
begin
  dir := ExtractFilePath(GetEnvironmentVariable('APO_FLAME')) + '../../apophysis7x/Languages/';
  f := TStringList.Create;
  try
    for i := 1 to High(BuiltinLanguages) do begin
      f.LoadFromFile(dir + BuiltinLanguages[i].Code + '.txt');
      AssertEquals('rifare linux/languages.sh: ' + BuiltinLanguages[i].Code, f.Text, AdjustLineBreaks(BuiltinSource(BuiltinLanguages[i].Code)));
    end;
  finally f.Free; end;
end;

procedure TTestLang.TheSystemChooses;
begin
  AssertEquals('it', PickLanguage('it_IT.UTF-8')); AssertEquals('pt', PickLanguage('pt_BR')); AssertEquals('ru', PickLanguage('RU'));
  AssertEquals('en', PickLanguage('zh_CN')); AssertEquals('en', PickLanguage('C')); AssertEquals('en', PickLanguage(''));
  AssertEquals('en', PickLanguage('fra')); AssertTrue(BuiltinIndex(SystemLanguage) >= 0);
  LoadLanguage(''); AssertEquals(SystemLanguage, CurrentLanguage);
end;

procedure TTestLang.ChoicesAreListed;
var i: Integer; a, b: string;
begin
  for i := 0 to High(BuiltinLanguages) do begin
    AssertTrue(BuiltinLanguages[i].Code, AvailableLanguages.IndexOf(BuiltinLanguages[i].Code) > 0);
    LanguageInfo(BuiltinLanguages[i].Code, a, b); AssertEquals(BuiltinLanguages[i].LocalName, b);
  end;
  AssertEquals('prima quella del sistema', '', AvailableLanguages[0]);
end;

procedure TTestLang.ChangingLanguage;
begin
  LoadLanguage('it'); AssertEquals('Annulla', TextByKey('common-cancel'));
  LoadLanguage('de'); AssertEquals('Abbrechen', TextByKey('common-cancel'));
  LoadLanguage('ru'); AssertEquals('Отмена', TextByKey('common-cancel'));
  LoadLanguage('en'); AssertEquals('Cancel', TextByKey('common-cancel'));
  LoadLanguage('/manca/x.xml'); AssertEquals('Cancel', TextByKey('common-cancel')); AssertEquals('en', CurrentLanguage);
end;

procedure TTestLang.MissingTextsAreInEnglish;
var f: TStringList; n, a, b: string;
begin
  n := GetTempFileName('', 'lang'); f := TStringList.Create;
  try
    f.Text := '<?xml version="1.0" encoding="utf-8"?>'#10'<stringtable title="Proof" localized-title="Prova" author="Nobody">'#10 +
      '<common><cancel>Lascia perdere</cancel></common>'#10'</stringtable>';
    f.SaveToFile(n);
    LoadLanguage('it'); LoadLanguage(n);
    AssertEquals('Lascia perdere', TextByKey('common-cancel')); AssertEquals('Apply', TextByKey('common-apply'));
    LanguageInfo(n, a, b); AssertEquals('Proof', a); AssertEquals('Prova', b); AssertEquals('Nobody', LanguageAuthor(n));
  finally f.Free; DeleteFile(n); end;
end;

procedure TTestLang.FixedTextsAreTranslated;
begin
  LoadLanguage('it');
  AssertEquals('Schermo intero', TranslateText('Fullscreen')); AssertEquals('zzz', TranslateText('zzz')); AssertEquals('', TranslateText(''));
end;

initialization
  RegisterTest('Lingue', TTestLang.Suite);
end.
