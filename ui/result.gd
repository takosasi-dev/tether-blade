# 結果の画面(§2・FR-17・D-12): 評価(S・A・B)・時間・斬った数・地面にいた時間、これまでの一番か「一番を更新」、ボスを倒して開いた区域。
# 次のコース・もう一度・区域選択へ。保存は main が済ませてから、その戻り(rec)を渡す。写し元: parry-storm の ui/result.gd(コミット c62babb)。
extends Control

const B := preload("res://core/balance.gd")
const S := preload("res://core/strings.gd")
const Kit := preload("res://ui/kit.gd")
const Store := preload("res://core/course_store.gd")

signal chose(what: String, arg: Variant)

## {id, area, number, grade, ticks, cuts, ground_ticks, rec: {prev, new_best, opened_area}}
var info: Dictionary = {}
var first: Button


func _ready() -> void:
	Kit.fill(self)
	Kit.label(self, S.result_title(info["id"]), Vector2(0, 70), 36)
	Kit.label(self, info["grade"], Vector2(0, 130), 120, Kit.C_WARN)
	var time := S.time_text(int(info["ticks"]), B.TICK_HZ)
	Kit.label(self, S.result_line(time, int(info["cuts"]), S.time_text(int(info["ground_ticks"]), B.TICK_HZ)), Vector2(0, 310), 26)
	var rec: Dictionary = info["rec"]
	var prev: Variant = rec["prev"]
	if rec["new_best"]:
		Kit.label(self, S.NEW_BEST, Vector2(0, 360), 24, Kit.C_ACCENT)
	elif prev is Dictionary:
		Kit.label(self, S.result_prev(S.best_text(prev["grade"], S.time_text(int(prev["best_ticks"]), B.TICK_HZ))), Vector2(0, 360), 22, Kit.C_DIM)
	if int(rec["opened_area"]) > 0:
		Kit.label(self, S.area_opened(rec["opened_area"]), Vector2(0, 400), 26, Kit.C_WARN)
	var box := Kit.menu(self, Vector2(490, 460), 300)
	var n := int(info["number"])
	if Store.has_course(info["area"], n + 1):
		first = Kit.button(box, S.NEXT, func() -> void: chose.emit("play", [info["area"], n + 1]))
	var retry := Kit.button(box, S.RETRY, func() -> void: chose.emit("play", [info["area"], n]))
	Kit.button(box, S.TO_AREA, func() -> void: chose.emit("area", info["area"]))
	if first == null:
		first = retry
	focus_first()


func focus_first() -> void:
	first.grab_focus()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		chose.emit("area", info["area"])
