# TetherBlade(仮称)

> **開発の状況: Phase 1(遊びの芯)。名前は仮称です。**
> いまあるのは、動きだけの部屋 5 つ(敵もコースもまだ無い)と、手触りの値を遊びながら変える調整画面です。走る・跳ぶ・ワイヤーを杭に刺す・振る・漕ぐ・巻く・離す・速さの段・カメラ・尾と音が動きます。

ワイヤーを杭に刺して振り子で飛び回り、速さを保ったまますれ違いざまに敵を斬る、横スクロールのアクションゲーム。Windows 用。絵は Blender の台本で作る。

![Blender の台本で描いた自分の動き(上から 跳ぶ・走る・立つ・振る)](docs/phase1-player.png)

## 操作

| 動作 | キーボード+マウス | ゲームパッド |
|---|---|---|
| 走る・漕ぐ(刺さっている間) | A / D | 左スティック |
| 巻く・伸ばす(刺さっている間) | W / S | 左スティック上下 |
| 狙う | マウスの位置(自分からの向き) | 右スティック(倒していなければ左スティック) |
| 跳ぶ(押す長さで高さが変わる) | Space | A |
| 刺す(押している間は刺さったまま、離すと外れる) | マウス左 | RT |
| 部屋を選ぶ | 1〜5 / Tab(次の部屋) | Back(次の部屋) |
| やり直す | R | Y |
| 調整画面(デバッグの exe だけ) | F1 | - |

刺さるのは杭だけです。狙いの向きの近くにある、届く杭に黄色の輪が出ます。輪が出ている時に押すと刺さります。

## 動きの部屋

| 部屋 | 並べ方 |
|---|---|
| 1 | 杭 1 本(振って離すだけ) |
| 2 | 等間隔の杭 5 本 |
| 3 | 高さの違う杭 5 本 |
| 4 | 間の遠い杭 3 本(1000 px おき。大きく漕ぐか巻いて高さを稼いで、離して飛ぶ) |
| 5 | 穴の上の杭 3 本(落ちると部屋の始めに戻る) |

## 動かすのに要る物

| 物 | 版 |
|---|---|
| Godot | 4.7.2(Windows の書き出しテンプレートも) |
| Blender | 4.2 LTS(絵を作り直す時だけ) |
| Python | 3.11 以上と Pillow(絵をシートにまとめる時だけ) |

Godot と Blender の場所は環境変数 `GODOT`・`BLENDER` で渡します(無ければ PATH の `godot`・`blender`)。どのコマンドも窓を出しません。

```
python tools/gd.py import          # 最初に 1 回(取り込み)
python tools/gd.py test            # テスト
python tools/gd.py export          # build/TetherBlade.exe を作る(リリース。調整画面は開けない)
python tools/gd.py export debug    # build/TetherBlade_tuning.exe を作る(デバッグ。F1 で調整画面)
python tools/gd.py smoke [debug]   # 書き出した exe を窓なしで起動し、部屋 1 を決まった入力の列で遊んで確かめる
python tools/gd.py art             # Blender で描き出し(art_out/)、シートにまとめる(assets/sprites/)
python tools/gd.py run res://tools/bench_step.gd   # world.step() の時間と、bot が出した速さを測る
python tools/gen_sfx.py            # 仮の効果音を合成して audio/ に書く(何度回しても同じバイト列)
```

## 作り

```
core/        画面に依存しないロジック。world(1 部屋の状態と step)・mover(動き)・anchor_pick(刺す杭の選び方)・
             course_store(部屋の json の読み込みと検査)・balance(調整値)・strings(文言)・rng
data/        動きの部屋(courses/tuning/1〜5.json)と、smoke の入力の列(smoke.json)
ui/          画面。main(進める・描く・入力)・room_view(床・杭・糸)・camera_rig(寄り引き)・tuning_panel(調整画面)・sfx・
             シートの読み込み(sprites.gd)と、足元で立たせる絵(actor.gd)
audio/       仮の効果音(tools/gen_sfx.py が作る)
art_src/     Blender の台本(物ごと)と色の表(palette.py)
tools/art/   render.py(Blender で描き出す)・pack.py(シートと表にまとめる)
assets/sprites/  シートの PNG とコマの表の JSON
tests/       自前のテストランナー(python tools/gd.py test)と、部屋を自動で遊ぶ bot
```

動きは core が 1/120 秒の刻みで決め、画面は経った時間ぶん進めて描くだけです。同じ部屋と同じ入力の列なら、毎回同じ軌道になります。振り子は物理エンジンを使わず、糸が張っている間は位置を杭からの距離が糸の長さの円の上へ戻し、外向きの速さを消す自前の計算です。

絵は「台本で形と骨と動きを組む → 背景透過の連番を描き出す → 1 枚のシートとコマの表(足元の点・印)にまとめる → Godot が起動時に読む」の流れです。2 倍の大きさで描き、画面では半分に縮めて出します(画面で 1 m = 50 px)。ワイヤーそのものは絵に焼かず、振っている間は画面のコードが絵を糸の向きに回し、糸をつかむ手から杭へ線を引きます。

## ライセンス

MIT(LICENSE)。
