extends RefCounted

# 純邏輯層全圖鑑與稱號成就系統（零場景節點依賴）
# 自動評估存檔進度並彙總所有已解鎖稱號的永久全隊屬性加成


static func evaluate_and_unlock(save_data: Dictionary, config_repo) -> Array:
	if not save_data.has("achievements") or typeof(save_data["achievements"]) != TYPE_ARRAY:
		save_data["achievements"] = []
	var unlocked: Array = save_data["achievements"]
	var newly_unlocked: Array = []

	for ach in config_repo.get_all_achievements():
		var aid: String = str(ach.get("id", ""))
		if aid == "" or unlocked.has(aid):
			continue
		if get_progress_value(ach, save_data) >= int(ach.get("target_value", 1)):
			unlocked.append(aid)
			newly_unlocked.append(ach)

	save_data["achievements"] = unlocked
	return newly_unlocked


static func get_progress_value(ach: Dictionary, save_data: Dictionary) -> int:
	var ctype: String = str(ach.get("condition_type", ""))
	match ctype:
		"tower_floor":
			return int(save_data.get("tower", {}).get("highest_floor", 0))
		"chests_opened":
			return save_data.get("opened_chests", []).size()
		"dungeons_cleared":
			return save_data.get("endgame", {}).get("cleared_dungeons", []).size()
		"stars_cleared":
			return save_data.get("endgame", {}).get("cleared_stars", []).size()
		"cultivation_total":
			var c: Dictionary = save_data.get("cultivation", {})
			var tot: int = 0
			for k in c.keys():
				tot += int(c[k])
			return tot
		_:
			return 0


static func compute_permanent_bonuses(save_data: Dictionary, config_repo) -> Dictionary:
	var out: Dictionary = {
		"max_hp_pct": 0.0,
		"patk_pct": 0.0,
		"matk_pct": 0.0,
		"pdef_pct": 0.0,
		"mdef_pct": 0.0,
		"speed_flat": 0,
		"crit_flat": 0.0
	}
	if config_repo == null:
		return out
	var unlocked: Array = save_data.get("achievements", [])
	for aid in unlocked:
		var ach: Dictionary = config_repo.get_achievement(str(aid))
		var pb: Dictionary = ach.get("perm_bonus", {})
		for k in pb.keys():
			if k == "speed_flat":
				out[k] = int(out[k]) + int(pb[k])
			elif out.has(k):
				out[k] = float(out[k]) + float(pb[k])
	return out


static func apply_achievement_bonuses_to_unit(unit, perm_bonuses: Dictionary) -> void:
	if unit == null or perm_bonuses.is_empty():
		return
	var hp_pct: float = float(perm_bonuses.get("max_hp_pct", 0.0))
	var patk_pct: float = float(perm_bonuses.get("patk_pct", 0.0))
	var matk_pct: float = float(perm_bonuses.get("matk_pct", 0.0))
	var pdef_pct: float = float(perm_bonuses.get("pdef_pct", 0.0))
	var mdef_pct: float = float(perm_bonuses.get("mdef_pct", 0.0))
	var spd_add: int = int(perm_bonuses.get("speed_flat", 0))
	var crit_add: float = float(perm_bonuses.get("crit_flat", 0.0))

	if hp_pct > 0.0:
		unit.max_hp = maxi(1, int(floor(float(unit.max_hp) * (1.0 + hp_pct))))
		unit.hp = unit.max_hp
	if patk_pct > 0.0:
		unit.patk = maxi(1, int(floor(float(unit.patk) * (1.0 + patk_pct))))
	if matk_pct > 0.0:
		unit.matk = maxi(1, int(floor(float(unit.matk) * (1.0 + matk_pct))))
	if pdef_pct > 0.0:
		unit.pdef = maxi(0, int(floor(float(unit.pdef) * (1.0 + pdef_pct))))
	if mdef_pct > 0.0:
		unit.mdef = maxi(0, int(floor(float(unit.mdef) * (1.0 + mdef_pct))))
	unit.speed += spd_add
	unit.crit_rate = clampf(unit.crit_rate + crit_add, 0.0, 0.95)
