extends RefCounted

const SaveSerializer = preload("res://src/core/save_serializer.gd")

var serializer = SaveSerializer.new()
var base_dir: String = "user://"


func _init(p_base_dir: String = "user://") -> void:
	base_dir = p_base_dir
	if not base_dir.ends_with("/"):
		base_dir += "/"


func _slot_paths(slot_name: String) -> Dictionary:
	return {
		"main": "%s%s.dat" % [base_dir, slot_name],
		"tmp": "%s%s.tmp" % [base_dir, slot_name],
		"bak": "%s%s.bak" % [base_dir, slot_name]
	}


func save_atomic(save_data: Dictionary, slot_name: String = "save_01") -> Dictionary:
	var paths: Dictionary = _slot_paths(slot_name)
	var content: String = serializer.serialize(save_data)

	# 1. Write to temporary file first
	var tmp_file = FileAccess.open(paths["tmp"], FileAccess.WRITE)
	if tmp_file == null:
		return {"ok": false, "error": "Failed to open tmp save file: %s" % paths["tmp"]}
	tmp_file.store_string(content)
	tmp_file.flush()
	tmp_file.close()

	# 2. Verify temporary file integrity before replacing main save
	var verify_file = FileAccess.open(paths["tmp"], FileAccess.READ)
	if verify_file == null:
		return {"ok": false, "error": "Failed to reopen tmp save for verification"}
	var verify_text: String = verify_file.get_as_text()
	verify_file.close()
	var verify_res: Dictionary = serializer.deserialize_and_migrate(verify_text)
	if not bool(verify_res.get("ok", false)):
		return {"ok": false, "error": "Tmp verification failed: %s" % str(verify_res.get("error", ""))}

	# 3. Backup existing main save to .bak
	var dir = DirAccess.open(base_dir)
	if dir == null:
		return {"ok": false, "error": "Cannot open save directory: %s" % base_dir}

	if FileAccess.file_exists(paths["main"]):
		var main_read = FileAccess.open(paths["main"], FileAccess.READ)
		if main_read != null:
			var old_content: String = main_read.get_as_text()
			main_read.close()
			var bak_write = FileAccess.open(paths["bak"], FileAccess.WRITE)
			if bak_write != null:
				bak_write.store_string(old_content)
				bak_write.flush()
				bak_write.close()

	# 4. Replace main file with verified tmp file
	if FileAccess.file_exists(paths["main"]):
		dir.remove("%s.dat" % slot_name)
	var rename_err: int = dir.rename("%s.tmp" % slot_name, "%s.dat" % slot_name)
	if rename_err != OK:
		return {"ok": false, "error": "Atomic rename failed with error code %d" % rename_err}

	return {"ok": true, "error": "", "path": paths["main"]}


func load_with_recovery(slot_name: String = "save_01") -> Dictionary:
	var paths: Dictionary = _slot_paths(slot_name)

	if FileAccess.file_exists(paths["main"]):
		var f = FileAccess.open(paths["main"], FileAccess.READ)
		if f != null:
			var txt: String = f.get_as_text()
			f.close()
			var res: Dictionary = serializer.deserialize_and_migrate(txt)
			if bool(res.get("ok", false)):
				res["source"] = "main"
				return res

	# Fallback to .bak if main save missing or corrupted
	if FileAccess.file_exists(paths["bak"]):
		var bf = FileAccess.open(paths["bak"], FileAccess.READ)
		if bf != null:
			var btxt: String = bf.get_as_text()
			bf.close()
			var bres: Dictionary = serializer.deserialize_and_migrate(btxt)
			if bool(bres.get("ok", false)):
				bres["source"] = "backup"
				return bres

	return {
		"ok": true,
		"error": "",
		"source": "default",
		"data": serializer.create_default_save()
	}


func delete_slot(slot_name: String = "save_01") -> void:
	var dir = DirAccess.open(base_dir)
	if dir == null:
		return
	for ext in [".dat", ".tmp", ".bak"]:
		var fname: String = "%s%s" % [slot_name, ext]
		if dir.file_exists(fname):
			dir.remove(fname)
