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


static func color(key: String) -> Color:
	return Color(PALETTE[key])
