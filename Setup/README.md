# SYNC_Twinkle の配布 ZIP

`make_release_zip.bat` は `SYNC_Twinkle.auf2` を配布用 ZIP にまとめ、`SYNC_Twinkle.catalog.json` の末尾バージョンに同じ AUF2 の XXH3-128 を設定します。

## 実行

標準の AUF2 参照先は `C:\ProgramData\aviutl2\Plugin\SYNC_Twinkle\` です。`xxhsum.exe` は [xxHash 公式 v0.8.4 Windows 版](https://github.com/Cyan4973/xxHash/releases/tag/v0.8.4) を使用し、`Win64\Dependencies\xxHash-0.8.4\` または PATH の通ったフォルダーに置きます。

```bat
Setup\make_release_zip.bat
```

AUF2 と `xxhsum.exe` の場所を指定する場合は次のように実行します。

```bat
Setup\make_release_zip.bat -ReleaseDirectory "D:\Release\SYNC_Twinkle" -XxhsumPath "D:\Tools\xxhsum.exe"
```

## ZIP の内容

```text
SYNC_Twinkle/
  SYNC_Twinkle.auf2
  README.md
  LICENSE
  COMPONENT_NOTICES.md
```

同梱 README の画像は、対応するリリースタグのソースを参照します。リリースには `SYNC_Twinkle.zip` と `SYNC_Twinkle.catalog.json` を添付します。
