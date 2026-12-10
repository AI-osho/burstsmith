shader_type canvas_item;
// Painted light shapes (star flare, impact burst, crescent, ring, speed lines, orb): additive HDR, coloured from
// core (bright parts of the mask) to tint (dim parts). Animate `intensity`, `erode`, scale and rotation from tracks.
render_mode blend_add;

uniform vec4 core : source_color = vec4(1.0, 0.95, 0.7, 1.0);
uniform vec4 tint : source_color = vec4(1.0, 0.6, 0.1, 1.0);
uniform float intensity = 0.0;  // 0 = invisible
uniform float hdr = 3.0;        // extra brightness where the mask is brightest
uniform float erode = 0.0;      // 0..1: eats the shape from its dim parts inwards (for dissolving)
uniform float core_power = 2.0; // higher = smaller white core

void fragment() {
	float m = texture(TEXTURE, UV).r;
	float e = smoothstep(erode, erode + 0.15, m);
	float hot = pow(m, core_power);
	vec3 col = mix(tint.rgb, core.rgb, hot) * (1.0 + hdr * hot);
	COLOR = vec4(col, m * e * intensity * COLOR.a);
}
