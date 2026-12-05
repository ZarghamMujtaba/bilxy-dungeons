shader_type sky;
render_mode use_half_res_pass;

uniform float day_factor : hint_range(0.0, 1.0) = 1.0;
uniform float clouds_rotation = 0.0;
uniform float clouds_opacity : hint_range(0.0, 1.0) = 0.72;
uniform float stars_intensity : hint_range(0.0, 5.0) = 2.6;
uniform vec3 moon_dir = vec3(0.28, 0.48, -0.83);

uniform sampler2D moon_texture : source_color, filter_linear_mipmap;
uniform sampler2D stars_texture : source_color, filter_linear_mipmap;
uniform sampler2D clouds_texture : source_color, filter_linear_mipmap;

vec2 dir_to_uv(vec3 d) {
	float u = atan(-d.z, d.x) / (2.0 * PI) + 0.5;
	float v = 1.0 - (asin(clamp(d.y, -1.0, 1.0)) / PI + 0.5);
	return vec2(u, v);
}

void sky() {
	vec3 dir = normalize(EYEDIR);
	float up = clamp(dir.y, -0.2, 1.0);
	float h_band = pow(1.0 - clamp(abs(dir.y), 0.0, 1.0), 3.0);

	// Day & Sunset sky palette
	vec3 day_zenith = vec3(0.16, 0.45, 0.86);
	vec3 day_horizon = vec3(0.56, 0.78, 0.96);
	vec3 day_col = mix(day_horizon, day_zenith, smoothstep(0.0, 0.65, up));

	// Rich midnight-blue atmospheric night sky (clearly visible, never flat pitch-black)
	vec3 night_zenith = vec3(0.025, 0.05, 0.14);
	vec3 night_horizon = vec3(0.09, 0.15, 0.30);
	vec3 night_col = mix(night_horizon, night_zenith, smoothstep(0.0, 0.60, up));

	vec3 col = mix(night_col, day_col, day_factor);

	// Warm horizon glow around sunrise / sunset
	float twilight = smoothstep(0.0, 0.35, day_factor) * (1.0 - smoothstep(0.45, 0.85, day_factor));
	vec3 sun_d = normalize(LIGHT0_DIRECTION);
	float sun_look = clamp(dot(dir, sun_d), 0.0, 1.0);
	col += vec3(0.95, 0.42, 0.18) * twilight * h_band * (0.45 + 0.55 * sun_look);

	// Glowing Sun disk during day
	float sun_disc = smoothstep(0.9985, 0.9994, sun_look) * day_factor;
	float sun_halo = pow(sun_look, 36.0) * 0.45 * day_factor;
	col += vec3(1.0, 0.94, 0.78) * (sun_disc * 2.2 + sun_halo);

	// Bright Moon + lunar halo + crisp twinkling starfield at Night
	float night_vis = 1.0 - smoothstep(0.15, 0.75, day_factor);
	if (night_vis > 0.01 && dir.y > -0.05) {
		vec2 suv = dir_to_uv(normalize(vec3(dir.x + clouds_rotation * 0.0008, dir.y, dir.z)));
		vec3 st = texture(stars_texture, suv * 1.4).rgb;
		col += pow(st, vec3(1.35)) * stars_intensity * night_vis * smoothstep(-0.02, 0.25, dir.y);

		vec3 mdir = normalize(moon_dir);
		float m_dot = dot(dir, mdir);
		float m_halo = pow(clamp(m_dot, 0.0, 1.0), 48.0) * 0.55;
		float m_mask = smoothstep(0.9962, 0.9970, m_dot);
		if (m_mask > 0.01) {
			vec3 m_right = normalize(cross(vec3(0.0, 1.0, 0.0), mdir));
			vec3 m_up = cross(mdir, m_right);
			vec2 muv = vec2(dot(dir, m_right), dot(dir, m_up)) * 6.5 + 0.5;
			vec3 mtex = texture(moon_texture, clamp(muv, 0.0, 1.0)).rgb;
			col = mix(col, mtex * vec3(1.15, 1.22, 1.38) * 1.65, m_mask);
		}
		col += vec3(0.55, 0.72, 1.0) * m_halo * night_vis;
	}

	// Single-tap drifting stylized clouds above horizon
	if (dir.y > 0.01) {
		vec2 cuv = dir_to_uv(dir);
		cuv.x += clouds_rotation / 360.0;
		float cl = texture(clouds_texture, cuv).r;
		float cfade = smoothstep(0.01, 0.22, dir.y) * clouds_opacity * smoothstep(0.32, 0.78, cl);
		vec3 ccol = mix(vec3(0.24, 0.34, 0.56), vec3(0.96, 0.97, 1.0), day_factor);
		col = mix(col, ccol, clamp(cfade, 0.0, 0.88));
	}

	COLOR = col;
}
