extends RefCounted

# 純邏輯層 5v5 陣法相剋與站位加成引擎（零場景節點依賴）
# 支援天覆陣、鳥翔陣、龍飛陣、地載陣與普通陣：完美閉環大克（天>地>龍>鳥>天 +/-10%）與小克普通陣（+/-5%）


static func evaluate_matchup(player_form_id: String, enemy_form_id: String, config_repo) -> Dictionary:
	var p_cfg: Dictionary = config_repo.get_formation(player_form_id)
	var e_cfg: Dictionary = config_repo.get_formation(enemy_form_id)
	var p_id: String = str(p_cfg.get("id", "form_none"))
	var e_id: String = str(e_cfg.get("id", "form_none"))
	var p_name: String = str(p_cfg.get("name", "普通陣"))
	var e_name: String = str(e_cfg.get("name", "普通陣"))

	var rules: Dictionary = config_repo.formation_rules
	var maj_atk: float = float(rules.get("major_counter_atk_bonus", 0.10))
	var maj_def: float = float(rules.get("major_counter_def_penalty", -0.10))
	var min_atk: float = float(rules.get("minor_counter_atk_bonus", 0.05))
	var min_def: float = float(rules.get("minor_counter_def_penalty", -0.05))

	var relation: String = "neutral"
	var player_dmg_mult: float = 1.0
	var enemy_dmg_mult: float = 1.0
	var summary: String = "陣法平勢：我方【%s】對陣敵方【%s】" % [p_name, e_name]

	if p_cfg.get("major_counters", []).has(e_id):
		relation = "player_major"
		player_dmg_mult = 1.0 + maj_atk
		enemy_dmg_mult = maxf(0.5, 1.0 + maj_def)
		summary = "【陣法大克】我方%s 大克 敵方%s（我方傷害 +%d%% / 敵方 -%d%%）" % [p_name, e_name, int(round(maj_atk * 100.0)), int(round(absf(maj_def) * 100.0))]
	elif e_cfg.get("major_counters", []).has(p_id):
		relation = "enemy_major"
		player_dmg_mult = maxf(0.5, 1.0 + maj_def)
		enemy_dmg_mult = 1.0 + maj_atk
		summary = "【陣法被大克】敵方%s 大克 我方%s（我方傷害 -%d%% / 敵方 +%d%%）" % [e_name, p_name, int(round(absf(maj_def) * 100.0)), int(round(maj_atk * 100.0))]
	elif p_cfg.get("minor_counters", []).has(e_id):
		relation = "player_minor"
		player_dmg_mult = 1.0 + min_atk
		enemy_dmg_mult = maxf(0.5, 1.0 + min_def)
		summary = "【陣法小克】我方%s 小克 敵方%s（我方傷害 +%d%% / 敵方 -%d%%）" % [p_name, e_name, int(round(min_atk * 100.0)), int(round(absf(min_def) * 100.0))]
	elif e_cfg.get("minor_counters", []).has(p_id):
		relation = "enemy_minor"
		player_dmg_mult = maxf(0.5, 1.0 + min_def)
		enemy_dmg_mult = 1.0 + min_atk
		summary = "【陣法被小克】敵方%s 小克 我方%s（我方傷害 -%d%% / 敵方 +%d%%）" % [e_name, p_name, int(round(absf(min_def) * 100.0)), int(round(min_atk * 100.0))]

	return {
		"relation": relation,
		"player_formation_id": p_id,
		"enemy_formation_id": e_id,
		"player_formation_name": p_name,
		"enemy_formation_name": e_name,
		"player_dmg_mult": player_dmg_mult,
		"enemy_dmg_mult": enemy_dmg_mult,
		"summary": summary
	}


static func get_slot_bonus(formation_id: String, slot_index: int, config_repo) -> Dictionary:
	var fcfg: Dictionary = config_repo.get_formation(formation_id)
	var slots: Array = fcfg.get("slots", [])
	if slots.is_empty():
		return {}
	var idx: int = clampi(slot_index, 0, slots.size() - 1)
	return slots[idx]


static func apply_formation_to_unit(unit, formation_id: String, matchup_dmg_mult: float, config_repo) -> void:
	if unit == null:
		return
	var sb: Dictionary = get_slot_bonus(formation_id, unit.slot_index, config_repo)
	var patk_pct: float = float(sb.get("patk_pct", 0.0))
	var matk_pct: float = float(sb.get("matk_pct", 0.0))
	var pdef_pct: float = float(sb.get("pdef_pct", 0.0))
	var mdef_pct: float = float(sb.get("mdef_pct", 0.0))
	var spd_pct: float = float(sb.get("spd_pct", 0.0))
	var dmg_pct: float = float(sb.get("dmg_pct", 0.0))
	var taken_pct: float = float(sb.get("dmg_taken_pct", 0.0))

	unit.patk = maxi(1, int(floor(float(unit.patk) * maxf(0.2, 1.0 + patk_pct))))
	unit.matk = maxi(1, int(floor(float(unit.matk) * maxf(0.2, 1.0 + matk_pct))))
	unit.pdef = maxi(0, int(floor(float(unit.pdef) * maxf(0.2, 1.0 + pdef_pct))))
	unit.mdef = maxi(0, int(floor(float(unit.mdef) * maxf(0.2, 1.0 + mdef_pct))))
	unit.speed = maxi(1, int(floor(float(unit.speed) * maxf(0.2, 1.0 + spd_pct))))

	unit.formation_dmg_mult = clampf((1.0 + dmg_pct) * matchup_dmg_mult, 0.50, 2.00)
	unit.formation_taken_mult = clampf(1.0 + taken_pct, 0.40, 1.60)
