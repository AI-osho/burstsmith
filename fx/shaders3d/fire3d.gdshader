shader_type spatial;
// Fire for particles; 3D twin of fire.gdshader (painted flame atlas or procedural blob, eroded by noise with age,
// coloured by heat from the palette ramp, cooling into soot). Faces the camera; soft where it meets the scene.
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
#include "bs3d.gdshaderinc"

uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
uniform sampler2D noise_a : repeat_enable, filter_linear_mipmap;
uniform sampler2D noise_b : repeat_enable, filter_linear_mipmap;
uniform sampler2D ramp : source_color, filter_linear, repeat_disable;
uniform sampler2D shape_atlas : filter_linear_mipmap, repeat_disable;
uniform bool use_shape = false;
uniform int cell_mask = 511;
uniform vec4 soot : source_color = vec4(0.12, 0.1, 0.1, 1.0);
uniform float hdr = 4.0;
uniform float erode_start = 0.05;
uniform float erode_end = 1.0;
uniform float erode_power = 1.0;
uniform float edge = 0.1;
uniform float flow = 0.6;
uniform float warp = 0.32;
uniform float scale_a = 0.55;
uniform float scale_b = 0.9;
uniform float cool = 1.1;
uniform float heat_bias = 0.25;
uniform float stretch = 1.15;
uniform float squeeze = 1.0;
uniform float shape_mix = 0.65;
uniform bool align_velocity = false;
uniform float soft_dist = 0.3;   // metres over which the quad fades where it cuts into the scene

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
	MODELVIEW_MATRIX = VIEW_MATRIX * bs_facing(MODEL_MATRIX, INV_VIEW_MATRIX, INSTANCE_CUSTOM.x, align_velocity ? 1 : 0);
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
}

float painted(vec2 uv) {
	vec2 c = vec2(mod(cell, 3.0), floor(cell / 3.0));
	return texture(shape_atlas, (c + clamp(uv, vec2(0.0), vec2(1.0))) / 3.0).r;
}

void fragment() {
	vec2 uv = UV;
	if (align_velocity) { uv.y = 1.0 - uv.y; }
	vec2 wuv = uv * 0.8 + rnd + vec2(0.0, age * flow * 0.6);
	vec2 w = vec2(texture(noise_a, wuv).r, texture(noise_a, wuv + vec2(0.43, 0.17)).r) - 0.5;
	vec2 q = uv + w * warp * (0.6 + age);
	float n1 = texture(noise_a, q * scale_a + rnd + vec2(0.0, age * flow)).r;
	float n2 = 1.0 - texture(noise_b, q * scale_b + rnd.yx * 1.7 + vec2(age * flow * 0.35, age * flow)).r;
	float n = n1 * 0.55 + n2 * 0.45;
	float dens;
	if (use_shape) {
		float pl = painted(uv + w * warp * 0.35 * (0.4 + age));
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
	ALBEDO = col;
	ALPHA = a * COLOR.a * bs_soft(depth_tex, SCREEN_UV, VERTEX, INV_PROJECTION_MATRIX, soft_dist);
}
