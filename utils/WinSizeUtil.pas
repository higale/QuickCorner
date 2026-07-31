{
  无标题窗口size控制
  v0.6
  by gale 2026-05-15
}
unit WinSizeUtil;

interface

uses
  System.SysUtils, System.Math, System.Types, System.UITypes, System.Classes, System.Variants,
  FMX.Types, FMX.Controls, FMX.Forms, FMX.Graphics, FMX.Dialogs,
  FMX.Controls.Presentation, FMX.StdCtrls, FMX.Objects, FMX.Edit
{$IFDEF MACOS}
    , Macapi.ObjectiveC, Macapi.ObjCRuntime, Macapi.AppKit, Macapi.CocoaTypes, FMX.Platform.Mac
{$ENDIF}
    ;

type

  TWinSizeHelper = class(TComponent)
  private const
    c_CheckWidth = 5;
  private type
    TSizeType = (stNone, stLeft, stLeftTop, stTop, stRightTop, stRight, stRightBottom, stBottom, stLeftBottom);
  private
    FForm: TForm;
    FControl: TControl;
    FTitleBar: TControl;
    FSizeType: TSizeType;
    FCanMaximized: Boolean;
  private
    FOldMouseDown: TMouseEvent;
    FOldMouseUp: TMouseEvent;
    FOldMouseLeave: TNotifyEvent;
    FOldMouseMove: TMouseMoveEvent;
    FOldRectF: TRectF;
    FOldCursor: TCursor;
    FOldAutoCapture: Boolean;
    procedure MouseDown(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Single);
    procedure MouseUp(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Single);
    procedure MouseMove(Sender: TObject; Shift: TShiftState; X, Y: Single);
    procedure MouseLeave(Sender: TObject);
    procedure RestoreControlled;
  public
    property CanMaximized: Boolean read FCanMaximized write FCanMaximized;
  private
    FOldMouseDown_TitleBar: TMouseEvent;
    FOldMouseMove_TitleBar: TMouseMoveEvent;
    FOldDBClick_TitleBar: TNotifyEvent;
    FOldAutoCapture_TitleBar: Boolean;
    FDragPending: Boolean;
    procedure RestoreTitleBar;
    procedure TitleBarMouseMove(Sender: TObject; Shift: TShiftState; X, Y: Single);
    procedure TitleBarMouseDown(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Single);
    procedure TitleBarDblClick(Sender: TObject);
  private
    function CalcSizeType(X, Y: Single): TSizeType;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    procedure Notification(AComponent: TComponent;
      Operation: TOperation); override;
    procedure SetControlled(AValue: TControl);
    procedure SetTitleBar(AValue: TControl);
    /// <summary>切换窗口最大化/还原（跨平台）</summary>
    procedure Zoom;
    /// <summary>最小化窗口到任务栏/Dock（跨平台）</summary>
    procedure Miniaturize;
  end;

implementation

{$IFDEF MACOS}


type
  NSWindowEx = interface(NSWindow)
    procedure performWindowDragWithEvent(theEvent: NSEvent); cdecl;
    function collectionBehavior: NSUInteger; cdecl;
    procedure setCollectionBehavior(behavior: NSUInteger); cdecl;
    procedure toggleFullScreen(Sender: Pointer); cdecl;
  end;

  TNSWindowEx = class(TOCGenericImport<NSWindowClass, NSWindowEx>)
  end;

const
  libobjc = '/usr/lib/libobjc.dylib';

function class_replaceMethod(cls: Pointer; name: SEL; imp: Pointer; Types: MarshaledAString): Pointer; cdecl;
  external libobjc name _PU + 'class_replaceMethod';

{$ENDIF}

{$IFDEF MACOS}


var
  GAcceptsFirstMousePatched: Boolean = False;

  // FMX 的 NSView 默认 acceptsFirstMouse: 返回 NO，导致非激活窗口的首次点击仅用于激活，
  // 不会派发到上层 MouseDown。这里通过 objc runtime 替换该方法返回 YES，使非激活窗口的
  // 首次 mouseDown 也能正常派发，从而能立即触发我们的原生窗口拖动逻辑。
function FMXView_AcceptsFirstMouse(self: Pointer; _cmd: SEL; theEvent: Pointer): Boolean; cdecl;
begin
  Result := True;
end;

procedure PatchAcceptsFirstMouse(AContentView: Pointer);
var
  LClass: Pointer;
begin
  if GAcceptsFirstMousePatched or (AContentView = nil) then
    Exit;
  LClass := object_getClass(AContentView);
  if LClass = nil then
    Exit;
  // 类型编码：c@:@  => BOOL(self, _cmd, NSEvent*)
  class_replaceMethod(LClass, sel_getUid('acceptsFirstMouse:'), @FMXView_AcceptsFirstMouse, MarshaledAString(AnsiString('c@:@')));
  GAcceptsFirstMousePatched := True;
end;

function GetNSWindowFromForm(AForm: TForm): NSWindow;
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

procedure PerformNativeWindowDrag(AForm: TForm);
var
  LWindow: NSWindow;
  LWindowEx: NSWindowEx;
  LApp: NSApplication;
  LEvent: NSEvent;
begin
  LWindow := GetNSWindowFromForm(AForm);
  if LWindow = nil then
    Exit;
  LApp := TNSApplication.Wrap(TNSApplication.OCClass.sharedApplication);
  LEvent := LApp.currentEvent;
  if LEvent = nil then
    Exit;
  LWindowEx := TNSWindowEx.Wrap((LWindow as ILocalObject).GetObjectID);
  LWindowEx.performWindowDragWithEvent(LEvent);
end;

{$ENDIF}

{ TWinSizeHelper }

procedure TWinSizeHelper.Zoom;
begin
{$IFDEF MSWINDOWS}
  if FForm.WindowState = TWindowState.wsMaximized then
    FForm.WindowState := TWindowState.wsNormal
  else
    FForm.WindowState := TWindowState.wsMaximized;
{$ENDIF}
{$IFDEF MACOS}
  var
  LWnd := WindowHandleToPlatform(FForm.Handle).Wnd;
  LWnd.setStyleMask(LWnd.styleMask or 8); // NSResizableWindowMask
  LWnd.Zoom(nil);
{$ENDIF}
end;

procedure TWinSizeHelper.Miniaturize;
begin
{$IFDEF MSWINDOWS}
  FForm.WindowState := TWindowState.wsMinimized;
{$ENDIF}
{$IFDEF MACOS}
  var
  LWnd := WindowHandleToPlatform(FForm.Handle).Wnd;
  LWnd.setStyleMask(LWnd.styleMask or 4); // NSMiniaturizableWindowMask
  LWnd.Miniaturize(nil);
{$ENDIF}
end;

constructor TWinSizeHelper.Create(AOwner: TComponent);
begin
  inherited;
  FForm := nil;
  FSizeType := stNone;
  FCanMaximized := False;
end;

destructor TWinSizeHelper.Destroy;
begin
  RestoreTitleBar;
  RestoreControlled;
  inherited;
end;

procedure TWinSizeHelper.Notification(AComponent: TComponent;
  Operation: TOperation);
begin
  inherited;
  if Operation <> opRemove then
    Exit;
  if AComponent = FControl then
  begin
    FControl := nil;
    FSizeType := stNone;
  end;
  if AComponent = FTitleBar then
  begin
    FTitleBar := nil;
    FDragPending := False;
  end;
  if (FControl = nil) and (FTitleBar = nil) then
    FForm := nil;
end;

procedure TWinSizeHelper.RestoreControlled;
var
  LControl: TControl;
begin
  LControl := FControl;
  FControl := nil;
  FSizeType := stNone;
  if LControl = nil then
  begin
    if FTitleBar = nil then
      FForm := nil;
    Exit;
  end;
  LControl.RemoveFreeNotification(Self);
  LControl.OnMouseDown := FOldMouseDown;
  LControl.OnMouseUp := FOldMouseUp;
  LControl.OnMouseMove := FOldMouseMove;
  LControl.OnMouseLeave := FOldMouseLeave;
  LControl.Cursor := FOldCursor;
  LControl.AutoCapture := FOldAutoCapture;
  if FTitleBar = nil then
    FForm := nil;
end;

procedure TWinSizeHelper.RestoreTitleBar;
var
  LTitleBar: TControl;
begin
  LTitleBar := FTitleBar;
  FTitleBar := nil;
  FDragPending := False;
  if LTitleBar = nil then
  begin
    if FControl = nil then
      FForm := nil;
    Exit;
  end;
  LTitleBar.RemoveFreeNotification(Self);
  LTitleBar.OnMouseDown := FOldMouseDown_TitleBar;
  LTitleBar.OnMouseMove := FOldMouseMove_TitleBar;
  LTitleBar.OnDblClick := FOldDBClick_TitleBar;
  LTitleBar.AutoCapture := FOldAutoCapture_TitleBar;
  if FControl = nil then
    FForm := nil;
end;

function TWinSizeHelper.CalcSizeType(X, Y: Single): TSizeType;
var
  Width, Height: Single;
begin
  Width := FControl.Width;
  Height := FControl.Height;
  if (X < c_CheckWidth * 3) and (Y < c_CheckWidth * 3) then
    Result := stLeftTop
  else if (X > Width - c_CheckWidth * 3) and (Y < c_CheckWidth * 3) then
    Result := stRightTop
  else if (X > Width - c_CheckWidth * 3) and (Y > Height - c_CheckWidth * 3) then
    Result := stRightBottom
  else if (X < c_CheckWidth * 3) and (Y > Height - c_CheckWidth * 3) then
    Result := stLeftBottom
  else if X < c_CheckWidth then
    Result := stLeft
  else if X > Width - c_CheckWidth then
    Result := stRight
  else if Y < c_CheckWidth then
    Result := stTop
  else if Y > Height - c_CheckWidth then
    Result := stBottom
  else
    Result := stNone;
end;

procedure TWinSizeHelper.SetControlled(AValue: TControl);
begin
  if FControl = AValue then
    Exit;
  RestoreControlled;
  if AValue = nil then
    Exit;
  FControl := AValue;
  FControl.FreeNotification(Self);
  FForm := FControl.Root as TForm;
  FOldCursor := FControl.Cursor;
  FOldAutoCapture := FControl.AutoCapture;
  FControl.AutoCapture := True;

  FOldMouseDown := FControl.OnMouseDown;
  FOldMouseUp := FControl.OnMouseUp;
  FOldMouseLeave := FControl.OnMouseLeave;
  FOldMouseMove := FControl.OnMouseMove;
  FControl.OnMouseDown := MouseDown;
  FControl.OnMouseUp := MouseUp;
  FControl.OnMouseMove := MouseMove;
  FControl.OnMouseLeave := MouseLeave;
end;

procedure TWinSizeHelper.MouseDown(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Single);
begin
  if Button = TMouseButton.mbLeft then
  begin
    FOldRectF := FForm.BoundsF;
    FSizeType := CalcSizeType(X, Y);
  end;
  if Assigned(FOldMouseDown) then
  begin
    FOldMouseDown(Sender, Button, Shift, X, Y);
  end;
end;

procedure TWinSizeHelper.MouseUp(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Single);
begin
  FSizeType := stNone;
  if Assigned(FOldMouseUp) then
  begin
    FOldMouseUp(Sender, Button, Shift, X, Y);
  end;
end;

procedure TWinSizeHelper.MouseLeave(Sender: TObject);
begin
  FControl.Cursor := crDefault;
  if Assigned(FOldMouseLeave) then
  begin
    FOldMouseLeave(Sender);
  end;
end;

procedure TWinSizeHelper.MouseMove(Sender: TObject; Shift: TShiftState; X, Y: Single);
begin
  if FSizeType <> stNone then
  begin
    case FSizeType of
      stLeft:
        begin
          FOldRectF.Left := Screen.MousePos.X - FControl.Position.X - c_CheckWidth / 2;
          if FOldRectF.Width < FForm.Constraints.MinWidth then
            FOldRectF.Left := FOldRectF.Right - FForm.Constraints.MinWidth;
          FForm.SetBoundsF(FOldRectF);
        end;
      stTop:
        begin
          FOldRectF.Top := Screen.MousePos.Y - FControl.Position.Y - c_CheckWidth / 2;;
          if FOldRectF.Height < FForm.Constraints.MinHeight then
            FOldRectF.Top := FOldRectF.Bottom - FForm.Constraints.MinHeight;
          FForm.SetBoundsF(FOldRectF);
        end;
      stRight:
        begin
          FOldRectF.Right := Screen.MousePos.X + (FForm.BoundsF.Width - FControl.Position.X - FControl.Width) + c_CheckWidth / 2;
          FForm.SetBoundsF(FOldRectF);
        end;
      stBottom:
        begin
          FOldRectF.Bottom := Screen.MousePos.Y + (FForm.BoundsF.Height - FControl.Position.Y - FControl.Height) + c_CheckWidth / 2;
          FForm.SetBoundsF(FOldRectF);
        end;
      stLeftTop:
        begin
          FOldRectF.Left := Screen.MousePos.X - FControl.Position.X - c_CheckWidth / 2;
          FOldRectF.Top := Screen.MousePos.Y - FControl.Position.Y - c_CheckWidth / 2;;
          if FOldRectF.Width < FForm.Constraints.MinWidth then
            FOldRectF.Left := FOldRectF.Right - FForm.Constraints.MinWidth;
          if FOldRectF.Height < FForm.Constraints.MinHeight then
            FOldRectF.Top := FOldRectF.Bottom - FForm.Constraints.MinHeight;
          FForm.SetBoundsF(FOldRectF);
        end;
      stRightTop:
        begin
          FOldRectF.Right := Screen.MousePos.X + (FForm.BoundsF.Width - FControl.Position.X - FControl.Width) + c_CheckWidth / 2;
          FOldRectF.Top := Screen.MousePos.Y - FControl.Position.Y - c_CheckWidth / 2;;
          if FOldRectF.Height < FForm.Constraints.MinHeight then
            FOldRectF.Top := FOldRectF.Bottom - FForm.Constraints.MinHeight;
          FForm.SetBoundsF(FOldRectF);
        end;
      stRightBottom:
        begin
          FOldRectF.Right := Screen.MousePos.X + (FForm.BoundsF.Width - FControl.Position.X - FControl.Width) + c_CheckWidth / 2;
          FOldRectF.Bottom := Screen.MousePos.Y + (FForm.BoundsF.Height - FControl.Position.Y - FControl.Height) + c_CheckWidth / 2;
          FForm.SetBoundsF(FOldRectF);
        end;
      stLeftBottom:
        begin
          FOldRectF.Left := Screen.MousePos.X - FControl.Position.X - c_CheckWidth / 2;
          FOldRectF.Bottom := Screen.MousePos.Y + (FForm.BoundsF.Height - FControl.Position.Y - FControl.Height) + c_CheckWidth / 2;
          if FOldRectF.Width < FForm.Constraints.MinWidth then
            FOldRectF.Left := FOldRectF.Right - FForm.Constraints.MinWidth;
          FForm.SetBoundsF(FOldRectF);
        end;
    end;
  end
  else
  begin
    case CalcSizeType(X, Y) of
      stLeft, stRight:
        FControl.Cursor := crSizeWE;
      stTop, stBottom:
        FControl.Cursor := crSizeNS;
      stLeftTop, stRightBottom:
        FControl.Cursor := crSizeNWSE;
      stRightTop, stLeftBottom:
        FControl.Cursor := crSizeNESW;
    else
      FControl.Cursor := FOldCursor;
    end;
  end;

  if Assigned(FOldMouseMove) then
  begin
    FOldMouseMove(Sender, Shift, X, Y);
  end;
end;

procedure TWinSizeHelper.SetTitleBar(AValue: TControl);
{$IFDEF MACOS}
var
  LWindow: NSWindow;
{$ENDIF}
begin
  if FTitleBar = AValue then
    Exit;
  RestoreTitleBar;
  if AValue = nil then
    Exit;
  FTitleBar := AValue;
  FTitleBar.FreeNotification(Self);
  if FForm = nil then
    FForm := FTitleBar.Root as TForm;
  FOldMouseDown_TitleBar := FTitleBar.OnMouseDown;
  FTitleBar.OnMouseDown := TitleBarMouseDown;
  FOldMouseMove_TitleBar := FTitleBar.OnMouseMove;
  FTitleBar.OnMouseMove := TitleBarMouseMove;
  FOldDBClick_TitleBar := FTitleBar.OnDblClick;
  FTitleBar.OnDblClick := TitleBarDblClick;

  FOldAutoCapture_TitleBar := FTitleBar.AutoCapture;
  FTitleBar.AutoCapture := True;

{$IFDEF MACOS}
  // 替换 FMX NSView 的 acceptsFirstMouse: 实现，让非激活窗口的首次点击也能派发到 FMX
  LWindow := GetNSWindowFromForm(FForm);
  if LWindow <> nil then
    PatchAcceptsFirstMouse(LWindow.contentView);
{$ENDIF}
end;

procedure TWinSizeHelper.TitleBarMouseDown(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Single);
begin
  if Button = TMouseButton.mbLeft then
  begin
{$IFDEF MSWINDOWS}
    // 不直接启动拖动，等 MouseMove 确认鼠标真正移动后再调用，
    // 否则双击时第一下 MouseDown 会微小偶移窗口，导致最大化后恢复位置偏移
    FDragPending := True;
    if Assigned(FOldMouseDown_TitleBar) then
      FOldMouseDown_TitleBar(Sender, Button, Shift, X, Y);
    Exit;
{$ENDIF}
{$IFDEF MACOS}
    PerformNativeWindowDrag(FForm);
    if Assigned(FOldMouseDown_TitleBar) then
      FOldMouseDown_TitleBar(Sender, Button, Shift, X, Y);
    Exit;
{$ENDIF}
  end;
  if Assigned(FOldMouseDown_TitleBar) then
    FOldMouseDown_TitleBar(Sender, Button, Shift, X, Y);
end;

procedure TWinSizeHelper.TitleBarMouseMove(Sender: TObject; Shift: TShiftState; X, Y: Single);
begin
{$IFDEF MSWINDOWS}
  if FDragPending and (ssLeft in Shift) then
  begin
    FDragPending := False;
    FForm.StartWindowDrag; // 鼠标确认移动后才启动，双击时此处不会被调到
    if Assigned(FOldMouseMove_TitleBar) then
      FOldMouseMove_TitleBar(Sender, Shift, X, Y);
    Exit;
  end;
{$ENDIF}
  if Assigned(FOldMouseMove_TitleBar) then
    FOldMouseMove_TitleBar(Sender, Shift, X, Y);
end;

procedure TWinSizeHelper.TitleBarDblClick(Sender: TObject);
begin
  FDragPending := False; // 取消可能最终未触发的拖动
  if FCanMaximized then
  begin
    if FForm.WindowState = TWindowState.wsMaximized then
      FForm.WindowState := TWindowState.wsNormal
    else
      FForm.WindowState := TWindowState.wsMaximized;
  end;
  if Assigned(FOldDBClick_TitleBar) then
    FOldDBClick_TitleBar(Sender);
end;

end.
