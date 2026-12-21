// Paints the adventure map ground once into a baked texture: meadow, woodland
// floor, rock, sand, marsh and shaded water with surf. The map view renders it
// into a SubViewport a single time, so the noise below costs nothing per frame.
// mode 0 writes colour. mode 1 writes the water mask that the ground shader
// animates: R = open water, G = shore surf band, B = depth.
shader_type canvas_item;

uniform sampler2D tiles_a : filter_linear, repeat_disable; // water, sand, rock, forest
uniform sampler2D tiles_b : filter_linear, repeat_disable; // marsh, woods, meadow, road
uniform vec2 grid = vec2(36.0, 22.0);
uniform float tile = 72.0;
uniform int mode = 0;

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

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * vnoise(p);
		p = p * 2.03 + vec2(17.1, 9.7);
		a *= 0.5;
	}
	return v / 0.9375;
}

vec4 ta(vec2 t) {
	return texture(tiles_a, t / grid);
}

vec4 tb(vec2 t) {
	return texture(tiles_b, t / grid);
}

// Five taps round the edges off the bilinear diamonds between tile centres.
vec4 ta_soft(vec2 t, float r) {
	return (ta(t) * 2.0 + ta(t + vec2(r, 0.0)) + ta(t - vec2(r, 0.0)) + ta(t + vec2(0.0, r)) + ta(t - vec2(0.0, r))) / 6.0;
}

vec4 tb_soft(vec2 t, float r) {
	return (tb(t) * 2.0 + tb(t + vec2(r, 0.0)) + tb(t - vec2(r, 0.0)) + tb(t + vec2(0.0, r)) + tb(t - vec2(0.0, r))) / 6.0;
}

void fragment() {
	vec2 p = world;
	vec2 t = p / tile;
	vec2 warp = (vec2(fbm(p / 110.0), fbm(p / 110.0 + vec2(31.0, 17.0))) - 0.5) * 1.6;
	warp += (vec2(vnoise(p / 29.0), vnoise(p / 29.0 + 7.0)) - 0.5) * 0.3;
	vec2 tw = t + warp;
	vec4 a = ta_soft(tw, 0.35);
	vec4 b = tb_soft(tw, 0.35);
	vec4 wide = ta_soft(t + warp * 0.3, 1.05);

	float n1 = fbm(p / 260.0);
	float n2 = fbm(p / 70.0 + 5.0);
	float grain = vnoise(p / 2.6);
	float blades = vnoise(vec2(p.x / 2.0, p.y / 7.0) + 40.0);

	// Meadow: broad light and dark patches, then blade-shaped grain.
	vec3 g = mix(vec3(0.15, 0.29, 0.10), vec3(0.27, 0.45, 0.15), smoothstep(0.25, 0.68, n1));
	g = mix(g, vec3(0.42, 0.56, 0.20), smoothstep(0.52, 0.86, n2) * 0.55);
	g = mix(g, vec3(0.50, 0.52, 0.25), smoothstep(0.72, 0.92, n1) * 0.45);
	g *= 0.84 + 0.12 * grain + 0.12 * blades;
	g = mix(g, g * vec3(1.06, 1.06, 0.86) + vec3(0.03, 0.03, 0.0), smoothstep(0.3, 0.7, b.b) * 0.7);
	g = mix(g, vec3(0.12, 0.24, 0.09) * (0.85 + 0.3 * n2), smoothstep(0.3, 0.7, b.g) * 0.55);
	g = mix(g, vec3(0.07, 0.15, 0.06) * (0.8 + 0.4 * n2), smoothstep(0.35, 0.65, a.a));
	g = mix(g, vec3(0.44, 0.38, 0.25) * (0.88 + 0.2 * grain), smoothstep(0.3, 0.8, b.a) * 0.5);

	// Marsh: olive mud with dark pools.
	float marsh = smoothstep(0.38, 0.6, b.r);
	vec3 mcol = mix(vec3(0.21, 0.26, 0.13), vec3(0.31, 0.34, 0.16), n2) * (0.9 + 0.15 * grain);
	float pool = smoothstep(0.5, 0.56, fbm(p / 24.0 + 11.0));
	mcol = mix(mcol, vec3(0.08, 0.17, 0.21) + 0.05 * vnoise(p / 5.0), pool);
	g = mix(g, mcol, marsh);

	// Rock ground at the foot of the cliffs.
	float rock = smoothstep(0.4, 0.6, a.b + (n2 - 0.5) * 0.3);
	vec3 rcol = mix(vec3(0.31, 0.29, 0.25), vec3(0.54, 0.51, 0.44), fbm(p / 16.0));
	rcol *= 0.82 + 0.28 * vnoise(p / 4.0);
	g = mix(g, rcol, rock);

	// Sand, darker where it is wet.
	float sand = smoothstep(0.4, 0.6, a.g + (fbm(p / 30.0) - 0.5) * 0.3);
	vec3 scol = mix(vec3(0.74, 0.63, 0.42), vec3(0.86, 0.77, 0.54), fbm(p / 38.0)) * (0.92 + 0.12 * grain);
	scol = mix(scol, scol * 0.72, smoothstep(0.25, 0.48, a.r));
	g = mix(g, scol, sand);

	// Soft occlusion near forests and cliffs grounds the scenery.
	g *= 1.0 - (wide.a * 0.2 + wide.b * 0.12) * (1.0 - a.a);

	// A muddy bank on grass shores.
	float bank = smoothstep(0.32, 0.49, a.r) * (1.0 - sand);
	g = mix(g, vec3(0.30, 0.25, 0.16) * (0.85 + 0.3 * grain), bank * 0.8);

	// Water: teal shallows, deep blue channels, ripples and a foam edge.
	float water = smoothstep(0.47, 0.53, a.r);
	float depth = smoothstep(0.45, 0.98, wide.r);
	vec3 wcol = mix(vec3(0.15, 0.45, 0.56), vec3(0.06, 0.24, 0.46), smoothstep(0.0, 0.55, depth));
	wcol = mix(wcol, vec3(0.025, 0.10, 0.30), smoothstep(0.55, 1.0, depth));
	float ripple = fbm(vec2(p.x / 46.0, p.y / 13.0) + 3.0);
	wcol *= 0.84 + 0.3 * ripple;
	wcol = mix(wcol, vec3(0.22, 0.55, 0.6), (1.0 - smoothstep(0.53, 0.7, a.r)) * 0.45);
	float edge = smoothstep(0.5, 0.54, a.r) * (1.0 - smoothstep(0.58, 0.72, a.r));
	float foam = edge * smoothstep(0.25, 0.7, vnoise(p / 5.0) * 0.7 + vnoise(p / 13.0) * 0.5);
	wcol = mix(wcol, vec3(0.88, 0.95, 0.97), foam * 0.9);
	// A second, broken line of surf offshore on open water.
	float swell = smoothstep(0.62, 0.66, a.r) * (1.0 - smoothstep(0.7, 0.76, a.r)) * depth;
	wcol = mix(wcol, vec3(0.75, 0.88, 0.95), swell * smoothstep(0.55, 0.8, vnoise(p / 9.0)) * 0.5);
	vec3 col = mix(g, wcol, water);

	if (mode == 1) {
		float open_water = water * smoothstep(0.56, 0.7, a.r);
		COLOR = vec4(open_water, edge * water, depth, 1.0);
	} else {
		COLOR = vec4(col, 1.0);
	}
}
