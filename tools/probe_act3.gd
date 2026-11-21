extends SceneTree
## Throwaway probe: why act 3 fails on seed 1 even though broke-then-stole pairs seem to exist.
## Prints the first-match actor the judge binds to, and every valid pair inside the act window.

func _init() -> void:
	var w := World.new_game(1)
	w.set_profile("story")
	w.run_ticks(World.TICKS_PER_DAY * 16)
	var entries := w.eventlog.entries
	var broke: Array = []
	var stole: Array = []
	for e in entries:
		var a := str(e.get("action", ""))
		var d := int(e.get("day", 0))
		if d < 6 or d > 12:
			continue
		if a == "low_funds" or a == "rent_arrears":
			broke.append([d, str(e.get("actor", "")), a])
		if (a == "steal" or a == "took_food_unpaid") and str(e.get("reason", "")).contains("_and_broke"):
			stole.append([d, str(e.get("actor", "")), a, str(e.get("reason", ""))])
	print("low_funds/rent_arrears in days 6-12: ", broke)
	print("steal/took_food_unpaid _and_broke in days 6-12: ", stole)
	var first := StoryActs._find(entries, ["low_funds", "rent_arrears"], 6, 12, {}, [])
	print("judge step 0 binds to: ", first)
	var pair_found := false
	for s in stole:
		for b in broke:
			if s[1] == b[1] and int(b[0]) <= int(s[0]):
				pair_found = true
	print("a valid ordered pair (broke then stole, same actor) exists: ", pair_found)
	quit(0)
