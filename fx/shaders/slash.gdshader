shader_type canvas_item;
// Slash crescent for hits: a tapered bright arc bulging along the blow, widening and fading over `progress`.
render_mode blend_add;

uniform vec4 core : source_color = vec4(1.0, 0.95, 0.7, 1.0);
uniform vec4 tint : source_color = vec4(1.0, 0.6, 0.1, 1.0);
uniform float progress = 1.0;   // 0..1 over the slash's life; 1 = gone
uniform float angle = 0.0;      // blow direction in radians
uniform float hdr = 5.0;
uniform float thickness = 0.09;

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float ca = cos(-angle), sa = sin(-angle);
	p = vec2(ca * p.x - sa * p.y, sa * p.x + ca * p.y);
	vec2 c = vec2(-0.75 - progress * 0.25, 0.0);
	float R = 1.0 + progress * 0.25;
	float d = length(p - c) - R;
	float ang = atan(p.y - c.y, p.x - c.x);
	float along = smoothstep(0.85, 0.0, abs(ang));
	float th = thickness * along * (1.0 - progress * 0.5) + 0.002;
	float m = exp(-pow(d / th, 2.0)) * along;
	float hot = exp(-pow(d / (th * 0.35), 2.0));
	float fade = 1.0 - smoothstep(0.2, 1.0, progress);
	vec3 col = mix(tint.rgb, core.rgb, hot) * (1.0 + hdr * hot);
	COLOR = vec4(col, m * fade);
}
