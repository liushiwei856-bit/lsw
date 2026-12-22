extends Node2D

# 2.5D 技能特效粒子物件池：預先分配固定容量視覺節點（衝擊環 + 多向火花粒子）
# 支援 slash / crit / magic / heal / seal / item / buff 七種演出，連擊與群攻全程零執行期實例化與 GC 卡頓

const POOL_SIZE := 18
const SPARKS_PER_SLOT := 8

var _slots: Array = []
var _cursor: int = 0
var _initialized: bool = false


func _ready() -> void:
	ensure_pool()


func ensure_pool() -> void:
	if _initialized:
		return
	_initialized = true
	for i in range(POOL_SIZE):
		var root := Node2D.new()
		root.name = "VfxSlot_%d" % i
		root.visible = false
		add_child(root)

		# Shockwave / aura ring polygon
		var ring := Polygon2D.new()
		var rpts := PackedVector2Array()
		for k in range(20):
			var ang: float = float(k) * TAU / 20.0
			rpts.append(Vector2(cos(ang) * 44.0, sin(ang) * 26.0))
		ring.polygon = rpts
		ring.color = Color(1.0, 0.85, 0.35, 0.75)
		root.add_child(ring)

		# Slash arc / secondary cross flare
		var core := Polygon2D.new()
		core.polygon = PackedVector2Array([
			Vector2(-46, -10), Vector2(0, -20), Vector2(46, -10),
			Vector2(20, 6), Vector2(-20, 6)
		])
		core.color = Color(1.0, 0.95, 0.75, 0.85)
		root.add_child(core)

		var sparks: Array = []
		var dirs: Array = []
		for s in range(SPARKS_PER_SLOT):
			var sp := Polygon2D.new()
			sp.polygon = PackedVector2Array([
				Vector2(-6, 0), Vector2(0, -6), Vector2(6, 0), Vector2(0, 6)
			])
			sp.color = Color.WHITE
			root.add_child(sp)
			sparks.append(sp)
			var a: float = float(s) * TAU / float(SPARKS_PER_SLOT)
			dirs.append(Vector2(cos(a), sin(a) * 0.75))

		_slots.append({
			"root": root,
			"ring": ring,
			"core": core,
			"sparks": sparks,
			"dirs": dirs,
			"active": false,
			"style": "slash",
			"elapsed": 0.0,
			"duration": 0.42,
			"speed_mult": 1.0
		})


func spawn_vfx(world_pos: Vector2, style: String = "slash", speed_mult: float = 1.0) -> void:
	ensure_pool()
	var idx: int = _acquire_slot_index()
	var slot: Dictionary = _slots[idx]
	var root: Node2D = slot["root"]
	var ring: Polygon2D = slot["ring"]
	var core: Polygon2D = slot["core"]
	var sparks: Array = slot["sparks"]

	var ring_col := Color(1.0, 0.45, 0.40, 0.78)
	var spark_col := Color(1.0, 0.86, 0.55, 0.95)
	var dur: float = 0.38

	match style:
		"crit":
			ring_col = Color(1.0, 0.82, 0.25, 0.90)
			spark_col = Color(1.0, 0.95, 0.65, 1.0)
			dur = 0.50
		"magic":
			ring_col = Color(0.38, 0.72, 1.0, 0.82)
			spark_col = Color(0.74, 0.92, 1.0, 0.95)
			dur = 0.48
		"heal":
			ring_col = Color(0.42, 0.92, 0.58, 0.78)
			spark_col = Color(0.75, 1.0, 0.78, 0.95)
			dur = 0.52
		"seal":
			ring_col = Color(0.78, 0.45, 1.0, 0.85)
			spark_col = Color(0.92, 0.72, 1.0, 0.95)
			dur = 0.52
		"item":
			ring_col = Color(0.96, 0.82, 0.38, 0.80)
			spark_col = Color(0.62, 0.96, 0.76, 0.95)
			dur = 0.48
		"buff":
			ring_col = Color(0.45, 0.76, 1.0, 0.78)
			spark_col = Color(0.96, 0.85, 0.48, 0.95)
			dur = 0.44
		_:
			ring_col = Color(1.0, 0.52, 0.42, 0.80)
			spark_col = Color(1.0, 0.90, 0.68, 0.95)
			dur = 0.36

	root.position = world_pos + Vector2(0, -56.0)
	root.visible = true
	ring.color = ring_col
	ring.scale = Vector2(0.4, 0.4)
	core.visible = (style == "slash" or style == "crit")
	core.color = spark_col
	core.rotation = -0.45 if style == "slash" else 0.35
	core.scale = Vector2(0.6, 0.6)

	for sp in sparks:
		sp.position = Vector2.ZERO
		sp.color = spark_col
		sp.scale = Vector2(1.25, 1.25) if style == "crit" else Vector2(0.9, 0.9)

	slot["active"] = true
	slot["style"] = style
	slot["elapsed"] = 0.0
	slot["duration"] = dur
	slot["speed_mult"] = clampf(speed_mult, 0.5, 4.0)


func _acquire_slot_index() -> int:
	for i in range(POOL_SIZE):
		var idx: int = (_cursor + i) % POOL_SIZE
		if not bool(_slots[idx]["active"]):
			_cursor = (idx + 1) % POOL_SIZE
			return idx
	var reuse: int = _cursor
	_cursor = (_cursor + 1) % POOL_SIZE
	return reuse


func _process(delta: float) -> void:
	advance_pool(delta)


func advance_pool(delta: float) -> void:
	for slot in _slots:
		if not bool(slot["active"]):
			continue
		var dt: float = maxf(0.0, delta) * float(slot["speed_mult"])
		slot["elapsed"] = float(slot["elapsed"]) + dt
		var t: float = clampf(float(slot["elapsed"]) / maxf(0.01, float(slot["duration"])), 0.0, 1.0)
		var style: String = str(slot["style"])
		var root: Node2D = slot["root"]
		var ring: Polygon2D = slot["ring"]
		var core: Polygon2D = slot["core"]
		var sparks: Array = slot["sparks"]
		var dirs: Array = slot["dirs"]
		var alpha: float = 1.0 - maxf(0.0, (t - 0.35) / 0.65)

		if style == "seal":
			# Contracting mystic sigil ring
			var s_seal: float = lerpf(1.75, 0.55, t)
			ring.scale = Vector2(s_seal, s_seal)
		elif style == "crit":
			var s_crit: float = lerpf(0.45, 2.35, t)
			ring.scale = Vector2(s_crit, s_crit)
		else:
			var s_norm: float = lerpf(0.45, 1.65, t)
			ring.scale = Vector2(s_norm, s_norm)

		var rc: Color = ring.color
		rc.a = alpha * 0.85
		ring.color = rc

		if core.visible:
			core.scale = Vector2(lerpf(0.6, 1.75, t), lerpf(1.1, 0.35, t))
			var cc: Color = core.color
			cc.a = alpha
			core.color = cc

		var spread: float = 96.0 if style == "crit" else 68.0
		for k in range(sparks.size()):
			var sp: Polygon2D = sparks[k]
			var d: Vector2 = dirs[k]
			if style == "heal" or style == "item":
				sp.position = Vector2(d.x * 46.0, -76.0 * t + d.y * 18.0)
			elif style == "seal":
				sp.position = d * lerpf(82.0, 14.0, t)
			else:
				sp.position = d * (spread * t)
			var sc: Color = sp.color
			sc.a = alpha
			sp.color = sc

		if t >= 1.0:
			slot["active"] = false
			root.visible = false


func get_pool_capacity() -> int:
	return _slots.size()


func get_active_count() -> int:
	var n: int = 0
	for slot in _slots:
		if bool(slot["active"]):
			n += 1
	return n
