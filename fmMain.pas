unit fmMain;

interface

uses
  WinSizeUtil, frmShortcutItem, rjson,
  System.SysUtils, System.Types, System.UITypes, System.Classes, System.Variants,
  FMX.Types, FMX.Controls, FMX.Forms, FMX.Graphics, FMX.Dialogs,
  FMX.Controls.Presentation, FMX.StdCtrls, FMX.Objects, FMX.Edit, FMX.Layouts,
  FMX.ListBox, FMX.Effects, FMX.Filter.Effects, FMX.Ani, FMX.Menus, FMX.DialogService,
  System.IOUtils, System.ImageList, FMX.ImgList, FMX.Memo.Types,
  FMX.ScrollBox, FMX.Memo, FMX.EditBox, FMX.NumberBox, FMX.SpinBox;

type
  TFormMain = class(TForm)
    pnlFrame: TPanel;
    rctTitlebar: TRectangle;
    lytCaption: TLayout;
    imgMenu: TImage;
    rctFootbar: TRectangle;
    lblMsg: TLabel;
    aniForMsg: TFloatAnimation;
    pmListBox: TPopupMenu;
    miEditGroupName: TMenuItem;
    miDelGroup: TMenuItem;
    miAddGroup: TMenuItem;
    imgLogo: TImage;
    lblCaption: TLabel;
    MenuItem2: TMenuItem;
    pmItems: TPopupMenu;
    miPasteItem: TMenuItem;
    miAddItem: TMenuItem;
    miItemSizeSeparator: TMenuItem;
    miItemSize: TMenuItem;
    miItemSizeCompact: TMenuItem;
    miItemSizeStandard: TMenuItem;
    miItemSizeSpacious: TMenuItem;
    OpenDialogCfg: TOpenDialog;
    Layout1: TLayout;
    lstboxGroups: TListBox;
    Splitter1: TSplitter;
    sboxItems: TVertScrollBox;
    lytItems: TFlowLayout;
    FloatAnimation5: TFloatAnimation;
    Image2: TImage;
    imgAutoHide: TImage;
    FloatAnimation6: TFloatAnimation;
    effectAutoHide: TFillRGBEffect;
    imgHide: TImage;
    FillRGBEffect1: TFillRGBEffect;
    procedure FormDestroy(Sender: TObject);
    procedure FormDeactivate(Sender: TObject);
    procedure lstboxGroupsChange(Sender: TObject);
    procedure sboxItemsDragDrop(Sender: TObject; const Data: TDragObject; const Point: TPointF);
    procedure sboxItemsDragOver(Sender: TObject; const Data: TDragObject; const Point: TPointF; var Operation: TDragOperation);
    procedure miEditGroupNameClick(Sender: TObject);
    procedure miDelGroupClick(Sender: TObject);
    procedure OnPasteItemClick(Sender: TObject);
    procedure pmItemsPopup(Sender: TObject);
    procedure miItemSizeClick(Sender: TObject);
    procedure FormHide(Sender: TObject);
    procedure miAddItemClick(Sender: TObject);
    procedure pmListBoxPopup(Sender: TObject);
    procedure sboxItemsResize(Sender: TObject);
    procedure FormShow_onlyone(Sender: TObject);
    procedure imgHideClick(Sender: TObject);
    procedure miAddGroupClick(Sender: TObject);
    procedure FormCreate(Sender: TObject);
    procedure imgMenuMouseDown(Sender: TObject; Button: TMouseButton;
      Shift: TShiftState; X, Y: Single);
    procedure imgAutoHideClick(Sender: TObject);
  private
    FHasPopWin: Boolean;
    FDragRefreshTimer: TTimer;
    FWinSizeHelper: TWinSizeHelper;
    FItemList: TShortcutItemList;
    procedure DeferredItemRefresh(Sender: TObject);
    procedure GetDisplayCornerPosition(const ADisplay: TDisplay;
      AAlignRight, AAlignBottom: Boolean; out ALeft, ATop: Integer);
    procedure LoadFormState;
    procedure FormShow_def(Sender: TObject);
  public
    property HasPopWin: Boolean read FHasPopWin write FHasPopWin;
    procedure AddDroppedFilesToGroup(const AFiles: array of string;
      AGroupIndex: Integer; AInsertIndex: Integer = -1);
    procedure InitListBox(AIndex: Integer = -1);
    procedure MoveToDisplayCorner(const ADisplay: TDisplay;
      AAlignRight: Boolean = True; AAlignBottom: Boolean = True);
    procedure QueueItemListRefresh;
    procedure ReloadFromConfig;
    procedure SaveFormState;
  end;

  TGroupListBoxItem = class(TListBoxItem)
  private
    FMouseDowned: Boolean;
    FMouseDownPos: TPointF;
    FImage: TImage;
    function GetJsonData: TRJSON;
  public
    property JsonData: TRJSON read GetJsonData;
    procedure DoMouseDown(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Single);
    procedure DoMouseUp(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Single);
    procedure DoMouseMove(Sender: TObject; Shift: TShiftState; X, Y: Single);
    procedure GroupsDragOver(Sender: TObject; const Data: TDragObject; const Point: TPointF; var Operation: TDragOperation);
    procedure GroupsDragDrop(Sender: TObject; const Data: TDragObject; const Point: TPointF);
  public

  public
    constructor Create(AOwner: TComponent); override;
  end;

const
  APP_ONCE_TITLE = 'QuickCorner by gale';

var
  FormMain: TFormMain;

implementation

{$R *.fmx}


uses pub, common, DesktopUtils, fmGroupEdit, fmItemEdit;

/// /////////////////////////////////////////////////////////////////////////////
/// //////////////////////// TGroupListBoxItem //////////////////////////////////

{ ===============================================================================
  Create
  =============================================================================== }
constructor TGroupListBoxItem.Create(AOwner: TComponent);
begin
  inherited;
  HitTest := True;
  FImage := TImage.Create(self);
  FImage.Width := 16;
  FImage.Align := TAlignLayout.Left;
  FImage.HitTest := False;
  FImage.Margins.Rect := RectF(4, 1, 2, 1);
  OnMouseDown := DoMouseDown;
  OnMouseUp := DoMouseUp;
  OnMouseMove := DoMouseMove;
  OnDragOver := GroupsDragOver;
  OnDragDrop := GroupsDragDrop;
  AddObject(FImage);
end;

{ ===============================================================================
  MouseDown
  =============================================================================== }
procedure TGroupListBoxItem.DoMouseDown(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Single);
begin
  FormMain.lstboxGroups.ItemIndex := Index;
  if Button = TMouseButton.mbRight then
  begin
    FormMain.pmListBox.Popup(Screen.MousePos.X, Screen.MousePos.Y);
  end
  else if Button = TMouseButton.mbLeft then
  begin
    FMouseDownPos := Screen.MousePos;
    FMouseDowned := True;
    Capture;
  end;
end;

{ ===============================================================================
  MouseMove
  =============================================================================== }
procedure TGroupListBoxItem.DoMouseMove(Sender: TObject; Shift: TShiftState; X, Y: Single);
begin
  if not FMouseDowned then
    Exit;
  if not(ssLeft in Shift) then
  begin
    FMouseDowned := False;
    ReleaseCapture;
    Exit;
  end;
  if FMouseDowned and ((Abs(FMouseDownPos.X - Screen.MousePos.X) > 10) or (Abs(FMouseDownPos.Y - Screen.MousePos.Y) > 10)) then
  begin
    FMouseDowned := False;
    ReleaseCapture;
    BeginAutoDrag;
  end;
end;

{ ===============================================================================
  MouseUp
  =============================================================================== }
procedure TGroupListBoxItem.DoMouseUp(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Single);
begin
  FMouseDowned := False;
  ReleaseCapture;
end;

{ ===============================================================================
  DragOver
  =============================================================================== }
procedure TGroupListBoxItem.GroupsDragOver(Sender: TObject; const Data: TDragObject; const Point: TPointF; var Operation: TDragOperation);
begin
  if Length(Data.Files) > 0 then
{$IFDEF MSWINDOWS}
    Operation := TDragOperation.Link
{$ELSE}
    Operation := TDragOperation.Copy
{$ENDIF}
  else if (Data.Source is TShortcutItem) or
    (Data.Source is TGroupListBoxItem) then
  begin
    Operation := TDragOperation.Move;
  end;
end;

{ ===============================================================================
  DragDrop
  =============================================================================== }
procedure TGroupListBoxItem.GroupsDragDrop(Sender: TObject; const Data: TDragObject; const Point: TPointF);

var
  item: TShortcutItem;
  grp: TGroupListBoxItem;
  LSourceData: TRJSON;
  LIndex: Integer;
  LSourceIndex: Integer;
begin
  if Length(Data.Files) > 0 then
  begin
    FormMain.AddDroppedFilesToGroup(Data.Files, Index);
  end
  else if Data.Source is TShortcutItem then
  begin
    item := TShortcutItem(Data.Source);
    LSourceData := item.DragJsonData;
    JsonData['items'].Add(LSourceData);
    LSourceData.Delete;
    g_pub.SaveConfig;
    FormMain.FItemList.RequestRefreshAfterDrag;
  end
  else if Data.Source is TGroupListBoxItem then
  begin
    grp := TGroupListBoxItem(Data.Source);
    LIndex := Index;
    LSourceIndex := grp.Index;
    g_pub.Config['groups.items'][LSourceIndex].MoveTo(LIndex);
    grp.Index := LIndex;
    FormMain.lstboxGroups.ItemIndex := LIndex;
    g_pub.SaveConfig;
  end;
end;

{ ===============================================================================
  GetJsonData 获取JSON数据
  =============================================================================== }
function TGroupListBoxItem.GetJsonData: TRJSON;
begin
  if Index < 0 then
    Exit(nil);
  Result := g_pub.Config['groups.items'][Index];
end;

/// //////////////////////// TGroupListBoxItem End///////////////////////////////
/// /////////////////////////////////////////////////////////////////////////////

{ ===============================================================================
  窗口显示_start
  =============================================================================== }
procedure TFormMain.FormShow_onlyone(Sender: TObject);
begin
  OnShow := FormShow_def;
  // Caption := APP_ONCE_TITLE;
  g_pub.SetThemeMode(g_pub.ThemeMode);
  FHasPopWin := False;
  lblCaption.Text := app_name + ' ' + g_pub.AppVersion;
  FWinSizeHelper := TWinSizeHelper.Create(self);
  FWinSizeHelper.SetControlled(pnlFrame);
  FWinSizeHelper.SetTitleBar(lytCaption);
  FItemList := TShortcutItemList.Create(lytItems);
  FDragRefreshTimer := TTimer.Create(self);
  FDragRefreshTimer.Enabled := False;
  FDragRefreshTimer.Interval := 1;
  FDragRefreshTimer.OnTimer := DeferredItemRefresh;
  InitListBox(g_pub.Config['groups.item_index'].ToInt(-1));
  sboxItemsResize(nil);
  sboxItems.OnResize := sboxItemsResize;
end;

{ ===============================================================================
  窗口显示_def
  =============================================================================== }
procedure TFormMain.FormShow_def(Sender: TObject);
begin
end;

{ ===============================================================================
  窗口隐藏
  =============================================================================== }
procedure TFormMain.FormHide(Sender: TObject);
begin
  if (g_pub <> nil) and (g_pub.FormGod <> nil) then
    g_pub.FormGod.RefreshHotCornerTargets;
end;

{ ===============================================================================
  窗口销毁
  =============================================================================== }
procedure TFormMain.FormDestroy(Sender: TObject);
begin
  FDragRefreshTimer.Free;
  FWinSizeHelper.Free;
  FItemList.Free;
  FormItemEdit.Free;
end;

procedure TFormMain.DeferredItemRefresh(Sender: TObject);
begin
  FDragRefreshTimer.Enabled := False;
  FItemList.Init;
end;

procedure TFormMain.QueueItemListRefresh;
begin
  FDragRefreshTimer.Enabled := False;
  FDragRefreshTimer.Enabled := True;
end;

{ ===============================================================================
  窗口失去激活状态
  =============================================================================== }
procedure TFormMain.FormCreate(Sender: TObject);
begin
  LoadFormState;
end;

procedure TFormMain.FormDeactivate(Sender: TObject);
begin
  if effectAutoHide.Enabled and not FHasPopWin then
    Close;
end;

{ ===============================================================================
  窗口隐藏图标点击
  =============================================================================== }
procedure TFormMain.imgHideClick(Sender: TObject);
begin
  hide;
end;

{ ===============================================================================
  菜单图标点击
  =============================================================================== }
procedure TFormMain.imgMenuMouseDown(Sender: TObject; Button: TMouseButton;
  Shift: TShiftState; X, Y: Single);
const
  CMenuHorizontalPadding = 32;
var
  I: Integer;
  LControl: TControl;
  LItemSize: TPointF;
  LMenuWidth: Single;
  LPoint: TPointF;
begin
  LControl := TControl(Sender);
  LMenuWidth := 0;
  for I := 0 to g_pub.FormGod.pmMain.ItemsCount - 1 do
    if g_pub.FormGod.pmMain.Items[I].Visible then
    begin
      LItemSize := g_pub.FormGod.pmMain.Items[I].CalcSize;
      if LItemSize.X > LMenuWidth then
        LMenuWidth := LItemSize.X;
    end;
  LMenuWidth := LMenuWidth + CMenuHorizontalPadding;
  LPoint := LControl.LocalToScreen(PointF(LControl.Width, LControl.Height));
  LPoint.X := LPoint.X - LMenuWidth;
  g_pub.FormGod.pmMain.PopupComponent := nil;
  g_pub.FormGod.pmMain.Popup(LPoint.X, LPoint.Y);
end;

{ ===============================================================================
  组列表选择
  =============================================================================== }
procedure TFormMain.lstboxGroupsChange(Sender: TObject);
begin
  if g_pub.Groupindex >= 0 then
  begin
    FItemList.Init;
    g_pub.ShowInfo(TGroupListBoxItem(lstboxGroups.Selected).ItemData.Detail);
  end
  else
  begin
    FItemList.Clear;
  end;
end;

{ ===============================================================================
  条目容器右键菜单弹出事件
  =============================================================================== }
procedure TFormMain.pmItemsPopup(Sender: TObject);
var
  LSizeMode: TShortcutItemSize;
begin
  miPasteItem.Enabled := (g_pub.Groupindex >= 0) and (not g_pub.ItemClipboard.IsNil);
  miAddItem.Enabled := g_pub.Groupindex >= 0;
  miItemSize.Enabled := g_pub.Groupindex >= 0;
  if not miItemSize.Enabled then
  begin
    miItemSizeCompact.IsChecked := False;
    miItemSizeStandard.IsChecked := False;
    miItemSizeSpacious.IsChecked := False;
    Exit;
  end;
  LSizeMode := FItemList.SizeMode;
  miItemSizeCompact.IsChecked := LSizeMode = sisCompact;
  miItemSizeStandard.IsChecked := LSizeMode = sisStandard;
  miItemSizeSpacious.IsChecked := LSizeMode = sisSpacious;
end;

procedure TFormMain.miItemSizeClick(Sender: TObject);
var
  LSizeMode: TShortcutItemSize;
begin
  if Sender = miItemSizeCompact then
    LSizeMode := sisCompact
  else if Sender = miItemSizeSpacious then
    LSizeMode := sisSpacious
  else
    LSizeMode := sisStandard;
  FItemList.SetCurrentGroupSize(LSizeMode);
end;

{ ===============================================================================
  组条目右键菜单弹出事件
  =============================================================================== }
procedure TFormMain.pmListBoxPopup(Sender: TObject);
begin
  miEditGroupName.Enabled := lstboxGroups.ItemIndex >= 0;
  miDelGroup.Enabled := lstboxGroups.ItemIndex >= 0;
end;

{ ===============================================================================
  容器DragDrop事件
  =============================================================================== }
procedure TFormMain.sboxItemsDragDrop(Sender: TObject; const Data: TDragObject; const Point: TPointF);
begin
  if (Length(Data.Files) > 0) and (g_pub.Groupindex >= 0) then
    AddDroppedFilesToGroup(Data.Files, g_pub.Groupindex);
end;

procedure TFormMain.AddDroppedFilesToGroup(const AFiles: array of string;
  AGroupIndex: Integer; AInsertIndex: Integer);
var
  strTmp: string;
  strFile, strParam, strDir, strIconFile, strIconTarget, strCaption: string;
  nIconIndex: Integer;
  LGroupData: TRJSON;
  LInsertIndex: Integer;
  LItems: TRJSON;
  item: TRJSON;
begin
  if (Length(AFiles) = 0) or (AGroupIndex < 0) or
    (AGroupIndex >= g_pub.Config['groups.items'].Count) then
    Exit;

  LGroupData := g_pub.Config['groups.items'][AGroupIndex];
  LItems := LGroupData['items'];
  if (AInsertIndex >= 0) and (AInsertIndex < LItems.Count) then
    LInsertIndex := AInsertIndex
  else
    LInsertIndex := -1;
  for strTmp in AFiles do
  begin
    item.Reset;
    strFile := '';
    strParam := '';
    strDir := '';
    strIconFile := '';
    strIconTarget := '';
    strCaption := TPath.GetFileNameWithoutExtension(strTmp);
    nIconIndex := 0;
    if ExtractFileExt(strTmp).ToLower = '.lnk' then
    begin
      if not ResolveShortcut(strTmp, strFile, strParam, strDir,
        strIconFile, nIconIndex) then
      begin
        strFile := strTmp;
      end;
      if strFile = '' then
      begin
        strFile := strTmp;
      end;
      strIconTarget := strFile;
    end
    else
    begin
{$IFDEF MSWINDOWS}
      if ResolveLaunchTarget(strTmp, strFile, strParam) then
        strIconTarget := strTmp
      else
        strIconTarget := strFile;
{$ELSE}
      strFile := strTmp;
      strIconTarget := strFile;
{$ENDIF}
      strCaption := GetTargetDisplayName(strTmp);
    end;
    item['caption'] := strCaption;
    item['exefile'] := strFile;
    item['param'] := strParam;
    item['work_dir'] := strDir;
    var
    LIcon := TBitmap.Create;
    try
      if LoadAssociatedFileIcon(strIconTarget, LIcon, strIconFile,
        nIconIndex) then
        item['icon'] := BitmapToBase64(LIcon);
    finally
      LIcon.Free;
    end;
    LItems.Add(item);
    if LInsertIndex >= 0 then
    begin
      LItems.LastItem.MoveTo(LInsertIndex);
      Inc(LInsertIndex);
    end;
  end;
  g_pub.SaveConfig;
  if AGroupIndex = g_pub.Groupindex then
    QueueItemListRefresh;
end;

{ ===============================================================================
  组条目DragOver事件
  =============================================================================== }
procedure TFormMain.sboxItemsDragOver(Sender: TObject; const Data: TDragObject; const Point: TPointF; var Operation: TDragOperation);
begin
  if (Length(Data.Files) > 0) and ((lstboxGroups.Selected <> nil)) then
{$IFDEF MSWINDOWS}
    Operation := TDragOperation.Link;
{$ELSE}
    Operation := TDragOperation.Copy;
{$ENDIF}
end;

{ ===============================================================================
  容器Resize事件
  =============================================================================== }
procedure TFormMain.sboxItemsResize(Sender: TObject);
begin
  lytItems.Position.X := 0;
  lytItems.Position.Y := 2;
  lytItems.Width := sboxItems.Width - 10;
  FItemList.RecalcLayoutWidth;
  FItemList.RecalcLayoutHeight;
end;

{ ===============================================================================
  加载窗口布局
  =============================================================================== }
procedure TFormMain.LoadFormState;
begin
  Width := g_pub.Config['ui.pos.form.width'].ToInt(Width);
  Height := g_pub.Config['ui.pos.form.height'].ToInt(Height);
  lstboxGroups.Columns := g_pub.Config['ui.group_list.colnums'].ToInt(1);
  lstboxGroups.ItemHeight := g_pub.Config['ui.group_list.item_height'].ToFloat(35.0);

  lstboxGroups.Width := g_pub.Config['ui.group_list.width'].ToFloat(100);
  effectAutoHide.Enabled := g_pub.Config['ui.auto_hide'].ToBool();
end;

{ ===============================================================================
  移动到显示器指定角
  =============================================================================== }
procedure TFormMain.GetDisplayCornerPosition(const ADisplay: TDisplay;
  AAlignRight, AAlignBottom: Boolean; out ALeft, ATop: Integer);
var
  LWorkarea: TRectF;
begin
  LWorkarea := GetDisplayWorkarea(ADisplay);
  if AAlignRight then
    ALeft := Round(LWorkarea.Right - Width + pnlFrame.Margins.Right)
  else
    ALeft := Round(LWorkarea.Left - pnlFrame.Margins.Left);
  if AAlignBottom then
    ATop := Round(LWorkarea.Bottom - Height + pnlFrame.Margins.Bottom)
  else
    ATop := Round(LWorkarea.Top - pnlFrame.Margins.Top);
  if ALeft + pnlFrame.Margins.Left < LWorkarea.Left then
    ALeft := Round(LWorkarea.Left - pnlFrame.Margins.Left);
  if ALeft + Width - pnlFrame.Margins.Right > LWorkarea.Right then
    ALeft := Round(LWorkarea.Right - Width + pnlFrame.Margins.Right);
  if ATop + pnlFrame.Margins.Top < LWorkarea.Top then
    ATop := Round(LWorkarea.Top - pnlFrame.Margins.Top);
  if ATop + Height - pnlFrame.Margins.Bottom > LWorkarea.Bottom then
    ATop := Round(LWorkarea.Bottom - Height + pnlFrame.Margins.Bottom);
end;

procedure TFormMain.MoveToDisplayCorner(const ADisplay: TDisplay;
  AAlignRight, AAlignBottom: Boolean);
var
  LLeft: Integer;
  LTop: Integer;
begin
  if TryMoveFormToDisplayCorner(self, ADisplay, AAlignRight, AAlignBottom,
    pnlFrame.Margins.Rect) then
    Exit;
  GetDisplayCornerPosition(ADisplay, AAlignRight, AAlignBottom, LLeft, LTop);
  Left := LLeft;
  Top := LTop;
end;

procedure TFormMain.ReloadFromConfig;
begin
  LoadFormState;
  InitListBox(g_pub.Config['groups.item_index'].ToInt(-1));
  sboxItemsResize(nil);
end;

{ ===============================================================================
  保存窗口状态
  =============================================================================== }
procedure TFormMain.SaveFormState;
begin
  g_pub.Config['ui.group_list.width'] := lstboxGroups.Width;
  g_pub.Config['groups.item_index'] := lstboxGroups.ItemIndex;
  g_pub.Config['ui.pos'] := nil;
  g_pub.Config['ui.pos.form.width'] := Width;
  g_pub.Config['ui.pos.form.height'] := Height;
  g_pub.SaveConfig;
end;

{ ==============================================================================
  添加条目
  =============================================================================== }
procedure TFormMain.miAddItemClick(Sender: TObject);
begin
  FormItemEdit := TFormItemEdit.Create(nil);
  FormItemEdit.Caption := '添加条目';
  FHasPopWin := True;
  FormItemEdit.edtCaption.SetFocus;
  FormItemEdit.ShowModal(
    procedure(AResult: TModalResult)
    var
      item: TRJSON;
    begin
      FHasPopWin := False;
      if AResult = mrOK then
      begin
        item['caption'] := FormItemEdit.edtCaption.Text;
        item['exefile'] := FormItemEdit.edtExefile.Text;
        item['param'] := FormItemEdit.edtParam.Text;
        item['work_dir'] := FormItemEdit.edtWorkDir.Text;
        item['new_instance'] := FormItemEdit.cbNewInstance.IsChecked;
        item['runas'] := FormItemEdit.cbRunas.IsChecked;
        item['icon'] := FormItemEdit.ImageBase64;
        FItemList.JsonData['items'].Add(item);
        FItemList.Init;
        FItemList.Selected := FItemList.Last;
        g_pub.SaveConfig;
      end;
    end);
  FreeAndNil(FormItemEdit);
end;

{ ===============================================================================
  粘贴条目
  =============================================================================== }
procedure TFormMain.OnPasteItemClick(Sender: TObject);
begin
  if g_pub.ItemClipboard.IsNil or (g_pub.Groupindex < 0) then
    Exit;
  FItemList.JsonData['items'].Add(g_pub.ItemClipboard);
  FItemList.Init;
  FItemList.Selected := FItemList.Last;
  g_pub.SaveConfig;
end;

{ ===============================================================================
  初始化组列表
  =============================================================================== }
procedure TFormMain.InitListBox(AIndex: Integer);

var
  lstItem: TGroupListBoxItem;
begin;
  lstboxGroups.Clear;
  for var item in g_pub.Config['groups.items'] do
  begin
    lstItem := TGroupListBoxItem.Create(lstboxGroups);
    lstItem.Text := item['caption'].ToStr('noname');
    lstItem.ItemData.Detail := item['remark'].ToStr;
    if not BitmapFromBase64(lstItem.FImage.Bitmap,
      item['icon'].ToStr) then
      lstItem.FImage.Bitmap.Assign(g_pub.FormGod.imgNoPic.Bitmap);
    lstboxGroups.AddObject(lstItem);
  end;
  if (AIndex >= 0) and (AIndex < g_pub.Config['groups.items'].Count) then
    lstboxGroups.ItemIndex := AIndex;
end;

{ ===============================================================================
  添加组
  =============================================================================== }
procedure TFormMain.miAddGroupClick(Sender: TObject);
begin
  FHasPopWin := True;
  FormGroupEdit := TFormGroupEdit.Create(nil);
  FormGroupEdit.Caption := '添加组';
  FormGroupEdit.ShowModal(
    procedure(AResult: TModalResult)
    var
      lstItem: TGroupListBoxItem;
    begin
      FHasPopWin := False;
      if AResult = mrOK then
      begin
        lstItem := TGroupListBoxItem.Create(lstboxGroups);
        lstboxGroups.AddObject(lstItem);
        lstItem.JsonData['caption'] := FormGroupEdit.edtCaption.Text;
        lstItem.JsonData['remark'] := FormGroupEdit.edtRemark.Text;
        lstItem.JsonData['icon'] := FormGroupEdit.ImageBase64;
        lstItem.JsonData['item_size'] := FormGroupEdit.ItemSize;
        InitListBox(lstItem.Index);
        g_pub.SaveConfig;
      end;
    end);
  FreeAndNil(FormGroupEdit);
end;

{ ===============================================================================
  删除组
  =============================================================================== }
procedure TFormMain.miDelGroupClick(Sender: TObject);

var
  item: TGroupListBoxItem;
begin
  if lstboxGroups.Selected = nil then
    Exit;
  FHasPopWin := True;
  TDialogservice.MessageDialog('确定要删除【' + lstboxGroups.Selected.Text + '】么？', TMsgDlgType.mtConfirmation, [TMsgDlgBtn.mbYes, TMsgDlgBtn.mbNo], TMsgDlgBtn.mbNo, 0,
    procedure(const AResult: TModalResult)
    begin
      FHasPopWin := False;
      if AResult = mrYes then
      begin
        FItemList.Clear;
        item := lstboxGroups.Selected as TGroupListBoxItem;
        item.JsonData.Delete;
        InitListBox;
        g_pub.SaveConfig;
      end;
    end);
end;

{ ===============================================================================
  编辑组
  =============================================================================== }
procedure TFormMain.miEditGroupNameClick(Sender: TObject);

var
  item: TGroupListBoxItem;
begin
  if not (lstboxGroups.Selected is TGroupListBoxItem) then
    Exit;
  item := lstboxGroups.Selected as TGroupListBoxItem;
  FHasPopWin := True;
  FormGroupEdit := TFormGroupEdit.Create(nil);
  FormGroupEdit.edtCaption.Text := item.Text;
  FormGroupEdit.edtRemark.Text := item.ItemData.Detail;
  FormGroupEdit.ImageBase64 := item.JsonData['icon'].ToStr('');
  FormGroupEdit.ItemSize := item.JsonData['item_size'].ToStr('standard');
  FormGroupEdit.ShowModal(
    procedure(AResult: TModalResult)
    begin
      FHasPopWin := False;
      if AResult = mrOK then
      begin
        item.JsonData['caption'] := FormGroupEdit.edtCaption.Text;
        item.JsonData['remark'] := FormGroupEdit.edtRemark.Text;
        item.JsonData['icon'] := FormGroupEdit.ImageBase64;
        item.JsonData['item_size'] := FormGroupEdit.ItemSize;
        InitListBox(item.Index);
        g_pub.SaveConfig;
      end;
    end);
  FreeAndNil(FormGroupEdit);
end;

{ ===============================================================================
  自动隐藏
  =============================================================================== }
procedure TFormMain.imgAutoHideClick(Sender: TObject);
begin
  effectAutoHide.Enabled := not effectAutoHide.Enabled;
  if g_pub.Config['ui.auto_hide'].ToBool <> effectAutoHide.Enabled then
  begin
    g_pub.Config['ui.auto_hide'] := effectAutoHide.Enabled;
    g_pub.SaveConfig;
  end;
end;

end.
