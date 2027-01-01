{ TPerlRegEx (sottoinsieme usato da Apophysis) sopra RegExpr di Free Pascal. }
unit RegularExpressionsCore;
{$mode delphi}{$H+}
interface
uses SysUtils, Classes, RegExpr;
type
  TPerlRegExOption = (preCaseLess, preMultiLine, preSingleLine, preExtended, preAnchored, preUnGreedy, preNoAutoCapture);
  TPerlRegExOptions = set of TPerlRegExOption;
  TPerlRegEx = class
  private
    FRe: TRegExpr;
    FSubject: string;
    FOptions: TPerlRegExOptions;
    procedure SetRegEx(const s: string);
    function GetRegEx: string;
    procedure SetOptions(o: TPerlRegExOptions);
    function GetGroup(i: Integer): string;
    function GetGroupCount: Integer;
  public
    constructor Create;
    destructor Destroy; override;
    function Match: Boolean;
    function MatchAgain: Boolean;
    property RegEx: string read GetRegEx write SetRegEx;
    property Options: TPerlRegExOptions read FOptions write SetOptions;
    property Subject: string read FSubject write FSubject;
    property Groups[i: Integer]: string read GetGroup;
    property GroupCount: Integer read GetGroupCount;
    property MatchedText: string index 0 read GetGroup;
  end;
implementation

constructor TPerlRegEx.Create;
begin inherited; FRe := TRegExpr.Create; SetOptions([]); end;

destructor TPerlRegEx.Destroy;
begin FRe.Free; inherited; end;

procedure TPerlRegEx.SetRegEx(const s: string);
begin FRe.Expression := s; end;

function TPerlRegEx.GetRegEx: string;
begin Result := FRe.Expression; end;

procedure TPerlRegEx.SetOptions(o: TPerlRegExOptions);
begin
  FOptions := o;
  FRe.ModifierI := preCaseLess in o;
  FRe.ModifierM := preMultiLine in o;
  FRe.ModifierS := preSingleLine in o;
  FRe.ModifierX := preExtended in o;
  FRe.ModifierG := not (preUnGreedy in o);
end;

function TPerlRegEx.GetGroup(i: Integer): string;
begin Result := FRe.Match[i]; end;

function TPerlRegEx.GetGroupCount: Integer;
begin Result := FRe.SubExprMatchCount; end;

function TPerlRegEx.Match: Boolean;
begin Result := (FSubject <> '') and FRe.Exec(FSubject); end;

function TPerlRegEx.MatchAgain: Boolean;
begin Result := FRe.ExecNext; end;

end.
