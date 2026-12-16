# remap

macOS 用の自前キーリマッパー。[Karabiner-Elements](https://karabiner-elements.pqrs.org/) の設定を、依存ライブラリなしの軽量な常駐アプリで再現します。

<img src="docs/preview.png" width="760" alt="ControlとE・S・D・Fで上・左・下・右の矢印キー、右Shiftと同じ4キーでマウスポインタを移動">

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

macOS のナチュラルスクロールをオンにしたまま、設定の `mouse` 内に `"reverseWheel": true` を追加すると、通常のマウスホイールの縦・横方向を反転します。既定はオフです。キーボードアイコンを左クリックして OFF にすると反転も止まります。右クリックでメニューを開きます。

トラックパッドの連続スクロール、慣性、Right Shift によるスクロールはそのまま通します。機種名ではなくイベントの形式で判別するため、ドライバで連続入力やアプリ生成のイベントに変換されたホイールには適用されません。

## 必要環境

- macOS 13 以降
- Apple Silicon
- Accessibility 権限

ローカルビルドには Xcode Command Line Tools（`swiftc`）も必要です。

## 配布モデル

インストールとログイン時の自動起動は [mise.example.toml](mise.example.toml) を使ってマシン側で管理します。

`mise.example.toml` には、`/Applications/remap.app` へのインストールと、任意の LaunchAgent 設定が含まれます。

> GitHub Releases のビルドは Developer ID 署名・notarization を行いません。初回起動時の Gatekeeper 操作や Accessibility 許可は手動で必要です。また ad-hoc 署名のため、アプリ更新後に Accessibility の再許可が必要になる場合があります。

## ローカルビルド

```sh
bash scripts/test.sh
./scripts/build-app.sh
```

ローカルビルドも配布版と同じ ad-hoc 署名です。固定の証明書を使う場合は、起動前にマシン側で署名してください。

## Accessibility 権限

初回起動時に **システム設定 → プライバシーとセキュリティ → アクセシビリティ** で `remap` を許可してください。

権限が未付与の場合、remap は許可状態を監視し、許可された時点で `CGEventTap` を開始します。

## 設定

設定は次の JSON ファイルです。

```text
~/.config/remap/config.json
```

ファイルが無ければ初回起動時にデフォルトを生成します。保存すると再起動なしで反映されます。

`mouse` は数値ごと、`mouseMode` は動作ごとに省略できます。`remap.bindings` はすべての組が有効な場合だけ表全体を置換します。たとえば次の設定では Ctrl+H と Ctrl+[ だけが有効です。

```json
{"remap":{"bindings":{"h":"delete","left_bracket":"escape"}}}
```

キー名・修飾キーの誤記、変換元の重複、不正な JSON や読み込み失敗時は警告アイコンを表示し、直前の有効な設定を維持します。初回起動時は既定値を使います。マウス操作のキー名に空文字を指定するとその動作を無効にします。全動作を無効にもできます。キー名は [Config.swift](src/Config.swift) を参照してください。名前のないキーも `keycode76`（テンキーの Enter）など macOS の仮想キーコードで指定できます。

`mouseMode.modeKey` には修飾キーのほか、通常キー（例 `keycode122` で F1）も指定できます。モード用に使うキーの通常入力は抑止されます。`remap.bindings` の省略時は既定値を使い、空のオブジェクト `{}` を指定したときはキー変換を行いません。

## 実行時の動作

- Caps Lock は IOKit の UserKeyMapping でキーボードごとに適用し、メニューを OFF にしたとき、設定で無効にしたとき、正常終了したときに元の割り当てに戻します。OFF の間はキーボードを再接続しても変換しません。ON に戻すと現在の設定をすぐに適用します。
- キー変換は押した時の割り当てを離すまで使います。設定変更時に移動とドラッグは停止するので、操作を再開するには方向キーやボタンを押し直します。
- 起動と更新は mise 側で管理します。権限表示がオンでも動かない場合は古い登録を削除し、/Applications/remap.app を再登録してください。

設計と検証方法は [PLAN.md](PLAN.md) を参照してください。

## リリース

Apple Silicon の Mac で GitHub CLI にログインし、main に変更を push して CI を確認します。公開には `mise.example.toml` より新しいバージョンを指定します。

```sh
scripts/release.sh --dry-run
scripts/release.sh --publish X.Y.Z  # 実際のバージョンに置き換える
```

コミット済みの HEAD を一時ディレクトリでテスト、ビルドし、ZIP を展開して署名、arm64、バージョンを検証します。未追跡ファイルは含みません。公開時はリモートの main と一致し、追跡ファイルに変更がない状態で実行します。スクリプトがタグと GitHub Release を作成し、再取得した ZIP の SHA-256 を照合して `mise.example.toml` を main に反映します。

Mac が使えない場合は、最新の main から次の手順で GitHub ホストのランナーを使います。タグの push だけでは公開されません。

```sh
tag=vX.Y.Z
git push origin "HEAD:refs/tags/$tag"
gh workflow run release.yml --ref "$tag"
```

同じ版を両方から公開しないでください。失敗した場合はタグ、Release、配布ファイル、`mise.example.toml` の順に確認し、完了した処理を繰り返さずに残りを復旧します。
