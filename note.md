# SYNC_Twinkle 作業ノート

- 表示名は「輝き演出」、グループは「SYNC」。本番は SYNC_Twinkle.dproj / SYNC_Twinkle.auf2 の1つ。
- SYNC_WeatherFX のプロジェクト構成と共通規則を継承。配布手順とカタログは `Setup` を参照する。
- 入力プレビューと自由線保存は SYNC_Illumination / SYNC_Base の構成を使用する。

## ビルド

- Delphi 37.0 / Win64。IDE では `SYNC_Twinkle.dproj` を直接開く。
- プロジェクトルートで `rsvars.bat` を呼び、MSBuild で Debug / Release の両方を実行する。警告0・エラー0と AUF2 の更新を確認し、最後に Release を配置する。

```powershell
cmd /c 'call "C:\Program Files (x86)\Embarcadero\Studio\37.0\bin\rsvars.bat" && msbuild SYNC_Twinkle.dproj /t:Build /p:Config=Debug /p:Platform=Win64'
cmd /c 'call "C:\Program Files (x86)\Embarcadero\Studio\37.0\bin\rsvars.bat" && msbuild SYNC_Twinkle.dproj /t:Build /p:Config=Release /p:Platform=Win64'
```

全体を再ビルドし、ログを残す場合:

```powershell
New-Item -ItemType Directory -Path Win64\BuildLogs -Force | Out-Null
cmd /c 'call "C:\Program Files (x86)\Embarcadero\Studio\37.0\bin\rsvars.bat" && msbuild SYNC_Twinkle.dproj /t:Rebuild /p:Config=Debug /p:Platform=Win64 /fl /flp:"logfile=Win64\BuildLogs\Debug.log;verbosity=normal;encoding=UTF-8"'
cmd /c 'call "C:\Program Files (x86)\Embarcadero\Studio\37.0\bin\rsvars.bat" && msbuild SYNC_Twinkle.dproj /t:Rebuild /p:Config=Release /p:Platform=Win64 /fl /flp:"logfile=Win64\BuildLogs\Release.log;verbosity=normal;encoding=UTF-8"'
```

## ビルド後イベントとプロジェクト登録

- 出力先は Debug / Release 共通で `C:\ProgramData\aviutl2\Plugin\SYNC_Twinkle\`。DLL を `SYNC_Twinkle.auf2` へコピーし、成功後に DLL を削除する。Release では RSM も削除する。
- イベントはコピー元の一行の `copy ... && del ...` を維持する。後続コマンドが `if` の条件内へ取り込まれる `&&if errorlevel ...` の連結へ戻さない。
- DCU は `Win64\Debug\DCU` / `Win64\Release\DCU`。AUF2 の更新時刻・サイズと、DLL / Release RSM が残っていないことを確認する。
- デバッガーホストは実際のコピー元 `.dproj` に合わせ、両構成とも `D:\aviutl2_v2.1.16\aviutl2.exe`。コピー元 note.md の Release 記述とは異なるが、実際のプロジェクト設定を維持した。ユーザーの指定なしに変更しない。
- ユニット追加時は `.dpr` の `in` と `.dproj` の `DCCReference` を両方更新する。現在の検索パスは `Source\Common`、`Source\Lib`、`Source\Lib\FilterTable`、`Source\Plugin\Filter`。
- 開いている `.dpr` / `.dproj` を外部更新した場合は、IDE で開き直して参照を読み込む。古い内容で保存して追加ユニットの参照を失わないようにする。
- MSBuild 成功と IDE の Code Insight・メッセージ表示は区別する。IDE 内のビルドを未確認なら、確認済みと報告しない。

## コメント・分割・文字コード

- ユニット先頭に目的と責務を書く。
- 公開処理には入力、出力、重要な副作用を記載する。必要に応じて値の単位、状態の有効範囲、所有権、保存対象も明記する。
- ホストの画像・テーブル・項目ポインター、描画バッファ、キャッシュは、誰が保持・解放するかを書く。コードをそのまま言い換えるコメントは避ける。
- 日本語を含む `.pas` / `.dpr` / Windows PowerShell 用 `.ps1` は UTF-8 BOM 付きとし、改行は CRLF にする。
- 1ユニットは約1,500行を目安に責務で分割する。UI・描画・データ処理を分け、フォームの `.pas` と `.dfm` は同じフォルダーへ置く。
- SDK 型の順序・サイズ・配置を変更する場合は公式定義と照合する。ホスト所有ポインターをコールバックの外へ保存せず、DLL 境界へ例外を漏らさない。

## 検査とアプリ操作

- 通常のビルド・検査では AviUtl2 と IDE を起動・操作しない。画面操作はユーザーから明示依頼がある場合に行う。
- 本体を検査する場合は同じ本番 AUF2 を読み込む。検査用の別プラグインは追加しない。
- コピー元プロジェクト、ユーザーの AUP2、他のプラグインは変更しない。

## AviUtl2カタログ登録時の共通ルール

1. **概要は35文字以内。** `Setup/*.catalog.json` の `summary` は、JSONのエスケープ表記ではなく実際の表示文字列を数える。機能の詳細や補足は概要に詰め込まず、説明・READMEに記載する。
2. **既存タグを優先する。** [公開カタログの `index.json`](https://github.com/Neosku/aviutl2-catalog-data/blob/main/index.json) で、同じ製品や近い用途に使われているタグの表記を確認し、用途を表すものだけを選ぶ。同義語を重ねたり、製品ごとに新しいタグを量産したりしない。
3. **配布専用フォルダー単位で導入・削除する。** ZIP内を製品専用フォルダーにまとめ、ダウンロード・展開後の配置はフォルダーの `copy` 1件、アンインストールはその専用フォルダーだけを指定する `delete` 1件を基本とする。共有フォルダーや、ユーザー素材・設定を含むフォルダーは一括削除しない。既存パッケージで変更する際は、配布ZIPの配置とセットアップスクリプトの検証条件も確認し、整合しない場合は既存の手順を維持する。

## 輝き演出の実装

- 画像フィルターは入力寸法で RGBA を合成する。単体フィルターに入力画像がない構成では D3D11 フレームバッファを使う。自動設定は明るさ、周囲との明暗差、透明度から候補を選ぶ。素材ごとの形状・色・密度・移動量を組み合わせ、光の重なりは画素ごとに強い方を使う。
- 自由線は画像内の正規化座標をエフェクトごとの非表示文字列へ JSON で保存する。編集フォームを閉じたときに反映する。保存できる範囲は最大1,024本、合計65,536点。編集履歴は40操作。
- オブジェクト内の時刻、シード、固定の座標から光の状態を求める。描画の順序に依存する乱数状態は保持しない。初期値はダイヤモンド、周期、光の広がり75%。強度・密度・サイズのいずれかが0のときは入力を更新しない。
- 専用UIの背景は最大辺1,600 pxのキャプチャ。単体フィルターの画像解析には別の最大辺640 pxの入力を使う。

## 2026-12-07 検査結果

- Delphi 37.0 / Win64 の Debug・Release とも再ビルドで警告0・エラー0。コピー元と照合し、出力先・プロジェクトの識別情報・参照ユニット以外の設定が一致した。Setup 全5ファイルは SHA-256 が一致した。
- 本番 AUF2 を読み込む検査で、20種類の画像の違い、時間変化とランダムシードの再現性、強度0の透過、透明領域の発光、自由線の重複と全消去後の自動設定、20,000点の保存データ往復を確認した。20枚の描画見本は両構成で一致した。
- D3D11 WARP で単体フィルターの合成を、VCL の専用フォームでプレビュー、自由線の描画、個別・範囲選択、削除、Undo・Redo、適用・キャンセルを確認した。AviUtl2 本体上での画面操作と AUP2 ファイルへの保存・再読込は未検証。
- 起動中の AviUtl2 が初期 Debug を読み込んでいたため、最終検査ではコマンドラインで出力先を検査フォルダーへ指定した。検査済み Release を通常の出力先へ配置し、SHA-256 の一致と DLL・RSM の除去を確認した。配置ファイルは4,232,704バイト、SHA-256 は `E11C7C8D3F75A400C0A2E3BD9B8D1B34C9DCE614E619D2DD17C89B26CF7D7C25`。

## 2026-12-07 自由線エディターの操作変更

- ウィンドウを閉じたときに自由線を保存する。描画の途中で閉じた場合は入力済みの点も採用する。画面の操作ボタンを外し、右クリックメニューに各コマンドをまとめた。単独キーは F（描画）、S（選択）、Delete（選択を削除）、Z（元に戻す）、Y（やり直す）、0（全体表示）、Esc（閉じる）。全削除は Shift+Delete。
- Win64 Debug・Release を再ビルドし、両構成とも警告0・エラー0。検査用ホストで右クリックメニューのコマンド、ショートカット、ウィンドウを閉じたときの保存を確認した。20種類の描画見本は変更前・Debug・Release で同じ SHA-256 だった。
- 検査済み Release AUF2 を通常の出力先に配置した。4,128,768バイト、SHA-256 は `F0EDF95AEA8461D658607E733518B86F695740CD8687BFD1615F9E7439D83155`。AviUtl2 本体上での画面操作は未検証。

## 2026-12-07 自由線の全選択

- 右クリックメニューの「全選択」と Ctrl+A を追加した。選択モードに切り替えて、現在の自由線をすべて選択する。
- Win64 Debug・Release とも警告0・エラー0。検査用ホストで各操作からの全選択、Delete での一括削除、ウィンドウを閉じた後の自動設定への復帰を確認した。20種類の描画見本は変更前と一致した。
- 通常の出力先へ検査済み Release AUF2 を配置した。SHA-256 は D1803E2F34CA79B5DA5F65EF27587398B29F58AAFB57EEFE0D8C9C0B98D4168D。

## 2026-12-07 v1.0.0

- 初回公開。素材見本を含む使い方、導入手順、ライセンスと共通基盤を README と同梱文書に記載した。
- `Setup\make_release_zip.bat` で `SYNC_Twinkle.zip` とカタログを作成する。配布版のソースは GitHub の v1.0.0 タグを参照する。
