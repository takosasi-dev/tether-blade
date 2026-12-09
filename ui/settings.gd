# 設定の画面(FR-22・FR-23・FR-27): 音量・画面の揺れ(普通・半分・なし)・白い光・ゴースト・カメラの引きの強さ(0〜1)、キーの割り当てへ。
# 変えたらすぐ保存し、changed で main に知らせてすぐ効かせる。音量と引きはつまみ(マウスで引く・選んで左右)、揺れは押すたびに替わる札、光は入り切り。
# Esc・B・もどるで閉じる。写し元: parry-storm の ui/settings.gd(コミット c62babb)。判定のずれとタイミング合わせを外し、カメラの引きを足した。
extends Control

const B := preload("res://core/balance.gd")
const S := preload("res://core/strings.gd")
const Kit := preload("res://ui/kit.gd")

signal chose(what: String, arg: Variant)
signal changed

var save: RefCounted  # save/save_store.gd
var sfx: HSlider
var shake: Button
var flash: CheckButton
var camera: HSlider
var ghost: CheckButton
var _sfx_label: Label
var _camera_label: Label


func _ready() -> void:
	Kit.fill(self)
	Kit.label(self, S.SETTINGS, Vector2(0, 40), 40)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.position = Vector2(200, 130)
	grid.add_theme_constant_override("h_separation", 32)
	grid.add_theme_constant_override("v_separation", 18)
	add_child(grid)
	var st: Dictionary = save.settings()
	sfx = _slider(grid, S.SET_SFX, B.SFX_STEP, float(st["sfx"]))
	_sfx_label = _value_label(grid)
	sfx.value_changed.connect(func(v: float) -> void: _put("sfx", snappedf(v, B.SFX_STEP)))
	_name(grid, S.SET_SHAKE)
	shake = Kit.button(grid, "", _next_shake)
	shake.custom_minimum_size = Vector2(240, 0)
	grid.add_child(Control.new())
	_name(grid, S.SET_FLASH)
	flash = CheckButton.new()
	flash.focus_mode = Control.FOCUS_ALL
	flash.button_pressed = bool(st["flash"])
	flash.toggled.connect(func(on: bool) -> void: _put("flash", on))
	grid.add_child(flash)
	grid.add_child(Control.new())
	_name(grid, S.SET_GHOST)
	ghost = CheckButton.new()
	ghost.focus_mode = Control.FOCUS_ALL
	ghost.button_pressed = bool(st["ghost"])
	ghost.toggled.connect(func(on: bool) -> void: _put("ghost", on))
	grid.add_child(ghost)
	grid.add_child(Control.new())
	camera = _slider(grid, S.SET_CAMERA, B.CAMERA_STEP, float(st["camera"]))
	_camera_label = _value_label(grid)
	camera.value_changed.connect(func(v: float) -> void: _put("camera", snappedf(v, B.CAMERA_STEP)))
	Kit.label(self, S.SET_CAMERA_NOTE, Vector2(0, 450), 18, Kit.C_DIM)
	var box := Kit.menu(self, Vector2(440, 500), 400)
	Kit.button(box, S.SET_KEYS, func() -> void: chose.emit("keys", null))
	Kit.button(box, S.BACK_BUTTON, func() -> void: chose.emit("back", null))
	_refresh_labels()
	focus_first()


func _put(key: String, value: Variant) -> bool:
	save.set_setting(key, value)
	_refresh_labels()
	changed.emit()
	return true


func _name(grid: GridContainer, text: String) -> void:
	var l := Label.new()
	l.text = text
	grid.add_child(l)


func _slider(grid: GridContainer, text: String, step: float, value: float) -> HSlider:
	_name(grid, text)
	var s := HSlider.new()
	s.min_value = 0.0
	s.max_value = 1.0
	s.step = step
	s.value = value
	s.custom_minimum_size = Vector2(360, 32)
	s.focus_mode = Control.FOCUS_ALL
	grid.add_child(s)
	return s


func _value_label(grid: GridContainer) -> Label:
	var l := Label.new()
	l.custom_minimum_size = Vector2(240, 0)
	grid.add_child(l)
	return l


func _next_shake() -> void:
	var now: String = save.settings()["shake"]
	_put("shake", B.SHAKE_ORDER[(B.SHAKE_ORDER.find(now) + 1) % B.SHAKE_ORDER.size()])


func _refresh_labels() -> void:
	var st: Dictionary = save.settings()
	_sfx_label.text = S.percent(float(st["sfx"]))
	shake.text = S.SHAKE_NAMES[st["shake"]]
	flash.text = S.ON if st["flash"] else S.OFF
	ghost.text = S.ON if st["ghost"] else S.OFF
	_camera_label.text = S.percent(float(st["camera"]))


func focus_first() -> void:
	sfx.grab_focus()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		chose.emit("back", null)
