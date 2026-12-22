extends SceneTree

const ConfigRepository = preload("res://src/config/config_repository.gd")
const GemSystem = preload("res://src/core/gem_system.gd")
const CultivationSystem = preload("res://src/core/cultivation_system.gd")
const HeroStatCalculator = preload("res://src/core/hero_stat_calculator.gd")
const EquipmentSystem = preload("res://src/core/equipment_system.gd")
const BattleEngine = preload("res://src/core/battle_engine.gd")
const BattleModels = preload("res://src/core/battle_models.gd")
const SaveSerializer = preload("res://src/core/save_serializer.gd")

var failures: Array = []


func _init() -> void:
	print("=== Running Turn-Based RPG M6b Gem Synthesis & Cultivation Verification ===")
	var repo = ConfigRepository.new()
	_assert(repo.load_all(), "ConfigRepository.load_all() must pass all 14 JSON FK checks: %s" % str(repo.validation_errors))

	if failures.is_empty():
		_test_gem_synthesis_and_limits(repo)
		_test_gem_socketing_guards_and_hero_stats(repo)
		_test_cultivation_upgrades_and_combat_impact(repo)
		_test_save_v1_and_v6_to_v7_migration()

	if failures.is_empty():
		print("ALL M6b GEM & CULTIVATION TESTS PASSED!")
		quit(0)
	else:
		printerr("M6b TESTS FAILED (%d):" % failures.size())
		for msg in failures:
			printerr(" - " + msg)
		quit(1)


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		failures.append(msg)


func _test_gem_synthesis_and_limits(repo) -> void:
	print("[M6b Test 1] 寶石二合一合成、銀兩手續費與 Lv.7 上限攔截")
	var ser = SaveSerializer.new()
	var save: Dictionary = ser.create_default_save()
	var gold_before: int = int(save["player"]["gold"])

	# Default save has 2x Lv.1 gem_ruby -> combine to 1x Lv.2 (fee 120)
	var c1: Dictionary = GemSystem.combine_gem("gem_ruby", 1, save, repo)
	_assert(bool(c1["ok"]) and int(c1["new_level"]) == 2, "Combining 2x Lv1 ruby must yield Lv2 ruby")
	_assert(GemSystem.get_gem_count(save["gems"], "gem_ruby", 1) == 0 and GemSystem.get_gem_count(save["gems"], "gem_ruby", 2) == 1, "Gem counts must update cleanly")
	_assert(int(save["player"]["gold"]) == gold_before - 120, "Lv2 synthesis fee must deduct exact 120 gold")

	# Insufficient count rejected
	var c_fail: Dictionary = GemSystem.combine_gem("gem_ruby", 2, save, repo)
	_assert(not bool(c_fail["ok"]), "Combining with only 1x Lv2 ruby must fail")

	# Lv.7 max level rejected
	GemSystem.add_gem(save["gems"], "gem_ruby", 7, 2)
	var c_max: Dictionary = GemSystem.combine_gem("gem_ruby", 7, save, repo)
	_assert(not bool(c_max["ok"]), "Combining Lv.7 max gems must be rejected")


func _test_gem_socketing_guards_and_hero_stats(repo) -> void:
	print("[M6b Test 2] 寶石部位限制、裝備等級段上限、卸下返還、分解保護與面板連動")
	var ser = SaveSerializer.new()
	var save: Dictionary = ser.create_default_save()
	var weapon: Dictionary = save["equipment_bag"][0] # Lv30 starter weapon equipped on hero_blade
	var blade: Dictionary = save["heroes"][0]

	var before_st: Dictionary = HeroStatCalculator.compute_hero_stats(blade, save["equipment_bag"], repo)

	# Reject wrong slot: gem_onyx (boots/belt) on weapon
	var bad_slot: Dictionary = GemSystem.socket_gem(weapon, "gem_onyx", 1, save["gems"], repo)
	_assert(not bool(bad_slot["ok"]), "gem_onyx must be rejected on weapon slot")

	# Reject gem level > tier cap (Lv30 weapon caps at Lv3 gem)
	GemSystem.add_gem(save["gems"], "gem_ruby", 4, 1)
	var bad_lv: Dictionary = GemSystem.socket_gem(weapon, "gem_ruby", 4, save["gems"], repo)
	_assert(not bool(bad_lv["ok"]), "Lv4 gem must be rejected on Lv30 weapon (max Lv3)")

	# Socket Lv3 ruby (+30 PATK) on weapon -> verify hero_blade PATK rises by exact +30
	GemSystem.add_gem(save["gems"], "gem_ruby", 3, 1)
	var ok_sock: Dictionary = GemSystem.socket_gem(weapon, "gem_ruby", 3, save["gems"], repo)
	_assert(bool(ok_sock["ok"]), "Lv3 ruby must cleanly socket into Lv30 weapon")
	var after_st: Dictionary = HeroStatCalculator.compute_hero_stats(blade, save["equipment_bag"], repo)
	_assert(int(after_st["patk"]) == int(before_st["patk"]) + 30, "Socketed Lv3 ruby must grant exact +30 PATK, got +%d" % (int(after_st["patk"]) - int(before_st["patk"])))

	# Unequip weapon from hero, then verify dismantling is STILL blocked while gem is socketed
	EquipmentSystem.unequip_slot(blade, "weapon")
	var dis_blocked: Dictionary = EquipmentSystem.dismantle_item(str(weapon["uid"]), save["heroes"], save["equipment_bag"], repo)
	_assert(not bool(dis_blocked["ok"]), "Dismantling gear with a socketed gem must be blocked to prevent gem loss")

	# Unsocket gem -> returns Lv3 ruby to gem_bag cleanly
	var unsock: Dictionary = GemSystem.unsocket_gem(weapon, save["gems"], repo)
	_assert(bool(unsock["ok"]) and GemSystem.get_gem_count(save["gems"], "gem_ruby", 3) == 1, "Unsocketing must return Lv3 ruby to gem_bag")


func _test_cultivation_upgrades_and_combat_impact(repo) -> void:
	print("[M6b Test 3] 四項門派修煉升級消耗與 5v5 實戰攻防／抗封生效檢查")
	var ser = SaveSerializer.new()
	var save: Dictionary = ser.create_default_save()
	save["player"]["gold"] = 100000

	# Upgrade atk_cult 0 -> 10 and verify exact cumulative gold cost (19,750)
	var total_spent: int = 0
	for _i in range(10):
		var up: Dictionary = CultivationSystem.upgrade_cultivation("atk_cult", save, repo)
		_assert(bool(up["ok"]), "Cultivation upgrade within 0..9 must succeed")
		total_spent += int(up["cost"])
	_assert(total_spent == 19750, "Full Lv0->Lv10 cultivation must cost exact 19750 gold, got %d" % total_spent)
	_assert(not bool(CultivationSystem.upgrade_cultivation("atk_cult", save, repo)["ok"]), "Upgrading past Lv10 must be rejected")

	# Direct combat comparison (identical RNG seed): Lv10 atk_cult (+20%) vs Lv0 atk_cult
	var eng_base = BattleEngine.new(repo)
	eng_base.start_battle(["hero_blade"], ["enemy_guard"], 777, "drop_wild_patrol", 0, {}, [], [], {}, {}, "form_none", "form_none", {"atk_cult": 0, "def_cult": 0, "mdef_cult": 0, "seal_cult": 0})
	var eng_cult = BattleEngine.new(repo)
	eng_cult.start_battle(["hero_blade"], ["enemy_guard"], 777, "drop_wild_patrol", 0, {}, [], [], {}, {}, "form_none", "form_none", {"atk_cult": 10, "def_cult": 10, "mdef_cult": 10, "seal_cult": 10})

	_assert(eng_cult.units[0].seal_hit == eng_base.units[0].seal_hit + 15, "Lv10 seal_cult must grant +15 seal_hit")
	_assert(eng_cult.units[0].seal_resist == eng_base.units[0].seal_resist + 20, "Lv10 seal_cult must grant +20 seal_resist")

	eng_base.submit_player_command(BattleModels.BattleCommand.make(eng_base.units[0].instance_id, "sk_basic_attack", eng_base.units[1].instance_id))
	eng_cult.submit_player_command(BattleModels.BattleCommand.make(eng_cult.units[0].instance_id, "sk_basic_attack", eng_cult.units[1].instance_id))
	var ev_base: Array = eng_base.execute_round(false)
	var ev_cult: Array = eng_cult.execute_round(false)
	var dmg_base: int = _first_damage_by(ev_base, eng_base.units[0].instance_id)
	var dmg_cult: int = _first_damage_by(ev_cult, eng_cult.units[0].instance_id)
	_assert(dmg_cult > dmg_base and dmg_base > 0, "Lv10 atk_cult damage (%d) must strictly exceed Lv0 (%d)" % [dmg_cult, dmg_base])


func _first_damage_by(events: Array, actor_id: String) -> int:
	for ev in events:
		if str(ev.get("type", "")) == "damage" and str(ev.get("actor_id", "")) == actor_id:
			return int(ev.get("amount", 0))
	return 0


func _test_save_v1_and_v6_to_v7_migration() -> void:
	print("[M6b Test 4] 存檔 v1 -> v7 與 v6 -> v7 全鏈路向下相容遷移")
	var ser = SaveSerializer.new()
	var v1: Dictionary = {"schema_version": 1, "player": {"name": "M1元老", "level": 40}}
	var r1: Dictionary = ser.deserialize_and_migrate(JSON.stringify(v1))
	_assert(bool(r1["ok"]) and int(r1["data"]["schema_version"]) == SaveSerializer.CURRENT_SCHEMA_VERSION, "v1 save must migrate cleanly to v7")
	_assert(r1["data"].has("gems") and r1["data"].has("cultivation"), "v1->v7 must backfill gems and cultivation")

	var v6: Dictionary = ser.create_default_save()
	v6["schema_version"] = 6
	v6.erase("gems")
	v6.erase("cultivation")
	var r6: Dictionary = ser.deserialize_and_migrate(JSON.stringify(v6))
	_assert(bool(r6["ok"]) and int(r6["data"]["schema_version"]) == SaveSerializer.CURRENT_SCHEMA_VERSION, "v6 save must migrate cleanly to v7")
	_assert(GemSystem.get_gem_count(r6["data"]["gems"], "gem_ruby", 1) == 2, "v6->v7 must initialize starter gem bag")
