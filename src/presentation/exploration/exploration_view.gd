extends Node2D

signal battle_requested(encounter_id: String, encounter_seed: int)
signal save_requested(map_id: String, pos: Vector2)
signal load_requested()
signal reset_save_requested()
signal pet_cultivation_requested()
signal hero_equip_requested()
signal formation_tower_requested()
signal gem_cultivation_requested()
signal endgame_hub_requested()
signal map_changed(new_map_id: String, spawn_pos: Vector2)
signal npc_talked(npc_id: String)
signal quest_accepted(quest_id: String)
signal quest_turned_in(quest_id: String)
signal chest_opened(chest_id: String)

const InputAdapter = preload("res://src/adapters/input_adapter.gd")
const AssetLoader = preload("res://src/adapters/asset_loader.gd")
const QuestSystem = preload("res://src/core/quest_system.gd")
const WorldEventSystem = preload("res://src/core/world_event_system.gd")
const PathfindingSystem = preload("res://src/core/pathfinding_system.gd")
const EncounterStepSystem = preload("res://src/core/encounter_step_system.gd")
const SeededRng = preload("res://src/core/seeded_rng.gd")
const CharacterRigScript = preload("res://src/presentation/components/character_rig.gd")
const SafeAreaScript = preload("res://src/presentation/ui/safe_area_container.gd")

const MOVE_SPEED := 370.0
const WORLD_SIZE := Vector2(1920.0, 1080.0)
const MAP_BOUNDS := Rect2(120, 140, 1680, 760)
const PORTAL_TRIGGER_DIST := 74.0
const PATROL_TRIGGER_DIST := 86.0
const NPC_INTERACT_DIST := 145.0

var config_repo = null
var input_adapter = InputAdapter.new()
var asset_loader = null
var audio_player = null
var ui_theme: Theme = null
var hud_safe_root: Control = null
var current_save: Dictionary = {}

var current_map_id: String = "map_changan_city"
var current_world_size: Vector2 = Vector2(1920.0, 1080.0)
var current_map_bounds: Rect2 = Rect2(120, 140, 1680, 760)
var walk_mask: Image = null
var nav_grid: Dictionary = {}
var nav_waypoints: Array = []
var step_rng = SeededRng.new(20261222)
var step_state: Dictionary = {"pixel_accum": 0.0, "steps_since_last": 0}
var player_camera: Camera2D = null
var bg_tile_sprites: Array = []
var minimap_backdrop: ColorRect = null
var minimap_canvas: Control = null
var minimap_title: Label = null
var repel_btn: Button = null

var layer_ground: Node2D = null
var layer_decal: Node2D = null
var layer_entities: Node2D = null
var layer_vfx: Node2D = null
var layer_world_ui: Node2D = null

var bg_sprite: Sprite2D = null
var click_marker: Polygon2D = null
var player_rig = null

var active_portals: Array = []
var active_npcs: Array = []
var active_patrols: Array = []
var npc_rigs: Dictionary = {}

var click_target: Vector2 = Vector2.ZERO
var has_click_target: bool = false
var portal_cooldown: float = 0.0
var encounter_cooldown: float = 0.0
var encounter_counter: int = 1

var status_label: Label = null
var tracker_label: Label = null
var toast_label: Label = null
var mute_btn: Button = null
var interact_btn: Button = null

# Modal Overlays (NPC Dialogue + Quests / Boss Multi-Difficulty Selector / World Map Fast-Travel)
var modal_backdrop: ColorRect = null
var modal_title: Label = null
var modal_body: RichTextLabel = null
var modal_buttons: VBoxContainer = null
var active_modal_npc_id: String = ""


func configure_services(p_config_repo, p_asset_loader, p_audio_player, p_ui_theme: Theme = null) -> void:
	config_repo = p_config_repo
	asset_loader = p_asset_loader
	audio_player = p_audio_player
	ui_theme = p_ui_theme
	apply_ui_theme(ui_theme)
	_refresh_mute_button()


func apply_ui_theme(p_theme: Theme) -> void:
	ui_theme = p_theme
	if ui_theme == null:
		return
	if hud_safe_root != null:
		hud_safe_root.theme = ui_theme
	if modal_backdrop != null:
		modal_backdrop.theme = ui_theme


func _ready() -> void:
	if asset_loader == null:
		asset_loader = AssetLoader.new()
	_build_five_layer_scaffold()
	_build_hud()
	_refresh_mute_button()


func apply_save_state(save_data: Dictionary) -> void:
	current_save = save_data
	var p: Dictionary = save_data.get("player", {})
	var target_map: String = str(p.get("map_id", config_repo.default_map_id if config_repo != null else "map_changan_city"))
	if config_repo != null and config_repo.get_map(target_map).is_empty():
		target_map = config_repo.default_map_id
	var px: float = float(p.get("pos_x", 960.0))
	var py: float = float(p.get("pos_y", 620.0))
	load_map(target_map, Vector2(px, py), false)
	_refresh_hud_texts()


func load_map(map_id: String, spawn_pos: Vector2 = Vector2(-1, -1), emit_change: bool = true) -> void:
	if config_repo == null:
		return
	var mcfg: Dictionary = config_repo.get_map(map_id)
	if mcfg.is_empty():
		return

	current_map_id = map_id
	portal_cooldown = 1.2
	encounter_cooldown = 1.2
	has_click_target = false
	if click_marker != null:
		click_marker.visible = false
	_close_modal()

	# Load 2.5D Chunked or Single BG & Walkable Mask
	var ws_arr: Array = mcfg.get("world_size", [1920, 1080])
	current_world_size = Vector2(float(ws_arr[0]), float(ws_arr[1]))
	current_map_bounds = Rect2(96.0, 120.0, current_world_size.x - 192.0, current_world_size.y - 240.0)
	for ts in bg_tile_sprites:
		ts.queue_free()
	bg_tile_sprites.clear()
	var tile_paths: Array = mcfg.get("tile_paths", [])
	if not tile_paths.is_empty():
		bg_sprite.visible = false
		for ty in range(tile_paths.size()):
			var row: Array = tile_paths[ty]
			for tx in range(row.size()):
				var sp := Sprite2D.new()
				sp.centered = false
				sp.position = Vector2(float(tx) * 1920.0, float(ty) * 1080.0)
				sp.texture = asset_loader.load_texture_or_fallback(str(row[tx]), Color("#1b2b27"), Vector2i(1920, 1080))
				layer_ground.add_child(sp)
				bg_tile_sprites.append(sp)
	else:
		bg_sprite.visible = true
		bg_sprite.texture = asset_loader.load_texture_or_fallback(str(mcfg.get("bg_path", "")), Color("#1b2b27"), Vector2i(1920, 1080))

	var mask_path: String = str(mcfg.get("mask_path", ""))
	walk_mask = asset_loader.load_walk_mask(mask_path)
	nav_waypoints.clear()
	_rebuild_nav_grid()
	_update_camera_limits()

	# Switch BGM per map
	if audio_player != null:
		audio_player.play_bgm(str(mcfg.get("bgm_id", "changan")))

	# Clear dynamic entities & decals (preserve click_marker & player_rig)
	for c in layer_decal.get_children():
		if c != click_marker:
			c.queue_free()
	for c in layer_entities.get_children():
		if c != player_rig:
			c.queue_free()
	active_portals.clear()
	active_npcs.clear()
	active_patrols.clear()
	npc_rigs.clear()

	# Spawn Portals on 10_Decal
	for p_cfg in mcfg.get("portals", []):
		var pos_arr: Array = p_cfg.get("pos", [1700, 540])
		var ppos: Vector2 = Vector2(float(pos_arr[0]), float(pos_arr[1]))
		var ring := Polygon2D.new()
		var pts := PackedVector2Array()
		for i in range(20):
			var a: float = float(i) * TAU / 20.0
			pts.append(Vector2(cos(a) * 52.0, sin(a) * 24.0))
		ring.polygon = pts
		var pcol: Color = Color(str(p_cfg.get("color_hex", "#38b6a8")))
		pcol.a = 0.55
		ring.color = pcol
		ring.position = ppos
		layer_decal.add_child(ring)

		var plbl := Label.new()
		plbl.text = str(p_cfg.get("name", "傳送陣"))
		plbl.position = ppos + Vector2(-120, -64)
		plbl.custom_minimum_size = Vector2(240, 28)
		plbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		plbl.add_theme_font_size_override("font_size", 20)
		plbl.modulate = Color("#f0c975")
		layer_decal.add_child(plbl)

		active_portals.append({
			"cfg": p_cfg,
			"pos": ppos
		})

	# Spawn Props on 20_Entities (Y-Sort)
	for pr in mcfg.get("props", []):
		var pa: Array = pr.get("pos", [800, 500])
		_add_prop_pillar(
			layer_entities,
			str(pr.get("name", "石柱")),
			Vector2(float(pa[0]), float(pa[1])),
			Color(str(pr.get("color_hex", "#7d786a"))),
			Vector2i(int(pr.get("w", 72)), int(pr.get("h", 112)))
		)

	# Spawn Interactive 2.5D Treasure Chests on 10_Decal
	for ch_cfg in WorldEventSystem.get_chests_for_map(config_repo, current_map_id):
		var cid: String = str(ch_cfg.get("id", ""))
		var is_open: bool = WorldEventSystem.is_chest_opened(cached_save_data, cid)
		var cpos_arr: Array = ch_cfg.get("pos", [1360, 720])
		var cpos: Vector2 = Vector2(float(cpos_arr[0]), float(cpos_arr[1]))
		var ch_btn := Button.new()
		ch_btn.position = cpos + Vector2(-78, -42)
		ch_btn.custom_minimum_size = Vector2(156, 56)
		ch_btn.add_theme_font_size_override("font_size", 17)
		ch_btn.text = ("✓ " + str(ch_cfg["name"])) if is_open else ("★ " + str(ch_cfg["name"]))
		ch_btn.disabled = is_open
		ch_btn.theme_type_variation = &"PrimaryGoldButton" if not is_open else &"JadeActionButton"
		ch_btn.pressed.connect(func():
			_play_click()
			chest_opened.emit(cid)
		)
		layer_decal.add_child(ch_btn)

	# Spawn Interactive NPCs on 20_Entities (Y-Sort)
	for npc_cfg in mcfg.get("npcs", []):
		var na: Array = npc_cfg.get("pos", [960, 420])
		var npos: Vector2 = Vector2(float(na[0]), float(na[1]))
		var nid: String = str(npc_cfg.get("id", ""))
		var rig := Node2D.new()
		rig.set_script(CharacterRigScript)
		rig.position = npos
		layer_entities.add_child(rig)
		var sf: SpriteFrames = asset_loader.load_sprite_frames("char", str(npc_cfg.get("art_id", "npc_li_shimin")), Color("#d9a441"))
		rig.setup(nid, str(npc_cfg.get("name", nid)), sf, true, bool(npc_cfg.get("face_left", false)))
		rig.update_bars(100, 100, 100, 100, "")
		rig.set_battle_bars_visible(false)
		rig.rig_clicked.connect(_on_npc_clicked)
		npc_rigs[nid] = rig
		active_npcs.append({"cfg": npc_cfg, "pos": npos, "rig": rig})

	# Spawn Patrol Enemies on 20_Entities (Y-Sort)
	for pat_cfg in mcfg.get("patrols", []):
		var epos_a: Array = pat_cfg.get("pos", [1340, 540])
		var epos: Vector2 = Vector2(float(epos_a[0]), float(epos_a[1]))
		var erig := Node2D.new()
		erig.set_script(CharacterRigScript)
		erig.position = epos
		layer_entities.add_child(erig)
		var esf: SpriteFrames = asset_loader.load_sprite_frames("char", str(pat_cfg.get("art_id", "enemy_bandit_chief")), Color("#8c332d"))
		erig.setup(str(pat_cfg.get("id", "patrol")), str(pat_cfg.get("name", "巡邏敵軍")), esf, true, true)
		erig.set_battle_bars_visible(false)
		var enc_id: String = str(pat_cfg.get("encounter_id", "enc_wild_patrol"))
		erig.rig_clicked.connect(func(_id): _trigger_encounter(enc_id))
		active_patrols.append({"cfg": pat_cfg, "pos": epos, "rig": erig})

	# Position player safely on walkable terrain
	var def_sp: Array = mcfg.get("default_spawn", [960, 620])
	var desired: Vector2 = spawn_pos if spawn_pos.x >= 0.0 else Vector2(float(def_sp[0]), float(def_sp[1]))
	if not asset_loader.is_world_point_walkable(walk_mask, desired, current_world_size, current_map_bounds):
		desired = Vector2(float(def_sp[0]), float(def_sp[1]))
	player_rig.position = desired
	player_rig.set_state("Idle")

	_refresh_npc_markers()
	_refresh_hud_texts()
	if emit_change:
		map_changed.emit(current_map_id, desired)


func refresh_quest_ui(save_data: Dictionary) -> void:
	current_save = save_data
	_refresh_npc_markers()
	_refresh_hud_texts()
	if modal_backdrop != null and modal_backdrop.visible and active_modal_npc_id != "":
		var ncfg: Dictionary = config_repo.get_npc(active_modal_npc_id)
		if not ncfg.is_empty():
			_open_npc_modal(ncfg)


func show_toast(msg: String) -> void:
	if toast_label != null:
		toast_label.text = msg


func _refresh_npc_markers() -> void:
	if config_repo == null or current_save.is_empty():
		return
	var qstate: Dictionary = current_save.get("quests", {})
	for item in active_npcs:
		var ncfg: Dictionary = item["cfg"]
		var nid: String = str(ncfg.get("id", ""))
		var rig = item["rig"]
		var marker: String = QuestSystem.get_npc_marker(nid, qstate, config_repo)
		if str(ncfg.get("service", "")) == "boss_challenge":
			marker = "[BOSS]"
		elif str(ncfg.get("service", "")) == "hero_equip":
			marker = "[鍛造]"
		elif str(ncfg.get("service", "")) == "pet_cultivation":
			marker = "[御獸]"
		rig.update_bars(100, 100, 100, 100, marker)


func _refresh_hud_texts() -> void:
	if status_label == null or current_save.is_empty():
		return
	var p: Dictionary = current_save.get("player", {})
	var flags: Dictionary = current_save.get("world_flags", {})
	var map_name: String = str(config_repo.get_map(current_map_id).get("name", current_map_id)) if config_repo != null else current_map_id
	status_label.text = "【%s】%s Lv.%d | 經驗 %d | 銀兩 %d | 勝場 %d" % [
		map_name,
		str(p.get("name", "少俠")),
		int(p.get("level", 30)),
		int(p.get("exp", 0)),
		int(p.get("gold", 0)),
		int(flags.get("battles_won", 0))
	]
	if tracker_label != null and config_repo != null:
		tracker_label.text = QuestSystem.get_active_tracker_summary(current_save.get("quests", {}), config_repo)


func _build_five_layer_scaffold() -> void:
	layer_ground = Node2D.new()
	layer_ground.name = "00_Ground"
	layer_ground.z_index = 0
	add_child(layer_ground)

	bg_sprite = Sprite2D.new()
	bg_sprite.centered = false
	layer_ground.add_child(bg_sprite)

	layer_decal = Node2D.new()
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

	layer_entities = Node2D.new()
	layer_entities.name = "20_Entities"
	layer_entities.z_index = 20
	layer_entities.y_sort_enabled = true
	add_child(layer_entities)

	player_rig = Node2D.new()
	player_rig.set_script(CharacterRigScript)
	player_rig.position = Vector2(960, 620)
	layer_entities.add_child(player_rig)
	player_rig.setup("player_lead", "劍俠客 (隊伍)", asset_loader.load_sprite_frames("char", "hero_blade", Color("#b83b47")), false, false)
	player_camera = Camera2D.new()
	player_camera.enabled = true
	player_camera.position_smoothing_enabled = true
	player_camera.position_smoothing_speed = 7.0
	player_rig.add_child(player_camera)

	layer_vfx = Node2D.new()
	layer_vfx.name = "30_VFX_Overhead"
	layer_vfx.z_index = 30
	add_child(layer_vfx)

	layer_world_ui = Node2D.new()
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
	hud_safe_root = safe
	if ui_theme != null:
		safe.theme = ui_theme
	safe.set_script(SafeAreaScript)
	safe.set_anchors_preset(Control.PRESET_FULL_RECT)
	safe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.add_child(safe)

	var root_vbox := VBoxContainer.new()
	root_vbox.set_anchors_preset(Control.PRESET_FULL_RECT)
	root_vbox.add_theme_constant_override("separation", 8)
	root_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	safe.add_child(root_vbox)

	# Top status + map/quest buttons
	var top_panel := PanelContainer.new()
	root_vbox.add_child(top_panel)

	var top_vbox := VBoxContainer.new()
	top_vbox.add_theme_constant_override("separation", 4)
	top_panel.add_child(top_vbox)

	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 12)
	top_vbox.add_child(top_row)

	status_label = Label.new()
	status_label.text = "世界載入中..."
	status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status_label.add_theme_font_size_override("font_size", 24)
	top_row.add_child(status_label)

	var btn_minimap := Button.new()
	btn_minimap.text = "小地圖 (Tab)"
	btn_minimap.custom_minimum_size = Vector2(156, 68)
	btn_minimap.add_theme_font_size_override("font_size", 19)
	btn_minimap.theme_type_variation = &"JadeActionButton"
	btn_minimap.pressed.connect(_toggle_minimap_modal)
	top_row.add_child(btn_minimap)

	repel_btn = Button.new()
	repel_btn.text = "攝妖香"
	repel_btn.custom_minimum_size = Vector2(138, 68)
	repel_btn.add_theme_font_size_override("font_size", 19)
	repel_btn.theme_type_variation = &"JadeActionButton"
	repel_btn.pressed.connect(_on_use_repel_incense)
	top_row.add_child(repel_btn)

	var btn_world_map := Button.new()
	btn_world_map.text = "世界傳送"
	btn_world_map.custom_minimum_size = Vector2(146, 68)
	btn_world_map.add_theme_font_size_override("font_size", 21)
	btn_world_map.theme_type_variation = &"JadeActionButton"
	btn_world_map.pressed.connect(_open_world_map_modal)
	top_row.add_child(btn_world_map)

	var btn_tower := Button.new()
	btn_tower.text = "陣法 / 大雁塔"
	btn_tower.custom_minimum_size = Vector2(168, 68)
	btn_tower.add_theme_font_size_override("font_size", 20)
	btn_tower.theme_type_variation = &"PrimaryGoldButton"
	btn_tower.pressed.connect(func():
		_play_click()
		formation_tower_requested.emit()
	)
	top_row.add_child(btn_tower)

	var btn_gem_cult := Button.new()
	btn_gem_cult.text = "寶石 / 修煉"
	btn_gem_cult.custom_minimum_size = Vector2(158, 68)
	btn_gem_cult.add_theme_font_size_override("font_size", 20)
	btn_gem_cult.theme_type_variation = &"JadeActionButton"
	btn_gem_cult.pressed.connect(func():
		_play_click()
		gem_cultivation_requested.emit()
	)
	top_row.add_child(btn_gem_cult)

	var btn_endgame := Button.new()
	btn_endgame.text = "副本 / 地煞"
	btn_endgame.custom_minimum_size = Vector2(158, 68)
	btn_endgame.add_theme_font_size_override("font_size", 20)
	btn_endgame.theme_type_variation = &"PrimaryGoldButton"
	btn_endgame.pressed.connect(func():
		_play_click()
		endgame_hub_requested.emit()
	)
	top_row.add_child(btn_endgame)

	var btn_quest_log := Button.new()
	btn_quest_log.text = "任務日誌"
	btn_quest_log.custom_minimum_size = Vector2(146, 68)
	btn_quest_log.add_theme_font_size_override("font_size", 21)
	btn_quest_log.theme_type_variation = &"PrimaryGoldButton"
	btn_quest_log.pressed.connect(_open_quest_log_modal)
	top_row.add_child(btn_quest_log)

	mute_btn = Button.new()
	mute_btn.text = "音效: 開"
	mute_btn.custom_minimum_size = Vector2(130, 68)
	mute_btn.add_theme_font_size_override("font_size", 21)
	mute_btn.pressed.connect(func():
		if audio_player != null:
			audio_player.toggle_mute()
			_refresh_mute_button()
	)
	top_row.add_child(mute_btn)

	var sub_row := HBoxContainer.new()
	sub_row.add_theme_constant_override("separation", 16)
	top_vbox.add_child(sub_row)

	tracker_label = Label.new()
	tracker_label.text = ""
	tracker_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tracker_label.add_theme_font_size_override("font_size", 19)
	tracker_label.modulate = Color("#98c379")
	sub_row.add_child(tracker_label)

	toast_label = Label.new()
	toast_label.text = "點擊 NPC 對話接任務，走入光圈或點「世界傳送」切換地圖"
	toast_label.add_theme_font_size_override("font_size", 19)
	toast_label.modulate = Color("#f0c975")
	sub_row.add_child(toast_label)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_vbox.add_child(spacer)

	# Bottom bar (D-pad left + Mobile/PC Action Bar right)
	var bottom_hbox := HBoxContainer.new()
	bottom_hbox.add_theme_constant_override("separation", 16)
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

	interact_btn = _make_action_button("對話 / 互動")
	interact_btn.custom_minimum_size = Vector2(166, 96)
	interact_btn.theme_type_variation = &"PrimaryGoldButton"
	interact_btn.visible = false
	interact_btn.pressed.connect(_interact_with_nearest_npc)
	action_hbox.add_child(interact_btn)

	var btn_save := _make_action_button("存檔")
	btn_save.pressed.connect(func():
		_play_click()
		save_requested.emit(current_map_id, player_rig.position)
	)
	action_hbox.add_child(btn_save)

	var btn_load := _make_action_button("讀檔")
	btn_load.pressed.connect(func():
		_play_click()
		load_requested.emit()
	)
	action_hbox.add_child(btn_load)

	var btn_hero := _make_action_button("角色與裝備")
	btn_hero.custom_minimum_size = Vector2(166, 96)
	btn_hero.theme_type_variation = &"JadeActionButton"
	btn_hero.pressed.connect(func():
		_play_click()
		hero_equip_requested.emit()
	)
	action_hbox.add_child(btn_hero)

	var btn_pet := _make_action_button("召喚獸養成")
	btn_pet.custom_minimum_size = Vector2(166, 96)
	btn_pet.theme_type_variation = &"PrimaryGoldButton"
	btn_pet.pressed.connect(func():
		_play_click()
		pet_cultivation_requested.emit()
	)
	action_hbox.add_child(btn_pet)

	var btn_reset := _make_action_button("重置")
	btn_reset.theme_type_variation = &"CrimsonDangerButton"
	btn_reset.pressed.connect(func():
		_play_click()
		reset_save_requested.emit()
	)
	action_hbox.add_child(btn_reset)

	# Modal Backdrop (Dialogue / Quests / Boss Difficulty / Fast-Travel)
	modal_backdrop = ColorRect.new()
	if ui_theme != null:
		modal_backdrop.theme = ui_theme
	modal_backdrop.visible = false
	modal_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	modal_backdrop.color = Color(0.02, 0.03, 0.06, 0.72)
	canvas.add_child(modal_backdrop)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	modal_backdrop.add_child(center)

	var panel := PanelContainer.new()
	panel.theme_type_variation = &"ScrollModalPanel"
	panel.custom_minimum_size = Vector2(880, 580)
	center.add_child(panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 28)
	margin.add_theme_constant_override("margin_right", 28)
	margin.add_theme_constant_override("margin_top", 24)
	margin.add_theme_constant_override("margin_bottom", 24)
	panel.add_child(margin)

	var mv := VBoxContainer.new()
	mv.add_theme_constant_override("separation", 16)
	margin.add_child(mv)

	modal_title = Label.new()
	modal_title.add_theme_font_size_override("font_size", 28)
	modal_title.modulate = Color("#f0c975")
	mv.add_child(modal_title)

	modal_body = RichTextLabel.new()
	modal_body.bbcode_enabled = true
	modal_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	modal_body.add_theme_font_size_override("normal_font_size", 21)
	mv.add_child(modal_body)

	var btn_scroll := ScrollContainer.new()
	btn_scroll.custom_minimum_size = Vector2(0, 260)
	mv.add_child(btn_scroll)

	modal_buttons = VBoxContainer.new()
	modal_buttons.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	modal_buttons.add_theme_constant_override("separation", 12)
	btn_scroll.add_child(modal_buttons)


func _clear_modal_buttons() -> void:
	for c in modal_buttons.get_children():
		c.queue_free()


func _add_modal_button(text_val: String, tint: Color, callback: Callable) -> void:
	var btn := Button.new()
	btn.text = text_val
	btn.custom_minimum_size = Vector2(0, 82)
	btn.add_theme_font_size_override("font_size", 21)
	btn.modulate = tint
	btn.pressed.connect(callback)
	modal_buttons.add_child(btn)


func _close_modal() -> void:
	active_modal_npc_id = ""
	if modal_backdrop != null:
		modal_backdrop.visible = false


func _on_npc_clicked(npc_id: String) -> void:
	if not visible or config_repo == null:
		return
	var ncfg: Dictionary = config_repo.get_npc(npc_id)
	if ncfg.is_empty():
		return
	_play_click()
	has_click_target = false
	npc_talked.emit(npc_id)
	_open_npc_modal(ncfg)


func _open_npc_modal(ncfg: Dictionary) -> void:
	var nid: String = str(ncfg.get("id", ""))
	active_modal_npc_id = nid
	modal_title.text = str(ncfg.get("name", nid))
	_clear_modal_buttons()

	var service: String = str(ncfg.get("service", "quest"))
	var lines: Array = [str(ncfg.get("greeting", ""))]

	if service == "boss_challenge":
		lines.append("")
		lines.append("[color=#e06c75]請選擇九幽秘境首領難度（首通額外贈送大量銀兩）：[/color]")
		var cleared: Array = current_save.get("boss_first_clears", [])
		for beid in ncfg.get("boss_encounters", []):
			var enc: Dictionary = config_repo.get_encounter(str(beid))
			if enc.is_empty():
				continue
			var first_tag: String = " [已首通]" if cleared.has(str(beid)) else " [首通 +%d銀]" % int(enc.get("first_clear_gold", 0))
			var trait_tag: String = "封印免疫" if bool(enc.get("boss_control_immune", false)) else "控制遞減 %d%%" % int(round(float(enc.get("boss_control_diminishing", 0.0)) * 100.0))
			lines.append("• [b]%s[/b]（推薦 Lv.%d | %s）%s" % [str(enc["name"]), int(enc["recommended_level"]), trait_tag, first_tag])
			var tint: Color = Color("#98c379") if str(enc["difficulty"]) == "normal" else (Color("#e5c07b") if str(enc["difficulty"]) == "hard" else Color("#e06c75"))
			_add_modal_button("挑戰 %s（推薦 Lv.%d）" % [str(enc["name"]), int(enc["recommended_level"])], tint, func():
				_close_modal()
				_trigger_encounter(str(beid))
			)
	else:
		var qstate: Dictionary = current_save.get("quests", {})
		var qinfo: Dictionary = QuestSystem.get_npc_quests(nid, qstate, config_repo)

		for qid in qinfo["turn_in"]:
			var q: Dictionary = config_repo.get_quest(str(qid))
			lines.append("
[color=#98c379]✓ 可交付任務：%s[/color]" % str(q["title"]))
			_add_modal_button("交付任務：%s（領取獎勵）" % str(q["title"]), Color("#98c379"), func():
				quest_turned_in.emit(str(qid))
			)

		for qid in qinfo["available"]:
			var q: Dictionary = config_repo.get_quest(str(qid))
			lines.append("
[color=#f0c975]! 可接取：%s[/color] — %s" % [str(q["title"]), str(q["description"])])
			_add_modal_button("接取任務：%s" % str(q["title"]), Color("#f0c975"), func():
				quest_accepted.emit(str(qid))
			)

		for qid in qinfo["in_progress"]:
			var q: Dictionary = config_repo.get_quest(str(qid))
			lines.append("
[color=#61afef]進行中：%s[/color]
%s" % [str(q["title"]), QuestSystem.format_quest_objectives_text(str(qid), qstate, config_repo)])

		if service == "hero_equip":
			_add_modal_button("打開「角色加點與 6 部位裝備打造」", Color("#61afef"), func():
				_close_modal()
				hero_equip_requested.emit()
			)
		elif service == "pet_cultivation":
			_add_modal_button("打開「召喚獸洗煉 / 打書 / 合寵」", Color("#f0c975"), func():
				_close_modal()
				pet_cultivation_requested.emit()
			)

	modal_body.text = "
".join(lines)
	_add_modal_button("關閉對話", Color.WHITE, _close_modal)
	modal_backdrop.visible = true


func _open_world_map_modal() -> void:
	if config_repo == null:
		return
	_play_click()
	active_modal_npc_id = ""
	modal_title.text = "夢幻三界大世界地圖（10 大經典區域快速傳送）"
	var opened_cnt: int = cached_save_data.get("opened_chests", []).size()
	var total_cnt: int = config_repo.get_all_chests().size()
	modal_body.text = "世界航路：長安主城 ➔ 長安郊外 ➔ 九幽秘境 / 東海龍宮 ➔ 陰曹地府 ➔ 火焰山秘境
秘寶寶箱探索進度：%d / %d（點擊下方區域節點立刻傳送）" % [opened_cnt, total_cnt]
	_clear_modal_buttons()

	var ordered_maps: Array = [
		"map_changan_city",
		"map_jianye_city",
		"map_aolai_country",
		"map_changan_outskirts",
		"map_boss_sanctum",
		"map_dragon_palace",
		"map_huaguo_mountain",
		"map_underworld",
		"map_flaming_mountain",
		"map_heavenly_palace"
	]
	for mid in ordered_maps:
		var mcfg: Dictionary = config_repo.get_map(str(mid))
		if mcfg.is_empty():
			continue
		var is_here: bool = (str(mid) == current_map_id)
		var rec_lv: int = int(mcfg.get("recommended_level", 1))
		var ch_list: Array = WorldEventSystem.get_chests_for_map(config_repo, str(mid))
		var ch_unopened: int = 0
		for ch in ch_list:
			if not WorldEventSystem.is_chest_opened(cached_save_data, str(ch["id"])):
				ch_unopened += 1
		var ch_tag: String = (" [★寶箱未開]" if ch_unopened > 0 else " [✓寶箱已領]") if not ch_list.is_empty() else ""
		var label_txt: String = "[Lv.%d] %s — %s%s%s" % [rec_lv, str(mcfg["name"]), str(mcfg["subtitle"]), ch_tag, " 【目前所在】" if is_here else ""]
		var tint: Color = Color("#7f848e") if is_here else Color("#38b6a8")
		_add_modal_button(label_txt, tint, func():
			_close_modal()
			if not is_here:
				if audio_player != null:
					audio_player.play_sfx("portal", "warp")
				load_map(str(mid), Vector2(-1, -1), true)
		)
	_add_modal_button("關閉大地圖", Color.WHITE, _close_modal)
	modal_backdrop.visible = true


func _open_quest_log_modal() -> void:
	if config_repo == null:
		return
	_play_click()
	active_modal_npc_id = ""
	modal_title.text = "主線與日常任務日誌"
	_clear_modal_buttons()

	var qstate: Dictionary = current_save.get("quests", {})
	var lines: Array = []
	var active: Dictionary = qstate.get("active", {})
	if active.is_empty():
		lines.append("[color=#f0c975]目前沒有進行中的任務。請前往「長安主城」找李將軍接取主線與日常任務！[/color]")
	else:
		lines.append("[b]進行中任務：[/b]")
		for qid in active.keys():
			var q: Dictionary = config_repo.get_quest(str(qid))
			var ready: bool = QuestSystem.is_quest_ready_to_turn_in(str(qid), qstate, config_repo)
			var status_str: String = " [color=#98c379]【已達成，請回報交付】[/color]" if ready else ""
			lines.append("
[b]%s[/b]%s
%s
%s" % [
				str(q["title"]), status_str, str(q["description"]),
				QuestSystem.format_quest_objectives_text(str(qid), qstate, config_repo)
			])

	var done: Array = qstate.get("completed", [])
	var daily_done: Array = qstate.get("daily_completed_today", [])
	lines.append("
[color=#7f848e]已完成主線：%d 個 | 今日已完成日常：%d 個[/color]" % [done.size(), daily_done.size()])
	modal_body.text = "
".join(lines)
	_add_modal_button("關閉任務日誌", Color.WHITE, _close_modal)
	modal_backdrop.visible = true


func _interact_with_nearest_npc() -> void:
	var best_npc = _find_nearest_npc()
	if best_npc != null:
		_on_npc_clicked(str(best_npc["cfg"]["id"]))


func _find_nearest_npc():
	if player_rig == null:
		return null
	var best = null
	var best_d: float = NPC_INTERACT_DIST
	for item in active_npcs:
		var d: float = player_rig.position.distance_to(item["pos"])
		if d <= best_d:
			best_d = d
			best = item
	return best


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
	btn.custom_minimum_size = Vector2(124, 96)
	btn.add_theme_font_size_override("font_size", 22)
	return btn


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if modal_backdrop != null and modal_backdrop.visible:
		if event.is_action_pressed("cancel_back"):
			_close_modal()
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_TAB:
		_toggle_minimap_modal()
		return
	if minimap_backdrop != null and minimap_backdrop.visible:
		if event.is_action_pressed("cancel_back"):
			minimap_backdrop.visible = false
		return
	if event.is_action_pressed("confirm_interact"):
		_interact_with_nearest_npc()
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var target: Vector2 = get_global_mouse_position()
		if asset_loader.is_world_point_walkable(walk_mask, target, current_world_size, current_map_bounds):
			_start_astar_move_to(target)
			if click_marker != null:
				click_marker.position = target
				click_marker.visible = true
		else:
			show_toast("該區域為障礙物（建築 / 荷塘 / 裂谷 / 城牆），無法通行。")


func _process(delta: float) -> void:
	if not visible or player_rig == null:
		return
	if modal_backdrop != null and modal_backdrop.visible:
		return
	if portal_cooldown > 0.0:
		portal_cooldown = maxf(0.0, portal_cooldown - delta)
	if encounter_cooldown > 0.0:
		encounter_cooldown = maxf(0.0, encounter_cooldown - delta)

	var move_vec: Vector2 = Vector2.ZERO
	var axis: Vector2 = input_adapter.get_move_axis()
	if axis.length_squared() > 0.01:
		has_click_target = false
		nav_waypoints.clear()
		if click_marker != null:
			click_marker.visible = false
		move_vec = axis * MOVE_SPEED * delta
	elif not nav_waypoints.is_empty():
		var wp: Vector2 = nav_waypoints[0]
		var diff: Vector2 = wp - player_rig.position
		if diff.length() <= 16.0:
			nav_waypoints.remove_at(0)
			if nav_waypoints.is_empty():
				has_click_target = false
				if click_marker != null:
					click_marker.visible = false
		else:
			move_vec = diff.normalized() * MOVE_SPEED * delta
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
		var prev_pos: Vector2 = player_rig.position
		var try_x := Vector2(next_pos.x + move_vec.x, next_pos.y)
		if asset_loader.is_world_point_walkable(walk_mask, try_x, current_world_size, current_map_bounds):
			next_pos.x = try_x.x
			moved = true
		var try_y := Vector2(next_pos.x, next_pos.y + move_vec.y)
		if asset_loader.is_world_point_walkable(walk_mask, try_y, current_world_size, current_map_bounds):
			next_pos.y = try_y.y
			moved = true
		player_rig.position = next_pos
		if moved:
			_update_coord_and_random_encounter(prev_pos.distance_to(next_pos))
		if absf(move_vec.x) > 0.1:
			player_rig.set_facing_left(move_vec.x < 0.0)
		if not moved and has_click_target:
			has_click_target = false
			if click_marker != null:
				click_marker.visible = false

	var desired_state: String = "Move" if moved else "Idle"
	if player_rig.current_state != desired_state:
		player_rig.set_state(desired_state)

	# Show contextual interact button when near any NPC
	var near_npc = _find_nearest_npc()
	if interact_btn != null:
		interact_btn.visible = near_npc != null
		if near_npc != null:
			interact_btn.text = "對話：" + str(near_npc["cfg"]["name"]).substr(0, 4)

	# Check 2.5D Portals
	if portal_cooldown <= 0.0:
		for p_item in active_portals:
			if player_rig.position.distance_to(p_item["pos"]) <= PORTAL_TRIGGER_DIST:
				var pcfg: Dictionary = p_item["cfg"]
				var tmid: String = str(pcfg.get("target_map_id", ""))
				var tsp: Array = pcfg.get("target_spawn", [960, 620])
				if audio_player != null:
					audio_player.play_sfx("portal", "warp")
				load_map(tmid, Vector2(float(tsp[0]), float(tsp[1])), true)
				return

	# Check Patrol Enemies
	if encounter_cooldown <= 0.0:
		for pat in active_patrols:
			if player_rig.position.distance_to(pat["pos"]) <= PATROL_TRIGGER_DIST:
				_trigger_encounter(str(pat["cfg"].get("encounter_id", "enc_wild_patrol")))
				return


func _trigger_encounter(encounter_id: String) -> void:
	_play_click()
	encounter_cooldown = 2.5
	has_click_target = false
	if click_marker != null:
		click_marker.visible = false
	var seed_val: int = 1000 + encounter_counter * 17
	encounter_counter += 1
	battle_requested.emit(encounter_id, seed_val)


func _update_camera_limits() -> void:
	if player_camera == null:
		return
	player_camera.limit_left = 0
	player_camera.limit_top = 0
	player_camera.limit_right = int(current_world_size.x)
	player_camera.limit_bottom = int(current_world_size.y)


func _rebuild_nav_grid() -> void:
	var cols: int = maxi(16, int(round(current_world_size.x / PathfindingSystem.CELL_WORLD_SIZE)))
	var rows: int = maxi(9, int(round(current_world_size.y / PathfindingSystem.CELL_WORLD_SIZE)))
	nav_grid = PathfindingSystem.build_grid(cols, rows, func(gx: int, gy: int):
		var wp: Vector2 = PathfindingSystem.cell_to_world(Vector2i(gx, gy), current_world_size, cols, rows)
		return asset_loader.is_world_point_walkable(walk_mask, wp, current_world_size, current_map_bounds)
	)


func _start_astar_move_to(target_world: Vector2) -> void:
	if nav_grid.is_empty():
		click_target = target_world
		has_click_target = true
		return
	var cols: int = int(nav_grid["cols"])
	var rows: int = int(nav_grid["rows"])
	var s_cell: Vector2i = PathfindingSystem.world_to_cell(player_rig.position, current_world_size, cols, rows)
	var g_cell: Vector2i = PathfindingSystem.world_to_cell(target_world, current_world_size, cols, rows)
	var cell_path: Array = PathfindingSystem.find_path(nav_grid, s_cell, g_cell)
	nav_waypoints.clear()
	for c in cell_path:
		nav_waypoints.append(PathfindingSystem.cell_to_world(c, current_world_size, cols, rows))
	if not nav_waypoints.is_empty():
		nav_waypoints[nav_waypoints.size() - 1] = target_world
	has_click_target = true
	click_target = target_world
	if click_marker != null:
		click_marker.position = target_world
		click_marker.visible = true


func _update_coord_and_random_encounter(dist_px: float) -> void:
	if status_label != null and config_repo != null:
		var mname: String = str(config_repo.get_map(current_map_id).get("name", current_map_id))
		var cx: int = int(floor(player_rig.position.x / 16.0))
		var cy: int = int(floor(player_rig.position.y / 16.0))
		var r_left: int = int(current_save.get("player", {}).get("repel_steps", 0))
		var r_tag: String = (" | 攝妖香:%d步" % r_left) if r_left > 0 else ""
		status_label.text = "%s [%d, %d]%s" % [mname, cx, cy, r_tag]
	if encounter_cooldown <= 0.0 and config_repo != null:
		var mcfg: Dictionary = config_repo.get_map(current_map_id)
		var res: Dictionary = EncounterStepSystem.evaluate_step(step_state, dist_px, mcfg, current_save, step_rng)
		if bool(res.get("triggered", false)):
			nav_waypoints.clear()
			has_click_target = false
			show_toast("野外暗雷遇敵！迎戰中...")
			_trigger_encounter(str(res["encounter_id"]))


func _on_use_repel_incense() -> void:
	_play_click()
	var res: Dictionary = EncounterStepSystem.use_repel_incense(current_save)
	if bool(res.get("ok", false)):
		show_toast("已點燃【攝妖香】（剩餘保護 %d 步，背包餘 %d 支）" % [int(res["repel_steps"]), int(res["remaining_items"])])
	else:
		show_toast(str(res.get("error", "")))


func _toggle_minimap_modal() -> void:
	_play_click()
	if minimap_backdrop == null:
		_build_minimap_modal()
	minimap_backdrop.visible = not minimap_backdrop.visible
	if minimap_backdrop.visible:
		_refresh_minimap_markers()


func _build_minimap_modal() -> void:
	minimap_backdrop = ColorRect.new()
	minimap_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	minimap_backdrop.color = Color(0.03, 0.04, 0.07, 0.72)
	minimap_backdrop.visible = false
	hud_safe_root.add_child(minimap_backdrop)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(960, 620)
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.offset_left = -480
	panel.offset_right = 480
	panel.offset_top = -310
	panel.offset_bottom = 310
	minimap_backdrop.add_child(panel)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	panel.add_child(v)

	var top := HBoxContainer.new()
	v.add_child(top)
	minimap_title = Label.new()
	minimap_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	minimap_title.add_theme_font_size_override("font_size", 22)
	top.add_child(minimap_title)

	var close_b := Button.new()
	close_b.text = "關閉 (Tab)"
	close_b.custom_minimum_size = Vector2(140, 56)
	close_b.pressed.connect(func(): minimap_backdrop.visible = false)
	top.add_child(close_b)

	minimap_canvas = Control.new()
	minimap_canvas.custom_minimum_size = Vector2(920, 518)
	minimap_canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	minimap_canvas.gui_input.connect(_on_minimap_gui_input)
	v.add_child(minimap_canvas)


func _refresh_minimap_markers() -> void:
	if minimap_canvas == null or config_repo == null:
		return
	for c in minimap_canvas.get_children():
		c.queue_free()
	var mcfg: Dictionary = config_repo.get_map(current_map_id)
	minimap_title.text = "小地圖：%s（%dx%d）— 點擊任意位置自動 A* 尋路前往" % [str(mcfg.get("name", "")), int(current_world_size.x), int(current_world_size.y)]

	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color("#1b2631")
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	minimap_canvas.add_child(bg)

	var mw: float = 920.0
	var mh: float = 518.0
	for p in active_portals:
		_add_minimap_dot(p["pos"], mw, mh, Color("#38e5ff"), "傳")
	for n in active_npcs:
		_add_minimap_dot(n["pos"], mw, mh, Color("#ffe599"), str(n["cfg"]["name"]).substr(0, 2))
	if player_rig != null:
		_add_minimap_dot(player_rig.position, mw, mh, Color("#ff6b6b"), "我")


func _add_minimap_dot(wpos: Vector2, mw: float, mh: float, col: Color, txt: String) -> void:
	var sx: float = clampf(wpos.x / maxf(1.0, current_world_size.x) * mw, 8.0, mw - 24.0)
	var sy: float = clampf(wpos.y / maxf(1.0, current_world_size.y) * mh, 8.0, mh - 24.0)
	var lbl := Label.new()
	lbl.position = Vector2(sx - 12.0, sy - 12.0)
	lbl.text = "●" + txt
	lbl.modulate = col
	lbl.add_theme_font_size_override("font_size", 15)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	minimap_canvas.add_child(lbl)


func _on_minimap_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var local_p: Vector2 = event.position
		var sz: Vector2 = minimap_canvas.size
		if sz.x > 1.0 and sz.y > 1.0:
			var target_w := Vector2(
				clampf(local_p.x / sz.x * current_world_size.x, 64.0, current_world_size.x - 64.0),
				clampf(local_p.y / sz.y * current_world_size.y, 64.0, current_world_size.y - 64.0)
			)
			minimap_backdrop.visible = false
			_start_astar_move_to(target_w)
			show_toast("小地圖自動尋路前往 [%d, %d]" % [int(floor(target_w.x / 16.0)), int(floor(target_w.y / 16.0))])
