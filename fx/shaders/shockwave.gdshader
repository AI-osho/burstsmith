shader_type canvas_item;
// Shockwave: a ring that bends what is behind it and leaves a faint hot rim.
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float progress = 0.0;    // 0..1 over the wave's life
uniform float strength = 24.0;   // max push in pixels
uniform float width = 0.12;      // ring width (fraction of the rect radius)
uniform float rim = 0.6;         // HDR rim brightness
uniform vec4 rim_tint : source_color = vec4(1.0, 0.75, 0.4, 1.0);
uniform float squash = 1.0;      // < 1 flattens the ring vertically (ground waves)

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	p.y /= squash;
	float r = length(p);
	float R = 1.0 - pow(1.0 - progress, 2.2);
	float band = 1.0 - smoothstep(0.0, width, abs(r - R));
	float fade = 1.0 - progress;
	vec2 dir = r > 0.0001 ? p / r : vec2(0.0);
	vec2 off = dir * band * strength * fade * SCREEN_PIXEL_SIZE;
	vec3 col = texture(screen_tex, SCREEN_UV - off).rgb;
	float hot = band * band * fade * fade;
	col += rim_tint.rgb * rim * hot;
	COLOR = vec4(col, band > 0.001 ? 1.0 : 0.0);
}
