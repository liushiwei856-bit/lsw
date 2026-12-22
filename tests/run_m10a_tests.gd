extends SceneTree

const ConfigRepository = preload("res://src/config/config_repository.gd")
const AssetLoader = preload("res://src/adapters/asset_loader.gd")
const PathfindingSystem = preload("res://src/core/pathfinding_system.gd")
const EncounterStepSystem = preload("res://src/core/encounter_step_system.gd")
const SeededRng = preload("res://src/core/seeded_rng.gd")
const SaveSerializer = preload("res://src/core/save_serializer.gd")

var failures: Array = []


func _init() -> void:
	print("=== Running Turn-Based RPG M10a 4x Chunked Maps, A* Minimap & Random Encounters Verification ===")
	var repo = ConfigRepository.new()
	_assert(repo.load_all(), "ConfigRepository.load_all() must pass all 17 JSON FK checks: %s" % str(repo.validation_errors))

	if failures.is_empty():
		_test_chunked_large_maps_and_masks(repo)
		_test_astar_obstacle_avoidance()
		_test_random_encounters_and_repel_incense(repo)
		_test_save_v1_and_v10_to_v11_migration()

	if failures.is_empty():
		print("ALL M10a CHUNKED MAP, A* PATHFINDING & ENCOUNTER TESTS PASSED!")
		quit(0)
	else:
		printerr("M10a TESTS FAILED (%d):" % failures.size())
		for msg in failures:
			printerr(" - " + msg)
		quit(1)


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		failures.append(msg)


func _test_chunked_large_maps_and_masks(repo) -> void:
	print("[M10a Test 1] 長安城與江南野外 4 倍面積 (3840x2160) 2x2 分塊貼圖與大遮罩驗證")
	var loader = AssetLoader.new()
	for mid in ["map_changan_city", "map_changan_outskirts"]:
		var mcfg: Dictionary = repo.get_map(mid)
		var ws: Array = mcfg.get("world_size", [])
		_assert(ws.size() == 2 and int(ws[0]) == 3840 and int(ws[1]) == 2160, "%s must be 3840x2160" % mid)
		var tiles: Array = mcfg.get("tile_paths", [])
		_assert(tiles.size() == 2 and tiles[0].size() == 2, "%s must define 2x2 tile_paths" % mid)
		for row in tiles:
			for tp in row:
				var tex: Texture2D = loader.load_texture_or_fallback(str(tp))
				_assert(tex != null and int(tex.get_width()) == 1920 and int(tex.get_height()) == 1080, "Tile must be 1920x1080: %s" % str(tp))
		var mask: Image = loader.load_walk_mask(str(mcfg["mask_path"]))
		var sp: Array = mcfg["default_spawn"]
		_assert(mask != null and loader.is_world_point_walkable(mask, Vector2(float(sp[0]), float(sp[1])), Vector2(3840.0, 2160.0)), "Large map spawn must be walkable in %s" % mid)


func _test_astar_obstacle_avoidance() -> void:
	print("[M10a Test 2] 純邏輯層 8 方向 A* 跨屏尋路繞障驗證")
	# Build a 20x12 grid with a vertical wall at x=10, y=1..9 (gap at y=0 and y=10..11)
	var grid: Dictionary = PathfindingSystem.build_grid(20, 12, func(x: int, y: int):
		if x == 10 and y >= 1 and y <= 9:
			return false
		return true
	)
	var path: Array = PathfindingSystem.find_path(grid, Vector2i(2, 5), Vector2i(17, 5))
	_assert(not path.is_empty(), "A* must find a valid detour around the wall")
	_assert(path[path.size() - 1] == Vector2i(17, 5), "A* path must end at exact goal cell")
	for c in path:
		_assert(not (c.x == 10 and c.y >= 1 and c.y <= 9), "A* path must never pass through blocked wall cell %s" % str(c))


func _test_random_encounters_and_repel_incense(repo) -> void:
	print("[M10a Test 3] 野外暗雷步數觸發與攝妖香免疫機制驗證")
	var ser = SaveSerializer.new()
	var save: Dictionary = ser.create_default_save()
	var wild_cfg: Dictionary = repo.get_map("map_changan_outskirts")
	var city_cfg: Dictionary = repo.get_map("map_changan_city")
	var rng = SeededRng.new(10101)
	var st: Dictionary = {"pixel_accum": 0.0, "steps_since_last": 0}

	# Safe city never triggers random encounters
	for _i in range(40):
		var cr: Dictionary = EncounterStepSystem.evaluate_step(st, 96.0, city_cfg, save, rng)
		_assert(not bool(cr["triggered"]), "Safe city must never trigger random encounters")

	# Repel incense blocks encounters when player_lv >= map_lv
	var use_r: Dictionary = EncounterStepSystem.use_repel_incense(save)
	_assert(bool(use_r["ok"]) and int(save["player"]["repel_steps"]) == 300, "Using repel incense must grant 300 repel_steps")
	for _i in range(30):
		var rr: Dictionary = EncounterStepSystem.evaluate_step(st, 96.0, wild_cfg, save, rng)
		_assert(not bool(rr["triggered"]) and bool(rr["repelled"]), "Active repel incense must block lower-level wild encounters")

	# Without repel incense, walking in wild map must eventually trigger an encounter
	save["player"]["repel_steps"] = 0
	var triggered_once: bool = false
	for _i in range(120):
		var wr: Dictionary = EncounterStepSystem.evaluate_step(st, 96.0, wild_cfg, save, rng)
		if bool(wr["triggered"]):
			triggered_once = true
			break
	_assert(triggered_once, "Walking in wild map without repel incense must trigger random encounter")


func _test_save_v1_and_v10_to_v11_migration() -> void:
	print("[M10a Test 4] 存檔 v1 -> v11 與 v10 -> v11 全鏈路無損遷移")
	var ser = SaveSerializer.new()
	var v1: Dictionary = {"schema_version": 1, "player": {"name": "M1元老", "level": 40}}
	var r1: Dictionary = ser.deserialize_and_migrate(JSON.stringify(v1))
	_assert(bool(r1["ok"]) and int(r1["data"]["schema_version"]) == 11, "v1 save must migrate cleanly to v11")
	_assert(r1["data"]["player"].has("repel_steps"), "v1->v11 must backfill repel_steps")

	var v10: Dictionary = ser.create_default_save()
	v10["schema_version"] = 10
	v10["player"].erase("repel_steps")
	var r10: Dictionary = ser.deserialize_and_migrate(JSON.stringify(v10))
	_assert(bool(r10["ok"]) and int(r10["data"]["schema_version"]) == 11, "v10 save must migrate cleanly to v11")
