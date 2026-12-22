extends Control

signal closed()
signal dungeon_requested(dungeon_id: String)
signal star_requested(star_id: String)

const AchievementSystem = preload("res://src/core/achievement_system.gd")
const SafeAreaScript = preload("res://src/presentation/ui/safe_area_container.gd")

var config_repo = null
var audio_player = null
var save_data: Dictionary = {}

var top_label: Label = null
var dungeon_box: VBoxContainer = null
var star_box: VBoxContainer = null
var ach_box: VBoxContainer = null


func configure_audio(p_audio_player) -> void:
	audio_player = p_audio_player


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_build_ui()


func open_with_state(p_config_repo, p_save_data: Dictionary) -> void:
	config_repo = p_config_repo
	save_data = p_save_data
	AchievementSystem.evaluate_and_unlock(save_data, config_repo)
	_refresh_all()


func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color("#141923")
	add_child(bg)

	var safe := MarginContainer.new()
	safe.set_script(SafeAreaScript)
	safe.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(safe)

	var root_v := VBoxContainer.new()
	root_v.set_anchors_preset(Control.PRESET_FULL_RECT)
	root_v.add_theme_constant_override("separation", 12)
	safe.add_child(root_v)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	root_v.add_child(header)

	top_label = Label.new()
	top_label.text = "終局秘境：多波次副本 · 十二地煞星 · 稱號成就"
	top_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_label.add_theme_font_size_override("font_size", 24)
	header.add_child(top_label)

	var btn_close := Button.new()
	btn_close.text = "返回地圖"
	btn_close.theme_type_variation = &"CrimsonDangerButton"
	btn_close.custom_minimum_size = Vector2(150, 96)
	btn_close.add_theme_font_size_override("font_size", 22)
	btn_close.pressed.connect(func():
		if audio_player != null:
			audio_player.play_sfx("ui", "click")
		closed.emit()
	)
	header.add_child(btn_close)

	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 14)
	root_v.add_child(body)

	# Col 1: Story Dungeons
	var c1 := PanelContainer.new()
	c1.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(c1)
	var v1 := VBoxContainer.new()
	v1.add_theme_constant_override("separation", 10)
	c1.add_child(v1)
	var t1 := Label.new()
	t1.text = "一、多波次劇情副本（3波連戰不回血）"
	t1.add_theme_font_size_override("font_size", 20)
	t1.modulate = Color("#ffe599")
	v1.add_child(t1)
	dungeon_box = VBoxContainer.new()
	dungeon_box.add_theme_constant_override("separation", 10)
	v1.add_child(dungeon_box)

	# Col 2: 12 Earthly Stars
	var c2 := PanelContainer.new()
	c2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(c2)
	var v2 := VBoxContainer.new()
	v2.add_theme_constant_override("separation", 10)
	c2.add_child(v2)
	var t2 := Label.new()
	t2.text = "二、十二地煞星挑戰（Lv.35 ~ Lv.75）"
	t2.add_theme_font_size_override("font_size", 20)
	t2.modulate = Color("#ffe599")
	v2.add_child(t2)
	var s2 := ScrollContainer.new()
	s2.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v2.add_child(s2)
	star_box = VBoxContainer.new()
	star_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	star_box.add_theme_constant_override("separation", 8)
	s2.add_child(star_box)

	# Col 3: Achievements & Permanent Bonuses
	var c3 := PanelContainer.new()
	c3.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(c3)
	var v3 := VBoxContainer.new()
	v3.add_theme_constant_override("separation", 10)
	c3.add_child(v3)
	var t3 := Label.new()
	t3.text = "三、稱號成就（解鎖永久全隊加成）"
	t3.add_theme_font_size_override("font_size", 20)
	t3.modulate = Color("#ffe599")
	v3.add_child(t3)
	var s3 := ScrollContainer.new()
	s3.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v3.add_child(s3)
	ach_box = VBoxContainer.new()
	ach_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ach_box.add_theme_constant_override("separation", 8)
	s3.add_child(ach_box)


func _refresh_all() -> void:
	if config_repo == null or save_data.is_empty():
		return
	var eg: Dictionary = save_data.get("endgame", {})
	var d_clr: Array = eg.get("cleared_dungeons", [])
	var s_clr: Array = eg.get("cleared_stars", [])
	var a_clr: Array = save_data.get("achievements", [])
	top_label.text = "終局秘境 | 副本：%d/%d | 地煞星：%d/12 | 稱號成就：%d/%d" % [
		d_clr.size(), config_repo.get_all_story_dungeons().size(),
		s_clr.size(), a_clr.size(), config_repo.get_all_achievements().size()
	]

	for c in dungeon_box.get_children():
		c.queue_free()
	for d in config_repo.get_all_story_dungeons():
		var did: String = str(d["id"])
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(0, 108)
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.add_theme_font_size_override("font_size", 18)
		btn.theme_type_variation = &"PrimaryGoldButton"
		var tag: String = " [已通關]" if d_clr.has(did) else " [首通]"
		btn.text = "%s%s
推薦 Lv.%d | %s" % [str(d["name"]), tag, int(d["recommended_level"]), str(d["description"])]
		btn.pressed.connect(func(): dungeon_requested.emit(did))
		dungeon_box.add_child(btn)

	for c in star_box.get_children():
		c.queue_free()
	for st in config_repo.get_all_earthly_stars():
		var stid: String = str(st["id"])
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(0, 74)
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.add_theme_font_size_override("font_size", 18)
		var is_c: bool = s_clr.has(stid)
		btn.theme_type_variation = &"JadeActionButton" if is_c else &"PrimaryGoldButton"
		btn.text = "%s（Lv.%d | 首通+%d銀）%s" % [str(st["name"]), int(st["recommended_level"]), int(st["first_clear_gold"]), " [✓已破]" if is_c else ""]
		btn.pressed.connect(func(): star_requested.emit(stid))
		star_box.add_child(btn)

	for c in ach_box.get_children():
		c.queue_free()
	for ach in config_repo.get_all_achievements():
		var aid: String = str(ach["id"])
		var done: bool = a_clr.has(aid)
		var prog: int = AchievementSystem.get_progress_value(ach, save_data)
		var tgt: int = int(ach["target_value"])
		var lbl := Label.new()
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lbl.add_theme_font_size_override("font_size", 18)
		lbl.modulate = Color("#7bed9f") if done else Color("#d8dee9")
		lbl.text = "%s【%s】(%d/%d)
%s" % [("★ " if done else "○ "), str(ach["title"]), mini(prog, tgt), tgt, str(ach["description"])]
		ach_box.add_child(lbl)
