extends RefCounted

const BattleModels = preload("res://src/core/battle_models.gd")


func apply_buff(unit, buff_cfg: Dictionary) -> Dictionary:
	if unit == null or not unit.is_alive() or buff_cfg.is_empty():
		return {}
	var buff_id: String = str(buff_cfg.get("id", ""))
	var stack_rule: String = str(buff_cfg.get("stack_rule", "refresh_duration"))
	var max_stacks: int = maxi(1, int(buff_cfg.get("max_stacks", 1)))
	var duration: int = maxi(1, int(buff_cfg.get("duration_turns", 1)))

	for existing in unit.buffs:
		if existing.buff_id == buff_id:
			if stack_rule == "refresh_duration":
				existing.remaining_turns = duration
			elif stack_rule == "stack":
				existing.stacks = mini(max_stacks, existing.stacks + 1)
				existing.remaining_turns = duration
			return {
				"type": "buff_applied",
				"target_id": unit.instance_id,
				"target_name": unit.name,
				"buff_id": buff_id,
				"buff_name": existing.name,
				"duration": existing.remaining_turns,
				"refreshed": true
			}

	var new_buff = BattleModels.BuffInstance.from_config(buff_cfg)
	unit.buffs.append(new_buff)
	return {
		"type": "buff_applied",
		"target_id": unit.instance_id,
		"target_name": unit.name,
		"buff_id": buff_id,
		"buff_name": new_buff.name,
		"duration": new_buff.remaining_turns,
		"refreshed": false
	}


func get_effective_stat(unit, stat_name: String) -> float:
	var base_val: float = 0.0
	match stat_name:
		"patk":
			base_val = float(unit.patk)
		"pdef":
			base_val = float(unit.pdef)
		"matk":
			base_val = float(unit.matk)
		"mdef":
			base_val = float(unit.mdef)
		"speed":
			base_val = float(unit.speed)
		_:
			base_val = 0.0

	var flat_add: float = 0.0
	var pct_add: float = 0.0
	for b in unit.buffs:
		for mod in b.stat_modifiers:
			if str(mod.get("stat", "")) == stat_name:
				var mode: String = str(mod.get("mode", "percent"))
				var v: float = float(mod.get("value", 0.0)) * float(b.stacks)
				if mode == "flat":
					flat_add += v
				else:
					pct_add += v

	return maxf(1.0, (base_val + flat_add) * maxf(0.2, 1.0 + pct_add))


func get_damage_taken_multiplier(unit) -> float:
	var mult: float = 1.0
	for b in unit.buffs:
		mult *= float(b.damage_taken_mult)
	return clampf(mult, 0.2, 2.5)


func get_magic_damage_taken_multiplier(unit) -> float:
	var mult: float = 1.0
	for b in unit.buffs:
		mult *= float(b.magic_damage_taken_mult)
	return clampf(mult, 0.25, 2.5)


func cleanse_debuffs(unit) -> int:
	if unit == null:
		return 0
	var kept: Array = []
	var removed: int = 0
	for b in unit.buffs:
		if b.buff_type == "debuff" and b.dispelable:
			removed += 1
		else:
			kept.append(b)
	unit.buffs = kept
	return removed


func get_counter_chance(unit) -> float:
	var chance: float = 0.0
	for b in unit.buffs:
		chance = maxf(chance, float(b.counter_chance))
	return clampf(chance, 0.0, 1.0)


func is_action_blocked(unit, skill_cfg: Dictionary) -> String:
	var category: String = str(skill_cfg.get("category", "physical"))
	var skill_id: String = str(skill_cfg.get("id", ""))
	if skill_id == "sk_defend":
		return ""
	var action_tag: String = "physical_attack" if skill_id == "sk_basic_attack" else "cast_skill"
	for b in unit.buffs:
		if b.blocks_actions.has(action_tag) or (category == "physical" and b.blocks_actions.has("physical_attack")) or (category != "physical" and b.blocks_actions.has("cast_skill")):
			return b.name
	return ""


func process_round_end(unit) -> Array:
	var events: Array = []
	if unit == null or not unit.is_alive():
		return events

	# 1. Process DoT / HoT before decrementing duration
	for b in unit.buffs:
		if not unit.is_alive():
			break
		if b.dot_percent_max_hp > 0.0:
			var dmg: int = maxi(1, int(floor(float(unit.max_hp) * b.dot_percent_max_hp)))
			unit.hp = maxi(0, unit.hp - dmg)
			events.append({
				"type": "dot_damage",
				"target_id": unit.instance_id,
				"target_name": unit.name,
				"buff_name": b.name,
				"amount": dmg,
				"hp_after": unit.hp,
				"max_hp": unit.max_hp
			})
			if unit.hp <= 0:
				events.append({
					"type": "unit_died",
					"target_id": unit.instance_id,
					"target_name": unit.name
				})
		elif b.hot_percent_max_hp > 0.0 and unit.hp < unit.max_hp:
			var heal: int = maxi(1, int(floor(float(unit.max_hp) * b.hot_percent_max_hp)))
			var before: int = unit.hp
			unit.hp = mini(unit.max_hp, unit.hp + heal)
			events.append({
				"type": "hot_heal",
				"target_id": unit.instance_id,
				"target_name": unit.name,
				"buff_name": b.name,
				"amount": unit.hp - before,
				"hp_after": unit.hp,
				"max_hp": unit.max_hp
			})

	# 2. Decrement durations & remove expired
	var remaining: Array = []
	for b in unit.buffs:
		b.remaining_turns -= 1
		if b.remaining_turns > 0:
			remaining.append(b)
		else:
			events.append({
				"type": "buff_expired",
				"target_id": unit.instance_id,
				"target_name": unit.name,
				"buff_id": b.buff_id,
				"buff_name": b.name
			})
	unit.buffs = remaining
	return events
