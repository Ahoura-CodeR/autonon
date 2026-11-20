extends SceneTree
## Props: every kind builds, every catalogue prop resolves, and nothing outlives the citizen who
## held it. The last part runs the real actors for five simulated days and then tears them down,
## which is the check the phase asked for (prop nodes back to zero).
## Run: godot --headless --path . -s res://tests/test_props.gd

var checks := 0
var failures := 0
var _done := false


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
	print("  %s  %s" % ["PASS" if ok else "FAIL", label])


## Everything runs in the first frame: during _init() the nodes are not in the tree yet, so the
## actors would have no viewport and update_citizens() would fail on a null camera.
func _process(_delta: float) -> bool:
	if _done:
		return true
	_done = true
	_run()
	print("== %d checks, %d failed ==" % [checks, failures])
	quit(1 if failures > 0 else 0)
	return true


func _run() -> void:
	# ---- every kind builds something with a body, and freeing the parent takes it with it
	var holder := Node3D.new()
	root.add_child(holder)
	var empty: Array[String] = []
	for kind in Props.KINDS:
		var p := Props.build(str(kind))
		holder.add_child(p)
		if p.get_child_count() == 0 or str(p.get_meta("prop", "")) != str(kind):
			empty.append(str(kind))
	check(empty.is_empty(), "every prop kind builds a body%s" % ("" if empty.is_empty() else " -> " + ", ".join(empty)))
	check(Props.count(holder) == Props.KINDS.size(), "count sees all %d props" % Props.KINDS.size())
	holder.free()
	check(Props.count(root) == 0, "props die with their parent (no orphan)")

	# ---- a build/free cycle must not accumulate
	var cycle := Node3D.new()
	for i in 120:
		cycle.add_child(Props.build("cup" if i % 2 == 0 else "money"))
		cycle.free()
		cycle = Node3D.new()
	cycle.free()
	check(Props.count(root) == 0, "120 build/free cycles leak nothing")

	# ---- every prop the catalogue names has a real mesh (or the documented cube fallback)
	var fallback: Array[String] = []
	for a in Activities.all():
		var def: Dictionary = a
		var kind := str(def.get("prop", ""))
		if kind != "" and not (kind in Props.KINDS):
			fallback.append("%s:%s" % [str(def.get("id", "")), kind])
	check(fallback.is_empty(), "every catalogue prop is a known kind%s" % ("" if fallback.is_empty() else " -> " + ", ".join(fallback)))

	# ---- which prop an action asks for
	var w := World.new_game(11)
	var c: Citizen = w.citizen_list[0]
	c.act = {"type": "eat", "phase": "do"}
	check(Props.kind_for(w, c) == "plate", "eating asks for a plate")
	c.act = {"type": "eat", "phase": "travel"}
	check(Props.kind_for(w, c) == "", "empty-handed while travelling")
	c.act = {"type": "activity", "phase": "do", "aid": "steal"}
	check(Props.kind_for(w, c) == "money", "theft asks for the money prop")

	# ---- five days of the real actors, then teardown
	var view := CityView.new()
	root.add_child(view)
	var actors := CityActors3D.new()
	root.add_child(actors)
	actors.setup(view, w)
	var alive := 0
	for c2 in w.citizen_list:
		if c2.alive:
			alive += 1
	check(actors._rigs.size() == alive, "a rig per living citizen (%d)" % alive)
	var balanced := true
	for day in 5:
		for hour in 24:
			w.run_ticks(60)
			actors.update_citizens(0.05)
		var holding := 0
		for cid in actors._rigs:
			var rig: Variant = actors._rigs[cid]
			if str(rig.prop_kind) != "":
				holding += 1
		if Props.count(actors) != holding:
			check(false, "day %d: %d prop nodes for %d holders" % [day + 1, Props.count(actors), holding])
			balanced = false
			break
	if balanced:
		check(true, "five days: prop nodes always equal the number of holders")
	actors.free()
	check(Props.count(root) == 0, "after teardown the city holds zero props")
	view.free()
	check(root.get_child_count() == 0, "and zero nodes of any kind (nothing outlived the actors)")
