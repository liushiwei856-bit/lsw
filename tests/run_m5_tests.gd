extends SceneTree

const ConfigRepository = preload("res://src/config/config_repository.gd")
const FormationSystem = preload("res://src/core/formation_system.gd")
const TowerSystem = preload("res://src/core/tower_system.gd")
const BattleEngine = preload("res://src/core/battle_engine.gd")
const BattleModels = preload("res://src/core/battle_models.gd")
const HeroStatCalculator = preload("res://src/core/hero_stat_calculator.gd")
const EquipmentSystem = preload("res://src/core/equipment_system.gd")
const SaveSerializer = preload("res://src/core/save_serializer.gd")

var failures: Array = []


func _init() -> void:
	print("=== Running Turn-Based RPG M5 Formation & Dayan Pagoda Tower Verification ===")
	var repo = ConfigRepository.new()
	_assert(repo.load_all(), "ConfigRepository.load_all() must pass all 12 JSON FK checks: %s" % str(repo.validation_errors))

	if failures.is_empty():
		_test_formation_matchup_symmetry(repo)
		_test_formation_slot_bonuses_and_combat_damage(repo)
		_test_dayan_pagoda_scaling_milestones_and_sweep(repo)
		_test_save_v1_and_v5_to_v6_migration()
		_test_tower_15_floor_headless_simulation(repo)

	if failures.is_empty():
		print("ALL M5 FORMATION & TOWER TESTS PASSED!")
		quit(0)
	else:
		printerr("M5 TESTS FAILED (%d):" % failures.size())
		for msg in failures:
			printerr(" - " + msg)
		quit(1)


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		failures.append(msg)


func _test_formation_matchup_symmetry(repo) -> void:
	print("[M5 Test 1] 四大陣法完美閉環大克（天>地>龍>鳥>天 +/-10%）與小克普通陣")
	var pairs: Array = [
		["form_heaven", "form_earth"],
		["form_earth", "form_dragon"],
		["form_dragon", "form_bird"],
		["form_bird", "form_heaven"]
	]
	for pair in pairs:
		var a: String = str(pair[0])
		var b: String = str(pair[1])
		var m_ab: Dictionary = FormationSystem.evaluate_matchup(a, b, repo)
		var m_ba: Dictionary = FormationSystem.evaluate_matchup(b, a, repo)
		_assert(str(m_ab["relation"]) == "player_major", "%s must major-counter %s" % [a, b])
		_assert(is_equal_approx(float(m_ab["player_dmg_mult"]), 1.10) and is_equal_approx(float(m_ab["enemy_dmg_mult"]), 0.90), "Major counter must be 1.10x / 0.90x")
		_assert(str(m_ba["relation"]) == "enemy_major", "%s must be major-countered by %s" % [b, a])
		var m_same: Dictionary = FormationSystem.evaluate_matchup(a, a, repo)
		_assert(str(m_same["relation"]) == "neutral" and is_equal_approx(float(m_same["player_dmg_mult"]), 1.0), "Mirror formation must be neutral")
		var m_none: Dictionary = FormationSystem.evaluate_matchup(a, "form_none", repo)
		_assert(str(m_none["relation"]) == "player_minor" and is_equal_approx(float(m_none["player_dmg_mult"]), 1.05), "%s must minor-counter form_none (+5%%)" % a)


func _test_formation_slot_bonuses_and_combat_damage(repo) -> void:
	print("[M5 Test 2] 站位獨立加成（龍三法/鳥速/地減傷）與實戰相剋傷害驗算")
	var ser = SaveSerializer.new()
	var save: Dictionary = ser.create_default_save()

	# Bird formation must boost player speed above Heaven formation
	var eng_bird = BattleEngine.new(repo)
	eng_bird.start_battle(repo.get_default_player_party_ids(), repo.get_default_enemy_party_ids(), 808, "drop_wild_patrol", 0, save["pets"][0], save["heroes"], save["equipment_bag"], {}, {}, "form_bird", "form_heaven")
	var eng_heaven = BattleEngine.new(repo)
	eng_heaven.start_battle(repo.get_default_player_party_ids(), repo.get_default_enemy_party_ids(), 808, "drop_wild_patrol", 0, save["pets"][0], save["heroes"], save["equipment_bag"], {}, {}, "form_heaven", "form_earth")

	_assert(eng_bird.units[0].speed > eng_heaven.units[0].speed, "Bird slot 0 speed (+18%%) must exceed Heaven slot 0 speed (-10%%)")

	# Dragon slot 2 (index 2) gets MATK +20%, slot 4 gets PATK +15%
	var eng_dragon = BattleEngine.new(repo)
	eng_dragon.start_battle(repo.get_default_player_party_ids(), repo.get_default_enemy_party_ids(), 808, "drop_wild_patrol", 0, save["pets"][0], save["heroes"], save["equipment_bag"], {}, {}, "form_dragon", "form_none")
	var eng_none = BattleEngine.new(repo)
	eng_none.start_battle(repo.get_default_player_party_ids(), repo.get_default_enemy_party_ids(), 808, "drop_wild_patrol", 0, save["pets"][0], save["heroes"], save["equipment_bag"], {}, {}, "form_none", "form_none")
	_assert(eng_dragon.units[2].matk > eng_none.units[2].matk, "Dragon slot 3 (idx 2) must boost MATK +20%%")
	_assert(eng_dragon.units[4].patk > eng_none.units[4].patk, "Dragon slot 5 (idx 4) must boost PATK +15%%")

	# Direct damage comparison with identical RNG seed: Heaven vs Earth (major advantage) > Earth vs Heaven (major disadvantage)
	var eng_adv = BattleEngine.new(repo)
	eng_adv.start_battle(["hero_blade"], ["enemy_guard"], 999, "drop_wild_patrol", 0, {}, [], [], {}, {}, "form_heaven", "form_earth")
	var eng_dis = BattleEngine.new(repo)
	eng_dis.start_battle(["hero_blade"], ["enemy_guard"], 999, "drop_wild_patrol", 0, {}, [], [], {}, {}, "form_bird", "form_dragon")
	eng_adv.submit_player_command(BattleModels.BattleCommand.make(eng_adv.units[0].instance_id, "sk_basic_attack", eng_adv.units[1].instance_id))
	eng_dis.submit_player_command(BattleModels.BattleCommand.make(eng_dis.units[0].instance_id, "sk_basic_attack", eng_dis.units[1].instance_id))
	var ev_adv: Array = eng_adv.execute_round(false)
	var ev_dis: Array = eng_dis.execute_round(false)
	var dmg_adv: int = _first_player_damage(ev_adv, eng_adv.units[0].instance_id)
	var dmg_dis: int = _first_player_damage(ev_dis, eng_dis.units[0].instance_id)
	_assert(dmg_adv > dmg_dis and dmg_dis > 0, "Advantaged Heaven vs Earth damage (%d) must strictly exceed disadvantaged Bird vs Dragon (%d)" % [dmg_adv, dmg_dis])


func _first_player_damage(events: Array, actor_id: String) -> int:
	for ev in events:
		if str(ev.get("type", "")) == "damage" and str(ev.get("actor_id", "")) == actor_id:
			return int(ev.get("amount", 0))
	return 0


func _test_dayan_pagoda_scaling_milestones_and_sweep(repo) -> void:
	print("[M5 Test 3] 大雁塔 1~30 層縮放、無盡封印免疫、首通里程碑與每日掃蕩")
	var prev_hp_s: float = 0.0
	for fl in [1, 5, 10, 15, 20, 30]:
		var cfg: Dictionary = TowerSystem.build_floor_encounter(fl, repo)
		_assert(float(cfg["hp_scale"]) > prev_hp_s, "Tower HP scale must increase at floor %d" % fl)
		prev_hp_s = float(cfg["hp_scale"])
		if fl % 5 == 0:
			_assert(bool(cfg["is_boss_floor"]), "Floor %d must be a Boss floor" % fl)
		if fl >= 15 and fl % 5 == 0:
			_assert(bool(cfg["boss_control_immune"]), "Endless Boss floor %d must be seal immune" % fl)

	var ser = SaveSerializer.new()
	var save: Dictionary = ser.create_default_save()

	# Cannot sweep at floor 0
	_assert(not bool(TowerSystem.can_daily_sweep(save, "2026-12-22")["ok"]), "Sweep must be locked before clearing Floor 1")

	# Clear floor 5 -> unlocks milestones 3 & 5
	var clr: Dictionary = TowerSystem.record_floor_clear(5, save, repo)
	_assert(bool(clr["ok"]) and bool(clr["is_new_record"]) and int(save["tower"]["highest_floor"]) == 5, "Clearing floor 5 must set highest_floor=5")

	var ms5: Dictionary = TowerSystem.claim_milestone(5, save, repo)
	_assert(bool(ms5["ok"]) and int(ms5["gold"]) == 1500, "Claiming floor 5 milestone must succeed")
	var ms5_dup: Dictionary = TowerSystem.claim_milestone(5, save, repo)
	_assert(not bool(ms5_dup["ok"]), "Duplicate milestone claim must be rejected")
	var ms10_early: Dictionary = TowerSystem.claim_milestone(10, save, repo)
	_assert(not bool(ms10_early["ok"]), "Unreached floor 10 milestone must be rejected")

	# Daily sweep once per day
	var sw1: Dictionary = TowerSystem.perform_daily_sweep(save, repo, "2026-12-22")
	_assert(bool(sw1["ok"]) and int(sw1["floors"]) == 5 and int(sw1["gold"]) == 550, "Daily sweep on floor 5 must award 550 gold")
	var sw2: Dictionary = TowerSystem.perform_daily_sweep(save, repo, "2026-12-22")
	_assert(not bool(sw2["ok"]), "Second sweep on same UTC day must be blocked")
	var sw3: Dictionary = TowerSystem.perform_daily_sweep(save, repo, "2026-12-23")
	_assert(bool(sw3["ok"]), "Next UTC day must allow daily sweep again")


func _test_save_v1_and_v5_to_v6_migration() -> void:
	print("[M5 Test 4] 存檔 v1 -> v6 與 v5 -> v6 全鏈路向下相容遷移")
	var ser = SaveSerializer.new()
	var v1: Dictionary = {"schema_version": 1, "player": {"name": "M1元老", "level": 36}}
	var r1: Dictionary = ser.deserialize_and_migrate(JSON.stringify(v1))
	_assert(bool(r1["ok"]) and int(r1["data"]["schema_version"]) == SaveSerializer.CURRENT_SCHEMA_VERSION, "v1 save must migrate cleanly to v6")
	_assert(r1["data"].has("formation") and r1["data"].has("tower"), "v1->v6 must backfill formation and tower")

	var v5: Dictionary = ser.create_default_save()
	v5["schema_version"] = 5
	v5.erase("formation")
	v5.erase("tower")
	var r5: Dictionary = ser.deserialize_and_migrate(JSON.stringify(v5))
	_assert(bool(r5["ok"]) and int(r5["data"]["schema_version"]) == SaveSerializer.CURRENT_SCHEMA_VERSION, "v5 save must migrate cleanly to v6")
	_assert(str(r5["data"]["formation"]["active_id"]) == "form_heaven", "v5->v6 must initialize default active formation")


func _test_tower_15_floor_headless_simulation(repo) -> void:
	print("[M5 Test 5] 大雁塔 1~15 層（含無盡首領層）無頭連續實戰穩定性模擬")
	var ser = SaveSerializer.new()
	var save: Dictionary = ser.create_default_save()
	var bag: Array = []
	var heroes: Array = []
	for i in range(4):
		var h: Dictionary = HeroStatCalculator.create_default_hero_state(["hero_blade", "hero_mage", "hero_sealer", "hero_healer"][i], 45, repo, true)
		for sl in repo.get_all_equipment_slot_ids():
			var uid: String = "t5_%d_%s" % [i, str(sl)]
			bag.append(EquipmentSystem.create_starter_equipment(str(sl), 50, repo, uid))
			h["equipped"][str(sl)] = uid
		heroes.append(h)
	var pet: Dictionary = save["pets"][0]
	pet["level"] = 45

	var wins: int = 0
	for fl in range(1, 16):
		var fcfg: Dictionary = TowerSystem.build_floor_encounter(fl, repo)
		var enemy_f: String = str(fcfg["formation_id"])
		# Pick counter formation dynamically to validate full counterplay loop
		var counter_pick: String = "form_heaven"
		for cand in ["form_heaven", "form_bird", "form_dragon", "form_earth"]:
			if str(FormationSystem.evaluate_matchup(cand, enemy_f, repo)["relation"]) == "player_major":
				counter_pick = cand
				break
		var eng = BattleEngine.new(repo)
		eng.start_tower_floor(fl, 7000 + fl * 19, pet, heroes, bag, {"item_hp_pill": 3, "item_mp_pill": 2}, counter_pick)
		var guard: int = 0
		while eng.outcome == "ongoing" and guard < 35:
			var evs: Array = eng.execute_round(true)
			for ev in evs:
				if str(ev.get("type", "")) == "damage":
					_assert(int(ev.get("amount", 0)) > 0, "Tower floor %d produced non-positive damage" % fl)
			guard += 1
		_assert(eng.outcome != "ongoing", "Tower floor %d deadlocked" % fl)
		if eng.outcome == "victory":
			wins += 1
	print("   Dayan Pagoda F1~F15 (Lv45 Counter-Formation Squad) -> Cleared: %d/15" % wins)
	_assert(wins >= 10, "Expected geared Lv45 counter-formation squad to clear at least 10/15 floors, got %d" % wins)
