class_name TungModel
## Tung Tung Tung Sahur, as an old tape remembers him. (Godot 3)
## A log, but burnt: charred black wood split by cracks, too tall and too thin, on long legs.
## Where the eyes were carved there are two deep holes, and far down in each a white pinprick that
## is always on you. The smile was carved too wide: it runs from cheek to cheek, open, full of
## pale splinters for teeth. Long thin arms that hang past the hips, twig fingers, the bat.
## Faces -Z. Root at the feet.

const H := 1.82        # log height
const R := 0.3         # log radius
const LEGS := 0.8      # leg length (body sits on top)
const THIGH := 0.38
const SHIN := 0.38
const EY := H - 0.3    # eye line (body-local y)
const EX := 0.118      # eye x offset (arc length)
const ER := 0.05       # eye radius
const MOUTH_W := 0.235 # half width of the grin (arc length)
const SOCKET := 0.078  # how deep the eye holes go


static func build() -> Spatial:
	_materials()
	var wood: ShaderMaterial = Game.cache["tung_wood"]
	var lite: ShaderMaterial = Game.cache["tung_lite"]
	var root = Spatial.new()
	root.name = "Tung"
	var body = Spatial.new()
	body.name = "body"
	root.add_child(body)
	body.translation.y = LEGS
	var mi = MeshInstance.new()
	mi.mesh = _body_mesh()
	mi.material_override = wood
	body.add_child(mi)
	# the teeth: pale splinters along both lips of the grin
	var teeth = MeshInstance.new()
	teeth.name = "teeth"
	teeth.mesh = _teeth_mesh()
	teeth.material_override = Game.cache["tung_bone"]
	body.add_child(teeth)
	# Eyes: deep in the holes, a white pinprick each (they turn to look at you) + lids of bark
	for s in [-1, 1]:
		var th: float = s * EX / R
		var rr = R - SOCKET - 0.012
		var c = Vector3(sin(th) * rr, EY - 0.004, -cos(th) * rr)
		var eye = Spatial.new()
		eye.name = "eyeL" if s > 0 else "eyeR"
		body.add_child(eye)
		eye.translation = c
		var ball = MeshInstance.new()
		ball.mesh = Models.sphere(ER, -1, 20 if Mats.potato() else 32, 10 if Mats.potato() else 16)
		ball.material_override = Game.cache["tung_eye"]
		ball.cast_shadow = GeometryInstance.SHADOW_CASTING_SETTING_OFF
		eye.add_child(ball)
		var lid = Spatial.new()
		lid.name = "lidL" if s > 0 else "lidR"
		body.add_child(lid)
		lid.translation = c + Vector3(0, ER * 0.3, 0.01)
		lid.rotation = Vector3(deg2rad(-14), s * 0.1, s * -0.08)
		var shell = MeshInstance.new()
		var hs = SphereMesh.new()
		hs.radius = ER * 1.1
		hs.height = ER * 1.1
		hs.is_hemisphere = true
		hs.radial_segments = 24
		hs.rings = 8
		shell.mesh = hs
		shell.material_override = lite
		lid.add_child(shell)
	# Arms: long and thin, they hang past the hips. shoulder -> elbow -> hand (+ bat)
	for s in [-1, 1]:
		var arm = Spatial.new()
		arm.name = "armR" if s > 0 else "armL"
		body.add_child(arm)
		arm.translation = Vector3(s * 0.29, H - 0.52, -0.05)
		var el = Vector3(s * 0.07, -0.5, -0.02)
		var hd = Vector3(-s * 0.02, -0.48, -0.05)
		_joint(arm, Vector3.ZERO, 0.04)
		_limb(arm, Vector3.ZERO, el, 0.03, 0.024)
		var elbow = Spatial.new()
		elbow.name = "elbowR" if s > 0 else "elbowL"
		arm.add_child(elbow)
		elbow.translation = el
		_joint(elbow, Vector3.ZERO, 0.028)
		_limb(elbow, Vector3.ZERO, hd, 0.025, 0.02)
		var hand = Spatial.new()
		hand.name = "handR" if s > 0 else "handL"
		elbow.add_child(hand)
		hand.translation = hd
		_hand(hand, s, s > 0)
		if s > 0:
			var bat = Spatial.new()
			bat.name = "bat"
			hand.add_child(bat)
			var bm = MeshInstance.new()
			bm.mesh = _bat_mesh()
			bm.material_override = Game.cache["tung_bat"]
			bat.add_child(bm)
			bat.transform.basis = basis_y(Vector3(0.32, -0.94, -0.12).normalized())
			bm.translation = Vector3(0, -0.1, 0)
	# Legs: long. hip -> knee -> ankle -> foot
	for s in [-1, 1]:
		var leg = Spatial.new()
		leg.name = "legL" if s < 0 else "legR"
		root.add_child(leg)
		leg.translation = Vector3(s * 0.11, LEGS + 0.02, 0)
		_joint(leg, Vector3.ZERO, 0.038)
		_limb(leg, Vector3.ZERO, Vector3(0, -THIGH, 0), 0.036, 0.028)
		var knee = Spatial.new()
		knee.name = "kneeL" if s < 0 else "kneeR"
		leg.add_child(knee)
		knee.translation = Vector3(0, -THIGH, 0)
		_joint(knee, Vector3.ZERO, 0.032)
		_limb(knee, Vector3.ZERO, Vector3(0, -SHIN, 0), 0.028, 0.022)
		var ankle = Spatial.new()
		ankle.name = "ankleL" if s < 0 else "ankleR"
		knee.add_child(ankle)
		ankle.translation = Vector3(0, -SHIN, 0)
		_joint(ankle, Vector3.ZERO, 0.026)
		# capsule meshes lie along Z in Godot 3: exactly how a foot should lie
		var foot = MeshInstance.new()
		var fm = CapsuleMesh.new()
		fm.radius = 0.035
		fm.mid_height = 0.13
		fm.radial_segments = 12
		foot.mesh = fm
		foot.material_override = lite
		ankle.add_child(foot)
		foot.translation = Vector3(0, 0.0, -0.07)
	return Models.finish(root, LEGS + H, "TUNG TUNG TUNG SAHUR")


# ------------------------------------------------------------------ materials
static func _materials() -> void:
	if Game.cache.has("tung_wood") and Game.cache.get("tung_potato") == Mats.potato():
		return
	Game.cache["tung_potato"] = Mats.potato()
	var sh: Shader = Mats.shader("res://scripts/carved_wood.shader")
	# burnt wood: black where it charred, a dull brown where it did not, split by cracks
	var wood = ShaderMaterial.new()
	wood.shader = sh
	wood.set_shader_param("noise_tex", Mats.noise_tex())
	wood.set_shader_param("lite", Mats.potato())
	wood.set_shader_param("base", Color(0.2, 0.13, 0.085))
	wood.set_shader_param("dark", Color(0.03, 0.018, 0.012))
	wood.set_shader_param("light", Color(0.4, 0.28, 0.18))
	wood.set_shader_param("burnt", 1.0)
	var lite: ShaderMaterial = wood.duplicate()
	lite.set_shader_param("cylindrical", false)
	lite.set_shader_param("cavity", 0.0)
	lite.set_shader_param("grain_freq", 400.0)
	lite.set_shader_param("base", Color(0.17, 0.12, 0.085))
	lite.set_shader_param("light", Color(0.33, 0.25, 0.18))
	lite.set_shader_param("burnt", 0.6)
	var bat: ShaderMaterial = lite.duplicate()
	bat.set_shader_param("base", Color(0.36, 0.24, 0.14))
	bat.set_shader_param("dark", Color(0.12, 0.035, 0.02))
	bat.set_shader_param("light", Color(0.55, 0.4, 0.25))
	bat.set_shader_param("burnt", 0.35)
	# the splinters in his mouth: pale, the inside of the wood
	var bone: ShaderMaterial = lite.duplicate()
	bone.set_shader_param("base", Color(0.72, 0.64, 0.48))
	bone.set_shader_param("dark", Color(0.42, 0.33, 0.2))
	bone.set_shader_param("light", Color(0.92, 0.86, 0.7))
	bone.set_shader_param("burnt", 0.0)
	var eye = ShaderMaterial.new()
	eye.shader = Mats.shader("res://scripts/pinprick.shader")
	Game.cache["tung_wood"] = wood
	Game.cache["tung_lite"] = lite
	Game.cache["tung_bat"] = bat
	Game.cache["tung_bone"] = bone
	Game.cache["tung_eye"] = eye


## The tape the whole of him is on: 0 clean .. 1 tearing apart (every tung shares it).
static func set_tear(amount: float) -> void:
	for k in ["tung_wood", "tung_lite", "tung_bat", "tung_bone"]:
		if Game.cache.has(k):
			Game.cache[k].set_shader_param("tear", amount)


# ------------------------------------------------------------------ the carved log
static func _g(x: float, y: float, cx: float, cy: float, sx: float, sy: float) -> float:
	var dx = (x - cx) / sx
	var dy = (y - cy) / sy
	return exp(-0.5 * (dx * dx + dy * dy))


static func _seg_dist(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab = b - a
	var t = clamp((p - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
	return p.distance_to(a + ab * t)


## The grin: wide, the corners pulled up the cheeks almost to the eyes.
static func _mouth_y(x: float) -> float:
	return -0.2 + 2.25 * x * x


## Half the height of the open grin at x (lens-shaped: widest in the middle, shut at the corners).
static func _mouth_h(x: float) -> float:
	var k = clamp(1.0 - pow(x / MOUTH_W, 2.0), 0.0, 1.0)
	return 0.026 * sqrt(k)


## Carved relief. x = arc length from the front (+X side positive), fy = height above the eye line.
static func _face(x: float, fy: float) -> float:
	var d = 0.0
	for s in [-1.0, 1.0]:
		var ex: float = s * EX
		var dx: float = x - ex
		# the eye holes: steep-walled and deep
		var rho = sqrt(pow(dx / 0.056, 2.0) + pow((fy + 0.004) / 0.066, 2.0))
		d -= SOCKET * (1.0 - smoothstep(0.7, 1.08, rho))
		# a heavy brow, slanting down to the nose (always angry)
		var inner = -s * dx
		var by = 0.082 - 0.32 * inner
		d += 0.03 * exp(-0.5 * pow((fy - by) / 0.022, 2.0)) * exp(-0.5 * pow(dx / 0.085, 2.0))
		# sharp cheekbones over sunken cheeks
		d += 0.02 * _g(x, fy, s * 0.165, -0.05, 0.04, 0.024)
		d -= 0.024 * _g(x, fy, s * 0.15, -0.135, 0.045, 0.05)
	# the long nose (thinner, a little crooked)
	if fy < 0.06 and fy > -0.2:
		var t: float = clamp((0.03 - fy) / 0.17, 0.0, 1.0)
		var w: float = lerp(0.02, 0.04, t)
		var a: float = lerp(0.02, 0.085, t)
		var vy: float = smoothstep(0.06, 0.0, fy) * (1.0 - smoothstep(-0.14, -0.165, fy))
		d += a * exp(-0.5 * pow((x - 0.012 * t) / w, 2.0)) * vy
	d += 0.04 * _g(x, fy, 0.01, -0.13, 0.035, 0.026)
	# the grin: an open slot from cheek to cheek, a rim of lip around it
	var my = _mouth_y(x)
	var mh = _mouth_h(x)
	var env: float = 1.0 - smoothstep(MOUTH_W - 0.02, MOUTH_W + 0.012, abs(x))
	var off = abs(fy - my)
	d -= 0.08 * (1.0 - smoothstep(mh - 0.004, mh + 0.005, off)) * env
	d += 0.012 * exp(-0.5 * pow((off - mh - 0.009) / 0.006, 2.0)) * env
	# a chin
	d += 0.02 * _g(x, fy, 0.0, -0.3, 0.06, 0.035)
	return d


## returns (radius, relief)
static func _radius(th: float, y: float) -> Vector2:
	var r = R + 0.004 * sin(th * 3.0 + y * 2.3) + 0.003 * sin(th * 7.0 - y * 4.1) + 0.002 * sin(th * 13.0 + y * 9.0)
	var relief = 0.0
	if abs(th) < 1.25 and y > EY - 0.5:
		relief = _face(th * R, y - EY)
	r += relief
	var ft = 0.05
	if y > H - ft:
		var dy = y - (H - ft)
		r -= ft - sqrt(max(ft * ft - dy * dy, 0.0))
	var fb = 0.03
	if y < fb:
		var db = fb - y
		r -= fb - sqrt(max(fb * fb - db * db, 0.0))
	return Vector2(r, relief)


static func _body_mesh() -> ArrayMesh:
	# Three levels of detail: potato / low / high (GLES2 redraws the mesh once per light).
	var q = int(clamp(int(Game.settings.gfx), 0, 2))
	var key = "tung_body_%d" % q
	if Game.cache.has(key):
		return Game.cache[key]
	var seg = [72, 128, 200][q]
	var face_dy = [0.018, 0.011, 0.007][q]
	var body_dy = [0.09, 0.06, 0.045][q]
	var ys = []
	var y = 0.0
	while y < H:
		ys.append(y)
		var dy = face_dy if y > EY - 0.45 else body_dy
		if y < 0.04 or y > H - 0.06:
			dy = face_dy
		y += dy
	ys.append(H)
	var rows = ys.size()
	var cols = seg + 1
	var pos = PoolVector3Array()
	var uv = PoolVector2Array()
	var colr = PoolColorArray()
	pos.resize(rows * cols)
	uv.resize(rows * cols)
	colr.resize(rows * cols)
	for j in rows:
		var yy: float = ys[j]
		for i in cols:
			var u = float(i) / seg
			var th = (u - 0.5) * TAU
			var rr = _radius(th, yy)
			var occ = 1.0
			if rr.y < 0.0:
				occ = clamp(1.0 + rr.y * 22.0, 0.03, 1.0)     # the holes go black
			var k = j * cols + i
			pos[k] = Vector3(sin(th) * rr.x, yy, -cos(th) * rr.x)
			uv[k] = Vector2(u, yy / H)
			colr[k] = Color(occ, occ, occ)
	# Normals from the grid itself, always pointing out of the log
	var nrm = PoolVector3Array()
	nrm.resize(rows * cols)
	for j in rows:
		for i in cols:
			var il = i - 1 if i > 0 else seg - 1
			var ir = i + 1 if i < seg else 1
			var jd = max(j - 1, 0)
			var ju = min(j + 1, rows - 1)
			var du: Vector3 = pos[j * cols + ir] - pos[j * cols + il]
			var dv: Vector3 = pos[ju * cols + i] - pos[jd * cols + i]
			var n = dv.cross(du).normalized()
			var p: Vector3 = pos[j * cols + i]
			if n.dot(Vector3(p.x, 0, p.z)) < 0.0:
				n = -n
			nrm[j * cols + i] = n
	var idx = PoolIntArray()
	for j in rows - 1:
		for i in seg:
			var a = j * cols + i
			var b = a + 1
			var c = a + cols
			var d = c + 1
			idx.append_array([a, b, c, b, d, c])
	# caps
	var top_c = pos.size()
	pos.append(Vector3(0, H, 0))
	nrm.append(Vector3.UP)
	uv.append(Vector2(0.5, 1.0))
	colr.append(Color.white)
	var bot_c = pos.size()
	pos.append(Vector3.ZERO)
	nrm.append(Vector3.DOWN)
	uv.append(Vector2(0.5, 0.0))
	colr.append(Color.white)
	var last = (rows - 1) * cols
	for i in seg:
		idx.append_array([top_c, last + i + 1, last + i, bot_c, i, i + 1])
	var arr = []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = pos
	arr[Mesh.ARRAY_NORMAL] = nrm
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_COLOR] = colr
	arr[Mesh.ARRAY_INDEX] = idx
	var mesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	Game.cache[key] = mesh
	return mesh


# ------------------------------------------------------------------ limbs, hands, bat
static func basis_y(dir: Vector3) -> Basis:
	var yv = dir.normalized()
	var ref = Vector3.FORWARD if abs(yv.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT
	var xv = yv.cross(ref).normalized()
	return Basis(xv, yv, xv.cross(yv).normalized())


static func _limb(p: Spatial, a: Vector3, b: Vector3, r1: float, r2: float) -> void:
	var mi = MeshInstance.new()
	mi.mesh = Models.cyl(r2, r1, a.distance_to(b), 16, 2)
	mi.material_override = Game.cache["tung_lite"]
	p.add_child(mi)
	mi.transform = Transform(basis_y(b - a), (a + b) * 0.5)


static func _joint(p: Spatial, at: Vector3, r: float) -> void:
	var mi = MeshInstance.new()
	mi.mesh = Models.sphere(r, -1, 16, 8)
	mi.material_override = Game.cache["tung_lite"]
	p.add_child(mi)
	mi.translation = at


static func _hand(p: Spatial, s: float, fist: bool) -> void:
	var lite: ShaderMaterial = Game.cache["tung_lite"]
	var palm = MeshInstance.new()
	palm.mesh = Models.sphere(0.034, 0.06, 12, 6)
	palm.material_override = lite
	p.add_child(palm)
	for f in 4:
		var fz = -0.018 + f * 0.012
		if fist:
			var fing = Models.capsule_y(p, 0.01, 0.055, lite)
			fing.translation = Vector3(-s * 0.022, -0.02 - f * 0.004, fz - 0.028)
			fing.rotation = Vector3(0.2, 0, s * 1.3)
		else:
			# twigs: two long segments, the tip bent in like a claw
			var a = Models.capsule_y(p, 0.008, 0.09, lite)
			a.translation = Vector3(s * 0.006, -0.065, fz - 0.008)
			a.rotation = Vector3(0.12 * f - 0.2, 0, -s * 0.12)
			var b = Models.capsule_y(a, 0.006, 0.075, lite)
			b.translation = Vector3(0, -0.075, 0)
			b.rotation = Vector3(-0.55, 0, 0)
	var thumb = Models.capsule_y(p, 0.009, 0.06, lite)
	thumb.translation = Vector3(-s * 0.018, -0.005, -0.035)
	thumb.rotation = Vector3(0.6, 0, -s * 0.5)


## The splinters in the grin: jagged, uneven, crowded, from both lips into the dark.
static func _teeth_mesh() -> ArrayMesh:
	if Game.cache.has("tung_teethmesh"):
		return Game.cache["tung_teethmesh"]
	var r = RandomNumberGenerator.new()
	r.seed = 3001
	var st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for row in [1.0, -1.0]:              # 1: hanging from the upper lip, -1: up from the lower
		var n = 17 if row > 0.0 else 15
		for i in n:
			var x = lerp(-MOUTH_W + 0.03, MOUTH_W - 0.03, (i + r.randf_range(-0.3, 0.3)) / float(n - 1))
			var mh = _mouth_h(x)
			if mh < 0.008:
				continue
			var edge = _mouth_y(x) + row * (mh - 0.001)
			var w = r.randf_range(0.006, 0.013)
			var ln = 2.0 * mh * r.randf_range(0.35, 0.85)
			var lean = r.randf_range(-0.007, 0.007)
			var tip = Vector2(x + lean, edge - row * ln)
			var a = _face_p(x - w, edge, -0.006)
			var b = _face_p(x + w, edge, -0.006)
			var back = _face_p(x, edge, -0.04)
			var t = _face_p(tip.x, tip.y, -0.016)
			# a thin pyramid (front face and two sides), both windings: seen from any side. Godot's
			# front faces wind clockwise, so each winding's outward normal is (c - a) x (b - a)
			for tri in [[a, b, t], [b, back, t], [back, a, t]]:
				var nrm: Vector3 = (tri[2] - tri[0]).cross(tri[1] - tri[0]).normalized()
				for v in tri:
					st.add_normal(nrm)
					st.add_vertex(v)
				for v in [tri[0], tri[2], tri[1]]:
					st.add_normal(-nrm)
					st.add_vertex(v)
	var mesh = st.commit()
	Game.cache["tung_teethmesh"] = mesh
	return mesh


## A point on the face (arc length x, height fy above the eye line), lift metres off the log.
static func _face_p(x: float, fy: float, lift: float) -> Vector3:
	var th = x / R
	var rr = R + lift
	return Vector3(sin(th) * rr, EY + fy, -cos(th) * rr)


## Turned baseball bat (lathe). Knob at y = +0.1, barrel downwards.
static func _bat_mesh() -> ArrayMesh:
	if Game.cache.has("tung_batmesh"):
		return Game.cache["tung_batmesh"]
	var prof = [
		Vector2(0.0, 0.14), Vector2(0.028, 0.135), Vector2(0.036, 0.12), Vector2(0.03, 0.105),
		Vector2(0.018, 0.09), Vector2(0.017, -0.2), Vector2(0.019, -0.32), Vector2(0.028, -0.45),
		Vector2(0.04, -0.58), Vector2(0.046, -0.7), Vector2(0.047, -0.82), Vector2(0.044, -0.88),
		Vector2(0.032, -0.91), Vector2(0.0, -0.92),
	]
	var seg = 24
	var cols = seg + 1
	var pos = PoolVector3Array()
	var uv = PoolVector2Array()
	for j in prof.size():
		for i in cols:
			var a = float(i) / seg * TAU
			var pr: Vector2 = prof[j]
			pos.append(Vector3(cos(a) * pr.x, pr.y, sin(a) * pr.x))
			uv.append(Vector2(float(i) / seg, float(j) / prof.size()))
	var nrm = PoolVector3Array()
	nrm.resize(pos.size())
	for j in prof.size():
		for i in cols:
			var a = float(i) / seg * TAU
			var jd = max(j - 1, 0)
			var ju = min(j + 1, prof.size() - 1)
			var pd: Vector2 = prof[ju] - prof[jd]
			# profile tangent (dr, dy) -> outward normal (dy, -dr) in the (radial, y) plane
			var n2 = Vector2(-pd.y, pd.x).normalized()
			if n2.x < 0.0:
				n2 = -n2
			nrm[j * cols + i] = Vector3(cos(a) * n2.x, n2.y, sin(a) * n2.x).normalized()
	var idx = PoolIntArray()
	for j in prof.size() - 1:
		for i in seg:
			var a = j * cols + i
			var c = a + cols
			idx.append_array([a, c, a + 1, a + 1, c, c + 1])
	var arr = []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = pos
	arr[Mesh.ARRAY_NORMAL] = nrm
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_INDEX] = idx
	var mesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	Game.cache["tung_batmesh"] = mesh
	return mesh
