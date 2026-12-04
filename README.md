# TetherBlade(仮称)

> **開発の状況: Phase 0(試作の土台)。まだ遊べません。名前は仮称です。**
> いまあるのは、Godot のプロジェクト・Windows の exe の書き出し・テスト・Blender で描いた自分(走る・振る)をシートにして Godot で動かす通り道だけです。

ワイヤーを杭に刺して振り子で飛び回り、速さを保ったまますれ違いざまに敵を斬る、横スクロールのアクションゲーム。Windows 用。絵は Blender の台本で作る。

![Blender の台本で描いた自分の 2 つの動き(上は走る、下はワイヤーにぶら下がって脚で漕ぐ「振る」)](docs/phase0-player.png)

## 動かすのに要る物

| 物 | 版 |
|---|---|
| Godot | 4.7.2(Windows の書き出しテンプレートも) |
| Blender | 4.2 LTS(絵を作り直す時だけ) |
| Python | 3.11 以上と Pillow(絵をシートにまとめる時だけ) |

Godot と Blender の場所は環境変数 `GODOT`・`BLENDER` で渡します(無ければ PATH の `godot`・`blender`)。どのコマンドも窓を出しません。

```
python tools/gd.py import     # 最初に 1 回(取り込み)
python tools/gd.py test       # テスト
python tools/gd.py export     # build/TetherBlade.exe を作る
python tools/gd.py smoke      # 書き出した exe を窓なしで 1 秒動かし、終了コード 0 を確かめる
python tools/gd.py art        # Blender で描き出し(art_out/)、シートにまとめる(assets/sprites/)
```

## 作り

```
core/        画面に依存しないロジック(乱数・調整値・文言)
ui/          画面。シートの読み込み(sprites.gd)と、足元で立たせる絵(actor.gd)
art_src/     Blender の台本(物ごと)と色の表(palette.py)
tools/art/   render.py(Blender で描き出す)・pack.py(シートと表にまとめる)
assets/sprites/  シートの PNG とコマの表の JSON
tests/       自前のテストランナー(python tools/gd.py test)
```

絵は「台本で形と骨と動きを組む → 背景透過の連番を描き出す → 1 枚のシートとコマの表(足元の点・印)にまとめる → Godot が起動時に読む」の流れです。2 倍の大きさで描き、画面では半分に縮めて出します(画面で 1 m = 50 px)。ワイヤーそのものと、糸の角度に合わせた体の傾きは絵に焼かず、画面のコードで足します。

## ライセンス

MIT(LICENSE)。
