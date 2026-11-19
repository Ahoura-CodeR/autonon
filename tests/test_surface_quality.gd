extends SceneTree

var checks := 0
var failures := 0

func _check(ok: bool, label: String) -> void:
	checks += 1
	if ok:
		print("PASS  ", label)
	else:
		failures += 1
		printerr("FAIL  ", label)

func _init() -> void:
	var low := SurfaceTextures.make("asphalt", 64)
	var medium := SurfaceTextures.make("concrete", 128)
	var high := SurfaceTextures.make("plaster", 256)
	_check(low.get_width() == 64 and low.get_height() == 64, "Low texture tier uses 64px surfaces")
	_check(medium.get_width() == 128 and medium.get_height() == 128, "Medium texture tier uses 128px surfaces")
	_check(high.get_width() == 256 and high.get_height() == 256, "High texture tier uses 256px surfaces")
	var lighting := CityLighting.new()
	lighting.set_quality(CityLighting.QUALITY_LOW)
	_check(lighting.quality_name() == "Low", "Low quality profile selectable")
	lighting.cycle_quality()
	_check(lighting.quality_name() == "Medium", "quality cycle advances to Medium")
	lighting.cycle_quality()
	_check(lighting.quality_name() == "High", "quality cycle advances to High")
	lighting.free()
	print("%d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)
