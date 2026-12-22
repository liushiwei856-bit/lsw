extends RefCounted

# 純邏輯層 6 部位裝備打造（含 10 抽珍品保底、綠字雙加、藍字特效詞條）、穿脫互斥與分解回收
# 嚴格零引擎場景節點依賴，所有隨機數均由注入之 SeededRng 控制

const STAT_KEYS: Array = ["con", "mag", "str", "end", "agi"]


static func create_starter_equipment(slot_id: String, tier_level: int, config_repo, uid_str: String) -> Dictionary:
	var scfg: Dictionary = config_repo.get_equipment_slot(slot_id)
	var tcfg: Dictionary = config_repo.get_equipment_tier(tier_level)
	if scfg.is_empty() or tcfg.is_empty():
		return {}

	var ranges: Dictionary = tcfg.get("slot_ranges", {}).get(slot_id, {})
	var white_stats: Dictionary = {}
	for k in ranges.keys():
		var arr: Array = ranges[k]
		white_stats[k] = (int(arr[0]) + int(arr[1])) / 2

	return {
		"uid": uid_str,
		"slot": slot_id,
		"tier": tier_level,
		"name": "%s%s (Lv.%d)" % [str(tcfg.get("prefix", "精鍛")), str(scfg.get("name", slot_id)), tier_level],
		"white_stats": white_stats,
		"green_stats": {},
		"blue_affix": "",
		"socketed_gem": {},
		"is_high_tier": false
	}


static func craft_equipment(slot_id: String, tier_level: int, pity_counter: int, config_repo, rng, uid_str: String = "") -> Dictionary:
	var scfg: Dictionary = config_repo.get_equipment_slot(slot_id)
	var tcfg: Dictionary = config_repo.get_equipment_tier(tier_level)
	if scfg.is_empty() or tcfg.is_empty():
		return {"ok": false, "error": "無效的裝備部位或等級段: %s / Lv.%d" % [slot_id, tier_level], "item": {}}

	var rules: Dictionary = config_repo.equipment_rules
	var pity_limit: int = maxi(1, int(rules.get("craft_pity_threshold", 10)))
	var prev_pity: int = maxi(0, pity_counter)
	var trigger_pity: bool = (prev_pity + 1) >= pity_limit
	var hi_q: float = clampf(float(rules.get("high_tier_quantile", 0.75)), 0.5, 0.95)
	var pity_q: float = clampf(float(rules.get("pity_stat_quantile", 0.78)), 0.6, 0.95)

	var primary_key: String = str(scfg.get("primary_stat", ""))
	var ranges: Dictionary = tcfg.get("slot_ranges", {}).get(slot_id, {})
	var white_stats: Dictionary = {}

	for sk in ranges.keys():
		var arr: Array = ranges[sk]
		var lo: int = int(arr[0])
		var hi: int = int(arr[1])
		if trigger_pity and str(sk) == primary_key:
			var p_lo: int = lo + int(floor(float(hi - lo) * pity_q))
			white_stats[sk] = rng.randi_between(p_lo, hi)
		else:
			white_stats[sk] = rng.randi_between(lo, hi)

	# Roll Green 5-attribute bonuses (0, 1, or 2 distinct attributes)
	var green_range: Array = tcfg.get("green_range", [4, 10])
	var g_lo: int = int(green_range[0])
	var g_hi: int = int(green_range[1])
	var g_count: int = 0
	if trigger_pity:
		g_count = 2 if rng.randf_unit() < float(rules.get("pity_dual_green_chance", 0.45)) else 1
	else:
		var r_g: float = rng.randf_unit()
		var dual_p: float = float(rules.get("dual_green_chance", 0.20))
		var single_p: float = float(rules.get("single_green_chance", 0.45))
		if r_g < dual_p:
			g_count = 2
		elif r_g < dual_p + single_p:
			g_count = 1

	var green_stats: Dictionary = {}
	if g_count > 0:
		var pool: Array = STAT_KEYS.duplicate()
		for i in range(pool.size() - 1, 0, -1):
			var j: int = rng.randi_between(0, i)
			var tmp = pool[i]
			pool[i] = pool[j]
			pool[j] = tmp
		for k_idx in range(mini(g_count, pool.size())):
			var gk: String = str(pool[k_idx])
			green_stats[gk] = rng.randi_between(g_lo, g_hi)

	# Roll Blue Special Affix restricted to allowed_slots
	var blue_affix_id: String = ""
	var valid_affixes: Array = _get_affixes_for_slot(slot_id, config_repo)
	if not valid_affixes.is_empty():
		var roll_blue: bool = trigger_pity or (rng.randf_unit() < float(rules.get("blue_affix_chance", 0.22)))
		if roll_blue:
			blue_affix_id = str(valid_affixes[rng.randi_between(0, valid_affixes.size() - 1)])

	# Determine High-Tier (珍品): primary >= high_tier_quantile AND (has blue affix OR dual green)
	var p_arr: Array = ranges.get(primary_key, [10, 20])
	var p_thresh: int = int(p_arr[0]) + int(floor(float(int(p_arr[1]) - int(p_arr[0])) * hi_q))
	var is_high_tier: bool = int(white_stats.get(primary_key, 0)) >= p_thresh and (blue_affix_id != "" or green_stats.size() >= 2)
	var next_pity: int = 0 if is_high_tier else (prev_pity + 1)

	var tag_prefix: String = "【珍品】" if is_high_tier else ""
	var final_uid: String = uid_str if uid_str != "" else "eq_%s_%d_%d" % [slot_id, tier_level, rng.randi_between(100000, 999999)]
	var item: Dictionary = {
		"uid": final_uid,
		"slot": slot_id,
		"tier": tier_level,
		"name": "%s%s%s (Lv.%d)" % [tag_prefix, str(tcfg.get("prefix", "")), str(scfg.get("name", slot_id)), tier_level],
		"white_stats": white_stats,
		"green_stats": green_stats,
		"blue_affix": blue_affix_id,
		"socketed_gem": {},
		"is_high_tier": is_high_tier
	}

	return {
		"ok": true,
		"error": "",
		"item": item,
		"pity_triggered": trigger_pity,
		"is_high_tier": is_high_tier,
		"next_pity_counter": next_pity,
		"pity_threshold": pity_limit
	}


static func find_equip_owner_unit_id(item_uid: String, all_heroes: Array) -> String:
	for h in all_heroes:
		var eq_map: Dictionary = h.get("equipped", {})
		for sl in eq_map.keys():
			if str(eq_map[sl]) == item_uid:
				return str(h.get("unit_id", ""))
	return ""


static func equip_item(hero_index: int, item_uid: String, all_heroes: Array, equipment_bag: Array) -> Dictionary:
	if hero_index < 0 or hero_index >= all_heroes.size():
		return {"ok": false, "error": "無效的角色索引"}

	var target_item: Dictionary = {}
	for it in equipment_bag:
		if str(it.get("uid", "")) == item_uid:
			target_item = it
			break
	if target_item.is_empty():
		return {"ok": false, "error": "背包中找不到該裝備: %s" % item_uid}

	var hero: Dictionary = all_heroes[hero_index]
	var req_lv: int = int(target_item.get("tier", 30))
	if int(hero.get("level", 1)) < req_lv:
		return {"ok": false, "error": "角色等級不足（需要 Lv.%d，目前 Lv.%d）。" % [req_lv, int(hero.get("level", 1))]}

	var slot_id: String = str(target_item.get("slot", ""))
	if slot_id == "":
		return {"ok": false, "error": "裝備部位資料異常"}

	# Enforce exclusive ownership: unequip from any other hero currently wearing this uid
	for h in all_heroes:
		var eq_map: Dictionary = h.get("equipped", {})
		if str(eq_map.get(slot_id, "")) == item_uid:
			eq_map[slot_id] = ""

	hero["equipped"][slot_id] = item_uid
	return {"ok": true, "error": "", "slot": slot_id, "item_name": str(target_item.get("name", item_uid))}


static func unequip_slot(hero_state: Dictionary, slot_id: String) -> Dictionary:
	var eq_map: Dictionary = hero_state.get("equipped", {})
	if str(eq_map.get(slot_id, "")) == "":
		return {"ok": false, "error": "該部位目前未穿戴裝備。"}
	eq_map[slot_id] = ""
	return {"ok": true, "error": ""}


static func dismantle_item(item_uid: String, all_heroes: Array, equipment_bag: Array, config_repo) -> Dictionary:
	var owner: String = find_equip_owner_unit_id(item_uid, all_heroes)
	if owner != "":
		return {"ok": false, "error": "該裝備正由角色穿戴中，請先卸下再分解。", "refund_gold": 0}

	for i in range(equipment_bag.size()):
		if str(equipment_bag[i].get("uid", "")) == item_uid:
			var it: Dictionary = equipment_bag[i]
			var sock: Dictionary = it.get("socketed_gem", {})
			if not sock.is_empty() and str(sock.get("gem_id", "")) != "":
				return {"ok": false, "error": "該裝備仍鑲嵌著寶石，請先至「寶石／修煉」卸下寶石再分解。", "refund_gold": 0}
			var tier_lv: int = int(it.get("tier", 30))
			var tcfg: Dictionary = config_repo.get_equipment_tier(tier_lv)
			var ratio: float = float(config_repo.equipment_rules.get("dismantle_refund_ratio", 0.40))
			var refund: int = maxi(50, int(floor(float(tcfg.get("gold_cost", 300)) * ratio)))
			equipment_bag.remove_at(i)
			return {"ok": true, "error": "", "refund_gold": refund, "item_name": str(it.get("name", item_uid))}

	return {"ok": false, "error": "背包中找不到該裝備。", "refund_gold": 0}


static func _get_affixes_for_slot(slot_id: String, config_repo) -> Array:
	var res: Array = []
	var keys: Array = config_repo.blue_affixes.keys()
	keys.sort()
	for afid in keys:
		var af: Dictionary = config_repo.blue_affixes[afid]
		if af.get("allowed_slots", []).has(slot_id):
			res.append(str(afid))
	return res
