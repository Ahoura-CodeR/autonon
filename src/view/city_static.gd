class_name CityStatic
extends Node2D
## Everything that never moves: ground, roads, buildings, trees, lamps. Drawn once, then cached by Godot.

var world: World
var font: Font = ThemeDB.fallback_font


func setup(w: World) -> void:
	world = w
	queue_redraw()


func _draw() -> void:
	if world == null:
		return
	_ground()
	_roads()
	for b in world.building_list:
		match b.type:
			"farm":
				_farm_fields(b)
			"park":
				_park(b)
			"plaza":
				_plaza(b)
	for b in world.building_list:
		match b.type:
			"house":
				_house(b)
			"market":
				_market(b)
			"cafe":
				_cafe(b)
			"workshop":
				_workshop(b)
			"townhall":
				_townhall(b)
			"farm":
				_barn(b)
	var items: Array = world.decor.duplicate()
	items.sort_custom(func(a, c): return int(a["y"]) < int(c["y"]))
	for d in items:
		match str(d["k"]):
			"tree":
				_tree(int(d["x"]), int(d["y"]), int(d["v"]))
			"lamp":
				_lamp(int(d["x"]), int(d["y"]))
			"bench":
				_bench(int(d["x"]), int(d["y"]))


# ------------------------------------------------------------------ ground and roads
func _ground() -> void:
	var T := Style.T
	var ms := world.map_size
	draw_rect(Rect2(0, 0, ms.x * T, ms.y * T), Style.GRASS)
	for y in ms.y:
		for x in ms.x:
			if world.ground_at(x, y) != 0:
				continue
			var patch := Style.hash2(x / 3, y / 3)
			if patch < 0.38:
				draw_rect(Rect2(x * T, y * T, T, T), Style.GRASS_ALT)
			# Fine, deterministic ground grain keeps the map alive without noisy textures.
			var grain := Style.hash2(x * 19 + 5, y * 23 + 9)
			if grain > 0.72:
				var gx := x * T + 5.0 + grain * 19.0
				var gy := y * T + 7.0 + Style.hash2(x + 41, y + 17) * 17.0
				draw_circle(Vector2(gx, gy), 0.8 + grain * 0.6, Color("#d2e2a7", 0.24))
			var h := Style.hash2(x * 7 + 3, y * 5 + 1)
			if h > 0.9:
				var cols := [Color("#ffd166"), Color("#ffffff"), Color("#ef8fb0"), Color("#b8a2ff")]
				var p := Vector2(x * T + 6 + fposmod(h * 140.0, 20.0), y * T + 8 + fposmod(h * 90.0, 16.0))
				draw_circle(p, 2.2, cols[int(h * 100.0) % 4])
				draw_circle(p, 0.9, Color("#fff6c9"))
			elif h < 0.06:
				var q := Vector2(x * T + 10, y * T + 14)
				draw_line(q, q + Vector2(-3, -6), Color("#5aa655"), 1.5)
				draw_line(q, q + Vector2(0, -8), Color("#5aa655"), 1.5)
				draw_line(q, q + Vector2(3, -6), Color("#5aa655"), 1.5)


func _roads() -> void:
	var T := Style.T
	var ms := world.map_size
	for y in ms.y:
		for x in ms.x:
			var g := world.ground_at(x, y)
			var r := Rect2(x * T, y * T, T, T)
			if g == 1:
				draw_rect(r, Style.ROAD)
			elif g == 2:
				draw_rect(r, Style.SIDEWALK)
				draw_rect(r, Style.SIDEWALK_EDGE, false, 1.0)
				# subtle paving joints
				draw_line(Vector2(r.position.x + 4, r.position.y + 30), Vector2(r.end.x - 4, r.position.y + 30), Color("#a99f8d", 0.28), 1.0)
			elif g == 1:
				var grit := Style.hash2(x * 13 + 2, y * 17 + 3)
				if grit > 0.86:
					draw_circle(r.position + Vector2(7.0 + grit * 13.0, 9.0 + grit * 10.0), 1.0, Color("#d4d0bd", 0.16))
	# curbs where sidewalk meets road
	for y in ms.y:
		for x in ms.x:
			if world.ground_at(x, y) != 2:
				continue
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				if world.ground_at(x + d.x, y + d.y) == 1:
					var a := Vector2(x * T, y * T) + Vector2((d.x + 1) * 0.5 * T, (d.y + 1) * 0.5 * T)
					var b2 := a + (Vector2(0, T) if d.x != 0 else Vector2(T, 0))
					draw_line(a, b2, Style.ROAD_EDGE, 3.0)
	# dashed lane markings, skipped inside intersections
	var hroads: Array = []
	var vroads: Array = []
	for r in world.cfg["roads"]:
		var rect := Rect2i(int(r[0]), int(r[1]), int(r[2]), int(r[3]))
		if rect.size.x >= rect.size.y:
			hroads.append(rect)
		else:
			vroads.append(rect)
	for hr in hroads:
		var yy := (float(hr.position.y) + float(hr.size.y) * 0.5) * T
		for x in range(hr.position.x, hr.end.x):
			if _in_any(vroads, x, hr.position.y):
				continue
			draw_line(Vector2(x * T + 5, yy), Vector2(x * T + 27, yy), Color(1, 0.95, 0.7, 0.85), 2.0)
	for vr in vroads:
		var xx := (float(vr.position.x) + float(vr.size.x) * 0.5) * T
		for y in range(vr.position.y, vr.end.y):
			if _in_any(hroads, vr.position.x, y):
				continue
			draw_line(Vector2(xx, y * T + 5), Vector2(xx, y * T + 27), Color(1, 0.95, 0.7, 0.85), 2.0)
	# zebra crossings next to intersections
	for hr in hroads:
		for vr in vroads:
			var inter: Rect2i = hr.intersection(vr)
			if not inter.has_area():
				continue
			for side in [-1, 1]:
				var cx: int = inter.position.x - 1 if side < 0 else inter.end.x
				for i in range(0, hr.size.y * T - 6, 8):
					draw_rect(Rect2(cx * T + 5, hr.position.y * T + 4 + i, 22, 4), Color(1, 1, 1, 0.8))
				var cy: int = inter.position.y - 1 if side < 0 else inter.end.y
				for i in range(0, vr.size.x * T - 6, 8):
					draw_rect(Rect2(vr.position.x * T + 4 + i, cy * T + 5, 4, 22), Color(1, 1, 1, 0.8))


func _in_any(rects: Array, x: int, y: int) -> bool:
	for r in rects:
		if r.has_point(Vector2i(x, y)):
			return true
	return false


# ------------------------------------------------------------------ public areas and farm
func _farm_fields(b: Building) -> void:
	var T := Style.T
	var z := b.zone
	draw_rect(Style.tile_rect(z), Style.SOIL)
	for y in range(z.position.y, z.end.y):
		for x in range(z.position.x, z.end.x):
			var p := Vector2i(x, y)
			if b.is_solid_tile(p) or b.solid_rect.grow(1).has_point(p):
				continue
			var base := Vector2(x * T, y * T)
			draw_rect(Rect2(base.x, base.y, T, T), Style.SOIL.darkened(0.04 * float(y % 2)))
			for row in 3:
				var yy := base.y + 4.0 + row * 10.0
				draw_rect(Rect2(base.x + 1, yy, T - 2, 6), Color("#4f9b3e").lightened(Style.hash2(x, y * 3 + row) * 0.15))
				for k in 4:
					draw_circle(Vector2(base.x + 5 + k * 7, yy + 3), 2.4, Color("#79c24f"))
	# fence
	var fr := Style.tile_rect(z)
	var fc := Color("#a67c52")
	draw_rect(fr.grow(-2), fc, false, 3.0)
	for i in range(0, int(fr.size.x), 24):
		draw_circle(fr.position + Vector2(i + 2, 2), 2.5, fc.darkened(0.2))
		draw_circle(Vector2(fr.position.x + i + 2, fr.end.y - 2), 2.5, fc.darkened(0.2))


func _park(b: Building) -> void:
	var T := Style.T
	var r := Style.tile_rect(b.zone)
	draw_rect(r, Color("#8ed27b"))
	for i in range(0, int(r.size.y), 16):
		draw_rect(Rect2(r.position.x, r.position.y + i, r.size.x, 8), Color("#86ca74"))
	# winding gravel path from the entrance
	var door := Vector2(b.door) * T + Vector2(T * 0.5, 0)
	var pc := Color("#e5d6b0")
	var pts := [door + Vector2(0, 0), Vector2(door.x, r.end.y - 20), Vector2(r.position.x + r.size.x * 0.35, r.position.y + r.size.y * 0.55), Vector2(r.position.x + 18, r.position.y + 28)]
	for i in pts.size() - 1:
		draw_line(pts[i], pts[i + 1], pc, 14.0)
		draw_circle(pts[i + 1], 7.0, pc)
	for o in b.obstacles:
		var pr := Style.tile_rect(o)
		Style.ellipse(self, pr.get_center() + Vector2(0, 3), pr.size.x * 0.58, pr.size.y * 0.55, Color(0, 0, 0, 0.18))
		Style.ellipse(self, pr.get_center(), pr.size.x * 0.56, pr.size.y * 0.5, Color("#c9bd9b"))
		Style.ellipse(self, pr.get_center(), pr.size.x * 0.5, pr.size.y * 0.44, Style.WATER)
		Style.ellipse(self, pr.get_center() + Vector2(-6, -4), pr.size.x * 0.28, pr.size.y * 0.2, Style.WATER.lightened(0.25))
		draw_circle(pr.get_center() + Vector2(10, 6), 5, Color("#4caf50"))
		draw_circle(pr.get_center() + Vector2(10, 6), 2, Color("#f48fb1"))
	for i in 7:
		var h := Style.hash2(b.id * 11 + i, 5)
		var p := r.position + Vector2(10 + h * (r.size.x - 20), 10 + Style.hash2(i, b.id) * (r.size.y - 20))
		draw_circle(p, 3.0, [Color("#ff6b9d"), Color("#ffd166"), Color("#ffffff")][i % 3])


func _plaza(b: Building) -> void:
	var T := Style.T
	var r := Style.tile_rect(b.zone)
	for y in range(b.zone.position.y, b.zone.end.y):
		for x in range(b.zone.position.x, b.zone.end.x):
			draw_rect(Rect2(x * T, y * T, T, T), Color("#dcd6c8") if (x + y) % 2 == 0 else Color("#d0c9b9"))
	draw_rect(r, Color("#b3ab98"), false, 3.0)
	for o in b.obstacles:
		var pr := Style.tile_rect(o)
		var c := pr.get_center()
		draw_circle(c + Vector2(4, 5), pr.size.x * 0.52, Color(0, 0, 0, 0.18))
		draw_circle(c, pr.size.x * 0.5, Color("#bdb5a1"))
		draw_circle(c, pr.size.x * 0.44, Style.WATER)
		draw_circle(c, pr.size.x * 0.3, Style.WATER_DARK)
		draw_circle(c, 7, Color("#e9edf2"))
		for a in 6:
			var ang := TAU * float(a) / 6.0
			draw_circle(c + Vector2(cos(ang), sin(ang)) * 17.0, 2.2, Color(1, 1, 1, 0.8))
	for corner in [Vector2(10, 10), Vector2(r.size.x - 26, 10), Vector2(10, r.size.y - 26), Vector2(r.size.x - 26, r.size.y - 26)]:
		var pc: Vector2 = r.position + corner
		Style.rrect(self, Rect2(pc, Vector2(16, 16)), Color("#9a7b5a"), 3.0)
		draw_circle(pc + Vector2(8, 8), 6, Color("#4caf50"))
		draw_circle(pc + Vector2(6, 6), 2.0, Color("#ff8fab"))


# ------------------------------------------------------------------ buildings
func _footprint(b: Building) -> Rect2:
	return Style.tile_rect(b.solid_rect)


func _shadow(r: Rect2) -> void:
	# Two soft offset layers give the flat buildings a convincing raised footprint.
	draw_rect(Rect2(r.position + Vector2(12, 15), r.size), Color(0.05, 0.08, 0.12, 0.10))
	draw_rect(Rect2(r.position + Vector2(7, 9), r.size), Style.SHADOW)


func _gable(r: Rect2, col: Color) -> void:
	var horiz := r.size.x >= r.size.y
	if horiz:
		var mid := r.position.y + r.size.y * 0.5
		draw_rect(Rect2(r.position, Vector2(r.size.x, r.size.y * 0.5)), col.lightened(0.12))
		draw_rect(Rect2(Vector2(r.position.x, mid), Vector2(r.size.x, r.size.y * 0.5)), col.darkened(0.12))
		draw_line(Vector2(r.position.x, mid), Vector2(r.end.x, mid), col.darkened(0.35), 2.0)
		var y := r.position.y + 8.0
		while y < r.end.y - 3.0:
			if absf(y - mid) > 3.0:
				draw_line(Vector2(r.position.x + 1, y), Vector2(r.end.x - 1, y), col.darkened(0.2), 1.0)
			y += 8.0
	else:
		var midx := r.position.x + r.size.x * 0.5
		draw_rect(Rect2(r.position, Vector2(r.size.x * 0.5, r.size.y)), col.lightened(0.12))
		draw_rect(Rect2(Vector2(midx, r.position.y), Vector2(r.size.x * 0.5, r.size.y)), col.darkened(0.12))
		draw_line(Vector2(midx, r.position.y), Vector2(midx, r.end.y), col.darkened(0.35), 2.0)
	draw_rect(r, col.darkened(0.4), false, 2.0)


func _door_mat(b: Building, col: Color) -> void:
	var p := Vector2(b.door) * float(Style.T)
	Style.rrect(self, Rect2(p + Vector2(4, 5), Vector2(24, 22)), col.darkened(0.25), 4.0)
	Style.rrect(self, Rect2(p + Vector2(6, 7), Vector2(20, 18)), col, 3.0)


func _awning(b: Building, col: Color) -> void:
	var r := _footprint(b)
	var dx := float(b.door.x * Style.T)
	var north := b.door.y < b.solid_rect.position.y
	var y := r.position.y - 7.0 if north else r.end.y - 5.0
	var aw := Rect2(dx - 6, y, 44, 12)
	for i in 6:
		draw_rect(Rect2(aw.position.x + i * (aw.size.x / 6.0), aw.position.y, aw.size.x / 6.0, aw.size.y), col if i % 2 == 0 else Color.WHITE)
	draw_rect(aw, Color(0, 0, 0, 0.25), false, 1.5)


func _label(b: Building, r: Rect2, dy: float = 0.0) -> void:
	var pos := Vector2(r.position.x, r.get_center().y + 4.0 + dy)
	draw_string(font, pos + Vector2(1, 1), b.name, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 12, Color(0, 0, 0, 0.45))
	draw_string(font, pos, b.name, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 12, Color(1, 1, 1, 0.95))


func _house(b: Building) -> void:
	var r := _footprint(b)
	_shadow(r)
	draw_rect(r, Color("#efe6d2"))
	var roof: Color = Style.ROOFS[b.id % Style.ROOFS.size()]
	_gable(r.grow(-3), roof)
	var ch := Rect2(r.position.x + r.size.x * 0.7, r.position.y + 8, 10, 12)
	draw_rect(ch, Color("#8a4b3a"))
	draw_rect(ch.grow(-2), Color("#2d2a2a"))
	for i in 3:
		var sk := Rect2(r.position.x + 12 + i * 22, r.end.y - 14, 12, 7)
		draw_rect(sk.grow(2), Color("#8b7969"))
		draw_rect(sk, Color("#bfe3f5"))
		draw_rect(Rect2(sk.position + Vector2(1, 1), Vector2(3, 5)), Color("#ffffff", 0.52))
		draw_line(Vector2(sk.position.x - 2, sk.end.y + 2), Vector2(sk.end.x + 2, sk.end.y + 2), Color("#8b7969"), 2.0)
	# warm facade plinth and corner trim
	draw_line(Vector2(r.position.x + 3, r.end.y - 3), Vector2(r.end.x - 3, r.end.y - 3), Color("#c8b99f"), 2.0)
	_awning(b, roof)
	_door_mat(b, roof.lightened(0.2))


func _market(b: Building) -> void:
	var r := _footprint(b)
	_shadow(r)
	draw_rect(r, Color("#f2efe6"))
	var rr := r.grow(-3)
	var x := rr.position.x
	var i := 0
	while x < rr.end.x:
		var wd := minf(16.0, rr.end.x - x)
		draw_rect(Rect2(x, rr.position.y, wd, rr.size.y), Color("#4caf6a") if i % 2 == 0 else Color("#f4f1e6"))
		x += 16.0
		i += 1
	draw_rect(rr, Color("#2f6f45"), false, 2.0)
	var c := rr.get_center() - Vector2(0, 10)
	draw_circle(c, 11, Color("#e63946"))
	draw_circle(c + Vector2(-3, -4), 3, Color(1, 1, 1, 0.5))
	draw_line(c + Vector2(0, -10), c + Vector2(4, -17), Color("#5b3a1e"), 2.0)
	draw_circle(c + Vector2(7, -15), 4, Color("#4caf50"))
	for k in 3:
		Style.rrect(self, Rect2(rr.position.x + 10 + k * 22, rr.end.y - 22, 16, 12), Color("#c8935a"), 2.0)
	_label(b, rr, 12.0)
	_awning(b, Color("#2f9c5a"))
	_door_mat(b, Color("#2f9c5a"))


func _cafe(b: Building) -> void:
	var r := _footprint(b)
	_shadow(r)
	draw_rect(r, Color("#efe2cf"))
	_gable(r.grow(-3), Color("#a8553d"))
	var c := r.get_center() - Vector2(0, 2)
	Style.rrect(self, Rect2(c + Vector2(-9, -8), Vector2(18, 16)), Color("#fff6e8"), 4.0)
	draw_arc(c + Vector2(11, 0), 6, -PI * 0.5, PI * 0.5, 10, Color("#fff6e8"), 3.0)
	for k in 2:
		var sx := c.x - 4 + k * 8
		draw_arc(Vector2(sx, c.y - 14), 4, 0.5, 2.8, 8, Color(1, 1, 1, 0.8), 1.5)
	_label(b, r.grow(-3), 16.0)
	# patio on the east side
	var px := r.end.x + 10.0
	for k in 2:
		var tc := Vector2(px + 14, r.position.y + 22 + k * 34)
		draw_circle(tc + Vector2(3, 4), 17, Style.SHADOW)
		draw_circle(tc, 17, Color("#e85d75") if k == 0 else Color("#f4a261"))
		for a in 8:
			var ang := TAU * float(a) / 8.0
			draw_line(tc, tc + Vector2(cos(ang), sin(ang)) * 17.0, Color(1, 1, 1, 0.5), 1.0)
		draw_circle(tc, 3, Color("#7a4a32"))
	_awning(b, Color("#d4603f"))
	_door_mat(b, Color("#d4603f"))


func _workshop(b: Building) -> void:
	var r := _footprint(b)
	_shadow(r)
	draw_rect(r, Color("#8f98a3"))
	var rr := r.grow(-3)
	draw_rect(rr, Color("#a9b2bd"))
	var x := rr.position.x
	while x < rr.end.x - 8:
		draw_rect(Rect2(x, rr.position.y, 8, rr.size.y), Color("#b8c1cb"))
		draw_line(Vector2(x + 8, rr.position.y), Vector2(x + 8, rr.end.y), Color("#7f8894"), 1.5)
		x += 24.0
	draw_rect(rr, Color("#5f6872"), false, 2.0)
	for k in 3:
		var vp := Vector2(rr.position.x + 24 + k * 56, rr.end.y - 28)
		draw_circle(vp, 9, Color("#6f7883"))
		draw_circle(vp, 5, Color("#3c434c"))
	var ch := Rect2(rr.end.x - 40, rr.position.y + 10, 18, 18)
	draw_rect(ch, Color("#b0553b"))
	draw_rect(ch.grow(-4), Color("#2d2a2a"))
	var gc := Vector2(rr.position.x + 50, rr.position.y + 44)
	draw_circle(gc, 14, Color("#444c57"))
	for a in 8:
		var ang := TAU * float(a) / 8.0
		draw_line(gc, gc + Vector2(cos(ang), sin(ang)) * 19.0, Color("#444c57"), 6.0)
	draw_circle(gc, 7, Color("#a9b2bd"))
	_label(b, rr, 20.0)
	var dx := float(b.door.x * Style.T)
	for i in 6:
		draw_rect(Rect2(dx - 8 + i * 8, r.end.y - 6, 8, 6), Color("#f2c230") if i % 2 == 0 else Color("#2d2a2a"))
	_door_mat(b, Color("#f2c230"))


func _townhall(b: Building) -> void:
	var r := _footprint(b)
	_shadow(r)
	draw_rect(r, Color("#e8e4da"))
	var rr := r.grow(-3)
	_gable(rr, Color("#5d7aa6"))
	var c := rr.get_center() - Vector2(0, 8)
	draw_circle(c, 14, Color("#f7f4ea"))
	draw_arc(c, 14, 0, TAU, 24, Color("#34495e"), 2.0)
	draw_line(c, c + Vector2(0, -9), Color("#34495e"), 2.0)
	draw_line(c, c + Vector2(6, 2), Color("#34495e"), 2.0)
	var fp := Vector2(rr.end.x - 14, rr.position.y + 8)
	draw_line(fp, fp + Vector2(0, 22), Color("#6b6b6b"), 2.0)
	draw_rect(Rect2(fp + Vector2(1, 0), Vector2(12, 8)), Color("#e63946"))
	_label(b, rr, 24.0)
	for i in 5:
		draw_circle(Vector2(r.position.x + 20 + i * 24, r.end.y - 6), 4, Color("#faf8f2"))
	_door_mat(b, Color("#5d7aa6"))


func _barn(b: Building) -> void:
	var r := _footprint(b)
	_shadow(r)
	draw_rect(r, Color("#b3392f"))
	_gable(r.grow(-3), Color("#c1443a"))
	var dc := Vector2(float(b.door.x * Style.T) + 16.0, r.position.y + 14)
	draw_rect(Rect2(dc + Vector2(-12, -6), Vector2(24, 16)), Color("#f5efe0"))
	draw_line(dc + Vector2(-12, -6), dc + Vector2(12, 10), Color("#b3392f"), 2.0)
	draw_line(dc + Vector2(12, -6), dc + Vector2(-12, 10), Color("#b3392f"), 2.0)
	var silo := Vector2(r.end.x + 22, r.position.y + 34)
	draw_circle(silo + Vector2(5, 6), 18, Style.SHADOW)
	draw_circle(silo, 18, Color("#c9ced6"))
	draw_circle(silo, 11, Color("#aeb5bf"))
	draw_circle(silo, 4, Color("#8b93a0"))
	for k in 3:
		var hb := Vector2(r.position.x + 20 + k * 30, r.end.y + 22)
		draw_circle(hb, 10, Color("#e6c35c"))
		draw_arc(hb, 10, 0.0, TAU, 16, Color("#b99a3d"), 1.5)
	draw_string(font, Vector2(r.position.x, r.end.y - 6), b.name, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 11, Color(1, 1, 1, 0.95))
	_door_mat(b, Color("#d9d0b8"))


# ------------------------------------------------------------------ decor
func _tree(x: int, y: int, v: int) -> void:
	var T := Style.T
	var c := Vector2(x * T + 16, y * T + 18)
	Style.ellipse(self, c + Vector2(7, 12), 15, 7, Style.SHADOW)
	draw_rect(Rect2(c + Vector2(-3, 2), Vector2(6, 12)), Color("#7a5230"))
	if v == 1:
		for i in 3:
			var w := 15.0 - i * 3.5
			var yy := c.y - 6.0 - i * 8.0
			draw_colored_polygon(PackedVector2Array([Vector2(c.x - w, yy + 12), Vector2(c.x + w, yy + 12), Vector2(c.x, yy - 4)]), Color("#2f8f5b").lightened(i * 0.08))
	else:
		var base := Color("#3b9256") if v == 0 else Color("#e79bb3")
		# Overlapping canopy clusters create a fuller, hand-painted tree silhouette.
		draw_circle(c + Vector2(-8, -2), 12, base.darkened(0.22))
		draw_circle(c + Vector2(8, -2), 12, base.darkened(0.16))
		draw_circle(c + Vector2(0, -10), 14, base)
		draw_circle(c + Vector2(-3, -13), 7, base.lightened(0.22))
		draw_circle(c + Vector2(7, -8), 4, base.lightened(0.12))
		draw_circle(c + Vector2(-10, -3), 3, base.lightened(0.10))


func _lamp(x: int, y: int) -> void:
	var p := Vector2(x * Style.T + 26, y * Style.T + 6)
	draw_circle(p + Vector2(3, 3), 5, Style.SHADOW)
	draw_circle(p, 3.5, Color("#39414d"))
	draw_circle(p, 2.0, Color("#ffe9a8"))


func _bench(x: int, y: int) -> void:
	var p := Vector2(x * Style.T + 4, y * Style.T + 10)
	draw_rect(Rect2(p + Vector2(2, 3), Vector2(24, 10)), Style.SHADOW)
	draw_rect(Rect2(p, Vector2(24, 9)), Color("#9a6b43"))
	draw_rect(Rect2(p + Vector2(0, 2), Vector2(24, 2)), Color("#b98757"))
	draw_rect(Rect2(p + Vector2(1, 9), Vector2(3, 4)), Color("#4a4f58"))
	draw_rect(Rect2(p + Vector2(20, 9), Vector2(3, 4)), Color("#4a4f58"))
