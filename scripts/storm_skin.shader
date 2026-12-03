shader_type spatial;
// The storm suit: jupiter's bands, cream and rust, with lightning running through them now and
// then. `flash`: the sky's own lightning (sector 4) lights the whole suit up. GLES2.

uniform sampler2D bands : hint_albedo;
uniform float flash = 0.0;

varying vec3 lp;

float h1(float x) { return fract(sin(x * 12.9898) * 43758.5453); }

void vertex() {
	lp = VERTEX;
}

void fragment() {
	vec2 uv = vec2(lp.x * 2.3 + lp.z * 1.7 + TIME * 0.012, lp.y * 2.1);
	vec3 c = texture(bands, uv).rgb;
	ALBEDO = c;
	ROUGHNESS = 0.6;
	float t = floor(TIME * 9.0);
	float glint = step(0.92, h1(t)) * (0.6 + 0.4 * h1(t + 3.1));
	float vein = 1.0 - smoothstep(0.0, 0.045, abs(fract(lp.y * 6.0 + sin(lp.x * 23.0 + lp.z * 17.0 + t) * 0.4) - 0.5));
	EMISSION = vec3(0.72, 0.82, 1.0) * (vein * glint * 1.8 + flash * 1.4) + c * 0.06;
}
