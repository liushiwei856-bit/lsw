extends RefCounted

# 統一抽象 PC 鍵鼠與手機觸控輸入
var virtual_move_axis: Vector2 = Vector2.ZERO


func get_move_axis() -> Vector2:
	var kb_axis: Vector2 = Vector2(
		Input.get_axis("move_left", "move_right"),
		Input.get_axis("move_up", "move_down")
	)
	if kb_axis.length_squared() > 0.01:
		return kb_axis.normalized()
	if virtual_move_axis.length_squared() > 0.01:
		return virtual_move_axis.normalized()
	return Vector2.ZERO


func set_virtual_axis(axis: Vector2) -> void:
	virtual_move_axis = axis.limit_length(1.0)
