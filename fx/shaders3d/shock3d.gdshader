shader_type spatial;
// Shockwave: a ring that bends what is behind it and leaves a faint hot rim; 3D twin of shockwave.gdshader.
// `facing` on: a camera-facing ring (blasts in the air). Off: it lies in the node's XY plane (rotate it flat for a
// ground wave). The push is a fraction of the quad's size on screen, so it scales with distance.
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
#include "bs3d.gdshaderinc"

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap, repeat_disable;
uniform float progress = 0.0;
uniform float strength = 0.05;   // max push, as a fraction of the ring's size
uniform float width = 0.12;
uniform float rim = 0.6;
uniform vec4 rim_tint : source_color = vec4(1.0, 0.75, 0.4, 1.0);
uniform bool facing = true;

void vertex() {
	if (facing) {
		MODELVIEW_MATRIX = VIEW_MATRIX * bs_facing(MODEL_MATRIX, INV_VIEW_MATRIX, 0.0, 0);
		MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
	}
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);
	float R = 1.0 - pow(1.0 - progress, 2.2);
	float band = 1.0 - smoothstep(0.0, width, abs(r - R));
	float fade = 1.0 - progress;
	// direction on screen: follow the ring's own UV gradient so a ground ring pushes outwards in perspective
	vec2 dsx = dFdx(SCREEN_UV);
	vec2 dsy = dFdy(SCREEN_UV);
	vec2 dux = dFdx(UV);
	vec2 duy = dFdy(UV);
	float det = dux.x * duy.y - dux.y * duy.x;
	vec2 dir_uv = r > 0.0001 ? p / r : vec2(0.0);
	vec2 dir = vec2(0.0);
	if (abs(det) > 1e-12) {
		// screen offset per unit of UV: J = dScreen/dUV = dScreen/dPix * inverse(dUV/dPix)
		mat2 du = mat2(dux, duy);
		mat2 ds = mat2(dsx, dsy);
		dir = ds * inverse(du) * dir_uv;
	}
	vec2 off = dir * band * strength * fade;
	vec3 col = textureLod(screen_tex, SCREEN_UV - off, 0.0).rgb;
	float hot = band * band * fade * fade;
	col += rim_tint.rgb * rim * hot;
	ALBEDO = col;
	ALPHA = band > 0.001 ? 1.0 : 0.0;
}
