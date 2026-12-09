# 自分のゴースト(FR-27・§9.10): コースの一番速かった走りの入力の列を記録し、user://ghosts/<コース>.bin に書き、読んで再生する。
# 形: 頭(印 "TBG1"・コースと調整値の印・tick の数)+ 1 tick 1 バイト(跳ぶ・刺す・斬る と「値が変わった」の印)+ 変わった時だけ続く値
# (move_x・move_y は float32、狙いは刺すを押している間だけ float32 × 2)。world に渡す値は記録の値とビット単位で同じにする(INV-1)。
extends RefCounted

const B := preload("res://core/balance.gd")

const MAGIC := "TBG1"
const JUMP := 1
const TETHER := 2
const SLASH := 4
const MOVE_X := 8
const MOVE_Y := 16
const AIM := 32

var buf := StreamPeerBuffer.new()
var ticks := 0
var _mx := 0.0
var _my := 0.0
var _aim := Vector2.ZERO


## 1 tick の入力を記録し、world に渡す入力を返す(move_x・move_y を float32 に丸めた物。再生と同じ値になる)。
## pending は world.press_pending()(止めの間に押した物が、止めが明けた tick にその tick の狙いで効く。その間も狙いを持つ)。
func push(inp: Dictionary, pending := false) -> Dictionary:
	var out := inp.duplicate()
	var mx := _f32(float(inp.get("move_x", 0.0)))
	var my := _f32(float(inp.get("move_y", 0.0)))
	var tether: bool = inp.get("tether", false)
	var aim: Vector2 = inp.get("aim_dir", Vector2.ZERO)
	var flags := (JUMP if inp.get("jump", false) else 0) | (TETHER if tether else 0) | (SLASH if inp.get("slash", false) else 0)
	if mx != _mx:
		flags |= MOVE_X
	if my != _my:
		flags |= MOVE_Y
	if (tether or pending) and aim != _aim:  # 狙いが動きに効くのは刺した瞬間(止めの間に押した時は止めが明けた tick)だけ。その間だけ持つ
		flags |= AIM
	buf.put_u8(flags)
	if flags & MOVE_X:
		buf.put_float(mx)
		_mx = mx
	if flags & MOVE_Y:
		buf.put_float(my)
		_my = my
	if flags & AIM:
		buf.put_float(aim.x)
		buf.put_float(aim.y)
		_aim = aim
	ticks += 1
	out["move_x"] = mx
	out["move_y"] = my
	return out


static func _f32(x: float) -> float:
	return PackedFloat32Array([x])[0]


## コースの json の中身と調整値の印(どちらかが変わった後の記録は、同じ走りにならないので捨てる)。
static func signature(course_text: String) -> String:
	return (course_text + JSON.stringify(B.TUNING)).md5_text()


func to_bytes(sig: String) -> PackedByteArray:
	var head := StreamPeerBuffer.new()
	head.put_data(MAGIC.to_ascii_buffer())
	head.put_utf8_string(sig)
	head.put_u32(ticks)
	return head.data_array + buf.data_array


## 読んだ物を入力の列にする。形が違う・印が違う・長さが合わない時は null。
static func decode(data: PackedByteArray, sig: String) -> Variant:
	if data.size() < 12 or data.slice(0, 4).get_string_from_ascii() != MAGIC:
		return null
	var s := StreamPeerBuffer.new()
	s.data_array = data
	s.seek(4)
	var n := s.get_32()  # put_utf8_string の長さ(バイト)
	if n != sig.to_utf8_buffer().size() or s.get_available_bytes() < n + 4:
		return null
	s.seek(4)
	if s.get_utf8_string() != sig:
		return null
	var count := s.get_u32()
	var out: Array = []
	var mx := 0.0
	var my := 0.0
	var aim := Vector2.ZERO
	for i in count:
		if s.get_available_bytes() < 1:
			return null
		var f := s.get_u8()
		var need := (4 if f & MOVE_X else 0) + (4 if f & MOVE_Y else 0) + (8 if f & AIM else 0)
		if f >= 64 or s.get_available_bytes() < need:
			return null
		if f & MOVE_X:
			mx = s.get_float()
		if f & MOVE_Y:
			my = s.get_float()
		if f & AIM:
			aim = Vector2(s.get_float(), s.get_float())
		out.append({"move_x": mx, "move_y": my, "aim_dir": aim, "jump": bool(f & JUMP), "tether": bool(f & TETHER), "slash": bool(f & SLASH)})
	if s.get_available_bytes() != 0:
		return null
	return out


## 頭だけ読んで tick の数(印が違う・読めないなら -1)。
static func peek_ticks(path: String, sig: String) -> int:
	if not FileAccess.file_exists(path):
		return -1
	var got: Variant = decode(FileAccess.get_file_as_bytes(path), sig)
	return -1 if got == null else (got as Array).size()


## 読む。壊れている・印が違う物は消して null(§10: 捨てて、ゴースト無しで始める)。
static func load_file(path: String, sig: String) -> Variant:
	if not FileAccess.file_exists(path):
		return null
	var got: Variant = decode(FileAccess.get_file_as_bytes(path), sig)
	if got == null:
		DirAccess.remove_absolute(path)
	return got


func save_file(path: String, sig: String) -> bool:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_buffer(to_bytes(sig))
	f.close()
	return true
