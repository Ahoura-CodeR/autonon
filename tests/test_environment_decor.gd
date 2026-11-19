extends SceneTree
## Phase 4: decorative props must be deterministic, non-overlapping and placed on free tiles.

var failures := 0
var checks := 0

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("FAIL ", label)
	else:
		print("ok   ", label)

func _init() -> void:
	var cfg := World.load_config()
	var a := World.new_game(413, cfg)
	var b := World.new_game(413, cfg)
	check(a.decor.size() > 0, "decor generated")
	check(JSON.stringify(a.decor) == JSON.stringify(b.decor), "decor placement is deterministic")
	var supported := {"tree": true, "lamp": true, "bench": true, "bin": true, "planter": true}
	var unique := {}
	var valid := true
	var types := {}
	for item in a.decor:
		var kind := str(item.get("k", ""))
		var p := Vector2i(int(item.get("x", -1)), int(item.get("y", -1)))
		if not supported.has(kind) or p.x < 0 or p.y < 0 or p.x >= a.map_size.x or p.y >= a.map_size.y:
			valid = false
			continue
		types[kind] = true
		var key := "%d:%d" % [p.x, p.y]
		if unique.has(key):
			valid = false
		unique[key] = true
		if kind in ["tree", "lamp"] and a.ground_at(p.x, p.y) not in [0, 2]:
			valid = false
			
	check(valid, "props use supported kinds and unique in-bounds tiles")
	check(types.has("bin") and types.has("planter"), "public spaces include bins and planted features")
	var trees_walkable := true
	for item in a.decor:
		if str(item.get("k", "")) == "tree":
			var p := Vector2i(int(item["x"]), int(item["y"]))
			if a.nav.is_walkable(p):
				trees_walkable = false
	check(trees_walkable, "tree footprints remain blocked in navigation")
	print("== %d checks, %d failed ==" % [checks, failures])
	quit(1 if failures > 0 else 0)
