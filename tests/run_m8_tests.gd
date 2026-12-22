extends SceneTree

const ConfigRepository = preload("res://src/config/config_repository.gd")
const DungeonSystem = preload("res://src/core/dungeon_system.gd")
const AchievementSystem = preload("res://src/core/achievement_system.gd")
const BattleEngine = preload("res://src/core/battle_engine.gd")
const SaveSerializer = preload("res://src/core/save_serializer.gd")

var failures: Array = []


func _init() -> void:
	print("=== Running Turn-Based RPG M8 Multi-Wave Dungeons, 12 Earthly Stars & Achievements Verification ===")
	var repo = ConfigRepository.new()
	_assert(repo.load_all(), "ConfigRepository.load_all() must pass all 17 JSON FK checks: %s" % str(repo.validation_errors))

	if failures.is_empty():
		_test_multi_wave_dungeon_carryover(repo)
		_test_12_earthly_stars_scaling_and_first_clear(repo)
		_test_achievements_and_permanent_bonuses(repo)
		_test_save_v1_and_v9_to_v10_migration()

	if failures.is_empty():
		print("ALL M8 ENDGAME DUNGEONS, EARTHLY STARS & ACHIEVEMENTS TESTS PASSED!")
		quit(0)
	else:
		printerr("M8 TESTS FAILED (%d):" % failures.size())
		for msg in failures:
			printerr(" - " + msg)
		quit(1)


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		failures.append(msg)


func _test_multi_wave_dungeon_carryover(repo) -> void:
	print("[M8 Test 1] 3 波連戰劇情副本與戰間血量／法力／憤怒保留驗證")
	var ser = SaveSerializer.new()
	var save: Dictionary = ser.create_default_save()

	var w1_cfg: Dictionary = DungeonSystem.build_dungeon_wave_encounter("dung_wuzhuang", 0, repo)
	var w2_cfg: Dictionary = DungeonSystem.build_dungeon_wave_encounter("dung_wuzhuang", 1, repo)
	_assert(not w1_cfg.is_empty() and not w2_cfg.is_empty(), "Dungeon waves 1 and 2 must build cleanly")

	var eng1 = BattleEngine.new(repo)
	eng1.start_battle(save["party"], w1_cfg["enemy_ids"], 1201, "drop_wild_patrol", 0, save["pets"][0], save["heroes"], save["equipment_bag"], w1_cfg, save["inventory"], "form_heaven", str(w1_cfg["formation_id"]), save["cultivation"])
	eng1.units[0].hp = int(eng1.units[0].max_hp / 2)
	eng1.units[0].sp = 115
	var carry: Dictionary = DungeonSystem.capture_player_carryover(eng1)

	var eng2 = BattleEngine.new(repo)
	eng2.start_battle(save["party"], w2_cfg["enemy_ids"], 1202, "drop_wild_patrol", 0, save["pets"][0], save["heroes"], save["equipment_bag"], w2_cfg, save["inventory"], "form_heaven", str(w2_cfg["formation_id"]), save["cultivation"])
	DungeonSystem.apply_player_carryover(eng2, carry)
	_assert(eng2.units[0].hp == eng1.units[0].hp and eng2.units[0].sp == 115, "Wave 2 must preserve Wave 1 ending HP and SP without auto-full-heal")

	var gold0: int = int(save["player"]["gold"])
	var clr: Dictionary = DungeonSystem.record_dungeon_clear("dung_wuzhuang", save, repo)
	_assert(bool(clr["ok"]) and bool(clr["is_first"]) and int(save["player"]["gold"]) == gold0 + 2600, "Clearing dung_wuzhuang must award +2600 gold")


func _test_12_earthly_stars_scaling_and_first_clear(repo) -> void:
	print("[M8 Test 2] 十二地煞星 1~12 星遞增縮放、6+ 星封印免疫與首通獎勵")
	var stars: Array = repo.get_all_earthly_stars()
	_assert(stars.size() == 12, "Expected exact 12 Earthly Stars, got %d" % stars.size())
	var prev_hp: float = 0.0
	for st in stars:
		_assert(float(st["hp_scale"]) > prev_hp, "Earthly Star HP scale must strictly increase at %s" % str(st["id"]))
		prev_hp = float(st["hp_scale"])
		if int(st["tier"]) >= 6:
			_assert(bool(st["immune"]), "Earthly Star tier >= 6 must be seal immune")

	var ser = SaveSerializer.new()
	var save: Dictionary = ser.create_default_save()
	var s1_cfg: Dictionary = DungeonSystem.build_earthly_star_encounter("star_01", repo)
	var eng = BattleEngine.new(repo)
	eng.start_battle(save["party"], s1_cfg["enemy_ids"], 1301, "drop_boss_hard", 0, save["pets"][0], save["heroes"], save["equipment_bag"], s1_cfg, save["inventory"], "form_bird", str(s1_cfg["formation_id"]), save["cultivation"])
	var guard: int = 0
	while eng.outcome == "ongoing" and guard < 35:
		eng.execute_round(true)
		guard += 1
	_assert(eng.outcome != "ongoing", "Earthly Star 01 battle must terminate cleanly")

	var r1: Dictionary = DungeonSystem.record_star_clear("star_01", save, repo)
	var r2: Dictionary = DungeonSystem.record_star_clear("star_01", save, repo)
	_assert(bool(r1["is_first"]) and int(r1["gold"]) == 1000, "First clear of star_01 must award +1000 gold")
	_assert(not bool(r2["is_first"]) and int(r2["gold"]) == 0, "Repeat clear of star_01 must not duplicate first-clear gold")


func _test_achievements_and_permanent_bonuses(repo) -> void:
	print("[M8 Test 3] 稱號成就自動解鎖與永久全隊屬性加成實戰生效")
	var ser = SaveSerializer.new()
	var save: Dictionary = ser.create_default_save()
	save["tower"]["highest_floor"] = 10
	save["opened_chests"] = ["c1", "c2", "c3", "c4", "c5", "c6"]
	save["endgame"]["cleared_dungeons"] = ["dung_wuzhuang"]
	save["endgame"]["cleared_stars"] = ["star_01", "star_02", "star_03", "star_04", "star_05", "star_06"]

	var newly: Array = AchievementSystem.evaluate_and_unlock(save, repo)
	_assert(newly.size() == 4, "Expected 4 achievements unlocked, got %d" % newly.size())
	var perm: Dictionary = AchievementSystem.compute_permanent_bonuses(save, repo)
	_assert(int(perm["speed_flat"]) == 6 and is_equal_approx(float(perm["max_hp_pct"]), 0.03), "Permanent bonuses must aggregate cleanly")

	var eng0 = BattleEngine.new(repo)
	eng0.start_battle(["hero_blade"], ["enemy_guard"], 1401, "drop_wild_patrol", 0, {}, save["heroes"], save["equipment_bag"], {}, {}, "form_none", "form_none", {}, {})
	var eng1 = BattleEngine.new(repo)
	eng1.start_battle(["hero_blade"], ["enemy_guard"], 1401, "drop_wild_patrol", 0, {}, save["heroes"], save["equipment_bag"], {}, {}, "form_none", "form_none", {}, perm)
	_assert(eng1.units[0].speed == eng0.units[0].speed + 6, "Achievement permanent speed_flat (+6) must apply in battle")
	_assert(eng1.units[0].max_hp > eng0.units[0].max_hp, "Achievement permanent max_hp_pct (+3%%) must apply in battle")


func _test_save_v1_and_v9_to_v10_migration() -> void:
	print("[M8 Test 4] 存檔 v1 -> v10 與 v9 -> v10 全鏈路無損遷移")
	var ser = SaveSerializer.new()
	var v1: Dictionary = {"schema_version": 1, "player": {"name": "M1元老", "level": 60}}
	var r1: Dictionary = ser.deserialize_and_migrate(JSON.stringify(v1))
	_assert(bool(r1["ok"]) and int(r1["data"]["schema_version"]) == SaveSerializer.CURRENT_SCHEMA_VERSION, "v1 save must migrate cleanly to v10")
	_assert(r1["data"].has("endgame") and r1["data"].has("achievements"), "v1->v10 must backfill endgame and achievements")

	var v9: Dictionary = ser.create_default_save()
	v9["schema_version"] = 9
	v9.erase("endgame")
	v9.erase("achievements")
	var r9: Dictionary = ser.deserialize_and_migrate(JSON.stringify(v9))
	_assert(bool(r9["ok"]) and int(r9["data"]["schema_version"]) == SaveSerializer.CURRENT_SCHEMA_VERSION, "v9 save must migrate cleanly to v10")
