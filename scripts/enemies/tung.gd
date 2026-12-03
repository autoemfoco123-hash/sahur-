extends Enemy
## TUNG TUNG TUNG SAHUR, as an old tape remembers him. (Godot 3)
## He wanders, he calls, and he hunts the ones who stay quiet. Then:
## - he RUNS. far too fast for anything that size, his feet a drum roll. The one he runs at gets
##   the message: answer him. Shout before he gets there and he stops dead in front of you, and
##   then he is not there any more. Don't, and he has you.
## - look away and he is not where you left him. With you looking somewhere else and a straight
##   line between you, he skips closer, a few metres at a time, like a tape jumping. Lose sight of
##   him in the corridors and he slips into one of them, and comes out behind you, running.
## Body language (procedural): long legs on two-bone IK, planted feet, a knock on every step; arms
## counter-swing with lagging elbows, the bat a heavy pendulum; the eyes are two pinpricks that
## follow you and only blink when you aren't looking. All of it drawn like a bad tape: the pose
## advances in stops (twelve a second), and now and then the whole of him twitches.

enum S { WANDER, CHASE, PASSIVE, HUNT, RUSH, GONE, STILL }
var state = S.WANDER
var timer = 0.0
var target = Vector3.ZERO
var lost = 0.0
var swing = 0.0
var speed_override = -1.0
var lvl                          # the sector he lives in (its events reach every machine)
var rush_id = -1                 # who he is running at
var rush_behind = false
var rush_cd = 20.0               # seconds before he may run again (a quiet start)
var dark = false                 # the lights are out: no light of his own

const ANKLE_H := 0.045
const RUSH_SPEED := 12.5         # an operative walks 4.2
const RUSH_MAX := 5.5
const RUSH_WIND := 0.8           # he freezes, shrieks, and only then runs: time to answer
const RUSH_MIN_D := 11.0         # never from closer than this (nobody could answer in time)
const TAPE_FPS := 12.0

var _rush_t = 0.0
var _unseen = 0.0
var _stalk_t = 0.0
var _skip_cd = 0.0
var _gone_for = 0.0
var _gone_then = ""              # "behind" (come out behind them, running) or "away"
var _gone_tries = 0
var _behind_id = -1

var _j = {}
var _ph = 0.0
var _spd = 0.0
var _prev_yaw = 0.0
var _t = 0.0
var _stance = [true, true]
var _arm_lag = [0.0, 0.0]
var _arm_vel = [0.0, 0.0]
var _bat_a = 0.0
var _bat_v = 0.0
var _prev_shoulder_r = 0.0
var _sacc = Vector2.ZERO
var _sacc_t = 0.0
var _blink_t = 3.0
var _blink = 0.0
var _lid_base = {}
var _shift = 0.0
var _shift_t = 0.0
var _bat_base = Basis()
var _bat_up = Basis()
var _hold_acc = 1.0
var _hold_xf = Transform()
var _twitch = 0.0
var _twitch_dir = Vector3.ZERO
var _twitch_t = 3.0
var _stampede: AudioStreamPlayer3D
var _stamp_db = -80.0


func _init() -> void:
	death_msg = "tung tung tung sahur found you.\nyou should have answered."
	chase_sound = "chase_tung"
	catch_dist = 1.3
	light_energy = 0.35


func _after_setup() -> void:
	for n in ["body", "legL", "legR", "kneeL", "kneeR", "ankleL", "ankleR", "armL", "armR", "elbowL", "elbowR", "handR", "bat", "eyeL", "eyeR", "lidL", "lidR"]:
		_j[n] = model.find_node(n, true, false)
	for n in ["lidL", "lidR"]:
		if _j[n]:
			_lid_base[n] = _j[n].rotation
	_prev_yaw = rotation.y
	_bat_base = TungModel.basis_y(Vector3(0.32, -0.94, -0.12).normalized())
	_bat_up = TungModel.basis_y(Vector3(0.1, 0.6, 0.8).normalized())
	_hold_xf = model.global_transform
	if not world.headless:
		# the stampede: far too many feet, far too fast (only while he comes for you)
		_stampede = Audio.attach("chase_stampede", self, -80.0, 70.0)
		_stampede.translation.y = 0.4


func think(delta: float) -> void:
	timer -= delta
	rush_cd -= delta
	_skip_cd -= delta
	match state:
		S.WANDER:
			if move_to(target, 1.6, delta) or timer <= 0.0:
				target = random_target()
				timer = 20.0
			if sees_player(24.0):
				var d = dist_to_player()
				if rush_cd <= 0.0 and d > RUSH_MIN_D and randf() < 0.35:
					start_rush(chase_id, false)
				elif d < 10.0:
					set_state(S.CHASE)
		S.CHASE:
			move_to(target_pos(), 3.6, delta)
			lost = lost + delta if not sees_player(14.0) else 0.0
			if lost > 4.0:
				set_state(S.WANDER)
			_stalk(delta, chase_id)
		S.PASSIVE:
			var sp = speed_override if speed_override > 0.0 else 1.4
			if move_to(target, sp, delta) or timer <= 0.0:
				if timer <= 0.0:
					set_state(S.WANDER)
				else:
					target = random_target()
		S.HUNT:
			move_to(target_pos(), 4.0, delta)
			if timer <= 0.0:
				set_state(S.WANDER)
			_stalk(delta, hunt_id)
		S.RUSH:
			_rush_t += delta
			var t = world.target_by_id(rush_id, sector)
			if t == null or _rush_t > RUSH_MAX or _flat(t.pos, global_transform.origin) > 40.0:
				# he lost them (or they are gone): he keeps looking, on foot
				hunt_id = rush_id if t != null else -1
				set_state(S.HUNT if t != null else S.WANDER)
				return
			if _rush_t < RUSH_WIND:
				# the wind-up: stock-still, staring, shrieking
				face_dir(Vector3(t.pos.x - global_transform.origin.x, 0, t.pos.z - global_transform.origin.z), delta, 12.0)
				return
			var sp = lerp(6.0, RUSH_SPEED, clamp((_rush_t - RUSH_WIND) / 0.4, 0.0, 1.0))
			move_to(t.pos, sp, delta)
			face_dir(want, delta, 16.0)
		S.GONE:
			_gone_for -= delta
			if _gone_for <= 0.0:
				_come_back()
		S.STILL:
			# answered: he stopped dead where he was. He stares, and then he is not there.
			var t = world.target_by_id(rush_id, sector)
			if t != null:
				face_dir(Vector3(t.pos.x - global_transform.origin.x, 0, t.pos.z - global_transform.origin.z), delta, 6.0)
			if timer <= 0.0:
				vanish(rand_range(2.5, 4.5), "away")


# ------------------------------------------------------------------ the chase, the tape
## Server: who he is after is (or isn't) looking at him. Not looking for a while: he gets closer
## without walking, or he goes into the corridors and comes out behind them.
func _stalk(delta: float, who: int) -> void:
	_stalk_t -= delta
	if _stalk_t > 0.0:
		return
	_stalk_t = 0.25
	var t = world.target_by_id(who, sector) if who >= 0 else null
	if t == null:
		return
	var me = eye()
	var to_me: Vector3 = me - t.eye
	var dist = _flat(t.pos, global_transform.origin)
	var clear = get_world().direct_space_state.intersect_ray(t.eye, me, _exclude(), Geo.LAYER_WORLD).empty()
	var looking = clear and dist < 45.0 and t.fwd.dot(to_me.normalized()) > cos(deg2rad(38.0))
	_unseen = 0.0 if looking else _unseen + 0.25
	if looking:
		# seen, across a clear stretch: sometimes he simply runs at you
		if rush_cd <= 0.0 and dist > RUSH_MIN_D and dist < 26.0 and randf() < 0.22:
			start_rush(who, false)
		return
	if clear and dist > 6.5 and _unseen >= 0.75 and _skip_cd <= 0.0 and randf() < 0.35:
		_skip_closer(t, dist)
	elif not clear and _unseen >= 1.0 and dist > 4.0 and rush_cd <= 0.0 and randf() < 0.4:
		_behind_id = who
		vanish(rand_range(1.2, 2.8), "behind")


func _exclude() -> Array:
	var ex = [self]
	if world.player:
		ex.append(world.player)
	return ex


## When you look back he is much closer: a cut in the tape, not a step.
func _skip_closer(t, dist: float) -> void:
	var path: PoolVector3Array = nav.path(global_transform.origin, t.pos) if nav else PoolVector3Array([t.pos])
	var want_d = dist * rand_range(0.3, 0.45)
	var p = global_transform.origin
	var walked = 0.0
	for wp in path:
		var seg = _flat(wp, p)
		if walked + seg >= want_d:
			p = p + (wp - p) * ((want_d - walked) / max(seg, 0.001))
			break
		walked += seg
		p = wp
	if _flat(p, t.pos) < 3.0:
		return
	_skip_cd = rand_range(1.2, 2.5)
	_unseen = 0.0
	jump_to(Vector3(p.x, global_transform.origin.y, p.z))


## Teleport (every machine snaps him there, with a tear in the tape).
func jump_to(p: Vector3) -> void:
	global_transform.origin = p
	velocity = Vector3.ZERO
	_hold_acc = 1.0
	if lvl:
		lvl._emit("tung_jump", [p.x, p.y, p.z])


## Gone from the tape for a while. then: "behind" = out behind them, running; "away" = somewhere
## far from everybody, wandering.
func vanish(secs: float, then: String) -> void:
	_gone_for = secs
	_gone_then = then
	_gone_tries = 0
	set_state(S.GONE)


func _come_back() -> void:
	if _gone_then == "behind":
		var t = world.target_by_id(_behind_id, sector)
		if t != null:
			var p = _spot_behind(t)
			if p != null:
				jump_to(p)
				start_rush(_behind_id, true)
				return
			_gone_tries += 1
			if _gone_tries < 40:
				_gone_for = 0.1        # they keep turning: try again in a moment
				return
	# somewhere far from everybody
	var best = global_transform.origin
	var bd = -1.0
	for i in 12:
		var c = random_target()
		var near = 1e9
		for t in world.targets(sector):
			near = min(near, _flat(c, t.pos))
		if near > bd and not _seen_by_anyone(c):
			bd = near
			best = c
	jump_to(best + Vector3(0, 0.1, 0))
	set_state(S.WANDER)


## A place behind them, out of everybody's sight, on open floor. First a straight run at them;
## after a few tries anything behind them he can reach (he comes out of the corridor back there).
func _spot_behind(t):
	var back = Vector3(-t.fwd.x, 0, -t.fwd.z)
	if back.length() < 0.1:
		back = Vector3(0, 0, 1)
	back = back.normalized()
	var side = Vector3(back.z, 0, -back.x)
	var straight = _gone_tries < 8
	var dists = [12.0, 13.5, 11.0, 15.0, 16.5] if straight else [11.0, 13.0, 9.5, 15.0, 17.0, 19.0]
	var sides = [0.0, 1.6, -1.6, 3.2, -3.2] if straight else [0.0, 2.0, -2.0, 4.5, -4.5, 7.0, -7.0]
	for d in dists:
		for sd in sides:
			var p: Vector3 = t.pos + back * d + side * sd
			if nav and not nav.is_open(p):
				continue
			var at = Vector3(p.x, global_transform.origin.y, p.z)
			if _seen_by_anyone(at):
				continue
			var head = at + Vector3(0, height * 0.85, 0)
			if straight:
				if not get_world().direct_space_state.intersect_ray(head, t.eye, _exclude(), Geo.LAYER_WORLD).empty():
					continue
			elif nav:
				# reachable, and not a long way round
				var path: PoolVector3Array = nav.path(at, t.pos)
				if path.size() == 0:
					continue
				var walk = 0.0
				var prev = at
				for wp in path:
					walk += _flat(wp, prev)
					prev = wp
				if walk > d * 1.8 + 4.0:
					continue
			return at
	return null


func _seen_by_anyone(p: Vector3) -> bool:
	var head = p + Vector3(0, height * 0.6, 0)
	for t in world.targets(sector):
		var to: Vector3 = head - t.eye
		if to.length() > 50.0:
			continue
		if t.fwd.dot(to.normalized()) < cos(deg2rad(62.0)):
			continue
		if get_world().direct_space_state.intersect_ray(t.eye, head, _exclude(), Geo.LAYER_WORLD).empty():
			return true
	return false


## He runs at them. Everybody hears it; the one he runs at gets the message.
func start_rush(pid: int, behind: bool) -> void:
	if pid < 0:
		return
	rush_id = pid
	rush_behind = behind
	hunt_id = pid
	set_state(S.RUSH)
	if lvl:
		lvl._emit("rush", [pid, behind])


## Server: he is told to go after `pid` (an unanswered call, a shout for nothing). Running,
## gone or standing still, he finishes that first.
func hunt(pid: int) -> void:
	match state:
		S.RUSH, S.STILL:
			pass
		S.GONE:
			_behind_id = pid
			_gone_then = "behind"
			_gone_for = min(_gone_for, 0.6)
		_:
			set_state(S.HUNT)
			hunt_id = pid


## Somebody answered while he was running: he stops dead.
func answered() -> void:
	velocity = Vector3.ZERO
	rush_cd = rand_range(14.0, 22.0)
	set_state(S.STILL)


# ------------------------------------------------------------------ body language
func _animate(delta: float, spd: float) -> void:
	_t += delta
	var b: Spatial = _j.get("body")
	if b == null:
		return
	_stampede_volume(delta, spd)
	# the tape: he is only drawn in stops. Between them he stays where he was last drawn.
	_hold_acc += delta
	var fps = TAPE_FPS * (1.25 if state == S.RUSH else 1.0)
	if _hold_acc < 1.0 / fps and kill_t < 0.0:
		model.global_transform = _hold_xf
		return
	var dt = min(_hold_acc, 0.25)
	_hold_acc = 0.0
	model.transform = Transform.IDENTITY
	_pose(dt, spd, b)
	_hold_xf = model.global_transform


func _pose(delta: float, spd: float, b: Spatial) -> void:
	var yaw_rate = abs(wrapf(rotation.y - _prev_yaw, -PI, PI)) / max(delta, 0.0001)
	_prev_yaw = rotation.y
	var eff: float = max(spd, min(yaw_rate * 0.35, 0.8))
	_spd = lerp(_spd, eff, clamp(delta * 6.0, 0.0, 1.0))
	var v = _spd
	var stride: float = clamp(0.8 + v * 0.2, 0.9, 2.3)
	var w: float = clamp(v / 1.1, 0.0, 1.0)
	var run: float = clamp((v - 2.3) / 1.4, 0.0, 1.0)
	var sprint: float = clamp((v - 5.0) / 5.0, 0.0, 1.0)
	if v > 0.05:
		_ph = fmod(_ph + v / stride * TAU * delta, TAU)
	var ph = _ph
	_shift_t -= delta
	if _shift_t <= 0.0:
		_shift_t = rand_range(2.5, 6.0)
		_shift = rand_range(-1.0, 1.0)
	# now and then all of him jerks, like the tape caught
	_twitch_t -= delta
	if _twitch_t <= 0.0:
		_twitch_t = rand_range(1.2, 4.5) if state != S.RUSH else rand_range(0.3, 0.9)
		_twitch = 1.0
		_twitch_dir = Vector3(rand_range(-0.25, 0.25), rand_range(-0.5, 0.5), rand_range(-0.45, 0.45))
	_twitch = max(0.0, _twitch - delta * 5.0)
	var tw = _twitch_dir * (1.0 if _twitch > 0.5 else _twitch * 2.0) * (1.0 if _twitch > 0.0 else 0.0)
	var idle = 1.0 - w
	var breathe = sin(_t * 1.7)
	var bob = (0.5 - 0.5 * cos(2.0 * ph)) * (0.03 + 0.03 * run + 0.05 * sprint) * w
	var sway = -sin(ph) * (0.035 + 0.02 * run) * w + _shift * 0.02 * idle
	var roll = sin(ph) * deg2rad(3.2 + 2.0 * run + 6.0 * sprint) * w + _shift * deg2rad(1.2) * idle
	var twist = sin(ph) * deg2rad(5.0 + 6.0 * sprint) * w
	var lean = deg2rad(2.5 + 9.0 * run + 26.0 * sprint) * w + swing * deg2rad(4.0)
	var base_y = TungModel.LEGS - 0.035 - 0.08 * sprint
	b.translation = Vector3(sway, base_y + bob + breathe * 0.004 * idle, 0)
	b.rotation = Vector3(-lean + breathe * deg2rad(0.6) * idle + tw.x, twist + tw.y, roll + tw.z)
	b.scale = Vector3(1.0 - breathe * 0.003 * idle, 1.0 + breathe * 0.006 * idle, 1.0 - breathe * 0.003 * idle)
	# Legs: planted feet + two-bone IK
	var thigh = TungModel.THIGH
	var shin = TungModel.SHIN
	for side in [0, 1]:
		var leg: Spatial = _j["legL" if side == 0 else "legR"]
		var knee: Spatial = _j["kneeL" if side == 0 else "kneeR"]
		var ankle: Spatial = _j["ankleL" if side == 0 else "ankleR"]
		var p = fmod(ph + (0.0 if side == 0 else PI), TAU)
		var stance = p < PI
		var u = p / PI if stance else (p - PI) / PI
		var f = 0.0
		var lift = 0.0
		if stance:
			f = lerp(stride * 0.25, -stride * 0.25, u)
		else:
			f = -stride * 0.25 + stride * 0.5 * (0.5 - 0.5 * cos(PI * u))
			lift = sin(PI * u) * (0.06 + 0.09 * run + 0.14 * sprint)
		f *= w
		lift *= w
		var sx = -0.11 if side == 0 else 0.11
		leg.translation = Vector3(sx + sway * 0.6, base_y + 0.02 + bob, 0)
		var down = leg.translation.y - ANKLE_H - lift
		var d: float = clamp(sqrt(f * f + down * down), 0.05, thigh + shin - 0.002)
		var interior = acos(clamp((thigh * thigh + shin * shin - d * d) / (2.0 * thigh * shin), -1.0, 1.0))
		var alpha = acos(clamp((thigh * thigh + d * d - shin * shin) / (2.0 * thigh * d), -1.0, 1.0))
		var hip = atan2(f, down) + alpha
		var bend = PI - interior
		leg.rotation = Vector3(hip, 0, -roll * 0.5)
		knee.rotation.x = -bend
		var toe = 0.0
		if not stance:
			toe = -sin(PI * u) * deg2rad(18.0) * w
		ankle.rotation.x = -(hip - bend) + toe
		if stance and not _stance[side] and w > 0.3 and visible and model.visible:
			var at = leg.global_transform.origin - Vector3(0, leg.translation.y, 0)
			Audio.play_at("tung", at, world, -14.0 + 6.0 * run + 6.0 * sprint, rand_range(0.62, 0.72), 45.0)
			if _local_dist() < 7.0 + 8.0 * sprint:
				world.player.add_trauma(0.04 + 0.08 * run + 0.1 * sprint)
		_stance[side] = stance
	# Arms: counter-swing, elbows lag. Running flat out they flail back, bent, out of time.
	for side in [0, 1]:
		var arm: Spatial = _j["armL" if side == 0 else "armR"]
		var elbow: Spatial = _j["elbowL" if side == 0 else "elbowR"]
		var amp = (0.32 + 0.55 * run) * w * (0.55 if side == 1 else 1.0)
		var shv = (-cos(ph) if side == 0 else cos(ph)) * amp + idle * sin(_t * 0.9 + side) * 0.03
		shv = lerp(shv, -0.9 + sin(_t * 23.0 + side * 2.0) * 0.5, sprint)
		var raise = swing if side == 1 else swing * 0.25
		arm.rotation = Vector3(lerp(shv, 2.5, raise), 0, (0.05 if side == 0 else -0.05) * w + (-0.2 if side == 1 else 0.0) * raise + (0.35 if side == 0 else -0.35) * sprint)
		_arm_vel[side] += ((shv - _arm_lag[side]) * 60.0 - _arm_vel[side] * 9.0) * delta
		_arm_lag[side] += _arm_vel[side] * delta
		var flex = 0.25 + 0.2 * w + 0.7 * run + max(0.0, _arm_lag[side] - shv) * 1.2 + (0.25 if side == 1 else 0.0)
		elbow.rotation.x = lerp(lerp(flex, 1.3, raise), 1.5 + sin(_t * 19.0 + side) * 0.3, sprint)
	# The bat: a heavy pendulum hanging from the fist
	var arm_r: Spatial = _j["armR"]
	var sv = (arm_r.rotation.x - _prev_shoulder_r) / max(delta, 0.0001)
	_prev_shoulder_r = arm_r.rotation.x
	_bat_v += ((-sv * 0.06 - _bat_a) * 40.0 - _bat_v * 5.0) * delta
	_bat_a += _bat_v * delta
	var bat: Spatial = _j.get("bat")
	if bat:
		var bb = _bat_base.slerp(_bat_up, swing)
		bat.transform.basis = bb.rotated(Vector3.RIGHT, _bat_a + swing * sin(_t * 9.0) * 0.06)
	if kill_t >= 0.0:
		_kill_pose(b)
	# Eyes: the pinpricks follow you (saccades). Blink only when you look away.
	if world.player == null:
		return
	var cam: Camera = world.player.cam
	_sacc_t -= delta
	if _sacc_t <= 0.0:
		_sacc_t = rand_range(0.25, 1.4)
		_sacc = Vector2(rand_range(-0.05, 0.05), rand_range(-0.035, 0.035))
	for n in ["eyeL", "eyeR"]:
		var e: Spatial = _j.get(n)
		if e == null:
			continue
		var lp: Vector3 = (e.get_parent() as Spatial).to_local(cam.global_transform.origin) - e.translation
		var yaw: float = clamp(atan2(-lp.x, -lp.z), -0.7, 0.7) + _sacc.x
		var pitch: float = clamp(atan2(lp.y, Vector2(lp.x, lp.z).length()), -0.5, 0.5) + _sacc.y
		e.rotation = e.rotation.linear_interpolate(Vector3(pitch, yaw, 0), clamp(delta * 18.0, 0.0, 1.0))
		e.scale = Vector3.ONE * (1.0 + 0.45 * sprint)
	_blink_t -= delta
	var watched = seen_by_player(35.0, 40.0)
	if _blink_t <= 0.0 and not watched:
		_blink_t = rand_range(2.0, 6.0)
		_blink = 1.0
	_blink = max(0.0, _blink - delta / 0.18)
	var close = sin(PI * (1.0 - _blink)) if _blink > 0.0 else 0.0
	var squint = swing * 0.25
	for n in ["lidL", "lidR"]:
		var l: Spatial = _j.get(n)
		if l and _lid_base.has(n):
			var r0: Vector3 = _lid_base[n]
			l.rotation = Vector3(lerp(r0.x, deg2rad(-88.0), max(close, squint) * (1.0 - sprint)), r0.y, r0.z)
	var near = dist_to_player() < 3.6 and (state == S.HUNT or state == S.CHASE)
	swing = move_toward(swing, 1.0 if near else 0.0, delta * 2.2)


## The stampede under the chase: far more feet than he has. Loud when he comes, deafening when
## he runs, nothing otherwise.
func _stampede_volume(delta: float, spd: float) -> void:
	if _stampede == null:
		return
	var want = -80.0
	if state == S.RUSH:
		want = -8.0
	elif (state == S.CHASE or state == S.HUNT) and spd > 1.0:
		want = -22.0 + clamp((spd - 1.0) / 3.0, 0.0, 1.0) * 7.0
	_stamp_db = move_toward(_stamp_db, want, delta * (160.0 if want > _stamp_db else 60.0))
	Audio.set_base_volume(_stampede, _stamp_db)


## The kill: the bat goes up over the right shoulder, then comes down and across, hard,
## his whole body turning into it. Then he settles back.
func _kill_pose(b: Spatial) -> void:
	var t = kill_t
	var wind = smoothstep(0.0, 0.3, t)
	var strike = smoothstep(0.3, kill_hit + 0.02, t)
	var k = 1.0 - smoothstep(0.7, kill_len, t)
	var arm: Spatial = _j["armR"]
	var el: Spatial = _j["elbowR"]
	var arm_l: Spatial = _j["armL"]
	var ax = lerp(lerp(arm.rotation.x, 3.3, wind), 0.8, strike)
	var az = lerp(lerp(arm.rotation.z, -0.6, wind), 0.5, strike)
	arm.rotation = Vector3(lerp(arm.rotation.x, ax, k), 0, lerp(arm.rotation.z, az, k))
	el.rotation.x = lerp(el.rotation.x, lerp(lerp(el.rotation.x, 1.6, wind), 0.08, strike), k)
	arm_l.rotation.x = lerp(arm_l.rotation.x, lerp(0.2, -0.7, strike), k)
	var bat: Spatial = _j.get("bat")
	if bat:
		bat.transform.basis = bat.transform.basis.slerp(Basis(Vector3.RIGHT, -0.25), k)
	b.rotation.y += lerp(lerp(0.0, -0.55, wind), 0.6, strike) * k
	b.rotation.x += lerp(lerp(0.0, 0.14, wind), -0.3, strike) * k


# ------------------------------------------------------------------ state
func net_state() -> int:
	return state


## Client: the server's tung changed state. Same sounds and music, no decisions.
func apply_net_state(s: int) -> void:
	var was = state
	state = s
	aggro_target = 1.0 if s == S.CHASE or s == S.HUNT or s == S.RUSH else 0.0
	_show(s != S.GONE)
	if s == S.CHASE or s == S.HUNT or s == S.RUSH:
		alert()
	if s == S.CHASE and was != S.CHASE:
		Audio.play_at("tung", global_transform.origin, world, 4.0, 0.6, 80.0)


func set_state(s) -> void:
	state = s
	lost = 0.0
	aggro_target = 1.0 if s == S.CHASE or s == S.HUNT or s == S.RUSH else 0.0
	if s != S.HUNT and s != S.RUSH:
		hunt_id = -1
	if s != S.RUSH and s != S.STILL:
		rush_id = -1 if s != S.GONE else rush_id
	_show(s != S.GONE)
	match s:
		S.WANDER:
			target = random_target()
			timer = 20.0
		S.PASSIVE:
			target = random_target()
			timer = 14.0
		S.HUNT:
			timer = 16.0
			alert()
		S.CHASE:
			alert()
			timer = 0.0
			Audio.play_at("tung", global_transform.origin, world, 4.0, 0.6, 80.0)
		S.RUSH:
			_rush_t = 0.0
			rush_cd = rand_range(7.0, 12.0)
			alert()
		S.STILL:
			timer = rand_range(1.1, 1.6)


## On the tape or off it: hidden, he has no body, no light, no sound of his own.
func _show(on: bool) -> void:
	if world.headless:
		collision_layer = Geo.LAYER_ENEMY if on else 0
		return
	if model:
		model.visible = on
	if top_light:
		top_light.visible = on and not dark
	collision_layer = Geo.LAYER_ENEMY if on else 0


func is_threat() -> bool:
	return state == S.CHASE or state == S.HUNT or state == S.RUSH


func check_catch() -> void:
	if state != S.PASSIVE and state != S.GONE and state != S.STILL:
		.check_catch()


# ------------------------------------------------------------------ decoy tape (items.gd)
## A decoy tape plays a shout: unless he is frozen, gone or rushing, he goes to look.
func can_lure() -> bool:
	return state in [S.WANDER, S.CHASE, S.HUNT, S.PASSIVE]


func _lured() -> void:
	if state == S.CHASE or state == S.HUNT:
		set_state(S.WANDER)


func lure_speed() -> float:
	return 4.6
