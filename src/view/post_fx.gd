class_name PostFx
extends CanvasLayer
## Cheap "miniature" look that works on GL Compatibility: tilt-shift blur, vignette, warm grade.
## Sits below the HUD (layer 5) so the interface stays crisp.

const SHADER_CODE := """
shader_type canvas_item;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear;
uniform float blur_strength : hint_range(0.0, 4.0) = 1.0;
uniform float vignette_amount : hint_range(0.0, 1.5) = 0.55;
uniform float saturation : hint_range(0.5, 2.0) = 1.08;
uniform float grain : hint_range(0.0, 0.1) = 0.025;
uniform float warmth : hint_range(-0.2, 0.2) = 0.03;

void fragment() {
	vec2 uv = SCREEN_UV;
	float band = clamp(smoothstep(0.40, 0.02, uv.y) + smoothstep(0.60, 0.98, uv.y), 0.0, 1.0);
	float r = blur_strength * band * 0.0035;
	vec3 col = vec3(0.0);
	float wsum = 0.0;
	for (int i = -2; i <= 2; i++) {
		float w = 1.0 - abs(float(i)) * 0.28;
		col += texture(screen_tex, uv + vec2(0.0, float(i) * r)).rgb * w;
		wsum += w;
	}
	col /= wsum;
	float lum = dot(col, vec3(0.299, 0.587, 0.114));
	col = mix(vec3(lum), col, saturation);
	col.r += warmth; col.b -= warmth;
	float d = distance(uv, vec2(0.5, 0.5));
	col *= 1.0 - vignette_amount * smoothstep(0.45, 0.95, d);
	col += (fract(sin(dot(uv * 1000.0 + fract(TIME), vec2(12.9898, 78.233))) * 43758.5453) - 0.5) * grain;
	COLOR = vec4(col, 1.0);
}
"""

var rect: ColorRect
var enabled := true


func _ready() -> void:
	layer = 5
	var sh := Shader.new()
	sh.code = SHADER_CODE
	var mat := ShaderMaterial.new()
	mat.shader = sh
	rect = ColorRect.new()
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.material = mat
	add_child(rect)


func set_enabled(on: bool) -> void:
	enabled = on
	visible = on
