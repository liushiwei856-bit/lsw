extends SceneTree

const AssetLoader = preload("res://src/adapters/asset_loader.gd")
const XianxiaTheme = preload("res://src/presentation/ui/xianxia_theme.gd")
const CharacterRigScript = preload("res://src/presentation/components/character_rig.gd")
const ExplorationScene = preload("res://src/presentation/exploration/exploration_scene.tscn")
const ConfigRepository = preload("res://src/config/config_repository.gd")

var failures: Array = []


func _init() -> void:
	print("=== Running Turn-Based RPG M4b Guoman Ink-Jade UI Theme Verification ===")
	_test_ui_9slice_textures()
	_test_xianxia_theme_styles_and_variations()
	_test_character_rig_gilded_bars()
	_test_exploration_canvas_layer_theme_propagation()

	if failures.is_empty():
		print("ALL M4b UI THEME TESTS PASSED!")
		quit(0)
	else:
		printerr("M4b UI THEME TESTS FAILED (%d):" % failures.size())
		for msg in failures:
			printerr(" - " + msg)
		quit(1)


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		failures.append(msg)


func _test_ui_9slice_textures() -> void:
	print("[M4b Test 1] 15 張古風 9-Slice UI 貼圖載入與尺寸紅線驗證")
	var required_paths: Array = [
		XianxiaTheme.TEX_PANEL_INK_JADE,
		XianxiaTheme.TEX_SCROLL_DIALOG,
		XianxiaTheme.TEX_BTN_JADE_NORMAL,
		XianxiaTheme.TEX_BTN_JADE_HOVER,
		XianxiaTheme.TEX_BTN_JADE_PRESSED,
		XianxiaTheme.TEX_BTN_JADE_DISABLED,
		XianxiaTheme.TEX_BTN_GOLD_NORMAL,
		XianxiaTheme.TEX_BTN_GOLD_HOVER,
		XianxiaTheme.TEX_BTN_GOLD_PRESSED,
		XianxiaTheme.TEX_BTN_TEAL_NORMAL,
		XianxiaTheme.TEX_BTN_TEAL_HOVER,
		XianxiaTheme.TEX_BTN_TEAL_PRESSED,
		XianxiaTheme.TEX_BTN_CRIMSON_NORMAL,
		XianxiaTheme.TEX_BTN_CRIMSON_HOVER,
		XianxiaTheme.TEX_BTN_CRIMSON_PRESSED
	]
	for p in required_paths:
		var path_s: String = str(p)
		_assert(ResourceLoader.exists(path_s), "Missing UI 9-slice asset: %s" % path_s)
		var tex = ResourceLoader.load(path_s)
		_assert(tex is Texture2D, "UI asset failed to load as Texture2D: %s" % path_s)
		if tex is Texture2D:
			_assert(int(tex.get_width()) <= 2048 and int(tex.get_height()) <= 2048, "UI PNG exceeds 2048: %s" % path_s)


func _test_xianxia_theme_styles_and_variations() -> void:
	print("[M4b Test 2] XianxiaTheme 按鈕四態、卷軸彈窗與行動條令牌變體檢查")
	var loader = AssetLoader.new()
	var theme: Theme = XianxiaTheme.build_theme(loader)
	_assert(theme != null, "XianxiaTheme.build_theme must return valid Theme")

	# PanelContainer & ScrollModalPanel
	_assert(theme.get_stylebox("panel", "PanelContainer") is StyleBoxTexture, "PanelContainer must use 9-slice StyleBoxTexture")
	_assert(theme.get_stylebox("panel", "ScrollModalPanel") is StyleBoxTexture, "ScrollModalPanel must use 9-slice scroll StyleBoxTexture")

	# Default Button + 3 semantic variations must all define 4 states + focus
	for btn_type in ["Button", "PrimaryGoldButton", "JadeActionButton", "CrimsonDangerButton"]:
		for st in ["normal", "hover", "pressed", "disabled", "focus"]:
			var sb = theme.get_stylebox(str(st), str(btn_type))
			_assert(sb != null, "%s missing '%s' stylebox" % [str(btn_type), str(st)])

	# All 5 TurnOrderBadge variations
	for badge_type in [
		"TurnOrderBadgePlayer",
		"TurnOrderBadgeEnemy",
		"TurnOrderBadgeBoss",
		"TurnOrderBadgeActive",
		"TurnOrderBadgeActed"
	]:
		_assert(theme.get_stylebox("disabled", str(badge_type)) != null, "Missing turn-order badge variation: %s" % str(badge_type))


func _test_character_rig_gilded_bars() -> void:
	print("[M4b Test 3] CharacterRig 鎏金邊框血條／法力條動態更新檢查")
	var loader = AssetLoader.new()
	var sf: SpriteFrames = loader.load_sprite_frames("char", "hero_blade", Color("#b83b47"))
	var rig = Node2D.new()
	rig.set_script(CharacterRigScript)
	rig.setup("ui_rig_test", "劍俠客", sf, true, true)

	_assert(rig._hp_frame != null and rig._hp_shine != null and rig._mp_frame != null, "CharacterRig must instantiate gilded HP/MP frames and shine strip")
	rig.update_bars(500, 1000, 100, 200, "反震(2)")
	_assert(is_equal_approx(rig._hp_fill.size.x, 56.0) and is_equal_approx(rig._hp_shine.size.x, 56.0), "HP fill and shine must scale synchronously to 50% (56px)")
	_assert(is_equal_approx(rig._mp_fill.size.x, 56.0), "MP fill must scale to 50% (56px)")

	rig.set_battle_bars_visible(false)
	_assert(not rig._hp_frame.visible and not rig._mp_frame.visible, "set_battle_bars_visible(false) must also hide gilded frames")
	rig.free()


func _test_exploration_canvas_layer_theme_propagation() -> void:
	print("[M4b Test 4] ExplorationView CanvasLayer HUD 與卷軸彈窗主題繼承檢查")
	var repo = ConfigRepository.new()
	_assert(repo.load_all(), "ConfigRepository must load cleanly")
	var loader = AssetLoader.new()
	var theme: Theme = XianxiaTheme.build_theme(loader)

	var exp_view = ExplorationScene.instantiate()
	exp_view.configure_services(repo, loader, null, theme)
	exp_view._ready()
	_assert(exp_view.hud_safe_root != null and exp_view.hud_safe_root.theme == theme, "ExplorationView CanvasLayer SafeAreaContainer must receive XianxiaTheme")
	_assert(exp_view.modal_backdrop != null and exp_view.modal_backdrop.theme == theme, "ExplorationView Scroll Modal backdrop must receive XianxiaTheme")
	exp_view.free()
