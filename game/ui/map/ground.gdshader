// Shows the baked map ground and moves light on the water. The water mask
// comes from the same bake, so glints and surf follow the painted shoreline.
shader_type canvas_item;

uniform sampler2D water_mask : filter_linear, repeat_disable;
uniform float anim_time = 0.0;

varying vec2 world;

void vertex() {
	world = VERTEX;
}

void fragment() {
	vec3 col = texture(TEXTURE, UV).rgb;
	vec4 m = texture(water_mask, UV);
	if (m.r + m.g > 0.01) {
		float t = anim_time;
		float w1 = sin(world.y * 0.19 + sin(world.x * 0.031 + t * 0.55) * 2.6 + t * 1.3);
		float w2 = sin(world.x * 0.093 - world.y * 0.061 + t * 0.8 + sin(world.y * 0.043) * 3.0);
		float glint = smoothstep(0.8, 0.98, w1 * 0.62 + w2 * 0.38);
		col += vec3(0.5, 0.72, 0.85) * glint * (0.16 + 0.12 * m.b) * m.r;
		float surf = m.g * (0.45 + 0.55 * sin(t * 1.5 + world.x * 0.045 + world.y * 0.06));
		col = mix(col, vec3(0.9, 0.96, 1.0), clamp(surf, 0.0, 1.0) * 0.35);
	}
	COLOR = vec4(col, 1.0);
}
