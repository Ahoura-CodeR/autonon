extends SceneTree
## Throwaway: economy variant comparison over 7 simulated days, seed 7.

func _init() -> void:
	var egp := 3.6
	var pwc := 60.0
	for raw in OS.get_cmdline_user_args():
		var s := str(raw).trim_prefix("--")
		if s.begins_with("egp="):
			egp = float(s.get_slice("=", 1))
		elif s.begins_with("pwc="):
			pwc = float(s.get_slice("=", 1))
	var cfg := World.load_config()
	cfg["sim"]["random_events"] = false
	cfg["economy"]["export_goods_price"] = egp
	cfg["economy"]["public_works_cap"] = pwc
	var w := World.new_game(7, cfg)
	w.run_ticks(World.TICKS_PER_DAY * 7)
	var m := Report.metrics(w)
	var hall := w.first_of_type("townhall")
	var score := 0
	for e in w.eventlog.entries:
		score += Director.score(e)
	print("RESULT egp=%.1f pwc=%.0f emp %d/%d unpaid %d evict %d confl %d marry %d treasury %.0f avg$ %.0f hunger %.0f deaths %d drama %d" % [
		egp, pwc, m["employed"], m["pop"], int(w.totals.get("unpaid_wages", 0)), int(w.totals.get("evictions", 0)),
		int(w.totals.get("interactions_conflict", 0)), int(w.totals.get("marriages", 0)), hall.cash,
		m["avg_money"], m["avg_hunger"], int(w.totals.get("deaths", 0)), score])
	quit()
