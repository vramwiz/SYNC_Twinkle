unit SYNC_Twinkle_FilterPlugin;

// Copyright (c) 2026 VRAMの魔術師
// SPDX-License-Identifier: GPL-3.0-only
// ホストへの登録、エフェクトごとの描画とプレビュー、自由線の保存を接続する。

interface

uses AviUtl2FilterTypes;

const
  TWINKLE_REQUIRED_VERSION = 2011600;

// DLL 所有の登録テーブルを返す。ホストは解放しない。
function GetTwinkleFilterTable: PFILTER_PLUGIN_TABLE;

implementation

uses System.Generics.Collections, System.SyncObjs, System.SysUtils,
  Winapi.Windows, Winapi.D3D11, PluginFilterTable, SYNC_BackgroundCapture,
  Twinkle_Editor, Twinkle_Framebuffer, Twinkle_Parameters, Twinkle_Profiles,
  Twinkle_Renderer, Twinkle_Strokes;

type
  TTwinkleSession = class
  private
    FLock: TCriticalSection; // 同じエフェクトの設定キャッシュと画素バッファを保護する。
    FRenderer: TTwinkleRenderer;
    FPreview, FSample: TSyncBackgroundCapture;
    FFramebuffer: TTwinkleFramebuffer;
    FSerialized: string;
    FInput: TTwinklePixels;
    procedure RenderFramebuffer(Video: PFILTER_PROC_VIDEO; const Settings: TTwinkleSettings);
  public
    constructor Create;
    destructor Destroy; override;
    // コールバック中だけ Video を借用し、対象の入力解像度で画像を更新する。
    procedure Render(Video: PFILTER_PROC_VIDEO);
    // プレビューを呼出側所有の画素配列へ複製する。セッション破棄を防いだ状態で呼び出す。
    procedure CopyPreview(out Frame: TSyncBackgroundFrame);
  end;

const
  EffectName = '輝き演出';
  EffectVersion = 'v1.0.0';
  EffectInformation = '輝き演出 / SYNC_Twinkle ' + EffectVersion + #13#10 +
    'Copyright (c) 2026 VRAMの魔術師 / GPL-3.0-only';

var
  TableInitialized: Boolean;
  // セッションは func_create から func_destroy まで辞書が所有する。
  Sessions: TObjectDictionary<Int64,TTwinkleSession>;
  SessionsLock, TextureLock: TCriticalSection; // D3D11 描画とプレビュー読み戻しを直列化する。

constructor TTwinkleSession.Create;
begin
  inherited;
  FLock := TCriticalSection.Create;
  FRenderer := TTwinkleRenderer.Create;
  FPreview := TSyncBackgroundCapture.Create;
end;

destructor TTwinkleSession.Destroy;
begin
  FFramebuffer.Free;
  FSample.Free;
  FPreview.Free;
  FRenderer.Free;
  FLock.Free;
  inherited;
end;

procedure TTwinkleSession.CopyPreview(out Frame: TSyncBackgroundFrame);
begin
  TextureLock.Acquire;
  try
    FPreview.CopyFrame(Frame);
  finally
    TextureLock.Release;
  end;
end;

procedure TTwinkleSession.RenderFramebuffer(Video: PFILTER_PROC_VIDEO;
  const Settings: TTwinkleSettings);
var
  Raw: Pointer;
  Target: ID3D11Texture2D;
  Sample: TSyncBackgroundFrame;
  Pixels: PPIXEL_RGBA;
  Glow: TTwinklePixels;
  Width, Height: Integer;
begin
  if not Assigned(Video^.GetFramebufferTexture2D) then Exit;
  TextureLock.Acquire;
  try
    Width := Video^.Object_^.Width;
    Height := Video^.Object_^.Height;
    if ((Width <= 0) or (Height <= 0)) and (Video^.Scene <> nil) then
    begin
      Width := Video^.Scene^.Width;
      Height := Video^.Scene^.Height;
    end;
    Raw := Video^.GetFramebufferTexture2D();
    if Raw = nil then Exit;
    Pointer(Target) := Raw;
    Target._AddRef;
    Pixels := nil;
    Sample := Default(TSyncBackgroundFrame);
    if not FRenderer.UsesStrokes then
    begin
      if FSample = nil then FSample := TSyncBackgroundCapture.Create(640);
      if not FSample.Capture(Video, True) or not FSample.CopyFrame(Sample) then Exit;
      Pixels := @Sample.Pixels[0];
    end;
    if not FRenderer.RenderGlow(Pixels,Sample.Width,Sample.Height,Width,Height,
      Video^.Object_^.Time,Settings,True,Glow) then Exit;
    if FFramebuffer = nil then FFramebuffer := TTwinkleFramebuffer.Create;
    FFramebuffer.Draw(Target,Glow,Width,Height);
  finally
    TextureLock.Release;
  end;
end;

procedure TTwinkleSession.Render(Video: PFILTER_PROC_VIDEO);
var
  Width, Height: Integer;
  Settings: TTwinkleSettings;
  Serialized: string;
  Strokes: TTwinkleStrokes;
  Glow: TTwinklePixels;
  UseFramebuffer, HasImageTexture: Boolean;
begin
  // ホストの値を先に複製し、保存文字列の解析と描画バッファはエフェクト内で再利用する。
  Settings := ReadTwinkleSettings;
  Serialized := ReadStrokeData;
  FLock.Acquire;
  try
    TextureLock.Acquire;
    try
      FPreview.Capture(Video);
    finally
      TextureLock.Release;
    end;
    if (Settings.Intensity <= 0) or (Settings.Density <= 0) or (Settings.Size <= 0) then Exit;

    if FSerialized <> Serialized then
    begin
      if not ReadStrokes(Serialized, Strokes) then Strokes := nil;
      FRenderer.SetStrokes(Strokes);
      FSerialized := Serialized;
    end;

    Width := Video^.Object_^.Width;
    Height := Video^.Object_^.Height;
    HasImageTexture := False;
    if Assigned(Video^.GetImageTexture2D) and (Width > 0) and (Height > 0) then
      HasImageTexture := Video^.GetImageTexture2D() <> nil;
    UseFramebuffer := ((Video^.Object_^.Flag and OBJECT_FLAG_FILTER_OBJECT) <> 0) and
      not HasImageTexture;
    if UseFramebuffer then
    begin
      RenderFramebuffer(Video,Settings);
      Exit;
    end;
    if Assigned(Video^.GetImageTexture2D) and not HasImageTexture then Exit;
    if not Assigned(Video^.GetImageData) or not Assigned(Video^.SetImageData) or
      (Width <= 0) or (Height <= 0) or (Width > 16384) or (Height > 16384) or
      (Int64(Width) * Height > 40*1024*1024) then Exit;
    SetLength(FInput, Width * Height);
    if FRenderer.UsesStrokes then
    begin
      if not FRenderer.RenderGlow(nil,0,0,Width,Height,Video^.Object_^.Time,
        Settings,False,Glow) then Exit;
      Video^.GetImageData(@FInput[0]);
    end
    else
    begin
      Video^.GetImageData(@FInput[0]);
      if not FRenderer.RenderGlow(@FInput[0],Width,Height,Width,Height,
        Video^.Object_^.Time,Settings,False,Glow) then Exit;
    end;
    CompositeGlow(FInput,Glow);
    Video^.SetImageData(@FInput[0],Width,Height);
  finally
    FLock.Release;
  end;
end;

// ホストが渡したエフェクトだけを編集し、画面を閉じてから自由線を保存する。
procedure OpenEditor(Edit: PEDIT_SECTION; Obj: OBJECT_HANDLE; Effect, Item: LPCWSTR); cdecl;
var
  Owner: HWND;
  Frame: TSyncBackgroundFrame;
  Target: Pointer;
  Session: TTwinkleSession;
  Current: PAnsiChar;
  Previous, Updated: UTF8String;
  Strokes: TTwinkleStrokes;
  Info: PEDIT_INFO;
begin
  Owner := GetActiveWindow;
  try
    if (Edit = nil) or (Obj = nil) or (Effect = nil) or
      not Assigned(Edit^.GetObjectItemValue) or not Assigned(Edit^.SetObjectItemValue) then
      raise EInvalidOp.Create('編集中のエフェクトを取得できませんでした。');
    Previous := UTF8String(Edit^.GetObjectItemValue(Obj,Effect,StrokeItemName));
    if not ReadStrokes(string(Previous),Strokes) then
      raise EInvalidOp.Create('保存済みの自由線を読み込めませんでした。');

    Frame := Default(TSyncBackgroundFrame);
    if Assigned(Edit^.FindEffect) and Assigned(Edit^.GetEffectID) then
    begin
      Target := Edit^.FindEffect(Obj,Effect);
      if Target <> nil then
      begin
        SessionsLock.Acquire;
        try
          if Sessions.TryGetValue(Edit^.GetEffectID(Target),Session) then Session.CopyPreview(Frame);
        finally
          SessionsLock.Release;
        end;
      end;
    end;
    Info := PEDIT_INFO(Edit^.Info);
    if (Frame.CanvasWidth <= 0) and (Info <> nil) then
    begin
      Frame.CanvasWidth := Info^.Width;
      Frame.CanvasHeight := Info^.Height;
    end;
    EditTwinkleStrokes(Owner,Frame,Strokes);
    Updated := UTF8String(WriteStrokes(Strokes));
    if Updated = Previous then Exit;
    if not Edit^.SetObjectItemValue(Obj,Effect,StrokeItemName,PAnsiChar(Updated)) then
      raise EInvalidOp.Create('自由線を AviUtl2 に保存できませんでした。');
    // 書き込みが途中で切れた場合に、同じエフェクトの元データを復元する。
    Current := Edit^.GetObjectItemValue(Obj,Effect,StrokeItemName);
    if (Current <> nil) and (UTF8String(Current) <> Updated) then
    begin
      if not Edit^.SetObjectItemValue(Obj,Effect,StrokeItemName,PAnsiChar(Previous)) then
        raise EInvalidOp.Create('自由線の保存と元の設定への復元ができませんでした。');
      raise EInvalidOp.Create('自由線を保存できなかったため、元の設定に戻しました。');
    end;
  except
    on E: Exception do MessageBox(Owner,PWideChar(E.Message),EffectName,MB_OK or MB_ICONERROR);
  end;
end;

function ProcessVideo(Video: PFILTER_PROC_VIDEO): Byte; cdecl;
begin
  // 入力なし、無効化、例外の場合も後続フィルターの処理は続ける。
  Result := 1;
  if (Video = nil) or (Video^.Object_ = nil) or (Video^.UserData = nil) then Exit;
  try
    TTwinkleSession(Video^.UserData).Render(Video);
  except
    on E: Exception do OutputDebugString(PWideChar('SYNC_Twinkle: ' + E.Message));
  end;
end;

function CreateEffect(EffectID: Int64): Pointer; cdecl;
var
  Session: TTwinkleSession;
begin
  Result := nil;
  try
    Session := TTwinkleSession.Create;
    try
      SessionsLock.Acquire;
      try
        Sessions.Add(EffectID,Session);
      finally
        SessionsLock.Release;
      end;
      Result := Session;
    except
      Session.Free;
      raise;
    end;
  except
    on E: Exception do OutputDebugString(PWideChar('SYNC_Twinkle: ' + E.Message));
  end;
end;

procedure DestroyEffect(EffectID: Int64; UserData: Pointer); cdecl;
begin
  if UserData = nil then Exit;
  try
    SessionsLock.Acquire;
    try
      Sessions.Remove(EffectID);
    finally
      SessionsLock.Release;
    end;
  except
    on E: Exception do OutputDebugString(PWideChar('SYNC_Twinkle: ' + E.Message));
  end;
end;

function GetTwinkleFilterTable: PFILTER_PLUGIN_TABLE;
begin
  if not TableInitialized then
  begin
    SetupPluginTable(FILTER_FLAG_VIDEO or FILTER_FLAG_FILTER or FILTER_FLAG_USERDATA,
      EffectName, 'SYNC', EffectInformation, ProcessVideo, nil);
    RegisterTwinkleParameters(OpenEditor);
    GetPluginTable^.Func_Create := CreateEffect;
    GetPluginTable^.Func_Destroy := DestroyEffect;
    TableInitialized := True;
  end;
  Result := GetPluginTable;
end;

initialization
  TextureLock := TCriticalSection.Create;
  SessionsLock := TCriticalSection.Create;
  Sessions := TObjectDictionary<Int64,TTwinkleSession>.Create([doOwnsValues]);
finalization
  Sessions.Free;
  SessionsLock.Free;
  TextureLock.Free;
end.
