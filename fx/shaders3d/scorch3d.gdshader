shader_type spatial;
// Scorch mark projected onto whatever lies inside the node's box (floor, slopes, steps): dark burnt patch with a
// glowing rim that cools. Draw it on a unit BoxMesh; scale the node (x, z = size on the ground, y = how far above
// and below the floor it may land). 3D twin of scorch.gdshader.
render_mode unshaded, blend_mix, cull_front, depth_test_disabled, depth_draw_never, shadows_disabled;

uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
uniform sampler2D noise_a : repeat_enable, filter_linear_mipmap;
uniform vec4 burn : source_color = vec4(0.05, 0.03, 0.03, 1.0);
uniform vec4 ember : source_color = vec4(1.0, 0.35, 0.1, 1.0);
uniform float heat = 1.0;
uniform float opacity = 0.0;
uniform float hdr = 3.0;

void fragment() {
	float d = texture(depth_tex, SCREEN_UV).r;
	vec4 v = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, d, 1.0);
	v.xyz /= v.w;
	vec3 world = (INV_VIEW_MATRIX * vec4(v.xyz, 1.0)).xyz;
	vec3 local = (inverse(MODEL_MATRIX) * vec4(world, 1.0)).xyz;
	if (any(greaterThan(abs(local), vec3(0.5)))) {
		discard;
	}
	vec2 uv = local.xz + 0.5;
	vec2 p = (uv - 0.5) * 2.0;
	float n = texture(noise_a, uv * 1.3).r;
	float r = length(p) + (n - 0.5) * 0.45;
	float a = smoothstep(1.0, 0.55, r) * opacity * smoothstep(0.5, 0.3, abs(local.y));
	float rim = smoothstep(0.95, 0.7, r) * smoothstep(0.35, 0.7, r) * smoothstep(0.45, 0.7, n);
	ALBEDO = burn.rgb + ember.rgb * (1.0 + hdr) * heat * rim;
	ALPHA = a;
}
