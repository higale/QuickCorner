unit fmGod;

interface

uses
  DesktopUtils, FMXTrayIcon,
  System.SysUtils, System.Types, System.UITypes, System.Classes, System.Variants,
  System.Math,
  FMX.Types, FMX.Controls, FMX.Forms, FMX.Graphics, FMX.Dialogs, System.Actions,
  FMX.ActnList, FMX.Menus, FMX.DialogService, FMX.Controls.Presentation,
  FMX.StdCtrls, FMX.Objects, System.ImageList, FMX.ImgList, FMX.Layouts,
  FMX.ListBox;

type
  THotCornerTarget = record
    Bounds: TRectF;
    Display: TDisplay;
    AlignRight: Boolean;
    AlignBottom: Boolean;
  end;

  THotCornerTargets = TArray<THotCornerTarget>;

  TFormGod = class(TForm)
    pmMain: TPopupMenu;
    miAbout: TMenuItem;
    miExportConfig: TMenuItem;
    miConfigImport: TMenuItem;
    MenuItem4: TMenuItem;
    miExit: TMenuItem;
    actsMain: TActionList;
    actAbout: TAction;
    actConfigExport: TAction;
    actConfigImport: TAction;
    actExit: TAction;
    MenuItem1: TMenuItem;
    OpenDialogCfg: TOpenDialog;
    SaveDialogCfg: TSaveDialog;
    TimerShow: TTimer;
    imgNoPic: TImage;
    StyleBookBlack: TStyleBook;
    StyleBookWhite: TStyleBook;
    actSettings: TAction;
    miSettings: TMenuItem;
    procedure FormCreate(Sender: TObject);
    procedure FormDestroy(Sender: TObject);
    procedure FormShow(Sender: TObject);
    procedure actAboutExecute(Sender: TObject);
    procedure actExitExecute(Sender: TObject);
    procedure actConfigExportExecute(Sender: TObject);
    procedure actConfigImportExecute(Sender: TObject);
    procedure TimerShowTimer(Sender: TObject);
    procedure actSettingsExecute(Sender: TObject);
  private
    FTrayIcon: TFMXTrayIcon;
    FApplicationStateSaved: Boolean;
    FActiveDisplayId: NativeUInt;
    FActiveDisplayBounds: TRectF;
    FActiveDisplayWorkarea: TRectF;
    FHasActiveDisplayBounds: Boolean;
    FActiveAlignRight: Boolean;
    FActiveAlignBottom: Boolean;
    FMouseInTriggerCorner: Boolean;
    FHotCornerTargets: THotCornerTargets;
    procedure ActivateFromCorner;
    procedure ActivateOnDisplay(const ADisplay: TDisplay;
      AAlignRight: Boolean = True; AAlignBottom: Boolean = True);
    procedure ApplyCurrentConfig;
    procedure ApplicationReopen(Sender: TObject);
    function IsActiveTarget(const ADisplay: TDisplay;
      AAlignRight, AAlignBottom: Boolean): Boolean;
    procedure TrayIconClick(Sender: TObject);
    procedure SecondInstance(Sender: TObject);
    procedure OnAppHint(Sender: TObject);
    procedure SaveApplicationState;
  public
    procedure RefreshHotCornerTargets;
  end;

var
  FormGod: TFormGod;

implementation

{$R *.fmx}


uses fmMain, pub, fmAbout, fmSettings, rjson;

procedure TFormGod.ActivateFromCorner;
var
  I: Integer;
  LMousePos: TPointF;
  LTarget: THotCornerTarget;
begin
  if Length(FHotCornerTargets) = 0 then
  begin
    FMouseInTriggerCorner := False;
    Exit;
  end;

  if not GetPointerPosition(LMousePos) then
    Exit;

  for I := 0 to Length(FHotCornerTargets) - 1 do
  begin
    LTarget := FHotCornerTargets[I];
    if not PtInRect(LTarget.Bounds, LMousePos) then
      Continue;

    if FormMain.Visible and FMouseInTriggerCorner and
      IsActiveTarget(LTarget.Display, LTarget.AlignRight,
      LTarget.AlignBottom) then
      Exit;

    FMouseInTriggerCorner := True;
    if FormMain.Visible and IsActiveTarget(LTarget.Display, LTarget.AlignRight,
      LTarget.AlignBottom) then
      Exit;
    ActivateOnDisplay(LTarget.Display, LTarget.AlignRight,
      LTarget.AlignBottom);
    Exit;
  end;

  FMouseInTriggerCorner := False;
end;

procedure TFormGod.ActivateOnDisplay(const ADisplay: TDisplay;
  AAlignRight, AAlignBottom: Boolean);
begin
  if FormMain.Visible then
    FormMain.Close;
  FormMain.MoveToDisplayCorner(ADisplay, AAlignRight, AAlignBottom);
  ActivateForm(FormMain);
  FActiveDisplayId := ADisplay.Id;
  FActiveDisplayBounds := ADisplay.Bounds;
  FActiveDisplayWorkarea := GetDisplayWorkarea(ADisplay);
  FActiveAlignRight := AAlignRight;
  FActiveAlignBottom := AAlignBottom;
  FHasActiveDisplayBounds := True;
end;

procedure TFormGod.ApplyCurrentConfig;
begin
  g_pub.ReloadHotCorners;
  g_pub.ReloadTheme;
  FormMain.Close;
  FormMain.ReloadFromConfig;
  ActivateOnDisplay(Screen.DisplayFromPoint(Screen.MousePos));
  g_pub.SaveConfig;
end;

procedure TFormGod.RefreshHotCornerTargets;
const
  TriggerSize = 5;
var
  I: Integer;
  LBounds: TRectF;
  LHotCorners: THotCorners;

  procedure AddTarget(const ABounds: TRectF; const ADisplay: TDisplay;
    AAlignRight, AAlignBottom: Boolean);
  var
    LIndex: Integer;
  begin
    LIndex := Length(FHotCornerTargets);
    SetLength(FHotCornerTargets, LIndex + 1);
    FHotCornerTargets[LIndex].Bounds := ABounds;
    FHotCornerTargets[LIndex].Display := ADisplay;
    FHotCornerTargets[LIndex].AlignRight := AAlignRight;
    FHotCornerTargets[LIndex].AlignBottom := AAlignBottom;
  end;
begin
  SetLength(FHotCornerTargets, 0);
  LHotCorners := g_pub.HotCorners;
  if LHotCorners = [] then
  begin
    TimerShow.Enabled := False;
    FMouseInTriggerCorner := False;
    Exit;
  end;

  for I := 0 to Screen.DisplayCount - 1 do
  begin
{$IFDEF MSWINDOWS}
    LBounds := TRectF.Create(Screen.Displays[I].PhysicalBounds);
{$ELSE}
    LBounds := Screen.Displays[I].Bounds;
{$ENDIF}
    if hcTopLeft in LHotCorners then
      AddTarget(RectF(LBounds.Left, LBounds.Top, LBounds.Left + TriggerSize,
        LBounds.Top + TriggerSize), Screen.Displays[I], False, False);
    if hcTopRight in LHotCorners then
      AddTarget(RectF(LBounds.Right - TriggerSize, LBounds.Top, LBounds.Right,
        LBounds.Top + TriggerSize), Screen.Displays[I], True, False);
    if hcBottomLeft in LHotCorners then
      AddTarget(RectF(LBounds.Left, LBounds.Bottom - TriggerSize,
        LBounds.Left + TriggerSize, LBounds.Bottom), Screen.Displays[I],
        False, True);
    if hcBottomRight in LHotCorners then
      AddTarget(RectF(LBounds.Right - TriggerSize,
        LBounds.Bottom - TriggerSize, LBounds.Right, LBounds.Bottom),
        Screen.Displays[I], True, True);
  end;
  TimerShow.Enabled := Length(FHotCornerTargets) > 0;
  FMouseInTriggerCorner := False;
end;

procedure TFormGod.actSettingsExecute(Sender: TObject);
begin
  FormMain.HasPopWin := True;
  FormSettings := TFormSettings.Create(nil);
  FormSettings.ShowModal(
    procedure(AResult: TModalResult)
    begin
      FormMain.HasPopWin := False;
    end);
  FreeAndNil(FormSettings);
end;

function TFormGod.IsActiveTarget(const ADisplay: TDisplay;
  AAlignRight, AAlignBottom: Boolean): Boolean;
var
  LWorkarea: TRectF;
begin
  LWorkarea := GetDisplayWorkarea(ADisplay);
  Result := FHasActiveDisplayBounds and (FActiveDisplayId = ADisplay.Id) and
    (FActiveAlignRight = AAlignRight) and
    (FActiveAlignBottom = AAlignBottom) and
    SameValue(FActiveDisplayBounds.Left, ADisplay.Bounds.Left) and
    SameValue(FActiveDisplayBounds.Top, ADisplay.Bounds.Top) and
    SameValue(FActiveDisplayBounds.Right, ADisplay.Bounds.Right) and
    SameValue(FActiveDisplayBounds.Bottom, ADisplay.Bounds.Bottom) and
    SameValue(FActiveDisplayWorkarea.Left, LWorkarea.Left) and
    SameValue(FActiveDisplayWorkarea.Top, LWorkarea.Top) and
    SameValue(FActiveDisplayWorkarea.Right, LWorkarea.Right) and
    SameValue(FActiveDisplayWorkarea.Bottom, LWorkarea.Bottom);
end;

procedure TFormGod.SaveApplicationState;
begin
  if FApplicationStateSaved then
    Exit;
  if FormSettings <> nil then
    FormSettings.SaveSettings;
  if FormMain <> nil then
    FormMain.SaveFormState
  else
    g_pub.SaveConfig;
  FApplicationStateSaved := True;
end;

procedure TFormGod.TrayIconClick(Sender: TObject);
begin
  ActivateOnDisplay(Screen.DisplayFromPoint(Screen.MousePos));
end;

procedure TFormGod.SecondInstance(Sender: TObject);
begin
  ActivateOnDisplay(Screen.DisplayFromPoint(Screen.MousePos));
end;

procedure TFormGod.ApplicationReopen(Sender: TObject);
begin
  ActivateOnDisplay(Screen.DisplayFromPoint(Screen.MousePos));
end;

{===============================================================================
  窗口创建
===============================================================================}
procedure TFormGod.FormCreate(Sender: TObject);
begin
  Left := -99999;
{$IFDEF MSWINDOWS}
  SaveDialogCfg.Options := SaveDialogCfg.Options +
    [TOpenOption.ofOverwritePrompt];
{$ENDIF}
  g_pub.FormGod := self;
  FormMain := TFormMain.Create(nil);
  g_pub.FormMain := FormMain;
  FTrayIcon := TFMXTrayIcon.Create(self);
  FTrayIcon.DefaultActionText := 'Open QuickCorner';
  FTrayIcon.FallbackTitle := 'QC';
  FTrayIcon.ShowAppOnTaskbar := False;
  FTrayIcon.Hint := app_name + ' ' + g_pub.AppVersion;
  FTrayIcon.PopupMenu := pmMain;
  FTrayIcon.OnClick := TrayIconClick;
  FTrayIcon.Visible := True;
  SetOnApplicationReopen(ApplicationReopen);
  SetOnSecondInstance(SecondInstance);
  SetOnApplicationTerminating(SaveApplicationState);
  Application.OnHint := OnAppHint;
  RefreshHotCornerTargets;
end;

{===============================================================================
  窗口销毁
===============================================================================}
procedure TFormGod.FormDestroy(Sender: TObject);
begin
  SaveApplicationState;
  SetOnApplicationReopen(nil);
  SetOnApplicationTerminating(nil);
  SetOnSecondInstance(nil);
  FreeAndNil(FTrayIcon);
  FreeAndNil(FormMain);
end;

{===============================================================================
  窗口显示
===============================================================================}
procedure TFormGod.FormShow(Sender: TObject);
begin
  ActivateOnDisplay(Screen.DisplayFromPoint(Screen.MousePos));
  Hide;
end;

{===============================================================================
  程序Hint显示事件
===============================================================================}
procedure TFormGod.OnAppHint(Sender: TObject);
var
  strTmp: string;
  iPos: integer;
begin
  strTmp := Application.Hint;
  iPos := strTmp.IndexOf('|');
  if iPos >= 0 then
    g_pub.ShowInfo(strTmp.Substring(iPos + 1))
  else
    g_pub.ShowInfo(strTmp);
end;

procedure TFormGod.TimerShowTimer(Sender: TObject);
begin
  ActivateFromCorner;
end;

////////////////////////////////////////////////////////////////////////////////
///////////////////////////// Action Event /////////////////////////////////////

{===============================================================================
  Action: 关于
===============================================================================}
procedure TFormGod.actAboutExecute(Sender: TObject);
var
  about: TFormAbout;
begin
  if not FormMain.Visible then
    FormMain.Show;
  about := TFormAbout.Create(nil);
  FormMain.HasPopWin := True;
  about.ShowModal;
  FormMain.HasPopWin := False;
  FreeAndNil(about);
end;

{===============================================================================
  Action: 导出配置
===============================================================================}
procedure TFormGod.actConfigExportExecute(Sender: TObject);
begin
  SaveDialogCfg.Title := '导出配置文件';
  FormMain.HasPopWin := True;
  if SaveDialogCfg.Execute then
  begin
    FormMain.SaveFormState;
    g_pub.Config.SaveToFile(SaveDialogCfg.FileName, 4, False, True, True);
    g_pub.ShowInfo('已导出到:' + SaveDialogCfg.FileName);
  end;
  FormMain.HasPopWin := False;
end;

{===============================================================================
  Action: 导入配置
===============================================================================}
procedure TFormGod.actConfigImportExecute(Sender: TObject);
var
  LImportedConfig: TRJSON;
  LValidationError: string;
begin
  OpenDialogCfg.Title := '导入配置文件';
  FormMain.HasPopWin := True;
  if OpenDialogCfg.Execute then
  begin
    if not LImportedConfig.LoadFromFile(OpenDialogCfg.FileName) then
    begin
      FormMain.HasPopWin := False;
      g_pub.ShowInfo('配置文件不是有效的 JSON 文件');
      Exit;
    end;
    if not g_pub.TryValidateConfig(LImportedConfig, LValidationError) then
    begin
      FormMain.HasPopWin := False;
      g_pub.ShowInfo('不是有效的 QuickCorner 配置文件：' +
        LValidationError);
      Exit;
    end;
    TDialogservice.MessageDialog('当前数据将被覆盖，确定要导入么？',
      TMsgDlgType.mtWarning, [TMsgDlgBtn.mbYes, TMsgDlgBtn.mbNo], TMsgDlgBtn.mbNo, 0,
      procedure(const AResult: TModalResult)
      var
        LImportError: string;
        LPreviousConfig: TRJSON;
        LRecoveryError: string;
      begin
        try
          if AResult = mrYes then
          begin
            LPreviousConfig := g_pub.Config.CloneJValue;
            try
              if (FormSettings <> nil) and FormSettings.Visible then
                FormSettings.Close;
              g_pub.Config := LImportedConfig;
              ApplyCurrentConfig;
              g_pub.ShowInfo('已导入配置！');
            except
              on E: Exception do
              begin
                LImportError := E.Message;
                LRecoveryError := '';
                try
                  g_pub.Config := LPreviousConfig;
                  ApplyCurrentConfig;
                except
                  on ERecovery: Exception do
                    LRecoveryError := ERecovery.Message;
                end;
                if LRecoveryError.IsEmpty then
                  g_pub.ShowInfo('导入失败：' + LImportError)
                else
                  g_pub.ShowInfo('导入失败：' + LImportError +
                    '；恢复原配置失败：' + LRecoveryError);
              end;
            end;
          end;
        finally
          FormMain.HasPopWin := False;
        end;
      end);
  end
  else
    FormMain.HasPopWin := False;
end;

{===============================================================================
  Action: 退出
===============================================================================}
procedure TFormGod.actExitExecute(Sender: TObject);
begin
  SaveApplicationState;
  Close;
end;

///////////////////////////// Action Event End//////////////////////////////////
////////////////////////////////////////////////////////////////////////////////

end.
