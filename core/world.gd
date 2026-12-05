# 1 コース(Phase 1 は動きの部屋)の全状態と step()(§9.2)。動きは mover.gd に任せ、ここは tick・出来事・落ちた時の戻しを持つ。
# 口: World.new(course, seed)・step(input)・snapshot()・events()(前に呼んでからの出来事を出して空にする)・state()・set_tuning(dict)。
# Phase 1 には当たる物が無いので、ヒットストップは hitstop_left を 0 で出すだけ。体力(hp)も出さない(斬り・被弾は Phase 2)。
extends RefCounted

const B := preload("res://core/balance.gd")
const Rng := preload("res://core/rng.gd")
const Mover := preload("res://core/mover.gd")

var course: Dictionary
var tuning: Dictionary = B.TUNING.duplicate()
var mover: Mover = Mover.new()
var tick := 0
var _rng: Rng  # Phase 1 では使わない(敵が来る Phase 2 から)。種は §9.2 の口のとおり受ける
var _events: Array = []


## course は course_store.to_course の形。
func _init(course_data: Dictionary, seed_value: int) -> void:
	course = course_data
	_rng = Rng.new(seed_value)
	mover.reset_at(course["start"])


## 調整画面から(D-9)。知らない名前は無視する。
func set_tuning(values: Dictionary) -> void:
	for key: String in values:
		if tuning.has(key):
			tuning[key] = float(values[key])


func step(input: Dictionary) -> void:
	tick += 1
	mover.step(input, tuning, course["anchors"], course["solids"], _events)
	if mover.box().position.y > course["height"] + B.FALL_MARGIN:
		_events.append({"type": "fall"})
		mover.reset_at(course["start"])


func events() -> Array:
	var out := _events
	_events = []
	return out


func state() -> String:
	return "play"


func snapshot() -> Dictionary:
	var m := mover
	return {
		"player": {"pos": m.pos, "vel": m.vel, "facing": m.facing, "anim": m.anim(), "tier": m.tier,
			"grounded": m.grounded, "air_ticks": m.air_ticks},
		"rope": {"attached": m.anchor_id >= 0, "anchor_id": m.anchor_id, "length": m.rope_length},
		"aim_target": m.aim_target if m.aim_target >= 0 else null,
		"anchors": course["anchors"],
		"enemies": [],
		"checkpoint": 0,
		"tick": tick,
		"hitstop_left": 0,
	}
