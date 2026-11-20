extends SceneTree

const Main = preload("res://src/main.gd")

func _init() -> void:
	var main := Main.new()
	main.world = World.new_game(7)
	var path := "user://reports/test_auto_report.md"
	DirAccess.make_dir_recursive_absolute("user://reports")
	if not main._export_report(path):
		printerr("FAIL: report export failed")
		main.free()
		quit(1)
		return
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null or not f.get_as_text().contains(Fa.t("report_title")):
		printerr("FAIL: report missing or invalid")
		main.free()
		quit(1)
		return
	f.close()
	DirAccess.remove_absolute(path)
	if main._export_report("user://missing_nonexistent_parent/test.md"):
		printerr("FAIL: report error not detected")
		main.free()
		quit(1)
		return
	main.free()
	print("PASS: report written and invalid destination rejected")
	quit(0)
