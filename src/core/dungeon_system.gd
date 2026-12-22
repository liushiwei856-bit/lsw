extends RefCounted

# 純邏輯層多波次連戰劇情副本 & 十二地煞星挑戰引擎（零場景節點依賴）
# 支援戰間保留隊伍血量／法力／憤怒（不自動回滿），以及星君首通獎勵與防重複領取


static func create_default_endgame_state() -> Dictionary:
	return {
		"cleared_dungeons": [],
		"cleared_stars": []
	}


static func build_dungeon_wave_encounter(dungeon_id: String, wave_index: int, config_repo) -> Dictionary:
	var dcfg: Dictionary = config_repo.get_story_dungeon(dungeon_id)
	if dcfg.is_empty():
		return {}
	var waves: Array = dcfg.get("waves", [])
	if wave_index < 0 or wave_index >= waves.size():
		return {}
	var w: Dictionary = waves[wave_index]
	return {
		"id": "%s_w%d" % [dungeon_id, wave_index + 1],
		"name": "%s · %s" % [str(dcfg["name"]), str(w["name"])],
		"tag": "dungeon",
		"difficulty": "hard" if wave_index >= 1 else "normal",
		"recommended_level": int(dcfg.get("recommended_level", 35)),
		"enemy_ids": w.get("enemy_ids", []).duplicate(),
		"formation_id": str(w.get("formation_id", "form_none")),
		"hp_scale": float(w.get("hp_scale", 1.0)),
		"atk_scale": float(w.get("atk_scale", 1.0)),
		"def_scale": float(w.get("def_scale", 1.0)),
		"spd_scale": float(w.get("spd_scale", 1.0)),
		"boss_control_immune": bool(w.get("boss_control_immune", false)),
		"boss_control_diminishing": float(w.get("boss_control_diminishing", 0.0)),
		"drop_table_id": "drop_boss_hard" if wave_index == waves.size() - 1 else "drop_wild_patrol",
		"dungeon_id": dungeon_id,
		"wave_index": wave_index,
		"total_waves": waves.size()
	}


static func capture_player_carryover(battle_engine) -> Dictionary:
	var state: Dictionary = {}
	for u in battle_engine.units:
		if u.team == "player":
			state[u.template_id] = {
				"hp": maxi(1, u.hp) if u.is_alive() else 1,
				"mp": maxi(0, u.mp),
				"sp": clampi(u.sp, 0, u.max_sp)
			}
	return state


static func apply_player_carryover(battle_engine, carryover: Dictionary) -> void:
	if carryover.is_empty():
		return
	for u in battle_engine.units:
		if u.team == "player" and carryover.has(u.template_id):
			var c: Dictionary = carryover[u.template_id]
			u.hp = clampi(int(c.get("hp", u.max_hp)), 1, u.max_hp)
			u.mp = clampi(int(c.get("mp", u.max_mp)), 0, u.max_mp)
			u.sp = clampi(int(c.get("sp", u.sp)), 0, u.max_sp)


static func record_dungeon_clear(dungeon_id: String, save_data: Dictionary, config_repo) -> Dictionary:
	var dcfg: Dictionary = config_repo.get_story_dungeon(dungeon_id)
	if dcfg.is_empty():
		return {"ok": false, "error": "未知副本: %s" % dungeon_id}
	if not save_data.has("endgame") or typeof(save_data["endgame"]) != TYPE_DICTIONARY:
		save_data["endgame"] = create_default_endgame_state()
	var cleared: Array = save_data["endgame"].get("cleared_dungeons", [])
	var is_first: bool = not cleared.has(dungeon_id)
	if is_first:
		cleared.append(dungeon_id)
		save_data["endgame"]["cleared_dungeons"] = cleared

	var rw: Dictionary = dcfg.get("clear_rewards", {})
	var gold_gain: int = int(rw.get("gold", 0))
	var exp_gain: int = int(rw.get("exp", 0))
	save_data["player"]["gold"] = int(save_data["player"].get("gold", 0)) + gold_gain
	save_data["player"]["exp"] = int(save_data["player"].get("exp", 0)) + exp_gain
	var inv: Dictionary = save_data.get("inventory", {})
	for iid in rw.get("items", {}).keys():
		inv[str(iid)] = int(inv.get(str(iid), 0)) + int(rw["items"][iid])
	save_data["inventory"] = inv
	return {"ok": true, "is_first": is_first, "gold": gold_gain, "exp": exp_gain, "name": str(dcfg["name"])}


static func build_earthly_star_encounter(star_id: String, config_repo) -> Dictionary:
	var scfg: Dictionary = config_repo.get_earthly_star(star_id)
	if scfg.is_empty():
		return {}
	var tier: int = int(scfg.get("tier", 1))
	var roster: Array = ["boss_nether_lord", "boss_crimson_guard", "boss_spirit_weaver", "enemy_fox_mage", "enemy_guard"]
	if tier >= 7:
		roster = ["boss_nether_lord", "boss_crimson_guard", "boss_crimson_guard", "boss_spirit_weaver", "enemy_fox_mage"]
	return {
		"id": "enc_%s" % star_id,
		"name": "十二地煞 · %s" % str(scfg["name"]),
		"tag": "earthly_star",
		"difficulty": "nightmare" if tier >= 7 else "hard",
		"recommended_level": int(scfg.get("recommended_level", 35)),
		"enemy_ids": roster,
		"formation_id": str(scfg.get("formation_id", "form_heaven")),
		"hp_scale": float(scfg.get("hp_scale", 1.1)),
		"atk_scale": float(scfg.get("atk_scale", 1.05)),
		"def_scale": float(scfg.get("def_scale", 1.02)),
		"spd_scale": float(scfg.get("spd_scale", 1.02)),
		"boss_control_immune": bool(scfg.get("immune", false)),
		"boss_control_diminishing": 0.40 if tier >= 6 else 0.25,
		"drop_table_id": "drop_boss_nightmare" if tier >= 7 else "drop_boss_hard",
		"star_id": star_id
	}


static func record_star_clear(star_id: String, save_data: Dictionary, config_repo) -> Dictionary:
	var scfg: Dictionary = config_repo.get_earthly_star(star_id)
	if scfg.is_empty():
		return {"ok": false, "error": "未知地煞星: %s" % star_id}
	if not save_data.has("endgame") or typeof(save_data["endgame"]) != TYPE_DICTIONARY:
		save_data["endgame"] = create_default_endgame_state()
	var cleared: Array = save_data["endgame"].get("cleared_stars", [])
	var is_first: bool = not cleared.has(star_id)
	var gold_gain: int = 0
	if is_first:
		cleared.append(star_id)
		save_data["endgame"]["cleared_stars"] = cleared
		gold_gain = int(scfg.get("first_clear_gold", 1000))
		save_data["player"]["gold"] = int(save_data["player"].get("gold", 0)) + gold_gain
		var iid: String = str(scfg.get("reward_item", ""))
		var qty: int = maxi(1, int(scfg.get("reward_qty", 1)))
		if iid != "":
			save_data["inventory"][iid] = int(save_data["inventory"].get(iid, 0)) + qty
	return {"ok": true, "is_first": is_first, "gold": gold_gain, "name": str(scfg["name"])}
