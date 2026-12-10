shader_type spatial;
// Rock chunks from a blast (MultiMesh): lit stone that starts glowing hot and cools. Heat per chunk comes from
// the instance's custom data (r).
render_mode cull_back;

uniform vec4 stone : source_color = vec4(0.29, 0.29, 0.29, 1.0);
uniform vec4 hot : source_color = vec4(1.0, 0.35, 0.12, 1.0);
uniform float hot_hdr = 3.0;

varying float heat;
varying vec3 lp;

void vertex() {
	heat = INSTANCE_CUSTOM.r;
	lp = VERTEX;
}

void fragment() {
	// glowing cracks: thin bands of a 3D pattern in the chunk's own space, plus a faint overall warmth
	float c = abs(sin(lp.x * 9.0 + sin(lp.y * 7.0) * 1.7) * sin(lp.z * 8.0 + lp.y * 5.0));
	float crack = smoothstep(0.25, 0.0, c);
	ALBEDO = mix(stone.rgb, stone.rgb * 0.35, heat);
	ROUGHNESS = 0.92;
	EMISSION = hot.rgb * hot_hdr * heat * heat * (crack + 0.05);
}
