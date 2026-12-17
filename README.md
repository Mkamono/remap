# remap

ホームポジションから手を動かさずに、カーソル移動やマウス操作ができる Mac 用のキーリマッパーです。

<img src="docs/preview.png" width="760" alt="ControlとE・S・D・Fで上・左・下・右の矢印キー、右Shiftと同じ4キーでマウスポインタを移動">

## はじめに

Apple Silicon 搭載の Mac（macOS 13 以降）で使えます。[最新版の ZIP と SHA-256](https://github.com/Mkamono/remap/releases/latest) をダウンロードし、チェックサムを照合してから ZIP を展開します。`remap.app` を「アプリケーション」に移して開きます。

配布版は Apple の公証を受けていません。起動が制限された場合は、[Apple の案内](https://support.apple.com/ja-jp/guide/mac-help/mh40617/mac)を確認してください。

「システム設定」→「プライバシーとセキュリティ」→「アクセシビリティ」で remap を許可すると、キー変換が始まります。メニューバーのキーボードを左クリックすると変換を一時停止・再開できます。右クリックでメニューが開きます。

## まず試す操作

| キー | 既定の動作 |
| --- | --- |
| Caps Lock | 左 Control |
| Control ＋ E / S / D / F | ↑ / ← / ↓ / → |
| Control ＋ [ / H | Esc / Backspace |
| 右 Shift ＋ E / S / D / F | マウスポインタを上 / 左 / 下 / 右に移動 |
| 右 Shift ＋ J / K / L | 左 / 中 / 右クリック |
| 右 Shift ＋ ; ＋ E / S / D / F | スクロール |

## 設定を変える

初回起動時に `~/.config/remap/config.json` が作られます。保存するとすぐに反映され、設定に誤りがあれば警告アイコンが出て直前の設定が残ります。

例えば、トラックパッドのスクロール方向を保ったままマウスホイールだけを反転するには、既存の `mouse` に `"reverseWheel": true` を追加します。

Control の変換を次の2つに絞る場合は、`remap.bindings` を次のように指定します。**既定の変換表全体が置き換わる**ため、残したいキーも含めてください。

```json
{
  "remap": {
    "bindings": { "h": "delete", "left_bracket": "escape" }
  }
}
```

---

[開発・リリース手順](docs/development.md) · [mise の設定例](mise.example.toml)
