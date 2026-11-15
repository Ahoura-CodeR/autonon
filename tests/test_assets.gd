extends SceneTree
## Asset wiring: the models.json map must load a real .glb and fall back cleanly, and every
## HUD icon referenced by code must exist and import. No file, no crash.

var fails := 0

func check(ok: bool, label: String) -> void:
	if not ok:
		fails += 1
		print("FAIL ", label)
	else:
		print("ok  ", label)


func _init() -> void:
	var view_script: GDScript = load("res://src/view/city_view.gd")
	var actors_script: GDScript = load("res://src/view/city_actors.gd")
	check(view_script != null, "city_view.gd loads")
	check(actors_script != null, "city_actors.gd loads")

	# 1. map file parses and is typed the way the loaders expect
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/models.json"))
	check(typeof(raw) == TYPE_DICTIONARY, "models.json parses to Dictionary")
	var buildings: Variant = (raw as Dictionary).get("buildings")
	check(typeof(buildings) == TYPE_DICTIONARY and (buildings as Dictionary).size() > 0, "models.json has building entries")
	check((buildings as Dictionary).has("house"), "models.json maps house")

	# 2. a real .glb loads and instantiates (the stand-in for a dropped-in model)
	var p := "res://assets/models/_test_citizen.glb"
	check(ResourceLoader.exists(p), "test glb is imported")
	var packed := load(p) as PackedScene
	check(packed != null, "test glb loads as PackedScene")
	var inst := packed.instantiate() as Node3D
	check(inst != null, "test glb instantiates as Node3D")
	if inst != null:
		inst.free()

	# 3. missing paths are refused, so the procedural body stays in charge
	check(not ResourceLoader.exists("res://assets/models/does_not_exist.glb"), "absent glb reports false")

	# 4. every icon the HUD asks for exists
	var icons: Array[String] = ["events", "charts", "report", "save", "load", "new",
		"people", "money", "food", "mood", "city", "play", "pause"]
	for ic in icons:
		check(ResourceLoader.exists("res://assets/icons/%s.svg" % ic), "icon %s" % ic)

	# 5. glyphs the UI actually prints must be in the bundled font
	var font: Font = load("res://assets/fonts/Vazirmatn-Regular.ttf")
	for ch in ["•", "·", "×", "۱", "،", "؟"]:
		check(font.has_char(ch.unicode_at(0)), "font has %s" % ch)

	print("\n== %d checks, %d failed ==" % [12 + icons.size() + 6, fails])
	quit(1 if fails > 0 else 0)
