shader_type sky;

// PROJECT VANGUARD: ZERO PROTOCOL — Lightweight Procedural Sky Shader
// Target: Godot 4.8 Forward Mobile (Intel UHD iGPU & Android arm64, < 0.15 ms)

uniform vec3 sky_top_color : source_color = vec3(0.08, 0.24, 0.52);
uniform vec3 sky_horizon_color : source_color = vec3(0.54, 0.72, 0.88);
uniform vec3 ground_bottom_color : source_color = vec3(0.10, 0.13, 0.18);
uniform vec3 ground_horizon_color : source_color = vec3(0.32, 0.40, 0.50);
uniform vec3 sun_color : source_color = vec3(1.0, 0.94, 0.82);
uniform vec3 cloud_color : source_color = vec3(0.95, 0.97, 1.0);
uniform vec3 cloud_shadow_color : source_color = vec3(0.45, 0.56, 0.70);
uniform float cloud_coverage : hint_range(0.0, 1.0) = 0.48;
uniform float cloud_speed : hint_range(0.0, 0.1) = 0.012;
uniform float sun_disc_size : hint_range(0.005, 0.08) = 0.022;
uniform float exposure : hint_range(0.5, 2.0) = 1.1;

// Sine-free 2D hash for stable mobile GPU precision (no Adreno/Mali banding)
float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

// 3-octave rotated value-noise FBM for lightweight volumetric-look clouds
float fbm3(vec2 p) {
	mat2 rot = mat2(vec2(0.80, 0.60), vec2(-0.60, 0.80));
	float v = 0.0;
	v += 0.55 * value_noise(p);
	p = rot * p * 2.07 + vec2(17.1, 31.7);
	v += 0.28 * value_noise(p);
	p = rot * p * 2.03 + vec2(43.2, 11.9);
	v += 0.17 * value_noise(p);
	return v;
}

void sky() {
	vec3 dir = normalize(EYEDIR);
	vec3 sun_dir = (length(LIGHT0_DIRECTION) < 0.01)
		? normalize(vec3(0.35, 0.45, -0.82))
		: normalize(LIGHT0_DIRECTION);

	// Upper sky gradient (zenith to horizon) and lower ground hemisphere
	float sky_t = pow(clamp(dir.y, 0.0, 1.0), 0.55);
	vec3 sky_col = mix(sky_horizon_color, sky_top_color, sky_t);

	float ground_t = pow(clamp(-dir.y, 0.0, 1.0), 0.45);
	vec3 ground_col = mix(ground_horizon_color, ground_bottom_color, ground_t);

	float horizon_blend = smoothstep(-0.02, 0.02, dir.y);
	vec3 col = mix(ground_col, sky_col, horizon_blend);

	// Soft Mie atmospheric scattering halo & crisp sun disc
	float sun_dot = max(dot(dir, sun_dir), 0.0);
	float above_horizon = smoothstep(-0.015, 0.025, dir.y);

	// Wide atmospheric scatter + warm horizon forward scattering
	float mie_wide = pow(sun_dot, 6.0) * 0.24;
	float mie_corona = pow(sun_dot, 48.0) * 0.52;
	float horizon_glow = pow(1.0 - clamp(abs(dir.y), 0.0, 1.0), 3.2) * pow(sun_dot, 2.5) * 0.28;
	col += sun_color * (mie_wide + mie_corona + horizon_glow) * above_horizon;

	// Crisp anti-aliased solar disc (cosine space avoids expensive acos)
	float cos_inner = cos(sun_disc_size);
	float cos_outer = cos(sun_disc_size * 1.45);
	float sun_disc = smoothstep(cos_outer, cos_inner, sun_dot) * above_horizon;

	// Lightweight 3-octave dome-projected clouds (skipped below horizon)
	float cloud_mask = 0.0;
	if (dir.y > 0.0 && cloud_coverage > 0.001) {
		vec2 cloud_uv = dir.xz / max(dir.y + 0.18, 0.18);
		vec2 wind_offset = vec2(1.0, 0.35) * (TIME * cloud_speed * 2.4);
		float n = fbm3(cloud_uv * 0.52 + wind_offset);

		float threshold = mix(0.82, 0.20, cloud_coverage);
		float raw_cloud = smoothstep(threshold, threshold + 0.24, n);
		float horizon_fade = smoothstep(0.0, 0.24, dir.y);
		cloud_mask = raw_cloud * horizon_fade;

		// Self-shading in denser cloud cores + sun silver-lining scatter
		float core_density = smoothstep(threshold + 0.04, threshold + 0.38, n);
		vec3 lit_cloud = mix(cloud_color, cloud_shadow_color, core_density * 0.65);
		float silver_lining = pow(sun_dot, 7.0) * (1.0 - core_density * 0.55) * 0.45;
		lit_cloud += sun_color * silver_lining;

		// Gently blend distant horizon clouds into atmospheric haze
		lit_cloud = mix(sky_horizon_color, lit_cloud, smoothstep(0.0, 0.32, dir.y));
		col = mix(col, lit_cloud, cloud_mask);
	}

	// Attenuate sun disc slightly when passing behind dense clouds
	col += sun_color * (sun_disc * 3.2 * (1.0 - cloud_mask * 0.82));

	COLOR = col * exposure;
}
