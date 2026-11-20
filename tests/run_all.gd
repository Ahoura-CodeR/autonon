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
	var quiet: Array[String] = []
	for s in suites:
		print("\n### ", s)
		var out: Array = []
		var code := OS.execute(godot, ["--headless", "--path", ".", "-s", s], out, true)
		var text := "".join(out)
		var spoke := false
		for line in text.split("\n"):
			if line.contains("FAIL") or line.contains("== "):
				print("    ", line.strip_edges())
			# Suites summarise in different words ("RESULT: 16 checks, 0 failures", "PASS ...",
			# "failures: 0"); any of them means the suite really ran.
			if line.contains("PASS") or line.contains("FAIL") or line.contains("checks") or line.contains("failures"):
				spoke = true
		if not spoke:
			# A suite that prints no summary can hide a silent no-op, so name it instead of passing it.
			quiet.append(s)
			print("    WARNING: no summary line (exit ", code, ")")
		if code != 0:
			failed.append(s)
	print("\n== %d suites, %d failed ==" % [suites.size(), failed.size()])
	for s in failed:
		print("   FAILED  ", s)
	if quiet.size() > 0:
		print("   no summary from: ", ", ".join(quiet))
	quit(1 if failed.size() > 0 else 0)
