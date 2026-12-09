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
	# 段 2 になる速さ。§9.9 の 900 から下げた(2026-12-05 の決定、Phase 2 の担当のおすすめ): 900 では段 2 の幅(900〜1000)が狭く、
	# bot では段 2 の tick が部屋ごとに 5〜12 しか無かった。700 では走って跳んだ瞬間(約 738 px/秒)で段 2 になる(test_motion が見る)
	"TIER_SPEED_2": 700.0,
	# 段 3 になる速さ。§9.9 の 1500 から下げた(2026-12-05 の決定): 漕ぐ bot の速さの最大は 部屋 2 で 1079・部屋 3 で 1466 px/秒で、
	# 1500 では既定の値で段 3 に届かなかった。部屋 2・3 の両方で届くよう 1079 より下にした
	"TIER_SPEED_3": 1000.0,
	"TIER_DECAY_TICKS": 30.0,  # 地面にいる tick がこれを超えると段 1 に戻る
	"MAX_SPEED": 2600.0,  # 速さの上限(px/秒)
	"CAMERA_LOOKAHEAD": 0.35,  # 先読み: 速さの上限で、画面の幅のこの割合だけ進む向きの先を映す
	"CAMERA_ZOOM_MIN": 0.7,  # 引きの下限の倍率(速さの上限の時)
	"CAMERA_ZOOM_STRENGTH": 1.0,  # 引きの強さ 0〜1(FR-22。0 で倍率はいつも 1、INV-6)
	# Phase 2(斬り・跳ね返し・被弾)。§9.9 にある物は初期値もそのまま。tick と体力は使う所で int にする
	"CUT_SPEED_KEEP": 0.92,  # 斬った後に残る速さ(D-4)
	"BOUNCE_SPEED_KEEP": 0.3,  # 跳ね返された後の速さ(D-5)
	"BOUNCE_MIN_SPEED": 260.0,  # §9.9 に無い: 跳ね返された時の速さの下限(遅く触れても、はっきり押し返す)
	"FLYER_BOOST": 1.05,  # flyer を斬った時の速さの倍率
	"HITSTOP_CUT": 3.0,  # 斬った時の止め(tick)
	"HITSTOP_CUT_T3": 5.0,  # 段 3 で斬った時の止め(tick)
	"TELEGRAPH_MIN_TICKS": 48.0,  # 敵の攻撃の予兆の最短(FR-13)。どの攻撃も max(種類の値, これ)
	"PLAYER_HP": 3.0,
	"HURT_INVULN_TICKS": 90.0,  # §9.9 に無い: 当たった後の短い無敵(FR-13)
	"SLASH_REACH": 80.0,  # §9.9 に無い: 斬るボタンの届く長さ(体の前の縁から、px)
	"SLASH_ACTIVE_TICKS": 8.0,  # §9.9 に無い: 斬るボタンの当たりが出ている tick
	"SLASH_COOLDOWN_TICKS": 30.0,  # §9.9 に無い: 押してから次に振れるまでの tick
	# 敵 6 種の動き(§9.6 は硬さと動きの一言だけなので、全部ここで足した仮の値)。名前は <種類>_<値>
	"GRUNT_SPEED": 90.0,  # 歩く速さ(px/秒)
	"GRUNT_SIGHT": 450.0,  # 自分が横にこれより近いと寄ってくる(px)
	"GRUNT_PATROL": 220.0,  # 家からこれより先へは歩かない(px)
	"GRUNT_PUNCH": 56.0,  # 体の前の拳の箱の幅(px)
	"GRUNT_TELE": 48.0,  # 予兆(実際は max(これ, TELEGRAPH_MIN_TICKS))
	"GRUNT_ATTACK": 10.0,  # 殴る当たりが出ている tick
	"GRUNT_REST": 60.0,  # 殴った後の休み
	"FLYER_AMP_X": 60.0,  # 家のまわりを漂う幅(px)
	"FLYER_AMP_Y": 30.0,
	"FLYER_PERIOD_X": 300.0,
	"FLYER_PERIOD_Y": 190.0,
	"GUNNER_RANGE": 800.0,  # 自分がこれより近いと狙う(px)
	"GUNNER_TELE": 60.0,
	"GUNNER_REST": 120.0,
	"GUNNER_BULLET_SPEED": 420.0,  # px/秒
	"GUNNER_BULLET_R": 8.0,
	"GUNNER_BULLET_LIFE": 480.0,
	"BRUTE_SIGHT": 600.0,
	"BRUTE_TELE": 72.0,
	"BRUTE_CHARGE_SPEED": 650.0,  # px/秒
	"BRUTE_CHARGE": 60.0,
	"BRUTE_PATROL": 500.0,  # 家からこれより先へは突進しない(px)
	"BRUTE_REST": 90.0,
	"SPIKER_BOB": 16.0,  # 上下に揺れる幅(px)
	"SPIKER_BOB_PERIOD": 160.0,
	"SPIKER_IDLE": 120.0,  # 棘を引っ込めている tick
	"SPIKER_TELE": 48.0,
	"SPIKER_SPIKE": 60.0,  # 棘を出している tick
	"SPIKER_SPIKE_R": 64.0,  # px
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
	"CUT_SPEED_KEEP": [0.5, 1.0, 0.01],
	"BOUNCE_SPEED_KEEP": [0.0, 1.0, 0.05],
	"BOUNCE_MIN_SPEED": [0.0, 1000.0, 10.0],
	"FLYER_BOOST": [1.0, 1.5, 0.01],
	"HITSTOP_CUT": [0.0, 20.0, 1.0],
	"HITSTOP_CUT_T3": [0.0, 20.0, 1.0],
	"TELEGRAPH_MIN_TICKS": [12.0, 240.0, 1.0],
	"PLAYER_HP": [1.0, 9.0, 1.0],
	"HURT_INVULN_TICKS": [0.0, 240.0, 1.0],
	"SLASH_REACH": [20.0, 240.0, 5.0],
	"SLASH_ACTIVE_TICKS": [1.0, 30.0, 1.0],
	"SLASH_COOLDOWN_TICKS": [1.0, 120.0, 1.0],
	"GRUNT_SPEED": [0.0, 600.0, 5.0],
	"GRUNT_SIGHT": [0.0, 1500.0, 10.0],
	"GRUNT_PATROL": [0.0, 1500.0, 10.0],
	"GRUNT_PUNCH": [10.0, 200.0, 2.0],
	"GRUNT_TELE": [0.0, 240.0, 1.0],
	"GRUNT_ATTACK": [1.0, 60.0, 1.0],
	"GRUNT_REST": [0.0, 300.0, 1.0],
	"FLYER_AMP_X": [0.0, 300.0, 5.0],
	"FLYER_AMP_Y": [0.0, 300.0, 5.0],
	"FLYER_PERIOD_X": [30.0, 1200.0, 10.0],
	"FLYER_PERIOD_Y": [30.0, 1200.0, 10.0],
	"GUNNER_RANGE": [100.0, 2000.0, 10.0],
	"GUNNER_TELE": [0.0, 240.0, 1.0],
	"GUNNER_REST": [0.0, 600.0, 1.0],
	"GUNNER_BULLET_SPEED": [50.0, 2000.0, 10.0],
	"GUNNER_BULLET_R": [2.0, 40.0, 1.0],
	"GUNNER_BULLET_LIFE": [30.0, 1200.0, 10.0],
	"BRUTE_SIGHT": [0.0, 1500.0, 10.0],
	"BRUTE_TELE": [0.0, 240.0, 1.0],
	"BRUTE_CHARGE_SPEED": [100.0, 2000.0, 10.0],
	"BRUTE_CHARGE": [1.0, 240.0, 1.0],
	"BRUTE_PATROL": [0.0, 1500.0, 10.0],
	"BRUTE_REST": [0.0, 300.0, 1.0],
	"SPIKER_BOB": [0.0, 100.0, 1.0],
	"SPIKER_BOB_PERIOD": [30.0, 600.0, 10.0],
	"SPIKER_IDLE": [0.0, 600.0, 1.0],
	"SPIKER_TELE": [0.0, 240.0, 1.0],
	"SPIKER_SPIKE": [1.0, 240.0, 1.0],
	"SPIKER_SPIKE_R": [20.0, 200.0, 2.0],
}

# 敵 6 種(§9.6)の形: hard は硬さ(段がこれ以上なら触れて斬れる)、w・h は当たりの箱(px、pos が真ん中)。
# 動きの値は TUNING の <種類>_<値>(つまみで変えられる)。予兆は max(<種類>_TELE, TELEGRAPH_MIN_TICKS)
const ENEMY := {
	"grunt": {"hard": 1, "w": 40.0, "h": 80.0},  # 歩いて寄り、前の拳の箱に自分が入ったら予兆 → 殴る → 休む
	"flyer": {"hard": 1, "w": 44.0, "h": 36.0},  # 家の位置のまわりを漂う(攻撃なし)。斬ると速さが FLYER_BOOST 倍
	"guard": {"hard": 2, "w": 48.0, "h": 88.0},  # 盾を構えて立つだけ(攻撃なし)。段 1 では跳ね返される
	"gunner": {"hard": 1, "w": 40.0, "h": 72.0},  # 届く所に自分が来たら、向きを決めて予兆 → 弾を 1 発 → 休む
	"brute": {"hard": 3, "w": 72.0, "h": 100.0},  # 見える所に自分が来たら、向きを決めて予兆 → 突進(体が攻撃)→ 休む
	"spiker": {"hard": 2, "w": 40.0, "h": 40.0},  # 杭のそばに浮いて揺れる。休み → 予兆 → 棘を出す(円が攻撃)をくり返す
}
# コースの json の敵に "still": true があれば、その敵は動かず攻撃しない(§1 の区間 3「敵は動かない」)

# ボス(§9.6・FR-12。Q-5 の「おすすめで作る」で担当が決めた案。依頼者が後で変えられるよう、決まりは全部ここ)。
# boss_1「浮き砦」: 区域 1 の宙をゆっくり 8 の字に漂う砦。上の左右に杭が 2 本(体と一緒に動く)、下に弱点(核)。
# 核に段 3(hard)で触れると体力 −1・ひるむ(stagger の間は止まって攻撃しない)・核が閉じる(stagger + core_shut)。段が足りないと跳ね返す。
# 攻撃は attacks の順にくり返す: fan = 核から自分へ向けた弾の扇、ring = 核から全方向の弾(回ごとに半分ずらす)。弾は斬るボタンで消え、撃つ間も動く。
# beam = 核から真下への柱、sweep = 核の高さの横一文字の帯(部屋の端から端、上か下へ逃げる)。この 2 つは予兆と攻撃の間は止まる。
# 体力が angry_hp 以下になると、動きが angry_speed 倍・休みが rest_angry に。体の形(shape・w・h)は絵だけで、当たりは無い(前を通り抜けられる)。
# 動き: 家から x = amp_x·sin(2π·時計/period_x)、y = amp_y·sin(2π·時計/period_y + phase_y_deg)。傾き = rot_amp_deg·sin(2π·時計/period_x)
#  + rot_speed_deg·時計(杭と核も一緒に回る)。Phase 4 の 3 体(区域 2〜4、Q-5 の「おすすめで作る」):
# boss_2「吊り鐘」: 区域 2 の谷に吊られた鐘。振り子のように左右へ振れて(真ん中で低い弧)傾く。上に杭 2 本、口に核。全方向の弾と真下の柱。
# boss_3「歯車の番人」: 区域 3 の工場の大歯車。ゆっくり回り、縁の杭 3 本も回る。核は真ん中(縁の杭から糸の長さ = 半径で振ると通る)。横の帯と扇。
# boss_4「空の城主」: 区域 4 の最後。速い 8 の字で少し傾く。杭 3 本、下に核。扇・柱・全方向・帯を順に全部。体力 5。
const BOSS_ID := 1000  # 出来事の enemy に入れるボスの番号(コースの敵の id はこれと重ならない)
const BOSS := {
	"boss_1": {"hp": 3, "hard": 3, "w": 280.0, "h": 150.0,
		"anchors": [[-150.0, -100.0], [150.0, -100.0]],  # 体の杭(体の真ん中から)
		"core": [0.0, 110.0], "core_r": 34.0,  # 弱点
		"amp_x": 420.0, "amp_y": 50.0, "period_x": 720.0, "period_y": 300.0,  # 家のまわりを漂う幅と周期(tick)
		"angry_hp": 1, "angry_speed": 1.6,
		"first_rest": 240, "rest": 150, "rest_angry": 90,
		"fan_tele": 60, "fan_ticks": 20, "fan_count": 5, "fan_spread_deg": 40.0, "fan_speed": 380.0, "fan_life": 480,
		"beam_tele": 72, "beam_ticks": 60, "beam_w": 90.0,
		"stagger": 120, "core_shut": 60, "attacks": ["fan", "beam"], "shape": "box"},
	"boss_2": {"hp": 4, "hard": 3, "w": 220.0, "h": 200.0,
		"anchors": [[-110.0, -100.0], [110.0, -100.0]],
		"core": [0.0, 110.0], "core_r": 36.0,
		"amp_x": 380.0, "amp_y": 70.0, "period_x": 640.0, "period_y": 320.0, "phase_y_deg": 90.0, "rot_amp_deg": -18.0,
		"angry_hp": 2, "angry_speed": 1.5,
		"first_rest": 240, "rest": 150, "rest_angry": 100,
		"ring_tele": 66, "ring_ticks": 20, "ring_count": 8, "ring_speed": 300.0, "ring_life": 420,
		"beam_tele": 72, "beam_ticks": 60, "beam_w": 100.0,
		"stagger": 120, "core_shut": 60, "attacks": ["ring", "beam"], "shape": "bell"},
	"boss_3": {"hp": 4, "hard": 3, "w": 300.0, "h": 300.0,
		"anchors": [[0.0, -150.0], [130.0, 75.0], [-130.0, 75.0]],
		"core": [0.0, 0.0], "core_r": 40.0,
		"amp_x": 260.0, "amp_y": 40.0, "period_x": 900.0, "period_y": 450.0, "rot_speed_deg": 0.25,
		"angry_hp": 2, "angry_speed": 1.5,
		"first_rest": 240, "rest": 160, "rest_angry": 100,
		"sweep_tele": 84, "sweep_ticks": 50, "sweep_h": 80.0,
		"fan_tele": 60, "fan_ticks": 20, "fan_count": 5, "fan_spread_deg": 50.0, "fan_speed": 400.0, "fan_life": 480,
		"stagger": 120, "core_shut": 60, "attacks": ["sweep", "fan"], "shape": "gear"},
	"boss_4": {"hp": 5, "hard": 3, "w": 340.0, "h": 170.0,
		"anchors": [[-170.0, -110.0], [0.0, -130.0], [170.0, -110.0]],
		"core": [0.0, 120.0], "core_r": 36.0,
		"amp_x": 460.0, "amp_y": 70.0, "period_x": 600.0, "period_y": 300.0, "rot_amp_deg": 10.0,
		"angry_hp": 2, "angry_speed": 1.5,
		"first_rest": 200, "rest": 130, "rest_angry": 90,
		"fan_tele": 60, "fan_ticks": 20, "fan_count": 7, "fan_spread_deg": 60.0, "fan_speed": 420.0, "fan_life": 480,
		"beam_tele": 72, "beam_ticks": 60, "beam_w": 100.0,
		"ring_tele": 66, "ring_ticks": 20, "ring_count": 10, "ring_speed": 320.0, "ring_life": 420,
		"sweep_tele": 84, "sweep_ticks": 50, "sweep_h": 80.0,
		"stagger": 120, "core_shut": 60, "attacks": ["fan", "beam", "ring", "sweep"], "shape": "box"},
}
const GUARD_UNDER_X := 120.0  # 区域のコースの guard は、横がこれ以内で刺せる距離の中に、上の杭がある所にだけ置く(面の検査)
const GOAL_W := 80.0  # ゴールの当たりの箱(足元の点から上へ)
const GOAL_H := 200.0

const ROPE_SLACK_EPS := 0.5  # 拘束の誤差の許し(px)。INV-3
const SUBSTEP_PX := 12.0  # 1 tick にこれ以上進む時は割って当たりを見る
const PLAYER_W := 28.0  # 自分の当たりの箱(px)。位置は箱の真ん中。画面で 1 m = 50 px、背丈 1.7 m
const PLAYER_H := 84.0
const FALL_MARGIN := 200.0  # 部屋の下の端からこれだけ落ちたら(または穴の箱に入ったら)、最後のチェックポイントへ戻す(D-11)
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
const CUT_LINE_PX := 120.0  # 斬り線の長さ(FR-9)
const CUT_LINE_SECONDS := 0.25  # 斬り線が消えるまで
const SLASH_ARC_DEG := 120.0  # 斬るボタンの弧の開き(絵だけ。当たりは体の前の箱)
const HURT_BLINK_MS := 80  # 無敵の間の点滅の間隔
# 手応え(共通 §4)。揺れは 0・半分・普通、白い光は入り切り(設定の画面、FR-22)
const SHAKE_LEVELS := {"0": 0.0, "half": 0.5, "full": 1.0}
const SHAKE_ORDER := ["full", "half", "0"]  # 設定の画面で押すたびにこの順に替わる

# 区域と保存・設定(§3・§9.10・FR-22)
const AREAS := 4  # 区域の数(§3)。区域 2〜4 は Phase 4
const BGM_PATH := "res://audio/bgm/area%d.wav"  # 区域ごとの曲(tools/gen_bgm.py が作る。git に入れない)
const BGM_DB := 0.0  # 曲の音量(dB)。曲は合成の時に控えめにしてある。全体の音量は設定の音量(Master の母線)
const GHOST_ALPHA := 0.35  # ゴースト(FR-27)の自分の絵の濃さ
const DEFAULT_SFX := 0.8  # 効果音の音量 0〜1
const SFX_STEP := 0.1
const DEFAULT_CAMERA := 1.0  # カメラの引きの強さ 0〜1(調整値 CAMERA_ZOOM_STRENGTH を上書きする)
const CAMERA_STEP := 0.1
const SHAKE_MS := 160.0  # 揺れが消えるまで
const SHAKE_CUT := 4.0  # 斬った時の揺れ(px)
const SHAKE_CUT_T3 := 7.0  # 段 3 で斬った時
const SHAKE_BOUNCE := 5.0  # 跳ね返された時
const SHAKE_HURT := 9.0  # 当たった時
const FLASH_MS := 70  # 白く光る長さ(斬った敵・跳ね返された敵)

# 入力(ui)の値
const STICK_DEADZONE := 0.2  # スティックの遊び
const TRIGGER_DEADZONE := 0.3  # RT の遊び
const AIM_STICK_MIN := 0.3  # スティックをこれ以上倒したら狙いに使う
const PAD_SWITCH := 0.5  # スティックをこれ以上倒したら、狙いをマウスからゲームパッドへ切り替える
const MOUSE_SWITCH_PX := 2.0  # マウスがこれ以上動いたら、狙いをマウスへ戻す

const SMOKE_MAX_TICKS := 3000  # --smoke の 1 回の流し(開発の部屋 1 つ)の長さの上限(25 秒)
const SMOKE_STEPS_PER_FRAME := 400  # --smoke で bot がコースを遊ぶ時、1 フレームに回す step の数(実時間を待たない)
const SMOKE_WAIT_SECONDS := 30.0  # --smoke で画面が替わるのを待つ上限
const CLEAR_HOLD_SECONDS := 1.2  # コースが済んでから結果の画面へ移るまで(「ゴール」を見せる)
