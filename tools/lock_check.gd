extends SceneTree
## Lock check: the sim must not move. The reference line is
##   story18 tick=7560 money=7241.92946117054 entries=273 alive=40
## (random events are ON here, unlike probe_digest).

func _init() -> void:
	var w := World.new_game(18)
	w.set_profile("story")
	w.run_ticks(World.TICKS_PER_DAY * 5)
	print("story18 tick=", w.tick, " money=", w.total_money(), " entries=", w.eventlog.entries.size(), " alive=", Demography.alive_count(w))
	var b := World.new_game(18)
	b.set_profile("balanced")
	b.run_ticks(World.TICKS_PER_DAY * 10)
	print("balanced18 tick=", b.tick, " money=", b.total_money(), " entries=", b.eventlog.entries.size(), " alive=", Demography.alive_count(b))
	quit(0)