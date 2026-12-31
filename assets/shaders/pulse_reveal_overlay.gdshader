shader_type spatial;
render_mode unshaded, depth_test_disabled, cull_back, blend_mix;

uniform vec4 outline_color : source_color = vec4(1.0, 0.24, 0.14, 1.0);
uniform float rim_power : hint_range(0.5, 5.0) = 1.9;
uniform float fill_alpha : hint_range(0.0, 0.6) = 0.16;
uniform float rim_alpha : hint_range(0.0, 1.0) = 0.85;

void fragment() {
	float ndotv = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float rim = pow(1.0 - ndotv, rim_power);
	float pulse = 0.86 + 0.14 * sin(TIME * 7.0);
	float a = clamp((fill_alpha + rim * rim_alpha) * pulse, 0.0, 0.90);
	ALBEDO = outline_color.rgb * (1.1 + rim * 0.8);
	ALPHA = a;
}
