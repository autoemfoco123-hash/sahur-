extends Reference
## THE JUPITER KEYSCIENT (sector 4's last thing). A key the size of a tower block, black iron and
## rust, standing up out of Jupiter's clouds. In its bow, where a key has a ring, a face: too long,
## too pale, black sockets that run, a keyhole for a mouth. The face is not a face: it is a picture
## on an old tape, scanlines, rolling, tearing (keyscient_face.png through a broadcast shader). Two
## white pinpricks in the sockets are what it looks at you with; it blinks with lids of skin.
## Built in code. Faces -Z; the origin is the middle of the bow (the face).

const BOW_R = 7.0          # the ring (an oval: taller than wide)
const BOW_TALL = 1.28
const FACE_W = 10.4
const FACE_H = 13.6
const SHAFT_R = 1.05
const SHAFT_L = 30.0
const EYE_L = Vector2(0.335, 0.39)       # where the sockets are in the face picture (uv)
const EYE_R = Vector2(0.675, 0.405)
const FACE_SHADER = """shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_alpha_prepass;
uniform sampler2D face : hint_albedo;
uniform float glitch = 0.0;
uniform float tear = 0.0;
float h(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
void fragment() {
	vec2 uv = UV;
	float line = floor(uv.y * 70.0);
	float n = h(vec2(line, floor(TIME * 14.0)));
	uv.x += (n - 0.5) * (0.012 + 0.09 * glitch) * step(0.78 - glitch * 0.3, n);
	float roll = fract(TIME * 0.11);
	float band = smoothstep(0.0, 0.03, abs(uv.y - roll)) ;
	uv.x += (1.0 - band) * 0.03;
	vec4 c = texture(face, uv);
	float scan = 0.82 + 0.18 * sin(uv.y * 520.0 + TIME * 24.0);
	float g = h(uv * 333.0 + vec2(TIME * 3.1, TIME * 1.7));
	vec3 col = c.rgb * scan * (0.75 + 0.25 * band) + (g - 0.5) * (0.1 + 0.25 * glitch);
	col = mix(col, vec3(g), tear);
	ALBEDO = col;
	ALPHA = c.a * (1.0 - tear * step(0.55, g));
}
"""


static func build(headless := false) -> Spatial:
	var root = Spatial.new()
	root.name = "keyscient"
	if headless:
		return root
	var iron = SpatialMaterial.new()
	iron.albedo_texture = load("res://textures/rust_iron.png")
	iron.uv1_triplanar = true
	iron.uv1_scale = Vector3.ONE / 6.0
	iron.roughness = 0.85
	iron.metallic = 0.4
	iron.flags_vertex_lighting = Mats.potato()
	var dark = Mats.std(Color(0.015, 0.012, 0.012), 1.0)
	# the bow: an oval ring, thick, pitted
	var ring = Models.part(root, Models.torus(BOW_R - 1.2, BOW_R + 0.2, 48, 12), iron, Vector3.ZERO, Vector3(90, 0, 0), Vector3(1.0, 1.0, BOW_TALL))
	ring.name = "ring"
	# behind the face, the dark
	Models.part(root, Models.cyl(BOW_R - 0.9, BOW_R - 0.9, 0.3, 40, 1), dark, Vector3(0, 0, 0.35), Vector3(90, 0, 0), Vector3(1.0, 1.0, BOW_TALL))
	# the face: a picture on a tape
	var fm = ShaderMaterial.new()
	var sh = Shader.new()
	sh.code = FACE_SHADER
	fm.shader = sh
	fm.set_shader_param("face", load("res://textures/keyscient_face.png"))
	var qm = QuadMesh.new()
	qm.size = Vector2(FACE_W, FACE_H)
	var face = Models.part(root, qm, fm, Vector3(0, 0, 0.05), Vector3(0, 180, 0))
	face.name = "face_quad"
	face.cast_shadow = GeometryInstance.SHADOW_CASTING_SETTING_OFF
	var fp = Models.pivot(root, "face", Vector3(0, 0, -0.2))        # (where photos aim: it faces -z)
	# its eyes: a white pinprick in each socket, and lids of the same grey skin
	var pupil = Mats.glow(Color(1, 1, 1), 4.0)
	pupil.flags_unshaded = true
	var lid = Mats.unshaded(Color(0.47, 0.46, 0.43))
	for i in 2:
		var uv: Vector2 = EYE_L if i == 0 else EYE_R
		var at = Vector3(-(uv.x - 0.5) * FACE_W, (0.5 - uv.y) * FACE_H, -0.12)
		var eye = Models.pivot(root, "eye%d" % i, at)
		Models.part(eye, Models.sphere(0.2, -1.0, 10, 6), pupil, Vector3.ZERO).name = "pupil"
		# a lid: a swollen oval of the same grey skin that closes from the middle out
		var lp = Models.pivot(root, "lid%d" % i, at + Vector3(0, 0, -0.05))
		Models.part(lp, Models.sphere(1.0, -1.0, 20, 10), lid, Vector3.ZERO, Vector3.ZERO, Vector3(1.12 if i == 0 else 1.2, 1.5 if i == 0 else 1.65, 0.3))
		lp.scale = Vector3(1, 0.001, 1)
	# the collar under the bow, the long shaft, rings down it
	var shaft = Models.pivot(root, "shaft", Vector3(0, -BOW_R * BOW_TALL + 0.6, 0))
	Models.part(shaft, Models.cyl(1.9, 1.5, 2.2, 24, 1), iron, Vector3(0, -0.6, 0))
	Models.part(shaft, Models.torus(1.4, 2.3, 24, 8), iron, Vector3(0, -2.0, 0))
	Models.part(shaft, Models.cyl(SHAFT_R, SHAFT_R * 1.1, SHAFT_L, 20, 6), iron, Vector3(0, -SHAFT_L * 0.5 - 2.0, 0))
	for k in 4:
		Models.part(shaft, Models.torus(SHAFT_R - 0.1, SHAFT_R + 0.35, 20, 6), iron, Vector3(0, -6.0 - k * 6.5, 0))
	# the bit: teeth, ragged, at the bottom (mostly in the clouds)
	for k in 6:
		var w = 1.2 + (k % 3) * 0.9
		Models.part(shaft, Models.box(Vector3(w, 1.6, 0.9)), iron, Vector3(SHAFT_R + w * 0.5, -SHAFT_L + k * 1.8, 0), Vector3(0, 0, (k % 2) * 8.0))
	# scratched into the shaft, big: the year
	var l = Geo.label3d(shaft, "2011", Vector3(0, -9.0, -SHAFT_R - 0.05), 220, Color(0.75, 0.7, 0.6, 0.7), PI)
	l.rotation = Vector3(0, PI, PI * 0.5)
	Models.set_layers(root, 1 | Geo.VIS_ACTOR)
	root.set_meta("height", 14.0)
	root.set_meta("photo_id", "keyscient")
	root.set_meta("display", "the jupiter keyscient")
	root.set_meta("face_node", NodePath("face"))
	return root


## Every frame: where its pinpricks look (a world point), how shut its eyes are (0..1), the tape.
static func animate(root: Spatial, look_at: Vector3, shut: float, glitch: float, tear: float) -> void:
	for i in 2:
		var e: Spatial = root.get_node_or_null("eye%d" % i)
		var lid: Spatial = root.get_node_or_null("lid%d" % i)
		if e:
			var base = Vector3(-((EYE_L.x if i == 0 else EYE_R.x) - 0.5) * FACE_W, (0.5 - (EYE_L.y if i == 0 else EYE_R.y)) * FACE_H, -0.12)
			var local = root.global_transform.affine_inverse().xform(look_at) - base
			var d = Vector2(local.x, local.y).normalized() * 0.42 * clamp(Vector2(local.x, local.y).length() / 25.0, 0.0, 1.0)
			e.translation = base + Vector3(d.x, d.y, 0)
			e.visible = shut < 0.9 and tear < 0.5
		if lid:
			lid.scale = Vector3(1, max(0.001, shut), 1)
			lid.visible = shut > 0.02 and tear < 0.3
	var fq: MeshInstance = root.get_node_or_null("face_quad")
	if fq:
		fq.material_override.set_shader_param("glitch", glitch)
		fq.material_override.set_shader_param("tear", tear)


## For the scare: just the face, small, right in front of you, both pinpricks on you.
static func build_scare() -> Spatial:
	var root = Spatial.new()
	var fm = ShaderMaterial.new()
	var sh = Shader.new()
	sh.code = FACE_SHADER
	fm.shader = sh
	fm.set_shader_param("face", load("res://textures/keyscient_face.png"))
	fm.set_shader_param("glitch", 0.8)
	var qm = QuadMesh.new()
	qm.size = Vector2(0.62, 0.81)
	Models.part(root, qm, fm, Vector3.ZERO, Vector3(0, 180, 0))
	var pupil = Mats.glow(Color(1, 1, 1), 5.0)
	pupil.flags_unshaded = true
	for uv in [EYE_L, EYE_R]:
		Models.part(root, Models.sphere(0.012, -1.0, 8, 4), pupil, Vector3(-(uv.x - 0.5) * 0.62, (0.5 - uv.y) * 0.81, -0.01))
	return root
