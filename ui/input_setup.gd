# 入力の動作名(§9.1)を、起動時に InputMap へ登録する。キーボード+マウスとゲームパッドの両方。
# 狙いのマウスの位置は動作にせず、ui が自分からの向きに直す(§9.1)。右スティックは aim_* の動作。
# keymap(保存のキーの割り当て、動作 → physical_keycode)があれば、その動作のキーボードのキーだけ差し替える(マウスとパッドはそのまま)。
# 1〜9・0・-・Tab は開発の部屋選び、F1 は調整画面(どちらもデバッグの exe だけ、判定は course_view)。
extends RefCounted

const B := preload("res://core/balance.gd")

static func setup(keymap: Dictionary = {}) -> void:
	_register()
	for action: String in keymap:
		if not InputMap.has_action(action):
			continue
		for e: InputEvent in InputMap.action_get_events(action):
			if e is InputEventKey:
				InputMap.action_erase_event(action, e)
		InputMap.action_add_event(action, _key(int(keymap[action])))


static func _register() -> void:
	_add("pause", [_key(KEY_ESCAPE), _button(JOY_BUTTON_START)])
	_add("move_left", [_key(KEY_A), _axis(JOY_AXIS_LEFT_X, -1.0)], B.STICK_DEADZONE)
	_add("move_right", [_key(KEY_D), _axis(JOY_AXIS_LEFT_X, 1.0)], B.STICK_DEADZONE)
	_add("reel_in", [_key(KEY_W), _axis(JOY_AXIS_LEFT_Y, -1.0)], B.STICK_DEADZONE)
	_add("reel_out", [_key(KEY_S), _axis(JOY_AXIS_LEFT_Y, 1.0)], B.STICK_DEADZONE)
	_add("aim_left", [_axis(JOY_AXIS_RIGHT_X, -1.0)], B.STICK_DEADZONE)
	_add("aim_right", [_axis(JOY_AXIS_RIGHT_X, 1.0)], B.STICK_DEADZONE)
	_add("aim_up", [_axis(JOY_AXIS_RIGHT_Y, -1.0)], B.STICK_DEADZONE)
	_add("aim_down", [_axis(JOY_AXIS_RIGHT_Y, 1.0)], B.STICK_DEADZONE)
	_add("jump", [_key(KEY_SPACE), _button(JOY_BUTTON_A)])
	_add("tether", [_mouse(MOUSE_BUTTON_LEFT), _axis(JOY_AXIS_TRIGGER_RIGHT, 1.0)], B.TRIGGER_DEADZONE)
	_add("slash", [_mouse(MOUSE_BUTTON_RIGHT), _button(JOY_BUTTON_X)])
	_add("room_next", [_key(KEY_TAB), _button(JOY_BUTTON_BACK)])
	_add("room_restart", [_key(KEY_R), _button(JOY_BUTTON_Y)])
	var keys: Array[Key] = [KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8, KEY_9, KEY_0, KEY_MINUS]
	for n in keys.size():
		_add("room_%d" % (n + 1), [_key(keys[n])])
	_add("tuning_toggle", [_key(KEY_F1)])

static func _add(action: StringName, events: Array, deadzone := 0.5) -> void:
	if InputMap.has_action(action):
		InputMap.erase_action(action)
	InputMap.add_action(action, deadzone)
	for e: InputEvent in events:
		InputMap.action_add_event(action, e)

static func _key(code: int) -> InputEvent:
	var e := InputEventKey.new()
	e.physical_keycode = code
	return e

static func _mouse(button: MouseButton) -> InputEvent:
	var e := InputEventMouseButton.new()
	e.button_index = button
	return e

static func _button(button: JoyButton) -> InputEvent:
	var e := InputEventJoypadButton.new()
	e.button_index = button
	return e

static func _axis(axis: JoyAxis, value: float) -> InputEvent:
	var e := InputEventJoypadMotion.new()
	e.axis = axis
	e.axis_value = value
	return e
