extends SceneTree

var failures := 0


func check(ok: bool, label: String) -> void:
	if ok:
		print("PASS ", label)
	else:
		failures += 1
		print("FAIL ", label)


func _init() -> void:
	var w := World.new_game(7)
	var c: Citizen = w.citizen_list[0]
	var expected := {
		"gym_workout": "gym",
		"school_class": "school",
		"library_study": "library",
		"hospital_visit": "hospital",
		"cinema": "cinema",
	}
	for activity in expected:
		var ty: String = expected[activity]
		var def := Activities.get_def(activity)
		var ids := Activities.venues(w, def)
		var buildings := w.buildings_of_type(ty)
		check(not buildings.is_empty() and ids.size() == buildings.size(), activity + " finds real venues only")
		for id in ids:
			check(w.buildings.has(id) and w.buildings[id].type == ty, activity + " venue type")
		var picked := Activities.pick_venue(c, w, def)
		check(w.buildings.has(picked) and w.buildings[picked].type == ty, activity + " picks real venue")

	for activity in expected:
		var ty: String = expected[activity]
		var removed := w.buildings_of_type(ty)
		for building in removed:
			w.building_list.erase(building)
		var fallback := Activities.pick_venue(c, w, Activities.get_def(activity))
		var fallback_type := "cafe" if ty in ["gym", "cinema"] else "townhall"
		check(w.buildings.has(fallback) and w.buildings[fallback].type == fallback_type, activity + " falls back when venue is absent")
		for building in removed:
			w.building_list.append(building)
	var parks := w.buildings_of_type("park")
	var park_venues := Activities.venues(w, {"loc": ["park"]})
	check(not parks.is_empty() and park_venues.size() == parks.size() and park_venues[0] == parks[0].id, "existing park is preferred to outdoors")
	for cafe in w.buildings_of_type("cafe"):
		w.building_list.erase(cafe)
	for gym in w.buildings_of_type("gym"):
		w.building_list.erase(gym)
	check(Activities.pick_venue(c, w, Activities.get_def("gym_workout")) == -2, "missing venue and fallback are unavailable")
	check(Activities.pick_venue(c, w, {"loc": ["station"]}) == -1, "missing station falls back outdoors")
	check(Activities.pick_venue(c, w, {"loc": ["unknown"]}) == -2, "unknown venue is unavailable")
	print("Activity venue failures: ", failures)
	quit(1 if failures else 0)
