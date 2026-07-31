//==============================================================================
// Portable common helpers
//==============================================================================
unit common;

interface

uses
  System.Classes, System.SysUtils, System.NetEncoding,
  FMX.Graphics;

function BitmapFromBase64(ABitmap: TBitmap; const ABase64: string): Boolean;
function BitmapToBase64(ABitmap: TBitmap): string;

implementation

function BitmapFromBase64(ABitmap: TBitmap; const ABase64: string): Boolean;
var
  LInput: TStringStream;
  LOutput: TMemoryStream;
begin
  Result := False;
  if (ABitmap = nil) or ABase64.IsEmpty then
    Exit;
  LInput := TStringStream.Create(ABase64);
  try
    LOutput := TMemoryStream.Create;
    try
      try
        TNetEncoding.Base64.Decode(LInput, LOutput);
        LOutput.Position := 0;
        ABitmap.LoadFromStream(LOutput);
        Result := not ABitmap.IsEmpty;
      except
        on E: EOutOfMemory do
          raise;
        on E: Exception do
          ABitmap.Clear(0);
      end;
    finally
      LOutput.Free;
    end;
  finally
    LInput.Free;
  end;
end;

function BitmapToBase64(ABitmap: TBitmap): string;
var
  LStream: TMemoryStream;
begin
  Result := '';
  if (ABitmap = nil) or ABitmap.IsEmpty then
    Exit;
  LStream := TMemoryStream.Create;
  try
    ABitmap.SaveToStream(LStream);
    Result := TNetEncoding.Base64.EncodeBytesToString(LStream.Memory,
      LStream.Size);
  finally
    LStream.Free;
  end;
end;

end.
