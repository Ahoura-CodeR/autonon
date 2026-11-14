extends SceneTree
## Runs the main suite plus every standalone test file and fails if any of them fails.
## Run: godot --headless --path . --import   (once, so class_name scripts register)
##      godot --headless --path . -s res://tests/run_all.gd
## Each test is its own SceneTree, so they run as child processes rather than in-process.

func _init() -> void:
	var godot := OS.get_executable_path()
	var dir := DirAccess.open("res://tests")
	var suites: Array[String] = ["res://tests/run_tests.gd"]
	for f in dir.get_files():
		if f.begins_with("test_") and f.ends_with(".gd"):
			suites.append("res://tests/" + f)
	suites.sort()
	var failed: Array[String] = []
	for s in suites:
		print("\n### ", s)
		var out: Array = []
		var code := OS.execute(godot, ["--headless", "--path", ".", "-s", s], out, true)
		var text := "".join(out)
		for line in text.split("\n"):
			if line.contains("FAIL") or line.contains("== "):
				print("    ", line.strip_edges())
		if code != 0:
			failed.append(s)
	print("\n== %d suites, %d failed ==" % [suites.size(), failed.size()])
	for s in failed:
		print("   FAILED  ", s)
	quit(1 if failed.size() > 0 else 0)
