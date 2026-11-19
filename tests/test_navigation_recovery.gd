extends SceneTree

var failures := 0
var checks := 0

func _check(ok: bool, label: String) -> void:
	checks += 1
	if ok:
		print("  PASS  ", label)
	else:
		failures += 1
		print("  FAIL  ", label)

func _init() -> void:
	var nav := Nav.new(Vector2i(9, 9))
	nav.set_solid(Vector2i(4, 4))
	var route := nav.find_path_near(Vector2i(1, 4), Vector2i(4, 4), 2)
	var resolved_ok := not route.is_empty()
	if resolved_ok:
		var dest: Vector2i = route["destination"]
		var path: Array = route["path"]
		resolved_ok = nav.is_walkable(dest) and dest != Vector2i(4, 4)
		if not path.is_empty():
			resolved_ok = resolved_ok and path[path.size() - 1] == dest
	_check(resolved_ok, "blocked destination resolves to a nearby reachable walkable tile")

	var sealed := Nav.new(Vector2i(9, 9))
	for y in range(9):
		sealed.set_solid(Vector2i(4, y))
	var no_route := sealed.find_path_near(Vector2i(1, 4), Vector2i(7, 4), 2)
	_check(no_route.is_empty(), "unreachable destination remains a clean failure instead of teleporting")
	print("== %d checks, %d failures ==" % [checks, failures])
	quit(1 if failures > 0 else 0)
