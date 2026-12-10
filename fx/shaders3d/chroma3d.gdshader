shader_type spatial;
// Chromatic split for heavy impacts, on a camera-facing quad; 3D twin of chroma.gdshader.
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
#include "bs3d.gdshaderinc"

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap, repeat_disable;
uniform float strength = 0.0;   // red/blue separation, as a fraction of the quad's width
uniform float radius = 1.0;

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * bs_facing(MODEL_MATRIX, INV_VIEW_MATRIX, 0.0, 0);
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);
	float mask = (1.0 - smoothstep(radius * 0.4, radius, r)) * smoothstep(0.0, 0.25, r);
	vec2 dir = r > 0.0001 ? p / r : vec2(0.0);
	float quad_w = 1.0 / max(abs(dFdx(UV.x)) + abs(dFdy(UV.x)), 1e-6);
	vec2 px = strength * quad_w * mask / VIEWPORT_SIZE;
	vec3 c;
	c.r = textureLod(screen_tex, SCREEN_UV + dir * px, 0.0).r;
	c.g = textureLod(screen_tex, SCREEN_UV, 0.0).g;
	c.b = textureLod(screen_tex, SCREEN_UV - dir * px, 0.0).b;
	ALBEDO = c;
	ALPHA = step(0.001, mask * strength);
}
