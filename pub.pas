unit pub;

interface

uses
  rjson, fmMain, fmGod, ThemeManager,
  System.SysUtils, System.UITypes, System.Classes,
  FMX.Types, FMX.Colors, FMX.Forms, System.IOUtils;

const
  app_name = 'QuickCorner';
  url_project = 'https://github.com/higale/QuickCorner';
  data_dir_name = '.galeQuickCorner';

type
  THotCorner = (hcTopLeft, hcTopRight, hcBottomLeft, hcBottomRight);
  THotCorners = set of THotCorner;

  TPub = class
  private
    FIniPath: string;
    FTempPath: string;
    FFormGod: TFormGod;
    FFormMain: TFormMain;
    FHotCorners: THotCorners;
    FThemeManager: TThemeManager;
    FThemeMode: TThemeMode;
    FAppVersion: string;
    procedure ApplyTheme(Sender: TObject; AMode: TThemeMode; ADark: Boolean);
    function GetGroupIndex: Integer;
    procedure SetGroupIndex(Value: Integer);
  public
    Config: TRJSON;
    ItemClipboard: TRJSON;
    property IniPath: string read FIniPath;
    property TempPath: string read FTempPath;
    property AppVersion: string read FAppVersion;
    property FormGod: TFormGod read FFormGod write FFormGod;
    property FormMain: TFormMain read FFormMain write FFormMain;
    property GroupIndex: Integer read GetGroupIndex write SetGroupIndex;
    property HotCorners: THotCorners read FHotCorners;
    property ThemeManager: TThemeManager read FThemeManager;
    property ThemeMode: TThemeMode read FThemeMode;
  public
    constructor Create;
    destructor Destroy; override;
    procedure LoadConfig;
    procedure ReloadHotCorners;
    procedure ReloadTheme;
    procedure SaveConfig;
    procedure ShowInfo(const AMsg: string; ADelay: Integer = 3);
    procedure SetDark(AValue: Boolean);
    procedure SetThemeMode(AValue: TThemeMode);
    function TryValidateConfig(const AConfig: TRJSON;
      out AError: string): Boolean;
  end;

var
  g_pub: TPub;

implementation

uses DesktopUtils;

constructor TPub.Create;
begin
  inherited;
  FAppVersion := 'v' + GetApplicationVersion;
  FIniPath := IncludeTrailingPathDelimiter(TPath.Combine(GetUserHomePath,
    data_dir_name));
  ForceDirectories(FIniPath);
  FTempPath := IncludeTrailingPathDelimiter(TPath.GetTempPath);
  LoadConfig;
  FThemeManager := TThemeManager.Create(ApplyTheme);
end;

destructor TPub.Destroy;
begin
  FThemeManager.Free;
  inherited;
end;

procedure TPub.ApplyTheme(Sender: TObject; AMode: TThemeMode;
  ADark: Boolean);
var
  I: Integer;
begin
  if FFormGod = nil then
    Exit;
  for I := 0 to Screen.FormCount - 1 do
    if Screen.Forms[I] is TForm then
    begin
      if ADark then
        TForm(Screen.Forms[I]).StyleBook := FFormGod.StyleBookBlack
      else
        TForm(Screen.Forms[I]).StyleBook := FFormGod.StyleBookWhite;
    end;
end;

function TPub.GetGroupIndex: Integer;
begin
  Result := FormMain.lstboxGroups.ItemIndex;
end;

procedure TPub.SetGroupIndex(Value: Integer);
begin
  if FormMain.lstboxGroups.ItemIndex <> Value then
  begin
    FormMain.lstboxGroups.ItemIndex := Value;
  end;
end;

procedure TPub.LoadConfig;
var
  LConfigExists: Boolean;
  LConfigFile: string;
begin
  LConfigFile := FIniPath + 'config.json';
  LConfigExists := TFile.Exists(LConfigFile);
  if LConfigExists then
    Config.LoadFromFile(LConfigFile)
  else
    Config['ui.theme'] := TThemeManager.ModeToStr(tmSystem);
  if not LConfigExists then
    SaveConfig;
  FThemeMode := TThemeManager.StrToMode(Config['ui.theme'].ToStr);
  ReloadHotCorners;
end;

function TPub.TryValidateConfig(const AConfig: TRJSON;
  out AError: string): Boolean;
var
  I: Integer;
  J: Integer;
  LGroup: TRJSON;
  LGroups: TRJSON;
  LItem: TRJSON;
  LItems: TRJSON;
  LName: string;
  LUI: TRJSON;

  procedure RequireObjectOrNil(const AValue: TRJSON;
    const APath: string);
  begin
    if not (AValue.IsNil or AValue.IsNull or AValue.IsObject) then
      raise EConvertError.CreateFmt('%s 必须是对象', [APath]);
  end;

  procedure RequireArrayOrNil(const AValue: TRJSON;
    const APath: string);
  begin
    if not (AValue.IsNil or AValue.IsNull or AValue.IsArray) then
      raise EConvertError.CreateFmt('%s 必须是数组', [APath]);
  end;

begin
  AError := '';
  try
    if not AConfig.RootIsObject then
      raise EConvertError.Create('根节点必须是对象');

    if not AConfig['app_name'].IsString then
      raise EConvertError.Create('app_name 必须是字符串');
    LName := AConfig['app_name'].ToStr;
    if not SameText(LName, app_name) then
      raise EConvertError.CreateFmt('不支持的 app_name：%s', [LName]);

    LUI := AConfig['ui'];
    RequireObjectOrNil(LUI, 'ui');
    if LUI.IsObject then
    begin
      RequireObjectOrNil(LUI['group_list'], 'ui.group_list');
      RequireObjectOrNil(LUI['hot_corners'], 'ui.hot_corners');
      RequireObjectOrNil(LUI['pos'], 'ui.pos');
      if LUI['pos'].IsObject then
        RequireObjectOrNil(LUI['pos.form'], 'ui.pos.form');
    end;

    RequireObjectOrNil(AConfig['groups'], 'groups');
    if AConfig['groups'].IsObject then
    begin
      LGroups := AConfig['groups.items'];
      RequireArrayOrNil(LGroups, 'groups.items');
      if LGroups.IsArray then
        for I := 0 to LGroups.Count - 1 do
        begin
          LGroup.Reset;
          LGroup := LGroups[I];
          if not LGroup.IsObject then
            raise EConvertError.CreateFmt(
              'groups.items[%d] 必须是对象', [I]);
          LItems.Reset;
          LItems := LGroup['items'];
          RequireArrayOrNil(LItems,
            Format('groups.items[%d].items', [I]));
          if LItems.IsArray then
            for J := 0 to LItems.Count - 1 do
            begin
              LItem.Reset;
              LItem := LItems[J];
              if not LItem.IsObject then
                raise EConvertError.CreateFmt(
                  'groups.items[%d].items[%d] 必须是对象', [I, J]);
            end;
        end;
    end;
    Result := True;
  except
    on E: Exception do
    begin
      AError := E.Message;
      Result := False;
    end;
  end;
end;

procedure TPub.ReloadHotCorners;
begin
  FHotCorners := [];
  if Config['ui.hot_corners.top_left'].ToBool(False) then
    Include(FHotCorners, hcTopLeft);
  if Config['ui.hot_corners.top_right'].ToBool(False) then
    Include(FHotCorners, hcTopRight);
  if Config['ui.hot_corners.bottom_left'].ToBool(False) then
    Include(FHotCorners, hcBottomLeft);
  if Config['ui.hot_corners.bottom_right'].ToBool(True) then
    Include(FHotCorners, hcBottomRight);
  if FFormGod <> nil then
    FFormGod.RefreshHotCornerTargets;
end;

procedure TPub.ReloadTheme;
begin
  FThemeMode := TThemeManager.StrToMode(Config['ui.theme'].ToStr);
  if FThemeManager <> nil then
    FThemeManager.SetMode(FThemeMode);
end;

procedure TPub.SaveConfig;
var
  LBackupFile: string;
  LConfigFile: string;
  LTempFile: string;
begin
  Config['app_name'] := app_name;
  Config['app_ver'] := FAppVersion;
  LConfigFile := FIniPath + 'config.json';
  LBackupFile := LConfigFile + '.bak';
  LTempFile := TPath.Combine(FIniPath, TPath.GetRandomFileName);
  try
    Config.SaveToFile(LTempFile, 4, False, True, True);
    if TFile.Exists(LConfigFile) then
    begin
      if TFile.Exists(LBackupFile) then
        TFile.Delete(LBackupFile);
      TFile.Replace(LTempFile, LConfigFile, LBackupFile);
    end
    else
      TFile.Move(LTempFile, LConfigFile);
  finally
    if TFile.Exists(LTempFile) then
      TFile.Delete(LTempFile);
  end;
end;

procedure TPub.ShowInfo(const AMsg: string; ADelay: Integer);
begin
  with FormMain do
  begin
    aniForMsg.Stop;
    lblMsg.Text := AMsg;
    lblMsg.Opacity := 1;
    aniForMsg.Delay := ADelay;
    aniForMsg.Start;
  end;
end;

procedure TPub.SetDark(AValue: Boolean);
begin
  if AValue then
    SetThemeMode(tmDark)
  else
    SetThemeMode(tmLight);
end;

procedure TPub.SetThemeMode(AValue: TThemeMode);
var
  LThemeName: string;
begin
  FThemeMode := AValue;
  LThemeName := TThemeManager.ModeToStr(AValue);
  if Config['ui.theme'].ToStr('') <> LThemeName then
  begin
    Config['ui.theme'] := LThemeName;
    SaveConfig;
  end;
  if FThemeManager <> nil then
    FThemeManager.SetMode(AValue);
end;

end.
