extends SceneTree
## Food-shortage experiment:
##   godot --headless --path . -s res://tests/run_experiment.gd -- --seed 7 --days 16 --event food_shortage --event-day 6
## Writes user://logs/experiment_<seed>.jsonl and user://reports/experiment_<seed>.md


func _arg(args: PackedStringArray, key: String, default_value: String) -> String:
	var i := args.find(key)
	if i >= 0 and i + 1 < args.size():
		return args[i + 1]
	return default_value


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var seed_val := int(_arg(args, "--seed", "7"))
	var days := int(_arg(args, "--days", "16"))
	var event_type := _arg(args, "--event", "food_shortage")
	var event_day := int(_arg(args, "--event-day", "6"))
	var w := World.new_game(seed_val)
	w.eventlog.open("user://logs/experiment_%d.jsonl" % seed_val)
	var fired := false
	while w.day() <= days:
		if not fired and w.day() == event_day and w.minute_of_day() >= 480:
			w.trigger_event(event_type)
			fired = true
		w.tick_once()
	w.eventlog.close()
	var report := Report.build(w)
	DirAccess.make_dir_recursive_absolute("user://reports")
	var f := FileAccess.open("user://reports/experiment_%d.md" % seed_val, FileAccess.WRITE)
	if f != null:
		f.store_string(report)
		f.close()
	print(report)
	print("\nLog: ", ProjectSettings.globalize_path("user://logs/experiment_%d.jsonl" % seed_val))
	print("Report: ", ProjectSettings.globalize_path("user://reports/experiment_%d.md" % seed_val))
	quit(0)
