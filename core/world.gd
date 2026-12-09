# 1 コース(部屋)の全状態と step()(§9.2)。動きは mover.gd、敵の動きは enemy_kinds.gd、斬り・跳ね返しは cut.gd に任せ、
# ここは tick・ヒットストップ(止めの間の押しは貯める)・体力と無敵・弾・チェックポイント・落下・ゴールと評価・ボス(boss.gd)・出来事を持つ。
# 口: World.new(course, seed)・step(input)・snapshot()・events()(前に呼んでからの出来事を出して空にする)・state()・set_tuning(dict)。
extends RefCounted

const B := preload("res://core/balance.gd")
const Rng := preload("res://core/rng.gd")
const Mover := preload("res://core/mover.gd")
const Kinds := preload("res://core/enemy_kinds.gd")
const Cut := preload("res://core/cut.gd")
const Grade := preload("res://core/grade.gd")
const Boss := preload("res://core/boss.gd")

const BUTTONS := ["jump", "tether", "slash"]

var course: Dictionary
var tuning: Dictionary = B.TUNING.duplicate()
var mover: Mover = Mover.new()
var anchors: Array = []  # 今の tick の杭 [{id, pos}](固定の杭 + ボスの体の杭。毎 tick 新しい配列にする)
var boss: Boss = null  # ボスのコースだけ
var enemies: Array = []  # [Kinds.Enemy]
var bullets: Array = []  # [{pos, vel, life}]
var tick := 0
var hp := 3
var invuln := 0  # 残りの無敵の tick
var hitstop_left := 0
var slash_left := 0  # 斬るボタンの当たりが出ている残りの tick
var slash_cool := 0  # 次に振れるまでの tick
var checkpoint := 0  # 最後に通ったチェックポイント(course["checkpoints"] の番号)
var cuts := 0
var ground_ticks := 0  # 地面にいた tick の合計(D-12 の 3 つめ。結果に出す)
var result := {}  # ゴールした時の {grade, ticks, cuts, ground_ticks}
var _state := "play"
var _rng: Rng  # 敵の動きは乱数を使わない(tick の sin)。種は §9.2 の口のとおり受ける
var _events: Array = []
var _prev := {"jump": false, "tether": false, "slash": false}
var _latched := {}  # ヒットストップの間に押された物


## course は course_store.to_course の形。
func _init(course_data: Dictionary, seed_value: int) -> void:
	course = course_data.duplicate()
	# 手で組んだ場(テスト)の欠けた欄: 敵・穴なし、チェックポイントはスタートだけ、ゴールは届かない所
	var defaults := {"enemies": [], "pits": [], "checkpoints": [course["start"]], "goal": Vector2(-1e9, -1e9),
		"grade": {"s_ticks": 1, "a_ticks": 1, "s_cuts": 0}}
	for key: String in defaults:
		if not course.has(key):
			course[key] = defaults[key]
	_rng = Rng.new(seed_value)
	mover.reset_at(course["start"])
	hp = int(tuning["PLAYER_HP"])
	for e: Dictionary in course.get("enemies", []):
		enemies.append(Kinds.make(e["id"], e["kind"], e["pos"], tuning, bool(e.get("still", false))))
	if course.get("boss") != null:
		boss = Boss.new(course["boss"])
	_rebuild_anchors()


func _rebuild_anchors() -> void:
	anchors = course["anchors"] + (boss.anchors() if boss != null else [])


## 調整画面から(D-9)。知らない名前は無視する。
func set_tuning(values: Dictionary) -> void:
	for key: String in values:
		if tuning.has(key):
			tuning[key] = float(values[key])
	hp = int(tuning["PLAYER_HP"]) if tick == 0 else mini(hp, int(tuning["PLAYER_HP"]))  # 始める前なら満タンに


func step(input: Dictionary) -> void:
	tick += 1
	var inp := input.duplicate()
	for k: String in BUTTONS:
		var now := bool(inp.get(k, false))
		if now and not _prev[k]:
			_latched[k] = true
		_prev[k] = now
	if _state != "play":
		return
	if hitstop_left > 0:  # 止めの間は進めない。押した物は貯めて、止めが明けた tick に押したことにする(共通 §4)
		hitstop_left -= 1
		return
	var slash_pressed: bool = _latched.get("slash", false)
	for k: String in _latched:
		if k != "slash":
			inp[k] = true
	_latched.clear()

	var t := tuning
	invuln = maxi(0, invuln - 1)
	slash_cool = maxi(0, slash_cool - 1)
	slash_left = maxi(0, slash_left - 1)
	if boss != null:  # ボスを先に動かし、糸の拘束は今の杭の位置で(§10)
		boss.step(mover.box(), t, bullets, _events)
		_rebuild_anchors()
	mover.step(inp, t, anchors, course["solids"], _events)
	if mover.grounded:
		ground_ticks += 1
	if slash_pressed and slash_cool == 0:
		slash_left = int(t["SLASH_ACTIVE_TICKS"])
		slash_cool = int(t["SLASH_COOLDOWN_TICKS"])
		_events.append({"type": "slash", "facing": mover.facing})

	var me := mover.box()
	for e: Kinds.Enemy in enemies:
		if e.alive:
			Kinds.step(e, me, t, tick, bullets, _events)
	bullets = Kinds.step_bullets(bullets, course["solids"], Rect2(0, 0, course["width"], course["height"]))

	var before := _events.size()
	var stop := Cut.touch(mover, enemies, t, _events)
	if slash_left > 0:
		var r := Cut.slash(mover, enemies, bullets, t, _events)
		stop = maxi(stop, r["hitstop"])
		bullets = r["bullets"]
	if boss != null and boss.alive():
		stop = maxi(stop, boss.touch(mover, t, _events))
		if not boss.alive():
			if mover.anchor_id in boss.anchor_ids:  # 倒れたら体の杭は消える。刺さっていたら糸を切る
				mover.cut_rope(_events)
			_rebuild_anchors()
	cuts += _events.slice(before).filter(func(ev: Dictionary) -> bool: return ev["type"] == "cut").size()
	hitstop_left = maxi(hitstop_left, stop)  # 同じ tick に何体斬っても、長い方 1 回(§10)
	_hurts()
	_progress()


## 敵の攻撃と弾に当たったか(無敵の間は当たらない)。体力 0 なら最後のチェックポイントから(FR-14)。
func _hurts() -> void:
	if invuln > 0:
		return
	var me := mover.box()
	var hit := enemies.any(func(e: Kinds.Enemy) -> bool: return Kinds.attack_hits(e, me, tuning))
	hit = hit or (boss != null and boss.attack_hits(me, Rect2(0, 0, course["width"], course["height"])))
	var kept: Array = []
	for b: Dictionary in bullets:
		if Kinds.bullet_hits(b, me, tuning):
			hit = true  # 当たった弾は消える
		else:
			kept.append(b)
	bullets = kept
	if not hit:
		return
	hp -= 1
	mover.hurt(_events)
	invuln = int(tuning["HURT_INVULN_TICKS"])
	_events.append({"type": "hurt", "hp": hp})
	if hp <= 0:
		hp = int(tuning["PLAYER_HP"])
		bullets.clear()
		mover.reset_at(course["checkpoints"][checkpoint])
		_events.append({"type": "retry", "checkpoint": checkpoint})


## チェックポイント・ゴール・落下。ゴールと落下が同じ tick ならゴール(§10)。
func _progress() -> void:
	var cps: Array = course["checkpoints"]
	while checkpoint + 1 < cps.size() and mover.pos.x >= cps[checkpoint + 1].x:
		checkpoint += 1
		_events.append({"type": "checkpoint", "index": checkpoint})
	var me := mover.box()
	var g: Vector2 = course["goal"]
	var boss_down := boss != null and not boss.alive()
	if boss_down or me.intersects(Rect2(g.x - B.GOAL_W / 2, g.y - B.GOAL_H, B.GOAL_W, B.GOAL_H)):  # ボスのコースは倒したらゴール
		_state = "clear"
		result = {"grade": Grade.grade(tick, cuts, course["grade"]), "ticks": tick, "cuts": cuts, "ground_ticks": ground_ticks}
		_events.append({"type": "course_clear", "grade": result["grade"], "ticks": tick, "cuts": cuts, "ground_ticks": ground_ticks})
		return
	if me.position.y > course["height"] + B.FALL_MARGIN or course["pits"].any(func(p: Rect2) -> bool: return p.intersects(me)):
		_events.append({"type": "fall"})
		mover.reset_at(cps[checkpoint])


## 止めの間か、止めの間に押した物がまだ効いていない(次の step でその tick の狙いが効き得る。ゴーストの記録が見る)。
func press_pending() -> bool:
	return hitstop_left > 0 or not _latched.is_empty()


func events() -> Array:
	var out := _events
	_events = []
	return out


func state() -> String:
	return _state


func snapshot() -> Dictionary:
	var m := mover
	var foes: Array = []
	for e: Kinds.Enemy in enemies:
		if e.alive:
			foes.append({"id": e.id, "kind": e.kind, "pos": e.pos, "hp": 1, "telegraph": e.timer if e.state == "tele" else 0,
				"state": e.state, "dir": e.dir, "aim": e.aim})
	return {
		"player": {"pos": m.pos, "vel": m.vel, "facing": m.facing, "anim": m.anim(), "hp": hp, "tier": m.tier,
			"grounded": m.grounded, "air_ticks": m.air_ticks, "invuln": invuln, "slash": slash_left},
		"rope": {"attached": m.anchor_id >= 0, "anchor_id": m.anchor_id, "length": m.rope_length},
		"aim_target": m.aim_target if m.aim_target >= 0 else null,
		"anchors": anchors,
		"boss": boss.snap() if boss != null else null,
		"enemies": foes,
		"bullets": bullets.map(func(b: Dictionary) -> Vector2: return b["pos"]),
		"checkpoint": checkpoint,
		"tick": tick,
		"hitstop_left": hitstop_left,
		"state": _state,
	}
