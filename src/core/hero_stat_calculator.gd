extends RefCounted

# 純邏輯層主角 5 屬性自由加點（體魔力耐敏）與裝備綜合面板結算
# 嚴格零引擎場景節點依賴，全專案統一 floor 取整與上下限保護

const BattleModels = preload("res://src/core/battle_models.gd")
const GemSystem = preload("res://src/core/gem_system.gd")
const STAT_KEYS: Array = ["con", "mag", "str", "end", "agi"]
const STAT_LABELS: Dictionary = {
	"con": "體質",
	"mag": "魔力",
	"str": "力量",
	"end": "耐力",
	"agi": "敏捷"
}


static func create_default_hero_state(unit_id: String, level: int, config_repo, apply_recommended: bool = true) -> Dictionary:
	var lv: int = maxi(1, level)
	var hero: Dictionary = {
		"unit_id": unit_id,
		"level": lv,
		"allocated": {"con": 0, "mag": 0, "str": 0, "end": 0, "agi": 0},
		"equipped": {
			"weapon": "",
			"helmet": "",
			"armor": "",
			"necklace": "",
			"belt": "",
			"boots": ""
		}
	}
	if apply_recommended and config_repo != null:
		var res: Dictionary = apply_recommended_allocation(hero, config_repo)
		if bool(res.get("ok", false)):
			return res["hero"]
	return hero


static func get_total_potential_points(level: int, config_repo = null) -> int:
	var ppl: int = 5
	if config_repo != null:
		ppl = maxi(1, int(config_repo.class_rules.get("points_per_level", 5)))
	return maxi(1, level) * ppl


static func get_spent_points(hero_state: Dictionary) -> int:
	var alloc: Dictionary = hero_state.get("allocated", {})
	var spent: int = 0
	for k in STAT_KEYS:
		spent += maxi(0, int(alloc.get(str(k), 0)))
	return spent


static func get_unspent_points(hero_state: Dictionary, config_repo = null) -> int:
	var lv: int = maxi(1, int(hero_state.get("level", 1)))
	var total: int = get_total_potential_points(lv, config_repo)
	return maxi(0, total - get_spent_points(hero_state))


static func allocate_stat(hero_state: Dictionary, stat_key: String, amount: int, config_repo = null) -> Dictionary:
	if not STAT_KEYS.has(stat_key):
		return {"ok": false, "error": "無效屬性欄位: %s" % stat_key, "hero": hero_state}
	if amount <= 0:
		return {"ok": false, "error": "加點數量必須大於 0", "hero": hero_state}
	var unspent: int = get_unspent_points(hero_state, config_repo)
	if unspent <= 0:
		return {"ok": false, "error": "目前沒有剩餘自由潛能點。", "hero": hero_state}

	var add_qty: int = mini(amount, unspent)
	var updated: Dictionary = hero_state.duplicate(true)
	var alloc: Dictionary = updated.get("allocated", {"con": 0, "mag": 0, "str": 0, "end": 0, "agi": 0})
	alloc[stat_key] = maxi(0, int(alloc.get(stat_key, 0))) + add_qty
	updated["allocated"] = alloc
	return {
		"ok": true,
		"error": "",
		"added": add_qty,
		"unspent_after": get_unspent_points(updated, config_repo),
		"hero": updated
	}


static func apply_recommended_allocation(hero_state: Dictionary, config_repo) -> Dictionary:
	var unspent: int = get_unspent_points(hero_state, config_repo)
	if unspent <= 0:
		return {"ok": false, "error": "目前沒有可分配的自由潛能點。", "hero": hero_state}
	var uid: String = str(hero_state.get("unit_id", ""))
	var ccfg: Dictionary = config_repo.get_hero_class(uid)
	if ccfg.is_empty():
		return {"ok": false, "error": "找不到門派配置: %s" % uid, "hero": hero_state}

	var rec: Dictionary = ccfg.get("recommended", {"con": 1, "mag": 1, "str": 1, "end": 1, "agi": 1})
	var weight_sum: int = 0
	for k in STAT_KEYS:
		weight_sum += maxi(0, int(rec.get(str(k), 0)))
	if weight_sum <= 0:
		weight_sum = 5

	var updated: Dictionary = hero_state.duplicate(true)
	var alloc: Dictionary = updated.get("allocated", {"con": 0, "mag": 0, "str": 0, "end": 0, "agi": 0})
	var remaining: int = unspent
	var full_cycles: int = remaining / weight_sum
	var leftover: int = remaining % weight_sum

	for k in STAT_KEYS:
		var w: int = maxi(0, int(rec.get(str(k), 0)))
		alloc[str(k)] = maxi(0, int(alloc.get(str(k), 0))) + w * full_cycles

	# Distribute remainder in descending recommended priority order
	var priority: Array = STAT_KEYS.duplicate()
	priority.sort_custom(func(a, b): return int(rec.get(str(a), 0)) > int(rec.get(str(b), 0)))
	var p_idx: int = 0
	while leftover > 0 and p_idx < priority.size():
		var pk: String = str(priority[p_idx])
		if int(rec.get(pk, 0)) > 0:
			var give: int = mini(leftover, int(rec.get(pk, 0)))
			alloc[pk] = int(alloc[pk]) + give
			leftover -= give
		p_idx += 1

	updated["allocated"] = alloc
	return {
		"ok": true,
		"error": "",
		"allocated_points": unspent,
		"hero": updated
	}


static func reset_allocation(hero_state: Dictionary, config_repo = null) -> Dictionary:
	var spent: int = get_spent_points(hero_state)
	if spent <= 0:
		return {"ok": false, "error": "該角色尚未分配任何潛能點，無需洗點（不消耗洗點丹）。", "hero": hero_state}
	var updated: Dictionary = hero_state.duplicate(true)
	updated["allocated"] = {"con": 0, "mag": 0, "str": 0, "end": 0, "agi": 0}
	return {
		"ok": true,
		"error": "",
		"refunded_points": spent,
		"unspent_after": get_unspent_points(updated, config_repo),
		"hero": updated
	}


static func sync_level(hero_state: Dictionary, new_level: int) -> Dictionary:
	var updated: Dictionary = hero_state.duplicate(true)
	updated["level"] = maxi(int(updated.get("level", 1)), maxi(1, new_level))
	return updated


static func collect_equipment_bonuses(hero_state: Dictionary, equipment_bag: Array, config_repo) -> Dictionary:
	var bonus: Dictionary = {
		"con": 0, "mag": 0, "str": 0, "end": 0, "agi": 0,
		"max_hp": 0, "max_mp": 0, "patk": 0, "pdef": 0, "matk": 0, "mdef": 0, "speed": 0,
		"hp_pct": 0.0, "patk_pct": 0.0, "matk_pct": 0.0,
		"crit_flat": 0.0, "seal_hit": 0, "seal_resist": 0,
		"rage_cost_mult": 1.0, "stunts": []
	}

	var bag_map: Dictionary = {}
	for item in equipment_bag:
		if typeof(item) == TYPE_DICTIONARY and item.has("uid"):
			bag_map[str(item["uid"])] = item

	var equipped: Dictionary = hero_state.get("equipped", {})
	for slot_id in equipped.keys():
		var uid: String = str(equipped[slot_id])
		if uid == "" or not bag_map.has(uid):
			continue
		var eq: Dictionary = bag_map[uid]
		# 1. White stats
		var ws: Dictionary = eq.get("white_stats", {})
		for k in ws.keys():
			if bonus.has(k):
				bonus[k] = int(bonus[k]) + int(ws[k])
		# 2. Green 5-attribute bonuses
		var gs: Dictionary = eq.get("green_stats", {})
		for gk in gs.keys():
			if bonus.has(gk):
				bonus[gk] = int(bonus[gk]) + int(gs[gk])
		# 3. Blue special affix
		var affix_id: String = str(eq.get("blue_affix", ""))
		if affix_id != "" and config_repo != null:
			var af: Dictionary = config_repo.get_blue_affix(affix_id)
			var sb: Dictionary = af.get("stat_bonus", {})
			for bk in sb.keys():
				if bk in ["hp_pct", "patk_pct", "matk_pct", "crit_flat"]:
					bonus[bk] = float(bonus[bk]) + float(sb[bk])
				elif bonus.has(bk):
					bonus[bk] = int(bonus[bk]) + int(sb[bk])
			var rcm: float = float(af.get("rage_cost_mult", 1.0))
			if rcm < float(bonus["rage_cost_mult"]):
				bonus["rage_cost_mult"] = rcm
			var gst: String = str(af.get("grant_stunt", ""))
			if gst != "" and not bonus["stunts"].has(gst):
				bonus["stunts"].append(gst)
		# 4. Socketed Gem Bonuses
		var gem_b: Dictionary = GemSystem.get_item_gem_bonuses(eq, config_repo)
		for gbk in gem_b.keys():
			if bonus.has(gbk):
				bonus[gbk] = int(bonus[gbk]) + int(gem_b[gbk])

	return bonus


static func compute_hero_stats(hero_state: Dictionary, equipment_bag: Array, config_repo) -> Dictionary:
	var uid: String = str(hero_state.get("unit_id", "hero_blade"))
	var lv: int = maxi(1, int(hero_state.get("level", 30)))
	var ccfg: Dictionary = config_repo.get_hero_class(uid)
	if ccfg.is_empty():
		var fallback_u: Dictionary = config_repo.get_unit(uid)
		return {
			"level": lv,
			"max_hp": int(fallback_u.get("max_hp", 800)),
			"max_mp": int(fallback_u.get("max_mp", 300)),
			"patk": int(fallback_u.get("patk", 150)),
			"pdef": int(fallback_u.get("pdef", 100)),
			"matk": int(fallback_u.get("matk", 150)),
			"mdef": int(fallback_u.get("mdef", 100)),
			"speed": int(fallback_u.get("speed", 120)),
			"crit_rate": float(fallback_u.get("crit_rate", 0.1)),
			"seal_hit": int(fallback_u.get("seal_hit", 10)),
			"seal_resist": int(fallback_u.get("seal_resist", 10)),
			"total_attrs": {"con": 10 + lv, "mag": 10 + lv, "str": 10 + lv, "end": 10 + lv, "agi": 10 + lv}
		}

	var base_offset: int = int(config_repo.class_rules.get("base_stat_offset", 10))
	var alloc: Dictionary = hero_state.get("allocated", {})
	var eq: Dictionary = collect_equipment_bonuses(hero_state, equipment_bag, config_repo)

	var totals: Dictionary = {}
	for k in STAT_KEYS:
		var ks: String = str(k)
		totals[ks] = base_offset + lv + maxi(0, int(alloc.get(ks, 0))) + int(eq.get(ks, 0))

	var b: Dictionary = ccfg.get("base", {})
	var pl: Dictionary = ccfg.get("per_level", {})
	var co: Dictionary = ccfg.get("coeff", {})

	var con_v: float = float(totals["con"])
	var mag_v: float = float(totals["mag"])
	var str_v: float = float(totals["str"])
	var end_v: float = float(totals["end"])
	var agi_v: float = float(totals["agi"])

	var raw_hp: float = float(b.get("hp", 200)) + float(lv) * float(pl.get("hp", 10.0)) + con_v * float(co["con"].get("hp", 6.0)) + float(eq["max_hp"])
	var raw_mp: float = float(b.get("mp", 80)) + float(lv) * float(pl.get("mp", 3.0)) + mag_v * float(co["mag"].get("mp", 3.0)) + float(eq["max_mp"])
	var raw_patk: float = float(b.get("patk", 30)) + float(lv) * float(pl.get("patk", 1.0)) + str_v * float(co["str"].get("patk", 0.8)) + float(eq["patk"])
	var raw_pdef: float = float(b.get("pdef", 20)) + float(lv) * float(pl.get("pdef", 0.6)) + end_v * float(co["end"].get("pdef", 1.4)) + float(eq["pdef"])
	var raw_matk: float = float(b.get("matk", 30)) + float(lv) * float(pl.get("matk", 1.0)) + mag_v * float(co["mag"].get("matk", 0.8)) + float(eq["matk"])
	var raw_mdef: float = (
		float(b.get("mdef", 20)) + float(lv) * float(pl.get("mdef", 0.6))
		+ con_v * float(co["con"].get("mdef", 0.25))
		+ mag_v * float(co["mag"].get("mdef", 0.70))
		+ str_v * float(co["str"].get("mdef", 0.15))
		+ end_v * float(co["end"].get("mdef", 0.18))
		+ float(eq["mdef"])
	)
	var raw_spd: float = (
		float(b.get("speed", 20)) + float(lv) * float(pl.get("speed", 0.4))
		+ con_v * float(co["con"].get("speed", 0.10))
		+ str_v * float(co["str"].get("speed", 0.10))
		+ end_v * float(co["end"].get("speed", 0.10))
		+ agi_v * float(co["agi"].get("speed", 0.78))
		+ float(eq["speed"])
	)

	raw_hp *= (1.0 + float(eq["hp_pct"]))
	raw_patk *= (1.0 + float(eq["patk_pct"]))
	raw_matk *= (1.0 + float(eq["matk_pct"]))

	return {
		"level": lv,
		"max_hp": maxi(1, int(floor(raw_hp))),
		"max_mp": maxi(0, int(floor(raw_mp))),
		"patk": maxi(1, int(floor(raw_patk))),
		"pdef": maxi(0, int(floor(raw_pdef))),
		"matk": maxi(1, int(floor(raw_matk))),
		"mdef": maxi(0, int(floor(raw_mdef))),
		"speed": maxi(1, int(floor(raw_spd))),
		"crit_rate": clampf(float(b.get("crit_rate", 0.10)) + float(eq["crit_flat"]), 0.0, 0.95),
		"seal_hit": int(b.get("seal_hit", 10)) + int(eq["seal_hit"]),
		"seal_resist": int(b.get("seal_resist", 12)) + int(eq["seal_resist"]),
		"rage_cost_mult": float(eq.get("rage_cost_mult", 1.0)),
		"stunts": eq.get("stunts", []).duplicate(),
		"total_attrs": totals
	}


static func preview_equip_delta(hero_state: Dictionary, candidate_equip: Dictionary, equipment_bag: Array, config_repo) -> Dictionary:
	var before: Dictionary = compute_hero_stats(hero_state, equipment_bag, config_repo)
	var sim_hero: Dictionary = hero_state.duplicate(true)
	var slot_id: String = str(candidate_equip.get("slot", ""))
	if slot_id != "":
		sim_hero["equipped"][slot_id] = str(candidate_equip.get("uid", ""))

	var sim_bag: Array = equipment_bag.duplicate(true)
	var found: bool = false
	for it in sim_bag:
		if str(it.get("uid", "")) == str(candidate_equip.get("uid", "")):
			found = true
			break
	if not found:
		sim_bag.append(candidate_equip.duplicate(true))

	var after: Dictionary = compute_hero_stats(sim_hero, sim_bag, config_repo)
	var delta: Dictionary = {}
	for k in ["max_hp", "max_mp", "patk", "pdef", "matk", "mdef", "speed", "seal_hit", "seal_resist"]:
		delta[k] = int(after[k]) - int(before[k])
	delta["crit_rate"] = snappedf(float(after["crit_rate"]) - float(before["crit_rate"]), 0.001)
	return {
		"before": before,
		"after": after,
		"delta": delta
	}


static func to_unit_state(hero_state: Dictionary, equipment_bag: Array, config_repo, team_name: String = "player", slot: int = 0):
	var uid: String = str(hero_state.get("unit_id", "hero_blade"))
	var base_unit: Dictionary = config_repo.get_unit(uid)
	var stats: Dictionary = compute_hero_stats(hero_state, equipment_bag, config_repo)

	var template_like: Dictionary = {
		"id": uid,
		"name": str(base_unit.get("name", uid)),
		"role": str(base_unit.get("role", "fighter")),
		"level": int(stats["level"]),
		"max_hp": int(stats["max_hp"]),
		"max_mp": int(stats["max_mp"]),
		"patk": int(stats["patk"]),
		"pdef": int(stats["pdef"]),
		"matk": int(stats["matk"]),
		"mdef": int(stats["mdef"]),
		"speed": int(stats["speed"]),
		"crit_rate": float(stats["crit_rate"]),
		"seal_hit": int(stats["seal_hit"]),
		"seal_resist": int(stats["seal_resist"]),
		"color_hex": str(base_unit.get("color_hex", "#cccccc")),
		"skills": base_unit.get("skills", ["sk_basic_attack", "sk_defend"]).duplicate()
	}
	var u = BattleModels.UnitState.from_template(template_like, team_name, slot, 0)
	u.rage_cost_mult = float(stats.get("rage_cost_mult", 1.0))
	u.stunts = stats.get("stunts", []).duplicate()
	for st_id in u.stunts:
		if not u.skills.has(str(st_id)):
			u.skills.append(str(st_id))
	return u
