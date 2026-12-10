shader_type spatial;
// Glowing particles (sparks, embers, streaks): additive, HDR, shape drawn in the shader. 3D twin of glow.gdshader.
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
#include "bs3d.gdshaderinc"

uniform vec4 tint : source_color = vec4(1.0, 0.7, 0.2, 1.0);
uniform vec4 core : source_color = vec4(1.0, 0.95, 0.7, 1.0);
uniform float hdr = 5.0;
uniform int shape = 0;          // 0 round dot, 1 streak along the particle's velocity
uniform float flicker = 0.0;
uniform float cool = 1.0;
uniform float thin = 9.0;
uniform float stretch = 1.0;    // streak: extra length along the velocity (3D streaks are seen foreshortened)

varying float age;
varying float seed;

void vertex() {
	age = INSTANCE_CUSTOM.y;
	seed = fract(sin(float(INSTANCE_ID) * 91.7 + 3.1) * 43758.5453);
	mat4 w = bs_facing(MODEL_MATRIX, INV_VIEW_MATRIX, INSTANCE_CUSTOM.x, shape == 1 ? 1 : 0);
	if (shape == 1) { w[1] *= stretch; }
	MODELVIEW_MATRIX = VIEW_MATRIX * w;
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
}

void fragment() {
	vec2 p = UV - 0.5;
	float m;
	if (shape == 1) {
		p.y = -p.y;  // the quad's +Y (top of the texture) leads, as in 2D
		float across = exp(-pow(p.x * thin, 2.0));
		float along = smoothstep(0.5, 0.0, abs(p.y)) * mix(0.35, 1.0, smoothstep(0.5, -0.5, p.y));
		m = across * along;
	} else {
		float r = length(p) * 2.0;
		m = exp(-r * r * 4.0) + 0.6 * exp(-r * r * 40.0);
	}
	float fl = 1.0 - flicker * 0.6 * (0.5 + 0.5 * sin(age * 47.0 + seed * 60.0));
	vec3 col = mix(core.rgb, tint.rgb, clamp(age * cool, 0.0, 1.0));
	ALBEDO = col * (1.0 + hdr * (1.0 - age)) * fl;
	ALPHA = m * COLOR.a;
}
