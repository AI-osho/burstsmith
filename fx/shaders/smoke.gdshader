shader_type canvas_item;
// Lit smoke for particles. Shape comes from a painted puff atlas (3x3 cells, already lit from the upper left) or,
// without one, from a procedural sphere. Under-lit by the fire while young, eroding into wisps as it ages.
render_mode blend_mix;

uniform sampler2D noise_a : repeat_enable, filter_linear_mipmap;
uniform sampler2D shape_atlas : filter_linear_mipmap, repeat_disable;
uniform bool use_shape = false;
uniform int cell_mask = 511;
uniform vec4 smoke_light : source_color = vec4(0.45, 0.45, 0.47, 1.0);
uniform vec4 smoke_dark : source_color = vec4(0.07, 0.07, 0.08, 1.0);
uniform vec4 fire_tint : source_color = vec4(1.0, 0.35, 0.12, 1.0);
uniform float fire_glow = 1.5;     // HDR strength of the under-lighting while young
uniform float fire_fade = 5.0;     // how fast the under-lighting dies with age
uniform float opacity = 0.95;
uniform float erode_start = 0.05;
uniform float erode_end = 0.95;
uniform float edge = 0.14;
uniform float bump = 1.0;          // procedural: how strongly the noise bends the surface normal
uniform float warp = 0.25;
uniform float flow = 0.18;
uniform float scale_a = 0.45;
uniform vec3 light_dir = vec3(-0.45, -0.75, 0.5); // towards the light: upper left (screen y grows downwards)

varying float age;
varying vec2 rnd;
varying float cell;

void vertex() {
	age = INSTANCE_CUSTOM.y;
	float id = float(INSTANCE_ID) + 1.0;
	rnd = fract(vec2(sin(id * 12.9898) * 43758.5453, sin(id * 78.233) * 12345.678));
	int count = 0;
	for (int i = 0; i < 9; i++) { if (((cell_mask >> i) & 1) == 1) { count++; } }
	int pick = int(floor(fract(rnd.x * 5.17 + rnd.y * 3.3) * float(max(count, 1))));
	int found = 0;
	cell = 4.0;
	for (int i = 0; i < 9; i++) {
		if (((cell_mask >> i) & 1) == 1) {
			if (found == pick) { cell = float(i); }
			found++;
		}
	}
}

float h(vec2 uv) {
	return texture(noise_a, uv * scale_a + rnd + vec2(0.0, age * flow)).r;
}

float painted(vec2 uv) {
	vec2 c = vec2(mod(cell, 3.0), floor(cell / 3.0));
	return texture(shape_atlas, (c + clamp(uv, vec2(0.0), vec2(1.0))) / 3.0).r;
}

void fragment() {
	vec2 wuv = UV * 0.6 + rnd.yx + vec2(0.0, age * flow);
	vec2 w = vec2(texture(noise_a, wuv).r, texture(noise_a, wuv + vec2(0.31, 0.57)).r) - 0.5;
	vec2 q = UV + w * warp * (0.5 + age);
	float n = h(q);
	float dens;
	float shade;
	float under;
	if (use_shape) {
		vec2 suv = UV + w * warp * 0.4 * (0.3 + age);
		float pl = painted(suv);
		dens = pl * 1.25 * (0.7 + 0.6 * n);
		// the painting carries its own light: bright = lit side. Normalise so the puff's lit side reaches 1.
		shade = clamp(pl * 1.6 - 0.15, 0.0, 1.0) * mix(0.8, 1.0, n);
		float e = 1.0 / 96.0;
		float gy = painted(suv + vec2(0.0, e)) - painted(suv - vec2(0.0, e));
		under = clamp(0.5 - gy * 6.0, 0.0, 1.0) * smoothstep(0.35, 0.8, UV.y);
	} else {
		vec2 p = (q - 0.5) * 2.0;
		float r = length(p);
		dens = clamp(1.0 - r * r, 0.0, 1.0) * (0.45 + 0.9 * n);
		vec2 e = vec2(1.0 / 96.0, 0.0);
		vec2 grad = vec2(h(q + e.xy) - h(q - e.xy), h(q + e.yx) - h(q - e.yx)) / (2.0 * e.x);
		float z = sqrt(max(0.0, 1.0 - min(r * r, 1.0)));
		vec3 nrm = normalize(vec3(p - grad * bump * 0.08, z + 0.15));
		float diff = clamp(dot(nrm, normalize(light_dir)), 0.0, 1.0);
		shade = diff * mix(0.6, 1.0, clamp(n * 1.4 - 0.2, 0.0, 1.0));
		under = clamp(nrm.y * 0.9 + 0.35, 0.0, 1.0);
	}
	float th = mix(erode_start, erode_end, age);
	float a = smoothstep(th, th + edge, dens) * opacity;
	vec3 col = mix(smoke_dark.rgb, smoke_light.rgb, shade);
	col += fire_tint.rgb * fire_glow * exp(-age * fire_fade) * under;
	COLOR = vec4(col, a * COLOR.a);
}
