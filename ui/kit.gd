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


static func color(key: String) -> Color:
	return Color(PALETTE[key])
