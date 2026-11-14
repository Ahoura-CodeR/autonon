extends SceneTree
## Run: godot --headless --path . -s res://tests/test_save_identity.gd
## Two claims: a reordered config still lands on the right buildings, and a reloaded
## world keeps appending to the log it was saved with.

var checks := 0
var failures := 0


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("  %s  %s" % ["PASS" if ok else "FAIL", label])


func _init() -> void:
	var w := World.new_game(7)
	w.cfg["sim"]["random_events"] = false
	var shop := w.first_of_type("market")
	shop.cash = 777.0

	# same seed, config order reversed: the market's cash must follow the building, not slot 0
	var reordered: Dictionary = w.cfg.duplicate(true)
	reordered["buildings"] = reordered["buildings"].duplicate(true)
	reordered["buildings"].reverse()
	var back := World.from_dict(w.to_dict(), reordered)
	var found: Building = null
	for b in back.building_list:
		if b.name == shop.name:
			found = b
	check(found != null and found.cash == 777.0, "state follows the building when config order changes")

	# an unrelated building must not have picked the market's cash up
	var stolen := 0
	for b in back.building_list:
		if b.name != shop.name and b.cash == 777.0:
			stolen += 1
	check(stolen == 0, "no other building received the saved cash")

	# the log path rides along in the save (new_game does not open one, so set it explicitly)
	w.eventlog.path = "user://logs/test_identity.jsonl"
	var state := w.to_dict()
	check(str(state.get("log_path", "")) == w.eventlog.path, "save carries its log path")
	var w2 := World.from_dict(state)
	check(w2.eventlog.path == w.eventlog.path, "log path survives save/load")

	print("== %d checks, %d failed ==" % [checks, failures])
	quit(1 if failures > 0 else 0)
