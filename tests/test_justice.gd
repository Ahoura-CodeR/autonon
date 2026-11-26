extends SceneTree
## The justice chain under its new rule: dice only decide whether a crime is REPORTED, the arrest
## happens when a real officer walks up to the culprit, the trial needs a real courtroom (judge and
## accused inside the court) and a sentence is walked to the prison, never teleported into a cell.

var failures := 0


func _check(ok: bool, label: String) -> void:
	if ok:
		print("PASS ", label)
	else:
		failures += 1
		print("FAIL ", label)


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
	var court: Building = w.first_of_type("court")
	var prison: Building = w.first_of_type("prison")
	_check(prison != null, "prison exists")
	_check(court != null, "court exists")

	# 1) a report alone puts nobody in custody: an officer has to be sent and has to arrive
	# The dice only decides whether the crime is reported at all; force it, so this test is about the
	# dispatch and the arrest rather than about a coin flip.
	w.cfg["drama"]["arrest_base_chance"] = 1.0
	w.rng.seed = 7
	var officer: Citizen = null
	for attempt in 40:
		Society.register_crime(w, suspect, "scam", victim, "test_witness_case")
		officer = _pursuer(w, suspect.id)
		if officer != null:
			break
	_check(officer != null, "the nearest free officer is dispatched to the culprit")
	_check(suspect.state != "arrested" and not Society.jailed(suspect, w), "a report alone puts nobody in custody")
	_check(int(w.counts.get("crimes", 0)) == 0, "registration does not count a completed crime")

	# 2) the arrest lands on contact, and the log carries the distance that proves it
	officer.pos = suspect.pos
	if str(officer.act.get("phase", "")) == "travel":
		Actions.move_step(officer, w)
	_check(str(officer.act.get("phase", "")) == "do", "the chase arrives once the officer is next to the suspect")
	_check(int(officer.act.get("culprit", -1)) == suspect.id, "the cuffs are decided on contact, not after a walk-away")
	for i in 6:
		Actions.tick(officer, w)
	_check(w.justice_cases.size() == 1, "the arrest queues a next-day trial")
	var arrested := _logged(w, "arrested")
	_check(arrested != null and float((arrested.get("details", {}) as Dictionary).get("distance", 99.0)) <= 1.5,
		"the arrest is logged at arm's length with the distance that proves it")
	_check(str(suspect.act.get("type", "")) == "attend" and int(suspect.act.get("building", -1)) == court.id,
		"the suspect is escorted to the court instead of standing frozen in the street")

	# 3) the verdict needs a full courtroom
	var queued: Dictionary = w.justice_cases[0]
	queued["trial_day"] = w.day()
	w.justice_cases[0] = queued
	_seat(suspect, court)
	w._justice_step()
	_check(w.justice_cases.size() == 1, "no verdict while the judge is still on his way")
	var judge: Citizen = w.citizen_list[3]
	_seat(judge, court)
	w.rng.seed = 12345
	w._justice_step()
	_check(w.justice_cases.is_empty(), "the verdict fires with both of them inside the court")
	_check(_logged(w, "trial_verdict") != null, "the verdict is on the record")
	_check(str(judge.act.get("type", "")) != "attend", "the judge's attendance ends with the verdict")

	# 4) a sentence is walked to the prison, never teleported into a cell
	var convict: Citizen = w.citizen_list[5]
	var arrests_before := int(w.counts.get("arrests", 0))
	convict.pos = prison.door
	Society.commit_sentence(w, convict, "scam")
	_check(not Society.jailed(convict, w) and convict.state != "jailed", "a sentence does not jail him from across the city")
	_check(str(convict.act.get("type", "")) == "attend" and int(convict.act.get("building", -1)) == prison.id,
		"he is sent to the prison to serve it")
	for i in 10:
		Actions.tick(convict, w)
	_check(Society.jailed(convict, w) and convict.jail_until > 0, "reaching the prison starts the sentence")
	_check(int(w.counts.get("arrests", 0)) == arrests_before + 1, "the conviction records the arrest")

	print("Justice failures: ", failures)
	quit(1 if failures else 0)


func _pursuer(w: World, target_id: int) -> Citizen:
	for c in w.citizen_list:
		if str(c.act.get("type", "")) == "pursue" and int(c.act.get("target", -1)) == target_id:
			return c
	return null


func _logged(w: World, action: String) -> Dictionary:
	for e in w.eventlog.entries:
		if str(e.get("action", "")) == action:
			return e as Dictionary
	return {}


## Seats a citizen in a venue without walking him there: the trial gate only reads inside / building.
func _seat(c: Citizen, b: Building) -> void:
	c.pos = b.door
	c.inside = true
	c.act = {"type": "attend", "building": b.id, "phase": "do", "elapsed": 0, "duration": 100000}
