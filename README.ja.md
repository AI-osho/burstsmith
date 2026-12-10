# BurstSmith

2D と 3D の Godot 4 ゲーム用に、高品質な一発もののエフェクト（ヒット、爆発、斬撃、回復、レベルアップなど）を作るツール
です。HDR の発光、画面の歪み、光の当たる煙を使い、1つの JSON セットから、ゲームにそのまま置けるシーンとして書き出します。
人が選んで仕上げるためのアプリと、AI エージェントのための MCP サーバーがあります。

[English](README.md)

![BurstSmith のアプリ：3D の爆発の候補4つを並べて比べる](docs/images/app-3d.png)

## できること

- **14種類**：ヒット、ガード、爆発、アイテム取得、着地、斬撃、撃破、マズルフラッシュ、ダッシュ／ジャンプ、回復、
  レベルアップ、溜め、テレポート、地面たたき。強さは弱・中・強、必要なものは向きも指定でき、最大4つの候補から選べます。
- **セット全体で1つのスタイル**：5つのプリセット（ember、arcane、life、holy、volt）と、色・大きさ・明るさ・歪みの調整。
  ゲームのエフェクトに統一感が出ます。
- **見た目**：HDR の発光、画面を曲げる衝撃波と陽炎、法線マップで光が当たる煙、手描き風の炎と閃光、短いライト、
  画面の揺れとヒットストップ（ゲーム側でつなぐシグナル）。
- **書き出しはふつうのシーン**：エフェクトごとの `.tscn`、プレビュー用のシーン、必要なプロジェクト設定と呼び出し方を
  書いた README。アドオンは不要です。書き出し直すと、BurstSmith が作ったファイルだけを置き換えます。
- **2D と 3D**：同じセットから、ピクセル単位の `Node2D` か、メートル単位の `Node3D` のシーンを作れます。

## 必要なもの

- [Godot 4.7](https://godotengine.org/download)（macOS では `brew install --cask godot`、または公式サイトのアプリ）。
  BurstSmith は Godot のプロジェクトで、手元の Godot が動かします。別のアプリのインストールや許可は要りません。
- `measure` と MCP の `bs_measure` を使う場合：python3 と Pillow（`python3 -m pip install --user pillow`）。
- MCP サーバーを使う場合：Node.js 22 以上。

## 使い方

```bash
git clone https://github.com/AI-osho/burstsmith.git
cd burstsmith
bin/burstsmith app          # または、Godot で project.godot を開いて再生
```

アプリでは、**新しいセット**（アクション用の8種から始めることもできます）→ エフェクトを追加 → それぞれ気に入った候補を
クリック → **書き出し…** でゲームのプロジェクト（例：`res://fx`）に書き出します。画面は英語と日本語に対応し、
テーマは4つ（Crystal、Console、Night、Clean）です。

ゲーム側では、たとえば次のように呼び出します。

```gdscript
const HIT := preload("res://fx/hit_heavy.tscn")

func _on_hit(pos: Vector2) -> void:
	var fx := HIT.instantiate()
	fx.position = pos
	fx.shake_requested.connect(_on_shake)        # (強さ, 時間)：カメラを揺らす
	fx.hitstop_requested.connect(_on_hitstop)    # (時間)：攻撃した側と受けた側を止める
	add_child(fx)                                # すぐ再生し、終わると自分で消える
```

書き出した `README.md` に、必要なプロジェクト設定（HDR 2D、グロー）と、各エフェクトの原点を置く場所（当たった点、足元、
振りの支点など）が書いてあります。

## AI エージェント向け（MCP）

npm パッケージ `burstsmith` は、9つのツールを持つ MCP サーバーです。AI は種類と設定を調べ、セットを書き、**各エフェクトの
候補を画像で見て**選び、ゲームに書き出します。読み書きは作業フォルダーの中だけです。

```bash
claude mcp add burstsmith -- npx -y burstsmith@1.0.1 --work ~/games
```

ほかのクライアント（Codex、Cursor、Claude Desktop、Hermes）とツールの一覧：[mcp/README.ja.md](mcp/README.ja.md)。
MCP を使わない AI はコマンドラインを使えます。どちらも [docs/AI-GUIDE.md](docs/AI-GUIDE.md)（英語）に書いてあります。

## コマンドライン

```bash
bin/burstsmith check   my_set.json                      # セットを確かめ、各エフェクトの中身を表示
bin/burstsmith build   my_set.json ../my_game res://fx  # ゲームのプロジェクトに書き出す
bin/burstsmith measure ../my_game res://fx --out=report # 見える時間、大きさ、明るさ、描画の負荷、一覧画像
```

## ライセンス

MIT © OSHO（[LICENSE](LICENSE)）。手描き風のテクスチャと試験用のステージはこのプロジェクトのために生成したものです
（来歴：[sources/README.md](sources/README.md)、[stage/README.md](stage/README.md)）。アプリのドット文字は PixelMplus12
（M+ FONT LICENSE、[app/fonts/LICENSE.txt](app/fonts/LICENSE.txt)）です。
セキュリティー：[SECURITY.md](SECURITY.md)。変更履歴：[CHANGELOG.md](CHANGELOG.md)。
