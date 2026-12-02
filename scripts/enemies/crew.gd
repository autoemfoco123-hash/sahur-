extends Enemy
const OperativeModel = preload("res://scripts/operative_model.gd")
## One of the 2011 Jupiter crew (sector 4): alive, somehow, after all this time. A white suit, a
## round helmet with a gold visor (no face to see), a coloured stripe and a name tag. They never
## hunt, never drain you; they give you a job over the radio. When the keys take one, the body is
## simply gone: the helmet is left on the deck.
## The server moves them (they are synced like every brainrot): standing at their post, or, the
## commander at the end, walking after the nearest operative.

var crew_name = ""
var follow = false          # server: walks after the nearest operative
var post = Vector3.INF      # server: where it stands
var gone = false
var talking = 0.0           # seconds of radio left (the head bobs along)
var _j = {}
var _ph = 0.0
var _t = 0.0
var _helmet: Spatial


func _init() -> void:
	death_msg = ""
	catch_dist = 0.0
	light_energy = 0.0
	drains = false


func _after_setup() -> void:
	top_light.visible = false
	if model.is_in_group("photographable"):
		model.remove_from_group("photographable")     # people, not evidence
	for n in ["hips", "torso", "head", "armL", "armR", "elbowL", "elbowR", "legL", "legR", "kneeL", "kneeR", "nvg"]:
		_j[n] = model.find_node(n, true, false)
	if _j.get("nvg"):
		_j.nvg.visible = false
	if world.headless or _j.get("head") == null:
		return
	_whiten(model, {})
	# a round helmet over the head, a gold visor in front
	_helmet = Spatial.new()
	_j.head.add_child(_helmet)
	var glass = SpatialMaterial.new()
	glass.albedo_color = Color(0.92, 0.92, 0.94)
	glass.roughness = 0.35
	glass.flags_vertex_lighting = Mats.potato()
	Models.part(_helmet, Models.sphere(0.2, -1.0, 20, 12), glass, Vector3(0, 0.1, 0.0))
	var visor = SpatialMaterial.new()
	visor.albedo_color = Color(0.85, 0.62, 0.18)
	visor.metallic = 0.9
	visor.roughness = 0.15
	Models.part(_helmet, Models.sphere(0.16, 0.24, 18, 10), visor, Vector3(0, 0.1, -0.075), Vector3.ZERO, Vector3(1.05, 1.0, 0.8))
	Models.set_layers(_helmet, 1 | Geo.VIS_ACTOR)


## The hush coverall becomes a 2011 pressure suit: white, grey gloves and boots.
func _whiten(n: Node, done: Dictionary) -> void:
	if n is MeshInstance and n.material_override is SpatialMaterial:
		var m: SpatialMaterial = n.material_override
		if not m.emission_enabled:
			if not done.has(m):
				var w: SpatialMaterial = m.duplicate()
				var c = m.albedo_color
				var l = c.r * 0.3 + c.g * 0.59 + c.b * 0.11
				w.albedo_color = Color(0.34, 0.34, 0.36) if l < 0.1 else Color(0.9, 0.9, 0.87).linear_interpolate(c, 0.18)
				w.roughness = 0.65
				w.metallic = 0.0
				done[m] = w
			n.material_override = done[m]
	for c in n.get_children():
		_whiten(c, done)


## Its name over its head and its colour on the suit.
func dress(n: String, color: Color) -> void:
	crew_name = n
	death_msg = n
	if world.headless:
		return
	if _j.get("torso"):
		var m = Mats.std(color, 0.6)
		var band = Models.part(_j.torso, Models.box(Vector3(0.44, 0.08, 0.3)), m, Vector3(0, 0.42, 0))
		band.layers = 1 | Geo.VIS_ACTOR
	var tag = Label3D.new()
	tag.text = n
	tag.font = UI.font("medium", 40)
	tag.pixel_size = 0.0045
	tag.billboard = SpatialMaterial.BILLBOARD_ENABLED
	tag.modulate = Color(color.r, color.g, color.b, 0.9)
	tag.outline_modulate = Color(0, 0, 0, 0.6)
	tag.translation = Vector3(0, 2.15, 0)
	add_child(tag)


func is_threat() -> bool:
	return false


func check_catch() -> void:
	pass


func think(delta: float) -> void:
	if gone:
		return
	var near = null
	var nd = 1e9
	for t in world.targets(sector):
		var d = _flat(t.pos, global_transform.origin)
		if d < nd and abs(t.pos.y - global_transform.origin.y) < 6.0:
			nd = d
			near = t
	if follow and near and nd < 70.0:          # (anywhere on the deck)
		if nd > 2.4:
			move_to(near.pos, 3.6, delta)
		else:
			face_dir(near.pos - global_transform.origin, delta, 4.0)
		return
	if post != Vector3.INF and _flat(post, global_transform.origin) > 0.6:
		move_to(post, 2.2, delta)
		return
	if near and nd < 12.0:
		face_dir(near.pos - global_transform.origin, delta, 2.0)


## The keys took it: gone, its helmet left behind on the deck (every machine).
func take() -> void:
	if gone:
		return
	gone = true
	follow = false
	visible = false
	velocity = Vector3.ZERO
	floats = true                      # (no body to fall through the deck)
	hover_y = global_transform.origin.y
	for c in get_children():
		if c is CollisionShape:
			c.disabled = true
	if world.headless:
		return
	var h = Spatial.new()
	world.add_child(h)
	h.global_transform.origin = global_transform.origin + Vector3(0.3, 0.2, 0.2)
	h.rotation = Vector3(0.4, randf() * TAU, 1.2)
	var glass = Mats.std(Color(0.92, 0.92, 0.94), 0.35)
	Models.part(h, Models.sphere(0.2, -1.0, 20, 12), glass)
	var visor = Mats.std(Color(0.85, 0.62, 0.18), 0.15, 0.9)
	Models.part(h, Models.sphere(0.16, 0.24, 18, 10), visor, Vector3(0, 0, -0.075), Vector3.ZERO, Vector3(1.05, 1.0, 0.8))
	Models.set_layers(h, 1 | Geo.VIS_ACTOR)


func net_state() -> int:
	return 1 if gone else 0


func apply_net_state(s: int) -> void:
	if s & 1 and not gone:
		take()


# ------------------------------------------------------------------ body language
func _animate(delta: float, spd: float) -> void:
	_t += delta
	if talking > 0.0:
		talking -= delta
	if _j.get("hips") == null:
		return
	var w = clamp(spd / 3.0, 0.0, 1.0)
	if spd > 0.15:
		_ph += spd / 1.45 * TAU * delta
	var sw = sin(_ph)
	_j.hips.translation.y = OperativeModel.HIP_Y - abs(cos(_ph)) * 0.035 * w + 0.015 + sin(_t * 1.7) * 0.004
	_j.hips.rotation = Vector3(0, sw * 0.08 * w, 0)
	_j.torso.rotation = Vector3(-0.06 * w + sin(_t * 1.1) * 0.015, -sw * 0.1 * w, 0)
	var nod = sin(_t * 9.0) * 0.06 if talking > 0.0 else 0.0
	_j.head.rotation = Vector3(nod + sin(_t * 0.8) * 0.03, sin(_t * 0.5) * 0.08, 0)
	for side in [0, 1]:
		var s = "L" if side == 0 else "R"
		var ph = _ph + (0.0 if side == 0 else PI)
		var leg: Spatial = _j.get("leg" + s)
		var knee: Spatial = _j.get("knee" + s)
		var arm: Spatial = _j.get("arm" + s)
		var elbow: Spatial = _j.get("elbow" + s)
		if leg:
			leg.rotation.x = sin(ph) * 0.5 * w
		if knee:
			knee.rotation.x = max(0.0, -sin(ph + 0.6)) * 0.8 * w
		if arm:
			arm.rotation.x = -sin(ph) * 0.4 * w + (0.25 * sin(_t * 7.0 + side) if talking > 0.0 and side == 1 else 0.0)
			arm.rotation.z = (0.08 if side == 0 else -0.08)
		if elbow:
			elbow.rotation.x = -0.25 - 0.2 * w
