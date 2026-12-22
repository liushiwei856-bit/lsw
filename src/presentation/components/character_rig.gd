extends Node2D

# 2.5D 角色與召喚獸統一動畫狀態機（Bottom-Center 腳底中心錨點）
# 完整支援 10 態（Idle/Move/BattleIdle/DashForward/Attack/Cast/Hit/Defend/Die/Victory）與 OnHitPoint / OnActionComplete 關鍵幀事件

signal on_hit_point(rig_id: String)
signal on_action_complete(rig_id: String)
signal rig_clicked(rig_id: String)

const VALID_STATES: Array = [
	"Idle",
	"Move",
	"BattleIdle",
	"DashForward",
	"Attack",
	"Cast",
	"Hit",
	"Defend",
	"Die",
	"Victory"
]

const STATE_TO_ANIM: Dictionary = {
	"Idle": "idle",
	"Move": "move",
	"BattleIdle": "battle_idle",
	"DashForward": "dash_forward",
	"Attack": "attack",
	"Cast": "cast",
	"Hit": "hit",
	"Defend": "defend",
	"Die": "die",
	"Victory": "victory"
}

const ONE_SHOT_CONFIG: Dictionary = {
	"DashForward": {"duration": 0.24, "hit_ratio": -1.0},
	"Attack": {"duration": 0.42, "hit_ratio": 0.50},
	"Cast": {"duration": 0.48, "hit_ratio": 0.55},
	"Hit": {"duration": 0.28, "hit_ratio": -1.0}
}

var rig_id: String = ""
var display_name: String = ""
var current_state: String = "Idle"
var speed_mult: float = 1.0
var home_position: Vector2 = Vector2.ZERO
var is_dead: bool = false

var _state_elapsed: float = 0.0
var _state_duration: float = 0.0
var _hit_ratio: float = -1.0
var _hit_emitted: bool = false
var _in_one_shot: bool = false

var _dash_active: bool = false
var _dash_from: Vector2 = Vector2.ZERO
var _dash_to: Vector2 = Vector2.ZERO
var _dash_elapsed: float = 0.0
var _dash_duration: float = 0.24
var _hit_stop_remaining: float = 0.0

var _ring_node: Polygon2D = null
var _sprite: AnimatedSprite2D = null
var _ui_holder: Node2D = null
var _name_label: Label = null
var _hp_frame: ColorRect = null
var _hp_bg: ColorRect = null
var _hp_fill: ColorRect = null
var _hp_shine: ColorRect = null
var _mp_frame: ColorRect = null
var _mp_bg: ColorRect = null
var _mp_fill: ColorRect = null
var _sp_bg: ColorRect = null
var _sp_fill: ColorRect = null
var _buff_label: Label = null
var _hit_btn: Button = null


func setup(p_rig_id: String, p_name: String, sprite_frames: SpriteFrames, show_battle_hud: bool = true, face_left: bool = false) -> void:
	rig_id = p_rig_id
	display_name = p_name
	_build_nodes_if_needed(show_battle_hud)
	_sprite.sprite_frames = sprite_frames
	_sprite.flip_h = face_left
	if _name_label != null:
		_name_label.text = display_name
	set_state("BattleIdle" if show_battle_hud else "Idle")


func _build_nodes_if_needed(show_battle_hud: bool) -> void:
	if _sprite != null:
		return

	# Ground selection ring at Bottom-Center (0, 0)
	_ring_node = Polygon2D.new()
	var pts := PackedVector2Array()
	for i in range(20):
		var ang: float = float(i) * TAU / 20.0
		pts.append(Vector2(cos(ang) * 44.0, sin(ang) * 16.0))
	_ring_node.polygon = pts
	_ring_node.color = Color(0.95, 0.78, 0.35, 0.45)
	_ring_node.visible = false
	add_child(_ring_node)

	# Bottom-Center pivoted AnimatedSprite2D (256x256 HD frame with feet at y=235 -> offset y=-107)
	_sprite = AnimatedSprite2D.new()
	_sprite.centered = true
	_sprite.offset = Vector2(0, -107)
	_sprite.scale = Vector2(0.76, 0.76)
	add_child(_sprite)

	# World-space HUD above head
	_ui_holder = Node2D.new()
	_ui_holder.position = Vector2(0, -176)
	add_child(_ui_holder)

	_name_label = Label.new()
	_name_label.position = Vector2(-84, -22)
	_name_label.custom_minimum_size = Vector2(168, 24)
	_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name_label.add_theme_font_size_override("font_size", 20)
	_name_label.add_theme_color_override("font_color", Color("#f7ebd0"))
	_name_label.add_theme_constant_override("outline_size", 4)
	_name_label.add_theme_color_override("font_outline_color", Color(0.05, 0.05, 0.09, 0.95))
	_ui_holder.add_child(_name_label)

	if show_battle_hud:
		# Gilded outer frame + dark ink track + jade/amber/crimson HP fill + top specular shine
		_hp_frame = ColorRect.new()
		_hp_frame.position = Vector2(-58, 2)
		_hp_frame.size = Vector2(116, 15)
		_hp_frame.color = Color("#d4aa58")
		_hp_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_ui_holder.add_child(_hp_frame)

		_hp_bg = ColorRect.new()
		_hp_bg.position = Vector2(-56, 4)
		_hp_bg.size = Vector2(112, 11)
		_hp_bg.color = Color(0.07, 0.09, 0.13, 0.95)
		_hp_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_ui_holder.add_child(_hp_bg)

		_hp_fill = ColorRect.new()
		_hp_fill.position = Vector2(-56, 4)
		_hp_fill.size = Vector2(112, 11)
		_hp_fill.color = Color("#42c67c")
		_hp_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_ui_holder.add_child(_hp_fill)

		_hp_shine = ColorRect.new()
		_hp_shine.position = Vector2(-56, 4)
		_hp_shine.size = Vector2(112, 3)
		_hp_shine.color = Color(1.0, 0.98, 0.88, 0.32)
		_hp_shine.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_ui_holder.add_child(_hp_shine)

		_mp_frame = ColorRect.new()
		_mp_frame.position = Vector2(-58, 18)
		_mp_frame.size = Vector2(116, 9)
		_mp_frame.color = Color("#9b7c42")
		_mp_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_ui_holder.add_child(_mp_frame)

		_mp_bg = ColorRect.new()
		_mp_bg.position = Vector2(-56, 19)
		_mp_bg.size = Vector2(112, 7)
		_mp_bg.color = Color(0.07, 0.09, 0.13, 0.92)
		_mp_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_ui_holder.add_child(_mp_bg)

		_mp_fill = ColorRect.new()
		_mp_fill.position = Vector2(-56, 19)
		_mp_fill.size = Vector2(112, 7)
		_mp_fill.color = Color("#3e9de8")
		_mp_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_ui_holder.add_child(_mp_fill)

		_sp_bg = ColorRect.new()
		_sp_bg.position = Vector2(-56, 28)
		_sp_bg.size = Vector2(112, 5)
		_sp_bg.color = Color(0.10, 0.08, 0.06, 0.88)
		_sp_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_sp_bg.visible = false
		_ui_holder.add_child(_sp_bg)

		_sp_fill = ColorRect.new()
		_sp_fill.position = Vector2(-56, 28)
		_sp_fill.size = Vector2(37, 5)
		_sp_fill.color = Color("#f2a93b")
		_sp_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_sp_fill.visible = false
		_ui_holder.add_child(_sp_fill)

		_buff_label = Label.new()
		_buff_label.position = Vector2(-90, -44)
		_buff_label.custom_minimum_size = Vector2(180, 22)
		_buff_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_buff_label.add_theme_font_size_override("font_size", 16)
		_buff_label.add_theme_color_override("font_color", Color("#ffe599"))
		_buff_label.add_theme_constant_override("outline_size", 4)
		_buff_label.add_theme_color_override("font_outline_color", Color(0.05, 0.05, 0.09, 0.95))
		_ui_holder.add_child(_buff_label)

		# Generous mobile-friendly transparent click/tap target (>= 124x144 px)
		_hit_btn = Button.new()
		_hit_btn.flat = true
		_hit_btn.position = Vector2(-72, -168)
		_hit_btn.size = Vector2(144, 176)
		_hit_btn.focus_mode = Control.FOCUS_NONE
		_hit_btn.pressed.connect(func(): rig_clicked.emit(rig_id))
		add_child(_hit_btn)


func set_battle_bars_visible(flag: bool) -> void:
	if _hp_frame != null:
		_hp_frame.visible = flag
	if _hp_bg != null:
		_hp_bg.visible = flag
		_hp_fill.visible = flag
	if _hp_shine != null:
		_hp_shine.visible = flag
	if _mp_frame != null:
		_mp_frame.visible = flag
	if _mp_bg != null:
		_mp_bg.visible = flag
		_mp_fill.visible = flag
	if _sp_bg != null:
		_sp_bg.visible = flag and _sp_bg.visible
		_sp_fill.visible = flag and _sp_fill.visible


func set_facing_left(face_left: bool) -> void:
	if _sprite != null:
		_sprite.flip_h = face_left


func apply_hit_stop(duration: float = 0.07) -> void:
	_hit_stop_remaining = maxf(_hit_stop_remaining, clampf(duration, 0.0, 0.20))
	if _sprite != null:
		_sprite.pause()


func is_in_hit_stop() -> bool:
	return _hit_stop_remaining > 0.0


func set_speed_multiplier(mult: float) -> void:
	speed_mult = clampf(mult, 0.5, 4.0)
	if _sprite != null:
		_sprite.speed_scale = speed_mult


func set_highlight(mode: String) -> void:
	if _ring_node == null:
		return
	match mode:
		"active":
			_ring_node.visible = true
			_ring_node.color = Color(0.38, 0.86, 0.56, 0.65)
		"target":
			_ring_node.visible = true
			_ring_node.color = Color(0.95, 0.36, 0.36, 0.70)
		_:
			_ring_node.visible = false


func update_sp_bar(sp: int, max_sp: int, show_bar: bool = true) -> void:
	if _sp_bg == null or _sp_fill == null:
		return
	_sp_bg.visible = show_bar
	_sp_fill.visible = show_bar
	if show_bar:
		var r: float = clampf(float(sp) / maxf(1.0, float(max_sp)), 0.0, 1.0)
		_sp_fill.size.x = 112.0 * r
		_sp_fill.color = Color("#ff7847") if r >= 0.80 else Color("#f2a93b")


func update_bars(hp: int, max_hp: int, mp: int, max_mp: int, buff_summary: String = "") -> void:
	var hp_r: float = clampf(float(hp) / maxf(1.0, float(max_hp)), 0.0, 1.0)
	var mp_r: float = clampf(float(mp) / maxf(1.0, float(max_mp)), 0.0, 1.0)
	if _hp_fill != null:
		_hp_fill.size.x = 112.0 * hp_r
		_hp_fill.color = Color("#42c67c") if hp_r > 0.45 else (Color("#e8b84b") if hp_r > 0.2 else Color("#e05660"))
	if _hp_shine != null:
		_hp_shine.size.x = 112.0 * hp_r
	if _mp_fill != null:
		_mp_fill.size.x = 112.0 * mp_r
	if _buff_label != null:
		_buff_label.text = buff_summary
	is_dead = hp <= 0
	if is_dead and current_state != "Die":
		set_state("Die")


func set_state(new_state: String) -> void:
	if not VALID_STATES.has(new_state):
		push_warning("[CharacterRig] Unknown state '%s'; keeping '%s'" % [new_state, current_state])
		return

	current_state = new_state
	_state_elapsed = 0.0
	_hit_emitted = false
	_in_one_shot = ONE_SHOT_CONFIG.has(new_state)

	if _in_one_shot:
		var cfg: Dictionary = ONE_SHOT_CONFIG[new_state]
		_state_duration = float(cfg["duration"])
		_hit_ratio = float(cfg["hit_ratio"])
	else:
		_state_duration = 0.0
		_hit_ratio = -1.0

	if _sprite != null:
		var anim_key: String = str(STATE_TO_ANIM.get(new_state, "idle"))
		if _sprite.sprite_frames != null and _sprite.sprite_frames.has_animation(anim_key):
			_sprite.play(anim_key)
		_sprite.speed_scale = speed_mult
		_apply_state_visuals(new_state)


func start_dash_to(target_pos: Vector2, custom_duration: float = 0.24) -> void:
	_dash_from = position
	_dash_to = target_pos
	_dash_elapsed = 0.0
	_dash_duration = maxf(0.05, custom_duration)
	_dash_active = true
	set_state("DashForward")
	_state_duration = _dash_duration


func _apply_state_visuals(state_name: String) -> void:
	if _sprite == null:
		return
	_sprite.rotation = 0.0
	_sprite.modulate = Color.WHITE
	match state_name:
		"Hit":
			_sprite.modulate = Color(1.45, 0.55, 0.55, 1.0)
		"Defend":
			_sprite.modulate = Color(0.75, 0.90, 1.15, 1.0)
		"Die":
			_sprite.rotation = -1.25 if _sprite.flip_h else 1.25
			_sprite.modulate = Color(0.45, 0.45, 0.50, 0.72)
		"Victory":
			_sprite.modulate = Color(1.15, 1.12, 0.85, 1.0)


func _process(delta: float) -> void:
	advance_state(delta)


func advance_state(delta: float) -> void:
	if _hit_stop_remaining > 0.0:
		_hit_stop_remaining = maxf(0.0, _hit_stop_remaining - maxf(0.0, delta))
		if _hit_stop_remaining <= 0.0 and _sprite != null:
			_sprite.play()
		return
	var scaled_dt: float = maxf(0.0, delta) * speed_mult

	if _dash_active:
		_dash_elapsed += scaled_dt
		var t: float = clampf(_dash_elapsed / maxf(0.01, _dash_duration), 0.0, 1.0)
		position = _dash_from.lerp(_dash_to, t)
		if t >= 1.0:
			_dash_active = false

	if not _in_one_shot:
		return

	_state_elapsed += scaled_dt
	var progress: float = clampf(_state_elapsed / maxf(0.01, _state_duration), 0.0, 1.0)

	if _hit_ratio >= 0.0 and not _hit_emitted and progress >= _hit_ratio:
		_hit_emitted = true
		on_hit_point.emit(rig_id)

	if _state_elapsed >= _state_duration:
		var finished_state: String = current_state
		_in_one_shot = false
		_dash_active = false
		if finished_state == "Hit":
			if is_dead:
				set_state("Die")
			else:
				set_state("BattleIdle")
		on_action_complete.emit(rig_id)
