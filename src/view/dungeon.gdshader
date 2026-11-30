// Placeholder dungeon surfaces for the first-person view (Compatibility renderer, Q-57).
// Lighting follows Q-04 / MOV-06: bright within the light radius (dimming a little toward its edge),
// then fading to black just past the draw depth. Unshaded, so it looks the same on PC, Web and Android.
shader_type spatial;
render_mode unshaded, cull_disabled;

uniform vec3 base_color : source_color = vec3(0.45, 0.40, 0.34);
uniform vec3 line_color : source_color = vec3(0.20, 0.17, 0.14);
uniform float light_radius = 10.0;   // world units
uniform float draw_depth = 20.0;     // world units
uniform float tile = 2.0;            // world units per tile
uniform float bricks = 1.0;          // 1 = brick pattern, 0 = flat panels with a border

varying vec3 world_pos;
varying vec3 world_normal;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

float brick_lines(vec2 uv) {
	vec2 p = uv * vec2(2.0, 4.0);
	if (mod(floor(p.y), 2.0) > 0.5) {
		p.x += 0.5;
	}
	vec2 f = fract(p);
	float edge = min(min(f.x, 1.0 - f.x) * 0.5, min(f.y, 1.0 - f.y));
	return 1.0 - smoothstep(0.02, 0.05, edge);
}

float panel_lines(vec2 uv) {
	vec2 f = fract(uv);
	float edge = min(min(f.x, 1.0 - f.x), min(f.y, 1.0 - f.y));
	return 1.0 - smoothstep(0.015, 0.04, edge);
}

void fragment() {
	// Pick the two world axes the surface spans, so patterns line up from tile to tile.
	vec3 n = abs(world_normal);
	vec2 uv;
	if (n.y > 0.5) {
		uv = world_pos.xz / tile;
	} else if (n.x > 0.5) {
		uv = world_pos.zy / tile;
	} else {
		uv = world_pos.xy / tile;
	}
	float lines = bricks > 0.5 ? brick_lines(uv) : panel_lines(uv);
	vec3 color = mix(base_color, line_color, lines);
	float dist = length(world_pos - CAMERA_POSITION_WORLD);
	float fade_end = max(draw_depth, light_radius + 0.01);   // smoothstep needs edge0 < edge1
	float light = 1.0 - smoothstep(light_radius, fade_end, dist);
	light *= 1.0 - 0.25 * smoothstep(0.0, light_radius, dist);   // a little falloff inside the light
	ALBEDO = color * light;
}
