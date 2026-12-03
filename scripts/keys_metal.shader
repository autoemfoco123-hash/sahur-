shader_type spatial;
// The keys (keys_model.gd): tarnished brass, gone brown and green, rust run down it, scratched.
// use_tex: the face (textures/keys_face.png, painted by tools/keys_face.py). GLES2-safe.

uniform sampler2D face_tex : hint_albedo;
uniform sampler2D noise_tex;
uniform bool use_tex = false;
uniform vec4 tint : hint_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float tarnish = 1.0;     // 0: clean gold (the master key)
uniform float metal = 0.45;
uniform float glow = 0.0;        // the master key: it glows warm from inside
uniform float tear = 0.0;        // the tape they are on tears (bands of them slip sideways)

varying vec3 lp;

void vertex() {
	lp = VERTEX;
	if (tear > 0.001) {
		float fr = floor(TIME * 12.0);
		float band = floor((WORLD_MATRIX * vec4(VERTEX, 1.0)).y * 5.0 + fr * 3.17);
		float h = fract(sin(band * 12.9898 + fr * 78.233) * 43758.5453);
		float on = step(1.0 - 0.3 * tear, h);
		VERTEX.x += (h - 0.5) * 0.35 * tear * on;
		VERTEX.z += (fract(h * 7.31) - 0.5) * 0.08 * tear * on;
	}
}

float nz(vec2 p) { return texture(noise_tex, p).r; }

void fragment() {
	vec2 p = vec2(lp.x + lp.z * 0.7, lp.y);
	float big = nz(p * 0.35);
	float mid = nz(p * 1.7 + vec2(0.31, 0.17));
	float fine = nz(p * 9.0 + vec2(0.7, 0.1));
	vec3 col;
	if (use_tex) {
		col = texture(face_tex, UV).rgb;
		col = mix(col, col * vec3(1.25, 1.12, 0.85) + vec3(0.06, 0.045, 0.0), 1.0 - tarnish);
	} else {
		vec3 dark = vec3(0.09, 0.068, 0.036);
		vec3 brass = vec3(0.44, 0.33, 0.15);
		col = mix(dark, brass, smoothstep(0.2, 0.8, big));
		col = mix(col, vec3(0.66, 0.52, 0.25), smoothstep(0.7, 0.9, fine) * 0.4);
		float verd = smoothstep(0.58, 0.76, mid * 0.7 + big * 0.45) * tarnish;
		col = mix(col, vec3(0.13, 0.22, 0.17), verd * 0.6);
		// rust that ran down and dried
		float run = smoothstep(0.64, 0.82, nz(vec2(p.x * 3.0, p.y * 0.22))) * tarnish;
		col = mix(col, vec3(0.19, 0.055, 0.022), run * 0.65);
		col *= 0.78 + 0.32 * fine;
		col = mix(col, vec3(0.62, 0.48, 0.22), (1.0 - tarnish) * 0.6);
	}
	col *= tint.rgb;
	ALBEDO = col;
	METALLIC = metal * (0.6 + 0.4 * (1.0 - tarnish));
	ROUGHNESS = mix(0.38, 0.75, fine) + tarnish * 0.12;
	SPECULAR = 0.55;
	EMISSION = vec3(1.0, 0.62, 0.24) * glow * (0.25 + 0.75 * col);
}
