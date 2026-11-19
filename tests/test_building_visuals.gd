extends SceneTree

var checks := 0
var failures := 0

func _check(ok: bool, label: String) -> void:
	checks += 1
	if ok:
		print("  PASS  ", label)
	else:
		failures += 1
		print("  FAIL  ", label)

func _init() -> void:
	var config := World.load_config()
	var entries: Array = config.get("buildings", [])
	var view := CityView.new()
	var supported_sides := true
	var door_fits := true
	for i in entries.size():
		var building := Building.from_config(i, entries[i])
		var side := view._door_side(building)
		supported_sides = supported_sides and (side == "north" or side == "south")
		var facade_width := float(building.zone.size.x) * 0.86
		var door_width := clampf(facade_width * 0.19, 0.82, 1.12)
		var center_x := float(building.zone.position.x) + float(building.zone.size.x) * 0.5
		var door_x := float(building.door.x) + 0.5
		door_fits = door_fits and absf(door_x - center_x) + door_width * 0.5 <= facade_width * 0.5
	_check(not entries.is_empty(), "building configuration loads")
	_check(supported_sides, "all configured entrances resolve to supported north/south facades")
	_check(door_fits, "all entrance apertures fit within their facade widths")
	for kind in ["asphalt", "concrete", "grass", "plaster", "roof", "wood"]:
		var texture := SurfaceTextures.make(kind, 32)
		_check(texture != null and texture.get_width() == 32 and texture.get_height() == 32, "procedural texture generated: %s" % kind)
	view.free()
	print("== %d checks, %d failures ==" % [checks, failures])
	quit(1 if failures > 0 else 0)
