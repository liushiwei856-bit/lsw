extends RefCounted


class BuffInstance extends RefCounted:
	var buff_id: String = ""
	var name: String = ""
	var buff_type: String = "buff"
	var remaining_turns: int = 1
	var stacks: int = 1
	var dispelable: bool = true
	var blocks_actions: Array = []
	var stat_modifiers: Array = []
	var dot_percent_max_hp: float = 0.0
	var hot_percent_max_hp: float = 0.0
	var counter_chance: float = 0.0
	var damage_taken_mult: float = 1.0
	var magic_damage_taken_mult: float = 1.0

	static func from_config(cfg: Dictionary) -> BuffInstance:
		var inst = BuffInstance.new()
		inst.buff_id = str(cfg.get("id", ""))
		inst.name = str(cfg.get("name", inst.buff_id))
		inst.buff_type = str(cfg.get("type", "buff"))
		inst.remaining_turns = maxi(1, int(cfg.get("duration_turns", 1)))
		inst.stacks = 1
		inst.dispelable = bool(cfg.get("dispelable", true))
		inst.blocks_actions = cfg.get("blocks_actions", []).duplicate()
		inst.stat_modifiers = cfg.get("stat_modifiers", []).duplicate(true)
		inst.dot_percent_max_hp = float(cfg.get("dot_percent_max_hp", 0.0))
		inst.hot_percent_max_hp = float(cfg.get("hot_percent_max_hp", 0.0))
		inst.counter_chance = float(cfg.get("counter_chance", 0.0))
		inst.damage_taken_mult = float(cfg.get("damage_taken_mult", 1.0))
		inst.magic_damage_taken_mult = float(cfg.get("magic_damage_taken_mult", 1.0))
		return inst


class UnitState extends RefCounted:
	var instance_id: String = ""
	var template_id: String = ""
	var name: String = ""
	var role: String = ""
	var team: String = "player" # "player" or "enemy"
	var slot_index: int = 0
	var level: int = 1
	var max_hp: int = 100
	var hp: int = 100
	var max_mp: int = 50
	var mp: int = 50
	var patk: int = 50
	var pdef: int = 30
	var matk: int = 50
	var mdef: int = 30
	var speed: int = 100
	var crit_rate: float = 0.1
	var seal_hit: int = 10
	var seal_resist: int = 10
	var color_hex: String = "#ffffff"
	var skills: Array = []
	var cooldowns: Dictionary = {}
	var buffs: Array = []
	var round_speed: float = 0.0
	var is_boss: bool = false
	var control_immune: bool = false
	var control_diminishing: float = 0.0
	var control_resist_stack: int = 0
	var formation_dmg_mult: float = 1.0
	var formation_taken_mult: float = 1.0
	var cult_dmg_mult: float = 1.0
	var cult_phys_taken_mult: float = 1.0
	var cult_magic_taken_mult: float = 1.0
	var max_sp: int = 150
	var sp: int = 50
	var rage_cost_mult: float = 1.0
	var stunts: Array = []

	static func from_template(cfg: Dictionary, team_name: String, slot: int, level_bonus: int = 0) -> UnitState:
		var u = UnitState.new()
		u.template_id = str(cfg.get("id", "unknown"))
		u.team = team_name
		u.slot_index = slot
		u.instance_id = "%s_%d_%s" % [team_name, slot, u.template_id]
		u.name = str(cfg.get("name", u.template_id))
		u.role = str(cfg.get("role", "fighter"))
		u.is_boss = bool(cfg.get("is_boss", false))
		u.level = int(cfg.get("level", 1)) + level_bonus
		var scale: float = 1.0 + float(level_bonus) * 0.04
		u.max_hp = maxi(1, int(floor(float(cfg.get("max_hp", 100)) * scale)))
		u.hp = u.max_hp
		u.max_mp = maxi(0, int(floor(float(cfg.get("max_mp", 50)) * scale)))
		u.mp = u.max_mp
		u.patk = maxi(1, int(floor(float(cfg.get("patk", 50)) * scale)))
		u.pdef = maxi(0, int(floor(float(cfg.get("pdef", 30)) * scale)))
		u.matk = maxi(1, int(floor(float(cfg.get("matk", 50)) * scale)))
		u.mdef = maxi(0, int(floor(float(cfg.get("mdef", 30)) * scale)))
		u.speed = maxi(1, int(floor(float(cfg.get("speed", 100)) * (1.0 + float(level_bonus) * 0.01))))
		u.crit_rate = clampf(float(cfg.get("crit_rate", 0.1)), 0.0, 0.95)
		u.seal_hit = int(cfg.get("seal_hit", 10))
		u.seal_resist = int(cfg.get("seal_resist", 10))
		u.color_hex = str(cfg.get("color_hex", "#cccccc"))
		u.skills = cfg.get("skills", ["sk_basic_attack", "sk_defend"]).duplicate()
		u.cooldowns = {}
		u.buffs = []
		return u

	func add_sp(amount: int) -> int:
		var before: int = sp
		sp = clampi(sp + amount, 0, max_sp)
		return sp - before

	func get_effective_sp_cost(base_cost: int) -> int:
		return maxi(1, int(floor(float(base_cost) * rage_cost_mult)))

	func is_alive() -> bool:
		return hp > 0

	func hp_ratio() -> float:
		if max_hp <= 0:
			return 0.0
		return float(hp) / float(max_hp)


class BattleCommand extends RefCounted:
	var actor_id: String = ""
	var skill_id: String = "sk_basic_attack"
	var target_id: String = ""
	var item_id: String = ""
	var is_escape: bool = false
	var is_reaction: bool = false
	var recursion_depth: int = 0

	static func make(actor: String, skill: String, target: String = "", escape_flag: bool = false, reaction: bool = false, depth: int = 0) -> BattleCommand:
		var cmd = BattleCommand.new()
		cmd.actor_id = actor
		cmd.skill_id = skill
		cmd.target_id = target
		cmd.is_escape = escape_flag
		cmd.is_reaction = reaction
		cmd.recursion_depth = depth
		return cmd

	static func make_item(actor: String, p_item_id: String, target: String = "") -> BattleCommand:
		var cmd = BattleCommand.new()
		cmd.actor_id = actor
		cmd.skill_id = ""
		cmd.item_id = p_item_id
		cmd.target_id = target
		cmd.is_escape = false
		cmd.is_reaction = false
		cmd.recursion_depth = 0
		return cmd
