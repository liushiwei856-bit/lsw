extends SceneTree

const AssetLoader = preload("res://src/adapters/asset_loader.gd")
const AudioPlayerScript = preload("res://src/adapters/audio_player.gd")
const CharacterRigScript = preload("res://src/presentation/components/character_rig.gd")
const FloatingTextPoolScript = preload("res://src/presentation/components/floating_text_pool.gd")

var failures: Array = []


func _init() -> void:
	print("=== Running Turn-Based RPG M2b 2.5D Visual/Rig/Audio Pipeline Verification ===")
	_test_assets_naming_and_dimensions()
	_test_asset_loader_and_walk_mask()
	_test_character_rig_state_machine_and_events()
	_test_floating_text_pool_reuse()
	_test_audio_player_pool_and_settings()

	if failures.is_empty():
		print("ALL M2b PIPELINE TESTS PASSED!")
		quit(0)
	else:
		printerr("M2b PIPELINE TESTS FAILED (%d):" % failures.size())
		for msg in failures:
			printerr(" - " + msg)
		quit(1)


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		failures.append(msg)


func _test_assets_naming_and_dimensions() -> void:
	print("[M2b Test 1] Linux snake_case 資產命名檢查與貼圖尺寸紅線 (<= 2048x2048)")
	var files: Array = []
	_scan_dir_recursive("res://assets", files)
	_assert(files.size() >= 25, "Expected generated M2b art & audio assets, found %d" % files.size())

	var png_checked: int = 0
	for path in files:
		var fname: String = path.get_file()
		if fname == ".gitkeep" or fname.ends_with(".import"):
			continue
		_assert(fname == fname.to_lower(), "Non-lowercase asset filename (Linux CI hazard): %s" % path)
		_assert(not fname.contains(" "), "Space in asset filename: %s" % path)
		if fname.ends_with(".png"):
			var loaded = ResourceLoader.load(path)
			_assert(loaded is Texture2D, "PNG asset failed to load as Texture2D: %s" % path)
			if loaded is Texture2D:
				var w: int = int(loaded.get_width())
				var h: int = int(loaded.get_height())
				_assert(w > 0 and h > 0 and w <= 2048 and h <= 2048, "PNG exceeds 2048x2048 mobile limit: %s (%dx%d)" % [path, w, h])
				png_checked += 1
	_assert(png_checked >= 15, "Expected >= 15 validated PNG assets, got %d" % png_checked)


func _scan_dir_recursive(dir_path: String, out_files: Array) -> void:
	var d = DirAccess.open(dir_path)
	if d == null:
		return
	d.list_dir_begin()
	var item: String = d.get_next()
	while item != "":
		if item != "." and item != "..":
			var full: String = "%s/%s" % [dir_path, item]
			if d.current_is_dir():
				_scan_dir_recursive(full, out_files)
			else:
				out_files.append(full)
		item = d.get_next()
	d.list_dir_end()


func _test_asset_loader_and_walk_mask() -> void:
	print("[M2b Test 2] AssetLoader 載入、2.5D 可行走遮罩採樣與缺檔 Fallback")
	var loader = AssetLoader.new()

	var bg: Texture2D = loader.load_texture_or_fallback("res://assets/art/maps/map_changan_outskirts_bg.png")
	_assert(bg != null and int(bg.get_width()) == 1920 and int(bg.get_height()) == 1080, "Exploration map BG must load at 1920x1080")

	var mask: Image = loader.load_walk_mask("res://assets/art/maps/map_changan_outskirts_mask.png")
	_assert(mask != null, "Walkable mask image must load cleanly")
	if mask != null:
		# Center stone road (420, 540) and (960, 540) must be walkable
		_assert(loader.is_world_point_walkable(mask, Vector2(420, 540)), "Player spawn (420, 540) must be walkable")
		_assert(loader.is_world_point_walkable(mask, Vector2(960, 540)), "Center road (960, 540) must be walkable")
		# Lotus pond (340, 260), Pavilion (1540, 260), and outer wall (40, 40) must be blocked
		_assert(not loader.is_world_point_walkable(mask, Vector2(340, 260)), "Lotus pond (340, 260) must be blocked")
		_assert(not loader.is_world_point_walkable(mask, Vector2(1540, 260)), "Pavilion terrace (1540, 260) must be blocked")
		_assert(not loader.is_world_point_walkable(mask, Vector2(40, 40)), "Outer wall (40, 40) must be blocked")
		_assert(not loader.is_world_point_walkable(mask, Vector2(-10, 500)), "Negative out-of-bounds must be blocked")

	# Missing asset fallback must NOT crash and must return valid Texture2D & SpriteFrames
	var fb_tex: Texture2D = loader.load_texture_or_fallback("res://assets/art/characters/does_not_exist_xyz.png", Color.RED, Vector2i(64, 64))
	_assert(fb_tex != null and int(fb_tex.get_width()) == 64, "Missing texture must generate 64x64 procedural fallback")
	var fb_sf: SpriteFrames = loader.load_sprite_frames("char", "nonexistent_hero", Color.BLUE)
	_assert(fb_sf != null and fb_sf.has_animation("idle") and fb_sf.has_animation("attack"), "Missing character SpriteFrames must generate procedural 10-state fallback")

	loader.release_unused_cache()
	_assert(int(loader.get_cache_stats()["textures"]) == 0, "release_unused_cache must clear cached textures")


func _test_character_rig_state_machine_and_events() -> void:
	print("[M2b Test 3] CharacterRig 10 狀態切換、OnHitPoint/OnActionComplete 與倍速縮放")
	var loader = AssetLoader.new()
	var sf: SpriteFrames = loader.load_sprite_frames("char", "hero_blade", Color("#b83b47"))
	var rig = Node2D.new()
	rig.set_script(CharacterRigScript)
	rig.setup("test_blade", "劍俠客", sf, true, true)

	# Verify all 10 standard states transition cleanly
	for st in CharacterRigScript.VALID_STATES:
		rig.set_state(str(st))
		_assert(rig.current_state == str(st), "CharacterRig failed to enter state: %s" % str(st))

	# Verify Attack emits OnHitPoint strictly BEFORE OnActionComplete
	var event_order: Array = []
	rig.on_hit_point.connect(func(_id): event_order.append("hit"))
	rig.on_action_complete.connect(func(_id): event_order.append("complete"))
	rig.set_speed_multiplier(2.0)
	rig.set_state("Attack")
	for _step in range(30):
		rig.advance_state(0.02)
	_assert(event_order.size() == 2 and event_order[0] == "hit" and event_order[1] == "complete", "Attack must emit on_hit_point then on_action_complete, got %s" % str(event_order))

	# Verify DashForward interpolates position to target and completes
	rig.position = Vector2(1260, 575)
	rig.start_dash_to(Vector2(420, 496), 0.24)
	for _s in range(25):
		rig.advance_state(0.02)
	_assert(rig.position.distance_to(Vector2(420, 496)) < 0.5, "DashForward must reach destination deterministically")
	rig.free()


func _test_floating_text_pool_reuse() -> void:
	print("[M2b Test 4] FloatingTextPool 物件池固定容量與高併發複用")
	var pool = Node2D.new()
	pool.set_script(FloatingTextPoolScript)
	pool.ensure_pool()
	_assert(pool.get_pool_capacity() == FloatingTextPoolScript.POOL_SIZE, "Pool must pre-allocate exact POOL_SIZE labels")

	# Burst 60 spawns (> 2.5x capacity) -> child count MUST stay fixed at 24
	for i in range(60):
		pool.spawn_text(Vector2(500, 400), "-%d" % (100 + i), "crit" if i % 4 == 0 else "damage", 2.0)
	_assert(pool.get_child_count() == FloatingTextPoolScript.POOL_SIZE, "Pool must NEVER allocate extra Label nodes under burst load")
	_assert(pool.get_active_count() == FloatingTextPoolScript.POOL_SIZE, "All 24 slots should be active right after 60-burst")

	# Advance past lifetime -> all slots must recycle back to inactive
	for _t in range(40):
		pool.advance_pool(0.03)
	_assert(pool.get_active_count() == 0, "All floating text slots must recycle to inactive after animation completes")
	pool.free()


func _test_audio_player_pool_and_settings() -> void:
	print("[M2b Test 5] AudioPlayer 8 軌 SFX 池、BGM 切換與獨立 settings.cfg 儲存")
	var audio = Node.new()
	audio.set_script(AudioPlayerScript)
	audio.settings_path = "user://test_audio_settings.cfg"
	audio.ensure_initialized()

	_assert(audio.get_sfx_pool_size() == AudioPlayerScript.SFX_POOL_SIZE, "AudioPlayer must pre-allocate 8 SFX channels")
	_assert(audio.play_bgm("changan"), "bgm_changan must load and play cleanly")
	_assert(audio.play_bgm("battle"), "bgm_battle must load and play cleanly")
	_assert(audio.play_sfx("combat", "hit"), "sfx_combat_hit must load and play cleanly")
	_assert(audio.play_sfx("pet", "fuse"), "sfx_pet_fuse must load and play cleanly")
	_assert(not audio.play_sfx("combat", "missing_sfx_xyz"), "Missing SFX must return false without crashing")

	# Persist & reload independent local settings
	audio.set_volumes(0.45, 0.60)
	audio.set_muted(true)

	var audio2 = Node.new()
	audio2.set_script(AudioPlayerScript)
	audio2.settings_path = "user://test_audio_settings.cfg"
	audio2.ensure_initialized()
	_assert(is_equal_approx(audio2.bgm_volume, 0.45) and is_equal_approx(audio2.sfx_volume, 0.60), "Reloaded volumes must match saved settings.cfg")
	_assert(audio2.is_muted, "Reloaded mute state must match saved settings.cfg")

	var d = DirAccess.open("user://")
	if d != null and d.file_exists("test_audio_settings.cfg"):
		d.remove("test_audio_settings.cfg")
	audio.free()
	audio2.free()
