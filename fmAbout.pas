unit fmAbout;

interface

uses
  System.SysUtils, System.Types, System.UITypes, System.Classes, System.Variants,
  FMX.Types, FMX.Controls, FMX.Forms, FMX.Graphics, FMX.Dialogs,
  FMX.Controls.Presentation, FMX.StdCtrls, FMX.Objects, FMX.Layouts,
  FMX.Effects, FMX.Filter.Effects;

type
  TFormAbout = class(TForm)
    pnlFrame: TPanel;
    btnOK: TCornerButton;
    Image1: TImage;
    lblText: TLabel;
    lblGit: TLabel;
    lblBY: TLabel;
    procedure FormShow(Sender: TObject);
    procedure lblGitClick(Sender: TObject);
  private
    { Private declarations }
  public
    { Public declarations }
  end;

var
  FormAbout: TFormAbout;

implementation

{$R *.fmx}


uses pub, DesktopUtils;

procedure TFormAbout.FormShow(Sender: TObject);
begin
  lblText.Text := app_name;
  lblBY.Text := g_pub.AppVersion + ' by gale 2026';
  lblGit.Text := url_project;
  PlacePopupFormNearOwner(Self, g_pub.FormMain);
  g_pub.ThemeManager.ApplyToForm(Self);
end;

procedure TFormAbout.lblGitClick(Sender: TObject);
var
  LError: string;
begin
  if not OpenExternal(lblGit.Text, LError) then
    g_pub.ShowInfo(LError);
end;

end.
