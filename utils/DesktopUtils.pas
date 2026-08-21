unit DesktopUtils;

interface

uses
  System.Classes, System.SysUtils, System.Types,
  FMX.Types, FMX.Forms, FMX.Graphics;

type
  TLaunchRequest = record
    Target: string;
    Arguments: string;
    WorkingDirectory: string;
    ForceNewInstance: Boolean;
    RunAsAdministrator: Boolean;
  end;

function AcquireSingleInstance: Boolean;
procedure SetOnSecondInstance(AValue: TNotifyEvent);
procedure SetOnApplicationReopen(AValue: TNotifyEvent);
procedure SetOnApplicationTerminating(const AValue: TProc);
procedure ReleaseDesktopResources;

function GetApplicationVersion: string;
procedure ActivateForm(AForm: TForm);
function GetPointerPosition(out AMousePos: TPointF): Boolean;
procedure PlacePopupFormNearOwner(APopupForm, AOwnerForm: TForm);
function GetDisplayUnderMouse(out AMousePos: TPointF;
  out ADisplayBounds: TRectF): TDisplay;
function TryMoveFormToDisplayCorner(AForm: TForm; const ADisplay: TDisplay;
  AAlignRight, AAlignBottom: Boolean; const AMargins: TRectF): Boolean;
function GetUserHomePath: string;
function ExpandPath(const APath: string): string;
function ResolveLaunchTarget(const ATarget: string; out AResolvedTarget,
  AArguments: string): Boolean;
function NormalizeLaunchTarget(const ATarget: string): string;
function GetTargetDisplayName(const ATarget: string): string;
function GetDisplayWorkarea(const ADisplay: TDisplay): TRectF;
function Launch(const ARequest: TLaunchRequest; out AError: string): Boolean;
function OpenExternal(const ATarget: string; out AError: string): Boolean;
function RevealFile(const AFileName: string; out AError: string): Boolean;
function OpenDirectory(const ADirectory: string; out AError: string): Boolean;
function ResolveShortcut(const AShortcut: string; out ATarget, AArguments,
  AWorkingDirectory, AIconFile: string; out AIconIndex: Integer): Boolean;
function LoadAssociatedFileIcon(const AFileName: string;
  ABitmap: FMX.Graphics.TBitmap; const AIconFile: string = '';
  AIconIndex: Integer = 0): Boolean;
function LoadIconFile(const AFileName: string;
  ABitmap: FMX.Graphics.TBitmap): Boolean;

implementation

uses
  System.IOUtils
{$IFDEF MSWINDOWS}
    , Winapi.Windows, Winapi.Messages, Winapi.ShellAPI, Winapi.ActiveX,
  Winapi.ShlObj, Winapi.PropSys, Winapi.PropKey, System.Win.ComObj,
  Vcl.Graphics, FMX.Platform.Win
{$ENDIF}
{$IFDEF MACOS}
    , System.TypInfo,
  Macapi.ObjectiveC, Macapi.CocoaTypes, Macapi.Foundation, Macapi.AppKit,
  Macapi.CoreGraphics, Macapi.Helpers,
  Macapi.ObjCRuntime,
  Macapi.CoreFoundation,
  Posix.Base, Posix.Unistd,
  FMX.Platform.Mac
{$ENDIF}
    ;

var
  GOnSecondInstance: TNotifyEvent;
  GPendingSecondInstance: Boolean;

function GetApplicationVersion: string;
{$IFDEF MSWINDOWS}
var
  LBuild: Cardinal;
  LMajor: Cardinal;
  LMinor: Cardinal;
{$ENDIF}
{$IFDEF MACOS}
var
  LBundle: NSBundle;
  LValue: Pointer;
{$ENDIF}
begin
  Result := '';
{$IFDEF MSWINDOWS}
  if GetProductVersion(ParamStr(0), LMajor, LMinor, LBuild) then
    Result := Format('%d.%d.%d', [LMajor, LMinor, LBuild]);
{$ENDIF}
{$IFDEF MACOS}
  LBundle := TNSBundle.Wrap(TNSBundle.OCClass.mainBundle);
  LValue := LBundle.objectForInfoDictionaryKey(
    StrToNSStr('CFBundleShortVersionString'));
  if LValue <> nil then
    Result := NSStrToStr(TNSString.Wrap(LValue));
{$ENDIF}
end;

{$IFDEF MSWINDOWS}

const
  WM_QUICKCORNER_SECOND_INSTANCE = WM_APP + 42;
  CWindowsInstanceTag = 'com.gale.quickcorner';
  CWindowsAppTargetPrefix = 'shell:AppsFolder\';
  CLSID_ApplicationActivationManager: TGUID =
    '{45BA127D-10A8-46EA-8AB7-56EA9078943C}';

type
  TWindowsMessageHandler = class
    procedure InstanceWndProc(var AMessage: TMessage);
  end;

var
  GInstanceMutex: THandle;
  GInstanceWindow: HWND;
  GMessageHandler: TWindowsMessageHandler;

function IsWindowsApplicationTarget(const ATarget: string;
  out AAppUserModelId: string): Boolean;
begin
  AAppUserModelId := ATarget.Trim;
  Result := AAppUserModelId.StartsWith(CWindowsAppTargetPrefix, True);
  if Result then
    AAppUserModelId := AAppUserModelId.Substring(
      Length(CWindowsAppTargetPrefix)).Trim;
  Result := Result and not AAppUserModelId.IsEmpty;
end;

function TryGetWindowsStringProperty(const AParsingName: string;
  const APropertyKey: TPropertyKey; out AValue: string): Boolean;
var
  LPropertyStore: IPropertyStore;
  LPropertyValue: TPropVariant;
  LBuffer: array [0 .. 1023] of WideChar;
begin
  AValue := '';
  Result := Succeeded(SHGetPropertyStoreFromParsingName(PWideChar(AParsingName),
    nil, GPS_DEFAULT, IID_IPropertyStore, LPropertyStore));
  if not Result then
    Exit;
  FillChar(LPropertyValue, SizeOf(LPropertyValue), 0);
  try
    Result := Succeeded(LPropertyStore.GetValue(APropertyKey, LPropertyValue));
    if not Result then
      Exit;
    FillChar(LBuffer, SizeOf(LBuffer), 0);
    Result := Succeeded(PropVariantToString(LPropertyValue, LBuffer,
      Length(LBuffer)));
    if Result then
    begin
      AValue := LBuffer;
      AValue := AValue.Trim;
    end;
    Result := Result and not AValue.IsEmpty;
  finally
    PropVariantClear(LPropertyValue);
  end;
end;

function TryGetWindowsApplicationItem(const ATarget: string;
  out AParsingName: string; out AItem: IShellItem): Boolean;
begin
  AParsingName := ATarget.Trim;
  AItem := nil;
  if not AParsingName.StartsWith(CWindowsAppTargetPrefix, True) then
  begin
    if (AParsingName.IndexOf('\') >= 0) or
      (AParsingName.IndexOf('/') >= 0) or
      (AParsingName.IndexOf(':') >= 0) then
      Exit(False);
    AParsingName := CWindowsAppTargetPrefix + AParsingName;
  end;
  Result := Succeeded(SHCreateItemFromParsingName(PWideChar(AParsingName), nil,
    IID_IShellItem, AItem));
end;

function TryGetWindowsShortcutParsingTarget(const AShortcut: string;
  out ATarget: string): Boolean;
begin
  Result := TryGetWindowsStringProperty(AShortcut,
    PKEY_Link_TargetParsingPath, ATarget);
  if Result then
    ATarget := NormalizeLaunchTarget(ATarget);
end;

function LaunchWindowsShellTarget(const ATarget, AArguments: string;
  out AError: string): Boolean;
var
  LExecuteInfo: TShellExecuteInfo;
begin
  AError := '';
  FillChar(LExecuteInfo, SizeOf(LExecuteInfo), 0);
  LExecuteInfo.cbSize := SizeOf(LExecuteInfo);
  LExecuteInfo.fMask := SEE_MASK_NOCLOSEPROCESS;
  LExecuteInfo.lpVerb := 'open';
  LExecuteInfo.lpFile := PChar(ATarget);
  LExecuteInfo.lpParameters := PChar(AArguments);
  LExecuteInfo.nShow := SW_SHOWNORMAL;
  Result := ShellExecuteEx(@LExecuteInfo);
  if not Result then
    AError := SysErrorMessage(GetLastError);
  if LExecuteInfo.hProcess <> 0 then
    CloseHandle(LExecuteInfo.hProcess);
end;

function LaunchWindowsApplication(const ATarget, AArguments: string;
  ARunAsAdministrator: Boolean; out AError: string): Boolean;
var
  LActivationManager: IApplicationActivationManager;
  LAppUserModelId: string;
  LComResult: HRESULT;
  LInitializeResult: HRESULT;
  LProcessId: DWORD;
  LShellError: string;
begin
  AError := '';
  if not IsWindowsApplicationTarget(ATarget, LAppUserModelId) then
  begin
    AError := 'Invalid Windows application target: ' + ATarget;
    Exit(False);
  end;
  if ARunAsAdministrator then
  begin
    AError := 'Run as administrator is not supported for Windows applications';
    Exit(False);
  end;
  LInitializeResult := CoInitialize(nil);
  try
    Result := Succeeded(CoCreateInstance(
      CLSID_ApplicationActivationManager, nil, CLSCTX_INPROC_SERVER,
      IApplicationActivationManager, LActivationManager));
    if not Result then
      AError := 'Unable to create the Windows application activation manager'
    else
    begin
      LProcessId := 0;
      LComResult := LActivationManager.ActivateApplication(
        PWideChar(LAppUserModelId), PWideChar(AArguments), AO_NONE, LProcessId);
      Result := Succeeded(LComResult);
      if not Result then
        AError := Format('Unable to activate %s (0x%.8x)',
          [LAppUserModelId, Cardinal(LComResult)]);
    end;
  finally
    if Succeeded(LInitializeResult) then
      CoUninitialize;
  end;
  if Result then
    Exit;
  if LaunchWindowsShellTarget(ATarget, AArguments, LShellError) then
  begin
    AError := '';
    Exit(True);
  end;
  if not LShellError.IsEmpty then
    AError := AError + sLineBreak + 'Unable to open the shell target: ' +
      LShellError;
end;

function ExtractShellTargetIcon(const ATarget: string): HICON;
var
  LAttributes: DWORD;
  LComResult: HRESULT;
  LFileInfo: TSHFileInfo;
  LItem: IShellItem;
  LItemIdList: PItemIDList;
  LParsingName: string;
begin
  Result := 0;
  LComResult := CoInitialize(nil);
  try
    LParsingName := ATarget;
    if not TryGetWindowsApplicationItem(ATarget, LParsingName, LItem) then
      LParsingName := ATarget;
    LItem := nil;
    LAttributes := 0;
    LItemIdList := nil;
    if Failed(SHParseDisplayName(PWideChar(LParsingName), nil, LItemIdList, 0,
      LAttributes)) then
      Exit;
    try
      FillChar(LFileInfo, SizeOf(LFileInfo), 0);
      if SHGetFileInfo(PWideChar(LItemIdList), 0, LFileInfo,
        SizeOf(LFileInfo), SHGFI_PIDL or SHGFI_ICON or SHGFI_LARGEICON) <> 0 then
        Result := LFileInfo.hIcon;
    finally
      CoTaskMemFree(LItemIdList);
    end;
  finally
    if Succeeded(LComResult) then
      CoUninitialize;
  end;
end;

procedure TWindowsMessageHandler.InstanceWndProc(var AMessage: TMessage);
begin
  if AMessage.Msg = WM_QUICKCORNER_SECOND_INSTANCE then
  begin
    if Assigned(GOnSecondInstance) then
      GOnSecondInstance(nil)
    else
      GPendingSecondInstance := True;
  end
  else
    AMessage.Result := DefWindowProc(GInstanceWindow, AMessage.Msg,
      AMessage.WParam, AMessage.LParam);
end;

{$ENDIF}

{$IFDEF MACOS}

const
  CActivationNotification = 'com.gale.quickcorner.activate';
  CLockExclusive = 2;
  CLockNonBlocking = 4;
  CLockUnlock = 8;
  CExecutePermission = 1;
  CUserExecutableFileMode = 448;
  CWordExpandNoCommand = 4;

type
  TWordExpansion = record
    WordCount: NativeUInt;
    WordVector: PPAnsiChar;
    Offset: NativeUInt;
  end;

  TAnsiCharPointerArray = array [0 .. 65535] of PAnsiChar;
  PAnsiCharPointerArray = ^TAnsiCharPointerArray;

type
  IApplicationTerminationHandler = interface(NSObject)
    ['{46593E81-1ED7-4BE1-8701-F11816311E97}']
    procedure applicationDidChangeScreenParameters(
      ANotification: NSNotification); cdecl;
    procedure applicationWillTerminate(ANotification: NSNotification); cdecl;
  end;

  TApplicationTerminationHandler = class(TOCLocal)
  private
    FCallback: TProc;
  public
    constructor Create(const ACallback: TProc);
    function GetObjectiveCClass: PTypeInfo; override;
    procedure applicationDidChangeScreenParameters(
      ANotification: NSNotification); cdecl;
    procedure applicationWillTerminate(ANotification: NSNotification); cdecl;
  end;

var
  GOnApplicationReopen: TNotifyEvent;
  GApplicationTerminationHandler: TApplicationTerminationHandler;
  GInstanceLock: TFileStream;
  GNotificationCenter: CFNotificationCenterRef;
  GNotificationObserver: Byte;
  GNotificationRegistered: Boolean;

function flock(AFileDescriptor, AOperation: Integer): Integer; cdecl;
  external libc name _PU + 'flock';

function HasFileAccess(APath: MarshaledAString; AMode: Integer): Integer; cdecl;
  external libc name _PU + 'access';

function ChangeFileMode(APath: MarshaledAString; AMode: Integer): Integer; cdecl;
  external libc name _PU + 'chmod';

function ExpandCommandLineWords(AWords: MarshaledAString;
  var AExpansion: TWordExpansion; AFlags: Integer): Integer; cdecl;
  external libc name _PU + 'wordexp';

procedure FreeCommandLineWords(var AExpansion: TWordExpansion); cdecl;
  external libc name _PU + 'wordfree';

function DistributedNotificationCenter: CFNotificationCenterRef; cdecl;
  external CoreFoundationLib name _PU +
  'CFNotificationCenterGetDistributedCenter';

function ApplicationShouldHandleReopen(Self: Pointer; _cmd: SEL;
  Sender: Pointer; hasVisibleWindows: Boolean): Boolean; cdecl;
begin
  if Assigned(GOnApplicationReopen) then
    GOnApplicationReopen(nil);
  Result := False;
end;

constructor TApplicationTerminationHandler.Create(const ACallback: TProc);
begin
  inherited Create;
  FCallback := ACallback;
end;

procedure TApplicationTerminationHandler.applicationDidChangeScreenParameters(
  ANotification: NSNotification);
begin
  Screen.UpdateDisplayInformation;
end;

procedure TApplicationTerminationHandler.applicationWillTerminate(
  ANotification: NSNotification);
begin
  if Assigned(FCallback) then
    FCallback;
end;

function TApplicationTerminationHandler.GetObjectiveCClass: PTypeInfo;
begin
  Result := TypeInfo(IApplicationTerminationHandler);
end;

procedure ActivationNotificationCallback(ACenter: CFNotificationCenterRef;
  AObserver: Pointer; AName: CFStringRef; AObject: Pointer;
  AUserInfo: CFDictionaryRef); cdecl;
begin
  if Assigned(GOnSecondInstance) then
    GOnSecondInstance(nil)
  else
    GPendingSecondInstance := True;
end;

procedure RegisterActivationNotification;
var
  LName: NSString;
begin
  if GNotificationRegistered then
    Exit;
  GNotificationCenter := DistributedNotificationCenter;
  LName := StrToNSStr(CActivationNotification);
  CFNotificationCenterAddObserver(GNotificationCenter,
    @GNotificationObserver, ActivationNotificationCallback,
    CFStringRef((LName as ILocalObject).GetObjectID), nil,
    CFNotificationSuspensionBehaviorDeliverImmediately);
  GNotificationRegistered := True;
end;

procedure UnregisterActivationNotification;
begin
  if GNotificationRegistered then
  begin
    CFNotificationCenterRemoveEveryObserver(GNotificationCenter,
      @GNotificationObserver);
    GNotificationRegistered := False;
  end;
  GNotificationCenter := nil;
end;

function IsEnvironmentVariableStart(AChar: Char): Boolean;
begin
  Result := (AChar = '_') or (AChar >= 'A') and (AChar <= 'Z') or
    (AChar >= 'a') and (AChar <= 'z');
end;

function IsEnvironmentVariableChar(AChar: Char): Boolean;
begin
  Result := IsEnvironmentVariableStart(AChar) or
    (AChar >= '0') and (AChar <= '9');
end;

function ExpandMacEnvironmentVariables(const APath: string): string;
var
  I: Integer;
  LEnd: Integer;
  LName: string;
  LResult: TStringBuilder;
begin
  LResult := TStringBuilder.Create;
  try
    I := 1;
    while I <= Length(APath) do
    begin
      if (APath[I] = '$') and (I < Length(APath)) then
      begin
        if APath[I + 1] = '{' then
        begin
          LEnd := I + 2;
          while (LEnd <= Length(APath)) and (APath[LEnd] <> '}') do
            Inc(LEnd);
          if LEnd <= Length(APath) then
          begin
            LName := Copy(APath, I + 2, LEnd - I - 2);
            LResult.Append(GetEnvironmentVariable(LName));
            I := LEnd + 1;
            Continue;
          end;
        end
        else if IsEnvironmentVariableStart(APath[I + 1]) then
        begin
          LEnd := I + 2;
          while (LEnd <= Length(APath)) and
            IsEnvironmentVariableChar(APath[LEnd]) do
            Inc(LEnd);
          LName := Copy(APath, I + 1, LEnd - I - 1);
          LResult.Append(GetEnvironmentVariable(LName));
          I := LEnd;
          Continue;
        end;
      end;
      LResult.Append(APath[I]);
      Inc(I);
    end;
    Result := LResult.ToString;
  finally
    LResult.Free;
  end;
end;

function MacRectToFMXRect(const ARect: NSRect;
  APrimaryScreenHeight: CGFloat): TRectF;
var
  LTop: CGFloat;
begin
  LTop := APrimaryScreenHeight - ARect.origin.y - ARect.size.height;
  Result := TRectF.Create(ARect.origin.x, LTop,
    ARect.origin.x + ARect.size.width, LTop + ARect.size.height);
end;

function SameMacRect(const ALeft, ARight: TRectF): Boolean;
begin
  Result := (Abs(ALeft.Left - ARight.Left) < 0.5) and
    (Abs(ALeft.Top - ARight.Top) < 0.5) and
    (Abs(ALeft.Right - ARight.Right) < 0.5) and
    (Abs(ALeft.Bottom - ARight.Bottom) < 0.5);
end;

function IsMacDockOnScreen(const AScreen: NSScreen;
  APrimaryScreenHeight: CGFloat): Boolean;
var
  LApplications: NSArray;
  LBounds: CGRect;
  LBoundsKey: NSString;
  LBoundsValue: Pointer;
  LDockApplication: NSRunningApplication;
  LDockPID: Integer;
  I: Integer;
  LLayerKey: NSString;
  LLayerValue: Pointer;
  LOwnerPIDKey: NSString;
  LOwnerPIDValue: Pointer;
  LScreenBounds: TRectF;
  LWindowInfo: NSDictionary;
  LWindowBounds: TRectF;
  LWindowList: NSArray;
  LWindowListRef: CFArrayRef;
begin
  Result := False;
  LScreenBounds := MacRectToFMXRect(AScreen.frame, APrimaryScreenHeight);
  LApplications :=
    TNSRunningApplication.OCClass.runningApplicationsWithBundleIdentifier(
    StrToNSStr('com.apple.dock'));
  if (LApplications = nil) or (LApplications.count = 0) then
    Exit;
  LDockApplication := TNSRunningApplication.Wrap(
    LApplications.objectAtIndex(0));
  LDockPID := LDockApplication.processIdentifier;

  LWindowListRef := CGWindowListCopyWindowInfo(
    kCGWindowListOptionOnScreenOnly, kCGNullWindowID);
  if LWindowListRef = nil then
    Exit;
  try
    LBoundsKey := StrToNSStr('kCGWindowBounds');
    LLayerKey := StrToNSStr('kCGWindowLayer');
    LOwnerPIDKey := StrToNSStr('kCGWindowOwnerPID');
    LWindowList := TNSArray.Wrap(LWindowListRef);
    if LWindowList.count = 0 then
      Exit;
    for I := 0 to LWindowList.count - 1 do
    begin
      LWindowInfo := TNSDictionary.Wrap(LWindowList.objectAtIndex(I));
      LOwnerPIDValue := LWindowInfo.objectForKey(
        (LOwnerPIDKey as ILocalObject).GetObjectID);
      if (LOwnerPIDValue = nil) or
        (TNSNumber.Wrap(LOwnerPIDValue).intValue <> LDockPID) then
        Continue;
      LLayerValue := LWindowInfo.objectForKey(
        (LLayerKey as ILocalObject).GetObjectID);
      if (LLayerValue = nil) or
        (TNSNumber.Wrap(LLayerValue).integerValue <= 0) then
        Continue;
      LBoundsValue := LWindowInfo.objectForKey(
        (LBoundsKey as ILocalObject).GetObjectID);
      if (LBoundsValue <> nil) and
        CGRectMakeWithDictionaryRepresentation(CFDictionaryRef(LBoundsValue),
        @LBounds) then
      begin
        LWindowBounds := TRectF.Create(LBounds.origin.x, LBounds.origin.y,
          LBounds.origin.x + LBounds.size.width,
          LBounds.origin.y + LBounds.size.height);
        if SameMacRect(LWindowBounds, LScreenBounds) then
          Exit(True);
      end;
    end;
  finally
    CFRelease(LWindowListRef);
  end;
end;

procedure ApplyMacDockInset(const AScreen: NSScreen;
  APrimaryScreenHeight: CGFloat; ADockIsOnScreen: Boolean;
  var AWorkarea: TRectF);
const
  CDefaultDockTileSize = 48;
  CDockOuterMargin = 20;
var
  LBounds: TRectF;
  LDefaults: NSUserDefaults;
  LDockDomain: NSDictionary;
  LDockInset: Single;
  LKey: NSString;
  LObject: Pointer;
  LOrientation: string;
begin
  // macOS 26 can omit the Dock from visibleFrame even when it is visible.
  LBounds := MacRectToFMXRect(AScreen.frame, APrimaryScreenHeight);
  if not ADockIsOnScreen then
    Exit;

  LOrientation := 'bottom';
  LDockInset := CDefaultDockTileSize + CDockOuterMargin;
  LDefaults := TNSUserDefaults.Wrap(
    TNSUserDefaults.OCClass.standardUserDefaults);
  LDockDomain := LDefaults.persistentDomainForName(
    StrToNSStr('com.apple.dock'));
  if LDockDomain <> nil then
  begin
    LKey := StrToNSStr('orientation');
    LObject := LDockDomain.objectForKey(
      (LKey as ILocalObject).GetObjectID);
    if LObject <> nil then
      LOrientation := NSStrToStr(TNSString.Wrap(LObject));

    LKey := StrToNSStr('tilesize');
    LObject := LDockDomain.objectForKey(
      (LKey as ILocalObject).GetObjectID);
    if LObject <> nil then
      LDockInset := TNSNumber.Wrap(LObject).doubleValue + CDockOuterMargin;
  end;

  if SameText(LOrientation, 'left') then
  begin
    if AWorkarea.Left < LBounds.Left + 0.5 then
      AWorkarea.Left := LBounds.Left + LDockInset;
  end
  else if SameText(LOrientation, 'right') then
  begin
    if AWorkarea.Right > LBounds.Right - 0.5 then
      AWorkarea.Right := LBounds.Right - LDockInset;
  end
  else if AWorkarea.Bottom > LBounds.Bottom - 0.5 then
    AWorkarea.Bottom := LBounds.Bottom - LDockInset;
end;

function TryGetMacDisplayWorkarea(const ADisplay: TDisplay;
  out AWorkarea: TRectF): Boolean;
var
  I: Integer;
  LPrimaryScreen: NSScreen;
  LScreen: NSScreen;
  LScreens: NSArray;
begin
  Result := False;
  LScreens := TNSScreen.OCClass.screens;
  if (LScreens = nil) or (LScreens.count = 0) then
    Exit;
  LPrimaryScreen := TNSScreen.Wrap(LScreens.objectAtIndex(0));
  for I := 0 to LScreens.count - 1 do
  begin
    LScreen := TNSScreen.Wrap(LScreens.objectAtIndex(I));
    if NativeUInt((LScreen as ILocalObject).GetObjectID) = ADisplay.Id then
    begin
      AWorkarea := MacRectToFMXRect(LScreen.visibleFrame,
        LPrimaryScreen.frame.size.height);
      ApplyMacDockInset(LScreen, LPrimaryScreen.frame.size.height,
        IsMacDockOnScreen(LScreen, LPrimaryScreen.frame.size.height),
        AWorkarea);
      Exit(True);
    end;
  end;
end;

function ParseCommandLineArguments(const AText: string;
  out AArguments: TArray<string>; out AError: string): Boolean;
var
  I: Integer;
  LExpansion: TWordExpansion;
  LText: UTF8String;
  LResult: Integer;
begin
  AArguments := nil;
  AError := '';
  if AText.Trim.IsEmpty then
    Exit(True);
  FillChar(LExpansion, SizeOf(LExpansion), 0);
  LText := UTF8String(AText);
  LResult := ExpandCommandLineWords(PAnsiChar(LText), LExpansion,
    CWordExpandNoCommand);
  if LResult <> 0 then
  begin
    if LResult = 3 then
      AError := 'Command substitution is not allowed in arguments'
    else
      AError := 'Invalid command-line arguments';
    Exit(False);
  end;
  try
    if LExpansion.WordCount > 65536 then
    begin
      AError := 'Too many command-line arguments';
      Exit(False);
    end;
    SetLength(AArguments, LExpansion.WordCount);
    for I := 0 to Length(AArguments) - 1 do
      AArguments[I] := UTF8ToString(UTF8String(
        PAnsiCharPointerArray(LExpansion.WordVector)^[I]));
    Result := True;
  finally
    FreeCommandLineWords(LExpansion);
  end;
end;

// Returns an owned array that the caller must release.
function CreateNativeStringArray(const AValues: TArray<string>): NSMutableArray;
var
  LValue: string;
  LNativeValue: NSString;
begin
  Result := TNSMutableArray.Create;
  try
    for LValue in AValues do
    begin
      LNativeValue := StrToNSStr(LValue);
      Result.addObject((LNativeValue as ILocalObject).GetObjectID);
    end;
  except
    Result.release;
    raise;
  end;
end;

function CreateTargetURL(const ATarget: string): NSURL;
begin
  if FileExists(ATarget) or DirectoryExists(ATarget) then
    Result := TNSURL.Wrap(TNSURL.OCClass.fileURLWithPath(StrToNSStr(ATarget)))
  else
    Result := TNSURL.Wrap(TNSURL.OCClass.URLWithString(StrToNSStr(ATarget)));
end;

function LaunchMacApplication(const ATarget: string;
  const AArguments: TArray<string>; AForceNewInstance: Boolean;
  out AError: string): Boolean;
var
  LArguments: NSMutableArray;
  LConfiguration: NSMutableDictionary;
  LError: Pointer;
  LKey: NSString;
  LOptions: NSWorkspaceLaunchOptions;
  LRunningApplication: NSRunningApplication;
  LURL: NSURL;
  LWorkspace: NSWorkspace;
begin
  LWorkspace := TNSWorkspace.Wrap(TNSWorkspace.OCClass.sharedWorkspace);
  LURL := CreateTargetURL(ATarget);
  if LURL = nil then
  begin
    AError := 'Invalid application path: ' + ATarget;
    Exit(False);
  end;
  LArguments := nil;
  LConfiguration := TNSMutableDictionary.Create;
  try
    LOptions := NSWorkspaceLaunchDefault;
    if Length(AArguments) > 0 then
    begin
      LArguments := CreateNativeStringArray(AArguments);
      LKey := StrToNSStr('NSWorkspaceLaunchConfigurationArguments');
      LConfiguration.setObject((LArguments as ILocalObject).GetObjectID,
        (LKey as ILocalObject).GetObjectID);
    end;
    if AForceNewInstance or (Length(AArguments) > 0) then
      LOptions := LOptions or NSWorkspaceLaunchNewInstance;
    LError := nil;
    LRunningApplication := LWorkspace.launchApplicationAtURL(LURL, LOptions,
      LConfiguration, @LError);
    Result := LRunningApplication <> nil;
    if not Result then
    begin
      if LError <> nil then
        AError := NSStrToStr(TNSError.Wrap(LError).localizedDescription)
      else
        AError := 'Unable to launch ' + ATarget;
    end;
  finally
    if LArguments <> nil then
      LArguments.release;
    LConfiguration.release;
  end;
end;

function OpenMacTargetInTerminal(const ATarget: string;
  out AError: string): Boolean;
const
  CTerminalBundleIdentifier = 'com.apple.Terminal';
var
  LURL: NSURL;
  LURLs: NSMutableArray;
  LWorkspace: NSWorkspace;
begin
  LURL := TNSURL.Wrap(TNSURL.OCClass.fileURLWithPath(
    StrToNSStr(ATarget)));
  LURLs := TNSMutableArray.Create;
  try
    LURLs.addObject((LURL as ILocalObject).GetObjectID);
    LWorkspace := TNSWorkspace.Wrap(TNSWorkspace.OCClass.sharedWorkspace);
    Result := LWorkspace.openURLs(LURLs,
      StrToNSStr(CTerminalBundleIdentifier), NSWorkspaceLaunchDefault,
      nil, nil);
    if not Result then
      AError := 'Unable to open in Terminal: ' + ATarget;
  finally
    LURLs.release;
  end;
end;

function QuoteShellArgument(const AValue: string): string;
begin
  Result := #39 + StringReplace(AValue, #39,
    #39 + '\' + #39 + #39, [rfReplaceAll]) + #39;
end;

function IsMacCommandName(const ATarget: string): Boolean;
begin
  Result := not ATarget.IsEmpty and (Pos('/', ATarget) = 0) and
    (Pos(':', ATarget) = 0);
end;

function LaunchMacConsoleTarget(const ATarget, AWorkingDirectory: string;
  const AArguments: TArray<string>; out AError: string): Boolean;
var
  LArgument: string;
  LCommand: string;
  LLauncherPath: string;
  LLauncherPathUTF8: UTF8String;
  LScript: string;
begin
  if not AWorkingDirectory.IsEmpty and
    not DirectoryExists(AWorkingDirectory) then
  begin
    AError := 'Working directory does not exist: ' + AWorkingDirectory;
    Exit(False);
  end;
  LLauncherPath := TPath.Combine(TPath.GetTempPath,
    TPath.GetFileNameWithoutExtension(TPath.GetRandomFileName) + '.command');
  LCommand := 'exec ' + QuoteShellArgument(ATarget);
  for LArgument in AArguments do
    LCommand := LCommand + ' ' + QuoteShellArgument(LArgument);
  LScript := '#!/bin/zsh' + sLineBreak +
    'rm -f -- "$0"' + sLineBreak;
  if not AWorkingDirectory.IsEmpty then
    LScript := LScript + 'cd -- ' + QuoteShellArgument(AWorkingDirectory) +
      ' || exit $?' + sLineBreak;
  if IsMacCommandName(ATarget) then
    LScript := LScript + 'if ! command -v -- ' +
      QuoteShellArgument(ATarget) + ' >/dev/null 2>&1; then' + sLineBreak +
      '  echo ' + QuoteShellArgument('QuickCorner: command not found: ' +
      ATarget) + ' >&2' + sLineBreak + '  exit 127' + sLineBreak +
      'fi' + sLineBreak;
  LScript := LScript + LCommand + sLineBreak;
  try
    TFile.WriteAllBytes(LLauncherPath, TEncoding.UTF8.GetBytes(LScript));
    LLauncherPathUTF8 := UTF8String(LLauncherPath);
    if ChangeFileMode(PAnsiChar(LLauncherPathUTF8),
      CUserExecutableFileMode) <> 0 then
    begin
      AError := 'Unable to make Terminal launcher executable';
      DeleteFile(LLauncherPath);
      Exit(False);
    end;
    Result := OpenMacTargetInTerminal(LLauncherPath, AError);
    if not Result then
      DeleteFile(LLauncherPath);
  except
    on E: Exception do
    begin
      AError := E.Message;
      DeleteFile(LLauncherPath);
      Result := False;
    end;
  end;
end;

function OpenMacTarget(const ATarget: string; out AError: string): Boolean;
var
  LURL: NSURL;
  LWorkspace: NSWorkspace;
begin
  AError := '';
  if ATarget.IsEmpty then
  begin
    AError := 'No target is configured';
    Exit(False);
  end;
  LURL := CreateTargetURL(ATarget);
  if LURL = nil then
  begin
    AError := 'Invalid target: ' + ATarget;
    Exit(False);
  end;
  LWorkspace := TNSWorkspace.Wrap(TNSWorkspace.OCClass.sharedWorkspace);
  Result := LWorkspace.openURL(LURL);
  if not Result then
    AError := 'Unable to open ' + ATarget;
end;

procedure NormalizeMacIcon(ABitmap: FMX.Graphics.TBitmap;
  ATargetSize: Integer);
const
  CAlphaThreshold = 8;
  CContentScale = 1.10;
var
  LBitmapData: TBitmapData;
  LBottom: Integer;
  LColor: Cardinal;
  LContentHeight: Integer;
  LContentWidth: Integer;
  LDestination: TRectF;
  LHeight: Single;
  LLeft: Integer;
  LNormalized: FMX.Graphics.TBitmap;
  LRight: Integer;
  LScale: Single;
  LSource: TRectF;
  LTop: Integer;
  LWidth: Single;
  X: Integer;
  Y: Integer;
begin
  if (ABitmap = nil) or ABitmap.IsEmpty or (ATargetSize <= 0) then
    Exit;
  LLeft := ABitmap.Width;
  LTop := ABitmap.Height;
  LRight := -1;
  LBottom := -1;
  if not ABitmap.Map(TMapAccess.Read, LBitmapData) then
    Exit;
  try
    for Y := 0 to ABitmap.Height - 1 do
      for X := 0 to ABitmap.Width - 1 do
      begin
        LColor := LBitmapData.GetPixel(X, Y);
        if ((LColor shr 24) and $FF) <= CAlphaThreshold then
          Continue;
        if X < LLeft then
          LLeft := X;
        if X > LRight then
          LRight := X;
        if Y < LTop then
          LTop := Y;
        if Y > LBottom then
          LBottom := Y;
      end;
  finally
    ABitmap.Unmap(LBitmapData);
  end;
  if (LRight < LLeft) or (LBottom < LTop) then
    Exit;
  LContentWidth := LRight - LLeft + 1;
  LContentHeight := LBottom - LTop + 1;
  LScale := ATargetSize * CContentScale / LContentWidth;
  if LContentHeight * LScale > ATargetSize * CContentScale then
    LScale := ATargetSize * CContentScale / LContentHeight;
  LWidth := LContentWidth * LScale;
  LHeight := LContentHeight * LScale;
  LSource := TRectF.Create(LLeft, LTop, LRight + 1, LBottom + 1);
  LDestination := TRectF.Create((ATargetSize - LWidth) / 2,
    (ATargetSize - LHeight) / 2, (ATargetSize + LWidth) / 2,
    (ATargetSize + LHeight) / 2);
  LNormalized := FMX.Graphics.TBitmap.Create(ATargetSize, ATargetSize);
  try
    if not LNormalized.Canvas.BeginScene then
      Exit;
    try
      LNormalized.Canvas.Clear(0);
      LNormalized.Canvas.DrawBitmap(ABitmap, LSource, LDestination, 1);
    finally
      LNormalized.Canvas.EndScene;
    end;
    ABitmap.Assign(LNormalized);
  finally
    LNormalized.Free;
  end;
end;

function LoadMacImage(AImage: NSImage; ABitmap: FMX.Graphics.TBitmap;
  ASize: CGFloat): Boolean;
var
  LData: NSData;
  LDataLength: NativeUInt;
  LImageRef: CGImageRef;
  LProposedRect: NSRect;
  LRepresentation: NSBitmapImageRep;
  LStream: TMemoryStream;
begin
  Result := False;
  if (AImage = nil) or (ABitmap = nil) then
    Exit;
  LProposedRect.origin.x := 0;
  LProposedRect.origin.y := 0;
  LProposedRect.size.width := ASize;
  LProposedRect.size.height := ASize;
  LImageRef := AImage.CGImageForProposedRect(@LProposedRect, nil, nil);
  if LImageRef = nil then
    Exit;
  LRepresentation := TNSBitmapImageRep.Wrap(
    TNSBitmapImageRep.Alloc.initWithCGImage(LImageRef));
  if LRepresentation = nil then
    Exit;
  try
    LData := LRepresentation.representationUsingType(NSPNGFileType, nil);
    if (LData = nil) or (LData.length = 0) then
      Exit;
    LDataLength := LData.length;
    LStream := TMemoryStream.Create;
    try
      LStream.SetSize(Int64(LDataLength));
      System.Move(LData.bytes^, LStream.Memory^, LDataLength);
      LStream.Position := 0;
      ABitmap.LoadFromStream(LStream);
      NormalizeMacIcon(ABitmap, Round(ASize));
      Result := not ABitmap.IsEmpty;
    finally
      LStream.Free;
    end;
  finally
    LRepresentation.release;
  end;
end;

{$ENDIF}

function AcquireSingleInstance: Boolean;
{$IFDEF MSWINDOWS}
var
  LAttempt: Integer;
  LInstanceTag: string;
  LLastError: Cardinal;
  LMutexName: string;
  LRunningWindow: HWND;
{$ENDIF}
{$IFDEF MACOS}
var
  LLockPath: string;
  LName: NSString;
{$ENDIF}
begin
{$IFDEF MSWINDOWS}
  if GInstanceMutex <> 0 then
    Exit(True);
  LInstanceTag := CWindowsInstanceTag;
  LMutexName := 'Local\' + CWindowsInstanceTag;
  GInstanceMutex := CreateMutex(nil, False, PChar(LMutexName));
  LLastError := GetLastError;
  if GInstanceMutex = 0 then
    RaiseLastOSError;
  Result := LLastError <> ERROR_ALREADY_EXISTS;
  if not Result then
  begin
    CloseHandle(GInstanceMutex);
    GInstanceMutex := 0;
    for LAttempt := 1 to 20 do
    begin
      LRunningWindow := Winapi.Windows.FindWindow('TPUtilWindow',
        PChar(LInstanceTag));
      if IsWindow(LRunningWindow) then
        Break;
      Sleep(50);
    end;
    if IsWindow(LRunningWindow) then
      PostMessage(LRunningWindow, WM_QUICKCORNER_SECOND_INSTANCE, 0, 0);
    Exit;
  end;
  GMessageHandler := TWindowsMessageHandler.Create;
  GInstanceWindow := AllocateHWnd(GMessageHandler.InstanceWndProc);
  Winapi.Windows.SetWindowText(GInstanceWindow, PChar(LInstanceTag));
{$ENDIF}
{$IFDEF MACOS}
  if GInstanceLock <> nil then
    Exit(True);
  RegisterActivationNotification;
  LLockPath := TPath.Combine(TPath.GetTempPath,
    'com.gale.quickcorner.instance.lock');
  if FileExists(LLockPath) then
    GInstanceLock := TFileStream.Create(LLockPath,
      fmOpenReadWrite or fmShareDenyNone)
  else
    GInstanceLock := TFileStream.Create(LLockPath,
      fmCreate or fmShareDenyNone);
  Result := flock(GInstanceLock.Handle,
    CLockExclusive or CLockNonBlocking) = 0;
  if Result then
    Exit;

  FreeAndNil(GInstanceLock);
  UnregisterActivationNotification;
  GNotificationCenter := DistributedNotificationCenter;
  LName := StrToNSStr(CActivationNotification);
  CFNotificationCenterPostNotification(GNotificationCenter,
    CFStringRef((LName as ILocalObject).GetObjectID), nil, nil, True);
  GNotificationCenter := nil;
{$ENDIF}
end;

procedure SetOnSecondInstance(AValue: TNotifyEvent);
begin
  GOnSecondInstance := AValue;
  if GPendingSecondInstance and Assigned(GOnSecondInstance) then
  begin
    GPendingSecondInstance := False;
    GOnSecondInstance(nil);
  end;
end;

procedure SetOnApplicationReopen(AValue: TNotifyEvent);
{$IFDEF MACOS}
var
  LApplication: NSApplication;
  LDelegate: NSApplicationDelegate;
  LDelegateClass: Pointer;
{$ENDIF}
begin
{$IFDEF MACOS}
  GOnApplicationReopen := AValue;
  if not Assigned(GOnApplicationReopen) then
    Exit;
  LApplication := TNSApplication.Wrap(
    TNSApplication.OCClass.sharedApplication);
  LDelegate := LApplication.delegate;
  if LDelegate = nil then
    Exit;
  LDelegateClass := object_getClass(
    (LDelegate as ILocalObject).GetObjectID);
  class_addMethod(LDelegateClass,
    sel_getUid('applicationShouldHandleReopen:hasVisibleWindows:'),
    @ApplicationShouldHandleReopen, 'B@:@B');
{$ENDIF}
end;

procedure SetOnApplicationTerminating(const AValue: TProc);
{$IFDEF MACOS}
var
  LCenter: NSNotificationCenter;
  LName: NSString;
{$ENDIF}
begin
{$IFDEF MACOS}
  LCenter := TNSNotificationCenter.Wrap(
    TNSNotificationCenter.OCClass.defaultCenter);
  if GApplicationTerminationHandler <> nil then
  begin
    LCenter.removeObserver(GApplicationTerminationHandler.GetObjectID);
    FreeAndNil(GApplicationTerminationHandler);
  end;
  if not Assigned(AValue) then
    Exit;
  GApplicationTerminationHandler :=
    TApplicationTerminationHandler.Create(AValue);
  LName := StrToNSStr('NSApplicationWillTerminateNotification');
  LCenter.addObserver(GApplicationTerminationHandler.GetObjectID,
    sel_getUid('applicationWillTerminate:'),
    (LName as ILocalObject).GetObjectID, nil);
  LName := StrToNSStr('NSApplicationDidChangeScreenParametersNotification');
  LCenter.addObserver(GApplicationTerminationHandler.GetObjectID,
    sel_getUid('applicationDidChangeScreenParameters:'),
    (LName as ILocalObject).GetObjectID, nil);
{$ENDIF}
end;

procedure ReleaseDesktopResources;
begin
  SetOnApplicationReopen(nil);
  SetOnApplicationTerminating(nil);
  SetOnSecondInstance(nil);
{$IFDEF MSWINDOWS}
  if GInstanceWindow <> 0 then
  begin
    DeallocateHWnd(GInstanceWindow);
    GInstanceWindow := 0;
  end;
  FreeAndNil(GMessageHandler);
  if GInstanceMutex <> 0 then
  begin
    CloseHandle(GInstanceMutex);
    GInstanceMutex := 0;
  end;
{$ENDIF}
{$IFDEF MACOS}
  UnregisterActivationNotification;
  if GInstanceLock <> nil then
  begin
    flock(GInstanceLock.Handle, CLockUnlock);
    FreeAndNil(GInstanceLock);
  end;
{$ENDIF}
end;

procedure ActivateForm(AForm: TForm);
{$IFDEF MSWINDOWS}
var
  LForegroundWindow: HWND;
  LForegroundThread: Cardinal;
  LCurrentThread: Cardinal;
{$ENDIF}
{$IFDEF MACOS}
var
  LApplication: NSApplication;
  LWindow: NSWindow;
{$ENDIF}
begin
  if AForm = nil then
    Exit;
{$IFDEF MSWINDOWS}
  LForegroundWindow := GetForegroundWindow;
  LCurrentThread := GetCurrentThreadId;
  LForegroundThread := GetWindowThreadProcessId(LForegroundWindow, nil);
  if (LForegroundThread > 0) and (LForegroundThread <> LCurrentThread) then
  begin
    AttachThreadInput(LCurrentThread, LForegroundThread, True);
    try
      AForm.Show;
      AForm.Activate;
    finally
      AttachThreadInput(LCurrentThread, LForegroundThread, False);
    end;
  end
  else
  begin
    AForm.Show;
    AForm.Activate;
  end;
{$ENDIF}
{$IFDEF MACOS}
  LApplication := TNSApplication.Wrap(TNSApplication.OCClass.sharedApplication);
  LApplication.activateIgnoringOtherApps(True);
  AForm.Show;
  AForm.BringToFront;
  AForm.Activate;
  LWindow := WindowHandleToPlatform(AForm.Handle).Wnd;
  if LWindow <> nil then
    LWindow.makeKeyAndOrderFront(nil);
{$ENDIF}
end;

function GetPointerPosition(out AMousePos: TPointF): Boolean;
{$IFDEF MSWINDOWS}
var
  LMousePos: TPoint;
{$ENDIF}
begin
{$IFDEF MSWINDOWS}
  Result := GetCursorPos(LMousePos);
  if Result then
    AMousePos := TPointF.Create(LMousePos);
{$ELSE}
  AMousePos := Screen.MousePos;
  Result := True;
{$ENDIF}
end;

procedure PlacePopupFormNearOwner(APopupForm, AOwnerForm: TForm);
var
  LLeft: Single;
  LTop: Single;
  LWorkarea: TRectF;
begin
  if APopupForm = nil then
    Exit;
  if AOwnerForm <> nil then
  begin
    LLeft := AOwnerForm.Left - APopupForm.Width / 2;
    LTop := AOwnerForm.Top - APopupForm.Height / 2;
    LWorkarea := GetDisplayWorkarea(Screen.DisplayFromForm(AOwnerForm));
  end
  else
  begin
    LLeft := APopupForm.Left;
    LTop := APopupForm.Top;
    LWorkarea := GetDisplayWorkarea(Screen.DisplayFromPoint(Screen.MousePos));
  end;
  if LLeft + APopupForm.Width > LWorkarea.Right then
    LLeft := LWorkarea.Right - APopupForm.Width;
  if LTop + APopupForm.Height > LWorkarea.Bottom then
    LTop := LWorkarea.Bottom - APopupForm.Height;
  if LLeft < LWorkarea.Left then
    LLeft := LWorkarea.Left;
  if LTop < LWorkarea.Top then
    LTop := LWorkarea.Top;
  APopupForm.Left := Round(LLeft);
  APopupForm.Top := Round(LTop);
end;

function GetDisplayUnderMouse(out AMousePos: TPointF;
  out ADisplayBounds: TRectF): TDisplay;
{$IFDEF MSWINDOWS}
var
  I: Integer;
  LBounds: TRect;
  LMousePos: TPoint;
{$ENDIF}
begin
{$IFDEF MSWINDOWS}
  if GetCursorPos(LMousePos) then
  begin
    for I := 0 to Screen.DisplayCount - 1 do
    begin
      LBounds := Screen.Displays[I].PhysicalBounds;
      if (LMousePos.X >= LBounds.Left) and (LMousePos.X < LBounds.Right) and
        (LMousePos.Y >= LBounds.Top) and (LMousePos.Y < LBounds.Bottom) then
      begin
        Result := Screen.Displays[I];
        AMousePos := TPointF.Create(LMousePos);
        ADisplayBounds := TRectF.Create(Result.PhysicalBounds);
        Exit;
      end;
    end;
  end;
{$ENDIF}
  AMousePos := Screen.MousePos;
  Result := Screen.DisplayFromPoint(AMousePos);
  ADisplayBounds := Result.Bounds;
end;

function TryMoveFormToDisplayCorner(AForm: TForm; const ADisplay: TDisplay;
  AAlignRight, AAlignBottom: Boolean; const AMargins: TRectF): Boolean;
{$IFDEF MSWINDOWS}
var
  LHeight: Integer;
  LLeft: Integer;
  LMarginBottom: Integer;
  LMarginLeft: Integer;
  LMarginRight: Integer;
  LMarginTop: Integer;
  LTop: Integer;
  LWidth: Integer;
  LWorkarea: TRect;
{$ENDIF}
begin
{$IFDEF MSWINDOWS}
  LWorkarea := ADisplay.PhysicalWorkarea;
  LWidth := Round(AForm.Width * ADisplay.Scale);
  LHeight := Round(AForm.Height * ADisplay.Scale);
  LMarginLeft := Round(AMargins.Left * ADisplay.Scale);
  LMarginTop := Round(AMargins.Top * ADisplay.Scale);
  LMarginRight := Round(AMargins.Right * ADisplay.Scale);
  LMarginBottom := Round(AMargins.Bottom * ADisplay.Scale);
  if AAlignRight then
    LLeft := LWorkarea.Right - LWidth + LMarginRight
  else
    LLeft := LWorkarea.Left - LMarginLeft;
  if AAlignBottom then
    LTop := LWorkarea.Bottom - LHeight + LMarginBottom
  else
    LTop := LWorkarea.Top - LMarginTop;
  if LLeft + LMarginLeft < LWorkarea.Left then
    LLeft := LWorkarea.Left - LMarginLeft;
  if LLeft + LWidth - LMarginRight > LWorkarea.Right then
    LLeft := LWorkarea.Right - LWidth + LMarginRight;
  if LTop + LMarginTop < LWorkarea.Top then
    LTop := LWorkarea.Top - LMarginTop;
  if LTop + LHeight - LMarginBottom > LWorkarea.Bottom then
    LTop := LWorkarea.Bottom - LHeight + LMarginBottom;
  Result := SetWindowPos(FmxHandleToHWND(AForm.Handle), 0, LLeft, LTop,
    LWidth, LHeight, SWP_NOACTIVATE or SWP_NOZORDER);
{$ELSE}
  Result := False;
{$ENDIF}
end;

function GetUserHomePath: string;
begin
{$IFDEF MSWINDOWS}
  Result := GetEnvironmentVariable('USERPROFILE');
  if Result = '' then
    Result := TPath.GetHomePath;
{$ENDIF}
{$IFDEF MACOS}
  Result := TPath.GetHomePath;
{$ENDIF}
end;

function ExpandPath(const APath: string): string;
{$IFDEF MSWINDOWS}
var
  LRequired: Cardinal;
{$ENDIF}
begin
{$IFDEF MSWINDOWS}
  LRequired := ExpandEnvironmentStrings(PChar(APath), nil, 0);
  if LRequired = 0 then
    Exit(APath);
  SetLength(Result, LRequired - 1);
  if LRequired > 1 then
    ExpandEnvironmentStrings(PChar(APath), PChar(Result), LRequired);
{$ENDIF}
{$IFDEF MACOS}
  Result := ExpandMacEnvironmentVariables(APath);
  if Result = '~' then
    Exit(TPath.GetHomePath);
  if Result.StartsWith('~/') then
    Result := TPath.Combine(TPath.GetHomePath, Result.Substring(2));
{$ENDIF}
end;

function ResolveLaunchTarget(const ATarget: string; out AResolvedTarget,
  AArguments: string): Boolean;
{$IFDEF MSWINDOWS}
var
  LComResult: HRESULT;
  LItem: IShellItem;
  LParsingName: string;
  LParsingTarget: string;
{$ENDIF}
begin
  AResolvedTarget := ATarget;
  AArguments := '';
{$IFDEF MSWINDOWS}
  AResolvedTarget := AResolvedTarget.Trim;
  LComResult := CoInitialize(nil);
  try
    Result := TryGetWindowsApplicationItem(AResolvedTarget, LParsingName,
      LItem);
    if not Result then
      Exit;
    if TryGetWindowsStringProperty(LParsingName,
      PKEY_Link_TargetParsingPath, LParsingTarget) then
      AResolvedTarget := LParsingTarget
    else
      AResolvedTarget := LParsingName;
    TryGetWindowsStringProperty(LParsingName, PKEY_Link_Arguments,
      AArguments);
  finally
    if Succeeded(LComResult) then
      CoUninitialize;
  end;
{$ELSE}
  Result := False;
{$ENDIF}
end;

function NormalizeLaunchTarget(const ATarget: string): string;
var
  LArguments: string;
begin
  ResolveLaunchTarget(ATarget, Result, LArguments);
end;

function GetTargetDisplayName(const ATarget: string): string;
{$IFDEF MSWINDOWS}
var
  LComResult: HRESULT;
  LItem: IShellItem;
  LName: PWideChar;
  LParsingName: string;
{$ENDIF}
{$IFDEF MACOS}
var
  LDisplayName: NSString;
  LFileManager: NSFileManager;
{$ENDIF}
begin
  Result := TPath.GetFileNameWithoutExtension(ATarget);
  if Result.IsEmpty then
    Result := ATarget;
{$IFDEF MSWINDOWS}
  LComResult := CoInitialize(nil);
  try
    if not TryGetWindowsApplicationItem(ATarget, LParsingName, LItem) then
      Exit;
    LName := nil;
    if Failed(LItem.GetDisplayName(SIGDN_NORMALDISPLAY, LName)) then
      Exit;
    try
      Result := LName;
    finally
      CoTaskMemFree(LName);
    end;
  finally
    if Succeeded(LComResult) then
      CoUninitialize;
  end;
{$ENDIF}
{$IFDEF MACOS}
  if not (FileExists(ATarget) or DirectoryExists(ATarget)) then
    Exit;
  LFileManager := TNSFileManager.Wrap(
    TNSFileManager.OCClass.defaultManager);
  LDisplayName := LFileManager.displayNameAtPath(StrToNSStr(ATarget));
  if LDisplayName <> nil then
    Result := TPath.GetFileNameWithoutExtension(NSStrToStr(LDisplayName));
{$ENDIF}
end;

function GetDisplayWorkarea(const ADisplay: TDisplay): TRectF;
begin
  Result := ADisplay.Workarea;
{$IFDEF MACOS}
  try
    TryGetMacDisplayWorkarea(ADisplay, Result);
  except
    Result := ADisplay.Workarea;
  end;
{$ENDIF}
end;

function Launch(const ARequest: TLaunchRequest; out AError: string): Boolean;
{$IFDEF MSWINDOWS}
var
  LExecuteInfo: TShellExecuteInfo;
  LTarget: string;
  LArguments: string;
  LDefaultArguments: string;
  LResolvedTarget: string;
  LWorkingDirectory: string;
  LVerb: PChar;
{$ENDIF}
{$IFDEF MACOS}
var
  LArguments: TArray<string>;
  LTarget: string;
  LTargetUTF8: UTF8String;
  LWorkingDirectory: string;
{$ENDIF}
begin
{$IFDEF MSWINDOWS}
  AError := '';
  LTarget := ExpandPath(ARequest.Target);
  LArguments := ExpandPath(ARequest.Arguments);
  if ResolveLaunchTarget(LTarget, LResolvedTarget, LDefaultArguments) then
  begin
    LTarget := LResolvedTarget;
    if LArguments.IsEmpty then
      LArguments := ExpandPath(LDefaultArguments);
  end;
  LWorkingDirectory := ExpandPath(ARequest.WorkingDirectory);
  if LTarget.StartsWith(CWindowsAppTargetPrefix, True) then
    Exit(LaunchWindowsApplication(LTarget, LArguments,
      ARequest.RunAsAdministrator, AError));
  FillChar(LExecuteInfo, SizeOf(LExecuteInfo), 0);
  LExecuteInfo.cbSize := SizeOf(LExecuteInfo);
  LExecuteInfo.fMask := SEE_MASK_NOCLOSEPROCESS;
  if ARequest.RunAsAdministrator then
    LVerb := 'runas'
  else
    LVerb := 'open';
  LExecuteInfo.lpVerb := LVerb;
  LExecuteInfo.lpFile := PChar(LTarget);
  LExecuteInfo.lpParameters := PChar(LArguments);
  LExecuteInfo.lpDirectory := PChar(LWorkingDirectory);
  LExecuteInfo.nShow := SW_SHOWNORMAL;
  Result := ShellExecuteEx(@LExecuteInfo);
  if not Result then
    AError := SysErrorMessage(GetLastError);
  if LExecuteInfo.hProcess <> 0 then
    CloseHandle(LExecuteInfo.hProcess);
{$ENDIF}
{$IFDEF MACOS}
  AError := '';
  if ARequest.RunAsAdministrator then
  begin
    AError := 'Run as administrator is not supported on macOS';
    Exit(False);
  end;
  LTarget := ExpandPath(ARequest.Target.Trim);
  if LTarget.IsEmpty then
  begin
    AError := 'No target is configured';
    Exit(False);
  end;
  if not ParseCommandLineArguments(ARequest.Arguments, LArguments, AError) then
    Exit(False);
  LWorkingDirectory := ExpandPath(ARequest.WorkingDirectory.Trim);
  if DirectoryExists(LTarget) and
    SameText(ExtractFileExt(ExcludeTrailingPathDelimiter(LTarget)), '.app') then
    Exit(LaunchMacApplication(LTarget, LArguments,
      ARequest.ForceNewInstance, AError));
  LTargetUTF8 := UTF8String(LTarget);
  if FileExists(LTarget) and
    (HasFileAccess(PAnsiChar(LTargetUTF8), CExecutePermission) = 0) then
    Exit(LaunchMacConsoleTarget(LTarget, LWorkingDirectory, LArguments,
      AError));
  if not FileExists(LTarget) and IsMacCommandName(LTarget) then
    Exit(LaunchMacConsoleTarget(LTarget, LWorkingDirectory, LArguments,
      AError));
  if Length(LArguments) > 0 then
  begin
    AError := 'Arguments require an application or executable target';
    Exit(False);
  end;
  Result := OpenMacTarget(LTarget, AError);
{$ENDIF}
end;

function OpenExternal(const ATarget: string; out AError: string): Boolean;
begin
{$IFDEF MSWINDOWS}
  AError := '';
  Result := ShellExecute(0, 'open', PChar(ExpandPath(ATarget)), nil, nil,
    SW_SHOWNORMAL) > 32;
  if not Result then
    AError := 'Unable to open ' + ATarget;
{$ENDIF}
{$IFDEF MACOS}
  Result := OpenMacTarget(ExpandPath(ATarget.Trim), AError);
{$ENDIF}
end;

function RevealFile(const AFileName: string; out AError: string): Boolean;
{$IFDEF MSWINDOWS}
var
  LParameters: string;
{$ENDIF}
{$IFDEF MACOS}
var
  LPath: string;
  LURL: NSURL;
  LURLs: NSMutableArray;
  LWorkspace: NSWorkspace;
{$ENDIF}
begin
{$IFDEF MSWINDOWS}
  AError := '';
  LParameters := '/select,"' + ExpandPath(AFileName) + '"';
  Result := ShellExecute(0, 'open', 'explorer.exe', PChar(LParameters), nil,
    SW_SHOWNORMAL) > 32;
  if not Result then
    AError := 'Unable to reveal ' + AFileName;
{$ENDIF}
{$IFDEF MACOS}
  AError := '';
  LPath := ExpandPath(AFileName.Trim);
  if not (FileExists(LPath) or DirectoryExists(LPath)) then
  begin
    AError := 'Target does not exist: ' + LPath;
    Exit(False);
  end;
  LURLs := nil;
  try
    try
      LURL := TNSURL.Wrap(TNSURL.OCClass.fileURLWithPath(StrToNSStr(LPath)));
      LURLs := TNSMutableArray.Create;
      LURLs.addObject((LURL as ILocalObject).GetObjectID);
      LWorkspace := TNSWorkspace.Wrap(TNSWorkspace.OCClass.sharedWorkspace);
      LWorkspace.activateFileViewerSelectingURLs(LURLs);
      Result := True;
    except
      on E: Exception do
      begin
        AError := E.Message;
        Result := False;
      end;
    end;
  finally
    if LURLs <> nil then
      LURLs.release;
  end;
{$ENDIF}
end;

function OpenDirectory(const ADirectory: string; out AError: string): Boolean;
{$IFDEF MACOS}
var
  LDirectory: string;
{$ENDIF}
begin
{$IFDEF MSWINDOWS}
  Result := OpenExternal(ExpandPath(ADirectory), AError);
{$ENDIF}
{$IFDEF MACOS}
  LDirectory := ExpandPath(ADirectory.Trim);
  if not DirectoryExists(LDirectory) then
  begin
    AError := 'Directory does not exist: ' + LDirectory;
    Exit(False);
  end;
  Result := OpenMacTarget(LDirectory, AError);
{$ENDIF}
end;

function ResolveShortcut(const AShortcut: string; out ATarget, AArguments,
  AWorkingDirectory, AIconFile: string; out AIconIndex: Integer): Boolean;
{$IFDEF MSWINDOWS}
var
  LLink: IShellLink;
  LStorage: IPersistFile;
  LFileData: TWin32FindData;
  LBuffer: array [0 .. MAX_PATH] of Char;
  LComResult: HRESULT;
{$ENDIF}
begin
  ATarget := '';
  AArguments := '';
  AWorkingDirectory := '';
  AIconFile := '';
  AIconIndex := 0;
{$IFDEF MSWINDOWS}
  LComResult := CoInitialize(nil);
  try
    Result := Succeeded(CoCreateInstance(CLSID_ShellLink, nil,
      CLSCTX_INPROC_SERVER, IShellLink, LLink));
    if not Result then
      Exit;
    Result := Succeeded(LLink.QueryInterface(IPersistFile, LStorage));
    if not Result then
      Exit;
    Result := Succeeded(LStorage.Load(PWideChar(AShortcut), STGM_READ));
    if not Result then
      Exit;
    Result := Succeeded(LLink.Resolve(GetActiveWindow, SLR_NOUPDATE));
    if not Result then
      Exit;
    if Succeeded(LLink.GetPath(LBuffer, Length(LBuffer), LFileData,
      SLGP_UNCPRIORITY)) then
      ATarget := LBuffer;
    if ATarget.IsEmpty then
      TryGetWindowsShortcutParsingTarget(AShortcut, ATarget);
    if Succeeded(LLink.GetArguments(LBuffer, Length(LBuffer))) then
      AArguments := LBuffer;
    if Succeeded(LLink.GetWorkingDirectory(LBuffer, Length(LBuffer))) then
      AWorkingDirectory := LBuffer;
    if Succeeded(LLink.GetIconLocation(LBuffer, Length(LBuffer),
      AIconIndex)) then
      AIconFile := LBuffer;
  finally
    if Succeeded(LComResult) then
      CoUninitialize;
  end;
{$ENDIF}
{$IFDEF MACOS}
  Result := False;
{$ENDIF}
end;

function LoadAssociatedFileIcon(const AFileName: string;
  ABitmap: FMX.Graphics.TBitmap; const AIconFile: string;
  AIconIndex: Integer): Boolean;
{$IFDEF MSWINDOWS}
var
  LHandle: HICON;
  LIcon: TIcon;
  LIconIndex: Word;
  LIconPath: string;
  LAssociatedPath: array [0 .. MAX_PATH] of Char;
  LSmallHandle: HICON;
  LTempFile: string;
{$ENDIF}
{$IFDEF MACOS}
var
  LImage: NSImage;
  LWorkspace: NSWorkspace;
{$ENDIF}
begin
  Result := False;
{$IFDEF MSWINDOWS}
  if ABitmap = nil then
    Exit;
  LHandle := 0;
  LSmallHandle := 0;
  if not FileExists(AFileName) then
  begin
    LHandle := ExtractShellTargetIcon(AFileName);
    if LHandle = 0 then
      Exit;
  end;
  LIconPath := ExpandPath(AIconFile);
  if not LIconPath.IsEmpty and FileExists(LIconPath) then
  begin
    ExtractIconEx(PChar(LIconPath), AIconIndex, LHandle, LSmallHandle, 1);
    if LHandle = 0 then
    begin
      LHandle := LSmallHandle;
      LSmallHandle := 0;
    end;
    if LSmallHandle <> 0 then
      DestroyIcon(LSmallHandle);
  end;
  if LHandle = 0 then
  begin
    LIconIndex := 0;
    FillChar(LAssociatedPath, SizeOf(LAssociatedPath), 0);
    StrPLCopy(LAssociatedPath, AFileName, High(LAssociatedPath));
    LHandle := ExtractAssociatedIcon(HInstance, LAssociatedPath, LIconIndex);
  end;
  if LHandle = 0 then
    Exit;
  LTempFile := TPath.Combine(TPath.GetTempPath,
    'QuickCorner-' + IntToHex(GetTickCount64, 16) + '.ico');
  LIcon := TIcon.Create;
  try
    LIcon.Handle := LHandle;
    LHandle := 0;
    LIcon.SaveToFile(LTempFile);
    ABitmap.LoadFromFile(LTempFile);
    Result := not ABitmap.IsEmpty;
  finally
    LIcon.Free;
    if LHandle <> 0 then
      DestroyIcon(LHandle);
    System.SysUtils.DeleteFile(LTempFile);
  end;
{$ENDIF}
{$IFDEF MACOS}
  if (ABitmap = nil) or
    not (FileExists(AFileName) or DirectoryExists(AFileName)) then
    Exit;
  try
    LWorkspace := TNSWorkspace.Wrap(TNSWorkspace.OCClass.sharedWorkspace);
    LImage := LWorkspace.iconForFile(StrToNSStr(AFileName));
    Result := LoadMacImage(LImage, ABitmap, 48);
  except
    Result := False;
  end;
{$ENDIF}
end;

function LoadIconFile(const AFileName: string;
  ABitmap: FMX.Graphics.TBitmap): Boolean;
begin
  Result := False;
  if (ABitmap = nil) or not FileExists(AFileName) then
    Exit;
  ABitmap.LoadFromFile(AFileName);
{$IFDEF MACOS}
  if SameText(ExtractFileExt(AFileName), '.icns') then
    NormalizeMacIcon(ABitmap, 48);
{$ENDIF}
  Result := not ABitmap.IsEmpty;
end;

end.
