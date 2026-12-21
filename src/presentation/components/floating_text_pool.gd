extends Node2D

# 傷害與狀態飄字物件池：預先配置固定數量 Label，連擊/群攻/反擊全程零執行期實例化與 GC 卡頓

const POOL_SIZE := 24
const FLOAT_DURATION := 0.78
const FLOAT_RISE_PX := 68.0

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
		var lbl := Label.new()
		lbl.name = "FloatLabel_%d" % i
		lbl.visible = false
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.custom_minimum_size = Vector2(220, 44)
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lbl.add_theme_constant_override("outline_size", 5)
		lbl.add_theme_color_override("font_outline_color", Color(0.05, 0.05, 0.08, 0.95))
		add_child(lbl)
		_slots.append({
			"label": lbl,
			"active": false,
			"elapsed": 0.0,
			"duration": FLOAT_DURATION,
			"start_pos": Vector2.ZERO,
			"speed_mult": 1.0
		})


func spawn_text(world_pos: Vector2, text_val: String, style: String = "damage", speed_mult: float = 1.0) -> Label:
	ensure_pool()
	var slot_idx: int = _acquire_slot_index()
	var slot: Dictionary = _slots[slot_idx]
	var lbl: Label = slot["label"]

	var font_size: int = 28
	var color: Color = Color("#ff7675")
	match style:
		"crit":
			font_size = 38
			color = Color("#ffd166")
		"heal":
			font_size = 28
			color = Color("#7bed9f")
		"buff":
			font_size = 24
			color = Color("#70a1ff")
		"seal":
			font_size = 26
			color = Color("#d291ff")
		"dot":
			font_size = 25
			color = Color("#a29bfe")
		_:
			font_size = 28
			color = Color("#ff6b6b")

	lbl.text = text_val
	lbl.add_theme_font_size_override("font_size", font_size)
	lbl.modulate = color
	lbl.scale = Vector2(1.25, 1.25) if style == "crit" else Vector2.ONE
	var jitter_x: float = float((slot_idx % 5) - 2) * 14.0
	var base_pos: Vector2 = world_pos + Vector2(-110.0 + jitter_x, -110.0)
	lbl.position = base_pos
	lbl.visible = true

	slot["active"] = true
	slot["elapsed"] = 0.0
	slot["duration"] = FLOAT_DURATION
	slot["start_pos"] = base_pos
	slot["speed_mult"] = clampf(speed_mult, 0.5, 4.0)
	return lbl


func _acquire_slot_index() -> int:
	for i in range(POOL_SIZE):
		var idx: int = (_cursor + i) % POOL_SIZE
		if not bool(_slots[idx]["active"]):
			_cursor = (idx + 1) % POOL_SIZE
			return idx
	# Under extreme burst, recycle oldest round-robin slot without allocating new Nodes
	var reuse_idx: int = _cursor
	_cursor = (_cursor + 1) % POOL_SIZE
	return reuse_idx


func _process(delta: float) -> void:
	advance_pool(delta)


func advance_pool(delta: float) -> void:
	for slot in _slots:
		if not bool(slot["active"]):
			continue
		var dt: float = maxf(0.0, delta) * float(slot["speed_mult"])
		slot["elapsed"] = float(slot["elapsed"]) + dt
		var t: float = clampf(float(slot["elapsed"]) / float(slot["duration"]), 0.0, 1.0)
		var lbl: Label = slot["label"]
		var start_p: Vector2 = slot["start_pos"]
		lbl.position = start_p + Vector2(0.0, -FLOAT_RISE_PX * t)
		var c: Color = lbl.modulate
		c.a = 1.0 - maxf(0.0, (t - 0.55) / 0.45)
		lbl.modulate = c
		if t >= 1.0:
			slot["active"] = false
			lbl.visible = false


func get_pool_capacity() -> int:
	return _slots.size()


func get_active_count() -> int:
	var n: int = 0
	for slot in _slots:
		if bool(slot["active"]):
			n += 1
	return n
