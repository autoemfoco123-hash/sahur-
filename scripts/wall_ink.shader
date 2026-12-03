shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_back;
// Handwriting on a wall, lit exactly like the wall under it (world_lit.shader, wall branch):
// the baked lamps, the bounce, the dark corners, dead lamps and blackouts all reach the ink.
// text_tex: the line, rendered once in white on transparent (alpha is the ink).

uniform sampler2D text_tex;
uniform vec4 ink : hint_color = vec4(0.15, 0.14, 0.11, 0.95);
uniform sampler2D lm_direct;
uniform sampler2D lm_soft;
uniform vec4 lm_rect;                     // origin x, origin z, 1/span, 1/span
uniform float lm_gain = 2.0;
uniform float exposure = 1.0;
uniform float photo_gain = 1.0;           // the field camera's auto exposure (the shutter frame only)
uniform vec3 light_tint = vec3(1.0, 0.95, 0.76);
uniform float ambient = 0.05;
uniform float wall_h = 2.75;
uniform vec4 off0;
uniform vec4 off1;
uniform vec4 off2;
uniform vec4 off3;
uniform float blackout = 0.0;
uniform float dark = 0.0;                 // the lamps are long dead: only the goggles' torch lights it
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

varying vec3 wpos;
varying vec3 wnrm;

void vertex() {
	wpos = (WORLD_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((WORLD_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

float lamp(vec4 o, vec2 p) {
	vec2 d = p - o.xy;
	float h2 = 7.5625;
	return o.z * pow(h2 / (dot(d, d) + h2), 1.5);
}

// the goggles' IR torch: a hard-ish circle where you look, a little spill right around you
float torch_e(vec4 tp, vec4 td, vec3 p, vec3 n) {
	if (tp.w <= 0.0) {
		return 0.0;
	}
	vec3 L = p - tp.xyz;
	float d = max(length(L), 0.001);
	vec3 ld = L / d;
	float c = dot(ld, td.xyz);
	// a hot middle that falls off to a soft rim, like a real lamp behind a lens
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

void fragment() {
	float a = texture(text_tex, UV).a * ink.a;
	float y = wpos.y;
	vec2 lp = wpos.xz + wnrm.xz * 0.14;
	vec2 luv = (lp - lm_rect.xy) * lm_rect.zw;
	float dir = texture(lm_direct, luv).r * lm_gain;
	vec3 sft = texture(lm_soft, luv).rgb;
	float bounce = sft.r * lm_gain;
	float occ = sft.g;
	float dead = lamp(off0, lp) + lamp(off1, lp) + lamp(off2, lp) + lamp(off3, lp);
	dir = max(0.0, dir - dead * 1.05);
	bounce = max(0.0, bounce - dead * 0.25);
	float t = clamp(dir * 0.85, 0.0, 1.0);
	float sc = smoothstep(-0.3, 2.1, y) * (1.0 - 0.6 * smoothstep(2.3, wall_h, y));
	float prof = mix(0.78 + 0.22 * y / wall_h, 0.22 + 1.3 * sc, t * t);
	float E = dir * prof + bounce * 0.5;
	E *= mix(0.72, 1.0, smoothstep(0.0, 0.3, wall_h - y));
	E *= 1.0 - 0.45 * smoothstep(0.52, 0.85, occ);
	E = (E + ambient) * (1.0 - blackout * 0.94) * (1.0 - dark * 0.78);
	vec3 tl = vec3(0.0);
	if (dark > 0.0) {
		tl = torch_sum(wpos, wnrm) * dark;
	}
	ALBEDO = ink.rgb * (vec3(E) + tl) * light_tint * exposure * photo_gain;
	ALPHA = a;
}
