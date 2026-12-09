# 文言。画面に出す文字はここだけに置く(INV-7)。
# 写し元: knock-chain の core/strings.gd(コミット 242bcba)。Phase 1 の動きの部屋と調整画面の文言を足した。
extends RefCounted

const TITLE := "TetherBlade"
const SHEET_MISSING := "assets/sprites/player.json を読めない"
const ROOM_MISSING := "動きの部屋を読めない: %s"

const ROOM_NAMES := ["杭 1 本(振って離すだけ)", "等間隔の杭 5 本", "高さの違う杭 5 本", "縦の穴の杭 3 本(巻いて近づかないと次が届かない)", "穴の上の杭 3 本",
	"敵 grunt(歩いて殴る・硬さ 1)", "敵 flyer(漂う・硬さ 1)", "敵 guard(盾・硬さ 2)", "敵 gunner(弾を撃つ・硬さ 1)",
	"敵 brute(突進・硬さ 3)", "敵 spiker(杭のそばの棘・硬さ 2)"]
const HUD := "%s    体力 %d    速さ %d px/秒    段 %d    斬った %d    時間 %s    糸 %s"
const HUD_NO_ROPE := "-"
const HELP := "A/D 走る・漕ぐ    Space 跳ぶ    マウス左 刺す(押している間)    マウス右 斬る    W/S 巻く・伸ばす    R やり直す    Esc 一時停止"
const HELP_DEV := "    1〜9・0・- / Tab 開発の部屋    F1 調整画面"
const CLEAR := "ゴール  評価 %s"
const BOSS_DOWN := "撃破  評価 %s"
const COURSE_ERROR := "コースを読めない: "

# コースとボスの名前(§3: 区域 4 つ × コース 6 + ボス 1)
const COURSE_NAMES := {"1-1": "はじめの杭", "1-2": "穴の上の道", "1-3": "高い杭と漂う敵", "1-4": "盾と棘", "1-5": "突進の谷",
	"1-6": "区域 1 のまとめ", "1-B": "浮き砦",
	"2-1": "谷の入口", "2-2": "長い穴", "2-3": "風と弾", "2-4": "盾の谷", "2-5": "高低の綱渡り", "2-6": "区域 2 のまとめ", "2-B": "吊り鐘",
	"3-1": "工場の門", "3-2": "棘の歯車", "3-3": "低い天井", "3-4": "硬い列", "3-5": "突進の通路", "3-6": "区域 3 のまとめ", "3-B": "歯車の番人",
	"4-1": "城の外壁", "4-2": "長い吊り橋", "4-3": "弾の城門", "4-4": "高い杭と盾", "4-5": "空の回廊", "4-6": "最後の道", "4-B": "空の城主"}
const AREA_NAMES := ["区域 1  杭の原", "区域 2  風の谷", "区域 3  歯車の工場", "区域 4  空の城"]
const BOSS_NAMES := {"boss_1": "浮き砦", "boss_2": "吊り鐘", "boss_3": "歯車の番人", "boss_4": "空の城主"}
const BOSS_HP := "%s  %s"  # ボスの名前と、体力を BOSS_HP_MARK で並べた物
const BOSS_HP_MARK := "■"

# タイトル・区域選択・結果・一時停止・設定・キーの割り当て(§2・FR-21・FR-22・FR-23)
const SUBTITLE := "杭に刺して振り、速さを保ったまま斬り抜ける"
const START := "はじめる"
const SETTINGS := "設定"
const QUIT := "終わる"
const SAVE_BROKEN := "保存を読めなかったので、新しく始めた(読めなかった物は save.broken.json に残した)"
const MOUSE_HINT := "マウスでもキーボード(矢印・Enter・Esc)でもゲームパッド(十字キー・A・B)でも選べる"
const AREA_TITLE := "区域とコースを選ぶ"
const NOT_PLAYED := "まだ"
const BACK_BUTTON := "もどる"
const NEW_BEST := "一番を更新"
const NEXT := "次のコース"
const RETRY := "もう一度"
const TO_AREA := "区域選択へ"
const PAUSE_TITLE := "一時停止"
const RESUME := "続ける"
const RESTART := "最初からやり直す"
const PAUSE_FOCUS := "窓から離れたので止めた"
const PAUSE_PAD := "ゲームパッドが抜けたので止めた"
const SET_SFX := "音量(効果音と曲)"
const SET_SHAKE := "画面の揺れ"
const SET_FLASH := "白い光"
const SET_CAMERA := "カメラの引き"
const SET_GHOST := "ゴースト(一番速かった自分)"
const SET_CAMERA_NOTE := "カメラの引き: 速い時に画面を引いて先を見せる強さ。0 で引かない(酔いやすい人向け)"
const SET_KEYS := "キーの割り当て"
const SHAKE_NAMES := {"full": "普通", "half": "半分", "0": "なし"}
const ON := "あり"
const OFF := "なし"
const KEYS_TITLE := "キーの割り当て(キーボード)"
const KEYS_GUIDE := "変えたい動作を選んで、新しいキーを押す。Esc でやめる。マウスとゲームパッドの割り当ては変わらない"
const KEYS_WAIT := "キーを押す"
const KEYS_RESET := "初期に戻す"
const ACTION_NAMES := {"move_left": "左へ走る・漕ぐ", "move_right": "右へ走る・漕ぐ", "reel_in": "巻く", "reel_out": "伸ばす",
	"jump": "跳ぶ", "tether": "刺す", "slash": "斬る", "pause": "一時停止"}
const MOUSE_NAMES := {MOUSE_BUTTON_LEFT: "マウス左", MOUSE_BUTTON_RIGHT: "マウス右"}


static func version(v: String) -> String:
	return "版 %s" % v


static func time_text(ticks: int, hz: int) -> String:
	return "%d:%05.2f" % [ticks / (60 * hz), fmod(ticks / float(hz), 60.0)]


static func area_tab(area: int, open: bool, has_courses: bool) -> String:
	if not has_courses:
		return "%s(まだ無い)" % AREA_NAMES[area - 1]
	return AREA_NAMES[area - 1] if open else "%s(ボスを倒すと開く)" % AREA_NAMES[area - 1]


static func course_row(id: String, best: String) -> String:
	return "%s  %s    %s" % [id, COURSE_NAMES.get(id, ""), best]


static func best_text(grade: String, time: String) -> String:
	return "一番 %s  %s" % [grade, time]


static func result_title(id: String) -> String:
	return "%s  %s" % [id, COURSE_NAMES.get(id, "")]


static func result_line(time: String, cuts: int, ground: String) -> String:
	return "時間 %s    斬った %d    地面にいた時間 %s" % [time, cuts, ground]


static func result_prev(best: String) -> String:
	return "これまでの%s" % best


static func area_opened(area: int) -> String:
	return "%s が開いた" % AREA_NAMES[area - 1]


static func percent(v: float) -> String:
	return "%d%%" % roundi(v * 100.0)


static func key_row(action_name: String, key: String) -> String:
	return "%s    %s" % [action_name, key]

# 調整画面(D-9)
const TUNING_TITLE := "調整画面(F1 で閉じる)"
const TUNING_LABELS := {
	"G": "重力",
	"RUN_SPEED": "地面の速さ",
	"RUN_ACCEL": "地面の加速",
	"AIR_ACCEL": "空中の左右",
	"JUMP_SPEED": "跳ぶ強さ",
	"JUMP_CUT": "早く離した時の跳び",
	"PUMP_ACCEL": "漕ぐ加速",
	"REEL_SPEED": "巻く速さ",
	"ROPE_MIN": "糸の下限",
	"TETHER_RANGE": "刺せる距離",
	"AIM_CONE_DEG": "狙いの補助(度)",
	"TIER_SPEED_2": "段 2 の速さ",
	"TIER_SPEED_3": "段 3 の速さ",
	"TIER_DECAY_TICKS": "段が戻る tick",
	"MAX_SPEED": "速さの上限",
	"CAMERA_LOOKAHEAD": "カメラの先読み",
	"CAMERA_ZOOM_MIN": "カメラの引きの下限",
	"CAMERA_ZOOM_STRENGTH": "カメラの引きの強さ",
	"CUT_SPEED_KEEP": "斬った後の速さ",
	"BOUNCE_SPEED_KEEP": "跳ね返された後の速さ",
	"BOUNCE_MIN_SPEED": "跳ね返しの下限の速さ",
	"FLYER_BOOST": "flyer を斬った時の倍率",
	"HITSTOP_CUT": "斬りの止め(tick)",
	"HITSTOP_CUT_T3": "段 3 の斬りの止め(tick)",
	"TELEGRAPH_MIN_TICKS": "予兆の最短(tick)",
	"PLAYER_HP": "体力",
	"HURT_INVULN_TICKS": "当たった後の無敵(tick)",
	"SLASH_REACH": "斬るボタンの届く長さ",
	"SLASH_ACTIVE_TICKS": "斬るボタンの当たり(tick)",
	"SLASH_COOLDOWN_TICKS": "斬るボタンの間(tick)",
	"GRUNT_SPEED": "grunt の歩く速さ",
	"GRUNT_SIGHT": "grunt の見える距離",
	"GRUNT_PATROL": "grunt の動ける幅",
	"GRUNT_PUNCH": "grunt の拳の長さ",
	"GRUNT_TELE": "grunt の予兆(tick)",
	"GRUNT_ATTACK": "grunt の殴る長さ(tick)",
	"GRUNT_REST": "grunt の休み(tick)",
	"FLYER_AMP_X": "flyer の漂う幅(横)",
	"FLYER_AMP_Y": "flyer の漂う幅(縦)",
	"FLYER_PERIOD_X": "flyer の漂う周期(横、tick)",
	"FLYER_PERIOD_Y": "flyer の漂う周期(縦、tick)",
	"GUNNER_RANGE": "gunner の撃つ距離",
	"GUNNER_TELE": "gunner の予兆(tick)",
	"GUNNER_REST": "gunner の休み(tick)",
	"GUNNER_BULLET_SPEED": "弾の速さ",
	"GUNNER_BULLET_R": "弾の大きさ(半径)",
	"GUNNER_BULLET_LIFE": "弾の消えるまで(tick)",
	"BRUTE_SIGHT": "brute の見える距離",
	"BRUTE_TELE": "brute の予兆(tick)",
	"BRUTE_CHARGE_SPEED": "brute の突進の速さ",
	"BRUTE_CHARGE": "brute の突進の長さ(tick)",
	"BRUTE_PATROL": "brute の動ける幅",
	"BRUTE_REST": "brute の休み(tick)",
	"SPIKER_BOB": "spiker の揺れ幅",
	"SPIKER_BOB_PERIOD": "spiker の揺れの周期(tick)",
	"SPIKER_IDLE": "spiker の休み(tick)",
	"SPIKER_TELE": "spiker の予兆(tick)",
	"SPIKER_SPIKE": "spiker の棘の長さ(tick)",
	"SPIKER_SPIKE_R": "spiker の棘の届く半径",
}
const TUNING_RESET := "初期値に戻す"
const TUNING_NAME_HINT := "保存する名前"
const TUNING_SAVE := "保存"
const TUNING_LOAD := "読み込み"
const TUNING_SAVED := "保存した: %s"
const TUNING_LOADED := "読み込んだ: %s"
const TUNING_BAD_NAME := "名前を入れてください"
const TUNING_LOAD_FAILED := "読めなかった: %s"
const TUNING_ROOM := "部屋"
