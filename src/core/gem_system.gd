extends RefCounted

# 純邏輯層 6 部位寶石合成與鑲嵌引擎（零場景節點依賴）
# 支援 5 種寶石 1~7 級二合一合成（100% 成功）、裝備等級段孔位上限檢查、自由卸下與替換


static func create_default_gem_bag() -> Dictionary:
	# 初始配發 5 種 1 級寶石各 2 顆，開機即可體驗二合一合成與鑲嵌
	return {
		"gem_ruby": {"1": 2},
		"gem_sarira": {"1": 2},
		"gem_moonstone": {"1": 2},
		"gem_onyx": {"1": 2},
		"gem_sunstone": {"1": 2}
	}


static func get_gem_count(gem_bag: Dictionary, gem_id: String, level: int) -> int:
	var lv_map: Dictionary = gem_bag.get(gem_id, {})
	return maxi(0, int(lv_map.get(str(level), 0)))


static func add_gem(gem_bag: Dictionary, gem_id: String, level: int, qty: int = 1) -> void:
	if qty <= 0 or level <= 0:
		return
	if not gem_bag.has(gem_id) or typeof(gem_bag[gem_id]) != TYPE_DICTIONARY:
		gem_bag[gem_id] = {}
	var k: String = str(level)
	gem_bag[gem_id][k] = maxi(0, int(gem_bag[gem_id].get(k, 0))) + qty


static func remove_gem(gem_bag: Dictionary, gem_id: String, level: int, qty: int = 1) -> bool:
	if qty <= 0:
		return false
	var held: int = get_gem_count(gem_bag, gem_id, level)
	if held < qty:
		return false
	var k: String = str(level)
	var rem: int = held - qty
	if rem <= 0:
		gem_bag[gem_id].erase(k)
	else:
		gem_bag[gem_id][k] = rem
	return true


static func get_synthesis_fee(target_level: int, config_repo) -> int:
	var per_lv: int = int(config_repo.gem_rules.get("synth_fee_per_target_level", 60))
	return maxi(0, target_level * per_lv)


static func get_tier_max_gem_level(equip_tier: int, config_repo) -> int:
	var tmap: Dictionary = config_repo.gem_rules.get("tier_max_gem_level", {"30": 3, "50": 5, "70": 7})
	var max_g: int = int(config_repo.gem_rules.get("max_gem_level", 7))
	return clampi(int(tmap.get(str(equip_tier), 3)), 1, max_g)


static func buy_lv1_gem(gem_id: String, save_data: Dictionary, config_repo, qty: int = 1) -> Dictionary:
	var gcfg: Dictionary = config_repo.get_gem(gem_id)
	if gcfg.is_empty():
		return {"ok": false, "error": "未知寶石類型: %s" % gem_id}
	var unit_price: int = int(config_repo.gem_rules.get("lv1_shop_price_gold", 240))
	var total_cost: int = unit_price * maxi(1, qty)
	var gold: int = int(save_data["player"].get("gold", 0))
	if gold < total_cost:
		return {"ok": false, "error": "銀兩不足（需要 %d 銀兩）。" % total_cost}

	save_data["player"]["gold"] = gold - total_cost
	if not save_data.has("gems") or typeof(save_data["gems"]) != TYPE_DICTIONARY:
		save_data["gems"] = create_default_gem_bag()
	add_gem(save_data["gems"], gem_id, 1, maxi(1, qty))
	return {"ok": true, "error": "", "gem_name": str(gcfg["name"]), "cost": total_cost}


static func combine_gem(gem_id: String, source_level: int, save_data: Dictionary, config_repo) -> Dictionary:
	var gcfg: Dictionary = config_repo.get_gem(gem_id)
	if gcfg.is_empty():
		return {"ok": false, "error": "未知寶石類型: %s" % gem_id}
	var max_lv: int = int(config_repo.gem_rules.get("max_gem_level", 7))
	if source_level < 1 or source_level >= max_lv:
		return {"ok": false, "error": "已達最高寶石等級（Lv.%d），無法繼續合成。" % max_lv}

	var gem_bag: Dictionary = save_data.get("gems", {})
	var held: int = get_gem_count(gem_bag, gem_id, source_level)
	if held < 2:
		return {"ok": false, "error": "需要至少 2 顆 %d 級%s才可合成（目前 %d 顆）。" % [source_level, str(gcfg["name"]), held]}

	var target_lv: int = source_level + 1
	var fee: int = get_synthesis_fee(target_lv, config_repo)
	var gold: int = int(save_data["player"].get("gold", 0))
	if gold < fee:
		return {"ok": false, "error": "合成手續費不足（需要 %d 銀兩）。" % fee}

	save_data["player"]["gold"] = gold - fee
	remove_gem(gem_bag, gem_id, source_level, 2)
	add_gem(gem_bag, gem_id, target_lv, 1)
	return {
		"ok": true,
		"error": "",
		"gem_id": gem_id,
		"gem_name": str(gcfg["name"]),
		"new_level": target_lv,
		"fee": fee
	}


static func socket_gem(equip_item: Dictionary, gem_id: String, gem_level: int, gem_bag: Dictionary, config_repo) -> Dictionary:
	if equip_item.is_empty():
		return {"ok": false, "error": "無效的裝備資料。"}
	var gcfg: Dictionary = config_repo.get_gem(gem_id)
	if gcfg.is_empty():
		return {"ok": false, "error": "未知寶石類型: %s" % gem_id}

	var slot_id: String = str(equip_item.get("slot", ""))
	if not gcfg.get("allowed_slots", []).has(slot_id):
		return {"ok": false, "error": "%s 不可鑲嵌於【%s】部位。" % [str(gcfg["name"]), str(config_repo.get_equipment_slot(slot_id).get("name", slot_id))]}

	var tier_lv: int = int(equip_item.get("tier", 30))
	var cap_lv: int = get_tier_max_gem_level(tier_lv, config_repo)
	if gem_level > cap_lv:
		return {"ok": false, "error": "Lv.%d 裝備最高僅可鑲嵌 %d 級寶石（所選為 %d 級）。" % [tier_lv, cap_lv, gem_level]}

	if get_gem_count(gem_bag, gem_id, gem_level) < 1:
		return {"ok": false, "error": "背包中沒有 %d 級%s。" % [gem_level, str(gcfg["name"])]}

	# Return any previously socketed gem back to gem_bag without loss
	var prev: Dictionary = equip_item.get("socketed_gem", {})
	if not prev.is_empty() and str(prev.get("gem_id", "")) != "":
		add_gem(gem_bag, str(prev["gem_id"]), int(prev.get("level", 1)), 1)

	remove_gem(gem_bag, gem_id, gem_level, 1)
	equip_item["socketed_gem"] = {"gem_id": gem_id, "level": gem_level}
	return {
		"ok": true,
		"error": "",
		"gem_name": str(gcfg["name"]),
		"level": gem_level,
		"replaced_prev": not prev.is_empty()
	}


static func unsocket_gem(equip_item: Dictionary, gem_bag: Dictionary, config_repo) -> Dictionary:
	var prev: Dictionary = equip_item.get("socketed_gem", {})
	if prev.is_empty() or str(prev.get("gem_id", "")) == "":
		return {"ok": false, "error": "該裝備目前未鑲嵌寶石。"}
	var gid: String = str(prev["gem_id"])
	var glv: int = maxi(1, int(prev.get("level", 1)))
	add_gem(gem_bag, gid, glv, 1)
	equip_item["socketed_gem"] = {}
	return {
		"ok": true,
		"error": "",
		"gem_id": gid,
		"gem_name": str(config_repo.get_gem(gid).get("name", gid)),
		"level": glv
	}


static func get_item_gem_bonuses(equip_item: Dictionary, config_repo) -> Dictionary:
	var out: Dictionary = {}
	var sock: Dictionary = equip_item.get("socketed_gem", {})
	if sock.is_empty() or config_repo == null:
		return out
	var gid: String = str(sock.get("gem_id", ""))
	var glv: int = maxi(0, int(sock.get("level", 0)))
	if gid == "" or glv <= 0:
		return out
	var gcfg: Dictionary = config_repo.get_gem(gid)
	var per_lv: Dictionary = gcfg.get("stat_per_level", {})
	for k in per_lv.keys():
		out[k] = int(per_lv[k]) * glv
	return out


static func format_socketed_gem_text(equip_item: Dictionary, config_repo) -> String:
	var sock: Dictionary = equip_item.get("socketed_gem", {})
	if sock.is_empty() or str(sock.get("gem_id", "")) == "":
		return "未鑲嵌"
	var gid: String = str(sock["gem_id"])
	var glv: int = int(sock.get("level", 1))
	var gcfg: Dictionary = config_repo.get_gem(gid)
	var bonuses: Dictionary = get_item_gem_bonuses(equip_item, config_repo)
	var parts: Array = []
	for k in bonuses.keys():
		parts.append("%s +%d" % [str(k).to_upper(), int(bonuses[k])])
	return "%d 級%s（%s）" % [glv, str(gcfg.get("name", gid)), ", ".join(parts)]
