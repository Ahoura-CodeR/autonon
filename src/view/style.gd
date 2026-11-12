class_name Style
extends RefCounted
## Shared palette and small drawing helpers for the presentation layer.

const T := 32   # tile size in pixels

const GRASS := Color("#79ad70")
const GRASS_ALT := Color("#83b879")
const ROAD := Color("#505b59")
const ROAD_EDGE := Color("#394744")
const SIDEWALK := Color("#d9d0bc")
const SIDEWALK_EDGE := Color("#b4aa96")
const WATER := Color("#65b8c0")
const WATER_DARK := Color("#438e9b")
const SOIL := Color("#a17b55")
const SHADOW := Color(0.05, 0.08, 0.15, 0.24)
const ROOFS := [Color("#bd6650"), Color("#607f98"), Color("#4f856f"), Color("#827296"), Color("#b88c4d")]


static func hash2(x: int, y: int) -> float:
	var h: int = (x * 73856093) ^ (y * 19349663)
	h = (h ^ (h >> 13)) * 1274126177
	return float((h ^ (h >> 16)) & 0xFFFF) / 65535.0


static func tile_rect(r: Rect2i) -> Rect2:
	return Rect2(Vector2(r.position) * float(T), Vector2(r.size) * float(T))


static func rrect(ci: CanvasItem, r: Rect2, col: Color, rad: float) -> void:
	rad = minf(rad, minf(r.size.x, r.size.y) * 0.5)
	ci.draw_rect(Rect2(r.position.x + rad, r.position.y, r.size.x - 2.0 * rad, r.size.y), col)
	ci.draw_rect(Rect2(r.position.x, r.position.y + rad, r.size.x, r.size.y - 2.0 * rad), col)
	ci.draw_circle(r.position + Vector2(rad, rad), rad, col)
	ci.draw_circle(Vector2(r.end.x - rad, r.position.y + rad), rad, col)
	ci.draw_circle(Vector2(r.position.x + rad, r.end.y - rad), rad, col)
	ci.draw_circle(r.end - Vector2(rad, rad), rad, col)


static func ellipse(ci: CanvasItem, center: Vector2, rx: float, ry: float, col: Color) -> void:
	ci.draw_set_transform(center, 0.0, Vector2(1.0, ry / rx))
	ci.draw_circle(Vector2.ZERO, rx, col)
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
