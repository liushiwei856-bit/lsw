extends RefCounted

const BattleModels = preload("res://src/core/battle_models.gd")


static func compute_stats(pet_data: Dictionary, config_repo) -> Dictionary:
	var level: int = maxi(1, int(pet_data.get("level", 30)))
	var apt: Dictionary = pet_data.get("aptitudes", {})
	var atk_apt: float = maxf(100.0, float(apt.get("atk", 1200)))
	var def_apt: float = maxf(100.0, float(apt.get("def", 1100)))
	var hp_apt: float = maxf(500.0, float(apt.get("hp", 3500)))
	var mag_apt: float = maxf(100.0, float(apt.get("mag", 1800)))
	var spd_apt: float = maxf(100.0, float(apt.get("spd", 1200)))
	var growth: float = clampf(float(pet_data.get("growth", 1.20)), 0.80, 1.60)

	var base_hp: float = floor(140.0 + float(level) * (hp_apt * 0.0046 + growth * 12.0))
	var base_mp: float = floor(60.0 + float(level) * (mag_apt * 0.0024 + growth * 2.5))
	var base_patk: float = floor(38.0 + float(level) * (atk_apt * 0.0036 + growth * 2.2))
	var base_pdef: float = floor(24.0 + float(level) * (def_apt * 0.0026 + growth * 1.6))
	var base_matk: float = floor(32.0 + float(level) * (mag_apt * 0.0022 + growth * 1.8))
	var base_mdef: float = floor(22.0 + float(level) * (mag_apt * 0.0014 + def_apt * 0.0010 + growth * 1.2))
	var base_spd: float = floor(30.0 + float(level) * (spd_apt * 0.0022 + growth * 1.2))

	var hp_pct: float = 0.0
	var patk_pct: float = 0.0
	var pdef_pct: float = 0.0
	var matk_pct: float = 0.0
	var mdef_pct: float = 0.0
	var spd_pct: float = 0.0
	var crit_rate: float = 0.10

	var all_skills: Array = []
	for bsk in pet_data.get("bound_skills", []):
		all_skills.append(str(bsk))
	for sk in pet_data.get("skills", []):
		all_skills.append(str(sk))

	for sk_id in all_skills:
		var pcfg: Dictionary = config_repo.get_pet_passive(sk_id)
		if pcfg.is_empty():
			continue
		var bonus: Dictionary = pcfg.get("stat_bonus", {})
		hp_pct += float(bonus.get("hp_pct", 0.0))
		patk_pct += float(bonus.get("patk_pct", 0.0))
		pdef_pct += float(bonus.get("pdef_pct", 0.0))
		matk_pct += float(bonus.get("matk_pct", 0.0))
		mdef_pct += float(bonus.get("mdef_pct", 0.0))
		spd_pct += float(bonus.get("spd_pct", 0.0))
		crit_rate += float(bonus.get("crit_flat", 0.0))

	return {
		"level": level,
		"max_hp": maxi(1, int(floor(base_hp * (1.0 + hp_pct)))),
		"max_mp": maxi(0, int(floor(base_mp))),
		"patk": maxi(1, int(floor(base_patk * (1.0 + patk_pct)))),
		"pdef": maxi(0, int(floor(base_pdef * (1.0 + pdef_pct)))),
		"matk": maxi(1, int(floor(base_matk * (1.0 + matk_pct)))),
		"mdef": maxi(0, int(floor(base_mdef * (1.0 + mdef_pct)))),
		"speed": maxi(1, int(floor(base_spd * (1.0 + spd_pct)))),
		"crit_rate": clampf(crit_rate, 0.0, 0.95)
	}


static func extract_battle_active_skills(pet_data: Dictionary, config_repo) -> Array:
	var active: Array = ["sk_basic_attack"]
	var combined: Array = []
	for bsk in pet_data.get("bound_skills", []):
		combined.append(str(bsk))
	for sk in pet_data.get("skills", []):
		combined.append(str(sk))

	for sk_id in combined:
		if not config_repo.get_skill(sk_id).is_empty() and not active.has(sk_id):
			active.append(sk_id)

	if not active.has("sk_defend"):
		active.append("sk_defend")
	return active


static func to_unit_state(pet_data: Dictionary, config_repo, team_name: String = "player", slot: int = 4):
	var stats: Dictionary = compute_stats(pet_data, config_repo)
	var sp_id: String = str(pet_data.get("species_id", "pet_flame_beast"))
	var sp_cfg: Dictionary = config_repo.get_pet_species(sp_id)

	var template_like: Dictionary = {
		"id": str(pet_data.get("uid", sp_id)),
		"name": str(pet_data.get("name", sp_cfg.get("name", "召喚獸"))),
		"role": str(sp_cfg.get("role", "pet_striker")),
		"level": int(stats["level"]),
		"max_hp": int(stats["max_hp"]),
		"max_mp": int(stats["max_mp"]),
		"patk": int(stats["patk"]),
		"pdef": int(stats["pdef"]),
		"matk": int(stats["matk"]),
		"mdef": int(stats["mdef"]),
		"speed": int(stats["speed"]),
		"crit_rate": float(stats["crit_rate"]),
		"seal_hit": 10,
		"seal_resist": 12,
		"color_hex": str(sp_cfg.get("color_hex", "#e5c07b")),
		"skills": extract_battle_active_skills(pet_data, config_repo)
	}
	return BattleModels.UnitState.from_template(template_like, team_name, slot, 0)
