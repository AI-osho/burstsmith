shader_type canvas_item;
// Heat haze: rising, noise-driven wobble of what is behind, strongest at the bottom centre.
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform sampler2D noise_a : repeat_enable, filter_linear_mipmap;
uniform float intensity = 0.0;   // 0..1 from the timeline
uniform float strength = 6.0;    // max push in pixels
uniform float rise = 0.9;        // scroll speed
uniform float t = 0.0;           // effect time, set by the runtime (keeps frames reproducible)

void fragment() {
	vec2 p = UV - 0.5;
	float mask = smoothstep(0.5, 0.15, abs(p.x)) * smoothstep(-0.5, 0.3, p.y) * smoothstep(0.5, 0.42, p.y);
	vec2 nuv = UV * vec2(1.6, 1.0) + vec2(0.0, t * rise);
	vec2 n = vec2(texture(noise_a, nuv).r, texture(noise_a, nuv + vec2(0.37, 0.11)).r) - 0.5;
	vec2 off = n * strength * intensity * mask * SCREEN_PIXEL_SIZE * 2.0;
	COLOR = vec4(texture(screen_tex, SCREEN_UV + off).rgb, mask * intensity > 0.001 ? 1.0 : 0.0);
}
