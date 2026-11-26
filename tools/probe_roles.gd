extends SceneTree
## Read-only: who actually staffs the law in a seed. Does a real officer with the police / judge / guard
## job exist (config gives court->judge, prison->guard, police->police), where do they stand relative to
## the venue doors, and can a dispatched officer physically reach a crime scene.
## Run: godot --headless --path . -s res://tools/probe_roles.gd -- --seed=7
## Touches nothing under data/ or src/.

func _init() -> void:
	var seed_value := 7
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--seed="):
			seed_value = int(a.get_slice("=", 1))
	var w := World.new_game(seed_value)
	w.set_profile("story")
	var census := {}
	for c in w.citizen_list:
		var k := str(c.occupation)
		census[k] = int(census.get(k, 0)) + 1
	var keys := census.keys()
	keys.sort()
	var parts := PackedStringArray()
	for k in keys:
		parts.append("%s=%d" % [k, int(census[k])])
	print("occupations: " + " ".join(parts))
	for t in ["police", "court", "prison", "townhall"]:
		for b in w.buildings_of_type(t):
			print("  venue %s #%d %s door=%s" % [t, b.id, b.name, str(b.door)])
	for role in ["police", "judge", "guard"]:
		var n := 0
		for c in w.citizen_list:
			if str(c.occupation) != role:
				continue
			n += 1
			var where := ""
			for t in ["police", "court", "prison"]:
				for b in w.buildings_of_type(t):
					where += " %s#%d=%.1fm" % [t, b.id, Vector2(c.pos).distance_to(Vector2(b.door))]
			print("  %s #%d %s pos=%s home=%d%s" % [role, c.id, c.name, str(c.pos), c.home, where])
		print("  %s total=%d" % [role, n])
	quit(0)
