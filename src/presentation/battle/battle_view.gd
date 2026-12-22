extends Control

signal battle_finished(outcome: String, rewards: Dictionary, encounter_id: String, consumed_items: Dictionary, tower_floor: int)

const BattleEngine = preload("res://src/core/battle_engine.gd")
const BattleModels = preload("res://src/core/battle_models.gd")
const AssetLoader = preload("res://src/adapters/asset_loader.gd")
const CharacterRigScript = preload("res://src/presentation/components/character_rig.gd")
const FloatingTextPoolScript = preload("res://src/presentation/components/floating_text_pool.gd")
const VfxPoolScript = preload("res://src/presentation/components/vfx_pool.gd")
const SafeAreaScript = preload("res://src/presentation/ui/safe_area_container.gd")

const ARENA_BG_PATH := "res://assets/art/maps/map_battle_arena_bg.png"
const HIT_STOP_NORMAL := 0.045
const HIT_STOP_CRIT := 0.090

const ENEMY_FORMATION: Array = [
	Vector2(310, 470),
	Vector2(455, 420),
	Vector2(600, 370),
	Vector2(390, 595),
	Vector2(555, 535)
]
const PLAYER_FORMATION: Array = [
	Vector2(1260, 575),
	Vector2(1410, 520),
	Vector2(1560, 465),
	Vector2(1350, 710),
	Vector2(1515, 650)
]

var config_repo = null
var asset_loader = null
var audio_player = null
var engine = null

var speed_mult: float = 1.0
var is_playing_events: bool = false
var current_actor_index: int = 0
var active_player_actors: Array = []
var selected_skill_id: String = "sk_basic_attack"
var selected_item_id: String = ""
var selected_target_id: String = ""
var active_pet_species_id: String = "pet_flame_beast"
var current_encounter_id: String = "enc_wild_patrol"
var current_tower_floor: int = 0
var formation_banner_label: Label = null
var acting_unit_id: String = ""

var battle_stage: Node2D = null
var entities_layer: Node2D = null
var vfx_layer: Node2D = null
var vfx_pool = null
var floating_pool = null
var unit_rigs: Dictionary = {}

var header_label: Label = null
var turn_order_bar: HBoxContainer = null
var speed_btn: Button = null
var mute_btn: Button = null
var log_panel: PanelContainer = null
var log_box: RichTextLabel = null
var tooltip_label: Label = null
var skill_bar: HBoxContainer = null
var item_picker_bar: HBoxContainer = null
var result_overlay: Control = null
var result_label: Label = null


func configure_services(p_asset_loader, p_audio_player) -> void:
	asset_loader = p_asset_loader
	audio_player = p_audio_player
	_refresh_mute_button()


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	if asset_loader == null:
		asset_loader = AssetLoader.new()
	_build_stage()
	_build_ui()
	_refresh_mute_button()


func start_encounter(p_config_repo, seed_value: int, player_level: int = 30, active_pet_data: Dictionary = {}, hero_states: Array = [], equipment_bag: Array = [], p_encounter_id: String = "enc_wild_patrol", p_inventory: Dictionary = {}, player_formation_id: String = "form_none", tower_floor: int = 0, cultivation_state: Dictionary = {}, party_ids: Array = []) -> void:
	config_repo = p_config_repo
	engine = BattleEngine.new(config_repo)
	is_playing_events = false
	acting_unit_id = ""
	selected_item_id = ""
	current_encounter_id = p_encounter_id
	current_tower_floor = tower_floor
	active_pet_species_id = str(active_pet_data.get("species_id", "pet_flame_beast"))
	if result_overlay != null:
		result_overlay.visible = false
	if item_picker_bar != null:
		item_picker_bar.visible = false
	if log_box != null:
		log_box.clear()

	var init_events: Array = []
	var enc_title: String = "5v5 戰鬥"
	if tower_floor > 0:
		init_events = engine.start_tower_floor(tower_floor, seed_value, active_pet_data, hero_states, equipment_bag, p_inventory, player_formation_id, cultivation_state, party_ids)
		enc_title = "大雁塔 第 %d 層" % tower_floor
	else:
		var enc_cfg: Dictionary = config_repo.get_encounter(p_encounter_id)
		init_events = engine.start_encounter_by_id(p_encounter_id, seed_value, active_pet_data, hero_states, equipment_bag, p_inventory, player_formation_id, cultivation_state, party_ids)
		enc_title = str(enc_cfg.get("name", "5v5 戰鬥"))
	_rebuild_unit_rigs()
	_refresh_turn_order_bar()
	if formation_banner_label != null:
		formation_banner_label.text = str(engine.formation_matchup.get("summary", ""))
	_append_log("[color=#f0c975]=== %s（Seed: %d）===[/color]" % [enc_title, seed_value])
	await _play_event_queue(init_events)
	_begin_player_command_selection()


func _build_stage() -> void:
	battle_stage = Node2D.new()
	battle_stage.name = "BattleStage25D"
	add_child(battle_stage)

	var bg_layer := Node2D.new()
	bg_layer.name = "00_Ground"
	bg_layer.z_index = 0
	battle_stage.add_child(bg_layer)

	var bg_spr := Sprite2D.new()
	bg_spr.centered = false
	bg_spr.texture = asset_loader.load_texture_or_fallback(ARENA_BG_PATH, Color("#182030"), Vector2i(1920, 1080))
	bg_layer.add_child(bg_spr)

	var decal_layer := Node2D.new()
	decal_layer.name = "10_Decal"
	decal_layer.z_index = 10
	battle_stage.add_child(decal_layer)

	entities_layer = Node2D.new()
	entities_layer.name = "20_Entities"
	entities_layer.z_index = 20
	entities_layer.y_sort_enabled = true
	battle_stage.add_child(entities_layer)

	vfx_layer = Node2D.new()
	vfx_layer.name = "30_VFX_Overhead"
	vfx_layer.z_index = 30
	battle_stage.add_child(vfx_layer)

	vfx_pool = Node2D.new()
	vfx_pool.name = "VfxPool"
	vfx_pool.set_script(VfxPoolScript)
	vfx_layer.add_child(vfx_pool)

	floating_pool = Node2D.new()
	floating_pool.name = "FloatingTextPool"
	floating_pool.set_script(FloatingTextPoolScript)
	vfx_layer.add_child(floating_pool)


func _build_ui() -> void:
	var hud_safe := MarginContainer.new()
	hud_safe.set_script(SafeAreaScript)
	hud_safe.set_anchors_preset(Control.PRESET_FULL_RECT)
	hud_safe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(hud_safe)

	var root_vbox := VBoxContainer.new()
	root_vbox.set_anchors_preset(Control.PRESET_FULL_RECT)
	root_vbox.add_theme_constant_override("separation", 8)
	root_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_safe.add_child(root_vbox)

	# Top HUD Bar
	var top_bar := HBoxContainer.new()
	top_bar.add_theme_constant_override("separation", 12)
	root_vbox.add_child(top_bar)

	var header_panel := PanelContainer.new()
	header_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_bar.add_child(header_panel)

	header_label = Label.new()
	header_label.text = "回合 1 | 請下達指令"
	header_label.add_theme_font_size_override("font_size", 24)
	header_panel.add_child(header_label)

	var log_toggle := Button.new()
	log_toggle.text = "戰報"
	log_toggle.custom_minimum_size = Vector2(116, 86)
	log_toggle.add_theme_font_size_override("font_size", 21)
	log_toggle.pressed.connect(func():
		_play_sfx("ui", "click")
		if log_panel != null:
			log_panel.visible = not log_panel.visible
	)
	top_bar.add_child(log_toggle)

	mute_btn = Button.new()
	mute_btn.text = "音效: 開"
	mute_btn.custom_minimum_size = Vector2(126, 86)
	mute_btn.add_theme_font_size_override("font_size", 21)
	mute_btn.pressed.connect(func():
		if audio_player != null:
			audio_player.toggle_mute()
			_refresh_mute_button()
	)
	top_bar.add_child(mute_btn)

	speed_btn = Button.new()
	speed_btn.text = "倍速: 1x"
	speed_btn.custom_minimum_size = Vector2(140, 86)
	speed_btn.add_theme_font_size_override("font_size", 21)
	speed_btn.pressed.connect(_cycle_speed)
	top_bar.add_child(speed_btn)

	var auto_btn := Button.new()
	auto_btn.theme_type_variation = &"JadeActionButton"
	auto_btn.text = "本回合自動"
	auto_btn.custom_minimum_size = Vector2(166, 86)
	auto_btn.add_theme_font_size_override("font_size", 21)
	auto_btn.pressed.connect(_on_auto_round_pressed)
	top_bar.add_child(auto_btn)

	# Formation Matchup Banner
	formation_banner_label = Label.new()
	formation_banner_label.text = ""
	formation_banner_label.add_theme_font_size_override("font_size", 19)
	formation_banner_label.modulate = Color("#ffe599")
	root_vbox.add_child(formation_banner_label)

	# Turn Order Preview Strip (行動條／本回合出手順序預覽)
	var order_panel := PanelContainer.new()
	order_panel.modulate = Color(1.0, 1.0, 1.0, 0.90)
	root_vbox.add_child(order_panel)

	var order_scroll := ScrollContainer.new()
	order_scroll.custom_minimum_size = Vector2(0, 48)
	order_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	order_panel.add_child(order_scroll)

	turn_order_bar = HBoxContainer.new()
	turn_order_bar.add_theme_constant_override("separation", 8)
	order_scroll.add_child(turn_order_bar)

	# Middle open viewport area + collapsible combat log
	var mid_row := HBoxContainer.new()
	mid_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	mid_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_vbox.add_child(mid_row)

	var left_spacer := Control.new()
	left_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mid_row.add_child(left_spacer)

	log_panel = PanelContainer.new()
	log_panel.custom_minimum_size = Vector2(460, 0)
	log_panel.modulate = Color(1.0, 1.0, 1.0, 0.88)
	log_panel.visible = false
	mid_row.add_child(log_panel)

	log_box = RichTextLabel.new()
	log_box.bbcode_enabled = true
	log_box.scroll_following = true
	log_box.add_theme_font_size_override("normal_font_size", 19)
	log_panel.add_child(log_box)

	# Consumable Item Picker Bar (hidden until "道具" tapped)
	item_picker_bar = HBoxContainer.new()
	item_picker_bar.visible = false
	item_picker_bar.add_theme_constant_override("separation", 14)
	root_vbox.add_child(item_picker_bar)

	# Bottom Tooltip + Touch Command Bar
	var tip_panel := PanelContainer.new()
	root_vbox.add_child(tip_panel)

	tooltip_label = Label.new()
	tooltip_label.text = "提示：上方行動條顯示本回合出手順序；點選技能或「道具」並點選場上目標，再點「確認出手」。"
	tooltip_label.add_theme_font_size_override("font_size", 20)
	tooltip_label.modulate = Color("#98c379")
	tip_panel.add_child(tooltip_label)

	skill_bar = HBoxContainer.new()
	skill_bar.add_theme_constant_override("separation", 14)
	root_vbox.add_child(skill_bar)

	# Result Overlay
	var modal_backdrop := ColorRect.new()
	modal_backdrop.visible = false
	modal_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	modal_backdrop.color = Color(0.0, 0.0, 0.0, 0.65)
	add_child(modal_backdrop)
	result_overlay = modal_backdrop

	var center_box := CenterContainer.new()
	center_box.set_anchors_preset(Control.PRESET_FULL_RECT)
	modal_backdrop.add_child(center_box)

	var modal_panel := PanelContainer.new()
	modal_panel.theme_type_variation = &"ScrollModalPanel"
	modal_panel.custom_minimum_size = Vector2(720, 380)
	center_box.add_child(modal_panel)

	var modal_margin := MarginContainer.new()
	modal_margin.add_theme_constant_override("margin_left", 28)
	modal_margin.add_theme_constant_override("margin_right", 28)
	modal_margin.add_theme_constant_override("margin_top", 24)
	modal_margin.add_theme_constant_override("margin_bottom", 24)
	modal_panel.add_child(modal_margin)

	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 20)
	modal_margin.add_child(rv)

	result_label = Label.new()
	result_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	result_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	result_label.add_theme_font_size_override("font_size", 26)
	result_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rv.add_child(result_label)

	var close_btn := Button.new()
	close_btn.theme_type_variation = &"PrimaryGoldButton"
	close_btn.text = "返回探索地圖"
	close_btn.custom_minimum_size = Vector2(260, 96)
	close_btn.add_theme_font_size_override("font_size", 26)
	close_btn.pressed.connect(func():
		_play_sfx("ui", "click")
		result_overlay.visible = false
		battle_finished.emit(engine.outcome, engine.last_rewards, current_encounter_id, engine.consumed_items.duplicate(true), current_tower_floor)
	)
	rv.add_child(close_btn)


func _refresh_turn_order_bar() -> void:
	if turn_order_bar == null or engine == null:
		return
	for c in turn_order_bar.get_children():
		c.queue_free()

	var title_lbl := Label.new()
	title_lbl.text = "出手序:"
	title_lbl.add_theme_font_size_override("font_size", 18)
	title_lbl.modulate = Color("#f0c975")
	turn_order_bar.add_child(title_lbl)

	var preview: Array = engine.get_turn_order_preview()
	for i in range(preview.size()):
		var entry: Dictionary = preview[i]
		var eid: String = str(entry["instance_id"])
		var is_player: bool = str(entry["team"]) == "player"
		var is_boss: bool = bool(entry.get("is_boss", false))
		var acted: bool = bool(entry.get("has_acted", false))
		var is_now: bool = (eid == acting_unit_id)

		var badge := Button.new()
		badge.disabled = true
		badge.custom_minimum_size = Vector2(138, 42)
		badge.add_theme_font_size_override("font_size", 16)
		var tag: String = "我" if is_player else ("王" if is_boss else "敵")
		var now_mark: String = "▶" if is_now else ("%d." % (i + 1))
		badge.text = "%s[%s]%s(%d)" % [now_mark, tag, str(entry["name"]).substr(0, 3), int(entry["speed"])]
		if is_now:
			badge.theme_type_variation = &"TurnOrderBadgeActive"
		elif acted:
			badge.theme_type_variation = &"TurnOrderBadgeActed"
		elif is_player:
			badge.theme_type_variation = &"TurnOrderBadgePlayer"
		elif is_boss:
			badge.theme_type_variation = &"TurnOrderBadgeBoss"
		else:
			badge.theme_type_variation = &"TurnOrderBadgeEnemy"
		turn_order_bar.add_child(badge)


func _rebuild_unit_rigs() -> void:
	for c in entities_layer.get_children():
		c.queue_free()
	unit_rigs.clear()

	var enemy_idx: int = 0
	var player_idx: int = 0
	for u in engine.units:
		var rig := Node2D.new()
		rig.set_script(CharacterRigScript)
		var slot_pos := Vector2(960, 540)
		var face_left: bool = false
		if u.team == "enemy":
			slot_pos = ENEMY_FORMATION[mini(enemy_idx, ENEMY_FORMATION.size() - 1)]
			enemy_idx += 1
			face_left = false
		else:
			slot_pos = PLAYER_FORMATION[mini(player_idx, PLAYER_FORMATION.size() - 1)]
			player_idx += 1
			face_left = true

		rig.position = slot_pos
		rig.home_position = slot_pos
		entities_layer.add_child(rig)

		var is_pet_unit: bool = u.role.begins_with("pet_") or u.template_id.begins_with("pet_")
		var art_cat: String = "pet" if is_pet_unit else "char"
		var art_id: String = active_pet_species_id if (is_pet_unit and u.team == "player") else u.template_id
		var sf: SpriteFrames = asset_loader.load_sprite_frames(art_cat, art_id, Color(u.color_hex))

		rig.setup(u.instance_id, "%s Lv.%d" % [u.name, u.level], sf, true, face_left)
		rig.set_speed_multiplier(speed_mult)
		rig.rig_clicked.connect(_on_rig_clicked)
		unit_rigs[u.instance_id] = rig

	_refresh_all_rigs()


func _refresh_all_rigs() -> void:
	if engine == null:
		return
	var current_actor_id: String = ""
	if current_actor_index < active_player_actors.size() and not is_playing_events:
		current_actor_id = active_player_actors[current_actor_index].instance_id

	for u in engine.units:
		if not unit_rigs.has(u.instance_id):
			continue
		var rig = unit_rigs[u.instance_id]
		var tags: Array = []
		for b in u.buffs:
			tags.append("%s(%d)" % [b.name.substr(0, 2), b.remaining_turns])
		rig.update_bars(u.hp, u.max_hp, u.mp, u.max_mp, " ".join(tags))
		rig.update_sp_bar(u.sp, u.max_sp, u.team == "player")
		if u.instance_id == selected_target_id and u.is_alive():
			rig.set_highlight("target")
		elif u.instance_id == current_actor_id and u.is_alive():
			rig.set_highlight("active")
		else:
			rig.set_highlight("none")


func _begin_player_command_selection() -> void:
	if engine == null or engine.outcome != "ongoing":
		return
	acting_unit_id = ""
	active_player_actors = engine.get_living_units_by_team("player")
	current_actor_index = 0
	_refresh_turn_order_bar()
	_prompt_current_actor()


func _prompt_current_actor() -> void:
	if current_actor_index >= active_player_actors.size():
		if item_picker_bar != null:
			item_picker_bar.visible = false
		_run_round_execution(false)
		return

	var actor = active_player_actors[current_actor_index]
	selected_skill_id = "sk_basic_attack"
	selected_item_id = ""
	if item_picker_bar != null:
		item_picker_bar.visible = false
	var living_enemies: Array = engine.get_living_units_by_team("enemy")
	selected_target_id = living_enemies[0].instance_id if not living_enemies.is_empty() else actor.instance_id
	header_label.text = "回合 %d | 當前指令：%s (%d/%d) | 憤怒 SP：%d/%d" % [
		engine.round_number, actor.name, current_actor_index + 1, active_player_actors.size(), actor.sp, actor.max_sp
	]
	_rebuild_skill_bar(actor)
	_refresh_all_rigs()


func _rebuild_skill_bar(actor) -> void:
	for c in skill_bar.get_children():
		c.queue_free()

	for sid in actor.skills:
		var skill_id: String = str(sid)
		var scfg: Dictionary = config_repo.get_skill(skill_id)
		var check: Dictionary = engine.can_use_skill(actor, skill_id)
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(120, 96)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.add_theme_font_size_override("font_size", 21)
		var is_stunt: bool = bool(scfg.get("is_stunt", false))
		if is_stunt:
			var sp_need: int = actor.get_effective_sp_cost(int(ceil(float(scfg.get("cost_value", 0.0)))))
			btn.text = "[特技]%s (%dSP)" % [str(scfg.get("name", skill_id)), sp_need]
			btn.theme_type_variation = &"PrimaryGoldButton"
		else:
			btn.text = str(scfg.get("name", skill_id))
		btn.disabled = not bool(check.get("ok", false))
		btn.mouse_entered.connect(func(): _show_skill_info(scfg, check))
		btn.pressed.connect(func():
			_play_sfx("ui", "click")
			selected_item_id = ""
			if item_picker_bar != null:
				item_picker_bar.visible = false
			selected_skill_id = skill_id
			_show_skill_info(scfg, check)
			_auto_pick_default_target(actor, scfg)
			_refresh_all_rigs()
		)
		skill_bar.add_child(btn)

	# Consumable Items Button (金創藥 / 歸元丹)
	var item_btn := Button.new()
	item_btn.text = "道具"
	item_btn.custom_minimum_size = Vector2(118, 96)
	item_btn.add_theme_font_size_override("font_size", 22)
	item_btn.theme_type_variation = &"JadeActionButton"
	item_btn.pressed.connect(func():
		_play_sfx("ui", "click")
		_toggle_item_picker(actor)
	)
	skill_bar.add_child(item_btn)

	var confirm_btn := Button.new()
	confirm_btn.text = "確認出手"
	confirm_btn.custom_minimum_size = Vector2(160, 96)
	confirm_btn.add_theme_font_size_override("font_size", 23)
	confirm_btn.theme_type_variation = &"PrimaryGoldButton"
	confirm_btn.pressed.connect(_confirm_current_actor_command)
	skill_bar.add_child(confirm_btn)

	var escape_btn := Button.new()
	escape_btn.text = "逃跑"
	escape_btn.custom_minimum_size = Vector2(116, 96)
	escape_btn.add_theme_font_size_override("font_size", 22)
	escape_btn.theme_type_variation = &"CrimsonDangerButton"
	escape_btn.pressed.connect(func():
		_play_sfx("ui", "click")
		engine.submit_player_command(BattleModels.BattleCommand.make(actor.instance_id, "sk_defend", actor.instance_id, true))
		current_actor_index += 1
		_prompt_current_actor()
	)
	skill_bar.add_child(escape_btn)


func _toggle_item_picker(actor) -> void:
	if item_picker_bar == null:
		return
	item_picker_bar.visible = not item_picker_bar.visible
	if not item_picker_bar.visible:
		return
	for c in item_picker_bar.get_children():
		c.queue_free()

	var usable: Array = engine.get_usable_battle_items()
	for u_item in usable:
		var iid: String = str(u_item["item_id"])
		var avail: int = int(u_item["available"])
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(220, 82)
		btn.add_theme_font_size_override("font_size", 20)
		btn.text = "%s（剩餘 %d）" % [str(u_item["name"]), avail]
		btn.disabled = avail <= 0
		btn.modulate = Color("#7bed9f") if str(u_item["effect_type"]) == "heal_hp" else Color("#61afef")
		btn.pressed.connect(func():
			_play_sfx("ui", "click")
			selected_item_id = iid
			tooltip_label.text = "已選道具【%s】：%s（請點選己方隊友或直接按「確認出手」）" % [str(u_item["name"]), str(u_item["description"])]
			_auto_pick_best_item_ally(str(u_item["effect_type"]), actor)
			_refresh_all_rigs()
		)
		item_picker_bar.add_child(btn)


func _auto_pick_best_item_ally(effect_type: String, fallback_actor) -> void:
	var allies: Array = engine.get_living_units_by_team("player")
	if allies.is_empty():
		selected_target_id = fallback_actor.instance_id
		return
	var best = allies[0]
	for al in allies:
		if effect_type == "heal_mp":
			var r_al: float = float(al.mp) / maxf(1.0, float(al.max_mp))
			var r_best: float = float(best.mp) / maxf(1.0, float(best.max_mp))
			if r_al < r_best:
				best = al
		elif al.hp_ratio() < best.hp_ratio():
			best = al
	selected_target_id = best.instance_id


func _show_skill_info(scfg: Dictionary, check: Dictionary) -> void:
	var reason: String = "" if bool(check.get("ok", false)) else " 【不可用：%s】" % str(check.get("reason", ""))
	tooltip_label.text = "%s：%s%s" % [str(scfg.get("name", "")), str(scfg.get("description", "")), reason]


func _auto_pick_default_target(actor, scfg: Dictionary) -> void:
	var ttype: String = str(scfg.get("target_type", "single_enemy"))
	if ttype == "self":
		selected_target_id = actor.instance_id
	elif ttype == "single_ally" or ttype == "multi_ally":
		var allies: Array = engine.get_living_units_by_team("player")
		if not allies.is_empty():
			selected_target_id = allies[0].instance_id
	else:
		var enemies: Array = engine.get_living_units_by_team("enemy")
		if not enemies.is_empty():
			selected_target_id = enemies[0].instance_id


func _on_rig_clicked(unit_id: String) -> void:
	if is_playing_events or engine == null:
		return
	var u = engine.unit_map.get(unit_id, null)
	if u == null or not u.is_alive():
		return
	_play_sfx("ui", "click")
	selected_target_id = unit_id
	tooltip_label.text = "已鎖定目標：%s（HP %d/%d | MP %d/%d | 速 %d）" % [u.name, u.hp, u.max_hp, u.mp, u.max_mp, u.speed]
	_refresh_all_rigs()


func _confirm_current_actor_command() -> void:
	if is_playing_events or current_actor_index >= active_player_actors.size():
		return
	_play_sfx("ui", "click")
	var actor = active_player_actors[current_actor_index]
	if selected_item_id != "":
		engine.submit_player_command(BattleModels.BattleCommand.make_item(actor.instance_id, selected_item_id, selected_target_id))
	else:
		engine.submit_player_command(BattleModels.BattleCommand.make(actor.instance_id, selected_skill_id, selected_target_id))
	current_actor_index += 1
	_prompt_current_actor()


func _on_auto_round_pressed() -> void:
	if is_playing_events or engine == null or engine.outcome != "ongoing":
		return
	_play_sfx("ui", "click")
	if item_picker_bar != null:
		item_picker_bar.visible = false
	_run_round_execution(true)


func _run_round_execution(auto_fill: bool) -> void:
	is_playing_events = true
	for c in skill_bar.get_children():
		if c is Button:
			c.disabled = true
	_refresh_all_rigs()
	var events: Array = engine.execute_round(auto_fill)
	await _play_event_queue(events)
	is_playing_events = false
	if engine.outcome == "ongoing":
		_begin_player_command_selection()


func _play_event_queue(events: Array) -> void:
	var idx: int = 0
	while idx < events.size():
		var ev: Dictionary = events[idx]
		var etype: String = str(ev.get("type", ""))
		if etype == "action_start":
			var sub_events: Array = []
			var j: int = idx + 1
			while j < events.size():
				var nt: String = str(events[j].get("type", ""))
				if nt in ["damage", "heal", "cleanse", "item_used", "buff_applied", "seal_resisted", "seal_immune", "unit_died", "counter_triggered"]:
					sub_events.append(events[j])
					j += 1
				else:
					break
			await _choreograph_action(ev, sub_events)
			idx = j
			continue

		await _handle_standalone_event(ev)
		idx += 1


func _choreograph_action(start_ev: Dictionary, sub_events: Array) -> void:
	var actor_id: String = str(start_ev.get("actor_id", ""))
	var skill_id: String = str(start_ev.get("skill_id", "sk_basic_attack"))
	var scfg: Dictionary = config_repo.get_skill(skill_id)
	var category: String = "item" if skill_id == "__item__" else str(scfg.get("category", "physical"))
	var target_ids: Array = start_ev.get("target_ids", [])

	acting_unit_id = actor_id
	_refresh_turn_order_bar()

	var rtag: String = "【反擊】" if bool(start_ev.get("is_reaction", false)) else ""
	_append_log("%s[b]%s[/b] %s" % [rtag, str(start_ev.get("actor_name", "")), str(start_ev.get("skill_name", ""))])

	var actor_rig = unit_rigs.get(actor_id, null)
	if actor_rig == null:
		_dispatch_impact_events(sub_events, category, null)
		return

	if skill_id == "sk_defend":
		actor_rig.set_state("Defend")
		_play_sfx("ui", "click")
		vfx_pool.spawn_vfx(actor_rig.position, "buff", speed_mult)
		_dispatch_impact_events(sub_events, "buff", actor_rig)
		await get_tree().create_timer(0.24 / speed_mult).timeout
		return

	var primary_target_rig = unit_rigs.get(str(target_ids[0]), null) if not target_ids.is_empty() else null

	# Melee physical attacks dash forward in 2.5D space
	var did_dash: bool = false
	if category == "physical" and primary_target_rig != null and primary_target_rig != actor_rig:
		var approach_offset := Vector2(110, 26) if actor_rig.home_position.x > primary_target_rig.home_position.x else Vector2(-110, -26)
		actor_rig.start_dash_to(primary_target_rig.home_position + approach_offset, 0.22)
		await actor_rig.on_action_complete
		did_dash = true

	var action_state: String = "Attack" if category == "physical" else "Cast"
	if action_state == "Cast" and category != "item":
		_play_sfx("combat", "cast")

	var impact_handler := func(_rid: String):
		_dispatch_impact_events(sub_events, category, actor_rig)

	actor_rig.on_hit_point.connect(impact_handler, CONNECT_ONE_SHOT)
	actor_rig.set_state(action_state)
	await actor_rig.on_action_complete

	if did_dash and not actor_rig.is_dead:
		actor_rig.start_dash_to(actor_rig.home_position, 0.20)
		await actor_rig.on_action_complete

	if not actor_rig.is_dead:
		actor_rig.set_state("BattleIdle")
	_refresh_all_rigs()
	_refresh_turn_order_bar()


func _dispatch_impact_events(sub_events: Array, category: String, actor_rig) -> void:
	var shook: bool = false
	var applied_hit_stop: bool = false

	for ev in sub_events:
		var etype: String = str(ev.get("type", ""))
		var tid: String = str(ev.get("target_id", ""))
		var trig = unit_rigs.get(tid, null)
		var pop_pos: Vector2 = trig.position if trig != null else Vector2(960, 520)

		match etype:
			"cleanse":
				_append_log("  -> %s [color=#7bed9f]淨化了 %d 項異常狀態![/color]" % [str(ev.get("target_name", "")), int(ev.get("removed", 0))])
				floating_pool.spawn_text(pop_pos, "淨化!", "buff", speed_mult)
			"damage":
				var amt: int = int(ev.get("amount", 0))
				var crit: bool = bool(ev.get("is_crit", false))
				var crit_str: String = " [color=#ff6b6b]暴擊![/color]" if crit else ""
				_append_log("  -> %s 受到 [color=#e06c75]%d[/color] 點傷害%s" % [str(ev.get("target_name", "")), amt, crit_str])
				floating_pool.spawn_text(pop_pos, ("暴擊 -%d!" % amt) if crit else ("-%d" % amt), "crit" if crit else "damage", speed_mult)
				var vfx_style: String = "crit" if crit else ("magic" if category == "magic" else "slash")
				vfx_pool.spawn_vfx(pop_pos, vfx_style, speed_mult)
				_play_sfx("combat", "crit" if crit else "hit")
				if trig != null and not trig.is_dead:
					trig.set_state("Hit")
				# Hit-Stop impact freeze on physical or crit impacts (scaled safely by speed_mult)
				if not applied_hit_stop and (crit or category == "physical"):
					applied_hit_stop = true
					var hs_dur: float = (HIT_STOP_CRIT if crit else HIT_STOP_NORMAL) / maxf(1.0, speed_mult)
					if actor_rig != null:
						actor_rig.apply_hit_stop(hs_dur)
					if trig != null:
						trig.apply_hit_stop(hs_dur)
				if not shook:
					shook = true
					_trigger_stage_shake(12.0 if crit else 5.5)
			"heal":
				var hamt: int = int(ev.get("amount", 0))
				_append_log("  -> %s 恢復 [color=#98c379]%d[/color] 點氣血" % [str(ev.get("target_name", "")), hamt])
				floating_pool.spawn_text(pop_pos, "+%d HP" % hamt, "heal", speed_mult)
				vfx_pool.spawn_vfx(pop_pos, "heal", speed_mult)
				_play_sfx("combat", "heal")
			"item_used":
				var iamt: int = int(ev.get("amount", 0))
				var is_mp: bool = str(ev.get("effect_type", "heal_hp")) == "heal_mp"
				var unit_lbl: String = "法力" if is_mp else "氣血"
				_append_log("  -> %s 服用【%s】恢復 [color=%s]%d[/color] 點%s" % [
					str(ev.get("target_name", "")), str(ev.get("item_name", "")),
					"#61afef" if is_mp else "#98c379", iamt, unit_lbl
				])
				floating_pool.spawn_text(pop_pos, ("+%d MP" if is_mp else "+%d HP") % iamt, "buff" if is_mp else "heal", speed_mult)
				vfx_pool.spawn_vfx(pop_pos, "item", speed_mult)
				_play_sfx("combat", "item")
			"buff_applied":
				var bname: String = str(ev.get("buff_name", ""))
				_append_log("  -> %s 獲得【%s】(%d 回合)" % [str(ev.get("target_name", "")), bname, int(ev.get("duration", 1))])
				var is_seal: bool = str(ev.get("buff_id", "")) == "buff_mind_seal"
				floating_pool.spawn_text(pop_pos, bname, "seal" if is_seal else "buff", speed_mult)
				vfx_pool.spawn_vfx(pop_pos, "seal" if is_seal else "buff", speed_mult)
				if is_seal:
					_play_sfx("combat", "seal")
			"seal_resisted":
				_append_log("  -> %s 抵抗了封印！" % str(ev.get("target_name", "")))
				floating_pool.spawn_text(pop_pos, "抵抗!", "seal", speed_mult)
			"seal_immune":
				_append_log("  -> [color=#f0c975]%s 免疫封印控制！[/color]" % str(ev.get("target_name", "")))
				floating_pool.spawn_text(pop_pos, "封印免疫!", "buff", speed_mult)
				vfx_pool.spawn_vfx(pop_pos, "buff", speed_mult)
			"counter_triggered":
				_append_log("  [color=#e5c07b]%s 觸發反震反擊！[/color]" % str(ev.get("actor_name", "")))
			"unit_died":
				_append_log("  [color=#be5046]%s 倒地退場！[/color]" % str(ev.get("target_name", "")))
				if trig != null:
					trig.is_dead = true
					trig.set_state("Die")
	_refresh_all_rigs()


func _handle_standalone_event(ev: Dictionary) -> void:
	var etype: String = str(ev.get("type", ""))
	var tid: String = str(ev.get("target_id", ""))
	var trig = unit_rigs.get(tid, null)
	var pop_pos: Vector2 = trig.position if trig != null else Vector2(960, 520)

	match etype:
		"formation_clash":
			_append_log("[color=#ffe599]%s[/color]" % str(ev.get("summary", "")))
		"round_start":
			acting_unit_id = ""
			_append_log("
[color=#61afef]--- 第 %d 回合 ---[/color]" % int(ev.get("round", 1)))
			_refresh_turn_order_bar()
		"action_blocked":
			var arig = unit_rigs.get(str(ev.get("actor_id", "")), null)
			var apos: Vector2 = arig.position if arig != null else Vector2(960, 520)
			_append_log("[color=#c678dd]%s 因「%s」無法行動！[/color]" % [str(ev.get("actor_name", "")), str(ev.get("reason", ""))])
			floating_pool.spawn_text(apos, "無法行動", "seal", speed_mult)
			await get_tree().create_timer(0.24 / speed_mult).timeout
		"dot_damage":
			var amt: int = int(ev.get("amount", 0))
			_append_log("  [毒傷] %s 受到 %s %d 點傷害" % [str(ev.get("target_name", "")), str(ev.get("buff_name", "")), amt])
			floating_pool.spawn_text(pop_pos, "-%d" % amt, "dot", speed_mult)
			await get_tree().create_timer(0.20 / speed_mult).timeout
		"hot_heal":
			var hamt: int = int(ev.get("amount", 0))
			_append_log("  [回春] %s 恢復 %d 點氣血" % [str(ev.get("target_name", "")), hamt])
			floating_pool.spawn_text(pop_pos, "+%d" % hamt, "heal", speed_mult)
			vfx_pool.spawn_vfx(pop_pos, "heal", speed_mult)
			await get_tree().create_timer(0.20 / speed_mult).timeout
		"unit_died":
			_append_log("  [color=#be5046]%s 倒地退場！[/color]" % str(ev.get("target_name", "")))
			if trig != null:
				trig.is_dead = true
				trig.set_state("Die")
		"escape_attempt":
			var ok_txt: String = "成功撤離！" if bool(ev.get("success", false)) else "逃跑失敗！"
			_append_log("%s 嘗試逃跑：%s" % [str(ev.get("actor_name", "")), ok_txt])
			await get_tree().create_timer(0.25 / speed_mult).timeout
		"battle_end":
			if str(ev.get("outcome", "")) == "victory":
				_play_sfx("combat", "victory")
				for u in engine.units:
					if u.team == "player" and u.is_alive() and unit_rigs.has(u.instance_id):
						unit_rigs[u.instance_id].set_state("Victory")
			_show_battle_result(ev)
	_refresh_all_rigs()


func _trigger_stage_shake(magnitude: float) -> void:
	if battle_stage == null:
		return
	var tw = create_tween()
	tw.tween_property(battle_stage, "position", Vector2(magnitude, -magnitude * 0.5), 0.04 / speed_mult)
	tw.tween_property(battle_stage, "position", Vector2(-magnitude * 0.7, magnitude * 0.4), 0.04 / speed_mult)
	tw.tween_property(battle_stage, "position", Vector2.ZERO, 0.05 / speed_mult)


func _show_battle_result(ev: Dictionary) -> void:
	var out: String = str(ev.get("outcome", "draw"))
	var rewards: Dictionary = ev.get("rewards", {})
	var lines: Array = []
	if out == "victory":
		lines.append("【戰鬥勝利】共歷時 %d 回合" % int(ev.get("rounds", 1)))
		lines.append("獲得經驗：%d | 銀兩：%d" % [int(rewards.get("exp", 0)), int(rewards.get("gold", 0))])
		for it in rewards.get("items", []):
			lines.append("戰利品：%s x%d" % [str(it.get("name", "")), int(it.get("qty", 1))])
	elif out == "escaped":
		lines.append("【成功脫離戰鬥】")
	elif out == "defeat":
		lines.append("【戰鬥失利】隊伍已撤回修整")
	else:
		lines.append("【平手結束】已達回合上限")
	result_label.text = "
".join(lines)
	result_overlay.visible = true


func _cycle_speed() -> void:
	_play_sfx("ui", "click")
	if is_equal_approx(speed_mult, 1.0):
		speed_mult = 2.0
	elif is_equal_approx(speed_mult, 2.0):
		speed_mult = 3.0
	else:
		speed_mult = 1.0
	speed_btn.text = "倍速: %dx" % int(speed_mult)
	for rig in unit_rigs.values():
		rig.set_speed_multiplier(speed_mult)


func _refresh_mute_button() -> void:
	if mute_btn != null and audio_player != null:
		mute_btn.text = "音效: 關" if audio_player.is_muted else "音效: 開"


func _play_sfx(cat: String, sfx_name: String) -> void:
	if audio_player != null:
		audio_player.play_sfx(cat, sfx_name)


func _append_log(line: String) -> void:
	if log_box != null:
		log_box.append_text(line + "
")
