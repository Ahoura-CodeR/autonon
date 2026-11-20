extends SceneTree

var failures := 0

func check(ok: bool, label: String) -> void:
	if ok:
		print("PASS ", label)
	else:
		failures += 1
		printerr("FAIL ", label)

func _init() -> void:
	var w := World.new_game(90217)
	var a: Citizen = w.citizen_list[0]
	var b: Citizen = w.citizen_list[1]
	a.pos = Vector2i(20, 20)
	b.pos = Vector2i(21, 20)
	a.inside = false
	b.inside = false

	# Both participants must arrive before a paired date starts, then share one duration.
	var pair_id := "0_1_test"
	a.act = {"type":"activity", "aid":"date", "building":-1, "target":b.id, "phase":"rendezvous", "elapsed":0, "duration":0, "pair_id":pair_id, "pair_role":"lead"}
	b.act = {"type":"activity", "aid":"date", "building":-1, "target":a.id, "phase":"rendezvous", "elapsed":0, "duration":0, "pair_id":pair_id, "pair_role":"partner"}
	a.state = "acting"
	b.state = "acting"
	Actions._try_start_pair(a, w)
	check(str(a.act.get("phase", "")) == "do" and str(b.act.get("phase", "")) == "do", "paired activity starts both participants together")
	check(int(a.act.get("duration", 0)) == int(b.act.get("duration", -1)), "paired participants share one activity duration")
	check(not Actions.is_interruptible(a) and not Actions.is_interruptible(b), "paired interaction cannot be interrupted independently")

	# Partner can finish its own animation first, but only the lead commits the outcome.
	var duration := int(a.act.get("duration", 0))
	b.act["elapsed"] = duration - 1
	Actions.tick(b, w)
	check(str(b.act.get("phase", "")) == "paired_complete_wait", "early finisher waits for the lead instead of cancelling the pair")
	a.act["elapsed"] = duration - 1
	Actions.tick(a, w)
	check(a.act.is_empty() and b.act.is_empty(), "lead completion closes both paired action states")
	check(int(w.counts.get("dates", 0)) == 1, "paired date resolves exactly once")

	# Marriage and divorce are now executable paired milestones, not permanently disabled data.
	a.relation(b.id)["fr"] = 85.0
	b.relation(a.id)["fr"] = 85.0
	a.act = {"type":"activity", "aid":"marry", "building":-1, "target":b.id, "phase":"do", "elapsed":120, "duration":120}
	b.act = {"type":"activity", "aid":"marry", "building":-1, "target":a.id, "phase":"do", "elapsed":120, "duration":120}
	Activities.complete(a, w, Activities.get_def("marry"), -1, "test")
	check(a.spouse == b.id and b.spouse == a.id, "marriage creates reciprocal spouse links")
	a.act = {"type":"activity", "aid":"divorce", "building":-1, "target":b.id, "phase":"do", "elapsed":90, "duration":90}
	b.act = {"type":"activity", "aid":"divorce", "building":-1, "target":a.id, "phase":"do", "elapsed":90, "duration":90}
	Activities.complete(a, w, Activities.get_def("divorce"), -1, "test")
	check(a.spouse == -1 and b.spouse == -1, "divorce clears both spouse links")
	check(not bool(Activities.get_def("marry").get("later", true)) and not bool(Activities.get_def("divorce").get("later", true)), "marriage and divorce are enabled in the activity catalogue")

	# Verbal arguments are paired and deterministically damage both sides of the relationship.
	a.relation(b.id)["fr"] = 40.0
	b.relation(a.id)["fr"] = 40.0
	a.relation(b.id)["cf"] = 12.0
	b.relation(a.id)["cf"] = 12.0
	a.act = {"type":"activity", "aid":"argue", "building":-1, "target":b.id, "phase":"do", "elapsed":25, "duration":25}
	b.act = {"type":"activity", "aid":"argue", "building":-1, "target":a.id, "phase":"do", "elapsed":25, "duration":25}
	Activities.complete(a, w, Activities.get_def("argue"), -1, "test")
	check(float(a.relation(b.id)["cf"]) > 12.0 and float(b.relation(a.id)["cf"]) > 12.0, "argument applies conflict consequences to both participants")
	check("argue" in Actions.PAIRED_ACTIVITIES and str(Activities.get_def("argue").get("pose", "")) == "talk", "argument is a synchronized verbal encounter, not a fight pose")

	# Cancellation of either participant tears down the shared encounter safely.
	a.act = {"type":"activity", "aid":"kiss", "building":-1, "target":b.id, "phase":"do", "elapsed":2, "duration":10, "pair_id":"cancel_pair", "pair_role":"lead"}
	b.act = {"type":"activity", "aid":"kiss", "building":-1, "target":a.id, "phase":"do", "elapsed":2, "duration":10, "pair_id":"cancel_pair", "pair_role":"partner"}
	a.state = "acting"
	b.state = "acting"
	Actions.cancel(a, w)
	check(a.act.is_empty() and b.act.is_empty() and a.state == "idle" and b.state == "idle", "cancelling one participant releases both sides")

	# Murder uses the persisted victim id and its mortality setting; no renderer-side target guess.
	var killer: Citizen = w.citizen_list[2]
	var victim: Citizen = w.citizen_list[3]
	killer.pos = Vector2i(30, 30)
	victim.pos = Vector2i(31, 30)
	killer.inside = false
	victim.inside = false
	killer.act = {"type":"activity", "aid":"murder", "building":-1, "target":victim.id, "phase":"do", "elapsed":30, "duration":30, "reason":"test"}
	w.cfg["drama"]["profiles"]["balanced"]["murder_mortality"] = 1.0
	w.cfg["drama"]["profiles"]["balanced"]["max_daily_deaths"] = 5
	w.counts["drama_deaths"] = 0
	Activities.complete(killer, w, Activities.get_def("murder"), -1, "test")
	check(not victim.alive and victim.state == "dead", "murder resolves against the persisted victim and applies death state")
	check(int(w.counts.get("drama_deaths", 0)) == 1, "murder death is counted once")

	# Hospital treatment reserves an on-shift doctor without cancelling the doctor's work.
	var hospital: Building = w.first_of_type("hospital")
	if hospital != null:
		var doctor: Citizen = w.citizen_list[4]
		var patient: Citizen = w.citizen_list[5]
		doctor.job = hospital.id
		doctor.occupation = "doctor"
		doctor.state = "acting"
		doctor.inside = true
		doctor.act = {"type":"work", "building":hospital.id, "phase":"do", "elapsed":0, "duration":100, "job_activity":"doctor"}
		patient.act = {"type":"activity", "aid":"hospital_visit", "building":hospital.id, "target":doctor.id, "phase":"rendezvous", "elapsed":0, "duration":0, "pair_id":"medical_pair", "pair_role":"lead"}
		patient.state = "acting"
		patient.inside = true
		doctor.act["service"] = {"id":"medical_pair", "aid":"hospital_visit", "customer":patient.id, "phase":"rendezvous", "elapsed":0, "duration":0, "job_activity":"doctor"}
		Actions._try_start_pair(patient, w)
		check(str(patient.act.get("phase", "")) == "do" and str(doctor.act.get("service", {}).get("phase", "")) == "do", "doctor and patient enter one synchronized treatment")
		check(str(doctor.act.get("type", "")) == "work" and int(doctor.act.get("duration", 0)) == 100, "doctor keeps the original work shift while treating")
		Actions.cancel(patient, w)
		check(not doctor.act.has("service") and str(doctor.act.get("type", "")) == "work", "cancelling treatment removes only the service overlay")
	else:
		check(false, "test world contains a hospital venue")

	# Cafe service is a linked overlay on the employee's work action.
	var cafe: Building = w.first_of_type("cafe")
	if cafe != null:
		var server: Citizen = w.citizen_list[6]
		var diner: Citizen = w.citizen_list[7]
		server.job = cafe.id
		server.state = "acting"
		server.act = {"type":"work", "building":cafe.id, "phase":"do", "elapsed":0, "duration":100}
		diner.act = {"type":"eat_out", "building":cafe.id, "phase":"do", "elapsed":0, "duration":25}
		Actions._attach_counter_service(diner, w, cafe)
		check(int(diner.act.get("target", -1)) == server.id and server.act.has("service"), "restaurant customer and server are explicitly linked")
		check(str(server.act["service"].get("kind", "")) == "serve", "server receives a serving animation state")
		Actions.cancel(diner, w)
		check(not server.act.has("service") and str(server.act.get("type", "")) == "work", "cancelled order releases the server without ending the shift")
	else:
		check(false, "test world contains a cafe venue")

	print("Paired interaction failures: ", failures)
	quit(1 if failures else 0)
