shader_type canvas_item;
// Fire for particles. Shape comes from a painted flame atlas (3x3 cells) or, without one, from a procedural blob.
// Noise flows through the shape and erodes it with age; heat picks the colour from the palette ramp, the hottest
// part goes HDR, and cooled parts turn to soot so the fire hands over to smoke. Age = INSTANCE_CUSTOM.y.
render_mode blend_mix;

uniform sampler2D noise_a : repeat_enable, filter_linear_mipmap;
uniform sampler2D noise_b : repeat_enable, filter_linear_mipmap;
uniform sampler2D ramp : source_color, filter_linear, repeat_disable;
uniform sampler2D shape_atlas : filter_linear_mipmap, repeat_disable;
uniform bool use_shape = false;
uniform int cell_mask = 511;       // which of the 9 atlas cells this layer may use (bit 0 = top-left)
uniform vec4 soot : source_color = vec4(0.12, 0.1, 0.1, 1.0);
uniform float hdr = 4.0;           // extra brightness of the hottest part
uniform float erode_start = 0.05;  // erosion threshold at birth
uniform float erode_end = 1.0;     // ... at death
uniform float erode_power = 1.0;   // >1 keeps the body longer, then burns away fast
uniform float edge = 0.1;          // softness of the burnt edge
uniform float flow = 0.6;          // how fast the inner noise rises
uniform float warp = 0.32;         // how much the silhouette is bent by noise
uniform float scale_a = 0.55;
uniform float scale_b = 0.9;
uniform float cool = 1.1;          // how fast heat drops with age
uniform float heat_bias = 0.25;
uniform float stretch = 1.15;      // procedural: > 1 makes the body taller than wide
uniform float squeeze = 1.0;       // procedural: > 1 narrows the body across its y axis
uniform float shape_mix = 0.65;    // painted: how much the painted shape (vs noise) decides the density

varying float age;
varying vec2 rnd;
varying float cell;

void vertex() {
	age = INSTANCE_CUSTOM.y;
	float id = float(INSTANCE_ID) + 1.0;
	rnd = fract(vec2(sin(id * 12.9898) * 43758.5453, sin(id * 78.233) * 12345.678));
	int count = 0;
	for (int i = 0; i < 9; i++) { if (((cell_mask >> i) & 1) == 1) { count++; } }
	int pick = int(floor(fract(rnd.x * 7.31 + rnd.y) * float(max(count, 1))));
	int found = 0;
	cell = 4.0;
	for (int i = 0; i < 9; i++) {
		if (((cell_mask >> i) & 1) == 1) {
			if (found == pick) { cell = float(i); }
			found++;
		}
	}
}

float painted(vec2 uv) {
	vec2 c = vec2(mod(cell, 3.0), floor(cell / 3.0));
	return texture(shape_atlas, (c + clamp(uv, vec2(0.0), vec2(1.0))) / 3.0).r;
}

void fragment() {
	vec2 wuv = UV * 0.8 + rnd + vec2(0.0, age * flow * 0.6);
	vec2 w = vec2(texture(noise_a, wuv).r, texture(noise_a, wuv + vec2(0.43, 0.17)).r) - 0.5;
	vec2 q = UV + w * warp * (0.6 + age);
	float n1 = texture(noise_a, q * scale_a + rnd + vec2(0.0, age * flow)).r;
	float n2 = 1.0 - texture(noise_b, q * scale_b + rnd.yx * 1.7 + vec2(age * flow * 0.35, age * flow)).r;
	float n = n1 * 0.55 + n2 * 0.45;
	float dens;
	if (use_shape) {
		float pl = painted(UV + w * warp * 0.35 * (0.4 + age));
		dens = pl * (shape_mix + (1.0 - shape_mix) * (0.4 + 1.1 * n)) * (0.75 + 0.5 * n);
	} else {
		vec2 p = q - 0.5;
		p.x *= squeeze;
		p.y = p.y / stretch + age * 0.08;
		float r = length(p) * 2.0;
		dens = clamp(1.0 - r, 0.0, 1.0) * (0.4 + 1.05 * n);
	}
	float th = mix(erode_start, erode_end, pow(age, erode_power));
	float a = smoothstep(th, th + edge, dens);
	float heat = clamp((dens - th) * 1.35 + heat_bias * (1.0 - age), 0.0, 1.0);
	heat *= clamp(1.15 - age * cool, 0.0, 1.0);
	vec3 col = texture(ramp, vec2(heat, 0.5)).rgb;
	float sootiness = smoothstep(0.32, 0.0, heat) * smoothstep(0.15, 0.6, age);
	col = mix(col, soot.rgb, sootiness);
	col *= 1.0 + hdr * pow(heat, 4.0);
	COLOR = vec4(col, a * COLOR.a);
}
