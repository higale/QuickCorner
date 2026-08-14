unit fmItemEdit;

interface

uses
  System.SysUtils, System.Types, System.UITypes, System.Classes, System.Variants,
  FMX.Types, FMX.Controls, FMX.Forms, FMX.Graphics, FMX.Dialogs, FMX.Objects,
  FMX.StdCtrls, FMX.Edit, FMX.Controls.Presentation, FMX.Effects, FMX.Surfaces,
  FMX.Filter.Effects, FMX.Layouts, System.IOUtils, System.UIConsts, FMX.Menus;

type
  TFormItemEdit = class(TForm)
    btnCanel: TCornerButton;
    btnOK: TCornerButton;
    cbNewInstance: TCheckBox;
    cbRunas: TCheckBox;
    edtExefile: TEdit;
    edtParam: TEdit;
    edtWorkDir: TEdit;
    edtCaption: TEdit;
    Label1: TLabel;
    Label2: TLabel;
    Label3: TLabel;
    Label4: TLabel;
    Rectangle1: TRectangle;
    imgIcon: TImage;
    OpenDialogImage: TOpenDialog;
    SaveDialogImage: TSaveDialog;
    pmImage: TPopupMenu;
    miLoad: TMenuItem;
    miSave: TMenuItem;
    lblExpEnvPath: TLabel;
    miLoadPro: TMenuItem;
    procedure imgIconClick(Sender: TObject);
    procedure FormShow(Sender: TObject);
    procedure FormDestroy(Sender: TObject);
    procedure miSaveClick(Sender: TObject);
    procedure edtWorkDirChangeTracking(Sender: TObject);
    procedure miLoadProClick(Sender: TObject);
    procedure imgIconDragDrop(Sender: TObject; const Data: TDragObject;
      const Point: TPointF);
    procedure imgIconDragOver(Sender: TObject; const Data: TDragObject;
      const Point: TPointF; var Operation: TDragOperation);
  private
    FImageBase64: string;
  public
    property ImageBase64: string read FImageBase64 write FImageBase64;
  end;

var
  FormItemEdit: TFormItemEdit;

implementation

{$R *.fmx}


uses common, pub, DesktopUtils;

procedure TFormItemEdit.edtWorkDirChangeTracking(Sender: TObject);
var
  strTmp: string;
begin
  strTmp := ExpandPath(edtWorkDir.Text);
  if strTmp <> edtWorkDir.Text then
  begin
    lblExpEnvPath.Text := strTmp;
  end
  else
  begin
    lblExpEnvPath.Text := '';
  end;
end;

procedure TFormItemEdit.FormDestroy(Sender: TObject);
begin
  g_pub.FormMain.BringToFront;
  g_pub.FormMain.Activate;
  g_pub.FormMain.lstboxGroups.SetFocus;
end;

procedure TFormItemEdit.FormShow(Sender: TObject);
begin
{$IFDEF MSWINDOWS}
  SaveDialogImage.Options := SaveDialogImage.Options +
    [TOpenOption.ofOverwritePrompt];
  cbNewInstance.Visible := False;
{$ENDIF}
{$IFDEF MACOS}
  cbRunas.Visible := False;
  cbNewInstance.Visible := True;
{$ENDIF}
  BitmapFromBase64(imgIcon.Bitmap, FImageBase64);
  PlacePopupFormNearOwner(Self, g_pub.FormMain);
  g_pub.ThemeManager.ApplyToForm(Self);
end;

procedure TFormItemEdit.imgIconClick(Sender: TObject);
var
  Bitmap: TBitMap;
begin
  OpenDialogImage.Title := '选择新图标';
  if OpenDialogImage.Execute then
  begin
    LoadIconFile(OpenDialogImage.FileName, imgIcon.Bitmap);
    Bitmap := imgIcon.MakeScreenshot;
    try
      FImageBase64 := BitmapToBase64(Bitmap);
    finally
      Bitmap.Free;
    end;
  end;
end;

procedure TFormItemEdit.imgIconDragDrop(Sender: TObject;
  const Data: TDragObject; const Point: TPointF);
var
  LIconBitmap: TBitmap;
  LScreenshot: TBitmap;
begin
  if Length(Data.Files) = 0 then
    Exit;
  LIconBitmap := TBitmap.Create;
  try
    try
      if not LoadIconFile(Data.Files[0], LIconBitmap) then
        Exit;
      imgIcon.Bitmap.Assign(LIconBitmap);
      LScreenshot := imgIcon.MakeScreenshot;
      try
        FImageBase64 := BitmapToBase64(LScreenshot);
      finally
        LScreenshot.Free;
      end;
    except
      on E: Exception do
        g_pub.ShowInfo(E.Message);
    end;
  finally
    LIconBitmap.Free;
  end;
end;

procedure TFormItemEdit.imgIconDragOver(Sender: TObject;
  const Data: TDragObject; const Point: TPointF;
  var Operation: TDragOperation);
begin
  if Length(Data.Files) > 0 then
{$IFDEF MSWINDOWS}
    Operation := TDragOperation.Link
{$ELSE}
    Operation := TDragOperation.Copy
{$ENDIF}
end;

procedure TFormItemEdit.miLoadProClick(Sender: TObject);
begin
  OpenDialogImage.Title := '选择新图标(使用原图不压缩)';
  if OpenDialogImage.Execute then
  begin
    LoadIconFile(OpenDialogImage.FileName, imgIcon.Bitmap);
    FImageBase64 := BitmapToBase64(imgIcon.Bitmap);
  end;
end;

procedure TFormItemEdit.miSaveClick(Sender: TObject);
begin
  SaveDialogImage.Title := '图标保存到';
  if SaveDialogImage.Execute then
  begin
    imgIcon.Bitmap.SaveToFile(SaveDialogImage.FileName);
  end;
end;

end.
