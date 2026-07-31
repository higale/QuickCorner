program QuickCorner;

uses
  System.StartUpCopy,
  System.SysUtils,
  FMX.Forms,
  DesktopUtils in 'utils\DesktopUtils.pas',
  FMXTrayIcon in 'utils\FMXTrayIcon.pas',
  ThemeManager in 'utils\ThemeManager.pas',
  fmMain in 'fmMain.pas' {FormMain} ,
  rjson in 'utils\rjson.pas',
  WinSizeUtil in 'utils\WinSizeUtil.pas',
  pub in 'pub.pas',
  frmShortcutItem in 'frmShortcutItem.pas' {ShortcutItem: TFrame} ,
  common in 'utils\common.pas',
  fmItemEdit in 'fmItemEdit.pas' {FormItemEdit} ,
  fmGroupEdit in 'fmGroupEdit.pas' {FormGroupEdit} ,
  fmGod in 'fmGod.pas' {FormGod} ,
  fmAbout in 'fmAbout.pas' {FormAbout} ,
  fmSettings in 'fmSettings.pas' {FormSettings};

{$R *.res}


begin
{$IFDEF DEBUG}
  ReportMemoryLeaksOnShutdown := True;
{$ENDIF}
  Application.Initialize;
  try
    try
      if AcquireSingleInstance then
      begin
        g_pub := TPub.Create;
        try
          Application.CreateForm(TFormGod, FormGod);
          try
            Application.Run;
          finally
            FreeAndNil(FormGod);
          end;
        finally
          FreeAndNil(g_pub);
        end;
      end;
    except
      on E: Exception do
        Application.ShowException(E);
    end;
  finally
    ReleaseDesktopResources;
  end;

end.
