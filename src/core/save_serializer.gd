extends RefCounted

const CURRENT_SCHEMA_VERSION := 11
const DungeonSystem = preload("res://src/core/dungeon_system.gd")
const TowerSystem = preload("res://src/core/tower_system.gd")
const GemSystem = preload("res://src/core/gem_system.gd")
const CultivationSystem = preload("res://src/core/cultivation_system.gd")
const QuestSystem = preload("res://src/core/quest_system.gd")


func create_default_save() -> Dictionary:
	var starter_bag: Array = _make_default_starter_equipment()
	return {
		"schema_version": CURRENT_SCHEMA_VERSION,
		"saved_at_utc": Time.get_datetime_string_from_system(true, true),
		"play_time_sec": 0,
		"player": {
			"name": "少俠",
			"level": 30,
			"exp": 0,
			"gold": 4000,
			"map_id": "map_changan_city",
			"pos_x": 1480.0,
			"pos_y": 1080.0,
			"repel_steps": 0
		},
		"party": ["hero_blade", "hero_mage", "hero_sealer", "hero_healer"],
		"heroes": _make_default_heroes(30, starter_bag),
		"equipment_bag": starter_bag,
		"quests": QuestSystem.create_default_quest_state(),
		"boss_first_clears": [],
		"opened_chests": [],
		"endgame": DungeonSystem.create_default_endgame_state(),
		"achievements": [],
		"formation": {"active_id": "form_heaven", "unlocked": ["form_none", "form_heaven", "form_bird", "form_dragon", "form_earth"]},
		"tower": TowerSystem.create_default_tower_state(),
		"gems": GemSystem.create_default_gem_bag(),
		"cultivation": CultivationSystem.create_default_cultivation_state(),
		"pets": [
			{
				"uid": "pet_starter_01",
				"species_id": "pet_flame_beast",
				"name": "赤焰靈獸",
				"level": 30,
				"aptitudes": {
					"atk": 1410,
					"def": 1210,
					"hp": 3880,
					"mag": 1820,
					"spd": 1290
				},
				"growth": 1.22,
				"bound_skills": ["ps_bound_flame"],
				"skills": ["sk_triple_slash", "ps_high_crit"],
				"wash_pity_counter": 0,
				"is_active_battle_pet": true,
				"generation": 1
			},
			{
				"uid": "pet_starter_02",
				"species_id": "pet_thunder_hawk",
				"name": "雷翼天鷹",
				"level": 30,
				"aptitudes": {
					"atk": 1120,
					"def": 1140,
					"hp": 3450,
					"mag": 2560,
					"spd": 1420
				},
				"growth": 1.23,
				"bound_skills": ["ps_bound_storm"],
				"skills": ["sk_storm_aoe", "ps_high_magic", "ps_high_swift"],
				"wash_pity_counter": 0,
				"is_active_battle_pet": false,
				"generation": 1
			}
		],
		"inventory": {
			"item_hp_pill": 3,
			"item_mp_pill": 2,
			"item_repel_incense": 3,
			"item_pet_dew": 12,
			"item_craft_iron": 12,
			"item_stat_reset": 2,
			"book_high_crit": 2,
			"book_high_vanguard": 2,
			"book_high_swift": 1,
			"book_high_fortitude": 1
		},
		"world_flags": {
			"battles_won": 0,
			"tutorial_seen": true,
			"total_washes": 0,
			"total_fusions": 0,
			"craft_pity_counter": 0,
			"total_crafts": 0
		}
	}


func _make_default_starter_equipment() -> Array:
	return [
		{
			"uid": "eq_starter_blade_wpn",
			"slot": "weapon",
			"tier": 30,
			"name": "玄鐵武器·破血 (Lv.30)",
			"white_stats": {"patk": 55, "matk": 25},
			"green_stats": {"str": 6},
			"blue_affix": "affix_stunt_blood_break",
			"socketed_gem": {},
			"is_high_tier": true
		},
		{
			"uid": "eq_starter_mage_neck",
			"slot": "necklace",
			"tier": 30,
			"name": "玄鐵項鍊·羅漢 (Lv.30)",
			"white_stats": {"matk": 49, "mdef": 29},
			"green_stats": {"mag": 6},
			"blue_affix": "affix_stunt_luohan",
			"socketed_gem": {},
			"is_high_tier": true
		},
		{
			"uid": "eq_starter_sealer_boots",
			"slot": "boots",
			"tier": 30,
			"name": "玄鐵鞋子·晶清 (Lv.30)",
			"white_stats": {"speed": 28, "mdef": 20},
			"green_stats": {"agi": 6},
			"blue_affix": "affix_stunt_crystal_cleanse",
			"socketed_gem": {},
			"is_high_tier": true
		},
		{
			"uid": "eq_starter_healer_armor",
			"slot": "armor",
			"tier": 30,
			"name": "玄鐵衣甲 (Lv.30)",
			"white_stats": {"pdef": 49, "max_hp": 85},
			"green_stats": {"con": 5, "end": 5},
			"blue_affix": "",
			"socketed_gem": {},
			"is_high_tier": false
		},
		{
			"uid": "eq_starter_healer_belt",
			"slot": "belt",
			"tier": 30,
			"name": "玄鐵憤怒腰帶 (Lv.30)",
			"white_stats": {"max_hp": 128, "pdef": 22},
			"green_stats": {"con": 4},
			"blue_affix": "affix_bulwark",
			"socketed_gem": {},
			"is_high_tier": true
		}
	]


func _make_default_heroes(level: int, starter_bag: Array) -> Array:
	var lv: int = maxi(1, level)
	return [
		{
			"unit_id": "hero_blade",
			"level": lv,
			"allocated": {"con": 0, "mag": 0, "str": lv * 4, "end": 0, "agi": lv * 1},
			"equipped": {"weapon": str(starter_bag[0]["uid"]), "helmet": "", "armor": "", "necklace": "", "belt": "", "boots": ""}
		},
		{
			"unit_id": "hero_mage",
			"level": lv,
			"allocated": {"con": 0, "mag": lv * 5, "str": 0, "end": 0, "agi": 0},
			"equipped": {"weapon": "", "helmet": "", "armor": "", "necklace": str(starter_bag[1]["uid"]), "belt": "", "boots": ""}
		},
		{
			"unit_id": "hero_sealer",
			"level": lv,
			"allocated": {"con": lv * 1, "mag": 0, "str": 0, "end": lv * 1, "agi": lv * 3},
			"equipped": {"weapon": "", "helmet": "", "armor": "", "necklace": "", "belt": "", "boots": str(starter_bag[2]["uid"])}
		},
		{
			"unit_id": "hero_healer",
			"level": lv,
			"allocated": {"con": lv * 2, "mag": 0, "str": 0, "end": lv * 2, "agi": lv * 1},
			"equipped": {"weapon": "", "helmet": "", "armor": str(starter_bag[3]["uid"]), "necklace": "", "belt": str(starter_bag[4]["uid"]), "boots": ""}
		},
		{
			"unit_id": "hero_lion",
			"level": lv,
			"allocated": {"con": lv * 1, "mag": 0, "str": lv * 4, "end": 0, "agi": 0},
			"equipped": {"weapon": "", "helmet": "", "armor": "", "necklace": "", "belt": "", "boots": ""}
		},
		{
			"unit_id": "hero_judge",
			"level": lv,
			"allocated": {"con": lv * 2, "mag": 0, "str": 0, "end": lv * 2, "agi": lv * 1},
			"equipped": {"weapon": "", "helmet": "", "armor": "", "necklace": "", "belt": "", "boots": ""}
		}
	]


func serialize(save_data: Dictionary) -> String:
	var payload: Dictionary = save_data.duplicate(true)
	payload["schema_version"] = CURRENT_SCHEMA_VERSION
	payload["saved_at_utc"] = Time.get_datetime_string_from_system(true, true)
	payload.erase("checksum")
	var canonical: String = JSON.stringify(payload, "", true)
	payload["checksum"] = canonical.sha256_text()
	return JSON.stringify(payload, "	", true)


func deserialize_and_migrate(raw_text: String) -> Dictionary:
	var parsed = JSON.parse_string(raw_text)
	if typeof(parsed) != TYPE_DICTIONARY:
		return {"ok": false, "error": "Invalid JSON format", "data": {}}

	var data: Dictionary = parsed
	if data.has("checksum"):
		var stored_checksum: String = str(data["checksum"])
		var verify_copy: Dictionary = data.duplicate(true)
		verify_copy.erase("checksum")
		var expected_checksum: String = JSON.stringify(verify_copy, "", true).sha256_text()
		if stored_checksum != expected_checksum:
			return {"ok": false, "error": "Checksum mismatch (corrupted or tampered save)", "data": {}}

	var version: int = int(data.get("schema_version", 1))
	if version > CURRENT_SCHEMA_VERSION:
		return {"ok": false, "error": "Unsupported future schema_version: %d" % version, "data": {}}

	var migrated: Dictionary = _migrate_pipeline(data, version)
	return {"ok": true, "error": "", "data": migrated, "migrated_from": version}


func _migrate_pipeline(data: Dictionary, from_version: int) -> Dictionary:
	var current: Dictionary = data.duplicate(true)
	var v: int = from_version
	while v < CURRENT_SCHEMA_VERSION:
		if v == 1:
			current = _migrate_v1_to_v2(current)
		elif v == 2:
			current = _migrate_v2_to_v3(current)
		elif v == 3:
			current = _migrate_v3_to_v4(current)
		elif v == 4:
			current = _migrate_v4_to_v5(current)
		elif v == 5:
			current = _migrate_v5_to_v6(current)
		elif v == 6:
			current = _migrate_v6_to_v7(current)
		elif v == 7:
			current = _migrate_v7_to_v8(current)
		elif v == 8:
			current = _migrate_v8_to_v9(current)
		elif v == 9:
			current = _migrate_v9_to_v10(current)
		elif v == 10:
			current = _migrate_v10_to_v11(current)
		v += 1
	current["schema_version"] = CURRENT_SCHEMA_VERSION
	return current


func _migrate_v1_to_v2(v1_data: Dictionary) -> Dictionary:
	var defaults: Dictionary = create_default_save()
	var out: Dictionary = v1_data.duplicate(true)
	if not out.has("play_time_sec"):
		out["play_time_sec"] = 0
	if not out.has("player") or typeof(out["player"]) != TYPE_DICTIONARY:
		out["player"] = defaults["player"].duplicate(true)
	else:
		for k in defaults["player"].keys():
			if not out["player"].has(k):
				out["player"][k] = defaults["player"][k]
	if not out.has("party"):
		out["party"] = defaults["party"].duplicate(true)
	if not out.has("pets"):
		out["pets"] = defaults["pets"].duplicate(true)
	if not out.has("inventory"):
		out["inventory"] = defaults["inventory"].duplicate(true)
	if not out.has("world_flags"):
		out["world_flags"] = defaults["world_flags"].duplicate(true)
	out["schema_version"] = 2
	return out


func _migrate_v2_to_v3(v2_data: Dictionary) -> Dictionary:
	var out: Dictionary = v2_data.duplicate(true)
	var old_pets: Array = out.get("pets", [])
	var new_pets: Array = []
	var has_active: bool = false

	for idx in range(old_pets.size()):
		var p = old_pets[idx]
		if typeof(p) != TYPE_DICTIONARY:
			continue
		if p.has("species_id") and p.has("aptitudes"):
			var copy_p: Dictionary = p.duplicate(true)
			if not copy_p.has("uid"):
				copy_p["uid"] = "pet_migrated_%d" % idx
			if not copy_p.has("bound_skills"):
				copy_p["bound_skills"] = ["ps_bound_flame"]
			if not copy_p.has("wash_pity_counter"):
				copy_p["wash_pity_counter"] = 0
			if not copy_p.has("generation"):
				copy_p["generation"] = 1
			if bool(copy_p.get("is_active_battle_pet", false)):
				has_active = true
			new_pets.append(copy_p)
		else:
			var legacy_atk: int = int(p.get("aptitude_atk", 1400))
			var legacy_growth: float = float(p.get("growth", 1.22))
			var cleaned_skills: Array = []
			for sk in p.get("skills", []):
				var sid: String = str(sk)
				if sid != "sk_basic_attack" and sid != "sk_defend" and not cleaned_skills.has(sid):
					cleaned_skills.append(sid)
			if cleaned_skills.is_empty():
				cleaned_skills = ["sk_triple_slash", "ps_high_crit"]
			new_pets.append({
				"uid": "pet_migrated_%d" % idx,
				"species_id": "pet_flame_beast",
				"name": str(p.get("name", "赤焰靈獸")),
				"level": int(out.get("player", {}).get("level", 30)),
				"aptitudes": {
					"atk": legacy_atk,
					"def": 1200,
					"hp": 3800,
					"mag": 1800,
					"spd": 1280
				},
				"growth": legacy_growth,
				"bound_skills": ["ps_bound_flame"],
				"skills": cleaned_skills,
				"wash_pity_counter": 0,
				"is_active_battle_pet": idx == 0,
				"generation": 1
			})
			if idx == 0:
				has_active = true

	if new_pets.is_empty():
		new_pets = create_default_save()["pets"].duplicate(true)
	elif not has_active:
		new_pets[0]["is_active_battle_pet"] = true

	out["pets"] = new_pets
	var flags: Dictionary = out.get("world_flags", {})
	if not flags.has("total_washes"):
		flags["total_washes"] = 0
	if not flags.has("total_fusions"):
		flags["total_fusions"] = 0
	out["world_flags"] = flags
	var inv: Dictionary = out.get("inventory", {})
	if not inv.has("item_pet_dew"):
		inv["item_pet_dew"] = 5
	out["inventory"] = inv
	out["schema_version"] = 3
	return out


func _migrate_v3_to_v4(v3_data: Dictionary) -> Dictionary:
	var out: Dictionary = v3_data.duplicate(true)
	var player_lv: int = maxi(1, int(out.get("player", {}).get("level", 30)))

	if not out.has("equipment_bag") or typeof(out["equipment_bag"]) != TYPE_ARRAY:
		out["equipment_bag"] = _make_default_starter_equipment()

	if not out.has("heroes") or typeof(out["heroes"]) != TYPE_ARRAY or out["heroes"].is_empty():
		var bag_ref: Array = out["equipment_bag"]
		if bag_ref.size() < 4:
			var starters: Array = _make_default_starter_equipment()
			for st in starters:
				bag_ref.append(st)
		out["heroes"] = _make_default_heroes(player_lv, out["equipment_bag"])

	var inv: Dictionary = out.get("inventory", {})
	if not inv.has("item_craft_iron"):
		inv["item_craft_iron"] = 10
	if not inv.has("item_stat_reset"):
		inv["item_stat_reset"] = 2
	out["inventory"] = inv

	var flags: Dictionary = out.get("world_flags", {})
	if not flags.has("craft_pity_counter"):
		flags["craft_pity_counter"] = 0
	if not flags.has("total_crafts"):
		flags["total_crafts"] = 0
	out["world_flags"] = flags

	out["schema_version"] = 4
	return out


func _migrate_v4_to_v5(v4_data: Dictionary) -> Dictionary:
	var out: Dictionary = v4_data.duplicate(true)
	if not out.has("quests") or typeof(out["quests"]) != TYPE_DICTIONARY:
		out["quests"] = QuestSystem.create_default_quest_state()
	if not out.has("boss_first_clears") or typeof(out["boss_first_clears"]) != TYPE_ARRAY:
		out["boss_first_clears"] = []
	var p: Dictionary = out.get("player", {})
	if str(p.get("map_id", "")) == "":
		p["map_id"] = "map_changan_city"
		p["pos_x"] = 960.0
		p["pos_y"] = 620.0
	out["player"] = p
	out["schema_version"] = 5
	return out


func _migrate_v5_to_v6(v5_data: Dictionary) -> Dictionary:
	var out: Dictionary = v5_data.duplicate(true)
	if not out.has("formation") or typeof(out["formation"]) != TYPE_DICTIONARY:
		out["formation"] = {
			"active_id": "form_heaven",
			"unlocked": ["form_none", "form_heaven", "form_bird", "form_dragon", "form_earth"]
		}
	if not out.has("tower") or typeof(out["tower"]) != TYPE_DICTIONARY:
		out["tower"] = TowerSystem.create_default_tower_state()
	out["schema_version"] = 6
	return out


func _migrate_v6_to_v7(v6_data: Dictionary) -> Dictionary:
	var out: Dictionary = v6_data.duplicate(true)
	if not out.has("gems") or typeof(out["gems"]) != TYPE_DICTIONARY:
		out["gems"] = GemSystem.create_default_gem_bag()
	if not out.has("cultivation") or typeof(out["cultivation"]) != TYPE_DICTIONARY:
		out["cultivation"] = CultivationSystem.create_default_cultivation_state()
	var bag: Array = out.get("equipment_bag", [])
	for it in bag:
		if typeof(it) == TYPE_DICTIONARY and not it.has("socketed_gem"):
			it["socketed_gem"] = {}
	out["schema_version"] = 7
	return out


func _migrate_v7_to_v8(v7_data: Dictionary) -> Dictionary:
	var out: Dictionary = v7_data.duplicate(true)
	var lv: int = maxi(1, int(out.get("player", {}).get("level", 30)))
	var heroes: Array = out.get("heroes", [])
	var owned: Dictionary = {}
	for h in heroes:
		if typeof(h) == TYPE_DICTIONARY and h.has("unit_id"):
			owned[str(h["unit_id"])] = true
	if not owned.has("hero_lion"):
		heroes.append({
			"unit_id": "hero_lion",
			"level": lv,
			"allocated": {"con": lv * 1, "mag": 0, "str": lv * 4, "end": 0, "agi": 0},
			"equipped": {"weapon": "", "helmet": "", "armor": "", "necklace": "", "belt": "", "boots": ""}
		})
	if not owned.has("hero_judge"):
		heroes.append({
			"unit_id": "hero_judge",
			"level": lv,
			"allocated": {"con": lv * 2, "mag": 0, "str": 0, "end": lv * 2, "agi": lv * 1},
			"equipped": {"weapon": "", "helmet": "", "armor": "", "necklace": "", "belt": "", "boots": ""}
		})
	out["heroes"] = heroes
	var party: Array = out.get("party", [])
	if party.is_empty():
		out["party"] = ["hero_blade", "hero_mage", "hero_sealer", "hero_healer"]
	out["schema_version"] = 8
	return out


func _migrate_v8_to_v9(v8_data: Dictionary) -> Dictionary:
	var out: Dictionary = v8_data.duplicate(true)
	if not out.has("opened_chests") or typeof(out["opened_chests"]) != TYPE_ARRAY:
		out["opened_chests"] = []
	out["schema_version"] = 9
	return out


func _migrate_v9_to_v10(v9_data: Dictionary) -> Dictionary:
	var out: Dictionary = v9_data.duplicate(true)
	if not out.has("endgame") or typeof(out["endgame"]) != TYPE_DICTIONARY:
		out["endgame"] = DungeonSystem.create_default_endgame_state()
	if not out.has("achievements") or typeof(out["achievements"]) != TYPE_ARRAY:
		out["achievements"] = []
	out["schema_version"] = 10
	return out


func _migrate_v10_to_v11(v10_data: Dictionary) -> Dictionary:
	var out: Dictionary = v10_data.duplicate(true)
	if out.has("player") and typeof(out["player"]) == TYPE_DICTIONARY:
		if not out["player"].has("repel_steps"):
			out["player"]["repel_steps"] = 0
	if out.has("inventory") and typeof(out["inventory"]) == TYPE_DICTIONARY:
		if not out["inventory"].has("item_repel_incense"):
			out["inventory"]["item_repel_incense"] = 3
	out["schema_version"] = 11
	return out
