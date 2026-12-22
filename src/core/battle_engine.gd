extends RefCounted

const BattleModels = preload("res://src/core/battle_models.gd")
const SeededRng = preload("res://src/core/seeded_rng.gd")
const BuffSystem = preload("res://src/core/buff_system.gd")
const ActionResolver = preload("res://src/core/action_resolver.gd")
const AiController = preload("res://src/core/ai_controller.gd")
const PetStatCalculator = preload("res://src/core/pet_stat_calculator.gd")
const HeroStatCalculator = preload("res://src/core/hero_stat_calculator.gd")
const FormationSystem = preload("res://src/core/formation_system.gd")
const TowerSystem = preload("res://src/core/tower_system.gd")
const CultivationSystem = preload("res://src/core/cultivation_system.gd")
const AchievementSystem = preload("res://src/core/achievement_system.gd")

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
var encounter_id: String = "enc_wild_patrol"
var encounter_difficulty: String = "normal"
var encounter_tag: String = "patrol"
var last_rewards: Dictionary = {}
var event_log: Array = []
var battle_inventory: Dictionary = {}
var consumed_items: Dictionary = {}
var acted_this_round: Dictionary = {}
var formation_matchup: Dictionary = {}
var active_tower_floor: int = 0


func _init(p_config_repo) -> void:
	config_repo = p_config_repo
	buff_system = BuffSystem.new()
	resolver = ActionResolver.new()
	ai_controller = AiController.new()


func start_battle(player_ids: Array, enemy_ids: Array, seed_value: int = 1001, p_drop_table_id: String = "drop_wild_patrol", player_level_bonus: int = 0, active_pet_data: Dictionary = {}, hero_states: Array = [], equipment_bag: Array = [], encounter_cfg: Dictionary = {}, p_inventory: Dictionary = {}, player_formation_id: String = "form_none", enemy_formation_id: String = "", cultivation_state: Dictionary = {}, ach_bonuses: Dictionary = {}) -> Array:
	rng = SeededRng.new(seed_value)
	drop_table_id = str(encounter_cfg.get("drop_table_id", p_drop_table_id)) if not encounter_cfg.is_empty() else p_drop_table_id
	encounter_id = str(encounter_cfg.get("id", "enc_wild_patrol"))
	encounter_difficulty = str(encounter_cfg.get("difficulty", "normal"))
	encounter_tag = str(encounter_cfg.get("tag", "patrol"))
	units.clear()
	unit_map.clear()
	pending_commands.clear()
	event_log.clear()
	last_rewards.clear()
	battle_inventory = p_inventory.duplicate(true)
	consumed_items.clear()
	acted_this_round.clear()
	active_tower_floor = int(encounter_cfg.get("floor", 0))
	round_number = 0
	outcome = "ongoing"
	phase = Phase.BATTLE_INIT

	var hero_state_map: Dictionary = {}
	for hs in hero_states:
		if typeof(hs) == TYPE_DICTIONARY and hs.has("unit_id"):
			hero_state_map[str(hs["unit_id"])] = hs

	var events: Array = []
	var player_slot: int = 0
	for i in range(player_ids.size()):
		var pid: String = str(player_ids[i])
		if not active_pet_data.is_empty() and pid == "pet_vanguard":
			continue
		if hero_state_map.has(pid):
			var hu = HeroStatCalculator.to_unit_state(hero_state_map[pid], equipment_bag, config_repo, "player", player_slot)
			units.append(hu)
			unit_map[hu.instance_id] = hu
			player_slot += 1
		else:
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

	var hp_s: float = float(encounter_cfg.get("hp_scale", 1.0))
	var atk_s: float = float(encounter_cfg.get("atk_scale", 1.0))
	var def_s: float = float(encounter_cfg.get("def_scale", 1.0))
	var spd_s: float = float(encounter_cfg.get("spd_scale", 1.0))
	var boss_immune: bool = bool(encounter_cfg.get("boss_control_immune", false))
	var boss_dim: float = float(encounter_cfg.get("boss_control_diminishing", 0.0))

	for j in range(enemy_ids.size()):
		var ecfg: Dictionary = config_repo.get_unit(str(enemy_ids[j]))
		if not ecfg.is_empty():
			var eu = BattleModels.UnitState.from_template(ecfg, "enemy", j, 0)
			eu.max_hp = maxi(1, int(floor(float(eu.max_hp) * hp_s)))
			eu.hp = eu.max_hp
			eu.patk = maxi(1, int(floor(float(eu.patk) * atk_s)))
			eu.matk = maxi(1, int(floor(float(eu.matk) * atk_s)))
			eu.pdef = maxi(0, int(floor(float(eu.pdef) * def_s)))
			eu.mdef = maxi(0, int(floor(float(eu.mdef) * def_s)))
			eu.speed = maxi(1, int(floor(float(eu.speed) * spd_s)))
			if eu.is_boss:
				eu.control_immune = boss_immune
				eu.control_diminishing = boss_dim
				eu.control_resist_stack = 0
			units.append(eu)
			unit_map[eu.instance_id] = eu

	var resolved_enemy_form: String = enemy_formation_id if enemy_formation_id != "" else str(encounter_cfg.get("formation_id", "form_none"))
	formation_matchup = FormationSystem.evaluate_matchup(player_formation_id, resolved_enemy_form, config_repo)
	for u in units:
		if u.team == "player":
			FormationSystem.apply_formation_to_unit(u, str(formation_matchup["player_formation_id"]), float(formation_matchup["player_dmg_mult"]), config_repo)
			CultivationSystem.apply_cultivation_to_unit(u, cultivation_state, config_repo)
			AchievementSystem.apply_achievement_bonuses_to_unit(u, ach_bonuses)
		else:
			FormationSystem.apply_formation_to_unit(u, str(formation_matchup["enemy_formation_id"]), float(formation_matchup["enemy_dmg_mult"]), config_repo)

	events.append({
		"type": "battle_init",
		"seed": seed_value,
		"player_count": player_ids.size(),
		"enemy_count": enemy_ids.size(),
		"formation_matchup": formation_matchup
	})
	events.append({
		"type": "formation_clash",
		"relation": str(formation_matchup["relation"]),
		"summary": str(formation_matchup["summary"]),
		"player_formation": str(formation_matchup["player_formation_name"]),
		"enemy_formation": str(formation_matchup["enemy_formation_name"])
	})
	events.append_array(begin_next_round())
	event_log.append_array(events)
	return events


func begin_next_round() -> Array:
	var events: Array = []
	phase = Phase.ROUND_START
	round_number += 1
	pending_commands.clear()
	acted_this_round.clear()
	active_tower_floor = int(encounter_cfg.get("floor", 0))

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
	if cost_type == "sp":
		var sp_need: int = unit.get_effective_sp_cost(int(ceil(cost_val)))
		if unit.sp < sp_need:
			return {"ok": false, "reason": "憤怒不足（需 %d SP，目前 %d）" % [sp_need, unit.sp]}
	if cost_type == "hp_percent":
		var hp_cost: int = maxi(1, int(floor(float(unit.max_hp) * cost_val)))
		if unit.hp <= hp_cost:
			return {"ok": false, "reason": "氣血不足"}
	return {"ok": true, "reason": ""}


func get_usable_battle_items() -> Array:
	var result: Array = []
	var keys: Array = config_repo.items.keys()
	keys.sort()
	for iid in keys:
		var icfg: Dictionary = config_repo.get_item(str(iid))
		if bool(icfg.get("battle_usable", false)):
			var held: int = int(battle_inventory.get(str(iid), 0))
			var reserved: int = _count_reserved_item(str(iid))
			result.append({
				"item_id": str(iid),
				"name": str(icfg.get("name", iid)),
				"effect_type": str(icfg.get("effect_type", "heal_hp")),
				"description": str(icfg.get("description", "")),
				"held": held,
				"available": maxi(0, held - reserved)
			})
	return result


func _count_reserved_item(item_id: String) -> int:
	var n: int = 0
	for cmd in pending_commands.values():
		if str(cmd.item_id) == item_id:
			n += 1
	return n


func can_use_item(item_id: String) -> Dictionary:
	var icfg: Dictionary = config_repo.get_item(item_id)
	if icfg.is_empty() or not bool(icfg.get("battle_usable", false)):
		return {"ok": false, "reason": "該道具無法在戰鬥中使用"}
	var avail: int = int(battle_inventory.get(item_id, 0)) - _count_reserved_item(item_id)
	if avail <= 0:
		return {"ok": false, "reason": "道具庫存不足"}
	return {"ok": true, "reason": ""}


func get_turn_order_preview() -> Array:
	var ordered: Array = _get_sorted_living_units()
	var preview: Array = []
	for u in ordered:
		preview.append({
			"instance_id": u.instance_id,
			"name": u.name,
			"team": u.team,
			"speed": u.speed,
			"round_speed": snappedf(u.round_speed, 0.1),
			"is_boss": u.is_boss,
			"has_acted": bool(acted_this_round.get(u.instance_id, false))
		})
	return preview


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

	acted_this_round[actor.instance_id] = true

	# In-battle Consumable Item handling (deliberately bypasses seal/exhausted for tactical counterplay)
	if cmd.item_id != "":
		return _resolve_item_command(actor, cmd.item_id, cmd.target_id)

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
		elif cost_type == "sp":
			var sp_cost: int = actor.get_effective_sp_cost(int(ceil(cost_val)))
			actor.sp = maxi(0, actor.sp - sp_cost)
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
				var sp_gain: int = 0
				if t.is_alive():
					var ratio_sp: int = int(round(float(dmg) / maxf(1.0, float(t.max_hp)) * 75.0))
					sp_gain = t.add_sp(clampi(ratio_sp, 6, 45))
				events.append({
					"type": "damage",
					"actor_id": actor.instance_id,
					"target_id": t.instance_id,
					"target_name": t.name,
					"amount": dmg,
					"is_crit": bool(dmg_res["is_crit"]),
					"hit_index": h_idx + 1,
					"hp_after": t.hp,
					"max_hp": t.max_hp,
					"sp_gain": sp_gain,
					"sp_after": t.sp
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
		var do_cleanse: bool = bool(scfg.get("cleanse_debuffs", false))
		var pct_heal: float = float(scfg.get("heal_percent_max_hp", 0.0))
		for t in targets:
			if not t.is_alive():
				continue
			if do_cleanse:
				var removed: int = buff_system.cleanse_debuffs(t)
				if removed > 0:
					events.append({
						"type": "cleanse",
						"actor_id": actor.instance_id,
						"target_id": t.instance_id,
						"target_name": t.name,
						"removed": removed
					})
			var heal_amt: int = maxi(1, int(floor(float(t.max_hp) * pct_heal))) if pct_heal > 0.0 else resolver.compute_heal(actor, heal_mult, buff_system, rng)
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
			if t.control_immune or (t.is_boss and t.control_diminishing > 0.0 and t.control_resist_stack >= 2):
				events.append({
					"type": "seal_immune",
					"actor_id": actor.instance_id,
					"target_id": t.instance_id,
					"target_name": t.name
				})
				continue
			var raw_chance: float = resolver.compute_control_hit_chance(actor, t, base_hit_rate)
			var dim_penalty: float = float(t.control_resist_stack) * t.control_diminishing if t.is_boss else 0.0
			var hit_chance: float = clampf(raw_chance - dim_penalty, 0.05, 0.85)
			var landed: bool = rng.randf_unit() < hit_chance
			if landed and target_buff_id != "":
				if t.is_boss and t.control_diminishing > 0.0:
					t.control_resist_stack += 1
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


func _resolve_item_command(actor, item_id: String, preferred_target_id: String) -> Array:
	var events: Array = []
	var icfg: Dictionary = config_repo.get_item(item_id)
	var held: int = int(battle_inventory.get(item_id, 0))
	if icfg.is_empty() or not bool(icfg.get("battle_usable", false)) or held <= 0:
		events.append({
			"type": "action_blocked",
			"actor_id": actor.instance_id,
			"actor_name": actor.name,
			"reason": "道具不足"
		})
		return events

	# Resolve living ally target (fallback to lowest HP/MP ally if preferred died)
	var target = unit_map.get(preferred_target_id, null)
	if target == null or not target.is_alive() or target.team != actor.team:
		var allies: Array = get_living_units_by_team(actor.team)
		if allies.is_empty():
			return events
		target = allies[0]
		var eff_t: String = str(icfg.get("effect_type", "heal_hp"))
		for al in allies:
			if eff_t == "heal_mp":
				var cur_r: float = float(al.mp) / maxf(1.0, float(al.max_mp))
				var best_r: float = float(target.mp) / maxf(1.0, float(target.max_mp))
				if cur_r < best_r:
					target = al
			elif al.hp_ratio() < target.hp_ratio():
				target = al

	battle_inventory[item_id] = maxi(0, held - 1)
	consumed_items[item_id] = int(consumed_items.get(item_id, 0)) + 1

	var effect_type: String = str(icfg.get("effect_type", "heal_hp"))
	var flat_val: int = int(icfg.get("effect_flat", 300))
	var pct_val: float = float(icfg.get("effect_percent", 0.30))
	var item_name: String = str(icfg.get("name", item_id))

	events.append({
		"type": "action_start",
		"actor_id": actor.instance_id,
		"actor_name": actor.name,
		"skill_id": "__item__",
		"skill_name": "使用 %s" % item_name,
		"item_id": item_id,
		"is_reaction": false,
		"target_ids": [target.instance_id]
	})

	if effect_type == "heal_mp":
		var restore_mp: int = maxi(flat_val, int(floor(float(target.max_mp) * pct_val)))
		var before_mp: int = target.mp
		target.mp = mini(target.max_mp, target.mp + restore_mp)
		events.append({
			"type": "item_used",
			"actor_id": actor.instance_id,
			"actor_name": actor.name,
			"target_id": target.instance_id,
			"target_name": target.name,
			"item_id": item_id,
			"item_name": item_name,
			"effect_type": "heal_mp",
			"amount": target.mp - before_mp,
			"hp_after": target.hp,
			"mp_after": target.mp
		})
	else:
		var restore_hp: int = maxi(flat_val, int(floor(float(target.max_hp) * pct_val)))
		var before_hp: int = target.hp
		target.hp = mini(target.max_hp, target.hp + restore_hp)
		events.append({
			"type": "item_used",
			"actor_id": actor.instance_id,
			"actor_name": actor.name,
			"target_id": target.instance_id,
			"target_name": target.name,
			"item_id": item_id,
			"item_name": item_name,
			"effect_type": "heal_hp",
			"amount": target.hp - before_hp,
			"hp_after": target.hp,
			"mp_after": target.mp
		})
	return events


func start_encounter_by_id(p_encounter_id: String, seed_value: int = 1001, active_pet_data: Dictionary = {}, hero_states: Array = [], equipment_bag: Array = [], p_inventory: Dictionary = {}, player_formation_id: String = "form_none", cultivation_state: Dictionary = {}, party_ids: Array = []) -> Array:
	var p_ids: Array = party_ids.duplicate() if not party_ids.is_empty() else config_repo.get_default_player_party_ids()
	if not active_pet_data.is_empty() and not p_ids.has("pet_vanguard"):
		p_ids.append("pet_vanguard")
	var enc_cfg: Dictionary = config_repo.get_encounter(p_encounter_id)
	if enc_cfg.is_empty():
		return start_battle(
			p_ids,
			config_repo.get_default_enemy_party_ids(),
			seed_value,
			"drop_wild_patrol",
			0,
			active_pet_data,
			hero_states,
			equipment_bag,
			{},
			p_inventory,
			player_formation_id,
			"",
			cultivation_state
		)
	return start_battle(
		p_ids,
		enc_cfg.get("enemy_ids", config_repo.get_default_enemy_party_ids()),
		seed_value,
		str(enc_cfg.get("drop_table_id", "drop_wild_patrol")),
		0,
		active_pet_data,
		hero_states,
		equipment_bag,
		enc_cfg,
		p_inventory,
		player_formation_id,
		"",
		cultivation_state
	)


func start_tower_floor(floor_num: int, seed_value: int = 1001, active_pet_data: Dictionary = {}, hero_states: Array = [], equipment_bag: Array = [], p_inventory: Dictionary = {}, player_formation_id: String = "form_none", cultivation_state: Dictionary = {}, party_ids: Array = []) -> Array:
	var p_ids: Array = party_ids.duplicate() if not party_ids.is_empty() else config_repo.get_default_player_party_ids()
	if not active_pet_data.is_empty() and not p_ids.has("pet_vanguard"):
		p_ids.append("pet_vanguard")
	var floor_cfg: Dictionary = TowerSystem.build_floor_encounter(floor_num, config_repo)
	return start_battle(
		p_ids,
		floor_cfg.get("enemy_ids", config_repo.get_default_enemy_party_ids()),
		seed_value,
		str(floor_cfg.get("drop_table_id", "drop_wild_patrol")),
		0,
		active_pet_data,
		hero_states,
		equipment_bag,
		floor_cfg,
		p_inventory,
		player_formation_id,
		str(floor_cfg.get("formation_id", "form_none")),
		cultivation_state
	)
