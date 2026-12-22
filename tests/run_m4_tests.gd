extends SceneTree

const ConfigRepository = preload("res://src/config/config_repository.gd")
const AssetLoader = preload("res://src/adapters/asset_loader.gd")
const AudioPlayerScript = preload("res://src/adapters/audio_player.gd")
const BattleEngine = preload("res://src/core/battle_engine.gd")
const BattleModels = preload("res://src/core/battle_models.gd")
const HeroStatCalculator = preload("res://src/core/hero_stat_calculator.gd")
const EquipmentSystem = preload("res://src/core/equipment_system.gd")
const SaveSerializer = preload("res://src/core/save_serializer.gd")
const CharacterRigScript = preload("res://src/presentation/components/character_rig.gd")
const VfxPoolScript = preload("res://src/presentation/components/vfx_pool.gd")

var failures: Array = []


func _init() -> void:
	print("=== Running Turn-Based RPG M4 Beta Polish & 200-Battle Stress Verification ===")
	var repo = ConfigRepository.new()
	_assert(repo.load_all(), "ConfigRepository.load_all() must pass all 10 JSON FK checks: %s" % str(repo.validation_errors))

	if failures.is_empty():
		_test_turn_order_preview_and_combat_items(repo)
		_test_vfx_pool_and_hit_stop(repo)
		_test_item_audio_asset()
		_test_200_battle_full_difficulty_stress(repo)

	if failures.is_empty():
		print("ALL M4 BETA & 200-BATTLE STRESS TESTS PASSED!")
		quit(0)
	else:
		printerr("M4 BETA TESTS FAILED (%d):" % failures.size())
		for msg in failures:
			printerr(" - " + msg)
		quit(1)


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		failures.append(msg)


func _test_turn_order_preview_and_combat_items(repo) -> void:
	print("[M4 Test 1] 行動條順序預覽、金創藥/歸元丹結算與封印下使用道具反制")
	var ser = SaveSerializer.new()
	var save: Dictionary = ser.create_default_save()
	var eng = BattleEngine.new(repo)
	var start_inv: Dictionary = {"item_hp_pill": 2, "item_mp_pill": 1}
	eng.start_encounter_by_id("enc_wild_patrol", 404, save["pets"][0], save["heroes"], save["equipment_bag"], start_inv)

	# Verify turn order preview strictly sorted descending by round_speed
	var preview: Array = eng.get_turn_order_preview()
	_assert(preview.size() == 10, "5v5 turn order preview must list all 10 living units, got %d" % preview.size())
	for i in range(preview.size() - 1):
		_assert(float(preview[i]["round_speed"]) >= float(preview[i + 1]["round_speed"]) - 0.11, "Turn order preview must be descending by speed")

	# Injure hero_blade and drain hero_mage MP, AND apply buff_mind_seal to hero_blade
	var blade = eng.units[0]
	var mage = eng.units[1]
	blade.hp = 120
	mage.mp = 20
	eng.buff_system.apply_buff(blade, repo.get_buff("buff_mind_seal"))

	# Sealed blade uses item_hp_pill on self; mage uses item_mp_pill on self
	_assert(bool(eng.can_use_item("item_hp_pill")["ok"]), "item_hp_pill must be available")
	eng.submit_player_command(BattleModels.BattleCommand.make_item(blade.instance_id, "item_hp_pill", blade.instance_id))
	eng.submit_player_command(BattleModels.BattleCommand.make_item(mage.instance_id, "item_mp_pill", mage.instance_id))
	# Second mp pill must be rejected since only 1 held and already reserved
	_assert(not bool(eng.can_use_item("item_mp_pill")["ok"]), "Reserving last mp pill must block second simultaneous reservation")

	var evs: Array = eng.execute_round(true)
	var saw_hp_pill: bool = false
	var saw_mp_pill: bool = false
	for ev in evs:
		if str(ev.get("type", "")) == "item_used":
			if str(ev.get("item_id", "")) == "item_hp_pill" and int(ev.get("amount", 0)) >= 300:
				saw_hp_pill = true
			elif str(ev.get("item_id", "")) == "item_mp_pill" and int(ev.get("amount", 0)) >= 150:
				saw_mp_pill = true
	_assert(saw_hp_pill, "Sealed hero_blade must successfully consume item_hp_pill and restore HP")
	_assert(saw_mp_pill, "hero_mage must successfully consume item_mp_pill and restore MP")
	_assert(int(eng.consumed_items.get("item_hp_pill", 0)) == 1 and int(eng.consumed_items.get("item_mp_pill", 0)) == 1, "consumed_items must track exact usage")
	_assert(int(eng.battle_inventory.get("item_hp_pill", 0)) == 1 and int(eng.battle_inventory.get("item_mp_pill", 0)) == 0, "battle_inventory must decrement cleanly")


func _test_vfx_pool_and_hit_stop(repo) -> void:
	print("[M4 Test 2] VfxPool 固定容量零擴容回收與 CharacterRig Hit-Stop 凍結恢復")
	var pool = Node2D.new()
	pool.set_script(VfxPoolScript)
	pool.ensure_pool()
	_assert(pool.get_pool_capacity() == VfxPoolScript.POOL_SIZE, "VfxPool must pre-allocate exact POOL_SIZE slots")

	var styles: Array = ["slash", "crit", "magic", "heal", "seal", "item", "buff"]
	for i in range(45):
		pool.spawn_vfx(Vector2(600, 480), str(styles[i % styles.size()]), 2.0)
	_assert(pool.get_child_count() == VfxPoolScript.POOL_SIZE, "VfxPool must NEVER allocate new Nodes under burst load")
	_assert(pool.get_active_count() == VfxPoolScript.POOL_SIZE, "All VFX slots should be active after 45-burst")

	for _t in range(40):
		pool.advance_pool(0.03)
	_assert(pool.get_active_count() == 0, "All VFX slots must recycle cleanly to inactive")
	pool.free()

	# Hit-Stop test on CharacterRig
	var loader = AssetLoader.new()
	var sf: SpriteFrames = loader.load_sprite_frames("char", "hero_blade", Color("#b83b47"))
	var rig = Node2D.new()
	rig.set_script(CharacterRigScript)
	rig.setup("hs_test", "劍俠客", sf, true, true)
	var completed: Array = []
	rig.on_action_complete.connect(func(_id): completed.append(true))
	rig.set_state("Attack")
	rig.apply_hit_stop(0.08)
	_assert(rig.is_in_hit_stop(), "Rig must enter hit-stop freeze")
	# Advance 0.04s -> still frozen
	rig.advance_state(0.04)
	_assert(rig.is_in_hit_stop(), "Rig must remain frozen midway through hit-stop")
	# Advance 0.05s -> thawed; then complete attack cleanly
	rig.advance_state(0.05)
	_assert(not rig.is_in_hit_stop(), "Rig must recover from hit-stop deterministically")
	for _k in range(30):
		rig.advance_state(0.03)
	_assert(completed.size() == 1, "Rig must still emit on_action_complete after hit-stop recovery")
	rig.free()


func _test_item_audio_asset() -> void:
	print("[M4 Test 3] 戰鬥道具音效 sfx_combat_item 載入檢查")
	var audio = Node.new()
	audio.set_script(AudioPlayerScript)
	audio.settings_path = "user://test_m4_audio.cfg"
	audio.ensure_initialized()
	_assert(audio.play_sfx("combat", "item"), "sfx_combat_item.wav must load and play cleanly")
	var d = DirAccess.open("user://")
	if d != null and d.file_exists("test_m4_audio.cfg"):
		d.remove("test_m4_audio.cfg")
	audio.free()


func _build_squad_for_tier(repo, lv: int, equip_tier: int) -> Dictionary:
	var bag: Array = []
	var heroes: Array = []
	var slots: Array = repo.get_all_equipment_slot_ids()
	var h_ids: Array = ["hero_blade", "hero_mage", "hero_sealer", "hero_healer"]
	for i in range(h_ids.size()):
		var h: Dictionary = HeroStatCalculator.create_default_hero_state(str(h_ids[i]), lv, repo, true)
		for s in slots:
			var uid: String = "sim_%d_%s" % [i, str(s)]
			var eq: Dictionary = EquipmentSystem.create_starter_equipment(str(s), equip_tier, repo, uid)
			bag.append(eq)
			h["equipped"][str(s)] = uid
		heroes.append(h)
	var ser = SaveSerializer.new()
	var pet: Dictionary = ser.create_default_save()["pets"][0]
	pet["level"] = lv
	return {"heroes": heroes, "bag": bag, "pet": pet}


func _test_200_battle_full_difficulty_stress(repo) -> void:
	print("[M4 Test 4] 200 場全難度無頭壓測（4 關卡 x 50 場 = 200 場）")
	var scenarios: Array = [
		{"enc": "enc_wild_patrol", "lv": 30, "tier": 30},
		{"enc": "enc_boss_normal", "lv": 30, "tier": 30},
		{"enc": "enc_boss_hard", "lv": 35, "tier": 30},
		{"enc": "enc_boss_nightmare", "lv": 45, "tier": 50}
	]

	var total_battles: int = 0
	for sc in scenarios:
		var enc_id: String = str(sc["enc"])
		var squad: Dictionary = _build_squad_for_tier(repo, int(sc["lv"]), int(sc["tier"]))
		var wins: int = 0
		var defeats: int = 0
		var draws: int = 0
		var rounds_sum: int = 0

		for idx in range(1, 51):
			var eng = BattleEngine.new(repo)
			eng.start_encounter_by_id(enc_id, 2000 + total_battles * 13 + idx, squad["pet"], squad["heroes"], squad["bag"], {"item_hp_pill": 3, "item_mp_pill": 2})
			var guard: int = 0
			while eng.outcome == "ongoing" and guard < 35:
				var evs: Array = eng.execute_round(true)
				for ev in evs:
					if str(ev.get("type", "")) == "damage":
						_assert(int(ev.get("amount", 0)) > 0, "Non-positive damage in %s seed %d" % [enc_id, idx])
				guard += 1
			_assert(eng.outcome != "ongoing", "Deadlock detected in %s seed %d" % [enc_id, idx])
			rounds_sum += eng.round_number
			total_battles += 1
			if eng.outcome == "victory":
				wins += 1
			elif eng.outcome == "defeat":
				defeats += 1
			else:
				draws += 1

		print("   %-18s (50 battles) -> Win: %2d | Defeat: %2d | Draw: %2d | AvgRounds: %.1f" % [enc_id, wins, defeats, draws, float(rounds_sum) / 50.0])

	_assert(total_battles == 200, "Stress test must execute exactly 200 battles, got %d" % total_battles)
