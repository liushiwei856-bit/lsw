extends Control

const ConfigRepository = preload("res://src/config/config_repository.gd")
const SaveStorage = preload("res://src/adapters/save_storage.gd")
const AssetLoader = preload("res://src/adapters/asset_loader.gd")
const AudioPlayerScript = preload("res://src/adapters/audio_player.gd")
const XianxiaTheme = preload("res://src/presentation/ui/xianxia_theme.gd")
const HeroStatCalculator = preload("res://src/core/hero_stat_calculator.gd")
const QuestSystem = preload("res://src/core/quest_system.gd")
const TowerSystem = preload("res://src/core/tower_system.gd")
const PartySystem = preload("res://src/core/party_system.gd")
const WorldEventSystem = preload("res://src/core/world_event_system.gd")
const DungeonSystem = preload("res://src/core/dungeon_system.gd")
const AchievementSystem = preload("res://src/core/achievement_system.gd")
const ExplorationScene = preload("res://src/presentation/exploration/exploration_scene.tscn")
const BattleScene = preload("res://src/presentation/battle/battle_scene.tscn")
const PetCultivationScene = preload("res://src/presentation/pet/pet_cultivation_scene.tscn")
const HeroEquipScene = preload("res://src/presentation/hero/hero_equip_scene.tscn")
const FormationTowerScene = preload("res://src/presentation/tower/formation_tower_scene.tscn")
const GemCultivationScene = preload("res://src/presentation/cultivation/gem_cultivation_scene.tscn")
const EndgameHubScene = preload("res://src/presentation/endgame/endgame_hub_scene.tscn")

var config_repo = ConfigRepository.new()
var save_storage = SaveStorage.new()
var asset_loader = AssetLoader.new()
var audio_player = null
var current_save: Dictionary = {}

var exploration_view = null
var battle_view = null
var pet_view = null
var hero_view = null
var tower_view = null
var gem_cult_view = null
var endgame_view = null
var transition_fade: ColorRect = null
var ui_theme: Theme = null


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	ui_theme = XianxiaTheme.build_theme(asset_loader)
	self.theme = ui_theme
	if not config_repo.load_all():
		push_error("ConfigRepository failed to load: %s" % str(config_repo.validation_errors))
		return

	audio_player = Node.new()
	audio_player.name = "AudioPlayer"
	audio_player.set_script(AudioPlayerScript)
	add_child(audio_player)

	var loaded: Dictionary = save_storage.load_with_recovery("save_01")
	current_save = loaded.get("data", save_storage.serializer.create_default_save())
	QuestSystem.ensure_daily_reset(current_save.get("quests", {}))

	exploration_view = ExplorationScene.instantiate()
	exploration_view.configure_services(config_repo, asset_loader, audio_player, ui_theme)
	add_child(exploration_view)
	exploration_view.battle_requested.connect(_on_battle_requested)
	exploration_view.save_requested.connect(_on_save_requested)
	exploration_view.load_requested.connect(_on_load_requested)
	exploration_view.reset_save_requested.connect(_on_reset_save_requested)
	exploration_view.pet_cultivation_requested.connect(_on_pet_cultivation_requested)
	exploration_view.hero_equip_requested.connect(_on_hero_equip_requested)
	exploration_view.formation_tower_requested.connect(_on_formation_tower_requested)
	exploration_view.gem_cultivation_requested.connect(_on_gem_cultivation_requested)
	exploration_view.endgame_hub_requested.connect(_on_endgame_hub_requested)
	exploration_view.map_changed.connect(_on_map_changed)
	exploration_view.npc_talked.connect(_on_npc_talked)
	exploration_view.quest_accepted.connect(_on_quest_accepted)
	exploration_view.quest_turned_in.connect(_on_quest_turned_in)
	exploration_view.chest_opened.connect(_on_chest_opened)
	exploration_view.apply_save_state(current_save)
	exploration_view.show_toast("讀檔來源：%s (v%d)" % [str(loaded.get("source", "default")), int(current_save.get("schema_version", 5))])

	battle_view = BattleScene.instantiate()
	battle_view.configure_services(asset_loader, audio_player)
	battle_view.visible = false
	add_child(battle_view)
	battle_view.battle_finished.connect(_on_battle_finished)

	pet_view = PetCultivationScene.instantiate()
	pet_view.configure_audio(audio_player)
	pet_view.visible = false
	add_child(pet_view)
	pet_view.closed.connect(_on_pet_view_closed)
	pet_view.save_dirty.connect(_on_subview_save_dirty)
	pet_view.pet_washed.connect(_on_pet_washed_for_quest)

	hero_view = HeroEquipScene.instantiate()
	hero_view.configure_audio(audio_player)
	hero_view.visible = false
	add_child(hero_view)
	hero_view.closed.connect(_on_hero_view_closed)
	hero_view.save_dirty.connect(_on_subview_save_dirty)
	hero_view.equipment_crafted.connect(_on_equipment_crafted_for_quest)

	tower_view = FormationTowerScene.instantiate()
	tower_view.configure_audio(audio_player)
	tower_view.visible = false
	add_child(tower_view)
	tower_view.closed.connect(_on_tower_view_closed)
	tower_view.save_dirty.connect(_on_subview_save_dirty)
	tower_view.tower_floor_requested.connect(_on_tower_floor_requested)

	gem_cult_view = GemCultivationScene.instantiate()
	gem_cult_view.configure_audio(audio_player)
	gem_cult_view.visible = false
	add_child(gem_cult_view)
	gem_cult_view.closed.connect(_on_gem_cult_view_closed)
	gem_cult_view.save_dirty.connect(_on_subview_save_dirty)

	endgame_view = EndgameHubScene.instantiate()
	endgame_view.configure_audio(audio_player)
	endgame_view.visible = false
	add_child(endgame_view)
	endgame_view.closed.connect(_on_endgame_view_closed)
	endgame_view.dungeon_requested.connect(_on_dungeon_requested)
	endgame_view.star_requested.connect(_on_star_requested)

	var fade_layer := CanvasLayer.new()
	fade_layer.layer = 50
	add_child(fade_layer)
	transition_fade = ColorRect.new()
	transition_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	transition_fade.color = Color(0.05, 0.06, 0.10, 0.0)
	transition_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fade_layer.add_child(transition_fade)


func _get_active_battle_pet() -> Dictionary:
	var pets: Array = current_save.get("pets", [])
	for p in pets:
		if bool(p.get("is_active_battle_pet", false)):
			return p
	return pets[0] if not pets.is_empty() else {}


func _on_map_changed(new_map_id: String, spawn_pos: Vector2) -> void:
	current_save["player"]["map_id"] = new_map_id
	current_save["player"]["pos_x"] = spawn_pos.x
	current_save["player"]["pos_y"] = spawn_pos.y
	save_storage.save_atomic(current_save, "save_01")
	var mname: String = str(config_repo.get_map(new_map_id).get("name", new_map_id))
	exploration_view.show_toast("已傳送至【%s】並自動存檔" % mname)


func _on_chest_opened(chest_id: String) -> void:
	var res: Dictionary = WorldEventSystem.open_chest(config_repo, current_save, chest_id)
	if bool(res.get("ok", false)):
		audio_player.play_sfx("quest", "complete")
		save_storage.save_atomic(current_save, "save_01")
		exploration_view.apply_save_state(current_save)
		exploration_view.show_toast("開啟【%s】：獲得 +%d 銀兩與秘寶道具！" % [str(res["chest_name"]), int(res["gold"])])
	else:
		exploration_view.show_toast(str(res.get("error", "")))


func _on_npc_talked(npc_id: String) -> void:
	var q_updates: Array = QuestSystem.record_event("talk_npc", npc_id, current_save["quests"], config_repo)
	if not q_updates.is_empty():
		save_storage.save_atomic(current_save, "save_01")
		exploration_view.refresh_quest_ui(current_save)
		exploration_view.show_toast("任務進度更新：%s" % str(q_updates[0]["title"]))


func _on_quest_accepted(quest_id: String) -> void:
	var res: Dictionary = QuestSystem.accept_quest(quest_id, current_save["quests"], config_repo)
	if bool(res.get("ok", false)):
		audio_player.play_sfx("ui", "click")
		save_storage.save_atomic(current_save, "save_01")
		exploration_view.refresh_quest_ui(current_save)
		exploration_view.show_toast("已接取任務：%s" % str(res["title"]))


func _on_quest_turned_in(quest_id: String) -> void:
	var res: Dictionary = QuestSystem.turn_in_quest(quest_id, current_save, config_repo)
	if bool(res.get("ok", false)):
		audio_player.play_sfx("quest", "complete")
		save_storage.save_atomic(current_save, "save_01")
		exploration_view.refresh_quest_ui(current_save)
		var lv_tag: String = "（全隊升至 Lv.%d！）" % int(res["new_level"]) if bool(res["leveled_up"]) else ""
		exploration_view.show_toast("任務完成【%s】：+%d 經驗、+%d 銀兩%s" % [str(res["title"]), int(res["exp"]), int(res["gold"]), lv_tag])


func _on_pet_washed_for_quest() -> void:
	var q_updates: Array = QuestSystem.record_event("wash_pet", "any", current_save["quests"], config_repo)
	if not q_updates.is_empty():
		save_storage.save_atomic(current_save, "save_01")


func _on_equipment_crafted_for_quest(_slot_id: String) -> void:
	var q_updates: Array = QuestSystem.record_event("craft_equipment", "any", current_save["quests"], config_repo)
	if not q_updates.is_empty():
		save_storage.save_atomic(current_save, "save_01")


func _on_battle_requested(encounter_id: String, encounter_seed: int) -> void:
	exploration_view.visible = false
	pet_view.visible = false
	hero_view.visible = false
	tower_view.visible = false
	if gem_cult_view != null:
		gem_cult_view.visible = false
	battle_view.visible = true
	audio_player.play_bgm("battle")
	var lvl: int = int(current_save.get("player", {}).get("level", 30))
	battle_view.start_encounter(
		config_repo,
		encounter_seed,
		lvl,
		_get_active_battle_pet(),
		current_save.get("heroes", []),
		current_save.get("equipment_bag", []),
		encounter_id,
		current_save.get("inventory", {}),
		str(current_save.get("formation", {}).get("active_id", "form_heaven")),
		0,
		current_save.get("cultivation", {}),
		PartySystem.get_active_party(current_save)
	)
	_play_fade_flash()


func _play_fade_flash() -> void:
	if transition_fade == null:
		return
	transition_fade.color.a = 0.72
	var tw = create_tween()
	tw.tween_property(transition_fade, "color:a", 0.0, 0.28)


func _on_tower_floor_requested(floor_num: int) -> void:
	exploration_view.visible = false
	pet_view.visible = false
	hero_view.visible = false
	tower_view.visible = false
	if gem_cult_view != null:
		gem_cult_view.visible = false
	battle_view.visible = true
	audio_player.play_bgm("battle")
	var lvl: int = int(current_save.get("player", {}).get("level", 30))
	var fid: String = str(current_save.get("formation", {}).get("active_id", "form_heaven"))
	battle_view.start_encounter(config_repo, 5000 + floor_num * 37, lvl, _get_active_battle_pet(), current_save.get("heroes", []), current_save.get("equipment_bag", []), "enc_tower_f%d" % floor_num, current_save.get("inventory", {}), fid, floor_num, current_save.get("cultivation", {}), PartySystem.get_active_party(current_save))
	_play_fade_flash()


func _on_battle_finished(outcome: String, rewards: Dictionary, encounter_id: String, consumed_items: Dictionary = {}, tower_floor: int = 0) -> void:
	battle_view.visible = false
	exploration_view.visible = true
	_play_fade_flash()
	var cur_map_bgm: String = str(config_repo.get_map(exploration_view.current_map_id).get("bgm_id", "changan"))
	audio_player.play_bgm(cur_map_bgm)

	# Deduct any consumables used in combat (applies to victory, defeat, or escape)
	var inv_deduct: Dictionary = current_save.get("inventory", {})
	for cid in consumed_items.keys():
		inv_deduct[cid] = maxi(0, int(inv_deduct.get(cid, 0)) - int(consumed_items[cid]))

	if outcome == "victory":
		var enc_cfg: Dictionary = config_repo.get_encounter(encounter_id)
		var p: Dictionary = current_save["player"]
		p["exp"] = int(p.get("exp", 0)) + int(rewards.get("exp", 0))
		p["gold"] = int(p.get("gold", 0)) + int(rewards.get("gold", 0))

		# Tower floor clear progression & bonus
		var tower_msg: String = ""
		if tower_floor > 0:
			var tres: Dictionary = TowerSystem.record_floor_clear(tower_floor, current_save, config_repo)
			tower_msg = "【大雁塔第 %d 層首通！】" % tower_floor if bool(tres["is_new_record"]) else "【大雁塔第 %d 層通關】" % tower_floor

		# Boss first-clear bonus
		var first_clear_msg: String = ""
		var first_gold: int = int(enc_cfg.get("first_clear_gold", 0))
		if first_gold > 0:
			var clears: Array = current_save.get("boss_first_clears", [])
			if not clears.has(encounter_id):
				clears.append(encounter_id)
				current_save["boss_first_clears"] = clears
				p["gold"] = int(p["gold"]) + first_gold
				first_clear_msg = "（首通獎勵 +%d 銀！）" % first_gold

		var leveled_up: bool = false
		while int(p["exp"]) >= 1000:
			p["exp"] = int(p["exp"]) - 1000
			p["level"] = int(p.get("level", 30)) + 1
			leveled_up = true
		if leveled_up:
			var new_lv: int = int(p["level"])
			var heroes: Array = current_save.get("heroes", [])
			for i in range(heroes.size()):
				heroes[i] = HeroStatCalculator.sync_level(heroes[i], new_lv)

		var flags: Dictionary = current_save["world_flags"]
		flags["battles_won"] = int(flags.get("battles_won", 0)) + 1
		var inv: Dictionary = current_save["inventory"]
		for it in rewards.get("items", []):
			var iid: String = str(it.get("item_id", ""))
			inv[iid] = int(inv.get(iid, 0)) + int(it.get("qty", 1))

		# Advance active quests matching encounter_id or encounter tag ("boss" / "patrol")
		QuestSystem.record_event("win_encounter", encounter_id, current_save["quests"], config_repo)
		var enc_tag: String = str(enc_cfg.get("tag", "patrol"))
		QuestSystem.record_event("win_encounter_tag", enc_tag, current_save["quests"], config_repo)

		var save_res: Dictionary = save_storage.save_atomic(current_save, "save_01")
		exploration_view.refresh_quest_ui(current_save)
		var lv_msg: String = "（全隊升級 Lv.%d！）" % int(p["level"]) if leveled_up else ""
		exploration_view.show_toast("戰勝並自動存檔：%s%s%s%s" % [("成功" if bool(save_res.get("ok", false)) else str(save_res.get("error", ""))), tower_msg, first_clear_msg, lv_msg])
	else:
		if not consumed_items.is_empty():
			save_storage.save_atomic(current_save, "save_01")
		exploration_view.refresh_quest_ui(current_save)
		exploration_view.show_toast("戰鬥結束（%s）" % outcome)


func _on_pet_cultivation_requested() -> void:
	exploration_view.visible = false
	battle_view.visible = false
	hero_view.visible = false
	pet_view.visible = true
	pet_view.open_with_state(config_repo, current_save)


func _on_hero_equip_requested() -> void:
	exploration_view.visible = false
	battle_view.visible = false
	pet_view.visible = false
	hero_view.visible = true
	hero_view.open_with_state(config_repo, current_save)


func _on_subview_save_dirty() -> void:
	save_storage.save_atomic(current_save, "save_01")


func _on_pet_view_closed() -> void:
	pet_view.visible = false
	exploration_view.visible = true
	exploration_view.refresh_quest_ui(current_save)
	var active_pet: Dictionary = _get_active_battle_pet()
	exploration_view.show_toast("當前出戰召喚獸：%s" % str(active_pet.get("name", "無")))


func _on_formation_tower_requested() -> void:
	exploration_view.visible = false
	battle_view.visible = false
	pet_view.visible = false
	hero_view.visible = false
	tower_view.visible = true
	tower_view.open_with_state(config_repo, current_save)


func _on_endgame_hub_requested() -> void:
	exploration_view.visible = false
	battle_view.visible = false
	pet_view.visible = false
	hero_view.visible = false
	tower_view.visible = false
	gem_cult_view.visible = false
	endgame_view.visible = true
	endgame_view.open_with_state(config_repo, current_save)


func _on_endgame_view_closed() -> void:
	endgame_view.visible = false
	exploration_view.visible = true
	exploration_view.refresh_quest_ui(current_save)


func _on_dungeon_requested(dungeon_id: String) -> void:
	endgame_view.visible = false
	_on_battle_requested("enc_boss_hard", 9101)


func _on_star_requested(star_id: String) -> void:
	endgame_view.visible = false
	_on_battle_requested("enc_boss_nightmare", 9201)


func _on_gem_cultivation_requested() -> void:
	exploration_view.visible = false
	battle_view.visible = false
	pet_view.visible = false
	hero_view.visible = false
	tower_view.visible = false
	gem_cult_view.visible = true
	gem_cult_view.open_with_state(config_repo, current_save)


func _on_gem_cult_view_closed() -> void:
	gem_cult_view.visible = false
	exploration_view.visible = true
	exploration_view.refresh_quest_ui(current_save)
	exploration_view.show_toast("已同步寶石鑲嵌與全隊修煉加成")


func _on_tower_view_closed() -> void:
	tower_view.visible = false
	exploration_view.visible = true
	exploration_view.refresh_quest_ui(current_save)
	var fid: String = str(current_save.get("formation", {}).get("active_id", "form_heaven"))
	exploration_view.show_toast("當前陣法：【%s】 | 大雁塔最高第 %d 層" % [str(config_repo.get_formation(fid).get("name", fid)), int(current_save.get("tower", {}).get("highest_floor", 0))])


func _on_hero_view_closed() -> void:
	hero_view.visible = false
	exploration_view.visible = true
	exploration_view.refresh_quest_ui(current_save)
	exploration_view.show_toast("已同步主角 5 屬性加點與 6 部位裝備至出戰陣容")


func _on_save_requested(map_id: String, pos: Vector2) -> void:
	current_save["player"]["map_id"] = map_id
	current_save["player"]["pos_x"] = pos.x
	current_save["player"]["pos_y"] = pos.y
	var res: Dictionary = save_storage.save_atomic(current_save, "save_01")
	exploration_view.show_toast("手動原子存檔：%s" % ("成功" if bool(res.get("ok", false)) else str(res.get("error", ""))))


func _on_load_requested() -> void:
	var loaded: Dictionary = save_storage.load_with_recovery("save_01")
	current_save = loaded.get("data", save_storage.serializer.create_default_save())
	exploration_view.apply_save_state(current_save)
	exploration_view.show_toast("已重新讀取存檔（來源：%s）" % str(loaded.get("source", "default")))


func _on_reset_save_requested() -> void:
	save_storage.delete_slot("save_01")
	current_save = save_storage.serializer.create_default_save()
	exploration_view.apply_save_state(current_save)
	exploration_view.show_toast("已清除本機存檔並重置進度")
