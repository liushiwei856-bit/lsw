extends RefCounted

# 純邏輯層大世界寶箱探索系統（零場景節點依賴）
# 支援 6 張 2.5D 地圖一次性秘寶寶箱開啟、防重複領取與原子獎勵入袋


static func get_chests_for_map(repo, map_id: String) -> Array:
	var result: Array = []
	for chest in repo.get_all_chests():
		if str(chest.get("map_id", "")) == map_id:
			result.append(chest)
	return result


static func is_chest_opened(save_data: Dictionary, chest_id: String) -> bool:
	var opened: Array = save_data.get("opened_chests", [])
	return opened.has(chest_id)


static func open_chest(repo, save_data: Dictionary, chest_id: String) -> Dictionary:
	var chest: Dictionary = repo.get_chest(chest_id)
	if chest.is_empty():
		return {"ok": false, "error": "找不到寶箱配置：" + chest_id}
	if not save_data.has("opened_chests") or typeof(save_data["opened_chests"]) != TYPE_ARRAY:
		save_data["opened_chests"] = []
	if save_data["opened_chests"].has(chest_id):
		return {"ok": false, "error": "此寶箱已經開啟過。"}

	var rewards: Dictionary = chest.get("rewards", {})
	var gold: int = int(rewards.get("gold", 0))
	save_data["player"]["gold"] = int(save_data["player"].get("gold", 0)) + gold
	var inv: Dictionary = save_data.get("inventory", {})
	var items: Dictionary = rewards.get("items", {})
	for item_id in items.keys():
		var iid: String = str(item_id)
		inv[iid] = int(inv.get(iid, 0)) + int(items[item_id])
	save_data["inventory"] = inv
	save_data["opened_chests"].append(chest_id)
	return {
		"ok": true,
		"error": "",
		"chest_id": chest_id,
		"chest_name": str(chest.get("name", chest_id)),
		"gold": gold,
		"items": items.duplicate(true)
	}
