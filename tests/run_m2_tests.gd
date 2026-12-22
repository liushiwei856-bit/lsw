extends SceneTree

const ConfigRepository = preload("res://src/config/config_repository.gd")
const SeededRng = preload("res://src/core/seeded_rng.gd")
const PetCultivationSystem = preload("res://src/core/pet_cultivation_system.gd")
const PetStatCalculator = preload("res://src/core/pet_stat_calculator.gd")
const BattleEngine = preload("res://src/core/battle_engine.gd")
const SaveSerializer = preload("res://src/core/save_serializer.gd")

var failures: Array = []


func _init() -> void:
	print("=== Running Turn-Based RPG M2 Pet Cultivation Headless Verification ===")
	var repo = ConfigRepository.new()
	_assert(repo.load_all(), "ConfigRepository.load_all() must pass all pets/drops/skills FK checks: %s" % str(repo.validation_errors))

	if failures.is_empty():
		_test_wash_determinism_and_pity(repo)
		_test_skill_book_bound_protection_and_dedup(repo)
		_test_pet_fusion_bounds_and_dedup(repo)
		_test_pet_stat_scaling_and_battle_integration(repo)
		_test_save_v2_to_v3_migration()
		_test_monte_carlo_2000_trials(repo)

	if failures.is_empty():
		print("ALL M2 HEADLESS TESTS PASSED!")
		quit(0)
	else:
		printerr("M2 HEADLESS TESTS FAILED (%d):" % failures.size())
		for msg in failures:
			printerr(" - " + msg)
		quit(1)


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		failures.append(msg)


func _test_wash_determinism_and_pity(repo) -> void:
	print("[M2 Test 1] 金柳露洗煉確定性與 10 抽珍品保底")
	var rng_a = SeededRng.new(31415)
	var rng_b = SeededRng.new(31415)
	var pet_a: Dictionary = PetCultivationSystem.create_pet_from_species("pet_flame_beast", repo, rng_a, "p_det_1", 30)
	var pet_b: Dictionary = PetCultivationSystem.create_pet_from_species("pet_flame_beast", repo, rng_b, "p_det_1", 30)
	var w_a: Dictionary = PetCultivationSystem.wash_pet(pet_a, repo, rng_a)
	var w_b: Dictionary = PetCultivationSystem.wash_pet(pet_b, repo, rng_b)
	_assert(JSON.stringify(w_a["pet"], "", true) == JSON.stringify(w_b["pet"], "", true), "Wash with identical seed must be deterministic")

	# Force pity counter = 9 -> 10th wash MUST trigger guaranteed high-tier & reset counter to 0
	var pity_pet: Dictionary = pet_a.duplicate(true)
	pity_pet["wash_pity_counter"] = 9
	var w_pity: Dictionary = PetCultivationSystem.wash_pet(pity_pet, repo, SeededRng.new(999))
	_assert(bool(w_pity.get("ok", false)), "Pity wash must succeed")
	_assert(bool(w_pity.get("pity_triggered", false)), "10th wash must trigger pity")
	_assert(bool(w_pity.get("is_high_tier", false)), "Pity wash must satisfy high-tier threshold")
	_assert(int(w_pity.get("pity_counter", -1)) == 0, "Pity counter must reset to 0 after high-tier hit")
	_assert(w_pity["pet"]["skills"].size() >= 3, "Pity wash must grant at least 3 replaceable skills")


func _test_skill_book_bound_protection_and_dedup(repo) -> void:
	print("[M2 Test 2] 打書覆蓋：綁定技 100% 免疫與重複打書攔截")
	var rng = SeededRng.new(777)
	var pet: Dictionary = PetCultivationSystem.create_pet_from_species("pet_flame_beast", repo, rng, "p_book_1", 30)
	pet["bound_skills"] = ["ps_bound_flame"]
	pet["skills"] = ["sk_triple_slash", "ps_high_crit"]

	# Duplicate skill must be rejected cleanly
	var dup_res: Dictionary = PetCultivationSystem.apply_skill_book(pet, "book_high_crit", repo, rng)
	_assert(not bool(dup_res.get("ok", true)), "Duplicate skill book must be rejected without mutating pet")

	# Apply 300 books in a row; bound skill must NEVER be overwritten and skills must stay unique
	var books: Array = repo.get_all_pet_book_item_ids()
	var current_pet: Dictionary = pet.duplicate(true)
	for step in range(300):
		var pick_book: String = str(books[step % books.size()])
		var res: Dictionary = PetCultivationSystem.apply_skill_book(current_pet, pick_book, repo, rng)
		if bool(res.get("ok", false)):
			current_pet = res["pet"]
		_assert(current_pet["bound_skills"].has("ps_bound_flame"), "Bound skill was overwritten at step %d!" % step)
		var seen: Dictionary = {}
		for sk in current_pet["skills"]:
			_assert(not seen.has(str(sk)), "Duplicate replaceable skill detected after book step %d: %s" % [step, str(sk)])
			seen[str(sk)] = true


func _test_pet_fusion_bounds_and_dedup(repo) -> void:
	print("[M2 Test 3] 雙寵合寵：防自我合寵、資質區間與技能池去重")
	var rng = SeededRng.new(2026)
	var pa: Dictionary = PetCultivationSystem.create_pet_from_species("pet_flame_beast", repo, rng, "pa_1", 30)
	var pb: Dictionary = PetCultivationSystem.create_pet_from_species("pet_thunder_hawk", repo, rng, "pb_1", 30)
	pa["skills"] = ["sk_triple_slash", "ps_high_crit", "ps_high_vanguard", "ps_high_swift"]
	pb["skills"] = ["sk_storm_aoe", "ps_high_crit", "ps_high_magic", "ps_high_fortitude"]

	# Reject self-fusion
	var self_res: Dictionary = PetCultivationSystem.fuse_pets(pa, pa, repo, rng)
	_assert(not bool(self_res.get("ok", true)), "Self-fusion must be rejected")

	var fuse_res: Dictionary = PetCultivationSystem.fuse_pets(pa, pb, repo, rng, "child_1")
	_assert(bool(fuse_res.get("ok", false)), "Valid dual-parent fusion must succeed")
	var child: Dictionary = fuse_res["child"]
	_assert(int(child.get("generation", 0)) == 2, "Fused child generation must increment to 2")
	_assert(child["bound_skills"].size() >= 1, "Fused child must retain its species bound skill")
	_assert(child["skills"].size() >= 1, "Fused child must retain at least 1 replaceable skill from non-empty pool")

	# Check zero duplicates across bound + replaceable skills
	var all_seen: Dictionary = {}
	for sk in child["bound_skills"]:
		all_seen[str(sk)] = true
	for sk in child["skills"]:
		_assert(not all_seen.has(str(sk)), "Fused child contains duplicate skill: %s" % str(sk))
		all_seen[str(sk)] = true

	# Check aptitude ceiling clamp (<= 1.08 * species max)
	var sp: Dictionary = repo.get_pet_species(str(child["species_id"]))
	for key in PetCultivationSystem.APTITUDE_KEYS:
		var hi: int = int(sp["aptitude_ranges"][key][1])
		var cap_max: int = int(floor(float(hi) * 1.08))
		var v: int = int(child["aptitudes"][key])
		_assert(v >= 100 and v <= cap_max, "Fused aptitude '%s' out of bounds: %d (max %d)" % [key, v, cap_max])


func _test_pet_stat_scaling_and_battle_integration(repo) -> void:
	print("[M2 Test 4] Lv10/50/100 面板驗算與 5v5 實戰出戰串接")
	var rng = SeededRng.new(888)
	var pet: Dictionary = PetCultivationSystem.create_pet_from_species("pet_nether_general", repo, rng, "pet_battle_hero", 30)
	pet["skills"] = ["sk_triple_slash", "ps_high_crit", "ps_high_vanguard", "ps_high_fortitude"]

	var prev_hp: int = 0
	for lv in [10, 50, 100]:
		var probe: Dictionary = pet.duplicate(true)
		probe["level"] = lv
		var st: Dictionary = PetStatCalculator.compute_stats(probe, repo)
		_assert(int(st["max_hp"]) > prev_hp, "Pet HP must monotonically increase with level")
		_assert(int(st["patk"]) > 0 and int(st["speed"]) > 0, "Pet combat stats must stay positive at Lv.%d" % lv)
		prev_hp = int(st["max_hp"])

	# Inject real cultivated pet into 5v5 BattleEngine
	var eng = BattleEngine.new(repo)
	eng.start_battle(repo.get_default_player_party_ids(), repo.get_default_enemy_party_ids(), 555, "drop_wild_patrol", 0, pet)
	var found_pet = null
	for u in eng.units:
		if u.team == "player" and u.template_id == "pet_battle_hero":
			found_pet = u
			break
	_assert(found_pet != null, "Cultivated active pet must replace default slot in 5v5 BattleEngine")
	if found_pet != null:
		var expected_st: Dictionary = PetStatCalculator.compute_stats(pet, repo)
		_assert(found_pet.max_hp == int(expected_st["max_hp"]), "Battle pet HP must match PetStatCalculator")
		_assert(found_pet.skills.has("sk_triple_slash"), "Battle pet must inherit active skills from cultivation")
		var evs: Array = eng.execute_round(true)
		_assert(not evs.is_empty(), "5v5 round with cultivated pet must execute cleanly")


func _test_save_v2_to_v3_migration() -> void:
	print("[M2 Test 5] 存檔 v2 -> v3 向下相容遷移檢查")
	var ser = SaveSerializer.new()
	var legacy_v2: Dictionary = {
		"schema_version": 2,
		"player": {"name": "M1老玩家", "level": 32, "exp": 400, "gold": 900, "map_id": "map_changan_outskirts", "pos_x": 500.0, "pos_y": 500.0},
		"party": ["hero_blade", "hero_mage", "hero_sealer", "hero_healer"],
		"pets": [
			{"template_id": "pet_vanguard", "name": "舊版赤焰", "aptitude_atk": 1480, "growth": 1.25, "skills": ["sk_basic_attack", "sk_triple_slash", "sk_defend"]}
		],
		"inventory": {"item_hp_pill": 5},
		"world_flags": {"battles_won": 4}
	}
	var res: Dictionary = ser.deserialize_and_migrate(JSON.stringify(legacy_v2))
	_assert(bool(res.get("ok", false)), "v2 save must migrate cleanly to v3")
	var d: Dictionary = res["data"]
	_assert(int(d.get("schema_version", 0)) == SaveSerializer.CURRENT_SCHEMA_VERSION, "Migrated schema_version must reach CURRENT_SCHEMA_VERSION")
	var pet0: Dictionary = d["pets"][0]
	_assert(int(pet0["aptitudes"]["atk"]) == 1480, "Migrated v2 pet must preserve aptitude_atk=1480")
	_assert(bool(pet0.get("is_active_battle_pet", false)), "Migrated v2 primary pet must be marked active")


func _test_monte_carlo_2000_trials(repo) -> void:
	print("[M2 Test 6] 2,000 次蒙地卡羅養成機率分布回歸驗證")
	var rng = SeededRng.new(123456)
	var pet: Dictionary = PetCultivationSystem.create_pet_from_species("pet_flame_beast", repo, rng, "mc_pet", 30)
	var high_hits: int = 0
	for _i in range(2000):
		var w: Dictionary = PetCultivationSystem.wash_pet(pet, repo, rng)
		pet = w["pet"]
		if bool(w["is_high_tier"]):
			high_hits += 1
	var hit_rate: float = float(high_hits) / 2000.0
	_assert(hit_rate >= 0.095 and hit_rate <= 0.145, "Expected wash high-tier rate ~11%% with 10-pity, got %.2f%%" % (hit_rate * 100.0))

	# Fusion 2000 trials (4+4 skills)
	var pa: Dictionary = PetCultivationSystem.create_pet_from_species("pet_flame_beast", repo, rng, "mc_pa", 30)
	var pb: Dictionary = PetCultivationSystem.create_pet_from_species("pet_thunder_hawk", repo, rng, "mc_pb", 30)
	pa["skills"] = ["sk_triple_slash", "ps_high_crit", "ps_high_vanguard", "ps_high_iron"]
	pb["skills"] = ["sk_storm_aoe", "sk_poison_mist", "ps_high_magic", "ps_high_swift"]
	var total_sk_sum: int = 0
	var sp_a_hits: int = 0
	for _j in range(2000):
		var f: Dictionary = PetCultivationSystem.fuse_pets(pa, pb, repo, rng)
		var ch: Dictionary = f["child"]
		total_sk_sum += ch["bound_skills"].size() + ch["skills"].size()
		if str(ch["species_id"]) == "pet_flame_beast":
			sp_a_hits += 1
	var avg_sk: float = float(total_sk_sum) / 2000.0
	var sp_a_rate: float = float(sp_a_hits) / 2000.0
	_assert(avg_sk >= 5.0 and avg_sk <= 5.9, "Expected 4+4 fusion avg skills ~5.4, got %.2f" % avg_sk)
	_assert(sp_a_rate >= 0.45 and sp_a_rate <= 0.55, "Expected 50/50 species inheritance, got %.2f%%" % (sp_a_rate * 100.0))
	print("   MC 2000 summary -> Wash High-Tier: %.2f%% | Fusion Avg Skills: %.2f | Species A: %.2f%%" % [hit_rate * 100.0, avg_sk, sp_a_rate * 100.0])
