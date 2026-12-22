extends RefCounted

# 純邏輯層 6 選 4 自由編隊系統（零場景節點依賴）
# 支援劍俠客、龍太子、逍遙生、玄彩娥、狂獅戰將、幽冥判官自由上下陣與隊長換位

const MAX_ACTIVE_HEROES := 4
const ALL_HERO_IDS: Array = [
	"hero_blade",
	"hero_mage",
	"hero_sealer",
	"hero_healer",
	"hero_lion",
	"hero_judge"
]


static func get_active_party(save_data: Dictionary) -> Array:
	var raw: Array = save_data.get("party", [])
	var valid: Array = []
	var owned_map: Dictionary = {}
	for h in save_data.get("heroes", []):
		if typeof(h) == TYPE_DICTIONARY and h.has("unit_id"):
			owned_map[str(h["unit_id"])] = true
	for pid in raw:
		var uid: String = str(pid)
		if owned_map.has(uid) and not valid.has(uid) and valid.size() < MAX_ACTIVE_HEROES:
			valid.append(uid)
	if valid.is_empty():
		for uid in ALL_HERO_IDS:
			if owned_map.has(uid) and valid.size() < MAX_ACTIVE_HEROES:
				valid.append(uid)
	return valid


static func is_in_party(unit_id: String, save_data: Dictionary) -> bool:
	return get_active_party(save_data).has(unit_id)


static func get_party_slot_index(unit_id: String, save_data: Dictionary) -> int:
	return get_active_party(save_data).find(unit_id)


static func toggle_member(unit_id: String, save_data: Dictionary) -> Dictionary:
	var party: Array = get_active_party(save_data)
	var idx: int = party.find(unit_id)
	if idx >= 0:
		if party.size() <= 1:
			return {"ok": false, "error": "出戰隊伍至少需保留 1 名主角。", "party": party}
		party.remove_at(idx)
		save_data["party"] = party
		return {"ok": true, "error": "", "action": "removed", "party": party}

	var owned: bool = false
	for h in save_data.get("heroes", []):
		if str(h.get("unit_id", "")) == unit_id:
			owned = true
			break
	if not owned:
		return {"ok": false, "error": "尚未招募該夥伴: %s" % unit_id, "party": party}
	if party.size() >= MAX_ACTIVE_HEROES:
		return {"ok": false, "error": "出戰人數已達上限（%d 人），請先卸下 1 名隊員再上陣。" % MAX_ACTIVE_HEROES, "party": party}

	party.append(unit_id)
	save_data["party"] = party
	return {"ok": true, "error": "", "action": "added", "party": party}


static func set_leader(unit_id: String, save_data: Dictionary) -> Dictionary:
	var party: Array = get_active_party(save_data)
	var idx: int = party.find(unit_id)
	if idx < 0:
		return {"ok": false, "error": "該夥伴目前不在出戰名單中，請先上陣。", "party": party}
	if idx == 0:
		return {"ok": true, "error": "", "party": party}
	party.remove_at(idx)
	party.insert(0, unit_id)
	save_data["party"] = party
	return {"ok": true, "error": "", "party": party}


static func build_battle_party_ids(save_data: Dictionary, include_pet_placeholder: bool = true) -> Array:
	var ids: Array = get_active_party(save_data).duplicate()
	if include_pet_placeholder:
		ids.append("pet_vanguard")
	return ids
