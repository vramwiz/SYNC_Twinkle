# ライセンスと共通基盤の由来

**輝き演出（SYNC_Twinkle）**

Copyright (c) 2026 VRAMの魔術師

SPDX-License-Identifier: GPL-3.0-only

本体と自作の Delphi 用 SDK は GNU General Public License version 3 で配布されます。[ライセンス全文](LICENSE) · [v1.0.0 の対応ソースコード](https://github.com/vramwiz/SYNC_Twinkle/tree/v1.0.0)

- **SYNC_WeatherFX** から Delphi プロジェクト、DLL の公開関数、フィルターテーブル登録処理、配布スクリプトの共通部分を継承しました。[SYNC_WeatherFX](https://github.com/vramwiz/SYNC_WeatherFX)
- **SYNC_Base / SYNC_Illumination** から自作の Delphi 用 SDK、D3D11 背景キャプチャ、VCL プレビューの仕組みを継承しました。エフェクトごとの画像取得と非表示項目への自由線保存も同じ方式です。[SYNC_Illumination](https://github.com/vramwiz/SYNC_Illumination)
- パッケージのハッシュ計算には、作成時に xxHash の `xxhsum` を使用します。配布するプラグイン ZIP に `xxhsum` は含まれません。[xxHash](https://github.com/Cyan4973/xxHash)
- `Sample/Twinkle_Material_Sheet.png` は README と演出確認用に ImageGen で作成した透過素材見本です。
