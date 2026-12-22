extends SceneTree

const ConfigRepository = preload("res://src/config/config_repository.gd")
const AssetLoader = preload("res://src/adapters/asset_loader.gd")
const WorldEventSystem = preload("res://src/core/world_event_system.gd")
const BattleEngine = preload("res://src/core/battle_engine.gd")
const SaveSerializer = preload("res://src/core/save_serializer.gd")

var failures: Array = []


func _init() -> void:
	print("=== Running Turn-Based RPG M9 10-Map World & 12-Pet Roster Verification ===")
	var repo = ConfigRepository.new()
	_assert(repo.load_all(), "ConfigRepository.load_all() must pass all 17 JSON FK checks: %s" % str(repo.validation_errors))

	if failures.is_empty():
		_test_ten_maps_and_walk_masks(repo)
		_test_twelve_pets_and_spritesheets(repo)
		_test_ten_chests_and_new_regional_bosses(repo)

	if failures.is_empty():
		print("ALL M9 10-MAP & 12-PET EXPANSION TESTS PASSED!")
		quit(0)
	else:
		printerr("M9 TESTS FAILED (%d):" % failures.size())
		for msg in failures:
			printerr(" - " + msg)
		quit(1)


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		failures.append(msg)


func _test_ten_maps_and_walk_masks(repo) -> void:
	print("[M9 Test 1] 10 張 2.5D 夢幻經典地圖（含建鄴、傲來、花果山、天宮）資源與遮罩驗證")
	var all_ids: Array = repo.get_all_map_ids()
	_assert(all_ids.size() == 10, "Expected 10 maps in M9, got %d" % all_ids.size())
	var loader = AssetLoader.new()
	for mid in ["map_jianye_city", "map_aolai_country", "map_huaguo_mountain", "map_heavenly_palace"]:
		var mcfg: Dictionary = repo.get_map(mid)
		_assert(not mcfg.is_empty(), "Missing M9 map: %s" % mid)
		var bg: Texture2D = loader.load_texture_or_fallback(str(mcfg["bg_path"]))
		_assert(bg != null and int(bg.get_width()) == 1920 and int(bg.get_height()) == 1080, "Map BG must be 1920x1080: %s" % mid)
		var mask: Image = loader.load_walk_mask(str(mcfg["mask_path"]))
		var sp: Array = mcfg["default_spawn"]
		_assert(mask != null and loader.is_world_point_walkable(mask, Vector2(float(sp[0]), float(sp[1]))), "Spawn must be walkable in %s" % mid)


func _test_twelve_pets_and_spritesheets(repo) -> void:
	print("[M9 Test 2] 12 種經典召喚獸（海毛蟲/芙蓉/吸血鬼/大力/持國/泡泡等）配置與精靈條驗證")
	_assert(repo.pet_species.size() == 12, "Expected 12 pet species in M9, got %d" % repo.pet_species.size())
	var loader = AssetLoader.new()
	for pid in ["pet_sea_caterpillar", "pet_lotus_fairy", "pet_vampire", "pet_vajra_titan", "pet_pipa_guardian", "pet_super_bubble"]:
		var sp: Dictionary = repo.get_pet_species(pid)
		_assert(not sp.is_empty() and not sp.get("bound_skills", []).is_empty(), "M9 pet %s must have bound skill" % pid)
		var sf: SpriteFrames = loader.load_sprite_frames("pet", pid, Color.WHITE)
		_assert(sf != null and sf.has_animation("idle"), "M9 pet spritesheet must load: %s" % pid)


func _test_ten_chests_and_new_regional_bosses(repo) -> void:
	print("[M9 Test 3] 10 座大世界寶箱與傲來海盜／齊天幻影／二郎神無頭實戰驗證")
	_assert(repo.get_all_chests().size() == 10, "Expected 10 world chests in M9, got %d" % repo.get_all_chests().size())
	var ser = SaveSerializer.new()
	var save: Dictionary = ser.create_default_save()
	var res: Dictionary = WorldEventSystem.open_chest(repo, save, "chest_heaven_01")
	_assert(bool(res["ok"]) and int(res["gold"]) == 3600, "Opening chest_heaven_01 must award +3600 gold")

	for eid in ["enc_boss_aolai_pirate", "enc_boss_monkey_king", "enc_boss_erlang_shen"]:
		var eng = BattleEngine.new(repo)
		eng.start_encounter_by_id(eid, 1901, save["pets"][0], save["heroes"], save["equipment_bag"], save["inventory"], "form_heaven", save["cultivation"], save["party"])
		var guard: int = 0
		while eng.outcome == "ongoing" and guard < 35:
			eng.execute_round(true)
			guard += 1
		_assert(eng.outcome != "ongoing", "M9 regional boss %s did not terminate cleanly" % eid)
