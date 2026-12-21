extends RefCounted

const PATH_BUFFS := "res://assets/data/buffs.json"
const PATH_SKILLS := "res://assets/data/skills.json"
const PATH_UNITS := "res://assets/data/units.json"
const PATH_DROPS := "res://assets/data/drops.json"
const PATH_PETS := "res://assets/data/pets.json"

var buffs: Dictionary = {}
var skills: Dictionary = {}
var units: Dictionary = {}
var items: Dictionary = {}
var drop_tables: Dictionary = {}
var pet_rules: Dictionary = {}
var pet_passives: Dictionary = {}
var pet_books: Dictionary = {}
var pet_species: Dictionary = {}
var is_loaded: bool = false
var validation_errors: Array = []


func load_all() -> bool:
	buffs.clear()
	skills.clear()
	units.clear()
	items.clear()
	drop_tables.clear()
	pet_rules.clear()
	pet_passives.clear()
	pet_books.clear()
	pet_species.clear()
	validation_errors.clear()
	is_loaded = false

	var buffs_json = _read_json_file(PATH_BUFFS)
	var skills_json = _read_json_file(PATH_SKILLS)
	var units_json = _read_json_file(PATH_UNITS)
	var drops_json = _read_json_file(PATH_DROPS)
	var pets_json = _read_json_file(PATH_PETS)

	if buffs_json == null or skills_json == null or units_json == null or drops_json == null or pets_json == null:
		return false

	for b in buffs_json.get("buffs", []):
		var bid: String = str(b.get("id", ""))
		if bid != "":
			buffs[bid] = b

	for s in skills_json.get("skills", []):
		var sid: String = str(s.get("id", ""))
		if sid != "":
			skills[sid] = s

	for u in units_json.get("units", []):
		var uid: String = str(u.get("id", ""))
		if uid != "":
			units[uid] = u

	for it in drops_json.get("items", []):
		var iid: String = str(it.get("id", ""))
		if iid != "":
			items[iid] = it

	for dt in drops_json.get("drop_tables", []):
		var did: String = str(dt.get("id", ""))
		if did != "":
			drop_tables[did] = dt

	pet_rules = pets_json.get("rules", {}).duplicate(true)

	for pp in pets_json.get("pet_passives", []):
		var ppid: String = str(pp.get("id", ""))
		if ppid != "":
			pet_passives[ppid] = pp

	for pb in pets_json.get("pet_books", []):
		var item_id: String = str(pb.get("item_id", ""))
		if item_id != "":
			pet_books[item_id] = pb

	for sp in pets_json.get("pet_species", []):
		var spid: String = str(sp.get("id", ""))
		if spid != "":
			pet_species[spid] = sp

	validation_errors = validate_foreign_keys()
	is_loaded = validation_errors.is_empty()
	return is_loaded


func _read_json_file(path: String):
	if not FileAccess.file_exists(path):
		validation_errors.append("Missing config file: %s" % path)
		return null
	var file = FileAccess.open(path, FileAccess.READ)
	if file == null:
		validation_errors.append("Cannot open config file: %s" % path)
		return null
	var text: String = file.get_as_text()
	file.close()
	var parsed = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		validation_errors.append("Invalid JSON root in: %s" % path)
		return null
	return parsed


func has_any_pet_skill(skill_id: String) -> bool:
	return skills.has(skill_id) or pet_passives.has(skill_id)


func get_pet_skill_display(skill_id: String) -> Dictionary:
	if skills.has(skill_id):
		var s: Dictionary = skills[skill_id]
		return {
			"id": skill_id,
			"name": str(s.get("name", skill_id)),
			"description": str(s.get("description", "")),
			"kind": "active"
		}
	if pet_passives.has(skill_id):
		var p: Dictionary = pet_passives[skill_id]
		return {
			"id": skill_id,
			"name": str(p.get("name", skill_id)),
			"description": str(p.get("description", "")),
			"kind": "passive"
		}
	return {"id": skill_id, "name": skill_id, "description": "", "kind": "unknown"}


func validate_foreign_keys() -> Array:
	var errors: Array = []

	for sid in skills.keys():
		var skill: Dictionary = skills[sid]
		var self_buff: String = str(skill.get("apply_self_buff", ""))
		if self_buff != "" and not buffs.has(self_buff):
			errors.append("Skill '%s' references missing self buff '%s'" % [sid, self_buff])
		var target_buff: String = str(skill.get("apply_target_buff", ""))
		if target_buff != "" and not buffs.has(target_buff):
			errors.append("Skill '%s' references missing target buff '%s'" % [sid, target_buff])

	for uid in units.keys():
		var unit: Dictionary = units[uid]
		var unit_skills: Array = unit.get("skills", [])
		for usid in unit_skills:
			if not skills.has(str(usid)):
				errors.append("Unit '%s' references missing skill '%s'" % [uid, str(usid)])

	for did in drop_tables.keys():
		var dt: Dictionary = drop_tables[did]
		var total_weight: int = 0
		for entry in dt.get("entries", []):
			var item_id: String = str(entry.get("item_id", ""))
			var w: int = int(entry.get("weight", 0))
			if not items.has(item_id):
				errors.append("DropTable '%s' references missing item '%s'" % [did, item_id])
			if w <= 0:
				errors.append("DropTable '%s' item '%s' has non-positive weight %d" % [did, item_id, w])
			total_weight += w
		if total_weight <= 0:
			errors.append("DropTable '%s' total weight must be positive" % did)

	# Validate pets.json foreign keys
	var wash_item: String = str(pet_rules.get("wash_cost_item_id", ""))
	if wash_item != "" and not items.has(wash_item):
		errors.append("Pet rules wash_cost_item_id '%s' missing in items" % wash_item)

	for b_item_id in pet_books.keys():
		var pb: Dictionary = pet_books[b_item_id]
		if not items.has(b_item_id):
			errors.append("PetBook item_id '%s' missing in items" % b_item_id)
		var sk_id: String = str(pb.get("skill_id", ""))
		if not has_any_pet_skill(sk_id):
			errors.append("PetBook '%s' references missing skill/passive '%s'" % [b_item_id, sk_id])

	for spid in pet_species.keys():
		var sp: Dictionary = pet_species[spid]
		for bsk in sp.get("bound_skills", []):
			if not has_any_pet_skill(str(bsk)):
				errors.append("PetSpecies '%s' references missing bound skill '%s'" % [spid, str(bsk)])
		for psk in sp.get("pool_skills", []):
			if not has_any_pet_skill(str(psk)):
				errors.append("PetSpecies '%s' references missing pool skill '%s'" % [spid, str(psk)])
		var w_total: int = 0
		for wc in sp.get("wash_skill_count_weights", []):
			w_total += int(wc.get("weight", 0))
		if w_total <= 0:
			errors.append("PetSpecies '%s' wash_skill_count_weights must sum to > 0" % spid)

	return errors


func get_buff(buff_id: String) -> Dictionary:
	return buffs.get(buff_id, {})


func get_skill(skill_id: String) -> Dictionary:
	return skills.get(skill_id, {})


func get_unit(unit_id: String) -> Dictionary:
	return units.get(unit_id, {})


func get_item(item_id: String) -> Dictionary:
	return items.get(item_id, {})


func get_drop_table(drop_id: String) -> Dictionary:
	return drop_tables.get(drop_id, {})


func get_pet_species(species_id: String) -> Dictionary:
	return pet_species.get(species_id, {})


func get_pet_passive(passive_id: String) -> Dictionary:
	return pet_passives.get(passive_id, {})


func get_pet_book(book_item_id: String) -> Dictionary:
	return pet_books.get(book_item_id, {})


func get_all_pet_species_ids() -> Array:
	var ids: Array = pet_species.keys()
	ids.sort()
	return ids


func get_all_pet_book_item_ids() -> Array:
	var ids: Array = pet_books.keys()
	ids.sort()
	return ids


func get_default_player_party_ids() -> Array:
	return ["hero_blade", "hero_mage", "hero_sealer", "hero_healer", "pet_vanguard"]


func get_default_enemy_party_ids() -> Array:
	return ["enemy_bandit_chief", "enemy_fox_mage", "enemy_shaman", "enemy_wolf", "enemy_guard"]
