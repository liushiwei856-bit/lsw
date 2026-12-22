extends RefCounted

# 純邏輯層 8 方向 A* 跨屏尋路引擎（零引擎場景節點依賴）
# 支援將任意尺寸可行走遮罩降採樣為高效尋路網格，並自動繞過建築、河流與裂谷

const CELL_WORLD_SIZE := 64.0
const MAX_EXPANSIONS := 3500


static func build_grid(cols: int, rows: int, walkable_fn: Callable) -> Dictionary:
	var cells: PackedByteArray = PackedByteArray()
	cells.resize(cols * rows)
	for y in range(rows):
		for x in range(cols):
			cells[y * cols + x] = 1 if bool(walkable_fn.call(x, y)) else 0
	return {
		"cols": cols,
		"rows": rows,
		"cells": cells
	}


static func world_to_cell(world_pos: Vector2, world_size: Vector2, cols: int, rows: int) -> Vector2i:
	var gx: int = clampi(int(floor(world_pos.x / maxf(1.0, world_size.x) * float(cols))), 0, cols - 1)
	var gy: int = clampi(int(floor(world_pos.y / maxf(1.0, world_size.y) * float(rows))), 0, rows - 1)
	return Vector2i(gx, gy)


static func cell_to_world(cell: Vector2i, world_size: Vector2, cols: int, rows: int) -> Vector2:
	var cw: float = world_size.x / maxf(1.0, float(cols))
	var ch: float = world_size.y / maxf(1.0, float(rows))
	return Vector2((float(cell.x) + 0.5) * cw, (float(cell.y) + 0.5) * ch)


static func _is_walkable(grid: Dictionary, x: int, y: int) -> bool:
	var cols: int = int(grid["cols"])
	var rows: int = int(grid["rows"])
	if x < 0 or y < 0 or x >= cols or y >= rows:
		return false
	return int(grid["cells"][y * cols + x]) == 1


static func find_nearest_walkable(grid: Dictionary, origin: Vector2i, max_radius: int = 8) -> Vector2i:
	if _is_walkable(grid, origin.x, origin.y):
		return origin
	for r in range(1, max_radius + 1):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if abs(dx) != r and abs(dy) != r:
					continue
				var nx: int = origin.x + dx
				var ny: int = origin.y + dy
				if _is_walkable(grid, nx, ny):
					return Vector2i(nx, ny)
	return Vector2i(-1, -1)


static func find_path(grid: Dictionary, start_cell: Vector2i, goal_cell: Vector2i) -> Array:
	var cols: int = int(grid["cols"])
	var s: Vector2i = find_nearest_walkable(grid, start_cell, 6)
	var g: Vector2i = find_nearest_walkable(grid, goal_cell, 6)
	if s.x < 0 or g.x < 0:
		return []
	if s == g:
		return [g]

	var open_list: Array = [s]
	var in_open: Dictionary = {s.y * cols + s.x: true}
	var closed: Dictionary = {}
	var came_from: Dictionary = {}
	var g_score: Dictionary = {s.y * cols + s.x: 0.0}
	var f_score: Dictionary = {s.y * cols + s.x: _heuristic(s, g)}

	var dirs: Array = [
		Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
		Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)
	]

	var expansions: int = 0
	while not open_list.is_empty() and expansions < MAX_EXPANSIONS:
		expansions += 1
		var best_idx: int = 0
		var best_f: float = 1e18
		for i in range(open_list.size()):
			var c: Vector2i = open_list[i]
			var fk: float = float(f_score.get(c.y * cols + c.x, 1e18))
			if fk < best_f:
				best_f = fk
				best_idx = i

		var cur: Vector2i = open_list[best_idx]
		open_list.remove_at(best_idx)
		var cur_k: int = cur.y * cols + cur.x
		in_open.erase(cur_k)
		if cur == g:
			return _reconstruct(came_from, cur, cols)
		closed[cur_k] = true

		for d in dirs:
			var nx: int = cur.x + d.x
			var ny: int = cur.y + d.y
			if not _is_walkable(grid, nx, ny):
				continue
			# Prevent diagonal corner cutting
			if d.x != 0 and d.y != 0:
				if not _is_walkable(grid, cur.x + d.x, cur.y) or not _is_walkable(grid, cur.x, cur.y + d.y):
					continue
			var nk: int = ny * cols + nx
			if closed.has(nk):
				continue
			var step_cost: float = 1.414 if (d.x != 0 and d.y != 0) else 1.0
			var tentative_g: float = float(g_score.get(cur_k, 1e18)) + step_cost
			if tentative_g < float(g_score.get(nk, 1e18)):
				came_from[nk] = cur
				g_score[nk] = tentative_g
				f_score[nk] = tentative_g + _heuristic(Vector2i(nx, ny), g)
				if not in_open.has(nk):
					open_list.append(Vector2i(nx, ny))
					in_open[nk] = true

	return []


static func _heuristic(a: Vector2i, b: Vector2i) -> float:
	var dx: float = absf(float(a.x - b.x))
	var dy: float = absf(float(a.y - b.y))
	return (dx + dy) + (1.414 - 2.0) * minf(dx, dy)


static func _reconstruct(came_from: Dictionary, cur: Vector2i, cols: int) -> Array:
	var path: Array = [cur]
	var c: Vector2i = cur
	while came_from.has(c.y * cols + c.x):
		c = came_from[c.y * cols + c.x]
		path.append(c)
	path.reverse()
	if path.size() > 1:
		path.remove_at(0)
	return path
