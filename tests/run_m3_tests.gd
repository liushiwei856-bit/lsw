extends SceneTree

const ConfigRepository = preload("res://src/config/config_repository.gd")
const SeededRng = preload("res://src/core/seeded_rng.gd")
const HeroStatCalculator = preload("res://src/core/hero_stat_calculator.gd")
const EquipmentSystem = preload("res://src/core/equipment_system.gd")
const ActionResolver = preload("res://src/core/action_resolver.gd")
const BuffSystem = preload("res://src/core/buff_system.gd")
const BattleEngine = preload("res://src/core/battle_engine.gd")
const SaveSerializer = preload("res://src/core/save_serializer.gd")

var failures: Array = []


func _init() -> void:
	print("=== Running Turn-Based RPG M3a Hero 5-Stat & Equipment Headless Verification ===")
	var repo = ConfigRepository.new()
	_assert(repo.load_all(), "ConfigRepository.load_all() must pass all 7 JSON FK checks: %s" % str(repo.validation_errors))

	if failures.is_empty():
		_test_5stat_allocation_and_reset(repo)
		_test_stage_scaling_and_extreme_bounds(repo)
		_test_equipment_craft_pity_and_equip_rules(repo)
		_test_battle_integration_with_heroes_and_gear(repo)
		_test_save_v1_to_v4_and_v3_to_v4_migration()
		_test_monte_carlo_2000_crafts(repo)

	if failures.is_empty():
		print("ALL M3a HEADLESS TESTS PASSED!")
		quit(0)
	else:
		printerr("M3a HEADLESS TESTS FAILED (%d):" % failures.size())
		for msg in failures:
			printerr(" - " + msg)
		quit(1)


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		failures.append(msg)


func _test_5stat_allocation_and_reset(repo) -> void:
	print("[M3a Test 1] 5 屬性自由加點、門派推薦分配、洗點重置與升級解鎖")
	var hero: Dictionary = HeroStatCalculator.create_default_hero_state("hero_blade", 30, repo, false)
	_assert(HeroStatCalculator.get_unspent_points(hero, repo) == 150, "Lv30 unallocated hero must have 150 unspent points")

	# Allocate 40 str
	var a1: Dictionary = HeroStatCalculator.allocate_stat(hero, "str", 40, repo)
	_assert(bool(a1["ok"]) and int(a1["unspent_after"]) == 110, "Allocating 40 STR must leave 110 unspent")
	hero = a1["hero"]

	# Recommended allocation consumes all remaining 110 points cleanly
	var rec: Dictionary = HeroStatCalculator.apply_recommended_allocation(hero, repo)
	_assert(bool(rec["ok"]) and HeroStatCalculator.get_unspent_points(rec["hero"], repo) == 0, "Recommended alloc must spend all remaining points")
	hero = rec["hero"]

	# Overspending rejected
	var over: Dictionary = HeroStatCalculator.allocate_stat(hero, "agi", 5, repo)
	_assert(not bool(over["ok"]), "Overspending when unspent=0 must be rejected")

	# Level up Lv30 -> Lv31 unlocks +5 potential points
	hero = HeroStatCalculator.sync_level(hero, 31)
	_assert(HeroStatCalculator.get_unspent_points(hero, repo) == 5, "Leveling 30->31 must unlock +5 free points")

	# Reset returns all 150 spent points (total 155 unspent at Lv31)
	var rst: Dictionary = HeroStatCalculator.reset_allocation(hero, repo)
	_assert(bool(rst["ok"]) and int(rst["refunded_points"]) == 150 and int(rst["unspent_after"]) == 155, "Reset must refund exact 150 spent points")


func _test_stage_scaling_and_extreme_bounds(repo) -> void:
	print("[M3a Test 2] Lv10/50/100 四大門派面板驗算與極端流派防崩壞檢查")
	for cid in ["hero_blade", "hero_mage", "hero_sealer", "hero_healer"]:
		var prev_hp: int = 0
		for lv in [10, 50, 100]:
			var h: Dictionary = HeroStatCalculator.create_default_hero_state(cid, lv, repo, true)
			var st: Dictionary = HeroStatCalculator.compute_hero_stats(h, [], repo)
			_assert(int(st["max_hp"]) > prev_hp, "%s HP must monotonically rise at Lv.%d" % [cid, lv])
			_assert(int(st["patk"]) > 0 and int(st["matk"]) > 0 and int(st["speed"]) > 0, "%s stats must stay positive at Lv.%d" % [cid, lv])
			prev_hp = int(st["max_hp"])

	# Extreme Lv100: 5-STR Blade vs 5-END Healer -> damage floor guarantees > 0
	var blade: Dictionary = HeroStatCalculator.create_default_hero_state("hero_blade", 100, repo, false)
	blade["allocated"]["str"] = 500
	var tank: Dictionary = HeroStatCalculator.create_default_hero_state("hero_healer", 100, repo, false)
	tank["allocated"]["end"] = 500
	var u_blade = HeroStatCalculator.to_unit_state(blade, [], repo, "player", 0)
	var u_tank = HeroStatCalculator.to_unit_state(tank, [], repo, "enemy", 0)
	var resolver = ActionResolver.new()
	var bs = BuffSystem.new()
	var dmg_res: Dictionary = resolver.compute_damage(u_blade, u_tank, 1.0, "physical", bs, SeededRng.new(7))
	_assert(int(dmg_res["damage"]) >= 1, "5-STR vs 5-END at Lv100 must trigger positive MinRatio damage floor")

	# Extreme 5-AGI Sealer with max seal_hit must stay clamped <= 0.85
	var sealer: Dictionary = HeroStatCalculator.create_default_hero_state("hero_sealer", 100, repo, false)
	sealer["allocated"]["agi"] = 500
	var u_sealer = HeroStatCalculator.to_unit_state(sealer, [], repo, "player", 2)
	u_sealer.seal_hit += 50
	var chance: float = resolver.compute_control_hit_chance(u_sealer, u_tank, 0.62)
	_assert(chance <= ActionResolver.SEAL_MAX_CHANCE + 0.0001 and chance >= ActionResolver.SEAL_MIN_CHANCE - 0.0001, "Control chance must stay clamped [0.05, 0.85], got %.3f" % chance)


func _test_equipment_craft_pity_and_equip_rules(repo) -> void:
	print("[M3a Test 3] 6 部位裝備打造確定性、10 抽珍品保底、穿戴互斥與分解保護")
	var r1 = SeededRng.new(9090)
	var r2 = SeededRng.new(9090)
	var c1: Dictionary = EquipmentSystem.craft_equipment("weapon", 50, 0, repo, r1, "eq_det_1")
	var c2: Dictionary = EquipmentSystem.craft_equipment("weapon", 50, 0, repo, r2, "eq_det_1")
	_assert(JSON.stringify(c1["item"], "", true) == JSON.stringify(c2["item"], "", true), "Crafting with same seed must be deterministic")

	# Pity counter = 9 -> 10th craft MUST trigger high-tier + blue affix + reset pity to 0
	var cp: Dictionary = EquipmentSystem.craft_equipment("boots", 30, 9, repo, SeededRng.new(123), "eq_pity_boots")
	_assert(bool(cp["ok"]) and bool(cp["pity_triggered"]), "10th craft must trigger pity")
	_assert(bool(cp["is_high_tier"]) and int(cp["next_pity_counter"]) == 0, "Pity craft must produce high-tier and reset counter to 0")
	var b_item: Dictionary = cp["item"]
	_assert(str(b_item["blue_affix"]) != "", "Pity craft must guarantee a blue affix")
	var af_cfg: Dictionary = repo.get_blue_affix(str(b_item["blue_affix"]))
	_assert(af_cfg.get("allowed_slots", []).has("boots"), "Crafted blue affix must belong to boots allowed_slots")

	# Equip level guard (Lv30 hero cannot equip Lv50 gear)
	var h0: Dictionary = HeroStatCalculator.create_default_hero_state("hero_blade", 30, repo, true)
	var h1: Dictionary = HeroStatCalculator.create_default_hero_state("hero_sealer", 30, repo, true)
	var heroes: Array = [h0, h1]
	var bag: Array = [b_item, c1["item"]]

	var fail_lv: Dictionary = EquipmentSystem.equip_item(0, "eq_det_1", heroes, bag)
	_assert(not bool(fail_lv["ok"]), "Lv30 hero must not be allowed to equip Lv50 weapon")

	# Equip Lv30 boots on hero 0 -> preview delta must match actual stat increase
	var pv: Dictionary = HeroStatCalculator.preview_equip_delta(heroes[0], b_item, bag, repo)
	_assert(int(pv["delta"]["speed"]) > 0, "Equipping boots preview must show positive SPD delta")
	var ok_eq: Dictionary = EquipmentSystem.equip_item(0, "eq_pity_boots", heroes, bag)
	_assert(bool(ok_eq["ok"]), "Lv30 hero must cleanly equip Lv30 boots")

	# Cannot dismantle equipped gear
	var dis_fail: Dictionary = EquipmentSystem.dismantle_item("eq_pity_boots", heroes, bag, repo)
	_assert(not bool(dis_fail["ok"]), "Equipped item must be protected from dismantling")

	# Exclusive ownership: equipping same uid on hero 1 must unequip from hero 0
	var ok_swap: Dictionary = EquipmentSystem.equip_item(1, "eq_pity_boots", heroes, bag)
	_assert(bool(ok_swap["ok"]) and str(heroes[0]["equipped"]["boots"]) == "" and str(heroes[1]["equipped"]["boots"]) == "eq_pity_boots", "Equipment ownership must stay exclusive across heroes")

	# Unequip and dismantle succeeds with gold refund
	_assert(bool(EquipmentSystem.unequip_slot(heroes[1], "boots")["ok"]), "Unequip must succeed")
	var dis_ok: Dictionary = EquipmentSystem.dismantle_item("eq_pity_boots", heroes, bag, repo)
	_assert(bool(dis_ok["ok"]) and int(dis_ok["refund_gold"]) > 0, "Dismantling unequipped item must refund gold")


func _test_battle_integration_with_heroes_and_gear(repo) -> void:
	print("[M3a Test 4] 主角加點與裝備面板實戰串接 5v5 BattleEngine")
	var ser = SaveSerializer.new()
	var save: Dictionary = ser.create_default_save()
	var eng = BattleEngine.new(repo)
	eng.start_battle(
		repo.get_default_player_party_ids(),
		repo.get_default_enemy_party_ids(),
		777,
		"drop_wild_patrol",
		0,
		save["pets"][0],
		save["heroes"],
		save["equipment_bag"]
	)

	var expected_blade: Dictionary = HeroStatCalculator.compute_hero_stats(save["heroes"][0], save["equipment_bag"], repo)
	var battle_blade = null
	for u in eng.units:
		if u.team == "player" and u.template_id == "hero_blade":
			battle_blade = u
			break
	_assert(battle_blade != null, "hero_blade must exist in 5v5 BattleEngine")
	if battle_blade != null:
		_assert(battle_blade.patk == int(expected_blade["patk"]) and battle_blade.max_hp == int(expected_blade["max_hp"]), "BattleEngine hero_blade must use exact HeroStatCalculator stats")
		var evs: Array = eng.execute_round(true)
		_assert(not evs.is_empty(), "5v5 round with hero states + equipment + cultivated pet must execute cleanly")


func _test_save_v1_to_v4_and_v3_to_v4_migration() -> void:
	print("[M3a Test 5] 存檔 v1 -> v4 與 v3 -> v4 全鏈路向下相容遷移")
	var ser = SaveSerializer.new()
	var legacy_v1: Dictionary = {"schema_version": 1, "player": {"name": "M1元老", "level": 35}}
	var r1: Dictionary = ser.deserialize_and_migrate(JSON.stringify(legacy_v1))
	_assert(bool(r1["ok"]) and int(r1["data"]["schema_version"]) == SaveSerializer.CURRENT_SCHEMA_VERSION, "v1 save must migrate cleanly to v4")
	_assert(r1["data"]["heroes"].size() == 4 and r1["data"]["equipment_bag"].size() >= 4, "v1->v4 migration must initialize 4 heroes and starter gear")
	_assert(int(r1["data"]["heroes"][0]["level"]) == 35, "Migrated heroes must inherit legacy player level=35")

	var legacy_v3: Dictionary = {
		"schema_version": 3,
		"player": {"name": "M2玩家", "level": 40, "exp": 200, "gold": 1500, "map_id": "map_changan_outskirts", "pos_x": 420.0, "pos_y": 540.0},
		"party": ["hero_blade", "hero_mage", "hero_sealer", "hero_healer"],
		"pets": ser.create_default_save()["pets"],
		"inventory": {"item_pet_dew": 9},
		"world_flags": {"battles_won": 12, "total_washes": 5}
	}
	var r3: Dictionary = ser.deserialize_and_migrate(JSON.stringify(legacy_v3))
	_assert(bool(r3["ok"]) and int(r3["data"]["schema_version"]) == SaveSerializer.CURRENT_SCHEMA_VERSION, "v3 save must migrate cleanly to v4")
	_assert(int(r3["data"]["inventory"]["item_pet_dew"]) == 9 and int(r3["data"]["inventory"]["item_craft_iron"]) == 10, "v3->v4 must preserve existing inventory and backfill craft iron")


func _test_monte_carlo_2000_crafts(repo) -> void:
	print("[M3a Test 6] 2,000 次裝備打造蒙地卡羅保底與藍字率回歸檢查")
	var rng = SeededRng.new(654321)
	var pity: int = 0
	var high_hits: int = 0
	var blue_hits: int = 0
	for _i in range(2000):
		var r: Dictionary = EquipmentSystem.craft_equipment("weapon", 50, pity, repo, rng)
		pity = int(r["next_pity_counter"])
		if bool(r["is_high_tier"]):
			high_hits += 1
		if str(r["item"]["blue_affix"]) != "":
			blue_hits += 1
	var hi_rate: float = float(high_hits) / 2000.0
	var blue_rate: float = float(blue_hits) / 2000.0
	_assert(hi_rate >= 0.125 and hi_rate <= 0.195, "Expected high-tier rate ~15.6%% with 10-pity, got %.2f%%" % (hi_rate * 100.0))
	_assert(blue_rate >= 0.23 and blue_rate <= 0.33, "Expected blue affix rate ~27%%, got %.2f%%" % (blue_rate * 100.0))
	print("   MC 2000 summary -> High-Tier: %.2f%% | Blue Affix: %.2f%%" % [hi_rate * 100.0, blue_rate * 100.0])
