extends RefCounted

const PATH_BUFFS := "res://assets/data/buffs.json"
const PATH_SKILLS := "res://assets/data/skills.json"
const PATH_UNITS := "res://assets/data/units.json"
const PATH_DROPS := "res://assets/data/drops.json"
const PATH_PETS := "res://assets/data/pets.json"
const PATH_CLASSES := "res://assets/data/classes.json"
const PATH_EQUIPMENT := "res://assets/data/equipment.json"
const PATH_ENCOUNTERS := "res://assets/data/encounters.json"
const PATH_MAPS := "res://assets/data/maps.json"
const PATH_QUESTS := "res://assets/data/quests.json"
const PATH_FORMATIONS := "res://assets/data/formations.json"
const PATH_TOWER := "res://assets/data/tower.json"
const PATH_GEMS := "res://assets/data/gems.json"
const PATH_CULTIVATION := "res://assets/data/cultivation.json"
const PATH_WORLD_EVENTS := "res://assets/data/world_events.json"
const PATH_DUNGEONS := "res://assets/data/dungeons.json"
const PATH_ACHIEVEMENTS := "res://assets/data/achievements.json"

var buffs: Dictionary = {}
var skills: Dictionary = {}
var units: Dictionary = {}
var items: Dictionary = {}
var drop_tables: Dictionary = {}
var pet_rules: Dictionary = {}
var pet_passives: Dictionary = {}
var pet_books: Dictionary = {}
var pet_species: Dictionary = {}
var class_rules: Dictionary = {}
var hero_classes: Dictionary = {}
var equipment_rules: Dictionary = {}
var equipment_slots: Dictionary = {}
var equipment_tiers: Dictionary = {}
var blue_affixes: Dictionary = {}
var encounters: Dictionary = {}
var maps: Dictionary = {}
var npcs: Dictionary = {}
var default_map_id: String = "map_changan_city"
var quests: Dictionary = {}
var formation_rules: Dictionary = {}
var formations: Dictionary = {}
var default_formation_id: String = "form_none"
var tower_config: Dictionary = {}
var gem_rules: Dictionary = {}
var gems: Dictionary = {}
var cultivation_rules: Dictionary = {}
var cultivation_tracks: Dictionary = {}
var chests: Dictionary = {}
var story_dungeons: Dictionary = {}
var earthly_stars: Dictionary = {}
var achievements: Dictionary = {}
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
	class_rules.clear()
	hero_classes.clear()
	equipment_rules.clear()
	equipment_slots.clear()
	equipment_tiers.clear()
	blue_affixes.clear()
	encounters.clear()
	maps.clear()
	npcs.clear()
	quests.clear()
	formation_rules.clear()
	formations.clear()
	tower_config.clear()
	gem_rules.clear()
	gems.clear()
	cultivation_rules.clear()
	cultivation_tracks.clear()
	chests.clear()
	story_dungeons.clear()
	earthly_stars.clear()
	achievements.clear()
	validation_errors.clear()
	is_loaded = false

	var buffs_json = _read_json_file(PATH_BUFFS)
	var skills_json = _read_json_file(PATH_SKILLS)
	var units_json = _read_json_file(PATH_UNITS)
	var drops_json = _read_json_file(PATH_DROPS)
	var pets_json = _read_json_file(PATH_PETS)
	var classes_json = _read_json_file(PATH_CLASSES)
	var equip_json = _read_json_file(PATH_EQUIPMENT)
	var enc_json = _read_json_file(PATH_ENCOUNTERS)
	var maps_json = _read_json_file(PATH_MAPS)
	var quests_json = _read_json_file(PATH_QUESTS)
	var form_json = _read_json_file(PATH_FORMATIONS)
	var tower_json = _read_json_file(PATH_TOWER)
	var gems_json = _read_json_file(PATH_GEMS)
	var cult_json = _read_json_file(PATH_CULTIVATION)
	var world_json = _read_json_file(PATH_WORLD_EVENTS)
	var dung_json = _read_json_file(PATH_DUNGEONS)
	var ach_json = _read_json_file(PATH_ACHIEVEMENTS)

	if buffs_json == null or skills_json == null or units_json == null or drops_json == null or pets_json == null or classes_json == null or equip_json == null or enc_json == null or maps_json == null or quests_json == null or form_json == null or tower_json == null or gems_json == null or cult_json == null or world_json == null or dung_json == null or ach_json == null:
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

	class_rules = classes_json.get("rules", {}).duplicate(true)
	for hc in classes_json.get("classes", []):
		var cid: String = str(hc.get("unit_id", ""))
		if cid != "":
			hero_classes[cid] = hc

	equipment_rules = equip_json.get("rules", {}).duplicate(true)
	for sl in equip_json.get("slots", []):
		var slid: String = str(sl.get("id", ""))
		if slid != "":
			equipment_slots[slid] = sl
	for tr in equip_json.get("tiers", []):
		var lv: int = int(tr.get("level", 0))
		if lv > 0:
			equipment_tiers[lv] = tr
	for af in equip_json.get("blue_affixes", []):
		var afid: String = str(af.get("id", ""))
		if afid != "":
			blue_affixes[afid] = af

	for enc in enc_json.get("encounters", []):
		var eid: String = str(enc.get("id", ""))
		if eid != "":
			encounters[eid] = enc

	default_map_id = str(maps_json.get("default_map_id", "map_changan_city"))
	for m in maps_json.get("maps", []):
		var mid: String = str(m.get("id", ""))
		if mid != "":
			maps[mid] = m
			for npc in m.get("npcs", []):
				var nid: String = str(npc.get("id", ""))
				if nid != "":
					var ncopy: Dictionary = npc.duplicate(true)
					ncopy["map_id"] = mid
					npcs[nid] = ncopy

	for q in quests_json.get("quests", []):
		var qid: String = str(q.get("id", ""))
		if qid != "":
			quests[qid] = q

	default_formation_id = str(form_json.get("default_formation_id", "form_none"))
	formation_rules = form_json.get("matchup_rules", {}).duplicate(true)
	for fm in form_json.get("formations", []):
		var fid: String = str(fm.get("id", ""))
		if fid != "":
			formations[fid] = fm

	tower_config = tower_json.duplicate(true)
	gem_rules = gems_json.get("rules", {}).duplicate(true)
	for gm in gems_json.get("gems", []):
		var gid: String = str(gm.get("id", ""))
		if gid != "":
			gems[gid] = gm
	cultivation_rules = cult_json.get("rules", {}).duplicate(true)
	for ct in cult_json.get("tracks", []):
		var ctid: String = str(ct.get("id", ""))
		if ctid != "":
			cultivation_tracks[ctid] = ct
	for ch in world_json.get("chests", []):
		var chid: String = str(ch.get("id", ""))
		if chid != "":
			chests[chid] = ch
	for d in dung_json.get("story_dungeons", []):
		var did: String = str(d.get("id", ""))
		if did != "":
			story_dungeons[did] = d
	for st in dung_json.get("earthly_stars", []):
		var stid: String = str(st.get("id", ""))
		if stid != "":
			earthly_stars[stid] = st
	for ac in ach_json.get("achievements", []):
		var acid: String = str(ac.get("id", ""))
		if acid != "":
			achievements[acid] = ac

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
		return {"id": skill_id, "name": str(s.get("name", skill_id)), "description": str(s.get("description", "")), "kind": "active"}
	if pet_passives.has(skill_id):
		var p: Dictionary = pet_passives[skill_id]
		return {"id": skill_id, "name": str(p.get("name", skill_id)), "description": str(p.get("description", "")), "kind": "passive"}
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
		for usid in unit.get("skills", []):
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

	var reset_item: String = str(class_rules.get("reset_item_id", ""))
	if reset_item != "" and not items.has(reset_item):
		errors.append("Class rules reset_item_id '%s' missing in items" % reset_item)
	for cid in hero_classes.keys():
		if not units.has(cid):
			errors.append("HeroClass '%s' missing in units.json" % cid)

	var craft_item: String = str(equipment_rules.get("craft_cost_item_id", ""))
	if craft_item != "" and not items.has(craft_item):
		errors.append("Equipment rules craft_cost_item_id '%s' missing in items" % craft_item)
	for lv in equipment_tiers.keys():
		var tr: Dictionary = equipment_tiers[lv]
		var s_ranges: Dictionary = tr.get("slot_ranges", {})
		for slid in equipment_slots.keys():
			if not s_ranges.has(slid):
				errors.append("Equipment tier %d missing slot range '%s'" % [int(lv), slid])
	for afid in blue_affixes.keys():
		var af: Dictionary = blue_affixes[afid]
		for asl in af.get("allowed_slots", []):
			if not equipment_slots.has(str(asl)):
				errors.append("BlueAffix '%s' references unknown slot '%s'" % [afid, str(asl)])

	# Validate encounters.json
	for eid in encounters.keys():
		var enc: Dictionary = encounters[eid]
		for u_id in enc.get("enemy_ids", []):
			if not units.has(str(u_id)):
				errors.append("Encounter '%s' references missing enemy unit '%s'" % [eid, str(u_id)])
		var dt_id: String = str(enc.get("drop_table_id", ""))
		if not drop_tables.has(dt_id):
			errors.append("Encounter '%s' references missing drop_table '%s'" % [eid, dt_id])

	# Validate maps.json portals, patrols, boss_encounters
	if not maps.has(default_map_id):
		errors.append("Default map '%s' missing in maps.json" % default_map_id)
	for mid in maps.keys():
		var m: Dictionary = maps[mid]
		for p in m.get("portals", []):
			var tmid: String = str(p.get("target_map_id", ""))
			if not maps.has(tmid):
				errors.append("Map '%s' portal '%s' points to missing map '%s'" % [mid, str(p.get("id", "")), tmid])
		for pat in m.get("patrols", []):
			var peid: String = str(pat.get("encounter_id", ""))
			if not encounters.has(peid):
				errors.append("Map '%s' patrol '%s' references missing encounter '%s'" % [mid, str(pat.get("id", "")), peid])
		for npc in m.get("npcs", []):
			for beid in npc.get("boss_encounters", []):
				if not encounters.has(str(beid)):
					errors.append("NPC '%s' references missing boss encounter '%s'" % [str(npc.get("id", "")), str(beid)])

	# Validate quests.json
	for qid in quests.keys():
		var q: Dictionary = quests[qid]
		var giver: String = str(q.get("giver_npc_id", ""))
		var turnin: String = str(q.get("turn_in_npc_id", ""))
		var prereq: String = str(q.get("prereq_quest_id", ""))
		if not npcs.has(giver):
			errors.append("Quest '%s' giver_npc_id '%s' missing in maps" % [qid, giver])
		if not npcs.has(turnin):
			errors.append("Quest '%s' turn_in_npc_id '%s' missing in maps" % [qid, turnin])
		if prereq != "" and not quests.has(prereq):
			errors.append("Quest '%s' prereq_quest_id '%s' missing in quests" % [qid, prereq])
		for obj in q.get("objectives", []):
			var otype: String = str(obj.get("type", ""))
			var otgt: String = str(obj.get("target", ""))
			if otype == "talk_npc" and not npcs.has(otgt):
				errors.append("Quest '%s' talk_npc target '%s' missing" % [qid, otgt])
			elif otype == "win_encounter" and not encounters.has(otgt):
				errors.append("Quest '%s' win_encounter target '%s' missing" % [qid, otgt])
		var rew: Dictionary = q.get("rewards", {})
		for rit in rew.get("items", []):
			var riid: String = str(rit.get("item_id", ""))
			if not items.has(riid):
				errors.append("Quest '%s' reward item '%s' missing in items" % [qid, riid])

	# Validate formations.json
	if not formations.has(default_formation_id):
		errors.append("Default formation '%s' missing in formations.json" % default_formation_id)
	for fid in formations.keys():
		var fm: Dictionary = formations[fid]
		if fm.get("slots", []).size() < 5:
			errors.append("Formation '%s' must define at least 5 slots" % fid)
		for mc in fm.get("major_counters", []):
			if not formations.has(str(mc)):
				errors.append("Formation '%s' major_counters missing '%s'" % [fid, str(mc)])
		for mic in fm.get("minor_counters", []):
			if not formations.has(str(mic)):
				errors.append("Formation '%s' minor_counters missing '%s'" % [fid, str(mic)])

	# Validate encounter formation_id references
	for eid in encounters.keys():
		var efid: String = str(encounters[eid].get("formation_id", default_formation_id))
		if efid != "" and not formations.has(efid):
			errors.append("Encounter '%s' references missing formation '%s'" % [eid, efid])

	# Validate tower.json rosters, formation_cycle, and milestone reward items
	for fc in tower_config.get("formation_cycle", []):
		if not formations.has(str(fc)):
			errors.append("Tower formation_cycle references missing formation '%s'" % str(fc))
	var rosters: Dictionary = tower_config.get("rosters", {})
	for rkey in rosters.keys():
		for ruid in rosters[rkey]:
			if not units.has(str(ruid)):
				errors.append("Tower roster '%s' references missing unit '%s'" % [str(rkey), str(ruid)])
	for ms in tower_config.get("milestones", []):
		for mit in ms.get("items", []):
			if not items.has(str(mit.get("item_id", ""))):
				errors.append("Tower milestone floor %d references missing item '%s'" % [int(ms.get("floor", 0)), str(mit.get("item_id", ""))])

	# Validate gems.json
	for gid in gems.keys():
		var gm: Dictionary = gems[gid]
		for asl in gm.get("allowed_slots", []):
			if not equipment_slots.has(str(asl)):
				errors.append("Gem '%s' references unknown equipment slot '%s'" % [gid, str(asl)])
		if gm.get("stat_per_level", {}).is_empty():
			errors.append("Gem '%s' stat_per_level cannot be empty" % gid)

	# Validate blue_affix grant_stunt skill references
	for aid in blue_affixes.keys():
		var gst: String = str(blue_affixes[aid].get("grant_stunt", ""))
		if gst != "" and not skills.has(gst):
			errors.append("Blue affix '%s' grants missing stunt skill '%s'" % [aid, gst])

	# Validate cultivation.json
	if int(cultivation_rules.get("max_level", 0)) <= 0:
		errors.append("Cultivation max_level must be positive")
	if cultivation_tracks.size() < 4:
		errors.append("Cultivation must define at least 4 tracks")

	# Validate world_events.json chests
	for chid in chests.keys():
		var ch: Dictionary = chests[chid]
		if not maps.has(str(ch.get("map_id", ""))):
			errors.append("Chest '%s' references missing map '%s'" % [chid, str(ch.get("map_id", ""))])
		var rw: Dictionary = ch.get("rewards", {})
		for riid in rw.get("items", {}).keys():
			if not items.has(str(riid)):
				errors.append("Chest '%s' references missing reward item '%s'" % [chid, str(riid)])

	# Validate dungeons.json & earthly_stars
	for did in story_dungeons.keys():
		var d: Dictionary = story_dungeons[did]
		for w in d.get("waves", []):
			if not formations.has(str(w.get("formation_id", "form_none"))):
				errors.append("Dungeon '%s' wave references missing formation" % did)
			for euid in w.get("enemy_ids", []):
				if not units.has(str(euid)):
					errors.append("Dungeon '%s' wave references missing unit '%s'" % [did, str(euid)])
	for stid in earthly_stars.keys():
		var st: Dictionary = earthly_stars[stid]
		if not formations.has(str(st.get("formation_id", "form_none"))):
			errors.append("Earthly Star '%s' references missing formation" % stid)
		var riid: String = str(st.get("reward_item", ""))
		if riid != "" and not items.has(riid):
			errors.append("Earthly Star '%s' references missing item '%s'" % [stid, riid])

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


func get_hero_class(unit_id: String) -> Dictionary:
	return hero_classes.get(unit_id, {})


func get_equipment_slot(slot_id: String) -> Dictionary:
	return equipment_slots.get(slot_id, {})


func get_equipment_tier(tier_level: int) -> Dictionary:
	return equipment_tiers.get(tier_level, {})


func get_blue_affix(affix_id: String) -> Dictionary:
	return blue_affixes.get(affix_id, {})


func get_encounter(encounter_id: String) -> Dictionary:
	return encounters.get(encounter_id, {})


func get_map(map_id: String) -> Dictionary:
	return maps.get(map_id, {})


func get_npc(npc_id: String) -> Dictionary:
	return npcs.get(npc_id, {})


func get_quest(quest_id: String) -> Dictionary:
	return quests.get(quest_id, {})


func get_all_map_ids() -> Array:
	return ["map_changan_city", "map_changan_outskirts", "map_boss_sanctum"]


func get_all_quest_ids() -> Array:
	var ids: Array = quests.keys()
	ids.sort()
	return ids


func get_all_equipment_slot_ids() -> Array:
	return ["weapon", "helmet", "armor", "necklace", "belt", "boots"]


func get_all_equipment_tier_levels() -> Array:
	var lvls: Array = equipment_tiers.keys()
	lvls.sort()
	return lvls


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


func get_formation(formation_id: String) -> Dictionary:
	if formations.has(formation_id):
		return formations[formation_id]
	return formations.get(default_formation_id, {})


func get_all_formation_ids() -> Array:
	return ["form_none", "form_heaven", "form_bird", "form_dragon", "form_earth"]


func get_tower_config() -> Dictionary:
	return tower_config


func get_gem(gem_id: String) -> Dictionary:
	return gems.get(gem_id, {})


func get_all_gem_ids() -> Array:
	return ["gem_ruby", "gem_sarira", "gem_moonstone", "gem_onyx", "gem_sunstone"]


func get_cultivation_track(track_id: String) -> Dictionary:
	return cultivation_tracks.get(track_id, {})


func get_all_cultivation_track_ids() -> Array:
	return ["atk_cult", "def_cult", "mdef_cult", "seal_cult"]


func get_chest(chest_id: String) -> Dictionary:
	return chests.get(chest_id, {})


func get_all_chests() -> Array:
	return chests.values()


func get_story_dungeon(dungeon_id: String) -> Dictionary:
	return story_dungeons.get(dungeon_id, {})


func get_all_story_dungeons() -> Array:
	return story_dungeons.values()


func get_earthly_star(star_id: String) -> Dictionary:
	return earthly_stars.get(star_id, {})


func get_all_earthly_stars() -> Array:
	var arr: Array = earthly_stars.values()
	arr.sort_custom(func(a, b): return int(a.get("tier", 0)) < int(b.get("tier", 0)))
	return arr


func get_achievement(ach_id: String) -> Dictionary:
	return achievements.get(ach_id, {})


func get_all_achievements() -> Array:
	return achievements.values()
