{
  Status icon for FMX v0.14
  by gale 2026-07-20
  https://github.com/higale
}
unit FMXTrayIcon;

interface

uses
  System.Classes, System.SysUtils, System.Types,
  FMX.Forms, FMX.Menus
{$IFDEF MSWINDOWS}
    , Vcl.Graphics, Winapi.Messages, Winapi.Windows, Winapi.ShellAPI,
  FMX.Platform.Win, FMX.Types, System.Messaging
{$ENDIF}
{$IFDEF MACOS}
    , System.Generics.Collections, System.IOUtils, System.TypInfo,
  Macapi.ObjectiveC, Macapi.CocoaTypes, Macapi.Foundation, Macapi.AppKit,
  Macapi.Helpers, Macapi.ObjCRuntime
{$ENDIF}
    ;

type
  TFMXTrayIcon = class;

{$IFDEF MACOS}
  IFMXTrayIconHandler = interface(NSObject)
    ['{E96047C0-A5C0-4B2D-8685-11E7DD823B60}']
    procedure defaultAction(ASender: Pointer); cdecl;
    procedure menuItemClick(ASender: Pointer); cdecl;
    procedure statusItemClick(ASender: Pointer); cdecl;
  end;

  TFMXTrayIconHandler = class(TOCLocal)
  private
    FOwner: TFMXTrayIcon;
  public
    constructor Create(AOwner: TFMXTrayIcon);
    function GetObjectiveCClass: PTypeInfo; override;
    procedure defaultAction(ASender: Pointer); cdecl;
    procedure menuItemClick(ASender: Pointer); cdecl;
    procedure statusItemClick(ASender: Pointer); cdecl;
  end;
{$ENDIF}

  TFMXTrayIcon = class(TComponent)
  private
    FDefaultActionText: string;
    FFallbackTitle: string;
    FHint: string;
    FIconFile: string;
    FOnClick: TNotifyEvent;
    FOnDblClick: TNotifyEvent;
    FPopupMenu: TPopupMenu;
    FVisible: Boolean;
{$IFDEF MSWINDOWS}
    FIcon: TIcon;
    FShowingPopup: Boolean;
    FTaskbarCreatedMessage: UINT;
    FTrayIconData: TNotifyIconData;
    FTrayWnd: HWND;
    procedure FormBeforeShown(const ASender: TObject;
      const AMessage: System.Messaging.TMessage);
    procedure ModifyTrayIcon(AFlags: UINT);
    procedure PopupNativeMenu;
    procedure TrayWndProc(var AMessage: Winapi.Messages.TMessage);
{$ENDIF}
{$IFDEF MACOS}
    FHandler: TFMXTrayIconHandler;
    FMenuItems: TList<TMenuItem>;
    FStatusBar: NSStatusBar;
    FStatusItem: NSStatusItem;
    procedure AddMenuItem(ANativeMenu: NSMenu; AMenuItem: TMenuItem);
    procedure AddMenuItems(ANativeMenu: NSMenu; AParent: TMenuItem); overload;
    procedure AddMenuItems(ANativeMenu: NSMenu; APopupMenu: TPopupMenu); overload;
    procedure ApplyMacIcon;
    function CreateNativeMenu(const ATitle: string): NSMenu;
    procedure HandleDefaultAction;
    procedure HandleMenuItemClick(ASender: Pointer);
    procedure HandleStatusItemClick;
    procedure HideStatusItem;
    procedure PopupNativeMenu;
    function ResolveMacIconFile: string;
    procedure ShowStatusItem;
{$ENDIF}
    function GetShowAppOnTaskbar: Boolean;
    procedure SetHint(const AValue: string);
    procedure SetIconFile(const AValue: string);
    procedure SetPopupMenu(AValue: TPopupMenu);
    procedure SetShowAppOnTaskbar(AValue: Boolean);
    procedure SetVisible(AValue: Boolean);
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    procedure RefreshIcon;
    property DefaultActionText: string read FDefaultActionText
      write FDefaultActionText;
    property FallbackTitle: string read FFallbackTitle write FFallbackTitle;
    property Hint: string read FHint write SetHint;
    property IconFile: string read FIconFile write SetIconFile;
    property OnClick: TNotifyEvent read FOnClick write FOnClick;
    property OnDblClick: TNotifyEvent read FOnDblClick write FOnDblClick;
    property PopupMenu: TPopupMenu read FPopupMenu write SetPopupMenu;
    property ShowAppOnTaskbar: Boolean read GetShowAppOnTaskbar
      write SetShowAppOnTaskbar;
    property Visible: Boolean read FVisible write SetVisible default False;
  end;

implementation

type
  TMenuItemAccess = class(TMenuItem);

constructor TFMXTrayIcon.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FFallbackTitle := 'FMX';
{$IFDEF MSWINDOWS}
  if not (AOwner is TForm) then
    raise EArgumentException.Create('TFMXTrayIcon owner must be a form');
  FIcon := nil;
  FShowingPopup := False;
  FillChar(FTrayIconData, SizeOf(FTrayIconData), 0);
  TMessageManager.DefaultManager.SubscribeToMessage(TFormBeforeShownMessage,
    FormBeforeShown);
  FTrayWnd := AllocateHWnd(TrayWndProc);
  FTrayIconData.cbSize := SizeOf(FTrayIconData);
  FTrayIconData.Wnd := FTrayWnd;
  FTrayIconData.uID := 1;
  FTrayIconData.uFlags := NIF_MESSAGE or NIF_ICON or NIF_TIP;
  FTrayIconData.uCallbackMessage := WM_USER + 1;
  FTrayIconData.hIcon := HICON(GetClassLongPtr(
    FmxHandleToHWND(TForm(AOwner).Handle), GCL_HICONSM));
  FTaskbarCreatedMessage := RegisterWindowMessage('TaskbarCreated');
{$ENDIF}
{$IFDEF MACOS}
  FHandler := TFMXTrayIconHandler.Create(Self);
  FMenuItems := TList<TMenuItem>.Create;
{$ENDIF}
end;

destructor TFMXTrayIcon.Destroy;
begin
{$IFDEF MSWINDOWS}
  TMessageManager.DefaultManager.Unsubscribe(TFormBeforeShownMessage,
    FormBeforeShown);
  if FVisible then
    Shell_NotifyIcon(NIM_DELETE, @FTrayIconData);
  FIcon.Free;
  if FTrayWnd <> 0 then
  begin
    DeallocateHWnd(FTrayWnd);
    FTrayWnd := 0;
  end;
{$ENDIF}
{$IFDEF MACOS}
  HideStatusItem;
  FMenuItems.Free;
  FHandler.Free;
{$ENDIF}
  inherited;
end;

function TFMXTrayIcon.GetShowAppOnTaskbar: Boolean;
begin
{$IFDEF MSWINDOWS}
  Result := (GetWindowLongPtr(ApplicationHWND, GWL_EXSTYLE) and
    WS_EX_TOOLWINDOW) = 0;
{$ENDIF}
{$IFDEF MACOS}
  Result := TNSApplication.Wrap(TNSApplication.OCClass.sharedApplication)
    .activationPolicy = NSApplicationActivationPolicyRegular;
{$ENDIF}
end;

procedure TFMXTrayIcon.RefreshIcon;
begin
{$IFDEF MSWINDOWS}
  if FVisible then
    ModifyTrayIcon(NIF_ICON);
{$ENDIF}
{$IFDEF MACOS}
  ApplyMacIcon;
{$ENDIF}
end;

procedure TFMXTrayIcon.SetHint(const AValue: string);
begin
  if FHint = AValue then
    Exit;
  FHint := AValue;
{$IFDEF MSWINDOWS}
  StrLCopy(FTrayIconData.szTip, PChar(FHint),
    Length(FTrayIconData.szTip) - 1);
  if FVisible then
    ModifyTrayIcon(NIF_TIP);
{$ENDIF}
{$IFDEF MACOS}
  if FStatusItem <> nil then
    FStatusItem.setToolTip(StrToNSStr(FHint));
{$ENDIF}
end;

procedure TFMXTrayIcon.SetIconFile(const AValue: string);
{$IFDEF MSWINDOWS}
var
  LIcon: TIcon;
{$ENDIF}
begin
  if FIconFile = AValue then
    Exit;
{$IFDEF MSWINDOWS}
  LIcon := nil;
  if AValue <> '' then
  begin
    LIcon := TIcon.Create;
    try
      LIcon.LoadFromFile(AValue);
    except
      LIcon.Free;
      raise;
    end;
  end;
  FIcon.Free;
  FIcon := LIcon;
  if FIcon <> nil then
    FTrayIconData.hIcon := FIcon.Handle
  else
    FTrayIconData.hIcon := HICON(GetClassLongPtr(
      FmxHandleToHWND(TForm(Owner).Handle), GCL_HICONSM));
{$ENDIF}
  FIconFile := AValue;
  RefreshIcon;
end;

procedure TFMXTrayIcon.SetPopupMenu(AValue: TPopupMenu);
begin
  FPopupMenu := AValue;
end;

procedure TFMXTrayIcon.SetShowAppOnTaskbar(AValue: Boolean);
{$IFDEF MSWINDOWS}
var
  LStyle: NativeInt;
{$ENDIF}
begin
{$IFDEF MSWINDOWS}
  LStyle := GetWindowLongPtr(ApplicationHWND, GWL_EXSTYLE);
  if AValue then
    LStyle := (LStyle and (not WS_EX_TOOLWINDOW)) or WS_EX_APPWINDOW
  else
    LStyle := (LStyle and (not WS_EX_APPWINDOW)) or WS_EX_TOOLWINDOW;
  SetWindowLongPtr(ApplicationHWND, GWL_EXSTYLE, LStyle);
{$ENDIF}
{$IFDEF MACOS}
  if AValue then
    TNSApplication.Wrap(TNSApplication.OCClass.sharedApplication)
      .setActivationPolicy(NSApplicationActivationPolicyRegular)
  else
    TNSApplication.Wrap(TNSApplication.OCClass.sharedApplication)
      .setActivationPolicy(NSApplicationActivationPolicyAccessory);
{$ENDIF}
end;

procedure TFMXTrayIcon.SetVisible(AValue: Boolean);
begin
  if AValue = FVisible then
    Exit;
{$IFDEF MSWINDOWS}
  if AValue then
    FVisible := Shell_NotifyIcon(NIM_ADD, @FTrayIconData)
  else
  begin
    Shell_NotifyIcon(NIM_DELETE, @FTrayIconData);
    FVisible := False;
  end;
{$ENDIF}
{$IFDEF MACOS}
  if AValue then
    ShowStatusItem
  else
    HideStatusItem;
{$ENDIF}
end;

{$IFDEF MSWINDOWS}

procedure TFMXTrayIcon.FormBeforeShown(const ASender: TObject;
  const AMessage: System.Messaging.TMessage);
var
  LMessage: TFormBeforeShownMessage absolute AMessage;
begin
  if FShowingPopup and (LMessage.Value is TCustomPopupForm) then
    SetWindowPos(FormToHWND(LMessage.Value), HWND_TOPMOST, 0, 0, 0, 0,
      SWP_NOSIZE or SWP_NOMOVE or SWP_NOACTIVATE);
end;

procedure TFMXTrayIcon.ModifyTrayIcon(AFlags: UINT);
var
  LData: TNotifyIconData;
begin
  LData := FTrayIconData;
  LData.uFlags := AFlags;
  Shell_NotifyIcon(NIM_MODIFY, @LData);
end;

procedure TFMXTrayIcon.PopupNativeMenu;
begin
  if FPopupMenu = nil then
    Exit;
  SetForegroundWindow(ApplicationHWND);
  FShowingPopup := True;
  try
    FPopupMenu.Popup(Screen.MousePos.X, Screen.MousePos.Y);
  finally
    FShowingPopup := False;
  end;
end;

procedure TFMXTrayIcon.TrayWndProc(var AMessage: Winapi.Messages.TMessage);
begin
  if AMessage.Msg = FTaskbarCreatedMessage then
  begin
    if FVisible then
    begin
      FVisible := False;
      SetVisible(True);
    end;
  end
  else if AMessage.Msg = WM_USER + 1 then
  begin
    case AMessage.LParam of
      WM_LBUTTONUP:
        if Assigned(FOnClick) then
          FOnClick(Self)
        else
          PopupNativeMenu;
      WM_LBUTTONDBLCLK:
        if Assigned(FOnDblClick) then
          FOnDblClick(Self);
      WM_RBUTTONUP:
        PopupNativeMenu;
    end;
  end
  else
    AMessage.Result := DefWindowProc(FTrayWnd, AMessage.Msg,
      AMessage.WParam, AMessage.LParam);
end;

{$ENDIF}

{$IFDEF MACOS}

constructor TFMXTrayIconHandler.Create(AOwner: TFMXTrayIcon);
begin
  inherited Create;
  FOwner := AOwner;
end;

procedure TFMXTrayIconHandler.defaultAction(ASender: Pointer);
begin
  FOwner.HandleDefaultAction;
end;

function TFMXTrayIconHandler.GetObjectiveCClass: PTypeInfo;
begin
  Result := TypeInfo(IFMXTrayIconHandler);
end;

procedure TFMXTrayIconHandler.menuItemClick(ASender: Pointer);
begin
  FOwner.HandleMenuItemClick(ASender);
end;

procedure TFMXTrayIconHandler.statusItemClick(ASender: Pointer);
begin
  FOwner.HandleStatusItemClick;
end;

function TFMXTrayIcon.CreateNativeMenu(const ATitle: string): NSMenu;
begin
  Result := TNSMenu.Wrap(TNSMenu.Alloc.initWithTitle(StrToNSStr(ATitle)));
  Result.setAutoenablesItems(False);
end;

procedure TFMXTrayIcon.AddMenuItem(ANativeMenu: NSMenu;
  AMenuItem: TMenuItem);
var
  LNativeItem: NSMenuItem;
  LSubmenu: NSMenu;
  LTitle: string;
begin
  if not AMenuItem.Visible then
    Exit;
  if AMenuItem.Text = '-' then
  begin
    ANativeMenu.addItem(TNSMenuItem.Wrap(
      TNSMenuItem.OCClass.separatorItem));
    Exit;
  end;

  LTitle := StringReplace(AMenuItem.Text, '&', '', [rfReplaceAll]);
  if AMenuItem.ItemsCount > 0 then
    LNativeItem := TNSMenuItem.Wrap(TNSMenuItem.Alloc.initWithTitle(
      StrToNSStr(LTitle), nil, StrToNSStr('')))
  else
    LNativeItem := TNSMenuItem.Wrap(TNSMenuItem.Alloc.initWithTitle(
      StrToNSStr(LTitle), sel_getUid('menuItemClick:'), StrToNSStr('')));
  try
    LNativeItem.setEnabled(AMenuItem.Enabled);
    if AMenuItem.IsChecked then
      LNativeItem.setState(NSOnState)
    else
      LNativeItem.setState(NSOffState);
    if AMenuItem.ItemsCount > 0 then
    begin
      LSubmenu := CreateNativeMenu(LTitle);
      try
        AddMenuItems(LSubmenu, AMenuItem);
        LNativeItem.setSubmenu(LSubmenu);
      finally
        LSubmenu.release;
      end;
    end
    else
    begin
      FMenuItems.Add(AMenuItem);
      LNativeItem.setTag(FMenuItems.Count - 1);
      LNativeItem.setTarget(FHandler.GetObjectID);
    end;
    ANativeMenu.addItem(LNativeItem);
  finally
    LNativeItem.release;
  end;
end;

procedure TFMXTrayIcon.AddMenuItems(ANativeMenu: NSMenu;
  AParent: TMenuItem);
var
  I: Integer;
begin
  for I := 0 to AParent.ItemsCount - 1 do
    AddMenuItem(ANativeMenu, AParent.Items[I]);
end;

procedure TFMXTrayIcon.AddMenuItems(ANativeMenu: NSMenu;
  APopupMenu: TPopupMenu);
var
  I: Integer;
begin
  for I := 0 to APopupMenu.ItemsCount - 1 do
    AddMenuItem(ANativeMenu, APopupMenu.Items[I]);
end;

procedure TFMXTrayIcon.ApplyMacIcon;
var
  LFileName: string;
  LImage: NSImage;
begin
  if FStatusItem = nil then
    Exit;
  FStatusItem.setImage(nil);
  FStatusItem.setTitle(StrToNSStr(''));
  LFileName := ResolveMacIconFile;
  if LFileName <> '' then
  begin
    LImage := TNSImage.Wrap(TNSImage.Alloc.initWithContentsOfFile(
      StrToNSStr(LFileName)));
    if LImage <> nil then
    begin
      try
        LImage.setSize(NSMakeSize(18, 18));
        FStatusItem.setImage(LImage);
        Exit;
      finally
        LImage.release;
      end;
    end;
  end;
  FStatusItem.setTitle(StrToNSStr(FFallbackTitle));
end;

procedure TFMXTrayIcon.HandleDefaultAction;
begin
  if Assigned(FOnClick) then
    FOnClick(Self)
  else
    PopupNativeMenu;
end;

procedure TFMXTrayIcon.HandleMenuItemClick(ASender: Pointer);
var
  LIndex: NativeInt;
  LNativeItem: NSMenuItem;
begin
  LNativeItem := TNSMenuItem.Wrap(ASender);
  LIndex := LNativeItem.tag;
  if (LIndex >= 0) and (LIndex < FMenuItems.Count) then
    TMenuItemAccess(FMenuItems[LIndex]).Click;
end;

procedure TFMXTrayIcon.HandleStatusItemClick;
var
  LEvent: NSEvent;
begin
  LEvent := TNSApplication.Wrap(
    TNSApplication.OCClass.sharedApplication).currentEvent;
  if (LEvent <> nil) and (LEvent.&type = NSRightMouseUp) then
    PopupNativeMenu
  else
    HandleDefaultAction;
end;

procedure TFMXTrayIcon.HideStatusItem;
begin
  if FStatusItem <> nil then
    FStatusBar.removeStatusItem(FStatusItem);
  FStatusItem := nil;
  FStatusBar := nil;
  FVisible := False;
end;

procedure TFMXTrayIcon.PopupNativeMenu;
var
  LMenu: NSMenu;
begin
  if (FStatusItem = nil) or (FPopupMenu = nil) then
    Exit;
  if Assigned(FPopupMenu.OnPopup) then
    FPopupMenu.OnPopup(FPopupMenu);
  FMenuItems.Clear;
  LMenu := CreateNativeMenu(FHint);
  try
    AddMenuItems(LMenu, FPopupMenu);
    FStatusItem.popUpStatusItemMenu(LMenu);
  finally
    FMenuItems.Clear;
    LMenu.release;
  end;
end;

function TFMXTrayIcon.ResolveMacIconFile: string;
var
  LBaseName: string;
  LBundle: NSBundle;
  LPath: NSString;
begin
  if FIconFile <> '' then
  begin
    if FileExists(FIconFile) then
      Exit(FIconFile);
    Exit('');
  end;
  LBaseName := ChangeFileExt(ExtractFileName(ParamStr(0)), '');
  LBundle := TNSBundle.Wrap(TNSBundle.OCClass.mainBundle);
  LPath := LBundle.pathForResource(StrToNSStr(LBaseName), StrToNSStr('icns'));
  if LPath <> nil then
    Exit(NSStrToStr(LPath));
  Result := TPath.Combine(GetCurrentDir, TPath.Combine(LBaseName + '.Artwork',
    TPath.Combine('macOS', 'AppIcon.icns')));
  if not FileExists(Result) then
    Result := '';
end;

procedure TFMXTrayIcon.ShowStatusItem;
begin
  if FStatusItem <> nil then
    Exit;
  FStatusBar := TNSStatusBar.Wrap(TNSStatusBar.OCClass.systemStatusBar);
  FStatusItem := FStatusBar.statusItemWithLength(NSVariableStatusItemLength);
  if FStatusItem = nil then
    Exit;
  FStatusItem.setHighlightMode(True);
  FStatusItem.setTarget(FHandler.GetObjectID);
  FStatusItem.setAction(sel_getUid('statusItemClick:'));
  FStatusItem.sendActionOn(NSLeftMouseUpMask or NSRightMouseUpMask);
  if FHint <> '' then
    FStatusItem.setToolTip(StrToNSStr(FHint));
  ApplyMacIcon;
  FVisible := True;
end;

{$ENDIF}

end.
