shader_type canvas_item;
// Impact flash: hot core plus star rays. Drive `intensity` and `spread` from the timeline.
render_mode blend_add;

uniform vec4 core : source_color = vec4(1.0, 0.95, 0.7, 1.0);
uniform vec4 tint : source_color = vec4(1.0, 0.6, 0.1, 1.0);
uniform float intensity = 0.0;
uniform float spread = 1.0;     // 0..1 grows the core
uniform float rays = 1.0;       // strength of the long rays
uniform float ray_angle = 0.0;  // radians
uniform float hdr = 6.0;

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
	COLOR = vec4(col * (1.0 + hdr) * intensity * m, 1.0);
}
