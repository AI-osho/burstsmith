shader_type canvas_item;
// Chromatic split for heavy impacts: shifts red and blue apart radially from the centre, fading at the rect's edge.
render_mode blend_mix;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap, repeat_disable;
uniform float strength = 0.0;   // px of red/blue separation at full intensity
uniform float radius = 1.0;     // 0..1 of the rect where the split is strongest

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);
	float mask = (1.0 - smoothstep(radius * 0.4, radius, r)) * smoothstep(0.0, 0.25, r);
	vec2 dir = r > 0.0001 ? p / r : vec2(0.0);
	vec2 px = SCREEN_PIXEL_SIZE * strength * mask;
	vec3 c;
	c.r = texture(screen_tex, SCREEN_UV + dir * px).r;
	c.g = texture(screen_tex, SCREEN_UV).g;
	c.b = texture(screen_tex, SCREEN_UV - dir * px).b;
	COLOR = vec4(c, step(0.001, mask * strength));
}
