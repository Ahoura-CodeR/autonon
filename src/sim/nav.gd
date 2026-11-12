class_name Nav
extends RefCounted
## Grid navigation on top of Godot's AStarGrid2D (a RefCounted, so it lives in the simulation layer).

var size: Vector2i
var grid: AStarGrid2D


func _init(map_size: Vector2i) -> void:
	size = map_size
	grid = AStarGrid2D.new()
	grid.region = Rect2i(Vector2i.ZERO, map_size)
	grid.cell_size = Vector2.ONE
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	grid.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	grid.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	grid.update()


func in_bounds(p: Vector2i) -> bool:
	return p.x >= 0 and p.y >= 0 and p.x < size.x and p.y < size.y


func set_solid(p: Vector2i, v: bool = true) -> void:
	if in_bounds(p):
		grid.set_point_solid(p, v)


func set_weight(p: Vector2i, w: float) -> void:
	if in_bounds(p):
		grid.set_point_weight_scale(p, w)


func is_walkable(p: Vector2i) -> bool:
	return in_bounds(p) and not grid.is_point_solid(p)


## Returns the tiles to walk through, excluding the start tile. Empty if no route.
func find_path(from: Vector2i, to: Vector2i) -> Array:
	var out: Array = []
	if from == to or not is_walkable(from) or not is_walkable(to):
		return out
	var ids: Array = grid.get_id_path(from, to)
	for i in range(1, ids.size()):
		out.append(ids[i])
	return out


## Flood fill over 4-neighbours; used to filter unreachable standing spots.
func reachable_from(start: Vector2i) -> Dictionary:
	var seen := {}
	if not is_walkable(start):
		return seen
	var queue: Array = [start]
	seen[start] = true
	var head := 0
	while head < queue.size():
		var p: Vector2i = queue[head]
		head += 1
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var q: Vector2i = p + d
			if not seen.has(q) and is_walkable(q):
				seen[q] = true
				queue.append(q)
	return seen
