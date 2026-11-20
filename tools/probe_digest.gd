extends SceneTree
## Digest of a run, for proving that a change did not move the simulation: run the same seed twice
## on two revisions and the two lines must be equal, character for character.
## Run: godot --headless --path . -s res://tools/probe_digest.gd -- --days=5 --seed=7 --profile=balanced

func _arg(name: String, fallback: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % name):
			return a.substr(name.length() + 3)
	return fallback


func _init() -> void:
	var days := int(_arg("days", "5"))
	var w := World.new_game(int(_arg("seed", "7")))
	w.cfg["sim"]["random_events"] = false
	w.set_profile(_arg("profile", "balanced"))
	w.run_ticks(days * World.TICKS_PER_DAY)
	var people := []
	for c in w.citizen_list:
		people.append("%d:%s:%d:%.2f:%.2f:%d:%d" % [
			c.id, c.occupation, c.job, c.money, c.hunger, c.home, c.spouse])
	people.sort()
	var keys: Array = w.totals.keys()
	keys.sort()
	var counts := ""
	for k in keys:
		counts += "%s=%s;" % [str(k), str(w.totals[k])]
	print("digest days=%d seed=%s profile=%s tick=%d alive=%d money=%.2f injected=%.2f drained=%.2f" % [
		days, _arg("seed", "7"), _arg("profile", "balanced"), w.tick, Demography.alive_count(w),
		w.total_money(), w.money_injected, w.money_drained])
	print("counts ", counts)
	print("people ", "|".join(people))
	quit(0)
