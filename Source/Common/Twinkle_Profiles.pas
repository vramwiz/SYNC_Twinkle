unit Twinkle_Profiles;

// Copyright (c) 2026 VRAMの魔術師
// SPDX-License-Identifier: GPL-3.0-only
// 材質ごとの描画特性と、AviUtl2 の項目から受け取る共通設定。

interface

uses AviUtl2FilterTypes;

type
  TTwinkleMaterial = (tmDiamond, tmGem, tmGold, tmMetal, tmPearl, tmGlass,
    tmCrystal, tmMirror, tmGlitter, tmSequin, tmSilk, tmEnamel, tmWater,
    tmDroplet, tmIce, tmSnow, tmEye, tmHair, tmNail, tmText);
  TTwinkleTiming = (ttAlways, ttPeriodic, ttRandom);
  TTwinkleShape = (tsFlash, tsSheen, tsPearl, tsSpeck, tsPrism);
  TTwinkleSettings = record
    Material: TTwinkleMaterial;
    Timing: TTwinkleTiming;
    Intensity, Speed, Density, Size, Spread: Single; // 1 = 100%。
    CustomColor: Boolean;
    Color: TPIXEL_RGBA;
    Seed: Integer;
  end;
  TTwinkleProfile = record
    Shape: TTwinkleShape;
    Tint: Cardinal; // $RRGGBB
    Radius, Spacing: Single; // 720p 相当でのピクセル数。
    Threshold, Aspect, Rays, Travel, Rate, Strength, Spectrum: Single;
  end;

const
  MaterialNames: array[TTwinkleMaterial] of PWideChar = (
    'ダイヤモンド', '宝石', '金', '銀・金属', '真珠', 'ガラス', 'クリスタル',
    '鏡', 'ラメ', 'スパンコール', 'シルク・サテン', 'エナメル', '水面',
    '水滴', '氷', '雪', '目', '髪', '爪', '文字');
  TimingNames: array[TTwinkleTiming] of PWideChar = ('常時', '周期', 'ランダム');

  // Threshold は自動検出の明るさ基準。Aspect は光の縦横比、Rate は時間変化の倍率。
  // Rays は閃光の比率、Travel は反射の移動量、Spectrum は分光の比率。
  Profiles: array[TTwinkleMaterial] of TTwinkleProfile = (
    (Shape:tsFlash; Tint:$F6FAFF; Radius:9;   Spacing:108; Threshold:0.62; Aspect:1.1; Rays:0.95; Travel:0.08; Rate:0.85; Strength:1.00; Spectrum:0.48),
    (Shape:tsFlash; Tint:$DFADFF; Radius:8;   Spacing:93;  Threshold:0.53; Aspect:1.1; Rays:0.57; Travel:0.12; Rate:1.10; Strength:0.91; Spectrum:0.20),
    (Shape:tsSheen; Tint:$FFD377; Radius:14;  Spacing:83;  Threshold:0.47; Aspect:2.2; Rays:0.08; Travel:0.86; Rate:0.63; Strength:0.73; Spectrum:0.00),
    (Shape:tsSheen; Tint:$E4F2FF; Radius:9;   Spacing:79;  Threshold:0.54; Aspect:2.8; Rays:0.23; Travel:0.98; Rate:0.82; Strength:0.91; Spectrum:0.00),
    (Shape:tsPearl; Tint:$FFF1EC; Radius:19;  Spacing:112; Threshold:0.45; Aspect:1.2; Rays:0.00; Travel:0.20; Rate:0.51; Strength:0.56; Spectrum:0.17),
    (Shape:tsFlash; Tint:$EEFAFF; Radius:8;   Spacing:99;  Threshold:0.61; Aspect:1.4; Rays:0.68; Travel:0.26; Rate:1.04; Strength:0.83; Spectrum:0.00),
    (Shape:tsPrism; Tint:$D9FAFF; Radius:12;  Spacing:88;  Threshold:0.55; Aspect:1.5; Rays:0.29; Travel:0.35; Rate:0.80; Strength:0.87; Spectrum:0.85),
    (Shape:tsFlash; Tint:$FFFFFF; Radius:13;  Spacing:127; Threshold:0.68; Aspect:1.8; Rays:0.99; Travel:0.35; Rate:0.67; Strength:1.10; Spectrum:0.00),
    (Shape:tsSpeck; Tint:$FFE8F6; Radius:3.2; Spacing:35;  Threshold:0.46; Aspect:1.0; Rays:0.00; Travel:0.07; Rate:1.72; Strength:0.83; Spectrum:0.33),
    (Shape:tsSpeck; Tint:$FFDEB8; Radius:6.0; Spacing:54;  Threshold:0.54; Aspect:1.4; Rays:0.23; Travel:0.10; Rate:1.27; Strength:0.94; Spectrum:0.28),
    (Shape:tsPearl; Tint:$FFF7F0; Radius:18;  Spacing:86;  Threshold:0.47; Aspect:2.6; Rays:0.00; Travel:1.05; Rate:0.52; Strength:0.49; Spectrum:0.00),
    (Shape:tsSheen; Tint:$FFF1F4; Radius:14;  Spacing:92;  Threshold:0.58; Aspect:2.4; Rays:0.13; Travel:0.96; Rate:0.72; Strength:0.94; Spectrum:0.00),
    (Shape:tsSpeck; Tint:$D6F4FF; Radius:4.2; Spacing:39;  Threshold:0.44; Aspect:2.2; Rays:0.04; Travel:0.73; Rate:1.24; Strength:0.76; Spectrum:0.08),
    (Shape:tsPrism; Tint:$F1FEFF; Radius:6;   Spacing:72;  Threshold:0.51; Aspect:1.2; Rays:0.18; Travel:0.20; Rate:0.96; Strength:0.76; Spectrum:0.30),
    (Shape:tsPrism; Tint:$B5E7FF; Radius:10;  Spacing:85;  Threshold:0.59; Aspect:1.7; Rays:0.47; Travel:0.22; Rate:0.94; Strength:0.87; Spectrum:0.41),
    (Shape:tsSpeck; Tint:$EDF7FF; Radius:2.8; Spacing:42;  Threshold:0.53; Aspect:1.0; Rays:0.05; Travel:0.05; Rate:1.23; Strength:0.69; Spectrum:0.00),
    (Shape:tsFlash; Tint:$FFFFFF; Radius:5.0; Spacing:103; Threshold:0.67; Aspect:1.0; Rays:0.26; Travel:0.04; Rate:0.70; Strength:0.79; Spectrum:0.00),
    (Shape:tsSheen; Tint:$FFF0D9; Radius:10;  Spacing:65;  Threshold:0.40; Aspect:2.9; Rays:0.00; Travel:0.79; Rate:0.64; Strength:0.62; Spectrum:0.00),
    (Shape:tsSheen; Tint:$FFF0F5; Radius:9;   Spacing:67;  Threshold:0.52; Aspect:2.6; Rays:0.04; Travel:0.92; Rate:0.72; Strength:0.78; Spectrum:0.00),
    (Shape:tsSheen; Tint:$F2FCFF; Radius:11;  Spacing:62;  Threshold:0.46; Aspect:2.3; Rays:0.19; Travel:0.99; Rate:0.88; Strength:0.86; Spectrum:0.00));

implementation

end.
