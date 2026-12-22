extends SceneTree

const ConfigRepository = preload("res://src/config/config_repository.gd")
const PartySystem = preload("res://src/core/party_system.gd")
const BattleEngine = preload("res://src/core/battle_engine.gd")
const BattleModels = preload("res://src/core/battle_models.gd")
const SaveSerializer = preload("res://src/core/save_serializer.gd")

var failures: Array = []


func _init() -> void:
	print("=== Running Turn-Based RPG M6a Rage/Stunts & 6-Choose-4 Party Verification ===")
	var repo = ConfigRepository.new()
	_assert(repo.load_all(), "ConfigRepository.load_all() must pass all 14 JSON FK checks: %s" % str(repo.validation_errors))

	if failures.is_empty():
		_test_sp_and_rage_belt_discount(repo)
		_test_stunt_blood_break_and_luohan_and_cleanse(repo)
		_test_party_6_choose_4_and_new_partners_combat(repo)
		_test_save_v1_and_v7_to_v8_migration()

	if failures.is_empty():
		print("ALL M6a RAGE, STUNTS & FREE PARTY TESTS PASSED!")
		quit(0)
	else:
		printerr("M6a TESTS FAILED (%d):" % failures.size())
		for msg in failures:
			printerr(" - " + msg)
		quit(1)


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		failures.append(msg)


func _test_sp_and_rage_belt_discount(repo) -> void:
	print("[M6a Test 1] 憤怒值上限 (0-150)、受擊回怒與憤怒腰帶 -20% 消耗")
	var ser = SaveSerializer.new()
	var save: Dictionary = ser.create_default_save()

	var eng = BattleEngine.new(repo)
	eng.start_encounter_by_id("enc_wild_patrol", 601, save["pets"][0], save["heroes"], save["equipment_bag"], save["inventory"])
	var blade = eng.units[0]
	var healer = eng.units[3]

	_assert(blade.stunts.has("stunt_blood_break") and blade.skills.has("stunt_blood_break"), "Hero Blade starter weapon must unlock stunt_blood_break")
	_assert(is_equal_approx(healer.rage_cost_mult, 0.80), "Hero Healer starter rage belt must apply 0.80 rage_cost_mult")
	_assert(healer.get_effective_sp_cost(150) == 120, "150 SP stunt with rage belt must cost exact 120 SP")

	_assert(not bool(eng.can_use_skill(blade, "stunt_blood_break")["ok"]), "stunt_blood_break (80 SP) must be blocked at 50 SP")
	blade.add_sp(999)
	_assert(blade.sp == 150, "SP must clamp strictly at max_sp = 150")
	_assert(bool(eng.can_use_skill(blade, "stunt_blood_break")["ok"]), "stunt_blood_break must be usable at 150 SP")


func _test_stunt_blood_break_and_luohan_and_cleanse(repo) -> void:
	print("[M6a Test 2] 三大經典特技：破血狂攻二連斬、羅漢金鐘法傷減半、晶清訣淨化回血")
	var ser = SaveSerializer.new()
	var save: Dictionary = ser.create_default_save()

	var eng_bb = BattleEngine.new(repo)
	eng_bb.start_battle(["hero_blade"], ["enemy_guard"], 701, "drop_wild_patrol", 0, {}, save["heroes"], save["equipment_bag"])
	var blade = eng_bb.units[0]
	var guard = eng_bb.units[1]
	blade.sp = 100
	eng_bb.submit_player_command(BattleModels.BattleCommand.make(blade.instance_id, "stunt_blood_break", guard.instance_id))
	var ev_bb: Array = eng_bb.execute_round(false)
	var hit_cnt: int = 0
	for ev in ev_bb:
		if str(ev.get("type", "")) == "damage" and str(ev.get("actor_id", "")) == blade.instance_id:
			hit_cnt += 1
	_assert(hit_cnt == 2, "stunt_blood_break must deal exact 2 hits, got %d" % hit_cnt)
	_assert(blade.sp <= 100 - 80 + 45, "stunt_blood_break must deduct 80 SP")
	var has_exhausted: bool = false
	for b in blade.buffs:
		if b.buff_id == "buff_exhausted":
			has_exhausted = true
	_assert(not has_exhausted, "stunt_blood_break must NOT inflict buff_exhausted")

	var eng_m1 = BattleEngine.new(repo)
	eng_m1.start_battle(["hero_mage"], ["enemy_fox_mage"], 702, "drop_wild_patrol", 0, {}, save["heroes"], save["equipment_bag"])
	var eng_m2 = BattleEngine.new(repo)
	eng_m2.start_battle(["hero_mage"], ["enemy_fox_mage"], 702, "drop_wild_patrol", 0, {}, save["heroes"], save["equipment_bag"])
	eng_m2.buff_system.apply_buff(eng_m2.units[0], repo.get_buff("buff_luohan_shield"))
	var d_no_lh: int = int(eng_m1.resolver.compute_damage(eng_m1.units[1], eng_m1.units[0], 1.0, "magic", eng_m1.buff_system, eng_m1.rng)["damage"])
	var d_with_lh: int = int(eng_m2.resolver.compute_damage(eng_m2.units[1], eng_m2.units[0], 1.0, "magic", eng_m2.buff_system, eng_m2.rng)["damage"])
	_assert(d_with_lh <= int(ceil(float(d_no_lh) * 0.55)), "Luohan Shield must halve magic damage (%d vs %d)" % [d_with_lh, d_no_lh])

	var eng_cc = BattleEngine.new(repo)
	eng_cc.start_battle(["hero_sealer"], ["enemy_guard"], 703, "drop_wild_patrol", 0, {}, save["heroes"], save["equipment_bag"])
	var sealer = eng_cc.units[0]
	sealer.sp = 150
	sealer.hp = int(sealer.max_hp / 2)
	eng_cc.buff_system.apply_buff(sealer, repo.get_buff("buff_poison"))
	eng_cc.submit_player_command(BattleModels.BattleCommand.make(sealer.instance_id, "stunt_crystal_cleanse", sealer.instance_id))
	var ev_cc: Array = eng_cc.execute_round(false)
	var saw_cleanse: bool = false
	var saw_heal: bool = false
	for ev in ev_cc:
		if str(ev.get("type", "")) == "cleanse":
			saw_cleanse = true
		if str(ev.get("type", "")) == "heal" and str(ev.get("target_id", "")) == sealer.instance_id:
			saw_heal = true
	_assert(saw_cleanse and saw_heal, "stunt_crystal_cleanse must emit both cleanse and heal events")


func _test_party_6_choose_4_and_new_partners_combat(repo) -> void:
	print("[M6a Test 3] 6 選 4 自由編隊規則與狂獅戰將／幽冥判官實戰出戰")
	var ser = SaveSerializer.new()
	var save: Dictionary = ser.create_default_save()
	_assert(save["heroes"].size() == 6, "Default v8 save must contain all 6 heroes")

	_assert(not bool(PartySystem.toggle_member("hero_lion", save)["ok"]), "Cannot exceed 4 active heroes")
	_assert(bool(PartySystem.toggle_member("hero_blade", save)["ok"]), "Removing hero_blade must succeed")
	_assert(bool(PartySystem.toggle_member("hero_healer", save)["ok"]), "Removing hero_healer must succeed")
	_assert(bool(PartySystem.toggle_member("hero_lion", save)["ok"]), "Adding hero_lion must succeed")
	_assert(bool(PartySystem.toggle_member("hero_judge", save)["ok"]), "Adding hero_judge must succeed")
	_assert(bool(PartySystem.set_leader("hero_lion", save)["ok"]), "Setting hero_lion as leader must succeed")
	var active: Array = PartySystem.get_active_party(save)
	_assert(active.size() == 4 and str(active[0]) == "hero_lion" and active.has("hero_judge"), "Active party must have hero_lion as leader and include hero_judge")

	var eng = BattleEngine.new(repo)
	eng.start_encounter_by_id("enc_wild_patrol", 888, save["pets"][0], save["heroes"], save["equipment_bag"], save["inventory"], "form_heaven", save["cultivation"], active)
	_assert(eng.units[0].template_id == "hero_lion", "Slot 0 battle unit must be hero_lion")
	var guard: int = 0
	while eng.outcome == "ongoing" and guard < 35:
		eng.execute_round(true)
		guard += 1
	_assert(eng.outcome != "ongoing", "Custom Lion+Judge 5v5 battle must terminate cleanly")


func _test_save_v1_and_v7_to_v8_migration() -> void:
	print("[M6a Test 4] 存檔 v1 -> v8 與 v7 -> v8 全鏈路無損遷移")
	var ser = SaveSerializer.new()
	var v1: Dictionary = {"schema_version": 1, "player": {"name": "M1元老", "level": 42}}
	var r1: Dictionary = ser.deserialize_and_migrate(JSON.stringify(v1))
	_assert(bool(r1["ok"]) and int(r1["data"]["schema_version"]) == SaveSerializer.CURRENT_SCHEMA_VERSION, "v1 save must migrate cleanly to v8")
	_assert(r1["data"]["heroes"].size() == 6, "v1->v8 must backfill all 6 heroes including hero_lion & hero_judge")

	var v7: Dictionary = ser.create_default_save()
	v7["schema_version"] = 7
	v7["heroes"] = v7["heroes"].slice(0, 4)
	var r7: Dictionary = ser.deserialize_and_migrate(JSON.stringify(v7))
	_assert(bool(r7["ok"]) and int(r7["data"]["schema_version"]) == SaveSerializer.CURRENT_SCHEMA_VERSION, "v7 save must migrate cleanly to v8")
	_assert(r7["data"]["heroes"].size() == 6, "v7->v8 must backfill hero_lion & hero_judge")
