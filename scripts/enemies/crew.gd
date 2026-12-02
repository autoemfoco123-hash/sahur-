extends Enemy
const OperativeModel = preload("res://scripts/operative_model.gd")
## One of the 2011 Jupiter crew (sector 4), three days after the landing. A white suit, a round
## helmet with a gold visor (no face to see), a coloured stripe and a name tag. They never hunt,
## never drain you; they give you a job over the radio. When the keys take one, the body is
## simply gone: the helmet is left on the deck (mateo is the one they leave behind).
## The server moves them (they are synced like every brainrot). The commander, at the end, has the
## lander's emergency rifle (armed): he stands by the lander and shoots the keys off you.
## actor(): the same figure with no brain and no network, for the cutscenes to move about.

var crew_name = ""
var follow = false          # server: walks after the nearest operative
var post = Vector3.INF      # server: where it stands
var gone = false
var talking = 0.0           # seconds of radio left (the head bobs along)
var kneel_to = 0.0          # 0 standing · 1 down on one knee (mateo, at the end)
var kneel = 0.0
var head_down = 0.35        # kneeling: how far the head bows (the level moves it in the scene)
var armed = false           # the emergency rifle (net state)
var aim = 0.0               # seconds the rifle stays up at the shoulder (every machine)
var wave = 0.0              # 0..1: a hand up, goodbye (local, a cutscene)
var is_actor = false
var _gun: Spatial
var _aim_k = 0.0
var _j = {}
var _ph = 0.0
var _t = 0.0
var _helmet: Spatial
var _w := 0.0                 # how much of the walk is on (smoothed)
var _hip_y := 0.95            # the pelvis height that keeps the lower foot on the deck
var _prev_yaw := 0.0
var _yaw_rate := 0.0
var _talk_k := 0.0            # the hand up at the helmet's radio
var _look := Vector2.ZERO     # head yaw / pitch, smoothed
var _prev_q := [0.0, 0.5]     # each leg's gait phase last frame (footsteps on heel strike)

# the leg, in metres: hip -> knee -> ankle -> sole (operative_model.gd: they add up to HIP_Y)
const THIGH := 0.45
const SHIN := 0.42
const SOLE := 0.08
const HEEL := 0.09            # the boot behind and in front of the ankle
const TOE := 0.18


func _init() -> void:
	death_msg = ""
	catch_dist = 0.0
	light_energy = 0.0
	drains = false


func _after_setup() -> void:
	top_light.visible = false
	_rig(world.headless)


func _rig(headless: bool) -> void:
	if model.is_in_group("photographable"):
		model.remove_from_group("photographable")     # people, not evidence
	for n in ["hips", "torso", "head", "armL", "armR", "elbowL", "elbowR", "legL", "legR", "kneeL", "kneeR", "nvg"]:
		_j[n] = model.find_node(n, true, false)
	if _j.get("nvg"):
		_j.nvg.visible = false
	if headless or _j.get("head") == null:
		return
	whiten(model, {})
	# an ankle for each boot (the model has none): the sole can stay flat on the deck
	for sname in ["L", "R"]:
		var knee: Spatial = _j.get("knee" + sname)
		if knee == null or knee.get_node_or_null("ankle" + sname):
			continue
		var ankle = Spatial.new()
		ankle.name = "ankle" + sname
		ankle.translation = Vector3(0, -SHIN, 0)
		knee.add_child(ankle)
		for c in knee.get_children():
			if c is MeshInstance and c.translation.y < -0.4:
				var tr = c.translation
				knee.remove_child(c)
				ankle.add_child(c)
				c.translation = tr - ankle.translation
		_j["ankle" + sname] = ankle
	# a round helmet over the head, a gold visor in front
	_helmet = Spatial.new()
	_j.head.add_child(_helmet)
	_helmet.translation = Vector3(0, 0.1, 0)
	helmet_model(_helmet)


## A stand-in for the cutscenes: the same suit, name and colour, moved and posed by the level.
static func actor(n: String, color: Color):
	var a = load("res://scripts/enemies/crew.gd").new()
	a.is_actor = true
	a.collision_layer = 0
	a.collision_mask = 0
	a.model = Brainrots.build("crew")
	a.add_child(a.model)
	a._rig(false)
	a.dress(n, color)
	a.show_tag(false)
	return a


## The lander's emergency rifle: orange and black, 2011 issue.
static func gun_model() -> Spatial:
	var g = Spatial.new()
	var orange = Mats.std(Color(0.95, 0.4, 0.06), 0.5)
	var black = Mats.std(Color(0.06, 0.06, 0.065), 0.4, 0.5)
	Models.part(g, Models.box(Vector3(0.09, 0.12, 0.5)), orange, Vector3(0, 0, -0.1))
	Models.part(g, Models.cyl(0.025, 0.025, 0.42, 10, 1), black, Vector3(0, 0.02, -0.55), Vector3(90, 0, 0))
	Models.part(g, Models.box(Vector3(0.07, 0.16, 0.06)), black, Vector3(0, -0.11, -0.02), Vector3(-15, 0, 0))
	Models.part(g, Models.box(Vector3(0.08, 0.11, 0.24)), black, Vector3(0, -0.02, 0.24))
	Models.part(g, Models.box(Vector3(0.05, 0.05, 0.16)), black, Vector3(0, 0.09, -0.12))
	var tip = Models.pivot(g, "muzzle", Vector3(0, 0.02, -0.78))
	Models.set_layers(g, 1 | Geo.VIS_ACTOR)
	return g


func set_armed(on: bool) -> void:
	armed = on
	if world and world.headless:
		return
	if on and _gun == null and _j.get("elbowR"):
		_gun = gun_model()
		_j.elbowR.add_child(_gun)
		_gun.translation = Vector3(0, -0.27, -0.06)
		_gun.rotation = Vector3(-PI * 0.5, 0, 0)
	if _gun:
		_gun.visible = on


## Where the rifle's muzzle is (for the flash and the tracer).
func muzzle() -> Vector3:
	if _gun and _gun.get_node_or_null("muzzle"):
		return _gun.get_node("muzzle").global_transform.origin
	return global_transform.origin + Vector3(0, 1.4, 0) - global_transform.basis.z * 0.6


## A round white helmet with a gold faceplate (no face to see), centred on the parent.
static func helmet_model(parent: Spatial) -> void:
	var shell = SpatialMaterial.new()
	shell.albedo_color = Color(0.92, 0.92, 0.94)
	shell.roughness = 0.35
	shell.flags_vertex_lighting = Mats.potato()
	Models.part(parent, Models.sphere(0.2, -1.0, 32, 16), shell)
	var visor = SpatialMaterial.new()
	visor.albedo_color = Color(0.86, 0.62, 0.2)
	visor.metallic = 1.0
	visor.roughness = 0.1
	var dome = SphereMesh.new()
	dome.radius = 0.212
	dome.height = 0.212
	dome.is_hemisphere = true
	dome.radial_segments = 32
	dome.rings = 10
	# the whole front of the helmet is the gold visor (a dome turned to face forward, -z)
	Models.part(parent, dome, visor, Vector3(0, 0.0, -0.004), Vector3(-90, 0, 0), Vector3(1.0, 0.92, 1.0))
	var rim = Mats.std(Color(0.7, 0.7, 0.72), 0.4, 0.6)
	Models.part(parent, Models.torus(0.19, 0.215, 24, 6), rim, Vector3(0, -0.17, 0))
	Models.set_layers(parent, 1 | Geo.VIS_ACTOR)


## The hush coverall becomes a 2011 pressure suit: white, grey gloves and boots.
static func whiten(n: Node, done: Dictionary) -> void:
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
		whiten(c, done)


## Its name over its head and its colour on the suit.
func dress(n: String, color: Color) -> void:
	crew_name = n
	death_msg = n
	if world and world.headless:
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
	tag.name = "tag"
	add_child(tag)


func show_tag(on: bool) -> void:
	var t = get_node_or_null("tag")
	if t:
		t.visible = on


func is_threat() -> bool:
	return false


func check_catch() -> void:
	pass


func think(delta: float) -> void:
	if gone or armed:
		return                 # (the commander holds his ground by the lander)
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


## The keys took it: gone, its helmet left behind on the deck (every machine). Mateo: the body is
## left instead (the level lays it down).
func take(helmet_at := Vector3.INF, helmet_yaw := 0.0, leave_helmet := true) -> void:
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
	if world.headless or not leave_helmet:
		return
	var h = Spatial.new()
	world.add_child(h)
	h.global_transform.origin = global_transform.origin + Vector3(0.3, 0.2, 0.2) if helmet_at == Vector3.INF else helmet_at
	h.rotation = Vector3(0.4, randf() * TAU, 1.2) if helmet_at == Vector3.INF else Vector3(-0.15, helmet_yaw, 0.35)
	helmet_model(h)


## Down on the right knee, the left foot forward, bowed over what is in front of him.
func _kneel_pose(k: float, nod: float) -> void:
	# down on the right knee, the left foot forward and flat, the hands resting on the left knee
	var hy = OperativeModel.HIP_Y - 0.44 * k
	_j.hips.translation.y = hy
	_j.hips.rotation = Vector3.ZERO
	var breath = sin(_t * 1.25) * 0.014
	_j.torso.rotation = Vector3(-0.2 * k + breath, 0, 0)
	_j.head.rotation = Vector3(-(head_down * k + nod), sin(_t * 0.4) * 0.04, 0)
	var pose = {
		"L": {"hip": 1.45, "knee": -1.45, "ankle": 0.0, "arm": 0.55, "elbow": 0.75, "z": -0.1},
		"R": {"hip": -0.05, "knee": -1.55, "ankle": -0.5, "arm": 0.35, "elbow": 0.95, "z": 0.08},
	}
	for s in ["L", "R"]:
		var p = pose[s]
		var leg: Spatial = _j.get("leg" + s)
		if leg:
			leg.translation.y = hy
			leg.rotation = Vector3(p.hip * k, 0, 0)
		if _j.get("knee" + s):
			_j["knee" + s].rotation.x = p.knee * k
		if _j.get("ankle" + s):
			_j["ankle" + s].rotation.x = p.ankle * k
		if _j.get("arm" + s):
			_j["arm" + s].rotation = Vector3(p.arm * k + breath * 0.5, 0, p.z)
		if _j.get("elbow" + s):
			_j["elbow" + s].rotation.x = 0.3 + (p.elbow - 0.3) * k


func net_state() -> int:
	return (1 if gone else 0) | (2 if armed else 0)


func apply_net_state(s: int) -> void:
	if s & 1 and not gone:
		take()
	if bool(s & 2) != armed:
		set_armed(bool(s & 2))


# ------------------------------------------------------------------ body language
## A bump around phase c (0..1, wrapping), width w.
static func _bump(q: float, c: float, w: float) -> float:
	var d = fposmod(q - c + 0.5, 1.0) - 0.5
	return exp(-(d / w) * (d / w))


## One leg at gait phase q (0 = heel strike, ~0.6 = toe off, swing after): hip flexion, knee
## flexion and the foot's angle to the deck (+ toe up). A heavy suit: shorter swing, stiff
## ankles, a flat-footed stance.
func _leg_angles(q: float, run: float) -> Vector3:
	var hip = (0.30 + 0.12 * run) * cos(TAU * (q - 0.02)) + 0.05
	var knee = 0.06 + 0.22 * _bump(q, 0.12, 0.07) + (0.95 + 0.4 * run) * _bump(q, 0.72, 0.12)
	var foot = 0.22 * _bump(q, 0.98, 0.05) - 0.5 * _bump(q, 0.58, 0.06) + 0.12 * _bump(q, 0.8, 0.08)
	return Vector3(hip, knee, foot)


## Where a sole's lowest point is, below the hip pivot (forward kinematics, metres, + up).
func _sole_low(hip: float, knee: float, foot: float) -> float:
	var shin = hip - knee                       # the shin's angle from straight down
	var ay = -THIGH * cos(hip) - SHIN * cos(shin)
	var heel = -HEEL * sin(foot) - SOLE * cos(foot)
	var toe = TOE * sin(foot) - SOLE * cos(foot)
	return ay + min(heel, toe)


func _animate(delta: float, spd: float) -> void:
	_t += delta
	if talking > 0.0:
		talking -= delta
	if _j.get("hips") == null:
		return
	# turning on the spot shuffles the feet
	var yaw = rotation.y
	var dy = wrapf(yaw - _prev_yaw, -PI, PI)
	_prev_yaw = yaw
	_yaw_rate = lerp(_yaw_rate, dy / max(delta, 0.001), clamp(delta * 8.0, 0.0, 1.0))
	var step_spd = max(spd, clamp(abs(_yaw_rate) * 0.45, 0.0, 0.7))
	_w = move_toward(_w, clamp(step_spd / 1.1, 0.0, 1.0), delta * 3.5)
	var run = smoothstep(2.6, 3.6, spd)
	var stride = clamp(0.9 + 0.32 * step_spd, 1.0, 2.1)
	if step_spd > 0.05:
		_ph = fposmod(_ph + step_spd / stride * delta, 1.0)
	var w = _w
	var nod = sin(_t * 8.0) * 0.035 if talking > 0.0 else 0.0
	kneel = move_toward(kneel, kneel_to, delta * 0.7)
	if kneel > 0.001:
		_kneel_pose(smoothstep(0.0, 1.0, kneel), nod)
		return
	# standing: the weight drifts from one leg to the other, slowly; the chest rises and falls
	var shift = (sin(_t * 0.37) + 0.6 * sin(_t * 0.23 + 1.7)) / 1.6
	var breath = sin(_t * 1.5)
	var lows = []
	var angles = {}
	for side in [0, 1]:
		var s = "L" if side == 0 else "R"
		var q = fposmod(_ph + (0.0 if side == 0 else 0.5), 1.0)
		var walk = _leg_angles(q, run)
		# idle: the loaded leg straight, the other one soft at the knee
		var ld = clamp(shift * (1.0 if side == 0 else -1.0), 0.0, 1.0)
		var idle = Vector3(0.02, 0.05 + 0.16 * (1.0 - ld), 0.0)
		var a = idle.linear_interpolate(walk, w)
		angles[s] = a
		lows.append(_sole_low(a.x, a.y, a.z))
		# footsteps: the heel comes down
		if w > 0.35 and _prev_q[side] > 0.85 and q < 0.15:
			_footstep(s)
		_prev_q[side] = q
	# the pelvis sits so the lower sole touches the deck: the walk's bob comes out of that
	var want = -min(lows[0], lows[1])
	_hip_y = lerp(_hip_y, want, clamp(delta * 18.0, 0.0, 1.0))
	var p = TAU * _ph
	_j.hips.translation.y = _hip_y + 0.0
	_j.hips.rotation = Vector3(0.0, 0.07 * sin(p) * w, (0.035 * sin(p) * w) + 0.03 * shift * (1.0 - w))
	var lean = -(0.05 + 0.04 * clamp(spd / 3.0, 0.0, 1.0) + 0.08 * run) * w - 0.035
	_j.torso.rotation = Vector3(lean + breath * 0.012, -0.09 * sin(p) * w, -0.03 * sin(p) * w - 0.02 * shift * (1.0 - w))
	for s in ["L", "R"]:
		var a: Vector3 = angles[s]
		var leg: Spatial = _j.get("leg" + s)
		if leg:
			leg.translation.y = _hip_y
			leg.rotation = Vector3(a.x, 0, (-0.035 if s == "L" else 0.035))
		if _j.get("knee" + s):
			_j["knee" + s].rotation.x = -a.y
		if _j.get("ankle" + s):
			_j["ankle" + s].rotation.x = clamp(a.z - (a.x - a.y), -0.7, 0.6)
	# arms: a bulky suit holds them a little out; they swing against the legs, a beat late
	for side in [0, 1]:
		var s = "L" if side == 0 else "R"
		var q = fposmod(_ph + (0.0 if side == 0 else 0.5) - 0.04, 1.0)
		var swing = -(0.24 + 0.2 * run) * cos(TAU * q) * w
		var arm: Spatial = _j.get("arm" + s)
		var elbow: Spatial = _j.get("elbow" + s)
		if arm:
			arm.rotation = Vector3(0.07 + swing + breath * 0.008, 0, (-0.15 if side == 0 else 0.15) + breath * 0.006 * (-1.0 if side == 0 else 1.0))
		if elbow:
			elbow.rotation.x = 0.3 + max(0.0, swing) * 0.5 + 0.45 * run
	# the head stays level and looks at whoever is close (or around, slowly)
	var look = _look_target()
	_look = _look.linear_interpolate(look, clamp(delta * 3.0, 0.0, 1.0))
	_j.head.rotation = Vector3(-_j.torso.rotation.x * 0.75 + _look.y - nod, _look.x - _j.torso.rotation.y, -_j.torso.rotation.z)
	# talking on the radio: the left hand up at the side of the helmet, on the button
	_talk_k = move_toward(_talk_k, 1.0 if talking > 0.0 and not armed else 0.0, delta * 3.0)
	if _talk_k > 0.01 and _j.get("armL"):
		var k = smoothstep(0.0, 1.0, _talk_k)
		_j.armL.rotation = _j.armL.rotation.linear_interpolate(Vector3(2.3, 0.8, 0.3), k)
		_j.elbowL.rotation.x = lerp(_j.elbowL.rotation.x, 2.0, k)
	# the rifle up at the shoulder: both forearms along the barrel, forward
	aim = max(0.0, aim - delta)
	_aim_k = move_toward(_aim_k, 1.0 if armed and aim > 0.0 else 0.0, delta * 3.0)
	if _aim_k > 0.01:
		var k = smoothstep(0.0, 1.0, _aim_k)
		_j.armR.rotation = _j.armR.rotation.linear_interpolate(Vector3(1.32, 0.0, 0.1), k)
		_j.elbowR.rotation.x = lerp(_j.elbowR.rotation.x, 0.25, k)
		_j.armL.rotation = _j.armL.rotation.linear_interpolate(Vector3(1.2, -0.55, -0.35), k)
		_j.elbowL.rotation.x = lerp(_j.elbowL.rotation.x, 0.6, k)
		_j.head.rotation.x -= 0.1 * k
	# a hand up: goodbye
	if wave > 0.01:
		var wv = sin(_t * 6.0) * 0.28
		_j.armL.rotation = _j.armL.rotation.linear_interpolate(Vector3(2.7, 0.0, -0.3 - wv), wave)
		_j.elbowL.rotation.x = lerp(_j.elbowL.rotation.x, 0.45, wave)


## Yaw / pitch for the head: the closest operative within reach on this machine, or a slow look
## around.
func _look_target() -> Vector2:
	var idle = Vector2(sin(_t * 0.21) * 0.3 + sin(_t * 0.53) * 0.12, sin(_t * 0.31) * 0.06)
	if world == null or world.player == null or not is_instance_valid(world.player):
		return idle
	var eye = global_transform.origin + Vector3(0, 1.55, 0)
	var at: Vector3 = world.player.global_transform.origin + Vector3(0, 1.55, 0)
	if eye.distance_to(at) > 9.0:
		return idle
	var rel = global_transform.basis.xform_inv(at - eye)
	var yaw = atan2(-rel.x, -rel.z)
	if abs(yaw) > 1.9:
		return idle
	var pitch = atan2(rel.y, Vector2(rel.x, rel.z).length())
	return Vector2(clamp(yaw, -1.0, 1.0), clamp(pitch, -0.4, 0.4))


func _footstep(s: String) -> void:
	if world == null or world.headless or not is_inside_tree():
		return
	var leg: Spatial = _j.get("ankle" + s)
	var at = leg.global_transform.origin if leg else global_transform.origin
	if world.player and is_instance_valid(world.player) and world.player.global_transform.origin.distance_to(at) > 16.0:
		return
	Audio.play_at("step_metal_%d" % (randi() % 4), at, world, -14.0, rand_range(0.85, 1.0), 16.0)
