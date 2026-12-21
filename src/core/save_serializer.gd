extends RefCounted

const CURRENT_SCHEMA_VERSION := 3


func create_default_save() -> Dictionary:
	return {
		"schema_version": CURRENT_SCHEMA_VERSION,
		"saved_at_utc": Time.get_datetime_string_from_system(true, true),
		"play_time_sec": 0,
		"player": {
			"name": "少俠",
			"level": 30,
			"exp": 0,
			"gold": 2500,
			"map_id": "map_changan_outskirts",
			"pos_x": 420.0,
			"pos_y": 540.0
		},
		"party": ["hero_blade", "hero_mage", "hero_sealer", "hero_healer"],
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
			"item_pet_dew": 12,
			"book_high_crit": 2,
			"book_high_vanguard": 2,
			"book_high_swift": 1,
			"book_high_fortitude": 1
		},
		"world_flags": {
			"battles_won": 0,
			"tutorial_seen": true,
			"total_washes": 0,
			"total_fusions": 0
		}
	}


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
			# Convert M1 legacy pet format into M2 v3 structured PetInstance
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
