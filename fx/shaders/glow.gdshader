shader_type canvas_item;
// Glowing particles (sparks, embers, streaks): additive, HDR, shape drawn in the shader.
render_mode blend_add;

uniform vec4 tint : source_color = vec4(1.0, 0.7, 0.2, 1.0);
uniform vec4 core : source_color = vec4(1.0, 0.95, 0.7, 1.0);
uniform float hdr = 5.0;
uniform int shape = 0;          // 0 round dot, 1 streak along the particle's y axis
uniform float flicker = 0.0;    // 0..1 random brightness flicker (embers)
uniform float cool = 1.0;       // core -> tint with age
uniform float thin = 9.0;       // streak: larger = thinner

varying float age;
varying float seed;

void vertex() {
	age = INSTANCE_CUSTOM.y;
	seed = fract(sin(float(INSTANCE_ID) * 91.7 + 3.1) * 43758.5453);
}

void fragment() {
	vec2 p = UV - 0.5;
	float m;
	if (shape == 1) {
		float across = exp(-pow(p.x * thin, 2.0));
		float along = smoothstep(0.5, 0.0, abs(p.y)) * mix(0.35, 1.0, smoothstep(0.5, -0.5, p.y));
		m = across * along;
	} else {
		float r = length(p) * 2.0;
		m = exp(-r * r * 4.0) + 0.6 * exp(-r * r * 40.0);
	}
	float fl = 1.0 - flicker * 0.6 * (0.5 + 0.5 * sin(age * 47.0 + seed * 60.0));
	vec3 col = mix(core.rgb, tint.rgb, clamp(age * cool, 0.0, 1.0));
	COLOR = vec4(col * (1.0 + hdr * (1.0 - age)) * fl, m * COLOR.a);
}
