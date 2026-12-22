extends RefCounted

# 純邏輯層主線與日常任務狀態機（零場景節點依賴）
# 支援前置任務解鎖、多目標進度追蹤、事件驅動更新、獎勵結算與每日重置

const HeroStatCalculator = preload("res://src/core/hero_stat_calculator.gd")


static func create_default_quest_state(day_key: String = "") -> Dictionary:
	var dk: String = day_key if day_key != "" else _today_utc_key()
	return {
		"active": {},
		"completed": [],
		"daily_completed_today": [],
		"last_daily_reset_day": dk
	}


static func _today_utc_key() -> String:
	var dt: Dictionary = Time.get_date_dict_from_system(true)
	return "%04d-%02d-%02d" % [int(dt.get("year", 2026)), int(dt.get("month", 1)), int(dt.get("day", 1))]


static func ensure_daily_reset(quest_state: Dictionary, day_key: String = "") -> bool:
	var dk: String = day_key if day_key != "" else _today_utc_key()
	if str(quest_state.get("last_daily_reset_day", "")) != dk:
		quest_state["daily_completed_today"] = []
		quest_state["last_daily_reset_day"] = dk
		return true
	return false


static func is_quest_completed(quest_id: String, quest_state: Dictionary, config_repo) -> bool:
	var qcfg: Dictionary = config_repo.get_quest(quest_id)
	if str(qcfg.get("category", "main")) == "daily":
		return quest_state.get("daily_completed_today", []).has(quest_id)
	return quest_state.get("completed", []).has(quest_id)


static func is_quest_available(quest_id: String, quest_state: Dictionary, config_repo) -> bool:
	var qcfg: Dictionary = config_repo.get_quest(quest_id)
	if qcfg.is_empty():
		return false
	var active: Dictionary = quest_state.get("active", {})
	if active.has(quest_id):
		return false
	if is_quest_completed(quest_id, quest_state, config_repo):
		return false
	var prereq: String = str(qcfg.get("prereq_quest_id", ""))
	if prereq != "" and not quest_state.get("completed", []).has(prereq):
		return false
	return true


static func is_quest_ready_to_turn_in(quest_id: String, quest_state: Dictionary, config_repo) -> bool:
	var active: Dictionary = quest_state.get("active", {})
	if not active.has(quest_id):
		return false
	var qcfg: Dictionary = config_repo.get_quest(quest_id)
	if qcfg.is_empty():
		return false
	var progress: Dictionary = active[quest_id]
	for obj in qcfg.get("objectives", []):
		var oid: String = str(obj.get("id", ""))
		var req: int = maxi(1, int(obj.get("required", 1)))
		if int(progress.get(oid, 0)) < req:
			return false
	return true


static func accept_quest(quest_id: String, quest_state: Dictionary, config_repo) -> Dictionary:
	if not is_quest_available(quest_id, quest_state, config_repo):
		return {"ok": false, "error": "任務目前不可接取或已完成: %s" % quest_id}
	var qcfg: Dictionary = config_repo.get_quest(quest_id)
	var progress: Dictionary = {}
	for obj in qcfg.get("objectives", []):
		progress[str(obj.get("id", ""))] = 0
	quest_state["active"][quest_id] = progress
	return {"ok": true, "error": "", "title": str(qcfg.get("title", quest_id))}


static func record_event(event_type: String, target_id: String, quest_state: Dictionary, config_repo, amount: int = 1) -> Array:
	var updates_out: Array = []
	var active: Dictionary = quest_state.get("active", {})
	for qid in active.keys():
		var qcfg: Dictionary = config_repo.get_quest(str(qid))
		if qcfg.is_empty():
			continue
		var prog: Dictionary = active[qid]
		var changed: bool = false
		for obj in qcfg.get("objectives", []):
			var otype: String = str(obj.get("type", ""))
			var otgt: String = str(obj.get("target", ""))
			var oid: String = str(obj.get("id", ""))
			var req: int = maxi(1, int(obj.get("required", 1)))
			if otype == event_type and (otgt == "any" or otgt == target_id):
				var cur: int = int(prog.get(oid, 0))
				if cur < req:
					prog[oid] = mini(req, cur + maxi(1, amount))
					changed = true
		if changed:
			var ready: bool = is_quest_ready_to_turn_in(str(qid), quest_state, config_repo)
			updates_out.append({
				"quest_id": str(qid),
				"title": str(qcfg.get("title", qid)),
				"ready_to_turn_in": ready
			})
	return updates_out


static func turn_in_quest(quest_id: String, save_data: Dictionary, config_repo) -> Dictionary:
	var qstate: Dictionary = save_data.get("quests", {})
	if not is_quest_ready_to_turn_in(quest_id, qstate, config_repo):
		return {"ok": false, "error": "任務尚未達成全部目標，無法交付。"}

	var qcfg: Dictionary = config_repo.get_quest(quest_id)
	var rewards: Dictionary = qcfg.get("rewards", {})
	var exp_gain: int = int(rewards.get("exp", 0))
	var gold_gain: int = int(rewards.get("gold", 0))

	var p: Dictionary = save_data["player"]
	p["exp"] = int(p.get("exp", 0)) + exp_gain
	p["gold"] = int(p.get("gold", 0)) + gold_gain
	var leveled_up: bool = false
	while int(p["exp"]) >= 1000:
		p["exp"] = int(p["exp"]) - 1000
		p["level"] = int(p.get("level", 30)) + 1
		leveled_up = true
	if leveled_up:
		var new_lv: int = int(p["level"])
		var heroes: Array = save_data.get("heroes", [])
		for i in range(heroes.size()):
			heroes[i] = HeroStatCalculator.sync_level(heroes[i], new_lv)

	var inv: Dictionary = save_data["inventory"]
	var granted_items: Array = []
	for rit in rewards.get("items", []):
		var iid: String = str(rit.get("item_id", ""))
		var qty: int = maxi(1, int(rit.get("qty", 1)))
		inv[iid] = int(inv.get(iid, 0)) + qty
		granted_items.append({
			"item_id": iid,
			"name": str(config_repo.get_item(iid).get("name", iid)),
			"qty": qty
		})

	qstate["active"].erase(quest_id)
	if str(qcfg.get("category", "main")) == "daily":
		var daily_done: Array = qstate.get("daily_completed_today", [])
		if not daily_done.has(quest_id):
			daily_done.append(quest_id)
		qstate["daily_completed_today"] = daily_done
	else:
		var main_done: Array = qstate.get("completed", [])
		if not main_done.has(quest_id):
			main_done.append(quest_id)
		qstate["completed"] = main_done

	return {
		"ok": true,
		"error": "",
		"title": str(qcfg.get("title", quest_id)),
		"exp": exp_gain,
		"gold": gold_gain,
		"items": granted_items,
		"leveled_up": leveled_up,
		"new_level": int(p.get("level", 30))
	}


static func get_npc_quests(npc_id: String, quest_state: Dictionary, config_repo) -> Dictionary:
	var turn_in: Array = []
	var available: Array = []
	var in_progress: Array = []

	for qid in config_repo.get_all_quest_ids():
		var q: Dictionary = config_repo.get_quest(str(qid))
		var giver: String = str(q.get("giver_npc_id", ""))
		var turner: String = str(q.get("turn_in_npc_id", ""))
		if turner == npc_id and is_quest_ready_to_turn_in(str(qid), quest_state, config_repo):
			turn_in.append(str(qid))
		elif giver == npc_id and is_quest_available(str(qid), quest_state, config_repo):
			available.append(str(qid))
		elif (giver == npc_id or turner == npc_id) and quest_state.get("active", {}).has(str(qid)):
			in_progress.append(str(qid))

	return {
		"turn_in": turn_in,
		"available": available,
		"in_progress": in_progress
	}


static func get_npc_marker(npc_id: String, quest_state: Dictionary, config_repo) -> String:
	var info: Dictionary = get_npc_quests(npc_id, quest_state, config_repo)
	if not info["turn_in"].is_empty():
		return "[?]"
	if not info["available"].is_empty():
		return "[!]"
	return ""


static func format_quest_objectives_text(quest_id: String, quest_state: Dictionary, config_repo) -> String:
	var q: Dictionary = config_repo.get_quest(quest_id)
	if q.is_empty():
		return ""
	var prog: Dictionary = quest_state.get("active", {}).get(quest_id, {})
	var lines: Array = []
	for obj in q.get("objectives", []):
		var oid: String = str(obj.get("id", ""))
		var req: int = maxi(1, int(obj.get("required", 1)))
		var cur: int = int(prog.get(oid, 0))
		var mark: String = "✓" if cur >= req else "•"
		lines.append("%s %s (%d/%d)" % [mark, str(obj.get("label", oid)), cur, req])
	return "
".join(lines)


static func get_active_tracker_summary(quest_state: Dictionary, config_repo) -> String:
	var active: Dictionary = quest_state.get("active", {})
	if active.is_empty():
		return "無進行中任務（可在長安主城找李將軍接取主線／日常任務）"
	var chunks: Array = []
	for qid in active.keys():
		var q: Dictionary = config_repo.get_quest(str(qid))
		var ready: bool = is_quest_ready_to_turn_in(str(qid), quest_state, config_repo)
		var tag: String = " [可交付!]" if ready else ""
		chunks.append("%s%s" % [str(q.get("title", qid)), tag])
	return "追蹤中：" + " | ".join(chunks)
