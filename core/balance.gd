# 調整値。数値はここだけに置く(INV-7)。TUNING は §9.9 の調整値で、調整画面(D-9)で動かしながら変えられる。
# TUNING_RANGE はつまみの範囲(最小・最大・刻み)。調整画面で決めた値は、依頼者が「決めた」と言った後に TUNING へ書き戻す。
# 写し元: knock-chain の core/balance.gd(コミット 242bcba)。Phase 1 の動きの値を足した。
extends RefCounted

const TICK_HZ := 120
const DT := 1.0 / TICK_HZ
const MAX_STEPS_PER_FRAME := 8

# §9.9 の初期値(根拠なし。調整の会で決める)。TIER_SPEED は [0, 段 2, 段 3] を 2 つの名前に分けた(つまみを 1 本ずつにするため)。
# JUMP_SPEED・JUMP_CUT・CAMERA_ZOOM_STRENGTH は §9.9 に無い値(FR-1 の跳ぶ・FR-22 の引きの強さに要る)。
const TUNING := {
	"G": 1800.0,  # 重力(px/秒²)
	"RUN_SPEED": 320.0,  # 地面の速さ(px/秒)
	"RUN_ACCEL": 2400.0,  # 地面の加速と減速(px/秒²)
	"AIR_ACCEL": 600.0,  # 空中の左右(刺さっていない時。RUN_SPEED より速くはしない)
	"JUMP_SPEED": 680.0,  # 跳んだ瞬間の上向きの速さ(px/秒)
	"JUMP_CUT": 0.45,  # 上っている途中で跳ぶを離した時に残る上向きの速さの割合(押す長さで高さが変わる、FR-1)
	"PUMP_ACCEL": 500.0,  # 漕ぐ加速(円の接線の向き、px/秒²)
	"REEL_SPEED": 400.0,  # 巻く・伸ばす速さ(px/秒)
	"ROPE_MIN": 80.0,  # 巻ける下限の長さ(px)
	"TETHER_RANGE": 520.0,  # 刺せる距離(px)。伸ばす(reel_out)の上限もこれ
	"AIM_CONE_DEG": 25.0,  # 狙いの補助の角度(度)
	"TIER_SPEED_2": 900.0,  # 段 2 になる速さ(px/秒)
	"TIER_SPEED_3": 1500.0,  # 段 3 になる速さ
	"TIER_DECAY_TICKS": 30.0,  # 地面にいる tick がこれを超えると段 1 に戻る
	"MAX_SPEED": 2600.0,  # 速さの上限(px/秒)
	"CAMERA_LOOKAHEAD": 0.35,  # 先読み: 速さの上限で、画面の幅のこの割合だけ進む向きの先を映す
	"CAMERA_ZOOM_MIN": 0.7,  # 引きの下限の倍率(速さの上限の時)
	"CAMERA_ZOOM_STRENGTH": 1.0,  # 引きの強さ 0〜1(FR-22。0 で倍率はいつも 1、INV-6)
}

# つまみの範囲 [最小, 最大, 刻み]。TUNING と同じ名前を全部持つ(tests が見る)
const TUNING_RANGE := {
	"G": [600.0, 4000.0, 10.0],
	"RUN_SPEED": [100.0, 900.0, 10.0],
	"RUN_ACCEL": [400.0, 8000.0, 50.0],
	"AIR_ACCEL": [0.0, 3000.0, 25.0],
	"JUMP_SPEED": [300.0, 1400.0, 10.0],
	"JUMP_CUT": [0.0, 1.0, 0.05],
	"PUMP_ACCEL": [0.0, 3000.0, 25.0],
	"REEL_SPEED": [0.0, 1500.0, 10.0],
	"ROPE_MIN": [20.0, 400.0, 5.0],
	"TETHER_RANGE": [200.0, 1200.0, 10.0],
	"AIM_CONE_DEG": [0.0, 90.0, 1.0],
	"TIER_SPEED_2": [200.0, 3000.0, 25.0],
	"TIER_SPEED_3": [300.0, 4000.0, 25.0],
	"TIER_DECAY_TICKS": [0.0, 240.0, 1.0],
	"MAX_SPEED": [500.0, 6000.0, 50.0],
	"CAMERA_LOOKAHEAD": [0.0, 0.5, 0.01],
	"CAMERA_ZOOM_MIN": [0.3, 1.0, 0.01],
	"CAMERA_ZOOM_STRENGTH": [0.0, 1.0, 0.05],
}

const ROPE_SLACK_EPS := 0.5  # 拘束の誤差の許し(px)。INV-3
const SUBSTEP_PX := 12.0  # 1 tick にこれ以上進む時は割って当たりを見る
const PLAYER_W := 28.0  # 自分の当たりの箱(px)。位置は箱の真ん中。画面で 1 m = 50 px、背丈 1.7 m
const PLAYER_H := 84.0
const FALL_MARGIN := 200.0  # 部屋の下の端からこれだけ落ちたら、部屋の始めに戻す(Phase 1 の最小。チェックポイントは Phase 2)
const MOVE_EPS := 10.0  # これより遅ければ止まっている(絵と向きだけに使う)

# 画面(ui)の値
const CAMERA_SMOOTH := 8.0  # カメラが狙いの位置と倍率へ寄る速さ(1/秒)
const HAND_OFFSET := 56.0  # 振る絵で、糸をつかむ手が体の真ん中からどれだけ杭の側にあるか(px)
const TRAIL_POINTS := 24  # 尾の点の数(1 フレーム 1 点)
const TRAIL_WIDTH := [6.0, 10.0, 14.0]  # 段 1・2・3 の尾の太さ
const WHIFF_LINE_PX := 90.0  # 空振りの線の長さ
const WHIFF_SECONDS := 0.18  # 空振りの線が消えるまで
const AIM_RING_PX := 22.0  # 選んでいる杭の印の大きさ
const ANCHOR_PX := 9.0  # 杭の大きさ
const GRID_PX := 200.0  # 部屋の奥の格子の間(速さが見えるように)
const TRAIL_MIN_SPEED := 1.2  # RUN_SPEED のこの倍より速い時だけ尾を伸ばす
const TIER_UP_SEMITONES := 4  # 段 3 に上がった音は、段 2 よりこれだけ高く鳴らす

# 入力(ui)の値
const STICK_DEADZONE := 0.2  # スティックの遊び
const TRIGGER_DEADZONE := 0.3  # RT の遊び
const AIM_STICK_MIN := 0.3  # スティックをこれ以上倒したら狙いに使う
const PAD_SWITCH := 0.5  # スティックをこれ以上倒したら、狙いをマウスからゲームパッドへ切り替える
const MOUSE_SWITCH_PX := 2.0  # マウスがこれ以上動いたら、狙いをマウスへ戻す

const SMOKE_MAX_TICKS := 1200  # --smoke で部屋 1 を遊ぶ長さの上限(10 秒)
