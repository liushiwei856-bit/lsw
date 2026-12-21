extends Control

const ConfigRepository = preload("res://src/config/config_repository.gd")
const SaveStorage = preload("res://src/adapters/save_storage.gd")
const AssetLoader = preload("res://src/adapters/asset_loader.gd")
const AudioPlayerScript = preload("res://src/adapters/audio_player.gd")
const ExplorationScene = preload("res://src/presentation/exploration/exploration_scene.tscn")
const BattleScene = preload("res://src/presentation/battle/battle_scene.tscn")
const PetCultivationScene = preload("res://src/presentation/pet/pet_cultivation_scene.tscn")

var config_repo = ConfigRepository.new()
var save_storage = SaveStorage.new()
var asset_loader = AssetLoader.new()
var audio_player = null
var current_save: Dictionary = {}

var exploration_view = null
var battle_view = null
var pet_view = null


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	if not config_repo.load_all():
		push_error("ConfigRepository failed to load: %s" % str(config_repo.validation_errors))
		return

	audio_player = Node.new()
	audio_player.name = "AudioPlayer"
	audio_player.set_script(AudioPlayerScript)
	add_child(audio_player)

	var loaded: Dictionary = save_storage.load_with_recovery("save_01")
	current_save = loaded.get("data", save_storage.serializer.create_default_save())

	exploration_view = ExplorationScene.instantiate()
	exploration_view.configure_services(asset_loader, audio_player)
	add_child(exploration_view)
	exploration_view.battle_requested.connect(_on_battle_requested)
	exploration_view.save_requested.connect(_on_save_requested)
	exploration_view.load_requested.connect(_on_load_requested)
	exploration_view.reset_save_requested.connect(_on_reset_save_requested)
	exploration_view.pet_cultivation_requested.connect(_on_pet_cultivation_requested)
	exploration_view.apply_save_state(current_save)
	exploration_view.show_toast("讀檔來源：%s (v%d)" % [str(loaded.get("source", "default")), int(current_save.get("schema_version", 3))])

	battle_view = BattleScene.instantiate()
	battle_view.configure_services(asset_loader, audio_player)
	battle_view.visible = false
	add_child(battle_view)
	battle_view.battle_finished.connect(_on_battle_finished)

	pet_view = PetCultivationScene.instantiate()
	pet_view.configure_audio(audio_player)
	pet_view.visible = false
	add_child(pet_view)
	pet_view.closed.connect(_on_pet_view_closed)
	pet_view.save_dirty.connect(_on_pet_save_dirty)

	audio_player.play_bgm("changan")


func _get_active_battle_pet() -> Dictionary:
	var pets: Array = current_save.get("pets", [])
	for p in pets:
		if bool(p.get("is_active_battle_pet", false)):
			return p
	return pets[0] if not pets.is_empty() else {}


func _on_battle_requested(encounter_seed: int) -> void:
	exploration_view.visible = false
	pet_view.visible = false
	battle_view.visible = true
	audio_player.play_bgm("battle")
	var lvl: int = int(current_save.get("player", {}).get("level", 30))
	battle_view.start_encounter(config_repo, encounter_seed, lvl, _get_active_battle_pet())


func _on_battle_finished(outcome: String, rewards: Dictionary) -> void:
	battle_view.visible = false
	exploration_view.visible = true
	audio_player.play_bgm("changan")

	if outcome == "victory":
		var p: Dictionary = current_save["player"]
		p["exp"] = int(p.get("exp", 0)) + int(rewards.get("exp", 0))
		p["gold"] = int(p.get("gold", 0)) + int(rewards.get("gold", 0))
		if int(p["exp"]) >= 1000:
			p["exp"] = int(p["exp"]) - 1000
			p["level"] = int(p.get("level", 30)) + 1
		var flags: Dictionary = current_save["world_flags"]
		flags["battles_won"] = int(flags.get("battles_won", 0)) + 1
		var inv: Dictionary = current_save["inventory"]
		for it in rewards.get("items", []):
			var iid: String = str(it.get("item_id", ""))
			inv[iid] = int(inv.get(iid, 0)) + int(it.get("qty", 1))
		var save_res: Dictionary = save_storage.save_atomic(current_save, "save_01")
		exploration_view.apply_save_state(current_save)
		exploration_view.show_toast("戰勝並自動存檔：%s" % ("成功" if bool(save_res.get("ok", false)) else str(save_res.get("error", ""))))
	else:
		exploration_view.apply_save_state(current_save)
		exploration_view.show_toast("戰鬥結束（%s）" % outcome)


func _on_pet_cultivation_requested() -> void:
	exploration_view.visible = false
	battle_view.visible = false
	pet_view.visible = true
	pet_view.open_with_state(config_repo, current_save)


func _on_pet_save_dirty() -> void:
	save_storage.save_atomic(current_save, "save_01")


func _on_pet_view_closed() -> void:
	pet_view.visible = false
	exploration_view.visible = true
	exploration_view.apply_save_state(current_save)
	var active_pet: Dictionary = _get_active_battle_pet()
	exploration_view.show_toast("當前出戰召喚獸：%s" % str(active_pet.get("name", "無")))


func _on_save_requested(pos: Vector2) -> void:
	current_save["player"]["pos_x"] = pos.x
	current_save["player"]["pos_y"] = pos.y
	var res: Dictionary = save_storage.save_atomic(current_save, "save_01")
	exploration_view.show_toast("手動原子存檔：%s" % ("成功" if bool(res.get("ok", false)) else str(res.get("error", ""))))


func _on_load_requested() -> void:
	var loaded: Dictionary = save_storage.load_with_recovery("save_01")
	current_save = loaded.get("data", save_storage.serializer.create_default_save())
	exploration_view.apply_save_state(current_save)
	exploration_view.show_toast("已重新讀取存檔（來源：%s）" % str(loaded.get("source", "default")))


func _on_reset_save_requested() -> void:
	save_storage.delete_slot("save_01")
	current_save = save_storage.serializer.create_default_save()
	exploration_view.apply_save_state(current_save)
	exploration_view.show_toast("已清除本機存檔並重置進度")
