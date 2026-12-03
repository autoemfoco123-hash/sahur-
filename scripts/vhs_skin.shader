shader_type spatial;
// The vhs suit: you are on worn tape. Scanlines, the colour split at the edges (red one side, cyan
// the other), a bright band rolling up now and then, and bands of you that slip sideways. GLES2.

uniform vec4 base : hint_color = vec4(0.36, 0.38, 0.46, 1.0);

float h1(float x) { return fract(sin(x * 12.9898) * 43758.5453); }

void vertex() {
	float t = floor(TIME * 12.0);
	float band = floor(VERTEX.y * 18.0 + t * 1.7);
	float on = step(0.88, h1(band + t * 3.1)) * step(0.55, h1(t));
	VERTEX.x += (h1(band * 1.3 + t) - 0.5) * 0.06 * on;
}

void fragment() {
	float sl = 0.74 + 0.26 * step(0.5, fract(FRAGCOORD.y * 0.34));
	float roll = smoothstep(0.9, 1.0, fract(FRAGCOORD.y * 0.0035 - TIME * 0.22));
	ALBEDO = base.rgb * sl;
	ROUGHNESS = 0.75;
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.2);
	vec3 chroma = NORMAL.x > 0.0 ? vec3(1.0, 0.12, 0.22) : vec3(0.1, 0.85, 1.0);
	EMISSION = chroma * rim * 1.2 + vec3(0.85, 0.9, 1.0) * roll * 0.35 + base.rgb * 0.08;
}
