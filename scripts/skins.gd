extends Reference
## The suits an operative can wear (wallet.gd sells them). operative_model.gd builds every one of
## them on the same rig (the same joints, so the walk, the ragdoll and the shop's turntable all
## work); this file gives it the materials, the heads that are not a helmet, and the extras.
## Textures are drawn here, in code, like everything else in sahur.

const HEADS := {"dummy": "dummy", "splinter": "splinter", "crew2011": "crew", "ultra67": "ultra", "tung": "tung", "masterkey": "key"}


# ------------------------------------------------------------------ materials
static func _m(c: Color, rough := 0.8, metal := 0.0) -> SpatialMaterial:
	var m = SpatialMaterial.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	m.flags_vertex_lighting = Mats.potato()
	return m


static func _emit(m: SpatialMaterial, c: Color, e: float) -> SpatialMaterial:
	m.emission_enabled = true
	m.emission = c
	m.emission_energy = e
	return m


static func _tex(tex: Texture, tint: Color, rough := 0.8, scl := 3.0) -> SpatialMaterial:
	var m = _m(tint, rough)
	m.albedo_texture = tex
	m.uv1_triplanar = true
	m.uv1_scale = Vector3(scl, scl, scl)
	return m


static func _shader_mat(path: String, params: Dictionary) -> ShaderMaterial:
	var m = ShaderMaterial.new()
	m.shader = Mats.shader(path)
	for k in params:
		m.set_shader_param(k, params[k])
	return m


## suit, suit2, vest, strap, helmet, metal, rubber, stripe, patch, lens: what every part is made of.
static func mats(skin: String, color: Color) -> Dictionary:
	var k = {
		"suit": _m(Color(0.22, 0.225, 0.23), 0.85), "suit2": _m(Color(0.15, 0.155, 0.16), 0.9),
		"vest": _m(Color(0.25, 0.27, 0.2), 0.9), "strap": _m(Color(0.08, 0.08, 0.08), 0.7),
		"helmet": _m(Color(0.2, 0.21, 0.2), 0.55, 0.1), "metal": _m(Color(0.12, 0.12, 0.13), 0.35, 0.6),
		"rubber": _m(Color(0.05, 0.05, 0.055), 0.6), "stripe": _m(Color(0.95, 0.72, 0.2), 0.4),
		"patch": _m(Color(0.9, 0.9, 0.88), 0.7), "lens": Mats.glow(color, 2.6),
	}
	match skin:
		"charred":
			TungModel._materials()
			k.suit = Game.cache["tung_lite"]
			k.suit2 = Game.cache["tung_wood"]
			k.vest = _m(Color(0.07, 0.05, 0.04), 0.95)
			k.helmet = Game.cache["tung_wood"]
			k.strap = _m(Color(0.03, 0.025, 0.02), 0.9)
			k.stripe = Mats.glow(Color(1.0, 0.36, 0.08), 2.2)
			k.patch = Mats.glow(Color(1.0, 0.5, 0.12), 1.6)
			k.lens = Mats.glow(Color(1.0, 0.45, 0.1), 2.6)
		"brass":
			k.suit = _m(Color(0.62, 0.47, 0.2), 0.42, 0.85)
			k.suit2 = _m(Color(0.42, 0.31, 0.13), 0.5, 0.8)
			k.vest = _m(Color(0.36, 0.34, 0.2), 0.6, 0.7)       # the green-brown of old brass
			k.helmet = _m(Color(0.7, 0.53, 0.22), 0.3, 0.9)
			k.metal = _m(Color(0.3, 0.22, 0.1), 0.35, 0.9)
			k.stripe = _m(Color(1.0, 0.82, 0.35), 0.2, 1.0)
			k.patch = _m(Color(0.85, 0.7, 0.35), 0.3, 0.9)
		"greenhill":
			var t = green_hill_tex()
			k.suit = _tex(t, Color(1, 1, 1), 0.8, 2.2)
			k.suit2 = _tex(t, Color(0.8, 0.85, 0.8), 0.8, 3.0)
			k.vest = _m(Color(0.27, 0.55, 0.22), 0.85)
			k.helmet = _m(Color(0.35, 0.62, 0.95), 0.5)
			k.stripe = _m(Color(1.0, 0.92, 0.3), 0.5)
			k.strap = _m(Color(0.16, 0.32, 0.12), 0.8)
		"sixseven":
			k.suit = _tex(digits_tex(false), Color(1, 1, 1), 0.7, 2.5)
			k.suit2 = _tex(digits_tex(true), Color(1, 1, 1), 0.7, 3.0)
			k.vest = _tex(digits_tex(true), Color(1, 1, 1), 0.8, 3.5)
			k.helmet = _m(Color(0.92, 0.92, 0.9), 0.4)
			k.strap = _m(Color(0.02, 0.02, 0.02), 0.6)
			k.stripe = _m(Color(0.95, 0.95, 0.95), 0.5)
			k.metal = _m(Color(0.05, 0.05, 0.05), 0.4, 0.5)
		"dummy":
			k.suit = _m(Color(0.1, 0.1, 0.12), 0.75)                # a little black suit
			k.suit2 = _m(Color(0.06, 0.06, 0.07), 0.8)
			k.vest = _m(Color(0.16, 0.15, 0.17), 0.8)
			k.stripe = _m(Color(0.78, 0.06, 0.08), 0.5)
			k.rubber = _m(Color(0.95, 0.94, 0.9), 0.6)              # white gloves
			k.boot = _m(Color(0.02, 0.02, 0.02), 0.25)              # and polished black shoes
		"splinter":
			TungModel._materials()
			k.suit = _m(Color(0.13, 0.11, 0.1), 0.9)
			k.suit2 = _m(Color(0.08, 0.07, 0.06), 0.9)
			k.vest = _m(Color(0.2, 0.16, 0.12), 0.9)
			k.stripe = Game.cache["tung_bone"]
		"crew2011":
			k.suit = _m(Color(0.9, 0.9, 0.87), 0.75)
			k.suit2 = _m(Color(0.74, 0.74, 0.71), 0.8)
			k.vest = _m(Color(0.95, 0.95, 0.92), 0.7)
			k.strap = _m(Color(0.45, 0.47, 0.5), 0.6, 0.3)
			k.helmet = _m(Color(0.96, 0.96, 0.94), 0.35)
			k.stripe = _m(Color(0.85, 0.14, 0.1), 0.5)
			k.patch = _m(Color(0.12, 0.2, 0.55), 0.6)
			k.rubber = _m(Color(0.85, 0.85, 0.82), 0.7)
			k.metal = _m(Color(0.6, 0.62, 0.65), 0.3, 0.8)
		"nightbliss":
			k.suit = _emit(_tex(moss_tex(), Color(1, 1, 1), 0.95, 2.6), Color(0.12, 0.35, 0.14), 0.35)
			k.suit2 = _emit(_m(Color(0.12, 0.26, 0.1), 0.95), Color(0.08, 0.25, 0.1), 0.3)
			k.vest = _emit(_m(Color(0.2, 0.36, 0.15), 0.95), Color(0.1, 0.3, 0.1), 0.3)
			k.helmet = _emit(_m(Color(0.16, 0.3, 0.12), 0.9), Color(0.1, 0.32, 0.12), 0.35)
			k.stripe = Mats.glow(Color(0.55, 1.0, 0.5), 0.9)
			k.lens = Mats.glow(Color(0.6, 1.0, 0.55), 2.6)
		"vhs":
			var sh = "res://scripts/vhs_skin.shader"
			k.suit = _shader_mat(sh, {"base": Color(0.36, 0.38, 0.46)})
			k.suit2 = _shader_mat(sh, {"base": Color(0.22, 0.23, 0.3)})
			k.vest = _shader_mat(sh, {"base": Color(0.45, 0.3, 0.42)})
			k.helmet = _shader_mat(sh, {"base": Color(0.3, 0.32, 0.38)})
			k.strap = _shader_mat(sh, {"base": Color(0.06, 0.06, 0.08)})
			k.stripe = _shader_mat(sh, {"base": Color(0.9, 0.85, 0.3)})
			k.metal = _shader_mat(sh, {"base": Color(0.15, 0.16, 0.2)})
		"storm":
			var st = storm_mat()
			k.suit = st
			k.suit2 = st
			k.vest = _m(Color(0.42, 0.25, 0.14), 0.8)
			k.helmet = _m(Color(0.86, 0.74, 0.55), 0.45)
			k.stripe = _emit(_m(Color(0.8, 0.88, 1.0), 0.3), Color(0.7, 0.8, 1.0), 0.8)
			k.strap = _m(Color(0.25, 0.14, 0.08), 0.8)
		"ultra67":
			k.suit = _m(Color(0.07, 0.07, 0.075), 0.7)
			k.suit2 = _m(Color(0.04, 0.04, 0.045), 0.8)
			k.vest = _m(Color(0.12, 0.11, 0.11), 0.8)
			k.stripe = Mats.glow(Color(1.0, 0.12, 0.08), 1.8)
			k.helmet = _m(Color(0.86, 0.84, 0.8), 0.6)               # the digits: bone white
			k.lens = Mats.glow(Color(1.0, 0.1, 0.06), 4.0)
		"tung":
			TungModel._materials()
			k.suit = Game.cache["tung_wood"]
			k.suit2 = Game.cache["tung_lite"]
			k.vest = Game.cache["tung_lite"]
			k.helmet = Game.cache["tung_wood"]
			k.stripe = Game.cache["tung_bone"]
			k.rubber = Game.cache["tung_lite"]
		"masterkey":
			var gold = _emit(_m(Color(1.0, 0.76, 0.28), 0.22, 1.0), Color(1.0, 0.68, 0.2), 0.45)
			var gold2 = _emit(_m(Color(0.78, 0.55, 0.16), 0.3, 1.0), Color(0.9, 0.55, 0.14), 0.3)
			k.suit = gold
			k.suit2 = gold2
			k.vest = gold2
			k.helmet = gold
			k.metal = gold2
			k.strap = _emit(_m(Color(0.45, 0.3, 0.08), 0.35, 1.0), Color(0.6, 0.38, 0.1), 0.2)
			k.stripe = Mats.glow(Color(1.0, 0.9, 0.55), 1.6)
			k.rubber = gold2
			k.patch = gold
	return k


# ------------------------------------------------------------------ textures
static func _img(w: int, h: int) -> Image:
	var img = Image.new()
	img.create(w, h, false, Image.FORMAT_RGB8)
	img.lock()
	return img


static func _done(key: String, img: Image) -> ImageTexture:
	img.unlock()
	img.generate_mipmaps()
	var t = ImageTexture.new()
	t.create_from_image(img, Texture.FLAG_REPEAT | Texture.FLAG_FILTER | Texture.FLAG_MIPMAPS)
	Game.cache[key] = t
	return t


static func _rect(img: Image, x0: int, y0: int, w: int, h: int, c: Color) -> void:
	var W = img.get_width()
	var H = img.get_height()
	for y in range(y0, y0 + h):
		for x in range(x0, x0 + w):
			img.set_pixel(posmod(x, W), posmod(y, H), c)


## Sector 2 on a coverall: rolling green hills, a blue sky, little clouds and flowers.
static func green_hill_tex() -> ImageTexture:
	if Game.cache.has("skin_greenhill"):
		return Game.cache["skin_greenhill"]
	var N = 128
	var img = _img(N, N)
	var clouds = [Vector2(20, 18), Vector2(70, 30), Vector2(104, 12), Vector2(44, 44)]
	for y in N:
		for x in N:
			var u = float(x) / N
			var v = float(y) / N
			var h1 = 0.56 + 0.07 * sin(u * TAU * 2.0) + 0.03 * sin(u * TAU * 5.0 + 1.3)
			var h2 = 0.76 + 0.05 * sin(u * TAU * 3.0 + 2.0)
			var c: Color
			if v < h1:
				c = Color(0.33, 0.6, 0.95).linear_interpolate(Color(0.66, 0.85, 1.0), v / h1)
				for cl in clouds:
					var d = Vector2(min(abs(x - cl.x), N - abs(x - cl.x)), (y - cl.y) * 1.8).length()
					if d < 9.0:
						c = c.linear_interpolate(Color(1, 1, 1), clamp((9.0 - d) / 3.0, 0.0, 1.0))
			elif v < h2:
				c = Color(0.38, 0.74, 0.3) if v - h1 > 0.018 else Color(0.16, 0.42, 0.13)
			else:
				c = Color(0.25, 0.58, 0.22) if v - h2 > 0.018 else Color(0.12, 0.34, 0.1)
			img.set_pixel(x, y, c)
	var r = RandomNumberGenerator.new()
	r.seed = 22
	for i in 40:
		var x = r.randi_range(0, N - 1)
		var y = r.randi_range(int(N * 0.66), N - 2)
		_rect(img, x, y, 2, 2, Color(1.0, 0.92, 0.35) if i % 3 else Color(1, 1, 1))
	return _done("skin_greenhill", img)


## Sixes and sevens, as on a seven-segment display, all over (inv: white on black).
static func digits_tex(inv: bool) -> ImageTexture:
	var key = "skin_digits_%s" % inv
	if Game.cache.has(key):
		return Game.cache[key]
	var N = 128
	var img = _img(N, N)
	var bg = Color(0.02, 0.02, 0.02) if inv else Color(0.93, 0.93, 0.9)
	var fg = Color(0.93, 0.93, 0.9) if inv else Color(0.02, 0.02, 0.02)
	_rect(img, 0, 0, N, N, bg)
	# segments: a top, b top right, c bottom right, d bottom, e bottom left, f top left, g middle
	var six = ["a", "c", "d", "e", "f", "g"]
	var seven = ["a", "b", "c"]
	var r = RandomNumberGenerator.new()
	r.seed = 67 if inv else 76
	for cy in 4:
		for cx in 4:
			var segs = six if (cx + cy) % 2 == 0 else seven
			var ox = cx * 32 + 8 + r.randi_range(-2, 2)
			var oy = cy * 32 + 4 + r.randi_range(-2, 2)
			var w = 14
			var h = 11
			var t = 3
			for s in segs:
				match s:
					"a": _rect(img, ox, oy, w, t, fg)
					"b": _rect(img, ox + w - t, oy, t, h + 1, fg)
					"c": _rect(img, ox + w - t, oy + h, t, h + 1, fg)
					"d": _rect(img, ox, oy + 2 * h - 1, w, t, fg)
					"e": _rect(img, ox, oy + h, t, h + 1, fg)
					"f": _rect(img, ox, oy, t, h + 1, fg)
					"g": _rect(img, ox, oy + h - 1, w, t, fg)
	img.unlock()
	img.flip_x()        # triplanar shows the front (-Z) mirrored: draw it mirrored, it reads right
	img.lock()
	return _done(key, img)


## Moss with blades of grass in it (night bliss).
static func moss_tex() -> ImageTexture:
	if Game.cache.has("skin_moss"):
		return Game.cache["skin_moss"]
	var N = 64
	var img = _img(N, N)
	var r = RandomNumberGenerator.new()
	r.seed = 2
	for y in N:
		for x in N:
			var n = 0.5 + 0.25 * sin(x * 0.7 + y * 0.3) * sin(y * 0.9 - x * 0.2) + r.randf() * 0.25
			img.set_pixel(x, y, Color(0.12, 0.3, 0.1).linear_interpolate(Color(0.3, 0.62, 0.22), n))
	for i in 70:
		var x = r.randi_range(0, N - 1)
		var y = r.randi_range(0, N - 1)
		_rect(img, x, y, 1, r.randi_range(3, 6), Color(0.5, 0.9, 0.4))
	return _done("skin_moss", img)


## Jupiter's bands, cream and rust, and the red spot.
static func storm_tex() -> ImageTexture:
	if Game.cache.has("skin_storm_tex"):
		return Game.cache["skin_storm_tex"]
	var N = 128
	var img = _img(N, N)
	var pal = [Color(0.94, 0.88, 0.74), Color(0.83, 0.64, 0.44), Color(0.68, 0.4, 0.22), Color(0.88, 0.76, 0.58), Color(0.45, 0.26, 0.15)]
	for y in N:
		for x in N:
			var u = float(x) / N
			var v = float(y) / N
			var w = v + 0.025 * sin(u * TAU * 3.0 + v * 21.0) + 0.012 * sin(u * TAU * 9.0 - v * 40.0)
			var b = int(floor(fposmod(w * 7.0, 1.0) * pal.size()))
			var c: Color = pal[b]
			var e = Vector2((u - 0.62) * 1.0, (v - 0.6) * 1.9).length()
			if e < 0.09:
				c = c.linear_interpolate(Color(0.75, 0.22, 0.12), clamp((0.09 - e) / 0.03, 0.0, 1.0))
			img.set_pixel(x, y, c)
	return _done("skin_storm_tex", img)


## One storm material for every storm suit: the sky's lightning flashes them all at once.
static func storm_mat() -> ShaderMaterial:
	var key = "skin_storm_%s" % Mats.potato()
	if Game.cache.has(key) and is_instance_valid(Game.cache[key]):
		return Game.cache[key]
	var m = _shader_mat("res://scripts/storm_skin.shader", {"bands": storm_tex(), "flash": 0.0})
	Game.cache[key] = m
	return m


## Sector 4's lightning: every storm suit lights up with it.
static func storm_flash(by: Node) -> void:
	var m = storm_mat()
	m.set_shader_param("flash", 1.0)
	var tw = by.create_tween()
	tw.tween_callback(m, "set_shader_param", ["flash", 0.35]).set_delay(0.12)
	tw.tween_callback(m, "set_shader_param", ["flash", 1.0]).set_delay(0.08)
	tw.tween_callback(m, "set_shader_param", ["flash", 0.0]).set_delay(0.2)


# ------------------------------------------------------------------ heads
static func head_kind(skin: String) -> String:
	return HEADS.get(skin, "std")


## Heads that are not the standard helmet + nv-7. h: the head joint (neck at y = 0, faces -Z).
static func head(h: Spatial, skin: String, color: Color, k: Dictionary) -> void:
	match head_kind(skin):
		"dummy":
			_head_dummy(h, k)
		"splinter":
			_head_splinter(h, k)
		"crew":
			_head_crew(h, color, k)
		"ultra":
			_head_ultra(h, k)
		"tung":
			_head_tung(h)
		"key":
			_head_key(h, color, k)


static func _head_dummy(h: Spatial, k: Dictionary) -> void:
	var skin = _m(Color(0.94, 0.8, 0.7), 0.28)        # painted wood, varnished
	var hair = _m(Color(0.04, 0.03, 0.025), 0.2)
	var white = _m(Color(0.97, 0.96, 0.93), 0.2)
	var blue = _m(Color(0.15, 0.35, 0.75), 0.2)
	var black = _m(Color(0.01, 0.01, 0.01), 0.3)
	var red = _m(Color(0.85, 0.2, 0.22), 0.4)
	var lips = _m(Color(0.7, 0.05, 0.08), 0.25)
	Models.part(h, Models.cyl(0.05, 0.055, 0.1, 12, 1), skin, Vector3(0, 0.02, 0))
	Models.part(h, Models.box(Vector3(0.2, 0.04, 0.1)), _m(Color(0.95, 0.95, 0.93), 0.6), Vector3(0, 0.02, -0.03))   # collar
	var bow = k.stripe
	Models.part(h, Models.box(Vector3(0.05, 0.04, 0.02)), bow, Vector3(-0.03, 0.02, -0.085), Vector3(0, 0, 20))
	Models.part(h, Models.box(Vector3(0.05, 0.04, 0.02)), bow, Vector3(0.03, 0.02, -0.085), Vector3(0, 0, -20))
	Models.part(h, Models.sphere(0.12, -1, 18, 10), skin, Vector3(0, 0.2, 0), Vector3.ZERO, Vector3(0.95, 1.12, 1.0))
	var cap = Models.part(h, Models.sphere(0.126, -1, 18, 10), hair, Vector3(0, 0.235, 0.012), Vector3(-12, 0, 0), Vector3(0.97, 0.85, 1.02))
	cap.mesh.is_hemisphere = true
	Models.part(h, Models.box(Vector3(0.004, 0.012, 0.09)), _m(Color(0.25, 0.2, 0.18), 0.5), Vector3(-0.04, 0.338, -0.02))  # the parting
	for s in [-1.0, 1.0]:
		Models.part(h, Models.sphere(0.032, -1, 12, 6), white, Vector3(0.045 * s, 0.22, -0.098))
		Models.part(h, Models.sphere(0.017, -1, 10, 5), blue, Vector3(0.045 * s, 0.22, -0.126))
		Models.part(h, Models.sphere(0.008, -1, 8, 4), black, Vector3(0.045 * s, 0.22, -0.141))
		Models.part(h, Models.box(Vector3(0.05, 0.008, 0.01)), hair, Vector3(0.047 * s, 0.268, -0.112), Vector3(0, 0, -14.0 * s))
		Models.part(h, Models.cyl(0.022, 0.022, 0.004, 12, 1), red, Vector3(0.074 * s, 0.155, -0.082), Vector3(90, -35.0 * s, 0))
	Models.part(h, Models.sphere(0.016, -1, 10, 5), skin, Vector3(0, 0.18, -0.125))                     # nose
	Models.part(h, Models.box(Vector3(0.085, 0.012, 0.02)), lips, Vector3(0, 0.138, -0.112))           # upper lip
	Models.part(h, Models.box(Vector3(0.08, 0.028, 0.04)), black, Vector3(0, 0.122, -0.09))            # the mouth, inside
	# the jaw, on its hinge: two lines down from the corners of the mouth, like every dummy
	var jaw = Models.pivot(h, "jaw", Vector3(0, 0.135, -0.02))
	Models.part(jaw, Models.box(Vector3(0.082, 0.058, 0.06)), skin, Vector3(0, -0.035, -0.05))
	Models.part(jaw, Models.box(Vector3(0.07, 0.01, 0.012)), lips, Vector3(0, -0.008, -0.081))
	for s in [-1.0, 1.0]:
		Models.part(jaw, Models.box(Vector3(0.003, 0.058, 0.004)), black, Vector3(0.043 * s, -0.035, -0.0815))


static func _head_splinter(h: Spatial, k: Dictionary) -> void:
	TungModel._materials()
	var wood: Material = Game.cache["tung_bat"]
	var bone: Material = Game.cache["tung_bone"]
	var black = _m(Color(0.0, 0.0, 0.0), 1.0)
	var pin = Mats.glow(Color(1.0, 0.97, 0.9), 6.0)
	Models.part(h, Models.cyl(0.065, 0.075, 0.1, 12, 1), k.suit2, Vector3(0, 0.0, 0))
	Models.part(h, Models.sphere(0.118, 0.27, 16, 8), _m(Color(0.06, 0.05, 0.045), 0.9), Vector3(0, 0.15, 0.01))   # the hood
	# the mask: a slab of his log, curved round the face
	Models.part(h, Models.sphere(0.13, -1, 18, 10), wood, Vector3(0, 0.16, -0.05), Vector3.ZERO, Vector3(0.95, 1.3, 0.62))
	for s in [-1.0, 1.0]:
		Models.part(h, Models.sphere(0.03, -1, 12, 6), black, Vector3(0.045 * s, 0.215, -0.118), Vector3(0, 0, 10.0 * s), Vector3(1.0, 1.45, 0.5))
		Models.part(h, Models.sphere(0.0055, -1, 8, 4), pin, Vector3(0.045 * s, 0.212, -0.132))
	# the grin: wide, too wide, splinters for teeth
	Models.part(h, Models.box(Vector3(0.17, 0.045, 0.03)), black, Vector3(0, 0.1, -0.118))
	for s in [-1.0, 1.0]:
		Models.part(h, Models.box(Vector3(0.04, 0.03, 0.028)), black, Vector3(0.092 * s, 0.118, -0.11), Vector3(0, 0, 32.0 * s))
	var r = RandomNumberGenerator.new()
	r.seed = 9
	for i in 11:
		var x = -0.076 + i * 0.0152
		var up = i % 2 == 0
		var t = Models.part(h, Models.cyl(0.0, 0.0065, r.randf_range(0.022, 0.036), 4, 1), bone,
			Vector3(x, 0.122 if up else 0.08, -0.136), Vector3(0 if up else 180, 0, r.randf_range(-12, 12)))
		t.translation.y += (-0.01 if up else 0.01)


static func _head_crew(h: Spatial, color: Color, k: Dictionary) -> void:
	var gold = _emit(_m(Color(1.0, 0.74, 0.26), 0.18, 0.55), Color(0.85, 0.55, 0.12), 0.35)
	Models.part(h, Models.cyl(0.1, 0.11, 0.06, 16, 1), k.metal, Vector3(0, 0.01, 0))          # neck ring
	Models.part(h, Models.sphere(0.165, -1, 20, 10), k.helmet, Vector3(0, 0.18, 0.01))
	Models.part(h, Models.sphere(0.16, -1, 20, 10), gold, Vector3(0, 0.19, -0.035), Vector3.ZERO, Vector3(0.88, 0.7, 0.8))
	Models.part(h, Models.box(Vector3(0.04, 0.03, 0.03)), k.metal, Vector3(0.15, 0.2, -0.02))    # the lamps by the visor
	Models.part(h, Models.sphere(0.012, -1, 8, 4), Mats.glow(color, 2.6), Vector3(0.15, 0.2, -0.04))
	Models.part(h, Models.box(Vector3(0.04, 0.03, 0.03)), k.metal, Vector3(-0.15, 0.2, -0.02))
	Models.part(h, Models.sphere(0.012, -1, 8, 4), Mats.glow(color, 2.6), Vector3(-0.15, 0.2, -0.04))


## A head of digits: a 6 and a 7 side by side, red eyes in them.
static func _head_ultra(h: Spatial, k: Dictionary) -> void:
	Models.part(h, Models.cyl(0.06, 0.07, 0.1, 12, 1), k.suit2, Vector3(0, 0.0, 0))
	var bone: Material = k.helmet
	var t = 0.04
	var w = 0.13
	var hh = 0.13
	for d in [[-0.075, ["a", "c", "d", "e", "f", "g"]], [0.08, ["a", "b", "c"]]]:
		var ox: float = d[0]
		for s in d[1]:
			var p = {"a": Vector3(0, 2 * hh, 0), "g": Vector3(0, hh, 0), "d": Vector3.ZERO,
				"b": Vector3(w * 0.5, hh * 1.5, 0), "c": Vector3(w * 0.5, hh * 0.5, 0),
				"e": Vector3(-w * 0.5, hh * 0.5, 0), "f": Vector3(-w * 0.5, hh * 1.5, 0)}[s]
			var sz = Vector3(w, t, t * 1.6) if s in ["a", "g", "d"] else Vector3(t, hh + t, t * 1.6)
			# the model faces -Z: its +x is the viewer's left, so the digits are laid out mirrored
			Models.part(h, Models.box(sz), bone, Vector3(-(ox + p.x), 0.07 + p.y, -0.02))
	# eyes: one in the 6's loop, one under the 7's bar
	Models.part(h, Models.sphere(0.024, -1, 10, 5), k.lens, Vector3(0.07, 0.265, -0.05))
	Models.part(h, Models.sphere(0.024, -1, 10, 5), k.lens, Vector3(-0.06, 0.265, -0.05))
	Models.part(h, Models.sphere(0.09, -1, 12, 6), _m(Color(0.03, 0.03, 0.03), 0.9), Vector3(0, 0.17, 0.05))   # what holds them up


## The top of his log: the face.
static func _head_tung(h: Spatial) -> void:
	TungModel._materials()
	var wood: Material = Game.cache["tung_wood"]
	var bone: Material = Game.cache["tung_bone"]
	var black = _m(Color(0, 0, 0), 1.0)
	var pin = Mats.glow(Color(1.0, 0.97, 0.9), 6.0)
	var top = Models.part(h, Models.cyl(0.19, 0.205, 0.42, 18, 3), wood, Vector3(0, 0.17, 0))
	top.set_meta("log", true)
	Models.part(h, Models.cyl(0.17, 0.19, 0.03, 18, 1), Game.cache["tung_lite"], Vector3(0, 0.395, 0))   # the cut top
	for s in [-1.0, 1.0]:
		Models.part(h, Models.sphere(0.04, -1, 12, 6), black, Vector3(0.075 * s, 0.24, -0.172), Vector3.ZERO, Vector3(1.0, 1.4, 0.55))
		Models.part(h, Models.sphere(0.0065, -1, 8, 4), pin, Vector3(0.075 * s, 0.236, -0.192))
	Models.part(h, Models.box(Vector3(0.24, 0.06, 0.04)), black, Vector3(0, 0.095, -0.19))
	for s in [-1.0, 1.0]:
		Models.part(h, Models.box(Vector3(0.06, 0.035, 0.04)), black, Vector3(0.13 * s, 0.12, -0.168), Vector3(0, 18.0 * s, 32.0 * s))
	for i in 13:
		var x = -0.108 + i * 0.018
		var up = i % 2 == 0
		Models.part(h, Models.cyl(0.0, 0.008, 0.035 + 0.01 * ((i * 7) % 3), 4, 1), bone,
			Vector3(x, 0.112 if up else 0.078, -0.214), Vector3(0 if up else 180, 0, ((i * 37) % 21) - 10))


## Gold, with the bow of a key for a crown: the master key.
static func _head_key(h: Spatial, color: Color, k: Dictionary) -> void:
	Models.part(h, Models.cyl(0.065, 0.075, 0.1, 12, 1), k.suit2, Vector3(0, 0.0, 0))
	Models.part(h, Models.sphere(0.115, 0.26, 16, 8), k.suit2, Vector3(0, 0.14, 0))
	var hm = Models.part(h, Models.sphere(0.138, 0.2, 18, 8), k.helmet, Vector3(0, 0.205, 0.012))
	hm.scale = Vector3(1.0, 1.0, 1.08)
	# the visor: one slot of light in the player's colour
	Models.part(h, Models.box(Vector3(0.2, 0.035, 0.04)), k.strap, Vector3(0, 0.2, -0.13))
	Models.part(h, Models.box(Vector3(0.17, 0.014, 0.01)), k.lens, Vector3(0, 0.2, -0.152))
	Models.part(h, Models.torus(0.055, 0.09, 24, 8), k.suit, Vector3(0, 0.42, 0.0), Vector3(90, 0, 0))
	Models.part(h, Models.sphere(0.022, -1, 10, 5), k.stripe, Vector3(0, 0.42, 0.0))
	Models.part(h, Models.cyl(0.02, 0.025, 0.06, 10, 1), k.helmet, Vector3(0, 0.325, 0))


# ------------------------------------------------------------------ extras
## After the rig is built: what sits on top of it (embers, grass, the bat, patches...).
static func dress(root: Spatial, skin: String, color: Color, k: Dictionary) -> void:
	var torso: Spatial = root.find_node("torso", true, false)
	var head: Spatial = root.find_node("head", true, false)
	match skin:
		"charred":
			var r = RandomNumberGenerator.new()
			r.seed = 3
			var ember = Mats.glow(Color(1.0, 0.42, 0.1), 2.4)
			for n in ["torso", "legL", "legR", "kneeL", "kneeR", "armL", "armR", "head"]:
				var p: Spatial = root.find_node(n, true, false)
				for i in (7 if n == "torso" else 3):
					var at = Vector3(r.randf_range(-0.15, 0.15), r.randf_range(0.15, 0.55), -0.17) if n == "torso" else Vector3(r.randf_range(-0.06, 0.06), r.randf_range(-0.35, -0.05), -0.07)
					if n == "head":
						at = Vector3(r.randf_range(-0.1, 0.1), r.randf_range(0.18, 0.3), r.randf_range(-0.1, 0.1))
					var cr = Models.part(p, Models.box(Vector3(r.randf_range(0.012, 0.05), 0.006, 0.006)), ember, at, Vector3(0, 0, r.randf_range(-70, 70)))
					cr.name = "ember"
		"brass":
			# a keyhole on the visor, and rivets
			var black = _m(Color(0.01, 0.01, 0.01), 0.6)
			var lock = Models.pivot(head, "lock", Vector3(0, 0.318, -0.112))
			lock.rotation_degrees.x = 38
			Models.part(lock, Models.box(Vector3(0.075, 0.1, 0.012)), k.stripe, Vector3.ZERO)
			Models.part(lock, Models.cyl(0.016, 0.016, 0.006, 14, 1), black, Vector3(0, 0.018, -0.006), Vector3(90, 0, 0))
			Models.part(lock, Models.box(Vector3(0.014, 0.04, 0.006)), black, Vector3(0, -0.006, -0.006))
			for x in [-0.17, 0.17]:
				for y in [0.2, 0.5]:
					Models.part(torso, Models.sphere(0.011, -1, 8, 4), k.stripe, Vector3(x, y, -0.157))
		"sixseven":
			_patch_label(torso, "6 7", Vector3(0, 0.38, -0.162), 0.0018, Color(0.02, 0.02, 0.02), Color(0.93, 0.93, 0.9))
		"crew2011":
			_patch_label(torso, "2011", Vector3(0.1, 0.48, -0.17), 0.0011, Color(1, 1, 1), Color(0.12, 0.2, 0.55))
			var arm: Spatial = root.find_node("armL", true, false)
			var l = _patch_label(arm, "2011", Vector3(-0.062, -0.06, 0), 0.0009, Color(1, 1, 1), Color(0.12, 0.2, 0.55))
			l.rotation_degrees.y = -90
			# the life-support box instead of the air tank
			for c in torso.get_children():
				if c is MeshInstance and (c.mesh is CylinderMesh or c.mesh is SphereMesh) and c.translation.z > 0.3:
					c.visible = false
			Models.part(torso, Models.box(Vector3(0.4, 0.5, 0.16)), k.vest, Vector3(0, 0.4, 0.37))
			Models.part(torso, Models.box(Vector3(0.3, 0.06, 0.02)), k.stripe, Vector3(0, 0.6, 0.455))
		"nightbliss":
			var blades = Mats.glow(Color(0.42, 0.95, 0.42), 0.7)
			blades.params_cull_mode = SpatialMaterial.CULL_DISABLED
			_grass(head, blades, [[Vector3(0, 0.34, 0.01), 0.1, 14]])
			_grass(torso, blades, [[Vector3(-0.16, 0.6, 0.0), 0.06, 6], [Vector3(0.16, 0.6, 0.0), 0.06, 6], [Vector3(0, 0.62, 0.3), 0.1, 9], [Vector3(0, 0.12, 0.2), 0.12, 5]])
			for n in ["legL", "legR"]:
				_grass(root.find_node(n, true, false), blades, [[Vector3(0, -0.1, 0.05), 0.06, 4]])
			for n in ["armL", "armR"]:
				_grass(root.find_node(n, true, false), blades, [[Vector3(0, 0.04, 0.0), 0.05, 5]])
		"tung":
			var el: Spatial = root.find_node("elbowR", true, false)
			TungModel._materials()
			var bat = Models.part(el, TungModel._bat_mesh(), Game.cache["tung_bat"], Vector3(0, -0.44, -0.01), Vector3(50, 0, 0), Vector3(0.75, 0.75, 0.75))
			bat.name = "bat"
		"masterkey":
			# a big key in the back, like a wind-up toy's
			Models.part(torso, Models.box(Vector3(0.05, 0.05, 0.2)), k.suit2, Vector3(0, 0.42, 0.42))
			var bow = Models.part(torso, Models.torus(0.06, 0.1, 24, 8), k.suit, Vector3(0, 0.42, 0.56))
			bow.rotation_degrees = Vector3(0, 0, 90)
			bow.name = "windkey"


static func _patch_label(p: Spatial, text: String, at: Vector3, px: float, fg: Color, bg: Color) -> Label3D:
	var l = Label3D.new()
	l.text = text
	l.font = UI.font("medium", 64)
	l.pixel_size = px
	l.modulate = fg
	l.outline_modulate = bg
	l.translation = at
	l.rotation_degrees.y = 180
	l.double_sided = false
	p.add_child(l)
	# the patch it is printed on
	var size = Vector2(text.length() * 64.0 * 0.62 + 30.0, 64.0 * 1.25) * px
	Models.part(l, Models.box(Vector3(size.x, size.y, 0.004)), _m(bg, 0.8), Vector3(0, 0, -0.004))
	return l


## Glowing grass, one mesh per joint: [where, spread, blades].
static func _grass(p: Spatial, mat: Material, spots: Array) -> void:
	var st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var r = RandomNumberGenerator.new()
	r.seed = p.name.hash()
	for s in spots:
		var c: Vector3 = s[0]
		for i in int(s[2]):
			var b = c + Vector3(r.randf_range(-1, 1), 0, r.randf_range(-1, 1)) * float(s[1])
			var hgt = r.randf_range(0.04, 0.09)
			var lean = Vector3(r.randf_range(-0.03, 0.03), 0, r.randf_range(-0.03, 0.03))
			var side = Vector3(cos(i * 1.7), 0, sin(i * 1.7)) * 0.008
			var n = side.cross(Vector3.UP).normalized()
			st.add_normal(n)
			st.add_vertex(b - side)
			st.add_normal(n)
			st.add_vertex(b + side)
			st.add_normal(n)
			st.add_vertex(b + Vector3(0, hgt, 0) + lean)
	var mi = MeshInstance.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.name = "grass"
	p.add_child(mi)


# ------------------------------------------------------------------ how it moves and sounds
static func step_sound(skin: String) -> String:
	return "tung" if skin == "tung" else "step_grass"


static func shout_sound(skin: String) -> String:
	return "sahur_low" if skin == "tung" else "shout"


## The vhs suit moves in stops, like stop-motion on worn tape (frames a second).
static func stop_fps(skin: String) -> float:
	return 8.0 if skin == "vhs" else 0.0


# ------------------------------------------------------------------ torch lenses
## The pattern cut in a torch lens (white: the shape, grey round it), or null for a plain lens.
static func gobo_tex(torch: String) -> Texture:
	if not torch in ["keyhole", "t67"]:
		return null
	var key = "gobo_" + torch
	if Game.cache.has(key):
		return Game.cache[key]
	var N = 96
	var img = Image.new()
	img.create(N, N, false, Image.FORMAT_L8)
	img.lock()
	for y in N:
		for x in N:
			var u = (x + 0.5) / N * 2.0 - 1.0
			var v = 1.0 - (y + 0.5) / N * 2.0          # up is +v
			var d = 9.0                                  # distance outside the shape (<0 inside)
			if torch == "keyhole":
				var c = Vector2(u, v - 0.2).length() - 0.32
				var w = lerp(0.13, 0.3, clamp((0.2 - v) / 0.78, 0.0, 1.0))
				var slot = max(abs(u) - w, max(v - 0.2, -0.58 - v))
				d = min(c, slot)
			else:
				d = min(_seg_digit(u + 0.36, v, ["a", "c", "d", "e", "f", "g"]), _seg_digit(u - 0.36, v, ["a", "b", "c"]))
			var g = 1.0 - smoothstep(-0.03, 0.03, d)
			img.set_pixel(x, y, Color(0.22 + 0.78 * g, 0, 0))
	img.unlock()
	var t = ImageTexture.new()
	t.create_from_image(img, Texture.FLAG_FILTER)
	Game.cache[key] = t
	return t


static func _seg_digit(u: float, v: float, segs: Array) -> float:
	var w = 0.24
	var h = 0.36
	var t = 0.07
	var d = 9.0
	for s in segs:
		var c = Vector2.ZERO
		var e = Vector2.ZERO
		match s:
			"a":
				c = Vector2(0, h)
				e = Vector2(w, t)
			"g":
				c = Vector2(0, 0)
				e = Vector2(w, t)
			"d":
				c = Vector2(0, -h)
				e = Vector2(w, t)
			"b":
				c = Vector2(w, h * 0.5)
				e = Vector2(t, h * 0.5 + t)
			"c":
				c = Vector2(w, -h * 0.5)
				e = Vector2(t, h * 0.5 + t)
			"e":
				c = Vector2(-w, -h * 0.5)
				e = Vector2(t, h * 0.5 + t)
			"f":
				c = Vector2(-w, h * 0.5)
				e = Vector2(t, h * 0.5 + t)
		d = min(d, max(abs(u - c.x) - e.x, abs(v - c.y) - e.y))
	return d
