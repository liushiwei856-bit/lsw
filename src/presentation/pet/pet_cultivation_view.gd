extends Control

signal closed()
signal save_dirty()
signal pet_washed()

const PetCultivationSystem = preload("res://src/core/pet_cultivation_system.gd")
const PetStatCalculator = preload("res://src/core/pet_stat_calculator.gd")
const SeededRng = preload("res://src/core/seeded_rng.gd")
const SafeAreaScript = preload("res://src/presentation/ui/safe_area_container.gd")

var config_repo = null
var audio_player = null
var save_data: Dictionary = {}
var rng = SeededRng.new(202612)

var selected_pet_index: int = 0
var fusion_partner_index: int = -1
var selected_book_item_id: String = "book_high_crit"
var selected_shop_species_id: String = "pet_flame_beast"

var top_info_label: Label = null
var pet_list_box: VBoxContainer = null
var detail_label: RichTextLabel = null
var skills_flow: HFlowContainer = null
var books_box: HBoxContainer = null
var partner_box: HBoxContainer = null
var log_label: RichTextLabel = null
var tooltip_label: Label = null


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_build_ui()


func configure_audio(p_audio_player) -> void:
	audio_player = p_audio_player


func open_with_state(p_config_repo, p_save_data: Dictionary) -> void:
	config_repo = p_config_repo
	save_data = p_save_data
	rng.reseed(int(Time.get_ticks_usec()) % 1000000 + 7)
	var pets: Array = save_data.get("pets", [])
	selected_pet_index = clampi(selected_pet_index, 0, maxi(0, pets.size() - 1))
	_sync_default_fusion_partner()
	_refresh_all()


func _build_ui() -> void:
	var bg = ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color("#181c28")
	add_child(bg)

	var safe = MarginContainer.new()
	safe.set_script(SafeAreaScript)
	safe.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(safe)

	var root_vbox = VBoxContainer.new()
	root_vbox.set_anchors_preset(Control.PRESET_FULL_RECT)
	root_vbox.add_theme_constant_override("separation", 14)
	safe.add_child(root_vbox)

	# Header bar
	var header = HBoxContainer.new()
	header.add_theme_constant_override("separation", 16)
	root_vbox.add_child(header)

	top_info_label = Label.new()
	top_info_label.text = "召喚獸養成中心"
	top_info_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_info_label.add_theme_font_size_override("font_size", 26)
	header.add_child(top_info_label)

	var btn_buy_dew = Button.new()
	btn_buy_dew.text = "買金柳露 (200銀)"
	btn_buy_dew.custom_minimum_size = Vector2(210, 96)
	btn_buy_dew.add_theme_font_size_override("font_size", 22)
	btn_buy_dew.pressed.connect(_on_buy_dew)
	header.add_child(btn_buy_dew)

	var btn_buy_pet = Button.new()
	btn_buy_pet.text = "買胚子寵 (500銀)"
	btn_buy_pet.custom_minimum_size = Vector2(210, 96)
	btn_buy_pet.add_theme_font_size_override("font_size", 22)
	btn_buy_pet.pressed.connect(_on_buy_blank_pet)
	header.add_child(btn_buy_pet)

	var btn_close = Button.new()
	btn_close.text = "返回地圖"
	btn_close.custom_minimum_size = Vector2(160, 96)
	btn_close.add_theme_font_size_override("font_size", 24)
	btn_close.theme_type_variation = &"CrimsonDangerButton"
	btn_close.pressed.connect(func(): closed.emit())
	header.add_child(btn_close)

	# Main 3-column body
	var body = HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 18)
	root_vbox.add_child(body)

	# Col 1: Pet roster
	var left_panel = PanelContainer.new()
	left_panel.custom_minimum_size = Vector2(360, 0)
	body.add_child(left_panel)

	var left_scroll = ScrollContainer.new()
	left_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left_panel.add_child(left_scroll)

	pet_list_box = VBoxContainer.new()
	pet_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pet_list_box.add_theme_constant_override("separation", 12)
	left_scroll.add_child(pet_list_box)

	# Col 2: Selected pet details + clickable skill badges
	var mid_panel = PanelContainer.new()
	mid_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(mid_panel)

	var mid_vbox = VBoxContainer.new()
	mid_vbox.add_theme_constant_override("separation", 12)
	mid_panel.add_child(mid_vbox)

	detail_label = RichTextLabel.new()
	detail_label.bbcode_enabled = true
	detail_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	detail_label.add_theme_font_size_override("normal_font_size", 22)
	mid_vbox.add_child(detail_label)

	var sk_title = Label.new()
	sk_title.text = "技能欄（點擊查看詳情；[鎖] 為綁定技，打書 100% 不會被覆蓋）："
	sk_title.add_theme_font_size_override("font_size", 20)
	sk_title.modulate = Color("#f0c975")
	mid_vbox.add_child(sk_title)

	skills_flow = HFlowContainer.new()
	skills_flow.add_theme_constant_override("h_separation", 12)
	skills_flow.add_theme_constant_override("v_separation", 12)
	mid_vbox.add_child(skills_flow)

	var btn_set_active = Button.new()
	btn_set_active.text = "設為出戰召喚獸"
	btn_set_active.custom_minimum_size = Vector2(220, 96)
	btn_set_active.add_theme_font_size_override("font_size", 24)
	btn_set_active.theme_type_variation = &"JadeActionButton"
	btn_set_active.pressed.connect(_on_set_active_pet)
	mid_vbox.add_child(btn_set_active)

	# Col 3: Cultivation actions (Wash / Skill Book / Fusion) + Result Log
	var right_panel = PanelContainer.new()
	right_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(right_panel)

	var right_vbox = VBoxContainer.new()
	right_vbox.add_theme_constant_override("separation", 14)
	right_panel.add_child(right_vbox)

	# Action 1: 金柳露洗煉
	var btn_wash = Button.new()
	btn_wash.theme_type_variation = &"PrimaryGoldButton"
	btn_wash.text = "1. 金柳露洗煉（消耗 1 金柳露，10 抽必出珍品）"
	btn_wash.custom_minimum_size = Vector2(0, 96)
	btn_wash.add_theme_font_size_override("font_size", 22)
	btn_wash.pressed.connect(_on_wash_pet)
	right_vbox.add_child(btn_wash)

	# Action 2: 打書覆蓋
	var book_lbl = Label.new()
	book_lbl.text = "2. 選擇獸訣並打書覆蓋（優先頂書開格，滿格隨機替換可覆蓋技）："
	book_lbl.add_theme_font_size_override("font_size", 20)
	right_vbox.add_child(book_lbl)

	var book_scroll = ScrollContainer.new()
	book_scroll.custom_minimum_size = Vector2(0, 112)
	book_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	right_vbox.add_child(book_scroll)

	books_box = HBoxContainer.new()
	books_box.add_theme_constant_override("separation", 12)
	book_scroll.add_child(books_box)

	var book_act_row = HBoxContainer.new()
	book_act_row.add_theme_constant_override("separation", 16)
	right_vbox.add_child(book_act_row)

	var btn_apply_book = Button.new()
	btn_apply_book.text = "使用所選獸訣打書"
	btn_apply_book.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_apply_book.custom_minimum_size = Vector2(0, 96)
	btn_apply_book.add_theme_font_size_override("font_size", 22)
	btn_apply_book.pressed.connect(_on_apply_book)
	book_act_row.add_child(btn_apply_book)

	var btn_buy_book = Button.new()
	btn_buy_book.text = "購買所選獸訣"
	btn_buy_book.custom_minimum_size = Vector2(180, 96)
	btn_buy_book.add_theme_font_size_override("font_size", 20)
	btn_buy_book.pressed.connect(_on_buy_selected_book)
	book_act_row.add_child(btn_buy_book)

	# Action 3: 雙寵合寵
	var fuse_lbl = Label.new()
	fuse_lbl.text = "3. 選擇副寵並合寵（繼承雙親資質區間與去重技能池）："
	fuse_lbl.add_theme_font_size_override("font_size", 20)
	right_vbox.add_child(fuse_lbl)

	partner_box = HBoxContainer.new()
	partner_box.add_theme_constant_override("separation", 12)
	right_vbox.add_child(partner_box)

	var btn_fuse = Button.new()
	btn_fuse.text = "執行雙寵合寵（消耗主寵與副寵）"
	btn_fuse.custom_minimum_size = Vector2(0, 96)
	btn_fuse.add_theme_font_size_override("font_size", 22)
	btn_fuse.theme_type_variation = &"PrimaryGoldButton"
	btn_fuse.pressed.connect(_on_fuse_pets)
	right_vbox.add_child(btn_fuse)

	log_label = RichTextLabel.new()
	log_label.bbcode_enabled = true
	log_label.scroll_following = true
	log_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	log_label.add_theme_font_size_override("normal_font_size", 20)
	right_vbox.add_child(log_label)

	# Bottom tooltip bar
	tooltip_label = Label.new()
	tooltip_label.text = "提示：所有洗煉、打書與合寵結果都會自動原子存檔，並直接套用至 5v5 戰鬥出戰位。"
	tooltip_label.add_theme_font_size_override("font_size", 21)
	tooltip_label.modulate = Color("#98c379")
	root_vbox.add_child(tooltip_label)


func _refresh_all() -> void:
	if config_repo == null or save_data.is_empty():
		return
	var player: Dictionary = save_data.get("player", {})
	var inv: Dictionary = save_data.get("inventory", {})
	var dew_cnt: int = int(inv.get("item_pet_dew", 0))
	top_info_label.text = "召喚獸養成中心 | 銀兩：%d | 金柳露：%d | 擁有召喚獸：%d 隻" % [
		int(player.get("gold", 0)),
		dew_cnt,
		save_data.get("pets", []).size()
	]
	_rebuild_pet_list()
	_rebuild_detail()
	_rebuild_books_bar()
	_rebuild_partner_bar()


func _rebuild_pet_list() -> void:
	for c in pet_list_box.get_children():
		c.queue_free()
	var pets: Array = save_data.get("pets", [])
	for i in range(pets.size()):
		var p: Dictionary = pets[i]
		var btn = Button.new()
		btn.custom_minimum_size = Vector2(0, 96)
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.add_theme_font_size_override("font_size", 20)
		var active_tag: String = " [出戰]" if bool(p.get("is_active_battle_pet", false)) else ""
		var sel_tag: String = "▶ " if i == selected_pet_index else ""
		var total_sk: int = p.get("bound_skills", []).size() + p.get("skills", []).size()
		btn.text = "%s%s%s
Lv.%d | 成長 %.3f | %d 技" % [
			sel_tag, str(p.get("name", "召喚獸")), active_tag,
			int(p.get("level", 30)), float(p.get("growth", 1.2)), total_sk
		]
		btn.pressed.connect(func():
			selected_pet_index = i
			_sync_default_fusion_partner()
			_refresh_all()
		)
		pet_list_box.add_child(btn)


func _rebuild_detail() -> void:
	for c in skills_flow.get_children():
		c.queue_free()
	var pets: Array = save_data.get("pets", [])
	if pets.is_empty():
		detail_label.text = "目前沒有召喚獸，請點上方購買胚子寵。"
		return
	var p: Dictionary = pets[selected_pet_index]
	var stats: Dictionary = PetStatCalculator.compute_stats(p, config_repo)
	var apt: Dictionary = p.get("aptitudes", {})
	var pity_max: int = int(config_repo.pet_rules.get("wash_pity_threshold", 10))
	var pity_cur: int = int(p.get("wash_pity_counter", 0))

	var lines: Array = [
		"[b]%s[/b]（第 %d 代 | Lv.%d）" % [str(p.get("name", "")), int(p.get("generation", 1)), int(p.get("level", 30))],
		"洗煉珍品保底進度：[color=#f0c975]%d / %d[/color]   成長率：[color=#61afef]%.3f[/color]" % [pity_cur, pity_max, float(p.get("growth", 1.2))],
		"",
		"[b]資質面板[/b]：攻 %d | 防 %d | 體 %d | 法 %d | 速 %d" % [
			int(apt.get("atk", 0)), int(apt.get("def", 0)), int(apt.get("hp", 0)),
			int(apt.get("mag", 0)), int(apt.get("spd", 0))
		],
		"[b]戰鬥面板[/b]：氣血 %d | 法力 %d | 物攻 %d | 物防 %d" % [
			int(stats["max_hp"]), int(stats["max_mp"]), int(stats["patk"]), int(stats["pdef"])
		],
		"　　　　　法攻 %d | 法防 %d | 速度 %d | 暴擊 %d%%" % [
			int(stats["matk"]), int(stats["mdef"]), int(stats["speed"]), int(round(float(stats["crit_rate"]) * 100.0))
		]
	]
	detail_label.text = "
".join(lines)

	for bsk in p.get("bound_skills", []):
		_add_skill_badge(str(bsk), true)
	for sk in p.get("skills", []):
		_add_skill_badge(str(sk), false)


func _add_skill_badge(skill_id: String, is_bound: bool) -> void:
	var info: Dictionary = config_repo.get_pet_skill_display(skill_id)
	var btn = Button.new()
	btn.custom_minimum_size = Vector2(140, 64)
	btn.add_theme_font_size_override("font_size", 19)
	btn.text = ("[鎖] " if is_bound else "") + str(info["name"])
	btn.modulate = Color("#f0c975") if is_bound else Color("#98c379")
	btn.pressed.connect(func():
		tooltip_label.text = "【%s】%s" % [str(info["name"]), str(info["description"])]
	)
	skills_flow.add_child(btn)


func _rebuild_books_bar() -> void:
	for c in books_box.get_children():
		c.queue_free()
	var inv: Dictionary = save_data.get("inventory", {})
	for item_id in config_repo.get_all_pet_book_item_ids():
		var bcfg: Dictionary = config_repo.get_pet_book(str(item_id))
		var qty: int = int(inv.get(str(item_id), 0))
		var btn = Button.new()
		btn.custom_minimum_size = Vector2(180, 96)
		btn.add_theme_font_size_override("font_size", 18)
		var mark: String = "★ " if str(item_id) == selected_book_item_id else ""
		btn.text = "%s%s
持有: %d" % [mark, str(bcfg.get("name", item_id)), qty]
		btn.pressed.connect(func():
			selected_book_item_id = str(item_id)
			var info: Dictionary = config_repo.get_pet_skill_display(str(bcfg.get("skill_id", "")))
			tooltip_label.text = "%s：%s" % [str(bcfg.get("name", "")), str(info["description"])]
			_rebuild_books_bar()
		)
		books_box.add_child(btn)


func _rebuild_partner_bar() -> void:
	for c in partner_box.get_children():
		c.queue_free()
	var pets: Array = save_data.get("pets", [])
	for i in range(pets.size()):
		if i == selected_pet_index:
			continue
		var p: Dictionary = pets[i]
		var btn = Button.new()
		btn.custom_minimum_size = Vector2(180, 96)
		btn.add_theme_font_size_override("font_size", 18)
		var mark: String = "★ " if i == fusion_partner_index else ""
		btn.text = "%s副寵: %s
(%d 可替換技)" % [mark, str(p.get("name", "")), p.get("skills", []).size()]
		btn.pressed.connect(func():
			fusion_partner_index = i
			_rebuild_partner_bar()
		)
		partner_box.add_child(btn)
	if partner_box.get_child_count() == 0:
		var lbl = Label.new()
		lbl.text = "需要至少 2 隻召喚獸才能合寵，請先購買胚子寵。"
		lbl.add_theme_font_size_override("font_size", 20)
		partner_box.add_child(lbl)


func _sync_default_fusion_partner() -> void:
	var pets: Array = save_data.get("pets", [])
	fusion_partner_index = -1
	for i in range(pets.size()):
		if i != selected_pet_index:
			fusion_partner_index = i
			return


func _on_set_active_pet() -> void:
	var pets: Array = save_data.get("pets", [])
	if pets.is_empty():
		return
	for i in range(pets.size()):
		pets[i]["is_active_battle_pet"] = (i == selected_pet_index)
	_append_log("[color=#98c379]已將 %s 設為 5v5 戰鬥出戰召喚獸。[/color]" % str(pets[selected_pet_index]["name"]))
	save_dirty.emit()
	_refresh_all()


func _on_buy_dew() -> void:
	var player: Dictionary = save_data["player"]
	var price: int = int(config_repo.get_item("item_pet_dew").get("value", 200))
	if int(player.get("gold", 0)) < price:
		_append_log("[color=#e06c75]銀兩不足（需要 %d 銀兩）。[/color]" % price)
		return
	player["gold"] = int(player["gold"]) - price
	var inv: Dictionary = save_data["inventory"]
	inv["item_pet_dew"] = int(inv.get("item_pet_dew", 0)) + 1
	_append_log("花費 %d 銀兩購得 1 瓶金柳露。" % price)
	save_dirty.emit()
	_refresh_all()


func _on_buy_blank_pet() -> void:
	var player: Dictionary = save_data["player"]
	var price: int = int(config_repo.pet_rules.get("blank_pet_price_gold", 500))
	if int(player.get("gold", 0)) < price:
		_append_log("[color=#e06c75]銀兩不足（購買胚子寵需要 %d 銀兩）。[/color]" % price)
		return
	var species_ids: Array = config_repo.get_all_pet_species_ids()
	var pick_id: String = str(species_ids[rng.randi_between(0, species_ids.size() - 1)])
	var lvl: int = int(player.get("level", 30))
	var new_pet: Dictionary = PetCultivationSystem.create_pet_from_species(pick_id, config_repo, rng, "", lvl)
	player["gold"] = int(player["gold"]) - price
	save_data["pets"].append(new_pet)
	_append_log("[color=#61afef]購入新胚子：%s（成長 %.3f，%d 技）。[/color]" % [
		str(new_pet["name"]), float(new_pet["growth"]), new_pet["skills"].size() + new_pet["bound_skills"].size()
	])
	_sync_default_fusion_partner()
	save_dirty.emit()
	_refresh_all()


func _on_buy_selected_book() -> void:
	var icfg: Dictionary = config_repo.get_item(selected_book_item_id)
	var price: int = int(icfg.get("value", 450))
	var player: Dictionary = save_data["player"]
	if int(player.get("gold", 0)) < price:
		_append_log("[color=#e06c75]銀兩不足（需要 %d 銀兩）。[/color]" % price)
		return
	player["gold"] = int(player["gold"]) - price
	var inv: Dictionary = save_data["inventory"]
	inv[selected_book_item_id] = int(inv.get(selected_book_item_id, 0)) + 1
	_append_log("購入 %s x1。" % str(icfg.get("name", selected_book_item_id)))
	save_dirty.emit()
	_refresh_all()


func _on_wash_pet() -> void:
	var pets: Array = save_data.get("pets", [])
	if pets.is_empty():
		return
	var inv: Dictionary = save_data["inventory"]
	var dew_cnt: int = int(inv.get("item_pet_dew", 0))
	if dew_cnt < 1:
		_append_log("[color=#e06c75]金柳露不足，請先購買或透過 5v5 戰鬥掉落取得。[/color]")
		return

	var res: Dictionary = PetCultivationSystem.wash_pet(pets[selected_pet_index], config_repo, rng)
	if not bool(res.get("ok", false)):
		_append_log("[color=#e06c75]%s[/color]" % str(res.get("error", "")))
		return

	if audio_player != null:
		audio_player.play_sfx("pet", "wash")
	inv["item_pet_dew"] = dew_cnt - 1
	pets[selected_pet_index] = res["pet"]
	var flags: Dictionary = save_data["world_flags"]
	flags["total_washes"] = int(flags.get("total_washes", 0)) + 1
	pet_washed.emit()

	var p_new: Dictionary = res["pet"]
	var pity_tag: String = " [color=#f0c975]【觸發 10 抽珍品保底!】[/color]" if bool(res.get("pity_triggered", false)) else (" [color=#98c379]【歐氣珍品!】[/color]" if bool(res.get("is_high_tier", false)) else "")
	_append_log("洗煉 %s 完成%s：攻 %d / 法 %d / 成長 %.3f / 技數 %d" % [
		str(p_new["name"]), pity_tag,
		int(p_new["aptitudes"]["atk"]), int(p_new["aptitudes"]["mag"]),
		float(p_new["growth"]), p_new["skills"].size() + p_new["bound_skills"].size()
	])
	save_dirty.emit()
	_refresh_all()


func _on_apply_book() -> void:
	var pets: Array = save_data.get("pets", [])
	if pets.is_empty():
		return
	var inv: Dictionary = save_data["inventory"]
	var qty: int = int(inv.get(selected_book_item_id, 0))
	if qty < 1:
		_append_log("[color=#e06c75]背包沒有所選獸訣，請先購買或戰鬥掉落。[/color]")
		return

	var res: Dictionary = PetCultivationSystem.apply_skill_book(pets[selected_pet_index], selected_book_item_id, config_repo, rng)
	if not bool(res.get("ok", false)):
		_append_log("[color=#f0c975]%s[/color]" % str(res.get("error", "")))
		return

	if audio_player != null:
		audio_player.play_sfx("ui", "click")
	inv[selected_book_item_id] = qty - 1
	pets[selected_pet_index] = res["pet"]
	var added_name: String = str(config_repo.get_pet_skill_display(str(res["added_skill"]))["name"])
	if str(res["action"]) == "added":
		_append_log("[color=#98c379]【頂書開格成功】學會 %s，未覆蓋任何舊技能！[/color]" % added_name)
	else:
		var old_name: String = str(config_repo.get_pet_skill_display(str(res["overwritten_skill"]))["name"])
		_append_log("【打書覆蓋】學會 [color=#61afef]%s[/color]，覆蓋了舊技 [color=#e06c75]%s[/color]。" % [added_name, old_name])
	save_dirty.emit()
	_refresh_all()


func _on_fuse_pets() -> void:
	var pets: Array = save_data.get("pets", [])
	if pets.size() < 2 or fusion_partner_index < 0 or fusion_partner_index >= pets.size() or fusion_partner_index == selected_pet_index:
		_append_log("[color=#e06c75]請先選擇一隻不同的副寵進行合寵。[/color]")
		return

	var pa: Dictionary = pets[selected_pet_index]
	var pb: Dictionary = pets[fusion_partner_index]
	var res: Dictionary = PetCultivationSystem.fuse_pets(pa, pb, config_repo, rng)
	if not bool(res.get("ok", false)):
		_append_log("[color=#e06c75]%s[/color]" % str(res.get("error", "")))
		return

	if audio_player != null:
		audio_player.play_sfx("pet", "fuse")
	var child: Dictionary = res["child"]
	var hi_idx: int = maxi(selected_pet_index, fusion_partner_index)
	var lo_idx: int = mini(selected_pet_index, fusion_partner_index)
	pets.remove_at(hi_idx)
	pets.remove_at(lo_idx)
	pets.insert(0, child)

	# Ensure at least one pet is marked active for battle
	var has_active: bool = false
	for p in pets:
		if bool(p.get("is_active_battle_pet", false)):
			has_active = true
			break
	if not has_active and not pets.is_empty():
		pets[0]["is_active_battle_pet"] = true

	selected_pet_index = 0
	_sync_default_fusion_partner()

	var flags: Dictionary = save_data["world_flags"]
	flags["total_fusions"] = int(flags.get("total_fusions", 0)) + 1

	var bt: Array = res.get("breakthrough_keys", [])
	var bt_str: String = " [color=#f0c975]資質突破: %s![/color]" % ", ".join(bt) if not bt.is_empty() else ""
	_append_log("[color=#c678dd]【合寵成功】誕生 %s（第 %d 代，總計 %d 技，成長 %.3f）[/color]%s" % [
		str(child["name"]), int(child["generation"]),
		child["bound_skills"].size() + child["skills"].size(),
		float(child["growth"]), bt_str
	])
	save_dirty.emit()
	_refresh_all()


func _append_log(bbcode_line: String) -> void:
	if log_label != null:
		log_label.append_text(bbcode_line + "
")
