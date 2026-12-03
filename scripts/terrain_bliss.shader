shader_type spatial;
render_mode diffuse_lambert_wrap, specular_disabled;
// The field's ground (sector 2): the grass texture at two scales so it never shows a tile,
// big soft patches (greener, darker, sun-bleached), and far away a single even green that the
// haze takes over. Mapped in the mesh's own space, so it stays on its half when the field tears.

uniform sampler2D grass_tex : hint_albedo;
uniform sampler2D noise_tex;
uniform vec4 far_col : hint_color = vec4(0.2, 0.37, 0.1, 1.0);
uniform float dark = 0.0;                 // the field at night: only the goggles' torches light it
uniform vec4 torch0;                      // a goggle torch: eye x, y, z, strength
uniform vec4 torch0d;                     // its direction xyz, cos of the half angle
uniform vec4 torch1;                      // a teammate's torch
uniform vec4 torch1d;
uniform vec3 torch0c = vec3(1.0);         // your torch's colour (a lens from the shop)
//<x  (safe graphics drops what is between these marks: see Mats.lit)
uniform sampler2D gobo0 : hint_white;     // a pattern cut in your lens (keyhole, 67)
//x>
uniform float gobo0_on = 0.0;
uniform vec4 flare = vec4(0.0);           // a flare on the floor: x, y, z, strength

// the goggles' IR torch (as in world_lit.shader): a hard-ish circle where you look
float torch_e(vec4 tp, vec4 td, vec3 p, vec3 n) {
	if (tp.w <= 0.0) {
		return 0.0;
	}
	vec3 L = p - tp.xyz;
	float d = max(length(L), 0.001);
	vec3 ld = L / d;
	float c = dot(ld, td.xyz);
	float x = clamp((c - td.w) / (1.0 - td.w), 0.0, 1.0);
	float cone = smoothstep(0.0, 0.22, x) * (0.45 + 0.55 * x * x);
	float rim = smoothstep(td.w - 0.05, td.w, c) * 0.06;
	float near = 0.1 * (1.0 - smoothstep(0.6, 3.2, d));
	float fall = 1.0 / (1.0 + d * d * 0.085);
	float lam = max(dot(n, -ld), 0.0);
	return tp.w * ((cone + rim) * fall + near) * (0.25 + 0.75 * lam);
}

//<x
// a pattern cut in your torch's lens: brighter inside it, dimmer round it
float gobo_k(vec3 p) {
	float k = 1.0;
	if (gobo0_on > 0.0) {
		vec3 ld = normalize(p - torch0.xyz);
		vec3 r = normalize(cross(torch0d.xyz, vec3(0.0, 1.0, 0.0)) + vec3(0.0001, 0.0, 0.0));
		vec3 u = cross(r, torch0d.xyz);
		float s = sqrt(max(1.0 - torch0d.w * torch0d.w, 0.0001));
		vec2 uv = vec2(dot(ld, r), dot(ld, u)) / s;
		float g = texture(gobo0, clamp(vec2(uv.x, -uv.y) * 0.5 + 0.5, 0.0, 1.0)).r;
		k = mix(1.0, 0.35 + g, gobo0_on);
	}
	return k;
}

// a red flare lying on the floor
float flare_e(vec3 p, vec3 n) {
	if (flare.w <= 0.0) {
		return 0.0;
	}
	vec3 L = flare.xyz - p;
	float d = max(length(L), 0.001);
	float lam = max(dot(n, L / d), 0.0);
	return flare.w * (0.25 + 0.75 * lam) / (1.0 + d * d * 0.14);
}
//x>

// every torch (yours in its colour, a teammate's) and the flare, with a soft knee: a wall right
// in front of you is bright, never a white disc
vec3 torch_sum(vec3 p, vec3 n) {
	float t0 = torch_e(torch0, torch0d, p, n);
	float t1 = torch_e(torch1, torch1d, p, n);
	float fe = 0.0;
//<x
	t0 *= gobo_k(p);
	fe = flare_e(p, n);
//x>
	float te = (t0 + t1 + fe) * 1.35;
	return (t0 * torch0c + vec3(t1) + fe * vec3(1.0, 0.22, 0.12)) * 1.35 * 1.25 / (1.0 + te * 0.9);
}

vec3 torch_light(vec3 view_pos, vec3 view_nrm, mat4 cam) {
	vec3 wp = (cam * vec4(view_pos, 1.0)).xyz;
	vec3 wn = normalize((cam * vec4(view_nrm, 0.0)).xyz);
	return vec3(0.92, 1.0, 0.94) * torch_sum(wp, wn) * dark;
}

void fragment() {
	vec2 p = UV / 0.22;                                // metres
	vec3 a = texture(grass_tex, p * 0.31).rgb;
	vec3 b = texture(grass_tex, p * 0.077 + vec2(0.37, 0.11)).rgb;
	float m = texture(noise_tex, p * 0.011).r;
	float m2 = texture(noise_tex, p * 0.047 + vec2(0.3, 0.7)).r;
	vec3 c = mix(a, b, 0.42);
	c *= 0.8 + 0.38 * m;
	c = mix(c, c * vec3(1.12, 1.06, 0.72), smoothstep(0.58, 0.82, m2) * 0.55);
	c = mix(c, c * vec3(0.78, 0.92, 0.8), smoothstep(0.62, 0.85, 1.0 - m2) * 0.4);
	float d = length(VERTEX);
	vec3 far = far_col.rgb * (0.78 + 0.4 * m) * mix(vec3(1.0), vec3(1.1, 1.04, 0.8), smoothstep(0.55, 0.8, m2) * 0.5);
	c = mix(c * 0.88, far, smoothstep(25.0, 150.0, d));
	ALBEDO = c * COLOR.rgb;
	ROUGHNESS = 0.95;
	if (dark > 0.0) {
		EMISSION = ALBEDO * torch_light(VERTEX, NORMAL, CAMERA_MATRIX);
	}
}
