shader_type spatial;
render_mode unshaded;
// Tung's eye, deep in its hole: black, and a white pinprick (the eye's local -Z) that is always
// on you. A faint halo so it still reads from down a corridor. GLES2-safe.

uniform float pupil = 0.2;        // radius of the pinprick (radians around the eye)
uniform vec4 glow : hint_color = vec4(1.0, 0.97, 0.9, 1.0);

varying vec3 lp;

void vertex() {
	lp = VERTEX;
}

void fragment() {
	vec3 d = normalize(lp);
	float ang = acos(clamp(dot(d, vec3(0.0, 0.0, -1.0)), -1.0, 1.0));
	float core = 1.0 - smoothstep(pupil * 0.55, pupil, ang);
	float halo = (1.0 - smoothstep(pupil, pupil * 3.0, ang)) * 0.18;
	ALBEDO = glow.rgb * clamp(core + halo, 0.0, 1.0) + vec3(0.012, 0.004, 0.003) * (1.0 - core);
}
