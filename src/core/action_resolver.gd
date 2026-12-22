extends RefCounted

# 減法保底傷害模型參數（全專案統一 floor 取整）
const DEF_FACTOR_PHYSICAL := 0.75
const DEF_FACTOR_MAGIC := 0.65
const MIN_DAMAGE_RATIO := 0.12
const CRIT_MULTIPLIER := 1.65
const VARIANCE_MIN := 0.95
const VARIANCE_MAX := 1.05

# 封印/控制機率上下限
const SEAL_SCALE := 0.012
const SEAL_MIN_CHANCE := 0.05
const SEAL_MAX_CHANCE := 0.85


func compute_damage(caster, target, skill_mult: float, category: String, buff_system, rng) -> Dictionary:
	var atk: float = buff_system.get_effective_stat(caster, "patk") if category == "physical" else buff_system.get_effective_stat(caster, "matk")
	var def_val: float = buff_system.get_effective_stat(target, "pdef") if category == "physical" else buff_system.get_effective_stat(target, "mdef")
	var def_factor: float = DEF_FACTOR_PHYSICAL if category == "physical" else DEF_FACTOR_MAGIC

	var raw_damage: float = maxf(atk * skill_mult - def_val * def_factor, atk * MIN_DAMAGE_RATIO)
	var is_crit: bool = rng.randf_unit() < caster.crit_rate
	var crit_mult: float = CRIT_MULTIPLIER if is_crit else 1.0
	var mitigation_mult: float = buff_system.get_damage_taken_multiplier(target)
	if category == "magic":
		mitigation_mult *= buff_system.get_magic_damage_taken_multiplier(target)
	var variance: float = rng.randf_between(VARIANCE_MIN, VARIANCE_MAX)

	var form_mult: float = clampf(float(caster.formation_dmg_mult) * float(target.formation_taken_mult), 0.30, 2.50)
	var target_cult_mit: float = float(target.cult_phys_taken_mult) if category == "physical" else float(target.cult_magic_taken_mult)
	var cult_mult: float = clampf(float(caster.cult_dmg_mult) * target_cult_mit, 0.35, 2.50)
	var final_val: int = maxi(1, int(floor(raw_damage * crit_mult * form_mult * cult_mult * mitigation_mult * variance)))
	return {
		"damage": final_val,
		"is_crit": is_crit
	}


func compute_heal(caster, skill_mult: float, buff_system, rng) -> int:
	var matk: float = buff_system.get_effective_stat(caster, "matk")
	var variance: float = rng.randf_between(0.96, 1.04)
	return maxi(1, int(floor((matk * 1.15 + float(caster.level) * 3.0) * skill_mult * variance)))


func compute_control_hit_chance(caster, target, base_rate: float) -> float:
	var diff: float = float(caster.seal_hit - target.seal_resist)
	return clampf(base_rate + diff * SEAL_SCALE, SEAL_MIN_CHANCE, SEAL_MAX_CHANCE)
