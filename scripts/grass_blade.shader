shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap, specular_disabled;
// Meadow grass (MultiMesh, one instance per blade; instance colour = its own green).
// Wind: a steady lean, gusts that roll across the whole field in long waves (the bent blades
// catch the light, so you see each gust travel), and a quick flutter. Near the edge of the grass
// around you the blades shrink into the ground, so the end of it never shows.

uniform vec4 root_col : hint_color = vec4(0.09, 0.21, 0.04, 1.0);
uniform vec4 tip_col : hint_color = vec4(0.46, 0.7, 0.19, 1.0);
uniform vec2 wind_dir = vec2(0.83, 0.55);
uniform float wind = 1.0;
uniform vec2 fade = vec2(22.0, 30.0);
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

varying float hgt;
varying float gust;
varying vec3 tint;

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

void vertex() {
	hgt = UV.y;
	tint = COLOR.rgb;
	vec3 w = (WORLD_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	vec3 cam = CAMERA_MATRIX[3].xyz;
	float f = 1.0 - smoothstep(fade.x, fade.y, length(w.xz - cam.xz));
	float along = dot(w.xz, wind_dir);
	gust = 0.5 + 0.5 * sin(along * 0.085 - TIME * 1.6 + sin(w.x * 0.04 + w.z * 0.03 + TIME * 0.25) * 1.8);
	gust = gust * gust;
	float sway = sin(TIME * 1.15 + w.x * 0.21 + w.z * 0.13 + COLOR.a * 6.28) * 0.2
		+ sin(TIME * 4.6 + w.x * 1.7 - w.z * 1.3 + COLOR.a * 12.0) * 0.07 * (0.4 + gust);
	float bend = (0.16 + gust * 0.6 + sway) * wind * hgt * hgt;
	vec3 off = vec3(wind_dir.x, 0.0, wind_dir.y) * bend * 0.36;
	// into the blade's own space (its basis is a rotation and a scale per axis)
	vec3 c0 = WORLD_MATRIX[0].xyz;
	vec3 c1 = WORLD_MATRIX[1].xyz;
	vec3 c2 = WORLD_MATRIX[2].xyz;
	VERTEX += vec3(dot(off, c0) / dot(c0, c0), dot(off, c1) / dot(c1, c1), dot(off, c2) / dot(c2, c2));
	VERTEX.y -= bend * bend * 0.09;
	VERTEX *= f;
	NORMAL = normalize(mix(NORMAL, vec3(0.0, 1.0, 0.0), 0.62));
}

void fragment() {
	vec3 c = mix(root_col.rgb, tip_col.rgb, smoothstep(0.0, 1.0, hgt)) * tint;
	c *= 0.5 + 0.5 * smoothstep(0.0, 0.4, hgt);       // the roots stand in each other's shade
	c += vec3(0.07, 0.08, 0.025) * gust * hgt;          // bent over, they catch the light
	ALBEDO = c;
	ROUGHNESS = 0.8;
	if (dark > 0.0) {
		EMISSION = c * torch_light(VERTEX, NORMAL, CAMERA_MATRIX) * 1.15;
	}
}
