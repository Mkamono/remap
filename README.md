# remap

macOS 用の自前キーリマッパー。[Karabiner-Elements](https://karabiner-elements.pqrs.org/) の設定を、依存ライブラリなしの軽量な常駐アプリで再現します。

- **Swift + `CGEventTap`** によるネイティブ実装
- カーネル拡張・ドライバ不要。**アクセシビリティ権限のみ**で動作
- メニューバー常駐（Dock アイコンなし）
- 設定ファイルを保存すると即時反映

## 機能

### キーリマップ

| 入力 | 出力 |
|------|------|
| Caps Lock | Left Control |
| Ctrl + E / D / S / F | ↑ / ↓ / ← / → |
| Ctrl + [ | Esc |
| Ctrl + H | Backspace |

修飾キーは透過するので、例えば `Ctrl + Shift + F` は `Shift + →`（範囲選択）になります。
一度リマップされたキーは、修飾キーを先に離しても、その物理キーを離すまで素の文字が入力されません。

### マウスフルエミュレーション（Right Shift を押している間）

| 入力 | 動作 |
|------|------|
| RShift + E / D / S / F | カーソル移動（上 / 下 / 左 / 右、押している間連続） |
| RShift + ; + E/D/S/F | スクロール |
| RShift + J / K / L | 左 / 中 / 右クリック |
| RShift + N | 速度 2倍 |
| RShift + M | 低速モード。押し始めは極低速で、動かし続けると通常速度まで徐々に加速 |

### マウスホイールの反転

macOS のナチュラルスクロールをオンにしたまま、設定の `mouse` 内に `"reverseWheel": true` を追加すると、通常のマウスホイールの縦・横方向を反転します。既定はオフです。メニューの OFF で反転も止まります。

トラックパッドの連続スクロール、慣性、Right Shift によるスクロールはそのまま通します。機種名ではなくイベントの形式で判別するため、ドライバで連続入力やアプリ生成のイベントに変換されたホイールには適用されません。

## 必要環境

- macOS 13 以降
- Apple Silicon
- Accessibility 権限

ローカルビルドには Xcode Command Line Tools（`swiftc`）も必要です。

## 配布モデル

新しい推奨構成では、remap 自身は「起動されたら常駐してリマップを提供する」ことだけを担当し、インストール先やログイン時自動起動はマシン設定側（例: mise の bootstrap）で管理します。

既存の `build.sh` / `install.sh` / `uninstall.sh` は移行互換のため当面残します。従来どおり repo clone から使う場合は引き続き利用できますが、新規セットアップでは GitHub Releases + mise を推奨します。

`vX.Y.Z` tag を push すると GitHub Actions が以下を行います。

1. arm64 向け `remap.app` をビルド
2. ad-hoc code signing
3. `remap-<version>-arm64.zip` と SHA-256 を GitHub Release に公開
4. その Release を参照する `mise.example.toml` を main に更新

`mise.example.toml` には、`/Applications/remap.app` へのインストールと、任意の LaunchAgent 設定が含まれます。

> GitHub Releases のビルドは Developer ID 署名・notarization を行いません。初回起動時の Gatekeeper 操作や Accessibility 許可は手動で必要です。また ad-hoc 署名のため、アプリ更新後に Accessibility の再許可が必要になる場合があります。

## ローカルビルド

```sh
bash scripts/test.sh
bash scripts/build-app.sh
open dist/remap.app
```

成果物は `dist/remap.app` に生成されます。

ローカルの Keychain に code-signing identity `remap-signing` が存在する場合はそれを使って署名し、存在しなければ ad-hoc 署名へフォールバックします。別名を使う場合は `SIGN_IDENTITY` を指定できます。

```sh
SIGN_IDENTITY=my-signing bash scripts/build-app.sh
```

安定したローカル署名 identity を使うと、同じ Mac 上での再ビルド時に Accessibility 権限を維持しやすくなります。

## Accessibility 権限

初回起動時に **システム設定 → プライバシーとセキュリティ → アクセシビリティ** で `remap` を許可してください。

権限が未付与の場合、remap は許可状態を監視し、許可された時点で `CGEventTap` を開始します。

## 設定

設定は次の JSON ファイルです。

```text
~/.config/remap/config.json
```

ファイルが無ければ初回起動時にデフォルトを生成します。保存すると再起動なしで反映されます。

`mouse` は数値ごと、`mouseMode` は動作ごとに省略できます。`remap.bindings` に有効な組が1つ以上あれば表全体を置換します。たとえば次の設定では Ctrl+H と Ctrl+[ だけが有効です。

```json
{"remap":{"bindings":{"h":"delete","left_bracket":"escape"}}}
```

不正な JSON では既定値に戻ります。未知のマウスキー名はその動作を無効にします。全動作が無効なら既定の割り当てに戻ります。キー名は [Config.swift](src/Config.swift) を参照してください。

## 実行時の動作

- Caps Lock は IOKit の UserKeyMapping でキーボードごとに適用し、設定での解除時と正常終了時に以前の割り当てに戻します。従来どおりメニューの OFF はイベント変換だけを停止します。
- キー変換は押した時の割り当てを離すまで使います。設定変更時に移動とドラッグは停止するので、操作を再開するには方向キーやボタンを押し直します。
- 起動と更新は mise 側で管理します。署名変更時は LaunchAgent を bootout してからパッケージを交換し、bootstrap します。権限表示がオンでも動かない場合は古い登録を削除し、/Applications/remap.app を再登録してください。

設計と検証方法は [PLAN.md](PLAN.md) を参照してください。
