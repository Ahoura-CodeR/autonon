extends SceneTree


func _init() -> void:
	var w := World.new_game(7)
	var a: Citizen = w.citizen_list[0]
	var b: Citizen = w.citizen_list[1]
	w.citizen_list = [a, b]
	a.age = 30
	b.age = 30
	a.spouse = -1
	b.spouse = -1
	var ra: Dictionary = a.relation(b.id)
	var rb: Dictionary = b.relation(a.id)
	ra["fr"] = 80.0
	rb["fr"] = 80.0
	for i in 100:
		Society._family(w)
	if a.spouse >= 0 or b.spouse >= 0:
		printerr("FAIL: marriage before love")
		quit(1)
		return
	Social._check_milestones(w, a, b, ra, rb, "positive", "test")
	for i in 100:
		if a.spouse >= 0:
			break
		Society._family(w)
	var arcs := Director.arcs(w.eventlog.entries)
	if a.spouse != b.id or arcs.size() != 1 or arcs[0]["steps"] != ["fell_in_love", "married"]:
		printerr("FAIL: actual relationship arc ", arcs)
		quit(1)
		return
	var historical := [
		{"day": 1, "actor_name": "Ali", "action": "married", "details": {"partner": "Sara"}},
		{"day": 2, "actor_name": "Sara", "action": "fell_in_love", "details": {"with": "Ali"}},
		{"day": 3, "actor_name": "Ali", "action": "broke_up", "details": {"with": "Sara"}},
		{"day": 4, "actor_name": "Ali", "action": "fell_in_love", "details": {"with": "Sara"}},
	]
	var old_arcs := Director.arcs(historical)
	if old_arcs.size() != 1 or old_arcs[0]["steps"] != ["married", "fell_in_love", "broke_up", "fell_in_love"]:
		printerr("FAIL: historical order lost ", old_arcs)
		quit(1)
		return
	print("PASS: love-gated marriage and chronological story arcs")
	quit(0)
