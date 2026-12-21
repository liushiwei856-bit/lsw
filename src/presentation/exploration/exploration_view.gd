extends Node2D

signal battle_requested(encounter_seed: int)
signal save_requested(pos: Vector2)
signal load_requested()
signal reset_save_requested()
signal pet_cultivation_requested()

const InputAdapter = preload("res://src/adapters/input_adapter.gd")
const AssetLoader = preload("res://src/adapters/asset_loader.gd")
const CharacterRigScript = preload("res://src/presentation/components/character_rig.gd")
const SafeAreaScript = preload("res://src/presentation/ui/safe_area_container.gd")

const MOVE_SPEED := 360.0
const WORLD_SIZE := Vector2(1920.0, 1080.0)
const MAP_BOUNDS := Rect2(120, 140, 1680, 760)
const ENCOUNTER_TRIGGER_DIST := 86.0
const MAP_BG_PATH := "res://assets/art/maps/map_changan_outskirts_bg.png"
const MAP_MASK_PATH := "res://assets/art/maps/map_changan_outskirts_mask.png"

var input_adapter = InputAdapter.new()
var asset_loader = null
var audio_player = null
var walk_mask: Image = null

var player_rig = null
var enemy_rig = null
var click_marker: Polygon2D = null
var click_target: Vector2 = Vector2.ZERO
var has_click_target: bool = false
var encounter_cooldown: float = 0.0
var encounter_counter: int = 1

var status_label: Label = null
var toast_label: Label = null
var mute_btn: Button = null


func configure_services(p_asset_loader, p_audio_player) -> void:
	asset_loader = p_asset_loader
	audio_player = p_audio_player
	_refresh_mute_button()


func _ready() -> void:
	if asset_loader == null:
		asset_loader = AssetLoader.new()
	walk_mask = asset_loader.load_walk_mask(MAP_MASK_PATH)
	_build_five_layer_world()
	_build_hud()
	_refresh_mute_button()


func apply_save_state(save_data: Dictionary) -> void:
	var p: Dictionary = save_data.get("player", {})
	var px: float = clampf(float(p.get("pos_x", 420.0)), MAP_BOUNDS.position.x, MAP_BOUNDS.end.x)
	var py: float = clampf(float(p.get("pos_y", 540.0)), MAP_BOUNDS.position.y, MAP_BOUNDS.end.y)
	var target_pos := Vector2(px, py)
	if not asset_loader.is_world_point_walkable(walk_mask, target_pos, WORLD_SIZE, MAP_BOUNDS):
		target_pos = Vector2(420.0, 540.0)
	if player_rig != null:
		player_rig.position = target_pos
		player_rig.set_state("Idle")
	has_click_target = false
	if click_marker != null:
		click_marker.visible = false
	encounter_cooldown = 1.0
	_refresh_status(save_data)


func show_toast(msg: String) -> void:
	if toast_label != null:
		toast_label.text = msg


func _refresh_status(save_data: Dictionary) -> void:
	if status_label == null:
		return
	var p: Dictionary = save_data.get("player", {})
	var flags: Dictionary = save_data.get("world_flags", {})
	var inv: Dictionary = save_data.get("inventory", {})
	status_label.text = "%s Lv.%d | 經驗 %d | 銀兩 %d | 勝場 %d | 道具 %d" % [
		str(p.get("name", "少俠")),
		int(p.get("level", 30)),
		int(p.get("exp", 0)),
		int(p.get("gold", 0)),
		int(flags.get("battles_won", 0)),
		_sum_inventory(inv)
	]


func _sum_inventory(inv: Dictionary) -> int:
	var total: int = 0
	for k in inv.keys():
		total += int(inv[k])
	return total


func _build_five_layer_world() -> void:
	# 嚴格 5 層分層：00_Ground -> 10_Decal -> 20_Entities (Y-Sort) -> 30_VFX_Overhead -> 40_WorldUI
	var layer_ground := Node2D.new()
	layer_ground.name = "00_Ground"
	layer_ground.z_index = 0
	add_child(layer_ground)

	var bg_spr := Sprite2D.new()
	bg_spr.centered = false
	bg_spr.texture = asset_loader.load_texture_or_fallback(MAP_BG_PATH, Color("#1b2b27"), Vector2i(1920, 1080))
	layer_ground.add_child(bg_spr)

	var layer_decal := Node2D.new()
	layer_decal.name = "10_Decal"
	layer_decal.z_index = 10
	add_child(layer_decal)

	click_marker = Polygon2D.new()
	var pts := PackedVector2Array()
	for i in range(16):
		var a: float = float(i) * TAU / 16.0
		pts.append(Vector2(cos(a) * 24.0, sin(a) * 10.0))
	click_marker.polygon = pts
	click_marker.color = Color(0.95, 0.82, 0.36, 0.65)
	click_marker.visible = false
	layer_decal.add_child(click_marker)

	var layer_entities := Node2D.new()
	layer_entities.name = "20_Entities"
	layer_entities.z_index = 20
	layer_entities.y_sort_enabled = true
	add_child(layer_entities)

	# Bottom-Center anchored 2.5D props for Y-Sort occlusion
	_add_prop_pillar(layer_entities, "古亭石柱", Vector2(780, 420), Color("#7d786a"), Vector2i(72, 118))
	_add_prop_pillar(layer_entities, "長安指引碑", Vector2(1180, 660), Color("#8a817c"), Vector2i(68, 108))

	player_rig = Node2D.new()
	player_rig.set_script(CharacterRigScript)
	player_rig.position = Vector2(420, 540)
	layer_entities.add_child(player_rig)
	player_rig.setup("player_lead", "劍俠客 (隊伍)", asset_loader.load_sprite_frames("char", "hero_blade", Color("#b83b47")), false, false)

	enemy_rig = Node2D.new()
	enemy_rig.set_script(CharacterRigScript)
	enemy_rig.position = Vector2(1380, 540)
	layer_entities.add_child(enemy_rig)
	enemy_rig.setup("patrol_boss", "巡邏山賊 (5v5)", asset_loader.load_sprite_frames("char", "enemy_bandit_chief", Color("#8c332d")), false, true)

	var layer_vfx := Node2D.new()
	layer_vfx.name = "30_VFX_Overhead"
	layer_vfx.z_index = 30
	add_child(layer_vfx)

	var layer_world_ui := Node2D.new()
	layer_world_ui.name = "40_WorldUI"
	layer_world_ui.z_index = 40
	add_child(layer_world_ui)


func _add_prop_pillar(parent: Node2D, caption: String, pos: Vector2, color: Color, dims: Vector2i) -> Node2D:
	var holder := Node2D.new()
	holder.position = pos
	parent.add_child(holder)

	var spr := Sprite2D.new()
	spr.texture = asset_loader.load_texture_or_fallback("res://assets/art/maps/prop_pillar_%s.png" % caption.md5_text().substr(0, 6), color, dims)
	spr.centered = true
	spr.offset = Vector2(0, -float(dims.y) * 0.5)
	holder.add_child(spr)

	var lbl := Label.new()
	lbl.text = caption
	lbl.position = Vector2(-72, -float(dims.y) - 26)
	lbl.custom_minimum_size = Vector2(144, 24)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 19)
	holder.add_child(lbl)
	return holder


func _build_hud() -> void:
	var canvas := CanvasLayer.new()
	canvas.layer = 10
	add_child(canvas)

	var safe := MarginContainer.new()
	safe.set_script(SafeAreaScript)
	safe.set_anchors_preset(Control.PRESET_FULL_RECT)
	safe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.add_child(safe)

	var root_vbox := VBoxContainer.new()
	root_vbox.set_anchors_preset(Control.PRESET_FULL_RECT)
	root_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	safe.add_child(root_vbox)

	# Top bar
	var top_panel := PanelContainer.new()
	root_vbox.add_child(top_panel)

	var top_hbox := HBoxContainer.new()
	top_hbox.add_theme_constant_override("separation", 16)
	top_panel.add_child(top_hbox)

	status_label = Label.new()
	status_label.text = "2.5D 長安郊外初始化中..."
	status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status_label.add_theme_font_size_override("font_size", 25)
	top_hbox.add_child(status_label)

	toast_label = Label.new()
	toast_label.text = "WASD / 點擊空地尋路（荷塘、涼亭與石柱具遮罩碰撞），靠近山賊進入 2.5D 5v5 戰鬥"
	toast_label.add_theme_font_size_override("font_size", 20)
	toast_label.modulate = Color("#f0c975")
	top_hbox.add_child(toast_label)

	mute_btn = _make_action_button("音效: 開")
	mute_btn.custom_minimum_size = Vector2(140, 68)
	mute_btn.pressed.connect(func():
		if audio_player != null:
			audio_player.toggle_mute()
			_refresh_mute_button()
	)
	top_hbox.add_child(mute_btn)

	# Spacer
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_vbox.add_child(spacer)

	# Bottom bar
	var bottom_hbox := HBoxContainer.new()
	bottom_hbox.add_theme_constant_override("separation", 20)
	bottom_hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_vbox.add_child(bottom_hbox)

	var dpad := GridContainer.new()
	dpad.columns = 3
	dpad.add_theme_constant_override("h_separation", 16)
	dpad.add_theme_constant_override("v_separation", 16)
	bottom_hbox.add_child(dpad)

	dpad.add_child(_make_spacer_box())
	dpad.add_child(_make_dir_button("▲", Vector2(0, -1)))
	dpad.add_child(_make_spacer_box())
	dpad.add_child(_make_dir_button("◀", Vector2(-1, 0)))
	dpad.add_child(_make_dir_button("▼", Vector2(0, 1)))
	dpad.add_child(_make_dir_button("▶", Vector2(1, 0)))

	var mid_spacer := Control.new()
	mid_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom_hbox.add_child(mid_spacer)

	var action_hbox := HBoxContainer.new()
	action_hbox.add_theme_constant_override("separation", 16)
	action_hbox.alignment = BoxContainer.ALIGNMENT_END
	bottom_hbox.add_child(action_hbox)

	var btn_save := _make_action_button("存檔")
	btn_save.pressed.connect(func():
		_play_click()
		save_requested.emit(player_rig.position)
	)
	action_hbox.add_child(btn_save)

	var btn_load := _make_action_button("讀檔")
	btn_load.pressed.connect(func():
		_play_click()
		load_requested.emit()
	)
	action_hbox.add_child(btn_load)

	var btn_reset := _make_action_button("重置")
	btn_reset.pressed.connect(func():
		_play_click()
		reset_save_requested.emit()
	)
	action_hbox.add_child(btn_reset)

	var btn_pet := _make_action_button("召喚獸養成")
	btn_pet.custom_minimum_size = Vector2(180, 96)
	btn_pet.modulate = Color("#f0c975")
	btn_pet.pressed.connect(func():
		_play_click()
		pet_cultivation_requested.emit()
	)
	action_hbox.add_child(btn_pet)

	var btn_battle := _make_action_button("5v5 測試戰鬥")
	btn_battle.custom_minimum_size = Vector2(220, 96)
	btn_battle.pressed.connect(_trigger_battle)
	action_hbox.add_child(btn_battle)


func _refresh_mute_button() -> void:
	if mute_btn != null and audio_player != null:
		mute_btn.text = "音效: 關" if audio_player.is_muted else "音效: 開"


func _play_click() -> void:
	if audio_player != null:
		audio_player.play_sfx("ui", "click")


func _make_spacer_box() -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(96, 96)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


func _make_dir_button(label_text: String, dir: Vector2) -> Button:
	var btn := Button.new()
	btn.text = label_text
	btn.custom_minimum_size = Vector2(96, 96)
	btn.add_theme_font_size_override("font_size", 32)
	btn.button_down.connect(func():
		has_click_target = false
		if click_marker != null:
			click_marker.visible = false
		input_adapter.set_virtual_axis(dir)
	)
	btn.button_up.connect(func():
		input_adapter.set_virtual_axis(Vector2.ZERO)
	)
	return btn


func _make_action_button(label_text: String) -> Button:
	var btn := Button.new()
	btn.text = label_text
	btn.custom_minimum_size = Vector2(130, 96)
	btn.add_theme_font_size_override("font_size", 24)
	return btn


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var target: Vector2 = get_global_mouse_position()
		if asset_loader.is_world_point_walkable(walk_mask, target, WORLD_SIZE, MAP_BOUNDS):
			click_target = target
			has_click_target = true
			if click_marker != null:
				click_marker.position = target
				click_marker.visible = true
		else:
			show_toast("該區域為障礙物（荷塘 / 涼亭 / 石牆），無法通行。")


func _process(delta: float) -> void:
	if not visible or player_rig == null:
		return
	if encounter_cooldown > 0.0:
		encounter_cooldown = maxf(0.0, encounter_cooldown - delta)

	var move_vec: Vector2 = Vector2.ZERO
	var axis: Vector2 = input_adapter.get_move_axis()
	if axis.length_squared() > 0.01:
		has_click_target = false
		if click_marker != null:
			click_marker.visible = false
		move_vec = axis * MOVE_SPEED * delta
	elif has_click_target:
		var diff: Vector2 = click_target - player_rig.position
		if diff.length() <= 10.0:
			has_click_target = false
			if click_marker != null:
				click_marker.visible = false
		else:
			move_vec = diff.normalized() * MOVE_SPEED * delta

	var moved: bool = false
	if move_vec.length_squared() > 0.001:
		var next_pos: Vector2 = player_rig.position
		# Axis-separated walkable-mask collision sliding
		var try_x := Vector2(next_pos.x + move_vec.x, next_pos.y)
		if asset_loader.is_world_point_walkable(walk_mask, try_x, WORLD_SIZE, MAP_BOUNDS):
			next_pos.x = try_x.x
			moved = true
		var try_y := Vector2(next_pos.x, next_pos.y + move_vec.y)
		if asset_loader.is_world_point_walkable(walk_mask, try_y, WORLD_SIZE, MAP_BOUNDS):
			next_pos.y = try_y.y
			moved = true

		player_rig.position = next_pos
		if absf(move_vec.x) > 0.1:
			player_rig.set_facing_left(move_vec.x < 0.0)
		if not moved and has_click_target:
			has_click_target = false
			if click_marker != null:
				click_marker.visible = false

	var desired_state: String = "Move" if moved else "Idle"
	if player_rig.current_state != desired_state:
		player_rig.set_state(desired_state)

	if encounter_cooldown <= 0.0 and enemy_rig != null:
		if player_rig.position.distance_to(enemy_rig.position) <= ENCOUNTER_TRIGGER_DIST:
			_trigger_battle()


func _trigger_battle() -> void:
	_play_click()
	encounter_cooldown = 2.5
	has_click_target = false
	if click_marker != null:
		click_marker.visible = false
	var seed_val: int = 1000 + encounter_counter * 17
	encounter_counter += 1
	battle_requested.emit(seed_val)
