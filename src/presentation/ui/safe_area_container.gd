extends MarginContainer

# 自動讀取手機瀏海、動態島、挖孔與底部手勢條安全區，PC 端維持基礎邊距
@export var min_padding: int = 16


func _ready() -> void:
	_apply_safe_area()
	get_tree().root.size_changed.connect(_apply_safe_area)


func _apply_safe_area() -> void:
	var screen_size: Vector2i = DisplayServer.screen_get_size()
	var safe_area: Rect2i = DisplayServer.get_display_safe_area()
	var left: int = min_padding
	var top: int = min_padding
	var right: int = min_padding
	var bottom: int = min_padding

	if screen_size.x > 0 and screen_size.y > 0 and safe_area.size.x > 0 and safe_area.size.y > 0:
		var viewport_size: Vector2 = get_viewport_rect().size
		if viewport_size.x > 0.0 and viewport_size.y > 0.0:
			var scale_x: float = viewport_size.x / float(screen_size.x)
			var scale_y: float = viewport_size.y / float(screen_size.y)
			left = maxi(min_padding, int(round(float(safe_area.position.x) * scale_x)))
			top = maxi(min_padding, int(round(float(safe_area.position.y) * scale_y)))
			var raw_right: int = screen_size.x - (safe_area.position.x + safe_area.size.x)
			var raw_bottom: int = screen_size.y - (safe_area.position.y + safe_area.size.y)
			right = maxi(min_padding, int(round(float(maxi(0, raw_right)) * scale_x)))
			bottom = maxi(min_padding, int(round(float(maxi(0, raw_bottom)) * scale_y)))

	add_theme_constant_override("margin_left", left)
	add_theme_constant_override("margin_top", top)
	add_theme_constant_override("margin_right", right)
	add_theme_constant_override("margin_bottom", bottom)
