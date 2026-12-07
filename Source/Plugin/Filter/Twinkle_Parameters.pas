unit Twinkle_Parameters;

// Copyright (c) 2026 VRAMの魔術師
// SPDX-License-Identifier: GPL-3.0-only
// AviUtl2 側の標準項目と、エフェクトごとの保存用文字列を登録する。

interface

uses AviUtl2FilterTypes, Twinkle_Profiles;

const
  StrokeItemName = '自由線データ';

// ホストは登録項目への参照を持ち、コールバックの前に現在値を反映する。
procedure RegisterTwinkleParameters(EditStrokes: TFilterItemButtonCallback2);
// 描画時にホストの現在値を読み、範囲と単位を揃えた値を返す。
function ReadTwinkleSettings: TTwinkleSettings;
// 現在のエフェクトの非表示項目を、描画側が保持できる文字列へ複製する。
function ReadStrokeData: string;

implementation

uses System.Math, PluginFilterTable;

var
  MaterialItem, TimingItem: TFILTER_ITEM_SELECT;
  MaterialOptions: array[0..Ord(High(TTwinkleMaterial))+1] of TFILTER_ITEM_SELECT_ITEM;
  TimingOptions: array[0..Ord(High(TTwinkleTiming))+1] of TFILTER_ITEM_SELECT_ITEM;
  Intensity, Speed, Density, SizeItem, Spread, Seed: TFILTER_ITEM_TRACK;
  Colors, EndColors: TFILTER_ITEM_GROUP;
  CustomColor: TFILTER_ITEM_CHECK;
  ColorItem: TFILTER_ITEM_COLOR;
  EditButton: TFILTER_ITEM_BUTTON;
  StrokeData: TFILTER_ITEM_STRING;
  HideStrokes: TFILTER_ITEM_HIDE_RULE;

procedure RegisterTwinkleParameters(EditStrokes: TFilterItemButtonCallback2);
var
  Material: TTwinkleMaterial;
  Timing: TTwinkleTiming;
begin
  for Material := Low(TTwinkleMaterial) to High(TTwinkleMaterial) do
  begin
    MaterialOptions[Ord(Material)].Name := MaterialNames[Material];
    MaterialOptions[Ord(Material)].Value := Ord(Material);
  end;
  for Timing := Low(TTwinkleTiming) to High(TTwinkleTiming) do
  begin
    TimingOptions[Ord(Timing)].Name := TimingNames[Timing];
    TimingOptions[Ord(Timing)].Value := Ord(Timing);
  end;
  AddSelect(MaterialItem, '対象物の種類', Ord(tmDiamond), @MaterialOptions[0]);
  AddSelect(TimingItem, '時間変化', Ord(ttPeriodic), @TimingOptions[0]);
  AddTrack(Intensity, '輝きの強度', 100, 0, 250, 1);
  AddTrack(Speed, '輝きの変化速度', 100, 0, 500, 1);
  AddTrack(Density, '輝きの密度', 100, 0, 300, 1);
  AddTrack(SizeItem, '輝きのサイズ', 100, 0, 300, 1);
  AddTrack(Spread, '光の広がり', 75, 0, 300, 1);
  AddTrack(Seed, 'ランダムシード', 1, 0, 999999, 1);
  AddGroup(Colors, '色', 0);
  AddCheck(CustomColor, '色を指定する', 0);
  AddColor(ColorItem, '輝きの色', 255, 255, 255);
  AddGroup(EndColors, '', 0);
  AddButton(EditButton, '光らせる箇所の設定', EditStrokes);
  AddString(StrokeData, StrokeItemName, '');
  AddAlwaysHideRule(HideStrokes, StrokeItemName);
end;

function TrackValue(const Item: TFILTER_ITEM_TRACK): Double; inline;
begin
  if IsNan(Item.Value) then Exit(Item.S);
  Result := EnsureRange(Item.Value, Item.S, Item.E);
end;

function ReadTwinkleSettings: TTwinkleSettings;
begin
  Result.Material := TTwinkleMaterial(EnsureRange(MaterialItem.Value, 0, Ord(High(TTwinkleMaterial))));
  Result.Timing := TTwinkleTiming(EnsureRange(TimingItem.Value, 0, Ord(High(TTwinkleTiming))));
  Result.Intensity := TrackValue(Intensity) * 0.01;
  Result.Speed := TrackValue(Speed) * 0.01;
  Result.Density := TrackValue(Density) * 0.01;
  Result.Size := TrackValue(SizeItem) * 0.01;
  Result.Spread := TrackValue(Spread) * 0.01;
  Result.Seed := Round(TrackValue(Seed));
  Result.CustomColor := CustomColor.Value <> 0;
  Result.Color.R := ColorItem.R;
  Result.Color.G := ColorItem.G;
  Result.Color.B := ColorItem.B;
  Result.Color.A := 255;
end;

function ReadStrokeData: string;
begin
  Result := StrokeData.Value;
end;

end.
