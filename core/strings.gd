# 文言。画面に出す文字はここだけに置く(INV-7)。
# 写し元: knock-chain の core/strings.gd(コミット 242bcba)。Phase 1 の動きの部屋と調整画面の文言を足した。
extends RefCounted

const TITLE := "TetherBlade"
const SHEET_MISSING := "assets/sprites/player.json を読めない"
const ROOM_MISSING := "動きの部屋を読めない: %s"

const ROOM_NAMES := ["杭 1 本(振って離すだけ)", "等間隔の杭 5 本", "高さの違う杭 5 本", "間の遠い杭 3 本(1000 px おき)", "穴の上の杭 3 本"]
const HUD := "部屋 %d: %s    速さ %d px/秒    段 %d    空中 %.1f 秒    糸 %s"
const HUD_NO_ROPE := "-"
const HELP := "A/D 走る・漕ぐ    Space 跳ぶ    マウス左 刺す(押している間)    W/S 巻く・伸ばす    1〜5・Tab 部屋    R やり直す"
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
