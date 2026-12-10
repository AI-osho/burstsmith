shader_type spatial;
// Painted light shapes (star flare, burst, crescent, ring, speed lines, orb); 3D twin of mask_fx.gdshader.
// `facing` on: the quad faces the camera, turned by `spin`. Off: it lies in the node's XY plane (slash trails).
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
#include "bs3d.gdshaderinc"

uniform sampler2D mask : filter_linear_mipmap, repeat_disable;
uniform vec4 core : source_color = vec4(1.0, 0.95, 0.7, 1.0);
uniform vec4 tint : source_color = vec4(1.0, 0.6, 0.1, 1.0);
uniform float intensity = 0.0;
uniform float hdr = 3.0;
uniform float erode = 0.0;
uniform float core_power = 2.0;
uniform bool facing = true;
uniform float spin = 0.0;
uniform bool flip_v = false;

void vertex() {
	if (facing) {
		MODELVIEW_MATRIX = VIEW_MATRIX * bs_facing(MODEL_MATRIX, INV_VIEW_MATRIX, spin, 0);
		MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
	}
}

void fragment() {
	vec2 uv = UV;
	if (flip_v) { uv.y = 1.0 - uv.y; }
	float m = texture(mask, uv).r;
	float e = smoothstep(erode, erode + 0.15, m);
	float hot = pow(m, core_power);
	ALBEDO = mix(tint.rgb, core.rgb, hot) * (1.0 + hdr * hot);
	ALPHA = clamp(m * e * intensity, 0.0, 1.0);
}
