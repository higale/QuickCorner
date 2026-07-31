unit fmGroupEdit;

interface

uses
  System.SysUtils, System.Types, System.UITypes, System.Classes, System.Variants,
  FMX.Types, FMX.Controls, FMX.Forms, FMX.Graphics, FMX.Dialogs, FMX.Effects,
  FMX.Filter.Effects, FMX.Objects, FMX.Layouts, FMX.StdCtrls, FMX.Edit,
  FMX.Controls.Presentation, FMX.Menus;

type
  TFormGroupEdit = class(TForm)
    btnCanel: TCornerButton;
    btnOK: TCornerButton;
    edtRemark: TEdit;
    edtCaption: TEdit;
    Label1: TLabel;
    Rectangle1: TRectangle;
    imgIcon: TImage;
    OpenDialogImage: TOpenDialog;
    SaveDialogImage: TSaveDialog;
    pmImage: TPopupMenu;
    miLoad: TMenuItem;
    miSave: TMenuItem;
    miLoadPro: TMenuItem;
    rbCompact: TRadioButton;
    rbStandard: TRadioButton;
    rbSpacious: TRadioButton;
    procedure FormShow(Sender: TObject);
    procedure imgIconClick(Sender: TObject);
    procedure miSaveClick(Sender: TObject);
    procedure miLoadProClick(Sender: TObject);
    procedure imgIconDragDrop(Sender: TObject; const Data: TDragObject;
      const Point: TPointF);
    procedure imgIconDragOver(Sender: TObject; const Data: TDragObject;
      const Point: TPointF; var Operation: TDragOperation);
  private
    FImageBase64: string;
    FItemSize: string;
    function GetItemSize: string;
    procedure SetItemSize(const AValue: string);
  public
    property ImageBase64: string read FImageBase64 write FImageBase64;
    property ItemSize: string read GetItemSize write SetItemSize;
  end;

var
  FormGroupEdit: TFormGroupEdit;

implementation

{$R *.fmx}


uses pub, common, DesktopUtils, frmShortcutItem;

procedure TFormGroupEdit.FormShow(Sender: TObject);
begin
{$IFDEF MSWINDOWS}
  SaveDialogImage.Options := SaveDialogImage.Options +
    [TOpenOption.ofOverwritePrompt];
{$ENDIF}
  case StrToShortcutItemSize(FItemSize) of
    sisCompact:
      rbCompact.IsChecked := True;
    sisSpacious:
      rbSpacious.IsChecked := True;
  else
    rbStandard.IsChecked := True;
  end;
  BitmapFromBase64(imgIcon.Bitmap, FImageBase64);
  PlacePopupFormNearOwner(Self, g_pub.FormMain);
  g_pub.ThemeManager.ApplyToForm(Self);
end;

function TFormGroupEdit.GetItemSize: string;
begin
  if rbCompact.IsChecked then
    Result := ShortcutItemSizeToStr(sisCompact)
  else if rbSpacious.IsChecked then
    Result := ShortcutItemSizeToStr(sisSpacious)
  else
    Result := ShortcutItemSizeToStr(sisStandard);
end;

procedure TFormGroupEdit.SetItemSize(const AValue: string);
begin
  FItemSize := AValue;
end;

procedure TFormGroupEdit.imgIconClick(Sender: TObject);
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

procedure TFormGroupEdit.imgIconDragDrop(Sender: TObject;
  const Data: TDragObject; const Point: TPointF);
var
  LBitmap: TBitmap;
begin
  if Length(Data.Files) = 0 then
    Exit;
  LBitmap := TBitmap.Create;
  try
    try
      if LoadIconFile(Data.Files[0], LBitmap) then
      begin
        imgIcon.Bitmap.Assign(LBitmap);
        FImageBase64 := BitmapToBase64(imgIcon.Bitmap);
      end;
    except
      on E: Exception do
        g_pub.ShowInfo(E.Message);
    end;
  finally
    LBitmap.Free;
  end;
end;

procedure TFormGroupEdit.imgIconDragOver(Sender: TObject;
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

procedure TFormGroupEdit.miLoadProClick(Sender: TObject);
begin
  OpenDialogImage.Title := '选择新图标(使用原图不压缩)';
  if OpenDialogImage.Execute then
  begin
    LoadIconFile(OpenDialogImage.FileName, imgIcon.Bitmap);
    FImageBase64 := BitmapToBase64(imgIcon.Bitmap);
  end;
end;

procedure TFormGroupEdit.miSaveClick(Sender: TObject);
begin
  SaveDialogImage.Title := '图标保存到';
  if SaveDialogImage.Execute then
  begin
    imgIcon.Bitmap.SaveToFile(SaveDialogImage.FileName);
  end;
end;

end.
