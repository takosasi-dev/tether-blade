# 区域選択の画面(§2): 上に区域 1〜4 の札、下に選んだ区域のコース(6 とボス 1)と一番の評価・時間。
# 開いていない区域・コースがまだ無い区域は押せない(FR-18)。開いている区域のコースは全部選べる(仕様書にコースの解放の決まりは無い)。
# コースを読めなかった時は、main が理由を error に入れてこの画面へ戻す。Esc・B・もどるでタイトルへ。写し元: parry-storm の ui/area_select.gd(コミット c62babb)。
extends Control

const B := preload("res://core/balance.gd")
const S := preload("res://core/strings.gd")
const Kit := preload("res://ui/kit.gd")
const Store := preload("res://core/course_store.gd")

signal chose(what: String, arg: Variant)

var save: RefCounted  # save/save_store.gd
var area := 1
var error := ""
var course_buttons: Array = []  # 選べるコースのボタン(上から 1-1…ボス)
var area_buttons: Array = []


func _ready() -> void:
	Kit.fill(self)
	_build()


func _build() -> void:
	for c: Node in get_children():
		if not c is ColorRect:
			c.queue_free()
	course_buttons = []
	area_buttons = []
	Kit.label(self, S.AREA_TITLE, Vector2(0, 30), 36)
	var tabs := HBoxContainer.new()
	tabs.position = Vector2(60, 100)
	tabs.add_theme_constant_override("separation", 12)
	add_child(tabs)
	for a in range(1, B.AREAS + 1):
		var open: bool = a <= save.areas_open()
		var has := Store.has_course(a, 1)
		var b := Kit.button(tabs, S.area_tab(a, open, has), _pick_area.bind(a))
		b.disabled = not open or not has
		b.add_theme_font_size_override("font_size", 20)
		area_buttons.append(b)
	var box := Kit.menu(self, Vector2(240, 170), 800)
	box.add_theme_constant_override("separation", 8)
	if Store.has_course(area, 1):
		for n in range(1, Store.AREA_COURSES[area - 1].size() + 1):
			var id := "%d-%s" % [area, str(n) if n <= Store.COURSES_PER_AREA else "B"]
			var best: Variant = save.best(id)
			var best_text := S.NOT_PLAYED if best == null else S.best_text(best["grade"], S.time_text(int(best["best_ticks"]), B.TICK_HZ))
			var b := Kit.button(box, S.course_row(id, best_text), func() -> void: chose.emit("play", [area, n]))
			b.alignment = HORIZONTAL_ALIGNMENT_LEFT
			course_buttons.append(b)
	Kit.button(box, S.BACK_BUTTON, func() -> void: chose.emit("back", null))
	if error != "":
		Kit.label(self, error, Vector2(0, 660), 18, Kit.C_BAD)
	focus_first()


func _pick_area(a: int) -> void:
	area = a
	error = ""
	_build()


func focus_first() -> void:
	if not course_buttons.is_empty():
		(course_buttons[0] as Button).grab_focus()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		chose.emit("back", null)
