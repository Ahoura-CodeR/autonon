class_name SurfaceTextures
extends RefCounted
## Deterministic, tileable procedural materials. The patterns are deliberately low-contrast:
## they add surface character without turning the city into noisy camouflage at game-camera scale.

static func _hash_cell(x: int, y: int) -> float:
	var n: int = ((x * 374761393 + y * 668265263) ^ (x * y * 1274126177)) & 0x7fffffff
	n = ((n ^ (n >> 13)) * 1274126177) & 0x7fffffff
	n = n ^ (n >> 16)
	return float(n & 0x7fffffff) / 2147483647.0


static func _smooth(t: float) -> float:
	return t * t * (3.0 - 2.0 * t)


static func _value_noise(u: float, v: float, cells: int) -> float:
	var px := u * float(cells)
	var py := v * float(cells)
	var ix := int(floor(px))
	var iy := int(floor(py))
	var fx := _smooth(px - floor(px))
	var fy := _smooth(py - floor(py))
	var x0 := posmod(ix, cells)
	var x1 := posmod(ix + 1, cells)
	var y0 := posmod(iy, cells)
	var y1 := posmod(iy + 1, cells)
	var a := lerpf(_hash_cell(x0, y0), _hash_cell(x1, y0), fx)
	var b := lerpf(_hash_cell(x0, y1), _hash_cell(x1, y1), fx)
	return lerpf(a, b, fy)


static func _fbm(u: float, v: float) -> float:
	return (_value_noise(u, v, 4) * 0.48 + _value_noise(u, v, 11) * 0.32 + _value_noise(u, v, 29) * 0.20) - 0.5


static func make(kind: String, size: int = 128) -> Texture2D:
	var image := Image.create(size, size, false, Image.FORMAT_RGBA8)
	for y in size:
		for x in size:
			var u := float(x) / float(size)
			var v := float(y) / float(size)
			var broad := _fbm(u, v)
			var fine := _value_noise(u, v, 53) - 0.5
			var micro := _value_noise(u, v, 97) - 0.5
			var col := Color.WHITE
			match kind:
				"asphalt":
					var grit := broad * 0.12 + fine * 0.075 + micro * 0.045
					var base := Color(0.235, 0.265, 0.265)
					col = Color(base.r + grit, base.g + grit, base.b + grit, 1.0)
					# Tiny aggregate flecks; restrained so the road remains visually calm.
					if micro > 0.39 and fine > 0.12:
						col = col.lightened(0.10)
					elif micro < -0.43:
						col = col.darkened(0.08)
				"concrete":
					var grain := broad * 0.075 + fine * 0.045 + micro * 0.025
					var base := Color(0.68, 0.65, 0.59)
					col = Color(base.r + grain, base.g + grain, base.b + grain, 1.0)
					# Subtle large paver joints, not a high-contrast checkerboard.
					var gx := absf(_fract(u * 4.0) - 0.5)
					var gy := absf(_fract(v * 4.0) - 0.5)
					if gx < 0.009 or gy < 0.009:
						col = col.darkened(0.055)
				"grass":
					var blades := sin((u * 37.0 + v * 19.0) * TAU) * 0.018
					var variation := broad * 0.14 + fine * 0.075 + blades
					col = Color(0.31 + variation, 0.48 + variation, 0.265 + variation * 0.78, 1.0)
					if micro > 0.43:
						col = col.lightened(0.06)
				"plaster":
					var stucco := broad * 0.055 + fine * 0.025 + micro * 0.018
					var base := Color(0.86, 0.81, 0.70)
					col = Color(base.r + stucco, base.g + stucco, base.b + stucco, 1.0)
					# Very faint mineral mottling.
					if _value_noise(u, v, 7) > 0.84:
						col = col.darkened(0.025)
				"wood":
					var grain_wave := sin((v * 22.0 + broad * 0.22) * TAU) * 0.5 + 0.5
					var grain := broad * 0.12 + fine * 0.025 + (grain_wave - 0.5) * 0.035
					var value := clampf(0.78 + grain, 0.0, 1.0)
					col = Color(value, value * 0.96, value * 0.90, 1.0)
				"roof":
					var row := int(floor(v * 12.0))
					var tile_u := _fract(u * 8.0 + (0.5 if row % 2 == 1 else 0.0))
					var tile_v := _fract(v * 12.0)
					var seam := tile_u < 0.018 or tile_v < 0.025
					var tile_shade := 0.035 if _hash_cell(posmod(int(u * 8.0), 8), posmod(row, 12)) > 0.52 else -0.025
					var roof_noise := broad * 0.055 + fine * 0.018 + tile_shade
					var value := clampf(0.76 + roof_noise, 0.0, 1.0)
					col = Color(value, value, value, 1.0)
					if seam:
						col = col.darkened(0.20)
				_:
					var neutral := 0.5 + broad * 0.06 + fine * 0.025
					col = Color(neutral, neutral, neutral, 1.0)
			image.set_pixel(x, y, col)
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)


static func _fract(value: float) -> float:
	return value - floor(value)
