extends SceneTree
## Read-only diagnostic for the justice chain: every crime report, the dice it faced, the dispatch and
## the arrest, in order. Nothing under data/ or src/ is touched.
## Run: godot --headless --path . -s res://tools/probe_justice_chain.gd -- --seed=7 --days=6

const TRACK := ["crime_reported", "dispatched", "arrested", "trial_verdict", "sentenced", "contact_aborted",
	"pickpocket", "steal", "fight", "scam", "murder", "arson", "bribe"]


func _init() -> void:
	var seed_value := 7
	var days := 6
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--seed="):
			seed_value = int(a.get_slice("=", 1))
		elif a.begins_with("--days="):
			days = int(a.get_slice("=", 1))
	var w: World = World.new_game(seed_value)
	w.set_profile("story")
	var events: Array = []
	w.event_logged.connect(func(e: Dictionary) -> void: events.append(e))
	w.run_ticks(World.TICKS_PER_DAY * days)
	var reported := 0
	var dispatched := 0
	var arrested := 0
	for raw in events:
		var e: Dictionary = raw
		var action := str(e.get("action", ""))
		if action == "crime_reported":
			reported += 1
		elif action == "dispatched":
			dispatched += 1
		elif action == "arrested":
			arrested += 1
		if action in TRACK:
			var d: Dictionary = e.get("details", {})
			print("d%-2d %s %-15s %-14s %s" % [int(e.get("day", 0)), str(e.get("time", "")), action,
				str(e.get("actor_name", e.get("actor", ""))), str(d)])
	var police := 0
	for c in w.citizen_list:
		if c.occupation == "police" or c.job >= 0:
			var b: Building = w.buildings.get(c.job)
			if b != null and b.type == "police":
				print("  officer #%d %s alive=%s jailed=%s occ=%s state=%s pos=%s" % [c.id, c.name, str(c.alive), str(Society.jailed(c, w)), c.occupation, c.state, str(c.pos)])
		if c.alive and c.occupation == "police" and not Society.jailed(c, w):
			police += 1
	print("trial_days=%.0f" % w.drama("trial_days", 1))
	print("== reported %d, dispatched %d, arrested %d, free police now %d, drama arrest_base=%.2f witness=%.2f ==" % [
		reported, dispatched, arrested, police, w.drama("arrest_base_chance", 0.12), w.drama("arrest_witness_bonus", 0.32)])
	quit(0)