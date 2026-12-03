extends Reference
## KEYS, as an old tape remembers them. (Godot 3)
## A key taller than you, standing on its tip. Tarnished brass gone brown and green, rust run
## down it. The bow is a face pressed into the metal (the one from the photo), stretched long:
## where the eyes were there are two deep holes, and at the bottom of each a white pinprick that
## is always on you; rust ran out of them and dried. The mouth is a ventriloquist dummy's: two
## seams down to the chin, and the jaw drops open on two rows of human teeth. The key's cuts are
## teeth too, growing out of a strip of gum along the blade. Through the hole at the top hangs a
## ring of small keys (the people it took?) that keep swinging after it has gone still.
## Faces -Z, root at the tip of the blade (the ground).
## Joints: "key" (whole body: hops, leans), "neck" (the bow tilts on it), "jaw" (drops open),
## "eyeL" / "eyeR" (pinpricks, turn to you), "dangle" (the ring of small keys, swings).

const BLADE_H = 1.0
const BLADE_W = 0.15
const BLADE_D = 0.055
const NECK_Y = 1.12
const BW = 0.4            # the bow: half width
const BH = 0.5            # half height (the face is stretched long)
const BOW_UP = 0.5        # its centre above the neck
const T = 0.1             # plate thickness
const FACE_Z = -T * 0.5
const RIM = 0.066         # the frame round the face
const BOW_Y = NECK_Y + BOW_UP           # the face's centre (photos, the greeter, the scare)
const H = NECK_Y + BOW_UP + BH + 0.2    # tip to the top of the loop
# the face, in the bow's -1..1 space (x right and y down, as seen from the front): as in
# tools/keys_face.py, which paints textures/keys_face.png over the same ellipse
const EYES = [Vector2(-0.27, -0.31), Vector2(0.28, -0.31)]
const MOUTH_Y = 0.44
const JAW_HW = 0.38
const CHIN_Y = 0.9
const JAW_DROP = 0.17     # how far the jaw falls when it is all the way open
const DANGLE_REST = 0.62  # the ring of small keys rests leaning forward on the face


static func _g(x: float, y: float, cx: float, cy: float, sx: float, sy: float) -> float:
	var dx = (x - cx) / sx
	var dy = (y - cy) / sy
	return exp(-0.5 * (dx * dx + dy * dy))


## How far the face stands out of the plate at (nx, ny), metres.
static func relief(nx: float, ny: float) -> float:
	var r2 = nx * nx + ny * ny
	var h = 0.042 * pow(max(1.0 - r2, 0.0), 0.6)
	h += 0.012 * _g(nx, ny, 0.0, -0.44, 0.6, 0.06)          # brow
	for e in EYES:
		h -= 0.078 * _g(nx, ny, e.x, e.y, 0.105, 0.072)    # the holes
	h += 0.046 * _g(nx, ny, 0.0, -0.06, 0.075, 0.17)       # nose
	h += 0.014 * _g(nx, ny, 0.0, 0.1, 0.17, 0.05)
	for s in [-1.0, 1.0]:
		h += 0.014 * _g(nx, ny, s * 0.42, 0.06, 0.16, 0.16)  # cheeks
	h += 0.03 * _g(nx, ny, 0.0, 0.33, 0.36, 0.07)          # upper lip
	h += 0.032 * _g(nx, ny, 0.0, 0.56, 0.34, 0.08)         # lower lip
	h -= 0.012 * _g(nx, ny, 0.0, MOUTH_Y, 0.42, 0.018)     # between them
	h += 0.012 * _g(nx, ny, 0.0, 0.8, 0.22, 0.08)          # chin
	return h


## A point of the face in the bow's space (the neck pivot is the origin).
static func face_point(nx: float, ny: float) -> Vector3:
	return Vector3(-nx * BW, BOW_UP - ny * BH, FACE_Z - relief(nx, ny))


## The middle of the face in the model's space (the jumpscare aims here).
static func face_center() -> Vector3:
	return face_point(0.0, 0.05) + Vector3(0, NECK_Y, 0)


# ------------------------------------------------------------------ materials
static func _materials() -> void:
	if Game.cache.has("keys_metal") and Game.cache.get("keys_potato") == Mats.potato():
		return
	Game.cache["keys_potato"] = Mats.potato()
	var sh: Shader = Mats.shader("res://scripts/keys_metal.shader")
	var metal = ShaderMaterial.new()
	metal.shader = sh
	metal.set_shader_param("noise_tex", Mats.noise_tex())
	var face: ShaderMaterial = metal.duplicate()
	face.set_shader_param("use_tex", true)
	face.set_shader_param("face_tex", load("res://textures/keys_face.png"))
	face.set_shader_param("metal", 0.22)
	var small: ShaderMaterial = metal.duplicate()
	small.set_shader_param("tarnish", 0.25)
	small.set_shader_param("tint", Color(1.35, 1.25, 1.1))
	var bone = SpatialMaterial.new()
	bone.albedo_color = Color(0.58, 0.49, 0.32)
	bone.roughness = 0.45
	bone.flags_vertex_lighting = Mats.potato()
	var gum = SpatialMaterial.new()
	gum.albedo_color = Color(0.2, 0.025, 0.03)
	gum.roughness = 0.25
	gum.flags_vertex_lighting = Mats.potato()
	var eye = ShaderMaterial.new()
	eye.shader = Mats.shader("res://scripts/pinprick.shader")
	eye.set_shader_param("pupil", 0.24)
	Game.cache["keys_metal"] = metal
	Game.cache["keys_face"] = face
	Game.cache["keys_small"] = small
	Game.cache["keys_bone"] = bone
	Game.cache["keys_gum"] = gum
	Game.cache["keys_eye"] = eye
	Game.cache["keys_void"] = Mats.unshaded(Color(0.012, 0.0, 0.0))


## The tape they are on: 0 clean .. 1 tearing apart (every key shares it).
static func set_tear(amount: float) -> void:
	for k in ["keys_metal", "keys_face"]:
		if Game.cache.has(k):
			Game.cache[k].set_shader_param("tear", amount)


# ------------------------------------------------------------------ meshes
## One triangle, wound so that n is its front (Godot draws clockwise faces).
static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, na: Vector3, nb: Vector3, nc: Vector3, ua := Vector2.ZERO, ub := Vector2.ZERO, uc := Vector2.ZERO) -> void:
	if (b - a).cross(c - a).dot(na + nb + nc) > 0.0:
		var t = b
		b = c
		c = t
		var tn = nb
		nb = nc
		nc = tn
		var tu = ub
		ub = uc
		uc = tu
	st.add_normal(na)
	st.add_uv(ua)
	st.add_vertex(a)
	st.add_normal(nb)
	st.add_uv(ub)
	st.add_vertex(b)
	st.add_normal(nc)
	st.add_uv(uc)
	st.add_vertex(c)


static func _lin(a: float, b: float, n: int, skip_first := false) -> Array:
	var out = []
	for i in range(1 if skip_first else 0, n + 1):
		out.append(lerp(a, b, float(i) / n))
	return out


## The face and the jaw: one sheet over the bow, cut along the dummy's seams.
static func _face_meshes() -> Array:
	var q = int(clamp(int(Game.settings.gfx), 0, 2))
	var key = "keys_face_mesh_%d" % q
	if Game.cache.has(key):
		return Game.cache[key]
	var k = [0.5, 0.75, 1.0][q]
	var xs = _lin(-1.0, -JAW_HW, int(16 * k)) + _lin(-JAW_HW, JAW_HW, int(20 * k), true) + _lin(JAW_HW, 1.0, int(16 * k), true)
	var ys = _lin(-1.0, MOUTH_Y, int(38 * k)) + _lin(MOUTH_Y, CHIN_Y, int(12 * k), true) + _lin(CHIN_Y, 1.0, 3, true)
	var face = SurfaceTool.new()
	face.begin(Mesh.PRIMITIVE_TRIANGLES)
	var jaw = SurfaceTool.new()
	jaw.begin(Mesh.PRIMITIVE_TRIANGLES)
	# vertices (outside the ellipse they are pulled onto its edge, under the rim)
	var P = []
	var N = []
	var U = []
	for j in ys.size():
		var rp = []
		var rn = []
		var ru = []
		for i in xs.size():
			var nx: float = xs[i]
			var ny: float = ys[j]
			var r = sqrt(nx * nx + ny * ny)
			if r > 1.0:
				nx /= r
				ny /= r
			var p = face_point(nx, ny)
			var e = 0.004
			var dx = (face_point(nx + e, ny).z - face_point(nx - e, ny).z) / (-2.0 * e * BW)
			var dy = (face_point(nx, ny + e).z - face_point(nx, ny - e).z) / (-2.0 * e * BH)
			rp.append(p)
			rn.append(Vector3(dx, dy, -1.0).normalized())
			ru.append(Vector2((nx + 1.0) * 0.5, (ny + 1.0) * 0.5))
		P.append(rp)
		N.append(rn)
		U.append(ru)
	for j in ys.size() - 1:
		for i in xs.size() - 1:
			var cx = (xs[i] + xs[i + 1]) * 0.5
			var cy = (ys[j] + ys[j + 1]) * 0.5
			if sqrt(cx * cx + cy * cy) > 1.08:
				continue
			var st = jaw if abs(cx) < JAW_HW and cy > MOUTH_Y and cy < CHIN_Y else face
			var a = [j, i]
			var b = [j, i + 1]
			var c = [j + 1, i + 1]
			var d = [j + 1, i]
			for t in [[a, b, c], [a, c, d]]:
				var p0 = t[0]
				var p1 = t[1]
				var p2 = t[2]
				_tri(st, P[p0[0]][p0[1]], P[p1[0]][p1[1]], P[p2[0]][p2[1]],
					N[p0[0]][p0[1]], N[p1[0]][p1[1]], N[p2[0]][p2[1]],
					U[p0[0]][p0[1]], U[p1[0]][p1[1]], U[p2[0]][p2[1]])
	var out = [face.commit(), jaw.commit()]
	Game.cache[key] = out
	return out


## The back of the bow (a flat ellipse) and the thick frame round it.
static func _bow_meshes() -> Array:
	if Game.cache.has("keys_bow_mesh"):
		return Game.cache["keys_bow_mesh"]
	var n = 48
	var back = SurfaceTool.new()
	back.begin(Mesh.PRIMITIVE_TRIANGLES)
	var c = Vector3(0, BOW_UP, T * 0.5)
	var bz = Vector3(0, 0, 1)
	for i in n:
		var a0 = TAU * i / n
		var a1 = TAU * (i + 1) / n
		var p0 = c + Vector3(cos(a0) * BW, sin(a0) * BH, 0)
		var p1 = c + Vector3(cos(a1) * BW, sin(a1) * BH, 0)
		_tri(back, c, p0, p1, bz, bz, bz)
	var rim = SurfaceTool.new()
	rim.begin(Mesh.PRIMITIVE_TRIANGLES)
	var m = 12
	var ring = []
	for i in n + 1:
		var t = TAU * i / n
		var ctr = Vector3(cos(t) * BW, BOW_UP + sin(t) * BH, 0)
		var out = Vector3(cos(t) * BH, sin(t) * BW, 0).normalized()
		var row = []
		for j in m + 1:
			var b = TAU * j / m
			var nn = out * cos(b) + bz * sin(b)
			row.append([ctr + nn * RIM, nn])
		ring.append(row)
	for i in n:
		for j in m:
			var a = ring[i][j]
			var b = ring[i + 1][j]
			var cc = ring[i + 1][j + 1]
			var d = ring[i][j + 1]
			_tri(rim, a[0], b[0], cc[0], a[1], b[1], cc[1])
			_tri(rim, a[0], cc[0], d[0], a[1], cc[1], d[1])
	var out2 = [back.commit(), rim.commit()]
	Game.cache["keys_bow_mesh"] = out2
	return out2


## The blade: a thick bar, pointed at the bottom (a prism of the key's outline).
static func _blade_mesh() -> ArrayMesh:
	if Game.cache.has("keys_blade_mesh"):
		return Game.cache["keys_blade_mesh"]
	var hw = BLADE_W * 0.5
	var d = BLADE_D * 0.5
	var poly = [Vector2(-hw, BLADE_H), Vector2(hw, BLADE_H), Vector2(hw, 0.11), Vector2(0.01, 0.0), Vector2(-hw, 0.07)]
	var st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for zs in [-1.0, 1.0]:
		var nz = Vector3(0, 0, zs)
		for i in range(1, poly.size() - 1):
			_tri(st, Vector3(poly[0].x, poly[0].y, d * zs), Vector3(poly[i].x, poly[i].y, d * zs), Vector3(poly[i + 1].x, poly[i + 1].y, d * zs), nz, nz, nz)
	for i in poly.size():
		var a: Vector2 = poly[i]
		var b: Vector2 = poly[(i + 1) % poly.size()]
		var e = b - a
		var nn = Vector3(e.y, -e.x, 0).normalized()
		# outward: away from the outline's middle
		var mid = Vector3((a.x + b.x) * 0.5, (a.y + b.y) * 0.5, 0)
		if nn.dot(mid - Vector3(0, BLADE_H * 0.5, 0)) < 0.0:
			nn = -nn
		_tri(st, Vector3(a.x, a.y, -d), Vector3(b.x, b.y, -d), Vector3(b.x, b.y, d), nn, nn, nn)
		_tri(st, Vector3(a.x, a.y, -d), Vector3(b.x, b.y, d), Vector3(a.x, a.y, d), nn, nn, nn)
	var m = st.commit()
	Game.cache["keys_blade_mesh"] = m
	return m


# ------------------------------------------------------------------ the key
static func build() -> Spatial:
	_materials()
	var metal = Game.cache["keys_metal"]
	var bone = Game.cache["keys_bone"]
	var gum = Game.cache["keys_gum"]
	var rng = RandomNumberGenerator.new()
	rng.seed = 6611
	var root = Spatial.new()
	root.name = "Keys"
	var key = Models.pivot(root, "key", Vector3.ZERO)
	# ---- the blade, the ridges of its warding, and its cuts: teeth in a strip of gum
	Models.part(key, _blade_mesh(), metal)
	for zs in [-1.0, 1.0]:
		Models.part(key, Models.box(Vector3(0.026, 0.78, 0.012)), metal, Vector3(-0.025, 0.56, zs * (BLADE_D * 0.5 + 0.004)))
	Models.part(key, Models.box(Vector3(0.024, 0.66, BLADE_D * 0.85)), gum, Vector3(BLADE_W * 0.5 + 0.006, 0.5, 0))
	var y = 0.22
	for i in 7:
		if i == 4:
			y += 0.08          # one is missing
			continue
		var big = rng.randf_range(0.8, 1.2) * (1.3 if i % 3 == 0 else 1.0)
		var tooth = Models.part(key, Models.sphere(0.5, -1, 12, 8), bone,
			Vector3(BLADE_W * 0.5 + 0.045 * big, y, rng.randf_range(-0.004, 0.004)),
			Vector3(rng.randf_range(-6, 6), rng.randf_range(-10, 10), rng.randf_range(-22, 22) - 6.0),
			Vector3(0.11 * big, 0.062 * big, 0.05))
		tooth.name = "cut%d" % i
		y += 0.08 + rng.randf_range(-0.012, 0.012)
	# ---- the collar
	Models.part(key, Models.cyl(0.115, 0.115, 0.05, 20, 1), metal, Vector3(0, BLADE_H + 0.03, 0), Vector3.ZERO, Vector3(1, 1, 0.55))
	Models.part(key, Models.cyl(0.085, 0.1, 0.07, 20, 1), metal, Vector3(0, BLADE_H + 0.085, 0), Vector3.ZERO, Vector3(1, 1, 0.6))
	# ---- the bow: face, jaw, back, frame
	var neck = Models.pivot(key, "neck", Vector3(0, NECK_Y, 0))
	var fm = _face_meshes()
	Models.part(neck, fm[0], Game.cache["keys_face"])
	var jaw = Models.pivot(neck, "jaw")
	Models.part(jaw, fm[1], Game.cache["keys_face"])
	var bm = _bow_meshes()
	Models.part(neck, bm[0], metal)
	Models.part(neck, bm[1], metal)
	# behind the mouth: nothing. Black, and the teeth
	var my = BOW_UP - MOUTH_Y * BH
	var cy = BOW_UP - CHIN_Y * BH
	var lip_z = face_point(0.0, MOUTH_Y).z
	Models.part(neck, Models.box(Vector3(JAW_HW * BW * 2.0, my - cy + 0.02, 0.05)), Game.cache["keys_void"], Vector3(0, (my + cy) * 0.5, lip_z + 0.075))
	Models.part(neck, Models.box(Vector3(JAW_HW * BW * 1.8, 0.024, 0.03)), gum, Vector3(0, my + 0.016, lip_z + 0.04))
	Models.part(jaw, Models.box(Vector3(JAW_HW * BW * 1.8, 0.024, 0.03)), gum, Vector3(0, my - 0.016, lip_z + 0.04))
	for row in [0, 1]:
		var parent = neck if row == 0 else jaw
		var sgn = -1.0 if row == 0 else 1.0
		var cnt = 9
		for i in cnt:
			if (row == 0 and i == 6) or (row == 1 and i == 2):
				continue           # gaps
			var x = lerp(-0.125, 0.125, float(i) / (cnt - 1))
			var long = rng.randf_range(0.8, 1.3) * (1.3 if (i == 1 or i == 7) and row == 0 else 1.0)
			Models.part(parent, Models.sphere(0.5, -1, 8, 6), bone,
				Vector3(x, my + sgn * 0.012 * long, lip_z + 0.032 + abs(x) * 0.12),
				Vector3(0, 0, rng.randf_range(-12, 12)),
				Vector3(0.026, 0.05 * long, 0.02))
	# the eyes: at the bottom of the holes, a pinprick each
	for s in [0, 1]:
		var e: Vector2 = EYES[s]
		var sp = face_point(e.x, e.y)
		var eye = Models.pivot(neck, "eyeL" if s == 0 else "eyeR", Vector3(sp.x, sp.y, sp.z + 0.022))
		var ball = Models.part(eye, Models.sphere(0.024, -1, 16, 8), Game.cache["keys_eye"])
		ball.cast_shadow = GeometryInstance.SHADOW_CASTING_SETTING_OFF
	# ---- the loop at the top, and the ring of small keys hanging through it
	var top = BOW_UP + BH + RIM
	Models.part(neck, Models.torus(0.05, 0.1, 24, 10), metal, Vector3(0, top + 0.04, 0), Vector3(90, 0, 0))
	# (it hangs forward, over the forehead: the face is in the way)
	var dangle = Models.pivot(neck, "dangle", Vector3(0, top + 0.06, -0.02))
	dangle.rotation.x = DANGLE_REST
	var small = Game.cache["keys_small"]
	Models.part(dangle, Models.torus(0.082, 0.096, 24, 6), small, Vector3(0, -0.089, 0), Vector3(0, 0, 90))
	for i in 3:
		var sk = Models.pivot(dangle, "sk%d" % i, Vector3(0, -0.178, 0))
		sk.rotation = Vector3(deg2rad(rng.randf_range(-15, 15)), deg2rad(rng.randf_range(-40, 40)), deg2rad([-28.0, 6.0, 34.0][i]))
		Models.part(sk, Models.cyl(0.03, 0.03, 0.006, 16, 1), small, Vector3(0, -0.035, 0), Vector3(90, 0, 0))
		Models.part(sk, Models.box(Vector3(0.013, 0.08, 0.004)), small, Vector3(0, -0.1, 0))
		for t in 3:
			Models.part(sk, Models.box(Vector3(0.008, 0.01, 0.004)), small, Vector3(0.009, -0.08 - t * 0.017, 0))
	Models.set_layers(root, 1 | Geo.VIS_ACTOR)
	return Models.finish(root, H, "keys")


## The master key glows warm and is clean gold (it has not taken anyone).
static func make_glow(root: Spatial) -> void:
	for mi in _all_meshes(root):
		var m = mi.material_override
		if m is ShaderMaterial and (m == Game.cache.get("keys_metal") or m == Game.cache.get("keys_face")):
			var g: ShaderMaterial = m.duplicate()
			g.set_shader_param("glow", 1.0)
			g.set_shader_param("tarnish", 0.15)
			mi.material_override = g


static func _all_meshes(n: Node) -> Array:
	var out = []
	if n is MeshInstance:
		out.append(n)
	for c in n.get_children():
		out += _all_meshes(c)
	return out
