# 調整画面(D-9・FR-19): balance の TUNING を、つまみと数値の欄で遊びながら変える。名前を付けて user://tuning/ に保存・読み込み。
# つまみとボタンはフォーカスを持たない(Space・WASD を食わない)。数値の欄と名前の欄に打っている間は、main が自分の動きを止める。
# 開けるのはデバッグの exe だけ(INV-5。判定は main)。保存の json は balance と同じ名前をキーにする(書き戻しをそのまま写せる)。
extends PanelContainer

signal values_changed(values: Dictionary)
signal room_pressed(n: int)

const B := preload("res://core/balance.gd")
const S := preload("res://core/strings.gd")
const DIR := "user://tuning"
const WIDTH := 480.0

var values: Dictionary = B.TUNING.duplicate()
var sliders := {}  # 名前 → HSlider
var spins := {}  # 名前 → SpinBox
var _name_edit: LineEdit
var _saved: OptionButton
var _status: Label


func _ready() -> void:
	set_anchors_preset(Control.PRESET_RIGHT_WIDE)
	offset_left = -WIDTH
	var box := VBoxContainer.new()
	add_child(box)
	box.add_child(_label(S.TUNING_TITLE))
	var rooms := HBoxContainer.new()
	box.add_child(rooms)
	rooms.add_child(_label(S.TUNING_ROOM))
	for n in S.ROOM_NAMES.size():
		rooms.add_child(_button(str(n + 1), room_pressed.emit.bind(n + 1)))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(grid)
	for key: String in B.TUNING:
		var r: Array = B.TUNING_RANGE[key]
		var label := _label(S.TUNING_LABELS[key])
		label.tooltip_text = key
		label.mouse_filter = Control.MOUSE_FILTER_PASS
		grid.add_child(label)
		var slider := HSlider.new()
		var spin := SpinBox.new()
		for range_node: Range in [slider, spin]:
			range_node.min_value = r[0]
			range_node.max_value = r[1]
			range_node.step = r[2]
			range_node.value = values[key]
		slider.custom_minimum_size = Vector2(170, 0)
		slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		slider.focus_mode = Control.FOCUS_NONE
		spin.custom_minimum_size = Vector2(100, 0)
		slider.value_changed.connect(func(v: float) -> void:
			spin.set_value_no_signal(v)
			_set_value(key, v))
		spin.value_changed.connect(func(v: float) -> void:
			slider.set_value_no_signal(v)
			spin.get_line_edit().release_focus()  # 値が決まったら打つのをやめる(A/D・Space を自分の動きへ戻す)
			_set_value(key, v))
		grid.add_child(slider)
		grid.add_child(spin)
		sliders[key] = slider
		spins[key] = spin
	box.add_child(_button(S.TUNING_RESET, func() -> void: set_all(B.TUNING)))
	var save_row := HBoxContainer.new()
	box.add_child(save_row)
	_name_edit = LineEdit.new()
	_name_edit.placeholder_text = S.TUNING_NAME_HINT
	_name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name_edit.text_submitted.connect(func(t: String) -> void: save(t))
	save_row.add_child(_name_edit)
	save_row.add_child(_button(S.TUNING_SAVE, func() -> void: save(_name_edit.text)))
	var load_row := HBoxContainer.new()
	box.add_child(load_row)
	_saved = OptionButton.new()
	_saved.focus_mode = Control.FOCUS_NONE
	_saved.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	load_row.add_child(_saved)
	load_row.add_child(_button(S.TUNING_LOAD, func() -> void:
		if _saved.selected >= 0:
			load_named(_saved.get_item_text(_saved.selected))))
	_status = _label("")
	_status.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	_status.custom_minimum_size = Vector2(WIDTH - 20, 0)
	box.add_child(_status)
	_refresh_saved()


## 値の組をまとめて入れる(知らない名前は無視)。つまみも動かし、values_changed を 1 回出す。
func set_all(new_values: Dictionary) -> void:
	for key: String in new_values:
		if values.has(key):
			values[key] = float(new_values[key])
			if sliders.has(key):
				sliders[key].set_value_no_signal(values[key])
				spins[key].set_value_no_signal(values[key])
	values_changed.emit(values.duplicate())


## user://tuning/<名前>.json に保存して、保存した先のパスを返す(名前が空なら "")。
func save(save_name: String) -> String:
	_name_edit.release_focus()
	var clean := save_name.strip_edges().validate_filename()
	if clean.is_empty():
		_status.text = S.TUNING_BAD_NAME
		return ""
	DirAccess.make_dir_recursive_absolute(DIR)
	var path := DIR.path_join(clean + ".json")
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		_status.text = S.TUNING_LOAD_FAILED % path
		return ""
	f.store_string(JSON.stringify({"version": 1, "name": clean, "values": values}, "\t", false) + "\n")
	f.close()
	_status.text = S.TUNING_SAVED % ProjectSettings.globalize_path(path)
	_refresh_saved()
	return path


func load_named(save_name: String) -> bool:
	var path := DIR.path_join(save_name + ".json")
	var doc: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(doc) != TYPE_DICTIONARY or typeof(doc.get("values")) != TYPE_DICTIONARY:
		_status.text = S.TUNING_LOAD_FAILED % path
		return false
	set_all(doc["values"])
	_status.text = S.TUNING_LOADED % ProjectSettings.globalize_path(path)
	return true


func saved_names() -> Array:
	var names: Array = []
	if not DirAccess.dir_exists_absolute(DIR):
		return names
	for f: String in DirAccess.get_files_at(DIR):
		if f.ends_with(".json"):
			names.append(f.get_basename())
	names.sort()
	return names


func _set_value(key: String, v: float) -> void:
	values[key] = v
	values_changed.emit(values.duplicate())


func _refresh_saved() -> void:
	_saved.clear()
	for n: String in saved_names():
		_saved.add_item(n)


func _label(text: String) -> Label:
	var l := Label.new()
	l.text = text
	return l


func _button(text: String, on_press: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(on_press)
	return b
