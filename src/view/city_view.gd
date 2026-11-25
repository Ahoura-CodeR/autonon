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
# Building batches are isolated per building so an occupied building can hide its
# exterior shell as a single opaque group. We deliberately avoid alpha-fading the
# shell: transparent MultiMeshes produce unstable depth sorting and black overlaps.
var _collecting_building_materials := false
var _active_building_material_map: Dictionary = {}
var _active_building_materials: Array[Material] = []
var _fx_timer := 0.0
var _fx_clock := 0.0
## Boxes and cylinders are collected here and flushed into one MultiMesh per material:
## the city was ~3300 separate MeshInstance3D, which is where the draw calls went.
var _batch: Dictionary = {}
var _batching := true
var _mat_cache: Dictionary = {}
var _surface_textures: Dictionary = {}
var _surface_materials: Array[Dictionary] = []
var _cyl_meshes: Dictionary = {}
var _ground_batch: Dictionary = {}
const MODELS_JSON := "res://data/models.json"
var _models: Dictionary = {}
var _traffic_lanes: Array[Dictionary] = []
var _traffic_crossing := Vector2.ZERO


## Opaque screen-space dithering for the Compatibility renderer. Unlike alpha blending,
## discarded fragments keep normal depth testing/writes, so MultiMesh shell batches do
## not need transparent sorting. The same pixel pattern is used by the outline pass.
const BUILDING_DITHER_SHADER := """
shader_type spatial;
render_mode depth_draw_opaque, cull_back;

uniform vec4 u_albedo_color : source_color = vec4(1.0);
uniform sampler2D u_albedo_texture : source_color, filter_linear_mipmap, repeat_enable;
uniform bool u_use_texture = false;
uniform float u_roughness = 0.9;
uniform float u_metallic = 0.0;
uniform float u_specular = 0.15;
uniform float u_fade_alpha : hint_range(0.0, 1.0) = 1.0;

void fragment() {
    // Interleaved-gradient noise: stable per pixel, inexpensive, and supported by GL Compatibility.
    float threshold = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
    if (threshold > u_fade_alpha) {
        discard;
    }
    vec4 texel = vec4(1.0);
    if (u_use_texture) {
        texel = texture(u_albedo_texture, UV);
    }
    ALBEDO = u_albedo_color.rgb * texel.rgb;
    ROUGHNESS = u_roughness;
    METALLIC = u_metallic;
    SPECULAR = u_specular;
}
"""

const BUILDING_OUTLINE_DITHER_SHADER := """
shader_type spatial;
render_mode unshaded, cull_front, depth_draw_opaque;

uniform vec4 u_outline_color : source_color = vec4(0.07, 0.08, 0.09, 1.0);
uniform float u_grow_amount = 0.02;
uniform float u_fade_alpha : hint_range(0.0, 1.0) = 1.0;

void vertex() {
    VERTEX += NORMAL * u_grow_amount;
}

void fragment() {
    float threshold = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
    if (threshold > u_fade_alpha) {
        discard;
    }
    ALBEDO = u_outline_color.rgb;
}
"""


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
	lighting.quality_changed.connect(_on_quality_changed)
	add_child(lighting)

func setup(w: World) -> void:
	world = w
	_build_surface_textures()
	_reset_surface_material_tracking()
	_traffic_lanes = Traffic.build_lanes(world.cfg.get("roads", []), world.map_size)
	_traffic_crossing = Traffic.primary_crossing(world.cfg.get("roads", []), world.map_size)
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

func _reset_surface_material_tracking() -> void:
	_surface_materials.clear()
	for key in _mat_cache.keys():
		var parts := str(key).split("|")
		if parts.size() >= 3 and parts[0] == "surface":
			_surface_materials.append({"material": _mat_cache[key], "kind": parts[2]})


func _build_surface_textures() -> void:
	if not _surface_textures.is_empty():
		return
	_rebuild_surface_textures()


func _rebuild_surface_textures() -> void:
	var texture_size := 64
	if lighting != null:
		texture_size = 256 if lighting.quality == CityLighting.QUALITY_HIGH else (128 if lighting.quality == CityLighting.QUALITY_MEDIUM else 64)
	for kind in ["asphalt", "concrete", "grass", "plaster", "roof", "wood"]:
		_surface_textures[kind] = SurfaceTextures.make(kind, texture_size)
	for entry in _surface_materials:
		var material: Material = entry["material"]
		var texture: Texture2D = _surface_textures[str(entry["kind"])]
		if material is StandardMaterial3D:
			(material as StandardMaterial3D).albedo_texture = texture
		elif material is ShaderMaterial:
			(material as ShaderMaterial).set_shader_parameter("u_albedo_texture", texture)
	_apply_texture_filter()


func _on_quality_changed() -> void:
	_rebuild_surface_textures()


func _apply_texture_filter() -> void:
	var filter := BaseMaterial3D.TEXTURE_FILTER_LINEAR
	if lighting != null:
		if lighting.quality == CityLighting.QUALITY_HIGH:
			filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		elif lighting.quality == CityLighting.QUALITY_MEDIUM:
			filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	for entry in _surface_materials:
		var material: Material = entry["material"]
		if material is StandardMaterial3D:
			(material as StandardMaterial3D).texture_filter = filter


func _surface_mat(hex: String, texture_kind: String, roughness := 0.9, metallic := 0.0) -> StandardMaterial3D:
	var key := "surface|%s|%s|%.2f|%.2f" % [hex, texture_kind, roughness, metallic]
	if _mat_cache.has(key):
		return _mat_cache[key]
	var material := _mat(hex, roughness, metallic).duplicate()
	if _surface_textures.has(texture_kind):
		material.albedo_texture = _surface_textures[texture_kind]
	_surface_materials.append({"material": material, "kind": texture_kind})
	_mat_cache[key] = material
	_apply_texture_filter()
	return material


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
	_ground_plane(Vector3(ms.x * 0.5, -0.30, ms.y * 0.5), Vector2(ms.x + 600.0, ms.y + 600.0), _surface_mat("#ffffff", "grass", 1.0))
	_ground_plane(Vector3(ms.x * 0.5, -0.12, ms.y * 0.5), Vector2(ms.x, ms.y), _surface_mat("#ffffff", "grass", 1.0))
	var grass_alt := _surface_mat("#a6d18e", "grass", 1.0)
	var grass_deep := _surface_mat("#91b77c", "grass", 1.0)
	var flowers: Array = [_mat("#fff4d6"), _mat("#ffd45a"), _mat("#ff9fb8"), _mat("#c9a6ff")]
	var road := _surface_mat("#ffffff", "asphalt", 0.98)
	var sidewalk := _surface_mat("#ffffff", "concrete", 0.96)
	for y in ms.y:
		for x in ms.x:
			var g := world.ground_at(x,y)
			if g == 1:
				_ground_plane(Vector3(x+0.5, -0.045, y+0.5), Vector2(1.02,1.02), road)
			elif g == 2:
				_ground_plane(Vector3(x+0.5, -0.035, y+0.5), Vector2(1.01,1.01), sidewalk)
			else:
				var patch_n := Style.hash2(x / 4, y / 4)
				if patch_n < 0.26:
					_ground_plane(Vector3(x + 0.5, -0.105, y + 0.5), Vector2(1.0, 1.0), grass_alt)
				elif patch_n > 0.82:
					_ground_plane(Vector3(x + 0.5, -0.104, y + 0.5), Vector2(1.0, 1.0), grass_deep)
				var fl := Style.hash2(x * 7 + 3, y * 13 + 5)
				if fl < 0.07:
					var fx2 := Style.hash2(x * 3 + 1, y * 5 + 2)
					var fz2 := Style.hash2(x * 11 + 7, y * 2 + 9)
					_ground_plane(Vector3(x + 0.2 + 0.6 * fx2, -0.098, y + 0.2 + 0.6 * fz2), Vector2(0.14, 0.14), flowers[int(fl * 100.0) % flowers.size()])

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
					var r: Rect2i = b.zone if b.zone.has_area() else b.solid_rect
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
func _solid_surface_mat(hex: String, texture_kind: String) -> StandardMaterial3D:
	var m := _surface_mat(hex, texture_kind, 0.95).duplicate()
	m.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX
	m.metallic_specular = 0.12
	m.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_OPAQUE_ONLY
	m.next_pass = _outline_shell()
	_surface_materials.append({"material": m, "kind": texture_kind})
	return m


func _solid_mat(hex: String) -> StandardMaterial3D:
	var m := _mat(hex, 0.95).duplicate()
	m.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX
	m.metallic_specular = 0.15
	m.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_OPAQUE_ONLY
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
	if _collecting_building_materials and mat is StandardMaterial3D:
		var source_id := mat.get_instance_id()
		if not _active_building_material_map.has(source_id):
			var isolated := (mat as StandardMaterial3D).duplicate() as StandardMaterial3D
			# Keep a per-building copy of both the surface and outline source materials.
			# _flush_batch converts them to opaque dither ShaderMaterials for GL Compatibility.
			if isolated.next_pass is StandardMaterial3D:
				isolated.next_pass = (isolated.next_pass as StandardMaterial3D).duplicate()
			_active_building_material_map[source_id] = isolated
			# Keep quality-profile texture swaps in sync with these isolated copies.
			var texture_kind := ""
			for surface_entry in _surface_materials:
				if surface_entry["material"] == mat:
					texture_kind = str(surface_entry["kind"])
					break
			if texture_kind != "":
				_surface_materials.append({"material": isolated, "kind": texture_kind})
		mat = _active_building_material_map[source_id] as Material
	var id: int = mat.get_instance_id()
	if not _batch.has(id):
		_batch[id] = {"mat": mat, "xf": [], "mesh": mesh}
	var d: Dictionary = _batch[id]
	if mesh != null and d["mesh"] == null:
		d["mesh"] = mesh
	(d["xf"] as Array).append(xf)


## Convert a per-building StandardMaterial (and its outline pass) into opaque dither
## shaders. They never enter the transparent pipeline, avoiding MultiMesh alpha sorting.
func _make_building_dither_material(source: StandardMaterial3D) -> ShaderMaterial:
	var result := ShaderMaterial.new()
	var shader := Shader.new()
	shader.code = BUILDING_DITHER_SHADER
	result.shader = shader
	result.set_shader_parameter("u_albedo_color", source.albedo_color)
	result.set_shader_parameter("u_use_texture", source.albedo_texture != null)
	if source.albedo_texture != null:
		result.set_shader_parameter("u_albedo_texture", source.albedo_texture)
	result.set_shader_parameter("u_roughness", source.roughness)
	result.set_shader_parameter("u_metallic", source.metallic)
	result.set_shader_parameter("u_specular", source.metallic_specular)
	result.set_shader_parameter("u_fade_alpha", 1.0)
	_active_building_materials.append(result)

	var outline_source := source.next_pass as StandardMaterial3D
	if outline_source != null:
		var outline := ShaderMaterial.new()
		var outline_shader := Shader.new()
		outline_shader.code = BUILDING_OUTLINE_DITHER_SHADER
		outline.shader = outline_shader
		outline.set_shader_parameter("u_outline_color", outline_source.albedo_color)
		outline.set_shader_parameter("u_grow_amount", outline_source.grow_amount if outline_source.grow else 0.0)
		outline.set_shader_parameter("u_fade_alpha", 1.0)
		result.next_pass = outline
		_active_building_materials.append(outline)
	return result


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
		var render_material: Material = d["mat"]
		if _collecting_building_materials and render_material is StandardMaterial3D:
			render_material = _make_building_dither_material(render_material as StandardMaterial3D)
		mmi.material_override = render_material
		parent.add_child(mmi)
	_batch.clear()


func _build_block(root: Node3D, b: Building, st: Dictionary) -> void:
	var r: Rect2i = b.zone if b.zone.has_area() else b.solid_rect
	if not r.has_area():
		return
	_collecting_building_materials = true
	_active_building_material_map.clear()
	_active_building_materials.clear()
	var center := Vector3(r.position.x + r.size.x * 0.5, 0.0, r.position.y + r.size.y * 0.5)
	var w := float(r.size.x) * 0.86
	var d := float(r.size.y) * 0.86
	var h := float(st.get("h", 2.6)) + Style.hash2(b.id, 3) * 0.2
	var trim := _solid_mat(str(st.get("trim", "#6b5340")))
	var wall := _solid_surface_mat(str(st.get("wall", "#efe4cf")), "plaster")
	var door_x := float(b.door.x) + 0.5
	var door_side := _door_side(b)
	var roof_colors: Array = st.get("roofc", ["#a9714f"])
	var roof_mat := _solid_surface_mat(str(roof_colors[b.id % roof_colors.size()]), "roof")
	_box(root, center + Vector3(0, 0.07, 0), Vector3(w + 0.16, 0.14, d + 0.16), trim, "Plinth")
	_build_facade_walls(root, center, w, d, h, wall, door_x, door_side)

	var roof_kind := str(st.get("roof", "flat"))
	if int(st.get("wings", 1)) >= 2:
		# L-shaped massing so civic buildings do not read as the same box as a house
		var w2 := w * 0.46
		var h2 := h * 0.66
		var wing_center := Vector3(center.x - w * 0.18, 0.0, center.z + d * 0.16)
		_box(root, Vector3(wing_center.x, h2 * 0.5 + 0.14, wing_center.z), Vector3(w2, h2, d * 0.58), wall, "Wing")
		_box(root, Vector3(wing_center.x, h2 + 0.22, wing_center.z), Vector3(w2 + 0.08, 0.16, d * 0.62), roof_mat, "WingRoof")
	_build_roof(root, center, w, d, h + 0.14, roof_kind, roof_mat, trim)
	if roof_kind != "gable":
		_roof_details(root, center, w, d, h + 0.14, trim)
	_build_openings(root, b, center, w, d, h + 0.14, trim, door_x, door_side)
	_build_feature(root, b, center, w, d, h + 0.14, st, trim)
	var roof_sign := _roof_sign(root, b, center, w, d, h + 0.14)
	# Flush the exterior into its own per-building MultiMeshes before creating
	# furniture. This gives cutaway a clean, opaque visibility switch instead of
	# alpha blending (which caused black surfaces and depth-order artifacts).
	_flush_batch(root)
	# Keep the doorway as a separate, opaque assembly: the shell can be hidden for
	# interior viewing without making the entrance itself vanish.
	_build_door_assembly(root, center, w, d, h, trim, door_x, door_side)
	var shell_nodes: Array[Node3D] = []
	for child in root.get_children():
		if child is MultiMeshInstance3D:
			shell_nodes.append(child as Node3D)
	# Interior furniture is built in a separate batch and is never hidden by cutaway.
	_collecting_building_materials = false
	_furnish(root, center, w, d, str(st.get("interior", "home")), wall, trim)
	_flush_batch(root)
	_collecting_building_materials = true
	# One warm ceiling lamp per interior room; enabled only while the shell is hidden.
	var bulb := OmniLight3D.new()
	bulb.position = center + Vector3(0, h * 0.82, 0)
	bulb.light_color = Color("#ffdca8")
	bulb.light_energy = 0.55
	bulb.omni_range = maxf(w, d) * 0.85
	bulb.shadow_enabled = false
	bulb.visible = false
	root.add_child(bulb)
	_cut.append({"building_id": b.id, "center": center, "rect": r, "shell": shell_nodes, "h": h, "mats": _active_building_materials.duplicate(), "bulb": bulb, "sign": roof_sign, "revealed": false})
	_active_building_material_map.clear()
	_active_building_materials.clear()
	_collecting_building_materials = false


## ---- Roof signs: a big, simple, unmistakable object on every public building so a viewer can read the
## city from the air (cafe = cup, gym = dumbbell, school = pencil ...). Houses carry none.
var _sign_mats: Dictionary = {}

func _smat(hex: String, glow := 0.12) -> StandardMaterial3D:
	var key := "%s|%.2f" % [hex, glow]
	if _sign_mats.has(key):
		return _sign_mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(hex)
	m.roughness = 0.6
	m.emission_enabled = true
	m.emission = Color(hex)
	m.emission_energy_multiplier = glow
	_sign_mats[key] = m
	return m


func _sbox(parent: Node3D, pos: Vector3, size: Vector3, hex: String, rot := Vector3.ZERO, glow := 0.12) -> void:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.material_override = _smat(hex, glow)
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)


func _scyl(parent: Node3D, pos: Vector3, r_top: float, r_bot: float, height: float, hex: String, rot := Vector3.ZERO, glow := 0.12) -> void:
	var mi := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = r_top
	mesh.bottom_radius = r_bot
	mesh.height = height
	mesh.radial_segments = 14
	mi.mesh = mesh
	mi.material_override = _smat(hex, glow)
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)


func _sball(parent: Node3D, pos: Vector3, r: float, hex: String, glow := 0.12) -> void:
	var mi := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = r
	mesh.height = r * 2.0
	mesh.radial_segments = 14
	mesh.rings = 8
	mi.mesh = mesh
	mi.material_override = _smat(hex, glow)
	mi.position = pos
	parent.add_child(mi)


func _storus(parent: Node3D, pos: Vector3, inner: float, outer: float, hex: String, rot := Vector3.ZERO) -> void:
	var mi := MeshInstance3D.new()
	var mesh := TorusMesh.new()
	mesh.inner_radius = inner
	mesh.outer_radius = outer
	mi.mesh = mesh
	mi.material_override = _smat(hex)
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)


func _roof_sign(root: Node3D, b: Building, center: Vector3, w: float, d: float, top: float) -> Node3D:
	var s: float = clampf(minf(w, d) * 0.5, 1.0, 2.4)
	var sg := Node3D.new()
	sg.name = "RoofSign"
	sg.position = Vector3(center.x, top + 0.02, center.z)
	sg.scale = Vector3.ONE * s
	var made := true
	match b.type:
		"cafe":
			_scyl(sg, Vector3(0, 0.03, 0), 0.85, 0.85, 0.06, "#f6efe6")
			_scyl(sg, Vector3(0, 0.46, 0), 0.58, 0.46, 0.85, "#fbf4ea")
			_scyl(sg, Vector3(0, 0.88, 0), 0.50, 0.50, 0.03, "#6b3f22")
			_storus(sg, Vector3(0.62, 0.48, 0), 0.07, 0.24, "#fbf4ea", Vector3(PI * 0.5, 0, 0))
			_sball(sg, Vector3(-0.15, 1.15, 0), 0.10, "#f2f2f0")
			_sball(sg, Vector3(0.10, 1.35, 0), 0.12, "#f2f2f0")
			_sball(sg, Vector3(-0.05, 1.60, 0), 0.09, "#f2f2f0")
		"market":
			_scyl(sg, Vector3(0, 0.22, 0), 0.72, 0.56, 0.44, "#c98f56")
			_sball(sg, Vector3(-0.30, 0.62, 0.02), 0.30, "#e5483b")
			_sball(sg, Vector3(0.28, 0.64, 0.05), 0.27, "#f09a2f")
			_sball(sg, Vector3(0.0, 0.88, -0.05), 0.26, "#7fc65a")
			_sbox(sg, Vector3(0.08, 1.12, -0.05), Vector3(0.22, 0.04, 0.10), "#3f8f3a", Vector3(0, 0, 0.5))
		"gym":
			_scyl(sg, Vector3(0, 0.8, 0), 0.08, 0.08, 1.7, "#8a9296", Vector3(0, 0, PI * 0.5))
			for sx in [-1.0, 1.0]:
				_scyl(sg, Vector3(0.62 * sx, 0.8, 0), 0.52, 0.52, 0.18, "#3a3f44", Vector3(0, 0, PI * 0.5))
				_scyl(sg, Vector3(0.82 * sx, 0.8, 0), 0.38, 0.38, 0.16, "#e5483b", Vector3(0, 0, PI * 0.5))
		"school":
			_scyl(sg, Vector3(0, 0.11, 0), 0.2, 0.2, 0.22, "#f08fa0")
			_scyl(sg, Vector3(0, 0.3, 0), 0.21, 0.21, 0.14, "#b8c0c4")
			_scyl(sg, Vector3(0, 1.08, 0), 0.2, 0.2, 1.4, "#f2c230")
			_scyl(sg, Vector3(0, 1.95, 0), 0.0, 0.2, 0.4, "#e8c48f")
			_scyl(sg, Vector3(0, 2.12, 0), 0.0, 0.07, 0.14, "#34383c")
		"library":
			_sbox(sg, Vector3(0, 0.05, 0), Vector3(1.6, 0.1, 1.05), "#7a4b2a")
			_sbox(sg, Vector3(-0.4, 0.22, 0), Vector3(0.78, 0.07, 0.95), "#fbf6e8", Vector3(0, 0, 0.28))
			_sbox(sg, Vector3(0.4, 0.22, 0), Vector3(0.78, 0.07, 0.95), "#fbf6e8", Vector3(0, 0, -0.28))
			_sbox(sg, Vector3(0, 0.12, 0), Vector3(0.1, 0.16, 1.0), "#5b3a1e")
		"workshop":
			_scyl(sg, Vector3(0, 0.85, 0), 0.55, 0.55, 0.26, "#e0833a", Vector3(PI * 0.5, 0, 0))
			for i in 8:
				var ang := float(i) * TAU / 8.0
				_sbox(sg, Vector3(cos(ang) * 0.66, 0.85 + sin(ang) * 0.66, 0), Vector3(0.24, 0.24, 0.26), "#e0833a", Vector3(0, 0, ang))
			_scyl(sg, Vector3(0, 0.85, 0), 0.2, 0.2, 0.3, "#3a3f44", Vector3(PI * 0.5, 0, 0))
		"cinema":
			_scyl(sg, Vector3(0, 0.45, 0), 0.64, 0.46, 0.9, "#e5483b")
			for sx in [-0.3, 0.0, 0.3]:
				_sbox(sg, Vector3(sx, 0.45, 0.52), Vector3(0.14, 0.86, 0.05), "#fbf6e8")
			for q in [Vector3(-0.3, 1.02, 0.1), Vector3(0.1, 1.1, -0.2), Vector3(0.32, 1.0, 0.18), Vector3(-0.1, 1.22, 0.1), Vector3(0.0, 1.0, 0.3), Vector3(-0.38, 1.08, -0.2)]:
				_sball(sg, q, 0.22, "#fff3c4")
		"hospital":
			_sbox(sg, Vector3(0, 0.1, 0), Vector3(1.9, 0.2, 0.6), "#f4f6f6")
			_sbox(sg, Vector3(0, 1.0, 0), Vector3(1.5, 0.42, 0.3), "#e5483b")
			_sbox(sg, Vector3(0, 1.0, 0), Vector3(0.42, 1.5, 0.3), "#e5483b")
		"bank":
			_sbox(sg, Vector3(0, 0.12, 0), Vector3(0.7, 0.24, 0.5), "#3a3f44")
			_scyl(sg, Vector3(-0.28, 0.95, -0.3), 0.6, 0.6, 0.14, "#d99a1a", Vector3(PI * 0.5, 0, 0))
			_scyl(sg, Vector3(0, 0.85, 0.1), 0.66, 0.66, 0.16, "#f5c342", Vector3(PI * 0.5, 0, 0))
			_scyl(sg, Vector3(0, 0.85, 0.19), 0.5, 0.5, 0.04, "#d99a1a", Vector3(PI * 0.5, 0, 0))
			_sbox(sg, Vector3(0, 0.85, 0.22), Vector3(0.12, 0.6, 0.04), "#d99a1a")
		"police":
			_sbox(sg, Vector3(0, 0.15, 0), Vector3(1.3, 0.3, 0.7), "#2c3e78")
			_scyl(sg, Vector3(-0.35, 0.45, 0), 0.22, 0.22, 0.3, "#e5483b", Vector3.ZERO, 1.6)
			_scyl(sg, Vector3(0.35, 0.45, 0), 0.22, 0.22, 0.3, "#3b82f6", Vector3.ZERO, 1.6)
			_sbox(sg, Vector3(0, 1.1, 0), Vector3(0.8, 1.0, 0.12), "#2c3e78")
			_sbox(sg, Vector3(0, 1.15, 0.08), Vector3(0.3, 0.3, 0.04), "#f2c230", Vector3(0, 0, PI * 0.25))
		"prison":
			_sbox(sg, Vector3(0, 0.8, 0), Vector3(0.7, 1.6, 0.7), "#5a5f66")
			_scyl(sg, Vector3(0, 1.85, 0), 0.0, 0.6, 0.45, "#2b2f35")
			_sbox(sg, Vector3(0, 1.25, 0.37), Vector3(0.36, 0.26, 0.04), "#f5e27a", Vector3.ZERO, 1.8)
			for bx in [-0.12, 0.0, 0.12]:
				_sbox(sg, Vector3(bx, 1.25, 0.4), Vector3(0.02, 0.28, 0.02), "#2b2f35")
		"court":
			_scyl(sg, Vector3(0, 0.7, 0), 0.08, 0.1, 1.4, "#e0b84a")
			_sbox(sg, Vector3(0, 1.42, 0), Vector3(1.6, 0.09, 0.12), "#e0b84a")
			for sx in [-1.0, 1.0]:
				_sbox(sg, Vector3(0.7 * sx, 1.2, 0), Vector3(0.02, 0.45, 0.02), "#e0b84a")
				_scyl(sg, Vector3(0.7 * sx, 0.96, 0), 0.32, 0.26, 0.06, "#e0b84a")
		"townhall":
			_scyl(sg, Vector3(0, 1.0, 0), 0.04, 0.05, 2.0, "#cfc8b4")
			_sbox(sg, Vector3(0.5, 1.7, 0), Vector3(0.9, 0.5, 0.04), "#c9556b")
		"farm":
			_scyl(sg, Vector3(0, 0.45, 0), 0.45, 0.45, 0.85, "#e3c46a", Vector3(0, 0, PI * 0.5))
			_scyl(sg, Vector3(0.0, 0.45, 0.0), 0.47, 0.47, 0.06, "#b8964a", Vector3(0, 0, PI * 0.5))
		_:
			made = false
	if made:
		root.add_child(sg)
		return sg
	sg.free()
	return null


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


func _door_side(b: Building) -> String:
	# Door coordinates are simulation tiles. Resolve which lot edge the entrance
	# belongs to; two farms and the northern houses intentionally face -Z.
	var px := float(b.door.x) + 0.5
	var pz := float(b.door.y) + 0.5
	var r := b.zone
	var distances := {
		"west": absf(px - float(r.position.x)),
		"east": absf(px - float(r.end.x)),
		"north": absf(pz - float(r.position.y)),
		"south": absf(pz - float(r.end.y))
	}
	var side := "south"
	var best := INF
	for key in ["west", "east", "north", "south"]:
		var distance := float(distances[key])
		if distance < best:
			best = distance
			side = key
	return "north" if side == "north" else "south"


func _build_facade_walls(root: Node3D, center: Vector3, w: float, d: float, h: float, wall: Material, door_x: float, door_side: String) -> void:
	# The previous single BoxMesh filled the entire front plane. The "door" was
	# merely another box pasted onto that wall, so it could never read as an opening.
	# Build four real wall runs and leave a human-sized aperture on the +Z/front side.
	var thickness := 0.18
	var door_width := clampf(w * 0.19, 0.82, 1.12)
	var door_height := minf(2.12, h * 0.82)
	var front_z := center.z + d * 0.5 - thickness * 0.5 if door_side == "south" else center.z - d * 0.5 + thickness * 0.5
	var back_z := center.z - d * 0.5 + thickness * 0.5 if door_side == "south" else center.z + d * 0.5 - thickness * 0.5
	var side_width := maxf(0.1, w - thickness * 2.0)
	# Back and side walls remain continuous.
	_box(root, Vector3(center.x, h * 0.5 + 0.14, back_z), Vector3(side_width, h, thickness), wall, "BackWall")
	for side in [-1.0, 1.0]:
		_box(root, Vector3(center.x + side * (w * 0.5 - thickness * 0.5), h * 0.5 + 0.14, center.z), Vector3(thickness, h, d), wall, "SideWall")
	# Front wall: left pier, right pier and lintel above the doorway.
	var pier_width := maxf(0.08, (w - door_width) * 0.5)
	var left_x := door_x - (door_width * 0.5 + pier_width * 0.5)
	var right_x := door_x + (door_width * 0.5 + pier_width * 0.5)
	_box(root, Vector3(left_x, h * 0.5 + 0.14, front_z), Vector3(pier_width, h, thickness), wall, "FrontWallLeft")
	_box(root, Vector3(right_x, h * 0.5 + 0.14, front_z), Vector3(pier_width, h, thickness), wall, "FrontWallRight")
	var lintel_height := maxf(0.18, h - door_height)
	_box(root, Vector3(door_x, door_height + lintel_height * 0.5 + 0.14, front_z), Vector3(door_width, lintel_height, thickness), wall, "DoorLintel")


func _build_door_assembly(root: Node3D, center: Vector3, w: float, d: float, h: float, trim: Material, door_x: float, door_side: String) -> void:
	var door_root := Node3D.new()
	door_root.name = "DoorAssembly"
	root.add_child(door_root)
	var was_collecting := _collecting_building_materials
	_collecting_building_materials = false
	var door_width := clampf(w * 0.19, 0.82, 1.12)
	var door_height := minf(2.12, h * 0.82)
	var front_z := center.z + d * 0.5 + 0.015 if door_side == "south" else center.z - d * 0.5 - 0.015
	var frame := _mat("#5f4634", 0.88)
	var wood := _surface_mat("#80563b", "wood", 0.88)
	var inset := _mat("#50392f", 0.92)
	var brass := _mat("#d9b66c", 0.55, 0.35)
	var leaf_width := door_width * 0.84
	# Dark recessed reveal gives the aperture visible depth even when the shell is open.
	_box(door_root, Vector3(door_x, door_height * 0.5 + 0.14, front_z - 0.045), Vector3(door_width * 0.94, door_height * 0.96, 0.035), inset, "DoorRecess")
	_box(door_root, Vector3(door_x - door_width * 0.5 + 0.055, door_height * 0.5 + 0.14, front_z + 0.005), Vector3(0.11, door_height + 0.10, 0.12), frame, "DoorJambLeft")
	_box(door_root, Vector3(door_x + door_width * 0.5 - 0.055, door_height * 0.5 + 0.14, front_z + 0.005), Vector3(0.11, door_height + 0.10, 0.12), frame, "DoorJambRight")
	_box(door_root, Vector3(door_x, door_height + 0.19, front_z + 0.005), Vector3(door_width + 0.08, 0.14, 0.12), frame, "DoorHeader")
	_box(door_root, Vector3(door_x, door_height * 0.48 + 0.14, front_z + 0.045), Vector3(leaf_width, door_height * 0.90, 0.055), wood, "DoorLeaf")
	# Recessed upper panel and lower kick panel make the door legible at the default camera distance.
	_box(door_root, Vector3(door_x, door_height * 0.69 + 0.14, front_z + 0.078), Vector3(leaf_width * 0.68, door_height * 0.30, 0.018), frame, "DoorUpperPanel")
	_box(door_root, Vector3(door_x, door_height * 0.25 + 0.14, front_z + 0.078), Vector3(leaf_width * 0.68, door_height * 0.25, 0.018), frame, "DoorLowerPanel")
	_box(door_root, Vector3(door_x + leaf_width * 0.32, door_height * 0.48 + 0.14, front_z + 0.10), Vector3(0.045, 0.045, 0.035), brass, "DoorHandle")
	# A shallow stone threshold is part of the doorway, not the cutaway shell.
	_box(door_root, Vector3(door_x, 0.19, front_z + 0.10), Vector3(door_width + 0.22, 0.16, 0.42), trim, "DoorThreshold")
	_flush_batch(door_root)
	_collecting_building_materials = was_collecting


func _build_openings(root: Node3D, b: Building, center: Vector3, w: float, d: float, h: float, trim: Material, door_x: float, door_side: String) -> void:
	var front_z := center.z + d * 0.5 + 0.01 if door_side == "south" else center.z - d * 0.5 - 0.01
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
	# Porch details are scaled to the free margin between facade and lot boundary.
	var porch_depth := WorldScale.bounded_front_extension(float(b.zone.size.y), d, 0.28)
	var porch_direction := 1.0 if door_side == "south" else -1.0
	var porch_z := front_z + porch_direction * porch_depth * 0.45
	var porch_width := minf(1.5, w * 0.72)
	for sx in [-1.0, 1.0]:
		_box(root, Vector3(door_x + sx * porch_width * 0.42, h * 0.26, porch_z), Vector3(0.07, h * 0.5, 0.07), trim, "PorchPost")
	_box(root, Vector3(door_x, h * 0.52, porch_z), Vector3(porch_width, 0.1, maxf(0.06, porch_depth * 0.88)), trim, "PorchRoof")
	_box(root, Vector3(door_x, 0.16, porch_z), Vector3(minf(0.9, w * 0.5), 0.12, maxf(0.06, porch_depth * 0.72)), trim, "Step")
	var hedge := _mat("#5f8a5c", 0.98)
	for sx in [-1.0, 1.0]:
		_box(root, Vector3(center.x + sx * w * 0.4, 0.22, front_z + porch_direction * porch_depth * 0.30), Vector3(minf(0.42, w * 0.18), 0.30, minf(0.16, porch_depth * 0.35)), hedge, "Hedge")


func _build_feature(root: Node3D, b: Building, center: Vector3, w: float, d: float, h: float, st: Dictionary, trim: Material) -> void:
	var front_z := center.z + d * 0.5 + 0.02
	match str(st.get("feature", "")):
		"awning":
			var awning_depth := WorldScale.bounded_front_extension(float(b.zone.size.y), d, 0.30)
			var awning_z := front_z + awning_depth * 0.45
			_box(root, Vector3(center.x, h * 0.72, awning_z), Vector3(w * 0.78, 0.08, maxf(0.06, awning_depth * 0.88)), _mat("#d9a05b", 0.85), "Awning", Vector3(-0.16, 0, 0))
			for sx in [-1.0, 1.0]:
				_box(root, Vector3(center.x + sx * w * 0.36, h * 0.36, front_z + awning_depth * 0.78), Vector3(0.06, h * 0.72, 0.06), trim, "Post")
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
			var portico_depth := WorldScale.bounded_front_extension(float(b.zone.size.y), d, 0.24)
			var column_z := front_z + minf(portico_depth * 0.45, maxf(0.0, portico_depth - 0.12))
			for sx in [-1.0, -0.35, 0.35, 1.0]:
				_cyl(root, Vector3(center.x + sx * w * 0.38, h * 0.45, column_z), 0.09, 0.11, h * 0.9, _mat("#efe7d4", 0.9))
			_box(root, Vector3(center.x, h * 0.92, front_z + portico_depth * 0.55), Vector3(w * 0.95, 0.18, maxf(0.06, portico_depth * 0.9)), trim, "Portico")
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
	# a seat wherever the station table puts someone down on a chair (desks, library aisles, class rows ...)
	for ch in Stations.chairs(kind):
		_box(root, Vector3(center.x + float(ch[0]) * w, 0.30, center.z + float(ch[1]) * d), Vector3(0.28, 0.26, 0.28), dark, "Chair")
	# and a table between each facing pair, or the two chairs read as two lone stools
	for tb in Stations.tables(kind):
		_box(root, Vector3(center.x + float(tb[0]) * w, 0.36, center.z + float(tb[1]) * d), Vector3(0.42, 0.06, 0.42), wood, "Table")
		_box(root, Vector3(center.x + float(tb[0]) * w, 0.18, center.z + float(tb[1]) * d), Vector3(0.08, 0.36, 0.08), dark, "TableLeg")


static func open_space_bench_positions(zone: Rect2i) -> Array[Vector2]:
	# Keep the full bench footprint inside the lot; park/plaza lots are only 5-6 tiles deep.
	var max_x := maxf(0.0, float(zone.size.x) * 0.5 - 0.55)
	var max_z := maxf(0.0, float(zone.size.y) * 0.5 - 0.55)
	var positions: Array[Vector2] = []
	for k in 4:
		var a := TAU * float(k) / 4.0 + 0.4
		positions.append(Vector2(cos(a) * max_x, sin(a) * max_z))
	return positions


func _build_open_space(root: Node3D, b: Building, st: Dictionary) -> void:
	var ctr := b.zone.get_center()
	var center := Vector3(ctr.x, 0.0, ctr.y)
	var stone := _mat("#cfc8b4", 0.92)
	_cyl(root, center + Vector3(0, 0.2, 0), 1.2, 1.3, 0.4, stone)
	_cyl(root, center + Vector3(0, 0.42, 0), 1.05, 1.05, 0.08, _mat("#78b8c4", 0.25, 0.1))
	_cyl(root, center + Vector3(0, 0.82, 0), 0.14, 0.22, 0.75, stone)
	for offset in open_space_bench_positions(b.zone):
		_box(root, center + Vector3(offset.x, 0.28, offset.y), Vector3(0.9, 0.12, 0.34), _mat("#946b45", 0.92), "Bench")
		_box(root, center + Vector3(offset.x, 0.12, offset.y), Vector3(0.12, 0.3, 0.3), _mat("#4b4b45", 0.95), "BenchLeg")
	_flush_batch(root)


## Zoom cutaway reveals the building under the centre of the camera view.
## A revealed shell is dithered, not hidden: the building keeps its outline, the room inside shows
## through it, and a camera that ends up inside a shell still sees the city instead of black.
## Alpha hash is the one transparency mode that needs no depth sorting (see the note below).
## Gradual, distance-driven fade: at FADE_FAR the shell is solid, at FADE_NEAR a faint dither,
## so a building thins out as the camera closes in instead of popping away in one frame.
const FADE_NEAR := 9.0
const FADE_FAR := 34.0
const FADE_MIN := 0.12


var _reveal_dbg: Dictionary = {}
var _hard_open_bid := -1
## Shells the reveal set switched off this frame (see _reveal_set). The story's hard open is separate.
var _open_ids: Array = []
## Every building the frame shows inside this radius opens together, not just the one under the centre.
const REVEAL_SET_DIST := 34.0
## Inside this distance the shell is switched off outright. It equals the set radius on purpose: the
## alpha fade leaves a x-ray slab that reads as a glitch when five buildings are half seen, and the
## visibility switch is the only thing that actually shows the room (measured: 32% of the frame was
## still roof at 8 m with alpha 0.08).
const HARD_OPEN_DIST := 0.0

# Keep the selected building stable when the camera's centre ray crosses a lot edge.
var _stable_reveal_bid := -1
var _candidate_reveal_bid := -1
var _candidate_reveal_time := 0.0
const REVEAL_SWITCH_DELAY := 0.20
const CUTAWAY_FADE_SPEED := 2.8

## Opens one building by switching its shell batches off (walls, roof and their inverted-hull outline pass
## go together; floor, furniture and the doorway are separate batches and stay). This is the visibility
## switch the cutaway docs describe; it does not depend on the alpha-hash fade, whose bookkeeping
## (item["alpha"]) can say 0.08 while the shell still draws. Used for the director's close indoor shots.
func hard_open(bid: int) -> void:
	_hard_open_bid = bid
	_apply_open_set()


func release_hard_open() -> void:
	_hard_open_bid = -1
	_apply_open_set()


## Every building the frame actually shows inside REVEAL_SET_DIST. A point test on the footprint centre
## alone would drop a house that is half in frame, so the four corners are tested as well.
func _reveal_set(cam: Camera3D) -> Dictionary:
	var out: Dictionary = {}
	if cam == null:
		return out
	var gap := cam.global_position
	for item in _cut:
		var centre: Vector3 = item.get("center", Vector3.ZERO)
		if gap.distance_to(centre) > REVEAL_SET_DIST:
			continue
		var rect: Rect2i = item["rect"]
		var h := float(item.get("h", 0.0))
		var pts := [
			centre,
			Vector3(rect.position.x, 0.5, rect.position.y),
			Vector3(rect.end.x, 0.5, rect.position.y),
			Vector3(rect.position.x, 0.5, rect.end.y),
			Vector3(rect.end.x, 0.5, rect.end.y),
			Vector3(centre.x, h, centre.z),
		]
		for p in pts:
			if cam.is_position_in_frustum(p):
				out[int(item.get("building_id", -1))] = true
				break
	return out


## Switch the shells of `_open_ids` (plus the story's hard-open building) off, and everything else on.
func _apply_open_set() -> void:
	for item in _cut:
		var bid := int(item.get("building_id", -1))
		var open: bool = bid == _hard_open_bid or _open_ids.has(bid)
		for node in item.get("shell", []):
			if is_instance_valid(node):
				(node as Node3D).visible = not open
		var bulb: OmniLight3D = item.get("bulb")
		if is_instance_valid(bulb):
			bulb.visible = open
		var roof_sign: Node3D = item.get("sign")
		if is_instance_valid(roof_sign):
			roof_sign.visible = not open
		if not open and float(item.get("alpha", 1.0)) < 1.0:
			item["alpha"] = 1.0          # the next reveal pass re-fades it from a clean state
			_set_shell_alpha(item, 1.0)


## Is this building's shell off right now? The actors draw a citizen's room only then.
func is_open(bid: int) -> bool:
	return bid >= 0 and (bid == _hard_open_bid or _open_ids.has(bid))


## A building can reveal its interior gradually without switching its shell off.
## Actors use this state to remain inside while the shell is transparent.
func is_revealed(bid: int) -> bool:
	if is_open(bid):
		return true
	for item in _cut:
		if int(item.get("building_id", -1)) == bid:
			return float(item.get("alpha", 1.0)) < 0.98
	return false


## What the shell of one building is REALLY doing, read from its nodes and materials rather than from the
## cutaway's bookkeeping: {nodes, hidden (not visible in the tree), mat_alpha_min, transparency of the first material}.
func shell_state(bid: int) -> Dictionary:
	var out := {"nodes": 0, "hidden": 0, "mat_alpha_min": 1.0, "transparency": -1}
	for item in _cut:
		if int(item.get("building_id", -1)) != bid:
			continue
		for node in item.get("shell", []):
			if is_instance_valid(node):
				out["nodes"] = int(out["nodes"]) + 1
				if not (node as Node3D).is_visible_in_tree():
					out["hidden"] = int(out["hidden"]) + 1
		for m in item.get("mats", []):
			if m is ShaderMaterial:
				var fade := float((m as ShaderMaterial).get_shader_parameter("u_fade_alpha"))
				out["mat_alpha_min"] = minf(float(out["mat_alpha_min"]), fade)
				if int(out["transparency"]) < 0:
					out["transparency"] = -2 # opaque dither/discard, not alpha blending
	return out


## What the roof reveal decided on the last frame: reveal_bid, active_bid, cam_bid, focus, distances.
func reveal_state() -> Dictionary:
	return _reveal_dbg


## The building whose shell is off right now (-1 = none). Kept for the probes; several can be open.
func opened_bid() -> int:
	if _hard_open_bid >= 0:
		return _hard_open_bid
	return int(_open_ids[0]) if not _open_ids.is_empty() else int(_reveal_dbg.get("reveal_bid", -1))


## The cutaway's BOOKKEEPING value for a shell (1 = opaque). Not proof of what is on screen: see shell_state.
func shell_alpha(bid: int) -> float:
	for item in _cut:
		if int(item.get("building_id", -1)) == bid:
			return float(item.get("alpha", 1.0))
	return 1.0


## Would the roof reveal open building `bid` for a camera at `cam_pos` looking at `aim`? Same selection
## as _update_cutaway (nearest footprint to where the centre ray meets the ground, camera < 34 m from its
## centre, focus < 14 m from the footprint), plus the fade the camera distance would give.
## in_rect says whether the aim itself is inside the building's footprint.
func reveal_preview(aim: Vector3, cam_pos: Vector3, bid: int) -> Dictionary:
	var out := {"open": false, "active_bid": -1, "alpha": 1.0, "in_rect": false, "focus": Vector3.ZERO}
	var dir := (aim + Vector3(0.0, 0.6, 0.0) - cam_pos).normalized()
	if dir.y > -0.001:
		return out
	var focus := cam_pos + dir * (-cam_pos.y / dir.y)
	out["focus"] = focus
	var nearest := INF
	var active_index := -1
	var active_distance := INF
	for i in _cut.size():
		var rect: Rect2i = _cut[i]["rect"]
		var centre: Vector3 = _cut[i]["center"]
		var dx := maxf(maxf(float(rect.position.x) - focus.x, 0.0), focus.x - float(rect.end.x))
		var dz := maxf(maxf(float(rect.position.y) - focus.z, 0.0), focus.z - float(rect.end.y))
		var fd := Vector2(dx, dz).length()
		if fd < nearest:
			nearest = fd
			active_index = i
			active_distance = cam_pos.distance_to(centre)
		if rect.has_point(Vector2i(roundi(focus.x), roundi(focus.z))):
			active_index = i
			active_distance = cam_pos.distance_to(centre)
			break
	if active_index < 0:
		return out
	var active_bid := int(_cut[active_index].get("building_id", -1))
	var own: Rect2i = Rect2i()
	for item in _cut:
		if int(item.get("building_id", -1)) == bid:
			own = item["rect"]
	out["active_bid"] = active_bid
	out["in_rect"] = own.has_point(Vector2i(roundi(aim.x), roundi(aim.z)))
	var alpha := _fade_for(active_distance)
	out["alpha"] = alpha
	out["open"] = active_bid == bid and active_distance < 34.0 and nearest < 14.0 and alpha <= 0.35
	return out


## Footprints and heights of every building, for the director's line-of-sight test (ShotSpecs.ray_blocked).
func shell_boxes() -> Array:
	var out: Array = []
	for item in _cut:
		var r: Rect2i = item["rect"]
		out.append({"bid": int(item.get("building_id", -1)), "rect": Rect2(Vector2(r.position), Vector2(r.size)), "h": float(item.get("h", 2.6))})
	return out


func _fade_for(dist: float) -> float:
	if dist >= FADE_FAR:
		return 1.0
	return lerpf(FADE_MIN, 1.0, clampf((dist - FADE_NEAR) / (FADE_FAR - FADE_NEAR), 0.0, 1.0))


## Sets how see-through one shell is using opaque per-pixel discard; no alpha blending or sorting.
## Shadows are disabled as soon as the shell thins so the roof does not keep the room dark.
func _set_shell_alpha(item: Dictionary, a: float) -> void:
	var mats: Array = item.get("mats", [])
	if mats.is_empty():
		for node in item.get("shell", []):
			if is_instance_valid(node):
				(node as Node3D).visible = a > 0.5
		return
	for material in mats:
		if material is ShaderMaterial:
			(material as ShaderMaterial).set_shader_parameter("u_fade_alpha", clampf(a, 0.0, 1.0))
	for node in item.get("shell", []):
		if is_instance_valid(node):
			var geo := node as GeometryInstance3D
			if geo != null:
				geo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if a < 0.9 else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	var bulb: OmniLight3D = item.get("bulb")
	if is_instance_valid(bulb):
		bulb.visible = a < 0.6
	var roof_sign: Node3D = item.get("sign")
	if is_instance_valid(roof_sign):
		roof_sign.visible = a > 0.9


## Opening every occupied building at once made whole blocks disappear and left the
## viewer looking at unrelated interiors. Opaque visibility switches avoid alpha sorting.
func _update_cutaway(delta: float) -> void:
	if world == null or _cut.is_empty():
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var occupied: Dictionary = {}
	for citizen in world.citizen_list:
		if not citizen.alive:
			continue
		var bid := int(citizen.act.get("building", -1))
		if bid < 0 or not world.buildings.has(bid):
			continue
		var building: Building = world.buildings[bid]
		var approaching := str(citizen.act.get("phase", "")) == "travel" and Vector2(citizen.pos).distance_to(Vector2(building.door)) <= 2.5
		if citizen.inside or approaching:
			occupied[bid] = true
	var screen_center := get_viewport().get_visible_rect().size * 0.5
	var ray_origin := cam.project_ray_origin(screen_center)
	var ray_direction := cam.project_ray_normal(screen_center)
	var ground_hit: Variant = Plane(Vector3.UP, 0.0).intersects_ray(ray_origin, ray_direction)
	var focus := Vector3(world.map_size.x * 0.5, 0.0, world.map_size.y * 0.5)
	if ground_hit is Vector3:
		focus = ground_hit as Vector3
	var active_index := -1
	var nearest_distance := INF
	var active_distance := INF
	for i in _cut.size():
		var item: Dictionary = _cut[i]
		var rect: Rect2i = item["rect"]
		var centre: Vector3 = item["center"]
		var dx := maxf(maxf(float(rect.position.x) - focus.x, 0.0), focus.x - float(rect.end.x))
		var dz := maxf(maxf(float(rect.position.y) - focus.z, 0.0), focus.z - float(rect.end.y))
		var footprint_distance := Vector2(dx, dz).length()
		if footprint_distance < nearest_distance:
			nearest_distance = footprint_distance
			active_index = i
			active_distance = cam.global_position.distance_to(centre)
		if rect.has_point(Vector2i(roundi(focus.x), roundi(focus.z))):
			active_index = i
			active_distance = cam.global_position.distance_to(centre)
			break
	var active_bid := int(_cut[active_index].get("building_id", -1)) if active_index >= 0 else -1
	# Reveal the building selected by the centre-screen ground ray whenever the camera
	# is zoomed in. This is deliberately independent of occupancy: every furnished
	# building can be inspected by the player.
	var requested_reveal_bid := active_bid if active_distance < FADE_FAR and nearest_distance < 18.0 else -1

	# Hysteresis: do not switch the cutaway target immediately when the centre ray
	# jitters across adjacent lot boundaries. A short confirmation window prevents
	# distant buildings from rapidly opening and closing.
	if requested_reveal_bid == _stable_reveal_bid:
		_candidate_reveal_bid = requested_reveal_bid
		_candidate_reveal_time = 0.0
	elif requested_reveal_bid != _candidate_reveal_bid:
		_candidate_reveal_bid = requested_reveal_bid
		_candidate_reveal_time = 0.0
	else:
		_candidate_reveal_time += delta
		if _candidate_reveal_time >= REVEAL_SWITCH_DELAY:
			_stable_reveal_bid = _candidate_reveal_bid
			_candidate_reveal_time = 0.0
	var reveal_bid := _stable_reveal_bid

	# The building the camera is physically inside right now: without this, a camera that ends up in a
	# roof films the inside of an opaque shell and the frame is black.
	var cam_bid := -1
	var cam_pos := cam.global_position
	for item in _cut:
		var rect: Rect2i = item["rect"]
		if not rect.has_point(Vector2i(roundi(cam_pos.x), roundi(cam_pos.z))):
			continue
		var top := float(item.get("center", Vector3.ZERO).y) + float(item.get("h", 0.0)) + 1.0
		if cam_pos.y < top:
			cam_bid = int(item.get("building_id", -1))
		break
	# The whole visible neighbourhood opens, not just the building under the centre of the screen: a shot
	# at 26 m frames five or six houses and the activity can be in any of them. Shells inside
	# Close-range shells remain dithered rather than being switched off abruptly.
	var revealed := _reveal_set(cam)
	if reveal_bid >= 0:
		revealed[reveal_bid] = true
	if cam_bid >= 0:
		revealed[cam_bid] = true
	var want_open: Array = []
	for item in _cut:
		var bid := int(item.get("building_id", -1))
		if revealed.has(bid) and cam.global_position.distance_to(item["center"]) <= HARD_OPEN_DIST:
			want_open.append(bid)
	want_open.sort()
	if want_open != _open_ids:
		_open_ids = want_open
		_apply_open_set()
	_reveal_dbg = {"reveal_bid": reveal_bid, "active_bid": active_bid, "cam_bid": cam_bid, "focus": focus,
		"active_distance": active_distance, "nearest": nearest_distance, "open_ids": _open_ids}
	for item in _cut:
		var bid := int(item.get("building_id", -1))
		if bid == _hard_open_bid or _open_ids.has(bid):
			continue                     # shell switched off: nothing to fade
		var target_alpha := 1.0
		if revealed.has(bid):
			target_alpha = _fade_for(cam.global_position.distance_to(item["center"]))

		# Smooth both opening and closing. This also lets the previous target finish
		# fading out instead of popping opaque on the exact frame the target changes.
		var current_alpha := float(item.get("alpha", 1.0))
		var next_alpha := move_toward(current_alpha, target_alpha, CUTAWAY_FADE_SPEED * maxf(delta, 0.0))
		if absf(next_alpha - current_alpha) < 0.002 and absf(target_alpha - next_alpha) < 0.002:
			next_alpha = target_alpha
		if absf(next_alpha - current_alpha) < 0.0005:
			continue
		item["alpha"] = next_alpha
		_set_shell_alpha(item, next_alpha)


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
	var crowns := ["#5f9a5a", "#79b366", "#8cc472"]
	for item in _trees:
		var p := Vector3(float(item["x"]) + 0.5, 0.0, float(item["y"]) + 0.5)
		var v: int = int(item["v"])
		var j: float = Style.hash2(int(item["x"]), int(item["y"]))
		var sc: float = 0.85 + j * 0.35
		var base := Basis(Vector3.UP, j * TAU).scaled(Vector3.ONE * sc)
		_tree_part(parts, "trunk", Transform3D(base, p + Vector3(0, 0.65 * sc, 0)), Color("#8a6244"))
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

## Hills in the ring, so the far green ends in a ridge instead of a bare plate. Offset is measured
## outwards from the map rectangle (not from the centre) because a wide shot shows only ~30 m of ring
## past the far edge: a ring drawn on a radius leaves the corners bare and the hills out of frame.
const HILL_COUNT := 26
const HILL_NEAR := 10.0     # metres past the map edge
const HILL_FAR := 34.0
const HILL_MIN_H := 10.0    # a 20 m hill 100 m out is ~190 px at 720p: the ridge does read
const HILL_MAX_H := 26.0


## Pure placement, so a test can check it without building a city.
static func hill_specs(map_size: Vector2) -> Array:
	var half := map_size * 0.5
	var out: Array = []
	for i in HILL_COUNT:
		var a: float = Style.hash2(i * 13, 91) * TAU
		var dir := Vector2(cos(a), sin(a))
		var off: float = lerpf(HILL_NEAR, HILL_FAR, Style.hash2(i * 7, 17))
		# distance from the centre to the map border along this direction
		var border: float = minf(half.x / maxf(absf(dir.x), 1e-4), half.y / maxf(absf(dir.y), 1e-4))
		var h: float = lerpf(HILL_MIN_H, HILL_MAX_H, Style.hash2(i * 5, 31))
		var p := half + dir * (border + off)
		# r stays under the clearance so no hill body reaches into the map, corners included
		out.append({"x": p.x, "z": p.y, "h": h, "r": minf(h * 1.4, off * 0.6)})
	return out


func _flush_hills() -> void:
	var dome := SphereMesh.new()
	dome.radius = 1.0
	dome.height = 2.0
	var mat := StandardMaterial3D.new()      # instance colour, no texture: fog at 100 m hides one
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.95
	var shades := [Color("#5f8a56"), Color("#6c9760"), Color("#7aa26b"), Color("#83978a")]
	var specs := hill_specs(Vector2(world.map_size))
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = dome
	mm.instance_count = specs.size()
	for i in specs.size():
		var s: Dictionary = specs[i]
		var h := float(s["h"])
		var r := float(s["r"])
		# a quarter of the dome stays under the ring ground: no floating base at the seam
		mm.set_instance_transform(i, Transform3D(
			Basis().scaled(Vector3(r, h * 1.25, r)),
			Vector3(float(s["x"]), -0.30 - h * 0.25, float(s["z"]))))
		mm.set_instance_color(i, shades[i % shades.size()].lightened(Style.hash2(i, 7) * 0.10))
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat
	# no shadow casting: a 20 m ridge on the map border would throw a long morning shadow into the streets
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_geo.add_child(mmi)


## Grass tufts: one MultiMesh, three crossed quads per clump, only on grass tiles next to a road
## (the tile a viewer actually looks at). Placed from a hash so the seed still decides everything.
var _grass: Array = []


func _flush_grass() -> void:
	return      # the spiky grass quads read as black shards from above; the ground is painted flat instead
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
			"bin":
				var bin := Node3D.new(); bin.position=Vector3(x,0,z); _geo.add_child(bin)
				_cyl(bin,Vector3(0,0.23,0),0.17,0.14,0.46,_mat("#3f474b"))
				_box(bin,Vector3(0,0.49,0),Vector3(0.38,0.05,0.38),_mat("#2f3639"))
			"planter":
				var planter := Node3D.new(); planter.position=Vector3(x,0,z); _geo.add_child(planter)
				_box(planter,Vector3(0,0.14,0),Vector3(0.56,0.28,0.56),_mat("#8a6240"))
				_box(planter,Vector3(0,0.36,0),Vector3(0.46,0.18,0.46),_mat("#4e7a3c",0.95))
	_flush_trees()
	_flush_grass()
	_flush_hills()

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
		var bm := BoxMesh.new(); bm.size = WorldScale.VEHICLE_BODY_SIZE
		body.mesh = bm; body.material_override = tint; body.position.y = WorldScale.VEHICLE_BODY_CENTER_Y
		var cab := MeshInstance3D.new()
		var cm := BoxMesh.new(); cm.size = WorldScale.VEHICLE_CAB_SIZE
		cab.mesh = cm; cab.material_override = _mat("#b9d5dc", 0.24); cab.position = WorldScale.VEHICLE_CAB_CENTER
		car.add_child(body); car.add_child(cab)
		# Headlights and rear lamps make the vehicle orientation legible without costly lights.
		for sx in [-1.0, 1.0]:
			var headlamp := MeshInstance3D.new()
			var hm := BoxMesh.new(); hm.size = Vector3(0.12, 0.07, 0.035)
			headlamp.mesh = hm; headlamp.material_override = _mat("#fff0bd", 0.35)
			headlamp.position = Vector3(0.24 * sx, 0.27, 0.87)
			car.add_child(headlamp)
			var taillamp := MeshInstance3D.new()
			var tm := BoxMesh.new(); tm.size = Vector3(0.11, 0.07, 0.035)
			taillamp.mesh = tm; taillamp.material_override = _mat("#c94b45", 0.4)
			taillamp.position = Vector3(0.24 * sx, 0.27, -0.87)
			car.add_child(taillamp)
		for sx in [-1.0, 1.0]:
			for sz in [-1.0, 1.0]:
				var wh := MeshInstance3D.new()
				var wm := CylinderMesh.new()
				wm.top_radius = WorldScale.VEHICLE_WHEEL_RADIUS
				wm.bottom_radius = WorldScale.VEHICLE_WHEEL_RADIUS
				wm.height = WorldScale.VEHICLE_WHEEL_WIDTH
				wh.mesh = wm; wh.material_override = _mat("#25282b"); wh.rotation.z = PI * 0.5
				wh.position = Vector3(sx * WorldScale.VEHICLE_WHEEL_X, WorldScale.VEHICLE_WHEEL_Y, sz * WorldScale.VEHICLE_WHEEL_Z)
				car.add_child(wh)
		add_child(car)
		_cars.append(car)
	_smoke = CPUParticles3D.new()
	_smoke.position = Vector3(_traffic_crossing.x, 0.5, _traffic_crossing.y)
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
		var s := Traffic.car_at(i, t, _traffic_lanes)
		var p: Vector2 = s["pos"]
		_cars[i].position = Vector3(p.x, 0.0, p.y)
		_cars[i].rotation.y = float(s["yaw"])
		_cars[i].visible = not (crash and p.distance_to(_traffic_crossing) < 1.5)
	_smoke.emitting = crash

func _process(_delta: float) -> void:
	if world != null and not _cars.is_empty(): _update_cars()
	if actors != null: actors.update_citizens(alpha)
	if world != null:
		_update_cutaway(_delta)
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
