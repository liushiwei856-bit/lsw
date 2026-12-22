extends SceneTree

const ConfigRepository = preload("res://src/config/config_repository.gd")
const AssetLoader = preload("res://src/adapters/asset_loader.gd")
const AudioPlayerScript = preload("res://src/adapters/audio_player.gd")
const QuestSystem = preload("res://src/core/quest_system.gd")
const BattleEngine = preload("res://src/core/battle_engine.gd")
const BattleModels = preload("res://src/core/battle_models.gd")
const SaveSerializer = preload("res://src/core/save_serializer.gd")

var failures: Array = []


func _init() -> void:
	print("=== Running Turn-Based RPG M3b Multi-Map, Quest & Boss Headless Verification ===")
	var repo = ConfigRepository.new()
	_assert(repo.load_all(), "ConfigRepository.load_all() must pass all 10 JSON FK checks: %s" % str(repo.validation_errors))

	if failures.is_empty():
		_test_multi_map_assets_and_walk_masks(repo)
		_test_quest_chain_and_daily_reset(repo)
		_test_boss_difficulty_scaling_and_control_mechanics(repo)
		_test_save_v1_to_v5_and_v4_to_v5_migration()
		_test_sanctum_audio_assets()

	if failures.is_empty():
		print("ALL M3b HEADLESS TESTS PASSED!")
		quit(0)
	else:
		printerr("M3b HEADLESS TESTS FAILED (%d):" % failures.size())
		for msg in failures:
			printerr(" - " + msg)
		quit(1)


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		failures.append(msg)


func _test_multi_map_assets_and_walk_masks(repo) -> void:
	print("[M3b Test 1] 3 張 2.5D 地圖資源、可行走遮罩與傳送陣連通性驗證")
	var loader = AssetLoader.new()
	for mid in repo.get_all_map_ids():
		var mcfg: Dictionary = repo.get_map(str(mid))
		_assert(not mcfg.is_empty(), "Missing map config: %s" % str(mid))
		var bg: Texture2D = loader.load_texture_or_fallback(str(mcfg["bg_path"]))
		_assert(bg != null and int(bg.get_width()) == 1920 and int(bg.get_height()) == 1080, "Map BG must be 1920x1080: %s" % str(mid))
		var mask: Image = loader.load_walk_mask(str(mcfg["mask_path"]))
		_assert(mask != null, "Map walk mask must load: %s" % str(mid))
		var sp: Array = mcfg["default_spawn"]
		_assert(loader.is_world_point_walkable(mask, Vector2(float(sp[0]), float(sp[1]))), "Default spawn must be walkable in %s" % str(mid))
		# Verify every portal target spawn is also walkable in its destination map
		for p in mcfg.get("portals", []):
			var tmid: String = str(p["target_map_id"])
			var tmcfg: Dictionary = repo.get_map(tmid)
			var tmask: Image = loader.load_walk_mask(str(tmcfg["mask_path"]))
			var tsp: Array = p["target_spawn"]
			_assert(loader.is_world_point_walkable(tmask, Vector2(float(tsp[0]), float(tsp[1]))), "Portal '%s' target spawn must be walkable in %s" % [str(p["id"]), tmid])

	# Verify specific blocked obstacles in City (Imperial Gate) and Sanctum (Chasm Pit)
	var city_mask: Image = loader.load_walk_mask("res://assets/art/maps/map_changan_city_mask.png")
	_assert(not loader.is_world_point_walkable(city_mask, Vector2(960, 210)), "City Imperial Gate (960, 210) must be blocked")
	var sanctum_mask: Image = loader.load_walk_mask("res://assets/art/maps/map_boss_sanctum_mask.png")
	_assert(not loader.is_world_point_walkable(sanctum_mask, Vector2(730, 270)), "Sanctum North Chasm (730, 270) must be blocked")


func _test_quest_chain_and_daily_reset(repo) -> void:
	print("[M3b Test 2] 主線串聯解鎖、事件推進、獎勵交付與日常重置")
	var ser = SaveSerializer.new()
	var save: Dictionary = ser.create_default_save()
	var qs: Dictionary = save["quests"]

	# q_main_02 must be locked before q_main_01 completes
	_assert(QuestSystem.is_quest_available("q_main_01", qs, repo), "q_main_01 must be initially available")
	_assert(not QuestSystem.is_quest_available("q_main_02", qs, repo), "q_main_02 must be locked until q_main_01 completed")

	# Accept q_main_01 & advance both objectives
	_assert(bool(QuestSystem.accept_quest("q_main_01", qs, repo)["ok"]), "Accepting q_main_01 must succeed")
	_assert(not QuestSystem.is_quest_ready_to_turn_in("q_main_01", qs, repo), "q_main_01 must not be ready before objectives")
	QuestSystem.record_event("talk_npc", "npc_scout", qs, repo)
	_assert(not QuestSystem.is_quest_ready_to_turn_in("q_main_01", qs, repo), "q_main_01 still needs enc_wild_patrol win")
	QuestSystem.record_event("win_encounter", "enc_wild_patrol", qs, repo)
	_assert(QuestSystem.is_quest_ready_to_turn_in("q_main_01", qs, repo), "q_main_01 must be ready after both objectives")

	var gold_before: int = int(save["player"]["gold"])
	var turn_res: Dictionary = QuestSystem.turn_in_quest("q_main_01", save, repo)
	_assert(bool(turn_res["ok"]) and int(save["player"]["gold"]) == gold_before + 800, "Turning in q_main_01 must award +800 gold")
	_assert(QuestSystem.is_quest_available("q_main_02", qs, repo), "Completing q_main_01 must unlock q_main_02")

	# Daily quest repeatable cycle + day reset
	_assert(bool(QuestSystem.accept_quest("q_daily_boss", qs, repo)["ok"]), "Accepting q_daily_boss must succeed")
	QuestSystem.record_event("win_encounter_tag", "boss", qs, repo)
	_assert(bool(QuestSystem.turn_in_quest("q_daily_boss", save, repo)["ok"]), "Turning in q_daily_boss must succeed")
	_assert(not QuestSystem.is_quest_available("q_daily_boss", qs, repo), "Completed daily quest must be unavailable on same day")
	_assert(QuestSystem.ensure_daily_reset(qs, "2099-12-31"), "New UTC day must reset daily quests")
	_assert(QuestSystem.is_quest_available("q_daily_boss", qs, repo), "Daily quest must become available again after day reset")


func _test_boss_difficulty_scaling_and_control_mechanics(repo) -> void:
	print("[M3b Test 3] 多難度 Boss 數值縮放、控制遞減與噩夢封印免疫驗證")
	var ser = SaveSerializer.new()
	var save: Dictionary = ser.create_default_save()

	var eng_n = BattleEngine.new(repo)
	eng_n.start_encounter_by_id("enc_boss_normal", 101, save["pets"][0], save["heroes"], save["equipment_bag"])
	var eng_h = BattleEngine.new(repo)
	eng_h.start_encounter_by_id("enc_boss_hard", 101, save["pets"][0], save["heroes"], save["equipment_bag"])
	var eng_nm = BattleEngine.new(repo)
	eng_nm.start_encounter_by_id("enc_boss_nightmare", 101, save["pets"][0], save["heroes"], save["equipment_bag"])

	var boss_n = _find_boss(eng_n)
	var boss_h = _find_boss(eng_h)
	var boss_nm = _find_boss(eng_nm)
	_assert(boss_n != null and boss_h != null and boss_nm != null, "All 3 boss encounters must spawn boss_nether_lord")
	if boss_n != null and boss_h != null and boss_nm != null:
		_assert(boss_n.max_hp < boss_h.max_hp and boss_h.max_hp < boss_nm.max_hp, "Boss HP must strictly scale Normal < Hard < Nightmare")
		_assert(boss_n.patk < boss_h.patk and boss_h.patk < boss_nm.patk, "Boss PATK must strictly scale Normal < Hard < Nightmare")
		_assert(not boss_n.control_immune and boss_nm.control_immune, "Nightmare Boss must have control_immune=true")

		# Verify Nightmare Boss emits seal_immune when Sealer casts sk_mind_seal
		var sealer_nm = eng_nm.units[2]
		eng_nm.submit_player_command(BattleModels.BattleCommand.make(sealer_nm.instance_id, "sk_mind_seal", boss_nm.instance_id))
		var evs_nm: Array = eng_nm.execute_round(true)
		var saw_immune: bool = false
		for ev in evs_nm:
			if str(ev.get("type", "")) == "seal_immune" and str(ev.get("target_id", "")) == boss_nm.instance_id:
				saw_immune = true
				break
		_assert(saw_immune, "Sealing Nightmare Boss must emit seal_immune event")

		# Verify Normal Boss diminishing returns reaches temporary immunity at stack >= 2
		boss_n.control_resist_stack = 2
		var sealer_n = eng_n.units[2]
		eng_n.submit_player_command(BattleModels.BattleCommand.make(sealer_n.instance_id, "sk_mind_seal", boss_n.instance_id))
		var evs_n: Array = eng_n.execute_round(true)
		var saw_dim_immune: bool = false
		for ev in evs_n:
			if str(ev.get("type", "")) == "seal_immune" and str(ev.get("target_id", "")) == boss_n.instance_id:
				saw_dim_immune = true
				break
		_assert(saw_dim_immune, "Normal Boss with control_resist_stack >= 2 must become temporarily seal immune")

	# Run 10 full headless Normal Boss battles to guarantee zero crashes / deadlocks
	for s_idx in range(1, 11):
		var eng = BattleEngine.new(repo)
		eng.start_encounter_by_id("enc_boss_normal", 500 + s_idx, save["pets"][0], save["heroes"], save["equipment_bag"])
		var guard: int = 0
		while eng.outcome == "ongoing" and guard < 35:
			eng.execute_round(true)
			guard += 1
		_assert(eng.outcome != "ongoing", "Boss Normal battle seed %d did not terminate cleanly" % s_idx)


func _find_boss(eng):
	for u in eng.units:
		if u.is_boss:
			return u
	return null


func _test_save_v1_to_v5_and_v4_to_v5_migration() -> void:
	print("[M3b Test 4] 存檔 v1 -> v5 與 v4 -> v5 全鏈路向下相容遷移")
	var ser = SaveSerializer.new()
	var v1: Dictionary = {"schema_version": 1, "player": {"name": "M1元老", "level": 33}}
	var r1: Dictionary = ser.deserialize_and_migrate(JSON.stringify(v1))
	_assert(bool(r1["ok"]) and int(r1["data"]["schema_version"]) == SaveSerializer.CURRENT_SCHEMA_VERSION, "v1 save must migrate cleanly to v5")
	_assert(r1["data"].has("quests") and r1["data"].has("boss_first_clears"), "v1->v5 must backfill quests and boss_first_clears")

	var v4: Dictionary = ser.create_default_save()
	v4["schema_version"] = 4
	v4.erase("quests")
	v4.erase("boss_first_clears")
	var r4: Dictionary = ser.deserialize_and_migrate(JSON.stringify(v4))
	_assert(bool(r4["ok"]) and int(r4["data"]["schema_version"]) == SaveSerializer.CURRENT_SCHEMA_VERSION, "v4 save must migrate cleanly to v5")
	_assert(r4["data"].has("quests") and typeof(r4["data"]["quests"]) == TYPE_DICTIONARY, "v4->v5 must initialize quests structure")


func _test_sanctum_audio_assets() -> void:
	print("[M3b Test 5] 九幽秘境 BGM 與任務／傳送音效載入驗證")
	var audio = Node.new()
	audio.set_script(AudioPlayerScript)
	audio.settings_path = "user://test_m3b_audio.cfg"
	audio.ensure_initialized()
	_assert(audio.play_bgm("sanctum"), "bgm_sanctum must load and play cleanly")
	_assert(audio.play_sfx("quest", "complete"), "sfx_quest_complete must load and play cleanly")
	_assert(audio.play_sfx("portal", "warp"), "sfx_portal_warp must load and play cleanly")
	var d = DirAccess.open("user://")
	if d != null and d.file_exists("test_m3b_audio.cfg"):
		d.remove("test_m3b_audio.cfg")
	audio.free()
