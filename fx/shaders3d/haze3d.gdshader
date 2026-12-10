shader_type spatial;
// Heat haze: rising, noise-driven wobble of what is behind, strongest at the bottom centre; camera-facing.
// 3D twin of heat_haze.gdshader; the push is a fraction of the quad's size on screen.
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
#include "bs3d.gdshaderinc"

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap, repeat_disable;
uniform sampler2D noise_a : repeat_enable, filter_linear_mipmap;
uniform float intensity = 0.0;
uniform float strength = 0.02;   // max push, as a fraction of the quad's width
uniform float rise = 0.9;
uniform float t = 0.0;

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * bs_facing(MODEL_MATRIX, INV_VIEW_MATRIX, 0.0, 0);
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
}

void fragment() {
	vec2 p = UV - 0.5;
	float mask = smoothstep(0.5, 0.15, abs(p.x)) * smoothstep(-0.5, 0.3, p.y) * smoothstep(0.5, 0.42, p.y);
	vec2 nuv = UV * vec2(1.6, 1.0) + vec2(0.0, t * rise);
	vec2 n = vec2(texture(noise_a, nuv).r, texture(noise_a, nuv + vec2(0.37, 0.11)).r) - 0.5;
	float quad_w = 1.0 / max(abs(dFdx(UV.x)) + abs(dFdy(UV.x)), 1e-6);   // quad width in pixels
	vec2 off = n * strength * quad_w * intensity * mask * 2.0 / VIEWPORT_SIZE;
	ALBEDO = textureLod(screen_tex, SCREEN_UV + off, 0.0).rgb;
	ALPHA = mask * intensity > 0.001 ? 1.0 : 0.0;
}
