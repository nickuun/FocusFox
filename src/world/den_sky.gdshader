// The sky outside the den's window. den_sky.gd works out what the sky should be doing
// for the time of day and feeds it in through these uniforms; this only paints it.
//
// Everything is in design pixels, not UV, so sizes read the same as the room art they sit
// behind. Only the window glass shows it: the wall is drawn on top, opaque everywhere else.
//
// Window finds (den_window.gd) use this too, drawn on a Sprite2D whose texture is the
// window's glass: its alpha is the mask. There is one sky behind the whole room, and every
// position here is in it. A window only differs in `sky_offset` (where its glass is) and
// `rect_size`, so whatever leaves one window arrives in the next.
shader_type canvas_item;

uniform vec2 rect_size = vec2(140.0, 270.0);
uniform vec2 sky_offset = vec2(0.0);

uniform vec4 sky_top : source_color = vec4(0.47, 0.71, 0.9, 1.0);
uniform vec4 sky_bottom : source_color = vec4(0.75, 0.88, 0.95, 1.0);
// The warm wash round a low sun (or the cool one round the moon). Alpha is strength.
uniform vec4 glow : source_color = vec4(1.0, 0.6, 0.4, 0.0);
uniform vec2 glow_pos = vec2(70.0, 200.0);

// The wide brightening round the sun or moon, far bigger than a window, so the windows
// nearest it are lighter even while it's behind the wall between them.
uniform vec4 haze = vec4(1.0, 0.95, 0.8, 0.0);
uniform vec2 haze_pos = vec2(70.0, 60.0);

uniform vec2 sun_pos = vec2(70.0, 60.0);
uniform float sun_radius = 9.0;
uniform float sun_alpha = 1.0;
uniform vec4 sun_color : source_color = vec4(1.0, 0.95, 0.75, 1.0);

uniform vec2 moon_pos = vec2(70.0, 60.0);
uniform float moon_radius = 7.0;
uniform float moon_alpha = 0.0;
// 0 new, 0.25 first quarter, 0.5 full, 0.75 last quarter.
uniform float moon_phase = 0.5;

uniform float star_alpha = 0.0;

// 0 clear, ~0.5 a few puffs, 1 overcast.
uniform float cloud_cover = 0.35;
uniform float cloud_offset = 0.0;
uniform vec4 cloud_light : source_color = vec4(1.0, 1.0, 1.0, 0.9);
uniform vec4 cloud_shade : source_color = vec4(0.78, 0.82, 0.9, 1.0);

uniform float horizon_y = 196.0;
uniform vec4 hill_far : source_color = vec4(0.55, 0.68, 0.66, 1.0);
uniform vec4 hill_near : source_color = vec4(0.38, 0.52, 0.42, 1.0);
uniform float seed = 3.0;

// Shooting stars: head.xy, tail.xy, and (alpha, width, comet).
uniform int streak_count = 0;
uniform vec4 streak_line[3];
uniform vec4 streak_look[3];
// Leaves: position.xy, turn, half length. Colours are already lit.
uniform int leaf_count = 0;
uniform vec4 leaf_at[8];
uniform vec4 leaf_colour[8];

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x),
		mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int k = 0; k < 4; k++) {
		v += a * noise(p);
		p = p * 2.03 + vec2(17.0, 5.0);
		a *= 0.5;
	}
	return v;
}

void fragment() {
	// The same sky, wherever in the room this patch of it is.
	vec2 px = UV * rect_size + sky_offset;

	float t = clamp(px.y / horizon_y, 0.0, 1.0);
	vec3 col = mix(sky_top.rgb, sky_bottom.rgb, t * t * (3.0 - 2.0 * t));
	col = mix(col, glow.rgb, glow.a * exp(-distance(px, glow_pos) / 70.0));

	col = mix(col, haze.rgb, haze.a * exp(-distance(px, haze_pos) / 230.0));

	// Stars: one candidate per 7px cell, most cells empty. Each twinkles on its own beat.
	if (star_alpha > 0.001) {
		vec2 cell = floor(px / 7.0);
		float h = hash(cell + seed);
		if (h > 0.84) {
			vec2 c = (cell + vec2(0.2 + 0.6 * hash(cell + 3.1), 0.2 + 0.6 * hash(cell + 7.7))) * 7.0;
			float big = step(0.97, h);
			float d = distance(px, c);
			float twinkle = 0.55 + 0.45 * sin(TIME * (0.8 + h * 2.5) + h * 60.0);
			float s = smoothstep(0.9 + big * 0.7, 0.0, d) * twinkle * star_alpha;
			// The bright few get a small cross, the way they do through glass.
			s += big * star_alpha * twinkle * 0.5 * (smoothstep(2.6, 0.0, abs(px.x - c.x)) * smoothstep(0.5, 0.0, abs(px.y - c.y))
				+ smoothstep(2.6, 0.0, abs(px.y - c.y)) * smoothstep(0.5, 0.0, abs(px.x - c.x)));
			col = mix(col, vec3(1.0, 0.97, 0.88), clamp(s, 0.0, 1.0));
		}
	}

	// Moon, with its real phase. The terminator is an ellipse across the disc; the dark
	// side keeps a faint earthshine so a thin crescent still reads as a whole moon.
	if (moon_alpha > 0.001) {
		vec2 q = (px - moon_pos) / moon_radius;
		float md = length(q);
		float disc = smoothstep(1.0, 0.82, md);
		float k = cos(6.2831853 * moon_phase) * sqrt(max(0.0, 1.0 - q.y * q.y));
		float lit = moon_phase < 0.5
			? smoothstep(k - 0.12, k + 0.12, q.x)
			: smoothstep(-k + 0.12, -k - 0.12, q.x);
		// Two soft maria, so it isn't a flat coin.
		float maria = 0.07 * (smoothstep(0.45, 0.1, distance(q, vec2(-0.25, -0.2)))
			+ smoothstep(0.35, 0.05, distance(q, vec2(0.3, 0.25))));
		vec3 lit_col = vec3(0.97, 0.95, 0.86) - maria;
		vec3 moon = mix(col * 0.9 + vec3(0.05, 0.06, 0.1), lit_col, lit);
		col = mix(col, moon, disc * moon_alpha);
		col += vec3(0.55, 0.62, 0.85) * moon_alpha * 0.18 * exp(-max(md - 1.0, 0.0) * 1.4) * (1.0 - disc);
	}

	for (int i = 0; i < streak_count; i++) {
		vec2 head = streak_line[i].xy;
		vec2 back = streak_line[i].zw - head;
		float along = clamp(dot(px - head, back) / dot(back, back), 0.0, 1.0);
		float off = distance(px, head + back * along);
		float a = streak_look[i].x * (1.0 - along);
		float w = streak_look[i].y;
		// A comet's tail is wide and soft, with a bright little head.
		col = mix(col, vec3(0.75, 0.85, 1.0), streak_look[i].z * a * 0.4 * smoothstep(w * 2.4, 0.0, off));
		col = mix(col, vec3(1.0, 0.98, 0.9), a * smoothstep(w, w * 0.3, off));
	}

	// Sun: a soft disc and a halo. Drawn before the hills, so it rises from behind them.
	float sd = distance(px, sun_pos) / sun_radius;
	col += sun_color.rgb * sun_alpha * 0.3 * exp(-max(sd - 1.0, 0.0) * 0.8);
	col = mix(col, sun_color.rgb, sun_alpha * smoothstep(1.0, 0.85, sd));

	// Clouds: stretched fbm, drifting. Thicker in the middle of a puff, lit on top.
	if (cloud_cover > 0.001) {
		vec2 cp = vec2((px.x + cloud_offset) / 46.0, px.y / 20.0 + seed);
		float n = fbm(cp);
		float edge = 1.0 - cloud_cover * 0.62;
		float puff = smoothstep(edge, edge + 0.12, n);
		// Fewer near the top of the glass and right on the hills: they sit in a band.
		puff *= smoothstep(10.0, 50.0, px.y) * smoothstep(horizon_y + 4.0, horizon_y - 30.0, px.y);
		float under = fbm(cp + vec2(0.0, 0.18));
		vec3 cc = mix(cloud_light.rgb, cloud_shade.rgb, smoothstep(-0.04, 0.1, under - n));
		col = mix(col, cc, puff * cloud_light.a);
	}

	// Two rows of distant hills.
	float far_ridge = horizon_y - 12.0 + 12.0 * fbm(vec2(px.x / 34.0, seed));
	float near_ridge = horizon_y + 2.0 + 9.0 * fbm(vec2(px.x / 22.0, seed + 9.0));
	col = mix(col, hill_far.rgb, smoothstep(far_ridge - 0.7, far_ridge + 0.7, px.y));
	col = mix(col, hill_near.rgb, smoothstep(near_ridge - 0.7, near_ridge + 0.7, px.y));

	for (int i = 0; i < leaf_count; i++) {
		vec2 q = px - leaf_at[i].xy;
		float c = cos(leaf_at[i].z);
		float s = sin(leaf_at[i].z);
		q = vec2(c * q.x + s * q.y, c * q.y - s * q.x) / leaf_at[i].w;
		float blade = 0.45 * (1.0 - q.x * q.x);
		float shape = smoothstep(blade + 0.12, blade - 0.12, abs(q.y)) * step(abs(q.x), 1.0);
		col = mix(col, leaf_colour[i].rgb * (abs(q.y) < 0.09 ? 0.65 : 1.0), shape);
	}

	// A ColorRect's texture is plain white; a window's is its glass.
	COLOR = vec4(col, texture(TEXTURE, UV).a);
}
