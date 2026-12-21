extends SceneTree

const ConfigRepository = preload("res://src/config/config_repository.gd")
const BattleEngine = preload("res://src/core/battle_engine.gd")
const BattleModels = preload("res://src/core/battle_models.gd")
const BuffSystem = preload("res://src/core/buff_system.gd")
const ActionResolver = preload("res://src/core/action_resolver.gd")
const SeededRng = preload("res://src/core/seeded_rng.gd")
const SaveSerializer = preload("res://src/core/save_serializer.gd")
const SaveStorage = preload("res://src/adapters/save_storage.gd")

var failures: Array = []


func _init() -> void:
	print("=== Running Turn-Based RPG M1 Headless Verification ===")
	var repo = ConfigRepository.new()
	_assert(repo.load_all(), "ConfigRepository.load_all() should succeed without FK errors: %s" % str(repo.validation_errors))

	if failures.is_empty():
		_test_same_speed_tiebreaker_and_determinism(repo)
		_test_seal_and_damage_floor_and_counter_cap(repo)
		_test_save_migration_and_atomic_recovery()
		_test_100_headless_battles(repo)

	if failures.is_empty():
		print("ALL M1 HEADLESS TESTS PASSED!")
		quit(0)
	else:
		printerr("M1 HEADLESS TESTS FAILED (%d):" % failures.size())
		for msg in failures:
			printerr(" - " + msg)
		quit(1)


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		failures.append(msg)


func _test_same_speed_tiebreaker_and_determinism(repo) -> void:
	print("[Test 1] Same-speed tie-breaker & fixed-seed determinism")
	var eng = BattleEngine.new(repo)
	var u_enemy = BattleModels.UnitState.from_template(repo.get_unit("enemy_bandit_chief"), "enemy", 0)
	var u_player1 = BattleModels.UnitState.from_template(repo.get_unit("pet_vanguard"), "player", 4)
	var u_player0 = BattleModels.UnitState.from_template(repo.get_unit("hero_blade"), "player", 0)
	# All 3 units share exact speed=135; lock identical round_speed
	u_enemy.round_speed = 135.0
	u_player1.round_speed = 135.0
	u_player0.round_speed = 135.0

	var ordered: Array = eng.get_deterministic_speed_order([u_enemy, u_player1, u_player0])
	_assert(ordered[0].instance_id == u_player0.instance_id, "Tie-breaker failed: player slot 0 must act first")
	_assert(ordered[1].instance_id == u_player1.instance_id, "Tie-breaker failed: player slot 4 must act second")
	_assert(ordered[2].instance_id == u_enemy.instance_id, "Tie-breaker failed: enemy slot 0 must act third")

	# Fixed seed determinism check
	var eng_a = BattleEngine.new(repo)
	var eng_b = BattleEngine.new(repo)
	eng_a.start_battle(repo.get_default_player_party_ids(), repo.get_default_enemy_party_ids(), 4242)
	eng_b.start_battle(repo.get_default_player_party_ids(), repo.get_default_enemy_party_ids(), 4242)
	var ev_a: Array = eng_a.execute_round(true)
	var ev_b: Array = eng_b.execute_round(true)
	_assert(JSON.stringify(ev_a, "", true) == JSON.stringify(ev_b, "", true), "Same seed must produce identical event stream")


func _test_seal_and_damage_floor_and_counter_cap(repo) -> void:
	print("[Test 2] Seal blocking, damage floor vs extreme DEF, and counter recursion cap")
	var bs = BuffSystem.new()
	var resolver = ActionResolver.new()
	var rng = SeededRng.new(77)

	var attacker = BattleModels.UnitState.from_template(repo.get_unit("hero_blade"), "player", 0)
	var fortress = BattleModels.UnitState.from_template(repo.get_unit("enemy_guard"), "enemy", 0)
	fortress.pdef = 99999

	var dmg_res: Dictionary = resolver.compute_damage(attacker, fortress, 1.0, "physical", bs, rng)
	var dmg: int = int(dmg_res["damage"])
	_assert(dmg >= 1, "Damage floor must guarantee > 0 against extreme defense, got %d" % dmg)

	# Verify seal blocks physical attack and skills, but allows defend
	bs.apply_buff(attacker, repo.get_buff("buff_mind_seal"))
	var blocked_skill: String = bs.is_action_blocked(attacker, repo.get_skill("sk_triple_slash"))
	var blocked_defend: String = bs.is_action_blocked(attacker, repo.get_skill("sk_defend"))
	_assert(blocked_skill != "", "Mind seal must block offensive skills")
	_assert(blocked_defend == "", "Mind seal should still allow defend")

	# Verify counter-attack chain terminates safely (two 100% counter units)
	var eng = BattleEngine.new(repo)
	eng.start_battle(["hero_blade"], ["enemy_guard"], 99)
	for u in eng.units:
		u.hp = 50000
		u.max_hp = 50000
		var counter_cfg: Dictionary = repo.get_buff("buff_counter_stance").duplicate(true)
		counter_cfg["counter_chance"] = 1.0
		eng.buff_system.apply_buff(u, counter_cfg)
	eng.submit_player_command(BattleModels.BattleCommand.make(eng.units[0].instance_id, "sk_basic_attack", eng.units[1].instance_id))
	var round_ev: Array = eng.execute_round(false)
	var counter_count: int = 0
	for ev in round_ev:
		if str(ev.get("type", "")) == "counter_triggered":
			counter_count += 1
	_assert(counter_count <= BattleEngine.MAX_RECURSION_DEPTH * 2, "Counter-attack recursion must be bounded, got %d" % counter_count)


func _test_save_migration_and_atomic_recovery() -> void:
	print("[Test 3] Save v1->v2 migration, checksum tamper check, and atomic backup recovery")
	var ser = SaveSerializer.new()
	var legacy_v1: Dictionary = {
		"schema_version": 1,
		"player": {"name": "舊版測試員", "level": 12}
	}
	var res: Dictionary = ser.deserialize_and_migrate(JSON.stringify(legacy_v1))
	_assert(bool(res.get("ok", false)), "Legacy v1 save should migrate cleanly")
	var migrated: Dictionary = res.get("data", {})
	_assert(int(migrated.get("schema_version", 0)) == SaveSerializer.CURRENT_SCHEMA_VERSION, "Migrated save must update schema_version")
	_assert(migrated.has("pets") and migrated.has("world_flags"), "Migrated save must backfill pets and world_flags")

	# Tamper detection
	var serialized: String = ser.serialize(migrated)
	var tampered: String = serialized.replace("舊版測試員", "外掛修改者")
	var tamper_res: Dictionary = ser.deserialize_and_migrate(tampered)
	_assert(not bool(tamper_res.get("ok", true)), "Tampered save checksum must fail validation")

	# Atomic storage & backup recovery
	var storage = SaveStorage.new("user://")
	storage.delete_slot("test_slot")
	var s1: Dictionary = ser.create_default_save()
	s1["player"]["gold"] = 777
	_assert(bool(storage.save_atomic(s1, "test_slot").get("ok", false)), "First atomic save must succeed")

	var s2: Dictionary = ser.create_default_save()
	s2["player"]["gold"] = 999
	_assert(bool(storage.save_atomic(s2, "test_slot").get("ok", false)), "Second atomic save must create .bak")

	# Corrupt main file and verify automatic recovery from .bak
	var corrupt = FileAccess.open("user://test_slot.dat", FileAccess.WRITE)
	corrupt.store_string("{corrupted_json!!!")
	corrupt.close()
	var recovered: Dictionary = storage.load_with_recovery("test_slot")
	_assert(str(recovered.get("source", "")) == "backup", "Should recover from backup when main save is corrupted")
	_assert(int(recovered.get("data", {}).get("player", {}).get("gold", 0)) == 777, "Recovered backup must preserve previous valid gold=777")
	storage.delete_slot("test_slot")


func _test_100_headless_battles(repo) -> void:
	print("[Test 4] 100-battle headless simulation stability check")
	var victories: int = 0
	var defeats: int = 0
	var draws: int = 0

	for seed_i in range(1, 101):
		var eng = BattleEngine.new(repo)
		eng.start_battle(repo.get_default_player_party_ids(), repo.get_default_enemy_party_ids(), seed_i)
		var guard_steps: int = 0
		while eng.outcome == "ongoing" and guard_steps < 40:
			var events: Array = eng.execute_round(true)
			for ev in events:
				if str(ev.get("type", "")) == "damage":
					var amt: int = int(ev.get("amount", 0))
					_assert(amt > 0, "Seed %d produced non-positive damage: %d" % [seed_i, amt])
			guard_steps += 1
		_assert(eng.outcome != "ongoing", "Seed %d battle did not terminate (deadlock)" % seed_i)
		if eng.outcome == "victory":
			victories += 1
		elif eng.outcome == "defeat":
			defeats += 1
		else:
			draws += 1

	print("   100-battle summary -> Victory: %d, Defeat: %d, Draw: %d" % [victories, defeats, draws])
