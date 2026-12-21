extends RefCounted

# 純邏輯層召喚獸養成引擎：洗煉（金柳露 + 漸進保底）、打書覆蓋（綁定技免疫）、雙寵合寵（去重抽樣 + 區間繼承）
# 嚴格零場景節點依賴，所有隨機數皆由注入之 SeededRng 控制，確保 100% 可重播復現

const APTITUDE_KEYS: Array = ["atk", "def", "hp", "mag", "spd"]


static func create_pet_from_species(species_id: String, config_repo, rng, uid_str: String = "", level: int = 30) -> Dictionary:
	var sp: Dictionary = config_repo.get_pet_species(species_id)
	if sp.is_empty():
		return {}

	var pet: Dictionary = {
		"uid": uid_str if uid_str != "" else "pet_%s_%d" % [species_id, rng.randi_between(10000, 99999)],
		"species_id": species_id,
		"name": str(sp.get("name", species_id)),
		"level": maxi(1, level),
		"aptitudes": {},
		"growth": 1.20,
		"bound_skills": sp.get("bound_skills", []).duplicate(),
		"skills": [],
		"wash_pity_counter": 0,
		"is_active_battle_pet": false,
		"generation": 1
	}

	var roll_res: Dictionary = _roll_species_attributes(sp, config_repo.pet_rules, rng, false)
	pet["aptitudes"] = roll_res["aptitudes"]
	pet["growth"] = roll_res["growth"]
	pet["skills"] = roll_res["skills"]
	return pet


static func wash_pet(pet_data: Dictionary, config_repo, rng) -> Dictionary:
	var sp_id: String = str(pet_data.get("species_id", ""))
	var sp: Dictionary = config_repo.get_pet_species(sp_id)
	if sp.is_empty():
		return {"ok": false, "error": "未知召喚獸種族: %s" % sp_id, "pet": pet_data}

	var rules: Dictionary = config_repo.pet_rules
	var pity_limit: int = maxi(1, int(rules.get("wash_pity_threshold", 10)))
	var prev_pity: int = maxi(0, int(pet_data.get("wash_pity_counter", 0)))
	var trigger_pity: bool = (prev_pity + 1) >= pity_limit

	var before_snapshot: Dictionary = pet_data.duplicate(true)
	var updated: Dictionary = pet_data.duplicate(true)

	var roll_res: Dictionary = _roll_species_attributes(sp, rules, rng, trigger_pity)
	updated["aptitudes"] = roll_res["aptitudes"]
	updated["growth"] = roll_res["growth"]
	updated["bound_skills"] = sp.get("bound_skills", []).duplicate()
	updated["skills"] = roll_res["skills"]
	updated["generation"] = 1

	var is_high_tier: bool = _check_is_high_tier(updated, sp, rules)
	updated["wash_pity_counter"] = 0 if is_high_tier else (prev_pity + 1)

	return {
		"ok": true,
		"error": "",
		"before": before_snapshot,
		"pet": updated,
		"pity_triggered": trigger_pity,
		"is_high_tier": is_high_tier,
		"pity_counter": int(updated["wash_pity_counter"]),
		"pity_threshold": pity_limit
	}


static func apply_skill_book(pet_data: Dictionary, book_item_id: String, config_repo, rng) -> Dictionary:
	var book_cfg: Dictionary = config_repo.get_pet_book(book_item_id)
	if book_cfg.is_empty():
		return {"ok": false, "error": "無效的獸訣道具: %s" % book_item_id, "pet": pet_data}

	var new_skill_id: String = str(book_cfg.get("skill_id", ""))
	if not config_repo.has_any_pet_skill(new_skill_id):
		return {"ok": false, "error": "獸訣目標技能不存在: %s" % new_skill_id, "pet": pet_data}

	var updated: Dictionary = pet_data.duplicate(true)
	var bound: Array = updated.get("bound_skills", []).duplicate()
	var replaceable: Array = updated.get("skills", []).duplicate()

	if bound.has(new_skill_id) or replaceable.has(new_skill_id):
		return {
			"ok": false,
			"error": "該召喚獸已擁有【%s】，無需重複打書（不消耗獸訣）。" % str(config_repo.get_pet_skill_display(new_skill_id)["name"]),
			"pet": pet_data
		}

	var rules: Dictionary = config_repo.pet_rules
	var exp_map: Dictionary = rules.get("book_expansion_chances", {"0": 1.0, "1": 0.65, "2": 0.25, "3": 0.10})
	var cur_count: int = replaceable.size()
	var expand_prob: float = float(exp_map.get(str(cur_count), 0.0))

	var action_type: String = "added"
	var overwritten_skill: String = ""

	if cur_count == 0 or rng.randf_unit() < expand_prob:
		replaceable.append(new_skill_id)
		action_type = "added"
	else:
		# Strictly overwrite ONLY within replaceable skills; bound_skills is 100% protected
		var idx: int = rng.randi_between(0, cur_count - 1)
		overwritten_skill = str(replaceable[idx])
		replaceable[idx] = new_skill_id
		action_type = "overwritten"

	updated["bound_skills"] = bound
	updated["skills"] = replaceable

	return {
		"ok": true,
		"error": "",
		"action": action_type,
		"added_skill": new_skill_id,
		"overwritten_skill": overwritten_skill,
		"pet": updated
	}


static func fuse_pets(parent_a: Dictionary, parent_b: Dictionary, config_repo, rng, child_uid: String = "") -> Dictionary:
	var uid_a: String = str(parent_a.get("uid", ""))
	var uid_b: String = str(parent_b.get("uid", ""))
	if uid_a != "" and uid_a == uid_b:
		return {"ok": false, "error": "不可使用同一隻召喚獸自我合寵。", "child": {}}

	var sp_a_id: String = str(parent_a.get("species_id", ""))
	var sp_b_id: String = str(parent_b.get("species_id", ""))
	var sp_a: Dictionary = config_repo.get_pet_species(sp_a_id)
	var sp_b: Dictionary = config_repo.get_pet_species(sp_b_id)
	if sp_a.is_empty() or sp_b.is_empty():
		return {"ok": false, "error": "父母召喚獸種族配置缺失，無法合寵。", "child": {}}

	var rules: Dictionary = config_repo.pet_rules
	var pick_a: bool = rng.randf_unit() < 0.5
	var child_sp_id: String = sp_a_id if pick_a else sp_b_id
	var child_sp: Dictionary = sp_a if pick_a else sp_b
	var child_bound: Array = child_sp.get("bound_skills", []).duplicate()

	# 1. Inherit aptitudes from parents average * [0.88, 1.12], clamped to [0.85*min, 1.08*max]
	var f_min: float = float(rules.get("fusion_aptitude_factor_min", 0.88))
	var f_max: float = float(rules.get("fusion_aptitude_factor_max", 1.12))
	var floor_r: float = float(rules.get("fusion_aptitude_floor_ratio", 0.85))
	var cap_r: float = float(rules.get("fusion_aptitude_cap_ratio", 1.08))

	var apt_a: Dictionary = parent_a.get("aptitudes", {})
	var apt_b: Dictionary = parent_b.get("aptitudes", {})
	var sp_ranges: Dictionary = child_sp.get("aptitude_ranges", {})
	var child_apt: Dictionary = {}
	var breakthrough_keys: Array = []

	for key in APTITUDE_KEYS:
		var range_arr: Array = sp_ranges.get(key, [1000, 1400])
		var sp_lo: float = float(range_arr[0])
		var sp_hi: float = float(range_arr[1])
		var avg_val: float = (float(apt_a.get(key, sp_lo)) + float(apt_b.get(key, sp_lo))) * 0.5
		var rolled: int = int(round(avg_val * rng.randf_between(f_min, f_max)))
		var min_clamp: int = maxi(100, int(floor(sp_lo * floor_r)))
		var max_clamp: int = maxi(min_clamp, int(floor(sp_hi * cap_r)))
		var final_apt: int = clampi(rolled, min_clamp, max_clamp)
		child_apt[key] = final_apt
		if final_apt > int(sp_hi):
			breakthrough_keys.append(key)

	# 2. Inherit growth
	var g_range: Array = child_sp.get("growth_range", [1.14, 1.28])
	var g_lo: float = float(g_range[0])
	var g_hi: float = float(g_range[1])
	var avg_growth: float = (float(parent_a.get("growth", g_lo)) + float(parent_b.get("growth", g_lo))) * 0.5
	var gf_min: float = float(rules.get("fusion_growth_factor_min", 0.94))
	var gf_max: float = float(rules.get("fusion_growth_factor_max", 1.06))
	var g_cap_r: float = float(rules.get("fusion_growth_cap_ratio", 1.04))
	var raw_growth: float = avg_growth * rng.randf_between(gf_min, gf_max)
	var child_growth: float = snappedf(clampf(raw_growth, g_lo * 0.92, g_hi * g_cap_r), 0.001)

	# 3. Deduplicated combined skill pool from both parents (excluding child's guaranteed bound skills)
	var combined_pool: Array = []
	for sk in parent_a.get("skills", []):
		var sid: String = str(sk)
		if not child_bound.has(sid) and not combined_pool.has(sid):
			combined_pool.append(sid)
	for sk in parent_b.get("skills", []):
		var sid: String = str(sk)
		if not child_bound.has(sid) and not combined_pool.has(sid):
			combined_pool.append(sid)

	var retain_p: float = clampf(float(rules.get("fusion_skill_retain_prob", 0.55)), 0.1, 0.95)
	var max_rep: int = maxi(1, int(rules.get("fusion_max_replaceable_skills", 9)))
	var child_skills: Array = []
	for sid in combined_pool:
		if child_skills.size() >= max_rep:
			break
		if rng.randf_unit() < retain_p:
			child_skills.append(sid)

	# Guarantee at least 1 replaceable skill if combined pool is non-empty
	if child_skills.is_empty() and not combined_pool.is_empty():
		var fallback_idx: int = rng.randi_between(0, combined_pool.size() - 1)
		child_skills.append(combined_pool[fallback_idx])

	var gen_next: int = maxi(int(parent_a.get("generation", 1)), int(parent_b.get("generation", 1))) + 1
	var avg_lvl: int = maxi(1, int(floor(float(int(parent_a.get("level", 30)) + int(parent_b.get("level", 30))) * 0.5)))

	var child: Dictionary = {
		"uid": child_uid if child_uid != "" else "pet_fused_%d" % rng.randi_between(100000, 999999),
		"species_id": child_sp_id,
		"name": "%s·靈合" % str(child_sp.get("name", child_sp_id)),
		"level": avg_lvl,
		"aptitudes": child_apt,
		"growth": child_growth,
		"bound_skills": child_bound,
		"skills": child_skills,
		"wash_pity_counter": 0,
		"is_active_battle_pet": bool(parent_a.get("is_active_battle_pet", false)) or bool(parent_b.get("is_active_battle_pet", false)),
		"generation": gen_next
	}

	return {
		"ok": true,
		"error": "",
		"child": child,
		"inherited_from": "parent_a" if pick_a else "parent_b",
		"pool_size": combined_pool.size(),
		"breakthrough_keys": breakthrough_keys
	}


static func _roll_species_attributes(sp: Dictionary, rules: Dictionary, rng, is_pity: bool) -> Dictionary:
	var quantile: float = clampf(float(rules.get("wash_pity_quantile", 0.75)), 0.5, 0.95)
	var pity_min_sk: int = maxi(1, int(rules.get("wash_pity_min_skills", 3)))

	var sp_ranges: Dictionary = sp.get("aptitude_ranges", {})
	var aptitudes: Dictionary = {}
	for key in APTITUDE_KEYS:
		var arr: Array = sp_ranges.get(key, [1000, 1400])
		var lo: int = int(arr[0])
		var hi: int = int(arr[1])
		if is_pity:
			var p_lo: int = lo + int(floor(float(hi - lo) * quantile))
			aptitudes[key] = rng.randi_between(p_lo, hi)
		else:
			aptitudes[key] = rng.randi_between(lo, hi)

	var g_arr: Array = sp.get("growth_range", [1.14, 1.28])
	var g_lo: float = float(g_arr[0])
	var g_hi: float = float(g_arr[1])
	var growth: float = 0.0
	if is_pity:
		growth = snappedf(rng.randf_between(g_lo + (g_hi - g_lo) * quantile, g_hi), 0.001)
	else:
		growth = snappedf(rng.randf_between(g_lo, g_hi), 0.001)

	var count_weights: Array = sp.get("wash_skill_count_weights", [{"count": 2, "weight": 100}])
	var weights: Array = []
	for cw in count_weights:
		weights.append(int(cw.get("weight", 1)))
	var picked_idx: int = rng.pick_weighted_index(weights)
	var sk_count: int = int(count_weights[picked_idx].get("count", 2))
	if is_pity:
		sk_count = maxi(pity_min_sk, sk_count)

	# Deterministic Fisher-Yates shuffle using injected SeededRng
	var pool: Array = sp.get("pool_skills", []).duplicate()
	for i in range(pool.size() - 1, 0, -1):
		var j: int = rng.randi_between(0, i)
		var tmp = pool[i]
		pool[i] = pool[j]
		pool[j] = tmp

	var chosen_skills: Array = []
	var take_n: int = mini(sk_count, pool.size())
	for k in range(take_n):
		chosen_skills.append(str(pool[k]))

	return {
		"aptitudes": aptitudes,
		"growth": growth,
		"skills": chosen_skills
	}


static func _check_is_high_tier(pet_data: Dictionary, sp: Dictionary, rules: Dictionary) -> bool:
	var quantile: float = clampf(float(rules.get("wash_pity_quantile", 0.75)), 0.5, 0.95)
	var min_sk: int = maxi(1, int(rules.get("wash_pity_min_skills", 3)))
	var primary_key: String = str(sp.get("primary_aptitude", "atk"))
	var range_arr: Array = sp.get("aptitude_ranges", {}).get(primary_key, [1000, 1400])
	var lo: float = float(range_arr[0])
	var hi: float = float(range_arr[1])
	var primary_thresh: float = lo + (hi - lo) * quantile

	var g_arr: Array = sp.get("growth_range", [1.14, 1.28])
	var g_thresh: float = float(g_arr[0]) + (float(g_arr[1]) - float(g_arr[0])) * quantile

	var primary_val: float = float(pet_data.get("aptitudes", {}).get(primary_key, 0))
	var growth_val: float = float(pet_data.get("growth", 0.0))
	var sk_len: int = pet_data.get("skills", []).size()
	return primary_val >= primary_thresh and growth_val >= g_thresh and sk_len >= min_sk
