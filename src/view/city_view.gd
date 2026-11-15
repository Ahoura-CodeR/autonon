class_name CityView
extends Node3D
## Real 3D presentation layer. Simulation remains in World and is not modified by rendering.
var world: World
var actors: CityActors3D
var lighting: CityLighting
var alpha: float = 1.0
var ground_y := 0.0
var _geo: Node3D
var _building_nodes: Dictionary = {}
var _citizen_nodes: Dictionary = {}
var _camera: Camera3D
var _glass: StandardMaterial3D
var _lamp_head: StandardMaterial3D
var _fx_nodes: Dictionary = {}
var _fx_want: Dictionary = {}
var _styles: Dictionary = {}
var _cut: Array = []
var _fx_timer := 0.0
var _fx_clock := 0.0
## Boxes and cylinders are collected here and flushed into one MultiMesh per material:
## the city was ~3300 separate MeshInstance3D, which is where the draw calls went.
var _batch: Dictionary = {}
var _batching := true
var _mat_cache: Dictionary = {}
var _cyl_meshes: Dictionary = {}
var _ground_batch: Dictionary = {}
const MODELS_JSON := "res://data/models.json"
var _models: Dictionary = {}


## data/models.json is optional: no file, no entry or no .glb all fall back to procedural.
func _load_models() -> Dictionary:
	if not FileAccess.file_exists(MODELS_JSON):
		return {}
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(MODELS_JSON))
	if typeof(raw) != TYPE_DICTIONARY:
		return {}
	var group: Variant = (raw as Dictionary).get("buildings")
	return group as Dictionary if typeof(group) == TYPE_DICTIONARY else {}


func _model_for(btype: String) -> String:
	var p := str(_models.get(btype, ""))
	return p if p != "" and ResourceLoader.exists(p) else ""

func _ready() -> void:
	lighting = CityLighting.new()
	lighting.name = "Lighting"
	add_child(lighting)

func setup(w: World) -> void:
	world = w
	_cut.clear()
	if is_instance_valid(_smoke):
		_smoke.queue_free()
		_smoke = null
	if _geo != null:
		_geo.queue_free()
	_geo = Node3D.new()
	_geo.name = "City"
	add_child(_geo)
	lighting.setup(world)
	lighting.free_lamps()
	if actors != null:
		actors.queue_free()
		actors = null
	_build_ground()
	_build_road_marks()
	_flush_ground()
	_build_buildings()
	_build_decor()
	lighting.glass = _glass
	actors = CityActors3D.new()
	actors.name = "Citizens3D"
	add_child(actors)
	actors.setup(self, world)
	_build_cars()

func _mat(hex: String, roughness := 0.9, metallic := 0.0) -> StandardMaterial3D:
	var key := "%s|%.2f|%.2f" % [hex, roughness, metallic]
	if _mat_cache.has(key):
		return _mat_cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(hex)
	m.roughness = roughness
	m.metallic = metallic
	_mat_cache[key] = m
	return m

func _emissive(hex: String, glow: Color, strength: float) -> StandardMaterial3D:
	var m: StandardMaterial3D = _mat(hex, 0.35).duplicate()   # cache is shared; this one gets mutated
	m.emission_enabled = true
	m.emission = glow
	m.emission_energy_multiplier = strength
	return m

func _box(parent: Node3D, pos: Vector3, size: Vector3, material: Material, name := "Block", rot := Vector3.ZERO) -> MeshInstance3D:
	if _batching:
		_push(material, Transform3D(Basis.from_euler(rot).scaled(size), pos))
		return null
	var mi := MeshInstance3D.new()
	mi.name = name
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.material_override = material
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi

## Ground strips and road paint are flat quads that never move, so they share one MultiMesh per
## material instead of one MeshInstance3D each -- there are ~1.8k of them and each was a draw call.
func _ground_plane(pos: Vector3, size: Vector2, material: Material) -> void:
	var key := material.get_instance_id()
	if not _ground_batch.has(key):
		_ground_batch[key] = {"mat": material, "items": []}
	var items: Array = (_ground_batch[key] as Dictionary)["items"]
	items.append({"pos": pos, "size": size})


func _flush_ground() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE
	for key in _ground_batch.keys():
		var entry: Dictionary = _ground_batch[key]
		var items: Array = entry["items"]
		if items.is_empty():
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = plane
		mm.instance_count = items.size()
		for i in items.size():
			var it: Dictionary = items[i]
			var sz: Vector2 = it["size"]
			mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(sz.x, 1.0, sz.y)), it["pos"]))
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = entry["mat"]
		_geo.add_child(mmi)
	_ground_batch.clear()

func _build_ground() -> void:
	var ms := world.map_size
	# apron: the map used to end in a hard dark void at the frame edge, so wrap it in a wider
	# ring of the same grass colour and let the fog fade it out
	_ground_plane(Vector3(ms.x * 0.5, -0.30, ms.y * 0.5), Vector2(ms.x + 600.0, ms.y + 600.0), _mat("#7b9a6d"))
	_ground_plane(Vector3(ms.x * 0.5, -0.12, ms.y * 0.5), Vector2(ms.x, ms.y), _mat("#7b9a6d"))
	var grass_alt := _mat("#87a578")
	var road := _mat("#4d585a", 0.95)
	var sidewalk := _mat("#c9c1ae")
	for y in ms.y:
		for x in ms.x:
			var g := world.ground_at(x,y)
			if g == 1:
				_ground_plane(Vector3(x+0.5, -0.045, y+0.5), Vector2(1.02,1.02), road)
			elif g == 2:
				_ground_plane(Vector3(x+0.5, -0.035, y+0.5), Vector2(1.01,1.01), sidewalk)
			elif Style.hash2(x/3,y/3) < 0.38:
				_ground_plane(Vector3(x+0.5,-0.105,y+0.5),Vector2(0.98,0.98),grass_alt)

func _build_road_marks() -> void:
	var paint := _mat("#e8e2cf", 0.95)
	for r in world.cfg["roads"]:
		var x := int(r[0]); var y := int(r[1]); var rw := int(r[2]); var rh := int(r[3])
		if rw >= rh:
			var cy := float(y) + float(rh) * 0.5
			var i := 0
			while i + 2 < rw:
				_ground_plane(Vector3(float(x + i) + 1.0, -0.03, cy), Vector2(1.0, 0.12), paint)
				i += 4
		else:
			var cx := float(x) + float(rw) * 0.5
			var j := 0
			while j + 2 < rh:
				_ground_plane(Vector3(cx, -0.03, float(y + j) + 1.0), Vector2(0.12, 1.0), paint)
				j += 4


func _build_buildings() -> void:
	_load_styles()
	_models = _load_models()
	_glass = _emissive("#9fd0cf", Color("#ffcf8a"), 0.0)
	for b in world.building_list:
		var model_path := _model_for(b.type)
		if model_path != "":
			var packed := load(model_path) as PackedScene
			if packed != null:
				var m := packed.instantiate() as Node3D
				if m != null:
					var r: Rect2i = b.solid_rect if b.solid_rect.has_area() else b.zone
					if r.has_area():
						m.position = Vector3(r.position.x + r.size.x * 0.5, 0.0, r.position.y + r.size.y * 0.5)
					var holder := Node3D.new()
					holder.name = "Building_%d_%s" % [b.id, b.type]
					holder.add_child(m)
					_geo.add_child(holder)
					_building_nodes[b.id] = holder
					continue
		var root := Node3D.new()
		root.name = "Building_%d_%s" % [b.id, b.type]
		_geo.add_child(root)
		_building_nodes[b.id] = root
		var st := _style_for(b.type)
		if str(st.get("roof", "none")) == "none":
			_build_open_space(root, b, st)
			continue
		_build_block(root, b, st)


## Appearance per building type comes from data/buildings.json so new types need no code.
func _load_styles() -> void:
	if not _styles.is_empty():
		return
	var f := FileAccess.open("res://data/buildings.json", FileAccess.READ)
	if f == null:
		return
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	if typeof(parsed) == TYPE_DICTIONARY:
		_styles = (parsed as Dictionary).get("types", {})


func _style_for(btype: String) -> Dictionary:
	if _styles.is_empty():
		_load_styles()
	if _styles.has(btype):
		return _styles[btype]
	if _styles.has("house"):
		return _styles["house"]
	return {}


var _solid_outline: StandardMaterial3D


## Same inverted-hull trick as the citizens: walls and roofs share one dark shell so the city
## silhouettes read as drawn shapes instead of flat shaded boxes.
func _outline_shell() -> StandardMaterial3D:
	if _solid_outline == null:
		_solid_outline = StandardMaterial3D.new()
		_solid_outline.albedo_color = Color(0.07, 0.08, 0.09)
		_solid_outline.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_solid_outline.cull_mode = BaseMaterial3D.CULL_FRONT
		_solid_outline.grow = true
		_solid_outline.grow_amount = 0.02
		_solid_outline.no_depth_test = false
	return _solid_outline


## Not cached: the cutaway fades these per building, so sharing one would fade the whole street.
func _solid_mat(hex: String) -> StandardMaterial3D:
	var m := _mat(hex, 0.95).duplicate()
	m.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX
	m.metallic_specular = 0.15
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.next_pass = _outline_shell()
	return m


func _cyl(parent: Node3D, pos: Vector3, top_r: float, bot_r: float, height: float, mat: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	if _batching:
		var key := "cyl|%s|%.3f|%.3f|%.2f" % [mat.get_instance_id(), top_r, bot_r, height]
		var mesh: Mesh = _cyl_meshes.get(key)
		if mesh == null:
			var cm := CylinderMesh.new()
			cm.top_radius = top_r; cm.bottom_radius = bot_r; cm.height = height; cm.radial_segments = 12
			_cyl_meshes[key] = cm
			mesh = cm
		_push(mat, Transform3D(Basis.from_euler(rot), pos), mesh)
		return null
	var n := MeshInstance3D.new()
	var m := CylinderMesh.new()
	m.top_radius = top_r; m.bottom_radius = bot_r; m.height = height; m.radial_segments = 12
	n.mesh = m; n.material_override = mat; n.position = pos
	n.rotation = rot
	parent.add_child(n)
	return n


## Collects one instance for a material; a unit cube scaled by the transform means a single shared mesh.
func _push(mat: Material, xf: Transform3D, mesh: Mesh = null) -> void:
	var id: int = mat.get_instance_id()
	if not _batch.has(id):
		_batch[id] = {"mat": mat, "xf": [], "mesh": mesh}
	var d: Dictionary = _batch[id]
	if mesh != null and d["mesh"] == null:
		d["mesh"] = mesh
	(d["xf"] as Array).append(xf)


## One MultiMeshInstance3D per material instead of one MeshInstance3D per box.
func _flush_batch(parent: Node3D) -> void:
	var unit := BoxMesh.new()
	unit.size = Vector3.ONE
	for id in _batch:
		var d: Dictionary = _batch[id]
		var xf: Array = d["xf"]
		if xf.is_empty():
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = d["mesh"] if d["mesh"] != null else unit
		mm.instance_count = xf.size()
		for i in xf.size():
			mm.set_instance_transform(i, xf[i])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = d["mat"]
		parent.add_child(mmi)
	_batch.clear()


func _build_block(root: Node3D, b: Building, st: Dictionary) -> void:
	var r: Rect2i = b.solid_rect if b.solid_rect.has_area() else b.zone
	if not r.has_area():
		return
	var center := Vector3(r.position.x + r.size.x * 0.5, 0.0, r.position.y + r.size.y * 0.5)
	var w := float(r.size.x) * 0.86
	var d := float(r.size.y) * 0.86
	var h := float(st.get("h", 2.6)) + Style.hash2(b.id, 3) * 0.2
	var trim := _solid_mat(str(st.get("trim", "#6b5340")))
	var wall := _solid_mat(str(st.get("wall", "#efe4cf")))
	var roof_colors: Array = st.get("roofc", ["#a9714f"])
	var roof_mat := _solid_mat(str(roof_colors[b.id % roof_colors.size()]))
	_box(root, center + Vector3(0, 0.07, 0), Vector3(w + 0.16, 0.14, d + 0.16), trim, "Plinth")
	_box(root, center + Vector3(0, h * 0.5 + 0.14, 0), Vector3(w, h, d), wall, "Facade")
	var roof_kind := str(st.get("roof", "flat"))
	if int(st.get("wings", 1)) >= 2:
		# L-shaped massing so civic buildings do not read as the same box as a house
		var w2 := w * 0.62
		var h2 := h * 0.66
		_box(root, Vector3(center.x - w * 0.5 - w2 * 0.42, h2 * 0.5 + 0.14, center.z + d * 0.18), Vector3(w2, h2, d * 0.62), wall, "Wing")
		_box(root, Vector3(center.x - w * 0.5 - w2 * 0.42, h2 + 0.22, center.z + d * 0.18), Vector3(w2 + 0.2, 0.16, d * 0.62 + 0.2), roof_mat, "WingRoof")
	_build_roof(root, center, w, d, h + 0.14, roof_kind, roof_mat, trim)
	if roof_kind != "gable":
		_roof_details(root, center, w, d, h + 0.14, trim)
	_build_openings(root, b, center, w, d, h + 0.14, trim)
	_build_feature(root, b, center, w, d, h + 0.14, st, trim)
	_furnish(root, center, w, d, str(st.get("interior", "home")), wall, trim)
	# one warm ceiling lamp per interior room so the cutaway view is not flat-lit
	var bulb := OmniLight3D.new()
	bulb.position = center + Vector3(0, h * 0.82, 0)
	bulb.light_color = Color("#ffdca8")
	bulb.light_energy = 0.55
	bulb.omni_range = maxf(w, d) * 0.85
	bulb.shadow_enabled = false
	bulb.visible = false   # one light per room is 6fps; it only matters once the cutaway opens the roof
	root.add_child(bulb)
	_cut.append({"center": center + Vector3(0.0, h * 0.5, 0.0), "mats": [wall, roof_mat], "last": -1.0, "bulb": bulb})
	_flush_batch(root)


func _build_roof(root: Node3D, center: Vector3, w: float, d: float, top: float, kind: String, roof_mat: Material, trim: Material) -> void:
	match kind:
		"gable":
			var rise := clampf(w * 0.32, 0.45, 0.85)
			var half := w * 0.5
			var slope := sqrt(half * half + rise * rise) * 1.04
			var ang := atan2(rise, half)
			for side in [-1.0, 1.0]:
				_box(root, Vector3(center.x + side * half * 0.5, top + rise * 0.5, center.z), Vector3(slope, 0.11, d + 0.3), roof_mat, "Roof", Vector3(0, 0, -ang * side))
		"hip":
			_cyl(root, Vector3(center.x, top + 0.45, center.z), 0.02, maxf(w, d) * 0.72, 0.9, roof_mat, Vector3(0, PI * 0.25, 0))
			_box(root, Vector3(center.x, top + 0.08, center.z), Vector3(w + 0.2, 0.16, d + 0.2), trim, "Eave")
		_:
			_box(root, Vector3(center.x, top + 0.09, center.z), Vector3(w + 0.24, 0.18, d + 0.24), roof_mat, "Roof")
			# low parapet so flat roofs still read as buildings from above
			for side in [-1.0, 1.0]:
				_box(root, Vector3(center.x + side * (w + 0.24) * 0.5, top + 0.22, center.z), Vector3(0.08, 0.26, d + 0.24), trim, "Parapet")
				_box(root, Vector3(center.x, top + 0.22, center.z + side * (d + 0.24) * 0.5), Vector3(w + 0.24, 0.26, 0.08), trim, "Parapet")


## Rooftop clutter (AC units, vents, skylight) so flat roofs are not bare plates from above.
func _roof_details(root: Node3D, center: Vector3, w: float, d: float, top: float, trim: Material) -> void:
	var metal := _mat("#9aa2a0", 0.7, 0.25)
	for side in [-1.0, 1.0]:
		_box(root, Vector3(center.x + side * w * 0.22, top + 0.42, center.z - d * 0.16), Vector3(0.6, 0.5, 0.5), metal, "AC")
		_cyl(root, Vector3(center.x + side * w * 0.22, top + 0.68, center.z - d * 0.16), 0.24, 0.24, 0.06, trim)
	_box(root, Vector3(center.x, top + 0.36, center.z + d * 0.24), Vector3(w * 0.34, 0.28, d * 0.24), _glass, "Skylight")
	_cyl(root, Vector3(center.x - w * 0.34, top + 0.5, center.z + d * 0.2), 0.08, 0.08, 0.7, metal)


func _build_openings(root: Node3D, b: Building, center: Vector3, w: float, d: float, h: float, trim: Material) -> void:
	var front_z := center.z + d * 0.5 + 0.01
	var rows := 1 if h < 3.2 else 2
	var shutter := _mat("#8f7f6a", 0.95)
	for row in rows:
		var wy := h * (0.32 if rows == 1 else 0.28 + 0.30 * float(row))
		for sx in [-1.0, 1.0]:
			var wx: float = center.x + float(sx) * w * 0.27
			_box(root, Vector3(wx, wy, front_z), Vector3(0.46, 0.52, 0.04), trim, "WindowFrame")
			_box(root, Vector3(wx, wy, front_z + 0.03), Vector3(0.36, 0.42, 0.05), _glass, "Window")
			for sh in [-1.0, 1.0]:
				_box(root, Vector3(wx + float(sh) * 0.29, wy, front_z + 0.02), Vector3(0.1, 0.46, 0.05), shutter, "Shutter")
			_box(root, Vector3(wx, wy - 0.3, front_z + 0.06), Vector3(0.5, 0.06, 0.14), trim, "Sill")
			var wz: float = center.z + float(sx) * d * 0.27
			_box(root, Vector3(center.x + w * 0.5 + 0.01, wy, wz), Vector3(0.04, 0.52, 0.46), trim, "WindowFrameSide")
			_box(root, Vector3(center.x + w * 0.5 + 0.03, wy, wz), Vector3(0.05, 0.42, 0.36), _glass, "WindowSide")
	# porch: two posts and a little canopy read at any zoom
	for sx in [-1.0, 1.0]:
		_box(root, Vector3(center.x + sx * 0.62, h * 0.26, front_z + 0.42), Vector3(0.09, h * 0.5, 0.09), trim, "PorchPost")
	_box(root, Vector3(center.x, h * 0.52, front_z + 0.45), Vector3(1.5, 0.1, 0.8), trim, "PorchRoof")
	_box(root, Vector3(center.x, h * 0.34, front_z + 0.01), Vector3(0.5, h * 0.62, 0.06), trim, "Door")
	_box(root, Vector3(center.x + 0.13, h * 0.36, front_z + 0.05), Vector3(0.06, 0.06, 0.03), _mat("#d8c27a", 0.6), "Handle")
	_box(root, Vector3(center.x, 0.16, front_z + 0.14), Vector3(0.75, 0.12, 0.3), trim, "Step")
	var hedge := _mat("#5f8a5c", 0.98)
	for sx in [-1.0, 1.0]:
		_box(root, Vector3(center.x + sx * w * 0.4, 0.22, front_z + 0.2), Vector3(0.7, 0.34, 0.3), hedge, "Hedge")


func _build_feature(root: Node3D, b: Building, center: Vector3, w: float, d: float, h: float, st: Dictionary, trim: Material) -> void:
	var front_z := center.z + d * 0.5 + 0.02
	match str(st.get("feature", "")):
		"awning":
			_box(root, Vector3(center.x, h * 0.72, front_z + 0.34), Vector3(w * 0.78, 0.08, 0.68), _mat("#d9a05b", 0.85), "Awning", Vector3(-0.24, 0, 0))
			for sx in [-1.0, 1.0]:
				_box(root, Vector3(center.x + sx * w * 0.36, h * 0.36, front_z + 0.6), Vector3(0.06, h * 0.72, 0.06), trim, "Post")
			_box(root, Vector3(center.x, h * 0.95, front_z), Vector3(w * 0.5, 0.24, 0.06), _mat("#3f5a55", 0.8), "Sign")
		"chimney":
			_box(root, Vector3(center.x + w * 0.24, h + 0.8, center.z - d * 0.18), Vector3(0.24, 0.9, 0.24), trim, "Chimney")
		"tower":
			_box(root, Vector3(center.x, h + 0.85, center.z), Vector3(0.9, 1.6, 0.9), trim, "Tower")
			_cyl(root, Vector3(center.x, h + 1.85, center.z), 0.02, 0.62, 0.5, _mat("#8f6a52", 0.8))
			_box(root, Vector3(center.x + 0.35, h + 2.25, center.z), Vector3(0.6, 0.34, 0.03), _mat("#d9736a", 0.8), "Flag")
		"clock":
			_cyl(root, Vector3(center.x, h * 0.82, front_z + 0.04), 0.26, 0.26, 0.06, _mat("#f4efe0", 0.7), Vector3(PI * 0.5, 0, 0))
			_box(root, Vector3(center.x, h * 0.82, front_z + 0.08), Vector3(0.03, 0.18, 0.02), trim, "ClockHand")
		"columns":
			for sx in [-1.0, -0.35, 0.35, 1.0]:
				_cyl(root, Vector3(center.x + sx * w * 0.38, h * 0.45, front_z + 0.22), 0.09, 0.11, h * 0.9, _mat("#efe7d4", 0.9))
			_box(root, Vector3(center.x, h * 0.92, front_z + 0.22), Vector3(w * 0.95, 0.18, 0.4), trim, "Portico")
		"cross":
			_box(root, Vector3(center.x, h * 0.78, front_z), Vector3(0.55, 0.16, 0.05), _mat("#c85a5a", 0.7), "CrossH")
			_box(root, Vector3(center.x, h * 0.78, front_z), Vector3(0.16, 0.55, 0.05), _mat("#c85a5a", 0.7), "CrossV")
		"bars":
			for sx in [-1.0, 1.0]:
				for k in 4:
					_box(root, Vector3(center.x + sx * w * 0.27 + (float(k) - 1.5) * 0.07, h * 0.3, front_z + 0.05), Vector3(0.02, 0.4, 0.03), trim, "Bar")
		"marquee":
			_box(root, Vector3(center.x, h * 0.86, front_z + 0.12), Vector3(w * 0.72, 0.6, 0.12), _mat("#c9556b", 0.7), "Marquee")
			for k in 5:
				_cyl(root, Vector3(center.x - w * 0.28 + float(k) * w * 0.14, h * 0.86, front_z + 0.2), 0.05, 0.05, 0.05, _emissive("#ffe9a8", Color("#ffd166"), 2.0))
		"silo":
			_cyl(root, Vector3(center.x + w * 0.62, 1.1, center.z - d * 0.2), 0.4, 0.5, 2.2, _mat("#cfc3a6", 0.9))
			_cyl(root, Vector3(center.x + w * 0.62, 2.3, center.z - d * 0.2), 0.02, 0.55, 0.5, _mat("#8f6a52", 0.85))
		"fountain":
			_cyl(root, Vector3(center.x, 0.22, center.z), 1.1, 1.2, 0.44, _mat("#cfc8b4", 0.9))
			_cyl(root, Vector3(center.x, 0.46, center.z), 1.0, 1.0, 0.06, _mat("#78b8c4", 0.25, 0.1))
			_cyl(root, Vector3(center.x, 0.85, center.z), 0.14, 0.2, 0.8, _mat("#cfc8b4", 0.9))


## Interiors only show once the cutaway fades the roof; they are always in the scene but occluded.
func _furnish(root: Node3D, center: Vector3, w: float, d: float, kind: String, wall: Material, trim: Material) -> void:
	var wood := _mat("#9c7248", 0.92)
	var dark := _mat("#5d4a3a", 0.92)
	var cloth := _mat("#7fa8b8", 0.95)
	var floor_mat := _mat("#d8cdb6", 0.98)
	_box(root, Vector3(center.x, 0.16, center.z), Vector3(w * 0.94, 0.04, d * 0.94), floor_mat, "Floor")
	match kind:
		"home":
			_box(root, Vector3(center.x - w * 0.24, 0.42, center.z - d * 0.22), Vector3(w * 0.44, 0.36, d * 0.42), cloth, "Bed")
			_box(root, Vector3(center.x + w * 0.22, 0.36, center.z + d * 0.2), Vector3(w * 0.34, 0.24, w * 0.34), wood, "Table")
			for sx in [-1.0, 1.0]:
				_box(root, Vector3(center.x + w * 0.22 + sx * w * 0.22, 0.26, center.z + d * 0.2), Vector3(0.16, 0.28, 0.16), dark, "Chair")
			_box(root, Vector3(center.x - w * 0.3, 1.2, center.z + d * 0.42), Vector3(w * 0.3, 0.5, 0.08), dark, "Shelf")
		"cafe":
			_box(root, Vector3(center.x, 0.4, center.z - d * 0.28), Vector3(w * 0.8, 0.4, 0.4), wood, "Counter")
			_cyl(root, Vector3(center.x + w * 0.2, 0.68, center.z - d * 0.28), 0.1, 0.12, 0.2, _emissive("#d8d2c4", Color("#8a7a68"), 0.4))
			for sx in [-1.0, 1.0]:
				for sz in [-1.0, 1.0]:
					_cyl(root, Vector3(center.x + sx * w * 0.2, 0.3, center.z + sz * d * 0.1), 0.22, 0.22, 0.06, wood)
					_box(root, Vector3(center.x + sx * w * 0.2 + 0.26, 0.24, center.z + sz * d * 0.1), Vector3(0.14, 0.24, 0.14), dark, "Stool")
		"market":
			_box(root, Vector3(center.x, 0.35, center.z - d * 0.25), Vector3(w * 0.85, 0.34, 0.5), wood, "Stall")
			for k in 3:
				_box(root, Vector3(center.x - w * 0.25 + float(k) * w * 0.24, 0.6, center.z + d * 0.1), Vector3(0.4, 0.3, 0.4), _mat(["#c98a5a", "#a8c07a", "#d5a2a2"][k], 0.9), "Crate")
		"workshop":
			_box(root, Vector3(center.x, 0.45, center.z + d * 0.2), Vector3(w * 0.8, 0.14, 0.6), wood, "Bench")
			_box(root, Vector3(center.x - w * 0.2, 0.8, center.z - d * 0.2), Vector3(0.7, 1.0, 0.7), _mat("#8a9094", 0.7, 0.3), "Machine")
			for k in 3:
				_box(root, Vector3(center.x + w * 0.26, 0.28 + float(k) * 0.22, center.z), Vector3(0.4, 0.2, 0.4), wood, "Crate")
		"hall":
			_box(root, Vector3(center.x, 0.42, center.z - d * 0.1), Vector3(w * 0.5, 0.36, 0.5), wood, "Desk")
			_box(root, Vector3(center.x, 0.26, center.z + d * 0.24), Vector3(w * 0.7, 0.24, 0.3), dark, "Bench")
			_cyl(root, Vector3(center.x - w * 0.34, 0.5, center.z + d * 0.3), 0.16, 0.2, 0.4, _mat("#6f9a6a", 0.95))
		"classroom":
			for row in 2:
				for col in 3:
					_box(root, Vector3(center.x - w * 0.26 + float(col) * w * 0.26, 0.34, center.z + d * 0.15 - float(row) * d * 0.26), Vector3(0.44, 0.12, 0.34), wood, "Desk")
			_box(root, Vector3(center.x, 1.0, center.z - d * 0.44), Vector3(w * 0.7, 0.6, 0.06), _mat("#3d4a44", 0.9), "Board")
		"library":
			for row in 3:
				_box(root, Vector3(center.x, 0.8, center.z - d * 0.3 + float(row) * d * 0.28), Vector3(w * 0.8, 1.1, 0.24), wood, "Shelf")
			_box(root, Vector3(center.x, 0.34, center.z + d * 0.32), Vector3(w * 0.5, 0.14, 0.3), wood, "Desk")
		"gym":
			for sx in [-1.0, 1.0]:
				_box(root, Vector3(center.x + sx * w * 0.22, 0.3, center.z), Vector3(0.5, 0.12, 1.4), dark, "Bench")
			_box(root, Vector3(center.x, 0.24, center.z + d * 0.3), Vector3(w * 0.8, 0.06, 0.8), cloth, "Mat")
			for k in 3:
				_cyl(root, Vector3(center.x - w * 0.34, 0.4, center.z - d * 0.3 + float(k) * 0.3), 0.09, 0.09, 0.3, _mat("#6f7a80", 0.6, 0.4))
		"hospital":
			for k in 3:
				_box(root, Vector3(center.x - w * 0.26 + float(k) * w * 0.26, 0.36, center.z), Vector3(0.7, 0.26, 1.4), _mat("#eef4f0", 0.9), "Bed")
			_box(root, Vector3(center.x, 0.9, center.z - d * 0.42), Vector3(w * 0.6, 0.5, 0.2), _mat("#cfd8d4", 0.9), "Cabinet")
		"bank":
			_box(root, Vector3(center.x, 0.42, center.z - d * 0.1), Vector3(w * 0.8, 0.36, 0.4), _mat("#c9b47a", 0.85), "Counter")
			_box(root, Vector3(center.x, 0.7, center.z + d * 0.3), Vector3(1.0, 1.2, 1.0), _mat("#8a8f86", 0.7, 0.3), "Vault")
		"court":
			_box(root, Vector3(center.x, 0.55, center.z - d * 0.2), Vector3(w * 0.5, 0.5, 0.5), wood, "Bench")
			for row in 2:
				_box(root, Vector3(center.x, 0.3 + float(row) * 0.0, center.z + d * 0.1 + float(row) * d * 0.2), Vector3(w * 0.7, 0.24, 0.26), dark, "Gallery")
		"prison":
			_box(root, Vector3(center.x, 0.34, center.z - d * 0.2), Vector3(0.6, 0.24, 1.2), _mat("#a89f8f", 0.95), "Cot")
			for k in 3:
				_box(root, Vector3(center.x + w * 0.3 + float(k) * 0.12, 0.9, center.z), Vector3(0.03, 1.6, d), dark, "Bars")
		"cinema":
			for row in 2:
				for col in 3:
					_box(root, Vector3(center.x - w * 0.26 + float(col) * w * 0.26, 0.28, center.z + 0.1 + float(row) * 0.5), Vector3(0.4, 0.36, 0.34), _mat("#7a4a52", 0.95), "Seat")
			_box(root, Vector3(center.x, 1.1, center.z - d * 0.45), Vector3(w * 0.85, 1.0, 0.06), _emissive("#f2eadf", Color("#ffffff"), 0.5), "Screen")
		"barn":
			for k in 3:
				_box(root, Vector3(center.x - w * 0.3 + float(k) * w * 0.3, 0.42, center.z + d * 0.2), Vector3(0.7, 0.5, 0.7), _mat("#cdb06a", 0.95), "Hay")
			_box(root, Vector3(center.x, 0.34, center.z - d * 0.25), Vector3(w * 0.6, 0.24, 0.5), wood, "Trough")


func _build_open_space(root: Node3D, b: Building, st: Dictionary) -> void:
	var ctr := b.zone.get_center()
	var center := Vector3(ctr.x, 0.0, ctr.y)
	var stone := _mat("#cfc8b4", 0.92)
	_cyl(root, center + Vector3(0, 0.2, 0), 1.2, 1.3, 0.4, stone)
	_cyl(root, center + Vector3(0, 0.42, 0), 1.05, 1.05, 0.08, _mat("#78b8c4", 0.25, 0.1))
	_cyl(root, center + Vector3(0, 0.82, 0), 0.14, 0.22, 0.75, stone)
	for k in 4:
		var a := TAU * float(k) / 4.0 + 0.4
		_box(root, center + Vector3(cos(a) * 2.6, 0.28, sin(a) * 2.6), Vector3(0.9, 0.12, 0.34), _mat("#946b45", 0.92), "Bench")
		_box(root, center + Vector3(cos(a) * 2.6, 0.12, sin(a) * 2.6), Vector3(0.12, 0.3, 0.3), _mat("#4b4b45", 0.95), "BenchLeg")
	_flush_batch(root)


## Cutaway: roofs and walls fade as the camera moves in, so interiors become visible.
func _update_cutaway() -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var cp := cam.position
	for item in _cut:
		var center: Vector3 = item["center"]
		var want: float = clampf((cp.distance_to(center) - 11.0) / 13.0, 0.0, 1.0)
		if absf(want - float(item["last"])) < 0.02:
			continue
		item["last"] = want
		var bulb: OmniLight3D = item.get("bulb")
		if bulb != null:
			bulb.visible = want < 0.85
		var alpha := 0.10 + 0.90 * want
		for raw in item["mats"]:
			var m: StandardMaterial3D = raw
			m.albedo_color.a = alpha
			m.cull_mode = BaseMaterial3D.CULL_DISABLED if alpha < 0.98 else BaseMaterial3D.CULL_BACK


var _trees: Array = []

const WIND_SHADER := """
shader_type spatial;
void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX.x += sin(TIME * 1.3 + wp.x * 0.7 + wp.z * 0.5) * 0.03 * wp.y;
	VERTEX.z += cos(TIME * 1.1 + wp.x * 0.5) * 0.02 * wp.y;
}
void fragment() { ALBEDO = pow(COLOR.rgb, vec3(2.2)); ROUGHNESS = 0.9; }
"""

## One MultiMesh per tree part (trunk, crown, pine cone) instead of ~4 nodes per tree; wind runs in the shader.
func _flush_trees() -> void:
	var sh := Shader.new(); sh.code = WIND_SHADER
	var mat := ShaderMaterial.new(); mat.shader = sh
	var parts: Dictionary = {}   # key -> {mesh, xf: Array[Transform3D], col: Array[Color]}
	var crowns := ["#477653", "#5b875b", "#6d925e"]
	for item in _trees:
		var p := Vector3(float(item["x"]) + 0.5, 0.0, float(item["y"]) + 0.5)
		var v: int = int(item["v"])
		var j: float = Style.hash2(int(item["x"]), int(item["y"]))
		var sc: float = 0.85 + j * 0.35
		var base := Basis(Vector3.UP, j * TAU).scaled(Vector3.ONE * sc)
		_tree_part(parts, "trunk", Transform3D(base, p + Vector3(0, 0.65 * sc, 0)), Color("#72523a"))
		var col := Color(crowns[v % 3]).lightened(j * 0.12)
		if v == 2:
			for i in 2:
				_tree_part(parts, "cone%d" % i, Transform3D(base, p + Vector3(0, (1.25 + float(i) * 0.62) * sc, 0)), col)
		else:
			_tree_part(parts, "crown%d" % v, Transform3D(base, p + Vector3(0, 1.55 * sc, 0)), col)
	for key in parts:
		var d: Dictionary = parts[key]
		var xf: Array = d["xf"]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = d["mesh"]
		mm.instance_count = xf.size()
		for i in xf.size():
			mm.set_instance_transform(i, xf[i])
			mm.set_instance_color(i, (d["col"] as Array)[i])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm; mmi.material_override = mat
		_geo.add_child(mmi)

func _tree_part(parts: Dictionary, key: String, xf: Transform3D, col: Color) -> void:
	if not parts.has(key):
		var mesh: Mesh
		if key == "trunk":
			var bm := BoxMesh.new(); bm.size = Vector3(0.16, 1.3, 0.16); mesh = bm
		elif key.begins_with("cone"):
			var cm := CylinderMesh.new(); cm.top_radius = 0.04
			cm.bottom_radius = 0.52 - float(key.substr(4).to_int()) * 0.14; cm.height = 0.95; mesh = cm
		else:
			var sm := SphereMesh.new(); sm.radius = 0.55 + float(key.substr(5).to_int()) * 0.06; sm.height = 1.25; mesh = sm
		parts[key] = {"mesh": mesh, "xf": [], "col": []}
	(parts[key]["xf"] as Array).append(xf)
	(parts[key]["col"] as Array).append(col)

## Grass tufts: one MultiMesh, three crossed quads per clump, only on grass tiles next to a road
## (the tile a viewer actually looks at). Placed from a hash so the seed still decides everything.
var _grass: Array = []


func _flush_grass() -> void:
	if _grass.is_empty():
		return
	var sh := Shader.new()
	sh.code = WIND_SHADER
	var mat := ShaderMaterial.new()
	mat.shader = sh
	var xf: Array = []
	var cols: Array = []
	for item in _grass:
		var base := Vector3(float(item["x"]) + 0.5, 0.0, float(item["y"]) + 0.5)
		var j: float = Style.hash2(int(item["x"]), int(item["y"]))
		var sc: float = 0.7 + j * 0.6
		for k in 3:
			var rot := Basis(Vector3.UP, j * TAU + float(k) * PI / 3.0).scaled(Vector3(sc, sc, sc))
			xf.append(Transform3D(rot, base + Vector3(0, 0.16 * sc, 0)))
			cols.append(Color("#88b06f").lightened(j * 0.18))
	var quad := QuadMesh.new()
	quad.size = Vector2(0.55, 0.34)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = quad
	mm.instance_count = xf.size()
	for i in xf.size():
		mm.set_instance_transform(i, xf[i])
		mm.set_instance_color(i, cols[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_geo.add_child(mmi)


func _build_decor() -> void:
	_lamp_head = _emissive("#f5d994", Color("#ffcf83"), 1.5)
	_grass.clear()
	var ms := world.map_size
	for y in range(1, ms.y - 1):
		for x in range(1, ms.x - 1):
			if world.ground_at(x, y) != 0:
				continue
			if Style.hash2(x * 7, y * 13) < 0.45:
				continue
			_grass.append({"x": x, "y": y})
	for item in world.decor:
		var x := float(item["x"])+0.5; var z := float(item["y"])+0.5
		match str(item["k"]):
			"tree":
				_trees.append(item)
			"lamp":
				var lamp := Node3D.new(); lamp.position=Vector3(x,0,z); _geo.add_child(lamp)
				_box(lamp,Vector3(0,0.9,0),Vector3(0.07,1.8,0.07),_mat("#424b4b"))
				_box(lamp,Vector3(0,1.85,0),Vector3(0.28,0.18,0.28),_lamp_head)
				lighting.add_lamp(Vector3(x,1.8,z))
			"bench":
				var bench := Node3D.new(); bench.position=Vector3(x,0,z); _geo.add_child(bench)
				_box(bench,Vector3(0,0.28,0),Vector3(0.8,0.12,0.28),_mat("#946b45"))
				for xx in [-0.28,0.28]: _box(bench,Vector3(xx,0.12,0),Vector3(0.07,0.28,0.07),_mat("#4b4b45"))
	_flush_trees()
	_flush_grass()

var _cars: Array[Node3D] = []
var _smoke: CPUParticles3D

func _build_cars() -> void:
	for c in _cars:
		c.queue_free()
	_cars.clear()
	var tints := ["#d9674f", "#4f86c6", "#e0b64a", "#6aa56a", "#f0ece0", "#8a6fb0"]
	for i in Traffic.CARS:
		var car := Node3D.new()
		var tint := _mat(tints[i % tints.size()], 0.5)
		var body := MeshInstance3D.new()
		var bm := BoxMesh.new(); bm.size = Vector3(0.5, 0.22, 0.9)
		body.mesh = bm; body.material_override = tint; body.position.y = 0.2
		var cab := MeshInstance3D.new()
		var cm := BoxMesh.new(); cm.size = Vector3(0.42, 0.2, 0.45)
		cab.mesh = cm; cab.material_override = _mat("#cfe6ea", 0.2); cab.position = Vector3(0, 0.4, -0.05)
		car.add_child(body); car.add_child(cab)
		for sx in [-0.26, 0.26]:
			for sz in [-0.28, 0.28]:
				var wh := MeshInstance3D.new()
				var wm := CylinderMesh.new(); wm.top_radius = 0.1; wm.bottom_radius = 0.1; wm.height = 0.08
				wh.mesh = wm; wh.material_override = _mat("#2b2b2b"); wh.rotation.z = PI * 0.5
				wh.position = Vector3(sx, 0.1, sz)
				car.add_child(wh)
		add_child(car)
		_cars.append(car)
	_smoke = CPUParticles3D.new()
	_smoke.position = Vector3(Traffic.CROSSING.x, 0.5, Traffic.CROSSING.y)
	_smoke.amount = 24; _smoke.lifetime = 2.0; _smoke.direction = Vector3.UP; _smoke.spread = 25.0
	_smoke.initial_velocity_min = 0.4; _smoke.initial_velocity_max = 0.8; _smoke.gravity = Vector3.ZERO
	var sm := SphereMesh.new(); sm.radius = 0.15; sm.height = 0.3
	_smoke.mesh = sm; _smoke.material_override = _mat("#8a8a8a")
	_smoke.emitting = false
	add_child(_smoke)

func _update_cars() -> void:
	var t := float(world.tick) + alpha
	var crash := world.tick < world.crash_until
	for i in _cars.size():
		var s := Traffic.car_at(i, t)
		var p: Vector2 = s["pos"]
		_cars[i].position = Vector3(p.x, 0.0, p.y)
		_cars[i].rotation.y = float(s["yaw"])
		_cars[i].visible = not (crash and p.distance_to(Traffic.CROSSING) < 1.5)
	_smoke.emitting = crash

func _process(_delta: float) -> void:
	if world != null and not _cars.is_empty(): _update_cars()
	if actors != null: actors.update_citizens(alpha)
	if world != null:
		_update_cutaway()
		_update_event_fx(_delta)

## Wall height per building type; event effects reuse it to sit on the roof.
func _building_height(b: Building) -> float:
	var st := _style_for(b.type)
	return float(st.get("h", 2.6)) + 0.14

## Flames over a burning building and coloured lights during the festival; rebuilt only when events change.
func _update_event_fx(delta: float) -> void:
	_fx_clock += delta
	_fx_timer -= delta
	if _fx_timer > 0.0:
		return
	_fx_timer = 0.25
	var want: Dictionary = {}
	for ev in world.active_events:
		var t := str(ev["type"])
		if t == "fire" or t == "festival":
			want[t] = int(ev.get("building", -1))
	if want != _fx_want:
		_fx_want = want
		for k in _fx_nodes.keys():
			(_fx_nodes[k] as Node3D).queue_free()
		_fx_nodes.clear()
		if want.has("fire"):
			var b: Building = world.buildings.get(int(want["fire"]))
			if b != null:
				_fx_nodes["fire"] = _make_fire(b)
		if want.has("festival"):
			var hall := world.first_of_type("townhall")
			if hall != null:
				_fx_nodes["festival"] = _make_festival_lights(hall)
	for k in _fx_nodes.keys():
		var node: Node3D = _fx_nodes[k]
		var light: Node3D = null
		if node.has_meta("light"):
			light = node.get_meta("light")
		if light is OmniLight3D:
			(light as OmniLight3D).light_energy = 2.4 + sin(_fx_clock * 13.0) * 0.5
		var flame: Node3D = null
		if node.has_meta("flame"):
			flame = node.get_meta("flame")
		if flame is MeshInstance3D:
			(flame as MeshInstance3D).scale = Vector3.ONE * (1.0 + sin(_fx_clock * 9.0) * 0.12)

func _make_fire(b: Building) -> Node3D:
	var root := Node3D.new()
	var ctr := b.zone.get_center()
	var h := _building_height(b)
	root.position = Vector3(ctr.x, 0.0, ctr.y)
	var flame := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.65, 1.4, 0.65)
	flame.mesh = box
	flame.material_override = _emissive("#ffcf6a", Color("#ffb347"), 3.4)
	flame.position = Vector3(0, h + 0.5, 0)
	root.add_child(flame)
	var light := OmniLight3D.new()
	light.light_color = Color("#ff8a3c")
	light.omni_range = 9.0
	light.light_energy = 2.5
	light.shadow_enabled = false
	light.position = Vector3(0, h + 0.8, 0)
	root.add_child(light)
	root.set_meta("light", light)
	root.set_meta("flame", flame)
	add_child(root)
	return root

func _make_festival_lights(hall: Building) -> Node3D:
	var root := Node3D.new()
	var ctr := hall.zone.get_center()
	root.position = Vector3(ctr.x, 0.0, ctr.y)
	var colors := [Color("#ff9dc4"), Color("#8ee6c8"), Color("#ffd98a")]
	var i := 0
	for c in colors:
		var l := OmniLight3D.new()
		l.light_color = c
		l.omni_range = 11.0
		l.light_energy = 1.6
		l.shadow_enabled = false
		l.position = Vector3(cos(float(i) * 2.1) * 2.2, 3.0, sin(float(i) * 2.1) * 2.2)
		root.add_child(l)
		i += 1
	root.set_meta("light", root.get_child(0))
	add_child(root)
	return root

func screen_to_ground(screen: Vector2) -> Vector3:
	if _camera == null: _camera = get_viewport().get_camera_3d()
	if _camera == null: return Vector3.ZERO
	var origin := _camera.project_ray_origin(screen)
	var direction := _camera.project_ray_normal(screen)
	if absf(direction.y) < 0.0001: return Vector3.ZERO
	var t := -origin.y / direction.y
	return origin + direction * t if t > 0.0 else Vector3.ZERO

func pick_citizen_screen(screen: Vector2) -> int:
	if actors == null: return -1
	var p := screen_to_ground(screen)
	return actors.pick_at(p)

func pick_building_screen(screen: Vector2) -> int:
	if world == null: return -1
	var p := screen_to_ground(screen)
	var tile := Vector2i(floori(p.x),floori(p.z))
	for b in world.building_list:
		if b.zone.has_point(tile): return b.id
	return -1

func citizen_position(id: int) -> Vector3:
	if actors == null: return Vector3.ZERO
	return actors.position_of(id)

## Places worth pointing a camera at right now: citizens mid-drama or mid-action, plus busy venues.
## Read-only view of the simulation; the director in CameraRig consumes it.
func interest_points() -> Array:
	var pts: Array = []
	for c in world.citizen_list:
		if not c.alive or c.inside:
			continue
		var kind := str(c.emote.get("kind", ""))
		if kind == "heart" or kind == "bolt" or c.state == "acting":
			pts.append({"pos": Vector3(c.pos.x + 0.5, 0.0, c.pos.y + 0.5), "dist": 12.0})
	for b in world.building_list:
		if b.present_workers > 1 or b.is_public_venue():
			var ctr := b.zone.get_center()
			pts.append({"pos": Vector3(ctr.x, 0.0, ctr.y), "dist": 20.0})
	# always give the director something: fall back to a few visible citizens
	if pts.size() < 3:
		for c in world.citizen_list:
			if c.alive and not c.inside:
				pts.append({"pos": Vector3(c.pos.x + 0.5, 0.0, c.pos.y + 0.5), "dist": 14.0})
				if pts.size() >= 4:
					break
	return pts
