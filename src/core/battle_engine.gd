extends RefCounted

const BattleModels = preload("res://src/core/battle_models.gd")
const SeededRng = preload("res://src/core/seeded_rng.gd")
const BuffSystem = preload("res://src/core/buff_system.gd")
const ActionResolver = preload("res://src/core/action_resolver.gd")
const AiController = preload("res://src/core/ai_controller.gd")
const PetStatCalculator = preload("res://src/core/pet_stat_calculator.gd")

enum Phase {
	BATTLE_INIT,
	ROUND_START,
	COMMAND_COLLECT,
	ACTION_EXECUTION,
	ROUND_END,
	BATTLE_END
}

const MAX_ROUNDS := 30
const MAX_RECURSION_DEPTH := 5

var config_repo = null
var rng = null
var buff_system = null
var resolver = null
var ai_controller = null

var phase: int = Phase.BATTLE_INIT
var round_number: int = 0
var units: Array = []
var unit_map: Dictionary = {}
var pending_commands: Dictionary = {}
var outcome: String = "ongoing" # "ongoing", "victory", "defeat", "escaped", "draw"
var drop_table_id: String = "drop_wild_patrol"
var last_rewards: Dictionary = {}
var event_log: Array = []


func _init(p_config_repo) -> void:
	config_repo = p_config_repo
	buff_system = BuffSystem.new()
	resolver = ActionResolver.new()
	ai_controller = AiController.new()


func start_battle(player_ids: Array, enemy_ids: Array, seed_value: int = 1001, p_drop_table_id: String = "drop_wild_patrol", player_level_bonus: int = 0, active_pet_data: Dictionary = {}) -> Array:
	rng = SeededRng.new(seed_value)
	drop_table_id = p_drop_table_id
	units.clear()
	unit_map.clear()
	pending_commands.clear()
	event_log.clear()
	last_rewards.clear()
	round_number = 0
	outcome = "ongoing"
	phase = Phase.BATTLE_INIT

	var events: Array = []
	var player_slot: int = 0
	for i in range(player_ids.size()):
		var pid: String = str(player_ids[i])
		if not active_pet_data.is_empty() and pid == "pet_vanguard":
			continue
		var cfg: Dictionary = config_repo.get_unit(pid)
		if not cfg.is_empty():
			var u = BattleModels.UnitState.from_template(cfg, "player", player_slot, player_level_bonus)
			units.append(u)
			unit_map[u.instance_id] = u
			player_slot += 1

	if not active_pet_data.is_empty():
		var pet_unit = PetStatCalculator.to_unit_state(active_pet_data, config_repo, "player", player_slot)
		units.append(pet_unit)
		unit_map[pet_unit.instance_id] = pet_unit
		player_slot += 1

	for j in range(enemy_ids.size()):
		var ecfg: Dictionary = config_repo.get_unit(str(enemy_ids[j]))
		if not ecfg.is_empty():
			var eu = BattleModels.UnitState.from_template(ecfg, "enemy", j, 0)
			units.append(eu)
			unit_map[eu.instance_id] = eu

	events.append({
		"type": "battle_init",
		"seed": seed_value,
		"player_count": player_ids.size(),
		"enemy_count": enemy_ids.size()
	})
	events.append_array(begin_next_round())
	event_log.append_array(events)
	return events


func begin_next_round() -> Array:
	var events: Array = []
	phase = Phase.ROUND_START
	round_number += 1
	pending_commands.clear()

	# Decrement skill cooldowns at start of round
	for u in units:
		if not u.is_alive():
			continue
		for sid in u.cooldowns.keys():
			u.cooldowns[sid] = maxi(0, int(u.cooldowns[sid]) - 1)
		var eff_spd: float = buff_system.get_effective_stat(u, "speed")
		# Small +/- 3% speed variance on top of effective speed (tie-breaker preserves deterministic order)
		u.round_speed = eff_spd * rng.randf_between(0.97, 1.03)

	var order_preview: Array = _get_sorted_living_units()
	var order_ids: Array = []
	for u in order_preview:
		order_ids.append(u.instance_id)

	events.append({
		"type": "round_start",
		"round": round_number,
		"turn_order": order_ids
	})
	phase = Phase.COMMAND_COLLECT
	return events


func submit_player_command(command) -> void:
	if phase != Phase.COMMAND_COLLECT:
		return
	pending_commands[command.actor_id] = command


func can_use_skill(unit, skill_id: String) -> Dictionary:
	var scfg: Dictionary = config_repo.get_skill(skill_id)
	if scfg.is_empty():
		return {"ok": false, "reason": "技能不存在"}
	var cd: int = int(unit.cooldowns.get(skill_id, 0))
	if cd > 0:
		return {"ok": false, "reason": "冷卻中（剩餘 %d 回合）" % cd}
	var cost_type: String = str(scfg.get("cost_type", "none"))
	var cost_val: float = float(scfg.get("cost_value", 0.0))
	if cost_type == "mp_flat" and unit.mp < int(ceil(cost_val)):
		return {"ok": false, "reason": "法力不足"}
	if cost_type == "hp_percent":
		var hp_cost: int = maxi(1, int(floor(float(unit.max_hp) * cost_val)))
		if unit.hp <= hp_cost:
			return {"ok": false, "reason": "氣血不足"}
	return {"ok": true, "reason": ""}


func execute_round(auto_fill_missing_players: bool = false) -> Array:
	if outcome != "ongoing":
		return []

	var events: Array = []
	phase = Phase.ACTION_EXECUTION

	# Fill AI commands for enemies (and optionally missing players)
	for u in units:
		if not u.is_alive():
			continue
		if u.team == "enemy":
			pending_commands[u.instance_id] = ai_controller.decide_command(u, units, config_repo, rng)
		elif auto_fill_missing_players and not pending_commands.has(u.instance_id):
			pending_commands[u.instance_id] = ai_controller.decide_command(u, units, config_repo, rng)
		elif not pending_commands.has(u.instance_id):
			pending_commands[u.instance_id] = BattleModels.BattleCommand.make(u.instance_id, "sk_defend", u.instance_id)

	# Build action execution queue sorted by deterministic speed order
	var sorted_actors: Array = _get_sorted_living_units()
	var queue: Array = []
	for u in sorted_actors:
		if pending_commands.has(u.instance_id):
			queue.append(pending_commands[u.instance_id])

	while not queue.is_empty() and outcome == "ongoing":
		var cmd = queue.pop_front()
		var sub_queue: Array = []
		var action_events: Array = _resolve_single_command(cmd, sub_queue)
		events.append_array(action_events)

		# Prepend chained reactions (counter-attacks) up to MAX_RECURSION_DEPTH
		for i in range(sub_queue.size() - 1, -1, -1):
			queue.push_front(sub_queue[i])

		var outcome_events: Array = _check_battle_outcome()
		if not outcome_events.is_empty():
			events.append_array(outcome_events)
			break

	# Round End phase if battle still ongoing
	if outcome == "ongoing":
		phase = Phase.ROUND_END
		events.append({"type": "round_end", "round": round_number})
		for u in _get_sorted_living_units():
			events.append_array(buff_system.process_round_end(u))
			var check_ev: Array = _check_battle_outcome()
			if not check_ev.is_empty():
				events.append_array(check_ev)
				break

	if outcome == "ongoing":
		if round_number >= MAX_ROUNDS:
			outcome = "draw"
			phase = Phase.BATTLE_END
			events.append({
				"type": "battle_end",
				"outcome": outcome,
				"rounds": round_number,
				"rewards": {}
			})
		else:
			events.append_array(begin_next_round())

	event_log.append_array(events)
	return events


func _resolve_single_command(cmd, sub_queue: Array) -> Array:
	var events: Array = []
	var actor = unit_map.get(cmd.actor_id, null)
	if actor == null or not actor.is_alive():
		return events

	# Escape handling
	if cmd.is_escape:
		var escaped: bool = rng.randf_unit() < 0.70
		events.append({
			"type": "escape_attempt",
			"actor_id": actor.instance_id,
			"actor_name": actor.name,
			"success": escaped
		})
		if escaped:
			outcome = "escaped"
			phase = Phase.BATTLE_END
			events.append({
				"type": "battle_end",
				"outcome": outcome,
				"rounds": round_number,
				"rewards": {}
			})
		return events

	var skill_id: String = cmd.skill_id
	var scfg: Dictionary = config_repo.get_skill(skill_id)
	if scfg.is_empty():
		skill_id = "sk_basic_attack"
		scfg = config_repo.get_skill(skill_id)

	# 1. Pre-action seal / exhausted check
	var blocker: String = buff_system.is_action_blocked(actor, scfg)
	if blocker != "":
		events.append({
			"type": "action_blocked",
			"actor_id": actor.instance_id,
			"actor_name": actor.name,
			"reason": blocker
		})
		return events

	# 2. Cost & cooldown check (downgrade to basic attack if insufficient resource)
	if not cmd.is_reaction:
		var check: Dictionary = can_use_skill(actor, skill_id)
		if not bool(check.get("ok", false)):
			skill_id = "sk_basic_attack"
			scfg = config_repo.get_skill(skill_id)
			events.append({
				"type": "action_downgraded",
				"actor_id": actor.instance_id,
				"actor_name": actor.name,
				"fallback_skill": skill_id,
				"reason": str(check.get("reason", ""))
			})

	# 3. Deduct cost and apply cooldown
	if not cmd.is_reaction:
		var cost_type: String = str(scfg.get("cost_type", "none"))
		var cost_val: float = float(scfg.get("cost_value", 0.0))
		if cost_type == "mp_flat":
			actor.mp = maxi(0, actor.mp - int(ceil(cost_val)))
		elif cost_type == "hp_percent":
			var hp_cost: int = maxi(1, int(floor(float(actor.max_hp) * cost_val)))
			actor.hp = maxi(1, actor.hp - hp_cost)
		var cd: int = int(scfg.get("cooldown", 0))
		if cd > 0:
			actor.cooldowns[skill_id] = cd

	var targets: Array = _resolve_targets(actor, scfg, cmd.target_id)
	if targets.is_empty():
		return events

	events.append({
		"type": "action_start",
		"actor_id": actor.instance_id,
		"actor_name": actor.name,
		"skill_id": skill_id,
		"skill_name": str(scfg.get("name", skill_id)),
		"is_reaction": cmd.is_reaction,
		"target_ids": _extract_ids(targets)
	})

	var category: String = str(scfg.get("category", "physical"))
	var hits: Array = scfg.get("hits", [])
	var target_buff_id: String = str(scfg.get("apply_target_buff", ""))
	var self_buff_id: String = str(scfg.get("apply_self_buff", ""))
	var base_hit_rate: float = float(scfg.get("base_hit_rate", 1.0))

	# 4. Resolve skill effect per target
	if category == "physical" or category == "magic":
		for t in targets:
			if not t.is_alive():
				continue
			for h_idx in range(hits.size()):
				if not t.is_alive() or not actor.is_alive():
					break
				var mult: float = float(hits[h_idx])
				var dmg_res: Dictionary = resolver.compute_damage(actor, t, mult, category, buff_system, rng)
				var dmg: int = int(dmg_res["damage"])
				t.hp = maxi(0, t.hp - dmg)
				events.append({
					"type": "damage",
					"actor_id": actor.instance_id,
					"target_id": t.instance_id,
					"target_name": t.name,
					"amount": dmg,
					"is_crit": bool(dmg_res["is_crit"]),
					"hit_index": h_idx + 1,
					"hp_after": t.hp,
					"max_hp": t.max_hp
				})
				if t.hp <= 0:
					events.append({
						"type": "unit_died",
						"target_id": t.instance_id,
						"target_name": t.name
					})
			# Optional debuff attached to damage skill (e.g. poison)
			if t.is_alive() and target_buff_id != "":
				var chance: float = resolver.compute_control_hit_chance(actor, t, base_hit_rate)
				if rng.randf_unit() < chance:
					var b_ev: Dictionary = buff_system.apply_buff(t, config_repo.get_buff(target_buff_id))
					if not b_ev.is_empty():
						events.append(b_ev)

			# Trigger counter-attack reaction (bounded by MAX_RECURSION_DEPTH)
			if t.is_alive() and actor.is_alive() and bool(scfg.get("can_trigger_counter", false)) and cmd.recursion_depth < MAX_RECURSION_DEPTH:
				var c_chance: float = buff_system.get_counter_chance(t)
				if c_chance > 0.0 and rng.randf_unit() < c_chance:
					sub_queue.append(BattleModels.BattleCommand.make(
						t.instance_id,
						"sk_basic_attack",
						actor.instance_id,
						false,
						true,
						cmd.recursion_depth + 1
					))
					events.append({
						"type": "counter_triggered",
						"actor_id": t.instance_id,
						"actor_name": t.name,
						"target_id": actor.instance_id
					})

	elif category == "heal":
		var heal_mult: float = float(hits[0]) if not hits.is_empty() else 1.0
		for t in targets:
			if not t.is_alive():
				continue
			var heal_amt: int = resolver.compute_heal(actor, heal_mult, buff_system, rng)
			var before: int = t.hp
			t.hp = mini(t.max_hp, t.hp + heal_amt)
			events.append({
				"type": "heal",
				"actor_id": actor.instance_id,
				"target_id": t.instance_id,
				"target_name": t.name,
				"amount": t.hp - before,
				"hp_after": t.hp,
				"max_hp": t.max_hp
			})
			if target_buff_id != "":
				var hb_ev: Dictionary = buff_system.apply_buff(t, config_repo.get_buff(target_buff_id))
				if not hb_ev.is_empty():
					events.append(hb_ev)

	elif category == "seal":
		for t in targets:
			if not t.is_alive():
				continue
			var hit_chance: float = resolver.compute_control_hit_chance(actor, t, base_hit_rate)
			var landed: bool = rng.randf_unit() < hit_chance
			if landed and target_buff_id != "":
				var sb_ev: Dictionary = buff_system.apply_buff(t, config_repo.get_buff(target_buff_id))
				if not sb_ev.is_empty():
					events.append(sb_ev)
			else:
				events.append({
					"type": "seal_resisted",
					"actor_id": actor.instance_id,
					"target_id": t.instance_id,
					"target_name": t.name,
					"chance": hit_chance
				})

	elif category == "buff":
		if target_buff_id != "":
			for t in targets:
				if not t.is_alive():
					continue
				var tb_ev: Dictionary = buff_system.apply_buff(t, config_repo.get_buff(target_buff_id))
				if not tb_ev.is_empty():
					events.append(tb_ev)

	# 5. Apply self buff (e.g. sk_triple_slash -> buff_exhausted, sk_defend -> buff_defending)
	if actor.is_alive() and self_buff_id != "":
		var self_ev: Dictionary = buff_system.apply_buff(actor, config_repo.get_buff(self_buff_id))
		if not self_ev.is_empty():
			events.append(self_ev)

	return events


func _resolve_targets(actor, scfg: Dictionary, preferred_target_id: String) -> Array:
	var ttype: String = str(scfg.get("target_type", "single_enemy"))
	var max_t: int = maxi(1, int(scfg.get("max_targets", 1)))

	if ttype == "self":
		return [actor]

	var pool: Array = []
	var is_ally_target: bool = (ttype == "single_ally" or ttype == "multi_ally")
	for u in units:
		if not u.is_alive():
			continue
		if is_ally_target and u.team == actor.team:
			pool.append(u)
		elif (not is_ally_target) and u.team != actor.team:
			pool.append(u)

	if pool.is_empty():
		return []

	var selected: Array = []
	var preferred = unit_map.get(preferred_target_id, null)
	if preferred != null and preferred.is_alive() and pool.has(preferred):
		selected.append(preferred)

	if is_ally_target and str(scfg.get("category", "")) == "heal":
		# Sort remaining allies by lowest HP ratio
		var rest: Array = []
		for u in pool:
			if not selected.has(u):
				rest.append(u)
		rest.sort_custom(func(a, b): return a.hp_ratio() < b.hp_ratio())
		for u in rest:
			if selected.size() >= max_t:
				break
			selected.append(u)
	else:
		for u in pool:
			if selected.size() >= max_t:
				break
			if not selected.has(u):
				selected.append(u)

	return selected


func _check_battle_outcome() -> Array:
	if outcome != "ongoing":
		return []

	var players_alive: int = 0
	var enemies_alive: int = 0
	for u in units:
		if not u.is_alive():
			continue
		if u.team == "player":
			players_alive += 1
		else:
			enemies_alive += 1

	if enemies_alive == 0:
		outcome = "victory"
		phase = Phase.BATTLE_END
		last_rewards = _roll_rewards()
		return [{
			"type": "battle_end",
			"outcome": outcome,
			"rounds": round_number,
			"rewards": last_rewards
		}]
	elif players_alive == 0:
		outcome = "defeat"
		phase = Phase.BATTLE_END
		last_rewards = {}
		return [{
			"type": "battle_end",
			"outcome": outcome,
			"rounds": round_number,
			"rewards": {}
		}]
	return []


func _roll_rewards() -> Dictionary:
	var dt: Dictionary = config_repo.get_drop_table(drop_table_id)
	if dt.is_empty():
		return {"exp": 100, "gold": 50, "items": []}
	var exp_val: int = int(dt.get("exp_reward", 100))
	var gold_val: int = rng.randi_between(int(dt.get("gold_min", 50)), int(dt.get("gold_max", 100)))
	var entries: Array = dt.get("entries", [])
	var dropped_items: Array = []
	if not entries.is_empty():
		var weights: Array = []
		for e in entries:
			weights.append(int(e.get("weight", 1)))
		var idx: int = rng.pick_weighted_index(weights)
		var picked: Dictionary = entries[idx]
		var qty: int = rng.randi_between(int(picked.get("min_qty", 1)), int(picked.get("max_qty", 1)))
		var iid: String = str(picked.get("item_id", ""))
		var icfg: Dictionary = config_repo.get_item(iid)
		dropped_items.append({
			"item_id": iid,
			"name": str(icfg.get("name", iid)),
			"qty": qty
		})
	return {
		"exp": exp_val,
		"gold": gold_val,
		"items": dropped_items
	}


func get_deterministic_speed_order(unit_list: Array) -> Array:
	var sorted_list: Array = unit_list.duplicate()
	sorted_list.sort_custom(Callable(self, "_compare_turn_order"))
	return sorted_list


func _get_sorted_living_units() -> Array:
	var alive: Array = []
	for u in units:
		if u.is_alive():
			alive.append(u)
	return get_deterministic_speed_order(alive)


func _compare_turn_order(a, b) -> bool:
	# 1. Higher round effective speed first
	if not is_equal_approx(a.round_speed, b.round_speed):
		return a.round_speed > b.round_speed
	# 2. Tie-Breaker: higher base speed first
	if a.speed != b.speed:
		return a.speed > b.speed
	# 3. Tie-Breaker: player team first
	if a.team != b.team:
		return a.team == "player"
	# 4. Tie-Breaker: smaller slot index first
	return a.slot_index < b.slot_index


func _extract_ids(unit_list: Array) -> Array:
	var ids: Array = []
	for u in unit_list:
		ids.append(u.instance_id)
	return ids


func get_living_units_by_team(team_name: String) -> Array:
	var res: Array = []
	for u in units:
		if u.is_alive() and u.team == team_name:
			res.append(u)
	return res
