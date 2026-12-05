# 自分の動き(§9.4): 走る・跳ぶ・刺す・振り子・漕ぐ・巻く・離す・速さの段。自分の位置と速さはここだけが決める(INV-2)。
# 1 tick を SUBSTEP_PX ごとに割り、1 歩ごとに「動かす → 壁 → 糸の拘束 → 拘束で壁にめり込むなら壁を優先して糸を今の距離に合わせる」(§10)。
# 出来事は step に渡された配列へ足す(world が events() で出す)。
extends RefCounted

const B := preload("res://core/balance.gd")
const AnchorPick := preload("res://core/anchor_pick.gd")

var pos := Vector2.ZERO  # 当たりの箱の真ん中(px)
var vel := Vector2.ZERO  # px/秒
var facing := 1
var grounded := false
var ground_ticks := 0  # 続けて地面にいる tick
var air_ticks := 0  # 続けて空中にいる tick
var tier := 1
var anchor_id := -1  # 刺さっている杭(-1 は刺さっていない)
var rope_length := 0.0
var aim_target := -1  # この tick の狙いで選んでいる杭
var _prev_tether := false
var _prev_jump := false
var _jumping := false  # 跳んで上っている途中(離すと上向きの速さを切る)


func reset_at(feet: Vector2) -> void:
	pos = feet - Vector2(0, B.PLAYER_H / 2)
	vel = Vector2.ZERO
	grounded = false
	ground_ticks = 0
	air_ticks = 0
	tier = 1
	anchor_id = -1
	_jumping = false


## input: {move_x, move_y, aim_dir, jump, tether}。t: 調整値(B.TUNING と同じ名前)。anchors: [{id, pos}]、solids: [Rect2]。
func step(input: Dictionary, t: Dictionary, anchors: Array, solids: Array, out: Array) -> void:
	var dt := B.DT
	var move_x := clampf(float(input.get("move_x", 0.0)), -1.0, 1.0)
	var move_y := clampf(float(input.get("move_y", 0.0)), -1.0, 1.0)
	var tether: bool = input.get("tether", false)
	var jump: bool = input.get("jump", false)
	var aim := _aim(input)

	# 刺す・離す(押した瞬間だけ選ぶ。押し続けても後から入った杭には刺さらない、§10)
	aim_target = AnchorPick.pick(pos, aim, anchors, solids, t["TETHER_RANGE"], t["AIM_CONE_DEG"])
	if tether and not _prev_tether:
		if aim_target >= 0:
			anchor_id = aim_target
			rope_length = (_anchor_pos(anchors) - pos).length()
			out.append({"type": "attach", "anchor": anchor_id})
		else:
			out.append({"type": "whiff", "dir": aim})
	elif not tether and _prev_tether and anchor_id >= 0:
		_detach(out)
	_prev_tether = tether

	# 跳ぶ(押す長さで高さが変わる: 上っている途中で離すと上向きの速さを JUMP_CUT 倍にする)
	if jump and not _prev_jump and grounded:
		vel.y = -t["JUMP_SPEED"]
		_jumping = true
	if _jumping and (not jump or vel.y >= 0.0):
		if not jump and vel.y < 0.0:
			vel.y *= t["JUMP_CUT"]
		_jumping = false
	_prev_jump = jump

	# 加速
	vel.y += t["G"] * dt
	var attached := anchor_id >= 0
	if grounded:
		var target: float = move_x * t["RUN_SPEED"]
		vel.x = move_toward(vel.x, target, t["RUN_ACCEL"] * dt)
	elif attached:
		var r := pos - _anchor_pos(anchors)
		if absf(move_x) > 0.0 and r.length() > 0.0:
			var tangent := Vector2(-r.y, r.x).normalized()
			if tangent.x * move_x < 0.0:
				tangent = -tangent
			vel += tangent * t["PUMP_ACCEL"] * absf(move_x) * dt
	elif move_x * vel.x < t["RUN_SPEED"]:  # 空中: 走る速さまでは押せる。速い時は逆向きに押して落とすだけ
		vel.x += move_x * t["AIR_ACCEL"] * dt

	# 巻く(上)・伸ばす(下)。伸ばすのは刺せる距離まで
	if attached and move_y != 0.0:
		var d: float = move_y * t["REEL_SPEED"] * dt
		if d < 0.0:
			rope_length = maxf(rope_length + d, minf(rope_length, t["ROPE_MIN"]))
		else:
			rope_length = minf(rope_length + d, maxf(rope_length, t["TETHER_RANGE"]))

	if vel.length() > t["MAX_SPEED"]:
		vel = vel.normalized() * t["MAX_SPEED"]

	# 動かす(割って当たりを見る)
	var n := maxi(1, ceili(vel.length() * dt / B.SUBSTEP_PX))
	grounded = false
	for i in n:
		_move_axis(0, vel.x * dt / n, solids)
		_move_axis(1, vel.y * dt / n, solids)
		if anchor_id >= 0:
			_constrain(_anchor_pos(anchors), solids)

	# 刺した杭と自分の間に壁が入ったら糸を切る(§10)
	if anchor_id >= 0 and AnchorPick.blocked(pos, _anchor_pos(anchors), solids):
		_detach(out)

	# 速さの段(上げるのは速さ、下げるのは地面と被弾(hurt)だけ)
	if grounded:
		ground_ticks += 1
		air_ticks = 0
	else:
		ground_ticks = 0
		air_ticks += 1
	var speed := vel.length()
	var want := 3 if speed > t["TIER_SPEED_3"] else (2 if speed > t["TIER_SPEED_2"] else 1)
	if want > tier:
		tier = want
		out.append({"type": "tier_up", "tier": tier})
	if grounded and tier > 1 and ground_ticks > int(t["TIER_DECAY_TICKS"]):
		tier = 1
		out.append({"type": "tier_down", "tier": tier})

	if move_x != 0.0:
		facing = 1 if move_x > 0.0 else -1
	elif absf(vel.x) > B.MOVE_EPS:
		facing = 1 if vel.x > 0.0 else -1


## 斬った時(D-4・flyer の FLYER_BOOST)。速さの向きは変えず、大きさだけ k 倍(上限 MAX_SPEED)。
func scale_speed(k: float, t: Dictionary) -> void:
	vel = (vel * k).limit_length(t["MAX_SPEED"])


## 跳ね返された時(D-5): 敵から離れる向きへ、今の速さの BOUNCE_SPEED_KEEP 倍(下限 BOUNCE_MIN_SPEED)で押し返す。
func bounce(away: Vector2, t: Dictionary) -> void:
	var dir := away.normalized() if away.length() > 0.0 else Vector2(-facing, 0)
	vel = dir * maxf(vel.length() * t["BOUNCE_SPEED_KEEP"], t["BOUNCE_MIN_SPEED"])


## 敵の攻撃に当たった時(FR-13): 段を 1 に落とす。
func hurt(out: Array) -> void:
	if tier > 1:
		tier = 1
		out.append({"type": "tier_down", "tier": tier})


func anim() -> String:
	if anchor_id >= 0 and not grounded:
		return "swing"
	if not grounded:
		return "jump"
	return "run" if absf(vel.x) > B.MOVE_EPS else "stand"


func box() -> Rect2:
	return Rect2(pos - Vector2(B.PLAYER_W, B.PLAYER_H) / 2, Vector2(B.PLAYER_W, B.PLAYER_H))


func _aim(input: Dictionary) -> Vector2:
	var a: Vector2 = input.get("aim_dir", Vector2.ZERO)
	if a.length() < 0.5:
		return Vector2(facing, -1).normalized()  # 狙いが無い時は向いている方の斜め上(FR-2)
	return a.normalized()


func _anchor_pos(anchors: Array) -> Vector2:
	for a: Dictionary in anchors:
		if a["id"] == anchor_id:
			return a["pos"]
	return pos


## 刺さっている杭が消えた時(ボスが倒れた)。
func cut_rope(out: Array) -> void:
	if anchor_id >= 0:
		_detach(out)


func _detach(out: Array) -> void:
	out.append({"type": "detach", "speed": vel.length()})
	anchor_id = -1


func _move_axis(axis: int, d: float, solids: Array) -> void:
	if d == 0.0:
		return
	pos[axis] += d
	var me := box()
	for r: Rect2 in solids:
		if not me.intersects(r):
			continue
		var half: float = (B.PLAYER_W if axis == 0 else B.PLAYER_H) / 2
		if d > 0.0:
			pos[axis] = r.position[axis] - half
			if axis == 1:
				grounded = true
		else:
			pos[axis] = r.end[axis] + half
		vel[axis] = 0.0
		me = box()


## 張っている時は杭からの距離を糸の長さに戻し、外向きの速さを消す(D-2)。戻した先が壁の中なら、動かさずに糸を今の距離にする。
func _constrain(anchor: Vector2, solids: Array) -> void:
	var r := pos - anchor
	var dist := r.length()
	if dist <= rope_length or dist == 0.0:
		return
	var out_dir := r / dist
	var radial := vel.dot(out_dir)
	if radial > 0.0:
		vel -= out_dir * radial
	var back := pos
	pos = anchor + out_dir * rope_length
	var me := box()
	for s: Rect2 in solids:
		if me.intersects(s):
			pos = back
			rope_length = dist
			return
