{
  主题（亮/暗/跟随系统）管理
  v0.5
  by gale 2026
}
unit ThemeManager;

interface

uses
  System.SysUtils, System.Classes, FMX.Forms;

type
  /// <summary>主题模式：亮 / 暗 / 跟随系统</summary>
  TThemeMode = (tmLight, tmDark, tmSystem);

  TThemeApplyEvent = procedure(Sender: TObject; AMode: TThemeMode;
    ADark: Boolean) of object;

  TThemeManager = class
  private
    FDark: Boolean;
    FMode: TThemeMode;
    FOnApply: TThemeApplyEvent;
    FWatcher: TObject;
    procedure ApplyNativeTheme(AForm: TForm; ADark: Boolean);
    procedure ConfigureSystemWatcher;
    procedure SystemThemeChanged(Sender: TObject);
  public
    constructor Create(AOnApply: TThemeApplyEvent = nil);
    destructor Destroy; override;
    /// <summary>重新把当前主题应用到回调和所有已创建窗口</summary>
    procedure Apply;
    /// <summary>把当前主题的原生窗口外观应用到一个新建窗口</summary>
    procedure ApplyToForm(AForm: TForm);
    /// <summary>设置主题模式并立即应用；tmSystem 会自动监听系统变化</summary>
    procedure SetMode(AMode: TThemeMode);
    /// <summary>检测当前操作系统是否处于深色模式（无法判断或不支持时返回 False）</summary>
    class function IsSystemDark: Boolean;
    /// <summary>把模式解析为实际的"是否深色"</summary>
    class function ResolveDark(AMode: TThemeMode): Boolean;
    /// <summary>枚举 -> 配置字符串（'light' / 'dark' / 'system'）</summary>
    class function ModeToStr(AMode: TThemeMode): string;
    /// <summary>配置字符串 -> 枚举；未知值视为 tmSystem</summary>
    class function StrToMode(const S: string): TThemeMode;
    property Dark: Boolean read FDark;
    property Mode: TThemeMode read FMode write SetMode;
    property OnApply: TThemeApplyEvent read FOnApply write FOnApply;
  end;

implementation

uses
{$IFDEF MSWINDOWS}
  Winapi.Windows, Winapi.Messages, Winapi.Dwmapi, System.Win.Registry, FMX.Platform.Win,
{$ENDIF}
{$IFDEF MACOS}
  Macapi.ObjectiveC, Macapi.ObjCRuntime, Macapi.AppKit, Macapi.Foundation,
  Macapi.CocoaTypes, Macapi.Helpers, FMX.Platform.Mac,
{$ENDIF}
  FMX.Types;

{$IFDEF MACOS}


type
  // 仅本单元内部需要的 NSWindow 扩展：setAppearance:
  NSWindowAppearanceEx = interface(NSWindow)
    procedure setAppearance(appearance: Pointer); cdecl;
  end;

  TNSWindowAppearanceEx = class(TOCGenericImport<NSWindowClass, NSWindowAppearanceEx>)
  end;

const
  libobjc = '/usr/lib/libobjc.dylib';

function objc_getClass(name: MarshaledAString): Pointer; cdecl;
  external libobjc name _PU + 'objc_getClass';

// 单参数、返回 Pointer 的 objc_msgSend 调用形态
function objc_msgSend_ptr1(receiver: Pointer; op: SEL; arg1: Pointer): Pointer; cdecl;
  external libobjc name _PU + 'objc_msgSend';

function GetMacWindowFromForm(AForm: TForm): NSWindow;
var
  LWindowHandle: TMacWindowHandle;
begin
  Result := nil;
  if (AForm = nil) or (AForm.Handle = nil) then
    Exit;
  LWindowHandle := WindowHandleToPlatform(AForm.Handle);
  if LWindowHandle <> nil then
    Result := LWindowHandle.Wnd;
end;

procedure ApplyDarkAppearanceMac(AForm: TForm; ADark: Boolean);
const
  // macOS 10.14+: NSAppearanceNameDarkAqua；10.9+: NSAppearanceNameAqua
  c_AppearanceNames: array [Boolean] of AnsiString =
    ('NSAppearanceNameAqua', 'NSAppearanceNameDarkAqua');
var
  LWindow: NSWindow;
  LWindowEx: NSWindowAppearanceEx;
  LAppearanceCls: Pointer;
  LNSStringCls: Pointer;
  LNameStr: Pointer;
  LAppearance: Pointer;
begin
  LWindow := GetMacWindowFromForm(AForm);
  if LWindow = nil then
    Exit;
  LAppearanceCls := objc_getClass(MarshaledAString(AnsiString('NSAppearance')));
  if LAppearanceCls = nil then
    Exit;
  LNSStringCls := objc_getClass(MarshaledAString(AnsiString('NSString')));
  LNameStr := objc_msgSend_ptr1(
    LNSStringCls,
    sel_getUid('stringWithUTF8String:'),
    MarshaledAString(c_AppearanceNames[ADark])
    );
  if LNameStr = nil then
    Exit;
  LAppearance := objc_msgSend_ptr1(
    LAppearanceCls,
    sel_getUid('appearanceNamed:'),
    LNameStr
    );
  if LAppearance = nil then
    Exit;
  LWindowEx := TNSWindowAppearanceEx.Wrap((LWindow as ILocalObject).GetObjectID);
  LWindowEx.setAppearance(LAppearance);
end;

function IsMacSystemDarkMode: Boolean;
var
  LDefaults: NSUserDefaults;
  LStyle: NSString;
begin
  Result := False;
  LDefaults := TNSUserDefaults.Wrap(TNSUserDefaults.OCClass.standardUserDefaults);
  if LDefaults = nil then
    Exit;
  LStyle := LDefaults.stringForKey(StrToNSStr('AppleInterfaceStyle'));
  // AppleInterfaceStyle 仅在深色时存在，值为 "Dark"
  Result := (LStyle <> nil) and (Pos('Dark', NSStrToStr(LStyle)) > 0);
end;
{$ENDIF}

{$IFDEF MSWINDOWS}


procedure ApplyDarkAppearanceWin(AForm: TForm; ADark: Boolean);
const
  DWMWA_USE_IMMERSIVE_DARK_MODE_OLD = 19; // Windows 10 1809~19H2
  DWMWA_USE_IMMERSIVE_DARK_MODE = 20; // Windows 10 2004+
var
  LHandle: HWND;
  LDarkMode: BOOL;
begin
  if AForm = nil then
    Exit;
  LHandle := FmxHandleToHWND(AForm.Handle);
  if LHandle = 0 then
    Exit;
  LDarkMode := ADark;
  if DwmSetWindowAttribute(LHandle, DWMWA_USE_IMMERSIVE_DARK_MODE, @LDarkMode, SizeOf(LDarkMode)) <> S_OK then
    DwmSetWindowAttribute(LHandle, DWMWA_USE_IMMERSIVE_DARK_MODE_OLD, @LDarkMode, SizeOf(LDarkMode));

  // 主题属性可能在窗口显示后才生效，强制刷新非客户区和标题栏
  SetWindowPos(LHandle, 0, 0, 0, 0, 0, SWP_NOMOVE or SWP_NOSIZE or
    SWP_NOZORDER or SWP_NOACTIVATE or SWP_FRAMECHANGED);
  RedrawWindow(LHandle, nil, 0, RDW_INVALIDATE or RDW_FRAME or
    RDW_UPDATENOW);
  // 部分 Windows 10 版本需要 WM_NCACTIVATE 才会重新应用标题栏颜色
  SendMessage(LHandle, WM_NCACTIVATE, WPARAM(False), LPARAM(-1));
  SendMessage(LHandle, WM_NCACTIVATE, WPARAM(True), 0);
end;

function IsWinSystemDarkMode: Boolean;
var
  LReg: TRegistry;
begin
  Result := False;
  LReg := TRegistry.Create(KEY_READ);
  try
    LReg.RootKey := HKEY_CURRENT_USER;
    if LReg.OpenKeyReadOnly('Software\Microsoft\Windows\CurrentVersion\Themes\Personalize') then
      try
        // AppsUseLightTheme: 0 = 深色, 1 = 浅色；不存在视为浅色
        if LReg.ValueExists('AppsUseLightTheme') then
          Result := LReg.ReadInteger('AppsUseLightTheme') = 0;
      finally
        LReg.CloseKey;
      end;
  finally
    LReg.Free;
  end;
end;
{$ENDIF}

{ TSystemThemeWatcher }

{$IFDEF MSWINDOWS}


type
  // 监听 WM_SETTINGCHANGE，零轮询，即时检测系统明暗主题切换
  TSystemThemeWatcher = class
  private
    FOnChange: TNotifyEvent;
    FLastDark: Boolean;
    FMsgWnd: HWND;
    procedure WndProc(var AMsg: TMessage);
  public
    constructor Create(AOnChange: TNotifyEvent);
    destructor Destroy; override;
  end;

constructor TSystemThemeWatcher.Create(AOnChange: TNotifyEvent);
begin
  inherited Create;
  FOnChange := AOnChange;
  FLastDark := IsWinSystemDarkMode;
  FMsgWnd := AllocateHWnd(WndProc);
end;

destructor TSystemThemeWatcher.Destroy;
begin
  if FMsgWnd <> 0 then
    DeallocateHWnd(FMsgWnd);
  inherited;
end;

procedure TSystemThemeWatcher.WndProc(var AMsg: TMessage);
var
  LDark: Boolean;
begin
  if AMsg.Msg = WM_SETTINGCHANGE then
  begin
    LDark := IsWinSystemDarkMode;
    if LDark <> FLastDark then
    begin
      FLastDark := LDark;
      if Assigned(FOnChange) then
        FOnChange(Self);
    end;
  end;
  AMsg.Result := DefWindowProc(FMsgWnd, AMsg.Msg, AMsg.WPARAM, AMsg.LPARAM);
end;
{$ENDIF}

{$IFDEF MACOS}


type
  // 轮询 NSUserDefaults，约 1s 延迟，无需自定义 ObjC 类
  TSystemThemeWatcher = class
  private
    FOnChange: TNotifyEvent;
    FLastDark: Boolean;
    FTimer: TTimer;
    procedure TimerTick(Sender: TObject);
  public
    constructor Create(AOnChange: TNotifyEvent);
    destructor Destroy; override;
  end;

constructor TSystemThemeWatcher.Create(AOnChange: TNotifyEvent);
begin
  inherited Create;
  FOnChange := AOnChange;
  FLastDark := IsMacSystemDarkMode;
  FTimer := TTimer.Create(nil);
  FTimer.Interval := 1000;
  FTimer.OnTimer := TimerTick;
  FTimer.Enabled := True;
end;

destructor TSystemThemeWatcher.Destroy;
begin
  FTimer.Free;
  inherited;
end;

procedure TSystemThemeWatcher.TimerTick(Sender: TObject);
var
  LDark: Boolean;
begin
  LDark := IsMacSystemDarkMode;
  if LDark <> FLastDark then
  begin
    FLastDark := LDark;
    if Assigned(FOnChange) then
      FOnChange(Self);
  end;
end;
{$ENDIF}

{ TThemeManager }

constructor TThemeManager.Create(AOnApply: TThemeApplyEvent);
begin
  inherited Create;
  FDark := False;
  FMode := tmLight;
  FOnApply := AOnApply;
end;

destructor TThemeManager.Destroy;
begin
  FreeAndNil(FWatcher);
  inherited;
end;

procedure TThemeManager.Apply;
var
  I: Integer;
begin
  FDark := ResolveDark(FMode);
  if Assigned(FOnApply) then
    FOnApply(Self, FMode, FDark);
  for I := 0 to Screen.FormCount - 1 do
    if Screen.Forms[I] is TForm then
      ApplyNativeTheme(TForm(Screen.Forms[I]), FDark);
end;

procedure TThemeManager.ApplyNativeTheme(AForm: TForm; ADark: Boolean);
begin
  if AForm = nil then
    Exit;
{$IFDEF MSWINDOWS}
  ApplyDarkAppearanceWin(AForm, ADark);
{$ENDIF}
{$IFDEF MACOS}
  ApplyDarkAppearanceMac(AForm, ADark);
{$ENDIF}
end;

procedure TThemeManager.ApplyToForm(AForm: TForm);
begin
  if Assigned(FOnApply) then
    FOnApply(Self, FMode, FDark);
  ApplyNativeTheme(AForm, FDark);
  TThread.ForceQueue(nil,
    procedure
    begin
      if (AForm <> nil) and not (csDestroying in AForm.ComponentState) then
        ApplyNativeTheme(AForm, FDark);
    end);
end;

procedure TThemeManager.ConfigureSystemWatcher;
begin
  FreeAndNil(FWatcher);
{$IF Defined(MSWINDOWS) or Defined(MACOS)}
  if FMode = tmSystem then
    FWatcher := TSystemThemeWatcher.Create(SystemThemeChanged);
{$ENDIF}
end;

class function TThemeManager.IsSystemDark: Boolean;
begin
{$IFDEF MSWINDOWS}
  Result := IsWinSystemDarkMode;
{$ENDIF}
{$IFDEF MACOS}
  Result := IsMacSystemDarkMode;
{$ENDIF}
{$IF not Defined(MSWINDOWS) and not Defined(MACOS)}
  Result := False;
{$ENDIF}
end;

class function TThemeManager.ResolveDark(AMode: TThemeMode): Boolean;
begin
  case AMode of
    tmLight:
      Result := False;
    tmDark:
      Result := True;
    tmSystem:
      Result := IsSystemDark;
  else
    Result := False;
  end;
end;

procedure TThemeManager.SetMode(AMode: TThemeMode);
begin
  FMode := AMode;
  ConfigureSystemWatcher;
  Apply;
end;

class function TThemeManager.ModeToStr(AMode: TThemeMode): string;
begin
  case AMode of
    tmLight:
      Result := 'light';
    tmDark:
      Result := 'dark';
    tmSystem:
      Result := 'system';
  else
    Result := 'system';
  end;
end;

class function TThemeManager.StrToMode(const S: string): TThemeMode;
var
  LStr: string;
begin
  LStr := LowerCase(Trim(S));
  if LStr = 'light' then
    Result := tmLight
  else if LStr = 'dark' then
    Result := tmDark
  else
    Result := tmSystem;
end;

procedure TThemeManager.SystemThemeChanged(Sender: TObject);
begin
  if FMode = tmSystem then
    Apply;
end;

end.
