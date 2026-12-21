// The unexplored map: a starfield with soft, uneven edges round the explored
// area. `fog_mask` holds one texel per tile (1 = explored) with a border of
// `pad` unexplored texels, so the edge of the world is always dark.
shader_type canvas_item;

uniform sampler2D fog_mask : filter_linear, repeat_disable;
uniform vec2 grid = vec2(40.0, 26.0);
uniform float pad = 2.0;
uniform float tile = 72.0;
uniform float anim_time = 0.0;

varying vec2 world;

void vertex() {
	world = VERTEX;
}

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash12(i), hash12(i + vec2(1.0, 0.0)), f.x),
		mix(hash12(i + vec2(0.0, 1.0)), hash12(i + vec2(1.0, 1.0)), f.x), f.y);
}

float explored(vec2 t) {
	return texture(fog_mask, (t + pad) / grid).r;
}

float stars(vec2 p, float cell, float density, float radius, float seed) {
	vec2 c = floor(p / cell);
	float h = hash12(c + seed);
	if (h > density) {
		return 0.0;
	}
	vec2 o = (vec2(hash12(c + seed + 7.1), hash12(c + seed + 3.7)) * 0.8 + 0.1) * cell;
	float d = length(p - c * cell - o);
	float twinkle = 0.7 + 0.3 * sin(anim_time * (0.8 + h * 9.0) + h * 61.0);
	return smoothstep(radius, 0.0, d) * twinkle * (0.55 + 0.45 * h / density);
}

void fragment() {
	vec2 t = world / tile;
	// Deep inside the explored area there is no fog to draw.
	if (explored(t + vec2(0.9, 0.9)) + explored(t - vec2(0.9, 0.9)) + explored(t + vec2(0.9, -0.9)) + explored(t - vec2(0.9, -0.9)) > 3.995) {
		discard;
	}
	vec2 w = vec2(vnoise(world / 55.0), vnoise(world / 55.0 + 19.7)) - 0.5;
	w += (vec2(vnoise(world / 16.0 + 3.1), vnoise(world / 16.0 + 8.3)) - 0.5) * 0.5;
	vec2 tw = t + w * 0.42;
	float r = 0.42;
	float m = explored(tw) * 0.4 + (explored(tw + vec2(r, 0.0)) + explored(tw - vec2(r, 0.0))
		+ explored(tw + vec2(0.0, r)) + explored(tw - vec2(0.0, r))) * 0.15;
	float fog = 1.0 - smoothstep(0.3, 0.55, m);
	float rim = smoothstep(0.3, 0.5, m) * (1.0 - smoothstep(0.55, 0.9, m));
	if (fog + rim < 0.002) {
		discard;
	}

	// Rotated octaves hide the square lattice of the value noise.
	mat2 rot = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8));
	vec2 q = rot * world;
	float neb = vnoise(q / 310.0) * 0.5 + vnoise(rot * q / 133.0 + 4.0) * 0.3 + vnoise(q / 57.0 + 2.0) * 0.2;
	vec3 sky = mix(vec3(0.014, 0.018, 0.045), vec3(0.045, 0.042, 0.1), smoothstep(0.35, 0.8, neb));
	sky += vec3(0.008, 0.012, 0.03) * neb;
	float s = stars(world, 9.0, 0.16, 0.85, 0.0) * 0.55;
	s += stars(world, 23.0, 0.22, 1.3, 13.0) * 0.85;
	s += stars(world, 57.0, 0.3, 2.1, 29.0);
	float big = stars(world, 151.0, 0.35, 9.0, 41.0);
	vec3 col = sky + vec3(0.82, 0.88, 1.0) * s + vec3(0.55, 0.65, 1.0) * big * 0.35;

	// A dark rim just inside the explored edge, so the boundary reads as depth.
	vec3 rim_col = vec3(0.02, 0.025, 0.06);
	float ra = rim * 0.42 * (1.0 - fog);
	float alpha = fog + ra;
	COLOR = vec4((col * fog + rim_col * ra) / max(alpha, 0.001), alpha);
}
