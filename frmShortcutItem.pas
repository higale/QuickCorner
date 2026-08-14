unit frmShortcutItem;

interface

uses
  rjson, DesktopUtils,
  System.SysUtils, System.Types, System.UITypes, System.Classes, System.Variants,
  FMX.Types, FMX.Graphics, FMX.Controls, FMX.Forms, FMX.Dialogs, FMX.StdCtrls,
  FMX.Objects, FMX.Controls.Presentation, System.Generics.Collections,
  FMX.Layouts, FMX.Ani, FMX.Menus;

const
  c_MinHorizontalGap = 1;

type
  TShortcutItemSize = (sisCompact, sisStandard, sisSpacious);

  TShortcutItemList = class;

  TShortcutItem = class(TFrame)
    rctBorder: TRectangle;
    imgIcon: TImage;
    lblText: TLabel;
    ColorAnimation1: TColorAnimation;
    imgAdmin: TImage;
    procedure rctBorderMouseDown(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Single);
    procedure ShortcutItemClick(Sender: TObject);
    procedure rctBorderDragOver(Sender: TObject; const Data: TDragObject; const Point: TPointF; var Operation: TDragOperation);
    procedure rctBorderDragDrop(Sender: TObject; const Data: TDragObject; const Point: TPointF);
    procedure rctBorderMouseUp(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Single);
    procedure rctBorderMouseMove(Sender: TObject; Shift: TShiftState; X, Y: Single);
  private
    class var
      FLister: TShortcutItemList;
  private
    FMouseDowned: Boolean;
    FMouseDownPos: TPointF;
    FDragJsonData: TRJSON;
    procedure ApplySize(AValue: TShortcutItemSize);
    function GetJsonData: TRJSON;
    function GetAdminMode: Boolean;
    procedure SetAdminMode(AValue: Boolean);
  public
    property JsonData: TRJSON read GetJsonData;
    property DragJsonData: TRJSON read FDragJsonData;
    property AdminMode: Boolean read GetAdminMode write SetAdminMode;
  public
    constructor Create(AOwner: TComponent); override;
  end;

  TShortcutItemList = class(TObjectList<TShortcutItem>)
  private
    FLayout: TFlowLayout;
    FMenuItemExecutable: TMenuItem;
    FMenuItemPaste: TMenuItem;
    FMenuItemSizeCompact: TMenuItem;
    FMenuItemSizeSpacious: TMenuItem;
    FMenuItemSizeStandard: TMenuItem;
    FMenuItemWorkDir: TMenuItem;
    FPopupMenu: TPopupMenu;
    FRefreshAfterDrag: Boolean;
    FSelected: TShortcutItem;
    FSizeMode: TShortcutItemSize;
    FItemWidth: Single;
    FItemHeight: Single;
    FColumnCount: Integer;
    procedure FinishDrag;
    procedure MoveItem(ASource, ATarget: TShortcutItem);
    procedure SetSelected(Value: TShortcutItem);
    procedure SetSizeMode(AValue: TShortcutItemSize);
    function GetJsonData: TRJSON;
  public
    property Layout: TFlowLayout read FLayout write FLayout;
    property Selected: TShortcutItem read FSelected write SetSelected;
    property JsonData: TRJSON read GetJsonData;
    property SizeMode: TShortcutItemSize read FSizeMode;
  private
    procedure OnDeleteClick(Sender: TObject);
    procedure OnEditClick(Sender: TObject);
    procedure OnCopyClick(Sender: TObject);
    procedure OnPasteClick(Sender: TObject);
    procedure OnExeFileClick(Sender: TObject);
    procedure OnItemSizeClick(Sender: TObject);
    procedure OnWorkDirClick(Sender: TObject);
    procedure PopupMenuPopup(Sender: TObject);
  public
    constructor Create(AFlowLayout: TFlowLayout);
    destructor Destroy; override;
  public
    procedure Init(AIndex: integer = -1);
    procedure RequestRefreshAfterDrag;
    procedure SetCurrentGroupSize(AValue: TShortcutItemSize);
    function Add(const Value: TShortcutItem): NativeInt;
    procedure Clear;
    procedure RecalcLayoutWidth;
    procedure RecalcLayoutHeight;
  end;

function ShortcutItemSizeToStr(AValue: TShortcutItemSize): string;
function StrToShortcutItemSize(const AValue: string): TShortcutItemSize;

implementation

{$R *.fmx}


uses common, pub, fmItemEdit;

type
  TShortcutItemMetrics = record
    Width: Single;
    Height: Single;
    IconSize: Single;
    FontSize: Single;
    TextHeight: Single;
    AdminSize: Single;
    VerticalGap: Single;
  end;

function GetShortcutItemMetrics(
  AValue: TShortcutItemSize): TShortcutItemMetrics;
begin
  case AValue of
    sisCompact:
      begin
        Result.Width := 64;
        Result.Height := 54;
        Result.IconSize := 20;
        Result.FontSize := 11;
        Result.TextHeight := 28;
        Result.AdminSize := 12;
        Result.VerticalGap := 6;
      end;
    sisSpacious:
      begin
        Result.Width := 96;
        Result.Height := 72;
        Result.IconSize := 28;
        Result.FontSize := 12;
        Result.TextHeight := 36;
        Result.AdminSize := 16;
        Result.VerticalGap := 10;
      end;
  else
    begin
      Result.Width := 80;
      Result.Height := 62;
      Result.IconSize := 24;
      Result.FontSize := 12;
      Result.TextHeight := 32;
      Result.AdminSize := 16;
      Result.VerticalGap := 10;
    end;
  end;
end;

function ShortcutItemSizeToStr(AValue: TShortcutItemSize): string;
begin
  case AValue of
    sisCompact:
      Result := 'compact';
    sisSpacious:
      Result := 'spacious';
  else
    Result := 'standard';
  end;
end;

function StrToShortcutItemSize(const AValue: string): TShortcutItemSize;
begin
  if SameText(AValue, 'compact') then
    Result := sisCompact
  else if SameText(AValue, 'spacious') then
    Result := sisSpacious
  else
    Result := sisStandard;
end;

procedure TShortcutItemList.Init(AIndex: integer);
var
  LGroupData: TRJSON;
  scItem: TShortcutItem;
  strTmp: string;
begin
  Clear;
  LGroupData := GetJsonData;
  if LGroupData.IsNil then
    Exit;
  SetSizeMode(StrToShortcutItemSize(
    LGroupData['item_size'].ToStr('standard')));
  for var item in LGroupData['items'] do
  begin
    scItem := TShortcutItem.Create(nil);
    scItem.ApplySize(FSizeMode);
    scItem.lblText.Text := item['caption'].ToStr('noname');
    scItem.rctBorder.Hint := '|' + item['exefile'].ToStr('');
    scItem.AdminMode := item['runas'].ToBool(false);
    strTmp := item['icon'].ToStr('');
    if strTmp <> '' then
    begin
      BitmapFromBase64(scItem.imgIcon.Bitmap, strTmp);
    end;
    Add(scItem);
  end;
  if (AIndex >= 0) and (AIndex < Count) then
    Selected := Items[AIndex];
end;

procedure TShortcutItemList.MoveItem(ASource, ATarget: TShortcutItem);
var
  LSourceIndex: Integer;
  LTargetIndex: Integer;
begin
  if (ASource = nil) or (ATarget = nil) or (ASource = ATarget) then
    Exit;
  LSourceIndex := IndexOf(ASource);
  LTargetIndex := IndexOf(ATarget);
  if (LSourceIndex < 0) or (LTargetIndex < 0) then
    Exit;

  JsonData['items'][LSourceIndex].MoveTo(LTargetIndex);
  Move(LSourceIndex, LTargetIndex);
  ASource.Index := LTargetIndex;
  Selected := ASource;
  RecalcLayoutHeight;
  g_pub.SaveConfig;
end;

procedure TShortcutItemList.FinishDrag;
begin
  if not FRefreshAfterDrag then
    Exit;
  FRefreshAfterDrag := False;
  g_pub.FormMain.QueueItemListRefresh;
end;

procedure TShortcutItemList.RequestRefreshAfterDrag;
begin
  FRefreshAfterDrag := True;
end;

function TShortcutItemList.Add(const Value: TShortcutItem): NativeInt;
begin
  Result := inherited;
  if FLayout <> nil then
  begin
    FLayout.AddObject(Value);
    RecalcLayoutHeight;
  end;
end;

procedure TShortcutItemList.Clear;
begin
  inherited;
  FSelected := nil;
end;

procedure TShortcutItemList.RecalcLayoutWidth;
var
  n: integer;
begin
  n := Trunc(FLayout.Width / (FItemWidth + c_MinHorizontalGap));
  if n < 1 then
    n := 1;
  FColumnCount := n;
  FLayout.HorizontalGap := (FLayout.Width - n * FItemWidth) / n;
  if FLayout.HorizontalGap < 0 then
    FLayout.HorizontalGap := 0;
end;

procedure TShortcutItemList.PopupMenuPopup(Sender: TObject);
begin
  FMenuItemPaste.Enabled := not g_pub.ItemClipboard.IsNil;
  FMenuItemSizeCompact.IsChecked := FSizeMode = sisCompact;
  FMenuItemSizeStandard.IsChecked := FSizeMode = sisStandard;
  FMenuItemSizeSpacious.IsChecked := FSizeMode = sisSpacious;
  if FSelected = nil then
  begin
    FMenuItemExecutable.Enabled := False;
    FMenuItemWorkDir.Enabled := False;
    Exit;
  end;
  FMenuItemExecutable.Enabled :=
    FSelected.JsonData['exefile'].ToStr <> '';
  FMenuItemWorkDir.Enabled :=
    FSelected.JsonData['work_dir'].ToStr <> '';
end;

constructor TShortcutItemList.Create(AFlowLayout: TFlowLayout);
var
  LMetrics: TShortcutItemMetrics;
  LSizeMenu: TMenuItem;
  miTmp: TMenuItem;
begin
  inherited Create;
  TShortcutItem.FLister := Self;
  FRefreshAfterDrag := False;
  FSelected := nil;
  FLayout := AFlowLayout;
  FSizeMode := sisStandard;
  LMetrics := GetShortcutItemMetrics(FSizeMode);
  FItemWidth := LMetrics.Width;
  FItemHeight := LMetrics.Height;
  FLayout.VerticalGap := LMetrics.VerticalGap;
  RecalcLayoutWidth;
  FPopupMenu := TPopupMenu.Create(nil);
  FPopupMenu.OnPopup := PopupMenuPopup;

  miTmp := TMenuItem.Create(FPopupMenu);
  miTmp.Text := '编辑';
  miTmp.OnClick := OnEditClick;
  FPopupMenu.AddObject(miTmp);

  miTmp := TMenuItem.Create(FPopupMenu);
  miTmp.Text := '复制';
  miTmp.OnClick := OnCopyClick;
  FPopupMenu.AddObject(miTmp);

  FMenuItemPaste := TMenuItem.Create(FPopupMenu);
  FMenuItemPaste.Text := '粘贴';
  FMenuItemPaste.OnClick := OnPasteClick;
  FPopupMenu.AddObject(FMenuItemPaste);

  miTmp := TMenuItem.Create(FPopupMenu);
  miTmp.Text := '-';
  FPopupMenu.AddObject(miTmp);

  miTmp := TMenuItem.Create(FPopupMenu);
  miTmp.Text := '增加 +';
  miTmp.OnClick := g_pub.FormMain.miAddItemClick;
  FPopupMenu.AddObject(miTmp);

  miTmp := TMenuItem.Create(FPopupMenu);
  miTmp.Text := '删除 -';
  miTmp.OnClick := OnDeleteClick;
  FPopupMenu.AddObject(miTmp);

  miTmp := TMenuItem.Create(FPopupMenu);
  miTmp.Text := '-';
  FPopupMenu.AddObject(miTmp);

  FMenuItemExecutable := TMenuItem.Create(FPopupMenu);
  FMenuItemExecutable.Text := '程序文件';
  FMenuItemExecutable.OnClick := OnExeFileClick;
  FPopupMenu.AddObject(FMenuItemExecutable);

  FMenuItemWorkDir := TMenuItem.Create(FPopupMenu);
  FMenuItemWorkDir.Text := '工作目录';
  FMenuItemWorkDir.OnClick := OnWorkDirClick;
  FPopupMenu.AddObject(FMenuItemWorkDir);

  miTmp := TMenuItem.Create(FPopupMenu);
  miTmp.Text := '-';
  FPopupMenu.AddObject(miTmp);

  LSizeMenu := TMenuItem.Create(FPopupMenu);
  LSizeMenu.Text := '布局';
  FPopupMenu.AddObject(LSizeMenu);

  FMenuItemSizeCompact := TMenuItem.Create(FPopupMenu);
  FMenuItemSizeCompact.Text := '紧凑';
  FMenuItemSizeCompact.OnClick := OnItemSizeClick;
  LSizeMenu.AddObject(FMenuItemSizeCompact);

  FMenuItemSizeStandard := TMenuItem.Create(FPopupMenu);
  FMenuItemSizeStandard.Text := '标准';
  FMenuItemSizeStandard.OnClick := OnItemSizeClick;
  LSizeMenu.AddObject(FMenuItemSizeStandard);

  FMenuItemSizeSpacious := TMenuItem.Create(FPopupMenu);
  FMenuItemSizeSpacious.Text := '宽松';
  FMenuItemSizeSpacious.OnClick := OnItemSizeClick;
  LSizeMenu.AddObject(FMenuItemSizeSpacious);
end;

procedure TShortcutItemList.SetSizeMode(AValue: TShortcutItemSize);
var
  LMetrics: TShortcutItemMetrics;
  LItem: TShortcutItem;
begin
  FSizeMode := AValue;
  LMetrics := GetShortcutItemMetrics(FSizeMode);
  FItemWidth := LMetrics.Width;
  FItemHeight := LMetrics.Height;
  FLayout.VerticalGap := LMetrics.VerticalGap;
  FLayout.BeginUpdate;
  try
    for LItem in Self do
      LItem.ApplySize(FSizeMode);
  finally
    FLayout.EndUpdate;
  end;
  RecalcLayoutWidth;
  RecalcLayoutHeight;
end;

destructor TShortcutItemList.Destroy;
begin
  FPopupMenu.Free;
  inherited;
end;

procedure TShortcutItemList.SetSelected(Value: TShortcutItem);
begin
  if FSelected = Value then
    Exit;
  if FSelected <> nil then
  begin
    FSelected.rctBorder.Stroke.Color := $0;
  end;
  FSelected := Value;
  if FSelected <> nil then
  begin
    FSelected.rctBorder.Stroke.Color := $20808080;
  end;
end;

function TShortcutItemList.GetJsonData: TRJSON;
begin
  if g_pub.GroupIndex < 0 then
    Exit(nil);
  Result := g_pub.Config['groups.items'][g_pub.GroupIndex];
end;

// 删除
procedure TShortcutItemList.OnDeleteClick(Sender: TObject);
begin
  if FSelected = nil then
    Exit;
  FSelected.JsonData.Delete;
  Delete(FSelected.Index);
  FSelected := nil;
  RecalcLayoutHeight;
  g_pub.SaveConfig;
end;

// 编辑
procedure TShortcutItemList.OnEditClick(Sender: TObject);
begin
  if FSelected = nil then
    Exit;
  FormItemEdit := TFormItemEdit.Create(nil);
  FormItemEdit.edtCaption.Text := FSelected.JsonData['caption'];
  FormItemEdit.edtExefile.Text := FSelected.JsonData['exefile'];
  FormItemEdit.edtParam.Text := FSelected.JsonData['param'];
  FormItemEdit.edtWorkDir.Text := FSelected.JsonData['work_dir'];
  FormItemEdit.ImageBase64 := FSelected.JsonData['icon'].ToStr('');
  FormItemEdit.cbNewInstance.IsChecked :=
    FSelected.JsonData['new_instance'].ToBool(False);
  FormItemEdit.cbRunas.IsChecked := FSelected.JsonData['runas'].ToBool(false);
  g_pub.FormMain.HasPopWin := True;
  FormItemEdit.edtCaption.SetFocus;
  FormItemEdit.ShowModal(
    procedure(AResult: TModalResult)
    begin
      g_pub.FormMain.HasPopWin := false;
      if AResult = mrOK then
      begin
        FSelected.JsonData['caption'] := FormItemEdit.edtCaption.Text;
        FSelected.JsonData['exefile'] := FormItemEdit.edtExefile.Text;
        FSelected.JsonData['param'] := FormItemEdit.edtParam.Text;
        FSelected.JsonData['work_dir'] := FormItemEdit.edtWorkDir.Text;
        FSelected.JsonData['new_instance'] :=
          FormItemEdit.cbNewInstance.IsChecked;
        FSelected.JsonData['runas'] := FormItemEdit.cbRunas.IsChecked;
        FSelected.JsonData['icon'] := FormItemEdit.ImageBase64;
        g_pub.SaveConfig;
        FSelected.lblText.Text := FormItemEdit.edtCaption.Text;
        FSelected.rctBorder.Hint := '|' + FormItemEdit.edtExefile.Text;
        FSelected.AdminMode := FormItemEdit.cbRunas.IsChecked;
        if FormItemEdit.ImageBase64 <> '' then
          BitmapFromBase64(FSelected.imgIcon.Bitmap, FormItemEdit.ImageBase64)
        else
          FSelected.imgIcon.Bitmap.Clear(0);
      end;
    end);
  FreeAndNil(FormItemEdit)
end;

// 定位到程序文件
procedure TShortcutItemList.OnExeFileClick(Sender: TObject);
var
  LError: string;
begin
  if FSelected = nil then
    Exit;
  if not RevealFile(FSelected.JsonData['exefile'], LError) then
    g_pub.ShowInfo(LError);
end;

// 定位到工作目录
procedure TShortcutItemList.OnWorkDirClick(Sender: TObject);
var
  LError: string;
begin
  if FSelected = nil then
    Exit;
  if not OpenDirectory(FSelected.JsonData['work_dir'], LError) then
    g_pub.ShowInfo(LError);
end;

procedure TShortcutItemList.OnItemSizeClick(Sender: TObject);
begin
  if Sender = FMenuItemSizeCompact then
    SetCurrentGroupSize(sisCompact)
  else if Sender = FMenuItemSizeSpacious then
    SetCurrentGroupSize(sisSpacious)
  else
    SetCurrentGroupSize(sisStandard);
end;

procedure TShortcutItemList.OnCopyClick(Sender: TObject);
begin
  if FSelected = nil then
    Exit;
  g_pub.ItemClipboard.Reset;
  g_pub.ItemClipboard := FSelected.JsonData.CloneJValue;
end;

procedure TShortcutItemList.OnPasteClick(Sender: TObject);
begin
  if g_pub.ItemClipboard.IsNil or JsonData.IsNil then
    Exit;
  JsonData['items'].Add(g_pub.ItemClipboard.CloneJValue);
  Init(Count);
  g_pub.SaveConfig;
end;

procedure TShortcutItemList.SetCurrentGroupSize(
  AValue: TShortcutItemSize);
var
  LGroupData: TRJSON;
begin
  LGroupData := JsonData;
  if LGroupData.IsNil or (FSizeMode = AValue) then
    Exit;
  LGroupData['item_size'] := ShortcutItemSizeToStr(AValue);
  Init;
  g_pub.SaveConfig;
end;

// 计算容器高度
procedure TShortcutItemList.RecalcLayoutHeight;
var
  LRowCount: Integer;
begin
  if Count > 0 then
  begin
    if FColumnCount < 1 then
      RecalcLayoutWidth;
    LRowCount := (Count + FColumnCount - 1) div FColumnCount;
    FLayout.Height := LRowCount * FItemHeight +
      (LRowCount - 1) * FLayout.VerticalGap;
  end
  else
  begin
    FLayout.Height := 10;
  end;
end;

procedure TShortcutItem.ShortcutItemClick(Sender: TObject);
var
  LRequest: TLaunchRequest;
  LError: string;
begin
  LRequest.Target := JsonData['exefile'];
  LRequest.Arguments := JsonData['param'];
  LRequest.WorkingDirectory := JsonData['work_dir'];
  LRequest.ForceNewInstance := JsonData['new_instance'].ToBool(False);
  LRequest.RunAsAdministrator := JsonData['runas'].ToBool(False);
  try
    if not Launch(LRequest, LError) then
      g_pub.ShowInfo(LError)
    else if not g_pub.FormMain.effectAutoHide.Enabled then
    begin
      g_pub.FormMain.Close;
    end;
  except
    on E: Exception do
    begin
      g_pub.ShowInfo(E.Message);
    end;
  end;
end;

constructor TShortcutItem.Create(AOwner: TComponent);
begin
  inherited;
  FMouseDowned := false;
end;

procedure TShortcutItem.ApplySize(AValue: TShortcutItemSize);
var
  LMetrics: TShortcutItemMetrics;
begin
  LMetrics := GetShortcutItemMetrics(AValue);
  Width := LMetrics.Width;
  Height := LMetrics.Height;
  imgIcon.SetBounds((Width - LMetrics.IconSize) / 2, 6,
    LMetrics.IconSize, LMetrics.IconSize);
  lblText.Height := LMetrics.TextHeight;
  lblText.TextSettings.Font.Size := LMetrics.FontSize;
  imgAdmin.SetBounds(imgIcon.Position.X + imgIcon.Width -
    LMetrics.AdminSize / 4, 3, LMetrics.AdminSize, LMetrics.AdminSize);
end;

function TShortcutItem.GetJsonData: TRJSON;
begin
  if g_pub.GroupIndex < 0 then
    Exit(nil);
  Result := FLister.JsonData['items'][Index];
end;

function TShortcutItem.GetAdminMode: Boolean;
begin
  Result := imgAdmin.Visible;
end;

procedure TShortcutItem.SetAdminMode(AValue: Boolean);
begin
  imgAdmin.Visible := AValue;
end;

procedure TShortcutItem.rctBorderDragDrop(Sender: TObject; const Data: TDragObject; const Point: TPointF);
begin
  if Length(Data.Files) > 0 then
    g_pub.FormMain.AddDroppedFilesToGroup(Data.Files, g_pub.GroupIndex, Index)
  else if (Data.Source is TShortcutItem) and (Data.Source <> Self) then
    FLister.MoveItem(TShortcutItem(Data.Source), Self);
end;

procedure TShortcutItem.rctBorderDragOver(Sender: TObject; const Data: TDragObject; const Point: TPointF; var Operation: TDragOperation);
begin
  if Length(Data.Files) > 0 then
{$IFDEF MSWINDOWS}
    Operation := TDragOperation.Link
{$ELSE}
    Operation := TDragOperation.Copy
{$ENDIF}
  else if (Data.Source is TShortcutItem) and (Data.Source <> Self) then
    Operation := TDragOperation.Move;
end;

procedure TShortcutItem.rctBorderMouseDown(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Single);
begin
  FLister.Selected := Self;
  if Button = TMouseButton.mbRight then
  begin
    FLister.FPopupMenu.PopupComponent := Self;
    FLister.FPopupMenu.Popup(Screen.MousePos.X, Screen.MousePos.Y);
  end
  else if Button = TMouseButton.mbLeft then
  begin
    FDragJsonData.Reset;
    FDragJsonData := JsonData;
    FMouseDownPos := Screen.MousePos;
    FMouseDowned := True;
  end;
end;

procedure TShortcutItem.rctBorderMouseMove(Sender: TObject; Shift: TShiftState; X, Y: Single);
begin
  if not FMouseDowned then
    Exit;
  if not(ssLeft in Shift) then
  begin
    FMouseDowned := false;
    Exit;
  end;
  if FMouseDowned and ((Abs(FMouseDownPos.X - Screen.MousePos.X) > 10) or (Abs(FMouseDownPos.Y - Screen.MousePos.Y) > 10)) then
  begin
    FMouseDowned := False;
    try
      BeginAutoDrag;
    finally
      FLister.FinishDrag;
    end;
  end;
end;

procedure TShortcutItem.rctBorderMouseUp(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Single);
begin
  FMouseDowned := false;
end;

end.
