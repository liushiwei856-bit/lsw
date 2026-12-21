extends RefCounted

const BattleModels = preload("res://src/core/battle_models.gd")


func decide_command(actor, all_units: Array, config_repo, rng):
	var allies: Array = []
	var enemies: Array = []
	for u in all_units:
		if not u.is_alive():
			continue
		if u.team == actor.team:
			allies.append(u)
		else:
			enemies.append(u)

	if enemies.is_empty():
		return BattleModels.BattleCommand.make(actor.instance_id, "sk_defend", actor.instance_id)

	# 1. Healer priority if any ally below 65% HP
	var injured_ally = _find_lowest_hp_unit(allies)
	if injured_ally != null and injured_ally.hp_ratio() < 0.65:
		for sid in actor.skills:
			var scfg: Dictionary = config_repo.get_skill(str(sid))
			if str(scfg.get("category", "")) == "heal" and _can_afford_and_ready(actor, scfg):
				return BattleModels.BattleCommand.make(actor.instance_id, str(sid), injured_ally.instance_id)

	# 2. Controller tries seal on fastest unsealed enemy
	if actor.role == "controller" and rng.randf_unit() < 0.65:
		for sid in actor.skills:
			var scfg: Dictionary = config_repo.get_skill(str(sid))
			if str(scfg.get("category", "")) == "seal" and _can_afford_and_ready(actor, scfg):
				var seal_target = _pick_best_seal_target(enemies)
				if seal_target != null:
					return BattleModels.BattleCommand.make(actor.instance_id, str(sid), seal_target.instance_id)

	# 3. Collect usable offensive / support skills
	var candidates: Array = []
	var weights: Array = []
	for sid in actor.skills:
		var skill_id: String = str(sid)
		if skill_id == "sk_defend":
			continue
		var scfg: Dictionary = config_repo.get_skill(skill_id)
		if scfg.is_empty() or not _can_afford_and_ready(actor, scfg):
			continue
		var cat: String = str(scfg.get("category", "physical"))
		if cat == "heal":
			continue
		var w: int = 20
		if skill_id == "sk_basic_attack":
			w = 18
		elif cat == "magic" and enemies.size() >= 2:
			w = 45
		elif cat == "physical":
			w = 42
		elif cat == "buff":
			w = 22
		elif cat == "seal":
			w = 25
		candidates.append(skill_id)
		weights.append(w)

	if candidates.is_empty():
		var fallback_target = _find_lowest_hp_unit(enemies)
		return BattleModels.BattleCommand.make(actor.instance_id, "sk_basic_attack", fallback_target.instance_id)

	var picked_idx: int = rng.pick_weighted_index(weights)
	var chosen_skill: String = str(candidates[picked_idx])
	var chosen_cfg: Dictionary = config_repo.get_skill(chosen_skill)
	var ttype: String = str(chosen_cfg.get("target_type", "single_enemy"))

	var target_id: String = ""
	if ttype == "self":
		target_id = actor.instance_id
	elif ttype == "single_ally" or ttype == "multi_ally":
		target_id = injured_ally.instance_id if injured_ally != null else actor.instance_id
	else:
		# 50% focus lowest HP, 50% random enemy for varied tactical feel
		if rng.randf_unit() < 0.5:
			target_id = _find_lowest_hp_unit(enemies).instance_id
		else:
			target_id = enemies[rng.randi_between(0, enemies.size() - 1)].instance_id

	return BattleModels.BattleCommand.make(actor.instance_id, chosen_skill, target_id)


func _can_afford_and_ready(unit, skill_cfg: Dictionary) -> bool:
	var sid: String = str(skill_cfg.get("id", ""))
	if int(unit.cooldowns.get(sid, 0)) > 0:
		return false
	var cost_type: String = str(skill_cfg.get("cost_type", "none"))
	var cost_val: float = float(skill_cfg.get("cost_value", 0.0))
	if cost_type == "mp_flat":
		return unit.mp >= int(ceil(cost_val))
	elif cost_type == "hp_percent":
		var hp_cost: int = maxi(1, int(floor(float(unit.max_hp) * cost_val)))
		return unit.hp > hp_cost + int(floor(float(unit.max_hp) * 0.15))
	return true


func _find_lowest_hp_unit(unit_list: Array):
	if unit_list.is_empty():
		return null
	var best = unit_list[0]
	for u in unit_list:
		if u.hp_ratio() < best.hp_ratio():
			best = u
	return best


func _pick_best_seal_target(enemies: Array):
	var best = null
	for e in enemies:
		var already_sealed: bool = false
		for b in e.buffs:
			if b.buff_id == "buff_mind_seal":
				already_sealed = true
				break
		if already_sealed:
			continue
		if best == null or e.speed > best.speed:
			best = e
	return best
