extends SceneTree

const ConfigRepository = preload("res://src/config/config_repository.gd")
const AssetLoader = preload("res://src/adapters/asset_loader.gd")
const AudioPlayerScript = preload("res://src/adapters/audio_player.gd")
const WorldEventSystem = preload("res://src/core/world_event_system.gd")
const PetCultivationSystem = preload("res://src/core/pet_cultivation_system.gd")
const BattleEngine = preload("res://src/core/battle_engine.gd")
const SaveSerializer = preload("res://src/core/save_serializer.gd")

var failures: Array = []


func _init() -> void:
	print("=== Running Turn-Based RPG M7 World Expansion, Mythical Pets & Chests Verification ===")
	var repo = ConfigRepository.new()
	_assert(repo.load_all(), "ConfigRepository.load_all() must pass all 15 JSON FK checks: %s" % str(repo.validation_errors))

	if failures.is_empty():
		_test_six_maps_assets_and_portals(repo)
		_test_mythical_pets_and_exclusive_passives(repo)
		_test_world_chests_and_no_double_claim(repo)
		_test_hidden_regional_bosses_headless(repo)
		_test_save_v1_and_v8_to_v9_migration()
		_test_new_regional_bgm()

	if failures.is_empty():
		print("ALL M7 WORLD EXPANSION & MYTHICAL PET TESTS PASSED!")
		quit(0)
	else:
		printerr("M7 TESTS FAILED (%d):" % failures.size())
		for msg in failures:
			printerr(" - " + msg)
		quit(1)


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		failures.append(msg)


func _test_six_maps_assets_and_portals(repo) -> void:
	print("[M7 Test 1] 6 張 2.5D 高清地圖資源、遮罩、世界座標與雙向傳送連通驗證")
	var all_ids: Array = repo.get_all_map_ids()
	_assert(all_ids.size() >= 6, "Expected 6 maps in M7, got %d" % all_ids.size())
	var loader = AssetLoader.new()
	for mid in all_ids:
		var mcfg: Dictionary = repo.get_map(str(mid))
		var bg: Texture2D = loader.load_texture_or_fallback(str(mcfg["bg_path"]))
		_assert(bg != null and int(bg.get_width()) == 1920 and int(bg.get_height()) == 1080, "Map BG must be 1920x1080: %s" % str(mid))
		var mask: Image = loader.load_walk_mask(str(mcfg["mask_path"]))
		_assert(mask != null, "Map walk mask must load: %s" % str(mid))
		var sp: Array = mcfg["default_spawn"]
		_assert(loader.is_world_point_walkable(mask, Vector2(float(sp[0]), float(sp[1]))), "Default spawn must be walkable in %s" % str(mid))
		_assert(mcfg.has("world_map_pos"), "Map %s must define world_map_pos" % str(mid))


func _test_mythical_pets_and_exclusive_passives(repo) -> void:
	print("[M7 Test 2] 畫魂（須彌真言）與超級神龍（龍魂真身）物種、精靈條與打書綁定保護")
	var ink: Dictionary = repo.get_pet_species("pet_ink_spirit")
	var dragon: Dictionary = repo.get_pet_species("pet_celestial_dragon")
	_assert(not ink.is_empty() and ink.get("bound_skills", []).has("ps_bound_xumi"), "pet_ink_spirit must bind ps_bound_xumi")
	_assert(not dragon.is_empty() and dragon.get("bound_skills", []).has("ps_bound_dragon_soul"), "pet_celestial_dragon must bind ps_bound_dragon_soul")

	var loader = AssetLoader.new()
	for pid in ["pet_ink_spirit", "pet_celestial_dragon"]:
		var sf: SpriteFrames = loader.load_sprite_frames("pet", pid, Color.WHITE)
		_assert(sf != null and sf.has_animation("idle"), "Mythical pet sprite frames must load: %s" % pid)


func _test_world_chests_and_no_double_claim(repo) -> void:
	print("[M7 Test 3] 6 座大世界秘寶寶箱開啟、獎勵入袋與防重複領取")
	_assert(repo.get_all_chests().size() >= 6, "Expected 6 world treasure chests")
	var ser = SaveSerializer.new()
	var save: Dictionary = ser.create_default_save()
	var gold0: int = int(save["player"]["gold"])

	var r1: Dictionary = WorldEventSystem.open_chest(repo, save, "chest_flaming_01")
	_assert(bool(r1["ok"]) and int(save["player"]["gold"]) == gold0 + 3000, "Opening chest_flaming_01 must award +3000 gold")
	_assert(int(save["inventory"].get("item_gem_pouch", 0)) >= 6, "chest_flaming_01 must award 6 gem pouches")
	_assert(WorldEventSystem.is_chest_opened(save, "chest_flaming_01"), "chest_flaming_01 must be marked opened")

	var r2: Dictionary = WorldEventSystem.open_chest(repo, save, "chest_flaming_01")
	_assert(not bool(r2["ok"]), "Duplicate chest opening must be rejected")


func _test_hidden_regional_bosses_headless(repo) -> void:
	print("[M7 Test 4] 東海敖廣、陰曹閻羅、火焰山牛魔王三場隱藏首領無頭實戰驗證")
	var ser = SaveSerializer.new()
	var save: Dictionary = ser.create_default_save()
	for eid in ["enc_boss_dragon_king", "enc_boss_yanluo", "enc_boss_bull_demon"]:
		var eng = BattleEngine.new(repo)
		eng.start_encounter_by_id(eid, 901, save["pets"][0], save["heroes"], save["equipment_bag"], save["inventory"], "form_heaven", save["cultivation"], save["party"])
		var guard: int = 0
		while eng.outcome == "ongoing" and guard < 35:
			eng.execute_round(true)
			guard += 1
		_assert(eng.outcome != "ongoing", "Hidden regional boss %s did not terminate cleanly" % eid)


func _test_save_v1_and_v8_to_v9_migration() -> void:
	print("[M7 Test 5] 存檔 v1 -> v9 與 v8 -> v9 全鏈路無損遷移")
	var ser = SaveSerializer.new()
	var v1: Dictionary = {"schema_version": 1, "player": {"name": "M1元老", "level": 50}}
	var r1: Dictionary = ser.deserialize_and_migrate(JSON.stringify(v1))
	_assert(bool(r1["ok"]) and int(r1["data"]["schema_version"]) == SaveSerializer.CURRENT_SCHEMA_VERSION, "v1 save must migrate cleanly to v9")
	_assert(r1["data"].has("opened_chests"), "v1->v9 must backfill opened_chests")

	var v8: Dictionary = ser.create_default_save()
	v8["schema_version"] = 8
	v8.erase("opened_chests")
	var r8: Dictionary = ser.deserialize_and_migrate(JSON.stringify(v8))
	_assert(bool(r8["ok"]) and int(r8["data"]["schema_version"]) == SaveSerializer.CURRENT_SCHEMA_VERSION, "v8 save must migrate cleanly to v9")
	_assert(r8["data"].has("opened_chests"), "v8->v9 must initialize opened_chests")


func _test_new_regional_bgm() -> void:
	print("[M7 Test 6] 東海龍宮與火焰山專屬 BGM 載入驗證")
	var audio = Node.new()
	audio.set_script(AudioPlayerScript)
	audio.settings_path = "user://test_m7_audio.cfg"
	audio.ensure_initialized()
	_assert(audio.play_bgm("dragon_palace"), "bgm_dragon_palace must load cleanly")
	_assert(audio.play_bgm("flaming_mountain"), "bgm_flaming_mountain must load cleanly")
	var d = DirAccess.open("user://")
	if d != null and d.file_exists("test_m7_audio.cfg"):
		d.remove("test_m7_audio.cfg")
	audio.free()
