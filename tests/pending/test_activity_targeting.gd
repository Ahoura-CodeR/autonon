extends SceneTree

var failures := 0

func check(ok: bool, label: String) -> void:
	if ok:
		print("PASS ", label)
	else:
		failures += 1
		printerr("FAIL ", label)

func _init() -> void:
	var w := World.new_game(88021)
	var actor: Citizen = w.citizen_list[0]
	var victim: Citizen = w.citizen_list[1]
	var market: Building = w.first_of_type("market")
	check(market != null, "test world has a market venue")
	if market == null:
		quit(1)
		return

	# Stage a victim already present inside the venue. The actor arrives and selects them.
	actor.alive = true
	victim.alive = true
	actor.pos = market.door
	victim.pos = market.door
	victim.inside = true
	victim.state = "acting"
	victim.act = {"type": "activity", "aid": "cafe_sit", "building": market.id, "phase": "do", "elapsed": 2, "duration": 30}
	actor.act = {"type": "activity", "aid": "steal", "building": market.id, "target": -1, "phase": "travel", "elapsed": 0, "duration": 0, "started": w.tick}
	Actions._arrive(actor, w)
	check(int(actor.act.get("target", -1)) == victim.id, "crime persists the selected victim id")
	check(str(victim.act.get("type", "")) == "reaction", "victim receives a simulation reaction state")
	check(str(victim.act.get("reaction", "")) == "fall", "theft victim receives a fall reaction")
	check(victim.state == "acting" and victim.inside, "victim remains in a coherent finite acting state")
	check(not Actions.is_interruptible(victim), "reaction cannot be interrupted by a new decision")
	check(not Actions.is_interruptible(actor), "committed crime cannot be interrupted before its outcome resolves")
	check(Activities._nearby_partner(actor, w, market.id) == victim, "crime resolution uses the same persisted victim")
	var reaction_duration := int(victim.act.get("duration", 0))
	check(reaction_duration == int(actor.act.get("duration", 0)) + 1, "victim reaction lasts through the crime and then expires")
	for _i in reaction_duration:
		Actions.tick(victim, w)
	check(victim.state == "idle" and victim.act.is_empty(), "reaction returns citizen to decision state")

	# Outdoor incidents use a bounded radius and never select a distant citizen.
	var outdoor_actor: Citizen = w.citizen_list[3]
	var outdoor_victim: Citizen = w.citizen_list[4]
	outdoor_actor.inside = false
	outdoor_victim.inside = false
	outdoor_actor.pos = Vector2i(12, 12)
	outdoor_victim.pos = Vector2i(14, 12)
	check(Activities.select_target(outdoor_actor, w, -1, "fight") == outdoor_victim.id, "outdoor crime selects a nearby participant")
	outdoor_victim.pos = Vector2i(30, 25)
	check(Activities.select_target(outdoor_actor, w, -1, "fight") == -1, "outdoor crime rejects distant bystanders")

	# Missing/corrupt venue ids fail safely rather than running an activity at an invalid location.
	var orphan: Citizen = w.citizen_list[2]
	orphan.act = {"type": "activity", "aid": "hospital_visit", "building": 999999, "target": -1, "phase": "travel", "elapsed": 0, "duration": 0, "started": w.tick}
	Actions._arrive(orphan, w)
	check(orphan.state == "idle" and orphan.act.is_empty(), "missing activity venue fails safely")

	# The catalogue must never silently point to a pose that the procedural rig cannot interpret.
	var supported := ["idle", "sleep", "eat", "cook", "shop", "work", "talk", "walk", "drive", "study", "sit", "exercise", "fight", "kiss", "pray"]
	var ids := {}
	for raw in Activities.all():
		var d: Dictionary = raw
		var aid := str(d.get("id", ""))
		check(aid != "" and not ids.has(aid), "activity id unique: " + aid)
		ids[aid] = true
		check(float(d.get("mins", 0)) > 0.0, "positive activity duration: " + aid)
		check(supported.has(str(d.get("pose", ""))), "supported pose: " + aid)
		check(not (d.get("loc", []) as Array).is_empty(), "venue declared: " + aid)
	check(ids.size() == 69, "all 69 catalogue activities are loaded")

	# Every configured workplace gets a job-specific, stable activity rather than a random
	# townhall pose/prop that changes with the simulation clock.
	for raw_building in w.cfg.get("buildings", []):
		var bd: Dictionary = raw_building
		var title := str(bd.get("job_title", ""))
		if title == "":
			continue
		var visual := Activities.for_job(w, str(bd.get("type", "")), title, 0)
		check(not visual.is_empty(), "job animation exists for occupation: " + title)
		var stable_aid := str(visual.get("id", ""))
		w.tick += 37
		var stable_again := Activities.for_job(w, str(bd.get("type", "")), title, 0)
		check(str(stable_again.get("id", "")) == stable_aid, "job animation stable across ticks: " + title)

	print("Activity targeting failures: ", failures)
	quit(1 if failures else 0)
