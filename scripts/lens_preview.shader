shader_type canvas_item;
// The wardrobe's torch preview: the goggle torch's circle on a tiled wall, in the lens's colour,
// with the lens's cut-out (keyhole, 67) and, for "tape", its flicker.

uniform vec4 tint : hint_color = vec4(1.0);
uniform float boost = 1.0;
uniform sampler2D gobo : hint_white;
uniform float gobo_on = 0.0;
uniform float flick = 0.0;
uniform float aspect = 1.0;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	p.x *= aspect;
	float r = length(p);
	float disc = 1.0 - smoothstep(0.42, 0.8, r);
	disc *= 0.75 + 0.25 * (1.0 - smoothstep(0.0, 0.55, r));
	vec2 gu = p / 0.8 * 0.5 + 0.5;
	float g = mix(1.0, texture(gobo, gu).r, gobo_on * step(abs(gu.x - 0.5), 0.5) * step(abs(gu.y - 0.5), 0.5));
	// the wall: dirty tiles
	vec2 w = UV * vec2(aspect, 1.0) * 5.0;
	vec2 t = fract(w);
	float grout = 0.72 + 0.28 * step(0.035, min(t.x, t.y));
	float grain = 0.86 + 0.14 * hash(floor(UV * vec2(aspect, 1.0) * 120.0));
	float stain = 0.85 + 0.15 * hash(floor(w));
	float fl = 1.0;
	if (flick > 0.0) {
		float k = floor(TIME * 13.0);
		fl = 1.0 - flick * (0.45 * step(0.82, hash(vec2(k, 3.1))) + 0.12 * (0.5 + 0.5 * sin(TIME * 41.0) * sin(TIME * 6.3)));
	}
	vec3 c = tint.rgb * boost * disc * g * fl * grout * grain * stain;
	c += vec3(0.012, 0.012, 0.014) * grain;
	COLOR = vec4(c, 1.0);
}
