shader_type spatial;
render_mode unshaded;
// Sector 3.5's hall (level_35.gd): the floor slabs, the walls and the pillars, lit right here
// in the shader instead of by real lights, so it looks the same on every machine and every
// quality (a real light is one more pass over the whole floor, and potato would light a 6 m
// slab only at its corners). The light:
//   the hanging lamps   a ring of lamp_n spots pointing straight down, each with its energy
//                       (they flicker in the last phase)
//   the boss            its red glow, where its head is
//   the anchors         a white pool round each one that is switched on
//   ambient             a little light everywhere
// mode 0: a floor slab (its own uv, from the mesh) · 1: wall / pillar (world triplanar)

uniform int mode = 0;
uniform sampler2D albedo_tex : hint_albedo;
uniform float tex_scale = 6.0;            // metres per texture tile (mode 1)
uniform vec3 tint = vec3(1.0);
uniform vec3 center;
uniform float ring_r = 24.5;
uniform float lamp_y = 20.7;
uniform int lamp_n = 8;
uniform vec4 lamp_e0 = vec4(1.0);         // energies of lamps 0..3
uniform vec4 lamp_e1 = vec4(1.0);         // and 4..7
uniform float lamp_power = 1.0;
uniform float cone_cos = 0.866;           // the lamps' cone (half angle 30 degrees)
uniform vec4 glow = vec4(0.0);            // the boss's red light: xyz, energy
uniform vec4 anc0 = vec4(0.0);            // anchors: xyz, on (0..1)
uniform vec4 anc1 = vec4(0.0);
uniform vec4 anc2 = vec4(0.0);
uniform vec4 anc3 = vec4(0.0);
uniform float ambient = 0.1;
uniform float photo_gain = 1.0;           // the field camera's auto exposure (the shutter frame only)
uniform float dark = 0.0;                 // the lamps are dead: the goggles' torches (and the rest above)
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
varying vec3 lpos;
varying vec3 lnrm;

void vertex() {
	wpos = (WORLD_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((WORLD_MATRIX * vec4(NORMAL, 0.0)).xyz);
	lpos = VERTEX;
	lnrm = NORMAL;
}

float spot(float k, float e) {
	float a = 6.2831853 * (k + 0.5) / float(lamp_n);
	vec3 L = center + vec3(sin(a) * ring_r, lamp_y, cos(a) * ring_r);
	vec3 v = wpos - L;
	float d = length(v);
	vec3 dir = v / d;
	float cone = smoothstep(cone_cos - 0.05, cone_cos + 0.06, -dir.y);
	float facing = max(dot(wnrm, -dir), 0.0);
	return e * cone * facing * (lamp_y * lamp_y) / (d * d);
}

float pool(vec4 a, float r) {
	if (a.w <= 0.0) {
		return 0.0;
	}
	vec3 v = a.xyz - wpos;
	float d = length(v);
	return a.w * max(dot(wnrm, v / max(d, 0.001)), 0.0) * (1.0 - smoothstep(0.0, r, d));
}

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

void fragment() {
	vec3 alb;
	if (mode == 0) {
		// the slab's own face: top / bottom by x,z, the sides by their other two axes
		vec2 uv;
		if (abs(lnrm.y) > 0.5) {
			uv = lpos.xz / 6.0 + 0.5;
		} else if (abs(lnrm.x) > 0.5) {
			uv = vec2(lpos.z / 6.0 + 0.5, lpos.y / 6.0 + 0.5);
		} else {
			uv = vec2(lpos.x / 6.0 + 0.5, lpos.y / 6.0 + 0.5);
		}
		alb = texture(albedo_tex, uv).rgb;
	} else {
		vec3 an = abs(wnrm);
		vec2 uv = an.y > 0.5 ? wpos.xz : (an.x > an.z ? wpos.zy : wpos.xy);
		alb = texture(albedo_tex, uv / tex_scale).rgb;
	}
	alb *= tint;
	float E = 0.0;
	if (lamp_n > 0) E += spot(0.0, lamp_e0.x);
	if (lamp_n > 1) E += spot(1.0, lamp_e0.y);
	if (lamp_n > 2) E += spot(2.0, lamp_e0.z);
	if (lamp_n > 3) E += spot(3.0, lamp_e0.w);
	if (lamp_n > 4) E += spot(4.0, lamp_e1.x);
	if (lamp_n > 5) E += spot(5.0, lamp_e1.y);
	if (lamp_n > 6) E += spot(6.0, lamp_e1.z);
	if (lamp_n > 7) E += spot(7.0, lamp_e1.w);
	E *= lamp_power;
	float A = pool(anc0, 10.0) + pool(anc1, 10.0) + pool(anc2, 10.0) + pool(anc3, 10.0);
	float G = 0.0;
	if (glow.w > 0.0) {
		vec3 v = glow.xyz - wpos;
		float d = length(v);
		G = glow.w * max(dot(wnrm, v / max(d, 0.001)), 0.0) * (1.0 - smoothstep(0.0, 16.0, d));
	}
	vec3 light = vec3(E + ambient) + vec3(0.9, 0.95, 1.0) * A * 0.8 + vec3(1.0, 0.12, 0.06) * G;
	if (dark > 0.0) {
		light += vec3(0.92, 1.0, 0.94) * torch_sum(wpos, wnrm) * dark;
	}
	ALBEDO = alb * light * photo_gain;
}
