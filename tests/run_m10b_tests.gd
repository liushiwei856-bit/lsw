extends SceneTree

const ConfigRepositoryScript := preload("res://src/config/config_repository.gd")
const WorldEventSystemScript := preload("res://src/core/world_event_system.gd")
const SaveSerializerScript := preload("res://src/core/save_serializer.gd")

func _fail(msg: String) -> void:
	push_error("[M10b TEST FAIL] " + msg)
	quit(1)

func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_fail(msg)

func _init() -> void:
	print("=== Running M10b 24-Map World Expansion Headless Tests ===")
	var cfg = ConfigRepositoryScript.new()
	cfg.load_all()
	_assert(cfg.maps.size() == 24, "Expected 24 interconnected maps in M10b, got %d" % cfg.maps.size())

	var required_m10b := [
		"map_changshou_village", "map_zhuzi_kingdom", "map_baoxiang_kingdom", "map_xiliang_kingdom",
		"map_donghai_bay", "map_datang_guojing", "map_datang_jingwai", "map_changshou_outskirts",
		"map_beiju_luzhou", "map_qilin_mountain", "map_putuo_mountain", "map_wuzhuang_guan",
		"map_xiaoxitian", "map_wuming_guicheng"
	]
	for mid in required_m10b:
		_assert(cfg.maps.has(mid), "Missing M10b map: " + mid)
		var m: Dictionary = cfg.maps[mid]
		var bg_path: String = str(m.get("bg_path", ""))
		var mask_path: String = str(m.get("mask_path", ""))
		_assert(FileAccess.file_exists(bg_path), "Missing bg_path: " + bg_path)
		_assert(FileAccess.file_exists(mask_path), "Missing mask_path: " + mask_path)
		for p in m.get("portals", []):
			var tgt: String = str(p.get("target_map_id", ""))
			_assert(cfg.maps.has(tgt), "Broken portal target %s in %s" % [tgt, mid])

	_assert(cfg.world_events.get("chests", []).size() == 24, "Expected 24 world chests, got %d" % cfg.world_events.get("chests", []).size())
	var save_data: Dictionary = SaveSerializerScript.create_default_save(cfg)
	var open_res: Dictionary = WorldEventSystemScript.open_chest(save_data, cfg, "chest_wuming_guicheng_01")
	_assert(bool(open_res.get("ok", false)), "Failed to open M10b chest_wuming_guicheng_01")
	var dup_res: Dictionary = WorldEventSystemScript.open_chest(save_data, cfg, "chest_wuming_guicheng_01")
	_assert(not bool(dup_res.get("ok", true)), "Duplicate chest open should be blocked")

	print("=== M10b ALL TESTS PASSED (24 Maps, 24 Chests, Full Portal Graph) ===")
	quit(0)
