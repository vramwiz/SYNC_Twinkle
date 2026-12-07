unit Twinkle_Renderer;

// Copyright (c) 2026 VRAMの魔術師
// SPDX-License-Identifier: GPL-3.0-only
// 自動ハイライト検出、自由線に沿った配置、時刻に依存する光のラスタライズ。

interface

uses AviUtl2FilterTypes, Twinkle_Profiles, Twinkle_Strokes;

type
  TTwinklePixels = TArray<TPIXEL_RGBA>;
  TTwinkleLight = record
    X, Y, DX, DY, Weight: Single; // 画像内の位置、反射の方向、局所的な光量。
    ID: Integer; // 同じ配置とシードから同じ時間変化を得るための識別値。
  end;
  TTwinkleLights = TArray<TTwinkleLight>;
  TTwinkleRenderer = class
  private
    FStrokes: TTwinkleStrokes;
    FManual: TTwinkleLights; // 自由線・画像寸法・格子間隔が変わるまで再利用する。
    FWidth, FHeight, FCell: Integer;
    FGlow: TTwinklePixels;
    function FindHighlights(Input: PPIXEL_RGBA; InputWidth, InputHeight,
      Width, Height, Cell: Integer; Threshold: Single; Seed: Integer;
      Premultiplied: Boolean): TTwinkleLights;
    procedure LayoutStrokes(Width, Height, Cell: Integer);
    function Stamp(const Light: TTwinkleLight; const Profile: TTwinkleProfile;
      const Settings: TTwinkleSettings; Width, Height: Integer;
      Radius, Time: Single): Boolean;
  public
    // エディターの保存データを受け取り、次の描画で配置を作り直す。
    procedure SetStrokes(const Strokes: TTwinkleStrokes);
    // 入力は解析中だけ借用する。出力はエフェクト解像度のストレート RGBA 光レイヤー。
    // 戻り値が True の時だけ Glow は有効。バッファは次回の描画まで保持する。
    function RenderGlow(Input: PPIXEL_RGBA; InputWidth, InputHeight,
      Width, Height: Integer; Time: Double; const Settings: TTwinkleSettings;
      Premultiplied: Boolean; out Glow: TTwinklePixels): Boolean;
    // 自由線がある場合は True。描画時の画像解析を省略できる。
    function UsesStrokes: Boolean;
  end;

// 透明部分にも光を残すスクリーン合成。Input は同じ寸法のストレート RGBA。
procedure CompositeGlow(var Input: TTwinklePixels; const Glow: TTwinklePixels);

implementation

uses System.Math, System.Types;

{$POINTERMATH ON}

const
  MaxLights = 720;

function UnitValue(Value: Single): Single; inline;
begin
  Result := EnsureRange(Value, 0.0, 1.0);
end;

function SoftFalloff(Value: Single): Single; inline;
begin
  if Value >= 1 then Exit(0);
  Result := Sqr(1 - Value);
end;

function Fraction(Value: Single): Single; inline;
begin
  Result := Value - Floor(Value);
end;

function Hash(Index: Cardinal; Salt: Int64; Seed: Integer): Cardinal;
var
  Mixed: UInt64;
begin
  // 積の下位32ビットを使い、Debug のオーバーフローチェック下でも同じ値を返す。
  Mixed := (UInt64(Index) * $9E3779B1) xor
    (UInt64(Salt and $FFFFFFFF) * $85EBCA77) xor (UInt64(Seed) * $27D4EB2D);
  Result := Cardinal(Mixed and $FFFFFFFF);
  Mixed := UInt64(Result xor (Result shr 16)) * $7FEB352D;
  Result := Cardinal(Mixed and $FFFFFFFF);
  Mixed := UInt64(Result xor (Result shr 15)) * $846CA68B;
  Result := Cardinal(Mixed and $FFFFFFFF);
  Result := Result xor (Result shr 16);
end;

function RandomUnit(Index: Cardinal; Salt: Int64; Seed: Integer): Single; inline;
begin
  Result := (Hash(Index, Salt, Seed) shr 8) * (1.0 / 16777216);
end;

procedure NormalizeAxis(var Light: TTwinkleLight; DX, DY: Single);
var
  Len: Single;
begin
  Len := Sqrt(Sqr(DX) + Sqr(DY));
  if Len < 0.02 then
  begin
    Light.DX := 0;
    Light.DY := 0;
    Exit;
  end;
  if (DX < 0) or ((DX = 0) and (DY < 0)) then Len := -Len;
  Light.DX := DX / Len;
  Light.DY := DY / Len;
end;

procedure TTwinkleRenderer.SetStrokes(const Strokes: TTwinkleStrokes);
begin
  FStrokes := Strokes;
  FManual := nil;
  FCell := 0;
end;

function TTwinkleRenderer.UsesStrokes: Boolean;
begin
  Result := Length(FStrokes) <> 0;
end;

function TTwinkleRenderer.FindHighlights(Input: PPIXEL_RGBA; InputWidth,
  InputHeight, Width, Height, Cell: Integer; Threshold: Single; Seed: Integer;
  Premultiplied: Boolean): TTwinkleLights;
var
  Left, Top, Right, Bottom, Columns, Rows, X, Y, BestX, BestY, ID, Count: Integer;
  GX, GY, Probe, Step, Column, Row: Integer;
  Value, Detail, Rank, BestRank, BestValue, BestDetail, Weight, Chance, TopRank: Single;
  Light, Fallback: TTwinkleLight;
  Pixel: PPIXEL_RGBA;

  function Luminance(X, Y: Integer; Missing: Single = 0): Single;
  var
    Pixel: PPIXEL_RGBA;
    Alpha: Single;
  begin
    if (X < 0) or (Y < 0) or (X >= InputWidth) or (Y >= InputHeight) then Exit(Missing);
    Pixel := Input + Y * InputWidth + X;
    if Pixel^.A < 12 then Exit(Missing);
    Alpha := Pixel^.A * (1.0 / 255);
    Result := (0.60 * Max(Max(Pixel^.R, Pixel^.G), Pixel^.B) +
      0.40 * (Pixel^.R * 0.2126 + Pixel^.G * 0.7152 + Pixel^.B * 0.0722)) *
      (1.0 / 255);
    if Premultiplied then Result := Min(1.0, Result / Alpha);
    Result := Result * Alpha;
  end;

begin
  Result := nil;
  if (Input = nil) or (InputWidth <= 0) or (InputHeight <= 0) then Exit;
  Columns := (Width + Cell - 1) div Cell;
  Rows := (Height + Cell - 1) div Cell;
  SetLength(Result, Columns * Rows);
  Probe := Max(1, Round(2 * Min(InputWidth / 1280, InputHeight / 720)));
  Step := Max(1, Ceil(Sqrt(Int64(InputWidth) * InputHeight / 145000)));
  Count := 0;
  TopRank := 0;
  Fallback := Default(TTwinkleLight);
  for Row := 0 to Rows - 1 do
    for Column := 0 to Columns - 1 do
    begin
      ID := Row * Columns + Column;
      Left := Column * Cell * InputWidth div Width;
      Top := Row * Cell * InputHeight div Height;
      Right := Min(InputWidth, Max(Left + 1, (Column + 1) * Cell * InputWidth div Width));
      Bottom := Min(InputHeight, Max(Top + 1, (Row + 1) * Cell * InputHeight div Height));
      BestRank := 0;
      BestValue := 0;
      BestDetail := 0;
      BestX := Left;
      BestY := Top;
      Y := Min(Bottom - 1, Top + Step div 2);
      while Y < Bottom do
      begin
        X := Min(Right - 1, Left + Step div 2);
        while X < Right do
        begin
          Value := Luminance(X, Y);
          if Value > 0.025 then
          begin
            // 透明な境界で反射が過密にならないよう、明るさは見えている画素と比べる。
            Detail := Max(0.0, Value - 0.25 * (Luminance(X-Probe,Y,Value) +
              Luminance(X+Probe,Y,Value) + Luminance(X,Y-Probe,Value) +
              Luminance(X,Y+Probe,Value)));
            Rank := Value + Detail * 1.48 +
              RandomUnit(Y * InputWidth + X, 9, Seed) * 0.055;
            if Rank > BestRank then
            begin
              BestRank := Rank;
              BestValue := Value;
              BestDetail := Detail;
              BestX := X;
              BestY := Y;
            end;
          end;
          Inc(X, Step);
        end;
        Inc(Y, Step);
      end;
      if BestRank = 0 then Continue;
      Light.ID := ID;
      Light.X := (BestX + 0.5) * Width / InputWidth - 0.5;
      Light.Y := (BestY + 0.5) * Height / InputHeight - 0.5;
      GX := BestX;
      GY := BestY;
      NormalizeAxis(Light, Luminance(GX,GY-Probe) - Luminance(GX,GY+Probe),
        Luminance(GX+Probe,GY) - Luminance(GX-Probe,GY));
      Light.Weight := Max(0.35, Min(0.7, BestValue));
      if BestRank > TopRank then
      begin
        TopRank := BestRank;
        Fallback := Light;
      end;
      Weight := UnitValue((BestValue + BestDetail * 0.55 - Threshold * 0.72) * 2.1);
      Chance := UnitValue(0.045 + Weight * 0.49 + BestDetail * 1.36);
      if (Weight < 0.08) or (RandomUnit(ID, 11, Seed) > Chance) then Continue;
      Light.Weight := 0.34 + 0.66 * Weight;
      Result[Count] := Light;
      Inc(Count);
    end;
  // サンプル格子に乗らない細い文字や小さな図形だけがある場合にも点を拾う。
  if (TopRank = 0) and (Step > 1) then
  begin
    Pixel := Input;
    for ID := 0 to InputWidth*InputHeight-1 do
    begin
      if (Pixel^.A >= 12) and ((Pixel^.R > 8) or (Pixel^.G > 8) or (Pixel^.B > 8)) then
      begin
        X := ID mod InputWidth;
        Y := ID div InputWidth;
        TopRank := Luminance(X,Y);
        Fallback.ID := ID;
        Fallback.X := (X+0.5)*Width/InputWidth-0.5;
        Fallback.Y := (Y+0.5)*Height/InputHeight-0.5;
        Fallback.Weight := 0.47;
        Break;
      end;
      Inc(Pixel);
    end;
  end;
  if (Count = 0) and (TopRank > 0) then
  begin
    Result[0] := Fallback;
    Count := 1;
  end;
  SetLength(Result, Count);
end;

procedure TTwinkleRenderer.LayoutStrokes(Width, Height, Cell: Integer);
var
  Grid: TTwinkleLights;
  Stroke: TTwinkleStroke;
  P, Q, D, Sample, Anchor, Nearest: TPointF;
  Columns, Rows, Steps, I, J, Column, Row, Index, Count: Integer;
  Score, Position: Single;
  Candidate: TTwinkleLight;
begin
  if (FWidth = Width) and (FHeight = Height) and (FCell = Cell) then Exit;
  Columns := (Width + Cell - 1) div Cell;
  Rows := (Height + Cell - 1) div Cell;
  SetLength(Grid, Columns * Rows);
  for Stroke in FStrokes do
    for I := 0 to Max(0, High(Stroke) - 1) do
    begin
      P := PointF(Stroke[I].X * (Width - 1), Stroke[I].Y * (Height - 1));
      J := Min(I + 1, High(Stroke));
      Q := PointF(Stroke[J].X * (Width - 1), Stroke[J].Y * (Height - 1));
      D := Q - P;
      Steps := Max(1, Ceil(Max(Abs(D.X), Abs(D.Y)) * 3 / Cell));
      NormalizeAxis(Candidate, D.X, D.Y);
      for J := 0 to Steps do
      begin
        Sample := P + D * (J / Steps);
        Column := EnsureRange(Trunc(Sample.X) div Cell, 0, Columns - 1);
        Row := EnsureRange(Trunc(Sample.Y) div Cell, 0, Rows - 1);
        Index := Row * Columns + Column;
        Anchor := PointF(Min(Width-1, (Column+0.5)*Cell), Min(Height-1, (Row+0.5)*Cell));
        Nearest := P;
        if (D.X <> 0) or (D.Y <> 0) then
        begin
          Position := UnitValue(((Anchor.X-P.X)*D.X + (Anchor.Y-P.Y)*D.Y) /
            (Sqr(D.X) + Sqr(D.Y)));
          Nearest := P + D * Position;
        end;
        // 格子内で中心に最も近い点を使う。同じ線を重ねても光源数は増えない。
        if (Trunc(Nearest.X) div Cell <> Column) or (Trunc(Nearest.Y) div Cell <> Row) then
          Nearest := Sample;
        Score := 1 / (1 + Sqr(Nearest.X-Anchor.X) + Sqr(Nearest.Y-Anchor.Y));
        if Score <= Grid[Index].Weight then Continue;
        Candidate.ID := Index;
        Candidate.X := Nearest.X;
        Candidate.Y := Nearest.Y;
        Candidate.Weight := Score;
        Grid[Index] := Candidate;
      end;
    end;
  Count := 0;
  for I := 0 to High(Grid) do
    if Grid[I].Weight > 0 then
    begin
      Grid[Count] := Grid[I];
      Grid[Count].Weight := 0.98;
      Inc(Count);
    end;
  SetLength(Grid, Count);
  FManual := Grid;
  FWidth := Width;
  FHeight := Height;
  FCell := Cell;
end;

function LightPhase(ID: Integer; Time, X, Rate: Single;
  const Settings: TTwinkleSettings; out Motion: Single): Single;
var
  Phase, CycleTime, Offset, Peak, Width, A, B: Single;
  Cycle: Int64;
begin
  Motion := 0;
  Offset := RandomUnit(ID, 1, Settings.Seed);
  case Settings.Timing of
    ttAlways: Exit(0.80 + Offset * 0.20);
    ttPeriodic:
      begin
        if Settings.Material = tmText then Offset := Offset * 0.16 - X;
        Phase := Fraction(Time * Rate + Offset);
        Motion := Sin(2 * Pi * Phase);
        Result := 0.5 + 0.5 * Cos(2 * Pi * Phase);
      end;
    else
      begin
        CycleTime := Time * Rate + Offset;
        Cycle := Floor(CycleTime);
        Phase := CycleTime - Cycle;
        Peak := 0.25 + 0.50 * RandomUnit(ID, Cycle * 4 + 100, Settings.Seed);
        Width := 0.15 + 0.20 * RandomUnit(ID, Cycle * 4 + 101, Settings.Seed);
        Result := SoftFalloff(Sqr((Phase - Peak) / Width));
        Result := Result * (0.48 + 0.52 * RandomUnit(ID, Cycle * 4 + 102, Settings.Seed));
        A := 2 * RandomUnit(ID, Cycle + 200, Settings.Seed) - 1;
        B := 2 * RandomUnit(ID, Cycle + 201, Settings.Seed) - 1;
        Motion := A + (B - A) * Phase * Phase * (3 - 2 * Phase);
      end;
  end;
end;

function TTwinkleRenderer.Stamp(const Light: TTwinkleLight; const Profile: TTwinkleProfile;
  const Settings: TTwinkleSettings; Width, Height: Integer;
  Radius, Time: Single): Boolean;
var
  Pulse, Motion, Power, DX, DY, Angle, CX, CY, CoreRadius, Extent, InverseRadius: Single;
  BroadRadius, NarrowRadius, U, V, UX, VY, UY, VX, UU, VV, Distance, Core, Halo,
    Rays, RayU, RayV, Weight, White, Spectrum, R, G, B, Hue, Shift, HaloScale, RayScale: Single;
  X, Y, X1, Y1, X2, Y2, Index: Integer;
  Alpha: Byte;
  Color: Cardinal;
begin
  Result := False;
  Pulse := LightPhase(Light.ID, Time, Light.X / Width, Profile.Rate, Settings, Motion);
  case Profile.Shape of
    tsFlash, tsPrism: Pulse := 0.12 + 0.88 * Sqr(Pulse);
    tsSpeck: Pulse := 0.09 + 0.91 * Sqr(Pulse);
    else Pulse := 0.32 + 0.68 * Pulse;
  end;
  Power := Settings.Intensity * Profile.Strength * Light.Weight * Pulse;
  if Power < 1/255 then Exit;
  Radius := Max(0.75, Radius * (0.76 + 0.47 * RandomUnit(Light.ID, 6, Settings.Seed)));
  DX := Light.DX;
  DY := Light.DY;
  if (Profile.Shape in [tsFlash, tsPrism, tsSpeck]) or ((DX = 0) and (DY = 0)) then
  begin
    Angle := (RandomUnit(Light.ID, 2, Settings.Seed) - 0.5) * Pi;
    if Settings.Material in [tmWater, tmText] then Angle := Angle * 0.18;
    if Settings.Material = tmHair then Angle := Angle * 0.24 + Pi * 0.39;
    DX := Cos(Angle);
    DY := Sin(Angle);
  end;
  // 光の中心は線付近を往復する。常時では線上に固定する。
  Shift := Radius * Profile.Travel * Motion * 0.68;
  CX := Light.X + DX * Shift;
  CY := Light.Y + DY * Shift;
  BroadRadius := Radius * Profile.Aspect;
  NarrowRadius := Radius;
  CoreRadius := 1;
  case Profile.Shape of
    tsFlash: CoreRadius := 0.48;
    tsSpeck: CoreRadius := 0.82;
    tsPrism: CoreRadius := 0.60;
    tsSheen: NarrowRadius := Radius * 0.68;
  end;
  HaloScale := 1 + Settings.Spread * 0.65;
  RayScale := 1 + Settings.Spread * 0.28;
  Extent := Min(220.0, Max(BroadRadius,NarrowRadius) * Max(HaloScale, RayScale * 1.55));
  X1 := Max(0, Floor(CX - Extent));
  Y1 := Max(0, Floor(CY - Extent));
  X2 := Min(Width - 1, Ceil(CX + Extent));
  Y2 := Min(Height - 1, Ceil(CY + Extent));
  InverseRadius := 1 / BroadRadius;
  UX := DX * InverseRadius;
  UY := DY * InverseRadius;
  VX := -DY / NarrowRadius;
  VY := DX / NarrowRadius;
  if Settings.CustomColor then
    Color := Cardinal(Settings.Color.R) shl 16 or Cardinal(Settings.Color.G) shl 8 or Settings.Color.B
  else Color := Profile.Tint;
  R := (Color shr 16) and 255;
  G := (Color shr 8) and 255;
  B := Color and 255;
  for Y := Y1 to Y2 do
  begin
    Index := Y * Width + X1;
    for X := X1 to X2 do
    begin
      U := (X - CX) * UX + (Y - CY) * UY;
      V := (X - CX) * VX + (Y - CY) * VY;
      UU := Sqr(U);
      VV := Sqr(V);
      Distance := UU + VV;
      Core := SoftFalloff(Distance / Sqr(CoreRadius));
      if Profile.Shape = tsPrism then
        Core := Max(Core, 0.48 * SoftFalloff(5 * Sqr(U-0.44) + 11 * Sqr(V+0.30)));
      Halo := 0;
      if Settings.Spread > 0 then
        Halo := SoftFalloff(Distance / Sqr(HaloScale)) * Min(0.37, 0.26 * Settings.Spread);
      Rays := 0;
      if Profile.Rays > 0 then
      begin
        RayU := SoftFalloff(UU / Sqr(1.55 * RayScale)) * SoftFalloff(VV * 62);
        RayV := SoftFalloff(VV / Sqr(1.28 * RayScale)) * SoftFalloff(UU * 72);
        Rays := Profile.Rays * Max(RayU, RayV) * 0.56;
      end;
      Weight := Power * Max(Rays, Min(1.0, Core * 0.92 + Halo));
      Alpha := Round(255 * Min(0.98, Weight));
      if Alpha > FGlow[Index].A then
      begin
        White := Min(0.91, Core * 0.52 + Rays * 0.54);
        Spectrum := Profile.Spectrum * (1 - White) * (0.4 + 0.6 * Pulse);
        if Settings.CustomColor then Spectrum := 0;
        // 先端と屈折光の色を位置で分け、光の芯は明るい色に寄せる。
        Hue := 0;
        if Spectrum > 0 then Hue := Fraction(0.52 + U * 0.47 + V * 0.21) * 6;
        FGlow[Index].R := Round((R + (255-R)*White)*(1-Spectrum) +
          Spectrum*(92 + 163*UnitValue(Abs(Hue-3)-1)));
        FGlow[Index].G := Round((G + (255-G)*White)*(1-Spectrum) +
          Spectrum*(92 + 163*UnitValue(2-Abs(Hue-2))));
        FGlow[Index].B := Round((B + (255-B)*White)*(1-Spectrum) +
          Spectrum*(92 + 163*UnitValue(2-Abs(Hue-4))));
        FGlow[Index].A := Alpha;
        Result := True;
      end;
      Inc(Index);
    end;
  end;
end;

function TTwinkleRenderer.RenderGlow(Input: PPIXEL_RGBA; InputWidth, InputHeight,
  Width, Height: Integer; Time: Double; const Settings: TTwinkleSettings;
  Premultiplied: Boolean; out Glow: TTwinklePixels): Boolean;
var
  Profile: TTwinkleProfile;
  Lights: TTwinkleLights;
  Light: TTwinkleLight;
  Scale, Spacing, Radius, FrameTime: Single;
  Cell: Integer;
begin
  Result := False;
  Glow := nil;
  if (Width <= 0) or (Height <= 0) or (Width > 16384) or (Height > 16384) or
    (Int64(Width) * Height > 40*1024*1024) or
    (Settings.Intensity <= 0) or (Settings.Density <= 0) or (Settings.Size <= 0) then Exit;
  Profile := Profiles[Settings.Material];
  Scale := EnsureRange(Sqrt(Width * Height / (1280.0 * 720)), 0.25, 4.0);
  Spacing := Profile.Spacing * Scale;
  if UsesStrokes then Spacing := Max(3.0, Spacing * 0.33);
  Cell := Max(Ceil(Sqrt(Width * Height / MaxLights)),
    Round(Spacing / Sqrt(Max(0.03, Settings.Density))));
  Cell := Max(3, Cell);
  if UsesStrokes then
  begin
    LayoutStrokes(Width, Height, Cell);
    Lights := FManual;
  end
  else Lights := FindHighlights(Input, InputWidth, InputHeight, Width, Height, Cell,
    Profile.Threshold, Settings.Seed, Premultiplied);
  if Length(Lights) = 0 then Exit;
  // 大量の光源があるフレームでも、画素単位の描画量を制限する。
  Radius := Min(74.0, Profile.Radius * Scale * Settings.Size);
  Radius := Min(Radius, Max(2.0, Sqrt(1800000.0 / Length(Lights)) /
    (Profile.Aspect * (1 + Settings.Spread * 0.65))));
  FrameTime := 0;
  if not IsNan(Time) and not IsInfinite(Time) then
    FrameTime := EnsureRange(Time * Settings.Speed, -86400.0, 86400.0);
  SetLength(FGlow, Width * Height);
  FillChar(FGlow[0], Length(FGlow)*SizeOf(TPIXEL_RGBA), 0);
  for Light in Lights do
    if Stamp(Light, Profile, Settings, Width, Height, Radius, FrameTime) then Result := True;
  if Result then Glow := FGlow;
end;

function ScreenChannel(Base, Light, BaseAlpha, LightAlpha, OutAlpha: Integer): Byte; inline;
var
  LitDestination: Integer;
begin
  LitDestination := Base + ((255-Base)*Light*LightAlpha + 32512) div 65025;
  Result := Byte((LitDestination * BaseAlpha + Light * (OutAlpha-BaseAlpha) +
    OutAlpha div 2) div OutAlpha);
end;

procedure CompositeGlow(var Input: TTwinklePixels; const Glow: TTwinklePixels);
var
  I, BaseAlpha, LightAlpha, OutAlpha: Integer;
begin
  for I := 0 to High(Glow) do
  begin
    LightAlpha := Glow[I].A;
    if LightAlpha = 0 then Continue;
    BaseAlpha := Input[I].A;
    OutAlpha := BaseAlpha + ((255-BaseAlpha)*LightAlpha + 127) div 255;
    Input[I].R := ScreenChannel(Input[I].R, Glow[I].R, BaseAlpha, LightAlpha, OutAlpha);
    Input[I].G := ScreenChannel(Input[I].G, Glow[I].G, BaseAlpha, LightAlpha, OutAlpha);
    Input[I].B := ScreenChannel(Input[I].B, Glow[I].B, BaseAlpha, LightAlpha, OutAlpha);
    Input[I].A := Byte(OutAlpha);
  end;
end;

end.
