// BurstSmith 3D: helpers shared by the effect shaders (camera-facing quads and soft edges against the scene).

// World matrix of a quad that faces the camera.
//   mode 0: faces the camera, turned by `angle` (radians) in the view plane.
//   mode 1: keeps the quad's Y axis (a particle's velocity when the process material aligns Y) and turns around it
//           towards the camera: streaks.
mat4 bs_facing(mat4 model, mat4 inv_view, float angle, int mode) {
	vec3 sc = vec3(length(model[0].xyz), length(model[1].xyz), length(model[2].xyz));
	vec3 pos = model[3].xyz;
	if (mode == 1) {
		vec3 up = model[1].xyz / max(sc.y, 1e-6);
		vec3 to_cam = normalize(inv_view[3].xyz - pos);
		vec3 side = cross(up, to_cam);
		float l = length(side);
		side = l > 1e-4 ? side / l : normalize(inv_view[0].xyz);
		vec3 fwd = cross(side, up);
		return mat4(vec4(side * sc.x, 0.0), vec4(up * sc.y, 0.0), vec4(fwd * sc.z, 0.0), vec4(pos, 1.0));
	}
	vec3 r = normalize(inv_view[0].xyz);
	vec3 u = normalize(inv_view[1].xyz);
	vec3 f = normalize(inv_view[2].xyz);
	float c = cos(angle);
	float s = sin(angle);
	return mat4(vec4((r * c + u * s) * sc.x, 0.0), vec4((u * c - r * s) * sc.y, 0.0), vec4(f * sc.z, 0.0),
		vec4(pos, 1.0));
}

// 0..1: how far this fragment is in front of the opaque scene, over `dist` metres. Fades quads where they cut
// into the floor or a wall instead of showing a hard line.
float bs_soft(sampler2D depth_tex, vec2 screen_uv, vec3 vertex_view, mat4 inv_proj, float dist) {
	float d = texture(depth_tex, screen_uv).r;
	vec4 v = inv_proj * vec4(screen_uv * 2.0 - 1.0, d, 1.0);
	float scene_z = -v.z / v.w;
	return clamp((scene_z + vertex_view.z) / max(dist, 1e-4), 0.0, 1.0);
}
