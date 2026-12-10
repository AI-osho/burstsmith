shader_type spatial;
// Impact flash (hot core plus star rays) on a camera-facing quad; 3D twin of flash.gdshader.
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
#include "bs3d.gdshaderinc"

uniform vec4 core : source_color = vec4(1.0, 0.95, 0.7, 1.0);
uniform vec4 tint : source_color = vec4(1.0, 0.6, 0.1, 1.0);
uniform float intensity = 0.0;
uniform float spread = 1.0;
uniform float rays = 1.0;
uniform float ray_angle = 0.0;
uniform float hdr = 6.0;

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * bs_facing(MODEL_MATRIX, INV_VIEW_MATRIX, 0.0, 0);
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float ca = cos(ray_angle), sa = sin(ray_angle);
	vec2 q = vec2(ca * p.x + sa * p.y, -sa * p.x + ca * p.y);
	float r = length(p);
	float s = max(spread, 0.05);
	float glow = exp(-pow(r / (0.3 * s), 2.0)) + 0.12 * exp(-r / (0.22 * s));
	float ray_a = exp(-abs(q.y) * 60.0) * exp(-abs(q.x) * 2.2);
	float ray_b = exp(-abs(q.x) * 60.0) * exp(-abs(q.y) * 4.5) * 0.6;
	float m = (glow + rays * (ray_a + ray_b)) * (1.0 - smoothstep(0.75, 1.0, r));
	vec3 col = mix(tint.rgb, core.rgb, clamp(glow, 0.0, 1.0));
	ALBEDO = col * (1.0 + hdr) * intensity * m;
	ALPHA = 1.0;
}
