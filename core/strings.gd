# 文言。画面に出す文字はここだけに置く(INV-7)。
# 写し元: knock-chain の core/strings.gd(コミット 242bcba)。Phase 1 の動きの部屋と調整画面の文言を足した。
extends RefCounted

const TITLE := "TetherBlade"
const SHEET_MISSING := "assets/sprites/player.json を読めない"
const ROOM_MISSING := "動きの部屋を読めない: %s"

const ROOM_NAMES := ["杭 1 本(振って離すだけ)", "等間隔の杭 5 本", "高さの違う杭 5 本", "間の遠い低い杭 3 本(巻かないと届かない)", "穴の上の杭 3 本",
	"敵 grunt(歩いて殴る・硬さ 1)", "敵 flyer(漂う・硬さ 1)", "敵 guard(盾・硬さ 2)", "敵 gunner(弾を撃つ・硬さ 1)",
	"敵 brute(突進・硬さ 3)", "敵 spiker(杭のそばの棘・硬さ 2)"]
const HUD := "部屋 %d: %s    体力 %d    速さ %d px/秒    段 %d    斬った %d    空中 %.1f 秒    糸 %s"
const HUD_NO_ROPE := "-"
const HELP := "A/D 走る・漕ぐ    Space 跳ぶ    マウス左 刺す(押している間)    マウス右 斬る    W/S 巻く・伸ばす    1〜9・0・- / Tab 部屋    R やり直す"
const CLEAR := "ゴール  評価 %s    時間 %.2f 秒    斬った %d    地面 %.2f 秒    (R でやり直す)"
const HELP_TUNING := "    F1 調整画面"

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
