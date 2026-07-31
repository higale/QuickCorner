unit fmSettings;

interface

uses
  System.SysUtils, System.Types, System.UITypes, System.Classes, System.Variants,
  FMX.Types, FMX.Controls, FMX.Forms, FMX.Graphics, FMX.Dialogs, FMX.StdCtrls,
  FMX.Effects, FMX.Filter.Effects, FMX.Objects, FMX.Layouts,
  FMX.Controls.Presentation, FMX.Edit, FMX.EditBox, FMX.SpinBox, FMX.Ani;

type
  TFormSettings = class(TForm)
    btnOK: TCornerButton;
    spinboxColnum: TSpinBox;
    Label1: TLabel;
    Label2: TLabel;
    tracbarGroupItemHeight: TSpinBox;
    chkLeftTop: TCheckBox;
    chkRightBottom: TCheckBox;
    chkRightTop: TCheckBox;
    chkLeftBottom: TCheckBox;
    rbAuto: TRadioButton;
    rbLignt: TRadioButton;
    rbDark: TRadioButton;
    procedure spinboxColnumChange(Sender: TObject);
    procedure FormClose(Sender: TObject; var Action: TCloseAction);
    procedure FormShow(Sender: TObject);
    procedure tracbarGroupItemHeightChange(Sender: TObject);
    procedure rbThemeChange(Sender: TObject);
    procedure btnOKClick(Sender: TObject);
    procedure FormCreate(Sender: TObject);
  private
    FSettingsLoaded: Boolean;
    FUpdatingTheme: Boolean;
  public
    procedure SaveSettings;
  end;

var
  FormSettings: TFormSettings;

implementation

{$R *.fmx}


uses pub, DesktopUtils, ThemeManager;

procedure TFormSettings.btnOKClick(Sender: TObject);
begin
  Close;
end;

procedure TFormSettings.FormClose(Sender: TObject; var Action: TCloseAction);
begin
  SaveSettings;
end;

procedure TFormSettings.FormCreate(Sender: TObject);
begin
  g_pub.ThemeManager.ApplyToForm(Self);
end;

procedure TFormSettings.SaveSettings;
begin
  if not FSettingsLoaded then
    Exit;
  g_pub.Config['ui.group_list.colnums'] := Round(spinboxColnum.Value);
  g_pub.Config['ui.group_list.item_height'] := tracbarGroupItemHeight.Value;
  g_pub.Config['ui.hot_corners.top_left'] := chkLeftTop.IsChecked;
  g_pub.Config['ui.hot_corners.top_right'] := chkRightTop.IsChecked;
  g_pub.Config['ui.hot_corners.bottom_left'] := chkLeftBottom.IsChecked;
  g_pub.Config['ui.hot_corners.bottom_right'] := chkRightBottom.IsChecked;
  g_pub.ReloadHotCorners;
  g_pub.SaveConfig;
end;

procedure TFormSettings.FormShow(Sender: TObject);
begin
  PlacePopupFormNearOwner(Self, g_pub.FormMain);
  spinboxColnum.Value := g_pub.Config['ui.group_list.colnums'].ToInt(1);
  tracbarGroupItemHeight.Value := g_pub.Config['ui.group_list.item_height'].ToFloat(35.0);
  chkLeftTop.IsChecked := g_pub.Config['ui.hot_corners.top_left'].ToBool(False);
  chkRightTop.IsChecked := g_pub.Config['ui.hot_corners.top_right'].ToBool(False);
  chkLeftBottom.IsChecked := g_pub.Config['ui.hot_corners.bottom_left'].ToBool(False);
  chkRightBottom.IsChecked := g_pub.Config['ui.hot_corners.bottom_right'].ToBool(True);
  FUpdatingTheme := True;
  try
    rbAuto.IsChecked := g_pub.ThemeMode = tmSystem;
    rbLignt.IsChecked := g_pub.ThemeMode = tmLight;
    rbDark.IsChecked := g_pub.ThemeMode = tmDark;
  finally
    FUpdatingTheme := False;
  end;
  FSettingsLoaded := True;
  g_pub.ThemeManager.ApplyToForm(Self);
end;

procedure TFormSettings.rbThemeChange(Sender: TObject);
begin
  if FUpdatingTheme or not(Sender as TRadioButton).IsChecked then
    Exit;
  if Sender = rbAuto then
    g_pub.SetThemeMode(tmSystem)
  else if Sender = rbLignt then
    g_pub.SetThemeMode(tmLight)
  else
    g_pub.SetThemeMode(tmDark);
end;

procedure TFormSettings.spinboxColnumChange(Sender: TObject);
begin
  g_pub.FormMain.lstboxGroups.Columns := Round(spinboxColnum.Value);
end;

procedure TFormSettings.tracbarGroupItemHeightChange(Sender: TObject);
begin
  g_pub.FormMain.lstboxGroups.ItemHeight := tracbarGroupItemHeight.Value;
end;

end.
