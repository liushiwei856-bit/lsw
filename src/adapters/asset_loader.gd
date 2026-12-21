extends RefCounted

# 跨平台資源載入器：支援貼圖快取、2.5D 可行走遮罩採樣、4 幀水平圖集切幀、缺檔自動降級與場景切換快取釋放

const FRAME_SIZE := Vector2i(128, 128)
const STRIP_FRAMES := 4

const RIG_STATES: Array = [
	"idle",
	"move",
	"battle_idle",
	"dash_forward",
	"attack",
	"cast",
	"hit",
	"defend",
	"die",
	"victory"
]

var _texture_cache: Dictionary = {}
var _mask_cache: Dictionary = {}
var _frames_cache: Dictionary = {}
var fallback_warning_count: int = 0


func load_texture_or_fallback(res_path: String, fallback_color: Color = Color(0.35, 0.55, 0.85), size: Vector2i = Vector2i(64, 64)) -> Texture2D:
	if _texture_cache.has(res_path):
		return _texture_cache[res_path]

	if res_path != "" and ResourceLoader.exists(res_path):
		var loaded = ResourceLoader.load(res_path)
		if loaded is Texture2D:
			_texture_cache[res_path] = loaded
			return loaded

	fallback_warning_count += 1
	push_warning("[AssetLoader] Missing texture '%s'; generating procedural placeholder." % res_path)
	var tex: ImageTexture = _make_placeholder_texture(fallback_color, size)
	_texture_cache[res_path] = tex
	return tex


func load_walk_mask(res_path: String) -> Image:
	if _mask_cache.has(res_path):
		return _mask_cache[res_path]

	var img: Image = null
	if res_path != "" and ResourceLoader.exists(res_path):
		var loaded = ResourceLoader.load(res_path)
		if loaded is Texture2D:
			img = loaded.get_image()
			if img != null and img.is_compressed():
				img.decompress()
		elif loaded is Image:
			img = loaded

	if img == null and res_path != "" and FileAccess.file_exists(res_path):
		var direct := Image.new()
		if direct.load(res_path) == OK:
			img = direct

	if img == null:
		fallback_warning_count += 1
		push_warning("[AssetLoader] Missing walk mask '%s'; falling back to default bounds." % res_path)
		return null

	_mask_cache[res_path] = img
	return img


func is_world_point_walkable(mask_img: Image, world_pos: Vector2, world_size: Vector2 = Vector2(1920.0, 1080.0), fallback_bounds: Rect2 = Rect2(120, 140, 1680, 760)) -> bool:
	if world_pos.x < 0.0 or world_pos.y < 0.0 or world_pos.x >= world_size.x or world_pos.y >= world_size.y:
		return false
	if mask_img == null or mask_img.get_width() <= 0 or mask_img.get_height() <= 0:
		return fallback_bounds.has_point(world_pos)
	var u: float = clampf(world_pos.x / maxf(1.0, world_size.x), 0.0, 0.9999)
	var v: float = clampf(world_pos.y / maxf(1.0, world_size.y), 0.0, 0.9999)
	var px: int = clampi(int(floor(u * float(mask_img.get_width()))), 0, mask_img.get_width() - 1)
	var py: int = clampi(int(floor(v * float(mask_img.get_height()))), 0, mask_img.get_height() - 1)
	var col: Color = mask_img.get_pixel(px, py)
	return col.r > 0.5


func load_sprite_frames(category: String, entity_id: String, fallback_color: Color = Color(0.45, 0.65, 0.9)) -> SpriteFrames:
	var cache_key: String = "%s:%s" % [category, entity_id]
	if _frames_cache.has(cache_key):
		return _frames_cache[cache_key]

	var sf := SpriteFrames.new()
	if sf.has_animation("default"):
		sf.remove_animation("default")

	var folder: String = "res://assets/art/pets" if category == "pet" else "res://assets/art/characters"
	var prefix: String = "pet" if category == "pet" else "char"
	var clean_id: String = _normalize_entity_id(category, entity_id)

	var idle_tex: Texture2D = _try_load_strip_texture("%s/%s_%s_idle.png" % [folder, prefix, clean_id])
	if idle_tex == null:
		fallback_warning_count += 1
		push_warning("[AssetLoader] Missing base idle strip for %s/%s; generating procedural 4-frame strip." % [category, clean_id])
		idle_tex = _make_procedural_strip_texture(fallback_color)

	for st in RIG_STATES:
		var state_name: String = str(st)
		var strip_tex: Texture2D = _resolve_state_strip(folder, prefix, clean_id, state_name, idle_tex)
		sf.add_animation(state_name)
		var should_loop: bool = state_name in ["idle", "move", "battle_idle", "defend", "victory"]
		sf.set_animation_loop(state_name, should_loop)
		var fps: float = 8.0
		if state_name == "idle" or state_name == "battle_idle":
			fps = 6.0
		elif state_name == "attack" or state_name == "dash_forward":
			fps = 12.0
		elif state_name == "cast":
			fps = 10.0
		elif state_name == "die":
			fps = 6.0
		sf.set_animation_speed(state_name, fps)
		_slice_horizontal_strip(sf, state_name, strip_tex, STRIP_FRAMES)

	_frames_cache[cache_key] = sf
	return sf


func _normalize_entity_id(category: String, entity_id: String) -> String:
	var low: String = entity_id.to_lower()
	if category == "pet" and low.begins_with("pet_"):
		return low.substr(4)
	return low


func _resolve_state_strip(folder: String, prefix: String, clean_id: String, state_name: String, idle_tex: Texture2D) -> Texture2D:
	var exact_path: String = "%s/%s_%s_%s.png" % [folder, prefix, clean_id, state_name]
	var exact: Texture2D = _try_load_strip_texture(exact_path)
	if exact != null:
		return exact

	# Smart state fallback hierarchy before falling back to idle strip
	if state_name == "dash_forward":
		var move_tex: Texture2D = _try_load_strip_texture("%s/%s_%s_move.png" % [folder, prefix, clean_id])
		if move_tex != null:
			return move_tex
	elif state_name == "cast":
		var atk_tex: Texture2D = _try_load_strip_texture("%s/%s_%s_attack.png" % [folder, prefix, clean_id])
		if atk_tex != null:
			return atk_tex
	return idle_tex


func _try_load_strip_texture(res_path: String) -> Texture2D:
	if _texture_cache.has(res_path):
		return _texture_cache[res_path]
	if ResourceLoader.exists(res_path):
		var loaded = ResourceLoader.load(res_path)
		if loaded is Texture2D:
			_texture_cache[res_path] = loaded
			return loaded
	return null


func _slice_horizontal_strip(sf: SpriteFrames, anim_name: String, strip_tex: Texture2D, frame_count: int) -> void:
	var tw: int = int(strip_tex.get_width())
	var th: int = int(strip_tex.get_height())
	var fw: int = maxi(1, tw / maxi(1, frame_count))
	for i in range(frame_count):
		var atlas := AtlasTexture.new()
		atlas.atlas = strip_tex
		atlas.region = Rect2(i * fw, 0, fw, th)
		sf.add_frame(anim_name, atlas)


func _make_placeholder_texture(color: Color, size: Vector2i) -> ImageTexture:
	var img: Image = Image.create(maxi(8, size.x), maxi(8, size.y), false, Image.FORMAT_RGBA8)
	img.fill(color)
	var border_col: Color = color.lightened(0.35)
	for x in range(img.get_width()):
		img.set_pixel(x, 0, border_col)
		img.set_pixel(x, img.get_height() - 1, border_col)
	for y in range(img.get_height()):
		img.set_pixel(0, y, border_col)
		img.set_pixel(img.get_width() - 1, y, border_col)
	return ImageTexture.create_from_image(img)


func _make_procedural_strip_texture(color: Color) -> ImageTexture:
	var img: Image = Image.create(FRAME_SIZE.x * STRIP_FRAMES, FRAME_SIZE.y, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var trim: Color = color.lightened(0.35)
	var bob_offsets: Array = [0, -3, 0, 2]
	for fi in range(STRIP_FRAMES):
		var ox: int = fi * FRAME_SIZE.x
		var bob: int = int(bob_offsets[fi])
		var x0: int = ox + 36
		var x1: int = ox + 92
		var y0: int = 28 + bob
		var y1: int = 114 + bob
		for y in range(y0, y1):
			for x in range(x0, x1):
				var is_edge: bool = (x <= x0 + 2 or x >= x1 - 3 or y <= y0 + 2 or y >= y1 - 3)
				img.set_pixel(x, y, trim if is_edge else color)
	return ImageTexture.create_from_image(img)


func release_unused_cache() -> void:
	_texture_cache.clear()
	_frames_cache.clear()
	_mask_cache.clear()


func get_cache_stats() -> Dictionary:
	return {
		"textures": _texture_cache.size(),
		"masks": _mask_cache.size(),
		"sprite_frames": _frames_cache.size(),
		"fallback_warnings": fallback_warning_count
	}
