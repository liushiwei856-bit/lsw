extends Control

signal closed()
signal save_dirty()
signal equipment_crafted(slot_id: String)

const HeroStatCalculator = preload("res://src/core/hero_stat_calculator.gd")
const EquipmentSystem = preload("res://src/core/equipment_system.gd")
const GemSystem = preload("res://src/core/gem_system.gd")
const PartySystem = preload("res://src/core/party_system.gd")
const SeededRng = preload("res://src/core/seeded_rng.gd")
const SafeAreaScript = preload("res://src/presentation/ui/safe_area_container.gd")

var config_repo = null
var audio_player = null
var save_data: Dictionary = {}
var rng = SeededRng.new(20261230)

var selected_hero_index: int = 0
var selected_craft_slot: String = "weapon"
var selected_craft_tier: int = 30
var selected_bag_uid: String = ""

var top_info_label: Label = null
var hero_list_box: VBoxContainer = null
var hero_panel_label: RichTextLabel = null
var unspent_label: Label = null
var alloc_rows_box: VBoxContainer = null
var equipped_grid: GridContainer = null
var slot_bar: HBoxContainer = null
var tier_bar: HBoxContainer = null
var craft_btn: Button = null
var bag_list_box: VBoxContainer = null
var preview_label: RichTextLabel = null
var log_label: RichTextLabel = null


func configure_audio(p_audio_player) -> void:
	audio_player = p_audio_player


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_build_ui()


func open_with_state(p_config_repo, p_save_data: Dictionary) -> void:
	config_repo = p_config_repo
	save_data = p_save_data
	rng.reseed(int(Time.get_ticks_usec()) % 1000000 + 31)
	var heroes: Array = save_data.get("heroes", [])
	selected_hero_index = clampi(selected_hero_index, 0, maxi(0, heroes.size() - 1))
	_refresh_all()


func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color("#181c28")
	add_child(bg)

	var safe := MarginContainer.new()
	safe.set_script(SafeAreaScript)
	safe.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(safe)

	var root_vbox := VBoxContainer.new()
	root_vbox.set_anchors_preset(Control.PRESET_FULL_RECT)
	root_vbox.add_theme_constant_override("separation", 12)
	safe.add_child(root_vbox)

	# Header
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 14)
	root_vbox.add_child(header)

	top_info_label = Label.new()
	top_info_label.text = "角色加點與 6 部位裝備打造"
	top_info_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_info_label.add_theme_font_size_override("font_size", 24)
	header.add_child(top_info_label)

	var btn_buy_iron := Button.new()
	btn_buy_iron.text = "買精鐵 (180銀)"
	btn_buy_iron.custom_minimum_size = Vector2(180, 96)
	btn_buy_iron.add_theme_font_size_override("font_size", 20)
	btn_buy_iron.pressed.connect(_on_buy_iron)
	header.add_child(btn_buy_iron)

	var btn_buy_reset := Button.new()
	btn_buy_reset.text = "買洗點丹 (350銀)"
	btn_buy_reset.custom_minimum_size = Vector2(196, 96)
	btn_buy_reset.add_theme_font_size_override("font_size", 20)
	btn_buy_reset.pressed.connect(_on_buy_reset_pill)
	header.add_child(btn_buy_reset)

	var btn_close := Button.new()
	btn_close.text = "返回地圖"
	btn_close.custom_minimum_size = Vector2(150, 96)
	btn_close.add_theme_font_size_override("font_size", 22)
	btn_close.theme_type_variation = &"CrimsonDangerButton"
	btn_close.pressed.connect(func():
		_play_sfx("ui", "click")
		closed.emit()
	)
	header.add_child(btn_close)

	# 3-Column Body
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 16)
	root_vbox.add_child(body)

	# Col 1: Hero Roster
	var col1 := PanelContainer.new()
	col1.custom_minimum_size = Vector2(310, 0)
	body.add_child(col1)

	hero_list_box = VBoxContainer.new()
	hero_list_box.add_theme_constant_override("separation", 12)
	col1.add_child(hero_list_box)

	# Col 2: 5-Stat Allocation + Live Panel + 6 Equipped Slots
	var col2 := PanelContainer.new()
	col2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(col2)

	var col2_scroll := ScrollContainer.new()
	col2_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col2.add_child(col2_scroll)

	var col2_v := VBoxContainer.new()
	col2_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col2_v.add_theme_constant_override("separation", 10)
	col2_scroll.add_child(col2_v)

	hero_panel_label = RichTextLabel.new()
	hero_panel_label.bbcode_enabled = true
	hero_panel_label.fit_content = true
	hero_panel_label.add_theme_font_size_override("normal_font_size", 20)
	col2_v.add_child(hero_panel_label)

	unspent_label = Label.new()
	unspent_label.text = "剩餘自由潛能點：0"
	unspent_label.add_theme_font_size_override("font_size", 22)
	unspent_label.modulate = Color("#f0c975")
	col2_v.add_child(unspent_label)

	alloc_rows_box = VBoxContainer.new()
	alloc_rows_box.add_theme_constant_override("separation", 8)
	col2_v.add_child(alloc_rows_box)

	var party_actions := HBoxContainer.new()
	party_actions.add_theme_constant_override("separation", 12)
	col2_v.add_child(party_actions)

	var btn_toggle_party := Button.new()
	btn_toggle_party.text = "切換出戰 / 替補（6選4）"
	btn_toggle_party.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_toggle_party.custom_minimum_size = Vector2(0, 76)
	btn_toggle_party.add_theme_font_size_override("font_size", 19)
	btn_toggle_party.theme_type_variation = &"PrimaryGoldButton"
	btn_toggle_party.pressed.connect(_on_toggle_hero_party)
	party_actions.add_child(btn_toggle_party)

	var btn_leader := Button.new()
	btn_leader.text = "設為隊長 (#1)"
	btn_leader.custom_minimum_size = Vector2(180, 76)
	btn_leader.add_theme_font_size_override("font_size", 19)
	btn_leader.theme_type_variation = &"JadeActionButton"
	btn_leader.pressed.connect(_on_set_hero_leader)
	party_actions.add_child(btn_leader)

	var alloc_actions := HBoxContainer.new()
	alloc_actions.add_theme_constant_override("separation", 14)
	col2_v.add_child(alloc_actions)

	var btn_rec := Button.new()
	btn_rec.text = "門派一鍵推薦加點"
	btn_rec.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_rec.custom_minimum_size = Vector2(0, 96)
	btn_rec.add_theme_font_size_override("font_size", 20)
	btn_rec.theme_type_variation = &"JadeActionButton"
	btn_rec.pressed.connect(_on_apply_recommended)
	alloc_actions.add_child(btn_rec)

	var btn_reset := Button.new()
	btn_reset.text = "洗點丹重置"
	btn_reset.custom_minimum_size = Vector2(180, 96)
	btn_reset.add_theme_font_size_override("font_size", 20)
	btn_reset.theme_type_variation = &"CrimsonDangerButton"
	btn_reset.pressed.connect(_on_reset_stats)
	alloc_actions.add_child(btn_reset)

	var eq_title := Label.new()
	eq_title.text = "已穿戴 6 部位裝備（點擊可卸下）："
	eq_title.add_theme_font_size_override("font_size", 19)
	eq_title.modulate = Color("#61afef")
	col2_v.add_child(eq_title)

	equipped_grid = GridContainer.new()
	equipped_grid.columns = 2
	equipped_grid.add_theme_constant_override("h_separation", 12)
	equipped_grid.add_theme_constant_override("v_separation", 10)
	col2_v.add_child(equipped_grid)

	# Col 3: 6-Slot Forge + Equipment Bag + Live Equip Delta Preview
	var col3 := PanelContainer.new()
	col3.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(col3)

	var col3_v := VBoxContainer.new()
	col3_v.add_theme_constant_override("separation", 10)
	col3.add_child(col3_v)

	tier_bar = HBoxContainer.new()
	tier_bar.add_theme_constant_override("separation", 12)
	col3_v.add_child(tier_bar)

	slot_bar = HBoxContainer.new()
	slot_bar.add_theme_constant_override("separation", 10)
	col3_v.add_child(slot_bar)

	craft_btn = Button.new()
	craft_btn.text = "打造裝備"
	craft_btn.custom_minimum_size = Vector2(0, 96)
	craft_btn.add_theme_font_size_override("font_size", 22)
	craft_btn.theme_type_variation = &"PrimaryGoldButton"
	craft_btn.pressed.connect(_on_craft_equipment)
	col3_v.add_child(craft_btn)

	preview_label = RichTextLabel.new()
	preview_label.bbcode_enabled = true
	preview_label.custom_minimum_size = Vector2(0, 128)
	preview_label.add_theme_font_size_override("normal_font_size", 19)
	col3_v.add_child(preview_label)

	var bag_act := HBoxContainer.new()
	bag_act.add_theme_constant_override("separation", 14)
	col3_v.add_child(bag_act)

	var btn_equip := Button.new()
	btn_equip.text = "穿戴所選裝備"
	btn_equip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_equip.custom_minimum_size = Vector2(0, 96)
	btn_equip.add_theme_font_size_override("font_size", 20)
	btn_equip.theme_type_variation = &"JadeActionButton"
	btn_equip.pressed.connect(_on_equip_selected)
	bag_act.add_child(btn_equip)

	var btn_dismantle := Button.new()
	btn_dismantle.text = "分解換銀兩"
	btn_dismantle.custom_minimum_size = Vector2(180, 96)
	btn_dismantle.add_theme_font_size_override("font_size", 20)
	btn_dismantle.theme_type_variation = &"CrimsonDangerButton"
	btn_dismantle.pressed.connect(_on_dismantle_selected)
	bag_act.add_child(btn_dismantle)

	var bag_scroll := ScrollContainer.new()
	bag_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col3_v.add_child(bag_scroll)

	bag_list_box = VBoxContainer.new()
	bag_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bag_list_box.add_theme_constant_override("separation", 8)
	bag_scroll.add_child(bag_list_box)

	log_label = RichTextLabel.new()
	log_label.bbcode_enabled = true
	log_label.scroll_following = true
	log_label.custom_minimum_size = Vector2(0, 96)
	log_label.add_theme_font_size_override("normal_font_size", 18)
	col3_v.add_child(log_label)


func _refresh_all() -> void:
	if config_repo == null or save_data.is_empty():
		return
	var p: Dictionary = save_data.get("player", {})
	var inv: Dictionary = save_data.get("inventory", {})
	var flags: Dictionary = save_data.get("world_flags", {})
	var pity_max: int = int(config_repo.equipment_rules.get("craft_pity_threshold", 10))
	var pity_cur: int = int(flags.get("craft_pity_counter", 0))

	top_info_label.text = "角色與裝備 | 銀兩：%d | 精鐵：%d | 洗點丹：%d | 珍品保底：%d/%d" % [
		int(p.get("gold", 0)),
		int(inv.get("item_craft_iron", 0)),
		int(inv.get("item_stat_reset", 0)),
		pity_cur,
		pity_max
	]
	_rebuild_hero_list()
	_rebuild_hero_detail_and_alloc()
	_rebuild_forge_controls()
	_rebuild_bag_list()
	_refresh_equip_preview()


func _rebuild_hero_list() -> void:
	for c in hero_list_box.get_children():
		c.queue_free()
	var heroes: Array = save_data.get("heroes", [])
	var bag: Array = save_data.get("equipment_bag", [])
	for i in range(heroes.size()):
		var h: Dictionary = heroes[i]
		var uid: String = str(h.get("unit_id", ""))
		var ccfg: Dictionary = config_repo.get_hero_class(uid)
		var st: Dictionary = HeroStatCalculator.compute_hero_stats(h, bag, config_repo)
		var unspent: int = HeroStatCalculator.get_unspent_points(h, config_repo)
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(0, 108)
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.add_theme_font_size_override("font_size", 19)
		var slot_idx: int = PartySystem.get_party_slot_index(uid, save_data)
		var party_tag: String = (" [出戰#%d]" % (slot_idx + 1)) if slot_idx >= 0 else " [替補]"
		var prefix: String = "▶ " if i == selected_hero_index else ""
		var pt_tag: String = " [+%d點]" % unspent if unspent > 0 else ""
		btn.text = "%s%s%s（%s）Lv.%d%s
HP %d | 攻 %d/%d | 速 %d" % [
			prefix, str(ccfg.get("name", uid)), party_tag, str(ccfg.get("sect", "")),
			int(st["level"]), pt_tag, int(st["max_hp"]), int(st["patk"]), int(st["matk"]), int(st["speed"])
		]
		btn.pressed.connect(func():
			_play_sfx("ui", "click")
			selected_hero_index = i
			_refresh_all()
		)
		hero_list_box.add_child(btn)


func _rebuild_hero_detail_and_alloc() -> void:
	for c in alloc_rows_box.get_children():
		c.queue_free()
	for c in equipped_grid.get_children():
		c.queue_free()

	var heroes: Array = save_data.get("heroes", [])
	if heroes.is_empty():
		return
	var h: Dictionary = heroes[selected_hero_index]
	var bag: Array = save_data.get("equipment_bag", [])
	var uid: String = str(h.get("unit_id", ""))
	var ccfg: Dictionary = config_repo.get_hero_class(uid)
	var st: Dictionary = HeroStatCalculator.compute_hero_stats(h, bag, config_repo)
	var unspent: int = HeroStatCalculator.get_unspent_points(h, config_repo)
	var totals: Dictionary = st["total_attrs"]
	var alloc: Dictionary = h.get("allocated", {})

	hero_panel_label.text = "[b]%s[/b]（%s | Lv.%d）— %s
氣血 [color=#98c379]%d[/color] | 法力 [color=#61afef]%d[/color] | 速度 [color=#f0c975]%d[/color] | 暴擊 %d%%
物攻 %d | 物防 %d | 法攻 %d | 法防 %d | 封/抗 %d/%d" % [
		str(ccfg.get("name", uid)), str(ccfg.get("sect", "")), int(st["level"]), str(ccfg.get("role_desc", "")),
		int(st["max_hp"]), int(st["max_mp"]), int(st["speed"]), int(round(float(st["crit_rate"]) * 100.0)),
		int(st["patk"]), int(st["pdef"]), int(st["matk"]), int(st["mdef"]), int(st["seal_hit"]), int(st["seal_resist"])
	]
	unspent_label.text = "剩餘自由潛能點：%d" % unspent

	for k in HeroStatCalculator.STAT_KEYS:
		var ks: String = str(k)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		alloc_rows_box.add_child(row)

		var lbl := Label.new()
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.add_theme_font_size_override("font_size", 20)
		lbl.text = "%s：總計 %d（已加 %d）" % [str(HeroStatCalculator.STAT_LABELS[ks]), int(totals[ks]), int(alloc.get(ks, 0))]
		row.add_child(lbl)

		var b1 := Button.new()
		b1.text = "+1"
		b1.custom_minimum_size = Vector2(96, 68)
		b1.add_theme_font_size_override("font_size", 20)
		b1.disabled = unspent <= 0
		b1.pressed.connect(func(): _on_add_stat(ks, 1))
		row.add_child(b1)

		var b5 := Button.new()
		b5.text = "+5"
		b5.custom_minimum_size = Vector2(96, 68)
		b5.add_theme_font_size_override("font_size", 20)
		b5.disabled = unspent <= 0
		b5.pressed.connect(func(): _on_add_stat(ks, 5))
		row.add_child(b5)

	# 6 Equipped Slots
	var bag_map: Dictionary = {}
	for it in bag:
		bag_map[str(it.get("uid", ""))] = it
	var eq_map: Dictionary = h.get("equipped", {})
	for slot_id in config_repo.get_all_equipment_slot_ids():
		var scfg: Dictionary = config_repo.get_equipment_slot(str(slot_id))
		var eq_uid: String = str(eq_map.get(str(slot_id), ""))
		var btn := Button.new()
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0, 74)
		btn.add_theme_font_size_override("font_size", 18)
		if eq_uid != "" and bag_map.has(eq_uid):
			var eq_item: Dictionary = bag_map[eq_uid]
			btn.text = "%s：%s" % [str(scfg.get("name", slot_id)), str(eq_item.get("name", eq_uid))]
			btn.modulate = Color("#f0c975") if bool(eq_item.get("is_high_tier", false)) else Color.WHITE
			btn.pressed.connect(func(): _on_unequip_slot(str(slot_id)))
		else:
			btn.text = "%s：（空）" % str(scfg.get("name", slot_id))
			btn.disabled = true
		equipped_grid.add_child(btn)


func _rebuild_forge_controls() -> void:
	for c in tier_bar.get_children():
		c.queue_free()
	for c in slot_bar.get_children():
		c.queue_free()

	for lv in config_repo.get_all_equipment_tier_levels():
		var tcfg: Dictionary = config_repo.get_equipment_tier(int(lv))
		var btn := Button.new()
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0, 72)
		btn.add_theme_font_size_override("font_size", 18)
		var mark: String = "★ " if int(lv) == selected_craft_tier else ""
		btn.text = "%sLv.%d (%d銀/%d鐵)" % [mark, int(lv), int(tcfg["gold_cost"]), int(tcfg["iron_cost"])]
		btn.pressed.connect(func():
			_play_sfx("ui", "click")
			selected_craft_tier = int(lv)
			_rebuild_forge_controls()
		)
		tier_bar.add_child(btn)

	for sl in config_repo.get_all_equipment_slot_ids():
		var scfg: Dictionary = config_repo.get_equipment_slot(str(sl))
		var btn := Button.new()
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0, 72)
		btn.add_theme_font_size_override("font_size", 18)
		var mark: String = "★" if str(sl) == selected_craft_slot else ""
		btn.text = "%s%s" % [mark, str(scfg.get("name", sl))]
		btn.pressed.connect(func():
			_play_sfx("ui", "click")
			selected_craft_slot = str(sl)
			_rebuild_forge_controls()
		)
		slot_bar.add_child(btn)

	var t_cur: Dictionary = config_repo.get_equipment_tier(selected_craft_tier)
	var s_cur: Dictionary = config_repo.get_equipment_slot(selected_craft_slot)
	craft_btn.text = "打造 Lv.%d %s（消耗 %d 銀兩 + %d 精鐵，10 抽必出珍品）" % [
		selected_craft_tier, str(s_cur.get("name", selected_craft_slot)),
		int(t_cur.get("gold_cost", 300)), int(t_cur.get("iron_cost", 1))
	]


func _rebuild_bag_list() -> void:
	for c in bag_list_box.get_children():
		c.queue_free()
	var bag: Array = save_data.get("equipment_bag", [])
	var heroes: Array = save_data.get("heroes", [])
	if bag.is_empty():
		var lbl := Label.new()
		lbl.text = "裝備背包為空，請點擊上方打造裝備。"
		bag_list_box.add_child(lbl)
		return

	var valid_selection: bool = false
	for it in bag:
		if str(it.get("uid", "")) == selected_bag_uid:
			valid_selection = true
			break
	if not valid_selection:
		selected_bag_uid = str(bag[0].get("uid", ""))

	for it in bag:
		var uid: String = str(it.get("uid", ""))
		var owner_id: String = EquipmentSystem.find_equip_owner_unit_id(uid, heroes)
		var owner_tag: String = ""
		if owner_id != "":
			owner_tag = " [%s穿戴]" % str(config_repo.get_hero_class(owner_id).get("name", owner_id))
		var blue_id: String = str(it.get("blue_affix", ""))
		var blue_tag: String = " <藍:%s>" % str(config_repo.get_blue_affix(blue_id).get("name", blue_id)) if blue_id != "" else ""
		var sel_tag: String = "▶ " if uid == selected_bag_uid else ""

		var btn := Button.new()
		btn.custom_minimum_size = Vector2(0, 74)
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.add_theme_font_size_override("font_size", 18)
		btn.text = "%s%s%s%s" % [sel_tag, str(it.get("name", uid)), blue_tag, owner_tag]
		if bool(it.get("is_high_tier", false)):
			btn.modulate = Color("#f0c975")
		btn.pressed.connect(func():
			_play_sfx("ui", "click")
			selected_bag_uid = uid
			_rebuild_bag_list()
			_refresh_equip_preview()
		)
		bag_list_box.add_child(btn)


func _refresh_equip_preview() -> void:
	var bag: Array = save_data.get("equipment_bag", [])
	var heroes: Array = save_data.get("heroes", [])
	if bag.is_empty() or heroes.is_empty() or selected_bag_uid == "":
		preview_label.text = "點選下方裝備查看完整白字／綠字／藍字詞條與穿戴差值預覽。"
		return

	var item: Dictionary = {}
	for it in bag:
		if str(it.get("uid", "")) == selected_bag_uid:
			item = it
			break
	if item.is_empty():
		return

	var ws_parts: Array = []
	for k in item.get("white_stats", {}).keys():
		ws_parts.append("%s +%d" % [str(k).to_upper(), int(item["white_stats"][k])])
	var gs_parts: Array = []
	for gk in item.get("green_stats", {}).keys():
		gs_parts.append("%s +%d" % [str(HeroStatCalculator.STAT_LABELS.get(gk, gk)), int(item["green_stats"][gk])])
	var gs_str: String = ", ".join(gs_parts) if not gs_parts.is_empty() else "無"

	var af_id: String = str(item.get("blue_affix", ""))
	var af_str: String = "無"
	if af_id != "":
		var af: Dictionary = config_repo.get_blue_affix(af_id)
		af_str = "[color=#61afef]%s（%s）[/color]" % [str(af.get("name", af_id)), str(af.get("description", ""))]

	var pv: Dictionary = HeroStatCalculator.preview_equip_delta(heroes[selected_hero_index], item, bag, config_repo)
	var d: Dictionary = pv["delta"]
	var delta_parts: Array = []
	for dk in ["max_hp", "max_mp", "patk", "pdef", "matk", "mdef", "speed", "seal_hit", "seal_resist"]:
		var v: int = int(d[dk])
		if v != 0:
			var col: String = "#98c379" if v > 0 else "#e06c75"
			delta_parts.append("[color=%s]%s %+d[/color]" % [col, dk.to_upper(), v])
	if absf(float(d["crit_rate"])) > 0.0001:
		var cv: float = float(d["crit_rate"]) * 100.0
		var ccol: String = "#98c379" if cv > 0.0 else "#e06c75"
		delta_parts.append("[color=%s]CRIT %+.1f%%[/color]" % [ccol, cv])
	var delta_str: String = " | ".join(delta_parts) if not delta_parts.is_empty() else "無變化"

	preview_label.text = "[b]%s[/b]
白字：%s  |  [color=#98c379]綠字：%s[/color]
藍字：%s
穿戴預覽差值：%s" % [
		str(item.get("name", "")), ", ".join(ws_parts), gs_str, af_str, delta_str
	]


func _on_add_stat(stat_key: String, amount: int) -> void:
	var heroes: Array = save_data.get("heroes", [])
	var res: Dictionary = HeroStatCalculator.allocate_stat(heroes[selected_hero_index], stat_key, amount, config_repo)
	if bool(res.get("ok", false)):
		_play_sfx("ui", "click")
		heroes[selected_hero_index] = res["hero"]
		save_dirty.emit()
		_refresh_all()
	else:
		_append_log("[color=#e06c75]%s[/color]" % str(res.get("error", "")))


func _on_toggle_hero_party() -> void:
	var heroes: Array = save_data.get("heroes", [])
	if heroes.is_empty():
		return
	var uid: String = str(heroes[selected_hero_index].get("unit_id", ""))
	var res: Dictionary = PartySystem.toggle_member(uid, save_data)
	if bool(res.get("ok", false)):
		_play_sfx("ui", "click")
		save_dirty.emit()
		_append_log("[color=#98c379]編隊更新成功：目前出戰 %d/4 人。[/color]" % PartySystem.get_active_party(save_data).size())
		_refresh_all()
	else:
		_append_log("[color=#e06c75]%s[/color]" % str(res.get("error", "")))


func _on_set_hero_leader() -> void:
	var heroes: Array = save_data.get("heroes", [])
	if heroes.is_empty():
		return
	var uid: String = str(heroes[selected_hero_index].get("unit_id", ""))
	var res: Dictionary = PartySystem.set_leader(uid, save_data)
	if bool(res.get("ok", false)):
		_play_sfx("ui", "click")
		save_dirty.emit()
		_append_log("[color=#ffe599]已設定為 1 號位隊長（享有陣法隊長位加成）！[/color]")
		_refresh_all()
	else:
		_append_log("[color=#e06c75]%s[/color]" % str(res.get("error", "")))


func _on_apply_recommended() -> void:
	var heroes: Array = save_data.get("heroes", [])
	var res: Dictionary = HeroStatCalculator.apply_recommended_allocation(heroes[selected_hero_index], config_repo)
	if bool(res.get("ok", false)):
		_play_sfx("pet", "wash")
		heroes[selected_hero_index] = res["hero"]
		_append_log("[color=#98c379]已按門派推薦方案分配 %d 點自由潛能。[/color]" % int(res["allocated_points"]))
		save_dirty.emit()
		_refresh_all()
	else:
		_append_log("[color=#f0c975]%s[/color]" % str(res.get("error", "")))


func _on_reset_stats() -> void:
	var inv: Dictionary = save_data["inventory"]
	var qty: int = int(inv.get("item_stat_reset", 0))
	if qty < 1:
		_append_log("[color=#e06c75]洗點丹不足，請先點擊上方購買。[/color]")
		return
	var heroes: Array = save_data.get("heroes", [])
	var res: Dictionary = HeroStatCalculator.reset_allocation(heroes[selected_hero_index], config_repo)
	if not bool(res.get("ok", false)):
		_append_log("[color=#f0c975]%s[/color]" % str(res.get("error", "")))
		return
	_play_sfx("pet", "wash")
	inv["item_stat_reset"] = qty - 1
	heroes[selected_hero_index] = res["hero"]
	_append_log("[color=#f0c975]消耗 1 顆洗點丹，成功重置並返還 %d 點自由潛能。[/color]" % int(res["refunded_points"]))
	save_dirty.emit()
	_refresh_all()


func _on_craft_equipment() -> void:
	var bag: Array = save_data["equipment_bag"]
	var max_bag: int = int(config_repo.equipment_rules.get("max_bag_size", 60))
	if bag.size() >= max_bag:
		_append_log("[color=#e06c75]裝備背包已滿（上限 %d 件），請先分解多餘裝備。[/color]" % max_bag)
		return

	var tcfg: Dictionary = config_repo.get_equipment_tier(selected_craft_tier)
	var gold_cost: int = int(tcfg.get("gold_cost", 300))
	var iron_cost: int = int(tcfg.get("iron_cost", 1))
	var player: Dictionary = save_data["player"]
	var inv: Dictionary = save_data["inventory"]

	if int(player.get("gold", 0)) < gold_cost:
		_append_log("[color=#e06c75]銀兩不足（需要 %d 銀兩）。[/color]" % gold_cost)
		return
	if int(inv.get("item_craft_iron", 0)) < iron_cost:
		_append_log("[color=#e06c75]百煉精鐵不足（需要 %d 塊）。[/color]" % iron_cost)
		return

	var flags: Dictionary = save_data["world_flags"]
	var cur_pity: int = int(flags.get("craft_pity_counter", 0))
	var res: Dictionary = EquipmentSystem.craft_equipment(selected_craft_slot, selected_craft_tier, cur_pity, config_repo, rng)
	if not bool(res.get("ok", false)):
		_append_log("[color=#e06c75]%s[/color]" % str(res.get("error", "")))
		return

	player["gold"] = int(player["gold"]) - gold_cost
	inv["item_craft_iron"] = int(inv["item_craft_iron"]) - iron_cost
	flags["craft_pity_counter"] = int(res["next_pity_counter"])
	flags["total_crafts"] = int(flags.get("total_crafts", 0)) + 1
	equipment_crafted.emit(selected_craft_slot)

	var new_item: Dictionary = res["item"]
	bag.insert(0, new_item)
	selected_bag_uid = str(new_item["uid"])

	_play_sfx("pet", "fuse" if bool(res["is_high_tier"]) else "wash")
	var tag: String = " [color=#f0c975]【觸發 10 抽珍品保底!】[/color]" if bool(res["pity_triggered"]) else (" [color=#98c379]【歐氣珍品!】[/color]" if bool(res["is_high_tier"]) else "")
	_append_log("打造完成：%s%s" % [str(new_item["name"]), tag])
	save_dirty.emit()
	_refresh_all()


func _on_equip_selected() -> void:
	if selected_bag_uid == "":
		return
	var res: Dictionary = EquipmentSystem.equip_item(selected_hero_index, selected_bag_uid, save_data["heroes"], save_data["equipment_bag"])
	if bool(res.get("ok", false)):
		_play_sfx("ui", "click")
		_append_log("[color=#98c379]已穿戴 %s。[/color]" % str(res["item_name"]))
		save_dirty.emit()
		_refresh_all()
	else:
		_append_log("[color=#e06c75]%s[/color]" % str(res.get("error", "")))


func _on_unequip_slot(slot_id: String) -> void:
	var heroes: Array = save_data.get("heroes", [])
	var res: Dictionary = EquipmentSystem.unequip_slot(heroes[selected_hero_index], slot_id)
	if bool(res.get("ok", false)):
		_play_sfx("ui", "click")
		_append_log("已卸下 %s 部位裝備。" % str(config_repo.get_equipment_slot(slot_id).get("name", slot_id)))
		save_dirty.emit()
		_refresh_all()


func _on_dismantle_selected() -> void:
	if selected_bag_uid == "":
		return
	var res: Dictionary = EquipmentSystem.dismantle_item(selected_bag_uid, save_data["heroes"], save_data["equipment_bag"], config_repo)
	if bool(res.get("ok", false)):
		_play_sfx("ui", "click")
		var refund: int = int(res["refund_gold"])
		save_data["player"]["gold"] = int(save_data["player"]["gold"]) + refund
		selected_bag_uid = ""
		_append_log("分解 %s，回收 %d 銀兩。" % [str(res["item_name"]), refund])
		save_dirty.emit()
		_refresh_all()
	else:
		_append_log("[color=#e06c75]%s[/color]" % str(res.get("error", "")))


func _on_buy_iron() -> void:
	var price: int = int(config_repo.get_item("item_craft_iron").get("value", 180))
	var p: Dictionary = save_data["player"]
	if int(p.get("gold", 0)) < price:
		_append_log("[color=#e06c75]銀兩不足（需要 %d 銀兩）。[/color]" % price)
		return
	_play_sfx("ui", "click")
	p["gold"] = int(p["gold"]) - price
	var inv: Dictionary = save_data["inventory"]
	inv["item_craft_iron"] = int(inv.get("item_craft_iron", 0)) + 1
	_append_log("購得百煉精鐵 x1。")
	save_dirty.emit()
	_refresh_all()


func _on_buy_reset_pill() -> void:
	var price: int = int(config_repo.get_item("item_stat_reset").get("value", 350))
	var p: Dictionary = save_data["player"]
	if int(p.get("gold", 0)) < price:
		_append_log("[color=#e06c75]銀兩不足（需要 %d 銀兩）。[/color]" % price)
		return
	_play_sfx("ui", "click")
	p["gold"] = int(p["gold"]) - price
	var inv: Dictionary = save_data["inventory"]
	inv["item_stat_reset"] = int(inv.get("item_stat_reset", 0)) + 1
	_append_log("購得洗點丹 x1。")
	save_dirty.emit()
	_refresh_all()


func _play_sfx(cat: String, sfx_name: String) -> void:
	if audio_player != null:
		audio_player.play_sfx(cat, sfx_name)


func _append_log(line: String) -> void:
	if log_label != null:
		log_label.append_text(line + "
")
