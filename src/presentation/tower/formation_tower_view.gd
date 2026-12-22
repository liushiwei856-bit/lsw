extends Control

signal closed()
signal save_dirty()
signal tower_floor_requested(floor_num: int)

const FormationSystem = preload("res://src/core/formation_system.gd")
const TowerSystem = preload("res://src/core/tower_system.gd")
const PartySystem = preload("res://src/core/party_system.gd")
const SafeAreaScript = preload("res://src/presentation/ui/safe_area_container.gd")

var config_repo = null
var audio_player = null
var save_data: Dictionary = {}
var selected_floor: int = 1

var top_info_label: Label = null
var form_buttons_box: HBoxContainer = null
var form_detail_label: RichTextLabel = null
var matchup_preview_label: Label = null
var tower_floor_label: RichTextLabel = null
var floor_nav_label: Label = null
var btn_challenge: Button = null
var btn_sweep: Button = null
var milestone_box: VBoxContainer = null
var log_label: RichTextLabel = null


func configure_audio(p_audio_player) -> void:
	audio_player = p_audio_player


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_build_ui()


func open_with_state(p_config_repo, p_save_data: Dictionary) -> void:
	config_repo = p_config_repo
	save_data = p_save_data
	var highest: int = int(save_data.get("tower", {}).get("highest_floor", 0))
	selected_floor = maxi(1, highest + 1)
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

	# Header
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 14)
	root_v.add_child(header)

	top_info_label = Label.new()
	top_info_label.text = "5v5 陣法配置與大雁塔試煉"
	top_info_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_info_label.add_theme_font_size_override("font_size", 25)
	header.add_child(top_info_label)

	btn_sweep = Button.new()
	btn_sweep.text = "每日一鍵掃蕩"
	btn_sweep.theme_type_variation = &"JadeActionButton"
	btn_sweep.custom_minimum_size = Vector2(210, 96)
	btn_sweep.add_theme_font_size_override("font_size", 21)
	btn_sweep.pressed.connect(_on_daily_sweep)
	header.add_child(btn_sweep)

	var btn_close := Button.new()
	btn_close.text = "返回地圖"
	btn_close.theme_type_variation = &"CrimsonDangerButton"
	btn_close.custom_minimum_size = Vector2(150, 96)
	btn_close.add_theme_font_size_override("font_size", 22)
	btn_close.pressed.connect(func():
		_play_sfx("ui", "click")
		closed.emit()
	)
	header.add_child(btn_close)

	# 2-Column Main Body: Left (5v5 Formation) | Right (Dayan Pagoda Endless Challenge)
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 18)
	root_v.add_child(body)

	# Left Panel: 5v5 Formations
	var left_panel := PanelContainer.new()
	left_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(left_panel)

	var left_v := VBoxContainer.new()
	left_v.add_theme_constant_override("separation", 12)
	left_panel.add_child(left_v)

	var f_title := Label.new()
	f_title.text = "一、5v5 經典陣法相剋配置（大克 +10% / 閉環：天 > 地 > 龍 > 鳥 > 天）"
	f_title.add_theme_font_size_override("font_size", 21)
	f_title.modulate = Color("#ffe599")
	left_v.add_child(f_title)

	form_buttons_box = HBoxContainer.new()
	form_buttons_box.add_theme_constant_override("separation", 10)
	left_v.add_child(form_buttons_box)

	form_detail_label = RichTextLabel.new()
	form_detail_label.bbcode_enabled = true
	form_detail_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	form_detail_label.add_theme_font_size_override("normal_font_size", 20)
	left_v.add_child(form_detail_label)

	matchup_preview_label = Label.new()
	matchup_preview_label.text = ""
	matchup_preview_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	matchup_preview_label.add_theme_font_size_override("font_size", 20)
	matchup_preview_label.modulate = Color("#98c379")
	left_v.add_child(matchup_preview_label)

	# Right Panel: Dayan Pagoda Tower
	var right_panel := PanelContainer.new()
	right_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(right_panel)

	var right_v := VBoxContainer.new()
	right_v.add_theme_constant_override("separation", 12)
	right_panel.add_child(right_v)

	var t_title := Label.new()
	t_title.text = "二、長安·大雁塔多層／無盡試煉（1~10 層鎮塔，11+ 層無盡模式）"
	t_title.add_theme_font_size_override("font_size", 21)
	t_title.modulate = Color("#ffe599")
	right_v.add_child(t_title)

	# Floor Selector Row
	var nav_row := HBoxContainer.new()
	nav_row.add_theme_constant_override("separation", 12)
	right_v.add_child(nav_row)

	var btn_prev := Button.new()
	btn_prev.text = "◀ 上一層"
	btn_prev.custom_minimum_size = Vector2(150, 80)
	btn_prev.add_theme_font_size_override("font_size", 20)
	btn_prev.pressed.connect(func():
		_play_sfx("ui", "click")
		selected_floor = maxi(1, selected_floor - 1)
		_refresh_all()
	)
	nav_row.add_child(btn_prev)

	floor_nav_label = Label.new()
	floor_nav_label.text = "第 1 層"
	floor_nav_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	floor_nav_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	floor_nav_label.add_theme_font_size_override("font_size", 24)
	nav_row.add_child(floor_nav_label)

	var btn_next := Button.new()
	btn_next.text = "下一層 ▶"
	btn_next.custom_minimum_size = Vector2(150, 80)
	btn_next.add_theme_font_size_override("font_size", 20)
	btn_next.pressed.connect(func():
		_play_sfx("ui", "click")
		var max_allowed: int = int(save_data.get("tower", {}).get("highest_floor", 0)) + 1
		selected_floor = mini(max_allowed, selected_floor + 1)
		_refresh_all()
	)
	nav_row.add_child(btn_next)

	tower_floor_label = RichTextLabel.new()
	tower_floor_label.bbcode_enabled = true
	tower_floor_label.custom_minimum_size = Vector2(0, 185)
	tower_floor_label.add_theme_font_size_override("normal_font_size", 20)
	right_v.add_child(tower_floor_label)

	btn_challenge = Button.new()
	btn_challenge.text = "挑戰大雁塔第 1 層"
	btn_challenge.theme_type_variation = &"PrimaryGoldButton"
	btn_challenge.custom_minimum_size = Vector2(0, 96)
	btn_challenge.add_theme_font_size_override("font_size", 24)
	btn_challenge.pressed.connect(func():
		_play_sfx("ui", "click")
		tower_floor_requested.emit(selected_floor)
	)
	right_v.add_child(btn_challenge)

	var ms_title := Label.new()
	ms_title.text = "首通里程碑獎勵："
	ms_title.add_theme_font_size_override("font_size", 19)
	ms_title.modulate = Color("#61afef")
	right_v.add_child(ms_title)

	var ms_scroll := ScrollContainer.new()
	ms_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_v.add_child(ms_scroll)

	milestone_box = VBoxContainer.new()
	milestone_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	milestone_box.add_theme_constant_override("separation", 8)
	ms_scroll.add_child(milestone_box)

	log_label = RichTextLabel.new()
	log_label.bbcode_enabled = true
	log_label.scroll_following = true
	log_label.custom_minimum_size = Vector2(0, 72)
	log_label.add_theme_font_size_override("normal_font_size", 18)
	root_v.add_child(log_label)


func _refresh_all() -> void:
	if config_repo == null or save_data.is_empty():
		return
	var tstate: Dictionary = save_data.get("tower", TowerSystem.create_default_tower_state())
	var highest: int = int(tstate.get("highest_floor", 0))
	var fstate: Dictionary = save_data.get("formation", {"active_id": "form_heaven"})
	var active_fid: String = str(fstate.get("active_id", "form_heaven"))
	var active_fname: String = str(config_repo.get_formation(active_fid).get("name", active_fid))

	top_info_label.text = "陣法與大雁塔 | 當前陣法：【%s】 | 歷史最高：第 %d 層 | 銀兩：%d" % [
		active_fname, highest, int(save_data.get("player", {}).get("gold", 0))
	]

	var sw_chk: Dictionary = TowerSystem.can_daily_sweep(save_data)
	btn_sweep.disabled = not bool(sw_chk["ok"])
	btn_sweep.text = ("每日掃蕩 (1~%d層)" % highest) if bool(sw_chk["ok"]) else "今日已掃蕩 / 未解鎖"

	_rebuild_formation_panel(active_fid)
	_rebuild_tower_panel(active_fid, highest, tstate)


func _rebuild_formation_panel(active_fid: String) -> void:
	for c in form_buttons_box.get_children():
		c.queue_free()

	for fid in config_repo.get_all_formation_ids():
		var fcfg: Dictionary = config_repo.get_formation(str(fid))
		var is_sel: bool = (str(fid) == active_fid)
		var btn := Button.new()
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0, 86)
		btn.add_theme_font_size_override("font_size", 19)
		btn.text = ("★ " if is_sel else "") + str(fcfg.get("name", fid))
		if is_sel:
			btn.theme_type_variation = &"PrimaryGoldButton"
		btn.pressed.connect(func():
			_play_sfx("ui", "click")
			save_data["formation"]["active_id"] = str(fid)
			save_dirty.emit()
			_append_log("[color=#98c379]已切換 5v5 陣法為【%s】並自動存檔。[/color]" % str(fcfg.get("name", fid)))
			_refresh_all()
		)
		form_buttons_box.add_child(btn)

	var cur_cfg: Dictionary = config_repo.get_formation(active_fid)
	var party_names: Array = _get_party_slot_names()
	var lines: Array = [
		"[b]%s[/b]：%s" % [str(cur_cfg.get("name", "")), str(cur_cfg.get("description", ""))],
		"",
		"[color=#ffe599]己方 5 站位實際加成預覽：[/color]"
	]
	var slots: Array = cur_cfg.get("slots", [])
	for i in range(mini(5, slots.size())):
		var s: Dictionary = slots[i]
		var pname: String = str(party_names[i]) if i < party_names.size() else ("站位 %d" % (i + 1))
		lines.append("• [b]%s[/b] ➔ %s" % [pname, str(s.get("label", ""))])
	form_detail_label.text = "
".join(lines)


func _rebuild_tower_panel(active_fid: String, highest: int, tstate: Dictionary) -> void:
	var fcfg: Dictionary = TowerSystem.build_floor_encounter(selected_floor, config_repo)
	var enemy_fid: String = str(fcfg["formation_id"])
	var clash: Dictionary = FormationSystem.evaluate_matchup(active_fid, enemy_fid, config_repo)

	floor_nav_label.text = "第 %d 層%s" % [selected_floor, " 【無盡】" if bool(fcfg["is_endless"]) else ""]
	btn_challenge.text = "出戰大雁塔第 %d 層（%s）" % [selected_floor, "首領層" if bool(fcfg["is_boss_floor"]) else "鎮塔層"]

	var immune_tag: String = " | [color=#ff7675]首領封印免疫[/color]" if bool(fcfg["boss_control_immune"]) else ""
	var lines: Array = [
		"[b]%s[/b]（推薦 Lv.%d）%s" % [str(fcfg["name"]), int(fcfg["recommended_level"]), immune_tag],
		"敵方陣法：[color=#e5c07b]%s[/color] | 難度係數：氣血 %.2fx / 攻擊 %.2fx / 速度 %.2fx" % [
			str(clash["enemy_formation_name"]), float(fcfg["hp_scale"]), float(fcfg["atk_scale"]), float(fcfg["spd_scale"])
		],
		"通關額外獎勵：[color=#98c379]+%d 經驗、+%d 銀兩[/color] + 戰利品掉落" % [int(fcfg["tower_exp_bonus"]), int(fcfg["tower_gold_bonus"])]
	]
	tower_floor_label.text = "
".join(lines)

	matchup_preview_label.text = "本層對陣預覽：" + str(clash["summary"])
	if str(clash["relation"]).begins_with("player_"):
		matchup_preview_label.modulate = Color("#7bed9f")
	elif str(clash["relation"]).begins_with("enemy_"):
		matchup_preview_label.modulate = Color("#ff7675")
	else:
		matchup_preview_label.modulate = Color("#f5e6c8")

	# Rebuild Milestones
	for c in milestone_box.get_children():
		c.queue_free()
	var claimed: Array = tstate.get("claimed_milestones", [])
	for ms in config_repo.get_tower_config().get("milestones", []):
		var mf: int = int(ms["floor"])
		var is_claimed: bool = claimed.has(mf)
		var can_claim: bool = (highest >= mf) and (not is_claimed)
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(0, 72)
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.add_theme_font_size_override("font_size", 18)
		var status_s: String = " [已領取]" if is_claimed else (" [點擊領取!]" if can_claim else " [未達成 %d/%d]" % [highest, mf])
		btn.text = "%s（+%d銀 + 高階道具）%s" % [str(ms["title"]), int(ms["gold"]), status_s]
		btn.disabled = not can_claim
		if can_claim:
			btn.theme_type_variation = &"JadeActionButton"
		btn.pressed.connect(func():
			var res: Dictionary = TowerSystem.claim_milestone(mf, save_data, config_repo)
			if bool(res.get("ok", false)):
				_play_sfx("quest", "complete")
				save_dirty.emit()
				_append_log("[color=#ffe599]已領取【%s】：+%d 銀兩與獎勵道具！[/color]" % [str(res["title"]), int(res["gold"])])
				_refresh_all()
		)
		milestone_box.add_child(btn)


func _on_daily_sweep() -> void:
	var res: Dictionary = TowerSystem.perform_daily_sweep(save_data, config_repo)
	if bool(res.get("ok", false)):
		_play_sfx("quest", "complete")
		save_dirty.emit()
		_append_log("[color=#7bed9f]每日掃蕩 1~%d 層完成：+%d 經驗、+%d 銀兩、精鐵 x%d、金柳露 x%d！[/color]" % [
			int(res["floors"]), int(res["exp"]), int(res["gold"]), int(res["iron"]), int(res["dew"])
		])
		_refresh_all()
	else:
		_append_log("[color=#e06c75]%s[/color]" % str(res.get("error", "")))


func _get_party_slot_names() -> Array:
	var names: Array = []
	for uid in PartySystem.get_active_party(save_data):
		var ccfg: Dictionary = config_repo.get_hero_class(str(uid))
		names.append(str(ccfg.get("name", str(uid))))
	var pets: Array = save_data.get("pets", [])
	var pet_name: String = "出戰召喚獸"
	for p in pets:
		if bool(p.get("is_active_battle_pet", false)):
			pet_name = str(p.get("name", "出戰召喚獸"))
			break
	names.append(pet_name)
	return names


func _play_sfx(cat: String, sfx_name: String) -> void:
	if audio_player != null:
		audio_player.play_sfx(cat, sfx_name)


func _append_log(line: String) -> void:
	if log_label != null:
		log_label.append_text(line + "
")
