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


# ---------- メニューの画面(Phase 3)。写し元: parry-storm の ui/kit.gd(コミット c62babb) ----------

const BOSS_BODY := "#6C5A86"
const BOSS_LINE := "#1A1420"
const CORE_OPEN := "#FF5AA8"
const CORE_SHUT := "#4A3A58"
const C_TEXT := Color("F4F0FA")
const C_DIM := Color("9A90AC")
const C_WARN := Color("FFC23D")
const C_ACCENT := Color("3FD8F0")
const C_BAD := Color("FF6A5A")
const C_BG := Color("1B1820")
const FONT := "res://assets/fonts/NotoSansJP-Subset.ttf"  # 同梱の字体(tools/subset_font.py で strings.gd の字に絞る)
static var _font: Font = null
static var _theme: Theme = null


## 画面の字体。project.godot の gui/theme/custom_font と同じ物(_draw で字を描く時に使う)。
static func font() -> Font:
	if _font == null:
		_font = load(FONT) if ResourceLoader.exists(FONT) else ThemeDB.fallback_font
	return _font


## 画面(メニュー)の Theme: 同梱の字体と、読める大きさの既定の字の大きさ。
static func theme() -> Theme:
	if _theme == null:
		_theme = Theme.new()
		_theme.default_font = font()
		_theme.default_font_size = 26
	return _theme


## メニューの画面の土台: 1280×720 を覆う Control に Theme を付ける。bg が透明でなければ塗る。
static func fill(c: Control, bg: Color = C_BG) -> void:
	c.position = Vector2.ZERO
	c.size = Vector2(1280, 720)
	c.theme = theme()
	if bg.a > 0.0:
		var r := ColorRect.new()
		r.color = bg
		r.size = c.size
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		c.add_child(r)


## 縦に並べるボタンの箱。pos は左上、width は幅。
static func menu(parent: Node, pos: Vector2, width: float) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.position = pos
	box.size = Vector2(width, 0)
	box.add_theme_constant_override("separation", 12)
	parent.add_child(box)
	return box


## ボタン。マウスで押しても、フォーカスして Enter・A で押しても on_press が呼ばれる。マウスを載せた物を選ぶ(選んでいる物が 1 つ)。
static func button(parent: Node, text: String, on_press: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_ALL
	b.pressed.connect(on_press)
	b.mouse_entered.connect(b.grab_focus)
	parent.add_child(b)
	return b


## ゲームパッドでメニューを押せるようにする: ui_accept に A、ui_cancel に B を足す(Godot 4.7 の既定には無い)。何度呼んでも 1 つずつ。
static func add_pad_menu_keys() -> void:
	for pair: Array in [["ui_accept", JOY_BUTTON_A], ["ui_cancel", JOY_BUTTON_B]]:
		var has := InputMap.action_get_events(pair[0]).any(func(e: InputEvent) -> bool: return e is InputEventJoypadButton and e.button_index == pair[1])
		if not has:
			var e := InputEventJoypadButton.new()
			e.button_index = pair[1]
			InputMap.action_add_event(pair[0], e)


## 動作の今のキーボードのキーの名前。キーが無ければマウスのボタンの名前(mouse_names)、それも無ければ "-"。
static func key_name(action: String, mouse_names: Dictionary) -> String:
	var mouse := ""
	for e: InputEvent in InputMap.action_get_events(action):
		if e is InputEventKey:
			return OS.get_keycode_string((e as InputEventKey).physical_keycode)
		if e is InputEventMouseButton and mouse == "":
			mouse = mouse_names.get((e as InputEventMouseButton).button_index, "-")
	return mouse if mouse != "" else "-"


## 横幅 1280 の中で揃える文字。align は HORIZONTAL_ALIGNMENT_*。
static func label(parent: Node, text: String, pos: Vector2, font_size: int, col: Color = C_TEXT,
		align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_CENTER, width: float = 1280.0) -> Label:
	var l := Label.new()
	l.text = text
	l.position = pos
	l.size = Vector2(width, font_size * 1.5)
	l.horizontal_alignment = align
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", col)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l
