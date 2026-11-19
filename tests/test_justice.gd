extends SceneTree

func _check(ok: bool, label: String) -> void:
	if not ok:
		printerr("FAIL: " + label)
		quit(1)

func _init() -> void:
	var cfg: Dictionary = World.load_config()
	var required := ["scam", "arson", "murder", "bribe"]
	for raw in Activities.all():
		var row: Dictionary = raw
		if str(row.get("id", "")) in required:
			_check(not bool(row.get("later", false)), "crime enabled: " + str(row["id"]))
	for crime_id in required:
		_check(cfg.get("drama", {}).has(crime_id), "drama config: " + crime_id)
	var police_found := false
	var doctor_found := false
	for raw_building in cfg.get("buildings", []):
		var building: Dictionary = raw_building
		police_found = police_found or str(building.get("job_title", "")) == "police"
		doctor_found = doctor_found or str(building.get("job_title", "")) == "doctor"
	_check(police_found and doctor_found, "police and doctor jobs")
	var w: World = World.new_game(31415, cfg)
	var suspect: Citizen = w.citizen_list[0]
	var victim: Citizen = w.citizen_list[1]
	for citizen in w.citizen_list:
		citizen.alive = true
		citizen.age = 30
		citizen.occupation = "unemployed"
	w.citizen_list[2].occupation = "police"
	w.citizen_list[3].occupation = "judge"
	_check(w.first_of_type("prison") != null, "prison exists")
	Society.register_crime(w, suspect, "scam", victim, "test_witness_case")
	_check(suspect.state == "arrested" and w.justice_cases.size() == 1, "witnessed crime enters custody and queues delayed trial")
	_check(int(w.counts.get("crimes", 0)) == 0, "registration does not count a completed crime")
	var queued: Dictionary = w.justice_cases[0]
	queued["trial_day"] = w.day()
	w.justice_cases[0] = queued
	w.rng.seed = 12345
	w._process_justice_cases()
	_check(w.justice_cases.is_empty() and Society.jailed(suspect, w), "trial verdict commits a prison sentence")
	_check(int(w.counts.get("arrests", 0)) == 1, "conviction records arrest")
	print("PASS: crime config and arrest → trial → prison chain")
	quit(0)

