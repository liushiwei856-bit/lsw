extends RefCounted

# 純邏輯層大雁塔多層／無盡爬塔挑戰系統（零場景節點依賴）
# 1~10 層命名鎮塔關卡，11+ 層進入無盡模式；每 5 層首領鎮守、15+ 層首領封印免疫；支援首通里程碑與每日掃蕩

const HeroStatCalculator = preload("res://src/core/hero_stat_calculator.gd")


static func create_default_tower_state() -> Dictionary:
	return {
		"highest_floor": 0,
		"claimed_milestones": [],
		"total_clears": 0,
		"daily_sweep_day": ""
	}


static func _today_utc_key() -> String:
	var dt: Dictionary = Time.get_date_dict_from_system(true)
	return "%04d-%02d-%02d" % [int(dt.get("year", 2026)), int(dt.get("month", 1)), int(dt.get("day", 1))]


static func build_floor_encounter(floor_num: int, config_repo) -> Dictionary:
	var f: int = maxi(1, floor_num)
	var tcfg: Dictionary = config_repo.get_tower_config()
	var normal_cap: int = maxi(1, int(tcfg.get("normal_floor_cap", 10)))
	var boss_interval: int = maxi(1, int(tcfg.get("boss_interval", 5)))
	var is_boss: bool = (f % boss_interval == 0)
	var is_endless: bool = (f > normal_cap)

	var hp_s: float = 1.0
	var atk_s: float = 1.0
	var def_s: float = 1.0
	var spd_s: float = 1.0

	if f <= normal_cap:
		hp_s = snappedf(0.75 + float(f - 1) * 0.075 + (0.12 if is_boss else 0.0), 0.001)
		atk_s = snappedf(0.82 + float(f - 1) * 0.045 + (0.06 if is_boss else 0.0), 0.001)
		def_s = snappedf(0.85 + float(f - 1) * 0.035 + (0.05 if is_boss else 0.0), 0.001)
		spd_s = snappedf(0.92 + float(f - 1) * 0.020 + (0.04 if is_boss else 0.0), 0.001)
	else:
		var over: int = f - normal_cap
		hp_s = snappedf(1.545 + float(over) * 0.11 + (0.18 if is_boss else 0.0), 0.001)
		atk_s = snappedf(1.285 + float(over) * 0.055 + (0.08 if is_boss else 0.0), 0.001)
		def_s = snappedf(1.215 + float(over) * 0.040 + (0.06 if is_boss else 0.0), 0.001)
		spd_s = snappedf(1.140 + minf(0.45, float(over) * 0.015) + (0.04 if is_boss else 0.0), 0.001)

	var rosters: Dictionary = tcfg.get("rosters", {})
	var roster_key: String = "normal_a"
	if is_boss:
		roster_key = "boss_endless" if f >= 15 else "boss_mid"
	elif f >= 7:
		roster_key = "normal_c"
	elif f >= 4:
		roster_key = "normal_b"
	var enemy_ids: Array = rosters.get(roster_key, config_repo.get_default_enemy_party_ids()).duplicate()

	var fcycle: Array = tcfg.get("formation_cycle", ["form_heaven", "form_bird", "form_dragon", "form_earth"])
	var enemy_form_id: String = str(fcycle[(f - 1) % maxi(1, fcycle.size())])

	var named: Dictionary = tcfg.get("named_floors", {})
	var floor_title: String = str(named.get(str(f), ""))
	if floor_title == "":
		floor_title = "無盡第 %d 層·%s" % [f, "九幽首領鎮守" if is_boss else "秘境妖陣"]

	var drop_id: String = "drop_wild_patrol"
	if is_boss:
		drop_id = "drop_boss_nightmare" if f >= 15 else ("drop_boss_hard" if f >= 10 else "drop_boss_normal")

	var exp_bonus: int = 280 + f * 55 + (350 if is_boss else 0)
	var gold_bonus: int = 220 + f * 48 + (320 if is_boss else 0)

	return {
		"id": "enc_tower_f%d" % f,
		"name": "大雁塔 %s" % floor_title,
		"floor": f,
		"is_boss_floor": is_boss,
		"is_endless": is_endless,
		"tag": "boss" if is_boss else "tower",
		"difficulty": "nightmare" if f >= 15 else ("hard" if f >= 10 else "normal"),
		"recommended_level": 26 + f * 2,
		"enemy_ids": enemy_ids,
		"formation_id": enemy_form_id,
		"hp_scale": hp_s,
		"atk_scale": atk_s,
		"def_scale": def_s,
		"spd_scale": spd_s,
		"boss_control_immune": (is_boss and f >= 15),
		"boss_control_diminishing": 0.35 if (is_boss and f >= 10) else (0.25 if is_boss else 0.0),
		"drop_table_id": drop_id,
		"tower_exp_bonus": exp_bonus,
		"tower_gold_bonus": gold_bonus
	}


static func record_floor_clear(floor_num: int, save_data: Dictionary, config_repo) -> Dictionary:
	var f: int = maxi(1, floor_num)
	if not save_data.has("tower") or typeof(save_data["tower"]) != TYPE_DICTIONARY:
		save_data["tower"] = create_default_tower_state()

	var tstate: Dictionary = save_data["tower"]
	var prev_high: int = int(tstate.get("highest_floor", 0))
	var is_new_record: bool = f > prev_high
	if is_new_record:
		tstate["highest_floor"] = f
	tstate["total_clears"] = int(tstate.get("total_clears", 0)) + 1

	var fcfg: Dictionary = build_floor_encounter(f, config_repo)
	var bonus_gold: int = int(fcfg["tower_gold_bonus"])
	var bonus_exp: int = int(fcfg["tower_exp_bonus"])
	save_data["player"]["gold"] = int(save_data["player"].get("gold", 0)) + bonus_gold
	save_data["player"]["exp"] = int(save_data["player"].get("exp", 0)) + bonus_exp

	var leveled_up: bool = _apply_level_ups(save_data)
	return {
		"ok": true,
		"floor": f,
		"is_new_record": is_new_record,
		"highest_floor": int(tstate["highest_floor"]),
		"bonus_gold": bonus_gold,
		"bonus_exp": bonus_exp,
		"leveled_up": leveled_up
	}


static func claim_milestone(milestone_floor: int, save_data: Dictionary, config_repo) -> Dictionary:
	var tstate: Dictionary = save_data.get("tower", create_default_tower_state())
	var highest: int = int(tstate.get("highest_floor", 0))
	if highest < milestone_floor:
		return {"ok": false, "error": "需先通關大雁塔第 %d 層方可領取。" % milestone_floor}

	var claimed: Array = tstate.get("claimed_milestones", [])
	if claimed.has(milestone_floor):
		return {"ok": false, "error": "第 %d 層里程碑獎勵已領取過。" % milestone_floor}

	var ms_cfg: Dictionary = {}
	for ms in config_repo.get_tower_config().get("milestones", []):
		if int(ms.get("floor", 0)) == milestone_floor:
			ms_cfg = ms
			break
	if ms_cfg.is_empty():
		return {"ok": false, "error": "找不到第 %d 層里程碑配置。" % milestone_floor}

	var gold_gain: int = int(ms_cfg.get("gold", 0))
	save_data["player"]["gold"] = int(save_data["player"].get("gold", 0)) + gold_gain
	var inv: Dictionary = save_data["inventory"]
	var granted: Array = []
	for it in ms_cfg.get("items", []):
		var iid: String = str(it.get("item_id", ""))
		var qty: int = maxi(1, int(it.get("qty", 1)))
		inv[iid] = int(inv.get(iid, 0)) + qty
		granted.append({"item_id": iid, "name": str(config_repo.get_item(iid).get("name", iid)), "qty": qty})

	claimed.append(milestone_floor)
	tstate["claimed_milestones"] = claimed
	save_data["tower"] = tstate
	return {
		"ok": true,
		"error": "",
		"title": str(ms_cfg.get("title", "")),
		"gold": gold_gain,
		"items": granted
	}


static func can_daily_sweep(save_data: Dictionary, day_key: String = "") -> Dictionary:
	var dk: String = day_key if day_key != "" else _today_utc_key()
	var tstate: Dictionary = save_data.get("tower", create_default_tower_state())
	var highest: int = int(tstate.get("highest_floor", 0))
	if highest <= 0:
		return {"ok": false, "reason": "至少通關第 1 層後解鎖每日掃蕩。"}
	if str(tstate.get("daily_sweep_day", "")) == dk:
		return {"ok": false, "reason": "今日已完成大雁塔掃蕩，請明日再來。"}
	return {"ok": true, "reason": "", "floors": highest}


static func perform_daily_sweep(save_data: Dictionary, config_repo, day_key: String = "") -> Dictionary:
	var dk: String = day_key if day_key != "" else _today_utc_key()
	var chk: Dictionary = can_daily_sweep(save_data, dk)
	if not bool(chk.get("ok", false)):
		return {"ok": false, "error": str(chk.get("reason", "無法掃蕩"))}

	var floors: int = int(chk["floors"])
	var sw: Dictionary = config_repo.get_tower_config().get("sweep_rewards_per_floor", {})
	var exp_gain: int = floors * int(sw.get("exp", 95))
	var gold_gain: int = floors * int(sw.get("gold", 110))
	var iron_gain: int = maxi(1, (floors / 3) * int(sw.get("iron_per_3_floors", 1)))
	var dew_gain: int = maxi(1, (floors / 3) * int(sw.get("dew_per_3_floors", 1)))

	save_data["player"]["exp"] = int(save_data["player"].get("exp", 0)) + exp_gain
	save_data["player"]["gold"] = int(save_data["player"].get("gold", 0)) + gold_gain
	var inv: Dictionary = save_data["inventory"]
	inv["item_craft_iron"] = int(inv.get("item_craft_iron", 0)) + iron_gain
	inv["item_pet_dew"] = int(inv.get("item_pet_dew", 0)) + dew_gain
	save_data["tower"]["daily_sweep_day"] = dk

	var leveled_up: bool = _apply_level_ups(save_data)
	return {
		"ok": true,
		"error": "",
		"floors": floors,
		"exp": exp_gain,
		"gold": gold_gain,
		"iron": iron_gain,
		"dew": dew_gain,
		"leveled_up": leveled_up
	}


static func _apply_level_ups(save_data: Dictionary) -> bool:
	var p: Dictionary = save_data["player"]
	var leveled: bool = false
	while int(p.get("exp", 0)) >= 1000:
		p["exp"] = int(p["exp"]) - 1000
		p["level"] = int(p.get("level", 30)) + 1
		leveled = true
	if leveled:
		var new_lv: int = int(p["level"])
		var heroes: Array = save_data.get("heroes", [])
		for i in range(heroes.size()):
			heroes[i] = HeroStatCalculator.sync_level(heroes[i], new_lv)
	return leveled
