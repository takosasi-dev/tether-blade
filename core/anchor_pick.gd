# 狙いの向きから刺す杭を選ぶ(§9.5・D-10)。候補は 届く距離・狙いの角度の中・間に壁が無い 杭。
# 角度の一番小さい物、同じなら近い物、それも同じなら id の小さい物。無ければ -1。
# 線と壁(軸に沿った長方形)の交わりもここに置く(mover が糸の切れを見るのに使う)。
extends RefCounted

const SAME := 1e-6  # 角度と距離を「同じ」と見なす差


## anchors: [{id, pos}]、solids: [Rect2]。aim は長さ 1。
static func pick(from: Vector2, aim: Vector2, anchors: Array, solids: Array, reach: float, cone_deg: float) -> int:
	var best := -1
	var best_angle := INF
	var best_dist := INF
	var cone := deg_to_rad(cone_deg)
	for a: Dictionary in anchors:
		var d: Vector2 = a["pos"] - from
		var dist := d.length()
		if dist > reach or dist < SAME:
			continue
		var angle := absf(aim.angle_to(d))
		if angle > cone + SAME or blocked(from, a["pos"], solids):
			continue
		var id: int = a["id"]
		var better := angle < best_angle - SAME
		if not better and absf(angle - best_angle) <= SAME:
			better = dist < best_dist - SAME or (absf(dist - best_dist) <= SAME and id < best)
		if better:
			best = id
			best_angle = angle
			best_dist = dist
	return best


## from と to を結ぶ線が、どれかの壁の中を通るか(端が壁の縁に触れるだけは通らない扱い)。
static func blocked(from: Vector2, to: Vector2, solids: Array) -> bool:
	for r: Rect2 in solids:
		if segment_hits_rect(from, to, r):
			return true
	return false


## 線分が長方形の内側を通るか(Liang-Barsky)。
static func segment_hits_rect(p: Vector2, q: Vector2, r: Rect2) -> bool:
	var d := q - p
	var t0 := 0.0
	var t1 := 1.0
	for axis in 2:
		var lo: float = r.position[axis]
		var hi: float = r.end[axis]
		if absf(d[axis]) < SAME:
			if p[axis] <= lo or p[axis] >= hi:
				return false
			continue
		var a := (lo - p[axis]) / d[axis]
		var b := (hi - p[axis]) / d[axis]
		t0 = maxf(t0, minf(a, b))
		t1 = minf(t1, maxf(a, b))
		if t0 >= t1:
			return false
	return true
