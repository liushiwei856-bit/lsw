extends Control

signal closed()
signal save_dirty()

const GemSystem = preload("res://src/core/gem_system.gd")
const CultivationSystem = preload("res://src/core/cultivation_system.gd")
const EquipmentSystem = preload("res://src/core/equipment_system.gd")
const SafeAreaScript = preload("res://src/presentation/ui/safe_area_container.gd")

var config_repo = null
var audio_player = null
var save_data: Dictionary = {}

var selected_gem_id: String = "gem_ruby"
var selected_gem_level: int = 1
var selected_equip_uid: String = ""

var top_info_label: Label = null
var gem_type_bar: HBoxContainer = null
var gem_levels_box: VBoxContainer = null
var equip_list_box: VBoxContainer = null
var gem_detail_label: RichTextLabel = null
var cult_tracks_box: VBoxContainer = null
var log_label: RichTextLabel = null


func configure_audio(p_audio_player) -> void:
	audio_player = p_audio_player


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_build_ui()


func open_with_state(p_config_repo, p_save_data: Dictionary) -> void:
	config_repo = p_config_repo
	save_data = p_save_data
	if not save_data.has("gems"):
		save_data["gems"] = GemSystem.create_default_gem_bag()
	if not save_data.has("cultivation"):
		save_data["cultivation"] = CultivationSystem.create_default_cultivation_state()
	var bag: Array = save_data.get("equipment_bag", [])
	if not bag.is_empty() and selected_equip_uid == "":
		selected_equip_uid = str(bag[0].get("uid", ""))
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
	top_info_label.text = "寶石合成鑲嵌與門派修煉"
	top_info_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_info_label.add_theme_font_size_override("font_size", 24)
	header.add_child(top_info_label)

	var btn_open_pouch := Button.new()
	btn_open_pouch.text = "開啟寶石袋"
	btn_open_pouch.theme_type_variation = &"JadeActionButton"
	btn_open_pouch.custom_minimum_size = Vector2(180, 96)
	btn_open_pouch.add_theme_font_size_override("font_size", 20)
	btn_open_pouch.pressed.connect(_on_open_gem_pouch)
	header.add_child(btn_open_pouch)

	var btn_buy_lv1 := Button.new()
	btn_buy_lv1.text = "買1級所選寶石 (240銀)"
	btn_buy_lv1.theme_type_variation = &"PrimaryGoldButton"
	btn_buy_lv1.custom_minimum_size = Vector2(246, 96)
	btn_buy_lv1.add_theme_font_size_override("font_size", 20)
	btn_buy_lv1.pressed.connect(_on_buy_lv1_gem)
	header.add_child(btn_buy_lv1)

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

	# 3-Column Body: Col 1 (Gem Synthesis) | Col 2 (Equipment Socketing) | Col 3 (4 Cultivation Tracks)
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 16)
	root_v.add_child(body)

	# Col 1: Gem Types + Lv1~Lv7 Synthesis
	var col1 := PanelContainer.new()
	col1.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(col1)

	var col1_v := VBoxContainer.new()
	col1_v.add_theme_constant_override("separation", 10)
	col1.add_child(col1_v)

	var g_title := Label.new()
	g_title.text = "一、寶石工坊（1~7 級二合一 100% 合成）"
	g_title.add_theme_font_size_override("font_size", 20)
	g_title.modulate = Color("#ffe599")
	col1_v.add_child(g_title)

	gem_type_bar = HBoxContainer.new()
	gem_type_bar.add_theme_constant_override("separation", 6)
	col1_v.add_child(gem_type_bar)

	gem_detail_label = RichTextLabel.new()
	gem_detail_label.bbcode_enabled = true
	gem_detail_label.custom_minimum_size = Vector2(0, 72)
	gem_detail_label.add_theme_font_size_override("normal_font_size", 18)
	col1_v.add_child(gem_detail_label)

	var gl_scroll := ScrollContainer.new()
	gl_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col1_v.add_child(gl_scroll)

	gem_levels_box = VBoxContainer.new()
	gem_levels_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gem_levels_box.add_theme_constant_override("separation", 8)
	gl_scroll.add_child(gem_levels_box)

	# Col 2: Equipment List + Socket / Unsocket
	var col2 := PanelContainer.new()
	col2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(col2)

	var col2_v := VBoxContainer.new()
	col2_v.add_theme_constant_override("separation", 10)
	col2.add_child(col2_v)

	var e_title := Label.new()
	e_title.text = "二、裝備鑲嵌（Lv30限3級 / Lv50限5級 / Lv70限7級）"
	e_title.add_theme_font_size_override("font_size", 19)
	e_title.modulate = Color("#ffe599")
	col2_v.add_child(e_title)

	var sock_act := HBoxContainer.new()
	sock_act.add_theme_constant_override("separation", 12)
	col2_v.add_child(sock_act)

	var btn_socket := Button.new()
	btn_socket.text = "鑲嵌所選寶石"
	btn_socket.theme_type_variation = &"JadeActionButton"
	btn_socket.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_socket.custom_minimum_size = Vector2(0, 86)
	btn_socket.add_theme_font_size_override("font_size", 20)
	btn_socket.pressed.connect(_on_socket_selected)
	sock_act.add_child(btn_socket)

	var btn_unsocket := Button.new()
	btn_unsocket.text = "卸下寶石"
	btn_unsocket.theme_type_variation = &"CrimsonDangerButton"
	btn_unsocket.custom_minimum_size = Vector2(150, 86)
	btn_unsocket.add_theme_font_size_override("font_size", 20)
	btn_unsocket.pressed.connect(_on_unsocket_selected)
	sock_act.add_child(btn_unsocket)

	var eq_scroll := ScrollContainer.new()
	eq_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col2_v.add_child(eq_scroll)

	equip_list_box = VBoxContainer.new()
	equip_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	equip_list_box.add_theme_constant_override("separation", 8)
	eq_scroll.add_child(equip_list_box)

	# Col 3: 4 Cultivation Tracks
	var col3 := PanelContainer.new()
	col3.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(col3)

	var col3_v := VBoxContainer.new()
	col3_v.add_theme_constant_override("separation", 10)
	col3.add_child(col3_v)

	var c_title := Label.new()
	c_title.text = "三、全隊門派修煉（上限 10 級，全隊實戰生效）"
	c_title.add_theme_font_size_override("font_size", 20)
	c_title.modulate = Color("#ffe599")
	col3_v.add_child(c_title)

	cult_tracks_box = VBoxContainer.new()
	cult_tracks_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cult_tracks_box.add_theme_constant_override("separation", 12)
	col3_v.add_child(cult_tracks_box)

	log_label = RichTextLabel.new()
	log_label.bbcode_enabled = true
	log_label.scroll_following = true
	log_label.custom_minimum_size = Vector2(0, 74)
	log_label.add_theme_font_size_override("normal_font_size", 18)
	root_v.add_child(log_label)


func _refresh_all() -> void:
	if config_repo == null or save_data.is_empty():
		return
	var gold: int = int(save_data.get("player", {}).get("gold", 0))
	var pouches: int = int(save_data.get("inventory", {}).get("item_gem_pouch", 0))
	top_info_label.text = "寶石與修煉 | 銀兩：%d | 一級寶石袋：%d | 當前選中：%d 級%s" % [
		gold, pouches, selected_gem_level, str(config_repo.get_gem(selected_gem_id).get("name", selected_gem_id))
	]
	_rebuild_gem_panel()
	_rebuild_equip_panel()
	_rebuild_cultivation_panel()


func _rebuild_gem_panel() -> void:
	for c in gem_type_bar.get_children():
		c.queue_free()
	for c in gem_levels_box.get_children():
		c.queue_free()

	for gid in config_repo.get_all_gem_ids():
		var gcfg: Dictionary = config_repo.get_gem(str(gid))
		var is_sel: bool = (str(gid) == selected_gem_id)
		var btn := Button.new()
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0, 68)
		btn.add_theme_font_size_override("font_size", 17)
		btn.text = ("★" if is_sel else "") + str(gcfg["name"])
		if is_sel:
			btn.theme_type_variation = &"PrimaryGoldButton"
		btn.pressed.connect(func():
			_play_sfx("ui", "click")
			selected_gem_id = str(gid)
			_refresh_all()
		)
		gem_type_bar.add_child(btn)

	var cur_g: Dictionary = config_repo.get_gem(selected_gem_id)
	gem_detail_label.text = "[b]%s[/b]：%s" % [str(cur_g.get("name", "")), str(cur_g.get("description", ""))]

	var max_lv: int = int(config_repo.gem_rules.get("max_gem_level", 7))
	var gem_bag: Dictionary = save_data.get("gems", {})
	for lv in range(1, max_lv + 1):
		var held: int = GemSystem.get_gem_count(gem_bag, selected_gem_id, lv)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		gem_levels_box.add_child(row)

		var pick_btn := Button.new()
		pick_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pick_btn.custom_minimum_size = Vector2(0, 64)
		pick_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		pick_btn.add_theme_font_size_override("font_size", 18)
		var mark: String = "▶ " if lv == selected_gem_level else ""
		pick_btn.text = "%s%d 級%s（持有：%d）" % [mark, lv, str(cur_g["name"]), held]
		pick_btn.pressed.connect(func():
			_play_sfx("ui", "click")
			selected_gem_level = lv
			_refresh_all()
		)
		row.add_child(pick_btn)

		if lv < max_lv:
			var fee: int = GemSystem.get_synthesis_fee(lv + 1, config_repo)
			var synth_btn := Button.new()
			synth_btn.text = "2合1 (%d銀)" % fee
			synth_btn.custom_minimum_size = Vector2(148, 64)
			synth_btn.add_theme_font_size_override("font_size", 17)
			synth_btn.disabled = held < 2
			if held >= 2:
				synth_btn.theme_type_variation = &"JadeActionButton"
			synth_btn.pressed.connect(func(): _on_combine_gem(selected_gem_id, lv))
			row.add_child(synth_btn)


func _rebuild_equip_panel() -> void:
	for c in equip_list_box.get_children():
		c.queue_free()
	var bag: Array = save_data.get("equipment_bag", [])
	var heroes: Array = save_data.get("heroes", [])
	if bag.is_empty():
		var lbl := Label.new()
		lbl.text = "背包暫無裝備。"
		equip_list_box.add_child(lbl)
		return

	var valid: bool = false
	for it in bag:
		if str(it.get("uid", "")) == selected_equip_uid:
			valid = true
			break
	if not valid:
		selected_equip_uid = str(bag[0].get("uid", ""))

	for it in bag:
		var uid: String = str(it.get("uid", ""))
		var owner_id: String = EquipmentSystem.find_equip_owner_unit_id(uid, heroes)
		var owner_tag: String = " [%s]" % str(config_repo.get_hero_class(owner_id).get("name", owner_id)) if owner_id != "" else ""
		var gem_txt: String = GemSystem.format_socketed_gem_text(it, config_repo)
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(0, 76)
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.add_theme_font_size_override("font_size", 17)
		var mark: String = "▶ " if uid == selected_equip_uid else ""
		btn.text = "%s%s%s
寶石：%s" % [mark, str(it.get("name", uid)), owner_tag, gem_txt]
		btn.pressed.connect(func():
			_play_sfx("ui", "click")
			selected_equip_uid = uid
			_rebuild_equip_panel()
		)
		equip_list_box.add_child(btn)


func _rebuild_cultivation_panel() -> void:
	for c in cult_tracks_box.get_children():
		c.queue_free()
	var cstate: Dictionary = save_data.get("cultivation", CultivationSystem.create_default_cultivation_state())
	var max_lv: int = int(config_repo.cultivation_rules.get("max_level", 10))

	for tid in config_repo.get_all_cultivation_track_ids():
		var tcfg: Dictionary = config_repo.get_cultivation_track(str(tid))
		var cur_lv: int = int(cstate.get(str(tid), 0))
		var is_max: bool = cur_lv >= max_lv
		var cost: int = CultivationSystem.get_upgrade_cost(cur_lv, config_repo)

		var card := PanelContainer.new()
		cult_tracks_box.add_child(card)

		var cv := VBoxContainer.new()
		cv.add_theme_constant_override("separation", 6)
		card.add_child(cv)

		var lbl := Label.new()
		lbl.text = "%s（Lv.%d / %d）" % [str(tcfg["name"]), cur_lv, max_lv]
		lbl.add_theme_font_size_override("font_size", 21)
		lbl.modulate = Color("#ffe599")
		cv.add_child(lbl)

		var desc := Label.new()
		desc.text = str(tcfg["description"])
		desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc.add_theme_font_size_override("font_size", 17)
		cv.add_child(desc)

		var up_btn := Button.new()
		up_btn.custom_minimum_size = Vector2(0, 74)
		up_btn.add_theme_font_size_override("font_size", 19)
		up_btn.disabled = is_max
		if is_max:
			up_btn.text = "已修煉圓滿 (Lv.%d)" % max_lv
		else:
			up_btn.text = "修煉升級至 Lv.%d（消耗 %d 銀兩）" % [cur_lv + 1, cost]
			up_btn.theme_type_variation = &"PrimaryGoldButton"
			up_btn.pressed.connect(func(): _on_upgrade_cultivation(str(tid)))
		cv.add_child(up_btn)


func _on_buy_lv1_gem() -> void:
	var res: Dictionary = GemSystem.buy_lv1_gem(selected_gem_id, save_data, config_repo, 1)
	if bool(res.get("ok", false)):
		_play_sfx("ui", "click")
		save_dirty.emit()
		_append_log("花費 %d 銀兩購得 1 級%s x1。" % [int(res["cost"]), str(res["gem_name"])])
		_refresh_all()
	else:
		_append_log("[color=#e06c75]%s[/color]" % str(res.get("error", "")))


func _on_open_gem_pouch() -> void:
	var inv: Dictionary = save_data.get("inventory", {})
	var cnt: int = int(inv.get("item_gem_pouch", 0))
	if cnt < 1:
		_append_log("[color=#e06c75]背包中沒有一級寶石袋（可由巡邏戰、首領戰或大雁塔掉落）。[/color]")
		return
	var gem_ids: Array = config_repo.get_all_gem_ids()
	var pick_id: String = str(gem_ids[int(Time.get_ticks_usec()) % gem_ids.size()])
	inv["item_gem_pouch"] = cnt - 1
	GemSystem.add_gem(save_data["gems"], pick_id, 1, 1)
	_play_sfx("pet", "wash")
	save_dirty.emit()
	_append_log("[color=#98c379]開啟一級寶石袋，獲得 1 級【%s】x1！[/color]" % str(config_repo.get_gem(pick_id)["name"]))
	_refresh_all()


func _on_combine_gem(gem_id: String, src_lv: int) -> void:
	var res: Dictionary = GemSystem.combine_gem(gem_id, src_lv, save_data, config_repo)
	if bool(res.get("ok", false)):
		_play_sfx("pet", "fuse")
		selected_gem_level = int(res["new_level"])
		save_dirty.emit()
		_append_log("[color=#ffe599]寶石合成成功！獲得 %d 級%s（手續費 %d 銀）。[/color]" % [int(res["new_level"]), str(res["gem_name"]), int(res["fee"])])
		_refresh_all()
	else:
		_append_log("[color=#e06c75]%s[/color]" % str(res.get("error", "")))


func _on_socket_selected() -> void:
	var eq: Dictionary = _find_selected_equip()
	if eq.is_empty():
		return
	var res: Dictionary = GemSystem.socket_gem(eq, selected_gem_id, selected_gem_level, save_data["gems"], config_repo)
	if bool(res.get("ok", false)):
		_play_sfx("pet", "wash")
		save_dirty.emit()
		_append_log("[color=#7bed9f]已將 %d 級%s 鑲嵌至【%s】！[/color]" % [int(res["level"]), str(res["gem_name"]), str(eq["name"])])
		_refresh_all()
	else:
		_append_log("[color=#e06c75]%s[/color]" % str(res.get("error", "")))


func _on_unsocket_selected() -> void:
	var eq: Dictionary = _find_selected_equip()
	if eq.is_empty():
		return
	var res: Dictionary = GemSystem.unsocket_gem(eq, save_data["gems"], config_repo)
	if bool(res.get("ok", false)):
		_play_sfx("ui", "click")
		save_dirty.emit()
		_append_log("已從【%s】卸下 %d 級%s 並返還寶石背包。" % [str(eq["name"]), int(res["level"]), str(res["gem_name"])])
		_refresh_all()
	else:
		_append_log("[color=#f0c975]%s[/color]" % str(res.get("error", "")))


func _on_upgrade_cultivation(track_id: String) -> void:
	var res: Dictionary = CultivationSystem.upgrade_cultivation(track_id, save_data, config_repo)
	if bool(res.get("ok", false)):
		_play_sfx("quest", "complete")
		save_dirty.emit()
		_append_log("[color=#ffe599]【%s】提升至 Lv.%d（消耗 %d 銀兩）！[/color]" % [str(res["track_name"]), int(res["new_level"]), int(res["cost"])])
		_refresh_all()
	else:
		_append_log("[color=#e06c75]%s[/color]" % str(res.get("error", "")))


func _find_selected_equip() -> Dictionary:
	for it in save_data.get("equipment_bag", []):
		if str(it.get("uid", "")) == selected_equip_uid:
			return it
	return {}


func _play_sfx(cat: String, sfx_name: String) -> void:
	if audio_player != null:
		audio_player.play_sfx(cat, sfx_name)


func _append_log(line: String) -> void:
	if log_label != null:
		log_label.append_text(line + "
")
