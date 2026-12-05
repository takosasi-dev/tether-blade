# 入力の動作名(§9.1)を、起動時に InputMap へ登録する。キーボード+マウスとゲームパッドの両方。
# 狙いのマウスの位置は動作にせず、ui が自分からの向きに直す(§9.1)。右スティックは aim_* の動作。
# 斬る(slash)・一時停止(pause)は Phase 2 以降なので、まだ登録しない。
extends RefCounted

const B := preload("res://core/balance.gd")

static func setup() -> void:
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
	_add("room_next", [_key(KEY_TAB), _button(JOY_BUTTON_BACK)])
	_add("room_restart", [_key(KEY_R), _button(JOY_BUTTON_Y)])
	for n in 5:
		_add("room_%d" % (n + 1), [_key(KEY_1 + n)])
	_add("tuning_toggle", [_key(KEY_F1)])

static func _add(action: StringName, events: Array, deadzone := 0.5) -> void:
	if InputMap.has_action(action):
		InputMap.erase_action(action)
	InputMap.add_action(action, deadzone)
	for e: InputEvent in events:
		InputMap.action_add_event(action, e)

static func _key(code: Key) -> InputEvent:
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
