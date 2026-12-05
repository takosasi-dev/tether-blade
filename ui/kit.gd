# 画面の色の表。art_src/palette.py の PALETTE と同じ値を持つ(共通 §5.2。tests/test_art.gd が食い違いを見る)。
# 写し元: knock-chain の ui/kit.gd(コミット 242bcba)。色はこのゲームの物。
extends RefCounted

const PALETTE := {
	"skin": "#F2C29B",
	"hair": "#2B2238",
	"coat": "#1F9E98",
	"scarf": "#E8433A",
	"pants": "#2A3550",
	"gear": "#B8C0CC",
	"sheath": "#3A2E2A",
	"hilt": "#D9A441",
	"shoe": "#262230",
	"line": "#1A1420",
	"eye": "#1A1420",
}


# 画面だけの色(Blender の絵には使わないので palette.py には持たない)
const TIER_COLORS := ["#9FB7C9", "#3FD8F0", "#FFC23D"]  # 速さの段 1・2・3 の尾(FR-8)
const SOLID := "#3A3346"
const SOLID_TOP := "#5C5170"
const GRID := "#FFFFFF0C"  # 速さが見えるように、部屋の奥に薄い格子
const ANCHOR := "#E8E0F0"
const ANCHOR_RING := "#FFC23D"
const ROPE := "#F4F0FA"
const WHIFF := "#FF8A7A"
const HUD := "#F4F0FA"
# Phase 2: 敵(形だけ。絵は Phase 5)・攻撃・弾・穴・チェックポイント・ゴール・斬り
const ENEMY := {"grunt": "#C9824A", "flyer": "#8FD16A", "guard": "#7A8CC4", "gunner": "#C46AB6", "brute": "#B5483C",
	"spiker": "#D8C24A"}
const ENEMY_LINE := "#1A1420"
const HARD_MARK := "#F4F0FA"  # 硬さの印(点の数)
const TELEGRAPH := "#FFE27A"  # 予兆
const ATTACK := "#FF4A3D"  # 攻撃の当たり
const BULLET := "#FF8A3D"
const SHIELD := "#C9D3F0"
const PIT := "#120E18"
const CHECKPOINT := "#6C6280"
const CHECKPOINT_ON := "#3FD8F0"
const GOAL := "#FFC23D"
const SLASH := "#F4F0FA"
const CUT_LINE := "#FFFFFF"
const FLASH := "#FFFFFF"
const CLEAR_BG := "#000000A0"


static func color(key: String) -> Color:
	return Color(PALETTE[key])
