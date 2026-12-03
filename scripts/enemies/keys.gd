extends Enemy
## KEYS — keys taller than you, with faces, as an old tape remembers them (keys_model.gd).
## They only move when nobody is looking at them. Watched, they are dead still: only the white
## pinpricks at the bottom of their eye holes move, to stay on you, and the ring of small keys
## hanging off them is still swinging. Every time you look back one is somewhere else, in a new
## pose: the face cocked, leaning at you, and the closer it got the wider its jaw hangs. Unwatched
## they hop on their tips in stops (the tape), jaws clacking, and the jingle gets closer.
## One of them is the master key: it does not hunt, it flees. Keep it in sight, walk up to it and
## take it (e): the exit unlocks for everyone, and the others stop being patient.

const KeysModel = preload("res://scripts/keys_model.gd")
const TAPE_FPS = 10.0     # moving, they are only drawn in stops

var master = false
var taken = false
var enraged = false
var observed = false
var dormant = 9.0
var _hop = 0.0
var _land = false
var _lean = 0.0
var _body: Spatial
var _glow: OmniLight
var stun = 0.0            # seconds the camera flash keeps it frozen
var _flee_goal = Vector3.ZERO
var _flee_t = 0.0
var _j = {}               # joints: neck, jaw, eyeL, eyeR, dangle
var _t = 0.0
var _moving = false
var _hold_acc = 0.0
var _hold_xf = Transform.IDENTITY
var _open = 0.0           # jaw 0 shut .. 1 hanging all the way open
var _swing = Vector2.ZERO # the ring of small keys: x fore/aft, y sideways (rad, from rest)
var _swing_v = Vector2.ZERO
var _prev_o = Vector3.ZERO
var _prev_v = Vector3.ZERO


func _init() -> void:
	death_msg = "the keys found you.\nyou looked away."
	chase_sound = "chase_keys"
	catch_dist = 1.05
	light_energy = 0.0
	drains = false
	kill_hit = 0.2
	kill_len = 0.7
	kill_force = 6.5
	kill_lift = 3.0


func _after_setup() -> void:
	_body = model.find_node("key", true, false)
	top_light.visible = false
	for n in ["neck", "jaw", "eyeL", "eyeR", "dangle"]:
		var j = model.find_node(n, true, false)
		if j:
			_j[n] = j
	_prev_o = global_transform.origin
	if _body:
		_freeze_pose(false)


## The master key: brighter, warmer, it hums.
func make_master() -> void:
	master = true
	model.set_meta("photo_id", "master key")
	hostile = false
	remove_from_group("hostile")
	if world.headless:
		return
	KeysModel.make_glow(model)
	_glow = OmniLight.new()
	_glow.light_color = Color(1.0, 0.72, 0.3)
	_glow.light_energy = 1.6
	_glow.omni_range = 3.5
	_glow.light_cull_mask = Geo.VIS_ACTOR | 1
	add_child(_glow)
	_glow.translation = Vector3(0, 1.4, -0.4)


# ------------------------------------------------------------------ server brain
## Is any operative looking at this key right now (view cone + line of sight)? In the dark
## that means a torch is on it (right in front of you, the spill of the lamp is enough); the
## master key glows, so it can always be seen. Behind you, close or not, it is never seen.
func _watched() -> bool:
	var me = global_transform.origin + Vector3(0, 1.3, 0)
	var lv = world.levels[sector] if sector >= 0 and sector < world.levels.size() else null
	var torch = lv != null and lv.dark and not master
	for t in world.targets(sector):
		if not t.has("fwd"):
			continue
		var to: Vector3 = me - t.eye
		var d = to.length()
		if d > (24.0 if torch else 45.0):
			continue
		if torch:
			# the beam and a little of its rim; the whole key counts, not just its face
			var reach = deg2rad(LevelBase.TORCH_HALF + 5.0) + atan2(0.9, d)
			if d < 3.2:
				reach = max(reach, deg2rad(52.0))
			if t.fwd.dot(to / d) < cos(reach):
				continue
		elif t.fwd.dot(to / d) < cos(deg2rad(52.0)):
			continue
		var ex = [self]
		if world.player:
			ex.append(world.player)
		if get_world().direct_space_state.intersect_ray(t.eye, me, ex, Geo.LAYER_WORLD).empty():
			return true
	return false


func think(delta: float) -> void:
	if taken:
		return
	stun -= delta
	observed = stun > 0.0 or _watched()
	dormant -= delta
	if observed or dormant > 0.0:
		velocity = Vector3.ZERO          # not a slide, not a twitch: still
		aggro_target = 0.0
		return
	if master:
		# flee: hop away from the nearest operative
		var best = null
		var bd = 1e9
		for t in world.targets(sector):
			var dd = t.pos.distance_to(global_transform.origin)
			if dd < bd:
				bd = dd
				best = t
		if best and bd < 14.0:
			var away = global_transform.origin + (global_transform.origin - best.pos).normalized() * 6.0
			if nav:
				var c: Vector2 = nav.to_cell(away)
				if c.x < 0 or c.y < 0 or c.x >= nav.w or c.y >= nav.h or not nav.is_open(away):
					if _flee_t <= 0.0:
						_flee_goal = nav.random_open(world.rng, global_transform.origin.y)
						_flee_t = 3.0
					away = _flee_goal
			_flee_t -= delta
			move_to(away, 3.2, delta)
		return
	aggro_target = 1.0
	# (in the dark you only see a narrow circle: they come a little slower, to be fair)
	var lv = world.levels[sector] if sector >= 0 and sector < world.levels.size() else null
	var k = 0.88 if lv != null and lv.dark else 1.0
	move_to(target_pos(), (6.2 if enraged else 4.6) * k, delta)


func check_catch() -> void:
	if master or taken or observed or dormant > 0.0:
		return
	.check_catch()


func is_threat() -> bool:
	return not master and not taken and aggro > 0.3


# ------------------------------------------------------------------ network
func net_state() -> int:
	return (1 if velocity.length() > 0.2 else 0) | (2 if taken else 0) | (4 if master else 0) | (8 if enraged else 0)


func apply_net_state(s: int) -> void:
	if s & 4 and not master:
		make_master()
	enraged = s & 8 != 0
	aggro_target = 1.0 if s & 1 and not master else 0.0
	if s & 2 and not taken:
		set_taken()


func set_taken() -> void:
	taken = true
	visible = false
	velocity = Vector3.ZERO
	if chase_player:
		chase_player.stop()
	for c in get_children():
		if c is CollisionShape:
			c.disabled = true


# ------------------------------------------------------------------ body language
func _animate(delta: float, spd: float) -> void:
	if _body == null:
		return
	_t += delta
	_dangle(delta)
	_eyes()
	if master and _j.has("neck"):
		# the master key breathes (it was warm. it was breathing.)
		var br = sin(_t * 2.1)
		_j.neck.scale = Vector3(1.0 + br * 0.018, 1.0 + br * 0.03, 1.0 + br * 0.018)
	if kill_t >= 0.0:
		# the kill: rock back on the tip, then slam forward into them, the jaw hanging open
		model.transform = Transform.IDENTITY
		var back = smoothstep(0.0, 0.12, kill_t) * (1.0 - smoothstep(0.12, kill_hit, kill_t))
		var slam = smoothstep(0.12, kill_hit, kill_t) * (1.0 - smoothstep(0.35, kill_len, kill_t))
		_body.translation = Vector3(0, 0.08 * back + 0.15 * slam, -0.55 * slam + 0.1 * back)
		_body.rotation = Vector3(0.25 * back - 0.5 * slam, 0, 0)
		_set_jaw(0.75 + 0.25 * abs(sin(kill_t * 40.0)))
		return
	var moving = spd > 0.25
	if moving != _moving:
		_moving = moving
		if not moving:
			_freeze_pose(true)        # it was seen: it stops dead, in a new pose
		else:
			_hold_acc = 1.0           # draw the first stop at once
	if not moving:
		return
	# the tape: it is only drawn in stops; between them it stays where it was last drawn
	_hold_acc += delta
	if _hold_acc < 1.0 / TAPE_FPS:
		model.global_transform = _hold_xf
		return
	var dt = min(_hold_acc, 0.25)
	_hold_acc = 0.0
	model.transform = Transform.IDENTITY
	_hop += dt * (2.6 + spd * 0.55)
	var ph = fmod(_hop, 1.0)
	var air = sin(ph * PI)
	_body.translation = Vector3(0, air * (0.12 + 0.03 * spd), 0)
	_lean = lerp(_lean, clamp(spd / 6.0, 0.0, 1.0) * 0.24, clamp(dt * 8.0, 0.0, 1.0))
	_body.rotation = Vector3(-_lean - air * 0.06, 0, sin(_hop * PI) * 0.07)
	# the face lolls on the neck, the jaw clacks with every hop
	if _j.has("neck"):
		_j.neck.rotation = Vector3(air * 0.14, sin(_hop * PI * 0.5) * 0.12, sin(_hop * PI) * 0.18)
	_set_jaw(0.0 if master else abs(sin(_hop * TAU)) * (0.55 if enraged else 0.35))
	_hold_xf = model.global_transform
	var landed = ph < 0.2
	if landed and not _land and world.player and not world.headless:
		Audio.play_at("key_hop", global_transform.origin, world, -6.0, rand_range(0.9, 1.15), 40.0)
		_swing_v += Vector2(rand_range(-3.0, 1.0), rand_range(-3.0, 3.0))
		if not master and randf() < 0.6:
			Audio.play_at("key_jaw", global_transform.origin, world, -9.0, rand_range(0.85, 1.1), 30.0)
	_land = landed


## It stopped (somebody looked): dead still, in a pose of its own. The face cocked to one side,
## leaning at whoever is nearest here, the jaw hanging open as wide as it is close. The same pose
## on every machine (it comes from where it stopped).
func _freeze_pose(sound: bool) -> void:
	model.transform = Transform.IDENTITY
	var o = global_transform.origin
	var h = fposmod(sin(o.x * 12.9898 + o.z * 78.233) * 43758.5453, 1.0)
	var h2 = fposmod(h * 7.31 + 0.13, 1.0)
	var d = 20.0
	if world and world.player and is_instance_valid(world.player):
		d = world.player.global_transform.origin.distance_to(o)
	var close = clamp(1.0 - (d - 1.5) / 11.0, 0.0, 1.0)
	_body.translation = Vector3.ZERO
	_body.rotation = Vector3(-(0.05 + 0.16 * close), 0, (h2 - 0.5) * 0.14)
	if _j.has("neck"):
		_j.neck.rotation = Vector3(0.12 * close, (h2 - 0.5) * 0.5, (h - 0.5) * 0.95)
	var open = 0.0 if master else clamp(0.12 + close * close * 0.9 + (0.3 if enraged else 0.0), 0.0, 1.0)
	_set_jaw(open)
	_lean = 0.0
	# it stopped short: the small keys swing on
	_swing_v += Vector2(-2.5 - 3.0 * randf(), rand_range(-2.5, 2.5))
	if sound and world and world.player and not world.headless and d < 22.0:
		Audio.play_at("key_freeze", o + Vector3(0, 1.6, 0), world, -7.0, rand_range(0.92, 1.06), 26.0)


func _set_jaw(open: float) -> void:
	_open = open
	if _j.has("jaw"):
		_j.jaw.translation = Vector3(0, -open * KeysModel.JAW_DROP, -open * 0.012)


## The pinpricks: always on you (whoever is watching on this machine), even when it is still.
func _eyes() -> void:
	if not _j.has("eyeL") or world.headless:
		return
	var cam = get_viewport().get_camera()
	if cam == null:
		return
	var c = cam.global_transform.origin
	if c.distance_squared_to(global_transform.origin) > 900.0:
		return
	for n in ["eyeL", "eyeR"]:
		var e: Spatial = _j[n]
		var p = e.global_transform.origin
		if p.distance_squared_to(c) > 0.0001:
			e.look_at(c, Vector3.UP)


## The ring of small keys through the loop: a pendulum resting forward on the face. It swings
## when the key moves (smoothly, not in stops) and keeps swinging after it has gone still.
func _dangle(delta: float) -> void:
	if not _j.has("dangle") or delta <= 0.0:
		return
	var o = global_transform.origin
	var v = (o - _prev_o) / delta
	var a = (v - _prev_v) / delta
	_prev_o = o
	_prev_v = v
	if a.length() > 80.0:
		a = Vector3.ZERO           # a teleport, not a push
	var la = global_transform.basis.xform_inv(a)
	var w0 = 6.0
	var acc = Vector2(-w0 * w0 * _swing.x - 2.0 * 0.07 * w0 * _swing_v.x + la.z * 3.0,
		-w0 * w0 * _swing.y - 2.0 * 0.07 * w0 * _swing_v.y - la.x * 3.0)
	_swing_v += acc * delta
	_swing += _swing_v * delta
	# it rests against the face: it cannot swing into it
	if _swing.x > 0.12:
		_swing.x = 0.12
		_swing_v.x = -abs(_swing_v.x) * 0.4
	_swing.x = max(_swing.x, -1.0)
	_swing.y = clamp(_swing.y, -1.1, 1.1)
	_j.dangle.rotation = Vector3(KeysModel.DANGLE_REST + _swing.x, 0, _swing.y)
