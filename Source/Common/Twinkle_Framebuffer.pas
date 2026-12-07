unit Twinkle_Framebuffer;

// Copyright (c) 2026 VRAMの魔術師
// SPDX-License-Identifier: GPL-3.0-only
// 単体フィルターでオブジェクト画像が渡されない時は、フレームバッファへ光だけを合成する。

interface

uses Winapi.D3D11, Winapi.DXGIFormat, Twinkle_Renderer;

type
  TTwinkleFramebuffer = class
  private
    FDevice: ID3D11Device;
    FContext: ID3D11DeviceContext;
    FVertex: ID3D11VertexShader;
    FPixel: ID3D11PixelShader;
    FRaster: ID3D11RasterizerState;
    FBlend: ID3D11BlendState;
    FGlow, FWork: ID3D11Texture2D;
    FSource: ID3D11ShaderResourceView;
    FWorkView: ID3D11RenderTargetView;
    FWidth, FHeight: Integer;
    FWorkFormat: DXGI_FORMAT;
    procedure Prepare(const Device: ID3D11Device; Width, Height: Integer);
    procedure PrepareWork(Format: DXGI_FORMAT);
  public
    // Target はホストが所有する。コールバック終了後に参照を保持しない。
    procedure Draw(const Target: ID3D11Texture2D; const Glow: TTwinklePixels;
      Width, Height: Integer);
  end;

implementation

uses System.SysUtils, Winapi.Windows, Winapi.D3DCommon, Winapi.D3DCompiler;

const
  BlendFactor: TFourSingleArray = (0,0,0,0);
  SourceCode: AnsiString =
    'Texture2D<float4> glow : register(t0);' +
    'float4 Vertex(uint id : SV_VertexID) : SV_Position {' +
    ' float2 uv = float2((id << 1) & 2, id & 2);' +
    ' return float4(uv * float2(2,-2) + float2(-1,1),0,1); }' +
    'float4 Pixel(float4 position : SV_Position) : SV_Target {' +
    ' float4 light = glow.Load(int3(int2(position.xy),0));' +
    ' return float4(light.rgb * light.a, light.a); }';

var
  VertexCode, PixelCode: ID3DBlob; // ホストからの描画アクセスはプラグイン側で直列化する。

procedure Check(Status: HRESULT; const Operation: string);
begin
  if Status < 0 then
    raise EInvalidOp.CreateFmt('%s (D3D11: %.8x)', [Operation, Cardinal(Status)]);
end;

function Compile(Entry, Profile: PAnsiChar): ID3DBlob;
var
  Errors: ID3DBlob;
  Status: HRESULT;
begin
  Status := D3DCompile(PAnsiChar(SourceCode), Length(SourceCode), 'TwinkleFramebuffer',
    nil, nil, Entry, Profile, D3DCOMPILE_OPTIMIZATION_LEVEL3, 0, Result, Errors);
  if (Status < 0) and (Errors <> nil) then OutputDebugStringA(Errors.GetBufferPointer);
  Check(Status, 'CompileTwinkleFramebuffer');
end;

procedure TTwinkleFramebuffer.Prepare(const Device: ID3D11Device; Width, Height: Integer);
var
  Desc: D3D11_TEXTURE2D_DESC;
  Blend: D3D11_BLEND_DESC;
  Raster: D3D11_RASTERIZER_DESC;
begin
  if FDevice <> Device then
  begin
    FContext := nil;
    FVertex := nil;
    FPixel := nil;
    FRaster := nil;
    FBlend := nil;
    FGlow := nil;
    FSource := nil;
    FWork := nil;
    FWorkView := nil;
    FDevice := Device;
  end;
  if FContext = nil then
    Check(FDevice.CreateDeferredContext(0, FContext), 'CreateDeferredContext');
  if FVertex = nil then
  begin
    if VertexCode = nil then VertexCode := Compile('Vertex','vs_5_0');
    Check(FDevice.CreateVertexShader(VertexCode.GetBufferPointer, VertexCode.GetBufferSize,
      nil, @FVertex), 'CreateVertexShader');
  end;
  if FPixel = nil then
  begin
    if PixelCode = nil then PixelCode := Compile('Pixel','ps_5_0');
    Check(FDevice.CreatePixelShader(PixelCode.GetBufferPointer, PixelCode.GetBufferSize,
      nil, FPixel), 'CreatePixelShader');
  end;
  if FRaster = nil then
  begin
    Raster := Default(D3D11_RASTERIZER_DESC);
    Raster.FillMode := D3D11_FILL_SOLID;
    Raster.CullMode := D3D11_CULL_NONE;
    Raster.DepthClipEnable := True;
    Check(FDevice.CreateRasterizerState(Raster, FRaster), 'CreateRasterizerState');
  end;
  if FBlend = nil then
  begin
    Blend := Default(D3D11_BLEND_DESC);
    Blend.RenderTarget[0].BlendEnable := True;
    Blend.RenderTarget[0].SrcBlend := D3D11_BLEND_ONE;
    Blend.RenderTarget[0].DestBlend := D3D11_BLEND_INV_SRC_COLOR;
    Blend.RenderTarget[0].BlendOp := D3D11_BLEND_OP_ADD;
    Blend.RenderTarget[0].SrcBlendAlpha := D3D11_BLEND_ONE;
    Blend.RenderTarget[0].DestBlendAlpha := D3D11_BLEND_INV_SRC_ALPHA;
    Blend.RenderTarget[0].BlendOpAlpha := D3D11_BLEND_OP_ADD;
    Blend.RenderTarget[0].RenderTargetWriteMask := Ord(D3D11_COLOR_WRITE_ENABLE_ALL);
    Check(FDevice.CreateBlendState(Blend, FBlend), 'CreateBlendState');
  end;
  if (FSource <> nil) and (FWidth = Width) and (FHeight = Height) then Exit;
  FSource := nil;
  FGlow := nil;
  FWorkView := nil;
  FWork := nil;
  FWidth := Width;
  FHeight := Height;
  Desc := Default(D3D11_TEXTURE2D_DESC);
  Desc.Width := Width;
  Desc.Height := Height;
  Desc.ArraySize := 1;
  Desc.MipLevels := 1;
  Desc.Format := DXGI_FORMAT_R8G8B8A8_UNORM;
  Desc.SampleDesc.Count := 1;
  Desc.Usage := D3D11_USAGE_DEFAULT;
  Desc.BindFlags := D3D11_BIND_SHADER_RESOURCE;
  Check(FDevice.CreateTexture2D(Desc, nil, FGlow), 'CreateGlowTexture');
  Check(FDevice.CreateShaderResourceView(FGlow, nil, FSource), 'CreateGlowView');
end;

procedure TTwinkleFramebuffer.PrepareWork(Format: DXGI_FORMAT);
var
  Desc: D3D11_TEXTURE2D_DESC;
begin
  if (FWorkView <> nil) and (FWorkFormat = Format) then Exit;
  FWorkView := nil;
  FWork := nil;
  FGlow.GetDesc(Desc);
  FWorkFormat := Format;
  Desc.Format := Format;
  Desc.BindFlags := D3D11_BIND_RENDER_TARGET;
  Check(FDevice.CreateTexture2D(Desc, nil, FWork), 'CreateFramebufferCopy');
  Check(FDevice.CreateRenderTargetView(FWork, nil, FWorkView), 'CreateFramebufferCopyView');
end;

procedure TTwinkleFramebuffer.Draw(const Target: ID3D11Texture2D; const Glow: TTwinklePixels;
  Width, Height: Integer);
var
  Device: ID3D11Device;
  Desc: D3D11_TEXTURE2D_DESC;
  TargetView: ID3D11RenderTargetView;
  Immediate: ID3D11DeviceContext;
  Commands: ID3D11CommandList;
  Viewport: D3D11_VIEWPORT;
  Region: D3D11_BOX;
  CopyTarget: Boolean;
begin
  Target.GetDesc(Desc);
  if (Desc.SampleDesc.Count <> 1) or (Desc.ArraySize <> 1) or
    (Cardinal(Width) > Desc.Width) or (Cardinal(Height) > Desc.Height) then Exit;
  Target.GetDevice(Device);
  Prepare(Device,Width,Height);
  if (Desc.BindFlags and D3D11_BIND_RENDER_TARGET) <> 0 then
    Device.CreateRenderTargetView(Target, nil, TargetView);
  CopyTarget := TargetView = nil;
  if CopyTarget then
  begin
    PrepareWork(Desc.Format);
    TargetView := FWorkView;
  end;
  Region := Default(D3D11_BOX);
  Region.Right := Width;
  Region.Bottom := Height;
  Region.Back := 1;
  Viewport := Default(D3D11_VIEWPORT);
  Viewport.Width := Width;
  Viewport.Height := Height;
  Viewport.MaxDepth := 1;
  try
    if CopyTarget then FContext.CopySubresourceRegion(FWork,0,0,0,0,Target,0,@Region);
    FContext.UpdateSubresource(FGlow,0,nil,@Glow[0],Width*4,0);
    FContext.RSSetState(FRaster);
    FContext.RSSetViewports(1,@Viewport);
    FContext.IASetPrimitiveTopology(D3D11_PRIMITIVE_TOPOLOGY_TRIANGLELIST);
    FContext.VSSetShader(FVertex,nil,0);
    FContext.PSSetShader(FPixel,nil,0);
    FContext.PSSetShaderResources(0,1,FSource);
    FContext.OMSetBlendState(FBlend,BlendFactor,$FFFFFFFF);
    FContext.OMSetRenderTargets(1,TargetView,nil);
    FContext.Draw(3,0);
    FContext.OMSetRenderTargets(0,nil,nil);
    if CopyTarget then FContext.CopySubresourceRegion(Target,0,0,0,0,FWork,0,@Region);
    Check(FContext.FinishCommandList(False,Commands), 'FinishFramebuffer');
  except
    FContext := nil;
    raise;
  end;
  Device.GetImmediateContext(Immediate);
  Immediate.ExecuteCommandList(Commands,True);
  Check(Device.GetDeviceRemovedReason, 'DrawTwinkleFramebuffer');
end;

end.
