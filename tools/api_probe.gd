# このプロジェクトで使う Godot の API 名が、この版の ClassDB に実在するかを確かめて印字する(仕様書 §0「推測で書かない」)。
# 実行: python tools/gd.py run res://tools/api_probe.gd   全部あれば API_OK、無ければ MISSING の行と終了コード 1。
# 写し元: knock-chain の tools/api_probe.gd(コミット 242bcba)。調べる名前はこのゲームの Phase 0〜3 で使う物。
# クラスでない物(String・Vector2 の関数、全体の定数)は _builtins() の中で実際に呼ぶ(無ければこの台本が読めず API_OK が出ない)。
extends SceneTree

const METHODS := {
	"SpriteFrames": ["add_animation", "remove_animation", "has_animation", "set_animation_speed", "set_animation_loop",
		"get_animation_loop", "add_frame", "get_frame_count"],
	"AnimatedSprite2D": ["play", "stop", "is_playing"],
	"FileAccess": ["get_file_as_string", "open", "store_string", "close", "file_exists", "store_buffer", "get_file_as_bytes"],
	"StreamPeerBuffer": ["seek", "get_available_bytes"],
	"StreamPeer": ["put_u8", "get_u8", "put_float", "get_float", "put_u32", "get_u32", "get_32", "put_data", "put_utf8_string", "get_utf8_string"],
	"JSON": ["parse_string", "stringify"],
	"RegEx": ["create_from_string", "search_all"],
	"SceneTree": ["create_timer", "quit"],
	"CanvasItem": ["draw_line", "draw_rect", "draw_circle", "draw_arc", "draw_colored_polygon", "queue_redraw", "draw_polyline", "draw_set_transform",
		"get_global_mouse_position", "get_viewport_rect"],
	"Control": ["set_anchors_preset", "get_global_rect", "grab_focus", "release_focus", "has_focus", "add_theme_font_size_override", "add_theme_color_override"],
	"InputEvent": ["is_action_pressed"],
	"Camera2D": ["make_current"],
	"Line2D": ["add_point", "remove_point", "get_point_count", "clear_points"],
	"Range": ["set_value_no_signal"],
	"SpinBox": ["get_line_edit"],
	"OptionButton": ["add_item", "get_item_text", "clear"],
	"ResourceLoader": ["exists"],
	"AudioStreamPlayer": ["play", "is_playing"],
	"AudioStreamWAV": ["get_length"],
	"Engine": ["get_process_frames", "get_main_loop"],
	"Time": ["get_ticks_usec", "get_ticks_msec"],
	"PackedScene": ["instantiate"],
	"Viewport": ["gui_get_focus_owner", "gui_release_focus", "get_mouse_position", "push_input", "gui_get_hovered_control", "set_input_as_handled", "get_visible_rect"],
	"AudioServer": ["set_bus_mute", "set_bus_volume_db", "get_bus_volume_db"],
	"InputMap": ["add_action", "erase_action", "has_action", "action_add_event", "action_erase_event", "action_get_events"],
	"Input": ["is_action_pressed", "is_action_just_pressed", "get_axis", "get_vector", "parse_input_event", "action_press", "action_release"],
	"Node": ["queue_free", "add_child", "get_viewport", "get_window"],
	"Theme": ["set_default_font", "set_default_font_size"],
	"ThemeDB": ["get_fallback_font"],
	"FontFile": ["has_char"],
	"DirAccess": ["make_dir_recursive_absolute", "dir_exists_absolute", "get_files_at", "remove_absolute", "copy_absolute"],
	"OS": ["get_cmdline_user_args", "get_cmdline_args", "is_debug_build", "get_keycode_string"],
	"Node2D": ["set_process_mode"],
	"ProjectSettings": ["globalize_path", "get_setting"],
}
const PROPS := {
	"AnimatedSprite2D": ["sprite_frames", "centered", "offset", "flip_h", "frame", "animation"],
	"AtlasTexture": ["atlas", "region"],
	"Label": ["text", "horizontal_alignment", "autowrap_mode"],
	"Camera2D": ["zoom", "offset", "limit_left", "limit_top", "limit_right", "limit_bottom"],
	"Line2D": ["width", "default_color", "joint_mode", "begin_cap_mode", "end_cap_mode"],
	"Range": ["min_value", "max_value", "step", "value"],
	"Control": ["focus_mode", "custom_minimum_size", "size_flags_horizontal", "size_flags_vertical", "tooltip_text",
		"mouse_filter", "offset_left", "size"],
	"ScrollContainer": ["horizontal_scroll_mode"],
	"GridContainer": ["columns"],
	"LineEdit": ["placeholder_text", "text"],
	"OptionButton": ["selected"],
	"Button": ["text", "alignment", "disabled"],
	"BaseButton": ["button_pressed"],
	"Node": ["process_mode"],
	"Theme": ["default_font", "default_font_size"],
	"ColorRect": ["color"],
	"InputEventMouse": ["position", "global_position"],
	"InputEventAction": ["action", "pressed"],
	"BoxContainer": ["alignment"],
	"AudioStreamPlayer": ["stream", "pitch_scale", "volume_db"],
	"AudioStreamWAV": ["loop_mode", "loop_begin", "loop_end", "mix_rate"],
	"StreamPeerBuffer": ["data_array"],
	"InputEventKey": ["physical_keycode"],
	"InputEventMouseButton": ["button_index", "pressed"],
	"InputEventMouseMotion": ["relative"],
	"InputEventJoypadButton": ["button_index"],
	"InputEventJoypadMotion": ["axis", "axis_value"],
	"CanvasItem": ["visible", "modulate"],
	"Node2D": ["rotation", "position"],
}
const SIGNALS := {
	"AnimatedSprite2D": ["frame_changed"],
	"Range": ["value_changed"],
	"LineEdit": ["text_submitted"],
	"BaseButton": ["pressed", "toggled"],
	"Control": ["mouse_entered"],
	"Input": ["joy_connection_changed"],
}


func _builtins() -> void:
	var _s := "a:b".validate_filename() + " x ".strip_edges() + "a".path_join("b") + "a.json".get_basename()
	var _v := Vector2.ONE.limit_length(1.0).angle_to(Vector2.UP) + Vector2.RIGHT.cross(Vector2.UP) + Vector2.ONE.angle()
	var _f := move_toward(0.0, 1.0, 0.5) + clampf(1.0, 0.0, 1.0) + lerpf(0.0, 1.0, 0.5) + linear_to_db(0.5) + signf(-1.0)
	var _k := [KEY_A, KEY_D, KEY_W, KEY_S, KEY_SPACE, KEY_TAB, KEY_R, KEY_1, KEY_F1, MOUSE_BUTTON_LEFT, JOY_BUTTON_A,
		JOY_BUTTON_Y, JOY_BUTTON_BACK, JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y, JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y,
		JOY_AXIS_TRIGGER_RIGHT, Control.PRESET_RIGHT_WIDE, Control.FOCUS_NONE, Control.SIZE_EXPAND_FILL,
		ScrollContainer.SCROLL_MODE_DISABLED, TextServer.AUTOWRAP_ARBITRARY, Line2D.LINE_JOINT_ROUND, Line2D.LINE_CAP_ROUND]
	var _r := Rect2(0, 0, 1, 1).intersects(Rect2()) or Rect2().has_point(Vector2.ZERO)
	var _p2 := [KEY_0, KEY_6, KEY_9, KEY_MINUS, MOUSE_BUTTON_RIGHT, JOY_BUTTON_X, HORIZONTAL_ALIGNMENT_CENTER]
	var _c := Rect2().get_center() + Rect2().end + Vector2.ONE.round() + Vector2.ONE.rotated(0.1)
	var _a := [1, 2].slice(1).size() + [1].count(1) + int(sin(0.0)) + int(TAU) + maxi(0, 1) + mini(0, 1)
	var _col := Color("#FFFFFF").lerp(Color(), 0.5)
	var _p3 := [KEY_ESCAPE, KEY_NONE, KEY_K, JOY_BUTTON_START, JOY_BUTTON_B, JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_DPAD_LEFT,
		Node.PROCESS_MODE_DISABLED, Node.PROCESS_MODE_INHERIT, Node.NOTIFICATION_APPLICATION_FOCUS_OUT, Control.MOUSE_FILTER_IGNORE,
		Control.FOCUS_ALL, HORIZONTAL_ALIGNMENT_LEFT]
	var _s3 := "ab".repeat(2) + str(snappedf(0.15, 0.1)) + str(roundi(0.5)) + str(fmod(1.0, 0.5)) + str(deg_to_rad(1.0))
	var _j := JSON.new().parse("{}")
	var _g := "a".md5_text() + "a".to_ascii_buffer().get_string_from_ascii() + str("a".to_utf8_buffer().size()) + str(PackedFloat32Array([1.0])[0])
	var _d := rad_to_deg(1.0) + float(is_equal_approx(1.0, 1.0))
	var _w := [AudioStreamWAV.LOOP_FORWARD, AudioStreamWAV.LOOP_DISABLED]
	var _b := PackedByteArray([1, 2]).decode_s16(0) + PackedByteArray([1, 2, 3, 4]).decode_u32(0)


func _initialize() -> void:
	var missing := 0
	for cls: String in METHODS:
		for m: String in METHODS[cls]:
			if not ClassDB.class_has_method(cls, m):
				print("MISSING method %s.%s" % [cls, m])
				missing += 1
	for cls: String in PROPS:
		var names := ClassDB.class_get_property_list(cls).map(func(p: Dictionary) -> String: return p["name"])
		for p: String in PROPS[cls]:
			if not p in names:
				print("MISSING property %s.%s" % [cls, p])
				missing += 1
	for cls: String in SIGNALS:
		for s: String in SIGNALS[cls]:
			if not ClassDB.class_has_signal(cls, s):
				print("MISSING signal %s.%s" % [cls, s])
				missing += 1
	print("Godot %s" % Engine.get_version_info()["string"])
	if missing == 0:
		print("API_OK")
	quit(1 if missing else 0)
