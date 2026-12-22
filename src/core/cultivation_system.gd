extends RefCounted

# 純邏輯層門派人物修煉系統（攻法／物防／法防／抗封修煉，上限 10 級）
# 作為中後期銀兩穩定消耗口，直接透過獨立乘區與抗封數值套用於 5v5 實戰


static func create_default_cultivation_state() -> Dictionary:
	return {
		"atk_cult": 0,
		"def_cult": 0,
		"mdef_cult": 0,
		"seal_cult": 0
	}


static func get_upgrade_cost(current_level: int, config_repo) -> int:
	var rules: Dictionary = config_repo.cultivation_rules
	var base_cost: int = int(rules.get("base_gold_cost", 400))
	var step_cost: int = int(rules.get("gold_cost_step", 350))
	return maxi(100, base_cost + maxi(0, current_level) * step_cost)


static func upgrade_cultivation(track_id: String, save_data: Dictionary, config_repo) -> Dictionary:
	var tcfg: Dictionary = config_repo.get_cultivation_track(track_id)
	if tcfg.is_empty():
		return {"ok": false, "error": "未知修煉項目: %s" % track_id}

	if not save_data.has("cultivation") or typeof(save_data["cultivation"]) != TYPE_DICTIONARY:
		save_data["cultivation"] = create_default_cultivation_state()

	var cstate: Dictionary = save_data["cultivation"]
	var cur_lv: int = maxi(0, int(cstate.get(track_id, 0)))
	var max_lv: int = maxi(1, int(config_repo.cultivation_rules.get("max_level", 10)))
	if cur_lv >= max_lv:
		return {"ok": false, "error": "%s 已修煉至滿級（Lv.%d）。" % [str(tcfg["name"]), max_lv]}

	var cost: int = get_upgrade_cost(cur_lv, config_repo)
	var gold: int = int(save_data["player"].get("gold", 0))
	if gold < cost:
		return {"ok": false, "error": "銀兩不足（升級需要 %d 銀兩）。" % cost}

	save_data["player"]["gold"] = gold - cost
	cstate[track_id] = cur_lv + 1
	return {
		"ok": true,
		"error": "",
		"track_id": track_id,
		"track_name": str(tcfg["name"]),
		"new_level": cur_lv + 1,
		"cost": cost
	}


static func compute_cultivation_modifiers(cult_state: Dictionary, config_repo) -> Dictionary:
	if cult_state.is_empty() or config_repo == null:
		return {
			"dmg_mult": 1.0,
			"phys_taken_mult": 1.0,
			"magic_taken_mult": 1.0,
			"seal_hit_bonus": 0,
			"seal_resist_bonus": 0
		}

	var max_lv: int = maxi(1, int(config_repo.cultivation_rules.get("max_level", 10)))
	var atk_lv: int = clampi(int(cult_state.get("atk_cult", 0)), 0, max_lv)
	var def_lv: int = clampi(int(cult_state.get("def_cult", 0)), 0, max_lv)
	var mdef_lv: int = clampi(int(cult_state.get("mdef_cult", 0)), 0, max_lv)
	var seal_lv: int = clampi(int(cult_state.get("seal_cult", 0)), 0, max_lv)

	var atk_v: float = float(config_repo.get_cultivation_track("atk_cult").get("value_per_level", 0.02))
	var def_v: float = float(config_repo.get_cultivation_track("def_cult").get("value_per_level", -0.02))
	var mdef_v: float = float(config_repo.get_cultivation_track("mdef_cult").get("value_per_level", -0.02))
	var sh_v: float = float(config_repo.get_cultivation_track("seal_cult").get("seal_hit_per_level", 1.5))
	var sr_v: float = float(config_repo.get_cultivation_track("seal_cult").get("seal_resist_per_level", 2.0))

	return {
		"dmg_mult": clampf(1.0 + float(atk_lv) * atk_v, 0.5, 2.0),
		"phys_taken_mult": clampf(1.0 + float(def_lv) * def_v, 0.4, 1.5),
		"magic_taken_mult": clampf(1.0 + float(mdef_lv) * mdef_v, 0.4, 1.5),
		"seal_hit_bonus": int(floor(float(seal_lv) * sh_v)),
		"seal_resist_bonus": int(floor(float(seal_lv) * sr_v))
	}


static func apply_cultivation_to_unit(unit, cult_state: Dictionary, config_repo) -> void:
	if unit == null or cult_state.is_empty():
		return
	var mods: Dictionary = compute_cultivation_modifiers(cult_state, config_repo)
	unit.cult_dmg_mult = float(mods["dmg_mult"])
	unit.cult_phys_taken_mult = float(mods["phys_taken_mult"])
	unit.cult_magic_taken_mult = float(mods["magic_taken_mult"])
	unit.seal_hit += int(mods["seal_hit_bonus"])
	unit.seal_resist += int(mods["seal_resist_bonus"])
