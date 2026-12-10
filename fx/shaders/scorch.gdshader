shader_type canvas_item;
// Scorch mark on the ground: dark burnt ellipse with a glowing rim that cools.
render_mode blend_mix;
uniform sampler2D noise_a : repeat_enable, filter_linear_mipmap;
uniform vec4 burn : source_color = vec4(0.05, 0.03, 0.03, 1.0);
uniform vec4 ember : source_color = vec4(1.0, 0.35, 0.1, 1.0);
uniform float heat = 1.0;     // 1 = fresh, 0 = cold
uniform float opacity = 0.0;
uniform float hdr = 3.0;

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float n = texture(noise_a, UV * 1.3).r;
	float r = length(p) + (n - 0.5) * 0.45;
	float a = smoothstep(1.0, 0.55, r) * opacity;
	float rim = smoothstep(0.95, 0.7, r) * smoothstep(0.35, 0.7, r) * smoothstep(0.45, 0.7, n);
	vec3 col = burn.rgb + ember.rgb * (1.0 + hdr) * heat * rim;
	COLOR = vec4(col, a);
}
